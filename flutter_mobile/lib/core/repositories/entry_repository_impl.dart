import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:drift/drift.dart';
import 'package:exif/exif.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../crypto/crypto_core.dart';
import '../crypto/encrypted_envelope.dart';
import '../crypto/key_store.dart';
import '../database/database.dart';
import '../models/album.dart';
import '../models/diary_entry.dart';
import '../models/entry_cursor.dart';
import '../models/entry_details.dart';
import '../models/import_progress.dart';
import '../utils/lru_cache.dart';
import 'entry_repository.dart';

class EntryRepositoryImpl implements EntryRepository {
  final AppDatabase _db;
  final KeyStore _keyStore;
  final Directory? _customRootDir;
  final Directory? _customVideoCacheDir;

  final ByteBudgetLruCache _thumbCache;
  final ByteBudgetLruCache _mediaCache;

  EntryRepositoryImpl({
    required AppDatabase database,
    KeyStore? keyStore,
    Directory? customRootDir,
    Directory? customVideoCacheDir,
    int maxThumbCacheBytes = 25 * 1024 * 1024,
    int maxMediaCacheBytes = 50 * 1024 * 1024,
  })  : _db = database,
        _keyStore = keyStore ?? KeyStore.instance,
        _customRootDir = customRootDir,
        _customVideoCacheDir = customVideoCacheDir,
        _thumbCache = ByteBudgetLruCache(maxBytes: maxThumbCacheBytes),
        _mediaCache = ByteBudgetLruCache(maxBytes: maxMediaCacheBytes);

  static Future<Directory> defaultVideoCacheDir() async {
    final temp = await getTemporaryDirectory();
    return Directory(p.join(temp.path, 'kioku_video_cache'));
  }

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

  // ===== Album Methods =====

  @override
  Stream<List<Album>> watchAlbums() {
    final query = _db.select(_db.albums)..orderBy([(tbl) => OrderingTerm.desc(tbl.createdAt)]);
    return query.watch().map((rows) => rows.map((r) => Album(
          id: r.id,
          name: r.name,
          createdAt: r.createdAt,
          coverPath: r.coverPath,
        )).toList());
  }

  @override
  Future<Album> createAlbum(String name) async {
    final randomSuffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final albumId = 'album_${DateTime.now().millisecondsSinceEpoch}_$randomSuffix';
    final now = DateTime.now();

    await _db.into(_db.albums).insert(
      AlbumsCompanion(
        id: Value(albumId),
        name: Value(name),
        createdAt: Value(now),
        coverPath: const Value(null),
      ),
    );

    return Album(
      id: albumId,
      name: name,
      createdAt: now,
    );
  }

  @override
  Future<void> renameAlbum(String id, String name) async {
    final update = _db.update(_db.albums)..where((tbl) => tbl.id.equals(id));
    await update.write(AlbumsCompanion(name: Value(name)));
  }

