import { sha256Hex } from '../security/tokens';
import { AuthContext, Env, errorResponse } from '../types';

export async function authenticateRequest(
  request: Request,
  env: Env,
): Promise<AuthContext | Response> {
  const authHeader = request.headers.get('authorization');
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return errorResponse('UNAUTHORIZED', 'Missing bearer session token.', 401);
  }
  const rawToken = authHeader.slice(7).trim();
  if (rawToken.length < 16) {
    return errorResponse('UNAUTHORIZED', 'Invalid session token.', 401);
  }

  const tokenHash = await sha256Hex(rawToken);
  const now = Date.now();

  const row = await env.DB.prepare(
    `SELECT s.id AS session_id, s.user_id, s.device_id, s.expires_at, s.revoked_at,
            d.revoked_at AS device_revoked_at,
            u.handle, u.entitlement_tier
     FROM sessions s
     INNER JOIN users u ON u.id = s.user_id
     INNER JOIN devices d ON d.id = s.device_id
     WHERE s.token_hash = ?
     LIMIT 1`,
  )
    .bind(tokenHash)
    .first<{
      session_id: string;
      user_id: string;
      device_id: string;
      expires_at: number;
      revoked_at: number | null;
      device_revoked_at: number | null;
      handle: string;
      entitlement_tier: string;
    }>();

  if (!row || row.revoked_at !== null || row.device_revoked_at !== null || row.expires_at <= now) {
    return errorResponse('UNAUTHORIZED', 'Session expired or revoked.', 401);
  }

  return {
    sessionId: row.session_id,
    userId: row.user_id,
    deviceId: row.device_id,
    handle: row.handle,
    entitlementTier: row.entitlement_tier,
  };
}
