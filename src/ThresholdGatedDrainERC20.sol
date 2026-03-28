// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function transfer(address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract ThresholdGatedDrainERC20 {
    struct Deal {
        address beneficiary;
        address arbiter;
        address operator;
        uint96  amount;
        uint32  deadline;
        uint16  feeBps;
        uint8   threshold;
        bool    settled;
    }

    IERC20 public immutable paymentToken;

    mapping(address => mapping(bytes32 => Deal)) private deals;
    mapping(address => uint256) private balances;
    mapping(address => bool) private registeredOperators;

    // --- Errors ---
    error InvalidDeposit();
    error DealExists();
    error MissingDeal();
    error AlreadySettled();
    error NotArbiter();
    error DeadlinePassed();
    error DeadlineNotPassed();
    error NoBalance();
    error TokenTransferFailed();
    error InvalidOperator();
    error UnregisteredOperator();

    // --- Events ---
    event DealCreated(
        address indexed depositor,
        bytes32 indexed id,
        address beneficiary,
        address arbiter,
        address operator,
        uint96  amount,
        uint8   threshold,
        uint32  deadline,
        uint16  feeBps
    );
    event DealScored(
        address indexed depositor,
        bytes32 indexed id,
        uint8   score,
        bool    passed,
        uint256 beneficiaryAmount,
        uint256 operatorFee
    );
    event DealRefunded(
        address indexed depositor,
        bytes32 indexed id,
        uint96  amount
    );
    event Withdrawal(address indexed account, uint256 amount);
    event OperatorRegistration(address indexed operator, bool enabled);

    /// @notice paymentToken must not be a rebasing token (stETH, AMPL, aTokens).
    ///         Rebasing causes internal accounting to diverge from actual holdings.
    ///         Fee-on-transfer tokens are handled via balance-delta measurement.
    constructor(address _paymentToken) {
        paymentToken = IERC20(_paymentToken);
    }

    // --- Operator Registration ---
    function setOperatorRegistration(bool enabled) external {
        registeredOperators[msg.sender] = enabled;
        emit OperatorRegistration(msg.sender, enabled);
    }

    // --- Deposit ---
    function deposit(
        bytes32 id,
        address beneficiary,
        address arbiter,
        address operator,
        uint8   threshold,
        uint32  deadline,
        uint16  feeBps,
        uint96  amount
    ) external {
        if (amount == 0) revert InvalidDeposit();
        if (beneficiary == address(0)) revert InvalidDeposit();
        if (arbiter == address(0)) revert InvalidDeposit();
        if (arbiter == msg.sender) revert InvalidDeposit();
        if (deadline <= block.timestamp) revert InvalidDeposit();
        if (threshold == 0 || threshold > 100) revert InvalidDeposit();
        if (feeBps > 5000) revert InvalidDeposit();
        if (feeBps > 0) {
            if (operator == address(0)) revert InvalidOperator();
            if (operator == arbiter) revert InvalidOperator();
            if (!registeredOperators[operator]) revert UnregisteredOperator();
        }
        if (operator != address(0) && operator == arbiter) revert InvalidOperator();

        Deal storage d = deals[msg.sender][id];
        if (d.amount != 0 || d.settled) revert DealExists();

        // Write state FIRST (CEI pattern), then transfer, then measure
        d.beneficiary = beneficiary;
        d.arbiter = arbiter;
        d.operator = operator;
        d.deadline = deadline;
        d.feeBps = feeBps;
        d.threshold = threshold;

        // Balance-delta pattern for fee-on-transfer token support (H-01)
        uint256 before = paymentToken.balanceOf(address(this));
        bool ok = paymentToken.transferFrom(msg.sender, address(this), uint256(amount));
        if (!ok) revert TokenTransferFailed();
        uint256 received = paymentToken.balanceOf(address(this)) - before;
        if (received == 0) revert InvalidDeposit();
        d.amount = uint96(received); // store ACTUAL received, not requested

        emit DealCreated(msg.sender, id, beneficiary, arbiter, operator, uint96(received), threshold, deadline, feeBps);
    }

    // --- Score ---
    function score(address depositor, bytes32 id, uint8 value) external {
        Deal storage d = deals[depositor][id];
        if (d.amount == 0) revert MissingDeal();
        if (d.settled) revert AlreadySettled();
        if (msg.sender != d.arbiter) revert NotArbiter();
        if (block.timestamp > d.deadline) revert DeadlinePassed();

        d.settled = true;
        uint256 total = uint256(d.amount);

        if (value >= d.threshold) {
            uint256 fee = total * uint256(d.feeBps) / 10_000;
            uint256 beneficiaryAmount = total - fee;
            balances[d.beneficiary] += beneficiaryAmount;
            if (fee > 0) {
                balances[d.operator] += fee;
            }
            emit DealScored(depositor, id, value, true, beneficiaryAmount, fee);
        } else {
            balances[depositor] += total;
            emit DealScored(depositor, id, value, false, 0, 0);
        }
    }

    // --- Refund ---
    function refund(bytes32 id) external {
        Deal storage d = deals[msg.sender][id];
        if (d.amount == 0) revert MissingDeal();
        if (d.settled) revert AlreadySettled();
        if (block.timestamp <= d.deadline) revert DeadlineNotPassed();

        d.settled = true;
        uint96 amt = d.amount;
        balances[msg.sender] += uint256(amt);

        emit DealRefunded(msg.sender, id, amt);
    }

    // --- Withdraw ---
    function withdraw() external {
        uint256 amount = balances[msg.sender];
        if (amount == 0) revert NoBalance();
        balances[msg.sender] = 0;
        bool ok = paymentToken.transfer(msg.sender, amount);
        if (!ok) revert TokenTransferFailed();
        emit Withdrawal(msg.sender, amount);
    }

    // --- Withdraw To ---
    function withdrawTo(address recipient) external {
        if (recipient == address(0)) revert InvalidDeposit();
        uint256 amount = balances[msg.sender];
        if (amount == 0) revert NoBalance();
        balances[msg.sender] = 0;
        bool ok = paymentToken.transfer(recipient, amount);
        if (!ok) revert TokenTransferFailed();
        emit Withdrawal(msg.sender, amount);
    }

    // --- View ---
    function balanceOf(address account) external view returns (uint256) {
        return balances[account];
    }
}
