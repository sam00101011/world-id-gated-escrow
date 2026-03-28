import express from 'express';
import { deposit as contractDeposit, scoreAsArbiter, getSigner, getArbiterAddress } from './contract.js';
import { generateRPSignature, verifyWorldIdProof, registerVerifiedArbiter, isVerifiedArbiter, getWorldIdConfig } from './world-id.js';
import type { Task } from './types.js';

// In-memory task store
const tasks = new Map<string, Task>();

// x402 middleware setup
async function setupX402Middleware(app: express.Express) {
  try {
    const { paymentMiddleware, x402ResourceServer } = await import('@x402/express');
    const { ExactEvmScheme } = await import('@x402/evm/exact/server');
    const { HTTPFacilitatorClient } = await import('@x402/core/server');

    const evmAddress = process.env.EVM_ADDRESS as `0x${string}`;
    const facilitatorUrl = process.env.FACILITATOR_URL || 'https://x402.org/facilitator';

    if (!evmAddress) {
      console.warn('⚠️ EVM_ADDRESS not set — x402 middleware disabled');
      return false;
    }

    const facilitatorClient = new HTTPFacilitatorClient({ url: facilitatorUrl });

    app.use(
      paymentMiddleware(
        {
          'POST /task': {
            accepts: [{
              scheme: 'exact',
              price: '$0.01',
              network: 'eip155:84532',
              payTo: evmAddress,
            }],
            description: 'Create a threshold-gated escrow task',
            mimeType: 'application/json',
          },
        },
        new x402ResourceServer(facilitatorClient)
          .register('eip155:84532', new ExactEvmScheme()),
      ),
    );

    console.log('✅ x402 middleware active — POST /task requires $0.01 USDC payment');
    return true;
  } catch (err) {
    console.warn('⚠️ x402 middleware failed to initialize:', (err as Error).message);
    console.warn('   POST /task will be open (no payment required)');
    return false;
  }
}

