import { ethers } from 'ethers';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import { dirname, join } from 'path';

const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);

const ABI = JSON.parse(
  readFileSync(join(__dirname, '..', 'abi', 'ThresholdGatedDrainERC20.json'), 'utf-8')
);

// ERC20 minimal ABI for approve
const ERC20_ABI = [
  'function approve(address spender, uint256 amount) external returns (bool)',
  'function allowance(address owner, address spender) external view returns (uint256)',
  'function balanceOf(address account) external view returns (uint256)',
];

let _provider: ethers.JsonRpcProvider;
let _signer: ethers.Wallet;
let _contract: ethers.Contract;
let _usdc: ethers.Contract;

export function getProvider(): ethers.JsonRpcProvider {
  if (!_provider) {
    _provider = new ethers.JsonRpcProvider(
      process.env.BASE_RPC_URL || 'https://sepolia.base.org'
    );
  }
  return _provider;
}

export function getSigner(): ethers.Wallet {
  if (!_signer) {
    if (!process.env.DEPLOYER_PRIVATE_KEY) throw new Error('DEPLOYER_PRIVATE_KEY not set');
    _signer = new ethers.Wallet(process.env.DEPLOYER_PRIVATE_KEY, getProvider());
  }
  return _signer;
}

let _arbiterSigner: ethers.Wallet;

export function getArbiterSigner(): ethers.Wallet {
  if (!_arbiterSigner) {
    if (!process.env.ARBITER_PRIVATE_KEY) throw new Error('ARBITER_PRIVATE_KEY not set');
    _arbiterSigner = new ethers.Wallet(process.env.ARBITER_PRIVATE_KEY, getProvider());
  }
  return _arbiterSigner;
}

export function getArbiterAddress(): string {
  return getArbiterSigner().address;
}

export function getContract(): ethers.Contract {
  if (!_contract) {
    if (!process.env.THRESHOLD_CONTRACT_ADDRESS) throw new Error('THRESHOLD_CONTRACT_ADDRESS not set');
    _contract = new ethers.Contract(process.env.THRESHOLD_CONTRACT_ADDRESS, ABI, getSigner());
  }
  return _contract;
}

export function getUSDC(): ethers.Contract {
  if (!_usdc) {
    const addr = process.env.USDC_ADDRESS || '0x036CbD53842c5426634e7929541eC2318f3dCF7e';
    _usdc = new ethers.Contract(addr, ERC20_ABI, getSigner());
  }
  return _usdc;
}

/**
 * Approve USDC spending if needed, then deposit into escrow
 */
export async function deposit(
  id: string,
  beneficiary: string,
  arbiter: string,
  operator: string,
  threshold: number,
  deadline: number,
  feeBps: number,
  amount: bigint
): Promise<string> {
  const contract = getContract();
  const usdc = getUSDC();
  const contractAddr = process.env.THRESHOLD_CONTRACT_ADDRESS!;

  // Check allowance and approve if needed
  const currentAllowance = await usdc.allowance(getSigner().address, contractAddr);
  if (currentAllowance < amount) {
    console.log(`Approving USDC spend: ${amount}`);
    const approveTx = await usdc.approve(contractAddr, amount);
    await approveTx.wait();
    console.log(`Approved: ${approveTx.hash}`);
  }

  const tx = await contract.deposit(id, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount);
  const receipt = await tx.wait();
  console.log(`Deposit tx: ${tx.hash}`);
  return tx.hash;
}

/**
 * Score a task (arbiter only)
 */
export async function score(depositor: string, id: string, value: number): Promise<string> {
  const contract = getContract();
  const tx = await contract.score(depositor, id, value);
  await tx.wait();
  console.log(`Score tx: ${tx.hash}`);
  return tx.hash;
}

export async function scoreAsArbiter(depositor: string, id: string, value: number): Promise<string> {
  const arbiter = getArbiterSigner();
  const contract = new ethers.Contract(
    process.env.THRESHOLD_CONTRACT_ADDRESS!,
    ABI,
    arbiter
  );
  const tx = await contract.score(depositor, id, value);
  await tx.wait();
  console.log(`Score tx (arbiter ${arbiter.address}): ${tx.hash}`);
  return tx.hash;
}

/**
 * Refund a task (depositor only, after deadline)
 */
export async function refund(id: string): Promise<string> {
  const contract = getContract();
  const tx = await contract.refund(id);
  await tx.wait();
  console.log(`Refund tx: ${tx.hash}`);
  return tx.hash;
}

/**
 * Withdraw pending balance to signer
 */
export async function withdraw(): Promise<string> {
  const contract = getContract();
  const tx = await contract.withdraw();
  await tx.wait();
  console.log(`Withdraw tx: ${tx.hash}`);
  return tx.hash;
}

/**
 * Withdraw pending balance to a specific recipient
 */
export async function withdrawTo(recipient: string): Promise<string> {
  const contract = getContract();
  const tx = await contract.withdrawTo(recipient);
  await tx.wait();
  console.log(`WithdrawTo tx: ${tx.hash}`);
  return tx.hash;
}

/**
 * Check pending withdrawal balance
 */
export async function balanceOf(account: string): Promise<bigint> {
  const contract = getContract();
  return contract.balanceOf(account);
}

/**
 * Generate a random bytes32 deal ID
 */
export function generateDealId(): string {
  return ethers.hexlify(ethers.randomBytes(32));
}
