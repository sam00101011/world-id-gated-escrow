# DEPTH ANALYSIS: Edge Cases

## DEPTH ANALYSIS: Edge Cases & Boundaries

---

### Target 1: Fee Truncation Boundary Analysis (FI-9)
**Source Finding(s)**: FI-9 (CS-6)
**Breadth Claim**: Integer division in `total * feeBps / 10_000` truncates fee to zero for small deal amounts.

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| feeBps range | 1 - 5000 | L94 |
| amount type | uint96 (min 1) | L14, L89 |
| FEE_DIVISOR | 10_000 | L129 |

#### Concrete Calculations

Fee formula: `fee = total * feeBps / 10_000` (L129)

**Minimum feeBps = 1:**
- fee > 0 requires: `total * 1 >= 10_000`, i.e., `total >= 10_000`
- For 18-decimal tokens: 10_000 wei = 0.00000000000001 tokens (negligible)
- For 6-decimal tokens (USDC): 10_000 = 0.01 USDC
- For amount = 9_999 and feeBps = 1: fee = 9_999 / 10_000 = 0. Beneficiary gets 9_999, operator gets 0.
- For amount = 10_000 and feeBps = 1: fee = 10_000 / 10_000 = 1. Operator gets 1 wei.

**Maximum feeBps = 5000:**
- fee > 0 requires: `total * 5000 >= 10_000`, i.e., `total >= 2`
- For amount = 1 and feeBps = 5000: fee = 5_000 / 10_000 = 0. Beneficiary gets full 1 wei.
- For amount = 2 and feeBps = 5000: fee = 10_000 / 10_000 = 1. Operator gets 1 wei.

**General threshold formula**: fee > 0 when `amount >= ceil(10_000 / feeBps)`

| feeBps | Min amount for fee > 0 | In 18-dec tokens |
|--------|------------------------|------------------|
| 1 | 10,000 | ~0.00000000000001 |
| 10 | 1,000 | ~0.000000000000001 |
| 100 | 100 | ~0.0000000000000001 |
| 500 | 20 | negligible |
| 1000 | 10 | negligible |
| 5000 | 2 | negligible |

**Maximum rounding loss per deal**: At most 1 wei (since `beneficiaryAmount = total - fee`, the rounding remainder always stays with the beneficiary, not lost).

[BOUNDARY: amount=1, feeBps=5000 -> fee=0, beneficiary gets all]
[BOUNDARY: amount=9999, feeBps=1 -> fee=0, operator gets nothing]
[VARIATION: feeBps 1->5000, min amount for fee>0 drops from 10000 to 2]

**Devil's Advocate - What would make this exploitable?**
Could a depositor intentionally set feeBps > 0 with tiny amounts to use the operator service without paying? Yes - but the depositor chooses both the amount and the feeBps. The operator has no obligation to perform work per-deal; they passively receive fees. The depositor is harming their own operator, not extracting value from the protocol. The operator accepted registration knowing deals could be small.

**Chain Check**: No finding in findings_inventory.md creates a precondition that amplifies this. FI-2 (FoT) could reduce the actual amount further, but FoT + fee truncation together just means even less goes to operator -- same direction, no escalation.

#### Verdict
- [x] REFINED: Fee truncation is real and confirmed with concrete values. For 18-decimal tokens, the practical impact is negligible (sub-dust amounts). For 6-decimal tokens (USDC), deposits under 0.01 USDC with feeBps=1 would truncate fee to zero. This is standard integer division behavior with no protocol-level impact since: (1) the rounding remainder stays with beneficiary (no value leak), (2) the operator has no on-chain expectation of minimum fee, and (3) the depositor controls both parameters. Severity remains Informational.

---

### Target 2: uint96 Amount Overflow/Truncation for High-Supply Tokens
**Source Finding(s)**: Constraint variables analysis, attack_surface.md item 7
**Breadth Claim**: uint96 max = 79,228,162,514,264,337,593,543,950,335 (~7.9e28). Tokens with very high supply or high decimals could exceed this.

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| amount type | uint96 | L14 |
| uint96 max | 2^96 - 1 = 79,228,162,514,264,337,593,543,950,335 | Type constraint |

