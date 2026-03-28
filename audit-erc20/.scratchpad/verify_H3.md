# Verification: H-3

## Verdict: CONFIRMED

## RAG Evidence
- Historical precedent: YES
- Similar exploits: Blacklist-induced fund lock is a canonical finding in escrow/payment contracts using USDC, USDT, or other compliance tokens. Found in multiple audit reports: contracts that only implement `withdraw()` to `msg.sender` with no `withdrawTo(address)` fallback are vulnerable to permanent lock when the token issuer exercises blacklisting. Solodit has numerous entries for this pattern in escrow protocols.
- Pattern confidence: HIGH

## Pre-Verification Analysis

### Question 1: What is the EXACT bug?
`withdraw()` at L157-163 executes `paymentToken.transfer(msg.sender, amount)` where `msg.sender` is hardcoded as both the authorization check (`balances[msg.sender]`) and the transfer destination. There is no `withdrawTo(address recipient)` variant, no admin rescue function, and no admin role exists in the contract. If `paymentToken` blacklists `msg.sender` after funds are credited to `balances[msg.sender]`, the transfer always reverts and the funds can never be extracted.

### Question 2: What OBSERVABLE difference proves it?
- Before blacklisting: `withdraw()` succeeds, `balances[beneficiary]` goes to 0, tokens transferred
- After blacklisting: `withdraw()` reverts with "account is blacklisted", `balances[beneficiary]` remains unchanged, tokens stay in contract
- No other function call can move those tokens to any address

### Question 3: What is the EXACT assertion?
```
// After blacklisting:
vm.prank(beneficiary);
vm.expectRevert(); // "account is blacklisted" from token.transfer()
drain.withdraw();

// Balance unchanged (permanently locked):
assertEq(drain.balanceOf(beneficiary), creditedAmount, "BUG: permanently locked");
```

## Pre-PoC Feasibility Gates

### Gate F1: Reachability - PASS
- Entry: `withdraw()` is public, called by blacklisted address directly
- The blacklisting happens at the token level (outside the contract), making it an external state change that the contract cannot prevent or detect
- The `withdraw()` function has no mechanism to route funds to an alternative address

### Gate F2: Math Bounds - PASS
- The bug triggers for any non-zero internal balance - no specific parameter domain required
- Any amount from 1 wei upward is permanently locked once the holder is blacklisted
- USDC blacklisting is real and actively used (e.g., Tornado Cash-related addresses, sanctioned entities)
- The contract is deployed with an immutable `paymentToken` - if USDC/USDT is chosen, this applies to all deals

## Evidence Audit

| Claim | Evidence Source | Tag | Valid for REFUTED? |
|-------|-----------------|-----|-------------------|
| `withdraw()` hardcodes `msg.sender` as transfer destination (L161) | ThresholdGatedDrainERC20.sol:L157-163 | [CODE] | YES |
| No `withdrawTo(address)` function exists in the contract | ThresholdGatedDrainERC20.sol (full file) | [CODE] | YES |
| No admin role exists in the contract | ThresholdGatedDrainERC20.sol + design_context.md:L48 | [CODE] | YES |
| No rescue/sweep/emergency function exists | ThresholdGatedDrainERC20.sol (full file) | [CODE] | YES |
| Blacklisted address cannot receive tokens (token transfer reverts) | MockBlacklistToken (test) | [MOCK] | NO (supports CONFIRMED) |
| Beneficiary's withdraw() reverts after blacklisting | Test execution output | [MOCK] | NO (supports CONFIRMED) |
| Internal balance remains unchanged after failed withdraw | Test execution output | [MOCK] | NO (supports CONFIRMED) |

All critical claims about the production contract's lack of escape paths are supported by [CODE] evidence. The mock demonstrates the external token behavior that triggers the lock.

## Bug Mechanism

The contract uses a pull-payment pattern: funds accumulate in `balances[account]` and the account calls `withdraw()` to extract them. The `withdraw()` function at L157-163:

