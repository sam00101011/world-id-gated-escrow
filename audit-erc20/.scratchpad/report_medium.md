## Medium Findings

### [M-01] Rebasing Token Balance Desynchronization [VERIFIED]

**Severity**: Medium
**Location**: `src/ThresholdGatedDrainERC20.sol:L103, L109, L157-L163`
**Confidence**: HIGH (3 agents confirmed, Static Analysis: Partial, PoC: PASS)

**Description**:
The contract records the deposited token amount as a fixed value in the deal struct at deposit time (`d.amount = amount` at L109), and later credits that same fixed amount to internal `balances[]` entries during settlement. The `withdraw()` function then transfers exactly `balances[msg.sender]` tokens out.

This accounting model assumes a permanent 1:1 correspondence between the nominal amount stored internally and the actual tokens held by the contract. For rebasing tokens — such as stETH (liquid staking), AMPL (elastic supply), or Aave aTokens (yield-bearing) — this assumption breaks. Rebase events adjust every holder's balance proportionally at the token contract level, without any callback or notification to this contract.

```solidity
// L103: tokens pulled based on nominal amount
bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));

// L109: nominal amount stored — not actual received or current holding
d.amount = amount;

// L157-163: withdraw() transfers internal balance, assuming actual holding matches
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount);  // may revert if actual < internal
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

There is no rebase-sync function, no mechanism to reconcile `balances[]` with `paymentToken.balanceOf(address(this))` after a rebase event, and no sweep function to recover surplus tokens.

**Two distinct failure modes exist:**

**Negative rebase — insolvency:** When a negative rebase shrinks the actual token balance, the sum of all internal `balances[]` entries exceeds the contract's actual holdings. Early withdrawers succeed; later withdrawers cannot. The last users to withdraw lose their funds permanently — a classic "musical chairs" insolvency where the shortfall falls entirely on whichever users withdraw last.

**Positive rebase — locked surplus:** When a positive rebase increases the actual token balance above the sum of all internal `balances[]` entries, the surplus tokens become permanently stranded in the contract. No internal balance credits them to any address, and no sweep or rescue function exists to recover them.

**Impact**:
- **Negative rebase**: Any user who holds a credited `balances[]` entry may be unable to withdraw. In a 20-token contract suffering a 20% negative rebase, 4 tokens are permanently irrecoverable for the last withdrawers. The loss is proportional to the rebase magnitude and total contract holdings. Affected users include beneficiaries, depositors receiving refunds, and operators receiving fees — all three roles use the same `withdraw()` path.
- **Positive rebase**: Surplus tokens accumulate in the contract indefinitely with no recovery path.
- The vulnerability is activated at deployment time by choosing a rebasing token as `paymentToken`. The `paymentToken` is immutable — any deployment using stETH, AMPL, aTokens, or equivalent tokens is permanently vulnerable.

**PoC Result**:
Three tests executed against a `MockRebasingToken` that simulates proportional balance adjustments. All passed.

```
[PASS] test_H2_negativeRebase_lastWithdrawerCannotWithdraw() (gas: 342678)
  Contract balance after 20% negative rebase: 16000000000000000000
  Sum of internal balances (stale):           20000000000000000000
  Shortfall: 4000000000000000000

  Beneficiary1 withdrew successfully (first mover advantage)
  Beneficiary2 withdraw() REVERTED
  [BUG CONFIRMED] 10 ETH internal balance permanently locked; contract holds only 6 ETH

[PASS] test_H2_positiveRebase_excessTokensLocked() (gas: 207321)
  After full withdrawal: contract still holds 2000000000000000000 tokens
  [BUG CONFIRMED] Excess tokens permanently locked — no sweep function

[PASS] test_H2_noSyncMechanismExists() (gas: 506)

