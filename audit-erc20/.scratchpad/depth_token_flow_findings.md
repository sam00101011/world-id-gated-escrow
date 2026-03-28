# Depth Token Flow Findings
# Agent: depth-token-flow
# Iteration: 1

---

## Finding [DEPTH-TF-1]: Fee-on-Transfer Token Insolvency -- Confirmed with Quantified Impact

**Verdict**: CONFIRMED
**Step Execution**: :check1,2,3,5,6 | :x4(N/A single token) | :x7(N/A single token)
**Rules Applied**: [R4::x(evidence clear), R5::x(single entity), R6::x(no role), R8::x(single-step deposit), R10::check, R11::check, R14::check]
**Depth Evidence**: [BOUNDARY:amount=uint96.max=79228162514264337593543950335, fee=1%], [VARIATION:feeBps=0 vs feeBps=5000], [TRACE:deposit(amount=1000)-->transferFrom receives 990-->d.amount=1000-->score-->balances+=1000-->withdraw(1000)-->last user gets 0]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103,L109
**Source Finding(s)**: TF-1, RE-1 (breadth)
**Breadth Claim**: Fee-on-transfer tokens cause progressive insolvency because d.amount credits the nominal amount, not the received amount.

### Analysis

**Token Entry Trace (L103):**
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount)); // L103
// ...
d.amount = amount; // L109 -- credits nominal amount, NOT actual received
```

The contract never queries `balanceOf(address(this))` before/after the transfer. It blindly trusts that `amount` tokens arrived. For a fee-on-transfer token with fee rate `f`:
- Actual received = `amount * (1 - f)`
- Credited to deal = `amount`
- Deficit per deposit = `amount * f`

**Token Exit Trace (L157-L163):**
```solidity
uint256 amount = balances[msg.sender]; // L158
balances[msg.sender] = 0;             // L160
bool ok = paymentToken.transfer(msg.sender, amount); // L161
```

Withdraw sends the FULL credited amount. After N deposits of size A with fee rate f:
- Actual contract balance = N * A * (1 - f)
- Sum of all balances = N * A
- Deficit = N * A * f

**Concrete scenario with real constants:**
- `amount` is `uint96`, max = 79,228,162,514,264,337,593,543,950,335
- Token fee = 1% (e.g., STA, PAXG transfer fee)
- User deposits 10,000 tokens. Contract receives 9,900. Deal credits 10,000.
- After score/refund, `balances[recipient] += 10,000`
- Recipient calls `withdraw()` -- transfers 10,000 but contract only has 9,900.
- With single deal: the transfer itself may also incur a fee, so contract sends 10,000 but actual debit from contract is 10,000. If contract balance is only 9,900, the `transfer` call reverts at the token level (insufficient balance).
- With multiple deals: first N-1 withdrawers succeed, last withdrawer's transaction reverts. Classic "musical chairs" insolvency.

**Boundary analysis:**
- [BOUNDARY:amount=1, fee_rate=50%]: Contract receives 0 tokens (rounded down), credits 1. Immediate insolvency even for single deal.
- [BOUNDARY:amount=uint96.max, fee_rate=0.01%]: Deficit = ~7.9e27 tokens per deposit. Large absolute insolvency.
- [BOUNDARY:feeBps=5000 (max operator fee)]: The insolvency is independent of operator fee split -- it affects the total pool regardless of how score() distributes credits.

**Solvency invariant violation proof:**
```
Invariant: sum(balances[x]) <= paymentToken.balanceOf(address(this))
After 1 deposit with fee-on-transfer:
  sum(balances) = 0 (not yet scored)
  contract balance = amount * (1-f)
  d.amount = amount
After score/refund:
  sum(balances) = amount
  contract balance = amount * (1-f)
  amount > amount * (1-f)  for any f > 0
  INVARIANT VIOLATED
