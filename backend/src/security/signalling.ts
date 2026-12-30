// Pure validation guard ensuring Cloudflare Durable Objects ONLY relay
// tiny ephemeral WebRTC signalling messages — NEVER media bytes.

export const MAX_SIGNALLING_MESSAGE_BYTES = 64 * 1024; // 64 KB hard ceiling

export type SignallingMessageType =
  | 'offer'
  | 'answer'
  | 'ice_candidate'
  | 'ping'
  | 'peer_online'
  | 'peer_offline'
  | 'error';

const CLIENT_ALLOWED_TYPES = new Set<string>([
  'offer',
  'answer',
  'ice_candidate',
  'ping',
]);

export interface ValidatedSignallingMessage {
  type: SignallingMessageType;
  targetDeviceId?: string;
  payload?: unknown;
}

export type ValidationResult =
  | { ok: true; message: ValidatedSignallingMessage }
  | { ok: false; code: string; reason: string };

export function validateSignallingMessage(raw: string): ValidationResult {
  const byteLength = new TextEncoder().encode(raw).byteLength;
  if (byteLength > MAX_SIGNALLING_MESSAGE_BYTES) {
    return {
      ok: false,
      code: 'PAYLOAD_TOO_LARGE',
      reason: 'Signalling messages must be <= 64 KB. Media bytes cannot be relayed through Cloudflare.',
    };
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    return { ok: false, code: 'INVALID_JSON', reason: 'Message must be valid JSON.' };
  }

  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return { ok: false, code: 'INVALID_FORMAT', reason: 'Message must be a JSON object.' };
  }

  const obj = parsed as Record<string, unknown>;
  const type = typeof obj.type === 'string' ? obj.type : '';
  if (!CLIENT_ALLOWED_TYPES.has(type)) {
    return {
      ok: false,
      code: 'DISALLOWED_TYPE',
      reason: `Unsupported or disallowed signalling message type: ${type}`,
    };
  }

  if (type !== 'ping') {
    const target = obj.targetDeviceId;
    if (typeof target !== 'string' || target.trim().length === 0 || target.length > 64) {
      return {
        ok: false,
        code: 'MISSING_TARGET',
        reason: 'targetDeviceId is required for SDP/ICE messages.',
      };
    }
    return {
      ok: true,
      message: {
        type: type as SignallingMessageType,
        targetDeviceId: target.trim(),
        payload: obj.payload,
      },
    };
  }

  return { ok: true, message: { type: 'ping' } };
}
