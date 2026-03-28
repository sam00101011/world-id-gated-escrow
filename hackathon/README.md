# ThresholdGatedDrain — Hackathon Demo

**Quality-gated escrow for AI agent tasks, scored by World ID-verified humans, paid via x402, orchestrated in XMTP chat.**

## Settlement Truth Table

| Condition | Outcome |
|---|---|
| `score >= threshold` | Beneficiary paid (minus operator fee) |
| `score < threshold` | Depositor refunded immediately |
| No score by deadline | Depositor refunds themselves |

---

## The 60-Second Demo

**Three actors, three transactions, real money.**

### The Actors

| Role | Who | What they do |
|---|---|---|
| **Client** | The XMTP user who DMs the bot | Posts a task with USDC. Wants work done. |
| **Agent** | The beneficiary address | Does the work. Gets paid if quality passes. |
| **Arbiter** | A World ID-verified human | Reads the result. Scores it 0–100. Cannot be the client. |

### What Happens

```
0s   Client DMs the bot: "post task: Summarize this whitepaper"
     → Bot deposits 0.01 USDC into escrow with threshold 70
     → Tx visible on Base Sepolia explorer

15s  Agent does the work (off-chain)
     → Submits result via XMTP

30s  Arbiter verifies World ID (proves they're human)
     → Scores the result: 85/100
     → Bot calls score() on-chain from the arbiter's wallet

45s  Score 85 >= threshold 70 → PASSED
     → 0.01 USDC credited to agent's pull-payment balance
     → Tx visible on Base Sepolia explorer

60s  Agent sends "withdraw"
     → USDC transfers to agent's wallet
     → Settlement complete. One minute. Three transactions.
```

### What Transaction Proves Settlement

The `DealScored` event on-chain contains:
- The depositor, deal ID, score value (85), pass/fail (true)
- The beneficiary amount and operator fee
- All indexed and queryable from the explorer

---

## What is Live vs What is Dev-Mode

Being honest about what's wired end-to-end and what's demo scaffolding.

| Component | Status | Details |
|---|---|---|
| **Smart contract** | ✅ **Live on Base Sepolia** | `0xd17A456971ad47ab3d1B54168d25296f693c11a5`. 56 tests. Plamen-audited. Hardened. Real USDC deposits and settlements. |
| **XMTP agent** | ✅ **Live** | Bot listens for DMs, creates deals, scores tasks, checks balances. All commands trigger real on-chain transactions. |
| **World ID verification** | ⚠️ **API wired, proof flow needs World App** | Server-side verification endpoint is built (`POST /verify-world-id`). RP signature generation works. Full proof flow requires a user with World App to scan. In dev mode (no `WORLD_APP_ID`), arbiters are auto-accepted. |
| **x402 payment middleware** | ✅ **Wired, graceful fallback** | `POST /task` is wrapped with `@x402/express` `paymentMiddleware`. When x402 initializes successfully, clients must pay $0.01 USDC to post. If the facilitator is unreachable or EVM_ADDRESS is unset, the endpoint falls back to open access with a console warning. The health endpoint (`GET /`) reports whether x402 is active or not. |
| **Role separation** | ✅ **Enforced on-chain** | Arbiter key is separate from depositor key. Contract rejects `arbiter == depositor`. The server uses `ARBITER_PRIVATE_KEY` to sign score transactions. |
| **Pull-payment** | ✅ **Live** | No push transfers anywhere. All settlements credit internal balances. `withdraw()` pulls funds. |
| **ERC20 balance-delta** | ✅ **Live** | Deposit measures actual tokens received, not requested amount. |

### What "dev mode" means concretely

When `WORLD_APP_ID` is not set, the World ID check returns `true` for all arbiters. This lets you test the full flow without needing the World App. In production, only World ID-verified humans can score.

When x402 middleware is not enforced, `POST /task` is open. In production, clients must include an x402 payment header to create tasks.

---

## How It Uses Each Required Technology

### 🌍 World ID — The Arbiter is a Verified Human

