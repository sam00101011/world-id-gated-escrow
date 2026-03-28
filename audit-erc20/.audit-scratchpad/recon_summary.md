# Recon Summary

## Build Status
- **Result**: SUCCESS
- **Compiler**: Solidity 0.8.28, EVM cancun, optimizer 200 runs
- **Medusa**: UNAVAILABLE
- **Slither**: UNAVAILABLE (grep fallback used)

## Contracts
- **Count**: 1 contract
- **Total Lines**: 170 lines
- **File**: src/ThresholdGatedDrainERC20.sol

## External Dependencies
- **Count**: 1
- **Name**: IERC20 paymentToken (immutable, set in constructor)
- **Status**: UNVERIFIED (no production address available)

## Detected Patterns
- BALANCE_DEPENDENT (internal ledger tracking)
- SEMI_TRUSTED_ROLE (arbiter, operator)
- OUTCOME_DELAY (deadline-gated scoring/refund)
- FEE_MECHANISM (feeBps-based split)
- THRESHOLD_GATING (score >= threshold routing)
- ERC20_EXTERNAL (transferFrom/transfer calls)

## Recommended Templates
1. SEMI_TRUSTED_ROLES - arbiter/operator role analysis
2. TOKEN_FLOW_TRACING - internal ledger vs actual token balance
3. TEMPORAL_PARAMETER_STALENESS - deadline gating, operator registration at deposit vs score
4. EXTERNAL_PRECONDITION_AUDIT - ERC20 token behavior assumptions
5. ECONOMIC_DESIGN_AUDIT - fee mechanism, threshold economics
6. VERIFICATION_PROTOCOL - always required

## Artifacts Written
- design_context.md, external_production_behavior.md
- build_status.md, function_list.md, call_graph.md, state_variables.md
- modifiers.md, event_definitions.md, external_interfaces.md
- static_analysis.md, test_results.md
- contract_inventory.md, attack_surface.md, detected_patterns.md
- setter_list.md, emit_list.md, constraint_variables.md
- template_recommendations.md, meta_buffer.md

## Key Recon Findings
1. CEI violation in deposit() - state writes after external transferFrom call
2. Fee-on-transfer token accounting mismatch risk
3. Score value uncapped at 100 (accepts 0-255)
4. Operator deregistration after deal creation still routes fees
5. Settled deal slots cannot be reused
