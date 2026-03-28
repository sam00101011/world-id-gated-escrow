# Validation Sweep Findings
# Agent: Validation Sweep Agent
# Source: ThresholdGatedDrainERC20.sol
# Generated: 2026-03-27

---

## CHECK 1: Boundary Operator Precision

All comparisons reviewed against the source:

| Line | Condition | Verdict | Notes |
|------|-----------|---------|-------|
| L89 | `amount == 0` → revert | CORRECT | Zero deposit blocked |
| L90 | `beneficiary == address(0)` → revert | CORRECT | Zero address blocked |
| L91 | `arbiter == address(0)` → revert | CORRECT | Zero address blocked |
| L92 | `deadline <= block.timestamp` → revert | CORRECT | Strict future timestamp required |
| L93 | `threshold == 0 \|\| threshold > 100` → revert | CORRECT | Range 1–100 enforced |
| L94 | `feeBps > 5000` → revert | CORRECT | 0–5000 bps allowed |
| L101 | `d.amount != 0 \|\| d.settled` → DealExists | CORRECT | Dual-sentinel existence check |
| L120 | `d.amount == 0` → MissingDeal | CORRECT | Existence check |
| L121 | `d.settled` → AlreadySettled | CORRECT | Re-settlement blocked |
| L122 | `msg.sender != d.arbiter` → NotArbiter | CORRECT | Per-deal ACL |
| L123 | `block.timestamp > d.deadline` → DeadlinePassed | **FLAG — see VS-1** | `>` means at exactly deadline, scoring SUCCEEDS |
| L128 | `value >= d.threshold` | CORRECT | Inclusive threshold pass |
| L147 | `block.timestamp <= d.deadline` → DeadlineNotPassed | **FLAG — see VS-1** | `<=` means at exactly deadline, refund FAILS |

**Boundary interaction at `block.timestamp == d.deadline`**:
- `score()` succeeds (L123: `> d.deadline` is false → does NOT revert)
- `refund()` fails (L147: `<= d.deadline` → reverts with DeadlineNotPassed)

This is an off-by-one semantic: at precisely the deadline block, the arbiter can still score but the depositor cannot yet refund. This is internally consistent (one canonical path at deadline), but the semantics are asymmetric and may surprise depositors who expect both windows to close simultaneously. **New finding VS-1 below.**

---

## CHECK 2: Validation Reachability

Each validation check assessed for bypass potential:

| Check | Location | Bypass? |
|-------|----------|---------|
| `amount == 0` L89 | deposit() | NO — msg.sender-supplied, enforced before state write |
| `beneficiary == address(0)` L90 | deposit() | NO — caller-supplied, enforced |
| `arbiter == address(0)` L91 | deposit() | NO — enforced |
| `deadline <= block.timestamp` L92 | deposit() | NO — but note: `uint32` deadline overflows at Unix 4,294,967,295 (year 2106) — see VS-2 |
| `threshold == 0 \|\| threshold > 100` L93 | deposit() | NO |
| `feeBps > 5000` L94 | deposit() | NO |
| `operator == address(0)` L96 | deposit() | NO — enforced only when feeBps > 0 |
| `!registeredOperators[operator]` L97 | deposit() | NO — checked at deposit time only; operator can deregister post-deposit (known, SA-3/RE-4) |
| `d.amount != 0 \|\| d.settled` L101 | deposit() | NO — dual check; note no address(0) guard on operator when feeBps == 0 |
| `d.amount == 0` L120 | score() | NO |
| `d.settled` L121 | score() | NO |
| `msg.sender != d.arbiter` L122 | score() | NO |
| `block.timestamp > d.deadline` L123 | score() | NO — but asymmetric (see VS-1) |
| `d.amount == 0` L145 | refund() | NO |
| `d.settled` L146 | refund() | NO |
| `block.timestamp <= d.deadline` L147 | refund() | NO — but asymmetric (see VS-1) |
| `amount == 0` L159 | withdraw() | NO |

