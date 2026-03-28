# Analysis: Core State + Token Flow + Economics

**Agent**: Analysis Agent #1 (Core State + Token Flow + Economics)
**Scope**: ThresholdGatedDrainERC20.sol (170 lines)
**Source**: `/Users/samuelzeller/conductor/ThresholdGatedDrain/audit-erc20/src/ThresholdGatedDrainERC20.sol`

---

## Token Flow Tracing Execution Checklist

| Section | Required | Completed? | Notes |
|---------|----------|------------|-------|
| 1. Token Entry Points | YES | ✓ | deposit() via transferFrom + unsolicited direct transfer |
| 2. Token State Tracking | YES | ✓ | Internal `balances` mapping; no balanceOf(this) usage |
| 3. Token Exit Points | YES | ✓ | withdraw() via transfer |
| 3b. Self-Transfer Accounting | YES | ✓ | Checked beneficiary==depositor, operator==beneficiary scenarios |
| 4. Token Type Separation | IF multi-token | ✗(N/A) | Single token protocol |
| 5. Unsolicited Transfer Analysis | YES | ✓ | Tokens trapped but no inflation vector |
| 5b. Unsolicited Transfer Matrix | YES | ✓ | Single token type analyzed |
| 6. Token Flow Checklist | YES | ✓ | See below |
| 7. Cross-Token Interactions | IF multi-token | ✗(N/A) | Single token protocol |
| 8. External Call Return Type | YES | ✓ | IERC20 return bool checked |
| 9. Transfer Side Effects | YES | ✓ | ERC777 reentrancy vector identified |
| 9d. Side Effect Token Type | YES | ✓ | Same token type for all flows |

### Token Flow Checklist (Section 6)

| Token | Entry Points | Exit Points | Tracking Var | balanceOf(this) Used? | Unsolicited Possible? |
|-------|-------------|-------------|--------------|----------------------|----------------------|
| paymentToken | deposit() L103 via transferFrom | withdraw() L161 via transfer | `balances` mapping (internal ledger) | NO | YES - direct ERC20 transfer |

### Unsolicited Transfer Matrix (Section 5b)

| Token Type | Can Transfer To Protocol? | Changes Protocol Accounting? | Blocks Operations? | Triggers Side Effects? |
|------------|--------------------------|-----------------------------|--------------------|----------------------|
| paymentToken (ERC20) | YES | NO (balances mapping unaffected) | NO | NO (no receive/fallback, no token-dependent logic) |

### External Call Return Type (Section 8)

| External Call | Expected Return | Verified Production Return | Match? |
|--------------|-----------------|---------------------------|--------|
| paymentToken.transferFrom() L103 | bool (true) | UNVERIFIED (depends on deployment token) | ? |
| paymentToken.transfer() L161 | bool (true) | UNVERIFIED (depends on deployment token) | ? |

**If UNVERIFIED**: Finding CS-2 addresses non-bool-returning tokens.

### Transfer Side Effects (Section 9)

| Token | On Transfer Side Effect | Verified? | Assumed Impact |
|-------|------------------------|-----------|----------------|
| paymentToken (standard ERC20) | None expected | NO (depends on token) | N/A for standard ERC20 |
| paymentToken (if ERC777) | onTokensReceived callback | NO | Reentrancy in deposit() - see CS-1 |
| paymentToken (if fee-on-transfer) | Fee deducted on transfer | NO | Accounting mismatch - see CS-3 |
| paymentToken (if rebasing) | Balance changes between operations | NO | Insolvency - see CS-4 |

**Adversarial Default Applied**: Assumed ERC777 hooks are possible; assumed fee-on-transfer is possible; assumed rebasing is possible. Each addressed as a separate finding.

---

## Temporal/Staleness Execution Checklist

