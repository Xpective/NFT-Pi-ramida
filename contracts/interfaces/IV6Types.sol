// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

enum V6StatusCode {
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
    TARGET_ALREADY_ATTACKED_TODAY,
    TARGET_ALREADY_UNDER_ATTACK,
    ATTACK_NOT_READY,
    ATTACK_ALREADY_EXECUTED,
    TARGET_NOT_STEALABLE,
    PROTECTION_TOO_HIGH,
    ZERO_LOOT,
    NOT_AUTHORIZED,
    INVALID_INPUT,
    INVALID_TREASURY,
    INVALID_POOL_CONFIG
}

struct PreviewResultV6 {
    V6StatusCode code;
    bool allowed;
    uint256 pendingAmount;           // gesamter pending Bestand dieser Ressource
    uint256 stealAmount;             // tatsächlich erwarteter Steal nach Prozent + Rundung
    uint256 travelTime;
    uint256 remainingAttacksToday;
    uint256 protectionLevel;
    uint256 effectiveStealPercent;   // in BPS
    uint256 secondsRemaining;
    uint256 attackerTokenId;         // gewählter Angriffsblock
}