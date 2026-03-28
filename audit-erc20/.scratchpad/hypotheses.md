# Hypotheses
# Chain Agent 1 — Phase 4c
# ThresholdGatedDrainERC20

---

## Hypothesis Table

| Hypothesis | Title | Severity | Verdict | Constituent Findings | Root Cause |
|------------|-------|----------|---------|---------------------|------------|
| H-1 | Fee-on-Transfer Token Causes Progressive Contract Insolvency | Medium | CONFIRMED | TF-1 (canonical), RE-1, DEPTH-TF-1, DEPTH-EC-9 | No balance-delta accounting at deposit; d.amount credits nominal amount, not actual received |
| H-2 | Rebasing Token Balance Desynchronization | Medium | CONFIRMED | TF-2 (canonical), RE-7, DEPTH-TF-2 | No rebase-sync mechanism; internal accounting diverges from actual token balance |
| H-3 | Blacklisted/Non-Withdrawable Users' Funds Permanently Locked | Medium | CONFIRMED | TF-4 (canonical), RE-8, DEPTH-TF-3, BLIND-A4 | No alternative withdrawal path, no admin rescue, no proxy withdrawal |
| H-4 | Token ABI Incompatibility Causes Full DoS | Low | CONFIRMED | TF-3 (canonical), RE-5, DEPTH-TF-8, DEPTH-EX-2, BLIND-A1 | Custom IERC20 interface expects bool return; ABI decode failure for non-bool tokens; double-entry-point token variant |
| H-5 | ERC777 Deposit Reentrancy — Self-Attack via Same-ID Overwrite | Low | CONFIRMED | TF-5 (canonical), DEPTH-TF-4, DEPTH-EX-1 | IbE ordering in deposit(); transferFrom before state writes; DealExists check bypassed at reentry |
| H-6 | ERC777 tokensReceived DoS — Contract Lacks Recipient Registration | Low | CONTESTED | DEPTH-TF-5 | No ERC777TokensRecipient implementation; strict ERC777 tokens would cause full DoS on deposit |
| H-7 | Depositor Self-as-Arbiter and Arbiter-Operator Role Overlap | Low | CONFIRMED | RE-3 (canonical), DEPTH-ST-6, BLIND-C1 | No role separation enforcement between depositor/arbiter/operator; depositor gains unilateral control; arbiter=operator creates fee bias |
| H-8 | Arbiter Timing Manipulation — Deadline Asymmetry and Omission Grief | Low | CONFIRMED | RE-9 (canonical), VS-1, VS-5, BLIND-B4, DEPTH-EC-2 | Asymmetric > vs <= deadline operators; arbiter retains exclusive 1-block window at deadline; no scoring penalty allows indefinite grief until deadline |
| H-9 | Arbiter Unilateral Power Over Fund Routing (Design) | Informational | CONFIRMED | RE-2 | By-design arbiter control; SEMI_TRUSTED role determines outcome |
| H-10 | Operator Deregistration Has No Effect on Existing Deals (Snapshot Semantics) | Informational | CONFIRMED | RE-4 (canonical), DEPTH-ST-1, SGI-3 | Registration checked at deposit only; snapshot stored in deal struct; not re-verified at score |
| H-11 | Role Overlap: Depositor=Beneficiary and Operator=Beneficiary | Informational | CONFIRMED | RE-6 (canonical), BLIND-C4 | No role separation checks for depositor=beneficiary or operator=beneficiary; accounting is correct but semantics are collapsed |
| H-12 | Unsolicited Tokens and ETH Permanently Locked | Informational | CONFIRMED | TF-6 (canonical), DEPTH-TF-9, BLIND-B3 | No sweep function; internal accounting uses balances mapping not balanceOf; no receive()/fallback() but ETH can arrive via SELFDESTRUCT |
| H-13 | No Zero-Address Validation for paymentToken in Constructor | Informational | CONFIRMED | SA-1 | Constructor accepts address(0) for paymentToken without revert |
| H-14 | Deal Slots Permanently Consumed — Non-Zeroed Amount After Settlement | Informational | CONFIRMED | SA-2 (canonical), DEPTH-ST-2, SGI-1 | d.amount never zeroed post-settlement; dual sentinel blocks ID reuse; off-chain accounting may double-count |
| H-15 | Score Value Not Bounded to 0-100 — Event Data Quality | Informational | CONFIRMED | SA-3 (canonical), DEPTH-EC-5 | uint8 value range 0-255 vs meaningful 0-100; values 101-255 are semantically equivalent to 100; DealScored event emits raw value |
| H-16 | Accumulated Balance May Exceed Per-Transaction Transfer Cap | Low | CONFIRMED | BLIND-A2 | No partial withdrawal; all-or-nothing transfer may exceed token per-tx cap on some tokens |
| H-17 | Fee Rounds to Zero for Small Amounts Despite Non-Zero feeBps | Informational | CONFIRMED | BLIND-A3 (canonical), BLIND-B1, DEPTH-EC-1 | Integer division truncation: total * feeBps / 10_000 = 0 when total * feeBps < 10_000; operator earns nothing despite registration requirement |
| H-18 | DealScored Event Omits Refund Amount on Fail Branch | Informational | CONFIRMED | BLIND-B2 | Fail branch emits 0,0 for beneficiaryAmount and operatorFee; actual depositor refund amount not in event |
| H-19 | Destroyed Arbiter Contract Causes Deal Lockout Until Deadline | Low | CONFIRMED | BLIND-C2, **CH-3** | Self-destructed or incapable arbiter contract cannot call score(); deal locked until deadline refund; **upgraded from Info to Low via CH-3 (combined with H-22, creates effective permanent lock)** |
| H-20 | No On-Chain Deal State Getter — Private Mapping Limits Integrations | Informational | CONFIRMED | BLIND-C3 | deals mapping is private; no getDeal() view; integrators must use event replay or storage reads |
| H-21 | Operator Field Stored Without Validation When feeBps=0 | Informational | CONFIRMED | VS-2 | When feeBps=0, operator parameter accepted without address(0) or registration checks; stored as dead data |
| H-22 | No Maximum Deadline Enforced — Near-Infinite Deal Lock Possible | Informational | CONFIRMED | VS-3 (canonical), DEPTH-EC-3 | uint32 deadline allows value up to year ~2106; no practical upper bound; year-2106 overflow blocks all scoring |
| H-23 | Token Conservation Invariant Relies Solely on d.settled Boolean | Low | CONFIRMED | VS-4 | d.amount never zeroed; invariant is implicit not explicit; structural fragility if code extended |
| H-24 | Depositor Access Control in refund() Is Implicit via Mapping Key | Informational | CONFIRMED | VS-6 | deals[msg.sender][id] implicitly enforces depositor-only access; no explicit guard documented |

