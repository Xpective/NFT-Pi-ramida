const hre = require("hardhat");

async function main() {
  console.log("🛡️ Deploye MercenaryV1...");
  console.log("========================");
  
  // Adresse des bereits deployten InpinityNFT
  const nftAddress = "0x067295023b2d5Fa563b3ffAC1C28D584e153447f";
  
  console.log("\n📋 Verwendete Adressen:");
  console.log("InpinityNFT:", nftAddress);
  console.log("FarmingV1:  0x8d76e0F0c1eFbb6C2cf192567095a759363b4BdA");
  console.log("PiratesV1:  0xF17d36ec66dC90BF9E63C1Bf49887021fFEB3193");
  
  // Gas-Einstellungen für Base Mainnet
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.2", "gwei"),
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.2", "gwei")
  };
  
  // MercenaryV1 deployen
  console.log("\n🛡️ Deploye MercenaryV1...");
  const MercenaryV1 = await hre.ethers.getContractFactory("MercenaryV1");
  const mercenary = await MercenaryV1.deploy(nftAddress, gasSettings);
  await mercenary.deployed();
  const mercenaryAddress = mercenary.address;
  console.log("✅ MercenaryV1 deployed unter:", mercenaryAddress);
  
  console.log("\n" + "=".repeat(50));
  console.log("🎉 MERCENARYV1 IST LIVE!");
  console.log("=".repeat(50));
  console.log("\n📋 Zusammenfassung - ALLE CONTRACTS:");
  console.log("InpinityNFT:  ", nftAddress);
  console.log("FarmingV1:    0x8d76e0F0c1eFbb6C2cf192567095a759363b4BdA");
  console.log("PiratesV1:    0xF17d36ec66dC90BF9E63C1Bf49887021fFEB3193");
  console.log("MercenaryV1:  ", mercenaryAddress);
  
  console.log("\n🔗 Auf Basescan ansehen:");
  console.log("https://basescan.org/address/" + mercenaryAddress);
}

main().catch(console.error);