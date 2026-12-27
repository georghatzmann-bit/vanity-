"""ACHTUNG ab 0.2.2: kupplung_hebel (und Fahrklaenge, falls hier noch genannt) kommen jetzt aus tools/synth_audio_fahren.py. Hier nicht neu bauen, sonst ist der alte Klang wieder da.
KURZE MOTORKLAENGE AUS ECHTEN AUFNAHMEN (ab 0.2.2): Ankicken, Abstellen, Fehlzuendung, Kupplung schnalzen.
Schneidet nur aus, blendet aus und gleicht Pegel und Klangfarbe an; nichts wird gerechnet. Quellen: docs/QUELLEN.md
Aufruf:  TONROH=<Ordner mit <Nummer>/a.wav> TONZIEL=<Ordner> python3 synth_audio_echt_kurz.py"""
from synth_audio_dsp import *
from scipy.ndimage import minimum_filter1d, uniform_filter1d
ROH = os.environ.get("TONROH", "roh"); ZIEL = os.environ["TONZIEL"]; _X = {}
def ton(nr, a, b, k=None):
    if nr not in _X: _X[nr] = read_wav(os.path.join(ROH, str(nr), "a.wav"))
    x, fs = _X[nr]; x = x if x.ndim == 1 else x[:, k] if k is not None else x.mean(1); return x[int(a * fs):int(b * fs)].astype(float).copy()
def huelle(y, an, ab):
    """weich herein (an) und hinaus (ab), Sekunden"""
    n = int(an * SR); m = int(ab * SR); y[:n] *= .5 - .5 * np.cos(np.pi * np.arange(n) / n); y[-m:] *= (.5 + .5 * np.cos(np.pi * np.arange(m) / m)) ** 1.5; return y
def farbe(y, *H):
    n = len(y); N = n + 8192; f = np.fft.rfftfreq(N, 1 / SR); X = np.fft.rfft(y, N)
    for h in H: X = X * h(f)
    return np.fft.irfft(X, N)[:n]
def hoeher(y, q):
    """schneller abgespielt (kleinerer Motor)"""
    return np.interp(np.arange(0, len(y) - 1, q), np.arange(len(y)), y) if q == 1 else signal.resample(y, int(len(y) / q))
def raus(n, y, sek, laut, spitze=.89):
    y = y[:int(sek * SR)]; y = np.concatenate([y, np.zeros(max(0, int(sek * SR) - len(y)))]); w = int(.0015 * SR)
    for _ in range(4):                                                             # Pegel, Spitzen mit Blick voraus abgefangen
        y = y * db(np.clip(laut - lufs(y, SR, False), -60, 4 if _ else 60)); g = np.minimum(1, spitze / np.maximum(np.abs(y), 1e-9)); y = np.clip(y * uniform_filter1d(minimum_filter1d(g, 2 * w + 1), w), -spitze, spitze)
    p = os.path.join(ZIEL, n + ".wav"); write_wav(p, y, SR); os.path.exists(p + ".import") and os.remove(p + ".import"); print("%-18s %.2f s  Spitze %.2f  %.1f LUFS" % (n, len(y) / SR, np.abs(y).max(), lufs(y, SR, False)))
def anspringen():
    """Der Motor kommt: Tritt, erste Zuendungen, hochlaufen, am Stueck aus der Aufnahme (Schwalbe zweimal, 50er mit Rennauspuff einmal). Das Spiel blendet beim Hochlaufen den laufenden Motor ein"""
    for i, (a, b) in enumerate(((2.405, 4.30), (15.40, 17.25))): raus("anspringen_%d" % (i + 1), huelle(farbe(ton(488696, a, b), lambda f: hp(f, 60)), .006, .50), b - a, -17.)
    raus("anspringen_beta", huelle(farbe(ton(127592, 12.775, 14.75), lambda f: hp(f, 60)), .004, .55), 1.975, -17.)
