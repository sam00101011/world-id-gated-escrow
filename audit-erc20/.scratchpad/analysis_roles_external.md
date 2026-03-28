# Analysis: Semi-Trusted Roles + External Precondition Audit
# Agent: Analysis Agent #1 (RE)
# Scope: ThresholdGatedDrainERC20.sol

---

## PART A: Semi-Trusted Role Analysis

### Role 1: Arbiter (SEMI_TRUSTED)

**Permission Inventory**:
- Can call `score(depositor, id, value)` where `msg.sender == d.arbiter`
- Modifies: `d.settled` (set true), `balances[d.beneficiary]`, `balances[d.operator]`, `balances[depositor]`
- Parameters controlled: `value` (uint8, 0-255)
- Temporal constraint: `block.timestamp <= d.deadline`

**Within-Scope Abuse Analysis**:
- Timing: Arbiter can score at any time before deadline. No timelock. Can front-run depositor actions or wait until last second.
- Parameter: `value` is uint8 (0-255) but threshold is 1-100. Arbiter has binary choice: pass (value >= threshold) or fail (value < threshold). The exact value above/below threshold has no differential effect on fund routing.
- Sequence: Cannot score after deadline (L123 check). Cannot score twice (L121 settled check).
- Omission: Arbiter can harm depositor by NOT scoring, forcing depositor to wait until after deadline for refund.

**Bidirectional Analysis (R6)**:
- Direction 1 (Arbiter harms users): Arbiter can collude with beneficiary (always pass) or extort depositor (threaten to pass unless paid off-chain). Arbiter can intentionally fail a legitimate deal.
- Direction 2 (Users exploit arbiter): Depositor selects arbiter, so depositor has full control over arbiter choice. Depositor could set themselves as arbiter (no check preventing `arbiter == msg.sender`). Beneficiary cannot influence arbiter's scoring.

### Role 2: Operator (SEMI_TRUSTED)

**Permission Inventory**:
- Can call `setOperatorRegistration(bool)` (self-register/deregister)
- Can call `withdraw()` (withdraw own balance)
- Modifies: `registeredOperators[msg.sender]`, `balances[msg.sender]`
- Cannot: influence deal outcome, modify fee, modify threshold

**Within-Scope Abuse Analysis**:
- Operator deregistration: Operator can deregister at any time. This does NOT affect existing deals (operator address is stored in deal struct). Operator still receives fees on settlement of existing deals.
- Deregistration only prevents NEW deals from naming this operator (L97 check at deposit time).
- No fee manipulation: Fee is set by depositor at deposit time. Operator cannot change it.

**Bidirectional Analysis (R6)**:
- Direction 1 (Operator harms users): Operator is passive. Cannot harm users directly. Only receives fees.
- Direction 2 (Users exploit operator): Depositor sets operator and fee. Operator self-registers to be available. No meaningful exploitation path.

---

## PART B: External Precondition Audit

### External Dependency: paymentToken (IERC20, immutable)

**Interface-Level Requirement Inference**:

| External Function Called | Parameters Passed | Likely Preconditions | Our Protocol Validates? |
|---|---|---|---|
| `transferFrom(msg.sender, address(this), amount)` | deposit L103 | sender has balance >= amount, sender has approved this contract >= amount | YES (checks return bool) |
| `transfer(msg.sender, amount)` | withdraw L161 | contract has balance >= amount | Implicitly (reverts or returns false) |

**Return Value Consumption**:
- Both calls capture `bool ok` and revert with `TokenTransferFailed()` if false.
- Solidity 0.8.28 ABI decodes return data: tokens that return nothing (e.g., USDT on some chains) will cause ABI decode failure and revert.
- Tokens returning `true` on success: handled correctly.

**State Dependency Mapping**:
- Internal `balances` mapping tracks claims. Sum of all `balances[x]` should equal actual token balance held by contract.
- If token is fee-on-transfer: contract receives less than `amount` but credits `amount`. Insolvency invariant broken.
- If token is rebasing: actual balance changes without protocol knowledge. Can lead to insufficient balance on withdraw.
- If token is pausable/blacklistable: withdraw reverts, funds locked.

