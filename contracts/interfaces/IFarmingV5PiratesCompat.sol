// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IV5Types.sol";

interface IFarmingV5PiratesCompat {
    function previewSteal(
        uint256 targetTokenId,
        uint8 resourceId,
        uint256 percentBps
    ) external view returns (PreviewResult memory);

    function stealResources(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percentBps
    ) external returns (uint256 stolen);
}