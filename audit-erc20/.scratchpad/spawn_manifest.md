# Spawn Manifest

| Template | Required? | Agent ID | Focus Area | Status |
|----------|-----------|----------|------------|--------|
| SEMI_TRUSTED_ROLES | YES | Agent 1 | Roles + External | QUEUED |
| EXTERNAL_PRECONDITION_AUDIT | YES | Agent 1 (merged M5) | Roles + External | QUEUED |
| TOKEN_FLOW_TRACING | YES | Agent 2 | Token Flow | QUEUED |
| VERIFICATION_PROTOCOL | YES | Phase 5 | Verification | DEFERRED |
| FORK_ANCESTRY | YES | Recon | Already handled | DONE |

**Gate Check**: All REQUIRED templates have agents? YES

## Agent Configuration
- **Complexity**: Simple (<2000 lines)
- **Agent Count**: 2 breadth agents
- **Merge**: SEMI_TRUSTED_ROLES + EXTERNAL_PRECONDITION_AUDIT → Agent 1 (M5 hierarchy)
- **Depth floor**: 12 + max(0, 4-2) = 14
