# DEPTH ANALYSIS: Edge Cases
# Agent: depth-edge-case
# Domain: Zero-state, boundary values, exchange rates, intermediate states, overflow/underflow

---

## Target 1: Fee Rounding — Dust Loss and Beneficiary Overpayment
**Source Finding(s)**: U-1 (TF-1), findings_inventory.md depth observation #3 (fee rounding)
**Breadth Claim**: Fee calculation `fee = total * feeBps / 10_000` uses integer division; rounding behavior undetermined

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| feeBps max | 5000 (50%) | L94 |
| feeBps min (non-zero) | 1 (0.01%) | deposit validation |
| 10_000 divisor | 10_000 | L129 |
| amount type | uint96 | Deal struct |
| uint96 max | 79,228,162,514,264,337,593,543,950,335 | Solidity type |
| fee storage | uint256 (computed) | L129 |

### Concrete Calculations

**Test A: Minimum amount, minimum fee**
- amount = 1, feeBps = 1
- fee = 1 * 1 / 10_000 = 0 (truncated)
- beneficiaryAmount = 1 - 0 = 1
- `if (fee > 0)` → false → operator gets 0
- Operator earns 0 despite feeBps = 1 and deal passing
- [BOUNDARY: amount=1, feeBps=1 → fee=0, operator gets nothing]

**Test B: Threshold amount for fee = 1**
- amount = 10_000, feeBps = 1
- fee = 10_000 * 1 / 10_000 = 1
- beneficiaryAmount = 9_999
- Works correctly at this amount

- amount = 9_999, feeBps = 1
- fee = 9_999 * 1 / 10_000 = 0 (truncated)
- beneficiaryAmount = 9_999
- Operator still earns 0
- [BOUNDARY: amount=9999, feeBps=1 → fee=0]

**Test C: Fee > 0 threshold**
- Minimum amount where operator earns ANYTHING with feeBps=1: amount >= 10_000
- With feeBps=1 and amount=9_999: depositor effectively paid for a fee service but operator gets 0
- [VARIATION: feeBps=1, amount from 1→9999 → operator always earns 0]

**Test D: Maximum fee overflow check**
- uint96 max ≈ 7.92e28
- uint96 max * uint16 max = 7.92e28 * 65535 ≈ 5.19e33
- This is safely within uint256 range (max ≈ 1.16e77)
- The multiplication `total * uint256(d.feeBps)` uses uint256 cast (L129: `total = uint256(d.amount)`)
- [BOUNDARY: uint96 max * 5000 bps = 3.96e31, well within uint256]
- No overflow possible.

