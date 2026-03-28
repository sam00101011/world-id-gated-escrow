# DEPTH ANALYSIS: State Trace

## Depth Agent: depth-state-trace
## Source: Phase 4b iteration 1
## Contract: ThresholdGatedDrainERC20.sol (170 lines)

---

### Target 1: SYNC_GAP-3 -- Operator Deregistration Between Deposit and Score

**Source Finding(s)**: U-9 (RE-4), SYNC_GAP-3 from semantic_invariants.md
**Breadth Claim**: Operator can deregister after being embedded in live deals; existing deals still pay them on score.

#### State Graph

```
registeredOperators[addr]
  +-- READ BY: deposit() L97 (checks registration before allowing operator in deal)
  +-- WRITTEN BY: setOperatorRegistration() L74 (unconditional write by msg.sender)
  +-- NOT READ BY: score() (never re-checked at settlement time)

deals[depositor][id].operator
  +-- READ BY: score() L133 (balances[d.operator] += fee)
  +-- WRITTEN BY: deposit() L108 (snapshot of operator address)
```

#### Enforcement Points

| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L97 | YES - `!registeredOperators[operator]` | YES (`!` for revert) | YES - only when feeBps > 0 (L95) |
| score() | L118-L139 | NO - never checks registeredOperators | N/A | N/A |

#### Analysis

[TRACE:deposit(op=Alice,feeBps=100) -> Alice.setOperatorRegistration(false) -> arbiter.score(depositor,id,100) -> balances[Alice] += fee -> Alice.withdraw()]

Complete trace of the "deregistered operator still gets paid" scenario:

1. Alice calls `setOperatorRegistration(true)` -- L74 sets `registeredOperators[Alice] = true`
2. Bob calls `deposit(id, beneficiary, arbiter, Alice, threshold=50, deadline=future, feeBps=500, amount=1000)` -- L97 checks `registeredOperators[Alice]` = true, passes
3. Alice calls `setOperatorRegistration(false)` -- L74 sets `registeredOperators[Alice] = false`
4. Arbiter calls `score(Bob, id, 80)` -- L120 checks `d.amount != 0` (OK), L121 checks `d.settled` (false, OK), L122 checks `msg.sender == d.arbiter` (OK), L123 checks deadline (OK). Score passes threshold. L129: `fee = 1000 * 500 / 10000 = 50`. L133: `balances[Alice] += 50`.
5. Alice calls `withdraw()` -- L158: amount = 50, L160: balances[Alice] = 0, L161: transfer succeeds.

**Devil's Advocate**: "What would make this exploitable?"
- Could a deregistered operator block or manipulate deals? No -- the operator has no write access to deal state and cannot call score().
- Could deregistration be used to grief? The operator receives fees regardless, so deregistration only affects FUTURE deals (they cannot be selected as operator in new deposits). It does not affect existing deals.
- Could an operator front-run a score() to deregister and somehow redirect fees? No -- `balances[d.operator]` uses the snapshotted address from deal creation, not anything from registeredOperators.

**Chain Check**: No finding in findings_inventory.md creates a precondition that would make this exploitable. The operator has no ability to manipulate the deal.

**Evidence Quality**: [CODE] -- all references are to the source contract directly.

[VARIATION:registeredOperators[op]=true->false between deposit and score -> fee still credited to d.operator]

This is snapshot-by-design behavior. The operator address is immutably stored at deal creation time. The `registeredOperators` mapping serves as a gatekeeping mechanism at deposit time only. Post-deposit deregistration has zero effect on in-flight deals. The operator cannot refuse fees, but this causes no harm to any party.

#### Verdict
- [x] REFUTED: Breadth finding U-9 correctly identified the pattern but also correctly classified it as Informational with no security impact. The depth analysis confirms: (1) no party is harmed by operator deregistration on live deals [CODE], (2) the snapshotted operator address in the Deal struct is the canonical reference for fee routing [CODE:L108,L133], (3) no re-check mechanism is needed because the operator has no power to modify deal state. The "gap" is a design choice (snapshot semantics), not a vulnerability. Defense proven with production-equivalent code evidence.

