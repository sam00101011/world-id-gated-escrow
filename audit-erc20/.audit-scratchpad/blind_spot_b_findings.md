# Blind Spot Scanner B: Guards, Visibility & Inheritance Findings

## CHECK 3: Admin Function Griefability

No admin/owner functions exist. The contract has no Ownable, AccessControl, or similar base. All access control is inline and function-specific. No griefability gaps identified.

| Admin Function | Preconditions | User-Manipulable? | Analyzed by Agent? | Finding ID |
|----------------|---------------|-------------------|-------------------|------------|
| N/A | N/A | N/A | N/A | N/A |

**Result**: No admin functions. CHECK 3: 0 gaps.

---

## CHECK 4: Permissionless Function Visibility Audit

| Function | Contract | Emits Events? | Modifies State? | Should Be Internal? | Analyzed? | Gap? |
|----------|----------|---------------|-----------------|---------------------|-----------|------|
| `setOperatorRegistration(bool)` | ThresholdGatedDrainERC20 | YES (OperatorRegistration) | YES (registeredOperators) | NO — must be external for self-registration | YES (breadth agents) | No new gap |
| `deposit(...)` | ThresholdGatedDrainERC20 | YES (DealCreated) | YES (deals) | NO | YES | FI-1, FI-2 |
| `score(...)` | ThresholdGatedDrainERC20 | YES (DealScored) | YES (deals, balances) | NO | YES | FI-10, FI-14 |
| `refund(bytes32)` | ThresholdGatedDrainERC20 | YES (DealRefunded) | YES (deals, balances) | NO | YES | FI-11 |
| `withdraw()` | ThresholdGatedDrainERC20 | YES (Withdrawal) | YES (balances) | NO | YES | FI-3 |
| `balanceOf(address)` | ThresholdGatedDrainERC20 | NO | NO (view) | NO | YES | N/A |

**Admin state-changing functions without events**: None — all state-modifying functions emit events.

**Key gap**: `deals` mapping is `private` with no getter. The `balances` mapping has `balanceOf()` exposing it, but there is no equivalent `dealOf()` or `getDeal()` function. Deal parameters (beneficiary, arbiter, threshold, deadline, feeBps, amount, settled) are unreadable on-chain by any external caller after deposit. This is identified as BLIND-B1.

**Result**: CHECK 4: 1 gap (BLIND-B1).

---

## CHECK 5: Inherited Capability Completeness

No inherited bases. The contract does not inherit from Pausable, Ownable, AccessControl, ReentrancyGuard, or any other base contract.

| Contract | Inherited Base | Capability Provided | Exposure Function Exists? | Finding ID |
|----------|---------------|--------------------|--------------------------:|------------|
| ThresholdGatedDrainERC20 | NONE | N/A | N/A | N/A |

**Result**: CHECK 5: 0 gaps.

---

## CHECK 5b: Override Safety

No inheritance hierarchy. No virtual functions. No overrides.

| Base Contract | Virtual Function | Overridden By | Base Modifiers | Override Modifiers | Modifier Dropped? |
|---------------|-----------------|---------------|----------------|-------------------|-------------------|
| NONE | N/A | N/A | N/A | N/A | N/A |

**Result**: CHECK 5b: 0 gaps.

---

## Additional Checks (prompted by prompt scope: "input validation gaps", "guard coverage")

### Guard Coverage for Same-State Writers

| Guard/Modifier | Applied To | NOT Applied To (same state writes) | Missing? |
|---------------|-----------|--------------------------------------|----------|
| `d.amount == 0` (MissingDeal) | score(), refund() | deposit() — but deposit creates the deal, so this is inapplicable | NO |
| `d.settled` (AlreadySettled) | score(), refund() | deposit() — deposit checks `d.settled` via DealExists guard | NO |
| Reentrancy guard (CEI) | withdraw() via CEI | deposit() — external call before state writes | YES — known as FI-1 |
| arbiter == msg.sender | score() | deposit() sets arbiter | N/A |
| block.timestamp checks | score() (deadline), refund() (deadline) | No other timestamp-gated functions | NO |

