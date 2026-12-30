/// Repository interface for append-only library synchronisation operations.
library;

import '../models/sync_models.dart';

abstract interface class SyncRepository {
  /// Appends [op] idempotently (`INSERT OR IGNORE` by `opId`).
  /// Returns `true` if newly inserted, `false` if already present.
  Future<bool> appendOperation(SyncOperation op);

  Future<List<SyncOperation>> getOperations(String libraryId);
  Future<List<SyncOperation>> getPendingUnsynced(String libraryId);
  Future<void> markSynced(List<String> opIds);

  /// Deterministic last-write-wins comparison by `(createdAt, opId)`.
  bool isOperationNewer(SyncOperation candidate, SyncOperation existing);
}
