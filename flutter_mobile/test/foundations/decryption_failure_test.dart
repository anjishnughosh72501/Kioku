import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  late Directory tempDir;
  late AppDatabase db;
  late KeyStore keyStore;
  late EntryRepositoryImpl repository;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('kioku_dec_fail_test_');
    db = AppDatabase(NativeDatabase.memory());
    keyStore = KeyStore(
      storage: InMemorySecureStorage(),
      kiokuDirProvider: () async => tempDir,
    );
    await keyStore.initialize();

    repository = EntryRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customRootDir: tempDir,
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Decryption failure is surfaced on DiaryEntry and updateDetails preserves undecryptable fields', () async {
    final album = await repository.createAlbum('Journal');
    final sampleImg = File('${tempDir.path}/photo.jpg')
      ..writeAsBytesSync(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]));

    final created = await repository.addEntry(
      albumId: album.id,
      file: sampleImg,
      details: const EntryDetails(
        caption: 'Original Caption',
        story: 'Original Story',
      ),
    );

    // Replace captionEnc with ciphertext encrypted under a different key
    final otherKey = CryptoCore.instance.generateRandomKey();
    final foreignCaptionEnc = CryptoCore.instance.encryptText('Other Key Caption', otherKey);
    await (db.update(db.entries)..where((t) => t.id.equals(created.id))).write(
      EntriesCompanion(captionEnc: Value(foreignCaptionEnc)),
    );

    // 1. Reading the entry must surface captionDecryptFailed == true
    final loaded = await repository.getEntry(created.id);
    expect(loaded, isNotNull);
    expect(loaded!.captionDecryptFailed, isTrue);
    expect(loaded.caption, isNull);
    expect(loaded.storyDecryptFailed, isFalse);
    expect(loaded.story, equals('Original Story'));

    // 2. Updating details must NOT overwrite the undecryptable captionEnc
    await repository.updateDetails(
      created.id,
      const EntryDetails(
        caption: null,
        story: 'Updated Story',
      ),
    );

    final rowAfter = await (db.select(db.entries)
          ..where((t) => t.id.equals(created.id)))
        .getSingle();
    expect(rowAfter.captionEnc, equals(foreignCaptionEnc));

    final loadedAfter = await repository.getEntry(created.id);
    expect(loadedAfter!.story, equals('Updated Story'));
    expect(loadedAfter.captionDecryptFailed, isTrue);
  });
}
