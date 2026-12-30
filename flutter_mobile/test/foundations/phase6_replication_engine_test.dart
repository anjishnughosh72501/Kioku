import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:flutter_mobile/core/crypto/crypto_core.dart';
import 'package:flutter_mobile/core/crypto/key_store.dart';
import 'package:flutter_mobile/core/database/database.dart';
import 'package:flutter_mobile/core/storage/local_storage_paths.dart';
import 'package:flutter_mobile/features/libraries/data/local_library_repository_impl.dart';
import 'package:flutter_mobile/features/media/data/local_media_repository_impl.dart';
import 'package:flutter_mobile/features/settings/domain/services/entitlement_service.dart';
import 'package:flutter_mobile/features/transfers/data/local_transfer_repository_impl.dart';
import 'package:flutter_mobile/features/transfers/domain/models/transfer_models.dart';
import 'package:flutter_mobile/features/transfers/domain/services/peer_selection_strategy.dart';
import 'package:flutter_mobile/features/variants/domain/models/variant_models.dart';

import '../helpers/sodium_test_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TestSodiumPlatform.registerWith();

  late Directory tempDir;
  late AppDatabase db;
  late KeyStore keyStore;
  late LocalLibraryRepositoryImpl libraryRepo;
  late LocalMediaRepositoryImpl mediaRepo;
  late LocalTransferRepositoryImpl transferRepo;
  const strategy = PeerSelectionStrategy();

  setUpAll(() async {
    await CryptoCore.instance.init();
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('kioku_phase6_rep_');
    db = AppDatabase(NativeDatabase.memory());
    keyStore = KeyStore(storage: InMemorySecureStorage());
    await keyStore.initialize();
    libraryRepo = LocalLibraryRepositoryImpl(database: db, keyStore: keyStore);
    mediaRepo = LocalMediaRepositoryImpl(
      database: db,
      keyStore: keyStore,
      customPaths: LocalStoragePaths(tempDir),
    );
    transferRepo = LocalTransferRepositoryImpl(db);
  });

  tearDown(() async {
    libraryRepo.dispose();
    mediaRepo.dispose();
    transferRepo.dispose();
    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('Phase 6 — Hybrid Replication Engine', () {
    test('selects peer holding requested variant even when original uploader is offline', () {
      final peers = [
        // Uploader has ORIGINAL, LOW, REGULAR — currently OFFLINE.
        const PeerCandidate(
          userId: 'user_a',
          deviceId: 'dev_a',
          variantId: 'var_orig',
          verifiedAvailable: true,
          isReachable: false,
          isOriginalUploader: true,
        ),
        const PeerCandidate(
          userId: 'user_a',
          deviceId: 'dev_a',
          variantId: 'var_low',
          verifiedAvailable: true,
          isReachable: false,
          isOriginalUploader: true,
        ),
        // Member B has ONLY LOW — currently ONLINE.
        PeerCandidate(
          userId: 'user_b',
          deviceId: 'dev_b',
          variantId: 'var_low',
          verifiedAvailable: true,
          isReachable: true,
          lastVerifiedAt: DateTime.utc(2026, 12, 10),
        ),
        // Member C has ONLY REGULAR — currently ONLINE.
        PeerCandidate(
          userId: 'user_c',
          deviceId: 'dev_c',
          variantId: 'var_regular',
          verifiedAvailable: true,
          isReachable: true,
          lastVerifiedAt: DateTime.utc(2026, 12, 10),
        ),
        // Member D has NOT downloaded anything.
        const PeerCandidate(
          userId: 'user_d',
          deviceId: 'dev_d',
          variantId: 'var_low',
          verifiedAvailable: false,
          isReachable: true,
        ),
      ];

      final lowPeers = strategy.selectPeersForVariant(
        variantId: 'var_low',
        knownPeers: peers,
      );
      expect(lowPeers.map((p) => p.deviceId), ['dev_b', 'dev_a']);

      final regularPeers = strategy.selectPeersForVariant(
        variantId: 'var_regular',
        knownPeers: peers,
      );
      expect(regularPeers.map((p) => p.deviceId), ['dev_c']);

      final origPeers = strategy.selectPeersForVariant(
        variantId: 'var_orig',
        knownPeers: peers,
      );
      expect(origPeers.map((p) => p.deviceId), ['dev_a']);

      expect(
        strategy.describeAvailability(
          localState: ReplicaState.notDownloaded,
          localVerifiedAvailable: false,
          variantId: 'var_low',
          knownPeers: peers,
          uploaderKnownOnline: false,
        ),
        'Available from another member',
      );
      expect(
        strategy.describeAvailability(
          localState: ReplicaState.notDownloaded,
          localVerifiedAvailable: false,
          variantId: 'var_orig',
          knownPeers: peers,
          uploaderKnownOnline: false,
        ),
        'Original uploader offline',
      );
      expect(
        strategy.describeAvailability(
          localState: ReplicaState.notDownloaded,
          localVerifiedAvailable: false,
          variantId: 'var_missing',
          knownPeers: peers,
          uploaderKnownOnline: true,
        ),
        'No known copy available',
      );
    });

    test('refuses to mark replica AVAILABLE without verification', () async {
      final lib = await libraryRepo.ensurePersonalLibrary(ownerUserId: 'user_a');
      final src = File(p.join(tempDir.path, 'verify_guard.jpg'))..writeAsBytesSync([1, 2, 3, 4]);
      final item = await mediaRepo.importOriginal(
        libraryId: lib.id,
        uploaderUserId: 'user_a',
        deviceId: 'dev_a',
        sourceFile: src,
      );
      final orig = item.variantFor(QualityProfile.original)!;

      await expectLater(
        () => transferRepo.setReplicaStatus(
          ReplicaStatus(
            variantId: orig.id,
            userId: 'user_b',
            deviceId: 'dev_b',
            state: ReplicaState.available,
            verifiedAvailable: false,
          ),
        ),
        throwsStateError,
      );

      await transferRepo.setReplicaStatus(
        ReplicaStatus(
          variantId: orig.id,
          userId: 'user_b',
          deviceId: 'dev_b',
          state: ReplicaState.available,
          verifiedAvailable: true,
          lastVerifiedAt: DateTime.now().toUtc(),
        ),
      );
      final replicas = await transferRepo.getReplicasForVariant(orig.id);
      expect(replicas.any((r) => r.userId == 'user_b' && r.isActuallyAvailable), isTrue);
    });

    test('MVP entitlement service allows core features without hardcoded billing checks', () {
      const entitlements = MvpEntitlementService();
      expect(entitlements.currentTier, EntitlementTier.free);
      expect(entitlements.canAccess(EntitlementFeature.downloadOriginalVariant), isTrue);
    });
  });
}
