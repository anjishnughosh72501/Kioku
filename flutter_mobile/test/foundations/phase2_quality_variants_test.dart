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
import 'package:flutter_mobile/features/libraries/data/local_library_repository_impl.dart';
import 'package:flutter_mobile/features/media/data/local_media_repository_impl.dart';
import 'package:flutter_mobile/features/variants/data/variant_generation_service_impl.dart';
import 'package:flutter_mobile/features/variants/domain/models/variant_models.dart';
import 'package:flutter_mobile/features/variants/domain/services/variant_generation_service.dart';

import '../helpers/sodium_test_helper.dart';

class _FakeImageEncoder implements ImageVariantEncoder {
  final bool shouldFail;
  final List<CompressionProfile> recordedProfiles = [];

  _FakeImageEncoder({this.shouldFail = false});

  @override
  Future<void> encode({
    required File sourceFile,
    required CompressionProfile profile,
    required File outputFile,
  }) async {
    recordedProfiles.add(profile);
    if (shouldFail) {
      throw StateError('Simulated codec failure');
    }
    final size = (profile.maxDimensionPx / 4).round();
    final marker = Uint8List.fromList(
      List<int>.generate(size, (i) => (profile.jpegQuality + i) % 256),
    );
    await outputFile.writeAsBytes(marker, flush: true);
  }
}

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
    tempDir = Directory.systemTemp.createTempSync('kioku_phase2_test_');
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

  group('Phase 2 — Quality Variants', () {
    test('Compression profiles strip location metadata by default', () {
      expect(CompressionProfiles.low.stripLocationMetadata, isTrue);
      expect(CompressionProfiles.regular.stripLocationMetadata, isTrue);
      expect(CompressionProfiles.thumbnail.stripLocationMetadata, isTrue);
      expect(CompressionProfiles.forProfile(QualityProfile.original), isNull);
    });

    test('importWithVariants preserves original byte-for-byte with independent hashes', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final originalBytes = Uint8List.fromList(List<int>.generate(3000, (i) => (i * 7) % 256));
      final src = File(p.join(tempDir.path, 'sunset.heic'))..writeAsBytesSync(originalBytes);
      final encoder = _FakeImageEncoder();
      final service = VariantGenerationServiceImpl(
        encoder: encoder,
        customPaths: storagePaths,
      );

      final item = await mediaRepo.importWithVariants(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: src,
        variantService: service,
      );

      final orig = item.variantFor(QualityProfile.original)!;
      final regular = item.variantFor(QualityProfile.regular)!;
      final low = item.variantFor(QualityProfile.low)!;

      // Original format & bytes preserved untouched.
      expect(orig.extension, 'heic');
      expect(orig.sizeBytes, originalBytes.length);
      expect(await mediaRepo.readLocalVariantBytes(orig.id), originalBytes);

      // Independent derivative hashes and sizes.
      expect({orig.contentHash, regular.contentHash, low.contentHash}, hasLength(3));
      expect(regular.sizeBytes, greaterThan(low.sizeBytes));
      expect(encoder.recordedProfiles.every((c) => c.stripLocationMetadata), isTrue);

      // Source file untouched on disk.
      expect(await src.readAsBytes(), originalBytes);
    });

    test('Failed variant generation does not corrupt or delete ORIGINAL', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final originalBytes = Uint8List.fromList([10, 20, 30, 40, 50, 60]);
      final src = File(p.join(tempDir.path, 'keep_me.jpg'))..writeAsBytesSync(originalBytes);
      final failingService = VariantGenerationServiceImpl(
        encoder: _FakeImageEncoder(shouldFail: true),
        customPaths: storagePaths,
      );

      final item = await mediaRepo.importWithVariants(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: src,
        variantService: failingService,
      );

      final orig = item.variantFor(QualityProfile.original)!;
      expect(item.variants, hasLength(1));
      expect(await mediaRepo.readLocalVariantBytes(orig.id), originalBytes);
    });

    test('RAW and unsupported formats return unsupportedPreview without conversion', () async {
      final service = VariantGenerationServiceImpl(
        encoder: _FakeImageEncoder(),
        customPaths: storagePaths,
      );
      final rawFile = File(p.join(tempDir.path, 'shot.dng'))..writeAsBytesSync([1, 2, 3, 4]);
      final binFile = File(p.join(tempDir.path, 'unknown.xyz'))..writeAsBytesSync([5, 6, 7]);
      final vidFile = File(p.join(tempDir.path, 'clip.mp4'))..writeAsBytesSync([8, 9, 10]);

      final rawRes = await service.generateDerivatives(originalFile: rawFile, mediaId: 'm1');
      expect(rawRes.formatKind, MediaFormatKind.rawImage);
      expect(rawRes.status, VariantGenerationStatus.unsupportedPreview);
      expect(rawRes.variants, isEmpty);

      final binRes = await service.generateDerivatives(originalFile: binFile, mediaId: 'm2');
      expect(binRes.formatKind, MediaFormatKind.unsupported);
      expect(binRes.status, VariantGenerationStatus.unsupportedPreview);
      expect(binRes.variants, isEmpty);

      final vidRes = await service.generateDerivatives(originalFile: vidFile, mediaId: 'm3');
      expect(vidRes.formatKind, MediaFormatKind.video);
      expect(vidRes.status, VariantGenerationStatus.skippedVideo);
      expect(vidRes.variants, isEmpty);
    });

    test('replaceLocalVariant guards against deleting the last local copy', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final src = File(p.join(tempDir.path, 'upgrade.jpg'))..writeAsBytesSync(Uint8List(1024));
      final service = VariantGenerationServiceImpl(
        encoder: _FakeImageEncoder(),
        customPaths: storagePaths,
      );

      final item = await mediaRepo.importWithVariants(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_1',
        sourceFile: src,
        variantService: service,
      );

      // Remove LOW once REGULAR is verified locally.
      await mediaRepo.replaceLocalVariant(
        mediaId: item.id,
        removeQuality: QualityProfile.low,
        keepQuality: QualityProfile.regular,
      );
      final afterUpgrade = await mediaRepo.getMediaItem(item.id);
      expect(afterUpgrade!.hasLocalVariant(QualityProfile.low), isFalse);
      expect(afterUpgrade.hasLocalVariant(QualityProfile.regular), isTrue);
      expect(afterUpgrade.hasLocalVariant(QualityProfile.original), isTrue);

      // Guard: cannot remove REGULAR when keeping a variant that is not local.
      expect(
        () => mediaRepo.replaceLocalVariant(
          mediaId: item.id,
          removeQuality: QualityProfile.regular,
          keepQuality: QualityProfile.low,
        ),
        throwsA(isA<VariantNotFoundException>()),
      );
    });
  });
}
