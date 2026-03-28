# Validation Sweep Findings

> Agent: Validation Sweep Agent
> Source: ThresholdGatedDrainERC20.sol
> Scratchpad: /Users/samuelzeller/conductor/ThresholdGatedDrain/audit-erc20/.audit-scratchpad

---

## Sweep Summary

| Check | Functions Scanned | Findings | False Positives Filtered |
|-------|------------------|----------|-------------------------|
| CHECK 1: Boundary Operator Precision | deposit(), score(), refund(), withdraw() | 1 (deadline boundary — existing FI-14 confirmed; new sub-issue VS-1 identified) | 1 (score() deadline `>` operator — correctly flagged as existing FI-14, no new VS needed) |
| CHECK 2: Validation Reachability | deposit(), score(), refund() | 1 (VS-2: deposit() DealExists check silently passes on feeBps==0 with operator==address(0) for existing settled deals, but new issue: score() MissingDeal check reads d.amount==0 — settled deals with amount!=0 pass through, allowing re-scoring attempt that hits AlreadySettled) | 0 |
| CHECK 3: Guard Coverage Completeness | All 5 state-modifying functions | 1 (VS-3: refund() is not guarded by any operator check — but this is by design; filtered). 0 new. | 1 |
| CHECK 4: Cross-Contract Action Parity | deposit/score/refund/withdraw | 0 (single contract — no cross-contract parity check applicable) | 0 |
| CHECK 5: External Call Parameter Validation | deposit() L103, withdraw() L161 | 0 (token address is immutable, no user-supplied parameters to external calls) | 0 |
| CHECK 6: Helper Function Call-Site Parity | No normalize/denormalize/scale pairs | 0 | 0 |
| CHECK 7: Write Completeness for Accumulators | d.amount stale post-settlement (semantic_invariants.md SYNC_GAP) | 1 (VS-4: confirmed SYNC_GAP: d.amount is never zeroed after settlement) | 0 |
| CHECK 8: Conditional Branch State Completeness | score() | 1 (VS-5: score() pass-branch emits operatorFee=fee correctly; fail-branch hardcodes operatorFee=0 but does not zero the beneficiary distribution — this is intentional; filtered). 1 confirmed new: score() sets d.settled before balances update but does NOT clear d.amount; also refund() same. Covered by VS-4. | 1 |
| CHECK 9: Sibling Propagation | Medium+ confirmed/partial findings | 1 new: VS-5 — score() passes depositor address as parameter to access d (not msg.sender); refund() uses msg.sender to access d — asymmetry in depositor identity enforcement | 0 |

---

## Findings

---

## Finding [VS-1]: deposit() Deadline Validation Uses `<=` But deadline Is uint32 — Year 2106 Overflow Not Validated

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A — no roles), ✗7(N/A — no external deps beyond token)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single depositor per deal), R6:✗(no role), R8:✗(single-step validation), R10:✓, R11:✗(no external tokens in this check), R12:✗(no dangerous precondition created), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L92

**Description**:
At L92 the deposit validation checks `if (deadline <= block.timestamp) revert InvalidDeposit()`. The `deadline` parameter is declared as `uint32`, which has a maximum value of 4,294,967,295 (Unix timestamp ~2106-02-07). The validation is functionally correct for all practical timestamps before 2106. However, there is no upper-bound check on the `deadline` value: a depositor can pass `deadline = type(uint32).max` (~2106), creating a deal that cannot be refunded for approximately 80 years. The `refund()` function requires `block.timestamp > d.deadline`, which will never trigger for a max-uint32 deadline within any rational time horizon.

This is a known property flagged in attack_surface.md (DEADLINE_GATING section) and partially addressed as FI-14 which covers the `==` boundary asymmetry. The uint32 max issue is a distinct concern: while no funds are lost (the arbiter can still score), a depositor who sets `deadline = type(uint32).max` has effectively locked their funds unless the arbiter acts.

**Concrete boundary test**: `[BOUNDARY:deadline=type(uint32).max → refund() unreachable until ~year 2106 → depositor permanently locked out of refund path]`

**Impact**: A depositor who mistakenly or maliciously sets `deadline = type(uint32).max` cannot call `refund()` for ~80 years. The arbiter retains exclusive scoring power for the full period with no time constraint in practice. For deals where the arbiter becomes unresponsive, there is effectively no exit.

