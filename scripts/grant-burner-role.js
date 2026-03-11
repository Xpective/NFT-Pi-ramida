const hre = require("hardhat");

async function main() {
  const resourceAddress = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";
  const farmingAddress = "0x852Bce0713aAF409c4412155Ab8CE6191B525C30";

  const ResourceToken = await hre.ethers.getContractAt("ResourceToken", resourceAddress);
  const BURNER_ROLE = await ResourceToken.BURNER_ROLE();

  console.log("⏳ Granting BURNER_ROLE...");
  const tx = await ResourceToken.grantRole(BURNER_ROLE, farmingAddress, { gasLimit: 100000 });
  await tx.wait();
  console.log("✅ BURNER_ROLE granted");
}

main().catch(console.error);