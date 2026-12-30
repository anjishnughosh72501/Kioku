/// Drift + app-private storage implementation of [LocalMediaRepository].
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../../../core/crypto/crypto_core.dart';
import '../../../core/crypto/encrypted_envelope.dart';
import '../../../core/crypto/key_store.dart';
import '../../../core/database/database.dart';
import '../../../core/errors/app_exceptions.dart';
import '../../../core/storage/local_storage_paths.dart';
import '../../downloads/domain/models/download_models.dart';
import '../../variants/domain/models/variant_models.dart';
import '../../variants/domain/services/variant_generation_service.dart';
import '../domain/models/media_item.dart';
import '../domain/repositories/local_media_repository.dart';

class LocalMediaRepositoryImpl implements LocalMediaRepository {
  final AppDatabase _db;
  final KeyStore _keyStore;
  final LocalStoragePaths? _customPaths;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  LocalMediaRepositoryImpl({
    required AppDatabase database,
    KeyStore? keyStore,
    LocalStoragePaths? customPaths,
  })  : _db = database,
        _keyStore = keyStore ?? KeyStore.instance,
        _customPaths = customPaths;

  Future<LocalStoragePaths> _paths() async {
    if (_customPaths != null) {
      await _customPaths.ensureDirectories();
      return _customPaths;
    }
    return LocalStoragePaths.resolve();
  }

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  void dispose() {
    _changes.close();
  }

