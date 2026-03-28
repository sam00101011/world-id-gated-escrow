# ThresholdGatedDrain — Product Spec

## One-liner

Escrow where an arbiter scores the work and payment releases automatically if the score is good enough.

## Settlement Truth Table

| Condition | Outcome |
|---|---|
| `score >= threshold` | Beneficiary paid (minus operator fee) |
| `score < threshold` | Depositor refunded immediately |
| No score by deadline | Depositor refunds themselves |

Three paths. No ambiguity. No disputes. No delays.

## Problem

AI agents do work for money. But how do you know the work was good enough to pay for? Today you either:
- Pay upfront and hope (trust the agent)
- Use a hashlock and verify delivery (only works for binary deliverables)
- Don't pay at all (agents don't work for free)

None of these handle quality judgment. You need a human (or a scoring oracle) to say "this is 85/100, above the 70 threshold, release the payment."

## Solution

ThresholdGatedDrain is a smart contract where:
1. Client deposits payment with a quality threshold (e.g., "release if score >= 70")
2. Agent does the work
3. Arbiter scores the result (0-100)
4. If score >= threshold: agent gets paid, operator gets their cut
5. If score < threshold: client gets refunded immediately
6. If nobody scores by deadline: client refunds themselves

One contract handles the entire "post task → do work → judge quality → settle payment" cycle.

## Trust Model

### What the contract guarantees

- **Funds are locked** — once deposited, the client cannot withdraw until the deadline passes.
- **Settlement is deterministic** — if the arbiter submits a score, the outcome is automatic. No human can override the threshold logic.
- **Role separation** — the arbiter cannot be the depositor. The arbiter cannot be the operator. This is enforced on-chain.
- **Pull-payment** — no party can brick another's withdrawal by reverting.
- **Deadline protection** — if the arbiter never scores, the depositor gets their money back.

### What the contract does NOT guarantee

- **Arbiter honesty** — the contract accepts any score the arbiter submits. A corrupt arbiter can score 100 on garbage work or score 0 on excellent work. The contract enforces the threshold rule, not the quality of the judgment.
- **Arbiter availability** — if the arbiter disappears, the depositor must wait for the deadline to refund. There is no early-exit for the beneficiary.
- **Work quality** — the contract does not evaluate the work. It only checks whether the arbiter's number is above or below the threshold.

### Where World ID fits

World ID proves the arbiter is a **real, unique human**. It does NOT prove the arbiter is honest, competent, or unbiased. What it prevents:
- **Sybil arbiters** — without World ID, an attacker could create 100 arbiter addresses and rubber-stamp their own deals. World ID ensures one human = one arbiter identity.
- **Bot arbiters** — without World ID, a script could auto-score every deal. World ID ensures a human is in the loop.

What it doesn't prevent:
- **Bribed arbiters** — a human can still be paid off-chain to score dishonestly. This is true of every arbitration system, from courts to Kleros.
- **Lazy arbiters** — a human can score without actually reviewing the work. World ID proves they're human, not that they read the deliverable.

**This is an intentional design constraint.** Quality judgment inherently requires trust in the judge. The contract minimizes that trust surface (role separation, deadline protection, on-chain score record) but does not eliminate it. World ID ensures the trust is placed in a verified person, not a bot.

### Trust assumptions, stated plainly

| Assumption | What breaks if violated |
|---|---|
| Arbiter scores honestly | Wrong party gets paid. No recourse on-chain. |
| Arbiter scores before deadline | Depositor waits for deadline to refund. Beneficiary gets nothing. |
| USDC token functions correctly | Deposits/withdrawals may fail. Contract is ERC20-agnostic. |
| RPC provider is available | Transactions can't be submitted. No on-chain impact. |

## Use Cases

### Agent Task Settlement
A company posts "summarize these 50 legal documents" with $100 escrowed and a threshold of 80. An AI agent does the work. A human reviewer (arbiter) reads a sample, scores it 87. Payment releases. If the agent produced garbage (score 45), the company gets refunded automatically.

### Audit-Gated Payouts
A protocol pays a security auditor $5,000 escrowed with threshold 75. An independent judge reviews the audit quality. Score 82 → auditor gets paid. Score 60 → protocol gets refunded.

### Freelance Work
Any gig where quality matters: design, writing, data labeling, code review. The arbiter is agreed upon by both parties before the deal starts.

### x402 API Quality Gates
An API provider claims "95% accuracy on this task." A monitoring oracle continuously scores responses. Payments only release when the accuracy threshold is met.

### Bounty Platforms
Post a bounty with a minimum quality bar. Multiple agents can attempt it. First one to get scored above threshold wins the payment.

## Revenue Model

### Platform Rake
The operator fee (up to 50%) is built into every deal. A marketplace sets itself as the operator and earns on every settlement.

Example: 5% operator fee on $10,000 in monthly settlements = $500/month passive revenue.

### Arbiter Fees
Arbiters can charge for their scoring service (off-chain negotiation, on-chain settlement). A specialized scoring oracle could charge per judgment.

### At Scale
At 10,000 deals/month averaging $50 each = $500K monthly volume.
At 3% operator fee = $15K/month revenue.
Infrastructure cost: $5-30/month (one VPS + free RPC tier).

## Competitive Landscape

| | ThresholdGatedDrain | Escrow.com | Kleros | Smart Invoice |
|---|---|---|---|---|
| Quality judgment | ✅ On-chain score | ❌ Binary dispute | ⚠️ Jury (slow) | ❌ Milestone only |
| Agent-native | ✅ Programmatic | ❌ Human UI | ⚠️ Human jury | ❌ Human UI |
| Settlement speed | Instant on score | Days | Days-weeks | Manual release |
| Fee | 0-5% configurable | 3-5% fixed | 1-5% + jury | 0% (self-hosted) |
| Sybil protection | ✅ World ID | ❌ Email | ⚠️ Token-weighted | ❌ None |

## Success Metrics

- Number of deals created
- Total volume settled
- Average score per deal (indicates quality bar of the ecosystem)
- Rejection rate (deals below threshold)
- Operator revenue
- Time to settlement (deposit → score → withdrawal)
