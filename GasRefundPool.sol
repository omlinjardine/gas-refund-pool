// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GasRefundPool
/// @notice Records gas spent per participant and pays refunds from a shared pool.
/// @dev Single self-contained file, no imports. Refunds are pull-based so a
///      reverting recipient cannot block the rest of the participant set.
contract GasRefundPool {
    /// @notice Per-participant accounting entry.
    struct Account {
        uint256 gasSpent;
        uint256 refunded;
        uint64 lastRecordedAt;
    }

    /// @notice Basis-point denominator for the refund rate.
    uint256 public constant BPS_DENOMINATOR = 10_000;
    /// @notice Hard ceiling on the refund rate (60%).
    uint256 public constant MAX_REFUND_BPS = 6_000;

    /// @notice Rotates the recorder and changes the refund rate.
    address public admin;
    /// @notice Sole address allowed to write gas usage.
    address public recorder;
    /// @notice Share of recorded gas value returned to participants, in bps.
    uint256 public refundBps;

    /// @notice Lifetime gas units written through recordGas.
    uint256 public totalGasRecorded;
    /// @notice Lifetime value paid out through refund.
    uint256 public totalRefunded;

    mapping(address => Account) private _accounts;
    mapping(address => bool) private _known;
    address[] private _participants;

    bool private _entered;

    event RecorderUpdated(address indexed previousRecorder, address indexed newRecorder);
    event RefundRateUpdated(uint256 previousBps, uint256 newBps);
    event GasRecorded(address indexed user, uint256 gasUnits, uint256 gasSpentTotal);
    event RefundPaid(address indexed user, uint256 amount);
    event PoolFunded(address indexed from, uint256 amount);

    error NotAdmin(address caller);
    error NotRecorder(address caller);
    error ZeroAddress();
    error RateOutOfBounds(uint256 requestedBps, uint256 maxBps);
    error NothingRecorded(address user);
    error NothingToRefund(address user);
    error RefundExceedsPool(uint256 requested, uint256 available);
    error TransferFailed(address to, uint256 amount);
    error ReentrantCall();
    error LengthMismatch(uint256 usersLength, uint256 amountsLength);

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin(msg.sender);
        _;
    }

    modifier onlyRecorder() {
        if (msg.sender != recorder) revert NotRecorder(msg.sender);
        _;
    }

    modifier nonReentrant() {
        if (_entered) revert ReentrantCall();
        _entered = true;
        _;
        _entered = false;
    }

    /// @notice Deploy the pool.
    /// @param initialAdmin Address that receives admin rights and recorder duty.
    /// @param initialRefundBps Starting refund rate in basis points.
    constructor(address initialAdmin, uint256 initialRefundBps) {
        if (initialAdmin == address(0)) revert ZeroAddress();
        if (initialRefundBps > MAX_REFUND_BPS) {
            revert RateOutOfBounds(initialRefundBps, MAX_REFUND_BPS);
        }
        admin = initialAdmin;
        recorder = initialAdmin;
        refundBps = initialRefundBps;
        emit RecorderUpdated(address(0), initialAdmin);
        emit RefundRateUpdated(0, initialRefundBps);
    }

    /// @notice Fund the pool; bare transfers land here.
    receive() external payable {
        emit PoolFunded(msg.sender, msg.value);
    }

    /// @notice Fund the pool through an explicit call.
    function fundPool() external payable {
        emit PoolFunded(msg.sender, msg.value);
    }

    /// @notice Replace the recorder address.
    /// @param newRecorder Non-zero address that may write gas usage.
    function setRecorder(address newRecorder) external onlyAdmin {
        if (newRecorder == address(0)) revert ZeroAddress();
        emit RecorderUpdated(recorder, newRecorder);
        recorder = newRecorder;
    }

    /// @notice Update the refund rate.
    /// @param newBps New rate in basis points; must not exceed MAX_REFUND_BPS.
    function setRefundBps(uint256 newBps) external onlyAdmin {
        if (newBps > MAX_REFUND_BPS) revert RateOutOfBounds(newBps, MAX_REFUND_BPS);
        emit RefundRateUpdated(refundBps, newBps);
        refundBps = newBps;
    }

    /// @notice Record gas units consumed by a participant.
    /// @param user Participant whose usage is credited.
    /// @param gasUnits Gas units to add; zero is rejected.
    function recordGas(address user, uint256 gasUnits) external onlyRecorder {
        _recordGas(user, gasUnits);
    }

    /// @notice Record gas for many participants in one call.
    /// @param users Participant addresses, parallel to gasUnits.
    /// @param gasUnits Gas units per participant.
    function recordGasBatch(address[] calldata users, uint256[] calldata gasUnits)
        external
        onlyRecorder
    {
        if (users.length != gasUnits.length) {
            revert LengthMismatch(users.length, gasUnits.length);
        }
        for (uint256 i = 0; i < users.length; ++i) {
            _recordGas(users[i], gasUnits[i]);
        }
    }

    /// @notice Claim the refund owed for recorded gas.
    /// @return amount Value transferred to the caller.
    function refund() external nonReentrant returns (uint256 amount) {
        Account storage account = _accounts[msg.sender];
        if (account.gasSpent == 0) revert NothingRecorded(msg.sender);
        amount = pendingRefund(msg.sender);
        if (amount == 0) revert NothingToRefund(msg.sender);
        uint256 available = address(this).balance;
        if (amount > available) revert RefundExceedsPool(amount, available);
        account.refunded += amount;
        totalRefunded += amount;
        emit RefundPaid(msg.sender, amount);
        (bool ok, ) = payable(msg.sender).call{value: amount}("");
        if (!ok) revert TransferFailed(msg.sender, amount);
    }

    /// @notice Refund a participant could claim right now.
    /// @param user Participant address.
    /// @return Owed value net of earlier refunds.
    function pendingRefund(address user) public view returns (uint256) {
        Account storage account = _accounts[user];
        uint256 entitled = (account.gasSpent * refundBps) / BPS_DENOMINATOR;
        if (entitled <= account.refunded) return 0;
        return entitled - account.refunded;
    }

    /// @notice Read the accounting entry for a participant.
    /// @param user Participant address.
    /// @return gasSpent Lifetime gas units credited.
    /// @return refunded Lifetime value already paid out.
    /// @return lastRecordedAt Timestamp of the latest write.
    function accountOf(address user)
        external
        view
        returns (uint256 gasSpent, uint256 refunded, uint64 lastRecordedAt)
    {
        Account storage account = _accounts[user];
        return (account.gasSpent, account.refunded, account.lastRecordedAt);
    }

    /// @notice Number of distinct participants ever recorded.
    function participantCount() external view returns (uint256) {
        return _participants.length;
    }

    /// @notice Participant address at a given index.
    /// @param index Position in the participant list.
    function participantAt(uint256 index) external view returns (address) {
        return _participants[index];
    }

    /// @notice Aggregate pool state in one call.
    /// @return balance Current pool balance in wei.
    /// @return rate Current refund rate in basis points.
    /// @return recorded Lifetime gas units recorded.
    /// @return paid Lifetime value refunded.
    function poolSnapshot()
        external
        view
        returns (uint256 balance, uint256 rate, uint256 recorded, uint256 paid)
    {
        return (address(this).balance, refundBps, totalGasRecorded, totalRefunded);
    }

    function _recordGas(address user, uint256 gasUnits) private {
        if (user == address(0)) revert ZeroAddress();
        if (gasUnits == 0) revert NothingRecorded(user);
        if (!_known[user]) {
            _known[user] = true;
            _participants.push(user);
        }
        Account storage account = _accounts[user];
        account.gasSpent += gasUnits;
        account.lastRecordedAt = uint64(block.timestamp);
        totalGasRecorded += gasUnits;
        emit GasRecorded(user, gasUnits, account.gasSpent);
    }
}