**deposit() vs withdraw() reentrancy guard asymmetry**: `withdraw()` correctly uses CEI (balance zeroed before transfer). `deposit()` does NOT use CEI — `transferFrom` called at L103, Deal struct written at L106-L112. This asymmetry is already FI-1. No new finding.

### Depositor/Arbiter Cross-Role Validation Gap

`deposit()` validates:
- `beneficiary != address(0)` (L90)
- `arbiter != address(0)` (L91)
- No check: `depositor (msg.sender) != arbiter`
- No check: `depositor (msg.sender) != beneficiary`

`AC-8` / FI-12 covers `arbiter == beneficiary`. But `depositor == arbiter` is NOT covered in any existing finding. This creates a self-scoring scenario identified as BLIND-B2.

---

## Findings

---

## Finding [BLIND-B1]: No Public Getter for `deals` Mapping — Deal Parameters Unverifiable On-Chain

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4 | ✗5(N/A — single contract) | ✗6(N/A — no role involved in the gap itself)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step read), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L23` (`deals` mapping declared private, no getter provided)
**Description**:
The `deals` mapping is declared `private` and no public getter function is provided. Once a depositor calls `deposit()`, the stored Deal struct (beneficiary, arbiter, operator, amount, deadline, feeBps, threshold, settled) is only readable via the `DealCreated` event — there is no on-chain function that returns a deal's parameters.

In contrast, the `balances` mapping — also declared `private` — has a corresponding `balanceOf(address)` view function at L167. The `registeredOperators` mapping has no getter either, but that state (whether an address is a registered operator) is emitted via `OperatorRegistration` events and can be inferred from `deposit()` reverting with `UnregisteredOperator`.

For the `deals` mapping, the lack of a getter means:
- An arbiter or beneficiary cannot on-chain confirm their assignment before score() is called
- A depositor cannot on-chain verify their deal was stored correctly (e.g., that the correct threshold and deadline were recorded)
- Smart contract integrators (automated arbiters, beneficiaries, or liquidation bots) cannot read deal state without relying exclusively on off-chain event indexing

**Impact**: Reduced transparency and composability. Smart contracts acting as arbiters or beneficiaries must maintain their own off-chain state or event logs. Any discrepancy between the emitted event and stored state is undetectable on-chain. No direct fund risk, but audit/verification tooling and integrators cannot read deal state.

**Evidence**:
```solidity
mapping(address => mapping(bytes32 => Deal)) private deals; // L23 — no getter
mapping(address => uint256) private balances;               // L24 — has balanceOf()
mapping(address => bool) private registeredOperators;       // L25 — no getter

function balanceOf(address account) external view returns (uint256) { // L167 — only balances exposed
    return balances[account];
}
// No dealOf(address depositor, bytes32 id) function exists
```

**Why breadth agents missed this**: Breadth agents analyzed economic security, token flows, and role authorization. The visibility gap on `deals` is orthogonal to the attack surface they explored — it is a transparency/composability concern that does not map to a direct exploit vector. Neither agent's template (TOKEN_FLOW_TRACING, SEMI_TRUSTED_ROLES, EXTERNAL_PRECONDITION_AUDIT) includes a check for mapping getter completeness.

---

## Finding [BLIND-B2]: Depositor Can Self-Assign as Arbiter — Self-Scoring Bypasses Escrow Guarantee

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4 | ✗5(N/A — single contract) | ✓6
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity — depositor controls their own deal), R6:✓, R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition created for third parties), R13:✓, R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L79-L115` (`deposit()` function)
**Description**:
`deposit()` validates that `arbiter != address(0)` (L91) but does NOT validate that `arbiter != msg.sender`. A depositor can assign themselves as the arbiter of their own deal.

When `depositor == arbiter`:
- The depositor calls `score(their_address, id, 0)` to fail the deal → `balances[depositor] += total` → they call `withdraw()` to retrieve their funds. This is a roundabout self-transfer that wastes gas but causes no fund loss.
- The depositor calls `score(their_address, id, 100)` to pass the deal → `balances[d.beneficiary] += beneficiaryAmount`. If `beneficiary` is also the depositor, they receive the funds minus any operator fee.

