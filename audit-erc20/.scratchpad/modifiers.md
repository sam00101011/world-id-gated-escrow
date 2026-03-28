# Modifiers
# Source: grep fallback (SLITHER_AVAILABLE = false)
# File: src/ThresholdGatedDrainERC20.sol

## Defined Modifiers
NONE — No `modifier` keyword found in the contract.

## Access Control (inline checks)
All access control is implemented as inline `if` + `revert` guards:

| Function | Guard | Line | Error |
|----------|-------|------|-------|
| score | `msg.sender != d.arbiter` | L122 | NotArbiter |
| deposit | `feeBps > 0 && operator == address(0)` | L96 | InvalidOperator |
| deposit | `feeBps > 0 && !registeredOperators[operator]` | L97 | UnregisteredOperator |

## State Guards
| Function | Guard | Line | Error |
|----------|-------|------|-------|
| deposit | `d.amount != 0 \|\| d.settled` | L101 | DealExists |
| score | `d.amount == 0` | L120 | MissingDeal |
| score | `d.settled` | L121 | AlreadySettled |
| score | `block.timestamp > d.deadline` | L123 | DeadlinePassed |
| refund | `d.amount == 0` | L145 | MissingDeal |
| refund | `d.settled` | L146 | AlreadySettled |
| refund | `block.timestamp <= d.deadline` | L147 | DeadlineNotPassed |
| withdraw | `amount == 0` | L159 | NoBalance |

## Notes
- No `onlyOwner`, `onlyAdmin`, or role-based modifiers
- No `nonReentrant` modifier — reentrancy protection is via CEI pattern only
- Arbiter identity is stored per-deal, not protocol-level
