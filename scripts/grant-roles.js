// scripts/grant-roles.js
const hre = require("hardhat");

async function main() {
  const resourceAddress = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";
  const farmingAddress = "0x852Bce0713aAF409c4412155Ab8CE6191B525C30"; // ⬅️ HIER DIE ADRESSE VON FARMINGV2 EINSETZEN (nach Deployment)

  const ResourceToken = await hre.ethers.getContractAt("ResourceToken", resourceAddress);
  const MINTER_ROLE = await ResourceToken.MINTER_ROLE();
  const BURNER_ROLE = await ResourceToken.BURNER_ROLE();

  console.log("⏳ Granting MINTER_ROLE...");
  await ResourceToken.grantRole(MINTER_ROLE, farmingAddress);
  console.log("✅ MINTER_ROLE granted");

  console.log("⏳ Granting BURNER_ROLE...");
  await ResourceToken.grantRole(BURNER_ROLE, farmingAddress);
  console.log("✅ BURNER_ROLE granted");
}

main().catch(console.error);