  /// Computes a streaming SHA-256 hex digest of [file] without buffering the entire file in RAM.
  static Future<String> computeFileSha256Hex(File file) async {
    final digest = await crypto.sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  static String _randomId(String prefix) {
    final ts = DateTime.now().millisecondsSinceEpoch;
    final rand = Random.secure().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return '${prefix}_${ts}_$rand';
  }

  @override
  Stream<List<MediaItem>> watchMediaItems({
    required String libraryId,
    String? albumId,
    bool includeDeleted = false,
  }) {
    late StreamController<List<MediaItem>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      try {
        final items = await _fetchMediaItems(
          libraryId: libraryId,
          albumId: albumId,
          includeDeleted: includeDeleted,
        );
        if (!controller.isClosed) controller.add(items);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<List<MediaItem>>(
      onListen: () {
        emit();
        sub = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  Future<List<MediaItem>> _fetchMediaItems({
    required String libraryId,
    String? albumId,
    bool includeDeleted = false,
  }) async {
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();

    final clauses = <String>['library_id = ?'];
    final vars = <Variable<Object>>[Variable.withString(libraryId)];
    if (albumId != null) {
      clauses.add('album_id = ?');
      vars.add(Variable.withString(albumId));
    }
    if (!includeDeleted) {
      clauses.add('deleted_at IS NULL');
    }

    final rows = await _db.customSelect(
      'SELECT * FROM media WHERE ${clauses.join(' AND ')} ORDER BY added_at DESC, id DESC;',
      variables: vars,
    ).get();

    final items = <MediaItem>[];
    for (final row in rows) {
      items.add(await _hydrateMediaRow(row, vaultKey));
    }
    return items;
  }

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    final rows = await _db.customSelect(
      'SELECT * FROM media WHERE id = ? LIMIT 1;',
      variables: [Variable.withString(mediaId)],
    ).get();
    if (rows.isEmpty) return null;
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    return _hydrateMediaRow(rows.first, vaultKey);
  }

  @override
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
  }) async {
    if (!await sourceFile.exists()) {
      throw MediaNotFoundException('Source file does not exist: ${sourceFile.path}');
    }

    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final paths = await _paths();

    final fileName = p.basename(sourceFile.path);
    final rawExt = p.extension(sourceFile.path).toLowerCase();
    final extension = rawExt.startsWith('.') ? rawExt.substring(1) : rawExt;
    final mime = lookupMimeType(sourceFile.path) ?? 'application/octet-stream';
    final kind = mime.startsWith('video/') ? 'video' : 'image';
    final sizeBytes = await sourceFile.length();
    final contentHash = await computeFileSha256Hex(sourceFile);

    final mediaId = _randomId('media');
    final variantId = _randomId('var_orig');
    final relativePath = paths.relativePathForVariant(
      qualityKey: QualityProfile.original.wireValue,
      variantId: variantId,
    );
    final destinationFile = paths.resolveSafe(relativePath);

    // Check if an identical verified file already exists in this library to avoid duplicate disk copies.
    final duplicate = await findVariantByHash(
      libraryId: libraryId,
      contentHash: contentHash,
    );
    String storedRelativePath = relativePath;
    if (duplicate != null) {
      final existingLocal = await _db.customSelect(
        'SELECT local_path FROM local_media_files WHERE variant_id = ? LIMIT 1;',
        variables: [Variable.withString(duplicate.id)],
      ).get();
      if (existingLocal.isNotEmpty) {
        final candidatePath = existingLocal.first.read<String>('local_path');
        final candidateFile = paths.resolveSafe(candidatePath);
        if (await candidateFile.exists()) {
          storedRelativePath = candidatePath;
        }
      }
    }

    // Encrypt stream atomically into app-private `originals/` only if not deduplicated.
    if (storedRelativePath == relativePath) {
      try {
        await EncryptedEnvelopeV2.encryptStreamToFile(
          inputStream: sourceFile.openRead().map(
            (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
          ),
          destinationFile: destinationFile,
          vaultKey: vaultKey,
        );
      } catch (e) {
        throw StorageException('Failed to encrypt original media file', e);
      }
    }

    final now = DateTime.now().toUtc();
    final fileNameEnc = CryptoCore.instance.encryptText(fileName, vaultKey);
    final diaryDateEnc =
        diaryDate != null ? CryptoCore.instance.encryptText(diaryDate, vaultKey) : null;
    final capturedAtEnc = capturedAt != null
        ? CryptoCore.instance.encryptText(capturedAt.toUtc().toIso8601String(), vaultKey)
        : null;
    final captionEnc =
        caption != null ? CryptoCore.instance.encryptText(caption, vaultKey) : null;
    final storyEnc =
        story != null ? CryptoCore.instance.encryptText(story, vaultKey) : null;

    await _db.transaction(() async {
      await _db.customStatement(
        '''
        INSERT INTO media (
          id, library_id, album_id, uploader_user_id, kind, mime,
          file_name_enc, diary_date_enc, captured_at_enc, caption_enc, story_enc,
          added_at, needs_details, deleted_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL);
        ''',
        [
          mediaId,
          libraryId,
          albumId,
          uploaderUserId,
          kind,
          mime,
          fileNameEnc,
          diaryDateEnc,
          capturedAtEnc,
          captionEnc,
          storyEnc,
          now.millisecondsSinceEpoch,
          needsDetails ? 1 : 0,
        ],
      );

      await _db.customStatement(
        '''
        INSERT INTO media_variants (
          id, media_id, quality, content_hash, size_bytes, mime, extension,
          width, height, generation_version, encryption_meta_json
        ) VALUES (?, ?, 'ORIGINAL', ?, ?, ?, ?, NULL, NULL, 1, '{"envelope":"KIO2"}');
        ''',
        [
          variantId,
          mediaId,
          contentHash,
          sizeBytes,
          mime,
          extension,
        ],
      );

      await _db.customStatement(
        '''
        INSERT INTO local_media_files (
          variant_id, local_path, thumb_path, verified_hash, downloaded_at, last_accessed_at
        ) VALUES (?, ?, NULL, ?, ?, ?);
        ''',
        [
          variantId,
          storedRelativePath,
          contentHash,
          now.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
        ],
      );

      await _db.customStatement(
        '''
        INSERT INTO replica_status (
          variant_id, user_id, device_id, state, verified_available, last_verified_at, last_transfer_at
        ) VALUES (?, ?, ?, 'AVAILABLE', 1, ?, ?);
        ''',
        [
          variantId,
          uploaderUserId,
          deviceId,
          now.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
        ],
      );
    });

    _notify();
    return (await getMediaItem(mediaId))!;
  }

  @override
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
  }) async {
    // 1. Always preserve and encrypt ORIGINAL first so derivative failures never affect it.
    final item = await importOriginal(
      libraryId: libraryId,
      albumId: albumId,
      uploaderUserId: uploaderUserId,
      deviceId: deviceId,
      sourceFile: sourceFile,
      caption: caption,
      story: story,
      diaryDate: diaryDate,
      capturedAt: capturedAt,
      needsDetails: needsDetails,
    );

    // 2. Generate and attach derivatives safely; swallow non-fatal derivative failures.
    try {
      final result = await variantService.generateDerivatives(
        originalFile: sourceFile,
        mediaId: item.id,
      );
      GeneratedVariantAsset? thumbToAttach = result.thumbnail;
      for (final asset in result.variants) {
        await attachGeneratedVariant(
          mediaId: item.id,
          userId: uploaderUserId,
          deviceId: deviceId,
          asset: asset,
          thumbnail: thumbToAttach,
        );
        thumbToAttach = null; // Attach thumbnail once.
      }
      if (thumbToAttach != null && await thumbToAttach.stagedFile.exists()) {
        try {
          await thumbToAttach.stagedFile.delete();
        } catch (_) {}
      }
    } catch (_) {
      // ORIGINAL remains safely preserved and verified.
    }

    return (await getMediaItem(item.id))!;
  }

  @override
  Future<MediaVariant> attachGeneratedVariant({
    required String mediaId,
    required String userId,
    required String deviceId,
    required GeneratedVariantAsset asset,
    GeneratedVariantAsset? thumbnail,
  }) async {
    if (asset.profile == QualityProfile.original) {
      throw ArgumentError('Use importOriginal for ORIGINAL variants.');
    }
    if (!await asset.stagedFile.exists()) {
      throw MediaNotFoundException('Staged variant file missing: ${asset.stagedFile.path}');
    }

    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final paths = await _paths();

    final variantId = _randomId('var_${asset.profile.wireValue.toLowerCase()}');
    final relPath = paths.relativePathForVariant(
      qualityKey: asset.profile.wireValue,
      variantId: variantId,
    );
    final destFile = paths.resolveSafe(relPath);

    await EncryptedEnvelopeV2.encryptStreamToFile(
      inputStream: asset.stagedFile.openRead().map(
        (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
      ),
      destinationFile: destFile,
      vaultKey: vaultKey,
    );

    String? thumbRelPath;
    if (thumbnail != null && await thumbnail.stagedFile.exists()) {
      thumbRelPath = paths.relativePathForVariant(
        qualityKey: 'THUMB',
        variantId: variantId,
      );
      final thumbDest = paths.resolveSafe(thumbRelPath);
      await EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: thumbnail.stagedFile.openRead().map(
          (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
        ),
        destinationFile: thumbDest,
        vaultKey: vaultKey,
      );
    }

    final now = DateTime.now().toUtc();
    final metaJson = asset.locationMetadataStripped
        ? '{"envelope":"KIO2","locationStripped":true}'
        : '{"envelope":"KIO2","locationStripped":false}';

    await _db.transaction(() async {
      await _db.customStatement(
        '''
        INSERT INTO media_variants (
          id, media_id, quality, content_hash, size_bytes, mime, extension,
          width, height, generation_version, encryption_meta_json
        ) VALUES (?, ?, ?, ?, ?, ?, ?, NULL, NULL, ?, ?);
        ''',
        [
          variantId,
          mediaId,
          asset.profile.wireValue,
          asset.contentHash,
          asset.sizeBytes,
          asset.mime,
          asset.extension,
          asset.generationVersion,
          metaJson,
        ],
      );

      await _db.customStatement(
        '''
        INSERT INTO local_media_files (
          variant_id, local_path, thumb_path, verified_hash, downloaded_at, last_accessed_at
        ) VALUES (?, ?, ?, ?, ?, ?);
        ''',
        [
          variantId,
          relPath,
          thumbRelPath,
          asset.contentHash,
          now.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
        ],
      );

      await _db.customStatement(
        '''
        INSERT INTO replica_status (
          variant_id, user_id, device_id, state, verified_available, last_verified_at, last_transfer_at
        ) VALUES (?, ?, ?, 'AVAILABLE', 1, ?, ?);
        ''',
        [
          variantId,
          userId,
          deviceId,
          now.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
        ],
      );
    });

    // Clean up staging files after commit.
    try {
      await asset.stagedFile.delete();
    } catch (_) {}
    if (thumbnail != null && await thumbnail.stagedFile.exists()) {
      try {
        await thumbnail.stagedFile.delete();
      } catch (_) {}
    }

    _notify();
    return MediaVariant(
      id: variantId,
      mediaId: mediaId,
      quality: asset.profile,
      contentHash: asset.contentHash,
      sizeBytes: asset.sizeBytes,
      mime: asset.mime,
      extension: asset.extension,
      generationVersion: asset.generationVersion,
      encryptionMetaJson: metaJson,
    );
  }

  @override
  Future<void> replaceLocalVariant({
    required String mediaId,
    required QualityProfile removeQuality,
    required QualityProfile keepQuality,
  }) async {
    final item = await getMediaItem(mediaId);
    if (item == null) {
      throw MediaNotFoundException('Media item not found: $mediaId');
    }
    if (!item.hasLocalVariant(keepQuality)) {
      throw VariantNotFoundException(
        'Cannot remove ${removeQuality.wireValue} before ${keepQuality.wireValue} is verified locally.',
      );
    }
    final toRemove = item.variantFor(removeQuality);
    if (toRemove != null && item.localFilesByVariantId.containsKey(toRemove.id)) {
      await removeLocalVariantFile(toRemove.id);
    }
  }

  @override
  Future<Uint8List> readLocalVariantBytes(String variantId) async {
    final rows = await _db.customSelect(
      'SELECT local_path FROM local_media_files WHERE variant_id = ? LIMIT 1;',
      variables: [Variable.withString(variantId)],
    ).get();
    if (rows.isEmpty) {
      throw VariantNotFoundException('Variant is not downloaded locally: $variantId');
    }

    final paths = await _paths();
    final relPath = rows.first.read<String>('local_path');
    final file = paths.resolveSafe(relPath);
    if (!await file.exists()) {
      throw MediaNotFoundException('Local encrypted file missing on disk: $relPath');
    }

    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final bytes = await EncryptedEnvelopeV2.decryptToMemory(
      sourceFile: file,
      vaultKey: vaultKey,
    );
    await _db.customStatement(
      'UPDATE local_media_files SET last_accessed_at = ? WHERE variant_id = ?;',
      [DateTime.now().toUtc().millisecondsSinceEpoch, variantId],
    );
    return bytes;
  }

  @override
  Future<void> removeLocalVariantFile(String variantId) async {
    final rows = await _db.customSelect(
      'SELECT local_path, thumb_path FROM local_media_files WHERE variant_id = ? LIMIT 1;',
      variables: [Variable.withString(variantId)],
    ).get();
    if (rows.isEmpty) return;

    final relPath = rows.first.read<String>('local_path');
    final thumbRelPath = rows.first.readNullable<String>('thumb_path');

    // Only delete the underlying physical file if no other local_media_files row references it (dedup-safe).
    final refs = await _db.customSelect(
      'SELECT COUNT(*) AS cnt FROM local_media_files WHERE local_path = ? AND variant_id != ?;',
      variables: [Variable.withString(relPath), Variable.withString(variantId)],
    ).get();
    final otherRefs = refs.first.read<int>('cnt');

    final paths = await _paths();
    if (otherRefs == 0) {
      final file = paths.resolveSafe(relPath);
      if (await file.exists()) {
        await file.delete();
      }
    }
    if (thumbRelPath != null) {
      final thumbRefs = await _db.customSelect(
        'SELECT COUNT(*) AS cnt FROM local_media_files WHERE thumb_path = ? AND variant_id != ?;',
        variables: [Variable.withString(thumbRelPath), Variable.withString(variantId)],
      ).get();
      if (thumbRefs.first.read<int>('cnt') == 0) {
        final thumbFile = paths.resolveSafe(thumbRelPath);
        if (await thumbFile.exists()) {
          await thumbFile.delete();
        }
      }
    }

    await _db.transaction(() async {
      await _db.customStatement(
        'DELETE FROM local_media_files WHERE variant_id = ?;',
        [variantId],
      );
      await _db.customStatement(
        '''
        UPDATE replica_status
        SET state = 'NOT_DOWNLOADED', verified_available = 0, last_verified_at = ?
        WHERE variant_id = ?;
        ''',
        [DateTime.now().toUtc().millisecondsSinceEpoch, variantId],
      );
    });
    _notify();
  }

  @override
  Future<void> tombstoneMediaItem(String mediaId) async {
    await _db.customStatement(
      'UPDATE media SET deleted_at = ? WHERE id = ?;',
      [DateTime.now().toUtc().millisecondsSinceEpoch, mediaId],
    );
    _notify();
  }

  @override
  Future<MediaVariant?> findVariantByHash({
    required String libraryId,
    required String contentHash,
  }) async {
    final rows = await _db.customSelect(
      '''
      SELECT mv.* FROM media_variants mv
      INNER JOIN media m ON m.id = mv.media_id
      WHERE m.library_id = ? AND m.deleted_at IS NULL AND mv.content_hash = ?
      LIMIT 1;
      ''',
      variables: [Variable.withString(libraryId), Variable.withString(contentHash)],
    ).get();
    if (rows.isEmpty) return null;
    return _rowToVariant(rows.first);
  }

  @override
  Future<StorageBreakdown> computeStorageBreakdown() async {
    final paths = await _paths();
    final originalsBytes = await paths.directorySizeBytes(paths.originalsDir);
    final regularBytes = await paths.directorySizeBytes(paths.regularDir);
    final lowBytes = await paths.directorySizeBytes(paths.lowDir);
    final thumbsBytes = await paths.directorySizeBytes(paths.thumbsDir);
    final tempTransfersBytes = await paths.directorySizeBytes(paths.tmpTransfersDir);
    final legacyVaultBytes = await paths.directorySizeBytes(paths.legacyMediaDir) +
        await paths.directorySizeBytes(paths.legacyThumbsDir) +
        await paths.directorySizeBytes(paths.legacyCoversDir);

    final libRows = await _db.customSelect(
      '''
      SELECT m.library_id, SUM(mv.size_bytes) AS total_bytes
      FROM local_media_files lmf
      INNER JOIN media_variants mv ON mv.id = lmf.variant_id
      INNER JOIN media m ON m.id = mv.media_id
      GROUP BY m.library_id;
      ''',
    ).get();
    final byLibrary = <String, int>{};
    for (final row in libRows) {
      byLibrary[row.read<String>('library_id')] = row.readNullable<int>('total_bytes') ?? 0;
    }

    return StorageBreakdown(
      originalsBytes: originalsBytes,
      regularBytes: regularBytes,
      lowBytes: lowBytes,
      thumbsBytes: thumbsBytes,
      tempTransfersBytes: tempTransfersBytes,
      legacyVaultBytes: legacyVaultBytes,
      bytesByLibrary: byLibrary,
    );
  }

  @override
  Future<DownloadPreferences> getDownloadPreferences({String scope = 'global'}) async {
    final rows = await _db.customSelect(
      'SELECT * FROM download_preferences WHERE scope = ? LIMIT 1;',
      variables: [Variable.withString(scope)],
    ).get();
    if (rows.isEmpty) {
      return DownloadPreferences(scope: scope);
    }
    final r = rows.first;
    return DownloadPreferences(
      scope: r.read<String>('scope'),
      defaultQuality: DownloadQualityPolicy.fromWire(r.read<String>('default_quality')),
      autoDownloadLow: r.read<int>('auto_download_low') == 1,
      wifiOnly: r.read<int>('wifi_only') == 1,
    );
  }

  @override
  Future<void> saveDownloadPreferences(DownloadPreferences preferences) async {
    await _db.customStatement(
      '''
      INSERT INTO download_preferences (scope, default_quality, auto_download_low, wifi_only)
      VALUES (?, ?, ?, ?)
      ON CONFLICT(scope) DO UPDATE SET
        default_quality = excluded.default_quality,
        auto_download_low = excluded.auto_download_low,
        wifi_only = excluded.wifi_only;
      ''',
      [
        preferences.scope,
        preferences.defaultQuality.wireValue,
        preferences.autoDownloadLow ? 1 : 0,
        preferences.wifiOnly ? 1 : 0,
      ],
    );
  }

  Future<MediaItem> _hydrateMediaRow(QueryRow row, Uint8List vaultKey) async {
    final mediaId = row.read<String>('id');
    final variantRows = await _db.customSelect(
      'SELECT * FROM media_variants WHERE media_id = ?;',
      variables: [Variable.withString(mediaId)],
    ).get();
    final variants = variantRows.map(_rowToVariant).toList();

    final localFiles = <String, LocalMediaFile>{};
    if (variants.isNotEmpty) {
      final placeholders = List.filled(variants.length, '?').join(', ');
      final localRows = await _db.customSelect(
        'SELECT * FROM local_media_files WHERE variant_id IN ($placeholders);',
        variables: variants.map((v) => Variable.withString(v.id)).toList(),
      ).get();
      for (final lr in localRows) {
        final vId = lr.read<String>('variant_id');
        final accessedMs = lr.readNullable<int>('last_accessed_at');
        localFiles[vId] = LocalMediaFile(
          variantId: vId,
          localPath: lr.read<String>('local_path'),
          thumbPath: lr.readNullable<String>('thumb_path'),
          verifiedHash: lr.read<String>('verified_hash'),
          downloadedAt: DateTime.fromMillisecondsSinceEpoch(
            lr.read<int>('downloaded_at'),
            isUtc: true,
          ),
          lastAccessedAt: accessedMs != null
              ? DateTime.fromMillisecondsSinceEpoch(accessedMs, isUtc: true)
              : null,
        );
      }
    }

    String? safeDecrypt(Uint8List? blob) {
      if (blob == null) return null;
      try {
        return CryptoCore.instance.decryptText(blob, vaultKey);
      } catch (_) {
        return null;
      }
    }

    final capturedStr = safeDecrypt(row.readNullable<Uint8List>('captured_at_enc'));
    final deletedMs = row.readNullable<int>('deleted_at');

    return MediaItem(
      id: mediaId,
      libraryId: row.read<String>('library_id'),
      albumId: row.readNullable<String>('album_id'),
      uploaderUserId: row.read<String>('uploader_user_id'),
      kind: row.read<String>('kind'),
      mime: row.read<String>('mime'),
      fileName: safeDecrypt(row.readNullable<Uint8List>('file_name_enc')) ?? 'media',
      diaryDate: safeDecrypt(row.readNullable<Uint8List>('diary_date_enc')),
      capturedAt: capturedStr != null ? DateTime.tryParse(capturedStr) : null,
      addedAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('added_at'), isUtc: true),
      caption: safeDecrypt(row.readNullable<Uint8List>('caption_enc')),
      story: safeDecrypt(row.readNullable<Uint8List>('story_enc')),
      needsDetails: row.read<int>('needs_details') == 1,
      deletedAt: deletedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(deletedMs, isUtc: true)
          : null,
      variants: variants,
      localFilesByVariantId: localFiles,
    );
  }

  MediaVariant _rowToVariant(QueryRow row) {
    return MediaVariant(
      id: row.read<String>('id'),
      mediaId: row.read<String>('media_id'),
      quality: QualityProfile.fromWire(row.read<String>('quality')),
      contentHash: row.read<String>('content_hash'),
      sizeBytes: row.read<int>('size_bytes'),
      mime: row.read<String>('mime'),
      extension: row.read<String>('extension'),
      width: row.readNullable<int>('width'),
      height: row.readNullable<int>('height'),
      generationVersion: row.read<int>('generation_version'),
      encryptionMetaJson: row.readNullable<String>('encryption_meta_json'),
    );
  }
}