---

## Chain Hypotheses

| Chain ID | Finding A | Finding B | Chain Severity | Upgrade? |
|----------|-----------|-----------|----------------|----------|
| CH-1 | H-1 (FoT insolvency) | H-3 (blacklist lock) | Medium | No |
| CH-2 | H-3 (blacklist lock) | H-8 (arbiter timing) | Medium | No |
| CH-3 | H-19 (destroyed arbiter) | H-22 (no max deadline) | Low | Yes (Info -> Low) |

---

## Detailed Hypothesis Descriptions

### H-1: Fee-on-Transfer Token Causes Progressive Contract Insolvency

**Severity**: Medium
**Impact**: High (direct fund loss for last withdrawers) x Likelihood: Medium (requires fee-on-transfer token as paymentToken — deployer controls this choice, but no validation prevents it)
**Root Cause**: The contract credits `d.amount` (nominal amount) to the deal at L109 without measuring actual tokens received via a balance-delta check at L103. For fee-on-transfer tokens, `actual_received = amount * (1 - fee_rate)`, creating a deficit of `amount * fee_rate` per deposit.
**Cascade**: Last ~1% (proportional to fee rate) of withdrawers by value are permanently locked out. First withdrawers succeed fully — "musical chairs" insolvency.
**Location**: ThresholdGatedDrainERC20.sol:L103, L109
**Evidence**: [CODE], [TRACE], [BOUNDARY], [VARIATION] — 3+ depth tags from DEPTH-TF-1 and DEPTH-EC-9
**Fix**: Use balance-delta pattern: `uint256 before = token.balanceOf(address(this)); token.transferFrom(...); uint256 received = token.balanceOf(address(this)) - before; d.amount = uint96(received);`

---

### H-2: Rebasing Token Balance Desynchronization

