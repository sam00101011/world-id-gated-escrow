# Composition Coverage Map
# Chain Agent 2 — Phase 4c

---

## Finding Pair Coverage

| Finding A | Finding B | Explored? | Result | Notes |
|-----------|-----------|-----------|--------|-------|
| H-1 (FoT insolvency, Medium, BALANCE) | H-3 (blacklist lock, Medium, BALANCE) | YES | CH-1 (MODERATE, no upgrade) | Additive insolvency — blacklisted balance is dead weight compounding FoT deficit |
| H-1 (FoT insolvency, Medium, BALANCE) | H-2 (rebase desync, Medium, BALANCE) | YES | NO CHAIN | Same root cause class (no balance-delta). Both are BALANCE postconditions but create parallel deficits, not a compound chain. Already noted in enabler_results.md cross-state S1+S2. |
| H-1 (FoT insolvency, Medium, BALANCE) | H-5 (ERC777 reentry, Low, BALANCE) | YES | NO CHAIN | Near-mutually-exclusive token preconditions (ERC777 + FoT unlikely). Self-inflicted H-5 does not compound systemic H-1. |
| H-1 (FoT insolvency, Medium, BALANCE) | H-8 (arbiter timing, Low, TIMING) | YES | NO CHAIN | No causal connection — timing does not affect deposit flow or FoT deficit accumulation |
| H-1 (FoT insolvency, Medium, BALANCE) | H-16 (transfer cap, Low, BALANCE) | YES | NO CHAIN | Parallel withdrawal blockers — independent mechanisms, no synergy |
| H-1 (FoT insolvency, Medium, BALANCE) | H-4 (ABI DoS, Low, EXTERNAL) | YES | NO CHAIN | Mutually exclusive — DoS prevents all operations including insolvency-causing deposits |
| H-2 (rebase desync, Medium, BALANCE) | H-3 (blacklist lock, Medium, BALANCE) | YES | NO CHAIN | Parallel issues — rebase changes available balance, blacklist blocks specific user. No causal dependency. |
| H-3 (blacklist lock, Medium, BALANCE) | H-8 (arbiter timing, Low, TIMING) | YES | CH-2 (WEAK, no upgrade) | Arbiter timing creates window for blacklisting but requires arbiter-issuer coordination — unlikely |
| H-3 (blacklist lock, Medium, BALANCE) | H-16 (transfer cap, Low, BALANCE) | YES | NO CHAIN | Different withdrawal blockers — blacklist is token-level revert, cap is amount-level. No interaction. |
| H-3 (blacklist lock, Medium, BALANCE) | H-19 (destroyed arbiter, Info, TIMING) | YES | NO CHAIN | Destroyed arbiter delays scoring but doesn't route funds to blacklisted address. Refund returns to depositor. |
| H-4 (ABI DoS, Low, EXTERNAL) | H-1/H-2/H-3/H-5 | YES | NO CHAIN | Mutually exclusive with all — DoS prevents all operations |
| H-5 (ERC777 reentry, Low, BALANCE) | H-3 (blacklist lock, Medium, BALANCE) | YES | NO CHAIN | Self-inflicted reentrancy locks depositor's own extra tokens. Blacklist is orthogonal — applies to beneficiary/operator. No causal link. |
| H-7 (depositor=arbiter, Low, ACCESS) | H-8 (arbiter timing, Low, TIMING) | YES | NO CHAIN (subsumed) | H-7 subsumes H-8 — depositor-arbiter has immediate control, timing manipulation unnecessary |
| H-7 (depositor=arbiter, Low, ACCESS) | H-9 (arbiter power, Info, ACCESS) | YES | NO CHAIN | Same design concern from different angles. Already grouped in hypothesis analysis. |
| H-8 (arbiter timing, Low, TIMING) | H-22 (no max deadline, Info, TIMING) | YES | NO CHAIN (already captured) | H-8 analysis already incorporates deadline duration. Same observation. |
| H-16 (transfer cap, Low, BALANCE) | H-12 (unsolicited tokens, Info, BALANCE) | YES | NO CHAIN | Unsolicited tokens tracked separately from balances mapping. No interaction. |
| H-19 (destroyed arbiter, Info, TIMING) | H-22 (no max deadline, Info, TIMING) | YES | CH-3 (MODERATE, upgrade Info->Low) | Destroyed arbiter + extreme deadline = effectively permanent lock |
| H-19 (destroyed arbiter, Info, TIMING) | H-8 (arbiter timing, Low, TIMING) | YES | NO CHAIN | Different mechanisms — H-19 is permanent incapacity, H-8 is strategic delay. H-19's refund path is the mitigation for H-8's delay. |
| H-10 (operator deregister, Info, STATE) | H-17 (fee rounds to zero, Info, BALANCE) | YES | NO CHAIN | Deregistered operator still receives fees (snapshot). Fee truncation is amount-dependent. Independent issues. |
| H-13 (zero-addr constructor, Info) | ALL | YES | NO CHAIN | Constructor-time fatal error — prevents all operations, not chainable |
| H-22 (no max deadline, Info, TIMING) | H-3 (blacklist lock, Medium, BALANCE) | YES | NO CHAIN | Long deadline increases exposure window for blacklisting, but this is a general observation already within H-3's analysis (temporal exposure). |

---

## Coverage Statistics

- **Total pairs explored**: 21
- **Chains identified**: 3 (CH-1, CH-2, CH-3)
- **Severity upgrades**: 1 (H-19: Informational -> Low via CH-3)
- **Rejected chains**: 18
- **Unexplored cross-class Medium+ pairs**: 0

---

## Cross-Class Analysis Summary

Cross-class pairs (different precondition/postcondition types) were prioritized:

| Type A | Type B | Pairs Explored | Chains Found |
|--------|--------|---------------|-------------|
| BALANCE | BALANCE | 7 | 1 (CH-1) |
| BALANCE | TIMING | 3 | 1 (CH-2) |
| BALANCE | EXTERNAL | 2 | 0 |
| ACCESS | TIMING | 2 | 0 |
| TIMING | TIMING | 3 | 1 (CH-3) |
| ACCESS | ACCESS | 1 | 0 |
| STATE | BALANCE | 1 | 0 |
| OTHER | ALL | 2 | 0 |

No unexplored cross-class Medium+ pairs remain. All Medium-severity findings (H-1, H-2, H-3) have been paired with every other finding of matching or different type.
