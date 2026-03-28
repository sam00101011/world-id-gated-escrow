# Findings

## Executive Summary

- The original broad `30 -> 5` run is still the best all-around search for tiny, elegant primitives.
- The new focused runs are better for targeted product discovery:
  - the discovery-only run found stronger operational registry patterns
  - the settlement/auction run found stronger monetizable money-flow primitives
- The focused pair was slightly cheaper than the original broad run:
  - original broad run: about `$3.021183`
  - focused pair combined: about `$2.946867`
- The main quality gains came from better seeds and tighter category scoping, not from the improvement loop.
- Bytecode discipline is still the biggest weakness across the new focused winners.

## Run Inventory

| Run | Run ID | Shape | Focus | Status | Cost |
| --- | --- | --- | --- | --- | ---: |
| Original broad run | `748d24d1-0033-40b7-ac90-8c53efc7728c` | `30 -> 5` | mixed | completed | `$3.021183` |
| Mixed challenger run | `2461f75e-4867-4326-9d64-9cabf461a43c` | `20 -> 5` | receipts + discovery | completed | `$2.035371` |
| Wide rerun | `c4002729-5669-4ecb-8be6-ab8d144b53ab` | `40 -> 8 -> 5` | mixed | incomplete | `$3.925725` so far |
| Discovery refinement | `1181a9f9-4fa9-460a-a47a-8f892b3d81ca` | `20 -> 5` | discovery only | completed | `$1.216818` |
| Settlement/auction refinement | `2c4d8e54-c9c1-43d9-9bd7-34acff342408` | `24 -> 6` | settlement + auction | completed | `$1.730049` |

## Cross-Run Findings

- Best broad search: the original `30 -> 5` run still has the nicest all-around winner set.
- Best receipt outcomes: the mixed challenger run remains the strongest receipt-focused result set.
- Best discovery infrastructure search: the discovery-only run.
- Best settlement and auction search: the settlement/auction run.
- Worst value so far: the interrupted wide rerun. It was more expensive and never produced a trustworthy final set.
- The focused runs produced cleaner category signal than the mixed runs.
- The focused runs did not improve bytecode compactness enough. Most winners are still well over their target caps.
- In both focused runs, constrained improvement passes accepted `0` improvements. The harness got better because of run design and seeds, not because late-stage improvements suddenly became effective.

## Discovery-Only Winners

### 1. chained-root-manifest-with-predecessor-link

What it does:
Maintains a current manifest root plus explicit predecessor linkage, sequence numbers, and owner/delegate publishing rights.

Problem solved:
Publishing updated manifests without losing auditability or trusting indexers to guess history.

Use cases:
- agent capability registries
- x402 service manifest publication
- protocol namespace metadata

User flow:
- owner or delegate rotates to a new root and metadata hash
- the contract emits the new root with the predecessor link
- consumers read the latest record while indexers reconstruct the full rotation chain

Why it matters:
It is the strongest overall discovery winner because it combines versioning, history continuity, and operator separation.

### 2. Delegated Publish Namespace Registry

What it does:
Lets an owner claim a namespace slot, assign a delegate, publish new roots, and later transfer ownership.

Problem solved:
Cold owners should not need to use their key every time a manifest or namespace record changes.

Use cases:
- CI-published manifests
- team-managed service namespaces
- agent directories with hot operational keys

User flow:
- owner claims a namespace slot
- owner assigns a hot delegate
- delegate publishes updated roots and versions
- owner can revoke or transfer the slot later

Why it matters:
This is the most operationally realistic discovery primitive in the latest field.

### 3. delegated-trait-anchor-with-expiry

What it does:
Adds time-bounded delegation to per-trait capability anchoring.

Problem solved:
Scoped updates should expire automatically so temporary operators do not keep indefinite authority.

Use cases:
- temporary publish rights for Bankr-backed agents
- rotating ops keys
- delegated updates to individual capability traits

User flow:
- owner sets a delegate plus expiry for a specific trait
- delegate updates the trait hash while the delegation is active
- consumers read the latest trait metadata and version

