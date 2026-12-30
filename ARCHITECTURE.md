# Kioku Architecture Specification

## 1. Core Architectural Principle

**Kioku does not centrally store users' photographs or videos.**  
All media bytes live exclusively on member devices in app-private storage. Cloudflare Workers, D1, and Durable Objects handle only authentication, friendships, library metadata/manifests, append-only sync operations, variant replica availability, and ephemeral WebRTC signalling.

---

## 2. Target Folder Structure

### Mobile Client (`flutter_mobile/lib/`)

```text
lib/
  app/
    app.dart                     # KiokuApp root widget & theme wiring
    router/
      app_router.dart            # GoRouter configuration & auth/lock guards
    theme/                       # Coffee Light & Forest Dark themes, typography, colors
    configuration/
      app_config.dart            # API base URL, STUN servers, compression profiles

  core/
    database/
      database.dart              # Drift AppDatabase (v3+) & migrations
      database.g.dart
    errors/
      app_exceptions.dart        # Typed domain/network/crypto/transfer exceptions
    networking/
      api_client.dart            # Authenticated HTTP client for Cloudflare Workers
      signalling_client.dart     # WebSocket / polling client for Durable Object signalling
    storage/
      local_storage_paths.dart   # App-private directories (originals, regular, low, thumbs, tmp_transfers)
      secure_storage.dart        # ISecureStorageProvider wrapper
    security/
      crypto_core.dart           # libsodium primitives (secretbox, secretstream, box, generichash, pwhash)
      encrypted_envelope.dart    # EncryptedEnvelopeV2 streaming format
      key_store.dart             # Device key, identity keys, vault key, per-library keys
      encryption_service.dart    # EncryptionService interface & implementation
      recovery_service.dart      # 24-word BIP-39 recovery
    utilities/
      lru_cache.dart
      retry.dart
      secure_delete.dart
      kioku_log.dart             # Redacted structured logger

  features/
    authentication/
      data/
      domain/
      presentation/              # Splash, Onboarding, AppLock, Recovery screens
    friends/
      data/
      domain/
      presentation/              # Friends list, friend code search, QR invite, requests, block list
    libraries/
      data/                      # LibraryRepository implementation
      domain/                    # Library, Member, Role, Entitlement models & interfaces
      presentation/              # Libraries list, Library detail, Members, Album view
    media/
      data/                      # LocalMediaRepository implementation
      domain/                    # MediaItem, LocalMediaFile, MediaRepository interface
      presentation/              # Home feed, Capture/Import, PhotoViewer, VideoPlayer, Flashbacks
    variants/
      data/                      # VariantGenerationService (resize, compress, EXIF strip, BLAKE2b hash)
      domain/                    # MediaVariant, QualityProfile (low/regular/original), CompressionProfile
      presentation/              # Quality selection sheet, variant status badges
    transfers/
      data/                      # PeerConnectionService (flutter_webrtc), TransferRepository (chunked P2P)
      domain/                    # TransferJob, TransferState, PeerSelectionStrategy
      presentation/
    synchronization/
      data/                      # SyncRepository (append-only operation log, replica heartbeat)
      domain/                    # SyncOperation, ConflictResolver
      presentation/
    downloads/
      data/
      domain/                    # DownloadPreference, StorageSummary
      presentation/              # Downloads queue screen, Storage Manager screen
    settings/
      data/                      # AppLockService, BackupService, WipeService, EntitlementService
      domain/
      presentation/              # Settings & Profile, Encryption & Privacy info, Future Entitlements

  shared/
    design_system/
    widgets/
    models/
    services/
```

### Backend (`backend/`)

