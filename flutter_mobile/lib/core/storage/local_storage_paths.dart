/// App-private storage directory manager for Kioku.
///
/// Separates local encrypted files by quality variant and lifecycle:
/// - `originals/`      — source files preserved byte-for-byte (encrypted at rest)
/// - `regular/`        — regular-quality derivatives (encrypted at rest)
/// - `low/`            — low-quality derivatives (encrypted at rest)
/// - `thumbs/`         — small thumbnails (encrypted at rest)
/// - `tmp_transfers/`  — in-progress downloads / atomic staging files
/// - `covers/`         — library / album cover thumbnails (encrypted at rest)
///
/// Never exposes private media to public gallery or shared storage unless
/// the user explicitly exports a file.
library;

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class LocalStoragePaths {
  final Directory rootDir;

  const LocalStoragePaths(this.rootDir);

  /// Resolves the default app-private Kioku root (`<Documents>/Kioku`).
  static Future<LocalStoragePaths> resolve() async {
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory(p.join(docs.path, 'Kioku'));
    final paths = LocalStoragePaths(root);
    await paths.ensureDirectories();
    return paths;
  }

  Directory get originalsDir => Directory(p.join(rootDir.path, 'originals'));
  Directory get regularDir => Directory(p.join(rootDir.path, 'regular'));
  Directory get lowDir => Directory(p.join(rootDir.path, 'low'));
  Directory get thumbsDir => Directory(p.join(rootDir.path, 'thumbs'));
  Directory get tmpTransfersDir => Directory(p.join(rootDir.path, 'tmp_transfers'));
  Directory get coversDir => Directory(p.join(rootDir.path, 'covers'));

  /// Legacy v1/v2 vault directories kept accessible during migration.
  Directory get legacyMediaDir => Directory(p.join(rootDir.path, 'vault', 'media'));
  Directory get legacyThumbsDir => Directory(p.join(rootDir.path, 'vault', 'thumbs'));
  Directory get legacyCoversDir => Directory(p.join(rootDir.path, 'vault', 'covers'));

  /// Returns the relative directory segment name for a quality key.
  Directory directoryForQuality(String qualityKey) {
    switch (qualityKey.toUpperCase()) {
      case 'ORIGINAL':
        return originalsDir;
      case 'REGULAR':
        return regularDir;
      case 'LOW':
        return lowDir;
      case 'THUMB':
      case 'THUMBNAIL':
        return thumbsDir;
      default:
        throw ArgumentError.value(qualityKey, 'qualityKey', 'Unknown quality variant');
    }
  }

  /// Builds a relative path stored in the local database (forward slashes).
  String relativePathForVariant({
    required String qualityKey,
    required String variantId,
  }) {
    final dirName = switch (qualityKey.toUpperCase()) {
      'ORIGINAL' => 'originals',
      'REGULAR' => 'regular',
      'LOW' => 'low',
      'THUMB' || 'THUMBNAIL' => 'thumbs',
      _ => throw ArgumentError.value(qualityKey, 'qualityKey', 'Unknown quality variant'),
    };
    final safeId = _sanitizeFileComponent(variantId);
    return '$dirName/$safeId.enc';
  }

  /// Resolves a database-stored relative path safely inside [rootDir].
  /// Throws [ArgumentError] if the resolved path escapes [rootDir].
  File resolveSafe(String relativePath) {
    final rootNorm = p.normalize(p.absolute(rootDir.path));
    final resolved = p.normalize(p.absolute(p.join(rootNorm, relativePath)));
    if (resolved != rootNorm && !p.isWithin(rootNorm, resolved)) {
      throw ArgumentError.value(
        relativePath,
        'relativePath',
        'Path escapes app-private storage root',
      );
    }
    return File(resolved);
  }

  /// Returns a temporary file inside `tmp_transfers/` for chunked downloads or staging.
  File tempTransferFile(String jobId) {
    final safeId = _sanitizeFileComponent(jobId);
    return File(p.join(tmpTransfersDir.path, '$safeId.part'));
  }

  /// Ensures all app-private media directories exist.
  Future<void> ensureDirectories() async {
    for (final dir in [
      rootDir,
      originalsDir,
      regularDir,
      lowDir,
      thumbsDir,
      tmpTransfersDir,
      coversDir,
    ]) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }
  }

  /// Removes stale temporary transfer files older than [maxAge].
  /// Passing [maxAge] as `Duration.zero` removes all files in `tmp_transfers/`.
  Future<int> sweepTempTransfers({Duration maxAge = Duration.zero}) async {
    if (!await tmpTransfersDir.exists()) return 0;
    final cutoff = DateTime.now().subtract(maxAge);
    int removed = 0;
    await for (final entity in tmpTransfersDir.list(followLinks: false)) {
      if (entity is! File) continue;
      try {
        if (maxAge == Duration.zero) {
          await entity.delete();
          removed++;
        } else {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
            removed++;
          }
        }
      } catch (_) {}
    }
    return removed;
  }

  /// Sums file sizes recursively inside [dir] without throwing on missing directories.
  Future<int> directorySizeBytes(Directory dir) async {
    if (!await dir.exists()) return 0;
    int total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {}
      }
    }
    return total;
  }

  static String _sanitizeFileComponent(String input) {
    final cleaned = input.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    if (cleaned.isEmpty) {
      throw ArgumentError.value(input, 'input', 'Identifier cannot be empty');
    }
    return cleaned;
  }
}
