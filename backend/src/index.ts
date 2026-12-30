import { SignallingRoom } from './durable_objects/SignallingRoom';
import { handleAuthRoutes } from './routes/auth';
import { handleFriendRoutes } from './routes/friends';
import { handleLibraryRoutes } from './routes/libraries';
import { handleReplicaRoutes } from './routes/replicas';
import { handleSignallingRoutes } from './routes/signalling';
import { handleSyncAndManifestRoutes } from './routes/sync';
import { Env, errorResponse, jsonResponse } from './types';

export { SignallingRoom };

function withCors(response: Response): Response {
  const headers = new Headers(response.headers);
  headers.set('access-control-allow-origin', '*');
  headers.set('access-control-allow-methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
  headers.set('access-control-allow-headers', 'authorization, content-type');
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === 'OPTIONS') {
      return withCors(new Response(null, { status: 204 }));
    }

    const url = new URL(request.url);
    const path = url.pathname;

    try {
      if (path === '/v1/health' && request.method === 'GET') {
        return withCors(
          jsonResponse({
            status: 'ok',
            service: 'kioku-api',
            centralMediaStorage: false,
          }),
        );
      }

      const authResp = await handleAuthRoutes(request, env, path);
      if (authResp) return withCors(authResp);

      const friendResp = await handleFriendRoutes(request, env, path, url);
      if (friendResp) return withCors(friendResp);

      const libResp = await handleLibraryRoutes(request, env, path);
      if (libResp) return withCors(libResp);

      const syncResp = await handleSyncAndManifestRoutes(request, env, path, url);
      if (syncResp) return withCors(syncResp);

      const replicaResp = await handleReplicaRoutes(request, env, path, url);
      if (replicaResp) return withCors(replicaResp);

      const sigResp = await handleSignallingRoutes(request, env, path, url);
      if (sigResp) return sigResp; // WebSocket 101 upgrades must not be wrapped withCors.

      return withCors(errorResponse('NOT_FOUND', 'Route not found.', 404));
    } catch {
      // Never leak stack traces, secrets, or SQL internals to clients.
      return withCors(errorResponse('INTERNAL_ERROR', 'An unexpected server error occurred.', 500));
    }
  },
};
