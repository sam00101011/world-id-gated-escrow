import { signRequest } from '@worldcoin/idkit-core/signing';

const WORLD_APP_ID = process.env.WORLD_APP_ID || '';
const WORLD_RP_ID = process.env.WORLD_RP_ID || '';
const RP_SIGNING_KEY = process.env.RP_SIGNING_KEY || '';

// Track verified arbiters (address → nullifier hash)
const verifiedArbiters = new Map<string, string>();

/**
 * Generate an RP signature for IDKit requests.
 * Called by the frontend/client to get signature params before requesting a proof.
 */
export function generateRPSignature(action: string) {
  if (!RP_SIGNING_KEY) {
    console.warn('⚠️ RP_SIGNING_KEY not set — returning dev mode signature');
    return {
      sig: '0x0',
      nonce: '0x' + Math.random().toString(16).slice(2),
      created_at: Math.floor(Date.now() / 1000),
      expires_at: Math.floor(Date.now() / 1000) + 300,
      app_id: WORLD_APP_ID,
      rp_id: WORLD_RP_ID,
    };
  }

  const { sig, nonce, createdAt, expiresAt } = signRequest(action, RP_SIGNING_KEY);

  return {
    sig,
    nonce,
    created_at: createdAt,
    expires_at: expiresAt,
    app_id: WORLD_APP_ID,
    rp_id: WORLD_RP_ID,
  };
}

/**
 * Verify a World ID proof server-side using the v4 API.
 */
export async function verifyWorldIdProof(proof: {
  merkle_root?: string;
  nullifier_hash?: string;
  nullifier?: string;
  proof: string;
  action: string;
  signal_hash?: string;
  nonce?: string;
  protocol_version?: string;
}): Promise<{ success: boolean; nullifier?: string }> {
  // Dev mode bypass when no app ID configured
  if (!WORLD_APP_ID || !WORLD_RP_ID) {
    console.warn('⚠️ World ID not configured — dev mode, accepting all proofs');
    return { success: true, nullifier: 'dev-mode-' + Date.now() };
  }

  const rpId = WORLD_RP_ID;
  const url = `https://developer.world.org/api/v4/verify/${rpId}`;

  try {
    const body: any = {
      action: proof.action,
      nonce: proof.nonce || '0x0',
    };

    // Support both v3 and v4 proof formats
    if (proof.protocol_version === '4.0') {
      body.protocol_version = '4.0';
      body.responses = [{
        identifier: 'orb',
        nullifier: proof.nullifier || proof.nullifier_hash,
        proof: proof.proof,
      }];
    } else {
      body.protocol_version = '3.0';
      body.responses = [{
        identifier: 'orb',
        merkle_root: proof.merkle_root,
        nullifier: proof.nullifier_hash || proof.nullifier,
        proof: proof.proof,
        signal_hash: proof.signal_hash || '0x00c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a4',
      }];
    }

    body.environment = 'staging'; // Use staging for testnet

    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });

    if (response.ok) {
      const data = await response.json();
      const nullifier = proof.nullifier || proof.nullifier_hash || '';
      return { success: true, nullifier };
    } else {
      const error = await response.text();
      console.error('World ID verification failed:', error);
      return { success: false };
    }
  } catch (error) {
    console.error('World ID verification error:', error);
    return { success: false };
  }
}

/**
 * Register an address as a verified arbiter after World ID proof.
 */
export function registerVerifiedArbiter(address: string, nullifier: string) {
  verifiedArbiters.set(address.toLowerCase(), nullifier);
  console.log(`✅ Arbiter ${address} verified with World ID`);
}

/**
 * Check if an address is a verified arbiter.
 */
export function isVerifiedArbiter(address: string): boolean {
  // Dev mode: accept all
  if (!WORLD_APP_ID) return true;
  return verifiedArbiters.has(address.toLowerCase());
}

/**
 * Get World ID config for the frontend.
 */
export function getWorldIdConfig() {
  return {
    app_id: WORLD_APP_ID,
    rp_id: WORLD_RP_ID,
    action: 'score-task',
    configured: !!WORLD_APP_ID && !!WORLD_RP_ID,
  };
}
