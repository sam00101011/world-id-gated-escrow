## DEPTH ANALYSIS: External Dependencies

---

### Target 1: ERC20 Return Value Handling — Non-Bool-Returning Tokens (U-4 / TF-3)
**Source Finding(s)**: TF-3, RE-5
**Breadth Claim**: USDT and similar non-bool-returning tokens cause permanent revert when used as paymentToken. Confirmed at Low severity.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))` L103 | Transfers tokens; Solidity 0.8.28 strict ABI decode of return value | Partially — return checked, but interface requires `bool` |
| `paymentToken.transfer(msg.sender, amount)` L161 | Transfers tokens out; same ABI decode applies | Partially — same issue |

#### Depth Analysis

**[TRACE: USDT mainnet → L103 → revert path]**

USDT on Ethereum mainnet (`0xdAC17F958D2ee523a2206206994597C13D831ec7`) does not return a value from `transfer()` or `transferFrom()`. The Solidity 0.8.28 ABI decoder expects a 32-byte bool return when the IERC20 interface declares `returns (bool)`. With USDT:
- Return data length = 0
- ABI decoder: `abi.decode(returndata, (bool))` → low-level revert because returndata.length < 32
- Error: `abi.decode` failure, not `TokenTransferFailed` — the custom revert at L104 is never reached
- State: not written (transfer reverted) — no fund loss, no state corruption
- [TRACE: deposit(any_id) with USDT as paymentToken → revert at L103 ABI decode → state never written → no tokens transferred → user loses only gas]

**[VARIATION: tokens by return-value behavior]**

| Token | Return Behavior | Compatible with this contract? |
|-------|----------------|-------------------------------|
| USDC (mainnet) | returns `true` | YES |
| DAI | returns `true` | YES |
| USDT (Ethereum mainnet) | returns nothing (0 bytes) | NO — ABI decode revert at L103 and L161 |
| BNB (old) | returns nothing | NO |
| WBTC | returns `true` | YES |
| Standard ERC20 (OpenZeppelin) | returns `true` | YES |
| Tokens returning `false` on failure | returns `false` | Caught by `if (!ok) revert TokenTransferFailed()` — correct |

**[BOUNDARY: return data length = 0 vs 32 bytes]**

The ABI decode failure happens before the `if (!ok)` check. This means:
- `bool ok = paymentToken.transferFrom(...)` — the assignment itself is the ABI decode
- When return data is 0 bytes, this is a low-level revert — transaction reverts, state unchanged
- Corrected fix: `SafeERC20.safeTransferFrom` from OpenZeppelin performs a low-level call and handles empty return data (treats 0-byte success return as `true`)

**Devil's Advocate**: What would make this more exploitable?
- If a fee-on-transfer token AND non-bool-returning at the same time existed as paymentToken, the insolvency finding (U-1) would also apply — but these are mutually exclusive preconditions to the DoS finding.
- Could a flash loan make this exploitable? No — if USDT is the paymentToken, the contract is DoS'd at the token level, not the contract level. No flash loan can bypass the ABI decode failure.
- The DoS is permanent until a new deployment (immutable paymentToken).

**Chain Check**: Does any other finding enable this? U-12 (no zero-address constructor check) — if paymentToken is set to address(0) at deploy time (a different constructor failure mode) this finding doesn't trigger. No enabler relationship.

**Production Verified?**: No — UNVERIFIED token address. But the ABI decode behavior of USDT is well-documented [CODE-TRACE].

#### Verdict
- [x] CONFIRMED: Defense mechanism (`if (!ok) revert`) is bypassed by tokens that return nothing because the revert happens in ABI decode BEFORE the check executes. The finding is correctly classified Low — DoS only, no fund loss. No upgrade warranted.

**Depth finding**: No change from breadth verdict. CONFIRMED at Low severity.

---

### Target 2: Deposit Reentrancy with Malicious Token / ERC777 (U-7 / TF-5)
**Source Finding(s)**: TF-5, SA-5 (static note on different-id path)
**Breadth Claim**: PARTIAL verdict. ERC777 `tokensToSend` hook fires before state write, allowing same-id reentrant deposit. Self-attack only — depositor loses 2x tokens but only one deal recorded. Third-party attack path not confirmed.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))` L103 | ERC777: fires `tokensToSend` hook on sender BEFORE transfer completes | No — state writes are AFTER this call |
| Reentrant call to `deposit(same_id, ...)` | `d.amount == 0` still at reentry → DealExists check passes | No — DealExists check at L101 uses `d.amount != 0` which is 0 at reentry point |

