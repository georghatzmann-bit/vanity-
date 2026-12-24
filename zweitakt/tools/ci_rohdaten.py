#!/usr/bin/env python3
"""Rohdaten fuer das Backen (Hoehen, Luftbild, OSM, Baumliste) als kleines Paket im Repository.

  python3 tools/ci_rohdaten.py packen [quelle] [ziel]      quelle: Ordner wie ZT_RAW, ziel: zweitakt/daten/roh
  python3 tools/ci_rohdaten.py texturen <quelle> [ziel]    Boden-Texturen von ambientCG (CC0) dazu: die Seite antwortet den GitHub-Rechnern nicht
  python3 tools/ci_rohdaten.py holen  <ziel>               prueft die Pruefsummen und legt alles so hin, wie bake_all.sh es in ZT_RAW erwartet

Raster werden verlustfrei gepackt (bitgleich, wird beim Packen geprueft). Aus OSM bleiben nur Geometrie und
die paar Angaben, die das Strassennetz braucht: keine Namen, Adressen, Telefonnummern, Bearbeiter. Herkunft und Lizenzen: docs/QUELLEN.md (LGL-BW dl-de/by-2-0, OpenStreetMap ODbL, Terrain Tiles).
"""
import glob, hashlib, io, json, lzma, os, re, sys, tarfile
import numpy as np
WURZEL = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); PAKET = WURZEL + "/daten/roh"
RASTER = ["dgm", "dom", "chm", "exg", "bm"]; STUECK = 45 * 1000 * 1000
DATEIEN = ["dop/t_*.jpg", "old/public/data/trees.bin.gz", "old/public/data/bushes.bin.gz", "old/public/data/ortho/*.webp", "boden/um/d_*.jpg", "boden/um/h_*.png"]
BRAUCHT = re.compile(r"^(highway|crossing|crossing:markings|area:highway|amenity|parking|surface|waterway|tunnel|lanes|turn:lanes.*)$")      # mehr liest tools/ground_net.py nicht
summe = lambda b: hashlib.sha256(b).hexdigest()

def raster_ein(a):
    """verlustfrei: wenn moeglich als ganze Zahlen mit Zeilenunterschied, sonst Bytes nach Stelle sortiert"""
    kopf = dict(dtype=a.dtype.str, form=list(a.shape))
    for s in (1, 100, 1000):
        q = np.round(a.astype(np.float64) * s)
        if np.abs(q).max() < 2**31 and np.array_equal((q / s).astype(a.dtype), a):
            d = np.diff(q.astype(np.int64), axis=1, prepend=0).astype("<i4"); kopf.update(art="ganz", teiler=s); b = d.tobytes(); break
    else: kopf.update(art="bytes"); b = a.tobytes()
    n = a.itemsize if kopf["art"] == "bytes" else 4
    return kopf, np.frombuffer(b, np.uint8).reshape(-1, n).T.tobytes()
def raster_aus(kopf, b):
    n = np.dtype(kopf["dtype"]).itemsize if kopf["art"] == "bytes" else 4; b = np.frombuffer(b, np.uint8).reshape(n, -1).T.tobytes()
    if kopf["art"] == "bytes": return np.frombuffer(b, kopf["dtype"]).reshape(kopf["form"]).copy()
    return (np.cumsum(np.frombuffer(b, "<i4").reshape(kopf["form"]).astype(np.int64), axis=1) / kopf["teiler"]).astype(kopf["dtype"])

def osm(f):
    aus = []
    for x in json.load(open(f)):
        if x["type"] not in ("node", "way"): continue
        y = {k: x[k] for k in ("type", "id", "lat", "lon", "nodes") if k in x}
        if "tags" in x:
            t = {k: v for k, v in x["tags"].items() if BRAUCHT.match(k)}
            if t: y["tags"] = t
        aus.append(y)
    return json.dumps(aus, ensure_ascii=False, separators=(",", ":")).encode()

