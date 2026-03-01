// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./InpinityNFT.sol";
import "./FarmingV1.sol";

contract PartnershipV1 is Ownable {
    InpinityNFT public inpinityNFT;
    FarmingV1 public farming;
    
    struct Partner {
        string name;
        address tokenAddress;
        uint256 blockId;        // Spezieller Block in der Pyramide
        uint256 startTime;
        uint256 endTime;
        bool active;
    }
    
    Partner[] public partners;
    mapping(address => uint256) public partnerIndex;
    mapping(uint256 => bool) public isPartnerBlock;
    
    event PartnerAdded(uint256 indexed partnerId, string name, address tokenAddress, uint256 blockId);
    event PartnerTokenFound(uint256 indexed partnerId, address indexed finder, uint256 amount);
    
    constructor(address _inpinityNFT, address _farming) Ownable(msg.sender) {
        inpinityNFT = InpinityNFT(_inpinityNFT);
        farming = FarmingV1(_farming);
    }
    
    // Partner hinzufügen (nur Owner)
    function addPartner(
        string memory name,
        address tokenAddress,
        uint256 blockId,
        uint256 duration
    ) external onlyOwner {
        require(!isPartnerBlock[blockId], "Block bereits als Partner vergeben");
        require(inpinityNFT.ownerOf(blockId) == address(this), "Block muss Contract gehoeren");
        
        partners.push(Partner({
            name: name,
            tokenAddress: tokenAddress,
            blockId: blockId,
            startTime: block.timestamp,
            endTime: block.timestamp + duration,
            active: true
        }));
        
        uint256 partnerId = partners.length - 1;
        partnerIndex[tokenAddress] = partnerId;
        isPartnerBlock[blockId] = true;
        
        emit PartnerAdded(partnerId, name, tokenAddress, blockId);
    }
    
    // Partner-Token finden (durch Piraten)
    function findPartnerToken(uint256 partnerId, address finder) external {
        Partner storage partner = partners[partnerId];
        require(partner.active, "Partner nicht aktiv");
        require(block.timestamp <= partner.endTime, "Partnerzeit abgelaufen");
        
        IERC20 token = IERC20(partner.tokenAddress);
        uint256 balance = token.balanceOf(address(this));
        
        if (balance > 0) {
            uint256 reward = balance / 100; // 1% Finderlohn
            uint256 remaining = balance - reward;
            
            token.transfer(finder, reward);
            token.transfer(owner(), remaining);
            
            emit PartnerTokenFound(partnerId, finder, reward);
        }
    }
    
    // Partner-Blöcke in der Pyramide markieren
    function getPartnerBlock(uint256 partnerId) external view returns (uint256) {
        return partners[partnerId].blockId;
    }
}