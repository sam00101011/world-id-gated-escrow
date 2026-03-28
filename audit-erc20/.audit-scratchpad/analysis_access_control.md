# Analysis: Access Control + Semi-Trusted Roles + External Preconditions

> Agent: Analysis Agent #2
> Scope: ThresholdGatedDrainERC20.sol (170 lines)
> Skills Applied: SEMI_TRUSTED_ROLES, EXTERNAL_PRECONDITION_AUDIT, generic-security-rules R1-R17

---

## Sweep 1: Semi-Trusted Role Analysis - ARBITER

### Step 1: Inventory Arbiter Permissions

| Function | State Modified | External Calls | Parameters |
|----------|---------------|----------------|------------|
| score(address depositor, bytes32 id, uint8 value) | `d.settled = true`, `balances[beneficiary]`, `balances[operator]`, `balances[depositor]` | None | `value` (uint8, 0-255, unconstrained) |

Arbiter can ONLY call `score()` for deals where `d.arbiter == msg.sender`. No other functions are arbiter-gated.

### Step 2: Within-Scope Abuse

**Timing Abuse**:
- Arbiter can score at any time before deadline. Can front-run depositor attempting to wait until deadline for refund.
- Arbiter can delay scoring until just before deadline, extracting information about deal quality before committing.
- At exact `block.timestamp == d.deadline`, arbiter CAN score (L123: `block.timestamp > d.deadline` reverts, so `==` passes). Depositor CANNOT refund (L147: `block.timestamp <= d.deadline` reverts, so `==` reverts). This is correctly complementary.

**Parameter Abuse**:
- `value` is uint8 (0-255), completely unconstrained. Arbiter can always choose to pass (value >= threshold, threshold max 100) or fail (value = 0, always < threshold since threshold >= 1) any deal.
- This is the core trust assumption: depositor trusts arbiter to score honestly.

**Sequence Abuse**:
- Arbiter can only score once (settled = true after first score). No sequence abuse.

**Omission Abuse**:
- Arbiter can refuse to score. After deadline, depositor can refund. The refund path is the safety valve. Omission delays depositor's access but does not cause fund loss.

### Step 3: Attack Scenarios

**Scenario A: Arbiter-Beneficiary Collusion**
1. Depositor creates deal with arbiter A, beneficiary B, threshold T
2. Arbiter A and beneficiary B are colluding (or same entity)
3. Arbiter scores value >= T regardless of actual performance
4. Funds route to beneficiary B (and operator fee if any)
5. Impact: Depositor loses entire deposit amount

**Scenario B: Arbiter-Depositor Collusion (reverse direction)**
1. Depositor creates deal, performs service for beneficiary off-chain
2. Arbiter colludes with depositor, scores value = 0 (below threshold)
3. Funds return to depositor instead of beneficiary
4. Impact: Beneficiary loses expected payment for completed work

**Scenario C: Deadline Front-Running**
1. Deal approaches deadline, arbiter has not scored
2. Depositor expects to refund at block.timestamp > deadline
3. Arbiter monitors mempool, sees depositor's refund() tx
4. Arbiter front-runs with score() in same block (if block.timestamp <= deadline)
5. Impact: Depositor loses refund opportunity; funds route per arbiter's score

### Step 4: Mitigations Assessment

- No timelock on arbiter actions (scoring is immediate)
- No multisig requirement for arbiter
- No removal/revocation function for arbiter once deal is created -- arbiter is immutable per deal. However, each deal is independent, so depositor simply chooses a different arbiter for future deals. This is by design (per-deal trust model, not protocol-level role).
- No rate limits or cooldowns on scoring
- Depositor selects arbiter at deposit time -- this is the mitigation (depositor assumes trust)

### Step 5: User-Side Exploitation of Arbiter

**Predictability Analysis**: Arbiter behavior is NOT predictable by protocol users. The arbiter is a human/off-chain agent making a judgment call. No on-chain predictable pattern.

**Scenario D (User Exploits Arbiter Timing)**: Not applicable -- arbiter is not an automated on-chain role. No predictable scheduling.

