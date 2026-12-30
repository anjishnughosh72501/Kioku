export interface ReplicaCandidate {
  userId: string;
  deviceId: string;
  available: boolean;
  isReachable: boolean;
  lastVerifiedAt: number;
}

/**
 * Selects and ranks peers able to serve a requested variant.
 * Never returns peers that do not actually possess the variant (`available === true`).
 */
export function selectRankedPeers(candidates: ReplicaCandidate[]): ReplicaCandidate[] {
  return candidates
    .filter((c) => c.available)
    .sort((a, b) => {
      if (a.isReachable !== b.isReachable) return a.isReachable ? -1 : 1;
      return b.lastVerifiedAt - a.lastVerifiedAt;
    });
}