#### Concrete Calculations

**18-decimal tokens (standard):**
- Max amount: 79,228,162,514.264337593543950335 tokens (~79.2 billion)
- USDT total supply: ~83 billion (as of 2024) -- this EXCEEDS uint96 at 18 decimals
- However, USDT uses 6 decimals: max = 79,228,162,514,264,337.593543 USDT (~79 quadrillion) -- no issue
- DAI/WETH at 18 decimals: 79.2 billion tokens fits all realistic amounts

**Tokens with 24+ decimals:**
- YAM (24 decimals): max amount in human units = 79,228,162,514,264,337,593,543.950335 (still very large)
- Theoretical 27-decimal token: max = 79,228,162,514.264 tokens -- could be a constraint

**High-supply 18-decimal tokens:**
- SHIB total supply: ~589 trillion tokens -- a single deal cannot hold >79.2B tokens, but 79.2B SHIB is worth very little
- If a depositor tries to pass amount > uint96 max, Solidity 0.8.28 will revert at the callsite since the parameter is typed as uint96 -- the caller cannot pass a value exceeding this type. No silent truncation occurs.

[BOUNDARY: amount=type(uint96).max -> accepted, no overflow in fee calc since fee = uint256(amount) * feeBps / 10000, all intermediate math in uint256]
[TRACE: deposit(amount=type(uint96).max, feeBps=5000) -> fee = 79228162514264337593543950335 * 5000 / 10000 = 39614081257132168796771975167, beneficiaryAmount = 39614081257132168796771975168 -- no overflow since uint256 handles this]

**Devil's Advocate - What would make this exploitable?**
If the fee calculation at L129 overflowed, but it cannot: `uint256(d.amount)` at L126 casts to uint256 before multiplication. `total * feeBps` where total = uint96.max and feeBps = 5000 gives ~3.96e32, well within uint256 range (max ~1.15e77).

#### Verdict
- [x] REFINED: The uint96 type constraint is real but not exploitable. Solidity 0.8.28 type safety prevents silent truncation at the call boundary. All arithmetic at L126-L130 operates in uint256, preventing overflow. The practical limit of ~79.2 billion tokens at 18 decimals is sufficient for all mainstream tokens. Severity: Informational at most (design observation, not a vulnerability).

---

### Target 3: Deadline Boundary Race Condition (FI-14)
**Source Finding(s)**: FI-14 (CS-8), attack_surface.md item 4
**Breadth Claim**: At `block.timestamp == deadline`, score() passes (L123: `block.timestamp > d.deadline` is false) but refund() reverts (L147: `block.timestamp <= d.deadline` is true). One-block asymmetry.

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| score() deadline check | `block.timestamp > d.deadline` | L123 |
| refund() deadline check | `block.timestamp <= d.deadline` | L147 |
| deadline type | uint32 | L15 |

#### Concrete Calculations

Let deadline = T.

**At block.timestamp = T - 1:**
- score(): `T-1 > T` = false -> passes check, scoring allowed
- refund(): `T-1 <= T` = true -> reverts DeadlineNotPassed

**At block.timestamp = T (exact boundary):**
- score(): `T > T` = false -> passes check, scoring allowed
- refund(): `T <= T` = true -> reverts DeadlineNotPassed
- Result: ONLY scoring is possible. Refund is blocked. Arbiter has the last chance to score.

**At block.timestamp = T + 1:**
- score(): `T+1 > T` = true -> reverts DeadlinePassed
- refund(): `T+1 <= T` = false -> passes check, refund allowed
- Result: ONLY refund is possible.

[BOUNDARY: block.timestamp = deadline -> score allowed, refund blocked]
[BOUNDARY: block.timestamp = deadline + 1 -> score blocked, refund allowed]
[TRACE: At exact deadline, arbiter can still call score() -> d.settled=true -> refund() later reverts with AlreadySettled, not DeadlineNotPassed]

