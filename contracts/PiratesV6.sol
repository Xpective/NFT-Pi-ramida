// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

import "./interfaces/IInpinityNFTV5Compat.sol";
import "./interfaces/IMercenaryProtectionView.sol";
import "./interfaces/IFarmingV6PiratesCompat.sol";
import "./interfaces/IV6Types.sol";

interface IERC20Minimal {
    function transferFrom(address from, address to, uint256 value) external returns (bool);
    function allowance(address owner, address spender) external view returns (uint256);
    function balanceOf(address account) external view returns (uint256);
}

contract PiratesV6 is AccessControl, ReentrancyGuard, Pausable {
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    uint256 public constant BASE_BPS = 10000;
    uint256 public constant RATE_DENOMINATOR = 1000;

    // 25% base, 50% max, 5% min
    uint256 public constant BASE_STEAL_BPS = 2500;        // 25.00%
    uint256 public constant PIRATE_BOOST_BONUS_BPS = 2500; // +25.00%
    uint256 public constant MAX_STEAL_BPS = 5000;         // 50.00%
    uint256 public constant MIN_STEAL_BPS = 500;          // 5.00%

    uint256 public constant DISTANCE_FACTOR = 1 minutes;
    uint8 public constant MAX_ATTACKS_PER_DAY = 3;

    // 100 - 1000 PITRONE (1 bis 10 Tage)
    uint256 public constant PIRATE_BOOST_PRICE_PER_DAY = 100 ether;
    uint256 public constant MAX_BOOST_DAYS = 10;

    uint8 public constant RESOURCE_COUNT = 10;

    IInpinityNFTV5Compat public immutable inpinityNFT;
    IFarmingV6PiratesCompat public farming;
    IMercenaryProtectionView public mercenary;

    address public immutable pitroneToken;

    address public treasury;
    address public pitronePool;
    address public inpiPool;

    // aggressive split, Summe = 1000
    uint256 public pitronePoolShare = 500; // 50.0%
    uint256 public inpiPoolShare = 350;    // 35.0%
    uint256 public treasuryShare = 150;    // 15.0%

    bool public roundUpToMinimumOne = true;

    struct Attack {
        address attacker;
        uint256 attackerTokenId;
        uint256 targetTokenId;
        uint256 startTime;
        uint256 endTime;
        uint8 resource;
        bool executed;
        bool cancelled;
    }

    mapping(uint256 => Attack[]) internal attacksByTarget;
    mapping(address => mapping(uint64 => uint8)) public attacksCountByDay;
    mapping(address => mapping(uint256 => uint64)) public lastDayAttackedTarget;
    mapping(uint256 => uint256) public pirateBoostExpiry;

    event AttackStarted(
        uint256 indexed attackIndex,
        address indexed attacker,
        uint256 indexed targetTokenId,
        uint256 attackerTokenId,
        uint8 resource,
        uint256 startTime,
        uint256 endTime
    );

    event AttackExecuted(
        uint256 indexed attackIndex,
        address indexed attacker,
        uint256 indexed targetTokenId,
        uint8 resource,
        uint256 protectionLevel,
        uint256 effectiveStealPercent,
        uint256 stolenAmount
    );

    event AttackCancelled(uint256 indexed attackIndex, uint256 indexed targetTokenId);

    event PirateBoostBought(
        uint256 indexed tokenId,
        address indexed owner,
        uint256 daysAmount,
        uint256 totalCost,
        uint256 newExpiry
    );

    event FarmingContractUpdated(address indexed newContract);
    event MercenaryContractUpdated(address indexed newContract);

    event TreasuryUpdated(address indexed newTreasury);
    event PitronePoolUpdated(address indexed newPool);
    event InpiPoolUpdated(address indexed newPool);

    event PoolSharesUpdated(
        uint256 pitronePoolShare,
        uint256 inpiPoolShare,
        uint256 treasuryShare
    );

    event RoundUpToMinimumOneUpdated(bool enabled);

    error TokenDoesNotExist(uint256 tokenId);
    error NotTokenOwner(uint256 tokenId, address caller);
    error InvalidResource(uint8 resourceId);
    error SelfAttack(uint256 tokenId);
    error AttackLimitReached(address attacker);
    error TargetAlreadyAttackedToday(address attacker, uint256 targetTokenId);
    error TargetAlreadyUnderActiveAttack(uint256 targetTokenId);
    error AttackNotReady(uint256 targetTokenId, uint256 attackIndex);
    error AttackAlreadyExecuted(uint256 targetTokenId, uint256 attackIndex);
    error InvalidAttackIndex(uint256 targetTokenId, uint256 attackIndex);
    error InvalidAddress(address addr);
    error InvalidDaysAmount(uint256 daysAmount);
    error InvalidPoolConfig();
    error PaymentTransferFailed();
    error AttackNotAllowed(V6StatusCode code);
    error NotEnoughAllowance();
    error NotEnoughBalance();

    constructor(
        address _inpinityNFT,
        address _farming,
        address _mercenary,
        address _pitroneToken,
        address _treasury,
        address _pitronePool,
        address _inpiPool
    ) {
        require(_inpinityNFT != address(0), "NFT zero");
        require(_farming != address(0), "Farming zero");
        require(_mercenary != address(0), "Mercenary zero");
        require(_pitroneToken != address(0), "Pitrone zero");
        require(_treasury != address(0), "Treasury zero");
        require(_pitronePool != address(0), "Pitrone pool zero");
        require(_inpiPool != address(0), "INPI pool zero");

        inpinityNFT = IInpinityNFTV5Compat(_inpinityNFT);
        farming = IFarmingV6PiratesCompat(_farming);
        mercenary = IMercenaryProtectionView(_mercenary);
        pitroneToken = _pitroneToken;

        treasury = _treasury;
        pitronePool = _pitronePool;
        inpiPool = _inpiPool;

        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(PAUSER_ROLE, msg.sender);

        _validatePoolShares(pitronePoolShare, inpiPoolShare, treasuryShare);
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

    function setFarmingContract(address _farming) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_farming == address(0)) revert InvalidAddress(_farming);
        farming = IFarmingV6PiratesCompat(_farming);
        emit FarmingContractUpdated(_farming);
    }

    function setMercenaryContract(address _mercenary) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_mercenary == address(0)) revert InvalidAddress(_mercenary);
        mercenary = IMercenaryProtectionView(_mercenary);
        emit MercenaryContractUpdated(_mercenary);
    }

    function setTreasury(address _treasury) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_treasury == address(0)) revert InvalidAddress(_treasury);
        treasury = _treasury;
        emit TreasuryUpdated(_treasury);
    }

    function setPitronePool(address _pitronePool) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_pitronePool == address(0)) revert InvalidAddress(_pitronePool);
        pitronePool = _pitronePool;
        emit PitronePoolUpdated(_pitronePool);
    }

    function setInpiPool(address _inpiPool) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_inpiPool == address(0)) revert InvalidAddress(_inpiPool);
        inpiPool = _inpiPool;
        emit InpiPoolUpdated(_inpiPool);
    }

    function setPoolShares(
        uint256 _pitronePoolShare,
        uint256 _inpiPoolShare,
        uint256 _treasuryShare
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _validatePoolShares(_pitronePoolShare, _inpiPoolShare, _treasuryShare);

        pitronePoolShare = _pitronePoolShare;
        inpiPoolShare = _inpiPoolShare;
        treasuryShare = _treasuryShare;

        emit PoolSharesUpdated(_pitronePoolShare, _inpiPoolShare, _treasuryShare);
    }

    function setRoundUpToMinimumOne(bool enabled) external onlyRole(DEFAULT_ADMIN_ROLE) {
        roundUpToMinimumOne = enabled;
        emit RoundUpToMinimumOneUpdated(enabled);
    }

    /* =========================================================
                            ATTACK CORE
       ========================================================= */

    function startAttack(
        uint256 attackerTokenId,
        uint256 targetTokenId,
        uint8 resourceId
    ) external whenNotPaused {
        if (resourceId >= RESOURCE_COUNT) revert InvalidResource(resourceId);
        if (!_tokenExists(attackerTokenId)) revert TokenDoesNotExist(attackerTokenId);
        if (!_tokenExists(targetTokenId)) revert TokenDoesNotExist(targetTokenId);

        _requireTokenOwner(attackerTokenId, msg.sender);

        if (attackerTokenId == targetTokenId) revert SelfAttack(attackerTokenId);

        PreviewResultV6 memory preview = previewAttack(attackerTokenId, targetTokenId, resourceId);
        if (!preview.allowed) revert AttackNotAllowed(preview.code);

        uint64 dayKey = _currentDay();

        if (attacksCountByDay[msg.sender][dayKey] >= MAX_ATTACKS_PER_DAY) {
            revert AttackLimitReached(msg.sender);
        }

        if (lastDayAttackedTarget[msg.sender][targetTokenId] == dayKey) {
            revert TargetAlreadyAttackedToday(msg.sender, targetTokenId);
        }

        if (_hasActiveAttack(targetTokenId)) {
            revert TargetAlreadyUnderActiveAttack(targetTokenId);
        }

        uint256 startTime = block.timestamp;
        uint256 endTime = startTime + preview.travelTime;

        attacksByTarget[targetTokenId].push(
            Attack({
                attacker: msg.sender,
                attackerTokenId: attackerTokenId,
                targetTokenId: targetTokenId,
                startTime: startTime,
                endTime: endTime,
                resource: resourceId,
                executed: false,
                cancelled: false
            })
        );

        uint256 attackIndex = attacksByTarget[targetTokenId].length - 1;

        attacksCountByDay[msg.sender][dayKey] += 1;
        lastDayAttackedTarget[msg.sender][targetTokenId] = dayKey;

        emit AttackStarted(
            attackIndex,
            msg.sender,
            targetTokenId,
            attackerTokenId,
            resourceId,
            startTime,
            endTime
        );
    }

    function executeAttack(
        uint256 targetTokenId,
        uint256 attackIndex
    ) external whenNotPaused nonReentrant {
        if (attackIndex >= attacksByTarget[targetTokenId].length) {
            revert InvalidAttackIndex(targetTokenId, attackIndex);
        }

        Attack storage atk = attacksByTarget[targetTokenId][attackIndex];

        if (atk.executed) {
            revert AttackAlreadyExecuted(targetTokenId, attackIndex);
        }

        if (atk.cancelled || block.timestamp < atk.endTime) {
            revert AttackNotReady(targetTokenId, attackIndex);
        }

        uint256 protectionLevel = _getProtectionLevelSafe(targetTokenId);
        uint256 effectiveStealPercent = getEffectiveStealPercent(atk.attackerTokenId, protectionLevel);

        uint256 stolenAmount = farming.stealResourcesV6(
            targetTokenId,
            atk.attacker,
            atk.resource,
            effectiveStealPercent,
            roundUpToMinimumOne
        );

        atk.executed = true;

        emit AttackExecuted(
            attackIndex,
            atk.attacker,
            targetTokenId,
            atk.resource,
            protectionLevel,
            effectiveStealPercent,
            stolenAmount
        );
    }

    function cancelOwnPendingAttack(
        uint256 targetTokenId,
        uint256 attackIndex
    ) external whenNotPaused {
        if (attackIndex >= attacksByTarget[targetTokenId].length) {
            revert InvalidAttackIndex(targetTokenId, attackIndex);
        }

        Attack storage atk = attacksByTarget[targetTokenId][attackIndex];

        if (atk.attacker != msg.sender) revert NotTokenOwner(atk.attackerTokenId, msg.sender);
        if (atk.executed) revert AttackAlreadyExecuted(targetTokenId, attackIndex);
        if (atk.cancelled) revert AttackNotReady(targetTokenId, attackIndex);

        atk.cancelled = true;

        emit AttackCancelled(attackIndex, targetTokenId);
    }

    /* =========================================================
                           PIRATE BOOST
       ========================================================= */

    function buyPirateBoost(uint256 tokenId, uint256 daysAmount) external whenNotPaused nonReentrant {
        if (!_tokenExists(tokenId)) revert TokenDoesNotExist(tokenId);
        _requireTokenOwner(tokenId, msg.sender);

        if (daysAmount == 0 || daysAmount > MAX_BOOST_DAYS) {
            revert InvalidDaysAmount(daysAmount);
        }

        uint256 totalCost = daysAmount * PIRATE_BOOST_PRICE_PER_DAY;

        IERC20Minimal token = IERC20Minimal(pitroneToken);
        if (token.balanceOf(msg.sender) < totalCost) revert NotEnoughBalance();
        if (token.allowance(msg.sender, address(this)) < totalCost) revert NotEnoughAllowance();

        _distributePitronePayment(msg.sender, totalCost);

        uint256 currentExpiry = pirateBoostExpiry[tokenId];
        uint256 baseTime = currentExpiry > block.timestamp ? currentExpiry : block.timestamp;
        uint256 newExpiry = baseTime + (daysAmount * 1 days);

        pirateBoostExpiry[tokenId] = newExpiry;

        emit PirateBoostBought(tokenId, msg.sender, daysAmount, totalCost, newExpiry);
    }

    /* =========================================================
                              PREVIEW
       ========================================================= */

    function previewAttack(
        uint256 attackerTokenId,
        uint256 targetTokenId,
        uint8 resourceId
    ) public view returns (PreviewResultV6 memory result) {
        result.attackerTokenId = attackerTokenId;

        if (resourceId >= RESOURCE_COUNT) {
            result.code = V6StatusCode.INVALID_RESOURCE;
            return result;
        }

        if (!_tokenExists(attackerTokenId) || !_tokenExists(targetTokenId)) {
            result.code = V6StatusCode.TOKEN_NOT_EXIST;
            return result;
        }

        if (attackerTokenId == targetTokenId) {
            result.code = V6StatusCode.SELF_ATTACK;
            return result;
        }

        if (!_isRevealed(attackerTokenId) || !_isRevealed(targetTokenId)) {
            result.code = V6StatusCode.NOT_REVEALED;
            return result;
        }

        address owner;
        try inpinityNFT.ownerOf(attackerTokenId) returns (address tokenOwner) {
            owner = tokenOwner;
        } catch {
            result.code = V6StatusCode.TOKEN_NOT_EXIST;
            return result;
        }

        uint64 dayKey = _currentDay();
        uint8 used = attacksCountByDay[owner][dayKey];
        result.remainingAttacksToday = used >= MAX_ATTACKS_PER_DAY ? 0 : MAX_ATTACKS_PER_DAY - used;

        if (used >= MAX_ATTACKS_PER_DAY) {
            result.code = V6StatusCode.ATTACK_LIMIT_REACHED;
            return result;
        }

        if (lastDayAttackedTarget[owner][targetTokenId] == dayKey) {
            result.code = V6StatusCode.TARGET_ALREADY_ATTACKED_TODAY;
            return result;
        }

        if (_hasActiveAttack(targetTokenId)) {
            result.code = V6StatusCode.TARGET_ALREADY_UNDER_ATTACK;
            return result;
        }

        result.travelTime = getAttackTime(attackerTokenId, targetTokenId);

        uint256 protectionLevel = _getProtectionLevelSafe(targetTokenId);
        result.protectionLevel = protectionLevel;

        uint256 effectiveStealPercent = getEffectiveStealPercent(attackerTokenId, protectionLevel);
        result.effectiveStealPercent = effectiveStealPercent;

        PreviewResultV6 memory stealPreview = farming.previewStealV6(
            targetTokenId,
            resourceId,
            effectiveStealPercent,
            roundUpToMinimumOne
        );

        result.pendingAmount = stealPreview.pendingAmount;
        result.stealAmount = stealPreview.stealAmount;

        if (!stealPreview.allowed) {
            result.code = stealPreview.code;
            result.allowed = false;
            return result;
        }

        result.code = V6StatusCode.OK;
        result.allowed = true;
    }

    function previewExecuteAttack(
        uint256 targetTokenId,
        uint256 attackIndex
    ) external view returns (PreviewResultV6 memory result) {
        if (attackIndex >= attacksByTarget[targetTokenId].length) {
            result.code = V6StatusCode.INVALID_INPUT;
            return result;
        }

        Attack memory atk = attacksByTarget[targetTokenId][attackIndex];
        result.attackerTokenId = atk.attackerTokenId;

        if (atk.executed) {
            result.code = V6StatusCode.ATTACK_ALREADY_EXECUTED;
            return result;
        }

        if (atk.cancelled) {
            result.code = V6StatusCode.INVALID_INPUT;
            return result;
        }

        if (block.timestamp < atk.endTime) {
            result.code = V6StatusCode.ATTACK_NOT_READY;
            result.secondsRemaining = atk.endTime - block.timestamp;
            return result;
        }

        uint256 protectionLevel = _getProtectionLevelSafe(targetTokenId);
        uint256 effectiveStealPercent = getEffectiveStealPercent(atk.attackerTokenId, protectionLevel);

        PreviewResultV6 memory stealPreview = farming.previewStealV6(
            targetTokenId,
            atk.resource,
            effectiveStealPercent,
            roundUpToMinimumOne
        );

        result.protectionLevel = protectionLevel;
        result.effectiveStealPercent = effectiveStealPercent;
        result.pendingAmount = stealPreview.pendingAmount;
        result.stealAmount = stealPreview.stealAmount;
        result.code = stealPreview.code;
        result.allowed = stealPreview.allowed;
    }

    /* =========================================================
                               VIEWS
       ========================================================= */

    function canAttackTarget(
        address attacker,
        uint256 targetTokenId
    ) external view returns (bool) {
        if (attacker == address(0)) return false;
        if (!_tokenExists(targetTokenId)) return false;
        if (!_isRevealed(targetTokenId)) return false;

        uint64 dayKey = _currentDay();
        if (attacksCountByDay[attacker][dayKey] >= MAX_ATTACKS_PER_DAY) return false;
        if (_hasActiveAttack(targetTokenId)) return false;

        return true;
    }

    function getRemainingAttacksToday(address attacker) external view returns (uint8) {
        uint64 dayKey = _currentDay();
        uint8 used = attacksCountByDay[attacker][dayKey];
        return used >= MAX_ATTACKS_PER_DAY ? 0 : MAX_ATTACKS_PER_DAY - used;
    }

    function getAttackTime(uint256 attackerTokenId, uint256 targetTokenId) public view returns (uint256) {
        if (!_tokenExists(attackerTokenId) || !_tokenExists(targetTokenId)) {
            return 0;
        }
        if (!_isRevealed(attackerTokenId) || !_isRevealed(targetTokenId)) {
            return 0;
        }

        uint256 dist = _distance(attackerTokenId, targetTokenId);
        return dist * DISTANCE_FACTOR;
    }

    function getEffectiveStealPercent(
        uint256 attackerTokenId,
        uint256 protectionLevel
    ) public view returns (uint256) {
        uint256 result = BASE_STEAL_BPS;

        if (hasPirateBoost(attackerTokenId)) {
            result += PIRATE_BOOST_BONUS_BPS;
        }

        uint256 protectionPenalty = protectionLevel * 100; // 1 Level = -1%
        if (protectionPenalty >= result) {
            result = MIN_STEAL_BPS;
        } else {
            result -= protectionPenalty;
        }

        if (result > MAX_STEAL_BPS) result = MAX_STEAL_BPS;
        if (result < MIN_STEAL_BPS) result = MIN_STEAL_BPS;

        return result;
    }

    function hasPirateBoost(uint256 tokenId) public view returns (bool) {
        return pirateBoostExpiry[tokenId] >= block.timestamp;
    }

    function getPirateBoostExpiry(uint256 tokenId) external view returns (uint256) {
        return pirateBoostExpiry[tokenId];
    }

    function getAttackCount(uint256 targetTokenId) external view returns (uint256) {
        return attacksByTarget[targetTokenId].length;
    }

    function getAttack(uint256 targetTokenId, uint256 index) external view returns (Attack memory) {
        return attacksByTarget[targetTokenId][index];
    }

    /* =========================================================
                              INTERNAL
       ========================================================= */

    function _distributePitronePayment(address from, uint256 totalCost) internal {
        uint256 toPitronePool = (totalCost * pitronePoolShare) / RATE_DENOMINATOR;
        uint256 toInpiPool = (totalCost * inpiPoolShare) / RATE_DENOMINATOR;
        uint256 toTreasury = totalCost - toPitronePool - toInpiPool;

        if (toPitronePool > 0) {
            bool ok1 = IERC20Minimal(pitroneToken).transferFrom(from, pitronePool, toPitronePool);
            if (!ok1) revert PaymentTransferFailed();
        }

        if (toInpiPool > 0) {
            bool ok2 = IERC20Minimal(pitroneToken).transferFrom(from, inpiPool, toInpiPool);
            if (!ok2) revert PaymentTransferFailed();
        }

        if (toTreasury > 0) {
            bool ok3 = IERC20Minimal(pitroneToken).transferFrom(from, treasury, toTreasury);
            if (!ok3) revert PaymentTransferFailed();
        }
    }

    function _distance(uint256 tokenIdA, uint256 tokenIdB) internal view returns (uint256) {
        (uint256 rowA, uint256 colA) = inpinityNFT.getBlockPosition(tokenIdA);
        (uint256 rowB, uint256 colB) = inpinityNFT.getBlockPosition(tokenIdB);

        uint256 dRow = rowA > rowB ? rowA - rowB : rowB - rowA;
        uint256 dCol = colA > colB ? colA - colB : colB - colA;

        return dRow + dCol;
    }

    function _hasActiveAttack(uint256 targetTokenId) internal view returns (bool) {
        uint256 len = attacksByTarget[targetTokenId].length;
        for (uint256 i = 0; i < len; i++) {
            Attack memory atk = attacksByTarget[targetTokenId][i];
            if (!atk.executed && !atk.cancelled && block.timestamp < atk.endTime) {
                return true;
            }
        }
        return false;
    }

    function _getProtectionLevelSafe(uint256 tokenId) internal view returns (uint256) {
        try mercenary.getProtectionLevel(tokenId) returns (uint256 level) {
            return level;
        } catch {
            return 0;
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

    function _currentDay() internal view returns (uint64) {
        return uint64(block.timestamp / 1 days);
    }

    function _validatePoolShares(
        uint256 _pitronePoolShare,
        uint256 _inpiPoolShare,
        uint256 _treasuryShare
    ) internal pure {
        if (_pitronePoolShare + _inpiPoolShare + _treasuryShare != RATE_DENOMINATOR) {
            revert InvalidPoolConfig();
        }
    }
}