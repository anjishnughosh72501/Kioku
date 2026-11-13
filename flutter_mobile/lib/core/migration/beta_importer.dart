import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../crypto/crypto_core.dart';
import '../crypto/encrypted_envelope.dart';
import '../crypto/key_store.dart';
import '../database/database.dart';
import '../utils/secure_delete.dart';

class BetaImportSummary {
  final int albumsImported;
  final int entriesImported;
  final int entriesSkipped;
  final bool completed;

  const BetaImportSummary({
    required this.albumsImported,
    required this.entriesImported,
    required this.entriesSkipped,
    required this.completed,
  });
}

class BetaImporter {
  final AppDatabase _db;
  final KeyStore _keyStore;
  final SharedPreferences _prefs;
  final Directory? _customRootDir;

  static const String kBetaImportCompletedKey = 'kioku_beta_import_completed';
  static const String kLegacyAlbumsKey = 'kioku_local_albums';
  static const String kLegacyMemoriesPrefix = 'kioku_local_memories_';

  BetaImporter({
    required AppDatabase database,
    required SharedPreferences prefs,
    KeyStore? keyStore,
    Directory? customRootDir,
  })  : _db = database,
        _prefs = prefs,
        _keyStore = keyStore ?? KeyStore.instance,
        _customRootDir = customRootDir;

