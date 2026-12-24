"""FIGUREN: Haare aus Karten. Atlas (straehnen_textur) -> Leitlinien wachsen auf Kopf/Jacke (wachse) -> Karten (karten).
Punktfarbe: r = Phase, g = Laenge in m, b = Lage (0 innen .. 1 aussen). UV: u = Spalte im Atlas, v = Wurzel -> Spitze.
Neue Frisur: Felder ziel(p, s) (Kaemmrichtung) und Lagen aendern, dann `python3 blender/figuren.py haarprobe leonie` und ansehen (FIGUREN_BAUEN.md)."""
import numpy as np, cv2
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter
from figuren_teile import glatt
from figuren_stoff import normalen, wolke

SPALTEN = 8
#        Haare unten/oben, Buendel, Streuung, Zusammenlaufen, Laenge Mittel/Streuung, Dicke px
ATLAS = [(95, 150, 6, .085, .25, .97, .05, 2.6), (80, 135, 5, .090, .30, .95, .07, 2.6), (55, 105, 5, .080, .40, .93, .09, 2.5), (40, 85, 4, .080, .45, .90, .11, 2.4),
         (22, 62, 4, .070, .50, .88, .12, 2.3), (10, 44, 3, .070, .55, .85, .14, 2.2), (0, 27, 3, .080, .60, .82, .16, 2.0), (0, 14, 3, .110, .50, .80, .18, 1.8)]
verteil = lambda k: np.linspace(0, 1, k) ** 1.45      # Punkte entlang der Straehne: am Kopf dicht (dort biegt sie), unten weit


def straehnen_textur(res=(2048, 1024), seed=3):
    """-> Deckung, Helligkeit, Versatz (je 0..1). Spalte 0 dicht .. Spalte 7 einzelne Haare; Raender, Wurzeln und Spitzen fransen aus.
    Erst dunkle Haare unten, dann helle Buendel darueber: so bleibt die Tiefe auch in kleinen Mip-Stufen sichtbar."""
    W, H = res; ss = 2; rg = np.random.default_rng(seed); A, C, G = (np.full((H * ss, W * ss), v, np.float32) for v in (0, .4, .5)); w = W * ss / SPALTEN; y = np.linspace(0, 1, 44)
    for c, (nu, no, nb, streu, zus, lm, ls, dick) in enumerate(ATLAS):
        bx = np.linspace(.20, .80, nb) + rg.normal(0, .025, nb); bh = rg.permutation(np.linspace(-.20, .20, nb)); bg = rg.permutation(np.linspace(.15, .85, nb)); bl = rg.normal(0, .04, nb)
        for i in range(nu + no):
            unten = i < nu; b = rg.integers(nb); x0 = np.clip(rg.uniform(.14, .86) if unten else bx[b] + rg.normal(0, streu), .05, .95); l = float(np.clip(rg.normal(lm, ls) + bl[b] - .06 * unten, .35, 1.0)); y0 = rg.random() ** 2 * .010
            yy = y0 + (l - y0) * y; x1 = (1 - zus) * x0 + zus * bx[b] + rg.normal(0, .018); amp = rg.normal(0, .020); ph, fr = rg.uniform(0, 6.28), rg.uniform(.5, 1.5)
            x = np.clip(x0 + (x1 - x0) * glatt(0, 1, y) + amp * np.sin(y * fr * 6.28 + ph) * y, .025, .975); p = (np.stack([(c + x) * w, yy * H * ss], 1) * 16).astype(np.int32)
            hell = float(np.clip(rg.normal(.17, .05) if unten else .55 + bh[b] + rg.normal(0, .13), .05, 1)); ver = float(np.clip(bg[b] + rg.normal(0, .15), 0, 1)); d = dick * ss * rg.uniform(.7, 1.35)
            for a, e, k in ((0, 26, 1.0), (25, 35, .72), (34, 41, .45), (40, 44, .28)):
                t = max(1, int(round(d * k)))
                for z, v in ((A, 1.0), (C, hell), (G, ver)): cv2.polylines(z, [p[a:e]], False, v, t, cv2.LINE_AA, 4)
    A, C, G = (cv2.resize(z, res, interpolation=cv2.INTER_AREA) for z in (A, C, G)); return np.clip(A, 0, 1), C, G


