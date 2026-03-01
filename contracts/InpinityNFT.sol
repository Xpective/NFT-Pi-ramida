// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721Enumerable.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/Strings.sol";
import "@openzeppelin/contracts/utils/Base64.sol";
import "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IERC4906 {
    event MetadataUpdate(uint256 _tokenId);
}

contract InpinityNFT is ERC721Enumerable, Ownable, IERC4906 {
    using Strings for uint256;
    
    // ════════════════════════════════════════════════════════════════
    //                         KONSTANTEN
    // ════════════════════════════════════════════════════════════════
    
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    
    uint256 public constant MAX_ROWS = 1024;
    uint256 public constant PHASE_1_ROWS = 100;
    uint256 public constant MAX_SUPPLY = 1048576;
    uint256 public constant MINT_PRICE_ETH = 0.003 ether;
    uint256 public constant MINT_PRICE_INPI = 30 * 10**18;
    
    enum Rarity { BRONZE, SILVER, GOLD, PLATINUM, DIAMOND }
    
    struct BlockData {
        uint8 piDigit;
        uint8 phiDigit;
        uint256 row;
        uint256 col;
        bool revealed;
        uint256 farmingEndTime;
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         STATE VARIABLES
    // ════════════════════════════════════════════════════════════════
    
    bytes32 public piMerkleRoot;
    bytes32 public phiMerkleRoot;
    
    mapping(uint256 => BlockData) public blockData;
    mapping(uint256 => uint256) public mirrorOf;
    
    uint256 public currentMaxRow = PHASE_1_ROWS - 1;
    
    // ════════════════════════════════════════════════════════════════
    //                         EVENTS
    // ════════════════════════════════════════════════════════════════
    
    event BlockRevealed(uint256 indexed tokenId, uint8 piDigit, uint8 phiDigit, Rarity rarity);
    event BlockMirrored(uint256 indexed tokenId, uint256 indexed mirrorId);
    event RowExpanded(uint256 newRow);
    
    // ════════════════════════════════════════════════════════════════
    //                         CONSTRUCTOR
    // ════════════════════════════════════════════════════════════════
    
    constructor(bytes32 _piMerkleRoot, bytes32 _phiMerkleRoot) 
        ERC721("INPINITY Pyramid", "INPI-NFT") 
        Ownable(msg.sender)
    {
        piMerkleRoot = _piMerkleRoot;
        phiMerkleRoot = _phiMerkleRoot;
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         MINTING LOGIC
    // ════════════════════════════════════════════════════════════════
    
    function mintWithETH(uint256 row, uint256 col) external payable {
        require(msg.value == MINT_PRICE_ETH, "Falscher ETH Betrag");
        require(isValidPosition(row, col), "Ungueltige Position");
        require(_ownerOf(_tokenId(row, col)) == address(0), "Block bereits gemintet");
        
        _mintBlock(msg.sender, row, col);
    }
    
    function mintWithINPI(uint256 row, uint256 col) external {
        require(INPI.transferFrom(msg.sender, address(this), MINT_PRICE_INPI), "INPI Transfer fehlgeschlagen");
        require(isValidPosition(row, col), "Ungueltige Position");
        require(_ownerOf(_tokenId(row, col)) == address(0), "Block bereits gemintet");
        
        _mintBlock(msg.sender, row, col);
    }
    
    function mintMixed(uint256 row, uint256 col) external payable {
        uint256 halfEth = MINT_PRICE_ETH / 2;
        uint256 halfInpi = MINT_PRICE_INPI / 2;
        
        require(msg.value == halfEth, "Falscher ETH Betrag");
        require(INPI.transferFrom(msg.sender, address(this), halfInpi), "INPI Transfer fehlgeschlagen");
        require(isValidPosition(row, col), "Ungueltige Position");
        require(_ownerOf(_tokenId(row, col)) == address(0), "Block bereits gemintet");
        
        _mintBlock(msg.sender, row, col);
    }
    
    function _mintBlock(address to, uint256 row, uint256 col) internal {
        uint256 tokenId = _tokenId(row, col);
        _safeMint(to, tokenId);
        
        blockData[tokenId] = BlockData({
            piDigit: 0,
            phiDigit: 0,
            row: row,
            col: col,
            revealed: false,
            farmingEndTime: 0
        });
        
        uint256 mirrorId = _getMirrorTokenId(row, col);
        if (_ownerOf(mirrorId) != address(0) && mirrorId != tokenId) {
            mirrorOf[tokenId] = mirrorId;
            mirrorOf[mirrorId] = tokenId;
            emit BlockMirrored(tokenId, mirrorId);
        }
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         REVEAL LOGIC
    // ════════════════════════════════════════════════════════════════
    
    function revealBlock(uint256 tokenId, bytes32[] calldata piProof, bytes32[] calldata phiProof, uint8 piDigit, uint8 phiDigit) external {
        require(ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(!blockData[tokenId].revealed, "Bereits revealed");
        
        bytes32 piLeaf = keccak256(abi.encodePacked(blockData[tokenId].row, blockData[tokenId].col, piDigit));
        require(MerkleProof.verify(piProof, piMerkleRoot, piLeaf), "Ungueltiger Pi Proof");
        
        bytes32 phiLeaf = keccak256(abi.encodePacked(blockData[tokenId].row, blockData[tokenId].col, phiDigit));
        require(MerkleProof.verify(phiProof, phiMerkleRoot, phiLeaf), "Ungueltiger Phi Proof");
        
        blockData[tokenId].piDigit = piDigit;
        blockData[tokenId].phiDigit = phiDigit;
        blockData[tokenId].revealed = true;
        
        Rarity rarity = calculateRarity(tokenId);
        emit BlockRevealed(tokenId, piDigit, phiDigit, rarity);
        emit MetadataUpdate(tokenId);
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         RARITÄTS-BERECHNUNG
    // ════════════════════════════════════════════════════════════════
    
    function calculateRarity(uint256 tokenId) public view returns (Rarity) {
        BlockData memory data = blockData[tokenId];
        require(data.revealed, "Block nicht revealed");
        
        bool isSymmetrisch = _isSymmetric(data.row, data.col);
        bool isKollision = (data.piDigit == data.phiDigit);
        bool isPrimzahl = (data.piDigit == 2 || data.piDigit == 3 || data.piDigit == 5 || data.piDigit == 7);
        
        if (isPrimzahl && isSymmetrisch && isKollision) return Rarity.DIAMOND;
        if (isSymmetrisch && isKollision) return Rarity.PLATINUM;
        if (isKollision) return Rarity.GOLD;
        if (isSymmetrisch) return Rarity.SILVER;
        return Rarity.BRONZE;
    }
    
    function _isSymmetric(uint256 row, uint256 col) internal pure returns (bool) {
        return col == (2 * row - col);
    }
    
    function _getMirrorTokenId(uint256 row, uint256 col) internal pure returns (uint256) {
        uint256 mirrorCol = 2 * row - col;
        if (mirrorCol > 2 * row) return 0;
        return _tokenId(row, mirrorCol);
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         ON-CHAIN METADATA
    // ════════════════════════════════════════════════════════════════
    
    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        require(_ownerOf(tokenId) != address(0), "Block existiert nicht");
        
        BlockData memory data = blockData[tokenId];
        Rarity rarity = data.revealed ? calculateRarity(tokenId) : Rarity.BRONZE;
        
        string memory svg = generateSVG(tokenId, data, rarity);
        
        string memory json = string(abi.encodePacked(
            '{"name": "INPINITY Block #', tokenId.toString(), '",',
            '"description": "Ein Block in der Pi-Phi-Pyramide - wo Mathematik auf Kunst trifft",',
            '"image": "data:image/svg+xml;base64,', Base64.encode(bytes(svg)), '",',
            '"attributes": [',
            _getAttributes(data, rarity),
            ']}'
        ));
        
        return string(abi.encodePacked(
            "data:application/json;base64,",
            Base64.encode(bytes(json))
        ));
    }
    
    function generateSVG(uint256 tokenId, BlockData memory data, Rarity rarity) internal pure returns (string memory) {
        string memory color;
        
        if (rarity == Rarity.DIAMOND) color = "#b87ad0";
        else if (rarity == Rarity.PLATINUM) color = "#8a9ac0";
        else if (rarity == Rarity.GOLD) color = "#d4af37";
        else if (rarity == Rarity.SILVER) color = "#4a7a9a";
        else color = "#4a4a4a";
        
        return string(abi.encodePacked(
            '<svg width="500" height="600" xmlns="http://www.w3.org/2000/svg">',
            '<rect width="500" height="600" fill="', color, '"/>',
            '<text x="250" y="200" font-family="Arial" font-size="120" fill="cyan" text-anchor="middle">',
            data.revealed ? uint2str(data.piDigit) : "?",
            '</text>',
            '<text x="250" y="320" font-family="Arial" font-size="80" fill="gold" text-anchor="middle">',
            data.revealed ? uint2str(data.phiDigit) : "?",
            '</text>',
            '<text x="250" y="450" font-family="Arial" font-size="30" fill="white" text-anchor="middle">',
            'Reihe ', data.row.toString(), ' - Position ', data.col.toString(),
            '</text>',
            '<text x="250" y="500" font-family="Arial" font-size="20" fill="white" text-anchor="middle">',
            _getRarityName(rarity),
            '</text>',
            '</svg>'
        ));
    }
    
    function _getRarityName(Rarity rarity) internal pure returns (string memory) {
        if (rarity == Rarity.DIAMOND) return "DIAMANT";
        if (rarity == Rarity.PLATINUM) return "PLATIN";
        if (rarity == Rarity.GOLD) return "GOLD";
        if (rarity == Rarity.SILVER) return "SILBER";
        return "BRONZE";
    }
    
    function uint2str(uint8 _i) internal pure returns (string memory) {
        if (_i == 0) return "0";
        return Strings.toString(uint256(_i));
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         ATTRIBUTE FUNKTION
    // ════════════════════════════════════════════════════════════════
    
    function _getAttributes(BlockData memory data, Rarity rarity) internal view returns (string memory) {
        // Basis-Attribute
        string memory base = string(abi.encodePacked(
            '{"trait_type": "Reihe", "value": ', data.row.toString(), '},',
            '{"trait_type": "Position", "value": ', data.col.toString(), '},'
        ));
        
        // Pi Ziffer
        string memory piAttr;
        if (data.revealed) {
            piAttr = string(abi.encodePacked(
                '{"trait_type": "Pi Ziffer", "value": ', uint2str(data.piDigit), '},'
            ));
        } else {
            piAttr = '{"trait_type": "Pi Ziffer", "value": "?"},';
        }
        
        // Phi Ziffer
        string memory phiAttr;
        if (data.revealed) {
            phiAttr = string(abi.encodePacked(
                '{"trait_type": "Phi Ziffer", "value": ', uint2str(data.phiDigit), '},'
            ));
        } else {
            phiAttr = '{"trait_type": "Phi Ziffer", "value": "?"},';
        }
        
        // Rarität
        string memory rarityStr;
        if (rarity == Rarity.DIAMOND) rarityStr = "Diamant";
        else if (rarity == Rarity.PLATINUM) rarityStr = "Platin";
        else if (rarity == Rarity.GOLD) rarityStr = "Gold";
        else if (rarity == Rarity.SILVER) rarityStr = "Silber";
        else rarityStr = "Bronze";
        
        string memory rarityAttr = string(abi.encodePacked(
            '{"trait_type": "Raritaet", "value": "', rarityStr, '"},'
        ));
        
        // Revealed Status
        string memory revealedAttr = string(abi.encodePacked(
            '{"trait_type": "Revealed", "value": "', data.revealed ? "Ja" : "Nein", '"}'
        ));
        
        return string(abi.encodePacked(base, piAttr, phiAttr, rarityAttr, revealedAttr));
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         HILFSFUNKTIONEN
    // ════════════════════════════════════════════════════════════════
    
    function _tokenId(uint256 row, uint256 col) internal pure returns (uint256) {
        return row * 2048 + col;
    }
    
    function isValidPosition(uint256 row, uint256 col) public view returns (bool) {
        if (row > currentMaxRow) return false;
        return col <= 2 * row;
    }
    
    function getBlockPosition(uint256 tokenId) external view returns (uint256 row, uint256 col) {
        row = tokenId / 2048;
        col = tokenId % 2048;
    }
    
    // ════════════════════════════════════════════════════════════════
    //                         OWNER FUNCTIONS
    // ════════════════════════════════════════════════════════════════
    
    function expandPyramid() external onlyOwner {
        require(currentMaxRow + 1 < MAX_ROWS, "Maximale Reihen erreicht");
        currentMaxRow++;
        emit RowExpanded(currentMaxRow);
    }
    
    function withdrawETH() external onlyOwner {
        payable(owner()).transfer(address(this).balance);
    }
    
    function withdrawINPI() external onlyOwner {
        INPI.transfer(owner(), INPI.balanceOf(address(this)));
    }
}