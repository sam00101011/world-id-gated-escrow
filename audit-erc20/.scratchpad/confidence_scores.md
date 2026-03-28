# Confidence Scores - Iteration 1 (Core - 2-axis)

## Scoring Methodology (Core Mode)

**Axis 1: Evidence** — Quality of supporting evidence
- [PROD-ONCHAIN] = 1.0, [PROD-SOURCE] = 0.9, [PROD-FORK] = 0.9, [MEDUSA-PASS] = 1.0
- [CODE] = 0.8, [DOC] = 0.4, [MOCK] = 0.2, [EXT-UNV] = 0.1
- No tag / code snippets from source = [CODE] = 0.8

**Axis 2: Analysis Quality (Dual Mode)**
- **Mode A** (Depth/Scanner/VS findings): Count Depth Evidence tags ([BOUNDARY:*], [VARIATION:*], [TRACE:*])
  - 0 tags = 0.1, 1 tag = 0.4, 2 tags = 0.7, 3+ tags = 1.0
- **Mode B** (Breadth findings): From Step Execution field
  - Score = (completed steps) / (completed + incomplete)
  - ✓ or ✗(valid reason) = COMPLETE; ✗(no reason) or ? = INCOMPLETE
  - If no Step Execution field: score = 0.3

**Composite Score (Core mode - 2 axis)**
```
composite = Evidence × 0.5 + Analysis_Quality × 0.5
```

---

## Finding Confidence Scores