def karten(G, N, breite, rg, spalten, kruemm=.22, welle=0.0):
    """Leitlinien n x k x 3 + Aussenrichtung -> Netz. spalten: Gewichte der 8 Atlas-Spalten"""
    n, k, _ = G.shape; T = np.gradient(G, axis=1); T /= np.maximum(np.linalg.norm(T, axis=2, keepdims=True), 1e-9); B = np.cross(T, N); B /= np.maximum(np.linalg.norm(B, axis=2, keepdims=True), 1e-9); N = np.cross(B, T); t = verteil(k); kr = kruemm * glatt(.01, .12, t)
    w = breite[:, None] * np.interp(t, [0, .08, .4, .75, 1], [.72, .92, 1.0, .86, .55]); L = np.linalg.norm(np.diff(G, axis=1), axis=2).sum(1); ph = rg.random(n); sp = rg.choice(SPALTEN, n, p=np.array(spalten) / np.sum(spalten)); fl = np.where(rg.random(n) < .5, -1, 1); V, UV, NO, CO = [], [], [], []
    for x in (-1, 0, 1):
        V.append(G + B * (x * w / 2)[..., None] - N * (kr * w * x * x / 2)[..., None]); u = (sp[:, None] + .5 + fl[:, None] * x * .49) / SPALTEN; UV.append(np.stack([np.broadcast_to(u, (n, k)), np.broadcast_to(1 - t, (n, k))], 2)); m = N + B * x * .42; NO.append(m / np.linalg.norm(m, axis=2, keepdims=True)); CO.append(np.stack([np.broadcast_to(ph[:, None], (n, k)), np.broadcast_to(L[:, None], (n, k)), np.zeros((n, k)), np.ones((n, k))], 2))
    V, UV, NO, CO = (np.stack(a, 2) for a in (V, UV, NO, CO)); g = np.arange(n * k * 3).reshape(n, k, 3); F = np.concatenate([np.stack([g[:, :-1, i], g[:, :-1, i + 1], g[:, 1:, i + 1], g[:, 1:, i]], -1).reshape(-1, 4) for i in (0, 1)])
    return dict(v=V.reshape(-1, 3), f=F, uv=UV.reshape(-1, 2), n=NO.reshape(-1, 3), col=CO.reshape(-1, 4))


def wachse(wz, wn, ziel, laenge, wolke_, k, abst, zug, anlegen=None, schnitt=None, welle=None, start=.35, mehr=None):
    """Leitlinien von der Wurzel aus wachsen lassen. ziel(p, s) -> Kaemmrichtung; abst = Abstand zur Haut je Straehne; wolke_ = (P, N) zum Aufliegen;
    schnitt(p) -> True, wo die Schere war; welle = (Hub m, Wellenlaenge m, Phase je Straehne); mehr(p) = Zusatzabstand (z. B. ueber der Jacke)"""
    T = cKDTree(wolke_[0]); n = len(wz); ns = 52; ds = laenge / ns; p = wz + wn * .0015; d = wn * np.reshape(np.broadcast_to(start, n), (-1, 1)) + ziel(p, 0 * laenge); d /= np.linalg.norm(d, axis=1, keepdims=True); G, NN = [wz - wn * .002], [wn]
    for i in range(ns):
        s = (i + 1) * ds; d = (1 - zug) * d + zug * ziel(p, s); d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); p = p + d * ds[:, None]; dd, ii = T.query(p, k=5); q = 1 / (dd + .002) ** 2; q /= q.sum(1, keepdims=True); b = (wolke_[0][ii] * q[..., None]).sum(1); no = (wolke_[1][ii] * q[..., None]).sum(1); no /= np.maximum(np.linalg.norm(no, axis=1, keepdims=True), 1e-9)
        h = ((p - b) * no).sum(1); soll = abst * np.clip(s / .010, .45, 1) + (mehr(p) if mehr is not None else 0); m = (h < soll) & (dd[:, 0] < .06); p[m] += (no * (soll - h)[:, None])[m]; di = (d * no).sum(1); m2 = m & (di < 0); d[m2] -= (no * di[:, None])[m2]
        if anlegen is not None: u = np.clip((h - soll) / .010, 0, 1) * anlegen(p); p -= no * (np.clip(h - soll, 0, .9 * ds) * .55 * u)[:, None]; d -= no * (np.maximum(di, 0) * .7 * u + .25 * u)[:, None]
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-9); G.append(p.copy()); NN.append(np.where((dd[:, :1] < .10), no, NN[-1]))
    G, NN = np.stack(G, 1), np.stack(NN, 1); NN = gaussian_filter(NN, (0, 2.5, 0)); NN /= np.maximum(np.linalg.norm(NN, axis=2, keepdims=True), 1e-9); ende = np.full(n, float(ns))
    if schnitt is not None:
        ab = schnitt(G); erst = np.where(ab.any(1), ab.argmax(1), ns); ende = np.maximum(erst.astype(float), 6)
    if welle is not None:
        hub, lam, ph = welle; s = np.arange(ns + 1)[None] * ds[:, None]; Tn = np.gradient(G, axis=1); Tn /= np.maximum(np.linalg.norm(Tn, axis=2, keepdims=True), 1e-9); B = np.cross(Tn, NN); a = np.reshape(hub, (-1, 1)) * glatt(.06, .30, s); q = 2 * np.pi * (s / lam + ph[:, None]); G = G + B * (a * np.sin(q))[..., None] + NN * (a * .55 * (1 + np.cos(q)))[..., None]
    j = verteil(k)[None] * ende[:, None]; j0 = np.minimum(np.floor(j).astype(int), ns - 1); f = (j - j0)[..., None]; r = np.arange(n)[:, None]; mix = lambda X: X[r, j0] * (1 - f) + X[r, j0 + 1] * f; return mix(G), mix(NN)