**uint32 deadline overflow**: `deadline` is `uint32` — maximum value 4,294,967,295 = Unix timestamp ~year 2106. The check at L92 compares `uint32` deadline against `block.timestamp` (which is `uint256`). In Solidity 0.8.28, `block.timestamp` is implicitly cast to `uint256`. The comparison is `deadline <= block.timestamp` where deadline is `uint32`. In Solidity, mixed-type comparison of `uint32` and `uint256` promotes `uint32` to `uint256` — no overflow occurs during comparison. However, if an attacker supplies `deadline = type(uint32).max` (0xFFFFFFFF = Unix 4,294,967,295 ≈ year 2106), the deadline is effectively never-expiring within any practical timeframe — no arbitration incentive, arbiter could hold funds indefinitely. This is a design concern, not a bypass vulnerability. **New finding VS-3 below.**

---

## CHECK 3: Guard Coverage Completeness (No Modifiers)

Since no modifiers are defined, guards must be present inline in every function writing to the same state. Review:

**State variable: `balances[addr]`**
| Function | Writes to balances? | Guards Present? |
|----------|--------------------|----|
| `score()` | YES (L131, L133, L137) | YES — MissingDeal, AlreadySettled, NotArbiter, DeadlinePassed |
| `refund()` | YES (L151) | YES — MissingDeal, AlreadySettled, DeadlineNotPassed |
| `withdraw()` | YES (zeroes L160) | YES — NoBalance |

**State variable: `deals[depositor][id].settled`**
| Function | Writes? | Guards |
|----------|---------|--------|
| `score()` | YES (L125) | YES |
| `refund()` | YES (L149) | YES |

**State variable: `registeredOperators[addr]`**
| Function | Writes? | Guards |
|----------|---------|--------|
| `setOperatorRegistration()` | YES (L74) | NONE — no restriction on who can register or deregister as operator |

**Finding**: `setOperatorRegistration()` has no access guard — any address can register itself as an operator. This is by design (self-registration model), but no minimum stake or identity check is required. Relevant to RE-4/U-9 (existing finding). No new finding — covered by U-9.

**Guard completeness conclusion**: All state-writing paths have appropriate guards. No unguarded write paths found.

---

## CHECK 4: Cross-Contract Action Parity

Single-contract system. N/A.

---

## CHECK 5: External Call Parameter Validation

| Line | Call | Parameters | Validation |
|------|------|------------|------------|
| L103 | `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))` | `msg.sender` (not user-controlled address), `address(this)` (hardcoded), `amount` (validated non-zero at L89) | SAFE — no parameter manipulation possible |
| L161 | `paymentToken.transfer(msg.sender, amount)` | `msg.sender` (canonical caller), `amount` = `balances[msg.sender]` (read from storage, zeroed at L160 before call) | SAFE — amount already zeroed before transfer; CEI pattern followed |

Return values are checked at L104 and L162. Both paths revert on false return. Covered by existing findings (U-4/TF-3 for non-bool-returning tokens, RE-5).

---

## CHECK 6: Helper Function Call-Site Parity

No internal/private helper functions defined. N/A.

---

## CHECK 7: Write Completeness for Accumulators (from semantic_invariants.md)

From semantic_invariants.md SYNC_GAP flags:

**SYNC_GAP-1**: `deals[d][id].amount` is never zeroed after settlement.
- `deposit()`: writes `d.amount = amount` (L109)
- `score()`: reads `d.amount` but does NOT zero it (only writes `d.settled = true`)
- `refund()`: reads `d.amount` but does NOT zero it (only writes `d.settled = true`)

**Assessment**: The amount is never decremented from the deal struct. The accounting invariant `sum(all_unsettled_deal_amounts) + sum(all_balances) == actual_token_balance` is implicitly maintained because `d.settled = true` gates re-entry. However, this is a compound reliance: if any code path ever sets `d.settled = false` without clearing `d.amount`, a double-drain becomes possible. Currently no such path exists. **New finding VS-4 below** — the implicit-only nature of the invariant is a design gap that could materialize if code is extended.

