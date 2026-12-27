"""Knallen der Ninja ohne Endtopf: Pops und Bangs aus ECHTEN Schlaegen.

    NINJA_QUELLE=/pfad NINJA_FREI=/pfad python3 tools/synth_audio_ninja_knall.py        NINJA_ZIEL = anderer Ausgabeordner zum Probieren
NINJA_QUELLE = Aufnahmen des Auftraggebers (wie synth_audio_ninja_echt.py), NINJA_FREI = Ordner mit gang.wav (44,1 kHz mono): freesound.org 236986 "Motorcycles" (soundskeep, CC0),
darin vier echte Fehlzuendungen im Freien mit ihrem natuerlichen Ausklang. Jede Datei hat ihren eigenen Schlag aus den Videos (27 Stellen), keiner kommt zweimal vor.
  ninja_patsch  12  ein echter Schlag, fast unveraendert: das Brabbeln im Schub
  ninja_knall   10  zwei bis drei echte Schlaege dicht hintereinander (so sehen echte Fehlzuendungen im Klangbild aus), kurzer Ausklang
  ninja_schuss   8  eine ganze Fehlzuendung im Freien, davor ein Schlag aus den Videos als harter Anriss, darunter dieselbe Fehlzuendung tief gezogen (das Handy hoert keine Tiefen)
  ninja_fern     4  derselbe Schuss, wie ihn die Haeuser zurueckwerfen
Gerechnet wird nur Schneiden, Ziehen, Mischen, Saettigen, Raum."""
import os, sys
import numpy as np
from scipy.io import wavfile
from scipy import signal
from scipy.ndimage import uniform_filter1d
import synth_audio_ninja_echt as E
from synth_audio_dsp import *
F = E.FQ; FREI = os.environ.get("NINJA_FREI", ""); ZIEL = E.ZIEL
# Stellen in den Videos (Aufnahme, s), von Hand ausgesucht: kommen 11 bis 21 dB aus dem Motorgeraeusch heraus
PATSCH = [(5, 3.4600), (5, 3.8530), (5, 3.9750), (5, 4.0610), (5, 4.2530), (5, 3.7770), (4, 3.2810), (4, 3.4990), (4, 4.4540), (4, 4.4850), (4, 2.8780), (5, .7380)]
KNALL = [(5, 3.2630), (5, 3.7205), (5, 4.5765), (5, 3.8935), (4, 3.4110), (5, 4.4320), (4, 3.3030), (5, .7630), (5, 1.8840), (4, 4.3000)]
SCHUSS = [(5, 3.2170), (5, 1.9530), (5, 4.1795), (5, 3.1175), (5, 4.5495), (5, 1.6720)]
FELD = [(128.282, .40), (128.850, .36), (50.455, .16), (55.965, .10)]       # Fehlzuendungen im Freien (s, Laenge)

_g = {}
def feld(k, r=1.):
    """Fehlzuendung im Freien, Anfang auf 2 ms genau, Strassengeraeusch darunter abgezogen, r < 1 = tiefer und laenger"""
    if k not in _g:
        fs, a = wavfile.read(os.path.join(FREI, "gang.wav")); assert fs == F; a = a.astype(float); a /= 32768.; t, L = FELD[k]; i = int(t * F); s = np.abs(E.bp(a[i - 800:i + 1600], 200, 8000)); i += int(np.argmax(s > .3 * s.max())) - 800 - 88
        n = 512; h = 64; y = a[i:i + int(L * F)]; um = a[i - int(.25 * F):i - int(.02 * F)]; _, _, U = signal.stft(um, F, "hann", n, n - h); B = np.mean(np.abs(U) ** 2, 1) * 1.8; _, _, Z = signal.stft(y, F, "hann", n, n - h)
        g = np.sqrt(np.maximum(1 - B[:, None] / np.maximum(np.abs(Z) ** 2, 1e-14), .003)); _, y = signal.istft(Z * g, F, "hann", n, n - h); m = int(.45 * len(y)); y[-m:] *= (.5 + .5 * np.cos(np.pi * np.arange(m) / m)) ** 1.5; y[:40] *= np.linspace(0, 1, 40); _g[k] = y / np.abs(y).max()
    return E.zieh(_g[k], r)
def dazu(y, x, g, at): i = int(at * F); m = min(len(y) - i, len(x)); y[i:i + m] += x[:m] * g
def fertig(y, kraft, ab=.35, hell=0.):
    """Hoehen so viel anheben, wie die tief gezogenen Lagen verloren haben (hell in dB, Vergleich: Schlag 5 / 3,217 s aus der Naehe), weich saettigen (4-fache Rate, damit nichts
    zurueckfaltet), Ende ausblenden"""
    n = len(y); f = np.fft.rfftfreq(n, 1 / F); y = np.fft.irfft(np.fft.rfft(y) * hp(f, 38, 2) * shelf(f, 2100, hell) * lp(f, 13500, 4), n); z = signal.resample_poly(y / np.abs(y).max() * kraft, 4, 1); z = signal.resample_poly(np.tanh(z), 1, 4)[:n]; e = int(ab * n); z[-e:] *= .5 + .5 * np.cos(np.pi * np.arange(e) / e); z[:30] *= np.linspace(0, 1, 30); return z / np.abs(z).max()

def patsch(k):
    rng = np.random.default_rng(100 + k); y = np.zeros(int((.10 + .04 * rng.random()) * F)); A = E.herz(*PATSCH[k]); dazu(y, A, 1., 0); f = feld(k % 2, 1.1); dazu(y, f[int(.012 * F):], .16 + .08 * rng.random(), .008); return fertig(y, 1.3, .5, 2.)
