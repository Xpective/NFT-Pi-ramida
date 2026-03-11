const hre = require("hardhat");

async function main() {
  console.log("\n🏴‍☠️ Deploying PiratesV4 on Base Mainnet");
  console.log("==========================================");
  
  const [deployer] = await hre.ethers.getSigners();
  console.log("📢 Deployer:", deployer.address);
  
  const balance = await deployer.getBalance();
  console.log("💰 Balance:", hre.ethers.utils.formatEther(balance), "ETH");

  // === FARMINGV4 ADRESSE VOM DEPLOYMENT ===
  const FARMING_V4_ADDRESS = "0xa7F093c893aeF7dA632e5Fa23971ad3C00Cc5bEd";
  
  // Adressen der bestehenden Contracts
  const addresses = {
    inpinityNFT: "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1",
    piratesV3: "0xC3544804cea908b8Ac6752B4F47609e1c22DaF5d",
    pitroneToken: "0x7240Ec5B3Ba944888E186c74D0f8B4F5F71c9AE8",
    treasury: "0xcBC1cf1159B4Db5B407684fdE0E9E635E9e3726f"
  };

  console.log("\n📋 Configuration:");
  console.log("FarmingV4 address:", FARMING_V4_ADDRESS);
  console.log(addresses);

  // MercenaryV2 Adresse aus PiratesV3 holen
  console.log("\n🔍 Fetching MercenaryV2 address from PiratesV3...");
  const piratesV3 = await hre.ethers.getContractAt("PiratesV3", addresses.piratesV3);
  const mercenaryV2Address = await piratesV3.mercenary();
  console.log("✅ MercenaryV2 address:", mercenaryV2Address);

  // PiratesV4 deployen
  console.log("\n🏴‍☠️ Deploying PiratesV4...");
  
  const PiratesV4 = await hre.ethers.getContractFactory("PiratesV4");
  const piratesV4 = await PiratesV4.deploy(
    addresses.inpinityNFT,
    FARMING_V4_ADDRESS,
    mercenaryV2Address,
    addresses.pitroneToken,
    addresses.treasury
  );
  
  // Auf Deployment warten (Hardhat v5 Syntax)
  await piratesV4.deployed();
  
  console.log("\n✅ PiratesV4 deployed successfully!");
  console.log("📌 Contract address:", piratesV4.address);
  
  // Transaction Receipt holen
  const deployTx = await piratesV4.deployTransaction.wait();
  console.log("📌 Block number:", deployTx.blockNumber);
  console.log("📌 Transaction:", piratesV4.deployTransaction.hash);

  // Deployment Info speichern
  const fs = require("fs");
  const deploymentInfo = {
    timestamp: new Date().toISOString(),
    network: "baseMainnet",
    deployer: deployer.address,
    farmingV4: FARMING_V4_ADDRESS,
    piratesV4: {
      address: piratesV4.address,
      blockNumber: deployTx.blockNumber,
      txHash: piratesV4.deployTransaction.hash
    },
    addresses: addresses,
    mercenaryV2: mercenaryV2Address
  };
  
  fs.writeFileSync(
    "deployment-piratesV4.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  
  console.log("\n💾 Deployment info saved to deployment-piratesV4.json");
  console.log("\n📋 NEXT STEPS:");
  console.log("1. Run: npx hardhat run scripts/connect-contracts.js --network baseMainnet");
  console.log("2. Run: npx hardhat run scripts/verify-contracts.js --network baseMainnet");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("\n❌ Deployment failed:", error);
    process.exit(1);
  });