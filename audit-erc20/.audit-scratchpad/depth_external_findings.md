# DEPTH ANALYSIS: External Dependencies

## PART 1: GAP-TARGETED DEEP ANALYSIS

### Target 1: deposit() L103 - transferFrom Called Before State Writes (Reentrancy)

**Source Finding(s)**: FI-1 (CS-1, AC-2)
**Breadth Claim**: ERC777/hookable tokens allow reentrancy via callback during transferFrom, enabling double-transfer with single accounting entry.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))` L103 | Standard ERC20: none. ERC777: `tokensToSend` hook on sender BEFORE transfer, `tokensReceived` hook on recipient AFTER transfer. ERC-1363: `onTransferReceived` on recipient. | ERC777 sender hook: NOT accounted for. ERC777 receiver hook: NOT accounted for (no IERC777Recipient). ERC-1363: NOT accounted for. |

#### Detailed Reentrancy Trace

**ERC777 Path - tokensToSend hook (sender side)**:

The ERC777 standard calls `tokensToSend` on the SENDER (or sender's registered hook) BEFORE the balance update. This means during the `tokensToSend` callback:
1. The token has NOT yet moved (sender still has full balance)
2. `d.amount` is still 0 (state writes at L106-L112 have not executed)
3. The `DealExists` guard at L101 checks `d.amount != 0 || d.settled` - both are still false/0

[TRACE: deposit(id=X, amount=100) L103 -> ERC777.transferFrom -> tokensToSend callback on msg.sender -> re-enter deposit(id=Y, amount=100) -> L101: d_Y.amount==0, d_Y.settled==false -> PASSES DealExists guard -> L103: second transferFrom pulls another 100 tokens -> state writes for deal Y at L106-L112 -> return to outer deposit -> state writes for deal X at L106-L112 -> RESULT: two deals created, 200 tokens pulled, both correctly accounted]

**Critical realization**: The reentrancy via a DIFFERENT deal ID (id=Y vs id=X) is NOT harmful because:
- Each deal has independent storage slots (keyed by `deals[msg.sender][id]`)
- Each `transferFrom` pulls its own `amount` from the sender
- State writes for each deal are independent

[TRACE: deposit(id=X, amount=100) L103 -> ERC777 callback -> re-enter deposit(id=X, amount=100) -> L101: d.amount is STILL 0 (not written yet) -> PASSES DealExists guard -> L103: second transferFrom pulls another 100 -> state writes d.amount=100 -> return to outer deposit -> state writes d.amount=100 OVERWRITING the first -> RESULT: 200 tokens pulled, only 100 accounted in d.amount]

**This is the actual exploit path**: Same deal ID re-entry. The second `transferFrom` succeeds (sender has approved sufficient tokens), and the outer function's state writes at L106-L112 overwrite the inner function's state writes. Net result: 200 tokens transferred to the contract, but `d.amount` = 100. The extra 100 tokens are permanently trapped (no accounting entry).

[BOUNDARY: amount=type(uint96).max -> second transferFrom would require sender to have 2x max uint96 approved and available; practically limited by sender's token balance and approval]

[VARIATION: ERC777 token vs standard ERC20 -> with standard ERC20 no callback fires, no re-entry possible; with ERC777 the tokensToSend hook fires BEFORE balance update, enabling re-entry while d.amount is still 0]

**Severity Assessment**: The ATTACKER loses funds (they pull double from their own wallet but only get credit for half). This is a self-griefing vector, not a theft vector. The trapped tokens benefit nobody since there is no sweep function. However, the attack could be weaponized if the depositor is a contract that does not realize it double-paid (e.g., an integration contract that auto-deposits).

**Verdict refinement from breadth**: The breadth agents correctly identified the reentrancy pattern. However, the actual impact is SELF-GRIEFING (depositor loses their own excess tokens to the contract), not theft. The beneficiary/operator do not gain more than intended from the d.amount=100 that is recorded. This is still a valid Medium finding because integration contracts could unknowingly lose funds.

#### Mandatory Checks
- **Devil's Advocate**: What would make this exploitable beyond self-grief? If the depositor is a multi-user aggregation contract that pools user funds before depositing, a malicious ERC777 token could cause the aggregator to over-deposit, trapping user funds. Also, if the same depositor address creates multiple deals atomically via a batch contract, the re-entry could create ghost deals with inconsistent state.
- **Chain Check**: Enablers in findings_inventory.md? FI-7 (no recovery for unsolicited tokens) compounds this - the over-deposited tokens are permanently trapped with no sweep.
- **Production Verified?**: No - token type is unverified [EXT-UNV]

#### Verdict
- [x] REFINED: FI-1 reentrancy is real but impact is self-griefing (depositor loses their own excess), not theft. Medium severity is appropriate when considering integration contract scenarios.

---

### Target 2: withdraw() L161 - transfer After Balance Zeroed (Blacklist Permanent Lock)

**Source Finding(s)**: FI-3 (AC-4)
**Breadth Claim**: Blacklistable ERC20 tokens can permanently lock settled funds because withdraw() only transfers to msg.sender with no alternative recipient.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transfer(msg.sender, amount)` L161 | Standard ERC20: none. Blacklistable (USDC/USDT): reverts if msg.sender or contract is blacklisted. | Blacklist revert: NOT accounted for. Balance is already zeroed at L160 before transfer attempt. |

