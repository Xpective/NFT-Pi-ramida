// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IResourceTokenMercenaryV3 {
    function burn(address account, uint256 id, uint256 value) external;
    function burnBatch(address account, uint256[] calldata ids, uint256[] calldata values) external;
    function mint(address to, uint256 id, uint256 amount, bytes calldata data) external;
}