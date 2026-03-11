const fs = require('fs');
const path = require('path');

const proofsDir = '/Users/sergejplat/inpinity/NFT-Pi-ramida/python/data/output/proofs';
const outputFile = path.join(__dirname, 'bulk_upload.json');

const bulkData = [];

// Pi-Proofs
const piFiles = fs.readdirSync(proofsDir).filter(f => f.startsWith('pi_proofs_batch_'));
console.log(`📦 Verarbeite ${piFiles.length} Pi-Batch-Dateien...`);

for (const file of piFiles) {
  const filePath = path.join(proofsDir, file);
  const data = JSON.parse(fs.readFileSync(filePath, 'utf8'));
  for (const [key, proof] of Object.entries(data.proofs)) {
    bulkData.push({
      key: `pi_${proof.row}_${proof.col}`,
      value: JSON.stringify(proof) // proof enthält jetzt leaf, proof, row, col, digit
    });
  }
}

// Phi-Proofs
const phiFiles = fs.readdirSync(proofsDir).filter(f => f.startsWith('phi_proofs_batch_'));
console.log(`📦 Verarbeite ${phiFiles.length} Phi-Batch-Dateien...`);

for (const file of phiFiles) {
  const filePath = path.join(proofsDir, file);
  const data = JSON.parse(fs.readFileSync(filePath, 'utf8'));
  for (const [key, proof] of Object.entries(data.proofs)) {
    bulkData.push({
      key: `phi_${proof.row}_${proof.col}`,
      value: JSON.stringify(proof)
    });
  }
}

fs.writeFileSync(outputFile, JSON.stringify(bulkData, null, 2));
console.log(`✅ Bulk-Datei erstellt: ${outputFile}`);
console.log(`   Enthält ${bulkData.length} Einträge.`);