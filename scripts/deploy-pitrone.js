const hre = require("hardhat");

async function main() {
  console.log("💰 Deploye PitroneToken...");
  console.log("========================");
  
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.2", "gwei"),
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.2", "gwei")
  };
  
  console.log("\n💰 Deploye PitroneToken...");
  const PitroneToken = await hre.ethers.getContractFactory("PitroneToken");
  const pitrone = await PitroneToken.deploy(gasSettings);
  await pitrone.deployed();
  const pitroneAddress = pitrone.address;
  
  console.log("✅ PitroneToken deployed unter:", pitroneAddress);
  console.log("\n💰 Gesamtmenge: 314.159.265.359 PIT (π × 10¹¹)");
}

main().catch(console.error);