| Step | Required | Completed? | Notes |
|------|----------|------------|-------|
| 1. Enumerate Multi-Step Operations | YES | ✓ | deposit→score, deposit→refund |
| 2. Identify Cached Parameters | YES | ✓ | operator registration cached at deposit |
| 3. Model Staleness Impact | YES | ✓ | Both directions modeled |
| 3b. Update Source Audit | YES | ✓ | registeredOperators is the external state source |
| 4. Retroactive Application Analysis | YES | ✓ | No retroactive fee changes (per-deal immutable) |
| 5. Assess Severity | YES | ✓ | |

---

## Economic Design Execution Checklist

| Section | Required | Completed? |
|---------|----------|------------|
| 1. Parameter Boundary Analysis | YES | ✓ |
| 2. Economic Invariant Identification | YES | ✓ |
| 3. Rate/Supply Interaction Matrix | IF >1 monetary param | ✗(N/A) - single fee param |
| 4. Fee Formula Verification | YES | ✓ |
| 5. Emission/Inflation Sustainability | IF emission/rebase | ✗(N/A) |

---

## Finding [CS-1]: Reentrancy in deposit() — ERC777/Hook Tokens Allow Double-Deposit Overwrite

**Verdict**: PARTIAL
**Step Execution**: ✓1,2,3,5,6,8,9 | ✗4(N/A single token),7(N/A single token)
**Rules Applied**: [R4:✓ (external token behavior unknown, adversarial assumed), R5:✗(single entity per deal), R6:✗(no role involved), R8:✓ (external call before state write), R10:✓, R11:✓ (external token transfer hooks), R12:✗(no dangerous precondition state), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible precondition state), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103-L113
**Description**: The `deposit()` function performs the external `transferFrom` call (L103) BEFORE writing the deal struct fields (L106-L113). Critically, `d.amount` is written at L109, but the guard against duplicate deposits (`d.amount != 0 || d.settled` at L101) is checked before the external call. If `paymentToken` is an ERC777-compatible token (or any token with transfer hooks/callbacks), the recipient hook on the contract can re-enter `deposit()` with the same `(depositor, id)`. At re-entry time, `d.amount` is still 0 and `d.settled` is still false, so the `DealExists` check passes. Two `transferFrom` calls execute, pulling tokens twice from the depositor's balance, but the second write to `d.amount` at L109 overwrites the first. The contract holds 2x the token amount but only accounts for 1x in the deal struct.

```solidity
// L100-113 in deposit()
Deal storage d = deals[msg.sender][id];
if (d.amount != 0 || d.settled) revert DealExists();  // Guard checked BEFORE external call

bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));  // EXTERNAL CALL - can re-enter
if (!ok) revert TokenTransferFailed();

d.beneficiary = beneficiary;  // State writes AFTER external call
d.arbiter = arbiter;
d.operator = operator;
d.amount = amount;            // Second deposit overwrites this
```

**Impact**: If the payment token has transfer callbacks (ERC777, ERC1363), an attacker calling `deposit()` can lose their own tokens through the double-pull, or a malicious token contract could exploit this pattern. The first deposit's `amount` worth of tokens becomes permanently trapped in the contract (not accounted in any `balances` entry and not recoverable). The trapped tokens equal the deal's `amount` value. [BOUNDARY:amount=max_uint96 → trapped tokens up to ~7.9e28 wei].
**Evidence**: [CODE] L103 external call before L109 state write. [CODE] L101 guard reads `d.amount` which is 0 during re-entry.

### Precondition Analysis
**Missing Precondition**: Payment token must support transfer hooks (ERC777 `tokensReceived` or similar callback mechanism)
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard ERC20 tokens without callbacks cannot trigger re-entry during `transferFrom`. The contract's IERC20 interface only declares `transferFrom` and `transfer` — no `tokensReceived` hook registration. However, ERC777 hooks are called by the token contract itself, not by the recipient contract, so the missing interface is irrelevant.

