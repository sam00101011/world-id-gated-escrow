# Contract Inventory

## Line Counts

| Contract | Path | Lines | In Scope |
|----------|------|-------|----------|
| ThresholdGatedDrainERC20 | src/ThresholdGatedDrainERC20.sol | 170 | YES |

**Total in-scope lines**: 170

## Contract Details

### ThresholdGatedDrainERC20
- **Type**: Escrow / threshold-gated payment
- **Solidity version**: 0.8.28
- **Inheritance**: None (standalone contract, no `is` clause)
- **Interfaces defined inline**: IERC20 (L4-L7, minimal 2-function interface)
- **Storage layout**: 3 mappings (deals, balances, registeredOperators), 1 immutable (paymentToken)
- **Struct**: Deal (beneficiary, arbiter, operator, amount, deadline, feeBps, threshold, settled)

## Inheritance Chain Analysis

No inheritance. ThresholdGatedDrainERC20 is a standalone contract with no parent contracts.
No `is` clause detected.
No PARENT_CONDITIONAL_OVERRIDE flags needed.

## Dependency Analysis

| Dependency | Type | Source |
|------------|------|--------|
| IERC20 | Interface (inline) | Defined in same file (L4-L7) |

No external library imports. No OpenZeppelin. No inherited contracts.
