// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $AlbumsTable extends Albums with TableInfo<$AlbumsTable, AlbumRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AlbumsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameEncMeta = const VerificationMeta(
    'nameEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> nameEnc = GeneratedColumn<Uint8List>(
    'name_enc',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverPathMeta = const VerificationMeta(
    'coverPath',
  );
  @override
  late final GeneratedColumn<String> coverPath = GeneratedColumn<String>(
    'cover_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    nameEnc,
    createdAt,
    coverPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'albums';
  @override
  VerificationContext validateIntegrity(
    Insertable<AlbumRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('name_enc')) {
      context.handle(
        _nameEncMeta,
        nameEnc.isAcceptableOrUnknown(data['name_enc']!, _nameEncMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('cover_path')) {
      context.handle(
        _coverPathMeta,
        coverPath.isAcceptableOrUnknown(data['cover_path']!, _coverPathMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AlbumRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AlbumRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      nameEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}name_enc'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      coverPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_path'],
      ),
    );
  }

  @override
  $AlbumsTable createAlias(String alias) {
    return $AlbumsTable(attachedDatabase, alias);
  }
}

class AlbumRow extends DataClass implements Insertable<AlbumRow> {
  final String id;
  final String name;
  final Uint8List? nameEnc;
  final DateTime createdAt;
  final String? coverPath;
  const AlbumRow({
    required this.id,
    required this.name,
    this.nameEnc,
    required this.createdAt,
    this.coverPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || nameEnc != null) {
      map['name_enc'] = Variable<Uint8List>(nameEnc);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    if (!nullToAbsent || coverPath != null) {
      map['cover_path'] = Variable<String>(coverPath);
    }
    return map;
  }

  AlbumsCompanion toCompanion(bool nullToAbsent) {
    return AlbumsCompanion(
      id: Value(id),
      name: Value(name),
      nameEnc: nameEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(nameEnc),
      createdAt: Value(createdAt),
      coverPath: coverPath == null && nullToAbsent
          ? const Value.absent()
          : Value(coverPath),
    );
  }

  factory AlbumRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AlbumRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      nameEnc: serializer.fromJson<Uint8List?>(json['nameEnc']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      coverPath: serializer.fromJson<String?>(json['coverPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'nameEnc': serializer.toJson<Uint8List?>(nameEnc),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'coverPath': serializer.toJson<String?>(coverPath),
    };
  }

  AlbumRow copyWith({
    String? id,
    String? name,
    Value<Uint8List?> nameEnc = const Value.absent(),
    DateTime? createdAt,
    Value<String?> coverPath = const Value.absent(),
  }) => AlbumRow(
    id: id ?? this.id,
    name: name ?? this.name,
    nameEnc: nameEnc.present ? nameEnc.value : this.nameEnc,
    createdAt: createdAt ?? this.createdAt,
    coverPath: coverPath.present ? coverPath.value : this.coverPath,
  );
  AlbumRow copyWithCompanion(AlbumsCompanion data) {
    return AlbumRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      nameEnc: data.nameEnc.present ? data.nameEnc.value : this.nameEnc,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      coverPath: data.coverPath.present ? data.coverPath.value : this.coverPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AlbumRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameEnc: $nameEnc, ')
          ..write('createdAt: $createdAt, ')
          ..write('coverPath: $coverPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    $driftBlobEquality.hash(nameEnc),
    createdAt,
    coverPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AlbumRow &&
          other.id == this.id &&
          other.name == this.name &&
          $driftBlobEquality.equals(other.nameEnc, this.nameEnc) &&
          other.createdAt == this.createdAt &&
          other.coverPath == this.coverPath);
}

class AlbumsCompanion extends UpdateCompanion<AlbumRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<Uint8List?> nameEnc;
  final Value<DateTime> createdAt;
  final Value<String?> coverPath;
  final Value<int> rowid;
  const AlbumsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.nameEnc = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.coverPath = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AlbumsCompanion.insert({
    required String id,
    required String name,
    this.nameEnc = const Value.absent(),
    required DateTime createdAt,
    this.coverPath = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<AlbumRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<Uint8List>? nameEnc,
    Expression<DateTime>? createdAt,
    Expression<String>? coverPath,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (nameEnc != null) 'name_enc': nameEnc,
      if (createdAt != null) 'created_at': createdAt,
      if (coverPath != null) 'cover_path': coverPath,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AlbumsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<Uint8List?>? nameEnc,
    Value<DateTime>? createdAt,
    Value<String?>? coverPath,
    Value<int>? rowid,
  }) {
    return AlbumsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      nameEnc: nameEnc ?? this.nameEnc,
      createdAt: createdAt ?? this.createdAt,
      coverPath: coverPath ?? this.coverPath,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (nameEnc.present) {
      map['name_enc'] = Variable<Uint8List>(nameEnc.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (coverPath.present) {
      map['cover_path'] = Variable<String>(coverPath.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AlbumsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('nameEnc: $nameEnc, ')
          ..write('createdAt: $createdAt, ')
          ..write('coverPath: $coverPath, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EntriesTable extends Entries with TableInfo<$EntriesTable, EntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _albumIdMeta = const VerificationMeta(
    'albumId',
  );
  @override
  late final GeneratedColumn<String> albumId = GeneratedColumn<String>(
    'album_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES albums (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeMeta = const VerificationMeta('mime');
  @override
  late final GeneratedColumn<String> mime = GeneratedColumn<String>(
    'mime',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameMeta = const VerificationMeta(
    'fileName',
  );
  @override
  late final GeneratedColumn<String> fileName = GeneratedColumn<String>(
    'file_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileNameEncMeta = const VerificationMeta(
    'fileNameEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> fileNameEnc =
      GeneratedColumn<Uint8List>(
        'file_name_enc',
        aliasedName,
        true,
        type: DriftSqlType.blob,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mediaPathMeta = const VerificationMeta(
    'mediaPath',
  );
  @override
  late final GeneratedColumn<String> mediaPath = GeneratedColumn<String>(
    'media_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _thumbPathMeta = const VerificationMeta(
    'thumbPath',
  );
  @override
  late final GeneratedColumn<String> thumbPath = GeneratedColumn<String>(
    'thumb_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _diaryDateMeta = const VerificationMeta(
    'diaryDate',
  );
  @override
  late final GeneratedColumn<String> diaryDate = GeneratedColumn<String>(
    'diary_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _diaryDateEncMeta = const VerificationMeta(
    'diaryDateEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> diaryDateEnc =
      GeneratedColumn<Uint8List>(
        'diary_date_enc',
        aliasedName,
        true,
        type: DriftSqlType.blob,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _capturedAtMeta = const VerificationMeta(
    'capturedAt',
  );
  @override
  late final GeneratedColumn<DateTime> capturedAt = GeneratedColumn<DateTime>(
    'captured_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _capturedAtEncMeta = const VerificationMeta(
    'capturedAtEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> capturedAtEnc =
      GeneratedColumn<Uint8List>(
        'captured_at_enc',
        aliasedName,
        true,
        type: DriftSqlType.blob,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _captionEncMeta = const VerificationMeta(
    'captionEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> captionEnc = GeneratedColumn<Uint8List>(
    'caption_enc',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _storyEncMeta = const VerificationMeta(
    'storyEnc',
  );
  @override
  late final GeneratedColumn<Uint8List> storyEnc = GeneratedColumn<Uint8List>(
    'story_enc',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _needsDetailsMeta = const VerificationMeta(
    'needsDetails',
  );
  @override
  late final GeneratedColumn<int> needsDetails = GeneratedColumn<int>(
    'needs_details',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    albumId,
    kind,
    mime,
    fileName,
    fileNameEnc,
    sizeBytes,
    mediaPath,
    thumbPath,
    diaryDate,
    diaryDateEnc,
    capturedAt,
    capturedAtEnc,
    addedAt,
    captionEnc,
    storyEnc,
    needsDetails,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<EntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('album_id')) {
      context.handle(
        _albumIdMeta,
        albumId.isAcceptableOrUnknown(data['album_id']!, _albumIdMeta),
      );
    } else if (isInserting) {
      context.missing(_albumIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('mime')) {
      context.handle(
        _mimeMeta,
        mime.isAcceptableOrUnknown(data['mime']!, _mimeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeMeta);
    }
    if (data.containsKey('file_name')) {
      context.handle(
        _fileNameMeta,
        fileName.isAcceptableOrUnknown(data['file_name']!, _fileNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fileNameMeta);
    }
    if (data.containsKey('file_name_enc')) {
      context.handle(
        _fileNameEncMeta,
        fileNameEnc.isAcceptableOrUnknown(
          data['file_name_enc']!,
          _fileNameEncMeta,
        ),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeBytesMeta);
    }
    if (data.containsKey('media_path')) {
      context.handle(
        _mediaPathMeta,
        mediaPath.isAcceptableOrUnknown(data['media_path']!, _mediaPathMeta),
      );
    } else if (isInserting) {
      context.missing(_mediaPathMeta);
    }
    if (data.containsKey('thumb_path')) {
      context.handle(
        _thumbPathMeta,
        thumbPath.isAcceptableOrUnknown(data['thumb_path']!, _thumbPathMeta),
      );
    }
    if (data.containsKey('diary_date')) {
      context.handle(
        _diaryDateMeta,
        diaryDate.isAcceptableOrUnknown(data['diary_date']!, _diaryDateMeta),
      );
    }
    if (data.containsKey('diary_date_enc')) {
      context.handle(
        _diaryDateEncMeta,
        diaryDateEnc.isAcceptableOrUnknown(
          data['diary_date_enc']!,
          _diaryDateEncMeta,
        ),
      );
    }
    if (data.containsKey('captured_at')) {
      context.handle(
        _capturedAtMeta,
        capturedAt.isAcceptableOrUnknown(data['captured_at']!, _capturedAtMeta),
      );
    }
    if (data.containsKey('captured_at_enc')) {
      context.handle(
        _capturedAtEncMeta,
        capturedAtEnc.isAcceptableOrUnknown(
          data['captured_at_enc']!,
          _capturedAtEncMeta,
        ),
      );
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('caption_enc')) {
      context.handle(
        _captionEncMeta,
        captionEnc.isAcceptableOrUnknown(data['caption_enc']!, _captionEncMeta),
      );
    }
    if (data.containsKey('story_enc')) {
      context.handle(
        _storyEncMeta,
        storyEnc.isAcceptableOrUnknown(data['story_enc']!, _storyEncMeta),
      );
    }
    if (data.containsKey('needs_details')) {
      context.handle(
        _needsDetailsMeta,
        needsDetails.isAcceptableOrUnknown(
          data['needs_details']!,
          _needsDetailsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  EntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EntryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      albumId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}album_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      mime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime'],
      )!,
      fileName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_name'],
      )!,
      fileNameEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}file_name_enc'],
      ),
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      )!,
      mediaPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}media_path'],
      )!,
      thumbPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}thumb_path'],
      ),
      diaryDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}diary_date'],
      ),
      diaryDateEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}diary_date_enc'],
      ),
      capturedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}captured_at'],
      ),
      capturedAtEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}captured_at_enc'],
      ),
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
      captionEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}caption_enc'],
      ),
      storyEnc: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}story_enc'],
      ),
      needsDetails: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}needs_details'],
      )!,
    );
  }

  @override
  $EntriesTable createAlias(String alias) {
    return $EntriesTable(attachedDatabase, alias);
  }
}

