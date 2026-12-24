#!/usr/bin/env python3
"""Baut ein kleines kuenstliches Spiel zum Pruefen: python3 testspiel.py <ordner> <exe-vorlage|-> [MB der .pck] [Keim]
exe-vorlage: eine echte kleine EXE (im Windows-Ablauf), "-" = nur ein MZ-Kopf."""
import os, random, shutil, sys
o, vorlage = sys.argv[1:3]; mb = float(sys.argv[3]) if len(sys.argv) > 3 else 12; r = random.Random(int(sys.argv[4]) if len(sys.argv) > 4 else 1)
os.makedirs(o + "/lizenzen/Übersicht", exist_ok=True)
if vorlage == "-": open(o + "/ZweitaktHeimsheim.exe", "wb").write(b"MZ" + r.randbytes(300000))
else: shutil.copyfile(vorlage, o + "/ZweitaktHeimsheim.exe")
with open(o + "/ZweitaktHeimsheim.pck", "wb") as f:
    f.write(b"GDPC")
    for _ in range(int(mb * 4)): f.write(r.randbytes(200 * 1024) + b"\0" * (56 * 1024))
open(o + "/lizenzen/Übersicht/Schriften und Quellen.txt", "w", encoding="utf8").write("Barlow Condensed, Inter: SIL OFL 1.1\n")
open(o + "/leer.cfg", "w").close()
