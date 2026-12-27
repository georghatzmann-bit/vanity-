#!/usr/bin/env python3
"""Macht aus einem exportierten Spiel den fertigen Ablage-Ordner fuer den Launcher.

  python3 tools/ablage.py dist/app --version=0.2.0 --launcher=dist/ZWEITAKT-Launcher.exe --aus=dist/ablage
  python3 tools/ablage.py --pruefen=dist/ablage [--spiel=dist/app]          liest alles zurueck und vergleicht Pruefsummen
  python3 tools/ablage.py --vergleich=dist/ablage --alt=<aeltere ablage>    wie viel ein Update laedt

Schalter: --alt=ORDNER (aeltere Ablage: gleiche Stuecke werden nicht neu gepackt, am Ende steht die Update-Groesse da)  --neues=VERSION.txt  --archiv=installer/neuigkeiten.txt  --zusatz=installer/zusatz  --kerne=N  --schnell

Ergebnis (Vertrag mit tools/ablegen.sh und installer/setup/Paket.cs):
  <aus>/version/zweitakt-<V>-teilN.bin              Sammeldateien, hoechstens 1900 MB, darin die Stuecke hintereinander; gelesen wird mit HTTP-Range
  <aus>/version/zweitakt-<V>-verzeichnis.json.gz    welche Datei aus welchen Stuecken besteht und wo jedes Stueck liegt
  <aus>/fest/ZWEITAKT-Launcher.exe
  <aus>/fest/manifest.json                          klein: Version, Neuigkeiten aller Versionen, Pruefsumme des Verzeichnisses und des Launchers
  <aus>/fest/*                                      was in installer/zusatz/ liegt: Bilder und Filme, die der Launcher bei Bedarf nachlaedt

Damit ein Update klein bleibt, wird da geschnitten, wo sich Inhalte aendern koennen: in der .pck an den Grenzen der Dateien darin, in grossen Dateien nach Inhalt.
Gleicher Inhalt gibt so in jeder Version dieselben Stuecke, auch wenn er in der .pck an eine andere Stelle rutscht.
"""
import gzip, hashlib, json, lzma, multiprocessing, multiprocessing.pool, os, re, struct, sys, time, zlib
import numpy as np
WURZEL = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); MB = 1 << 20; FORMAT = 2
KLEIN, ZIEL, GROSS = MB // 2, MB, 2 * MB                 # Stueckgroesse in grossen Dateien: mindestens, etwa, hoechstens
BUND_AB, BUND_BIS, EINZELN = 96 << 10, 640 << 10, 256 << 10   # kleine Dateien der .pck kommen buendelweise in ein Stueck
SAMMEL = 1900 * MB; UEBERFLUESSIG = re.compile(r"(\.console\.exe|\.pdb|\.log|\.tmp|/?\.DS_Store|Thumbs\.db)$", re.I)

def abbruch(t): print("FEHLER:", t, file=sys.stderr); sys.exit(1)
def sha(b): return hashlib.sha256(b).hexdigest()
def exe_version(p):
    """Version, die wirklich in der EXE steht (VS_FIXEDFILEINFO). Stuende in manifest.json eine andere, holten sich die Launcher bei jedem Start dieselbe Datei neu"""
    b = open(p, "rb").read(); i = b.rfind(b"\xbd\x04\xef\xfe")
    if i < 0 or i + 16 > len(b): return ""
    ms, ls = struct.unpack("<II", b[i + 8:i + 16]); return "%d.%d.%d" % (ms >> 16, ms & 65535, ls >> 16)

def helfer(n):
    """Mehrere Kerne. Unter Windows gibt es kein fork, dort reichen Faeden: Packen und Pruefsummen rechnen ohnehin ausserhalb von Python"""
    return multiprocessing.get_context("fork").Pool(n) if hasattr(os, "fork") else multiprocessing.pool.ThreadPool(n)

def sha_datei(p):
    with open(p, "rb") as f: return hashlib.file_digest(f, "sha256").hexdigest()