**Severity**: Medium
**Impact**: High (insolvency on negative rebase; locked surplus on positive rebase) x Likelihood: Medium (requires rebasing token — deployer choice)
**Root Cause**: No mechanism exists to sync internal accounting with actual token balance changes from rebases. The contract stores `d.amount` at deposit time and credits `balances[]` from this snapshot. Rebase events change actual balance without updating any internal state.
**Location**: ThresholdGatedDrainERC20.sol:L103, L109, L157-L163
**Evidence**: [CODE], [TRACE], [VARIATION], [BOUNDARY] — 3+ depth tags from DEPTH-TF-2
**Fix**: Document token requirements (no rebasing tokens) or implement a balance-sync mechanism.

---

### H-3: Blacklisted/Non-Withdrawable Users' Funds Permanently Locked

**Severity**: Medium
**Impact**: High (permanent per-user fund loss) x Likelihood: Medium (requires blocklist token AND user being blocklisted, OR non-withdrawable contract address chosen by depositor)
**Root Cause**: `withdraw()` is the only fund exit path. It calls `paymentToken.transfer(msg.sender, amount)`. If msg.sender is blocklisted by the token, transfer reverts. If msg.sender is a contract that cannot call withdraw(), funds are stranded. No admin rescue, no proxy withdrawal, no alternative exit.
**Includes**: BLIND-A4 (non-withdrawable contract) as a distinct vector with the same impact pattern.
**Location**: ThresholdGatedDrainERC20.sol:L157-L163
**Evidence**: [CODE], [TRACE], [BOUNDARY], [VARIATION] — 3+ depth tags from DEPTH-TF-3
**Fix**: Add an emergency `withdrawTo(address recipient)` function or admin rescue mechanism.

---

### H-4: Token ABI Incompatibility Causes Full DoS

**Severity**: Low
**Impact**: High (complete protocol DoS) x Likelihood: Low (deployment-time issue — deployer would discover immediately on first deposit attempt)
**Root Cause**: Custom IERC20 interface declares `returns (bool)`. Solidity 0.8.28 strict ABI decoder reverts on 0-byte return data. Tokens like USDT (Ethereum mainnet) return nothing — ABI decode fails before the `if (!ok)` check.
**Includes**: BLIND-A1 (double-entry-point token variant) as a related DoS vector.
**Location**: ThresholdGatedDrainERC20.sol:L4-L7, L103, L161
**Evidence**: [CODE], [TRACE], [VARIATION], [BOUNDARY] — 3+ depth tags from DEPTH-TF-8 and DEPTH-EX-2
**Fix**: Use OpenZeppelin's `SafeERC20.safeTransfer` / `safeTransferFrom`.

---

### H-5: ERC777 Deposit Reentrancy — Self-Attack via Same-ID Overwrite

