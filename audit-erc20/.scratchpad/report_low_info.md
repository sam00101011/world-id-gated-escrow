## Low Findings

### [L-01] Token ABI Incompatibility Causes Full Protocol DoS [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L4-L7, L103, L161`
**Confidence**: HIGH (multiple agents confirmed, manual trace, deployment-time detectable)

**Description**:
The contract defines a custom `IERC20` interface in which both `transferFrom` and `transfer` are declared with a `bool` return value. Solidity 0.8's strict ABI decoder requires that if a function is declared `returns (bool)`, the called contract must return exactly 32 bytes containing a boolean. Tokens such as USDT (Ethereum mainnet) and some other widely-deployed ERC20 tokens return no data from transfer functions. When the Solidity ABI decoder receives zero-length return data for a function declared to return `bool`, it reverts before the `if (!ok)` check is ever reached, making every call to `deposit()` and `withdraw()` revert unconditionally.

A second vector is the "double-entry-point" token pattern: some tokens (e.g., TUSD) expose a proxy-plus-implementation architecture where the implementation contract's transfer functions have a different ABI signature than expected. In both cases, the failure is deterministic and universal — every user interaction with the protocol is broken as long as the incompatible token is the configured `paymentToken`. Because `paymentToken` is set immutably in the constructor and cannot be changed, a single bad deployment choice bricks the entire contract permanently.

The issue is mitigated by the fact that it becomes apparent immediately on the first deposit attempt, so a deployment to mainnet would expose the problem before significant value is locked.

**Impact**:
Complete, permanent denial of service for all protocol operations (`deposit`, `withdraw`). No funds can be deposited or withdrawn. If the token is configured at deployment with a non-bool-returning implementation, the contract is permanently non-functional. Any tokens that do get deposited (e.g., via a direct `transfer` to the contract address) become irrecoverable.

**PoC Result**:
Not executed (Low severity; Core mode verifies Medium+ only). Code trace confirms: Solidity 0.8 strict ABI decoding of a 0-byte return from `transferFrom` produces an EVM revert prior to the `if (!ok)` guard.

**Recommendation**:
Replace the custom `IERC20` interface and raw `bool ok = paymentToken.transfer(...)` calls with OpenZeppelin's `SafeERC20.safeTransfer` and `SafeERC20.safeTransferFrom`. The `SafeERC20` library handles tokens with missing return values, zero-length returns, and non-standard ABI, and is the industry-standard approach for production ERC20 token interaction.

```solidity
// Replace:
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();

// With:
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
using SafeERC20 for IERC20;
paymentToken.safeTransferFrom(msg.sender, address(this), uint256(amount));
```

---

### [L-02] ERC777 Deposit Reentrancy — Self-Attack via Same-ID Overwrite [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L100-L112`
**Confidence**: HIGH (depth agents traced full execution path with boundary analysis)

**Description**:
The `deposit()` function performs a token transfer before writing deal state, violating the Checks-Effects-Interactions pattern. The token transfer occurs at line 103 (`paymentToken.transferFrom(...)`), while the deal struct fields (`d.beneficiary`, `d.arbiter`, `d.amount`, etc.) are written at lines 106-112. ERC777 tokens fire a `tokensToSend` callback on the sender during `transferFrom`. This callback executes before any deal state has been written.

The existing guard at line 101 checks `d.amount != 0 || d.settled`, but at the moment the callback fires, `d.amount` is still 0 and `d.settled` is still false. An attacker who controls their own ERC777 hook can call `deposit()` again with the same `id` during the callback. This second call passes the `DealExists` check, initiates a second `transferFrom` (pulling tokens a second time), and then writes the inner deal parameters. When the outer call resumes, it overwrites those parameters with its own values. The result is that the depositor pays twice but the deal records only the outer call's parameters. The extra tokens transferred in the inner call are credited to the deal at its written `d.amount`, but since the outer call then overwrites `d.amount`, the extra tokens become permanently stranded in the contract with no accounting entry.

The attack is self-inflicted — only the depositor who controls their own ERC777 `tokensToSend` hook can execute it. Third-party exploitation is not possible because `tokensToSend` fires on `msg.sender` and deals are keyed by `msg.sender`, preventing cross-user manipulation.

**Impact**:
The depositor who triggers the reentrancy loses the tokens transferred in the inner call. Those tokens enter the contract but are not tracked in any `balances[]` entry, making them permanently unrecoverable. The net effect is loss of funds equal to the deposit amount, affecting only the depositor who misconfigures or is tricked into using an ERC777 token with a vulnerable `tokensToSend` hook.

**PoC Result**:
Not executed (Low severity; Core mode verifies Medium+ only). Code trace confirms the `DealExists` bypass: inner call sees `d.amount == 0` and `d.settled == false` → guard passes → second `transferFrom` executes → state written → outer call overwrites state.

**Recommendation**:
Apply the Checks-Effects-Interactions pattern: write all deal state before calling `transferFrom`, then verify the transfer succeeded.

```solidity
// BEFORE token transfer: write state
d.beneficiary = beneficiary;
d.arbiter = arbiter;
d.operator = operator;
d.amount = amount;
d.deadline = deadline;
d.feeBps = feeBps;
d.threshold = threshold;

// THEN perform the transfer
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
```