Why it matters:
It brings good operator hygiene to trait-level discovery, though it is still too large in bytecode.

### 4. trait-versioned-anchor-registry

What it does:
Stores per-trait hashes with version counters and transfer support.

Problem solved:
Consumers need a cheap way to know whether one trait changed without re-reading a whole manifest.

Use cases:
- capability routing
- cache invalidation for manifests
- modular agent discovery

User flow:
- trait owner sets or updates a trait hash
- consumers read the trait and its version
- ownership of a trait can transfer to a new publisher

Why it matters:
This is the cleanest utility-per-byte discovery primitive of the new discovery run, even though it still exceeds the preferred size target.

### 5. predecessor-pinned-namespace-root

What it does:
Maintains a namespace root where each update is pinned to the previous root, with two-step ownership transfer.

Problem solved:
Namespace updates should not silently fork or lose continuity.

Use cases:
- auditable namespace registries
- stable protocol manifests
- historical capability feeds

User flow:
- owner updates the namespace root
- the new root points to the predecessor
- consumers and indexers follow the chain to verify history

Why it matters:
It is a narrow but honest primitive for trustable registry history.

## Settlement And Auction Winners

### 6. multirevealescrow

What it does:
Hosts many hash-reveal escrows in a single deployment, each isolated by a deterministic deal ID.

Problem solved:
Payment-for-secret flows should not require a new contract per deal.

Use cases:
- paying for API keys
- paying for decryption keys
- signed attestation delivery
- conditional access to off-chain payloads

User flow:
- payer opens a deal with a beneficiary, hash, amount, and expiry
- beneficiary reveals the matching preimage to claim
- payer cancels after expiry if the secret is never revealed

Why it matters:
This is the strongest marketplace/payment primitive of the new money-focused run.

### 7. CommitRevealWindowEscrow

What it does:
Locks a payment behind a commit hash and hard claim window.

Problem solved:
A payer wants to pay only if a beneficiary can reveal the committed secret in time.

Use cases:
- x402 task settlement
- secret delivery
- conditional service fulfillment

User flow:
- payer deposits with a commit hash and window
- beneficiary reveals the secret and claims before expiry
- payer reclaims after expiry if no valid reveal happens

Why it matters:
This is a very crisp trust boundary with no oracle dependency.

### 8. thresholdgateddrain

What it does:
Releases payment only if a trusted arbiter submits a score above a configured threshold.

Problem solved:
Some work needs judgment, not just a cryptographic reveal.

Use cases:
- audit payouts
- QA-gated agent tasks
- bounty review systems
- oracle-gated work completion

User flow:
- depositor funds the deal with beneficiary, arbiter, threshold, and deadline
- arbiter submits a score
- if the score passes, beneficiary is paid
- otherwise the depositor refunds after timeout

Why it matters:
This is the most productizable contract in the latest money run. It has a clear buyer and fee model.

### 9. hashlocktimeoutescrow

What it does:
Implements a classic HTLC-style escrow using a hashlock and timeout.

Problem solved:
Two parties need a payment that resolves based on revealing a secret before expiry.

Use cases:
- conditional access sales
- agent-to-agent atomic coordination
- cross-system secret handoff

User flow:
- depositor locks funds against a hash and deadline
- payee reveals the preimage to claim
- depositor refunds after deadline if no reveal occurs

Why it matters:
It is a standard, honest primitive and a good baseline for atomic conditional payment flows.

### 10. withdrawbidauction

What it does:
Runs an ascending auction where losers withdraw their refunds instead of being paid back inline.

Problem solved:
Inline refunds are a common DoS and complexity problem in auctions.

Use cases:
- premium API access sales
- compute slot auctions
- namespace or handle sales

User flow:
- bidders call `bid`
- losing balances accumulate as withdrawable credits
- someone closes the auction
- beneficiary gets the winning bid
- losers withdraw their funds separately

Why it matters:
This is the most buildable auction winner because its settlement pattern is simpler and safer than the soft-close version.

### 11. softcloseauction

