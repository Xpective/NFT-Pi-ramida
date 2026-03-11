// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;


import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

import "./interfaces/IInpinityNFTV5Compat.sol";
import "./interfaces/IResourceTokenV5Compat.sol";
import "./interfaces/IPartnershipRead.sol";
import "./interfaces/IFarmingV5PiratesCompat.sol";
import "./interfaces/IV5Types.sol";

contract FarmingV5 is AccessControl, ReentrancyGuard, Pausable, IFarmingV5PiratesCompat {
    bytes32 public constant PIRATES_ROLE = keccak256("PIRATES_ROLE");
    bytes32 public constant SPECIAL_MINTER_ROLE = keccak256("SPECIAL_MINTER_ROLE");
    bytes32 public constant PARTNERSHIP_ROLE = keccak256("PARTNERSHIP_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    uint256 public constant BOOST_PRICE_PER_DAY = 1 ether; // INPI kleinste Einheit anpassen falls nötig
    uint256 public constant MAX_BOOST_DAYS = 30;
    uint256 public constant CLAIM_COOLDOWN = 1 days;

    uint256 public constant BOOST_BPS = 12500; // 1.25x
    uint256 public constant BASE_BPS = 10000;
    uint256 public constant PARTNER_COPPER_BONUS_BPS = 11000;   // +10%
    uint256 public constant PARTNER_OBSIDIAN_BONUS_BPS = 10500; // +5%
    uint256 public constant PARTNER_CRYSTAL_BONUS_BPS = 11000;  // +10%

    uint8 public constant OIL = 0;
    uint8 public constant LEMONS = 1;
    uint8 public constant IRON = 2;
    uint8 public constant GOLD = 3;
    uint8 public constant PLATINUM = 4;
    uint8 public constant COPPER = 5;
    uint8 public constant CRYSTAL = 6;
    uint8 public constant OBSIDIAN = 7;
    uint8 public constant MYSTERIUM = 8;
    uint8 public constant AETHER = 9;
    uint8 public constant RESOURCE_COUNT = 10;

    IInpinityNFTV5Compat public immutable inpinityNFT;
    IResourceTokenV5Compat public immutable resourceToken;
    address public immutable inpiToken;
    address public treasury;
    IPartnershipRead public partnershipContract;

    struct FarmInfo {
        uint256 startTime;
        uint256 lastAccrualTime;
        uint256 lastClaimTime;
        uint256 boostExpiry;
        uint256 stopTime;
        bool isActive;
    }

    mapping(uint256 => FarmInfo) internal farms;
    mapping(uint256 => uint256[10]) internal storedPending;

    event FarmStarted(uint256 indexed tokenId, address indexed owner, uint256 startTime);
    event FarmStopped(uint256 indexed tokenId, uint256 stopTime);
    event ResourcesClaimed(uint256 indexed tokenId, address indexed owner, uint256[] resourceIds, uint256[] amounts);
    event BoostBought(uint256 indexed tokenId, address indexed owner, uint256 daysAmount, uint256 cost, uint256 newExpiry);
    event ResourcesStolen(uint256 indexed targetTokenId, address indexed attacker, uint8 resourceId, uint256 amount);
    event PartnershipContractUpdated(address indexed newContract);
    event TreasuryUpdated(address indexed newTreasury);

    error TokenDoesNotExist(uint256 tokenId);
    error NotTokenOwner(uint256 tokenId, address caller);
    error TokenNotRevealed(uint256 tokenId);
    error FarmAlreadyActive(uint256 tokenId);
    error FarmNotActive(uint256 tokenId);
    error InvalidResource(uint8 resourceId);
    error NothingToClaim(uint256 tokenId);
    error InvalidDaysAmount(uint256 daysAmount);
    error InvalidTreasury(address treasury);
    error InvalidPartnership(address partnership);
    error UnauthorizedPiratesCaller(address caller);

    constructor(
        address _inpinityNFT,
        address _resourceToken,
        address _inpiToken,
        address _treasury
    ) {
        require(_inpinityNFT != address(0), "NFT zero");
        require(_resourceToken != address(0), "Resource zero");
        require(_inpiToken != address(0), "INPI zero");
        require(_treasury != address(0), "Treasury zero");

        inpinityNFT = IInpinityNFTV5Compat(_inpinityNFT);
        resourceToken = IResourceTokenV5Compat(_resourceToken);
        inpiToken = _inpiToken;
        treasury = _treasury;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);
    }

    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    function setTreasury(address _treasury) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_treasury == address(0)) revert InvalidTreasury(_treasury);
        treasury = _treasury;
        emit TreasuryUpdated(_treasury);
    }

    function setPartnershipContract(address _partnershipContract) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_partnershipContract == address(0)) revert InvalidPartnership(_partnershipContract);
        partnershipContract = IPartnershipRead(_partnershipContract);
        emit PartnershipContractUpdated(_partnershipContract);
    }

    function getFarmState(uint256 tokenId) external view returns (FarmInfo memory) {
        return farms[tokenId];
    }

    function getFarmStatusCode(uint256 tokenId) public view returns (StatusCode) {
        if (!_tokenExists(tokenId)) {
            return StatusCode.TOKEN_NOT_EXIST;
        }

        if (!_isRevealed(tokenId)) {
            return StatusCode.NOT_REVEALED;
        }

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) {
            return StatusCode.FARM_INACTIVE;
        }

        return StatusCode.OK;
    }

    function isFarmOwner(uint256 tokenId, address user) public view returns (bool) {
        if (!_tokenExists(tokenId)) return false;
        return inpinityNFT.ownerOf(tokenId) == user;
    }

    function startFarming(uint256 tokenId) external whenNotPaused {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        if (!_isRevealed(tokenId)) revert TokenNotRevealed(tokenId);

        FarmInfo storage farm = farms[tokenId];
        if (farm.isActive) revert FarmAlreadyActive(tokenId);

        uint256 nowTs = block.timestamp;

        if (farm.startTime == 0) {
            farm.startTime = nowTs;
            farm.lastClaimTime = nowTs;
        }

        farm.lastAccrualTime = nowTs;
        farm.stopTime = 0;
        farm.isActive = true;

        emit FarmStarted(tokenId, msg.sender, nowTs);
    }

    function stopFarming(uint256 tokenId) external whenNotPaused {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        FarmInfo storage farm = farms[tokenId];
        if (!farm.isActive) revert FarmNotActive(tokenId);

        _accrue(tokenId);

        farm.isActive = false;
        farm.stopTime = block.timestamp;

        emit FarmStopped(tokenId, block.timestamp);
    }

    function claimResources(uint256 tokenId) external whenNotPaused nonReentrant {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        FarmInfo storage farm = farms[tokenId];
        if (!farm.isActive) revert FarmNotActive(tokenId);

        _accrue(tokenId);

        PreviewResult memory preview = previewClaim(tokenId);
        if (!preview.allowed) revert NothingToClaim(tokenId);

        uint256[] memory idsTemp = new uint256[](RESOURCE_COUNT);
        uint256[] memory amountsTemp = new uint256[](RESOURCE_COUNT);
        uint256 count = 0;

        uint256[10] storage pending = storedPending[tokenId];
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            uint256 amount = pending[i];
            if (amount > 0) {
                idsTemp[count] = i;
                amountsTemp[count] = amount;
                pending[i] = 0;
                count++;
            }
        }

        if (count == 0) revert NothingToClaim(tokenId);

        uint256[] memory ids = new uint256[](count);
        uint256[] memory amounts = new uint256[](count);

        for (uint256 i = 0; i < count; i++) {
            ids[i] = idsTemp[i];
            amounts[i] = amountsTemp[i];
        }

        farm.lastClaimTime = block.timestamp;
        resourceToken.mintBatch(msg.sender, ids, amounts);

        emit ResourcesClaimed(tokenId, msg.sender, ids, amounts);
    }

    function buyBoost(uint256 tokenId, uint256 daysAmount) external whenNotPaused {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        if (daysAmount == 0 || daysAmount > MAX_BOOST_DAYS) {
            revert InvalidDaysAmount(daysAmount);
        }

        FarmInfo storage farm = farms[tokenId];
        if (farm.isActive) {
            _accrue(tokenId);
        }

        uint256 currentExpiry = farm.boostExpiry;
        uint256 baseTime = currentExpiry > block.timestamp ? currentExpiry : block.timestamp;
        uint256 newExpiry = baseTime + (daysAmount * 1 days);
        uint256 cost = daysAmount * BOOST_PRICE_PER_DAY;

        // Hier später echten INPI transferFrom einbauen.
        // Für die Grundversion lassen wir nur das Event + State stehen.

        farm.boostExpiry = newExpiry;

        emit BoostBought(tokenId, msg.sender, daysAmount, cost, newExpiry);
    }

    function getBoostMultiplier(uint256 tokenId) public view returns (uint256) {
        FarmInfo memory farm = farms[tokenId];
        if (farm.boostExpiry >= block.timestamp) {
            return BOOST_BPS;
        }
        return BASE_BPS;
    }

    function hasBoost(uint256 tokenId) external view returns (bool) {
        return farms[tokenId].boostExpiry >= block.timestamp;
    }

    function isClaimMature(uint256 tokenId) public view returns (bool) {
        if (!_tokenExists(tokenId)) return false;

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) return false;
        if (!_isRevealed(tokenId)) return false;

        return block.timestamp >= farm.lastClaimTime + CLAIM_COOLDOWN;
    }

    function secondsUntilClaimable(uint256 tokenId) public view returns (uint256) {
        if (!_tokenExists(tokenId)) return 0;

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) return 0;

        uint256 readyAt = farm.lastClaimTime + CLAIM_COOLDOWN;
        if (block.timestamp >= readyAt) return 0;
        return readyAt - block.timestamp;
    }

    function getPending(uint256 tokenId, uint8 resourceId) public view returns (uint256) {
        if (resourceId >= RESOURCE_COUNT) return 0;
        if (!_tokenExists(tokenId)) return 0;
        if (!_isRevealed(tokenId)) return 0;

        uint256[10] memory allPending = _getAllPendingView(tokenId);
        return allPending[resourceId];
    }

    function getAllPending(uint256 tokenId) public view returns (uint256[10] memory) {
        if (!_tokenExists(tokenId)) {
            return _zeroResources();
        }
        if (!_isRevealed(tokenId)) {
            return _zeroResources();
        }

        return _getAllPendingView(tokenId);
    }

    function getClaimableResources(uint256 tokenId)
        external
        view
        returns (uint8[] memory ids, uint256[] memory amounts)
    {
        if (!isClaimMature(tokenId)) {
            ids = new uint8[](0);
            amounts = new uint256[](0);
            return (ids, amounts);
        }

        uint256[10] memory pending = _getAllPendingView(tokenId);
        uint256 count = 0;

        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            if (pending[i] > 0) {
                count++;
            }
        }

        ids = new uint8[](count);
        amounts = new uint256[](count);

        uint256 index = 0;
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            if (pending[i] > 0) {
                ids[index] = i;
                amounts[index] = pending[i];
                index++;
            }
        }
    }

    function previewClaim(uint256 tokenId) public view returns (PreviewResult memory result) {
        if (!_tokenExists(tokenId)) {
            result.code = StatusCode.TOKEN_NOT_EXIST;
            return result;
        }

        if (!_isRevealed(tokenId)) {
            result.code = StatusCode.NOT_REVEALED;
            return result;
        }

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) {
            result.code = StatusCode.FARM_INACTIVE;
            return result;
        }

        uint256[10] memory pending = _getAllPendingView(tokenId);
        uint256 totalPending = 0;
        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            totalPending += pending[i];
        }

        result.pendingAmount = totalPending;
        result.secondsRemaining = secondsUntilClaimable(tokenId);

        if (totalPending == 0) {
            result.code = StatusCode.NOTHING_TO_CLAIM;
            result.allowed = false;
            return result;
        }

        if (result.secondsRemaining > 0) {
            result.code = StatusCode.FARM_NOT_MATURE;
            result.allowed = false;
            return result;
        }

        result.code = StatusCode.OK;
        result.allowed = true;
    }

    function previewSteal(
        uint256 targetTokenId,
        uint8 resourceId,
        uint256 percentBps
    ) external view override returns (PreviewResult memory result) {
        if (resourceId >= RESOURCE_COUNT) {
            result.code = StatusCode.INVALID_RESOURCE;
            return result;
        }

        if (!_tokenExists(targetTokenId)) {
            result.code = StatusCode.TOKEN_NOT_EXIST;
            return result;
        }

        if (!_isRevealed(targetTokenId)) {
            result.code = StatusCode.NOT_REVEALED;
            return result;
        }

        FarmInfo memory farm = farms[targetTokenId];
        if (!farm.isActive) {
            result.code = StatusCode.FARM_INACTIVE;
            return result;
        }

        uint256[10] memory pending = _getAllPendingView(targetTokenId);
        uint256 resourcePending = pending[resourceId];

        result.pendingAmount = resourcePending;

        if (resourcePending == 0) {
            result.code = StatusCode.ZERO_LOOT;
            result.allowed = false;
            return result;
        }

        uint256 stealAmount = (resourcePending * percentBps) / BASE_BPS;
        result.pendingAmount = stealAmount;

        if (stealAmount == 0) {
            result.code = StatusCode.ZERO_LOOT;
            result.allowed = false;
            return result;
        }

        result.code = StatusCode.OK;
        result.allowed = true;
    }

    function stealResources(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percentBps
    ) external override whenNotPaused nonReentrant returns (uint256 stolen) {
        if (!hasRole(PIRATES_ROLE, msg.sender)) {
            revert UnauthorizedPiratesCaller(msg.sender);
        }

        if (resourceId >= RESOURCE_COUNT) revert InvalidResource(resourceId);
        if (!_tokenExists(targetTokenId)) revert TokenDoesNotExist(targetTokenId);

        FarmInfo storage farm = farms[targetTokenId];
        if (!farm.isActive) {
            return 0;
        }

        _accrue(targetTokenId);

        uint256 available = storedPending[targetTokenId][resourceId];
        if (available == 0) {
            return 0;
        }

        stolen = (available * percentBps) / BASE_BPS;
        if (stolen == 0) {
            return 0;
        }
        if (stolen > available) {
            stolen = available;
        }

        storedPending[targetTokenId][resourceId] -= stolen;
        resourceToken.mint(attacker, resourceId, stolen);

        emit ResourcesStolen(targetTokenId, attacker, resourceId, stolen);
    }

    function _accrue(uint256 tokenId) internal {
        FarmInfo storage farm = farms[tokenId];
        if (!farm.isActive) return;
        if (!_isRevealed(tokenId)) return;

        uint256 fromTime = farm.lastAccrualTime;
        uint256 toTime = block.timestamp;

        if (fromTime == 0 || toTime <= fromTime) {
            return;
        }

        uint256 elapsed = toTime - fromTime;
        uint256[10] memory daily = _getDailyProduction(tokenId);
        uint256 multiplierBps = getBoostMultiplier(tokenId);

        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            uint256 baseAmount = (daily[i] * elapsed) / 1 days;
            if (baseAmount == 0) continue;

            uint256 boosted = (baseAmount * multiplierBps) / BASE_BPS;
            storedPending[tokenId][i] += boosted;
        }

        farm.lastAccrualTime = toTime;
    }

    function _getAllPendingView(uint256 tokenId) internal view returns (uint256[10] memory result) {
        result = storedPending[tokenId];

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive || !_isRevealed(tokenId)) {
            return result;
        }

        uint256 fromTime = farm.lastAccrualTime;
        uint256 toTime = block.timestamp;

        if (fromTime == 0 || toTime <= fromTime) {
            return result;
        }

        uint256 elapsed = toTime - fromTime;
        uint256[10] memory daily = _getDailyProduction(tokenId);
        uint256 multiplierBps = getBoostMultiplier(tokenId);

        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            uint256 baseAmount = (daily[i] * elapsed) / 1 days;
            if (baseAmount == 0) continue;

            uint256 boosted = (baseAmount * multiplierBps) / BASE_BPS;
            result[i] += boosted;
        }
    }

    function _getDailyProduction(uint256 tokenId) internal view returns (uint256[10] memory out) {
        uint8 rarity = inpinityNFT.calculateRarity(tokenId);

        // Basis-Matrix nach Rarity
        // Annahme:
        // 0 Common
        // 1 Uncommon
        // 2 Rare
        // 3 Epic
        // 4 Legendary
        // 5 höchste Klasse / Diamond / Mythic
        if (rarity == 0) {
            out[OIL] = 12;
            out[LEMONS] = 8;
            out[IRON] = 5;
            out[COPPER] = 1;
        } else if (rarity == 1) {
            out[OIL] = 14;
            out[LEMONS] = 10;
            out[IRON] = 7;
            out[GOLD] = 1;
            out[COPPER] = 2;
        } else if (rarity == 2) {
            out[OIL] = 16;
            out[LEMONS] = 12;
            out[IRON] = 9;
            out[GOLD] = 2;
            out[PLATINUM] = 1;
            out[COPPER] = 3;
            out[CRYSTAL] = 1;
        } else if (rarity == 3) {
            out[OIL] = 18;
            out[LEMONS] = 14;
            out[IRON] = 11;
            out[GOLD] = 3;
            out[PLATINUM] = 2;
            out[COPPER] = 4;
            out[CRYSTAL] = 2;
            out[MYSTERIUM] = 1;
        } else if (rarity == 4) {
            out[OIL] = 20;
            out[LEMONS] = 15;
            out[IRON] = 12;
            out[GOLD] = 5;
            out[PLATINUM] = 3;
            out[COPPER] = 5;
            out[CRYSTAL] = 3;
            out[OBSIDIAN] = 1;
            out[MYSTERIUM] = 1;
            out[AETHER] = 1;
        } else {
            out[OIL] = 22;
            out[LEMONS] = 16;
            out[IRON] = 14;
            out[GOLD] = 7;
            out[PLATINUM] = 5;
            out[COPPER] = 6;
            out[CRYSTAL] = 5;
            out[OBSIDIAN] = 2;
            out[MYSTERIUM] = 2;
            out[AETHER] = 2;
        }

        // Partnerbonus optional anwenden
        if (address(partnershipContract) != address(0)) {
            bool isPartner = false;
            try partnershipContract.isPartnerBlock(tokenId) returns (bool partner) {
                isPartner = partner;
            } catch {
                isPartner = false;
            }

            if (isPartner) {
                out[COPPER] = (out[COPPER] * PARTNER_COPPER_BONUS_BPS) / BASE_BPS;
                out[CRYSTAL] = (out[CRYSTAL] * PARTNER_CRYSTAL_BONUS_BPS) / BASE_BPS;
                out[OBSIDIAN] = (out[OBSIDIAN] * PARTNER_OBSIDIAN_BONUS_BPS) / BASE_BPS;
            }
        }
    }

    function _requireTokenOwner(uint256 tokenId, address caller) internal view {
        address owner = inpinityNFT.ownerOf(tokenId);
        if (owner != caller) {
            revert NotTokenOwner(tokenId, caller);
        }
    }

    function _tokenExists(uint256 tokenId) internal view returns (bool) {
        try inpinityNFT.ownerOf(tokenId) returns (address owner) {
            return owner != address(0);
        } catch {
            return false;
        }
    }

    function _isRevealed(uint256 tokenId) internal view returns (bool) {
        try inpinityNFT.blockData(tokenId) returns (
            uint8,
            uint8,
            uint256,
            uint256,
            bool revealed,
            uint256
        ) {
            return revealed;
        } catch {
            return false;
        }
    }

    function _zeroResources() internal pure returns (uint256[10] memory empty) {
        return empty;
    }
}