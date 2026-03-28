# Test Results

> Command: `forge test -v`
> Run: 2026-03-27

## Summary

```
Ran 22 tests for test/ThresholdGatedDrainERC20.t.sol:ThresholdGatedDrainERC20Test
Suite result: ok. 22 passed; 0 failed; 0 skipped; finished in 23.70ms (23.65ms CPU time)
```

**Result: ALL PASS**

## Individual Test Results

| Test | Result | Gas | Type |
|------|--------|-----|------|
| `testFuzz_feeConservation(uint96,uint16)` | PASS | μ: 226182, ~: 230540 | Fuzz (256 runs) |
| `test_deadlineRefund` | PASS | 148003 | Unit |
| `test_doubleRefundReverts` | PASS | 183011 | Unit |
| `test_doubleScoreReverts` | PASS | 207305 | Unit |
| `test_exactThreshold` | PASS | 206440 | Unit |
| `test_feeBpsAbove5000Reverts` | PASS | 22624 | Unit |
| `test_feeSplit` | PASS | 207609 | Unit |
| `test_happyPath` | PASS | 217739 | Unit |
| `test_maxFee` | PASS | 207387 | Unit |
| `test_oneBelow` | PASS | 186526 | Unit |
| `test_onlyArbiterCanScore` | PASS | 158639 | Unit |
| `test_onlyDepositorCanRefund` | PASS | 160552 | Unit |
| `test_operatorRegistrationRequired` | PASS | 22813 | Unit |
| `test_refundBeforeDeadlineReverts` | PASS | 156220 | Unit |
| `test_rejection` | PASS | 151720 | Unit |
| `test_scoreAfterDeadlineReverts` | PASS | 157368 | Unit |
| `test_thresholdAbove100Reverts` | PASS | 22561 | Unit |
| `test_zeroArbiterReverts` | PASS | 20348 | Unit |
| `test_zeroBeneficiaryReverts` | PASS | 20311 | Unit |
| `test_zeroDepositReverts` | PASS | 22375 | Unit |
| `test_zeroFee` | PASS | 184435 | Unit |
| `test_zeroThresholdReverts` | PASS | 22564 | Unit |

## Coverage Gaps (not tested by existing suite)

The existing tests do NOT cover the following scenarios:

1. **Reentrancy via ERC777 token** - MockERC20 is not hookable; no reentrant token test
2. **Fee-on-transfer token behavior** - MockERC20 transfers exact amounts; FoT token discrepancy not tested
3. **Same depositor, different IDs** - Only `dealId = keccak256("deal1")` used; multiple concurrent deals not tested
4. **Arbiter == depositor** - No test where arbiter is the depositor (no restriction in code)
5. **Beneficiary == depositor** - No test (depositor could send funds to self via beneficiary)
6. **Beneficiary == arbiter** - No test (arbiter could score to benefit themselves)
7. **Beneficiary == operator** - No test (operator could also be beneficiary)
8. **score() value 101-255** - Not tested; above-100 score values pass threshold check
9. **Token with address(0) constructor** - Not tested
10. **setOperatorRegistration(false)** - Deregistration not tested in deposit flow
11. **Concurrent deposits by different depositors with same id** - Deals are keyed by depositor, so different depositors can use same id. Not explicitly tested.
12. **withdraw() after both score and refund credited balances** - Multiple credits to same address not tested
