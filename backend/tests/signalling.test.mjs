import assert from 'node:assert/strict';
import test from 'node:test';

import {
  MAX_SIGNALLING_MESSAGE_BYTES,
  validateSignallingMessage,
} from '../src/security/signalling.ts';

test('accepts valid offer, answer, ice_candidate, and ping messages', () => {
  const offer = validateSignallingMessage(
    JSON.stringify({ type: 'offer', targetDeviceId: 'dev_abc', payload: { sdp: 'v=0...' } }),
  );
  assert.equal(offer.ok, true);
  assert.equal(offer.message.type, 'offer');

  const ice = validateSignallingMessage(
    JSON.stringify({ type: 'ice_candidate', targetDeviceId: 'dev_abc', payload: { candidate: '...' } }),
  );
  assert.equal(ice.ok, true);

  const ping = validateSignallingMessage(JSON.stringify({ type: 'ping' }));
  assert.equal(ping.ok, true);
});

test('rejects oversized payloads so media bytes cannot be relayed through Cloudflare', () => {
  const huge = JSON.stringify({
    type: 'offer',
    targetDeviceId: 'dev_abc',
    payload: 'x'.repeat(MAX_SIGNALLING_MESSAGE_BYTES + 100),
  });
  const res = validateSignallingMessage(huge);
  assert.equal(res.ok, false);
  assert.equal(res.code, 'PAYLOAD_TOO_LARGE');
});

test('rejects disallowed message types, missing target, and invalid JSON', () => {
  const media = validateSignallingMessage(
    JSON.stringify({ type: 'media_chunk', targetDeviceId: 'dev_abc', payload: 'AAAA' }),
  );
  assert.equal(media.ok, false);
  assert.equal(media.code, 'DISALLOWED_TYPE');

  const noTarget = validateSignallingMessage(
    JSON.stringify({ type: 'answer', payload: { sdp: 'v=0...' } }),
  );
  assert.equal(noTarget.ok, false);
  assert.equal(noTarget.code, 'MISSING_TARGET');

  const badJson = validateSignallingMessage('{not-json');
  assert.equal(badJson.ok, false);
  assert.equal(badJson.code, 'INVALID_JSON');
});
