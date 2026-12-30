# Kioku Implementation Plan

Each phase is implemented, tested, reviewed, and documented before advancing to the next.

---

## Phase 0 — Audit & Architecture [DONE]
- [x] Inspect full repository (`flutter_mobile/`, `backend/`, `backend-worker/`, CI, manifests).
- [x] Produce `AUDIT.md`, `ARCHITECTURE.md`, and `IMPLEMENTATION_PLAN.md`.
- [ ] *Environment note*: Configure Flutter 3.50.2 SDK in `PATH` on the local Windows machine to run `flutter analyze` and `flutter test`.

## Phase 1 — Local-First Foundation [IMPLEMENTED — PENDING SDK TEST RUN]
**Dependencies:** Phase 0
- [x] Added app-private `LocalStoragePaths` separating `originals/`, `regular/`, `low/`, `thumbs/`, `covers/`, and `tmp_transfers/` with path-traversal protection and temp sweep.
- [x] Added typed domain exceptions (`lib/core/errors/app_exceptions.dart`).
- [x] Added feature-first domain models (`libraries`, `media`, `variants`, `transfers`, `downloads`, `synchronization`).
- [x] Upgraded Drift `AppDatabase` to `schemaVersion = 3` (adding `users`, `devices`, `friendships`, `libraries`, `library_members`, `media`, `media_variants`, `local_media_files`, `replica_status`, `sync_operations`, `transfer_jobs`, `download_preferences`, `encryption_key_references` while preserving existing `albums`/`entries`/`app_settings` and `database.g.dart`).
- [x] Implemented `LibraryRepository` / `LocalLibraryRepositoryImpl` and `LocalMediaRepository` / `LocalMediaRepositoryImpl` (streaming SHA-256 hashing, deduplication, atomic encryption, safe local-copy removal vs. tombstone deletion, storage breakdown, download preferences).
- [x] Added `StorageManagerScreen` wired to `/storage` and linked from `ProfileScreen`; updated `WipeService` and `main.dart` temp-transfer sweep.
- [x] Added `test/foundations/phase1_local_first_foundation_test.dart`.
- [ ] **Verification pending:** Flutter 3.50.2 SDK is not in `PATH` on this machine yet, so `flutter analyze` and `flutter test` have not been executed locally.

## Phase 2 — Quality Variants [IMPLEMENTED — PENDING SDK TEST RUN]
**Dependencies:** Phase 1
- [x] Implemented `VariantGenerationService` interface & `VariantGenerationServiceImpl` with pluggable `ImageVariantEncoder` (`FlutterImageCompressEncoder`).
- [x] Preserved `ORIGINAL` byte-for-byte (actual format, extension, hash); never re-encodes or overwrites originals.
- [x] Generated `LOW`, `REGULAR`, and thumbnail JPEG derivatives with `stripLocationMetadata = true` (`keepExif: false` by default).
- [x] Handled RAW (`.dng`, `.cr2`, `.nef`, etc.) & unsupported formats with `unsupportedPreview`, and videos with `skippedVideo` (no MVP video transcoding).
- [x] Added `importWithVariants`, `attachGeneratedVariant`, and guarded `replaceLocalVariant` to `LocalMediaRepository`.
- [x] Built `QualitySelectionSheet` presenting `Low — Save storage`, `Regular — Balanced quality`, `Original — Highest available quality`, size labels, peer/local availability, progress bar, and local removal.
- [x] Added `variantGenerationServiceProvider` and `test/foundations/phase2_quality_variants_test.dart`.
- [ ] **Verification pending:** Flutter 3.50.2 SDK not yet in `PATH`.

## Phase 3 — Identity & Friendships (Client + Cloudflare Backend) [IMPLEMENTED]
**Dependencies:** Phase 0 (can run parallel to Phase 2 after Phase 1 shell)
- [x] Re-enabled `INTERNET` and `ACCESS_NETWORK_STATE` in Android `main/` and `release/` manifests; updated `.github/workflows/ci.yml` to enforce no R2/central media storage instead of banning HTTP.
- [x] Scaffolded `backend/` Cloudflare Workers + D1 (`wrangler.toml`, `db/schema.sql`, `db/migrations/0001_initial.sql`, `package.json`, `tsconfig.json`). No R2 bucket bindings.
- [x] Implemented Web Crypto security helpers (`PBKDF2-SHA256`, SHA-256 token hashing, CSPRNG tokens/friend codes, constant-time compare, canonical pair ordering).
- [x] Implemented auth routes (`/v1/auth/register`, `/login`, `/logout`, `/me`, `/v1/devices/heartbeat`) and friendship routes (`/v1/friends`, `/lookup`, `/invites`, `/invites/redeem`, `/requests`, `/accept`, `/reject`, `/block`, `DELETE /v1/friends/:id`).
- [x] Implemented Flutter `KiokuApiConfig`, `KiokuApiClient` (using `dart:io` `HttpClient` + `FlutterSecureStorage` session token), `FriendsRepository`, `FriendsApiClient`, and `FriendsScreen` routed at `/friends`.
- [x] Backend tests passed: `node --test tests/core_logic.test.mjs` (5/5 passed on Node v22.24.0).
- [ ] **Remaining verification:** Deploy D1/Worker with live credentials for two-account end-to-end test; add client QR-code scanner/generator UI; run Flutter analyzer/tests once Flutter SDK is on `PATH`.

