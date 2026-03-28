# Blind Spot Scanner C — Role Lifecycle, Capability Exposure, Reachability
# Agent: BLIND-C
# Source: ThresholdGatedDrainERC20.sol
# Checks: 6 (Role Lifecycle), 7 (Inherited Capability Exposure), 8 (Function Reachability)

---

## CHECK 6: Role Lifecycle Completeness

### Analysis Summary
- **Arbiter**: Set at deposit time (L106-L107), immutable per-deal. No revocation. Deal expires at `deadline` — natural lifecycle boundary. Constraint: `arbiter != address(0)` enforced at L91.
- **Operator**: Self-registers/deregisters via `setOperatorRegistration()`. Lifecycle complete. Registration state cached at deposit time (RE-4/U-9 already covers this).
- **No AccessControl, no grantRole/revokeRole** — confirmed by modifiers.md and contract source.
- **Role overlap checks performed**: arbiter ≠ depositor NOT enforced (RE-3/U-5); arbiter ≠ arbiter(operator) NOT enforced (NEW — BLIND-C1); beneficiary ≠ depositor NOT enforced (RE-6/U-10).

### New Findings from CHECK 6

---

## Finding [BLIND-C1]: Arbiter and Operator Role Identity Overlap Creates Biased Scoring Incentive

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(single-step deposit sets both) | ✓7,8
**Rules Applied**: [R4:✗(evidence clear)], [R5:✓], [R6:✓], [R8:✗(single-step)], [R10:✓], [R11:✗(no external tokens)], [R12:✗(no dangerous precondition state exploitable permissionlessly)], [R13:✓], [R14:✗(no aggregate variables)], [R15:✗(no flash-loan-accessible state)], [R16:✗(no oracle dependency)]
**Severity**: Low
**Location**: `ThresholdGatedDrainERC20.sol:L79-L115 (deposit), L118-L140 (score)`
**Description**: The `deposit()` function imposes no constraint preventing the same address from being both the `arbiter` and the `operator` in a single deal. The arbiter controls the scoring outcome via `score()` at L118-L140. When `value >= d.threshold`, the beneficiary is paid and the operator accumulates a fee (`balances[d.operator] += fee` at L133). If `arbiter == operator`, the arbiter has a direct financial incentive to score the deal as passing regardless of the beneficiary's actual performance: scoring "pass" earns the arbiter the operator fee, while scoring "fail" earns nothing (funds return to depositor). This inverts the arbiter's expected neutrality.

The depositor may or may not be aware of this overlap when accepting the deal terms. A malicious operator can simply register as an operator and offer to act as arbiter for deals, then always score "pass" to collect the fee.

**Impact**: A depositor who intends to use an independent arbiter may unknowingly use one that is also the fee-collecting operator. The arbiter's incentive to award a fee to themselves biases scoring outcomes away from neutrality. Direct financial loss to depositor occurs when a passing score is awarded for genuinely below-threshold performance. Severity is Low rather than Medium because: (a) the depositor controls deal terms at creation, (b) the depositor can observe that arbiter == operator before accepting, and (c) no funds are stolen from a third party — only the depositor, who created the deal, is affected.

**Evidence**:
```solidity
// L95-L98: No check that operator != arbiter
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
// L106-L107: arbiter and operator stored without overlap constraint
d.arbiter = arbiter;
d.operator = operator;

// L122: Only the stored arbiter can score
if (msg.sender != d.arbiter) revert NotArbiter();

// L132-L134: Arbiter (if == operator) earns the fee by scoring "pass"
if (fee > 0) {
    balances[d.operator] += fee;
}
```

### Precondition Analysis
**Missing Precondition**: The depositor must use the same address as both arbiter and operator. This can be arranged by the operator who advertises as both arbiter and fee-collector.
**Precondition Type**: ACCESS
**Why This Blocks**: The depositor controls deal creation and sets both fields. A vigilant depositor who checks `arbiter == operator` before depositing can avoid this. The risk is social/informational rather than a protocol enforcement failure.

---

