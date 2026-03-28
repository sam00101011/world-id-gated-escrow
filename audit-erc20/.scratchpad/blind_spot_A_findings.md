# Blind Spot Scanner A — Findings
# Focus: External Token Coverage (R11), Parameter Edge Cases

---

## CHECK 1: External Token Coverage — R11 5-Dimension Audit

### R11 Dimension Cross-Reference

| Dimension | Finding ID | Coverage Status |
|-----------|-----------|----------------|
| 1. Unsolicited direct transfer | U-11 (TF-6) | COVERED |
| 2. Fee-on-transfer | U-1 (TF-1) | COVERED |
| 3. Rebasing token | U-2 (TF-2) | COVERED |
| 4. Blocklist / pause | U-3 (TF-4) | COVERED |
| 5. Reentrancy hook (ERC777) | U-7 (TF-5) | COVERED (PARTIAL) |
| 6. Double-entry-point proxy token | **NONE** | **NOT COVERED** → BLIND-A1 |
| 7. All-or-nothing withdraw on accumulated balance vs. per-tx transfer cap | **NONE** | **NOT COVERED** → BLIND-A2 |
| 8. Fee rounds-to-zero griefing of operator | **NONE** | **NOT COVERED** → BLIND-A3 |
| 9. Non-EOA beneficiary/operator: funds credited to non-withdrawable contract | **NONE** | **NOT COVERED** → BLIND-A4 |

## CHECK 2: Governance-Changeable Parameter Coverage
N/A — All parameters are per-deal, immutable after deposit(). No governance-changeable parameters exist.

## CHECK 2b: Native Value in Loops (msg.value) — N/A
Contract does not use ETH directly.

## CHECK 2c: Unbounded Return Data (returnbomb) — N/A
Contract uses high-level IERC20 calls only, not low-level `.call()`.

## CHECK 2d: Relay/Meta-tx Gas Griefing — N/A
No relay or meta-tx patterns.

---

## Finding [BLIND-A1]: Double-Entry-Point Token Compatibility — Contract Interacts With Proxy Address But Tokens Move Via Implementation Address

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(single token type) | ✗6(no role — token property)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single token), R6:✗(no role), R8:✗(single-step deposit), R10:✓, R11:✓, R12:✗(no dangerous state), R13:✗(not design-related), R14:✗(no aggregate setters), R15:✗(no flash-loan path), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L21, L68-L70, L103, L161

**Description**:
The `paymentToken` immutable is set once in the constructor and used for all `transferFrom` and `transfer` calls. Tokens with a double-entry-point architecture (e.g., Synthetix SNX proxy/implementation pair, TUSD, cUSDC implementation) have two distinct contract addresses that both operate on the same underlying balance. If `paymentToken` is set to Address A (the proxy) but the token's underlying implementation is later upgraded or re-pointed to Address B, all `transferFrom` calls continue targeting Address A. Depending on the proxy architecture, this may succeed silently (proxy delegates) or fail entirely (if the proxy is deprecated). Additionally, if a depositor holds approvals at the implementation address rather than the proxy, `transferFrom` via the proxy reverts, permanently blocking deposit for that user even though their token balance is correct.

No finding in the existing inventory analyzed this token architecture variant. The breadth agents focused on fee-on-transfer, rebasing, ERC777, and blocklist, all of which operate on a single canonical address. Double-entry-point tokens were not examined.

**Impact**:
- If `paymentToken` proxy is deprecated/repointed: all `transferFrom` and `transfer` calls revert. Full contract DoS (all deposits and withdrawals blocked), functionally equivalent to U-4 (non-bool DoS) but triggered by an external token governance action rather than ABI incompatibility.
- If a depositor approved only the implementation address: that depositor cannot call `deposit()` — their specific operations are blocked while the rest of the contract continues working.
- If an implementation upgrade moves token balances: `withdraw()` via the proxy could transfer from a stale storage location, crediting wrong amounts.
**Evidence**:
```solidity
// L21 — single immutable address, no proxy-awareness
IERC20 public immutable paymentToken;

// L68-L70 — set once, never updatable
constructor(address _paymentToken) {
    paymentToken = IERC20(_paymentToken);
}

// L103 — all deposits via this single address
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));

// L161 — all withdrawals via this single address
bool ok = paymentToken.transfer(msg.sender, amount);
```

### Postcondition Analysis
**Postconditions Created**: If proxy is deprecated → full DoS; if approval mismatch → per-depositor deposit blockage
**Postcondition Types**: EXTERNAL, BALANCE
**Who Benefits**: No attacker benefit. Impact is operational disruption to legitimate users.

---

## Finding [BLIND-A2]: Accumulated Balance Exceeds Per-Transaction Transfer Cap — Operator Cannot Withdraw

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(single token) | ✗6(no role — token property)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity withdrawal), R6:✗(no role), R8:✓, R10:✓, R11:✓, R12:✗(no dangerous precondition beyond token type), R13:✗(not design-related), R14:✓, R15:✗(no flash-loan path), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L157-L163