The contract accepts any address as arbiter. World ID is what gives that address meaning — it proves a unique human is behind the judgment, not a bot rubber-stamping scores. Without World ID, anyone could spin up arbiters to manipulate outcomes.

**Important trust nuance:** World ID proves *humanness*, not *correctness*. A verified human can still score dishonestly. The contract handles this with role separation (arbiter cannot be the depositor) and deadline protection (if no score arrives, depositor refunds). World ID eliminates sybil attacks on the arbiter role; it does not eliminate arbiter misbehavior. That's an intentional design constraint — quality judgment requires trust in the judge, and World ID ensures that trust is placed in a real person, not a bot.

### 💳 x402 — Micropayment-Protected Task Posting

Task creation goes through an HTTP endpoint. x402 middleware returns HTTP 402 and requires $0.01 USDC to proceed. This prevents spam (can't flood the contract with fake tasks for free) and creates a sustainable fee model. The payment settles on Base via Coinbase's x402 facilitator.

### 💬 XMTP — The Chat is the Product

The entire task lifecycle happens in a DM:
- `post task: <description>` → deposits USDC, creates deal on-chain
- `score <taskId> <0-100>` → arbiter scores, triggers settlement
- `status <taskId>` → shows deal state
- `balance` → checks pending withdrawal
- `withdraw` → pulls funds to wallet

No dashboard, no webapp, no separate interface. The conversation IS the escrow.

---

## Quick Start

```bash
# 1. Install
npm install

# 2. Configure
cp .env.example .env
# Fill in your keys (see table below)

# Never commit .env; keep all private keys local and use .env.example as the template.

# 3. Run
npm run dev
```

## Environment Variables

| Variable | Description |
|---|---|
| `THRESHOLD_CONTRACT_ADDRESS` | Deployed ThresholdGatedDrainERC20 on Base Sepolia |
| `BASE_RPC_URL` | Base Sepolia RPC (default: https://sepolia.base.org) |
| `DEPLOYER_PRIVATE_KEY` | Depositor wallet private key |
| `ARBITER_PRIVATE_KEY` | Arbiter wallet private key (must differ from deployer) |
| `USDC_ADDRESS` | USDC on Base Sepolia |
| `EVM_ADDRESS` | Address to receive x402 payments |
| `FACILITATOR_URL` | x402 facilitator (default: https://x402.org/facilitator) |
| `XMTP_BOT_KEY` | Private key for the XMTP bot |
| `WORLD_APP_ID` | World ID app ID from developer.world.org |
| `WORLD_RP_ID` | World ID RP ID |
| `RP_SIGNING_KEY` | World ID RP signing key (keep secret) |
| `PORT` | Express server port (default: 4021) |

## REST API

```bash
# Health check
curl http://localhost:4021/

# Post a task
curl -X POST http://localhost:4021/task \
  -H "Content-Type: application/json" \
  -d '{"description":"Review this PR","beneficiary":"0x...","arbiter":"0x...","amount":"1000000"}'

# Verify World ID (become an arbiter)
curl -X POST http://localhost:4021/verify-world-id \
  -H "Content-Type: application/json" \
  -d '{"address":"0x...","proof":{...}}'

# Score a task
curl -X POST http://localhost:4021/score \
  -H "Content-Type: application/json" \
  -d '{"taskId":"0x...","score":85,"arbiterAddress":"0x..."}'

# List tasks
curl http://localhost:4021/tasks
```

## Architecture

```
Client (XMTP DM or REST)
  │
  ├── POST /task ──────────► x402 payment ──► deposit() on-chain
  │                                            (USDC locked in escrow)
  │
  ├── POST /verify-world-id ► World ID API ──► arbiter registered
  │
  └── POST /score ─────────► World ID check ─► scoreAsArbiter() on-chain
                               (only verified     (from arbiter wallet)
                                humans pass)
                                                     │
                                              score >= threshold?
                                              ├── YES → beneficiary credited
                                              └── NO  → depositor credited
                                                     │
                                              withdraw() → USDC transferred
```

## License

MIT
