# External Interfaces

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## Defined Interfaces

### IERC20 (L4-L7)
```solidity
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}
```

**Notes:**
- This is a MINIMAL ERC20 interface - only `transferFrom` and `transfer` are declared
- Does NOT include `approve()`, `allowance()`, `balanceOf()`, `totalSupply()`, or `name()`/`symbol()`
- The contract does NOT call `approve()` on the token
- Return values (`bool ok`) ARE checked: L104 `if (!ok) revert TokenTransferFailed()` and L162 `if (!ok) revert TokenTransferFailed()`

## Imported Libraries / Contracts

None. The contract is self-contained with no imports.

## External Contract Dependencies

| Name | Address | How Set | Used In |
|------|---------|---------|---------|
| `paymentToken` | Constructor arg `_paymentToken` | immutable | `deposit()`, `withdraw()` |

## Token Compatibility Notes

| Token Type | Compatible? | Notes |
|-----------|-------------|-------|
| Standard ERC20 (USDC, DAI, etc.) | Yes | Returns bool from transfer/transferFrom |
| Fee-on-transfer tokens | PARTIAL | Deposited amount is `amount` param, but actual received may be less if token takes fee. `balances[]` will credit `amount` not actual received. |
| Rebasing tokens (stETH) | RISKY | Balance can change while locked in contract; deal amount is fixed at deposit time |
| ERC777 (reentrancy-capable) | RISKY | `transferFrom` hooks could re-enter; see call_graph.md analysis |
| Non-standard (no bool return) | NO | USDT-style non-returning tokens will revert at L104/L162 |
| address(0) as token | Reverts | No explicit check but paymentToken.transferFrom() would call address(0) and revert |
