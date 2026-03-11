// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IV6Types.sol";

interface IPiratesV6View {
    function previewAttackV6(
        uint256 attackerTokenId,
        uint256 targetTokenId,
        uint8 resourceId
    ) external view returns (PreviewResultV6 memory);

    function previewExecuteAttackV6(
        uint256 targetTokenId,
        uint256 attackIndex
    ) external view returns (PreviewResultV6 memory);

    function getRemainingAttacksToday(address attacker) external view returns (uint8);
    function getAttackCount(uint256 targetTokenId) external view returns (uint256);
}