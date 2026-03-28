// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "../src/ThresholdGatedDrainV2.sol";

contract RevertingReceiver {
    receive() external payable { revert(); }
}

contract ThresholdGatedDrainV2Test is Test {
    ThresholdGatedDrainV2 public drain;

    address depositor  = address(0x1);
    address beneficiary = address(0x2);
    address arbiter    = address(0x3);
    address operator   = address(0x4);
    address stranger   = address(0x5);
    bytes32 dealId     = keccak256("deal1");

    uint8   threshold  = 70;
    uint32  deadline;
    uint16  feeBps     = 1000; // 10%
    uint96  amount     = 1 ether;

    function setUp() public {
        drain = new ThresholdGatedDrainV2();
        deadline = uint32(block.timestamp + 1 days);
        vm.deal(depositor, 100 ether);
        vm.deal(stranger, 100 ether);

        // Register operator
        vm.prank(operator);
        drain.setOperatorRegistration(true);
    }

    function _deposit() internal {
        vm.prank(depositor);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps);
    }

    function _depositNoFee() internal {
        vm.prank(depositor);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, address(0), threshold, deadline, 0);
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
        assertEq(beneficiary.balance, beneficiaryAmt);
    }

    // --- Rejection ---
    function test_rejection() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 50); // below threshold

        assertEq(drain.balanceOf(depositor), uint256(amount));
        assertEq(drain.balanceOf(beneficiary), 0);

        vm.prank(depositor);
        drain.withdraw();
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
        assertEq(depositor.balance, 100 ether); // started with 100, deposited 1, refunded 1
    }

    // --- Fee Split ---
    function test_feeSplit() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        uint256 fee = uint256(amount) * 1000 / 10_000; // 10% of 1 ether = 0.1 ether
        uint256 beneficiaryAmt = uint256(amount) - fee;

        assertEq(drain.balanceOf(beneficiary), beneficiaryAmt);
        assertEq(drain.balanceOf(operator), fee);
        assertEq(fee, 0.1 ether);
        assertEq(beneficiaryAmt, 0.9 ether);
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
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, operator, threshold, deadline, 5000);

        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        assertEq(drain.balanceOf(operator), uint256(amount) / 2);
        assertEq(drain.balanceOf(beneficiary), uint256(amount) / 2);
    }

    // --- Fee Above 5000 Reverts ---
    function test_feeBpsAbove5000Reverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, operator, threshold, deadline, 5001);
    }

    // --- Pull Payment Safe ---
    function test_pullPaymentSafe() public {
        RevertingReceiver rev = new RevertingReceiver();
        address revAddr = address(rev);

        vm.prank(depositor);
        drain.deposit{value: amount}(dealId, revAddr, arbiter, address(0), threshold, deadline, 0);

        // Score should succeed even though beneficiary can't receive ETH
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        assertEq(drain.balanceOf(revAddr), uint256(amount));

        // Withdraw will fail for reverting receiver, but that's their problem
        vm.prank(revAddr);
        vm.expectRevert(ThresholdGatedDrainV2.EthTransferFailed.selector);
        drain.withdraw();
    }

    // --- Double Score Reverts ---
    function test_doubleScoreReverts() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 100);

        vm.prank(arbiter);
        vm.expectRevert(ThresholdGatedDrainV2.AlreadySettled.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Double Refund Reverts ---
    function test_doubleRefundReverts() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(depositor);
        drain.refund(dealId);

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.AlreadySettled.selector);
        drain.refund(dealId);
    }

    // --- Score After Deadline Reverts ---
    function test_scoreAfterDeadlineReverts() public {
        _deposit();
        vm.warp(deadline + 1);

        vm.prank(arbiter);
        vm.expectRevert(ThresholdGatedDrainV2.DeadlinePassed.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Refund Before Deadline Reverts ---
    function test_refundBeforeDeadlineReverts() public {
        _deposit();

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.DeadlineNotPassed.selector);
        drain.refund(dealId);
    }

    // --- Only Arbiter Can Score ---
    function test_onlyArbiterCanScore() public {
        _deposit();

        vm.prank(stranger);
        vm.expectRevert(ThresholdGatedDrainV2.NotArbiter.selector);
        drain.score(depositor, dealId, 100);
    }

    // --- Only Depositor Can Refund ---
    function test_onlyDepositorCanRefund() public {
        _deposit();
        vm.warp(deadline + 1);

        // stranger tries to refund depositor's deal — but refund uses msg.sender as depositor key
        vm.prank(stranger);
        vm.expectRevert(ThresholdGatedDrainV2.MissingDeal.selector);
        drain.refund(dealId);
    }

    // --- Operator Registration Required ---
    function test_operatorRegistrationRequired() public {
        address unreg = address(0x99);
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.UnregisteredOperator.selector);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, unreg, threshold, deadline, 1000);
    }

    // --- Zero Deposit Reverts ---
    function test_zeroDepositReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: 0}(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps);
    }

    // --- Zero Threshold Reverts ---
    function test_zeroThresholdReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, operator, 0, deadline, feeBps);
    }

    // --- Threshold Above 100 Reverts ---
    function test_thresholdAbove100Reverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, operator, 101, deadline, feeBps);
    }

    // --- Zero Beneficiary Reverts ---
    function test_zeroBeneficiaryReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, address(0), arbiter, operator, threshold, deadline, feeBps);
    }

    // --- Zero Arbiter Reverts ---
    function test_zeroArbiterReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, beneficiary, address(0), operator, threshold, deadline, feeBps);
    }

    // --- L-04: Depositor As Arbiter Reverts ---
    function test_depositorAsArbiterReverts() public {
        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: amount}(dealId, beneficiary, depositor, operator, threshold, deadline, feeBps);
    }

    // --- L-04: Arbiter As Operator Reverts ---
    function test_arbiterAsOperatorReverts() public {
        // Register arbiter as operator so it passes the registration check
        vm.prank(arbiter);
        drain.setOperatorRegistration(true);

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidOperator.selector);
        drain.deposit{value: amount}(dealId, beneficiary, arbiter, arbiter, threshold, deadline, feeBps);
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

        assertEq(recipient.balance, beneficiaryAmt);
        assertEq(drain.balanceOf(beneficiary), 0);
    }

    // --- M-02: WithdrawTo Zero Address Reverts ---
    function test_withdrawToZeroAddressReverts() public {
        _deposit();
        vm.prank(arbiter);
        drain.score(depositor, dealId, 80);

        vm.prank(beneficiary);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.withdrawTo(address(0));
    }

    // --- Fuzz: Fee Conservation ---
    function testFuzz_feeConservation(uint96 _amount, uint16 _feeBps) public {
        vm.assume(_amount > 0);
        vm.assume(_feeBps <= 5000);

        vm.deal(depositor, uint256(_amount) + 1 ether);

        address _operator = address(0x77);
        vm.prank(_operator);
        drain.setOperatorRegistration(true);

        address _beneficiary = address(0x88);
        bytes32 _id = keccak256(abi.encodePacked(_amount, _feeBps));

        if (_feeBps > 0) {
            vm.prank(depositor);
            drain.deposit{value: _amount}(_id, _beneficiary, arbiter, _operator, 50, deadline, _feeBps);
        } else {
            vm.prank(depositor);
            drain.deposit{value: _amount}(_id, _beneficiary, arbiter, address(0), 50, deadline, 0);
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

    // --- Fuzz: uint96 Overflow ---
    function testFuzz_uint96Overflow(uint256 _amount) public {
        _amount = bound(_amount, uint256(type(uint96).max) + 1, uint256(type(uint96).max) + 100 ether);
        vm.deal(depositor, _amount + 1);

        vm.prank(depositor);
        vm.expectRevert(ThresholdGatedDrainV2.InvalidDeposit.selector);
        drain.deposit{value: _amount}(dealId, beneficiary, arbiter, operator, threshold, deadline, feeBps);
    }
}
