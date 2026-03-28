# External Contract Verification: ThresholdGatedDrainERC20

## Summary

The contract has exactly ONE external dependency: the `paymentToken` (IERC20), set as immutable in the constructor.

## External Dependencies

### 1. paymentToken (IERC20)

| Property | Value |
|----------|-------|
| Type | ERC20 token |
| Set in | Constructor (immutable) |
| Production address | Unknown — no deployment info available |
| Verification status | UNVERIFIED |

### Interaction Points

| Function | Call | Direction | Risk |
|----------|------|-----------|------|
| `deposit()` L103 | `paymentToken.transferFrom(msg.sender, address(this), amount)` | Inbound transfer | Fee-on-transfer tokens would cause balance discrepancy |
| `withdraw()` L161 | `paymentToken.transfer(msg.sender, amount)` | Outbound transfer | Rebasing tokens could cause insufficient balance |

### Token Compatibility Risks

| Token Type | Compatible? | Notes |
|------------|-------------|-------|
| Standard ERC20 (USDC, DAI, etc.) | YES | Expected behavior |
| Fee-on-transfer (STA, PAXG) | NO | Contract credits `amount` to internal balance but receives less. Withdraw would fail for last user(s). |
| Rebasing (stETH, AMPL) | NO | Balance changes between deposit and withdraw. Could over/under-pay. |
| Non-bool-returning (USDT on some chains) | MAYBE | Contract checks `bool ok = ...transfer(...)`. USDT on Ethereum returns no value — would revert with Solidity 0.8.28 ABI decoding. However, if compiled with the provided IERC20 interface, the ABI decoder expects a bool return. Tokens that return nothing will cause a revert. |
| Pausable tokens (USDC) | PARTIAL | If token is paused, deposits and withdrawals revert. Funds in internal balances are safe but locked until unpause. |
| Blacklistable tokens (USDC, USDT) | PARTIAL | Blacklisted beneficiary/depositor cannot withdraw. Funds locked permanently in contract. |
| ERC-777 (with hooks) | RISK | `transfer` in `withdraw()` could trigger reentrancy via `tokensReceived` hook. However, balance is zeroed before transfer (CEI pattern at L160-162), so reentrancy would find zero balance and revert. Safe against reentrancy for withdraw. For `deposit()`, `transferFrom` with ERC-777 `tokensToSend` hook executes before state is written — but state is written after the transfer anyway (L106-113), so a reentrant `deposit` call during `tokensToSend` would see `d.amount == 0` and could potentially create a deal without the transfer completing. Worth investigating. |

### Verification Outcome

**Status**: UNVERIFIED — no production addresses available.

**Recommendation for downstream agents**:
- Investigate fee-on-transfer token accounting mismatch (balance tracking assumes 1:1 transfer)
- Investigate ERC-777 reentrancy during `deposit()` — state is written AFTER `transferFrom` call (L103 transfer, L106-113 state write). A reentrant call during the `transferFrom` hook could potentially create a second deal.
- Note: `withdraw()` follows CEI pattern (L160 zero balance, L161 transfer) — safe against reentrancy
- USDT compatibility: tokens that don't return bool will revert on this interface

## No Other External Dependencies

- No oracles
- No routers/DEX
- No governance contracts
- No cross-chain bridges
- No proxy/implementation contracts
