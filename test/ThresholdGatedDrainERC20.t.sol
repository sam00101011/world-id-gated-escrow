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

contract MockFeeOnTransferToken {
    string public name = "Fee Token";
    string public symbol = "FEE";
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
        uint256 fee = amount / 100; // 1% fee
        uint256 received = amount - fee;
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += received;
        // fee is burned (lost)
        totalSupply -= fee;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from] >= amount, "insufficient balance");
        require(allowance[from][msg.sender] >= amount, "insufficient allowance");
        allowance[from][msg.sender] -= amount;
        uint256 fee = amount / 100; // 1% fee
        uint256 received = amount - fee;
        balanceOf[from] -= amount;
        balanceOf[to] += received;
        // fee is burned (lost)
        totalSupply -= fee;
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

    // --- L-04: Depositor As Arbiter Reverts ---
    function test_depositorAsArbiterReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.deposit(dealId, beneficiary, depositor, operator, threshold, deadline, feeBps, amount);
    }

    // --- L-04: Arbiter As Operator Reverts ---
    function test_arbiterAsOperatorReverts() public {
        // Register arbiter as operator so it passes the registration check
        vm.prank(arbiter);
        drain.setOperatorRegistration(true);

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidOperator.selector);
        drain.deposit(dealId, beneficiary, arbiter, arbiter, threshold, deadline, feeBps, amount);
    }

    // --- M-02: WithdrawTo Happy Path ---
    function test_withdrawTo() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 80);

        uint256 fee = uint256(amount) * feeBps / 10_000;
        uint256 beneficiaryAmt = uint256(amount) - fee;

        address recipient = address(0xBEEF);
        vm.prank(beneficiary);
        drain.withdrawTo(recipient);

        assertEq(token.balanceOf(recipient), beneficiaryAmt);
        assertEq(drain.balanceOf(beneficiary), 0);
    }

    // --- M-02: WithdrawTo Zero Address Reverts ---
    function test_withdrawToZeroAddressReverts() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 80);

        vm.prank(beneficiary);
        vm.expectRevert(ThresholdGatedDrainERC20.InvalidDeposit.selector);
        drain.withdrawTo(address(0));
    }

    // --- H-01: Fee-on-Transfer Token Handled ---
    function test_feeOnTransferHandled() public {
        MockFeeOnTransferToken feeToken = new MockFeeOnTransferToken();
        ThresholdGatedDrainERC20 feeDrain = new ThresholdGatedDrainERC20(address(feeToken));

        feeToken.mint(depositor, 100 ether);

        vm.prank(depositor);
        feeToken.approve(address(feeDrain), type(uint256).max);

        vm.prank(operator);
        feeDrain.setOperatorRegistration(true);

        uint96 depositAmount = 10 ether;
        uint256 expectedReceived = uint256(depositAmount) - uint256(depositAmount) / 100; // 1% fee = 9.9 ether

        vm.prank(depositor);
        feeDrain.deposit(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps, depositAmount);

        // The contract should have stored the actual received amount, not the requested
        // Score the deal to check the stored amount
        vm.prank(arbiter);
        feeDrain.score(depositor, dealId, 100);

        uint256 feeAmt = expectedReceived * uint256(feeBps) / 10_000;
        uint256 beneficiaryAmt = expectedReceived - feeAmt;

        assertEq(feeDrain.balanceOf(beneficiary), beneficiaryAmt);
        assertEq(feeDrain.balanceOf(operator), feeAmt);
        assertEq(feeDrain.balanceOf(beneficiary) + feeDrain.balanceOf(operator), expectedReceived);
    }

    // --- H-01: Balance Delta On Deposit ---
    function test_balanceDeltaOnDeposit() public {
        // With a normal token, balance delta == requested amount
        _deposit();

        // Score to verify the stored amount
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        uint256 fee = uint256(amount) * feeBps / 10_000;
        uint256 beneficiaryAmt = uint256(amount) - fee;

        // Confirms d.amount was stored as the actual received (which equals requested for normal tokens)
        assertEq(drain.balanceOf(beneficiary), beneficiaryAmt);
        assertEq(drain.balanceOf(operator), fee);
        assertEq(drain.balanceOf(beneficiary) + drain.balanceOf(operator), uint256(amount));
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
