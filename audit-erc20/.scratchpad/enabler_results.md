# Enabler Enumeration Results (Rule 12)
# Chain Agent 1 — Phase 4c

---

## PHASE 0: ENABLER ENUMERATION

### STEP 0a: Extract Dangerous States

| Finding ID | Dangerous State S | Current Known Path(s) to S | Actor Category |
|------------|-------------------|---------------------------|----------------|
| U-1 (TF-1) | BALANCE: contract insolvency — sum(balances) > actual token balance | Fee-on-transfer token used as paymentToken | EXTERNAL (token property) |
| U-2 (TF-2) | BALANCE: insolvency via negative rebase or locked surplus via positive rebase | Rebasing token used as paymentToken | EXTERNAL (token property) |
| U-3 (TF-4) | BALANCE: permanent fund lock for blocklisted user | Token blocklist applied to beneficiary/operator/depositor after scoring | EXTERNAL (token issuer action) |
| U-4 (TF-3) | EXTERNAL: full DoS — all deposits and withdrawals revert | Non-bool-returning token (USDT) used as paymentToken | EXTERNAL (token ABI incompatibility) |
| U-5 (RE-3) | ACCESS: depositor gains unilateral control over fund routing | Depositor self-assigns as arbiter at deposit time | User action (depositor = UNTRUSTED) |
| U-7 (TF-5) | BALANCE: self-inflicted fund loss via same-id reentry overwrite | ERC777 token as paymentToken + depositor's hook calls deposit(same-id) | EXTERNAL (token type) + User action (self-attack) |
| VS-1/VS-5 | TIMING: arbiter exclusive control at deadline block | block.timestamp == d.deadline — asymmetric > vs <= operators | Natural operation (block timing) |
| BLIND-A4 | BALANCE: permanent fund lock for non-withdrawable contract address | Depositor sets beneficiary/operator to contract that cannot call withdraw() | User action (depositor choice) |

### STEP 0b: Enumerate Missing Paths (5-Actor-Category Tables)

---

#### S1: Contract Insolvency (U-1 — Fee-on-Transfer)

| # | Actor Category | Path to State S1? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker (permissionless) | Attacker cannot choose paymentToken (set at deployment). Cannot force fee-on-transfer behavior on a standard token. | NO | N/A | N/A |
| 2 | Semi-trusted role (within permissions) | Arbiter/operator have no control over token type. | NO | N/A | N/A |
| 3 | Natural operation (normal protocol flow) | If deployer already chose a fee-on-transfer token, every deposit naturally creates deficit. | YES | U-1 (TF-1) | N/A |
| 4 | External event (token upgrade, governance) | A previously standard token upgraded to add transfer fees (e.g., PAXG governance adding fees). Deployer had no warning. | YES | U-1 partially covers this — the finding discusses fee-on-transfer tokens but doesn't explicitly address mid-lifecycle token upgrades. | No new finding — the root cause is the same (no balance-delta accounting). U-1 already recommends `SafeERC20` + balance-delta pattern. |
| 5 | User action sequence | Depositor cannot cause insolvency independently (they are the source of funds). Multiple depositors collectively create compounding deficit if token has fees. | YES | U-1 | N/A |

**Missing paths**: None actionable. Path 4 is a variant of the same root cause.

---

#### S2: Insolvency via Rebasing (U-2)

| # | Actor Category | Path to State S2? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker (permissionless) | Cannot trigger rebase. | NO | N/A | N/A |
| 2 | Semi-trusted role | Arbiter/operator have no rebase control. | NO | N/A | N/A |
| 3 | Natural operation | If token is rebasing (e.g., stETH), rebases happen automatically. | YES | U-2 (TF-2) | N/A |
| 4 | External event | Slashing event on staked asset (e.g., stETH slash) triggers negative rebase. | YES | U-2 covers negative rebase impact. | N/A |
| 5 | User action sequence | Users cannot trigger rebases. | NO | N/A | N/A |

**Missing paths**: None.

---

#### S3: Permanent Fund Lock (Blocklist — U-3)

| # | Actor Category | Path to State S3? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker (permissionless) | Cannot blocklist an address (token issuer power). | NO | N/A | N/A |
| 2 | Semi-trusted role | Arbiter/operator cannot blocklist. | NO | N/A | N/A |
| 3 | Natural operation | If USDC/USDT issuer blocklists a beneficiary/operator after deal creation but before withdrawal. | YES | U-3 (TF-4) | N/A |
| 4 | External event | Regulatory action triggers blocklisting. | YES | U-3 covers this. | N/A |
| 5 | User action sequence | Depositor names a beneficiary who later gets blocklisted. Depositor cannot foresee this. | YES | U-3 | N/A |

**Missing paths**: None.

---

#### S4: Full DoS (Non-Bool Token — U-4)

