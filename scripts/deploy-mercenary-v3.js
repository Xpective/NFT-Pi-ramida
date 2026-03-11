const hre = require("hardhat");

async function main() {
  const NFT_ADDRESS = "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1";
  const RESOURCE_TOKEN_ADDRESS = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";
  const INPI_ADDRESS = "0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D";
  const TREASURY_ADDRESS = "0xe0634dA5958cDBb7d9C95366d14dF430A64D9204";

  const MercenaryV3 = await hre.ethers.getContractFactory("MercenaryV3");
  const mercenary = await MercenaryV3.deploy(
    NFT_ADDRESS,
    RESOURCE_TOKEN_ADDRESS,
    INPI_ADDRESS,
    TREASURY_ADDRESS
  );

  await mercenary.deployed();

  console.log("MercenaryV3 deployed to:", mercenary.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});