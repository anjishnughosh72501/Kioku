# Kioku Repository Audit (Phase 0)

**Date:** 2026-12-30  
**Target:** Transform Kioku from a local-only encrypted diary (`v2.0.0+2`) into a local-first, peer-to-peer shared memories application with Cloudflare coordination/signalling and zero central media storage.

---

## 1. Executive Summary

The repository currently houses a **single-user, offline-only encrypted photo/video diary** in `flutter_mobile/`. A previous "diary-overhaul" refactor (`PLAN.md`) intentionally stripped all networking, accounts, friends, sharing, and backend code, and added `tools:node="remove"` on `android.permission.INTERNET` in release Android builds as well as a CI check banning network dependencies (`http`, `dio`, etc.).

The `backend/` directory contains only legacy artifacts (`.env`, `retro.db`) with no source code, and `backend-worker/` contains only `.wrangler/` cache/state directories with no Worker source code or `wrangler.toml`.

## 2. Current Repository Structure

```text
Kioku/
├── .github/workflows/ci.yml         # Flutter analyze, test, secret scan, offline-invariant check, release AAB
├── assets/kiokulogo.jpg
├── backend/                         # Legacy artifacts only (.env, retro.db) — no source code
├── backend-worker/                  # Empty .wrangler cache/state only — no Worker code
├── docs/STORE_LISTING_AND_DATA_SAFETY.md
├── flutter_mobile/                  # Active Flutter app (v2.0.0+2, Dart ^3.14.2)
│   ├── android/                     # Android config (release manifest strips INTERNET permission)
│   ├── ios/                         # iOS config (PrivacyInfo.xcprivacy, SceneDelegate cover)
│   ├── lib/
│   │   ├── app_router.dart          # GoRouter (splash, onboarding, recovery, feed, albums, flashbacks, profile, viewers)
│   │   ├── main.dart                # Bootstrap, error reporting, cache sweep, AppLockGate
│   │   ├── core/
│   │   │   ├── crypto/              # CryptoCore (libsodium), EncryptedEnvelopeV2, KeyStore, RecoveryService
│   │   │   ├── database/            # Drift AppDatabase v2 (Albums, Entries, AppSettings)
│   │   │   ├── models/              # Album, DiaryEntry, EntryCursor, EntryDetails, ImportProgress, Memory
│   │   │   ├── providers.dart       # Riverpod providers & keyset pagination
│   │   │   ├── repositories/        # EntryRepository & EntryRepositoryImpl
│   │   │   ├── services/            # AppLockService, BackupService (.kiokubak), ErrorReporter, LocalSettingsService, TempCacheService, WipeService
│   │   │   ├── theme/               # Coffee Light & Forest Dark themes, typography, colors
│   │   │   └── utils/               # LruCache, retry, secure_delete, kioku_log
│   │   ├── features/                # auth, feed, albums, flashbacks, upload, media_viewer, profile
│   │   └── shared/                  # design_system & reusable widgets (ClayCard, DiaryThumb, HankoStamp, WashiTape, KiokuShell)
│   └── test/                        # 25 test files (crypto, foundations, integration, providers, quality, widgets)
├── releases/README.md
├── PLAN.md                          # Completed local-only diary overhaul plan
├── README.md
└── start.py                         # Local dev/build runner (Windows/POSIX)
```

## 3. What Currently Works (Observed in Code)

1. **Local Cryptography (`lib/core/crypto/`)**:
   - `CryptoCore`: `libsodium` (`sodium: ^3.4.4`) initialization across Android, iOS, macOS, Linux, and Windows; 256-bit key generation; `crypto_secretbox_easy` key wrapping and text encryption; `crypto_secretstream` (`XChaCha20-Poly1305`) streaming encryption/decryption; `Argon2id` PIN hashing.
   - `EncryptedEnvelopeV2`: Atomic temp-file write + rename with 4-byte magic (`KIO\x02`), wrapped per-file key, 24-byte nonce, and length-prefixed `secretstream` chunks.
   - `KeyStore`: Device-key + 24-word BIP-39 recovery-key wrapping of the `vaultKey`, stored via `flutter_secure_storage`.
2. **Local Persistence (`lib/core/database/database.dart`)**:
   - Drift SQLite (`schemaVersion = 2`) with `Albums`, `Entries`, and `AppSettings`, foreign key cascade, encrypted metadata columns (`nameEnc`, `fileNameEnc`, `diaryDateEnc`, `capturedAtEnc`, `captionEnc`, `storyEnc`), and effective-date indexes.
