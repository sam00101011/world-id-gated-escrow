# Depth Candidates

## Token Flow Domain
| Finding ID | Title | Severity | Verdict | Depth Reason |
|------------|-------|----------|---------|--------------|
| FI-1 | Reentrancy in deposit() via ERC777/Hookable Tokens | Medium | PARTIAL | PARTIAL — requires ERC777/hookable token. Depth should confirm: (1) ERC777 onTokensReceived fires at receiver address(this) during transferFrom, not just standard transfer; (2) second re-entrant call to deposit() with same (depositor, id) passes DealExists guard since d.amount is still 0 pre-write; (3) net effect is two transferFrom pulls, one d.amount record — confirming token trap |
| FI-2 | Fee-on-Transfer Tokens Cause Accounting Insolvency | Medium | CONFIRMED | CONFIRMED but verify concrete insolvency progression. Depth should trace: deposit(amount=1000, FoT=1%) → contract receives 990 → d.amount = 1000 → score() → balances[beneficiary] += 1000 → withdraw() with only 990 actual → last withdrawer fails |
| FI-3 | Blacklistable ERC20 Tokens Permanently Lock Settled Funds | Medium | CONFIRMED | CONFIRMED. Depth should verify no escape path: no withdrawTo(), no admin rescue, no try/catch in withdraw(). Also verify CEI pattern correctness (balance zeroed at L160 before transfer at L161 — tx rollback on revert restores balance, confirming permanent inaccessibility is the intended behavior but the missing recovery path is the bug) |
| FI-4 | Non-Bool-Returning ERC20 Tokens Cause Permanent Revert | Low | CONFIRMED | Lower priority — straightforward ABI decode issue with USDT-style tokens |
| FI-5 | Rebasing Token Desynchronization | Low | PARTIAL | PARTIAL — rebasing token is external precondition. Low severity confirms depth investment is minimal |
| FI-7 | No Recovery for Unsolicited Token Transfers | Low | CONFIRMED | Straightforward — no sweep function in 170-line contract |

## State Trace Domain
| Finding ID | Title | Severity | Verdict | Depth Reason |
|------------|-------|----------|---------|--------------|
| FI-8 | Deregistered Operator Still Receives Fees | Informational | CONFIRMED | Low priority — non-exploitable informational observation |
| FI-12 | Arbiter and Beneficiary Can Be Same Address | Informational | CONFIRMED | Design observation — no depth required |

## Edge Case Domain
| Finding ID | Title | Severity | Verdict | Depth Reason |
|------------|-------|----------|---------|--------------|
| FI-6 | No Zero-Address Validation on Constructor | Low | CONFIRMED | Deployment-time only — depth not required |
| FI-9 | Fee Truncation to Zero | Informational | CONFIRMED | Math rounding — depth not required |
| FI-13 | Score Value Beyond Threshold Range | Informational | CONFIRMED | Spec gap only — depth not required |
| FI-14 | Deadline Boundary Asymmetry | Informational | CONFIRMED | One-block window — depth not required |

## External/Design Domain
| Finding ID | Title | Severity | Verdict | Depth Reason |
|------------|-------|----------|---------|--------------|
| FI-10 | Arbiter Has Unconstrained Power | Informational | CONFIRMED | Trust model design — no depth required |
| FI-11 | No Early Cancellation | Informational | CONFIRMED | Design limitation — no depth required |

---

## Second Opinion Targets (PARTIAL Findings — MANDATORY Depth)

| Finding ID | Domain | Breadth Reasoning | Potential Enablers |
|------------|--------|-------------------|--------------------|
| FI-1 | Token Flow | CS-1 PARTIAL (token must be ERC777); AC-2 CONFIRMED (for hookable tokens). Key question: does transferFrom on an ERC777 token trigger onTokensReceived on address(this) even though the contract has no IERC777Recipient registration? | Enabler: paymentToken is ERC777 (e.g., deployed with OpenGSN or similar). Note: ERC777 requires ERC1820 registry registration for hooks to fire on contract recipients. If address(this) is NOT registered as IERC777Recipient in the ERC1820 registry, ERC777 spec says transferFrom should REVERT (not silently skip hooks). This could mean the reentrancy path is blocked by ERC777's own registry check. Depth agent should verify this distinction. |
| FI-5 | Token Flow | CS-4 PARTIAL (rebasing token external precondition). Low severity — minimal depth investment warranted. | Enabler: paymentToken is rebasing (stETH raw, AMPL). Low priority given severity. |

---

## Chain-Escalated Findings

None identified. No Low finding postconditions enable distinct Medium+ attack vectors beyond those directly covered by the Low finding itself.

---

## Depth Priority Order (for Phase 4b budget allocation)

1. **FI-1** (Medium, PARTIAL) — Token Flow — highest priority (PARTIAL + Medium)
2. **FI-2** (Medium, CONFIRMED) — Token Flow — second priority (concrete insolvency path)
3. **FI-3** (Medium, CONFIRMED) — Edge Case — third priority (permanent fund lock)
4. **FI-4** (Low, CONFIRMED) — Token Flow — lower priority
5. **FI-5** (Low, PARTIAL) — Token Flow — lower priority
6. **FI-6, FI-7** (Low, CONFIRMED) — minimal depth needed
7. **FI-8 through FI-14** (Informational) — lowest priority

## Skip Depth? NO — Depth is MANDATORY

Checklist:
- [x] PARTIAL findings: 2 (FI-1, FI-5) → MANDATORY depth
- [x] Medium findings: 3 → require verification
- [x] Rule application: no violations blocking depth, but incomplete evidence tags in breadth findings → depth agents must provide [BOUNDARY], [VARIATION], [TRACE] evidence
- [ ] All other skip conditions checked and fail — depth loop MUST proceed
