# Synthesis Results — Full Analysis
# Chain Agent 2 — Phase 4c
# ThresholdGatedDrainERC20

---

## Executive Summary

Chain analysis processed 24 hypotheses (H-1 through H-24) with 21 finding pairs explored. Three chains were identified:
- **CH-1**: FoT insolvency (H-1) + blacklist lock (H-3) — additive compound insolvency, no severity upgrade
- **CH-2**: Blacklist lock (H-3) + arbiter timing (H-8) — weak chain requiring coordinated external events, no severity upgrade
- **CH-3**: Destroyed arbiter (H-19) + no max deadline (H-22) — two Informational findings combine to create effective permanent fund lock, upgraded to Low

One severity upgrade: H-19 from Informational to Low (via CH-3).

The protocol's finding landscape is dominated by **token compatibility issues** (H-1, H-2, H-3, H-4, H-5, H-6, H-16) which share the root precondition of deployer selecting a non-standard token. These findings are largely **parallel** (different token properties trigger different issues) rather than **chainable** (one enabling another). H-4 (ABI DoS) is notably mutually exclusive with all other findings.

---

## All Issues (Master List)

| Source | ID | Type | Location | Severity |
|--------|-----|------|----------|----------|
| Token Flow + Depth | H-1 | Balance accounting (FoT) | L103, L109 | Medium |
| Token Flow + Depth | H-2 | Balance accounting (rebase) | L103, L109, L157 | Medium |
| Token Flow + Depth | H-3 | No alternative withdrawal | L157-L163 | Medium |
| Token Flow + Depth | H-4 | ABI incompatibility | L4-L7, L103, L161 | Low |
| Token Flow + Depth | H-5 | Reentrancy (IbE) | L100-L112 | Low |
| Depth Token Flow | H-6 | Missing ERC777 recipient | L103 | Low (CONTESTED) |
| Roles/External + Depth | H-7 | No role separation | L79-L115, L118-L140 | Low |
| Roles/External + VS | H-8 | Deadline asymmetry | L123, L147 | Low |
| Roles/External | H-9 | Design — arbiter power | L118-L140 | Informational |
| Roles/External + Depth | H-10 | Snapshot semantics | L73-L76, L95-L98 | Informational |
| Roles/External | H-11 | Role overlap | L79-L115 | Informational |
| Token Flow + Depth | H-12 | No sweep function | Contract-level | Informational |
| Static | H-13 | No zero-addr check | L68-L70 | Informational |
| Static + Depth | H-14 | Deal slots consumed | L109, L125, L149 | Informational |
| Static + Depth | H-15 | Score value unbounded | L118, L128 | Informational |
| Blind Spot | H-16 | Per-tx transfer cap | L157-L163 | Low |
| Blind Spot + Depth | H-17 | Fee truncation | L129, L132-L134 | Informational |
| Blind Spot | H-18 | Event omits refund | L138 | Informational |
| Blind Spot | H-19 | Destroyed arbiter lock | L118-L154 | Informational -> **Low (via CH-3)** |
| Blind Spot | H-20 | No deal getter | L23 | Informational |
| Validation Sweep | H-21 | Unvalidated operator | L95-L98 | Informational |
| Validation Sweep + Depth | H-22 | No max deadline | L85, L92, L110 | Informational |
| Validation Sweep | H-23 | Implicit invariant | L109, L125, L149 | Low |
| Validation Sweep | H-24 | Implicit ACL | L143-L154 | Informational |
| **Chain** | **CH-1** | FoT + blacklist compound | L103, L109, L157-L163 | Medium (no upgrade) |
| **Chain** | **CH-2** | Blacklist + arbiter timing | L123, L147, L157-L163 | Medium (no upgrade) |
| **Chain** | **CH-3** | Destroyed arbiter + extreme deadline | L118-L154, L85, L92 | **Low (upgraded from Info)** |

---

## Correlations

