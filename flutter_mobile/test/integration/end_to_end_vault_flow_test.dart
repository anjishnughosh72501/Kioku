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
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/services/backup_service.dart';
import 'package:flutter_mobile/core/services/local_settings_service.dart';
import 'package:flutter_mobile/core/services/wipe_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory backupDir;
  late InMemorySecureStorage secureStorage;
  late KeyStore keyStore;
  late AppDatabase db;
  late EntryRepositoryImpl repo;
  late BackupService backupService;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('kioku_e2e_root_');
    backupDir = await Directory.systemTemp.createTemp('kioku_e2e_bak_');
    secureStorage = InMemorySecureStorage();
    keyStore = KeyStore(
      storage: secureStorage,
      kiokuDirProvider: () async => tempRoot,
    );
    db = AppDatabase(NativeDatabase.memory());
    LocalSettingsService.instance.attachDatabase(db);
    AppLockService.instance.resetForTesting(storage: secureStorage);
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
    for (final d in [tempRoot, backupDir]) {
      if (await d.exists()) {
        await d.delete(recursive: true);
      }
    }
  });

  test('End-to-end vault lifecycle: onboarding -> add -> bulk import -> view -> edit -> delete -> lock -> backup -> wipe -> restore', () async {
    // 1. Onboarding: initialize vault + 24-word recovery phrase + username
    final phrase = RecoveryService.instance.generateRecoveryPhrase();
    await keyStore.initialize(recoveryPhrase: phrase);
    await LocalSettingsService.instance.setString('kioku_username', 'Kana');
    await LocalSettingsService.instance.setBool('has_completed_onboarding', true);
    expect(await LocalSettingsService.instance.getString('kioku_username'), 'Kana');

    // 2. Add single entry with details
    final album = await repo.createAlbum('Tokyo Journal');
    final photo1Bytes = Uint8List.fromList(List<int>.generate(2048, (i) => (i * 3) % 256));
    final photo1 = File(p.join(tempRoot.path, 'shibuya.jpg'))..writeAsBytesSync(photo1Bytes);
    final added = await repo.addEntry(
      albumId: album.id,
      file: photo1,
      details: EntryDetails(
        date: DateTime(2026, 10, 1),
        caption: 'Shibuya Crossing',
        story: 'Rainy evening neon reflections.',
      ),
    );

    // 3. Bulk import 3 entries
    final bulkFiles = <File>[];
    for (int i = 0; i < 3; i++) {
      final f = File(p.join(tempRoot.path, 'bulk_$i.jpg'));
      await f.writeAsBytes(Uint8List.fromList(List<int>.filled(512, i + 10)));
      bulkFiles.add(f);
    }
    final importEvents = await repo.importMany(albumId: album.id, files: bulkFiles).toList();
    expect(importEvents.last.completed, 3);
    expect(importEvents.last.failed, 0);

    // 4. View entries & decrypt media
    final allEntries = await repo.watchEntries(albumId: album.id).first;
    expect(allEntries.length, 4);
    expect(await repo.mediaBytes(added.id), equals(photo1Bytes));

    // 5. Edit details
    await repo.updateDetails(
      added.id,
      EntryDetails(
        date: DateTime(2026, 10, 2),
        caption: 'Updated Shibuya',
        story: 'Edited story content.',
      ),
    );
    final updated = await repo.getEntry(added.id);
    expect(updated?.caption, 'Updated Shibuya');
    expect(updated?.story, 'Edited story content.');

    // 6. Delete one bulk entry
    final toDelete = allEntries.firstWhere((e) => e.id != added.id);
    await repo.deleteEntry(toDelete.id);
    expect((await repo.watchEntries(albumId: album.id).first).length, 3);

    // 7. App Lock: enable PIN, simulate cold start lock, unlock with PIN
    await AppLockService.instance.setPin('54321');
    AppLockService.instance.resetForTesting(storage: secureStorage);
    await AppLockService.instance.init();
    expect(AppLockService.instance.isLocked, isTrue);
    expect(await AppLockService.instance.verifyPin('54321'), isTrue);
    AppLockService.instance.unlock();
    expect(AppLockService.instance.isLocked, isFalse);

    // 8. Export encrypted backup
    final backupFile = File(p.join(backupDir.path, 'e2e_backup.kiokubak'));
    final exportRes = await backupService.exportBackup(
      destinationFile: backupFile,
      recoveryPhrase: phrase,
    );
    expect(exportRes.albumCount, 1);
    expect(exportRes.entryCount, 3);

    // 9. Wipe all data
    await WipeService.deleteAllData(
      database: db,
      keyStore: keyStore,
      lockService: AppLockService.instance,
      customRootDir: tempRoot,
    );
    expect(await keyStore.hasVaultKey(), isFalse);
    expect(await db.select(db.albums).get(), isEmpty);
    expect(await db.select(db.entries).get(), isEmpty);

    // 10. Restore from backup
    final restoreRes = await backupService.restoreBackup(
      backupFile: backupFile,
      recoveryPhrase: phrase,
    );
    expect(restoreRes.albumCount, 1);
    expect(restoreRes.entryCount, 3);

    final restoredAlbums = await repo.watchAlbums().first;
    expect(restoredAlbums.single.name, 'Tokyo Journal');
    final restoredEntries = await repo.watchEntries().first;
    expect(restoredEntries.length, 3);
    final restoredEdited = restoredEntries.firstWhere((e) => e.id == added.id);
    expect(restoredEdited.caption, 'Updated Shibuya');
    expect(restoredEdited.story, 'Edited story content.');
    expect(await repo.mediaBytes(added.id), equals(photo1Bytes));
  });
}
