# Design Context

## Protocol Purpose

ThresholdGatedDrainERC20 is a **threshold-gated escrow contract** for ERC20 tokens. It enables conditional payment flows where:

1. A **depositor** locks ERC20 tokens into a deal, specifying a beneficiary, arbiter, operator, threshold score, deadline, and fee.
2. An **arbiter** scores the deal before the deadline. If the score meets or exceeds the threshold, funds flow to the beneficiary (minus operator fee). If below threshold, funds return to the depositor.
3. If the arbiter fails to score before the deadline, the **depositor** can reclaim funds via refund.
4. An optional **operator** receives a fee (in basis points, max 50%) on passing deals. Operators must self-register.

All settled funds accumulate in an internal `balances` mapping and are withdrawn separately via `withdraw()`.

## Contract: ThresholdGatedDrainERC20

- **File**: `src/ThresholdGatedDrainERC20.sol`
- **Solidity version**: 0.8.28
- **Lines**: 170
- **No inheritance** - standalone contract
- **No proxy/upgradeable pattern**
- **No admin/owner role** - fully permissionless deal creation

## Key State Variables

| Variable | Type | Purpose |
|----------|------|---------|
| `paymentToken` | `IERC20 (immutable)` | The single ERC20 token used for all deals |
| `deals` | `mapping(address => mapping(bytes32 => Deal))` | Deals keyed by (depositor, id) |
| `balances` | `mapping(address => uint256)` | Withdrawable balances for all participants |
| `registeredOperators` | `mapping(address => bool)` | Self-registered operator whitelist |

## Deal Struct

| Field | Type | Constraints |
|-------|------|-------------|
| `beneficiary` | `address` | Non-zero |
| `arbiter` | `address` | Non-zero |
| `operator` | `address` | Non-zero if feeBps > 0; must be registered |
| `amount` | `uint96` | Non-zero (max ~79.2 billion units at 18 decimals) |
| `deadline` | `uint32` | Must be > block.timestamp at creation (max timestamp ~2106) |
| `feeBps` | `uint16` | 0-5000 (0-50%) |
| `threshold` | `uint8` | 1-100 |
| `settled` | `bool` | Marks deal as completed |

## Key Invariants

1. **Conservation of funds**: For every deal, `amount` tokens are transferred in. On settlement, exactly `amount` worth of balance credits are distributed (to beneficiary+operator on pass, or to depositor on fail/refund). No tokens are created or destroyed within the contract logic.
2. **Single settlement**: Once `settled = true`, a deal cannot be scored or refunded again.
3. **Deadline enforcement**: Arbiter can only score before deadline; depositor can only refund after deadline. These are mutually exclusive time windows (with exact-deadline edge: `block.timestamp > deadline` for scoring revert vs `block.timestamp <= deadline` for refund revert).
4. **Operator fee correctness**: Fee = amount * feeBps / 10000. Beneficiary receives amount - fee. Sum = amount.
5. **Withdrawal pattern**: Funds accumulate in `balances` and are withdrawn separately. The withdraw function zeroes balance before transfer (CEI pattern).
6. **Deal uniqueness**: A deal slot (depositor, id) cannot be reused once amount > 0 or settled == true.

## External Dependencies

| Dependency | Type | Risk |
|------------|------|------|
| `paymentToken` (IERC20) | Immutable external ERC20 token | Token behavior assumptions: standard transfer/transferFrom returning bool. Fee-on-transfer tokens, rebasing tokens, or tokens not returning bool would break accounting. |

## Trust Assumption Table

| # | Actor | Trust Level | Assumption | Source |
|---|-------|-------------|------------|--------|
| 1 | Depositor | UNTRUSTED | Creates deals with arbitrary parameters (within validation bounds). Can refund own deals after deadline. Can withdraw own balance. | Code: deposit(), refund(), withdraw() |
| 2 | Beneficiary | UNTRUSTED | Passive recipient. Receives funds if arbiter scores >= threshold. Can withdraw own balance. Cannot influence deal outcome. | Code: score() credits balances[beneficiary] |
| 3 | Arbiter | SEMI_TRUSTED(bounds: can only score deals they are assigned to, only before deadline, score value is unconstrained 0-255) | Scores deals honestly. A malicious arbiter can intentionally pass or fail any deal they are assigned to by choosing score value. Trust is per-deal, selected by depositor. | Code: score() requires msg.sender == d.arbiter |
| 4 | Operator | SEMI_TRUSTED(bounds: self-registered, receives fee only on passing deals, fee capped at 50%) | Registered operator receiving fees. Can deregister at any time. An operator deregistering after deal creation but before scoring does not affect the deal (registration only checked at deposit time). | Code: setOperatorRegistration(), deposit() checks registration |
| 5 | Payment Token | EXTERNAL_DEPENDENCY | Assumed to be a standard ERC20 that returns bool on transfer/transferFrom. No fee-on-transfer, no rebasing, no blacklisting assumed. | Code: transferFrom/transfer with bool check |

## Protocol Flow

```
Depositor --deposit()--> Deal created (tokens locked)
                              |
                     [before deadline]
                              |
                    Arbiter --score()-->
                              |
                   score >= threshold?
                    /                \
                  YES                 NO
                  /                     \
    beneficiary += (amount - fee)    depositor += amount
    operator += fee (if any)
                              |
                     [after deadline, if not scored]
                              |
                    Depositor --refund()--> depositor += amount
                              |
                    Anyone --withdraw()--> transfer tokens out
```

## Fork Ancestry Analysis

### Detected Parents
| Parent | Confidence | Patterns Found |
|--------|-----------|---------------|
| (none) | - | No known fork parent signatures detected |

This is a **custom escrow contract** with no detectable fork ancestry. No OpenZeppelin imports, no known DeFi protocol patterns (Compound, Aave, Uniswap, MasterChef, Synthetix, Curve, Balancer, Yearn, etc.).

The contract defines its own minimal IERC20 interface (2 functions: transfer, transferFrom) rather than importing from OpenZeppelin or other libraries.

### Inherited Vulnerabilities to Verify
None - no fork parent detected.

### Fork Divergences (Security-Critical)
None - original codebase.

### Questions for Breadth Agents
1. Does the minimal IERC20 interface (no `approve`, no return-value-optional handling) create compatibility issues with non-standard ERC20 tokens?
2. Is the `uint96` amount type sufficient for all realistic ERC20 token amounts (tokens with large supplies or many decimals)?
3. Can the deadline boundary condition (`>` vs `<=`) be exploited at the exact deadline timestamp?
4. What happens if the payment token is a fee-on-transfer token (accounting mismatch)?
5. Can an operator deregister between deposit and score to create unexpected state?
