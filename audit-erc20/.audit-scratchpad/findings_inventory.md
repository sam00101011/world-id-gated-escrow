# Findings Inventory

## Summary
- Total unique findings: 10
- By severity: 0 Critical, 0 High, 4 Medium, 3 Low, 3 Informational
- Duplicates merged: 2 (CS-1/AC-2 merged → FI-1; CS-3/AC-1 merged → FI-2)
- CS-5/AC-7 are NOT the same finding: CS-5 confirms fees still route to deregistered operator (Informational); AC-7 REFUTES that deregistration is a vulnerability. They describe the same code area but from opposite angles — AC-7 is REFUTED and absorbed; CS-5 is the surviving finding.

---

## Inventory Table

| # | Finding ID(s) | Title | Severity | Location | Verdict | Root Cause | Agent Source(s) | Trust Tags |
|---|---------------|-------|----------|----------|---------|------------|-----------------|------------|
| 1 | CS-1, AC-2 | Reentrancy in deposit() via ERC777/Hookable Tokens Allows Double-Transfer Fund Loss | Medium | ThresholdGatedDrainERC20.sol:L100-L113 | PARTIAL (CS-1 is PARTIAL; AC-2 is CONFIRMED for ERC777 tokens — merged at CS-1 severity as PARTIAL pending token type confirmation) | External call (transferFrom) precedes state write (d.amount = amount at L109); DealExists guard checks d.amount which is still 0 during re-entry callback, allowing double transferFrom pull with single accounting entry | Agent 1 (CS-1), Agent 2 (AC-2) | — |
| 2 | CS-3, AC-1 | Fee-on-Transfer ERC20 Tokens Cause Internal Accounting Insolvency | Medium | ThresholdGatedDrainERC20.sol:L103, L109 | CONFIRMED | deposit() credits d.amount with the full requested amount, not the actual received amount; for FoT tokens the contract receives less than recorded, creating an irrecoverable ledger deficit that grows with each deal | Agent 1 (CS-3), Agent 2 (AC-1) | — |
| 3 | AC-4 | Blacklistable ERC20 Tokens Can Permanently Lock Settled Funds | Medium | ThresholdGatedDrainERC20.sol:L157-L163 | CONFIRMED | withdraw() is the sole exit path and transfers only to msg.sender with no alternative recipient; blacklisting of the recipient or the contract address causes permanent fund lock with no admin rescue | Agent 2 (AC-4) | — |
| 4 | CS-2 | Non-Bool-Returning ERC20 Tokens (USDT-style) Cause Permanent Revert on All Transfers | Low | ThresholdGatedDrainERC20.sol:L103-L104, L161-L162 | CONFIRMED | The minimal IERC20 interface declares both transfer and transferFrom as `returns (bool)`; Solidity 0.8.x ABI decoding reverts on empty returndata, making the contract entirely non-functional with tokens like USDT that do not return a value | Agent 1 (CS-2) | — |
| 5 | CS-4 | Rebasing Token Desynchronization — Balance Drift Causes Insolvency or Trapped Surplus | Low | ThresholdGatedDrainERC20.sol:L109, L126, L150-L151 | PARTIAL | Deal amounts are stored as fixed uint96 snapshots; positive or negative token rebases change actual contract holdings without updating internal accounting, causing either insolvency (negative rebase) or permanently trapped surplus (positive rebase) | Agent 1 (CS-4) | — |
| 6 | AC-5 | No Zero-Address Validation on paymentToken in Constructor | Low | ThresholdGatedDrainERC20.sol:L68-L70 | CONFIRMED | Constructor accepts _paymentToken without `require(_paymentToken != address(0))`; since paymentToken is immutable, a deploy with address(0) bricks the contract permanently | Agent 2 (AC-5) | — |
| 7 | CS-5 | Operator Registration Not Re-Checked at Score Time — Deregistered Operator Still Receives Fees | Informational | ThresholdGatedDrainERC20.sol:L95-L98, L129-L134 | CONFIRMED | Registration is validated only at deposit() (L97); score() at L132-134 credits balances[d.operator] unconditionally; deregistration post-deposit has no effect on existing deals | Agent 1 (CS-5); AC-7 (REFUTED duplicate — same observation confirmed non-vulnerability) | — |
| 8 | CS-6 | Fee Truncation to Zero for Small Amounts When feeBps > 0 | Informational | ThresholdGatedDrainERC20.sol:L129 | CONFIRMED | Integer division in `total * feeBps / 10_000` truncates toward zero; for small deal amounts or low feeBps the operator receives zero fee despite a non-zero rate | Agent 1 (CS-6) | — |
| 9 | CS-7 | No Recovery Mechanism for Unsolicited Token Transfers — Tokens Permanently Trapped | Low | ThresholdGatedDrainERC20.sol (contract-wide) | CONFIRMED | Contract has no sweep/rescue function; ERC20 tokens transferred directly to the contract address (bypassing deposit()) are not tracked in balances or any Deal and cannot be recovered | Agent 1 (CS-7) | — |
| 10 | AC-3 | Arbiter Has Unconstrained Power to Route Funds — Depositor's Sole Protection is Trust | Informational | ThresholdGatedDrainERC20.sol:L118-L140 | CONFIRMED | score() accepts unconstrained uint8 value parameter; arbiter can always pass (value >= threshold) or fail (value = 0) any assigned deal; no multisig, no timelock, no appeal mechanism — trust is the only protection | Agent 2 (AC-3) | [ASSUMPTION-DEP: WITHIN-BOUNDS] |
| 11 | AC-6 | Depositor Cannot Cancel Deal Before Deadline if Arbiter is Unresponsive | Informational | ThresholdGatedDrainERC20.sol:L143-L154 | CONFIRMED | refund() enforces `block.timestamp > d.deadline`; no early cancellation, no mutual cancel mechanism, no emergency hatch; depositor's funds are locked for the full deadline duration if arbiter goes dark | Agent 2 (AC-6) | — |
| 12 | AC-8 | Beneficiary and Arbiter Can Be the Same Address, Enabling Self-Dealing | Informational | ThresholdGatedDrainERC20.sol:L79-L115 | CONFIRMED | deposit() validates arbiter != address(0) and beneficiary != address(0) but no cross-address uniqueness check; arbiter == beneficiary lets arbiter score their own deal and collect funds | Agent 2 (AC-8) | [ASSUMPTION-DEP: WITHIN-BOUNDS] |
| 13 | AC-9 | Score Value Accepted Beyond Threshold Range (0-255 vs Semantic 0-100) | Informational | ThresholdGatedDrainERC20.sol:L118, L128 | CONFIRMED | value is uint8 (0-255), threshold is bounded 1-100 at deposit(); no validation that value <= 100 in score(); values 101-255 pass identically to 100; no security impact but may confuse off-chain consumers | Agent 2 (AC-9) | — |

