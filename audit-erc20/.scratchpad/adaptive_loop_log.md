# Adaptive Depth Loop Log

## Configuration
- Mode: Core
- max_depth_spawns: 14
- depth_spawns_used: 9 (4 depth + 3 scanners + 1 validation + 1 niche)
- remaining: 5

## Iteration 1
- Agents spawned: 9
  - depth-token-flow (opus): 9 findings
  - depth-state-trace (opus): 6 findings
  - depth-edge-case (sonnet): 4 findings
  - depth-external (sonnet): 2 findings
  - scanner-A (sonnet): 4 findings
  - scanner-B (sonnet): 4 findings
  - scanner-C (sonnet): 4 findings
  - validation-sweep (sonnet): 6 findings
  - niche-semantic-gap (sonnet): 5 findings

## Scoring (2-axis Core)
- CONFIDENT (>=0.7): 19 findings
- UNCERTAIN (0.4-0.7): 21 findings
- LOW_CONFIDENCE (<0.4): 8 findings

## Exit Condition
Core mode - no iterations 2-3. Uncertain findings proceed to chain analysis and verification as-is.