  @override
  Future<void> deleteAlbum(String id) async {
    final kiokuDir = await _getKiokuDir();

    // 1. Fetch entries in this album to clean up files and caches
    final entries = await (_db.select(_db.entries)..where((tbl) => tbl.albumId.equals(id))).get();
    for (final e in entries) {
      _thumbCache.remove(e.id);
      _mediaCache.remove(e.id);

      final mediaFile = File(p.join(kiokuDir.path, e.mediaPath));
      if (await mediaFile.exists()) {
        try {
          await mediaFile.delete();
        } catch (_) {}
      }

      if (e.thumbPath != null) {
        final thumbFile = File(p.join(kiokuDir.path, e.thumbPath!));
        if (await thumbFile.exists()) {
          try {
            await thumbFile.delete();
          } catch (_) {}
        }
      }
    }

    // 2. Clean up album cover
    final album = await (_db.select(_db.albums)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (album?.coverPath != null) {
      final coverFile = File(p.join(kiokuDir.path, album!.coverPath!));
      if (await coverFile.exists()) {
        try {
          await coverFile.delete();
        } catch (_) {}
      }
    }

    // 3. Delete from database (foreign key cascade deletes entries)
    await (_db.delete(_db.albums)..where((tbl) => tbl.id.equals(id))).go();
  }

  @override
  Future<void> setCover(String albumId, File? image) async {
    final kiokuDir = await _getKiokuDir();
    final coverFile = File(p.join(kiokuDir.path, 'vault', 'covers', '$albumId.enc'));

    if (image == null) {
      if (await coverFile.exists()) {
        try {
          await coverFile.delete();
        } catch (_) {}
      }
      final update = _db.update(_db.albums)..where((tbl) => tbl.id.equals(albumId));
      await update.write(const AlbumsCompanion(coverPath: Value(null)));
      return;
    }

    final vaultKey = await _keyStore.getVaultKey();
    Uint8List coverBytes = await image.readAsBytes();

    try {
      final compressed = await FlutterImageCompress.compressWithList(
        coverBytes,
        minWidth: 800,
        minHeight: 800,
        quality: 80,
        format: CompressFormat.jpeg,
      );
      if (compressed.isNotEmpty) {
        coverBytes = compressed;
      }
    } catch (_) {}

    await EncryptedEnvelopeV2.encryptStreamToFile(
      inputStream: Stream.value(coverBytes),
      destinationFile: coverFile,
      vaultKey: vaultKey,
    );

    final relPath = 'vault/covers/$albumId.enc';
    final update = _db.update(_db.albums)..where((tbl) => tbl.id.equals(albumId));
    await update.write(AlbumsCompanion(coverPath: Value(relPath)));
  }

  @override
  Future<Uint8List?> albumCoverBytes(String albumId) async {
    final album = await (_db.select(_db.albums)..where((tbl) => tbl.id.equals(albumId))).getSingleOrNull();
    if (album?.coverPath == null) return null;
    final kiokuDir = await _getKiokuDir();
    final coverFile = File(p.join(kiokuDir.path, album!.coverPath!));
    if (!await coverFile.exists()) {
      final direct = File(album.coverPath!);
      if (await direct.exists()) {
        return await direct.readAsBytes();
      }
      return null;
    }

    try {
      final vaultKey = await _keyStore.getVaultKey();
      return await EncryptedEnvelopeV2.decryptToMemory(
        sourceFile: coverFile,
        vaultKey: vaultKey,
      );
    } catch (_) {
      try {
        return await coverFile.readAsBytes();
      } catch (_) {
        return null;
      }
    }
  }

  // ===== Entry Methods =====

  @override
  Stream<List<DiaryEntry>> watchEntries({
    String? albumId,
    int limit = 40,
    EntryCursor? after,
  }) {
    final whereClauses = <String>[];
    final variables = <Variable>[];

    if (albumId != null) {
      whereClauses.add('album_id = ?');
      variables.add(Variable<String>(albumId));
    }

    const effectiveDateExpr =
        "COALESCE(diary_date, strftime('%Y-%m-%d', datetime(captured_at, 'unixepoch')), strftime('%Y-%m-%d', datetime(added_at, 'unixepoch')))";

    if (after != null) {
      whereClauses.add(
        '($effectiveDateExpr < ? OR '
        '($effectiveDateExpr = ? AND (added_at < ? OR (added_at = ? AND id < ?))))',
      );
      variables.add(Variable<String>(after.effectiveDateString));
      variables.add(Variable<String>(after.effectiveDateString));
      variables.add(Variable<DateTime>(after.addedAt));
      variables.add(Variable<DateTime>(after.addedAt));
      variables.add(Variable<String>(after.id));
    }

    final whereString = whereClauses.isNotEmpty ? 'WHERE ${whereClauses.join(' AND ')}' : '';
    final query =
        'SELECT * FROM entries $whereString '
        'ORDER BY $effectiveDateExpr DESC, added_at DESC, id DESC '
        'LIMIT $limit';

    return _db.customSelect(
      query,
      variables: variables,
      readsFrom: {_db.entries},
    ).watch().asyncMap((rows) async {
      final vaultKey = await _keyStore.getVaultKey();
      return rows.map((r) => _mapCustomRowToDiaryEntry(r, vaultKey)).toList();
    });
  }

  @override
  Future<DiaryEntry?> getEntry(String id) async {
    final query = _db.select(_db.entries)..where((tbl) => tbl.id.equals(id));
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    final vaultKey = await _keyStore.getVaultKey();
    return _mapEntryDataToDiaryEntry(row, vaultKey);
  }

  @override
  Future<DiaryEntry> addEntry({
    required String albumId,
    required File file,
    EntryDetails details = const EntryDetails(),
    bool needsDetails = false,
  }) async {
    await CryptoCore.instance.init();
    final vaultKey = await _keyStore.getVaultKey();
    final kiokuDir = await _getKiokuDir();

    final randomSuffix = Random().nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0');
    final entryId = 'entry_${DateTime.now().millisecondsSinceEpoch}_$randomSuffix';

    final mime = lookupMimeType(file.path) ?? 'application/octet-stream';
    final isVideo = mime.startsWith('video/');
    final kind = isVideo ? 'video' : 'image';
    final fileName = p.basename(file.path);
    final sizeBytes = await file.length();

    final relMediaPath = 'vault/media/$entryId.enc';
    final mediaFile = File(p.join(kiokuDir.path, relMediaPath));

    String? relThumbPath;
    DateTime? capturedAt;

    if (!isVideo) {
      // 1. Read capture date from EXIF if not provided in details
      if (details.date == null) {
        capturedAt = await _readExifDate(file);
      }

      // 2. Compress photo (max 1920 px, quality 82)
      Uint8List imageBytes = await file.readAsBytes();
      try {
        final compressed = await FlutterImageCompress.compressWithList(
          imageBytes,
          minWidth: 1920,
          minHeight: 1920,
          quality: 82,
          format: CompressFormat.jpeg,
        );
        if (compressed.isNotEmpty) {
          imageBytes = compressed;
        }
      } on MissingPluginException {
        // Test environment fallback
      } catch (_) {}

      // 3. Write encrypted media
      await EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: Stream.value(imageBytes),
        destinationFile: mediaFile,
        vaultKey: vaultKey,
      );

      // 4. Generate 400px thumbnail
      try {
        final thumbBytes = await FlutterImageCompress.compressWithList(
          imageBytes,
          minWidth: 400,
          minHeight: 400,
          quality: 75,
          format: CompressFormat.jpeg,
        );
        if (thumbBytes.isNotEmpty) {
          relThumbPath = 'vault/thumbs/$entryId.enc';
          final thumbFile = File(p.join(kiokuDir.path, relThumbPath));
          await EncryptedEnvelopeV2.encryptStreamToFile(
            inputStream: Stream.value(thumbBytes),
            destinationFile: thumbFile,
            vaultKey: vaultKey,
          );
        }
      } on MissingPluginException {
        // Test environment fallback
      } catch (_) {}
    } else {
      // Video streaming: never call readAsBytes on a video!
      await EncryptedEnvelopeV2.encryptStreamToFile(
        inputStream: file.openRead().map((chunk) => Uint8List.fromList(chunk)),
        destinationFile: mediaFile,
        vaultKey: vaultKey,
      );
    }

    // 5. Encrypt caption and story
    Uint8List? captionEnc;
    if (details.caption != null && details.caption!.trim().isNotEmpty) {
      captionEnc = CryptoCore.instance.encryptText(details.caption!.trim(), vaultKey);
    }

    Uint8List? storyEnc;
    if (details.story != null && details.story!.trim().isNotEmpty) {
      storyEnc = CryptoCore.instance.encryptText(details.story!.trim(), vaultKey);
    }

    final addedAt = DateTime.now();

    await _db.into(_db.entries).insert(
      EntriesCompanion(
        id: Value(entryId),
        albumId: Value(albumId),
        kind: Value(kind),
        mime: Value(mime),
        fileName: Value(fileName),
        sizeBytes: Value(sizeBytes),
        mediaPath: Value(relMediaPath),
        thumbPath: Value(relThumbPath),
        diaryDate: Value(details.diaryDateString),
        capturedAt: Value(capturedAt),
        addedAt: Value(addedAt),
        captionEnc: Value(captionEnc),
        storyEnc: Value(storyEnc),
        needsDetails: Value(needsDetails ? 1 : 0),
      ),
    );

    return DiaryEntry(
      id: entryId,
      albumId: albumId,
      kind: kind,
      mime: mime,
      fileName: fileName,
      sizeBytes: sizeBytes,
      mediaPath: relMediaPath,
      thumbPath: relThumbPath,
      diaryDate: details.diaryDateString,
      capturedAt: capturedAt,
      addedAt: addedAt,
      caption: details.caption,
      story: details.story,
      needsDetails: needsDetails,
    );
  }

