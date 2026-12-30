/// Concrete on-device [VariantGenerationService] using `flutter_image_compress`
/// with pluggable [ImageVariantEncoder] and safe RAW/video/error fallbacks.
library;

import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../../../core/storage/local_storage_paths.dart';
import '../domain/models/variant_models.dart';
import '../domain/services/variant_generation_service.dart';

/// Default native encoder backed by `flutter_image_compress`.
/// Strips EXIF (including GPS location data) whenever [CompressionProfile.stripLocationMetadata] is true.
class FlutterImageCompressEncoder implements ImageVariantEncoder {
  const FlutterImageCompressEncoder();

  @override
  Future<void> encode({
    required File sourceFile,
    required CompressionProfile profile,
    required File outputFile,
  }) async {
    final encoded = await FlutterImageCompress.compressWithFile(
      sourceFile.path,
      minWidth: profile.maxDimensionPx,
      minHeight: profile.maxDimensionPx,
      quality: profile.jpegQuality,
      format: CompressFormat.jpeg,
      keepExif: !profile.stripLocationMetadata,
    );
    if (encoded == null || encoded.isEmpty) {
      throw StateError('Image encoder returned empty output for ${sourceFile.path}');
    }

    final parent = outputFile.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }

    final tmpFile = File('${outputFile.path}.tmp');
    await tmpFile.writeAsBytes(encoded, flush: true);
    if (await outputFile.exists()) {
      await outputFile.delete();
    }
    await tmpFile.rename(outputFile.path);
  }
}