#### Timing Windows
- ERC777 `tokensToSend`: fires synchronously during `transferFrom`, before the call returns
- Window: between L103 (transferFrom call) and L106 (first state write)
- In that window: deals[msg.sender][id].amount == 0, deals[msg.sender][id].settled == false
- DealExists check condition: `d.amount != 0 || d.settled` — both false → reentry succeeds

#### Analysis

**[TRACE: ERC777 same-id reentry path]**

```
Alice calls deposit(id=X, beneficiary=Bob, arbiter=Carol, amount=100)
  → L100: d = deals[Alice][X]   // d.amount == 0, d.settled == false
  → L101: DealExists check passes (d.amount==0, !d.settled)
  → L103: paymentToken.transferFrom(Alice, contract, 100)
    → ERC777 fires tokensToSend hook on Alice's contract
    → Alice's hook calls deposit(id=X, beneficiary=Eve, arbiter=Mallory, amount=100)
      → L100: d = deals[Alice][X]   // d.amount STILL 0 (outer call hasn't written yet)
      → L101: DealExists passes again
      → L103: paymentToken.transferFrom(Alice, contract, 100)  // Second 100 pulled
      → L106-L112: d.beneficiary=Eve, d.arbiter=Mallory, d.amount=100, ...
      → [INNER CALL RETURNS]
    → ERC777 hook returns
  → L103 outer transferFrom completes (first 100 tokens transferred)
  → L106-L112: d.beneficiary=Bob, d.arbiter=Carol, d.amount=100, ...  // OVERWRITES inner call
  → [OUTER CALL RETURNS]
```

**[VARIATION: same-id reentrancy outcomes]**

- Alice approves 200 tokens (prerequisite)
- After both calls: 200 tokens in contract, but `deals[Alice][X]` records OUTER call parameters (Bob as beneficiary, Carol as arbiter)
- The inner deal (Eve/Mallory) is completely overwritten
- Alice effectively sent 200 tokens but has one deal for 100 — Alice loses 100 tokens permanently
- These 100 tokens are in the contract but in no `balances[]` entry and in no `deals[]` entry
- **The 100 extra tokens ARE permanently locked in the contract with no recovery path**

**[BOUNDARY: is this self-attack only?]**

The ERC777 `tokensToSend` interface hook fires on the TOKEN SENDER (the `from` address in `transferFrom`). When `transferFrom(msg.sender, contract, amount)` is called:
- The hook fires on `msg.sender` (Alice) — the original depositor
- Not on any other address
- Third-party attack (Alice attacking Bob): Bob would need to be the `from` address in the transferFrom. But `deposit()` is called by `msg.sender` who is always the depositor — so `transferFrom(msg.sender, ...)` always fires hooks on the caller.
- **Conclusion**: This is strictly a self-attack. A third-party cannot exploit this because they don't control the hook that fires during another user's deposit.

**[TRACE: different-id reentry path]**

Alice calls `deposit(id=X, amount=100)` → hook fires → Alice reenters with `deposit(id=Y, amount=50)`:
- `deals[Alice][Y]` is a DIFFERENT slot — completely independent
- Inner call succeeds fully: deals[Alice][Y] created with amount=50, 50 tokens transferred
- Outer call continues: deals[Alice][X] created with amount=100, 100 tokens transferred
- Total pulled: 150 tokens. Two valid deals created for Alice.
- **This is NOT an attack on any third party.** Alice chose to create two deals. She must have approved 150+ tokens.
- Impact: Alice creates more deals than intended if hook misfires — but this is bounded by Alice's own token approval. No third party is affected.

