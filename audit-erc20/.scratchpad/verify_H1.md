# Verification: H-1 — Fee-on-Transfer Token Insolvency

## Verdict: CONFIRMED

## Evidence Tag: [POC-PASS]

---

## RAG Evidence

- Historical precedent: YES
- Similar exploits: Fee-on-transfer token incompatibility is a well-documented class
  found in Uniswap v2 (which added an explicit balance-diff check), and has appeared
  in dozens of audit reports across yield aggregators, escrow systems, and vaults that
  call `transferFrom` then credit a stored `amount` rather than the actual received
  amount. The pattern is directly analogous to the SushiSwap MasterChef LP staking
  accounting bug and multiple Compound fork deposit bugs.
- Pattern confidence: HIGH

---

## Pre-Verification Understanding

### Q1: Exact bug
`deposit()` at L103 calls `paymentToken.transferFrom(msg.sender, address(this), uint256(amount))`.
If the token charges a transfer fee, the contract receives `amount * (1 - fee_rate)` tokens.
At L109, `d.amount = amount` stores the FULL requested amount, not the received amount.
Subsequent `score()` at L126 reads `uint256 total = uint256(d.amount)` and credits
`balances[d.beneficiary] += beneficiaryAmount` where `beneficiaryAmount = total` (or
`total - fee`). The sum of all credited balances therefore exceeds the contract's true
token holdings by `N * deposit_amount * token_fee_rate`.

### Q2: Observable difference
- Two deposits of 1000 tokens each with a 1% FOT token:
  - Contract actual balance: 1980 tokens (990 received per deposit)
  - Total internal credits:  2000 tokens (1000 credited per deposit)
  - Deficit at rest:           20 tokens
- After beneficiary1 withdraws 1000 (contract debits 1000, burns 10, sends 990):
  - Contract balance: 980 tokens
  - beneficiary2 balance (internal): 1000 tokens
  - Unrecoverable deficit: 20 tokens

### Q3: Exact assertion
```
vm.expectRevert(ThresholdGatedDrainERC20.TokenTransferFailed.selector);
drain.withdraw(); // called as beneficiary2
```
The test asserts `withdraw()` reverts with `TokenTransferFailed` because the contract
holds 980 tokens but tries to transfer 1000.

---

## Pre-PoC Feasibility Gates

### Gate F1: Reachability — PASS
- Entry point: `deposit()` (external, no access control)
- Any user with a FOT token balance and approval can trigger this
- The `paymentToken` is set once in the constructor; any FOT token qualifies

### Gate F2: Math Bounds — PASS
- 1% fee on 1000e18 tokens = 10e18 tokens burned per deposit
- Two depositors: 20e18 deficit
- After first withdrawal: contract holds 980e18, owes 1000e18 to second beneficiary
- The deficit is linear and concrete

---

## Bug Mechanism

`deposit()` at L103 calls `transferFrom` for `amount` tokens but only receives
`amount * (1 - feeBps / 10_000)` due to the token's built-in transfer fee. The
contract stores the full `amount` in `d.amount` at L109, not the received balance.
When `score()` computes `total = uint256(d.amount)` at L126 and credits it to
`balances[beneficiary]`, the sum of all internal balance credits grows faster than
the contract's actual token reserve. The shortfall equals `N * amount * token_fee_rate`.
When the last beneficiary calls `withdraw()`, the outbound `transfer()` at L161
attempts to send more tokens than the contract holds, returns `false`, and the contract
reverts with `TokenTransferFailed` at L162.

---

## Phase 1 — Attacker Perspective

A user who creates a deal with a FOT token is not themselves the attacker — this is
a systemic issue that manifests naturally. Once the contract is deployed with a FOT
token, the first depositor's deal will be over-credited. Over time, every withdrawal
compounds the deficit until the final user in a sequence cannot withdraw at all. The
last user to call `withdraw()` loses their full credited balance. On a high-TVL instance,
this could result in large sums being unrecoverable.

## Phase 2 — Defender Perspective

There is no mechanism preventing this. The contract:
1. Does NOT record the pre-/post-balance of `paymentToken` around the `transferFrom`
   to compute the actually received amount.
