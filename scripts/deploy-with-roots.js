const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye INPINITY NFT mit den Roots, die zu den Leaves im KV passen...");
  
  const piMerkleRoot = "0x56e8c2b6f2fc7869656d72af6c1f3be49fd940d38bed8e435a9d562eb85c1144";
  const phiMerkleRoot = "0x9a5fd57be04770adffa4c7ea797d889636ee9fb4ed740b06f02a62ff2888f7fc";
  
  console.log("📊 Pi Root:", piMerkleRoot);
  console.log("📊 Phi Root:", phiMerkleRoot);
  
  const InpinityNFT = await hre.ethers.getContractFactory("InpinityNFT");
  const nft = await InpinityNFT.deploy(piMerkleRoot, phiMerkleRoot);
  await nft.deployed();
  
  const address = nft.address;
  console.log("✅ Neuer Contract deployed unter:", address);
}

main().catch(console.error);