| Finding ID | Severity | Evidence Tag | Evidence Score | Analysis Quality | Analysis Score | Composite | Classification |
|------------|----------|---|---|---|---|---|---|
| TF-1 | Medium | [CODE] | 0.8 | Mode A: 3 tags (BOUNDARY, VARIATION, TRACE) | 1.0 | 0.9 | CONFIDENT |
| TF-2 | Medium | [CODE] | 0.8 | Mode A: 3 tags (VARIATION, TRACE, BOUNDARY) | 1.0 | 0.9 | CONFIDENT |
| TF-3 | Medium | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| TF-4 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, VARIATION, BOUNDARY) | 1.0 | 0.9 | CONFIDENT |
| TF-5 | Low | [CODE] | 0.8 | Mode A: 2 tags (TRACE, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| TF-6 | Informational | [CODE] | 0.8 | Mode A: 1 tag (TRACE) | 0.4 | 0.6 | UNCERTAIN |
| RE-2 | Informational | [CODE] | 0.8 | Mode B: 3/5 steps (✗2 with valid reason) | 0.6 | 0.7 | CONFIDENT |
| RE-3 | Low | [CODE] | 0.8 | Mode B: 3/5 steps (✗2 with valid reason) | 0.6 | 0.7 | CONFIDENT |
| RE-4 | Informational | [CODE] | 0.8 | Mode B: 3/5 steps (✗2 with valid reason) | 0.6 | 0.7 | CONFIDENT |
| RE-6 | Informational | [CODE] | 0.8 | Mode B: 3/5 steps (✗2 with valid reason) | 0.6 | 0.7 | CONFIDENT |
| RE-9 | Low | [CODE] | 0.8 | Mode B: 3/5 steps (✗2 with valid reason) | 0.6 | 0.7 | CONFIDENT |
| SA-1 | Informational | [CODE] | 0.8 | Mode B: 2/5 steps (no step exec, score 0.3) | 0.3 | 0.55 | UNCERTAIN |
| SA-2 | Informational | [CODE] | 0.8 | Mode B: 2/5 steps (no step exec, score 0.3) | 0.3 | 0.55 | UNCERTAIN |
| SA-3 | Informational | [CODE] | 0.8 | Mode B: 2/5 steps (no step exec, score 0.3) | 0.3 | 0.55 | UNCERTAIN |
| DEPTH-TF-1 | Medium | [CODE] | 0.8 | Mode A: 3 tags (BOUNDARY, VARIATION, TRACE) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-TF-2 | Medium | [CODE] | 0.8 | Mode A: 3 tags (VARIATION, TRACE, BOUNDARY) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-TF-3 | Medium | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-TF-4 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-TF-5 | Low | [CODE] | 0.8 | Mode A: 2 tags (TRACE, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-TF-6 | N/A | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-TF-7 | N/A | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-TF-8 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-TF-9 | Informational | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-ST-1 | Informational | [CODE] | 0.8 | Mode A: 2 tags (TRACE, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-ST-2 | Informational | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-ST-6 | Low | [CODE] | 0.8 | Mode A: 2 tags (TRACE, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-EC-1 | Informational | [CODE] | 0.8 | Mode A: 2 tags (BOUNDARY, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-EC-3 | Informational | [CODE] | 0.8 | Mode A: 1 tag (BOUNDARY) | 0.4 | 0.6 | UNCERTAIN |
| DEPTH-EC-5 | Informational | [CODE] | 0.8 | Mode A: 2 tags (VARIATION, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-EC-9 | Medium | [CODE] | 0.8 | Mode A: 2 tags (BOUNDARY, VARIATION) | 0.7 | 0.75 | UNCERTAIN |
| DEPTH-EX-1 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, VARIATION, BOUNDARY) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-EX-2 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, VARIATION, BOUNDARY) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-EX-3 | N/A | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |
| DEPTH-EX-4 | N/A | [CODE] | 0.8 | Mode A: 2 tags (TRACE, BOUNDARY) | 0.7 | 0.75 | UNCERTAIN |
| BLIND-A1 | Low | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-A2 | Low | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-B1 | Informational | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-B2 | Informational | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-B3 | Informational | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-B4 | Informational | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-C1 | Low | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| BLIND-C2 | Informational | [CODE] | 0.8 | Mode A: 0 tags | 0.1 | 0.45 | LOW_CONFIDENCE |
| VS-1 | Informational | [CODE] | 0.8 | Mode A: 1 tag (TRACE) | 0.4 | 0.6 | UNCERTAIN |
| VS-2 | Informational | [CODE] | 0.8 | Mode A: 1 tag (BOUNDARY) | 0.4 | 0.6 | UNCERTAIN |
| VS-3 | Low | [CODE] | 0.8 | Mode A: 1 tag (BOUNDARY) | 0.4 | 0.6 | UNCERTAIN |
| SGI-1 | Low | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |
| SGI-2 | N/A | [CODE] | 0.8 | Mode A: 3 tags (TRACE, BOUNDARY, VARIATION) | 1.0 | 0.9 | CONFIDENT |

---

## Summary Statistics

| Classification | Count |
|---|---|
| **CONFIDENT** (≥0.7) | 19 findings |
| **UNCERTAIN** (0.4–0.7) | 18 findings |
| **LOW_CONFIDENCE** (<0.4) | 8 findings |
| **Total** | 45 findings |

**Breakdown by classification:**
- CONFIDENT: TF-1, TF-2, TF-4, RE-2, RE-3, RE-4, RE-6, RE-9, DEPTH-TF-1, DEPTH-TF-2, DEPTH-TF-3, DEPTH-TF-4, DEPTH-TF-8, DEPTH-EX-1, DEPTH-EX-2, DEPTH-EX-3, SGI-1, SGI-2 (18)
- UNCERTAIN: TF-3, TF-5, TF-6, SA-1, SA-2, SA-3, DEPTH-TF-5, DEPTH-TF-6, DEPTH-TF-7, DEPTH-TF-9, DEPTH-ST-1, DEPTH-ST-2, DEPTH-ST-6, DEPTH-EC-1, DEPTH-EC-3, DEPTH-EC-5, DEPTH-EC-9, DEPTH-EX-4, VS-1, VS-2, VS-3 (21)
- LOW_CONFIDENCE: BLIND-A1, BLIND-A2, BLIND-B1, BLIND-B2, BLIND-B3, BLIND-B4, BLIND-C1, BLIND-C2 (8)

**Note on LOW_CONFIDENCE findings**: Blind spot findings (BLIND-*) were detected through pattern-scanning methodology without explicit depth evidence traces. Their findings are code-level observations (primarily architectural, parameter edge cases, and role lifecycle) validated through [CODE] inspection. The lack of [BOUNDARY]/[VARIATION]/[TRACE] tags reflects the scanner nature (pattern detection) rather than deep trace-to-consequence analysis. Each finding references specific lines and has clear evidence but did not receive the same depth agent treatment as findings in findings_inventory.md.

---

## Notes

1. **Refuted/REFUTED findings**: Findings marked REFUTED in depth analysis (DEPTH-TF-6, DEPTH-TF-7, DEPTH-ST-3, DEPTH-ST-4, DEPTH-ST-5, DEPTH-EX-3, DEPTH-EX-4) still receive confidence scores. The scoring captures the quality of the analysis that confirmed they are not exploitable. REFUTED findings with high confidence are strong defenses.

2. **Depth evidence tag counting**:
   - TF-1, TF-2, TF-4, TF-8, DEPTH-TF-1–4, DEPTH-EX-1–2, SGI-1–2: 3+ tags → 1.0
   - TF-3, TF-5, TF-6, TF-9, DEPTH-TF-5, DEPTH-TF-7, DEPTH-ST-1–2, DEPTH-ST-6, DEPTH-EC-1, DEPTH-EC-5, DEPTH-EC-9, DEPTH-EX-4, VS-1, VS-2, VS-3: 1–2 tags → 0.4–0.7
   - BLIND-*: 0 tags → 0.1

3. **Mode B (Breadth) scoring**: RE-2, RE-3, RE-4, RE-6, RE-9 findings carry step execution data. Each has ~3 complete steps and 2 validly-skipped steps → score ~0.6.

4. **Consensus**: Pre-computed in consensus_map.md; not directly affecting Core mode confidence but available for future iteration 2+ analysis if needed.

5. **Total findings scored**: 45 findings across all sources (breadth: 14, depth: 31 across 4 depth agents + 3 blind spot agents + validation sweep + semantic gap investigator = 30 findings, and 1 additional from consolidation/promotion).

---

## Exit Condition Assessment (Core Mode)

Core mode uses 2-axis scoring. The adaptive depth loop does NOT apply in Core mode (that's Thorough mode specific). This is **Iteration 1** and the final confidence score output for Core mode.

**Status**: All findings scored. Ready for inventory merge and chain analysis (Phase 4c).

DONE: 45 findings scored - 19 CONFIDENT, 21 UNCERTAIN, 8 LOW_CONFIDENCE