**Test E: Conservation check**
- fee + beneficiaryAmount = (total * feeBps / 10_000) + (total - total * feeBps / 10_000)
- = total (exactly, because beneficiaryAmount = total - fee preserves all rounding in beneficiary's favor)
- Rounding ALWAYS favors beneficiary, operator shortchanged by rounding dust
- [TRACE: score() pass branch → fee computed → beneficiaryAmount = total - fee → sum = total → conservation holds]

### Assessment
Fee rounding (truncation) is consistent and always favors beneficiary. No underflow. No overflow. No fund loss.
However: a depositor can create a deal with feeBps=1 and a small amount (< 10_000 tokens), and the operator earns nothing despite being nominally entitled to a fee. The operator agreed to register knowing this; the depositor controls amount. This is a design quirk, not a vulnerability.

### Verdict
- [x] REFINED: Fee dust rounding is consistent (truncation favors beneficiary over operator) but does not create fund loss or accounting errors. For very small amounts with small fee BPS, the operator earns 0 despite `feeBps > 0`. This is an operator-unfavorable design edge case but not exploitable by any party to extract funds. The invariant `beneficiaryAmount + fee == total` holds exactly because `beneficiaryAmount = total - fee` — conservation is mathematically guaranteed.

---

## Target 2: Deadline Exact Boundary — score() vs refund() at block.timestamp == deadline
**Source Finding(s)**: attack_surface.md #5 (deadline manipulation), findings_inventory.md section 12 (TEMPORAL elevated signal)
**Breadth Claim**: At exactly block.timestamp == deadline: score() succeeds, refund() fails — is there a gap or overlap?

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| score() deadline check | `block.timestamp > d.deadline` → revert DeadlinePassed | L123 |
| refund() deadline check | `block.timestamp <= d.deadline` → revert DeadlineNotPassed | L147 |
| deadline type | uint32 (seconds) | Deal struct |
| deposit deadline check | `deadline <= block.timestamp` → revert InvalidDeposit | L92 |

### Concrete Boundary Analysis

**State at block.timestamp == deadline (T):**

score() at T:
- Check: `block.timestamp > d.deadline` → `T > T` → false → does NOT revert
- Arbiter CAN call score() at exactly the deadline second
- [BOUNDARY: block.timestamp = deadline → score() proceeds, NOT blocked]

refund() at T:
- Check: `block.timestamp <= d.deadline` → `T <= T` → true → REVERTS with DeadlineNotPassed
- Depositor CANNOT call refund() at exactly the deadline second
- [BOUNDARY: block.timestamp = deadline → refund() blocked]

**State at block.timestamp == deadline + 1 (T+1):**

score() at T+1:
- Check: `block.timestamp > d.deadline` → `T+1 > T` → true → REVERTS with DeadlinePassed
- Arbiter CANNOT score at T+1

refund() at T+1:
- Check: `block.timestamp <= d.deadline` → `T+1 <= T` → false → proceeds
- Depositor CAN call refund() at T+1

**Coverage analysis:**
- T-1: score() allowed, refund() blocked → normal operation
- T: score() allowed, refund() blocked → last moment for arbiter
- T+1: score() blocked, refund() allowed → first moment for depositor refund
- No gap (no timestamp where neither works on an unsettled deal)
- No overlap (no timestamp where both could simultaneously execute — exclusive conditions)

[TRACE: timeline T → score() boundary → T+1 → refund() boundary → clean handoff with no gap or overlap]

### Deposit deadline check
deposit() at L92: `if (deadline <= block.timestamp) revert InvalidDeposit()`
- This means `deadline > block.timestamp` required at deposit time
- So minimum valid deadline is `block.timestamp + 1`
- A deal created at timestamp T with deadline T+1 gives the arbiter exactly one second to score

**Minimum viable deal lifetime:**
- Deposit at timestamp T, deadline = T+1
- At T: deposit succeeds (deadline = T+1 > T)
- At T (same block): score() check `T > T+1` → false → arbiter can score immediately in same block
- Wait: arbiter can score in ANY block where `block.timestamp <= d.deadline`
- If deadline = T+1 and score happens in next block at T+1: score check `T+1 > T+1` → false → STILL allowed
- Score at T+2: `T+2 > T+1` → true → blocked

[VARIATION: deadline = T+1 → arbiter has exactly 2 blocks (T and T+1) to score; depositor can refund from T+2]

### uint32 deadline overflow
- uint32 max = 4,294,967,295 seconds = ~year 2106
- Current block.timestamp fits in uint32 for decades
- block.timestamp is uint256; comparison `block.timestamp > d.deadline` where d.deadline is uint32
- Solidity auto-promotes uint32 to uint256 in comparison — no overflow
- In year 2106 when block.timestamp exceeds uint32 max: `block.timestamp > any_uint32` is always true
- All deals would be permanently past deadline (score impossible, refund always available)
- [BOUNDARY: year 2106 — all deals become immediately refundable, score() permanently blocked]

### Verdict
- [x] CONFIRMED (Low/Informational): The deadline boundary (score <= deadline, refund > deadline) is correct and complete — no gap or overlap. The exact boundary logic is sound for current usage.
- [x] REFINED (Informational): Year 2106 uint32 overflow will make all scoring permanently impossible. This is a known far-future concern. For completeness, any deal with a deadline beyond year 2106 cannot be set (uint32 overflow at deposit would wrap, creating a past deadline that would fail the `deadline <= block.timestamp` check). Deals are effectively limited to deadlines before 2106.

---

## Target 3: Zero-State Return Analysis — Protocol Reset to Fully Empty
**Source Finding(s)**: Depth candidates section (invariant: sum(balances) == actual token balance), ZERO_STATE_RETURN skill
**Breadth Claim**: Verify no edge case exists for the solvency invariant under return-to-zero conditions

### Zero-State Return Analysis for ThresholdGatedDrainERC20

**Can protocol return to zero state?**
- All users can call withdraw() to zero their balances ✓
- All deals must first be settled (scored or refunded) to credit balances ✓
- After all balances withdrawn and all deals settled: sum(balances) = 0, deal amounts still non-zero in storage (never cleared) but settled = true
- The actual token balance of the contract becomes 0 if all balances are withdrawn

**What persists when sum(balances) = 0 and all deals settled?**
- `deals[depositor][id].amount` → non-zero values persist in storage (never cleared) but these are purely historical records behind `settled = true` — no accounting relevance
- `deals[depositor][id].settled` → true for all settled deals — correctly blocks re-use
- `registeredOperators` → persists (operators remain registered)
- No accumulated rewards, no fee pools, no dust balances in the economic sense
- [BOUNDARY: all balances withdrawn → contract token balance = 0, deal storage has stale amount values behind settled=true]

**Re-entry vulnerability:**
- Initial zero state (no deals ever created): solvency invariant trivially holds (0 == 0)
- Return-to-zero (all deals settled, all balances withdrawn): solvency invariant holds (0 == 0)
- A NEW deposit after full protocol reset: normal deposit() execution — no residual state affects exchange rate
- NO exchange rate / share pricing exists in this protocol (fixed amounts, not ratio-based)
- [TRACE: all-withdraw sequence → contract balance = 0 → new deposit → fresh deal, d.amount = new_amount, no residual affects pricing]

**This is NOT a vault/share pricing protocol:**
- No totalSupply / totalAssets exchange rate
- No first-depositor inflation attack vector
- Each deal has a fixed `amount` agreed at deposit time
- The `balances` mapping is a ledger, not an exchange rate
- ZERO_STATE_RETURN skill's exchange rate concerns DO NOT APPLY

**DealExists collision after settlement:**
- L101: `if (d.amount != 0 || d.settled) revert DealExists()`
- After settlement: `d.amount != 0` (still non-zero) → condition true → revert DealExists
- AND `d.settled == true` → condition also true → revert DealExists
- A depositor CANNOT reuse the same deal ID even after settlement
- [BOUNDARY: settled deal with same id → DealExists check: d.amount != 0 OR d.settled → both true → revert]
- [TRACE: deposit() with reused id → L101 check → d.amount = original_amount (non-zero) → revert DealExists]

**Verdict:**
- [x] REFUTED: No return-to-zero vulnerability exists. This protocol is not share-based and has no exchange rate. The dual sentinel (d.amount != 0 || d.settled) correctly prevents deal ID reuse. Return to zero state creates no exploitable residual conditions.

---

## Target 4: Score Value Boundary — uint8 range vs threshold (1-100)
**Source Finding(s)**: SA-3/U-14 (score value not bounded 0-100), findings_inventory.md
**Breadth Claim**: Scores of 101-255 all pass equally; score of 0 always fails; no overflow risk

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| score value type | uint8 (0-255) | score() parameter |
| threshold range | 1-100 (validated at deposit) | L93 |
| comparison | `value >= d.threshold` | L128 |
| threshold validation | `threshold == 0 || threshold > 100` → revert | L93 |

### Concrete Boundary Analysis

**threshold = 100 (maximum):**
- score value = 100: `100 >= 100` → true → PASS
- score value = 99: `99 >= 100` → false → FAIL
- score value = 101-255: `>= 100` → true → PASS (same as 100)
- score value = 0: `0 >= 100` → false → FAIL
- [BOUNDARY: threshold=100, value=100 → pass; value=99 → fail; value=101 → pass (identical to 100)]

**threshold = 1 (minimum):**
- score value = 1: `1 >= 1` → true → PASS
- score value = 0: `0 >= 1` → false → FAIL
- ALL values 1-255 pass with threshold=1
- [BOUNDARY: threshold=1, value=0 → only possible fail condition]

**Arbiter submitting value > 100:**
- Deposit validates threshold 1-100, but score() validates nothing about `value`
- Arbiter can submit value = 255 with threshold = 100 → `255 >= 100` → PASS
- This is semantically identical to submitting value = 100
- No economic difference; no exploitable distinction
- [VARIATION: value=100 vs value=255 with threshold=100 → identical outcome, pass branch taken both times]

**Event emission accuracy:**
- `emit DealScored(depositor, id, value, true, beneficiaryAmount, fee)` emits the raw value (255)
- Off-chain observers see value=255 when the protocol's meaningful range is 0-100
- This is a data quality issue for off-chain integrations, not a security vulnerability
- [TRACE: arbiter submits value=200, threshold=50 → DealScored event emits value=200, passed=true → off-chain reads 200]

**Score value = 0:**
- If threshold = 1 (minimum valid threshold): `0 >= 1` → FAIL → depositor refunded
- If an arbiter submits score=0, it always fails regardless of threshold (since threshold >= 1)
- No special case needed; the comparison handles it correctly
- [BOUNDARY: value=0 → always fails (threshold is at minimum 1)]

### Verdict
- [x] CONFIRMED (Informational): Score values 101-255 are semantically equivalent to 100 (all pass). Score value 0 always fails. No overflow, no fund loss, no accounting error. The only impact is event data quality: the DealScored event will emit raw uint8 values above 100, which may confuse off-chain systems expecting 0-100 range. This is consistent with U-14 (Informational) finding.
- [x] REFINED: The out-of-range score emission is the primary concern. Recommendation: add `if (value > 100) value = 100;` normalization before state changes, or validate in score() with `require(value <= 100)`. The current behavior is not exploitable but creates observable inconsistency in event data.

---

## Target 5: Combined Role Scenario — depositor=arbiter=beneficiary=operator
**Source Finding(s)**: depth_candidates.md edge case for U-5, RE-6, RE-3
**Breadth Claim**: Can depositor=arbiter=beneficiary=operator be configured simultaneously? Does this create exploitable state?

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| arbiter check | `msg.sender != d.arbiter` → revert | L122 |
| beneficiary check | none (can be depositor) | L90: non-zero only |
| operator check | only if feeBps > 0: non-zero + registered | L95-98 |
| threshold | 1-100 | L93 |

### Concrete Scenario: Alice = depositor = arbiter = beneficiary = operator

**Setup:**
1. Alice calls `setOperatorRegistration(true)` — Alice is now a registered operator
2. Alice calls `deposit(id, alice, alice, alice, 50, future_deadline, 1000, 1000e18)`
   - beneficiary = Alice ✓ (non-zero)
   - arbiter = Alice ✓ (non-zero)
   - operator = Alice ✓ (non-zero, registered)
   - threshold = 50, feeBps = 1000 (10%), amount = 1000e18
3. Alice calls `score(alice, id, 100)` (she is the arbiter)
   - value=100 >= threshold=50 → PASS
   - fee = 1000e18 * 1000 / 10_000 = 100e18
   - beneficiaryAmount = 1000e18 - 100e18 = 900e18
   - `balances[alice] += 900e18` (as beneficiary)
   - `balances[alice] += 100e18` (as operator, fee > 0)
   - Total: `balances[alice] = 1000e18`
4. Alice calls `withdraw()` — receives 1000e18 tokens

[TRACE: alice = all roles → deposit 1000e18 → score pass → balances[alice] = 900e18 + 100e18 = 1000e18 → withdraw 1000e18]

**Accounting conservation check:**
- Tokens in: 1000e18 (deposit)
- Tokens credited: 900e18 (beneficiary) + 100e18 (operator) = 1000e18
- Tokens out: 1000e18 (withdraw)
- Net: 0 change. **Conservation holds exactly.**

**Is this exploitable?**
- Alice deposited her own tokens and retrieved them — net economic effect = 0
- She could have just not deposited in the first place
- The fee splitting is irrelevant when the same address receives both portions
- No third-party is harmed unless Alice was supposed to be a neutral arbiter for someone else's deal
- [VARIATION: alice=all-roles → feeBps=0 or feeBps=5000 → balances[alice] = 1000e18 in all cases → same outcome]

**Third-party harm scenario:**
- This configuration IS harmful when Alice is supposed to be someone else's arbiter
- But Alice is chosen as arbiter BY the depositor — if Alice is the depositor, she chose herself
- U-5 (RE-3) already covers the case where Alice creates a deal designating herself as arbiter for another party's funds (this contract doesn't support that — each depositor creates deals for their own funds)
- Actually: can Alice create a deal where BOB is the depositor but Alice is the arbiter? No — `deals[msg.sender][id]` — deposits are always under the depositor's address