def _netze(ms, lagen, ord_, b_kopf):
    o = 0; F = []
    for q in ms: F.append(q["f"] + o); o += len(q["v"])
    r = {k: np.concatenate([q[k] for q in ms]) for k in ("v", "uv", "n", "col")}; r["f"] = np.concatenate(F); r["col"][:, 2] = np.concatenate([np.full(len(q["v"]), l) for q, l in zip(ms, lagen)]); r["W"] = np.zeros((len(r["v"]), ord_)); r["W"][:, b_kopf] = 1; return r


def _kopfhaut(m, linie, bones, grenze=.5):
    e = (m.joints["joint-l-eye"] + m.joints["joint-r-eye"]) / 2; V = m.V[:m.nb]; Q = np.array([list(f) for f in m.bf if len(f) == 4 and (m.W[f][:, [m.bi[b] for b in bones]].sum(1) > grenze).all()]); ar = np.linalg.norm(np.cross(V[Q[:, 2]] - V[Q[:, 0]], V[Q[:, 3]] - V[Q[:, 1]]), axis=1); NV = normalen(V, np.array(m.bf)); ctr = V[Q].mean(1)
    def wurzeln(n, wo, rg):
        w = ar * np.maximum(wo, 0); i = rg.choice(len(Q), n, p=w / w.sum()); a, b = rg.random((2, n)); u = np.stack([(1 - a) * (1 - b), a * (1 - b), a * b, (1 - a) * b], 1); q = Q[i]; no = (NV[q] * u[..., None]).sum(1); return (V[q] * u[..., None]).sum(1), no / np.linalg.norm(no, axis=1, keepdims=True)
    def auf(q):  # Punkt auf die Kopfhaut druecken
        u = np.unique(Q); dd, i = cKDTree(V[u]).query(q, k=4); i = u[i]; g = 1 / (dd + .001) ** 2; g /= g.sum(1, keepdims=True); a = (V[i] * g[..., None]).sum(1); b = (NV[i] * g[..., None]).sum(1); return a, b / np.linalg.norm(b, axis=1, keepdims=True)
    return e, e + [0, -.088, .012], ctr, linie(ctr - e), wurzeln, auf


EINS = lambda t: t / np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
SCHEITEL = -.014  # Scheitel leicht links