What it does:
Runs an anti-sniping auction where late bids extend the deadline.

Problem solved:
Last-second sniping can make auctions unfair for scarce slots.

Use cases:
- auctioned API slots
- scarce compute capacity
- premium x402 access windows

User flow:
- bidders place bids
- late bids extend the soft deadline
- someone settles after the real end
- beneficiary gets paid
- losers withdraw refunds

Why it matters:
It is a real anti-sniping auction primitive, though less attractive than `withdrawbidauction` because of liveness and beneficiary-edge-case risks.

## What I Would Build

### 1. thresholdgateddrain

Why:
This is the clearest business primitive in the current field. It has a direct buyer, an obvious fee model, and maps cleanly to agent task completion, audits, review-driven payouts, and enterprise automation.

### 2. Delegated Publish Namespace Registry

Why:
This is the best infrastructure primitive in the discovery field. Cold ownership plus hot publishing is exactly what real systems want for operator safety and continuous manifest publication.

### 3. multirevealescrow

Why:
This is the strongest reusable commerce rail for "pay when the secret or deliverable is revealed." It supports many deals in one contract, which makes it much easier to build a real marketplace on top.

### 4. withdrawbidauction

Why:
This is the cleanest auction primitive in the latest field. The pull-refund pattern is the right default, and the product story is obvious for scarce access or premium lanes.

## What The New Focused Runs Changed

- They did not replace the older runs completely.
- They did improve specific lanes:
  - discovery is now better scoped around delegation, namespace control, and manifest history
  - settlement/auction is now better scoped around monetizable payment flows
- They reinforced a useful strategy:
  - keep baseline `v2` stable
  - use forked refinement runs for focused exploration
  - split discovery from money primitives instead of mixing them in one tournament

## Main Open Problems

- Bytecode is still too high across most winners.
- The current improvement loop is weak; it produced zero accepted improvements in the focused runs.
- Some winners still need hardening for production:
  - `thresholdgateddrain`: add explicit early-fail path and safer amount bounds
  - `Delegated Publish Namespace Registry`: add expiry/nonces or better delegate lifecycle semantics
  - `multirevealescrow`: handle beneficiary-revert edge cases more gracefully
  - `withdrawbidauction`: add safer beneficiary payout recovery path

## Bottom Line

- Best broad search: original `30 -> 5`
- Best discovery-focused search: discovery-only refinement
- Best money-focused search: settlement/auction refinement
- Best immediate build candidate: `thresholdgateddrain`
- Best infrastructure build candidate: `Delegated Publish Namespace Registry`
- Best marketplace primitive: `multirevealescrow`
- Best auction primitive: `withdrawbidauction`

## Hybrid Prompt A/B

Experiment:
- all-normal prompts vs hybrid prompt policy
- hybrid policy:
  - discovery-registry: `normal`
  - conditional-settlement: `strict-bytecut`
  - auction-allocation: `strict-bytecut`

Runs:
- all-normal control: `4ea07dbd-f0a3-42b7-9388-cdd0e2472b09`
- hybrid-by-category: `ef25ab86-81a6-481c-b78d-a1fe767b37d4`

Cost:
- all-normal: `89` requests, `182,087` input, `60,679` output, `242,766` total tokens, `$1.456446`
- hybrid: `87` requests, `186,430` input, `56,106` output, `242,536` total tokens, `$1.400880`
- combined: `176` requests, `368,517` input, `116,785` output, `485,302` total tokens, `$2.857326`

Control top 4:
- `multi-deal hashlock escrow` (`1773` runtime bytes)
- `timeboxed preimage relay with fee split` (`3802`)
- `dutch-decay-slot-auction` (`2039`)
- `reserve-price-timeout-auction` (`1992`)

Hybrid top 4:
- `multi-namespace manifest registry with per-namespace owner transfer` (`1165` runtime bytes)
- `split-payout threshold escrow with partial release ladder` (`2309`)
- `multi-deal hashlock escrow` (`1609`)
- `capability selector map with versioned root` (`862`)

