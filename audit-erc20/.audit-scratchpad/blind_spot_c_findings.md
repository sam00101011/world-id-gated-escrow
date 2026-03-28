# Blind Spot Scanner C — Role Lifecycle, Capability Exposure & Reachability

> Scanner C: Checks 6 (Role Lifecycle), 7 (Inherited Capability Exposure), 8 (Function Reachability)
> Source: ThresholdGatedDrainERC20.sol
> Excluded findings: FI-1 through FI-14 (see findings_inventory.md)

---

## CHECK 6 Results — Role Lifecycle Completeness

| Role | Grant Function | Revoke Function | Revoke Exists? | Circular Dependency? | Finding? |
|------|---------------|-----------------|----------------|---------------------|----------|
| Operator | setOperatorRegistration(true) | setOperatorRegistration(false) | YES (self-only) | NO | BLIND-C1 (see below) |
| Depositor | deposit() (implicit, msg.sender key) | N/A | N/A | NO | None |
| Arbiter | deposit() (set in d.arbiter) | None — irrevocable per deal | NO | NO | BLIND-C2 (see below) |
| Beneficiary | deposit() (set in d.beneficiary) | None — irrevocable per deal | NO | NO | BLIND-C2 (see below) |

**New finding from CHECK 6:**
- Operator self-revocation works but leaves FI-8 (fees still route to deregistered operator) — already known.
- Arbiter and beneficiary assignment at deposit time is irrevocable with no correction path. The depositor cannot change either role after deposit. The only recourse is waiting for the deadline to expire and calling refund() — but ONLY if the arbiter has not already scored.

**Key lifecycle gap — BLIND-C1**: There is no admin-level forced revocation of operator registration. Any address can self-register as an operator and any depositor can use them. If a malicious operator address is used in many deals and the depositor community wants to collectively revoke it, they have no on-chain mechanism. Only the operator themselves can deregister. This is a design constraint, not a code bug, but creates a permanent fee-routing risk when an operator is compromised and does NOT self-deregister.

---

## CHECK 7 Results — Inherited Capability Exposure Gaps

The contract inherits from NO base contracts — it is a standalone contract with no OpenZeppelin or other inherited bases. There are no internal functions inherited from base contracts that could be unreachable.

| Base Contract | Internal Function | Purpose | Called by Any In-Scope Function? | Externally Reachable? | Gap? |
|---------------|------------------|---------|----------------------------------|----------------------|------|
| (none) | N/A | N/A | N/A | N/A | NONE |

CHECK 7 produces no findings.

---

## CHECK 8 Results — Function Reachability Audit

| Function | Contract | Reachable in Production? | Dead Code? | Notes |
|----------|----------|-------------------------|------------|-------|
| setOperatorRegistration(bool) | ThresholdGatedDrainERC20 | YES | NO | Always callable |
| deposit(...) | ThresholdGatedDrainERC20 | YES | NO | Always callable |
| score(address,bytes32,uint8) | ThresholdGatedDrainERC20 | YES (arbiter only) | NO | Arbiter-gated |
| refund(bytes32) | ThresholdGatedDrainERC20 | YES (depositor only, post-deadline) | NO | Time-gated |
| withdraw() | ThresholdGatedDrainERC20 | YES (balance holder only) | NO | Balance-gated |
| balanceOf(address) | ThresholdGatedDrainERC20 | YES | NO | Pure view |

**No unreachable functions or dead code detected.**

**Specific reachability analysis — refund() edge case**: `refund()` requires `block.timestamp > d.deadline`. Since uint32 deadline has a max value of 4294967295 (year 2106), a depositor who sets `deadline = type(uint32).max` would lock funds until year 2106. This is user-controllable (depositor chose the deadline) and not a code bug.

**Specific reachability analysis — score() with depositor=address(0)**: Calling `score(address(0), id, value)` looks up `deals[address(0)][id]` which has `amount == 0` by default → MissingDeal revert. No attack vector.

