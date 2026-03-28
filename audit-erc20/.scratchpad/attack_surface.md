# Attack Surface Analysis

## Contract: ThresholdGatedDrainERC20

### External Entry Points

| # | Function | Visibility | Auth | State Changes | External Calls | Risk |
|---|----------|-----------|------|---------------|----------------|------|
| 1 | `setOperatorRegistration(bool)` | external | none (self-register) | registeredOperators[msg.sender] | none | Low - self-registration |
| 2 | `deposit(bytes32,address,address,address,uint8,uint32,uint16,uint96)` | external | none (permissionless) | deals[msg.sender][id], transfers tokens | paymentToken.transferFrom | High - fund entry |
| 3 | `score(address,bytes32,uint8)` | external | arbiter only | d.settled, balances[beneficiary], balances[operator] | none | Critical - fund routing |
| 4 | `refund(bytes32)` | external | depositor only | d.settled, balances[msg.sender] | none | Medium - fund recovery |
| 5 | `withdraw()` | external | balance holder | balances[msg.sender]=0 | paymentToken.transfer | High - fund exit |
| 6 | `balanceOf(address)` | external view | none | none | none | Info - read only |

### Roles

| Role | How Assigned | Permissions | Trust Level |
|------|-------------|-------------|-------------|
| **Depositor** | msg.sender of deposit() | Creates deals, refunds after deadline | User (untrusted) |
| **Beneficiary** | Set by depositor in deposit() | Receives funds if score >= threshold | User (untrusted) |
| **Arbiter** | Set by depositor in deposit() | Calls score() to determine outcome | **SEMI_TRUSTED** - can manipulate score value |
| **Operator** | Self-registers via setOperatorRegistration() | Receives fee portion on passing scores | **SEMI_TRUSTED** - self-registered, receives fees |

### Token Flow Matrix

| Token | Type | Entry Functions | Exit Functions | State Tracking | Unsolicited Transfer? | Side-Effect? | Return-Value Check? |
|-------|------|-----------------|----------------|----------------|-----------------------|--------------|---------------------|
| paymentToken (IERC20) | Immutable ERC20 | deposit() via transferFrom | withdraw() via transfer | `balances` mapping (internal accounting) | YES - tokens can be sent directly to contract | Depends on token impl (fee-on-transfer, rebasing, blocklist) | YES - checked with `if (!ok) revert` |

### Signal Elevation Tags

- **[BALANCE_DEPENDENT]**: Contract uses internal `balances` mapping for accounting, NOT `balanceOf(address(this))`. This is good practice but creates a divergence if tokens are sent unsolicited - those tokens are permanently locked.
- **[SEMI_TRUSTED_ROLE]**: Arbiter role controls fund routing via score(). A malicious arbiter can always score below threshold (returning funds to depositor) or at/above threshold (sending to beneficiary). The depositor trusts the arbiter at deal creation time.
- **[TEMPORAL]**: deadline is a per-deal parameter (uint32, seconds). Used for: (1) score() blocked after deadline, (2) refund() enabled after deadline. No global epoch/interval.
- **[FEE_ON_TRANSFER_RISK]**: If paymentToken is fee-on-transfer, the contract receives less than `amount` but credits `amount` in internal accounting. This creates an insolvency: sum(balances) > actual token balance.
- **[REBASING_TOKEN_RISK]**: If paymentToken is a rebasing token, the actual balance may change without any contract interaction, again diverging from internal accounting.
- **[ERC20_BLOCKLIST_RISK]**: If paymentToken has a blocklist (e.g., USDC), a blocked beneficiary/operator/depositor cannot withdraw, and funds are stuck in the contract.

### External Dependencies

| Dependency | Type | Interface Used | Trust Assumption |
|-----------|------|---------------|-----------------|
| paymentToken | IERC20 (immutable) | transferFrom(), transfer() | Standard ERC20 behavior: no fee-on-transfer, no rebasing, no reentrancy, returns bool |

### Interaction Points Detail

1. **deposit() -> paymentToken.transferFrom(msg.sender, address(this), amount)**
   - Called before state is fully written (amount written after transfer)
   - Actually: state writes happen AFTER transferFrom (L106-L112), but `d.amount` is checked for DealExists before transfer (L101)
   - Reentrancy risk: If paymentToken is malicious/reentrant, callback during transferFrom could re-enter deposit() with same id. However, the DealExists check on L101 reads `d.amount != 0` which is still 0 at that point (state not written yet). A reentrant call could create a duplicate deposit, but the second transferFrom would also pull tokens. The deal struct would be overwritten. Net effect: last-write-wins on the deal struct, but both transfers succeed - depositor loses 2x tokens but only 1 deal is recorded.

2. **withdraw() -> paymentToken.transfer(msg.sender, amount)**
   - CEI pattern: balance zeroed BEFORE transfer (L160 before L161). Safe against reentrancy.
   - If transfer fails (returns false), reverts. Good.

### Key State Variables

| Variable | Type | Written By | Read By | Invariants |
|----------|------|-----------|---------|------------|
| `deals[depositor][id]` | Deal struct | deposit(), score(), refund() | score(), refund() | amount > 0 iff deal exists; settled = true iff scored/refunded |
| `balances[addr]` | uint256 | score(), refund() | withdraw(), balanceOf() | sum(balances) should == actual token balance held |
| `registeredOperators[addr]` | bool | setOperatorRegistration() | deposit() | Self-managed by operators |

### Critical Invariants

1. **Solvency**: `sum(all balances[x]) <= paymentToken.balanceOf(address(this))` at all times
2. **Deal lifecycle**: A deal transitions from (amount>0, settled=false) -> (settled=true) exactly once, via either score() or refund()
3. **Fund conservation**: For each deal, exactly `amount` tokens enter. On settlement, exactly `amount` tokens are credited to balances (split between beneficiary+operator or refunded to depositor).
4. **No double settlement**: Once `d.settled = true`, neither score() nor refund() can execute again.

### Potential Attack Vectors (for breadth agents to investigate)

1. Fee-on-transfer token: deposit credits `amount` but contract receives less
2. Reentrancy on deposit(): malicious token callback during transferFrom
3. Arbiter collusion: arbiter + beneficiary collude to extract funds (by design, but severity depends on trust model)
4. Deal ID collision: depositor reuses same ID after settlement (d.amount != 0 check - but after settlement, amount is still non-zero and settled=true, so DealExists catches it)
5. Deadline manipulation: uint32 overflow in 2106 (block.timestamp comparison)
6. Operator fee extraction: operator sets feeBps to max 5000 (50%) - depositor controls this, not operator
7. Zero-fee operator bypass: if feeBps=0, operator field is not validated
8. Token transfer return value: relies on bool return - non-standard tokens that don't return bool will revert (Solidity 0.8.28 ABI decoding)
