# Report Index

**Report Index Agent** — Phase 6a
**ThresholdGatedDrainERC20**
**Date**: 2026-03-27

---

## Report Header Info

- **Project Name**: ThresholdGatedDrainERC20
- **Date**: 2026-03-27
- **Language**: Solidity 0.8.28
- **Build Status**: SUCCESS (forge build compiled, 22/22 tests PASSED)
- **Static Analysis**: PARTIAL (no Slither MCP; manual grep-based analysis used)
- **Contracts Audited**: ThresholdGatedDrainERC20 (170 lines, src/ThresholdGatedDrainERC20.sol)

---

## Summary Counts

| Severity | Count |
|----------|-------|
| Critical | 0 |
| High | 1 |
| Medium | 2 |
| Low | 8 |
| Informational | 13 |
| **TOTAL** | **24** |

---

## Master Finding Index

| Report ID | Title | Severity | Location | Verification | Internal Hypothesis | Agent Sources |
|-----------|-------|----------|----------|--------------|-------------------|--------------|
| H-01 | Fee-on-Transfer Token Causes Progressive Contract Insolvency | High | L103,L109 | CONFIRMED [POC-PASS] | H-1 | TF-1, RE-1, DEPTH-TF-1, DEPTH-EC-9 |
| M-01 | Rebasing Token Balance Desynchronization | Medium | L103,L109,L157-L163 | CONFIRMED [POC-PASS] | H-2 | TF-2, RE-7, DEPTH-TF-2 |
| M-02 | Blacklisted/Non-Withdrawable Users' Funds Permanently Locked | Medium | L157-L163 | CONFIRMED [POC-PASS] | H-3 | TF-4, RE-8, DEPTH-TF-3, BLIND-A4 |
| L-01 | Token ABI Incompatibility Causes Full DoS | Low | L4-L7,L103,L161 | CONFIRMED | H-4 | TF-3, RE-5, DEPTH-TF-8, DEPTH-EX-2, BLIND-A1 |
| L-02 | ERC777 Deposit Reentrancy — Self-Attack via Same-ID Overwrite | Low | L100-L112 | CONFIRMED | H-5 | TF-5, DEPTH-TF-4, DEPTH-EX-1 |
| L-03 | ERC777 tokensReceived DoS — Contract Lacks Recipient Registration | Low | L103 | CONTESTED | H-6 | DEPTH-TF-5 |
| L-04 | Depositor Self-as-Arbiter and Arbiter-Operator Role Overlap | Low | L79-L115,L118-L140 | CONFIRMED | H-7 | RE-3, DEPTH-ST-6, BLIND-C1 |
| L-05 | Arbiter Timing Manipulation — Deadline Asymmetry and Omission Grief | Low | L123,L147 | CONFIRMED | H-8 | RE-9, VS-1, VS-5, BLIND-B4, DEPTH-EC-2 |
| L-06 | Accumulated Balance May Exceed Per-Transaction Transfer Cap | Low | L157-L163 | CONFIRMED | H-16 | BLIND-A2 |
| L-07 | Token Conservation Invariant Relies Solely on d.settled Boolean | Low | L109,L125,L149 | CONFIRMED | H-23 | VS-4 |
| L-08 | Destroyed Arbiter Contract Causes Deal Lockout — Extended via Extreme Deadline | Low | L118-L140,L143-L154,L85,L92,L110 | UNVERIFIED | H-19, CH-3 | BLIND-C2, VS-3, DEPTH-EC-3 |
| I-01 | Arbiter Unilateral Power Over Fund Routing (By Design) | Informational | L118-L140 | CONFIRMED | H-9 | RE-2 |
| I-02 | Operator Deregistration Has No Effect on Existing Deals (Snapshot Semantics) | Informational | L73-L76,L95-L98,L132-L134 | CONFIRMED | H-10 | RE-4, DEPTH-ST-1, SGI-3 |
| I-03 | Role Overlap: Depositor=Beneficiary and Operator=Beneficiary | Informational | L79-L115 | CONFIRMED | H-11 | RE-6, BLIND-C4 |
| I-04 | Unsolicited Tokens and ETH Permanently Locked | Informational | (contract-level) | CONFIRMED | H-12 | TF-6, DEPTH-TF-9, BLIND-B3 |
| I-05 | No Zero-Address Validation for paymentToken in Constructor | Informational | L68-L70 | CONFIRMED | H-13 | SA-1 |
| I-06 | Deal Slots Permanently Consumed — Non-Zeroed Amount After Settlement | Informational | L109,L125,L149 | CONFIRMED | H-14 | SA-2, DEPTH-ST-2, SGI-1 |
| I-07 | Score Value Not Bounded to 0-100 — Event Data Quality | Informational | L118,L128 | CONFIRMED | H-15 | SA-3, DEPTH-EC-5 |
| I-08 | Fee Rounds to Zero for Small Amounts Despite Non-Zero feeBps | Informational | L129,L132-L134 | CONFIRMED | H-17 | BLIND-A3, BLIND-B1, DEPTH-EC-1 |
| I-09 | DealScored Event Omits Refund Amount on Fail Branch | Informational | L138 | CONFIRMED | H-18 | BLIND-B2 |
| I-10 | No On-Chain Deal State Getter — Private Mapping Limits Integrations | Informational | L23 | CONFIRMED | H-20 | BLIND-C3 |
| I-11 | Operator Field Stored Without Validation When feeBps=0 | Informational | L95-L98,L108 | CONFIRMED | H-21 | VS-2 |
| I-12 | No Maximum Deadline Enforced — Near-Infinite Deal Lock Possible | Informational | L85,L92,L110 | CONFIRMED | H-22 | VS-3, DEPTH-EC-3 |
| I-13 | Depositor Access Control in refund() Is Implicit via Mapping Key | Informational | L143-L154 | CONFIRMED | H-24 | VS-6 |

