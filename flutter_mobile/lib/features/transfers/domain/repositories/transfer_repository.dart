/// Repository interface for variant-level replica tracking and transfer jobs.
library;

import '../models/transfer_models.dart';

abstract interface class TransferRepository {
  /// Updates replica status for `(variantId, userId, deviceId)`.
  ///
  /// Implementations MUST reject marking [ReplicaState.available] unless
  /// [verifiedAvailable] is `true`.
  Future<void> setReplicaStatus(ReplicaStatus status);

  Future<List<ReplicaStatus>> getReplicasForVariant(String variantId);

  Future<void> upsertTransferJob(TransferJob job);
  Stream<List<TransferJob>> watchTransferJobs();
  Future<List<TransferJob>> getTransferJobs();
  Future<void> removeTransferJob(String jobId);
}
