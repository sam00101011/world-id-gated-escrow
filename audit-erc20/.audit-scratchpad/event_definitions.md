# Event Definitions

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## Events

### DealCreated (L41)
```solidity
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
);
```
- Emitted by: `deposit()` at L114
- Indexed: depositor, id

### DealScored (L52)
```solidity
event DealScored(
    address indexed depositor,
    bytes32 indexed id,
    uint8   score,
    bool    passed,
    uint256 beneficiaryAmount,
    uint256 operatorFee
);
```
- Emitted by: `score()` at L135 (pass) and L138 (fail)
- Indexed: depositor, id
- On fail path: beneficiaryAmount=0, operatorFee=0

### DealRefunded (L60)
```solidity
event DealRefunded(
    address indexed depositor,
    bytes32 indexed id,
    uint96  amount
);
```
- Emitted by: `refund()` at L153
- Indexed: depositor, id

### Withdrawal (L65)
```solidity
event Withdrawal(address indexed account, uint256 amount);
```
- Emitted by: `withdraw()` at L163
- Indexed: account

### OperatorRegistration (L66)
```solidity
event OperatorRegistration(address indexed operator, bool enabled);
```
- Emitted by: `setOperatorRegistration()` at L75
- Indexed: operator

## Event Coverage Analysis

| State-Changing Function | Event Emitted | Missing? |
|------------------------|--------------|---------|
| `deposit()` | DealCreated | No |
| `score()` pass | DealScored (passed=true) | No |
| `score()` fail | DealScored (passed=false) | No |
| `refund()` | DealRefunded | No |
| `withdraw()` | Withdrawal | No |
| `setOperatorRegistration()` | OperatorRegistration | No |

**Coverage: COMPLETE** - All state-changing functions emit events.

## Potential Issues

1. **DealScored operator fee field on fail path**: When `passed=false`, `operatorFee` is emitted as 0 even though operator was configured. This is correct behavior (no fee on fail) but indexers must not misinterpret 0 operatorFee as "no operator."
2. **DealCreated does not include depositor's address in a non-indexed field**: `depositor` is indexed but the `operator` address (address(0) for zero-fee deals) may be confusing for off-chain processing.
