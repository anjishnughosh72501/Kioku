/// Domain models for photo quality profiles, variants, and local physical files.
library;

enum QualityProfile {
  low('LOW', 'Low', 'Save storage'),
  regular('REGULAR', 'Regular', 'Balanced quality'),
  original('ORIGINAL', 'Original', 'Highest available quality');

  final String wireValue;
  final String label;
  final String subtitle;

  const QualityProfile(this.wireValue, this.label, this.subtitle);

  static QualityProfile fromWire(String raw) {
    return QualityProfile.values.firstWhere(
      (q) => q.wireValue == raw.toUpperCase(),
      orElse: () => QualityProfile.original,
    );
  }

  /// Ordering rank used for upgrade/downgrade comparisons.
  int get rank {
    switch (this) {
      case QualityProfile.low:
        return 1;
      case QualityProfile.regular:
        return 2;
      case QualityProfile.original:
        return 3;
    }
  }

  bool isHigherThan(QualityProfile other) => rank > other.rank;
}

/// Configurable compression parameters for locally generated derivative variants.
class CompressionProfile {
  final QualityProfile profile;
  final int maxDimensionPx;
  final int jpegQuality;
  final bool stripLocationMetadata;
  final int generationVersion;

  const CompressionProfile({
    required this.profile,
    required this.maxDimensionPx,
    required this.jpegQuality,
    this.stripLocationMetadata = true,
    this.generationVersion = 1,
  });
}

class CompressionProfiles {
  CompressionProfiles._();

  static const CompressionProfile thumbnail = CompressionProfile(
    profile: QualityProfile.low,
    maxDimensionPx: 480,
    jpegQuality: 65,
    stripLocationMetadata: true,
    generationVersion: 1,
  );

  static const CompressionProfile low = CompressionProfile(
    profile: QualityProfile.low,
    maxDimensionPx: 1080,
    jpegQuality: 60,
    stripLocationMetadata: true,
    generationVersion: 1,
  );

  static const CompressionProfile regular = CompressionProfile(
    profile: QualityProfile.regular,
    maxDimensionPx: 2048,
    jpegQuality: 82,
    stripLocationMetadata: true,
    generationVersion: 1,
  );

  static CompressionProfile? forProfile(QualityProfile profile) {
    switch (profile) {
      case QualityProfile.low:
        return low;
      case QualityProfile.regular:
        return regular;
      case QualityProfile.original:
        return null; // Originals are preserved byte-for-byte; never re-encoded.
    }
  }
}

/// Logical metadata for a specific quality variant of a media item.
class MediaVariant {
  final String id;
  final String mediaId;
  final QualityProfile quality;
  final String contentHash;
  final int sizeBytes;
  final String mime;
  final String extension;
  final int? width;
  final int? height;
  final int generationVersion;
  final String? encryptionMetaJson;

  const MediaVariant({
    required this.id,
    required this.mediaId,
    required this.quality,
    required this.contentHash,
    required this.sizeBytes,
    required this.mime,
    required this.extension,
    this.width,
    this.height,
    this.generationVersion = 1,
    this.encryptionMetaJson,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is MediaVariant && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

/// Represents a physical encrypted file stored on *this* device for a [MediaVariant].
class LocalMediaFile {
  final String variantId;
  final String localPath; // relative to LocalStoragePaths.rootDir
  final String? thumbPath; // relative to LocalStoragePaths.rootDir
  final String verifiedHash;
  final DateTime downloadedAt;
  final DateTime? lastAccessedAt;

  const LocalMediaFile({
    required this.variantId,
    required this.localPath,
    this.thumbPath,
    required this.verifiedHash,
    required this.downloadedAt,
    this.lastAccessedAt,
  });
}