The escrow value proposition — "a neutral third party certifies whether a condition was met" — is entirely nullified when depositor and arbiter are the same address. The beneficiary (if a third party) would rely on the depositor-arbiter to score honestly, but the depositor can always fail the deal and recover their funds.

Existing finding FI-12 (AC-8) covers `arbiter == beneficiary`. The current finding covers `depositor == arbiter`, which is a distinct self-dealing vector affecting a different counterparty (the beneficiary rather than the depositor).

**Impact**: The escrow guarantee is broken for any deal where `depositor == arbiter`. The beneficiary's claim to funds depends entirely on the depositor-arbiter's good faith — there is no contractual enforcement. If used in a real business context where the beneficiary performs work in exchange for the escrowed funds, the depositor-arbiter can always fail the deal and reclaim their tokens.

**Evidence**:
```solidity
function deposit(..., address arbiter, ...) external {
    if (amount == 0) revert InvalidDeposit();
    if (beneficiary == address(0)) revert InvalidDeposit();
    if (arbiter == address(0)) revert InvalidDeposit();      // L91: only checks zero-address
    // No check: if (arbiter == msg.sender) revert InvalidDeposit();
    // No check: if (beneficiary == msg.sender) revert InvalidDeposit();
    ...
}

function score(address depositor, bytes32 id, uint8 value) external {
    ...
    if (msg.sender != d.arbiter) revert NotArbiter();   // L122: arbiter check
    // If depositor == d.arbiter, msg.sender == d.arbiter passes this check
    ...
    } else {
        balances[depositor] += total;  // L137: fail path returns funds to depositor
    }
}
```

**Why breadth agents missed this**: FI-12 (AC-8) analyzed the `arbiter == beneficiary` combination as a self-dealing scenario. The symmetric case of `depositor == arbiter` was not enumerated. The SEMI_TRUSTED_ROLES template focuses on what an arbiter can do once assigned — not on whether the same address can be depositor and arbiter simultaneously. The CHECK 4 permissionless function audit and cross-role validation was not part of either breadth agent's template coverage.

---

## Finding [BLIND-B3]: `withdraw()` External Call Precedes Event Emission — Misleading Ordering if Token Reverts Non-Standardly

**Verdict**: REFUTED
**Step Execution**: ✓1,2 | ✗3(not applicable — no state corruption risk)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens in the sense of side effects), R12:✗(no dangerous precondition), R13:✓, R14:✗, R15:✗, R16:✗]
**Severity**: N/A (REFUTED)
**Location**: `ThresholdGatedDrainERC20.sol:L157-L164`

**Precondition Analysis**
**Missing Precondition**: `withdraw()` emits `Withdrawal` AFTER confirming `ok == true` from `paymentToken.transfer()`. The event is only emitted on the success path. The balance is zeroed at L160 BEFORE the transfer at L161 (correct CEI). If the transfer reverts, the `revert TokenTransferFailed()` at L162 rolls back the balance zeroing — state is correctly restored. The event emission ordering is correct.

**Why REFUTED**: The event at L163 is only reachable when `ok == true` — transfer succeeded. No misleading event can be emitted for a failed transfer. The CEI pattern in `withdraw()` is correct. This candidate finding does not hold.

---

