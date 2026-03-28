# staged-milestone-drain
## Origin
- Run: Bytecut Prompt A/B Strict Finalists
- Run ID: 33284ce8-a5c9-4b23-9919-f4f9bf01e534
- Rank: 3
- Category: conditional-settlement
- Lineage: challenger from thresholdgateddrain
- Badges: most-productizable
## Scores
- Practical: 74
- Product: 72
- Utility per byte: 4
- Usefulness: 72
- Safety: 78
- Liveness: 82
- Authenticity: 80
- Extensibility: 60
- Runtime bytecode: 2666
- Creation bytecode: 2694
- Property tests passed: true
- Static risk tags: none
## Notes
Two-tranche escrow where an arbiter independently unlocks partial then final payment before a shared deadline. No re-deposit needed for phased payouts. Clean flag-packing, safe transfers, depositor refund after deadline. Fits agent task pipelines, phased audits, and milestone-gated API grants. Oversized at 2666 bytes vs 760-byte cap; no score parameter despite spec claiming attestation story. Functional but bloated.
Solid two-tranche escrow with independent arbiter gates, depositor refund, and correct flag packing. All four property tests pass. Logic is clean and reentrancy risk is low (flags set before send). Critical failure: 2666 runtime bytes against a 760-byte hard cap—3.5× overshoot—earning zero bytecode bonus and a discipline penalty. No arbiter-score submission (the spec mentions mid-score/final-score but the contract just has release1/release2 with no score parameter), so the attestation story is theater.
## Exported Files
- Main source: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/09-bytecut-prompt-ab-strict-top4/03-staged-milestone-drain/source/StagedMilestoneDrain.sol
- Export docs: /Users/samuelzeller/conductor/agentic ideas/mpp-autocontract-tournament-archive/09-bytecut-prompt-ab-strict-top4/03-staged-milestone-drain/docs
- Original run report: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/33284ce8-a5c9-4b23-9919-f4f9bf01e534/report.md
- Original run JSON: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/33284ce8-a5c9-4b23-9919-f4f9bf01e534/run.json
- Original leaderboard: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/33284ce8-a5c9-4b23-9919-f4f9bf01e534/leaderboard.json