/// Logical media item stored in a library, independent of physical variants.
library;

import '../../../variants/domain/models/variant_models.dart';

class MediaItem {
  final String id;
  final String libraryId;
  final String? albumId;
  final String uploaderUserId;
  final String kind; // 'image' | 'video'
  final String mime;
  final String fileName;
  final String? diaryDate; // 'YYYY-MM-DD'
  final DateTime? capturedAt;
  final DateTime addedAt;
  final String? caption;
  final String? story;
  final bool needsDetails;
  final DateTime? deletedAt;
  final List<MediaVariant> variants;
  final Map<String, LocalMediaFile> localFilesByVariantId;

  const MediaItem({
    required this.id,
    required this.libraryId,
    this.albumId,
    required this.uploaderUserId,
    required this.kind,
    required this.mime,
    required this.fileName,
    this.diaryDate,
    this.capturedAt,
    required this.addedAt,
    this.caption,
    this.story,
    this.needsDetails = false,
    this.deletedAt,
    this.variants = const [],
    this.localFilesByVariantId = const {},
  });

  bool get isVideo => kind == 'video';
  bool get isDeleted => deletedAt != null;

  bool hasLocalVariant(QualityProfile profile) {
    return variants.any(
      (v) => v.quality == profile && localFilesByVariantId.containsKey(v.id),
    );
  }

  /// Highest quality variant currently verified locally on this device, if any.
  MediaVariant? get bestLocalVariant {
    MediaVariant? best;
    for (final v in variants) {
      if (!localFilesByVariantId.containsKey(v.id)) continue;
      if (best == null || v.quality.isHigherThan(best.quality)) {
        best = v;
      }
    }
    return best;
  }

  /// Variant record matching [quality], if known in the manifest.
  MediaVariant? variantFor(QualityProfile quality) {
    for (final v in variants) {
      if (v.quality == quality) return v;
    }
    return null;
  }

  bool get hasAnyLocalFile => localFilesByVariantId.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MediaItem && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
