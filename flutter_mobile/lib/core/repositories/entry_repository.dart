import 'dart:io';
import 'dart:typed_data';
import '../models/album.dart';
import '../models/diary_entry.dart';
import '../models/entry_cursor.dart';
import '../models/entry_details.dart';
import '../models/import_progress.dart';

abstract interface class EntryRepository {
  Stream<List<Album>> watchAlbums();
  Future<Album> createAlbum(String name);
  Future<void> renameAlbum(String id, String name);
  Future<void> deleteAlbum(String id);
  Future<void> setCover(String albumId, File? image);
  Future<Uint8List?> albumCoverBytes(String albumId);

  Stream<List<DiaryEntry>> watchEntries({String? albumId, int limit = 40, EntryCursor? after});
  Future<DiaryEntry?> getEntry(String id);
  Future<DiaryEntry> addEntry({
    required String albumId,
    required File file,
    EntryDetails details = const EntryDetails(),
    bool needsDetails = false,
  });
  Stream<ImportProgress> importMany({required String albumId, required List<File> files});
  Future<void> updateDetails(String id, EntryDetails details); // also clears needs_details
  Future<void> markDetailsDone(String id);
  Stream<int> watchNeedsDetailsCount({String? albumId});
  Stream<List<DiaryEntry>> watchNeedsDetailsEntries({String? albumId});
  Future<void> deleteEntry(String id);

  Future<Uint8List?> thumbnailBytes(String id);
  Future<Uint8List> mediaBytes(String id); // images
  Future<File> decryptVideoToTemp(String id); // videos
  Future<List<DiaryEntry>> entriesOnThisDay(DateTime now);
  Future<List<DiaryEntry>> entriesInMonth(int year, int month);
  Future<List<DiaryEntry>> entriesInLastDays(DateTime now, int days);
}
