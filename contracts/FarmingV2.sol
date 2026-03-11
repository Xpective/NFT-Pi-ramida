// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./InpinityNFT.sol";
import "./ResourceToken.sol";

contract FarmingV2 is Ownable {
    InpinityNFT public inpinityNFT;
    ResourceToken public resourceToken;
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);

    enum Resource {
        OIL, LEMONS, IRON, GOLD, PLATINUM, COPPER, CRYSTAL, OBSIDIAN, MYSTERIUM, AETHER
    }

    struct Farm {
        uint256 startTime;
        uint256 lastClaimTime;
        bool isActive;
    }

    mapping(uint256 => Farm) public farms;
    mapping(address => uint256) public lastAttackTime;

    event FarmStarted(uint256 indexed tokenId, uint256 startTime);
    event ResourcesClaimed(uint256 indexed tokenId, Resource resource, uint256 amount);
    event ResourcesStolen(uint256 indexed tokenId, address indexed attacker, Resource resource, uint256 amount);

    constructor(address _inpinityNFT, address _resourceToken) Ownable(msg.sender) {
        inpinityNFT = InpinityNFT(_inpinityNFT);
        resourceToken = ResourceToken(_resourceToken);
    }

    function startFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(!farms[tokenId].isActive, "Farmt bereits");

        farms[tokenId] = Farm({
            startTime: block.timestamp,
            lastClaimTime: block.timestamp,
            isActive: true
        });

        emit FarmStarted(tokenId, block.timestamp);
    }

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

            (uint256 row, ) = inpinityNFT.getBlockPosition(tokenId);
            if (row == 0) {
                production[uint(Resource.AETHER)] = 1;
            }
        }
        // COPPER (5) und OBSIDIAN (7) bleiben 0
        return production;
    }

    // 🌾 Ressourcen ernten (muss VOR stopFarming stehen)
    function claimResources(uint256 tokenId) public {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(farms[tokenId].isActive, "Farm nicht aktiv");

        uint256 timePassed = block.timestamp - farms[tokenId].lastClaimTime;
        uint256 daysPassed = timePassed / 1 days;

        if (daysPassed > 0) {
            uint256[10] memory dailyProd = getDailyProduction(tokenId);
            uint256[] memory ids = new uint256[](10);
            uint256[] memory amounts = new uint256[](10);
            uint256 count;

            for (uint i = 0; i < 10; i++) {
                if (dailyProd[i] > 0) {
                    uint256 amount = dailyProd[i] * daysPassed;
                    ids[count] = i;
                    amounts[count] = amount;
                    count++;
                }
            }

            if (count > 0) {
                uint256[] memory shortIds = new uint256[](count);
                uint256[] memory shortAmounts = new uint256[](count);
                for (uint j = 0; j < count; j++) {
                    shortIds[j] = ids[j];
                    shortAmounts[j] = amounts[j];
                }
                resourceToken.mintBatch(msg.sender, shortIds, shortAmounts);
            }

            farms[tokenId].lastClaimTime = block.timestamp;
        }
    }

    // 🎁 Spezial-Mint für Kupfer & Obsidian (nur Owner)
    function mintSpecialResource(address to, uint256 resourceId, uint256 amount) external onlyOwner {
        require(resourceId == uint(Resource.COPPER) || resourceId == uint(Resource.OBSIDIAN), "Nur Kupfer oder Obsidian");
        resourceToken.mint(to, resourceId, amount);
    }

    // 🏴‍☠️ Diebstahl (wird von Pirates aufgerufen)
    function stealResources(uint256 tokenId, address attacker, Resource resource, uint256 maxPercent) external returns (uint256) {
        require(msg.sender == address(this) || msg.sender == address(0xdead), "Nur erlaubte Contracts");

        uint256 available = resourceToken.balanceOf(address(this), uint(resource));
        uint256 maxAmount = (available * maxPercent) / 100;
        uint256 stolen = maxAmount < available ? maxAmount : available;

        if (stolen > 0) {
            resourceToken.burn(address(this), uint(resource), stolen);
            resourceToken.mint(attacker, uint(resource), stolen);
            emit ResourcesStolen(tokenId, attacker, resource, stolen);
        }
        return stolen;
    }

    // ⏹️ Farming beenden
    function stopFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        claimResources(tokenId);
        farms[tokenId].isActive = false;
    }
}