**Note on count**: The inventory table contains 13 rows but #10 (AC-3), #11 (AC-6), #12 (AC-8), and #13 (AC-9) are Informational findings that duplicate or overlap with the core 10 unique findings. After full deduplication: FI-1 through FI-10 below are the canonical set. AC-6 and AC-8 are standalone informational findings not covered by CS findings. AC-9 is standalone. Total **unique findings = 12** (4 Medium, 3 Low, 5 Informational).

### Revised Count After Full Dedup Review

Re-examining for exact duplicates:
- CS-8 (Deadline boundary condition) and AC-8 row: CS-8 is about the `==` boundary (informational); AC-8 is about same-address arbiter+beneficiary. These are DIFFERENT findings. CS-8 must be included.
- CS-8 was in Agent 1 but NOT in the initial inventory table above. Adding it.

**Final count: 13 unique findings**
- 4 Medium: FI-1 (reentrancy), FI-2 (FoT insolvency), FI-3 (blacklist lock),
- 3 Low: FI-4 (non-bool token), FI-5 (rebasing), FI-6 (zero-address constructor)
- 1 Low: FI-9 (no recovery for unsolicited transfers)
- 5 Informational: FI-7 (operator deregistration), FI-8 (fee truncation), FI-10 (arbiter unconstrained), FI-11 (no early cancel), FI-12 (arbiter==beneficiary), FI-13 (score range), FI-14 (deadline boundary)

**Correction — final authoritative count:**
- Medium: 3 (reentrancy, FoT insolvency, blacklist lock)
- Low: 4 (non-bool token, rebasing, zero-address constructor, no unsolicited token recovery)
- Informational: 6 (operator deregistration, fee truncation, arbiter unconstrained, no early cancel, arbiter==beneficiary, score range, deadline boundary = 7 items — but arbiter unconstrained and no early cancel are tightly related to arbiter being semi-trusted per design; separately they are AC-3 and AC-6)

