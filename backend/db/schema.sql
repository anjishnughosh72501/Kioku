-- Kioku Cloudflare D1 Schema (Metadata, Identity, Sync & Signalling ONLY)
-- Media bytes, thumbnails, and plaintext encryption keys are NEVER stored here.

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY NOT NULL,
  handle TEXT UNIQUE NOT NULL,
  display_name TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  friend_code TEXT UNIQUE NOT NULL,
  public_sign_key TEXT NOT NULL,
  public_box_key TEXT NOT NULL,
  entitlement_tier TEXT NOT NULL DEFAULT 'FREE',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL,
  device_name TEXT NOT NULL,
  platform TEXT NOT NULL,
  last_seen_at INTEGER,
  revoked_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS sessions (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  token_hash TEXT UNIQUE NOT NULL,
  expires_at INTEGER NOT NULL,
  revoked_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
);

-- Canonical bidirectional friendship table: always store user_low_id < user_high_id.
CREATE TABLE IF NOT EXISTS friendships (
  user_low_id TEXT NOT NULL,
  user_high_id TEXT NOT NULL,
  initiator_id TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('PENDING', 'ACCEPTED', 'BLOCKED')),
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (user_low_id, user_high_id),
  FOREIGN KEY (user_low_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (user_high_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS invitations (
  token_hash TEXT PRIMARY KEY NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('FRIEND', 'LIBRARY')),
  issuer_user_id TEXT NOT NULL,
  target_id TEXT,
  expires_at INTEGER NOT NULL,
  used_at INTEGER,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (issuer_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS libraries (
  id TEXT PRIMARY KEY NOT NULL,
  owner_user_id TEXT NOT NULL,
  current_epoch INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  deleted_at INTEGER,
  FOREIGN KEY (owner_user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS library_members (
  library_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('OWNER', 'EDITOR', 'VIEWER')),
  status TEXT NOT NULL CHECK (status IN ('INVITED', 'ACTIVE', 'REMOVED')),
  wrapped_library_key TEXT,
  key_epoch INTEGER NOT NULL DEFAULT 1,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (library_id, user_id),
  FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS media_manifests (
  media_id TEXT PRIMARY KEY NOT NULL,
  library_id TEXT NOT NULL,
  uploader_user_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('image', 'video')),
  created_at INTEGER NOT NULL,
  deleted_at INTEGER,
  FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE,
  FOREIGN KEY (uploader_user_id) REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS variant_manifests (
  variant_id TEXT PRIMARY KEY NOT NULL,
  media_id TEXT NOT NULL,
  quality TEXT NOT NULL CHECK (quality IN ('LOW', 'REGULAR', 'ORIGINAL')),
  content_hash TEXT NOT NULL,
  size_bytes INTEGER NOT NULL,
  mime TEXT NOT NULL,
  extension TEXT NOT NULL,
  width INTEGER,
  height INTEGER,
  generation_version INTEGER NOT NULL DEFAULT 1,
  FOREIGN KEY (media_id) REFERENCES media_manifests(media_id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS replicas (
  variant_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  available INTEGER NOT NULL DEFAULT 0,
  last_verified_at INTEGER,
  PRIMARY KEY (variant_id, user_id, device_id),
  FOREIGN KEY (variant_id) REFERENCES variant_manifests(variant_id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  FOREIGN KEY (device_id) REFERENCES devices(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS sync_operations (
  seq INTEGER PRIMARY KEY AUTOINCREMENT,
  op_id TEXT UNIQUE NOT NULL,
  library_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  device_id TEXT NOT NULL,
  op_type TEXT NOT NULL,
  payload_enc TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  FOREIGN KEY (library_id) REFERENCES libraries(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_devices_user ON devices(user_id);
CREATE INDEX IF NOT EXISTS idx_friendships_high ON friendships(user_high_id, status);
CREATE INDEX IF NOT EXISTS idx_friendships_low ON friendships(user_low_id, status);
CREATE INDEX IF NOT EXISTS idx_invitations_expiry ON invitations(expires_at);
CREATE INDEX IF NOT EXISTS idx_library_members_user ON library_members(user_id, status);
CREATE INDEX IF NOT EXISTS idx_sync_ops_lib_seq ON sync_operations(library_id, seq);
CREATE INDEX IF NOT EXISTS idx_replicas_variant ON replicas(variant_id, available);
