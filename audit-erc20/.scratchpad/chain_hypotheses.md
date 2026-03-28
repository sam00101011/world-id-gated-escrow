# Chain Hypotheses
# Chain Agent 2 — Phase 4c
# ThresholdGatedDrainERC20

---

## Chain Summary Table

| Chain ID | Finding A (Blocked/Enhanced) | Missing Precondition / Enhancement | Finding B (Enabler) | Postcondition Match | Chain Severity |
|----------|-------|-------------|---------|------------|--------|
| CH-1 | H-1 (FoT insolvency, Medium) | Blocked user cannot withdraw locked funds | H-3 (blacklist lock, Medium) | Blacklisted user's balance is permanently irrecoverable | Medium (no upgrade) |
| CH-2 | H-3 (blacklist lock, Medium) | Arbiter routes funds to soon-to-be-blacklisted address | H-8 (arbiter timing, Low) | Arbiter delays scoring, creating timing window for blacklist | Medium (no upgrade) |
| CH-3 | H-19 (destroyed arbiter, Info) | Funds locked only until deadline | H-22 (no max deadline, Info) | Extreme deadline extends lockout to decades | Low (upgrade from Info) |

---

## Detailed Chain Hypotheses

### Chain Hypothesis CH-1

#### Blocked Finding (A)
- **ID**: H-1, **Title**: Fee-on-Transfer Token Causes Progressive Contract Insolvency
- **Original Verdict**: CONFIRMED, **Severity**: Medium
- **Postcondition Created**: BALANCE — contract holds fewer tokens than sum(balances); last withdrawers cannot be made whole

#### Enabler Finding (B)
- **ID**: H-3, **Title**: Blacklisted/Non-Withdrawable Users' Funds Permanently Locked
- **Original Verdict**: CONFIRMED, **Severity**: Medium
- **Postcondition Created**: BALANCE — blacklisted user's credited balance is permanently irrecoverable

#### Chain Match
- **Match Strength**: MODERATE
- **Match Reasoning**: H-1 creates a systemic deficit where `sum(balances) > token.balanceOf(contract)`. H-3 creates per-user withdrawal impossibility. When combined: (1) FoT deficit means some funds are already missing, (2) blacklisted users cannot withdraw their share, (3) but their credited balance still counts toward the deficit calculation, (4) so the effective deficit for non-blacklisted users is WORSE — the blacklisted user's irrecoverable balance does not reduce the shortfall, it compounds it. The "last withdrawer" problem from H-1 is accelerated because blacklisted users' balances are dead weight in the accounting.

#### Combined Attack Sequence
1. Token is both fee-on-transfer AND has blocklist capability (e.g., PAXG-like token)
2. Multiple deposits create cumulative FoT deficit (H-1)
3. Token issuer blocklists one or more beneficiaries/operators after deals are scored (H-3)
4. Blocklisted users cannot withdraw — their credited balances are permanently locked
5. Remaining non-blacklisted users face a LARGER effective deficit because the locked balances still count against the contract's actual token holdings
6. Impact: compound insolvency — FoT deficit + blacklist-trapped dead balances = earlier and deeper insolvency for withdrawable users

#### Severity Reassessment
| Original A | Original B | Chain Severity |
|------------|------------|----------------|
| Medium | Medium | Medium |

**No upgrade**: Both findings are already Medium. The combined impact is additive (worse insolvency numbers) but does not create a new attack class. The precondition remains the same: deployer must choose a FoT + blocklist token. The compound effect worsens the outcome quantitatively but the severity matrix position (High impact x Medium likelihood) is unchanged. Both preconditions (FoT token AND blocklist action) must independently occur, which does not increase likelihood.

---

### Chain Hypothesis CH-2

#### Blocked Finding (A)
- **ID**: H-3, **Title**: Blacklisted/Non-Withdrawable Users' Funds Permanently Locked
- **Original Verdict**: CONFIRMED, **Severity**: Medium
- **Missing Precondition**: User must be blacklisted AFTER funds are credited to their balance (scoring/refund has occurred)

#### Enabler Finding (B)
- **ID**: H-8, **Title**: Arbiter Timing Manipulation — Deadline Asymmetry and Omission Grief
- **Original Verdict**: CONFIRMED, **Severity**: Low
- **Postcondition Created**: TIMING — arbiter can delay scoring arbitrarily until deadline, creating a window for external events