def leonie(m, linie, kleider, arm, helm_unten=None):
    """Schulterlange, leicht gewellte Haare mit Scheitel; helm_unten: nur das, was unten aus dem Helm schaut. kleider: Liste (v, f)"""
    rg = np.random.default_rng(11); e, c, ctr, hl, wurzeln, auf = _kopfhaut(m, linie, ["head", "neck_01"]); P, N = wolke(m.V[:m.nb], m.bf); keep = (P[:, 2] > m.bones["spine_02"]["head"][2]) & ~arm(P); W = (np.concatenate([P[keep]] + [v for v, f in kleider]), np.concatenate([N[keep]] + [normalen(v, f) for v, f in kleider])); H = []; lage = []
    phase = lambda a, n: (np.arctan2(a[:, 0] - c[0], a[:, 1] - c[1]) * .55 + rg.normal(0, .09, n)) % 1.0
    if helm_unten is None:
        def ziel(p, s):
            r = p - c; x = r[:, 0] - SCHEITEL; sd = np.sign(np.where(np.abs(x) < 1e-4, 1e-4, x)); ob = glatt(.028, .092, r[:, 2]); vo = glatt(-.02, .07, r[:, 1]); hi = glatt(-.02, -.09, r[:, 1])
            t = np.stack([sd * (1.0 * ob + (.16 * glatt(-.05, .02, r[:, 1]) - .10 * hi) * (1 - ob) * glatt(.092, .070, np.abs(r[:, 0])) * np.clip(np.abs(r[:, 0]) / .02, 0, 1)), -.34 * ob - (.10 + .34 * glatt(-.02, .05, r[:, 2])) * vo * (1 - ob) - .16 * hi, -.30 * ob - 1.0 * (1 - ob)], 1)
            # unterhalb der Ohren: vordere Straehnen fallen nach vorn auf die Jacke, hintere nach hinten; Fuelle wird zum Hals hin schmaler
            un = glatt(-.05, -.14, r[:, 2]); t[:, 1] += un * np.where(r[:, 1] > .012, .10, -.30) ; t[:, 0] -= np.sign(r[:, 0]) * un * np.clip((np.abs(r[:, 0]) - .088) / .03, 0, 1.4) * .55; return EINS(t)
        auf_jacke = lambda p: .0055 * glatt(c[2] - .10, c[2] - .17, p[:, 2])
        anl = lambda p: glatt(c[2] - .055, c[2] + .005, p[:, 2]); vorn = glatt(-.02, .05, ctr[:, 1] - c[1]); z = ctr[:, 2] - c[2]; sch = np.exp(-((ctr[:, 0] - c[0] - SCHEITEL) / .026) ** 2) * (z > .03)
        def lagen(n, wo, ab, br, sp, l, breit, lang=.60, k=12, wurz=None, start=.35, hub=.0045, stufe=0.0):
            a, b = wurzeln(n, wo, rg) if wurz is None else wurz; zc = c[2] - .335 + .055 * glatt(-.01, .05, a[:, 1] - c[1]) + rg.normal(0, .014, n) + stufe * rg.random(n); g, nn = wachse(a, b, ziel, np.full(n, lang), W, k, ab + rg.uniform(0, .004, n), .20, anl, lambda G: G[..., 2] < zc[:, None], (rg.uniform(.5, 1.3, n) * hub, .155, phase(a, n)), start, auf_jacke); H.append(karten(g, nn, rg.normal(br, breit, n).clip(br * .6, br * 1.5), rg, sp)); lage.append(l)
        lagen(160, (hl > .03) * 1., .0030, .027, [.55, .35, .10, 0, 0, 0, 0, 0], .0, .003)
        lagen(175, (hl > .05) * (.5 + 1.5 * sch + .6 * (z > .02)), .0060, .021, [.10, .30, .35, .25, 0, 0, 0, 0], .45, .003)
        n = 210; wk = rg.uniform(.62, 2.45, n); q = c + np.stack([np.full(n, SCHEITEL) + np.where(np.arange(n) % 2, 1, -1) * rg.uniform(.0002, .0030, n), np.cos(wk) * .105, np.sin(wk) * .105], 1); a, b = auf(q); a[:, 0] = q[:, 0]
        lagen(n, None, .0060, .018, [0, .2, .3, .25, .2, .05, 0, 0], .8, .003, wurz=(a, b), start=.55, stufe=.05)
        lagen(125, (hl > .05) * (.2 + 3 * sch + .5 * (z > .05)), .0095, .016, [0, 0, .1, .25, .35, .3, 0, 0], 1., .003, start=.5, hub=.007, stufe=.09)
        lagen(200, np.exp(-((hl - .035) / .032) ** 2) * (.15 + vorn), .0030, .0105, [0, 0, .1, .2, .3, .25, .15, 0],   .65, .002, k=11, start=.2, stufe=.05)     # Haaransatz
        lagen(30, (hl > .04) * (.4 + sch), .0120, .012, [0, 0, 0, 0, 0, .2, .4, .4], 1., .003, k=20, start=.55, hub=.010, stufe=.10)                              # lose Haare
        n = 190; a, b = wurzeln(n, np.exp(-((hl - .004) / .020) ** 2) * (.25 + vorn), rg); g, nn = wachse(a, b, ziel, rg.uniform(.022, .060, n), W, 6, .0012 + rg.uniform(0, .002, n), .22, None, start=.25); H.append(karten(g, nn, rg.uniform(.004, .008, n), rg, [0, 0, 0, 0, .1, .3, .4, .2])); lage.append(.7)   # Flaum am Ansatz
    else:
        n = 210; az = rg.uniform(1.70, 2 * np.pi - 1.70, n); lay = rg.random(n); rr = .074 + .020 * lay; a = c + np.stack([np.sin(az) * rr, np.cos(az) * rr * 1.10 - .012, np.full(n, helm_unten + .038)], 1); b = np.stack([np.sin(az), np.cos(az), 0 * az], 1); zc = c[2] - .335 + rg.normal(0, .022, n)
        z2 = lambda p, s: EINS(np.stack([.05 * np.sin(az), -.10 + 0 * az, -1 + 0 * az], 1)); g, nn = wachse(a, b * .2 + [0, 0, -.6], z2, np.full(n, .36), W, 13, .004 + .018 * lay, .30, None, lambda G: G[..., 2] < zc[:, None], (rg.uniform(.5, 1.4, n) * .006, .15, phase(a, n)), mehr=lambda p: .004 * glatt(c[2] - .10, c[2] - .17, p[:, 2])); nn[:] = .6 * nn + .4 * b[:, None]; nn /= np.linalg.norm(nn, axis=2, keepdims=True)
        for q0, q1, sp, l in ((0, .4, [.4, .4, .2, 0, 0, 0, 0, 0], .15), (.4, .75, [0, .2, .3, .3, .2, 0, 0, 0], .6), (.75, 1.01, [0, 0, 0, .2, .35, .3, .15, 0], 1.)): i = np.where((lay >= q0) & (lay < q1))[0]; H.append(karten(g[i], nn[i], rg.normal(.025 - .010 * q0, .004, len(i)).clip(.010, .04), rg, sp)); lage.append(l)
    r = _netze(H, lage, len(m.order), m.bi["head"]); zz = r["v"][:, 2] - c[2]; k = glatt(-.10, -.24, zz); r["W"][:, m.bi["head"]] = 1 - k; r["W"][:, m.bi["neck_01"]] = k * .45; r["W"][:, m.bi["spine_03"]] = k * .55; return r