## Phase 4 — WebRTC Proof of Concept [PROTOCOL & SIGNALLING IMPLEMENTED — DEVICE TEST PENDING]
**Dependencies:** Phase 3
- [x] Implemented `SignallingRoom` Durable Object (`backend/src/durable_objects/SignallingRoom.ts`), `validateSignallingMessage` (`<= 64 KB`, SDP/ICE/ping only, binary rejected), and authenticated `/v1/signalling/ws` route enforcing library membership and accepted friendship checks.
- [x] Enabled Durable Object binding & migration in `backend/wrangler.toml` (still zero R2 buckets).
- [x] Backend tests passed: `npm test` in `backend/` (8/8 passed on Node v22.24.0).
- [x] Implemented transport-agnostic `PeerConnectionService` / `PeerDataChannel` interfaces, `WebRtcConfig` (STUN-only MVP, honest failure diagnostics), `SignallingClient` (`dart:io` `WebSocket`), and race-free `ChunkedTransferEngine` (backpressure, chunk-offset resume, SHA-256 verification, atomic rename, duplicate prevention).
- [x] Added `test/foundations/phase4_p2p_transfer_test.dart`.
- [ ] **Remaining verification (required before production):** Wire `flutter_webrtc` native adapter once `flutter pub get` is available, deploy `SignallingRoom` DO, and run the **physical two-Android-device transfer test across separate networks** (not emulator-only).

## Phase 5 — Shared Libraries & Append-Only Sync [IMPLEMENTED]
**Dependencies:** Phase 2, Phase 3
- [x] Implemented `backend/src/security/permissions.ts` (`OWNER`/`EDITOR`/`VIEWER` RBAC, deterministic tie-breaker).
- [x] Implemented `backend/src/routes/libraries.ts` (create, list, detail, invite accepted friends only, accept/decline, role updates, member removal clearing `wrapped_library_key`, epoch key rotation for active members only).
- [x] Implemented `backend/src/routes/sync.ts` (idempotent append-only `/ops` push/pull + `/media` metadata/variant manifests, zero media bytes).
- [x] Backend tests passed: `npm test` in `backend/` (10/10 passed on Node v22.24.0).
- [x] Implemented Flutter `SyncRepository` / `LocalSyncRepositoryImpl` (idempotent append-only log, unsynced queue, deterministic conflict tie-breaker), `LibrariesScreen` routed at `/libraries`, and `test/foundations/phase5_sync_operations_test.dart`.
- [ ] **Remaining verification:** Multi-account live D1 collaboration test & Flutter SDK test run.

## Phase 6 — Hybrid Replication Engine [IMPLEMENTED]
**Dependencies:** Phase 4, Phase 5
- [x] Implemented `backend/src/routes/replicas.ts` (authenticated device-scoped replica reporting & lookup with `last_seen_at`) and `backend/src/security/replication.ts`.
- [x] Backend tests passed: `npm test` in `backend/` (11/11 passed on Node v22.24.0).
- [x] Implemented `PeerSelectionStrategy` (excludes unverified peers, prefers reachable peers even when original uploader is offline, derives honest availability labels).
- [x] Implemented `TransferRepository` / `LocalTransferRepositoryImpl` enforcing `verifiedAvailable == true` before marking any variant `AVAILABLE`.
- [x] Implemented future-ready `EntitlementService` abstraction (`MvpEntitlementService`).
- [x] Built `DownloadsScreen` routed at `/downloads` and linked from `ProfileScreen`.
- [x] Added `test/foundations/phase6_replication_engine_test.dart`.
- [ ] **Remaining verification:** Multi-device physical replication testing & Flutter SDK test run.

## Phase 7 — Security Hardening [IMPLEMENTED — PRE-RELEASE AUDITS PENDING]
**Dependencies:** Phase 6
- [x] Added `EncryptionService`, `MemberKeySealer`, and `SodiumLibraryEncryptionService` (`flutter_mobile/lib/core/security/library_encryption_service.dart`).
- [x] Authored `SECURITY.md` with key hierarchy diagram, Cloudflare trust boundary, revocation limitations, metadata privacy rules, and threat model matrix.
- [x] Added automated backend security audit test (`backend/tests/security_audit.test.mjs`) verifying zero R2 bindings, no hardcoded secrets, and no stack leaks.
- [x] Backend tests passed: `npm test` in `backend/` (13/13 passed on Node v22.24.0).
- [ ] **Pre-release remaining:** Bind verified `crypto_box_seal` `MemberKeySealer` implementation once `sodium` API is checked with Flutter SDK; execute live Cloudflare `401`/`403`/`410` integration tests.

## Phase 8 — Product Refinement & Beta [DOCS & STATUS COMPLETE — DEVICE MATRIX PENDING]
**Dependencies:** Phase 7
- [x] Created `TESTING.md` honestly distinguishing executed backend tests (13/13 passed) from pending Flutter SDK tests, live Cloudflare deployment tests, and mandatory physical Android device tests.
- [x] Rewrote `README.md` to reflect the hybrid local-first P2P shared memories architecture, setup instructions, and honest Cloudflare free-tier / STUN limitations.
- [x] Updated `CHANGELOG.md`.
- [ ] **Mandatory before production release:** Complete Flutter `analyze`/`test`, bind `flutter_webrtc` & `MemberKeySealer`, deploy Worker + D1 + DO, and execute the physical two-Android-device test matrix in `TESTING.md`.
