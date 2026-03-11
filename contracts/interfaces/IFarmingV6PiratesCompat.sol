// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./IV6Types.sol";

interface IFarmingV6PiratesCompat {
    function previewStealV6(
        uint256 targetTokenId,
        uint8 resourceId,
        uint256 percentBps,
        bool roundUpToMinimumOne
    ) external view returns (PreviewResultV6 memory);

    function stealResourcesV6(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percentBps,
        bool roundUpToMinimumOne
    ) external returns (uint256 stolen);

    function getAllPending(uint256 tokenId) external view returns (uint256[10] memory);

    function getFarmStatusCodeV6(uint256 tokenId) external view returns (V6StatusCode);

    function isFarmOwner(uint256 tokenId, address user) external view returns (bool);
}