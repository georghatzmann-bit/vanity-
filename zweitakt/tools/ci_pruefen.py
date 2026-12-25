#!/usr/bin/env python3
"""Pruefungen fuer den Bau auf dem GitHub-Rechner. Rueckgabe 1, sobald etwas nicht stimmt.

  ci_pruefen.py version             VERSION.txt, project.godot und Export-Vorgaben nennen dieselbe Version; gibt sie aus
  ci_pruefen.py baked <gruppe>      game/baked vollstaendig? Vergleich mit tools/ci_baked.json (Anzahl und Groesse je Dateigruppe)
  ci_pruefen.py baked-merken        schreibt tools/ci_baked.json aus dem jetzigen game/baked (nach gewollten Aenderungen an den Backdaten)
  ci_pruefen.py import              jede importierte Datei hat ihr Ergebnis in game/.godot/imported
  ci_pruefen.py anleitung <ziel>    schreibt ANLEITUNG.txt fuer den Download (Vorlage tools/ci_anleitung.txt, Neuigkeiten aus VERSION.txt ab Zeile 2)
  ci_pruefen.py spuren <pfad...>    keine Entwicklerpfade, Zugangsschluessel, Mailadressen, Spielstaende in dem, was ausgeliefert wird
"""
import collections, json, os, re, subprocess, sys
WURZEL = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); G = WURZEL + "/game"; SOLL = WURZEL + "/tools/ci_baked.json"
GRUPPEN = {"himmel": r"^(himmel|fx_)", "boden": r"^(ground|ortho_array)", "gebaeude": r"^buildings_", "platz": r"^(natur/|props\.|leben/)"}

def muster(p): return re.sub(r"\.uid$", "", re.sub(r"_-?\d+(_-?\d+)?(?=\.)", "_*", p))
def baked():
    z = collections.OrderedDict()
    for d, _, fs in os.walk(G + "/baked"):
        for f in fs:
            p = os.path.relpath(os.path.join(d, f), G + "/baked").replace(os.sep, "/")
            if p.startswith("bld_raw") or p.endswith((".uid", ".import")): continue
            e = z.setdefault(muster(p), [0, 0]); e[0] += 1; e[1] += os.path.getsize(os.path.join(d, f))
    return dict(sorted(z.items()))
def baked_pruefen(gruppe):
    if gruppe not in GRUPPEN: sys.exit("Gruppen: " + " ".join(GRUPPEN))
    soll = json.load(open(SOLL)); ist = baked(); schlecht = []; w = re.compile(GRUPPEN[gruppe]); summe = 0
    for p, (n, g) in soll.items():
        if not w.search(p): continue
        a, b = ist.get(p, (0, 0)); summe += b
        u, o = (.4, 2.5) if g < 1e6 else (.75, 1.33)          # kleine Dateien (Schilder, Listen) duerfen staerker schwanken
        z = .25 * n if "haube_" in p else 0          # wie viele Kacheln eine Feldhaube bekommen, haengt vom Luftbild ab
        if abs(a - n) > z or not u * g - 4096 <= b <= o * g + 4096: schlecht.append(f"  {p}: {a} Dateien mit {b} Byte, erwartet {n} mit etwa {g}")
    if schlecht: print("FEHLER: game/baked stimmt nicht (" + gruppe + "):", *schlecht, sep="\n"); return 1
    print(f"game/baked {gruppe}: vollstaendig, {summe / 1e6:.0f} MB"); return 0

def version():
    v = open(WURZEL + "/VERSION.txt", encoding="utf8").readline().strip(); fehler = []
    if not re.fullmatch(r"\d+(\.\d+){1,3}", v): fehler.append("VERSION.txt: erste Zeile muss nur die Version sein, z. B. 0.1.0")
    p = (re.search(r'^config/version="([^"]*)"', open(G + "/project.godot", encoding="utf8").read(), re.M) or [0, "?"])[1]
    if p != v: fehler.append(f'game/project.godot: config/version ist "{p}", VERSION.txt sagt "{v}"')
    for q in re.findall(r'^application/(?:file|product)_version="([^"]*)"', open(G + "/export_presets.cfg", encoding="utf8").read(), re.M):
        if (q + ".0.0.0").split(".")[:3] != (v + ".0.0.0").split(".")[:3]: fehler.append(f'game/export_presets.cfg: Version "{q}" passt nicht zu {v}')
    if fehler: print("FEHLER:", *fehler, sep="\n  ", file=sys.stderr); return 1
    print(v); return 0

def importiert():
    n = 0; fehlt = []
    for d, ds, fs in os.walk(G):
        ds[:] = [x for x in ds if x != ".godot" and not os.path.exists(os.path.join(d, x, ".gdignore"))]
        for f in fs:
            if not f.endswith(".import") or not os.path.exists(os.path.join(d, f[:-7])): continue
            t = open(os.path.join(d, f), encoding="utf8").read(); n += 1; m = re.search(r"^dest_files=\[(.*)\]", t, re.M | re.S)
            ziele = re.findall(r'"res://([^"]+)"', m[1]) if m else []
            if "valid=false" in t or any(not os.path.exists(G + "/" + z) for z in ziele): fehlt.append(os.path.relpath(os.path.join(d, f[:-7]), G))
    if fehlt or not n: print(f"FEHLER: {len(fehlt)} von {n} Dateien sind nicht importiert:", *fehlt[:30], sep="\n  "); return 1
    print(f"{n} importierte Dateien, alle vollstaendig"); return 0

