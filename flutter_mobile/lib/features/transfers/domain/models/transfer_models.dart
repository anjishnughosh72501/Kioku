/// Domain models for variant-level replica tracking and P2P transfer jobs.
library;

enum ReplicaState {
  notDownloaded('NOT_DOWNLOADED'),
  queued('QUEUED'),
  waitingForPeer('WAITING_FOR_PEER'),
  connecting('CONNECTING'),
  downloading('DOWNLOADING'),
  verifying('VERIFYING'),
  available('AVAILABLE'),
  failed('FAILED');

  final String wireValue;
  const ReplicaState(this.wireValue);

  static ReplicaState fromWire(String raw) {
    return ReplicaState.values.firstWhere(
      (s) => s.wireValue == raw.toUpperCase(),
      orElse: () => ReplicaState.notDownloaded,
    );
  }
}

class ReplicaStatus {
  final String variantId;
  final String userId;
  final String deviceId;
  final ReplicaState state;
  final bool verifiedAvailable;
  final DateTime? lastVerifiedAt;
  final DateTime? lastTransferAt;

  const ReplicaStatus({
    required this.variantId,
    required this.userId,
    required this.deviceId,
    required this.state,
    this.verifiedAvailable = false,
    this.lastVerifiedAt,
    this.lastTransferAt,
  });

  bool get isActuallyAvailable =>
      state == ReplicaState.available && verifiedAvailable;
}

enum TransferDirection {
  send('SEND'),
  receive('RECEIVE');

  final String wireValue;
  const TransferDirection(this.wireValue);

  static TransferDirection fromWire(String raw) {
    return raw.toUpperCase() == 'SEND'
        ? TransferDirection.send
        : TransferDirection.receive;
  }
}

class TransferJob {
  final String jobId;
  final String variantId;
  final TransferDirection direction;
  final String peerUserId;
  final String peerDeviceId;
  final ReplicaState state;
  final int bytesTransferred;
  final int totalBytes;
  final int chunkIndex;
  final String? errorMessage;
  final DateTime updatedAt;

  const TransferJob({
    required this.jobId,
    required this.variantId,
    required this.direction,
    required this.peerUserId,
    required this.peerDeviceId,
    required this.state,
    required this.bytesTransferred,
    required this.totalBytes,
    this.chunkIndex = 0,
    this.errorMessage,
    required this.updatedAt,
  });

  double get progress =>
      totalBytes > 0 ? (bytesTransferred / totalBytes).clamp(0.0, 1.0) : 0.0;
}
