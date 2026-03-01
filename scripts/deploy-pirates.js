const hre = require("hardhat");

async function main() {
  console.log("🏴‍☠️ Deploye PiratesV1...");
  console.log("========================");
  
  // Adressen der bereits deployten Contracts
  const nftAddress = "0x067295023b2d5Fa563b3ffAC1C28D584e153447f";
  const farmingAddress = "0x8d76e0F0c1eFbb6C2cf192567095a759363b4BdA";
  
  console.log("\n📋 Verwendete Adressen:");
  console.log("InpinityNFT:", nftAddress);
  console.log("FarmingV1:  ", farmingAddress);
  
  // Gas-Einstellungen für Base Mainnet
  const gasSettings = {
    maxFeePerGas: ethers.utils.parseUnits("0.2", "gwei"),
    maxPriorityFeePerGas: ethers.utils.parseUnits("0.2", "gwei")
  };
  
  // PiratesV1 deployen
  console.log("\n🏴‍☠️ Deploye PiratesV1...");
  const PiratesV1 = await hre.ethers.getContractFactory("PiratesV1");
  const pirates = await PiratesV1.deploy(
    nftAddress,
    farmingAddress,
    gasSettings
  );
  await pirates.deployed();
  const piratesAddress = pirates.address;
  console.log("✅ PiratesV1 deployed unter:", piratesAddress);
  
  console.log("\n" + "=".repeat(50));
  console.log("🎉 PIRATESV1 IST LIVE!");
  console.log("=".repeat(50));
  console.log("\n📋 Zusammenfassung:");
  console.log("InpinityNFT: ", nftAddress);
  console.log("FarmingV1:   ", farmingAddress);
  console.log("PiratesV1:   ", piratesAddress);
  
  console.log("\n🔗 Auf Basescan ansehen:");
  console.log("https://basescan.org/address/" + piratesAddress);
  
  // Optional: Kurze Wartezeit für nächsten Deployment
  console.log("\n⏳ Warte 30 Sekunden für nächsten Deployment...");
  await new Promise(resolve => setTimeout(resolve, 30000));
}

main().catch(console.error);