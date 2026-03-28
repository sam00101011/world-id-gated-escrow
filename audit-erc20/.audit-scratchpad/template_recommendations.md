# Template Recommendations

## BINDING MANIFEST

| Template | Required? | Trigger Evidence |
|----------|-----------|-----------------|
| SEMI_TRUSTED_ROLES | **YES** | Arbiter controls fund routing; operator receives fees. Both are semi-trusted per-deal roles. SEMI_TRUSTED_ROLE flag active. |
| TOKEN_FLOW_TRACING | **YES** | BALANCE_DEPENDENT flag active. Internal ledger (balances mapping) tracks funds; ERC20 transferFrom/transfer at entry/exit. Fee split arithmetic. |
| TEMPORAL_PARAMETER_STALENESS | **YES** | OUTCOME_DELAY flag active. Deadline gates score vs refund. Operator registration status checked at deposit but not at score/settlement. |
| EXTERNAL_PRECONDITION_AUDIT | **YES** | External ERC20 dependency. transferFrom in deposit(), transfer in withdraw(). Token behavior assumptions (return bool, no fee-on-transfer, no rebase). |
| ECONOMIC_DESIGN_AUDIT | **YES** | Fee mechanism (feeBps), threshold-gated payment routing, escrow economics. |
| VERIFICATION_PROTOCOL | **YES** | Always required for verifiers. |
| EVENT_CORRECTNESS | NO | All setters emit events. No silent setters detected. 5/5 coverage. |
| ZERO_STATE_RETURN | NO | No vault/share mechanism. No first-depositor concern. |
| SHARE_ALLOCATION_FAIRNESS | NO | No share/pro-rata allocation. Individual deal accounting only. |
| FLASH_LOAN_INTERACTION | NO | No flash loan patterns detected. |
| ORACLE_ANALYSIS | NO | No oracle dependency detected. |

## Injectable Skills

| Injectable Skill | Required? | Trigger Evidence |
|-----------------|-----------|-----------------|
| VAULT_ACCOUNTING | NO | Not a vault. Individual deal-based escrow. |
| ACCOUNT_ABSTRACTION_SECURITY | NO | No ERC-4337 patterns. |
| NFT_PROTOCOL_SECURITY | NO | No NFT patterns. |
| GOVERNANCE_ATTACK_VECTORS | NO | No governance patterns. |
| OUTCOME_DETERMINISM | NO | No finite-pool selection or RNG. Deadline gating is deterministic. |
| LENDING_PROTOCOL_SECURITY | NO | No lending patterns. |
| DEX_INTEGRATION_SECURITY | NO | No DEX integration patterns. |

## Niche Agents

| Niche Agent | Required? | Trigger Evidence |
|-------------|-----------|-----------------|
| EVENT_COMPLETENESS | NO | All 5 external state-modifying functions emit events. setter_list.md shows 0 silent setters. No MISSING_EVENT flag. |
| SIGNATURE_VERIFICATION_AUDIT | NO | No ecrecover, ECDSA, permit, EIP712, or domainSeparator patterns detected. HAS_SIGNATURES = false. |
| SEMANTIC_CONSISTENCY_AUDIT | NO | Single contract. HAS_MULTI_CONTRACT = false. |
| SPEC_COMPLIANCE_AUDIT | NO | No docs/spec files detected (HAS_DOCS would need to be set by recon TASK 0). |
| SEMANTIC_GAP_INVESTIGATOR | MAYBE | Depends on Phase 4a.5 semantic invariant results. Flag deferred to orchestrator. |

## Summary

- **Required templates**: 6 (SEMI_TRUSTED_ROLES, TOKEN_FLOW_TRACING, TEMPORAL_PARAMETER_STALENESS, EXTERNAL_PRECONDITION_AUDIT, ECONOMIC_DESIGN_AUDIT, VERIFICATION_PROTOCOL)
- **Optional templates**: 0
- **Skipped templates**: 5 (EVENT_CORRECTNESS, ZERO_STATE_RETURN, SHARE_ALLOCATION_FAIRNESS, FLASH_LOAN_INTERACTION, ORACLE_ANALYSIS)
- **Injectable skills**: 0
- **Niche agents**: 0 confirmed, 1 deferred (SEMANTIC_GAP_INVESTIGATOR)
