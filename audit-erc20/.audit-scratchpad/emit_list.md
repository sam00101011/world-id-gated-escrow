# Event Emit List

## Event Definitions

| Event | Line | Indexed Params | Non-Indexed Params |
|-------|------|---------------|-------------------|
| DealCreated | L41-51 | depositor, id | beneficiary, arbiter, operator, amount, threshold, deadline, feeBps |
| DealScored | L52-59 | depositor, id | score, passed, beneficiaryAmount, operatorFee |
| DealRefunded | L60-64 | depositor, id | amount |
| Withdrawal | L65 | account | amount |
| OperatorRegistration | L66 | operator | enabled |

## Emit Sites

| Function | Line | Event Emitted | Conditional? |
|----------|------|--------------|-------------|
| setOperatorRegistration | L75 | OperatorRegistration | NO (always) |
| deposit | L114 | DealCreated | NO (always on success) |
| score (passed) | L135 | DealScored | NO (always on success) |
| score (failed) | L138 | DealScored | NO (always on success) |
| refund | L153 | DealRefunded | NO (always on success) |
| withdraw | L163 | Withdrawal | NO (always on success) |

## Coverage Summary

All 5 external state-modifying functions emit events. No gaps detected.
Total events: 5 defined, 6 emit sites (score has 2 paths, both emit).
