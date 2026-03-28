# Meta-Buffer: ThresholdGatedDrainERC20 (Escrow/Payment)

## RAG Status
RAG_TOOLS_AVAILABLE: false — unified-vuln-db MCP tools not available in this environment. Phase 4b.5 RAG Sweep will compensate with WebSearch fallback.

## Protocol Classification
- **Type**: escrow / threshold-gated payment
- **Key Indicators**: deposit, score, refund, deadline, threshold, arbiter, beneficiary, operator, feeBps
- **Token**: ERC-20 (external IERC20 interface, no SafeERC20 wrapper)
- **Architecture**: Single contract. Depositor locks funds; arbiter scores before deadline; beneficiary receives if score >= threshold; depositor self-refunds after deadline.
- **Roles**: depositor (payer), arbiter (evaluator), operator (fee recipient, must be registered), beneficiary (payee)

## Common Vulnerabilities (escrow class — from static knowledge)

### 1. Deadline boundary conditions
- `score` uses `block.timestamp > d.deadline` (strict greater-than) → arbiter CAN score exactly at `block.timestamp == d.deadline`
- `refund` uses `block.timestamp <= d.deadline` (less-than-or-equal) → depositor CANNOT refund exactly at `block.timestamp == d.deadline`
- These two checks are IDENTICAL in their boundary: at `block.timestamp == d.deadline` score is allowed and refund is blocked. No gap, no overlap. But any value strictly after that timestamp: refund allowed, score blocked. Needs careful verification.

### 2. Operator deregistration after deal creation
- `registeredOperators[operator]` checked only at deposit time (L97). Operator can call `setOperatorRegistration(false)` AFTER the deal is created. Fee still paid to deregistered operator on scoring. No impact on protocol safety but operator cannot be blacklisted after deal creation.

### 3. Fee rounding (beneficiary truncation)
- `fee = total * feeBps / 10_000` truncates down → beneficiary gets `total - fee` which is `total - floor(total * feeBps / 10_000)`. Rounding favors beneficiary over operator by up to 1 wei. Not exploitable but worth noting.

### 4. ERC-20 return value check
- `transferFrom` return value is checked (`if (!ok) revert TokenTransferFailed()`)
- `transfer` return value is checked in `withdraw()`
- However, the IERC20 interface does NOT use SafeERC20. Non-standard tokens that revert instead of returning false will bubble up normally, which is correct. Tokens that return no value (USDT on mainnet) would cause `ok` to be set to 0 (false) and the call would revert. This is a **token compatibility issue**: USDT-style tokens with no return value are not compatible with this interface.

### 5. Deal ID collision
- Deal key is `deals[msg.sender][id]` — the depositor is part of the key, so two depositors using the same `id` bytes32 are independent. No cross-depositor collision. A single depositor reusing the same `id` is blocked by the `DealExists` check at L101 (checks `d.amount != 0 || d.settled`). Note: a deal that was deposited, scored (settled=true, amount still nonzero in storage), and then the depositor tries to reuse the same ID — `d.amount != 0` would still be true so reuse is blocked. Clean.

### 6. Zero-fee operator requirement bypass
- When `feeBps == 0`, `operator` address is NOT checked against `registeredOperators`. Any address (including `address(0)`) can be set as operator. Since no fee flows, this is safe but worth noting: operator field in the Deal struct may be `address(0)` for zero-fee deals.

### 7. No score value upper bound validation
- `score(address depositor, bytes32 id, uint8 value)` accepts any `uint8` (0–255). Threshold is validated at deposit to be in [1,100] (L93). A score of 200 compared against threshold of 50 would pass (200 >= 50). No issue — the arbiter is trusted to score fairly; over-scoring has no additional protocol impact beyond passing.

### 8. Pull-payment model (correct)
- Funds are credited to internal `balances` mapping. Recipients call `withdraw()` explicitly. Correct pattern; no push-payment reentrancy risk.

### 9. No reentrancy risk on withdrawal
- `balances[msg.sender] = 0` is set BEFORE `paymentToken.transfer(...)` (checks-effects-interactions pattern followed). Low risk.

### 10. Arbiter trust
- Arbiter is fully trusted. Can score at any value, including 0 (causing refund to depositor) or 255 (causing full pay to beneficiary). The threshold mechanism assumes the arbiter acts in good faith. No economic incentive alignment enforced on-chain.

## Attack Vectors (from static knowledge — escrow class)

| Vector | Applicable? | Notes |
|--------|------------|-------|
| Deadline manipulation (front-run refund with score) | YES — investigate | Arbiter can score at the last block before deadline; depositor cannot race-condition refund |
| Fee manipulation via operator churn | LOW | Operator reg/dereg does not affect in-flight deals |
| Threshold bypass | NO | `value >= threshold` arithmetic is sound |
| Re-entrancy on withdrawal | LOW | CEI pattern followed |
| Token incompatibility | MEDIUM | Non-standard ERC20 (USDT, no-return) breaks interface |
| Deal ID squatting | NO | Key includes depositor address |
| Arbiter collusion with beneficiary | OUT-OF-SCOPE | Trust assumption |
| Operator front-run fee extraction | LOW | Fee is fixed at deposit time |

## Root Cause Analysis (from static knowledge)

| Root Cause | Pattern | Applicable Finding |
|-----------|---------|-------------------|
| Missing SafeERC20 | Raw IERC20 call, return value checked but interface incompatible with non-standard tokens | Token compatibility issue |
| Asymmetric deadline boundary | `score` allows exactly-at-deadline, `refund` blocks exactly-at-deadline | Investigate for off-by-one or intentional design |
| Operator state not snapshotted | Operator registration checked at deposit only, not at score time | Informational |

## Questions for Analysis Agents

1. **Deadline boundary race**: Can the arbiter front-run the depositor's `refund` call at the deadline boundary? Specifically: at `block.timestamp == d.deadline`, is scoring still allowed while refund is blocked? What is the exact boundary condition gap?
2. **Token compatibility**: Does the raw `IERC20` interface (without SafeERC20) cause failures with USDT-style tokens that return no value?
3. **Operator deregistration**: Can an operator deregister between deal creation and scoring? What effect does this have on fee flow?
4. **Zero-fee operator field**: When `feeBps == 0`, is `operator = address(0)` stored, and does fee crediting to `address(0)` occur? (Should be skipped by `if (fee > 0)` guard.)
5. **Score value > threshold validation**: Is there any scenario where `value` being a uint8 (max 255) while `threshold` is validated to [1,100] creates unexpected behavior?
6. **Deal reuse after settle**: After a deal is settled (scored or refunded), can the same (depositor, id) pair be used to create a new deal? The check `d.amount != 0 || d.settled` — after `refund()`, `d.amount` is still nonzero in storage (never zeroed). Verify.
