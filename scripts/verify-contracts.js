const hre = require("hardhat");
const farmingDeployment = require("../deployment-farmingV4.json");
const piratesDeployment = require("../deployment-piratesV4.json");

async function main() {
  console.log("\n🔍 Verifying contracts on BaseScan...");
  
  // ==========================================
  // FarmingV4 verifizieren
  // ==========================================
  console.log("\n📦 Verifying FarmingV4...");
  try {
    await hre.run("verify:verify", {
      address: farmingDeployment.farmingV4.address,
      constructorArguments: [
        farmingDeployment.addresses.inpinityNFT,
        farmingDeployment.addresses.resourceToken,
        farmingDeployment.addresses.inpiToken,
        farmingDeployment.addresses.treasury
      ],
    });
    console.log("✅ FarmingV4 verified");
  } catch (error) {
    console.log("⚠️ FarmingV4 verification failed:", error.message);
  }
  
  // ==========================================
  // PiratesV4 verifizieren
  // ==========================================
  console.log("\n🏴‍☠️ Verifying PiratesV4...");
  try {
    await hre.run("verify:verify", {
      address: piratesDeployment.piratesV4.address,
      constructorArguments: [
        piratesDeployment.addresses.inpinityNFT,
        piratesDeployment.farmingV4,
        piratesDeployment.mercenaryV2,
        piratesDeployment.addresses.pitroneToken,
        piratesDeployment.addresses.treasury
      ],
    });
    console.log("✅ PiratesV4 verified");
  } catch (error) {
    console.log("⚠️ PiratesV4 verification failed:", error.message);
  }
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error(error);
    process.exit(1);
  });