Takeaways:
- Hybrid clearly improved field fill quality: it reached bracket play with only `1` failed seed versus `5` for all-normal.
- Hybrid recovered discovery finalists while still keeping a strong settlement entry in the final `4`.
- Hybrid produced a smaller `multi-deal hashlock escrow` than all-normal (`1609` vs `1773` runtime bytes).
- Hybrid did not preserve the strongest auction outcomes from the all-normal arm; the control produced the better auction finalists.
- Best conclusion so far: use hybrid prompt policy for mixed discovery + settlement refinement, but keep pure strict-bytecut runs for auction-focused hardening.

## Settlement Hardening Trial

Run:
- requested config: `examples/factory-tempo-settlement-hardening-bankr.json`
- actual run id: `77445c59-7bb6-4b73-9284-133c33e58c70`

Important caveat:
- The request was generated as settlement-only, but the `settlement-auction-refinement-v2` fork silently widened categories back to settlement + auction at runtime.
- That override is now patched in `vendor/idea-foundry/src/bytecode-harness-v2-settlement-auction-refinement.ts` so future settlement-only runs will respect the requested category subset.

Cost:
- `108` requests
- `206,200` input tokens
- `72,613` output tokens
- `278,813` total tokens
- `$1.707795`

Winners:
- `slot-auction with pull refunds` (`1210` runtime bytes)
- `keyed-pull vault` (`1723`)
- `multi-deal hashlock registry` (`1010`)

Takeaways:
- The liveness-focused brief did help surface a better settlement shape: `keyed-pull vault` replaced direct-push settlement with a cleaner pull-only flow.
- `multi-deal hashlock registry` was the smallest and best utility-per-byte settlement survivor, but it still failed the exact liveness requirement because beneficiary revert can still brick funds.
- The strongest overall winner was unexpectedly an auction primitive, which is useful product signal but not the experiment we intended.
- The run was much more selective than the hybrid prompt A/B runs, suggesting the hardening brief is filtering aggressively rather than broadening the field.

## Settlement Hardening Clean Rerun

Run:
- config: `examples/factory-tempo-settlement-hardening-bankr.json`
- clean rerun id: `94614db9-65cb-49a5-9dae-0b972834e17d`

What changed:
- The runtime category override bug was fixed first.
- This rerun respected the requested category set and stayed `conditional-settlement` only from start to finish.

Cost:
- `47` requests
- `88,341` input tokens
- `31,211` output tokens
- `119,552` total tokens
- `$0.733188`

Winners:
- `split-claim hashlock with operator registry` (`1761` runtime bytes)
- `batch-hashlock-pull-escrow` (`1623`)
- `arbiter-pull-score-escrow` (`1708`)

Takeaways:
- The clean rerun gave the best settlement-only field so far for liveness-focused designs.
- All three winners switched to pull-payment or pull-claim settlement, which is exactly the hardening direction we wanted.
- The top winner has the best product story so far for x402 middleware: reveal, split fees, withdraw later.
- The main remaining problem is bytecode size, not logic shape. All three winners are still far above the hard ceiling.
- Property tests did not pass on the final winners, so the next step should be targeted hardening rather than declaring these production-ready.

## Split-Claim Hashlock Hardened Prototype

Prototype path:
- `research/smallest-bytecode/split-claim-hashlock-hardened`

What changed:
- added a real operator self-registration flow
- added explicit reveal-before-deadline enforcement
- required a valid registered operator when a non-zero fee split is configured
- guarded the `uint96` cast on deposit
- kept pull-payment settlement so beneficiary revert cannot brick reveal

Verification:
- `forge test`: 7 passed, 0 failed
- initial hardening size: `2199` runtime bytes
- after keyed-deal bytecut pass: `2173` runtime bytes

Takeaway:
- The contract is now much better as a real build candidate from a correctness and liveness perspective.
- The first bytecut pass only saved `26` runtime bytes, so most remaining bloat is structural rather than superficial.
- The next meaningful size reduction will probably require product tradeoffs such as externalizing operator registration or simplifying the escrow surface further.
