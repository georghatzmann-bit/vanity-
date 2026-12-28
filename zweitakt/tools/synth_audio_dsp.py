"""Gemeinsame Werkzeuge fuer die Klangsynthese: C-Kern laden, Filter, Dateien schreiben, Messungen, Spektrogramme."""
import ctypes as C, os, subprocess, struct, sys, tempfile, wave
import numpy as np
from scipy import signal
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "game", "assets", "audio")
SR = 44100
_f = np.ctypeslib.ndpointer(np.float32, flags="C"); _d = np.ctypeslib.ndpointer(np.float64, flags="C")

def _lib():
    src = os.path.join(HERE, "synth_audio.c"); cache = os.path.join(tempfile.gettempdir(), "zt_audio_%d.so" % int(os.path.getmtime(src)))
    if not os.path.exists(cache):
        tmp = cache + ".%d" % os.getpid()
        subprocess.check_call([os.environ.get("CC", "gcc"), "-O3", "-march=x86-64-v3", "-ffast-math", "-fno-finite-math-only", "-shared", "-fPIC", "-w", "-o", tmp, src, "-lm"]); os.replace(tmp, cache)
    L = C.CDLL(cache); D, I, U = C.c_double, C.c_int, C.c_ulonglong; N = C.c_long
    L.zt_motor.argtypes = [_d, I, D, _d, I, D, _d, I, D, D, I, I, I, U, I, _f, _f, _f, _f, _f, _f]; L.zt_motor.restype = I
    L.zt_svf.argtypes = [_f, _f, N, _f, D, D, I, D]; L.zt_ladder.argtypes = [_f, _f, N, _f, D, D, D]
    L.zt_osc.argtypes = [_f, N, _f, D, I, D, D, D]; L.zt_modal.argtypes = [_f, _f, N, I, _d, _d, _d, D]
    L.zt_comp.argtypes = [_f, _f, N, D, D, D, D, D, D]; L.zt_limit.argtypes = [_f, N, D, D, D, I]
    for n in ("svf", "ladder", "osc", "modal", "comp", "limit"): getattr(L, "zt_" + n).restype = None
    return L
LIB = _lib()

f32 = lambda x: np.ascontiguousarray(x, np.float32)
def _fc(fc, n): return f32(np.full(n, fc) if np.isscalar(fc) else fc)
def svf(x, fc, q=.707, mode="lp", fs=SR, drive=0.):
    x = f32(x); y = np.empty_like(x); LIB.zt_svf(x, y, len(x), _fc(fc, len(x)), q, fs, {"lp": 0, "bp": 1, "hp": 2}[mode], drive); return y
def ladder(x, fc, res=0., fs=SR, drive=1.):
    x = f32(x); y = np.empty_like(x); LIB.zt_ladder(x, y, len(x), _fc(fc, len(x)), res, fs, drive); return y
def osc(freq, n, kind="saw", ph=0., amp=1., pw=.5, fs=SR):
    y = np.zeros(n, np.float32); LIB.zt_osc(y, n, _fc(freq, n), fs, {"saw": 0, "sq": 1, "tri": 2, "sin": 3}[kind], ph % 1., amp, pw); return y
def modal(x, modes, fs=SR):
    """modes: Liste (Hz, T60 s, Pegel)"""
    m = np.array(modes, float); x = f32(x); y = np.zeros_like(x); LIB.zt_modal(x, y, len(x), len(m), f_(m[:, 0]), f_(m[:, 1]), f_(m[:, 2]), fs); return y
f_ = lambda a: np.ascontiguousarray(a, np.float64)
def comp_gain(key, thr=-20, ratio=4, att=.004, rel=.12, knee=6, fs=SR):
    key = f32(key); g = np.empty_like(key); LIB.zt_comp(key, g, len(key), fs, thr, ratio, att, rel, knee); return g
def limit(lr, ceil=.89, rel=.09, look=128, fs=SR):
    a = f32(lr).copy(); LIB.zt_limit(a, len(a), fs, ceil, rel, look); return a

db = lambda x: 10. ** (np.asarray(x) / 20.)
todb = lambda x: 20 * np.log10(np.maximum(np.abs(x), 1e-12))
def tt(sec, fs=SR): return np.arange(int(sec * fs)) / fs
def noise(n, rng): return rng.standard_normal(n).astype(np.float32)
def but(x, f, kind="low", order=2, fs=SR):
    s = signal.butter(order, np.asarray(f) / (fs / 2), kind, output="sos"); return signal.sosfilt(s, x, axis=0)
def circ(x, H, fs=SR):
    """Kreisfaltung: H(f) als Funktion der Frequenz -> Schleifen bleiben nahtlos."""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / fs); return np.fft.irfft(X * H(f), len(x))
