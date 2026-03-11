// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

enum StatusCode {
    OK,
    TOKEN_NOT_EXIST,
    NOT_OWNER,
    NOT_REVEALED,
    FARM_INACTIVE,
    FARM_ALREADY_ACTIVE,
    FARM_NOT_MATURE,
    NOTHING_TO_CLAIM,
    INVALID_RESOURCE,
    SELF_ATTACK,
    ATTACK_LIMIT_REACHED,
    TARGET_ALREADY_UNDER_ATTACK,
    ATTACK_NOT_READY,
    ATTACK_ALREADY_EXECUTED,
    TARGET_NOT_STEALABLE,
    PROTECTION_TOO_HIGH,
    ZERO_LOOT,
    NOT_AUTHORIZED,
    INVALID_INPUT
}

struct PreviewResult {
    StatusCode code;
    bool allowed;
    uint256 pendingAmount;
    uint256 travelTime;
    uint256 remainingAttacksToday;
    uint256 protectionLevel;
    uint256 effectiveStealPercent;
    uint256 secondsRemaining;
}