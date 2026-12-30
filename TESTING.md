# Kioku Testing Matrix & Verification Status

> **Honesty Rule:** Kioku must NOT be declared production-ready until real-device WebRTC networking, recovery, security, and replication checks pass on physical hardware.

---

## 1. Automated Tests — Executed & Passed

### Backend (`backend/` — Node `v22.24.0`, `npm test`)
Last run: **13 passed, 0 failed**

| Test File | Coverage | Status |
|---|---|---|
| `tests/core_logic.test.mjs` | Friend-code generation/normalization, PBKDF2-SHA256 hashing/verification, CSPRNG tokens + SHA-256 + constant-time compare, canonical unordered pair ordering, expiry checks | **PASSED (5/5)** |
| `tests/signalling.test.mjs` | Allowed SDP/ICE/ping validation, `<= 64 KB` ceiling rejecting media-relay attempts, disallowed message types, missing target, invalid JSON | **PASSED (3/3)** |
| `tests/libraries_permissions.test.mjs` | `OWNER`/`EDITOR`/`VIEWER` RBAC, sync op allowlist, deterministic `(createdAt, opId)` tie-breaker | **PASSED (2/2)** |
| `tests/replication.test.mjs` | Peer selection excluding unavailable peers, preferring reachable peers over offline uploaders | **PASSED (1/1)** |
| `tests/security_audit.test.mjs` | Zero `[[r2_buckets]]` in `wrangler.toml`, no hardcoded secrets or stack leaks in `src/` | **PASSED (2/2)** |

---

## 2. Automated Tests — Written, Pending Local Flutter SDK

> **Environment blocker:** `flutter` / `dart` SDK (`3.50.2`) is not currently in `PATH` on this Windows machine. Run `cd flutter_mobile && flutter analyze --no-fatal-infos && flutter test` once installed.

| Test File | Coverage | Status |
|---|---|---|
| `test/foundations/phase1_local_first_foundation_test.dart` | `LocalStoragePaths` separation, path-traversal guard, temp sweep, idempotent personal library, SHA-256 dedup, reference-safe local removal, missing-file error handling, `ALWAYS_ASK` default policy, disk storage breakdown | **NOT YET EXECUTED** |
| `test/foundations/phase2_quality_variants_test.dart` | EXIF/GPS strip defaults, byte-for-byte `ORIGINAL` preservation (`.heic`), independent `LOW`/`REGULAR`/`ORIGINAL` hashes & sizes, failure isolation, RAW/unsupported/video handling, guarded `replaceLocalVariant` | **NOT YET EXECUTED** |
| `test/foundations/phase4_p2p_transfer_test.dart` | Loopback chunked transfer, SHA-256 verification, atomic rename, chunk-offset resume from `.part` file, corrupted-chunk rejection | **NOT YET EXECUTED** |
| `test/foundations/phase5_sync_operations_test.dart` | Idempotent append-only `sync_operations` replay, unsynced queue tracking, deterministic conflict resolution | **NOT YET EXECUTED** |
| `test/foundations/phase6_replication_engine_test.dart` | Variant-level replication matrix (uploader offline, Member B holds `LOW`, Member C holds `REGULAR`, Member D holds none), unverified `AVAILABLE` rejection, `MvpEntitlementService` | **NOT YET EXECUTED** |
| Existing 25 test files (`test/crypto/`, `test/foundations/`, `test/widgets/`, `test/integration/`, `test/quality/`) | Prior vault/UI/crypto suite | **NOT YET EXECUTED IN THIS SESSION** |

---

## 3. Live Backend & Integration Tests — Pending

- [ ] Provision Cloudflare D1 database (`wrangler d1 create kioku-metadata`) and apply `db/migrations/0001_initial.sql`.
- [ ] Deploy Worker + `SignallingRoom` Durable Object (`wrangler deploy`).
- [ ] End-to-end two-account test: register → login → friend code lookup → send/accept request → duplicate rejected → block enforced.
- [ ] Multi-account library collaboration test: create → invite accepted friend → accept → `VIEWER` write rejected (`403`) → remove member → verify `403` on ops/replicas/signalling + key rotation skips removed member.
- [ ] Expired/reused friend invitation returns `410`.

---

## 4. Physical Android Device Matrix — Pending (Mandatory Before Production)

- [ ] Wire `flutter_webrtc` native adapter implementing `PeerConnectionService` / `PeerDataChannel`.
- [ ] Two physical Android devices on **separate internet connections** (direct STUN transfer + verify bytes bypass Cloudflare).
- [ ] Two physical Android devices on the **same Wi-Fi network**.
- [ ] **Wi-Fi to mobile-data** transfer (document symmetric-NAT failure diagnostic if STUN fails).
- [ ] **Interrupted transfer** and resume from last full chunk offset.
- [ ] **App restart** during a pending transfer.
- [ ] **Storage nearly full** handling.
- [ ] **Original uploader offline** while Member B supplies a `LOW` variant to Member C.
- [ ] Remove local variant on Member B without deleting logical media item in shared library.
