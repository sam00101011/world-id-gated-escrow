# Token Flow Tracing Analysis
# Agent: Analysis Agent #2 (Token Flow)
# Target: ThresholdGatedDrainERC20.sol

---

## Sweep 1: Token Entry Point Analysis (deposit)

### deposit() L79-L115 — Token Inflow

Token enters at L103:
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
```

**CEI Analysis**:
- L100: `Deal storage d = deals[msg.sender][id];` — storage pointer obtained
- L101: `if (d.amount != 0 || d.settled) revert DealExists();` — existence check reads unwritten slot (default 0, false) — PASSES
- L103-104: External call `transferFrom` — INTERACTION before state writes
- L106-112: State writes to `d.beneficiary`, `d.arbiter`, `d.operator`, `d.amount`, `d.deadline`, `d.feeBps`, `d.threshold`

**Ordering**: The external call at L103 happens BEFORE state is written at L106-L112. This is Interaction-before-Effects (IbE), NOT CEI. However, the existence check at L101 reads `d.amount` which is 0 at this point (storage default). If a reentrant call arrives during `transferFrom` with the SAME `(msg.sender, id)`, the check at L101 would ALSO see `d.amount == 0` and `d.settled == false`, allowing re-entry.

BUT: wait - L100 is `Deal storage d = deals[msg.sender][id]` which is just a storage pointer. The re-entrant call gets its OWN storage pointer to the same slot. Both calls see `d.amount == 0` because the state hasn't been written yet. The second call's `transferFrom` would also execute, pulling tokens again. Then both calls write to the same storage slot — last writer wins.

**Net effect of same-id reentrancy**: Depositor's tokens are pulled TWICE (2x `amount`), but only ONE deal is recorded (last writer). The first deposit's tokens are effectively lost — they sit in the contract with no accounting entry.

This requires a malicious/hookable ERC20 token (ERC777, ERC1363, or custom). Since `paymentToken` is immutable and set at construction, the deployer chooses the token. If they choose an ERC777, this reentrancy path exists.

---

## Sweep 2: Token Exit Point Analysis (withdraw)

### withdraw() L157-L164 — Token Outflow

```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;           // EFFECT first
    bool ok = paymentToken.transfer(msg.sender, amount);  // INTERACTION second
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

**CEI Analysis**: Correct. Balance zeroed at L160 before transfer at L161. Reentrancy into `withdraw()` would find `balances[msg.sender] == 0` and revert at L159.

**All-or-nothing withdrawal**: No partial withdrawal — always drains entire balance. This is a design choice, not a vulnerability, but means a user cannot withdraw specific amounts.

---

## Sweep 3: Fee-on-Transfer Token Insolvency

### The core accounting mismatch

In `deposit()` L103:
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
```

The contract records `d.amount = amount` (L109), crediting the full `amount` to internal accounting. But if `paymentToken` charges a transfer fee, the contract receives `amount - fee_charged_by_token`.

In `score()` L126-134:
```solidity
uint256 total = uint256(d.amount);  // Uses recorded amount, not actual received
if (value >= d.threshold) {
    uint256 fee = total * uint256(d.feeBps) / 10_000;
    uint256 beneficiaryAmount = total - fee;
    balances[d.beneficiary] += beneficiaryAmount;
    if (fee > 0) {
        balances[d.operator] += fee;
    }
}
```

Credits `beneficiaryAmount + fee = total = d.amount` to internal balances. But the contract only holds `amount - token_fee`.

Similarly in `refund()` L150-151:
```solidity
uint96 amt = d.amount;
balances[msg.sender] += uint256(amt);
```

Credits full `d.amount` back.

**Concrete trace** [TRACE: deposit(100 tokens, 2% fee-on-transfer) -> contract receives 98 -> score credits 100 -> sum(balances) = 100 > actual_balance = 98]:
- Depositor deposits 100 tokens of a 2% fee-on-transfer token
- Contract receives 98 tokens
- Deal records `amount = 100`
- On scoring, `balances[beneficiary] += 100` (or split with operator)
- `sum(balances) = 100 > paymentToken.balanceOf(contract) = 98`
- Last withdrawer(s) cannot withdraw — contract is insolvent by 2 tokens

[BOUNDARY: With N deals, insolvency = N * fee_rate * amount_per_deal]:
- With 50 deals of 100 tokens each at 2% fee: insolvency = 100 tokens
- Earlier withdrawers succeed; later ones cannot withdraw their full balance

---

## Sweep 4: Rebasing Token Desync

If `paymentToken` is a rebasing token (e.g., stETH, AMPL):
- **Positive rebase**: Contract's actual token balance increases, but `balances` mapping doesn't. Excess tokens are permanently locked (no sweep function).
- **Negative rebase**: Contract's actual balance decreases below `sum(balances)`. Last withdrawers cannot withdraw. Same insolvency pattern as fee-on-transfer.

[VARIATION: rebase direction positive vs negative]:
- Positive rebase: locked funds, no user loss (except opportunity cost)
- Negative rebase: direct fund loss for last withdrawers

---

## Sweep 5: Non-Standard Token Return Values

L103-104:
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();
```

