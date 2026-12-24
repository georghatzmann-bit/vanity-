#!/usr/bin/env python3
"""FIGUREN: Fahrer und Leonie. Aufruf: python3 blender/figuren.py [stoff] [bau] [export] [fahrer|leonie]   (ohne Angabe: alles)
1. laden  - CC0-Rohdaten holen (MakeHuman/MPFB)          2. stoff - Kleidung naehen und simulieren (stehend + sitzend), Zwischenablage $ZT_FIG/cache
3. bau    - Spielnetze, UV, Texturen (Falten-Normalen stehend/sitzend, AO, Farbe), Haare, Helme, Schuhe     4. export - GLB + Texturen nach game/assets/models/figuren"""
import os, sys, time, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, cv2
from scipy.spatial import cKDTree
from figuren_koerper import *
from figuren_stoff import *
from figuren_kleidung import *
import figuren_teile as T_
from figuren_teile import raster, fuellen, dreiecke, vereine, spiegel, glatt

ZIEL = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../game/assets/models/figuren")); CA = S + "/cache"; TEX = ZIEL + "/tex"
rng = np.random.default_rng(7)
KLEID = {
    "fahrer": dict(hose=dict(schenkel=.60, knie=.425, saum=.375, stau=.02), jacke=dict(W=.552, lang=.590, A=.235, aermel=.525, cuff=.240, zip=1.0, kragen=.046, kragen_k=(0, 0, .2, 1.0), saum=1.0, hoch=.05, k=(0, 0, .25, 14.)), th=.010, pulli=.006),
    "leonie": dict(hose=dict(bund=.75, huefte=1.02, schenkel=.62, knie=.45, saum=.375, stau=-.022, k=(0, 0, .4, 22.)), jacke=dict(W=.600, lang=.615, A=.240, aermel=.485, cuff=.235, rib=.84, kragen=.040, kragen_k=(0, 0, .3, 6.), zip=.93, hoch=.085, hals=.084, k=(0, 0, .4, 26.)), th=.010, pulli=.016),
}


def koerpergewichte(m):
    V, W0 = m.V[:m.nb], m.W[:m.nb]; t = cKDTree(V)
    def gew(P, ohne=(), k=6):
        d, i = t.query(P, k=k); q = 1 / (d + 2e-3) ** 1.5; q /= q.sum(1, keepdims=True); w = (W0[i] * q[..., None]).sum(1)
        for b in ohne: w[:, m.bi[b]] = 0
        leer = w.sum(1) < .15  # ueber der Hand haengende Buendchen: naechste erlaubte Koerperstelle statt gar keiner
        if leer.any():
            ja = np.setdiff1d(np.arange(W0.shape[1]), [m.bi[b] for b in ohne]); ok = np.where(W0[:, ja].sum(1) > .6)[0]; _, i = cKDTree(V[ok]).query(P[leer], k=4); w2 = np.zeros((leer.sum(), W0.shape[1])); w2[:, ja] = W0[ok[i]][:, :, ja].mean(1); w[leer] = w2
        return w / np.maximum(w.sum(1, keepdims=True), 1e-9)
    return gew

HANDK = [f"{f}_{i:02d}_{q}" for f in ("index", "middle", "ring", "pinky", "thumb") for i in (1, 2, 3) for q in "lr"]
def vier(W):
    """Hoechstens 4 Knochen je Punkt"""
    i = np.argsort(-W, 1)[:, 4:]; W = W.copy(); np.put_along_axis(W, i, 0, 1); W[W < .01] = 0; return W / W.sum(1, keepdims=True)


