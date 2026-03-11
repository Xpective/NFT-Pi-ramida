// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC1155/IERC1155.sol";
import "@openzeppelin/contracts/token/ERC1155/utils/ERC1155Holder.sol";

interface IInpinityNFT {
    function ownerOf(uint256 tokenId) external view returns (address);
    function getDailyProduction(uint256 tokenId) external view returns (uint256[10] memory);
}

interface IResourceToken is IERC1155 {
    function mint(address to, uint256 id, uint256 amount) external;
    function mintBatch(address to, uint256[] memory ids, uint256[] memory amounts) external;
    function hasRole(bytes32 role, address account) external view returns (bool);
}

contract FarmingV4 is Ownable, ERC1155Holder {
    // ============ CONSTANTS ============
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    uint256 public constant BOOST_PRICE_PER_DAY = 100 * 10**18;  // 100 INPI pro Tag
    uint256 public constant MAX_BOOST_DAYS = 7;                  // Maximal 7 Tage
    uint256 public constant RESOURCE_COUNT = 10;                  // 10 Ressourcen (0-9)
    
    // Spezielle Ressourcen IDs (nur durch Partnership)
    uint256 public constant PARTNERSHIP_RESOURCE_5 = 5;
    uint256 public constant PARTNERSHIP_RESOURCE_7 = 7;

    // ============ STATE VARIABLES ============
    
    IInpinityNFT public immutable inpinityNFT;
    IResourceToken public immutable resourceToken;
    IERC20 public immutable INPI;
    address public immutable treasury;
    
    address public piratesContract;
    address public partnershipContract;
    
    // Farm-Struktur pro NFT
    struct FarmInfo {
        uint256 startTime;          // Wann wurde gestartet?
        uint256 lastAccrualTime;    // Letzte Akkumulation
        uint256 boostExpiry;         // Bis wann ist Boost aktiv? (0 = kein Boost)
        bool isActive;               // Farmt gerade?
    }
    
    mapping(uint256 => FarmInfo) public farms;
    mapping(uint256 => uint256[10]) public pending;        // pending[tokenId][resourceId]
    
    // ============ EVENTS ============
    
    event FarmStarted(uint256 indexed tokenId, address indexed owner, uint256 startTime);
    event FarmStopped(uint256 indexed tokenId, uint256 stopTime);
    event ResourcesClaimed(uint256 indexed tokenId, uint256[] resourceIds, uint256[] amounts);
    event BoostBought(uint256 indexed tokenId, address indexed owner, uint256 daysAmount, uint256 cost, uint256 newExpiry);
    event PiratesContractUpdated(address indexed newContract);
    event PartnershipContractUpdated(address indexed newContract);
    event ResourcesStolen(uint256 indexed targetTokenId, address indexed attacker, uint8 resourceId, uint256 amount);

    // ============ MODIFIERS ============
    
    modifier onlyNFTOwner(uint256 tokenId) {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Not NFT owner");
        _;
    }
    
    modifier onlyPirates() {
        require(msg.sender == piratesContract, "Only Pirates contract");
        _;
    }
    
    modifier onlyPartnership() {
        require(msg.sender == partnershipContract, "Only Partnership contract");
        _;
    }
    
    modifier onlyActiveFarm(uint256 tokenId) {
        require(farms[tokenId].isActive, "Farm not active");
        _;
    }

    // ============ CONSTRUCTOR ============
    
    constructor(
        address _inpinityNFT,
        address _resourceToken,
        address _INPI,
        address _treasury
    ) Ownable(msg.sender) {
        require(_inpinityNFT != address(0), "Invalid NFT address");
        require(_resourceToken != address(0), "Invalid ResourceToken address");
        require(_INPI != address(0), "Invalid INPI address");
        require(_treasury != address(0), "Invalid treasury address");
        
        inpinityNFT = IInpinityNFT(_inpinityNFT);
        resourceToken = IResourceToken(_resourceToken);
        INPI = IERC20(_INPI);
        treasury = _treasury;
    }

    // ============ INTERNAL FUNCTIONS ============
    
    function _accrue(uint256 tokenId) internal {
        FarmInfo storage farm = farms[tokenId];
        if (!farm.isActive) return;
        
        uint256 timePassed = block.timestamp - farm.lastAccrualTime;
        if (timePassed == 0) return;
        
        uint256[10] memory dailyProduction = inpinityNFT.getDailyProduction(tokenId);
        uint256 multiplier = _getBoostMultiplier(farm.boostExpiry);
        
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            if (dailyProduction[i] > 0) {
                uint256 accrued = (dailyProduction[i] * timePassed * multiplier) / (1 days * 10000);
                pending[tokenId][i] += accrued;
            }
        }
        
        farm.lastAccrualTime = block.timestamp;
    }
    
    function _getBoostMultiplier(uint256 boostExpiry) internal view returns (uint256) {
        if (boostExpiry <= block.timestamp) return 10000; // 1x = 10000 Bips
        
        uint256 boostEndsIn = boostExpiry - block.timestamp;
        if (boostEndsIn >= 7 days) return 20000; // 2x nach 7 Tagen
        
        // Linearer Anstieg: 10000 + (boostEndsIn * 10000) / (7 days)
        return 10000 + (boostEndsIn * 10000) / 7 days;
    }
    
    function _checkPartnershipMint(uint8 resourceId) internal view {
        if (resourceId == PARTNERSHIP_RESOURCE_5 || resourceId == PARTNERSHIP_RESOURCE_7) {
            require(msg.sender == partnershipContract, "Only Partnership can mint these resources");
        }
    }

    // ============ VIEW FUNCTIONS ============
    // WICHTIG: Diese Funktionen müssen VOR den State-changing Funktionen kommen,
    // die sie aufrufen, oder zumindest vorher deklariert sein.
    
    function getAllPending(uint256 tokenId) public view returns (uint256[10] memory) {
        uint256[10] memory result;
        
        // Kopiere aktuell gespeicherte pending Werte
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            result[i] = pending[tokenId][i];
        }
        
        // Wenn Farm aktiv, berechne zusätzliche Akkumulation
        FarmInfo storage farm = farms[tokenId];
        if (farm.isActive) {
            uint256 timePassed = block.timestamp - farm.lastAccrualTime;
            if (timePassed > 0) {
                uint256[10] memory dailyProduction = inpinityNFT.getDailyProduction(tokenId);
                uint256 multiplier = _getBoostMultiplier(farm.boostExpiry);
                
                for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
                    if (dailyProduction[i] > 0) {
                        result[i] += (dailyProduction[i] * timePassed * multiplier) / (1 days * 10000);
                    }
                }
            }
        }
        
        return result;
    }
    
    function getBoostMultiplier(uint256 tokenId) external view returns (uint256) {
        return _getBoostMultiplier(farms[tokenId].boostExpiry);
    }
    
    function getDailyProduction(uint256 tokenId) external view returns (uint256[10] memory) {
        return inpinityNFT.getDailyProduction(tokenId);
    }
    
    function getFarmInfo(uint256 tokenId) external view returns (FarmInfo memory) {
        return farms[tokenId];
    }
    
    function getPending(uint256 tokenId, uint8 resourceId) external view returns (uint256) {
        uint256[10] memory allPending = getAllPending(tokenId);
        return allPending[resourceId];
    }

    // ============ FARMING FUNCTIONS ============
    
    function startFarming(uint256 tokenId) external onlyNFTOwner(tokenId) {
        require(!farms[tokenId].isActive, "Already farming");
        
        farms[tokenId] = FarmInfo({
            startTime: block.timestamp,
            lastAccrualTime: block.timestamp,
            boostExpiry: 0,
            isActive: true
        });
        
        emit FarmStarted(tokenId, msg.sender, block.timestamp);
    }
    
    function stopFarming(uint256 tokenId) external onlyNFTOwner(tokenId) onlyActiveFarm(tokenId) {
        _accrue(tokenId);
        farms[tokenId].isActive = false;
        
        emit FarmStopped(tokenId, block.timestamp);
    }
    
    function claimResources(uint256 tokenId) external onlyNFTOwner(tokenId) onlyActiveFarm(tokenId) {
        _accrue(tokenId);
        
        uint256[] memory ids = new uint256[](RESOURCE_COUNT);
        uint256[] memory amounts = new uint256[](RESOURCE_COUNT);
        uint256 nonZeroCount = 0;
        
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            if (pending[tokenId][i] > 0) {
                ids[nonZeroCount] = i;
                amounts[nonZeroCount] = pending[tokenId][i];
                nonZeroCount++;
            }
        }
        
        if (nonZeroCount > 0) {
            // Array auf tatsächliche Länge kürzen
            uint256[] memory actualIds = new uint256[](nonZeroCount);
            uint256[] memory actualAmounts = new uint256[](nonZeroCount);
            
            for (uint8 i = 0; i < nonZeroCount; i++) {
                actualIds[i] = ids[i];
                actualAmounts[i] = amounts[i];
                pending[tokenId][actualIds[i]] = 0; // Korrektur: pending zurücksetzen
            }
            
            resourceToken.mintBatch(msg.sender, actualIds, actualAmounts);
            emit ResourcesClaimed(tokenId, actualIds, actualAmounts);
        }
    }
    
    function buyBoost(uint256 tokenId, uint256 daysAmount) external onlyNFTOwner(tokenId) {
        require(daysAmount > 0 && daysAmount <= MAX_BOOST_DAYS, "Invalid days amount");
        
        uint256 cost = daysAmount * BOOST_PRICE_PER_DAY;
        require(INPI.transferFrom(msg.sender, treasury, cost), "INPI transfer failed");
        
        FarmInfo storage farm = farms[tokenId];
        uint256 newExpiry;
        
        if (farm.boostExpiry <= block.timestamp) {
            newExpiry = block.timestamp + daysAmount * 1 days;
        } else {
            newExpiry = farm.boostExpiry + daysAmount * 1 days;
        }
        
        farm.boostExpiry = newExpiry;
        
        emit BoostBought(tokenId, msg.sender, daysAmount, cost, newExpiry);
    }
    
    // ============ PIRATES INTEGRATION ============
    
    function stealResources(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percent
    ) external onlyPirates returns (uint256 stolen) {
        require(resourceId < RESOURCE_COUNT, "Invalid resource");
        require(percent <= 10000, "Percent too high"); // Max 100%
        
        _accrue(targetTokenId);
        
        uint256 available = pending[targetTokenId][resourceId];
        stolen = (available * percent) / 10000;
        
        if (stolen > 0) {
            pending[targetTokenId][resourceId] -= stolen;
            resourceToken.mint(attacker, resourceId, stolen);
            
            emit ResourcesStolen(targetTokenId, attacker, resourceId, stolen);
        }
        
        return stolen;
    }
    
    // ============ PARTNERSHIP FUNCTIONS ============
    
    function mintSpecialResource(
        address to,
        uint8 resourceId,
        uint256 amount
    ) external onlyPartnership {
        _checkPartnershipMint(resourceId);
        resourceToken.mint(to, resourceId, amount);
    }
    
    function mintBatchSpecialResources(
        address to,
        uint8[] calldata resourceIds,
        uint256[] calldata amounts
    ) external onlyPartnership {
        require(resourceIds.length == amounts.length, "Array length mismatch");
        
        uint256[] memory ids = new uint256[](resourceIds.length);
        for (uint256 i = 0; i < resourceIds.length; i++) {
            _checkPartnershipMint(resourceIds[i]);
            ids[i] = resourceIds[i];
        }
        
        resourceToken.mintBatch(to, ids, amounts);
    }
    
    // ============ ADMIN FUNCTIONS ============
    
    function setPiratesContract(address _piratesContract) external onlyOwner {
        require(_piratesContract != address(0), "Invalid address");
        piratesContract = _piratesContract;
        emit PiratesContractUpdated(_piratesContract);
    }
    
    function setPartnershipContract(address _partnershipContract) external onlyOwner {
        require(_partnershipContract != address(0), "Invalid address");
        partnershipContract = _partnershipContract;
        emit PartnershipContractUpdated(_partnershipContract);
    }
    
    // ============ REQUIRED OVERRIDES ============
    
    function supportsInterface(bytes4 interfaceId) public view virtual override(ERC1155Holder) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}