```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount);  // L161: msg.sender hardcoded
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

The transfer destination is permanently `msg.sender`. For compliance tokens (USDC, USDT, BUSD) that implement blacklisting:

**Attack sequence:**
1. Depositor creates deal with beneficiary as payee
2. Arbiter scores deal as passing → `balances[beneficiary] += beneficiaryAmount` at L131
3. Token issuer (USDC Centre, Tether) blacklists the beneficiary address (e.g., sanctions compliance, AML action, court order, or exploit response)
4. Beneficiary calls `withdraw()` → `paymentToken.transfer(beneficiary, amount)` reverts
5. `balances[beneficiary]` remains at the credited amount (balance was cleared at L160, then the revert undoes it - Solidity reverts clear the entire transaction)

**Actually**: The balance IS set to 0 at L160, then the transfer fails at L161, causing the entire transaction to revert. This means the balance is restored to the credited amount by the revert. The funds are permanently locked.

**All three roles are affected:**
- Beneficiary: primary case (9 ETH locked in test)
- Operator: fee accumulates in `balances[operator]`, same lock applies (1 ETH locked)
- Depositor: failed deals credit refund to `balances[depositor]`, same lock applies (10 ETH locked)

**No escape path exists:**
- No `withdrawTo(address recipient)` for alternative destination
- No admin role (design_context.md confirms: "The contract has no privileged admin")
- No `rescueTokens()`, `sweep()`, or `emergencyWithdraw()`
- No other party (arbiter, other depositors) can withdraw on behalf of blacklisted address - `balances[msg.sender]` enforces strict self-service

## Test Output

```
Ran 4 tests for test/Test_H3_BlacklistedFundLock.t.sol:Test_H3_BlacklistedFundLock
[PASS] test_H3_blacklistedBeneficiary_fundsLocked() (gas: 238376)
Logs:
  === H-3: Blacklisted Beneficiary - Permanent Fund Lock Proof ===

  Step 1: Deal created. Amount deposited: 10000000000000000000
  Step 2: Deal scored (passed). Beneficiary internal balance: 9000000000000000000
          Operator internal balance: 1000000000000000000

  Step 3: Beneficiary blacklisted by token issuer.
          Internal balance still exists: 9000000000000000000

  Step 4: Beneficiary attempts withdraw()...
          withdraw() REVERTED (as expected - BUG CONFIRMED)

  Step 5: Balance still stuck at: 9000000000000000000
          Tokens permanently locked - no alternative exit path

  [BUG CONFIRMED] Beneficiary has 9000000000000000000 locked permanently

[PASS] test_H3_blacklistedDepositor_refundLocked() (gas: 197828)
Logs:
  === H-3: Blacklisted Depositor - Refund Lock Proof ===

  Depositor refund credited: 10000000000000000000
  Depositor blacklisted after refund credited.
  Depositor's withdraw() REVERTED
  [BUG CONFIRMED] Depositor's refund permanently locked: 10000000000000000000

[PASS] test_H3_blacklistedOperator_feeLocked() (gas: 226649)
Logs:
  === H-3: Blacklisted Operator - Fee Lock Proof ===

  Operator fee credited: 1000000000000000000
  Operator blacklisted by token issuer.
  Operator's withdraw() REVERTED
  [BUG CONFIRMED] Operator fee permanently locked: 1000000000000000000

[PASS] test_H3_noAlternativeWithdrawalPath() (gas: 205422)
Logs:
  === H-3: No Alternative Withdrawal Path - Code Trace ===

  Code trace confirms: only withdraw() exists as exit path
  withdraw() always calls paymentToken.transfer(msg.sender, amount)
  No withdrawTo(), no adminRescue(), no admin role in contract
  [BUG CONFIRMED] Permanently locked amount: 10000000000000000000

Suite result: ok. 4 passed; 0 failed; 0 skipped; finished in 942.71µs
```

### Execution Result
- **Compiled**: YES (attempts: 1)
- **Result**: PASS (all 4 tests)
- **Fuzz variant**: NOT_APPLICABLE (the vulnerability is structural - any non-zero balance + any blacklisting causes permanent lock; parameter fuzzing adds no additional signal)
- **Evidence Tag**: [POC-PASS]

## Key Evidence

| Metric | Value |
|--------|-------|
| Beneficiary credited balance | 9 ETH |
| Operator credited balance | 1 ETH |
| Depositor refund credited | 10 ETH |
| Beneficiary withdraw() result | REVERT ("account is blacklisted") |
| Balance after failed withdraw | 9 ETH (unchanged - tx reverted) |
| Alternative withdrawal paths | 0 (confirmed by code inspection) |
| Admin rescue mechanism | NONE (no admin role in contract) |

## Devil's Advocate Check

**"What would make this exploitable but not a bug?"**
One could argue that using USDC/USDT as `paymentToken` in an escrow is a deployment decision and users accept the token's compliance mechanisms. However:
1. The contract provides no warning or mechanism to protect users from this outcome
2. The depositor choosing the token does not imply the beneficiary consents to potential fund seizure via escrow lock
3. A simple `withdrawTo(address)` would completely mitigate this without changing any trust assumptions
4. The standard mitigation is well-known and trivially implementable

**"Could the blacklisted user recover funds via a different path?"**
Checked all functions: `deposit()`, `score()`, `refund()`, `setOperatorRegistration()`, `balanceOf()`. None allow withdrawal to an alternative address. The `withdraw()` function is the sole exit and it strictly transfers to `msg.sender`.

## Severity Assessment

**Severity: MEDIUM**
- Impact: HIGH (permanent fund loss for affected address - funds credited but irrecoverable)
- Likelihood: LOW-MEDIUM (requires paymentToken to have blacklisting + specific user to be blacklisted)
  - Common blacklistable tokens: USDC (6B+ circulating), USDT, BUSD - very common payment tokens for escrow
  - Blacklisting events: relatively rare but real (Tornado Cash, sanctions enforcement)
- Matrix: High impact × Low-Medium likelihood = MEDIUM
- Note: The affected user loses their funds completely; there is no partial recovery or time-bounded risk. The permanence of the lock (no admin, no rescue) maximizes the per-incident impact.
- Downgrade consideration: The impact is bounded to individual users who happen to be blacklisted (not a protocol-wide drain), and requires an external actor (token issuer) to trigger. This supports MEDIUM rather than HIGH.