### Postcondition Analysis
**Postconditions Created**: Tokens trapped in contract with no accounting entry; contract token balance > sum(all balances entries) + sum(all unsettled deal amounts)
**Postcondition Types**: [BALANCE, STATE]
**Who Benefits**: No one directly benefits — this is a fund loss scenario for the depositor. However, if a sweep/rescue function existed, the contract deployer could extract trapped tokens.

---

## Finding [CS-2]: Non-Bool-Returning ERC20 Tokens (USDT-style) Cause Permanent Revert

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,6,8 | ✗4(N/A),7(N/A)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓ (external token behavior), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L103-L104, L161-L162
**Description**: The contract's IERC20 interface declares `transfer` and `transferFrom` as returning `bool`. Both call sites check `if (!ok) revert TokenTransferFailed()`. Some widely-used ERC20 tokens (notably USDT on Ethereum mainnet) do not return a value from `transfer`/`transferFrom`. When called via an interface that expects a `bool` return, Solidity 0.8.x will revert with an ABI decoding error because the return data is empty (0 bytes) rather than the expected 32-byte encoded bool.

```solidity
// L103-104: deposit
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();

// L161-162: withdraw
bool ok = paymentToken.transfer(msg.sender, amount);
if (!ok) revert TokenTransferFailed();
```

**Impact**: If the contract is deployed with a non-bool-returning token (USDT, BNB, OMG, etc.), ALL deposits and withdrawals will permanently revert. The contract is completely non-functional for these tokens. This is a deployment-time compatibility issue — the immutable `paymentToken` cannot be changed after deployment. [TRACE: deploy with USDT → deposit() → transferFrom returns no data → ABI decode fails → revert]. The standard mitigation is to use OpenZeppelin's `SafeERC20.safeTransfer`/`safeTransferFrom`, which handle both bool-returning and non-returning tokens.
**Evidence**: [CODE] L4-7: interface declares `returns (bool)`. [CODE] L103-104, L161-162: both call sites decode return value. Solidity 0.8.28 strict ABI decoding reverts on empty returndata.

### Postcondition Analysis
**Postconditions Created**: Complete DoS of all contract functions involving token transfers (deposit and withdraw)
**Postcondition Types**: [STATE]
**Who Benefits**: No one — the contract is simply non-functional

---

## Finding [CS-3]: Fee-on-Transfer Tokens Cause Internal Accounting Mismatch — Insolvency

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,6,8,9 | ✗4(N/A),7(N/A)
**Rules Applied**: [R4:✓ (external token behavior determines impact), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓ (unsolicited fee deduction by token), R13:✗(not design-related), R14:✓ (balance invariant: contract token balance must >= sum of all internal balances), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103, L109
**Description**: The `deposit()` function credits the deal's `amount` field with the full `amount` parameter (L109) after calling `transferFrom` (L103). For fee-on-transfer tokens, the contract receives fewer tokens than `amount` (the token's internal fee is deducted during transfer). However, the deal struct records the full requested `amount`, not the actual received amount. When the deal is later settled (score or refund), the full `amount` is credited to the `balances` mapping. Over multiple deals, the sum of all internal balance entries exceeds the contract's actual token holdings.

```solidity
// L103: Contract calls transferFrom for `amount` tokens
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
// For fee-on-transfer token: contract receives (amount - tokenFee), e.g., amount * 99%

// L109: Deal records full `amount`
d.amount = amount;  // Records 100%, not 99%

// L126-131 in score(): Credits full `amount` to beneficiary+operator
uint256 total = uint256(d.amount);  // 100% credited
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount;
```

**Impact**: The contract becomes gradually insolvent. Each deal with a fee-on-transfer token creates a deficit of `tokenFee` tokens. The last users to call `withdraw()` will have their transfers revert because the contract's actual balance is insufficient. [BOUNDARY: With a 1% transfer fee token and 100 deals of 1000 tokens each, contract holds 99,000 tokens but owes 100,000 in internal balances — last 1000 tokens of withdrawals fail]. [VARIATION: Higher fee-on-transfer rate → faster insolvency. At 5% transfer fee, deficit is 5% per deal].
**Evidence**: [CODE] L103: transferFrom called with `amount`. [CODE] L109: `d.amount = amount` records full amount without checking actual received. No `balanceOf(this)` before/after comparison.

