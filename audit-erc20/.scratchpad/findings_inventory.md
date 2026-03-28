# Findings Inventory
# Phase 4a — Inventory Agent Pass
# Source: analysis_roles_external.md (RE-1 through RE-9), analysis_token_flow.md (TF-1 through TF-6)
# Static: static_analysis.md (SA-1 through SA-5)

---

## 1. Findings Inventory Table

| Finding ID | Agent | Severity | Location | Title | Verdict | Step Execution Issues | Rules Applied Issues |
|------------|-------|----------|----------|-------|---------|----------------------|---------------------|
| RE-1 | Roles/External | Medium | L103,L109,L126-L137,L150-L151 | Fee-on-Transfer Token Causes Protocol Insolvency | CONFIRMED | None | None |
| RE-2 | Roles/External | Informational | L118-L140 | Arbiter Has Unilateral Power to Determine Fund Routing | CONFIRMED | None | None |
| RE-3 | Roles/External | Low | L79-L115, L118-L140 | Depositor Can Self-Assign as Arbiter to Create One-Sided Escrow | CONFIRMED | None | None |
| RE-4 | Roles/External | Informational | L73-L76, L95-L98, L132-L134 | Operator Deregistration Has No Effect on Existing Deals | CONFIRMED | None | None |
| RE-5 | Roles/External | Low | L4-L7, L103, L161 | Non-Bool-Returning ERC20 Tokens Cause Permanent Revert | CONFIRMED | None | None |
| RE-6 | Roles/External | Informational | L79-L115 | Depositor Can Also Be Beneficiary, Creating Self-Dealing Loop | CONFIRMED | None | None |
| RE-7 | Roles/External | Medium | L103,L109,L126,L150-L151,L157-L162 | Rebasing Token as paymentToken Breaks Solvency Invariant | CONFIRMED | None | None |
| RE-8 | Roles/External | Low | L157-L163 | Blocklisted Token Recipient Causes Permanent Fund Lock | CONFIRMED | None | None |
| RE-9 | Roles/External | Low | L118-L140, L143-L154 | Arbiter Omission Grief — No Penalty for Not Scoring | CONFIRMED | None | None |
| TF-1 | Token Flow | Medium | L103,L109,L126-L134,L150-L151 | Fee-on-Transfer Token Causes Progressive Contract Insolvency | CONFIRMED | None | None |
| TF-2 | Token Flow | Medium | L103,L109,L157-L163 | Rebasing Token Balance Desynchronization | CONFIRMED | None | None |
| TF-3 | Token Flow | Low | L103-L104, L161-L162 | Incompatibility with Non-Bool-Returning ERC20 Tokens (USDT) | CONFIRMED | None | None |
| TF-4 | Token Flow | Medium | L157-L163 | Blacklisted Users' Funds Permanently Locked with No Recovery | CONFIRMED | None | None |
| TF-5 | Token Flow | Low | L100-L112 | Deposit Reentrancy with ERC777 Tokens Allows Double Token Pull | PARTIAL | None | None |
| TF-6 | Token Flow | Informational | (contract-level) | No Sweep Function for Tokens Sent Directly to Contract | CONFIRMED | None | None |
| SA-1 | Static | Informational | L68-L70 | No zero-address check for paymentToken in constructor | (promoted) | N/A | N/A |
| SA-2 | Static | Informational | L101 | Deal slots permanently consumed — id reuse blocked after settlement | (promoted) | N/A | N/A |
| SA-3 | Static | Informational | L118,L128 | Score value not bounded to 0-100 (arbiter can submit 0-255) | (promoted) | N/A | N/A |

---

## 2. Deduplication Map (Cross-Agent Overlaps)

The following findings from different agents cover the same root cause and must be merged:

