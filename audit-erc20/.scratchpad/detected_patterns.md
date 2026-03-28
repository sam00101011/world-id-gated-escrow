# Detected Patterns

## Pattern Grep Results

| Pattern | Flag | Detected? | Details |
|---------|------|-----------|---------|
| interval/epoch/period/duration | TEMPORAL | NO | - |
| deadline/claimPeriod | TEMPORAL | **YES** | `deadline` (uint32) per-deal parameter, used in score() and refund() |
| oracle/latestRoundData/TWAP/chainlink | ORACLE | NO | - |
| flashLoan/flash/callback | FLASH_LOAN | NO | - |
| ERC4626/vault/deposit..shares | ERC4626 | NO | - |
| balanceOf..this/address..balance/balances | BALANCE_DEPENDENT | **YES** | Internal `balances` mapping for accounting (not balanceOf(this)) |
| bridge/L1/L2/tunnel/messenger | CROSS_CHAIN | NO | - |
| onlyBot/onlyOperator/onlyKeeper/BOT_ROLE/arbiter/operator | SEMI_TRUSTED_ROLE | **YES** | `arbiter` (controls score outcome), `operator` (self-registered, receives fees) |
| shares/allocation/distribute/proportional/vest | SHARE_ALLOCATION | NO | - |
| rate/rebase/supply/mint..burn/emission/inflation | MONETARY_PARAMETER | NO | - |
| ecrecover/ECDSA/permit/EIP712/domainSeparator | HAS_SIGNATURES | NO | - |
| threshold/feeBps/fee | CONSTRAINT_VARIABLES | **YES** | `threshold` (1-100), `feeBps` (0-5000), `fee` calculation in score() |

## Active Flags Summary

| Flag | Confidence | Relevance |
|------|-----------|-----------|
| TEMPORAL | Medium | deadline is per-deal, not a global epoch. Still relevant for time-based attacks. |
| BALANCE_DEPENDENT | High | Internal accounting via `balances` mapping. Critical for solvency analysis. |
| SEMI_TRUSTED_ROLE | High | Arbiter controls fund routing. Operator self-registers and receives fees. |
| CONSTRAINT_VARIABLES | High | threshold and feeBps are per-deal constraints set at deposit time. |

## Inactive Flags

ORACLE, FLASH_LOAN, ERC4626, CROSS_CHAIN, SHARE_ALLOCATION, MONETARY_PARAMETER, HAS_SIGNATURES, STORAGE_LAYOUT (no proxy/upgradeable), HAS_MULTI_CONTRACT (single contract), MIGRATION (no migration logic).

## Additional Observations

- **No admin/owner**: No global admin, no onlyOwner, no governance. Contract is immutable after deployment.
- **No upgradeability**: No proxy pattern, no delegatecall.
- **Solidity 0.8.28**: Overflow/underflow protection built in.
- **Custom errors**: Uses custom errors throughout (gas efficient).
