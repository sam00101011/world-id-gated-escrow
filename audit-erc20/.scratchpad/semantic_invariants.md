# Semantic Invariants — Pass 1
# Source: ThresholdGatedDrainERC20.sol
# Generated: 2026-03-27

---

## Main Table

| Variable | Contract | Semantic Invariant | Write Sites (with CONDITIONAL annotations) | Value-Changing Functions | Potential Gaps |
|---|---|---|---|---|---|
| `paymentToken` | ThresholdGatedDrainERC20 | The single ERC-20 token used for all deal deposits, fees, and withdrawals — must be set at construction and never change. | L69: constructor (once) | constructor only | No zero-address guard. If set to address(0) or a non-compliant token, all transfers silently fail or behave unexpectedly. |
| `registeredOperators[addr]` | ThresholdGatedDrainERC20 | True iff `addr` has explicitly opted in as a fee-receiving operator via `setOperatorRegistration`. | L74: `setOperatorRegistration` — unconditional assignment to `msg.sender`. | `setOperatorRegistration` | Operator can de-register after being embedded in live deals — the existing deals still pay them on `score`. No snapshot of registration status is stored in the Deal struct; the check at deposit time only validates at creation. De-registration post-deposit has no effect on settlement payouts (the mapping is not re-checked in `score`). |
| `deals[depositor][id].beneficiary` | ThresholdGatedDrainERC20 | The address entitled to receive payment when the deal scores at or above threshold. | L106: `deposit` — unconditional write on deal creation. | `deposit` | Written once, never cleared. No mutability after creation — correct by design, but residual data persists forever after settlement. |
| `deals[depositor][id].arbiter` | ThresholdGatedDrainERC20 | The sole address authorized to call `score` for this deal. | L107: `deposit` — unconditional write. | `deposit` | Single-arbiter model. Written once. No revocation path. |
| `deals[depositor][id].operator` | ThresholdGatedDrainERC20 | The fee-collecting operator address for this deal (may be address(0) when feeBps=0). | L108: `deposit` — unconditional write. | `deposit` | Snapshot at deposit time. If operator de-registers later, the deal still pays them — no liveness re-check in `score`. |
| `deals[depositor][id].amount` | ThresholdGatedDrainERC20 | The gross token amount locked in this deal; doubles as an existence sentinel (non-zero = deal exists). | L109: `deposit` — unconditional write. Never cleared (not zeroed on settlement or refund). | `deposit` | **DUAL-PURPOSE SENTINEL + VALUE**: `d.amount != 0` is the deal-existence test (L101, L120, L145). After settlement, `d.amount` remains non-zero while `d.settled = true`. A deal ID collision on a settled deal is correctly blocked (L101: `d.amount != 0 \|\| d.settled`). However, if a completed deal's `d.settled` were somehow bypassed and `amount` remained, funds could be re-scored. Amount is never zeroed, so the only settlement protection is the `d.settled` bool. If `d.settled` could be reset to false (no current path), the amount would still be non-zero and a re-scoring attack would drain `balances`. |
| `deals[depositor][id].deadline` | ThresholdGatedDrainERC20 | Unix timestamp after which scoring is forbidden and a refund becomes claimable. | L110: `deposit` — unconditional write. | `deposit` | Written once. No extension mechanism. Deadline is checked as `> d.deadline` in `score` (exclusive), so scoring at exactly `d.deadline` is still permitted. |
| `deals[depositor][id].feeBps` | ThresholdGatedDrainERC20 | Basis-points fee rate (0–5000) charged on the gross amount and directed to the operator on successful scoring. | L111: `deposit` — unconditional write. | `deposit` | Cap is 5000 bps (50%). No minimum fee check when operator != address(0) but feeBps == 0 is explicitly allowed as a feeless deal. |
| `deals[depositor][id].threshold` | ThresholdGatedDrainERC20 | Minimum score value (1–100 inclusive) that determines pass/fail outcome of the deal. | L112: `deposit` — unconditional write. | `deposit` | Validated: 0 and >100 revert. Written once; no mutation path. |
| `deals[depositor][id].settled` | ThresholdGatedDrainERC20 | True once the deal has been resolved (scored or refunded), preventing double-settlement. | L125: `score` — unconditional write to `true`. L149: `refund` — unconditional write to `true`. | `score`, `refund` | **SET-ONLY FLAG**: `settled` is written to `true` in both resolution paths but is NEVER reset to `false`. No function zeroes `d.amount` alongside `d.settled`, so the settled check and the existence sentinel are independent. A vulnerability exists if any code path could bypass the `if (d.settled) revert AlreadySettled()` guard: currently no such path exists, but the combination of never-zeroed `amount` + boolean-only sentinel creates a compound reliance pattern. |
| `balances[addr]` | ThresholdGatedDrainERC20 | Pending claimable token balance for `addr`, accumulating credits from successful scoring, refunds, or failed scoring — claimable via `withdraw`. | L131: `score` — CONDITIONAL(`value >= d.threshold`) — credits `d.beneficiary`. L133: `score` — CONDITIONAL(`value >= d.threshold` AND `fee > 0`) — credits `d.operator`. L137: `score` — CONDITIONAL(`value < d.threshold`) — credits `depositor`. L151: `refund` — unconditional (after deadline check) — credits `msg.sender`. L160: `withdraw` — zeroes `balances[msg.sender]`. | `score`, `refund`, `withdraw` | **ASYMMETRIC BRANCH**: In the `score` pass-branch (L128–L135), BOTH `balances[d.beneficiary]` and `balances[d.operator]` may be incremented, but they are DIFFERENT addresses — no single address is double-credited. In the fail-branch (L136–L138), ONLY `balances[depositor]` is incremented. The fee (`d.feeBps`) is silently zero in the fail path — correct by design. No SYNC_GAP between branches because the total credited equals `d.amount` in both paths (`beneficiaryAmount + fee == total`; `depositor += total`). **CLUSTER_GAP**: `balances` is never decremented except in `withdraw`. No upper-bound or overflow protection beyond Solidity 0.8 checked arithmetic. Accumulated balances across multiple deals could theoretically overflow uint256 (astronomically unlikely). |