#### Chain Match
- **Match Strength**: WEAK
- **Match Reasoning**: H-8's postcondition (arbiter-controlled timing window) creates a period during which the beneficiary could be blacklisted by the token issuer. The arbiter could intentionally delay scoring until the beneficiary is blacklisted, then score PASS — routing funds to an address that cannot withdraw. However, this requires: (1) arbiter has knowledge that blacklisting is imminent, (2) arbiter intentionally times scoring to maximize harm, (3) token issuer independently blacklists the beneficiary. The arbiter is SEMI_TRUSTED, so malicious timing is within the threat model, but the blacklisting event is EXTERNAL and not under arbiter control. The chain requires coordinated action between arbiter and token issuer, which is unlikely.

#### Combined Attack Sequence
1. Deal created with beneficiary B, arbiter A, and a blocklist-capable token
2. Arbiter A learns that beneficiary B is about to be blacklisted (e.g., regulatory action pending)
3. Arbiter A delays scoring (no penalty per H-8) until after B is blacklisted
4. Arbiter A then scores PASS — funds credited to `balances[B]`
5. B cannot withdraw (blacklisted) — funds permanently locked
6. Depositor cannot recover (deal is settled, refund impossible)

#### Severity Reassessment
| Original A | Original B | Chain Severity |
|------------|------------|----------------|
| Medium | Low | Medium |

**No upgrade**: The chain does not increase severity beyond H-3's existing Medium. The combined impact (permanent fund lock) is identical to H-3 alone. The arbiter timing merely provides a mechanism for the timing window, but the actual harm vector (blacklist + no alternative withdrawal) is already fully captured by H-3. The additional precondition (arbiter-token-issuer coordination) actually makes this variant LESS likely than H-3's base case.

---

### Chain Hypothesis CH-3

#### Blocked Finding (A)
- **ID**: H-19, **Title**: Destroyed Arbiter Contract Causes Deal Lockout Until Deadline
- **Original Verdict**: CONFIRMED, **Severity**: Informational
- **Missing Precondition Enhancement**: Impact is limited because "until deadline" implies a finite wait — depositor eventually gets refund

#### Enabler Finding (B)
- **ID**: H-22, **Title**: No Maximum Deadline Enforced — Near-Infinite Deal Lock Possible
- **Original Verdict**: CONFIRMED, **Severity**: Informational
- **Postcondition Created**: TIMING — deadline can be set to uint32 max (~year 2106), extending any deadline-bounded lock to ~80 years

#### Chain Match
- **Match Strength**: MODERATE
- **Match Reasoning**: H-19 is informational because the mitigation is "wait until deadline, then refund." H-22 removes this mitigation by allowing the deadline to be set so far in the future that the refund path is effectively unavailable within any reasonable timeframe. Combined: arbiter contract is destroyed (or becomes non-functional) AND deadline is set to ~2106 = funds locked for ~80 years, which is functionally permanent. The depositor chose both the arbiter and the deadline, so this is partially self-inflicted, but the depositor may not have anticipated arbiter contract destruction.

#### Combined Attack Sequence
1. Depositor creates deal with arbiter = smart contract, deadline = uint32.max (~year 2106)
2. Arbiter contract is destroyed via SELFDESTRUCT (or becomes permanently non-functional)
3. score() cannot be called (arbiter cannot execute transactions)
4. refund() requires `block.timestamp > deadline` — blocked until ~2106
5. Funds effectively permanently locked — no recovery mechanism

#### Severity Reassessment
| Original A | Original B | Chain Severity |
|------------|------------|----------------|
| Informational | Informational | Low |

**Upgrade from Informational to Low**: Both findings individually are Informational (design observations with limited practical impact). Combined, they create a scenario where funds can be effectively permanently locked — neither the arbiter path nor the refund path is available within a human lifetime. This exceeds the Informational threshold. However, the depositor set both the arbiter and the deadline, making this partially self-inflicted (Low likelihood: requires specific depositor misconfiguration + external event). Impact is Medium (conditional fund loss), Likelihood is Low = **Low severity**.

---

## Investigated But Rejected Chain Candidates

