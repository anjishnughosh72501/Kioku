/// Repository interface for logical media items, variants, local files,
/// download preferences, and storage usage breakdown (local-first).
library;

import 'dart:io';
import 'dart:typed_data';

import '../../../downloads/domain/models/download_models.dart';
import '../../../variants/domain/models/variant_models.dart';
import '../../../variants/domain/services/variant_generation_service.dart';
import '../models/media_item.dart';

abstract interface class LocalMediaRepository {
  /// Streams logical media items in [libraryId] (excluding tombstoned items unless requested).
  Stream<List<MediaItem>> watchMediaItems({
    required String libraryId,
    String? albumId,
    bool includeDeleted = false,
  });

  /// Returns a single logical media item with its variant records and local file references.
  Future<MediaItem?> getMediaItem(String mediaId);

  /// Imports a source file as the `ORIGINAL` variant into app-private encrypted storage,
  /// preserving the source bytes and original extension without transcoding.
  Future<MediaItem> importOriginal({
    required String libraryId,
    String? albumId,
    required String uploaderUserId,
    required String deviceId,
    required File sourceFile,
    String? caption,
    String? story,
    String? diaryDate,
    DateTime? capturedAt,
    bool needsDetails = false,
  });

  /// Imports a source file as `ORIGINAL`, preserving it byte-for-byte, and
  /// attempts to generate and attach `LOW`, `REGULAR`, and thumbnail derivatives.
  /// Failures in derivative generation never corrupt or remove the `ORIGINAL`.
  Future<MediaItem> importWithVariants({
    required String libraryId,
    String? albumId,
    required String uploaderUserId,
    required String deviceId,
    required File sourceFile,
    required VariantGenerationService variantService,
    String? caption,
    String? story,
    String? diaryDate,
    DateTime? capturedAt,
    bool needsDetails = false,
  });

  /// Persists a locally generated derivative variant (`LOW` or `REGULAR`) encrypted
  /// in app-private storage, cleaning up [asset.stagedFile] afterward.
  Future<MediaVariant> attachGeneratedVariant({
    required String mediaId,
    required String userId,
    required String deviceId,
    required GeneratedVariantAsset asset,
    GeneratedVariantAsset? thumbnail,
  });

  /// Replaces a local copy of [removeQuality] only when [keepQuality] is verified locally.
  Future<void> replaceLocalVariant({
    required String mediaId,
    required QualityProfile removeQuality,
    required QualityProfile keepQuality,
  });

  /// Decrypts and returns the bytes of a locally available variant.
  /// Throws [VariantNotFoundException] or [MediaNotFoundException] safely if unavailable.
  Future<Uint8List> readLocalVariantBytes(String variantId);

  /// Removes only the local physical encrypted file for [variantId] on this device,
  /// keeping the logical media item and variant metadata intact for future re-download.
  Future<void> removeLocalVariantFile(String variantId);

  /// Marks a logical media item as deleted (tombstone) without removing other members' copies.
  Future<void> tombstoneMediaItem(String mediaId);

  /// Finds an existing variant with the same [contentHash] inside [libraryId] for deduplication.
  Future<MediaVariant?> findVariantByHash({
    required String libraryId,
    required String contentHash,
  });

  /// Computes actual disk usage across variant directories and libraries.
  Future<StorageBreakdown> computeStorageBreakdown();

  /// Reads download preferences for [scope] (`'global'` or `'library:<id>'`).
  Future<DownloadPreferences> getDownloadPreferences({String scope = 'global'});

  /// Persists download preferences for [preferences.scope].
  Future<void> saveDownloadPreferences(DownloadPreferences preferences);
}
