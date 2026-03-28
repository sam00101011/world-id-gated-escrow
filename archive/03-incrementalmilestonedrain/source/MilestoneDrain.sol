// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

/// @title MilestoneDrain — incremental escrow with up to 8 hash-gated milestones
contract MilestoneDrain {
    address public immutable payee;
    address public immutable approver;
    address public immutable depositor;
    uint40  public immutable deadline;   // unix timestamp
    uint8   public approved;             // bitmap, bit i = milestone i released

    bytes32[8] public milestoneHash;
    uint128[8] public portion;

    event Approved(uint8 indexed index, bytes32 evidence, uint128 amount);
    event Refunded(address indexed depositor, uint256 amount);

    error BadIndex();
    error BadEvidence();
    error AlreadyApproved();
    error DeadlineNotPassed();
    error DeadlinePassed();
    error NotApprover();
    error NotDepositor();
    error TransferFailed();

    constructor(
        address _payee,
        address _approver,
        uint40  _deadline,
        bytes32[8] memory _hashes,
        uint128[8] memory _portions
    ) payable {
        // Verify portions sum equals deposit
        uint256 total;
        for (uint256 i; i < 8; ) {
            total += _portions[i];
            milestoneHash[i] = _hashes[i];
            portion[i] = _portions[i];
            unchecked { ++i; }
        }
        require(total == msg.value, "deposit mismatch");

        payee     = _payee;
        approver  = _approver;
        depositor = msg.sender;
        deadline  = _deadline;
    }

    /// @notice Approver releases milestone i by supplying the preimage whose
    ///         keccak256 matches the stored milestoneHash[i].
    function approve(uint8 index, bytes32 evidence) external {
        if (msg.sender != approver)          revert NotApprover();
        if (index >= 8)                      revert BadIndex();
        if (block.timestamp >= deadline)     revert DeadlinePassed();
        uint8 bit = uint8(1 << index);
        if (approved & bit != 0)             revert AlreadyApproved();
        if (keccak256(abi.encode(evidence)) != milestoneHash[index])
                                             revert BadEvidence();

        approved |= bit;
        uint128 amt = portion[index];

        emit Approved(index, evidence, amt);

        (bool ok,) = payee.call{value: amt}("");
        if (!ok) revert TransferFailed();
    }

    /// @notice After deadline, depositor reclaims all unapproved portions.
    function refund() external {
        if (msg.sender != depositor)         revert NotDepositor();
        if (block.timestamp < deadline)      revert DeadlineNotPassed();

        uint256 total;
        uint8 snap = approved;
        for (uint256 i; i < 8; ) {
            if (snap & uint8(1 << i) == 0) {
                total += portion[i];
                portion[i] = 0;          // zero before transfer (reentrancy guard)
            }
            unchecked { ++i; }
        }
        // Mark all as approved so re-entry finds nothing
        approved = 0xFF;

        emit Refunded(depositor, total);

        if (total > 0) {
            (bool ok,) = depositor.call{value: total}("");
            if (!ok) revert TransferFailed();
        }
    }

    /// @notice Convenience: hash a candidate evidence value off-chain or on-chain.
    function hashEvidence(bytes32 evidence) external pure returns (bytes32) {
        return keccak256(abi.encode(evidence));
    }
}