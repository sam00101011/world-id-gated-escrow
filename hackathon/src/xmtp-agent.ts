import { deposit, scoreAsArbiter, balanceOf, withdraw, generateDealId, getSigner, getArbiterAddress } from './contract.js';
import { isVerifiedArbiter } from './world-id.js';
import type { Task } from './types.js';

// Local task store (shared with x402-server via reference if needed)
const tasks = new Map<string, Task>();

/**
 * Start the XMTP agent bot.
 * Listens for DMs and handles task lifecycle commands.
 */
export async function startXmtpAgent(): Promise<void> {
  const botKey = process.env.XMTP_BOT_KEY;
  if (!botKey) {
    console.warn('XMTP_BOT_KEY not set — XMTP agent disabled');
    return;
  }

  try {
    const { Client, encodeText } = await import('@xmtp/node-sdk');
    const { privateKeyToAccount } = await import('viem/accounts');
    const { toBytes, toHex } = await import('viem');

    const account = privateKeyToAccount(botKey as `0x${string}`);

    // XMTP v6 Signer: signMessage takes a string
    const signer = {
      type: 'EOA' as const,
      getIdentifier: () => ({
        identifierKind: 'Ethereum' as const,
        identifier: account.address.toLowerCase(),
      }),
      signMessage: async (message: string) => {
        const signature = await account.signMessage({ message });
        return toBytes(signature);
      },
    };

    const client = await Client.create(signer as any, { env: 'dev' } as any);

    console.log(`XMTP agent started!`);
    console.log(`Bot address: ${account.address}`);
    console.log(`Send a DM on XMTP (dev network) to interact.`);
    console.log(`Commands: "post task: <desc>", "score <id> <value>", "status <id>", "balance", "withdraw"`);

    // Sync conversations
    await client.conversations.sync();

    // Stream all messages
    const stream = await client.conversations.streamAllMessages();

    for await (const message of stream) {
      try {
        // Skip our own messages
        if (message.senderInboxId === client.inboxId) continue;

        const content = typeof message.content === 'string'
          ? message.content
          : String(message.content);

        if (!content) continue;

        const senderInboxId = message.senderInboxId;
        console.log(`XMTP message from ${senderInboxId}: ${content}`);

        const response = await handleCommand(content.trim(), senderInboxId);

        // Reply to the conversation
        const conversation = await client.conversations.getConversationById(message.conversationId);
        if (conversation) {
          await conversation.send(encodeText(response));
        }
      } catch (err) {
        console.error('Error handling XMTP message:', err);
      }
    }
  } catch (err) {
    console.error('XMTP agent error:', err);
    console.warn('XMTP agent failed to start. REST API still available.');
  }
}

// Track which XMTP inboxId is authorized as the arbiter.
// Set after challenge-response proves wallet ownership.
let authorizedArbiterInboxId: string | null = null;

// Pending challenge for arbiter registration (sign-to-prove-wallet-ownership).
let pendingArbiterChallenge: { inboxId: string; nonce: string; timestamp: number } | null = null;

/**
 * Handle a command string and return a response message.
 * senderInboxId identifies the XMTP user who sent the message.
 */