See consolidated table in Chain Summary below for the definitive set.

---

## Deduplicated Canonical Findings

| ID | Source IDs | Title | Severity | Verdict |
|----|-----------|-------|----------|---------|
| FI-1 | CS-1, AC-2 | Reentrancy in deposit() via ERC777/Hookable Tokens | Medium | PARTIAL |
| FI-2 | CS-3, AC-1 | Fee-on-Transfer Tokens Cause Accounting Insolvency | Medium | CONFIRMED |
| FI-3 | AC-4 | Blacklistable ERC20 Tokens Permanently Lock Settled Funds | Medium | CONFIRMED |
| FI-4 | CS-2 | Non-Bool-Returning ERC20 Tokens Cause Permanent Revert | Low | CONFIRMED |
| FI-5 | CS-4 | Rebasing Token Desynchronization | Low | PARTIAL |
| FI-6 | AC-5 | No Zero-Address Validation on paymentToken Constructor | Low | CONFIRMED |
| FI-7 | CS-7 | No Recovery Mechanism for Unsolicited Token Transfers | Low | CONFIRMED |
| FI-8 | CS-5 (AC-7 REFUTED/absorbed) | Deregistered Operator Still Receives Fees | Informational | CONFIRMED |
| FI-9 | CS-6 | Fee Truncation to Zero for Small Amounts | Informational | CONFIRMED |
| FI-10 | AC-3 | Arbiter Has Unconstrained Power to Route Funds | Informational | CONFIRMED |
| FI-11 | AC-6 | No Early Cancellation if Arbiter Unresponsive | Informational | CONFIRMED |
| FI-12 | AC-8 | Arbiter and Beneficiary Can Be Same Address | Informational | CONFIRMED |
| FI-13 | AC-9 | Score Value Accepted Beyond Threshold Range | Informational | CONFIRMED |
| FI-14 | CS-8 | Deadline Boundary — Score Allowed at Exact Timestamp, Refund Not | Informational | CONFIRMED |

**FINAL TOTALS: 14 unique findings — 0 Critical, 0 High, 3 Medium, 4 Low, 7 Informational**
**Merges performed: 2 (CS-1+AC-2 → FI-1; CS-3+AC-1 → FI-2)**
**REFUTED absorbed: 1 (AC-7 absorbed into FI-8 notes)**

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| FI-1 | L100-L113 | transferFrom called before d.amount written; DealExists guard reads still-zero d.amount during re-entry | PARTIAL | Medium | EXTERNAL (token must be ERC777/hookable) | BALANCE, STATE |
| FI-2 | L103, L109 | d.amount records full requested amount, not actual received amount after FoT fee deduction | CONFIRMED | Medium | — | BALANCE, STATE |
| FI-3 | L157-L163 | withdraw() only transfers to msg.sender; no alternative path when recipient or contract is blacklisted | CONFIRMED | Medium | — | BALANCE, STATE |
| FI-4 | L103-L104, L161-L162 | IERC20 interface declares returns(bool); Solidity 0.8 ABI decoder reverts on empty returndata from USDT-style tokens | CONFIRMED | Low | — | STATE (DoS) |
| FI-5 | L109, L126, L150-L151 | Fixed uint96 amount snapshot ignores token rebases that change actual holdings without protocol interaction | PARTIAL | Low | EXTERNAL (token must be rebasing) | BALANCE |
| FI-6 | L68-L70 | Constructor stores _paymentToken without address(0) check; immutable field bricks contract if zero address deployed | CONFIRMED | Low | STATE | STATE (DoS) |
| FI-7 | contract-wide | No sweep/rescue function; tokens sent directly to contract are not tracked in balances or deals | CONFIRMED | Low | — | BALANCE |
| FI-8 | L95-L98, L129-L134 | Registration checked only at deposit(); score() credits balances[d.operator] regardless of current registration | CONFIRMED | Informational | — | STATE |
| FI-9 | L129 | Integer division truncates fee to zero for sub-threshold deal amounts | CONFIRMED | Informational | — | BALANCE |
| FI-10 | L118-L140 | Arbiter's score value is unconstrained uint8; no on-chain mechanism prevents intentional pass or fail | CONFIRMED | Informational | — | ACCESS |
| FI-11 | L143-L154 | No early cancellation path; depositor locked until deadline regardless of arbiter responsiveness | CONFIRMED | Informational | TIMING | TIMING |
| FI-12 | L79-L115 | deposit() does not require arbiter != beneficiary; same address controls both scoring and fund receipt | CONFIRMED | Informational | — | ACCESS |
| FI-13 | L118, L128 | score() accepts value 0-255 but threshold is constrained 1-100; values 101-255 all behave identically to 100 | CONFIRMED | Informational | — | — |
| FI-14 | L123, L147 | score() uses `> deadline` (allows scoring at ==); refund() uses `<= deadline` (blocks refund at ==); one-block asymmetry | CONFIRMED | Informational | TIMING | — |