2. Does NOT validate that `paymentToken` is a standard (non-FOT) token.
3. Does NOT compare credited balance against actual contract balance before settling.
The `paymentToken` trust assumption in `design_context.md` (Actor #5) documents this as
a known precondition ("fee-on-transfer tokens may cause accounting errors"), but the
contract provides no guard — the protocol is fully vulnerable whenever a FOT token is used.

---

## Test Output

```
Ran 2 tests for test/Test_H1_FeeOnTransfer.t.sol:Test_H1_FeeOnTransfer
[PASS] test_H1_FeeOnTransferInsolvency() (gas: 337281)
Logs:
  === AFTER DEPOSITS ===
  deal.amount stored (per depositor): 1000000000000000000000
  Contract actual token balance:      1980000000000000000000
  Expected (no FOT):                  2000000000000000000000
  Shortfall from FOT fees:            20000000000000000000

  === AFTER SCORING ===
  balances[beneficiary1] (internal): 1000000000000000000000
  balances[beneficiary2] (internal): 1000000000000000000000
  Total internal credits:            2000000000000000000000
  Contract actual balance:           1980000000000000000000

  === AFTER BENEFICIARY1 WITHDRAWS ===
  Contract balance remaining: 980000000000000000000

  === BENEFICIARY2 WITHDRAW ATTEMPT ===
  Contract balance:                     980000000000000000000
  balances[beneficiary2] owed (credit): 1000000000000000000000

  === VERDICT ===
  beneficiary2 withdraw() REVERTED with TokenTransferFailed
  Tokens owed to beneficiary2:  1000000000000000000000
  Tokens available in contract: 980000000000000000000
  Unrecoverable deficit:         20000000000000000000

[PASS] test_H1_InsolvencyDeficitGrowsLinearly() (gas: 3695594)
Logs:
  === SCALE TEST: N deposits with 1% FOT fee ===
  N:                                     10
  Deposit amount per depositor:          1000000000000000000000
  Total credited by accounting:          10000000000000000000000
  Actual token balance of contract:      9900000000000000000000
  Insolvency deficit:                    100000000000000000000
  Expected deficit (N * amt * 1%):       100000000000000000000

Suite result: ok. 2 passed; 0 failed; 0 skipped
```

---

## Key Evidence

| Metric | Value |
|--------|-------|
| Deposited per deal (deal.amount) | 1,000e18 tokens |
| Received by contract per deposit | 990e18 tokens (1% FOT fee) |
| Contract balance after 2 deposits | 1,980e18 tokens |
| Total internal credits after 2 deposits | 2,000e18 tokens |
| Accounting deficit | 20e18 tokens (1% of 2,000e18) |
| Beneficiary1 withdrawal | Succeeds (1,000e18 deducted from contract) |
| Contract balance after beneficiary1 withdraws | 980e18 tokens |
| Beneficiary2 credited balance | 1,000e18 tokens |
| Beneficiary2 withdrawal | REVERTS: TokenTransferFailed |
| Unrecoverable amount | 1,000e18 tokens (full credited balance of beneficiary2) |
| Deficit at N=10 depositors (scale test) | 100e18 tokens (10 * 1% * 1,000e18) |

---

## Evidence Audit

| Claim | Evidence Source | Tag | Valid for REFUTED? |
|-------|----------------|-----|-------------------|
| deposit() stores full `amount` without balance-diff check | ThresholdGatedDrainERC20.sol:L103-L109 | [CODE] | YES |
| score() credits full deal.amount to internal balance | ThresholdGatedDrainERC20.sol:L126-L131 | [CODE] | YES |
| withdraw() reverts with TokenTransferFailed when transfer returns false | ThresholdGatedDrainERC20.sol:L161-L162 | [CODE] | YES |
| Contract receives less than `amount` from FOT transferFrom | MockFeeOnTransferToken (test mock) | [MOCK] | NO (supports CONFIRMED, not needed for REFUTED) |
| Beneficiary2 withdraw() reverts in practice | Forge test execution | [POC-PASS] | YES |

---

## Devil's Advocate

What would make this NOT exploitable?
- If the `paymentToken` is always a standard ERC20 (no fee), the deficit never materializes.
- The design_context.md explicitly lists this as a PRECONDITION (Actor #5: "fee-on-transfer
  tokens may cause accounting errors"). However, the contract does NOT enforce this
  precondition on-chain — there is no whitelist or check preventing deployment with a FOT
  token. The risk is entirely at the deployment/configuration layer.
- If the deployer uses a non-FOT token, no user is harmed. But the contract provides zero
  on-chain guarantee of this, and the bug is fully triggered by any FOT token.

**Conclusion**: The bug is real and fully exploitable whenever a fee-on-transfer token is
used. It is not a false positive. The "by design" note in design_context.md describes the
precondition but does not constitute a fix. Users of the protocol have no way to verify
on-chain that the token is non-FOT.

---

## Execution Result

- **Compiled**: YES (attempts: 2 — first attempt had stack-too-deep in scale test loop;
  resolved by extracting loop body into ScaleHelper contract)
- **Result**: PASS (both tests pass)
- **Fuzz variant**: NOT APPLICABLE (STANDARD test type; scale test covers parametric variation)
- **Output**: See Test Output section above
- **Evidence Tag**: [POC-PASS]

---

## Severity: HIGH

**Impact**: Direct, permanent fund loss for the last user(s) to withdraw from a contract
deployed with a fee-on-transfer token. Beneficiaries receive `TokenTransferFailed` and
cannot recover their credited balance. Deficit grows linearly with protocol usage (N * amount
* token_fee_rate). A 1% fee on a $1M TVL instance produces a $10,000 deficit per 10 equal
depositors.

**Likelihood**: MEDIUM — requires the deployer to configure the contract with a FOT token
(a non-default but realistic scenario; USDT-style tokens with toggle-able fees exist on
mainnet). The contract provides no on-chain guard against this.

**Matrix result**: Impact: High (permanent fund loss for real users) × Likelihood: Medium
(specific precondition: FOT token deployed) → **HIGH**.

---

## Test File

`/Users/samuelzeller/conductor/ThresholdGatedDrain/audit-erc20/test/Test_H1_FeeOnTransfer.t.sol`
