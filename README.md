# ThresholdGatedDrain

Quality-gated escrow for the agent economy. An arbiter scores the work. If the score is good enough, payment releases. If not, the client gets refunded. No disputes, no delays, no trust required.

## Settlement Truth Table

| Condition | Outcome |
|---|---|
| `score >= threshold` | Beneficiary paid (minus operator fee) |
| `score < threshold` | Depositor refunded immediately |
| No score by deadline | Depositor refunds themselves |

That's the entire protocol. Three paths, no ambiguity.

## Why This Exists

AI agents do work for money. But "did the agent do the job well enough?" is a judgment call, not a hash verification. Every other settlement primitive handles binary delivery (hashlock: reveal secret → get paid). ThresholdGatedDrain handles *quality* — a human or oracle scores the result on a 0–100 scale, and the contract decides based on a pre-agreed threshold.

## Contracts

| Contract | Chain | Address | Tests |
|---|---|---|---|
| ThresholdGatedDrainV2 (ETH) | — | Not yet deployed | 28 passing |
| ThresholdGatedDrainERC20 (USDC) | Base Sepolia | [`0xd17A456971ad47ab3d1B54168d25296f693c11a5`](https://sepolia.basescan.org/address/0xd17A456971ad47ab3d1B54168d25296f693c11a5) | 28 passing |

Both variants are audited by [Plamen](https://github.com/PlamenTSV/plamen) (autonomous multi-agent audit, 24 findings, all addressed). Total: 56 tests passing.

## Security Properties

- **Pull-payment** — no push-payment DoS. Beneficiary, operator, and depositor all call `withdraw()` separately.
- **Balance-delta deposits** — actual tokens received are measured, not the requested amount. Handles fee-on-transfer tokens.
- **Role separation** — depositor ≠ arbiter ≠ operator enforced on-chain. No self-dealing.
- **Fee cap** — operator fee capped at 50% (5000 bps). No degenerate deals.
- **CEI pattern** — state updated before any external calls.
- **Burn sentinel** — `withdrawTo(address)` escape hatch for blacklisted addresses.

## Project Structure

```
ThresholdGatedDrain/
├── src/
│   ├── ThresholdGatedDrainV2.sol        ← hardened ETH escrow
│   ├── ThresholdGatedDrainERC20.sol     ← hardened ERC20/USDC escrow
│   └── base/ThresholdGatedDrain.sol     ← original tournament contract
├── test/                                ← 56 tests (28 per variant)
├── hackathon/                           ← World ID + x402 + XMTP integration
├── PRODUCT-SPEC.md                      ← use cases, revenue model, trust analysis
├── ARCHITECTURE.md                      ← contract design, hardening decisions
├── ARBITER-DISCOVERY.md                 ← arbiter recommendation system notes
└── audit-erc20/AUDIT_REPORT.md          ← Plamen audit (1,029 lines)
```

## Build and Test

```bash
forge build
forge test
```

## Hackathon Demo

See [`hackathon/README.md`](hackathon/README.md) for the World ID + x402 + XMTP integration layer. The hackathon integration includes dev-mode pathways for local testing; see that README for exact behavior.

## License

MIT
