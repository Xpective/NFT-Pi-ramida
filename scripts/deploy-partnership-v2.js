const hre = require("hardhat");

async function main() {
  console.log("🤝 Deploye PartnershipV2...");
  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const farmingAddress = "0x852Bce0713aAF409c4412155Ab8CE6191B525C30";

  const PartnershipV2 = await hre.ethers.getContractFactory("PartnershipV2");
  const partnership = await PartnershipV2.deploy(nftAddress, farmingAddress);
  await partnership.deployed();
  console.log("✅ PartnershipV2 deployed unter:", partnership.address);
}

main().catch(console.error);