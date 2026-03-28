# split-payout threshold escrow with partial release ladder
## Origin
- Run: Hybrid Prompt A/B By-Category Finalists
- Run ID: ef25ab86-81a6-481c-b78d-a1fe767b37d4
- Rank: 2
- Category: conditional-settlement
- Lineage: challenger from thresholdgateddrain
- Badges: safest, pareto-frontier
## Scores
- Practical: 79
- Product: 72
- Utility per byte: 6
- Usefulness: 82
- Safety: 88
- Liveness: 85
- Authenticity: 80
- Extensibility: 70
- Runtime bytecode: 2309
- Creation bytecode: 2337
- Property tests passed: true
- Static risk tags: none
## Notes
Pull-pattern escrow splitting ETH between beneficiary and depositor proportional to an arbiter's 0–100 score. Solves real freelance/milestone payment economics where binary pass/fail is too coarse. Correct reentrancy handling, deadline refund, and atomic split math. Threshold parameter is stored but unenforced—arbiter can score freely. At 2309B runtime it's 3× the category hard cap, limiting its appeal as a lean protocol primitive but still deployable as a product contract.
Solid partial-payout escrow with correct pull-pattern, atomic split math, and deadline refund. All four property tests pass. The design is genuinely useful for reviewed-task economics. Critical weakness: 2309B runtime is 3× the hard cap of 760B—significant bloat from public mappings, packed struct overhead, and three events. The threshold field is stored but never enforced as a gate (score is arbiter-supplied freely). Single claimable mapping conflates multiple escrows, creating cross-escrow balance accumulation that is correct but opaque.
## Exported Files
- Main source: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/11-bytecut-hybrid-ab-hybrid-top4/02-split-payout-threshold-escrow-with-partial-release-ladder/source/SplitEscrow.sol
- Export docs: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/11-bytecut-hybrid-ab-hybrid-top4/02-split-payout-threshold-escrow-with-partial-release-ladder/docs
- Original run report: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/ef25ab86-81a6-481c-b78d-a1fe767b37d4/report.md
- Original run JSON: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/ef25ab86-81a6-481c-b78d-a1fe767b37d4/run.json
- Original leaderboard: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/ef25ab86-81a6-481c-b78d-a1fe767b37d4/leaderboard.json