export type LibraryRole = 'OWNER' | 'EDITOR' | 'VIEWER';

export type SyncOpType =
  | 'LIBRARY_CREATED'
  | 'MEMBER_ADDED'
  | 'MEMBER_REMOVED'
  | 'MEDIA_ADDED'
  | 'MEDIA_DELETED'
  | 'ALBUM_CREATED'
  | 'ALBUM_UPDATED'
  | 'CAPTION_UPDATED';

const ALLOWED_OP_TYPES = new Set<string>([
  'LIBRARY_CREATED',
  'MEMBER_ADDED',
  'MEMBER_REMOVED',
  'MEDIA_ADDED',
  'MEDIA_DELETED',
  'ALBUM_CREATED',
  'ALBUM_UPDATED',
  'CAPTION_UPDATED',
]);

export function isValidSyncOpType(opType: string): opType is SyncOpType {
  return ALLOWED_OP_TYPES.has(opType);
}

export function canPerformOp(role: LibraryRole, opType: SyncOpType): boolean {
  switch (opType) {
    case 'LIBRARY_CREATED':
    case 'MEMBER_ADDED':
    case 'MEMBER_REMOVED':
      return role === 'OWNER';
    case 'MEDIA_ADDED':
    case 'MEDIA_DELETED':
    case 'ALBUM_CREATED':
    case 'ALBUM_UPDATED':
    case 'CAPTION_UPDATED':
      return role === 'OWNER' || role === 'EDITOR';
  }
}

export function canManageMembers(role: LibraryRole): boolean {
  return role === 'OWNER';
}

export function canWriteMedia(role: LibraryRole): boolean {
  return role === 'OWNER' || role === 'EDITOR';
}

/** Deterministic last-write-wins tie-breaker using (timestamp, opId). */
export function isOperationNewer(
  candidate: { createdAt: number; opId: string },
  existing: { createdAt: number; opId: string },
): boolean {
  if (candidate.createdAt !== existing.createdAt) {
    return candidate.createdAt > existing.createdAt;
  }
  return candidate.opId > existing.opId;
}