**New finding from CHECK 8 — BLIND-C3**: The `balanceOf()` view function at L167 returns `balances[account]` (internal credit ledger), NOT `paymentToken.balanceOf(address(this))`. The function name `balanceOf` is the standard ERC20 interface function name. External integrators or off-chain consumers that query `ThresholdGatedDrainERC20.balanceOf(someAddress)` expecting this contract's ERC20 token balance will instead receive the internal credits ledger value — which is a completely different quantity. This creates a naming confusion risk for integrators.

---

## Findings

---

## Finding [BLIND-C1]: Operator Role Has No Admin-Level Forced Revocation — Compromised Operator Cannot Be Removed by Anyone Else

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A — no role hierarchy, no bidirectional role) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity — no N-entity system), R6:✗(no opposing role holder), R8:✗(single-step setter), R10:✓, R11:✗(no external tokens in this finding), R12:✓, R13:✓, R14:✗(no co-dependent limits), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L73-76, L95-98

**Description**:
The operator registration system is entirely self-managed. Any address can call `setOperatorRegistration(true)` to self-register and `setOperatorRegistration(false)` to self-deregister. There is no admin, owner, or governance function that can forcibly revoke an operator's registration. If an operator's private key is compromised, or if an operator is acting maliciously (e.g., colluding with depositors to route fees to attacker-controlled addresses), no on-chain mechanism exists to forcibly remove them from the registry. New deposits cannot be forced to avoid a compromised operator, but since operators are chosen by depositors at deposit time, this primarily affects new deal creation rather than existing deals.

The only consequence for existing deals is already captured in FI-8: deregistration has no effect on existing deals. But the inverse gap — no forced revocation — means a compromised operator key cannot be removed by any other party. The operator must deregister themselves, which a compromised key owner would not do.

**Impact**:
- If an operator's key is compromised, new depositors who attempt to use that operator will have their deal fees routed to the attacker. Depositors must independently check whether an operator they intend to use is trustworthy, with no on-chain revocation backstop.
- No mechanism to quarantine a known-malicious operator from receiving future deal fees.
- Likelihood: Low (requires compromised operator key AND depositors failing to notice)
- Impact: Low (fee amounts only, capped at 50% of deal value; depositor must have actively chosen this operator)

**Evidence**:
```solidity
// L73-76: Only self-registration, no admin override
function setOperatorRegistration(bool enabled) external {
    registeredOperators[msg.sender] = enabled;
    emit OperatorRegistration(msg.sender, enabled);
}

// L95-98: Depositor's choice of operator gated only by self-registration
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}
```

### Postcondition Analysis
**Postconditions Created**: Compromised operator address remains registered until self-revocation; new deals can be created using compromised operator
**Postcondition Types**: ACCESS
**Who Benefits**: Attacker who has acquired operator key

---

## Finding [BLIND-C2]: Arbiter and Beneficiary Roles Are Irrevocably Fixed at Deposit — No Correction Path Before Scoring

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A — arbiter is semi-trusted by design, bidirectional impact already noted in FI-10/FI-11) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single deal context), R6:✓, R8:✗(single-step assignment), R10:✓, R11:✗(no external token interaction), R12:✗(no dangerous state created — role is locked, not dangerous), R13:✓, R14:✗(no independently settable limits), R15:✗, R16:✗]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L79-115 (deposit), L118-140 (score)

**Description**:
The `deposit()` function assigns `d.arbiter` and `d.beneficiary` once and these fields are never updatable. No function exists to modify arbiter or beneficiary after a deal is created. If the depositor:
1. Made a typo in the beneficiary address (funds would go to wrong address if deal passes)
2. Discovers the arbiter is compromised or colluding immediately after deposit
3. Needs to replace the arbiter due to unavailability before the deadline

The ONLY recovery mechanism is to wait until `block.timestamp > d.deadline` and call `refund()`. However, this requires the arbiter to NOT have scored the deal in the interim. An arbiter who knows they are about to be replaced could front-run the deadline by scoring immediately. A depositor with a compromised arbiter has a race condition: they must wait for the deadline but the arbiter can score at any time before it.

