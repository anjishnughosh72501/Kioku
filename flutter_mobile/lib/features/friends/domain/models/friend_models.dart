/// Domain models for user identity, devices, friendships, and invitations.
library;

class UserProfile {
  final String id;
  final String handle;
  final String displayName;
  final String friendCode;
  final String publicSignKey;
  final String publicBoxKey;

  const UserProfile({
    required this.id,
    required this.handle,
    required this.displayName,
    required this.friendCode,
    required this.publicSignKey,
    required this.publicBoxKey,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      handle: json['handle'] as String,
      displayName: (json['displayName'] ?? json['display_name']) as String,
      friendCode: (json['friendCode'] ?? json['friend_code']) as String,
      publicSignKey: (json['publicSignKey'] ?? json['public_sign_key']) as String,
      publicBoxKey: (json['publicBoxKey'] ?? json['public_box_key']) as String,
    );
  }
}

enum FriendshipStatus {
  pending('PENDING'),
  accepted('ACCEPTED'),
  blocked('BLOCKED');

  final String wireValue;
  const FriendshipStatus(this.wireValue);

  static FriendshipStatus fromWire(String raw) {
    return FriendshipStatus.values.firstWhere(
      (s) => s.wireValue == raw.toUpperCase(),
      orElse: () => FriendshipStatus.pending,
    );
  }
}

enum FriendshipDirection {
  incoming('INCOMING'),
  outgoing('OUTGOING');

  final String wireValue;
  const FriendshipDirection(this.wireValue);

  static FriendshipDirection fromWire(String raw) {
    return raw.toUpperCase() == 'OUTGOING'
        ? FriendshipDirection.outgoing
        : FriendshipDirection.incoming;
  }
}

class FriendshipRecord {
  final String peerId;
  final String handle;
  final String displayName;
  final String friendCode;
  final String publicSignKey;
  final String publicBoxKey;
  final FriendshipStatus status;
  final FriendshipDirection direction;
  final DateTime updatedAt;

  const FriendshipRecord({
    required this.peerId,
    required this.handle,
    required this.displayName,
    required this.friendCode,
    required this.publicSignKey,
    required this.publicBoxKey,
    required this.status,
    required this.direction,
    required this.updatedAt,
  });

  factory FriendshipRecord.fromJson(Map<String, dynamic> json) {
    return FriendshipRecord(
      peerId: json['peerId'] as String,
      handle: json['handle'] as String,
      displayName: json['displayName'] as String,
      friendCode: json['friendCode'] as String,
      publicSignKey: json['publicSignKey'] as String,
      publicBoxKey: json['publicBoxKey'] as String,
      status: FriendshipStatus.fromWire(json['status'] as String),
      direction: FriendshipDirection.fromWire(json['direction'] as String),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (json['updatedAt'] as num).toInt(),
        isUtc: true,
      ),
    );
  }
}

class FriendInvite {
  final String inviteToken;
  final DateTime expiresAt;

  const FriendInvite({
    required this.inviteToken,
    required this.expiresAt,
  });

  bool get isExpired => !expiresAt.isAfter(DateTime.now().toUtc());
}
