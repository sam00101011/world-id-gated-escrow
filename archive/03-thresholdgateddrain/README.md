# thresholdgateddrain
## Origin
- Run: Settlement / Auction Refinement Top 5
- Run ID: 2c4d8e54-c9c1-43d9-9bd7-34acff342408
- Rank: 3
- Category: conditional-settlement
- Lineage: challenger from incrementalmilestonedrain
- Badges: most-productizable, pareto-frontier
## Scores
- Practical: 74
- Product: 81
- Utility per byte: 6
- Usefulness: 82
- Safety: 88
- Liveness: 85
- Authenticity: 90
- Extensibility: 62
- Runtime bytecode: 2074
- Creation bytecode: 2102
- Static risk tags: none
## Notes
Single-condition escrow that releases funds to a beneficiary when a trusted arbiter submits a passing score, with automatic deadline refund. Clean three-path settlement: pay, refund, timeout. Fits x402 oracle-gated payment flows for audits, delivery verification, or agent task completion. No milestone arrays, no loops—one decisive gate. Arbiter cannot signal early failure, and bytecode runs 2.7× over target, but the core money-flow logic is sound and deployable.
Solid, honest conditional-escrow primitive: three clean exit paths, per-deal arbiter, settled-flag-before-transfer reentrancy guard, and call()-based transfer. All four property signals satisfied. Main weaknesses: runtime is 2074 bytes against a 760-byte hard cap (2.7× overshoot), no msg.value overflow guard for uint128 truncation, and the arbiter cannot submit a failing score to trigger early refund—depositor must wait for deadline even on clear failure.
## Exported Files
- Main source: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/04-settlement-auction-refinement-top5/03-thresholdgateddrain/source/ThresholdGatedDrain.sol
- Export docs: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/04-settlement-auction-refinement-top5/03-thresholdgateddrain/docs
- Original run report: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/2c4d8e54-c9c1-43d9-9bd7-34acff342408/report.md
- Original run JSON: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/2c4d8e54-c9c1-43d9-9bd7-34acff342408/run.json
- Original leaderboard: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/2c4d8e54-c9c1-43d9-9bd7-34acff342408/leaderboard.json