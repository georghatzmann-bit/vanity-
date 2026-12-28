"""FAHRZEUGE backen: python3 blender/autos.py [name ...]   -> game/assets/models/autos/<name>.glb, autos.json, kennzeichen.png, folie.png
Je Datei: koerper_0/1/2 (nah / mittel / fern; 1 und 2 mit Raedern), rad_0 (rechtes Rad, Aussenseite +x), rad_h (falls hinten anders), fahrer.
Ursprung: Radstandmitte am Boden, Bug zeigt nach -Z. Auflieger: Koenigszapfen. Anhaenger: Zugoese.
UV2 = (Materialnummer, Lichtkanal), COLOR.r = Umgebungsschatten, COLOR.g = Abstand zur naechsten Tuer-/Haubenfuge (0 = darauf, 1 = 5 cm und mehr)."""
import sys, os, json, time, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import autos_teile
import autos_tex; from autos_modelle import *; from autos_gross import *
Z = autos_tex.ZIEL
PKW = dict(klein=KLEIN, kompakt=KOMPAKT, kombi=KOMBI, suv=SUV, limo=LIMO, transporter=TRANSPORTER, streife=STREIFE, oldie=OLDIE)
GROSS = dict(zugmaschine=zugmaschine, auflieger=auflieger, bus=bus, traktor=traktor, anhaenger=anhaenger, blitzkasten=blitzkasten, blitzstativ=blitzstativ)
GLANZ, NAHT = 100., 3.5          # lackiertes Blech: so viel mehr zaehlt die Normale bei der Kantenreduktion (rund 3500 Dreiecke je Auto mehr, nur nah), sonst sieht die Spiegelung verbeult aus; NAHT ebenso fuer die Fugen
ZIEL_TRIS = dict(pkw=(None, 3600, 420), gross=(None, 4200, 520))
# Leuchten, Glas und Kennzeichen werfen auf glattes Blech keinen Umgebungsschatten, und alles unter 3 cm Abstand zaehlt dort nicht: Auf den grossen Flaechen liegen nur wenige Punkte,
# der schmale Schatten zog sich als schwarze Schliere bis 15 cm weit und sah aus wie eine Delle.
ANBAU = (11, 12, 13, 14, 15, 16, 17, 18, 21, 31, 40, 41, 42)
def nah_netz(roh):
    """Nahstufe der Pkw: Blech mit genauer Spiegelung, dafuer Sitze und Innenraum (nur durchs Glas zu sehen) sparsamer, damit das Auto kaum teurer wird"""
    P, N, F, M, U, K = roh; i = np.isin(M, (8, 9)); a, b = [weniger(P, N, F[w], M[w], U, K, fehler=e, glanz=GLANZ, naht=NAHT) if w.any() else None for w, e in ((~i, .0014), (i, .004))]
    a = (a[0], glanznormalen(roh, a), *a[2:])
    if b is not None: n = len(a[0]); a = tuple(np.concatenate([x, y + n if k == 2 else y]) for k, (x, y) in enumerate(zip(a, b)))
    return fase(*a)
