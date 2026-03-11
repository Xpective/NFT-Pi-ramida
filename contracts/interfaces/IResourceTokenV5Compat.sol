// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IResourceTokenV5Compat {
    function mint(address to, uint256 id, uint256 amount) external;
    function mintBatch(address to, uint256[] calldata ids, uint256[] calldata amounts) external;

    function burn(address from, uint256 id, uint256 amount) external;
    function burnBatch(address from, uint256[] calldata ids, uint256[] calldata amounts) external;

    function uri(uint256 id) external view returns (string memory);
}