**Devil's Advocate**: What would make this exploitable beyond self-attack?
- If the `tokensToSend` hook were on the RECIPIENT (contract) instead of sender — but ERC777 fires `tokensToSend` on sender, `tokensReceived` on recipient
- The contract doesn't implement `IERC777Recipient` so `tokensReceived` would NOT fire even if a hook tried to call it
- What if Alice's same-id reentry passes different beneficiary/arbiter and then the OVERWRITTEN deal with outer parameters is settled to the inner-call's attackers? Not possible — the outer call ALWAYS overwrites the inner call struct because outer writes happen last (L106-112 executes after the inner completes at L103 outer return)
- **Result**: The self-attack is real (Alice permanently locks 100 tokens) but no third-party harm is possible

**Chain Check**: Does any finding enable a third-party ERC777 attack? No. The `tokensToSend` hook fires on the depositor only. No finding creates a path for a different user to trigger hooks during Alice's deposit.

**Production Verified?**: No ERC777 production address for paymentToken known. Behavior is [CODE] level.

#### Verdict
- [x] REFINED: The breadth finding (TF-5) is PARTIAL because it correctly identifies the self-attack but leaves the third-party path unresolved. This depth analysis confirms: **third-party attack is impossible** due to ERC777 hook firing on the sender only. The finding should be upgraded from PARTIAL to CONFIRMED (self-attack vector), but the severity remains Low — self-inflicted, bounded by own approval.

**Depth finding DEPTH-EX-1**: Upgrades TF-5/U-7 from PARTIAL to CONFIRMED. Self-attack confirmed, third-party attack path REFUTED.

---

### Target 3: withdraw() CEI Pattern Verification + ERC777 tokensReceived (Withdrawal Reentrancy)
**Source Finding(s)**: External production behavior file, attack_surface.md note on withdraw()
**Breadth Claim**: withdraw() follows CEI — balance zeroed before transfer. Safe.

#### External Call Analysis

| Call | Side Effects | Accounted For? |
|------|--------------|----------------|
| `paymentToken.transfer(msg.sender, amount)` L161 | ERC777: fires `tokensReceived` hook on recipient | Partially analyzed — CEI noted but tokensReceived not traced |

#### Analysis

**[TRACE: ERC777 tokensReceived reentry on withdraw()]**

```
Alice calls withdraw()
  → L158: amount = balances[Alice]   // e.g., 100
  → L159: if (amount == 0) revert   // passes
  → L160: balances[Alice] = 0       // BALANCE ZEROED HERE — CEI applied
  → L161: paymentToken.transfer(Alice, 100)
    → ERC777 fires tokensReceived hook on Alice's account
    → Alice's hook calls withdraw()
      → L158: amount = balances[Alice]   // = 0 (already zeroed)
      → L159: revert NoBalance()         // BLOCKED
    → [INNER CALL REVERTS]
  → [OUTER CALL CONTINUES]
  → L163: emit Withdrawal(Alice, 100)
```

**[BOUNDARY: balance = 0 at reentry point]**

The CEI pattern is correctly applied:
- L160 zeros the balance before L161 calls transfer
- Any reentrant withdraw() finds `balances[msg.sender] == 0` and hits `revert NoBalance()`
- The balance cannot be re-zeroed (already 0), so there's no double-spend
- This is correctly safe

**[VARIATION: multiple creditors reentry scenario]**

