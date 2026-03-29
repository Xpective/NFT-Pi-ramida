const hre = require("hardhat");

async function main() {
  const MercenaryV4 = await hre.ethers.getContractFactory("MercenaryV4");

  const mercenary = await MercenaryV4.deploy(
    "0x277a0D5864293C78d7387C54B48c35D5E9578Ab1", // NFT
    "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b", // ResourceToken
    "0x232FB12582ac10d5fAd97e9ECa22670e8Ba67d0D", // INPI
    "0xe0634dA5958cDBb7d9C95366d14dF430A64D9204"  // Treasury
  );

  await mercenary.deployed();

  console.log("MercenaryV4 deployed to:", mercenary.address);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});