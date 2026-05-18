// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GasRefundPool
/// @notice Records gas spent per participant ahead of pool-funded refunds.
contract GasRefundPool {
    struct Account {
        uint256 gasSpent;
        uint256 refunded;
        uint64 lastRecordedAt;
    }

    address public admin;
    address public recorder;
    uint256 public refundBps;

    mapping(address => Account) private _accounts;
    mapping(address => bool) private _known;
    address[] private _participants;

    event GasRecorded(address indexed user, uint256 gasUnits, uint256 gasSpentTotal);

    error NotRecorder(address caller);
    error ZeroAddress();
    error NothingRecorded(address user);

    modifier onlyRecorder() {
        if (msg.sender != recorder) revert NotRecorder(msg.sender);
        _;
    }

    constructor(address initialAdmin, uint256 initialRefundBps) {
        if (initialAdmin == address(0)) revert ZeroAddress();
        admin = initialAdmin;
        recorder = initialAdmin;
        refundBps = initialRefundBps;
    }

    function recordGas(address user, uint256 gasUnits) external onlyRecorder {
        _recordGas(user, gasUnits);
    }

    function accountOf(address user) external view returns (uint256, uint256, uint64) {
        Account storage account = _accounts[user];
        return (account.gasSpent, account.refunded, account.lastRecordedAt);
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
        emit GasRecorded(user, gasUnits, account.gasSpent);
    }
}
