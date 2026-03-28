## Critical Findings

No critical findings identified.

## High Findings

### [H-01] Fee-on-Transfer Token Causes Progressive Contract Insolvency [VERIFIED]

**Severity**: High
**Location**: `ThresholdGatedDrainERC20.sol:L103`, `ThresholdGatedDrainERC20.sol:L109`
**Confidence**: HIGH (4 agents confirmed, Static Analysis: grep-based, PoC: PASS)

**Description**:

The `deposit()` function transfers tokens from the depositor and records the requested amount directly in deal storage without measuring how many tokens the contract actually received. When the configured `paymentToken` is a fee-on-transfer (FOT) token -- a token that deducts a percentage on every transfer -- the contract receives fewer tokens than it records.

The vulnerable code in `deposit()`:

```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount)); // L103
if (!ok) revert TokenTransferFailed();                                           // L104

d.amount = amount; // L109 — stores the REQUESTED amount, not the RECEIVED amount
```

When a FOT token with a 1% fee is used, a deposit of 1,000 tokens results in only 990 tokens arriving at the contract, but `d.amount` records the full 1,000. When `score()` later processes the deal, it reads `d.amount` at L126 and credits the full 1,000 to the beneficiary's internal balance:

```solidity
uint256 total = uint256(d.amount);           // L126 — reads the inflated amount
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount; // L131 — credits more than received
```

Each deposit widens the gap between the contract's actual token holdings and the sum of all internal balance credits. The deficit grows linearly: after N deposits of size `amount` with a fee rate `f`, the total shortfall is `N * amount * f`. When users call `withdraw()`, the contract attempts to transfer the full credited balance at L161. Early withdrawers succeed because sufficient tokens remain, but the last user(s) to withdraw face a revert because the contract no longer holds enough tokens to cover their credited balance:

```solidity
bool ok = paymentToken.transfer(msg.sender, amount); // L161 — fails for last user
if (!ok) revert TokenTransferFailed();                // L162 — permanent fund loss
```

This creates a "musical chairs" insolvency pattern where the last beneficiary permanently loses access to their funds.

**Impact**:

Direct, permanent fund loss for the last user(s) to withdraw from a contract instance deployed with a fee-on-transfer token. The deficit is proportional to total protocol volume:

- A 1% fee on $1M total value locked across 10 equal depositors produces a $10,000 unrecoverable deficit.
- The shortfall is systemic and unavoidable once a FOT token is configured -- it accumulates with every deposit and cannot be recovered by any protocol mechanism.
- The affected users receive `TokenTransferFailed` errors with no alternative withdrawal path.

Fee-on-transfer tokens exist on Ethereum mainnet (e.g., PAXG charges 0.02% on transfers, and USDT has a dormant but toggle-able fee mechanism). The contract provides no on-chain guard preventing deployment with such tokens.

**PoC Result**:

Two Foundry tests were executed, both passing:

1. **`test_H1_FeeOnTransferInsolvency`**: Two depositors each deposit 1,000 tokens using a 1% FOT mock token. After both deals are scored, `beneficiary1` successfully withdraws 1,000 tokens. `beneficiary2` then attempts to withdraw their credited 1,000 tokens, but the contract only holds 980 tokens. The call reverts with `TokenTransferFailed`, confirming permanent fund loss of 20 tokens.

2. **`test_H1_InsolvencyDeficitGrowsLinearly`**: Ten depositors each deposit 1,000 tokens. The test confirms the contract's actual balance (9,900 tokens) diverges from total internal credits (10,000 tokens) by exactly `N * amount * fee_rate = 100 tokens`, demonstrating linear deficit growth.

```
Suite result: ok. 2 passed; 0 failed; 0 skipped

Key metrics from test output:
  Contract actual balance after 2 deposits:  1,980e18 tokens
  Total internal credits after 2 deposits:   2,000e18 tokens
  Deficit after 10 deposits:                   100e18 tokens
  Beneficiary2 withdraw() result:            REVERTED (TokenTransferFailed)
```

**Recommendation**:

Use the balance-delta pattern to record the actual number of tokens received rather than the requested amount:

```solidity
uint256 before = paymentToken.balanceOf(address(this));
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
uint256 received = paymentToken.balanceOf(address(this)) - before;
d.amount = uint96(received);
```

This ensures `d.amount` reflects the true tokens held by the contract, eliminating the accounting mismatch regardless of token fee behavior. Note that this fix requires adding a `balanceOf` function to the `IERC20` interface declaration at L4-L7. Alternatively, if fee-on-transfer tokens are intentionally unsupported, document this clearly and consider adding an on-chain check that compares pre- and post-transfer balances, reverting if they differ from the requested amount.
