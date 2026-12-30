import { authenticateRequest } from '../middleware/auth';
import { Env, errorResponse, jsonResponse } from '../types';
import { getActiveMembership } from './libraries';

export async function handleReplicaRoutes(
  request: Request,
  env: Env,
  path: string,
  url: URL,
): Promise<Response | null> {
  const match = path.match(/^\/v1\/libraries\/([^/]+)\/replicas$/);
  if (!match) return null;

  const auth = await authenticateRequest(request, env);
  if (auth instanceof Response) return auth;

  const libId = decodeURIComponent(match[1]);
  const membership = await getActiveMembership(env, libId, auth.userId);
  if (!membership) return errorResponse('FORBIDDEN', 'Active library membership required.', 403);

  // Report verified local variant availability (always scoped to authenticated user/device).
  if (request.method === 'POST') {
    const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
    const variantId = String(body?.variantId ?? '').trim();
    const available = Boolean(body?.available);
    if (!variantId) {
      return errorResponse('INVALID_VARIANT', 'variantId is required.', 400);
    }

    // Confirm the variant actually belongs to this library.
    const variantRow = await env.DB.prepare(
      `SELECT vm.variant_id FROM variant_manifests vm
       INNER JOIN media_manifests mm ON mm.media_id = vm.media_id
       WHERE vm.variant_id = ? AND mm.library_id = ? LIMIT 1`,
    )
      .bind(variantId, libId)
      .first();
    if (!variantRow) {
      return errorResponse('NOT_FOUND', 'Variant does not exist in this library.', 404);
    }

    const now = Date.now();
    await env.DB.prepare(
      `INSERT INTO replicas (variant_id, user_id, device_id, available, last_verified_at)
       VALUES (?, ?, ?, ?, ?)
       ON CONFLICT(variant_id, user_id, device_id) DO UPDATE SET
         available = excluded.available,
         last_verified_at = excluded.last_verified_at`,
    )
      .bind(variantId, auth.userId, auth.deviceId, available ? 1 : 0, now)
      .run();

    return jsonResponse({ ok: true, variantId, available, lastVerifiedAt: now });
  }

  // Lookup devices known to possess a specific variant (with last_seen_at for reachability).
  if (request.method === 'GET') {
    const variantId = (url.searchParams.get('variantId') ?? '').trim();
    if (!variantId) {
      return errorResponse('INVALID_VARIANT', 'Query parameter variantId is required.', 400);
    }

    const rows = await env.DB.prepare(
      `SELECT r.variant_id, r.user_id, r.device_id, r.available, r.last_verified_at,
              d.last_seen_at, d.platform, mm.uploader_user_id
       FROM replicas r
       INNER JOIN variant_manifests vm ON vm.variant_id = r.variant_id
       INNER JOIN media_manifests mm ON mm.media_id = vm.media_id
       INNER JOIN devices d ON d.id = r.device_id AND d.revoked_at IS NULL
       INNER JOIN library_members lm ON lm.library_id = mm.library_id AND lm.user_id = r.user_id AND lm.status = 'ACTIVE'
       WHERE mm.library_id = ? AND r.variant_id = ? AND r.available = 1
       ORDER BY d.last_seen_at DESC, r.last_verified_at DESC`,
    )
      .bind(libId, variantId)
      .all();

    return jsonResponse({ replicas: rows.results });
  }

  return null;
}
