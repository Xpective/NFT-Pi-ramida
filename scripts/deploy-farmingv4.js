const hre = require("hardhat");

async function main() {
  console.log("\n🚀 Deploying FarmingV4 on Base Mainnet");
  console.log("==========================================");
  
  const [deployer] = await hre.ethers.getSigners();
  console.log("📢 Deployer:", deployer.address);
  
  const balance = await deployer.getBalance();
  console.log("💰 Balance:", hre.ethers.utils.formatEther(balance), "ETH");

  // Adressen der bestehenden Contracts
  const addresses = {
    inpinityNFT: "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1",
    resourceToken: "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b",
    inpiToken: "0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D",
    treasury: "0xcBC1cf1159B4Db5B407684fdE0E9E635E9e3726f"
  };

  console.log("\n📋 Configuration:");
  console.log(addresses);

  // FarmingV4 deployen
  console.log("\n📦 Deploying FarmingV4...");
  
  const FarmingV4 = await hre.ethers.getContractFactory("FarmingV4");
  const farmingV4 = await FarmingV4.deploy(
    addresses.inpinityNFT,
    addresses.resourceToken,
    addresses.inpiToken,
    addresses.treasury
  );
  
  // FÜR HARDHAT V5: Auf Deployment warten
  await farmingV4.deployed();
  
  console.log("\n✅ FarmingV4 deployed successfully!");
  console.log("📌 Contract address:", farmingV4.address);
  
  // Transaction Receipt holen
  const deployTx = await farmingV4.deployTransaction.wait();
  console.log("📌 Block number:", deployTx.blockNumber);
  console.log("📌 Transaction:", farmingV4.deployTransaction.hash);

  // Deployment Info speichern
  const fs = require("fs");
  const deploymentInfo = {
    timestamp: new Date().toISOString(),
    network: "baseMainnet",
    deployer: deployer.address,
    farmingV4: {
      address: farmingV4.address,
      blockNumber: deployTx.blockNumber,
      txHash: farmingV4.deployTransaction.hash
    },
    addresses: addresses
  };
  
  fs.writeFileSync(
    "deployment-farmingV4.json",
    JSON.stringify(deploymentInfo, null, 2)
  );
  
  console.log("\n💾 Deployment info saved to deployment-farmingV4.json");
  console.log("\n📋 NEXT STEPS:");
  console.log("1. Save this address for PiratesV4 deployment:", farmingV4.address);
  console.log("2. Run: npx hardhat run scripts/deploy-piratesV4.js --network baseMainnet");
}

main()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("\n❌ Deployment failed:", error);
    process.exit(1);
  });