```text
backend/
  wrangler.toml                  # Cloudflare Workers, D1 binding, Durable Object binding
  package.json
  tsconfig.json
  src/
    index.ts                     # Worker router (Hono or lightweight router)
    middleware/
      auth.ts                    # JWT/session token verification
      permissions.ts             # Server-side friendship & library role enforcement
    routes/
      auth.ts                    # Register, login, device registration, public key upload
      friends.ts                 # Friend codes, requests, accept/reject, remove, block
      libraries.ts               # Create library, invites, members, roles, key-wrap envelopes
      sync.ts                    # Append-only operation log push/pull
      replicas.ts                # Variant replica availability reporting & peer lookup
      signalling.ts              # Upgrade to Durable Object WebSocket for SDP/ICE
    durable_objects/
      SignallingRoom.ts          # Ephemeral per-user/per-library WebRTC signalling relay
    db/
      schema.sql                 # D1 relational schema
      migrations/                # Numbered SQL migrations
  tests/                         # Vitest / Miniflare unit & integration tests
```

---

## 3. Local SQLite Schema (Drift — Target v3+)

| Table | Purpose | Key Columns |
|---|---|---|
| `users` | Known users (self + friends + library members) | `id`, `handle`, `display_name`, `friend_code`, `public_sign_key`, `public_box_key`, `updated_at` |
| `devices` | Registered devices for self & peers | `id`, `user_id`, `device_name`, `platform`, `last_seen_at`, `is_current` |
| `friendships` | Bidirectional friend/block state | `peer_user_id`, `status` (`PENDING_IN`, `PENDING_OUT`, `ACCEPTED`, `BLOCKED`), `created_at`, `updated_at` |
| `libraries` | Logical shared or personal libraries | `id`, `name_enc`, `owner_user_id`, `is_personal`, `key_epoch`, `created_at`, `deleted_at` |
| `library_members` | Membership & roles | `library_id`, `user_id`, `role` (`OWNER`, `EDITOR`, `VIEWER`), `joined_at`, `removed_at` |
| `albums` | Albums within a library | `id`, `library_id`, `name_enc`, `cover_media_id`, `created_at`, `deleted_at` |
| `media` | Logical media item (independent of local files) | `id`, `library_id`, `album_id`, `uploader_user_id`, `kind` (`image`, `video`), `mime`, `file_name_enc`, `diary_date_enc`, `captured_at_enc`, `caption_enc`, `story_enc`, `added_at`, `needs_details`, `deleted_at` |
| `media_variants` | Logical quality variants per media item | `id`, `media_id`, `quality` (`LOW`, `REGULAR`, `ORIGINAL`), `content_hash`, `size_bytes`, `mime`, `extension`, `width`, `height`, `generation_version`, `encryption_meta_json` |
| `local_media_files` | Physical files present on *this* device | `variant_id`, `local_path`, `thumb_path`, `verified_hash`, `downloaded_at`, `last_accessed_at` |
| `replica_status` | Which `(user_id, device_id)` holds which `variant_id` | `variant_id`, `user_id`, `device_id`, `state` (`NOT_DOWNLOADED`, `QUEUED`, `WAITING_FOR_PEER`, `CONNECTING`, `DOWNLOADING`, `VERIFYING`, `AVAILABLE`, `FAILED`), `verified_available`, `last_verified_at`, `last_transfer_at` |
| `sync_operations` | Local + synced append-only op log | `op_id`, `library_id`, `user_id`, `device_id`, `op_type`, `payload_enc`, `created_at`, `parent_op_id`, `synced_at` |
| `transfer_jobs` | Active, queued, paused, failed P2P transfers | `job_id`, `variant_id`, `direction` (`SEND`, `RECEIVE`), `peer_user_id`, `peer_device_id`, `state`, `bytes_transferred`, `total_bytes`, `chunk_index`, `error_message`, `updated_at` |
| `download_preferences` | Global & per-library download policy | `scope` (`global` or `library:<id>`), `default_quality` (`ASK`, `LOW`, `REGULAR`, `ORIGINAL`), `auto_download_low`, `wifi_only` |
| `encryption_key_references` | References to wrapped per-library epoch keys | `library_id`, `epoch`, `wrapped_key_ref`, `created_at` |
| `app_settings` | Key-value local settings | `key`, `value` |

---

## 4. Cloudflare D1 Schema (Metadata & Coordination Only)

