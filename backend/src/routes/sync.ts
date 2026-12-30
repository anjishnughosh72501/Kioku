import { authenticateRequest } from '../middleware/auth';
import { canPerformOp, canWriteMedia, isValidSyncOpType } from '../security/permissions';
import { Env, errorResponse, jsonResponse } from '../types';
import { getActiveMembership } from './libraries';

export async function handleSyncAndManifestRoutes(
  request: Request,
  env: Env,
  path: string,
  url: URL,
): Promise<Response | null> {
  const opsMatch = path.match(/^\/v1\/libraries\/([^/]+)\/ops$/);
  const mediaMatch = path.match(/^\/v1\/libraries\/([^/]+)\/media$/);
  if (!opsMatch && !mediaMatch) return null;

  const auth = await authenticateRequest(request, env);
  if (auth instanceof Response) return auth;

  // Append-only idempotent sync operation log.
  if (opsMatch) {
    const libId = decodeURIComponent(opsMatch[1]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership) return errorResponse('FORBIDDEN', 'Active membership required.', 403);

    if (request.method === 'GET') {
      const afterSeq = Number.parseInt(url.searchParams.get('afterSeq') ?? '0', 10) || 0;
      const limit = Math.min(Number.parseInt(url.searchParams.get('limit') ?? '100', 10) || 100, 500);
      const rows = await env.DB.prepare(
        `SELECT seq, op_id, library_id, user_id, device_id, op_type, payload_enc, created_at
         FROM sync_operations
         WHERE library_id = ? AND seq > ?
         ORDER BY seq ASC LIMIT ?`,
      )
        .bind(libId, afterSeq, limit)
        .all();
      return jsonResponse({ ops: rows.results });
    }

    if (request.method === 'POST') {
      const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
      const opId = String(body?.opId ?? '').trim();
      const opType = String(body?.opType ?? '').trim().toUpperCase();
      const payloadEnc = String(body?.payloadEnc ?? '{}');
      const createdAt = typeof body?.createdAt === 'number' ? body.createdAt : Date.now();

      if (!opId || opId.length > 96) {
        return errorResponse('INVALID_OP', 'A valid opId is required.', 400);
      }
      if (!isValidSyncOpType(opType)) {
        return errorResponse('INVALID_OP_TYPE', `Unsupported opType: ${opType}`, 400);
      }
      if (!canPerformOp(membership.role, opType)) {
        return errorResponse('FORBIDDEN', `Role ${membership.role} cannot emit ${opType}.`, 403);
      }

      await env.DB.prepare(
        `INSERT OR IGNORE INTO sync_operations (op_id, library_id, user_id, device_id, op_type, payload_enc, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      )
        .bind(opId, libId, auth.userId, auth.deviceId, opType, payloadEnc, createdAt)
        .run();

      return jsonResponse({ ok: true, opId }, 201);
    }
  }

  // Logical media manifests & variant descriptors (NEVER media bytes).
  if (mediaMatch) {
    const libId = decodeURIComponent(mediaMatch[1]);
    const membership = await getActiveMembership(env, libId, auth.userId);
    if (!membership) return errorResponse('FORBIDDEN', 'Active membership required.', 403);

    if (request.method === 'GET') {
      const media = await env.DB.prepare(
        `SELECT media_id, library_id, uploader_user_id, kind, created_at, deleted_at
         FROM media_manifests WHERE library_id = ? ORDER BY created_at DESC`,
      )
        .bind(libId)
        .all();
      const variants = await env.DB.prepare(
        `SELECT vm.* FROM variant_manifests vm
         INNER JOIN media_manifests mm ON mm.media_id = vm.media_id
         WHERE mm.library_id = ?`,
      )
        .bind(libId)
        .all();
      return jsonResponse({ media: media.results, variants: variants.results });
    }

    if (request.method === 'POST') {
      if (!canWriteMedia(membership.role)) {
        return errorResponse('FORBIDDEN', 'Viewers cannot publish media manifests.', 403);
      }
      const body = (await request.json().catch(() => null)) as Record<string, unknown> | null;
      const mediaId = String(body?.mediaId ?? '').trim();
      const kind = String(body?.kind ?? 'image');
      const rawVariants = (body?.variants as Array<Record<string, unknown>>) ?? [];

      if (!mediaId || (kind !== 'image' && kind !== 'video')) {
        return errorResponse('INVALID_MANIFEST', 'Valid mediaId and kind (image|video) required.', 400);
      }

      const now = Date.now();
      const stmts: D1PreparedStatement[] = [
        env.DB.prepare(
          `INSERT OR IGNORE INTO media_manifests (media_id, library_id, uploader_user_id, kind, created_at, deleted_at)
           VALUES (?, ?, ?, ?, ?, NULL)`,
        ).bind(mediaId, libId, auth.userId, kind, now),
      ];

      for (const v of rawVariants) {
        const variantId = String(v.variantId ?? '').trim();
        const quality = String(v.quality ?? '').toUpperCase();
        const contentHash = String(v.contentHash ?? '').trim();
        const sizeBytes = Number(v.sizeBytes ?? 0);
        const mime = String(v.mime ?? 'application/octet-stream');
        const ext = String(v.extension ?? '');
        if (!variantId || !contentHash || !['LOW', 'REGULAR', 'ORIGINAL'].includes(quality)) {
          continue;
        }
        stmts.push(
          env.DB.prepare(
            `INSERT OR IGNORE INTO variant_manifests
             (variant_id, media_id, quality, content_hash, size_bytes, mime, extension, width, height, generation_version)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          ).bind(
            variantId,
            mediaId,
            quality,
            contentHash,
            sizeBytes,
            mime,
            ext,
            typeof v.width === 'number' ? v.width : null,
            typeof v.height === 'number' ? v.height : null,
            typeof v.generationVersion === 'number' ? v.generationVersion : 1,
          ),
        );
        stmts.push(
          env.DB.prepare(
            `INSERT INTO replicas (variant_id, user_id, device_id, available, last_verified_at)
             VALUES (?, ?, ?, 1, ?)
             ON CONFLICT(variant_id, user_id, device_id) DO UPDATE SET available = 1, last_verified_at = excluded.last_verified_at`,
          ).bind(variantId, auth.userId, auth.deviceId, now),
        );
      }

      await env.DB.batch(stmts);
      return jsonResponse({ ok: true, mediaId }, 201);
    }
  }

  return null;
}