---

## Findings

---

## Finding [RE-1]: Fee-on-Transfer Token Causes Protocol Insolvency

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6 | ✗6b(no global admin)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✗(single entity per deal), R6:✗(no role involved), R8:✗(single-step), R10:✓, R11:✓, R13:✗(not design-related), R14:✓, R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Medium
**Location**: src/ThresholdGatedDrainERC20.sol:L103, L109, L126-L137, L150-L151
**Description**: When `paymentToken` is a fee-on-transfer token, the `deposit()` function calls `transferFrom(msg.sender, address(this), amount)` at L103 and then credits the full `amount` to the deal struct at L109. The actual tokens received by the contract are `amount - transferFee`, but the internal accounting records the full `amount`. When deals settle via `score()` or `refund()`, the full `amount` is credited to `balances[]`. When users call `withdraw()`, the contract attempts to transfer the full credited amount via `transfer()`, but the actual token balance is less than the sum of all `balances[]`. The last user(s) to withdraw will face reverts because the contract does not hold sufficient tokens.

```solidity
// L103: Credits full amount but receives less due to fee
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
// ...
d.amount = amount; // L109: Stores full amount, not actual received
```

**Impact**: Solvency invariant (`sum(balances) <= paymentToken.balanceOf(address(this))`) is violated. The deficit grows with each deposit. Last withdrawers cannot withdraw their funds. At worst-state (many deals settled), the deficit could be significant.

**Evidence**: [CODE] - L103 transfers tokens, L109 stores `amount` without checking actual received. No `balanceBefore/balanceAfter` pattern used.

### Postcondition Analysis
**Postconditions Created**: Protocol holds fewer tokens than internal accounting tracks; sum(balances) > actual token balance
**Postcondition Types**: BALANCE
**Who Benefits**: Early withdrawers get full amounts; late withdrawers lose funds

---

## Finding [RE-2]: Arbiter Has Unilateral Power to Determine Fund Routing with No Recourse

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single deal), R6:✓, R8:✗(single-step), R10:✓, R11:✗(no external tokens), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: src/ThresholdGatedDrainERC20.sol:L118-L140
**Description**: The arbiter has complete unilateral authority over fund routing for any deal they are assigned to. They can choose any `value` (0-255) to pass or fail the deal. There is no appeal mechanism, no multi-sig requirement, no timelock, and no way for the depositor to revoke the arbiter assignment after deal creation. This is by design (depositor chooses arbiter), but the design creates several abuse vectors:

1. **Collusion**: Arbiter and beneficiary collude -- arbiter always scores above threshold, beneficiary receives funds regardless of actual performance.
2. **Extortion**: Arbiter threatens to score below threshold unless depositor pays off-chain bribe.
3. **Omission grief**: Arbiter simply never scores, forcing depositor to wait until deadline expiry to refund.

```solidity
// L128: Arbiter's value alone determines fund routing
if (value >= d.threshold) {
    // Beneficiary + operator get funds
} else {
    // Depositor gets refund
}
```

**R6 Bidirectional Analysis**:
- Direction 1 (Arbiter -> Users): All three abuse scenarios above.
- Direction 2 (Users -> Arbiter): Depositor can set themselves as arbiter (`arbiter == msg.sender` is not checked), giving them unilateral control. This is not harmful per se but worth noting.

**R13 Anti-Normalization Assessment**:
1. Who is harmed? Depositor (extortion/grief) or beneficiary (unfair fail).
2. Can affected users avoid? Partially -- depositor chooses arbiter, so they accept the risk.
3. Is the harm documented? Not in code comments beyond structure.
4. Could protocol achieve same goal without harm? Yes -- multi-arbiter, appeal periods, or on-chain dispute resolution would mitigate.
5. Does function fulfill purpose? Yes, `score()` works as designed.

