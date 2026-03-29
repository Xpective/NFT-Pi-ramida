// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import "./interfaces/IInpinityNFTMercenaryV3.sol";
import "./interfaces/IResourceTokenMercenaryV3.sol";
import "./interfaces/IERC20Minimal.sol";

contract MercenaryV4 is Ownable, ReentrancyGuard {
    // =========================================================
    // ADDRESSES / EXTERNALS
    // =========================================================
    IInpinityNFTMercenaryV3 public immutable inpinityNFT;
    IResourceTokenMercenaryV3 public immutable resourceToken;
    IERC20Minimal public immutable inpiToken;

    address public treasury;
    address public piratesContract;

    // =========================================================
    // RESOURCE IDS (fixed from current ResourceToken setup)
    // =========================================================
    uint256 public constant OIL = 0;
    uint256 public constant LEMONS = 1;
    uint256 public constant IRON = 2;
    uint256 public constant GOLD = 3;
    uint256 public constant PLATINUM = 4;
    uint256 public constant COPPER = 5;
    uint256 public constant CRYSTAL = 6;
    uint256 public constant OBSIDIAN = 7;
    uint256 public constant MYSTERIUM = 8;
    uint256 public constant AETHER = 9;

    // =========================================================
    // CONFIG
    // =========================================================
    uint256 public constant MAX_SLOTS = 3;
    uint256 public constant DEFAULT_UNLOCKED_SLOTS = 1;

    uint256 public constant BASE_MOVE_COOLDOWN = 120 minutes;
    uint256 public constant EMERGENCY_MOVE_COOLDOWN = 7 days;
    uint256 public constant EMERGENCY_RESET_DELAY = 10 minutes;

    uint256 public constant SAME_BLOCK_EXTENSION_DISCOUNT_BPS = 5000; // 50%
    uint256 public constant BPS_DENOMINATOR = 10_000;

    uint256 public constant TITLE_MIN_POINTS = 1001;
    uint256 public constant MAX_TITLE_LENGTH = 32;

    // =========================================================
    // RANKS
    // =========================================================
    enum Rank {
        Watchman,
        Defender,
        Guardian,
        CitadelKeeper,
        InpinityBastion
    }

    // =========================================================
    // SLOT / PROTECTION
    // =========================================================
    struct ProtectionSlot {
        uint256 tokenId;
        uint64 startTime;
        uint64 expiry;
        uint64 cooldownUntil;
        uint64 emergencyReadyAt;
        uint8 protectionTier; // 1=20%, 2=30%, 3=50%
        bool active;
    }

    struct TokenProtectionRef {
        address protector;
        uint8 slotIndex;
        bool exists;
    }

    mapping(address => uint8) public unlockedSlots;
    mapping(address => mapping(uint8 => ProtectionSlot)) public walletSlots;
    mapping(uint256 => TokenProtectionRef) public tokenProtectionRef;

    // =========================================================
    // PROGRESSION / PRESTIGE
    // =========================================================
    mapping(address => uint256) public defenderPoints;
    mapping(address => uint256) public totalProtectedDays;
    mapping(address => uint256) public successfulDefenses;
    mapping(address => uint256) public sameBlockExtensions;
    mapping(address => uint256) public cleanupActions;
    mapping(address => uint256) public longestDefenseStreak;
    mapping(address => uint256) public emergencyMovesUsed;
    mapping(address => uint256) public slotsUnlockedCount;
    mapping(address => uint256) public freeCleanupCredits;
    mapping(address => string) public bastionTitle;

    // =========================================================
    // EVENTS
    // =========================================================
    event ProtectionSet(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed tokenId,
        uint8 tier,
        uint64 startTime,
        uint64 expiry
    );

    event ProtectionExtended(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed tokenId,
        uint64 oldExpiry,
        uint64 newExpiry,
        uint256 discountBps
    );

    event ProtectionCancelled(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed tokenId,
        uint64 cancelledAt,
        string reason
    );

    event ProtectionMoved(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed oldTokenId,
        uint256 newTokenId,
        uint64 movedAt,
        uint64 cooldownUntil
    );

    event EmergencyProtectionMoved(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed oldTokenId,
        uint256 newTokenId,
        uint64 movedAt,
        uint64 resetAllowedAt
    );

    event ProtectionExpired(
        address indexed user,
        uint8 indexed slotIndex,
        uint256 indexed tokenId,
        uint64 expiredAt
    );

    event ProtectionSlotUnlocked(address indexed user, uint8 newUnlockedSlots);

    event DefenderPointsAwarded(
        address indexed user,
        uint256 indexed tokenId,
        uint256 points,
        string reason
    );

    event CleanupRewardPaid(
        address indexed cleaner,
        uint256 indexed tokenId,
        uint256 rewardResourceId,
        uint256 amount
    );

    event BastionTitleSet(address indexed user, string title);
    event TreasuryUpdated(address indexed treasury);
    event PiratesContractUpdated(address indexed piratesContract);

    // =========================================================
    // ERRORS
    // =========================================================
    error InvalidAddress(address addr);
    error InvalidSlotIndex(uint8 slotIndex);
    error SlotNotUnlocked(address user, uint8 slotIndex);
    error SlotAlreadyUnlocked(address user, uint8 slotIndex);
    error SlotAlreadyActive(address user, uint8 slotIndex);
    error SlotInactive(address user, uint8 slotIndex);
    error InvalidDuration(uint8 durationDays);
    error NotTokenOwner(uint256 tokenId, address caller);
    error TokenAlreadyProtected(uint256 tokenId);
    error MoveCooldownActive(uint8 slotIndex, uint256 untilTimestamp);
    error EmergencyMoveNotReady(uint8 slotIndex, uint256 readyAt);
    error InvalidTitleLength(uint256 length);
    error RankTooLow(address user);
    error NotEnoughAllowance();
    error PaymentTransferFailed();
    error TreasuryNotSet();

    // =========================================================
    // MODIFIERS
    // =========================================================
    modifier onlyValidSlot(address user, uint8 slotIndex) {
        if (slotIndex >= MAX_SLOTS) revert InvalidSlotIndex(slotIndex);
        if (slotIndex >= _getUnlockedSlots(user)) revert SlotNotUnlocked(user, slotIndex);
        _;
    }

    // =========================================================
    // CONSTRUCTOR
    // =========================================================
    constructor(
        address _inpinityNFT,
        address _resourceToken,
        address _inpiToken,
        address _treasury
    ) Ownable(msg.sender) {
        if (_inpinityNFT == address(0)) revert InvalidAddress(_inpinityNFT);
        if (_resourceToken == address(0)) revert InvalidAddress(_resourceToken);
        if (_inpiToken == address(0)) revert InvalidAddress(_inpiToken);
        if (_treasury == address(0)) revert InvalidAddress(_treasury);

        inpinityNFT = IInpinityNFTMercenaryV3(_inpinityNFT);
        resourceToken = IResourceTokenMercenaryV3(_resourceToken);
        inpiToken = IERC20Minimal(_inpiToken);
        treasury = _treasury;
    }

    // =========================================================
    // ADMIN
    // =========================================================
    function setTreasury(address _treasury) external onlyOwner {
        if (_treasury == address(0)) revert InvalidAddress(_treasury);
        treasury = _treasury;
        emit TreasuryUpdated(_treasury);
    }

    function setPiratesContract(address _piratesContract) external onlyOwner {
        if (_piratesContract == address(0)) revert InvalidAddress(_piratesContract);
        piratesContract = _piratesContract;
        emit PiratesContractUpdated(_piratesContract);
    }

    // =========================================================
    // SLOT UNLOCKS
    // =========================================================
    function unlockSecondSlot() external nonReentrant {
        uint8 current = _getUnlockedSlots(msg.sender);
        if (current >= 2) revert SlotAlreadyUnlocked(msg.sender, 1);

        uint256[] memory ids = new uint256[](3);
        uint256[] memory amounts = new uint256[](3);

        ids[0] = OIL;
        amounts[0] = 1000;
        ids[1] = LEMONS;
        amounts[1] = 500;
        ids[2] = IRON;
        amounts[2] = 100;

        resourceToken.burnBatch(msg.sender, ids, amounts);

        unlockedSlots[msg.sender] = 2;
        slotsUnlockedCount[msg.sender] += 1;
        _awardPoints(msg.sender, 0, 25, "UNLOCK_SLOT_2");
        emit ProtectionSlotUnlocked(msg.sender, 2);
    }

    function unlockThirdSlot() external nonReentrant {
        uint8 current = _getUnlockedSlots(msg.sender);
        if (current < 2) revert SlotNotUnlocked(msg.sender, 1);
        if (current >= 3) revert SlotAlreadyUnlocked(msg.sender, 2);

        uint256[] memory ids = new uint256[](6);
        uint256[] memory amounts = new uint256[](6);

        ids[0] = OIL;
        amounts[0] = 500;
        ids[1] = LEMONS;
        amounts[1] = 100;
        ids[2] = IRON;
        amounts[2] = 100;
        ids[3] = GOLD;
        amounts[3] = 50;
        ids[4] = CRYSTAL;
        amounts[4] = 25;
        ids[5] = MYSTERIUM;
        amounts[5] = 5;

        resourceToken.burnBatch(msg.sender, ids, amounts);

        unlockedSlots[msg.sender] = 3;
        slotsUnlockedCount[msg.sender] += 1;
        _awardPoints(msg.sender, 0, 50, "UNLOCK_SLOT_3");
        emit ProtectionSlotUnlocked(msg.sender, 3);
    }

    // =========================================================
    // PROTECTION SET / EXTEND
    // =========================================================
    function setProtection(
        uint8 slotIndex,
        uint256 tokenId,
        uint8 durationDays,
        bool payInINPI
    ) external nonReentrant onlyValidSlot(msg.sender, slotIndex) {
        _syncSlotIfNeeded(msg.sender, slotIndex);
        _requireTokenOwner(tokenId, msg.sender);

        ProtectionSlot storage slot = walletSlots[msg.sender][slotIndex];
        if (slot.active) revert SlotAlreadyActive(msg.sender, slotIndex);

        if (tokenProtectionRef[tokenId].exists) revert TokenAlreadyProtected(tokenId);

        (uint8 tier, ) = _tierAndPercentFromDays(durationDays);

        // Kosten mit tageabhängiger Basis berechnen
        _chargeProtectionCost(msg.sender, durationDays, payInINPI, false);

        uint64 startTime = uint64(block.timestamp);
        uint64 expiry = uint64(block.timestamp + uint256(durationDays) * 1 days);

        slot.tokenId = tokenId;
        slot.startTime = startTime;
        slot.expiry = expiry;
        slot.protectionTier = tier;
        slot.active = true;

        tokenProtectionRef[tokenId] = TokenProtectionRef({
            protector: msg.sender,
            slotIndex: slotIndex,
            exists: true
        });

        // Sofortpunkte für das Setzen des Schutzes
        uint256 upfrontPoints = _upfrontPointsForDuration(durationDays);
        if (upfrontPoints > 0) {
            _awardPoints(msg.sender, tokenId, upfrontPoints, "PROTECTION_STARTED");
        }

        emit ProtectionSet(msg.sender, slotIndex, tokenId, tier, startTime, expiry);
    }

    function extendProtection(
        uint8 slotIndex,
        uint8 additionalDays,
        bool payInINPI
    ) external nonReentrant onlyValidSlot(msg.sender, slotIndex) {
        _syncSlotIfNeeded(msg.sender, slotIndex);

        ProtectionSlot storage slot = walletSlots[msg.sender][slotIndex];
        if (!slot.active) revert SlotInactive(msg.sender, slotIndex);

        _requireTokenOwner(slot.tokenId, msg.sender);

        // Prüfungen VOR der Kostenberechnung (Gasersparnis)
        if (additionalDays < 1 || additionalDays > 7) revert InvalidDuration(additionalDays);

        uint64 oldExpiry = slot.expiry;
        uint64 newExpiry = uint64(uint256(slot.expiry) + uint256(additionalDays) * 1 days);
        uint256 totalDays = (uint256(newExpiry) - uint256(slot.startTime)) / 1 days;
        if (totalDays < 1 || totalDays > 7) revert InvalidDuration(uint8(totalDays));

        // Jetzt Kosten berechnen (mit additionalDays als Dauer)
        _chargeProtectionCost(msg.sender, additionalDays, payInINPI, true);

        slot.expiry = newExpiry;

        if (totalDays <= 2) {
            slot.protectionTier = 1;
        } else if (totalDays <= 5) {
            slot.protectionTier = 2;
        } else {
            slot.protectionTier = 3;
        }

        sameBlockExtensions[msg.sender] += 1;
        _awardPoints(msg.sender, slot.tokenId, 5, "EXTEND_SAME_BLOCK");

        emit ProtectionExtended(
            msg.sender,
            slotIndex,
            slot.tokenId,
            oldExpiry,
            slot.expiry,
            SAME_BLOCK_EXTENSION_DISCOUNT_BPS
        );
    }

    // =========================================================
    // CANCEL / MOVE
    // =========================================================
    function cancelProtection(uint8 slotIndex)
        external
        nonReentrant
        onlyValidSlot(msg.sender, slotIndex)
    {
        _syncSlotIfNeeded(msg.sender, slotIndex);

        ProtectionSlot storage slot = walletSlots[msg.sender][slotIndex];
        if (!slot.active) revert SlotInactive(msg.sender, slotIndex);

        _requireTokenOwner(slot.tokenId, msg.sender);

        _clearSlot(msg.sender, slotIndex, "MANUAL_CANCEL");
    }

    function moveProtection(uint8 slotIndex, uint256 newTokenId)
        external
        nonReentrant
        onlyValidSlot(msg.sender, slotIndex)
    {
        _syncSlotIfNeeded(msg.sender, slotIndex);

        ProtectionSlot storage slot = walletSlots[msg.sender][slotIndex];
        if (!slot.active) revert SlotInactive(msg.sender, slotIndex);

        _requireTokenOwner(slot.tokenId, msg.sender);
        _requireTokenOwner(newTokenId, msg.sender);

        if (tokenProtectionRef[newTokenId].exists) revert TokenAlreadyProtected(newTokenId);

        uint256 cooldown = _moveCooldownFor(msg.sender);
        if (block.timestamp < slot.cooldownUntil) {
            revert MoveCooldownActive(slotIndex, slot.cooldownUntil);
        }

        uint256 oldTokenId = slot.tokenId;

        delete tokenProtectionRef[oldTokenId];

        slot.tokenId = newTokenId;
        slot.cooldownUntil = uint64(block.timestamp + cooldown);

        tokenProtectionRef[newTokenId] = TokenProtectionRef({
            protector: msg.sender,
            slotIndex: slotIndex,
            exists: true
        });

        emit ProtectionMoved(
            msg.sender,
            slotIndex,
            oldTokenId,
            newTokenId,
            uint64(block.timestamp),
            slot.cooldownUntil
        );
    }

    function emergencyMoveProtection(uint8 slotIndex, uint256 newTokenId)
        external
        nonReentrant
        onlyValidSlot(msg.sender, slotIndex)
    {
        _syncSlotIfNeeded(msg.sender, slotIndex);

        ProtectionSlot storage slot = walletSlots[msg.sender][slotIndex];
        if (!slot.active) revert SlotInactive(msg.sender, slotIndex);

        _requireTokenOwner(slot.tokenId, msg.sender);
        _requireTokenOwner(newTokenId, msg.sender);

        if (tokenProtectionRef[newTokenId].exists) revert TokenAlreadyProtected(newTokenId);

        if (block.timestamp < slot.emergencyReadyAt) {
            revert EmergencyMoveNotReady(slotIndex, slot.emergencyReadyAt);
        }

        uint256 oldTokenId = slot.tokenId;

        delete tokenProtectionRef[oldTokenId];

        slot.tokenId = newTokenId;
        slot.cooldownUntil = uint64(block.timestamp + EMERGENCY_RESET_DELAY);
        slot.emergencyReadyAt = uint64(block.timestamp + EMERGENCY_MOVE_COOLDOWN);

        tokenProtectionRef[newTokenId] = TokenProtectionRef({
            protector: msg.sender,
            slotIndex: slotIndex,
            exists: true
        });

        emergencyMovesUsed[msg.sender] += 1;

        emit EmergencyProtectionMoved(
            msg.sender,
            slotIndex,
            oldTokenId,
            newTokenId,
            uint64(block.timestamp),
            slot.cooldownUntil
        );
    }

    // =========================================================
    // CLEANUP
    // =========================================================
    function cleanExpiredToken(uint256 tokenId) external nonReentrant {
        TokenProtectionRef memory ref = tokenProtectionRef[tokenId];
        if (!ref.exists) return;

        _syncSlotIfNeeded(ref.protector, ref.slotIndex);

        if (!tokenProtectionRef[tokenId].exists) {
            _rewardCleanup(msg.sender, tokenId);
        }
    }

    function cleanExpiredSlot(address user, uint8 slotIndex)
        external
        nonReentrant
        onlyValidSlot(user, slotIndex)
    {
        ProtectionSlot memory slotBefore = walletSlots[user][slotIndex];
        if (!slotBefore.active) return;

        bool expiredOrCancelled = _syncSlotIfNeeded(user, slotIndex);

        if (expiredOrCancelled) {
            _rewardCleanup(msg.sender, slotBefore.tokenId);
        }
    }

    // =========================================================
    // TITLE
    // =========================================================
    function setBastionTitle(string calldata title) external {
        if (defenderPoints[msg.sender] < TITLE_MIN_POINTS) revert RankTooLow(msg.sender);

        bytes memory b = bytes(title);
        if (b.length == 0 || b.length > MAX_TITLE_LENGTH) {
            revert InvalidTitleLength(b.length);
        }

        bastionTitle[msg.sender] = title;
        emit BastionTitleSet(msg.sender, title);
    }

    // =========================================================
    // COMPATIBILITY VIEW FOR PIRATES
    // =========================================================
    function getProtectionLevel(uint256 tokenId) external view returns (uint256) {
        TokenProtectionRef memory ref = tokenProtectionRef[tokenId];
        if (!ref.exists) return 0;

        ProtectionSlot memory slot = walletSlots[ref.protector][ref.slotIndex];
        if (!slot.active) return 0;
        if (slot.tokenId != tokenId) return 0;
        if (slot.expiry <= block.timestamp) return 0;

        address currentOwner = inpinityNFT.ownerOf(tokenId);
        if (currentOwner != ref.protector) return 0;

        if (slot.protectionTier == 1) return 20;
        if (slot.protectionTier == 2) return 30;
        if (slot.protectionTier == 3) return 50;
        return 0;
    }

    function getProtectionData(uint256 tokenId)
        external
        view
        returns (
            address protector,
            uint8 slotIndex,
            bool active,
            uint256 startTime,
            uint256 expiry,
            uint256 cooldownUntil,
            uint256 emergencyReadyAt,
            uint256 tier,
            uint256 protectionPercent
        )
    {
        TokenProtectionRef memory ref = tokenProtectionRef[tokenId];
        if (!ref.exists) {
            return (address(0), 0, false, 0, 0, 0, 0, 0, 0);
        }

        ProtectionSlot memory slot = walletSlots[ref.protector][ref.slotIndex];
        uint256 pct = 0;
        if (slot.protectionTier == 1) pct = 20;
        else if (slot.protectionTier == 2) pct = 30;
        else if (slot.protectionTier == 3) pct = 50;

        return (
            ref.protector,
            ref.slotIndex,
            slot.active && slot.expiry > block.timestamp,
            slot.startTime,
            slot.expiry,
            slot.cooldownUntil,
            slot.emergencyReadyAt,
            slot.protectionTier,
            pct
        );
    }

    function getWalletSlots(address user)
        external
        view
        returns (uint8 slots, ProtectionSlot[3] memory data)
    {
        slots = _getUnlockedSlots(user);
        data[0] = walletSlots[user][0];
        data[1] = walletSlots[user][1];
        data[2] = walletSlots[user][2];
    }

    function getDefenderProfile(address user)
        external
        view
        returns (
            uint256 points,
            Rank rank,
            uint256 discountBps,
            uint256 protectedDays,
            uint256 defenses,
            uint256 extensionsCount,
            uint256 cleanups,
            string memory title
        )
    {
        points = defenderPoints[user];
        rank = _rankOf(user);
        discountBps = _rankDiscountBps(user);
        protectedDays = totalProtectedDays[user];
        defenses = successfulDefenses[user];
        extensionsCount = sameBlockExtensions[user];
        cleanups = cleanupActions[user];
        title = bastionTitle[user];
    }

    function getRank(address user) external view returns (uint8 rank, string memory name) {
        Rank r = _rankOf(user);
        if (r == Rank.Watchman) return (0, "Watchman");
        if (r == Rank.Defender) return (1, "Defender");
        if (r == Rank.Guardian) return (2, "Guardian");
        if (r == Rank.CitadelKeeper) return (3, "Citadel Keeper");
        return (4, "Inpinity Bastion");
    }

    // NEUE VERSION: mit durationDays-Parameter
    function getProtectionCost(
        address user,
        uint8 durationDays,
        bool payInINPI,
        bool isExtension
    )
        external
        view
        returns (
            uint256 inpiCost,
            uint256 oilCost,
            uint256 lemonsCost,
            uint256 ironCost,
            uint256 rankDiscountBps,
            uint256 totalDiscountBps
        )
    {
        if (durationDays < 1 || durationDays > 7) revert InvalidDuration(durationDays);

        rankDiscountBps = _rankDiscountBps(user);
        totalDiscountBps = rankDiscountBps;

        (uint256 baseInpi, uint256 baseOil, uint256 baseLemons, uint256 baseIron) =
            _baseCostsForDays(durationDays);

        if (isExtension) {
            // 50% Rabatt auf alle Kosten
            baseInpi = (baseInpi * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseOil = (baseOil * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseLemons = (baseLemons * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseIron = (baseIron * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;

            // Mindestens 1 Ressource, falls durch Rundung 0 entstehen würde
            if (baseOil == 0 && durationDays > 0) baseOil = 1;
            if (baseLemons == 0 && durationDays > 0) baseLemons = 1;
            if (baseIron == 0 && durationDays > 0) baseIron = 1;

            totalDiscountBps += SAME_BLOCK_EXTENSION_DISCOUNT_BPS;
            if (totalDiscountBps > 9000) totalDiscountBps = 9000;
        }

        if (payInINPI) {
            inpiCost = baseInpi - ((baseInpi * rankDiscountBps) / BPS_DENOMINATOR);
        } else {
            oilCost = baseOil;
            lemonsCost = baseLemons;
            ironCost = baseIron;
        }
    }

    // =========================================================
    // INTERNALS
    // =========================================================
    function _getUnlockedSlots(address user) internal view returns (uint8) {
        uint8 slots = unlockedSlots[user];
        return slots == 0 ? uint8(DEFAULT_UNLOCKED_SLOTS) : slots;
    }

    function _requireTokenOwner(uint256 tokenId, address expectedOwner) internal view {
        address currentOwner = inpinityNFT.ownerOf(tokenId);
        if (currentOwner != expectedOwner) revert NotTokenOwner(tokenId, expectedOwner);
    }

    function _tierAndPercentFromDays(uint8 durationDays)
        internal
        pure
        returns (uint8 tier, uint256 protectionPercent)
    {
        if (durationDays >= 1 && durationDays <= 2) return (1, 20);
        if (durationDays >= 3 && durationDays <= 5) return (2, 30);
        if (durationDays >= 6 && durationDays <= 7) return (3, 50);
        revert InvalidDuration(durationDays);
    }

    // NEUE HELFER: Basis-Kosten pro Tag
    function _baseCostsForDays(uint8 durationDays)
        internal
        pure
        returns (
            uint256 inpiCost,
            uint256 oilCost,
            uint256 lemonsCost,
            uint256 ironCost
        )
    {
        if (durationDays == 1) return (8 ether, 3, 2, 1);
        if (durationDays == 2) return (14 ether, 4, 3, 1);
        if (durationDays == 3) return (22 ether, 6, 4, 2);
        if (durationDays == 4) return (29 ether, 8, 4, 2);
        if (durationDays == 5) return (35 ether, 10, 5, 3);
        if (durationDays == 6) return (42 ether, 11, 5, 3);
        if (durationDays == 7) return (50 ether, 12, 6, 3);
        revert InvalidDuration(durationDays);
    }

    // NEUE HELFER: Sofortpunkte beim Setzen
    function _upfrontPointsForDuration(uint8 durationDays) internal pure returns (uint256) {
        if (durationDays >= 1 && durationDays <= 2) return 2;
        if (durationDays >= 3 && durationDays <= 5) return 5;
        if (durationDays >= 6 && durationDays <= 7) return 10;
        return 0;
    }

    // NEUE Charge-Funktion mit durationDays
    function _chargeProtectionCost(
        address payer,
        uint8 durationDays,
        bool payInINPI,
        bool isExtension
    ) internal {
        if (durationDays < 1 || durationDays > 7) revert InvalidDuration(durationDays);

        (uint256 baseInpi, uint256 baseOil, uint256 baseLemons, uint256 baseIron) =
            _baseCostsForDays(durationDays);

        if (isExtension) {
            baseInpi = (baseInpi * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseOil = (baseOil * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseLemons = (baseLemons * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;
            baseIron = (baseIron * SAME_BLOCK_EXTENSION_DISCOUNT_BPS) / BPS_DENOMINATOR;

            if (baseOil == 0 && durationDays > 0) baseOil = 1;
            if (baseLemons == 0 && durationDays > 0) baseLemons = 1;
            if (baseIron == 0 && durationDays > 0) baseIron = 1;
        }

        if (payInINPI) {
            if (treasury == address(0)) revert TreasuryNotSet();

            uint256 discountBps = _rankDiscountBps(payer);
            uint256 cost = baseInpi - ((baseInpi * discountBps) / BPS_DENOMINATOR);

            if (inpiToken.allowance(payer, address(this)) < cost) revert NotEnoughAllowance();
            bool ok = inpiToken.transferFrom(payer, treasury, cost);
            if (!ok) revert PaymentTransferFailed();
        } else {
            uint256[] memory ids = new uint256[](3);
            uint256[] memory amounts = new uint256[](3);

            ids[0] = OIL;
            amounts[0] = baseOil;
            ids[1] = LEMONS;
            amounts[1] = baseLemons;
            ids[2] = IRON;
            amounts[2] = baseIron;

            resourceToken.burnBatch(payer, ids, amounts);
        }
    }

    function _rankOf(address user) internal view returns (Rank) {
        uint256 pts = defenderPoints[user];
        if (pts >= 1001) return Rank.InpinityBastion;
        if (pts >= 600) return Rank.CitadelKeeper;
        if (pts >= 250) return Rank.Guardian;
        if (pts >= 100) return Rank.Defender;
        return Rank.Watchman;
    }

    function _rankDiscountBps(address user) internal view returns (uint256) {
        Rank r = _rankOf(user);
        if (r == Rank.Watchman) return 200;
        if (r == Rank.Defender) return 400;
        if (r == Rank.Guardian) return 600;
        if (r == Rank.CitadelKeeper) return 800;
        return 1000;
    }

    function _moveCooldownFor(address user) internal view returns (uint256) {
        Rank r = _rankOf(user);
        if (r == Rank.CitadelKeeper || r == Rank.InpinityBastion) {
            return BASE_MOVE_COOLDOWN / 2;
        }
        return BASE_MOVE_COOLDOWN;
    }

    function _awardPoints(
        address user,
        uint256 tokenId,
        uint256 points,
        string memory reason
    ) internal {
        defenderPoints[user] += points;

        Rank r = _rankOf(user);
        if (
            (r == Rank.Guardian || r == Rank.CitadelKeeper || r == Rank.InpinityBastion) &&
            freeCleanupCredits[user] == 0
        ) {
            freeCleanupCredits[user] = 1;
        }

        emit DefenderPointsAwarded(user, tokenId, points, reason);
    }

    function _syncSlotIfNeeded(address user, uint8 slotIndex) internal returns (bool expiredOrCancelled) {
        ProtectionSlot storage slot = walletSlots[user][slotIndex];
        if (!slot.active) return false;

        if (slot.expiry <= block.timestamp) {
            uint256 tokenId = slot.tokenId;
            uint256 durationDays = (slot.expiry > slot.startTime)
                ? (uint256(slot.expiry) - uint256(slot.startTime)) / 1 days
                : 0;

            if (durationDays >= 1) {
                totalProtectedDays[user] += durationDays;
                successfulDefenses[user] += 1;

                _awardPoints(user, tokenId, 10, "PROTECTION_COMPLETED");
                if (durationDays >= 3 && durationDays <= 5) {
                    _awardPoints(user, tokenId, 12, "MID_DURATION_COMPLETED");
                } else if (durationDays >= 6 && durationDays <= 7) {
                    _awardPoints(user, tokenId, 20, "LONG_DURATION_COMPLETED");
                }
            }

            _expireSlot(user, slotIndex, tokenId);
            return true;
        }

        address currentOwner = inpinityNFT.ownerOf(slot.tokenId);
        if (currentOwner != user) {
            _clearSlot(user, slotIndex, "OWNER_CHANGED");
            return true;
        }

        return false;
    }

    function _expireSlot(address user, uint8 slotIndex, uint256 tokenId) internal {
        delete tokenProtectionRef[tokenId];
        delete walletSlots[user][slotIndex];
        emit ProtectionExpired(user, slotIndex, tokenId, uint64(block.timestamp));
    }

    function _clearSlot(address user, uint8 slotIndex, string memory reason) internal {
        uint256 tokenId = walletSlots[user][slotIndex].tokenId;
        delete tokenProtectionRef[tokenId];
        delete walletSlots[user][slotIndex];
        emit ProtectionCancelled(user, slotIndex, tokenId, uint64(block.timestamp), reason);
    }

    function _rewardCleanup(address cleaner, uint256 tokenId) internal {
        cleanupActions[cleaner] += 1;

        Rank r = _rankOf(cleaner);

        uint256 rewardId;
        uint256 rewardAmount;

        if (r == Rank.Watchman || r == Rank.Defender) {
            rewardId = IRON;
            rewardAmount = 10;
        } else {
            uint256 roll = uint256(
                keccak256(
                    abi.encodePacked(
                        block.prevrandao,
                        block.timestamp,
                        cleaner,
                        tokenId,
                        cleanupActions[cleaner]
                    )
                )
            ) % 100;

            if (roll < 5) {
                rewardId = OBSIDIAN;
                rewardAmount = 2;
            } else if (roll < 25) {
                rewardId = COPPER;
                rewardAmount = 5;
            } else {
                rewardId = IRON;
                rewardAmount = 10;
            }
        }

        resourceToken.mint(cleaner, rewardId, rewardAmount, hex"");
        emit CleanupRewardPaid(cleaner, tokenId, rewardId, rewardAmount);
    }
}