def knall(k):
    rng = np.random.default_rng(200 + k); n = int((.20 + .06 * rng.random()) * F); y = np.zeros(n); r = rng.uniform(.70, .92); A = E.zieh(E.herz(*KNALL[k]), r); B = E.zieh(E.herz(*KNALL[(k + 3) % len(KNALL)]), rng.uniform(.8, 1.05)); C = E.herz(*KNALL[(k + 7) % len(KNALL)])
    dazu(y, A, 1., 0); dazu(y, B, rng.uniform(.45, .85), rng.uniform(.006, .011)); dazu(y, feld(k % 4, rng.uniform(.75, 1.)), .55, .001); dazu(y, feld((k + 1) % 2, rng.uniform(.28, .36)), .55, .0)
    if k % 2: dazu(y, C, rng.uniform(.3, .6), rng.uniform(.015, .028))
    return fertig(y, 2.2, .5, 5.)
def schuss(k):
    rng = np.random.default_rng(300 + k); n = int((.46 + .08 * rng.random()) * F); y = np.zeros(n); A = E.herz(*SCHUSS[k % len(SCHUSS)]); q = k % 2; r = [.80, .72, .92, .86, .66, 1.0, .76, .95][k]
    dazu(y, feld(q, r), 1., 0); dazu(y, E.zieh(A, .82), .8, rng.uniform(0, .002)); dazu(y, feld(1 - q, .30 + .02 * k / 2), .9, .0); dazu(y, E.zieh(E.herz(*SCHUSS[(k + 2) % len(SCHUSS)]), .7), .5, rng.uniform(.010, .022))
    if k >= 5: dazu(y, feld(1 - q, r * 1.05), .6, rng.uniform(.045, .085))        # Doppelknall
    return fertig(y, 3.0, .4, 7.)

# Ausklang je Band (Hoehen, Mitten, Tiefen): [(ms, dB unter dem Anriss)...]. Gemessen an der echten Fehlzuendung im Freien (feld 0/1) und an den Schlaegen in den Videos (dort sind die Hoehen nach 10 ms 11 dB weg).
# Das Saettigen in fertig() zieht den Ausklang hoch, dann rauscht jeder Schlag 100 ms lang als harter Block: genau das hat ein Pruefer als "nicht echt" erkannt
AUSKLANG = {"patsch": ([(0, 0), (8, -10), (15, -14), (40, -24), (100, -50)], [(0, 0), (10, -9), (25, -15), (60, -26), (120, -50)], [(0, 0), (20, -3), (50, -10), (90, -20), (130, -45)]),
            "knall": ([(0, 0), (10, -9), (20, -11), (50, -18), (100, -29), (200, -50)], [(0, 0), (12, -7), (25, -9), (60, -15), (120, -24), (250, -44)], [(0, 0), (30, -3), (60, -9), (120, -17), (250, -40)]),
            "schuss": ([(0, 0), (10, -10), (40, -13), (80, -21), (150, -33), (300, -55)], [(0, 0), (12, -8), (40, -10), (80, -16), (150, -23), (300, -37)], [(0, 0), (40, -3), (80, -9), (150, -17), (300, -32)])}
def schlank(x, art):
    """Hoehen (ab 2,8 kHz), Mitten (700 Hz bis 2,8 kHz) und Tiefen klingen hoechstens so lange aus wie in der Aufnahme (sonst droehnt jeder Schlag 0,3 s nach). Nur leiser, nie lauter"""
    n = 256; h = 32; f, t, Z = signal.stft(x, F, "hann", n, n - h); G = np.zeros((3, len(t))); P = np.abs(Z) ** 2
    for b, (lo, hi) in enumerate(((2800, 14000), (700, 2800), (0, 700))):
        e = 10 * np.log10(uniform_filter1d(P[(f >= lo) & (f < hi)].sum(0), 5) + 1e-14); k = int(e[:int(.05 * F / h)].argmax()); d, z = np.array(AUSKLANG[art][b], float).T
        G[b] = np.minimum(0, np.interp((np.arange(len(t)) - k) * h / F * 1000, d, z) + e[k] - e); G[b, :k] = 0; G[b] = uniform_filter1d(G[b], 5)
    u = np.clip(np.log2(np.maximum(f, 1) / 500) , 0, 1)[:, None]; o = np.clip(np.log2(np.maximum(f, 1) / 2000), 0, 1)[:, None]; g = 10 ** ((G[2] * (1 - u) + G[1] * u * (1 - o) + G[0] * o) / 20)
    _, y = signal.istft(Z * g, F, "hann", n, n - h); y = y[:len(x)]; return y / np.abs(y).max() * np.abs(x).max()

def alles():
    A = E.haus(); D = ZIEL or os.path.join(OUT, "fx")
    def w(n, x, g, fs=SR): E.schreib(os.path.join(D, n + ".wav"), x * g, fs, 2); print(n, "%.2f s %.1f LUFS" % (len(x) / fs, lufs(x * g, fs, False)), flush=True)
    for i in range(len(PATSCH)): w("ninja_patsch_%d" % (i + 1), schlank(patsch(i), "patsch"), .80)
    for i in range(len(KNALL)): w("ninja_knall_%d" % (i + 1), schlank(knall(i), "knall"), .87)
    S = [schlank(schuss(i), "schuss") for i in range(8)]
    for i, x in enumerate(S): w("ninja_schuss_%d" % (i + 1), x, .89)
    for i in range(4): w("ninja_fern_%d" % (i + 1), A.fern(S[2 * i], i), .80, SR // 2)
if __name__ == "__main__": alles()
