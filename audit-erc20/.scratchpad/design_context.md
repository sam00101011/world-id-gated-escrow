# Design Context: ThresholdGatedDrainERC20

## Protocol Purpose

ThresholdGatedDrainERC20 is an ERC20-based escrow system implementing threshold-gated deal settlement. A depositor locks ERC20 tokens into a deal specifying a beneficiary, arbiter, operator, score threshold, deadline, and operator fee. The arbiter evaluates the deal and assigns a score:

- **Score >= threshold**: Beneficiary receives funds minus operator fee; operator receives fee.
- **Score < threshold**: Depositor receives a full refund (credited to internal balance).
- **Deadline passes without scoring**: Depositor can self-refund.

Funds are held as internal balances (`balances` mapping) and withdrawn separately via `withdraw()`.

## Architecture

Single contract, no inheritance, no proxy, no upgradability. Solidity 0.8.28. Foundry build system.

### State Model
- `deals[depositor][id]` → Deal struct (beneficiary, arbiter, operator, amount, deadline, feeBps, threshold, settled)
- `balances[account]` → uint256 internal balance (accumulated from scored/refunded deals)
- `registeredOperators[operator]` → bool (self-registration)

### Core Flows
1. **Operator Registration**: `setOperatorRegistration(bool)` — self-service, permissionless toggle
2. **Deposit**: `deposit(...)` — depositor creates a deal, ERC20 transferred in via `transferFrom`
3. **Score**: `score(depositor, id, value)` — arbiter-only, before deadline, settles deal
4. **Refund**: `refund(id)` — depositor-only, after deadline, if unsettled
5. **Withdraw**: `withdraw()` — anyone with a balance can withdraw their accumulated ERC20

### Key Parameters
- `amount`: uint96 (max ~79.2 billion units)
- `deadline`: uint32 (unix timestamp, max year ~2106)
- `feeBps`: uint16 (0–5000, i.e., 0–50%)
- `threshold`: uint8 (1–100)
- `score value`: uint8 (0–255, compared against threshold)

## Trust Assumption Table

| # | Actor | Trust Level | Assumption | Source |
|---|-------|-------------|------------|--------|
| 1 | Depositor | UNTRUSTED | Can create deals with arbitrary parameters within validation bounds. Can only refund their own deals after deadline. Cannot interfere with other depositors' deals. | `deposit()` L79-115, `refund()` L143-154 — deal keyed by `msg.sender` |
| 2 | Beneficiary | UNTRUSTED | Passive recipient. Receives funds only when arbiter scores >= threshold. Cannot influence deal outcome. Set by depositor at creation. | `score()` L128-134 — beneficiary address from deal struct |
| 3 | Arbiter | SEMI_TRUSTED(bounds: can only score deals they are assigned to; score is uint8 0-255; must act before deadline) | Arbiter has unilateral power to determine deal outcome by choosing any score value. A malicious arbiter can always pass or always fail any deal. The depositor implicitly trusts the arbiter to score honestly. | `score()` L118-140 — `msg.sender != d.arbiter` check; no constraint on `value` beyond uint8 type |
| 4 | Operator | SEMI_TRUSTED(bounds: self-registers; receives fee only on passing deals; fee capped at 50%; cannot influence deal outcome) | Operators self-register via `setOperatorRegistration()`. They receive fees passively. An operator can deregister at any time but this only affects FUTURE deal creation, not existing deals. Depositor trusts operator to remain registered at deposit time. | `setOperatorRegistration()` L73-76, `deposit()` L95-98 |
| 5 | paymentToken (ERC20) | PRECONDITION | Must be a standard ERC20 that returns `true` on success from `transfer` and `transferFrom`. Non-standard tokens (fee-on-transfer, rebasing, tokens that don't return bool) may cause accounting errors or reverts. Token is immutable (set once in constructor). | Constructor L68-70, `deposit()` L103-104, `withdraw()` L161-162 |

## Key Design Observations

1. **No admin/owner role**: The contract has no privileged admin. No pause, no upgrade, no parameter changes post-deployment.
2. **Deal ID collision**: Deals are keyed by `(depositor, id)`. The depositor chooses `id` freely (bytes32). A deal slot is considered occupied if `d.amount != 0 || d.settled`.
3. **Internal balance pattern**: Funds accumulate in `balances[]` from multiple deal settlements. `withdraw()` drains the entire balance in one call. Classic pull-over-push pattern.
4. **Fee calculation**: `fee = total * feeBps / 10_000`. Integer division truncation favors the beneficiary (fee rounds down).
5. **Operator registration timing**: Operator must be registered at deposit time. Deregistering later does not affect existing deals — the operator still receives fees on settlement.
6. **Score range**: Arbiter can submit any uint8 (0-255) but threshold is capped at 1-100. Scores 100-255 always pass any valid threshold.
7. **Deadline semantics**: `block.timestamp > deadline` allows scoring; `block.timestamp <= deadline` blocks refund. Exact-deadline-second: scoring is allowed (<=), refund is blocked (<=). At `deadline + 1`: scoring reverts, refund is allowed.
8. **No partial settlement**: A deal is either fully passed (beneficiary + operator) or fully refunded (depositor). No partial outcomes.
9. **settled flag**: Once set to `true`, the deal cannot be scored or refunded again. Prevents double-settlement.
10. **No deal cancellation**: Once deposited, the depositor cannot cancel before the deadline. Must wait for deadline to pass and then call `refund()`.

## External Dependencies

| Dependency | Type | Address | Verified |
|------------|------|---------|----------|
| paymentToken (IERC20) | Immutable external call | Set at constructor, unknown | UNVERIFIED |

## Flags for Downstream Agents

- `BALANCE_DEPENDENT`: Yes — internal balance accounting
- `SEMI_TRUSTED_ROLE`: Yes — arbiter has unilateral scoring power
- `TEMPORAL`: Yes — deadline-based state transitions
- `MONETARY_PARAMETER`: Yes — feeBps, threshold
- `HAS_MULTI_CONTRACT`: No — single contract
- `ORACLE`: No
- `FLASH_LOAN`: No explicit flash loan interaction (but paymentToken could be flash-loanable)
- `CROSS_CHAIN`: No
- `MIGRATION`: No
- `MISSING_EVENT`: No — all state changes emit events
- `STORAGE_LAYOUT`: No proxy/upgradeable patterns
- `HAS_DOCS`: No external docs provided
- `HAS_SIGNATURES`: No signature verification
- `SHARE_ALLOCATION`: No share-based accounting

## Protocol Type Classification

**Primary**: Escrow
**Secondary**: Threshold-gated settlement, arbiter-mediated

**Injectable skill candidates**: None strongly triggered. No vault, DEX, lending, governance, or oracle patterns.