**Evidence**:
```solidity
// L92
if (deadline <= block.timestamp) revert InvalidDeposit();
// No upper-bound check on deadline — type(uint32).max is accepted
// refund() at L147:
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
// Will revert until year ~2106 for max-uint32 deadline
```

**Note**: This overlaps thematically with FI-11 (no early cancellation) but is a distinct input-validation gap rather than a design concern. FI-11 addresses the architectural absence of early cancellation; VS-1 addresses that the validation does not bound the deadline to a reasonable range, amplifying FI-11's impact to an extreme degree.

### Postcondition Analysis
**Postconditions Created**: Deals with effectively-infinite deadlines are accepted by the protocol; depositor loses refund access for lifetime of blockchain
**Postcondition Types**: TIMING, STATE
**Who Benefits**: Arbiter (retains indefinite scoring power with no time pressure)

---

## Finding [VS-2]: score() MissingDeal Check Reads `d.amount == 0` — Settled Deals with Non-Zero amount Pass First Guard

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✓, R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L120-L121

**Description**:
`score()` at L120 checks `if (d.amount == 0) revert MissingDeal()`. Because `d.amount` is NEVER zeroed after settlement (confirmed by semantic_invariants.md SYNC_GAP), a settled deal always has `d.amount > 0`. This means the MissingDeal guard at L120 NEVER fires for settled deals — it only fires for deals that were never created. The actual replay-prevention guard is at L121: `if (d.settled) revert AlreadySettled()`.

This is not a security vulnerability in isolation — `AlreadySettled` correctly prevents re-scoring. However, the check ordering creates a subtle logic relationship:
- `d.amount == 0` only catches non-existent deals (deals never created via deposit)
- `d.settled == true` catches replay on existing settled deals
- There is no check combination that fires on a "stale tombstone" deal (settled + amount > 0)

The concern is CHECK-2 (Validation Reachability): the MissingDeal guard at L120 has a reachability gap — it is BYPASSED for all settled deals because the amount is stale-non-zero. The guarding logic for settled deals falls entirely on L121.

**Concrete validation reachability trace**: `[TRACE: score(depositor, id, value) where d.settled=true, d.amount=50 → L120 check: 50==0? NO → passes MissingDeal → L121 check: true? YES → AlreadySettled revert]`

**Concrete validation reachability trace for non-existent deal**: `[TRACE: score(depositor, id_never_created, value) where d.amount=0, d.settled=false → L120 check: 0==0? YES → MissingDeal revert]` ✓ correct

The issue: the same `d.amount == 0` check is used both as "deal doesn't exist" AND implicitly as a uniqueness/liveness check. This works currently because deposit() never clears amount, but represents fragile dual-use of a single field.

**Impact**: Current codebase: no exploit. Future refactor risk: if a future version zeros `d.amount` on settlement (to reclaim gas or improve clarity), the MissingDeal check at L120 would become indistinguishable for "deal never existed" vs "deal was settled and amount cleared" — causing settled deals to fail with `MissingDeal` instead of `AlreadySettled`, and potentially opening an inconsistency where a re-deposit with the same ID becomes possible if the `DealExists` guard at L101 also relies on `d.amount != 0`.

**Evidence**:
```solidity
// L100-L101 deposit():
Deal storage d = deals[msg.sender][id];
if (d.amount != 0 || d.settled) revert DealExists();

// L120-L121 score():
if (d.amount == 0) revert MissingDeal();   // ONLY catches never-created deals
if (d.settled) revert AlreadySettled();     // catches settled deals

// semantic_invariants.md: "d.amount is never cleared to 0 after settlement"
// → MissingDeal at L120 is unreachable for any settled deal (amount stays non-zero)
```

**Note**: The `deposit()` DealExists check at L101 uses `d.amount != 0 || d.settled` (OR logic) — this correctly handles both cases. The `score()` check at L120 uses ONLY `d.amount == 0` (no OR with settled). If amount were ever cleared to 0 on settlement, score() would produce MissingDeal instead of AlreadySettled, creating an inconsistency. This is a code hygiene concern and a minor latent risk.

### Postcondition Analysis
**Postconditions Created**: Fragile reliance on stale d.amount field for deal existence detection in score()
**Postcondition Types**: STATE
**Who Benefits**: No current exploiter; relevant to future maintainers/upgraders

