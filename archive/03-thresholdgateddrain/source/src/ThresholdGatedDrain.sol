// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

contract ThresholdGatedDrain {
    struct Deal {
        address depositor;
        address beneficiary;
        address arbiter;
        uint128 amount;
        uint64  deadline;
        uint8   threshold;
        bool    settled;
    }

    mapping(bytes32 => Deal) public deals;

    event Deposited(bytes32 indexed id, address indexed depositor, address indexed beneficiary, address arbiter, uint128 amount, uint8 threshold, uint64 deadline);
    event Settled(bytes32 indexed id, address indexed beneficiary, uint128 amount, uint8 score);
    event Refunded(bytes32 indexed id, address indexed depositor, uint128 amount);

    error DealExists();
    error NoValue();
    error NotArbiter();
    error AlreadySettled();
    error DeadlineNotPassed();
    error DeadlinePassed();
    error ScoreBelowThreshold();
    error TransferFailed();

    function deposit(
        bytes32 id,
        address beneficiary,
        address arbiter,
        uint8   threshold,
        uint64  deadline
    ) external payable {
        if (deals[id].depositor != address(0)) revert DealExists();
        if (msg.value == 0)                    revert NoValue();
        if (deadline <= block.timestamp)        revert DeadlinePassed();
        deals[id] = Deal({
            depositor:   msg.sender,
            beneficiary: beneficiary,
            arbiter:     arbiter,
            amount:      uint128(msg.value),
            deadline:    deadline,
            threshold:   threshold,
            settled:     false
        });
        emit Deposited(id, msg.sender, beneficiary, arbiter, uint128(msg.value), threshold, deadline);
    }

    function judge(bytes32 id, uint8 score) external {
        Deal storage d = deals[id];
        if (msg.sender != d.arbiter)   revert NotArbiter();
        if (d.settled)                 revert AlreadySettled();
        if (block.timestamp > d.deadline) revert DeadlinePassed();
        if (score < d.threshold)       revert ScoreBelowThreshold();
        d.settled = true;
        uint128 amt = d.amount;
        d.amount = 0;
        _send(d.beneficiary, amt);
        emit Settled(id, d.beneficiary, amt, score);
    }

    function refund(bytes32 id) external {
        Deal storage d = deals[id];
        if (d.settled)                    revert AlreadySettled();
        if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
        d.settled = true;
        uint128 amt = d.amount;
        d.amount = 0;
        _send(d.depositor, amt);
        emit Refunded(id, d.depositor, amt);
    }

    function _send(address to, uint128 amt) internal {
        (bool ok,) = to.call{value: amt}("");
        if (!ok) revert TransferFailed();
    }
}