| Issue A | Issue B | Same Bug? | Confidence |
|---------|---------|-----------|------------|
| H-1 (FoT insolvency) | H-2 (rebase desync) | NO — same root mechanism (no balance-delta) but different token properties trigger each. Same FIX. | HIGH (both confirmed by 3+ agents each) |
| H-1 (FoT insolvency) | H-3 (blacklist lock) | NO — different root causes. CH-1 documents additive interaction. | HIGH |
| H-7 (depositor=arbiter) | H-9 (arbiter power) | RELATED — H-7 is a specific exploit of the design documented in H-9 | HIGH |
| H-7 (depositor=arbiter) | H-8 (arbiter timing) | RELATED — H-7 subsumes H-8 when depositor=arbiter | MEDIUM |
| H-19 (destroyed arbiter) | H-22 (no max deadline) | CHAIN (CH-3) — combined creates effective permanent lock | MEDIUM |
| H-14 (deal slots consumed) | H-23 (implicit invariant) | RELATED — both about non-zeroed d.amount post-settlement | HIGH |

---

## Hypotheses (Updated with Chains)

### H-1 through H-24: No changes to original hypotheses (see hypotheses.md)

### CH-3: Destroyed Arbiter + Extreme Deadline = Effective Permanent Fund Lock
**Source**: H-19 + H-22
**Severity**: Low (upgraded from Informational)
**Test Type**: STANDARD (code trace with concrete values)
**Statement**: IF a depositor creates a deal with a destructible smart contract as arbiter AND sets deadline to uint32.max (~2106), THEN the funds are effectively permanently locked with no recovery path, BECAUSE score() requires the arbiter to call it (impossible if destroyed) AND refund() requires block.timestamp > deadline (impossible for ~80 years).
**Location**: ThresholdGatedDrainERC20.sol:L118-L140 (score), L143-L154 (refund), L85/L92/L110 (deadline)
**Confidence**: MEDIUM (two agents found constituent issues independently; chain logic is sound but requires specific depositor configuration)

---

## Chain Analysis Methodology Notes

### Devil's Advocate: What would make these chains more exploitable?

1. **CH-1 would be worse if**: A token existed that was simultaneously fee-on-transfer, rebasing, AND had blocklist — triple compound insolvency. PAXG has fees and could theoretically add a blocklist, but this combination is extremely rare in practice.

2. **CH-2 would be worse if**: The arbiter had a financial incentive to coordinate with the token issuer — e.g., arbiter IS the token issuer. No existing finding creates this precondition, but it is architecturally possible (no constraint prevents it).

3. **CH-3 would be worse if**: The depositor is not the victim — e.g., a third-party-created deal where the beneficiary's funds are locked. Since the depositor controls both arbiter and deadline selection, the depositor is partially responsible. However, the beneficiary has NO control over arbiter or deadline choice yet bears the risk of scoring being impossible.

### Enabler Search: Does ANY other finding enable blocked chains?

Checked all 24 hypotheses for enablers that would promote rejected chains:
- No finding creates a mechanism for an external attacker to choose a non-standard token (deployment-time only)
- No finding creates a mechanism for cross-user ERC777 reentrancy (mapping key prevents this)
- No finding creates a mechanism for the arbiter to control the token's blocklist

No additional enablers found.

---

## Verification Priority (Final)

1. **H-1** (Medium) — Fee-on-transfer insolvency — highest real-world impact
2. **H-2** (Medium) — Rebasing desync — same impact class
3. **H-3** (Medium) — Blacklist fund lock — permanent per-user loss
4. **H-8** (Low) — Arbiter timing manipulation
5. **H-4** (Low) — Token ABI DoS
6. **H-5** (Low) — ERC777 reentrancy
7. **H-6** (Low, CONTESTED) — ERC777 tokensReceived DoS
8. **H-7** (Low) — Role overlap
9. **CH-3** (Low, chain) — Destroyed arbiter + extreme deadline
10. **H-16** (Low) — Transfer cap accumulation
11. **H-23** (Low) — Implicit invariant
12. **H-9 through H-22, H-24** (Informational) — Design observations
