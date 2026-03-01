#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
INPINITY - Merkle Tree Generator
Erstellt Merkle Trees für on-chain Verifikation der Ziffern
"""

import os
import json
import hashlib
from merkletools import MerkleTools
from tqdm import tqdm
import time

class InpinityMerkle:
    """
    Generiert Merkle Trees für Pi- und Phi-Ziffern
    Jeder Leaf: keccak256(row, col, digit)
    """
    
    def __init__(self, constants_file):
        self.constants_file = constants_file
        self.data_dir = os.path.dirname(constants_file)
        self.output_dir = os.path.join(self.data_dir, "proofs")
        os.makedirs(self.output_dir, exist_ok=True)
        
        # Lade Konstanten
        with open(constants_file, 'r') as f:
            self.constants = json.load(f)
        
        self.pyramid_pi = self.constants['pyramid_pi']
        self.pyramid_phi = self.constants['pyramid_phi']
        self.rows = self.constants['metadata']['rows']
        
    def keccak256(self, *args):
        """
        Erstellt einen keccak256 Hash (wie in Solidity)
        """
        # Konvertiere alle Argumente zu Strings und konkateniere
        data = ''.join(str(arg) for arg in args)
        return hashlib.sha3_256(data.encode()).hexdigest()
    
    def generate_leaves(self, pyramid, name):
        """
        Generiert alle Leaves für einen Merkle Tree
        """
        print(f"\n🌿 Generiere {name} Leaves...")
        
        leaves = []
        leaf_data = {}  # Mapping von Leaf zu (row, col, digit)
        
        for row in tqdm(range(len(pyramid)), desc=f"{name} Leaves"):
            for col, digit in enumerate(pyramid[row]):
                leaf = self.keccak256(row, col, digit)
                leaves.append(leaf)
                leaf_data[leaf] = {
                    'row': row,
                    'col': col,
                    'digit': digit
                }
        
        return leaves, leaf_data
    
    def build_merkle_tree(self, leaves, name):
        """
        Baut einen Merkle Tree und gibt Root + Proofs zurück
        """
        print(f"\n🌳 Baue {name} Merkle Tree...")
        
        mt = MerkleTools(hash_type="sha3_256")
        
        # Füge alle Leaves hinzu
        for leaf in tqdm(leaves, desc=f"{name} hinzufügen"):
            mt.add_leaf(leaf, do_hash=False)  # Schon gehasht
        
        # Baue Tree
        print(f"   Berechne Merkle Root...")
        mt.make_tree()
        
        root = mt.get_merkle_root()
        print(f"   ✅ {name} Root: 0x{root}")
        
        # Generiere Proofs für jeden Leaf
        proofs = {}
        print(f"   Generiere {len(leaves)} Proofs...")
        
        for i, leaf in enumerate(tqdm(leaves, desc=f"{name} Proofs")):
            proof = mt.get_proof(i)
            proofs[leaf] = proof
        
        return root, proofs
    
    def export_proofs_batched(self, proofs, leaf_data, name, batch_size=1000):
        """
        Exportiert Proofs in Batches (für Cloudflare Worker)
        """
        print(f"\n💾 Exportiere {name} Proofs in Batches...")
        
        proof_items = list(proofs.items())
        num_batches = (len(proof_items) + batch_size - 1) // batch_size
        
        for batch_num in tqdm(range(num_batches), desc=f"{name} Batches"):
            start = batch_num * batch_size
            end = min(start + batch_size, len(proof_items))
            
            batch_proofs = {}
            for leaf, proof in proof_items[start:end]:
                data = leaf_data[leaf]
                # Erstelle einen benutzerfreundlichen Key: "row_col"
                key = f"{data['row']}_{data['col']}"
                batch_proofs[key] = {
                    'leaf': leaf,
                    'proof': proof,
                    'digit': data['digit'],
                    'row': data['row'],
                    'col': data['col']
                }
            
            # Speichere Batch
            batch_file = os.path.join(
                self.output_dir, 
                f"{name}_proofs_batch_{batch_num}.json"
            )
            
            with open(batch_file, 'w') as f:
                json.dump({
                    'batch': batch_num,
                    'total_batches': num_batches,
                    'proofs': batch_proofs
                }, f, indent=2)
        
        print(f"   ✅ {num_batches} Batches gespeichert in: {self.output_dir}")
        return num_batches
    
    def generate_contract_input(self, pi_root, phi_root):
        """
        Generiert die Input-Datei für den Smart Contract
        """
        print("\n📄 Generiere Contract Input...")
        
        contract_input = {
            'contract_name': 'INPINITY',
            'network': 'Base',
            'pi_merkle_root': f"0x{pi_root}",
            'phi_merkle_root': f"0x{phi_root}",
            'rows': self.rows,
            'total_blocks': self.rows * self.rows,
            'generated': time.strftime('%Y-%m-%d %H:%M:%S'),
            'description': 'Merkle Roots für INPINITY Pyramide'
        }
        
        # Speichere Roots separat für einfachen Zugriff
        roots_file = os.path.join(self.data_dir, 'merkle_roots.json')
        with open(roots_file, 'w') as f:
            json.dump(contract_input, f, indent=2)
        
        print(f"   ✅ Merkle Roots gespeichert in: {roots_file}")
        print(f"\n   📝 Für Contract Deployment:")
        print(f"   piMerkleRoot = {contract_input['pi_merkle_root']}")
        print(f"   phiMerkleRoot = {contract_input['phi_merkle_root']}")
        
        return contract_input
    
    def verify_random_blocks(self, pi_proofs, phi_proofs, pi_root, phi_root, num_samples=10):
        """
        Verifiziert zufällige Blöcke (Test)
        """
        print(f"\n🔍 Teste Verifikation von {num_samples} zufälligen Blöcken...")
        
        import random
        mt_pi = MerkleTools(hash_type="sha3_256")
        mt_phi = MerkleTools(hash_type="sha3_256")
        
        # Setze Roots
        mt_pi.merkle_root = pi_root
        mt_phi.merkle_root = phi_root
        
        all_keys = list(pi_proofs.keys())
        samples = random.sample(all_keys, min(num_samples, len(all_keys)))
        
        for key in samples:
            # Hole Daten
            pi_data = pi_proofs[key]
            phi_data = phi_proofs[key.replace('pi_', 'phi_')]
            
            # Verifiziere Pi
            leaf = pi_data['leaf']
            proof = pi_data['proof']
            is_valid_pi = mt_pi.validate_proof(proof, leaf, pi_root)
            
            # Verifiziere Phi
            leaf = phi_data['leaf']
            proof = phi_data['proof']
            is_valid_phi = mt_phi.validate_proof(proof, leaf, phi_root)
            
            print(f"   Block ({pi_data['row']:3d}, {pi_data['col']:3d}): "
                  f"Pi={pi_data['digit']} ({'✅' if is_valid_pi else '❌'}), "
                  f"Phi={phi_data['digit']} ({'✅' if is_valid_phi else '❌'})")
    
    def run(self):
        """
        Hauptausführung
        """
        print("=" * 60)
        print("🌳 INPINITY - Merkle Tree Generator")
        print("=" * 60)
        print(f"📁 Lade Konstanten: {self.constants_file}")
        
        # 1. Pi Leaves generieren
        pi_leaves, pi_leaf_data = self.generate_leaves(self.pyramid_pi, "Pi")
        
        # 2. Phi Leaves generieren
        phi_leaves, phi_leaf_data = self.generate_leaves(self.pyramid_phi, "Phi")
        
        # 3. Merkle Trees bauen
        pi_root, pi_proofs = self.build_merkle_tree(pi_leaves, "Pi")
        phi_root, phi_proofs = self.build_merkle_tree(phi_leaves, "Phi")
        
        # 4. Proofs exportieren
        pi_batches = self.export_proofs_batched(pi_proofs, pi_leaf_data, "pi")
        phi_batches = self.export_proofs_batched(phi_proofs, phi_leaf_data, "phi")
        
        # 5. Contract Input generieren
        contract_input = self.generate_contract_input(pi_root, phi_root)
        
        # 6. Test-Verifikation
        # Konvertiere Proofs für Verifikation
        pi_proofs_dict = {}
        for key, data in pi_proofs.items():
            # Key ist der Leaf-Hash, wir brauchen aber row_col für Lookup
            for r, d in pi_leaf_data.items():
                if d == data:
                    pi_proofs_dict[f"pi_{d['row']}_{d['col']}"] = {
                        'leaf': key,
                        'proof': data,
                        'digit': d['digit'],
                        'row': d['row'],
                        'col': d['col']
                    }
                    break
        
        self.verify_random_blocks(pi_proofs_dict, {}, pi_root, phi_root)
        
        print("\n" + "=" * 60)
        print("✅ MERKLE GENERIERUNG ABGESCHLOSSEN!")
        print("=" * 60)
        
        return contract_input


if __name__ == "__main__":
    # Pfad zur generierten Constants-Datei
    constants_file = os.path.join(
        os.path.dirname(__file__), 
        "data", "output", "constants_100rows.json"
    )
    
    if os.path.exists(constants_file):
        generator = InpinityMerkle(constants_file)
        result = generator.run()
    else:
        print("❌ Bitte zuerst generate_constants.py ausführen!")
        print(f"   Erwartete Datei: {constants_file}")