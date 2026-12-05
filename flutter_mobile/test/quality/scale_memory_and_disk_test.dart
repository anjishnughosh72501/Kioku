import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/encrypted_envelope.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/models/entry_cursor.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';

void main() {
  late Directory tempRoot;
  late InMemorySecureStorage secureStorage;
  late KeyStore keyStore;
  late AppDatabase db;
  late EntryRepositoryImpl repo;
  late String phrase;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('kioku_scale_test_');
    secureStorage = InMemorySecureStorage();
    keyStore = KeyStore(
      storage: secureStorage,
      kiokuDirProvider: () async => tempRoot,
    );
    phrase = RecoveryService.instance.generateRecoveryPhrase();
    await keyStore.initialize(recoveryPhrase: phrase);
    db = AppDatabase(NativeDatabase.memory());
    repo = EntryRepositoryImpl(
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

  test('Handles 5,000 encrypted entries with bounded EntryCursor pagination', () async {
    final vaultKey = await keyStore.getVaultKey();
    final album = await repo.createAlbum('5K Archive');
    final baseTime = DateTime.utc(2026, 1, 1);

    await db.batch((batch) {
      final rows = List<EntriesCompanion>.generate(5000, (i) {
        final added = baseTime.add(Duration(seconds: i));
        final fileNameEnc = CryptoCore.instance.encryptText('img_$i.jpg', vaultKey);
        final dateEnc = CryptoCore.instance.encryptText('2026-01-01', vaultKey);
        return EntriesCompanion.insert(
          id: 'e_${i.toString().padLeft(5, '0')}',
          albumId: album.id,
          kind: 'image',
          mime: 'image/jpeg',
          fileName: '',
          fileNameEnc: Value(fileNameEnc),
          sizeBytes: 1024,
          mediaPath: 'vault/media/e_$i.enc',
          diaryDate: const Value(null),
          diaryDateEnc: Value(dateEnc),
          addedAt: added,
        );
      });
      batch.insertAll(db.entries, rows);
    });

    final page1 = await repo.watchEntries(albumId: album.id, limit: 40).first;
    expect(page1.length, 40);
    expect(page1.first.id, 'e_04999');

    final page2 = await repo
        .watchEntries(
          albumId: album.id,
          limit: 40,
          after: EntryCursor.fromEntry(page1.last),
        )
        .first;
    expect(page2.length, 40);
    expect(page2.first.id, 'e_04959');
  });

  test('Streams 32 MB video through EncryptedEnvelopeV2 and BackupService without whole-file buffering', () async {
    final vaultKey = await keyStore.getVaultKey();
    const totalBytes = 32 * 1024 * 1024;
    const chunkSize = 1024 * 1024;

    final encFile = File(p.join(tempRoot.path, 'vault', 'media', 'big_video.enc'));
    Stream<Uint8List> sourceStream() async* {
      for (int i = 0; i < totalBytes ~/ chunkSize; i++) {
        yield Uint8List.fromList(List<int>.filled(chunkSize, i % 251));
      }
    }

    await EncryptedEnvelopeV2.encryptStreamToFile(
      inputStream: sourceStream(),
      destinationFile: encFile,
      vaultKey: vaultKey,
    );

    final album = await repo.createAlbum('Videos');
    await db.into(db.entries).insert(
          EntriesCompanion.insert(
            id: 'vid_1',
            albumId: album.id,
            kind: 'video',
            mime: 'video/mp4',
            fileName: '',
            fileNameEnc: Value(CryptoCore.instance.encryptText('big.mp4', vaultKey)),
            sizeBytes: totalBytes,
            mediaPath: 'vault/media/big_video.enc',
            addedAt: DateTime.now().toUtc(),
          ),
        );

    final backupService = BackupService(
      database: db,
      keyStore: keyStore,
      customRootDir: tempRoot,
    );
    final backupFile = File(p.join(tempRoot.path, 'big_video.kiokubak'));
    final exportRes = await backupService.exportBackup(
      destinationFile: backupFile,
      recoveryPhrase: phrase,
    );
    expect(exportRes.entryCount, 1);

    final decTemp = File(p.join(tempRoot.path, 'dec_video.mp4'));
    await EncryptedEnvelopeV2.decryptToTempFile(
      sourceFile: encFile,
      tempDestinationFile: decTemp,
      vaultKey: vaultKey,
    );
    expect(await decTemp.length(), totalBytes);
  });

  test('Simulated low-disk/write failure cleans up partial temp files without corrupting vault', () async {
    final vaultKey = await keyStore.getVaultKey();
    final destFile = File(p.join(tempRoot.path, 'vault', 'media', 'fail.enc'));

    final failingStream = Stream<Uint8List>.fromFutures([
      Future.value(Uint8List.fromList([1, 2, 3, 4])),
      Future.error(const FileSystemException('No space left on device')),
    ]);

    await expectLater(
      EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: failingStream,
        destinationFile: destFile,
        vaultKey: vaultKey,
      ),
      throwsA(isA<FileSystemException>()),
    );

    expect(await destFile.exists(), isFalse);
    final mediaDir = destFile.parent;
    if (await mediaDir.exists()) {
      expect(mediaDir.listSync().where((f) => f.path.contains('.tmp.')), isEmpty);
    }
  });
}