def packen(quelle, ziel):
    os.makedirs(ziel, exist_ok=True); [os.remove(f) for f in glob.glob(ziel + "/roh.*")]
    puffer = io.BytesIO(); liste = []; koepfe = {}
    with tarfile.open(fileobj=puffer, mode="w") as tar:
        def rein(name, b): i = tarfile.TarInfo(name); i.size = len(b); i.mtime = 0; tar.addfile(i, io.BytesIO(b)); liste.append(name)
        for r in RASTER:
            a = np.load(f"{quelle}/out/{r}.npy"); kopf, b = raster_ein(a); assert np.array_equal(raster_aus(kopf, b), a), r
            z = lzma.compress(b, preset=6); koepfe[r] = kopf; rein(f"out/{r}.xz", z); print(f"  {r:4} {a.nbytes / 1e6:6.1f} -> {len(z) / 1e6:5.1f} MB  {kopf['art']}", flush=True)
        o = osm(quelle + "/osm/osm.json"); rein("osm/osm.json.xz", lzma.compress(o, preset=9)); print("  osm", len(o) // 1000, "KB, nur Geometrie und Strassenangaben")
        for m in DATEIEN:
            fs = sorted(glob.glob(quelle + "/" + m)); print(f"  {m}: {len(fs)} Dateien, {sum(map(os.path.getsize, fs)) / 1e6:.1f} MB")
            if not fs: sys.exit("FEHLER: nichts gefunden: " + m)
            for f in fs: rein(os.path.relpath(f, quelle), open(f, "rb").read())
        rein("koepfe.json", json.dumps(koepfe).encode())
    stueckeln(puffer.getvalue(), ziel, "roh", len(liste))

def stueckeln(b, ziel, name, anzahl):
    teile = []
    for k in range(0, len(b), STUECK):
        n = f"{name}.tar.{k // STUECK + 1:02d}"; t = b[k:k + STUECK]; open(f"{ziel}/{n}", "wb").write(t); teile.append(dict(name=n, groesse=len(t), sha256=summe(t)))
    json.dump(dict(dateien=anzahl, teile=teile), open(f"{ziel}/{name}.json", "w"), indent=1); print(f"fertig: {len(b) / 1e6:.1f} MB in {len(teile)} Stuecken -> {ziel}")

def texturen(quelle, ziel):
    """nur die Bilder, die bake_ground.py layer_src aus den ZIPs nimmt (diff, nor, rough, ao, disp)"""
    [os.remove(f) for f in glob.glob(ziel + "/tex.*")]; puffer = io.BytesIO(); fs = sorted(f for z in glob.glob(quelle + "/boden/src/*/a.zip") for f in glob.glob(os.path.dirname(z) + "/*.jpg"))
    if not fs: sys.exit("FEHLER: keine Texturen in " + quelle + "/boden/src")
    with tarfile.open(fileobj=puffer, mode="w") as tar:
        for f in fs: b = open(f, "rb").read(); i = tarfile.TarInfo(os.path.relpath(f, quelle)); i.size = len(b); i.mtime = 0; tar.addfile(i, io.BytesIO(b))
    stueckeln(puffer.getvalue(), ziel, "tex", len(fs))

def auspacken(name, ziel):
    m = json.load(open(f"{PAKET}/{name}.json")); b = b""
    for t in m["teile"]:
        s = open(f"{PAKET}/{t['name']}", "rb").read()
        if summe(s) != t["sha256"]: sys.exit(f"FEHLER: {t['name']} ist beschaedigt")
        b += s
    with tarfile.open(fileobj=io.BytesIO(b)) as tar: tar.extractall(ziel, filter="data")
    return m["dateien"]

def holen(ziel):
    n = auspacken("roh", ziel) + auspacken("tex", ziel)
    for r, kopf in json.load(open(ziel + "/koepfe.json")).items():
        f = f"{ziel}/out/{r}"; np.save(f + ".npy", raster_aus(kopf, lzma.decompress(open(f + ".xz", "rb").read()))); os.remove(f + ".xz")
    f = ziel + "/osm/osm.json"; open(f, "wb").write(lzma.decompress(open(f + ".xz", "rb").read())); os.remove(f + ".xz"); os.remove(ziel + "/koepfe.json")
    os.makedirs(ziel + "/tools", exist_ok=True); open(ziel + "/tools/roads.py", "w").write(open(WURZEL + "/tools/roads.py").read())    # ground_net.py und bake_props.py lesen es von dort
    print(f"Rohdaten liegen in {ziel}: {n} Dateien")

if __name__ == "__main__":
    a = sys.argv[1:]
    if a[:1] == ["packen"]: packen(a[1] if len(a) > 1 else os.environ.get("ZT_RAW", "."), a[2] if len(a) > 2 else PAKET)
    elif a[:1] == ["texturen"] and len(a) > 1: texturen(a[1], a[2] if len(a) > 2 else PAKET)
    elif a[:1] == ["holen"] and len(a) == 2: holen(os.path.abspath(a[1]))
    else: sys.exit(__doc__)