L161-162:
```solidity
bool ok = paymentToken.transfer(msg.sender, amount);
if (!ok) revert TokenTransferFailed();
```

The IERC20 interface defined at L4-L7 declares `transfer` and `transferFrom` as returning `bool`. Solidity 0.8.28 ABI decoding will revert if the return data is empty (length 0) or doesn't decode to a bool. USDT on Ethereum does NOT return a bool from `transfer()` — the call would revert at the ABI decoding level.

[TRACE: USDT.transfer() returns no data -> Solidity 0.8.28 ABI decoder expects bytes32 -> returndatasize() == 0 -> revert]:
- `paymentToken.transfer(msg.sender, amount)` executes
- USDT returns 0 bytes
- ABI decoder checks `returndatasize() >= 32` — fails
- Transaction reverts
- User's balance was already zeroed at L160 but the revert rolls back everything, so balance is restored

This means: the contract is simply incompatible with USDT-like tokens. No fund loss (revert restores state), but complete DoS.

---

## Sweep 6: Self-Transfer / Role Overlap Accounting

### beneficiary == depositor

If depositor sets `beneficiary = msg.sender`:
- On score >= threshold: `balances[depositor] += beneficiaryAmount` — depositor gets their own funds back minus operator fee
- On score < threshold: `balances[depositor] += total` — depositor gets full refund
- No accounting error — single address, single write

### operator == beneficiary

If `operator == beneficiary`:
- On score >= threshold:
  - L131: `balances[d.beneficiary] += beneficiaryAmount`
  - L133: `balances[d.operator] += fee`
  - Since `d.beneficiary == d.operator`, this is: `balances[same_addr] += beneficiaryAmount` then `balances[same_addr] += fee`
  - Net: `balances[same_addr] += beneficiaryAmount + fee = total`
  - No issue — same address gets everything, which equals the deal amount

### operator == depositor

If `operator == depositor`:
- On score >= threshold: `balances[beneficiary] += beneficiaryAmount`, `balances[depositor] += fee`
- On score < threshold: `balances[depositor] += total`
- No issue — depositor gets fee on pass, full refund on fail

### depositor == beneficiary == operator

- On pass: `balances[addr] += beneficiaryAmount`, then `balances[addr] += fee` = `balances[addr] += total`
- On fail: `balances[addr] += total`
- Either way, depositor gets all funds back. The deal is pointless but not exploitable.

**Conclusion**: No self-transfer accounting bugs. All role overlap combinations are safe.

---

## Sweep 7: Reentrancy via ERC777/ERC1363 Hooks

### withdraw() — SAFE
CEI pattern. Balance zeroed before `transfer()`. Even with ERC777 `tokensReceived` hook on the recipient, re-entering `withdraw()` sees zero balance.

### deposit() — VULNERABLE (conditional on token type)

`transferFrom()` at L103 can trigger ERC777 `tokensToSend` hook on the sender BEFORE tokens are moved. During this hook:
- `d.amount` is still 0 (state not written yet)
- `d.settled` is still false
- The DealExists check at L101 would pass again

A sender holding ERC777 tokens could, during the `tokensToSend` hook:
1. Re-enter `deposit()` with the same `(msg.sender, id)`
2. Pass the DealExists check (d.amount still 0)
3. Execute another `transferFrom` — pulling another `amount` tokens
4. Write deal state (last writer wins on the storage slot)
5. Return to original `deposit()` which writes the deal state again (overwriting)

Result: 2x `amount` tokens pulled from depositor, but deal records only 1x `amount`. The extra tokens are unaccounted for — permanently locked in the contract.

However: this is a SELF-ATTACK. The depositor attacks themselves by having their own tokens pulled twice. No other user's funds are affected. The depositor would need to approve 2x the amount and hold an ERC777 token.

