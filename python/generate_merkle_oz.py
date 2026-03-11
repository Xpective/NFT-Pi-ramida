#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
INPINITY - Merkle Tree Generator (OpenZeppelin-kompatibel)
Erstellt Merkle Trees für on-chain Verifikation der Ziffern
Korrekte Leaf-Berechnung: keccak256(abi.encodePacked(row, col, digit))
Baumaufbau mit sortierten Kindern (wie in OpenZeppelin)
"""

import os
import json
import hashlib
from eth_hash.auto import keccak
from tqdm import tqdm
import time

def sorted_pair(a, b):
    """Sortiert zwei Hex-Strings lexikografisch und gibt sie als (first, second) zurück."""
    if a < b:
        return a, b
    else:
        return b, a

def hash_pair(a, b):
    """Berechnet den Hash für zwei Kinder nach OpenZeppelin: keccak(abi.encodePacked(first, second))."""
    # a und b sind Hex-Strings ohne 0x
    first, second = sorted_pair(a, b)
    # Konkateniere die Bytes der beiden Hashes
    data = bytes.fromhex(first) + bytes.fromhex(second)
    return keccak(data).hex()

class InpinityMerkleOZ:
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
        """Leaf-Hash wie in Solidity: keccak256(abi.encodePacked(row, col, digit))."""
        row_bytes = row.to_bytes(32, 'big')
        col_bytes = col.to_bytes(32, 'big')
        digit_bytes = bytes([digit])
        data = row_bytes + col_bytes + digit_bytes
        return keccak(data).hex()  # ohne 0x

    def generate_leaves(self, pyramid, name):
        print(f"\n🌿 Generiere {name} Leaves...")
        leaves = []
        leaf_data = {}
        for row in tqdm(range(len(pyramid)), desc=f"{name} Leaves"):
            for col, digit in enumerate(pyramid[row]):
                leaf = '0x' + self.leaf_hash(row, col, digit)
                leaves.append(leaf)
                leaf_data[leaf] = {'row': row, 'col': col, 'digit': digit}
        return leaves, leaf_data

    def build_merkle_tree(self, leaves, name):
        """Baut einen Merkle-Baum mit sortierten Kindern (OpenZeppelin-Stil)."""
        print(f"\n🌳 Baue {name} Merkle Tree (OZ-kompatibel)...")
        # Leaves sind Hex-Strings mit 0x, für den Baum brauchen wir ohne 0x
        leaves_no_prefix = [leaf[2:] for leaf in leaves]
        tree = [leaves_no_prefix]  # erste Ebene = Leaves (ohne 0x)
        level = 0
        while len(tree[level]) > 1:
            next_level = []
            for i in range(0, len(tree[level]), 2):
                if i + 1 < len(tree[level]):
                    left = tree[level][i]
                    right = tree[level][i+1]
                    parent = hash_pair(left, right)
                else:
                    parent = tree[level][i]  # Odd leaf gets promoted
                next_level.append(parent)
            tree.append(next_level)
            level += 1
        root = tree[-1][0]
        print(f"   ✅ {name} Root: 0x{root}")

        # Proofs für jeden Leaf generieren
        proofs = {}
        num_leaves = len(leaves_no_prefix)
        print(f"   Generiere {num_leaves} Proofs...")
        for idx, leaf in enumerate(tqdm(leaves_no_prefix, desc=f"{name} Proofs")):
            proof = []
            cur_idx = idx
            for level in range(len(tree) - 1):
                if cur_idx % 2 == 0:
                    if cur_idx + 1 < len(tree[level]):
                        sibling = tree[level][cur_idx + 1]
                        proof.append({'right': sibling})
                else:
                    sibling = tree[level][cur_idx - 1]
                    proof.append({'left': sibling})
                cur_idx //= 2
            proofs['0x' + leaf] = proof  # Key mit 0x
        return '0x' + root, proofs

    def export_proofs_batched(self, proofs, leaf_data, name, batch_size=1000):
        """Exportiert Proofs in Batches."""
        print(f"\n💾 Exportiere {name} Proofs in Batches...")
        proof_items = list(proofs.items())
        num_batches = (len(proof_items) + batch_size - 1) // batch_size

        for batch_num in tqdm(range(num_batches), desc=f"{name} Batches"):
            start = batch_num * batch_size
            end = min(start + batch_size, len(proof_items))

            batch_proofs = {}
            for leaf, proof in proof_items[start:end]:
                data = leaf_data[leaf]  # leaf hat 0x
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
            'description': 'Merkle Roots für INPINITY Pyramide (OZ-kompatibel)'
        }
        roots_file = os.path.join(self.data_dir, 'merkle_roots.json')
        with open(roots_file, 'w') as f:
            json.dump(contract_input, f, indent=2)
        print(f"   ✅ Merkle Roots gespeichert in: {roots_file}")
        print(f"\n   📝 Für Contract Deployment:")
        print(f"   piMerkleRoot = {contract_input['pi_merkle_root']}")
        print(f"   phiMerkleRoot = {contract_input['phi_merkle_root']}")
        return contract_input

    def run(self):
        print("=" * 60)
        print("🌳 INPINITY - Merkle Tree Generator (OpenZeppelin-kompatibel)")
        print("=" * 60)
        print(f"📁 Lade Konstanten: {self.constants_file}")

        pi_leaves, pi_leaf_data = self.generate_leaves(self.pyramid_pi, "Pi")
        phi_leaves, phi_leaf_data = self.generate_leaves(self.pyramid_phi, "Phi")

        pi_root, pi_proofs = self.build_merkle_tree(pi_leaves, "Pi")
        phi_root, phi_proofs = self.build_merkle_tree(phi_leaves, "Phi")

        pi_batches = self.export_proofs_batched(pi_proofs, pi_leaf_data, "pi")
        phi_batches = self.export_proofs_batched(phi_proofs, phi_leaf_data, "phi")

        self.generate_contract_input(pi_root, phi_root)

        print("\n" + "=" * 60)
        print("✅ MERKLE GENERIERUNG ABGESCHLOSSEN!")
        print("=" * 60)

if __name__ == "__main__":
    constants_file = os.path.join(os.path.dirname(__file__), "data", "output", "constants_100rows.json")
    if os.path.exists(constants_file):
        generator = InpinityMerkleOZ(constants_file)
        generator.run()
    else:
        print("❌ Bitte zuerst generate_constants.py ausführen!")
        print(f"   Erwartete Datei: {constants_file}")