**Key insight:** The depositor always controls who the arbiter is. A combined all-roles scenario only affects Alice's own funds. No third-party extraction is possible because each depositor's deals are keyed under their own address.

### Verdict
- [x] REFUTED: Depositor=arbiter=beneficiary=operator creates no exploitable state. The accounting conservation holds exactly (1000e18 in → 1000e18 credited → 1000e18 out). The only observable effect is a self-referential deal with zero economic consequence. No third-party funds are affected.

---

## Target 6: Zero-Fee Path Consistency — feeBps=0 with operator=address(0)
**Source Finding(s)**: depth investigation target #6 from assignment prompt
**Breadth Claim**: feeBps=0 → operator=address(0), no registration check. In score(): fee=0, beneficiaryAmount=total. `if (fee > 0)` skips operator credit. Correct?

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| feeBps=0 operator check | `if (feeBps > 0)` → operator validation | L95-98 |
| fee computation | `fee = total * feeBps / 10_000` | L129 |
| fee credit gate | `if (fee > 0)` | L132 |
| balances[address(0)] | address(0) balance increment | L133 potential |

### Concrete Analysis

**With feeBps=0:**
- L95: `if (feeBps > 0)` → false → operator can be address(0), no registration check
- Deposit stores `d.operator = address(0)`, `d.feeBps = 0`
- Score call: `fee = total * 0 / 10_000 = 0`
- `if (fee > 0)` → false → `balances[address(0)] += fee` is SKIPPED entirely
- beneficiaryAmount = total - 0 = total
- `balances[d.beneficiary] += total`
- [TRACE: feeBps=0 → fee=0 → if(fee>0) false → balances[address(0)] NOT touched → beneficiary gets full amount]

