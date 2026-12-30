/// Repository interface for friend discovery, requests, QR invites, and blocking.
library;

import '../models/friend_models.dart';

abstract interface class FriendsRepository {
  Future<List<FriendshipRecord>> listRelationships();
  Future<UserProfile?> lookupByFriendCode(String friendCode);
  Future<FriendInvite> createInvite();
  Future<void> redeemInvite(String inviteToken);
  Future<void> sendRequestByCode(String friendCode);
  Future<void> sendRequestToUser(String userId);
  Future<void> acceptRequest(String peerUserId);
  Future<void> rejectRequest(String peerUserId);
  Future<void> removeFriend(String peerUserId);
  Future<void> blockUser(String peerUserId);
  Future<void> unblockUser(String peerUserId);
}
