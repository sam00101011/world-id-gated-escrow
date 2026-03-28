# Blind Spot Scanner B Findings
# Guards, Visibility, and Inheritance
# Checks performed: Admin griefability (N/A), Permissionless visibility audit, Inherited capability completeness (N/A), Override safety (N/A)
# Novel focus: Guard completeness, arithmetic edge cases, event data accuracy, ETH lock, deadline boundary precision

---

## Finding [BLIND-B1]: Fee Truncates to Zero on Sub-10000/feeBps Amount Deposits

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(no global admin) | ✗7(N/A single token)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role—arithmetic property)], [R8:✗(single-step)], [R10:✓], [R11:✗(no external tokens)], [R14:✗(no aggregate variables)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L129

**Description**:
The fee calculation at L129 uses integer division: `fee = total * feeBps / 10_000`. For any deposit `amount` where `amount * feeBps < 10_000`, the fee truncates to 0. With `feeBps = 5000` (50%), any deposit with `amount == 1` yields `fee = 1 * 5000 / 10_000 = 0`. With `feeBps = 1` (0.01%), any deposit with `amount < 10_000` yields `fee = 0`. The operator address is stored in the deal and `registeredOperators[operator]` was checked at deposit time, but when the deal is scored, the operator receives no fee despite the feeBps commitment in the deal. The `if (fee > 0)` guard at L132 silently skips the balance credit.

**Impact**:
- Operators participating in low-value deals receive 0 fees even when the agreed feeBps is non-zero.
- A depositor could systematically grief a specific operator by creating many dust deals (amount=1), causing the operator to expend gas on registration and any off-chain processing for zero compensation.
- No fund loss for depositors or beneficiaries — the beneficiary receives the full `total` amount (`beneficiaryAmount = total - fee = total - 0 = total`).
- At worst, a depositor retains a small rounding gain at the operator's expense.

**Evidence**:
```solidity
// L129-L134
uint256 fee = total * uint256(d.feeBps) / 10_000;  // truncates to 0 when total * feeBps < 10_000
uint256 beneficiaryAmount = total - fee;             // beneficiary gets full amount
balances[d.beneficiary] += beneficiaryAmount;
if (fee > 0) {                                        // operator silently skips credit
    balances[d.operator] += fee;
}
```

---

## Finding [BLIND-B2]: DealScored Event Omits Depositor Refund Amount When Score Fails

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(no role) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✗(single-step)], [R10:✗(single fixed state)], [R11:✗(no external tokens)], [R14:✗(no aggregate)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L138

**Description**:
When `value < d.threshold` (score fails), the deal amount is credited to the depositor's balance at L137: `balances[depositor] += total`. The emitted `DealScored` event at L138 uses hardcoded zeros for both `beneficiaryAmount` and `operatorFee`: `emit DealScored(depositor, id, value, false, 0, 0)`. The amount returned to the depositor (`total`) is not captured in any event field when a deal fails.

Off-chain indexers and monitoring systems relying solely on events cannot reconstruct the refunded amount without reading on-chain state (`balances[depositor]` before/after) or the `Deal.amount` storage slot. This contrasts with the `DealRefunded` event (L153) which correctly emits the `uint96 amt` that was refunded. The asymmetry means failed deals processed via `score()` are less observable than deals refunded via `refund()`.

**Impact**:
- Reduced observability for off-chain infrastructure — analytics, dashboards, and monitors cannot determine the depositor's returned amount from the `DealScored` event alone.
- No security impact on contract state or fund safety.

**Evidence**:
```solidity
// L136-L139 (score fails branch)
} else {
    balances[depositor] += total;   // total credited to depositor — not in event
    emit DealScored(depositor, id, value, false, 0, 0);  // 0,0 obscures the depositor refund
}

// Compare with refund() — correctly emits the amount:
// L153: emit DealRefunded(msg.sender, id, amt);
```

---

## Finding [BLIND-B3]: Native ETH Sent to Contract Is Permanently Locked

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(no role) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✗(single-step)], [R10:✗(single fixed state)], [R11:✓], [R14:✗(no aggregate)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L9 (contract-level)

**Description**:
The contract declares no `receive()` or `fallback()` function, and no function is marked `payable`. In Solidity 0.8.28, attempting to send ETH via a plain transfer (`.transfer()` or `.send()`) or `call{value: X}("")` will revert because no payable fallback exists. However, ETH sent via `SELFDESTRUCT` from another contract, or as a coinbase reward to the contract address (in edge cases), bypasses the `receive()` check and is deposited directly into the contract's balance.

Any ETH deposited via `SELFDESTRUCT` or coinbase assignment has no withdrawal path — the contract contains no ETH sweep mechanism, no `receive()`, and no payable functions. Such ETH is permanently locked.

**Impact**:
- ETH deposited via forced-send mechanisms (`SELFDESTRUCT`) cannot be recovered.
- Not exploitable by an external attacker to harm protocol users — the worst case is accidental loss by a party who force-sends ETH to this address.
- No interaction with the ERC20 payment logic.

**Evidence**:
```solidity
// No receive() function defined
// No fallback() function defined
// No payable modifier on any function
// No ETH withdrawal path exists
```

---

## Finding [BLIND-B4]: Exact-Deadline-Block Exclusivity — Arbiter Can Score While Depositor Cannot Refund

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(R6 partial — arbiter is semi-trusted) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✓], [R8:✗(single-step)], [R10:✓], [R11:✗(no external tokens)], [R14:✗(no aggregate)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L123, L147

**Description**:
The deadline boundary conditions for `score()` and `refund()` create an exclusive single-block window at `block.timestamp == d.deadline` that only the arbiter can exploit:

- `score()` at L123: `if (block.timestamp > d.deadline) revert DeadlinePassed()` — scoring is allowed when `block.timestamp == d.deadline` (strict greater-than).
- `refund()` at L147: `if (block.timestamp <= d.deadline) revert DeadlineNotPassed()` — refund is blocked when `block.timestamp == d.deadline` (less-than-or-equal).

At the exact deadline block, the arbiter retains the unilateral ability to call `score()` and determine fund routing (pass to beneficiary or fail back to depositor), while the depositor is simultaneously prevented from calling `refund()`. This one-block gap extends the arbiter's effective scoring window to include the deadline block itself.

A malicious or colluding arbiter who has been withholding their score (griefing per U-6) can observe the blockchain, wait until the deadline block is imminent, and score at the last possible moment — denying the depositor any chance to anticipate the refund block. In practice this is a 12-second window on Ethereum mainnet.

This finding is distinct from but related to U-6 (arbiter omission grief) and U-8 (arbiter unilateral power). Those findings address the general design; this finding addresses the specific off-by-one in deadline comparison operators that extends arbiter power into the deadline block.

**Impact**:
- Depositors cannot recover funds via `refund()` at the exact deadline block even though the deadline has technically been reached.
- Arbiter retains an additional 1-block window (~12 seconds on Ethereum) beyond what depositors may expect.
- Combined with U-6 (arbiter omission) and U-8 (unilateral routing), a sophisticated arbiter can maximize their advantage by scoring at the deadline block to prevent any race condition with the depositor's refund.

**Evidence**:
```solidity
// score() — deadline block IS allowed for scoring (strict >)
if (block.timestamp > d.deadline) revert DeadlinePassed();  // L123

// refund() — deadline block IS NOT allowed for refund (non-strict <=)
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();  // L147

// At block.timestamp == d.deadline:
// score() → does NOT revert (passes check)
// refund() → DOES revert (fails check)
// → Arbiter has exclusive control for one block
```

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| BLIND-B1 | L129 | Integer division truncates fee to 0 on dust deposits | CONFIRMED | Informational | BALANCE (amount < 10000/feeBps) | BALANCE (operator loses earned fee) |
| BLIND-B2 | L138 | DealScored event omits depositor refund amount on fail branch | CONFIRMED | Informational | -- | -- (observability gap, no fund impact) |
| BLIND-B3 | contract-level | No receive()/fallback(); forced ETH has no withdrawal | CONFIRMED | Informational | EXTERNAL (SELFDESTRUCT/coinbase) | BALANCE (ETH permanently locked) |
| BLIND-B4 | L123, L147 | Off-by-one in deadline comparison grants arbiter exclusive deadline block | CONFIRMED | Informational | TIMING (block.timestamp == deadline) | ACCESS (arbiter retains control; depositor cannot refund) |
