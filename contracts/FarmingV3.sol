// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "./InpinityNFT.sol";
import "./ResourceToken.sol";

contract FarmingV3 is Ownable {
    // ============ CONSTANTS ============
    IERC20 public constant INPI = IERC20(0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D);
    address public constant TREASURY = 0xcBC1cf1159B4Db5B407684fdE0E9E635E9e3726f;

    InpinityNFT public immutable inpinityNFT;
    ResourceToken public immutable resourceToken;

    enum Resource {
        OIL, LEMONS, IRON, GOLD, PLATINUM, COPPER, CRYSTAL, OBSIDIAN, MYSTERIUM, AETHER
    }

    struct Farm {
        uint256 startTime;
        uint256 lastAccrualTime; // <- wichtig: wir accrues nur ganze Tage
        uint256 boostExpiry;
        bool isActive;
    }

    // tokenId => farm
    mapping(uint256 => Farm) public farms;

    // tokenId => resourceId(0..9) => pending amount (unclaimed)
    mapping(uint256 => mapping(uint8 => uint256)) public pending;

    address public piratesContract;
    address public partnershipContract;

    // ============ EVENTS ============
    event FarmStarted(uint256 indexed tokenId, uint256 startTime);
    event FarmStopped(uint256 indexed tokenId, uint256 time);

    event ResourcesClaimed(uint256 indexed tokenId, uint256[] resourceIds, uint256[] amounts);
    event ResourcesStolen(uint256 indexed targetTokenId, address indexed attacker, uint8 resourceId, uint256 amount);

    event BoostBought(uint256 indexed tokenId, uint256 daysAmount, uint256 cost, uint256 newExpiry);

    event PiratesContractUpdated(address indexed newContract);
    event PartnershipContractUpdated(address indexed newContract);

    // ============ MODIFIERS ============
    modifier onlyPirates() {
        require(msg.sender == piratesContract, "Nur Pirates darf stehlen");
        _;
    }

    modifier onlyPartnership() {
        require(msg.sender == partnershipContract, "Nur Partnership darf spezial minten");
        _;
    }

    // ============ CONSTRUCTOR ============
    constructor(address _inpinityNFT, address _resourceToken) Ownable(msg.sender) {
        require(_inpinityNFT != address(0) && _resourceToken != address(0), "Zero addr");
        inpinityNFT = InpinityNFT(_inpinityNFT);
        resourceToken = ResourceToken(_resourceToken);
    }

    // ============ ADMIN ============
    function setPiratesContract(address _piratesContract) external onlyOwner {
        require(_piratesContract != address(0), "Zero addr");
        piratesContract = _piratesContract;
        emit PiratesContractUpdated(_piratesContract);
    }

    function setPartnershipContract(address _partnershipContract) external onlyOwner {
        require(_partnershipContract != address(0), "Zero addr");
        partnershipContract = _partnershipContract;
        emit PartnershipContractUpdated(_partnershipContract);
    }

    // ============ FARMING ============
    function startFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        Farm storage f = farms[tokenId];
        require(!f.isActive, "Farmt bereits");

        farms[tokenId] = Farm({
            startTime: block.timestamp,
            lastAccrualTime: block.timestamp,
            boostExpiry: 0,
            isActive: true
        });

        emit FarmStarted(tokenId, block.timestamp);
    }

    function stopFarming(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        Farm storage f = farms[tokenId];
        require(f.isActive, "Farm nicht aktiv");

        _accrue(tokenId);
        _claimInternal(tokenId, msg.sender);

        f.isActive = false;
        emit FarmStopped(tokenId, block.timestamp);
    }

    // ============ PRODUCTION TABLE ============
    function getDailyProduction(uint256 tokenId) public view returns (uint256[10] memory production) {
        InpinityNFT.Rarity rarity = inpinityNFT.calculateRarity(tokenId);

        if (rarity == InpinityNFT.Rarity.BRONZE) {
            production[uint(Resource.OIL)] = 10;
            production[uint(Resource.LEMONS)] = 5;
            production[uint(Resource.IRON)] = 3;
        } else if (rarity == InpinityNFT.Rarity.SILVER) {
            production[uint(Resource.OIL)] = 20;
            production[uint(Resource.LEMONS)] = 10;
            production[uint(Resource.IRON)] = 6;
            production[uint(Resource.GOLD)] = 1;
        } else if (rarity == InpinityNFT.Rarity.GOLD) {
            production[uint(Resource.OIL)] = 30;
            production[uint(Resource.LEMONS)] = 15;
            production[uint(Resource.IRON)] = 9;
            production[uint(Resource.GOLD)] = 2;
            production[uint(Resource.PLATINUM)] = 1;
        } else if (rarity == InpinityNFT.Rarity.PLATINUM) {
            production[uint(Resource.OIL)] = 40;
            production[uint(Resource.LEMONS)] = 20;
            production[uint(Resource.IRON)] = 12;
            production[uint(Resource.GOLD)] = 3;
            production[uint(Resource.PLATINUM)] = 2;
            production[uint(Resource.CRYSTAL)] = 1;
        } else if (rarity == InpinityNFT.Rarity.DIAMOND) {
            production[uint(Resource.OIL)] = 60;
            production[uint(Resource.LEMONS)] = 30;
            production[uint(Resource.IRON)] = 18;
            production[uint(Resource.GOLD)] = 5;
            production[uint(Resource.PLATINUM)] = 3;
            production[uint(Resource.CRYSTAL)] = 2;
            production[uint(Resource.MYSTERIUM)] = 1;

            (uint256 row, ) = inpinityNFT.getBlockPosition(tokenId);
            if (row == 0) {
                production[uint(Resource.AETHER)] = 1;
            }
        }

        // Copper + Obsidian sind partnership-only => bleiben 0 in normaler Produktion
        return production;
    }

    // ============ BOOST ============
    function getBoostMultiplierBps(uint256 tokenId) public view returns (uint256) {
        // 150% = 15000 BPS
        if (block.timestamp < farms[tokenId].boostExpiry) return 15000;
        return 10000;
    }

    function buyBoost(uint256 tokenId, uint256 daysAmount) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        require(daysAmount == 1 || daysAmount == 7, "Nur 1 oder 7 Tage");

        uint256 cost = (daysAmount == 1) ? 100e18 : 500e18;
        require(INPI.transferFrom(msg.sender, TREASURY, cost), "INPI Transfer fehlgeschlagen");

        Farm storage f = farms[tokenId];

        uint256 base = f.boostExpiry > block.timestamp ? f.boostExpiry : block.timestamp;
        f.boostExpiry = base + daysAmount * 1 days;

        emit BoostBought(tokenId, daysAmount, cost, f.boostExpiry);
    }

    // ============ ACCRUE (Pending schreiben!) ============
    function accrue(uint256 tokenId) external {
        _accrue(tokenId);
    }

    function _accrue(uint256 tokenId) internal {
        Farm storage f = farms[tokenId];
        require(f.isActive, "Farm nicht aktiv");

        uint256 last = f.lastAccrualTime;
        if (block.timestamp <= last) return;

        uint256 daysPassed = (block.timestamp - last) / 1 days;
        if (daysPassed == 0) return;

        // lastAccrualTime nur um ganze Tage weiterschieben
        f.lastAccrualTime = last + daysPassed * 1 days;

        uint256[10] memory daily = getDailyProduction(tokenId);
        uint256 multBps = getBoostMultiplierBps(tokenId);

        for (uint8 i = 0; i < 10; i++) {
            uint256 baseAmt = daily[i] * daysPassed;
            if (baseAmt == 0) continue;

            uint256 amt = (baseAmt * multBps) / 10000;
            pending[tokenId][i] += amt;
        }
    }

    // ============ CLAIM ============
    function claimResources(uint256 tokenId) external {
        require(inpinityNFT.ownerOf(tokenId) == msg.sender, "Nicht dein Block");
        Farm storage f = farms[tokenId];
        require(f.isActive, "Farm nicht aktiv");

        _accrue(tokenId);
        _claimInternal(tokenId, msg.sender);
    }

    function _claimInternal(uint256 tokenId, address to) internal {
        // erst zählen wie viele Ressourcen >0
        uint256 count = 0;
        for (uint8 i = 0; i < 10; i++) {
            if (pending[tokenId][i] > 0) count++;
        }
        if (count == 0) return;

        uint256[] memory ids = new uint256[](count);
        uint256[] memory amts = new uint256[](count);

        uint256 idx = 0;
        for (uint8 i = 0; i < 10; i++) {
            uint256 amt = pending[tokenId][i];
            if (amt == 0) continue;

            pending[tokenId][i] = 0;
            ids[idx] = i;
            amts[idx] = amt;
            idx++;
        }

        resourceToken.mintBatch(to, ids, amts);
        emit ResourcesClaimed(tokenId, ids, amts);
    }

    function getPending(uint256 tokenId, uint8 resourceId) external view returns (uint256) {
        require(resourceId <= 9, "Ungueltige Ressource");
        // Achtung: view => zeigt nur gespeichertes pending, nicht "virtuell"
        return pending[tokenId][resourceId];
    }

    function getAllPending(uint256 tokenId) external view returns (uint256[10] memory out) {
        for (uint8 i = 0; i < 10; i++) out[i] = pending[tokenId][i];
        return out;
    }

    // ============ STEAL (nur Pirates) ============
    function stealResources(
        uint256 targetTokenId,
        address attacker,
        uint8 resourceId,
        uint256 percent
    ) external onlyPirates returns (uint256 stolen) {
        require(percent > 0 && percent <= 50, "Prozentsatz 1-50");
        require(resourceId <= 9, "Ungueltige Ressource");
        require(attacker != address(0), "Bad attacker");

        // immer zuerst accrue, damit pending up-to-date ist
        _accrue(targetTokenId);

        uint256 avail = pending[targetTokenId][resourceId];
        require(avail > 0, "Nichts zu stehlen");

        stolen = (avail * percent) / 100;
        require(stolen > 0, "Steal zu klein");

        // pending reduzieren (wichtig, sonst kann man unendlich stehlen)
        pending[targetTokenId][resourceId] = avail - stolen;

        // Beute minten
        resourceToken.mint(attacker, resourceId, stolen);

        emit ResourcesStolen(targetTokenId, attacker, resourceId, stolen);
        return stolen;
    }

    // ============ SPECIAL MINTS (Partnership) ============
    function mintSpecialResource(address to, uint8 resourceId, uint256 amount) external onlyPartnership {
        require(resourceId == 5 || resourceId == 7, "Nur Kupfer (5) oder Obsidian (7)");
        resourceToken.mint(to, resourceId, amount);
    }
}