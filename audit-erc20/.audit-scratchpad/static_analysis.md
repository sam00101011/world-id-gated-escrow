# Static Analysis

> Method: grep fallback (SLITHER_AVAILABLE = false)
> Detectors covered: reentrancy, unchecked-transfer, divide-before-multiply, costly-loop, calls-loop, dead-code, unused-state
> File: src/ThresholdGatedDrainERC20.sol

---

## Detector: reentrancy-eth / reentrancy-no-eth

**Findings: None (ETH), POTENTIAL (no-ETH)**

The contract does not use native ETH. ERC20 token reentrancy via ERC777/hooks is a concern in `deposit()`.

### deposit() CEI analysis:
```
L103: paymentToken.transferFrom(msg.sender, address(this), amount)  ← EXTERNAL CALL
L106: d.beneficiary = beneficiary                                     ← STATE WRITE AFTER
L107: d.arbiter = arbiter
...
L113: d.amount = amount  ← d.amount is the DealExists guard (L101)
```

**Assessment**: `deposit()` writes state AFTER the external call. If `paymentToken` is an ERC777 token with an `onTransferReceived` hook or a callback mechanism, the hook could re-enter `deposit()` before `d.amount` is set (L113 happens after the call). At the time of re-entry, `d.amount == 0` and `d.settled == false`, so the `DealExists` check at L101 would PASS, allowing a second deposit with the same `id` for the same `depositor`.

**Impact**: Double-deposit with same deal ID possible if `paymentToken` supports callbacks/hooks. Both deposits would credit `d.amount` only once (the second write overwrites the first), but two `transferFrom` calls would have succeeded, effectively "losing" the first deposit's tokens (they enter the contract but are only accounted for once in `d.amount` - the second write). The first deposit's tokens become permanently trapped.

**Severity estimate**: Medium-High (depends on token being ERC777/hookable)

---

## Detector: unchecked-transfer

**Findings: None**

Both `paymentToken.transferFrom()` (L103) and `paymentToken.transfer()` (L161) return values are checked:
- L104: `if (!ok) revert TokenTransferFailed();`
- L162: `if (!ok) revert TokenTransferFailed();`

---

## Detector: divide-before-multiply

**Findings: None**

Only arithmetic at L129:
```solidity
uint256 fee = total * uint256(d.feeBps) / 10_000;
```
Multiply before divide. No issue.

---

## Detector: costly-loop

**Findings: None**

No loops exist in the contract.

---

## Detector: calls-loop

**Findings: None**

No loops exist in the contract.

---

## Detector: dead-code

**Findings: None**

All functions are reachable. No unreachable code paths found.

---

## Detector: unused-state

**Findings: None**

All three storage variables (`deals`, `balances`, `registeredOperators`) are actively read and written.

---

## Additional Grep Checks

### Integer Overflow/Underflow (Solidity 0.8.x - checked by default)

All arithmetic uses Solidity 0.8.28, which has built-in overflow/underflow protection. No `unchecked {}` blocks are present.

```
grep -n "unchecked" src/ThresholdGatedDrainERC20.sol
→ No results
```

### Timestamp Dependence

Uses `block.timestamp` in two places:
- L92: `deadline <= block.timestamp` in deposit()
- L123: `block.timestamp > d.deadline` in score()
- L147: `block.timestamp <= d.deadline` in refund()

Block timestamp can be manipulated by validators (within ~12 second slot time). For deals with short deadlines (e.g., 1 minute), this is a potential concern. For typical 24-hour+ deadlines, negligible risk.

### tx.origin

```
grep -n "tx.origin" src/ThresholdGatedDrainERC20.sol
→ No results
```
No tx.origin usage.

### Delegatecall / Assembly

```
grep -n "delegatecall\|assembly\|sstore\|sload" src/ThresholdGatedDrainERC20.sol
→ No results
```
No low-level calls.

### Selfdestruct

```
grep -n "selfdestruct\|suicide" src/ThresholdGatedDrainERC20.sol
→ No results
```
No selfdestruct.

### Unused struct fields

All Deal struct fields are read:
- `beneficiary`: read at score() L131
- `arbiter`: read at score() L122
- `operator`: read at score() L133
- `amount`: read at score() L126, refund() L150
- `deadline`: read at score() L123, refund() L147
- `feeBps`: read at score() L129
- `threshold`: read at score() L128
- `settled`: read at deposit() L101, score() L121, refund() L146

No unused struct fields.

### Missing Zero-Address Check

The `_paymentToken` constructor argument has no zero-address check:
```solidity
constructor(address _paymentToken) {
    paymentToken = IERC20(_paymentToken);  // no require(_paymentToken != address(0))
}
```
If deployed with `address(0)`, all deposits would revert at the transferFrom call, rendering the contract non-functional. Low risk (deployment-time error, not exploitable post-deployment).

### operator Address When feeBps == 0

When `feeBps == 0`, the operator address is NOT checked:
- L95-98: the operator/registration checks are inside `if (feeBps > 0)`
- `d.operator` is stored as-is (potentially address(0) for zero-fee deals)
- In score() at L132-134: fee is 0, so `if (fee > 0)` block is skipped - no write to `balances[d.operator]`
- No token loss; address(0) as operator for zero-fee deals is harmless.

### Score Value Range (uint8 value parameter in score())

The `value` parameter in `score()` is `uint8` (0-255), but `threshold` is validated to be 1-100 at deposit time. There is NO validation that `value <= 100` in score(). Values 101-255 would still pass the `value >= d.threshold` check. This is likely intentional (score can be > 100 to indicate exceptional performance), but worth noting for spec compliance.