#### CEI Pattern Analysis

```solidity
// L158-163
uint256 amount = balances[msg.sender];          // L158: Check
if (amount == 0) revert NoBalance();            // L159: Check
balances[msg.sender] = 0;                       // L160: Effect (balance zeroed)
bool ok = paymentToken.transfer(msg.sender, amount); // L161: Interaction
if (!ok) revert TokenTransferFailed();          // L162: Revert on failure
```

[TRACE: withdraw() with blacklisted msg.sender -> L158: amount=1000 -> L159: passes -> L160: balances[sender]=0 -> L161: transfer reverts (blacklisted) -> entire tx reverts -> balances[sender] restored to 1000 (revert undoes all state changes) -> user retries -> same revert -> PERMANENT LOCK]

**Key insight**: The Solidity revert at L162 (or the token's own revert) unwinds ALL state changes including L160. So balances[msg.sender] is NOT permanently zeroed - it is restored on revert. The funds remain in the `balances` mapping but are INACCESSIBLE because every withdraw attempt reverts.

[BOUNDARY: amount=1 (minimum) -> same behavior, even 1 wei is locked]
[VARIATION: blacklist on contract address vs blacklist on msg.sender -> if CONTRACT is blacklisted, ALL users lose access to ALL funds (token.transfer from blacklisted sender fails); if only msg.sender is blacklisted, only that user is affected]

**Contract-level blacklist scenario**: If `address(this)` (the escrow contract) is blacklisted by the token (USDC has this capability), then ALL `transfer` calls from the contract would fail, locking ALL user funds across ALL deals. This is a catastrophic scenario.

[TRACE: USDC blacklists address(this) -> ANY user calls withdraw() -> L161: paymentToken.transfer(msg.sender, amount) -> USDC checks `from` is address(this) -> BLACKLISTED -> revert -> ALL withdrawals fail -> ALL balances permanently locked]

**No mitigation exists**: There is no admin, no alternative withdrawal path, no emergency function. The contract is fully permissionless with no escape hatch.

#### Mandatory Checks
- **Devil's Advocate**: What would make this exploitable? A regulatory action blacklisting the contract address locks ALL funds for ALL users. This is not hypothetical - Circle has blacklisted addresses holding USDC. The contract-level blacklist scenario elevates this from "single user affected" to "protocol-wide fund lock."
- **Chain Check**: FI-4 (non-bool-returning tokens) creates a parallel permanent lock vector via ABI decode failure. FI-7 (no recovery mechanism) confirms no sweep/rescue path exists.
- **Production Verified?**: No [EXT-UNV] - token identity unknown

#### Verdict
- [x] CONFIRMED: FI-3 is confirmed with additional depth on contract-level blacklist scenario. The breadth analysis focused on per-user blacklisting; the contract-level blacklist scenario is more severe (all users lose all funds). Medium severity is appropriate given the external precondition (token must be blacklistable AND blacklisting must occur).

---

### Target 3: withdraw() L161 - Non-Bool-Returning Tokens (USDT-style)

**Source Finding(s)**: FI-4 (CS-2)
**Breadth Claim**: Tokens that don't return bool on transfer/transferFrom cause ABI decode failure, making the contract entirely non-functional.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transferFrom(...)` L103 returns `bool` | USDT on mainnet: transferFrom returns void. Solidity 0.8.x ABI decoder expects exactly 32 bytes (bool). Empty returndata -> revert. | NOT accounted for - no SafeERC20 wrapper used. |
| `paymentToken.transfer(...)` L161 returns `bool` | Same issue for transfer. | NOT accounted for. |

[TRACE: deposit() with USDT as paymentToken -> L103: paymentToken.transferFrom(sender, this, amount) -> USDT executes transfer successfully, returns NO data -> Solidity 0.8 ABI decoder expects 32 bytes -> receives 0 bytes -> REVERT (ABI decode error) -> deposit() always fails -> contract is completely non-functional]

[BOUNDARY: amount=1 -> same behavior, ABI decode failure regardless of amount]
[VARIATION: USDT (no return) vs USDC (returns bool) vs DAI (returns bool) -> only non-bool-returning tokens trigger this; USDT is the most prominent example with ~$100B+ market cap]

**Breadth gap analysis**: Breadth agents correctly identified this. No additional depth needed. The finding is straightforward - either the token returns bool or it doesn't. Using OpenZeppelin's SafeERC20 (which handles both cases) is the standard fix.

#### Mandatory Checks
- **Devil's Advocate**: Could this be worse than described? If the contract is already deployed with USDT and has active deals from a period where USDT returned bool (some USDT implementations do on some chains), then a USDT upgrade removing the bool return would retroactively lock all funds in active deals (withdraw would fail, refund only credits balances, withdraw still fails).
- **Chain Check**: No enablers needed - this is a standalone compatibility issue.
- **Production Verified?**: No [EXT-UNV]

#### Verdict
- [x] CONFIRMED: FI-4 confirmed as-is. Low severity appropriate (deployment-time issue, easily avoided by token selection).

---

### Target 4: MEV Analysis - Arbiter Score Transaction Front-Running

**Source Finding(s)**: FI-10 (AC-3), FI-14 (CS-8)
**Breadth Claim**: Arbiter scoring is visible in mempool; potential front-running vectors.

#### MEV Surface Analysis

**Arbiter score() transaction visibility**:

When the arbiter submits `score(depositor, id, value)`, the `value` parameter is visible in the mempool. This reveals:
1. Whether the deal will pass (`value >= threshold`) or fail (`value < threshold`)
2. The exact fee split (deterministic from `value`, `threshold`, `feeBps`)

**Front-running scenarios**:

| Scenario | Attacker | Action | Profitable? |
|----------|----------|--------|-------------|
| Depositor sees failing score, tries to front-run with refund | Depositor | Call `refund(id)` before score lands | NO - `refund()` requires `block.timestamp > d.deadline`; if arbiter is scoring, deadline hasn't passed yet (score requires `block.timestamp <= d.deadline`) |
| Beneficiary sees failing score, tries to... | Beneficiary | No available action - beneficiary has no callable function that affects this deal pre-settlement | NO - no action available |
| Operator sees failing score, deregisters | Operator | Call `setOperatorRegistration(false)` | NO - deregistration has no effect on existing deals (registration only checked at deposit) |
| MEV bot sees passing score, tries to become beneficiary | Bot | Cannot change deal parameters after deposit | NO - deal parameters are immutable after creation |

[TRACE: Arbiter submits score(depositor, id, value=50) where threshold=60 -> depositor sees in mempool that deal will FAIL -> depositor calls refund(id) -> L147: block.timestamp <= d.deadline -> REVERT DeadlineNotPassed -> front-run FAILS because time gates are complementary]

[TRACE: Arbiter submits score(depositor, id, value=80) where threshold=60 -> beneficiary sees deal will PASS -> no action needed, funds already routing to beneficiary -> NO MEV opportunity]

[VARIATION: deadline = block.timestamp (exact boundary) -> arbiter can score (L123: block.timestamp > deadline is false, so no revert) -> depositor STILL cannot refund (L147: block.timestamp <= deadline -> reverts) -> time gates remain complementary even at boundary]

**Sandwich attack analysis**: There is no exchange rate, no price, no slippage in score(). The outcome is binary (pass/fail) and deterministic from the value parameter. Sandwich attacks require a price-impact mechanism, which does not exist here.

**Flash loan analysis**: No balance-dependent preconditions exist in score(). Flash loans cannot influence the outcome of scoring.

#### Mandatory Checks
- **Devil's Advocate**: What would make MEV exploitable? If the deadline gate had an off-by-one allowing BOTH score and refund in the same block, a depositor could race the arbiter. But the gates are complementary: score requires `block.timestamp <= deadline`, refund requires `block.timestamp > deadline`. At any given block.timestamp, exactly one is available. The only edge case is the exact deadline timestamp, where scoring is allowed but refund is not (FI-14) - this FAVORS the arbiter, not the depositor.
- **Chain Check**: FI-14 (deadline boundary) is the closest enabler but it does not create a MEV window - it simply means the arbiter has one extra second to score.
- **Production Verified?**: N/A - this is code-level analysis [CODE]

#### Verdict
- [x] REFUTED: No MEV vector exists. Time gates are complementary, deal parameters are immutable post-deposit, no price-impact mechanism, no exchange rate manipulation surface. The arbiter's score transaction visibility provides no actionable MEV opportunity to any party.

---

### Target 5: Callback Selective Revert Analysis (Mandatory Check)

**Source Finding(s)**: Mandatory depth directive - callback selective revert analysis

#### Enumeration of External Execution Transfers

| Category | Location | Callback Mechanism | Value-Bearing State Written Before Call? |
|----------|----------|--------------------|----------------------------------------|
| ERC-777 (if token is ERC777) | L103 transferFrom | `tokensToSend` on sender, `tokensReceived` on recipient | NO - state writes at L106-L112 happen AFTER the call |
| ERC-1363 (if token is ERC1363) | L103 transferFrom | `onTransferReceived` on recipient | NO - same ordering |
| Standard ERC20 | L103 transferFrom, L161 transfer | None | N/A |

**Selective Revert Analysis for deposit() L103**:

The `transferFrom` at L103 occurs BEFORE any value-bearing state is written. There is no state to read and selectively reject during the callback. The callback cannot "cherry-pick" outcomes because no outcome has been determined yet.

However, the callback CAN:
1. Re-enter `deposit()` with a different deal ID (creates a legitimate second deal - no harm)
2. Re-enter `deposit()` with the SAME deal ID (reentrancy vulnerability - FI-1)
3. Re-enter `score()`, `refund()`, or `withdraw()` for OTHER existing deals (these operate on independent state and are not affected by the in-progress deposit)

[TRACE: ERC777 callback during deposit(id=A) -> re-enter score(depositor=X, id=B, value=90) -> deal B is independent, has its own state -> score succeeds normally -> no cross-contamination with deal A's in-progress deposit -> BENIGN]

**Selective Revert Analysis for withdraw() L161**:

Transfer at L161 happens AFTER `balances[msg.sender] = 0` at L160. If msg.sender is a contract with a `receive()`/`fallback()` that receives ETH (not applicable here - ERC20 transfer) or an ERC777 `tokensReceived` hook:

[TRACE: withdraw() -> L160: balances[sender]=0 -> L161: token.transfer(sender, amount) -> ERC777 tokensReceived callback on sender -> sender re-enters withdraw() -> L158: balances[sender]=0 -> L159: revert NoBalance -> re-entry blocked by CEI pattern -> SAFE]

The CEI pattern in withdraw() fully mitigates selective revert and reentrancy.

#### Verdict
- [x] CONFIRMED (partial): Callback selective revert is NOT a separate vulnerability. The deposit() reentrancy (FI-1) is the only callback-enabled issue, already captured. Withdraw() is protected by CEI. No new finding needed.

---

## Finding [DEPTH-EX-1]: ERC777 Reentrancy in deposit() - Refined Impact Assessment

**Verdict**: CONFIRMED
**Step Execution**: checkmark 1,2,3,5,6 | x4(single token) | x7(N/A)
**Rules Applied**: [R4:checkmark (ERC777 uncertainty), R5:x(single entity per deal), R6:x(no role involved in exploit), R8:x(single-step), R10:checkmark, R11:checkmark]
**Depth Evidence**: [TRACE: deposit(id=X) -> ERC777 callback -> re-enter deposit(id=X) -> d.amount still 0 -> passes DealExists -> second transferFrom -> overwrites state -> 2x tokens pulled, 1x accounted], [VARIATION: ERC777 vs standard ERC20 -> only ERC777 triggers callback], [BOUNDARY: amount=type(uint96).max -> double pull requires 2x approval and balance]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L100-L113
**Description**: The `deposit()` function calls `paymentToken.transferFrom()` at L103 before writing deal state at L106-L112. If the payment token is ERC777-compatible, the `tokensToSend` hook fires on the sender before the token transfer completes. At this point, `d.amount` is still 0 and `d.settled` is still false, so a re-entrant call to `deposit()` with the SAME deal ID passes the `DealExists` guard at L101. The inner call executes a second `transferFrom`, pulling another `amount` tokens from the sender. When both calls complete, the outer call's state writes at L106-L112 overwrite the inner call's writes, leaving `d.amount = amount` (not `2 * amount`). The sender has transferred `2 * amount` tokens but only `amount` is tracked.
**Impact**: Self-griefing: the depositor's own excess tokens are permanently trapped in the contract (no sweep function per FI-7). This becomes a loss vector when the depositor is an integration/aggregation contract that auto-deposits user funds without reentrancy awareness. The trapped tokens are irrecoverable. For direct EOA depositors, this requires the depositor to intentionally attack themselves (low practical concern). For contract-based depositors, this is an unintended fund loss.

### Precondition Analysis
**Missing Precondition**: Payment token must implement ERC777 hooks (or similar callback-on-transfer)
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard ERC20 tokens do not fire callbacks during transfer, so no re-entry is possible.

### Postcondition Analysis
**Postconditions Created**: Excess tokens permanently trapped in contract with no accounting entry
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: Nobody - tokens are permanently locked (contributes to FI-7's trapped token pool)

---

## Finding [DEPTH-EX-2]: Contract-Level Blacklist Locks ALL User Funds

**Verdict**: CONFIRMED
**Step Execution**: checkmark 1,2,3,5 | x4(single token) | x6(N/A) | x7(N/A)
**Rules Applied**: [R4:checkmark (blacklist uncertainty), R5:checkmark (N users affected), R6:x(no role), R8:x(single-step), R10:checkmark (worst-state: contract blacklisted), R11:x(no unsolicited token), R13:x(not design-related)]
**Depth Evidence**: [TRACE: USDC blacklists address(this) -> ANY withdraw() -> L161 transfer from blacklisted address -> REVERT -> ALL funds locked], [VARIATION: user-blacklist (single user affected) vs contract-blacklist (all users affected) -> contract-level is catastrophic], [BOUNDARY: 1 user with 1 wei vs 1000 users with 1M each -> same mechanism, severity scales with TVL]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L157-L163
**Description**: The breadth finding FI-3 identified that blacklistable tokens can lock individual user funds. Depth analysis reveals a more severe scenario: if the token issuer blacklists the escrow contract's address itself (e.g., Circle blacklists `address(this)` for USDC), then ALL `transfer()` calls from the contract fail, permanently locking ALL user balances across ALL deals. There is no admin, no emergency withdrawal, no alternative transfer path. The contract has zero governance and zero escape hatches.
**Impact**: Complete protocol fund lock affecting all users simultaneously. Unlike per-user blacklisting (which affects one user), contract-level blacklisting is catastrophic and irrecoverable. For USDC, Circle has demonstrated willingness to blacklist addresses (Tornado Cash). The impact scales linearly with TVL.

### Postcondition Analysis
**Postconditions Created**: All user balances permanently inaccessible
**Postcondition Types**: BALANCE
**Who Benefits**: Nobody (funds are permanently locked, not stolen)

---

## Finding [DEPTH-EX-3]: No SafeERC20 Usage Causes Complete Incompatibility with USDT-style Tokens

**Verdict**: CONFIRMED
**Step Execution**: checkmark 1,2,3 | x4(N/A) | x5(N/A)
**Rules Applied**: [R4:x(evidence clear), R5:x(single token), R6:x(no role), R8:x(single-step), R10:checkmark, R11:x(no unsolicited token)]
**Depth Evidence**: [TRACE: deposit() with USDT -> L103 transferFrom succeeds but returns void -> Solidity 0.8 ABI decoder expects 32 bytes -> 0 bytes returned -> REVERT], [VARIATION: USDT (void return) vs USDC (bool return) -> only void-returning tokens affected], [BOUNDARY: amount=1 -> same ABI decode failure regardless of amount]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L103-L104, L161-L162
**Description**: The contract uses a minimal `IERC20` interface that declares `transfer` and `transferFrom` as `returns (bool)`. Solidity 0.8.x ABI decoding strictly validates return data length. Tokens like USDT (mainnet) that do not return a boolean value produce empty returndata, causing the ABI decoder to revert. This makes both `deposit()` and `withdraw()` completely non-functional with such tokens. The fix is to use OpenZeppelin's `SafeERC20` library which handles both returning and non-returning tokens.
**Impact**: Complete contract non-functionality when deployed with non-bool-returning tokens. This is a deployment-time compatibility issue - if the deployer selects a standard-returning token, there is no issue. However, USDT is one of the most widely used stablecoins, making this a significant compatibility limitation.

### Postcondition Analysis
**Postconditions Created**: Complete DoS of all contract functions involving token transfers
**Postcondition Types**: STATE (DoS)
**Who Benefits**: Nobody

---

## PART 2: COMBINATION DISCOVERY

### Combination 1: FI-1 (Reentrancy) + FI-7 (No Recovery)

FI-1's postcondition (excess tokens trapped with no accounting) directly feeds into FI-7 (no recovery mechanism for trapped tokens). These are complementary findings: FI-1 creates trapped tokens, FI-7 ensures they stay trapped forever. The combination does not create a new attack path but confirms the permanence of FI-1's impact.

### Combination 2: FI-3 (Blacklist) + FI-4 (Non-bool Tokens)

Both FI-3 and FI-4 result in permanent withdrawal failure, but through different mechanisms (blacklist revert vs ABI decode revert). They are parallel paths to the same end state (locked funds), not a chain. No severity escalation.

### Combination 3: FI-2 (FoT Insolvency) + FI-3 (Blacklist Lock)

FI-2 creates an insolvency state (contract holds less than sum of balances). If this insolvency causes the LAST withdrawer to fail (insufficient contract balance for their full amount), this is similar to FI-3's lock but caused by economic deficit rather than blacklisting. These are independent paths to "user cannot withdraw" but the root causes differ. No chain - they are additive risks.

---

## PART 3: SECOND OPINION ON REFUTED

### AC-7 (Operator Deregistration Vulnerability) - REFUTED

AC-7 was REFUTED and absorbed into FI-8 (Informational). After depth review:
- `score()` at L128-134 does NOT check `registeredOperators[d.operator]`
- Registration is only checked at `deposit()` time (L97)
- Deregistration post-deposit has no effect on fee routing for existing deals
- This is by design - the operator was registered when the deal was created

No finding in the inventory creates a precondition that would make this exploitable. REFUTED confirmed. [CODE]

---

## Coverage Gaps Identified

1. **ERC-1363 onTransferReceived**: Breadth agents focused on ERC777 but did not analyze ERC-1363 tokens. ERC-1363's `transferAndCall` would not be triggered by a standard `transferFrom` call - `onTransferReceived` is only triggered by `transferFromAndCall`, not `transferFrom`. So this is NOT a gap - standard `transferFrom` on an ERC-1363 token behaves like standard ERC20. No new finding.

2. **Approval front-running**: The contract requires depositors to `approve()` the contract before calling `deposit()`. The minimal IERC20 interface does not include `approve`. If a depositor uses `approve` followed by `deposit` in separate transactions, a front-runner could call `transferFrom` between them. However, this is a standard ERC20 approval race condition that exists for ALL protocols using `approve` + `transferFrom`, and is not specific to this contract. No new finding.

3. **Token upgrade/migration**: If the payment token is upgradeable (proxy pattern), its behavior could change after contract deployment. The `paymentToken` is immutable, so the contract cannot be redirected. But if the token proxy's implementation changes (e.g., adds fee-on-transfer, changes return value behavior), the contract could break retroactively. This is covered by the existing FI-2/FI-4 findings as they describe what happens with non-standard token behaviors.

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| DEPTH-EX-1 | L100-L113 | ERC777 tokensToSend callback during transferFrom enables same-ID re-entry; double token pull with single accounting entry (self-griefing) | CONFIRMED | Medium | EXTERNAL (ERC777 token) | BALANCE, STATE |
| DEPTH-EX-2 | L157-L163 | Contract-level blacklisting locks ALL user funds permanently; no admin/emergency path exists | CONFIRMED | Medium | EXTERNAL (blacklistable token + contract blacklisted) | BALANCE |
| DEPTH-EX-3 | L103-L104, L161-L162 | No SafeERC20; ABI decode failure on void-returning tokens (USDT-style) makes contract non-functional | CONFIRMED | Low | EXTERNAL (void-return token) | STATE (DoS) |

**Notes**: DEPTH-EX-1 refines FI-1 (clarifies self-griefing impact). DEPTH-EX-2 extends FI-3 (adds contract-level blacklist scenario). DEPTH-EX-3 confirms FI-4 (no new information). MEV analysis (Target 4) resulted in REFUTED - no MEV vector exists. Callback selective revert analysis (Target 5) found no new issues beyond FI-1.