**Scenario E (User Griefs Arbiter Preconditions)**:
- score() preconditions: d.amount != 0, !d.settled, msg.sender == d.arbiter, block.timestamp <= d.deadline
- Depositor CANNOT grief arbiter's score by manipulating any of these:
  - `d.amount` is set at deposit and immutable
  - `d.settled` can only be set by arbiter (score) or depositor (refund, but only after deadline)
  - `d.arbiter` is immutable
  - `d.deadline` is immutable
- Depositor CANNOT refund before deadline to preempt arbiter (refund requires block.timestamp > deadline, score requires block.timestamp <= deadline -- mutually exclusive)

**Scenario F (Force Suboptimal Arbiter Action)**: Not applicable -- arbiter has a single action (score) with a single unconstrained parameter (value).

### Step 6: Precondition Griefability Check

| Function | Preconditions | User Can Manipulate? | Grief Impact |
|----------|--------------|---------------------|--------------|
| score() | d.amount != 0 | NO - set at deposit, immutable | N/A |
| score() | !d.settled | NO - only arbiter (score) or depositor (refund after deadline) can set | N/A |
| score() | msg.sender == d.arbiter | NO - immutable per deal | N/A |
| score() | block.timestamp <= d.deadline | NO - time-based | N/A |

No griefable preconditions for arbiter functions.

### Step 6b: Admin Function Griefability

No admin/privileged functions exist in this contract. No DEFAULT_ADMIN_ROLE, no owner, no governance. All functions are either permissionless (deposit, setOperatorRegistration, withdraw) or per-deal-restricted (score for arbiter, refund for depositor).

---

## Sweep 2: Semi-Trusted Role Analysis - OPERATOR

### Step 1: Inventory Operator Permissions

| Function | State Modified | External Calls | Parameters |
|----------|---------------|----------------|------------|
| setOperatorRegistration(bool) | `registeredOperators[msg.sender]` | None | `enabled` (bool) |

Operator has ONE active permission: self-register/deregister. All other operator involvement is PASSIVE (receiving fees credited by score()).

### Step 2: Within-Scope Abuse

**Timing Abuse**: Operator can deregister after deal creation. But registration is only checked at deposit() time (L97). Once a deal is created referencing an operator, the operator's registration status is irrelevant to deal settlement. Fee still credits to `balances[d.operator]` at score() time regardless of current registration status.

**Parameter Abuse**: Only parameter is `enabled` (bool). No abuse vector.

**Sequence Abuse**: Operator could deregister then re-register. No impact on existing deals.

**Omission Abuse**: Operator has no required actions. Completely passive role.

### Step 3-6: Compact Summary

Operator is a passive fee recipient with self-registration. The only "attack" is social: convincing depositors to reference them as operator in deals, then collecting fees. This is by design. No timing, parameter, sequence, or omission abuse vectors. No preconditions to grief. No admin functions.

---

## Sweep 3: External Precondition Audit - ERC20 paymentToken

### 1. Interface-Level Requirement Inference

| External Function Called | Parameters Passed | Likely Preconditions (from interface) | Our Protocol Validates? |
|-------------------------|-------------------|---------------------------------------|------------------------|
| transferFrom(from, to, amount) at L103 | (msg.sender, address(this), amount) | Caller must have approved contract for >= amount; from must have >= amount balance | NO - relies on transferFrom reverting or returning false |
| transfer(to, amount) at L161 | (msg.sender, amount) | Contract must hold >= amount tokens | NO - relies on transfer reverting or returning false |

### 2. Return Value Consumption

| External Call | Return Type | How Protocol Uses Return | Failure Mode if Return Unexpected |
|--------------|-------------|-------------------------|----------------------------------|
| transferFrom() L103 | bool | Checks `!ok` and reverts with TokenTransferFailed | If token does NOT return bool (e.g., USDT): Solidity 0.8 ABI decoder reverts on missing return data. Safe for tokens that return nothing (revert = no deposit). BUT: tokens that return non-bool or extra data could cause unexpected behavior. |
| transfer() L161 | bool | Checks `!ok` and reverts with TokenTransferFailed | Same as above. If token silently fails (returns false without reverting), the contract correctly catches it and reverts. |

