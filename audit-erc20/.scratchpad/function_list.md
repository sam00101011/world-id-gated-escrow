# Function List
# Source: grep fallback (SLITHER_AVAILABLE = false)
# File: src/ThresholdGatedDrainERC20.sol

## Interface: IERC20 (L4-L7)
| Function | Visibility | Mutability | Parameters | Returns |
|----------|-----------|------------|------------|---------|
| transferFrom | external | — | (address from, address to, uint256 amount) | bool |
| transfer | external | — | (address to, uint256 amount) | bool |

## Contract: ThresholdGatedDrainERC20 (L9-L170)
| Function | Visibility | Mutability | Parameters | Returns | Line |
|----------|-----------|------------|------------|---------|------|
| constructor | — | — | (address _paymentToken) | — | L68 |
| setOperatorRegistration | external | nonpayable | (bool enabled) | — | L73 |
| deposit | external | nonpayable | (bytes32 id, address beneficiary, address arbiter, address operator, uint8 threshold, uint32 deadline, uint16 feeBps, uint96 amount) | — | L79 |
| score | external | nonpayable | (address depositor, bytes32 id, uint8 value) | — | L118 |
| refund | external | nonpayable | (bytes32 id) | — | L143 |
| withdraw | external | nonpayable | () | — | L157 |
| balanceOf | external | view | (address account) | uint256 | L167 |

## Summary
- Total public/external functions: 6 (+ constructor)
- No modifiers defined
- No internal/private helper functions
- No loops
- Immutable state: `paymentToken` (IERC20)
