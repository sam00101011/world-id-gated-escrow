# Semantic Gap Investigator — Findings
# Niche Agent: SGI (SEMANTIC_GAP_INVESTIGATOR)
# Flags: SYNC_GAP-1, SYNC_GAP-2, SYNC_GAP-3, CONDITIONAL writes, CLUSTER_GAP
# Date: 2026-03-27

---

## Finding [SGI-1]: Settled Deal Amount Never Zeroed — Off-Chain Double-Count Risk

**Verdict**: CONFIRMED (on-chain impact: Informational; off-chain accounting impact: Low)
**Step Execution**: ✓1,2,3,4,5 | ✗6(no semi-trusted role for this vector) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single variable)], [R6:✗(no role)], [R8:✗(single-step, no stored external state)], [R10:✓], [R11:✗(no external tokens)], [R13:✓], [R14:✗(no aggregate variable divergence exploitable on-chain)], [R15:✗(no flash-loan-accessible state)]
**Depth Evidence**: [TRACE:deposit(100)→score(pass)→d.amount=100,d.settled=true,balances[beneficiary]+=95,balances[op]+=5], [BOUNDARY:d.amount=type(uint96).max → post-settlement d.amount=type(uint96).max retained, no overflow since never used in arithmetic post-settlement], [VARIATION:feeBps=0 → fee=0, beneficiaryAmount=total, d.amount still non-zero after settlement; feeBps=5000 → fee=total/2, same retention pattern]
**Severity**: Informational (on-chain); Low (off-chain accounting consumers)
**Location**: `ThresholdGatedDrainERC20.sol:L109` (deposit write), `L125-L138` (score — no zero), `L149-L151` (refund — no zero)

**Description**:
When a deal is settled via `score()` or `refund()`, `d.settled` is set to `true` and the full `d.amount` is credited to the appropriate `balances` entry. However, `d.amount` is never zeroed — it retains its original value in storage after settlement.

On-chain, this is safe: the double-entry guard at L101 (`d.amount != 0 || d.settled`) blocks reuse, and the guards at L120 (`if (d.amount == 0) revert MissingDeal()`) and L121 (`if (d.settled) revert AlreadySettled()`) prevent re-scoring. After settlement, `d.amount` is never read again in any code path (score and refund both gate on `d.settled` first, L121/L146).

The risk is confined to off-chain systems:

1. Any indexer, subgraph, or analytics system that reads `d.amount` from contract storage (via `eth_getStorageAt`, event parsing, or The Graph) and naively treats it as "funds currently locked" will double-count settled deals. A deal for 1,000 USDC that has been scored will appear to hold 1,000 USDC even after the funds have moved to `balances`.

2. The aggregate invariant `sum(d.amount for all deals) == actual locked token balance` is FALSE after any settlement. The correct invariant is `sum(d.amount for all deals where !d.settled) + sum(balances) == paymentToken.balanceOf(address(this))`. Off-chain tooling must join on `d.settled` to compute the correct aggregate.

3. The `DealCreated`, `DealScored`, and `DealRefunded` events do not include a post-settlement `d.amount` field; the amount field in `DealScored` is `beneficiaryAmount` (not `total`). Off-chain systems reconstructing state purely from events can compute correct balances but must avoid reading `d.amount` from storage post-event.

**[TRACE]**: Concrete path: `deposit(id=X, amount=1000)` → `d.amount=1000, d.settled=false, balances unchanged` → `score(depositor, X, 90)` [passes threshold] → `d.settled=true, d.amount=1000 (unchanged), balances[beneficiary]+=950, balances[operator]+=50` → `balances[depositor]` is NOT credited → `paymentToken.balanceOf(contract)` decreases only on `withdraw()`. The `d.amount=1000` field remains forever.

**[BOUNDARY]**: At `d.amount = type(uint96).max` (≈ 7.9 × 10^28), the retained non-zero value is the largest possible. Any off-chain sum over all deals including this ID would overstate locked funds by `type(uint96).max` tokens. No on-chain overflow: `d.amount` is only used in arithmetic at `score()` line L126 (`uint256 total = uint256(d.amount)`) which executes BEFORE `d.settled=true` — once settled, `d.amount` is never used in arithmetic again.

**[VARIATION]**: Varying `feeBps` from 0 to 5000: in all cases, after `score()` completes, `d.amount` retains its original value and only `balances` changes. The retention is unconditional regardless of fee rate.

