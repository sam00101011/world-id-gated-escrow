# Depth State Trace Findings

## DEPTH ANALYSIS: State Trace

---

### Target 1: `balances` mapping -- Conservation Invariant

**Source Finding(s)**: FI-2 (FoT insolvency), FI-7 (unsolicited token trap), Semantic Invariants (balances global invariant)
**Breadth Claim**: sum(balances) should equal contract's token balance; FoT tokens and unsolicited transfers break this.

#### State Graph
```
balances[address]
  +-- READ BY: withdraw() L158, balanceOf() L168
  +-- WRITTEN BY:
      score() L131 (beneficiary += beneficiaryAmount, CONDITIONAL: value >= threshold)
      score() L133 (operator += fee, CONDITIONAL: value >= threshold AND fee > 0)
      score() L137 (depositor += total, CONDITIONAL: value < threshold)
      refund() L151 (msg.sender += amt)
      withdraw() L160 (msg.sender = 0)
```

#### Enforcement Points
| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| score() | L120-121 | YES (d.amount == 0 / d.settled) | Correct (prevents double-settlement) | YES |
| refund() | L145-147 | YES (d.amount == 0 / d.settled / deadline) | Correct | YES |
| withdraw() | L159 | YES (amount == 0) | Correct (prevents zero-transfer) | YES |
| deposit() | N/A | N/A (does not write balances) | N/A | N/A |

#### Analysis

**Conservation trace for standard ERC20**:

1. `deposit()`: Transfers `amount` tokens into contract. No balances write. Contract token balance increases by `amount`.
2. `score()` pass-path: `beneficiaryAmount + fee = total - fee + fee = total = d.amount`. [BOUNDARY: fee=0 when feeBps=0 -> beneficiaryAmount=total, fee=0. fee=total*5000/10000=total/2 at max -> beneficiaryAmount=total/2.] Sum of balance increments = `d.amount` in all cases. Verified: `total - fee + fee = total`.
3. `score()` fail-path: `balances[depositor] += total` where `total = d.amount`. Exact match.
4. `refund()`: `balances[msg.sender] += uint256(d.amount)`. Exact match.
5. `withdraw()`: Zeroes balance, transfers out. Balance decrease = transfer amount.

[TRACE: deposit(amount=100) -> score(value=50, threshold=50, feeBps=1000) -> fee=100*1000/10000=10, beneficiaryAmount=90. balances[beneficiary]+=90, balances[operator]+=10. Total credited=100=amount. CORRECT.]

