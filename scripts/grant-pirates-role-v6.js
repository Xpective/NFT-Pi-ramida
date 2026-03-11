require("dotenv").config();
const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Granting role with:", deployer.address);

  const farmingAddress = process.env.FARMING_V6_ADDRESS;
  const piratesAddress = process.env.PIRATES_V6_ADDRESS;

  if (!farmingAddress || !piratesAddress) {
    throw new Error("Missing FARMING_V6_ADDRESS or PIRATES_V6_ADDRESS in .env");
  }

  const PIRATES_ROLE = hre.ethers.utils.keccak256(
    hre.ethers.utils.toUtf8Bytes("PIRATES_ROLE")
  );

  const farming = await hre.ethers.getContractAt("FarmingV6", farmingAddress);

  const hasRoleBefore = await farming.hasRole(PIRATES_ROLE, piratesAddress);
  console.log("Has role before:", hasRoleBefore);

  if (!hasRoleBefore) {
    const tx = await farming.grantRole(PIRATES_ROLE, piratesAddress);
    console.log("Tx sent:", tx.hash);
    await tx.wait();
    console.log("PIRATES_ROLE granted.");
  } else {
    console.log("PiratesV6 already has PIRATES_ROLE.");
  }

  const hasRoleAfter = await farming.hasRole(PIRATES_ROLE, piratesAddress);
  console.log("Has role after:", hasRoleAfter);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});