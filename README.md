<div align="center">

<img src="assets/kiokulogo.jpg" width="160" alt="Kioku Logo"/>

# Kioku · 記憶

### *A private, local-first, peer-to-peer shared memories app.*

**Users own their memories. Kioku never centrally stores photographs or videos.**

</div>

---

## Architecture Overview

Kioku is built on a **hybrid local-first peer-to-peer storage model**:

- **On member devices (`flutter_mobile/`)**: Encrypted originals, `REGULAR` and `LOW` compressed variants, thumbnails, SQLite metadata (Drift v3), app-private storage, and direct transfer queues.
- **Cloudflare coordination plane (`backend/`)**: Workers, D1, and Durable Objects handle **only** authentication, friendships, library metadata/manifests, append-only sync operations, replica availability flags, and ephemeral WebRTC signalling (`<= 64 KB`, SDP/ICE only). **No R2 bucket or central media storage is used.**

See [ARCHITECTURE.md](ARCHITECTURE.md), [AUDIT.md](AUDIT.md), [SECURITY.md](SECURITY.md), [TESTING.md](TESTING.md), [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md), and [CHANGELOG.md](CHANGELOG.md).

---

## Key Capabilities

- **Local-First Foundation**: Works offline for local memories; separates `originals/`, `regular/`, `low/`, `thumbs/`, `covers/`, and `tmp_transfers/` in app-private storage.
- **Quality Variant System**: Preserves `Original` byte-for-byte (never silently converted); generates `Low` and `Regular` JPEG derivatives locally with GPS/EXIF metadata stripped by default; safe fallbacks for RAW/unsupported formats and videos.
- **Identity & Friendships**: Account registration/login, friend codes, hashed single-use expiring invites, requests, accept/reject, remove, and server-enforced blocking.
- **Shared Libraries & Append-Only Sync**: `OWNER`, `EDITOR`, and `VIEWER` roles, friend-only invitations, epoch-based key rotation, idempotent append-only operation log, and tombstone deletions vs. local-only copy removal.
- **Hybrid Replication & P2P Transfer**: Variant-level replica tracking, reachable-peer selection (works even when the original uploader is offline), backpressure-aware chunked DataChannel transfer with resume and SHA-256 verification, and honest STUN-only NAT failure states.
- **Storage & Download Controls**: Manual `ALWAYS_ASK` default (`autoDownloadLow = false`, `wifiOnly = true`), real disk usage breakdown (`/storage`), and live transfer queue (`/downloads`).

---

## Project Layout

```text
Kioku/
├── flutter_mobile/           # Flutter Android & iOS client (Riverpod, GoRouter, Drift v3, libsodium)
├── backend/                  # Cloudflare Workers + D1 + Durable Objects (metadata & signalling only)
├── .github/workflows/ci.yml  # Flutter checks, secret scan, and no-R2 architecture guard
├── AUDIT.md
├── ARCHITECTURE.md
├── IMPLEMENTATION_PLAN.md
├── SECURITY.md
├── TESTING.md
└── CHANGELOG.md
```

---

## Running Locally

### Backend Tests (Node 22+)
```bash
cd backend
npm test
```

### Flutter Client (`3.50.2` / Dart `3.14.2`)
```bash
cd flutter_mobile
flutter pub get
flutter analyze --no-fatal-infos
flutter test
# Optional coordination backend URL:
flutter run --dart-define=KIOKU_API_URL=https://your-worker.workers.dev
```

---

## Cost & Operational Notes

- The MVP avoids paid R2 media storage, paid media transcoding servers, and paid TURN relays.
- Initial testing targets Cloudflare Workers, D1, and Durable Objects free allocations.
- **Limits change:** Verify current Cloudflare free-tier quotas before deploying. Unlimited usage will not remain free, and direct STUN-only WebRTC cannot connect across every symmetric-NAT mobile network without adding an optional TURN relay in the future.

---

## Current Status

All architectural phases (Phases 0–8) are implemented in code and documentation. **Kioku is NOT yet declared production-ready** until Flutter SDK checks, live Cloudflare deployment tests, `flutter_webrtc` native adapter binding, and the physical multi-device Android test matrix in [TESTING.md](TESTING.md) pass.