**SYNC_GAP-2**: `d.settled` and `balances[recipient]` are written in the same transaction. If a future code change made the balance write conditional, `d.settled` would be permanently set while no credit was issued — funds permanently locked. Currently not exploitable. Noted — subsumed under VS-4.

**SYNC_GAP-3**: `registeredOperators[operator]` checked at deposit (L97), NOT at score time (L118–140).
- After deposit, operator can call `setOperatorRegistration(false)` → still receives fee at score time.
- This is confirmed as existing finding RE-4/U-9. No new finding.

**ACCUMULATION_EXPOSURE**: `balances[addr]` accumulates across multiple deals with no upper cap. Overflow at uint256 scale is astronomically impossible (~10^77 tokens). Not a practical finding — Informational at most. The existing SA-2/U-13 covers the permanent-consumption aspect. No additional finding warranted.

**CLUSTER_GAP**: Deal State cluster — `score`/`refund` are partial writers (write `settled` only; do not zero `amount`). See VS-4.

---

## CHECK 8: Conditional Branch State Completeness

### `score()` L128–139: pass branch vs. fail branch

```
if (value >= d.threshold):          // PASS
    fee = total * feeBps / 10_000
    beneficiaryAmount = total - fee
    balances[d.beneficiary] += beneficiaryAmount
    if (fee > 0):
        balances[d.operator] += fee
    emit DealScored(..., true, ...)
else:                                // FAIL
    balances[depositor] += total
    emit DealScored(..., false, 0, 0)
```

**State completeness analysis**:

| State Variable | PASS branch write | FAIL branch write | Gap? |
|---|---|---|---|
| `d.settled` | YES — L125 (before branch) | YES — L125 (unconditional) | NO GAP |
| `balances[d.beneficiary]` | YES (L131) | NO | By design — beneficiary only credited on pass |
| `balances[d.operator]` | CONDITIONAL (L133, only if fee > 0) | NO | By design — operator only on pass |
| `balances[depositor]` | NO | YES (L137) | By design — depositor refunded on fail |
| Event emitted | YES (L135) | YES (L138) | NO GAP |

**Arithmetic completeness**:
- Pass: `fee = total * feeBps / 10_000`. At feeBps = 5000: fee = total/2, beneficiaryAmount = total/2. ✓
- Pass: `beneficiaryAmount = total - fee`. When feeBps = 0: fee = 0, beneficiaryAmount = total. ✓
- Pass: If `fee > 0` but `balances[d.operator]` write is skipped (no such case — the `if (fee > 0)` guard is correct). ✓
- Fail: `balances[depositor] += total`. Full amount refunded. ✓
- Conservation invariant: PASS → beneficiaryAmount + fee == total ✓. FAIL → depositor += total ✓.

**Gap identified**: When `value >= d.threshold` (PASS branch) AND `feeBps > 0` AND `d.operator == address(0)` — is this possible? At deposit time, L95–98 enforce: if feeBps > 0 then operator must be non-zero AND registered. So `d.operator == address(0) AND feeBps > 0` can never be set. ✓

**Gap identified (feeBps = 0, operator address stored)**: Deposit with feeBps = 0 does NOT require `operator != address(0)` (L95 guard only activates when `feeBps > 0`). So `d.operator` can be `address(0)` when `feeBps == 0`. In the PASS branch: `fee = total * 0 / 10_000 = 0`. The `if (fee > 0)` guard at L132 is false — so `balances[address(0)] += 0` is never executed. Correct behavior. ✓

