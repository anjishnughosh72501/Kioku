import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/core/services/error_reporter.dart';
import 'package:flutter_mobile/core/services/temp_cache_service.dart';
import 'package:flutter_mobile/core/services/wipe_service.dart';
import 'package:flutter_mobile/core/theme/app_colors.dart';
import 'package:flutter_mobile/core/theme/app_typography.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempRoot;
  late Directory fakeCache;
  late Directory externalDir;
  late InMemorySecureStorage secureStorage;
  late KeyStore keyStore;
  late AppDatabase db;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('kioku_phase4_root_');
    fakeCache = await Directory.systemTemp.createTemp('kioku_phase4_cache_');
    externalDir = await Directory.systemTemp.createTemp('kioku_phase4_ext_');
    secureStorage = InMemorySecureStorage();
    keyStore = KeyStore(
      storage: secureStorage,
      kiokuDirProvider: () async => tempRoot,
    );
    await keyStore.initialize(
      recoveryPhrase: RecoveryService.instance.generateRecoveryPhrase(),
    );
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
    for (final d in [tempRoot, fakeCache, externalDir]) {
      if (await d.exists()) {
        await d.delete(recursive: true);
      }
    }
  });

  test('TempCacheService deletes cache copies but never deletes external user files', () async {
    final cachedFile = File(p.join(fakeCache.path, 'image_picker_123.jpg'));
    await cachedFile.writeAsBytes([1, 2, 3, 4], flush: true);

    final externalFile = File(p.join(externalDir.path, 'user_original.jpg'));
    await externalFile.writeAsBytes([5, 6, 7, 8], flush: true);

    expect(
      await TempCacheService.deleteIfInCache(cachedFile, cacheDirOverride: fakeCache),
      isTrue,
    );
    expect(await cachedFile.exists(), isFalse);

    expect(
      await TempCacheService.deleteIfInCache(externalFile, cacheDirOverride: fakeCache),
      isFalse,
    );
    expect(await externalFile.exists(), isTrue);
  });

  test('TempCacheService.clearCacheAtStartup sweeps video cache and media temp files', () async {
    final videoCacheDir = Directory(p.join(fakeCache.path, 'kioku_video_cache'));
    await videoCacheDir.create(recursive: true);
    await File(p.join(videoCacheDir.path, 'dec.mp4')).writeAsBytes([1, 2, 3]);
    await File(p.join(fakeCache.path, 'scaled_photo.jpg')).writeAsBytes([4, 5, 6]);
    await File(p.join(fakeCache.path, 'image_picker_999.png')).writeAsBytes([7, 8, 9]);

    final swept = await TempCacheService.clearCacheAtStartup(cacheDirOverride: fakeCache);
    expect(swept, 3);
    expect(await videoCacheDir.exists(), isFalse);
    expect(await File(p.join(fakeCache.path, 'scaled_photo.jpg')).exists(), isFalse);
    expect(await File(p.join(fakeCache.path, 'image_picker_999.png')).exists(), isFalse);
  });

  test('WipeService.deleteAllData erases DB rows, vault files, cache, lock state, and keys', () async {
    final repo = EntryRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customRootDir: tempRoot,
    );
    final album = await repo.createAlbum('Private Trip');
    final photo = File(p.join(externalDir.path, 'trip.jpg'));
    await photo.writeAsBytes([10, 20, 30, 40], flush: true);
    await repo.addEntry(albumId: album.id, file: photo);

    await db.into(db.appSettings).insert(
          AppSettingsCompanion.insert(key: 'username', value: 'Tester'),
        );
    await File(p.join(fakeCache.path, 'cached.mp4')).writeAsBytes([99], flush: true);

    AppLockService.instance.resetForTesting(storage: secureStorage);
    await AppLockService.instance.setPin('12345');
    ErrorReporter.instance.recordError('Test scrubbed error', null);

    expect(await keyStore.hasVaultKey(), isTrue);
    expect(AppLockService.instance.isEnabled, isTrue);

    await WipeService.deleteAllData(
      database: db,
      keyStore: keyStore,
      lockService: AppLockService.instance,
      customRootDir: tempRoot,
      customCacheDir: fakeCache,
    );

    expect(await db.select(db.albums).get(), isEmpty);
    expect(await db.select(db.entries).get(), isEmpty);
    expect(await db.select(db.appSettings).get(), isEmpty);
    expect(await Directory(p.join(tempRoot.path, 'vault')).exists(), isFalse);
    expect(await File(p.join(fakeCache.path, 'cached.mp4')).exists(), isFalse);
    expect(await keyStore.hasVaultKey(), isFalse);
    expect(AppLockService.instance.isEnabled, isFalse);
    expect(ErrorReporter.instance.logs, isEmpty);
  });

  test('GoogleFonts builds typography cleanly with runtime fetching disabled', () {
    GoogleFonts.config.allowRuntimeFetching = false;
    final typography = AppTypography.fromColors(AppColors.coffeeLight);
    expect(typography.body.fontSize, 14);
    expect(GoogleFonts.config.allowRuntimeFetching, isFalse);
  });
}
