const hre = require("hardhat");

async function main() {
  console.log("🌾 Deploye FarmingV1 (neue NFT-Adresse)...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const FarmingV1 = await hre.ethers.getContractFactory("FarmingV1");
  const farming = await FarmingV1.deploy(nftAddress);
  await farming.deployed();
  console.log("✅ FarmingV1 deployed unter:", farming.address);
}

main().catch(console.error);