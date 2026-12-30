/// Interfaces and result models for on-device media variant generation.
library;

import 'dart:io';

import '../models/variant_models.dart';

enum MediaFormatKind {
  supportedImage,
  rawImage,
  video,
  unsupported,
}

enum VariantGenerationStatus {
  generated,
  unsupportedPreview,
  skippedVideo,
  failed,
}

/// Pluggable image encoding boundary so derivative generation can be tested
/// independently of native platform codecs.
abstract interface class ImageVariantEncoder {
  /// Encodes [sourceFile] using [profile] and writes the result to [outputFile].
  /// Must never modify [sourceFile].
  Future<void> encode({
    required File sourceFile,
    required CompressionProfile profile,
    required File outputFile,
  });
}

class GeneratedVariantAsset {
  final QualityProfile profile;
  final File stagedFile;
  final String contentHash;
  final int sizeBytes;
  final String mime;
  final String extension;
  final int generationVersion;
  final bool locationMetadataStripped;

  const GeneratedVariantAsset({
    required this.profile,
    required this.stagedFile,
    required this.contentHash,
    required this.sizeBytes,
    required this.mime,
    required this.extension,
    required this.generationVersion,
    this.locationMetadataStripped = true,
  });
}

class VariantGenerationResult {
  final String originalHash;
  final int originalSizeBytes;
  final String originalMime;
  final String originalExtension;
  final MediaFormatKind formatKind;
  final VariantGenerationStatus status;
  final List<GeneratedVariantAsset> variants;
  final GeneratedVariantAsset? thumbnail;
  final String? message;
  final Object? error;

  const VariantGenerationResult({
    required this.originalHash,
    required this.originalSizeBytes,
    required this.originalMime,
    required this.originalExtension,
    required this.formatKind,
    required this.status,
    this.variants = const [],
    this.thumbnail,
    this.message,
    this.error,
  });

  bool get hasGeneratedVariants => variants.isNotEmpty;
}

abstract interface class VariantGenerationService {
  MediaFormatKind detectFormat(File file);

  /// Generates requested derivative variants and an optional thumbnail from [originalFile]
  /// without modifying or overwriting [originalFile].
  Future<VariantGenerationResult> generateDerivatives({
    required File originalFile,
    required String mediaId,
    List<QualityProfile> profiles = const [QualityProfile.low, QualityProfile.regular],
    bool includeThumbnail = true,
  });

  /// Returns an estimated file size in bytes when the actual variant size is unknown.
  int estimateVariantBytes({
    required int originalSizeBytes,
    required QualityProfile profile,
  });
}
