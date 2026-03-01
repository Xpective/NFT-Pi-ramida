// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./InpinityNFT.sol";

contract MercenaryV1 is Ownable {
    InpinityNFT public inpinityNFT;
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    
    struct Protection {
        uint256 level;      // 0-50 (% Schutz)
        uint256 expiry;     // Wann Schutz endet
        uint256 cost;       // Bezahlte INPI
    }
    
    mapping(uint256 => Protection) public protections;
    
    event ProtectionBought(uint256 indexed tokenId, uint256 level, uint256 expiry, uint256 cost);
    event ProtectionExpired(uint256 indexed tokenId);
    
    constructor(address _inpinityNFT) Ownable(msg.sender) {
        inpinityNFT = InpinityNFT(_inpinityNFT);
    }
    
    // Söldner buchen
    function hireMercenaries(uint256 tokenId, uint256 protectionLevel) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nur Block-Besitzer");
        require(protectionLevel <= 50, "Max 50% Schutz");
        require(protectionLevel > 0, "Mindestens 1% Schutz");
        
        // Kosten: 10 INPI pro 1% Schutz für 3,14 Tage
        uint256 cost = protectionLevel * 10 * 10**18;
        require(INPI.balanceOf(msg.sender) >= cost, "Nicht genug INPI");
        
        // INPI transferieren
        require(INPI.transferFrom(msg.sender, address(this), cost), "Transfer fehlgeschlagen");
        
        // Schutz aktivieren (3,14 Tage = 3 days + 3.36 hours)
        uint256 expiry = block.timestamp + 3.14 days;
        
        protections[tokenId] = Protection({
            level: protectionLevel,
            expiry: expiry,
            cost: cost
        });
        
        emit ProtectionBought(tokenId, protectionLevel, expiry, cost);
    }
    
    // Schutzlevel abfragen (wird von Pirates verwendet)
    function getProtectionLevel(uint256 tokenId) external view returns (uint256) {
        Protection memory protection = protections[tokenId];
        
        if (protection.expiry > block.timestamp) {
            return protection.level;
        }
        
        return 0; // Schutz abgelaufen
    }
    
    // Schutz verlängern
    function extendProtection(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nur Block-Besitzer");
        
        Protection storage protection = protections[tokenId];
        require(protection.expiry > 0, "Kein aktiver Schutz");
        
        uint256 additionalCost = protection.level * 10 * 10**18;
        require(INPI.balanceOf(msg.sender) >= additionalCost, "Nicht genug INPI");
        require(INPI.transferFrom(msg.sender, address(this), additionalCost), "Transfer fehlgeschlagen");
        
        // Um weitere 3,14 Tage verlängern
        protection.expiry += 3.14 days;
        protection.cost += additionalCost;
        
        emit ProtectionBought(tokenId, protection.level, protection.expiry, additionalCost);
    }
    
    // Abgelaufenen Schutz entfernen
    function cleanExpiredProtection(uint256 tokenId) external {
        Protection storage protection = protections[tokenId];
        require(protection.expiry > 0, "Kein Schutz");
        require(protection.expiry <= block.timestamp, "Schutz noch aktiv");
        
        delete protections[tokenId];
        emit ProtectionExpired(tokenId);
    }
    
    // INPI aus dem Contract holen (nur Owner)
    function withdrawINPI() external onlyOwner {
        uint256 balance = INPI.balanceOf(address(this));
        require(balance > 0, "Nichts zu holen");
        INPI.transfer(owner(), balance);
    }
}