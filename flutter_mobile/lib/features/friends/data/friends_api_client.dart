/// Concrete [FriendsRepository] backed by the Cloudflare Workers metadata API.
library;

import '../../../core/networking/kioku_api_client.dart';
import '../domain/models/friend_models.dart';
import '../domain/repositories/friends_repository.dart';

class FriendsApiClient implements FriendsRepository {
  final KiokuApiClient _api;

  const FriendsApiClient(this._api);

  @override
  Future<List<FriendshipRecord>> listRelationships() async {
    final res = await _api.getJson('/v1/friends');
    final raw = (res['relationships'] as List<dynamic>?) ?? const [];
    return raw
        .map((item) => FriendshipRecord.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<UserProfile?> lookupByFriendCode(String friendCode) async {
    final res = await _api.getJson(
      '/v1/friends/lookup',
      query: {'code': friendCode.trim()},
    );
    final user = res['user'] as Map<String, dynamic>?;
    return user != null ? UserProfile.fromJson(user) : null;
  }

  @override
  Future<FriendInvite> createInvite() async {
    final res = await _api.postJson('/v1/friends/invites');
    return FriendInvite(
      inviteToken: res['inviteToken'] as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (res['expiresAt'] as num).toInt(),
        isUtc: true,
      ),
    );
  }

  @override
  Future<void> redeemInvite(String inviteToken) async {
    await _api.postJson(
      '/v1/friends/invites/redeem',
      body: {'inviteToken': inviteToken.trim()},
    );
  }

  @override
  Future<void> sendRequestByCode(String friendCode) async {
    await _api.postJson(
      '/v1/friends/requests',
      body: {'friendCode': friendCode.trim()},
    );
  }

  @override
  Future<void> sendRequestToUser(String userId) async {
    await _api.postJson(
      '/v1/friends/requests',
      body: {'targetUserId': userId.trim()},
    );
  }

  @override
  Future<void> acceptRequest(String peerUserId) async {
    await _api.postJson('/v1/friends/requests/${Uri.encodeComponent(peerUserId)}/accept');
  }

  @override
  Future<void> rejectRequest(String peerUserId) async {
    await _api.postJson('/v1/friends/requests/${Uri.encodeComponent(peerUserId)}/reject');
  }

  @override
  Future<void> removeFriend(String peerUserId) async {
    await _api.deleteJson('/v1/friends/${Uri.encodeComponent(peerUserId)}');
  }

  @override
  Future<void> blockUser(String peerUserId) async {
    await _api.postJson('/v1/friends/${Uri.encodeComponent(peerUserId)}/block');
  }

  @override
  Future<void> unblockUser(String peerUserId) async {
    await _api.deleteJson('/v1/friends/${Uri.encodeComponent(peerUserId)}/block');
  }
}
