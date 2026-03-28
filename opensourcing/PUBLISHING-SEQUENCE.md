# Publishing Sequence

This is the safest order to move from private prototype to public repository.

## Step 1: Secret rotation

Do this before any public push.

Rotate:
- deployer wallet key
- arbiter wallet key
- XMTP bot key
- World ID RP signing key
- any other app credentials tied to the demo

If any exposed wallet still holds funds, move them after rotation.

## Step 2: Repo sanitation

Prepare the public tree by:
- deleting tracked .env
- deleting vendored node_modules
- removing .DS_Store
- adding root .gitignore
- adding root LICENSE
- adding root CONTRIBUTING.md
- adding root SECURITY.md

## Step 3: Doc corrections

Before the first public push:
- fix the audit report path in the root README
- verify all README links
- confirm setup instructions work from a clean clone
- keep demo-vs-prod distinctions explicit

## Step 4: Fresh verification

From a clean checkout, confirm:
- contracts build
- protocol tests pass
- hackathon backend builds
- hackathon web builds

## Step 5: Public framing

Lead with:
- the core protocol
- the settlement truth table
- the quality-gated escrow concept

Position the hackathon layer as:
- a working integration layer showing World ID, x402, and XMTP in context

## Step 6: Initial publish

For the first public release:
- keep scope tight
- avoid overclaiming production readiness
- be explicit about what is demo-ready vs hardened