Could a malicious `tokensReceived` hook call OTHER functions that manipulate state?
- `score()`: requires being the arbiter of an active deal. Alice controls her own hooks but not deal arbitership for others. A malicious recipient could score a deal where they are arbiter — but that score() writes to `balances[beneficiary]` and `balances[operator]`, not `balances[msg.sender]`. No double-withdrawal possible.
- `deposit()`: a reentrant deposit during withdrawal would pull NEW tokens from Alice (requiring separate approval) and create a NEW deal. No interaction with the withdrawal in progress.
- `refund()`: requires a deal past deadline. Could credit `balances[Alice]` again. Then... but Alice's hook would need to call refund() on a matured deal. This would re-credit `balances[Alice]` AFTER it was zeroed. Then the withdrawal completes. But Alice doesn't get a second withdrawal from the current call — the current withdraw() only sends `amount` (captured before zeroing). The refund() credit is a NEW balance entry credited AFTER the current call zeroed the old balance. This is fine — the refund credit would be available for a FUTURE withdraw() call.

**Devil's Advocate**: Any way to double-withdraw?
- The balance is zeroed before the external call. The captured `amount` variable (stack) is fixed. Even if `balances[Alice]` is modified after zeroing, the current transfer uses the already-captured stack value. No double-spend is possible.

**Chain Check**: No finding creates a state where the CEI pattern can be bypassed.

**Production Verified?**: [CODE] evidence — the CEI pattern is visible at L160-L161.

#### Verdict
- [x] CONFIRMED: withdraw() CEI pattern is correctly implemented. No reentrancy vulnerability exists.

**Depth finding**: This confirms the breadth observation. No new finding generated. Withdrawal reentrancy is REFUTED.

---

### Target 4: MEV Vector Analysis on score()
**Source Finding(s)**: Depth assignment (MEV analysis target)
**Breadth Claim**: No explicit MEV analysis performed. score() changes balance state.

#### Analysis

**What score() does**:
- L118-L140: Arbiter-only function, gates on `msg.sender != d.arbiter`
- Writes to `balances[beneficiary]` or `balances[depositor]` (no price or rate change)
- No exchange rate, no price, no oracle reads
- No slippage parameters

**[TRACE: front-run score() attack]**

Can a depositor or beneficiary profitably front-run or sandwich score()?

1. **Front-running score()**: Alice (depositor) sees arbiter's pending score() transaction in mempool. If the score will PASS (funds go to beneficiary), Alice cannot cancel the deposit (settled=false still, refund() blocked before deadline). Alice cannot re-assign the arbiter after creation. No profitable front-run exists for Alice.

2. **Back-running score()**: After score() writes to `balances[beneficiary]`, the beneficiary can call withdraw(). A bot could batch score() + withdraw() in one transaction (if they control both arbiter and beneficiary). But this is not MEV in the attack sense — it's just atomic settlement, which is a normal usage pattern.

3. **Sandwich attack**: Score changes `balances[]`, not a price curve. No sandwich opportunity exists — there is no rate or price that can be exploited between two blocks.

**[VARIATION: score value at threshold boundary]**

Score value `value >= d.threshold` determines routing. If an arbiter sets exactly `value = threshold - 1` vs `value = threshold`:
- MEV analysis: can a miner/searcher intercept the score transaction and change `value`?
- Solidity 0.8.28: function parameters are calldata, not modifiable by miners
- No MEV opportunity here — score() is a privileged function (arbiter-only). A searcher cannot call score() on someone else's deal.

**[BOUNDARY: feeBps = 0 vs feeBps = 5000 score routing]**

When feeBps=5000 and deal passes:
- `fee = amount * 5000 / 10000 = amount/2`
- `beneficiaryAmount = amount/2`
- Both credited in the same transaction — no ordering attack is possible

**Devil's Advocate**: Is there any MEV?
- An operator could self-register, then front-run a deposit that uses their address as operator by deregistering (`setOperatorRegistration(false)`) before the deposit transaction. The deposit would then revert at L97 `UnregisteredOperator`. This is a DoS on depositor, not profit-generating MEV. However, this is already covered conceptually by RE-4/U-9 (operator deregistration has no effect on existing deals — but it CAN affect pending deposits).
- **Finding**: A registered operator can deregister BETWEEN when a depositor decides to use them and when the transaction is mined. This could cause unexpected reverts for depositors who front-run to a specific operator.