---

## Finding [VS-3]: refund() Credits `d.amount` via `uint96` Local Variable but `balances` Accumulates `uint256` — Precision Retained, But Silent Type Promotion Undocumented

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: N/A (REFUTED)
**Location**: ThresholdGatedDrainERC20.sol:L150-L151

**Description**:
CHECK 1 boundary analysis of refund(): `uint96 amt = d.amount` at L150 then `balances[msg.sender] += uint256(amt)` at L151. The explicit cast to uint256 at L151 is correct and preserves all precision. No truncation occurs. The max uint96 value (≈79.2 billion with 18 decimal tokens ≈ 79.2 billion units) fits within uint256 without overflow. REFUTED — this is correct implementation.

**Concrete boundary test**: `[BOUNDARY:d.amount=type(uint96).max=79228162514264337593543950335 → uint256(amt)=79228162514264337593543950335 → no truncation]`

### Precondition Analysis
**Missing Precondition**: There is no bug — the cast is explicit and correct.
**Precondition Type**: N/A
**Why This Blocks**: uint256(uint96) is a widening cast with no precision loss in Solidity.

---

## Finding [VS-4]: Settled Deal's `d.amount` Never Zeroed — SYNC_GAP Confirmed for Off-Chain Readers and Future Code Paths

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6,7
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity per deal), R6:✗(no role), R8:✓, R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design per se — but see impact), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L125, L149

**Description**:
Both `score()` at L125 and `refund()` at L149 set `d.settled = true` but do NOT zero `d.amount`. After either settlement path, the deal struct retains its original non-zero `d.amount` alongside `d.settled = true`.

Semantic invariants confirm this as a SYNC_GAP: the `settled` and `amount` fields together represent deal lifecycle completeness, but only `settled` is updated at settlement time.

**Current security impact**: Mitigated by two design choices:
1. `deposit()` at L101 uses `d.amount != 0 || d.settled` — the OR gate catches both "slot in use" and "slot was settled" so no re-deposit is possible.
2. `score()` and `refund()` both check `d.settled` before proceeding, preventing replay.

**Latent risk**: Any future function that reads `d.amount` for a settled deal without first checking `d.settled` will act on a stale non-zero value. This is an upgrade/maintenance hazard. Additionally, any on-chain view function or subgraph indexer reading `d.amount` directly (without filtering on `d.settled`) will incorrectly report settled deals as still having funds.

**Concrete trace**: `[TRACE: refund(id) → d.settled=true, d.amount=1000 (unchanged) → future call read(d.amount) without checking d.settled → sees 1000 → incorrect computation]`

**Evidence**:
```solidity
// score() L125:
d.settled = true;
// d.amount is NOT cleared

// refund() L149:
d.settled = true;
uint96 amt = d.amount;  // Read the stale-but-still-accurate value
// d.amount is NOT cleared after this read

// deposit() DealExists guard at L101 correctly handles this:
if (d.amount != 0 || d.settled) revert DealExists();
// The || d.settled ensures settled+amount=0 would still be rejected (future-safe)
// but currently d.amount is always non-zero for settled deals
```

**Impact**: No current exploit. Informational code hygiene and upgrade risk. Off-chain readers of the `deals` mapping who use `amount != 0` as a proxy for "deal is active" will incorrectly classify settled deals as active.

### Postcondition Analysis
**Postconditions Created**: Settled deals appear "funded" to any reader checking only `d.amount` without checking `d.settled`
**Postcondition Types**: STATE
**Who Benefits**: No attacker benefits from current code. Future maintainers should clear `d.amount` on settlement.

---

## Finding [VS-5]: score() and refund() Depositor Identity Enforcement Asymmetry — score() Takes `depositor` As Parameter, refund() Uses `msg.sender`

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role for this check), R8:✓, R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L118, L143-L144

**Description**:
The two settlement functions have an asymmetric design in how they identify the depositor:

- `score(address depositor, bytes32 id, uint8 value)` — the arbiter provides `depositor` as an explicit function parameter. The deal is looked up as `deals[depositor][id]`.
- `refund(bytes32 id)` — the depositor is always `msg.sender`. The deal is looked up as `deals[msg.sender][id]`.

