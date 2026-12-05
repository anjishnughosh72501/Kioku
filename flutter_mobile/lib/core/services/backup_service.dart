import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sodium/sodium.dart';

import '../crypto/crypto_core.dart';
import '../crypto/encrypted_envelope.dart';
import '../crypto/key_store.dart';
import '../crypto/recovery_service.dart';
import '../database/database.dart';

class BackupCancelledException implements Exception {
  final String message;
  const BackupCancelledException([this.message = 'Backup operation was cancelled.']);

  @override
  String toString() => message;
}

class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);

  @override
  String toString() => message;
}

class BackupAuthException implements Exception {
  final String message;
  const BackupAuthException([
    this.message = 'Incorrect recovery phrase or unauthenticated backup archive.',
  ]);

  @override
  String toString() => message;
}

class BackupCancelToken {
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
  }

  void throwIfCancelled() {
    if (_cancelled) {
      throw const BackupCancelledException();
    }
  }
}

class BackupProgress {
  final String stage;
  final int completedItems;
  final int totalItems;
  final int bytesProcessed;
  final int totalBytes;

  const BackupProgress({
    required this.stage,
    required this.completedItems,
    required this.totalItems,
    required this.bytesProcessed,
    required this.totalBytes,
  });

  double get fraction {
    if (totalItems > 0) {
      return (completedItems / totalItems).clamp(0.0, 1.0);
    }
    if (totalBytes > 0) {
      return (bytesProcessed / totalBytes).clamp(0.0, 1.0);
    }
    return 0.0;
  }
}

class BackupExportResult {
  final File outputFile;
  final int albumCount;
  final int entryCount;
  final int totalBytesWritten;

  const BackupExportResult({
    required this.outputFile,
    required this.albumCount,
    required this.entryCount,
    required this.totalBytesWritten,
  });
}

class BackupRestoreResult {
  final int albumCount;
  final int entryCount;
  final int restoredFiles;

  const BackupRestoreResult({
    required this.albumCount,
    required this.entryCount,
    required this.restoredFiles,
  });
}

/// Versioned, authenticated, streamed encrypted backup & restore service.
///
/// Format v1 (`KIOKUBAK`):
/// - 8 bytes: Magic `"KIOKUBAK"`
/// - 4 bytes: Format version (`uint32` big-endian = 1)
/// - 16 bytes: Random salt for BLAKE2b backup key derivation from 24-word recovery key
/// - Followed by framed `crypto_secretstream_xchacha20poly1305` chunks:
///     - `uint32` big-endian chunk length + chunk bytes
///     - First chunk is the 24-byte secretstream header; last chunk carries `FINAL` tag.
/// - Decrypted plaintext record stream:
///     - `0x01`: `uint32` manifest length + UTF-8 JSON manifest
///     - `0x02`: `uint16` archive path length + UTF-8 path + repeated `[uint32 chunkLen][bytes]` + `[uint32 0]`
///     - `0xFF`: End-of-archive marker
class BackupService {
  static final List<int> magicBytes = utf8.encode('KIOKUBAK'); // 8 bytes
  static const int formatVersion = 1;
  static const int saltBytes = 16;
  static const int maxManifestBytes = 64 * 1024 * 1024; // 64 MB
  static const int maxCipherFrameBytes = 2 * 1024 * 1024; // 2 MB
  static const int maxPlainFileChunkBytes = 1024 * 1024; // 1 MB
  static const int streamPlainChunkTarget = 256 * 1024; // 256 KB
  static final RegExp _validArchivePath = RegExp(r'^(media|thumbs)/[a-zA-Z0-9._-]+$');

  static const int _recordManifest = 0x01;
  static const int _recordFile = 0x02;
  static const int _recordEnd = 0xFF;

  final AppDatabase _db;
  final KeyStore _keyStore;
  final Directory? _customRootDir;

  BackupService({
    required AppDatabase database,
    KeyStore? keyStore,
    Directory? customRootDir,
  })  : _db = database,
        _keyStore = keyStore ?? KeyStore.instance,
        _customRootDir = customRootDir;