### Postcondition Analysis
**Postconditions Created**: Contract token balance < sum(internal balances); last withdrawers cannot withdraw
**Postcondition Types**: [BALANCE, STATE]
**Who Benefits**: Early withdrawers extract their full balance; late withdrawers lose funds proportional to accumulated fee deficit

---

## Finding [CS-4]: Rebasing Token Desynchronization — Balance Drift Causes Insolvency or Trapped Surplus

**Verdict**: PARTIAL
**Step Execution**: ✓1,2,3,5,6,9 | ✗4(N/A),7(N/A),8(return type same)
**Rules Applied**: [R4:✓ (external token behavior unknown), R5:✗(single entity), R6:✗(no role), R8:✓ (stored amount becomes stale if token rebases), R10:✓, R11:✓ (external token rebasing), R13:✗(not design-related), R14:✓ (balance invariant affected), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L109, L126, L150-L151
**Description**: The contract stores `amount` as a fixed value in the Deal struct (L109, uint96). For rebasing tokens (e.g., stETH in its rebasing form, AMPL), the actual token balance held by the contract changes over time as the token supply expands or contracts. However, the internal `amount` and `balances` ledger remain static. On a positive rebase, surplus tokens accumulate in the contract with no accounting entry and no way to extract them (no sweep function). On a negative rebase, the contract's actual balance decreases below its obligations, causing later `withdraw()` calls to revert.

**Impact**: For negative rebase: insolvency (same pattern as CS-3 but caused by rebase rather than transfer fee). For positive rebase: tokens permanently trapped. Severity is Low because rebasing tokens are a known niche category, and the protocol documentation/design context does not claim support for them. [TRACE: deposit 1000 stETH → negative rebase of 5% → contract holds 950 tokens → deal settles crediting 1000 to balances → withdraw of last 50 tokens fails].
**Evidence**: [CODE] L109: `d.amount = amount` stores fixed snapshot. [CODE] L126: `uint256 total = uint256(d.amount)` reads fixed snapshot regardless of actual balance.

### Precondition Analysis
**Missing Precondition**: Payment token must be a rebasing token
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard fixed-supply ERC20 tokens do not change balances without explicit transfer calls

### Postcondition Analysis
**Postconditions Created**: (Negative rebase) Contract actual balance < sum(internal balances); (Positive rebase) surplus tokens trapped
**Postcondition Types**: [BALANCE]
**Who Benefits**: (Negative rebase) Early withdrawers; (Positive rebase) No one — tokens are trapped

---

## Finding [CS-5]: Operator Registration Not Re-Checked at Score Time — Deregistered Operator Still Receives Fees

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(single-step settlement)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✗(single entity), R6:✓ (operator is semi-trusted role — bidirectional analysis performed), R8:✓ (operator registration is external state cached at deposit, not re-validated at score), R10:✓, R11:✗(no external tokens), R13:✓ (this is "by design" per deposit-time check, but impacts depositor expectation), R14:✗(no aggregate variables), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L95-L98 (deposit check), L129-L134 (score fee distribution)
**Description**: Operator registration is validated only at `deposit()` time (L97: `if (!registeredOperators[operator]) revert UnregisteredOperator()`). The `score()` function (L129-L134) distributes the fee to `d.operator` without re-checking whether the operator is still registered. An operator can call `setOperatorRegistration(false)` after deals have been created referencing them, and still receive fees when those deals are scored.

This is a multi-step operation where external state (operator registration) is cached at step 1 (deposit) and not re-validated at step N (score).

```solidity
// deposit() L95-98: Registration checked at deposit time only
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}

// score() L129-134: No re-check of registration
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount;
if (fee > 0) {
    balances[d.operator] += fee;  // Operator may be deregistered
}
```

**Bidirectional Role Analysis (R6)**:
- **Direction 1 (Operator harms users)**: Operator deregisters → no direct harm, fees still route correctly. Operator cannot change fee amount or redirect funds.
- **Direction 2 (Users exploit Operator)**: Depositor cannot force fees to unregistered operator for harm. The operator address is depositor-chosen, so depositor accepted this operator.

**Impact**: Minimal. The depositor chose the operator and fee at deposit time. The fee routing is deterministic from deal creation. An operator deregistering does not change the economic outcome. This is informational because: (1) no funds are lost, (2) the depositor explicitly selected this operator, (3) the fee was agreed upon at deposit time. [TRACE: operator deregisters → score() called → fee still credited to balances[operator] → operator withdraws → no different from if operator stayed registered].
**Evidence**: [CODE] L97: registration check at deposit only. [CODE] L129-134: no registration check at score. [CODE] L73-76: setOperatorRegistration allows deregistration at any time.

### Postcondition Analysis
**Postconditions Created**: Fee credited to deregistered operator's balance
**Postcondition Types**: [STATE]
**Who Benefits**: The (now-deregistered) operator can still withdraw their earned fees

---

## Finding [CS-6]: Fee Truncation to Zero for Small Amounts When feeBps > 0

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4 | ✗5(N/A no emission)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role exploiting this), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R13:✓ (by-design truncation, but impacts operator), R14:✗(no aggregate variables), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L129
**Description**: The fee calculation `fee = total * uint256(d.feeBps) / 10_000` truncates toward zero due to integer division. For small deal amounts, the fee rounds to zero even when `feeBps > 0`. The operator receives nothing despite being specified with a non-zero fee rate.

