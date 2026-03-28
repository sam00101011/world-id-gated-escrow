# Contributing

Thanks for contributing to ThresholdGatedDrain.

## Project areas

- `src/` — core Solidity contracts
- `test/` — Foundry tests
- `hackathon/` — World ID, x402, and XMTP demo backend
- `hackathon/web/` — demo frontend

## Local setup

### Contracts

```bash
forge build
forge test
```

### Hackathon backend

```bash
cd hackathon
npm install
cp .env.example .env
npm run build
npm run dev
```

### Hackathon web

```bash
cd hackathon/web
npm install
npm run build
npm run dev
```

## Contribution expectations

- Keep changes focused.
- Do not commit secrets, wallet keys, or live credentials.
- Add or update tests when contract logic changes.
- Keep docs aligned with the actual API and behavior.
- Prefer small PRs with clear reasoning.

## Security-sensitive changes

If your change affects:
- escrow settlement logic
- role separation
- withdrawals
- token accounting
- arbiter authorization
- World ID verification
- x402 payment enforcement

call that out clearly in the PR description and include the test coverage added.

## Before opening a PR

- run the relevant tests and builds locally
- update docs if behavior changed
- check that no local files like `.env` or `node_modules` were staged
