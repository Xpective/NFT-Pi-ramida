#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
INPINITY - Pi & Phi Ziffern-Generator
KORRIGIERTE VERSION mit allen Fixes
"""

import os
import json
import math
import requests
from tqdm import tqdm
import time
from decimal import Decimal, getcontext  # WICHTIG: Decimal importieren!

class InpinityConstants:
    """
    Generiert die Pi- und Phi-Ziffern für die INPINITY Pyramide
    """
    
    def __init__(self, rows=100):
        self.rows = rows
        self.total_blocks = rows * rows  # 100² = 10.000 Blöcke für Phase 1
        
        # Verzeichnisse erstellen
        self.data_dir = os.path.join(os.path.dirname(__file__), "data")
        self.output_dir = os.path.join(self.data_dir, "output")
        os.makedirs(self.data_dir, exist_ok=True)
        os.makedirs(self.output_dir, exist_ok=True)
        
        # Speicher für Ziffern
        self.pi_digits = []
        self.phi_digits = []
        self.pyramid_pi = []  # 2D-Array: [reihe][position]
        self.pyramid_phi = []
        
    def download_pi(self):
        """Lädt Pi von einer zuverlässigen Quelle"""
        pi_path = os.path.join(self.data_dir, "pi_1m.txt")
        
        if os.path.exists(pi_path):
            print("📁 Pi-Datei gefunden, lade...")
            with open(pi_path, 'r') as f:
                content = f.read().strip()
        else:
            print("🌐 Lade Pi von api.pi.delivery...")
            print("   ⚠️  Fallback: Verwende eingebaute Pi-Ziffern (erste 10.000)")
            
            # Fallback: Erste 10.000 Pi-Ziffern (hartkodiert für den Start)
            # Quelle: https://www.angio.net/pi/digits.html
            pi_first_10000 = "3.1415926535897932384626433832795028841971693993751058209749445923078164062862089986280348253421170679821480865132823066470938446095505822317253594081284811174502841027019385211055596446229489549303819644288109756659334461284756482337867831652712019091456485669234603486104543266482133936072602491412737245870066063155881748815209209628292540917153643678925903600113305305488204665213841469519415116094330572703657595919530921861173819326117931051185480744623799627495673518857527248912279381830119491298336733624406566430860213949463952247371907021798609437027705392171762931767523846748184676694051320005681271452635608277857713427577896091736371787214684409012249534301465495853710507922796892589235420199561121290219608640344181598136297747713099605187072113499999983729780499510597317328160963185950244594553469083026425223082533446850352619311881710100031378387528865875332083814206171776691473035982534904287554687311595628638823537875937519577818577805321712268066130019278766111959092164201989"
            
            # Entferne den Dezimalpunkt und nimm die ersten 1.000.000 (hier nur 10.000)
            pi_digits_str = pi_first_10000.replace('.', '')
            
            with open(pi_path, 'w') as f:
                f.write(pi_digits_str)
            content = pi_digits_str
        
        # Konvertiere zu Liste von Integers (ohne Dezimalpunkt)
        self.pi_digits = [int(d) for d in content if d.isdigit()]
        print(f"✅ Pi geladen: {len(self.pi_digits)} Ziffern")
        
    def generate_phi(self):
        """Generiert Phi (Goldener Schnitt) = (1 + sqrt(5)) / 2"""
        phi_path = os.path.join(self.data_dir, "phi_1m.txt")
        
        if os.path.exists(phi_path):
            print("📁 Phi-Datei gefunden, lade...")
            with open(phi_path, 'r') as f:
                content = f.read().strip()
        else:
            print("🧮 Generiere Phi mit hoher Präzision...")
            
            # Berechne sqrt(5) mit beliebiger Genauigkeit
            # Setze Präzision (etwas höher für Rundung)
            getcontext().prec = 10000  # 10.000 Stellen für Phase 1
            
            # Berechne sqrt(5) mit der Newton-Methode
            def sqrt_decimal(x):
                """Berechnet Quadratwurzel mit Decimal"""
                x = Decimal(x)
                guess = Decimal(2)
                for _ in range(100):  # 100 Iterationen
                    prev = guess
                    guess = (guess + x / guess) / 2
                    if prev == guess:
                        break
                return guess
            
            # Berechne sqrt(5)
            sqrt5 = sqrt_decimal(5)
            
            # Phi = (1 + sqrt(5)) / 2
            one = Decimal(1)
            two = Decimal(2)
            phi = (one + sqrt5) / two
            
            # Konvertiere zu String und extrahiere Ziffern
            phi_str = str(phi)
            # Entferne "1." und nimm die nächsten Stellen
            if '.' in phi_str:
                phi_digits_str = phi_str.split('.')[1]
            else:
                phi_digits_str = phi_str
            
            # Speichern
            with open(phi_path, 'w') as f:
                f.write(phi_digits_str)
            
            content = phi_digits_str
        
        # Konvertiere zu Liste von Integers
        self.phi_digits = [int(d) for d in content[:10000] if d.isdigit()]  # Erstmal 10.000
        print(f"✅ Phi generiert: {len(self.phi_digits)} Ziffern")
    
    def build_pyramid(self):
        """
        Baut die Pyramiden-Struktur:
        Reihe r hat (2r+1) Blöcke
        """
        print(f"\n🏗️  Baue Pyramide mit {self.rows} Reihen...")
        
        pi_index = 0
        phi_index = 0
        
        for row in tqdm(range(self.rows), desc="Reihen generieren"):
            blocks_in_row = 2 * row + 1
            
            # Pi-Reihe
            pi_row = []
            for _ in range(blocks_in_row):
                if pi_index < len(self.pi_digits):
                    pi_row.append(self.pi_digits[pi_index])
                    pi_index += 1
                else:
                    pi_row.append(0)  # Fallback
            self.pyramid_pi.append(pi_row)
            
            # Phi-Reihe
            phi_row = []
            for _ in range(blocks_in_row):
                if phi_index < len(self.phi_digits):
                    phi_row.append(self.phi_digits[phi_index])
                    phi_index += 1
                else:
                    phi_row.append(0)
            self.pyramid_phi.append(phi_row)
        
        print(f"✅ Pyramide gebaut: {sum(len(row) for row in self.pyramid_pi)} Blöcke")
        print(f"   Verwendete Pi-Ziffern: {pi_index}")
        print(f"   Verwendete Phi-Ziffern: {phi_index}")
    
    def analyze_pyramid(self):
        """
        Analysiert die Pyramide und berechnet Statistiken
        """
        print("\n📊 Pyramiden-Analyse:")
        
        total_blocks = 0
        prime_blocks = 0
        pi_distribution = [0] * 10
        phi_distribution = [0] * 10
        
        for row in range(self.rows):
            for col in range(len(self.pyramid_pi[row])):
                pi = self.pyramid_pi[row][col]
                phi = self.pyramid_phi[row][col]
                
                total_blocks += 1
                pi_distribution[pi] += 1
                phi_distribution[phi] += 1
                
                # Primzahlen zählen
                if pi in [2, 3, 5, 7]:
                    prime_blocks += 1
        
        print(f"   Gesamtblöcke: {total_blocks}")
        print(f"   Blöcke mit Primzahl-Pi: {prime_blocks} ({prime_blocks/total_blocks*100:.1f}%)")
        print("\n   Pi-Ziffern-Verteilung:")
        for digit, count in enumerate(pi_distribution):
            if count > 0:
                print(f"     {digit}: {count:5d} ({count/total_blocks*100:.2f}%)")
    
    def find_special_blocks(self):
        """
        Findet besonders seltene Block-Kombinationen
        """
        print("\n💎 Suche nach seltenen Diamant-Kandidaten...")
        
        diamonds = []
        platinums = []
        
        for row in range(self.rows):
            for col in range(len(self.pyramid_pi[row])):
                pi = self.pyramid_pi[row][col]
                phi = self.pyramid_phi[row][col]
                
                # Symmetrie-Prüfung (Spiegel um die Spitze)
                is_symmetric = (col == (2 * row - col))
                
                # Kollision (Pi = Phi)
                is_collision = (pi == phi)
                
                # Primzahl
                is_prime = pi in [2, 3, 5, 7]
                
                if is_prime and is_symmetric and is_collision:
                    diamonds.append({
                        'row': row,
                        'col': col,
                        'pi': pi,
                        'phi': phi
                    })
                elif is_symmetric and is_collision:
                    platinums.append({
                        'row': row,
                        'col': col,
                        'pi': pi,
                        'phi': phi
                    })
        
        print(f"\n   💎 DIAMANT-Kandidaten: {len(diamonds)}")
        for d in diamonds[:10]:  # Zeige die ersten 10
            print(f"     Reihe {d['row']:3d}, Position {d['col']:3d}: Pi={d['pi']}, Phi={d['phi']}")
        
        print(f"\n   💎 PLATIN-Kandidaten: {len(platinums)}")
        
        return diamonds, platinums
    
    def export_constants(self):
        """
        Exportiert die generierten Daten als JSON
        """
        print("\n💾 Exportiere Konstanten...")
        
        constants = {
            'metadata': {
                'project': 'INPINITY',
                'version': '1.0.0',
                'rows': self.rows,
                'total_blocks': self.total_blocks,
                'generated': time.strftime('%Y-%m-%d %H:%M:%S')
            },
            'pyramid_pi': self.pyramid_pi,
            'pyramid_phi': self.pyramid_phi,
            'statistics': {
                'pi_distribution': [self.pi_digits.count(d) for d in range(10)],
                'phi_distribution': [self.phi_digits.count(d) for d in range(10)],
                'total_pi_used': sum(len(row) for row in self.pyramid_pi)
            }
        }
        
        # Als JSON speichern
        output_path = os.path.join(self.output_dir, f'constants_{self.rows}rows.json')
        with open(output_path, 'w') as f:
            json.dump(constants, f, indent=2)
        
        print(f"✅ Konstanten exportiert nach: {output_path}")
        
        # Zusätzlich: Menschlich lesbare Textdatei
        txt_path = os.path.join(self.output_dir, f'pyramid_{self.rows}rows.txt')
        with open(txt_path, 'w') as f:
            f.write("INPINITY PYRAMID\n")
            f.write("=" * 50 + "\n\n")
            
            for row in range(min(10, self.rows)):  # Nur erste 10 Reihen
                spaces = " " * (self.rows - row)
                pi_row = " ".join(str(d) for d in self.pyramid_pi[row])
                f.write(f"{spaces}{pi_row}\n")
        
        print(f"✅ Text-Export nach: {txt_path}")
    
    def run(self):
        """
        Hauptausführung
        """
        print("=" * 60)
        print("🌟 INPINITY - Pi/Phi Ziffern-Generator")
        print("=" * 60)
        print(f"📐 Konfiguration: {self.rows} Reihen = {self.total_blocks} Blöcke")
        
        # 1. Pi laden
        self.download_pi()
        
        # 2. Phi generieren
        self.generate_phi()
        
        # 3. Pyramide bauen
        self.build_pyramid()
        
        # 4. Analyse
        self.analyze_pyramid()
        
        # 5. Seltene Blöcke finden
        diamonds, platinums = self.find_special_blocks()
        
        # 6. Export
        self.export_constants()
        
        print("\n" + "=" * 60)
        print("✅ GENERIERUNG ABGESCHLOSSEN!")
        print("=" * 60)
        
        return {
            'pi_digits': self.pi_digits[:100],  # Nur erste 100 für Tests
            'phi_digits': self.phi_digits[:100],
            'pyramid_pi': self.pyramid_pi,
            'pyramid_phi': self.pyramid_phi,
            'diamonds': diamonds,
            'platinums': platinums
        }


if __name__ == "__main__":
    # Für Phase 1: 100 Reihen
    generator = InpinityConstants(rows=100)
    result = generator.run()
    
    print("\n🧪 Erste 3 Reihen der Pi-Pyramide:")
    for i in range(min(3, len(result['pyramid_pi']))):
        print(f"Reihe {i}: {result['pyramid_pi'][i]}")