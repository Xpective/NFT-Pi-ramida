// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "./InpinityNFT.sol";
import "./FarmingV1.sol";

contract PiratesV1 is Ownable {
    InpinityNFT public inpinityNFT;
    FarmingV1 public farming;
    
    struct Attack {
        address attacker;
        uint256 targetTokenId;
        uint256 startTime;
        uint256 endTime;
        FarmingV1.Resource resource;
        bool executed;
    }
    
    mapping(uint256 => Attack[]) public attacks;
    mapping(address => uint256) public lastAttackTime;
    
    event AttackStarted(uint256 indexed attackId, address indexed attacker, uint256 targetTokenId, uint256 endTime);
    event AttackExecuted(uint256 indexed attackId, address indexed attacker, uint256 stolenAmount);
    
    constructor(address _inpinityNFT, address _farming) Ownable(msg.sender) {
        inpinityNFT = InpinityNFT(_inpinityNFT);
        farming = FarmingV1(_farming);
    }
    
    // Distanz zwischen zwei Blöcken berechnen
    function calculateDistance(uint256 tokenId1, uint256 tokenId2) public view returns (uint256) {
        (uint256 row1, uint256 col1) = inpinityNFT.getBlockPosition(tokenId1);
        (uint256 row2, uint256 col2) = inpinityNFT.getBlockPosition(tokenId2);
        
        // Euklidische Distanz in der Pyramide
        uint256 dr = row1 > row2 ? row1 - row2 : row2 - row1;
        uint256 dc = col1 > col2 ? col1 - col2 : col2 - col1;
        
        uint256 distanceSquared = dr * dr + dc * dc;
        
        // Quadratwurzel (approximiert)
        uint256 distance = 0;
        while (distance * distance < distanceSquared) {
            distance++;
        }
        
        return distance;
    }
    
    // Angriffszeit basierend auf Distanz
    function getAttackTime(uint256 attackerTokenId, uint256 targetTokenId) public view returns (uint256) {
        uint256 distance = calculateDistance(attackerTokenId, targetTokenId);
        uint256 baseTime = distance * 1 minutes;
        
        // Symmetrische Blöcke sind 50% schneller
        (uint256 row, uint256 col) = inpinityNFT.getBlockPosition(attackerTokenId);
        bool isSymmetric = (col == (2 * row - col));
        
        if (isSymmetric) {
            baseTime = baseTime * 50 / 100; // 50% der Zeit
        }
        
        return baseTime;
    }
    
    // Angriff starten
    function startAttack(uint256 attackerTokenId, uint256 targetTokenId, FarmingV1.Resource resource) external {
        require(inpinityNFT.ownerOf(attackerTokenId) == msg.sender, "Nicht dein Angreifer-Block");
        require(inpinityNFT.ownerOf(targetTokenId) != msg.sender, "Kann sich nicht selbst angreifen");
        require(block.timestamp >= lastAttackTime[msg.sender] + 1 days, "Nur 1 Angriff pro Tag");
        
        uint256 attackTime = getAttackTime(attackerTokenId, targetTokenId);
        
        attacks[targetTokenId].push(Attack({
            attacker: msg.sender,
            targetTokenId: targetTokenId,
            startTime: block.timestamp,
            endTime: block.timestamp + attackTime,
            resource: resource,
            executed: false
        }));
        
        lastAttackTime[msg.sender] = block.timestamp;
        
        emit AttackStarted(attacks[targetTokenId].length - 1, msg.sender, targetTokenId, block.timestamp + attackTime);
    }
    
    // Angriff ausführen (nach Wartezeit)
    function executeAttack(uint256 targetTokenId, uint256 attackIndex, uint256 protectionLevel) external {
        Attack storage attack = attacks[targetTokenId][attackIndex];
        require(!attack.executed, "Bereits ausgefuehrt");
        require(block.timestamp >= attack.endTime, "Angriff noch nicht beendet");
        require(attack.attacker == msg.sender, "Nur Angreifer kann ausfuehren");
        
        attack.executed = true;
        
        // Max 9% der Ressourcen klauen
        uint256 maxStealPercent = 9;
        
        // Schutz reduziert die Beute
        uint256 effectiveStealPercent = maxStealPercent * (100 - protectionLevel) / 100;
        
        // Ressourcen vom Farming Contract holen
        uint256 stolen = farming.stealResources(targetTokenId, attack.attacker, attack.resource, effectiveStealPercent);
        
        emit AttackExecuted(attackIndex, attack.attacker, stolen);
    }
}