# ---------------------------------------------------------------- Schneiden
RAD = np.random.default_rng(20261224).integers(0, 1 << 32, 256, dtype=np.uint32)      # feste Zahlen: gleicher Inhalt, gleiche Schnitte
def schnitte(b):
    """Grenzen in einem grossen Block nach Inhalt (rollende Summe ueber 32 Byte)."""
    n = len(b)
    if n <= GROSS: return [n]
    h = RAD[np.frombuffer(b, np.uint8)]
    for k in (1, 2, 4, 8, 16): x = h.copy(); x[k:] += h[:-k] << np.uint32(k); h = x
    treffer = np.flatnonzero(h >> np.uint32(32 - 19) == 0) + 1; aus = []; ab = 0            # etwa jede 512 KB ein Treffer, plus Mindestabstand
    while n - ab > GROSS:
        i = np.searchsorted(treffer, ab + KLEIN); g = int(treffer[i]) if i < len(treffer) else n
        ab = g if g - ab <= GROSS else ab + GROSS; aus.append(ab)
    if n - ab: aus.append(n)
    return aus

def pck_grenzen(p):
    """Anfaenge der Dateien in einer Godot-.pck, dazu Kopf und Verzeichnis. None = kein bekanntes Format."""
    with open(p, "rb") as f:
        k = f.read(40)
        if len(k) < 40 or k[:4] != b"GDPC": return None
        fmt, = struct.unpack("<I", k[4:8]); flags, basis, vz = struct.unpack("<IQQ", k[20:40])
        if fmt not in (3, 4) or not flags & 2: return None
        gross = os.path.getsize(p); f.seek(vz); r = f.read(gross - vz)
    n, = struct.unpack_from("<I", r); i = 4; e = []
    for _ in range(n):
        l, = struct.unpack_from("<I", r, i); name = r[i + 4:i + 4 + l].rstrip(b"\0"); ab, g = struct.unpack_from("<QQ", r, i + 4 + l); i += 4 + l + 36; e.append((basis + ab, g, name))
    e.sort(); ab = [x[0] for x in e]
    if any(a + g > b for (a, g, _), b in zip(e, ab[1:] + [vz])) or basis > (ab[0] if ab else vz): return None
    return e, vz, gross

def plan(p):
    """Schnittstellen einer Datei: Liste (ab, laenge)."""
    gross = os.path.getsize(p); k = pck_grenzen(p) if p.endswith(".pck") else None; f = open(p, "rb"); aus = []
    def block(ab, n):
        f.seek(ab); vor = 0
        for g in schnitte(f.read(n)): aus.append((ab + vor, g - vor)); vor = g
    if k is None:
        # 256 MB am Stueck lesen; die Schnitte haengen nur vom Inhalt ab, ein fester Schnitt alle 256 MB schadet nicht
        for ab in range(0, gross, 256 * MB): block(ab, min(256 * MB, gross - ab))
        return aus
    e, vz, _ = k; ab = [x[0] for x in e] + [vz]; aus.append((0, ab[0])); bund = None
    def zu():
        nonlocal bund
        if bund: aus.append((bund[0], bund[1])); bund = None
    for i, (o, g, name) in enumerate(e):
        n = ab[i + 1] - o
        if n >= EINZELN: zu(); block(o, n); continue
        bund = (bund[0], bund[1] + n) if bund else (o, n)
        if bund[1] >= BUND_BIS or bund[1] >= BUND_AB and zlib.crc32(name) % 6 == 0: zu()
    zu(); block(vz, gross - vz); return [x for x in aus if x[1]]

# ---------------------------------------------------------------- Packen. art = 0 roh, sonst 1 + LZMA-Kennbyte + 1000 * Spaltenbreite
def umsortiert(b, n):
    if n < 2: return b
    m = len(b) // n * n; return np.frombuffer(b, np.uint8, m).reshape(-1, n).T.tobytes() + b[m:]
def zurueck(b, n):
    if n < 2: return b
    m = len(b) // n * n; return np.frombuffer(b, np.uint8, m).reshape(n, -1).T.tobytes() + b[m:]