---

## Mirror Variable Pairs

| Variable A | Variable B | Same Concept | Functions Writing A Only | Functions Writing B Only | Sync Gaps |
|---|---|---|---|---|---|
| `deals[d][id].amount` | `balances[addr]` | Both track token quantity controlled by the protocol, but at different lifecycle stages: `amount` = locked funds; `balances` = claimable funds | `deposit` (writes `d.amount`; does not touch `balances`) | `withdraw` (zeroes `balances`; does not touch `d.amount`) | **SYNC_GAP-1**: When `score` or `refund` is called, `d.amount` is READ but never zeroed, while `balances[addr] += d.amount`. The total tokens in circulation should equal `sum(d.amount for all unsettled deals) + sum(balances[addr] for all addresses)`. After settlement, `d.amount` still equals the original value (not subtracted), so a naive sum over all deals would double-count settled amounts. No external consumer reads all deal amounts, but any off-chain accounting relying on `d.amount` as "locked" post-settlement would be incorrect. The on-chain invariant is maintained only because `d.settled == true` gates re-entry — the token conservation invariant is implicit, not explicit. |
| `deals[d][id].settled` | `balances[addr]` | Both reflect deal resolution — `settled` is the flag, `balances` is the economic consequence | `score`, `refund` (set `settled = true`) — reading `balances` is not part of this path | `withdraw` (zeroes `balances`) — does not touch `d.settled` | **SYNC_GAP-2**: `d.settled` and `balances[recipient]` are written in the same transaction during `score`/`refund`, but `d.settled` is never rolled back even if the balance credit were somehow to fail (no failure path in practice — Solidity 0.8 reverts protect arithmetic). If future code added a conditional balance write that could skip, `d.settled` would be set while no balance was credited — permanently locking the funds. |
| `deals[d][id].operator` | `registeredOperators[operator]` | Both track operator identity/eligibility — `deals[...].operator` is the per-deal snapshot; `registeredOperators` is the live global state | `deposit` (writes `d.operator`) | `setOperatorRegistration` (writes `registeredOperators[msg.sender]`) | **SYNC_GAP-3**: `registeredOperators[operator]` is checked at deposit time (L97) but NOT at score time (L118–140). An operator can de-register between deposit and score. The deal's `d.operator` field still contains the original address, and `balances[d.operator] += fee` will execute regardless of current registration status. This is a design choice (snapshot semantics), but the live registry and the deal snapshot can diverge without any protocol enforcement. |

