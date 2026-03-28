# Setter / Admin Functions

## Setter Functions

| Function | Line | Access Control | State Modified | Emits Event? |
|----------|------|---------------|----------------|-------------|
| setOperatorRegistration(bool) | L73-76 | None (self-register) | registeredOperators[msg.sender] | YES: OperatorRegistration |
| deposit(...) | L79-115 | None (permissionless) | deals[msg.sender][id] | YES: DealCreated |
| score(address,bytes32,uint8) | L118-140 | Arbiter only | deals[depositor][id].settled, balances | YES: DealScored |
| refund(bytes32) | L143-154 | Depositor only (implicit) | deals[msg.sender][id].settled, balances | YES: DealRefunded |
| withdraw() | L157-164 | Balance holder | balances[msg.sender] | YES: Withdrawal |

## Setter x Emit Cross-Reference

| Setter | Event | All State Changes Covered? | Status |
|--------|-------|---------------------------|--------|
| setOperatorRegistration | OperatorRegistration(operator, enabled) | YES | OK |
| deposit | DealCreated(depositor, id, beneficiary, arbiter, operator, amount, threshold, deadline, feeBps) | YES | OK |
| score | DealScored(depositor, id, value, passed, beneficiaryAmount, operatorFee) | YES | OK |
| refund | DealRefunded(depositor, id, amount) | YES | OK |
| withdraw | Withdrawal(account, amount) | YES | OK |

## Silent Setter Analysis

No silent setters detected. All state-modifying functions emit events.
