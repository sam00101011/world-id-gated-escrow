# Depth Token Flow Findings

## Skill Execution: TOKEN_FLOW_TRACING

| Section | Required | Completed | Notes |
|---------|----------|-----------|-------|
| 1. Token Entry Points | YES | Done | Single entry: deposit() L103 transferFrom |
| 2. Token State Tracking | YES | Done | balances mapping; no balanceOf(this) usage |
| 3. Token Exit Points | YES | Done | Single exit: withdraw() L161 transfer |
| 4. Token Type Separation | IF multi-token | N/A | Single token (paymentToken immutable) |
| 5. Unsolicited Transfer Analysis | YES | Done | See FI-7 breadth coverage |
| 5b. Unsolicited Transfer Matrix | YES | Done | See matrix below |
| 6. Token Flow Checklist | YES | Done | See checklist below |
| 7. Cross-Token Interactions | IF multi-token | N/A | Single token |
| 8. External Call Return Type | YES | Done | See Section 8 output |
| 9. Transfer Side Effects | YES | Done | See Section 9 output |
| 9d. Side Effect Token Type | YES | Done | Single token, no type confusion |

### 5b. Unsolicited Transfer Matrix

| Token Type | Can Transfer To Protocol? | Changes Protocol Accounting? | Blocks Operations? | Triggers Side Effects? |
|------------|--------------------------|-----------------------------|--------------------|----------------------|
| paymentToken (ERC20) | YES (direct transfer) | NO (balances mapping not updated) | NO | NO (standard ERC20) |
| Any other ERC20 | YES (direct transfer) | NO | NO | NO |
| Native ETH | NO (no receive/fallback) | N/A | N/A | N/A |

### 6. Token Flow Checklist

| Token | Entry Points | Exit Points | Tracking Var | balanceOf(this) Used? | Unsolicited Possible? |
|-------|--------------|-------------|--------------|----------------------|----------------------|
| paymentToken | deposit() L103 transferFrom | withdraw() L161 transfer | balances mapping (per-address) | NO | YES |

### 8. External Call Return Type Verification

| External Call | Expected Return | Verified Production Return | Match? |
|--------------|-----------------|---------------------------|--------|
| paymentToken.transferFrom() L103 | bool (true) | UNVERIFIED (depends on deployed token) | ? (USDT returns void - FI-4) |
| paymentToken.transfer() L161 | bool (true) | UNVERIFIED (depends on deployed token) | ? (USDT returns void - FI-4) |

### 9. Transfer Side Effects Analysis

| Token | On Transfer Side Effect | Verified? | Assumed Impact |
|-------|------------------------|-----------|----------------|
| paymentToken (standard ERC20) | None | YES (standard) | No impact |
| paymentToken (ERC777) | tokensReceived/tokensToSend hooks | NO (depends on token) | Re-entry into deposit() - see DEPTH-TF-1 |
| paymentToken (FoT) | Fee deducted in transit | NO (depends on token) | Accounting insolvency - see DEPTH-TF-2 |
| paymentToken (rebasing) | Balance change without transfer | NO (depends on token) | Drift - see DEPTH-TF-3 |
| paymentToken (blacklistable) | Transfer revert | NO (depends on token) | Fund lock - see DEPTH-TF-4 |

**Adversarial Default Applied**: ERC777 hooks, FoT fees, rebasing, blacklisting all assumed possible since paymentToken is immutable and its properties are not validated at construction.

---

## CALLBACK SELECTIVE REVERT ANALYSIS

### External execution transfers enumerated:

| # | Location | Call | Callback Mechanism | Selective Revert Risk |
|---|----------|------|-------------------|----------------------|
| 1 | L103 | paymentToken.transferFrom(msg.sender, address(this), amount) | ERC777: tokensToSend on sender, tokensReceived on recipient | YES - sender callback can revert |
| 2 | L161 | paymentToken.transfer(msg.sender, amount) | ERC777: tokensReceived on recipient | NO - msg.sender is the withdrawer; reverting harms only themselves |

**L103 analysis**: If paymentToken is ERC777, the `tokensToSend` hook fires on the sender BEFORE tokens move. The sender controls this callback. However, the sender IS the depositor calling deposit() - they are sending their own tokens. Selective revert here only harms the depositor themselves (they can choose not to deposit). The `tokensReceived` hook fires on the contract (recipient). The contract does not implement IERC777Recipient. Per ERC777 spec, if the recipient is a contract not registered in ERC1820 as a token recipient, the transfer REVERTS. This means ERC777 tokens would make deposit() always revert unless the contract registers itself - this is a DoS, not an exploitation vector.