---

## Time-Weighted Accumulators

| Accumulator | Formula Pattern | Controllable Input | Time Source | Unbounded Delta? | Exposure |
|---|---|---|---|---|---|
| N/A | No time-weighted accumulator variables present. `d.deadline` is a fixed future timestamp, not used in a value × time_delta formula. `balances` accumulate per-deal amounts with no time-weighting. | — | — | — | — |

---

## Semantic Clusters

| Cluster Name | Variables | Lifecycle Functions | Full-Write Functions | Partial-Write Functions |
|---|---|---|---|---|
| **Deal State** | `deals[depositor][id]` (all fields: beneficiary, arbiter, operator, amount, deadline, feeBps, threshold, settled) | `deposit` (create), `score` (settle — writes `settled` only), `refund` (settle — writes `settled` only) | `deposit` (writes all 7 mutable fields) | `score` (writes `settled` only), `refund` (writes `settled` only) |
| **Operator Registry** | `registeredOperators[addr]` | `setOperatorRegistration` (create/update) | `setOperatorRegistration` (single bool assignment) | — |
| **Pending Balances** | `balances[addr]` | `score` (credit beneficiary and/or operator), `refund` (credit depositor), `withdraw` (debit) | — | `score` — CONDITIONAL on pass/fail branch: pass writes up to 2 entries (beneficiary + operator); fail writes 1 entry (depositor). `refund` — writes 1 entry (msg.sender). `withdraw` — zeroes 1 entry (msg.sender). |
| **Protocol Config** | `paymentToken` | constructor (set once) | constructor | — |

---

## Conditional Write Annotations (Detailed)

### `balances` — `score` function (L118–140)

```
score():
  d.settled = true                         // unconditional
  if (value >= d.threshold):               // PASS branch
    fee = total * feeBps / 10_000
    beneficiaryAmount = total - fee
    balances[d.beneficiary] += beneficiaryAmount  // CONDITIONAL(value >= threshold)
    if (fee > 0):
      balances[d.operator] += fee           // CONDITIONAL(value >= threshold AND fee > 0)
  else:                                     // FAIL branch
    balances[depositor] += total            // CONDITIONAL(value < threshold)
```

**Asymmetric branch analysis**:
- Pass branch: writes to `balances[d.beneficiary]` always; writes to `balances[d.operator]` only if fee > 0.
- Fail branch: writes ONLY to `balances[depositor]`.
- **No unconditional balance write exists** — every credit is conditional on the score outcome.
- `d.settled` IS written unconditionally before both branches — correct, prevents re-entry regardless of outcome.

### `deals[depositor][id].settled` — `score` and `refund`

Both functions write `d.settled = true` as the FIRST state mutation (L125 in `score`, L149 in `refund`), before any balance credits. This is a checks-effects-interactions pattern: the settlement flag is set before external balance state changes. Correct ordering — re-entrancy via `score` or `refund` on the same deal would be blocked by `AlreadySettled`.

---

## Flag Summary for Phase 4a.5

| Flag | Count | Details |
|---|---|---|
| `SYNC_GAP` | 3 | SYNC_GAP-1: d.amount never zeroed post-settlement; SYNC_GAP-2: settled flag and balance write atomically coupled but no explicit invariant; SYNC_GAP-3: registeredOperators not re-checked at score time |
| `ACCUMULATION_EXPOSURE` | 1 | balances[] accumulates across multiple deals with no cap — overflow theoretically possible but practically impossible with uint256 |
| `CONDITIONAL` | 3 | balances[beneficiary], balances[operator], balances[depositor] in score() |
| `CLUSTER_GAP` | 1 | Deal State cluster: score/refund are partial writers (settled only); amount is never zeroed, creating a permanent non-zero sentinel that must be interpreted in context of settled flag |

---

## Summary Counts

- Variables analyzed: 12 (4 top-level: paymentToken, registeredOperators, deals, balances; 8 Deal struct fields)
- Potential gaps: 7
- Conditional writes: 3
- Sync gaps: 3
- Time-weighted accumulators: 0
- Semantic clusters: 4
