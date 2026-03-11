// scripts/deploy-resource-token.js
const hre = require("hardhat");

async function main() {
  console.log("📦 Deploye ResourceToken...");
  const ResourceToken = await hre.ethers.getContractFactory("ResourceToken");
  const token = await ResourceToken.deploy();
  await token.deployed();
  console.log("✅ ResourceToken deployed unter:", token.address);
}

main().catch(console.error);