**Impact**:
- **On-chain**: None. Settlement protection is maintained by `d.settled` bool. No funds at risk.
- **Off-chain/integrations**: Any system that reads `d.amount` for aggregate accounting without filtering by `d.settled` will overstate locked protocol TVL. Downstream: incorrect TVL dashboards, incorrect liquidation triggers if `d.amount` is fed into a risk oracle, or incorrect accounting in a protocol that integrates with ThresholdGatedDrainERC20 and treats `d.amount` as "locked collateral."

**Evidence**:
```solidity
// L109: d.amount written at deposit
d.amount = amount;

// L120-L121: score() gating — correct
if (d.amount == 0) revert MissingDeal();
if (d.settled) revert AlreadySettled();

// L125-L139: d.amount read but NEVER written to 0
d.settled = true;
uint256 total = uint256(d.amount);  // read only
// ... balances credited ...
// d.amount still == original amount after function returns

// L149-L151: refund() — same pattern
d.settled = true;
uint96 amt = d.amount;  // read only
balances[msg.sender] += uint256(amt);
// d.amount still == original amount after function returns
```

**Recommendation**:
Gas-optimization reasoning is valid for not zeroing all 8 Deal fields on settlement. However, zeroing `d.amount` specifically costs one SSTORE (from non-zero to zero = 5,000 gas refund under EIP-3529, with a net cost reduction) and would eliminate the off-chain confusion. Consider:

```solidity
// In score() and refund(), after crediting balances:
d.amount = 0;  // explicitly mark as no longer holding locked funds
```

Alternatively, document the sentinel pattern explicitly in NatSpec so that integrators know to filter settled deals by `d.settled == true` before summing `d.amount`.

---

## Finding [SGI-2]: Settled Flag and Balance Credit Are Atomic — No Partial-Settlement Risk

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✓(multi-step: settled flag then balance write)], [R10:✓], [R11:✗(no external token interaction)]
**Depth Evidence**: [TRACE:score()→d.settled=true(L125)→balances+=total(L131 or L137)→single-tx atomicity guarantees both or neither], [BOUNDARY:balance write reverts on overflow(Solidity 0.8 checked arithmetic)→d.settled=true already set→funds locked], [VARIATION:if balance += overflows → revert unwinds ALL state including d.settled=true]

**Severity**: N/A — REFUTED
**Location**: `ThresholdGatedDrainERC20.sol:L125-L138`, `L149-L151`

**Description**:
SYNC_GAP-2 hypothesized that `d.settled` and `balances[addr]` could diverge if the settlement transaction partially executed — specifically, `d.settled=true` could be set while the balance credit silently failed.

**[TRACE]**: In Solidity 0.8+, all arithmetic is checked. The only failure mode for `balances[d.beneficiary] += beneficiaryAmount` is an integer overflow. If overflow occurs, the EVM reverts the entire transaction, including the `d.settled = true` write at L125. There is no "partial execution" in a single EVM transaction: all state changes are atomic — they either all apply (on success) or all revert (on any exception).

**[BOUNDARY]**: Testing the overflow boundary for `balances[addr]`:
- `balances[addr]` is `uint256`. Maximum value: `type(uint256).max` ≈ 1.16 × 10^77.
- `d.amount` is `uint96`. Maximum value: ≈ 7.9 × 10^28.
- For `balances[addr] += beneficiaryAmount` to overflow, the existing balance would need to exceed `type(uint256).max - type(uint96).max`. This requires an existing balance of `≈ 1.16 × 10^77 - 7.9 × 10^28 ≈ 1.16 × 10^77` — effectively requiring the address to already hold `type(uint256).max` worth of tokens, which is cosmologically impossible for any real ERC-20 token.
- Conclusion: Arithmetic overflow on `balances` is not a realistic failure mode.

**[VARIATION]**: The only theoretical code path where `d.settled=true` could be set while no balance was credited is if future code inserted a conditional balance write (e.g., `if (condition) { balances[addr] += amount; }`). In the current code, every execution of `score()` or `refund()` credits exactly `d.amount` total tokens to one or more addresses with no conditional that could skip the credit. The distribution branches at L128 (`if (value >= d.threshold)`) are exhaustive: pass → beneficiary + optional operator, fail → depositor. No execution path skips all credits.

