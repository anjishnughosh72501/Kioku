/// Domain models for logical shared and personal libraries.
library;

enum LibraryRole {
  owner('OWNER'),
  editor('EDITOR'),
  viewer('VIEWER');

  final String wireValue;
  const LibraryRole(this.wireValue);

  static LibraryRole fromWire(String raw) {
    return LibraryRole.values.firstWhere(
      (r) => r.wireValue == raw.toUpperCase(),
      orElse: () => LibraryRole.viewer,
    );
  }

  bool get canManageMembers => this == LibraryRole.owner;
  bool get canUploadMedia => this == LibraryRole.owner || this == LibraryRole.editor;
  bool get canDeleteSharedMedia => this == LibraryRole.owner || this == LibraryRole.editor;
}

enum MembershipStatus {
  invited('INVITED'),
  active('ACTIVE'),
  removed('REMOVED');

  final String wireValue;
  const MembershipStatus(this.wireValue);

  static MembershipStatus fromWire(String raw) {
    return MembershipStatus.values.firstWhere(
      (s) => s.wireValue == raw.toUpperCase(),
      orElse: () => MembershipStatus.active,
    );
  }
}

class Library {
  final String id;
  final String name;
  final String ownerUserId;
  final bool isPersonal;
  final int keyEpoch;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const Library({
    required this.id,
    required this.name,
    required this.ownerUserId,
    required this.isPersonal,
    this.keyEpoch = 1,
    required this.createdAt,
    this.deletedAt,
  });

  bool get isDeleted => deletedAt != null;

  Library copyWith({
    String? name,
    int? keyEpoch,
    DateTime? deletedAt,
  }) {
    return Library(
      id: id,
      name: name ?? this.name,
      ownerUserId: ownerUserId,
      isPersonal: isPersonal,
      keyEpoch: keyEpoch ?? this.keyEpoch,
      createdAt: createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Library && other.id == id);

  @override
  int get hashCode => id.hashCode;
}

class LibraryMember {
  final String libraryId;
  final String userId;
  final LibraryRole role;
  final MembershipStatus status;
  final DateTime joinedAt;
  final DateTime? removedAt;

  const LibraryMember({
    required this.libraryId,
    required this.userId,
    required this.role,
    this.status = MembershipStatus.active,
    required this.joinedAt,
    this.removedAt,
  });

  bool get isActive => status == MembershipStatus.active && removedAt == null;
}