**Chain Check**: RE-4 (U-9) covers operator deregistration effect on existing deals — that finding notes deregistration has no effect on EXISTING deals. The front-run of a PENDING deposit is a different scenario, but the operator has no incentive to do this (they lose fees).

**Production Verified?**: No production address to verify.

#### Verdict
- [x] CONFIRMED: No MEV attack exists against score(). The function is arbiter-only and changes only internal balance mappings (no price/rate). No sandwich, no front-run, no flash loan opportunity.
- REFINED: Minor observation about operator griefing a depositor's pending transaction by deregistering between intent and mining — but this has no profit motive and is bounded by RE-4/U-9 analysis.

**Depth finding**: No new exploitable MEV finding. Score() MEV is REFUTED.

---

## Finding [DEPTH-EX-1]: ERC777 Deposit Reentrancy — Self-Attack Confirmed, Third-Party Attack REFUTED

**Verdict**: CONFIRMED (self-attack only; upgraded from PARTIAL)
**Step Execution**: ✓1,2,3,4,5 | ✗6(no role — self-attack) | ✓7,8
**Rules Applied**: [R4:✗(evidence clear)], [R5:✗(single entity — self-attack only)], [R6:✗(no role)], [R8:✓(IbE ordering verified)], [R10:✓], [R11:✓], [R15:✗(no flash-loan-accessible state change)]
**Depth Evidence**: [TRACE:ERC777-tokensToSend→same-id-reentry→100-tokens-permanently-locked], [VARIATION:same-id vs different-id reentry produces different outcomes], [BOUNDARY:d.amount==0 at reentry confirms DealExists bypassed]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L100-L115
**Description**: When paymentToken is an ERC777 token, the `tokensToSend` hook fires on the depositor during `transferFrom` at L103, BEFORE the state writes at L106-L112. At this moment, `deals[msg.sender][id].amount == 0` and `deals[msg.sender][id].settled == false`, so the `DealExists` check at L101 passes a second time. A malicious or misconfigured ERC777 depositor can trigger a same-id reentrant deposit, causing 2x the intended token amount to be pulled from the depositor's balance. The inner call writes its deal parameters (L106-L112), then the outer call overwrites them with the outer call's parameters. The inner call's 100 tokens are permanently locked in the contract — they are in no `balances[]` entry and recorded in no `deals[]` entry after the overwrite.

Third-party attack is impossible: ERC777 `tokensToSend` fires on the token SENDER (msg.sender), not any other address. A third party cannot trigger hooks during another user's deposit.

**Impact**: Self-inflicted fund loss. Depositor permanently loses `amount` tokens if same-id reentry occurs. The overwritten tokens are stuck in the contract forever (U-11 pattern — in this case not from unsolicited transfer but from reentrancy overwrite). Requires: (1) ERC777 as paymentToken, (2) depositor's own hook to call deposit() again with same id, (3) depositor approves ≥2× amount.

**Evidence**:
```solidity
// L100-L104: DealExists check runs before state write
Deal storage d = deals[msg.sender][id];
if (d.amount != 0 || d.settled) revert DealExists();   // d.amount == 0 at reentry
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));  // ERC777 hook fires HERE

// L106-L112: State written AFTER the transfer — reentrant call overwrites
d.beneficiary = beneficiary;
d.arbiter = arbiter;
d.operator = operator;
d.amount = amount;
```

### Precondition Analysis (PARTIAL on third-party path)
**Missing Precondition** (for third-party attack): Attacker must be the token sender in `transferFrom` — only possible if the attacker is the depositor themselves.
**Precondition Type**: EXTERNAL (ERC777 token behavior)
**Why This Blocks**: `tokensToSend` hook is keyed to the FROM address (msg.sender). A third party can never be the FROM address in another user's deposit.

---

## Finding [DEPTH-EX-2]: Non-Bool-Returning Tokens — ABI Decode Failure Bypasses Custom Error