  Future<Directory> _getKiokuDir() async {
    final custom = _customRootDir;
    if (custom != null) {
      if (!await custom.exists()) {
        await custom.create(recursive: true);
      }
      return custom;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'Kioku'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Validates an archive-relative path against path traversal and unsafe characters.
  static void validateArchivePath(String archivePath) {
    if (archivePath.isEmpty ||
        archivePath.contains('\x00') ||
        archivePath.contains('\\') ||
        archivePath.contains('..') ||
        archivePath.contains(':')) {
      throw BackupFormatException('Invalid archive path: $archivePath');
    }
    if (!_validArchivePath.hasMatch(archivePath)) {
      throw BackupFormatException('Disallowed archive path: $archivePath');
    }
  }

  /// Sweeps any leftover `.restore_staging_*` directories from interrupted restores.
  static Future<int> sweepStaleRestoreStagingAtDefaultRoot() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final kiokuDir = Directory(p.join(docs.path, 'Kioku'));
      return await sweepStaleRestoreStagingInDir(kiokuDir);
    } catch (_) {
      return 0;
    }
  }

  /// Sweeps any leftover `.restore_staging_*` directories in [kiokuDir].
  static Future<int> sweepStaleRestoreStagingInDir(Directory kiokuDir) async {
    if (!await kiokuDir.exists()) return 0;
    int removed = 0;
    await for (final entity in kiokuDir.list(followLinks: false)) {
      if (entity is Directory && p.basename(entity.path).startsWith('.restore_staging_')) {
        try {
          await entity.delete(recursive: true);
          removed++;
        } catch (_) {}
      }
    }
    return removed;
  }

  /// Sweeps any leftover `.restore_staging_*` directories from interrupted restores.
  Future<int> sweepStaleRestoreStaging() async {
    final kiokuDir = await _getKiokuDir();
    return sweepStaleRestoreStagingInDir(kiokuDir);
  }

  Uint8List _deriveBackupKey(String recoveryPhrase, Uint8List salt) {
    final trimmed = recoveryPhrase.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (!RecoveryService.instance.validatePhrase(trimmed)) {
      throw const BackupAuthException('Invalid 24-word recovery phrase.');
    }
    final recoveryKey = RecoveryService.instance.phraseToKey(trimmed);
    final sodium = CryptoCore.instance.sodium;
    final contextBytes = utf8.encode('kioku-backup-v1');
    final msg = Uint8List(contextBytes.length + salt.length)
      ..setAll(0, contextBytes)
      ..setAll(contextBytes.length, salt);
    final secureRecovery = sodium.secureCopy(recoveryKey);
    try {
      return sodium.crypto.genericHash(
        message: msg,
        key: secureRecovery,
        outLen: 32,
      );
    } finally {
      secureRecovery.dispose();
      recoveryKey.fillRange(0, recoveryKey.length, 0);
    }
  }

  String _decryptAlbumName(AlbumRow row, Uint8List vaultKey) {
    if (row.nameEnc != null) {
      return CryptoCore.instance.decryptText(row.nameEnc!, vaultKey);
    }
    return row.name;
  }

  String _decryptFileName(EntryRow row, Uint8List vaultKey) {
    if (row.fileNameEnc != null) {
      return CryptoCore.instance.decryptText(row.fileNameEnc!, vaultKey);
    }
    return row.fileName;
  }

  String? _decryptDiaryDate(EntryRow row, Uint8List vaultKey) {
    if (row.diaryDateEnc != null) {
      return CryptoCore.instance.decryptText(row.diaryDateEnc!, vaultKey);
    }
    return row.diaryDate;
  }

  DateTime? _decryptCapturedAt(EntryRow row, Uint8List vaultKey) {
    if (row.capturedAtEnc != null) {
      final raw = CryptoCore.instance.decryptText(row.capturedAtEnc!, vaultKey);
      return DateTime.tryParse(raw);
    }
    return row.capturedAt;
  }

  String? _decryptOptionalText(Uint8List? blob, Uint8List vaultKey) {
    if (blob == null) return null;
    return CryptoCore.instance.decryptText(blob, vaultKey);
  }

