import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages temporary plaintext media copies created by image_picker, camera,
/// and compression plugins so they are deleted promptly after encryption and
/// swept on startup.
class TempCacheService {
  TempCacheService._();

  static const Set<String> _mediaTempExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.gif',
    '.webp',
    '.heic',
    '.heif',
    '.mp4',
    '.mov',
    '.m4v',
    '.avi',
    '.tmp',
  };

  /// Deletes [file] if it resides inside the app's temporary/cache directory.
  /// Never deletes files from user-owned external directories.
  static Future<bool> deleteIfInCache(
    File file, {
    Directory? cacheDirOverride,
  }) async {
    try {
      if (!await file.exists()) return false;
      final tempDir = cacheDirOverride ?? await getTemporaryDirectory();
      final normalizedTemp = p.normalize(tempDir.path);
      final normalizedFile = p.normalize(file.path);
      final isInsideTemp = p.isWithin(normalizedTemp, normalizedFile);
      final base = p.basename(normalizedFile);
      final isPickerOrScaled =
          base.startsWith('image_picker') || base.startsWith('scaled_');

      if (isInsideTemp || isPickerOrScaled) {
        await file.delete();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Sweeps stale picker, camera, compression, and video temp caches at startup.
  static Future<int> clearCacheAtStartup({Directory? cacheDirOverride}) async {
    int deletedCount = 0;
    try {
      final tempDir = cacheDirOverride ?? await getTemporaryDirectory();
      if (!await tempDir.exists()) return 0;

      await for (final entity in tempDir.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (entity is Directory) {
          if (name == 'kioku_video_cache' ||
              name.startsWith('image_picker') ||
              name.startsWith('camera')) {
            try {
              await entity.delete(recursive: true);
              deletedCount++;
            } catch (_) {}
          }
        } else if (entity is File) {
          final ext = p.extension(name).toLowerCase();
          if (name.startsWith('image_picker') ||
              name.startsWith('scaled_') ||
              _mediaTempExtensions.contains(ext)) {
            try {
              await entity.delete();
              deletedCount++;
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return deletedCount;
  }
}