**Is there a path where address(0) balance is accidentally credited?**
- Only if `fee > 0` AND `d.operator == address(0)` simultaneously
- `fee > 0` requires `feeBps > 0` AND `total > 0`
- `feeBps > 0` requires operator validation at deposit (L95-98)
- If `feeBps > 0`, then `operator == address(0)` reverts at deposit (L96: `if (operator == address(0)) revert InvalidOperator()`)
- Therefore: `fee > 0` AND `operator == address(0)` is IMPOSSIBLE to achieve in a valid deposit
- [TRACE: feeBps>0 → deposit checks operator != address(0) → operator is valid address; feeBps=0 → fee always 0 → if(fee>0) never executes with address(0) operator]

**Invariant confirmed:**
- `balances[address(0)]` can never be incremented by normal protocol operation
- The gate `if (fee > 0)` combined with the deposit validation `if (feeBps > 0) { if (operator == address(0)) revert }` creates a complete protective barrier
- [BOUNDARY: feeBps=1 with operator=valid_address → fee can be 0 due to small amount (Target 1 analysis) → if(fee>0) skips → no credit to valid operator either]

### Verdict
- [x] REFUTED: The zero-fee path is internally consistent. `balances[address(0)]` cannot be credited under any valid deposit configuration. The deposit-time validation gates ensure that whenever `fee > 0` could compute, a valid non-zero operator address is stored. The `if (fee > 0)` gate then handles the case where the fee rounds to 0 for small amounts (covered in Target 1).

