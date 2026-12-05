import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

@DataClassName('AlbumRow')
class Albums extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BlobColumn get nameEnc => blob().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get coverPath => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EntryRow')
class Entries extends Table {
  TextColumn get id => text()();
  TextColumn get albumId => text().references(Albums, #id, onDelete: KeyAction.cascade)();
  TextColumn get kind => text()(); // 'image' | 'video'
  TextColumn get mime => text()();
  TextColumn get fileName => text()();
  BlobColumn get fileNameEnc => blob().nullable()();
  IntColumn get sizeBytes => integer()();
  TextColumn get mediaPath => text()();
  TextColumn get thumbPath => text().nullable()();
  TextColumn get diaryDate => text().nullable()(); // 'YYYY-MM-DD'
  BlobColumn get diaryDateEnc => blob().nullable()();
  DateTimeColumn get capturedAt => dateTime().nullable()();
  BlobColumn get capturedAtEnc => blob().nullable()();
  DateTimeColumn get addedAt => dateTime()();
  BlobColumn get captionEnc => blob().nullable()();
  BlobColumn get storyEnc => blob().nullable()();
  IntColumn get needsDetails => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AppSettingRow')
class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(tables: [Albums, Entries, AppSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? e]) : super(e ?? _openConnection());

  @override
  int get schemaVersion => 2;

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'diary',
      native: DriftNativeOptions(
        databasePath: () async {
          final docs = await getApplicationDocumentsDirectory();
          final dir = Directory(p.join(docs.path, 'Kioku'));
          if (!await dir.exists()) {
            await dir.create(recursive: true);
          }
          return p.join(dir.path, 'diary.db');
        },
      ),
    );
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_entries_album_date ON entries('
          'album_id, '
          'COALESCE(diary_date, strftime(\'%Y-%m-%d\', datetime(captured_at, \'unixepoch\')), strftime(\'%Y-%m-%d\', datetime(added_at, \'unixepoch\'))) DESC, '
          'added_at DESC, id DESC'
          ');',
        );
        await customStatement(
          'CREATE INDEX IF NOT EXISTS idx_entries_effective_date ON entries('
          'COALESCE(diary_date, strftime(\'%Y-%m-%d\', datetime(captured_at, \'unixepoch\')), strftime(\'%Y-%m-%d\', datetime(added_at, \'unixepoch\'))) DESC, '
          'added_at DESC, id DESC'
          ');',
        );
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(albums, albums.nameEnc);
          await m.addColumn(entries, entries.fileNameEnc);
          await m.addColumn(entries, entries.diaryDateEnc);
          await m.addColumn(entries, entries.capturedAtEnc);
          await m.createTable(appSettings);
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }
}
