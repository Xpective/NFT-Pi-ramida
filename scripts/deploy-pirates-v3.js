const hre = require("hardhat");

async function main() {
  console.log("🏴‍☠️ Deploye PiratesV3...");

  const nftAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const farmingAddress = "0xE79445C9ef97B8156BB505D784C0356E54432AD9"; // dein FarmingV3
  const mercenaryAddress = "0xFEa09ccA75dbc63cc8053739A61777Bd13fC6Bc2";

  const PiratesV3 = await hre.ethers.getContractFactory("PiratesV3");
  const pirates = await PiratesV3.deploy(nftAddress, farmingAddress, mercenaryAddress);

  await pirates.deployed();
  console.log("✅ PiratesV3 deployed unter:", pirates.address);

  console.log("\nNEXT STEPS (wichtig!):");
  console.log("1) In FarmingV3: setPiratesContract(PiratesV3_Address)");
  console.log("   -> sonst revertet stealResources (Nur Pirates...)");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});