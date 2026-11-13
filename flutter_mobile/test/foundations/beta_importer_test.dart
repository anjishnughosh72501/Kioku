import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium_libs/src/platforms/sodium_windows.dart';

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/encrypted_envelope.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/migration/beta_importer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumWindows.registerWith();

  late Directory tempDir;
  late AppDatabase db;
  late InMemorySecureStorage secureStorage;
  late KeyStore keyStore;
  late SharedPreferences prefs;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('beta_importer_test_');
    db = AppDatabase(NativeDatabase.memory());
    secureStorage = InMemorySecureStorage();
    keyStore = KeyStore(storage: secureStorage);
    await keyStore.initialize();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() async {
    await db.close();
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('BetaImporter Fixture Tests', () {
    test('successfully imports legacy local albums and v1 envelopes into Drift and Envelope v2', () async {
      const albumId = 'album_beta_kyoto';
      const objectId = 'mem_1720000000000_abc123';

      // 1. Setup legacy album key in KeyStore storage
      final legacyAlbumKey = CryptoCore.instance.generateRandomKey();
      final vaultKey = await keyStore.getVaultKey();
      final wrappedAlbumKey = CryptoCore.instance.wrapKey(legacyAlbumKey, vaultKey);
      await secureStorage.write(
        key: 'kioku_sec_coll_key_$albumId',
        value: base64Encode(wrappedAlbumKey.cipherText),
      );
      await secureStorage.write(
        key: 'kioku_sec_coll_nonce_$albumId',
        value: base64Encode(wrappedAlbumKey.nonce),
      );

      // 2. Setup SharedPreferences for legacy albums
      final legacyAlbumsJson = jsonEncode([
        {
          'id': albumId,
          'name': 'Kyoto Trip Beta',
          'createdAt': '2025-06-15T10:00:00.000Z',
        }
      ]);
      await prefs.setString(BetaImporter.kLegacyAlbumsKey, legacyAlbumsJson);

      // 3. Create v1 envelope on disk under Kioku/Albums/<albumId>/<objectId>.enc
      final albumsDir = Directory('${tempDir.path}/Albums/$albumId');
      albumsDir.createSync(recursive: true);
      final blobFile = File('${albumsDir.path}/$objectId.enc');

      // Create v1 encrypted media
      final fileKey = CryptoCore.instance.generateRandomKey();
      final wrappedFileKey = CryptoCore.instance.wrapKey(fileKey, legacyAlbumKey);

      final metadata = {
        'file_name': 'kyoto_garden.jpg',
        'mime_type': 'image/jpeg',
        'caption': 'Zen garden at Ryoan-ji',
        'taken_at': '2025-06-15T09:30:00.000Z',
        'size_bytes': 1024,
      };
      final encMeta = CryptoCore.instance.encryptMetadata(metadata, fileKey);

      // Media chunks
      final photoData = Uint8List.fromList(utf8.encode('High quality photo of Zen rock garden'));
      final encStream = CryptoCore.instance.encryptStream(Stream.value(photoData), fileKey);
      final cipherChunks = await encStream.toList();

      // Thumbnail
      final thumbData = Uint8List.fromList(utf8.encode('Thumbnail of Zen garden'));
      final encThumb = CryptoCore.instance.wrapKey(thumbData, fileKey);

      final v1Envelope = LegacyEnvelopeV1(
        objectId: objectId,
        wrappedFileKey: wrappedFileKey.cipherText,
        fileKeyNonce: wrappedFileKey.nonce,
        encryptedMetadata: encMeta.cipherText,
        metadataNonce: encMeta.nonce,
        encryptedThumbnail: encThumb.cipherText,
        thumbnailNonce: encThumb.nonce,
        cipherChunks: cipherChunks,
      );

      blobFile.writeAsBytesSync(v1Envelope.toBlob());
      expect(blobFile.existsSync(), isTrue);

      // 4. Run BetaImporter
      final importer = BetaImporter(
        database: db,
        prefs: prefs,
        keyStore: keyStore,
        customRootDir: tempDir,
      );

      expect(await importer.isImportNeeded(), isTrue);

      final summary = await importer.run();

      expect(summary.completed, isTrue);
      expect(summary.albumsImported, equals(1));
      expect(summary.entriesImported, equals(1));

      // 5. Verify Drift DB contents
      final albumRow = await (db.select(db.albums)..where((tbl) => tbl.id.equals(albumId))).getSingle();
      expect(albumRow.name, equals('Kyoto Trip Beta'));

      final entryRow = await (db.select(db.entries)..where((tbl) => tbl.id.equals(objectId))).getSingle();
      expect(entryRow.albumId, equals(albumId));
      expect(entryRow.fileName, equals('kyoto_garden.jpg'));
      expect(entryRow.capturedAt?.toUtc(), equals(DateTime.parse('2025-06-15T09:30:00.000Z')));

      // Verify decrypted caption
      expect(entryRow.captionEnc, isNotNull);
      final decryptedCaption = CryptoCore.instance.decryptText(entryRow.captionEnc!, vaultKey);
      expect(decryptedCaption, equals('Zen garden at Ryoan-ji'));

      // 6. Verify Envelope v2 media file exists and decrypts cleanly
      final newMediaFile = File('${tempDir.path}/${entryRow.mediaPath}');
      expect(newMediaFile.existsSync(), isTrue);

      final decryptedBytes = await EncryptedEnvelopeV2.decryptToMemory(
        sourceFile: newMediaFile,
        vaultKey: vaultKey,
      );
      expect(decryptedBytes, equals(photoData));

      // Verify thumbnail exists and decrypts cleanly
      expect(entryRow.thumbPath, isNotNull);
      final newThumbFile = File('${tempDir.path}/${entryRow.thumbPath!}');
      expect(newThumbFile.existsSync(), isTrue);

      final decryptedThumb = await EncryptedEnvelopeV2.decryptToMemory(
        sourceFile: newThumbFile,
        vaultKey: vaultKey,
      );
      expect(decryptedThumb, equals(thumbData));

      // 7. Verify old v1 blob was deleted
      expect(blobFile.existsSync(), isFalse);

      // 8. Verify completion flag in SharedPreferences
      expect(prefs.getBool(BetaImporter.kBetaImportCompletedKey), isTrue);
      expect(await importer.isImportNeeded(), isFalse);

      // 9. Resumability / Idempotency: Running again does nothing
      final secondSummary = await importer.run();
      expect(secondSummary.entriesImported, equals(0));
    });
  });
}
