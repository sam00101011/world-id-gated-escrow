# Hardening Checklist

Issues to fix when building ThresholdGatedDrainV2 from the tournament original.

## From Tournament Findings

- [ ] **H: Push-payment → pull-payment** — replace `_send()` with internal balance credits + `withdraw()`
- [ ] **H: Add early-fail path** — arbiter `score()` below threshold should refund depositor immediately, not wait for deadline
- [ ] **M: uint128 → uint96 + overflow check** — add `require(msg.value <= type(uint96).max)` and use uint96 for Deal.amount
- [ ] **M: Add fee split** — operator address + feeBps, same pattern as AtomicPayForAccess
- [ ] **M: Depositor-scoped deal IDs** — `deals[msg.sender][id]` not `deals[id]`
- [ ] **L: Add zero-address checks** — beneficiary, arbiter, operator (when feeBps > 0)
- [ ] **L: Cap feeBps at 5000** — prevent 100% fee deals
- [ ] **L: Validate threshold range** — require threshold > 0 && threshold <= 100
- [ ] **L: Add chainId note** — deal IDs are contract-scoped but document cross-chain behavior

## From AtomicPayForAccess Audit Learnings

- [ ] **Add complete events** — DealCreated, DealScored (with score value), DealRefunded, Withdrawal, OperatorRegistration
- [ ] **CEI pattern everywhere** — state changes before any external calls
- [ ] **No dead code branches** — every conditional must be reachable
- [ ] **Document operator deregistration behavior** — fees still earned on existing deals

## From Plamen Audit Learnings

- [ ] **Zero hash / zero threshold guard** — prevent degenerate deals
- [ ] **Burn sentinel if adding capabilities** — address(1) pattern for burned state
- [ ] **Return data gas bomb** — document for smart contract callers
- [ ] **Event parameter completeness** — include all fields needed for off-chain reconstruction

## ERC20 Variant

- [ ] **IERC20 interface** — minimal, no SafeERC20
- [ ] **transferFrom on deposit** — require success
- [ ] **transfer on withdraw** — require success
- [ ] **Remove payable** — constructor takes token address
- [ ] **TokenTransferFailed error** — replace EthTransferFailed

## Tests Required

- [ ] Happy path: deposit → score above threshold → withdraw
- [ ] Rejection: deposit → score below threshold → depositor withdraw
- [ ] Deadline refund: deposit → wait → refund → withdraw
- [ ] Fee split: verify beneficiary and operator get correct amounts
- [ ] Pull-payment: reverting receiver doesn't brick settlement
- [ ] Double-settle reverts
- [ ] Score after deadline reverts
- [ ] Refund before deadline reverts
- [ ] Only arbiter can score
- [ ] Only depositor can refund
- [ ] Operator registration required for feeBps > 0
- [ ] Zero deposit reverts
- [ ] Zero threshold reverts
- [ ] Fuzz: fee calculation conservation (amount = beneficiary + operator fee)
- [ ] Fuzz: uint96 overflow rejection
