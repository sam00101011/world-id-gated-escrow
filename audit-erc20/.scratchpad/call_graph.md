# Call Graph
# Source: grep fallback (SLITHER_AVAILABLE = false)
# Note: Slither call graph unavailable. Manual trace from source.

## External Calls

| Caller Function | External Target | Call | Line |
|----------------|----------------|------|------|
| deposit() | paymentToken (IERC20) | transferFrom(msg.sender, address(this), uint256(amount)) | L103 |
| withdraw() | paymentToken (IERC20) | transfer(msg.sender, amount) | L161 |

## Internal State Reads/Writes

| Function | Reads | Writes |
|----------|-------|--------|
| setOperatorRegistration | — | registeredOperators[msg.sender] |
| deposit | deals[msg.sender][id], block.timestamp, registeredOperators[operator] | deals[msg.sender][id] (Deal struct) |
| score | deals[depositor][id], block.timestamp | deals[depositor][id].settled, balances[d.beneficiary], balances[d.operator], balances[depositor] |
| refund | deals[msg.sender][id], block.timestamp | deals[msg.sender][id].settled, balances[msg.sender] |
| withdraw | balances[msg.sender] | balances[msg.sender] |
| balanceOf | balances[account] | — |

## CEI (Checks-Effects-Interactions) Analysis

| Function | Pattern | Notes |
|----------|---------|-------|
| deposit | ✓ CEI | Checks → Effects (write deal) → Interaction (transferFrom). NOTE: Transfer occurs AFTER state written, consistent but token received before deal stored |
| score | ✓ CEI | All effects (settled flag, balance updates) before any interaction |
| refund | ✓ CEI | settled=true, balance += before no interaction (withdraw pattern separate) |
| withdraw | ✓ CEI | balance zeroed BEFORE transfer call — reentrancy safe |

## Reentrancy Risk Assessment
- `withdraw()`: CEI compliant — `balances[msg.sender] = 0` at L160 before `paymentToken.transfer()` at L161
- `deposit()`: External call (transferFrom) happens AFTER state is written at L103-L114. However, the deal is stored BEFORE the transferFrom call — if transferFrom is re-entrant, the deal exists but the funds may not have been received yet. The `d.amount != 0` guard at L101 would prevent re-entry on the same id. Re-entrancy via a different id is possible but creates a different deal.
- No cross-function reentrancy: `score` and `refund` do not make external calls.

## Notes
- Operator balance `balances[d.operator]` written at L133 using `d.operator` from storage — if `d.operator == address(0)` (allowed when feeBps=0) and fee=0, the `if (fee > 0)` guard at L132 prevents writing to `balances[address(0)]`.