def teile(q, mitte, extra=None, ao=96, weite=.9):
    """-> Listen fuer glb: deckend und durchsichtig, Folien-UV je Dreieck, Umgebungsschatten"""
    P, N, F, M, U, K = q; ok = (F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2]); F, M = F[ok], M[ok]; a = umgebung(P, N, F, ao, weite, extra=extra); bl = np.zeros(len(P), bool); bl[F[np.isin(M, (0, 29))].reshape(-1)] = True; a = np.where(bl, umgebung(P, N, F[~np.isin(M, ANBAU)], ao, weite, extra=extra, bias=np.where(bl, .03, .004)[:, None]), a); out = []; fq = autos_tex.folie_uv(P); vi = F.reshape(-1); m = np.repeat(M, 3); uv = U[vi].copy(); naht = np.where(U[:, 0] < -1e-6, 1 + U[:, 0] / NAHT_U, 1.); uv[uv[:, 0] < -1e-6] = 0          # COLOR.g: Abstand zur naechsten Fuge (1 = keine in der Naehe)
    for k, f in fq.items():
        i = np.nonzero(m == k)[0]
        if len(i): uv[i] = f(vi[i]); m[i] = 19
    fl = np.repeat(M > 100, 3); key = np.stack([vi, m, np.where(fl, np.round(uv[:, 0] * 4096), 0), np.where(fl, np.round(uv[:, 1] * 4096), 0)], 1); _, i, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); F2 = inv.reshape(-1, 3); s = vi[i]; mm = m[i]; uu = uv[i]
    for name, w in (('auto', m[::3] < 40), ('auto_glas', m[::3] >= 40)):
        G = F2[w]
        if not len(G): continue
        us, iv = np.unique(G, return_inverse=True); q_ = s[us]; C = np.ones((len(us), 4)); C[:, 0] = a[q_] if name == 'auto' else 1; C[:, 1] = naht[q_]; k = np.where(K[q_] > 7.4, 0, K[q_]) if K.max() < 9.5 else np.where((K[q_] > 7.4) & (K[q_] < 9.5), 0, K[q_])
        out.append((P[q_] - [0, 0, mitte], N[q_], iv.reshape(-1, 3), uu[us], np.stack([mm[us].astype(float), k], 1), C, name))
    return out
def schatten(b, B, z0, z1): b.netz([(-B / 2 - .35, .03, z0 - .35), (B / 2 + .35, .03, z0 - .35), (B / 2 + .35, .03, z1 + .35), (-B / 2 - .35, .03, z1 + .35)], [(0, 2, 1), (0, 3, 2)], SCHATTEN, N=np.tile([0, 1., 0], (4, 1)), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])
def mit_raedern(b, rs, I):
    for i, z in enumerate(I['achsen']):
        R, r, br = rs[min(i, len(rs) - 1)]
        for s in (1, -1):
            b.dazu(R, T(s * I['spur'][i], r, z) @ np.diag([s, 1, 1, 1.]))
            if i in I.get('zwilling', []): b.dazu(R, T(s * (I['spur'][i] - br * 1.1), r, z) @ np.diag([s, 1, 1, 1.]))
