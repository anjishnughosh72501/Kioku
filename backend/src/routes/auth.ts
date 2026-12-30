import { authenticateRequest } from '../middleware/auth';
import {
  generateFriendCode,
  generateOpaqueToken,
  hashPassword,
  randomId,
  sha256Hex,
  verifyPassword,
} from '../security/tokens';
import { Env, errorResponse, jsonResponse } from '../types';

const SESSION_TTL_MS = 30 * 24 * 60 * 60 * 1000; // 30 days

export async function handleAuthRoutes(
  request: Request,
  env: Env,
  path: string,
): Promise<Response | null> {
  if (path === '/v1/auth/register' && request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    if (!body) return errorResponse('BAD_REQUEST', 'Invalid JSON body.', 400);

    const handle = String(body.handle ?? '').trim().toLowerCase();
    const displayName = String(body.displayName ?? '').trim();
    const password = String(body.password ?? '');
    const publicSignKey = String(body.publicSignKey ?? '').trim();
    const publicBoxKey = String(body.publicBoxKey ?? '').trim();
    const deviceName = String(body.deviceName ?? 'Kioku Device').trim().slice(0, 64);
    const platform = String(body.platform ?? 'unknown').trim().slice(0, 24);

    if (!/^[a-z0-9_]{3,24}$/.test(handle)) {
      return errorResponse('INVALID_HANDLE', 'Handle must be 3-24 lowercase letters, numbers, or underscores.', 400);
    }
    if (!displayName || displayName.length > 64) {
      return errorResponse('INVALID_NAME', 'Display name is required (max 64 chars).', 400);
    }
    if (password.length < 10) {
      return errorResponse('WEAK_PASSWORD', 'Password must be at least 10 characters.', 400);
    }
    if (!publicSignKey || !publicBoxKey) {
      return errorResponse('MISSING_KEYS', 'Public identity keys are required.', 400);
    }

    const existing = await env.DB.prepare('SELECT id FROM users WHERE handle = ? LIMIT 1')
      .bind(handle)
      .first();
    if (existing) {
      return errorResponse('HANDLE_TAKEN', 'That handle is already registered.', 409);
    }

    const now = Date.now();
    const userId = randomId('usr');
    const deviceId = randomId('dev');
    const sessionId = randomId('ses');
    const rawToken = generateOpaqueToken(32);
    const tokenHash = await sha256Hex(rawToken);
    const passwordHash = await hashPassword(password);
    const friendCode = generateFriendCode();

    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO users (id, handle, display_name, password_hash, friend_code, public_sign_key, public_box_key, entitlement_tier, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, 'FREE', ?, ?)`,
      ).bind(userId, handle, displayName, passwordHash, friendCode, publicSignKey, publicBoxKey, now, now),
      env.DB.prepare(
        `INSERT INTO devices (id, user_id, device_name, platform, last_seen_at, revoked_at, created_at)
         VALUES (?, ?, ?, ?, ?, NULL, ?)`,
      ).bind(deviceId, userId, deviceName, platform, now, now),
      env.DB.prepare(
        `INSERT INTO sessions (id, user_id, device_id, token_hash, expires_at, revoked_at, created_at)
         VALUES (?, ?, ?, ?, ?, NULL, ?)`,
      ).bind(sessionId, userId, deviceId, tokenHash, now + SESSION_TTL_MS, now),
    ]);

    return jsonResponse(
      {
        token: rawToken,
        expiresAt: now + SESSION_TTL_MS,
        user: { id: userId, handle, displayName, friendCode, publicSignKey, publicBoxKey },
        deviceId,
      },
      201,
    );
  }

  if (path === '/v1/auth/login' && request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    if (!body) return errorResponse('BAD_REQUEST', 'Invalid JSON body.', 400);

    const handle = String(body.handle ?? '').trim().toLowerCase();
    const password = String(body.password ?? '');
    const deviceName = String(body.deviceName ?? 'Kioku Device').trim().slice(0, 64);
    const platform = String(body.platform ?? 'unknown').trim().slice(0, 24);
    const existingDeviceId = typeof body.deviceId === 'string' ? body.deviceId.trim() : '';

    const user = await env.DB.prepare(
      `SELECT id, handle, display_name, password_hash, friend_code, public_sign_key, public_box_key
       FROM users WHERE handle = ? LIMIT 1`,
    )
      .bind(handle)
      .first<{
        id: string;
        handle: string;
        display_name: string;
        password_hash: string;
        friend_code: string;
        public_sign_key: string;
        public_box_key: string;
      }>();

    if (!user || !(await verifyPassword(password, user.password_hash))) {
      return errorResponse('INVALID_CREDENTIALS', 'Invalid handle or password.', 401);
    }

    const now = Date.now();
    let deviceId = existingDeviceId;
    if (deviceId) {
      const dev = await env.DB.prepare(
        'SELECT id FROM devices WHERE id = ? AND user_id = ? AND revoked_at IS NULL LIMIT 1',
      )
        .bind(deviceId, user.id)
        .first();
      if (!dev) deviceId = '';
    }
    const statements: D1PreparedStatement[] = [];
    if (!deviceId) {
      deviceId = randomId('dev');
      statements.push(
        env.DB.prepare(
          `INSERT INTO devices (id, user_id, device_name, platform, last_seen_at, revoked_at, created_at)
           VALUES (?, ?, ?, ?, ?, NULL, ?)`,
        ).bind(deviceId, user.id, deviceName, platform, now, now),
      );
    } else {
      statements.push(
        env.DB.prepare('UPDATE devices SET last_seen_at = ? WHERE id = ?').bind(now, deviceId),
      );
    }

    const sessionId = randomId('ses');
    const rawToken = generateOpaqueToken(32);
    const tokenHash = await sha256Hex(rawToken);
    statements.push(
      env.DB.prepare(
        `INSERT INTO sessions (id, user_id, device_id, token_hash, expires_at, revoked_at, created_at)
         VALUES (?, ?, ?, ?, ?, NULL, ?)`,
      ).bind(sessionId, user.id, deviceId, tokenHash, now + SESSION_TTL_MS, now),
    );
    await env.DB.batch(statements);

    return jsonResponse({
      token: rawToken,
      expiresAt: now + SESSION_TTL_MS,
      user: {
        id: user.id,
        handle: user.handle,
        displayName: user.display_name,
        friendCode: user.friend_code,
        publicSignKey: user.public_sign_key,
        publicBoxKey: user.public_box_key,
      },
      deviceId,
    });
  }

  if (path === '/v1/auth/logout' && request.method === 'POST') {
    const auth = await authenticateRequest(request, env);
    if (auth instanceof Response) return auth;
    await env.DB.prepare('UPDATE sessions SET revoked_at = ? WHERE id = ?')
      .bind(Date.now(), auth.sessionId)
      .run();
    return jsonResponse({ ok: true });
  }

  if (path === '/v1/auth/me' && request.method === 'GET') {
    const auth = await authenticateRequest(request, env);
    if (auth instanceof Response) return auth;
    const user = await env.DB.prepare(
      `SELECT id, handle, display_name, friend_code, public_sign_key, public_box_key, entitlement_tier
       FROM users WHERE id = ? LIMIT 1`,
    )
      .bind(auth.userId)
      .first();
    const devices = await env.DB.prepare(
      `SELECT id, device_name, platform, last_seen_at, created_at
       FROM devices WHERE user_id = ? AND revoked_at IS NULL ORDER BY last_seen_at DESC`,
    )
      .bind(auth.userId)
      .all();
    return jsonResponse({ user, devices: devices.results, currentDeviceId: auth.deviceId });
  }

  if (path === '/v1/devices/heartbeat' && request.method === 'POST') {
    const auth = await authenticateRequest(request, env);
    if (auth instanceof Response) return auth;
    const now = Date.now();
    await env.DB.prepare('UPDATE devices SET last_seen_at = ? WHERE id = ? AND user_id = ?')
      .bind(now, auth.deviceId, auth.userId)
      .run();
    return jsonResponse({ ok: true, lastSeenAt: now });
  }

  return null;
}