  @override
  Stream<ImportProgress> importMany({
    required String albumId,
    required List<File> files,
  }) async* {
    int completed = 0;
    int failed = 0;
    final failedFiles = <String>[];

    yield ImportProgress(
      completed: 0,
      total: files.length,
      failed: 0,
      currentFileName: files.isNotEmpty ? p.basename(files.first.path) : null,
    );

    for (final f in files) {
      final fileName = p.basename(f.path);
      try {
        final entry = await addEntry(
          albumId: albumId,
          file: f,
          details: const EntryDetails(),
          needsDetails: true,
        );
        completed++;
        yield ImportProgress(
          completed: completed,
          total: files.length,
          failed: failed,
          currentEntry: entry,
          currentFileName: fileName,
          failedFiles: List.unmodifiable(failedFiles),
        );
      } catch (err) {
        failed++;
        failedFiles.add(f.path);
        yield ImportProgress(
          completed: completed,
          total: files.length,
          failed: failed,
          currentFileName: fileName,
          failedFiles: List.unmodifiable(failedFiles),
        );
      }
    }

    yield ImportProgress(
      completed: completed,
      total: files.length,
      failed: failed,
      isDone: true,
      failedFiles: List.unmodifiable(failedFiles),
    );
  }

  @override
  Future<void> updateDetails(String id, EntryDetails details) async {
    final vaultKey = await _keyStore.getVaultKey();

    final existing = await (_db.select(_db.entries)
          ..where((tbl) => tbl.id.equals(id)))
        .getSingleOrNull();

    bool preserveCaption = false;
    if (existing?.captionEnc != null) {
      try {
        CryptoCore.instance.decryptText(existing!.captionEnc!, vaultKey);
      } catch (_) {
        preserveCaption = true;
      }
    }

    bool preserveStory = false;
    if (existing?.storyEnc != null) {
      try {
        CryptoCore.instance.decryptText(existing!.storyEnc!, vaultKey);
      } catch (_) {
        preserveStory = true;
      }
    }

    Uint8List? captionEnc;
    if (!preserveCaption && details.caption != null && details.caption!.trim().isNotEmpty) {
      captionEnc = CryptoCore.instance.encryptText(details.caption!.trim(), vaultKey);
    }

    Uint8List? storyEnc;
    if (!preserveStory && details.story != null && details.story!.trim().isNotEmpty) {
      storyEnc = CryptoCore.instance.encryptText(details.story!.trim(), vaultKey);
    }

    final update = _db.update(_db.entries)..where((tbl) => tbl.id.equals(id));
    await update.write(
      EntriesCompanion(
        diaryDate: Value(details.diaryDateString),
        captionEnc: preserveCaption ? const Value.absent() : Value(captionEnc),
        storyEnc: preserveStory ? const Value.absent() : Value(storyEnc),
        needsDetails: const Value(0),
      ),
    );
  }