| Canonical ID | Absorbed IDs | Root Cause | Merge Notes |
|-------------|-------------|------------|-------------|
| **TF-1** (keep) | RE-1 | Fee-on-transfer token causes insolvency via amount crediting mismatch | TF-1 has deeper evidence: [TRACE], [BOUNDARY], [VARIATION] tags. RE-1 has same root cause but less evidence. |
| **TF-2** (keep) | RE-7 | Rebasing token causes balance desync | TF-2 has [VARIATION] and [TRACE] depth tags. RE-7 has same root cause. |
| **TF-3** (keep) | RE-5 | Non-bool-returning ERC20 tokens (USDT) cause DoS | TF-3 has [TRACE] depth tags. RE-5 covers the same root cause. |
| **TF-4** (keep) | RE-8 | Blacklisted user permanent fund lock | TF-4 has [TRACE] and [BOUNDARY] tags. RE-8 covers same root cause. |

**Unique findings (no overlap)**:
- RE-2: Arbiter unilateral power (design/informational — SEMI_TRUSTED role analysis)
- RE-3: Depositor self-as-arbiter (Low)
- RE-4: Operator deregistration no effect on existing deals (Informational)
- RE-6: Depositor can also be beneficiary (Informational)
- RE-9: Arbiter omission grief (Low)
- TF-5: ERC777 reentrancy on deposit (PARTIAL, Low)
- TF-6: No sweep function for unsolicited tokens (Informational)
- SA-1: No zero-address check on constructor (Informational)
- SA-2: Deal slots permanently consumed (Informational)
- SA-3: Score value unbounded at 0-255 (Informational)

---

## 3. Deduplicated Findings Summary (post-merge)

After deduplication, **14 unique findings** remain:

| Unified ID | Severity | Title | Source | Verdict |
|-----------|----------|-------|--------|---------|
| U-1 | Medium | Fee-on-Transfer Token Causes Progressive Contract Insolvency | TF-1 (absorbs RE-1) | CONFIRMED |
| U-2 | Medium | Rebasing Token Balance Desynchronization | TF-2 (absorbs RE-7) | CONFIRMED |
| U-3 | Medium | Blacklisted Users' Funds Permanently Locked with No Recovery | TF-4 | CONFIRMED |
| U-4 | Low | Incompatibility with Non-Bool-Returning ERC20 Tokens (USDT) | TF-3 (absorbs RE-5) | CONFIRMED |
| U-5 | Low | Depositor Can Self-Assign as Arbiter | RE-3 | CONFIRMED |
| U-6 | Low | Arbiter Omission Grief — No Penalty for Not Scoring | RE-9 | CONFIRMED |
| U-7 | Low | Deposit Reentrancy with ERC777 Tokens (Self-Attack) | TF-5 | PARTIAL |
| U-8 | Informational | Arbiter Has Unilateral Power to Determine Fund Routing | RE-2 | CONFIRMED |
| U-9 | Informational | Operator Deregistration Has No Effect on Existing Deals | RE-4 | CONFIRMED |
| U-10 | Informational | Depositor Can Also Be Beneficiary (Self-Dealing Loop) | RE-6 | CONFIRMED |
| U-11 | Informational | No Sweep Function for Tokens Sent Directly to Contract | TF-6 | CONFIRMED |
| U-12 | Informational | No Zero-Address Check for paymentToken in Constructor | SA-1 | PROMOTED |
| U-13 | Informational | Deal Slots Permanently Consumed After Settlement | SA-2 | PROMOTED |
| U-14 | Informational | Score Value Not Bounded to 0-100 | SA-3 | PROMOTED |

---