## Finding [BLIND-B4]: Missing Validation — No Maximum `deadline` Bound Allows Near-Permanent Fund Locking

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A — single entity, depositor's own funds) | ✗5(N/A — no role) | ✗6(N/A — single-step)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity — depositor's own deal), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗(no external tokens), R12:✗(no dangerous precondition for third parties), R13:✓, R14:✗(no aggregate variables), R15:✗, R16:✗]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L92` (`deposit()` deadline validation)
**Description**:
`deposit()` validates that `deadline > block.timestamp` (L92) but imposes no upper bound. The `deadline` field is `uint32`, allowing values up to `4294967295` (Unix timestamp for year 2106). A depositor can set `deadline = type(uint32).max`, effectively locking the deposited funds for ~80 years under the following scenario:

1. Depositor sets an effectively permanent deadline.
2. The assigned arbiter never calls `score()` (voluntarily or due to key loss, protocol abandonment, or if the arbiter address is a contract that stops functioning).
3. `refund()` requires `block.timestamp > d.deadline` — with a max-uint32 deadline, this is unreachable until year 2106.
4. Funds are permanently locked with no admin recovery path.

FI-11 (AC-6) notes that depositor funds are locked "until the full deadline duration" if the arbiter is unresponsive. However, FI-11 treats this as a design limitation about the refund window, not as a missing validation that should prevent unreasonably extreme deadlines. The absence of a maximum deadline check is the distinct gap here.

**Impact**: In an adversarial use case, a malicious third party who persuades a user to deposit with a specific arbiter and an extreme deadline can cause near-permanent fund locking. In an accidental use case, a UI bug or user error resulting in `type(uint32).max` deadline locks funds with no recourse. No direct theft, but fund inaccessibility equivalent to fund loss in practical terms.

**Evidence**:
```solidity
function deposit(..., uint32 deadline, ...) external {
    ...
    if (deadline <= block.timestamp) revert InvalidDeposit(); // L92: only checks > now
    // No upper bound check:
    // e.g., if (deadline > block.timestamp + 365 days) revert InvalidDeposit();
    ...
    d.deadline = deadline; // stored as-is
}

function refund(bytes32 id) external {
    ...
    if (block.timestamp <= d.deadline) revert DeadlineNotPassed(); // L147: must pass deadline
    // With deadline = type(uint32).max (~year 2106), this never passes
}
```

**Why breadth agents missed this**: FI-11 analyzed the "no early cancel" design choice, which treats the deadline mechanism as intentional. Neither breadth agent applied a boundary value check to the `deadline` parameter itself — they examined the semantic meaning of the deadline (score window vs refund window) rather than whether extreme values produce a permanently-locked state. CHECK 4 in the methodology calls for examining admin state changes without events and visibility gaps; the parameter range validation gap on `deadline` was not in either agent's template scope.

---

## Finding [BLIND-B5]: `score()` — `depositor` Parameter Accepts Any Address Including `address(0)` Without Explicit Validation

**Verdict**: REFUTED
**Step Execution**: ✓1,2 | ✗3(trace shows protection exists)
**Rules Applied**: [R4:✗(evidence clear), R5:✗, R6:✗, R8:✗, R10:✓, R11:✗, R12:✗, R13:✗, R14:✗, R15:✗, R16:✗]
**Severity**: N/A (REFUTED)

**Precondition Analysis**
**Missing Precondition**: A call to `score(address(0), anyId, value)` would read `deals[address(0)][anyId]`. Since no deal can be deposited by `address(0)` (an EOA cannot sign transactions from address(0)), this mapping entry is always zero-initialized. `d.amount == 0` → `MissingDeal()` revert at L120. The protection is implicit but effective. No finding warranted.

---

## Chain Summary

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| BLIND-B1 | L23 | `deals` mapping is private with no public getter; deal parameters unreadable on-chain | CONFIRMED | Informational | — | — |
| BLIND-B2 | L79-L115 | `deposit()` allows `arbiter == msg.sender`; depositor self-scores, nullifying escrow for beneficiary | CONFIRMED | Informational | — | ACCESS |
| BLIND-B3 | L157-L164 | (REFUTED) Event emission after transfer — correctly ordered; CEI pattern is sound | REFUTED | N/A | — | — |
| BLIND-B4 | L92 | No maximum deadline bound; `uint32.max` deadline locks funds until year 2106 | CONFIRMED | Informational | TIMING | TIMING |
| BLIND-B5 | L118-L120 | (REFUTED) `depositor == address(0)` in score() — implicitly protected by MissingDeal() check | REFUTED | N/A | — | — |