export async function createServer() {
  const app = express();
  app.use(express.json());

  // Wire x402 BEFORE route definitions so it intercepts POST /task
  const x402Active = await setupX402Middleware(app);

  // ─── Health ────────────────────────────────────────────
  app.get('/', (_req, res) => {
    res.json({
      name: 'ThresholdGatedDrain Hackathon',
      contract: process.env.THRESHOLD_CONTRACT_ADDRESS || 'not set',
      worldId: getWorldIdConfig(),
      endpoints: {
        'GET /tasks': 'List all tasks (free)',
        'GET /task/:id': 'Get task details (free)',
        'POST /task': x402Active ? 'Create a new task (x402 protected — $0.01 USDC)' : 'Create a new task (x402 not active — open)',
        'POST /score': 'Score a task (World ID verified arbiter only)',
        'POST /verify-world-id': 'Verify World ID proof to become an arbiter',
        'GET /world-id/config': 'Get World ID config for frontend',
        'GET /world-id/rp-signature': 'Get RP signature for IDKit',
      },
    });
  });

  // ─── List tasks ────────────────────────────────────────
  app.get('/tasks', (_req, res) => {
    const allTasks = Array.from(tasks.values()).map(t => ({ ...t, amount: t.amount.toString() }));
    res.json({ tasks: allTasks, count: allTasks.length });
  });

  // ─── Get task ──────────────────────────────────────────
  app.get('/task/:id', (req, res) => {
    const task = tasks.get(req.params.id);
    if (!task) return res.status(404).json({ error: 'Task not found' });
    res.json({ ...task, amount: task.amount.toString() });
  });

  // ─── Create task ───────────────────────────────────────
  app.post('/task', async (req, res) => {
    try {
      const { description, beneficiary, arbiter, threshold, deadline, amount, feeBps, operator } = req.body;

      if (!description || !beneficiary || !arbiter || !amount) {
        return res.status(400).json({ error: 'Missing required fields: description, beneficiary, arbiter, amount' });
      }

      // Generate deal ID from description hash
      const id = '0x' + Buffer.from(
        new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(description + Date.now())))
      ).toString('hex').slice(0, 64);

      const task: Task = {
        id,
        description,
        depositor: '', // Will be set after on-chain deposit
        beneficiary,
        arbiter,
        amount: BigInt(amount),
        threshold: threshold || 70,
        deadline: deadline || Math.floor(Date.now() / 1000) + 3600,
        status: 'pending',
      };

      // Deposit on-chain
      // contract calls handled by imported functions
      const txHash = await contractDeposit(
        id,
        beneficiary,
        arbiter,
        operator || '0x0000000000000000000000000000000000000000',
        task.threshold,
        task.deadline,
        feeBps || 0,
        BigInt(amount),
      );

      task.depositor = getSigner().address;
      task.status = 'active';
      tasks.set(id, task);

      console.log(`📋 Task created: ${id}`);
      console.log(`   Description: ${description}`);
      console.log(`   Amount: ${amount} | Threshold: ${task.threshold} | Deadline: ${new Date(task.deadline * 1000).toISOString()}`);
      console.log(`   Tx: ${txHash}`);

      // Serialize BigInt for JSON
      const serializedTask = { ...task, amount: task.amount.toString() };
      res.json({ task: serializedTask, txHash });
    } catch (error: any) {
      console.error('Create task error:', error.message);
      res.status(500).json({ error: error.message });
    }
  });

  // ─── Score task ────────────────────────────────────────
  app.post('/score', async (req, res) => {
    try {
      const { taskId, score, arbiterAddress } = req.body;

      if (!taskId || score === undefined || !arbiterAddress) {
        return res.status(400).json({ error: 'Missing required fields: taskId, score, arbiterAddress' });
      }

      // Check World ID verification
      if (!isVerifiedArbiter(arbiterAddress)) {
        return res.status(403).json({
          error: 'Arbiter not World ID verified',
          hint: 'POST /verify-world-id first to verify your identity',
        });
      }

      const task = tasks.get(taskId);
      if (!task) return res.status(404).json({ error: 'Task not found' });
      if (task.status !== 'active') return res.status(400).json({ error: `Task is ${task.status}, not active` });

      // Authorization: supplied arbiterAddress must match the task's configured arbiter
      // AND match the server's arbiter wallet (the one that will actually sign the tx)
      const configuredArbiter = getArbiterAddress();
      if (arbiterAddress.toLowerCase() !== task.arbiter.toLowerCase()) {
        return res.status(403).json({
          error: 'Address does not match task arbiter',
          taskArbiter: task.arbiter,
          supplied: arbiterAddress,
        });
      }
      if (task.arbiter.toLowerCase() !== configuredArbiter.toLowerCase()) {
        return res.status(403).json({
          error: 'Task arbiter does not match configured arbiter wallet',
          hint: 'This server can only score tasks where the arbiter is ' + configuredArbiter,
        });
      }

      // Score on-chain — signed by the arbiter wallet
      const txHash = await scoreAsArbiter(task.depositor, taskId, score);

      const passed = score >= task.threshold;
      task.status = 'scored';

      console.log(`⚖️ Task scored: ${taskId}`);
      console.log(`   Score: ${score}/${task.threshold} — ${passed ? '✅ PASSED' : '❌ FAILED'}`);
      console.log(`   Tx: ${txHash}`);

      res.json({
        taskId,
        score,
        threshold: task.threshold,
        passed,
        txHash,
      });
    } catch (error: any) {
      console.error('Score error:', error.message);
      res.status(500).json({ error: error.message });
    }
  });

  // ─── World ID: Get config ──────────────────────────────
  app.get('/world-id/config', (_req, res) => {
    res.json(getWorldIdConfig());
  });

  // ─── World ID: Get RP signature for IDKit ──────────────
  app.get('/world-id/rp-signature', (req, res) => {
    const action = (req.query.action as string) || 'score-task';
    const rpSig = generateRPSignature(action);
    res.json(rpSig);
  });

  // ─── World ID: Verify proof ────────────────────────────
  app.post('/verify-world-id', async (req, res) => {
    try {
      const { proof, address } = req.body;

      if (!proof || !address) {
        return res.status(400).json({ error: 'Missing required fields: proof, address' });
      }

      const result = await verifyWorldIdProof({
        ...proof,
        action: 'score-task',
      });

      if (result.success) {
        registerVerifiedArbiter(address, result.nullifier || 'unknown');
        res.json({
          verified: true,
          address,
          message: 'You are now a verified arbiter. You can score tasks.',
        });
      } else {
        res.status(400).json({ verified: false, error: 'World ID verification failed' });
      }
    } catch (error: any) {
      console.error('World ID verify error:', error.message);
      res.status(500).json({ error: error.message });
    }
  });

  return app;
}