**Verdict**: CONFIRMED (refines breadth finding TF-3/U-4 with additional evidence)
**Step Execution**: ✓1,2,3,5 | ✗4(N/A) | ✗6(N/A — no role) | ✗7(N/A — token-level)
**Rules Applied**: [R4:✗(clear)], [R5:✗(single entity)], [R6:✗(no role)], [R8:✗(single-step)], [R10:✓], [R11:✓], [R15:✗(no flash-loan-accessible state)]
**Depth Evidence**: [TRACE:USDT-mainnet→L103-ABI-decode→revert-before-custom-error], [VARIATION:tokens-by-return-value-behavior table], [BOUNDARY:return-data-length-0-vs-32-bytes]
**Severity**: Low
**Location**: ThresholdGatedDrainERC20.sol:L103-L104, L161-L162
**Description**: The custom error check `if (!ok) revert TokenTransferFailed()` at L104 and L162 is unreachable for non-bool-returning tokens. The ABI decode failure happens at the assignment `bool ok = paymentToken.transferFrom(...)` — before the conditional check executes. For tokens like USDT on Ethereum mainnet (returns 0 bytes from transfer/transferFrom), the Solidity 0.8.28 ABI decoder reverts with a generic error rather than the descriptive `TokenTransferFailed`. This is a permanent DoS: no deposits or withdrawals are possible if such a token is used as paymentToken.

No fund loss occurs on deployment with a non-bool-returning token — the DoS prevents any state changes. However, if a workaround is attempted (different IERC20 interface), the intended `if (!ok)` defense logic is effectively dead code for this token class.

**Impact**: Full DoS on all deposit() and withdraw() operations. Contract is permanently non-functional with non-bool-returning token. Deployer must be aware of token compatibility before deploying with USDT on Ethereum mainnet, BNB (old), or similar tokens. Fix: use OpenZeppelin's `SafeERC20.safeTransferFrom` / `SafeERC20.safeTransfer` which handles 0-byte return as success.

**Evidence**:
```solidity
// IERC20 interface declares returns (bool) — Solidity ABI decoder expects 32-byte return
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
}
// If token returns 0 bytes: ABI decode fails at assignment, L104 never reached
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount)); // L103
if (!ok) revert TokenTransferFailed(); // L104: unreachable for non-bool tokens
```

---

## Finding [DEPTH-EX-3]: withdraw() Reentrancy REFUTED — CEI Pattern Confirmed

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4,5 | ✗6(N/A) | ✓7,8
**Rules Applied**: [R4:✗(evidence clear)], [R8:✓(multi-step verified — CEI present)], [R10:✓], [R11:✓]
**Depth Evidence**: [TRACE:ERC777-tokensReceived→reentrant-withdraw()→balances[Alice]==0→NoBalance-revert], [BOUNDARY:balance-zeroed-at-L160-before-L161-transfer], [VARIATION:refund()-during-withdraw()-hook-creates-new-balance-entry-not-double-spend]
**Severity**: N/A (REFUTED)
**Location**: ThresholdGatedDrainERC20.sol:L157-L164
**Description**: The withdraw() function correctly zeros `balances[msg.sender]` at L160 BEFORE calling `paymentToken.transfer(msg.sender, amount)` at L161. Any reentrant call to withdraw() encounters `balances[msg.sender] == 0` and reverts with `NoBalance`. The pre-captured stack variable `amount` is unaffected by any reentrancy. No double-withdrawal is possible.

A more sophisticated variant (using refund() in the reentrant hook to re-credit balances) also fails to create a double-spend: the refund() credit is a NEW balance entry added AFTER the current withdrawal zeroed the old balance. This new credit would only be available for a FUTURE withdraw() call.

**Evidence** (defense mechanism, [CODE]):
```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender];    // L158: capture
    if (amount == 0) revert NoBalance();      // L159: gate
    balances[msg.sender] = 0;                 // L160: ZERO BEFORE TRANSFER (CEI)
    bool ok = paymentToken.transfer(msg.sender, amount);  // L161: external call
    if (!ok) revert TokenTransferFailed();    // L162: revert on failure
    emit Withdrawal(msg.sender, amount);      // L163
}
```

