#!/usr/bin/env python3
"""WELT-KLANG, ZWEITER DURCHGANG (0.2.2): Autos, Orte, Wetter, Glocken, Polizei, Laden, Menue. Alles aus echten Aufnahmen, Liste mit Lizenz in docs/QUELLEN.md.
  TONROH=<Ordner mit Aufnahmen> TONZIEL=<Ordner> python3 tools/klang_welt.py [teil oder name ...]        Teile: autos betten glocken wetter polizei laden menue
Aufnahmen: <Nummer>.flac = freesound-Nummer aus dem Datensatz FSD50K, a<Nummer>.mp3 = archive.org, Sammlung radio-aporee-maps (aporee_*_<Nummer>).
VORBEIFAHRTEN: Jede Datei ist EINE echte Vorbeifahrt am Stueck, mit echtem Doppler, echter Klangfarbe von vorn, neben und hinten. Gemessen wird, wann der Wagen am naechsten war (tp)
und wie spitz die Kurve ist (T = Abstand / Tempo). scripts/audio/autoton.gd spielt sie so ab, dass tp genau mit der engsten Stelle im Spiel zusammenfaellt. Tabelle: scripts/audio/vorbei_table.gd"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import synth_audio_aufnahmen as A
from synth_audio_aufnahmen import *
WAHL = set(sys.argv[1:]); A.NUR = set(); LISTE_NEU = {}
def dran(teil, name=""): return not WAHL or teil in WAHL or name in WAHL
_qalt = A.quelle
def quelle(q, kan=1):
    """wie im ersten Durchgang, nur mit flac/mp3 und schonend mit dem Speicher (haelt nur die letzten vier)"""
    q = str(q)
    if (q, kan) not in A._c:
        while len(A._c) > 3: A._c.pop(next(iter(A._c)))
        p = next(p for p in ([ROH + "/" + q + e for e in (".flac", ".mp3", ".wav", ".ogg")] + [ROH + "/pakl/" + q, ROH + "/" + q]) if os.path.exists(p))
        o = subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ac", str(kan), "-ar", str(SR), "-"], capture_output=True).stdout
        x = np.frombuffer(o, np.float32).astype(float); A._c[(q, kan)] = x if kan == 1 else x.reshape(-1, 2)
    return A._c[(q, kan)]
A.quelle = quelle
def ogg(name, x, ordner="fx", loop=False, q=5):
    p = "%s/%s/%s.ogg" % (ZIEL, ordner, name); os.makedirs(os.path.dirname(p), exist_ok=True); write_ogg(p, x if x.ndim > 1 else x[:, None], q=q, loop=loop); print("%-24s %6.1f s  %4d KB  Spitze %.2f" % (name, len(x) / SR, os.path.getsize(p) // 1024, np.abs(x).max()))

# ================================================================ AUTOS
#  Name, Aufnahme, von, bis, Tempo (km/h, aus dem Titel oder geschaetzt), Art
VORBEI = [
    ("pkw", 425650, 1., 17.5, 30), ("pkw", 425649, 2.5, 19., 40), ("pkw", 425503, 1.5, 21., 35), ("pkw", 425527, .8, 15., 40), ("pkw", 237339, 1., 16.5, 38), ("pkw", 237337, 1.5, 14., 32), ("pkw", 241721, .8, 12.4, 50),
    ("pkw", 39120, 1.5, 18., 55), ("pkw", 425504, .8, 15.5, 60), ("pkw", 233467, 1.5, 17.5, 50), ("pkw", 425381, 2.5, 24., 70), ("pkw", 425865, .3, 14.5, 70), ("pkw", 425492, 1., 14.5, 90), ("pkw", 425868, .8, 15., 90), ("pkw", 425529, 1.5, 22., 100),
    ("transporter", 425850, .8, 14., 28), ("transporter", 425835, 1.5, 23., 35), ("transporter", 425843, 1.5, 22., 55),
    ("lkw", 428606, .15, 10.4, 40), ("lkw", 33872, .5, 18.5, 35), ("lkw", 219558, .05, 13.2, 30),
    ("pflaster", 245282, 6., 21., 40), ("pflaster", 245359, 3., 22., 35)]
def anpassen(x):
    """Zeitpunkt der engsten Stelle und Spitzigkeit T: Kurve -20 log10 sqrt(1 + ((t - tp) / T)^2) durch den gemessenen Pegel legen"""
    y = kweight(x); n = int(.03 * SR); h = 10 * np.log10(ndimage.uniform_filter1d(y * y, int(.12 * SR))[::n] + 1e-12); t = np.arange(len(h)) * .03; k0 = t[int(np.argmax(ndimage.uniform_filter1d(h, 9)))]; best = (1e9,)
    for tp in np.arange(k0 - .5, k0 + .5, .03):
        for T in np.geomspace(.1, 2., 40):
            m = np.abs(t - tp) < max(6 * T, 1.2); k = -10 * np.log10(1 + ((t[m] - tp) / T) ** 2); d = h[m] - k; o = np.median(d); e = np.mean(np.minimum(np.abs(d - o), 8))
            if e < best[0]: best = (e, tp, T, o)
    return best
def vorbei():
    Z = []; zahl = {}
    for art, q, a, b, v in VORBEI:
        zahl[art] = zahl.get(art, 0) + 1; name = "vorbei_%s_%d" % (art, zahl[art]); x = filt(quelle(q)[int(a * SR):int(b * SR)], (38, 0)); e, tp, T, L = anpassen(x)
        x = x * 10 ** ((-14. - L) / 20); s = np.abs(x).max()
        if s > .89: x = np.asarray(limit(np.stack([x, x], 1), .89), float)[:, 0]
        x = rand(x, .5, 1.2); ogg(name, x, q=6); Z.append([name, art, round(tp, 2), round(T, 3), v, round(len(x) / SR, 2)]); print("    %-7s engste Stelle %5.2f s  T %.2f s  Abweichung %.1f dB  Begrenzt %.1f dB" % (q, tp, T, e, max(0, 20 * np.log10(s / .89))))
    t = "extends RefCounted\n## Gemessen von tools/klang_welt.py (nicht von Hand aendern): echte Vorbeifahrten. [Datei, Art, engste Stelle s, T = Abstand / Tempo s, Tempo km/h, Laenge s]\nconst FAHRTEN := [\n" + "".join("\t[\"%s\", \"%s\", %s, %s, %d, %s],\n" % tuple(z) for z in Z) + "]\n"
    open(ZIEL + "/vorbei_table.gd", "w").write(t)
def autos():
    if dran("autos", "vorbei"): vorbei()
    O = dict(ogg=True)
    if dran("autos", "schleifen"):
        band("auto_benzin", 10.5, (425493, 2.0, 13.2), -20., (35, 0), .6, .5, dyn=.5, **O)
        band("auto_diesel", 17., (425386, 3.0, 21.4), -19., (35, 0), .8, .5, dyn=.5, **O)
        band("auto_lkw", 10.6, (54909, .2, 11.6), -17.5, (30, 0), .6, .5, dyn=.5, **O)
        rausch("auto_rollen", 16., [(425381, 10.6, 14.), (425503, 7.8, 10.8), (425527, 4., 6.4), (425504, 5.7, 7.2), (233467, 8.6, 10.6), (39120, 8.5, 10.)], -20., (45, 0), 1.3, .2, ogg=True)
        rausch("auto_rollen_lkw", 12., [(425843, 11.3, 14.2), (425835, 10.3, 13.4), (33872, 6.5, 9.5), (428606, 5.5, 8.5)], -18., (35, 0), 1.3, .2, ogg=True)
        rausch("auto_nass", 12., [(425529, 7.8, 10.6), (425505, 8.0, 9.5), (425510, 7.3, 8.8)], -21., (900, 0), 1.0, .15, ogg=True)
        rausch("auto_sport", 8., [(370317, 3.4, 7.8)] if os.path.exists(ROH + "/370317.flac") else [(425383, 9.6, 12.5)], -18., (60, 0), .8, .2, ogg=True)
    if dran("autos", "einzeln"):
        ein("auto_anfahren", [(425383, 8.6, 17.), (425867, 9.6, 17.6), (425849, 11.0, 19.5), (151876, 1.3, 6.4)], -17., 1.2, ogg=True, db=-24)
        ein("lkw_anfahren", [(219558, .05, 9.), (425849, 11., 20.)], -15., 1.5, ogg=True, db=-24)
        ein("bus_tuer", [(379373, 1.4, 4.2), (379373, 8.2, 10.6)], -21., .3, ogg=True, db=-24)
if __name__ == "__main__":
    os.makedirs(ZIEL + "/fx", exist_ok=True); os.makedirs(ZIEL + "/umgebung", exist_ok=True)
    autos()