The breadth agents covered arbiter unresponsiveness (FI-11) and arbiter unconstrained scoring (FI-10), but neither finding addressed the specific combination of: (a) arbiter compromise discovered post-deposit, combined with (b) arbiter's ability to score immediately before deadline to defeat the depositor's refund plan.

Note: This finding is distinct from FI-11 (unresponsive arbiter) in that FI-11 covers the case where the arbiter DOES NOTHING, while this finding covers the case where the arbiter acts IMMEDIATELY AND ADVERSARIALLY in response to the depositor attempting recovery.

**Impact**:
- If an arbiter is discovered to be malicious after deposit, the depositor cannot prevent them from scoring the deal in favor of the beneficiary at any time before the deadline.
- In the worst case (arbiter scores just as depositor discovers compromise), depositor loses the full deal amount minus any fee to the beneficiary.
- This is partially mitigated by the depositor's own choice of arbiter and the expectation that arbiter trust is established off-chain.
- R13: The function name and design imply a safety valve (refund after deadline) but the implementation does not protect against an adversarially reactive arbiter.

**Evidence**:
```solidity
// L106-112: Arbiter and beneficiary set once, never modified
d.beneficiary = beneficiary;
d.arbiter = arbiter;
d.operator = operator;
d.amount = amount;
d.deadline = deadline;
d.feeBps = feeBps;
d.threshold = threshold;
// No updateArbiter(), updateBeneficiary(), or cancelDeal() function exists

// L122-123: Arbiter can score at any time before deadline
if (msg.sender != d.arbiter) revert NotArbiter();
if (block.timestamp > d.deadline) revert DeadlinePassed();
```

### Precondition Analysis
**Missing Precondition**: Deal must be active (not yet settled) AND depositor must discover compromise within deadline window
**Precondition Type**: TIMING, ACCESS
**Why This Blocks**: The attack only applies if the arbiter acts after the depositor suspects compromise but before the deadline

### Postcondition Analysis
**Postconditions Created**: Adversarially-acted-upon deal is settled with funds routed to beneficiary; depositor has no recourse
**Postcondition Types**: STATE, BALANCE
**Who Benefits**: Compromised arbiter + beneficiary

---

## Finding [BLIND-C3]: `balanceOf()` Name Conflicts with ERC20 Standard — Returns Internal Credits, Not Token Balance

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3 | ✗4(N/A — no economic precondition analysis needed for naming issue) | ✓5
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single function), R6:✗(no role involved), R8:✗(single-step), R10:✓, R11:✗(not a token transfer issue), R12:✗(no dangerous state), R13:✓, R14:✗, R15:✗, R16:✗]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L167-169

**Description**:
The `balanceOf(address account)` view function at L167 returns `balances[account]` — the internal credit ledger that tracks how much each address can withdraw via `withdraw()`. This function has the exact same signature as the standard ERC20 `balanceOf(address)` function (defined in IERC20 at L5-7 of the same file). However, the returned value is NOT the token balance of the contract — it is the internal credits owed to that address.

The actual token balance of the contract is `paymentToken.balanceOf(address(this))` (queried on the external token), while `ThresholdGatedDrainERC20.balanceOf(account)` returns the internal ledger value. These differ by the sum of all pending balances. An integrator or monitoring tool that queries `ThresholdGatedDrainERC20.balanceOf(address(this))` expecting total deposited funds would receive the contract's internal credits owed to itself (always 0 since the contract does not score itself), rather than the total token balance.

This naming coincidence is particularly risky because:
1. The contract imports and exposes `IERC20` which defines `balanceOf` — same interface method name
2. Off-chain tooling (etherscan, dune, subgraphs) may auto-detect the `balanceOf(address)` signature and treat this contract as an ERC20 token, displaying misleading token balances
3. Auditors and integrators may confuse the internal credit balance with the actual token holdings

**Impact**:
- Off-chain monitoring tools may misread the contract's financial state
- Integrators building on top of ThresholdGatedDrainERC20 could use incorrect balance accounting
- No direct fund-loss vector but creates confusion for monitoring, analytics, and protocol composability

