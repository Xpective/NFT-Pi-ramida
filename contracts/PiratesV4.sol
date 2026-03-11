// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IInpinityNFT {
    function ownerOf(uint256 tokenId) external view returns (address);
    function calculateDistance(uint256 tokenId1, uint256 tokenId2) external view returns (uint256);
}

interface IFarmingV4 {
    function stealResources(uint256 targetTokenId, address attacker, uint8 resourceId, uint256 percent) external returns (uint256);
}

interface IMercenaryV2 {
    function getProtectionLevel(uint256 tokenId) external view returns (uint256);
}

contract PiratesV4 is Ownable {
    // ============ CONSTANTS ============
    uint256 public constant MAX_ATTACKS_PER_DAY = 3;              // 3 Angriffe pro 24h
    uint256 public constant MAX_STEAL_PERCENT = 500;              // 5% ohne Boost
    uint256 public constant BOOSTED_STEAL_PERCENT = 1000;         // 10% mit Boost
    uint256 public constant PITRONE_BOOST_PRICE_PER_DAY = 10 * 10**18; // 10 Pitrone pro Tag
    uint256 public constant MAX_BOOST_DAYS = 7;                   // Maximal 7 Tage Boost
    uint256 public constant DISTANCE_FACTOR = 1 hours;            // 1 Stunde Basis pro 100 Distanz

    // ============ STATE VARIABLES ============
    
    IInpinityNFT public immutable inpinityNFT;
    IFarmingV4 public farming;
    IMercenaryV2 public immutable mercenary;
    IERC20 public immutable pitroneToken;
    address public immutable treasury;
    
    // Attack-Struktur
    struct Attack {
        address attacker;
        uint256 attackerTokenId;
        uint256 targetTokenId;
        uint256 startTime;
        uint256 endTime;
        uint8 resource;
        bool executed;
    }
    
    // targetTokenId => attackIndex => Attack
    mapping(uint256 => mapping(uint256 => Attack)) public attacks;
    mapping(uint256 => uint256) public attackCounter;           // targetTokenId => Anzahl Angriffe
    
    // Piraten-Boost
    mapping(uint256 => uint256) public pirateBoostExpiry;       // tokenId => expiry timestamp
    
    // Attack-Limits: attacker => day => count
    mapping(address => mapping(uint64 => uint8)) public attacksCountByDay;
    mapping(address => mapping(uint256 => uint64)) public lastDayAttackedTarget; // attacker => targetTokenId => day

    // ============ EVENTS ============
    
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
    
    event PirateBoostBought(
        uint256 indexed tokenId,
        address indexed owner,
        uint256 daysAmount,
        uint256 cost,
        uint256 newExpiry
    );
    
    event FarmingContractUpdated(address indexed newContract);

    // ============ MODIFIERS ============
    
    modifier onlyNFTOwner(uint256 tokenId) {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Not NFT owner");
        _;
    }
    
    modifier notAttackingSelf(uint256 attackerTokenId, uint256 targetTokenId) {
        require(attackerTokenId != targetTokenId, "Cannot attack yourself");
        _;
    }
    
    modifier withinAttackLimit(address attacker) {
        uint64 today = uint64(block.timestamp / 1 days);
        require(attacksCountByDay[attacker][today] < MAX_ATTACKS_PER_DAY, "Daily attack limit reached");
        _;
    }

    // ============ CONSTRUCTOR ============
    
    constructor(
        address _inpinityNFT,
        address _farming,
        address _mercenary,
        address _pitroneToken,
        address _treasury
    ) Ownable(msg.sender) {
        require(_inpinityNFT != address(0), "Invalid NFT address");
        require(_farming != address(0), "Invalid Farming address");
        require(_mercenary != address(0), "Invalid Mercenary address");
        require(_pitroneToken != address(0), "Invalid Pitrone address");
        require(_treasury != address(0), "Invalid treasury address");
        
        inpinityNFT = IInpinityNFT(_inpinityNFT);
        farming = IFarmingV4(_farming);
        mercenary = IMercenaryV2(_mercenary);
        pitroneToken = IERC20(_pitroneToken);
        treasury = _treasury;
    }

    // ============ INTERNAL FUNCTIONS ============
    
    function _hasPirateBoost(uint256 tokenId) internal view returns (bool) {
        return pirateBoostExpiry[tokenId] > block.timestamp;
    }
    
    function _canAttackTarget(address attacker, uint256 targetTokenId) internal view returns (bool) {
        uint64 today = uint64(block.timestamp / 1 days);
        return lastDayAttackedTarget[attacker][targetTokenId] != today;
    }
    
    function _updateAttackCount(address attacker) internal {
        uint64 today = uint64(block.timestamp / 1 days);
        attacksCountByDay[attacker][today]++;
    }
    
    function _updateLastAttackedTarget(address attacker, uint256 targetTokenId) internal {
        uint64 today = uint64(block.timestamp / 1 days);
        lastDayAttackedTarget[attacker][targetTokenId] = today;
    }

    // ============ BOOST FUNCTIONS ============
    
    function buyPirateBoost(uint256 tokenId, uint256 daysAmount) external onlyNFTOwner(tokenId) {
        require(daysAmount > 0 && daysAmount <= MAX_BOOST_DAYS, "Invalid days amount");
        
        uint256 cost = daysAmount * PITRONE_BOOST_PRICE_PER_DAY;
        require(pitroneToken.transferFrom(msg.sender, treasury, cost), "Pitrone transfer failed");
        
        uint256 newExpiry;
        if (pirateBoostExpiry[tokenId] <= block.timestamp) {
            newExpiry = block.timestamp + daysAmount * 1 days;
        } else {
            newExpiry = pirateBoostExpiry[tokenId] + daysAmount * 1 days;
        }
        
        pirateBoostExpiry[tokenId] = newExpiry;
        
        emit PirateBoostBought(tokenId, msg.sender, daysAmount, cost, newExpiry);
    }
    
    function getAttackTime(uint256 attackerTokenId, uint256 targetTokenId) public view returns (uint256) {
        uint256 distance = inpinityNFT.calculateDistance(attackerTokenId, targetTokenId);
        
        // Basiszeit: 1 Stunde pro 100 Distanz-Einheiten
        uint256 time = (distance * DISTANCE_FACTOR) / 100;
        
        // Minimum 1 Stunde
        if (time < 1 hours) {
            time = 1 hours;
        }
        
        // Mit Boost: Zeit wird halbiert
        if (_hasPirateBoost(attackerTokenId)) {
            time = time / 2;
        }
        
        return time;
    }
    
    function getEffectiveStealPercent(uint256 attackerTokenId, uint256 protectionLevel) public view returns (uint256) {
        if (protectionLevel > 0) return 0; // Geschützt = keine Beute
        
        if (_hasPirateBoost(attackerTokenId)) {
            return BOOSTED_STEAL_PERCENT; // 10% mit Boost
        } else {
            return MAX_STEAL_PERCENT;     // 5% ohne Boost
        }
    }

    // ============ ATTACK FUNCTIONS ============
    
    function startAttack(
        uint256 attackerTokenId,
        uint256 targetTokenId,
        uint8 resource
    ) external onlyNFTOwner(attackerTokenId) notAttackingSelf(attackerTokenId, targetTokenId) withinAttackLimit(msg.sender) {
        
        require(_canAttackTarget(msg.sender, targetTokenId), "Already attacked this target today");
        
        uint256 attackTime = getAttackTime(attackerTokenId, targetTokenId);
        uint256 endTime = block.timestamp + attackTime;
        uint256 attackIndex = attackCounter[targetTokenId]++;
        
        attacks[targetTokenId][attackIndex] = Attack({
            attacker: msg.sender,
            attackerTokenId: attackerTokenId,
            targetTokenId: targetTokenId,
            startTime: block.timestamp,
            endTime: endTime,
            resource: resource,
            executed: false
        });
        
        _updateAttackCount(msg.sender);
        _updateLastAttackedTarget(msg.sender, targetTokenId);
        
        emit AttackStarted(
            attackIndex,
            msg.sender,
            targetTokenId,
            attackerTokenId,
            resource,
            block.timestamp,
            endTime
        );
    }
    
    function executeAttack(uint256 targetTokenId, uint256 attackIndex) external {
        Attack storage attack = attacks[targetTokenId][attackIndex];
        
        require(attack.attacker != address(0), "Attack does not exist");
        require(!attack.executed, "Attack already executed");
        require(block.timestamp >= attack.endTime, "Attack not ready yet");
        
        attack.executed = true;
        
        // Hole Schutzlevel
        uint256 protectionLevel = mercenary.getProtectionLevel(attack.targetTokenId);
        
        // Berechne effektiven Diebstahl-Prozentsatz
        uint256 effectivePercent = getEffectiveStealPercent(attack.attackerTokenId, protectionLevel);
        
        uint256 stolenAmount = 0;
        
        // Führe Diebstahl durch (wenn nicht geschützt)
        if (effectivePercent > 0) {
            stolenAmount = farming.stealResources(
                attack.targetTokenId,
                attack.attacker,
                attack.resource,
                effectivePercent
            );
        }
        
        emit AttackExecuted(
            attackIndex,
            attack.attacker,
            attack.targetTokenId,
            attack.resource,
            protectionLevel,
            effectivePercent,
            stolenAmount
        );
    }

    // ============ VIEW FUNCTIONS ============
    
    function getAttack(uint256 targetTokenId, uint256 index) external view returns (Attack memory) {
        return attacks[targetTokenId][index];
    }
    
    function getAttackCount(uint256 targetTokenId) external view returns (uint256) {
        return attackCounter[targetTokenId];
    }
    
    function getRemainingAttacksToday(address attacker) external view returns (uint8) {
        uint64 today = uint64(block.timestamp / 1 days);
        uint8 used = attacksCountByDay[attacker][today];
        
        if (used >= MAX_ATTACKS_PER_DAY) return 0;
        
        // Sicherstellen dass MAX_ATTACKS_PER_DAY nicht größer als 255 ist
        require(MAX_ATTACKS_PER_DAY <= type(uint8).max, "MAX_ATTACKS_PER_DAY too high");
        
        return uint8(MAX_ATTACKS_PER_DAY) - used;
    }
    
    function canAttackTarget(address attacker, uint256 targetTokenId) external view returns (bool) {
        return _canAttackTarget(attacker, targetTokenId);
    }
    
    function hasPirateBoost(uint256 tokenId) external view returns (bool) {
        return _hasPirateBoost(tokenId);
    }
    
    function getPirateBoostExpiry(uint256 tokenId) external view returns (uint256) {
        return pirateBoostExpiry[tokenId];
    }

    // ============ ADMIN FUNCTIONS ============
    
    function setFarmingContract(address _farming) external onlyOwner {
        require(_farming != address(0), "Invalid address");
        farming = IFarmingV4(_farming);
        emit FarmingContractUpdated(_farming);
    }
}