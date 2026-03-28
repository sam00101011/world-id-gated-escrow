# External Interfaces
# Source: grep fallback
# File: src/ThresholdGatedDrainERC20.sol

## Defined Interfaces

### IERC20 (L4-L7)
```solidity
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}
```

**Notes**:
- Minimal custom interface — does NOT use OpenZeppelin's IERC20
- Only `transfer` and `transferFrom` are declared
- No `approve`, `allowance`, `balanceOf`, `totalSupply`, `name`, `symbol`, or `decimals`
- Returns `bool` — consistent with standard ERC20, but non-standard tokens that return nothing (e.g., USDT on mainnet) would fail the `if (!ok)` check

## External Call Points

| Location | Function | Called On | Return Checked? | Failure Mode |
|----------|----------|-----------|----------------|--------------|
| L103 | transferFrom(msg.sender, address(this), uint256(amount)) | paymentToken | YES — `if (!ok) revert TokenTransferFailed()` | Reverts |
| L161 | transfer(msg.sender, amount) | paymentToken | YES — `if (!ok) revert TokenTransferFailed()` | Reverts |

## Token Compatibility Analysis

| Token Type | Compatible? | Issue |
|------------|------------|-------|
| Standard ERC20 (returns bool) | YES | No issue |
| Non-standard (no return value, e.g. USDT v1) | NO | `bool ok = ...` would fail to decode return — low-level call would succeed but `ok` assignment may behave unexpectedly. Solidity 0.8 with bool assignment: if no return data, the decoding would NOT revert but `ok` would be `true` (empty return data maps to default value). Actually in Solidity 0.8+, calling an external function that returns bool but the callee returns nothing will cause a revert due to ABI decoding. |
| Fee-on-transfer tokens | PARTIAL | Received amount < `amount` parameter — balances would be overstated vs actual holdings |
| Rebasing tokens | PARTIAL | Token balance could decrease after deposit — creates accounting gap |
| ERC777 (reentrancy hooks) | PARTIAL | deposit() CEI: deal stored BEFORE transferFrom call — re-entrant deposit on same id blocked; different id not blocked |

## Libraries Used
- No OpenZeppelin or external library imports
- No `lib/` dependency imports in the main contract
- Standalone contract with minimal interface

## Constructor Argument
- `_paymentToken`: address — no zero-address check at L68-L70
  - If deployed with address(0), all deposits/withdrawals would call address(0) which has no code → the `transferFrom` call would succeed (returns true by default for empty code in some EVM contexts) or fail depending on Solidity version behavior