**Analysis**: The boundary is deterministic and covers all cases:
- `timestamp <= deadline`: score window (arbiter can act)
- `timestamp > deadline`: refund window (depositor can act)
- No gap exists where neither function works
- No overlap exists where both functions work simultaneously
- The settled flag prevents double-settlement in all cases

**Devil's Advocate - What would make this exploitable?**
A front-running scenario: at exact deadline block, arbiter submits score() and depositor submits refund(). Since `timestamp == deadline`, score() will succeed and refund() will revert. The arbiter has priority by protocol design (they get the full deadline window inclusive). This is a DESIGN CHOICE, not a bug. The depositor accepted the deadline when creating the deal.

However: could an arbiter deliberately wait until the last second to score, denying the depositor the option to see the score and react? No -- the depositor cannot "react" regardless; the deal is binary (pass/fail) with no appeal mechanism. Waiting until the deadline boundary gives the depositor less TIME to withdraw after scoring, but since `withdraw()` has no deadline constraint, this is irrelevant.

**Chain Check**: FI-11 (no early cancel) means the depositor is locked until deadline regardless. This is the same design surface -- the arbiter always has priority within the deadline window.

#### Verdict
- [x] REFUTED: The boundary behavior is deterministic, gap-free, and overlap-free. At `block.timestamp == deadline`, the arbiter can score but the depositor cannot refund -- this is consistent with the protocol's design that the arbiter has the full deadline window (inclusive) to act. No value extraction, no race condition, no denial of service. The `settled` flag prevents any double-settlement. Evidence: [CODE] at L123 and L147 -- complementary conditions with no gap. Severity remains Informational (design observation only).

---

### Target 4: Deal Slot Reuse After Settlement (Settled Deal with Non-Zero Amount)
**Source Finding(s)**: Semantic invariants SYNC_GAP, attack_surface.md item 6
**Breadth Claim**: After settlement, `d.amount` retains its non-zero value while `d.settled = true`. The existence check `d.amount != 0 || d.settled` prevents reuse, but stale `d.amount` could be misleading.

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| DealExists check | `d.amount != 0 \|\| d.settled` | L101 |
| settled write (score) | `d.settled = true` | L125 |
| settled write (refund) | `d.settled = true` | L149 |
| amount NOT zeroed | -- | L125-L139, L149-L153 |

#### Concrete Calculations

**Initial state (no deal):** `d.amount = 0, d.settled = false`
- DealExists check: `0 != 0 || false` = false -> deposit allowed

**After deposit:** `d.amount = X > 0, d.settled = false`
- DealExists check: `X != 0 || false` = true -> deposit reverts (correct)

**After score/refund:** `d.amount = X > 0, d.settled = true`
- DealExists check: `X != 0 || true` = true -> deposit reverts (correct, prevents reuse)

[BOUNDARY: d.amount=0, d.settled=false -> only state allowing deposit]
[TRACE: deposit -> score -> attempt re-deposit with same (depositor, id) -> DealExists revert at L101 because d.amount still non-zero AND d.settled is true]

**Devil's Advocate - What would make this exploitable?**
1. If a future upgrade added a `clearDeal()` function that zeroed `d.amount` but not `d.settled`, the slot could NOT be reused (settled=true blocks it). Safe.
2. If a future upgrade zeroed `d.settled` but not `d.amount`, the slot could NOT be reused (amount!=0 blocks it). Safe.
3. If BOTH were zeroed, the slot COULD be reused -- but this would be intentional.
4. An off-chain indexer reading `d.amount` without checking `d.settled` would show the deal as "active" -- this is a data quality concern, not a security issue.

**Chain Check**: No finding enables zeroing either field independently. No admin function exists.

