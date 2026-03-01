const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye INPINITY NFT Contract...");
  
  // Deine Merkle Roots aus dem Python-Skript
  const piMerkleRoot = "0x8ddc1d15ba311c23ab1908ce1561ed01bd69673b44ea0225827add0df8e82b34";
  const phiMerkleRoot = "0x57ed6816a3f6a381f72d30346a4c7c591122df1213f6f4cc263f5f9b251afde3";
  
  console.log("📊 Pi Root:", piMerkleRoot);
  console.log("📊 Phi Root:", phiMerkleRoot);
  
  const InpinityNFT = await hre.ethers.getContractFactory("InpinityNFT");
  const contract = await InpinityNFT.deploy(piMerkleRoot, phiMerkleRoot);
  
  await contract.waitForDeployment();
  
  const address = await contract.getAddress();
  console.log("✅ Contract deployed to:", address);
  console.log("🔗 Auf Base Mainnet (Chain ID: 8453)");
  
  // Automatische Verifikation auf Basescan
  console.log("🔍 Verifiziere Contract...");
  await hre.run("verify:verify", {
    address: address,
    constructorArguments: [piMerkleRoot, phiMerkleRoot],
  });
}

main().catch(console.error);