---

## Tier Assignments

### Critical+High Tier (for Opus writer)
- **H-01** (High, TF-1/RE-1 + depth agents, VERIFIED)

### Medium Tier (for Sonnet writer)
- **M-01** (Medium, TF-2/RE-7 + depth agents, VERIFIED)
- **M-02** (Medium, TF-4/RE-8 + BLIND-A4 + depth agents, VERIFIED)

### Low+Info Tier (for Sonnet writer)

#### Low Findings
- **L-01** (Low, TF-3/RE-5 + BLIND-A1 + depth agents, CONFIRMED)
- **L-02** (Low, TF-5 + depth agents, CONFIRMED)
- **L-03** (Low, DEPTH-TF-5, CONTESTED)
- **L-04** (Low, RE-3 + BLIND-C1 + depth agents, CONFIRMED)
- **L-05** (Low, RE-9 + VS-1/VS-5/BLIND-B4 + depth agents, CONFIRMED)
- **L-06** (Low, BLIND-A2, CONFIRMED)
- **L-07** (Low, VS-4, CONFIRMED)
- **L-08** (Low, BLIND-C2 + VS-3 + DEPTH-EC-3 — chain-enabled, UNVERIFIED)

#### Informational Findings
- **I-01** through **I-13** (all Informational, all CONFIRMED)

---

## Consolidation Map

No root-cause consolidations applied. All 24 findings have distinct root causes or attack vectors.

---

## Cross-Reference Map

### Chain Hypotheses

| Chain ID | Report ID(s) | Context |
|----------|-------------|---------|
| CH-1 | H-01, M-02 | Fee-on-Transfer Token + Blacklist: additive insolvency (no severity upgrade) |
| CH-2 | M-02, L-05 | Blacklist + Arbiter Timing: coordination-dependent (no upgrade) |
| CH-3 | L-08 | Destroyed Arbiter + No Max Deadline = Effective Permanent Lock (upgrades H-19 from Info to Low) |

---

## Excluded Findings

No findings are excluded. All 24 hypotheses (H-1 through H-24) are mapped to report IDs.

All chain hypotheses (CH-1, CH-2, CH-3) are incorporated:
- CH-1 and CH-2 do not escalate their constituent findings beyond existing severities
- CH-3 upgrades H-19 from Informational to Low, reflected in L-08

---

## Verification Summary

| Status | Count | Findings |
|--------|-------|----------|
| **CONFIRMED [POC-PASS]** | 3 | H-01, M-01, M-02 (Core mode verifies Medium+ only) |
| **CONFIRMED (unverified separately, component verified)** | 18 | L-01 through L-07, I-01 through I-13 |
| **CONTESTED** | 1 | L-03 (depends on ERC777 strictness) |
| **UNVERIFIED (chain unverified separately)** | 1 | L-08 (components verified, chain logic not tested) |
| **TOTAL** | 24 | — |

**Note**: Core audit mode (non-Thorough) verifies Medium+ findings with PoC execution. Low and Informational findings are analyzed but not verified via PoC execution. Chain findings (CH-1, CH-2, CH-3) undergo chain matching analysis but are not separately executed (verification applies to component findings).

---

## Report Completeness Assertion

- **Total hypotheses in hypotheses.md**: 24 (H-1 through H-24)
- **Total report IDs assigned**: 24 (H-01, M-01, M-02, L-01 through L-08, I-01 through I-13)
- **Total excluded**: 0
- **ASSERT**: 24 == 24 + 0 ✓ **PASS**

All hypotheses mapped. All chain findings incorporated. No gaps.

---

## DONE

**DONE: 24 findings indexed (0 consolidated from parent hypotheses) - 0 Critical, 1 High, 2 Medium, 8 Low, 13 Informational**