  /// Exports all albums, entries, and encrypted media into a single versioned,
  /// authenticated, streamed backup file keyed from [recoveryPhrase].
  Future<BackupExportResult> exportBackup({
    required File destinationFile,
    required String recoveryPhrase,
    BackupCancelToken? cancelToken,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    await CryptoCore.instance.init();
    cancelToken?.throwIfCancelled();

    final kiokuDir = await _getKiokuDir();
    final vaultKey = await _keyStore.getVaultKey();
    final salt = CryptoCore.instance.sodium.randombytes.buf(saltBytes);
    final backupKey = _deriveBackupKey(recoveryPhrase, salt);

    final albumRows = await _db.select(_db.albums).get();
    final entryRows = await _db.select(_db.entries).get();

    final totalFiles = entryRows.length + entryRows.where((e) => e.thumbPath != null).length;
    onProgress?.call(BackupProgress(
      stage: 'preparing',
      completedItems: 0,
      totalItems: totalFiles,
      bytesProcessed: 0,
      totalBytes: entryRows.fold<int>(0, (sum, e) => sum + e.sizeBytes),
    ));

    final albumsJson = <Map<String, dynamic>>[];
    final entriesJson = <Map<String, dynamic>>[];
    final filesToStream = <_ExportFileSpec>[];

    // Map coverPath -> archivePath if an entry matches it.
    final mediaPathToArchive = <String, String>{};
    for (final e in entryRows) {
      final mediaArchivePath = 'media/${e.id}.bin';
      mediaPathToArchive[e.mediaPath] = mediaArchivePath;
      String? thumbArchivePath;
      if (e.thumbPath != null) {
        thumbArchivePath = 'thumbs/${e.id}.bin';
      }

      final resolvedMedia = p.isAbsolute(e.mediaPath)
          ? e.mediaPath
          : p.join(kiokuDir.path, e.mediaPath);
      filesToStream.add(_ExportFileSpec(
        archivePath: mediaArchivePath,
        sourceFile: File(resolvedMedia),
      ));
      if (thumbArchivePath != null && e.thumbPath != null) {
        final resolvedThumb = p.isAbsolute(e.thumbPath!)
            ? e.thumbPath!
            : p.join(kiokuDir.path, e.thumbPath!);
        filesToStream.add(_ExportFileSpec(
          archivePath: thumbArchivePath,
          sourceFile: File(resolvedThumb),
        ));
      }

      entriesJson.add({
        'id': e.id,
        'albumId': e.albumId,
        'kind': e.kind,
        'mime': e.mime,
        'fileName': _decryptFileName(e, vaultKey),
        'sizeBytes': e.sizeBytes,
        'mediaArchivePath': mediaArchivePath,
        'thumbArchivePath': thumbArchivePath,
        'diaryDate': _decryptDiaryDate(e, vaultKey),
        'capturedAt': _decryptCapturedAt(e, vaultKey)?.toUtc().toIso8601String(),
        'addedAt': e.addedAt.toUtc().toIso8601String(),
        'caption': _decryptOptionalText(e.captionEnc, vaultKey),
        'story': _decryptOptionalText(e.storyEnc, vaultKey),
        'needsDetails': e.needsDetails,
      });
    }

    for (final a in albumRows) {
      albumsJson.add({
        'id': a.id,
        'name': _decryptAlbumName(a, vaultKey),
        'createdAt': a.createdAt.toUtc().toIso8601String(),
        'coverArchivePath': a.coverPath != null ? mediaPathToArchive[a.coverPath!] : null,
      });
    }

    final manifestObj = {
      'formatVersion': formatVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'albums': albumsJson,
      'entries': entriesJson,
    };
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifestObj)));
    if (manifestBytes.length > maxManifestBytes) {
      throw const BackupFormatException('Manifest exceeds maximum allowed size.');
    }

    final totalPlainBytes = entryRows.fold<int>(0, (sum, e) => sum + e.sizeBytes);
    int bytesProcessed = 0;
    int completedItems = 0;

    final parent = destinationFile.parent;
    if (!await parent.exists()) {
      await parent.create(recursive: true);
    }

    final suffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final tempFile = File('${destinationFile.path}.tmp.$suffix');
    final raf = await tempFile.open(mode: FileMode.writeOnly);

    try {
      // Write unencrypted fixed header: magic (8) + version (4) + salt (16)
      await raf.writeFrom(magicBytes);
      final verBytes = ByteData(4)..setUint32(0, formatVersion);
      await raf.writeFrom(verBytes.buffer.asUint8List());
      await raf.writeFrom(salt);
      int totalBytesWritten = magicBytes.length + 4 + salt.length;

      Stream<Uint8List> buildPlaintextRecordStream() async* {
        final chunker = _ChunkAccumulator(streamPlainChunkTarget);

        // Record 0x01: Manifest
        final manifestHeader = ByteData(5)
          ..setUint8(0, _recordManifest)
          ..setUint32(1, manifestBytes.length);
        chunker.add(manifestHeader.buffer.asUint8List());
        chunker.add(manifestBytes);
        for (final c in chunker.drainFullChunks()) {
          yield c;
        }

        // Record 0x02: Files
        for (final spec in filesToStream) {
          cancelToken?.throwIfCancelled();
          if (!await spec.sourceFile.exists()) {
            throw BackupFormatException('Missing encrypted media file for ${spec.archivePath}.');
          }

          final pathBytes = utf8.encode(spec.archivePath);
          final fileHeader = ByteData(3)
            ..setUint8(0, _recordFile)
            ..setUint16(1, pathBytes.length);
          chunker.add(fileHeader.buffer.asUint8List());
          chunker.add(pathBytes);

          final decStream = EncryptedEnvelopeV2.openDecryptedStream(
            sourceFile: spec.sourceFile,
            vaultKey: vaultKey,
          );

          await for (final plainChunk in decStream) {
            cancelToken?.throwIfCancelled();
            if (plainChunk.isEmpty) continue;
            final lenBuf = ByteData(4)..setUint32(0, plainChunk.length);
            chunker.add(lenBuf.buffer.asUint8List());
            chunker.add(plainChunk);
            bytesProcessed += plainChunk.length;
            for (final c in chunker.drainFullChunks()) {
              yield c;
            }
            onProgress?.call(BackupProgress(
              stage: 'exporting',
              completedItems: completedItems,
              totalItems: totalFiles,
              bytesProcessed: bytesProcessed,
              totalBytes: totalPlainBytes,
            ));
          }

          // End-of-file sub-record marker (uint32 0)
          final eofMarker = ByteData(4)..setUint32(0, 0);
          chunker.add(eofMarker.buffer.asUint8List());
          completedItems++;
          onProgress?.call(BackupProgress(
            stage: 'exporting',
            completedItems: completedItems,
            totalItems: totalFiles,
            bytesProcessed: bytesProcessed,
            totalBytes: totalPlainBytes,
          ));
          for (final c in chunker.drainFullChunks()) {
            yield c;
          }
        }

        // Record 0xFF: End-of-Archive
        chunker.add(Uint8List.fromList([_recordEnd]));
        final tail = chunker.flushRemaining();
        if (tail.isNotEmpty) {
          yield tail;
        }
      }

      final encryptedStream = CryptoCore.instance.encryptStream(
        buildPlaintextRecordStream(),
        backupKey,
      );

      await for (final cipherChunk in encryptedStream) {
        cancelToken?.throwIfCancelled();
        final frameLen = ByteData(4)..setUint32(0, cipherChunk.length);
        await raf.writeFrom(frameLen.buffer.asUint8List());
        await raf.writeFrom(cipherChunk);
        totalBytesWritten += 4 + cipherChunk.length;
      }

      onProgress?.call(BackupProgress(
        stage: 'finalizing',
        completedItems: totalFiles,
        totalItems: totalFiles,
        bytesProcessed: bytesProcessed,
        totalBytes: totalPlainBytes,
      ));

      await raf.flush();
      await raf.close();
      await tempFile.rename(destinationFile.path);

      return BackupExportResult(
        outputFile: destinationFile,
        albumCount: albumRows.length,
        entryCount: entryRows.length,
        totalBytesWritten: totalBytesWritten,
      );
    } catch (_) {
      try {
        await raf.close();
      } catch (_) {}
      try {
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}
      rethrow;
    } finally {
      backupKey.fillRange(0, backupKey.length, 0);
    }
  }

  /// Validates the entire backup archive first (signature, recovery phrase auth,
  /// manifest schema, path traversal checks, all file records, and stream FINAL tag),
  /// re-encrypts all media into a staging directory, and only then atomically commits
  /// the restored albums, entries, and media into the live vault.
  Future<BackupRestoreResult> restoreBackup({
    required File backupFile,
    required String recoveryPhrase,
    bool replaceExisting = true,
    BackupCancelToken? cancelToken,
    void Function(BackupProgress progress)? onProgress,
  }) async {
    await CryptoCore.instance.init();
    cancelToken?.throwIfCancelled();

    if (!await backupFile.exists()) {
      throw const BackupFormatException('Selected backup file does not exist.');
    }

    final fileLength = await backupFile.length();
    if (fileLength < magicBytes.length + 4 + saltBytes + 4) {
      throw const BackupFormatException('Backup file is too small or truncated.');
    }

    final raf = await backupFile.open(mode: FileMode.read);
    Uint8List? backupKey;
    Directory? stagingDir;

    try {
      // 1. Read & verify unencrypted header
      final headerBuf = await raf.read(magicBytes.length + 4 + saltBytes);
      if (headerBuf.length < magicBytes.length + 4 + saltBytes) {
        throw const BackupFormatException('Truncated backup header.');
      }
      for (int i = 0; i < magicBytes.length; i++) {
        if (headerBuf[i] != magicBytes[i]) {
          throw const BackupFormatException('Not a valid Kioku backup file.');
        }
      }
      final headerData = ByteData.sublistView(headerBuf);
      final version = headerData.getUint32(magicBytes.length);
      if (version != formatVersion) {
        throw BackupFormatException('Unsupported backup version: $version.');
      }
      final salt = Uint8List.sublistView(
        headerBuf,
        magicBytes.length + 4,
        magicBytes.length + 4 + saltBytes,
      );

      backupKey = _deriveBackupKey(recoveryPhrase, salt);

      // 2. Determine target vaultKey (existing or fresh candidate)
      final hadVaultKey = await _keyStore.hasVaultKey();
      final Uint8List targetVaultKey =
          hadVaultKey ? await _keyStore.getVaultKey() : CryptoCore.instance.generateRandomKey();

      final kiokuDir = await _getKiokuDir();
      final suffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
      stagingDir = Directory(p.join(kiokuDir.path, '.restore_staging_$suffix'));
      await stagingDir.create(recursive: true);

      // 3. Stream framed cipher chunks into CryptoCore.decryptStream
      bool receivedFirstPlainChunk = false;
      int bytesReadFromFile = headerBuf.length;

      Stream<Uint8List> readCipherFrames() async* {
        while (true) {
          cancelToken?.throwIfCancelled();
          final lenBytes = await raf.read(4);
          if (lenBytes.isEmpty) {
            break;
          }
          if (lenBytes.length < 4) {
            throw const BackupFormatException('Truncated frame length in backup archive.');
          }
          bytesReadFromFile += 4;
          final frameLen = ByteData.sublistView(lenBytes).getUint32(0);
          if (frameLen == 0 || frameLen > maxCipherFrameBytes) {
            throw BackupFormatException('Invalid backup frame length: $frameLen.');
          }
          final cipherBytes = await raf.read(frameLen);
          if (cipherBytes.length < frameLen) {
            throw const BackupFormatException('Truncated encrypted frame in backup archive.');
          }
          bytesReadFromFile += frameLen;
          yield cipherBytes;
        }
      }

      final decryptedStream = CryptoCore.instance.decryptStream(
        readCipherFrames(),
        backupKey,
      );

      final reader = _BufferedStreamReader(decryptedStream);
      try {
        // 4. Read Record 0x01 (Manifest)
        final firstByte = await reader.readExact(1);
        receivedFirstPlainChunk = true;
        if (firstByte[0] != _recordManifest) {
          throw const BackupFormatException('Backup archive missing manifest record.');
        }
        final manifestLenBytes = await reader.readExact(4);
        final manifestLen = ByteData.sublistView(manifestLenBytes).getUint32(0);
        if (manifestLen == 0 || manifestLen > maxManifestBytes) {
          throw BackupFormatException('Invalid manifest length: $manifestLen.');
        }
        final manifestRaw = await reader.readExact(manifestLen);
        final dynamic decoded = jsonDecode(utf8.decode(manifestRaw));
        if (decoded is! Map<String, dynamic>) {
          throw const BackupFormatException('Invalid manifest JSON structure.');
        }
        final manifestVersion = decoded['formatVersion'];
        if (manifestVersion != formatVersion) {
          throw BackupFormatException('Unsupported manifest version: $manifestVersion.');
        }

        final albumsRaw = decoded['albums'];
        final entriesRaw = decoded['entries'];
        if (albumsRaw is! List || entriesRaw is! List) {
          throw const BackupFormatException('Manifest missing albums or entries lists.');
        }

        final albums = <_RestoredAlbum>[];
        for (final item in albumsRaw) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid album entry in manifest.');
          }
          final id = item['id'] as String?;
          final name = item['name'] as String?;
          final createdAtStr = item['createdAt'] as String?;
          final coverArchivePath = item['coverArchivePath'] as String?;
          if (id == null || id.isEmpty || name == null || createdAtStr == null) {
            throw const BackupFormatException('Incomplete album metadata in manifest.');
          }
          if (coverArchivePath != null) {
            validateArchivePath(coverArchivePath);
          }
          albums.add(_RestoredAlbum(
            id: id,
            name: name,
            createdAt: DateTime.parse(createdAtStr),
            coverArchivePath: coverArchivePath,
          ));
        }

        final expectedArchiveFiles = <String>{};
        final entries = <_RestoredEntry>[];
        for (final item in entriesRaw) {
          if (item is! Map<String, dynamic>) {
            throw const BackupFormatException('Invalid diary entry in manifest.');
          }
          final id = item['id'] as String?;
          final albumId = item['albumId'] as String?;
          final kind = item['kind'] as String?;
          final mime = item['mime'] as String?;
          final fileName = item['fileName'] as String?;
          final sizeBytes = item['sizeBytes'] as int?;
          final mediaArchivePath = item['mediaArchivePath'] as String?;
          final thumbArchivePath = item['thumbArchivePath'] as String?;
          final diaryDate = item['diaryDate'] as String?;
          final capturedAtStr = item['capturedAt'] as String?;
          final addedAtStr = item['addedAt'] as String?;
          final caption = item['caption'] as String?;
          final story = item['story'] as String?;
          final needsDetails = (item['needsDetails'] as int?) ?? 0;

          if (id == null ||
              id.isEmpty ||
              albumId == null ||
              albumId.isEmpty ||
              kind == null ||
              mime == null ||
              fileName == null ||
              sizeBytes == null ||
              mediaArchivePath == null ||
              addedAtStr == null) {
            throw const BackupFormatException('Incomplete entry metadata in manifest.');
          }
          validateArchivePath(mediaArchivePath);
          expectedArchiveFiles.add(mediaArchivePath);
          if (thumbArchivePath != null) {
            validateArchivePath(thumbArchivePath);
            expectedArchiveFiles.add(thumbArchivePath);
          }

          entries.add(_RestoredEntry(
            id: id,
            albumId: albumId,
            kind: kind,
            mime: mime,
            fileName: fileName,
            sizeBytes: sizeBytes,
            mediaArchivePath: mediaArchivePath,
            thumbArchivePath: thumbArchivePath,
            diaryDate: diaryDate,
            capturedAt: capturedAtStr != null ? DateTime.parse(capturedAtStr) : null,
            addedAt: DateTime.parse(addedAtStr),
            caption: caption,
            story: story,
            needsDetails: needsDetails,
          ));
        }

        onProgress?.call(BackupProgress(
          stage: 'restoring',
          completedItems: 0,
          totalItems: expectedArchiveFiles.length,
          bytesProcessed: bytesReadFromFile,
          totalBytes: fileLength,
        ));

        // 5. Stream file records into stagingDir (re-encrypted with targetVaultKey)
        final stagedFiles = <String, File>{};
        while (true) {
          cancelToken?.throwIfCancelled();
          final tag = (await reader.readExact(1))[0];
          if (tag == _recordEnd) {
            break;
          }
          if (tag != _recordFile) {
            throw BackupFormatException('Unexpected record tag: $tag.');
          }
          final pathLenBytes = await reader.readExact(2);
          final pathLen = ByteData.sublistView(pathLenBytes).getUint16(0);
          if (pathLen == 0 || pathLen > 512) {
            throw BackupFormatException('Invalid archive path length: $pathLen.');
          }
          final archivePath = utf8.decode(await reader.readExact(pathLen));
          validateArchivePath(archivePath);
          if (!expectedArchiveFiles.contains(archivePath)) {
            throw BackupFormatException('Unexpected file not in manifest: $archivePath.');
          }
          if (stagedFiles.containsKey(archivePath)) {
            throw BackupFormatException('Duplicate file record in archive: $archivePath.');
          }

          final safeName = '${stagedFiles.length}_${p.basename(archivePath)}.enc';
          final stagedFile = File(p.join(stagingDir.path, safeName));
          if (!p.isWithin(stagingDir.path, stagedFile.path)) {
            throw BackupFormatException('Path traversal rejected for $archivePath.');
          }

          Stream<Uint8List> readFileSubChunks() async* {
            while (true) {
              cancelToken?.throwIfCancelled();
              final chunkLenBytes = await reader.readExact(4);
              final chunkLen = ByteData.sublistView(chunkLenBytes).getUint32(0);
              if (chunkLen == 0) {
                break;
              }
              if (chunkLen > maxPlainFileChunkBytes) {
                throw BackupFormatException('File sub-chunk too large: $chunkLen.');
              }
              yield await reader.readExact(chunkLen);
            }
          }

          await EncryptedEnvelopeV2.encryptStreamToFile(
            inputStream: readFileSubChunks(),
            destinationFile: stagedFile,
            vaultKey: targetVaultKey,
          );

          stagedFiles[archivePath] = stagedFile;
          onProgress?.call(BackupProgress(
            stage: 'restoring',
            completedItems: stagedFiles.length,
            totalItems: expectedArchiveFiles.length,
            bytesProcessed: bytesReadFromFile,
            totalBytes: fileLength,
          ));
        }

        // Verify no trailing plaintext bytes and wait for secretStream FINAL verification.
        await reader.verifyEof();

        if (stagedFiles.length != expectedArchiveFiles.length) {
          throw const BackupFormatException('Backup archive is missing referenced media files.');
        }

        // 6. Phase B: Atomic Commit (only reached after entire archive verified!)
        cancelToken?.throwIfCancelled();

        final vaultDir = Directory(p.join(kiokuDir.path, 'vault'));
        final vaultMediaDir = Directory(p.join(vaultDir.path, 'media'));
        final vaultThumbsDir = Directory(p.join(vaultDir.path, 'thumbs'));
        if (!await vaultMediaDir.exists()) {
          await vaultMediaDir.create(recursive: true);
        }
        if (!await vaultThumbsDir.exists()) {
          await vaultThumbsDir.create(recursive: true);
        }

        final existingFilesToDelete = <File>[];
        if (replaceExisting && await vaultDir.exists()) {
          await for (final entity in vaultDir.list(recursive: true, followLinks: false)) {
            if (entity is File) {
              existingFilesToDelete.add(entity);
            }
          }
        }

        final finalRelPathsByArchive = <String, String>{};
        for (final entry in stagedFiles.entries) {
          final isThumb = entry.key.startsWith('thumbs/');
          final subFolder = isThumb ? 'thumbs' : 'media';
          final base = p.basenameWithoutExtension(entry.key);
          final relPath = 'vault/$subFolder/${suffix}_$base.enc';
          final destFile = File(p.join(kiokuDir.path, relPath));
          await entry.value.rename(destFile.path);
          finalRelPathsByArchive[entry.key] = relPath;
        }

        await _db.transaction(() async {
          if (replaceExisting) {
            await _db.delete(_db.entries).go();
            await _db.delete(_db.albums).go();
          }

          for (final a in albums) {
            final nameEnc = CryptoCore.instance.encryptText(a.name, targetVaultKey);
            final coverPath =
                a.coverArchivePath != null ? finalRelPathsByArchive[a.coverArchivePath!] : null;
            await _db.into(_db.albums).insertOnConflictUpdate(
                  AlbumsCompanion.insert(
                    id: a.id,
                    name: '',
                    nameEnc: Value(nameEnc),
                    createdAt: a.createdAt,
                    coverPath: Value(coverPath),
                  ),
                );
          }

          for (final e in entries) {
            final mediaPath = finalRelPathsByArchive[e.mediaArchivePath]!;
            final thumbPath =
                e.thumbArchivePath != null ? finalRelPathsByArchive[e.thumbArchivePath!] : null;
            final fileNameEnc = CryptoCore.instance.encryptText(e.fileName, targetVaultKey);
            final diaryDateEnc = e.diaryDate != null
                ? CryptoCore.instance.encryptText(e.diaryDate!, targetVaultKey)
                : null;
            final capturedAtEnc = e.capturedAt != null
                ? CryptoCore.instance.encryptText(e.capturedAt!.toIso8601String(), targetVaultKey)
                : null;
            final captionEnc = e.caption != null
                ? CryptoCore.instance.encryptText(e.caption!, targetVaultKey)
                : null;
            final storyEnc =
                e.story != null ? CryptoCore.instance.encryptText(e.story!, targetVaultKey) : null;

            await _db.into(_db.entries).insertOnConflictUpdate(
                  EntriesCompanion.insert(
                    id: e.id,
                    albumId: e.albumId,
                    kind: e.kind,
                    mime: e.mime,
                    fileName: '',
                    fileNameEnc: Value(fileNameEnc),
                    sizeBytes: e.sizeBytes,
                    mediaPath: mediaPath,
                    thumbPath: Value(thumbPath),
                    diaryDate: const Value(null),
                    diaryDateEnc: Value(diaryDateEnc),
                    capturedAt: const Value(null),
                    capturedAtEnc: Value(capturedAtEnc),
                    addedAt: e.addedAt,
                    captionEnc: Value(captionEnc),
                    storyEnc: Value(storyEnc),
                    needsDetails: Value(e.needsDetails),
                  ),
                );
          }
        });

        if (!hadVaultKey) {
          await _keyStore.storeFreshVaultKey(
            vaultKey: targetVaultKey,
            recoveryPhrase: recoveryPhrase,
          );
        }

        // Delete superseded vault files only after DB commit succeeded.
        for (final oldFile in existingFilesToDelete) {
          try {
            if (await oldFile.exists()) {
              await oldFile.delete();
            }
          } catch (_) {}
        }

        onProgress?.call(BackupProgress(
          stage: 'finalizing',
          completedItems: expectedArchiveFiles.length,
          totalItems: expectedArchiveFiles.length,
          bytesProcessed: fileLength,
          totalBytes: fileLength,
        ));

        return BackupRestoreResult(
          albumCount: albums.length,
          entryCount: entries.length,
          restoredFiles: stagedFiles.length,
        );
      } on SodiumException {
        if (!receivedFirstPlainChunk) {
          throw const BackupAuthException();
        }
        throw const BackupFormatException('Backup archive is corrupted or tampered.');
      } finally {
        await reader.cancel();
      }
    } finally {
      backupKey?.fillRange(0, backupKey.length, 0);
      try {
        await raf.close();
      } catch (_) {}
      if (stagingDir != null) {
        try {
          if (await stagingDir.exists()) {
            await stagingDir.delete(recursive: true);
          }
        } catch (_) {}
      }
    }
  }
}