### Precondition Analysis
**Missing Precondition**: A code path that sets `d.settled=true` without crediting balances would require either: (a) a conditional balance write that could be skipped, or (b) an external call that reverts but whose revert is caught (no try/catch in this contract), or (c) assembly-level manipulation.
**Precondition Type**: None — no such path exists in the current code.
**Why This Blocks**: EVM transaction atomicity and Solidity 0.8 checked arithmetic together ensure the settled flag and balance write are atomic.

**Future Risk Note**: The SYNC_GAP-2 concern is valid as a design guidance: if a future version adds a conditional balance write, the gap could open. The recommendation is to document the invariant `d.settled == true` ↔ `balances credited == d.amount` in NatSpec and add an invariant test covering this property.

---

## Finding [SGI-3]: Operator Deregistration After Deposit — Fee Still Routes to Deregistered Operator

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(operator is SEMI_TRUSTED)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity chain)], [R6:✓(SEMI_TRUSTED operator role analyzed bidirectionally)], [R8:✓(stored external state: registeredOperators snapshot at deposit; not re-checked at score)], [R10:✓], [R11:✗(no external token)], [R13:✓(behavior is by design — analyze impact anyway)]
**Depth Evidence**: [TRACE:deposit(feeBps=1000,operator=A)→registeredOperators[A]=true→A calls setOperatorRegistration(false)→registeredOperators[A]=false→arbiter calls score(pass)→balances[A]+=fee→A can withdraw fee], [BOUNDARY:feeBps=5000(max)→fee=d.amount/2→operator receives 50% of deal value despite being deregistered; depositor and beneficiary have no recourse], [VARIATION:operator deregisters before deposit vs. after deposit: before deposit → deposit() reverts at L97-98 (correct); after deposit → fee still routes to operator at score() (SYNC_GAP-3 confirmed)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L73-L76` (setOperatorRegistration), `L95-L98` (deposit check), `L132-L134` (score fee routing)

**Description**:
The `registeredOperators` mapping serves as a gatekeeping mechanism at deposit time (L95-L98): only registered operators can be embedded in deals with a non-zero fee. However, the registration status is a snapshot at deal creation — it is never re-verified at score time.

When an operator calls `setOperatorRegistration(false)` after being embedded in one or more live deals:

1. The operator is no longer registered for future deals (correct behavior).
2. The operator still receives fees from all existing live deals when those deals are scored.
3. The operator retains the ability to `withdraw()` those fees.

**[TRACE]**: Attack/design sequence:
- Block 1: Operator A calls `setOperatorRegistration(true)` → `registeredOperators[A] = true`.
- Block 2: Depositor creates a deal with `feeBps=1000, operator=A` → `deals[depositor][id].operator = A`.
- Block 3: Operator A calls `setOperatorRegistration(false)` → `registeredOperators[A] = false`.
- Block 4: Arbiter calls `score(depositor, id, 90)` [passes threshold] → `fee = total * 1000 / 10000 = total/10` → `balances[A] += fee`.
- Block 5: Operator A calls `withdraw()` → receives fee despite being deregistered.

At no point does `score()` check `registeredOperators[d.operator]`. The L132-L134 code (`if (fee > 0) { balances[d.operator] += fee; }`) only checks `fee > 0`, not operator registration status.

**[BOUNDARY]**: At `feeBps = 5000` (maximum allowed), the deregistered operator receives exactly 50% of the deal amount. For a deal with `amount = type(uint96).max` (≈ 7.9 × 10^28 tokens), the deregistered operator extracts ≈ 3.95 × 10^28 tokens. This is capped by the depositor's voluntary choice of feeBps — a depositor would not rationally set feeBps = 5000 with an untrusted operator unless contractually required.

**[VARIATION]**: Two scenarios compared:
- **Operator deregisters BEFORE deposit**: `deposit()` reverts at L97 (`!registeredOperators[operator]`). Funds never enter the contract. This path is correctly blocked.
- **Operator deregisters AFTER deposit**: No revert path. The deal's `d.operator` field is a permanent snapshot from creation. Score routes fee to the snapshot address regardless of current registration status.

**Bidirectional Role Analysis (R6)**:
- *Depositor perspective*: The depositor chose the operator at deposit time and embedded them at `feeBps > 0`. The depositor accepted this risk when creating the deal. The deregistration post-deposit does not harm the depositor directly (the fee was already committed).
- *Operator perspective*: An operator could deregister specifically to avoid accountability (e.g., no longer appearing in the "registered operators" list) while still collecting fees from existing deals. This is a low-impact form of reputational deception — they appear deregistered on-chain while still receiving fees.
- *Beneficiary perspective*: The beneficiary is unaffected. The beneficiary receives `total - fee` regardless of whether the operator is still registered.
- *Protocol perspective*: The mapping acts as a reputation signal at deposit time. Post-deregistration fee collection is not exploitable by an external attacker and was noted as informational by the breadth agent (U-9/RE-4).

**Impact**:
This matches existing finding U-9 (Informational). The depth evidence confirms the breadth verdict. This is a design choice — snapshot semantics at deposit time are common in escrow protocols. The trade-off: snapshot semantics prevent a griefing attack where an operator deregisters to block future fee claims (which would be worse). The current behavior prioritizes depositor commitments over registry liveness.

No funds are lost to third parties. The fee was always destined for the operator's address (as chosen by the depositor). The only "harm" is that the operator can deregister for optics while still collecting fees from committed deals.

**Evidence**:
```solidity
// L95-L98: registration checked at DEPOSIT time only
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}

