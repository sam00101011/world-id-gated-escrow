# Template Recommendations

## Protocol Classification

- **Type**: Escrow / Conditional Payment
- **Complexity**: Low (single contract, 170 lines)
- **Language**: EVM / Solidity 0.8.28
- **Upgradeability**: None (immutable)
- **Admin**: None (no global admin)

## BINDING MANIFEST

| Template | Pattern Trigger | Required? | Reason |
|----------|-----------------|-----------|--------|
| SEMI_TRUSTED_ROLES | SEMI_TRUSTED_ROLE flag (arbiter controls fund routing, operator self-registers) | **YES** | Arbiter is semi-trusted - chosen by depositor but controls scoring outcome. Operator is self-registered. |
| TOKEN_FLOW_TRACING | BALANCE_DEPENDENT flag (internal `balances` mapping) | **YES** | Internal accounting must match actual token balance. Fee-on-transfer/rebasing token risks. CEI pattern analysis needed. |
| EXTERNAL_PRECONDITION_AUDIT | External interaction (paymentToken.transferFrom, paymentToken.transfer) | **YES** | Token transfer failures, non-standard ERC20 behavior, reentrancy via malicious tokens. |
| VERIFICATION_PROTOCOL | Always | **YES** | Required for all audits. |
| FORK_ANCESTRY | Always (recon TASK 0) | **YES** | Required for all audits (already handled by recon). |
| EVENT_CORRECTNESS | Optional (5 events, all covered) | NO | All setters emit events. Full coverage confirmed in setter_list.md/emit_list.md. |
| TEMPORAL_PARAMETER_STALENESS | TEMPORAL flag (deadline) | NO | Deadline is per-deal and immutable after deposit. No staleness concern - it's a fixed point in time, not a duration or rate. |
| ECONOMIC_DESIGN_AUDIT | No MONETARY_PARAMETER flag | NO | Fee structure is simple (feeBps/10000). No complex economic model. |
| CENTRALIZATION_RISK | < 3 privileged roles | NO | No global admin. Arbiter/operator are per-deal, set by depositor. |
| SHARE_ALLOCATION_FAIRNESS | No SHARE_ALLOCATION flag | NO | No share/allocation mechanism. |
| FLASH_LOAN_INTERACTION | No FLASH_LOAN flag | NO | No flash loan interaction. |
| ORACLE_ANALYSIS | No ORACLE flag | NO | No oracle dependency. |
| ZERO_STATE_RETURN | No vault/first-depositor pattern | NO | Not a vault. |
| STAKING_RECEIPT_TOKENS | No receipt tokens | NO | No staking or receipt tokens. |
| MIGRATION_ANALYSIS | No MIGRATION flag | NO | No migration logic. |
| STORAGE_LAYOUT_SAFETY | No proxy/upgradeable | NO | Not upgradeable. |
| CROSS_CHAIN_TIMING | No CROSS_CHAIN flag | NO | No cross-chain interaction. |
| CROSS_CHAIN_MESSAGE_INTEGRITY | No CROSS_CHAIN_MSG flag | NO | No cross-chain messaging. |

### Niche Agents

| Niche Agent | Trigger | Required? | Reason |
|-------------|---------|-----------|--------|
| EVENT_COMPLETENESS | MISSING_EVENT flag | **NO** | All state-modifying functions emit events (confirmed in setter_list.md). No silent setters. |
| SIGNATURE_VERIFICATION_AUDIT | HAS_SIGNATURES flag | **NO** | No signature verification in contract. |
| SEMANTIC_CONSISTENCY_AUDIT | HAS_MULTI_CONTRACT flag | **NO** | Single contract in scope. |
| SPEC_COMPLIANCE_AUDIT | HAS_DOCS flag | **NO** | No specification documents detected. |
| SEMANTIC_GAP_INVESTIGATOR | sync_gaps/accumulation/conditional flags | **TBD** | Depends on Phase 4a.5 semantic invariant results. |

### Injectable Skills

| Injectable Skill | Protocol Type Trigger | Required? | Reason |
|-----------------|----------------------|-----------|--------|
| VAULT_ACCOUNTING | vault | **NO** | Not a vault protocol. |
| ACCOUNT_ABSTRACTION_SECURITY | account_abstraction | **NO** | No AA patterns. |
| NFT_PROTOCOL_SECURITY | nft | **NO** | No NFT logic. |
| GOVERNANCE_ATTACK_VECTORS | governance | **NO** | No governance. |
| OUTCOME_DETERMINISM | outcome_determinism | **NO** | Score outcome is determined by arbiter (external input), not on-chain computation. |
| LENDING_PROTOCOL_SECURITY | lending | **NO** | Not a lending protocol. |
| DEX_INTEGRATION_SECURITY | dex_integration | **NO** | No DEX integration. |

### Manifest Summary

- **Total Required Templates (breadth)**: 3 (SEMI_TRUSTED_ROLES, TOKEN_FLOW_TRACING, EXTERNAL_PRECONDITION_AUDIT)
- **Total Required Templates (always-on)**: 2 (VERIFICATION_PROTOCOL, FORK_ANCESTRY)
- **Total Required Niche Agents**: 0
- **Total Required Injectable Skills**: 0
- **HARD GATE**: Orchestrator MUST spawn agent for each REQUIRED template. Minimum 2 breadth agents covering the 3 required templates.

### Recommended Breadth Agent Configuration

Given the small codebase (170 lines, single contract), 2 breadth agents are optimal:

| Agent | Templates | Focus |
|-------|-----------|-------|
| Breadth 1 | SEMI_TRUSTED_ROLES + EXTERNAL_PRECONDITION_AUDIT | Role trust analysis (arbiter, operator), external token interactions, reentrancy |
| Breadth 2 | TOKEN_FLOW_TRACING | Token flow in/out, internal accounting vs actual balance, fee-on-transfer, CEI pattern, solvency |