def anleitung(ziel):
    z = open(WURZEL + "/VERSION.txt", encoding="utf8").read().splitlines(); m = json.load(open(WURZEL + "/dist/ablage/fest/manifest.json", encoding="utf8")); gb = lambda b: ("%.1f" % (b / 1e9)).replace(".", ",")
    platz = -(-2 * m["entpackt"] // 10**9); laden = gb(m["download"])          # ein Update baut die neue Fassung neben der alten, darum etwas Luft
    neu = "\n".join("- " + x.strip().lstrip("- ") for x in z[1:] if x.strip()) or "- kleine Verbesserungen"
    t = open(WURZEL + "/tools/ci_anleitung.txt", encoding="utf8").read().replace("{version}", z[0].strip()).replace("{platz}", str(platz)).replace("{laden}", laden).replace("{neu}", neu)
    with open(ziel, "w", encoding="utf-8-sig", newline="\r\n") as f: f.write(t)
    print(ziel, len(t), "Zeichen, Platz", platz, "GB"); return 0

# Was in einer oeffentlichen Fassung nichts verloren hat: grob mit grep suchen (schnell genug fuer mehrere GB), dann genau pruefen.
# Die Adresse dieses Repositorys ist erlaubt, der Launcher nennt sie.
SPUREN = [("Entwicklerpfad", r"/tmp/claude|scratchpad/|/home/[a-z][a-z0-9_.-]+/.{0,14}|/root/\.|/Users/[A-Za-z]|[A-Z]:\\+Users\\+[A-Za-z]", r"\\Users\\+Public|/home/runner/(?!work/vanity)"),      # /home/runner: Baurechner der Godot-Macher
          ("Schluessel", r"gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|sk-(ant|proj)-[A-Za-z0-9_-]{20,}|xox[abpr]-[A-Za-z0-9-]{10,}|-----BEGIN [A-Z ]*PRIVATE KEY-----.{0,3}[A-Za-z0-9+/]{20}", None),
          ("Mailadresse", r"[A-Za-z0-9][A-Za-z0-9_.+-]{2,40}@(gmail|gmx|web|outlook|hotmail|yahoo|icloud|t-online|proton|anthropic)[.][a-z]{2,4}", None),
          ("Name aus dem Konto", r".{0,24}georg" r"hatz" r"mann.{0,24}", r"github\.com/(repos/)?georg" r"hatz" r"mann-bit/vanity-")]
def spuren(pfade):
    treffer = []; n = 0; menge = 0; stand = re.compile(r"(spielstand|savegame|lauf|settings)\.(json|cfg|save)$|\.(log|pdb|blend1?|env)$|(^|/)(dev|\.git)/", re.I)
    for w in pfade:
        if not os.path.exists(w): print("FEHLER: gibt es nicht:", w); return 1
        for f in ([w] if os.path.isfile(w) else [os.path.join(d, x) for d, _, fs in os.walk(w) for x in fs]):
            n += 1; menge += os.path.getsize(f); rel = os.path.relpath(f, w) if os.path.isdir(w) else os.path.basename(f)
            if stand.search(rel.replace(os.sep, "/")): treffer.append(("Datei gehoert nicht hinein", rel, ""))
    for name, grob, erlaubt in SPUREN:
        r = subprocess.run(["grep", "-raobE", "--", grob, *pfade], capture_output=True, env={**os.environ, "LC_ALL": "C"})
        if r.returncode > 1: print("FEHLER: grep:", r.stderr.decode("latin1")[:400]); return 1
        for z in r.stdout.decode("latin1").splitlines():
            if not (erlaubt and re.search(erlaubt, z)): treffer.append((name, z[:220].encode("unicode_escape").decode(), ""))
    if treffer:
        print(f"FEHLER: {len(treffer)} Spuren, die nicht veroeffentlicht werden duerfen:")
        for a, b, _ in treffer[:40]: print(f"  {a}: {b}")
        return 1
    print(f"keine Spuren gefunden ({n} Dateien, {menge / 1e6:.0f} MB durchsucht)"); return 0

a = sys.argv[1:]
if a[:1] == ["version"]: sys.exit(version())
if a[:1] == ["baked"] and len(a) == 2: sys.exit(baked_pruefen(a[1]))
if a == ["baked-merken"]: z = baked(); json.dump(z, open(SOLL, "w"), indent=0); print(len(z), "Dateigruppen gemerkt"); sys.exit(0)
if a == ["import"]: sys.exit(importiert())
if a[:1] == ["anleitung"] and len(a) == 2: sys.exit(anleitung(a[1]))
if a[:1] == ["spuren"] and len(a) > 1: sys.exit(spuren(a[1:]))
sys.exit(__doc__)