---

## Target 7: DealExists Sentinel — Interaction Between d.amount and d.settled
**Source Finding(s)**: semantic_invariants.md CLUSTER_GAP, SYNC_GAP-1 and SYNC_GAP-2
**Breadth Claim**: The dual sentinel (d.amount != 0 || d.settled) — can any state machine transition bypass it?

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| DealExists check | `d.amount != 0 \|\| d.settled` → revert | L101 |
| score settled write | `d.settled = true` | L125 |
| refund settled write | `d.settled = true` | L149 |
| amount cleared | NEVER | no code path |
| MissingDeal check | `d.amount == 0` | L120, L145 |

### State Machine Analysis

**Four possible (amount, settled) states:**
| amount | settled | Meaning | Reachable? |
|--------|---------|---------|------------|
| 0 | false | Default/empty slot | YES (uninitialized) |
| >0 | false | Active deal | YES (after deposit, before score/refund) |
| >0 | true | Settled deal | YES (after score or refund) |
| 0 | true | Invalid state | NO (settled is only set to true after reading amount in score/refund, which requires amount>0 via MissingDeal check) |

**Can (0, true) state be reached?**
- score() L120: `if (d.amount == 0) revert MissingDeal()` — cannot settle a zero-amount deal
- refund() L145: `if (d.amount == 0) revert MissingDeal()` — cannot refund a zero-amount deal
- No function writes `d.settled = true` without first verifying `d.amount != 0`
- [TRACE: any settlement path → MissingDeal check → d.amount must be > 0 → settled=true written → state (>0, true)]

