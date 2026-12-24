#!/usr/bin/env python3
"""Packt das exportierte Spiel in Teile fuer die Veroeffentlichung und schreibt manifest.json.

  python3 paket.py <ordner-mit-spiel> [--aus=dist/paket] [--version=1.0.0] [--basis=URL] [--seite=URL] [--teil-mb=1400]

Jeder Teil ist eine eigenstaendige ZIP. Die EXE liegt immer ganz in Teil 1. Passt eine grosse Datei (meist die .pck) nicht mehr
in einen Teil, wird sie dort geteilt; das Setup schreibt die Stuecke direkt hintereinander und prueft jedes einzeln.
"""
import hashlib, json, os, re, sys, zipfile
HIER = os.path.dirname(os.path.abspath(__file__)); INST = os.path.dirname(HIER); WURZEL = os.path.dirname(INST)
MB = 1024 * 1024; BLOCK = MB; TEILBAR_AB = 64 * MB; UEBERFLUESSIG = re.compile(r"(\.console\.exe|\.pdb|\.log|\.tmp|/?\.DS_Store|Thumbs\.db)$", re.I)

def abbruch(t): print("FEHLER:", t, file=sys.stderr); sys.exit(1)

def main():
    arg = [a for a in sys.argv[1:] if not a.startswith("--")]; opt = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
    if len(arg) != 1 or not os.path.isdir(arg[0]): abbruch(__doc__)
    spiel = os.path.abspath(arg[0]); fest = json.load(open(INST + "/paket.json", encoding="utf8")); projekt = open(WURZEL + "/game/project.godot", encoding="utf8").read()
    lies = lambda k, sonst: (re.search(r'^%s="([^"]*)"' % re.escape(k), projekt, re.M) or [0, sonst])[1]
    version = opt.get("version") or lies("config/version", "1.0.0"); exe = fest["exe"]
    if not re.fullmatch(r"\d+(\.\d+){1,3}", version): abbruch("Version muss wie 1.0.0 aussehen: " + version)
    if not os.path.isfile(spiel + "/" + exe): abbruch("%s fehlt in %s" % (exe, spiel))
    if open(spiel + "/" + exe, "rb").read(2) != b"MZ": abbruch(exe + " ist keine Windows-EXE")
    aus = os.path.abspath(opt.get("aus", WURZEL + "/dist/paket")); os.makedirs(aus, exist_ok=True)
    grenze = int(float(opt.get("teil-mb", fest["teil_mb"])) * MB); teilbar = min(TEILBAR_AB, grenze // 4)

    dateien = []
    for d, _, fs in os.walk(spiel):
        for f in sorted(fs):
            p = os.path.join(d, f); rel = os.path.relpath(p, spiel).replace(os.sep, "/")
            if not UEBERFLUESSIG.search(rel): dateien.append((rel, os.path.getsize(p)))
    dateien.sort(key=lambda x: (x[0] != exe, x[1] > teilbar, x[0]))
    gesamt = sum(g for _, g in dateien); n = max(1, -(-gesamt // grenze)); soll = min(grenze, max(-(-gesamt // n), dateien[0][1]))
    if dateien[0][1] > grenze: abbruch("%s ist groesser als ein Teil. Bitte ohne eingebettete .pck exportieren (binary_format/embed_pck=false)." % exe)
    # Plan: Teile der Reihe nach fuellen, grosse Dateien an der Grenze teilen
    plan = [[]]; voll = 0; baum = {}
    for rel, g in dateien:
        ab = 0; baum[rel] = []
        while True:
            rest = g - ab; platz = soll - voll
            if rest <= platz or (plan[-1] == [] and rest <= soll): nimm = rest
            elif g > teilbar and platz >= teilbar // 2: nimm = platz
            else: plan.append([]); voll = 0; continue
            plan[-1].append((rel, ab, nimm)); baum[rel].append((len(plan) - 1, ab, nimm)); voll += nimm; ab += nimm
            if ab >= g: break
    for f in os.listdir(aus):
        if re.fullmatch(r"ZWEITAKT-Heimsheim-App-.*\.zip|manifest\.json", f): os.remove(aus + "/" + f)
    namen = {rel: (lambda i, rel=rel: rel if len(baum[rel]) == 1 else "%s.stueck%d" % (rel, i + 1)) for rel in baum}
    teile = []; summen = {}
    for i, inhalt in enumerate(plan):
        name = "ZWEITAKT-Heimsheim-App-%s-win-x64.teil%d.zip" % (version, i + 1); pfad = aus + "/" + name; roh = 0
        with zipfile.ZipFile(pfad, "w", zipfile.ZIP_DEFLATED, allowZip64=True, compresslevel=6) as z:
            for rel, ab, nimm in inhalt:
                k = [x[1] for x in baum[rel]].index(ab); zi = zipfile.ZipInfo(namen[rel](k), (2026, 1, 1, 0, 0, 0)); zi.compress_type = zipfile.ZIP_DEFLATED; zi.external_attr = 0o644 << 16; zi.file_size = nimm; h = hashlib.sha256()
                with open(spiel + "/" + rel, "rb") as q, z.open(zi, "w", force_zip64=nimm > 2000 * MB) as w:
                    q.seek(ab); rest = nimm
                    while rest > 0:
                        b = q.read(min(BLOCK, rest))
                        if not b: abbruch("Datei wurde beim Packen kuerzer: " + rel)
                        w.write(b); h.update(b); rest -= len(b)
                summen[rel, ab] = h.hexdigest(); roh += nimm
        h = hashlib.sha256()
        with open(pfad, "rb") as q:
            for b in iter(lambda: q.read(BLOCK), b""): h.update(b)
        g = os.path.getsize(pfad); teile.append(dict(name=name, groesse=g, entpackt=roh, sha256=h.hexdigest(), url=""))
        if g > 1999 * 1000 * 1000: abbruch(name + " ist zu gross fuer GitHub (2 GB)")
        print("  %s  %.1f MB (entpackt %.1f MB)" % (name, g / 1e6, roh / 1e6), flush=True)
    sicher = re.sub(r'[:*?"<>|/\\]', "-", lies("config/name", fest["name"]))            # so benennt Godot den Ordner unter app_userdata
    m = dict(name=fest["name"], version=version, exe=exe, basis=opt.get("basis", fest["basis"]).replace("{version}", version), seite=opt.get("seite", fest["seite"]).replace("{version}", version), spielstand=sicher, teile=teile,
             dateien=[dict(pfad=rel, groesse=g, stuecke=[dict(name=namen[rel](k), teil=t, groesse=n_, sha256=summen[rel, ab]) for k, (t, ab, n_) in enumerate(baum[rel])]) for rel, g in dateien])
    with open(aus + "/manifest.json", "w", encoding="utf8") as f: json.dump(m, f, ensure_ascii=False, indent=1)
    print("Paket %s: %d Dateien, %d Teile, %.1f MB laden, %.1f MB entpackt -> %s" % (version, len(dateien), len(teile), sum(t["groesse"] for t in teile) / 1e6, gesamt / 1e6, aus))
main()
