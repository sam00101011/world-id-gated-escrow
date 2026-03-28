# Event Definitions
# Source: grep fallback (SLITHER_AVAILABLE = false)
# File: src/ThresholdGatedDrainERC20.sol

## Events

### DealCreated (L41-L51)
```
event DealCreated(
    address indexed depositor,
    bytes32 indexed id,
    address beneficiary,
    address arbiter,
    address operator,
    uint96  amount,
    uint8   threshold,
    uint32  deadline,
    uint16  feeBps
)
```
Emitted by: `deposit()` at L114

### DealScored (L52-L59)
```
event DealScored(
    address indexed depositor,
    bytes32 indexed id,
    uint8   score,
    bool    passed,
    uint256 beneficiaryAmount,
    uint256 operatorFee
)
```
Emitted by: `score()` at L135 (passed=true), L138 (passed=false)

### DealRefunded (L60-L64)
```
event DealRefunded(
    address indexed depositor,
    bytes32 indexed id,
    uint96  amount
)
```
Emitted by: `refund()` at L153

### Withdrawal (L65)
```
event Withdrawal(address indexed account, uint256 amount)
```
Emitted by: `withdraw()` at L163

### OperatorRegistration (L66)
```
event OperatorRegistration(address indexed operator, bool enabled)
```
Emitted by: `setOperatorRegistration()` at L75

## Event Coverage Analysis

| State Change | Event Emitted? | Event | Notes |
|-------------|---------------|-------|-------|
| Deal created (deposit) | YES | DealCreated | All deal params included |
| Deal scored/passed | YES | DealScored (passed=true) | beneficiaryAmount and operatorFee logged |
| Deal scored/rejected | YES | DealScored (passed=false) | beneficiaryAmount=0, operatorFee=0 |
| Deal refunded | YES | DealRefunded | |
| Balance withdrawn | YES | Withdrawal | |
| Operator registered/deregistered | YES | OperatorRegistration | |
| Deal settled flag set | Indirect | Via DealScored or DealRefunded | settled not a separate event |

## Missing Events Assessment
- No missing events identified for primary state transitions.
- `setOperatorRegistration` correctly emits even for `enabled=false` (deregistration).
- No admin setter events needed — no admin/owner functions exist.

## Potential Issues
- `DealScored` event at L138 (rejection path): emits `beneficiaryAmount=0, operatorFee=0` — correct.
- `DealRefunded` uses `uint96 amount` — consistent with Deal.amount type.
- `Withdrawal` uses `uint256 amount` — consistent with balances type.