**Severity**: Low
**Impact**: Medium (fund loss for depositor — self-inflicted) x Likelihood: Low (requires ERC777 token + depositor's own hook triggering same-ID reentry)
**Root Cause**: IbE ordering in deposit() — `transferFrom` at L103 executes before state writes at L106-L112. During the transferFrom callback (ERC777 `tokensToSend`), `d.amount == 0` so DealExists check passes again. Same-ID reentry causes double token pull; inner deal parameters are overwritten by outer call. Extra tokens permanently locked.
**Third-party attack**: REFUTED — `tokensToSend` fires on msg.sender only; deal mapping keyed by msg.sender prevents cross-user manipulation.
**Location**: ThresholdGatedDrainERC20.sol:L100-L112
**Evidence**: [CODE], [TRACE], [BOUNDARY], [VARIATION] — 3+ depth tags from DEPTH-TF-4 and DEPTH-EX-1
**Fix**: Add a reentrancy guard or apply CEI pattern (write state before transferFrom).

---

### H-6: ERC777 tokensReceived DoS — Contract Lacks Recipient Registration

**Severity**: Low
**Impact**: High (complete DoS if strict ERC777) x Likelihood: Low (requires strict ERC777 implementation as paymentToken — many ERC777 tokens are permissive)
**Root Cause**: The contract does not implement `IERC777Recipient` or register with ERC1820. Strict ERC777 implementations revert on transfer to unregistered recipient contracts.
**Verdict**: CONTESTED — depends on specific ERC777 implementation used.
**Location**: ThresholdGatedDrainERC20.sol:L103
**Evidence**: [CODE], [TRACE], [VARIATION] — from DEPTH-TF-5

---

### H-7: Depositor Self-as-Arbiter and Arbiter-Operator Role Overlap

**Severity**: Low
**Impact**: Medium (depositor bypasses escrow neutrality; arbiter-operator has fee bias) x Likelihood: Low (requires specific role configuration; depositor controls deal creation)
**Root Cause**: No constraint prevents depositor == arbiter, arbiter == operator, or any multi-role combination. Depositor-as-arbiter can immediately score to bypass deadline wait. Arbiter-as-operator has financial incentive to always score PASS (earns fee).
**Location**: ThresholdGatedDrainERC20.sol:L79-L115, L118-L140
**Evidence**: [CODE], [TRACE], [VARIATION] — from RE-3, DEPTH-ST-6, BLIND-C1

---

### H-8: Arbiter Timing Manipulation — Deadline Asymmetry and Omission Grief

**Severity**: Low
**Impact**: Medium (funds locked until deadline; last-moment front-run at deadline block) x Likelihood: Medium (arbiter is SEMI_TRUSTED; omission is always available; deadline front-run requires mempool monitoring)
**Root Cause**: (1) No penalty for arbiter not scoring before deadline — funds time-locked. (2) At `block.timestamp == deadline`, score() succeeds but refund() reverts — arbiter gets exclusive 1-block window. Arbiter can front-run depositor's refund tx at deadline block.
**Location**: ThresholdGatedDrainERC20.sol:L123, L147
**Evidence**: [CODE], [TRACE], [BOUNDARY] — from RE-9, VS-1, VS-5, BLIND-B4

---

### H-9: Arbiter Unilateral Power Over Fund Routing (Design)

**Severity**: Informational
**Root Cause**: By design — arbiter is SEMI_TRUSTED and controls score outcome. Depositor accepts this trust at deal creation.
**Location**: ThresholdGatedDrainERC20.sol:L118-L140

---

### H-10: Operator Deregistration Has No Effect on Existing Deals

**Severity**: Informational
**Root Cause**: Snapshot semantics — registration checked at deposit only; deal struct stores operator address immutably.
**Location**: ThresholdGatedDrainERC20.sol:L73-L76, L95-L98, L132-L134

---

### H-11: Role Overlap: Depositor=Beneficiary and Operator=Beneficiary

**Severity**: Informational
**Root Cause**: No role separation checks. Accounting is correct (all credits sum to total). Semantic concern only.
**Location**: ThresholdGatedDrainERC20.sol:L79-L115, L128-L134

---

### H-12: Unsolicited Tokens and ETH Permanently Locked

**Severity**: Informational
**Root Cause**: No sweep function; internal accounting; no receive()/fallback().
**Location**: ThresholdGatedDrainERC20.sol (contract-level)

---

### H-13: No Zero-Address Validation for paymentToken in Constructor

**Severity**: Informational
**Root Cause**: Constructor does not validate `_paymentToken != address(0)`.
**Location**: ThresholdGatedDrainERC20.sol:L68-L70

---

### H-14: Deal Slots Permanently Consumed — Non-Zeroed Amount After Settlement

**Severity**: Informational
**Root Cause**: d.amount never zeroed; dual sentinel blocks reuse; off-chain systems may double-count.
**Location**: ThresholdGatedDrainERC20.sol:L109, L125, L149

---

### H-15: Score Value Not Bounded to 0-100 — Event Data Quality

**Severity**: Informational
**Root Cause**: uint8 allows 0-255; threshold validated 1-100 at deposit; score value not validated.
**Location**: ThresholdGatedDrainERC20.sol:L118, L128

---

### H-16: Accumulated Balance May Exceed Per-Transaction Transfer Cap

**Severity**: Low
**Root Cause**: No partial withdrawal; all-or-nothing transfer.
**Location**: ThresholdGatedDrainERC20.sol:L157-L163

---

### H-17: Fee Rounds to Zero for Small Amounts Despite Non-Zero feeBps

**Severity**: Informational
**Root Cause**: Integer division truncation.
**Location**: ThresholdGatedDrainERC20.sol:L129, L132-L134

---

### H-18: DealScored Event Omits Refund Amount on Fail Branch

**Severity**: Informational
**Root Cause**: Fail branch emits 0,0 for amounts; actual refund not in event.
**Location**: ThresholdGatedDrainERC20.sol:L138

---

### H-19: Destroyed Arbiter Contract Causes Deal Lockout Until Deadline

**Severity**: Low (upgraded from Informational via CH-3)
**Root Cause**: No guard preventing destructible contract as arbiter; refund path available post-deadline. Combined with H-22 (no max deadline), creates effective permanent lock.
**Location**: ThresholdGatedDrainERC20.sol:L118-L140, L143-L154

---

### H-20: No On-Chain Deal State Getter

**Severity**: Informational
**Root Cause**: Private mapping, no view function.
**Location**: ThresholdGatedDrainERC20.sol:L23

---

### H-21: Operator Field Stored Without Validation When feeBps=0

**Severity**: Informational
**Root Cause**: Validation only activates when feeBps > 0; dead data stored.
**Location**: ThresholdGatedDrainERC20.sol:L95-L98, L108

---

### H-22: No Maximum Deadline Enforced

**Severity**: Informational
**Root Cause**: uint32 allows up to year 2106; no practical upper bound check.
**Location**: ThresholdGatedDrainERC20.sol:L85, L92, L110

---

### H-23: Token Conservation Invariant Relies Solely on d.settled Boolean

**Severity**: Low
**Root Cause**: d.amount never zeroed; invariant is implicit; structural fragility.
**Location**: ThresholdGatedDrainERC20.sol:L109, L125, L149

---

### H-24: Depositor Access Control in refund() Is Implicit

**Severity**: Informational
**Root Cause**: deals[msg.sender][id] encodes depositor identity implicitly.
**Location**: ThresholdGatedDrainERC20.sol:L143-L154

---

### CH-3: Destroyed Arbiter + Extreme Deadline = Effective Permanent Fund Lock

**Severity**: Low
**Type**: Chain hypothesis
**Source Findings**: H-19 (destroyed arbiter, originally Informational) + H-22 (no max deadline, Informational)
**Impact**: Medium (conditional permanent fund loss — functionally permanent lock for ~80 years) x Likelihood: Low (requires depositor to choose destructible contract as arbiter AND extreme deadline — partially self-inflicted)
**Root Cause**: score() at L118-L140 requires `msg.sender == d.arbiter` — impossible if arbiter contract is destroyed. refund() at L143-L154 requires `block.timestamp > d.deadline` — blocked for decades if deadline is set to uint32.max. No alternative exit path exists.
**Combined Attack Sequence**:
1. Depositor creates deal with arbiter = smart contract, deadline = uint32.max (~year 2106)
2. Arbiter contract self-destructs or becomes permanently non-functional
3. score() cannot be called — arbiter cannot transact
4. refund() blocked until ~2106 — `block.timestamp <= d.deadline` for ~80 years
5. Funds effectively permanently locked
**Location**: ThresholdGatedDrainERC20.sol:L118-L140, L143-L154, L85, L92, L110
**Evidence**: [CODE] — chain logic from H-19 + H-22 depth analysis
**Fix**: Add maximum deadline cap (e.g., 1 year) or add emergency admin rescue for deals where arbiter is non-functional.

---

## Verification Priority Order

1. **H-1** (Medium, CONFIRMED) — Fee-on-transfer insolvency — highest impact, well-evidenced
2. **H-2** (Medium, CONFIRMED) — Rebasing desync — same impact class as H-1
3. **H-3** (Medium, CONFIRMED) — Blacklist/non-withdrawable fund lock — permanent per-user loss
4. **H-8** (Low, CONFIRMED) — Arbiter timing manipulation — combines multiple related findings
5. **H-4** (Low, CONFIRMED) — Token ABI DoS — deployment-time issue
6. **H-5** (Low, CONFIRMED) — ERC777 reentrancy self-attack
7. **H-6** (Low, CONTESTED) — ERC777 tokensReceived DoS
8. **H-7** (Low, CONFIRMED) — Role overlap
9. **CH-3** (Low, chain) — Destroyed arbiter + extreme deadline = effective permanent lock
10. **H-16** (Low, CONFIRMED) — Transfer cap accumulation
11. **H-23** (Low, CONFIRMED) — Implicit invariant
12. **H-9 through H-22, H-24** (Informational) — Design observations and quality findings
