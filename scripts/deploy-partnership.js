const hre = require("hardhat");

async function main() {
  console.log("🤝 Deploye PartnershipV1...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const farmingAddress = "0xd9722fB6e9b8e71399A970d4e8F4D628C532E94f";
  const PartnershipV1 = await hre.ethers.getContractFactory("PartnershipV1");
  const partnership = await PartnershipV1.deploy(nftAddress, farmingAddress);
  await partnership.deployed();
  console.log("✅ PartnershipV1 deployed unter:", partnership.address);
}

main().catch(console.error);