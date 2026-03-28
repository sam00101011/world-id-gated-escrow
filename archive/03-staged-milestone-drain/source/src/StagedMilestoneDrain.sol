// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

contract StagedMilestoneDrain {
    struct Deal {
        address depositor;
        address beneficiary;
        address arbiter;
        uint96  tranche1;   // wei
        uint96  tranche2;   // wei
        uint40  deadline;
        uint8   flags;      // bit0=t1released, bit1=t2released
    }

    mapping(bytes32 => Deal) public deals;

    event Deposited(bytes32 indexed id, address indexed depositor, address indexed beneficiary, address arbiter, uint96 tranche1, uint96 tranche2, uint40 deadline);
    event Released(bytes32 indexed id, uint8 tranche);
    event Cancelled(bytes32 indexed id);

    error BadDeal();
    error NotArbiter();
    error NotDepositor();
    error DeadlinePassed();
    error DeadlineNotPassed();
    error AlreadyReleased();
    error TransferFailed();

    function deposit(
        bytes32 id,
        address beneficiary,
        address arbiter,
        uint16  tranche1Bps,
        uint40  deadline
    ) external payable {
        if (deals[id].depositor != address(0)) revert BadDeal();
        if (beneficiary == address(0) || arbiter == address(0)) revert BadDeal();
        if (tranche1Bps == 0 || tranche1Bps >= 10000) revert BadDeal();
        if (deadline <= block.timestamp) revert BadDeal();
        uint256 total = msg.value;
        if (total == 0) revert BadDeal();
        uint96 t1 = uint96(total * tranche1Bps / 10000);
        uint96 t2 = uint96(total) - t1;
        deals[id] = Deal({
            depositor:   msg.sender,
            beneficiary: beneficiary,
            arbiter:     arbiter,
            tranche1:    t1,
            tranche2:    t2,
            deadline:    deadline,
            flags:       0
        });
        emit Deposited(id, msg.sender, beneficiary, arbiter, t1, t2, deadline);
    }

    function release1(bytes32 id) external {
        Deal storage d = deals[id];
        if (d.arbiter != msg.sender) revert NotArbiter();
        if (block.timestamp > d.deadline) revert DeadlinePassed();
        if (d.flags & 1 != 0) revert AlreadyReleased();
        d.flags |= 1;
        _send(d.beneficiary, d.tranche1);
        emit Released(id, 1);
    }

    function release2(bytes32 id) external {
        Deal storage d = deals[id];
        if (d.arbiter != msg.sender) revert NotArbiter();
        if (block.timestamp > d.deadline) revert DeadlinePassed();
        if (d.flags & 2 != 0) revert AlreadyReleased();
        d.flags |= 2;
        _send(d.beneficiary, d.tranche2);
        emit Released(id, 2);
    }

    function cancel(bytes32 id) external {
        Deal storage d = deals[id];
        if (d.depositor != msg.sender) revert NotDepositor();
        if (block.timestamp <= d.deadline) revert DeadlineNotPassed();
        uint256 refund;
        if (d.flags & 1 == 0) { refund += d.tranche1; d.flags |= 1; }
        if (d.flags & 2 == 0) { refund += d.tranche2; d.flags |= 2; }
        if (refund == 0) revert AlreadyReleased();
        _send(d.depositor, refund);
        emit Cancelled(id);
    }

    function _send(address to, uint256 amount) internal {
        (bool ok,) = to.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }
}