### Precondition Analysis
**Missing Precondition**: Any reentrancy during L161 finds `balances[msg.sender] == 0` — the precondition for double-spend (non-zero balance at reentry) is destroyed by the CEI pattern.
**Precondition Type**: BALANCE
**Why This Blocks**: CEI pattern guarantees balance is 0 when control returns to attacker's hook.

---

## Finding [DEPTH-EX-4]: score() MEV — No Exploitable Vector

**Verdict**: REFUTED
**Step Execution**: ✓1,2,3,4 | ✗5,6,7(N/A — arbiter-only, no price/rate)
**Rules Applied**: [R4:✗(clear)], [R5:✗(single entity)], [R6:✓(arbiter is SEMI_TRUSTED — unilateral control analyzed)], [R15:✗(no flash-loan-accessible balance precondition in score())]
**Depth Evidence**: [TRACE:score()-calldata-fixed→no-parameter-modification-by-searcher], [VARIATION:score-at-threshold-minus-1-vs-threshold-routing-analyzed], [BOUNDARY:feeBps=5000-both-splits-in-same-tx-no-ordering-attack]
**Severity**: N/A (REFUTED)
**Location**: ThresholdGatedDrainERC20.sol:L118-L140
**Description**: score() has no MEV attack surface. The function is arbiter-only (L122: `if (msg.sender != d.arbiter) revert NotArbiter()`) — no searcher can call it. score() changes only internal `balances[]` mappings, not any exchange rate, price curve, or oracle. There is no slippage parameter to manipulate. No sandwich or front-run is profitable against this function.

The only MEV-adjacent observation is a minor griefing vector: an operator can call `setOperatorRegistration(false)` between when a depositor prepares their deposit transaction and when it is mined, causing the deposit to revert at L97. This has no profit motive for the operator (they lose fees by deregistering) and is addressed by U-9's design observation.

---

## Chain Summary

| Finding ID | Location | Root Cause | Verdict | Severity | Precondition Type | Postcondition Type |
|------------|----------|-----------|---------|----------|-------------------|-------------------|
| DEPTH-EX-1 | L100-L115 | IbE ordering in deposit(); ERC777 tokensToSend hook; DealExists check reads d.amount (still 0 pre-state-write) | CONFIRMED (upgraded from PARTIAL) | Low | EXTERNAL (ERC777 paymentToken) | BALANCE (tokens permanently locked — self-inflicted) |
| DEPTH-EX-2 | L103-L104, L161-L162 | Solidity 0.8.28 ABI decode expects 32-byte bool; non-bool-returning tokens return 0 bytes → decode fails before if (!ok) check | CONFIRMED (depth evidence added to TF-3/U-4) | Low | EXTERNAL (non-bool-returning ERC20 paymentToken) | EXTERNAL (full DoS — no deposits or withdrawals) |
| DEPTH-EX-3 | L157-L164 | CEI pattern correctly applied at L160; balance = 0 before external call | REFUTED | N/A | BALANCE (zeroed before call) | — (no exploit) |
| DEPTH-EX-4 | L118-L140 | score() is arbiter-only; changes only balances[]; no price/rate | REFUTED | N/A | ACCESS (arbiter-only gate) | — (no MEV surface) |

---

## Notes

**DEPTH-EX-1**: Upgrades TF-5/U-7 from PARTIAL to CONFIRMED (Low). Third-party attack path definitively REFUTED. Self-attack confirmed with concrete token accounting trace.

**DEPTH-EX-2**: Adds depth evidence tags [TRACE], [VARIATION], [BOUNDARY] to support existing TF-3/U-4 confirmed finding. No severity change.

**DEPTH-EX-3 and DEPTH-EX-4**: Refuted as claimed — provide confirmed defense evidence for withdraw() CEI and score() MEV.