#### Verdict
- [x] REFUTED: The double-guard (`d.amount != 0 || d.settled`) is robust against both independent and simultaneous state reads. The stale `d.amount` cannot be exploited in the current codebase. The DealExists check at L101 prevents slot reuse under all combinations of the two fields. Evidence: [CODE] L101 -- both conditions independently prevent reuse. Off-chain data quality is an Informational-level concern already captured by semantic invariants. No severity change needed.

---

### Target 5: Score Value Range -- Scores 101-255 Always Pass Threshold
**Source Finding(s)**: FI-13 (AC-9), constraint_variables.md
**Breadth Claim**: score() accepts uint8 value (0-255) but threshold is bounded 1-100. Values 101-255 always pass.

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| threshold range | 1-100 | L93 |
| score value type | uint8 (0-255) | L118 |
| comparison | `value >= d.threshold` | L128 |

#### Concrete Calculations

**Threshold = 100 (maximum), score = 101:**
- `101 >= 100` = true -> pass branch -> beneficiary gets funds
- Functionally identical to score = 100

**Threshold = 1 (minimum), score = 0:**
- `0 >= 1` = false -> fail branch -> depositor gets refund
- Score of 0 always fails any valid threshold

**Threshold = 1, score = 1:**
- `1 >= 1` = true -> pass branch

[BOUNDARY: threshold=100, score=100 -> passes (boundary exact match)]
[BOUNDARY: threshold=100, score=99 -> fails (off-by-one below)]
[VARIATION: score values 100, 101, 200, 255 all produce identical outcome for any valid threshold]

**Devil's Advocate - What would make this exploitable?**
If scores 101-255 had DIFFERENT semantic meaning that the contract ignored, the arbiter could communicate information to off-chain systems while the contract treats them identically. But the contract emits `value` in the DealScored event (L135), so the exact score IS visible on-chain. An off-chain system might interpret score=200 differently than score=100 even though the on-chain effect is identical. This is a semantic concern, not a security vulnerability.

Could the arbiter use values >100 to signal something malicious? No -- the on-chain effect is identical regardless of which value >= threshold is used.

**Chain Check**: FI-10 (arbiter unconstrained power) covers the broader concern of arbiter controlling fund routing. This is a sub-case of that finding.

#### Verdict
- [x] REFUTED: Scores 101-255 produce identical on-chain outcomes to any score >= threshold. No value extraction, no different state transitions, no exploitable behavior. The emitted event contains the actual score value for off-chain consumers. This is a cosmetic/semantic concern with zero security impact. Evidence: [CODE] L128 -- the `>=` comparison treats all above-threshold values identically. Severity remains Informational.

---

### Target 6: Zero-State and Return-to-Zero Analysis (Contract-Level)
**Source Finding(s)**: ZERO_STATE_RETURN skill methodology, semantic_invariants.md
**Breadth Claim**: N/A (proactive depth analysis per ZERO_STATE_RETURN skill)

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| balances mapping | uint256 | L24 |
| paymentToken | immutable IERC20 | L21 |
| deals mapping | nested mapping | L23 |

#### Concrete Calculations

**This contract is NOT a share-based/pool-based protocol.** There is no totalSupply, no exchange rate, no first-depositor attack surface. Each deal is independent with its own depositor-selected parameters.

**Zero-state analysis:**
- Initial state: balances[all] = 0, no deals exist, paymentToken.balanceOf(contract) = 0
- After all deals settled and all balances withdrawn: balances[all] = 0, paymentToken.balanceOf(contract) should = 0
- Can anyone create a new deal? Yes, deposit() has no dependency on any global state beyond the per-deal slot check

**Return-to-zero residual check:**
- Accrued rewards: NONE (no reward mechanism)
- Protocol fees: NONE (fees are distributed at settlement time into balances, then withdrawn)
- Dust balances: Possible -- if fee truncation occurs, no dust is "lost" (remainder stays with beneficiary)
- Pending operations: Unsettled deals remain in the mapping but their tokens are in the contract. This is by design.

