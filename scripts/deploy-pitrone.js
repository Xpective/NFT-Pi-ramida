const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye neuen PitroneToken (v2)...");
  const PitroneToken = await hre.ethers.getContractFactory("PitroneToken");
  const pitrone = await PitroneToken.deploy();
  await pitrone.deployed();
  console.log("✅ PitroneToken v2 deployed unter:", pitrone.address);
}

main().catch(console.error);