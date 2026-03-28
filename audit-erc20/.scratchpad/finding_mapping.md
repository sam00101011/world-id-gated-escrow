# Finding → Hypothesis Mapping
# Chain Agent 1 — Phase 4c

---

## Mapping Table

| Finding ID | Agent | Hypothesis | Role in Hypothesis |
|------------|-------|-----------|-------------------|
| TF-1 | Token Flow | H-1 | Primary (canonical) |
| RE-1 | Roles/External | H-1 | Absorbed (same root cause as TF-1) |
| DEPTH-TF-1 | Depth Token Flow | H-1 | Depth confirmation |
| DEPTH-EC-9 | Depth Edge Case | H-1 | Depth extension (cascade quantification) |
| TF-2 | Token Flow | H-2 | Primary (canonical) |
| RE-7 | Roles/External | H-2 | Absorbed (same root cause as TF-2) |
| DEPTH-TF-2 | Depth Token Flow | H-2 | Depth confirmation |
| TF-4 | Token Flow | H-3 | Primary (canonical) |
| RE-8 | Roles/External | H-3 | Absorbed (same root cause as TF-4) |
| DEPTH-TF-3 | Depth Token Flow | H-3 | Depth confirmation |
| BLIND-A4 | Blind Spot A | H-3 | Related (non-withdrawable address variant) |
| TF-3 | Token Flow | H-4 | Primary (canonical) |
| RE-5 | Roles/External | H-4 | Absorbed (same root cause as TF-3) |
| DEPTH-TF-8 | Depth Token Flow | H-4 | Depth confirmation |
| DEPTH-EX-2 | Depth External | H-4 | Depth confirmation |
| BLIND-A1 | Blind Spot A | H-4 | Related (double-entry-point variant) |
| TF-5 | Token Flow | H-5 | Primary (canonical) |
| DEPTH-TF-4 | Depth Token Flow | H-5 | Depth confirmation (self-attack confirmed) |
| DEPTH-EX-1 | Depth External | H-5 | Depth upgrade (PARTIAL → CONFIRMED; third-party REFUTED) |
| DEPTH-TF-5 | Depth Token Flow | H-6 | Primary (new — ERC777 tokensReceived DoS) |
| RE-3 | Roles/External | H-7 | Primary (canonical) |
| DEPTH-ST-6 | Depth State Trace | H-7 | Depth confirmation (no escalation) |
| BLIND-C1 | Blind Spot C | H-7 | Related (arbiter=operator bias variant) |
| RE-9 | Roles/External | H-8 | Primary (canonical) |
| VS-1 | Validation Sweep | H-8 | Related (deadline asymmetry) |
| VS-5 | Validation Sweep | H-8 | Related (front-run variant of VS-1) |
| BLIND-B4 | Blind Spot B | H-8 | Related (same deadline boundary) |
| DEPTH-EC-2 | Depth Edge Case | H-8 | Depth confirmation (boundary is correct) |
| RE-2 | Roles/External | H-9 | Primary (canonical) |
| RE-4 | Roles/External | H-10 | Primary (canonical) |
| DEPTH-ST-1 | Depth State Trace | H-10 | Depth confirmation (REFUTED as vulnerability) |
| SGI-3 | Semantic Gap | H-10 | Depth confirmation (aligns with U-9) |
| RE-6 | Roles/External | H-11 | Primary (canonical) |
| BLIND-C4 | Blind Spot C | H-11 | Related (operator=beneficiary overlap variant) |
| TF-6 | Token Flow | H-12 | Primary (canonical) |
| DEPTH-TF-9 | Depth Token Flow | H-12 | Depth confirmation |
| BLIND-B3 | Blind Spot B | H-12 | Related (ETH lock variant) |
| SA-1 | Static | H-13 | Primary (canonical) |
| SA-2 | Static | H-14 | Primary (canonical) |
| DEPTH-ST-2 | Depth State Trace | H-14 | Depth confirmation |
| SGI-1 | Semantic Gap | H-14 | Depth extension (off-chain accounting risk) |
| SA-3 | Static | H-15 | Primary (canonical) |
| DEPTH-EC-5 | Depth Edge Case | H-15 | Depth confirmation + extension (event data quality) |
| BLIND-A2 | Blind Spot A | H-16 | Primary (new — per-tx transfer cap) |
| BLIND-A3 | Blind Spot A | H-17 | Primary (new — fee-rounds-to-zero griefing) |
| BLIND-B1 | Blind Spot B | H-17 | Related (same fee truncation) |
| DEPTH-EC-1 | Depth Edge Case | H-17 | Depth confirmation (rounding analysis) |
| BLIND-B2 | Blind Spot B | H-18 | Primary (new — event omits refund amount) |
| BLIND-C2 | Blind Spot C | H-19 | Primary (new — destroyed arbiter contract) |
| BLIND-C3 | Blind Spot C | H-20 | Primary (new — no deal state getter) |
| VS-2 | Validation Sweep | H-21 | Primary (new — unvalidated operator when feeBps=0) |
| VS-3 | Validation Sweep | H-22 | Primary (new — no max deadline) |
| DEPTH-EC-3 | Depth Edge Case | H-22 | Related (year 2106 uint32 overflow) |
| VS-4 | Validation Sweep | H-23 | Primary (new — implicit conservation invariant) |
| VS-6 | Validation Sweep | H-24 | Primary (new — implicit depositor ACL via mapping key) |
| SGI-4 | Semantic Gap | -- | REFUTED as vulnerability (confirms correct behavior) |
| SGI-2 | Semantic Gap | -- | REFUTED (atomicity confirmed) |
| SGI-5 | Semantic Gap | -- | REFUTED (stale fields benign) |
| DEPTH-TF-6 | Depth Token Flow | -- | REFUTED (solvency invariant holds for standard ERC20) |
| DEPTH-TF-7 | Depth Token Flow | -- | REFUTED (no exploitable callback selective revert) |
| DEPTH-ST-3 | Depth State Trace | -- | REFUTED (constraint coherence intact) |
| DEPTH-ST-4 | Depth State Trace | -- | REFUTED (branch completeness confirmed) |
| DEPTH-ST-5 | Depth State Trace | -- | REFUTED (deal ID reuse prevented) |
| DEPTH-EC-4 | Depth Edge Case | -- | REFUTED (no zero-state vulnerability) |
| DEPTH-EC-6 | Depth Edge Case | -- | REFUTED (combined roles create no exploit) |
| DEPTH-EC-7 | Depth Edge Case | -- | REFUTED (zero-fee path consistent) |
| DEPTH-EC-8 | Depth Edge Case | -- | REFUTED (dual sentinel correct) |
| DEPTH-EX-3 | Depth External | -- | REFUTED (withdraw CEI confirmed) |
| DEPTH-EX-4 | Depth External | -- | REFUTED (no score MEV) |

---

## Summary

- **Total findings processed**: 62 (across breadth, depth, blind spot, validation sweep, semantic gap agents)
- **REFUTED findings (no hypothesis)**: 14 (confirmed defenses, no vulnerability)
- **Confirmed behavior findings (no hypothesis)**: 2 (SGI-4 conservation proof, SGI-2 atomicity proof)
- **Hypotheses created**: 24 (H-1 through H-24)
- **Enabler findings generated**: 0 (no missing actor-category paths)