**Finding VS-5 (new — Low)**: When `feeBps == 0`, the `d.operator` field is written as `address(0)` (caller can pass any address as operator and it will be stored unchecked when feeBps == 0, including an arbitrary non-zero address that is NOT a registered operator). The operator field in the Deal struct is set to whatever `operator` parameter was passed (L108: `d.operator = operator` — no guard when feeBps == 0). At score time, if by some future path fee becomes non-zero (impossible in current code since `feeBps` is immutable once set), `balances[unregistered_address] += fee` would execute silently. Currently harmless but represents a latent unvalidated write. See full finding below.

---

## CHECK 9: Sibling Propagation

For each Medium+ finding, checking whether the same pattern exists in sibling functions:

**Pattern: fee-on-transfer insolvency (U-1)** — `deposit()` uses `transferFrom` with `amount` assumed received. No sibling function has a similar receive pattern. `withdraw()` uses `transfer` (outgoing) where the amount is from `balances[]` — if fee-on-transfer, the recipient receives less but the contract balance is correctly decremented. Fee-on-transfer insolvency only materializes at deposit. No sibling gap.

**Pattern: rebasing desync (U-2)** — Only `deposit()` records `d.amount`. The `withdraw()` path uses `balances[msg.sender]` (not `d.amount`). Rebasing affects the pool total but not individual `balances[]` entries. `balances[]` itself does not rebase. The desync is between `sum(balances[])` and `actual_token_balance`. No sibling function has additional exposure. No sibling gap.

**Pattern: blacklist permanent lock (U-3/TF-4)** — `withdraw()` is the only function that calls `transfer` to a user. If the user is blacklisted, `withdraw()` reverts. There is no fallback path. Sibling check: `score()` credits `balances[d.beneficiary]` — the beneficiary can subsequently call `withdraw()`. If beneficiary is blacklisted between scoring and withdrawal, same lock applies. This is already covered by TF-4 analysis. No new sibling gap.

**Pattern: SYNC_GAP-1 (never-zeroed amount, VS-4)** — Only `score()` and `refund()` resolve deals. Both fail to zero `d.amount`. Both are siblings — the gap is symmetric across both settlement paths. **VS-4 applies to both `score()` and `refund()`.**

---

## Findings

---

## Finding [VS-1]: Asymmetric Deadline Semantics Allow Arbiter to Score at Exactly the Deadline Block

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(no role — timing not role-dependent) | ✓7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous state created), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L123, L147
**Description**:
At precisely `block.timestamp == d.deadline`:
- `score()` check at L123 is `block.timestamp > d.deadline` → evaluates to `false` → scoring is PERMITTED
- `refund()` check at L147 is `block.timestamp <= d.deadline` → evaluates to `true` → refund REVERTS with `DeadlineNotPassed`

The depositor cannot reclaim funds at the exact deadline block, but the arbiter can still score. This means there is a one-block window at the deadline where only the arbiter can act. This is asymmetric: the depositor's expectation is that once the deadline passes, they can refund — but "passing" the deadline means `block.timestamp > d.deadline`, which is true only in the NEXT block after the deadline timestamp.

**Impact**:
- Depositor misses a refund opportunity for one block (minor, typically 12 seconds on Ethereum mainnet)
- Arbiter (SEMI_TRUSTED) retains scoring authority for one extra block, which could be used to front-run a depositor's refund attempt with a last-moment score in the deadline block
- If the arbiter is monitoring mempool, they can observe a depositor's refund transaction and front-run it with a score at the exact deadline block, determining the outcome against the depositor's wish to cancel

**Evidence**:
```solidity
// L123 — score(): deadline is EXCLUSIVE (strictly greater than)
if (block.timestamp > d.deadline) revert DeadlinePassed();

// L147 — refund(): deadline is INCLUSIVE on the "not yet passed" side
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
```
At `block.timestamp == d.deadline`: score() passes L123; refund() reverts at L147.

### Postcondition Analysis
**Postconditions Created**: Arbiter retains one-block scoring window at deadline boundary
**Postcondition Types**: TIMING
**Who Benefits**: Arbiter (SEMI_TRUSTED) — can influence outcome at the last moment

