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
  int get schemaVersion => 3;

  static const List<String> v3TableNames = [
    'encryption_key_references',
    'download_preferences',
    'transfer_jobs',
    'sync_operations',
    'replica_status',
    'local_media_files',
    'media_variants',
    'media',
    'library_members',
    'libraries',
    'friendships',
    'devices',
    'users',
  ];

  static Future<void> _createV3Schema(AppDatabase db) async {
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY NOT NULL,
        handle TEXT,
        display_name TEXT NOT NULL,
        friend_code TEXT,
        public_sign_key TEXT,
        public_box_key TEXT,
        updated_at INTEGER NOT NULL
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS devices (
        id TEXT PRIMARY KEY NOT NULL,
        user_id TEXT NOT NULL,
        device_name TEXT NOT NULL,
        platform TEXT NOT NULL,
        last_seen_at INTEGER,
        is_current INTEGER NOT NULL DEFAULT 0
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS friendships (
        peer_user_id TEXT PRIMARY KEY NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS libraries (
        id TEXT PRIMARY KEY NOT NULL,
        name_enc BLOB,
        name_plain TEXT,
        owner_user_id TEXT NOT NULL,
        is_personal INTEGER NOT NULL DEFAULT 0,
        key_epoch INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL,
        deleted_at INTEGER
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS library_members (
        library_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        role TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'ACTIVE',
        joined_at INTEGER NOT NULL,
        removed_at INTEGER,
        PRIMARY KEY (library_id, user_id),
        FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS media (
        id TEXT PRIMARY KEY NOT NULL,
        library_id TEXT NOT NULL,
        album_id TEXT,
        uploader_user_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        mime TEXT NOT NULL,
        file_name_enc BLOB,
        diary_date_enc BLOB,
        captured_at_enc BLOB,
        caption_enc BLOB,
        story_enc BLOB,
        added_at INTEGER NOT NULL,
        needs_details INTEGER NOT NULL DEFAULT 0,
        deleted_at INTEGER,
        FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS media_variants (
        id TEXT PRIMARY KEY NOT NULL,
        media_id TEXT NOT NULL,
        quality TEXT NOT NULL,
        content_hash TEXT NOT NULL,
        size_bytes INTEGER NOT NULL,
        mime TEXT NOT NULL,
        extension TEXT NOT NULL,
        width INTEGER,
        height INTEGER,
        generation_version INTEGER NOT NULL DEFAULT 1,
        encryption_meta_json TEXT,
        FOREIGN KEY (media_id) REFERENCES media(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS local_media_files (
        variant_id TEXT PRIMARY KEY NOT NULL,
        local_path TEXT NOT NULL,
        thumb_path TEXT,
        verified_hash TEXT NOT NULL,
        downloaded_at INTEGER NOT NULL,
        last_accessed_at INTEGER,
        FOREIGN KEY (variant_id) REFERENCES media_variants(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS replica_status (
        variant_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        state TEXT NOT NULL,
        verified_available INTEGER NOT NULL DEFAULT 0,
        last_verified_at INTEGER,
        last_transfer_at INTEGER,
        PRIMARY KEY (variant_id, user_id, device_id),
        FOREIGN KEY (variant_id) REFERENCES media_variants(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS sync_operations (
        op_id TEXT PRIMARY KEY NOT NULL,
        library_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        op_type TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        parent_op_id TEXT,
        synced_at INTEGER
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS transfer_jobs (
        job_id TEXT PRIMARY KEY NOT NULL,
        variant_id TEXT NOT NULL,
        direction TEXT NOT NULL,
        peer_user_id TEXT NOT NULL,
        peer_device_id TEXT NOT NULL,
        state TEXT NOT NULL,
        bytes_transferred INTEGER NOT NULL DEFAULT 0,
        total_bytes INTEGER NOT NULL DEFAULT 0,
        chunk_index INTEGER NOT NULL DEFAULT 0,
        error_message TEXT,
        updated_at INTEGER NOT NULL
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS download_preferences (
        scope TEXT PRIMARY KEY NOT NULL,
        default_quality TEXT NOT NULL DEFAULT 'ALWAYS_ASK',
        auto_download_low INTEGER NOT NULL DEFAULT 0,
        wifi_only INTEGER NOT NULL DEFAULT 1
      );
    ''');
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS encryption_key_references (
        library_id TEXT NOT NULL,
        epoch INTEGER NOT NULL,
        wrapped_key_ref TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        PRIMARY KEY (library_id, epoch),
        FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE
      );
    ''');
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_media_library_added ON media(library_id, added_at DESC);',
    );
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_variants_media ON media_variants(media_id);',
    );
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_variants_hash ON media_variants(content_hash);',
    );
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_sync_ops_library ON sync_operations(library_id, created_at ASC);',
    );
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS idx_transfer_jobs_state ON transfer_jobs(state, updated_at DESC);',
    );
    await db.customStatement('''
      INSERT OR IGNORE INTO download_preferences (scope, default_quality, auto_download_low, wifi_only)
      VALUES ('global', 'ALWAYS_ASK', 0, 1);
    ''');
  }

  /// Clears all v3 tables in FK-safe order (used by WipeService).
  Future<void> clearV3Tables() async {
    for (final table in v3TableNames) {
      await customStatement('DELETE FROM $table;');
    }
    await customStatement('''
      INSERT OR IGNORE INTO download_preferences (scope, default_quality, auto_download_low, wifi_only)
      VALUES ('global', 'ALWAYS_ASK', 0, 1);
    ''');
  }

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
        await _createV3Schema(this);
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(albums, albums.nameEnc);
          await m.addColumn(entries, entries.fileNameEnc);
          await m.addColumn(entries, entries.diaryDateEnc);
          await m.addColumn(entries, entries.capturedAtEnc);
          await m.createTable(appSettings);
        }
        if (from < 3) {
          await _createV3Schema(this);
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
      },
    );
  }
}