However, the reentrancy concern in FI-1 is about a MALICIOUS TOKEN (not a legitimate ERC777), where `transferFrom` itself calls back into the contract. This is a different vector - see DEPTH-TF-1.

**L161 analysis**: The recipient is msg.sender (the withdrawer). Any callback revert only harms the withdrawer. No selective revert exploitation possible.

---

## PART 1: GAP-TARGETED DEEP ANALYSIS

---

## Finding [DEPTH-TF-1]: Reentrancy in deposit() - Refined Analysis of ERC777 and Malicious Token Vectors

**Verdict**: CONFIRMED (for malicious/hookable tokens); REFINED from FI-1
**Step Execution**: Done1,2,3,5,6,8,9 | N/A4,7 (single token)
**Rules Applied**: [R4:Done(adversarial default for unknown token behavior), R5:N/A(no N-entity), R6:N/A(no role), R8:N/A(single-step), R10:Done, R11:Done(external token hooks)]
**Depth Evidence**: [TRACE:deposit() L103 transferFrom callback -> re-enter deposit() -> DealExists check reads d.amount=0 -> passes -> second transferFrom -> state overwritten], [BOUNDARY:amount=type(uint96).max -> two pulls of max amount], [VARIATION:token=standard ERC20 vs token=hookable -> standard has no callback, hookable enables re-entry]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L100-L113
**Description**: The `deposit()` function performs an external call (`transferFrom` at L103) before writing deal state (L106-L112). If the payment token has transfer hooks (ERC777 `tokensToSend` on the sender, or a custom malicious token's `transferFrom` that calls back), the attacker can re-enter `deposit()` with the same `(msg.sender, id)`.

During re-entry, the `DealExists` guard at L101 checks `d.amount != 0 || d.settled`. Since `d.amount` has not yet been written (still 0 from default) and `d.settled` is false, the guard passes. The second `deposit()` call pulls tokens again via `transferFrom` and writes deal state. When the first call resumes, it overwrites the deal state with the first call's parameters at L106-L112, but the second `transferFrom` already succeeded - the contract now holds tokens from both pulls but the deal only records one amount.

**Concrete exploitation trace**:
1. Attacker deploys a malicious ERC20 token or uses an ERC777 token as paymentToken
2. Attacker calls `deposit(id, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount=1000)`
3. At L103, `transferFrom` triggers callback to attacker
4. Attacker re-enters `deposit(id, beneficiary2, arbiter2, operator2, threshold2, deadline2, feeBps2, amount=1000)` with same `(msg.sender, id)`
5. L101: `d.amount` is still 0, `d.settled` is false -> passes
6. L103: Second `transferFrom` pulls 1000 tokens (total: 2000 pulled)
7. L106-L112: Deal state written with second call's parameters (amount=1000)
8. Second call returns. First call resumes at L106.
9. L106-L112: Deal state OVERWRITTEN with first call's parameters (amount=1000)
10. Final state: deal records amount=1000, but contract holds 2000 tokens
11. The extra 1000 tokens are permanently trapped (no balances entry, no deal entry)

**Impact**: The attacker loses the extra tokens (they are trapped in the contract). This is a self-griefing vector, not a profit-making exploit. However, if the attacker is also the beneficiary or can manipulate the arbiter, they could potentially create a scenario where deal parameters from one call are more favorable than another. The primary impact is **trapped tokens** (1x the deal amount per re-entry) with no recovery mechanism.

Critically: the attacker does NOT gain extra tokens. The deal records `amount` from the last write (first call's resumption at L109), so when scored/refunded, only that amount is credited to balances. The excess tokens from the second pull become permanently orphaned.

**Precondition**: paymentToken must be a hookable/malicious token that triggers callbacks during transferFrom.

**Evidence**: [CODE] - L103 external call before L109 state write; [CODE] - L101 DealExists guard reads unwritten d.amount

### Postcondition Analysis
**Postconditions Created**: Trapped tokens in contract with no accounting entry; deal state may reflect parameters from either call
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: No one profits directly; attacker loses tokens; trapped tokens benefit no one (no sweep function per FI-7)

---

## Finding [DEPTH-TF-2]: Fee-on-Transfer Insolvency - Quantified Withdrawal Failure Path

**Verdict**: CONFIRMED (deepening FI-2)
**Step Execution**: Done1,2,3,5,6,8,9 | N/A4,7
**Rules Applied**: [R4:Done, R5:Done(N-deal cumulative analysis), R10:Done(worst-state with max deals), R11:Done(FoT is external token behavior)]
**Depth Evidence**: [BOUNDARY:feeBps=5000(max) with 2% FoT fee -> fee=490 credited to operator but only 480 tokens received for that portion], [VARIATION:N deals from 1 to 100 -> deficit grows linearly at 2% of deal amount per deal], [TRACE:100 deals of 1000 tokens each at 2% FoT -> 100000 recorded in balances, 98000 actual tokens -> last ~2000 tokens of withdrawals revert at L161-L162]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103, L109, L126-L137, L157-L162
**Description**: When the paymentToken is a fee-on-transfer (FoT) token, `deposit()` at L103 calls `transferFrom(msg.sender, address(this), amount)`. The FoT token deducts a fee in transit, so the contract receives `amount - fot_fee`. However, L109 records `d.amount = amount` (the full requested amount, not the actual received amount).

**Quantified insolvency scenario with real constants**:

| Parameter | Value |
|-----------|-------|
| FoT fee | 2% (e.g., PAXG-like) |
| Deal amount | 1000 tokens |
| Number of deals | 100 |
| feeBps | 0 (simplest case) |

Per deal: recorded = 1000, received = 980. Cumulative after 100 deals:
- `sum(balances[all])` after all scored/refunded = 100,000 tokens
- `paymentToken.balanceOf(address(this))` = 98,000 tokens
- **Deficit** = 2,000 tokens (2% * total deposits)

The first 98 users who call `withdraw()` succeed. The last 2 users (holding 1000 tokens each in balances) will have their `transfer()` at L161 revert because the contract does not hold sufficient tokens. This is a **first-come-first-served insolvency** where late withdrawers permanently lose funds.

**Worst case** (feeBps=5000, 50% fee to operator): The fee calculation at L129 uses `total * feeBps / 10_000` where `total = d.amount` (the inflated value). The beneficiary receives `total - fee` and operator receives `fee`. Both are computed from the inflated `d.amount`, so the total credited to balances always equals `d.amount` regardless of fee split. The deficit is always `fot_rate * deposit_amount` per deal.

With a 5% FoT token and 1000 deals of 10,000 tokens each:
- Recorded: 10,000,000 tokens in balances
- Actual: 9,500,000 tokens held
- Deficit: 500,000 tokens
- Last 50 users (of ~1000) cannot withdraw

**Impact**: Permanent fund loss for late withdrawers. The deficit grows linearly with each deposit and is irrecoverable. No admin rescue mechanism exists.

**Evidence**: [CODE] - L109 records `amount` not actual received; [CODE] - L126 uses `d.amount` for settlement math; [CODE] - L161 transfers from actual balance which is less than recorded

### Postcondition Analysis
**Postconditions Created**: Growing insolvency gap between sum(balances) and actual token holdings; late withdrawers face permanent fund lock
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: Early withdrawers get full amount; late withdrawers absorb all losses

---

## Finding [DEPTH-TF-3]: Rebasing Token Desynchronization - Traced Balance Drift

**Verdict**: PARTIAL (deepening FI-5, confirming with traced scenarios)
**Step Execution**: Done1,2,3,5,6 | N/A4,7
**Rules Applied**: [R4:Done(adversarial default - negative rebase), R10:Done(worst-state), R11:Done(rebasing is external token behavior)]
**Depth Evidence**: [TRACE:negative rebase 10% with 10000 recorded -> actual 9000 -> last 1000 tokens of withdrawals revert], [VARIATION:positive rebase -> surplus trapped forever vs negative rebase -> insolvency identical to FoT], [BOUNDARY:rebase to 0 (extreme) -> all withdrawals revert, all funds lost]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L109, L126, L150-L151, L157-L162
**Description**: Deal amounts are stored as fixed `uint96` snapshots at L109. If paymentToken is a rebasing token (e.g., stETH in unwrapped form, AMPL), the actual token balance changes over time without any protocol interaction.

**Negative rebase trace** (e.g., AMPL contraction):
1. 10 deals deposited, each 1000 tokens. `sum(balances) potential = 10,000`
2. AMPL contracts 10%. `paymentToken.balanceOf(address(this))` drops from 10,000 to 9,000
3. All deals score/refund: `sum(balances[all]) = 10,000`
4. First 9 users withdraw 1000 each (9000 total). Balance = 0.
5. Last user calls withdraw(). L161: `transfer(msg.sender, 1000)` reverts - contract holds 0 tokens.
6. User's 1000 tokens in `balances` are permanently unclaimable.

**Positive rebase trace** (e.g., AMPL expansion):
1. Same 10 deals, 10,000 recorded
2. AMPL expands 10%. Actual balance becomes 11,000
3. All deals settle, all users withdraw: 10,000 tokens leave
4. 1,000 tokens remain in contract with no accounting entry - permanently trapped (no sweep per FI-7)

**Impact**: Negative rebase causes insolvency (same pattern as FoT but time-based rather than per-transfer). Positive rebase traps surplus. Both are proportional to rebase magnitude. This is Low severity because rebasing tokens are niche and deployers can avoid them.

**Evidence**: [CODE] - L109 stores fixed snapshot; [CODE] - no mechanism to update amounts post-deposit

### Precondition Analysis
**Missing Precondition**: paymentToken must be a rebasing token
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard ERC20 tokens do not rebase; deployer chooses the token

---

## Finding [DEPTH-TF-4]: Blacklistable Token Fund Lock - All Exit Paths Analyzed

**Verdict**: CONFIRMED (deepening FI-3)
**Step Execution**: Done1,2,3,5,6,8,9 | N/A4,7
**Rules Applied**: [R4:Done(adversarial default on blacklist), R10:Done(worst-state: contract itself blacklisted), R11:Done(external token behavior), R13:Done(blacklisting is not "by design" for this protocol)]
**Depth Evidence**: [TRACE:withdraw() L161 transfer to blacklisted msg.sender -> revert at token level -> TokenTransferFailed at L162 -> balance already zeroed at L160 -> WAIT: revert unwinds L160 too -> balance preserved but permanently unwithdrawable], [TRACE:contract address blacklisted -> ALL transfers to/from contract revert -> ALL withdrawals fail -> ALL deposits fail -> complete protocol freeze], [BOUNDARY:single user blacklisted vs contract blacklisted -> single user loses their balance vs all users lose all balances]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L157-L163
**Description**: The `withdraw()` function at L157-L163 is the sole token exit path. It transfers tokens only to `msg.sender` (L161). There is no `withdrawTo(address recipient)` alternative, no admin rescue function, and no emergency withdrawal mechanism.

**Exit path enumeration**:
1. `withdraw()` L161: `paymentToken.transfer(msg.sender, amount)` - ONLY exit path
2. No `withdrawTo()`, no `emergencyWithdraw()`, no `rescue()`, no `sweep()`
3. No admin override, no governance, no timelock escape

**Blacklist scenarios**:

*Scenario A: User blacklisted after deal settlement*
1. Deal scored, `balances[user] = 1000`
2. Token issuer blacklists user's address
3. User calls `withdraw()`. L160: `balances[msg.sender] = 0`. L161: `transfer(msg.sender, 1000)` reverts (blacklisted).
4. Entire transaction reverts (Solidity 0.8.x), so L160 assignment is unwound. `balances[msg.sender]` remains 1000.
5. User can retry indefinitely but will always revert. Funds are permanently locked.

*Scenario B: Contract address blacklisted*
1. Token issuer blacklists `address(this)` (the contract)
2. ALL `transfer()` and `transferFrom()` calls involving the contract revert
3. No deposits possible (L103 reverts), no withdrawals possible (L161 reverts)
4. ALL existing balances are permanently frozen. Complete protocol freeze.

*Scenario C: Beneficiary or operator blacklisted before settlement*
1. Deal exists with blacklisted beneficiary. Arbiter scores >= threshold.
2. `score()` at L131 credits `balances[d.beneficiary]`. This succeeds (no transfer).
3. Beneficiary calls `withdraw()`. Reverts per Scenario A. Funds locked.
4. The depositor cannot intervene - the deal is already settled.

**Impact**: Permanent fund lock for blacklisted addresses. In Scenario B, ALL protocol users lose ALL funds simultaneously. No mitigation path exists within the contract. Affected tokens include USDC, USDT, and any token with admin-controlled blacklisting.

**Evidence**: [CODE] - L161 only transfers to msg.sender; [CODE] - no alternative withdrawal path in entire contract

### Postcondition Analysis
**Postconditions Created**: Permanent fund lock; balance entries exist but are unclaimable
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: No one (funds are locked, not stolen)

---

## Finding [DEPTH-TF-5]: Withdraw Pattern - State Zeroed Before Transfer is Safe Under Revert Semantics

**Verdict**: REFUTED (no vulnerability)
**Step Execution**: Done3
**Rules Applied**: [R10:N/A]
**Depth Evidence**: [TRACE:withdraw() L160 zeros balance -> L161 transfer reverts -> entire tx reverts -> L160 unwound -> balance preserved], [TRACE:withdraw() L160 zeros balance -> L161 transfer succeeds -> L162 check passes -> emission -> done correctly]
**Severity**: N/A
**Location**: ThresholdGatedDrainERC20.sol:L157-L163
**Description**: Initial concern: `withdraw()` zeros `balances[msg.sender]` at L160 before the external `transfer()` call at L161. If transfer reverts, could the balance be lost?

Analysis: In Solidity 0.8.x, if `transfer()` at L161 reverts, or if the `!ok` check at L162 triggers a revert, the ENTIRE transaction is reverted atomically. The state change at L160 is unwound. The user's balance is preserved. This is the correct Checks-Effects-Interactions (CEI) pattern and is safe.

Additionally, even if the token has a callback (ERC777 `tokensReceived` on the recipient), the recipient IS `msg.sender`. Re-entering `withdraw()` during the callback would find `balances[msg.sender] = 0` (already zeroed at L160), causing the `NoBalance` revert at L159. This means the CEI pattern also protects against reentrancy on the withdrawal path.

**No vulnerability exists.** The pattern is correct for both normal execution and reentrancy scenarios.

---

## Finding [DEPTH-TF-6]: Cumulative Balance Accounting Maintains Conservation Invariant

**Verdict**: REFUTED (no vulnerability)
**Step Execution**: Done2,3
**Rules Applied**: [R14:Done(checked constraint coherence)]
**Depth Evidence**: [TRACE:score() pass-branch: beneficiaryAmount + fee = total = d.amount -> conservation holds], [TRACE:score() fail-branch: depositor gets total = d.amount -> conservation holds], [BOUNDARY:feeBps=0 -> fee=0, beneficiaryAmount=total; feeBps=5000 -> fee=total/2, beneficiaryAmount=total/2; all sum to total]
**Severity**: N/A
**Location**: ThresholdGatedDrainERC20.sol:L126-L139
**Description**: Verified that the fee split in `score()` maintains conservation:
- L129: `fee = total * feeBps / 10_000` (integer division, truncates down)
- L130: `beneficiaryAmount = total - fee`
- Sum: `beneficiaryAmount + fee = (total - fee) + fee = total = d.amount`

At feeBps=5000 (max), amount=1: `fee = 1 * 5000 / 10000 = 0`, `beneficiaryAmount = 1 - 0 = 1`. Beneficiary gets all. No rounding loss.
At feeBps=5000, amount=3: `fee = 3 * 5000 / 10000 = 1`, `beneficiaryAmount = 3 - 1 = 2`. Sum = 3. Correct.
At feeBps=1 (min non-zero), amount=9999: `fee = 9999 * 1 / 10000 = 0`, `beneficiaryAmount = 9999`. No fee collected despite non-zero feeBps. This is FI-9 (informational, already known).

The `balances` mapping uses `uint256` which cannot overflow for any realistic number of deals (uint96 max = ~7.9e28, even billions of deals would not overflow uint256). No accounting vulnerability found.

---

## Finding [DEPTH-TF-7]: Withdraw() Allows Balance Accumulation From Multiple Deals Before Single Withdrawal

**Verdict**: CONFIRMED (NEW finding)
**Step Execution**: Done1,2,3,5 | N/A4,7
**Rules Applied**: [R5:Done(N-deal cumulative), R10:Done, R11:N/A]
**Depth Evidence**: [TRACE:user is beneficiary in 100 deals -> score() credits balances[user] 100 times -> user calls withdraw() once -> single transfer of cumulative amount], [BOUNDARY:100 deals of uint96.max each -> balances[user] = 100 * 79228162514264337593543950335 = 7.9e30 -> fits in uint256 -> single transfer of ~7.9e30 tokens]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L157-L163
**Description**: The `withdraw()` function transfers the entire accumulated balance in a single call. Users who are beneficiaries or depositors in multiple deals accumulate balances that can only be withdrawn all-at-once (no partial withdrawal). This is a design observation, not a vulnerability.

The `balances` mapping is `uint256`, so overflow from accumulated `uint96` amounts is impossible (would require ~5.8e48 deals to overflow, which is infeasible).

However, this all-or-nothing withdrawal pattern means:
1. A user cannot withdraw partial amounts (may be inconvenient for large balances)
2. If the accumulated amount exceeds the contract's actual token holdings (due to FoT insolvency per DEPTH-TF-2), the entire withdrawal fails even if a partial amount would succeed

This is purely informational and by design.

---

## PART 2: COMBINATION DISCOVERY

### Chain Analysis: FI-2 (FoT insolvency) + FI-3 (Blacklist lock)

Can these combine? FI-2 creates a state where `sum(balances) > actual token holdings`. FI-3 creates a state where blacklisted users cannot withdraw. If a blacklisted user has a balance, their locked balance REDUCES the deficit for other users (since fewer users compete for the insufficient tokens). These do not combine into a worse attack - they actually partially offset each other.

### Chain Analysis: FI-1 (Reentrancy) + FI-7 (No sweep)

FI-1's postcondition is trapped tokens from the double-pull. FI-7 confirms no recovery mechanism. Combined: tokens trapped via reentrancy are permanently lost. This does not create a NEW attack path - it confirms the terminal impact of FI-1. Already noted in breadth findings.

### Chain Analysis: FI-2 (FoT insolvency) + All-or-nothing withdrawal (DEPTH-TF-7)

FI-2 creates insolvency. DEPTH-TF-7 notes withdrawal is all-or-nothing. Combined: a user with a large accumulated balance from many deals cannot do partial withdrawal to recover whatever the contract CAN pay. They must claim the full amount or nothing. If the contract is insolvent by even 1 wei less than their total balance, their ENTIRE balance is locked. This slightly worsens FI-2's impact but does not change severity (already Medium).

### No new chains discovered that upgrade severity.

---

## PART 3: SECOND OPINION ON REFUTED

| Finding | Original | Second Opinion | Result |
|---------|----------|----------------|--------|
| AC-7 (operator deregistration vulnerability) | REFUTED | Agree REFUTED. score() at L131-L133 credits balances[d.operator] unconditionally. Deregistration only affects future deposit() calls at L97. No enabler makes this exploitable. | REFUTED confirmed |

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| DEPTH-TF-1 | L100-L113 | transferFrom at L103 before state write at L106-L112 enables re-entrant deposit with same deal ID, causing double token pull with single accounting entry | CONFIRMED | Medium | EXTERNAL (hookable/malicious token) | BALANCE (trapped tokens), STATE (overwritten deal) |
| DEPTH-TF-2 | L103, L109, L126-L137, L157-L162 | d.amount records requested amount not actual received; FoT tokens create growing insolvency; last withdrawers lose funds | CONFIRMED | Medium | EXTERNAL (FoT token) | BALANCE (insolvency), STATE (inflated ledger) |
| DEPTH-TF-3 | L109, L126, L150-L151, L157-L162 | Fixed uint96 snapshots ignore rebases; negative rebase causes insolvency, positive rebase traps surplus | PARTIAL | Low | EXTERNAL (rebasing token) | BALANCE (insolvency or trapped surplus) |
| DEPTH-TF-4 | L157-L163 | withdraw() transfers only to msg.sender; no alternative recipient, no admin rescue, no emergency path; blacklisted address = permanent fund lock | CONFIRMED | Medium | EXTERNAL (blacklistable token) | BALANCE (permanent lock), STATE (unclaimable balance entry) |
| DEPTH-TF-5 | L157-L163 | CEI pattern in withdraw() is correct; revert unwinds state; reentrancy blocked by prior zeroing | REFUTED | N/A | N/A | N/A |
| DEPTH-TF-6 | L126-L139 | Fee split conservation verified: beneficiaryAmount + fee = total for all feeBps values | REFUTED | N/A | N/A | N/A |
| DEPTH-TF-7 | L157-L163 | All-or-nothing withdrawal of accumulated balance; no partial withdrawal | CONFIRMED | Informational | N/A | N/A |
