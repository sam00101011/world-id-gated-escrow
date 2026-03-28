# Sanitize And Publish

## 1. Rotate secrets first

The current `hackathon/.env` contains sensitive material. Treat all of these as compromised and rotate them before publishing anything:

- `DEPLOYER_PRIVATE_KEY`
- `ARBITER_PRIVATE_KEY`
- `RP_SIGNING_KEY`
- any XMTP bot key
- any World ID app credentials you do not want reused

If funds are still on any exposed wallet, move them after rotation.

## 2. Remove tracked secret files

Delete from the public repo:
- `hackathon/.env`

Keep:
- `hackathon/.env.example`

## 3. Add the root metadata files

Copy these files from this folder into the repository root:
- `.gitignore`
- `LICENSE`
- `CONTRIBUTING.md`
- `SECURITY.md`

## 4. Remove vendored dependencies

Delete:
- `hackathon/node_modules`
- `hackathon/web/node_modules`

The public repo should rely on lockfiles plus install commands, not committed dependency trees.

## 5. Fix docs before publish

Recommended edits in the root repo before publishing:
- point the audit report path at `audit-erc20/AUDIT_REPORT.md`
- make sure README links are valid
- state clearly that World ID and x402 support can run in dev mode
- keep the trust model language honest: World ID proves humanness, not correctness

## 6. Re-verify from a clean clone

Run and confirm:
- `forge test`
- `cd hackathon && npm install && npm run build`
- `cd hackathon/web && npm install && npm run build`

## 7. Publish

Suggested public framing:
- open-source the contracts
- open-source the demo integration layer
- keep the long-term moat in arbiter network, reputation, and routing logic
