import { authenticateRequest } from '../middleware/auth';
import { Env, errorResponse } from '../types';

export async function handleSignallingRoutes(
  request: Request,
  env: Env,
  path: string,
  url: URL,
): Promise<Response | null> {
  if (path !== '/v1/signalling/ws') return null;

  const auth = await authenticateRequest(request, env);
  if (auth instanceof Response) return auth;

  if (!env.SIGNALLING_ROOM) {
    return errorResponse(
      'SIGNALLING_UNAVAILABLE',
      'Signalling Durable Object is not bound in this environment.',
      503,
    );
  }

  const roomId = (url.searchParams.get('room') ?? '').trim();
  if (!roomId || roomId.length > 96) {
    return errorResponse('INVALID_ROOM', 'A valid room identifier is required.', 400);
  }

  // Authorize room access: personal/library room must have active membership.
  if (roomId.startsWith('lib_')) {
    const member = await env.DB.prepare(
      `SELECT role FROM library_members
       WHERE library_id = ? AND user_id = ? AND status = 'ACTIVE' LIMIT 1`,
    )
      .bind(roomId, auth.userId)
      .first();
    if (!member) {
      return errorResponse('FORBIDDEN', 'You are not an active member of this library.', 403);
    }
  } else if (roomId.startsWith('direct_')) {
    // Format: direct_<userLowId>_<userHighId> — strictly enforce accepted friendship.
    const match = roomId.match(/^direct_(usr_[a-f0-9]+)_(usr_[a-f0-9]+)$/);
    if (!match) {
      return errorResponse('INVALID_ROOM', 'Malformed direct signalling room identifier.', 400);
    }
    const [, userLowId, userHighId] = match;
    if (auth.userId !== userLowId && auth.userId !== userHighId) {
      return errorResponse('FORBIDDEN', 'Not authorized for this direct signalling room.', 403);
    }
    const friendship = await env.DB.prepare(
      `SELECT status FROM friendships
       WHERE user_low_id = ? AND user_high_id = ? AND status = 'ACCEPTED' LIMIT 1`,
    )
      .bind(userLowId, userHighId)
      .first();
    if (!friendship) {
      return errorResponse('FORBIDDEN', 'Direct signalling requires an accepted friendship.', 403);
    }
  } else {
    return errorResponse('INVALID_ROOM', 'Unsupported room prefix.', 400);
  }

  const stubId = env.SIGNALLING_ROOM.idFromName(roomId);
  const stub = env.SIGNALLING_ROOM.get(stubId);

  const forwardHeaders = new Headers(request.headers);
  forwardHeaders.set('x-kioku-user-id', auth.userId);
  forwardHeaders.set('x-kioku-device-id', auth.deviceId);

  return stub.fetch(new Request(request.url, { headers: forwardHeaders }));
}