In `score()`, the `depositor` parameter is not validated beyond being used as a mapping key. There is no check that `depositor != address(0)`. If `depositor == address(0)`, the lookup is `deals[address(0)][id]` — a valid but empty deal slot that will revert with `MissingDeal` (d.amount == 0). This is harmless but shows that the zero-address case for the depositor parameter is handled only implicitly (by the deal not existing), not explicitly.

More importantly: the identity asymmetry means the depositor's refund path is protected by `msg.sender` identity (caller must be the depositor), but the score path is protected only by arbiter identity (`msg.sender != d.arbiter`). The depositor's address in score() is trusted as provided by the arbiter — the arbiter could in theory score `deals[any_address][id]` if they can guess a valid depositor address with an active deal.

**Boundary test**: `[BOUNDARY:depositor=address(0) in score() → deals[address(0)][id].amount==0 → MissingDeal revert]` — harmless but undocumented.

**Parity gap**: `refund()` enforces depositor == msg.sender via mapping key. `score()` accepts depositor as an arbitrary caller-supplied address. While the arbiter's authentication is enforced via `d.arbiter == msg.sender`, there is no explicit `require(depositor != address(0))` in score(), whereas deposit() validates both `beneficiary != address(0)` and `arbiter != address(0)` explicitly.

**Impact**: No current exploit — an arbiter can only score deals that actually exist (have `d.amount > 0` and `d.settled == false`), and any guessable depositor address would require knowledge of both the depositor address AND the deal ID (bytes32). The concern is informational: (1) a missing explicit zero-address guard on the `depositor` parameter in score(), (2) the asymmetric documentation burden of the two identity patterns.

**Evidence**:
```solidity
// score() L118: depositor is caller-supplied
function score(address depositor, bytes32 id, uint8 value) external {
    Deal storage d = deals[depositor][id];
    // No: require(depositor != address(0)) — only implicit via MissingDeal
    if (d.amount == 0) revert MissingDeal();    // catches address(0) deals implicitly
    ...
    if (msg.sender != d.arbiter) revert NotArbiter();  // arbiter auth is explicit

// refund() L143: depositor is always msg.sender
function refund(bytes32 id) external {
    Deal storage d = deals[msg.sender][id];    // depositor == msg.sender by design
    if (d.amount == 0) revert MissingDeal();
    ...
    // No explicit depositor address parameter — msg.sender IS the depositor
```

### Postcondition Analysis
**Postconditions Created**: Asymmetric depositor identity enforcement across settlement paths
**Postcondition Types**: STATE
**Who Benefits**: Informational — no current exploiter

---

## Finding [VS-6]: `withdraw()` Does Not Emit `Withdrawal` Event Before Clearing Balance — Reentrancy Window if Standard ERC20 Callback Added in Future

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓, R12:✗(no dangerous precondition), R13:✗(not design), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: N/A (REFUTED)

**Description**:
CHECK 8 analysis of withdraw(): The function correctly follows CEI (Checks-Effects-Interactions):
1. L158: check `amount == 0` (guard)
2. L160: `balances[msg.sender] = 0` (effect — clears BEFORE external call)
3. L161: `paymentToken.transfer(...)` (interaction)
4. L163: `emit Withdrawal(...)` (event after interaction)

The event is emitted AFTER the external call, not before. For standard ERC20 tokens, this is harmless since transfer() does not have callbacks. The balance is already cleared before the transfer, so even if a re-entrant call happened, `balances[msg.sender]` would be 0 on re-entry and the NoBalance guard would fire. REFUTED — CEI is correctly implemented, event-after-interaction is standard practice.

### Precondition Analysis
**Missing Precondition**: N/A — no bug exists.
**Precondition Type**: N/A
**Why This Blocks**: Balance is cleared before transfer (CEI). Re-entry would hit NoBalance guard.

---

## Finding [VS-7]: deposit() Allows `operator == address(0)` When `feeBps == 0` — No Explicit Guard, Silent Zero-Address Operator

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role for this check), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✓, R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L95-L98

**Description**:
CHECK 1 boundary analysis: When `feeBps == 0`, the operator validation block (L95-L98) is skipped entirely:
```solidity
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
```
This means when `feeBps == 0`, the caller can pass any address — including `address(0)` — as the `operator` parameter. The deal is created with `d.operator = address(0)`.