// L132-L134: score() does NOT re-check registeredOperators
if (fee > 0) {
    balances[d.operator] += fee;  // d.operator is the snapshot; no registry re-check
}
```

**Conclusion**: CONFIRMED as Informational. Aligns with U-9. No severity upgrade warranted. The design choice is documented: if re-checking were desired, the deal struct would need to snapshot a "fee locked" boolean at deposit time or score would need to check `registeredOperators[d.operator]` and redirect the fee to a protocol treasury if false.

---

## Finding [SGI-4]: Conditional Balance Writes in score() — Exhaustiveness and Fund Conservation

**Verdict**: CONFIRMED (as correct behavior — no vulnerability; conservation invariant holds)
**Step Execution**: ✓1,2,3,4,5
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no SEMI_TRUSTED role relevant here)], [R8:✓(multi-step conditional write)], [R10:✓], [R11:✗(no external token)], [R14:✓(aggregate variable: sum(balances) must equal locked tokens)]
**Depth Evidence**: [BOUNDARY:feeBps=0,value=threshold→pass branch: fee=0, beneficiaryAmount=total, balances[beneficiary]+=total, fee>0 check fails → balances[operator] NOT incremented → total credited=total ✓], [VARIATION:value=threshold-1(fail)→depositor+=total; value=threshold(pass)→beneficiary+=(total-fee), operator+=fee; in both cases sum==total ✓], [TRACE:feeBps=5000,total=10000→fee=5000,beneficiaryAmount=5000→balances[beneficiary]+=5000,balances[operator]+=5000→sum=10000==total ✓]
**Severity**: Informational (confirms correct behavior)
**Location**: `ThresholdGatedDrainERC20.sol:L128-L138`

**Description**:
The `score()` function contains three conditional `balances` writes:

```
CONDITIONAL 1: balances[d.beneficiary] += beneficiaryAmount   (when value >= d.threshold)
CONDITIONAL 2: balances[d.operator]    += fee                 (when value >= threshold AND fee > 0)
CONDITIONAL 3: balances[depositor]     += total               (when value < threshold)
```

The investigation verifies that these conditional branches are exhaustive and conserve the full `d.amount` in all cases.

**[TRACE]**: Conservation proof by cases:

Case A — Pass, fee > 0 (feeBps > 0):
- `fee = total * feeBps / 10_000`
- `beneficiaryAmount = total - fee`
- Credits: `balances[beneficiary] += beneficiaryAmount` + `balances[operator] += fee`
- Sum credited = `beneficiaryAmount + fee = (total - fee) + fee = total` ✓

Case B — Pass, fee = 0 (feeBps = 0):
- `fee = total * 0 / 10_000 = 0`
- `beneficiaryAmount = total - 0 = total`
- Credits: `balances[beneficiary] += total`; `fee > 0` check at L132 is FALSE, operator not credited
- Sum credited = `total` ✓

Case C — Fail (value < threshold):
- Credits: `balances[depositor] += total`
- Sum credited = `total` ✓

**[BOUNDARY]**: Edge case — `value == threshold`: this satisfies `value >= d.threshold`, so Case A or B applies. The boundary is inclusive for pass. `value == threshold - 1` triggers Case C. No ambiguous case exists.

**[BOUNDARY]**: Edge case — `feeBps = 5000` (maximum), `total = 1`:
- `fee = 1 * 5000 / 10_000 = 0` (integer division truncation)
- `beneficiaryAmount = 1 - 0 = 1`
- Credits: `balances[beneficiary] += 1`; fee = 0 → operator NOT credited
- Sum credited = 1 = total ✓

This is a truncation artifact: with `feeBps = 5000` and `total = 1`, the operator receives 0 fee even though 50% was agreed. The depositor implicitly benefits the beneficiary with the un-fee'd amount. This is a known limitation of integer arithmetic with small amounts but is not a vulnerability — the operator agreed to `feeBps` as a best-effort parameter, not a guaranteed absolute amount.

**[VARIATION]**: `feeBps = 9999` — this exceeds 5000 and would revert at `deposit()` L94. Not reachable at `score()`.

**Impact**:
- On-chain conservation invariant holds in all reachable cases.
- The operator fee truncation for small `total` amounts is a design artifact. For `feeBps = 5000` and `total < 2`, the operator receives 0 instead of the expected 50%. This affects deals with very small token amounts and is bounded by the `feeBps > 5000` cap at deposit.
- No fund loss to third parties; the sum of credits always equals `d.amount`.

**Additional Observation — Fee Truncation Edge Case**:
For any deal where `total * feeBps < 10_000`, integer division yields `fee = 0` and the operator is not credited despite `feeBps > 0`. Specifically:
- `feeBps = 1` (0.01%): `total` must be ≥ 10,000 tokens for the operator to receive any fee.
- `feeBps = 5000` (50%): `total` must be ≥ 2 tokens for the operator to receive any fee.

This is a minor precision issue but not a security vulnerability. It is already partially documented by SA-2 (deal amounts). Consider flagging in documentation.

---

## Finding [SGI-5]: Deal State Cluster Partial Write — Stale Fields After Settlement Are Benign

**Verdict**: REFUTED (no exploitable path; confirmed benign by design)
**Step Execution**: ✓1,2,3,4 | ✗5(no external consumer of post-settlement fields)
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✗(single-step, no stored external state consumed post-settlement)], [R10:✓], [R11:✗(no external token)]
**Depth Evidence**: [TRACE:after score()→d.beneficiary,d.arbiter,d.operator,d.deadline,d.feeBps,d.threshold all retain original values but are NEVER read again], [BOUNDARY:d.settled=true blocks ALL read paths in score(L121)/refund(L146)/deposit(L101)], [VARIATION:if d.settled=false AND d.amount=0 (impossible in current code) → deposit could be recreated; with d.settled=true AND d.amount!=0, only path is deposit() which checks BOTH conditions and correctly reverts]
**Severity**: Informational (confirms correct behavior, no vulnerability)
**Location**: `ThresholdGatedDrainERC20.sol:L10-L18` (Deal struct), `L100-L115` (deposit), `L118-L140` (score), `L143-L154` (refund)

**Description**:
After settlement (via `score()` or `refund()`), the `Deal` struct retains 6 of its 8 fields with their original values:
- `beneficiary`, `arbiter`, `operator`, `deadline`, `feeBps`, `threshold` — all unchanged
- `amount` — unchanged (non-zero sentinel, as noted in SGI-1)
- `settled` — set to `true`

The CLUSTER_GAP flag asked whether these retained fields create an exploitable state.

**[TRACE]**: Post-settlement, every code path that reads a settled deal's fields is blocked:
- `deposit()` at L101: `if (d.amount != 0 || d.settled) revert DealExists()` — blocked by `d.settled=true` AND `d.amount!=0` (both conditions independently block).
- `score()` at L121: `if (d.settled) revert AlreadySettled()` — blocked.
- `refund()` at L146: `if (d.settled) revert AlreadySettled()` — blocked.
- `withdraw()` does not read Deal fields at all.
- `balanceOf()` does not read Deal fields at all.

No function reads `d.beneficiary`, `d.arbiter`, `d.operator`, `d.deadline`, `d.feeBps`, or `d.threshold` for any purpose after settlement is gated by `d.settled`.

**[BOUNDARY]**: The only entry to a Deal slot post-settlement is through `deposit()` with the same `(depositor, id)` pair. The check `d.amount != 0 || d.settled` is a compound OR: if either condition is true, the slot is taken. After settlement, `d.settled=true` ensures revert even if `d.amount` were somehow zeroed (which it never is). This is defense-in-depth.

**[VARIATION]**: Hypothetical: if `d.settled` could be reset to `false` (no current path in the contract — there is no function that sets `d.settled = false` or clears the Deal struct), then the retained `d.amount != 0` would allow a new deal to be blocked (DealExists revert). If BOTH `d.settled` AND `d.amount` were cleared, a new deal with the same ID could be created. Neither bypass path exists in the current code. The only write to `d.settled` is `= true` in `score()` and `refund()`. The only write to `d.amount` is `= amount` in `deposit()` (once per slot, gated by the DealExists check).

**Gas Consideration**:
Not zeroing 6 struct fields on settlement saves 6 × 5,000 = 30,000 gas per settlement (EIP-2929 warm storage write cost). The savings are real. The trade-off is storage bloat: each settled deal occupies 2 storage slots forever (the Deal struct packs into 2 × 32-byte slots). For protocols with high deal volume, this is a minor storage cost but not a security concern.

**Conclusion**: REFUTED as a vulnerability. The partial-write pattern is intentional gas optimization. The dual guard (`d.amount != 0 || d.settled`) provides defense-in-depth against Deal slot reuse. Stale struct fields are never read after settlement.

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type | Chain Candidate? |
|------------|----------|-----------|---------|----------|-------------------|--------------------|-----------------|
| SGI-1 | L109, L125-L138, L149-L151 | d.amount never zeroed post-settlement | CONFIRMED | Informational (on-chain), Low (off-chain integrations) | STATE (dual-purpose sentinel/value field) | STATE (off-chain accounting confusion) | LOW — Postcondition: off-chain systems may miscount TVL. Could compound with oracle/price feeds reading contract storage. |
| SGI-2 | L125, L131, L137, L151 | d.settled and balance credit atomicity | REFUTED | N/A | N/A | N/A | None |
| SGI-3 | L73-L76, L95-L98, L132-L134 | Operator deregistration not re-checked at score | CONFIRMED | Informational | STATE (cached registeredOperators snapshot) | BALANCE (deregistered operator still collects fee) | LOW — Aligns with U-9; no new chain |
| SGI-4 | L128-L138 | Conditional balance writes in score() | CONFIRMED (correct behavior) | Informational | N/A | N/A | Fee truncation for small amounts: informational sub-finding, no security impact |
| SGI-5 | L10-L18, L100-L154 | Deal struct partial write post-settlement | REFUTED | N/A | N/A | N/A | None |

---

## Overlap with Existing Findings

| SGI Finding | Overlaps With | Nature of Overlap |
|-------------|--------------|-------------------|
| SGI-1 | SA-2 (U-13) | SA-2 notes "deal slots permanently consumed" — the non-zeroing of d.amount is the mechanism. SGI-1 extends this to off-chain impact. SGI-1 adds depth evidence; U-13 covers the on-chain UX concern. These can be merged or cited together. |
| SGI-3 | RE-4 (U-9) | Full overlap. SGI-3 provides [TRACE], [BOUNDARY], [VARIATION] depth confirmation of RE-4's Informational verdict. No new finding; serves as depth evidence for U-9 confidence upgrade. |
| SGI-4 | TF-1/U-1 (fee conservation sweep) | SGI-4's conservation proof covers the standard-ERC20 path. TF-1 covers the fee-on-transfer deviation. Together they confirm the full matrix of conservation/non-conservation cases. |
| SGI-5 | SA-2 (U-13) | SA-2 addresses deal slot reuse; SGI-5 investigates the broader "stale fields" question and refutes it as a security concern. |

---

## Summary: Findings from Flags Investigated

| Flag | Verdict | Severity | Existing Coverage? | New Finding? |
|------|---------|----------|--------------------|-------------|
| SYNC_GAP-1 (d.amount never zeroed) | CONFIRMED (off-chain risk) | Low (off-chain) / Informational (on-chain) | Partial (SA-2/U-13 covers on-chain; SGI-1 extends to off-chain) | SGI-1 (extends U-13) |
| SYNC_GAP-2 (settled/balance atomicity) | REFUTED | N/A | N/A | None |
| SYNC_GAP-3 (operator registration not re-checked) | CONFIRMED (design choice) | Informational | RE-4/U-9 (full overlap — SGI-3 adds depth evidence) | SGI-3 (confirms U-9) |
| CONDITIONAL writes in score() | CONFIRMED (correct) | Informational | TF Sweep 9 (partial) — SGI-4 proves full conservation | SGI-4 (new depth confirmation) |
| CLUSTER_GAP (Deal struct partial write) | REFUTED | N/A | SA-2/U-13 (partial) | SGI-5 (refutes as security concern) |
