import { readdirSync, readFileSync } from 'fs';
import { join } from 'path';
import { exec } from 'child_process';

const proofsDir = '/Users/sergejplat/inpinity/NFT-Pi-ramida/python/data/output/proofs';

// Alle Pi-Proofs
const piFiles = readdirSync(proofsDir).filter(f => f.startsWith('pi_proofs_batch_'));
for (const file of piFiles) {
  const data = JSON.parse(readFileSync(join(proofsDir, file), 'utf8'));
  for (const [key, proof] of Object.entries(data.proofs)) {
    const kvKey = `pi_${proof.row}_${proof.col}`;
    const command = `wrangler kv:key put --binding=PROOFS_KV "${kvKey}" '${JSON.stringify(proof)}'`;
    exec(command, (error) => {
      if (error) console.error(`Fehler bei ${kvKey}:`, error);
    });
  }
}

// Alle Phi-Proofs (analog)
const phiFiles = readdirSync(proofsDir).filter(f => f.startsWith('phi_proofs_batch_'));
for (const file of phiFiles) {
  const data = JSON.parse(readFileSync(join(proofsDir, file), 'utf8'));
  for (const [key, proof] of Object.entries(data.proofs)) {
    const kvKey = `phi_${proof.row}_${proof.col}`;
    const command = `wrangler kv:key put --binding=PROOFS_KV "${kvKey}" '${JSON.stringify(proof)}'`;
    exec(command, (error) => {
      if (error) console.error(`Fehler bei ${kvKey}:`, error);
    });
  }
}