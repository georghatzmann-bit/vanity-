#!/usr/bin/env python3
"""Sucht eine Falle in GDScript: Steht in einer Zeile "if a: x; if b: y" und darunter auf gleicher Hoehe elif oder else, dann gehoert dieses zum INNEREN if.
Aufruf: python3 tools/falle.py [datei.gd ...]   ohne Angabe: scripts und dev. Ist das innere if gemeint, steht am Zeilenende "# innen". Ende 1, wenn etwas gefunden wurde."""
import glob, os, re, sys

def zeilen(p):
    L = open(p, encoding="utf8").read().split("\n")
    hoch = lambda q: len(q) - len(q.lstrip("\t"))
    for i in range(len(L) - 1):
        x, y = L[i], L[i + 1]
        if not re.match(r"\t*(elif|else)\b", y) or hoch(x) != hoch(y): continue
        if x.rstrip().endswith("# innen"): continue          # hier ist das innere if gemeint
        ohne = re.sub(r'"(?:[^"\\]|\\.)*"', '""', x); ohne = re.sub(r"\s#.*$", "", ohne)
        w = re.findall(r"(?:^|[;:])\s*(if|elif|else|for|while)\b", ohne.strip())          # ein for oder while kennt kein else, das stoert also nicht
        if len(w) > 1 and w[0] in ("if", "elif", "else") and "if" in w[1:]: yield i + 1, x.strip(), y.strip()

def main():
    da = os.path.dirname(os.path.abspath(__file__)) + "/../game"
    f = sys.argv[1:] or sorted(glob.glob(da + "/scripts/**/*.gd", recursive=True) + glob.glob(da + "/dev/*.gd")); n = 0
    for p in f:
        for i, x, y in zeilen(p): n += 1; print("FALLE %s:%d  %s  ||  %s" % (os.path.relpath(p, da), i, x[:150], y[:50]))
    print("Falle elif/else am inneren if: %d" % n); sys.exit(1 if n else 0)

if __name__ == "__main__": main()