**Critical edge case**: The contract uses a minimal `IERC20` interface (L4-7) that declares both functions as `returns (bool)`. Solidity 0.8's ABI decoding will revert if the return data is empty (no return value) or not decodable as bool. This means:
- Tokens returning bool: OK
- Tokens returning nothing (USDT-like): **REVERT** on every call -- contract is incompatible but fails safely (no fund loss, just unusable)
- Tokens returning true but with extra data: OK (ABI decoder ignores extra)

### 3. State Dependency Mapping

| Protocol State | Depends on External State | External State Can Change Without Our Knowledge? |
|---------------|--------------------------|--------------------------------------------------|
| `balances` ledger integrity | Actual ERC20 contract holds >= sum(all balances) | YES - token can be paused, blacklisted, or rebased |
| deposit() success | msg.sender has approved contract + has sufficient balance | YES - approval can be revoked, balance can change |
| withdraw() success | Contract holds sufficient tokens | YES - if fee-on-transfer, contract holds less than amount deposited |

**Fee-on-transfer analysis**: If paymentToken charges a fee on transfer, then `transferFrom(msg.sender, address(this), amount)` delivers less than `amount` to the contract. But `d.amount` records the full `amount`. When settlement credits `balances[beneficiary] += amount`, and beneficiary withdraws, the contract may not hold enough tokens. The last withdrawer(s) will find insufficient balance and their `transfer()` will fail.

**Rebasing token analysis**: If paymentToken rebases, the actual token balance of the contract changes without any protocol action. Internal `balances` ledger becomes desynced from actual holdings. Same last-withdrawer problem.

**Blacklisting analysis**: If the paymentToken blacklists the contract address or a recipient, `transfer()` in `withdraw()` will revert. Funds become permanently locked in the internal `balances` ledger with no recovery mechanism (no admin sweep function, no emergency withdrawal alternative).

---

## Sweep 4: Access Control Patterns

### Permissionless Functions

**deposit()**: Anyone can create a deal. Validation is comprehensive:
- amount > 0, beneficiary != 0, arbiter != 0, deadline > block.timestamp
- threshold in [1, 100], feeBps in [0, 5000]
- operator validation conditional on feeBps > 0
- Deal uniqueness per (depositor, id) via `d.amount != 0 || d.settled`

**setOperatorRegistration()**: Anyone can register/deregister as operator. Self-service.

**withdraw()**: Anyone with non-zero balance can withdraw. CEI pattern (balance zeroed before transfer).

### Restricted Functions

**score()**: `msg.sender != d.arbiter` reverts. Correct per-deal access control.

**refund()**: Uses `deals[msg.sender][id]`, so only the depositor can refund their own deal. Implicit access control via mapping key.

### Missing Access Controls (none found)

All state-modifying functions have appropriate access control for the design intent. No unprotected setters, no missing modifiers.

---

## FINDINGS

---

## Finding [AC-1]: Fee-on-Transfer ERC20 Tokens Cause Accounting Insolvency

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A - no mitigations exist) | ✗5(N/A - not role-based) | ✗6(N/A)
**Rules Applied**: [R4:✗(evidence clear from code), R5:✓, R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103, L126-134, L151, L161

**Description**: The contract records `d.amount` as the full value passed to `transferFrom()` (L103) without verifying the actual amount received by the contract. If `paymentToken` is a fee-on-transfer token, the contract receives fewer tokens than recorded. When deals are settled and recipients withdraw, the internal `balances` ledger will hold credit for more tokens than the contract actually possesses. The last withdrawers will be unable to withdraw because `transfer()` will revert due to insufficient contract balance.

```solidity
// L103: Records full amount, but fee-on-transfer delivers less
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
// ...
d.amount = amount;  // L109: Stores full amount, not actual received
```

**Impact**: Insolvency of the contract's internal ledger. With N concurrent deals using a fee-on-transfer token, the deficit accumulates: each deal contributes `amount * feeRate` to the shortfall. Last withdrawer(s) permanently lose access to their credited funds. At worst-case operational parameters (e.g., 100 active deals * 1000 tokens * 1% transfer fee = 1000 tokens deficit), the impact scales linearly with protocol usage.

Severity assessed at: N_deals=100, avg_amount=1000 tokens, transfer_fee=1%, shortfall=1000 tokens. Impact: Medium (conditional fund loss -- requires specific token type). Likelihood: Medium (fee-on-transfer tokens exist: USDT on some chains, PAXG, deflationary tokens).

**Evidence**: [CODE] - L103 transferFrom uses `amount` parameter directly; L109 stores `amount` without balance-before/after check. No `balanceOf(address(this))` comparison anywhere in contract.

### Postcondition Analysis
**Postconditions Created**: Contract internal ledger exceeds actual token holdings; deficit grows with each deal.
**Postcondition Types**: BALANCE
**Who Benefits**: No one benefits -- this is a loss vector, not an exploit. However, early withdrawers get their full amount while late withdrawers are stuck.

---

## Finding [AC-2]: Reentrancy in deposit() via ERC777/Hookable Token Allows Double-Deposit Fund Loss

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A) | ✗5(N/A) | ✗6(N/A)
**Rules Applied**: [R4:✗(evidence clear from code trace), R5:✗(single entity per call), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no unsolicited tokens), R14:✗(no aggregate), R15:✗(no flash-loan precondition), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L100-113

