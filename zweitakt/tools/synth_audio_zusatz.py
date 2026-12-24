"""Zusatzschleifen fuer den kranken Motor. Gleiche Aufteilung wie die Motorsaetze (11 Drehzahlen, SPR x REV, pitch_scale = Drehzahl / 750),
damit sie bei jeder Drehzahl natuerlich klingen und im Takt der Zuendung laufen. Ergebnis: assets/audio/motor/zusatz_<name>.wav
  leck       loser/gerissener Kruemmer, undichte Dichtung: Abgas puffert bei jeder Umdrehung ins Freie
  klingeln   Klopfen bei zu heissem oder magerem Motor: helles Prasseln, jede Zuendung verschieden stark
  lager      Kurbelwellenlager: Mahlen und Heulen, dazu der Schlag des Pleuels"""
import zlib
from synth_audio_dsp import *
from synth_audio_motor import RPM, SPR, REV, norm, modal_loop

def _grund(name, i):
    fs = SPR[i] * RPM[i] / 60.; n = SPR[i] * REV[i]; return fs, n, SPR[i], REV[i], np.random.default_rng(zlib.crc32(("%s%d" % (name, i)).encode())), np.fft.rfftfreq(n, 1 / fs)
def _z(n, rng, H): x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * H, n); return x / x.std()
def _huell(n, spr, rev, rng, phase, tau, amp, fs):
    """je Umdrehung ein Stoss an Stelle phase mit Abklingzeit tau und Staerke amp(rng); laeuft ueber die Naht weiter"""
    y = np.zeros(n); L = min(n, int(tau * 7 * fs)); h = np.exp(-np.arange(L) / (tau * fs)); a = max(2, int(.0002 * fs)); h[:a] *= np.linspace(0, 1, a)
    for r in range(rev): np.add.at(y, (int((r + phase) * spr) + np.arange(L)) % n, h * amp(rng))
    return y

def leck(i):
    fs, n, spr, rev, rng, f = _grund("leck", i); T = 60. / RPM[i]; amp = lambda q: q.uniform(.55, 1.25); st = rng.bit_generator.state
    e = _huell(n, spr, rev, rng, .62, min(.0032, T * .30), amp, fs); rng.bit_generator.state = st; k = _huell(n, spr, rev, rng, .62, .00045, amp, fs)
    puff = _z(n, rng, hp(f, 420, 1) * lp(f, 6800, 1) * bell(f, 1700, 5, .8)) * e; stoss = np.fft.irfft(np.fft.rfft(k) * hp(f, 160, 1) * lp(f, 2600, 1), n); blech = modal_loop(k * rng.standard_normal(n), [(930, .010, .7), (1620, .012, 1.), (2480, .012, .9), (3900, .009, .6)], fs)
    return puff / puff.std() + 1.1 * stoss / stoss.std() + .55 * blech / blech.std()
def klingeln(i):
    fs, n, spr, rev, rng, f = _grund("kling", i); amp = lambda q: 0. if q.random() < .38 else min(4., q.pareto(2.2) + .15); k = _huell(n, spr, rev, rng, .53, .00012, amp, fs)
    y = modal_loop(k, [(2950, .007, .5), (4350, .010, 1.), (5900, .010, .95), (7600, .008, .6), (9800, .006, .3)], fs); return np.fft.irfft(np.fft.rfft(y) * hp(f, 1800, 2) * lp(f, 11500, 1), n)
def lager(i):
    fs, n, spr, rev, rng, f = _grund("lager", i); th = np.arange(n) / spr; am = 1 + .55 * np.cos(2 * np.pi * th) + .30 * np.cos(2 * np.pi * th * 2 + 1.1); k4 = round(4.23 * rev) / rev; k7 = round(7.7 * rev) / rev
    mahl = _z(n, rng, hp(f, 180, 1) * lp(f, 1500, 1) * bell(f, 620, 6, .9)) * np.clip(am, .1, 3) * (1 + .4 * np.sin(2 * np.pi * k4 * th)); heul = sum(g * np.sin(2 * np.pi * k * th + p) for k, g, p in ((k4, 1., 0.), (k7, .8, 1.), (2 * k4, .45, 2.), (3 * k7, .3, .4))) * np.clip(am, .2, 2)
    k = _huell(n, spr, rev, rng, .52, .0004, lambda q: q.uniform(.5, 1.4), fs); s = modal_loop(k, [(240, .012, 1.), (480, .012, .9), (1150, .010, .5), (2300, .007, .3)], fs); return mahl / mahl.std() + .5 * heul / heul.std() + .9 * s / s.std()

ALLE = {"leck": leck, "klingeln": klingeln, "lager": lager}
def build(only=None):
    for name, fn in ALLE.items():
        if only and name not in only: continue
        x = np.concatenate([norm(fn(i), SPR[i] * RPM[i] / 60.) for i in range(len(RPM))]); write_wav(os.path.join(OUT, "motor", "zusatz_%s.wav" % name), x, 44100, import_mode=0); print("Zusatz", name, "%.1f MB" % (len(x) * 2 / 1e6), flush=True)