SORTEN = ((3, 0, 2, 0), (0, 4, 4, 0), (3, 0, 2, 2), (3, 0, 2, 4))        # lc, lp, pb, Spalten: allgemein, Texturbloecke, 16-Bit-Ton, Kommazahlen
def lz(b, s, stufe):
    lc, lp, pb, sp = s; return lzma.compress(umsortiert(b, sp), lzma.FORMAT_RAW, filters=[dict(id=lzma.FILTER_LZMA1, preset=stufe, lc=lc, lp=lp, pb=pb, dict_size=max(4096, len(b)))])
def packen(b, stufe=6):
    if len(b) > 512 << 10 and len(zlib.compress(b[len(b) // 2:][:256 << 10], 1)) > .985 * min(256 << 10, len(b) // 2) and len(lz(b[len(b) // 3:][:192 << 10], SORTEN[2], 1)) > .97 * (192 << 10): return 0, b      # Schon-Gepacktes nicht lange probieren
    probe = b if len(b) <= 256 << 10 else b[len(b) // 2:][:256 << 10]
    s = min(SORTEN, key=lambda s: len(lz(probe, s, 1))); k = lz(b, s, stufe)
    return (1 + (s[2] * 5 + s[1]) * 9 + s[0] + 1000 * s[3], k) if len(k) < .97 * len(b) else (0, b)
def auspacken(art, k, n):
    if art == 0: return k
    p = (art - 1) % 1000; d = lzma.LZMADecompressor(lzma.FORMAT_RAW, filters=[dict(id=lzma.FILTER_LZMA1, lc=p % 9, lp=p // 9 % 5, pb=p // 45, dict_size=max(4096, n))])
    return zurueck(d.decompress(k, n), art // 1000)

def arbeit(x):
    p, ab, n, bekannt, stufe = x
    with open(p, "rb") as f: f.seek(ab); b = f.read(n)
    if len(b) != n: raise IOError("Datei wurde beim Packen kuerzer: " + p)
    h = sha(b)
    if h in bekannt: return h, None, None
    art, k = packen(b, stufe)
    if auspacken(art, k, n) != b: raise ValueError("Packen ging schief: %s ab %d" % (p, ab))
    return h, art, k
BEKANNT = {}
def arbeit_kurz(x): return arbeit((x[0], x[1], x[2], BEKANNT, x[3]))

# ---------------------------------------------------------------- Ablage lesen
class Ablage:
    def __init__(s, ordner):
        s.o = os.path.abspath(ordner); s.m = json.load(open(s.o + "/fest/manifest.json", encoding="utf8")); v = s.m["verzeichnis"]; roh = open(s.o + "/version/" + v["name"], "rb").read()
        if len(roh) != v["groesse"] or sha(roh) != v["sha256"]: abbruch("Verzeichnis passt nicht zur manifest.json")
        s.v = json.loads(gzip.decompress(roh)); s.nach = {x[5]: i for i, x in enumerate(s.v["stuecke"])}
    def gepackt(s, i):
        x = s.v["stuecke"][i]
        with open(s.o + "/version/" + s.v["sammel"][x[1]]["name"], "rb") as f: f.seek(x[2]); return f.read(x[3])
def eins_pruefen(x): b = auspacken(x[2], AB.gepackt(x[0]), x[1]); return x[0] if len(b) != x[1] or sha(b) != x[3] else -1

def pruefen(ordner, spiel=None, kerne=2):
    global AB; AB = a = Ablage(ordner); v = a.v; m = a.m; t = time.time()
    for s in v["sammel"]:
        p = a.o + "/version/" + s["name"]
        if os.path.getsize(p) != s["groesse"] or s["groesse"] > SAMMEL or sha_datei(p) != s["sha256"]: abbruch("Sammeldatei stimmt nicht: " + s["name"])
    if set(os.listdir(a.o + "/version")) != {s["name"] for s in v["sammel"]} | {m["verzeichnis"]["name"]}: abbruch("In version/ liegen fremde Dateien")
    for n in os.listdir(a.o + "/version") + os.listdir(a.o + "/fest"):
        if not re.fullmatch(r"[A-Za-z0-9._-]+", n): abbruch("Dateiname geht bei GitHub nicht: " + n)
    with helfer(kerne) as pool:
        kaputt = [i for i in pool.imap_unordered(eins_pruefen, [(i, x[0], x[4], x[5]) for i, x in enumerate(v["stuecke"])], 8) if i >= 0]
    if kaputt: abbruch("%d Stuecke lassen sich nicht auspacken" % len(kaputt))
    for d in v["dateien"]:
        if sum(v["stuecke"][i][0] for i in d["stuecke"]) != d["groesse"]: abbruch("Groesse passt nicht: " + d["pfad"])
        if spiel:
            with open(spiel + "/" + d["pfad"], "rb") as f:
                for i in d["stuecke"]:
                    if sha(f.read(v["stuecke"][i][0])) != v["stuecke"][i][5]: abbruch("Inhalt anders als im Spiel: " + d["pfad"])
    l = m["launcher"]; p = a.o + "/fest/" + l["name"]
    if os.path.getsize(p) != l["groesse"] or sha_datei(p) != l["sha256"]: abbruch("Launcher passt nicht zur manifest.json")
    if set(os.listdir(a.o + "/fest")) != {l["name"], "manifest.json"} | {z["name"] for z in m.get("zusatz", [])}: abbruch("In fest/ liegen fremde Dateien oder es fehlt eine")
    for z in m.get("zusatz", []):
        if os.path.getsize(a.o + "/fest/" + z["name"]) != z["groesse"] or sha_datei(a.o + "/fest/" + z["name"]) != z["sha256"]: abbruch("Zusatzdatei passt nicht: " + z["name"])
    print("Ablage geprueft: Version %s, %d Dateien, %d Stuecke, alles stimmt (%.0f s)" % (v["version"], len(v["dateien"]), len(v["stuecke"]), time.time() - t))

def vergleich(neu, alt):
    n, a = Ablage(neu), Ablage(alt); da = set(a.nach); laden = [x for x in n.v["stuecke"] if x[5] not in da]; g = sum(x[3] for x in laden)
    print("Update %s -> %s: laedt %.2f MB in %d Stuecken (Spiel ganz: %.1f MB), nimmt %.1f MB vom alten Spiel" % (a.v["version"], n.v["version"], (g + n.m["verzeichnis"]["groesse"]) / 1e6, len(laden), n.m["download"] / 1e6, sum(x[0] for x in n.v["stuecke"] if x[5] in da) / 1e6)); return g

# ---------------------------------------------------------------- Neuigkeiten aus VERSION.txt
def abschnitte(datei, version):
    """Liest "Neu in 0.2.1 (25.12.2026):" mit Punkten "- ..." darunter. Datum und "Bild: name.jpg" (Datei aus installer/zusatz/) sind freiwillig"""
    aus = []; z = open(datei, encoding="utf8").read().splitlines() if os.path.isfile(datei) else []
    for i, l in enumerate(z):
        l = l.strip(); k = re.fullmatch(r"Neu in ([0-9.]+[0-9])(.*)", l); d = k and re.search(r"(\d{1,2})\.(\d{1,2})\.(20\d\d)", k.group(2)); b = re.fullmatch(r"Bild: *([A-Za-z0-9._-]+)", l)
        if k: aus.append(dict(version=k.group(1), datum="%s-%02d-%02d" % (d[3], int(d[2]), int(d[1])) if d else "", bild="", punkte=[]))
        elif b and aus: aus[-1]["bild"] = b.group(1)
        elif l.startswith("- "):
            if not aus: aus.append(dict(version=version, datum="", bild="", punkte=[]))
            aus[-1]["punkte"].append(l[2:].strip())
        elif l and aus and aus[-1]["punkte"]: aus[-1]["punkte"][-1] += " " + l          # Folgezeile
    return [x for x in aus if x["punkte"]]

def zahl(v): return tuple(int(x) for x in (v.split(".") + ["0", "0", "0"])[:4])
def neuigkeiten(datei, archiv, version, zusatz):
    """Alle Versionen, die neueste zuerst: VERSION.txt, dazu das Archiv installer/neuigkeiten.txt. Steht eine Version in beiden, gilt VERSION.txt, Datum und Bild kommen notfalls aus dem Archiv"""
    alle = {zahl(x["version"]): x for x in abschnitte(archiv, version)}
    for x in abschnitte(datei, version): y = alle.get(zahl(x["version"]), {}); alle[zahl(x["version"])] = dict(x, datum=x["datum"] or y.get("datum", ""), bild=x["bild"] or y.get("bild", ""))
    if zahl(version) in alle: x = alle[zahl(version)]; x["datum"] = x["datum"] or time.strftime("%Y-%m-%d", time.gmtime())
    for x in alle.values():
        if x["bild"] and x["bild"] not in {z["name"] for z in zusatz}: abbruch("Bild zu den Neuigkeiten fehlt in installer/zusatz: " + x["bild"])
    return [{k: w for k, w in alle[v].items() if w} for v in sorted(alle, reverse=True)][:40]

def main():
    arg = [a for a in sys.argv[1:] if not a.startswith("--")]; opt = {a[2:].split("=", 1)[0]: (a.split("=", 1) + ["1"])[1] for a in sys.argv[1:] if a.startswith("--")}; kerne = int(opt.get("kerne", os.cpu_count() or 2))
    if "pruefen" in opt: return pruefen(opt["pruefen"], opt.get("spiel"), kerne)
    if "vergleich" in opt: vergleich(opt["vergleich"], opt["alt"]); return
    if len(arg) != 1 or not os.path.isdir(arg[0]): abbruch(__doc__)
    spiel = os.path.abspath(arg[0]); fest = json.load(open(WURZEL + "/installer/paket.json", encoding="utf8")); projekt = open(WURZEL + "/game/project.godot", encoding="utf8").read(); t0 = time.time()
    lies = lambda k, sonst: (re.search(r'^%s="([^"]*)"' % re.escape(k), projekt, re.M) or [0, sonst])[1]
    version = opt.get("version") or lies("config/version", ""); exe = fest["exe"]; launcher = opt.get("launcher", WURZEL + "/dist/ZWEITAKT-Launcher.exe"); aus = os.path.abspath(opt.get("aus", WURZEL + "/dist/ablage"))
    if not re.fullmatch(r"\d+(\.\d+){2,3}", version): abbruch("Version muss wie 1.0.0 oder 1.0.0.1 aussehen: " + version)
    for p, was in ((spiel + "/" + exe, "Spiel"), (launcher, "Launcher")):
        if not os.path.isfile(p) or open(p, "rb").read(2) != b"MZ": abbruch("%s fehlt oder ist keine Windows-EXE: %s" % (was, p))
    dateien = []
    for d, _, fs in os.walk(spiel):
        for f in fs:
            p = os.path.join(d, f); rel = os.path.relpath(p, spiel).replace(os.sep, "/")
            if not UEBERFLUESSIG.search(rel): dateien.append((rel, os.path.getsize(p)))
    dateien.sort(key=lambda x: (x[0] != exe, x[0])); global BEKANNT; alt = Ablage(opt["alt"]) if "alt" in opt else None; BEKANNT = alt.nach if alt else {}
    for u in ("version", "fest"):
        os.makedirs(aus + "/" + u, exist_ok=True)
        for f in os.listdir(aus + "/" + u): os.remove(aus + "/" + u + "/" + f)
    auftrag = []; anzahl = []
    for rel, _ in dateien: q = plan(spiel + "/" + rel); anzahl.append(len(q)); auftrag += [(spiel + "/" + rel, ab, n, 1 if "schnell" in opt else 6) for ab, n in q]
    print("%d Dateien, %.1f MB, %d Stuecke, geschnitten nach %.0f s" % (len(dateien), sum(g for _, g in dateien) / 1e6, len(auftrag), time.time() - t0), flush=True)

    stuecke = []; nummer = {}; folge = []; sammel = []; f = None; h = None; voll = 0
    def schreib(k):
        nonlocal f, h, voll
        if f is None or voll + len(k) > SAMMEL: zu(); sammel.append(dict(name="zweitakt-%s-teil%d.bin" % (version, len(sammel) + 1), groesse=0, sha256="")); f = open(aus + "/version/" + sammel[-1]["name"], "wb"); h = hashlib.sha256(); voll = 0
        f.write(k); h.update(k); voll += len(k); sammel[-1]["groesse"] = voll; return len(sammel) - 1, voll - len(k)
    def zu():
        if f: f.close(); sammel[-1]["sha256"] = h.hexdigest()
    with helfer(kerne) as pool:
        for (p, ab, n, _), (x, art, k) in zip(auftrag, pool.imap(arbeit_kurz, auftrag, 4)):
            if x not in nummer:
                if k is None: i = alt.nach[x]; art = alt.v["stuecke"][i][4]; k = alt.gepackt(i)
                s, o = schreib(k); nummer[x] = len(stuecke); stuecke.append([n, s, o, len(k), art, x])
            folge.append(nummer[x])
    zu(); i = 0; liste = []
    for (rel, g), n in zip(dateien, anzahl): liste.append(dict(pfad=rel, groesse=g, stuecke=folge[i:i + n])); i += n
    marke = fest["fest"] + "-v" + version; stand = re.sub(r'[:*?"<>|/\\]', "-", lies("config/name", fest["name"]))          # so benennt Godot den Ordner unter app_userdata
    v = dict(format=FORMAT, name=fest["name"], version=version, exe=exe, spielstand=stand, ordner=marke, sammel=sammel, stuecke=stuecke, dateien=liste)
    roh = gzip.compress(json.dumps(v, ensure_ascii=False, separators=(",", ":")).encode(), 9, mtime=0); name = "zweitakt-%s-verzeichnis.json.gz" % version; open(aus + "/version/" + name, "wb").write(roh)
    import shutil; shutil.copyfile(launcher, aus + "/fest/ZWEITAKT-Launcher.exe")
    zusatz = []; zo = opt.get("zusatz", WURZEL + "/installer/zusatz")          # groessere Bilder und Filme fuer den Launcher, er laedt sie bei Bedarf nach
    for f in sorted(os.listdir(zo)) if os.path.isdir(zo) else []:
        if f.startswith("."): continue
        if not re.fullmatch(r"[A-Za-z0-9._-]+", f) or f in ("manifest.json", "ZWEITAKT-Launcher.exe") or os.path.getsize(zo + "/" + f) > 60 * MB: abbruch("Geht nicht als Zusatzdatei: " + f)
        shutil.copyfile(zo + "/" + f, aus + "/fest/" + f); zusatz.append(dict(name=f, groesse=os.path.getsize(zo + "/" + f), sha256=sha_datei(zo + "/" + f)))
    m = dict(format=FORMAT, name=fest["name"], version=version, datum=time.strftime("%Y-%m-%d", time.gmtime()), exe=exe, spielstand=stand, ordner=marke, verzeichnis=dict(name=name, groesse=len(roh), sha256=sha(roh)),
             download=sum(s["groesse"] for s in sammel), entpackt=sum(g for _, g in dateien), launcher=dict(name="ZWEITAKT-Launcher.exe", version=exe_version(launcher) or fest["launcher"], groesse=os.path.getsize(launcher), sha256=sha_datei(launcher)), neu=neuigkeiten(opt.get("neues", WURZEL + "/VERSION.txt"), opt.get("archiv", WURZEL + "/installer/neuigkeiten.txt"), version, zusatz), zusatz=zusatz)
    json.dump(m, open(aus + "/fest/manifest.json", "w", encoding="utf8"), ensure_ascii=False, indent=1)
    print("Ablage %s: %.1f MB laden, %.1f MB auf der Platte, %d Stuecke in %d Sammeldateien, Verzeichnis %d KB, %.0f s -> %s" % (version, m["download"] / 1e6, m["entpackt"] / 1e6, len(stuecke), len(sammel), len(roh) // 1000, time.time() - t0, aus))
    pruefen(aus, spiel, kerne)
    if alt: vergleich(aus, opt["alt"])
if __name__ == "__main__": main()
