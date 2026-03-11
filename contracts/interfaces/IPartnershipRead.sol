// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IPartnershipRead {
    function isPartnerBlock(uint256 tokenId) external view returns (bool);
}