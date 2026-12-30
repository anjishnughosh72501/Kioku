import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/features/synchronization/data/local_sync_repository_impl.dart';
import 'package:flutter_mobile/features/synchronization/domain/models/sync_models.dart';

void main() {
  late AppDatabase db;
  late LocalSyncRepositoryImpl syncRepo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    syncRepo = LocalSyncRepositoryImpl(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Phase 5 — Append-Only Sync Operations', () {
    test('appendOperation is idempotent and tracks synced state', () async {
      final op = SyncOperation(
        opId: 'op_001',
        libraryId: 'lib_1',
        userId: 'usr_a',
        deviceId: 'dev_1',
        opType: SyncOperationType.mediaAdded,
        payloadJson: '{"mediaId":"m1"}',
        createdAt: DateTime.utc(2026, 12, 1, 10, 0),
      );

      expect(await syncRepo.appendOperation(op), isTrue);
      // Duplicate replay must not insert a second row.
      expect(await syncRepo.appendOperation(op), isFalse);

      final ops = await syncRepo.getOperations('lib_1');
      expect(ops, hasLength(1));
      expect(ops.first.isSynced, isFalse);

      final pending = await syncRepo.getPendingUnsynced('lib_1');
      expect(pending, hasLength(1));

      await syncRepo.markSynced(['op_001']);
      expect(await syncRepo.getPendingUnsynced('lib_1'), isEmpty);
      expect((await syncRepo.getOperations('lib_1')).first.isSynced, isTrue);
    });

    test('isOperationNewer resolves conflicts deterministically', () {
      final earlier = SyncOperation(
        opId: 'op_z',
        libraryId: 'lib_1',
        userId: 'usr_a',
        deviceId: 'dev_1',
        opType: SyncOperationType.captionUpdated,
        payloadJson: '{}',
        createdAt: DateTime.utc(2026, 12, 1, 10, 0),
      );
      final later = SyncOperation(
        opId: 'op_a',
        libraryId: 'lib_1',
        userId: 'usr_b',
        deviceId: 'dev_2',
        opType: SyncOperationType.captionUpdated,
        payloadJson: '{}',
        createdAt: DateTime.utc(2026, 12, 1, 10, 5),
      );
      final sameTimeHigherId = SyncOperation(
        opId: 'op_zz',
        libraryId: 'lib_1',
        userId: 'usr_c',
        deviceId: 'dev_3',
        opType: SyncOperationType.captionUpdated,
        payloadJson: '{}',
        createdAt: DateTime.utc(2026, 12, 1, 10, 0),
      );

      expect(syncRepo.isOperationNewer(later, earlier), isTrue);
      expect(syncRepo.isOperationNewer(sameTimeHigherId, earlier), isTrue);
      expect(syncRepo.isOperationNewer(earlier, earlier), isFalse);
    });
  });
}
