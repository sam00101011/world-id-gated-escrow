# Function List

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## Interface: IERC20

| Function | Visibility | Mutability | Returns |
|----------|-----------|------------|---------|
| `transferFrom(address from, address to, uint256 amount)` | external | - | bool |
| `transfer(address to, uint256 amount)` | external | - | bool |

## Contract: ThresholdGatedDrainERC20

| Line | Function | Visibility | Mutability | Returns | Notes |
|------|----------|-----------|------------|---------|-------|
| 73 | `setOperatorRegistration(bool enabled)` | external | state-modifying | void | Msg.sender self-registers |
| 79 | `deposit(bytes32 id, address beneficiary, address arbiter, address operator, uint8 threshold, uint32 deadline, uint16 feeBps, uint96 amount)` | external | state-modifying | void | Creates deal, transfers tokens in |
| 118 | `score(address depositor, bytes32 id, uint8 value)` | external | state-modifying | void | Arbiter-only; settles deal |
| 143 | `refund(bytes32 id)` | external | state-modifying | void | Depositor-only after deadline |
| 157 | `withdraw()` | external | state-modifying | void | Withdraws internal balance |
| 167 | `balanceOf(address account)` | external | view | uint256 | Returns internal balance |

## Constructor

| Line | Signature | Notes |
|------|-----------|-------|
| 68 | `constructor(address _paymentToken)` | Sets immutable paymentToken |

## Total Public/External Functions: 6 + constructor