class _ExportFileSpec {
  final String archivePath;
  final File sourceFile;

  const _ExportFileSpec({
    required this.archivePath,
    required this.sourceFile,
  });
}

class _RestoredAlbum {
  final String id;
  final String name;
  final DateTime createdAt;
  final String? coverArchivePath;

  const _RestoredAlbum({
    required this.id,
    required this.name,
    required this.createdAt,
    this.coverArchivePath,
  });
}

class _RestoredEntry {
  final String id;
  final String albumId;
  final String kind;
  final String mime;
  final String fileName;
  final int sizeBytes;
  final String mediaArchivePath;
  final String? thumbArchivePath;
  final String? diaryDate;
  final DateTime? capturedAt;
  final DateTime addedAt;
  final String? caption;
  final String? story;
  final int needsDetails;

  const _RestoredEntry({
    required this.id,
    required this.albumId,
    required this.kind,
    required this.mime,
    required this.fileName,
    required this.sizeBytes,
    required this.mediaArchivePath,
    this.thumbArchivePath,
    this.diaryDate,
    this.capturedAt,
    required this.addedAt,
    this.caption,
    this.story,
    required this.needsDetails,
  });
}

class _ChunkAccumulator {
  final int targetSize;
  final BytesBuilder _builder = BytesBuilder(copy: false);

