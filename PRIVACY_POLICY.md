# Kioku Privacy Policy (Draft — For Legal Review)

> **Legal Review Notice:** This draft is provided for your review before publishing to Google Play or Apple App Store. Confirm jurisdiction-specific contact details and governing law before publication.

**Effective Date:** _[Insert Launch Date]_  
**App Name:** Kioku (`io.github.anjishnughosh72501.kioku`)

## 1. Overview
Kioku is an offline, on-device encrypted photo and video diary. Kioku has **no accounts, no cloud servers, no analytics, no advertising SDKs, and no network calls**.

## 2. Data We Collect or Transmit
**None.** Kioku does not collect, transmit, sell, or share any personal data, usage telemetry, crash reports, device identifiers, or media with the developer or any third party.

## 3. Data Stored Locally on Your Device
All data you create in Kioku remains exclusively on your device:
- **Photos, Videos, Captions, Stories, Album Names, and Dates:** Encrypted on-device using libsodium (`XChaCha20-Poly1305` / `crypto_secretstream`) under a random 256-bit vault key.
- **Encryption Keys & App Lock PIN:** Stored in your device's hardware-backed secure storage (Android Keystore / EncryptedSharedPreferences; iOS Keychain with `first_unlock_this_device`). PINs are hashed with Argon2id.
- **Encrypted Backups (`.kiokubak`):** Created only when you explicitly export a backup to a folder you choose. Backups are encrypted using a key derived from your 24-word BIP-39 recovery phrase.
- **iOS/Android Cloud Backup Exclusion:** Android `allowBackup` is disabled and iOS `Documents/Kioku` is marked excluded from iCloud/iTunes device backups.

## 4. Device Permissions
- **Photos / Media Library & Camera / Microphone:** Used only when you choose to import or capture photos and videos into your encrypted vault. Temporary picker copies in app cache are deleted after encryption.
- **Biometrics (Face ID / Touch ID / Android BiometricPrompt):** Optional, used only locally to unlock the App Lock screen.

## 5. Data Deletion
You can delete individual entries, albums, or use **Settings → Delete All Data** to permanently erase all local entries, albums, media files, caches, settings, and encryption keys from your device.

## 6. Contact
_[Insert Developer Contact Email / Support URL]_