**Description**: The `deposit()` function performs the external `transferFrom()` call at L103 BEFORE writing the deal struct fields (L106-113). The `DealExists` guard at L101 checks `d.amount != 0 || d.settled`. At the point of re-entry during the `transferFrom` callback (if `paymentToken` is ERC777 or has transfer hooks), `d.amount` is still 0 and `d.settled` is still false, so the guard passes.

```solidity
Deal storage d = deals[msg.sender][id];         // L100
if (d.amount != 0 || d.settled) revert DealExists();  // L101 - passes on re-entry

bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));  // L103 - EXTERNAL CALL
if (!ok) revert TokenTransferFailed();           // L104

d.beneficiary = beneficiary;                     // L106 - STATE WRITES AFTER CALL
// ...
d.amount = amount;                               // L109
```

A re-entrant call to `deposit()` with the same `(msg.sender, id)` would succeed because the guard has not yet been set. The second deposit's `transferFrom` would transfer tokens again. When the second call returns and writes the deal struct, it overwrites the first call's pending writes. When the first call resumes, it overwrites the second call's writes. The net effect: two `transferFrom` calls execute (2x tokens transferred in), but only one `d.amount` is recorded. The first transfer's tokens are permanently trapped in the contract with no accounting entry.

**Impact**: Direct fund loss for the depositor. The depositor loses the amount of one deposit permanently (tokens held by contract but not tracked in any deal or balance). No recovery mechanism exists (no admin sweep, no emergency function). Severity assessed at worst-case: depositor loses up to uint96 max (~79.2 billion token units) per re-entrant call.

Likelihood: Low-Medium. Requires paymentToken to be an ERC777 or hookable token. The contract deployer chooses paymentToken (immutable), so this is a deployment-time decision. If deployed with a hookable token, every depositor is at risk.

**Evidence**: [CODE] - L103 external call before L106-113 state writes. L101 guard checks `d.amount` which is 0 at time of re-entry.

### Postcondition Analysis
**Postconditions Created**: Tokens permanently trapped in contract with no ledger entry; contract holds more tokens than sum(balances) + sum(active deal amounts).
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: No one directly benefits (tokens are trapped, not stolen). However, if combined with a separate sweep/migration mechanism (none exists currently), the trapped tokens could be extracted.

---

## Finding [AC-3]: Arbiter Has Unconstrained Power to Route Funds -- Depositor's Sole Protection is Trust

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6 | (all completed)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✓, R11:✗(no external tokens), R13:✓, R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L118-140

**Description**: The arbiter has complete discretion over fund routing for any deal they are assigned to. By choosing `value >= threshold`, funds go to beneficiary+operator. By choosing `value = 0`, funds return to depositor. There are no on-chain constraints on the arbiter's scoring decision, no multi-sig requirement, no time-delay, and no appeal mechanism. The depositor's only protection is their initial choice of arbiter at deposit time.

This is a design choice, not a bug. The protocol is explicitly designed as a trust-based escrow where the arbiter is the judge. However, the following attack vectors exist within this design:

