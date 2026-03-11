// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

import "./interfaces/IInpinityNFTV5Compat.sol";
import "./interfaces/IResourceTokenV5Compat.sol";
import "./interfaces/IPartnershipRead.sol";
import "./interfaces/IFarmingV5PiratesCompat.sol";
import "./interfaces/IFarmingV6PiratesCompat.sol";
import "./interfaces/IInpiTokenV6Compat.sol";
import "./interfaces/IV5Types.sol";
import "./interfaces/IV6Types.sol";

contract FarmingV6 is
    AccessControl,
    ReentrancyGuard,
    Pausable,
    IFarmingV5PiratesCompat,
    IFarmingV6PiratesCompat
{
    bytes32 public constant PIRATES_ROLE = keccak256("PIRATES_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    uint256 public constant BASE_BPS = 10000;
    uint256 public constant BOOST_BPS = 12500; // 1.25x

    uint256 public constant CLAIM_COOLDOWN = 1 days;
    uint256 public constant MAX_ACTIVE_FARM_DURATION = 7 days;

    // 100 - 1000 INPI (1 bis 10 Tage)
    uint256 public constant BOOST_PRICE_PER_DAY = 100 ether;
    uint256 public constant MAX_BOOST_DAYS = 10;

    // aggressive split
    uint256 public constant TREASURY_BPS = 4000;      // 40%
    uint256 public constant INPI_POOL_BPS = 3000;     // 30%
    uint256 public constant PITRONE_POOL_BPS = 3000;  // 30%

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
    IInpiTokenV6Compat public immutable inpiToken;

    address public treasury;
    address public inpiPool;
    address public pitronePool;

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
    event FarmExpired(uint256 indexed tokenId, uint256 expiredAt);
    event ResourcesClaimed(uint256 indexed tokenId, address indexed owner, uint256[] resourceIds, uint256[] amounts);
    event BoostBought(uint256 indexed tokenId, address indexed owner, uint256 daysAmount, uint256 cost, uint256 newExpiry);
    event ResourcesStolen(uint256 indexed targetTokenId, address indexed attacker, uint8 resourceId, uint256 amount);
    event PartnershipContractUpdated(address indexed newContract);
    event TreasuryUpdated(address indexed newTreasury);
    event InpiPoolUpdated(address indexed newPool);
    event PitronePoolUpdated(address indexed newPool);
    event BoostPaymentSplit(
        uint256 indexed tokenId,
        address indexed payer,
        uint256 totalAmount,
        uint256 treasuryAmount,
        uint256 inpiPoolAmount,
        uint256 pitronePoolAmount
    );

    error TokenDoesNotExist(uint256 tokenId);
    error NotTokenOwner(uint256 tokenId, address caller);
    error TokenNotRevealed(uint256 tokenId);
    error FarmAlreadyActive(uint256 tokenId);
    error FarmNotActive(uint256 tokenId);
    error InvalidResource(uint8 resourceId);
    error NothingToClaim(uint256 tokenId);
    error InvalidDaysAmount(uint256 daysAmount);
    error InvalidTreasury(address treasuryAddr);
    error InvalidPool(address poolAddr);
    error InvalidSplitConfig();
    error UnauthorizedPiratesCaller(address caller);
    error TransferFailed();
    error NotEnoughAllowance();
    error NotEnoughBalance();

    constructor(
        address _inpinityNFT,
        address _resourceToken,
        address _inpiToken,
        address _treasury,
        address _inpiPool,
        address _pitronePool
    ) {
        require(_inpinityNFT != address(0), "NFT zero");
        require(_resourceToken != address(0), "Resource zero");
        require(_inpiToken != address(0), "INPI zero");
        require(_treasury != address(0), "Treasury zero");
        require(_inpiPool != address(0), "INPI pool zero");
        require(_pitronePool != address(0), "PITRONE pool zero");
        require(
            TREASURY_BPS + INPI_POOL_BPS + PITRONE_POOL_BPS == BASE_BPS,
            "Split invalid"
        );

        inpinityNFT = IInpinityNFTV5Compat(_inpinityNFT);
        resourceToken = IResourceTokenV5Compat(_resourceToken);
        inpiToken = IInpiTokenV6Compat(_inpiToken);

        treasury = _treasury;
        inpiPool = _inpiPool;
        pitronePool = _pitronePool;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);
    }

    /* =========================================================
                               ADMIN
       ========================================================= */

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

    function setInpiPool(address _inpiPool) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_inpiPool == address(0)) revert InvalidPool(_inpiPool);
        inpiPool = _inpiPool;
        emit InpiPoolUpdated(_inpiPool);
    }

    function setPitronePool(address _pitronePool) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_pitronePool == address(0)) revert InvalidPool(_pitronePool);
        pitronePool = _pitronePool;
        emit PitronePoolUpdated(_pitronePool);
    }

    function setPartnershipContract(address _partnershipContract) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_partnershipContract == address(0)) revert InvalidPool(_partnershipContract);
        partnershipContract = IPartnershipRead(_partnershipContract);
        emit PartnershipContractUpdated(_partnershipContract);
    }

    /* =========================================================
                           FARM STATE
       ========================================================= */

    function getFarmState(uint256 tokenId) external view returns (FarmInfo memory) {
        return farms[tokenId];
    }

    function getFarmActiveUntil(uint256 tokenId) public view returns (uint256) {
        FarmInfo memory farm = farms[tokenId];
        if (farm.startTime == 0) return 0;
        return farm.startTime + MAX_ACTIVE_FARM_DURATION;
    }

    function isFarmEffectivelyActive(uint256 tokenId) public view returns (bool) {
        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) return false;
        if (farm.startTime == 0) return false;
        return block.timestamp < farm.startTime + MAX_ACTIVE_FARM_DURATION;
    }

    function getFarmStatusCode(uint256 tokenId) public view returns (StatusCode) {
        if (!_tokenExists(tokenId)) return StatusCode.TOKEN_NOT_EXIST;
        if (!_isRevealed(tokenId)) return StatusCode.NOT_REVEALED;
        if (!isFarmEffectivelyActive(tokenId)) return StatusCode.FARM_INACTIVE;
        return StatusCode.OK;
    }

    function getFarmStatusCodeV6(uint256 tokenId) external view override returns (V6StatusCode) {
        if (!_tokenExists(tokenId)) return V6StatusCode.TOKEN_NOT_EXIST;
        if (!_isRevealed(tokenId)) return V6StatusCode.NOT_REVEALED;
        if (!isFarmEffectivelyActive(tokenId)) return V6StatusCode.FARM_INACTIVE;
        return V6StatusCode.OK;
    }

    function isFarmOwner(uint256 tokenId, address user) public view override returns (bool) {
        if (!_tokenExists(tokenId)) return false;
        return inpinityNFT.ownerOf(tokenId) == user;
    }

    /* =========================================================
                             FARM CORE
       ========================================================= */

    function startFarming(uint256 tokenId) external whenNotPaused {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);
        if (!_isRevealed(tokenId)) revert TokenNotRevealed(tokenId);

        FarmInfo storage farm = farms[tokenId];
        if (isFarmEffectivelyActive(tokenId)) revert FarmAlreadyActive(tokenId);

        if (farm.isActive && !_isFarmWithinWindow(farm)) {
            farm.isActive = false;
            farm.stopTime = _farmEndTime(farm);
            emit FarmExpired(tokenId, farm.stopTime);
        }

        uint256 nowTs = block.timestamp;

        // neuer 7-Tage-Zyklus
        farm.startTime = nowTs;
        farm.lastAccrualTime = nowTs;

        // Nur beim allerersten Start initialisieren, damit altes Pending/Claim-Fenster
        // nicht künstlich zerstört wird.
        if (farm.lastClaimTime == 0) {
            farm.lastClaimTime = nowTs;
        }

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
        if (!_isRevealed(tokenId)) revert TokenNotRevealed(tokenId);

        // pending bis max. Farm-Ende aufholen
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

        farms[tokenId].lastClaimTime = block.timestamp;
        resourceToken.mintBatch(msg.sender, ids, amounts);

        emit ResourcesClaimed(tokenId, msg.sender, ids, amounts);
    }

    function buyBoost(uint256 tokenId, uint256 daysAmount) external whenNotPaused nonReentrant {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        if (daysAmount == 0 || daysAmount > MAX_BOOST_DAYS) {
            revert InvalidDaysAmount(daysAmount);
        }

        if (treasury == address(0) || inpiPool == address(0) || pitronePool == address(0)) {
            revert InvalidSplitConfig();
        }

        FarmInfo storage farm = farms[tokenId];
        if (farm.isActive) {
            _accrue(tokenId);
        }

        uint256 cost = daysAmount * BOOST_PRICE_PER_DAY;
        _collectAndSplitInpi(msg.sender, tokenId, cost);

        uint256 currentExpiry = farm.boostExpiry;
        uint256 baseTime = currentExpiry > block.timestamp ? currentExpiry : block.timestamp;
        uint256 newExpiry = baseTime + (daysAmount * 1 days);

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
        if (!_isRevealed(tokenId)) return false;

        FarmInfo memory farm = farms[tokenId];
        if (farm.lastClaimTime == 0) return false;

        return block.timestamp >= farm.lastClaimTime + CLAIM_COOLDOWN;
    }

    function secondsUntilClaimable(uint256 tokenId) public view returns (uint256) {
        if (!_tokenExists(tokenId)) return 0;
        if (!_isRevealed(tokenId)) return 0;

        FarmInfo memory farm = farms[tokenId];
        if (farm.lastClaimTime == 0) return 0;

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

    function getAllPending(uint256 tokenId)
        public
        view
        override
        returns (uint256[10] memory)
    {
        if (!_tokenExists(tokenId)) return _zeroResources();
        if (!_isRevealed(tokenId)) return _zeroResources();
        return _getAllPendingView(tokenId);
    }

    function getClaimableResources(uint256 tokenId)
        external
        view
        returns (uint8[] memory ids, uint256[] memory amounts)
    {
        if (!isClaimMature(tokenId)) {
            ids = new uint8[](0);      // Korrigiert: new uint8[](0) statt new uint8
            amounts = new uint256[](0); // Korrigiert: new uint256[](0) statt new uint256
            return (ids, amounts);
        }

        uint256[10] memory pending = _getAllPendingView(tokenId);
        uint256 count = 0;

        for (uint8 i = 0; i < RESOURCE_COUNT; i++) {
            if (pending[i] > 0) count++;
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

    /* =========================================================
                    V5 PIRATES COMPAT (legacy)
       ========================================================= */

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

        uint256[10] memory pending = _getAllPendingView(targetTokenId);
        uint256 resourcePending = pending[resourceId];

        if (resourcePending == 0) {
            result.code = StatusCode.ZERO_LOOT;
            result.allowed = false;
            result.pendingAmount = 0;
            return result;
        }

        uint256 stealAmount = (resourcePending * percentBps) / BASE_BPS;

        if (stealAmount == 0 && resourcePending > 0) {
            stealAmount = 1;
        }

        if (stealAmount > resourcePending) {
            stealAmount = resourcePending;
        }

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
        return _stealResourcesInternal(targetTokenId, attacker, resourceId, percentBps, true);
    }

    /* =========================================================
                           V6 PIRATES API
       ========================================================= */

    function previewStealV6(
        uint256 targetTokenId,
        uint8 resourceId,
        uint256 percentBps,
        bool roundUpToMinimumOne
    ) external view override returns (PreviewResultV6 memory result) {
        if (resourceId >= RESOURCE_COUNT) {
            result.code = V6StatusCode.INVALID_RESOURCE;
            return result;
        }

        if (!_tokenExists(targetTokenId)) {
            result.code = V6StatusCode.TOKEN_NOT_EXIST;
            return result;
        }

        if (!_isRevealed(targetTokenId)) {
            result.code = V6StatusCode.NOT_REVEALED;
            return result;
        }

        uint256[10] memory pending = _getAllPendingView(targetTokenId);
        uint256 resourcePending = pending[resourceId];
        result.pendingAmount = resourcePending;

        if (resourcePending == 0) {
            result.code = V6StatusCode.ZERO_LOOT;
            result.allowed = false;
            return result;
        }

        uint256 stealAmount = (resourcePending * percentBps) / BASE_BPS;

        if (roundUpToMinimumOne && stealAmount == 0 && resourcePending > 0) {
            stealAmount = 1;
        }

        if (stealAmount > resourcePending) {
            stealAmount = resourcePending;
        }

        result.stealAmount = stealAmount;

        if (stealAmount == 0) {
            result.code = V6StatusCode.ZERO_LOOT;
            result.allowed = false;
            return result;
        }

        result.code = V6StatusCode.OK;
        result.allowed = true;
    }

    function stealResourcesV6(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percentBps,
        bool roundUpToMinimumOne
    ) external override whenNotPaused nonReentrant returns (uint256 stolen) {
        return _stealResourcesInternal(targetTokenId, attacker, resourceId, percentBps, roundUpToMinimumOne);
    }

    /* =========================================================
                           INTERNAL STEAL
       ========================================================= */

    function _stealResourcesInternal(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percentBps,
        bool roundUpToMinimumOne
    ) internal returns (uint256 stolen) {
        if (!hasRole(PIRATES_ROLE, msg.sender)) {
            revert UnauthorizedPiratesCaller(msg.sender);
        }

        if (resourceId >= RESOURCE_COUNT) revert InvalidResource(resourceId);
        if (!_tokenExists(targetTokenId)) revert TokenDoesNotExist(targetTokenId);
        if (!_isRevealed(targetTokenId)) revert TokenNotRevealed(targetTokenId);

        _accrue(targetTokenId);

        uint256 available = storedPending[targetTokenId][resourceId];
        if (available == 0) {
            return 0;
        }

        stolen = (available * percentBps) / BASE_BPS;

        if (roundUpToMinimumOne && stolen == 0 && available > 0) {
            stolen = 1;
        }

        if (stolen > available) {
            stolen = available;
        }

        if (stolen == 0) {
            return 0;
        }

        storedPending[targetTokenId][resourceId] -= stolen;
        resourceToken.mint(attacker, resourceId, stolen);

        emit ResourcesStolen(targetTokenId, attacker, resourceId, stolen);
    }

    /* =========================================================
                               ACCRUAL
       ========================================================= */

    function _accrue(uint256 tokenId) internal {
        FarmInfo storage farm = farms[tokenId];
        if (!farm.isActive) return;
        if (!_isRevealed(tokenId)) return;

        uint256 fromTime = farm.lastAccrualTime;
        uint256 toTime = _effectiveAccrualEnd(farm);

        if (fromTime == 0 || toTime <= fromTime) {
            if (farm.isActive && !_isFarmWithinWindow(farm)) {
                farm.isActive = false;
                farm.stopTime = _farmEndTime(farm);
                emit FarmExpired(tokenId, farm.stopTime);
            }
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

        if (farm.isActive && !_isFarmWithinWindow(farm)) {
            farm.isActive = false;
            farm.stopTime = _farmEndTime(farm);
            emit FarmExpired(tokenId, farm.stopTime);
        }
    }

    function _getAllPendingView(uint256 tokenId) internal view returns (uint256[10] memory result) {
        result = storedPending[tokenId];

        if (!_isRevealed(tokenId)) {
            return result;
        }

        FarmInfo memory farm = farms[tokenId];
        if (!farm.isActive) {
            return result;
        }

        uint256 fromTime = farm.lastAccrualTime;
        uint256 toTime = _effectiveAccrualEnd(farm);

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
        (uint256 row, ) = inpinityNFT.getBlockPosition(tokenId);

        // echte Produktionslogik nach deinem System
        if (rarity == 0) {
            // Bronze
            out[OIL] = 10;
            out[LEMONS] = 5;
            out[IRON] = 3;
        } else if (rarity == 1) {
            // Silver
            out[OIL] = 20;
            out[LEMONS] = 10;
            out[IRON] = 6;
            out[GOLD] = 1;
        } else if (rarity == 2) {
            // Gold
            out[OIL] = 30;
            out[LEMONS] = 15;
            out[IRON] = 9;
            out[GOLD] = 2;
            out[PLATINUM] = 1;
        } else if (rarity == 3) {
            // Platinum
            out[OIL] = 40;
            out[LEMONS] = 20;
            out[IRON] = 12;
            out[GOLD] = 3;
            out[PLATINUM] = 2;
            out[CRYSTAL] = 1;
        } else if (rarity == 4) {
            // Diamond
            out[OIL] = 60;
            out[LEMONS] = 30;
            out[IRON] = 18;
            out[GOLD] = 5;
            out[PLATINUM] = 3;
            out[CRYSTAL] = 2;
            out[MYSTERIUM] = 1;

            // Aether nur Diamond + Row 0
            if (row == 0) {
                out[AETHER] = 1;
            }
        }

        // Partnership only
        if (address(partnershipContract) != address(0)) {
            bool isPartner = false;
            try partnershipContract.isPartnerBlock(tokenId) returns (bool partner) {
                isPartner = partner;
            } catch {
                isPartner = false;
            }

            if (isPartner) {
                out[COPPER] = 1;
                out[OBSIDIAN] = 1;
            }
        }
    }

    /* =========================================================
                            PAYMENT SPLIT
       ========================================================= */

    function _collectAndSplitInpi(
        address payer,
        uint256 tokenId,
        uint256 totalAmount
    ) internal {
        if (inpiToken.balanceOf(payer) < totalAmount) revert NotEnoughBalance();
        if (inpiToken.allowance(payer, address(this)) < totalAmount) revert NotEnoughAllowance();

        uint256 treasuryAmount = (totalAmount * TREASURY_BPS) / BASE_BPS;
        uint256 inpiPoolAmount = (totalAmount * INPI_POOL_BPS) / BASE_BPS;
        uint256 pitronePoolAmount = totalAmount - treasuryAmount - inpiPoolAmount;

        bool ok = inpiToken.transferFrom(payer, address(this), totalAmount);
        if (!ok) revert TransferFailed();

        if (!_safeTransferInpi(treasury, treasuryAmount)) revert TransferFailed();
        if (!_safeTransferInpi(inpiPool, inpiPoolAmount)) revert TransferFailed();
        if (!_safeTransferInpi(pitronePool, pitronePoolAmount)) revert TransferFailed();

        emit BoostPaymentSplit(
            tokenId,
            payer,
            totalAmount,
            treasuryAmount,
            inpiPoolAmount,
            pitronePoolAmount
        );
    }

    function _safeTransferInpi(address to, uint256 amount) internal returns (bool) {
        if (amount == 0) return true;
        return inpiToken.transfer(to, amount);
    }

    /* =========================================================
                               HELPERS
       ========================================================= */

    function _farmEndTime(FarmInfo memory farm) internal pure returns (uint256) {
        if (farm.startTime == 0) return 0;
        return farm.startTime + MAX_ACTIVE_FARM_DURATION;
    }

    function _isFarmWithinWindow(FarmInfo memory farm) internal view returns (bool) {
        if (!farm.isActive) return false;
        if (farm.startTime == 0) return false;
        return block.timestamp < farm.startTime + MAX_ACTIVE_FARM_DURATION;
    }

    function _effectiveAccrualEnd(FarmInfo memory farm) internal view returns (uint256) {
        uint256 farmEnd = _farmEndTime(farm);
        if (farmEnd == 0) return 0;
        return block.timestamp < farmEnd ? block.timestamp : farmEnd;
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