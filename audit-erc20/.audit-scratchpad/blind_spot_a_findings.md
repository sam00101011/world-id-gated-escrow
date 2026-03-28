# Blind Spot Scanner A: Tokens & Parameters Findings

## Check Execution Summary

### CHECK 1: External Token Coverage

| External Token | Analyzed by Agent? | Finding IDs | Dimensions Covered (R11) | Missing Dimensions |
|----------------|-------------------|-------------|--------------------------|-------------------|
| paymentToken (ERC20, immutable) | YES | FI-1, FI-2, FI-3, FI-4, FI-5, FI-7 | D1(✓ FI-1,FI-2,FI-4), D2(✓ FI-2,FI-5,FI-7), D3(✓ FI-3), D4(N/A - no loops), D5(✓ FI-1) | D1 partial: partial-transfer tokens not explicitly named (same root cause as FI-2, subsumed) |

**R11 Dimension table:**

| External Token | R11-D1: Transferability | R11-D2: Accounting | R11-D3: Op Blocking | R11-D4: Loop/Gas | R11-D5: Side Effects | Dims Covered |
|----------------|------------------------|--------------------|--------------------|-----------------|---------------------|--------------|
| paymentToken | ✓ FI-1,FI-2,FI-4 | ✓ FI-2,FI-5,FI-7 | ✓ FI-3 | N/A (no loops) | ✓ FI-1 | 4/4 applicable |

**Result**: paymentToken has findings covering all 4 applicable dimensions. No complete blind spots.

**Partial gap identified**: FI-2 names "fee-on-transfer tokens" specifically. The same root cause (d.amount records full requested amount, not actual received) applies to any ERC20 that returns `true` from `transferFrom` while transferring fewer tokens than requested (e.g., tokens that silently cap to sender balance). These "silent partial transfer" tokens produce identical accounting insolvency via the same code path. This is a sibling of FI-2, not a new root cause — same fix (check actual received vs recorded). Recorded as BLIND-A1 for completeness.

---

### CHECK 2: Governance-Changeable Parameter Coverage

| Parameter | Setter Function | Can Affect Active Operations? | Analyzed? | Finding |
|-----------|----------------|-------------------------------|-----------|---------|
| registeredOperators[msg.sender] | setOperatorRegistration() | YES (affects existing deals at deposit time) | YES | FI-8 |

**Result**: The only global mutable state is `registeredOperators`. FI-8 covers the runtime implication (deregistered operator still receives fees on existing deals). No blind spots.

**Rule 13 check (both directions):**
- Operator registers (enabled=true): Checked at deposit() L97. No finding needed.
- Operator deregisters (enabled=false): FI-8 CONFIRMED (Informational).
- No `parameter INCREASES` / `DECREASES` asymmetry possible — this is boolean.

---

### CHECK 2b: Native Value in Loops

No `payable` functions, no `msg.value` usage anywhere in the contract. CLEAN.

### CHECK 2c: Unbounded Return Data

No low-level `.call(` anywhere. The two external calls use typed IERC20 interface methods (`transferFrom`, `transfer`) — ABI encoding handled by Solidity. CLEAN.

### CHECK 2d: Relay/Meta-tx Gas Griefing

No `gasleft()`, no relay, no forwarder pattern. CLEAN.

---

### Additional Coverage Gap Identified

**Depositor == Arbiter combination**: FI-12 covers `arbiter == beneficiary`. Neither breadth agent explicitly checked `depositor == arbiter`, which allows the depositor to unilaterally score their own deal at any time before the deadline — bypassing the escrow time-lock entirely. Recorded as BLIND-A2.

---

## Findings

---