```

### Verdict: CONFIRMED

The breadth finding is correct. The contract uses nominal amounts for internal accounting without measuring actual received tokens. This creates a progressive insolvency proportional to the fee rate and number of deposits. The last withdrawer(s) cannot withdraw.

**What would make this NOT exploitable?** Only if the deployer restricts `paymentToken` to a known standard ERC20 with zero fee. The contract has no mechanism to enforce this -- `paymentToken` is set once in the constructor with no validation.

### Postcondition Analysis
**Postconditions Created**: [BALANCE: contract insolvency, sum(balances) > actual balance]
**Postcondition Types**: [BALANCE]
**Who Benefits**: [First withdrawers get full amounts; depositor/attacker who knows the fee can front-run other withdrawals]

---

## Finding [DEPTH-TF-2]: Rebasing Token Balance Desynchronization -- Confirmed

**Verdict**: CONFIRMED
**Step Execution**: :check1,2,3,5,6 | :x4(N/A) | :x7(N/A)
**Rules Applied**: [R4::x(evidence clear), R5::x(single entity), R6::x(no role), R8::x(single-step), R10::check, R11::check, R14::check]
**Depth Evidence**: [VARIATION:positive rebase +10% vs negative rebase -10%], [TRACE:deposit(1000)-->rebase(+10%)-->balance=1100 but sum(credits)=1000-->110 tokens permanently locked], [BOUNDARY:rebase=-100% (slash)-->all withdrawals revert]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103,L109,L157-L163
**Source Finding(s)**: TF-2, RE-7 (breadth)
**Breadth Claim**: Rebasing tokens cause balance desync because the contract tracks nominal amounts, not actual balances.

### Analysis

The contract stores `d.amount` at deposit time (L109) and later credits `balances[addr] += d.amount` at settlement (L131/L133/L137/L151). No mechanism exists to sync with actual token balance changes from rebases.

**Positive rebase scenario:**
- Deposit 1000 tokens. Contract receives 1000. d.amount = 1000.
- Positive rebase +10%. Contract's actual balance = 1100.
- Score/refund credits balances totaling 1000.
- After all withdrawals: 100 tokens permanently locked (no sweep function).

**Negative rebase scenario (the dangerous one):**
- Deposit 1000 tokens. d.amount = 1000.
- Negative rebase -10%. Contract's actual balance = 900.
- Score/refund credits balances totaling 1000.
- Insolvency: sum(balances) = 1000 > 900 = actual balance.
- Last withdrawer cannot withdraw. Same "musical chairs" as fee-on-transfer.

**Extreme boundary:**
- [BOUNDARY:rebase=-100% (slashing event)]: Contract balance = 0. ALL withdrawals revert. ALL funds effectively lost.
- [BOUNDARY:rebase=-1 wei]: Minimal insolvency, only last micro-withdrawal fails.

**No sync/skim mechanism**: The contract never calls `balanceOf(address(this))`. There is no admin function to reconcile. There is no sweep function (TF-6). Locked surplus from positive rebases is permanently irrecoverable.

### Verdict: CONFIRMED

Breadth finding is correct. Negative rebases create insolvency identical to fee-on-transfer. Positive rebases lock surplus permanently. No mitigation exists in the contract.

### Postcondition Analysis
**Postconditions Created**: [BALANCE: insolvency on negative rebase, locked surplus on positive rebase]
**Postcondition Types**: [BALANCE]
**Who Benefits**: [First withdrawers in negative rebase scenario; no one benefits from positive rebase surplus]

---

## Finding [DEPTH-TF-3]: Blacklisted User Fund Lock -- Confirmed with Cascading Impact Trace

**Verdict**: CONFIRMED
**Step Execution**: :check1,2,3,5,6 | :x4(N/A) | :x7(N/A)
**Rules Applied**: [R4::x(evidence clear), R5::x(single entity), R6::x(no role), R8::check(blocklist state change between score and withdraw), R10::check, R11::check]
**Depth Evidence**: [TRACE:score()-->balances[blocklisted_beneficiary]+=amount-->withdraw()-->transfer(blocklisted_addr,amount)-->REVERT at token level], [BOUNDARY:balances[blocked]=0 before score, then +=amount, then withdraw fails permanently], [VARIATION:blocklisted at deposit time vs blocklisted between score and withdraw]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L131,L133,L137,L151,L157-L163
**Source Finding(s)**: TF-4, RE-8 (breadth)
**Breadth Claim**: Blacklisted users' funds are permanently locked because there is no alternative withdrawal path or admin rescue.

### Analysis

**Credit path (no blocklist check):**
- `score()` at L131: `balances[d.beneficiary] += beneficiaryAmount` -- no check if beneficiary is blocklisted
- `score()` at L133: `balances[d.operator] += fee` -- no check if operator is blocklisted
- `score()` at L137: `balances[depositor] += total` -- no check if depositor is blocklisted
- `refund()` at L151: `balances[msg.sender] += uint256(amt)` -- depositor calling, so they can transact (not blocklisted for calling, but may be blocklisted for receiving tokens)

**Withdrawal path (blocklist blocks transfer):**
```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender]; // reads credited balance
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;             // zeroed BEFORE transfer
    bool ok = paymentToken.transfer(msg.sender, amount); // REVERTS if msg.sender is blocklisted
    if (!ok) revert TokenTransferFailed();
