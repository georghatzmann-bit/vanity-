"""Baut einen Pkw aus Linien und Gestaltungsangaben. stufe 0 = nah, 1 = mittel, 2 = fern"""
from autos_teile import *
def linie(*p): return np.array(p, float)
def pkw(sp, stufe=0):
    k = Karosse(sp, 3 if stufe == 0 else 2); h = k.h; b = Bau(); fein = stufe == 0; g = sp.get; L = h.V[:, 2].max(); TF = lambda t: t if fein else 0.
    vis = lambda V, N: N[:, 0] > .12; k.radlauf(g('kotfl', .013), g('kotfl_b', .055))
    for s in g('sicken', []): k.sicke(**{**s, 'weich': s.get('weich', .008) * .5, 'neig': s['neig'] * 1.35, 'unter': s.get('unter', 0.) * 1.5}) if stufe < 2 else None          # klare Kante wie gepresstes Blech, nicht weich wie Seife
    if fein:
        for s in g('haubensicken', []): k.haubensicke(**s)
    if g('form'): sp['form'](k)
    # Scheibenlage merken (Mittelprofil)
    zc, zo = sp['scheibe']; ms = k.ms; k.y_scheibe = lambda x: float(np.interp(zc, ms[:, 0], ms[:, 1])) - .10 * (x / .6) ** 2 * .35
    # ---- Schraege Projektionen fuer Front- und Heckscheibe
    a = np.array([zo - zc, np.interp(zo, ms[:, 0], ms[:, 1]) - np.interp(zc, ms[:, 0], ms[:, 1])]); a /= np.linalg.norm(a); PW = np.array([[1, 0], [0, a[1]], [0, a[0]]]); cs = k.cs
    def scheibe_poly(z0, z1, rand, PR, o0=0., o1=0., krumm=0., r=.05, untenbreit=0.):
        c = cs[(cs[:, 0] > z0 - .4) & (cs[:, 0] < z1 + .4)]; ps = []; zz = np.linspace(z0, z1, 14)
        for z in zz: i = np.argmin(abs(c[:, 0] - z)); q = np.array([np.interp(z, c[:, 0], c[:, 2]), np.interp(z, c[:, 0], c[:, 1]), z]); ps.append(np.array([q[0] - rand, 0]) + [0, (q @ PR)[1]])
        ps = np.array(ps); ym = lambda z: (np.array([0, np.interp(z, ms[:, 0], ms[:, 1]), z]) @ PR)[1]; u = ym(z0) + o0; o = ym(z1) + o1; q = ps[np.argsort(ps[:, 1])]; X = np.concatenate([[q[0]], q, [q[-1]]]); R = [(np.interp(v, q[:, 1], q[:, 0]), v) for v in np.linspace(u, o, 12)]; xm = max(p[0] for p in R); f = lambda x: krumm * (x / xm) ** 2
        unten_ = [(x, u - f(x)) for x in np.linspace(-R[0][0], R[0][0], 13)]; oben_ = [(x, o - f(x) * .8) for x in np.linspace(R[-1][0], -R[-1][0], 13)]; P = sg.Polygon(unten_ + R[1:-1] + oben_ + [(-x, y) for x, y in R[1:-1][::-1]]).buffer(0); return rund(P, r)
    WS = scheibe_poly(zc, zo, g('a_saeule', .035), PW, .0, -.01, g('ws_krumm', .05)); mw = lambda V, N: (V[:, 2] < zo + .15) & (V[:, 2] > zc - .30) & (N @ np.array([0, a[0], -a[1]]) > .35)
    SW, GL = MAT['schwarz'], (GLAS if fein else MAT['dunkelglas'])
    # Scheiben liegen buendig in der Haut: Die 3-mm-Stufen am Rand flimmerten als gestrichelte Linie. Den Spalt zum Blech zeichnet die Naht.
    h.feld(WS, PW, mw, SW, 0.)
    h.feld(WS.buffer(-.028).intersection(sg.box(-2, -9, 2, 9)), PW, mw, GL, 0., 1)
    # ---- Seitenfenster
    F = sp['fenster']; ms_ = lambda V, N: (V[:, 0] > .2) & (N[:, 0] > .3); DLO = k.band(g('leiste', .012), F.get('oben', .05), F['z0'], F['z1'])
    if 'form' in F: DLO = DLO.intersection(sg.Polygon(F['form']))
    DLO = rund(DLO, F.get('r', .035)); h.feld(DLO, PR_S, ms_, F.get('rahmen', SW), 0.)
    if g('chrom') and stufe < 2: ch = DLO.difference(DLO.buffer(-.014)); ch = ch if g('chrom') == 'rund' else ch.intersection(k.band(-.2, 0, 0, 9).difference(k.band(g('leiste', .012) + .05, 0, 0, 9))); h.feld(ch, PR_S, ms_, MAT['chrom'], 0.)
    gl = DLO.buffer(-F.get('rand', .020)); pf = [sg.LineString([(z - .5 * n_, .5), (z + .5 * n_, 1.8)]).buffer(w / 2, cap_style=2) for z, w, n_ in F['pfosten']]
    for i, q in enumerate(getattr(gl.difference(so.unary_union(pf)), 'geoms', [gl.difference(so.unary_union(pf))]) if pf else [gl]):
        if q.area > .004: h.feld(rund(q, .018), PR_S, ms_, GL, 0., 2 + i)
    # ---- Heckscheibe
    H = sp['heckscheibe'] or dict(z=(L - .3, L - .31), form=[(.1, 99), (.2, 99.1), (.1, 99.2)], r=.01); zu, zo2 = H['z']; ah = np.array([np.interp(zu, ms[:, 0], ms[:, 1]) - np.interp(zo2, ms[:, 0], ms[:, 1]), zo2 - zu]); ah /= np.linalg.norm(ah); PH = np.array([[1, 0], [0, -ah[0]], [0, -ah[1]]]) if H.get('flach') else PR_V; mh = lambda V, N: (V[:, 2] > zo2 - .12) & ((N[:, 2] > .12) if not H.get('flach') else (N[:, 1] > .2)) & (V[:, 1] > .5)
    HS = rund(sg.Polygon([(s_ * x, y) for s_, q in ((1, H['form']), (-1, H['form'][::-1])) for x, y in q]).buffer(0), H.get('r', .04)); h.feld(HS, PR_V, mh, SW, 0.); h.feld(HS.buffer(-.028), PR_V, mh, GL, 0., 8)
    # ---- Kunststoff: Schweller, Schuerzen, Radlauf
    for q in g('flaechen', []):
        if q.get('bis', 2) < stufe: continue
        pr = q['pr']; po = q['poly'](k) if callable(q['poly']) else q['poly']; ma = q.get('maske', lambda V, N: np.ones(len(V), bool)); h.feld(po, pr, ma, MAT[q['mat']], TF(q.get('tief', 0.)), q.get('gruppe', 0), nur=[MAT[x] for x in q['nur']] if 'nur' in q else None)
    # ---- Leuchten
    raus = []
    for q in sp['leuchten']:
        PR = q['pr']; po = k.poly(q['punkte'], PR, q.get('r', .02)) if 'punkte' in q else q['poly']; ma = q.get('maske', (lambda V, N: (N[:, 2] < .35) & (V[:, 2] < 1.2) & (V[:, 0] > 0)) if PR is not PR_H else (lambda V, N: (N[:, 2] > -.35) & (V[:, 2] > L - 1.0) & (V[:, 1] > .4))); q['_p'] = po
        if not fein:
            h.feld(po, PR, ma, MAT['gehaeuse' if not q.get('rot') else 'rueck'])
            for t in q.get('streifen', []):
                if stufe < 2 or t[1] in ('brems', 'tfl'): h.feld(t[0](po), PR, ma, MAT[t[1]], 0., 0, nur=[MAT['gehaeuse'], MAT['rueck']])
            continue
        h.naht(po.buffer(.0016).exterior, PR, ma, .0045); m = h.feld(po, PR, ma, 90); s = h.kopie(); s.weg(~m); h.weg(m); s.N = normals(s.V, s.F, len(s.V)); s.N[s.V[:, 0] < 1e-5, 0] = 0; us = np.unique(s.F); t_ = q.get('tief', .055)
        gl_ = s.kopie(); gl_.M[:] = KLAR if not q.get('rot') else ROTGLAS; raus.append((gl_, {})); inn = s.kopie(); ce = s.V[us].mean(0); d = np.array(q.get('zug', (0, 0, 1.))); W = ce - d * 0 + (inn.V - ce) * np.array([.90, .86, .94]) + d * t_; E, FE = s.kanten(); cnt = np.bincount(FE.reshape(-1), minlength=len(E)); rd = E[cnt == 1]; inn.V = W; inn.M[:] = MAT[q.get('innen', 'gehaeuse')]; inn.normale(); inn.N = np.where((inn.N * (0, 0, -1)).sum(1, keepdims=True) * 0 == 0, inn.N, inn.N)
        for t in q.get('streifen', []):
            ab = lambda U: np.stack([(U[:, 0] - ce @ PR[:, 0]) * .92 + (ce + d * t_) @ PR[:, 0], (U[:, 1] - ce[1]) * .86 + (ce + d * t_)[1]], 1)
            inn.feld(shapely.affinity.translate(shapely.affinity.scale(t[0](po), 1, 1), 0, 0) if 0 else shapely.transform(t[0](po), ab), PR, lambda V, N: np.ones(len(V), bool), MAT[t[1]], -t[2])
        raus.append((inn, {'wand': {MAT['gehaeuse']: MAT['gehaeuse'], MAT['rueck']: MAT['rueck'], MAT['schwarz']: MAT['schwarz']}}))
        Pw = np.concatenate([s.V[rd[:, 0]] - s.N[rd[:, 0]] * .002, s.V[rd[:, 1]] - s.N[rd[:, 1]] * .002, W[rd[:, 1]], W[rd[:, 0]]]); n = len(rd); i = np.arange(n); cm = s.V[us].mean(0)
        for s_ in (1, -1):
            P = Pw * [s_, 1, 1]; FF = []
            q0 = np.cross(P[i + n] - P[i], P[i + 2 * n] - P[i]); um = (q0 * (cm * [s_, 1, 1] - P[i])).sum(1) < 0; A_ = np.stack([i, i + n, i + 2 * n], 1); B_ = np.stack([i, i + 2 * n, i + 3 * n], 1); A_[um] = A_[um][:, ::-1]; B_[um] = B_[um][:, ::-1]; b.netz(P, np.concatenate([A_, B_]), MAT[q.get('wand', 'schwarz')], glatt=50)
        for (u, v_, r, kw) in q.get('linsen', []):
            x0, y0, x1, y1 = po.bounds; p2 = np.array([x0 + (x1 - x0) * u, y0 + (y1 - y0) * v_]); j = np.argmin(((s.V[us] @ PR - p2) ** 2).sum(1)); p = s.V[us][j] + d * t_ * .55 + (ce - s.V[us][j]) * .06
            for s_ in (1, -1): linse(b, p * [s_, 1, 1], r, **{**kw, 'richt': (0, 0, -d[2])})
    # ---- Grills und Einlaesse: Lamellen
    for q in sp.get('gitter', []):
        po = q['poly'](k) if callable(q['poly']) else q['poly']; ma = q.get('maske', lambda V, N: N[:, 2] < -.1)
        if stufe == 2: h.feld(po, PR_V, ma, MAT['schwarz']); continue
        if fein and q.get('rahmen', 1): h.feld(po.buffer(q.get('rand', .010)), PR_V, ma, MAT[q.get('rmat', 'schwarz')], q.get('rtief', -.002))
        m = h.feld(po, PR_V, ma, MAT['unten'], TF(q.get('tief', .035)), 20)
        if fein:
            s = h.kopie(); s.weg(~m); s.T[:] = 0; s.M[:] = MAT['unten']; t = q.get('teilung', .022); y0 = po.bounds[1]; di = q.get('dicke', .42)
            y1 = po.bounds[3]; nl = q.get('laengs', 0); ys = []
            for i in range(int((y1 - y0) / t) + 2): ys += [y0 + (i + .5 - di / 2) * t, y0 + (i + .5 + di / 2) * t]
            for y in ys: s.schnitt(lambda V, N: V[:, 1] - y, .12)
            if nl:
                for i in range(int(po.bounds[2] / nl) + 1): s.schnitt(lambda V, N: V[:, 0] - (i + .5) * nl + .004, .12); s.schnitt(lambda V, N: V[:, 0] - (i + .5) * nl - .004, .12)
            c, _ = s.mitten(); fr = (c[:, 1] - y0) / t % 1; w_ = np.abs(fr - .5) < di / 2
            if nl: w_ |= np.abs(c[:, 0] / nl % 1 - .5) * nl < .004
            s.M[w_] = MAT[q.get('mat', 'schwarz')]; s.T[w_] = .008
            s.weg(s.M == MAT['unten']); raus.append((s, {}))
            E, FE = s.kanten(); cnt = np.bincount(FE.reshape(-1), minlength=len(E)); fl = np.zeros(len(E), int); fl[FE.reshape(-1)] = np.repeat(np.arange(len(s.F)), 3); rd = np.nonzero(cnt == 1)[0]; e_ = E[rd]; c_ = s.V[s.F[fl[rd]]].mean(1); a_, b2 = s.V[e_[:, 0]] - s.N[e_[:, 0]] * .008, s.V[e_[:, 1]] - s.N[e_[:, 1]] * .008; P = np.concatenate([a_, b2, b2 + [0, 0, .016], a_ + [0, 0, .016]]); n = len(rd); i = np.arange(n); nn = np.cross(P[i + n] - P[i], P[i + 2 * n] - P[i]); um = (nn * ((a_ + b2) / 2 - c_)).sum(1) < 0; A_ = np.stack([i, i + n, i + 2 * n], 1); B_ = np.stack([i, i + 2 * n, i + 3 * n], 1); A_[um] = A_[um][:, ::-1]; B_[um] = B_[um][:, ::-1]
            for s_ in (1, -1): b.netz(P * [s_, 1, 1], np.concatenate([A_, B_]) if s_ > 0 else np.concatenate([A_, B_])[:, ::-1], MAT[q.get('mat', 'schwarz')], glatt=50)
    k.raeder_weg()
    # ---- Fugen
    if fein:
        for q, pr, ma in ((WS, PW, mw), (DLO, PR_S, ms_), (HS, PR_V, mh)): [h.naht(x.exterior, pr, ma, .0046) for x in getattr(q, 'geoms', [q])]
        for q in sp['fugen'](k, DLO, WS, PW, mw): h.naht(q[0], q[1], q[2], q[3] if len(q) > 3 else .0052)
    # ---- Radhaeuser, Innenraum
    if stufe < 2: k.radhaus(b, g('radtief', .30), 18 if fein else 8, MAT[g('kante', 'lack')])
    if fein and g('links'): h.nahtwert()
    rechts = h; links = None
    if g('rechts'): rechts = h.kopie(); sp['rechts'](k, rechts, fein)
    if g('links'): q = h.kopie(); sp['links'](k, q, fein); fein and q.nahtwert(); links = q.spiegeln()
    if fein and g('tank'):
        z, y, r = g('tank'); po = rund(sg.box(z - r, y - r * .9, z + r, y + r * .9), r * .45); (rechts := rechts.kopie()).naht(po.exterior, PR_S, vis, .0042)
    if fein: rechts.nahtwert(); h.nahtwert()
    links = h.spiegeln() if links is None else links
    wd = {'wand': {GLAS: MAT['gummi'], MAT['schwarz']: MAT['schwarz'], MAT['unten']: MAT['schwarz'], MAT['chrom']: MAT['chrom']}}; netze = [(rechts, wd, 1), (links, wd, 1)] + [(s, w, 2) for s, w in raus]
    for s, w, n in netze:
        for q in ((s, s.spiegeln()) if n == 2 else (s,)):
            if n == 1:
                for i_, (P, N, F_, M, K_) in enumerate(q.netz(**w)): b.netz(P, F_, M, N, None if i_ else q.uv, K_)
            else:
                e = Bau(); [e.netz(P, F_, M, N, None, K_) for P, N, F_, M, K_ in q.netz(**w)]; e = e.fertig(); u = np.isin(e[3], [GLAS, KLAR, ROTGLAS]).any(); b.dazu(einzeln(weniger(*e, fehler=.0012 if u else .0022, nw=.003)))
    if stufe < 2 and not g('ohne_innen'):
        z0, z1 = F['z0'] + .05, L - .10; v = h.V[h.F].mean(1); m = (v[:, 1] > g('innen_ab', .52)) & (v[:, 2] > zc + .02) & (v[:, 2] < z1) & ~np.isin(h.M, [GLAS, MAT['dunkelglas']])
        if fein: s = h.kopie(); s.weg(~m); P = s.V - s.N * .032; q = Bau(); [q.netz(P * [s_, 1, 1], s.F[:, ::-1] if s_ > 0 else s.F, MAT['innen'], -s.N * [s_, 1, 1]) for s_ in (1, -1)]; b.dazu(einzeln(weniger(*q.fertig(), fehler=.012, nw=.0)))
    if fein and callable(g('innen')): sp['innen'](b, k)
    elif fein and not g('ohne_innen'):
        I = sp['innen']; y = I.get('y', .30); x = I.get('x', .36); b.kasten((-.56, .24, zc + .10), (.56, .27, L - .55), 9); sitz(b, x, I['vorn'], y, .50, I.get('lehne', .56)); sitz(b, -x, I['vorn'], y, .50, I.get('lehne', .56))
        if 'hinten' in I: b.kasten((-.64, y + .02, I['hinten'] - .46), (.64, y + .18, I['hinten'] + .04), 8, .05); [sitz(b, u, I['hinten'], y + .02, .42, I.get('lehne', .56) - .02) for u in (-.43, 0, .43)]
        cockpit(b, I.get('breit', .70), I.get('brett', .90), zc + I.get('brett_z', .02), I.get('brett_t', .50)); lenkrad(b, -x, I.get('brett', .90) + .0, zc + I.get('brett_z', .02) + I.get('brett_t', .5) + .13)
    if stufe == 1 and not g('ohne_innen'): pass
    # ---- Anbauteile
    if stufe < 2: sp['anbau'](b, k, stufe)
    if stufe < 2:
        p, n = k.pkt('v', 0, sp['kz_v']); kennzeichen(b, p + [0, 0, -.016 - g('kz_v_vor', 0.)], (0, .05, -1), traeger=fein); 
        if sp['kz_h']: p, n = k.pkt('h', *(sp['kz_h'] if isinstance(sp['kz_h'], tuple) else (0, sp['kz_h']))); p[2] += g('kz_h_tief', .012); kennzeichen(b, p, (0, .12, 1), False, traeger=fein)
    k.poly_ws = WS; return k, b
def einzeln(q): b = Bau(); P, N, F, M, U, K = q; b.netz(P, F, M, N, U, K); return b
