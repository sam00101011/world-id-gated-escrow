# Modifiers

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## Modifiers Defined

**None.** The contract defines no Solidity `modifier` constructs.

## Access Control Implementation

Access control is implemented inline in each function via `if (condition) revert Error()` patterns:

| Function | Guard Condition | Error |
|----------|----------------|-------|
| `score()` L122 | `msg.sender != d.arbiter` | `NotArbiter()` |
| `score()` L123 | `block.timestamp > d.deadline` | `DeadlinePassed()` |
| `refund()` L147 | `block.timestamp <= d.deadline` | `DeadlineNotPassed()` |
| `deposit()` L93 | `threshold == 0 \|\| threshold > 100` | `InvalidDeposit()` |
| `deposit()` L94 | `feeBps > 5000` | `InvalidDeposit()` |
| `deposit()` L96 | `feeBps > 0 && operator == address(0)` | `InvalidOperator()` |
| `deposit()` L97 | `feeBps > 0 && !registeredOperators[operator]` | `UnregisteredOperator()` |
| `deposit()` L101 | `d.amount != 0 \|\| d.settled` | `DealExists()` |
| `withdraw()` L159 | `amount == 0` | `NoBalance()` |

## Roles (Informal)

| Role | Defined As | Can Call |
|------|-----------|---------|
| **depositor** | msg.sender at deposit() time; key to deals mapping | deposit(), refund() (own deals) |
| **arbiter** | d.arbiter stored in deal | score() |
| **operator** | d.operator stored in deal; must be self-registered | setOperatorRegistration() to register |
| **beneficiary** | d.beneficiary stored in deal | withdraw() (pulls from balances) |
| **anyone** | No restriction | setOperatorRegistration(), withdraw(), balanceOf() |

## Trust Level Assessment
- **depositor**: semi-trusted (own funds only, bounded by their own deal)
- **arbiter**: semi-trusted (can settle deal in either direction; cannot steal above deal amount)
- **operator**: semi-trusted (receives fee portion only, cannot exceed feeBps)
- **beneficiary**: semi-trusted (can only withdraw what was credited to their balance)
- **No admin/owner role exists** - protocol is permissionless