  _ChunkAccumulator(this.targetSize);

  void add(List<int> bytes) {
    _builder.add(bytes);
  }

  List<Uint8List> drainFullChunks() {
    if (_builder.length < targetSize) return const [];
    final all = _builder.takeBytes();
    final out = <Uint8List>[];
    int offset = 0;
    while (offset + targetSize <= all.length) {
      out.add(Uint8List.fromList(Uint8List.sublistView(all, offset, offset + targetSize)));
      offset += targetSize;
    }
    if (offset < all.length) {
      _builder.add(Uint8List.sublistView(all, offset));
    }
    return out;
  }

  Uint8List flushRemaining() => _builder.takeBytes();
}

class _BufferedStreamReader {
  final StreamIterator<Uint8List> _iterator;
  Uint8List _current = Uint8List(0);
  int _offset = 0;
  bool _done = false;

  _BufferedStreamReader(Stream<Uint8List> stream) : _iterator = StreamIterator(stream);

  Future<Uint8List> readExact(int length) async {
    if (length == 0) return Uint8List(0);
    final result = Uint8List(length);
    int written = 0;

    while (written < length) {
      final available = _current.length - _offset;
      if (available > 0) {
        final toCopy = (length - written) < available ? (length - written) : available;
        result.setRange(written, written + toCopy, _current, _offset);
        _offset += toCopy;
        written += toCopy;
      } else {
        if (_done || !(await _iterator.moveNext())) {
          _done = true;
          throw const BackupFormatException('Unexpected end of backup stream.');
        }
        _current = _iterator.current;
        _offset = 0;
      }
    }
    return result;
  }

  Future<void> verifyEof() async {
    if (_offset < _current.length) {
      throw const BackupFormatException('Unexpected trailing bytes in backup stream.');
    }
    if (!_done && await _iterator.moveNext()) {
      if (_iterator.current.isNotEmpty) {
        throw const BackupFormatException('Unexpected trailing chunk in backup stream.');
      }
    }
  }

  Future<void> cancel() async {
    _done = true;
    await _iterator.cancel();
  }
}
