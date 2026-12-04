<div align="center">

<img src="assets/kiokulogo.jpg" width="170" alt="Kioku Logo" style="border-radius: 36px; box-shadow: 0 10px 30px rgba(0,0,0,0.15);"/>

# Kioku · 記憶

### *Your private, offline, on-device encrypted photo and video diary.*

*A warm, local-only memory scrapbook with Japanese stationery aesthetics.*

<br>

[![Flutter](https://img.shields.io/badge/Flutter-3.41.5-02569B?style=for-the-badge&logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.11.3-0175C2?style=for-the-badge&logo=dart&logoColor=white)](https://dart.dev)
[![E2EE](https://img.shields.io/badge/Security-libsodium-2e7d32?style=for-the-badge&logo=shield)](https://libsodium.gitbook.io/)
[![Riverpod](https://img.shields.io/badge/Riverpod-2.6-7F52FF?style=for-the-badge)](https://riverpod.dev)
[![License](https://img.shields.io/badge/License-MIT-amber?style=for-the-badge)](LICENSE)

</div>

---

## ✨ Why Kioku?

Most photo apps are built around cloud accounts, feeds, and third-party servers.

**Kioku** is an **offline, local-only encrypted diary** stored directly on your device:

- **Offline & Local-Only**: No user accounts, no remote servers, no cloud sync, no analytics, and no ads. Your diary stays on your phone.
- **On-Device Encryption with libsodium**: Photos, videos, thumbnails, captions, and stories are encrypted on-device using `libsodium` (`crypto_secretstream` with `XChaCha20-Poly1305` for media streams and `crypto_secretbox` for entry details).
- **Japanese Stationery Aesthetic**: Warm cream papers, washi tapes, hanko stamps, and soft claymorphic cards in both **Coffee Light** and **Forest Dark** themes.

> **Important Security Note (Current Status):**
> - Media payloads, thumbnails, captions, and stories are encrypted on-device.
> - Album titles, file names, entry dates, and media types are currently stored in the local SQLite database (`diary.db`) without database-level encryption.
> - Backup/export to an external encrypted archive is not yet implemented in this version. See `PLAN.md` for upcoming hardening phases.

---

## 🌿 Current Features

### 🌸 Stationery UI & Themes
- **Coffee Light & Forest Dark**: Tactile claymorphic cards, washi tape accents, and hanko stamps.
- **Feed, Albums & Flashbacks**: Browse chronological entries, organize memories into albums (create, rename, delete, set cover), and revisit memories via **On This Day**, **Last Month**, and **Recent** flashbacks.
- **Media Capture & Bulk Import**: Add photos or videos from your library or camera, import multiple items at once, and fill in dates, captions, and stories either inline or via the **Fill in Details** workflow.

### 🛡️ Cryptographic Design & App Lock
- **libsodium Primitives**:
  - `crypto_secretstream` (`XChaCha20-Poly1305`) for chunked streaming encryption of photos, videos, and thumbnails.
  - `crypto_secretbox` (`XSalsa20-Poly1305`) for entry captions and stories.
- **Key Storage**: Master key material is stored in platform secure storage (`flutter_secure_storage` using Android `EncryptedSharedPreferences` and iOS Keychain) and derived from a 24-word BIP-39 mnemonic phrase.
- **App Lock**: Local PIN lock with progressive brute-force lockout protection.

---

## 📂 Project Structure

```text
Kioku/
├── flutter_mobile/                  # Flutter mobile client
│   ├── android/                     # Android project configuration
│   ├── ios/                         # iOS project configuration
│   ├── lib/
│   │   ├── core/                    # Crypto, database (Drift), models, repositories, services
│   │   ├── features/                # Auth, feed, albums, flashbacks, upload, media_viewer, profile
│   │   ├── shared/                  # Design system & reusable widgets
│   │   ├── app_router.dart          # GoRouter navigation
│   │   └── main.dart                # App bootstrap
│   └── test/                        # Unit and widget tests
├── releases/                        # Release notes and tester notices
├── assets/                          # App logo
├── start.py                         # Local development & build helper
├── TERMS_OF_SERVICE.md              # Terms of Service
└── LICENSE                          # MIT License
```

---

## 🚀 Getting Started

### Prerequisites

- **Flutter SDK**: `3.41.5` (Dart `3.11.3`)
- **Android SDK / Xcode** (for mobile builds)
- **libsodium** (for running crypto unit tests on desktop hosts: `libsodium-dev` on Ubuntu/Debian, `brew install libsodium` on macOS, or `libsodium.dll` on Windows)

### Running Tests & Analysis

```bash
cd flutter_mobile

# Install dependencies
flutter pub get

# Run static analysis
flutter analyze --no-fatal-infos

# Run unit and widget tests
flutter test
```

### Running the App (Debug)

```bash
cd flutter_mobile
flutter run
```

See [releases/README.md](releases/README.md) for release distribution status and tester notices.
