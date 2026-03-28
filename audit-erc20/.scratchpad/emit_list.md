# Event Emissions

## Declared Events

| # | Event | Parameters | Indexed |
|---|-------|-----------|---------|
| 1 | DealCreated | depositor, id, beneficiary, arbiter, operator, amount, threshold, deadline, feeBps | depositor (indexed), id (indexed) |
| 2 | DealScored | depositor, id, score, passed, beneficiaryAmount, operatorFee | depositor (indexed), id (indexed) |
| 3 | DealRefunded | depositor, id, amount | depositor (indexed), id (indexed) |
| 4 | Withdrawal | account, amount | account (indexed) |
| 5 | OperatorRegistration | operator, enabled | operator (indexed) |

## Emission Points

| Event | Emitted In | Line | Condition |
|-------|-----------|------|-----------|
| DealCreated | deposit() | L114 | Always (on successful deposit) |
| DealScored | score() | L135 | When value >= threshold (passed=true) |
| DealScored | score() | L138 | When value < threshold (passed=false) |
| DealRefunded | refund() | L153 | Always (on successful refund) |
| Withdrawal | withdraw() | L163 | Always (on successful withdraw) |
| OperatorRegistration | setOperatorRegistration() | L75 | Always |

## Coverage Assessment

All state-modifying functions emit events. **Full coverage.**

## Event Parameter Accuracy Check

| Event | Parameter Check | Issue? |
|-------|----------------|--------|
| DealCreated | All deal fields emitted | OK - all 9 parameters present |
| DealScored | Emits score, passed, amounts | OK - includes computed beneficiaryAmount and operatorFee |
| DealRefunded | Emits amount (uint96) | OK - emits the original deal amount |
| Withdrawal | Emits amount (uint256) | OK - emits the withdrawn amount |
| OperatorRegistration | Emits enabled flag | OK |