## Finding [BLIND-C2]: Arbiters That Are Destroyed Contracts Cause Permanent Deal Lockout Until Deadline

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(single-step) | ✓7
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✓], [R8:✗(single-step)], [R10:✓], [R11:✗(no external tokens)], [R12:✗(no dangerous precondition)], [R13:✓], [R14:✗(no aggregate variables)], [R15:✗(no flash-loan-accessible)], [R16:✗(no oracle dependency)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L118-L140 (score), L143-L154 (refund)`
**Description**: The `arbiter` stored in a deal at L107 may be a smart contract address. There is no restriction preventing a contract address from being designated as arbiter. The `score()` function's access control (`if (msg.sender != d.arbiter) revert NotArbiter()` at L122) requires `msg.sender == d.arbiter`. If the arbiter is a smart contract, it must call `score()` directly or via a delegated call.

If the arbiter contract is self-destructed (via `selfdestruct`) or upgraded in a way that removes the ability to call `score()`, the deal becomes permanently unscorable. The only recovery path is `refund()` after the deadline passes (L143-L154). This is structurally identical to the arbiter omission grief scenario in RE-9/U-6, but the mechanism is a destroyed contract rather than inaction.

This finding is rated Informational because: (a) the depositor controls which address serves as arbiter and bears the risk of choosing a mutable contract; (b) the refund path is always available post-deadline; (c) selfdestruct has been deprecated on EVM mainnets in recent EIPs. The scenario is a design-level consideration, not a novel exploit vector.

**Impact**: Funds locked in the deal are not lost permanently — `refund()` is available after `deadline`. The impact is the same as RE-9 (arbiter omission grief): funds are time-locked until the deadline. No fund loss occurs.

**Evidence**:
```solidity
// L91: arbiter cannot be address(0) but CAN be a contract address
if (arbiter == address(0)) revert InvalidDeposit();

// L122: score() requires msg.sender == d.arbiter
// A destroyed contract cannot satisfy this condition
if (msg.sender != d.arbiter) revert NotArbiter();

// L147: refund() is the fallback after deadline
if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
```

---

## CHECK 7: Inherited Capability Exposure Gaps

### Analysis Summary
Contract `ThresholdGatedDrainERC20` has no base contracts or inheritance (`contract ThresholdGatedDrainERC20 {` at L9). No `is` keyword present. The only external interface is `IERC20` (L4-L7), used solely for typing `paymentToken` — no inherited functions, no virtual overrides.

**Result: N/A — no inherited capabilities to audit.**

---

## CHECK 8: Function Reachability Audit

### Analysis Summary

All 6 external functions and the constructor are reachable:

| Function | Reachable | Caller | Notes |
|----------|-----------|--------|-------|
| constructor | Once at deploy | Deployer | Stores paymentToken immutable |
| setOperatorRegistration | Always | Any address (self-registers) | No access guard |
| deposit | Always (with valid params) | Any address | 6 input guards |
| score | Arbiter only (per-deal) | `d.arbiter` | 4 guards |
| refund | Depositor only, post-deadline | `msg.sender` matching deal key | 3 guards |
| withdraw | Any address with balance | Any | 1 guard |
| balanceOf | Always (view) | Any | No guard |

No internal or private functions exist beyond storage layout (no dead code). No unreachable branches identified.

### New Findings from CHECK 8

---

## Finding [BLIND-C3]: No On-Chain Deal State Getter — Depositor Cannot Verify Deal Parameters After Creation

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A — no exploit path) | ✓5
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✗(single-step)], [R10:✗(single fixed state)], [R11:✗(no external tokens)], [R12:✗(no dangerous precondition)], [R13:✗(not design-related)], [R14:✗(no aggregate variables)], [R15:✗(no flash-loan-accessible)], [R16:✗(no oracle dependency)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L23 (deals mapping, private)`
**Description**: The `deals` mapping is declared `private` at L23. No public getter or `getDeal()` view function is provided. The only way to query the full parameters of a created deal on-chain is to replay the `DealCreated` event emitted at L114 or read contract storage via `eth_getStorageAt` using the correct slot derivation.

This means that:
1. Depositors and beneficiaries cannot verify current deal parameters on-chain without event replay or off-chain indexing.
2. Contracts integrating with this protocol cannot read deal state (arbiter, threshold, deadline, amount) to build decision logic.
3. Arbiters cannot on-chain verify which deal they are scoring (they must trust off-chain inputs or event data for the `depositor` and `id` arguments to `score()`).

The `balanceOf()` view at L167 provides access to pending withdrawal balances but nothing about deal state.

**Impact**: No direct fund loss. Integration complexity is increased. Off-chain reliance on event indexing introduces a data availability risk (indexer unavailability, reorg) in production usage. Severity is Informational as this is a UX and integrator concern, not an exploitable security vulnerability.

**Evidence**:
```solidity
// L23: deals mapping is private — no auto-generated getter
mapping(address => mapping(bytes32 => Deal)) private deals;

// L167-L169: Only balanceOf() is provided as a view function
function balanceOf(address account) external view returns (uint256) {
    return balances[account];
}
// No getDeal(), no getDeadline(), no isSettled() etc.
```

---

## Finding [BLIND-C4]: Operator Address Can Equal Beneficiary Address — Double Credit to Single Address Without Protocol Awareness

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(single-step) | ✓7
**Rules Applied**: [R4:✗(evidence clear)], [R5:✓], [R6:✗(no role conflict — design choice)], [R8:✗(single-step)], [R10:✓], [R11:✗(no external tokens)], [R12:✗(no dangerous precondition)], [R13:✓], [R14:✗(no aggregate variables)], [R15:✗(no flash-loan-accessible)], [R16:✗(no oracle dependency)]
**Severity**: Informational
**Location**: `ThresholdGatedDrainERC20.sol:L79-L115 (deposit), L128-L134 (score fee distribution)`
**Description**: The `deposit()` function imposes no constraint that `operator != beneficiary`. When a deal passes (score value >= threshold), the scoring logic at L128-L134 adds `beneficiaryAmount` to `balances[d.beneficiary]` and `fee` to `balances[d.operator]`. If `operator == beneficiary`, both credits accumulate to the same `balances` entry — effectively the beneficiary receives `total` (the full deal amount) rather than `total - fee`.

This is a design observation: the protocol correctly handles this arithmetic (no over-payment beyond `total`), but a depositor intending to pay a separate operator fee may inadvertently configure a deal where the beneficiary and operator are the same party, resulting in the beneficiary capturing 100% of the deal amount. The depositor bears this risk. There is no fund loss for the protocol — the invariant `sum(all credits) == d.amount` holds.

Separately, `operator == depositor` is also unchecked: if the depositor is also the operator, a failed score (value < threshold) returns funds to `balances[depositor]`, AND in past passing deals the depositor-operator already collected fees. This creates a potential self-dealing arrangement where the depositor uses themselves as operator to recover fees on passing deals. Again, no fund loss — the depositor is spending their own funds.

**Impact**: Informational — no external party loses funds. The deal amount is always correctly distributed. The concern is that the semantics of "fee paid to independent operator" can be circumvented by address overlap, potentially deceiving a beneficiary about the fee structure of a deal.

**Evidence**:
```solidity
// No check in deposit() that operator != beneficiary
d.beneficiary = beneficiary; // L106
d.operator = operator;        // L108

// L128-L134: Both credits go to balances[]
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount;  // L131
if (fee > 0) {
    balances[d.operator] += fee;               // L133 — same address if overlap
}
// Result: balances[beneficiary] == total (beneficiaryAmount + fee) when operator == beneficiary
```

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| BLIND-C1 | L79-L115, L118-L140 | No arbiter != operator check; arbiter has financial incentive to score "pass" | CONFIRMED | Low | ACCESS (depositor sets both roles at creation) | STATE (biased scoring; depositor loses if arbiter=operator scores pass on below-threshold work) |
| BLIND-C2 | L118-L140, L143-L154 | Arbiter as destructible contract; no contract-arbiter guard | CONFIRMED | Informational | ACCESS (depositor chose contract arbiter) | TIMING (deal locked until deadline; refund available) |
| BLIND-C3 | L23, L167-L169 | deals mapping private; no getDeal() view function | CONFIRMED | Informational | — (design-level omission) | EXTERNAL (integrator/depositor cannot query deal state on-chain) |
| BLIND-C4 | L79-L115, L128-L134 | No operator != beneficiary check; credits sum to total for same address | CONFIRMED | Informational | ACCESS (depositor sets operator and beneficiary) | BALANCE (beneficiary captures full amount when operator==beneficiary; no protocol loss) |
