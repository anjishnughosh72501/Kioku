import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_mobile/core/models/album.dart';
import 'package:flutter_mobile/core/models/diary_entry.dart';
import 'package:flutter_mobile/core/models/entry_cursor.dart';
import 'package:flutter_mobile/core/models/entry_details.dart';
import 'package:flutter_mobile/core/models/import_progress.dart';
import 'package:flutter_mobile/core/repositories/entry_repository.dart';

class FakeEntryRepository implements EntryRepository {
  final List<Album> albums;
  final List<DiaryEntry> entries;
  final bool failCreation;

  final StreamController<List<Album>> _albumsController = StreamController<List<Album>>.broadcast();
  final StreamController<List<DiaryEntry>> _entriesController = StreamController<List<DiaryEntry>>.broadcast();

  FakeEntryRepository({
    List<Album>? albums,
    List<DiaryEntry>? entries,
    this.failCreation = false,
  })  : albums = albums ?? [],
        entries = entries ?? [];

  void _emit() {
    _albumsController.add(List.unmodifiable(albums));
    _entriesController.add(List.unmodifiable(entries));
  }

  @override
  Stream<List<Album>> watchAlbums() async* {
    yield List.unmodifiable(albums);
    yield* _albumsController.stream;
  }

  @override
  Future<Album> createAlbum(String name) async {
    if (failCreation) throw Exception('Storage write error');
    final album = Album(
      id: 'album_${albums.length + 1}',
      name: name,
      createdAt: DateTime.now(),
    );
    albums.add(album);
    _emit();
    return album;
  }

  @override
  Future<void> renameAlbum(String id, String name) async {
    final idx = albums.indexWhere((a) => a.id == id);
    if (idx != -1) {
      albums[idx] = albums[idx].copyWith(name: name);
      _emit();
    }
  }

  @override
  Future<void> deleteAlbum(String id) async {
    albums.removeWhere((a) => a.id == id);
    entries.removeWhere((e) => e.albumId == id);
    _emit();
  }

  @override
  Future<void> setCover(String albumId, File? image) async {
    final idx = albums.indexWhere((a) => a.id == albumId);
    if (idx != -1) {
      albums[idx] = albums[idx].copyWith(coverPath: image?.path);
      _emit();
    }
  }

  @override
  Future<Uint8List?> albumCoverBytes(String albumId) async {
    return null;
  }

  @override
  Stream<List<DiaryEntry>> watchEntries({String? albumId, int limit = 40, EntryCursor? after}) async* {
    List<DiaryEntry> getFiltered(List<DiaryEntry> all) {
      var f = albumId == null ? all.toList() : all.where((e) => e.albumId == albumId).toList();
      f.sort((a, b) {
        final da = EntryCursor.fromEntry(a).effectiveDateString;
        final db = EntryCursor.fromEntry(b).effectiveDateString;
        final cmpDate = db.compareTo(da);
        if (cmpDate != 0) return cmpDate;
        final cmpAdded = b.addedAt.compareTo(a.addedAt);
        if (cmpAdded != 0) return cmpAdded;
        return b.id.compareTo(a.id);
      });
      if (after != null) {
        f = f.where((e) {
          final c = EntryCursor.fromEntry(e);
          final cmpDate = c.effectiveDateString.compareTo(after.effectiveDateString);
          if (cmpDate < 0) return true;
          if (cmpDate > 0) return false;
          final cmpAdded = c.addedAt.compareTo(after.addedAt);
          if (cmpAdded < 0) return true;
          if (cmpAdded > 0) return false;
          return c.id.compareTo(after.id) < 0;
        }).toList();
      }
      return f.take(limit).toList();
    }
    yield getFiltered(entries);
    await for (final all in _entriesController.stream) {
      yield getFiltered(all);
    }
  }

  @override
  Future<DiaryEntry?> getEntry(String id) async {
    return entries.where((e) => e.id == id).firstOrNull;
  }

  @override
  Future<DiaryEntry> addEntry({
    required String albumId,
    required File file,
    EntryDetails details = const EntryDetails(),
    bool needsDetails = false,
  }) async {
    final entry = DiaryEntry(
      id: 'entry_${entries.length + 1}',
      albumId: albumId,
      kind: 'image',
      mime: 'image/jpeg',
      fileName: 'test.jpg',
      sizeBytes: 100,
      mediaPath: 'vault/media/test.enc',
      diaryDate: details.diaryDateString,
      caption: details.caption,
      story: details.story,
      addedAt: DateTime.now(),
      needsDetails: needsDetails,
    );
    entries.add(entry);
    _emit();
    return entry;
  }

  @override
  Stream<ImportProgress> importMany({required String albumId, required List<File> files}) async* {
    int total = files.length;
    for (int i = 0; i < total; i++) {
      await addEntry(albumId: albumId, file: files[i], needsDetails: true);
      yield ImportProgress(completed: i + 1, total: total, failed: 0);
    }
  }

  @override
  Future<void> updateDetails(String id, EntryDetails details) async {
    final idx = entries.indexWhere((e) => e.id == id);
    if (idx != -1) {
      entries[idx] = entries[idx].copyWith(
        diaryDate: details.diaryDateString,
        caption: details.caption,
        story: details.story,
        needsDetails: false,
      );
      _emit();
    }
  }

  @override
  Future<void> markDetailsDone(String id) async {
    final idx = entries.indexWhere((e) => e.id == id);
    if (idx != -1) {
      entries[idx] = entries[idx].copyWith(needsDetails: false);
      _emit();
    }
  }

  @override
  Stream<int> watchNeedsDetailsCount({String? albumId}) async* {
    int getCount(List<DiaryEntry> all) =>
        (albumId == null ? all : all.where((e) => e.albumId == albumId))
            .where((e) => e.needsDetails)
            .length;
    yield getCount(entries);
    await for (final all in _entriesController.stream) {
      yield getCount(all);
    }
  }

  @override
  Stream<List<DiaryEntry>> watchNeedsDetailsEntries({String? albumId}) async* {
    List<DiaryEntry> getItems(List<DiaryEntry> all) =>
        (albumId == null ? all : all.where((e) => e.albumId == albumId))
            .where((e) => e.needsDetails)
            .toList();
    yield getItems(entries);
    await for (final all in _entriesController.stream) {
      yield getItems(all);
    }
  }

  @override
  Future<void> deleteEntry(String id) async {
    entries.removeWhere((e) => e.id == id);
    _emit();
  }

  @override
  Future<Uint8List?> thumbnailBytes(String id) async => null;

  @override
  Future<Uint8List> mediaBytes(String id) async => Uint8List(0);

  @override
  Future<File> decryptVideoToTemp(String id) async => File('dummy.mp4');

  @override
  Future<List<DiaryEntry>> entriesOnThisDay(DateTime now) async => [];

  @override
  Future<List<DiaryEntry>> entriesInMonth(int year, int month) async => [];

  @override
  Future<List<DiaryEntry>> entriesInLastDays(DateTime now, int days) async => [];
}
