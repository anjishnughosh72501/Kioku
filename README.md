<div align="center">

<img src="assets/kiokulogo.jpg" width="170" alt="Kioku Logo" style="border-radius: 36px; box-shadow: 0 10px 30px rgba(0,0,0,0.15);"/>

# Kioku · 記憶

### *Your private, offline, on-device encrypted photo and video diary.*

*A warm, local-only memory scrapbook with Japanese stationery aesthetics.*

<br>

[![Flutter](https://img.shields.io/badge/Flutter-3.50.2-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.14.2-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![E2EE](https://img.shields.io/badge/Security-libsodium-2e7d32?style=for-the-badge&logo=shield)](https://libsodium.gitbook.io/)
[![Riverpod](https://img.shields.io/badge/Riverpod-2.6-7F52FF?style=for-the-badge)](https://riverpod.dev)
[![License](https://img.shields.io/badge/License-MIT-amber?style=for-the-badge)](LICENSE)

</div>

---

## ✨ Why Kioku?

Most photo apps are built around cloud accounts, feeds, and third-party servers.

**Kioku** is an **offline, local-only encrypted diary** stored directly on your device:

- **Offline & Local-Only**: No user accounts, no remote servers, no cloud sync, no analytics, and no ads. Release Android builds explicitly strip `android.permission.INTERNET`, and font fetching is disabled at runtime (`Inter` is bundled in app assets).
- **On-Device Encryption with libsodium**: Photos, videos, thumbnails, captions, stories, album titles, file names, and entry dates are encrypted on-device using `libsodium` (`crypto_secretstream` with `XChaCha20-Poly1305` for media streams and `crypto_secretbox` for metadata/text).
- **Japanese Stationery Aesthetic**: Warm cream papers, washi tapes, hanko stamps, and soft claymorphic cards in both **Coffee Light** and **Forest Dark** themes.

---

## 🌿 Features

### 🌸 Stationery UI & Themes
- **Coffee Light & Forest Dark**: Tactile claymorphic cards, washi tape accents, and hanko stamps, tested for contrast and up to `2.5x` accessibility text scaling.
- **Feed, Albums & Flashbacks**: Paginated chronological feed (`EntryCursor`), album organization (create, rename, delete, set cover), and **On This Day**, **Last Month**, and **Recent** flashbacks.
- **Media Capture & Bulk Import**: Add photos or videos from your library or camera (with Android `retrieveLostData` recovery), bulk import multiple items, and edit dates, captions, and stories either inline or via **Fill in Details**.

### 🛡️ Cryptographic Design, App Lock & Privacy
- **Key Hierarchy v2**: A random 256-bit `vaultKey` is wrapped separately by:
  1. A `deviceKey` stored in platform secure storage (`EncryptedSharedPreferences` / Android Keystore, and iOS Keychain with `first_unlock_this_device`), and
  2. A `recoveryKey` derived from your 24-word BIP-39 recovery phrase.
- **libsodium Primitives**:
  - `crypto_secretstream` (`XChaCha20-Poly1305`) for atomic, chunked streaming encryption of photos, videos, and thumbnails (`EncryptedEnvelopeV2`).
  - `crypto_secretbox` (`XSalsa20-Poly1305`) for encrypted database columns (`Albums.nameEnc`, `Entries.fileNameEnc`, `Entries.diaryDateEnc`, `Entries.capturedAtEnc`, `captionEnc`, `storyEnc`).
  - `crypto_pwhash` (`Argon2id`) + constant-time comparison for 4–6 digit PINs, with persistent lockout state in secure storage and optional biometric unlock (`local_auth`).
- **Recovery Phrase Flow**: Setup confirmation step during onboarding and an authenticated reveal screen in Settings.
- **Screen & Cache Hardening**:
  - `FLAG_SECURE` on Android and blur overlay on iOS `SceneDelegate` to hide diary contents in the app switcher.
  - iOS `Documents/Kioku` is excluded from iCloud/iTunes device backups.
  - Decrypted video playback uses a private `kioku_video_cache` directory deleted on close, on lock, and at startup; picker/camera temp copies are deleted after encryption and swept on startup.
  - **Delete All Data** in Settings permanently erases all local entries, albums, media files, caches, settings, and cryptographic keys.

### 💾 Encrypted Backup & Restore
- **Streamed `.kiokubak` Archives**: Export all albums, entries, and media into a single versioned, authenticated, streamed file via the system file picker, with progress and cancellation.
- **Cross-Device Recovery**: Backups are keyed from your 24-word BIP-39 recovery phrase (`BLAKE2b` keyed hash + random salt + `crypto_secretstream`) and can be restored from **Onboarding** or **Settings → Backup & Restore**.
- **Atomic Two-Phase Import**: Archives are fully authenticated, validated (including strict path-traversal rejection), and staged before any live vault data is replaced.

---

## 📂 Project Structure

```text
Kioku/
├── .github/workflows/ci.yml         # Analyze, test, secret/dependency scan, release AAB
├── docs/
│   └── STORE_LISTING_AND_DATA_SAFETY.md
├── flutter_mobile/                  # Flutter Android & iOS client (io.github.anjishnughosh72501.kioku)
│   ├── android/                     # Android config (targetSdk 36, FLAG_SECURE, release manifest)
│   ├── ios/                         # iOS config (PrivacyInfo.xcprivacy, SceneDelegate cover)
│   ├── assets/fonts/                # Bundled Inter variable font
│   ├── lib/
│   │   ├── core/                    # Crypto, Drift DB (v2), models, repositories, services
│   │   ├── features/                # Auth, feed, albums, flashbacks, upload, media_viewer, profile
│   │   ├── shared/                  # Design system & reusable widgets
│   │   ├── app_router.dart          # GoRouter navigation
│   │   └── main.dart                # App bootstrap
│   └── test/                        # Unit, widget, foundation, integration & quality tests
├── releases/                        # Release notes and tester notices
├── PRIVACY_POLICY.md                # Draft privacy policy
├── TERMS_OF_SERVICE.md              # Terms of Service
├── start.py                         # Local development helper
└── LICENSE                          # MIT License
```

---

## 🚀 Getting Started

### Prerequisites

- **Flutter SDK**: `3.50.2` (Dart `3.14.2`)
- **Android SDK / Xcode** (for mobile builds; release Android builds require `android/key.properties` or CI signing secrets)
- **libsodium** (for running crypto tests on desktop hosts: `libsodium-dev` on Ubuntu/Debian, `brew install libsodium` on macOS, or `libsodium.dll` on Windows)

### Running Tests & Analysis

```bash
cd flutter_mobile

# Install dependencies
flutter pub get

# Run static analysis
flutter analyze --no-fatal-infos

# Run unit, widget, integration, and quality tests
flutter test
```

### Running the App (Debug)

```bash
cd flutter_mobile
flutter run
```

See [releases/README.md](releases/README.md) for release distribution status and tester notices, and [docs/STORE_LISTING_AND_DATA_SAFETY.md](docs/STORE_LISTING_AND_DATA_SAFETY.md) for release signing and store submission steps.
