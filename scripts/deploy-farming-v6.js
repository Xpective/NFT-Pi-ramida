require("dotenv").config();
const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  console.log("Deploying FarmingV6 with:", deployer.address);

  const nftAddress = process.env.NFT_ADDRESS;
  const resourceTokenAddress = process.env.RESOURCE_TOKEN_ADDRESS;
  const inpiAddress = process.env.INPI_ADDRESS;
  const treasuryAddress = process.env.TREASURY_ADDRESS;
  const inpiPoolAddress = process.env.INPI_POOL_ADDRESS;
  const pitronePoolAddress = process.env.PITRONE_POOL_ADDRESS;
  const partnershipAddress = process.env.PARTNERSHIP_V2_ADDRESS;

  console.log("NFT_ADDRESS:", nftAddress);
  console.log("RESOURCE_TOKEN_ADDRESS:", resourceTokenAddress);
  console.log("INPI_ADDRESS:", inpiAddress);
  console.log("TREASURY_ADDRESS:", treasuryAddress);
  console.log("INPI_POOL_ADDRESS:", inpiPoolAddress);
  console.log("PITRONE_POOL_ADDRESS:", pitronePoolAddress);
  console.log("PARTNERSHIP_V2_ADDRESS:", partnershipAddress || "(not set)");

  if (
    !nftAddress ||
    !resourceTokenAddress ||
    !inpiAddress ||
    !treasuryAddress ||
    !inpiPoolAddress ||
    !pitronePoolAddress
  ) {
    throw new Error("Missing env values for FarmingV6 deploy.");
  }

  const FarmingV6 = await hre.ethers.getContractFactory("FarmingV6");

  const farming = await FarmingV6.deploy(
    nftAddress,
    resourceTokenAddress,
    inpiAddress,
    treasuryAddress,
    inpiPoolAddress,
    pitronePoolAddress
  );

  await farming.deployed();

  console.log("FarmingV6 deployed to:", farming.address);

  if (partnershipAddress) {
    console.log("Setting partnership contract...");
    const tx = await farming.setPartnershipContract(partnershipAddress);
    await tx.wait();
    console.log("Partnership contract set:", partnershipAddress);
  }

  console.log("Done.");
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});