def bell(f, f0, g_db, q=1.): w = np.log2(np.maximum(f, 1.) / f0) * q; return db(g_db * np.exp(-w * w * 2.))
def shelf(f, f0, g_db, s=1.): return db(g_db / (1 + (f0 / np.maximum(f, 1.)) ** (2 * s)))      # Anhebung oben
def lp(f, f0, n=2): return 1 / np.sqrt(1 + (f / f0) ** (2 * n))
def hp(f, f0, n=2): return 1 / np.sqrt(1 + (f0 / np.maximum(f, .5)) ** (2 * n))
def pink(n, rng, fs=SR, slope=.5, lo=20.):
    f = np.fft.rfftfreq(n, 1 / fs); X = np.fft.rfft(rng.standard_normal(n)); X *= 1 / np.maximum(f, lo) ** slope; y = np.fft.irfft(X, n); return y / np.std(y)
def loopify(x, fade):
    """Ueberlappt die letzten `fade` Werte in den Anfang -> nahtlose Schleife der Laenge len-fade."""
    n = len(x) - fade; y = x[:n].copy(); w = np.linspace(0, 1, fade, endpoint=False); w = w if x.ndim == 1 else w[:, None]
    y[:fade] = x[:fade] * np.sqrt(w) + x[n:] * np.sqrt(1 - w); return y

# --- Pegel nach ITU-R BS.1770 -------------------------------------------------------------------------------------
def kweight(x, fs=SR):
    f0, G, Q = 1681.974450955533, 3.999843853973347, .7071752369554196; K = np.tan(np.pi * f0 / fs); Vh = 10 ** (G / 20); Vb = Vh ** .4996667741545416; a0 = 1 + K / Q + K * K
    b = [(Vh + Vb * K / Q + K * K) / a0, 2 * (K * K - Vh) / a0, (Vh - Vb * K / Q + K * K) / a0]; a = [1, 2 * (K * K - 1) / a0, (1 - K / Q + K * K) / a0]
    x = signal.lfilter(b, a, x, axis=0); f0, Q = 38.13547087602444, .5003270373238773; K = np.tan(np.pi * f0 / fs); a0 = 1 + K / Q + K * K
    return signal.lfilter([1, -2, 1], [1, 2 * (K * K - 1) / a0, (1 - K / Q + K * K) / a0], x, axis=0)
def lufs(x, fs=SR, gate=True):
    x = np.asarray(x, float); x = x[:, None] if x.ndim == 1 else x
    if len(x) < fs * .4: x = np.tile(x, (int(fs * .4 / len(x)) + 2, 1))
    y = kweight(x, fs); w = int(.4 * fs); h = int(.1 * fs); c = np.vstack([np.zeros((1, y.shape[1])), np.cumsum(y * y, 0)])
    i = np.arange(0, len(y) - w + 1, h); p = ((c[i + w] - c[i]) / w).sum(1); L = -.691 + 10 * np.log10(np.maximum(p, 1e-15))
    if gate:
        q = p[L > -70]
        if len(q) == 0: return -99.
        r = -.691 + 10 * np.log10(q.mean()) - 10; q = p[(L > -70) & (L > r)]; return float(-.691 + 10 * np.log10(q.mean()))
    return float(-.691 + 10 * np.log10(p.mean()))

# --- Dateien ----------------------------------------------------------------------------------------------------
def write_wav(path, x, fs=SR, loop=False, import_mode=2, tpdf=True):
    """16 bit, optional Schleifenpunkte im smpl-Block. Legt die passende .import-Vorlage an (0 = PCM, 2 = QOA)."""
    os.makedirs(os.path.dirname(path), exist_ok=True); x = np.asarray(x, float); ch = 1 if x.ndim == 1 else x.shape[1]
    q = x * 32767.
    if tpdf: r = np.random.default_rng(1); q = q + r.random(x.shape) - r.random(x.shape)
    d = np.clip(np.round(q), -32768, 32767).astype("<i2").tobytes()
    ck = b"fmt " + struct.pack("<IHHIIHH", 16, 1, ch, fs, fs * 2 * ch, 2 * ch, 16)
    if loop: ck += b"smpl" + struct.pack("<I9I6I", 60, 0, 0, int(1e9 / fs), 60, 0, 0, 0, 1, 0, 0, 0, 0, len(x), 0, 0)        # Godot zaehlt das Ende ausschliesslich
    ck += b"data" + struct.pack("<I", len(d)) + d
    open(path, "wb").write(b"RIFF" + struct.pack("<I", 4 + len(ck)) + b"WAVE" + ck)
    imp = path + ".import"
    if not os.path.exists(imp) or ("compress/mode=%d" % import_mode) not in open(imp).read():
        open(imp, "w").write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[params]\n\nforce/8_bit=false\nforce/mono=false\nforce/max_rate=false\nforce/max_rate_hz=44100\nedit/trim=false\nedit/normalize=false\nedit/loop_mode=0\nedit/loop_begin=0\nedit/loop_end=-1\ncompress/mode=%d\n' % import_mode)