**Verdict justification**: This is the core design of an arbiter-mediated escrow. The depositor implicitly trusts the arbiter by selecting them. Severity is Informational because the risk is accepted by design and the depositor has agency in arbiter selection.

**Impact**: A malicious arbiter can steal funds by colluding with the beneficiary, or grief the depositor by refusing to score. However, the depositor chose this arbiter and has a deadline-based fallback for the omission case.

**Evidence**: [CODE] - L122 arbiter check, L128 threshold comparison, no revocation function exists.

### Postcondition Analysis
**Postconditions Created**: Arbiter scoring creates fund allocation to beneficiary+operator or depositor refund
**Postcondition Types**: STATE, BALANCE
**Who Benefits**: Arbiter's chosen recipient (beneficiary on pass, depositor on fail)

---

## Finding [RE-3]: Depositor Can Self-Assign as Arbiter to Create One-Sided Escrow

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single deal), R6:✓, R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: src/ThresholdGatedDrainERC20.sol:L79-L115 (deposit), L118-L140 (score)
**Description**: The `deposit()` function does not check whether the depositor is setting themselves as the arbiter (`arbiter == msg.sender` is not prohibited). A depositor can create a deal where they are both the depositor and the arbiter, giving them unilateral control over fund routing. They can:

1. Score below threshold to reclaim their funds at any time before the deadline.
2. Score above threshold to route funds to the beneficiary (useful if the depositor wants to "release" funds).

This creates a trust asymmetry: the beneficiary believes they are in an escrow with an independent arbiter, but the depositor actually controls the outcome.

```solidity
// deposit() has no check preventing:
// arbiter == msg.sender
// This allows depositor to score their own deal
```

**R13 Assessment**:
1. Who is harmed? Beneficiary who believes arbiter is independent.
2. Can they avoid? Only if they check on-chain that arbiter != depositor before accepting the deal.
3. Documented? No.
4. Alternative? Add `require(arbiter != msg.sender)` check.

**Impact**: Beneficiary trust is undermined. In practice, the beneficiary should verify the deal parameters on-chain before performing work. This is a design consideration rather than a direct fund loss vulnerability, as the beneficiary has not yet performed any irreversible action at the time the deal parameters are visible.

**Evidence**: [CODE] - L90-93 validate beneficiary, arbiter, deadline but no check that `arbiter != msg.sender`. L122 only checks `msg.sender != d.arbiter`.

### Postcondition Analysis
**Postconditions Created**: Depositor gains unilateral control over fund routing
**Postcondition Types**: ACCESS
**Who Benefits**: Depositor (can always reclaim funds by scoring below threshold)

---

## Finding [RE-4]: Operator Deregistration Has No Effect on Existing Deals

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6b(no global admin)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✓, R10:✗(single fixed state), R11:✗(no external tokens), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: src/ThresholdGatedDrainERC20.sol:L73-L76 (setOperatorRegistration), L95-L98 (deposit operator check), L132-L134 (fee credit)
**Description**: An operator's registration status is only checked at `deposit()` time (L97). Once a deal is created with an operator, the operator address is stored in the deal struct and fees are credited to `balances[d.operator]` at scoring time (L133) regardless of the operator's current registration status. An operator who deregisters after being named in deals still receives fees on those deals when they settle.

Conversely, an operator cannot prevent receiving fees on existing deals by deregistering. This is a cached-parameter pattern (R8): the operator's registration status is checked once at deposit and never re-validated at scoring.

```solidity
// L73-76: Operator can deregister at any time
function setOperatorRegistration(bool enabled) external {
    registeredOperators[msg.sender] = enabled;
    // ...
}

// L95-98: Registration only checked at deposit
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}

// L132-134: Fee credited regardless of current registration
if (fee > 0) {
    balances[d.operator] += fee;  // No re-check of registeredOperators
}
```

**R8 Assessment**: Operator registration is external state validated at deposit (entry point) and relied upon at score (later entry point) without re-verification. However, this is a design choice: the deal terms are fixed at creation, and the operator is effectively committed to the deal.