**Description**:
`withdraw()` performs a single `paymentToken.transfer(msg.sender, amount)` where `amount` is the entire accumulated `balances[msg.sender]`. There is no partial withdrawal mechanism. An operator or beneficiary that participates in many deals accumulates a growing `balances[addr]` entry. Some ERC20 tokens implement per-transaction transfer caps (e.g., anti-whale mechanisms on launch tokens, or bridged tokens with daily limits). If `balances[msg.sender]` exceeds such a cap, the single `transfer` call reverts with `TokenTransferFailed`, and the user can never withdraw — there is no way to split the withdrawal into smaller chunks.

The breadth agents examined the `withdraw()` function for reentrancy (CEI pattern — correct) and return-value checking (correct), but did not analyze the scenario where the transfer amount itself is the source of failure. The findings inventory notes that `balances[operator]` can grow across many deals (RE-4, U-9) but does not analyze the withdrawal path failure mode from accumulated amounts.

**Impact**:
- A high-volume operator accumulating fees from many deals could have their entire earned balance permanently locked if the token has a transfer cap.
- The depositor and beneficiary face the same risk if they receive many refunds/payouts respectively.
- Severity stays Low because: (1) tokens with per-tx caps are uncommon in DeFi escrow contexts, (2) the impact requires a specific token type AND high-volume usage combination.

**Evidence**:
```solidity
// L157-L163 — entire balance transferred in one call, no partial option
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount);
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}

// balances accumulates without bound across calls to score() and refund()
// score() L131: balances[d.beneficiary] += beneficiaryAmount;
// score() L133: balances[d.operator] += fee;
// refund() L151: balances[msg.sender] += uint256(amt);
```

### Postcondition Analysis
**Postconditions Created**: Accumulated balance permanently locked when `balances[addr] > token.maxTransferAmount()`
**Postcondition Types**: BALANCE, EXTERNAL
**Who Benefits**: No attacker benefit; operational lock-up affecting legitimate high-volume participants.

---