**Evidence**:
```solidity
// L4-7: IERC20 defines balanceOf-like interface (note: not explicitly, but ERC20 standard includes it)
// L21: paymentToken is IERC20 — any ERC20 has balanceOf
IERC20 public immutable paymentToken;

// L167-169: Same function name as ERC20 standard, different semantics
function balanceOf(address account) external view returns (uint256) {
    return balances[account]; // Returns internal credit, NOT paymentToken.balanceOf(address(this))
}
// To get actual token holdings: paymentToken.balanceOf(address(this))
// These values diverge immediately after any deposit (before any settlement)
```

---

## Finding [BLIND-C4]: Settled Deal Slot Permanently Burned — No ID Reuse After Settlement

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single slot), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✗, R12:✗, R13:✓, R14:✗, R15:✗, R16:✗]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L100-101, L125, L149

**Description**:
After a deal is settled (via `score()` or `refund()`), the Deal struct's `amount` field is NEVER cleared. Both settlement functions (`score()` at L125 and `refund()` at L149) set `d.settled = true` but do not zero out `d.amount`. The `DealExists` guard at L101 checks `d.amount != 0 || d.settled` — both conditions remain true permanently after settlement.

This means the `(depositor, id)` pair is permanently consumed. The same depositor can never create a new deal with the same `id`, even after the prior deal is fully settled and all funds withdrawn. The slot is burned forever.

For most use cases this is not a problem (the depositor simply chooses a new id). However, for integrators or wrapping contracts that use deterministic ID schemes (e.g., `id = keccak256(abi.encode(projectName, round))` where round numbers might repeat), this creates a permanent block on slot reuse. Additionally, the perpetually non-zero `d.amount` in settled deals means the deals mapping never shrinks and the gas cost of checking a settled slot is identical to checking an active slot.

Storage gas implication: Every settled deal occupies 3+ storage slots permanently (`beneficiary`+`arbiter`+`operator` packed, `amount`+`deadline`+`feeBps`+`threshold`+`settled` packed), with no way to reclaim them via storage refunds.

**Impact**:
- Integrators using predictable IDs cannot reuse deal IDs after settlement; must track consumed IDs off-chain
- No storage reclaim mechanism; each deal permanently occupies storage
- No direct fund risk but creates unexpected behavior for protocol wrappers

**Evidence**:
```solidity
// L100-101: DealExists guard — checks both conditions
Deal storage d = deals[msg.sender][id];
if (d.amount != 0 || d.settled) revert DealExists();  // Never cleared post-settlement

// L125: score() sets settled but leaves amount
d.settled = true;
uint256 total = uint256(d.amount);  // d.amount remains non-zero

// L149-150: refund() same — settled=true, amount stays
d.settled = true;
uint96 amt = d.amount;  // d.amount remains non-zero
// Missing: d.amount = 0; (would allow slot reuse AND reclaim storage gas)
```

---

## Finding [BLIND-C5]: `score()` Emits Incorrect `operatorFee` = 0 in Event When feeBps > 0 But Fee Rounds to Zero

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role for this specific path), R8:✗(single-step), R10:✓, R11:✗, R12:✗, R13:✓, R14:✗, R15:✗, R16:✗]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L128-138

**Description**:
When `score()` settles a deal with `value >= threshold`, the fee is computed as `total * feeBps / 10_000`. Due to integer truncation (FI-9), this can evaluate to 0 even when `feeBps > 0`. When `fee == 0`, the code emits:

```solidity
emit DealScored(depositor, id, value, true, beneficiaryAmount, fee);
// where fee = 0 even though feeBps > 0
```

The emitted `operatorFee = 0` is accurate for the internal ledger (no balance credited to operator). However, the event omits the information that a non-zero fee rate was configured but truncated. Off-chain consumers monitoring `DealScored` events who see `operatorFee = 0` would have no way to distinguish between:
1. A deal with `feeBps == 0` (no fee intended)
2. A deal with `feeBps > 0` but amount so small that fee truncated to zero

This makes the event semantics ambiguous for analytics tools, fee reconciliation systems, and operator accounting. An operator expecting payment who queries events will see `operatorFee = 0` with no indication that a fee was configured.

