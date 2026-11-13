import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sodium_libs/src/platforms/sodium_windows.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/encrypted_envelope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SodiumWindows.registerWith();

  late Directory tempDir;
  late Uint8List vaultKey;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('envelope_test_');
    vaultKey = CryptoCore.instance.generateRandomKey();
  });

  tearDown(() {
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  group('Envelope V2 Streaming & Rejection Tests', () {
    test('50 MB stream roundtrip streams efficiently without full buffering', () async {
      final destFile = File('${tempDir.path}/large_50mb.enc');
      final decryptedFile = File('${tempDir.path}/large_50mb_decrypted.bin');

      const chunkCount = 50;
      const chunkSize = 1024 * 1024; // 1 MB per chunk

      // Generate a pattern chunk
      final patternChunk = Uint8List(chunkSize);
      for (int i = 0; i < chunkSize; i++) {
        patternChunk[i] = i % 251; // Prime pattern
      }

      // Stream 50 chunks of 1MB
      Stream<Uint8List> generateLargeStream() async* {
        for (int i = 0; i < chunkCount; i++) {
          yield patternChunk;
        }
      }

      // 1. Stream encrypt to file
      await EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: generateLargeStream(),
        destinationFile: destFile,
        vaultKey: vaultKey,
      );

      expect(destFile.existsSync(), isTrue);
      expect(destFile.lengthSync(), greaterThan(chunkCount * chunkSize));

      // 2. Stream decrypt to file
      await EncryptedEnvelopeV2.decryptToTempFile(
        sourceFile: destFile,
        tempDestinationFile: decryptedFile,
        vaultKey: vaultKey,
      );

      expect(decryptedFile.existsSync(), isTrue);
      expect(decryptedFile.lengthSync(), equals(chunkCount * chunkSize));

      // Verify content sampling at start, middle, and end
      final raf = await decryptedFile.open(mode: FileMode.read);
      try {
        final startBytes = await raf.read(100);
        expect(startBytes, equals(patternChunk.sublist(0, 100)));

        await raf.setPosition(25 * chunkSize);
        final midBytes = await raf.read(100);
        expect(midBytes, equals(patternChunk.sublist(0, 100)));

        await raf.setPosition(decryptedFile.lengthSync() - 100);
        final endBytes = await raf.read(100);
        expect(endBytes, equals(patternChunk.sublist(chunkSize - 100, chunkSize)));
      } finally {
        await raf.close();
      }
    });

    test('v1 envelope is rejected by v2 reader with clear error message', () async {
      final v1Blob = Uint8List.fromList([
        0x4B, 0x49, 0x4F, 0x31, // 'KIO1'
        0x00, 0x20, // key length
        ...List.filled(32, 1),
        ...List.filled(24, 2),
      ]);

      // 1. validateMagic directly
      expect(
        () => EncryptedEnvelopeV2.validateMagic(v1Blob),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported envelope version 1. Expected version 2.'),
          ),
        ),
      );

      // 2. decryptBytes with v1 blob
      expect(
        () => EncryptedEnvelopeV2.decryptBytes(blob: v1Blob, vaultKey: vaultKey),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported envelope version 1. Expected version 2.'),
          ),
        ),
      );

      // 3. openDecryptedStream with v1 file
      final v1File = File('${tempDir.path}/legacy_v1.enc');
      await v1File.writeAsBytes(v1Blob);

      expect(
        () => EncryptedEnvelopeV2.openDecryptedStream(
          sourceFile: v1File,
          vaultKey: vaultKey,
        ).toList(),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported envelope version 1. Expected version 2.'),
          ),
        ),
      );
    });

    test('encrypted caption and story roundtrip cleanly', () {
      const caption = 'A quiet morning by the Katsura river in Arashiyama';
      const story = 'The mist was rising over the bamboo groves. '
          'We arrived before the crowds, listening to the gentle murmur of the water. '
          'A heron stood still on the river stones, patient and timeless.';

      final encCaption = CryptoCore.instance.encryptText(caption, vaultKey);
      final encStory = CryptoCore.instance.encryptText(story, vaultKey);

      expect(encCaption.length, greaterThan(24));
      expect(encStory.length, greaterThan(24));

      final decCaption = CryptoCore.instance.decryptText(encCaption, vaultKey);
      final decStory = CryptoCore.instance.decryptText(encStory, vaultKey);

      expect(decCaption, equals(caption));
      expect(decStory, equals(story));
    });
  });
}
