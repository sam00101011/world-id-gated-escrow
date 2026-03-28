# State Variables

> Source: grep fallback (SLITHER_AVAILABLE = false)
> File: src/ThresholdGatedDrainERC20.sol

## Immutable Variables

| Line | Name | Type | Visibility | Notes |
|------|------|------|-----------|-------|
| 21 | `paymentToken` | `IERC20` | public immutable | Set in constructor; never changes |

## Storage Mappings

| Line | Name | Type | Visibility | Notes |
|------|------|------|-----------|-------|
| 23 | `deals` | `mapping(address => mapping(bytes32 => Deal))` | private | Nested: depositor → deal ID → Deal struct |
| 24 | `balances` | `mapping(address => uint256)` | private | Internal claimable balance per address |
| 25 | `registeredOperators` | `mapping(address => bool)` | private | Self-registration: operator calls setOperatorRegistration() |

## Struct: Deal (stored in `deals` mapping)

| Field | Type | Notes |
|-------|------|-------|
| `beneficiary` | address | Recipient if score passes threshold |
| `arbiter` | address | Only address that can call score() |
| `operator` | address | Fee recipient (may be address(0) if feeBps=0) |
| `amount` | uint96 | Deposited amount (packed in slot with deadline/feeBps/threshold/settled) |
| `deadline` | uint32 | Unix timestamp; score must occur before, refund after |
| `feeBps` | uint16 | Fee percentage in basis points (0–5000, i.e. 0–50%) |
| `threshold` | uint8 | Minimum score value (1–100) for deal to pass |
| `settled` | bool | True after score() or refund(); prevents replay |

## Storage Slot Packing Analysis

The Deal struct packs tightly:
- Slot 1: `beneficiary` (20 bytes) = 160 bits
- Slot 2: `arbiter` (20 bytes)
- Slot 3: `operator` (20 bytes)
- Slot 4: `amount` (uint96=12 bytes) + `deadline` (uint32=4 bytes) + `feeBps` (uint16=2 bytes) + `threshold` (uint8=1 byte) + `settled` (bool=1 byte) = 20 bytes total → fits in one 32-byte slot

## Write Sites Summary

| Variable | Written By | Notes |
|----------|-----------|-------|
| `deals[depositor][id].{all fields}` | `deposit()` | Written after transferFrom |
| `deals[depositor][id].settled` | `score()`, `refund()` | Set to true before balance update |
| `balances[d.beneficiary]` | `score()` | += beneficiaryAmount on pass |
| `balances[d.operator]` | `score()` | += fee on pass if fee > 0 |
| `balances[depositor]` | `score()` | += total on fail |
| `balances[msg.sender]` | `refund()` | += d.amount after deadline |
| `balances[msg.sender]` | `withdraw()` | = 0 (cleared) |
| `registeredOperators[msg.sender]` | `setOperatorRegistration()` | Self-registration |
