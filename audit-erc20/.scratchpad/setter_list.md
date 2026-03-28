# Setter / Admin Functions

## State-Modifying Functions

| # | Function | Parameters | State Modified | Access Control | Emits Event? |
|---|----------|-----------|----------------|---------------|--------------|
| 1 | `setOperatorRegistration(bool enabled)` | enabled | registeredOperators[msg.sender] | None (self-register) | YES: OperatorRegistration |
| 2 | `deposit(...)` | id, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount | deals[msg.sender][id] | None (permissionless) | YES: DealCreated |
| 3 | `score(address,bytes32,uint8)` | depositor, id, value | d.settled, balances[beneficiary], balances[operator] OR balances[depositor] | arbiter only | YES: DealScored |
| 4 | `refund(bytes32)` | id | d.settled, balances[msg.sender] | depositor only (msg.sender key) | YES: DealRefunded |
| 5 | `withdraw()` | none | balances[msg.sender] | balance holder | YES: Withdrawal |

## Setter x Emit Cross-Reference

| Function | Emits Event? | Event Name | SILENT? |
|----------|-------------|------------|---------|
| setOperatorRegistration | YES | OperatorRegistration | NO |
| deposit | YES | DealCreated | NO |
| score | YES | DealScored | NO |
| refund | YES | DealRefunded | NO |
| withdraw | YES | Withdrawal | NO |

## MISSING_EVENT Flag: **NO**

All state-modifying functions emit events. No silent setters detected.

## Admin Functions

**None.** There is no global admin, owner, or governance role. The contract has no privileged administrative functions. All state changes are user-initiated within the deal lifecycle.