class EntryRow extends DataClass implements Insertable<EntryRow> {
  final String id;
  final String albumId;
  final String kind;
  final String mime;
  final String fileName;
  final Uint8List? fileNameEnc;
  final int sizeBytes;
  final String mediaPath;
  final String? thumbPath;
  final String? diaryDate;
  final Uint8List? diaryDateEnc;
  final DateTime? capturedAt;
  final Uint8List? capturedAtEnc;
  final DateTime addedAt;
  final Uint8List? captionEnc;
  final Uint8List? storyEnc;
  final int needsDetails;
  const EntryRow({
    required this.id,
    required this.albumId,
    required this.kind,
    required this.mime,
    required this.fileName,
    this.fileNameEnc,
    required this.sizeBytes,
    required this.mediaPath,
    this.thumbPath,
    this.diaryDate,
    this.diaryDateEnc,
    this.capturedAt,
    this.capturedAtEnc,
    required this.addedAt,
    this.captionEnc,
    this.storyEnc,
    required this.needsDetails,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['album_id'] = Variable<String>(albumId);
    map['kind'] = Variable<String>(kind);
    map['mime'] = Variable<String>(mime);
    map['file_name'] = Variable<String>(fileName);
    if (!nullToAbsent || fileNameEnc != null) {
      map['file_name_enc'] = Variable<Uint8List>(fileNameEnc);
    }
    map['size_bytes'] = Variable<int>(sizeBytes);
    map['media_path'] = Variable<String>(mediaPath);
    if (!nullToAbsent || thumbPath != null) {
      map['thumb_path'] = Variable<String>(thumbPath);
    }
    if (!nullToAbsent || diaryDate != null) {
      map['diary_date'] = Variable<String>(diaryDate);
    }
    if (!nullToAbsent || diaryDateEnc != null) {
      map['diary_date_enc'] = Variable<Uint8List>(diaryDateEnc);
    }
    if (!nullToAbsent || capturedAt != null) {
      map['captured_at'] = Variable<DateTime>(capturedAt);
    }
    if (!nullToAbsent || capturedAtEnc != null) {
      map['captured_at_enc'] = Variable<Uint8List>(capturedAtEnc);
    }
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || captionEnc != null) {
      map['caption_enc'] = Variable<Uint8List>(captionEnc);
    }
    if (!nullToAbsent || storyEnc != null) {
      map['story_enc'] = Variable<Uint8List>(storyEnc);
    }
    map['needs_details'] = Variable<int>(needsDetails);
    return map;
  }