  @override
  Future<void> markDetailsDone(String id) async {
    final update = _db.update(_db.entries)..where((tbl) => tbl.id.equals(id));
    await update.write(const EntriesCompanion(needsDetails: Value(0)));
  }

  @override
  Stream<int> watchNeedsDetailsCount({String? albumId}) {
    final countCol = _db.entries.id.count();
    final query = _db.selectOnly(_db.entries)
      ..addColumns([countCol])
      ..where(_db.entries.needsDetails.equals(1));
    if (albumId != null) {
      query.where(_db.entries.albumId.equals(albumId));
    }
    return query.watchSingle().map((row) => row.read(countCol) ?? 0);
  }

  @override
  Stream<List<DiaryEntry>> watchNeedsDetailsEntries({String? albumId}) {
    final query = _db.select(_db.entries)
      ..where((tbl) => tbl.needsDetails.equals(1))
      ..orderBy([(tbl) => OrderingTerm.asc(tbl.addedAt)]);
    if (albumId != null) {
      query.where((tbl) => tbl.albumId.equals(albumId));
    }
    return query.watch().asyncMap((rows) async {
      final vaultKey = await _keyStore.getVaultKey();
      return rows.map((r) => _mapEntryDataToDiaryEntry(r, vaultKey)).toList();
    });
  }