**R13 Assessment**:
1. Who is harmed? Potentially no one -- operator still gets fees, users get expected service.
2. Can operator avoid? No -- once named in a deal, operator cannot opt out of receiving fees.
3. Documented? Design context mentions it.
4. Alternative? Re-check at scoring time.

**Impact**: Minimal real-world impact. Operator deregistration is primarily a signal that the operator no longer wants to be named in NEW deals. Existing deal economics are unaffected. The only edge case is if an operator becomes malicious/compromised -- they still receive fee income from existing deals, but they cannot influence deal outcomes (no scoring power).

**Evidence**: [CODE] - L97 registration check only in deposit(), L133 fee credit in score() without re-check.

---

## Finding [RE-5]: Non-Bool-Returning ERC20 Tokens (e.g., USDT) Cause Permanent Revert

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens in scope), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: src/ThresholdGatedDrainERC20.sol:L4-L7 (IERC20 interface), L103, L161
**Description**: The contract defines a minimal `IERC20` interface where `transfer()` and `transferFrom()` both return `bool`. Solidity 0.8.28's ABI decoder strictly requires return data to match the declared return type. Tokens like USDT on Ethereum mainnet do not return a boolean from `transfer()` -- they return nothing. When the ABI decoder encounters zero-length return data but expects a `bool`, it will revert.

This means the contract is incompatible with USDT and similar non-standard ERC20 tokens that omit the return value. If deployed with such a token as `paymentToken`, all `deposit()` and `withdraw()` calls will revert.

```solidity
// L4-L7: Interface expects bool return
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}

// L103: Will revert if token returns nothing
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
```

**R10 Worst-State**: If deployed with USDT, the entire contract is non-functional. However, this is a deployment-time decision and can be caught before real funds are at risk.

**Impact**: Complete DoS of the contract if deployed with a non-bool-returning token. No fund loss (funds cannot enter), but the contract instance is permanently unusable. The fix is to use OpenZeppelin's `SafeERC20` library with `safeTransfer`/`safeTransferFrom`.

**Evidence**: [CODE] - L4-L7 interface definition, L103 and L161 call sites.

### Postcondition Analysis
**Postconditions Created**: Contract permanently non-functional with non-standard tokens
**Postcondition Types**: EXTERNAL
**Who Benefits**: No one -- all operations fail

---

## Finding [RE-6]: Depositor Can Also Be Beneficiary, Creating Self-Dealing Loop

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(N/A - no mitigation to assess) | ✗6b(no global admin)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: src/ThresholdGatedDrainERC20.sol:L79-L115
**Description**: There is no check preventing the depositor from setting themselves as the beneficiary (`beneficiary == msg.sender` is not prohibited). Combined with RE-3 (self-as-arbiter), a depositor can create a deal where they are the depositor, beneficiary, AND arbiter. In this case, the depositor receives funds regardless of the scoring outcome (pass -> funds go to beneficiary = self; fail -> funds refunded to depositor = self).

```solidity
// No checks preventing:
// beneficiary == msg.sender (depositor)
// arbiter == msg.sender (depositor)
// depositor == beneficiary == arbiter
```

**R13 Assessment**: This creates no direct harm since the depositor is only routing their own funds back to themselves. However, it enables potential money laundering or obfuscation patterns where funds enter and exit through the same address via the escrow mechanism. This is primarily a compliance concern, not a security vulnerability.

**Impact**: No direct fund loss. Potential compliance/governance concern. The protocol has no mechanism to prevent self-dealing patterns.

**Evidence**: [CODE] - L89-93 validate non-zero addresses and deadline, but no check that `beneficiary != msg.sender` or `arbiter != msg.sender`.

---

## Finding [RE-7]: Rebasing Token as paymentToken Breaks Solvency Invariant

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓, R13:✗(not design-related), R14:✓, R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Medium
**Location**: src/ThresholdGatedDrainERC20.sol:L103, L109, L126, L150-L151, L157-L162
**Description**: If `paymentToken` is a rebasing token (e.g., stETH, AMPL), the actual token balance held by the contract changes over time due to rebase events, without any corresponding update to the internal `balances` mapping.

