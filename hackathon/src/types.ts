export interface Task {
  id: string;          // bytes32 deal ID
  description: string;
  depositor: string;   // address
  beneficiary: string; // address (agent doing the work)
  arbiter: string;     // address (World ID verified human)
  amount: bigint;      // USDC amount (6 decimals)
  threshold: number;   // 0-100
  deadline: number;    // unix timestamp
  status: 'pending' | 'active' | 'scored' | 'refunded';
}

export interface ScoreResult {
  taskId: string;
  score: number;
  passed: boolean;
}

export interface WorldIdProof {
  merkle_root: string;
  nullifier_hash: string;
  proof: string;
  verification_level: string;
}
