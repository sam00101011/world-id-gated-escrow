# Constraint Variables

## Per-Deal Constraints (set at deposit time, immutable after)

| Variable | Type | Range | Validation | Location | Used In |
|----------|------|-------|-----------|----------|---------|
| `threshold` | uint8 | 1-100 | `threshold == 0 \|\| threshold > 100` reverts | Deal struct, L17 | score() L128: `value >= d.threshold` |
| `feeBps` | uint16 | 0-5000 | `feeBps > 5000` reverts | Deal struct, L16 | score() L129: `fee = total * feeBps / 10_000` |
| `deadline` | uint32 | > block.timestamp at deposit | `deadline <= block.timestamp` reverts | Deal struct, L15 | score() L123: `block.timestamp > d.deadline` reverts; refund() L147: `block.timestamp <= d.deadline` reverts |
| `amount` | uint96 | > 0 | `amount == 0` reverts | Deal struct, L14 | score() L126: `total = uint256(d.amount)`; refund() L150: `amt = d.amount` |

## Address Constraints

| Variable | Validation | Notes |
|----------|-----------|-------|
| `beneficiary` | != address(0) | Set at deposit, receives funds on pass |
| `arbiter` | != address(0) | Set at deposit, controls scoring |
| `operator` | != address(0) IF feeBps > 0; must be registered | Set at deposit, receives fee on pass |
| `operator` | Not validated IF feeBps == 0 | Can be address(0) when no fee - this is fine since operator is never credited |

## Derived/Computed Values

| Expression | Location | Type | Range | Notes |
|-----------|----------|------|-------|-------|
| `fee = total * feeBps / 10_000` | score() L129 | uint256 | 0 to total*5000/10000 = total/2 | Max 50% fee |
| `beneficiaryAmount = total - fee` | score() L130 | uint256 | total/2 to total | Cannot underflow (fee <= total/2) |

## Constraint Coherence Analysis

| Constraint Pair | Coherent? | Notes |
|----------------|-----------|-------|
| threshold (1-100) vs score value (uint8, 0-255) | PARTIAL | score `value` is uncapped - arbiter can pass any uint8 value. No upper bound validation on `value`. Not a bug per se (score semantics are application-defined) but score > 100 has no different effect from score = 100. |
| feeBps (0-5000) vs amount (uint96) | OK | fee = amount * feeBps / 10000. For small amounts (e.g., 1 wei), fee rounds to 0 - operator gets nothing, beneficiary gets all. |
| deadline (uint32) vs block.timestamp (uint256) | CAUTION | uint32 max = 4294967295 = Feb 7, 2106. Safe for now but comparison `block.timestamp > d.deadline` does implicit uint256 comparison. No overflow risk in Solidity 0.8. |
| amount (uint96) max | OK | uint96 max = ~7.9e28. For 18-decimal tokens this is ~79 billion tokens. Sufficient for most use cases. |

## Fee Rounding Analysis

- `fee = total * feeBps / 10_000` - rounds DOWN (Solidity integer division)
- Minimum non-zero fee: when `total * feeBps >= 10_000`
- For `feeBps = 1` (0.01%): fee = 0 for amount < 10_000 (in token units)
- Rounding always favors the beneficiary (fee rounds down, beneficiary gets `total - fee`)
- No dust accumulation risk since `beneficiaryAmount + fee = total` always holds (fee = total * feeBps / 10000, beneficiaryAmount = total - fee)