Suite result: ok. 3 passed; 0 failed; 0 skipped
```

Evidence tag: `[POC-PASS]`

**Recommendation**:
The simplest and most robust fix is to explicitly document that rebasing tokens are not supported and add a comment in the constructor. If rebasing token support is required, the correct pattern is to track shares rather than absolute balances — storing the depositor's proportional share of the contract's total token holdings at deposit time, and computing withdrawal amounts against `paymentToken.balanceOf(address(this))` at withdrawal time.

A minimal documentation fix:
```solidity
constructor(address _paymentToken) {
    // NOTE: paymentToken must not be a rebasing token (e.g., stETH, AMPL, aTokens).
    // Rebasing tokens cause internal accounting to diverge from actual holdings,
    // resulting in insolvency (negative rebase) or permanently locked surplus (positive rebase).
    paymentToken = IERC20(_paymentToken);
}
```

If robust rebasing token support is needed, replace fixed-amount storage with a shares-based accounting model and compute withdrawals against the live token balance.

---

### [M-02] Blacklisted or Non-Withdrawable Address Fund Lock [VERIFIED]

**Severity**: Medium
**Location**: `src/ThresholdGatedDrainERC20.sol:L157-L163`
**Confidence**: HIGH (4 agents confirmed, Static Analysis: Partial, PoC: PASS)

**Description**:
The contract's sole fund exit is the `withdraw()` function, which unconditionally transfers tokens to `msg.sender`:

```solidity
function withdraw() external {
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(msg.sender, amount);  // L161: destination always msg.sender
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

`msg.sender` serves simultaneously as the authorization key (`balances[msg.sender]`) and the transfer destination. There is no `withdrawTo(address recipient)` variant, no admin rescue function, and no admin role in the contract.

This design creates two independent permanent fund-lock vectors:

**Blacklisted address vector:** Compliance tokens — most notably USDC (Circle) and USDT (Tether), which together represent the dominant use case for payment escrow contracts — implement a blacklisting mechanism allowing the token issuer to block specific addresses from sending or receiving tokens. If an address credited with a `balances[]` entry is subsequently blacklisted, `paymentToken.transfer(msg.sender, amount)` reverts on every call. The internal balance cannot be routed to any alternative address, and no other party can withdraw on behalf of the blacklisted user. The funds are permanently locked.

**Non-withdrawable contract address vector:** If the depositor configures a smart contract address as a beneficiary, operator, or is itself a contract, and that contract lacks the ability to call `withdraw()` (e.g., a multisig that has been bricked, a deprecated proxy, or a contract without a withdraw delegation mechanism), the credited balance is unrecoverable by the same logic.

All three fund recipient roles are equally affected:
- **Beneficiary**: credited at `balances[d.beneficiary]` on deal pass (L131)
- **Operator**: credited at `balances[d.operator]` for the fee on deal pass (L133)
- **Depositor**: credited at `balances[depositor]` on deal fail/refund (L137, L151)

**No escape path exists in the contract.** A review of all functions confirms: `deposit()`, `score()`, `refund()`, `setOperatorRegistration()`, and `balanceOf()` provide no alternative mechanism to move funds to a different address or for another party to act on behalf of a locked address.

**Impact**:
- Any address with a credited balance that becomes blacklisted after crediting loses all funds permanently. The locked amount equals the full credited balance — there is no partial recovery.
- Blacklisting of commonly-used payment addresses is an active, real-world event. USDC and USDT have blacklisted hundreds of addresses related to sanctions compliance (OFAC), money laundering investigations, and exploit response. A depositor choosing USDC as `paymentToken` exposes all deal participants to this risk with no contractual recourse.
- The affected user bears the full loss with no time bound — the lock is permanent as long as the blacklist remains active and the contract offers no alternative exit.

**PoC Result**:
Four tests executed against a `MockBlacklistToken` that simulates USDC-style address blocking. All passed.

```
[PASS] test_H3_blacklistedBeneficiary_fundsLocked() (gas: 238376)
  Beneficiary blacklisted after scoring. Internal balance: 9000000000000000000
  withdraw() REVERTED — BUG CONFIRMED
  Balance after failed withdraw: 9000000000000000000 (unchanged)
  No alternative exit path exists.

[PASS] test_H3_blacklistedDepositor_refundLocked() (gas: 197828)
  Depositor refund credited: 10000000000000000000
  Depositor blacklisted. withdraw() REVERTED
  [BUG CONFIRMED] Refund permanently locked: 10000000000000000000

[PASS] test_H3_blacklistedOperator_feeLocked() (gas: 226649)
  Operator fee credited: 1000000000000000000
  Operator blacklisted. withdraw() REVERTED
  [BUG CONFIRMED] Fee permanently locked: 1000000000000000000

[PASS] test_H3_noAlternativeWithdrawalPath() (gas: 205422)
  Only withdraw() exists as exit. Always transfers to msg.sender.
  No withdrawTo(), no adminRescue(), no admin role confirmed.

Suite result: ok. 4 passed; 0 failed; 0 skipped
```

Evidence tag: `[POC-PASS]`

**Recommendation**:
Add a `withdrawTo(address recipient)` overload that allows the caller to redirect their own credited balance to an alternative destination. This preserves the self-authorization model (only the credited address can initiate) while removing the hard dependency on `msg.sender` being the transfer target:

```solidity
function withdrawTo(address recipient) external {
    if (recipient == address(0)) revert InvalidDeposit();
    uint256 amount = balances[msg.sender];
    if (amount == 0) revert NoBalance();
    balances[msg.sender] = 0;
    bool ok = paymentToken.transfer(recipient, amount);
    if (!ok) revert TokenTransferFailed();
    emit Withdrawal(msg.sender, amount);
}
```

The existing `withdraw()` function can be kept as a convenience wrapper (`withdrawTo(msg.sender)`). This change requires no trust model changes and adds no new attack surface — the caller still authorizes the withdrawal, they simply choose where funds are sent.
