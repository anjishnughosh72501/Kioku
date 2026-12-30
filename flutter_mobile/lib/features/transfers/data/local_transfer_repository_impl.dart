/// Drift-backed implementation of [TransferRepository] enforcing verified-only availability.
library;

import 'dart:async';

import 'package:drift/drift.dart';

import '../../../core/database/database.dart';
import '../domain/models/transfer_models.dart';
import '../domain/repositories/transfer_repository.dart';

class LocalTransferRepositoryImpl implements TransferRepository {
  final AppDatabase _db;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  LocalTransferRepositoryImpl(this._db);

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _changes.close();
  }

  @override
  Future<void> setReplicaStatus(ReplicaStatus status) async {
    if (status.state == ReplicaState.available && !status.verifiedAvailable) {
      throw StateError(
        'Refusing to mark variant ${status.variantId} as AVAILABLE without integrity verification.',
      );
    }

    await _db.customStatement(
      '''
      INSERT INTO replica_status (
        variant_id, user_id, device_id, state, verified_available, last_verified_at, last_transfer_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(variant_id, user_id, device_id) DO UPDATE SET
        state = excluded.state,
        verified_available = excluded.verified_available,
        last_verified_at = excluded.last_verified_at,
        last_transfer_at = excluded.last_transfer_at;
      ''',
      [
        status.variantId,
        status.userId,
        status.deviceId,
        status.state.wireValue,
        status.verifiedAvailable ? 1 : 0,
        status.lastVerifiedAt?.toUtc().millisecondsSinceEpoch,
        status.lastTransferAt?.toUtc().millisecondsSinceEpoch,
      ],
    );
    _notify();
  }

  @override
  Future<List<ReplicaStatus>> getReplicasForVariant(String variantId) async {
    final rows = await _db.customSelect(
      'SELECT * FROM replica_status WHERE variant_id = ?;',
      variables: [Variable.withString(variantId)],
    ).get();
    return rows.map((r) {
      final verifiedMs = r.readNullable<int>('last_verified_at');
      final transferMs = r.readNullable<int>('last_transfer_at');
      return ReplicaStatus(
        variantId: r.read<String>('variant_id'),
        userId: r.read<String>('user_id'),
        deviceId: r.read<String>('device_id'),
        state: ReplicaState.fromWire(r.read<String>('state')),
        verifiedAvailable: r.read<int>('verified_available') == 1,
        lastVerifiedAt: verifiedMs != null
            ? DateTime.fromMillisecondsSinceEpoch(verifiedMs, isUtc: true)
            : null,
        lastTransferAt: transferMs != null
            ? DateTime.fromMillisecondsSinceEpoch(transferMs, isUtc: true)
            : null,
      );
    }).toList();
  }

  @override
  Future<void> upsertTransferJob(TransferJob job) async {
    await _db.customStatement(
      '''
      INSERT INTO transfer_jobs (
        job_id, variant_id, direction, peer_user_id, peer_device_id,
        state, bytes_transferred, total_bytes, chunk_index, error_message, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(job_id) DO UPDATE SET
        state = excluded.state,
        bytes_transferred = excluded.bytes_transferred,
        total_bytes = excluded.total_bytes,
        chunk_index = excluded.chunk_index,
        error_message = excluded.error_message,
        updated_at = excluded.updated_at;
      ''',
      [
        job.jobId,
        job.variantId,
        job.direction.wireValue,
        job.peerUserId,
        job.peerDeviceId,
        job.state.wireValue,
        job.bytesTransferred,
        job.totalBytes,
        job.chunkIndex,
        job.errorMessage,
        job.updatedAt.toUtc().millisecondsSinceEpoch,
      ],
    );
    _notify();
  }

  @override
  Stream<List<TransferJob>> watchTransferJobs() {
    late StreamController<List<TransferJob>> controller;
    StreamSubscription<void>? sub;

    Future<void> emit() async {
      try {
        final jobs = await getTransferJobs();
        if (!controller.isClosed) controller.add(jobs);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      }
    }

    controller = StreamController<List<TransferJob>>(
      onListen: () {
        emit();
        sub = _changes.stream.listen((_) => emit());
      },
      onCancel: () async {
        await sub?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<List<TransferJob>> getTransferJobs() async {
    final rows = await _db.customSelect(
      'SELECT * FROM transfer_jobs ORDER BY updated_at DESC;',
    ).get();
    return rows.map((r) {
      return TransferJob(
        jobId: r.read<String>('job_id'),
        variantId: r.read<String>('variant_id'),
        direction: TransferDirection.fromWire(r.read<String>('direction')),
        peerUserId: r.read<String>('peer_user_id'),
        peerDeviceId: r.read<String>('peer_device_id'),
        state: ReplicaState.fromWire(r.read<String>('state')),
        bytesTransferred: r.read<int>('bytes_transferred'),
        totalBytes: r.read<int>('total_bytes'),
        chunkIndex: r.read<int>('chunk_index'),
        errorMessage: r.readNullable<String>('error_message'),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.read<int>('updated_at'), isUtc: true),
      );
    }).toList();
  }

  @override
  Future<void> removeTransferJob(String jobId) async {
    await _db.customStatement(
      'DELETE FROM transfer_jobs WHERE job_id = ?;',
      [jobId],
    );
    _notify();
  }
}
