# Bytecode Harness V2 Run

Run ID: 748d24d1-0033-40b7-ac90-8c53efc7728c

## Request

- Brief: META_PROMPT1_RECONSTRUCTION: Optimize for originality and novelty. Think outside the box and use the tools of protocols to the limit. Prefer tiny, protocol-native designs over bloated feature bundles. Start from the smallest plausible bytecode footprint and only spend extra bytes when utility clearly improves. Judge real Solidity, validation evidence, and measured bytecode instead of pitches.

Deployment target is Tempo/MPP, which is EVM compatible. Favor x402 receipts, agent attestations, manifest registries, auctioned access, and conditional settlement primitives.

Explore primitives, small protocols, and hyperstructures in the same search field.

Prefer a Bankr-backed operator workflow when running direct mode, but keep the contracts chain-portable.

Find useful small-bytecode Solidity primitives for agents on Tempo/MPP and x402. Rank the real contract code as a primitive by safety, agent utility, liveness, extensibility, and byte efficiency.
- Requested candidates: 30
- Target winners: 5
- Categories: receipt-attestation, discovery-registry, conditional-settlement, auction-allocation
- Property tests enabled: true

## Badge Winners

- smallestValid: epochedcapabilityannouncer
- bestUtilityPerByte: NonceReceipt – drop verify(), shrink to single-function core
- safest: NonceReceipt – drop verify(), shrink to single-function core
- mostExtensible: NonceReceipt – drop verify(), shrink to single-function core

## Winners

| Rank | Category | Title | Practical | Utility/Byte | Safety | Extensibility | Runtime | Badges |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | receipt-attestation | NonceReceipt – drop verify(), shrink to single-function core | 94 | 26 | 94 | 82 | 543 | best-utility-per-byte, safest, most-extensible, pareto-frontier |
| 2 | discovery-registry | epochedcapabilityannouncer | 87 | 25 | 74 | 79 | 522 | smallest-valid |
| 3 | conditional-settlement | incrementalmilestonedrain | 84 | 7 | 84 | 72 | 2045 |  |
| 4 | auction-allocation | Dutch Decay Access Auction | 79 | 7 | 78 | 60 | 1848 |  |
| 5 | receipt-attestation | ChainedReceiptLog | 69 | 20 | 61 | 65 | 564 |  |

## Category Targets

- receipt-attestation: 2
- discovery-registry: 1
- conditional-settlement: 1
- auction-allocation: 1

## Round History

| Round | Category | Seeded | Survivors | Notes |
| --- | --- | ---: | ---: | --- |
| 1 | receipt-attestation | 8 | 4 | 0 constrained improvements accepted |
| 2 | receipt-attestation | 4 | 2 | 1 constrained improvements accepted |
| 3 | discovery-registry | 8 | 4 | 0 constrained improvements accepted |
| 4 | discovery-registry | 4 | 2 | 0 constrained improvements accepted |
| 5 | discovery-registry | 2 | 1 | 1 constrained improvements accepted |
| 6 | conditional-settlement | 7 | 4 | 0 constrained improvements accepted |
| 7 | conditional-settlement | 4 | 2 | 1 constrained improvements accepted |
| 8 | conditional-settlement | 2 | 1 | 0 constrained improvements accepted |
| 9 | auction-allocation | 7 | 4 | 0 constrained improvements accepted |
| 10 | auction-allocation | 4 | 2 | 0 constrained improvements accepted |
| 11 | auction-allocation | 2 | 1 | 0 constrained improvements accepted |

## Winner Notes

### 1. NonceReceipt – drop verify(), shrink to single-function core

- Candidate ID: d06df16e-2dda-49ca-b6a9-96dad9ef772d
- Category: receipt-attestation
- Practical score: 94
- Utility-per-byte score: 26
- Runtime bytes: 543
- Creation bytes: 571
- Property tests passed: true
- Static risk tags: 
- Judge summary: NonceReceipt is a clean, minimal receipt primitive: single mapping, one function, three indexed topics, CEI pattern, custom error. The verify() removal is the right call—public getter is sufficient. 543 runtime bytes is reasonable but not exceptional; the event's six fields (two non-indexed) add ABI overhead. uint96 nonce packing is a genuine gas optimization. All four property signals pass. No admin surface, no loops, no reentrancy risk. Strongest weakness is bytecode size still above the 300-byte claim in the brief.
- Source: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/candidates/d06df16e-2dda-49ca-b6a9-96dad9ef772d/versions/v4433b486-f9bc-43ef-b922-06591cbb5d43/src/NonceReceipt.sol

