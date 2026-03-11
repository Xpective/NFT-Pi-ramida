const hre = require("hardhat");

async function main() {
  console.log("Deploying FarmingV3...");

  // !!! WICHTIG: Hier die tatsächlichen Adressen deiner bereits deployten Contracts eintragen !!!
  const inpinityNFTAddress = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const resourceTokenAddress = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";

  const FarmingV3 = await hre.ethers.getContractFactory("FarmingV3");
  const farmingV3 = await FarmingV3.deploy(inpinityNFTAddress, resourceTokenAddress);

  // In Ethers v5 wartet man mit .deployed() auf die Bestätigung
  await farmingV3.deployed();

  console.log("FarmingV3 deployed to:", farmingV3.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});