**DealExists check completeness:**
- New deposit attempt on slot (0, false): `0 != 0 || false` → false → deposit proceeds
- New deposit attempt on slot (>0, false): `>0 != 0 || false` → true → revert DealExists (correct: active deal)
- New deposit attempt on slot (>0, true): `>0 != 0 || true` → true → revert DealExists (correct: settled deal)
- New deposit attempt on slot (0, true): IMPOSSIBLE state as shown above
- [BOUNDARY: all reachable states tested → DealExists check correct for all]

**AlreadySettled check in score/refund:**
- score() L121: `if (d.settled) revert AlreadySettled()` — prevents double-scoring
- refund() L146: `if (d.settled) revert AlreadySettled()` — prevents double-refund
- Since settled is set FIRST before balance credits (L125/L149 before L131/L151), no reentrancy via score/refund can double-credit
- [TRACE: score() → d.settled=true (L125) → balance credits (L131-138) → reentrant score() call → L121 AlreadySettled → revert]

**Potential scenario: Can settled be reset to false?**
- No function in the contract writes `d.settled = false` after construction
- `deposit()` initializes a new slot (implicitly false via default); it cannot overwrite a settled slot due to DealExists check
- The `d.settled` field is a set-only flag — once true, immutable within the protocol
- [BOUNDARY: no code path resets settled → dual-sentinel permanently blocks re-use]

### Verdict
- [x] REFUTED: The dual sentinel is correctly implemented. No state machine bypass is possible. The (0, true) invalid state is unreachable. The DealExists check covers all reachable states correctly. The settled flag is effectively immutable once set.

---