1. **Arbiter-beneficiary collusion**: Arbiter scores high regardless of performance, routing depositor's funds to beneficiary.
2. **Arbiter-depositor collusion**: Arbiter scores 0, returning funds to depositor despite beneficiary completing work.
3. **Arbiter front-running at deadline boundary**: Arbiter monitors mempool for depositor's refund() call when `block.timestamp` is near deadline, and front-runs with a score to prevent refund.

**Impact**: Per-deal fund routing is entirely at arbiter's discretion. Maximum impact per deal = full deal amount. However, this is the stated trust model -- depositor selects arbiter. No systemic risk beyond individual deal trust.

R13 Anti-Normalization check:
1. Who is harmed? Depositor (in collusion scenario 1) or beneficiary (in scenario 2).
2. Can they avoid it? YES -- depositor chooses arbiter; beneficiary can verify arbiter before accepting deal off-chain.
3. Is it documented? YES -- the protocol name ("ThresholdGated") and design context make the trust model clear.
4. Alternative design? Multi-arbiter voting, commit-reveal scoring -- but these add complexity. Design choice is reasonable for the use case.
5. Does the function fulfill its purpose? YES -- score() does what it says.

Verdict: Informational. This is the core trust assumption of the protocol, disclosed by design.

**Evidence**: [CODE] - L118-140 score() function, `value` parameter unconstrained uint8, no multi-sig or delay.

### Postcondition Analysis
**Postconditions Created**: Arbiter controls binary outcome (pass/fail) for any assigned deal.
**Postcondition Types**: ACCESS
**Who Benefits**: Colluding party (arbiter + beneficiary, or arbiter + depositor).

---

