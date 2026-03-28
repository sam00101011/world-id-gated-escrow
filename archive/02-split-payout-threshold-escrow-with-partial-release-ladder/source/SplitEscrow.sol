// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

contract SplitEscrow {
    struct Escrow {
        address depositor;
        address beneficiary;
        address arbiter;
        uint128 amount;
        uint64  deadline;
        uint8   threshold;
        bool    settled;
    }

    mapping(bytes32 => Escrow)  public escrows;
    mapping(address => uint256) public claimable;

    event Deposited(bytes32 indexed id, address indexed depositor, uint128 amount, uint64 deadline);
    event Settled(bytes32 indexed id, uint128 beneficiaryAmt, uint128 depositorAmt);
    event Withdrawn(address indexed who, uint256 amount);

    function deposit(
        address beneficiary,
        address arbiter,
        uint8   threshold,
        uint64  deadline
    ) external payable returns (bytes32 id) {
        require(msg.value > 0 && deadline > block.timestamp);
        id = keccak256(abi.encode(msg.sender, beneficiary, arbiter, threshold, deadline, block.number));
        require(escrows[id].amount == 0);
        escrows[id] = Escrow({
            depositor:   msg.sender,
            beneficiary: beneficiary,
            arbiter:     arbiter,
            amount:      uint128(msg.value),
            deadline:    deadline,
            threshold:   threshold,
            settled:     false
        });
        emit Deposited(id, msg.sender, uint128(msg.value), deadline);
    }

    function settle(bytes32 id, uint8 score) external {
        Escrow storage e = escrows[id];
        require(msg.sender == e.arbiter);
        require(!e.settled);
        require(block.timestamp <= e.deadline);
        e.settled = true;
        uint128 amt = e.amount;
        uint128 beneficiaryAmt = uint128(uint256(amt) * score / 100);
        uint128 depositorAmt   = amt - beneficiaryAmt;
        if (beneficiaryAmt > 0) claimable[e.beneficiary] += beneficiaryAmt;
        if (depositorAmt  > 0) claimable[e.depositor]   += depositorAmt;
        emit Settled(id, beneficiaryAmt, depositorAmt);
    }

    function refund(bytes32 id) external {
        Escrow storage e = escrows[id];
        require(msg.sender == e.depositor);
        require(!e.settled);
        require(block.timestamp > e.deadline);
        e.settled = true;
        claimable[e.depositor] += e.amount;
    }

    function withdraw() external {
        uint256 amt = claimable[msg.sender];
        require(amt > 0);
        claimable[msg.sender] = 0;
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok);
        emit Withdrawn(msg.sender, amt);
    }
}