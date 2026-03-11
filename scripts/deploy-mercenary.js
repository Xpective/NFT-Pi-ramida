const hre = require("hardhat");

async function main() {
  console.log("🛡️ Deploye MercenaryV1...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const MercenaryV1 = await hre.ethers.getContractFactory("MercenaryV1");
  const mercenary = await MercenaryV1.deploy(nftAddress);
  await mercenary.deployed();
  console.log("✅ MercenaryV1 deployed unter:", mercenary.address);
}

main().catch(console.error);