Cloudflare D1 **never** stores media bytes, thumbnails, or plaintext encryption keys.

| Table | Purpose | Key Columns |
|---|---|---|
| `users` | Account identity & public keys | `id`, `email_hash` or `auth_subject`, `handle`, `display_name`, `friend_code`, `public_sign_key`, `public_box_key`, `entitlement_tier`, `created_at` |
| `sessions` | Short-lived auth/refresh tokens | `id`, `user_id`, `device_id`, `token_hash`, `expires_at` |
| `devices` | User devices for discovery & signalling | `id`, `user_id`, `device_name`, `platform`, `last_seen_at`, `revoked_at` |
| `friendships` | Server-enforced friend & block graph | `user_low_id`, `user_high_id`, `initiator_id`, `status` (`PENDING`, `ACCEPTED`, `BLOCKED`), `updated_at` |
| `libraries` | Logical library metadata | `id`, `owner_user_id`, `current_epoch`, `created_at`, `deleted_at` |
| `library_members` | Authoritative membership & roles | `library_id`, `user_id`, `role`, `status` (`INVITED`, `ACTIVE`, `REMOVED`), `wrapped_library_key` (sealed to member's `public_box_key`), `key_epoch`, `updated_at` |
| `media_manifests` | Logical media records & variant descriptors | `media_id`, `library_id`, `uploader_user_id`, `kind`, `created_at`, `deleted_at` |
| `variant_manifests` | Hash, size & profile of each variant | `variant_id`, `media_id`, `quality`, `content_hash`, `size_bytes`, `mime`, `extension`, `width`, `height`, `generation_version` |
| `replicas` | Device-level variant availability | `variant_id`, `user_id`, `device_id`, `available`, `last_verified_at` |
| `sync_operations` | Ordered append-only op log per library | `seq` (autoincrement), `op_id`, `library_id`, `user_id`, `device_id`, `op_type`, `payload_enc`, `created_at` |
| `invitations` | Short-lived QR / friend / library invite tokens | `token_hash`, `type`, `issuer_user_id`, `target_id`, `expires_at`, `used_at` |

---

## 5. Peer-to-Peer Connection & Transfer Design

1. **Signalling**:
   - Devices connect via authenticated WebSocket to a Cloudflare Durable Object (`SignallingRoom`) scoped to the user's active session/libraries.
   - Durable Object relays ephemeral SDP offers/answers and ICE candidates between online devices of authorized library members.
   - STUN servers (e.g., public STUN) are used for NAT traversal in MVP. No TURN server is deployed in MVP; interfaces allow future TURN configuration.
2. **DataChannel & Framing**:
   - Establish `RTCDataChannel` (`kioku-transfer`, ordered, reliable).
   - Protocol messages: `REQ_VARIANT(variantId, offsetChunk)`, `ACK_VARIANT(totalBytes, chunkSize, totalChunks, contentHash)`, `CHUNK(index, payloadBytes)`, `CANCEL(variantId)`, `ERROR(code, message)`.
   - Backpressure: check `bufferedAmount` against a high-water mark (e.g., 256 KB) before sending the next 32 KB–64 KB chunk.
3. **Encryption & Integrity**:
   - Media files are already stored encrypted on the sender's device (`EncryptedEnvelopeV2` using the library/media key, or re-wrapped for the library epoch).
   - On the receiver, chunks stream directly into `tmp_transfers/<job_id>.part` (never buffered whole in RAM).
   - After receiving all chunks, the receiver verifies the `BLAKE2b` content hash and decrypts/verifies the `EncryptedEnvelopeV2` MAC before atomically moving the file into `variants/<quality>/` and marking `replica_status.state = AVAILABLE`.
4. **Failure & Lifecycle**:
   - Timeouts, peer offline, and symmetric-NAT failures transition `transfer_jobs` to `WAITING_FOR_PEER` or `FAILED` with clear user-facing diagnostics ("Direct connection failed; some networks require a relay").
   - Resumable from the last verified chunk offset on reconnect.