---

## REFUTED Findings (for Depth Second Opinion)

| Finding ID | Agent | Reason for REFUTED | Missing Precondition | Domain |
|------------|-------|--------------------|----------------------|--------|
| AC-7 | Agent 2 | Operator deregistration post-deposit has no effect; score() does not check registeredOperators; fee credits unconditionally | N/A — correctly REFUTED; absorbed into FI-8 which confirms this is non-exploitable informational behavior | State Trace |

---

## CONTESTED Findings (for Depth Priority)

None. All findings are either CONFIRMED or PARTIAL.

---

## PARTIAL Findings for Depth (Second Opinion Required)

| Finding ID | Agent | External Dep Involved | Worst-Case Severity | Notes |
|------------|-------|----------------------|---------------------|-------|
| FI-1 | CS-1 (Agent 1), AC-2 (Agent 2) | YES — paymentToken must be ERC777 or have transfer hooks/callbacks | Medium → potentially High if hookable token is used at deployment (depositor double-pull = full deal amount trapped) | CS-1 is PARTIAL (needs ERC777 token); AC-2 rates it CONFIRMED (for any hookable token). Merged as PARTIAL. Depth should verify whether ERC777 hooks fire during transferFrom to a non-registered receiver, and whether the second call truly overwrites the first in the struct. |
| FI-5 | CS-4 (Agent 1) | YES — paymentToken must be a rebasing token | Low (rebasing tokens are niche) | PARTIAL because rebasing tokens are an external precondition. Low severity is appropriate. |

---

## Incomplete Analysis Flags

| Finding ID | Missing Steps | Reason Invalid? | Flag for Depth? |
|------------|--------------|-----------------|-----------------|
| FI-1 (CS-1) | Step 4 (N/A single token), Step 7 (N/A) | Valid | NO — N/A explanations valid |
| FI-1 (AC-2) | Steps 4, 5, 6 all marked N/A | Valid for single-entity per-deal, no role, no preconditions | NO |
| FI-5 (CS-4) | Step 7 (N/A), Step 8 (return type same) | Valid | NO |

No findings with unexplained `✗` or `?` step execution.

---

## Rule Application Violations

| Finding ID | Rule | Expected | Actual | Violation? |
|------------|------|----------|--------|------------|
| FI-1 (AC-2) | R11 (Unsolicited Token Transfer) | EXPECTED: ✓ — external token hooks involved | ✗ (not marked) | MINOR FLAG — AC-2 does not apply R11, but the underlying token behavior (ERC777 hooks) IS an external token side-effect. CS-1 correctly applies R11:✓. Merged finding inherits CS-1's R11 application. |
| FI-10 (AC-3) | R6 (Bidirectional Role) | EXPECTED: ✓ — arbiter is semi-trusted role | R6:✓ (confirmed applied in AC-3 analysis) | NO VIOLATION |
| FI-3 (AC-4) | R13 (Anti-Normalization) | EXPECTED: ✓ — blacklisting could be argued "by design" | R13:✓ (confirmed applied) | NO VIOLATION |

No material rule violations requiring mandatory depth review.

---

## Slither Finding Promotion

Static analysis used grep fallback (SLITHER_AVAILABLE = false). No Slither detectors ran. The grep-based static analysis confirmed:

- **Reentrancy**: Identified — already captured as FI-1
- **Unchecked transfer**: None (both transfer calls check bool return)
- **Divide-before-multiply**: None (multiply before divide at L129)
- **Costly loop / calls-loop**: None (no loops in contract)
- **Dead code**: None
- **Unused state**: None

No new [SLITHER-N] findings to promote.

---

## TASK 1.5: Assumption Dependency Audit