For positive rebases (supply increase): The contract holds more tokens than `sum(balances)`. The excess tokens are permanently locked -- no sweep function exists to recover them.

For negative rebases (supply decrease): The contract holds fewer tokens than `sum(balances)`. The solvency invariant is broken -- last withdrawers face reverts because `transfer()` attempts to send more than available.

```solidity
// Internal accounting is static:
balances[d.beneficiary] += beneficiaryAmount; // L131 - fixed amount
// But actual balance changes due to rebase
// No mechanism to reconcile
```

**R10 Worst-State**: For a negative rebase of 10% on a contract holding 1M tokens worth of deals, ~100K tokens worth of claims cannot be fulfilled.

**R14 Assessment**: The cross-variable invariant `sum(balances) == actual token balance held` has no enforcement mechanism and can be broken by external token behavior.

**Impact**: Positive rebase: permanent token lock (no sweep). Negative rebase: last-withdrawer insolvency. Both break the solvency invariant.

**Evidence**: [CODE] - No rebase tracking mechanism. `balances` values set at L131/L133/L137/L151 are static. No `balanceOf(address(this))` comparison anywhere.

### Postcondition Analysis
**Postconditions Created**: Divergence between internal accounting and actual token balance
**Postcondition Types**: BALANCE
**Who Benefits**: No one (positive rebase = locked funds; negative rebase = last-withdrawer loss)

---

## Finding [RE-8]: Blocklisted Token Recipient Causes Permanent Fund Lock

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens beyond paymentToken), R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: src/ThresholdGatedDrainERC20.sol:L157-L163
**Description**: If `paymentToken` is a token with a blocklist feature (e.g., USDC, USDT), and a beneficiary, operator, or depositor address gets blocklisted after a deal is created but before they withdraw, their `withdraw()` call will permanently revert. The `transfer()` call at L161 will fail because the token contract blocks transfers to/from the blocklisted address.

Since there is no admin rescue function, no sweep, and no way to redirect balances to a different address, the funds credited to the blocklisted address are permanently locked in the contract.

```solidity
// L157-163: No alternative withdrawal path
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount); // Reverts if blocklisted
    if (!ok) revert TokenTransferFailed();
}
```

Note: The `balances[msg.sender] = 0` at L160 executes before the `transfer()` at L161. If `transfer()` reverts, the entire transaction reverts, so the balance is restored. The user can retry later if they get unblocked. But if the block is permanent, funds are permanently locked.

**R10 Worst-State**: A USDC blocklist event on a beneficiary who has accumulated fees from multiple settled deals could lock significant value.

**Impact**: Permanent fund lock for blocklisted addresses. No admin recovery mechanism exists. The locked funds reduce the contract's actual available balance but do not affect other users' ability to withdraw (their `balances` entries remain valid and the contract still holds the tokens).

**Evidence**: [CODE] - L161 `transfer(msg.sender, amount)` with no alternative recipient. No admin rescue function in the contract.

### Postcondition Analysis
**Postconditions Created**: Funds permanently locked; no recovery mechanism
**Postcondition Types**: BALANCE, EXTERNAL
**Who Benefits**: No one -- funds are dead-locked

---

## Finding [RE-9]: Arbiter Omission Grief -- No Penalty for Not Scoring

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Low
**Location**: src/ThresholdGatedDrainERC20.sol:L118-L140 (score), L143-L154 (refund)
**Description**: The arbiter has no obligation to score a deal. If the arbiter simply does nothing, the depositor's funds remain locked until the deadline passes, at which point the depositor can call `refund()`. There is no penalty, slashing, or reputation mechanism for arbiter inaction.

This creates a griefing vector where the arbiter can impose an opportunity cost on the depositor by forcing them to wait for the deadline. The beneficiary is also harmed because they cannot receive funds until the arbiter acts.