def fahrer(m, linie):
    """Kurzer Schnitt: Seiten knapp, oben laenger und leicht nach vorn-rechts verwuschelt"""
    rg = np.random.default_rng(4); e, c, ctr, hl, wurzeln, auf = _kopfhaut(m, linie, ["head"]); W = wolke(m.V[:m.nb], m.bf); H = []; lage = []; z = ctr[:, 2] - c[2]
    def ziel(ob, wi):
        def f(p, s):
            r = p - c; vo = glatt(-.03, .06, r[:, 1]); t = np.stack([.42 * ob * (1 + .4 * wi) + .10 * np.sign(r[:, 0]) * (1 - ob) + .5 * wi * ob, .80 * ob * (.3 + .7 * vo) - .50 * (1 - ob) + .25 * wi * ob, .12 * ob * vo - 1.0 * (1 - ob)], 1); t[:, 2] += ob * (.30 * np.clip(1 - s / .016, 0, 1) - .55 * glatt(.018, .040, s)); return EINS(t)
        return f
    for n, wo, ab, br, L0, sp, l, st in ((520, (hl > .02) * 1., .0012, .0085, .021, [.2, .3, .3, .2, 0, 0, 0, 0], .1, .3), (480, (hl > .03) * (.35 + 1.6 * (z > .045)), .0032, .0075, .034, [0, 0, .25, .35, .3, .1, 0, 0], .5, .5), (400, (hl > .04) * (.12 + 2.0 * (z > .055)), .0060, .0070, .042, [0, 0, 0, .15, .35, .35, .15, 0], .9, .8), (260, np.exp(-((hl - .020) / .026) ** 2), .0010, .0060, .016, [0, 0, 0, 0, .2, .35, .45, 0], .5, .3)):
        a, b = wurzeln(n, wo, rg); ob = glatt(.030, .082, a[:, 2] - c[2]); wi = rg.normal(0, .22, n) + .25 * np.sin(a[:, 0] * 95 + 1.3 * np.sin(a[:, 1] * 80)); L = L0 * (.42 + .70 * ob) * rg.uniform(.75, 1.2, n); g, nn = wachse(a, b, ziel(ob, wi), L, W, 5, np.full(n, ab), .16, None, start=st * .62 * ob + .08); H.append(karten(g, nn, rg.normal(br, .0014, n).clip(.004, .012), rg, sp)); lage.append(l)
    return _netze(H, lage, len(m.order), m.bi["head"])
