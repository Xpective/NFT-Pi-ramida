const hre = require("hardhat");

async function main() {
  console.log("🤝 Deploye PartnershipV1...");
  console.log("========================");
  
  const nftAddress = "0x067295023b2d5Fa563b3ffAC1C28D584e153447f";
  const farmingAddress = "0x8d76e0F0c1eFbb6C2cf192567095a759363b4BdA";
  
  console.log("\n📋 Verwendete Adressen:");
  console.log("InpinityNFT:", nftAddress);
  console.log("FarmingV1:  ", farmingAddress);
  
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.2", "gwei"),
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.2", "gwei")
  };
  
  console.log("\n🤝 Deploye PartnershipV1...");
  const PartnershipV1 = await hre.ethers.getContractFactory("PartnershipV1");
  const partnership = await PartnershipV1.deploy(nftAddress, farmingAddress, gasSettings);
  await partnership.deployed();
  const partnershipAddress = partnership.address;
  
  console.log("✅ PartnershipV1 deployed unter:", partnershipAddress);
}

main().catch(console.error);