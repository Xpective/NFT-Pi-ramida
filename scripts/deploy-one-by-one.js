const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye PiratesV1...");
  console.log("========================");
  
  // HIER die Adresse vom FarmingV1 eintragen (nachdem es deployed ist!)
  const farmingAddress = "0x..."; // ← Nach dem Farming-Deployment hier eintragen!
  
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.2", "gwei"),
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.2", "gwei")
  };
  
  const PiratesV1 = await hre.ethers.getContractFactory("PiratesV1");
  const pirates = await PiratesV1.deploy(
    "0x067295023b2d5Fa563b3ffAC1C28D584e153447f", // InpinityNFT
    farmingAddress,
    gasSettings
  );
  await pirates.deployed();
  
  console.log("✅ PiratesV1:", pirates.address);
}

main().catch(console.error);