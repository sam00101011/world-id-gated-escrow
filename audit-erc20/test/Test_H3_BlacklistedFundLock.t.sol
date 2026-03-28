// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/ThresholdGatedDrainERC20.sol";

/**
 * @title Test_H3: Blacklisted User Fund Lock
 *
 * BUG: ThresholdGatedDrainERC20.withdraw() calls paymentToken.transfer(msg.sender, amount).
 *      If the paymentToken blacklists msg.sender after their balance is credited, the transfer
 *      reverts and there is no alternative withdrawal path (no withdrawTo(address), no admin
 *      rescue mechanism). Funds credited to a blacklisted address are permanently locked.
 *
 * EXPECTED: A user with a credited balance can always recover their funds.
 * ACTUAL:   A blacklisted user's withdraw() always reverts. Funds are permanently locked.
 *           No other function can move those funds.
 */

/// @dev Mock ERC20 with USDC-style blacklisting.
/// Blacklisted addresses cannot send or receive tokens.
contract MockBlacklistToken {
    string public name = "Blacklist Token";
    string public symbol = "BLK";
    uint8  public decimals = 18;

    mapping(address => uint256) private _balances;
    mapping(address => mapping(address => uint256)) private _allowances;
    mapping(address => bool) private _blacklisted;
    uint256 public totalSupply;
    address public admin;

    constructor() {
        admin = msg.sender;
    }

    modifier notBlacklisted(address account) {
        require(!_blacklisted[account], "account is blacklisted");
        _;
    }

    function mint(address to, uint256 amount) external {
        _balances[to] += amount;
        totalSupply += amount;
    }

    function blacklist(address account) external {
        require(msg.sender == admin, "only admin");
        _blacklisted[account] = true;
    }

    function isBlacklisted(address account) external view returns (bool) {
        return _blacklisted[account];
    }

    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        _allowances[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount)
        external
        notBlacklisted(msg.sender)
        notBlacklisted(to)
        returns (bool)
    {
        require(_balances[msg.sender] >= amount, "insufficient balance");
        _balances[msg.sender] -= amount;
        _balances[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount)
        external
        notBlacklisted(from)
        notBlacklisted(to)
        returns (bool)
    {
        require(_balances[from] >= amount, "insufficient balance");
        require(_allowances[from][msg.sender] >= amount, "insufficient allowance");
        _allowances[from][msg.sender] -= amount;
        _balances[from] -= amount;
        _balances[to] += amount;
        return true;
    }
}

contract Test_H3_BlacklistedFundLock is Test {

    ThresholdGatedDrainERC20 public drain;
    MockBlacklistToken public token;

    address depositor   = makeAddr("depositor");
    address beneficiary = makeAddr("beneficiary");  // will be blacklisted
    address arbiter     = makeAddr("arbiter");
    address operator    = makeAddr("operator");
    address tokenAdmin;  // token's admin who can blacklist

    bytes32 dealId = keccak256("deal1");

    uint8  threshold = 50;
    uint32 deadline;
    uint16 feeBps = 1000; // 10%
    uint96 amount = 10 ether;

    function setUp() public {
        token = new MockBlacklistToken();
        tokenAdmin = address(this); // test contract is token admin
        drain = new ThresholdGatedDrainERC20(address(token));
        deadline = uint32(block.timestamp + 1 days);

        token.mint(depositor, 100 ether);

        vm.prank(depositor);
        token.approve(address(drain), type(uint256).max);

        vm.prank(operator);
        drain.setOperatorRegistration(true);
    }

    // =========================================================================
    // TEST 1: Full attack scenario - beneficiary blacklisted after balance credited
    // =========================================================================
    function test_H3_blacklistedBeneficiary_fundsLocked() public {
        console.log("=== H-3: Blacklisted Beneficiary - Permanent Fund Lock Proof ===\n");

        // Step 1: Depositor creates deal with beneficiary
        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount);
        console.log("Step 1: Deal created. Amount deposited:", amount);

        // Step 2: Arbiter scores as passing -> beneficiary gets credited
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100); // score >= threshold (100 >= 50)

        uint256 fee = uint256(amount) * feeBps / 10_000; // 10% = 1 ETH
        uint256 beneficiaryCredit = uint256(amount) - fee; // 9 ETH

        assertEq(drain.balanceOf(beneficiary), beneficiaryCredit, "beneficiary should have 9 ETH credited");
        assertEq(drain.balanceOf(operator), fee, "operator should have 1 ETH credited");

        console.log("Step 2: Deal scored (passed). Beneficiary internal balance:", drain.balanceOf(beneficiary));
        console.log("        Operator internal balance:", drain.balanceOf(operator));

        // Step 3: Token issuer blacklists the beneficiary (e.g., USDC compliance action)
        token.blacklist(beneficiary);
        assertTrue(token.isBlacklisted(beneficiary), "beneficiary should be blacklisted");
        console.log("\nStep 3: Beneficiary blacklisted by token issuer.");

        // Verify beneficiary still has internal balance (funds credited, not transferred yet)
        assertEq(drain.balanceOf(beneficiary), beneficiaryCredit, "internal balance still credited");
        console.log("        Internal balance still exists:", drain.balanceOf(beneficiary));

        // Step 4: Beneficiary attempts to withdraw -> REVERTS
        console.log("\nStep 4: Beneficiary attempts withdraw()...");
        vm.prank(beneficiary);
        vm.expectRevert(); // Reverts: "account is blacklisted" from token.transfer()
        drain.withdraw();
        console.log("        withdraw() REVERTED (as expected - BUG CONFIRMED)");

        // Step 5: Verify funds are still internally credited (permanently locked)
        assertEq(drain.balanceOf(beneficiary), beneficiaryCredit,
            "BUG: balance still credited but can never be withdrawn");
        console.log("\nStep 5: Balance still stuck at:", drain.balanceOf(beneficiary));
        console.log("        Tokens permanently locked - no alternative exit path");
        console.log("\n[BUG CONFIRMED] Beneficiary has", beneficiaryCredit, "locked permanently");
    }

    // =========================================================================
    // TEST 2: Blacklisted operator - same vulnerability applies
    // =========================================================================
    function test_H3_blacklistedOperator_feeLocked() public {
        console.log("=== H-3: Blacklisted Operator - Fee Lock Proof ===\n");

        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount);

        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        uint256 fee = uint256(amount) * feeBps / 10_000; // 1 ETH
        assertEq(drain.balanceOf(operator), fee);
        console.log("Operator fee credited:", fee);

        // Token issuer blacklists the operator
        token.blacklist(operator);
        console.log("Operator blacklisted by token issuer.");

        // Operator attempts to withdraw fee -> REVERTS
        vm.prank(operator);
        vm.expectRevert();
        drain.withdraw();
        console.log("Operator's withdraw() REVERTED");

        assertEq(drain.balanceOf(operator), fee, "BUG: operator fee permanently locked");
        console.log("[BUG CONFIRMED] Operator fee permanently locked:", fee);
    }

    // =========================================================================
    // TEST 3: Blacklisted depositor - refund path also affected
    // =========================================================================
    function test_H3_blacklistedDepositor_refundLocked() public {
        console.log("=== H-3: Blacklisted Depositor - Refund Lock Proof ===\n");

        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, address(0), threshold, deadline, 0, amount);

        // Score FAILS (below threshold) -> depositor gets refund credited
        vm.prank(arbiter);
        drain.score(depositor, dealId, 10); // 10 < 50 threshold -> fails

        assertEq(drain.balanceOf(depositor), uint256(amount));
        console.log("Depositor refund credited:", uint256(amount));

        // Token issuer blacklists the depositor AFTER the refund is credited
        token.blacklist(depositor);
        console.log("Depositor blacklisted after refund credited.");

        // Depositor attempts to withdraw refund -> REVERTS
        vm.prank(depositor);
        vm.expectRevert();
        drain.withdraw();
        console.log("Depositor's withdraw() REVERTED");

        assertEq(drain.balanceOf(depositor), uint256(amount), "BUG: refund permanently locked");
        console.log("[BUG CONFIRMED] Depositor's refund permanently locked:", uint256(amount));
    }

    // =========================================================================
    // TEST 4: Prove no alternative withdrawal path exists
    // =========================================================================
    function test_H3_noAlternativeWithdrawalPath() public {
        console.log("=== H-3: No Alternative Withdrawal Path - Code Trace ===\n");

        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, address(0), threshold, deadline, 0, amount);

        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        uint256 creditedAmount = drain.balanceOf(beneficiary);
        assertGt(creditedAmount, 0);

        // Blacklist beneficiary
        token.blacklist(beneficiary);

        // The ONLY withdrawal path is withdraw() at L157-163:
        //   function withdraw() external {
        //     uint256 amount = balances[msg.sender];  // only msg.sender
        //     ...
        //     paymentToken.transfer(msg.sender, amount);  // only to msg.sender
        //   }
        //
        // There is NO:
        //   - withdrawTo(address recipient) - would allow blacklisted address to redirect funds
        //   - adminRescue(address user, address to) - no admin exists
        //   - emergencyWithdraw(address to) - not implemented
        //   - Any fallback that accepts alternative destination addresses
        //
        // The contract has NO admin/owner role (confirmed in design_context.md line 48)
        // "No admin/owner role: The contract has no privileged admin."

        // Verify that withdraw() for beneficiary always reverts
        vm.prank(beneficiary);
        vm.expectRevert();
        drain.withdraw();

        // No other entity can withdraw on behalf of beneficiary
        // - Depositor cannot withdraw beneficiary's balance (balances[msg.sender] = 0 for depositor)
        // - Arbiter cannot withdraw beneficiary's balance
        // - Any random address cannot withdraw beneficiary's balance
        address anyone = makeAddr("anyone");
        vm.prank(anyone);
        vm.expectRevert(ThresholdGatedDrainERC20.NoBalance.selector); // anyone has no balance
        drain.withdraw();

        // The credited balance remains locked
        assertEq(drain.balanceOf(beneficiary), creditedAmount,
            "BUG: funds permanently locked - no alternative exit path");

        console.log("Code trace confirms: only withdraw() exists as exit path");
        console.log("withdraw() always calls paymentToken.transfer(msg.sender, amount)");
        console.log("No withdrawTo(), no adminRescue(), no admin role in contract");
        console.log("[BUG CONFIRMED] Permanently locked amount:", creditedAmount);
    }
}
