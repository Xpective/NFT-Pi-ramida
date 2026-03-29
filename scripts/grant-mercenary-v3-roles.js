const hre = require("hardhat");

const RESOURCE_TOKEN_ADDRESS = "0x71E76a6065197acdd1a4d6B736712F80D1Fd3D8b";
const MERCENARY_V4_ADDRESS = "0x484d4ae1C70c938a4819B04d4b08DCBFf9639094";

const RESOURCE_ABI = [
  "function MINTER_ROLE() view returns (bytes32)",
  "function grantRole(bytes32 role, address account) external"
];

async function main() {
  const [signer] = await hre.ethers.getSigners();

  const resource = new hre.ethers.Contract(
    RESOURCE_TOKEN_ADDRESS,
    RESOURCE_ABI,
    signer
  );

  const minterRole = await resource.MINTER_ROLE();

  const feeData = await hre.ethers.provider.getFeeData();

  const tx = await resource.grantRole(minterRole, MERCENARY_V4_ADDRESS, {
    maxFeePerGas: feeData.maxFeePerGas
      ? feeData.maxFeePerGas.mul(12).div(10)
      : undefined,
    maxPriorityFeePerGas: feeData.maxPriorityFeePerGas
      ? feeData.maxPriorityFeePerGas.mul(12).div(10)
      : undefined
  });

  console.log("MINTER tx sent:", tx.hash);
  await tx.wait();
  console.log("MINTER_ROLE granted to:", MERCENARY_V4_ADDRESS);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});