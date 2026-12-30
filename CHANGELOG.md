# Changelog

## Unreleased — Hybrid P2P Shared Memories Rebuild

### Phase 0 — Audit & Architecture
- Audited existing local-only encrypted diary (`flutter_mobile/` v2.0.0+2), empty `backend/`/`backend-worker/` directories, Android manifests, and CI pipeline.
- Added [AUDIT.md](AUDIT.md), [ARCHITECTURE.md](ARCHITECTURE.md), and [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md).

### Phase 1 — Local-First Foundation
- Added `lib/core/errors/app_exceptions.dart` with typed domain exceptions.
- Added `lib/core/storage/local_storage_paths.dart` separating `originals/`, `regular/`, `low/`, `thumbs/`, `covers/`, and `tmp_transfers/` with path-traversal protection and stale temp cleanup.
- Added domain models under `lib/features/{libraries,media,variants,transfers,downloads,synchronization}/domain/models/`.
- Upgraded Drift `AppDatabase` to `schemaVersion = 3` using idempotent SQL DDL in `onCreate` and `onUpgrade` (preserving existing v1/v2 `albums`, `entries`, `app_settings`, and generated `database.g.dart`).
- Added `LibraryRepository` / `LocalLibraryRepositoryImpl` and `LocalMediaRepository` / `LocalMediaRepositoryImpl` with streaming SHA-256 content hashing, content-hash deduplication, reference-safe local file removal, tombstone deletion, storage usage calculation, and download preference persistence (default: `ALWAYS_ASK`, `autoDownloadLow = false`, `wifiOnly = true`).
- Added `StorageManagerScreen` routed at `/storage` and linked from `ProfileScreen`.
- Updated `WipeService.deleteAllData` to clear v3 tables and `main.dart` to sweep stale `tmp_transfers/` on startup.
- Added `flutter_mobile/test/foundations/phase1_local_first_foundation_test.dart`.
- *Verification note:* Local `flutter analyze` and `flutter test` execution is pending Flutter 3.50.2 SDK availability in `PATH`.

### Phase 2 — Quality Variants
- Added `VariantGenerationService` interface (`lib/features/variants/domain/services/variant_generation_service.dart`) and `VariantGenerationServiceImpl` with pluggable `ImageVariantEncoder` (`FlutterImageCompressEncoder`).
- Preserves `ORIGINAL` byte-for-byte with original extension, MIME, and SHA-256 hash; generates `LOW`, `REGULAR`, and thumbnail JPEG derivatives stripping GPS/location EXIF metadata by default (`keepExif: false`).
- Handles RAW/unsupported formats (`unsupportedPreview`) and videos (`skippedVideo`) safely without corrupting or converting originals.
- Extended `LocalMediaRepository` with `importWithVariants`, `attachGeneratedVariant`, and guarded `replaceLocalVariant`.
- Added `QualitySelectionSheet` widget (`lib/features/variants/presentation/widgets/quality_selection_sheet.dart`) displaying `Low`, `Regular`, and `Original` (not "lossless"), file sizes, local/peer availability, progress, and safe local copy removal.
- Added `variantGenerationServiceProvider` and `flutter_mobile/test/foundations/phase2_quality_variants_test.dart`.
- *Verification note:* Local `flutter analyze` and `flutter test` execution is pending Flutter 3.50.2 SDK availability in `PATH`.

### Phase 3 — Identity & Friendships (Client + Cloudflare Backend)
- Re-enabled `android.permission.INTERNET` and `ACCESS_NETWORK_STATE` in Android `main/` and `release/` manifests; updated `.github/workflows/ci.yml` to block R2 central media storage bindings and analytics SDKs rather than HTTP dependencies.
- Scaffolded `backend/` Cloudflare Workers + D1 (`wrangler.toml`, `db/schema.sql`, `db/migrations/0001_initial.sql`, `src/security/tokens.ts`, `src/middleware/auth.ts`, `src/routes/auth.ts`, `src/routes/friends.ts`, `src/index.ts`).
- Enforced canonical unordered friendship pairs, duplicate prevention, recipient-only acceptance, block checks, hashed single-use expiring friend invitations, and PBKDF2-SHA256 password hashing.
- Added Flutter `KiokuApiConfig`, `KiokuApiClient` (reading session token from `FlutterSecureStorage`), `FriendsRepository`, `FriendsApiClient`, and `FriendsScreen` routed at `/friends`.
- Executed `backend`: `node --test tests/core_logic.test.mjs` — **5/5 passed** (Node v22.24.0).