### 2. epochedcapabilityannouncer

- Candidate ID: 33dca149-055f-4a4f-8611-08ebc6c24f3c
- Category: discovery-registry
- Practical score: 87
- Utility-per-byte score: 25
- Runtime bytes: 522
- Creation bytes: 550
- Property tests passed: true
- Static risk tags: 
- Judge summary: Solid log-native capability registry with correct packed-struct optimization and clean event schema. The single-SLOAD tip() is genuine. prevHash non-enforcement is an intentional design choice but creates silent chain-break risk that off-chain consumers must absorb entirely. Claimed 390-byte deploy ballooned to 550 creation / 522 runtime — a 33–34% overrun versus the pitch, suggesting the rationale oversold the packing benefit. All four discovery-registry properties satisfied; no security theater detected.
- Source: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/candidates/33dca149-055f-4a4f-8611-08ebc6c24f3c/versions/vb7e83fa4-972a-4d7f-89dd-30b5c615d2d7/src/CapabilityAnnouncer.sol

### 3. incrementalmilestonedrain

- Candidate ID: 272ccb3a-bf35-44a2-a4e7-a8c4f584ac8b
- Category: conditional-settlement
- Practical score: 84
- Utility-per-byte score: 7
- Runtime bytes: 2045
- Creation bytes: 2910
- Property tests passed: true
- Static risk tags: 
- Judge summary: Solid incremental escrow primitive with genuine hash-gated approval semantics. Bitmap state, fixed arrays, and O(1) approve() are disciplined. Reentrancy in refund() is handled correctly (zero portions before transfer, set bitmap to 0xFF). Weakness: 2045 runtime bytes is heavier than the design warrants — immutables plus 16 fixed storage slots inflate the footprint. No x402/agent-attestation hooks. Evidence is keccak256(abi.encode(bytes32)), a one-level hash that is trivially brute-forced for small preimage spaces; real deployments need stronger preimage discipline.
- Source: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/candidates/272ccb3a-bf35-44a2-a4e7-a8c4f584ac8b/versions/v783ebd45-be24-4c8f-98fe-bea6a9127e35/src/MilestoneDrain.sol

### 4. Dutch Decay Access Auction

- Candidate ID: 9f245502-e166-42a2-b135-550089a44445
- Category: auction-allocation
- Practical score: 79
- Utility-per-byte score: 7
- Runtime bytes: 1848
- Creation bytes: 2473
- Property tests passed: true
- Static risk tags: 
- Judge summary: Solid single-winner Dutch auction primitive with correct linear decay, proper refund ordering, and an on-chain access receipt event usable as an x402 token. All four property signals pass. Main weaknesses: runtime bytecode at 1,848 bytes overshoots the claimed 1,400-byte target by ~32%, and the manual `_lock` reentrancy guard adds state overhead versus a tighter packed approach. Beneficiary DoS risk exists if beneficiary is a reverting contract. Single-winner finality is clean; no mappings or arrays keeps state minimal. Extensibility is limited by immutable-only configuration.
- Source: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/candidates/9f245502-e166-42a2-b135-550089a44445/versions/v218f68a4-fd01-4382-8c72-2f3b81d8ceb8/src/DutchDecayAccess.sol

### 5. ChainedReceiptLog

- Candidate ID: c6880e27-82e0-4c8c-850a-944320a43a68
- Category: receipt-attestation
- Practical score: 69
- Utility-per-byte score: 20
- Runtime bytes: 564
- Creation bytes: 592
- Property tests passed: true
- Static risk tags: weak-context-binding, replay-risk
- Judge summary: Clean, minimal append-only receipt chain with genuine hash-linking and correct event emission. The single mapping head is elegant. However, two real weaknesses undercut the security story: (1) no chain-ID or contract-address binding means logs are portable across forks/deployments, enabling cross-context replay; (2) identical payload in the same block produces the same hash, silently making the head indistinguishable from a duplicate—an indexer ambiguity the rationale claims is prevented. Actual bytecode (564 runtime) is roughly 2× the claimed 280 bytes, a credibility gap.
- Source: /Users/samuelzeller/conductor/mpp autocontract factory/vendor/idea-foundry/.data/bytecode-harness-v2/runs/748d24d1-0033-40b7-ac90-8c53efc7728c/candidates/c6880e27-82e0-4c8c-850a-944320a43a68/versions/vbca64276-e88d-4536-8d5f-eaff12543430/src/ChainedReceiptLog.sol