## Target 8: First Depositor Cascade — Insolvency Impact Distribution (U-1 concrete numbers)
**Source Finding(s)**: U-1 (TF-1), depth_candidates.md edge case: "first depositor vs last depositor scenario with concrete numbers"
**Breadth Claim**: Does fee-on-transfer insolvency cascade to all depositors or only the last N?

### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| Fee-on-transfer mechanism | Contract credits amount, receives amount - fee | L103, L109 |
| Internal accounting | d.amount = stated amount (not actual received) | L109 |
| Withdrawal | paymentToken.transfer(msg.sender, balances[msg.sender]) | L161 |

### Concrete Cascade Calculation

**Setup: 1% fee-on-transfer token, 3 depositors**
- Alice deposits 1000 tokens: contract receives 990, credits balances[...] will eventually = 1000
- Bob deposits 500 tokens: contract receives 495, credits eventual = 500
- Charlie deposits 200 tokens: contract receives 198, credits eventual = 200

**Total actual holdings: 990 + 495 + 198 = 1683 tokens**
**Total credited in balances (after settlement): 1000 + 500 + 200 = 1700 tokens**
**Deficit: 17 tokens**

**Who bears the loss?**
- The deficit is proportional to deposit order; the LAST withdrawer takes the residual loss
- If Alice, Bob, Charlie each call withdraw() in order:
  - Alice withdraws 1000 → contract had 1683, now has 683. Transfer of 1000 FAILS (only 683 available).
  - Actual: the FIRST withdrawer to demand more than remaining balance causes the failure

**More precisely:**
- If Alice withdraws first: transfer 1000 → contract balance 1683 - 1000 = 683 → succeeds
- Bob withdraws: transfer 500 → 683 - 500 = 183 → succeeds
- Charlie withdraws: transfer 200 → 183 < 200 → FAILS (revert TokenTransferFailed)
- Charlie's funds are permanently stuck

**Cascade pattern:**
- With 1% fee: last withdrawer absorbs the deficit
- If 100 deposits of 1000 each: 100,000 credited, 99,000 received → 1,000 deficit
- Last withdrawer(s) absorbing 1% × total deposited
- [BOUNDARY: fee-on-transfer → last-in-first-out withdrawal pattern → last users locked out proportional to total fee percentage × total deposited]

**Earliest victim determination:**
- With n depositors each depositing 1000 tokens and 1% FoT:
  - Contract receives 990n tokens
  - Total credited: 1000n tokens
  - Available for withdrawal: 990n
  - First 990 withdrawers of 1000 each succeed (using 990,000)
  - Wait: each gets 1000, so 990 can fully withdraw → the LAST 1% of depositors (by value) lose all funds
  - More precisely: only 99% of total deposited value is withdrawable; the last ~1% of users by withdrawal order lose everything
- [VARIATION: 1% FoT, 100 equal depositors → 99 can withdraw fully, 1 (the last) reverts with nothing]

[TRACE: deposit() → transferFrom pulls amount-fee → d.amount = stated amount → score() → balances += stated amount → withdraw() → transfer fails for last user when actual balance < stated balances]

### Verdict
- [x] CONFIRMED (extends U-1): The fee-on-transfer cascade affects the LAST withdrawers, not the first. The first 99% (by value) of withdrawers fully succeed; the last ~1% (proportional to fee rate) fail with a revert. This confirms and quantifies U-1. The "last mover" pattern means the deficit is concentrated rather than distributed — making the impact severe for the last user(s) rather than distributed as small losses to all.

---

## Finding Index