---

## Finding [VS-2]: `operator` Field Stored Without Validation When `feeBps == 0`

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6,7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous state created by itself), R13:✗(not design-marked), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L95-L98, L108
**Description**:
When `feeBps == 0`, the `operator` parameter is accepted without validation and stored verbatim in `d.operator` (L108). The validation at L95–98 only activates when `feeBps > 0`:
```solidity
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
// ...
d.operator = operator;  // L108: stored unconditionally
```
A caller can pass any arbitrary address (including a non-zero, unregistered address) as `operator` when `feeBps == 0`, and it will be stored in the Deal struct permanently. In the current code, since `feeBps` is immutable per deal, the stored `operator` is never used for fee distribution when feeBps == 0 (because `fee = 0` in score()). The field is dead data.

**Impact**:
- No current security impact (dead field when feeBps == 0)
- Misleading `DealCreated` event: emits `operator = <arbitrary_address>` even though that address will receive no fee — off-chain consumers of the event may incorrectly infer operator participation
- Minor: wastes storage slot for unvalidated data; creates a latent assumption violation if the code is extended to re-use the operator field

**Evidence**:
```solidity
// L95-L98: guard only applies when feeBps > 0
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
// L108: unconditional store — no guard for feeBps == 0 case
d.operator = operator;
```

---

## Finding [VS-3]: `deadline` Stored as `uint32` Allows Creation of Near-Infinite Deals

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6,7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design-marked), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L85 (parameter type), L110 (storage), L92 (validation)
**Description**:
The `deadline` parameter is typed as `uint32`, allowing a maximum value of `4,294,967,295` which corresponds to Unix timestamp ~2106-02-07. The validation at L92 only checks `deadline <= block.timestamp` — any value in the future (including `type(uint32).max`) is accepted. A depositor can create a deal with `deadline = type(uint32).max`, effectively locking funds in escrow for ~80 years with no practical refund path, placing permanent reliance on the arbiter to score.

**Impact**:
- Depositor can lock their own funds indefinitely (self-inflicted)
- Beneficiary and arbiter are bound to an effectively permanent deal with no expiry
- No protocol-level maximum deadline is enforced; operators and arbiters could design exploitative deals with very long lock-up periods
- If used adversarially (depositor = attacker, beneficiary = victim in a paid-for service context), the long deadline ensures the arbiter has maximum time to decide outcomes

**Evidence**:
```solidity
// L85: uint32 deadline — max ~year 2106
uint32 deadline,

// L92: only checks future, no maximum enforced
if (deadline <= block.timestamp) revert InvalidDeposit();

// L110: stored verbatim
d.deadline = deadline;
```

---

## Finding [VS-4]: Token Conservation Invariant Relies Solely on `d.settled` Boolean — No Explicit Enforcement

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6,7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✓, R10:✓, R11:✗(no external tokens), R12:✓, R13:✗(not design-marked), R14:✓, R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [BOUNDARY:d.settled=true with d.amount=nonzero → invariant held by boolean gate only] [TRACE:score()→d.settled=true; d.amount unchanged; balances+=d.amount; re-entry blocked by AlreadySettled] [VARIATION:if d.settled could be false with d.amount=nonzero → same amount could be credited again]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L109, L125, L149
**Description**:
The protocol maintains the token conservation invariant: `sum(all_unsettled_d.amount) + sum(all_balances[]) == actual_paymentToken_balance_of_contract`. This invariant is upheld because:
1. `d.amount` is written once at deposit and never zeroed.
2. After settlement, `d.settled = true` prevents re-scoring/re-refunding the same amount.

However, `d.amount` is never cleared to `0` after settlement. The invariant is implicit — it depends entirely on the `d.settled` boolean guard rather than on any arithmetic balance tracking. There is no explicit assertion or mechanism that prevents `d.settled` from being reset (no such path exists today) or that confirms `d.amount == 0` as a settlement completion signal.

