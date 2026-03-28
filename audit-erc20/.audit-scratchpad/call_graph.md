# Call Graph

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## External Calls

| Caller Function | External Call | Target | Notes |
|-----------------|--------------|--------|-------|
| `deposit()` L103 | `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))` | `paymentToken` (IERC20) | Pulls tokens from depositor |
| `withdraw()` L161 | `paymentToken.transfer(msg.sender, amount)` | `paymentToken` (IERC20) | Pushes tokens to caller |

## Internal Call Graph

```
deposit()
  └── paymentToken.transferFrom() [EXTERNAL]

score()
  └── (no external calls; writes to balances[] mapping only)

refund()
  └── (no external calls; writes to balances[] mapping only)

withdraw()
  └── paymentToken.transfer() [EXTERNAL]

setOperatorRegistration()
  └── (no external calls)

balanceOf()
  └── (pure view)
```

## Call Order Notes

- `score()` and `refund()` follow checks-effects-interactions pattern:
  - They set `d.settled = true` BEFORE writing to `balances[]`
  - They do NOT make external calls; deferred to `withdraw()`
- `withdraw()` follows checks-effects-interactions:
  - Clears balance BEFORE calling `paymentToken.transfer()`
- `deposit()` does NOT follow strict CEI: state is written AFTER the transferFrom call at L103.
  - This is the only function with a potentially CEI-violating pattern.
  - Risk: if `paymentToken` is a reentrant token (ERC777 or similar), re-entrant `deposit()` could be attempted mid-execution, but the deal existence check at L101 (`d.amount != 0`) would prevent double-deposit for the same id.