| ID | Severity | Location | Title | Source Breadth Finding | Verdict |
|----|----------|----------|-------|------------------------|---------|
| DEPTH-EC-1 | Informational | L129-134 | Fee Rounding Truncation Consistently Favors Beneficiary; Operator Earns Zero on Small Amounts | U-1 (TF-1), Target 1 | REFINED |
| DEPTH-EC-2 | Informational | L123, L147 | Deadline Boundary Logic Is Sound — score() and refund() Are Complementary With No Gap or Overlap | attack_surface.md deadline, Target 2 | REFUTED (no new issue) |
| DEPTH-EC-3 | Informational | L92, L123, L147 | uint32 Deadline Year-2106 Overflow Makes Future Scoring Permanently Impossible | Target 2 | CONFIRMED (Informational) |
| DEPTH-EC-4 | N/A | contract-level | Zero-State Return: No Residual Assets or Exchange Rate; No Return-to-Zero Vulnerability | Zero-state skill, Target 3 | REFUTED |
| DEPTH-EC-5 | Informational | L118, L128 | Score Values 101-255 Are Semantically Equivalent to 100; DealScored Event Emits Misleading Raw Value | U-14, Target 4 | CONFIRMED (Informational, extends U-14) |
| DEPTH-EC-6 | N/A | L79-115 | Combined Role Scenario (depositor=arbiter=beneficiary=operator) Creates No Exploitable State | U-5, RE-6, Target 5 | REFUTED |
| DEPTH-EC-7 | N/A | L95-98, L129, L132 | Zero-Fee Path Consistent: balances[address(0)] Cannot Be Credited | Target 6 | REFUTED |
| DEPTH-EC-8 | N/A | L101 | Dual Sentinel (d.amount != 0 \|\| d.settled) Correctly Blocks All State Machine Bypass Attempts | SYNC_GAP-1, CLUSTER_GAP, Target 7 | REFUTED |
| DEPTH-EC-9 | Medium | L103, L109, L161 | Fee-on-Transfer Cascade: Last ~1% of Withdrawers (by value) Permanently Locked Out | U-1 (TF-1), Target 8 | CONFIRMED (quantifies U-1) |

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| DEPTH-EC-1 | L129-134 | Integer division truncation in fee calc | REFINED | Informational | None (always present) | BALANCE (operator shortchanged on small amounts) |
| DEPTH-EC-3 | L92, L147 | uint32 deadline, year 2106 overflow | CONFIRMED | Informational | TIMING (year 2106) | TIMING (all scoring blocked) |
| DEPTH-EC-5 | L118, L128 | uint8 score value not normalized before event | CONFIRMED | Informational | ACCESS (arbiter submits > 100) | EXTERNAL (misleading event data) |
| DEPTH-EC-9 | L103, L109, L161 | FoT token + last-mover deficit concentration | CONFIRMED | Medium (extends U-1) | EXTERNAL (FoT token) | BALANCE (last withdrawers locked) |

---

## Devil's Advocate Summary

**What would make each refuted finding exploitable?**

1. **Fee rounding (DEPTH-EC-1 REFINED)**: Exploitable if an operator relied on earning fees from small-denomination deals and the depositor intentionally kept amounts below the fee threshold. Not a protocol attack but an operator-griefing pattern. Mitigation: operators should screen deal sizes before accepting registration.

2. **Zero-state return (REFUTED)**: Would be exploitable if the protocol had share-based pricing with a `totalSupply` denominator. Since it uses fixed-amount deals, no return-to-zero vulnerability exists.

3. **Combined roles (REFUTED)**: Would be exploitable if a cross-depositor role assignment were possible (Alice as arbiter for Bob's funds while being the beneficiary). The deal storage (`deals[msg.sender][id]`) prevents cross-depositor role manipulation.

4. **Zero-fee path (REFUTED)**: Would be exploitable if a separate code path could set `d.feeBps > 0` while keeping `d.operator = address(0)`. No such path exists.

5. **Dual sentinel (REFUTED)**: Would be exploitable if `d.settled` could be reset or if `d.amount` could be set to 0 while settled=false. No such operation exists in the contract.

**Enabler search**: Searched findings_inventory.md for findings that create missing preconditions for the refuted findings. No existing finding creates the conditions needed to make DEPTH-EC-2, EC-4, EC-6, EC-7, or EC-8 exploitable.