## Finding [BLIND-A3]: Fee-Rounds-to-Zero Allows Depositor to Grief Registered Operator

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(single entity — depositor choice) | ✗6(no role — by depositor design)
**Rules Applied**: [R4:✗(evidence clear), R5:✓, R6:✗(no semi-trusted role here — depositor is untrusted), R8:✗(single-step, feeBps set at deposit), R10:✓, R11:✗(no external token behavior), R12:✗(no dangerous state for others), R13:✓, R14:✓, R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol:L94-L98, L129, L132-L134

**Description**:
When `feeBps > 0`, the contract requires the `operator` address to be registered (`registeredOperators[operator] == true`, L97). This creates an implicit expectation that a non-zero `feeBps` will result in a fee being credited to the operator. However, the fee calculation at L129 uses integer division: `fee = total * feeBps / 10_000`. For any `amount` small enough that `amount * feeBps < 10_000`, the computed `fee` rounds to zero. The `if (fee > 0)` guard at L132 then skips the operator credit entirely — the operator receives nothing despite being explicitly named and required to be registered.

A depositor can set `feeBps = 1` (0.01%) with `amount` chosen such that `fee = 0` (e.g., `amount = 9_999` in token base units when `feeBps = 1`). The operator is required to be registered but earns zero. This is not a security vulnerability in the traditional sense (no funds are stolen — the beneficiary receives `total - 0 = total`), but it is a design inconsistency: the invariant "feeBps > 0 ↔ operator is paid" is broken.

The constraint_variables.md notes this rounding behavior but explicitly states "No dust accumulation risk since `beneficiaryAmount + fee = total` always holds." This is correct for conservation — but the analysis did not flag the operator-griefing angle: requiring operator registration while allowing zero payment to that operator.

**Impact**:
- Operator performs deal-related duties (e.g., off-chain scoring facilitation) but receives zero fee compensation despite the depositor specifying them.
- No fund loss to any party; the beneficiary receives all `amount`.
- Informational because the depositor controls their own deal terms — there is no adversarial extraction from a third party.

**Evidence**:
```solidity
// L95-L98 — operator validated when feeBps > 0
if (feeBps > 0) {
    if (operator == address(0)) revert InvalidOperator();
    if (!registeredOperators[operator]) revert UnregisteredOperator();
}

// L129,L132-L134 — fee can round to 0 even when feeBps > 0
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount;
if (fee > 0) {
    balances[d.operator] += fee;
}
```

`[BOUNDARY:feeBps=1, amount=9999 → fee = 9999*1/10000 = 0 (integer division) → operator receives 0 despite being required to be registered]`

### Postcondition Analysis
**Postconditions Created**: Registered operator address consumed in deal but credited zero
**Postcondition Types**: STATE (operator registered but unpaid)
**Who Benefits**: Beneficiary receives the full amount that would have been the fee (0 difference in practice).

---

## Finding [BLIND-A4]: Non-Withdrawable Contract as Beneficiary/Operator Permanently Locks Credited Balance

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5 | ✗4(N/A — single token) | ✗6(no semi-trusted role)
**Rules Applied**: [R4:✗(evidence clear), R5:✓, R6:✗(no role), R8:✓, R10:✓, R11:✗(not external token behavior — address type issue), R12:✓, R13:✗(not design-related), R14:✗(no aggregate setters), R15:✗(no flash loan), R16:✗(no oracle)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L88-L92, L131, L133, L157-L163

**Description**:
When `score()` passes (value >= threshold), the contract credits `balances[d.beneficiary]` and `balances[d.operator]`. These balances are only withdrawable by the address calling `withdraw()` — there is no mechanism for a third party to withdraw on behalf of an address, and no admin rescue path. If either `beneficiary` or `operator` is a smart contract address that cannot initiate an ERC20 withdrawal (e.g., a non-upgradeable contract without a `withdraw` function, a dead multisig, a governance contract that has no token withdrawal logic), the credited balance is permanently locked.

The finding is distinct from U-3 (TF-4, blocklist) in its root cause: the blocklist finding concerns the ERC20 token rejecting `transfer()` at the protocol level; this finding concerns the recipient address itself being incapable of calling `withdraw()`. The root cause is: the contract credits balances to addresses that may not be able to initiate the withdrawal transaction.

The breadth agents checked that the depositor controls the choice of beneficiary and operator, and noted self-dealing (U-10) and operator deregistration (U-9). However, none checked whether a smart contract address (not a blocklisted address — a structurally non-withdrawable address) could create permanent fund lock when named as beneficiary or operator.

**Impact**:
- If `beneficiary` is a contract without ERC20 withdrawal capability: the beneficiary amount from a passing deal is permanently locked in `balances[beneficiary]`. No one can recover these funds.
- If `operator` is a dead multisig or a contract without a `withdraw` call: all fees credited to that operator are permanently locked.
- Impact compounds across all deals using the same non-withdrawable operator address (depositor may set the same operator on many deals).
- Severity Low: the depositor chooses these addresses and bears the risk; the immediate harm is to their chosen counterparties, not to protocol funds generally.

**Evidence**:
```solidity
// L88-L92 — no check that beneficiary/operator can actually call withdraw()
function deposit(..., address beneficiary, ..., address operator, ...) external {
    if (beneficiary == address(0)) revert InvalidDeposit();
    // No check: is beneficiary an EOA or a withdrawable contract?
    if (feeBps > 0) {
        if (operator == address(0)) revert InvalidOperator();
        if (!registeredOperators[operator]) revert UnregisteredOperator();
        // registeredOperators proves the contract CAN call setOperatorRegistration(),
        // but does NOT prove it can call withdraw()
    }
}

// L131,L133 — balance credited with no escape valve
balances[d.beneficiary] += beneficiaryAmount;
if (fee > 0) { balances[d.operator] += fee; }

// L157-L163 — only the address itself can withdraw; no admin override
function withdraw() external {
    uint256 amount = balances[msg.sender]; // only msg.sender
    ...
}
```

`[TRACE: beneficiary=ContractWithNoWithdraw → score() PASS → balances[ContractWithNoWithdraw] = X → withdraw() called by ContractWithNoWithdraw → impossible (no such function) → funds locked permanently]`

### Precondition Analysis (contributing factor)
**Missing Precondition**: beneficiary/operator must be capable of calling `withdraw()`
**Precondition Type**: ACCESS
**Why This Blocks**: No check at deposit time; the `registeredOperators` check for operators only proves call capability for `setOperatorRegistration()`, not for `withdraw()`.

### Postcondition Analysis
**Postconditions Created**: Funds permanently locked in `balances[non-withdrawable-address]`
**Postcondition Types**: BALANCE, ACCESS
**Who Benefits**: No one; funds are permanently stranded.

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|-----------|----------|-----------|---------|----------|-------------------|-------------------|
| BLIND-A1 | L21, L68-L70, L103, L161 | paymentToken is a single immutable address; double-entry-point / proxy token architecture not handled | CONFIRMED | Low | EXTERNAL (token architecture) | EXTERNAL, BALANCE (DoS or approval mismatch) |
| BLIND-A2 | L157-L163 | No partial withdrawal; all-or-nothing transfer may exceed per-tx token cap | CONFIRMED | Low | EXTERNAL (token transfer cap) | BALANCE (accumulated balance permanently locked) |
| BLIND-A3 | L94-L98, L129, L132-L134 | Integer division makes fee=0 even when feeBps>0 for small amounts; operator validation required but operator unpaid | CONFIRMED | Informational | STATE (feeBps>0 but fee rounds to 0) | STATE (operator name-checked but unpaid) |
| BLIND-A4 | L88-L92, L131, L133, L157-L163 | No guarantee beneficiary/operator can call withdraw(); non-withdrawable contract addresses permanently lock credited funds | CONFIRMED | Low | ACCESS (address cannot initiate withdrawal) | BALANCE, ACCESS (permanent fund lock) |