The breadth agent FI-9 identified the fee truncation but focused on the balance accounting impact. The event emission aspect — where `DealCreated` includes `feeBps` but `DealScored` emits `operatorFee = 0` for truncated fees — creates off-chain accounting ambiguity that FI-9 did not address.

**Impact**:
- Operators cannot reliably audit their fee income from events alone; they must cross-reference `DealCreated` feeBps values against `DealScored` operatorFee values
- Analytics and monitoring tools may undercount operator compensation expectations
- No on-chain fund risk; purely off-chain informational ambiguity

**Evidence**:
```solidity
// L128-135: fee can be 0 when feeBps > 0 (truncation)
if (value >= d.threshold) {
    uint256 fee = total * uint256(d.feeBps) / 10_000;  // = 0 when amount < 10_000/feeBps
    uint256 beneficiaryAmount = total - fee;
    balances[d.beneficiary] += beneficiaryAmount;
    if (fee > 0) {
        balances[d.operator] += fee;
    }
    emit DealScored(depositor, id, value, true, beneficiaryAmount, fee);  // fee=0 but feeBps>0
}
```

---

## Chain Summary (MANDATORY)

| Finding ID | Location | Root Cause (1-line) | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|---------------------|---------|----------|-------------------|--------------------|
| BLIND-C1 | L73-76, L95-98 | Operator self-registration has no admin-level forced revocation; compromised operator remains registered indefinitely | CONFIRMED | Low | ACCESS | ACCESS |
| BLIND-C2 | L79-115, L118-140 | Arbiter and beneficiary are irrevocably set at deposit; no correction path before scoring allows adversarially reactive arbiter to front-run depositor's deadline-refund plan | CONFIRMED | Low | TIMING, ACCESS | STATE, BALANCE |
| BLIND-C3 | L167-169 | `balanceOf()` function name matches ERC20 standard but returns internal credit ledger, not actual token balance — naming conflict misleads integrators and off-chain tooling | CONFIRMED | Informational | — | — |
| BLIND-C4 | L100-101, L125, L149 | Settled deal amount field never zeroed; (depositor, id) slot permanently burned; no storage reclaim and no ID reuse after settlement | CONFIRMED | Informational | — | STATE |
| BLIND-C5 | L128-138 | DealScored event emits operatorFee=0 when feeBps>0 but fee truncates to zero; off-chain consumers cannot distinguish zero-fee deals from truncated-fee deals | CONFIRMED | Informational | — | — |

---

## Why Breadth Agents Missed These

- **BLIND-C1**: Breadth agents analyzed operator deregistration effects (FI-8) but analyzed the scenario from the perspective of "deregistration has no effect on existing deals." They did not analyze the inverse: no forced revocation from outside. CHECK 6's specific methodology of asking "can a role holder block their own removal, and can anyone else remove them?" surfaced this gap.

- **BLIND-C2**: Breadth agents covered arbiter power (FI-10) and arbiter unresponsiveness (FI-11) as separate findings. Neither agent analyzed the adversarially REACTIVE arbiter scenario where the arbiter scores immediately upon detecting that the depositor intends to wait for the deadline and refund. The combination of irrevocable arbiter assignment + time-before-deadline scoring window creates a race condition not captured by either existing finding.

- **BLIND-C3**: Breadth agents focused on the `balanceOf` function as a view function returning internal accounting (correct). Neither agent noted the naming collision with ERC20's `balanceOf` standard and the integrator/tooling implications. This was visible only when doing the systematic function reachability audit (CHECK 8) with explicit attention to function names.

- **BLIND-C4**: The attack_surface.md notes item 6 ("Settled deal slot reuse: After settling, deal struct retains data") as an observation but it was never filed as a finding. Breadth agents treated the slot-burn as expected behavior without considering the storage gas and ID-reuse implications for integrators.

- **BLIND-C5**: FI-9 analyzed fee truncation from a balance-accounting perspective. The event emission aspect — that `DealScored` emits `operatorFee = 0` without any way for off-chain consumers to distinguish zero-fee-by-config from zero-fee-by-truncation — was not examined by either breadth agent.
