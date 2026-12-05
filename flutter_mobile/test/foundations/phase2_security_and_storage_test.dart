import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/sodium_test_helper.dart';
import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/encrypted_envelope.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/crypto/recovery_service.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/repositories/entry_repository_impl.dart';
import 'package:flutter_mobile/core/services/app_lock_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  group('Phase 2: Key Hierarchy v2 & Secure Storage', () {
    test('Fresh KeyStore generates random vaultKey distinct from recoveryKey', () async {
      final storage = InMemorySecureStorage();
      final ks = KeyStore(storage: storage)..hasExistingDataOverride = () => false;
      await ks.initialize();

      final vaultKey = await ks.getVaultKey();
      final phrase = await ks.getRecoveryPhrase();
      final recoveryKey = RecoveryService.instance.phraseToKey(phrase);

      expect(vaultKey.length, equals(32));
      expect(vaultKey, isNot(equals(recoveryKey)));
      expect(await storage.read(key: 'kioku_sec_key_version'), equals('2'));
      expect(await storage.containsKey(key: 'kioku_sec_master_key'), isFalse);
    });

    test('Safe migration from v1 raw vault key to v2 wrapped key hierarchy', () async {
      final storage = InMemorySecureStorage();
      final phrase = RecoveryService.instance.generateRecoveryPhrase();
      final v1Key = RecoveryService.instance.phraseToKey(phrase);
      final encPhrase = CryptoCore.instance.encryptMetadata({'phrase': phrase}, v1Key);

      await storage.write(key: 'kioku_sec_master_key', value: base64Encode(v1Key));
      await storage.write(
        key: 'kioku_sec_rec_phrase_enc',
        value: base64Encode(encPhrase.cipherText),
      );
      await storage.write(
        key: 'kioku_sec_rec_phrase_nonce',
        value: base64Encode(encPhrase.nonce),
      );
      // Simulate interrupted migration: partial device key without version='2'
      await storage.write(
        key: 'kioku_sec_device_key',
        value: base64Encode(CryptoCore.instance.generateRandomKey()),
      );

      final ks = KeyStore(storage: storage);
      final migratedKey = await ks.getVaultKey();

      expect(migratedKey, equals(v1Key));
      expect(await storage.read(key: 'kioku_sec_key_version'), equals('2'));
      expect(await storage.containsKey(key: 'kioku_sec_master_key'), isFalse);
      expect(await storage.containsKey(key: 'kioku_sec_recovery_blob'), isTrue);
    });

    test('FlutterSecureStorageWrapper does not fall back to in-memory map on MissingPluginException', () async {
      final wrapper = FlutterSecureStorageWrapper();
      await expectLater(
        () => wrapper.read(key: 'any_key'),
        throwsA(isA<MissingPluginException>()),
      );
    });
  });

  group('Phase 2: Argon2id PIN, Legacy Upgrade & Biometrics', () {
    test('setPin hashes with Argon2id and legacy SHA-256 upgrades on verify', () async {
      final storage = InMemorySecureStorage();
      AppLockService.instance.resetForTesting(storage: storage);
      await AppLockService.instance.init();

      await AppLockService.instance.setPin('123456');
      final storedHash = await storage.read(key: 'kioku_app_lock_pin_hash');
      expect(storedHash, isNotNull);
      expect(storedHash!.startsWith(r'$argon2'), isTrue);
      expect(await AppLockService.instance.verifyPin('123456'), isTrue);
      expect(await AppLockService.instance.verifyPin('654321'), isFalse);

      // Simulate legacy SHA-256 PIN
      const salt = 'legacy_salt';
      final legacyHash = sha256.convert(utf8.encode('$salt:4321')).toString();
      await storage.write(key: 'kioku_app_lock_pin_salt', value: salt);
      await storage.write(key: 'kioku_app_lock_pin_hash', value: legacyHash);
      await storage.delete(key: 'kioku_app_lock_pin_hash_version');

      expect(await AppLockService.instance.verifyPin('4321'), isTrue);
      final upgradedHash = await storage.read(key: 'kioku_app_lock_pin_hash');
      expect(upgradedHash!.startsWith(r'$argon2'), isTrue);
    });

    test('Biometric unlock works when enabled and authenticated', () async {
      final storage = InMemorySecureStorage();
      AppLockService.instance.resetForTesting(storage: storage);
      await AppLockService.instance.init();
      await AppLockService.instance.setPin('1234');
      await AppLockService.instance.setBiometricEnabled(true);
      AppLockService.instance.lock();
      expect(AppLockService.instance.isLocked, isTrue);

      AppLockService.instance.biometricAuthenticator = () async => false;
      expect(await AppLockService.instance.unlockWithBiometrics(), isFalse);
      expect(AppLockService.instance.isLocked, isTrue);

      AppLockService.instance.biometricAuthenticator = () async => true;
      expect(await AppLockService.instance.unlockWithBiometrics(), isTrue);
      expect(AppLockService.instance.isLocked, isFalse);
    });
  });

  group('Phase 2: Encrypted DB Columns, Tamper Detection & Orphan Cleanup', () {
    late Directory tempDir;
    late AppDatabase db;
    late KeyStore keyStore;
    late EntryRepositoryImpl repo;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('kioku_p2_db_test_');
      db = AppDatabase(NativeDatabase.memory());
      keyStore = KeyStore(
        storage: InMemorySecureStorage(),
        kiokuDirProvider: () async => tempDir,
      );
      await keyStore.initialize();
      repo = EntryRepositoryImpl(
        database: db,
        keyStore: keyStore,
        customRootDir: tempDir,
      );
    });

    tearDown(() async {
      await db.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test('New albums and entries store encrypted metadata and scrub plaintext columns', () async {
      final album = await repo.createAlbum('Secret Kyoto');
      final file = File('${tempDir.path}/secret_photo.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);
      final entry = await repo.addEntry(
        albumId: album.id,
        file: file,
        details: EntryDetails(
          date: DateTime(2026, 5, 10),
          caption: 'Hidden Temple',
        ),
      );

      final rawAlbum = await (db.select(db.albums)..where((t) => t.id.equals(album.id))).getSingle();
      expect(rawAlbum.name, isEmpty);
      expect(rawAlbum.nameEnc, isNotNull);

      final rawEntry = await (db.select(db.entries)..where((t) => t.id.equals(entry.id))).getSingle();
      expect(rawEntry.fileName, isEmpty);
      expect(rawEntry.fileNameEnc, isNotNull);
      expect(rawEntry.diaryDate, isNull);
      expect(rawEntry.diaryDateEnc, isNotNull);

      final loaded = await repo.getEntry(entry.id);
      expect(loaded!.fileName, equals('secret_photo.jpg'));
      expect(loaded.diaryDate, equals('2026-05-10'));
      expect(loaded.caption, equals('Hidden Temple'));
    });

    test('v1 plaintext DB rows migrate cleanly to encrypted columns on first read', () async {
      final now = DateTime(2026, 4, 1);
      await db.into(db.albums).insert(
        AlbumsCompanion(
          id: const Value('alb_v1'),
          name: const Value('Legacy Album'),
          createdAt: Value(now),
        ),
      );
      await db.into(db.entries).insert(
        EntriesCompanion(
          id: const Value('ent_v1'),
          albumId: const Value('alb_v1'),
          kind: const Value('image'),
          mime: const Value('image/jpeg'),
          fileName: const Value('legacy_pic.jpg'),
          sizeBytes: const Value(123),
          mediaPath: const Value('vault/media/ent_v1.enc'),
          diaryDate: const Value('2025-12-25'),
          capturedAt: Value(now),
          addedAt: Value(now),
        ),
      );

      final albums = await repo.watchAlbums().first;
      expect(albums.single.name, equals('Legacy Album'));

      final loaded = await repo.getEntry('ent_v1');
      expect(loaded!.fileName, equals('legacy_pic.jpg'));
      expect(loaded.diaryDate, equals('2025-12-25'));

      // Plaintext columns must now be scrubbed
      final rawAlbum = await (db.select(db.albums)..where((t) => t.id.equals('alb_v1'))).getSingle();
      expect(rawAlbum.name, isEmpty);
      final rawEntry = await (db.select(db.entries)..where((t) => t.id.equals('ent_v1'))).getSingle();
      expect(rawEntry.fileName, isEmpty);
      expect(rawEntry.diaryDate, isNull);
      expect(rawEntry.capturedAt, isNull);
    });

    test('Envelope v2 rejects truncation, bit flips, wrong key, reordered chunks, and oversized lengths', () async {
      final key = CryptoCore.instance.generateRandomKey();
      final wrongKey = CryptoCore.instance.generateRandomKey();
      final plain = Uint8List.fromList(List.generate(200000, (i) => i % 251));
      final encFile = File('${tempDir.path}/payload.enc');

      await EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: Stream.fromIterable([
          plain.sublist(0, 70000),
          plain.sublist(70000, 140000),
          plain.sublist(140000),
        ]),
        destinationFile: encFile,
        vaultKey: key,
      );

      final originalBytes = encFile.readAsBytesSync();

      // 1. Wrong key
      await expectLater(
        () => EncryptedEnvelopeV2.decryptToMemory(sourceFile: encFile, vaultKey: wrongKey),
        throwsA(anything),
      );

      // 2. Truncated mid-file
      final truncFile = File('${tempDir.path}/trunc.enc')
        ..writeAsBytesSync(originalBytes.sublist(0, originalBytes.length - 20));
      await expectLater(
        () => EncryptedEnvelopeV2.decryptToMemory(sourceFile: truncFile, vaultKey: key),
        throwsA(anything),
      );

      // 3. Bit flip in ciphertext
      final flipped = Uint8List.fromList(originalBytes);
      flipped[flipped.length - 10] ^= 0xFF;
      final flippedFile = File('${tempDir.path}/flipped.enc')..writeAsBytesSync(flipped);
      await expectLater(
        () => EncryptedEnvelopeV2.decryptToMemory(sourceFile: flippedFile, vaultKey: key),
        throwsA(anything),
      );

      // 4. Oversized wrapped key length (> maxWrappedKeyBytes)
      final badKeyLen = Uint8List.fromList(originalBytes);
      ByteData.sublistView(badKeyLen).setUint16(4, 1024);
      final badKeyLenFile = File('${tempDir.path}/badkeylen.enc')..writeAsBytesSync(badKeyLen);
      await expectLater(
        () => EncryptedEnvelopeV2.decryptToMemory(sourceFile: badKeyLenFile, vaultKey: key),
        throwsA(isA<FormatException>()),
      );

      // 5. Reordered chunks (swap chunk 1 and chunk 2)
      final inMem = await EncryptedEnvelopeV2.encryptBytes(plainBytes: plain, vaultKey: key);
      final bd = ByteData.sublistView(inMem);
      final kLen = bd.getUint16(4);
      var off = 4 + 2 + kLen + 24;
      final c1Len = bd.getUint32(off);
      final c1Start = off;
      final c1End = off + 4 + c1Len;
      final c2Start = c1End;
      if (c2Start + 4 <= inMem.length) {
        final c2Len = bd.getUint32(c2Start);
        final c2End = c2Start + 4 + c2Len;
        final reordered = BytesBuilder()
          ..add(inMem.sublist(0, c1Start))
          ..add(inMem.sublist(c2Start, c2End))
          ..add(inMem.sublist(c1Start, c1End))
          ..add(inMem.sublist(c2End));
        await expectLater(
          () => EncryptedEnvelopeV2.decryptBytes(blob: reordered.toBytes(), vaultKey: key),
          throwsA(anything),
        );
      }
    });

    test('cleanupOrphans removes .tmp. and unreferenced .enc files only', () async {
      final album = await repo.createAlbum('Orphan Test');
      final file = File('${tempDir.path}/keep.jpg')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xD9]);
      final entry = await repo.addEntry(albumId: album.id, file: file);

      final tmpFile = File('${tempDir.path}/vault/media/leftover.enc.tmp.123456')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      final orphanEnc = File('${tempDir.path}/vault/media/orphan_entry.enc')
        ..writeAsBytesSync([4, 5, 6]);
      final keptEnc = File('${tempDir.path}/${entry.mediaPath}');

      final removed = await repo.cleanupOrphans();
      expect(removed, equals(2));
      expect(tmpFile.existsSync(), isFalse);
      expect(orphanEnc.existsSync(), isFalse);
      expect(keptEnc.existsSync(), isTrue);
    });
  });
}
