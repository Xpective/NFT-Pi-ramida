const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye neuen INPINITY NFT Contract (OZ-kompatibel)...");
  
  const piMerkleRoot = "0x00eea87de11e763cab71bbe4f97e3c734fbd547835b803a9e1faade86b5d2e0e";
  const phiMerkleRoot = "0xccb319cb3455b7363b853fc26dc107ff019091d1ef776308fa2df287128b2463";
  
  console.log("📊 Pi Root:", piMerkleRoot);
  console.log("📊 Phi Root:", phiMerkleRoot);
  
  const InpinityNFT = await hre.ethers.getContractFactory("InpinityNFT");
  const nft = await InpinityNFT.deploy(piMerkleRoot, phiMerkleRoot);
  await nft.deployed();
  
  const address = nft.address;
  console.log("✅ Neuer Contract deployed unter:", address);
  console.log("🔗 Auf Base Mainnet (Chain ID: 8453)");
}

main().catch(console.error);