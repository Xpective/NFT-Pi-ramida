const hre = require("hardhat");

async function main() {
  const PIRATES_V6_ADDRESS = "0xc3A9c40fE8664A0aa9243a8DEe27ADf4E4f9e731";
  const MERCENARY_V3_ADDRESS = "0xC0C81D6625101bE19edEdF6C85a72A1A69DAecbF";

  const abi = [
    "function setMercenaryContract(address _mercenary) external"
  ];

  const [signer] = await hre.ethers.getSigners();
  const pirates = new hre.ethers.Contract(PIRATES_V6_ADDRESS, abi, signer);

  const tx = await pirates.setMercenaryContract(MERCENARY_V3_ADDRESS);
  console.log("setMercenary tx sent:", tx.hash);
  await tx.wait();

  console.log("PiratesV6 updated to MercenaryV3:", MERCENARY_V3_ADDRESS);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
}); 