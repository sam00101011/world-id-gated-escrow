# Test Results
# Command: forge test -vv
# Directory: /Users/samuelzeller/conductor/ThresholdGatedDrain/audit-erc20

## Result: ALL TESTS PASSED

```
No files changed, compilation skipped

Ran 22 tests for test/ThresholdGatedDrainERC20.t.sol:ThresholdGatedDrainERC20Test
[PASS] testFuzz_feeConservation(uint96,uint16) (runs: 256, μ: 225598, ~: 230540)
[PASS] test_deadlineRefund() (gas: 148003)
[PASS] test_doubleRefundReverts() (gas: 183011)
[PASS] test_doubleScoreReverts() (gas: 207305)
[PASS] test_exactThreshold() (gas: 206440)
[PASS] test_feeBpsAbove5000Reverts() (gas: 22624)
[PASS] test_feeSplit() (gas: 207609)
[PASS] test_happyPath() (gas: 217739)
[PASS] test_maxFee() (gas: 207387)
[PASS] test_oneBelow() (gas: 186526)
[PASS] test_onlyArbiterCanScore() (gas: 158639)
[PASS] test_onlyDepositorCanRefund() (gas: 160552)
[PASS] test_operatorRegistrationRequired() (gas: 22813)
[PASS] test_refundBeforeDeadlineReverts() (gas: 156220)
[PASS] test_rejection() (gas: 151720)
[PASS] test_scoreAfterDeadlineReverts() (gas: 157368)
[PASS] test_thresholdAbove100Reverts() (gas: 22561)
[PASS] test_zeroArbiterReverts() (gas: 20348)
[PASS] test_zeroBeneficiaryReverts() (gas: 20311)
[PASS] test_zeroDepositReverts() (gas: 22375)
[PASS] test_zeroFee() (gas: 184435)
[PASS] test_zeroThresholdReverts() (gas: 22564)

Suite result: ok. 22 passed; 0 failed; 0 skipped; finished in 27.49ms (25.62ms CPU time)
Ran 1 test suite in 169.98ms (27.49ms CPU time): 22 tests passed, 0 failed, 0 skipped (22 total tests)
```

## Test Coverage Analysis

| Test | Category | What It Covers |
|------|----------|---------------|
| test_happyPath | Integration | Full flow: deposit → score (pass) → withdraw |
| test_rejection | Integration | deposit → score (fail/reject) → depositor withdraw |
| test_exactThreshold | Edge | score == threshold → pass |
| test_oneBelow | Edge | score == threshold - 1 → reject |
| test_deadlineRefund | Integration | deposit → wait past deadline → refund |
| test_feeSplit | Unit | Fee correctly split between beneficiary and operator |
| test_zeroFee | Unit | feeBps=0 — operator gets 0, beneficiary gets all |
| test_maxFee | Unit | feeBps=5000 — 50% fee split |
| test_feeBpsAbove5000Reverts | Validation | feeBps=5001 → InvalidDeposit |
| test_doubleScoreReverts | Guard | Scoring twice → AlreadySettled |
| test_doubleRefundReverts | Guard | Refunding twice → AlreadySettled |
| test_scoreAfterDeadlineReverts | Guard | Score after deadline → DeadlinePassed |
| test_refundBeforeDeadlineReverts | Guard | Refund before deadline → DeadlineNotPassed |
| test_onlyArbiterCanScore | Access | Non-arbiter → NotArbiter |
| test_onlyDepositorCanRefund | Access | Non-depositor → MissingDeal (different key) |
| test_operatorRegistrationRequired | Access | Unregistered operator → UnregisteredOperator |
| test_zeroDepositReverts | Validation | amount=0 → InvalidDeposit |
| test_zeroThresholdReverts | Validation | threshold=0 → InvalidDeposit |
| test_thresholdAbove100Reverts | Validation | threshold=101 → InvalidDeposit |
| test_zeroBeneficiaryReverts | Validation | beneficiary=0 → InvalidDeposit |
| test_zeroArbiterReverts | Validation | arbiter=0 → InvalidDeposit |
| testFuzz_feeConservation | Fuzz | fee + beneficiaryAmount == total for all (amount, feeBps) |

## Coverage Gaps / Missing Tests

| Gap | Risk Level | Notes |
|-----|-----------|-------|
| No test for `score()` with value > 100 | Low | Arbiter submitting 200/255 — behaves same as passing |
| No test for fee-on-transfer tokens | Medium | Would create accounting discrepancy |
| No test for reuse of settled deal id | Low | id reuse blocked — tested implicitly |
| No test for `withdraw()` when balances[address(0)] > 0 | Low | Theoretically, address(0) could accumulate balance if operator=address(0) and fee>0 — but blocked by validation |
| No test for multiple deals same depositor | Low | Different ids should work independently |
| No test for same depositor+id after settlement | Informational | Confirmed permanently blocked |
| No test for paymentToken=address(0) | Low | Constructor allows it |
| No test for `setOperatorRegistration(false)` path | Low | De-registration tested indirectly |

## Trident / Medusa Fuzz
MEDUSA_AVAILABLE = false — not tested.
No Trident scaffolding found.

## Summary
- 22/22 tests pass
- 1 fuzz test (256 runs) — fee conservation
- No failures or skipped tests
- Test setup uses mock ERC20 (MockERC20 in test file)