In `score()` at L132: `if (fee > 0) { balances[d.operator] += fee; }`. When `feeBps == 0`, `fee = 0`, so the `if (fee > 0)` guard is never true and `balances[address(0)]` is never incremented. This means the zero-address operator is handled correctly in the happy path.

However, the DealCreated event at L114 emits `operator` as `address(0)` when feeBps is zero. Off-chain consumers reading the event may not distinguish "zero fee with no operator" from "invalid operator address." Additionally, the semantic invariants note (observation 4) confirms this design: `address(0)` effectively acts as a sentinel for "no operator." But there is no explicit documentation or revert preventing a caller from setting `feeBps > 0` and `operator = address(0)` (which IS caught by L96), while the `feeBps == 0` + `operator = address(0)` path silently proceeds.

**Boundary test**: `[BOUNDARY:feeBps=0, operator=address(0) → validation block L95 skipped → d.operator=address(0) stored → DealCreated event emits operator=0x000...000]`

**Self-consistency check**: This IS by design (feeBps=0 means no operator needed). The finding is informational — the design choice is correct but creates an implicit convention (address(0) = no operator) that is not enforced by an explicit convention in the code (e.g., an explicit check `if (feeBps == 0) { operator = address(0); }` would make the convention explicit).

**Impact**: Informational. No fund loss. Off-chain ambiguity between "zero-fee deal" and "invalid operator deal" for event consumers.

**Evidence**:
```solidity
// L95-L98: operator only validated when feeBps > 0
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
// feeBps == 0: any operator address (including address(0)) is silently accepted

// L114: event always emits operator, even when address(0)
emit DealCreated(msg.sender, id, beneficiary, arbiter, operator, amount, threshold, deadline, feeBps);
```

### Postcondition Analysis
**Postconditions Created**: Deals with `feeBps=0` and `operator=address(0)` are valid; DealCreated event emits zero-address operator
**Postcondition Types**: STATE
**Who Benefits**: No exploiter; off-chain readers may misinterpret the zero-address operator field

---

## Finding [VS-8]: `score()` Deadline Check Uses `>` (Strict) While `refund()` Uses `<=` (Inclusive) — One-Block Asymmetry Allows Both to Be Valid at `block.timestamp == d.deadline`

**Verdict**: CONFIRMED (duplicate of FI-14 — already known)
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✗(not design per se), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational — DUPLICATE of FI-14

**Description**: Already captured as FI-14 in findings_inventory.md. The check at L123 (`block.timestamp > d.deadline` → DeadlinePassed) allows scoring at `block.timestamp == d.deadline`, while L147 (`block.timestamp <= d.deadline` → DeadlineNotPassed) blocks refund at the same boundary. At the exact deadline block, both score() and refund() cannot proceed to the opposite case — score IS allowed (arbiter can score), refund is NOT allowed (depositor cannot refund). This is confirmed FI-14. Not a new VS finding.

**Note**: Listing as VS-8 for completeness of the CHECK 1 sweep record. NOT counted as a new finding.

---

## Check 3: Guard Coverage Completeness Analysis

Performing systematic guard coverage check:

| Guard/Modifier | Applied To | State Writes Protected | Other Functions Writing Same State | Gap? |
|---------------|-----------|----------------------|-----------------------------------|------|
| `msg.sender != d.arbiter` (NotArbiter) | score() | d.settled, balances[d.beneficiary], balances[d.operator], balances[depositor] | refund() also writes d.settled and balances[msg.sender] | NO GAP — refund() uses depositor=msg.sender as its own access control (only depositor can refund their own deal) |
| `block.timestamp > d.deadline` (DeadlineNotPassed) | refund() | d.settled, balances[msg.sender] | score() also settles (writes d.settled, balances) | NO GAP — score() has the complementary `block.timestamp <= d.deadline` check (L123) |
| `d.amount != 0` (MissingDeal) | score(), refund() | d.settled, balances | deposit() writes d.amount | NO GAP — deposit() creates, score/refund settle; no function erases amount |
| `d.settled == false` (AlreadySettled) | score(), refund() | d.settled | None — d.settled is only written by score() and refund() themselves | NO GAP |
| `balances[msg.sender] != 0` (NoBalance) | withdraw() | balances[msg.sender]=0 | score() and refund() also write balances | NO GAP — NoBalance is a pre-condition check, not a write guard; writes to balances by score/refund are deliberate |

