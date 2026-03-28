# Repo-Specific Open-Source Audit

This note captures the concrete issues found in the current ThresholdGatedDrain tree so the cleanup can stay fully planned inside opensourcing until you are ready to apply it.

## Current release blockers

### 1. Committed secrets

The biggest blocker is a tracked hackathon/.env file with live-looking secret material.

Sensitive entries currently present include:
- DEPLOYER_PRIVATE_KEY
- ARBITER_PRIVATE_KEY
- RP_SIGNING_KEY
- WORLD_APP_ID
- WORLD_RP_ID

Treat these as compromised for public-release purposes.
Even if they are testnet or demo-only, they should be rotated before publication.

## 2. No root .gitignore

The project currently has no root .gitignore.
That means a fresh public repo could easily re-commit:
- .env files
- node_modules
- Foundry output
- local cache files
- .DS_Store

## 3. Vendored dependencies are present

These directories are currently present and should not be part of the public repo:
- hackathon/node_modules
- hackathon/web/node_modules

They are large enough to bloat the repository and make the project look uncurated.

## 4. License mismatch

The root README says the project is MIT-licensed, but there is no actual LICENSE file in the repo root yet.

## 5. README path mismatch

The root README references AUDIT_REPORT.md at the repo root in the structure section, but the actual file lives at:
- audit-erc20/AUDIT_REPORT.md

## 6. Local noise worth removing before publication

Observed local-only files include:
- .DS_Store
- cache/
- vendored dependency folders

These are not catastrophic, but they do make the repo feel less intentional.

## What already looks good

- The root README is strong and communicates the wedge quickly.
- The contract story is coherent and legible.
- The hackathon README explains the trust model unusually well.
- TypeScript checks pass in both hackathon and hackathon/web.
- The contract source looks presentable for a public repo.

## Recommendation

Do not publish the project unchanged.

Instead:
1. rotate and remove sensitive material
2. add root metadata files
3. remove vendored dependencies
4. fix the small doc mismatches
5. verify from a clean clone
