/// Drift-backed idempotent append-only [SyncRepository].
library;

import 'package:drift/drift.dart';

import '../../../core/database/database.dart';
import '../domain/models/sync_models.dart';
import '../domain/repositories/sync_repository.dart';

class LocalSyncRepositoryImpl implements SyncRepository {
  final AppDatabase _db;

  const LocalSyncRepositoryImpl(this._db);

  @override
  Future<bool> appendOperation(SyncOperation op) async {
    final existing = await _db.customSelect(
      'SELECT op_id FROM sync_operations WHERE op_id = ? LIMIT 1;',
      variables: [Variable.withString(op.opId)],
    ).get();
    if (existing.isNotEmpty) return false;

    await _db.customStatement(
      '''
      INSERT OR IGNORE INTO sync_operations (
        op_id, library_id, user_id, device_id, op_type, payload_json, created_at, parent_op_id, synced_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      [
        op.opId,
        op.libraryId,
        op.userId,
        op.deviceId,
        op.opType.wireValue,
        op.payloadJson,
        op.createdAt.toUtc().millisecondsSinceEpoch,
        op.parentOpId,
        op.syncedAt?.toUtc().millisecondsSinceEpoch,
      ],
    );
    return true;
  }

  @override
  Future<List<SyncOperation>> getOperations(String libraryId) async {
    final rows = await _db.customSelect(
      '''
      SELECT * FROM sync_operations
      WHERE library_id = ?
      ORDER BY created_at ASC, op_id ASC;
      ''',
      variables: [Variable.withString(libraryId)],
    ).get();
    return rows.map(_rowToOp).toList();
  }

  @override
  Future<List<SyncOperation>> getPendingUnsynced(String libraryId) async {
    final rows = await _db.customSelect(
      '''
      SELECT * FROM sync_operations
      WHERE library_id = ? AND synced_at IS NULL
      ORDER BY created_at ASC, op_id ASC;
      ''',
      variables: [Variable.withString(libraryId)],
    ).get();
    return rows.map(_rowToOp).toList();
  }

  @override
  Future<void> markSynced(List<String> opIds) async {
    if (opIds.isEmpty) return;
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final placeholders = List.filled(opIds.length, '?').join(', ');
    await _db.customStatement(
      'UPDATE sync_operations SET synced_at = ? WHERE op_id IN ($placeholders);',
      [nowMs, ...opIds],
    );
  }

  @override
  bool isOperationNewer(SyncOperation candidate, SyncOperation existing) {
    final cMs = candidate.createdAt.toUtc().millisecondsSinceEpoch;
    final eMs = existing.createdAt.toUtc().millisecondsSinceEpoch;
    if (cMs != eMs) return cMs > eMs;
    return candidate.opId.compareTo(existing.opId) > 0;
  }

  SyncOperation _rowToOp(QueryRow row) {
    final syncedMs = row.readNullable<int>('synced_at');
    return SyncOperation(
      opId: row.read<String>('op_id'),
      libraryId: row.read<String>('library_id'),
      userId: row.read<String>('user_id'),
      deviceId: row.read<String>('device_id'),
      opType: SyncOperationType.fromWire(row.read<String>('op_type')),
      payloadJson: row.read<String>('payload_json'),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.read<int>('created_at'), isUtc: true),
      parentOpId: row.readNullable<String>('parent_op_id'),
      syncedAt: syncedMs != null
          ? DateTime.fromMillisecondsSinceEpoch(syncedMs, isUtc: true)
          : null,
    );
  }
}