  EntriesCompanion toCompanion(bool nullToAbsent) {
    return EntriesCompanion(
      id: Value(id),
      albumId: Value(albumId),
      kind: Value(kind),
      mime: Value(mime),
      fileName: Value(fileName),
      fileNameEnc: fileNameEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(fileNameEnc),
      sizeBytes: Value(sizeBytes),
      mediaPath: Value(mediaPath),
      thumbPath: thumbPath == null && nullToAbsent
          ? const Value.absent()
          : Value(thumbPath),
      diaryDate: diaryDate == null && nullToAbsent
          ? const Value.absent()
          : Value(diaryDate),
      diaryDateEnc: diaryDateEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(diaryDateEnc),
      capturedAt: capturedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(capturedAt),
      capturedAtEnc: capturedAtEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(capturedAtEnc),
      addedAt: Value(addedAt),
      captionEnc: captionEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(captionEnc),
      storyEnc: storyEnc == null && nullToAbsent
          ? const Value.absent()
          : Value(storyEnc),
      needsDetails: Value(needsDetails),
    );
  }

  factory EntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EntryRow(
      id: serializer.fromJson<String>(json['id']),
      albumId: serializer.fromJson<String>(json['albumId']),
      kind: serializer.fromJson<String>(json['kind']),
      mime: serializer.fromJson<String>(json['mime']),
      fileName: serializer.fromJson<String>(json['fileName']),
      fileNameEnc: serializer.fromJson<Uint8List?>(json['fileNameEnc']),
      sizeBytes: serializer.fromJson<int>(json['sizeBytes']),
      mediaPath: serializer.fromJson<String>(json['mediaPath']),
      thumbPath: serializer.fromJson<String?>(json['thumbPath']),
      diaryDate: serializer.fromJson<String?>(json['diaryDate']),
      diaryDateEnc: serializer.fromJson<Uint8List?>(json['diaryDateEnc']),
      capturedAt: serializer.fromJson<DateTime?>(json['capturedAt']),
      capturedAtEnc: serializer.fromJson<Uint8List?>(json['capturedAtEnc']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      captionEnc: serializer.fromJson<Uint8List?>(json['captionEnc']),
      storyEnc: serializer.fromJson<Uint8List?>(json['storyEnc']),
      needsDetails: serializer.fromJson<int>(json['needsDetails']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'albumId': serializer.toJson<String>(albumId),
      'kind': serializer.toJson<String>(kind),
      'mime': serializer.toJson<String>(mime),
      'fileName': serializer.toJson<String>(fileName),
      'fileNameEnc': serializer.toJson<Uint8List?>(fileNameEnc),
      'sizeBytes': serializer.toJson<int>(sizeBytes),
      'mediaPath': serializer.toJson<String>(mediaPath),
      'thumbPath': serializer.toJson<String?>(thumbPath),
      'diaryDate': serializer.toJson<String?>(diaryDate),
      'diaryDateEnc': serializer.toJson<Uint8List?>(diaryDateEnc),
      'capturedAt': serializer.toJson<DateTime?>(capturedAt),
      'capturedAtEnc': serializer.toJson<Uint8List?>(capturedAtEnc),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'captionEnc': serializer.toJson<Uint8List?>(captionEnc),
      'storyEnc': serializer.toJson<Uint8List?>(storyEnc),
      'needsDetails': serializer.toJson<int>(needsDetails),
    };
  }

  EntryRow copyWith({
    String? id,
    String? albumId,
    String? kind,
    String? mime,
    String? fileName,
    Value<Uint8List?> fileNameEnc = const Value.absent(),
    int? sizeBytes,
    String? mediaPath,
    Value<String?> thumbPath = const Value.absent(),
    Value<String?> diaryDate = const Value.absent(),
    Value<Uint8List?> diaryDateEnc = const Value.absent(),
    Value<DateTime?> capturedAt = const Value.absent(),
    Value<Uint8List?> capturedAtEnc = const Value.absent(),
    DateTime? addedAt,
    Value<Uint8List?> captionEnc = const Value.absent(),
    Value<Uint8List?> storyEnc = const Value.absent(),
    int? needsDetails,
  }) => EntryRow(
    id: id ?? this.id,
    albumId: albumId ?? this.albumId,
    kind: kind ?? this.kind,
    mime: mime ?? this.mime,
    fileName: fileName ?? this.fileName,
    fileNameEnc: fileNameEnc.present ? fileNameEnc.value : this.fileNameEnc,
    sizeBytes: sizeBytes ?? this.sizeBytes,
    mediaPath: mediaPath ?? this.mediaPath,
    thumbPath: thumbPath.present ? thumbPath.value : this.thumbPath,
    diaryDate: diaryDate.present ? diaryDate.value : this.diaryDate,
    diaryDateEnc: diaryDateEnc.present ? diaryDateEnc.value : this.diaryDateEnc,
    capturedAt: capturedAt.present ? capturedAt.value : this.capturedAt,
    capturedAtEnc: capturedAtEnc.present
        ? capturedAtEnc.value
        : this.capturedAtEnc,
    addedAt: addedAt ?? this.addedAt,
    captionEnc: captionEnc.present ? captionEnc.value : this.captionEnc,
    storyEnc: storyEnc.present ? storyEnc.value : this.storyEnc,
    needsDetails: needsDetails ?? this.needsDetails,
  );
  EntryRow copyWithCompanion(EntriesCompanion data) {
    return EntryRow(
      id: data.id.present ? data.id.value : this.id,
      albumId: data.albumId.present ? data.albumId.value : this.albumId,
      kind: data.kind.present ? data.kind.value : this.kind,
      mime: data.mime.present ? data.mime.value : this.mime,
      fileName: data.fileName.present ? data.fileName.value : this.fileName,
      fileNameEnc: data.fileNameEnc.present
          ? data.fileNameEnc.value
          : this.fileNameEnc,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      mediaPath: data.mediaPath.present ? data.mediaPath.value : this.mediaPath,
      thumbPath: data.thumbPath.present ? data.thumbPath.value : this.thumbPath,
      diaryDate: data.diaryDate.present ? data.diaryDate.value : this.diaryDate,
      diaryDateEnc: data.diaryDateEnc.present
          ? data.diaryDateEnc.value
          : this.diaryDateEnc,
      capturedAt: data.capturedAt.present
          ? data.capturedAt.value
          : this.capturedAt,
      capturedAtEnc: data.capturedAtEnc.present
          ? data.capturedAtEnc.value
          : this.capturedAtEnc,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      captionEnc: data.captionEnc.present
          ? data.captionEnc.value
          : this.captionEnc,
      storyEnc: data.storyEnc.present ? data.storyEnc.value : this.storyEnc,
      needsDetails: data.needsDetails.present
          ? data.needsDetails.value
          : this.needsDetails,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EntryRow(')
          ..write('id: $id, ')
          ..write('albumId: $albumId, ')
          ..write('kind: $kind, ')
          ..write('mime: $mime, ')
          ..write('fileName: $fileName, ')
          ..write('fileNameEnc: $fileNameEnc, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mediaPath: $mediaPath, ')
          ..write('thumbPath: $thumbPath, ')
          ..write('diaryDate: $diaryDate, ')
          ..write('diaryDateEnc: $diaryDateEnc, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('capturedAtEnc: $capturedAtEnc, ')
          ..write('addedAt: $addedAt, ')
          ..write('captionEnc: $captionEnc, ')
          ..write('storyEnc: $storyEnc, ')
          ..write('needsDetails: $needsDetails')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    albumId,
    kind,
    mime,
    fileName,
    $driftBlobEquality.hash(fileNameEnc),
    sizeBytes,
    mediaPath,
    thumbPath,
    diaryDate,
    $driftBlobEquality.hash(diaryDateEnc),
    capturedAt,
    $driftBlobEquality.hash(capturedAtEnc),
    addedAt,
    $driftBlobEquality.hash(captionEnc),
    $driftBlobEquality.hash(storyEnc),
    needsDetails,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EntryRow &&
          other.id == this.id &&
          other.albumId == this.albumId &&
          other.kind == this.kind &&
          other.mime == this.mime &&
          other.fileName == this.fileName &&
          $driftBlobEquality.equals(other.fileNameEnc, this.fileNameEnc) &&
          other.sizeBytes == this.sizeBytes &&
          other.mediaPath == this.mediaPath &&
          other.thumbPath == this.thumbPath &&
          other.diaryDate == this.diaryDate &&
          $driftBlobEquality.equals(other.diaryDateEnc, this.diaryDateEnc) &&
          other.capturedAt == this.capturedAt &&
          $driftBlobEquality.equals(other.capturedAtEnc, this.capturedAtEnc) &&
          other.addedAt == this.addedAt &&
          $driftBlobEquality.equals(other.captionEnc, this.captionEnc) &&
          $driftBlobEquality.equals(other.storyEnc, this.storyEnc) &&
          other.needsDetails == this.needsDetails);
}

class EntriesCompanion extends UpdateCompanion<EntryRow> {
  final Value<String> id;
  final Value<String> albumId;
  final Value<String> kind;
  final Value<String> mime;
  final Value<String> fileName;
  final Value<Uint8List?> fileNameEnc;
  final Value<int> sizeBytes;
  final Value<String> mediaPath;
  final Value<String?> thumbPath;
  final Value<String?> diaryDate;
  final Value<Uint8List?> diaryDateEnc;
  final Value<DateTime?> capturedAt;
  final Value<Uint8List?> capturedAtEnc;
  final Value<DateTime> addedAt;
  final Value<Uint8List?> captionEnc;
  final Value<Uint8List?> storyEnc;
  final Value<int> needsDetails;
  final Value<int> rowid;
  const EntriesCompanion({
    this.id = const Value.absent(),
    this.albumId = const Value.absent(),
    this.kind = const Value.absent(),
    this.mime = const Value.absent(),
    this.fileName = const Value.absent(),
    this.fileNameEnc = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.mediaPath = const Value.absent(),
    this.thumbPath = const Value.absent(),
    this.diaryDate = const Value.absent(),
    this.diaryDateEnc = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.capturedAtEnc = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.captionEnc = const Value.absent(),
    this.storyEnc = const Value.absent(),
    this.needsDetails = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EntriesCompanion.insert({
    required String id,
    required String albumId,
    required String kind,
    required String mime,
    required String fileName,
    this.fileNameEnc = const Value.absent(),
    required int sizeBytes,
    required String mediaPath,
    this.thumbPath = const Value.absent(),
    this.diaryDate = const Value.absent(),
    this.diaryDateEnc = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.capturedAtEnc = const Value.absent(),
    required DateTime addedAt,
    this.captionEnc = const Value.absent(),
    this.storyEnc = const Value.absent(),
    this.needsDetails = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       albumId = Value(albumId),
       kind = Value(kind),
       mime = Value(mime),
       fileName = Value(fileName),
       sizeBytes = Value(sizeBytes),
       mediaPath = Value(mediaPath),
       addedAt = Value(addedAt);
  static Insertable<EntryRow> custom({
    Expression<String>? id,
    Expression<String>? albumId,
    Expression<String>? kind,
    Expression<String>? mime,
    Expression<String>? fileName,
    Expression<Uint8List>? fileNameEnc,
    Expression<int>? sizeBytes,
    Expression<String>? mediaPath,
    Expression<String>? thumbPath,
    Expression<String>? diaryDate,
    Expression<Uint8List>? diaryDateEnc,
    Expression<DateTime>? capturedAt,
    Expression<Uint8List>? capturedAtEnc,
    Expression<DateTime>? addedAt,
    Expression<Uint8List>? captionEnc,
    Expression<Uint8List>? storyEnc,
    Expression<int>? needsDetails,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (albumId != null) 'album_id': albumId,
      if (kind != null) 'kind': kind,
      if (mime != null) 'mime': mime,
      if (fileName != null) 'file_name': fileName,
      if (fileNameEnc != null) 'file_name_enc': fileNameEnc,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (mediaPath != null) 'media_path': mediaPath,
      if (thumbPath != null) 'thumb_path': thumbPath,
      if (diaryDate != null) 'diary_date': diaryDate,
      if (diaryDateEnc != null) 'diary_date_enc': diaryDateEnc,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (capturedAtEnc != null) 'captured_at_enc': capturedAtEnc,
      if (addedAt != null) 'added_at': addedAt,
      if (captionEnc != null) 'caption_enc': captionEnc,
      if (storyEnc != null) 'story_enc': storyEnc,
      if (needsDetails != null) 'needs_details': needsDetails,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? albumId,
    Value<String>? kind,
    Value<String>? mime,
    Value<String>? fileName,
    Value<Uint8List?>? fileNameEnc,
    Value<int>? sizeBytes,
    Value<String>? mediaPath,
    Value<String?>? thumbPath,
    Value<String?>? diaryDate,
    Value<Uint8List?>? diaryDateEnc,
    Value<DateTime?>? capturedAt,
    Value<Uint8List?>? capturedAtEnc,
    Value<DateTime>? addedAt,
    Value<Uint8List?>? captionEnc,
    Value<Uint8List?>? storyEnc,
    Value<int>? needsDetails,
    Value<int>? rowid,
  }) {
    return EntriesCompanion(
      id: id ?? this.id,
      albumId: albumId ?? this.albumId,
      kind: kind ?? this.kind,
      mime: mime ?? this.mime,
      fileName: fileName ?? this.fileName,
      fileNameEnc: fileNameEnc ?? this.fileNameEnc,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mediaPath: mediaPath ?? this.mediaPath,
      thumbPath: thumbPath ?? this.thumbPath,
      diaryDate: diaryDate ?? this.diaryDate,
      diaryDateEnc: diaryDateEnc ?? this.diaryDateEnc,
      capturedAt: capturedAt ?? this.capturedAt,
      capturedAtEnc: capturedAtEnc ?? this.capturedAtEnc,
      addedAt: addedAt ?? this.addedAt,
      captionEnc: captionEnc ?? this.captionEnc,
      storyEnc: storyEnc ?? this.storyEnc,
      needsDetails: needsDetails ?? this.needsDetails,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (albumId.present) {
      map['album_id'] = Variable<String>(albumId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (mime.present) {
      map['mime'] = Variable<String>(mime.value);
    }
    if (fileName.present) {
      map['file_name'] = Variable<String>(fileName.value);
    }
    if (fileNameEnc.present) {
      map['file_name_enc'] = Variable<Uint8List>(fileNameEnc.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (mediaPath.present) {
      map['media_path'] = Variable<String>(mediaPath.value);
    }
    if (thumbPath.present) {
      map['thumb_path'] = Variable<String>(thumbPath.value);
    }
    if (diaryDate.present) {
      map['diary_date'] = Variable<String>(diaryDate.value);
    }
    if (diaryDateEnc.present) {
      map['diary_date_enc'] = Variable<Uint8List>(diaryDateEnc.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<DateTime>(capturedAt.value);
    }
    if (capturedAtEnc.present) {
      map['captured_at_enc'] = Variable<Uint8List>(capturedAtEnc.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (captionEnc.present) {
      map['caption_enc'] = Variable<Uint8List>(captionEnc.value);
    }
    if (storyEnc.present) {
      map['story_enc'] = Variable<Uint8List>(storyEnc.value);
    }
    if (needsDetails.present) {
      map['needs_details'] = Variable<int>(needsDetails.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EntriesCompanion(')
          ..write('id: $id, ')
          ..write('albumId: $albumId, ')
          ..write('kind: $kind, ')
          ..write('mime: $mime, ')
          ..write('fileName: $fileName, ')
          ..write('fileNameEnc: $fileNameEnc, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('mediaPath: $mediaPath, ')
          ..write('thumbPath: $thumbPath, ')
          ..write('diaryDate: $diaryDate, ')
          ..write('diaryDateEnc: $diaryDateEnc, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('capturedAtEnc: $capturedAtEnc, ')
          ..write('addedAt: $addedAt, ')
          ..write('captionEnc: $captionEnc, ')
          ..write('storyEnc: $storyEnc, ')
          ..write('needsDetails: $needsDetails, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppSettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }
}

class AppSettingRow extends DataClass implements Insertable<AppSettingRow> {
  final String key;
  final String value;
  const AppSettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(key: Value(key), value: Value(value));
  }

  factory AppSettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppSettingRow copyWith({String? key, String? value}) =>
      AppSettingRow(key: key ?? this.key, value: value ?? this.value);
  AppSettingRow copyWithCompanion(AppSettingsCompanion data) {
    return AppSettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class AppSettingsCompanion extends UpdateCompanion<AppSettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppSettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppSettingRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return AppSettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $AlbumsTable albums = $AlbumsTable(this);
  late final $EntriesTable entries = $EntriesTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    albums,
    entries,
    appSettings,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'albums',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('entries', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$AlbumsTableCreateCompanionBuilder =
    AlbumsCompanion Function({
      required String id,
      required String name,
      Value<Uint8List?> nameEnc,
      required DateTime createdAt,
      Value<String?> coverPath,
      Value<int> rowid,
    });
typedef $$AlbumsTableUpdateCompanionBuilder =
    AlbumsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<Uint8List?> nameEnc,
      Value<DateTime> createdAt,
      Value<String?> coverPath,
      Value<int> rowid,
    });

final class $$AlbumsTableReferences
    extends BaseReferences<_$AppDatabase, $AlbumsTable, AlbumRow> {
  $$AlbumsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$EntriesTable, List<EntryRow>> _entriesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.entries,
    aliasName: $_aliasNameGenerator(db.albums.id, db.entries.albumId),
  );

  $$EntriesTableProcessedTableManager get entriesRefs {
    final manager = $$EntriesTableTableManager(
      $_db,
      $_db.entries,
    ).filter((f) => f.albumId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_entriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$AlbumsTableFilterComposer
    extends Composer<_$AppDatabase, $AlbumsTable> {
  $$AlbumsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get nameEnc => $composableBuilder(
    column: $table.nameEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverPath => $composableBuilder(
    column: $table.coverPath,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> entriesRefs(
    Expression<bool> Function($$EntriesTableFilterComposer f) f,
  ) {
    final $$EntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.albumId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableFilterComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AlbumsTableOrderingComposer
    extends Composer<_$AppDatabase, $AlbumsTable> {
  $$AlbumsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get nameEnc => $composableBuilder(
    column: $table.nameEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverPath => $composableBuilder(
    column: $table.coverPath,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AlbumsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AlbumsTable> {
  $$AlbumsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<Uint8List> get nameEnc =>
      $composableBuilder(column: $table.nameEnc, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get coverPath =>
      $composableBuilder(column: $table.coverPath, builder: (column) => column);

  Expression<T> entriesRefs<T extends Object>(
    Expression<T> Function($$EntriesTableAnnotationComposer a) f,
  ) {
    final $$EntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.entries,
      getReferencedColumn: (t) => t.albumId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$EntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.entries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$AlbumsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AlbumsTable,
          AlbumRow,
          $$AlbumsTableFilterComposer,
          $$AlbumsTableOrderingComposer,
          $$AlbumsTableAnnotationComposer,
          $$AlbumsTableCreateCompanionBuilder,
          $$AlbumsTableUpdateCompanionBuilder,
          (AlbumRow, $$AlbumsTableReferences),
          AlbumRow,
          PrefetchHooks Function({bool entriesRefs})
        > {
  $$AlbumsTableTableManager(_$AppDatabase db, $AlbumsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AlbumsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AlbumsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AlbumsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<Uint8List?> nameEnc = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String?> coverPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AlbumsCompanion(
                id: id,
                name: name,
                nameEnc: nameEnc,
                createdAt: createdAt,
                coverPath: coverPath,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<Uint8List?> nameEnc = const Value.absent(),
                required DateTime createdAt,
                Value<String?> coverPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AlbumsCompanion.insert(
                id: id,
                name: name,
                nameEnc: nameEnc,
                createdAt: createdAt,
                coverPath: coverPath,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable(table), $$AlbumsTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({entriesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (entriesRefs) db.entries],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (entriesRefs)
                    await $_getPrefetchedData<AlbumRow, $AlbumsTable, EntryRow>(
                      currentTable: table,
                      referencedTable: $$AlbumsTableReferences
                          ._entriesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$AlbumsTableReferences(db, table, p0).entriesRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.albumId == item.id),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$AlbumsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AlbumsTable,
      AlbumRow,
      $$AlbumsTableFilterComposer,
      $$AlbumsTableOrderingComposer,
      $$AlbumsTableAnnotationComposer,
      $$AlbumsTableCreateCompanionBuilder,
      $$AlbumsTableUpdateCompanionBuilder,
      (AlbumRow, $$AlbumsTableReferences),
      AlbumRow,
      PrefetchHooks Function({bool entriesRefs})
    >;
typedef $$EntriesTableCreateCompanionBuilder =
    EntriesCompanion Function({
      required String id,
      required String albumId,
      required String kind,
      required String mime,
      required String fileName,
      Value<Uint8List?> fileNameEnc,
      required int sizeBytes,
      required String mediaPath,
      Value<String?> thumbPath,
      Value<String?> diaryDate,
      Value<Uint8List?> diaryDateEnc,
      Value<DateTime?> capturedAt,
      Value<Uint8List?> capturedAtEnc,
      required DateTime addedAt,
      Value<Uint8List?> captionEnc,
      Value<Uint8List?> storyEnc,
      Value<int> needsDetails,
      Value<int> rowid,
    });
typedef $$EntriesTableUpdateCompanionBuilder =
    EntriesCompanion Function({
      Value<String> id,
      Value<String> albumId,
      Value<String> kind,
      Value<String> mime,
      Value<String> fileName,
      Value<Uint8List?> fileNameEnc,
      Value<int> sizeBytes,
      Value<String> mediaPath,
      Value<String?> thumbPath,
      Value<String?> diaryDate,
      Value<Uint8List?> diaryDateEnc,
      Value<DateTime?> capturedAt,
      Value<Uint8List?> capturedAtEnc,
      Value<DateTime> addedAt,
      Value<Uint8List?> captionEnc,
      Value<Uint8List?> storyEnc,
      Value<int> needsDetails,
      Value<int> rowid,
    });

final class $$EntriesTableReferences
    extends BaseReferences<_$AppDatabase, $EntriesTable, EntryRow> {
  $$EntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $AlbumsTable _albumIdTable(_$AppDatabase db) => db.albums.createAlias(
    $_aliasNameGenerator(db.entries.albumId, db.albums.id),
  );

  $$AlbumsTableProcessedTableManager get albumId {
    final $_column = $_itemColumn<String>('album_id')!;

    final manager = $$AlbumsTableTableManager(
      $_db,
      $_db.albums,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_albumIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$EntriesTableFilterComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get fileNameEnc => $composableBuilder(
    column: $table.fileNameEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mediaPath => $composableBuilder(
    column: $table.mediaPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get diaryDate => $composableBuilder(
    column: $table.diaryDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get diaryDateEnc => $composableBuilder(
    column: $table.diaryDateEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get capturedAtEnc => $composableBuilder(
    column: $table.capturedAtEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get captionEnc => $composableBuilder(
    column: $table.captionEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get storyEnc => $composableBuilder(
    column: $table.storyEnc,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get needsDetails => $composableBuilder(
    column: $table.needsDetails,
    builder: (column) => ColumnFilters(column),
  );

  $$AlbumsTableFilterComposer get albumId {
    final $$AlbumsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.albumId,
      referencedTable: $db.albums,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AlbumsTableFilterComposer(
            $db: $db,
            $table: $db.albums,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mime => $composableBuilder(
    column: $table.mime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fileName => $composableBuilder(
    column: $table.fileName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get fileNameEnc => $composableBuilder(
    column: $table.fileNameEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mediaPath => $composableBuilder(
    column: $table.mediaPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get thumbPath => $composableBuilder(
    column: $table.thumbPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get diaryDate => $composableBuilder(
    column: $table.diaryDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get diaryDateEnc => $composableBuilder(
    column: $table.diaryDateEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get capturedAtEnc => $composableBuilder(
    column: $table.capturedAtEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get captionEnc => $composableBuilder(
    column: $table.captionEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get storyEnc => $composableBuilder(
    column: $table.storyEnc,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get needsDetails => $composableBuilder(
    column: $table.needsDetails,
    builder: (column) => ColumnOrderings(column),
  );

  $$AlbumsTableOrderingComposer get albumId {
    final $$AlbumsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.albumId,
      referencedTable: $db.albums,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AlbumsTableOrderingComposer(
            $db: $db,
            $table: $db.albums,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $EntriesTable> {
  $$EntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get mime =>
      $composableBuilder(column: $table.mime, builder: (column) => column);

  GeneratedColumn<String> get fileName =>
      $composableBuilder(column: $table.fileName, builder: (column) => column);

  GeneratedColumn<Uint8List> get fileNameEnc => $composableBuilder(
    column: $table.fileNameEnc,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<String> get mediaPath =>
      $composableBuilder(column: $table.mediaPath, builder: (column) => column);

  GeneratedColumn<String> get thumbPath =>
      $composableBuilder(column: $table.thumbPath, builder: (column) => column);

  GeneratedColumn<String> get diaryDate =>
      $composableBuilder(column: $table.diaryDate, builder: (column) => column);

  GeneratedColumn<Uint8List> get diaryDateEnc => $composableBuilder(
    column: $table.diaryDateEnc,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => column,
  );

  GeneratedColumn<Uint8List> get capturedAtEnc => $composableBuilder(
    column: $table.capturedAtEnc,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<Uint8List> get captionEnc => $composableBuilder(
    column: $table.captionEnc,
    builder: (column) => column,
  );

  GeneratedColumn<Uint8List> get storyEnc =>
      $composableBuilder(column: $table.storyEnc, builder: (column) => column);

  GeneratedColumn<int> get needsDetails => $composableBuilder(
    column: $table.needsDetails,
    builder: (column) => column,
  );

  $$AlbumsTableAnnotationComposer get albumId {
    final $$AlbumsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.albumId,
      referencedTable: $db.albums,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AlbumsTableAnnotationComposer(
            $db: $db,
            $table: $db.albums,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$EntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EntriesTable,
          EntryRow,
          $$EntriesTableFilterComposer,
          $$EntriesTableOrderingComposer,
          $$EntriesTableAnnotationComposer,
          $$EntriesTableCreateCompanionBuilder,
          $$EntriesTableUpdateCompanionBuilder,
          (EntryRow, $$EntriesTableReferences),
          EntryRow,
          PrefetchHooks Function({bool albumId})
        > {
  $$EntriesTableTableManager(_$AppDatabase db, $EntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$EntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$EntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> albumId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> mime = const Value.absent(),
                Value<String> fileName = const Value.absent(),
                Value<Uint8List?> fileNameEnc = const Value.absent(),
                Value<int> sizeBytes = const Value.absent(),
                Value<String> mediaPath = const Value.absent(),
                Value<String?> thumbPath = const Value.absent(),
                Value<String?> diaryDate = const Value.absent(),
                Value<Uint8List?> diaryDateEnc = const Value.absent(),
                Value<DateTime?> capturedAt = const Value.absent(),
                Value<Uint8List?> capturedAtEnc = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<Uint8List?> captionEnc = const Value.absent(),
                Value<Uint8List?> storyEnc = const Value.absent(),
                Value<int> needsDetails = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntriesCompanion(
                id: id,
                albumId: albumId,
                kind: kind,
                mime: mime,
                fileName: fileName,
                fileNameEnc: fileNameEnc,
                sizeBytes: sizeBytes,
                mediaPath: mediaPath,
                thumbPath: thumbPath,
                diaryDate: diaryDate,
                diaryDateEnc: diaryDateEnc,
                capturedAt: capturedAt,
                capturedAtEnc: capturedAtEnc,
                addedAt: addedAt,
                captionEnc: captionEnc,
                storyEnc: storyEnc,
                needsDetails: needsDetails,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String albumId,
                required String kind,
                required String mime,
                required String fileName,
                Value<Uint8List?> fileNameEnc = const Value.absent(),
                required int sizeBytes,
                required String mediaPath,
                Value<String?> thumbPath = const Value.absent(),
                Value<String?> diaryDate = const Value.absent(),
                Value<Uint8List?> diaryDateEnc = const Value.absent(),
                Value<DateTime?> capturedAt = const Value.absent(),
                Value<Uint8List?> capturedAtEnc = const Value.absent(),
                required DateTime addedAt,
                Value<Uint8List?> captionEnc = const Value.absent(),
                Value<Uint8List?> storyEnc = const Value.absent(),
                Value<int> needsDetails = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => EntriesCompanion.insert(
                id: id,
                albumId: albumId,
                kind: kind,
                mime: mime,
                fileName: fileName,
                fileNameEnc: fileNameEnc,
                sizeBytes: sizeBytes,
                mediaPath: mediaPath,
                thumbPath: thumbPath,
                diaryDate: diaryDate,
                diaryDateEnc: diaryDateEnc,
                capturedAt: capturedAt,
                capturedAtEnc: capturedAtEnc,
                addedAt: addedAt,
                captionEnc: captionEnc,
                storyEnc: storyEnc,
                needsDetails: needsDetails,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$EntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({albumId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (albumId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.albumId,
                                referencedTable: $$EntriesTableReferences
                                    ._albumIdTable(db),
                                referencedColumn: $$EntriesTableReferences
                                    ._albumIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$EntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EntriesTable,
      EntryRow,
      $$EntriesTableFilterComposer,
      $$EntriesTableOrderingComposer,
      $$EntriesTableAnnotationComposer,
      $$EntriesTableCreateCompanionBuilder,
      $$EntriesTableUpdateCompanionBuilder,
      (EntryRow, $$EntriesTableReferences),
      EntryRow,
      PrefetchHooks Function({bool albumId})
    >;
typedef $$AppSettingsTableCreateCompanionBuilder =
    AppSettingsCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$AppSettingsTableUpdateCompanionBuilder =
    AppSettingsCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$AppSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsTable,
          AppSettingRow,
          $$AppSettingsTableFilterComposer,
          $$AppSettingsTableOrderingComposer,
          $$AppSettingsTableAnnotationComposer,
          $$AppSettingsTableCreateCompanionBuilder,
          $$AppSettingsTableUpdateCompanionBuilder,
          (
            AppSettingRow,
            BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
          ),
          AppSettingRow,
          PrefetchHooks Function()
        > {
  $$AppSettingsTableTableManager(_$AppDatabase db, $AppSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsTable,
      AppSettingRow,
      $$AppSettingsTableFilterComposer,
      $$AppSettingsTableOrderingComposer,
      $$AppSettingsTableAnnotationComposer,
      $$AppSettingsTableCreateCompanionBuilder,
      $$AppSettingsTableUpdateCompanionBuilder,
      (
        AppSettingRow,
        BaseReferences<_$AppDatabase, $AppSettingsTable, AppSettingRow>,
      ),
      AppSettingRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$AlbumsTableTableManager get albums =>
      $$AlbumsTableTableManager(_db, _db.albums);
  $$EntriesTableTableManager get entries =>
      $$EntriesTableTableManager(_db, _db.entries);
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
}