def bau():
    # Ankicken: drei echte Tretversuche an einer Simson, die nicht anspringen will (Kickstarter, Zahnsegment, Kolben)
    for i, (a, b) in enumerate(((2.785, 3.40), (3.825, 4.48), (4.825, 5.46))): raus("kick_%d" % (i + 1), huelle(farbe(ton(378350, a, b), lambda f: hp(f, 70)), .008, .14), .75, -17.)
    # Abstellen: der Motor der Schwalbe laeuft aus, die letzten Umdrehungen einzeln
    y = ton(488696, 10.55, 11.68); y *= np.interp(np.arange(len(y)) / SR, [0, .5, 1.13], [.55, 1., 2.2]); raus("abstellen", huelle(farbe(y, lambda f: hp(f, 60)), .06, .12), 1.13, -23.)
    anspringen()
    # Fehlzuendung: echte Nachbrenner aus dem Auspuff, Mikrofon hinten; schneller abgespielt, denn das Rohr ist kuerzer. Danach faellt das Standgas im Hintergrund weg
    for i, (a, q, l) in enumerate(((6.205, 1.30, .42), (66.705, 1.42, .5), (68.50, 1.22, .5), (70.30, 1.45, .5), (79.565, 1.25, .5))):
        y = ton(457733, a - .012, a + l * q + .1, 1); j = int(np.abs(y[:int(.09 * SR)]).argmax()); y = y[max(0, j - int(.007 * SR)):]; y = hoeher(y, q); t = np.arange(len(y)) / SR; y = y * np.exp(-np.maximum(0, t - .09) * 7.); raus("knall_%d" % (i + 1), huelle(farbe(y, lambda f: hp(f, 110), lambda f: bell(f, 2300, 5, .5)), .004, .1), .8, -22.5, .93)
    # Kupplung schnalzen: an Bord eines 85ers, Kupplung kommt schlagartig, der Motor faellt in die Last; dazu der Schlag im Antrieb (Blech der Schwalbe, Kickstarter der CRM)
    S = (ton(488696, 12.03, 12.33), ton(148855, 1.10, 1.45), ton(488696, 22.875, 23.1))
    for i, (a, b) in enumerate(((2.685, 3.02), (6.40, 6.72), (71.72, 71.99))):
        y = ton(704792, a, b); y = huelle(farbe(y, lambda f: hp(f, 70) * bell(f, 130, 3, .8)), .012, .10); y /= np.abs(y).max(); s = huelle(farbe(S[i], lambda f: hp(f, 180) * lp(f, 6500)), .002, .15); s /= np.abs(s).max(); z = np.zeros(int(.55 * SR)); z[:len(y)] += y; o = int((.05, .06, .07)[i] * SR); z[o:o + len(s)] += s[:len(z) - o] * .55; raus("kupplung_knall_%d" % (i + 1), huelle(z, .003, .08), .55, -17.7, .92)
    # Verschaltet, Getriebe kratzt: die ratschenden Zaehne vom Kickstarter der Simson, rund anderthalbmal so schnell
    for i, (a, b, q) in enumerate(((2.79, 3.42, 1.55), (3.83, 4.50, 1.65), (4.83, 5.52, 1.45))): raus("getriebe_kratzt_%d" % (i + 1), huelle(farbe(hoeher(ton(378350, a, b), q), lambda f: hp(f, 180) * bell(f, 1500, 4, .8) * lp(f, 8500)), .012, .10), .62, -16.)
    # Schalthebel und Kupplungshebel: einzelne Schlaege von Hebel und Zahnsegment an der Simson, Hebel an der Vespa
    for i, (a, b) in enumerate(((2.383, 2.60), (3.402, 3.51), (3.522, 3.66))): raus("schalt_klack_%d" % (i + 1), huelle(farbe(ton(378350, a, b), lambda f: hp(f, 90) * bell(f, 420, 4, .7) * lp(f, 7500)), .002, .07), .22, -19.5, .92)
    for i, (a, b) in enumerate(((.352, .47), (2.095, 2.24))): raus("kupplung_hebel_%d" % (i + 1), huelle(farbe(ton(158891, a, b), lambda f: hp(f, 250) * lp(f, 8000)), .003, .06), .16, -23., .85)
if __name__ == "__main__": os.makedirs(ZIEL, exist_ok=True); anspringen() if "anspringen" in sys.argv else bau()
