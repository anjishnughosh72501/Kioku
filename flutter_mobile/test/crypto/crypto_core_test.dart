import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sodium_libs/src/platforms/sodium_windows.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/encrypted_envelope.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumWindows.registerWith();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  group('CryptoCore Primitives', () {
    test('generateRandomKey returns 32 random bytes', () {
      final key1 = CryptoCore.instance.generateRandomKey();
      final key2 = CryptoCore.instance.generateRandomKey();
      expect(key1.length, equals(32));
      expect(key2.length, equals(32));
      expect(key1, isNot(equals(key2)));
    });

    test('wrapKey and unwrapKey roundtrip cleanly', () {
      final plainKey = CryptoCore.instance.generateRandomKey();
      final wrappingKey = CryptoCore.instance.generateRandomKey();

      final wrapped = CryptoCore.instance.wrapKey(plainKey, wrappingKey);
      expect(wrapped.cipherText.length, greaterThan(32)); // 32 + 16 auth tag
      expect(wrapped.nonce.length, equals(24));

      final unwrapped = CryptoCore.instance.unwrapKey(
        wrapped.cipherText,
        wrapped.nonce,
        wrappingKey,
      );
      expect(unwrapped, equals(plainKey));
    });

    test('unwrapKey fails with wrong wrapping key', () {
      final plainKey = CryptoCore.instance.generateRandomKey();
      final key1 = CryptoCore.instance.generateRandomKey();
      final key2 = CryptoCore.instance.generateRandomKey();

      final wrapped = CryptoCore.instance.wrapKey(plainKey, key1);
      expect(
        () => CryptoCore.instance.unwrapKey(wrapped.cipherText, wrapped.nonce, key2),
        throwsA(isA<Exception>()),
      );
    });

    test('encryptStream and decryptStream streamingly encrypt chunks', () async {
      final fileKey = CryptoCore.instance.generateRandomKey();
      final chunk1 = Uint8List.fromList(utf8.encode('Photo Header Chunk 1'));
      final chunk2 = Uint8List.fromList(utf8.encode('Photo Body Chunk 2'));
      final chunk3 = Uint8List.fromList(utf8.encode('Photo Tail Chunk 3'));

      final inStream = Stream.fromIterable([chunk1, chunk2, chunk3]);
      final encryptedStream = CryptoCore.instance.encryptStream(inStream, fileKey);
      final encryptedChunks = await encryptedStream.toList();

      expect(encryptedChunks.length, greaterThanOrEqualTo(3));

      final decryptedStream = CryptoCore.instance.decryptStream(
        Stream.fromIterable(encryptedChunks),
        fileKey,
      );
      final decryptedChunks = await decryptedStream.toList();

      expect(decryptedChunks.length, equals(3));
      expect(utf8.decode(decryptedChunks[0]), equals('Photo Header Chunk 1'));
      expect(utf8.decode(decryptedChunks[1]), equals('Photo Body Chunk 2'));
      expect(utf8.decode(decryptedChunks[2]), equals('Photo Tail Chunk 3'));
    });

    test('encryptMetadata and decryptMetadata preserve full map structure', () {
      final fileKey = CryptoCore.instance.generateRandomKey();
      final meta = {
        'caption': 'Sunset over Kyoto',
        'taken_at': '2026-09-15T22:30:00Z',
        'uploader_name': 'Rick',
        'width': 4032,
      };

      final enc = CryptoCore.instance.encryptMetadata(meta, fileKey);
      final dec = CryptoCore.instance.decryptMetadata(
        enc.cipherText,
        enc.nonce,
        fileKey,
      );

      expect(dec['caption'], equals('Sunset over Kyoto'));
      expect(dec['taken_at'], equals('2026-09-15T22:30:00Z'));
      expect(dec['uploader_name'], equals('Rick'));
      expect(dec['width'], equals(4032));
    });

    test('encryptText and decryptText roundtrip cleanly', () {
      final vaultKey = CryptoCore.instance.generateRandomKey();
      const caption = 'A peaceful walk in the Bamboo Forest of Arashiyama.';

      final enc = CryptoCore.instance.encryptText(caption, vaultKey);
      expect(enc.length, greaterThan(24)); // 24 nonce + ciphertext

      final dec = CryptoCore.instance.decryptText(enc, vaultKey);
      expect(dec, equals(caption));
    });
  });

  group('EncryptedEnvelope Serialization', () {
    test('LegacyEnvelopeV1 parses legacy v1 blob correctly', () {
      final envelope = LegacyEnvelopeV1(
        objectId: 'media_test_123',
        wrappedFileKey: Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]),
        fileKeyNonce: Uint8List(24)..fillRange(0, 24, 9),
        encryptedMetadata: Uint8List.fromList([10, 11, 12, 13]),
        metadataNonce: Uint8List(24)..fillRange(0, 24, 14),
        encryptedThumbnail: Uint8List.fromList([20, 21, 22]),
        thumbnailNonce: Uint8List(24)..fillRange(0, 24, 23),
        cipherChunks: [
          Uint8List.fromList([30, 31, 32]),
          Uint8List.fromList([33, 34, 35]),
        ],
      );

      // Build v1 blob
      final bdata = ByteData(4 + 2 + 8 + 24 + 4 + 4 + 24 + 1 + 4 + 24 + 3 + 4 + 4 + 3 + 4 + 3);
      final bytes = Uint8List(bdata.lengthInBytes);
      int offset = 0;
      bytes.setRange(offset, offset + 4, LegacyEnvelopeV1.magicBytes);
      offset += 4;
      ByteData.sublistView(bytes).setUint16(offset, 8);
      offset += 2;
      bytes.setRange(offset, offset + 8, envelope.wrappedFileKey);
      offset += 8;
      bytes.setRange(offset, offset + 24, envelope.fileKeyNonce);
      offset += 24;
      ByteData.sublistView(bytes).setUint32(offset, 4);
      offset += 4;
      bytes.setRange(offset, offset + 4, envelope.encryptedMetadata);
      offset += 4;
      bytes.setRange(offset, offset + 24, envelope.metadataNonce);
      offset += 24;
      bytes[offset] = 1;
      offset += 1;
      ByteData.sublistView(bytes).setUint32(offset, 3);
      offset += 4;
      bytes.setRange(offset, offset + 24, envelope.thumbnailNonce!);
      offset += 24;
      bytes.setRange(offset, offset + 3, envelope.encryptedThumbnail!);
      offset += 3;
      ByteData.sublistView(bytes).setUint32(offset, 2);
      offset += 4;
      ByteData.sublistView(bytes).setUint32(offset, 3);
      offset += 4;
      bytes.setRange(offset, offset + 3, envelope.cipherChunks[0]);
      offset += 3;
      ByteData.sublistView(bytes).setUint32(offset, 3);
      offset += 4;
      bytes.setRange(offset, offset + 3, envelope.cipherChunks[1]);
      offset += 3;

      final restored = LegacyEnvelopeV1.fromBlob(bytes, objectId: 'media_test_123');
      expect(restored.objectId, equals('media_test_123'));
      expect(restored.wrappedFileKey, equals(envelope.wrappedFileKey));
      expect(restored.fileKeyNonce, equals(envelope.fileKeyNonce));
      expect(restored.encryptedMetadata, equals(envelope.encryptedMetadata));
      expect(restored.metadataNonce, equals(envelope.metadataNonce));
      expect(restored.encryptedThumbnail, equals(envelope.encryptedThumbnail));
      expect(restored.thumbnailNonce, equals(envelope.thumbnailNonce));
      expect(restored.cipherChunks.length, equals(2));
    });

    test('EncryptedEnvelopeV2 in-memory roundtrip', () async {
      final vaultKey = CryptoCore.instance.generateRandomKey();
      final sampleData = Uint8List.fromList(utf8.encode('Hello Envelope V2 with streaming encryption!'));

      final blob = await EncryptedEnvelopeV2.encryptBytes(
        plainBytes: sampleData,
        vaultKey: vaultKey,
      );

      final decrypted = await EncryptedEnvelopeV2.decryptBytes(
        blob: blob,
        vaultKey: vaultKey,
      );

      expect(decrypted, equals(sampleData));
    });
  });

  group('RecoveryService & KeyStore', () {
    test('RecoveryService generates valid 24-word phrase and recovers master key', () {
      final masterKey = CryptoCore.instance.generateRandomKey();
      final phrase = RecoveryService.instance.generateRecoveryPhrase();
      expect(RecoveryService.instance.validatePhrase(phrase), isTrue);

      final recoveryKey = RecoveryService.instance.phraseToKey(phrase);
      final recoveryBlob = RecoveryService.instance.createRecoveryBlob(masterKey, recoveryKey);

      final recovered = RecoveryService.instance.recoverMasterKey(
        phrase: phrase,
        encryptedMasterKey: recoveryBlob.encryptedMasterKey,
        nonce: recoveryBlob.nonce,
      );

      expect(recovered, equals(masterKey));
    });

    test('KeyStore initialize and vaultKey persistence', () async {
      final inMemoryStorage = InMemorySecureStorage();
      final keyStore = KeyStore(storage: inMemoryStorage);

      expect(await keyStore.hasVaultKey(), isFalse);

      await keyStore.initialize();
      expect(await keyStore.hasVaultKey(), isTrue);

      final vaultKey = await keyStore.getVaultKey();
      expect(vaultKey.length, equals(32));

      // Durable persistence across KeyStore instances
      final secondKeyStore = KeyStore(storage: inMemoryStorage);
      final restoredVaultKey = await secondKeyStore.getVaultKey();
      expect(restoredVaultKey, equals(vaultKey));
    });
  });
}