This creates a structural fragility: if any future code path (upgrade, library, or external call) set `d.settled = false` without clearing `d.amount`, the full `d.amount` could be re-credited to `balances[recipient]`, enabling a double-drain from the contract's token balance.

Additionally, the deal struct permanently retains `d.amount` as non-zero post-settlement, meaning `d.amount != 0` cannot be reliably used to distinguish "active deal" from "settled deal" — callers must check both `d.amount != 0 AND !d.settled` for a truly "active" deal.

**Impact**:
- In the current codebase: no direct exploitability — `d.settled` has no reset path
- Structural: the invariant has no on-chain enforcement; any extension that introduces a `d.settled = false` path without zeroing `d.amount` creates a Critical double-drain vulnerability
- Code legibility: `d.amount != 0` is used as an existence sentinel (L101, L120, L145) but is also true for settled deals, creating a compound sentinel pattern that must be correctly interpreted at every call site

**Evidence**:
```solidity
// L109: amount written once
d.amount = amount;

// L125/L149: settled = true, but d.amount never zeroed
d.settled = true;
// ... balances[x] += uint256(d.amount);  // amount read but NOT cleared

// L101: existence check relies on dual-condition
if (d.amount != 0 || d.settled) revert DealExists();
// Post-settlement: d.amount != 0 (true) AND d.settled == true
// Both conditions remain true forever — correct for re-deposit blocking
// but creates permanent non-zero amount sentinel for settled deals
```

### Postcondition Analysis
**Postconditions Created**: Permanent non-zero `d.amount` post-settlement creates implicit dependency on `d.settled` for all future accounting
**Postcondition Types**: STATE
**Who Benefits**: Any future code path that can set `d.settled = false` would benefit from this structural gap

---

## Finding [VS-5]: Score at Exact Deadline Can Front-Run Depositor's Refund in Same Block

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6,7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✓, R10:✓, R11:✗(no external tokens), R12:✗(no dangerous state), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L123, L147
**Description**:
This is the exploitation variant of VS-1. At `block.timestamp == d.deadline`, the contract allows `score()` to execute while blocking `refund()`. A SEMI_TRUSTED arbiter who is watching the mempool can observe a depositor's `refund()` transaction and:
1. Detect that `block.timestamp == d.deadline` (deadline block)
2. Front-run the depositor's `refund()` with a `score()` call that sets any value (pass or fail)
3. The depositor's `refund()` reverts with `AlreadySettled` — the arbiter determined the outcome

Since the arbiter controls the scoring outcome, they can choose to pass or fail the deal at the last moment regardless of the depositor's intention to cancel. The arbiter could, for example, score a failing deal as PASS at the deadline boundary to prevent a refund, awarding funds to the beneficiary against the depositor's wish to reclaim.

**Impact**:
- Arbiter (SEMI_TRUSTED) can front-run depositor's refund at the exact deadline block
- Arbiter can force a favorable (for beneficiary) outcome by scoring at the last possible moment
- Depositor loses the ability to reclaim funds even though they were attempting to exercise their refund right
- This is a timing-based MEV attack vector enabled by the off-by-one in deadline comparison operators

**Evidence**:
```solidity
// score() at L123 — strictly greater than, so at == deadline: ALLOWED
if (block.timestamp > d.deadline) revert DeadlinePassed();

// refund() at L147 — less-than-or-equal, so at == deadline: REVERTS
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
```

### Precondition Analysis (PARTIAL — front-run requires)
**Missing Precondition**: Arbiter must be monitoring mempool and willing to front-run; requires `block.timestamp == d.deadline` exactly
**Precondition Type**: TIMING
**Why This Blocks**: Requires coincidence of depositor action + arbiter monitoring + exact deadline block. Not always exploitable.