With a DIFFERENT id on re-entry: Two valid deals are created, each pulling `amount` tokens. No accounting error — each deal correctly records its own amount.

**Risk assessment**: Self-inflicted loss with ERC777 same-id reentrancy. Low practical impact because (a) deployer chooses token, (b) depositor attacks themselves, (c) requires ERC777.

### score() and refund() — SAFE
No external calls. Pure state mutations. Cannot be re-entered via token hooks.

---

## Sweep 8: Withdrawal DoS via Blacklistable/Pausable Tokens

### Blacklist DoS
If `paymentToken` is USDC or USDT (blacklistable):
- A beneficiary/depositor/operator who gets blacklisted AFTER their balance is credited cannot call `withdraw()` — `paymentToken.transfer(blacklisted_addr, amount)` reverts.
- Funds are permanently locked in the contract. No admin rescue function exists. No alternative withdrawal target.

[TRACE: blacklisted user calls withdraw() -> balances[user] = 0 at L160 -> transfer reverts -> entire tx reverts -> balance restored but user can never withdraw]:
- The revert restores `balances[msg.sender]` (atomic transaction), so funds aren't lost in the mapping
- But every future `withdraw()` attempt also reverts
- Funds are permanently locked

### Pausable Token DoS
If token is paused:
- All deposits and withdrawals revert
- Funds in `balances` are safe but inaccessible until unpause
- Temporary DoS, not permanent

---

## Sweep 9: Token Flow Conservation Verification

### Invariant: For each deal, tokens_in == tokens_out (assuming standard ERC20)

**tokens_in**: `transferFrom(depositor, contract, amount)` — exactly `amount` tokens enter

**tokens_out via score (pass)**:
- `balances[beneficiary] += beneficiaryAmount` where `beneficiaryAmount = total - fee`
- `balances[operator] += fee` where `fee = total * feeBps / 10_000`
- `beneficiaryAmount + fee = total - fee + fee = total = amount`
- Conservation holds: amount_in == amount_credited

**tokens_out via score (fail)**:
- `balances[depositor] += total` where `total = d.amount = amount`
- Conservation holds

**tokens_out via refund**:
- `balances[msg.sender] += uint256(d.amount)` = `amount`
- Conservation holds

**withdraw**:
- `transfer(msg.sender, balances[msg.sender])` — transfers exactly what's in internal balance
- Balance zeroed — no dust

[TRACE: fee conservation with boundary values]:
- `feeBps = 0`: fee = 0, beneficiaryAmount = total. OK.
- `feeBps = 5000`: fee = total/2, beneficiaryAmount = total/2. OK.
- `feeBps = 1, amount = 1`: fee = 1*1/10000 = 0 (truncation), beneficiaryAmount = 1. OK — beneficiary gets slightly more.
- `feeBps = 5000, amount = 1`: fee = 5000/10000 = 0, beneficiaryAmount = 1. OK.
- `feeBps = 5000, amount = 3`: fee = 15000/10000 = 1, beneficiaryAmount = 2. Total = 3. OK.

No dust is ever created. `beneficiaryAmount + fee = total` always holds because `beneficiaryAmount = total - fee`.

---

## Sweep 10: Unsolicited Transfer Impact

### Direct ERC20 transfer to contract
Anyone can call `paymentToken.transfer(address(contract), X)` directly. These tokens:
- Are NOT reflected in any `balances[addr]` entry
- Cannot be withdrawn by anyone (no sweep function, no admin)
- Are permanently locked

### Impact on operations
- Does NOT break `deposit()` — deposits use `transferFrom`, not balance checks
- Does NOT break `withdraw()` — withdrawals use internal `balances` mapping
- Does NOT break `score()`/`refund()` — pure internal state

### Griefing potential
- No functions depend on `paymentToken.balanceOf(address(this))`, so unsolicited transfers cannot grief operations
- Permanent loss for the sender, but no protocol impact

---

## Sweep 11: uint96 Amount Truncation

`amount` parameter in `deposit()` is `uint96` (max: 79,228,162,514,264,337,593,543,950,335 or ~7.9e28).

In `deposit()` L103:
```solidity
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
```
The `amount` is cast to `uint256` for the transfer — no truncation here because `uint96 -> uint256` is widening.

In `score()` L126:
```solidity
uint256 total = uint256(d.amount);
```
Again widening cast. Fee calculation uses `uint256`. No overflow possible because `type(uint96).max * 5000 < type(uint256).max`.

