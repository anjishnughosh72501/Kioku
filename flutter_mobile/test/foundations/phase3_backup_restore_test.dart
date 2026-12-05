import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';

void main() {
  late Directory tempRoot;
  late InMemorySecureStorage secureStorage;
  late KeyStore keyStore;
  late AppDatabase db;
  late EntryRepositoryImpl repo;
  late BackupService backupService;
  late String recoveryPhrase;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('kioku_phase3_test_');
    secureStorage = InMemorySecureStorage();
    keyStore = KeyStore(
      storage: secureStorage,
      kiokuDirProvider: () async => tempRoot,
    );
    recoveryPhrase = RecoveryService.instance.generateRecoveryPhrase();
    await keyStore.initialize(recoveryPhrase: recoveryPhrase);

    db = AppDatabase(NativeDatabase.memory());
    repo = EntryRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customRootDir: tempRoot,
    );
    backupService = BackupService(
      database: db,
      keyStore: keyStore,
      customRootDir: tempRoot,
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Future<File> createSampleFile(String name, List<int> bytes) async {
    final file = File(p.join(tempRoot.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  test('Export, full wipe, and restore on a fresh device preserves all albums, entries, and media', () async {
    final album = await repo.createAlbum('Kyoto Autumn');
    final photoBytes = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
    final srcPhoto = await createSampleFile('kinkakuji.jpg', photoBytes);

    final entry = await repo.addEntry(
      albumId: album.id,
      file: srcPhoto,
      details: EntryDetails(
        date: DateTime(2026, 11, 15),
        caption: 'Golden Pavilion',
        story: 'Crisp autumn morning by the pond.',
      ),
    );

    final backupFile = File(p.join(tempRoot.path, 'kioku-test.kiokubak'));
    final progressEvents = <BackupProgress>[];

    final exportResult = await backupService.exportBackup(
      destinationFile: backupFile,
      recoveryPhrase: recoveryPhrase,
      onProgress: progressEvents.add,
    );

    expect(exportResult.albumCount, 1);
    expect(exportResult.entryCount, 1);
    expect(await backupFile.exists(), isTrue);
    expect(progressEvents.isNotEmpty, isTrue);
    expect(progressEvents.last.stage, 'finalizing');

    // Simulate wipe / brand new device (new DB, new empty secure storage, new root dir)
    final freshRoot = await Directory.systemTemp.createTemp('kioku_phase3_fresh_');
    addTearDown(() async {
      if (await freshRoot.exists()) {
        await freshRoot.delete(recursive: true);
      }
    });

    final freshStorage = InMemorySecureStorage();
    final freshKeyStore = KeyStore(
      storage: freshStorage,
      kiokuDirProvider: () async => freshRoot,
    );
    final freshDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() => freshDb.close());

    final freshBackupService = BackupService(
      database: freshDb,
      keyStore: freshKeyStore,
      customRootDir: freshRoot,
    );
    final freshRepo = EntryRepositoryImpl(
      database: freshDb,
      keyStore: freshKeyStore,
      customRootDir: freshRoot,
    );

    final restoreProgress = <BackupProgress>[];
    final restoreResult = await freshBackupService.restoreBackup(
      backupFile: backupFile,
      recoveryPhrase: recoveryPhrase,
      onProgress: restoreProgress.add,
    );

    expect(restoreResult.albumCount, 1);
    expect(restoreResult.entryCount, 1);
    expect(restoreResult.restoredFiles, greaterThanOrEqualTo(1));
    expect(restoreProgress.last.stage, 'finalizing');
    expect(await freshKeyStore.hasVaultKey(), isTrue);

    final restoredAlbums = await freshRepo.watchAlbums().first;
    expect(restoredAlbums.length, 1);
    expect(restoredAlbums.first.name, 'Kyoto Autumn');

    final restoredEntries = await freshRepo.watchEntries().first;
    expect(restoredEntries.length, 1);
    final restored = restoredEntries.first;
    expect(restored.id, entry.id);
    expect(restored.fileName, 'kinkakuji.jpg');
    expect(restored.diaryDate, '2026-11-15');
    expect(restored.caption, 'Golden Pavilion');
    expect(restored.story, 'Crisp autumn morning by the pond.');

    final decryptedMedia = await freshRepo.mediaBytes(restored.id);
    expect(decryptedMedia, equals(photoBytes));

    // Confirm no staging directory remains
    final leftoverStaging = freshRoot
        .listSync()
        .whereType<Directory>()
        .where((d) => p.basename(d.path).startsWith('.restore_staging_'));
    expect(leftoverStaging, isEmpty);
  });

  test('Wrong recovery phrase is rejected with no side effects to existing vault', () async {
    final existingAlbum = await repo.createAlbum('Existing Vault');
    final src = await createSampleFile('existing.jpg', [1, 2, 3, 4, 5]);
    await repo.addEntry(
      albumId: existingAlbum.id,
      file: src,
      details: const EntryDetails(caption: 'Keep me intact'),
    );

    final backupFile = File(p.join(tempRoot.path, 'backup.kiokubak'));
    await backupService.exportBackup(
      destinationFile: backupFile,
      recoveryPhrase: recoveryPhrase,
    );

    final wrongPhrase = RecoveryService.instance.generateRecoveryPhrase();
    await expectLater(
      backupService.restoreBackup(
        backupFile: backupFile,
        recoveryPhrase: wrongPhrase,
      ),
      throwsA(isA<BackupAuthException>()),
    );

    // Existing vault must remain untouched
    final albumsAfter = await repo.watchAlbums().first;
    expect(albumsAfter.length, 1);
    expect(albumsAfter.first.name, 'Existing Vault');
    final entriesAfter = await repo.watchEntries().first;
    expect(entriesAfter.length, 1);
    expect(entriesAfter.first.caption, 'Keep me intact');
  });

  test('Corrupted, truncated, and trailing-garbage backup files are rejected safely', () async {
    final album = await repo.createAlbum('Original');
    final src = await createSampleFile('orig.jpg', List<int>.filled(1024, 42));
    await repo.addEntry(
      albumId: album.id,
      file: src,
    );

    final backupFile = File(p.join(tempRoot.path, 'valid.kiokubak'));
    await backupService.exportBackup(
      destinationFile: backupFile,
      recoveryPhrase: recoveryPhrase,
    );
    final originalBytes = await backupFile.readAsBytes();

    // 1. Bit flip in ciphertext body
    final flipped = Uint8List.fromList(originalBytes);
    flipped[flipped.length - 10] ^= 0xFF;
    final flippedFile = File(p.join(tempRoot.path, 'flipped.kiokubak'));
    await flippedFile.writeAsBytes(flipped, flush: true);
    await expectLater(
      backupService.restoreBackup(backupFile: flippedFile, recoveryPhrase: recoveryPhrase),
      throwsA(anyOf(isA<BackupFormatException>(), isA<BackupAuthException>())),
    );

    // 2. Truncated file
    final truncatedFile = File(p.join(tempRoot.path, 'truncated.kiokubak'));
    await truncatedFile.writeAsBytes(originalBytes.sublist(0, originalBytes.length - 20), flush: true);
    await expectLater(
      backupService.restoreBackup(backupFile: truncatedFile, recoveryPhrase: recoveryPhrase),
      throwsA(anyOf(isA<BackupFormatException>(), isA<BackupAuthException>())),
    );

    // 3. Invalid magic
    final badMagic = Uint8List.fromList(originalBytes);
    badMagic[0] = 0x00;
    final badMagicFile = File(p.join(tempRoot.path, 'badmagic.kiokubak'));
    await badMagicFile.writeAsBytes(badMagic, flush: true);
    await expectLater(
      backupService.restoreBackup(backupFile: badMagicFile, recoveryPhrase: recoveryPhrase),
      throwsA(isA<BackupFormatException>()),
    );

    // 4. Trailing garbage bytes appended
    final trailingFile = File(p.join(tempRoot.path, 'trailing.kiokubak'));
    await trailingFile.writeAsBytes([...originalBytes, 1, 2, 3, 4], flush: true);
    await expectLater(
      backupService.restoreBackup(backupFile: trailingFile, recoveryPhrase: recoveryPhrase),
      throwsA(isA<BackupFormatException>()),
    );

    // Original vault data remains intact after all failed restores
    final albumsAfter = await repo.watchAlbums().first;
    expect(albumsAfter.length, 1);
    expect(albumsAfter.first.name, 'Original');
  });

  test('Path traversal is rejected in archive path validator and inside crafted archives', () async {
    expect(
      () => BackupService.validateArchivePath('../escape.jpg'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => BackupService.validateArchivePath('/etc/passwd'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => BackupService.validateArchivePath(r'media\evil.jpg'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => BackupService.validateArchivePath('media/../../evil.jpg'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => BackupService.validateArchivePath('other/file.bin'),
      throwsA(isA<BackupFormatException>()),
    );

    // Craft an authenticated archive containing a path-traversal mediaArchivePath
    await CryptoCore.instance.init();
    final sodium = CryptoCore.instance.sodium;
    final salt = sodium.randombytes.buf(BackupService.saltBytes);
    final recoveryKey = RecoveryService.instance.phraseToKey(recoveryPhrase);
    final contextBytes = utf8.encode('kioku-backup-v1');
    final msg = Uint8List(contextBytes.length + salt.length)
      ..setAll(0, contextBytes)
      ..setAll(contextBytes.length, salt);
    final secureRec = sodium.secureCopy(recoveryKey);
    final backupKey = sodium.crypto.genericHash(message: msg, key: secureRec, outLen: 32);
    secureRec.dispose();

    final badManifest = utf8.encode(jsonEncode({
      'formatVersion': 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'albums': [
        {
          'id': 'a1',
          'name': 'Evil',
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      ],
      'entries': [
        {
          'id': 'e1',
          'albumId': 'a1',
          'kind': 'image',
          'mime': 'image/jpeg',
          'fileName': 'evil.jpg',
          'sizeBytes': 3,
          'mediaArchivePath': '../evil.bin',
          'addedAt': DateTime.now().toUtc().toIso8601String(),
        },
      ],
    }));

    final plainBuilder = BytesBuilder();
    final hdr = ByteData(5)
      ..setUint8(0, 0x01)
      ..setUint32(1, badManifest.length);
    plainBuilder.add(hdr.buffer.asUint8List());
    plainBuilder.add(badManifest);
    plainBuilder.add([0xFF]);

    final craftedFile = File(p.join(tempRoot.path, 'traversal.kiokubak'));
    final raf = await craftedFile.open(mode: FileMode.writeOnly);
    await raf.writeFrom(BackupService.magicBytes);
    final ver = ByteData(4)..setUint32(0, 1);
    await raf.writeFrom(ver.buffer.asUint8List());
    await raf.writeFrom(salt);
    await for (final c in CryptoCore.instance.encryptStream(
      Stream.value(plainBuilder.takeBytes()),
      backupKey,
    )) {
      final len = ByteData(4)..setUint32(0, c.length);
      await raf.writeFrom(len.buffer.asUint8List());
      await raf.writeFrom(c);
    }
    await raf.close();

    await expectLater(
      backupService.restoreBackup(backupFile: craftedFile, recoveryPhrase: recoveryPhrase),
      throwsA(isA<BackupFormatException>()),
    );
  });

  test('Cancelled export, cancelled restore, and stale staging sweep leave no partial state', () async {
    final album = await repo.createAlbum('Cancelable');
    final src = await createSampleFile('big.jpg', List<int>.filled(64 * 1024, 9));
    await repo.addEntry(
      albumId: album.id,
      file: src,
    );

    // 1. Cancel export immediately when progress fires
    final exportCancel = BackupCancelToken();
    final cancelledOut = File(p.join(tempRoot.path, 'cancelled.kiokubak'));
    await expectLater(
      backupService.exportBackup(
        destinationFile: cancelledOut,
        recoveryPhrase: recoveryPhrase,
        cancelToken: exportCancel,
        onProgress: (_) => exportCancel.cancel(),
      ),
      throwsA(isA<BackupCancelledException>()),
    );
    expect(await cancelledOut.exists(), isFalse);
    final leftoverTemps = tempRoot
        .listSync()
        .whereType<File>()
        .where((f) => p.basename(f.path).contains('.tmp.'));
    expect(leftoverTemps, isEmpty);

    // 2. Create a valid backup, then cancel restore mid-way
    final validOut = File(p.join(tempRoot.path, 'valid_for_cancel.kiokubak'));
    await backupService.exportBackup(
      destinationFile: validOut,
      recoveryPhrase: recoveryPhrase,
    );

    final restoreCancel = BackupCancelToken();
    await expectLater(
      backupService.restoreBackup(
        backupFile: validOut,
        recoveryPhrase: recoveryPhrase,
        cancelToken: restoreCancel,
        onProgress: (_) => restoreCancel.cancel(),
      ),
      throwsA(isA<BackupCancelledException>()),
    );

    // Existing album remains untouched
    final albumsAfter = await repo.watchAlbums().first;
    expect(albumsAfter.length, 1);
    expect(albumsAfter.first.name, 'Cancelable');

    // 3. Simulate interrupted restore leftover directory and sweep it
    final staleDir = Directory(p.join(tempRoot.path, '.restore_staging_crashed123'));
    await staleDir.create(recursive: true);
    final swept = await backupService.sweepStaleRestoreStaging();
    expect(swept, 1);
    expect(await staleDir.exists(), isFalse);
  });
}
