// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../src/ThresholdGatedDrainERC20.sol";

contract MockERC20 {
    string public name = "Mock Token";
    string public symbol = "MOCK";
    uint8 public decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        require(balanceOf[msg.sender] >= amount, "insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "insufficient balance");
        require(allowance[from][msg.sender] >= amount, "insufficient allowance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract ThresholdGatedDrainERC20Test is Test {
    ThresholdGatedDrainERC20 public drain;
    MockERC20 public token;

    address depositor   = address(0x1);
    address beneficiary = address(0x2);
    address arbiter     = address(0x3);
    address operator    = address(0x4);
    address stranger    = address(0x5);
    bytes32 dealId      = keccak256("deal1");

    uint8   threshold   = 70;
    uint32  deadline;
    uint16  feeBps      = 1000; // 10%
    uint96  amount      = 1 ether;

    function setUp() public {
        token = new MockERC20();
        drain = new ThresholdGatedDrainERC20(address(token));
        deadline = uint32(block.timestamp + 1 days);

        token.mint(depositor, 100 ether);
        token.mint(stranger, 100 ether);

        vm.prank(depositor);
        token.approve(address(drain), type(uint256).max);

        vm.prank(stranger);
        token.approve(address(drain), type(uint256).max);

        vm.prank(operator);
        drain.setOperatorRegistration(true);
    }

    function _deposit() internal {
        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps, amount);
    }

    function _depositNoFee() internal {
        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, address(0), threshold, deadline, 0, amount);
    }

    // --- Happy Path ---
    function test_happyPath() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 80);

        uint256 fee = uint256(amount) * feeBps / 10_000;
        uint256 beneficiaryAmt = uint256(amount) - fee;

        assertEq(drain.balanceOf(beneficiary), beneficiaryAmt);
        assertEq(drain.balanceOf(operator), fee);

        vm.prank(beneficiary);
        drain.withdraw();
        assertEq(token.balanceOf(beneficiary), beneficiaryAmt);
    }

    // --- Rejection ---
    function test_rejection() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 50);

        assertEq(drain.balanceOf(depositor), uint256(amount));
        assertEq(drain.balanceOf(beneficiary), 0);

        vm.prank(depositor);
        drain.withdraw();
        assertEq(token.balanceOf(depositor), 100 ether); // 100 - 1 + 1
    }

    // --- Exact Threshold ---
    function test_exactThreshold() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, threshold);

        uint256 fee = uint256(amount) * feeBps / 10_000;
        assertEq(drain.balanceOf(beneficiary), uint256(amount) - fee);
    }

    // --- One Below ---
    function test_oneBelow() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, threshold - 1);

        assertEq(drain.balanceOf(depositor), uint256(amount));
        assertEq(drain.balanceOf(beneficiary), 0);
    }

    // --- Deadline Refund ---
    function test_deadlineRefund() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(depositor);
        drain.refund(dealId);

        assertEq(drain.balanceOf(depositor), uint256(amount));

        vm.prank(depositor);
        drain.withdraw();
        assertEq(token.balanceOf(depositor), 100 ether);
    }

    // --- Fee Split ---
    function test_feeSplit() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        uint256 fee = uint256(amount) * 1000 / 10_000;
        uint256 beneficiaryAmt = uint256(amount) - fee;

        assertEq(drain.balanceOf(beneficiary), beneficiaryAmt);
        assertEq(drain.balanceOf(operator), fee);
    }

    // --- Zero Fee ---
    function test_zeroFee() public {
        _depositNoFee();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        assertEq(drain.balanceOf(beneficiary), uint256(amount));
        assertEq(drain.balanceOf(operator), 0);
    }

    // --- Max Fee ---
    function test_maxFee() public {
        vm.prank(depositor);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, 5000, amount);

        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        assertEq(drain.balanceOf(operator), uint256(amount) / 2);
        assertEq(drain.balanceOf(beneficiary), uint256(amount) / 2);
    }

    // --- Fee Above 5000 Reverts ---
    function test_feeBpsAbove5000Reverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, 5001, amount);
    }

    // --- Double Score Reverts ---
    function test_doubleScoreReverts() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        vm.prank(arbiter);
        vm.expectRevert(ThresholdGatedDrainERC20.AlreadySettled.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Double Refund Reverts ---
    function test_doubleRefundReverts() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(depositor);
        drain.refund(dealId);

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.AlreadySettled.selector);
        drain.refund(dealId);
    }

    // --- Score After Deadline Reverts ---
    function test_scoreAfterDeadlineReverts() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(arbiter);
        vm.expectRevert(ThresholdGatedDrainERC20.DeadlinePassed.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Refund Before Deadline Reverts ---
    function test_refundBeforeDeadlineReverts() public {
        _deposit();

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.DeadlineNotPassed.selector);
        drain.refund(dealId);
    }

    // --- Only Arbiter Can Score ---
    function test_onlyArbiterCanScore() public {
        _deposit();

        vm.prank(stranger);
        vm.expectRevert(ThresholdGatedDrainERC20.NotArbiter.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Only Depositor Can Refund ---
    function test_onlyDepositorCanRefund() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(stranger);
        vm.expectRevert(ThresholdGatedDrainERC20.MissingDeal.selector);
        drain.refund(dealId);
    }

    // --- Operator Registration Required ---
    function test_operatorRegistrationRequired() public {
        address unreg = address(0x99);
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.UnregisteredOperator.selector);
        drain.deposit(dealId, beneficiary, arbiter, unreg, threshold, deadline, 1000, amount);
    }

    // --- Zero Deposit Reverts ---
    function test_zeroDepositReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps, 0);
    }

    // --- Zero Threshold Reverts ---
    function test_zeroThresholdReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, arbiter, operator, 0, deadline, feeBps, amount);
    }

    // --- Threshold Above 100 Reverts ---
    function test_thresholdAbove100Reverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, arbiter, operator, 101, deadline, feeBps, amount);
    }

    // --- Zero Beneficiary Reverts ---
    function test_zeroBeneficiaryReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, address(0), arbiter, operator, threshold, deadline, feeBps, amount);
    }

    // --- Zero Arbiter Reverts ---
    function test_zeroArbiterReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, address(0), operator, threshold, deadline, feeBps, amount);
    }

    // --- Fuzz: Fee Conservation ---
    function testFuzz_feeConservation(uint96 _amount, uint16 _feeBps) public {
        vm.assume(_amount > 0);
        vm.assume(_feeBps <= 5000);

        token.mint(depositor, uint256(_amount));
        
        address _operator = address(0x77);
        vm.prank(_operator);
        drain.setOperatorRegistration(true);

        address _beneficiary = address(0x88);
        bytes32 _id = keccak256(abi.encodePacked(_amount, _feeBps));

        if (_feeBps > 0) {
            vm.prank(depositor);
            drain.deposit(_id, _beneficiary, arbiter, _operator, 50, deadline, _feeBps, _amount);
        } else {
            vm.prank(depositor);
            drain.deposit(_id, _beneficiary, arbiter, address(0), 50, deadline, 0, _amount);
        }

        vm.prank(arbiter);
        drain.score(depositor, _id, 100);

        uint256 fee = uint256(_amount) * uint256(_feeBps) / 10_000;
        uint256 beneficiaryBal = drain.balanceOf(_beneficiary);
        uint256 operatorBal = _feeBps > 0 ? drain.balanceOf(_operator) : 0;

        assertEq(beneficiaryBal + operatorBal, uint256(_amount), "fee conservation violated");
        assertEq(beneficiaryBal, uint256(_amount) - fee);
        assertEq(operatorBal, fee);
    }
}