## Finding [AC-4]: Blacklistable ERC20 Tokens Can Permanently Lock Settled Funds

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A - no mitigations) | ✗5(N/A) | ✗6(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✓, R6:✗(no role), R8:✗(single-step), R9:✓, R10:✓, R11:✗(no unsolicited tokens), R13:✓, R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L157-163

**Description**: The `withdraw()` function (L157-163) transfers tokens to `msg.sender` via `paymentToken.transfer()`. If `paymentToken` is a blacklistable token (e.g., USDC, USDT) and either the contract address or the recipient address is blacklisted, the transfer will revert permanently. The function sets `balances[msg.sender] = 0` before attempting transfer (CEI pattern), but reverts the entire transaction on transfer failure, so the balance is restored. However, the user can never withdraw -- their funds are permanently locked in the contract's internal ledger.

```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;                    // L160
    bool ok = paymentToken.transfer(msg.sender, amount);  // L161 - reverts if blacklisted
    if (!ok) revert TokenTransferFailed();        // L162
    // On revert: balance restored (tx rolled back), but user can never succeed
}
```

There is no alternative withdrawal path (no `withdrawTo(address)`, no admin rescue function, no emergency withdrawal). If a user's address is blacklisted after funds are credited to their balance, those funds are permanently inaccessible.

**Impact**: Permanent fund lock for blacklisted addresses. No recovery mechanism. Applies to beneficiaries, operators, and depositors equally. Severity assessed at worst-case: a beneficiary receives a large deal settlement, then gets blacklisted -- entire balance locked forever.

R9 (Stranded Asset): No recovery path exists (no sweep, no admin rescue, no migration). If assets are held -> minimum Medium.

R13 Anti-Normalization:
1. Who is harmed? Any balance holder who gets blacklisted.
2. Can they avoid it? NO -- blacklisting is external and unilateral.
3. Documented? NO -- no mention of blacklist risk in code comments.
4. Alternative? Add `withdrawTo(address to)` function allowing withdrawal to a different address.

Likelihood: Low (requires specific token + blacklisting event). Impact: High (permanent fund loss with no recovery). Matrix: Medium.

**Evidence**: [CODE] - L157-163 withdraw() has no alternative recipient parameter. No admin/sweep function exists anywhere in the contract.

### Postcondition Analysis
**Postconditions Created**: Funds permanently locked in internal ledger with no extraction path.
**Postcondition Types**: BALANCE, STATE
**Who Benefits**: No one -- pure loss.

---

## Finding [AC-5]: No Zero-Address Validation on paymentToken in Constructor

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A) | ✗5(N/A) | ✗6(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✗(single fixed state), R11:✗(no external tokens), R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L68-70

**Description**: The constructor accepts `_paymentToken` without validating it is not `address(0)`:

```solidity
constructor(address _paymentToken) {
    paymentToken = IERC20(_paymentToken);  // No zero-address check
}
```

Since `paymentToken` is immutable, deploying with `address(0)` renders the contract permanently non-functional (all `deposit()` calls will revert at `transferFrom` to address(0)). While this is a deployment-time error and does not cause fund loss (no tokens can enter), it wastes deployment gas and requires redeployment.

**Impact**: Non-functional contract deployment. No fund loss possible (deposits revert). Gas waste for deployment.

**Evidence**: [CODE] - L68-70 constructor, no `require(_paymentToken != address(0))`.

### Precondition Analysis
**Missing Precondition**: `_paymentToken != address(0)` validation in constructor.
**Precondition Type**: STATE
**Why This Blocks**: Zero address has no code, so all external calls to it revert. Contract is dead on arrival.

---

## Finding [AC-6]: Depositor Cannot Cancel Deal Before Deadline if Arbiter is Unresponsive

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6 | (all completed)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✓, R11:✗(no external tokens), R13:✓, R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L143-154

**Description**: Once a deal is created, the depositor cannot cancel or reclaim funds until `block.timestamp > d.deadline`. If the arbiter becomes unresponsive (key loss, death, dispute), the depositor's funds are locked until the deadline passes. For deals with long deadlines (e.g., months or years -- uint32 allows up to year 2106), this creates a significant lockup period.

```solidity
function refund(bytes32 id) external {
    // ...
    if (block.timestamp <= d.deadline) revert DeadlineNotPassed();  // L147
    // Depositor must wait until deadline passes
}
```

There is no early cancellation mechanism, no mutual cancellation (depositor + arbiter agree), and no emergency escape hatch.

R13 Anti-Normalization:
1. Who is harmed? Depositor with funds locked.
2. Can they avoid it? Partially -- depositor sets the deadline, so they control lockup duration. But they cannot predict arbiter unresponsiveness.
3. Documented? Implicit in the deadline mechanism.
4. Alternative? Add mutual cancellation (arbiter + depositor both sign off) or emergency timeout.
5. Purpose fulfilled? YES -- deadline-based refund works as designed.

Verdict: Informational. The deadline refund mechanism is the intended safety valve. Depositors should set reasonable deadlines.

**Evidence**: [CODE] - L147 `block.timestamp <= d.deadline` blocks early refund. No cancel function exists.

### Postcondition Analysis
**Postconditions Created**: Depositor funds locked for up to `deadline - deposit_time` duration.
**Postcondition Types**: TIMING
**Who Benefits**: Potentially the beneficiary (extended time for arbiter to score favorably) or no one (if arbiter is truly gone).

---

## Finding [AC-7]: Operator Deregistration After Deal Creation Has No Effect on Existing Deals

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4 | ✗5(N/A - operator is passive) | ✗6(N/A - no preconditions)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✗(single fixed state), R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: N/A (not a vulnerability)
**Location**: ThresholdGatedDrainERC20.sol:L73-76, L95-98, L132-134

**Description**: An operator can call `setOperatorRegistration(false)` after a deal referencing them has been created. This has been analyzed as a potential attack vector. However:

1. Operator registration is ONLY checked at `deposit()` time (L97: `if (!registeredOperators[operator]) revert UnregisteredOperator()`)
2. At `score()` time, operator registration is NOT re-checked
3. Fee is still credited to `balances[d.operator]` at L133 regardless of registration status
4. Operator can still call `withdraw()` to claim fees regardless of registration status

The operator deregistering is a non-event for existing deals. Fees still accrue and are withdrawable. No fund loss, no DoS, no state inconsistency.

Evidence that would prove exploitable: operator deregistration changing score() behavior or blocking fee distribution. Checked L117-140: no reference to `registeredOperators` in score(). REFUTED.

**Evidence**: [CODE] - L117-140 score() function has no `registeredOperators` check. L132-134 credits fee unconditionally.

---

## Finding [AC-8]: Beneficiary and Arbiter Can Be the Same Address, Enabling Self-Dealing

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5,6 | (all completed)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✓, R8:✗(single-step), R10:✓, R13:✓, R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L79-115 (deposit validation)

**Description**: The `deposit()` function validates that `beneficiary != address(0)` and `arbiter != address(0)` but does not check that they are different addresses. A depositor can create a deal where `arbiter == beneficiary`. In this case, the arbiter can score their own deal favorably and receive the funds as beneficiary.

Similarly, `arbiter == depositor` is allowed, letting the depositor score their own deal (effectively a self-refund at any time before deadline, bypassing the deadline restriction on refund()).

```solidity
// No checks prevent:
// arbiter == beneficiary (arbiter scores, receives funds)
// arbiter == depositor (depositor can self-score to get funds back early)
// arbiter == operator (arbiter scores, receives fee)
// depositor == beneficiary (depositor sends to self on pass)
```

R13 Anti-Normalization:
1. Who is harmed? Potentially no one if depositor intends this. In a real-world escrow, the counterparty (off-chain beneficiary expecting fair arbitration) is harmed.
2. Can they avoid it? YES -- the deal parameters are visible on-chain. A beneficiary/counterparty can check deal terms before engaging.
3. Documented? No.
4. Alternative? Add `require(arbiter != beneficiary && arbiter != depositor)`. But this may be intentionally flexible.

Verdict: Informational. The protocol is permissionless and makes no claims about role separation. On-chain transparency allows counterparties to verify deal terms.

**Evidence**: [CODE] - L79-115 deposit() function, no cross-address uniqueness checks between beneficiary/arbiter/operator/depositor.

### Postcondition Analysis
**Postconditions Created**: Single entity controls both scoring and fund receipt.
**Postcondition Types**: ACCESS
**Who Benefits**: The self-dealing party (arbiter who is also beneficiary).

---

## Finding [AC-9]: Score Value Accepted Beyond Threshold Range (0-255 vs 1-100)

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2 | ✗3(N/A - not an attack) | ✗4(N/A) | ✗5(N/A) | ✗6(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role abuse), R8:✗(single-step), R10:✗(single fixed state), R13:✓, R14:✗(no aggregate), R15:✗(no flash-loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L118, L128

**Description**: The `score()` function accepts `value` as uint8 (0-255) but the `threshold` is constrained to [1, 100] at deposit time. Values 101-255 all pass the threshold check (`value >= d.threshold`) identically to value=100. There is no validation that `value <= 100` in `score()`.

```solidity
function score(address depositor, bytes32 id, uint8 value) external {  // L118: value 0-255
    // ...
    if (value >= d.threshold) {  // L128: threshold is 1-100
```

This has no security impact -- values above 100 behave identically to 100 (all pass threshold). However, it represents a minor spec inconsistency: the scoring "space" is 0-255 on-chain but semantically 0-100 per the threshold constraint.

**Impact**: None. Functional behavior is correct. Events emit the raw score value (L135), which could confuse off-chain consumers expecting 0-100 range.

**Evidence**: [CODE] - L93 constrains threshold to [1,100]; L118 accepts value as uint8 [0,255]; L128 comparison works correctly regardless.

---

## Chain Summary

| Finding | Postconditions Created | Postcondition Types | Missing Preconditions (if PARTIAL/REFUTED) | Precondition Types |
|---------|----------------------|---------------------|-------------------------------------------|-------------------|
| [AC-1] Fee-on-transfer insolvency | Internal ledger exceeds actual token holdings | BALANCE | - | - |
| [AC-2] Reentrancy in deposit() | Tokens trapped with no ledger entry | BALANCE, STATE | - | - |
| [AC-3] Arbiter unconstrained power | Arbiter controls binary fund routing | ACCESS | - | - |
| [AC-4] Blacklist fund lock | Funds permanently locked, no recovery | BALANCE, STATE | - | - |
| [AC-5] No zero-address on paymentToken | Non-functional contract | STATE | `_paymentToken != address(0)` | STATE |
| [AC-6] No early cancellation | Funds locked until deadline | TIMING | - | - |
| [AC-7] Operator deregistration (REFUTED) | None | - | N/A (not a vulnerability) | - |
| [AC-8] Same address for arbiter+beneficiary | Self-dealing access | ACCESS | - | - |
| [AC-9] Score value beyond range | None (informational) | - | - | - |