**Residual asset scenario:**
1. Depositor creates deal for 100 tokens
2. Arbiter scores above threshold, feeBps=100 (1%)
3. fee = 100 * 100 / 10000 = 1 token to operator, 99 to beneficiary
4. Both withdraw. balances[both] = 0, contract holds 0 tokens
5. Sum check: 99 + 1 = 100 = original deposit. No dust leak.

**With fee truncation:**
1. Depositor creates deal for 99 tokens, feeBps=100
2. fee = 99 * 100 / 10000 = 0 (truncated)
3. beneficiaryAmount = 99 - 0 = 99 to beneficiary, 0 to operator
4. Beneficiary withdraws 99. Contract holds 0. No residual.

[TRACE: deposit(100) -> score(pass, feeBps=100) -> beneficiary gets 99, operator gets 1 -> both withdraw -> contract balance = 0, no residual]
[BOUNDARY: all deals settled + all balances withdrawn -> contract token balance should be 0 (no trapped dust from rounding)]

**Unsolicited transfer residual:** If someone sends tokens directly to the contract, those tokens are permanently trapped (FI-7). This creates a permanent positive residual in `paymentToken.balanceOf(contract)` that exceeds `sum(balances[all])`. This is already captured by FI-7.

**Devil's Advocate - What would make this exploitable?**
If the contract had any function that relied on `paymentToken.balanceOf(address(this))` vs `sum(balances)`, the discrepancy from unsolicited transfers could be exploited. But the contract NEVER reads `balanceOf(address(this))` -- all accounting is through the internal `balances` mapping. No extraction path exists.

#### Verdict
- [x] REFUTED: This contract has no share/pool mechanism, no exchange rates, no first-depositor vulnerability surface. The return-to-zero state is clean: all deal amounts are fully distributed at settlement (no rounding dust lost to the contract), and all balances can be fully withdrawn. The only residual scenario (unsolicited transfers) is already captured by FI-7 and has no exploitation path. Evidence: [CODE] L126-L139 -- `beneficiaryAmount = total - fee` ensures exact conservation of tokens within each deal.

---

### Target 7: Operator address(0) with feeBps=0 Edge Case
**Source Finding(s)**: constraint_variables.md, semantic_invariants.md observation 4
**Breadth Claim**: When feeBps=0, operator can be address(0). Does score() handle this correctly?

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| feeBps=0 allows operator=address(0) | L95-L98 | deposit() |
| fee calculation | `fee = total * 0 / 10000 = 0` | L129 |
| fee>0 guard | `if (fee > 0)` | L132 |

#### Concrete Calculations

**Deposit with feeBps=0, operator=address(0):**
- L95: `feeBps > 0` = false -> skip operator checks -> address(0) accepted
- Deal stored with d.operator = address(0), d.feeBps = 0

**Score with value >= threshold (pass branch):**
- L126: total = uint256(d.amount)
- L129: fee = total * 0 / 10000 = 0
- L130: beneficiaryAmount = total - 0 = total
- L131: balances[d.beneficiary] += total
- L132: `if (0 > 0)` = false -> skip `balances[address(0)] += 0`
- Result: ALL tokens go to beneficiary. address(0) is never credited.

[BOUNDARY: feeBps=0, operator=address(0) -> fee=0, guard at L132 prevents crediting address(0)]
[TRACE: deposit(feeBps=0, operator=0x0) -> score(pass) -> beneficiary gets 100%, operator line skipped -> withdraw by beneficiary succeeds]

**What if feeBps=0 but operator is a real address?**
- deposit() allows this (the check at L95-98 only fires when feeBps > 0)
- score() still computes fee = 0, skips the operator credit at L132
- Result: operator address is stored but never receives anything. Harmless.

**What if feeBps > 0 but fee truncates to 0 (Target 1)?**
- L129: fee = 0 (truncation)
- L132: `if (0 > 0)` = false -> operator NOT credited
- Result: same as feeBps=0. Operator gets nothing due to truncation.

[VARIATION: feeBps=0 vs feeBps=1 with tiny amount -> both result in fee=0, operator gets nothing in both cases]

