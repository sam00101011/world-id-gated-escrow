# State Variables
# Source: grep fallback (SLITHER_AVAILABLE = false)
# File: src/ThresholdGatedDrainERC20.sol

## Immutables
| Variable | Type | Visibility | Line | Notes |
|----------|------|-----------|------|-------|
| paymentToken | IERC20 | public immutable | L21 | Set in constructor; no zero-address check |

## Mappings
| Variable | Type | Visibility | Line | Notes |
|----------|------|-----------|------|-------|
| deals | mapping(address => mapping(bytes32 => Deal)) | private | L23 | Keyed by depositor+id pair |
| balances | mapping(address => uint256) | private | L24 | Pending withdrawal balances |
| registeredOperators | mapping(address => bool) | private | L25 | Operator self-registration |

## Struct: Deal (L10-L19)
| Field | Type | Packed Position | Notes |
|-------|------|----------------|-------|
| beneficiary | address | slot 0 (160 bits) | 20 bytes |
| arbiter | address | slot 1 (160 bits) | 20 bytes |
| operator | address | slot 2 (160 bits) | 20 bytes; may be address(0) when feeBps=0 |
| amount | uint96 | slot 3 (96 bits) | Shares slot with deadline+feeBps+threshold+settled |
| deadline | uint32 | slot 3 (continuing) | |
| feeBps | uint16 | slot 3 (continuing) | |
| threshold | uint8 | slot 3 (continuing) | |
| settled | bool | slot 3 (continuing) | |

## Struct Packing Analysis
- address (20 bytes) each occupies its own slot (160 bits used of 256)
- Deal slot 3: uint96(12) + uint32(4) + uint16(2) + uint8(1) + bool(1) = 20 bytes — fits in one slot ✓

## Key Observations
1. `d.amount` is used as an existence sentinel (L101: `d.amount != 0`) AND stores the actual deal value. Not cleared after settlement — only `d.settled` flag is set.
2. `balances[address(0)]` is never written because: operator=address(0) is only allowed when feeBps=0, and when feeBps=0 the fee=0 so the `if (fee > 0)` guard prevents the write.
3. No contract-level nonce or deal counter — deal IDs are user-supplied bytes32.
4. paymentToken has no zero-address check in constructor.
