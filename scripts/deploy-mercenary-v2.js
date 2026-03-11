const hre = require("hardhat");

async function main() {
  console.log("🛡️ Deploye MercenaryV2...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const MercenaryV2 = await hre.ethers.getContractFactory("MercenaryV2");
  const mercenary = await MercenaryV2.deploy(nftAddress);
  await mercenary.deployed();
  console.log("✅ MercenaryV2 deployed unter:", mercenary.address);
}

main().catch(console.error);