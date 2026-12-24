#!/usr/bin/env python3
"""Schriften fuer das Setup aus den Spielschriften (game/assets/ui/fonts, SIL OFL 1.1).
WPF kann keine variablen Schriften: aus inter.ttf werden zwei feste Schnitte mit kleinerem Zeichenvorrat. Aufruf: python3 installer/kunst/schrift.py (braucht fontTools)"""
import os, shutil
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
HIER = os.path.dirname(os.path.abspath(__file__)); VON = os.path.join(HIER, "../../game/assets/ui/fonts/"); NACH = os.path.join(HIER, "../assets/schrift/")
os.makedirs(NACH, exist_ok=True)
for n in ("600", "600i", "700", "900i"): shutil.copyfile(VON + "barlow_condensed_%s.ttf" % n, NACH + "BarlowCondensed-%s.ttf" % n)
for n in os.listdir(VON):
    if n.startswith("OFL_") and n.endswith(".txt"): shutil.copyfile(VON + n, NACH + n)
ZEICHEN = list(range(0x20, 0x250)) + list(range(0x2010, 0x2040)) + [0x20AC, 0x2190, 0x2192, 0x2197, 0x2212]
for staerke, name, klasse in ((430, "Regular", 400), (600, "SemiBold", 600)):
    f = instancer.instantiateVariableFont(TTFont(VON + "inter.ttf"), {"opsz": 16, "wght": staerke}, inplace=False)
    s = subset.Subsetter(subset.Options(layout_features=["*"], name_IDs=["*"], notdef_outline=True)); s.populate(unicodes=ZEICHEN); s.subset(f)
    t = f["name"]
    for r in list(t.names):
        if r.nameID in (16, 17, 21, 22, 25): t.removeNames(nameID=r.nameID)
    for i, v in ((1, "Inter" if klasse == 400 else "Inter SemiBold"), (2, "Regular"), (3, "Inter-%s-ZT" % name), (4, "Inter " + name), (6, "Inter-" + name)): t.setName(v, i, 3, 1, 0x409)
    if klasse != 400: t.setName("Inter", 16, 3, 1, 0x409); t.setName(name, 17, 3, 1, 0x409)
    f["OS/2"].usWeightClass = klasse
    if "STAT" in f: del f["STAT"]
    f.save(NACH + "Inter-%s.ttf" % name); print(name, os.path.getsize(NACH + "Inter-%s.ttf" % name) // 1024, "KB")
