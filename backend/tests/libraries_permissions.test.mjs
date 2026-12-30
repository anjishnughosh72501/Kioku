import assert from 'node:assert/strict';
import test from 'node:test';

import {
  canManageMembers,
  canPerformOp,
  canWriteMedia,
  isOperationNewer,
  isValidSyncOpType,
} from '../src/security/permissions.ts';

test('library roles enforce OWNER, EDITOR, and VIEWER permissions', () => {
  assert.equal(canManageMembers('OWNER'), true);
  assert.equal(canManageMembers('EDITOR'), false);
  assert.equal(canManageMembers('VIEWER'), false);

  assert.equal(canWriteMedia('OWNER'), true);
  assert.equal(canWriteMedia('EDITOR'), true);
  assert.equal(canWriteMedia('VIEWER'), false);

  assert.equal(canPerformOp('OWNER', 'MEMBER_REMOVED'), true);
  assert.equal(canPerformOp('EDITOR', 'MEMBER_REMOVED'), false);
  assert.equal(canPerformOp('EDITOR', 'MEDIA_ADDED'), true);
  assert.equal(canPerformOp('VIEWER', 'MEDIA_ADDED'), false);
  assert.equal(canPerformOp('VIEWER', 'CAPTION_UPDATED'), false);
  assert.equal(isValidSyncOpType('MEDIA_DELETED'), true);
  assert.equal(isValidSyncOpType('DROP_DATABASE'), false);
});

test('isOperationNewer resolves conflicting metadata deterministically', () => {
  assert.equal(
    isOperationNewer({ createdAt: 200, opId: 'op_a' }, { createdAt: 100, opId: 'op_z' }),
    true,
  );
  // Same timestamp breaks ties deterministically by opId.
  assert.equal(
    isOperationNewer({ createdAt: 100, opId: 'op_b' }, { createdAt: 100, opId: 'op_a' }),
    true,
  );
  assert.equal(
    isOperationNewer({ createdAt: 100, opId: 'op_a' }, { createdAt: 100, opId: 'op_a' }),
    false,
  );
});
