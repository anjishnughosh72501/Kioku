class Album {
  final String id;
  final String name;
  final DateTime? createdAt;
  final String? coverPath; // relative to Kioku folder

  const Album({
    required this.id,
    required this.name,
    this.createdAt,
    String? coverPath,
    String? thumbnailPath,
    String? storageType,
  }) : coverPath = coverPath ?? thumbnailPath;

  DateTime get createdDate => createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
  String get title => name;
  String? get thumbnailPath => coverPath;
  String get storageType => 'local';

  Album copyWith({
    String? id,
    String? name,
    DateTime? createdAt,
    String? coverPath,
    String? thumbnailPath,
    String? storageType,
  }) {
    return Album(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
      coverPath: coverPath ?? thumbnailPath ?? this.coverPath,
    );
  }
}
