import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/errors/app_exceptions.dart';
import 'package:flutter_mobile/core/storage/local_storage_paths.dart';
import 'package:flutter_mobile/features/downloads/domain/models/download_models.dart';
import 'package:flutter_mobile/features/libraries/data/local_library_repository_impl.dart';
import 'package:flutter_mobile/features/libraries/domain/models/library_models.dart';
import 'package:flutter_mobile/features/libraries/domain/repositories/library_repository.dart';
import 'package:flutter_mobile/features/media/data/local_media_repository_impl.dart';
import 'package:flutter_mobile/features/variants/domain/models/variant_models.dart';

import '../helpers/sodium_test_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  late Directory tempDir;
  late LocalStoragePaths storagePaths;
  late AppDatabase db;
  late KeyStore keyStore;
  late LocalLibraryRepositoryImpl libraryRepo;
  late LocalMediaRepositoryImpl mediaRepo;

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('kioku_phase1_test_');
    storagePaths = LocalStoragePaths(tempDir);
    await storagePaths.ensureDirectories();
    db = AppDatabase(NativeDatabase.memory());
    keyStore = KeyStore(storage: InMemorySecureStorage());
    await keyStore.initialize();
    libraryRepo = LocalLibraryRepositoryImpl(database: db, keyStore: keyStore);
    mediaRepo = LocalMediaRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customPaths: storagePaths,
    );
  });

  tearDown(() async {
    libraryRepo.dispose();
    mediaRepo.dispose();
    await db.close();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('Phase 1 — Local-First Foundation', () {
    test('LocalStoragePaths separates directories and rejects path traversal', () async {
      expect(storagePaths.originalsDir.existsSync(), isTrue);
      expect(storagePaths.regularDir.existsSync(), isTrue);
      expect(storagePaths.lowDir.existsSync(), isTrue);
      expect(storagePaths.thumbsDir.existsSync(), isTrue);
      expect(storagePaths.tmpTransfersDir.existsSync(), isTrue);

      final safe = storagePaths.relativePathForVariant(
        qualityKey: 'ORIGINAL',
        variantId: 'var_123',
      );
      expect(safe, 'originals/var_123.enc');
      expect(
        () => storagePaths.resolveSafe('../../etc/passwd'),
        throwsArgumentError,
      );

      final part = storagePaths.tempTransferFile('job_1');
      await part.writeAsBytes([1, 2, 3]);
      final swept = await storagePaths.sweepTempTransfers();
      expect(swept, 1);
      expect(part.existsSync(), isFalse);
    });

    test('Personal library creation is idempotent and enforces member roles', () async {
      final first = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final second = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      expect(first.id, LibraryRepository.personalLibraryId);
      expect(second.id, first.id);
      expect(first.isPersonal, isTrue);

      final members = await libraryRepo.getMembers(first.id);
      expect(members, hasLength(1));
      expect(members.first.role, LibraryRole.owner);
      expect(members.first.isActive, isTrue);
    });

    test('importOriginal preserves bytes, deduplicates by hash, and handles local removal', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final sourceBytes = Uint8List.fromList(List<int>.generate(2048, (i) => i % 251));
      final srcA = File(p.join(tempDir.path, 'photo_a.png'))..writeAsBytesSync(sourceBytes);
      final srcB = File(p.join(tempDir.path, 'photo_b.png'))..writeAsBytesSync(sourceBytes);

      final itemA = await mediaRepo.importOriginal(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: srcA,
        caption: 'First memory',
      );
      final itemB = await mediaRepo.importOriginal(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: srcB,
        caption: 'Duplicate memory',
      );

      final origA = itemA.variantFor(QualityProfile.original)!;
      final origB = itemB.variantFor(QualityProfile.original)!;
      expect(origA.contentHash, origB.contentHash);
      expect(origA.extension, 'png');
      expect(origA.sizeBytes, sourceBytes.length);

      // Deduplicated: both point to the same physical encrypted file.
      final pathA = itemA.localFilesByVariantId[origA.id]!.localPath;
      final pathB = itemB.localFilesByVariantId[origB.id]!.localPath;
      expect(pathA, pathB);

      // Decrypt yields byte-for-byte original content.
      final decrypted = await mediaRepo.readLocalVariantBytes(origA.id);
      expect(decrypted, sourceBytes);

      // Removing item A's local copy preserves the shared file because item B still references it.
      await mediaRepo.removeLocalVariantFile(origA.id);
      expect(storagePaths.resolveSafe(pathA).existsSync(), isTrue);
      expect(
        () => mediaRepo.readLocalVariantBytes(origA.id),
        throwsA(isA<VariantNotFoundException>()),
      );

      // Logical media item remains intact.
      final reloadedA = await mediaRepo.getMediaItem(itemA.id);
      expect(reloadedA, isNotNull);
      expect(reloadedA!.isDeleted, isFalse);
      expect(reloadedA.hasAnyLocalFile, isFalse);

      // Removing item B's local copy deletes the physical encrypted file.
      await mediaRepo.removeLocalVariantFile(origB.id);
      expect(storagePaths.resolveSafe(pathB).existsSync(), isFalse);
    });

    test('Missing physical file throws MediaNotFoundException safely', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final src = File(p.join(tempDir.path, 'missing_test.jpg'))
        ..writeAsBytesSync([9, 8, 7, 6, 5]);
      final item = await mediaRepo.importOriginal(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: src,
      );
      final orig = item.variantFor(QualityProfile.original)!;
      final encFile = storagePaths.resolveSafe(item.localFilesByVariantId[orig.id]!.localPath);
      await encFile.delete();

      expect(
        () => mediaRepo.readLocalVariantBytes(orig.id),
        throwsA(isA<MediaNotFoundException>()),
      );
    });

    test('Default download preferences are manual ask-before-download and Wi-Fi only', () async {
      final defaults = await mediaRepo.getDownloadPreferences();
      expect(defaults.defaultQuality, DownloadQualityPolicy.alwaysAsk);
      expect(defaults.autoDownloadLow, isFalse);
      expect(defaults.wifiOnly, isTrue);

      await mediaRepo.saveDownloadPreferences(
        defaults.copyWith(
          defaultQuality: DownloadQualityPolicy.preferLow,
          autoDownloadLow: true,
        ),
      );
      final updated = await mediaRepo.getDownloadPreferences();
      expect(updated.defaultQuality, DownloadQualityPolicy.preferLow);
      expect(updated.autoDownloadLow, isTrue);
      expect(updated.wifiOnly, isTrue);
    });

    test('computeStorageBreakdown reflects real encrypted bytes on disk', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final src = File(p.join(tempDir.path, 'size_test.jpg'))
        ..writeAsBytesSync(Uint8List(4096));
      await mediaRepo.importOriginal(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: src,
      );

      final breakdown = await mediaRepo.computeStorageBreakdown();
      expect(breakdown.originalsBytes, greaterThan(0));
      expect(breakdown.totalBytes, greaterThanOrEqualTo(breakdown.originalsBytes));
      expect(breakdown.bytesByLibrary[lib.id], 4096);
    });
  });
}
