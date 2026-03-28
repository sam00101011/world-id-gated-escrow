# Attack Surface Discovery

## External Entry Points

| Function | Visibility | Auth | State-Modifying | Token Interaction |
|----------|-----------|------|-----------------|-------------------|
| setOperatorRegistration(bool) | external | none (self-register) | YES | NO |
| deposit(bytes32,address,address,address,uint8,uint32,uint16,uint96) | external | none | YES | transferFrom |
| score(address,bytes32,uint8) | external | arbiter only | YES | NO |
| refund(bytes32) | external | depositor only | YES | NO |
| withdraw() | external | balance holder | YES | transfer |
| balanceOf(address) | external view | none | NO | NO |

## External Dependencies

### 1. IERC20 paymentToken (immutable)

- **Identity**: Set once in constructor, immutable
- **Interaction points**:
  - `deposit()` L103: `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))`
  - `withdraw()` L161: `paymentToken.transfer(msg.sender, amount)`
- **Return value handling**: Both calls check `bool ok` return value and revert on false
- **Side effects**: Standard ERC20 transfer side effects
- **State coupling**: `balances` mapping tracks internal accounting; actual token balance is separate (no reconciliation)

## Token Flow Matrix

| Token | Type | Entry Functions | Exit Functions | State Tracking | Accounting Queries Affected? | Unsolicited Transfer? | Side-Effect? | Return-Value? |
|-------|------|----------------|----------------|----------------|-----------------------------|-----------------------|-------------|---------------|
| paymentToken | ERC20 (immutable) | deposit() via transferFrom | withdraw() via transfer | balances mapping (internal ledger) | balanceOf() view | YES - tokens can be sent directly to contract | Standard ERC20 | Checked (bool) |

## Signal Elevation Tags

### [ELEVATION: BALANCE_DEPENDENT]
- `balances` mapping is internal accounting, NOT derived from `token.balanceOf(address(this))`
- Unsolicited ERC20 transfers to the contract will NOT be tracked in `balances`
- No reconciliation between actual token balance and internal ledger sum
- **Impact**: Trapped tokens (sent directly), but no inflation/theft vector since withdrawal is from internal ledger

### [ELEVATION: SEMI_TRUSTED_ROLE - ARBITER]
- Arbiter is set per-deal by depositor at deposit time
- Arbiter can score any value 0-255 (uint8), controlling fund routing
- Arbiter can score BEFORE deadline (time-gated)
- Arbiter has no self-registration; is designated by depositor
- **Trust level**: Semi-trusted (depositor trusts arbiter to score honestly)

### [ELEVATION: SEMI_TRUSTED_ROLE - OPERATOR]
- Operator self-registers via setOperatorRegistration()
- Operator receives fee from scored deals where score >= threshold
- Operator has no active function calls; is passive fee recipient
- Operator registration can be revoked (set to false) but deals already created still reference that operator
- **Trust level**: Semi-trusted (fee recipient, self-registered)

### [ELEVATION: DEADLINE_GATING]
- `deadline` is uint32 (max 2106-02-07, Unix timestamp overflow in ~80 years)
- score() requires `block.timestamp <= d.deadline`
- refund() requires `block.timestamp > d.deadline`
- These are complementary gates - exactly one path is available at any time
- **Note**: deadline == block.timestamp allows scoring but NOT refunding (boundary condition)

### [ELEVATION: FEE_MECHANISM]
- Fee = `total * feeBps / 10_000`
- feeBps capped at 5000 (50%)
- Fee goes to operator; remainder to beneficiary
- When feeBps == 0, operator can be address(0) and no fee is charged
- **Precision**: uint256 arithmetic, truncation toward zero (standard Solidity)

## Role Matrix

| Role | How Assigned | Permissions | Scope |
|------|-------------|-------------|-------|
| Depositor | msg.sender of deposit() | Create deals, refund after deadline, withdraw own balance | Per-deal creator |
| Beneficiary | Set by depositor in deposit() | Receive funds if score >= threshold, withdraw own balance | Per-deal recipient |
| Arbiter | Set by depositor in deposit() | Score deals before deadline | Per-deal judge |
| Operator | Self-registers via setOperatorRegistration() | Receive fee if score >= threshold and feeBps > 0 | Per-deal fee recipient |

## Key State Transitions

```
DEAL LIFECYCLE:
  [Empty] --deposit()--> [Active: amount>0, settled=false]
  [Active] --score(>=threshold)--> [Settled: beneficiary+operator get funds]
  [Active] --score(<threshold)--> [Settled: depositor gets refund]
  [Active] --refund() (after deadline)--> [Settled: depositor gets refund]
  [Settled] --TERMINAL (no further state changes possible for this deal)

BALANCE LIFECYCLE:
  [0] --score()/refund()--> [balance > 0]
  [balance > 0] --withdraw()--> [0] + token transfer
```

## Attack Surface Summary

1. **Arbiter collusion/malice**: Arbiter can score any value, routing funds to beneficiary+operator or back to depositor
2. **Operator registration race**: Operator can deregister after deal creation - fee still routes to them if deal scores above threshold
3. **ERC20 token risks**: Fee-on-transfer tokens, rebasing tokens, or tokens that don't return bool
4. **Deadline boundary**: uint32 deadline, `<=` vs `>` boundary at exact timestamp
5. **Deal ID collision**: bytes32 ID is user-chosen; collision checked only per-depositor
6. **Settled deal slot reuse**: After settling, deal struct retains data (settled=true, amount>0) - slot cannot be reused
7. **uint96 amount**: Max ~79.2 billion units; tokens with >18 decimals could hit this cap
