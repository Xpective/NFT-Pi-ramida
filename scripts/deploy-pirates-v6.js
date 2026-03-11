require("dotenv").config();
const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying PiratesV6 with:", deployer.address);

  const nftAddress = process.env.NFT_ADDRESS;
  const farmingV6Address = process.env.FARMING_V6_ADDRESS;
  const mercenaryAddress = process.env.MERCENARY_V2_ADDRESS;
  const pitroneAddress = process.env.PITRONE_ADDRESS;
  const treasuryAddress = process.env.TREASURY_ADDRESS;
  const pitronePoolAddress = process.env.PITRONE_POOL_ADDRESS;
  const inpiPoolAddress = process.env.INPI_POOL_ADDRESS;

  if (
    !nftAddress ||
    !farmingV6Address ||
    !mercenaryAddress ||
    !pitroneAddress ||
    !treasuryAddress ||
    !pitronePoolAddress ||
    !inpiPoolAddress
  ) {
    throw new Error("Missing env values for PiratesV6 deploy.");
  }

  const PiratesV6 = await hre.ethers.getContractFactory("PiratesV6");

  const pirates = await PiratesV6.deploy(
    nftAddress,
    farmingV6Address,
    mercenaryAddress,
    pitroneAddress,
    treasuryAddress,
    pitronePoolAddress,
    inpiPoolAddress
  );

  await pirates.deployed();

  console.log("PiratesV6 deployed to:", pirates.address);
  console.log("Done.");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});