**Devil's Advocate - What would make this exploitable?**
If the `fee > 0` guard at L132 were removed, `balances[address(0)] += 0` would execute -- this is a no-op (adding 0). Even without the guard, no tokens go to address(0). If fee somehow became non-zero with operator=address(0), tokens would be credited to address(0) -- but fee can only be non-zero when feeBps > 0, and feeBps > 0 enforces operator != address(0) at deposit time. The constraints are coherent.

#### Verdict
- [x] REFUTED: The feeBps=0/operator=address(0) path is correctly handled. The `fee > 0` guard at L132 prevents any credit to address(0). Even without the guard, fee would be 0, making the credit a no-op. The constraint chain (feeBps>0 -> operator!=address(0)) ensures non-zero fees always have a valid operator. Evidence: [CODE] L95-98 (deposit guard) + L129-134 (score fee logic) -- constraints are coherent and complete.

---

### Target 8: Settled Deal Re-deposit Prevention Completeness
**Source Finding(s)**: Semantic invariants, L101
**Breadth Claim**: After settlement, can the same (depositor, id) pair ever be reused?

#### Real Constants
| Constant | Value | Source Line |
|----------|-------|-------------|
| DealExists check | `d.amount != 0 \|\| d.settled` | L101 |

#### Concrete Calculations

All possible states of (d.amount, d.settled) and whether deposit is blocked:

| d.amount | d.settled | DealExists? | deposit() result | How reached |
|----------|-----------|-------------|------------------|-------------|
| 0 | false | false | ALLOWED | Initial state (never deposited) |
| >0 | false | true | BLOCKED | Active deal (deposited, not settled) |
| >0 | true | true | BLOCKED | Settled deal (scored or refunded) |
| 0 | true | true | BLOCKED | Impossible in current code (no path zeros amount) |

[BOUNDARY: d.amount=0, d.settled=false -> only state allowing deposit]
[BOUNDARY: d.amount=0, d.settled=true -> would still block deposit due to `|| d.settled`]
[TRACE: No code path sets d.amount=0 after deposit, so row 4 is unreachable. But even if reached (via a hypothetical upgrade), deposit would still be blocked.]

The guard is complete: the `||` (OR) means EITHER condition independently blocks re-deposit.

#### Verdict
- [x] REFUTED: The DealExists guard at L101 is complete. The OR condition ensures that both `amount != 0` and `settled == true` independently prevent slot reuse. No reachable state allows re-deposit to an already-used slot. Evidence: [CODE] L101 -- exhaustive state table shows all non-initial states are blocked.

---

## Finding [DEPTH-EC-1]: Fee Truncation to Zero is Bounded and Non-Exploitable

**Verdict**: CONFIRMED (as Informational -- no severity change)
**Step Execution**: check1,2,3,5 | NA4(single-entity) | NA6,7(no role, no multi-step)
**Rules Applied**: [R4:NA(evidence clear)], [R5:NA(single entity)], [R6:NA(no role)], [R8:NA(single-step)], [R10:check(worst-state is feeBps=1, amount=9999 -> fee=0, operator gets nothing)], [R14:NA(no aggregate variables)]
**Depth Evidence**: [BOUNDARY:amount=1,feeBps=5000->fee=0], [BOUNDARY:amount=9999,feeBps=1->fee=0], [VARIATION:feeBps 1->5000, threshold drops from 10000 to 2]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L129
**Description**: The fee formula `total * feeBps / 10_000` truncates to zero when `total * feeBps < 10_000`. With real constants, the minimum amount for a non-zero fee is `ceil(10_000 / feeBps)`. At the minimum feeBps=1, amounts below 10,000 wei produce zero fee. At maximum feeBps=5000, only amount=1 produces zero fee. The rounding remainder (at most 1 wei) always stays with the beneficiary via `beneficiaryAmount = total - fee`, so no value is leaked from the system.
**Impact**: Operator receives zero fee despite non-zero feeBps for sub-threshold deal amounts. For 18-decimal tokens this threshold is negligible (sub-dust). For 6-decimal tokens with feeBps=1, deposits under 0.01 USDC truncate fee to zero. No protocol-level insolvency or value extraction. Depositor controls both parameters.
**Evidence**: L129: `uint256 fee = total * uint256(d.feeBps) / 10_000;`; L130: `uint256 beneficiaryAmount = total - fee;` -- exact conservation of tokens within each deal.

