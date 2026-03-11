const hre = require("hardhat");

async function main() {
  console.log("🏴‍☠️ Deploye PiratesV1...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const farmingAddress = "0xd9722fB6e9b8e71399A970d4e8F4D628C532E94f";
  const PiratesV1 = await hre.ethers.getContractFactory("PiratesV1");
  const pirates = await PiratesV1.deploy(nftAddress, farmingAddress);
  await pirates.deployed();
  console.log("✅ PiratesV1 deployed unter:", pirates.address);
}

main().catch(console.error);