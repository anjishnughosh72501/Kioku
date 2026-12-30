import { authenticateRequest } from '../middleware/auth';
import {
  canonicalUserPair,
  generateOpaqueToken,
  isExpired,
  normalizeFriendCode,
  sha256Hex,
} from '../security/tokens';
import { Env, errorResponse, jsonResponse } from '../types';

const INVITE_TTL_MS = 24 * 60 * 60 * 1000; // 24 hours

export async function handleFriendRoutes(
  request: Request,
  env: Env,
  path: string,
  url: URL,
): Promise<Response | null> {
  if (!path.startsWith('/v1/friends')) return null;

  const auth = await authenticateRequest(request, env);
  if (auth instanceof Response) return auth;

  // List friends, pending requests, and blocks consistently.
  if (path === '/v1/friends' && request.method === 'GET') {
    const rows = await env.DB.prepare(
      `SELECT f.user_low_id, f.user_high_id, f.initiator_id, f.status, f.updated_at,
              u.id AS peer_id, u.handle, u.display_name, u.friend_code, u.public_sign_key, u.public_box_key
       FROM friendships f
       INNER JOIN users u ON u.id = CASE WHEN f.user_low_id = ? THEN f.user_high_id ELSE f.user_low_id END
       WHERE f.user_low_id = ? OR f.user_high_id = ?
       ORDER BY f.updated_at DESC`,
    )
      .bind(auth.userId, auth.userId, auth.userId)
      .all();

    return jsonResponse({
      relationships: rows.results.map((r: Record<string, unknown>) => ({
        peerId: r.peer_id,
        handle: r.handle,
        displayName: r.display_name,
        friendCode: r.friend_code,
        publicSignKey: r.public_sign_key,
        publicBoxKey: r.public_box_key,
        status: r.status,
        direction: r.initiator_id === auth.userId ? 'OUTGOING' : 'INCOMING',
        updatedAt: r.updated_at,
      })),
    });
  }

  // Lookup by friend code (hides users who blocked the caller or are blocked by caller).
  if (path === '/v1/friends/lookup' && request.method === 'GET') {
    const rawCode = url.searchParams.get('code') ?? '';
    let code: string;
    try {
      code = normalizeFriendCode(rawCode);
    } catch (e) {
      return errorResponse('INVALID_CODE', (e as Error).message, 400);
    }
    const target = await env.DB.prepare(
      `SELECT id, handle, display_name, friend_code, public_sign_key, public_box_key
       FROM users WHERE friend_code = ? LIMIT 1`,
    )
      .bind(code)
      .first<{
        id: string;
        handle: string;
        display_name: string;
        friend_code: string;
        public_sign_key: string;
        public_box_key: string;
      }>();

    if (!target || target.id === auth.userId) {
      return errorResponse('NOT_FOUND', 'No user found for that friend code.', 404);
    }

    const [low, high] = canonicalUserPair(auth.userId, target.id);
    const rel = await env.DB.prepare(
      'SELECT status FROM friendships WHERE user_low_id = ? AND user_high_id = ? LIMIT 1',
    )
      .bind(low, high)
      .first<{ status: string }>();
    if (rel?.status === 'BLOCKED') {
      return errorResponse('NOT_FOUND', 'No user found for that friend code.', 404);
    }

    return jsonResponse({ user: target });
  }

  // Create short-lived QR / link friend invite token (stored hashed in D1).
  if (path === '/v1/friends/invites' && request.method === 'POST') {
    const rawToken = generateOpaqueToken(24);
    const tokenHash = await sha256Hex(rawToken);
    const now = Date.now();
    const expiresAt = now + INVITE_TTL_MS;

    await env.DB.prepare(
      `INSERT INTO invitations (token_hash, type, issuer_user_id, target_id, expires_at, used_at, created_at)
       VALUES (?, 'FRIEND', ?, NULL, ?, NULL, ?)`,
    )
      .bind(tokenHash, auth.userId, expiresAt, now)
      .run();

    return jsonResponse({ inviteToken: rawToken, expiresAt }, 201);
  }

  // Redeem a short-lived friend invite token atomically (single-use).
  if (path === '/v1/friends/invites/redeem' && request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const rawToken = String(body?.inviteToken ?? '').trim();
    if (!rawToken) return errorResponse('BAD_REQUEST', 'Invite token is required.', 400);

    const tokenHash = await sha256Hex(rawToken);
    const invite = await env.DB.prepare(
      `SELECT issuer_user_id, expires_at, used_at FROM invitations
       WHERE token_hash = ? AND type = 'FRIEND' LIMIT 1`,
    )
      .bind(tokenHash)
      .first<{ issuer_user_id: string; expires_at: number; used_at: number | null }>();

    if (!invite || invite.used_at !== null || isExpired(invite.expires_at)) {
      return errorResponse('INVALID_INVITE', 'Invitation is expired or already used.', 410);
    }
    if (invite.issuer_user_id === auth.userId) {
      return errorResponse('INVALID_INVITE', 'Cannot redeem your own invitation.', 400);
    }

    const [low, high] = canonicalUserPair(auth.userId, invite.issuer_user_id);
    const existing = await env.DB.prepare(
      'SELECT status FROM friendships WHERE user_low_id = ? AND user_high_id = ? LIMIT 1',
    )
      .bind(low, high)
      .first<{ status: string }>();
    if (existing?.status === 'BLOCKED') {
      return errorResponse('BLOCKED', 'Interaction with this user is blocked.', 403);
    }

    const now = Date.now();
    await env.DB.batch([
      env.DB.prepare('UPDATE invitations SET used_at = ? WHERE token_hash = ? AND used_at IS NULL')
        .bind(now, tokenHash),
      env.DB.prepare(
        `INSERT INTO friendships (user_low_id, user_high_id, initiator_id, status, created_at, updated_at)
         VALUES (?, ?, ?, 'ACCEPTED', ?, ?)
         ON CONFLICT(user_low_id, user_high_id) DO UPDATE SET status = 'ACCEPTED', updated_at = excluded.updated_at`,
      ).bind(low, high, invite.issuer_user_id, now, now),
    ]);
    return jsonResponse({ ok: true, peerId: invite.issuer_user_id, status: 'ACCEPTED' });
  }

  // Send friend request (prevents duplicates & blocked interactions).
  if (path === '/v1/friends/requests' && request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    let targetUserId = typeof body?.targetUserId === 'string' ? body.targetUserId.trim() : '';

    if (!targetUserId && typeof body?.friendCode === 'string') {
      let code: string;
      try {
        code = normalizeFriendCode(body.friendCode);
      } catch (e) {
        return errorResponse('INVALID_CODE', (e as Error).message, 400);
      }
      const found = await env.DB.prepare('SELECT id FROM users WHERE friend_code = ? LIMIT 1')
        .bind(code)
        .first<{ id: string }>();
      if (!found) return errorResponse('NOT_FOUND', 'Friend code not found.', 404);
      targetUserId = found.id;
    }

    if (!targetUserId || targetUserId === auth.userId) {
      return errorResponse('INVALID_TARGET', 'Invalid friend request target.', 400);
    }

    const [low, high] = canonicalUserPair(auth.userId, targetUserId);
    const existing = await env.DB.prepare(
      'SELECT status, initiator_id FROM friendships WHERE user_low_id = ? AND user_high_id = ? LIMIT 1',
    )
      .bind(low, high)
      .first<{ status: string; initiator_id: string }>();

    if (existing) {
      if (existing.status === 'BLOCKED') {
        return errorResponse('BLOCKED', 'Cannot send friend request to this user.', 403);
      }
      return errorResponse('DUPLICATE_REQUEST', 'A friendship or pending request already exists.', 409);
    }

    const now = Date.now();
    await env.DB.prepare(
      `INSERT INTO friendships (user_low_id, user_high_id, initiator_id, status, created_at, updated_at)
       VALUES (?, ?, ?, 'PENDING', ?, ?)`,
    )
      .bind(low, high, auth.userId, now, now)
      .run();

    return jsonResponse({ ok: true, peerId: targetUserId, status: 'PENDING' }, 201);
  }

  // Accept incoming friend request (recipient only).
  const acceptMatch = path.match(/^\/v1\/friends\/requests\/([^/]+)\/accept$/);
  if (acceptMatch && request.method === 'POST') {
    const peerId = decodeURIComponent(acceptMatch[1]);
    if (peerId === auth.userId) return errorResponse('INVALID_TARGET', 'Invalid peer.', 400);
    const [low, high] = canonicalUserPair(auth.userId, peerId);
    const existing = await env.DB.prepare(
      'SELECT status, initiator_id FROM friendships WHERE user_low_id = ? AND user_high_id = ? LIMIT 1',
    )
      .bind(low, high)
      .first<{ status: string; initiator_id: string }>();

    if (!existing || existing.status !== 'PENDING') {
      return errorResponse('NOT_FOUND', 'Pending friend request not found.', 404);
    }
    if (existing.initiator_id === auth.userId) {
      return errorResponse('FORBIDDEN', 'Only the recipient can accept a friend request.', 403);
    }

    await env.DB.prepare(
      `UPDATE friendships SET status = 'ACCEPTED', updated_at = ?
       WHERE user_low_id = ? AND user_high_id = ?`,
    )
      .bind(Date.now(), low, high)
      .run();
    return jsonResponse({ ok: true, peerId, status: 'ACCEPTED' });
  }

  // Reject incoming or cancel outgoing friend request.
  const rejectMatch = path.match(/^\/v1\/friends\/requests\/([^/]+)\/reject$/);
  if (rejectMatch && request.method === 'POST') {
    const peerId = decodeURIComponent(rejectMatch[1]);
    if (peerId === auth.userId) return errorResponse('INVALID_TARGET', 'Invalid peer.', 400);
    const [low, high] = canonicalUserPair(auth.userId, peerId);
    await env.DB.prepare(
      `DELETE FROM friendships WHERE user_low_id = ? AND user_high_id = ? AND status = 'PENDING'`,
    )
      .bind(low, high)
      .run();
    return jsonResponse({ ok: true });
  }

  // Block / Unblock user.
  const blockMatch = path.match(/^\/v1\/friends\/([^/]+)\/block$/);
  if (blockMatch && request.method === 'POST') {
    const peerId = decodeURIComponent(blockMatch[1]);
    if (peerId === auth.userId) return errorResponse('INVALID_TARGET', 'Cannot block yourself.', 400);
    const [low, high] = canonicalUserPair(auth.userId, peerId);
    const now = Date.now();
    await env.DB.prepare(
      `INSERT INTO friendships (user_low_id, user_high_id, initiator_id, status, created_at, updated_at)
       VALUES (?, ?, ?, 'BLOCKED', ?, ?)
       ON CONFLICT(user_low_id, user_high_id) DO UPDATE SET
         initiator_id = excluded.initiator_id,
         status = 'BLOCKED',
         updated_at = excluded.updated_at`,
    )
      .bind(low, high, auth.userId, now, now)
      .run();
    return jsonResponse({ ok: true, peerId, status: 'BLOCKED' });
  }

  if (blockMatch && request.method === 'DELETE') {
    const peerId = decodeURIComponent(blockMatch[1]);
    if (peerId === auth.userId) return errorResponse('INVALID_TARGET', 'Invalid peer.', 400);
    const [low, high] = canonicalUserPair(auth.userId, peerId);
    await env.DB.prepare(
      `DELETE FROM friendships
       WHERE user_low_id = ? AND user_high_id = ? AND status = 'BLOCKED' AND initiator_id = ?`,
    )
      .bind(low, high, auth.userId)
      .run();
    return jsonResponse({ ok: true });
  }

  // Remove friend consistently on both sides.
  const removeMatch = path.match(/^\/v1\/friends\/([^/]+)$/);
  if (removeMatch && request.method === 'DELETE') {
    const peerId = decodeURIComponent(removeMatch[1]);
    if (peerId === auth.userId) return errorResponse('INVALID_TARGET', 'Invalid peer.', 400);
    const [low, high] = canonicalUserPair(auth.userId, peerId);
    await env.DB.prepare(
      `DELETE FROM friendships WHERE user_low_id = ? AND user_high_id = ? AND status = 'ACCEPTED'`,
    )
      .bind(low, high)
      .run();
    return jsonResponse({ ok: true });
  }

  return null;
}
