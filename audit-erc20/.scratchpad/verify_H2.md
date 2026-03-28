# Verification: H-2

## Verdict: CONFIRMED

## RAG Evidence
- Historical precedent: YES
- Similar exploits: Rebasing token accounting desync is a well-documented class (aToken/stETH integration bugs, AMPL-based protocol insolvency). The pattern of "internal balance mapping not syncing with rebasing token balance" has been found in multiple audits including yield aggregators and escrow contracts.
- Pattern confidence: HIGH

## Pre-Verification Analysis

### Question 1: What is the EXACT bug?
`balances[account]` (internal mapping) is credited at L131, L133, L137, L151 based on the `amount` field from the deal struct. This amount is fixed at deposit time. If `paymentToken` is a rebasing token, the actual token balance held by the contract (`paymentToken.balanceOf(address(this))`) can shrink (negative rebase) or grow (positive rebase) after deposits without any corresponding update to the internal `balances` mapping.

### Question 2: What OBSERVABLE difference proves it?
- After negative rebase: `sum(balances[all accounts]) > paymentToken.balanceOf(address(this))`
- The last withdrawer's `paymentToken.transfer(msg.sender, amount)` at L161 reverts because the contract lacks sufficient actual tokens
- After positive rebase: `paymentToken.balanceOf(address(this)) > sum(balances[all accounts])` with no function to recover excess

### Question 3: What is the EXACT assertion?
```
assertGt(sumInternalBalances, contractBalanceAfterRebase, "insolvency");
// Last withdrawer: vm.expectRevert() on drain.withdraw()
// Positive rebase: assertGt(residualBalance, 0, "excess locked")
```

## Pre-PoC Feasibility Gates

### Gate F1: Reachability - PASS
- Entry: `deposit()` accepts any IERC20 token set in constructor
- The contract is deployed with a specific `paymentToken` (immutable)
- If that token is rebasing, the vulnerability is active for ALL users of the contract
- No access control on the affected path

### Gate F2: Math Bounds - PASS
- Negative rebase of even 1 wei causes insolvency if the last withdrawer's credited amount exceeds actual balance
- In practice, stETH rebases daily; AMPL rebases frequently; aTokens accrue/deplete continuously
- The effect compounds across multiple depositors - a 10% negative rebase on a 20 ETH contract creates a 2 ETH shortfall, making the last 2 ETH of withdrawals impossible

## Evidence Audit

| Claim | Evidence Source | Tag | Valid for REFUTED? |
|-------|-----------------|-----|-------------------|
| `balances` mapping credits fixed `amount` at settlement | ThresholdGatedDrainERC20.sol:L126-137 | [CODE] | YES |
| `withdraw()` calls `paymentToken.transfer(msg.sender, amount)` with internal balance | ThresholdGatedDrainERC20.sol:L157-163 | [CODE] | YES |
| No rebase callback, sync function, or sweep function exists | ThresholdGatedDrainERC20.sol (full file) | [CODE] | YES |
| Rebasing mock correctly shrinks actual balance while internal balance stays fixed | MockRebasingToken (test) | [MOCK] | NO (only supports CONFIRMED) |
| Last withdrawer's transfer() reverts after negative rebase | Test execution output | [MOCK] | NO (supports CONFIRMED) |
| Excess tokens from positive rebase are unrecoverable | Test execution output | [MOCK] | NO (supports CONFIRMED) |

Note: All critical claims about the production contract mechanism are supported by [CODE] evidence. Mock evidence supports the CONFIRMED verdict (demonstrates the bug path).

## Bug Mechanism

The contract uses an internal accounting pattern: `deposit()` pulls tokens in via `transferFrom`, and `score()`/`refund()` credit internal `balances[account]` with the original `d.amount`. `withdraw()` then transfers exactly `balances[msg.sender]` tokens out.

This pattern implicitly assumes a 1:1 relationship between "tokens deposited" and "tokens the contract holds." For standard ERC20 tokens this holds. For rebasing tokens:

**Negative rebase path (insolvency)**:
1. Two depositors each deposit 10 ETH (contract holds 20 ETH actual)
2. Arbiter scores both passing → `balances[beneficiary1] = 10 ETH`, `balances[beneficiary2] = 10 ETH`
3. Negative rebase: contract's actual token balance shrinks to 16 ETH
4. `balances` mapping unchanged: still shows 20 ETH total
5. beneficiary1 withdraws 10 ETH (contract now has 6 ETH actual)
6. beneficiary2 attempts `withdraw()` for 10 ETH → reverts: contract only has 6 ETH
7. beneficiary2's 10 ETH internal balance is permanently locked

