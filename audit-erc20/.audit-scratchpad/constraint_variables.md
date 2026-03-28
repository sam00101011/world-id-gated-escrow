# Constraint Variables

## Detected Constraints

| Variable/Param | Type | Constraint | Location | Enforced At | Settable? |
|---------------|------|-----------|----------|-------------|-----------|
| amount | uint96 | > 0 | L89 | deposit() | Per-deal (immutable after deposit) |
| amount | uint96 | Max ~7.9e28 | Type constraint | Solidity type | N/A |
| beneficiary | address | != address(0) | L90 | deposit() | Per-deal (immutable after deposit) |
| arbiter | address | != address(0) | L91 | deposit() | Per-deal (immutable after deposit) |
| deadline | uint32 | > block.timestamp | L92 | deposit() | Per-deal (immutable after deposit) |
| deadline | uint32 | Max 4294967295 (year ~2106) | Type constraint | Solidity type | N/A |
| threshold | uint8 | 1 <= threshold <= 100 | L93 | deposit() | Per-deal (immutable after deposit) |
| feeBps | uint16 | 0 <= feeBps <= 5000 | L94 | deposit() | Per-deal (immutable after deposit) |
| operator | address | != address(0) when feeBps > 0 | L96 | deposit() | Per-deal (immutable after deposit) |
| operator | address | Must be registered when feeBps > 0 | L97 | deposit() | Per-deal (immutable after deposit) |
| score value | uint8 | 0-255 (no explicit bounds) | L118 | score() param | Per-call |

## Constraint Interactions

| Constraint A | Constraint B | Interaction |
|-------------|-------------|-------------|
| feeBps > 0 | operator != address(0) | Fee requires valid operator |
| feeBps > 0 | registeredOperators[operator] | Fee requires registered operator |
| deadline > block.timestamp (deposit) | block.timestamp <= deadline (score) | Window: deposit time < score time <= deadline |
| deadline > block.timestamp (deposit) | block.timestamp > deadline (refund) | Refund only after deadline passes |
| threshold [1,100] | score value [0,255] | Score can exceed 100 (always passes threshold), or be 0 (always fails threshold of >= 1) |

## Fee Arithmetic Constraints

| Expression | Min | Max | Precision Loss? |
|-----------|-----|-----|----------------|
| fee = total * feeBps / 10_000 | 0 | total * 5000 / 10000 = total/2 | YES: truncation toward zero |
| beneficiaryAmount = total - fee | total/2 | total | Derived from fee |

## Notable Observations

1. **No admin-settable constraints**: All constraints are per-deal, set at deposit time, immutable thereafter. No global admin setters.
2. **Score value unbounded above 100**: While threshold is capped at 100, score value (uint8) can be 0-255. Values above 100 have no different effect than 100 (all pass threshold).
3. **uint96 amount type**: Limits maximum deal amount to ~7.9e28 wei. For 18-decimal tokens, this is ~79.2 billion tokens. Sufficient for most use cases but could truncate very large amounts silently at the caller level.
4. **uint32 deadline**: Unix timestamp, overflows in year ~2106. No practical concern.
