import { validateSignallingMessage } from '../security/signalling';

interface ConnectedPeer {
  userId: string;
  deviceId: string;
  socket: WebSocket;
}

/**
 * Ephemeral Cloudflare Durable Object for WebRTC SDP/ICE signalling.
 *
 * Strictly enforces message types and <= 64 KB size limit.
 * Never persists or relays media bytes.
 */
export class SignallingRoom {
  private readonly peers = new Map<string, ConnectedPeer>();

  constructor(_state: DurableObjectState) {}

  async fetch(request: Request): Promise<Response> {
    if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket') {
      return new Response('Expected WebSocket upgrade', { status: 426 });
    }

    const userId = request.headers.get('x-kioku-user-id') ?? '';
    const deviceId = request.headers.get('x-kioku-device-id') ?? '';
    if (!userId || !deviceId) {
      return new Response('Missing authenticated peer headers', { status: 401 });
    }

    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    server.accept();

    // Replace stale socket from the same device cleanly.
    const existing = this.peers.get(deviceId);
    if (existing) {
      try {
        existing.socket.close(1000, 'Replaced by newer connection');
      } catch {
        // ignore close errors
      }
    }

    const peer: ConnectedPeer = { userId, deviceId, socket: server };
    this.peers.set(deviceId, peer);

    // Notify existing peers of arrival and tell newcomer who is online.
    const onlinePeers: Array<{ userId: string; deviceId: string }> = [];
    for (const [id, other] of this.peers.entries()) {
      if (id === deviceId) continue;
      onlinePeers.push({ userId: other.userId, deviceId: other.deviceId });
      this.safeSend(other.socket, {
        type: 'peer_online',
        fromUserId: userId,
        fromDeviceId: deviceId,
      });
    }
    this.safeSend(server, {
      type: 'presence_snapshot',
      peers: onlinePeers,
    });

    server.addEventListener('message', (event) => {
      if (typeof event.data !== 'string') {
        this.safeSend(server, {
          type: 'error',
          code: 'BINARY_NOT_ALLOWED',
          reason: 'Binary payloads are forbidden on the signalling channel.',
        });
        return;
      }

      const result = validateSignallingMessage(event.data);
      if (!result.ok) {
        this.safeSend(server, {
          type: 'error',
          code: result.code,
          reason: result.reason,
        });
        return;
      }

      if (result.message.type === 'ping') {
        this.safeSend(server, { type: 'pong', ts: Date.now() });
        return;
      }

      const targetId = result.message.targetDeviceId!;
      const target = this.peers.get(targetId);
      if (!target) {
        this.safeSend(server, {
          type: 'error',
          code: 'PEER_OFFLINE',
          reason: 'Target device is not connected to signalling.',
          targetDeviceId: targetId,
        });
        return;
      }

      this.safeSend(target.socket, {
        type: result.message.type,
        fromUserId: userId,
        fromDeviceId: deviceId,
        payload: result.message.payload,
      });
    });

    const cleanup = () => {
      if (this.peers.get(deviceId)?.socket === server) {
        this.peers.delete(deviceId);
        for (const other of this.peers.values()) {
          this.safeSend(other.socket, {
            type: 'peer_offline',
            fromUserId: userId,
            fromDeviceId: deviceId,
          });
        }
      }
    };

    server.addEventListener('close', cleanup);
    server.addEventListener('error', cleanup);

    return new Response(null, { status: 101, webSocket: client });
  }

  private safeSend(socket: WebSocket, data: unknown): void {
    try {
      socket.send(JSON.stringify(data));
    } catch {
      // ignore send failures on closed sockets
    }
  }
}