```

Wait -- critical observation: L160 zeroes `balances[msg.sender]` BEFORE the transfer at L161. If `transfer` reverts (because recipient is blocklisted), the entire transaction reverts, restoring `balances[msg.sender]` to its pre-call value. So the balance is NOT lost -- it just cannot be withdrawn. The funds remain credited to the blocklisted address but are permanently irrecoverable because every `withdraw()` attempt will revert.

**No escape hatch**: There is no:
- Admin rescue function
- Proxy withdrawal (withdraw to a different address)
- Emergency sweep
- Balance transfer between accounts

The tokens backing the blocklisted user's balance remain in the contract. Other users are NOT affected (their balances are separately tracked and the actual token balance covers all non-blocked users). However, the blocked user's share of actual tokens is permanently locked in the contract.

**Timing variations:**
- [VARIATION:blocklisted before deposit]: `transferFrom` at L103 would revert (cannot pull from blocklisted sender). No deal created. Safe.
- [VARIATION:blocklisted between deposit and score]: Score succeeds (no transfer). Beneficiary credited. Withdraw fails. Funds locked.
- [VARIATION:blocklisted after withdraw]: No impact -- already withdrawn.

**Key insight**: The locked tokens do NOT create insolvency for OTHER users. The solvency invariant `sum(balances) <= actual_balance` still holds because the blocked user's balance counts toward sum(balances) and the corresponding tokens remain in the contract. The impact is isolated to the blocked user.

### Verdict: CONFIRMED

The breadth finding is correct. A blocklisted user's credited balance is permanently irrecoverable. No alternative withdrawal mechanism exists. The impact is isolated to the affected user (no cascading insolvency).

### Postcondition Analysis
**Postconditions Created**: [BALANCE: user funds permanently locked, tokens stranded in contract]
**Postcondition Types**: [BALANCE, EXTERNAL]
**Who Benefits**: [No one -- pure fund loss for the blocklisted user]

---

## Finding [DEPTH-TF-4]: ERC777 Reentrancy in deposit() -- Refined to Self-Attack Only

**Verdict**: CONFIRMED (self-attack vector); REFUTED (third-party attack)
**Step Execution**: :check1,2,3,5,6,8 | :x4(N/A) | :x7(N/A)
**Rules Applied**: [R4::check(adversarial escalation attempted for third-party path), R5::x(single entity), R6::x(no role), R8::check(IbE ordering), R10::check, R11::check, R15::x(no flash-loan-accessible state)]
**Depth Evidence**: [TRACE:deposit(id=A)-->L101 check d.amount==0 passes-->L103 transferFrom-->ERC777 tokensToSend hook-->reenter deposit(id=B)-->L100 deals[msg.sender][B] is fresh slot-->L101 check passes-->L103 second transferFrom pulls tokens-->L106-L112 writes deal B-->returns-->L106-L112 writes deal A-->both deals valid], [BOUNDARY:d.amount=0 at L101 during first entry because state not yet written], [VARIATION:same-id reentry vs different-id reentry]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L100-L112
**Source Finding(s)**: TF-5 (breadth, PARTIAL)
**Breadth Claim**: ERC777 reentrancy during deposit() transferFrom allows double token pull. Partial because self-attack only.

### Analysis

**The CEI violation window (L100-L112):**
```solidity
Deal storage d = deals[msg.sender][id];           // L100: reads storage
if (d.amount != 0 || d.settled) revert DealExists(); // L101: checks existence
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount)); // L103: EXTERNAL CALL
if (!ok) revert TokenTransferFailed();            // L104
d.beneficiary = beneficiary;                       // L106: STATE WRITES START
// ... L107-L112: more state writes
```

Between L101 (existence check passes because d.amount==0) and L106-L112 (state writes), the external call at L103 creates a reentrancy window.

**Same-id reentry (self-attack, trivially exploitable):**
1. Alice calls `deposit(id=X, ...)`. L101: `d.amount == 0` -- passes.
2. L103: `transferFrom` triggers ERC777 `tokensToSend` hook on Alice.
3. Alice re-enters `deposit(id=X, ...)`. L100: same storage slot. L101: `d.amount == 0` -- STILL passes (not written yet).
4. L103: second `transferFrom` pulls tokens.
5. L106-L112: writes deal X with inner call's parameters.
6. Inner call returns. Outer call resumes at L106.
7. L106-L112: OVERWRITES deal X with outer call's parameters.
8. Result: Alice paid 2x tokens but only 1 deal exists. Alice lost tokens.

This is purely self-inflicted. Alice is the msg.sender in both calls and controls the hook.

**Different-id reentry (also self-attack):**
1. Alice calls `deposit(id=X, ...)`. L101 passes.
2. L103 hook fires. Alice re-enters `deposit(id=Y, ...)`.
3. L100: `deals[Alice][Y]` -- DIFFERENT storage slot. L101: passes (fresh slot).
4. L103: second transferFrom pulls tokens.
5. L106-L112: writes deal Y. Returns.
6. Outer call resumes: L106-L112 writes deal X.
7. Result: TWO valid deals created, both with correct amounts. Alice paid 2x but has 2 valid deals. No loss, no accounting error.

**Third-party attack investigation:**

Can Alice's reentrancy affect BOB's deposit?
- The hook fires on `transferFrom(Alice, contract, amount)`. Alice is the sender. The ERC777 `tokensToSend` hook is called on the token SENDER (Alice), not the contract.
- Even if Alice re-enters deposit() during her hook, she calls `deposit()` as msg.sender=Alice. She CANNOT create a deal under Bob's namespace (`deals[Bob][id]`) because the deal mapping is keyed by `msg.sender`.
- Alice cannot front-run Bob's deposit with reentry to steal Bob's tokens because Bob's tokens move via `transferFrom(Bob, contract, ...)` in Bob's transaction.

**Devil's Advocate -- what would make the third-party attack work?**
- If the deal mapping were NOT keyed by msg.sender (e.g., if depositor were a parameter), Alice could create/overwrite Bob's deals during reentry. But the mapping IS `deals[msg.sender][id]`, so this is structurally prevented.
- If the contract stored a global `lastDepositor` variable that Alice could read/manipulate during reentry -- no such variable exists.
- If ERC777 `tokensReceived` (recipient hook) fired instead of `tokensToSend` (sender hook), the contract itself would get a callback. But `tokensReceived` is called on the RECIPIENT, which is the contract. The contract has no `tokensReceived` implementation, so the hook would not be caught. (Actually, ERC777 requires `tokensReceived` to be registered in ERC1820 -- if the contract hasn't registered, the transfer reverts for contracts. So ERC777 would actually cause a DoS on deposit() if the contract is the recipient and hasn't registered. This is a separate concern -- see DEPTH-TF-5 below.)

### Verdict: REFINED

The self-attack vector via same-id reentry is CONFIRMED (Low severity, self-inflicted loss). The different-id reentry creates valid deals with no accounting error. Third-party attack is REFUTED -- deal mapping is keyed by msg.sender, preventing cross-user manipulation. [PROD-SOURCE] evidence supports this.

**NEW OBSERVATION**: ERC777 `tokensReceived` hook behavior deserves separate analysis (DEPTH-TF-5).

### Postcondition Analysis
**Postconditions Created**: [BALANCE: self-inflicted token loss via same-id overwrite]
**Postcondition Types**: [BALANCE]
**Who Benefits**: [No one -- pure self-inflicted loss by depositor using malicious hook]

---

## Finding [DEPTH-TF-5]: ERC777 tokensReceived Hook May Cause DoS on deposit() (NEW)

**Verdict**: CONTESTED
**Step Execution**: :check1,2,3,8,9 | :x4(N/A) | :x5(N/A no shares) | :x7(N/A)
**Rules Applied**: [R4::check(adversarial default -- ERC777 behavior unverified in production), R5::x(single entity), R6::x(no role), R8::x(single-step), R10::check, R11::check]
**Depth Evidence**: [TRACE:deposit()-->transferFrom(sender, contract, amount)-->ERC777 calls tokensReceived on contract-->contract has no ERC1820 registration-->behavior depends on ERC777 implementation], [VARIATION:ERC777 strict mode (requires registration) vs permissive mode (no-op if unregistered)]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L103
**Source Finding(s)**: TF-5 (breadth), new observation from depth analysis
**Breadth Claim**: N/A -- this is a NEW finding discovered during depth analysis of TF-5.

### Analysis

ERC777 tokens call `tokensReceived` on the RECIPIENT of a transfer. When `deposit()` calls `transferFrom(sender, address(this), amount)` at L103, the contract is the recipient. ERC777 specification states:

1. If the recipient is a contract and has registered an `ERC777TokensRecipient` implementation via ERC1820, the registered hook is called.
2. If the recipient is a contract and has NOT registered via ERC1820:
   - **Strict implementations**: Revert the transfer. This would cause ALL deposits to revert -- permanent DoS.
   - **Permissive implementations**: Proceed without calling the hook. No issue.

The `ThresholdGatedDrainERC20` contract does NOT implement `ERC777TokensRecipient` and does NOT register with ERC1820. Its behavior with ERC777 tokens depends entirely on which ERC777 implementation is used as `paymentToken`.

**Impact if strict ERC777:**
- `transferFrom` at L103 reverts internally (ERC777 rejects transfer to unregistered contract recipient).
- `deposit()` always reverts. Contract is completely unusable.
- This is a deployment-time DoS -- if deployer sets paymentToken to a strict ERC777, the contract is dead on arrival.

**Why CONTESTED:**
- The ERC777 standard (EIP-777) says recipient hooks SHOULD be called, but implementations vary.
- Without knowing the specific ERC777 token deployed, we cannot confirm whether the strict or permissive path is taken.
- This finding is distinct from TF-5 (sender hook reentrancy) -- this is about the RECIPIENT hook causing DoS.

**Devil's advocate -- what would make this NOT an issue?**
- If the deployer is trusted to choose a standard ERC20 (not ERC777), this is moot.
- If all ERC777 implementations in practice are permissive on unregistered recipients (some are).
- The contract could mitigate by implementing `IERC777Recipient` -- but it does not.

### Verdict: CONTESTED

Evidence is insufficient to determine whether real-world ERC777 tokens would cause DoS. The finding depends on the specific ERC777 implementation chosen as `paymentToken`. If the deployer uses a strict ERC777, the contract is completely unusable. Flagged for external research on common ERC777 implementations.

---

## Finding [DEPTH-TF-6]: Standard ERC20 Solvency Invariant Holds -- No Hidden Insolvency Path

**Verdict**: REFUTED (no new vulnerability)
**Step Execution**: :check1,2,3,5,6 | :x4(N/A) | :x7(N/A)
**Rules Applied**: [R10::check, R14::check]
**Depth Evidence**: [TRACE:all credit paths sum to d.amount exactly], [BOUNDARY:feeBps=0-->fee=0,beneficiaryAmount=total; feeBps=5000-->fee=total*5000/10000=total/2,beneficiaryAmount=total/2; sum always=total], [TRACE:score pass branch: beneficiaryAmount + fee = (total - fee) + fee = total; score fail branch: depositor += total; refund: depositor += total]
**Severity**: N/A (invariant holds)
**Location**: ThresholdGatedDrainERC20.sol:L126-L139, L149-L151
**Source Finding(s)**: Depth candidate from findings_inventory.md section 15, item 3
**Breadth Claim**: Investigating whether the solvency invariant can be violated with STANDARD ERC20 tokens (no fee, no rebase).

### Analysis

**All token entry paths:**
1. `deposit()` L103: `transferFrom(msg.sender, address(this), amount)` -- pulls exactly `amount` tokens.

**All balance credit paths:**
1. `score()` pass branch (L128-134):
   - `fee = total * feeBps / 10_000` (L129)
   - `beneficiaryAmount = total - fee` (L130)
   - `balances[beneficiary] += beneficiaryAmount` (L131)
   - `balances[operator] += fee` (L133, only if fee > 0)
   - Total credited = `beneficiaryAmount + fee = (total - fee) + fee = total = d.amount`

2. `score()` fail branch (L136-138):
   - `balances[depositor] += total` (L137)
   - Total credited = `total = d.amount`

3. `refund()` (L149-151):
   - `balances[msg.sender] += uint256(d.amount)` (L151)
   - Total credited = `d.amount`

**All token exit paths:**
1. `withdraw()` L161: `transfer(msg.sender, balances[msg.sender])` -- sends exactly the credited balance.

**Rounding analysis for fee calculation:**
```
fee = total * feeBps / 10_000
```
- Integer division truncates. For total=1, feeBps=1: fee = 1*1/10000 = 0 (truncated). beneficiaryAmount = 1 - 0 = 1. Total credited = 1. Correct.
- For total=9999, feeBps=1: fee = 9999/10000 = 0. beneficiaryAmount = 9999. Total = 9999. Correct.
- For total=10001, feeBps=1: fee = 10001/10000 = 1. beneficiaryAmount = 10000. Total = 10001. Correct.

The rounding always truncates the fee, which means `beneficiaryAmount + fee <= total`. But `beneficiaryAmount = total - fee`, so `beneficiaryAmount + fee = total` exactly. No dust is created or lost in the rounding.

**Proof**: `beneficiaryAmount + fee = (total - fee) + fee = total`. This is algebraically exact regardless of rounding in fee calculation. The subtraction-based calculation ensures perfect conservation.

**Invariant check**: For standard ERC20, after all operations:
```
sum(balances) = sum(d.amount for all settled deals whose balances haven't been withdrawn)
actual_balance = sum(d.amount for all deals) - sum(withdrawn amounts)
```

Since each deal credits exactly `d.amount` to balances, and each withdrawal removes exactly the credited amount, and each deposit adds exactly `d.amount` to the contract:
```
sum(balances) <= actual_balance  -- ALWAYS HOLDS for standard ERC20
```

### Verdict: REFUTED (no vulnerability)

The solvency invariant holds perfectly for standard ERC20 tokens. The `total - fee + fee = total` algebraic identity ensures no rounding dust. Every credit path credits exactly `d.amount`. [CODE] evidence is conclusive.

---

## Finding [DEPTH-TF-7]: Callback Selective Revert Analysis -- No Exploitable Vector

**Verdict**: REFUTED
**Step Execution**: :check1,3,8,9
**Rules Applied**: [R4::x(evidence clear), R8::check]
**Depth Evidence**: [TRACE:withdraw()-->L160 balances[msg.sender]=0-->L161 transfer-->if revert, entire tx reverts, balance restored-->no state corruption], [TRACE:deposit()-->L103 transferFrom-->callback on msg.sender-->msg.sender controls own reentry-->self-inflicted only]
**Severity**: N/A
**Location**: ThresholdGatedDrainERC20.sol:L103,L161
**Source Finding(s)**: Mandatory callback selective revert check
**Breadth Claim**: N/A -- mandatory depth check.

### Analysis

**Transfer at L161 (withdraw):**
```solidity
balances[msg.sender] = 0;                              // L160 - effect
bool ok = paymentToken.transfer(msg.sender, amount);    // L161 - interaction
if (!ok) revert TokenTransferFailed();                  // L162
```

If msg.sender is a contract that selectively reverts on `transfer()`:
- The revert propagates, reverting the entire transaction including L160.
- `balances[msg.sender]` is restored to its pre-call value.
- The user can only grief themselves (deny their own withdrawal).
- No state corruption is possible because Solidity's atomic transaction model restores all state on revert.

**TransferFrom at L103 (deposit):**
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount)); // L103
```

The `from` address is msg.sender. Any callback (ERC777 `tokensToSend`) executes in the depositor's context. The depositor can only affect their own deals (mapping keyed by msg.sender). Selective revert here only prevents the depositor's own deposit.

**Can a RECIPIENT selectively revert on L103?** The recipient is `address(this)` (the contract). Standard ERC20 `transferFrom` does not call the recipient. Only ERC777 `tokensReceived` would (covered in DEPTH-TF-5).

### Verdict: REFUTED

No exploitable callback selective revert vector exists. Both transfer points follow patterns where revert only harms the caller (self-griefing). The CEI pattern in `withdraw()` (L160 before L161) prevents any state corruption on revert because atomic tx semantics restore all state.

---

## Finding [DEPTH-TF-8]: Non-Bool-Returning ERC20 Tokens -- Confirmed DoS

**Verdict**: CONFIRMED
**Step Execution**: :check1,3,8 | :x4(N/A) | :x5(N/A)
**Rules Applied**: [R4::x(evidence clear), R10::check, R11::check]
**Depth Evidence**: [TRACE:USDT.transfer()-->returns nothing-->Solidity 0.8.28 ABI decoder expects bool-->reverts with ABI decode error], [BOUNDARY:any non-bool-returning token causes 100% DoS on both deposit and withdraw], [VARIATION:tokens returning bool work; tokens returning nothing revert; tokens returning bytes32 revert]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L4-L7,L103,L161
**Source Finding(s)**: TF-3, RE-5 (breadth)
**Breadth Claim**: Non-bool-returning ERC20 tokens (e.g., USDT) cause permanent DoS because Solidity 0.8.28 ABI decoding reverts.

### Analysis

The contract defines its own IERC20 interface:
```solidity
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}
```

Both functions declare `returns (bool)`. In Solidity 0.8.28, the ABI decoder strictly validates return data. If the called token contract does not return any data (or returns data that cannot be decoded as `bool`), the call reverts at the ABI decode level.

**USDT on Ethereum mainnet** is the canonical example: its `transfer()` function does not return a value. Calling it through this interface would cause:
1. `deposit()` L103: `transferFrom` ABI decode revert -- no deposits possible
2. `withdraw()` L161: `transfer` ABI decode revert -- no withdrawals possible (though no deposits means no funds to withdraw)

**Impact**: Complete DoS if `paymentToken` is a non-bool-returning token. Deployment-time issue -- once deployed with such a token, the contract is unusable.

**Mitigation**: Using OpenZeppelin's `SafeERC20.safeTransfer` / `safeTransferFrom` which handles both cases (no return and bool return).

**No fund loss**: Since deposit reverts, no funds can enter the contract. If somehow funds were sent directly (unsolicited), they are locked but not at risk of theft.

### Verdict: CONFIRMED

Breadth finding is correct. The severity is appropriately Low because this is a deployment-time compatibility issue, not a runtime exploit. The deployer would discover this immediately upon the first failed deposit.

---

## Finding [DEPTH-TF-9]: No Sweep Function for Unsolicited Transfers -- Confirmed

**Verdict**: CONFIRMED
**Step Execution**: :check1,2,5 | :x3(N/A exit) | :x4(N/A)
**Rules Applied**: [R11::check]
**Depth Evidence**: [TRACE:token.transfer(contract_address, amount)-->contract balance increases-->no state variable updated-->balances mapping unchanged-->tokens permanently locked], [BOUNDARY:any amount sent directly is irrecoverable]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol (contract-level)
**Source Finding(s)**: TF-6 (breadth)
**Breadth Claim**: Tokens sent directly to the contract via transfer() bypass the deposit mechanism and are permanently locked.

### Analysis

The contract uses internal `balances` mapping for accounting, NOT `balanceOf(address(this))`. This is the correct design pattern. However, it means:

1. Tokens sent via `paymentToken.transfer(contractAddress, amount)` increase the contract's actual token balance but do not update any state variable.
2. No function exists to recover these tokens.
3. The tokens are permanently locked.

**Positive aspect**: Because the contract does NOT use `balanceOf(address(this))` for any calculation, unsolicited transfers cannot manipulate exchange rates, inflate shares, or affect other users' accounting. The donation attack vector is effectively neutralized by the internal accounting design.

**What would make this exploitable?** Only if a future upgrade or fork added a function that reads `balanceOf(address(this))` for calculations. In the current contract, there is no such function.

### Verdict: CONFIRMED (Informational)

Breadth finding is correct. Unsolicited transfers are permanently locked but cannot affect protocol accounting. This is a best-practice observation, not a vulnerability.

---

## PART 2: Combination Discovery

### Chain Analysis

| Finding A | Finding B | Chain? | Result |
|-----------|-----------|--------|--------|
| DEPTH-TF-1 (fee-on-transfer insolvency) | DEPTH-TF-3 (blacklist fund lock) | Explored | No meaningful chain. Fee-on-transfer insolvency affects the pool globally; blacklist lock is per-user. They compound but do not enable each other. |
| DEPTH-TF-1 (fee-on-transfer) | DEPTH-TF-2 (rebasing) | Explored | Both create insolvency via different mechanisms. If a token is BOTH fee-on-transfer AND rebasing (unlikely but possible), effects compound additively. No new attack class. |
| DEPTH-TF-4 (ERC777 self-reentry) | DEPTH-TF-1 (fee-on-transfer) | Explored | ERC777 reentry creates double-payment. With fee-on-transfer, the double payment loses 2x fees. But this is self-inflicted. No chain. |
| DEPTH-TF-5 (ERC777 DoS) | DEPTH-TF-8 (non-bool DoS) | Explored | Both are token compatibility DoS. Mutually exclusive (a token is either ERC777 or non-bool-returning, rarely both). No chain. |
| DEPTH-TF-3 (blacklist) | DEPTH-TF-9 (no sweep) | Explored | Blacklisted user's funds are locked in contract. No sweep to recover. These compound: locked funds from blacklisting PLUS no recovery mechanism = permanent loss. But this is already captured in DEPTH-TF-3's analysis. No new finding. |

**Combinations found**: 0 new chain hypotheses. Existing findings are independent or already capture the compounding effects.

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| DEPTH-TF-1 | L103,L109 | Nominal amount credited without measuring received | CONFIRMED | Medium | EXTERNAL (fee-on-transfer token) | BALANCE (insolvency) |
| DEPTH-TF-2 | L103,L109,L157-L163 | No rebase-sync mechanism | CONFIRMED | Medium | EXTERNAL (rebasing token) | BALANCE (insolvency/locked surplus) |
| DEPTH-TF-3 | L131,L133,L137,L151,L157-L163 | No alternative withdrawal path for blocklisted users | CONFIRMED | Medium | EXTERNAL (token blocklist) | BALANCE (permanent fund lock, isolated) |
| DEPTH-TF-4 | L100-L112 | IbE ordering in deposit(); transferFrom before state writes | CONFIRMED (self-attack) | Low | EXTERNAL (ERC777 token) | BALANCE (self-inflicted loss) |
| DEPTH-TF-5 | L103 | No ERC777TokensRecipient registration | CONTESTED | Low | EXTERNAL (strict ERC777 token) | EXTERNAL (complete DoS) |
| DEPTH-TF-6 | L126-L139,L149-L151 | N/A (invariant holds) | REFUTED | N/A | -- | -- |
| DEPTH-TF-7 | L103,L161 | N/A (no exploitable callback selective revert) | REFUTED | N/A | -- | -- |
| DEPTH-TF-8 | L4-L7,L103,L161 | Custom IERC20 interface expects bool return | CONFIRMED | Low | EXTERNAL (non-bool token) | EXTERNAL (complete DoS) |
| DEPTH-TF-9 | contract-level | No sweep/recovery function | CONFIRMED | Info | EXTERNAL (unsolicited transfer) | BALANCE (locked tokens) |

---

## Coverage Gap Assessment

### Boundaries NOT tested by breadth, now tested:
1. Fee calculation rounding at extreme values (total=1, feeBps=1) -- verified no dust [DEPTH-TF-6]
2. Algebraic proof that `beneficiaryAmount + fee = total` always holds [DEPTH-TF-6]
3. ERC777 `tokensReceived` (recipient hook) vs `tokensToSend` (sender hook) distinction [DEPTH-TF-5]
4. Callback selective revert on both transfer points [DEPTH-TF-7]

### Parameter variations NOT explored by breadth, now explored:
1. Different-id vs same-id ERC777 reentry -- different-id creates valid deals with no error [DEPTH-TF-4]
2. Third-party attack via ERC777 -- structurally prevented by msg.sender-keyed mapping [DEPTH-TF-4]
3. Blocklist timing variations (before deposit, between score/withdraw, after withdraw) [DEPTH-TF-3]

### Paths NOT traced by breadth, now traced:
1. Full solvency proof for standard ERC20 across all branches [DEPTH-TF-6]
2. ERC777 recipient registration requirement and its DoS implications [DEPTH-TF-5]
3. Atomic revert behavior preserving balances on failed withdraw [DEPTH-TF-7]
