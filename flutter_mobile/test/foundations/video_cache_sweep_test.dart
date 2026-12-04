import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';
import 'package:flutter_mobile/features/media_viewer/presentation/screens/video_player_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  late Directory tempDir;
  late Directory kiokuDir;
  late Directory videoCacheDir;
  late AppDatabase db;
  late KeyStore keyStore;
  late EntryRepositoryImpl repository;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    AppLockService.instance.resetForTesting();

    tempDir = await Directory.systemTemp.createTemp('kioku_vid_cache_test_');
    kiokuDir = Directory('${tempDir.path}/kioku')..createSync(recursive: true);
    videoCacheDir = Directory('${tempDir.path}/cache/kioku_video_cache')
      ..createSync(recursive: true);

    db = AppDatabase(NativeDatabase.memory());
    keyStore = KeyStore(
      storage: InMemorySecureStorage(),
      kiokuDirProvider: () async => kiokuDir,
    );
    await keyStore.initialize();

    repository = EntryRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customRootDir: kiokuDir,
      customVideoCacheDir: videoCacheDir,
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('decryptVideoToTemp writes to dedicated videoCacheDir and sweepStaleTempVideos deletes it', () async {
    final album = await repository.createAlbum('Videos');
    final sampleVideo = File('${tempDir.path}/sample.mp4')
      ..writeAsBytesSync(Uint8List.fromList(List.generate(64, (i) => i)));

    final entry = await repository.addEntry(albumId: album.id, file: sampleVideo);
    final decrypted = await repository.decryptVideoToTemp(entry.id);

    expect(decrypted.existsSync(), isTrue);
    expect(decrypted.parent.path, equals(videoCacheDir.path));
    expect(Directory('${kiokuDir.path}/temp').existsSync(), isFalse);

    await VideoPlayerScreen.sweepStaleTempVideos(videoCacheDir);
    expect(decrypted.existsSync(), isFalse);
  });

  test('AppLockService.lock() invokes registered onLock callback to sweep video cache', () async {
    await AppLockService.instance.init();
    await AppLockService.instance.setPin('1234');

    var swept = false;
    AppLockService.instance.onLock = () async {
      await VideoPlayerScreen.sweepStaleTempVideos(videoCacheDir);
      swept = true;
    };

    final staleFile = File('${videoCacheDir.path}/entry_1_decrypted.mp4')
      ..writeAsBytesSync([1, 2, 3, 4]);
    expect(staleFile.existsSync(), isTrue);

    AppLockService.instance.lock();
    // Allow async onLock microtask to complete
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(swept, isTrue);
    expect(staleFile.existsSync(), isFalse);
  });
}
