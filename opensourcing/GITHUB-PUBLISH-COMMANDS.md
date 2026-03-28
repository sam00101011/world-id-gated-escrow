# GitHub Publish Commands

GitHub repo names should use a URL-safe slug, so the repo name should be:

- `world-id-gated-escrow`

This sequence creates a clean public copy instead of publishing directly from the current working tree.

## 1. Rotate secrets first

Do this before any public push.

Rotate:
- deployer wallet key
- arbiter wallet key
- XMTP bot key
- World ID RP signing key
- any other app credentials tied to the demo

If any exposed wallet still holds funds, move them after rotation.

## 2. Create a clean public copy

```bash
mkdir -p /Users/samuelzeller/conductor/public-releases
rsync -av \
  --exclude '.git' \
  --exclude '.DS_Store' \
  --exclude 'cache' \
  --exclude 'out' \
  --exclude 'broadcast' \
  --exclude 'hackathon/.env' \
  --exclude 'hackathon/node_modules' \
  --exclude 'hackathon/web/node_modules' \
  /Users/samuelzeller/conductor/ThresholdGatedDrain/ \
  /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow/
```

## 3. Copy the open-source root files into the clean copy

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow
cp /Users/samuelzeller/conductor/ThresholdGatedDrain/opensourcing/.gitignore .gitignore
cp /Users/samuelzeller/conductor/ThresholdGatedDrain/opensourcing/LICENSE LICENSE
cp /Users/samuelzeller/conductor/ThresholdGatedDrain/opensourcing/CONTRIBUTING.md CONTRIBUTING.md
cp /Users/samuelzeller/conductor/ThresholdGatedDrain/opensourcing/SECURITY.md SECURITY.md
```

## 4. Apply the small doc fixes

Before the first push, manually update:
- root README audit report path
- any stale local-only notes
- any wording you want to tighten for open-source readers

Use these notes as the source:
- `ROOT-README-PATCH-NOTES.md`
- `HACKATHON-README-PATCH-NOTES.md`

## 5. Verify the clean copy

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow
forge test
```

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow/hackathon
npm install
npm run build
```

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow/hackathon/web
npm install
npm run build
```

## 6. Initialize git

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow
git init
git add .
git commit -m "Initial open-source release"
```

## 7. Create the GitHub repo and push

If you use the GitHub CLI:

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow
gh repo create world-id-gated-escrow --public --source=. --remote=origin --push
```

If you want it under a specific org or username:

```bash
cd /Users/samuelzeller/conductor/public-releases/world-id-gated-escrow
gh repo create YOUR_ACCOUNT_OR_ORG/world-id-gated-escrow --public --source=. --remote=origin --push
```

## 8. Post-publish checks

After the push:
- inspect the GitHub web UI for any accidental secret files
- confirm `.env` is not present
- confirm `node_modules` is not present
- confirm the README renders correctly
- confirm the license is detected by GitHub

## 9. Optional first release polish

You may also want to add:
- repo description
- topics like `solidity`, `world-id`, `x402`, `xmtp`, `base`, `escrow`
- a pinned screenshot or architecture diagram
