// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "./InpinityNFT.sol";
import "./FarmingV3.sol";
import "./MercenaryV2.sol";

contract PiratesV3 is Ownable {
    InpinityNFT public immutable inpinityNFT;
    FarmingV3 public farming;
    MercenaryV2 public immutable mercenary;

    uint256 public constant MAX_STEAL_PERCENT = 50;   // max 50%
    uint256 public constant MAX_ATTACKS_PER_DAY = 3;  // 3 verschiedene Targets pro Tag

    struct Attack {
        address attacker;
        uint256 attackerTokenId;
        uint256 targetTokenId;
        uint256 startTime;
        uint256 endTime;
        uint8 resource;   // 0..9
        bool executed;
    }

    // targetTokenId => Attack[]
    mapping(uint256 => Attack[]) public attacks;

    // wallet => day => count
    mapping(address => mapping(uint64 => uint8)) public attacksCountByDay;

    // wallet => targetTokenId => lastDayAttacked
    mapping(address => mapping(uint256 => uint64)) public lastDayAttackedTarget;

    event AttackStarted(
        uint256 indexed attackIndex,
        address indexed attacker,
        uint256 indexed targetTokenId,
        uint256 attackerTokenId,
        uint8 resource,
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

    constructor(address _inpinityNFT, address _farming, address _mercenary) Ownable(msg.sender) {
        require(_inpinityNFT != address(0) && _farming != address(0) && _mercenary != address(0), "Zero addr");
        inpinityNFT = InpinityNFT(_inpinityNFT);
        farming = FarmingV3(_farming);
        mercenary = MercenaryV2(_mercenary);
    }

    function setFarmingContract(address _farming) external onlyOwner {
        require(_farming != address(0), "Zero addr");
        farming = FarmingV3(_farming);
    }

    function calculateDistance(uint256 tokenId1, uint256 tokenId2) public view returns (uint256) {
        (uint256 row1, uint256 col1) = inpinityNFT.getBlockPosition(tokenId1);
        (uint256 row2, uint256 col2) = inpinityNFT.getBlockPosition(tokenId2);

        uint256 dr = row1 > row2 ? row1 - row2 : row2 - row1;
        uint256 dc = col1 > col2 ? col1 - col2 : col2 - col1;

        uint256 distanceSquared = dr * dr + dc * dc;
        uint256 distance = 0;
        while (distance * distance < distanceSquared) distance++;
        return distance;
    }

    function getAttackTime(uint256 attackerTokenId, uint256 targetTokenId) public view returns (uint256) {
        uint256 distance = calculateDistance(attackerTokenId, targetTokenId);
        uint256 baseTime = distance * 1 minutes;

        // symmetrisch = 50% schneller
        (uint256 row, uint256 col) = inpinityNFT.getBlockPosition(attackerTokenId);
        if (col == (2 * row - col)) baseTime = baseTime / 2;

        return baseTime;
    }

    function startAttack(uint256 attackerTokenId, uint256 targetTokenId, uint8 resource) external {
        require(resource <= 9, "Ungueltige Ressource");
        require(inpinityNFT.ownerOf(attackerTokenId) == msg.sender, "Nicht dein Angreifer-Block");
        require(inpinityNFT.ownerOf(targetTokenId) != msg.sender, "Kann sich nicht selbst angreifen");

        // ✅ nur farming blocks angreifbar
        (, , , bool isActive) = farming.farms(targetTokenId);
        require(isActive, "Target farmt nicht");

        uint64 day = uint64(block.timestamp / 1 days);

        // ✅ max 3 Angriffe/Tag pro Wallet
        require(attacksCountByDay[msg.sender][day] < MAX_ATTACKS_PER_DAY, "Max 3 Angriffe pro Tag");

        // ✅ nicht denselben Target am selben Tag doppelt
        require(lastDayAttackedTarget[msg.sender][targetTokenId] != day, "Diesen Block heute schon angegriffen");

        uint256 attackTime = getAttackTime(attackerTokenId, targetTokenId);
        uint256 endTime = block.timestamp + attackTime;

        attacks[targetTokenId].push(Attack({
            attacker: msg.sender,
            attackerTokenId: attackerTokenId,
            targetTokenId: targetTokenId,
            startTime: block.timestamp,
            endTime: endTime,
            resource: resource,
            executed: false
        }));

        attacksCountByDay[msg.sender][day] += 1;
        lastDayAttackedTarget[msg.sender][targetTokenId] = day;

        emit AttackStarted(attacks[targetTokenId].length - 1, msg.sender, targetTokenId, attackerTokenId, resource, endTime);
    }

    function executeAttack(uint256 targetTokenId, uint256 attackIndex) external {
        require(attackIndex < attacks[targetTokenId].length, "Invalid index");
        Attack storage a = attacks[targetTokenId][attackIndex];

        require(!a.executed, "Bereits ausgefuehrt");
        require(a.attacker == msg.sender, "Nur Angreifer kann ausfuehren");
        require(block.timestamp >= a.endTime, "Angriff noch nicht beendet");

        a.executed = true;

        uint256 protectionLevel = mercenary.getProtectionLevel(targetTokenId); // 0..50
        if (protectionLevel > 50) protectionLevel = 50;

        uint256 effectiveStealPercent = (MAX_STEAL_PERCENT * (100 - protectionLevel)) / 100;
        if (effectiveStealPercent > MAX_STEAL_PERCENT) effectiveStealPercent = MAX_STEAL_PERCENT;

        uint256 stolen = farming.stealResources(
            targetTokenId,
            msg.sender,
            a.resource,
            effectiveStealPercent
        );

        emit AttackExecuted(attackIndex, msg.sender, targetTokenId, a.resource, protectionLevel, effectiveStealPercent, stolen);
    }

    function getAttackCount(uint256 targetTokenId) external view returns (uint256) {
        return attacks[targetTokenId].length;
    }

    function getAttack(uint256 targetTokenId, uint256 index) external view returns (Attack memory) {
        return attacks[targetTokenId][index];
    }
}