const hre = require("hardhat");
const farmingDeployment = require("../deployment-farmingV4.json");
const piratesDeployment = require("../deployment-piratesV4.json");

async function main() {
  console.log("\n🔗 Connecting contracts after deployment");
  console.log("==========================================");
  
  const [deployer] = await hre.ethers.getSigners();
  console.log("📢 Using account:", deployer.address);

  // ==========================================
  // 1. FarmingV4 mit PiratesV4 verbinden
  // ==========================================
  console.log("\n📦 Setting PiratesContract on FarmingV4...");
  
  const farmingV4 = await hre.ethers.getContractAt(
    "FarmingV4", 
    farmingDeployment.farmingV4.address
  );
  
  const setPiratesTx = await farmingV4.setPiratesContract(
    piratesDeployment.piratesV4.address
  );
  await setPiratesTx.wait();
  console.log("✅ FarmingV4.piratesContract set to:", piratesDeployment.piratesV4.address);

  // ==========================================
  // 2. MINTER_ROLE auf ResourceToken vergeben
  // ==========================================
  console.log("\n🔑 Granting MINTER_ROLE on ResourceToken...");
  
  const MINTER_ROLE = hre.ethers.utils.keccak256(hre.ethers.utils.toUtf8Bytes("MINTER_ROLE"));
  
  const resourceToken = await hre.ethers.getContractAt(
    "IResourceToken", 
    farmingDeployment.addresses.resourceToken
  );
  
  try {
    const grantTx = await resourceToken.grantRole(
      MINTER_ROLE, 
      farmingDeployment.farmingV4.address
    );
    await grantTx.wait();
    console.log("✅ MINTER_ROLE granted to FarmingV4");
  } catch (error) {
    console.log("⚠️ Could not grant MINTER_ROLE - make sure you are the owner of ResourceToken");
    console.log("   Manual step: Call grantRole(MINTER_ROLE,", farmingDeployment.farmingV4.address, ") on ResourceToken");
  }

  // ==========================================
  // 3. PiratesV3 Farming-Adresse aktualisieren
  // ==========================================
  console.log("\n🔄 Updating PiratesV3 farming address...");
  
  const piratesV3 = await hre.ethers.getContractAt(
    "PiratesV3", 
    farmingDeployment.addresses.piratesV3
  );
  
  try {
    const setFarmingTx = await piratesV3.setFarmingContract(
      farmingDeployment.farmingV4.address
    );
    await setFarmingTx.wait();
    console.log("✅ PiratesV3.farming updated to:", farmingDeployment.farmingV4.address);
  } catch (error) {
    console.log("⚠️ Could not update PiratesV3 - make sure you are the owner");
    console.log("   Manual step: Call setFarmingContract(", farmingDeployment.farmingV4.address, ") on PiratesV3");
  }

  // ==========================================
  // Zusammenfassung
  // ==========================================
  console.log("\n📋 DEPLOYMENT SUMMARY");
  console.log("==========================================");
  console.log("FarmingV4:", farmingDeployment.farmingV4.address);
  console.log("FarmingV4 Block:", farmingDeployment.farmingV4.blockNumber);
  console.log("PiratesV4:", piratesDeployment.piratesV4.address);
  console.log("PiratesV4 Block:", piratesDeployment.piratesV4.blockNumber);
  console.log("\n✅ All connections completed!");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("\n❌ Connection failed:", error);
    process.exit(1);
  });