## 4. Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| TF-1/RE-1 | L103,L109 | No balance-delta accounting at deposit | CONFIRMED | Medium | EXTERNAL (fee-on-transfer token) | BALANCE (insolvency) |
| TF-2/RE-7 | L103,L109,L157 | No rebase-sync mechanism | CONFIRMED | Medium | EXTERNAL (rebasing token) | BALANCE (desync) |
| TF-3/RE-5 | L103,L161 | IERC20 interface requires bool return; Solidity 0.8.28 strict ABI | CONFIRMED | Low | EXTERNAL (non-bool token) | EXTERNAL (full DoS) |
| TF-4/RE-8 | L157-L163 | No alternative withdrawal path; no admin rescue | CONFIRMED | Medium | EXTERNAL (token blocklist) | BALANCE,EXTERNAL (permanent lock) |
| TF-5 | L100-L112 | IbE ordering in deposit(); ERC777 tokensToSend hook | PARTIAL | Low | EXTERNAL (ERC777 token) | BALANCE (tokens locked, self-inflicted) |
| TF-6 | contract-level | No sweep function | CONFIRMED | Info | EXTERNAL (unsolicited transfer) | BALANCE (tokens locked) |
| RE-2 | L118-L140 | By-design arbiter unilateral control | CONFIRMED | Info | ACCESS (arbiter = SEMI_TRUSTED) | STATE,BALANCE (fund routing) |
| RE-3 | L79-L115 | No arbiter != depositor check | CONFIRMED | Low | ACCESS (depositor chooses arbiter) | ACCESS (depositor gains unilateral control) |
| RE-4 | L73-L76,L95-L98,L132-L134 | Operator registration cached at deposit, not re-checked at score | CONFIRMED | Info | STATE (cached parameter) | -- (no significant postcondition) |
| RE-6 | L79-L115 | No beneficiary != depositor check | CONFIRMED | Info | ACCESS (depositor chooses beneficiary) | -- (self-dealing, no external harm) |
| RE-9 | L118-L140,L143-L154 | No arbiter scoring incentive or penalty | CONFIRMED | Low | TIMING (deadline-based recovery only) | TIMING (funds locked until deadline) |
| SA-1 | L68-L70 | No address(0) check in constructor | PROMOTED | Info | -- | EXTERNAL (contract unusable if zero) |
| SA-2 | L101 | d.amount never cleared post-settlement | PROMOTED | Info | STATE | -- (UX limitation only) |
| SA-3 | L118,L128 | uint8 value range 0-255 vs threshold 1-100 | PROMOTED | Info | -- | -- (no security impact) |

---

## 5. REFUTED Findings

No findings were marked REFUTED by either breadth agent. TF-5 is PARTIAL (self-attack vector, not REFUTED).

---

## 6. CONTESTED Findings

No findings are CONTESTED. TF-5 (PARTIAL) is the closest — it requires:
- ERC777 as paymentToken (deployer chooses)
- Same-id re-entry (self-attack)
- Depositor to approve 2x amount

**TF-5 second-opinion candidate**: Low priority. The PARTIAL verdict is well-reasoned. Depth agent could confirm whether a different-id reentry creates a non-self-attack vector.

---

## 7. Incomplete Analysis Flags

### Step Execution Review

| Finding | Issues |
|---------|--------|
| RE-1 | `✗6b(no global admin)` — valid reason, acceptable |
| RE-4 | `✗6b(no global admin)` — valid reason, acceptable |
| RE-6 | `✗4(N/A)`, `✗6b(no global admin)` — valid reasons |
| TF-1 | `✗4(N/A single token)`, `✗7(N/A single token)` — valid |
| TF-2 | `✗4(N/A)`, `✗7(N/A)` — valid |
| TF-3 | `✗4(N/A)`, `✗6(N/A)`, `✗7(N/A)` — valid |
| TF-4 | `✗4(N/A)`, `✗6(N/A)`, `✗7(N/A)` — valid |
| TF-5 | `✗4(N/A)`, `✗6(N/A)`, `✗7(N/A)` — valid |
| TF-6 | `✗4(N/A)`, `✗6(N/A)`, `✗7(N/A)`, `✗8(single-step)` — valid |

**No flagged incomplete analysis.** All ✗ annotations carry valid justification reasons. No `?` markers present.

---

## 8. Rule Application Violations

### R6 Review (Semi-trusted role present — bidirectional required)
- RE-2: R6:✓ — bidirectional analysis present ✓
- RE-3: R6:✓ — bidirectional implied (depositor chooses arbiter) ✓
- RE-4: R6:✓ — bidirectional present ✓
- RE-9: R6:✓ — bidirectional present ✓
- TF-1,TF-2,TF-4,TF-5,TF-6: R6:✗(no role) — correct, these are token-type findings not role findings ✓

**No R6 violations.**

### R8 Review (Multi-step or stored external state)
- RE-4: R8:✓ — correctly flagged cached operator registration pattern ✓
- TF-4: R8:✓ — blacklist state changes between scoring and withdrawal ✓
- TF-5: R8:✓ — IbE ordering (transferFrom before state write) ✓

**No R8 violations.**