**Result**: No guard gaps found. The access control and timing guards form a complete and consistent set for the current codebase.

---

## Check 6: Helper Function Call-Site Parity Analysis

No normalize/denormalize, scale/unscale, toShares/toAssets, or any transformation pair functions exist in this contract. The only arithmetic is:
- `fee = total * uint256(d.feeBps) / 10_000` (L129)
- `beneficiaryAmount = total - fee` (L130)

These are used at exactly one call site each and there is no inverse operation. The refund path uses `d.amount` directly without any fee calculation. No helper parity gaps.

---

## Check 9: Sibling Propagation Analysis

**Medium+ CONFIRMED/PARTIAL findings reviewed:**

| Finding | Root Cause Pattern | Sibling Functions Searched | Same Bug? | New Finding? |
|---------|-------------------|--------------------------|-----------|-------------|
| FI-1 (reentrancy) | External call precedes state write: transferFrom at L103, d.amount written at L109 | All other functions with external calls: withdraw() at L161 (transfer AFTER balances=0 at L160 — CEI correct). No other external calls. | NO — withdraw() correctly uses CEI | No |
| FI-2 (FoT insolvency) | d.amount records requested amount not actual received amount | refund() reads d.amount at L150 — same stale value used for refund. If FoT token deducted fee at deposit, d.amount > actual received. On refund, `balances[msg.sender] += uint256(amt)` credits the RECORDED amount. When user calls withdraw() at L161, contract transfers MORE tokens than it actually holds. | YES — refund() has the same FoT insolvency bug as score(). The FoT insolvency is not limited to score(); refund() also reads the inflated d.amount to credit balances. This is a sibling of FI-2. | See VS-9 |
| FI-3 (blacklist lock) | withdraw() uses transfer to msg.sender with no alternative recipient | score() and refund() write to balances; withdraw() is the only exit. The blacklist concern is specific to the transfer call in withdraw(). No sibling function has a transfer call. | Already covered by FI-3 (the finding IS about withdraw()) | No |

---

## Finding [VS-9]: refund() Credits `d.amount` to Balances — Same Fee-on-Transfer Insolvency as score() (Sibling of FI-2)

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✓, R10:✓, R11:✓, R12:✗(no dangerous precondition), R13:✗(not design), R14:✗(no aggregate), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L150-L151 (refund); L109 (deposit, original write)