---

### Target 2: Deal Lifecycle Completeness -- Funds Stuck Analysis

**Source Finding(s)**: SYNC_GAP-1, SYNC_GAP-2, CLUSTER_GAP, SA-2 (U-13)
**Breadth Claim**: d.amount never zeroed after settlement; deal slots permanently consumed; potential for fund locking.

#### State Graph

```
deals[depositor][id].amount
  +-- READ BY: deposit() L101 (existence check), score() L120 (existence check), score() L126 (total calc), refund() L145 (existence check), refund() L150 (amt calc)
  +-- WRITTEN BY: deposit() L109 (set once, never zeroed)

deals[depositor][id].settled
  +-- READ BY: deposit() L101 (existence check), score() L121 (double-settle guard), refund() L146 (double-settle guard)
  +-- WRITTEN BY: score() L125 (set true), refund() L149 (set true)

balances[addr]
  +-- READ BY: withdraw() L158, balanceOf() L168
  +-- WRITTEN BY: score() L131/L133/L137, refund() L151, withdraw() L160
```

#### Enforcement Points

| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L101 | YES - `d.amount != 0 \|\| d.settled` | YES (blocks reuse) | YES |
| score() | L120-L121 | YES - existence + settled checks | YES | YES |
| refund() | L145-L146 | YES - existence + settled checks | YES | YES |

#### Analysis

**Can funds get stuck?** Tracing all possible deal states:

[TRACE: deal lifecycle states]

State 1: Deal created (amount>0, settled=false)
- Path A: arbiter scores before deadline -> score() sets settled=true, credits balances -> withdraw() available
- Path B: deadline passes without scoring -> depositor calls refund() -> settled=true, credits balances[depositor] -> withdraw() available
- Path C: deadline passes but depositor never calls refund() -> FUNDS STUCK IN CONTRACT

