export interface Env {
  DB: D1Database;
  // Activated in Phase 4 for ephemeral WebRTC SDP/ICE signalling.
  SIGNALLING_ROOM?: DurableObjectNamespace;
}

export interface AuthContext {
  userId: string;
  deviceId: string;
  sessionId: string;
  handle: string;
  entitlementTier: string;
}

export interface UserSummary {
  id: string;
  handle: string;
  displayName: string;
  friendCode: string;
  publicSignKey: string;
  publicBoxKey: string;
}

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'x-content-type-options': 'nosniff',
      'cache-control': 'no-store',
    },
  });
}

export function errorResponse(code: string, message: string, status: number): Response {
  return jsonResponse({ error: { code, message } }, status);
}
