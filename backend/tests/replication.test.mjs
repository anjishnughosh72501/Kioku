import assert from 'node:assert/strict';
import test from 'node:test';

import { selectRankedPeers } from '../src/security/replication.ts';

test('selectRankedPeers excludes unavailable peers and prefers reachable ones', () => {
  const ranked = selectRankedPeers([
    { userId: 'u_orig', deviceId: 'd1', available: true, isReachable: false, lastVerifiedAt: 500 },
    { userId: 'u_none', deviceId: 'd2', available: false, isReachable: true, lastVerifiedAt: 999 },
    { userId: 'u_peer_old', deviceId: 'd3', available: true, isReachable: true, lastVerifiedAt: 100 },
    { userId: 'u_peer_new', deviceId: 'd4', available: true, isReachable: true, lastVerifiedAt: 300 },
  ]);

  assert.deepEqual(
    ranked.map((r) => r.deviceId),
    ['d4', 'd3', 'd1'],
  );
});