### R10 Review (Worst-state severity)
All Medium findings (TF-1, TF-2, TF-4) include R10:✓ with worst-state analysis. RE-1 and RE-7 (now absorbed) also included R10:✓.

**No R10 violations.**

### R11 Review (Unsolicited token transfer — external tokens involved)
- TF-1: R11:✓ — fee-on-transfer token is external token behavior ✓
- TF-2: R11:✓ ✓
- TF-4: R11:✓ ✓
- TF-5: R11:✓ ✓
- TF-6: R11:✓ (unsolicited transfer explicitly analyzed) ✓

**No R11 violations.**

### R14 Review (Cross-variable invariant — aggregate variables)
- RE-1/TF-1: R14:✓ — `sum(balances) == actual token balance` invariant checked ✓
- RE-7/TF-2: R14:✓ ✓
- Others correctly ✗ (no aggregate variables) ✓

**No R14 violations.**

---

## 9. Assumption Dependency Cross-Reference (TASK 1.5)

Cross-referencing attack actors against trust assumptions from design_context.md:

| Finding | Primary Attack Actor | Trust Level | Tag Applied |
|---------|---------------------|-------------|-------------|
| U-1 (fee-on-transfer) | paymentToken behavior | PRECONDITION | No tag — token compatibility finding, not role abuse |
| U-2 (rebasing) | paymentToken behavior | PRECONDITION | No tag — token compatibility finding |
| U-3 (blacklist) | Token issuer + UNTRUSTED user (blocklisted) | PRECONDITION | No tag — external token property |
| U-4 (non-bool return) | paymentToken behavior | PRECONDITION | No tag — token compatibility finding |
| U-5 (self-as-arbiter) | Depositor = UNTRUSTED using design gap | UNTRUSTED | No TRUSTED-ACTOR tag (depositor is untrusted); harmfully affects beneficiary trust but depositor acts within-bounds |
| U-6 (arbiter omission) | Arbiter = SEMI_TRUSTED | SEMI_TRUSTED | No TRUSTED-ACTOR tag — SEMI_TRUSTED actors are NOT downgraded |
| U-7 (ERC777 reentrancy) | Depositor (self-attack) = UNTRUSTED | UNTRUSTED | No tag — self-inflicted |
| U-8 (arbiter unilateral power) | Arbiter = SEMI_TRUSTED | SEMI_TRUSTED | No TRUSTED-ACTOR tag — design context explicitly states arbiter is SEMI_TRUSTED(bounds); already graded Informational via R13 |
| U-9 (operator deregister) | Operator = SEMI_TRUSTED | SEMI_TRUSTED | No TRUSTED-ACTOR tag — within-bounds behavior, Informational |
| U-10 (depositor=beneficiary) | Depositor = UNTRUSTED | UNTRUSTED | No tag — self-dealing, no external harm |
| U-11 (no sweep) | External sender (anyone) = UNTRUSTED | UNTRUSTED | No tag |
| U-12 (constructor zero addr) | Deployer | N/A | No tag — deployment-time concern |
| U-13 (deal slot consumed) | N/A (design property) | N/A | No tag |
| U-14 (score unbounded) | Arbiter = SEMI_TRUSTED | SEMI_TRUSTED | No tag — within SEMI_TRUSTED bounds |

**TRUSTED-ACTOR tags applied**: 0 (none required — no findings depend on a FULLY_TRUSTED actor acting maliciously within stated trust assumptions to be exploitable).

**Note on RE-2/U-8**: The arbiter is explicitly classified as SEMI_TRUSTED in both attack_surface.md and design_context.md. The severity is Informational because the R13 anti-normalization analysis determined the harm is by design and the depositor accepts the risk. No TRUSTED-ACTOR downgrade applies (already at Informational floor; SEMI_TRUSTED actors are not downgraded).

---

## 10. Slither Finding Promotion (TASK 2 — Static Analysis)

SLITHER_AVAILABLE = false. Manual static analysis produced SA-1 through SA-5.