### Postcondition Analysis
**Postconditions Created**: Arbiter can override depositor's refund intent at deadline boundary
**Postcondition Types**: TIMING, STATE (deal settled vs. refunded)
**Who Benefits**: Arbiter / beneficiary at depositor's expense

---

## Finding [VS-6]: `refund()` Credits `msg.sender` But Depositor is `msg.sender` by Design — No Access Guard Beyond Implicit Ownership

**Verdict**: CONFIRMED (design observation, Informational)
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R12:✗(no dangerous state), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L143-L154
**Description**:
`refund()` looks up `deals[msg.sender][id]` — the depositor identity is implicitly encoded in the mapping key via `msg.sender`. This means only the original depositor can call `refund()` for their own deal. There is no explicit `msg.sender == depositor` check or documentation of this constraint. The access control is implicit through the mapping key rather than an explicit guard.

While this is secure in practice (mapping key acts as an identity check), it is a subtle pattern:
- A beneficiary, arbiter, or third party who calls `refund(id)` will look up `deals[their_address][id]` which will be an empty/zero Deal, triggering `MissingDeal` revert
- The access restriction is present but entirely implicit — no explicit guard reads "only depositor can refund"

This creates a documentation and auditability concern. Future maintainers extending the contract (e.g., to allow admin-forced refunds) must understand that the `msg.sender` map key encodes the depositor constraint.

**Impact**:
- No security impact in current code
- Documentation gap: contract behavior is correct but constraint is implicit
- Extension risk: any function added that takes `depositor` as a parameter and accesses `deals[depositor][id]` without an `msg.sender == depositor` check would break the access model

**Evidence**:
```solidity
function refund(bytes32 id) external {
    // Implicit: msg.sender IS the depositor via mapping key
    Deal storage d = deals[msg.sender][id];
    if (d.amount == 0) revert MissingDeal();  // blocks non-depositor silently
    // ...
}
```

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| VS-1 | L123, L147 | Off-by-one in deadline comparison: `>` vs `<=` | CONFIRMED | Low | TIMING (exact deadline block) | TIMING (asymmetric window) |
| VS-2 | L95-L98, L108 | `operator` stored without validation when `feeBps == 0` | CONFIRMED | Informational | STATE (feeBps == 0) | STATE (unvalidated data in struct) |
| VS-3 | L85, L92, L110 | No maximum deadline enforced; `uint32` allows ~year 2106 | CONFIRMED | Informational | STATE (caller controls deadline) | TIMING (near-infinite lock) |
| VS-4 | L109, L125, L149 | `d.amount` never zeroed post-settlement; invariant implicit-only | CONFIRMED | Low | STATE (settled=true but amount≠0) | STATE (latent double-drain if settled reset) |
| VS-5 | L123, L147 | Arbiter can front-run depositor refund at exact deadline block | CONFIRMED | Low | TIMING + ACCESS (arbiter mempool monitoring) | TIMING, STATE (forced outcome at boundary) |
| VS-6 | L143-L154 | Depositor access control implicit via mapping key, not explicit guard | CONFIRMED | Informational | STATE (implicit msg.sender binding) | — (no security impact currently) |

**Notes for Chain Analysis**:
- VS-1 and VS-5 share the same root cause (asymmetric `>` vs `<=` deadline operators) and should be consolidated into a single finding
- VS-5 is the exploitation variant of VS-1 — they describe the same vulnerability from different angles
- VS-4 has a chain potential with any future upgrade that introduces a `d.settled = false` reset path
- VS-1/VS-5 combined finding may chain with RE-9/U-6 (arbiter omission grief) — arbiter can either refuse to score (U-6, grief by inaction) OR score at the last moment (VS-5, coerce at deadline) — together these span the full timing-manipulation surface

---

DONE: 6 functions swept (deposit, score, refund, withdraw, setOperatorRegistration, balanceOf), 6 findings (VS-1 through VS-6; VS-1 and VS-5 are consolidation candidates)