**Positive rebase path (locked excess)**:
1. Depositor deposits 10 ETH, beneficiary credited 10 ETH internal balance
2. Positive rebase: contract's actual token balance grows to 12 ETH
3. Beneficiary withdraws their 10 ETH
4. 2 ETH remains in contract with no internal balance crediting it
5. No sweep/rescue function → 2 ETH permanently locked

## Test Output

```
Ran 3 tests for test/Test_H2_RebasingDesync.t.sol:Test_H2_RebasingDesync
[PASS] test_H2_negativeRebase_lastWithdrawerCannotWithdraw() (gas: 342678)
Logs:
  === H-2: Negative Rebase - Insolvency Proof ===

  Contract actual token balance after deposits: 20000000000000000000
  Contract balance before rebase: 20000000000000000000
  Contract balance after 20% rebase: 16000000000000000000
  Sum of internal balances (stale): 20000000000000000000
  Actual token balance (post-rebase): 16000000000000000000

  [INSOLVENCY PROVEN] Internal balances > actual token balance
  Shortfall: 4000000000000000000

  Beneficiary1 withdrew successfully (first mover advantage)
  Contract balance after first withdrawal: 6000000000000000000

  Beneficiary2 internal balance: 10000000000000000000
  Contract actual balance: 6000000000000000000
  Attempting beneficiary2 withdraw (should revert)...

  [BUG CONFIRMED] Beneficiary2's withdraw() reverted
  Funds permanently locked: beneficiary2 has 10000000000000000000 internal balance
  But contract only holds: 6000000000000000000 actual tokens

[PASS] test_H2_noSyncMechanismExists() (gas: 506)
[PASS] test_H2_positiveRebase_excessTokensLocked() (gas: 207321)
Logs:
  === H-2: Positive Rebase - Locked Excess Tokens Proof ===

  Contract balance before positive rebase: 10000000000000000000
  Contract balance after 20% positive rebase: 12000000000000000000
  Internal balance of beneficiary1: 10000000000000000000
  Excess tokens locked forever: 2000000000000000000

  After full withdrawal: contract still holds 2000000000000000000 tokens
  No address can withdraw these excess tokens (no sweep function)

  [BUG CONFIRMED] Excess tokens permanently locked in contract

Suite result: ok. 3 passed; 0 failed; 0 skipped; finished in 950.75µs
```

### Execution Result
- **Compiled**: YES (attempts: 1, required --via-ir due to unrelated existing test)
- **Result**: PASS (all 3 tests)
- **Fuzz variant**: NOT_APPLICABLE (mock-based test; the insolvency is structural, not parameter-dependent)
- **Evidence Tag**: [POC-PASS]

## Key Evidence

| Metric | Value |
|--------|-------|
| Contract balance before rebase | 20 ETH |
| Contract balance after 20% negative rebase | 16 ETH |
| Sum of internal balances (stale) | 20 ETH |
| Shortfall (insolvency gap) | 4 ETH |
| Beneficiary2 internal balance (locked) | 10 ETH |
| Actual tokens available for beneficiary2 | 6 ETH |
| Excess locked from 20% positive rebase | 2 ETH |

## Devil's Advocate Check

**"What would make this NOT exploitable?"**
The vulnerability requires `paymentToken` to be a rebasing token. If `paymentToken` is a standard ERC20 with no rebase mechanism (fixed supply, no callbacks), the insolvency cannot occur. The design_context.md acknowledges this as a precondition (Trust Assumption #5): "Non-standard tokens (fee-on-transfer, rebasing, tokens that don't return bool) may cause accounting errors." This is a known limitation, but the contract deploys with an immutable `paymentToken` - any deployment with a rebasing token (stETH, AMPL, aTokens, etc.) is permanently vulnerable.

**"Does the contract document this restriction at deployment time?"** No. There is no NatSpec warning, no constructor validation (impossible anyway without a standard interface flag for rebasing), and no documentation preventing rebasing token use.

## Severity Assessment

**Negative rebase path: MEDIUM-HIGH**
- Impact: HIGH (last-out fund loss, insolvency - users lose credited funds)
- Likelihood: MEDIUM (requires rebasing token deployment; not all ERC20s rebase)
- Matrix: High impact × Medium likelihood = HIGH
- Note: The design_context.md flags this as a precondition risk, which is an acknowledgment of the attack surface but not a defense. Users are not warned at the contract level.

**Positive rebase path: LOW-MEDIUM**
- Impact: LOW-MEDIUM (tokens locked but belong to "excess" not credited to any user)
- Likelihood: MEDIUM (same rebasing token condition)
- Matrix: Low impact × Medium likelihood = LOW

**Overall severity for H-2: MEDIUM** (conservative: primarily a deployment configuration risk; the more severe negative rebase path requires specific token type)
