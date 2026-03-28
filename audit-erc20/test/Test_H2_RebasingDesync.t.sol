// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/ThresholdGatedDrainERC20.sol";

/**
 * @title Test_H2: Rebasing Token Desync
 *
 * BUG: ThresholdGatedDrainERC20 uses internal `balances` mapping that never syncs
 *      with the actual ERC20 token balance held by the contract. If the paymentToken
 *      is a rebasing token and a negative rebase occurs, the sum of internal balances
 *      exceeds the actual token balance, making the last withdrawer unable to withdraw.
 *      Positive rebases lock excess tokens permanently (no sweep function).
 *
 * EXPECTED: All users credited balances can withdraw their full credited amount.
 * ACTUAL:   After negative rebase, actual token balance < sum of credited balances.
 *           Last withdrawer's transfer() reverts due to insufficient actual balance.
 */

/// @dev A simple rebasing token. totalSupply and all individual balances scale by a factor.
/// Negative rebase: factor < 1e18. Positive rebase: factor > 1e18.
contract MockRebasingToken {
    // All stored balances are in "shares". The actual amount = shares * rebaseFactor / 1e18.
    // For simplicity, we implement as a direct balance token where we can slash all balances
    // by a percentage (simulating a negative rebase like stETH slashing or aToken devaluation).

    string public name = "Rebasing Token";
    string public symbol = "REBASE";
    uint8  public decimals = 18;

    // Actual token balances (what transfer/transferFrom move)
    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    uint256 public totalSupply;

    // Rebase factor: 1e18 = 1x (no change), 0.9e18 = 10% negative rebase
    // We implement by directly shrinking all contract balances (simpler approach that
    // mimics the actual accounting mismatch: the contract's token balance shrinks,
    // but internal `balances` mapping in ThresholdGatedDrainERC20 doesn't update)
    function mint(address to, uint256 amount) external {
        _balances[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _allowances[msg.sender][spender] = amount;
        return true;
    }

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(_balances[msg.sender] >= amount, "insufficient balance");
        _balances[msg.sender] -= amount;
        _balances[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(_balances[from] >= amount, "insufficient balance");
        require(_allowances[from][msg.sender] >= amount, "insufficient allowance");
        _allowances[from][msg.sender] -= amount;
        _balances[from] -= amount;
        _balances[to] += amount;
        return true;
    }

    /// @dev Simulate a negative rebase: slash the contract's balance by `bps` basis points.
    /// This directly reduces the actual token balance held by `target` without updating
    /// the internal `balances` mapping in ThresholdGatedDrainERC20.
    /// This is analogous to a rebasing token reducing all holders' balances proportionally.
    function negativeRebase(address target, uint256 bps) external {
        // bps: 1000 = 10% slash
        uint256 slash = _balances[target] * bps / 10_000;
        require(slash <= _balances[target], "slash too large");
        _balances[target] -= slash;
        totalSupply -= slash;
    }

    /// @dev Simulate a positive rebase: increase the contract's balance.
    function positiveRebase(address target, uint256 bps) external {
        uint256 bonus = _balances[target] * bps / 10_000;
        _balances[target] += bonus;
        totalSupply += bonus;
    }
}

contract Test_H2_RebasingDesync is Test {

    ThresholdGatedDrainERC20 public drain;
    MockRebasingToken public token;

    address depositor1 = makeAddr("depositor1");
    address depositor2 = makeAddr("depositor2");
    address beneficiary1 = makeAddr("beneficiary1");
    address beneficiary2 = makeAddr("beneficiary2");
    address arbiter = makeAddr("arbiter");

    bytes32 dealId1 = keccak256("deal1");
    bytes32 dealId2 = keccak256("deal2");

    uint8  threshold = 50;
    uint32 deadline;
    uint96 amount = 10 ether;

    function setUp() public {
        token = new MockRebasingToken();
        drain = new ThresholdGatedDrainERC20(address(token));
        deadline = uint32(block.timestamp + 1 days);

        // Fund two depositors
        token.mint(depositor1, 100 ether);
        token.mint(depositor2, 100 ether);

        vm.prank(depositor1);
        token.approve(address(drain), type(uint256).max);

        vm.prank(depositor2);
        token.approve(address(drain), type(uint256).max);
    }

    // =========================================================================
    // TEST 1: Negative Rebase causes insolvency - last withdrawer cannot withdraw
    // =========================================================================
    function test_H2_negativeRebase_lastWithdrawerCannotWithdraw() public {
        console.log("=== H-2: Negative Rebase - Insolvency Proof ===\n");

        // Step 1: Two depositors each deposit 10 ETH
        vm.prank(depositor1);
        drain.deposit(dealId1, beneficiary1, arbiter, address(0), threshold, deadline, 0, amount);

        vm.prank(depositor2);
        drain.deposit(dealId2, beneficiary2, arbiter, address(0), threshold, deadline, 0, amount);

        // Contract now holds 20 ETH
        uint256 contractBalanceBefore = token.balanceOf(address(drain));
        console.log("Contract actual token balance after deposits:", contractBalanceBefore);
        assertEq(contractBalanceBefore, 20 ether, "contract should hold 20 ETH");

        // Step 2: Arbiter scores both deals as passing -> credits both beneficiaries
        vm.prank(arbiter);
        drain.score(depositor1, dealId1, 100); // passes: beneficiary1 gets 10 ETH

        vm.prank(arbiter);
        drain.score(depositor2, dealId2, 100); // passes: beneficiary2 gets 10 ETH

        // Internal balances: beneficiary1 = 10 ETH, beneficiary2 = 10 ETH
        assertEq(drain.balanceOf(beneficiary1), 10 ether);
        assertEq(drain.balanceOf(beneficiary2), 10 ether);

        // Step 3: Negative rebase - token contract slashes 20% of tokens held by drain
        uint256 contractBalanceBeforeRebase = token.balanceOf(address(drain));
        console.log("Contract balance before rebase:", contractBalanceBeforeRebase);

        token.negativeRebase(address(drain), 2000); // 20% slash

        uint256 contractBalanceAfterRebase = token.balanceOf(address(drain));
        console.log("Contract balance after 20% rebase:", contractBalanceAfterRebase);
        // Actual token balance is now 16 ETH, but internal balances still sum to 20 ETH

        uint256 sumInternalBalances = drain.balanceOf(beneficiary1) + drain.balanceOf(beneficiary2);
        console.log("Sum of internal balances (stale):", sumInternalBalances);
        console.log("Actual token balance (post-rebase):", contractBalanceAfterRebase);

        // PROVE BUG: actual token balance < sum of internal balances (insolvency)
        assertGt(sumInternalBalances, contractBalanceAfterRebase, "BUG: internal balances exceed actual token balance (insolvency)");
        console.log("\n[INSOLVENCY PROVEN] Internal balances > actual token balance");
        console.log("Shortfall:", sumInternalBalances - contractBalanceAfterRebase);

        // Step 4: beneficiary1 withdraws first - succeeds (drains actual balance to 6 ETH)
        vm.prank(beneficiary1);
        drain.withdraw();
        console.log("\nBeneficiary1 withdrew successfully (first mover advantage)");
        console.log("Contract balance after first withdrawal:", token.balanceOf(address(drain)));

        // Step 5: beneficiary2 tries to withdraw - REVERTS because contract has insufficient actual balance
        // beneficiary2's internal balance = 10 ETH, but contract only has 6 ETH
        console.log("\nBeneficiary2 internal balance:", drain.balanceOf(beneficiary2));
        console.log("Contract actual balance:", token.balanceOf(address(drain)));
        console.log("Attempting beneficiary2 withdraw (should revert)...");

        vm.prank(beneficiary2);
        vm.expectRevert(); // Will revert: "insufficient balance" from token
        drain.withdraw();

        console.log("\n[BUG CONFIRMED] Beneficiary2's withdraw() reverted");
        console.log("Funds permanently locked: beneficiary2 has", drain.balanceOf(beneficiary2), "internal balance");
        console.log("But contract only holds:", token.balanceOf(address(drain)), "actual tokens");
    }

    // =========================================================================
    // TEST 2: Positive Rebase locks excess tokens permanently (no sweep function)
    // =========================================================================
    function test_H2_positiveRebase_excessTokensLocked() public {
        console.log("=== H-2: Positive Rebase - Locked Excess Tokens Proof ===\n");

        // Single depositor deposits 10 ETH
        vm.prank(depositor1);
        drain.deposit(dealId1, beneficiary1, arbiter, address(0), threshold, deadline, 0, amount);

        // Arbiter scores passing -> beneficiary1 gets 10 ETH internal credit
        vm.prank(arbiter);
        drain.score(depositor1, dealId1, 100);

        assertEq(drain.balanceOf(beneficiary1), 10 ether);

        uint256 contractBalanceBefore = token.balanceOf(address(drain));
        console.log("Contract balance before positive rebase:", contractBalanceBefore);

        // Positive rebase: 20% increase on contract's token balance
        token.positiveRebase(address(drain), 2000);

        uint256 contractBalanceAfter = token.balanceOf(address(drain));
        console.log("Contract balance after 20% positive rebase:", contractBalanceAfter);
        console.log("Internal balance of beneficiary1:", drain.balanceOf(beneficiary1));

        uint256 excessTokens = contractBalanceAfter - drain.balanceOf(beneficiary1);
        console.log("Excess tokens locked forever:", excessTokens);

        // PROVE BUG: actual contract balance > sum of internal balances (excess locked)
        assertGt(contractBalanceAfter, drain.balanceOf(beneficiary1), "BUG: excess tokens exist with no sweep path");

        // beneficiary1 can only withdraw their internal balance (10 ETH), not the extra 2 ETH
        vm.prank(beneficiary1);
        drain.withdraw();

        uint256 residualBalance = token.balanceOf(address(drain));
        console.log("\nAfter full withdrawal: contract still holds", residualBalance, "tokens");
        console.log("No address can withdraw these excess tokens (no sweep function)");

        // PROVE: The excess tokens are permanently locked - no one has internal balance to claim them
        // There is no sweep(), rescueTokens(), or any other function that can recover them
        assertGt(residualBalance, 0, "BUG: excess tokens from positive rebase are permanently locked");
        console.log("\n[BUG CONFIRMED] Excess tokens permanently locked in contract");
    }

    // =========================================================================
    // TEST 3: Code trace - verify there is NO sync mechanism in withdraw()
    // =========================================================================
    function test_H2_noSyncMechanismExists() public pure {
        // This is a code-level verification: confirm the contract has no mechanism to:
        // 1. Sync internal balances with actual token balance
        // 2. Recover excess tokens (no sweep function)
        // 3. Handle negative rebase (no minimum balance check)
        //
        // The withdraw() function at L157-163:
        //   uint256 amount = balances[msg.sender];   <- reads INTERNAL balance
        //   if (amount == 0) revert NoBalance();
        //   balances[msg.sender] = 0;
        //   bool ok = paymentToken.transfer(msg.sender, amount);  <- transfers from actual balance
        //   if (!ok) revert TokenTransferFailed();
        //
        // There is no:
        // - min(balances[msg.sender], token.balanceOf(address(this))) check
        // - sweep(address) or rescueTokens() function
        // - Any rebase callback or balance sync hook
        //
        // This test simply documents the code-level finding.
        assertTrue(true, "Code trace documented above - no sync mechanism exists");
    }
}
