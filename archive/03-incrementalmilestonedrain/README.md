# incrementalmilestonedrain
## Origin
- Run: Original Broad 30 -> 5
- Run ID: 748d24d1-0033-40b7-ac90-8c53efc7728c
- Rank: 3
- Category: conditional-settlement
- Lineage: none
- Badges: none
## Scores
- Practical: 84
- Utility per byte: 7
- Usefulness: 88
- Safety: 84
- Liveness: 82
- Authenticity: 91
- Extensibility: 72
- Runtime bytecode: 2045
- Creation bytecode: 2910
- Property tests passed: true
- Static risk tags: none
## Notes
No product summary captured.
Solid incremental escrow primitive with genuine hash-gated approval semantics. Bitmap state, fixed arrays, and O(1) approve() are disciplined. Reentrancy in refund() is handled correctly (zero portions before transfer, set bitmap to 0xFF). Weakness: 2045 runtime bytes is heavier than the design warrants — immutables plus 16 fixed storage slots inflate the footprint. No x402/agent-attestation hooks. Evidence is keccak256(abi.encode(bytes32)), a one-level hash that is trivially brute-forced for small preimage spaces; real deployments need stronger preimage discipline.
## Exported Files
- Main source: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/01-original-30x5-broad/03-incrementalmilestonedrain/source/MilestoneDrain.sol
- Export docs: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/01-original-30x5-broad/03-incrementalmilestonedrain/docs
- Original run report: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/report.md
- Original run JSON: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/run.json
- Original leaderboard: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/leaderboard.json