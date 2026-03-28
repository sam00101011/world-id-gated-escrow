# External Contract Verification

## External Dependencies

### 1. Payment Token (IERC20)

| Property | Value |
|----------|-------|
| Type | ERC20 token |
| Set via | Constructor parameter `_paymentToken` |
| Mutability | Immutable (set once at deployment) |
| Production address | UNVERIFIED - no deployment data in codebase |
| Verification status | UNVERIFIED |

### Interface Used

```solidity
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}
```

This is a **minimal** IERC20 interface. Only `transfer` and `transferFrom` are used. Notably absent:
- `approve` / `allowance` (depositors must approve externally before calling `deposit()`)
- `balanceOf` (contract never checks its own token balance)
- `decimals` / `name` / `symbol` (no metadata queries)

### Token Assumptions

| # | Assumption | Risk if Violated | Severity Estimate |
|---|-----------|-----------------|-------------------|
| 1 | `transferFrom` returns `true` on success | Contract checks return value, reverts on `false`. Tokens that do NOT return a bool (USDT on some chains) would cause revert due to ABI decoding failure. | Medium - limits token compatibility |
| 2 | `transfer` returns `true` on success | Same as above for withdrawals. | Medium |
| 3 | No fee-on-transfer | Contract assumes `amount` tokens arrive when `transferFrom(sender, this, amount)` is called. Fee-on-transfer tokens would cause accounting mismatch: contract credits `amount` in deal but holds less. Over time, later withdrawals would fail (insufficient balance). | High - fund loss for last withdrawers |
| 4 | No rebasing | Contract stores exact `amount` in Deal struct. Rebasing tokens would change actual balance without updating stored amounts. | Medium - accounting drift |
| 5 | No blacklisting | If beneficiary/operator/depositor gets blacklisted between deposit and withdrawal, their `withdraw()` call would fail. Funds locked permanently in `balances` mapping. | Medium - permanent fund lock for affected user |
| 6 | No callback/hook on transfer | ERC-777 style hooks could enable reentrancy. However, `withdraw()` uses CEI pattern (balance zeroed before transfer), so reentrancy on withdraw is mitigated. `deposit()` calls `transferFrom` before writing state, but the deal existence check (`d.amount != 0 || d.settled`) would prevent re-deposit to same slot. | Low - mitigated by design |
| 7 | Standard uint256 amounts | Contract uses `uint96` for deal amounts (max 79,228,162,514,264,337,593,543,950,335). For 18-decimal tokens this is ~79.2 billion tokens. Sufficient for most tokens but could be limiting for high-supply meme tokens. | Low - user-facing limitation |

### Unsolicited Token Transfers

ERC20 tokens CAN be sent to the contract address directly (via `transfer()` to the contract address). These tokens would be:
- **Permanently locked** - no sweep function exists
- **Not reflected in any state variable** - `balances` mapping is only updated through `score()`, `refund()`, and internal accounting
- **Cannot affect deal accounting** - deals track amounts via struct fields, not contract balance

This is NOT a vulnerability (no fund loss for protocol users), but unsolicited tokens are irrecoverable.

## No Other External Dependencies

The contract has:
- No oracle dependencies
- No governance/admin external calls
- No cross-contract calls other than the payment token
- No proxy/implementation patterns
- No external library imports