[BOUNDARY:deadline=block.timestamp+1 -> arbiter doesn't score -> deadline passes -> depositor must manually call refund()]

State 1-Path C analysis: If the depositor never calls `refund()`, the deal remains in state (amount>0, settled=false) indefinitely after the deadline. The funds backing the deal are held by the contract. However:
- `score()` is blocked by L123: `block.timestamp > d.deadline` reverts with `DeadlinePassed`.
- `refund()` is available to the depositor at any time after the deadline (no upper bound).
- No one else can call refund() on the depositor's behalf (L144: `deals[msg.sender][id]`).

This means if the depositor loses their private key or becomes permanently unavailable after the deadline, the funds are permanently locked. This is inherent to the escrow design (the depositor owns the refund right). This is an acknowledged design property, not a bug.

**Deal ID reuse analysis**:

[TRACE: deposit(id=X) -> score(id=X) -> deposit(id=X) -> REVERT DealExists at L101]

After settlement: d.amount is still non-zero (original value) and d.settled=true.
L101: `d.amount != 0 || d.settled` -> `true || true` -> reverts with `DealExists`.

Even if d.settled were somehow false (impossible with current code), d.amount != 0 would still block reuse. The dual sentinel (amount + settled) provides defense-in-depth.

[VARIATION: d.settled=true,d.amount=original -> L101 blocks; d.settled=false(hypothetical),d.amount=original -> L101 still blocks via amount check]

**SYNC_GAP-1 assessment**: `d.amount` never being zeroed is a design choice that prevents deal ID reuse and provides a secondary existence sentinel. It does NOT cause fund loss because:
- The amount is read during score()/refund() before settled=true is written
- The balance credit `balances[addr] += total` uses the full amount exactly once
- After settlement, d.amount serves only as a permanent existence marker

**SYNC_GAP-2 assessment**: d.settled and balances are written in the same transaction. In Solidity 0.8, if the arithmetic on `balances[addr] += total` overflowed, the entire transaction would revert (checked arithmetic), so d.settled would NOT be set without the corresponding balance credit. The sync gap is theoretical only -- no practical path exists to set settled=true without crediting balances.

**Devil's Advocate**: "What would make this exploitable?"
- If a future upgrade added a `clearSettled()` function that reset d.settled to false without zeroing d.amount, the deal could be re-scored. But no such function exists, and the contract has no upgrade mechanism (no proxy, no admin).
- If `balances[addr] += total` could silently fail without reverting -- impossible in Solidity 0.8 checked arithmetic.

**Chain Check**: No finding enables resetting d.settled or zeroing d.amount selectively.

#### Verdict
- [x] REFINED: The sync gaps (SYNC_GAP-1, SYNC_GAP-2) and cluster gap are correctly identified patterns but have no exploitable impact in the current contract. The deal ID permanent consumption (SA-2/U-13) is confirmed as a UX limitation (Informational). One edge case is notable: if a depositor becomes permanently unavailable after the deadline, unclaimed refundable funds are locked forever. This is inherent to the escrow design (no admin rescue, no third-party refund). Severity: Informational (design property). No upgrade from current classification needed.

---

### Target 3: Constraint Coherence -- threshold + feeBps Interaction

**Source Finding(s)**: depth_candidates.md investigation target #3, constraint_variables.md
**Breadth Claim**: threshold=100 means only score 100-255 passes; feeBps=5000 means 50% fee. Combined: arbiter must give perfect score for beneficiary to get only 50%.

#### State Graph

```
deals[d][id].threshold
  +-- READ BY: score() L128 (value >= d.threshold comparison)
  +-- WRITTEN BY: deposit() L112

deals[d][id].feeBps
  +-- READ BY: score() L129 (fee calculation)
  +-- WRITTEN BY: deposit() L111
```

#### Enforcement Points

| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L93 | YES - `threshold == 0 \|\| threshold > 100` | YES | YES - always checked |
| deposit() | L94 | YES - `feeBps > 5000` | YES | YES - always checked |
| score() | L128 | YES - `value >= d.threshold` | YES (>=, not >) | Single comparison path |

#### Analysis

[BOUNDARY: threshold=100, feeBps=5000, amount=1000, value=100]

With threshold=100:
- `value >= 100` passes for value in [100, 255]
- Only `value < 100` fails (returns to depositor)
- The arbiter must score at least 100 for the beneficiary to receive anything

With feeBps=5000 and the above:
- `fee = 1000 * 5000 / 10000 = 500`
- `beneficiaryAmount = 1000 - 500 = 500`
- The beneficiary receives 50% of the locked amount

Combined worst case (threshold=100, feeBps=5000):
- Arbiter must give score >= 100 for beneficiary to get 50% of funds
- The operator gets the other 50%
- This is a legitimate but extreme configuration

[VARIATION: threshold=1 vs threshold=100 -> pass likelihood varies from almost-certain to very-selective]
[VARIATION: feeBps=0 vs feeBps=5000 -> beneficiary share varies from 100% to 50%]

**Devil's Advocate**: "What would make this exploitable?"
- Could a malicious depositor set threshold=100 and feeBps=5000 to create an unfair deal? Yes, but the beneficiary can inspect the deal parameters before accepting work/services. The deal creation event emits all parameters (L114). This is a configuration space issue, not a code bug.
- Could the operator and depositor collude via high feeBps? The depositor controls feeBps at deposit time. The operator cannot modify it. The beneficiary should verify deal terms before relying on them.

**Constraint independence check (R14)**: threshold and feeBps are set independently in deposit(). Each is validated within its own range (threshold: 1-100, feeBps: 0-5000). The cross-product of valid individual values is always valid at the protocol level -- no combination causes arithmetic overflow, underflow, or division by zero.

- `fee = total * feeBps / 10_000`: with max feeBps=5000, fee = total/2. `beneficiaryAmount = total - total/2`. No underflow.
- `value >= d.threshold`: with max threshold=100 and value range [0,255], this is a valid comparison. No overflow.

The "harsh" configuration (threshold=100, feeBps=5000) is economically unfavorable to the beneficiary but not a vulnerability. The depositor controls both parameters and the beneficiary has no obligation to accept.

**Evidence Quality**: [CODE] -- constraint_variables.md analysis + direct source verification.

#### Verdict
- [x] REFUTED: The constraint coherence between threshold and feeBps is intact. While extreme configurations (threshold=100 + feeBps=5000) create economically unfavorable conditions for the beneficiary, (1) the depositor openly sets these parameters [CODE:L93-L94,L111-L112], (2) all parameters are emitted in the DealCreated event [CODE:L114] for transparency, (3) no arithmetic edge case exists in the cross-product of valid ranges [CODE:L129-L130], and (4) the beneficiary has no on-chain obligation to accept work before verifying deal terms. This is a configuration flexibility feature, not a vulnerability.

---

### Target 4: Score Function Branch Completeness

**Source Finding(s)**: depth_candidates.md target #4, semantic_invariants.md conditional write annotations
**Breadth Claim**: score() has two branches (pass/fail). Are all state variables updated in both branches?

#### State Graph

```
score() state writes:
  UNCONDITIONAL:
    d.settled = true (L125) -- written BEFORE branching

  PASS BRANCH (value >= threshold):
    balances[d.beneficiary] += beneficiaryAmount (L131)
    balances[d.operator] += fee (L133, conditional on fee > 0)

  FAIL BRANCH (value < threshold):
    balances[depositor] += total (L137)
```

#### Enforcement Points

| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| score() | L125 | d.settled = true | N/A (write) | YES - unconditional, before branch |
| score() | L128-L135 | Pass branch balance credits | N/A | YES - complete for pass case |
| score() | L136-L138 | Fail branch balance credit | N/A | YES - complete for fail case |

#### Analysis

[TRACE: score(depositor, id, value=threshold) -> pass branch -> fee + beneficiaryAmount == total]
[TRACE: score(depositor, id, value=threshold-1) -> fail branch -> depositor += total]

**Fund conservation check across both branches**:

Pass branch:
```
fee = total * feeBps / 10_000        // rounds down
beneficiaryAmount = total - fee      // = total - floor(total * feeBps / 10_000)
credited = beneficiaryAmount + fee   // = total - fee + fee = total
```

[BOUNDARY: total=1, feeBps=5000 -> fee=0, beneficiaryAmount=1, credited=1=total (OK)]
[BOUNDARY: total=1, feeBps=1 -> fee=0, beneficiaryAmount=1, credited=1=total (OK)]
[BOUNDARY: total=type(uint96).max, feeBps=5000 -> fee=total/2, beneficiaryAmount=total-total/2, credited=total (OK, Solidity integer math)]

Fail branch:
```
credited = total                     // depositor gets all back
```

**Both branches credit exactly `total = uint256(d.amount)` to balances.** No dust, no rounding loss, no state variable left unupdated.

**Settled flag ordering**: L125 writes `d.settled = true` BEFORE any balance credit (L131/L133/L137). This means:
- If the balance credit somehow failed (impossible with checked arithmetic), the transaction would fully revert, and d.settled would NOT be set.
- Reentrancy through score() on the same deal is blocked because d.settled is already true.

**Missing state updates check**:
- `d.amount` is NOT zeroed -- confirmed intentional (existence sentinel, see Target 2)
- `d.beneficiary`, `d.arbiter`, `d.operator` are NOT cleared -- no security impact, these are immutable deal properties
- No other state variable should be updated

**Devil's Advocate**: "What would make this exploitable?"
- If `beneficiaryAmount + fee != total` for any input combination. Algebraically: `(total - total*feeBps/10000) + total*feeBps/10000 = total`. This holds for all non-negative integers because `x - floor(x*y/z) + floor(x*y/z) = x` always. Confirmed: no rounding gap.
- If the pass branch could execute without crediting the beneficiary. Impossible -- L131 is unconditional within the pass branch.

**Evidence Quality**: [CODE] -- direct algebraic verification of fee conservation.

#### Verdict
- [x] REFUTED: Both branches of score() maintain perfect fund conservation. The settled flag is written unconditionally before branching (CEI pattern). All balance credits sum exactly to `total` in both pass and fail paths. No state variable is left in an inconsistent state across branches. Defense proven with [CODE:L125-L139] and algebraic verification.

---

### Target 5: Deal ID Reuse After Settlement

**Source Finding(s)**: SA-2 (U-13), depth_candidates.md target #5
**Breadth Claim**: After settlement, d.amount is still non-zero and d.settled=true. L101 checks `d.amount != 0 || d.settled` -- reverts with DealExists. Can a depositor EVER reuse an ID?

#### Analysis

[TRACE: deposit(id=X,amount=100) -> score(X) -> d.settled=true,d.amount=100 -> deposit(id=X,...) -> L101: 100!=0 || true -> REVERT DealExists]
[TRACE: deposit(id=X,amount=100) -> refund(X) -> d.settled=true,d.amount=100 -> deposit(id=X,...) -> L101: 100!=0 || true -> REVERT DealExists]

The dual sentinel at L101 (`d.amount != 0 || d.settled`) makes deal ID reuse impossible through any code path:

1. After score(): d.amount = original (non-zero), d.settled = true -> both conditions true
2. After refund(): d.amount = original (non-zero), d.settled = true -> both conditions true
3. Before any settlement: d.amount = original (non-zero), d.settled = false -> amount check blocks
4. Fresh slot (never used): d.amount = 0, d.settled = false -> `0 != 0 || false` = false -> ALLOWED

No function in the contract can:
- Zero d.amount (no write site)
- Reset d.settled to false (no write site)

The contract is not upgradeable (no proxy pattern, no delegatecall, no admin).

**Devil's Advocate**: "What would make this exploitable?"
- Storage collision via different mapping keys mapping to the same slot? Solidity's keccak256-based storage layout makes this astronomically unlikely (requires hash collision).
- Self-destruct + redeploy? The contract has no selfdestruct. Even with EIP-6780, CREATE2 redeploy would start with fresh storage.

#### Verdict
- [x] REFUTED: Deal ID reuse is permanently and correctly blocked by the dual sentinel at L101. No function exists to clear either sentinel value. The contract is immutable (no upgrade path). Classification as Informational (UX limitation) by SA-2/U-13 is correct. No exploitable vector exists.

---

### Target 6: Depositor Self-as-Arbiter Escalation Analysis

**Source Finding(s)**: U-5 (RE-3)
**Breadth Claim**: Depositor can self-assign as arbiter to create a one-sided escrow. Low severity.

#### State Graph

```
deals[depositor][id].arbiter
  +-- READ BY: score() L122 (msg.sender == d.arbiter check)
  +-- WRITTEN BY: deposit() L107

No check exists preventing: depositor == arbiter, depositor == beneficiary, depositor == operator, or any combination.
```

#### Enforcement Points

| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L91 | arbiter != address(0) | YES | YES |
| deposit() | - | arbiter != msg.sender | **NO** | N/A |

#### Analysis

[TRACE: Alice.deposit(id, beneficiary=Bob, arbiter=Alice, operator=0x0, threshold=1, deadline=future, feeBps=0, amount=1000)]
[TRACE: Alice.score(Alice, id, 0) -> value(0) < threshold(1) -> balances[Alice] += 1000 -> Alice gets refund immediately, no deadline wait needed]

If Alice is both depositor and arbiter:
- Alice can score with value=0 (below any threshold) to immediately get funds back to herself, bypassing the deadline
- Alice can score with value=255 (above any threshold) to send funds to the beneficiary
- Alice has complete unilateral control over fund routing

[VARIATION: depositor=arbiter=beneficiary -> Alice deposits, scores herself, withdraws. Circular flow. No third-party harm.]
[VARIATION: depositor=arbiter, beneficiary=Bob -> Alice has full control whether Bob gets paid. But Alice created the deal herself -- Bob should verify arbiter identity before accepting.]

**Devil's Advocate**: "What would make this exploitable?"
- If the beneficiary relies on the deal as a binding escrow without checking the arbiter address, the depositor-arbiter can rug them. However, this is a trust assumption issue -- the beneficiary should verify deal parameters via the DealCreated event before performing services.
- Combined with RE-6 (depositor=beneficiary): depositor=arbiter=beneficiary creates a circular deal that's effectively a no-op. No third-party harm.

**Chain Check**: U-5's postcondition (depositor gains unilateral control) does not enable any Medium+ finding. The inventory pre-scan (Section 13) already confirmed no Low-to-Medium escalation chain exists.

**Evidence Quality**: [CODE] -- direct source verification.

#### Verdict
- [x] REFUTED: The depositor self-as-arbiter finding is correctly classified as Low/design concern. The depositor controls deal creation parameters including arbiter selection. No on-chain mechanism forces a beneficiary to accept work before verifying deal terms. The DealCreated event (L114) emits all parameters for transparency. No escalation path to Medium+ exists. Current severity (Low) is appropriate.

---

## FINDING INDEX

| ID | Severity | Location | Title | Verdict | Source |
|----|----------|----------|-------|---------|--------|
| [DEPTH-ST-1] | Informational | L74,L97,L133 | Operator Deregistration Snapshot Semantics (No Impact) | REFUTED | U-9, SYNC_GAP-3 |
| [DEPTH-ST-2] | Informational | L101,L109,L125,L149 | Deal Lifecycle Fund Lock Analysis | REFINED (Informational confirmed) | SYNC_GAP-1, SYNC_GAP-2, CLUSTER_GAP, U-13 |
| [DEPTH-ST-3] | N/A | L93-L94,L111-L112,L128-L130 | Threshold + FeeBps Constraint Coherence | REFUTED | depth_candidates target #3, R14 |
| [DEPTH-ST-4] | N/A | L125-L139 | Score Function Branch Completeness | REFUTED | depth_candidates target #4 |
| [DEPTH-ST-5] | N/A | L101,L109 | Deal ID Reuse Prevention | REFUTED | U-13 (SA-2) |
| [DEPTH-ST-6] | Low | L107,L122 | Depositor Self-as-Arbiter (Design Concern) | REFUTED (Low confirmed, no escalation) | U-5 (RE-3) |

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| DEPTH-ST-1 | L74,L97,L133 | Snapshot semantics by design | REFUTED | Info | STATE (cached registration) | -- (no exploitable postcondition) |
| DEPTH-ST-2 | L101,L109,L125,L149 | d.amount never zeroed (dual sentinel) | REFINED | Info | -- | STATE (permanent slot consumption) |
| DEPTH-ST-3 | L93-94,L111-112,L128-130 | Independent constraints with valid cross-product | REFUTED | N/A | -- | -- |
| DEPTH-ST-4 | L125-L139 | Branching with complete fund conservation | REFUTED | N/A | -- | -- |
| DEPTH-ST-5 | L101,L109 | Dual sentinel prevents reuse | REFUTED | N/A | -- | -- |
| DEPTH-ST-6 | L107,L122 | No arbiter != depositor check | REFUTED | Low | ACCESS (depositor selects arbiter) | ACCESS (unilateral control) |

---

## Depth Evidence Summary

| Finding | Evidence Tags |
|---------|--------------|
| DEPTH-ST-1 | [TRACE:deposit->deregister->score->fee credited], [VARIATION:registered=true->false] |
| DEPTH-ST-2 | [TRACE:deal lifecycle 3 paths], [BOUNDARY:deadline+1 edge case] |
| DEPTH-ST-3 | [BOUNDARY:threshold=100,feeBps=5000,amount=1000], [VARIATION:threshold 1 vs 100], [VARIATION:feeBps 0 vs 5000] |
| DEPTH-ST-4 | [TRACE:pass branch conservation], [TRACE:fail branch conservation], [BOUNDARY:total=1,feeBps extremes] |
| DEPTH-ST-5 | [TRACE:post-score deposit attempt -> revert], [TRACE:post-refund deposit attempt -> revert] |
| DEPTH-ST-6 | [TRACE:self-arbiter immediate refund bypass], [VARIATION:depositor=arbiter=beneficiary circular] |
