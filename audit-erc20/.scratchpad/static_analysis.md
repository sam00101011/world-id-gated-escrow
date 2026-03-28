# Static Analysis Results
# Source: grep-based fallback (SLITHER_AVAILABLE = false)
# File: src/ThresholdGatedDrainERC20.sol

---

## SLITHER STATUS
SLITHER_AVAILABLE = false — MCP tools not present. All checks performed via grep and manual code trace.

---

## CHECK 1: Reentrancy (reentrancy-eth, reentrancy-no-eth)

### withdraw() — L157-L164
Pattern: Checks-Effects-Interactions ✓
- L158: `uint256 amount = balances[msg.sender]` — read
- L159: `if (amount == 0) revert NoBalance()` — check
- L160: `balances[msg.sender] = 0` — EFFECT (zeroed before call)
- L161: `paymentToken.transfer(msg.sender, amount)` — INTERACTION
**RESULT: SAFE** — reentrancy protected by CEI pattern. Even if paymentToken is an ERC777 with callback hooks, balance is zeroed before transfer.

### deposit() — L79-L115
- L103: External call `paymentToken.transferFrom(...)` occurs AFTER state writes (L100-L112)
- State written: `deals[msg.sender][id]` (L100, L106-L112) including `d.amount = amount` (L109)
- If transferFrom re-enters deposit() with SAME id: `d.amount != 0` guard at L101 prevents re-entry → SAFE
- If transferFrom re-enters deposit() with DIFFERENT id: new deal created, new transferFrom called — recursive but each deal is independent. Funds could be deposited for deals that haven't received tokens yet.
- **RESULT: LOW RISK** — same-id re-entry blocked; different-id re-entry possible but bounded by token balance.

### score() / refund() — No external calls
**RESULT: SAFE** — no external calls, only internal state mutations.

---

## CHECK 2: Unchecked Return Values (unchecked-transfer)

| Location | Call | Return Captured? | Status |
|----------|------|-----------------|--------|
| L103 | paymentToken.transferFrom(...) | YES: `bool ok = ...` + `if (!ok) revert` | SAFE |
| L161 | paymentToken.transfer(...) | YES: `bool ok = ...` + `if (!ok) revert` | SAFE |

**RESULT: CLEAN** — all token transfer return values checked.

---

## CHECK 3: Divide-Before-Multiply

L129: `uint256 fee = total * uint256(d.feeBps) / 10_000;`
- Multiplication: `total * uint256(d.feeBps)`
- Division: `/ 10_000`
- Order: multiply first, then divide ✓ — correct order, minimizes precision loss
**RESULT: CLEAN**

---

## CHECK 4: Costly Loops / Calls in Loops

No loops found in the contract.
**RESULT: N/A**

---

## CHECK 5: Dead Code

- No dead functions identified
- All 6 public/external functions have clear use cases
- No unreachable code paths detected
**RESULT: CLEAN**

---

## CHECK 6: Unused State Variables

- `deals`: used in deposit, score, refund ✓
- `balances`: used in score, refund, withdraw, balanceOf ✓
- `registeredOperators`: used in deposit (L97) and setOperatorRegistration ✓
- `paymentToken`: used in deposit (L103) and withdraw (L161) ✓
**RESULT: CLEAN**

---

## CHECK 7: Unused Struct Fields

### Deal struct field usage:
| Field | Written | Read | Status |
|-------|---------|------|--------|
| beneficiary | deposit L106 | score L131 | USED |
| arbiter | deposit L107 | score L122 | USED |
| operator | deposit L108 | score L133 | USED |
| amount | deposit L109 | score L126, refund L150, existence check L101/L120/L145 | USED |
| deadline | deposit L110 | score L123, refund L147 | USED |
| feeBps | deposit L111 | score L129 | USED |
| threshold | deposit L112 | score L128 | USED |
| settled | deposit: not set (defaults false), score L125, refund L149 | score L121, refund L146 | USED |

**RESULT: CLEAN** — all struct fields used.

---

## CHECK 8: Integer Overflow/Underflow (Solidity 0.8.28)

All arithmetic uses Solidity 0.8.28 built-in overflow protection.

Explicit arithmetic operations:
- L129: `total * uint256(d.feeBps)` — max: type(uint96).max * 5000 = ~3.9e28 → fits in uint256 ✓
- L130: `total - fee` — fee ≤ total (feeBps ≤ 5000 → fee ≤ total/2) → no underflow ✓
- L131: `balances[d.beneficiary] += beneficiaryAmount` — could overflow if balance accumulates, but unlikely in practice
- L133: `balances[d.operator] += fee` — same note
- L137: `balances[depositor] += total` — same note
- L151: `balances[msg.sender] += uint256(amt)` — same note