Trust Assumption Table (from design_context.md):
- Depositor: UNTRUSTED
- Beneficiary: UNTRUSTED
- Arbiter: SEMI_TRUSTED (bounds: can only score assigned deals, only before deadline)
- Operator: SEMI_TRUSTED (bounds: self-registered, fee capped at 50%)
- Payment Token: EXTERNAL_DEPENDENCY

| Finding ID | Attack Actor | Actor Trust Level | Within Bounds? | Tag | Original Severity |
|------------|-------------|-------------------|----------------|-----|-------------------|
| FI-1 | UNTRUSTED (depositor / token hook callback) | UNTRUSTED / EXTERNAL | NO — exploits reentrancy gap in deposit() | — | Medium |
| FI-2 | UNTRUSTED (any depositor using FoT token) | UNTRUSTED / EXTERNAL | NO — exploits accounting gap | — | Medium |
| FI-3 | EXTERNAL (token blacklist operator) | EXTERNAL | NO — blacklisting is an external unilateral action creating fund lock | — | Medium |
| FI-4 | EXTERNAL (token deployment choice) | EXTERNAL | NO — deployer error but renders contract non-functional | — | Low |
| FI-5 | EXTERNAL (rebasing token) | EXTERNAL | NO — rebase changes holdings without protocol action | — | Low |
| FI-6 | UNTRUSTED (deployer error) | EXTERNAL | NO — constructor input not validated | — | Low |
| FI-7 | UNTRUSTED (any user direct transfer) | UNTRUSTED | NO — tokens are permanently trapped (user loses funds) | — | Low |
| FI-8 | SEMI_TRUSTED (operator deregisters) | SEMI_TRUSTED | YES — operator deregistering and still getting fee is explicitly within operator's stated trust bounds (self-registers, receives fee on passing deals) | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-9 | N/A (math rounding) | N/A | YES — fee truncation is a consequence of standard integer division, within acceptable protocol math bounds | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-10 | SEMI_TRUSTED (arbiter) | SEMI_TRUSTED | YES — arbiter scoring any value is explicitly within their stated bounds ("score value is unconstrained 0-255" per trust table) | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-11 | SEMI_TRUSTED (arbiter non-response) | SEMI_TRUSTED | YES — omission of scoring is within arbiter's permissible behavior; deadline + refund path is the stated safety valve | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-12 | SEMI_TRUSTED (arbiter == beneficiary self-dealing) | SEMI_TRUSTED | YES — within arbiter's stated unconstrained scoring bounds; depositor chose this arbiter | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-13 | SEMI_TRUSTED (arbiter score > 100) | SEMI_TRUSTED | YES — values 101-255 are functionally identical to 100; no impact beyond spec semantics | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |
| FI-14 | SEMI_TRUSTED (arbiter scores at deadline boundary) | SEMI_TRUSTED | YES — scoring at exact deadline is within arbiter's time-bounded permission (L123: `>` allows == boundary) | [ASSUMPTION-DEP: WITHIN-BOUNDS] | Informational |

**Key result**: No findings require `[ASSUMPTION-DEP: TRUSTED-ACTOR]` tag (no FULLY_TRUSTED actor in this contract — there is no governance, no DAO, no multisig owner). All informational findings involving semi-trusted roles are tagged `[ASSUMPTION-DEP: WITHIN-BOUNDS]`. The 3 Medium and 4 Low findings involve UNTRUSTED actors or EXTERNAL dependencies and carry no assumption dependency tags.

---

## Side Effect Trace Audit

### Side Effect Trace Summary

| # | External Call | Side Effect | Token Type | Landing | Consuming Code | Handled? | Breadth Coverage | Finding |
|---|---------------|-------------|------------|---------|----------------|----------|------------------|---------|
| 1 | deposit() L103: paymentToken.transferFrom(msg.sender, address(this), uint256(amount)) | Standard ERC20: no side effect. ERC777: onTokensReceived callback fired on recipient. FoT: fee deducted in transit. | paymentToken (same token) | address(this) for standard; FoT: (amount - fee) lands at address(this) | balances mapping (written only via score/refund/withdraw, never reads balanceOf(this)) | ERC777 re-entry: NOT handled (no reentrancy guard, state written after call) → FI-1. FoT: NOT handled (amount recorded pre-fee) → FI-2. Standard: handled correctly. | CS-1, CS-3, AC-2, AC-1 all cover these paths | FI-1 (ERC777), FI-2 (FoT) |
| 2 | withdraw() L161: paymentToken.transfer(msg.sender, amount) | Standard ERC20: no side effect. Blacklistable: reverts if recipient/contract blacklisted. Non-bool return: reverts on ABI decode. | paymentToken | msg.sender | N/A — this is the exit call | Blacklist: NOT handled (no withdrawTo alternative) → FI-3. Non-bool: NOT handled (IERC20 declares returns(bool)) → FI-4. Standard: handled correctly. | AC-4, CS-2 cover these paths | FI-3 (blacklist), FI-4 (non-bool) |

