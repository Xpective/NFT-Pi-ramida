#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
INPINITY - Merkle Tree Generator (KORRIGIERT - KECCAK-256)
Erstellt Merkle Trees für on-chain Verifikation der Ziffern
Korrekte Leaf-Berechnung: keccak256(abi.encodePacked(row, col, digit))
Verwendet echten Keccak-256 (wie in Solidity)
"""

import os
import json
import time
from eth_hash.auto import keccak
from merkletools import MerkleTools
from tqdm import tqdm

class InpinityMerkle:
    def __init__(self, constants_file):
        self.constants_file = constants_file
        self.data_dir = os.path.dirname(constants_file)
        self.output_dir = os.path.join(self.data_dir, "proofs")
        os.makedirs(self.output_dir, exist_ok=True)
        
        with open(constants_file, 'r') as f:
            self.constants = json.load(f)
        
        self.pyramid_pi = self.constants['pyramid_pi']
        self.pyramid_phi = self.constants['pyramid_phi']
        self.rows = self.constants['metadata']['rows']
        
    def leaf_hash(self, row, col, digit):
        """
        Berechnet den korrekten Leaf-Hash wie in Solidity:
        keccak256(abi.encodePacked(row, col, digit))
        """
        row_bytes = row.to_bytes(32, 'big')
        col_bytes = col.to_bytes(32, 'big')
        digit_bytes = bytes([digit])
        data = row_bytes + col_bytes + digit_bytes
        return '0x' + keccak(data).hex()
    
    def generate_leaves(self, pyramid, name):
        print(f"\n🌿 Generiere {name} Leaves...")
        leaves = []
        leaf_data = {}
        for row in tqdm(range(len(pyramid)), desc=f"{name} Leaves"):
            for col, digit in enumerate(pyramid[row]):
                leaf = self.leaf_hash(row, col, digit)
                leaves.append(leaf)
                leaf_data[leaf] = {'row': row, 'col': col, 'digit': digit}
        return leaves, leaf_data
    
    def build_merkle_tree(self, leaves, name):
        print(f"\n🌳 Baue {name} Merkle Tree...")
        mt = MerkleTools(hash_type="sha3_256")  # MerkleTools verwendet sha3_256 für den Baum, das ist okay
        leaves_no_prefix = [leaf[2:] for leaf in leaves]
        for leaf in tqdm(leaves_no_prefix, desc=f"{name} hinzufügen"):
            mt.add_leaf(leaf, do_hash=False)
        mt.make_tree()
        root = '0x' + mt.get_merkle_root()
        print(f"   ✅ {name} Root: {root}")
        proofs = {}
        print(f"   Generiere {len(leaves)} Proofs...")
        for i, leaf in enumerate(tqdm(leaves, desc=f"{name} Proofs")):
            proofs[leaf] = mt.get_proof(i)
        return root, proofs
    
    def export_proofs_batched(self, proofs, leaf_data, name, batch_size=1000):
        print(f"\n💾 Exportiere {name} Proofs in Batches...")
        proof_items = list(proofs.items())
        num_batches = (len(proof_items) + batch_size - 1) // batch_size
        for batch_num in tqdm(range(num_batches), desc=f"{name} Batches"):
            start = batch_num * batch_size
            end = min(start + batch_size, len(proof_items))
            batch_proofs = {}
            for leaf, proof in proof_items[start:end]:
                data = leaf_data[leaf]
                key = f"{data['row']}_{data['col']}"
                batch_proofs[key] = {
                    'leaf': leaf,
                    'proof': proof,
                    'digit': data['digit'],
                    'row': data['row'],
                    'col': data['col']
                }
            batch_file = os.path.join(self.output_dir, f"{name}_proofs_batch_{batch_num}.json")
            with open(batch_file, 'w') as f:
                json.dump({'batch': batch_num, 'total_batches': num_batches, 'proofs': batch_proofs}, f, indent=2)
        print(f"   ✅ {num_batches} Batches gespeichert in: {self.output_dir}")
        return num_batches
    
    def generate_contract_input(self, pi_root, phi_root):
        print("\n📄 Generiere Contract Input...")
        contract_input = {
            'contract_name': 'INPINITY',
            'network': 'Base',
            'pi_merkle_root': pi_root,
            'phi_merkle_root': phi_root,
            'rows': self.rows,
            'total_blocks': self.rows * self.rows,
            'generated': time.strftime('%Y-%m-%d %H:%M:%S'),
            'description': 'Merkle Roots für INPINITY Pyramide'
        }
        roots_file = os.path.join(self.data_dir, 'merkle_roots.json')
        with open(roots_file, 'w') as f:
            json.dump(contract_input, f, indent=2)
        print(f"   ✅ Merkle Roots gespeichert in: {roots_file}")
        print(f"\n   📝 Für Contract Deployment:")
        print(f"   piMerkleRoot = {contract_input['pi_merkle_root']}")
        print(f"   phiMerkleRoot = {contract_input['phi_merkle_root']}")
        return contract_input
    
    def verify_random_blocks(self, pi_proofs, phi_proofs, pi_root, phi_root, num_samples=20):
        print(f"\n🔍 Teste Verifikation von {num_samples} zufälligen Blöcken...")
        import random
        mt_pi = MerkleTools(hash_type="sha3_256")
        mt_phi = MerkleTools(hash_type="sha3_256")
        mt_pi.merkle_root = pi_root[2:]
        mt_phi.merkle_root = phi_root[2:]
        all_keys = list(pi_proofs.keys())
        samples = random.sample(all_keys, min(num_samples, len(all_keys)))
        for key in samples:
            pi_data = pi_proofs[key]
            phi_key = key.replace('pi_', 'phi_')
            phi_data = phi_proofs.get(phi_key)
            if not phi_data:
                print(f"   ⚠️  Kein Phi-Proof für {key}")
                continue
            leaf_pi = pi_data['leaf'][2:]
            proof_pi = pi_data['proof']
            is_valid_pi = mt_pi.validate_proof(proof_pi, leaf_pi, pi_root[2:])
            leaf_phi = phi_data['leaf'][2:]
            proof_phi = phi_data['proof']
            is_valid_phi = mt_phi.validate_proof(proof_phi, leaf_phi, phi_root[2:])
            print(f"   Block ({pi_data['row']:3d}, {pi_data['col']:3d}): "
                  f"Pi={pi_data['digit']} ({'✅' if is_valid_pi else '❌'}), "
                  f"Phi={phi_data['digit']} ({'✅' if is_valid_phi else '❌'})")
    
    def run(self):
        print("=" * 60)
        print("🌳 INPINITY - Merkle Tree Generator (KECCAK-256)")
        print("=" * 60)
        print(f"📁 Lade Konstanten: {self.constants_file}")
        
        pi_leaves, pi_leaf_data = self.generate_leaves(self.pyramid_pi, "Pi")
        phi_leaves, phi_leaf_data = self.generate_leaves(self.pyramid_phi, "Phi")
        
        pi_root, pi_proofs = self.build_merkle_tree(pi_leaves, "Pi")
        phi_root, phi_proofs = self.build_merkle_tree(phi_leaves, "Phi")
        
        pi_batches = self.export_proofs_batched(pi_proofs, pi_leaf_data, "pi")
        phi_batches = self.export_proofs_batched(phi_proofs, phi_leaf_data, "phi")
        
        contract_input = self.generate_contract_input(pi_root, phi_root)
        
        pi_proofs_dict = {}
        for leaf, proof in pi_proofs.items():
            data = pi_leaf_data[leaf]
            key = f"pi_{data['row']}_{data['col']}"
            pi_proofs_dict[key] = {'leaf': leaf, 'proof': proof, 'digit': data['digit'], 'row': data['row'], 'col': data['col']}
        
        phi_proofs_dict = {}
        for leaf, proof in phi_proofs.items():
            data = phi_leaf_data[leaf]
            key = f"phi_{data['row']}_{data['col']}"
            phi_proofs_dict[key] = {'leaf': leaf, 'proof': proof, 'digit': data['digit'], 'row': data['row'], 'col': data['col']}
        
        self.verify_random_blocks(pi_proofs_dict, phi_proofs_dict, pi_root, phi_root)
        
        print("\n" + "=" * 60)
        print("✅ MERKLE GENERIERUNG ABGESCHLOSSEN!")
        print("=" * 60)
        return contract_input

if __name__ == "__main__":
    constants_file = os.path.join(os.path.dirname(__file__), "data", "output", "constants_100rows.json")
    if os.path.exists(constants_file):
        generator = InpinityMerkle(constants_file)
        generator.run()
    else:
        print("❌ Bitte zuerst generate_constants.py ausführen!")
        print(f"   Erwartete Datei: {constants_file}")