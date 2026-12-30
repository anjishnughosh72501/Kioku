import assert from 'node:assert/strict';
import test from 'node:test';

import {
  canonicalUserPair,
  constantTimeEqual,
  generateFriendCode,
  generateOpaqueToken,
  hashPassword,
  isExpired,
  normalizeFriendCode,
  sha256Hex,
  verifyPassword,
} from '../src/security/tokens.ts';

test('generateFriendCode and normalizeFriendCode work consistently', () => {
  const code = generateFriendCode();
  assert.match(code, /^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/);
  assert.equal(normalizeFriendCode(code.toLowerCase().replace('-', '')), code);
  assert.throws(() => normalizeFriendCode('SHORT'));
  assert.throws(() => normalizeFriendCode('WAY-TOO-LONG-123'));
});

test('hashPassword and verifyPassword authenticate with PBKDF2-SHA256', async () => {
  const hash = await hashPassword('CorrectHorseBattery99!');
  assert.equal(await verifyPassword('CorrectHorseBattery99!', hash), true);
  assert.equal(await verifyPassword('WrongPassword123!', hash), false);
  assert.equal(await verifyPassword('CorrectHorseBattery99!', 'invalid'), false);
});

test('sha256Hex and opaque tokens behave securely', async () => {
  const t1 = generateOpaqueToken(32);
  const t2 = generateOpaqueToken(32);
  assert.notEqual(t1, t2);
  assert.equal(t1.length, 64);

  const h1 = await sha256Hex(t1);
  const h2 = await sha256Hex(t1);
  assert.equal(h1, h2);
  assert.equal(h1.length, 64);
  assert.equal(constantTimeEqual(h1, h2), true);
  assert.equal(constantTimeEqual(h1, await sha256Hex(t2)), false);
});

test('canonicalUserPair enforces symmetric duplicate prevention and blocks self-requests', () => {
  const [low1, high1] = canonicalUserPair('usr_b', 'usr_a');
  const [low2, high2] = canonicalUserPair('usr_a', 'usr_b');
  assert.equal(low1, 'usr_a');
  assert.equal(high1, 'usr_b');
  assert.deepEqual([low1, high1], [low2, high2]);
  assert.throws(() => canonicalUserPair('usr_a', 'usr_a'));
});

test('isExpired rejects expired and boundary timestamps', () => {
  const now = 1_700_000_000_000;
  assert.equal(isExpired(now - 1, now), true);
  assert.equal(isExpired(now, now), true);
  assert.equal(isExpired(now + 1000, now), false);
});