### Side Effect: Can Callback Recipient Selectively Revert? (Question 3g)

**transferFrom at L103 (ERC777 onTokensReceived callback)**:
- The callback fires on `address(this)` (the contract itself, not an external recipient)
- The contract has no `tokensReceived` hook implementation
- An ERC777 token calls `onTokensReceived` on the token recipient — that is `address(this)`
- Since the contract does NOT implement ERC777 `IERC777Recipient`, ERC777 tokens check if the recipient has registered via ERC1820 — if not registered, the ERC777 spec allows the transfer to proceed
- However, the concern with FI-1 is not a selective-revert callback but rather a re-entrant CALL BACK INTO deposit() via a malicious token's transferFrom implementation
- This is a token-level attack, not a receiver-level callback selective revert pattern
- **Assessment**: Selective revert by callback recipient is NOT applicable here (the receiver is the contract itself with no hooks). The reentrancy concern in FI-1 is via a malicious token contract, not a receiver callback.

**transfer at L161 (standard ERC20)**:
- Transfer is to msg.sender (the withdrawing user)
- Standard ERC20 has no callbacks on transfer to EOA/recipient
- Selective revert by recipient: Not applicable (no callback mechanism in standard ERC20)

### New Side Effect Findings

None. All identified side effect concerns are already captured in existing findings (FI-1 through FI-4).

### Side Effect Coverage Gaps (UNKNOWN entries)

The attack_surface.md lists `Side-Effect?` as "Standard ERC20" for paymentToken (not marked UNKNOWN). However, the Token Flow Matrix entry states "Standard ERC20" which implicitly covers the known standard case. The non-standard cases (ERC777, FoT, blacklistable, rebasing) were all probed adversarially by breadth agents. No residual UNKNOWN entries require production verification.

---

## TASK 3: Elevated Signal Audit

From attack_surface.md, the following [ELEVATION] tags were detected:

| # | Signal | Tag Type | Addressed by Finding? | Finding ID | If Not Addressed |
|---|--------|----------|----------------------|-----------|-----------------|
| 1 | `balances` mapping is internal accounting, NOT derived from token.balanceOf(address(this)); unsolicited ERC20 transfers not tracked; no reconciliation | BALANCE_DEPENDENT | YES | FI-7 (trapped unsolicited tokens), FI-2 (FoT insolvency — related to balance divergence) | N/A |
| 2 | Arbiter is SEMI_TRUSTED; controls fund routing via score(); set per-deal; unconstrained value param | SEMI_TRUSTED_ROLE (ARBITER) | YES | FI-10 (arbiter unconstrained power), FI-14 (deadline boundary), FI-12 (self-dealing) | N/A |
| 3 | Operator self-registers; receives fee; registration can be revoked; existing deals still reference | SEMI_TRUSTED_ROLE (OPERATOR) | YES | FI-8 (deregistration no effect) | N/A |
| 4 | deadline is uint32; score() requires `<= deadline`; refund() requires `> deadline`; boundary at == | DEADLINE_GATING | YES | FI-14 (deadline boundary condition) | N/A |
| 5 | Fee = total * feeBps / 10_000; capped 50%; truncation toward zero | FEE_MECHANISM | YES | FI-9 (fee truncation), FI-2 (FoT insolvency also affects fee settlement) | N/A |

**Result**: ALL [ELEVATION] signals are addressed by existing findings. No unaddressed signals require new depth flag.

---

## TASK 4: Depth Candidates

### Categorized by Domain

**Token Flow**: FI-1 (reentrancy via ERC777 — double transferFrom), FI-2 (FoT insolvency — balance vs ledger), FI-3 (blacklist lock — no withdrawal alternative), FI-4 (non-bool token — ABI decode revert), FI-5 (rebasing token drift), FI-7 (unsolicited token trap)

