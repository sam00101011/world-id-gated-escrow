// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import "forge-std/Test.sol";
import "forge-std/console.sol";
import "../src/ThresholdGatedDrainERC20.sol";

/**
 * @title Test_H1: Fee-on-Transfer Token Insolvency
 *
 * BUG: deposit() credits `amount` to internal accounting (deal.amount = amount, L109)
 *      but paymentToken.transferFrom only delivers amount*(1-fee) to the contract (L103).
 *      The sum of all credited internal balances therefore exceeds the contract's actual
 *      token holdings. When the last beneficiary calls withdraw(), the outbound transfer
 *      fails because the contract cannot cover the full credited amount.
 *
 * EXPECTED: withdraw() succeeds for every depositor/beneficiary.
 * ACTUAL:   The last beneficiary's withdraw() reverts with TokenTransferFailed because
 *           the contract's true balance is less than the total credited balances.
 */

// ---------------------------------------------------------------------------
// MockFeeOnTransferToken — charges a flat 1% fee on every transferFrom/transfer.
// - transferFrom: fee is burned; recipient receives amount*(1-fee). Returns true.
// - transfer: if balance >= amount, fee is burned; recipient receives amount*(1-fee).
//             Returns false (not revert) on insufficient balance so the calling
//             contract's `if (!ok)` branch fires (ThresholdGatedDrainERC20.sol:L162).
// ---------------------------------------------------------------------------
contract MockFeeOnTransferToken {
    string  public name     = "FeeToken";
    string  public symbol   = "FEE";
    uint8   public decimals = 18;
    uint256 public totalSupply;

    uint256 public constant FEE_BPS = 100; // 1%

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply   += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    /// @dev Deducts `amount` from sender, delivers amount*(1-fee) to `to`, burns fee.
    ///      Returns FALSE (not revert) on insufficient balance so the protocol's
    ///      `if (!ok) revert TokenTransferFailed()` guard at L162 can fire.
    function transfer(address to, uint256 amount) external returns (bool) {
        if (balanceOf[msg.sender] < amount) return false; // return false, not revert
        uint256 fee      = amount * FEE_BPS / 10_000;
        uint256 received = amount - fee;
        balanceOf[msg.sender] -= amount;
        balanceOf[to]         += received;
        totalSupply           -= fee;
        return true;
    }

    /// @dev Same fee logic for transferFrom. Reverts on precondition failures
    ///      (deposit path: caller controls the amount and has approved it).
    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(balanceOf[from]               >= amount, "insufficient balance");
        require(allowance[from][msg.sender]   >= amount, "insufficient allowance");
        uint256 fee      = amount * FEE_BPS / 10_000;
        uint256 received = amount - fee;
        allowance[from][msg.sender] -= amount;
        balanceOf[from]             -= amount;
        balanceOf[to]               += received;
        totalSupply                 -= fee;
        return true;
    }
}

// ---------------------------------------------------------------------------
// ScaleHelper — thin wrapper so the scale-test loop body lives in its own
// stack frame, avoiding "Stack too deep" with deposit()'s 8 parameters.
// ---------------------------------------------------------------------------
contract ScaleHelper is Test {
    function depositAndScore(
        MockFeeOnTransferToken   token,
        ThresholdGatedDrainERC20 drain,
        uint256 idx,
        uint96  amt,
        uint32  dl,
        address arbiter,
        uint8   threshold
    ) external {
        address dep  = address(uint160(0x1000 + idx));
        address bene = address(uint160(0x2000 + idx));
        bytes32 id   = bytes32(idx);

        token.mint(dep, uint256(amt));
        vm.prank(dep);
        token.approve(address(drain), type(uint256).max);
        vm.prank(dep);
        drain.deposit(id, bene, arbiter, address(0), threshold, dl, 0, amt);
        vm.prank(arbiter);
        drain.score(dep, id, 100);
    }
}

