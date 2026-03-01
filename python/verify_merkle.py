#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
INPINITY - Merkle Verifikations-Tester
Testet die Merkle Proofs für Pi- und Phi-Ziffern
"""

import json
import os
import random
from merkletools import MerkleTools

class InpinityVerifier:
    """
    Verifiziert Merkle Proofs für INPINITY Blöcke
    """
    
    def __init__(self):
        # Basis-Pfad (wo dieses Skript liegt)
        self.base_path = os.path.dirname(os.path.abspath(__file__))
        
        # Korrigierte Pfade (angepasst an deine Struktur)
        self.roots_path = os.path.join(self.base_path, 'data', 'output', 'merkle_roots.json')
        self.proofs_path = os.path.join(self.base_path, 'data', 'output', 'proofs')
        
        print(f"📁 Basis-Pfad: {self.base_path}")
        print(f"📁 Roots-Pfad: {self.roots_path}")
        print(f"📁 Proofs-Pfad: {self.proofs_path}")
        
        # Lade Roots
        self.load_roots()
        
    def load_roots(self):
        """Lädt die Merkle Roots aus der JSON-Datei"""
        try:
            with open(self.roots_path, 'r') as f:
                roots_data = json.load(f)
            
            self.pi_root = roots_data['pi_merkle_root'][2:]  # 0x entfernen
            self.phi_root = roots_data['phi_merkle_root'][2:]
            
            print(f"✅ Pi Root geladen: {self.pi_root[:32]}...")
            print(f"✅ Phi Root geladen: {self.phi_root[:32]}...")
            
        except FileNotFoundError:
            print(f"❌ Roots nicht gefunden unter: {self.roots_path}")
            print("   Bitte zuerst generate_merkle.py ausführen!")
            raise
        except KeyError as e:
            print(f"❌ Fehler im JSON-Format: {e}")
            raise
    
    def find_block_proof(self, target_row, target_col):
        """
        Sucht einen bestimmten Block in den Proof-Dateien
        
        Args:
            target_row: Gesuchte Reihe
            target_col: Gesuchte Position
            
        Returns:
            tuple: (pi_data, phi_data) oder (None, None) wenn nicht gefunden
        """
        print(f"\n🔍 Suche Block ({target_row}, {target_col})...")
        
        pi_data = None
        phi_data = None
        
        # Durchsuche Pi-Proofs
        pi_files = sorted([f for f in os.listdir(self.proofs_path) 
                          if f.startswith('pi_proofs_batch_') and f.endswith('.json')])
        
        if not pi_files:
            print("❌ Keine Pi-Proof-Dateien gefunden!")
            print(f"   Gefundene Dateien im Verzeichnis:")
            for f in os.listdir(self.proofs_path)[:10]:
                print(f"     - {f}")
            return None, None
        
        print(f"📁 Gefundene Pi-Batches: {len(pi_files)}")
        
        # Suche in Pi-Dateien
        for pi_file in pi_files:
            file_path = os.path.join(self.proofs_path, pi_file)
            try:
                with open(file_path, 'r') as f:
                    batch_data = json.load(f)
                
                # Durchsuche alle Proofs in dieser Batch
                for key, proof_data in batch_data.get('proofs', {}).items():
                    if proof_data.get('row') == target_row and proof_data.get('col') == target_col:
                        pi_data = proof_data
                        print(f"   ✅ Pi-Proof gefunden in: {pi_file}")
                        break
                
                if pi_data:
                    break
                    
            except Exception as e:
                print(f"   ⚠️  Fehler beim Lesen von {pi_file}: {e}")
                continue
        
        # Durchsuche Phi-Proofs
        phi_files = sorted([f for f in os.listdir(self.proofs_path) 
                           if f.startswith('phi_proofs_batch_') and f.endswith('.json')])
        
        if not phi_files:
            print("❌ Keine Phi-Proof-Dateien gefunden!")
            return pi_data, None
        
        print(f"📁 Gefundene Phi-Batches: {len(phi_files)}")
        
        for phi_file in phi_files:
            file_path = os.path.join(self.proofs_path, phi_file)
            try:
                with open(file_path, 'r') as f:
                    batch_data = json.load(f)
                
                for key, proof_data in batch_data.get('proofs', {}).items():
                    if proof_data.get('row') == target_row and proof_data.get('col') == target_col:
                        phi_data = proof_data
                        print(f"   ✅ Phi-Proof gefunden in: {phi_file}")
                        break
                
                if phi_data:
                    break
                    
            except Exception as e:
                print(f"   ⚠️  Fehler beim Lesen von {phi_file}: {e}")
                continue
        
        return pi_data, phi_data
    
    def verify_block(self, row, col):
        """
        Verifiziert einen bestimmten Block
        
        Args:
            row: Reihe des Blocks
            col: Position in der Reihe
            
        Returns:
            bool: True wenn Verifikation erfolgreich
        """
        print(f"\n{'='*60}")
        print(f"🔎 Verifiziere Block ({row}, {col})")
        print(f"{'='*60}")
        
        # Finde Proofs
        pi_data, phi_data = self.find_block_proof(row, col)
        
        if not pi_data:
            print(f"❌ Kein Pi-Proof für Block ({row}, {col}) gefunden!")
            return False
        
        if not phi_data:
            print(f"⚠️  Kein Phi-Proof gefunden – überspringe Phi-Verifikation")
        
        # Verifiziere Pi
        print(f"\n📊 Pi-Verifikation:")
        print(f"   Ziffer: {pi_data['digit']}")
        print(f"   Leaf: {pi_data['leaf'][:32]}...")
        print(f"   Proof-Länge: {len(pi_data['proof'])}")
        
        mt_pi = MerkleTools(hash_type="sha3_256")
        
        # Konvertiere Proof in richtiges Format
        formatted_pi_proof = []
        for p in pi_data['proof']:
            if isinstance(p, dict):
                if 'right' in p:
                    formatted_pi_proof.append({'right': p['right']})
                elif 'left' in p:
                    formatted_pi_proof.append({'left': p['left']})
            else:
                formatted_pi_proof.append(p)
        
        pi_valid = mt_pi.validate_proof(formatted_pi_proof, pi_data['leaf'], self.pi_root)
        print(f"   Resultat: {'✅ GÜLTIG' if pi_valid else '❌ UNGÜLTIG'}")
        
        # Verifiziere Phi (falls vorhanden)
        phi_valid = False
        if phi_data:
            print(f"\n📊 Phi-Verifikation:")
            print(f"   Ziffer: {phi_data['digit']}")
            print(f"   Leaf: {phi_data['leaf'][:32]}...")
            print(f"   Proof-Länge: {len(phi_data['proof'])}")
            
            mt_phi = MerkleTools(hash_type="sha3_256")
            
            formatted_phi_proof = []
            for p in phi_data['proof']:
                if isinstance(p, dict):
                    if 'right' in p:
                        formatted_phi_proof.append({'right': p['right']})
                    elif 'left' in p:
                        formatted_phi_proof.append({'left': p['left']})
                else:
                    formatted_phi_proof.append(p)
            
            phi_valid = mt_phi.validate_proof(formatted_phi_proof, phi_data['leaf'], self.phi_root)
            print(f"   Resultat: {'✅ GÜLTIG' if phi_valid else '❌ UNGÜLTIG'}")
        
        # Gesamtergebnis
        print(f"\n{'='*60}")
        if phi_data:
            success = pi_valid and phi_valid
            print(f"🎯 Gesamt: {'✅ BEIDE GÜLTIG' if success else '❌ FEHLER'}")
        else:
            success = pi_valid
            print(f"🎯 Gesamt: {'✅ PI GÜLTIG' if success else '❌ PI FEHLER'}")
        print(f"{'='*60}")
        
        return success
    
    def test_random_blocks(self, num_blocks=5):
        """
        Testet mehrere zufällige Blöcke
        
        Args:
            num_blocks: Anzahl der zu testenden Blöcke
        """
        print(f"\n{'='*60}")
        print(f"🎲 Teste {num_blocks} zufällige Blöcke")
        print(f"{'='*60}")
        
        # Lade die Konstanten für die Pyramiden-Struktur
        constants_path = os.path.join(self.base_path, 'data', 'output', 'constants_100rows.json')
        try:
            with open(constants_path, 'r') as f:
                constants = json.load(f)
                max_rows = len(constants['pyramid_pi'])
        except:
            max_rows = 100
            print(f"⚠️  Konstanten nicht gefunden, nehme {max_rows} Reihen an")
        
        successful = 0
        for i in range(num_blocks):
            # Wähle zufälligen Block
            row = random.randint(0, max_rows - 1)
            max_col = 2 * row  # Reihe r hat 2r+1 Blöcke (0 bis 2r)
            col = random.randint(0, max_col)
            
            print(f"\n{'─'*40}")
            print(f"Test #{i+1}: Block ({row}, {col})")
            
            if self.verify_block(row, col):
                successful += 1
        
        print(f"\n{'='*60}")
        print(f"📊 ERGEBNIS: {successful}/{num_blocks} erfolgreich ({successful/num_blocks*100:.1f}%)")
        print(f"{'='*60}")
    
    def verify_special_blocks(self):
        """
        Verifiziert die 5 gefundenen Diamant-Blöcke
        """
        print(f"\n{'='*60}")
        print(f"💎 Verifiziere die 5 Diamant-Blöcke")
        print(f"{'='*60}")
        
        diamond_blocks = [
            (15, 15, 5, 5),
            (19, 19, 2, 2),
            (42, 42, 7, 7),
            (86, 86, 3, 3),
            (92, 92, 5, 5)
        ]
        
        for row, col, expected_pi, expected_phi in diamond_blocks:
            print(f"\n{'─'*40}")
            print(f"💎 Diamant ({row}, {col}): Pi={expected_pi}, Phi={expected_phi}")
            
            pi_data, phi_data = self.find_block_proof(row, col)
            
            if pi_data and pi_data['digit'] == expected_pi:
                print(f"   ✅ Pi-Ziffer korrekt: {pi_data['digit']}")
            else:
                print(f"   ❌ Pi-Ziffer falsch: erwartet {expected_pi}, gefunden {pi_data.get('digit') if pi_data else 'None'}")
            
            if phi_data and phi_data['digit'] == expected_phi:
                print(f"   ✅ Phi-Ziffer korrekt: {phi_data['digit']}")
            else:
                print(f"   ❌ Phi-Ziffer falsch: erwartet {expected_phi}, gefunden {phi_data.get('digit') if phi_data else 'None'}")

def main():
    """Hauptfunktion"""
    print("="*60)
    print("🌟 INPINITY - Merkle Verifikation")
    print("="*60)
    
    # Initialisiere Verifier
    verifier = InpinityVerifier()
    
    # Teste Block (0,0) - die Spitze
    print("\n📌 Teste Block (0,0) - Spitze der Pyramide")
    verifier.verify_block(0, 0)
    
    # Teste einen zufälligen Block
    print("\n📌 Teste zufälligen Block")
    row = random.randint(0, 50)
    col = random.randint(0, 2*row)
    verifier.verify_block(row, col)
    
    # Teste die Diamant-Blöcke
    verifier.verify_special_blocks()
    
    # Teste 3 weitere zufällige Blöcke
    verifier.test_random_blocks(3)
    
    print("\n" + "="*60)
    print("✅ VERIFIKATION ABGESCHLOSSEN")
    print("="*60)

if __name__ == "__main__":
    main()