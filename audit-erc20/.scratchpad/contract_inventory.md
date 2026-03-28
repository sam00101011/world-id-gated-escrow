# Contract Inventory

## In-Scope Contracts

| # | Contract | File | Lines | Inheritance | Notes |
|---|----------|------|-------|-------------|-------|
| 1 | ThresholdGatedDrainERC20 | src/ThresholdGatedDrainERC20.sol | 170 | None (standalone) | Main escrow contract with threshold-gated scoring |

## Interfaces (in-file, not separate)

| Interface | Defined In | Lines |
|-----------|-----------|-------|
| IERC20 | src/ThresholdGatedDrainERC20.sol:4-7 | 4 | Minimal: transfer + transferFrom only |

## Total In-Scope

- **Contracts**: 1
- **Total lines**: 170
- **Inheritance chains**: None
- **External dependencies**: IERC20 (immutable paymentToken)

## Dependency Graph

```
ThresholdGatedDrainERC20
  └── IERC20 (paymentToken, immutable, external)
```

## Cluster Assignment (for Phase 3c)

| Cluster | Contracts | Lines | Notes |
|---------|-----------|-------|-------|
| C1 | ThresholdGatedDrainERC20 | 170 | Single contract, no inheritance |

**PARENT_CONDITIONAL_OVERRIDE**: None (no inheritance).