**R6 Bidirectional**:
- Direction 1: Arbiter omission harms both depositor (time-locked funds) and beneficiary (delayed or no payment).
- Direction 2: Users cannot force the arbiter to act. The only recourse is the deadline-based refund.

**R13 Assessment**:
1. Who is harmed? Depositor (funds locked until deadline), beneficiary (no payment without arbiter action).
2. Can they avoid? Depositor can set a short deadline. But a very short deadline reduces the arbiter's window to legitimately evaluate.
3. Documented? Implicit in the deadline design.
4. Alternative? A default outcome at deadline (e.g., refund) exists, which partially mitigates. A scoring deadline incentive (arbiter bond) would further mitigate.

**Impact**: Time-value loss for depositor. Beneficiary cannot receive funds without arbiter cooperation. Depositor can always recover funds after deadline, so no permanent fund loss. The severity is Low because the deadline mechanism provides a guaranteed recovery path, but the opportunity cost and time-lock are real.

**Evidence**: [CODE] - No incentive mechanism for arbiter to score. L147 `block.timestamp <= d.deadline` provides deadline-based refund as fallback.

### Postcondition Analysis
**Postconditions Created**: Depositor funds time-locked until deadline
**Postcondition Types**: TIMING
**Who Benefits**: Arbiter (leverage for off-chain negotiations or simply no effort required)

---

## Precondition Griefability Check (Step 6)

### score() Preconditions:
| Precondition | Griefable? | By Whom? | Notes |
|---|---|---|---|
| `d.amount != 0` (L120) | NO | -- | Only depositor controls deal creation |
| `!d.settled` (L121) | NO | -- | Only arbiter can settle (by scoring), or depositor after deadline. Cannot be griefed by third party. |
| `msg.sender == d.arbiter` (L122) | NO | -- | Access control, not manipulable |
| `block.timestamp <= d.deadline` (L123) | PARTIAL | Miners | Miner can manipulate timestamp by ~15s. If arbiter scores at exactly the deadline second, miner could push timestamp past deadline to block scoring. Very narrow window. |

### refund() Preconditions:
| Precondition | Griefable? | By Whom? | Notes |
|---|---|---|---|
| `d.amount != 0` (L145) | NO | -- | Only depositor controls |
| `!d.settled` (L146) | YES | Arbiter | Arbiter can front-run depositor's refund by scoring just before the deadline expires. If arbiter sees depositor's refund tx in mempool (post-deadline), this is too late (arbiter is blocked). But if arbiter scores at deadline second, depositor cannot refund. |
| `block.timestamp > d.deadline` (L147) | NO | -- | Time-based, progresses naturally |

### withdraw() Preconditions:
| Precondition | Griefable? | By Whom? | Notes |
|---|---|---|---|
| `balances[msg.sender] > 0` (L159) | NO | -- | Only the user's own balance |

No griefability issues identified beyond the timing edge case at deadline boundaries, which is an inherent property of blockchain timestamp granularity.

---

## Chain Summary

| Finding ID | Postconditions Created | Postcondition Types | Who Benefits |
|---|---|---|---|
| RE-1 | Protocol holds fewer tokens than accounting tracks; insolvency for last withdrawers | BALANCE | Early withdrawers (first-mover advantage) |
| RE-2 | Fund allocation to arbiter's chosen recipient | STATE, BALANCE | Arbiter's preferred party |
| RE-3 | Depositor gains unilateral control over fund routing | ACCESS | Depositor (self-dealing) |
| RE-4 | None (informational) | -- | -- |
| RE-5 | Contract permanently non-functional | EXTERNAL | No one |
| RE-6 | None (informational -- self-dealing) | -- | Depositor |
| RE-7 | Divergence between internal accounting and actual token balance | BALANCE | No one (funds locked or unavailable) |
| RE-8 | Funds permanently locked; no recovery | BALANCE, EXTERNAL | No one |
| RE-9 | Depositor funds time-locked until deadline | TIMING | Arbiter (leverage) |
