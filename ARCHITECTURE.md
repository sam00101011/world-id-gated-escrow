# ThresholdGatedDrain — Architecture

## What It Is

A single-condition escrow where payment releases when a trusted arbiter submits a score above a configured threshold. Three clean exit paths: pay (score passes), refund (deadline expires), or early-fail (arbiter rejects). The simplest possible contract for "did the agent do the job well enough?"

## Lineage

```
incrementalmilestonedrain (Round 01, Rank 3, Practical 84)
  └── ThresholdGatedDrain (Round 04, Rank 3, Product 81, most-productizable)
        ├── split-arbiter-drain (Round 09, Rank 2) — adds fee split, has feeAddr bug
        ├── staged-milestone-drain (Round 09, Rank 3) — two tranches, no score param
        └── split-payout-threshold-escrow (Round 11, Rank 2) — proportional payout by score
```

All source contracts are in `archive/`.

## Known Issues From Tournament

1. **Push-payment DoS** — `_send()` uses `.call{value}` inline. Reverting beneficiary bricks settlement. Fix: pull-payment pattern (learned from AtomicPayForAccess hardening).
2. **uint128 truncation** — `uint128(msg.value)` unchecked. Fix: require msg.value <= type(uint128).max.
3. **No early-fail path** — arbiter cannot signal failure before deadline. Depositor must wait. Fix: add `reject()` function.
4. **No fee split** — no operator/platform cut. Fix: add feeBps + operator like AtomicPayForAccess.
5. **No chain/contract binding** — deal IDs not scoped. Fix: use depositor-scoped mapping or include chainid.
6. **Bytecode bloat** — 2074 bytes vs 760 target. Accept for now, optimize later.
7. **Score is uint8 (0-255)** — adequate for 0-100 scoring with room to spare.

## Hardened Design

### Contract: ThresholdGatedDrainV2

```
ROLES:
  - Depositor: funds escrow, sets terms, refunds after deadline
  - Beneficiary: receives payment when score passes
  - Arbiter: submits score, can reject early
  - Operator: receives fee split (optional)

DEAL STRUCT:
  - depositor: address
  - beneficiary: address  
  - arbiter: address
  - operator: address
  - amount: uint96 (not uint128 — matches AtomicPayForAccess packing)
  - deadline: uint32
  - threshold: uint8 (0-100)
  - feeBps: uint16 (0-5000, capped at 50%)
  - settled: bool

STATE:
  - deals: mapping(address => mapping(bytes32 => Deal))  — depositor-scoped
  - balances: mapping(address => uint256)  — pull-payment
  - registeredOperators: mapping(address => bool)

FUNCTIONS:
  deposit(id, beneficiary, arbiter, operator, threshold, deadline, feeBps)
    - payable, creates deal
    - validates: amount > 0, amount <= uint96.max, beneficiary != 0, deadline > now
    - validates: feeBps <= 5000, operator registered if feeBps > 0
    - validates: threshold > 0 && threshold <= 100
    
  score(depositor, id, value)
    - only arbiter
    - if value >= threshold: settle (credit beneficiary - fee, credit operator fee)
    - if value < threshold: reject (credit depositor)
    - emit Scored event with the actual score value
    
  refund(id)
    - only depositor
    - only after deadline
    - credits depositor
    
  withdraw()
    - pull-payment, CEI pattern
    
  setOperatorRegistration(bool)
    - self-registration

EVENTS:
  DealCreated(depositor, id, beneficiary, arbiter, operator, amount, threshold, deadline, feeBps)
  DealScored(depositor, id, score, passed, beneficiaryAmount, operatorFee)
  DealRefunded(depositor, id, amount)
  Withdrawal(account, amount)
  OperatorRegistration(operator, enabled)
```

### Key Design Decisions

1. **Score function handles both pass and fail** — the arbiter submits a score, and the contract decides based on threshold. This is better than separate approve/reject because:
   - The score is recorded on-chain as attestation data
   - Partial scores below threshold still get logged for reputation
   - One function, one code path, fewer bugs

2. **Pull-payment everywhere** — no push transfers. Beneficiary, operator, and depositor all call withdraw(). Learned from AtomicPayForAccess and StreamedSettlementStack audits.

3. **Depositor-scoped deal IDs** — `deals[depositor][id]` not `deals[id]`. Prevents collision between different depositors using the same ID.

4. **Operator registration** — same pattern as AtomicPayForAccess. Self-service, checked at deposit time only.

5. **Fee cap at 50%** — same as AtomicPayForAccess. Prevents degenerate deals where beneficiary gets nothing.

## ERC20/TIP20 Variant

Same pattern as AtomicPayForAccess: a second contract `ThresholdGatedDrainERC20` that replaces `payable` + `msg.value` with `transferFrom` for token deposits and `transfer` for withdrawals. Constructor takes `address _paymentToken`. Needed for Tempo (PathUSD) and any stablecoin-native chain.

## Integration Points

### World ID + AgentKit
- Arbiter must be World ID-verified (proven human behind the judgment)
- Depositor's agent registered via AgentKit (proven human behind the task)
- Beneficiary's agent registered via AgentKit (proven human behind the work)

### x402
- Task posted behind x402 paywall (pay to see task details)
- Score submission could be an x402 call (arbiter gets paid to judge)
- Settlement triggers x402 receipt for the beneficiary

### XMTP
- Task description sent as XMTP message
- Bids/submissions arrive as XMTP messages
- Score notification delivered via XMTP
- Withdrawal confirmation via XMTP

## File Structure

```
ThresholdGatedDrain/
├── docs/
│   ├── ARCHITECTURE.md          ← this file
│   ├── HARDENING-CHECKLIST.md   ← issues to fix during build
│   └── PRODUCT-SPEC.md          ← use cases, revenue model, go-to-market
├── src/
│   ├── ThresholdGatedDrainV2.sol        ← hardened ETH version
│   ├── ThresholdGatedDrainERC20.sol     ← ERC20/TIP20 version
│   └── base/
│       └── ThresholdGatedDrain.sol      ← original tournament contract
├── test/
│   ├── ThresholdGatedDrainV2.t.sol
│   └── ThresholdGatedDrainERC20.t.sol
├── archive/                     ← tournament source material
│   ├── 03-thresholdgateddrain/
│   ├── 02-split-payout-threshold-escrow-with-partial-release-ladder/
│   ├── 03-incrementalmilestonedrain/
│   ├── 03-staged-milestone-drain/
│   ├── findings.md
│   └── README.md
└── foundry.toml
```

## Build Sequence

1. Initialize Foundry project
2. Copy original ThresholdGatedDrain.sol to src/base/
3. Build ThresholdGatedDrainV2.sol with all hardening fixes
4. Write comprehensive tests (happy path, rejection, deadline, fee split, pull-payment, reentrancy)
5. Build ERC20 variant
6. Run audit.md
7. Deploy to Base Sepolia + Tempo Moderato
8. E2E test on both chains
9. Add to contracts-autofoundry repo
