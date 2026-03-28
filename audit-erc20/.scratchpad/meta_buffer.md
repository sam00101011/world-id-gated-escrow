# Meta-Buffer: ThresholdGatedDrainERC20 (escrow)

## Protocol Classification
- **Type**: escrow / payment
- **Key Indicators**: deposit, score, refund, beneficiary, arbiter, threshold
- **Language**: Solidity / EVM

## RAG Status
RAG_TOOLS_AVAILABLE = false
MCP probe result: unified-vuln-db tools not available in this environment. Phase 4b.5 RAG Sweep will compensate.

## Common Vulnerabilities for escrow
[RAG UNAVAILABLE - MCP tools not present]

Derived from static knowledge (escrow/payment protocol common patterns):
1. **Arbiter trust / access control bypass**: If arbiter role can be set or changed without proper guards, an attacker may hijack control of fund distribution.
2. **Reentrancy on token transfers**: ERC20 `transfer`/`transferFrom` calls before state updates can allow reentrant calls. Especially relevant if hooks (ERC777, callback tokens) are used.
3. **Score/threshold manipulation**: If the scoring mechanism can be called multiple times or by unauthorized parties, funds may be drained to unintended beneficiaries.
4. **Refund bypass / griefing**: Conditions for refund to depositor vs. release to beneficiary may be manipulable by one party.
5. **Precision loss in threshold math**: Integer division truncation in threshold calculations can lead to off-by-one or rounding errors that allow extraction.
6. **Denial of service on claim**: If beneficiary or depositor claim functions can be front-run or blocked, funds may be permanently locked.
7. **Event manipulation / off-chain reliance**: If the protocol relies on off-chain events emitted by arbiter or state transitions, missing/incorrect events may cause operational failures.
8. **ERC20 fee-on-transfer / rebasing token edge cases**: If non-standard tokens are used, actual received amounts may differ from tracked amounts.
9. **Deal state machine bugs**: Transitions between deal states (created → scored → distributed) may allow skipping steps or replaying transitions.
10. **Missing zero/boundary checks**: Zero-value deposits, zero-threshold deals, or deals with self as beneficiary/arbiter may bypass intended invariants.

## Attack Vectors
[RAG UNAVAILABLE - derived from static knowledge]

- **Access Control Bypass**: Unauthorized address calling score/distribute/refund functions
- **Reentrancy**: Token transfer callbacks before state finalization
- **Griefing / DoS**: Preventing claim by blocking or reverting in callbacks
- **Threshold manipulation**: Manipulating score to just meet or miss threshold
- **Role confusion**: Depositor == arbiter or beneficiary == arbiter creating conflicts of interest not guarded by code
- **Replay**: Re-executing a completed deal's distribution
- **Flash loan precondition manipulation**: If any threshold or balance check can be temporarily satisfied via flash loan

## Root Cause Analysis
[RAG UNAVAILABLE - derived from static knowledge]

Common root causes in escrow protocols:
- **Missing state checks**: Functions callable in wrong state (e.g., refund callable after distribution)
- **CEI pattern violations**: Checks-Effects-Interactions not followed around token transfers
- **Insufficient role validation**: `msg.sender` checks missing or bypassable
- **Unchecked return values**: ERC20 `transfer` return value not checked (older patterns)
- **Arithmetic assumptions**: Assuming integer math is exact when dealing with scaled scores/thresholds

## Solodit / Prior Audit References
[RAG UNAVAILABLE - MCP tools not present]

Related known audit findings from static knowledge:
- Multiple escrow audits have found reentrancy in distribution functions (e.g., Codex, Escrow Finance)
- Arbiter role griefing found in several payment protocol audits
- Threshold/score rounding bugs found in performance-based escrow designs
- ERC20 non-standard token handling issues (fee-on-transfer) frequently missed

## Questions for Analysis Agents
1. Is there a reentrancy guard on the distribution/claim function?
2. Can the arbiter be set to the depositor or beneficiary address (conflict of interest)?
3. Is the threshold comparison `>=` or `>`? Does rounding favor attacker or victim?
4. What happens if `score` is called multiple times by the arbiter - is it idempotent?
5. Can a deal be refunded AND distributed (double-spend state)?
6. Are ERC20 transfer return values checked?
7. Is there a zero-value deposit guard?
8. Can the beneficiary or arbiter be the zero address?
9. Is there a timelock or deadline mechanism, and can it be bypassed?
10. What token standards are supported - could fee-on-transfer tokens cause accounting drift?
11. Are events emitted for all state transitions (deal creation, scoring, distribution, refund)?
12. Is there any flash loan accessible state that could manipulate threshold checks?