### Phase 4 — WebRTC Proof of Concept (Signalling & Transfer Protocol)
- Implemented `SignallingRoom` Cloudflare Durable Object (`backend/src/durable_objects/SignallingRoom.ts`), `validateSignallingMessage` (`<= 64 KB`, SDP/ICE/ping only, blocks binary/media relay), and authenticated `/v1/signalling/ws` route enforcing active library membership or accepted friendship.
- Enabled `SIGNALLING_ROOM` Durable Object binding & migration in `backend/wrangler.toml`.
- Added Flutter `PeerConnectionService` / `PeerDataChannel` interfaces, `WebRtcConfig` (STUN-only MVP), `SignallingClient` (`dart:io` `WebSocket`), and sequential/backpressure-aware `ChunkedTransferEngine` with chunk-offset resume, SHA-256 verification, and atomic file commit.
- Added `flutter_mobile/test/foundations/phase4_p2p_transfer_test.dart` and `backend/tests/signalling.test.mjs`.
- Executed `backend`: `npm test` — **8/8 passed** (Node v22.24.0).
- *Pending:* `flutter_webrtc` native adapter wiring and **physical two-Android-device transfer test on separate networks**.

### Phase 5 — Shared Libraries & Append-Only Sync
- Added `backend/src/security/permissions.ts`, `backend/src/routes/libraries.ts`, and `backend/src/routes/sync.ts` enforcing `OWNER`/`EDITOR`/`VIEWER` RBAC, friend-only invites, key-epoch rotation for active members only, idempotent append-only sync ops, and metadata-only media/variant manifests.
- Added Flutter `SyncRepository`, `LocalSyncRepositoryImpl`, `syncRepositoryProvider`, `LibrariesScreen` routed at `/libraries` (linked from `ProfileScreen`), and `test/foundations/phase5_sync_operations_test.dart`.
- Executed `backend`: `npm test` — **10/10 passed** (Node v22.24.0).

### Phase 6 — Hybrid Replication Engine
- Added `backend/src/routes/replicas.ts` and `backend/src/security/replication.ts` for authenticated device-scoped replica reporting and reachable-peer ranking.
- Added Flutter `PeerSelectionStrategy`, `TransferRepository` / `LocalTransferRepositoryImpl` (rejecting unverified `AVAILABLE` transitions), `EntitlementService` / `MvpEntitlementService`, `DownloadsScreen` routed at `/downloads`, and `test/foundations/phase6_replication_engine_test.dart`.
- Executed `backend`: `npm test` — **11/11 passed** (Node v22.24.0).

### Phase 7 — Security Hardening
- Added `flutter_mobile/lib/core/security/library_encryption_service.dart` (`EncryptionService`, `MemberKeySealer`, `SodiumLibraryEncryptionService`).
- Added `SECURITY.md` documenting key hierarchy, Cloudflare trust boundary, revocation limitations, metadata privacy, and threat model.
- Added `backend/tests/security_audit.test.mjs` enforcing zero R2 bindings and scanning for secrets/stack leaks.
- Executed `backend`: `npm test` — **13/13 passed** (Node v22.24.0).

### Phase 8 — Product Refinement & Beta Readiness
- Added `TESTING.md` with honest executed vs. pending automated and physical Android device test matrices.
- Updated `README.md` to reflect the hybrid local-first P2P shared memories architecture, setup commands, and Cloudflare/STUN constraints.
- Final backend verification: `npm test` — **13/13 passed** (Node v22.24.0).

### Verification Fixes (Post-Toolchain Install)
- Fixed relative import depth in `flutter_mobile/lib/features/media/domain/models/media_item.dart` (`../../variants/` → `../../../variants/`).
- Changed `KiokuException` in `flutter_mobile/lib/core/errors/app_exceptions.dart` from `sealed` to `abstract` so feature libraries can subclass it (`TransferCancelledException`).
- Installed Flutter `3.50.2` (Dart `3.14.2`), Temurin Java `17.0.21.1`, Android SDK `36.0.0`, and `libsodium.dll` `1.0.20`.
- Executed `flutter analyze --no-fatal-infos`: **0 errors**.
- Executed `flutter test`: **98/98 passed**.
