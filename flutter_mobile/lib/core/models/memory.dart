/// Local models for Kioku memories and albums.
library;

/// An album is a collection of diary entries.
class Album {
  const Album({
    required this.id,
    required this.name,
    this.thumbnailPath,
    this.storageType = 'local',
  });

  final String id;
  final String name;
  final String? thumbnailPath;
  final String storageType;

  /// Display name.
  String get title => name;

  Album copyWith({
    String? id,
    String? name,
    String? thumbnailPath,
    String? storageType,
  }) {
    return Album(
      id: id ?? this.id,
      name: name ?? this.name,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      storageType: storageType ?? this.storageType,
    );
  }
}

/// A person the album folder is shared with (legacy model).
class AlbumMember {
  const AlbumMember({
    required this.email,
    required this.role,
    this.displayName,
  });

  final String email;
  final String role;
  final String? displayName;
}

/// A single memory with app metadata.
class KiokuMemory {
  const KiokuMemory({
    required this.id,
    required this.fileName,
    required this.mimeType,
    this.caption,
    required this.takenAtIso,
    this.uploaderName,
    this.uploaderEmail,
    required this.addedAt,
    this.thumbnailUrl,
    this.driveOwnerEmail,
    this.sizeBytes,
    this.localPath,
    this.albumId,
    this.albumName,
  });

  final String id;
  final String fileName;
  final String mimeType;
  final String? caption;
  final String takenAtIso;
  final String? uploaderName;
  final String? uploaderEmail;
  final DateTime addedAt;
  final String? thumbnailUrl;
  final String? driveOwnerEmail;
  final int? sizeBytes;
  final String? localPath;
  final String? albumId;
  final String? albumName;

  KiokuMemory copyWith({
    String? id,
    String? fileName,
    String? mimeType,
    String? caption,
    String? takenAtIso,
    String? uploaderName,
    String? uploaderEmail,
    DateTime? addedAt,
    String? thumbnailUrl,
    String? driveOwnerEmail,
    int? sizeBytes,
    String? localPath,
    String? albumId,
    String? albumName,
  }) {
    return KiokuMemory(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      caption: caption ?? this.caption,
      takenAtIso: takenAtIso ?? this.takenAtIso,
      uploaderName: uploaderName ?? this.uploaderName,
      uploaderEmail: uploaderEmail ?? this.uploaderEmail,
      addedAt: addedAt ?? this.addedAt,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      driveOwnerEmail: driveOwnerEmail ?? this.driveOwnerEmail,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      localPath: localPath ?? this.localPath,
      albumId: albumId ?? this.albumId,
      albumName: albumName ?? this.albumName,
    );
  }

  bool get isLocal => localPath != null && localPath!.isNotEmpty;
  bool get isVideo => mimeType.startsWith('video/');
  bool get hasCaption => caption != null && caption!.trim().isNotEmpty;

  DateTime? get takenAt => DateTime.tryParse(takenAtIso);

  String get postmarkDate {
    final d = takenAt;
    if (d == null) return '';
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}.$mm.$dd';
  }

  String get uploaderLabel {
    if (uploaderName != null && uploaderName!.isNotEmpty) return uploaderName!;
    final email = uploaderEmail ?? driveOwnerEmail;
    if (email != null && email.isNotEmpty) return email.split('@').first;
    return 'Me';
  }

  Map<String, dynamic> toMetadataMap() {
    return {
      'file_name': fileName,
      'mime_type': mimeType,
      if (caption != null && caption!.trim().isNotEmpty) 'caption': caption!.trim(),
      'taken_at': takenAtIso,
      if (uploaderName != null && uploaderName!.isNotEmpty) 'uploader_name': uploaderName,
      if (uploaderEmail != null && uploaderEmail!.isNotEmpty) 'uploader_email': uploaderEmail,
      'added_at': addedAt.toIso8601String(),
      if (sizeBytes != null) 'size_bytes': sizeBytes,
    };
  }

  factory KiokuMemory.fromDecryptedMetadata({
    required String id,
    required Map<String, dynamic> metadata,
    String? localPath,
  }) {
    final taken = metadata['taken_at']?.toString() ?? DateTime.now().toUtc().toIso8601String();
    return KiokuMemory(
      id: id,
      fileName: metadata['file_name']?.toString() ?? '$id.jpg',
      mimeType: metadata['mime_type']?.toString() ?? 'image/jpeg',
      caption: metadata['caption']?.toString(),
      takenAtIso: taken,
      uploaderName: metadata['uploader_name']?.toString(),
      uploaderEmail: metadata['uploader_email']?.toString(),
      addedAt: DateTime.tryParse(metadata['added_at']?.toString() ?? '') ?? DateTime.now(),
      thumbnailUrl: null,
      driveOwnerEmail: null,
      sizeBytes: (metadata['size_bytes'] as num?)?.toInt(),
      localPath: localPath,
    );
  }
}