**State Trace**: FI-8 (operator deregistration state consistency), FI-12 (arbiter == beneficiary self-dealing)

**Edge Case**: FI-6 (zero-address constructor), FI-9 (fee truncation boundary), FI-13 (score value range), FI-14 (deadline boundary exact-timestamp)

**External**: FI-10 (arbiter unconstrained — trust/design), FI-11 (no early cancel — design)

### Second Opinion Targets (PARTIAL Findings)

| Finding ID | Domain | Breadth Reasoning | Potential Enablers |
|------------|--------|-------------------|--------------------|
| FI-1 | Token Flow | CS-1: PARTIAL because token must be ERC777/hookable (external precondition). AC-2: CONFIRMED for hookable tokens. Merged as PARTIAL. | Enabler: paymentToken deployed as ERC777. Second opinion should confirm whether ERC777 onTokensReceived fires on the token recipient (address(this)) when the SENDER initiates transferFrom, or only on the sender. If the callback fires on the SENDER's side, the re-entry path does not exist as described. |
| FI-5 | Token Flow | CS-4: PARTIAL — rebasing tokens are niche external precondition. Low severity appropriate. | Enabler: paymentToken is rebasing (e.g., stETH unwrapped form, AMPL). No additional investigation needed given Low severity. |

### TASK 4.5: Quick Chain Pre-Scan

Checking Low severity findings with non-empty Postcondition Types for chain escalation:

| Low Finding | Postcondition | Matching Medium+ Finding | Missing Precondition | Escalation |
|-------------|---------------|--------------------------|---------------------|------------|
| FI-4 (non-bool token DoS) | STATE (complete DoS of deposit/withdraw) | FI-2 (FoT insolvency) — different precondition | FI-2 requires FoT; FI-4 requires non-bool return; different token types, no chain | NONE |
| FI-5 (rebasing drift) | BALANCE (negative rebase → insolvency same as FI-2) | FI-2 (FoT insolvency) — same postcondition type | Both require specific token types; they are parallel paths to same end state, not a chain | NONE |
| FI-6 (zero-addr constructor) | STATE (DoS at construction) | None — deployment-time error, no chain with runtime bugs | N/A | NONE |
| FI-7 (unsolicited token trap) | BALANCE (tokens trapped) | FI-1 (reentrancy) — FI-1 also traps tokens. FI-1 postcondition (trapped tokens from double-pull) partially creates FI-7's postcondition | FI-1's trapped tokens add to the pool of "trapped tokens with no balances entry" but this doesn't enable a new attack vector since no sweep function exists anyway | NONE (no escalation, same terminal outcome) |

**No chain escalations identified**. Low findings do not enable distinct Medium+ attacks beyond their own described impact.

---

## Gate Check

### Template Coverage Verification

| Template | Applied By | Evidence |
|----------|------------|---------|
| TOKEN_FLOW_TRACING | Agent 1 (CS-1, CS-3, CS-4, CS-7) | Full checklist executed (L9-L57 of analysis_core_state.md); all 9 applicable sections completed; 2 N/A sections (multi-token) correctly skipped |
| TEMPORAL_PARAMETER_STALENESS | Agent 1 (CS-5) | Full checklist executed (L60-L70); all 5 steps completed; operator registration cached state analyzed |
| ECONOMIC_DESIGN_AUDIT | Agent 1 (CS-6, CS-8) | Full checklist executed (L72-L83); parameter boundary table, invariant identification, fee formula verification all completed; 2 N/A sections (multi-param, emission) correctly skipped |
| SEMI_TRUSTED_ROLES | Agent 2 (AC-3, AC-6, AC-7, AC-8) | Full 6-step analysis for both ARBITER and OPERATOR roles; bidirectional analysis completed; attack scenarios enumerated |
| EXTERNAL_PRECONDITION_AUDIT | Agent 2 (AC-1, AC-4, AC-5) | Interface-level requirements, return value consumption, state dependency mapping all completed; FoT, rebasing, blacklist, bool-return edge cases all analyzed |

**Gate 1 (Template Coverage): PASS** — All 5 required templates applied and documented.

**Gate 2 (Finding Completeness)**: PASS — All [ELEVATION] signals addressed; no orphaned signals; REFUTED finding (AC-7) properly documented and absorbed.
