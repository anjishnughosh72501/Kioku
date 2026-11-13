import 'dart:io';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sodium_libs/src/platforms/sodium_windows.dart';

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/models/entry_cursor.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/repositories/entry_repository.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumWindows.registerWith();

  late Directory tempDir;
  late AppDatabase db;
  late KeyStore keyStore;
  late EntryRepository repository;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('entry_repo_test_');
    db = AppDatabase(NativeDatabase.memory());
    keyStore = KeyStore(storage: InMemorySecureStorage());
    await keyStore.initialize();

    repository = EntryRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customRootDir: tempDir,
    );
  });

  tearDown(() async {
    await db.close();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('EntryRepository Database & Filesystem Tests', () {
    test('database ordering with null dates places undated entries chronologically by addedAt', () async {
      final album = await repository.createAlbum('Travel Diary');

      // Helper to create a dummy image file
      File makeDummyFile(String name) {
        final f = File('${tempDir.path}/$name');
        f.writeAsBytesSync(Uint8List.fromList([1, 2, 3, 4, 5]));
        return f;
      }

      // 1. Entry A: diary date = 2026-11-10
      final entryA = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('a.jpg'),
        details: EntryDetails(
          date: DateTime(2026, 11, 10),
          caption: 'Entry A (2026-11-10)',
        ),
      );

      // 2. Entry B: diary date = null, capturedAt = 2026-11-09 (effective date: 2026-11-09)
      // We simulate capturedAt via DB update
      final entryB = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('b.jpg'),
        details: const EntryDetails(caption: 'Entry B (Captured 2026-11-09)'),
      );
      await (db.update(db.entries)..where((tbl) => tbl.id.equals(entryB.id))).write(
        EntriesCompanion(capturedAt: Value(DateTime(2026, 11, 9, 14, 30))),
      );

      // 3. Entry C: diary date = null, capturedAt = null (effective date: addedAt today)
      final entryC = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('c.jpg'),
        details: const EntryDetails(caption: 'Entry C (Undated)'),
      );
      // Simulate addedAt back in 2026-11-01
      await (db.update(db.entries)..where((tbl) => tbl.id.equals(entryC.id))).write(
        EntriesCompanion(addedAt: Value(DateTime(2026, 11, 1))),
      );

      // 4. Entry D: diary date = 2026-11-12 (effective date: 2026-11-12)
      final entryD = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('d.jpg'),
        details: EntryDetails(
          date: DateTime(2026, 11, 12),
          caption: 'Entry D (2026-11-12)',
        ),
      );

      // Query watchEntries
      final entries = await repository.watchEntries(albumId: album.id).first;
      expect(entries.length, equals(4));

      // Correct ordering: D (2026-11-12), A (2026-11-10), B (2026-11-09), C (2026-11-01)
      expect(entries[0].id, equals(entryD.id));
      expect(entries[1].id, equals(entryA.id));
      expect(entries[2].id, equals(entryB.id));
      expect(entries[3].id, equals(entryC.id));
    });

    test('keyset paging correctly retrieves pages with cursor and no duplicates', () async {
      final album = await repository.createAlbum('Paging Test');

      File makeDummyFile(String name) {
        final f = File('${tempDir.path}/$name');
        f.writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
        return f;
      }

      // Insert 25 entries with distinct dates
      for (int i = 1; i <= 25; i++) {
        final day = i.toString().padLeft(2, '0');
        await repository.addEntry(
          albumId: album.id,
          file: makeDummyFile('photo_$i.jpg'),
          details: EntryDetails(
            date: DateTime(2026, 1, i),
            caption: 'Day $day',
          ),
        );
      }

      // Page 1: limit 10
      final page1 = await repository.watchEntries(albumId: album.id, limit: 10).first;
      expect(page1.length, equals(10));
      expect(page1.first.diaryDate, equals('2026-01-25'));
      expect(page1.last.diaryDate, equals('2026-01-16'));

      // Page 2: limit 10 after page1.last
      final cursor1 = EntryCursor.fromEntry(page1.last);
      final page2 = await repository.watchEntries(albumId: album.id, limit: 10, after: cursor1).first;
      expect(page2.length, equals(10));
      expect(page2.first.diaryDate, equals('2026-01-15'));
      expect(page2.last.diaryDate, equals('2026-01-06'));

      // Page 3: limit 10 after page2.last
      final cursor2 = EntryCursor.fromEntry(page2.last);
      final page3 = await repository.watchEntries(albumId: album.id, limit: 10, after: cursor2).first;
      expect(page3.length, equals(5));
      expect(page3.first.diaryDate, equals('2026-01-05'));
      expect(page3.last.diaryDate, equals('2026-01-01'));

      // Verify no duplicate IDs across pages
      final allIds = [...page1.map((e) => e.id), ...page2.map((e) => e.id), ...page3.map((e) => e.id)];
      expect(allIds.toSet().length, equals(25));
    });

    test('delete cleanup cleans up DB row, media, thumb, temp video, and evicts cache', () async {
      final album = await repository.createAlbum('Cleanup Test');

      final sampleFile = File('${tempDir.path}/sample.jpg');
      sampleFile.writeAsBytesSync(Uint8List.fromList([10, 20, 30, 40, 50]));

      final entry = await repository.addEntry(
        albumId: album.id,
        file: sampleFile,
        details: const EntryDetails(caption: 'To be deleted', story: 'Story to delete'),
      );

      final mediaFile = File('${tempDir.path}/${entry.mediaPath}');
      expect(mediaFile.existsSync(), isTrue);

      // Decrypt to cache it
      final bytes = await repository.mediaBytes(entry.id);
      expect(bytes, isNotEmpty);

      // Simulate a temp decrypted video file
      final tempDirMedia = Directory('${tempDir.path}/temp');
      tempDirMedia.createSync(recursive: true);
      final tempVideo = File('${tempDirMedia.path}/${entry.id}_decrypted.mp4');
      tempVideo.writeAsStringSync('temporary video playback data');
      expect(tempVideo.existsSync(), isTrue);

      // Perform deletion
      await repository.deleteEntry(entry.id);

      // Verify DB row gone
      final fetched = await repository.getEntry(entry.id);
      expect(fetched, isNull);

      // Verify files deleted
      expect(mediaFile.existsSync(), isFalse);
      expect(tempVideo.existsSync(), isFalse);

      // Verify mediaBytes throws since file was deleted and cache evicted
      expect(
        () => repository.mediaBytes(entry.id),
        throwsA(isA<StateError>()),
      );
    });

    test('flashbacks queries handle undated entries safely without including them', () async {
      final album = await repository.createAlbum('Flashbacks Test');
      final now = DateTime(2026, 11, 13);

      File makeDummyFile(String name) {
        final f = File('${tempDir.path}/$name');
        f.writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
        return f;
      }

      // 1. Exactly 1 year ago today: 2025-11-13
      final entryYearly = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('yearly.jpg'),
        details: EntryDetails(
          date: DateTime(2025, 11, 13),
          caption: '1 Year Ago Today',
        ),
      );

      // 2. In last month: 2026-10-15
      final entryMonthly = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('monthly.jpg'),
        details: EntryDetails(
          date: DateTime(2026, 10, 15),
          caption: 'Last Month',
        ),
      );

      // 3. In last 7 days: 2026-11-11
      final entryWeekly = await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('weekly.jpg'),
        details: EntryDetails(
          date: DateTime(2026, 11, 11),
          caption: 'This Week',
        ),
      );

      // 4. Multiple undated entries
      await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('undated1.jpg'),
        details: const EntryDetails(caption: 'Undated 1'),
      );
      await repository.addEntry(
        albumId: album.id,
        file: makeDummyFile('undated2.jpg'),
        details: const EntryDetails(caption: 'Undated 2'),
      );

      // Test entriesOnThisDay
      final yearlyResults = await repository.entriesOnThisDay(now);
      expect(yearlyResults.length, equals(1));
      expect(yearlyResults.first.id, equals(entryYearly.id));

      // Test entriesInMonth
      final monthlyResults = await repository.entriesInMonth(2026, 10);
      expect(monthlyResults.length, equals(1));
      expect(monthlyResults.first.id, equals(entryMonthly.id));

      // Test entriesInLastDays
      final weeklyResults = await repository.entriesInLastDays(now, 7);
      expect(weeklyResults.length, equals(1));
      expect(weeklyResults.first.id, equals(entryWeekly.id));
    });
  });
}