## Finding [BLIND-A1]: Silent Partial Transfer Tokens Cause Same Accounting Insolvency as FoT — Not Covered Separately

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A, single token mechanism) | ✓5,6
**Rules Applied**: [R11:✓, R8:✗(single-step accounting, no stored external state for this path), R10:✓, R13:✗(not design-related), R15:✗(no flash-loan-accessible state changes accounting), R16:✗(no oracle dependency)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103, L109
**Description**:
FI-2 explicitly names "fee-on-transfer tokens" as the root cause of the accounting insolvency where `d.amount` records the depositor's requested amount rather than the actual amount received by the contract. However, the root cause is more general: **any ERC20 token whose `transferFrom` implementation transfers fewer tokens than the `amount` argument while returning `true`** triggers the same deficit. This includes:

- Tokens with per-transfer fee mechanisms (FoT — already named in FI-2)
- Tokens that silently cap transfers at the sender's balance and return `true` (non-reverting under-transfer)
- Tokens with internal accounting that may transfer a marginally different amount (e.g., rounding in share-based accounting tokens like cTokens or aTokens when wrapped)

The code at L103-L109 does not verify that `balanceOf(address(this))` increased by exactly `amount` before recording `d.amount = amount`. No actual transfer amount verification exists.

**Impact**: Any token type that transfers fewer tokens than requested while returning `true` creates an irrecoverable ledger surplus. When all credited balances are summed, the contract's internal total exceeds actual token holdings. Later withdrawers will find the contract insolvent. Same terminal impact as FI-2 but triggered by a broader token class.

**Evidence**:
```solidity
// L103-L109
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
// ...
d.amount = amount;  // Records REQUESTED amount, not actual received amount
```
The contract has no mechanism to verify the actual amount landed (no pre/post `balanceOf` delta check).

**Why breadth agents missed this**: Breadth agents correctly identified FoT tokens and named the vulnerability class by its most common name. The broader token class (any ERC20 returning `true` with a partial transfer) is the same code-level root cause but was not enumerated explicitly. The fix for FI-2 (check actual received vs recorded) subsumes this finding.

### Postcondition Analysis
**Postconditions Created**: Internal accounting records higher amounts than actual token holdings, creating insolvency potential
**Postcondition Types**: [BALANCE, STATE]
**Who Benefits**: No attacker benefits directly; all users lose access to pro-rata funds when insolvency manifests

---

## Finding [BLIND-A2]: Depositor Can Self-Assign as Arbiter, Defeating Escrow Time-Lock Entirely

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,6 | ✗4(N/A single entity — depositor self-assigns) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear — no external deps), R5:✗(single depositor), R6:✓ (arbiter is semi-trusted role), R8:✗(single-step operation), R10:✓, R11:✗(no external tokens in this path), R12:✓, R13:✓ (self-assignment may be "by design" but impact assessed), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L79-L115, L118-L140
**Description**:
`deposit()` validates `arbiter != address(0)` (L91) but does NOT validate `arbiter != msg.sender`. A depositor can self-assign as the arbiter by passing `arbiter = msg.sender`. Doing so gives the depositor unilateral control to call `score()` at any time before the deadline, bypassing the escrow time-lock:

1. Depositor calls `deposit()` with `arbiter = msg.sender, beneficiary = msg.sender`
2. Depositor immediately calls `score(msg.sender, id, 100)`
3. L122: `msg.sender == d.arbiter` passes (depositor IS arbiter)
4. L123: `block.timestamp > d.deadline` — if scored immediately after deposit, this is `false` (deadline is in the future)
5. `d.settled = true`, `balances[msg.sender] += total` (funds returned to depositor)
6. Depositor calls `withdraw()` — funds recovered with no wait

This completely circumvents the `refund()` mechanism's deadline requirement (L147). The design intent of the deadline is to create a mandatory adjudication window; self-as-arbiter collapses this window to zero.

FI-12 covers `arbiter == beneficiary` (same address receives funds and scores). The `depositor == arbiter` case is distinct: it allows fund recovery WITHOUT waiting for the deadline, and also allows routing to any beneficiary of the depositor's choice at any time.

**Impact**: A depositor who self-assigns as arbiter can:
- Immediately recover their own deposited funds before deadline (bypasses escrow time-lock)
- Route funds to any beneficiary address of their choice at any time before deadline
- From the beneficiary's perspective: a deal where depositor == arbiter provides ZERO certainty of favorable scoring; the depositor retains full unilateral control throughout the deal lifecycle

The escrow value proposition is that a THIRD PARTY arbiter adjudicates. Depositor-as-arbiter eliminates third-party adjudication.

**Evidence**:
```solidity
// deposit() L91 — only checks arbiter != address(0)
if (arbiter == address(0)) revert InvalidDeposit();
// No check: if (arbiter == msg.sender) revert InvalidDeposit();

// score() L122 — depositor passes their own arbiter check trivially
if (msg.sender != d.arbiter) revert NotArbiter();
// If depositor set arbiter = msg.sender at deposit time, this passes immediately
```

**Why breadth agents missed this**: FI-12 focused on arbiter == beneficiary self-dealing (same address scores and receives). The `depositor == arbiter` combination is structurally different and was not enumerated in the arbiter self-dealing analysis. Breadth agents analyzed the arbiter as a third-party role; the self-assignment pathway was not explicitly checked.

### Postcondition Analysis
**Postconditions Created**: Depositor recovers funds before deadline; beneficiary loses escrow guarantee
**Postcondition Types**: [STATE, TIMING]
**Who Benefits**: Depositor (bypasses mandatory waiting period)

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| BLIND-A1 | L103, L109 | Any ERC20 returning `true` with fewer tokens transferred than requested records incorrect d.amount | CONFIRMED | Medium | EXTERNAL (token implementation) | BALANCE, STATE |
| BLIND-A2 | L79-L115, L118-L140 | deposit() does not check arbiter != msg.sender; depositor can self-score before deadline, bypassing time-lock | CONFIRMED | Low | — | STATE, TIMING |