[BOUNDARY: amount=1, feeBps=1 -> fee=1*1/10000=0, beneficiaryAmount=1-0=1. Total=1. 1 wei "lost" from operator's perspective due to truncation, but it stays in beneficiaryAmount. sum(balances increments)=1=amount. Conservation holds.]

**Rounding analysis**: `fee = total * feeBps / 10_000`. The truncation remainder `total * feeBps % 10_000` is absorbed into `beneficiaryAmount = total - fee`. So `beneficiaryAmount + fee = total` always. No rounding leakage.

**Write-Read consistency**: `withdraw()` reads `balances[msg.sender]` and zeroes it atomically (L158-160). CEI pattern: balance zeroed before external call at L161. No reentrancy window for standard ERC20.

**For standard ERC20**: The invariant `sum(balances) == paymentToken.balanceOf(address(this))` holds perfectly. Every token that enters via `deposit()` is exactly accounted for by one settlement path, and every withdrawal removes exactly the credited amount.

**For non-standard tokens (FoT, rebasing)**: Already captured by FI-2 and FI-5. No new finding here.

#### Verdict
- [x] REFUTED: The balances mapping conservation invariant is correctly maintained for standard ERC20 tokens. [CODE] evidence at L126-137 shows `beneficiaryAmount + fee = total = d.amount` in all branches. The `d.settled = true` guard at L125 prevents double-settlement. The rounding remainder stays in `beneficiaryAmount`. The breadth findings FI-2 and FI-5 correctly identify external token preconditions (FoT/rebasing) that break this, but no new state trace issue exists.

---

### Target 2: `deals[depositor][id].settled` -- Replay Prevention and State Machine Integrity

**Source Finding(s)**: Semantic Invariants (SYNC_GAP: amount not zeroed after settlement), FI-1 (reentrancy)
**Breadth Claim**: d.amount is never zeroed post-settlement; settled is the sole replay guard. The SYNC_GAP between settled and amount may be exploitable.

#### State Graph
```
deals[depositor][id].settled
  +-- READ BY: deposit() L101, score() L121, refund() L146
  +-- WRITTEN BY: score() L125 (true, UNCONDITIONAL), refund() L149 (true, UNCONDITIONAL)

deals[depositor][id].amount
  +-- READ BY: deposit() L101 (existence check), score() L120 (existence check), score() L126 (payout calc),
               refund() L145 (existence check), refund() L150 (payout calc)
  +-- WRITTEN BY: deposit() L109 (set to amount param)
  +-- NEVER WRITTEN BY: score(), refund() (stale after settlement)
```

#### Enforcement Points
| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L101 | YES: `d.amount != 0 \|\| d.settled` | Correct (OR covers both active and settled deals) | YES |
| score() | L120-121 | YES: `d.amount == 0` then `d.settled` | Correct (sequential checks) | YES |
| refund() | L145-146 | YES: `d.amount == 0` then `d.settled` | Correct | YES |

#### Analysis

**Devil's Advocate: What would make this exploitable?**

The SYNC_GAP (settled=true but amount still non-zero) would be exploitable if ANY function reads `d.amount` without checking `d.settled` first. Let me trace every reader:

1. `deposit()` L101: `d.amount != 0 || d.settled` -- checks BOTH. If settled=true, reverts regardless of amount. SAFE.
2. `score()` L120: `d.amount == 0` -- checks amount first. For a settled deal with amount>0, this passes. BUT L121: `d.settled` -- catches it. SAFE. [TRACE: settled deal (settled=true, amount=100) -> score() -> L120: amount=100 != 0, passes -> L121: settled=true, REVERTS AlreadySettled.]
3. `score()` L126: `uint256(d.amount)` -- only reached after L121 check passes. SAFE.
4. `refund()` L145: `d.amount == 0` -- same pattern. L146 catches settled. SAFE.
5. `refund()` L150: `d.amount` -- only reached after L146 check passes. SAFE.

[VARIATION: What if deposit() used `d.amount == 0 && !d.settled` instead of `d.amount != 0 || d.settled`? Both are logically equivalent via De Morgan's law. The current form `d.amount != 0 || d.settled` correctly blocks: (a) active deals (amount>0, settled=false), (b) settled deals (settled=true, any amount). The only slot that passes is amount=0 AND settled=false (empty slot). This is correct.]

**Slot reuse analysis**: After settlement, the deal slot has settled=true and amount>0. Can it ever be reused? `deposit()` L101 reverts if `d.amount != 0 || d.settled`. Since both conditions are true, this slot is permanently locked. This is by design -- deal IDs are single-use per depositor.

**Future code risk**: The stale `d.amount` is a code hygiene concern but not exploitable in the current contract. There is no upgrade mechanism (no proxy pattern), so no future code path can be added.

#### Verdict
- [x] REFUTED: The SYNC_GAP (amount not zeroed) is not exploitable because every function that reads `d.amount` also checks `d.settled` before using the amount value. [CODE] evidence: L101 uses OR guard, L120-121 and L145-146 use sequential checks. The contract is not upgradeable, so no future code path concern. The semantic invariant flag is accurate as a code quality observation but has zero security impact.

---

### Target 3: `registeredOperators` -- Operator Deregistration Post-Deposit

**Source Finding(s)**: FI-8 (deregistered operator still receives fees), Semantic Invariants (registration only checked at deposit)
**Breadth Claim**: Operator registration is checked at deposit() but NOT at score(). A deregistered operator still receives fees.

#### State Graph
```
registeredOperators[address]
  +-- READ BY: deposit() L97 (gate: requires true when feeBps > 0)
  +-- WRITTEN BY: setOperatorRegistration() L74 (any address, self-registration)
```

#### Enforcement Points
| Function | Line | Check Present? | Correct Operator? | All Paths? |
|----------|------|----------------|-------------------|------------|
| deposit() | L97 | YES: `!registeredOperators[operator]` | Correct | Only when feeBps > 0 (L95 gate) |
| score() | - | NO check on registeredOperators | N/A | N/A |
| refund() | - | NO check on registeredOperators | N/A (no fee in refund) | N/A |

#### Analysis

[TRACE: Operator A registers -> deposit(operator=A, feeBps=500) succeeds -> Operator A calls setOperatorRegistration(false) -> arbiter calls score(value >= threshold) -> L132-133: balances[A] += fee. Fee credited to deregistered operator.]

[VARIATION: What if score() checked registeredOperators[d.operator]? If operator deregistered, the fee would need to go somewhere -- back to beneficiary? To depositor? There is no fallback path. The current design avoids this complexity by locking the operator at deal creation.]

**Devil's Advocate: What would make this exploitable?**
- Could a deregistered operator grief the protocol? No -- the fee still goes to them, they just cannot be selected for NEW deals.
- Could an operator front-run scoring by deregistering to change fee routing? No -- deregistration has no effect on existing deals.
- Could this create a fund-lock? No -- the fee is credited to `balances[d.operator]`, and the operator can always `withdraw()` regardless of registration status.

**Enabler search**: No finding in findings_inventory.md creates a precondition that would make this exploitable. The operator's `withdraw()` path is always available.

This is a design choice, not a vulnerability. The deal's operator is locked at creation time. Registration is a gating mechanism for new deal creation only.

#### Verdict
- [x] REFUTED: Operator deregistration post-deposit is by design. The deal's operator address is immutable after deposit(). The fee routing is determined at deal creation, not at settlement. [CODE] evidence: L108 stores operator at deposit, L132-133 reads d.operator at score. Registration state has no bearing on settlement. The breadth finding FI-8 correctly identifies this as Informational (design observation, not a vulnerability).

---

### Target 4: Deal Lifecycle State Machine -- Write-After-Settle Check

**Source Finding(s)**: Breadth key area assignment ("Can any state be corrupted?")
**Breadth Claim**: Deal fields are set in deposit(), only settled flipped in score/refund. Verify no write-after-settle.

#### State Graph
```
Deal struct fields:
  beneficiary  -- WRITTEN: deposit() L106. READ: score() L131.
  arbiter      -- WRITTEN: deposit() L107. READ: score() L122.
  operator     -- WRITTEN: deposit() L108. READ: score() L133.
  amount       -- WRITTEN: deposit() L109. READ: score() L120,126. refund() L145,150.
  deadline     -- WRITTEN: deposit() L110. READ: score() L123. refund() L147.
  feeBps       -- WRITTEN: deposit() L111. READ: score() L129.
  threshold    -- WRITTEN: deposit() L112. READ: score() L128.
  settled      -- WRITTEN: score() L125, refund() L149. READ: deposit() L101, score() L121, refund() L146.
```

#### Analysis

Every Deal struct field is written EXACTLY ONCE in `deposit()` (except `settled`, which defaults to `false`). After deposit, only `settled` is ever written (by `score()` or `refund()`), and it can only transition from `false` to `true`. Once `true`, the `AlreadySettled` check blocks all further state changes.

[TRACE: Full lifecycle: deposit() writes 7 fields -> score() writes settled=true -> any subsequent score()/refund() reverts at L121/L146.]

**Write-after-settle analysis**: After `d.settled = true` at L125 (score) or L149 (refund), can any code path write to Deal fields?
- score(): L125 sets settled. L126-139 only write to `balances`, not to Deal struct. NO write-after-settle to Deal fields.
- refund(): L149 sets settled. L150-151 reads d.amount and writes to `balances`. NO write-after-settle to Deal fields.
- deposit(): L101 prevents any write to an already-settled deal.

[BOUNDARY: What about d.settled default? New storage slot has settled=false. The DealExists check at L101 is `d.amount != 0 || d.settled`. For a fresh slot: amount=0, settled=false -> passes. For a settled slot: settled=true -> reverts. For an active slot: amount>0 -> reverts. Complete coverage.]

**No write-after-settle vulnerability exists.** The state machine is correctly enforced.

#### Verdict
- [x] REFUTED: No write-after-settle is possible. Deal struct fields are written only in deposit(), and settled is the only field modified by score()/refund(). The AlreadySettled guard prevents any re-entry into settlement logic. [CODE] evidence at L101, L121, L146 provides triple-guard coverage.

---

### Target 5: Reentrancy in deposit() -- State Write Ordering

**Source Finding(s)**: FI-1 (reentrancy via ERC777/hookable tokens)
**Breadth Claim**: transferFrom at L103 executes before d.amount is written at L109. During re-entry, d.amount is still 0, so DealExists check passes.

#### State Graph
```
deposit() execution order:
  L89-98:  Validation (reads params)
  L100:    Load storage pointer
  L101:    Check d.amount != 0 || d.settled (READ d.amount, d.settled)
  L103:    EXTERNAL CALL: paymentToken.transferFrom(...)
  L106-112: WRITE Deal fields (d.beneficiary, d.arbiter, ..., d.amount at L109)
```

#### Analysis

[TRACE: Standard ERC20 token -> transferFrom at L103 is a simple balance update + event, no callback. No reentrancy possible. Finding is PARTIAL -- requires ERC777/hookable token.]

[TRACE: ERC777 token -> transferFrom triggers `tokensToSend` hook on sender (msg.sender) BEFORE the transfer. The sender (depositor) controls this hook. During the hook, the depositor can re-enter deposit() with the same (msg.sender, id). At L100: `d` points to same storage slot. At L101: `d.amount` is still 0 (L109 hasn't executed), `d.settled` is still false -> passes. At L103: second transferFrom pulls another `amount` from depositor. Then L106-112: overwrites the Deal struct with the same values (since params are identical). Result: two transferFrom calls, one Deal struct entry. Contract holds 2x amount but Deal records 1x amount.]

[VARIATION: What if the re-entrant deposit uses a DIFFERENT id? Then it writes to a different storage slot -- this is a legitimate second deal, not a double-spend. The attack only works with the SAME (depositor, id) pair.]

[BOUNDARY: What is the exact fund impact? The contract holds 2*amount tokens but d.amount=amount. On settlement, only 1*amount is distributed. The extra amount is permanently trapped (no sweep function, as per FI-7). The depositor loses 1*amount.]

**Wait -- who loses?** The depositor initiates the re-entrant call. A malicious depositor would be attacking themselves (losing their own tokens). Let me reconsider:

[TRACE: Adversarial depositor with ERC777 hooks -> re-enters deposit() with same id -> two transferFrom pulls -> struct stores amount once -> at settlement, only 1*amount distributed -> depositor "lost" 1*amount to the contract. This is self-harm, not profitable.]

However, with a different beneficiary setup: The depositor could set beneficiary=themselves. On score (pass), they receive beneficiaryAmount. They also get refund if score fails. Either way, they only get 1*amount back, having paid 2*amount. Still a net loss.

**Revised analysis**: The reentrancy allows a double token pull, but the deal struct is overwritten with the same data, so the accounting only records one deposit. The EXTRA tokens are permanently trapped. The attacker (depositor) is the one who loses funds. This is self-inflicted damage, not profitable.

**However**: The FI-1 finding describes this as "double-transfer fund loss" which is accurate -- it's a loss to the depositor. The severity depends on whether a depositor would intentionally trigger this (unlikely) or could be tricked into it via a malicious token (the token is immutable, set at deploy time, so all users of a contract with an ERC777 payment token are affected).

The finding as stated is accurate. The reentrancy window exists. The impact is fund loss to the re-entering depositor.

#### Verdict
- [x] CONFIRMED: The reentrancy window in deposit() is real for ERC777/hookable tokens. [CODE] evidence: L103 (external call) precedes L109 (d.amount write). During re-entry, L101 check passes because d.amount is still 0. [TRACE] confirms double transferFrom with single accounting entry. Impact is depositor fund loss (trapped in contract). Precondition is EXTERNAL (token must be hookable). FI-1's PARTIAL verdict is appropriate.

---

### Target 6: `d.amount` Never Zeroed Post-Settlement (SYNC_GAP from Semantic Invariants)

**Source Finding(s)**: Semantic Invariants Pass 1 (SYNC_GAP flag)
**Breadth Claim**: After settlement, d.settled=true but d.amount retains original value. Could mislead off-chain consumers.

#### Analysis

This is a subset of Target 2 analysis. The key question is: does the non-zeroed amount create any ON-CHAIN security impact?

[TRACE: After score() -> d.settled=true, d.amount=original. Any function call: deposit() reverts (L101), score() reverts (L121), refund() reverts (L146). No on-chain function uses d.amount from a settled deal.]

[VARIATION: What if an external contract reads deals[depositor][id].amount? The deals mapping is private (L23). No getter function is exposed. External contracts cannot read d.amount directly. Only view functions could expose this, and the contract has no deal-info view function.]

**Off-chain impact**: An off-chain indexer reading storage slots directly would see amount>0 for settled deals. Without checking the settled flag, it could misinterpret the deal as still active. This is an informational concern only.

**No enabler in findings_inventory.md creates a path to exploit this.** The contract has no upgrade path, no external reader of deal data, and no function that uses d.amount post-settlement.

#### Verdict
- [x] REFUTED: The SYNC_GAP has zero on-chain security impact. The deals mapping is private with no getter, all on-chain readers check d.settled before using d.amount, and the contract is not upgradeable. [CODE] evidence: L23 (`private`), L101/L121/L146 (settled guards). Off-chain storage readers could misinterpret, but this is cosmetic.

---

## Finding [DEPTH-ST-1]: Reentrancy Window in deposit() Confirms Double-Pull for Hookable Tokens

**Verdict**: CONFIRMED (confirms FI-1)
**Step Execution**: checkmark1,2,3,5 | X4(single token) | X6,7(N/A)
**Rules Applied**: [R4:checkmark(external token behavior unknown), R8:checkmark(cached d.amount is stale during re-entry), R10:checkmark(worst-state: ERC777 token deployed), R11:checkmark(external token hook)]
**Depth Evidence**: [TRACE:deposit()->transferFrom->ERC777 hook->re-enter deposit()->L101 passes (d.amount=0)->second transferFrom->L106-112 overwrites struct->result: 2x pull, 1x accounting], [BOUNDARY:amount=X, two pulls=2X locked, 1X distributed, 1X trapped permanently], [VARIATION:same-id re-entry overwrites struct; different-id creates legitimate second deal]
**Severity**: Medium (Impact: Medium -- depositor fund loss, trapped in contract. Likelihood: Low -- requires ERC777/hookable payment token AND depositor to have tokensToSend hook)
**Location**: ThresholdGatedDrainERC20.sol:L100-L112
**Description**: The `deposit()` function performs an external call (`transferFrom` at L103) before writing Deal struct fields (L106-L112). If the payment token is ERC777 or has transfer hooks, the sender's `tokensToSend` hook fires during `transferFrom`, allowing re-entry into `deposit()` with the same `(depositor, id)`. During re-entry, `d.amount` is still 0 and `d.settled` is still false, so the DealExists guard at L101 passes. A second `transferFrom` pulls additional tokens. When the outer call resumes, L106-L112 overwrites the struct with the same values. The contract holds 2x the deal amount but only accounts for 1x. The excess tokens are permanently trapped.
**Impact**: Depositor loses tokens equal to the deal amount. The extra tokens are unrecoverable (no sweep function). This is self-inflicted in the sense that the depositor controls the re-entry hook, but any user of a contract deployed with an ERC777 payment token is exposed. A malicious token could also trigger this without user awareness.
**Evidence**: [CODE] L103 external call before L109 state write. [CODE] L101 `d.amount != 0 || d.settled` -- both are default (0/false) during re-entry.

### Precondition Analysis
**Missing Precondition**: Payment token must be ERC777 or have transfer hooks that callback the sender
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard ERC20 transferFrom has no callback mechanism

### Postcondition Analysis
**Postconditions Created**: Contract holds excess tokens not tracked by any Deal or balance entry
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: No one benefits -- tokens are permanently trapped

---

## Finding [DEPTH-ST-2]: Withdrawal CEI Pattern Correctly Prevents Balance State Corruption

**Verdict**: REFUTED (no finding -- defense is sound)
**Depth Evidence**: [TRACE:withdraw()->L158 reads balance->L160 zeroes balance->L161 transfers. No window for re-entry to read non-zero balance], [BOUNDARY:balance=MAX_UINT256->zeroed before transfer->reentrancy sees 0]
**Note**: Not a finding. The withdraw() function correctly implements check-effects-interactions. The balance is zeroed at L160 before the external transfer at L161. Even with ERC777 hooks on the outgoing transfer, re-entry into withdraw() would see balances[msg.sender]=0 and revert at L159. This is documented for completeness of the state trace.

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| DEPTH-ST-1 | L100-L112 | External call before state write allows re-entrant deposit with same deal ID | CONFIRMED | Medium | EXTERNAL (hookable token) | BALANCE, STATE |

---

## FINDING INDEX

| ID | Severity | Location | Title | Source |
|----|----------|----------|-------|--------|
| DEPTH-ST-1 | Medium | ThresholdGatedDrainERC20.sol:L100-L112 | Reentrancy Window in deposit() Confirms Double-Pull for Hookable Tokens | FI-1 (breadth), Semantic Invariants SYNC_GAP |

**Targets analyzed**: 6
- Target 1 (balances conservation): REFUTED -- invariant holds for standard ERC20
- Target 2 (SYNC_GAP settled/amount): REFUTED -- all readers check settled before amount
- Target 3 (operator deregistration): REFUTED -- by-design immutability at deal creation
- Target 4 (write-after-settle): REFUTED -- state machine correctly enforced
- Target 5 (reentrancy in deposit): CONFIRMED -- FI-1 validated
- Target 6 (amount not zeroed): REFUTED -- private mapping, no on-chain reader post-settlement