def baue(name):
    t = time.time(); pk = name in PKW; kn = []; info = {}; tr = []
    autos_teile.LENKER.clear()
    for st in (0, 1, 2):
        if pk:
            sp = PKW[name]; k, b = pkw(sp, st); r, br, zo = sp['rad']
            if st == 0:
                sx = [float(k.pkt('s', z + k.Ra + .05, k.yr)[0][0]) - br / 2 - .012 for z in sp['achsen']]; I = dict(L=float(k.h.V[:, 2].max()), B=2 * float(k.h.V[:, 0].max()), H=float(k.h.V[:, 1].max()), achsen=list(sp['achsen']), rad=sp['rad'], spur=sx); g = sp['innen'] if isinstance(sp['innen'], dict) else dict(vorn=2.30, y=.72, x=.52); sitz_ = (-g.get('x', .36), g.get('y', .30) + .20, g['vorn'] - .10)
            raeder = [(rad(r, br, zo, stufe=st, **sp['raeder']), r, br)]
        else:
            if name.startswith('blitz') and st: continue
            b, I = GROSS[name](st) if not name.startswith('blitz') else GROSS[name](); r, br, zo = I['rad']; sitz_ = dict(zugmaschine=(-.62, 1.46, 1.20), bus=(-.66, .98, 1.36), traktor=(0, 1.36, 3.24)).get(name)
            if name == 'traktor': raeder = [(traktorrad(*I['rad'], st), I['rad'][0], I['rad'][1]), (traktorrad(*I['rad_h'], st), I['rad_h'][0], I['rad_h'][1])]
            else: raeder = [(rad(r, br, zo, 'stahl', 'felge', st, scheibe=False), r, br)] if I['achsen'] else []
        mitte = I.get('mitte', dict(auflieger=1.55, anhaenger=.04).get(name)); mitte = (I['achsen'][0] + I['achsen'][-1]) / 2 if mitte is None else mitte
        if st == 0:
            roh = b.fertig(); w = nah_netz(roh) if pk else fase(*weniger(*roh, fehler=.0014)); ex = Bau(); mit_raedern(ex, raeder, I); e = ex.fertig() if I['achsen'] else None; wb = Bau(); wb.netz(w[0], w[2], w[3], w[1], w[4], w[5])
            if not name.startswith('blitz'): schatten(wb, I['B'], 0, I['L'])
            q = wb.fertig(); kn.append(dict(name='koerper_0', teile=teile(q, mitte, None if e is None else (e[0], e[2])))); tr.append(len(q[2]))
            for i, (R, r_, br_) in enumerate(raeder): f = weniger(*R.fertig(), fehler=.0006); kn.append(dict(name='rad_0' if i == 0 else 'rad_h', teile=[(p[0], *p[1:]) for p in teile(f, 0., ao=64, weite=.25)])); tr.append(len(f[2]))
            lp = {}
            for m, key in ((13, 'schein'), (15, 'brems'), (14, 'rueck'), (16, 'blink')):
                c = w[0][w[2][w[3] == m]].mean(1) if (w[3] == m).any() else np.zeros((0, 3)); c = c[c[:, 0] > 0]
                if key in ('schein',): c = c[c[:, 2] < I['L'] / 2]
                if len(c): lp[key] = [round(float(x), 3) for x in c.mean(0) - [0, 0, mitte]]
            info = dict(L=round(I['L'], 3), B=round(I['B'], 3), H=round(I['H'], 3), bug=round(mitte, 3), heck=round(I['L'] - mitte, 3), achsen=[round(z - mitte, 3) for z in I['achsen']], rad=[round(x[1], 3) for x in raeder], breit=[round(x[2], 3) for x in raeder], spur=[round(x, 3) for x in I['spur']] if I['achsen'] else [], zwilling=I.get('zwilling', []), licht=lp)
            if 'sattel' in I: info['sattel'] = round(I['sattel'] - mitte, 3)
            if name == 'traktor': info['haken'] = round(4.40 - mitte, 3)
            if autos_teile.LENKER: info['lenkrad'] = [round(float(x), 3) for x in np.array(autos_teile.LENKER[-1]) - [0, 0, mitte]]
            if sitz_:
                f = Bau(); fahrer(f, *sitz_, gross=1. if pk else 1.08); f = weniger(*f.fertig(), fehler=.002); kn.append(dict(name='fahrer', teile=teile(f, mitte, (w[0], w[2]), 48))); info['sitz'] = [round(float(x), 3) for x in np.array(sitz_) - [0, 0, mitte]]; tr.append(len(f[2]))
        else:
            mit_raedern(b, raeder, I); f = b.fertig(); z = ZIEL_TRIS['pkw' if pk else 'gross'][st]; w = weniger(*f, ziel=z, fehler=.03 if st == 1 else .12, nw=.012 if st == 1 else .02)
            wb = Bau(); wb.netz(w[0], w[2], w[3], w[1], w[4], w[5]); schatten(wb, I['B'], 0, I['L']) if st == 1 else 0; q = wb.fertig(); kn.append(dict(name='koerper_%d' % st, teile=teile(q, mitte, None, 64))); tr.append(len(q[2]))
    glb(Z + name + '.glb', kn); info['tris'] = tr; print('%-12s %5.0f s  %s  %.2f MB' % (name, time.time() - t, tr, os.path.getsize(Z + name + '.glb') / 1e6), flush=True); return info
if __name__ == '__main__':
    os.makedirs(Z, exist_ok=True); wer = [a for a in sys.argv[1:] if not a.startswith('-')]; ALLE = list(PKW) + list(GROSS)
    if not wer: autos_tex.kennzeichen(); autos_tex.folie()
    for n in wer or ALLE:
        i = baue(n); import fcntl
        with open(Z + 'autos.json', 'a+') as f: fcntl.flock(f, fcntl.LOCK_EX); f.seek(0); t = f.read(); J = json.loads(t) if t.strip() else {}; J[n] = i; f.seek(0); f.truncate(); json.dump(J, f, ensure_ascii=False, indent=1, sort_keys=True)
