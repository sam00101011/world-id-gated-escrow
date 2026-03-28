# Root README Patch Notes

These are the recommended edits to make in the root README.md when you are ready to apply the open-source cleanup.

## 1. Fix the project structure section

Current structure note points to:
- AUDIT_REPORT.md

Recommended replacement:
- audit-erc20/AUDIT_REPORT.md

Suggested updated block:

ThresholdGatedDrain/
├── src/
│   ├── ThresholdGatedDrainV2.sol        ← hardened ETH escrow
│   ├── ThresholdGatedDrainERC20.sol     ← hardened ERC20/USDC escrow
│   └── base/ThresholdGatedDrain.sol     ← original tournament contract
├── test/                                ← core Foundry tests
├── hackathon/                           ← World ID + x402 + XMTP integration
├── PRODUCT-SPEC.md                      ← use cases, revenue model, trust analysis
├── ARCHITECTURE.md                      ← contract design, hardening decisions
├── ARBITER-DISCOVERY.md                 ← arbiter recommendation system notes
└── audit-erc20/AUDIT_REPORT.md          ← audit report

## 2. Make the test instructions more honest

If vendored audit libraries remain excluded from the public release, the root README should distinguish:
- core protocol tests
- auxiliary audit workspace tests

Suggested direction:
- keep forge test if it works cleanly after cleanup
- otherwise document the exact command that exercises the main supported suite

## 3. Add one sentence about demo-vs-prod nuance

The root README should point readers to the hackathon README for:
- World ID dev mode
- x402 fallback behavior
- chat-native demo workflow

Suggested sentence:
- The hackathon integration layer includes dev-mode pathways for local testing; see hackathon/README.md for exact behavior.

## 4. Keep the trust model crisp

The current README is already good.
If anything, preserve the line that this primitive handles subjective quality rather than binary delivery.
That is the central category-defining idea.
