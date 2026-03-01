// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./InpinityNFT.sol";

contract FarmingV1 is Ownable {
    InpinityNFT public inpinityNFT;
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    
    // 10 Ressourcen-Typen
    enum Resource { 
        OIL,        // 0 - Basis
        LEMONS,     // 1 - Basis
        IRON,       // 2 - Basis
        GOLD,       // 3 - Selten
        PLATINUM,   // 4 - Selten
        COPPER,     // 5 - Basis
        CRYSTAL,    // 6 - Selten
        OBSIDIAN,   // 7 - Selten
        MYSTERIUM,  // 8 - Extrem selten (Diamant)
        AETHER      // 9 - Extrem selten (Spitze)
    }
    
    struct Farm {
        uint256 startTime;
        uint256 lastClaimTime;
        mapping(Resource => uint256) resources;
        bool isActive;
    }
    
    mapping(uint256 => Farm) public farms;
    mapping(address => uint256) public lastAttackTime;
    
    event FarmStarted(uint256 indexed tokenId, uint256 startTime);
    event ResourcesClaimed(uint256 indexed tokenId, Resource resource, uint256 amount);
    event ResourcesStolen(uint256 indexed tokenId, address indexed attacker, Resource resource, uint256 amount);
    
    constructor(address _inpinityNFT) Ownable(msg.sender) {
        inpinityNFT = InpinityNFT(_inpinityNFT);
    }
    
    // Farming starten
    function startFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(!farms[tokenId].isActive, "Farmt bereits");
        
        farms[tokenId].startTime = block.timestamp;
        farms[tokenId].lastClaimTime = block.timestamp;
        farms[tokenId].isActive = true;
        
        emit FarmStarted(tokenId, block.timestamp);
    }
    
    // Tägliche Produktion basierend auf Rarität
    function getDailyProduction(uint256 tokenId) public view returns (uint256[10] memory) {
        InpinityNFT.Rarity rarity = inpinityNFT.calculateRarity(tokenId);
        uint256[10] memory production;
        
        if (rarity == InpinityNFT.Rarity.BRONZE) {
            production[uint(Resource.OIL)] = 10;
            production[uint(Resource.LEMONS)] = 5;
            production[uint(Resource.IRON)] = 3;
        }
        else if (rarity == InpinityNFT.Rarity.SILVER) {
            production[uint(Resource.OIL)] = 20;
            production[uint(Resource.LEMONS)] = 10;
            production[uint(Resource.IRON)] = 6;
            production[uint(Resource.GOLD)] = 1;
        }
        else if (rarity == InpinityNFT.Rarity.GOLD) {
            production[uint(Resource.OIL)] = 30;
            production[uint(Resource.LEMONS)] = 15;
            production[uint(Resource.IRON)] = 9;
            production[uint(Resource.GOLD)] = 2;
            production[uint(Resource.PLATINUM)] = 1;
        }
        else if (rarity == InpinityNFT.Rarity.PLATINUM) {
            production[uint(Resource.OIL)] = 40;
            production[uint(Resource.LEMONS)] = 20;
            production[uint(Resource.IRON)] = 12;
            production[uint(Resource.GOLD)] = 3;
            production[uint(Resource.PLATINUM)] = 2;
            production[uint(Resource.CRYSTAL)] = 1;
        }
        else if (rarity == InpinityNFT.Rarity.DIAMOND) {
            production[uint(Resource.OIL)] = 60;
            production[uint(Resource.LEMONS)] = 30;
            production[uint(Resource.IRON)] = 18;
            production[uint(Resource.GOLD)] = 5;
            production[uint(Resource.PLATINUM)] = 3;
            production[uint(Resource.CRYSTAL)] = 2;
            production[uint(Resource.MYSTERIUM)] = 1;
            
            // Spitze der Pyramide bekommt AETHER
            (uint256 row, ) = inpinityNFT.getBlockPosition(tokenId);
            if (row == 0) {
                production[uint(Resource.AETHER)] = 1;
            }
        }
        
        return production;
    }
    
    // Ressourcen ernten
    function claimResources(uint256 tokenId) public {  // Changed from external to public
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(farms[tokenId].isActive, "Farm nicht aktiv");
        
        uint256 timePassed = block.timestamp - farms[tokenId].lastClaimTime;
        uint256 daysPassed = timePassed / 1 days;
        
        if (daysPassed > 0) {
            uint256[10] memory dailyProd = getDailyProduction(tokenId);
            
            for (uint i = 0; i < 10; i++) {
                if (dailyProd[i] > 0) {
                    uint256 amount = dailyProd[i] * daysPassed;
                    farms[tokenId].resources[Resource(i)] += amount;
                    emit ResourcesClaimed(tokenId, Resource(i), amount);
                }
            }
            
            farms[tokenId].lastClaimTime = block.timestamp;
        }
    }
    
    // Ressourcen für Angriffe freigeben (wird von Pirates aufgerufen)
    function stealResources(uint256 tokenId, address attacker, Resource resource, uint256 maxAmount) external returns (uint256) {
        require(farms[tokenId].isActive, "Farm nicht aktiv");
        
        uint256 available = farms[tokenId].resources[resource];
        uint256 stolen = maxAmount < available ? maxAmount : available;
        
        if (stolen > 0) {
            farms[tokenId].resources[resource] -= stolen;
            emit ResourcesStolen(tokenId, attacker, resource, stolen);
        }
        
        return stolen;
    }
    
    // Farming beenden
    function stopFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        
        this.claimResources(tokenId); // Letzte Ernte
        farms[tokenId].isActive = false;
    }
}