### Fee Formula Verification (Economic Design Section 4a)

| Fee Param (feeBps) | Value | Formula | Input Amount | Expected Output | Actual Output | Match? |
|---------------------|-------|---------|-------------|----------------|---------------|--------|
| feeBps | 100 (1%) | total * 100 / 10000 | 1e18 (1 token, 18 dec) | 1e16 | 1e16 | YES |
| feeBps | 500 (5%) | total * 500 / 10000 | 1e18 | 5e16 | 5e16 | YES |
| feeBps | 1000 (10%) | total * 1000 / 10000 | 1e18 | 1e17 | 1e17 | YES |
| feeBps | 1 (0.01%) | total * 1 / 10000 | 99 | 0.0099 → 0 | 0 | TRUNCATION |
| feeBps | 5000 (50%) | total * 5000 / 10000 | 1 | 0.5 → 0 | 0 | TRUNCATION |

[BOUNDARY: feeBps=1, amount=9999 → fee = 9999*1/10000 = 0 (truncated). Operator gets nothing.]
[BOUNDARY: feeBps=5000, amount=1 → fee = 1*5000/10000 = 0. Operator gets nothing, beneficiary gets full amount.]

**Impact**: For tokens with low decimals (e.g., USDC with 6 decimals) or very small deal amounts, operators may systematically receive zero fees. For example, a deal of 99 USDC units (0.000099 USDC) with feeBps=1 produces zero fee. This is a rounding dust issue. The fund conservation invariant holds: `beneficiaryAmount = total - fee = total - 0 = total`. No tokens are lost — the dust simply stays with the beneficiary.

**Anti-Normalization (R13)**: Who is harmed? The operator, who agreed to a fee rate but receives nothing. Can they avoid it? Yes — operators can refuse deals with amounts below a meaningful fee threshold (off-chain). Is it documented? No. Could the protocol avoid this? Yes — use `mulDivUp` or set a minimum amount. But the impact is negligible for any real-world deal amount.
**Evidence**: [CODE] L129: `uint256 fee = total * uint256(d.feeBps) / 10_000;` — standard integer division truncation.

