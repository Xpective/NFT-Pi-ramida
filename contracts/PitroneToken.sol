// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract PitroneToken is ERC20, Ownable {
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    
    uint256 public constant TOTAL_SUPPLY = 314159265359 * 10**18;
    uint256 public exchangeRate = 100;
    uint256 public constant RATE_DENOMINATOR = 1000;
    
    uint256 public inpiReserve;
    // Keine pitroneReserve mehr – wir verwenden balanceOf(address(this))
    
    event Exchanged(address indexed user, uint256 inpiAmount, uint256 pitroneAmount);
    event RateUpdated(uint256 newRate, uint256 timestamp);
    
    constructor() ERC20("Pitrone", "PIT") Ownable(msg.sender) {
        _mint(address(this), TOTAL_SUPPLY);
    }
    
    // INPI → PITRONE
    function exchangeINPI(uint256 inpiAmount) external {
        require(inpiAmount > 0, "Menge muss groesser 0");
        
        uint256 pitroneAmount = inpiAmount * exchangeRate;
        require(pitroneAmount <= balanceOf(address(this)), "Nicht genug PITRONE im Pool");
        
        require(INPI.transferFrom(msg.sender, address(this), inpiAmount), "INPI Transfer fehlgeschlagen");
        
        _transfer(address(this), msg.sender, pitroneAmount);
        
        inpiReserve += inpiAmount;
        
        _optimizeRate();
        
        emit Exchanged(msg.sender, inpiAmount, pitroneAmount);
    }
    
    // PITRONE → INPI
    function exchangePitrone(uint256 pitroneAmount) external {
        require(pitroneAmount > 0, "Menge muss groesser 0");
        require(balanceOf(msg.sender) >= pitroneAmount, "Nicht genug PITRONE");
        
        uint256 inpiAmount = pitroneAmount / exchangeRate;
        require(inpiAmount > 0, "Zu kleine Menge");
        require(INPI.balanceOf(address(this)) >= inpiAmount, "Nicht genug INPI im Pool");
        
        _transfer(msg.sender, address(this), pitroneAmount);
        require(INPI.transfer(msg.sender, inpiAmount), "INPI Transfer fehlgeschlagen");
        
        inpiReserve -= inpiAmount;
        
        _optimizeRate();
        
        emit Exchanged(msg.sender, inpiAmount, pitroneAmount);
    }
    
    // Kursoptimierung basierend auf tatsächlichem PIT-Bestand
    function _optimizeRate() internal {
        uint256 pitroneBalance = balanceOf(address(this));
        if (pitroneBalance > 0 && inpiReserve > 0) {
            uint256 optimalRate = (inpiReserve * RATE_DENOMINATOR) / pitroneBalance;
            
            if (optimalRate > exchangeRate) {
                uint256 increase = (optimalRate - exchangeRate) / 20;
                exchangeRate += increase;
            } else if (optimalRate < exchangeRate) {
                uint256 decrease = (exchangeRate - optimalRate) / 20;
                exchangeRate -= decrease;
            }
            
            if (exchangeRate < 10) exchangeRate = 10;
            if (exchangeRate > 1000) exchangeRate = 1000;
            
            emit RateUpdated(exchangeRate, block.timestamp);
        }
    }
    
    // Liquidität durch Owner (verbrennt PIT)
    function addLiquidity(uint256 inpiAmount, uint256 pitroneAmount) external onlyOwner {
        require(INPI.transferFrom(msg.sender, address(this), inpiAmount), "INPI Transfer fehlgeschlagen");
        require(pitroneAmount <= balanceOf(address(this)), "Nicht genug PITRONE");
        
        inpiReserve += inpiAmount;
        _transfer(address(this), address(0xdead), pitroneAmount); // Verbrennen
        
        emit RateUpdated(exchangeRate, block.timestamp);
    }
    
    function getRate() external view returns (uint256) {
        return exchangeRate;
    }
    
    function availableINPI() external view returns (uint256) {
        return INPI.balanceOf(address(this));
    }
    
    function availablePitrone() external view returns (uint256) {
        return balanceOf(address(this));
    }
}