async function handleCommand(input: string, senderInboxId: string): Promise<string> {
  const lower = input.toLowerCase();

  // ─── POST TASK ───
  if (lower.startsWith('post task:') || lower.startsWith('create task:')) {
    const description = input.slice(input.indexOf(':') + 1).trim();
    if (!description) return '⚠️ Please provide a task description.\nUsage: post task: <description>';

    try {
      const id = generateDealId();
      const signer = getSigner();
      const arbiterAddr = getArbiterAddress();
      const amount = BigInt(10000); // 0.01 USDC
      const threshold = 70;
      const deadline = Math.floor(Date.now() / 1000) + 86400; // 24h

      // Depositor = bot wallet, beneficiary = bot wallet (or XMTP sender), arbiter = dedicated arbiter key
      const txHash = await deposit(
        id, signer.address, arbiterAddr, '0x0000000000000000000000000000000000000000',
        threshold, deadline, 0, amount
      );

      const task: Task = {
        id,
        description,
        depositor: signer.address,
        beneficiary: signer.address,
        arbiter: arbiterAddr,
        amount,
        threshold,
        deadline,
        status: 'active',
      };
      tasks.set(id, task);

      return [
        `✅ Task created!`,
        `📋 ID: ${id}`,
        `📝 Description: ${description}`,
        `💰 Amount: 0.01 USDC`,
        `🎯 Threshold: ${threshold}/100`,
        `⏰ Deadline: ${new Date(deadline * 1000).toISOString()}`,
        `🔗 Tx: ${txHash}`,
        ``,
        `To score: score ${id} <0-100>`,
      ].join('\n');
    } catch (err) {
      return `❌ Failed to create task: ${(err as Error).message}`;
    }
  }

  // ─── REGISTER ARBITER ───
  // To bind their XMTP identity, the arbiter must prove they control the
  // arbiter wallet by signing a challenge. Flow:
  //   1. DM "register arbiter" → bot returns a challenge nonce
  //   2. DM "verify <signature>" → bot recovers the signer and checks
  //      it matches the configured arbiter address
  if (lower === 'register arbiter') {
    const arbiterAddr = getArbiterAddress();
    if (!isVerifiedArbiter(arbiterAddr)) {
      return '⚠️ The arbiter address (' + arbiterAddr + ') must be World ID verified first.\nUse the REST API: POST /verify-world-id';
    }
    // Generate a challenge nonce for this registration attempt
    const nonce = '0x' + Array.from(crypto.getRandomValues(new Uint8Array(16)))
      .map(b => b.toString(16).padStart(2, '0')).join('');
    pendingArbiterChallenge = { inboxId: senderInboxId, nonce, timestamp: Date.now() };
    return [
      `🔑 Arbiter registration challenge:`,
      ``,
      `Sign this message with the arbiter wallet (${arbiterAddr}):`,
      `"ThresholdGatedDrain arbiter registration: ${nonce}"`,
      ``,
      `Then reply: verify <signature>`,
      ``,
      `(Challenge expires in 5 minutes)`,
    ].join('\n');
  }

  // ─── VERIFY ARBITER SIGNATURE ───
  if (lower.startsWith('verify ')) {
    if (!pendingArbiterChallenge) {
      return '⚠️ No pending registration challenge. Send "register arbiter" first.';
    }
    if (pendingArbiterChallenge.inboxId !== senderInboxId) {
      return '⚠️ This challenge was issued to a different XMTP user.';
    }
    if (Date.now() - pendingArbiterChallenge.timestamp > 5 * 60 * 1000) {
      pendingArbiterChallenge = null;
      return '⚠️ Challenge expired. Send "register arbiter" to get a new one.';
    }

    const signature = input.slice(7).trim();
    const arbiterAddr = getArbiterAddress();
    const challengeMessage = `ThresholdGatedDrain arbiter registration: ${pendingArbiterChallenge.nonce}`;

    try {
      const { ethers } = await import('ethers');
      const recovered = ethers.verifyMessage(challengeMessage, signature);
      if (recovered.toLowerCase() !== arbiterAddr.toLowerCase()) {
        return `⚠️ Signature does not match arbiter wallet.\nExpected: ${arbiterAddr}\nRecovered: ${recovered}`;
      }

      authorizedArbiterInboxId = senderInboxId;
      pendingArbiterChallenge = null;
      return `✅ Arbiter identity verified and registered.\nYour XMTP identity is now bound to wallet ${arbiterAddr}.\nYou can now use: score <taskId> <0-100>`;
    } catch (err) {
      return `❌ Invalid signature: ${(err as Error).message}`;
    }
  }

  // ─── SCORE ───
  // Only the registered arbiter XMTP identity can trigger scoring.
  // This binds the on-chain arbiter wallet to a specific XMTP user.
  if (lower.startsWith('score ')) {
    // Gate 1: sender must be the registered arbiter
    if (!authorizedArbiterInboxId) {
      return '⚠️ No arbiter registered. The arbiter must DM "register arbiter" first.';
    }
    if (senderInboxId !== authorizedArbiterInboxId) {
      return '⚠️ Only the registered arbiter can score tasks.\nYour XMTP identity does not match the authorized arbiter.';
    }

    const parts = input.split(/\s+/);
    if (parts.length < 3) return '⚠️ Usage: score <taskId> <value 0-100>';

    const taskId = parts[1];
    const value = parseInt(parts[2]);

    if (isNaN(value) || value < 0 || value > 100) {
      return '⚠️ Score must be 0-100';
    }

    const task = tasks.get(taskId);
    if (!task) return `⚠️ Task ${taskId} not found`;

    // Gate 2: arbiter address must be World ID verified
    const arbiterAddr = getArbiterAddress();
    if (!isVerifiedArbiter(arbiterAddr)) {
      return '⚠️ The arbiter address (' + arbiterAddr + ') is not World ID verified.';
    }

    try {
      const txHash = await scoreAsArbiter(task.depositor, taskId, value);
      task.status = 'scored';
      const passed = value >= task.threshold;

      return [
        `✅ Task scored!`,
        `📋 ID: ${taskId}`,
        `📊 Score: ${value}/100 (threshold: ${task.threshold})`,
        `${passed ? '🎉 PASSED — funds released to beneficiary!' : '❌ FAILED — funds returned to depositor'}`,
        `🔗 Tx: ${txHash}`,
      ].join('\n');
    } catch (err) {
      return `❌ Failed to score: ${(err as Error).message}`;
    }
  }

  // ─── STATUS ───
  if (lower.startsWith('status ')) {
    const taskId = input.split(/\s+/)[1];
    const task = tasks.get(taskId);
    if (!task) return `⚠️ Task ${taskId} not found`;

    return [
      `📋 Task: ${taskId}`,
      `📝 ${task.description}`,
      `💰 Amount: ${Number(task.amount) / 1e6} USDC`,
      `🎯 Threshold: ${task.threshold}/100`,
      `👤 Depositor: ${task.depositor}`,
      `🤖 Beneficiary: ${task.beneficiary}`,
      `⚖️ Arbiter: ${task.arbiter}`,
      `📊 Status: ${task.status}`,
      `⏰ Deadline: ${new Date(task.deadline * 1000).toISOString()}`,
    ].join('\n');
  }

  // ─── BALANCE ───
  if (lower === 'balance') {
    try {
      const signer = getSigner();
      const balance = await balanceOf(signer.address);
      return `💰 Pending balance: ${Number(balance) / 1e6} USDC`;
    } catch (err) {
      return `❌ Failed to check balance: ${(err as Error).message}`;
    }
  }

  // ─── WITHDRAW ───
  if (lower === 'withdraw') {
    try {
      const txHash = await withdraw();
      return `✅ Withdrawal complete!\n🔗 Tx: ${txHash}`;
    } catch (err) {
      return `❌ Failed to withdraw: ${(err as Error).message}`;
    }
  }

  // ─── HELP ───
  return [
    `🤖 ThresholdGatedDrain Bot — Commands:`,
    ``,
    `📌 post task: <description>    — Create a new escrowed task`,
    `🔑 register arbiter           — Start arbiter registration (challenge-response)`,
    `✍️  verify <signature>          — Complete registration with signed challenge`,
    `📊 score <taskId> <0-100>     — Score a task (registered arbiter only)`,
    `📋 status <taskId>            — Check task status`,
    `💰 balance                    — Check pending withdrawal balance`,
    `💸 withdraw                   — Withdraw pending funds`,
    `❓ help                       — Show this message`,
  ].join('\n');
}