def write_ogg(path, x, fs=SR, q=6, loop=True):
    os.makedirs(os.path.dirname(path), exist_ok=True); x = np.asarray(x, float); tmp = path + ".tmp.wav"; w = wave.open(tmp, "wb"); w.setnchannels(x.shape[1]); w.setsampwidth(3); w.setframerate(fs)
    i = np.clip(np.round(x * 8388607), -8388608, 8388607).astype("<i4").view(np.uint8).reshape(-1, 4)[:, :3].tobytes(); w.writeframes(i); w.close()
    subprocess.check_call(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), "-map_metadata", "-1", "-bitexact", path]); os.remove(tmp)
    imp = path + ".import"
    if not os.path.exists(imp): open(imp, "w").write('[remap]\n\nimporter="oggvorbisstr"\ntype="AudioStreamOggVorbis"\n\n[params]\n\nloop=%s\nloop_offset=0\nbpm=0\nbeat_count=0\nbar_beats=4\n' % str(loop).lower())
def read_wav(path):
    """WAV als -1..1. Das Format steht im fmt-Block: frueher wurde immer 16 Bit angenommen, und aus einem 32-Bit-Mitschnitt wurde Rauschen in halbem Tempo."""
    b = open(path, "rb").read(); i = 12; fs = ch = art = bit = 0
    while i + 8 <= len(b):
        k, n = b[i:i+4], struct.unpack("<I", b[i+4:i+8])[0]
        if k == b"fmt ":
            art, ch, fs = struct.unpack("<HHI", b[i+8:i+16]); bit = struct.unpack("<H", b[i+22:i+24])[0]
            if art == 0xFFFE: art = struct.unpack("<H", b[i+32:i+34])[0]
        if k == b"data":
            r = b[i+8:min(i+8+n, len(b))]; r = r[:len(r) // (ch * bit // 8) * (ch * bit // 8)]
            if (art, bit) == (1, 16): x = np.frombuffer(r, "<i2") / 32768.
            elif (art, bit) == (1, 24): q = np.frombuffer(r, np.uint8).reshape(-1, 3).astype(np.int32); x = ((q[:, 0] | q[:, 1] << 8 | q[:, 2] << 16) << 8 >> 8) / 8388608.
            elif (art, bit) == (1, 32): x = np.frombuffer(r, "<i4") / 2147483648.
            elif (art, bit) == (3, 32): x = np.frombuffer(r, "<f4").astype(float)
            else: raise ValueError("%s: WAV-Format %d mit %d Bit kenne ich nicht" % (path, art, bit))
            return (x if ch == 1 else x.reshape(-1, ch)), fs
        i += 8 + n + (n & 1)
    raise ValueError(path + ": kein Ton gefunden")

# --- Bilder zum Ansehen (ohne matplotlib) ---------------------------------------------------------------------------
def spec_png(path, x, fs=SR, fmax=12000, h=420, w=1500, nfft=4096, rng_db=80, title="", log=False, lines=None):
    import cv2
    x = np.asarray(x, float); x = x if x.ndim == 1 else x.mean(1); hop = max(1, (len(x) - nfft) // w)
    if len(x) < nfft + 8: x = np.pad(x, (0, nfft + 8 - len(x)))
    f, t, S = signal.stft(x, fs, "hann", nfft, nfft - max(1, min(hop, nfft // 2)), boundary=None); L = 20 * np.log10(np.abs(S) + 1e-9); top = np.percentile(L, 99.9)
    yy = np.geomspace(30, fmax, h) if log else np.linspace(0, fmax, h); idx = np.clip(np.searchsorted(f, yy), 0, len(f) - 1); I = L[idx][::-1]
    I = np.clip((I - top + rng_db) / rng_db, 0, 1); I = cv2.resize((I * 255).astype(np.uint8), (w, h), interpolation=cv2.INTER_AREA); I = cv2.applyColorMap(I, cv2.COLORMAP_INFERNO)
    W = np.zeros((90, w, 3), np.uint8); s = np.linspace(0, len(x), w + 1).astype(int); m = np.abs(x).max() + 1e-9
    for i in range(w): a = x[s[i]:max(s[i+1], s[i] + 1)]; cv2.line(W, (i, int(45 - a.max() / m * 43)), (i, int(45 - a.min() / m * 43)), (120, 220, 120), 1)
    for fr in ([50, 100, 200, 500, 1000, 2000, 5000, 10000] if log else range(1000, int(fmax), 1000)):
        if fr < fmax: y = h - int(np.interp(fr, yy, np.arange(h))); cv2.line(I, (0, y), (8, y), (255, 255, 255), 1); cv2.putText(I, str(fr), (12, y + 4), 0, .38, (255, 255, 255), 1)
    cv2.putText(I, "%s  %.2fs  Spitze %.2f  %.1f LUFS" % (title, len(x) / fs, m, lufs(x, fs)), (70, 18), 0, .5, (255, 255, 255), 1); img = np.vstack([I, W])
    if path: cv2.imwrite(path, img)
    return img