### Postcondition Analysis
**Postconditions Created**: Operator credited 0 fee despite non-zero feeBps; beneficiary receives full amount
**Postcondition Types**: [BALANCE]
**Who Benefits**: Beneficiary receives the fee dust; operator loses dust-level fee

---

## Finding [CS-7]: No Recovery Mechanism for Unsolicited Token Transfers — Tokens Permanently Trapped

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,5b,6,8,9 | ✗4(N/A),7(N/A)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓ (unsolicited token transfer creates trapped funds), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol (contract-wide — no sweep/rescue function)
**Description**: The contract has no `sweep()`, `rescue()`, or admin recovery function. Tokens sent directly to the contract via `paymentToken.transfer(address(this), amount)` (bypassing `deposit()`) are not tracked in the `balances` mapping or any Deal struct. These tokens become permanently trapped. The contract does not use `balanceOf(address(this))` anywhere, so the trapped tokens do not affect protocol accounting or create inflation/theft vectors — they are simply lost.

Additionally, if any ERC20 token OTHER than `paymentToken` is sent to the contract, those tokens are also permanently trapped (no function exists to transfer arbitrary tokens out).

**Impact**: Permanent loss of accidentally sent tokens. No inflation or theft vector (internal ledger is independent of actual balance). This is a pure trapped-funds scenario with no exploitation path. Severity is Low because: (1) requires user error (sending tokens directly), (2) no security impact to protocol operations, (3) common pattern in minimal contracts. [TRACE: user calls paymentToken.transfer(contractAddr, 1000) → contract balance increases by 1000 → no internal state changes → tokens trapped forever].
**Evidence**: [CODE] No `sweep` or `rescue` function in the 170-line contract. [CODE] `balances` mapping is the sole exit path, and only `score()`, `refund()`, and `withdraw()` modify it. Direct transfers bypass all of these.

### Postcondition Analysis
**Postconditions Created**: Contract holds tokens with no corresponding internal balance entry; tokens are irrecoverable
**Postcondition Types**: [BALANCE]
**Who Benefits**: No one — pure loss for the sender

---

