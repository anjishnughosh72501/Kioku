/// Variant-level peer selection and honest availability state derivation.
library;

import '../models/transfer_models.dart';

class PeerCandidate {
  final String userId;
  final String deviceId;
  final String variantId;
  final bool verifiedAvailable;
  final bool isReachable;
  final bool isOriginalUploader;
  final DateTime? lastVerifiedAt;

  const PeerCandidate({
    required this.userId,
    required this.deviceId,
    required this.variantId,
    required this.verifiedAvailable,
    this.isReachable = false,
    this.isOriginalUploader = false,
    this.lastVerifiedAt,
  });
}

class PeerSelectionStrategy {
  const PeerSelectionStrategy();

  /// Returns only peers verified to possess [variantId], ranked by:
  /// 1. Currently reachable peers first (allows downloading even when original uploader is offline).
  /// 2. Most recently verified copy.
  List<PeerCandidate> selectPeersForVariant({
    required String variantId,
    required List<PeerCandidate> knownPeers,
    String? excludeDeviceId,
  }) {
    final matching = knownPeers.where((p) {
      if (p.variantId != variantId) return false;
      if (!p.verifiedAvailable) return false;
      if (excludeDeviceId != null && p.deviceId == excludeDeviceId) return false;
      return true;
    }).toList();

    matching.sort((a, b) {
      if (a.isReachable != b.isReachable) {
        return a.isReachable ? -1 : 1;
      }
      final aMs = a.lastVerifiedAt?.millisecondsSinceEpoch ?? 0;
      final bMs = b.lastVerifiedAt?.millisecondsSinceEpoch ?? 0;
      return bMs.compareTo(aMs);
    });

    return matching;
  }

  /// Derives a truthful, user-facing availability state from local & peer replica state.
  String describeAvailability({
    required ReplicaState localState,
    required bool localVerifiedAvailable,
    required String variantId,
    required List<PeerCandidate> knownPeers,
    required bool uploaderKnownOnline,
  }) {
    if (localState == ReplicaState.available && localVerifiedAvailable) {
      return 'Available locally';
    }
    if (localState == ReplicaState.downloading || localState == ReplicaState.connecting) {
      return 'Downloading';
    }
    if (localState == ReplicaState.verifying) {
      return 'Verifying';
    }
    if (localState == ReplicaState.failed) {
      return 'Download failed';
    }

    final peers = selectPeersForVariant(variantId: variantId, knownPeers: knownPeers);
    final reachable = peers.where((p) => p.isReachable).toList();
    if (reachable.isNotEmpty) {
      return 'Available from another member';
    }
    if (peers.isNotEmpty) {
      return uploaderKnownOnline ? 'Waiting for a peer' : 'Original uploader offline';
    }
    if (!uploaderKnownOnline) {
      return 'Original uploader offline';
    }
    return 'No known copy available';
  }
}
