const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deploying FarmingV5 with:", deployer.address);

  const INPinityNFT = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const ResourceToken = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";
  const INPI = "0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D";

  // Hier vorerst dein eigenes Wallet oder Treasury-Wallet eintragen
  const Treasury = deployer.address;

  const FarmingV5 = await ethers.getContractFactory("FarmingV5");
  const farming = await FarmingV5.deploy(
    INPinityNFT,
    ResourceToken,
    INPI,
    Treasury
  );

  await farming.deployed();

  console.log("FarmingV5 deployed to:", farming.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});