  @override
  Future<void> deleteEntry(String id) async {
    final kiokuDir = await _getKiokuDir();
    final entry = await (_db.select(_db.entries)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

    _thumbCache.remove(id);
    _mediaCache.remove(id);

    if (entry != null) {
      final mediaFile = File(p.join(kiokuDir.path, entry.mediaPath));
      if (await mediaFile.exists()) {
        try {
          await mediaFile.delete();
        } catch (_) {}
      }

      if (entry.thumbPath != null) {
        final thumbFile = File(p.join(kiokuDir.path, entry.thumbPath!));
        if (await thumbFile.exists()) {
          try {
            await thumbFile.delete();
          } catch (_) {}
        }
      }
    }

    // Temporary video copy cleanup
    final tempDir = Directory(p.join(kiokuDir.path, 'temp'));
    if (await tempDir.exists()) {
      try {
        final tempFiles = tempDir.listSync();
        for (final tf in tempFiles) {
          if (p.basename(tf.path).startsWith('${id}_')) {
            tf.deleteSync();
          }
        }
      } catch (_) {}
    }

    await (_db.delete(_db.entries)..where((tbl) => tbl.id.equals(id))).go();
  }

  @override
  Future<Uint8List?> thumbnailBytes(String id) async {
    final cached = _thumbCache.get(id);
    if (cached != null) {
      return cached;
    }
    final entry = await getEntry(id);
    if (entry == null) return null;

    final kiokuDir = await _getKiokuDir();
    final vaultKey = await _keyStore.getVaultKey();

    if (entry.thumbPath != null) {
      final thumbFile = File(p.join(kiokuDir.path, entry.thumbPath!));
      if (await thumbFile.exists()) {
        try {
          final bytes = await EncryptedEnvelopeV2.decryptToMemory(
            sourceFile: thumbFile,
            vaultKey: vaultKey,
          );
          _thumbCache.put(id, bytes);
          return bytes;
        } catch (_) {}
      }
    }

    if (!entry.isVideo) {
      try {
        final bytes = await mediaBytes(id);
        _thumbCache.put(id, bytes);
        return bytes;
      } catch (_) {}
    }
    return null;
  }

  @override
  Future<Uint8List> mediaBytes(String id) async {
    final cached = _mediaCache.get(id);
    if (cached != null) {
      return cached;
    }
    final entry = await getEntry(id);
    if (entry == null) {
      throw StateError('Entry $id not found');
    }
    final kiokuDir = await _getKiokuDir();
    final vaultKey = await _keyStore.getVaultKey();
    final mediaFile = File(p.join(kiokuDir.path, entry.mediaPath));
    if (!await mediaFile.exists()) {
      throw StateError('Media file not found at ${mediaFile.path}');
    }
    final bytes = await EncryptedEnvelopeV2.decryptToMemory(
      sourceFile: mediaFile,
      vaultKey: vaultKey,
    );
    _mediaCache.put(id, bytes);
    return bytes;
  }

  @override
  Future<File> decryptVideoToTemp(String id) async {
    final entry = await getEntry(id);
    if (entry == null) {
      throw StateError('Entry $id not found');
    }
    final kiokuDir = await _getKiokuDir();
    final vaultKey = await _keyStore.getVaultKey();
    final mediaFile = File(p.join(kiokuDir.path, entry.mediaPath));
    if (!await mediaFile.exists()) {
      throw StateError('Media file not found at ${mediaFile.path}');
    }
    final tempDir = _customVideoCacheDir ?? await defaultVideoCacheDir();
    if (!await tempDir.exists()) {
      await tempDir.create(recursive: true);
    }
    final ext = p.extension(entry.fileName).isEmpty ? '.mp4' : p.extension(entry.fileName);
    final tempFile = File(p.join(tempDir.path, 'dec_$id$ext'));
    return await EncryptedEnvelopeV2.decryptToTempFile(
      sourceFile: mediaFile,
      tempDestinationFile: tempFile,
      vaultKey: vaultKey,
    );
  }

  // ===== Flashbacks =====

  @override
  Future<List<DiaryEntry>> entriesOnThisDay(DateTime now) async {
    final vaultKey = await _keyStore.getVaultKey();
    final monthDayStr = '-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final thisYearPrefix = '${now.year}$monthDayStr';

    final query = _db.select(_db.entries)
      ..where((tbl) =>
          (tbl.diaryDate.like('%$monthDayStr') & tbl.diaryDate.like('$thisYearPrefix%').not()) |
          (tbl.diaryDate.isNull() & tbl.capturedAt.isNotNull()));
    final rows = await query.get();
    final entries = rows.map((r) => _mapEntryDataToDiaryEntry(r, vaultKey)).toList();

    final results = entries.where((e) {
      final d = e.datedDate;
      if (d == null) return false;
      return d.month == now.month && d.day == now.day && d.year < now.year;
    }).toList();

    results.sort((a, b) => b.effectiveDate.compareTo(a.effectiveDate));
    return results;
  }

  @override
  Future<List<DiaryEntry>> entriesInMonth(int year, int month) async {
    final vaultKey = await _keyStore.getVaultKey();
    final yearMonthStr = '$year-${month.toString().padLeft(2, '0')}';
    final startOfMonth = DateTime(year, month, 1);
    final endOfMonth = DateTime(year, month + 1, 1).subtract(const Duration(milliseconds: 1));

    final query = _db.select(_db.entries)
      ..where((tbl) =>
          tbl.diaryDate.like('$yearMonthStr%') |
          (tbl.diaryDate.isNull() &
              tbl.capturedAt.isBiggerOrEqualValue(startOfMonth) &
              tbl.capturedAt.isSmallerOrEqualValue(endOfMonth)));
    final rows = await query.get();
    final entries = rows.map((r) => _mapEntryDataToDiaryEntry(r, vaultKey)).toList();

    final results = entries.where((e) {
      final d = e.datedDate;
      if (d == null) return false;
      return d.year == year && d.month == month;
    }).toList();

    results.sort((a, b) => b.effectiveDate.compareTo(a.effectiveDate));
    return results;
  }

  @override
  Future<List<DiaryEntry>> entriesInLastDays(DateTime now, int days) async {
    final vaultKey = await _keyStore.getVaultKey();
    final start = now.subtract(Duration(days: days));
    final startDateStr =
        '${start.year}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}';
    final nowDateStr =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final query = _db.select(_db.entries)
      ..where((tbl) =>
          (tbl.diaryDate.isBiggerOrEqualValue(startDateStr) & tbl.diaryDate.isSmallerOrEqualValue(nowDateStr)) |
          (tbl.diaryDate.isNull() &
              tbl.capturedAt.isBiggerOrEqualValue(start) &
              tbl.capturedAt.isSmallerOrEqualValue(now)));
    final rows = await query.get();
    final entries = rows.map((r) => _mapEntryDataToDiaryEntry(r, vaultKey)).toList();

    final results = entries.where((e) {
      final d = e.datedDate;
      if (d == null) return false;
      return !d.isBefore(start) && !d.isAfter(now);
    }).toList();

    results.sort((a, b) => b.effectiveDate.compareTo(a.effectiveDate));
    return results;
  }

  // ===== Helper Mappers =====

  DiaryEntry _mapEntryDataToDiaryEntry(EntryRow row, Uint8List vaultKey) {
    String? caption;
    bool captionDecryptFailed = false;
    if (row.captionEnc != null) {
      try {
        caption = CryptoCore.instance.decryptText(row.captionEnc!, vaultKey);
      } catch (_) {
        captionDecryptFailed = true;
      }
    }

    String? story;
    bool storyDecryptFailed = false;
    if (row.storyEnc != null) {
      try {
        story = CryptoCore.instance.decryptText(row.storyEnc!, vaultKey);
      } catch (_) {
        storyDecryptFailed = true;
      }
    }

    return DiaryEntry(
      id: row.id,
      albumId: row.albumId,
      kind: row.kind,
      mime: row.mime,
      fileName: row.fileName,
      sizeBytes: row.sizeBytes,
      mediaPath: row.mediaPath,
      thumbPath: row.thumbPath,
      diaryDate: row.diaryDate,
      capturedAt: row.capturedAt,
      addedAt: row.addedAt,
      caption: caption,
      story: story,
      needsDetails: row.needsDetails == 1,
      captionDecryptFailed: captionDecryptFailed,
      storyDecryptFailed: storyDecryptFailed,
    );
  }

  DiaryEntry _mapCustomRowToDiaryEntry(QueryRow r, Uint8List vaultKey) {
    final captionEnc = r.readNullable<Uint8List>('caption_enc');
    String? caption;
    bool captionDecryptFailed = false;
    if (captionEnc != null) {
      try {
        caption = CryptoCore.instance.decryptText(captionEnc, vaultKey);
      } catch (_) {
        captionDecryptFailed = true;
      }
    }

    final storyEnc = r.readNullable<Uint8List>('story_enc');
    String? story;
    bool storyDecryptFailed = false;
    if (storyEnc != null) {
      try {
        story = CryptoCore.instance.decryptText(storyEnc, vaultKey);
      } catch (_) {
        storyDecryptFailed = true;
      }
    }

    return DiaryEntry(
      id: r.read<String>('id'),
      albumId: r.read<String>('album_id'),
      kind: r.read<String>('kind'),
      mime: r.read<String>('mime'),
      fileName: r.read<String>('file_name'),
      sizeBytes: r.read<int>('size_bytes'),
      mediaPath: r.read<String>('media_path'),
      thumbPath: r.readNullable<String>('thumb_path'),
      diaryDate: r.readNullable<String>('diary_date'),
      capturedAt: r.readNullable<DateTime>('captured_at'),
      addedAt: r.read<DateTime>('added_at'),
      caption: caption,
      story: story,
      needsDetails: (r.read<int>('needs_details')) == 1,
      captionDecryptFailed: captionDecryptFailed,
      storyDecryptFailed: storyDecryptFailed,
    );
  }

  Future<DateTime?> _readExifDate(File file) async {
    try {
      final tags = await readExifFromFile(file);
      final tag = tags['EXIF DateTimeOriginal'] ?? tags['Image DateTime'];
      final raw = tag?.printable;
      if (raw != null && raw.length >= 19) {
        final normalized = '${raw.substring(0, 4)}-${raw.substring(5, 7)}-'
            '${raw.substring(8, 10)}T${raw.substring(11, 19)}';
        return DateTime.tryParse(normalized);
      }
    } catch (_) {}
    return null;
  }
}
