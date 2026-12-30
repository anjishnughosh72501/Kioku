import { authenticateRequest } from '../middleware/auth';
import { canManageMembers, LibraryRole } from '../security/permissions';
import { canonicalUserPair, randomId } from '../security/tokens';
import { Env, errorResponse, jsonResponse } from '../types';

export async function getActiveMembership(
  env: Env,
  libraryId: string,
  userId: string,
): Promise<{ role: LibraryRole; status: string } | null> {
  const row = await env.DB.prepare(
    `SELECT role, status FROM library_members
     WHERE library_id = ? AND user_id = ? AND status = 'ACTIVE' LIMIT 1`,
  )
    .bind(libraryId, userId)
    .first<{ role: LibraryRole; status: string }>();
  return row ?? null;
}

export async function handleLibraryRoutes(
  request: Request,
  env: Env,
  path: string,
): Promise<Response | null> {
  if (!path.startsWith('/v1/libraries')) return null;
  // Let sync/media/replicas sub-routes fall through to their dedicated handlers.
  if (/^\/v1\/libraries\/[^/]+\/(ops|media|replicas)/.test(path)) return null;

  const auth = await authenticateRequest(request, env);
  if (auth instanceof Response) return auth;

  // List caller's libraries (active & pending invites).
  if (path === '/v1/libraries' && request.method === 'GET') {
    const rows = await env.DB.prepare(
      `SELECT l.id, l.owner_user_id, l.current_epoch, l.created_at,
              m.role, m.status, m.wrapped_library_key, m.key_epoch
       FROM libraries l
       INNER JOIN library_members m ON m.library_id = l.id
       WHERE m.user_id = ? AND m.status IN ('ACTIVE', 'INVITED') AND l.deleted_at IS NULL
       ORDER BY l.created_at DESC`,
    )
      .bind(auth.userId)
      .all();
    return jsonResponse({ libraries: rows.results });
  }

  // Create a shared library.
  if (path === '/v1/libraries' && request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const wrappedKey = typeof body?.wrappedLibraryKey === 'string' ? body.wrappedLibraryKey : null;
    const now = Date.now();
    const libId = randomId('lib');
    const opId = randomId('op');

    await env.DB.batch([
      env.DB.prepare(
        `INSERT INTO libraries (id, owner_user_id, current_epoch, created_at, deleted_at)
         VALUES (?, ?, 1, ?, NULL)`,
      ).bind(libId, auth.userId, now),
      env.DB.prepare(
        `INSERT INTO library_members (library_id, user_id, role, status, wrapped_library_key, key_epoch, updated_at)
         VALUES (?, ?, 'OWNER', 'ACTIVE', ?, 1, ?)`,
      ).bind(libId, auth.userId, wrappedKey, now),
      env.DB.prepare(
        `INSERT OR IGNORE INTO sync_operations (op_id, library_id, user_id, device_id, op_type, payload_enc, created_at)
         VALUES (?, ?, ?, ?, 'LIBRARY_CREATED', '{}', ?)`,
      ).bind(opId, libId, auth.userId, auth.deviceId, now),
    ]);

    return jsonResponse({ id: libId, ownerUserId: auth.userId, currentEpoch: 1, role: 'OWNER' }, 201);
  }

  // Get library detail & member roster (requires active membership).
  const detailMatch = path.match(/^\/v1\/libraries\/([^/]+)$/);
  if (detailMatch && request.method === 'GET') {
    const libId = decodeURIComponent(detailMatch[1]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership) return errorResponse('FORBIDDEN', 'Active membership required.', 403);

    const library = await env.DB.prepare(
      'SELECT id, owner_user_id, current_epoch, created_at, deleted_at FROM libraries WHERE id = ? LIMIT 1',
    )
      .bind(libId)
      .first();
    if (!library) return errorResponse('NOT_FOUND', 'Library not found.', 404);

    const members = await env.DB.prepare(
      `SELECT m.user_id, m.role, m.status, m.key_epoch, m.updated_at,
              u.handle, u.display_name, u.public_box_key, u.public_sign_key
       FROM library_members m
       INNER JOIN users u ON u.id = m.user_id
       WHERE m.library_id = ? AND m.status != 'REMOVED'`,
    )
      .bind(libId)
      .all();

    return jsonResponse({ library, members: members.results, myRole: membership.role });
  }

  // Invite an accepted friend to a library (OWNER only).
  const inviteMatch = path.match(/^\/v1\/libraries\/([^/]+)\/invite$/);
  if (inviteMatch && request.method === 'POST') {
    const libId = decodeURIComponent(inviteMatch[1]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership || !canManageMembers(membership.role)) {
      return errorResponse('FORBIDDEN', 'Only library owners can invite members.', 403);
    }

    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const targetUserId = String(body?.userId ?? '').trim();
    const roleRaw = String(body?.role ?? 'EDITOR').toUpperCase();
    const role: LibraryRole = roleRaw === 'VIEWER' ? 'VIEWER' : 'EDITOR';
    const wrappedKey = typeof body?.wrappedLibraryKey === 'string' ? body.wrappedLibraryKey : null;
    if (!targetUserId || targetUserId === auth.userId) {
      return errorResponse('INVALID_TARGET', 'Invalid member user ID.', 400);
    }

    const [low, high] = canonicalUserPair(auth.userId, targetUserId);
    const friend = await env.DB.prepare(
      `SELECT status FROM friendships WHERE user_low_id = ? AND user_high_id = ? LIMIT 1`,
    )
      .bind(low, high)
      .first<{ status: string }>();
    if (!friend || friend.status !== 'ACCEPTED') {
      return errorResponse('NOT_FRIENDS', 'You can only invite accepted friends to a library.', 403);
    }

    const lib = await env.DB.prepare('SELECT current_epoch FROM libraries WHERE id = ? LIMIT 1')
      .bind(libId)
      .first<{ current_epoch: number }>();
    if (!lib) return errorResponse('NOT_FOUND', 'Library not found.', 404);

    const now = Date.now();
    await env.DB.prepare(
      `INSERT INTO library_members (library_id, user_id, role, status, wrapped_library_key, key_epoch, updated_at)
       VALUES (?, ?, ?, 'INVITED', ?, ?, ?)
       ON CONFLICT(library_id, user_id) DO UPDATE SET
         role = excluded.role, status = 'INVITED', wrapped_library_key = excluded.wrapped_library_key,
         key_epoch = excluded.key_epoch, updated_at = excluded.updated_at`,
    )
      .bind(libId, targetUserId, role, wrappedKey, lib.current_epoch, now)
      .run();
    return jsonResponse({ ok: true, libraryId: libId, userId: targetUserId, role, status: 'INVITED' }, 201);
  }

  // Accept library invitation.
  const acceptMatch = path.match(/^\/v1\/libraries\/([^/]+)\/accept$/);
  if (acceptMatch && request.method === 'POST') {
    const libId = decodeURIComponent(acceptMatch[1]);
    const now = Date.now();
    const res = await env.DB.prepare(
      `UPDATE library_members SET status = 'ACTIVE', updated_at = ?
       WHERE library_id = ? AND user_id = ? AND status = 'INVITED'`,
    )
      .bind(now, libId, auth.userId)
      .run();
    if (!res.meta.changes) {
      return errorResponse('NOT_FOUND', 'No pending library invitation found.', 404);
    }
    await env.DB.prepare(
      `INSERT OR IGNORE INTO sync_operations (op_id, library_id, user_id, device_id, op_type, payload_enc, created_at)
       VALUES (?, ?, ?, ?, 'MEMBER_ADDED', '{}', ?)`,
    )
      .bind(randomId('op'), libId, auth.userId, auth.deviceId, now)
      .run();
    return jsonResponse({ ok: true, libraryId: libId, status: 'ACTIVE' });
  }

  // Decline library invitation.
  const declineMatch = path.match(/^\/v1\/libraries\/([^/]+)\/decline$/);
  if (declineMatch && request.method === 'POST') {
    const libId = decodeURIComponent(declineMatch[1]);
    await env.DB.prepare(
      `DELETE FROM library_members WHERE library_id = ? AND user_id = ? AND status = 'INVITED'`,
    )
      .bind(libId, auth.userId)
      .run();
    return jsonResponse({ ok: true });
  }

  // Change member role (OWNER only) or remove member / leave library.
  const memberMatch = path.match(/^\/v1\/libraries\/([^/]+)\/members\/([^/]+)$/);
  if (memberMatch && request.method === 'PATCH') {
    const libId = decodeURIComponent(memberMatch[1]);
    const targetUserId = decodeURIComponent(memberMatch[2]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership || !canManageMembers(membership.role)) {
      return errorResponse('FORBIDDEN', 'Only owners can change member roles.', 403);
    }
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const roleRaw = String(body?.role ?? '').toUpperCase();
    if (roleRaw !== 'EDITOR' && roleRaw !== 'VIEWER') {
      return errorResponse('INVALID_ROLE', 'Role must be EDITOR or VIEWER.', 400);
    }
    await env.DB.prepare(
      `UPDATE library_members SET role = ?, updated_at = ?
       WHERE library_id = ? AND user_id = ? AND role != 'OWNER'`,
    )
      .bind(roleRaw, Date.now(), libId, targetUserId)
      .run();
    return jsonResponse({ ok: true, role: roleRaw });
  }

  if (memberMatch && request.method === 'DELETE') {
    const libId = decodeURIComponent(memberMatch[1]);
    const targetUserId = decodeURIComponent(memberMatch[2]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership) return errorResponse('FORBIDDEN', 'Active membership required.', 403);
    if (targetUserId !== auth.userId && !canManageMembers(membership.role)) {
      return errorResponse('FORBIDDEN', 'Only owners can remove other members.', 403);
    }

    const now = Date.now();
    await env.DB.batch([
      env.DB.prepare(
        `UPDATE library_members
         SET status = 'REMOVED', wrapped_library_key = NULL, updated_at = ?
         WHERE library_id = ? AND user_id = ?`,
      ).bind(now, libId, targetUserId),
      env.DB.prepare(
        `INSERT OR IGNORE INTO sync_operations (op_id, library_id, user_id, device_id, op_type, payload_enc, created_at)
         VALUES (?, ?, ?, ?, 'MEMBER_REMOVED', ?, ?)`,
      ).bind(randomId('op'), libId, auth.userId, auth.deviceId, JSON.stringify({ userId: targetUserId }), now),
    ]);
    return jsonResponse({
      ok: true,
      note: 'Member access revoked for future uploads and key rotations. Previously downloaded local copies cannot be remotely erased.',
    });
  }

  // Rotate per-library key epoch (OWNER only; distributes ONLY to active members).
  const rotateMatch = path.match(/^\/v1\/libraries\/([^/]+)\/rotate-key$/);
  if (rotateMatch && request.method === 'POST') {
    const libId = decodeURIComponent(rotateMatch[1]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership || !canManageMembers(membership.role)) {
      return errorResponse('FORBIDDEN', 'Only owners can rotate library keys.', 403);
    }

    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const wrappedKeys = (body?.wrappedKeys ?? {}) as Record<string, string>;
    const lib = await env.DB.prepare('SELECT current_epoch FROM libraries WHERE id = ? LIMIT 1')
      .bind(libId)
      .first<{ current_epoch: number }>();
    if (!lib) return errorResponse('NOT_FOUND', 'Library not found.', 404);

    const nextEpoch = lib.current_epoch + 1;
    const now = Date.now();
    const statements: D1PreparedStatement[] = [
      env.DB.prepare('UPDATE libraries SET current_epoch = ? WHERE id = ?').bind(nextEpoch, libId),
    ];

    for (const [memberUserId, wrappedKey] of Object.entries(wrappedKeys)) {
      if (typeof wrappedKey !== 'string' || !wrappedKey) continue;
      statements.push(
        env.DB.prepare(
          `UPDATE library_members SET wrapped_library_key = ?, key_epoch = ?, updated_at = ?
           WHERE library_id = ? AND user_id = ? AND status = 'ACTIVE'`,
        ).bind(wrappedKey, nextEpoch, now, libId, memberUserId),
      );
    }
    await env.DB.batch(statements);
    return jsonResponse({ ok: true, keyEpoch: nextEpoch });
  }

  return null;
}