---

## Finding [DEPTH-EC-2]: uint96 Amount Type Limits Maximum Deal Size -- No Overflow Risk

**Verdict**: CONFIRMED (as Informational -- design observation)
**Step Execution**: check1,2,3 | NA4,5,6,7
**Rules Applied**: [R4:NA], [R5:NA], [R6:NA], [R8:NA], [R10:check]
**Depth Evidence**: [BOUNDARY:amount=type(uint96).max->fee calc in uint256 safe], [TRACE:deposit(max_uint96)->score()->no overflow in L126-L130]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L14, L126-L130
**Description**: The `amount` field is uint96 (max ~7.9e28). For 18-decimal tokens, this caps deals at ~79.2 billion tokens. Solidity 0.8.28 type safety prevents silent truncation -- attempting to pass a larger value reverts at the call boundary. All fee arithmetic at L126-L130 operates in uint256 after the cast at L126, preventing overflow. The max intermediate value `uint256(uint96.max) * 5000` = ~3.96e32, well within uint256 range.
**Impact**: Tokens with extreme supply (>79.2 billion at 18 decimals) cannot be deposited in a single deal exceeding this cap. This is a type-level design constraint, not a vulnerability. No known standard ERC20 token has legitimate single-holder balances exceeding this cap at 18 decimals.
**Evidence**: L14: `uint96 amount;`, L126: `uint256 total = uint256(d.amount);` -- safe widening cast. L129: `uint256 fee = total * uint256(d.feeBps) / 10_000;` -- all uint256 arithmetic.

---

## FINDING INDEX
| ID | Severity | Location | Title | Source |
|----|----------|----------|-------|--------|
| DEPTH-EC-1 | Informational | L129 | Fee Truncation to Zero is Bounded and Non-Exploitable | FI-9 (CS-6) |
| DEPTH-EC-2 | Informational | L14, L126-L130 | uint96 Amount Type Limits Maximum Deal Size -- No Overflow Risk | constraint_variables, attack_surface |

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| DEPTH-EC-1 | L129 | Integer division truncates fee to zero for sub-threshold amounts; remainder stays with beneficiary | CONFIRMED | Informational | -- | -- |
| DEPTH-EC-2 | L14, L126-L130 | uint96 caps deal amount at ~7.9e28; no overflow in uint256 fee arithmetic | CONFIRMED | Informational | -- | -- |

## Analysis Summary

### Targets Analyzed: 8

| Target | Topic | Verdict | Rationale |
|--------|-------|---------|-----------|
| 1 | Fee truncation boundary | REFINED (Informational) | Real constants show sub-dust impact for 18-dec tokens; exact conservation via total-fee split |
| 2 | uint96 overflow | REFINED (Informational) | Type safety prevents truncation; uint256 arithmetic prevents overflow |
| 3 | Deadline boundary race | REFUTED | Complementary conditions cover all timestamps with no gap or overlap |
| 4 | Deal slot reuse | REFUTED | Double-guard (amount OR settled) prevents all reuse paths |
| 5 | Score value range 101-255 | REFUTED | Identical on-chain outcome to any value >= threshold |
| 6 | Zero-state return | REFUTED | No pool/share mechanism; exact token conservation; no residual dust |
| 7 | operator=address(0) + feeBps=0 | REFUTED | Coherent constraint chain; fee>0 guard prevents address(0) credit |
| 8 | Settled deal re-deposit | REFUTED | OR-guard exhaustively blocks all non-initial states |