### H-5 (ERC777 reentrancy) + H-1 (FoT insolvency)
**Investigated**: If token is both ERC777 and fee-on-transfer, reentrancy amplifies the deficit.
**Rejected**: These two preconditions are near-mutually-exclusive in practice. ERC777 tokens do not typically have fee-on-transfer mechanics. The combined precondition (token must be BOTH ERC777 AND fee-on-transfer) is extremely unlikely. Additionally, H-5 is self-inflicted (depositor attacks themselves) while H-1 is systemic (affects all users) — the attack paths do not compound meaningfully. No severity change.

### H-7 (depositor=arbiter) + H-8 (arbiter timing)
**Investigated**: Depositor who is also arbiter can exploit the deadline asymmetry.
**Rejected**: H-7 already notes that depositor-as-arbiter has full unilateral control and can score immediately. A depositor-arbiter has NO NEED for H-8's timing manipulation — they can score PASS at any time and withdraw. The chain is redundant: H-7 subsumes H-8 when depositor=arbiter. No new attack class.

### H-8 (arbiter timing) + H-1 (FoT insolvency)
**Investigated**: Arbiter delays scoring, allowing more deposits to accumulate, worsening FoT deficit.
**Rejected**: Arbiter timing does not affect the deposit flow. New deposits are independent transactions. The FoT deficit accumulates per-deposit regardless of arbiter scoring timing. No causal connection.

### H-16 (transfer cap) + H-1 (FoT insolvency)
**Investigated**: Accumulated balance from many deals exceeds per-tx cap, AND token has FoT.
**Rejected**: Both affect withdrawal, but the mechanisms are independent. Transfer cap blocks withdrawal regardless of FoT. FoT creates insolvency regardless of transfer cap. No synergistic amplification — one or the other prevents full withdrawal. Parallel issues, not a chain.

### H-4 (ABI incompatibility DoS) + any finding
**Investigated**: If DoS exists, no operations occur.
**Rejected**: H-4 (full DoS) is mutually exclusive with ALL other findings. If the token causes ABI decode failure, no deposits or withdrawals can occur, so no insolvency, no blacklist lock, no reentrancy. H-4 prevents all other findings from being reachable. No chain possible.

### H-22 (no max deadline) + H-8 (arbiter timing)
**Investigated**: Extreme deadline extends arbiter griefing window.
**Rejected**: Already captured within H-8's analysis. H-8 notes that funds are "locked until deadline" and H-22 notes that deadline can be very long. These are the same observation from different angles. The severity of H-8 already accounts for the deadline duration. No new chain.

---

## Findings Status Update

| Hypothesis | Pre-Chain Severity | Post-Chain Severity | Change |
|------------|-------------------|---------------------|--------|
| H-1 | Medium | Medium | No change — CH-1 is additive, not escalating |
| H-2 | Medium | Medium | No change — not involved in any chain |
| H-3 | Medium | Medium | No change — CH-1 and CH-2 do not escalate beyond existing Medium |
| H-4 | Low | Low | No change — mutually exclusive with other findings |
| H-5 | Low | Low | No change — self-inflicted, no viable chain |
| H-6 | Low | Low | No change |
| H-7 | Low | Low | No change — subsumes H-8 when activated |
| H-8 | Low | Low | No change — CH-2 does not upgrade |
| H-9-H-18 | Info/Low | Info/Low | No change |
| H-19 | Informational | Low (via CH-3) | **UPGRADED** — combined with H-22, creates effective permanent lock |
| H-20-H-24 | Info/Low | Info/Low | No change |

---

## Verification Priority Order (Updated)

1. **H-1** (Medium, CONFIRMED) — Fee-on-transfer insolvency
2. **H-2** (Medium, CONFIRMED) — Rebasing desync
3. **H-3** (Medium, CONFIRMED) — Blacklist/non-withdrawable fund lock
4. **CH-3** (Low, chain) — Destroyed arbiter + extreme deadline = effective permanent lock
5. **H-8** (Low, CONFIRMED) — Arbiter timing manipulation
6. **H-4** (Low, CONFIRMED) — Token ABI DoS
7. **H-5** (Low, CONFIRMED) — ERC777 reentrancy self-attack
8. **H-6** (Low, CONTESTED) — ERC777 tokensReceived DoS
9. **H-7** (Low, CONFIRMED) — Role overlap
10. **H-16** (Low, CONFIRMED) — Transfer cap accumulation
11. **H-23** (Low, CONFIRMED) — Implicit invariant
12. **H-9 through H-22, H-24** (Informational) — Design observations