class VariantGenerationServiceImpl implements VariantGenerationService {
  static const Set<String> _supportedImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'heif',
  };

  static const Set<String> _rawImageExtensions = {
    'dng',
    'cr2',
    'cr3',
    'nef',
    'arw',
    'raf',
    'rw2',
    'orf',
    'pef',
    'srw',
    'raw',
  };

  static const Set<String> _videoExtensions = {
    'mp4',
    'mov',
    'mkv',
    'webm',
    'avi',
    '3gp',
    'm4v',
  };

  final ImageVariantEncoder _encoder;
  final LocalStoragePaths? _customPaths;

  VariantGenerationServiceImpl({
    ImageVariantEncoder? encoder,
    LocalStoragePaths? customPaths,
  })  : _encoder = encoder ?? const FlutterImageCompressEncoder(),
        _customPaths = customPaths;

  Future<LocalStoragePaths> _paths() async {
    if (_customPaths != null) {
      await _customPaths.ensureDirectories();
      return _customPaths;
    }
    return LocalStoragePaths.resolve();
  }

  static String _normalizedExt(File file) {
    final ext = p.extension(file.path).toLowerCase();
    return ext.startsWith('.') ? ext.substring(1) : ext;
  }

  static Future<String> _sha256Hex(File file) async {
    final digest = await crypto.sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  @override
  MediaFormatKind detectFormat(File file) {
    final ext = _normalizedExt(file);
    if (_rawImageExtensions.contains(ext)) {
      return MediaFormatKind.rawImage;
    }
    if (_videoExtensions.contains(ext)) {
      return MediaFormatKind.video;
    }
    if (_supportedImageExtensions.contains(ext)) {
      return MediaFormatKind.supportedImage;
    }
    final mime = lookupMimeType(file.path) ?? '';
    if (mime.startsWith('video/')) return MediaFormatKind.video;
    if (mime == 'image/jpeg' ||
        mime == 'image/png' ||
        mime == 'image/webp' ||
        mime == 'image/heic' ||
        mime == 'image/heif') {
      return MediaFormatKind.supportedImage;
    }
    return MediaFormatKind.unsupported;
  }

  @override
  Future<VariantGenerationResult> generateDerivatives({
    required File originalFile,
    required String mediaId,
    List<QualityProfile> profiles = const [QualityProfile.low, QualityProfile.regular],
    bool includeThumbnail = true,
  }) async {
    final originalExt = _normalizedExt(originalFile);
    final originalMime = lookupMimeType(originalFile.path) ?? 'application/octet-stream';
    final originalSize = await originalFile.length();
    final originalHash = await _sha256Hex(originalFile);
    final formatKind = detectFormat(originalFile);

    if (formatKind == MediaFormatKind.video) {
      return VariantGenerationResult(
        originalHash: originalHash,
        originalSizeBytes: originalSize,
        originalMime: originalMime,
        originalExtension: originalExt,
        formatKind: formatKind,
        status: VariantGenerationStatus.skippedVideo,
        message: 'Video transcoding is not enabled in MVP; original file preserved.',
      );
    }

    if (formatKind == MediaFormatKind.rawImage ||
        formatKind == MediaFormatKind.unsupported) {
      return VariantGenerationResult(
        originalHash: originalHash,
        originalSizeBytes: originalSize,
        originalMime: originalMime,
        originalExtension: originalExt,
        formatKind: formatKind,
        status: VariantGenerationStatus.unsupportedPreview,
        message: formatKind == MediaFormatKind.rawImage
            ? 'RAW format preserved untouched; no preview decoder available.'
            : 'Unsupported image format preserved untouched.',
      );
    }

    final paths = await _paths();
    final generated = <GeneratedVariantAsset>[];
    GeneratedVariantAsset? thumbnail;
    Object? lastError;

    for (final profile in profiles) {
      if (profile == QualityProfile.original) continue;
      final compression = CompressionProfiles.forProfile(profile);
      if (compression == null) continue;

      final staged = File(
        p.join(paths.tmpTransfersDir.path, '${mediaId}_${profile.wireValue.toLowerCase()}.jpg'),
      );
      try {
        await _encoder.encode(
          sourceFile: originalFile,
          profile: compression,
          outputFile: staged,
        );
        if (await staged.exists() && await staged.length() > 0) {
          generated.add(
            GeneratedVariantAsset(
              profile: profile,
              stagedFile: staged,
              contentHash: await _sha256Hex(staged),
              sizeBytes: await staged.length(),
              mime: 'image/jpeg',
              extension: 'jpg',
              generationVersion: compression.generationVersion,
              locationMetadataStripped: compression.stripLocationMetadata,
            ),
          );
        }
      } catch (e) {
        lastError = e;
        if (await staged.exists()) {
          try {
            await staged.delete();
          } catch (_) {}
        }
      }
    }

    if (includeThumbnail) {
      final thumbProfile = CompressionProfiles.thumbnail;
      final stagedThumb = File(
        p.join(paths.tmpTransfersDir.path, '${mediaId}_thumb.jpg'),
      );
      try {
        await _encoder.encode(
          sourceFile: originalFile,
          profile: thumbProfile,
          outputFile: stagedThumb,
        );
        if (await stagedThumb.exists() && await stagedThumb.length() > 0) {
          thumbnail = GeneratedVariantAsset(
            profile: QualityProfile.low,
            stagedFile: stagedThumb,
            contentHash: await _sha256Hex(stagedThumb),
            sizeBytes: await stagedThumb.length(),
            mime: 'image/jpeg',
            extension: 'jpg',
            generationVersion: thumbProfile.generationVersion,
            locationMetadataStripped: thumbProfile.stripLocationMetadata,
          );
        }
      } catch (e) {
        lastError ??= e;
        if (await stagedThumb.exists()) {
          try {
            await stagedThumb.delete();
          } catch (_) {}
        }
      }
    }

    final status = (generated.isNotEmpty || thumbnail != null)
        ? VariantGenerationStatus.generated
        : VariantGenerationStatus.failed;

    return VariantGenerationResult(
      originalHash: originalHash,
      originalSizeBytes: originalSize,
      originalMime: originalMime,
      originalExtension: originalExt,
      formatKind: formatKind,
      status: status,
      variants: generated,
      thumbnail: thumbnail,
      message: status == VariantGenerationStatus.failed
          ? 'Could not generate preview variants; original file preserved untouched.'
          : null,
      error: status == VariantGenerationStatus.failed ? lastError : null,
    );
  }

  @override
  int estimateVariantBytes({
    required int originalSizeBytes,
    required QualityProfile profile,
  }) {
    if (originalSizeBytes <= 0) return 0;
    switch (profile) {
      case QualityProfile.original:
        return originalSizeBytes;
      case QualityProfile.regular:
        final est = (originalSizeBytes * 0.28).round();
        return est.clamp(1, originalSizeBytes);
      case QualityProfile.low:
        final est = (originalSizeBytes * 0.10).round();
        return est.clamp(1, originalSizeBytes);
    }
  }
}
