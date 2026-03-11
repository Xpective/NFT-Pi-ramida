// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IInpinityNFTV5Compat {
    function ownerOf(uint256 tokenId) external view returns (address);

    function getBlockPosition(uint256 tokenId)
        external
        view
        returns (uint256 row, uint256 col);

    function blockData(uint256 tokenId)
        external
        view
        returns (
            uint8 piDigit,
            uint8 phiDigit,
            uint256 row,
            uint256 col,
            bool revealed,
            uint256 farmingEndTime
        );

    function calculateRarity(uint256 tokenId) external view returns (uint8);
}