3. **Local Media & UI (`lib/features/`, `lib/shared/`)**:
   - App-private storage under `<Documents>/Kioku`, video temp-cache sweep (`kioku_video_cache`), `TempCacheService`, `WipeService`.
   - Onboarding, 24-word recovery setup/reveal, PIN/biometric `AppLockGate`, paginated feed, albums, flashbacks, photo/video viewers, bulk import, and `.kiokubak` streamed encrypted backup/restore.
   - Warm Japanese stationery UI (`Coffee Light` / `Forest Dark`, `ClayCard`, `WashiTape`, `HankoStamp`, `FloatingBottomDock`, `DiaryThumb` with byte-budgeted LRU cache).

## 4. What Is Broken or Missing for Kioku P2P

1. **No Accounts, Identity, or Friends**: Zero user registration, authentication, device identity, friend codes, QR invitations, friend requests, or blocking.
2. **No Shared Libraries or Sync**: `Albums` and `Entries` are single-device only. No library roles (`OWNER`, `EDITOR`, `VIEWER`), no append-only operation log, no tombstones.
3. **No Quality Variant System**: Only a single encrypted media file (`mediaPath`) and a single thumbnail (`thumbPath`) exist per entry. No `LOW` / `REGULAR` / `ORIGINAL` variant records, no content hashes (`BLAKE2b`/`SHA-256`), no EXIF GPS stripping for derivatives, no variant upgrade/downgrade/local-removal lifecycle.
4. **No Distributed Replication Engine**: No `local_media_files`, `replica_status`, `transfer_jobs`, or `download_preferences` tables; no peer selection or variant availability tracking.
5. **No Peer-to-Peer Networking**: `flutter_webrtc` is not in `pubspec.yaml`. No WebRTC DataChannels, chunked P2P transfer, backpressure, resume, or STUN/signalling client.
6. **No Backend / Signalling**: `backend/` and `backend-worker/` have no runnable code. No Cloudflare Workers, D1 schema/migrations, or Durable Objects for WebRTC signalling.
7. **Network Blocked by Manifest & CI**: `flutter_mobile/android/app/src/release/AndroidManifest.xml` strips `android.permission.INTERNET`, and `.github/workflows/ci.yml` fails if `http` or `dio` are added.
8. **Per-Library Encryption & Key Rotation Missing**: `KeyStore` only manages a single local `vaultKey` (though legacy `_kCollectionKeyPrefix` constants exist). No user/device asymmetric identity keys (`crypto_box`), per-library key wrapping, or member-removal key rotation.
9. **Local Environment Verification Gap**: On the current Windows machine (`Anjishnu`), `flutter` is not in `PATH` (and `flutter_mobile/android/local.properties` points to `C:\A folder\Code Projects\Scrollit\flutter` and `C:\Users\Rick\AppData\Local\Android\sdk`). Static analysis and tests could not be executed in this session until Flutter SDK is configured on `PATH`.

## 5. What Can Be Reused vs. Removed / Refactored

### Reuse
- `CryptoCore`, `EncryptedEnvelopeV2`, `RecoveryService`, `AppLockService`, `TempCacheService`, `WipeService`, `ByteBudgetLruCache`, `ErrorReporter`, `LocalSettingsService`.
- Design system & shared widgets (`AppTheme`, `AppColors`, `AppTypography`, `ClayCard`, `DiaryThumb`, `KiokuShell`, `FloatingBottomDock`, `KiokuDialog`, `KiokuBottomSheet`, `KiokuSnackBar`, `KiokuEmptyState`).
- Existing `PhotoViewerScreen`, `VideoPlayerScreen`, `OnboardingScreen`, `RecoverySetupScreen`, `AppLockScreen`, `BackupService` (adapted for v3 schema).

### Remove / Refactor
- Remove `tools:node="remove"` on `android.permission.INTERNET` in `release/AndroidManifest.xml` (and add `INTERNET` / `ACCESS_NETWORK_STATE` in `main/AndroidManifest.xml`).
- Remove the `offline invariant` grep check from `.github/workflows/ci.yml` (replace with a check ensuring no media-upload endpoints or central media storage).
- Remove stale `backend/retro.db` and `backend/.env` after verifying nothing references them; clean up `backend-worker/.wrangler` cache when scaffolding the new `backend/` Cloudflare Workers + D1 + Durable Objects project.
- Refactor `flutter_mobile/lib/core/providers.dart` and `EntryRepository` into clean feature-first repositories (`LocalMediaRepository`, `VariantGenerationService`, `LibraryRepository`, `SyncRepository`, `TransferRepository`, `PeerConnectionService`, `EncryptionService`).
- Refactor `KiokuShell` / `app_router.dart` navigation to support **Home**, **Friends**, **Libraries** (plus Upload/Capture), **Downloads** / **Storage**, and **Settings** (while keeping Flashbacks accessible).