## Finding [CS-8]: Deadline Boundary Condition — Arbiter Can Score at Exact Deadline, Depositor Cannot Refund

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(N/A)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✗(single entity), R6:✓ (arbiter is semi-trusted role — can exploit timing at boundary), R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R13:✓ (by-design boundary, but asymmetric), R14:✗(no aggregate variables), R15:✗(no flash-loan state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L123, L147
**Description**: The scoring function uses `block.timestamp > d.deadline` to revert (L123), meaning scoring is allowed when `block.timestamp == d.deadline`. The refund function uses `block.timestamp <= d.deadline` to revert (L147), meaning refund is blocked when `block.timestamp == d.deadline`. At the exact deadline timestamp, only scoring is possible, not refunding. There is no gap or overlap — the two conditions are complementary.

```solidity
// score() L123:
if (block.timestamp > d.deadline) revert DeadlinePassed();  // Allows scoring AT deadline

// refund() L147:
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();  // Blocks refund AT deadline
```

**Anti-Normalization (R13)**: (1) Who is harmed? Potentially the depositor, who might expect refund availability at the exact deadline. (2) Can they avoid it? Yes — depositors can attempt refund one second after deadline. (3) Is it documented? The event/error names suggest the design intent. (4) Alternative design? Using `>=` for score would create the same asymmetry in the other direction. The current design is consistent — no gap, no overlap.

**Bidirectional Role Analysis (R6)**: An arbiter could strategically wait until the exact deadline block to score, giving the depositor minimal warning. However, since the arbiter was chosen by the depositor and the deadline was set by the depositor, this is within the depositor's accepted trust boundary.

**Impact**: Minimal. At `block.timestamp == d.deadline`, the arbiter can still score but the depositor cannot yet refund. This is a 1-second window (in practice, one block slot of ~12 seconds on Ethereum). The design is internally consistent — there is no moment where both or neither action is available. This is an informational observation about the boundary semantics.
**Evidence**: [CODE] L123: `>` operator allows scoring at boundary. [CODE] L147: `<=` operator blocks refund at boundary.

---

## Parameter Boundary Analysis (Economic Design Section 1)

| Parameter | Setter | Min Value | Max Value | Enforced? | Impact at Min | Impact at Max |
|-----------|--------|-----------|-----------|-----------|---------------|---------------|
| amount | deposit() | 1 (uint96) | 2^96-1 (~7.9e28) | YES (>0 at L89) | 1 wei deal — fee truncates to 0 | Max deal size ~79.2B tokens at 18 dec |
| feeBps | deposit() | 0 | 5000 | YES (L94) | No fee, operator can be address(0) | 50% fee to operator |
| threshold | deposit() | 1 | 100 | YES (L93) | Score of 1+ passes — very easy to pass | Score must be exactly 100+ — hard to pass |
| deadline | deposit() | block.timestamp+1 | 2^32-1 (year ~2106) | YES (L92, must be > block.timestamp) | 1-second scoring window | Effectively permanent deal |
| score value | score() | 0 | 255 (uint8) | NO explicit bounds | Always fails (threshold >= 1) | Always passes (threshold <= 100) |

[BOUNDARY: threshold=1, score=1 → passes. threshold=100, score=99 → fails. threshold=100, score=100 → passes.]
[BOUNDARY: feeBps=5000, amount=2 → fee=1, beneficiaryAmount=1. Conservation: 1+1=2=amount. ✓]
[BOUNDARY: feeBps=5000, amount=1 → fee=0, beneficiaryAmount=1. Conservation: 0+1=1=amount. ✓]

## Economic Invariant Identification (Section 2)

| Invariant | Parameters Involved | Can Admin Break It? | Functions That Assume It |
|-----------|-------------------|-------------------|------------------------|
| Conservation: beneficiaryAmount + fee == total | feeBps, amount | No admin role exists | score() L129-131 |
| Single settlement: settled can only transition false→true | settled flag | No admin role exists | score() L121, refund() L146 |
| Balance sufficiency: contract.balanceOf >= sum(balances) | All deal amounts | N/A (no admin) | withdraw() L161 assumes sufficient balance |

The balance sufficiency invariant can be broken by fee-on-transfer tokens (CS-3) or negative rebasing tokens (CS-4), but not by any admin action (no admin exists).

---

## Chain Summary

| Finding | Postconditions Created | Postcondition Types | Missing Preconditions (if PARTIAL/REFUTED) | Precondition Types |
|---------|----------------------|--------------------|--------------------------------------------|-------------------|
| [CS-1] Reentrancy in deposit() | Tokens trapped (double-pull, single accounting); contract balance > internal ledger sum | BALANCE, STATE | Payment token must support transfer hooks (ERC777/callback) | EXTERNAL |
| [CS-2] Non-bool-returning tokens | Complete DoS of deposit and withdraw | STATE | N/A (CONFIRMED for non-bool tokens) | - |
| [CS-3] Fee-on-transfer insolvency | Contract balance < sum(internal balances); last withdrawers cannot withdraw | BALANCE, STATE | N/A (CONFIRMED for FoT tokens) | - |
| [CS-4] Rebasing token drift | (Negative) balance < obligations; (Positive) surplus trapped | BALANCE | Payment token must be rebasing | EXTERNAL |
| [CS-5] Operator deregistration | Fee credited to deregistered operator | STATE | N/A (CONFIRMED - informational) | - |
| [CS-6] Fee truncation | Operator gets 0 fee; beneficiary gets full amount | BALANCE | N/A (CONFIRMED - informational) | - |
| [CS-7] Trapped unsolicited tokens | Irrecoverable tokens in contract | BALANCE | N/A (CONFIRMED) | - |
| [CS-8] Deadline boundary | Arbiter can score at exact deadline; depositor cannot refund | TIMING | N/A (CONFIRMED - informational) | - |