**RESULT: NO ISSUES** — 0.8+ protections cover all arithmetic.

---

## CHECK 9: Access Control Gaps

| Privileged Operation | Guard | Notes |
|---------------------|-------|-------|
| Score a deal | `msg.sender == d.arbiter` | Arbiter is per-deal, set by depositor |
| Refund a deal | `msg.sender == depositor` (implicit: `deals[msg.sender][id]`) | Only depositor can refund their own deal |
| Withdraw | None beyond `balances[msg.sender] > 0` | Pull pattern — can only withdraw own balance |
| Register operator | None | Anyone can self-register — by design |
| Set paymentToken | None — immutable | Cannot be changed after deploy |

**POTENTIAL FINDING**: No zero-address check for `_paymentToken` in constructor.

---

## CHECK 10: Timestamp Manipulation

| Location | Usage | Risk |
|----------|-------|------|
| L92 | `deadline <= block.timestamp` | Deposit deadline must be in future |
| L123 | `block.timestamp > d.deadline` | Score must be before deadline |
| L147 | `block.timestamp <= d.deadline` | Refund only after deadline |

- All comparisons use `>` or `<=` (not `==`), so miner timestamp manipulation (±15s) has minimal impact unless deadline is set very close to current time.
- No duration gaps: `score` uses `> d.deadline` and `refund` uses `<= d.deadline` — these are strict complements, no ambiguous state at exactly the deadline second.
**RESULT: LOW RISK**

---

## CHECK 11: ID Collision / Deal Existence

- Deal ID is `bytes32 id` supplied by depositor (user-controlled)
- Keyed by `deals[depositor][id]` — namespace is per-depositor, so id collision between different depositors is not an issue
- Same depositor can reuse an id only if the previous deal is settled AND amount is 0... but amount is NEVER cleared to 0 after settlement — `d.settled = true` but `d.amount` stays at original value
- L101: `if (d.amount != 0 || d.settled) revert DealExists()` — once a deal is created, the same depositor+id combination is permanently blocked

**POTENTIAL FINDING (INFORMATIONAL)**: Deal slots are permanently consumed — depositors cannot reuse the same bytes32 id even after a deal fully settles. This is a UX limitation but not a security issue.

---

## CHECK 12: Fee Rounding Analysis

L129: `uint256 fee = total * uint256(d.feeBps) / 10_000`
L130: `uint256 beneficiaryAmount = total - fee`

- Rounding: integer division truncates → fee rounds DOWN → beneficiary gets slightly more than expected
- Fee conservation: `fee + beneficiaryAmount = fee + (total - fee) = total` ✓ — no dust trapped
- testFuzz_feeConservation confirms this: 256 runs passed

**RESULT: CLEAN** — fee math is conservative (rounds in beneficiary's favor).

---

## CHECK 13: Score Value Range

L118: `score(address depositor, bytes32 id, uint8 value)`
L128: `if (value >= d.threshold)`
- `value` is uint8 (0-255), `threshold` is uint8 (1-100)
- No upper bound check on `value` — arbiter can submit value > 100 (e.g., 200), which would pass any threshold ≤ 100
- This is NOT a vulnerability: the arbiter is a trusted party per the deal terms set by depositor
- However, a score of e.g. 200/100 is semantically odd — informational quality issue

**RESULT: INFORMATIONAL**

---

## CHECK 14: Zero Payment Token Constructor

L68-L70:
```solidity
constructor(address _paymentToken) {
    paymentToken = IERC20(_paymentToken);
}
```
No `require(_paymentToken != address(0))` check.
If deployed with zero address, all deposits/withdrawals fail at the token call.
**RESULT: LOW / INFORMATIONAL**

---

## Summary of Static Analysis Findings

| # | Severity | Title | Location |
|---|----------|-------|---------|
| SA-1 | Informational | No zero-address check for paymentToken in constructor | L68-L70 |
| SA-2 | Informational | Deal slots permanently consumed — id reuse blocked even after settlement | L101 |
| SA-3 | Informational | Score value not bounded to 0-100 (arbiter can submit 0-255) | L118, L128 |
| SA-4 | Low | Token compatibility: non-standard tokens (no return, fee-on-transfer, rebasing) may cause issues | L103, L161 |
| SA-5 | Note | deposit() CEI: different-id re-entry possible but bounded | L100-L114 |
