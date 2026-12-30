# Kioku Security & Threat Model

## 1. Core Privacy Principle

**Kioku does not centrally store users' photographs or videos.**  
All media bytes are encrypted on-device before leaving the uploader's device and transferred directly between member devices over WebRTC DataChannels.

---

## 2. Key Hierarchy

```mermaid
flowchart TD
    DeviceKey["Device Key (Keystore / Keychain)"] --> VaultKey["Vault Key (256-bit random)"]
    RecoveryPhrase["24-word BIP-39 Recovery Phrase"] --> RecoveryKey["Recovery Key"]
    RecoveryKey --> VaultKey
    VaultKey --> LocalDB["Encrypted Local Metadata (secretbox)"]
    VaultKey --> LibraryKeyWrap["Wrapped Per-Library Key (epoch N)"]
    LibraryKeyWrap --> LibraryKey["Library Key (256-bit random)"]
    LibraryKey --> FileKeyWrap["Per-File Wrapped Key (EncryptedEnvelopeV2)"]
    FileKeyWrap --> MediaStream["Media File Stream (XChaCha20-Poly1305)"]
```

- **At-rest local encryption**: `libsodium` `crypto_secretstream` (`XChaCha20-Poly1305`) via `EncryptedEnvelopeV2` (`KIO\x02` magic, 24-byte nonce, length-prefixed chunks) for media files; `crypto_secretbox` (`XSalsa20-Poly1305`) for sensitive SQLite columns and wrapped keys.
- **App Lock**: `Argon2id` (`crypto_pwhash_str`) + constant-time comparison + persistent lockout state in secure storage + optional biometrics (`local_auth`).
- **Backend Authentication & Tokens**:
  - Passwords hashed with Web Crypto `PBKDF2-SHA256` (100,000 iterations, random 16-byte salt) and verified with constant-time equality.
  - Session tokens and single-use friend invitation tokens (24h TTL) are stored only as SHA-256 hashes in Cloudflare D1.
  - Client session tokens are stored in `FlutterSecureStorage` (never plaintext SQLite `AppSettings`).

---

## 3. Cloudflare Trust Boundary

| Cloudflare **CAN** See | Cloudflare **NEVER** Sees |
|---|---|
| User handles, display names, friend codes, public keys | Original or compressed photos/videos |
| Friendship graph & block state | Video files or thumbnails |
| Library IDs, member roles, key epochs | Plaintext encryption keys |
| Media/variant manifests (IDs, hashes, sizes, MIME) | Plaintext captions, stories, or EXIF GPS |
| Device `last_seen_at` & replica availability flags | Decrypted WebRTC DataChannel payload |
| Ephemeral SDP/ICE signalling messages (`<= 64 KB`) | Binary media chunks over signalling |

Enforced automatically by:
- CI check rejecting `[[r2_buckets]]` in `backend/wrangler.toml`.
- `validateSignallingMessage` rejecting non-SDP/ICE message types, binary frames, and payloads `> 64 KB`.

---

## 4. Access Revocation & Honest Limitations

When a library `OWNER` removes a member (`DELETE /v1/libraries/:id/members/:userId`):
1. The member's status is immediately set to `REMOVED` and their `wrapped_library_key` is cleared in D1.
2. Active membership checks immediately block them from `/v1/libraries/:id/ops`, `/v1/libraries/:id/replicas`, and `/v1/signalling/ws?room=lib_...`.
3. Key rotation (`POST /v1/libraries/:id/rotate-key`) increments `current_epoch` and distributes new wrapped keys **only** to `ACTIVE` members.

**Important Limitation (Be Transparent With Users):**  
Because Kioku uses local-first peer-to-peer storage, a removed member **may retain copies and decryption keys for files they already downloaded**. Kioku cannot remotely erase files on another person's device or guarantee they will never be redistributed.

---

## 5. Metadata Privacy

- **Original files**: Preserved byte-for-byte in app-private storage (encrypted at rest).
- **Generated derivatives (`LOW`, `REGULAR`, thumbnail)**: Strip EXIF/GPS location metadata by default (`keepExif: false` in `FlutterImageCompressEncoder`).
- **Public/API manifests**: Never include private EXIF fields or GPS coordinates.

---

## 6. Threat Model Summary

| Threat | Mitigation | Residual Risk |
|---|---|---|
| Cloudflare D1 breach | No media bytes, no plaintext keys, PBKDF2 passwords, SHA-256 hashed tokens | Social graph & manifest metadata exposure |
| Signalling abuse / media relay via DO | Auth + membership/friendship check, `<= 64 KB` cap, binary frames blocked | Metadata timing correlation |
| Corrupted or tampered P2P chunk | Per-chunk transfer + SHA-256 check + `EncryptedEnvelopeV2` Poly1305 MAC before atomic commit | Denial of service (retry required) |
| Stale/spoofed replica claim | `setReplicaStatus` forbids `AVAILABLE` without verification; receiver verifies hash before committing | Peer may advertise offline copy briefly |
| Removed member re-joining or pulling new keys | Server enforces `ACTIVE` status + epoch key rotation | Previously downloaded files remain with member |
| Device theft | `FLAG_SECURE`, iOS cover overlay, `Argon2id` App Lock, Keystore/Keychain wrapping | Unlocked compromised OS |

---

## 7. Pre-Release Security Verification Still Required

- Bind a verified `MemberKeySealer` implementation using `sodium: ^3.4.4`'s exact `crypto_box_seal` API once Flutter `3.50.2` is configured locally.
- Run live Cloudflare Workers integration tests for every `401`/`403`/`410` permission & expiry path.
- Run full `flutter test` crypto/keystore/envelope suites on desktop and physical Android devices.
