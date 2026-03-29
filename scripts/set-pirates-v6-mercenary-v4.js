const hre = require("hardhat");

const PIRATES_V6_ADDRESS = "0xc3A9c40fE8664A0aa9243a8DEe27ADf4E4f9e731";
const MERCENARY_V4_ADDRESS = "0x484d4ae1C70c938a4819B04d4b08DCBFf9639094";

const PIRATES_ABI = [
  "function setMercenaryContract(address _mercenary) external"
];

async function main() {
  const [signer] = await hre.ethers.getSigners();

  const pirates = new hre.ethers.Contract(
    PIRATES_V6_ADDRESS,
    PIRATES_ABI,
    signer
  );

  const feeData = await hre.ethers.provider.getFeeData();

  const tx = await pirates.setMercenaryContract(MERCENARY_V4_ADDRESS, {
    gasLimit: 200000,
    maxFeePerGas: feeData.maxFeePerGas
      ? feeData.maxFeePerGas.mul(12).div(10)
      : undefined,
    maxPriorityFeePerGas: feeData.maxPriorityFeePerGas
      ? feeData.maxPriorityFeePerGas.mul(12).div(10)
      : undefined
  });

  console.log("setMercenaryContract tx sent:", tx.hash);
  await tx.wait();

  console.log("PiratesV6 updated to MercenaryV4:", MERCENARY_V4_ADDRESS);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});