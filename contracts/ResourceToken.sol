// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC1155/ERC1155.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/Strings.sol";

contract ResourceToken is ERC1155, AccessControl {
    using Strings for uint256;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");

    // Ressourcen-IDs
    uint256 public constant OIL = 0;
    uint256 public constant LEMONS = 1;
    uint256 public constant IRON = 2;
    uint256 public constant GOLD = 3;
    uint256 public constant PLATINUM = 4;
    uint256 public constant COPPER = 5;      // reserviert für Partnerschaften
    uint256 public constant CRYSTAL = 6;
    uint256 public constant OBSIDIAN = 7;    // reserviert für Partnerschaften
    uint256 public constant MYSTERIUM = 8;
    uint256 public constant AETHER = 9;

    // Basis-URL für Metadaten (muss auf JSON zeigen)
    string private _baseURI = "https://inpinity.online/img/";

    constructor() ERC1155(_baseURI) {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }

    // Überschreibt die Standard-URI, um je nach ID die richtige JSON-Datei zu liefern
    function uri(uint256 id) public view override returns (string memory) {
        return string(abi.encodePacked(_baseURI, id.toString(), ".json"));
    }

    // Admin kann die Basis-URI ändern (falls nötig)
    function setBaseURI(string memory newURI) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _baseURI = newURI;
    }

    // Mint-Funktionen (nur für autorisierte Contracts)
    function mint(address to, uint256 id, uint256 amount) external onlyRole(MINTER_ROLE) {
        _mint(to, id, amount, "");
    }

    function mintBatch(address to, uint256[] memory ids, uint256[] memory amounts) external onlyRole(MINTER_ROLE) {
        _mintBatch(to, ids, amounts, "");
    }

    function burn(address from, uint256 id, uint256 amount) external onlyRole(BURNER_ROLE) {
        _burn(from, id, amount);
    }

    function burnBatch(address from, uint256[] memory ids, uint256[] memory amounts) external onlyRole(BURNER_ROLE) {
        _burnBatch(from, ids, amounts);
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC1155, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}