// ---------------------------------------------------------------------------
// PoC Test
// ---------------------------------------------------------------------------
contract Test_H1_FeeOnTransfer is Test {

    // === CONTRACTS ===
    ThresholdGatedDrainERC20 public drain;
    MockFeeOnTransferToken   public feeToken;

    // === ACTORS ===
    address depositor1   = makeAddr("depositor1");
    address depositor2   = makeAddr("depositor2");
    address beneficiary1 = makeAddr("beneficiary1");
    address beneficiary2 = makeAddr("beneficiary2");
    address arbiter      = makeAddr("arbiter");

    uint96  DEPOSIT_AMOUNT = 1_000e18; // 1000 tokens each
    uint8   THRESHOLD      = 50;
    uint32  DEADLINE;

    bytes32 DEAL_ID_1 = keccak256("deal1");
    bytes32 DEAL_ID_2 = keccak256("deal2");

    // === SETUP ===
    function setUp() public {
        feeToken = new MockFeeOnTransferToken();
        drain    = new ThresholdGatedDrainERC20(address(feeToken));
        DEADLINE = uint32(block.timestamp + 1 days);

        // Fund both depositors
        feeToken.mint(depositor1, uint256(DEPOSIT_AMOUNT));
        feeToken.mint(depositor2, uint256(DEPOSIT_AMOUNT));

        // Approve drain to pull tokens
        vm.prank(depositor1);
        feeToken.approve(address(drain), type(uint256).max);
        vm.prank(depositor2);
        feeToken.approve(address(drain), type(uint256).max);
    }

    // -----------------------------------------------------------------------
    // test_H1_FeeOnTransferInsolvency
    //
    // Concrete proof of fund loss:
    //
    //   Deposit phase (L103 transferFrom with 1% FOT):
    //     depositor1 deposits 1000 → contract receives  990, deal.amount = 1000 (overcredited by 10)
    //     depositor2 deposits 1000 → contract receives  990, deal.amount = 1000 (overcredited by 10)
    //     Contract actual balance: 1980  |  Total credited: 2000  |  Deficit: 20
    //
    //   Score phase:
    //     balances[beneficiary1] = 1000, balances[beneficiary2] = 1000
    //
    //   Withdraw phase (L161 transfer with 1% FOT on the outbound side):
    //     beneficiary1 withdraws 1000 → contract debits 1000 from its balance
    //       (990 arrive at beneficiary1, 10 burned); contract balance: 1980-1000 = 980
    //     beneficiary2 withdraws 1000 → contract only holds 980, transfer() returns false
    //       → ThresholdGatedDrainERC20 reverts with TokenTransferFailed (L162)
    //
    // Result: beneficiary2 can never recover their 1000-token credit.
    // -----------------------------------------------------------------------
    function test_H1_FeeOnTransferInsolvency() public {
        // ── Phase 1: Two deposits ────────────────────────────────────────────

        vm.prank(depositor1);
        drain.deposit(DEAL_ID_1, beneficiary1, arbiter, address(0), THRESHOLD, DEADLINE, 0, DEPOSIT_AMOUNT);

        vm.prank(depositor2);
        drain.deposit(DEAL_ID_2, beneficiary2, arbiter, address(0), THRESHOLD, DEADLINE, 0, DEPOSIT_AMOUNT);

        uint256 contractBalAfterDeposits = feeToken.balanceOf(address(drain));
        console.log("=== AFTER DEPOSITS ===");
        console.log("deal.amount stored (per depositor):", uint256(DEPOSIT_AMOUNT));
        console.log("Contract actual token balance:     ", contractBalAfterDeposits);
        console.log("Expected (no FOT):                 ", uint256(DEPOSIT_AMOUNT) * 2);
        console.log("Shortfall from FOT fees:           ", uint256(DEPOSIT_AMOUNT) * 2 - contractBalAfterDeposits);

        // PRECONDITION CHECK: FOT must have taken fees on transferFrom
        assertLt(
            contractBalAfterDeposits,
            uint256(DEPOSIT_AMOUNT) * 2,
            "PRECONDITION: FOT token must deduct fees on transferFrom"
        );

        // ── Phase 2: Arbiter scores both deals PASS ──────────────────────────

        vm.prank(arbiter);
        drain.score(depositor1, DEAL_ID_1, 100);
        vm.prank(arbiter);
        drain.score(depositor2, DEAL_ID_2, 100);

        uint256 creditedBene1 = drain.balanceOf(beneficiary1);
        uint256 creditedBene2 = drain.balanceOf(beneficiary2);

        console.log("\n=== AFTER SCORING ===");
        console.log("balances[beneficiary1] (internal):", creditedBene1);
        console.log("balances[beneficiary2] (internal):", creditedBene2);
        console.log("Total internal credits:           ", creditedBene1 + creditedBene2);
        console.log("Contract actual balance:          ", feeToken.balanceOf(address(drain)));

        // Internal accounting credits FULL deal.amount — no adjustment for FOT
        assertEq(creditedBene1, uint256(DEPOSIT_AMOUNT));
        assertEq(creditedBene2, uint256(DEPOSIT_AMOUNT));

        // INSOLVENCY PROVEN AT ACCOUNTING LEVEL: credits > actual holdings
        assertGt(
            creditedBene1 + creditedBene2,
            feeToken.balanceOf(address(drain)),
            "INSOLVENCY: total credited balances exceed actual contract token holdings"
        );

        // ── Phase 3: First beneficiary withdraws — succeeds ──────────────────

        vm.prank(beneficiary1);
        drain.withdraw();  // succeeds: contract holds 1980, can cover 1000

        console.log("\n=== AFTER BENEFICIARY1 WITHDRAWS ===");
        console.log("Contract balance remaining:", feeToken.balanceOf(address(drain)));
        // After paying 1000 (of which 10 are burned by FOT), contract balance: 1980 - 1000 = 980

        // ── Phase 4: Second beneficiary withdraws — REVERTS ──────────────────

        console.log("\n=== BENEFICIARY2 WITHDRAW ATTEMPT ===");
        console.log("Contract balance:                    ", feeToken.balanceOf(address(drain)));
        console.log("balances[beneficiary2] owed (credit):", drain.balanceOf(beneficiary2));

        // CRITICAL ASSERTION: withdraw() reverts because contract holds 980 < 1000 owed
        // The FOT token's transfer() returns false (not revert) on insufficient balance.
        // ThresholdGatedDrainERC20.withdraw() at L162: `if (!ok) revert TokenTransferFailed()`
        vm.prank(beneficiary2);
        vm.expectRevert(ThresholdGatedDrainERC20.TokenTransferFailed.selector);
        drain.withdraw();

        console.log("\n=== VERDICT ===");
        console.log("beneficiary2 withdraw() REVERTED with TokenTransferFailed");
        console.log("Tokens owed to beneficiary2: ", uint256(DEPOSIT_AMOUNT));
        console.log("Tokens available in contract:", feeToken.balanceOf(address(drain)));
        console.log("Unrecoverable deficit:        ",
            uint256(DEPOSIT_AMOUNT) - feeToken.balanceOf(address(drain)));
    }

    // -----------------------------------------------------------------------
    // test_H1_InsolvencyDeficitGrowsLinearly
    //
    // Shows that deficit = N * depositAmount * feeBps / 10_000
    // confirming this is a systemic protocol-level issue.
    // -----------------------------------------------------------------------
    function test_H1_InsolvencyDeficitGrowsLinearly() public {
        uint256 N          = 10;
        uint96  depositAmt = 1_000e18;

        MockFeeOnTransferToken   freshToken = new MockFeeOnTransferToken();
        ThresholdGatedDrainERC20 freshDrain = new ThresholdGatedDrainERC20(address(freshToken));
        ScaleHelper helper = new ScaleHelper();

        uint32  dl        = uint32(block.timestamp + 1 days);
        uint256 totalCredited;

        for (uint256 i = 0; i < N; i++) {
            helper.depositAndScore(freshToken, freshDrain, i, depositAmt, dl, arbiter, THRESHOLD);
            totalCredited += uint256(depositAmt);
        }

        uint256 actualBalance = freshToken.balanceOf(address(freshDrain));
        uint256 deficit       = totalCredited - actualBalance;
        uint256 expectedDeficit = N * uint256(depositAmt) * MockFeeOnTransferToken(address(freshToken)).FEE_BPS() / 10_000;

        console.log("=== SCALE TEST: N deposits with 1% FOT fee ===");
        console.log("N:                                    ", N);
        console.log("Deposit amount per depositor:         ", uint256(depositAmt));
        console.log("Total credited by accounting:         ", totalCredited);
        console.log("Actual token balance of contract:     ", actualBalance);
        console.log("Insolvency deficit:                   ", deficit);
        console.log("Expected deficit (N * amt * 1%):      ", expectedDeficit);

        assertGt(deficit, 0,                "deficit must be positive");
        assertEq(deficit, expectedDeficit,  "deficit equals N * fee_per_deposit");
    }
}
