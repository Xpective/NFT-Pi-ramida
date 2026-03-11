const { ethers } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();

  console.log("Deploying PiratesV5 with:", deployer.address);

  const INPinityNFT = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";

  // Nach Farming-Deploy hier ersetzen
  const FarmingV5Address = "0xe0246dC9c553E9cD741013C21BD217912a9DA0B2";

  const MercenaryV2 = "0xFEa09ccA75dbc63cc8053739A61777Bd13fC6Bc2";
  const PitroneTokenV2 = "0x7240Ec5B3Ba944888E186c74D0f8B4F5F71c9AE8";

  // Hier vorerst dein eigenes Wallet oder Treasury-Wallet eintragen
  const Treasury = deployer.address;

  const PiratesV5 = await ethers.getContractFactory("PiratesV5");
  const pirates = await PiratesV5.deploy(
    INPinityNFT,
    FarmingV5Address,
    MercenaryV2,
    PitroneTokenV2,
    Treasury
  );

  await pirates.deployed();

  console.log("PiratesV5 deployed to:", pirates.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});