# ================================================================ 2. Stoff
def stoff(w):
    os.makedirs(CA, exist_ok=True); m = Mensch(SPEC[w]); K = KLEID[w]; V = m.V[:m.nb]; gew = koerpergewichte(m); P, N = wolke(V, m.bf); WP = gew(P, k=4); t = time.time()
    fus = WP[:, [m.bi[b] for b in ("foot_l", "foot_r", "ball_l", "ball_r")]].sum(1); P = P + N * (.012 * glatt(.2, .8, fus))[:, None]; hand = WP[:, [m.bi[b] for b in HANDK + ["hand_l", "hand_r"]]].sum(1); P -= N * (.004 * hand)[:, None]
    p0 = Pose(m); ruhe_normalen(m, p0); p0.fk(); p1 = sitzpose(m, KLEID[w].get("basis", w)); S0 = MASS["sitz"] if KLEID[w].get("basis", w) == "fahrer" else MASS["psitz"]; sitz = dict(b=.13, y0=S0[1] - .25, y1=S0[1] + .22, z=S0[2]); ruhe = lambda k: (P, N, None)
    H = hose(m, **K["hose"]); H.lauf(36, ruhe, naehen=30, th=.004, g=2.0, daempf=.97, mu=.5, pins=bund_pins(m, H)); H.lauf(34, ruhe, th=.004, mu=.6, pins=bund_pins(m, H)); h0 = H.verschweissen(H.X)
    ablauf(m, H, P, N, WP, p0, p1, 45, 24, sitz, bund=True, th=.004, mu=.5); h1 = H.verschweissen(H.X); np.savez(f"{CA}/{w}_hose", X0=h0, X1=h1, UV=H.UV, wurzel=H.wurzel, info=json.dumps({k: v for k, v in H.info.items() if not isinstance(v, np.ndarray)}), teile=json.dumps({k: [int(g[0, 0]), *g.shape] for k, g in H.P.items()})); print(w, "Hose", round(time.time() - t), "s")
    # Jacke ueber Koerper mit Pulli + Hosenbund
    P0, N0 = P, N; P, N = wolke(huelle(m, K["pulli"]), m.bf); P -= N * (.004 * hand)[:, None]
    J = jacke(m, **K["jacke"]); WH = vier(gew(h0, ohne=HANDK + ["hand_l", "hand_r", "lowerarm_l", "lowerarm_r"])); d1 = p1.unskin(h1, WH) - h0; NH = normalen(h0, H.Q); oben = (h0[:, 2] > H.info["zw"] - .22) & (np.arange(len(h0)) % 2 == 0); dick = np.full(J.n, K["th"])
    def kol(P2, d): return np.concatenate([P, h0[oben] + d * d1[oben]]), np.concatenate([N, NH[oben]])
    PP, NN = kol(P, 0); J.lauf(34, lambda k: (PP, NN, None), naehen=28, th=dick, g=2.0, daempf=.97, mu=.35); J.lauf(26, lambda k: (PP, NN, None), th=dick, mu=.16, daempf=.97); J.lauf(22, lambda k: (PP, NN, None), th=dick); j0 = J.verschweissen(J.X); WW = np.concatenate([WP, WH[oben]])
    ablauf(m, J, PP, NN, WW, p0, p1, 45, 24, sitz, th=dick, mu=.5, extra=(len(P), d1[oben])); j1 = J.verschweissen(J.X); np.savez(f"{CA}/{w}_jacke", X0=j0, X1=j1, UV=J.UV, wurzel=J.wurzel, info=json.dumps({k: v for k, v in J.info.items() if not isinstance(v, np.ndarray)}), teile=json.dumps({k: [int(g[0, 0]), *g.shape] for k, g in J.P.items()})); print(w, "Jacke", round(time.time() - t), "s")
    kapuzen(w, m, P0, N0, WP, j0, J.Q)

def nur_kapuze(w):
    m = Mensch(SPEC[w]); P, N = wolke(m.V[:m.nb], m.bf); WP = koerpergewichte(m)(P, k=4); kapuzen(w, m, P, N, WP, np.load(f"{CA}/{w}_jacke.npz")["X0"], jacke(m, **KLEID[w]["jacke"]).Q)

def kapuzen(w, m, P, N, WP, j0, JQ):
    k = kapuze(m, steh=.040 if KLEID[w].get("basis", w) == "fahrer" else .022, r0=.080 if KLEID[w].get("basis", w) == "fahrer" else .076); kopf = WP[:, m.bi["head"]] > .4; NJ = normalen(j0, JQ); PP = np.concatenate([P[~kopf], j0]); NN = np.concatenate([N[~kopf], NJ])
    k.lauf(56, lambda i: (PP, NN, None), naehen=12, th=.007, mu=.7, daempf=.97, rself=.0085, wind=lambda i: np.array([0, -6. if i < 26 else 0, 0])); np.savez(f"{CA}/{w}_kapuze", X0=k.verschweissen(k.X), UV=k.UV, wurzel=k.wurzel, info="{}", teile=json.dumps({"k": [0, *k.P["k"].shape]})); print(w, "Kapuze")

if __name__ == "__main__":
    a = sys.argv[1:]; wer = [x for x in a if x in SPEC] or list(SPEC); st = [x for x in a if x not in SPEC] or ["laden", "stoff", "bau"]
    if "laden" in st: laden()
    if "stoff" in st:
        for w in wer: stoff(w)
    if "kapuze" in st:
        for w in wer: nur_kapuze(w)
    if "haarprobe" in st:
        import figuren_bau
        for w in wer: figuren_bau.haarprobe(w)
    if "bau" in st:
        import figuren_bau
        for w in wer: figuren_bau.bau(w)