Alternatively, add a reentrancy guard (`nonReentrant` modifier from OpenZeppelin's `ReentrancyGuard`).

---

### [L-03] ERC777 Deposit DoS — Contract Lacks ERC1820 Recipient Registration [CONTESTED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L103`
**Confidence**: MEDIUM (contested — depends on specific ERC777 token implementation)

**Description**:
The ERC777 standard (EIP-777) specifies that when tokens are transferred to a recipient address, the token contract should check whether the recipient has registered an `IERC777Recipient` implementation via the ERC1820 registry. If the recipient is a contract and has not registered an `IERC777Recipient` interface, a strict ERC777 implementation will revert the transfer, treating the unregistered contract as an unsafe destination.

`ThresholdGatedDrainERC20` does not implement `IERC777Recipient` and does not register itself with the ERC1820 registry. If the configured `paymentToken` is an ERC777 token with strict recipient checking, every call to `deposit()` will revert at the `transferFrom` line because `address(this)` is an unregistered contract. This would render the entire deposit path non-functional for the lifetime of the deployment.

The finding is contested because ERC777 implementations vary in strictness. Many deployed ERC777 tokens do not enforce recipient registration for ERC20-style `transferFrom` calls, only for native ERC777 `send`. Tokens such as some versions of IMBTC and Compound's cDAI are ERC777, but their `transferFrom` implementations may not trigger the recipient hook. The actual impact depends entirely on the specific ERC777 token chosen.

**Impact**:
If the `paymentToken` is a strict ERC777 implementation that checks recipient registration on `transferFrom`, all deposit operations will revert unconditionally, creating a complete and permanent denial of service for deposits. The severity is Low because this requires a specific token choice by the deployer, and the strictness of ERC777 enforcement varies widely across deployed tokens.

**PoC Result**:
Not executed (Low/Contested severity). Analysis is based on the ERC777 standard specification and the contract's lack of `IERC777Recipient` implementation.

**Recommendation**:
If ERC777 tokens are a supported use case, implement `IERC777Recipient` and register the contract with the ERC1820 registry:

```solidity
import "@openzeppelin/contracts/token/ERC777/IERC777Recipient.sol";
import "@openzeppelin/contracts/utils/introspection/IERC1820Registry.sol";

IERC1820Registry(0x1820a4B7618BdE71Dce8cdc73aAB6C95905faD24)
    .setInterfaceImplementer(address(this), keccak256("ERC777TokensRecipient"), address(this));
```

Alternatively, document that ERC777 tokens are not supported as `paymentToken` and add a check or note in the deployment process. Using `SafeERC20.safeTransferFrom` (recommended in L-01) mitigates the non-bool-return issue but does not address the ERC777 recipient registration requirement.

---

### [L-04] Depositor Self-as-Arbiter and Arbiter-Operator Role Overlap [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L79-L115, L118-L140`
**Confidence**: HIGH (multiple agents confirmed, role analysis complete)

**Description**:
The `deposit()` function places no restrictions on the addresses assigned to the `arbiter` and `operator` roles relative to `msg.sender` or each other. Two specific configurations undermine the protocol's trust model:

**Depositor as Arbiter**: Nothing prevents `msg.sender` from setting `arbiter = msg.sender`. In this configuration the depositor becomes the sole judge of their own deal. The depositor can call `score()` at any time before the deadline, pass their own threshold, and immediately route funds to the beneficiary address of their choice — which could also be themselves. The escrow neutrality that the arbiter role is designed to provide is completely absent. While the beneficiary's rights are still honored (funds credited to `d.beneficiary`), the depositor controls the scoring outcome unilaterally, removing the independent third-party judgment the protocol implies.

**Arbiter as Operator**: Setting `arbiter == operator` creates a financial conflict of interest. The arbiter earns `feeBps` of the deal total when scoring PASS, and nothing when scoring FAIL. An arbiter who is also the operator has a direct monetary incentive to always issue a PASS score regardless of actual performance against the threshold. Over time this makes the threshold semantics meaningless, since the arbiter's scoring behavior is economically biased toward PASS.

**Impact**:
For depositor-as-arbiter: the escrow mechanism is neutralized, making the protocol function as a direct unilateral transfer rather than a threshold-gated escrow. Any beneficiary relying on the deal structure for protection has no recourse. For arbiter-as-operator: fee incentive bias corrupts the intended arbitration neutrality. Likelihood is Low because an informed counterparty would reject such deal configurations, but the contract does not prevent them.

**PoC Result**:
Not executed (Low severity). Code trace confirms no address equality checks between `msg.sender`, `arbiter`, and `operator` in the `deposit()` validation block (lines 88-98).

**Recommendation**:
Add explicit constraints to the `deposit()` validation block:

```solidity
if (arbiter == msg.sender) revert InvalidDeposit(); // prevent self-arbitration
if (operator != address(0) && operator == arbiter) revert InvalidOperator(); // prevent fee bias
```

Alternatively, document these constraints in the protocol's trust model and require off-chain enforcement. Adding on-chain checks is the more robust approach.

---

### [L-05] Arbiter Timing Manipulation — Deadline Asymmetry and Omission Grief [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L123, L147`
**Confidence**: HIGH (multiple agents confirmed the asymmetry; boundary analysis verified the 1-block exclusive window)

**Description**:
The deadline logic uses inconsistent comparison operators across the two functions that depend on it. In `score()` at line 123, the check is `block.timestamp > d.deadline` — the arbiter can score when `block.timestamp == d.deadline`. In `refund()` at line 147, the check is `block.timestamp <= d.deadline` — the depositor cannot claim a refund until `block.timestamp > d.deadline`. This means that at the exact moment when `block.timestamp == d.deadline`, the arbiter retains the exclusive ability to call `score()`, while the depositor's refund path remains locked.

This asymmetry creates a one-block window at the deadline where only the arbiter can act. An arbiter monitoring the mempool can observe a depositor's `refund()` transaction, and if it is submitted in the block where `block.timestamp == d.deadline`, the arbiter can front-run it with a `score()` call to force a particular outcome and preempt the refund.

Beyond the deadline-block asymmetry, the protocol imposes no cost or penalty on an arbiter who simply never calls `score()`. A malicious or non-cooperative arbiter can deliberately withhold scoring for the entire duration of the deal, keeping the depositor's funds locked until the deadline expires and the refund becomes available. For deals with long deadlines (see I-12), this can represent a significant period of fund lockup with no recourse for either the depositor or the beneficiary.

**Impact**:
Arbiter can front-run a depositor's refund attempt at the deadline block, forcing a specific score outcome at the last moment. Arbiter can also cause indefinite fund lockup until the deadline by simply refusing to score, with no on-chain consequence. Likelihood is Low for the front-run vector (requires mempool monitoring) and Medium for the omission vector (no technical barrier).

**PoC Result**:
Not executed (Low severity). Code trace confirms: `score()` guard is `>` (strict), `refund()` guard is `<=` (inclusive), creating an exclusive arbiter window at `block.timestamp == d.deadline`.

**Recommendation**:
Align the deadline comparison operators. The cleanest approach is to make both comparisons strict and consistent:

```solidity
// In score(): keep as-is or use >=
if (block.timestamp > d.deadline) revert DeadlinePassed();

// In refund(): change to strict greater-than
if (block.timestamp < d.deadline) revert DeadlineNotPassed(); // removes the == overlap
```

To address omission grief, consider adding an escrow timeout mechanism where the beneficiary can also trigger a refund or partial payment after a grace period, or require an arbiter bond that is slashed for non-participation.

---

### [L-06] Accumulated Balance May Exceed Per-Transaction Transfer Cap [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L157-L163`
**Confidence**: MEDIUM (identified via blind spot analysis; token-type dependent)

**Description**:
The `withdraw()` function transfers the entirety of `balances[msg.sender]` in a single token transfer with no option for partial withdrawal. Some ERC20 tokens impose per-transaction transfer caps — a maximum amount that can be moved in a single call. Examples include tokens with anti-whale mechanisms or governance tokens with transfer limits.

If a user's `balances[msg.sender]` exceeds such a cap — whether by accumulating proceeds from multiple deals, receiving fee distributions, or as the beneficiary of a large-value deal — the single `transfer` call in `withdraw()` will revert. The user is then unable to withdraw any of their funds, because there is no mechanism to withdraw a partial amount.

The contract's `balances` mapping accumulates credits additively: a user credited from multiple deal settlements has a single balance entry that grows with each credit. Once the accumulated balance exceeds the token's per-transaction cap, the user is permanently locked out of their funds (or locked until the token's cap is changed externally).

**Impact**:
User funds are permanently unwithdrawable if the accumulated balance exceeds the token's per-transaction transfer limit. The user cannot split the withdrawal into smaller amounts because there is no partial-withdrawal function. This is a denial-of-service on the withdrawal path for specific combinations of token choice and user credit accumulation. Impact is conditional on the specific `paymentToken` having a transfer cap.

**PoC Result**:
Not executed (Low severity). Code trace confirms `withdraw()` always calls `transfer(msg.sender, amount)` for the full balance with no partial withdrawal option.

**Recommendation**:
Add a `withdrawAmount(uint256 amount)` overload that allows partial withdrawal:

```solidity
function withdrawAmount(uint256 amount) external {
    if (balances[msg.sender] < amount) revert NoBalance();
    balances[msg.sender] -= amount;
    bool ok = paymentToken.transfer(msg.sender, amount);
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

This also improves usability for users who wish to withdraw only a portion of their accumulated balance for gas efficiency or other reasons.

---

### [L-07] Token Conservation Invariant Relies Solely on `d.settled` Boolean [CONFIRMED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L109, L125, L149`
**Confidence**: MEDIUM (identified via validation sweep; structural concern)

**Description**:
The protocol's token conservation invariant — that `sum(balances[all addresses]) == actual token balance held by the contract` — is enforced entirely by the `d.settled` boolean. The `d.amount` field is written at deposit and never cleared after settlement. A deal's tokens are credited to the appropriate `balances[]` entries in `score()` or `refund()`, and `d.settled = true` prevents double-execution of the settlement logic.

The invariant is valid and holds correctly in the current codebase. However, the structural approach of maintaining only a `settled` flag without zeroing `d.amount` creates fragility. If future modifications to the contract introduce any code path that reads `d.amount` after settlement to perform additional balance operations — an easy oversight in contract upgrades or feature additions — the non-zeroed `d.amount` could be used to credit balances a second time, breaking the conservation invariant and creating a double-spend path.

The current DealExists guard (`d.amount != 0 || d.settled`) also relies on `d.amount != 0` as a proxy for "deal was created." Since `d.amount` is never cleared, this sentinel remains valid indefinitely. However, combining two sentinels (`amount` and `settled`) for different lifecycle states, without zeroing either after use, means the contract's state machine is more complex to reason about than necessary.

**Impact**:
No direct vulnerability in the current implementation. The risk is structural: the implicit reliance on a single boolean as the conservation guard makes the contract more brittle against future code modifications. Any new code path that conditionally processes `d.amount` without checking `d.settled` could create a double-spend or accounting error. Severity is Low rather than Informational because the structural fragility has a meaningful probability of causing a real issue if the contract is extended.

**PoC Result**:
Not executed (Low severity; no current exploit path). The invariant holds under current code.

**Recommendation**:
Zero out `d.amount` after settlement in both `score()` and `refund()`, and update the `DealExists` check to rely solely on `d.settled` for the post-settlement state. A separate `d.created` boolean or checking that `d.arbiter != address(0)` can serve as the "deal was created" sentinel.

```solidity
// In score() and refund(), after processing:
d.amount = 0; // explicit zeroing prevents future accidental re-use

// Update DealExists check to use settled flag for the post-creation lifecycle
```

This makes the state transitions explicit and reduces the risk of future accounting bugs introduced by contract modification.

---

### [L-08] Destroyed Arbiter Contract Causes Deal Lockout — Extended via Extreme Deadline [UNVERIFIED]

**Severity**: Low
**Location**: `src/ThresholdGatedDrainERC20.sol:L118-L140, L143-L154, L85, L92, L110`
**Confidence**: MEDIUM (chain logic is sound; specific preconditions reduce likelihood)

**Description**:
This finding combines two individually informational issues into a Low-severity chain. The first component is that the `score()` function requires `msg.sender == d.arbiter` (line 122). If the arbiter address is a smart contract that is subsequently self-destructed, or otherwise becomes permanently incapable of initiating transactions, no address can ever satisfy this check. The `score()` function becomes permanently unreachable for that deal.

The second component is that the `refund()` function requires `block.timestamp > d.deadline` (line 147). The `deadline` field is `uint32`, supporting values up to approximately year 2106. The `deposit()` function only checks `deadline > block.timestamp`, with no upper bound. A depositor can therefore set a deadline of `uint32(type(uint32).max)` — approximately the year 2106 — at the time of deposit.

When these two conditions combine, the result is a deal with no viable exit path: `score()` is permanently blocked because the arbiter cannot transact, and `refund()` is blocked for approximately 80 years because the deadline is set to `uint32.max`. The depositor's funds are effectively permanently locked. Although the depositor controls both the arbiter choice and the deadline setting, the beneficiary and operator have no voice in these parameters and bear the risk alongside the depositor. In particular, a beneficiary whose performance legitimately earned a payout has no recourse if the arbiter is destroyed.

**Impact**:
Deal funds (up to `uint96` tokens, approximately $79 billion at standard token precision) are permanently inaccessible when an arbiter smart contract is destroyed and the deadline is set to near-maximum. The depositor, beneficiary, and operator all lose access to their respective claims. While the depositor partially controls both triggering conditions, the beneficiary is a victim without recourse. Likelihood is Low because it requires a destructible contract as arbiter and a near-maximum deadline — configurations a well-informed depositor would avoid, but the protocol does not prevent.

**PoC Result**:
Not verified via on-chain test (chain hypothesis; Low severity). Chain logic trace: destroyed arbiter → `score()` permanently reverts at `msg.sender != d.arbiter` → `refund()` permanently reverts at `block.timestamp <= d.deadline` for ~80 years → no exit path exists.

**Recommendation**:
Two independent fixes address the two components and together eliminate the combined chain:

1. **Maximum deadline cap**: Enforce a reasonable maximum deadline in `deposit()`, such as one year:
```solidity
if (deadline > block.timestamp + 365 days) revert InvalidDeposit();
```

2. **Emergency rescue path**: Add an admin-controlled or time-based rescue function for deals where the arbiter is permanently non-functional:
```solidity
// Example: allow governance to resolve stuck deals after a minimum waiting period
function rescueStuckDeal(address depositor, bytes32 id) external onlyGovernance { ... }
```

Either fix alone reduces the severity of its respective component. Implementing both eliminates the chain.

---

## Informational Findings

### [I-01] Arbiter Unilateral Power Over Fund Routing (By Design) [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L118-L140`
**Confidence**: HIGH (by-design behavior, confirmed)

**Description**:
The `score()` function grants the arbiter complete, unilateral authority over how deposited funds are routed. The arbiter submits a `value` parameter (line 118) that is compared against `d.threshold`. If `value >= d.threshold`, the full deal amount (minus operator fee) goes to the beneficiary. If `value < d.threshold`, the full amount is refunded to the depositor. There is no mechanism for the depositor or beneficiary to challenge, dispute, or appeal the arbiter's scoring decision.

This design places the protocol's integrity entirely in the arbiter's hands. The arbiter can score any deal in any way they choose, with no on-chain accountability. A dishonest arbiter can collude with either the depositor or beneficiary to extract value from the other party, demand payment outside the protocol as a condition of honest scoring, or simply score arbitrarily to satisfy personal preferences.

This is documented as a design choice: the protocol is built around a SEMI_TRUSTED arbiter model in which parties are expected to select arbiters they trust. Depositors implicitly accept this risk when they select the arbiter address at deal creation.

**Impact**:
The arbiter can route any deal's funds to any outcome, potentially at the expense of the other party. This is an inherent property of the protocol design, not a code defect. Parties should conduct due diligence on arbiter selection and understand that the protocol provides no on-chain protection against arbiter misconduct.

**Recommendation**:
Consider documenting the arbiter trust model prominently in user-facing materials. For higher-value deployments, consider requiring arbiters to post a bond that is slashed for scoring patterns inconsistent with independent third-party arbitration. A multi-arbiter panel or commit-reveal scoring mechanism would reduce the unilateral power of any single arbiter.

---

### [I-02] Operator Deregistration Has No Effect on Existing Deals (Snapshot Semantics) [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L73-L76, L95-L98, L132-L134`
**Confidence**: HIGH (multiple agents confirmed; depth analysis verified the snapshot storage pattern)

**Description**:
Operator registration is checked at deal creation time (`deposit()`) and the operator's address is stored in the deal struct. If an operator later calls `setOperatorRegistration(false)` to deregister themselves, this has no effect on any existing deal. The `score()` function at line 132-134 credits the fee to `d.operator` — the stored address — regardless of whether that address is still registered.

This is a snapshot semantics model: the operator's status at the time of the deal is what matters, not the operator's current registration status. While this is internally consistent, it means that operator deregistration provides no protection against fees being collected on in-flight deals. An operator who deregisters may expect to stop earning fees and stop having obligations, but they will continue to receive fee credits on all deals created before their deregistration.

Conversely, a depositor who creates a deal with a registered operator cannot rely on that registration remaining valid as a signal of the operator's willingness to service the deal. The deal may be scored and the operator fee credited to an address that is no longer functionally active.

**Impact**:
Operator deregistration does not prevent fee collection on pre-existing deals. Users who expect deregistration to immediately halt all operator activity may be surprised by this behavior. No financial harm results — fees are credited correctly per the original deal terms — but the semantics may violate user expectations, particularly if operators deregister in response to disputes or misbehavior.

**Recommendation**:
Document the snapshot semantics clearly in the protocol's documentation. If live re-validation of operator registration is desired, add a check in `score()`:

```solidity
if (fee > 0 && !registeredOperators[d.operator]) {
    // Either: redirect fee to depositor/beneficiary, or revert
    balances[depositor] += fee;
} else if (fee > 0) {
    balances[d.operator] += fee;
}
```

Consider whether the current snapshot semantics are the intended design. If so, make this explicit in comments.

---

### [I-03] Role Overlap: Depositor=Beneficiary and Operator=Beneficiary [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L79-L115`
**Confidence**: HIGH (confirmed; no security impact in current accounting model)

**Description**:
The `deposit()` function does not prevent the depositor from naming themselves as the beneficiary (`beneficiary = msg.sender`), nor does it prevent the operator from being set equal to the beneficiary. Both configurations are semantically unusual but do not create accounting errors — the internal `balances[]` mapping will simply credit the same address multiple times (once as beneficiary, once as depositor, once as operator), and the total remains consistent with the deposited amount.

In the depositor-equals-beneficiary case, the depositor creates a deal where they are also the eventual recipient of the payout on a PASS score. While this could represent a legitimate use case (e.g., a depositor using the escrow as a conditional savings mechanism with an external arbiter), it collapses the economic separation between the party funding the deal and the party benefiting from it.

In the operator-equals-beneficiary case, the operator earns both the escrow payout and the fee on a PASS outcome. This creates the same fee-incentive bias noted in L-04 for arbiter-as-operator, but from the operator-as-beneficiary direction.

**Impact**:
No direct financial harm in the current implementation — all credits sum correctly to the deposited amount. The concern is one of semantic role collapse: parties relying on role separation as a protocol-level guarantee will not find it enforced. Any downstream system or UI that assumes these roles are held by distinct parties may behave unexpectedly.

**Recommendation**:
If role separation is a protocol invariant, add validation checks in `deposit()`:

```solidity
if (beneficiary == msg.sender) revert InvalidDeposit(); // optional
if (feeBps > 0 && operator == beneficiary) revert InvalidOperator(); // optional
```

Alternatively, document that role overlap is permitted and let parties negotiate role assignments off-chain. The current code is not incorrect; the question is whether the design intent is to enforce separation.

---

### [I-04] Unsolicited Tokens and ETH Permanently Locked [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol` (contract-level)
**Confidence**: HIGH (confirmed; no receive/fallback; no sweep function)

**Description**:
The contract has no `receive()` or `fallback()` function. ETH sent to the contract via a regular call with value will revert. However, ETH can still reach the contract through two mechanisms that bypass the absence of a receive function: `SELFDESTRUCT` from another contract designating this contract as the beneficiary, or through coinbase rewards if the contract address is used as a miner/validator fee recipient. ETH received via these paths becomes permanently locked with no recovery mechanism.

For ERC20 tokens: the `balances` mapping tracks only tokens that entered through `deposit()`. Tokens sent directly to the contract address via a token's `transfer()` function bypass the protocol's accounting entirely and are not tracked in any user's balance. These tokens cannot be recovered because the contract has no sweep or recovery function, and `withdraw()` only moves amounts that appear in `balances[msg.sender]`.

**Impact**:
ETH or tokens received outside the protocol's intended flow are permanently locked. In practice, unsolicited token transfers to this contract are unlikely to be large in value. The risk is primarily from operational errors (e.g., a user accidentally sending tokens to the contract address) or token airdrop mechanisms that distribute to all holders of a reference token, which might include this contract. No user funds that entered via `deposit()` are at risk.

**Recommendation**:
Add an owner-controlled token rescue function for recovering both the `paymentToken` (only the unaccounted surplus) and any other ERC20 tokens:

```solidity
function rescueTokens(address token, address to, uint256 amount) external onlyOwner {
    if (token == address(paymentToken)) {
        // Only allow rescuing surplus above tracked balances
        uint256 tracked = totalTrackedBalance(); // sum of all balances entries
        uint256 actual = IERC20(token).balanceOf(address(this));
        require(amount <= actual - tracked, "Cannot rescue tracked funds");
    }
    IERC20(token).transfer(to, amount);
}
```

This allows recovery of genuinely lost tokens while preventing misuse to drain tracked user balances.

---

### [I-05] No Zero-Address Validation for `paymentToken` in Constructor [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L68-L70`
**Confidence**: HIGH (confirmed via static analysis)

**Description**:
The constructor accepts `_paymentToken` and stores it in the `paymentToken` immutable state variable without validating that the address is not `address(0)`. If the contract is deployed with `_paymentToken = address(0)`, every subsequent call to `deposit()` and `withdraw()` will attempt to call functions on `address(0)`, which is not a contract, and will silently return empty data. Solidity's strict ABI decoding will then revert these calls, making the contract permanently non-functional from deployment.

While a deployment with `address(0)` as the payment token would be discovered immediately on the first interaction, the `paymentToken` field is immutable — there is no way to correct it without redeploying the contract. Any tokens that were somehow deposited before the error was caught would be permanently locked.

**Impact**:
Deployment with `address(0)` as `paymentToken` results in a permanently non-functional contract. No funds can be deposited or withdrawn. The issue is detected immediately on first use, limiting the practical damage window. However, the lack of a guard means a deployment error is not caught at construction time.

**Recommendation**:
Add a zero-address check in the constructor:

```solidity
constructor(address _paymentToken) {
    if (_paymentToken == address(0)) revert InvalidDeposit();
    paymentToken = IERC20(_paymentToken);
}
```

---

### [I-06] Deal Slots Permanently Consumed — Non-Zeroed Amount After Settlement [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L109, L125, L149`
**Confidence**: HIGH (confirmed; depth analysis verified the dual-sentinel pattern)

**Description**:
Once a deal is created, the deal struct entry in `deals[depositor][id]` is never fully cleared. The `DealExists` guard at line 101 checks `d.amount != 0 || d.settled`. After settlement, `d.settled = true` prevents reuse, but `d.amount` retains the original deposit value. The combination of `amount != 0 && settled == true` means the slot is permanently occupied.

Callers cannot reuse the same `id` value for a new deal after the original deal settles, because the `DealExists` check will trigger on either the non-zero `amount` or the `settled` flag. Depositors who wish to create a replacement deal must choose a new `id`, which requires off-chain coordination and may be confusing in systems that derive `id` from deal parameters.

Additionally, off-chain accounting systems or indexers that read the `deals` mapping via storage probes will observe non-zero `d.amount` values on settled deals. Without also checking `d.settled`, such systems might double-count outstanding obligations or misrepresent the protocol's state.

**Impact**:
No on-chain security impact. The `d.settled` flag correctly prevents double-settlement. The concern is operational and integration-level: `id` values are permanently consumed, and the non-zero `d.amount` on settled deals is a potential source of confusion for off-chain tooling. Deal management systems should always check `d.settled` alongside `d.amount`.

**Recommendation**:
Zero out `d.amount` after settlement to make the deal's terminal state unambiguous and allow potential future reuse of the same `id`:

```solidity
// At the end of score() and refund():
d.amount = 0;
```

Note: this change also addresses the structural concern raised in L-07. If `d.amount = 0` after settlement, the `DealExists` guard would need adjustment (rely solely on `d.settled` for the "already settled" path and on `d.arbiter != address(0)` or a separate boolean for "was created").

---

### [I-07] Score Value Not Bounded to 0-100 — Event Data Quality [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L118, L128`
**Confidence**: HIGH (confirmed; depth analysis verified semantic equivalence of 101-255 with 100)

**Description**:
The `threshold` parameter at deal creation is validated to be in the range 1-100 (line 93: `threshold == 0 || threshold > 100`). However, the `value` parameter in `score()` is a `uint8` with no corresponding validation. A `uint8` can hold values from 0 to 255, and the contract accepts any value in this range.

For the pass/fail determination, values 101-255 are semantically equivalent to a score of 100 — any value above the maximum threshold of 100 will always result in a PASS. There is no functional difference between scoring `value = 100` and `value = 200`. However, the `DealScored` event at line 135 emits the raw `value` parameter, including any value in the 101-255 range. Off-chain systems consuming this event may misinterpret or fail to display these out-of-range values correctly, and the emitted data quality is reduced.

**Impact**:
No on-chain security or financial impact. The pass/fail logic operates correctly for any value in the `uint8` range. The informational concern is that event consumers receive raw scores outside the 0-100 range that the protocol's threshold model implies, potentially causing display or parsing issues in front-ends, indexers, and analytics systems.

**Recommendation**:
Validate the `value` parameter in `score()` to enforce the expected 0-100 range:

```solidity
if (value > 100) revert InvalidScore(); // or clamp: value = value > 100 ? 100 : value;
```

Alternatively, document that the arbiter may submit any `uint8` value and that values above the maximum configured threshold are treated as maximum-score submissions. Validation in `score()` is preferred for data quality.

---

### [I-08] Fee Rounds to Zero for Small Amounts Despite Non-Zero `feeBps` [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L129, L132-L134`
**Confidence**: HIGH (confirmed by multiple agents; integer division truncation is deterministic)

**Description**:
The fee calculation at line 129 uses integer division: `uint256 fee = total * uint256(d.feeBps) / 10_000`. When `total * d.feeBps < 10_000`, integer division truncates to zero. For example, a deal with `total = 99` tokens (in the token's smallest unit) and `feeBps = 100` (1%) would produce `fee = 99 * 100 / 10_000 = 0`. The operator registered for this deal earns nothing despite the deal being configured with a non-zero fee.

This creates a practical inconsistency: the protocol requires operator registration when `feeBps > 0` (lines 95-98), but does not guarantee that the operator actually earns anything. For tokens with high decimal precision (e.g., 18 decimals), deals involving small fractions of a token unit will systematically produce zero fees. The operator may have accepted the deal configuration expecting to earn fees but receives nothing.

The check `if (fee > 0)` at line 132 correctly handles the zero-fee case — it does not credit the operator with zero. The issue is behavioral transparency: depositors and operators may not be aware that their configured `feeBps` will produce no actual payment for small deal amounts.

**Impact**:
No fund loss or security impact. Operators earn less than configured in small-amount deals. For high-precision tokens (18 decimals), the threshold at which fees round to zero is `total < 10_000 / feeBps` in token base units — typically negligibly small. For 6-decimal tokens (e.g., USDC), the threshold is more practically relevant: a 1% fee on deals under 0.001 USDC rounds to zero.

**Recommendation**:
Add a minimum deal amount check in `deposit()`:

```solidity
if (feeBps > 0 && (uint256(amount) * uint256(feeBps)) < 10_000) revert InvalidDeposit();
```

This ensures that any deal with a non-zero fee configuration will produce a non-zero fee payment. Alternatively, document this rounding behavior in the protocol's fee structure description.

---

### [I-09] `DealScored` Event Omits Refund Amount on Fail Branch [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L138`
**Confidence**: HIGH (confirmed; event signature mismatch on fail branch)

**Description**:
The `DealScored` event is defined with parameters `beneficiaryAmount` and `operatorFee`. On a PASS score (line 135), both fields contain meaningful values: the amount credited to the beneficiary and the fee credited to the operator. On a FAIL score (line 138), both fields are emitted as `0, 0`, even though the depositor receives the full deal amount as a refund.

The event signature does not include a `depositorRefund` field, so the refund amount on a FAIL outcome is implicitly the deal's original `amount` — but this information is absent from the event. Off-chain systems that need to track refund flows must cross-reference the `DealCreated` event (which records `amount`) rather than reading the refund directly from `DealScored`. This creates an unnecessary join requirement in event-based accounting.

Additionally, if a dealing involves fee-on-transfer tokens (see H-01), the actual refunded amount may differ from the originally deposited amount. In that case, even cross-referencing `DealCreated` would give an inaccurate picture of the refund.

**Impact**:
No on-chain security impact. Off-chain event consumers receive incomplete information from `DealScored` on the fail branch: the depositor refund amount is not directly observable from the event, requiring additional context (cross-referencing `DealCreated`). This increases integration complexity.

**Recommendation**:
Modify the `DealScored` event to include the depositor refund amount, or emit a separate `DealRefundedByScoringFail` event on the fail branch:

```solidity
// Option 1: Update event to include depositor amount
event DealScored(
    address indexed depositor,
    bytes32 indexed id,
    uint8   score,
    bool    passed,
    uint256 beneficiaryAmount,
    uint256 operatorFee,
    uint256 depositorRefundAmount  // 0 on pass, total on fail
);

// In score(), fail branch:
emit DealScored(depositor, id, value, false, 0, 0, total);
```

---

### [I-10] No On-Chain Deal State Getter — Private Mapping Limits Integrations [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L23`
**Confidence**: HIGH (confirmed; `deals` mapping is private with no view accessor)

**Description**:
The `deals` mapping is declared `private` at line 23. There is no public `getDeal()` view function that would allow external contracts or off-chain tools to query the full state of a deal by `(depositor, id)`. The only on-chain state observable for a given account is the `balances[account]` value via the public `balanceOf()` function (line 167).

To determine deal parameters, settlement status, deadline, threshold, or any other deal field, external parties must either replay event history from `DealCreated`, `DealScored`, and `DealRefunded` events, or use low-level storage slot probing with knowledge of the contract's storage layout. Neither approach is straightforward for smart contract integrators who need to read deal state in real time.

This limitation affects any protocol that wishes to build on top of `ThresholdGatedDrainERC20` — for example, an insurance protocol that checks whether a deal has settled, or a DeFi integration that uses outstanding deal amounts as collateral. Without a public getter, composability is significantly reduced.

**Impact**:
No security impact. Reduced composability and integration complexity. Off-chain tools must rely on event replay for deal state, which is unreliable in the face of chain reorganizations and indexer delays. Smart contract integrations are prevented from reading deal state entirely.

**Recommendation**:
Add a public view function returning the full deal struct or key fields:

```solidity
function getDeal(address depositor, bytes32 id) external view returns (
    address beneficiary,
    address arbiter,
    address operator,
    uint96  amount,
    uint32  deadline,
    uint16  feeBps,
    uint8   threshold,
    bool    settled
) {
    Deal storage d = deals[depositor][id];
    return (d.beneficiary, d.arbiter, d.operator, d.amount, d.deadline, d.feeBps, d.threshold, d.settled);
}
```

---

### [I-11] Operator Field Stored Without Validation When `feeBps=0` [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L95-L98, L108`
**Confidence**: HIGH (confirmed via validation sweep)

**Description**:
Operator validation in `deposit()` is conditional on `feeBps > 0` (lines 95-98). When `feeBps == 0`, the operator address is stored in the deal struct (line 108 sets `d.operator = operator`) without any validation: `operator` can be `address(0)`, an unregistered address, or any arbitrary value. Since `feeBps == 0` means the fee is zero, the operator field has no economic role and its value is never used.

The `score()` function at lines 132-134 only credits the operator when `fee > 0`. Since `fee = total * 0 / 10_000 = 0` when `feeBps == 0`, the stored `d.operator` address is never used in `score()` either. The operator field in zero-fee deals is entirely dead data.

This is not a security vulnerability — the dead data is never acted upon — but it is a potential source of confusion for off-chain systems that read `d.operator` from storage and assume it represents an active, validated party in the deal.

**Impact**:
No security or financial impact. Off-chain indexers and event consumers may misinterpret the `operator` field in zero-fee deals as a meaningful participant, when it is actually unchecked and non-functional. The `DealCreated` event emits the unvalidated operator address, potentially providing misleading information.

**Recommendation**:
Either enforce `operator = address(0)` when `feeBps == 0`, or skip storing the operator field entirely for zero-fee deals:

```solidity
if (feeBps == 0) {
    d.operator = address(0); // explicit zero for zero-fee deals
} else {
    d.operator = operator;
}
```

Alternatively, update the `DealCreated` event to clarify when the operator field is meaningful.

---

### [I-12] No Maximum Deadline Enforced — Near-Infinite Deal Lock Possible [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L85, L92, L110`
**Confidence**: HIGH (confirmed; uint32 range analysis complete)

**Description**:
The `deadline` parameter in `deposit()` is validated only to be greater than `block.timestamp` (line 92: `deadline <= block.timestamp` reverts). There is no upper bound. The `deadline` field is `uint32`, supporting values up to `4294967295` — approximately the year 2106. A depositor can legitimately set a deadline 80 years in the future.

A deal with an 80-year deadline means that if the arbiter fails to score (or cannot score, as in L-08), the depositor cannot reclaim their funds via `refund()` for 80 years. While the depositor controls the deadline at creation time and bears the primary responsibility for an excessively long deadline, the beneficiary and operator also have interests in the deal and may not be aware of the extreme deadline when they agree to participate.

Additionally, a `uint32` deadline of exactly `type(uint32).max` (4294967295, ~year 2106) would overflow if code attempted to add any constant to it for comparison purposes. While no such addition exists in the current code, it is a latent footgun for future modifications.

**Impact**:
Informational under current conditions: a depositor who sets an extreme deadline does so knowingly, and the contract behaves correctly. The concern is elevated to Low in combination with a destroyed arbiter (see L-08). Standalone, the issue is a documentation and UX concern: users should understand the deadline controls their refund window, and an excessively long deadline is self-inflicted.

**Recommendation**:
Add a maximum deadline constraint in `deposit()`:

```solidity
if (deadline > block.timestamp + 365 days) revert InvalidDeposit();
```

This limits the maximum lock duration to one year without restricting legitimate use cases. The specific limit can be adjusted based on the protocol's intended use case.

---

### [I-13] Depositor Access Control in `refund()` Is Implicit via Mapping Key [CONFIRMED]

**Severity**: Informational
**Location**: `src/ThresholdGatedDrainERC20.sol:L143-L154`
**Confidence**: HIGH (confirmed; no explicit caller check)

**Description**:
The `refund()` function at line 144 accesses `deals[msg.sender][id]`. Because the `deals` mapping is keyed by depositor address, and `msg.sender` is used as the first key, only the original depositor can access their own deal's entry. If any other address calls `refund()` with the same `id`, they will access `deals[their_address][id]`, which will be an empty struct with `d.amount == 0`, and the call will revert with `MissingDeal`.

This is functionally correct — only the depositor can trigger a refund for their deal. However, the access control is implicit (a side effect of the mapping structure) rather than explicit (a guard like `require(msg.sender == d.depositor)`). There is no stored `d.depositor` field and no explicit "caller must be depositor" check in the function body.

For code readability and auditability, implicit access control via data structure is generally considered lower quality than explicit role-based access control. A reader unfamiliar with the two-key mapping design might not immediately understand why depositor exclusivity is guaranteed. This matters particularly as the codebase grows or is reviewed by external parties.

**Impact**:
No security vulnerability. The implicit access control correctly restricts `refund()` to the original depositor. The concern is code quality and documentation: the access control mechanism is non-obvious to readers and may be inadvertently broken if the mapping structure is changed in a future version (e.g., if a single-key mapping or struct array is introduced).

**Recommendation**:
Add a comment explaining the implicit access control, or add an explicit assertion for clarity:

```solidity
function refund(bytes32 id) external {
    // Access control: deals[msg.sender][id] implicitly restricts to original depositor.
    // Only msg.sender's own deals are readable; any other caller sees an empty slot.
    Deal storage d = deals[msg.sender][id];
    ...
}
```

Alternatively, store the depositor address in the deal struct and add an explicit check, which also enables future use cases like transferring deal ownership.