  Future<Directory> _getKiokuDir() async {
    final customDir = _customRootDir;
    if (customDir != null) {
      if (!await customDir.exists()) {
        await customDir.create(recursive: true);
      }
      return customDir;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'Kioku'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<bool> isImportNeeded() async {
    if (_prefs.getBool(kBetaImportCompletedKey) == true) {
      return false;
    }
    final rawAlbums = _prefs.getString(kLegacyAlbumsKey);
    if (rawAlbums != null && rawAlbums.isNotEmpty && rawAlbums != '[]') {
      return true;
    }
    final kiokuDir = await _getKiokuDir();
    final oldAlbumsDir = Directory(p.join(kiokuDir.path, 'Albums'));
    if (await oldAlbumsDir.exists()) {
      final entries = oldAlbumsDir.listSync();
      if (entries.isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  Future<BetaImportSummary> run() async {
    await CryptoCore.instance.init();
    if (_prefs.getBool(kBetaImportCompletedKey) == true) {
      return const BetaImportSummary(
        albumsImported: 0,
        entriesImported: 0,
        entriesSkipped: 0,
        completed: true,
      );
    }

    final vaultKey = await _keyStore.getVaultKey();
    final kiokuDir = await _getKiokuDir();

    int albumsImported = 0;
    int entriesImported = 0;
    int entriesSkipped = 0;

    // 1. Read legacy albums from SharedPreferences
    final rawAlbums = _prefs.getString(kLegacyAlbumsKey);
    final albumsList = <Map<String, dynamic>>[];
    if (rawAlbums != null && rawAlbums.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawAlbums);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              albumsList.add(item);
            }
          }
        }
      } catch (_) {}
    }

    // Also check physical directories under Kioku/Albums
    final oldAlbumsDir = Directory(p.join(kiokuDir.path, 'Albums'));
    if (await oldAlbumsDir.exists()) {
      for (final entity in oldAlbumsDir.listSync()) {
        if (entity is Directory) {
          final dirId = p.basename(entity.path);
          if (!albumsList.any((a) => a['id'] == dirId)) {
            albumsList.add({
              'id': dirId,
              'name': 'Imported Album',
              'createdAt': DateTime.now().toIso8601String(),
            });
          }
        }
      }
    }

    for (final albumMap in albumsList) {
      final albumId = albumMap['id']?.toString();
      if (albumId == null || albumId.isEmpty) continue;

      final albumName = albumMap['name']?.toString() ?? 'Album';
      final createdAtIso = albumMap['createdAt']?.toString();
      final createdAt = createdAtIso != null
          ? (DateTime.tryParse(createdAtIso) ?? DateTime.now())
          : DateTime.now();
      final oldCoverPath = albumMap['coverPath']?.toString();

      // Ensure album row exists in Drift
      final existingAlbum = await (_db.select(_db.albums)..where((tbl) => tbl.id.equals(albumId))).getSingleOrNull();
      String? newCoverPath = existingAlbum?.coverPath;

      if (existingAlbum == null) {
        await _db.into(_db.albums).insert(
          AlbumsCompanion(
            id: Value(albumId),
            name: Value(albumName),
            createdAt: Value(createdAt),
            coverPath: const Value(null),
          ),
        );
        albumsImported++;
      }

      // Re-encrypt cover if present
      if (oldCoverPath != null && newCoverPath == null) {
        final oldCoverFile = File(oldCoverPath.startsWith('/')
            ? oldCoverPath
            : p.join(kiokuDir.path, oldCoverPath));
        if (await oldCoverFile.exists()) {
          try {
            final coverBytes = await oldCoverFile.readAsBytes();
            final newCoverFile = File(p.join(kiokuDir.path, 'vault', 'covers', '$albumId.enc'));
            await EncryptedEnvelopeV2.encryptStreamToFile(
              inputStream: Stream.value(coverBytes),
              destinationFile: newCoverFile,
              vaultKey: vaultKey,
            );
            newCoverPath = 'vault/covers/$albumId.enc';
            await (_db.update(_db.albums)..where((tbl) => tbl.id.equals(albumId))).write(
              AlbumsCompanion(coverPath: Value(newCoverPath)),
            );
            await SecureDelete.secureDeleteFile(oldCoverFile);
          } catch (_) {}
        }
      }

      // Get legacy album key
      final legacyAlbumKey = await _keyStore.getLegacyAlbumKey(albumId) ?? vaultKey;

      // Scan directory for old blobs
      final albumDir = Directory(p.join(oldAlbumsDir.path, albumId));
      if (await albumDir.exists()) {
        final files = albumDir.listSync().whereType<File>().toList();
        for (final blobFile in files) {
          if (!blobFile.path.endsWith('.enc')) continue;
          final blobFileName = p.basename(blobFile.path);
          final objectId = blobFileName.replaceAll('.enc', '');

          // Check if already imported
          final existingEntry = await (_db.select(_db.entries)..where((tbl) => tbl.id.equals(objectId))).getSingleOrNull();
          if (existingEntry != null) {
            entriesSkipped++;
            await SecureDelete.secureDeleteFile(blobFile);
            continue;
          }

          try {
            final blobBytes = await blobFile.readAsBytes();
            final legacyEnv = LegacyEnvelopeV1.fromBlob(blobBytes, objectId: objectId);

            // Unwrap file key with legacy album key
            final fileKey = CryptoCore.instance.unwrapKey(
              legacyEnv.wrappedFileKey,
              legacyEnv.fileKeyNonce,
              legacyAlbumKey,
            );

            // Decrypt metadata
            final metadata = CryptoCore.instance.decryptMetadata(
              legacyEnv.encryptedMetadata,
              legacyEnv.metadataNonce,
              fileKey,
            );

            final fileName = metadata['file_name']?.toString() ?? '$objectId.jpg';
            final mimeType = metadata['mime_type']?.toString() ?? 'image/jpeg';
            final caption = metadata['caption']?.toString();
            final takenAtStr = metadata['taken_at']?.toString();
            final capturedAt = takenAtStr != null ? DateTime.tryParse(takenAtStr) : null;
            final isVideo = mimeType.startsWith('video/');
            final kind = isVideo ? 'video' : 'image';

            // Decrypt media stream
            final decStream = CryptoCore.instance.decryptStream(
              Stream.fromIterable(legacyEnv.cipherChunks),
              fileKey,
            );

            // Re-encrypt into Envelope v2
            final relMediaPath = 'vault/media/$objectId.enc';
            final newMediaFile = File(p.join(kiokuDir.path, relMediaPath));
            await EncryptedEnvelopeV2.encryptStreamToFile(
              inputStream: decStream,
              destinationFile: newMediaFile,
              vaultKey: vaultKey,
            );

            // Re-encrypt thumbnail if present
            String? relThumbPath;
            if (legacyEnv.encryptedThumbnail != null &&
                legacyEnv.encryptedThumbnail!.isNotEmpty &&
                legacyEnv.thumbnailNonce != null) {
              try {
                final thumbBytes = CryptoCore.instance.unwrapKey(
                  legacyEnv.encryptedThumbnail!,
                  legacyEnv.thumbnailNonce!,
                  fileKey,
                );
                relThumbPath = 'vault/thumbs/$objectId.enc';
                final newThumbFile = File(p.join(kiokuDir.path, relThumbPath));
                await EncryptedEnvelopeV2.encryptStreamToFile(
                  inputStream: Stream.value(thumbBytes),
                  destinationFile: newThumbFile,
                  vaultKey: vaultKey,
                );
              } catch (_) {}
            }

            // Encrypt caption with vaultKey
            Uint8List? captionEnc;
            if (caption != null && caption.trim().isNotEmpty) {
              captionEnc = CryptoCore.instance.encryptText(caption.trim(), vaultKey);
            }

            final sizeBytes = await newMediaFile.length();
            final addedAt = DateTime.now();

            // Insert into Drift entries
            await _db.into(_db.entries).insert(
              EntriesCompanion(
                id: Value(objectId),
                albumId: Value(albumId),
                kind: Value(kind),
                mime: Value(mimeType),
                fileName: Value(fileName),
                sizeBytes: Value(sizeBytes),
                mediaPath: Value(relMediaPath),
                thumbPath: Value(relThumbPath),
                diaryDate: const Value(null),
                capturedAt: Value(capturedAt),
                addedAt: Value(addedAt),
                captionEnc: Value(captionEnc),
                storyEnc: const Value(null),
                needsDetails: const Value(0),
              ),
            );

            entriesImported++;

            // Securely delete old blob
            await SecureDelete.secureDeleteFile(blobFile);
          } catch (err) {
            // If individual blob fails, record and continue
            entriesSkipped++;
          }
        }

        // Clean up empty album directory
        try {
          if (albumDir.listSync().isEmpty) {
            albumDir.deleteSync();
          }
        } catch (_) {}
      }

      // Clear legacy memories cache for this album
      await _prefs.remove('$kLegacyMemoriesPrefix$albumId');
    }

    // Clean up empty oldAlbumsDir
    try {
      if (oldAlbumsDir.existsSync() && oldAlbumsDir.listSync().isEmpty) {
        oldAlbumsDir.deleteSync();
      }
    } catch (_) {}

    await _prefs.setBool(kBetaImportCompletedKey, true);

    return BetaImportSummary(
      albumsImported: albumsImported,
      entriesImported: entriesImported,
      entriesSkipped: entriesSkipped,
      completed: true,
    );
  }
}