The `uint96` type limits the maximum deal size but does not create any accounting errors. For tokens with 18 decimals, max deal = ~79.2 billion tokens — sufficient for any practical use.

---

# FINDINGS

---

## Finding [TF-1]: Fee-on-Transfer Token Causes Progressive Contract Insolvency

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,6,7,8,9 | ✗4(N/A single token) | ✗7(N/A single token)
**Rules Applied**: [R4:✗(evidence clear), R5:✓, R6:✗(no role), R8:✗(single-step deposit), R10:✓, R11:✓, R13:✗(not design-related), R14:✓, R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [TRACE:deposit(100 tokens, 2% fee)→contract receives 98→score credits 100→insolvency=2], [BOUNDARY:N deals * fee_rate * amount = cumulative insolvency], [VARIATION:fee_rate 0%→2%→5%→insolvency scales linearly]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103,L109,L126-134,L150-151
**Description**: The `deposit()` function uses `paymentToken.transferFrom(msg.sender, address(this), amount)` to pull tokens, then records `d.amount = amount` in the deal struct. If the payment token charges a fee on transfer, the contract receives fewer tokens than `amount`, but the deal records the full `amount`. When the deal settles (via `score()` or `refund()`), the full `amount` is credited to internal `balances`. Over multiple deals, `sum(balances)` progressively exceeds `paymentToken.balanceOf(address(this))`. The last user(s) to call `withdraw()` will have their transactions revert because the contract lacks sufficient tokens.

**Impact**:
- Progressive insolvency: each deal adds `amount * token_fee_rate` to the deficit
- Last withdrawers lose their entire credited balance (not just the fee portion — whoever withdraws last gets nothing)
- With N deals: total deficit = sum(amount_i * fee_rate) across all deals
- No admin rescue mechanism exists — locked deficit is permanent

**Evidence**:
```solidity
// L103: Pulls `amount` but contract may receive less
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
// L109: Records full amount regardless of actual received
d.amount = amount;
// L126-130: Credits full amount on settlement
uint256 total = uint256(d.amount);
uint256 fee = total * uint256(d.feeBps) / 10_000;
uint256 beneficiaryAmount = total - fee;
balances[d.beneficiary] += beneficiaryAmount;  // Credits more than contract holds
```

### Postcondition Analysis
**Postconditions Created**: Contract insolvency state — `sum(balances) > paymentToken.balanceOf(address(this))`
**Postcondition Types**: [BALANCE]
**Who Benefits**: Early withdrawers (first-come-first-served); late withdrawers lose funds

---

## Finding [TF-2]: Rebasing Token Balance Desynchronization

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,6,8,9 | ✗4(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✓, R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓, R13:✗(not design-related), R14:✓, R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [VARIATION:rebase direction positive→locked funds, negative→insolvency], [TRACE:negative rebase→actual_balance < sum(balances)→last withdraw reverts]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L103,L109,L157-163
**Description**: The contract uses an internal `balances` mapping for accounting, which is never adjusted for external balance changes. If `paymentToken` is a rebasing token (e.g., stETH, AMPL), the contract's actual token balance changes independently of the internal accounting. On negative rebase, `paymentToken.balanceOf(address(this))` decreases below `sum(balances)`, creating insolvency. On positive rebase, excess tokens are permanently locked with no recovery mechanism (no sweep function, no admin).

**Impact**:
- Negative rebase: insolvency — last withdrawers cannot withdraw (same as TF-1)
- Positive rebase: permanent token lock — no mechanism to recover excess tokens
- Continuous rebasing compounds the effect over time — longer-lived deals amplify desync

**Evidence**:
```solidity
// Internal accounting is static — never updates for external balance changes
balances[d.beneficiary] += beneficiaryAmount;  // L131
balances[d.operator] += fee;                    // L133
balances[depositor] += total;                   // L137
balances[msg.sender] += uint256(amt);           // L151

// Withdrawal uses internal balance, not actual balance
uint256 amount = balances[msg.sender];  // L158
paymentToken.transfer(msg.sender, amount);  // L161 — may revert if actual < internal
```

### Postcondition Analysis
**Postconditions Created**: Balance desynchronization between internal accounting and actual token balance
**Postcondition Types**: [BALANCE]
**Who Benefits**: On negative rebase — early withdrawers; on positive rebase — no one (tokens locked)

---

## Finding [TF-3]: Incompatibility with Non-Bool-Returning ERC20 Tokens (USDT)

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,8,9 | ✗4(N/A) | ✗6(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✓, R11:✓, R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [TRACE:USDT.transfer()→returns 0 bytes→ABI decoder expects 32 bytes→revert], [TRACE:revert at ABI decode level→state changes rolled back→no fund loss]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L103-104,L161-162
**Description**: The contract's IERC20 interface (L4-L7) declares `transfer` and `transferFrom` as returning `bool`. Solidity 0.8.28's ABI decoder expects exactly 32 bytes of return data for a bool. Tokens like USDT that return no data (0 bytes) from `transfer()` will cause the ABI decoder to revert. This means the contract cannot be deployed with USDT as the payment token. No fund loss occurs (revert restores state), but it represents a complete functional DoS — deposits and withdrawals are impossible.

**Impact**:
- Complete DoS if deployed with non-bool-returning token
- No fund loss (atomic reverts)
- Affects both `deposit()` (L103) and `withdraw()` (L161)
- Deployer must know to avoid these tokens; no runtime check or SafeERC20 wrapper

**Evidence**:
```solidity
// L4-L7: Interface expects bool return
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}

// L103-104: Relies on bool return
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
if (!ok) revert TokenTransferFailed();

// L161-162: Same pattern
bool ok = paymentToken.transfer(msg.sender, amount);
if (!ok) revert TokenTransferFailed();
```

Fix: Use OpenZeppelin's SafeERC20 library which handles both bool-returning and non-returning tokens.

### Postcondition Analysis
**Postconditions Created**: Total contract DoS when deployed with incompatible token
**Postcondition Types**: [EXTERNAL]
**Who Benefits**: No one — contract is non-functional

---

## Finding [TF-4]: Blacklisted Users' Funds Permanently Locked with No Recovery

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,8,9 | ✗4(N/A) | ✗6(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity per lock), R6:✗(no role), R8:✓, R10:✓, R11:✓, R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [TRACE:blacklisted beneficiary→score credits balances[beneficiary]→withdraw()→transfer reverts→tx reverts→balance restored→retry forever fails], [BOUNDARY:locked amount = entire balances[blacklisted_addr]]
**Severity**: Medium
**Location**: ThresholdGatedDrainERC20.sol:L157-163
**Description**: The `withdraw()` function transfers the user's entire balance to `msg.sender` via `paymentToken.transfer()`. If the payment token implements a blacklist (e.g., USDC, USDT), a blacklisted user's `transfer()` call will revert. Since `balances[msg.sender] = 0` at L160 is rolled back by the revert, the user's balance remains in the mapping but is permanently inaccessible. There is no alternative withdrawal mechanism (no `withdrawTo(address)`, no admin rescue, no emergency sweep). The funds are permanently locked.

This is particularly dangerous because a user may not be blacklisted when they create a deal or when the deal is scored, but may be blacklisted before they call `withdraw()`. The two-step pattern (credit to internal balance, then separate withdrawal) creates a timing window for blacklisting.

**Impact**:
- Permanent loss of funds for blacklisted users
- No recovery mechanism exists
- Affects beneficiaries, operators, and depositors equally
- Amount locked = entire `balances[addr]`, which may span multiple settled deals

**Evidence**:
```solidity
// L157-163: Only withdrawal mechanism — no alternative target
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount);  // Reverts if blacklisted
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

### Postcondition Analysis
**Postconditions Created**: Permanently locked funds in contract with no recovery path
**Postcondition Types**: [BALANCE, EXTERNAL]
**Who Benefits**: No one — funds are dead

---

## Finding [TF-5]: Deposit Reentrancy with ERC777 Tokens Allows Double Token Pull

**Verdict**: PARTIAL
**Step Execution**: ✓1,2,3,5,8,9 | ✗4(N/A) | ✗6(N/A) | ✗7(N/A)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✓, R10:✓, R11:✓, R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [TRACE:deposit(id=X)→transferFrom triggers tokensToSend→re-enter deposit(id=X)→d.amount==0 passes→second transferFrom pulls tokens→state written→return to original→state overwritten→2x tokens pulled, 1x deal recorded], [BOUNDARY:self-attack only, depositor loses own tokens]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L100-L112
**Description**: In `deposit()`, the external call `paymentToken.transferFrom()` at L103 occurs BEFORE state is written to the deal struct at L106-L112. If `paymentToken` is an ERC777 token, the `tokensToSend` hook executes during the `transferFrom`, allowing the sender to re-enter `deposit()` with the same `(msg.sender, id)`. Since `d.amount` is still 0 (state not yet written), the `DealExists` check at L101 passes, and a second `transferFrom` pulls another `amount` of tokens. Both calls then write to the same storage slot — the last writer's state persists, but 2x tokens have been transferred. The extra tokens are unaccounted for and permanently locked in the contract.

**Impact**:
- Depositor loses 1x `amount` tokens (pulled twice, only 1 deal recorded)
- Self-inflicted: only the depositor can trigger this against themselves
- Requires ERC777 token AND depositor to approve 2x amount AND re-enter during hook
- Unaccounted tokens are permanently locked (no sweep)

**Evidence**:
```solidity
// L101: Check uses storage default (0, false) — passes on re-entry
Deal storage d = deals[msg.sender][id];
if (d.amount != 0 || d.settled) revert DealExists();

// L103: External call BEFORE state writes — reentrancy window
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));

// L106-112: State written AFTER external call — second entry sees defaults
d.beneficiary = beneficiary;
d.arbiter = arbiter;
d.operator = operator;
d.amount = amount;
```

### Precondition Analysis
**Missing Precondition**: Requires paymentToken to be ERC777 (with transfer hooks) — deployer chooses token
**Precondition Type**: EXTERNAL
**Why This Blocks**: Standard ERC20 tokens do not have transfer hooks; only ERC777/ERC1363 tokens allow callback during transferFrom

### Postcondition Analysis
**Postconditions Created**: Unaccounted tokens in contract (sum of deals' amounts < actual balance)
**Postcondition Types**: [BALANCE]
**Who Benefits**: No one — self-attack, tokens are locked

---

## Finding [TF-6]: No Sweep Function for Tokens Sent Directly to Contract

**Verdict**: CONFIRMED
**Step Execution**: ✓1,2,3,5,9 | ✗4(N/A) | ✗6(N/A) | ✗7(N/A) | ✗8(single-step)
**Rules Applied**: [R4:✗(evidence clear), R5:✗(single entity), R6:✗(no role), R8:✗(single-step), R10:✗(single fixed state), R11:✓, R13:✗(not design-related), R14:✗(no aggregate variables), R15:✗(no flash-loan-accessible state), R16:✗(no oracle)]
**Depth Evidence**: [TRACE:direct ERC20 transfer to contract→no balances[] update→no withdraw path→tokens locked permanently]
**Severity**: Informational
**Location**: ThresholdGatedDrainERC20.sol (contract-level — no sweep function exists)
**Description**: The contract has no function to recover tokens sent directly to it via `paymentToken.transfer(address(contract), amount)` (unsolicited transfers). These tokens are not reflected in any internal `balances` entry and cannot be withdrawn by anyone. The contract also lacks a `receive()` or `fallback()` function, so native ETH sent to it will revert — but ERC20 tokens sent directly are silently accepted and permanently locked.

This also applies to tokens locked due to the reentrancy issue in TF-5 and the fee-on-transfer surplus in TF-1.

**Impact**:
- Permanent loss for anyone who accidentally transfers tokens directly to the contract
- No admin, no sweep, no recovery mechanism
- Low practical likelihood for standard usage, but a quality/completeness concern

**Evidence**:
```solidity
// No sweep function exists
// No receive() or fallback() for ETH
// Only withdrawal mechanism:
function withdraw() external {
    uint256 amount = balances[msg.sender];  // Only withdraws tracked balance
    ...
}
```

---

## Chain Summary

| Finding ID | Postconditions Created | Postcondition Types | Who Benefits |
|------------|----------------------|---------------------|-------------|
| TF-1 | Contract insolvency (sum(balances) > actual balance) | BALANCE | Early withdrawers at expense of late withdrawers |
| TF-2 | Balance desync between internal accounting and actual token balance | BALANCE | On negative rebase: early withdrawers. On positive: no one (locked) |
| TF-3 | Complete contract DoS (all operations revert) | EXTERNAL | No one — contract non-functional |
| TF-4 | Permanently locked funds for blacklisted users | BALANCE, EXTERNAL | No one — funds dead |
| TF-5 | Unaccounted tokens locked in contract | BALANCE | No one — self-attack, tokens locked |
| TF-6 | Permanently locked unsolicited tokens | BALANCE | No one — tokens irrecoverable |