| Static ID | Action | Reason |
|-----------|--------|--------|
| SA-1 (zero-address constructor) | **PROMOTE → U-12** | Legitimate deployment risk, worth noting. Informational. |
| SA-2 (deal slot permanently consumed) | **PROMOTE → U-13** | UX limitation with no security impact. Informational. |
| SA-3 (score value 0-255) | **PROMOTE → U-14** | Design observation, Informational. |
| SA-4 (token compatibility summary) | **ABSORBED** | Already fully covered by U-1, U-2, U-3, U-4 |
| SA-5 (deposit CEI note) | **PARTIALLY ABSORBED** | Different-id reentry path is partially covered by TF-5. Static analysis concluded LOW RISK. TF-5 addresses same-id path (PARTIAL finding). Static analysis notes different-id path as bounded — this is an additional observation. See Side Effect Trace below. |

**SA-5 different-id reentry additional analysis**: Static analysis (CHECK 1) notes that different-id reentry creates valid independent deals. No accounting error. The path is bounded by the depositor's own token balance. This is a design observation, not a vulnerability. The static analysis finding aligns with TF-5's "self-attack" conclusion. No new finding generated.

---

## 11. Side Effect Trace Audit (TASK 2 — Token Flow Matrix)

From attack_surface.md, Token Flow Matrix:
- **Unsolicited Transfer?**: YES — tokens can be sent directly to contract
- **Side-Effect?**: Depends on token impl (fee-on-transfer, rebasing, blocklist)
- **Return-Value Check?**: YES — checked with `if (!ok) revert`

### Side-Effect Column Traces

| Side Effect | Finding Coverage | Status | New Finding? |
|-------------|-----------------|--------|-------------|
| Fee-on-transfer: contract receives less than amount | U-1 (TF-1) | COVERED | No |
| Rebasing: actual balance changes without protocol knowledge | U-2 (TF-2) | COVERED | No |
| Blocklist: transfer reverts for blocked addresses | U-3 (TF-4) | COVERED | No |
| Unsolicited direct transfer: permanently locked | U-11 (TF-6) | COVERED | No |
| ERC777 hook reentrancy during transferFrom | U-7 (TF-5) | COVERED (PARTIAL) | No |
| Non-bool return (USDT): ABI decode revert | U-4 (TF-3) | COVERED | No |
| Pausable token: temporary DoS on all operations | TF analysis Sweep 8 | PARTIAL ANALYSIS — addressed in TF sweep as "temporary DoS" | Consider new? |

**Pausable token assessment**: Analysis Agent #2 noted in Sweep 8 that a pausable token creates temporary DoS (not permanent). This was not elevated to a formal finding. This is a subset of the "non-standard token" concern covered by U-4 (DoS pattern). The distinguishing factor is "temporary vs permanent" — pausable token DoS is temporary and self-resolving. Severity would be Low/Informational at most (same class as U-4). **Decision: No new finding needed; include as sub-bullet in U-4 recommendation.**

**Side effects traced**: 7 total, all covered by existing findings. 0 new findings from side effect trace.

---

## 12. Elevated Signal Audit (TASK 3 — [ELEVATE] Tags)

From attack_surface.md Signal Elevation Tags:

| Tag | Signal | Finding Coverage |
|-----|--------|-----------------|
| [BALANCE_DEPENDENT] | Internal balances mapping diverges if unsolicited transfers occur; permanently locked | U-11 (TF-6) — COVERED |
| [SEMI_TRUSTED_ROLE] | Arbiter controls fund routing; can collude, extort, or grief | U-8 (RE-2), U-6 (RE-9) — COVERED |
| [TEMPORAL] | deadline is per-deal; deadline manipulation edge case (miner ±15s at boundary) | RE-9/U-6 griefability check addressed timing. Static analysis CHECK 10 assessed LOW RISK. Not elevated to finding. |
| [FEE_ON_TRANSFER_RISK] | Insolvency via amount mismatch | U-1 (TF-1/RE-1) — COVERED |
| [REBASING_TOKEN_RISK] | Balance desync | U-2 (TF-2/RE-7) — COVERED |
| [ERC20_BLOCKLIST_RISK] | Permanent fund lock | U-3 (TF-4/RE-8) — COVERED |

**Elevated signals without finding coverage**: 0