| # | Actor Category | Path to State S4? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker | Cannot change paymentToken. | NO | N/A | N/A |
| 2 | Semi-trusted role | No control over token type. | NO | N/A | N/A |
| 3 | Natural operation | If deployer sets USDT as paymentToken, DoS is immediate. | YES | U-4 (TF-3) | N/A |
| 4 | External event | Token upgrade that removes bool return. Unlikely but possible. | YES (marginal) | U-4 partially. | N/A |
| 5 | User action sequence | N/A — deployment-time issue. | NO | N/A | N/A |

**Missing paths**: None.

---

#### S5: Depositor Unilateral Control (U-5 — Self-as-Arbiter)

| # | Actor Category | Path to State S5? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker | Cannot modify another user's deal. | NO | N/A | N/A |
| 2 | Semi-trusted role | N/A — depositor is untrusted. | NO | N/A | N/A |
| 3 | Natural operation | Depositor sets arbiter=self at deposit time. | YES | U-5 (RE-3) | N/A |
| 4 | External event | N/A. | NO | N/A | N/A |
| 5 | User action sequence | Same as path 3. | YES | U-5 | N/A |

**Missing paths**: None.

---

#### S6: Self-Inflicted ERC777 Fund Loss (U-7)

| # | Actor Category | Path to State S6? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker | Cannot trigger another user's ERC777 hook. | NO | N/A | N/A |
| 2 | Semi-trusted role | No control. | NO | N/A | N/A |
| 3 | Natural operation | If depositor has misconfigured ERC777 hook on their address. | YES | U-7 (TF-5) | N/A |
| 4 | External event | N/A. | NO | N/A | N/A |
| 5 | User action sequence | Depositor intentionally re-enters deposit with same ID. Self-inflicted. | YES | U-7 | N/A |

**Missing paths**: None.

---

#### S7: Arbiter Exclusive Deadline Window (VS-1/VS-5)

| # | Actor Category | Path to State S7? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker | Cannot manipulate block.timestamp to equal deadline. | NO | N/A | N/A |
| 2 | Semi-trusted role (arbiter) | Arbiter monitors mempool and scores at exactly deadline block. | YES | VS-1, VS-5, BLIND-B4 | N/A |
| 3 | Natural operation | Block timing naturally reaches deadline. | YES | VS-1, VS-5 | N/A |
| 4 | External event | Miner/validator sets block.timestamp (±15s manipulation). | YES (marginal) | Findings_inventory section 12 notes ±15s miner manipulation — LOW RISK. | N/A |
| 5 | User action sequence | Depositor submits refund tx near deadline — if in deadline block, blocked. | YES | VS-5 | N/A |

**Missing paths**: None.

---

#### S8: Non-Withdrawable Address Fund Lock (BLIND-A4)

| # | Actor Category | Path to State S8? | Reachable? | Existing Finding? | If Missing: New Finding |
|---|----------------|-------------------|------------|-------------------|------------------------|
| 1 | External attacker | Cannot change beneficiary/operator after deposit. | NO | N/A | N/A |
| 2 | Semi-trusted role | N/A. | NO | N/A | N/A |
| 3 | Natural operation | If depositor uses a smart contract address as beneficiary that cannot call withdraw(). | YES | BLIND-A4 | N/A |
| 4 | External event | Contract upgrade that removes withdrawal capability. | YES (marginal) | BLIND-A4 covers concept. | N/A |
| 5 | User action sequence | Depositor intentionally or mistakenly uses non-withdrawable contract. | YES | BLIND-A4 | N/A |

**Missing paths**: None.

---

### STEP 0c: Cross-State Interactions

| State S1 | State S2 | Both Reachable Simultaneously? | Combined Attack Path? |
|----------|----------|-------------------------------|----------------------|
| S1 (FoT insolvency) | S2 (rebase insolvency) | YES — if token is both FoT and rebasing (unlikely but possible) | Effects compound additively. Insolvency = fee deficit + rebase deficit. No new attack class — same root cause (no balance-delta accounting). |
| S1 (FoT insolvency) | S3 (blocklist lock) | YES — FoT token with blocklist (e.g., PAXG-like) | Insolvency + specific user lock. FoT reduces total available; blocklist prevents specific user withdrawal. Compounding but not escalating — still Medium impact. |
| S3 (blocklist lock) | S7 (deadline window) | YES — arbiter scores at deadline, routing funds to blocklisted beneficiary | Marginal chain: arbiter waits until deadline block to score PASS, knowing beneficiary is blocklisted. Beneficiary gets credited but cannot withdraw. Impact already captured by U-3 (blocklist lock). The arbiter timing doesn't change the outcome — scoring at any point before deadline has the same effect. |
| S5 (self-as-arbiter) | S7 (deadline window) | YES — depositor-arbiter can time their score at deadline to prevent any competing refund | Redundant: depositor who is also arbiter already has full control — they don't need the deadline window. |

**Cross-state conclusion**: No new attack class discovered. Compound effects are additive within existing severity bands, not multiplicative across them.

---

### Enabler Findings Generated

**Total new enabler findings: 0**

All dangerous precondition states are well-covered by existing findings. No missing actor-category paths produce actionable new findings.
