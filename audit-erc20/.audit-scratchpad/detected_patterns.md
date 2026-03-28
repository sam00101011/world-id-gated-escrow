# Detected Patterns

## Pattern Detection Results

| Pattern | Grep Keywords | Detected? | Flag | Evidence |
|---------|--------------|-----------|------|----------|
| Temporal | interval, epoch, period, duration | NO | - | No matches |
| Oracle | oracle, latestRoundData, TWAP, chainlink | NO | - | No matches |
| Flash Loan | flashLoan, flash, callback.*amount | NO | - | No matches |
| Flash Loan External | IUniswapV2Router, swap.*token, addLiquidity | NO | - | No matches |
| ERC4626 / Vault | ERC4626, vault, deposit.*shares | NO | - | No matches |
| Balance Dependent | balanceOf.*this, address.*balance | YES | BALANCE_DEPENDENT | `mapping(address => uint256) private balances;` (L24) |
| Cross-Chain | bridge, L1, L2, crossChain | NO | - | No matches |
| Semi-Trusted Role | onlyBot, onlyOperator, onlyKeeper, BOT_ROLE, operator, arbiter | YES | SEMI_TRUSTED_ROLE | arbiter (L12,45,82,91,107,122), operator (L13,46,83,96,97,108,133) |
| Migration | reinitializer, V2, V3, migrat, upgrade, legacy | NO | - | No matches |
| Share Allocation | shares, allocation, distribute, pro.rata, proportional, vest | NO | - | No matches |
| Monetary Parameter | rate, rebase, supply, mint.*burn, emission, inflation | NO | - | No matches |
| Signatures | ecrecover, ECDSA.recover, permit, EIP712, domainSeparator | NO | - | No matches |
| Outcome Delay | deadline, claimPeriod, default.*selection, fallback.*assign, expir | YES | OUTCOME_DELAY | deadline used in score() gating (L123) and refund() gating (L147) |

## Active Flags

| Flag | Confidence | Rationale |
|------|-----------|-----------|
| BALANCE_DEPENDENT | HIGH | Internal balance ledger (`balances` mapping) tracks funds independently of actual token balance |
| SEMI_TRUSTED_ROLE | HIGH | Arbiter controls fund routing via score(); operator receives fees; both set per-deal |
| OUTCOME_DELAY | MEDIUM | Deadline gates scoring vs refund; time-dependent state transition |

## Additional Manual Flags

| Flag | Confidence | Rationale |
|------|-----------|-----------|
| FEE_MECHANISM | HIGH | feeBps-based fee split between beneficiary and operator (L129-134) |
| THRESHOLD_GATING | HIGH | Score compared to threshold determines fund routing (L128) |
| ERC20_EXTERNAL | HIGH | External ERC20 transferFrom/transfer calls (L103, L161) |