**Timestamp/deadline edge case note**: The griefability table in RE analysis (score() preconditions) mentions miners can manipulate timestamp ±15s. The static analysis (CHECK 10) concluded LOW RISK because all comparisons use `>` or `<=` (not `==`). The ±15s manipulation would only matter if an arbiter is scoring at exactly the deadline second. This is an inherent blockchain property and not a novel finding. Aligned with design_context.md observation #7 (deadline semantics).

---

## 13. Quick Chain Pre-Scan (TASK 4.5)

Checking Low findings whose postconditions enable Medium+ findings:

| Low Finding | Postcondition | Could Enable Medium+ Finding | Chain Candidate? |
|-------------|--------------|------------------------------|-----------------|
| U-5 (depositor self-as-arbiter) | ACCESS: depositor gains unilateral control | If combined with a deal where beneficiary is an innocent party — depositor can route funds arbitrarily. This is the RE-2 scenario but with depositor as both payer and judge. Effectively amplifies RE-2 concern but doesn't create a new Medium vector (both are design behaviors). | LOW priority — both Low/Info, no escalation |
| U-6 (arbiter omission grief) | TIMING: funds locked until deadline | Could be combined with a long deadline set by the depositor. Time-locked funds = opportunity cost but no fund loss. Could compound with fee-on-transfer (U-1) if many deals are time-locked during a token-fee period, but this is not a meaningful chain. | LOW priority |
| U-7 (ERC777 reentrancy) | BALANCE: unaccounted tokens in contract | Unaccounted tokens slightly worsen solvency (they don't appear in balances[]). If combined with U-1 (fee-on-transfer) + U-7 (ERC777 lock), insolvency is compounded. BUT ERC777 and fee-on-transfer are both PRECONDITION constraints — requires ERC777 AND fee-on-transfer same token, which is unlikely. | VERY LOW priority |
| U-4 (non-bool USDT) | EXTERNAL: full DoS | Cannot combine with insolvency findings (if DoS, no operations occur). Mutually exclusive with U-1/U-2. | NO chain |

**Pre-scan conclusion**: No Low-to-Medium+ escalation chains identified. The most interesting combination (U-5 + U-8) is already addressed by RE-2's bidirectional analysis and the design trust model. No chain hypotheses generated from pre-scan.

**Note on U-1/U-2 severity upgrade potential**: U-1 and U-2 are already Medium. If the token is fee-on-transfer AND rebasing, both effects compound — but these remain Medium individually and do not escalate to High without demonstrating a very specific attack path beyond "last withdrawers lose funds." The postconditions of U-1 and U-2 are both BALANCE-type insolvency — they don't combine to create a new attack class.

---

## 14. Assumption-Dependency Notes for Index Agent

No findings have `[ASSUMPTION-DEP: TRUSTED-ACTOR]` tags.

No findings need TRUSTED-ACTOR severity downgrade.

The arbiter findings (U-6, U-8) involve a SEMI_TRUSTED actor. Per CLAUDE.md report-template.md rules: "Semi-trusted actors (admin, operator, keeper, oracle) are NOT downgraded here — their likelihood is already captured by the matrix." Severities as stated in findings are final.

---

## 15. Depth-Relevant Observations (TASK 4 — pre-write)

These are passed to depth_candidates.md:

1. **TF-5 (ERC777 reentrancy, PARTIAL)**: The self-attack path is confirmed. An open question: can a different-id reentry with malicious ERC777 token create a *third-party* attack (not just self-attack)? The static analysis notes different-id reentry is "bounded by token balance" and not a security issue, but this deserves depth confirmation.

2. **U-3 (blacklist, CONFIRMED Medium)**: The finding is clear but the impact quantification could be strengthened. The two-step pattern (credit to balances, then separate withdrawal) creates a timing window. Depth could verify whether this timing window is exploitable in a targeted way (e.g., can a blocklisted-at-deposit beneficiary still have their funds routed to them by the arbiter?).

3. **Invariant: `sum(balances) == actual token balance`**: Both U-1 and U-2 violate this invariant. A depth agent should confirm: is there any path in the standard ERC20 case where this invariant is violated? The fee/conservation sweep (TF Sweep 9) proves it holds for standard tokens. Depth should confirm no edge case exists.
