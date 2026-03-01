// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract PitroneToken is ERC20, Ownable {
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    
    // Gesamtmenge: 314.159.265.359 PITRONE (wie Pi × 10^11)
    uint256 public constant TOTAL_SUPPLY = 314159265359 * 10**18;
    
    // Umtauschverhältnis (dynamisch optimierbar)
    uint256 public exchangeRate = 100; // 1 INPI = 100 PITRONE (Startwert)
    uint256 public constant RATE_DENOMINATOR = 1000;
    
    // Reserves
    uint256 public inpiReserve;
    uint256 public pitroneReserve;
    
    event Exchanged(address indexed user, uint256 inpiAmount, uint256 pitroneAmount);
    event RateUpdated(uint256 newRate, uint256 timestamp);
    
    constructor() ERC20("Pitrone", "PIT") Ownable(msg.sender) {
        _mint(address(this), TOTAL_SUPPLY); // Alle Token gehen erstmal an den Contract
    }
    
    // INPI → PITRONE tauschen
    function exchangeINPI(uint256 inpiAmount) external {
        require(inpiAmount > 0, "Menge muss groesser 0");
        
        // Berechne PITRONE basierend auf aktuellem Kurs
        uint256 pitroneAmount = inpiAmount * exchangeRate;
        require(pitroneAmount <= balanceOf(address(this)), "Nicht genug PITRONE im Pool");
        
        // INPI vom User zum Contract transferieren
        require(INPI.transferFrom(msg.sender, address(this), inpiAmount), "INPI Transfer fehlgeschlagen");
        
        // PITRONE an User senden
        _transfer(address(this), msg.sender, pitroneAmount);
        
        // Reserves aktualisieren
        inpiReserve += inpiAmount;
        pitroneReserve -= pitroneAmount;
        
        // Kurs optimieren (Angebot & Nachfrage)
        _optimizeRate();
        
        emit Exchanged(msg.sender, inpiAmount, pitroneAmount);
    }
    
    // PITRONE → INPI tauschen
    function exchangePitrone(uint256 pitroneAmount) external {
        require(pitroneAmount > 0, "Menge muss groesser 0");
        require(balanceOf(msg.sender) >= pitroneAmount, "Nicht genug PITRONE");
        
        // Berechne INPI basierend auf aktuellem Kurs
        uint256 inpiAmount = pitroneAmount / exchangeRate;
        require(inpiAmount > 0, "Zu kleine Menge");
        require(INPI.balanceOf(address(this)) >= inpiAmount, "Nicht genug INPI im Pool");
        
        // PITRONE vom User verbrennen (zum Contract zurueck)
        _transfer(msg.sender, address(this), pitroneAmount);
        
        // INPI an User senden
        require(INPI.transfer(msg.sender, inpiAmount), "INPI Transfer fehlgeschlagen");
        
        // Reserves aktualisieren
        inpiReserve -= inpiAmount;
        pitroneReserve += pitroneAmount;
        
        // Kurs optimieren
        _optimizeRate();
        
        emit Exchanged(msg.sender, inpiAmount, pitroneAmount);
    }
    
    // Kurs automatisch optimieren (basierend auf Reserven)
    function _optimizeRate() internal {
        // Mathematisches Optimum: (INPI Reserve / PITRONE Reserve) * 1000
        if (pitroneReserve > 0 && inpiReserve > 0) {
            uint256 optimalRate = (inpiReserve * RATE_DENOMINATOR) / pitroneReserve;
            
            // Sanfte Anpassung (max 5% Änderung)
            if (optimalRate > exchangeRate) {
                uint256 increase = (optimalRate - exchangeRate) / 20; // Max 5% pro Trade
                exchangeRate += increase;
            } else if (optimalRate < exchangeRate) {
                uint256 decrease = (exchangeRate - optimalRate) / 20; // Max 5% pro Trade
                exchangeRate -= decrease;
            }
            
            // Mindestkurs sichern
            if (exchangeRate < 10) exchangeRate = 10;
            if (exchangeRate > 1000) exchangeRate = 1000;
            
            emit RateUpdated(exchangeRate, block.timestamp);
        }
    }
    
    // Owner kann Initial-Liquidität bereitstellen
    function addLiquidity(uint256 inpiAmount, uint256 pitroneAmount) external onlyOwner {
        require(INPI.transferFrom(msg.sender, address(this), inpiAmount), "INPI Transfer fehlgeschlagen");
        require(pitroneAmount <= balanceOf(address(this)), "Nicht genug PITRONE");
        
        inpiReserve += inpiAmount;
        
        // PITRONE aus der Reserve nehmen
        _transfer(address(this), address(0xdead), pitroneAmount); // Verbrennen für Liquidität
        
        emit RateUpdated(exchangeRate, block.timestamp);
    }
    
    // Aktuellen Kurs anzeigen (1 INPI = ? PITRONE)
    function getRate() external view returns (uint256) {
        return exchangeRate;
    }
    
    // Verfügbare PITRONE im Pool
    function availablePitrone() external view returns (uint256) {
        return balanceOf(address(this));
    }
    
    // Verfügbare INPI im Pool
    function availableINPI() external view returns (uint256) {
        return INPI.balanceOf(address(this));
    }
}