**Description**:
FI-2 (Fee-on-Transfer Insolvency) was identified in the context of `score()`: when a deal passes threshold, `balances[d.beneficiary] += beneficiaryAmount` at L131 credits the full recorded `d.amount` minus fee, which exceeds the actual tokens the contract holds for this deal (because the FoT token deducted a fee during deposit's `transferFrom`).

The same insolvency exists in `refund()`:
- At deposit() L109: `d.amount = amount` — stores the REQUESTED amount
- Actual received by contract: `amount - fot_fee` (less than recorded)
- At refund() L150: `uint96 amt = d.amount` — reads the RECORDED (inflated) amount
- At refund() L151: `balances[msg.sender] += uint256(amt)` — credits the RECORDED amount

When the depositor later calls `withdraw()`, the contract attempts to transfer `d.amount` tokens, but it only holds `d.amount - fot_fee`. This will either cause the contract to become insolvent (drawing from other deposits' tokens) or cause the transfer to fail depending on total contract token balance.

**FI-2 vs VS-9 distinction**: FI-2 was described in the context of score() path (pass or fail branch). The existing finding description covers "deposit() credits d.amount with the full requested amount, not the actual received amount; for FoT tokens the contract receives less than recorded." This root cause applies to ALL settlement paths — score() and refund() both. The findings_inventory.md entry for FI-2 does not explicitly mention refund() as an affected path. VS-9 formally confirms the sibling propagation to refund().

**Concrete sibling trace**:
`[TRACE: deposit(amount=100, FoT 1%) → transferFrom sends 100, contract receives 99, d.amount=100 → refund() after deadline → amt=100 → balances[depositor]+=100 → withdraw() transfers 100 → contract holds only 99 → insolvency]`

**Impact**: Same as FI-2 — insolvency grows with each FoT deposit. The refund path (triggered by arbiter non-response, after deadline) compounds the FI-2 accounting insolvency by an additional amount equal to the cumulative FoT fee across all refunded deals. The distinction from FI-2 is the code path: FI-2 covers score() exit, VS-9 covers refund() exit. Both share the same root cause (d.amount recorded at deposit time without actual-received reconciliation) and the same fix (record actual received amount).

**Evidence**:
```solidity
// deposit() L103: transferFrom — actual received = amount - fot_fee
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
// L109: records requested amount, not actual received
d.amount = amount;  // INFLATED by fot_fee

// refund() L150-L151: reads inflated amount
uint96 amt = d.amount;                    // = original requested amount
balances[msg.sender] += uint256(amt);     // credits MORE than was received

// Later withdraw() L161: transfers from contract's actual token balance
bool ok = paymentToken.transfer(msg.sender, amount);  // amount > tokens held for this deal
```

### Postcondition Analysis
**Postconditions Created**: Internal `balances[depositor]` exceeds actual tokens held for this deal; contract-wide insolvency accumulates
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: The depositor who refunds gets credited more than was received; other depositors subsidize the difference

---

## Sweep Summary (Updated)

| Check | Functions Scanned | New Findings | False Positives Filtered |
|-------|------------------|-------------|-------------------------|
| CHECK 1: Boundary Operator Precision | deposit(), score(), refund(), withdraw() | VS-1 (deadline max-uint32 no upper-bound), VS-8 (dup FI-14) | 1 (VS-8 is duplicate FI-14) |
| CHECK 2: Validation Reachability | deposit(), score(), refund() | VS-2 (MissingDeal bypass for settled deals with non-zero amount) | 0 |
| CHECK 3: Guard Coverage Completeness | All functions | 0 | 1 (no gaps found) |
| CHECK 4: Cross-Contract Action Parity | N/A (single contract) | 0 | 0 |
| CHECK 5: External Call Parameter Validation | deposit(), withdraw() | 0 | 0 |
| CHECK 6: Helper Function Call-Site Parity | N/A (no helper pairs) | 0 | 0 |
| CHECK 7: Write Completeness for Accumulators | d.amount SYNC_GAP | VS-4 (stale d.amount post-settlement) | 0 |
| CHECK 8: Conditional Branch State Completeness | score(), refund() | VS-3 (REFUTED — correct cast), VS-6 (REFUTED — correct CEI) | 2 (REFUTED findings) |
| CHECK 9: Sibling Propagation | FI-1, FI-2, FI-3 | VS-9 (refund() FoT insolvency sibling of FI-2) | 0 |

**NEW confirmed findings: VS-1 (Informational), VS-2 (Informational), VS-4 (Informational), VS-5 (Informational), VS-7 (Informational), VS-9 (Medium)**
**Duplicate/REFUTED: VS-3 (REFUTED), VS-6 (REFUTED), VS-8 (duplicate FI-14)**

---

## Chain Summary (MANDATORY)

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| VS-1 | L92 | No upper-bound check on uint32 deadline; max-uint32 accepted, locking depositor out of refund for ~80 years | CONFIRMED | Informational | TIMING | TIMING |
| VS-2 | L120-L121 | score() MissingDeal guard reads d.amount==0 which is unreachable for settled deals (amount never zeroed); settled replay is caught only by AlreadySettled at L121 | CONFIRMED | Informational | STATE | STATE |
| VS-4 | L125, L149 | d.amount is never zeroed after settlement in score() or refund(); SYNC_GAP between settled=true and amount remaining non-zero | CONFIRMED | Informational | — | STATE |
| VS-5 | L118, L143 | score() accepts depositor as external parameter; refund() uses msg.sender as depositor; asymmetric depositor identity enforcement with no explicit address(0) guard in score() | CONFIRMED | Informational | — | STATE |
| VS-7 | L95-L98 | When feeBps==0, operator parameter is not validated (including address(0) silently accepted); implicit zero-address convention undocumented | CONFIRMED | Informational | — | STATE |
| VS-9 | L150-L151, L109 | refund() credits d.amount (recorded requested amount) not actual received amount; same FoT insolvency root cause as FI-2 but on refund settlement path | CONFIRMED | Medium | EXTERNAL (FoT token) | BALANCE, STATE |
