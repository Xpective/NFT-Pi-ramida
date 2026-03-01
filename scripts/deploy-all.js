const hre = require("hardhat");

async function main() {
  console.log("🚀 Deploye INPINITY - Das komplette Ökosystem!");
  console.log("================================================");
  
  const piMerkleRoot = "0x8ddc1d15ba311c23ab1908ce1561ed01bd69673b44ea0225827add0df8e82b34";
  const phiMerkleRoot = "0x57ed6816a3f6a381f72d30346a4c7c591122df1213f6f4cc263f5f9b251afde3";
  
  // Gas-Parameter für Base Mainnet [citation:1]
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.15", "gwei"),    // Höher als Minimum
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.15", "gwei")
  };
  
  // 1. Hauptcontract
  console.log("\n📦 Deploye InpinityNFT...");
  const InpinityNFT = await hre.ethers.getContractFactory("InpinityNFT");
  const nft = await InpinityNFT.deploy(piMerkleRoot, phiMerkleRoot, gasSettings);
  await nft.deployed();
  const nftAddress = nft.address;
  console.log("✅ InpinityNFT:", nftAddress);
  
  // 2. FarmingContract - JETZT mit Gas-Einstellungen
  console.log("\n🌾 Deploye FarmingV1...");
  const FarmingV1 = await hre.ethers.getContractFactory("FarmingV1");
  const farming = await FarmingV1.deploy(nftAddress, gasSettings);  // ⬅️ Gas hier!
  await farming.deployed();
  const farmingAddress = farming.address;
  console.log("✅ FarmingV1:", farmingAddress);
  
  // 3. PiratesContract
  console.log("\n🏴‍☠️ Deploye PiratesV1...");
  const PiratesV1 = await hre.ethers.getContractFactory("PiratesV1");
  const pirates = await PiratesV1.deploy(nftAddress, farmingAddress, gasSettings);
  await pirates.deployed();
  const piratesAddress = pirates.address;
  console.log("✅ PiratesV1:", piratesAddress);
  
  // 4. MercenaryContract
  console.log("\n🛡️ Deploye MercenaryV1...");
  const MercenaryV1 = await hre.ethers.getContractFactory("MercenaryV1");
  const mercenary = await MercenaryV1.deploy(nftAddress, gasSettings);
  await mercenary.deployed();
  const mercenaryAddress = mercenary.address;
  console.log("✅ MercenaryV1:", mercenaryAddress);
  
  console.log("\n" + "=".repeat(50));
  console.log("🎉 ALLE CONTRACTS DEPLOYT!");
  console.log("=".repeat(50));
  console.log("\n📋 Zusammenfassung:");
  console.log("InpinityNFT: ", nftAddress);
  console.log("FarmingV1:   ", farmingAddress);
  console.log("PiratesV1:   ", piratesAddress);
  console.log("MercenaryV1: ", mercenaryAddress);
}

main().catch(console.error);