extends RefCounted
## NACHARBEIT am gebackenen Spurnetz, einmal beim Laden (verkehr.gd ruft richten() auf):
##   - Spitze Ecken in der Fahrlinie zu Boegen runden (rund)
##   - Kreisverkehre erkennen (ringe, ring_ein); wer im Kreisel faehrt, hat immer Vorfahrt
##   - Fahrlinien von Hauswaenden wegruecken; wo dann nur noch ein Wagen durchpasst, entsteht eine Engstelle (zone)
##   - Gabelungen: wie weit zwei Abzweige derselben Spur noch ineinander liegen (gabel)
const Netz := preload("res://scripts/life/netz.gd")
const LUFT := 1.55                          ## Mitte der Fahrlinie bis zur Wand: halber Wagen mit Spiegel und Handbreit

class Ring:
	var mitte := Vector2.ZERO; var umfang := 0.0; var plaetze := 3
	var teile := PackedInt32Array()          ## Ringspuren und Verbindungen dazwischen
	var ein := PackedInt32Array()            ## Verbindungen hinein

var ringe: Array[Ring] = []
var ring_ein := PackedInt32Array()          ## Teil -> Ringnummer, wenn die Verbindung in einen Kreisel hineinfuehrt, sonst -1
var ring_von := PackedInt32Array()          ## Teil -> Ringnummer, wenn das Teil zum Ring gehoert, sonst -1
var gabel: Array[PackedFloat32Array] = []   ## Verbindung -> [andere, Meter bis sie frei auseinander sind, ...]
var hin: Array[PackedInt32Array] = []       ## Spur -> Verbindungen, die in sie hineinfuehren
var bus := PackedInt32Array()               ## Rundkurs der Buslinie (Spur, Verbindung, ...)
var zone: Array = []                        ## Spur -> Engstellen [von, bis, Gegenspur, von, bis]: nur ein Wagen passt durch
var versetzt := 0
var eng := PackedInt32Array()
var gesperrt := PackedInt32Array()          ## Spuren ohne Verkehr, weil ein Haus im Weg steht

func richten(n: Netz) -> void:
	var z := n.teile.size(); ring_ein.resize(z); ring_ein.fill(-1); ring_von.resize(z); ring_von.fill(-1); gabel.resize(z); hin.resize(z); zone.resize(z)
	for i in z: zone[i] = []
	for i in range(n.spuren, z): hin[n.nach[i]].append(i)
	_knicke(n); _waende(n); _ringe(n); _gabeln(n); _buslinie(n); _schwenk(n); _schleifen(n)

## Gegenspur zu einer Spur (-1 = keine, z. B. Einbahnstrasse). Wird beim ersten Fragen gesucht und gemerkt.
var _gegen := {}
func gegen(n: Netz, t: int) -> int:
	if _gegen.has(t): return _gegen[t]
	var m := n._n[t] / 2; var p := n.flach(t, m); var r := n.richtung(t, m / n._st[t]); var u := n.umkreis(p, 9.0); var best := -1; var bd := 90.0
	for i in range(0, u.size(), 2):
		var b := u[i]; var d := n.flach(b, u[i + 1]).distance_squared_to(p)
		if b != t and d < bd and n.richtung(b, u[i + 1] / n._st[b]).dot(r) < -.85 and absf(n.l[b] - n.l[t]) < 22.0 and n.flach(b, 0).distance_to(n.flach(t, n._n[t] - 1)) < 24.0: bd = d; best = b
	_gegen[t] = best; return best

## Wer mit einem langen Wagen abbiegt, ueberstreicht die Einmuendung daneben. ich_lang: Verbindungen, die dann frei sein muessen. Sonst: Verbindungen, auf denen kein langer Wagen abbiegen darf, waehrend ich losfahre
var _neben := [{}, {}]
func gegenueber(n: Netz, c: int, ich_lang: bool) -> PackedInt32Array:
	var m: Dictionary = _neben[0 if ich_lang else 1]
	if m.has(c): return m[c]
	var b := PackedInt32Array()
	if ring_ein[c] < 0 and ring_von[c] < 0:
		var g := gegen(n, n.nach[c] if ich_lang else n.von[c])
		if g >= 0:
			if ich_lang and absf(n.winkel[c]) > 28.0: for o in n.nx[g]: if n.nach[o] != n.nach[c]: b.append(o)
			if not ich_lang: for o in hin[g]: if absf(n.winkel[o]) > 28.0 and n.von[o] != n.von[c]: b.append(o)
		# beim scharfen Abbiegen schwenkt das Heck auf die Gegenspur der eigenen Strasse
		if ich_lang and absf(n.winkel[c]) > 70.0:
			var e := gegen(n, n.von[c]); if e >= 0: for o in hin[e]: if not b.has(o) and n.von[o] != n.von[c]: b.append(o)
		elif not ich_lang:
			var e := gegen(n, n.nach[c]); if e >= 0: for o in n.nx[e]: if absf(n.winkel[o]) > 70.0 and not b.has(o) and n.nach[o] != n.nach[c]: b.append(o)
	# Bahnen dicht daneben, die in der Karte nicht als Konflikt stehen (zwei Einmuendungen kurz hintereinander)
	if not ich_lang or absf(n.winkel[c]) > 50.0:
		var mitte := n.flach(c, n._n[c] / 2)
		for o in range(n.spuren, n.teile.size()):
			if o == c or b.has(o) or n.von[o] == n.von[c] or n.nach[o] == n.nach[c] or not ich_lang and absf(n.winkel[o]) <= 50.0: continue
			if n.flach(o, n._n[o] / 2).distance_squared_to(mitte) > 484.0 or n.kf[c].any(func(f): return int(f[0]) == o): continue
			if _dicht(n, c if ich_lang else o, o if ich_lang else c): b.append(o)
	m[c] = b; return b
func _dicht(n: Netz, langer: int, o: int) -> bool:
	var wege: Array = []
	for t: int in [langer, o]:
		var w := PackedVector2Array(); var z := n.nach[t]; var a := n.von[t]
		for k in range(maxi(0, n._n[a] - 1 - int((7.0 if t == langer else 2.0) * n._st[a])), n._n[a], 2): w.append(n.flach(a, k))      # das Heck haengt noch davor
		for k in range(0, n._n[t], 2): w.append(n.flach(t, k)); if t == langer: w.append(n.flach(t, k) + n.richtung(t, k / n._st[t]) * 5.2)      # und die Nase ragt ueber den Bogen hinaus
		for k in range(0, mini(n._n[z], int(5.0 * n._st[z])), 2): w.append(n.flach(z, k))
		wege.append(w)
	for p: Vector2 in wege[0]: for q: Vector2 in wege[1]: if p.distance_squared_to(q) < 14.5: return true
	return false
## Liegt eine zweite Spur in derselben Richtung daneben?
var _neb := {}
func nachbar(n: Netz, t: int) -> bool:
	if _neb.has(t): return _neb[t]
	var ja := false
	for a: int in [n._n[t] / 4, n._n[t] * 3 / 4]:
		var p := n.flach(t, a); var r := n.richtung(t, a / n._st[t]); var u := n.umkreis(p, 5.0)
		for i in range(0, u.size(), 2):
			if u[i] == t: continue
			for m in range(maxi(0, u[i + 1] - 4), mini(n._n[u[i]], u[i + 1] + 5)): if n.flach(u[i], m).distance_squared_to(p) < 25.0 and n.richtung(u[i], m / n._st[u[i]]).dot(r) > .8: ja = true; break
	_neb[t] = ja; return ja
func eng_kurvig(t: int) -> bool: return _scharf.has(t) and (_scharf[t] as PackedByteArray).count(1) > 3

# ================================================================ Kreisverkehr
func _ringe(n: Netz) -> void:
	for s in n.spuren:
		if not n.teile[s].j or ring_von[s] >= 0: continue
		var r := Ring.new(); var nr := ringe.size(); ringe.append(r); var offen := [s]; ring_von[s] = nr; var zahl := 0
		while not offen.is_empty():
			var t: int = offen.pop_back(); r.teile.append(t); r.umfang += n.l[t]; r.mitte += n.flach(t, n._n[t] / 2); zahl += 1
			for c in n.nx[t]:
				if not n.teile[n.nach[c]].j: continue
				ring_von[c] = nr; r.teile.append(c); r.umfang += n.l[c]
				if ring_von[n.nach[c]] < 0: ring_von[n.nach[c]] = nr; offen.append(n.nach[c])
			for c in hin[t]: if n.teile[n.von[c]].j and ring_von[n.von[c]] < 0: ring_von[n.von[c]] = nr; offen.append(n.von[c])
		r.mitte /= zahl; r.plaetze = clampi(int(r.umfang / 13.0), 2, 7)
		for t in r.teile: if t < n.spuren: for c in hin[t]: if ring_von[c] < 0: ring_ein[c] = nr; r.ein.append(c)
	# Vorfahrt: Ring vor Einfahrt, auch wo die Karte das Schild der falschen Spur zugeordnet hat
	for r in ringe:
		for c in r.ein:
			var neu := false
			for f: PackedFloat32Array in n.kf[c]:
				if ring_von[n.von[int(f[0])]] < 0 or f[5] == 1.0: continue
				f[5] = 1.0; neu = true
				for g: PackedFloat32Array in n.kf[int(f[0])]: if int(g[0]) == c: g[5] = 2.0
			if neu: n.zurueck[c] = maxf(n.zurueck[c], _haltelinie(n, c))

## Wartende duerfen nicht in die Fahrlinie der Vorfahrtberechtigten ragen (gleiche Regel wie tools/bake_life.py)
func _haltelinie(n: Netz, c: int) -> float:
	var a := n.von[c]; var ri := n.richtung(a, n.l[a]); var hl := 0.0
	for f: PackedFloat32Array in n.kf[c]:
		if f[5] != 1.0: continue
		var o := int(f[0]); var s := 0.0
		while s < minf(16.0, n.l[a] - 4.0):
			var p := n.flach(a, int((n.l[a] - s) * n._st[a])); var nah := false
			for t: int in [n.von[o], o, n.nach[o]]: for k in n._n[t]: if n.flach(t, k).distance_squared_to(p) < 6.8 and n.richtung(t, k / n._st[t]).dot(ri) > -.86: nah = true; break
			if not nah: break
			s += 1.0
		hl = maxf(hl, s)
	return hl

# ================================================================ Buslinie
## Die gebackene Linie nahm auch 4-m-Gassen. Hier: dieselben Haltestellen in derselben Reihenfolge, aber nur Strassen und Kurven, durch die ein 12-m-Bus passt.
## Kommt ein 12 m langer Wagen um diese Ecke, ohne eine Hauswand zu streifen? (gemerkt)
var _passt := {}
func bus_passt(n: Netz, c: int) -> bool:
	if not _passt.has(c): _passt[c] = _bus_passt(n, c)
	return _passt[c]
func _bus_passt(n: Netz, c: int) -> bool:
	var a := n.von[c]; var b := n.nach[c]; var weg := PackedVector2Array(); var scharf_ := absf(n.winkel[c]) >= 50.0; var i0 := maxi(0, n._n[a] - 1 - int(12.0 * n._st[a]))
	for k in range(i0, n._n[a]): weg.append(n.flach(a, k))
	for k in n._n[c]: weg.append(n.flach(c, k))
	for k in mini(n._n[b], int(14.0 * n._st[b])): weg.append(n.flach(b, k))
	if not range(0, weg.size(), 3).any(func(k): return haus_nah(weg[k])): return true
	# die Achsen folgen dem Weg; der Kasten schneidet dazwischen die Ecke ab, Nase und Heck schwenken aus
	for k in range(0, weg.size()):
		var h := weg[maxi(0, k - 3)]; var v := weg[mini(weg.size() - 1, k + 3)]; var r := (v - h).normalized(); var re := Vector2(-r.y, r.x); var m := (h + v) * .5
		for u: float in [-6.3, -4.4, -2.2, 0.0, 2.2, 4.2, 5.6]:
			var p := m + r * u
			if haus_nah(p) and (_drin(p) or minf(wand_rechts(p, re), wand_rechts(p, -re)) < (1.6 if scharf_ else 1.45)): return false
	return true
## LANGE WAGEN: Kommt Bus, Sattelzug oder Traktor mit Anhaenger ueber dieses Teil (Verbindung samt Anlauf und Auslauf, oder ganze Spur), ohne Hauswand, Schilderrohr, Laterne oder Zaun zu streifen?
## Rechnet die Fahrt alle 80 cm nach: beide Achsen auf der Fahrlinie, der Auflieger zieht nach innen, vor dem Abbiegen holt er aus wie in verkehr.gd (w.weich). Gemerkt je Teil und Art, eine Pruefung dauert unter 1 ms.
## Bis 0.2.2 fuhr der Sattelzug bei (34,1128) durch eine Hausecke und der Bus an drei Stellen durch Schilderrohre.
const Kram := preload("res://scripts/life/police_kram.gd")
const Kat := preload("res://scripts/life/auto_katalog.gd")
const LANG_LUFT := -.06                     ## so viel Platz bleibt mindestens neben dem Blech. Knapp unter null: 6 cm an einer Leitplanke sieht keiner, und sonst waere die gerade Moensheimer Strasse fuer Lkw zu
var _lang := {"bus": {}, "zugmaschine": {}, "traktor": {}}
func lang_frei(n: Netz, t: int, art: String) -> bool:
	var m: Dictionary = _lang[art]
	if not m.has(t): m[t] = lang_wo(n, t, art) == Vector2.INF
	return m[t]
## Erste Stelle, an der es klemmt (INF = frei)
func lang_wo(n: Netz, t: int, art: String, luft := LANG_LUFT) -> Vector2:
	var i := Kat.info(art); if i.is_empty(): return Vector2.INF
	var rs := (float(i.achsen[-1]) - float(i.achsen[0])) * .5; var hb := float(i.B) * .5 + luft; var x: Dictionary = {} if art == "bus" else Kat.info("auflieger" if art == "zugmaschine" else "anhaenger")
	var ko := float(i.get("sattel", i.get("haken", 2.0))); var ac := 0.0; if not x.is_empty(): ac = (float(x.achsen[0]) + float(x.achsen[-1])) * .5
	var verb := t >= n.spuren; var weg := PackedVector2Array(); var lauf := PackedFloat32Array(); var vor := 26.0 if ac > 0.0 else 14.0; var i0 := 0.0; var i1 := 0.0      # weg = Fahrlinie als Punkte, lauf = Meter dazu
	for y: int in ([n.von[t], t, n.nach[t]] if verb else [t]):
		var a := 0; var b := n._n[y] - 1
		if verb and y == n.von[t]: a = maxi(0, b - int(vor * n._st[y]))
		if verb and y == n.nach[t] and y != n.von[t]: b = mini(b, int((ko + ac + 9.0) * n._st[y]))
		if y == t: i0 = lauf[-1] if lauf.size() else 0.0
		for k in range(a, b + 1):
			var p := n.flach(y, k); if weg.size() and p.distance_squared_to(weg[-1]) < .0025: continue
			lauf.append(lauf[-1] + p.distance_to(weg[-1]) if weg.size() else 0.0); weg.append(p)
		if y == t: i1 = lauf[-1]
	if weg.size() < 4 or lauf[-1] < rs * 2.0 + 2.0: return Vector2.INF
	var wi := n.winkel[t] if verb else 0.0; var aus := -signf(wi) * clampf(absf(wi) / 85.0, .5, 1.1) if verb and absf(wi) > 50.0 and not nachbar(n, n.von[t]) and not nachbar(n, n.nach[t]) else 0.0
	var bis := i0 + (i1 - i0) * .5 if wi < 0.0 else i1 + 3.0; var kv := 0; var kh := 0; var q := Vector2.ZERO; var s := rs; var ende := lauf[-1] - rs
	while s < ende:
		while kv < lauf.size() - 2 and lauf[kv + 1] < s + rs: kv += 1
		while kh < lauf.size() - 2 and lauf[kh + 1] < s - rs: kh += 1
		var v := weg[kv].lerp(weg[kv + 1], (s + rs - lauf[kv]) / maxf(lauf[kv + 1] - lauf[kv], .01)); var h := weg[kh].lerp(weg[kh + 1], (s - rs - lauf[kh]) / maxf(lauf[kh + 1] - lauf[kh], .01))
		var ri := (v - h).normalized(); var m := (v + h) * .5 + Vector2(-ri.y, ri.x) * aus * minf(smoothstep(i0 - 12.0, i0 - 3.0, s), 1.0 - smoothstep(bis, bis + 8.0, s))
		if not _blech_frei(m + ri * (float(i.bug) - float(i.heck)) * .5, ri, (float(i.bug) + float(i.heck)) * .5, hb): return m
		if ac > 0.0:
			var ku := m - ri * ko; if q == Vector2.ZERO: q = ku - ri * ac
			var xr := (ku - q).normalized(); q = ku - xr * ac; var lv := ku + xr * (float(x.bug) - .3); var lh := ku - xr * float(x.heck)
			if s > minf(ac * .6, i0) and not _blech_frei((lv + lh) * .5, xr, lv.distance_to(lh) * .5, float(x.B) * .5 + luft): return (lv + lh) * .5
		s += .8
	return Vector2.INF
func _blech_frei(m: Vector2, h: Vector2, l: float, b: float) -> bool:
	var re := Vector2(-h.y, h.x); var u := -l
	while u <= l:
		var p := m + h * u
		if haus_nah(p):
			var wb := wand_beide(p, re); if wb.x < b or wb.y < b or _drin(p): return false
		u += l * .2
	return Kram._von == null or not Kram.blech(m, h, l, b)
func _buslinie(n: Netz) -> void:
	for x in n.bus.get("linie", []): bus.append(int(x))
	var da := {}; for h: Array in n.bus.get("halte", []): da[int(h[0])] = true
	var folge: Array[int] = []
	for x in bus: if da.has(x) and (folge.is_empty() or folge[-1] != x): folge.append(x)
	while folge.size() > 1 and folge[-1] == folge[0]: folge.pop_back()
	if folge.size() < 3: return
	var a := AStar2D.new()          # 4,95 m gilt bei Gegenverkehr. Die beiden Richtungsfahrbahnen neben der Mittelinsel (Kreisel Nord, 4,2 m, je eine Richtung) reichen dem Bus auch
	for t in n.spuren: if (float(n.teile[t].w) >= 4.95 or (str(n.teile[t].k) == "secondary" and float(n.teile[t].w) >= 4.0)) and not n._autobahn(t) and str(n.teile[t].k) != "service": a.add_point(t, n.flach(t, n._n[t] / 2), 1.0 if lang_frei(n, t, "bus") else 60.0)          # Rohr in der Strasse: nur, wenn es gar nicht anders geht
	for c in range(n.spuren, n.teile.size()): if absf(n.winkel[c]) <= 112.0 and a.has_point(n.von[c]) and a.has_point(n.nach[c]) and n.von[c] != n.nach[c] and bus_passt(n, c) and lang_frei(n, c, "bus"): a.connect_points(n.von[c], n.nach[c], false)
	var o := PackedInt32Array(); var weg := func(x: int, y: int) -> PackedInt64Array: return a.get_id_path(x, y) if a.has_point(x) and a.has_point(y) else PackedInt64Array()
	var i := 0; var start := folge[0]; var akt := start
	while i < folge.size():
		i += 1; var w: PackedInt64Array = weg.call(akt, folge[i] if i < folge.size() else start)
		if w.size() < 2: continue                                                            # Haltestelle fuer den Bus nicht erreichbar: auslassen
		for k in w.size() - 1:
			o.append(w[k])
			for c in n.nx[w[k]]: if n.nach[c] == w[k + 1]: o.append(c); break
		akt = int(w[-1])
	if akt == start and o.size() > 40: bus = o

## Schleifenstrasse (Anfang und Ende an derselben Kreuzung): wer hineinfaehrt und wer herauskommt, kreuzen sich. Das fehlt in der Karte.
func _schleifen(n: Netz) -> void:
	for t in n.spuren:
		if not n.gut[t] or n.l[t] < 20.0 or n.flach(t, 0).distance_to(n.flach(t, n._n[t] - 1)) > 14.0: continue
		for c in hin[t]: for o in n.nx[t]:
			if c == o or n.kf[c].any(func(f): return int(f[0]) == o): continue
			var a0 := 1e9; var a1 := -1.0; var b0 := 1e9; var b1 := -1.0
			for k in n._n[c]: for m in n._n[o]:
				if n.flach(c, k).distance_squared_to(n.flach(o, m)) < 4.4: a0 = minf(a0, k / n._st[c]); a1 = maxf(a1, k / n._st[c]); b0 = minf(b0, m / n._st[o]); b1 = maxf(b1, m / n._st[o])
			if a1 >= 0.0: n.kf[c].append(PackedFloat32Array([o, a0, a1, b0, b1, 2.0])); n.kf[o].append(PackedFloat32Array([c, b0, b1, a0, a1, 1.0]))

## Wo ein Bus oder Sattelzug abbiegt, halten die Wartenden weiter hinten, damit er herumkommt
func _schwenk(n: Netz) -> void:
	var da := {}
	for c in bus: if c >= n.spuren: da[c] = 10.2
	for c in range(n.spuren, n.teile.size()): if not da.has(c) and int(n.teile[n.von[c]].rang) >= 2 and int(n.teile[n.nach[c]].rang) >= 2: da[c] = 9.0 if n.winkel[c] < 0.0 else 6.5
	for c: int in da:
		if absf(n.winkel[c]) < 25.0 or ring_von[c] >= 0 or ring_ein[c] >= 0: continue
		var weg := PackedVector2Array(); var innen := PackedVector2Array(); var z := n.nach[c]
		if not c in bus and absf(n.winkel[c]) > 60.0 and nachbar(n, n.von[c]): da[c] = 16.0        # zwei Spuren biegen nebeneinander ab: der Auflieger schneidet nach innen
		for k in range(0, n._n[c], 2): weg.append(n.flach(c, k))
		for k in range(0, mini(n._n[z], int(9.0 * n._st[z])), 2): weg.append(n.flach(z, k))
		if not c in bus and absf(n.winkel[c]) > 50.0:                                             # der Auflieger schneidet die Kurve nach innen
			for x: Array in [[c, n._n[c] / 2, n._n[c]], [z, 0, mini(n._n[z], int(9.0 * n._st[z]))]]:
				for k in range(x[1], x[2], 2): var ri := n.richtung(x[0], k / n._st[x[0]]); innen.append(n.flach(x[0], k) + Vector2(-ri.y, ri.x) * signf(n.winkel[c]) * 1.4 * (1.0 if x[0] == c else 1.0 - k / (9.5 * n._st[z])))
		var vo := n.von[c]                                                                        # die Nase eines Busses ist 5 m weiter vorn und schwenkt mit
		for x: Array in [[vo, maxi(0, n._n[vo] - 1 - int(5.0 * n._st[vo])), n._n[vo]], [c, 0, n._n[c]]]: for k in range(x[1], x[2], 2): weg.append(n.flach(x[0], k) + n.richtung(x[0], k / n._st[x[0]]) * 5.2)
		var nahe := {}
		for f: PackedFloat32Array in n.kf[c]: nahe[n.von[int(f[0])]] = true
		if gegen(n, z) >= 0: nahe[gegen(n, z)] = true
		for t: int in nahe:
			if t == n.von[c] or n.teile[t].j: continue
			var frei := 0.0
			for m in range(n._n[t] - 1, maxi(0, n._n[t] - 1 - int(10.0 * n._st[t])), -1):
				var p := n.flach(t, m); for q in weg: if p.distance_squared_to(q) < float(da[c]): frei = (n._n[t] - 1 - m) / n._st[t] + .6; break
				for q in innen: if p.distance_squared_to(q) < 5.8: frei = maxf(frei, (n._n[t] - 1 - m) / n._st[t] + .6); break
			if frei > .7: for x in n.nx[t]: n.zurueck[x] = maxf(n.zurueck[x], minf(frei, 8.0))

## Sehr enge Ecken: die innere Fahrlinie lief dort in einer Spitze zusammen, Autos drehten sich fast auf der Stelle.
## Jetzt faehrt man davor etwas zur Mitte und dann einen Bogen (Halbmesser BOGEN), wie mit einem echten Auto.
const BOGEN := 4.6
func _knicke(n: Netz) -> void:
	for t in n.spuren:
		var m := n._n[t]
		if m < 28 or n._autobahn(t): continue
		var p := PackedVector2Array(); var v := PackedFloat32Array(); var k := 12; var ja := false; var z := m
		while k < z - 13:
			if (n.flach(t, k).distance_squared_to(n.flach(t, k + 1)) if p.is_empty() else p[k].distance_squared_to(p[k + 1])) > .3: k += 1; continue
			if p.is_empty():
				p = _reihe(n, t)
				for i in m: v.append(n._f[(n._o[t] + i) * 3 + 2])
			var e := _bogen(p, v, k)
			if e < 0: k += 1
			else: ja = true; k = e; z = p.size()
		if not ja: continue
		var lang := 0.0; var o := n._o[t] * 3
		for i in range(1, p.size()): lang += p[i].distance_to(p[i - 1])
		for i in range(0, m, 4): _vergiss(n, t, n.flach(t, i))
		_vergiss(n, t, n.flach(t, m - 1)); var i1 := 0; var a := 0.0; var d := p[0].distance_to(p[1])
		for i in m:                                                                               # gleich viele Punkte, gleichmaessig verteilt
			var s := lang * i / (m - 1)
			while i1 < p.size() - 2 and a + d < s: a += d; i1 += 1; d = p[i1].distance_to(p[i1 + 1])
			var u := clampf((s - a) / maxf(d, .001), 0.0, 1.0); var q := p[i1].lerp(p[i1 + 1], u); n._f[o + i * 3] = q.x; n._f[o + i * 3 + 1] = q.y; n._f[o + i * 3 + 2] = lerpf(v[i1], v[i1 + 1], u)
		n.l[t] = lang; n._st[t] = (m - 1) / lang; n._p[t] = PackedVector3Array()
		for i in range(0, m, 4): n._merke(t, i)
		n._merke(t, m - 1); rund.append(t)
var rund := PackedInt32Array()              ## Spuren mit geglaetteter Ecke
func _vergiss(n: Netz, t: int, p: Vector2) -> void:
	var c := Vector2i(floori(p.x / 32.0), floori(p.y / 32.0)); var neu := PackedInt32Array(); var alt: PackedInt32Array = n._gitter.get(c, neu)
	for i in range(0, alt.size(), 2): if alt[i] != t: neu.append(alt[i]); neu.append(alt[i + 1])
	n._gitter[c] = neu
## Ersetzt die Spitze bei Punkt k durch einen Bogen; liefert die Nummer des Punktes dahinter oder -1 (keine enge Ecke)
func _bogen(p: PackedVector2Array, v: PackedFloat32Array, k: int) -> int:
	var a := k - 7; var b := k + 8; var da := (p[a] - p[a - 3]).normalized(); var db := (p[b + 3] - p[b]).normalized(); var w := da.angle_to(db); var h := absf(w) * .5
	if h < .4 or h > 1.2: return -1
	var x: Variant = Geometry2D.line_intersects_line(p[a], da, p[b], db)
	if x == null or (x as Vector2).distance_to(p[k]) > 6.0: return -1
	var ecke: Vector2 = x; var aus := (da - db).normalized(); var innen := signf(w); var e := clampf((BOGEN * (1.0 / cos(h) - 1.0) - ecke.distance_to(p[k]) + .25) * cos(h), 0.0, 1.2); ecke += aus * e / cos(h)
	var tl := BOGEN * tan(h); var a1 := ecke - da * tl; var b1 := ecke + db * tl; var na := Vector2(da.y, -da.x) * innen; var nb := Vector2(db.y, -db.x) * innen; var mi := a1 - na * BOGEN
	var xa := (a1 - p[a]).dot(da); var xb := (p[b] - b1).dot(db); var neu := PackedVector2Array(); var nv := PackedFloat32Array(); var vk := maxf(v[k], 3.0)
	for i in a + 1:
		var u := xa - (p[i] - p[a]).dot(da)
		if a - i < 9 and u < .3: break
		neu.append(p[i] + (na * e * smoothstep(minf(8.0, xa + a), 0.0, u) if a - i < 9 else Vector2.ZERO)); nv.append(v[i])
	var s := 1.0
	while s < xa - .3: neu.append(p[a] + da * s + na * e * smoothstep(8.0, 0.0, xa - s)); nv.append(minf(v[a], vk + 1.0)); s += 1.0
	var st := maxi(4, int(BOGEN * absf(w) / .8))
	for i in st + 1: neu.append(mi + (a1 - mi).rotated(w * i / st)); nv.append(vk)
	s = floorf(xb)
	while s >= 1.0:
		if xb - s > .3: neu.append(p[b] - db * s + nb * e * smoothstep(8.0, 0.0, xb - s)); nv.append(minf(v[b], vk + 1.0))
		s -= 1.0
	var ende := neu.size()
	for i in range(b, p.size()):
		var u := xb + (p[i] - p[b]).dot(db)
		if i - b < 9 and u < .3: continue
		neu.append(p[i] + (nb * e * smoothstep(minf(8.0, xb + p.size() - 1 - b), 0.0, u) if i - b < 9 else Vector2.ZERO)); nv.append(v[i])
	p.clear(); p.append_array(neu); v.clear(); v.append_array(nv); return ende

# ================================================================ Gabelungen
func _gabeln(n: Netz) -> void:
	for t in n.spuren:
		var x := n.nx[t]
		for i in x.size(): for j in range(i + 1, x.size()):
			var a := _punkte(n, x[i]); var b := _punkte(n, x[j]); var m := _trennung(a, b); gabel[x[i]].append_array([x[j], m]); gabel[x[j]].append_array([x[i], m])
func _punkte(n: Netz, c: int) -> PackedVector2Array:
	var o := PackedVector2Array()
	for t: int in [c, n.nach[c]]: for k in mini(n._n[t], 26): o.append(n.flach(t, k))
	return o
func _trennung(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var s := 0.0
	for i in a.size():
		if i: s += a[i].distance_to(a[i - 1])
		if s > 24.0: break
		var bd := 1e9
		for q in b: bd = minf(bd, q.distance_squared_to(a[i]))
		if bd > 5.3: return s
	return minf(s, 24.0)

# ================================================================ Hauswaende
var _laenge := PackedFloat32Array()
var _haus := {}                             ## 16-m-Zelle -> [PackedVector2Array, ...]
var _dach := {}                             ## 16-m-Zelle -> Dachhoehen (m ueber Grund), gleiche Reihenfolge wie _haus
func _haeuser() -> void:
	for b: Dictionary in Geo.buildings:
		if int(b.get("f", 0)) == 1800 or float(b.get("h", 5.0)) < 1.7: continue      # Bruecken und Mauern stehen auch in der Liste
		var p := PackedVector2Array(); for q: Array in b.p: p.append(Vector2(q[0], q[1]))
		if Geometry2D.is_polygon_clockwise(p): p.reverse()
		var lo := p[0]; var hi := p[0]
		for q in p: lo = lo.min(q); hi = hi.max(q)
		lo = ((lo - Vector2(2.8, 2.8)) / 16.0).floor(); hi = ((hi + Vector2(2.8, 2.8)) / 16.0).floor()
		for z in range(int(lo.y), int(hi.y) + 1): for x in range(int(lo.x), int(hi.x) + 1):
			var c := Vector2i(x, z); if not _haus.has(c): _haus[c] = []; _dach[c] = PackedFloat32Array()
			_haus[c].append(p); _dach[c].append(float(b.get("h", 5.0)))
## Wie weit muss der Punkt nach rechts (+) oder links (-), damit beidseits Luft zur Wand bleibt?
func _seite(p: Vector2, re: Vector2) -> float:
	var li_d := 9.0; var re_d := 9.0
	for h: PackedVector2Array in _haus.get(Vector2i((p / 16.0).floor()), []):
		var bd := 5.8; var bq := Vector2.INF
		for i in h.size(): var q := Geometry2D.get_closest_point_to_segment(p, h[i], h[(i + 1) % h.size()]) - p; var d := q.length_squared(); if d < bd: bd = d; bq = q
		if bq == Vector2.INF: continue
		var x := bq.dot(re); var d := sqrt(bd)
		if Geometry2D.is_point_in_polygon(p, h) and Geometry2D.is_point_in_polygon(p + Vector2(.013, .007), h): x = -x; d = -d      # Fahrlinie laeuft durchs Haus: zur naechsten Wand hinaus
		if x > 0.0: re_d = minf(re_d, d)
		else: li_d = minf(li_d, d)
	if re_d >= LUFT and li_d >= LUFT: return 0.0
	return (re_d - li_d) * .5 if re_d + li_d < LUFT * 2.0 else (re_d - LUFT if re_d < LUFT else LUFT - li_d)

## Abstand zur naechsten Hauswand rechts der Fahrlinie (9 = weit genug weg)
func wand_rechts(p: Vector2, re: Vector2) -> float:
	var m := 9.0
	for h: PackedVector2Array in _haus.get(Vector2i((p / 16.0).floor()), []):
		for i in h.size(): var q := Geometry2D.get_closest_point_to_segment(p, h[i], h[(i + 1) % h.size()]) - p; if q.dot(re) > 0.0: m = minf(m, q.length())
	return m

## Abstand zur naechsten Hauswand rechts (x) und links (y), in einem Durchgang
func wand_beide(p: Vector2, re: Vector2) -> Vector2:
	var a := 81.0; var b := 81.0
	for h: PackedVector2Array in _haus.get(Vector2i((p / 16.0).floor()), []):
		var v := h[-1]
		for q in h:
			var c := Geometry2D.get_closest_point_to_segment(p, v, q) - p; var d := c.length_squared(); v = q
			if d < a and c.dot(re) > 0.0: a = d
			elif d < b and c.dot(re) < 0.0: b = d
	return Vector2(sqrt(a), sqrt(b))

## Zaeune, Lampen und Pfosten, die naeher als 1 m an einer Fahrlinie stehen (Gabionen Adlerweg, Lampen Uhuweg und Marktstrasse, Blumenkasten, Tonne). Die Spur weicht aus, bis z Meter Luft sind (Uhuweg nur 1,0: gegenueber steht eine Hauswand)
const STOERER: Array[Vector3] = [Vector3(-795.65, 514.12, 1.3), Vector3(-795.75, 513.42, 1.3), Vector3(-795.89, 512.34, 1.3), Vector3(-796.02, 511.33, 1.3), Vector3(-796.13, 510.26, 1.3), Vector3(-796.32, 508.16, 1.3), Vector3(-796.48, 506.07, 1.3), Vector3(-591.31, 755.05, 1.0), Vector3(-60.77, 951.19, 1.3), Vector3(-62.54, 951.54, 1.3), Vector3(-787.98, 645.11, 1.3)]
func _stoert(p: Vector2, re: Vector2) -> float:
	var x := 0.0
	for s in STOERER:
		var d := Vector2(s.x, s.y) - p; var q := d.dot(re)
		if absf(d.cross(re)) < 3.0 and absf(q) < s.z and absf(q - s.z * signf(q)) > absf(x): x = q - s.z * signf(q)
	return x

## Erst wenn alles andere verschoben ist: sonst schiebt die Gegenspur den Wagen wieder in den Zaun
func _stoerer_weg(n: Netz, schub: Dictionary) -> void:
	for s in STOERER:
		var u := n.umkreis(Vector2(s.x, s.y), 5.0); var dran := {}
		for i in range(0, u.size(), 2): dran[u[i]] = true
		for t: int in dran:
			if n._autobahn(t) or n._n[t] < 4: continue
			var weg: PackedFloat32Array = schub.get(t, PackedFloat32Array()); weg.resize(n._n[t]); var bis := {}
			for k in weg.size():
				var r := (n.flach(t, k + 1) - n.flach(t, k - 1)).normalized(); var re := Vector2(-r.y, r.x); var x := _stoert(n.flach(t, k) + re * weg[k], re)
				if x != 0.0: bis[k] = weg[k] + x
			if bis.is_empty(): continue
			for k: int in bis:
				var li: bool = bis[k] < weg[k]
				for j in range(1, weg.size() - 1): var g: float = absf(j - k) / n._st[t] * .12; weg[j] = minf(weg[j], bis[k] + g) if li else maxf(weg[j], bis[k] - g)
			schub[t] = weg

func _waende(n: Netz) -> void:
	_laenge = n.l; _haeuser(); var schub := {}; var pruef: Array[int] = []
	for t in n.spuren: if n.gut[t] and float(n.teile[t].w) < 4.3 and not n.teile[t].j: pruef.append(t)
	for t in n.teile.size():
		if n._autobahn(t) or n._n[t] < 2: continue
		var o := n._o[t] * 3; var m := n._n[t]; var weg := PackedFloat32Array(); weg.resize(m); var noetig := false
		for k in m:
			var p := n.flach(t, k)
			var a := n.flach(t, k - 1); var b := n.flach(t, k + 1)
			if not _haus.has(Vector2i((p / 16.0).floor())): continue
			weg[k] = clampf(_seite(p, Vector2(-(b.y - a.y), b.x - a.x).normalized()), -2.6, 2.6); noetig = noetig or weg[k] != 0.0
		if t < n.spuren and n.gut[t] and not n.teile[t].j: noetig = _kurven(n, t, weg) or noetig
		if noetig: schub[t] = weg
	# Ist eine Spur wegen einer Wand zur Mitte gerueckt, macht die Gegenspur Platz (bis zu ihrer eigenen Wand)
	for t: int in schub.keys():
		if t >= n.spuren or n.teile[t].j: continue
		var w: PackedFloat32Array = schub[t]; var g := -2
		for k in w.size():
			if w[k] > -.1: continue
			if g == -2: g = gegen(n, t)
			if g < 0: break
			var p := n.flach(t, k); var ri := n.richtung(t, k / n._st[t]); var q := p + Vector2(-ri.y, ri.x) * w[k]; var u := n._n[g] - 1 - int(k * float(n._n[g]) / w.size()); var bd := 99.0; var bm := -1
			for m in range(maxi(0, u - 14), mini(n._n[g], u + 15)): var d := n.flach(g, m).distance_squared_to(q); if d < bd: bd = d; bm = m
			if bm < 0 or bd > 5.5: continue
			var frei := 1.2
			for j in range(maxi(0, bm - int(8.0 * n._st[g])), mini(n._n[g], bm + int(8.0 * n._st[g]) + 1), 2): var rj := n.richtung(g, j / n._st[g]); frei = minf(frei, wand_rechts(n.flach(g, j), Vector2(-rj.y, rj.x)) - LUFT + .15 + absf(j - bm) / n._st[g] * .14)
			if not schub.has(g): var neu_ := PackedFloat32Array(); neu_.resize(n._n[g]); schub[g] = neu_
			var x := minf(2.35 - sqrt(bd), frei)
			if x > 0.0 and schub[g][bm] >= 0.0: schub[g][bm] = maxf(schub[g][bm], x)
	# Spurenden und Verbindungen muessen zusammenpassen: Versatz am Knoten uebernehmen, dann weich auslaufen lassen (14 cm je Meter Weg)
	for _r in 3:
		for t: int in schub.keys(): _weich(schub[t])
		for c in range(n.spuren, n.teile.size()):
			for x: Array in [[n.von[c], true], [n.nach[c], false]]:
				var w: float = _rand(schub, x[0], x[1]); var e: float = _rand(schub, c, not x[1])
				if absf(w - e) < .01: continue
				var g := w if absf(w) > absf(e) else e
				for y: Array in [[x[0], x[1]], [c, not x[1]]]:
					if not schub.has(y[0]): var q := PackedFloat32Array(); q.resize(n._n[y[0]]); schub[y[0]] = q
					schub[y[0]][-1 if y[1] else 0] = g
	_stoerer_weg(n, schub)
	for t: int in schub:
		var weg: PackedFloat32Array = schub[t]
		for _r in 5:                                                                               # Ecken im Versatz ausrunden, sonst wackelt die Nase an jeder davon
			var v := weg[0]
			for k in range(1, weg.size() - 1): var y := weg[k]; weg[k] = (v + y * 2.0 + weg[k + 1]) * .25; v = y
		var o := n._o[t] * 3; var neu := PackedVector2Array(); var hoch := 0.0
		for k in weg.size(): var a := n.flach(t, k - 1); var b := n.flach(t, k + 1); neu.append(n.flach(t, k) + Vector2(-(b.y - a.y), b.x - a.x).normalized() * weg[k]); hoch = maxf(hoch, absf(weg[k]))
		for k in weg.size(): n._f[o + k * 3] = neu[k].x; n._f[o + k * 3 + 1] = neu[k].y
		if hoch > .02: versetzt += 1
		if hoch > .02 and t < n.spuren and not t in pruef: pruef.append(t)
	for t in pruef: _engstelle(n, t)
	_kurvenzonen(n); _ausfahrten(n)
	_sperren(n, schub)
## Enge Kurven: Wagen schwenken vorn aus und ziehen hinten nach innen. Kommen sich die Gegenspuren dort zu nahe, ruecken beide nach rechts (hoechstens bis zum Fahrbahnrand).
func _reihe(n: Netz, t: int) -> PackedVector2Array:
	var o := PackedVector2Array(); o.resize(n._n[t]); var f := n._o[t] * 3
	for k in o.size(): o[k] = Vector2(n._f[f + k * 3], n._f[f + k * 3 + 1])
	return o
func _kurven(n: Netz, t: int, weg: PackedFloat32Array) -> bool:
	var m := n._n[t]; var st := n._st[t]; var h := maxi(1, int(3.0 * st)); var g := -2; var ja := false; var b := PackedByteArray(); var rand := float(n.teile[t].w) * .5 + .4 - .95; var pt := _reihe(n, t); var pg := PackedVector2Array()
	for k in m:
		var a := maxi(0, k - h); var e := mini(m - 1, k + h)
		if e - a < 2 * h: a = maxi(0, mini(a, m - 1 - 2 * h)); e = mini(m - 1, a + 2 * h)
		var mi := (a + e) / 2; var w := absf((pt[mi] - pt[a]).angle_to(pt[e] - pt[mi])); var ra := (e - a) / st * .5 / maxf(w, .001)
		if ra > 26.0: continue
		if g == -2:
			g = gegen(n, t); b.resize(m)
			if g >= 0: pg = _reihe(n, g)
		if ra < 16.0: b[k] = 1
		if g < 0 or weg[k] != 0.0: continue
		var p := pt[k]; var d2 := 99.0; var u := pg.size() - 1 - int(k * float(pg.size()) / m)
		for i in range(maxi(0, u - 14), mini(pg.size(), u + 15)): d2 = minf(d2, pg[i].distance_squared_to(p))
		var x := (2.05 + 8.5 / maxf(ra, 4.5) - sqrt(d2)) * .5
		if x > .04: weg[k] = minf(x, maxf(0.0, rand - sqrt(d2) * .5)); ja = ja or weg[k] > .04
	if b.size() and b.count(1) > 0: _scharf[t] = b
	return ja
## Autobahn-Ausfahrt: die Spur nebenan zieht nach rechts, ehe der Ausfahrende drueben ist. Die Ausfahrt rueckt frueher nach rechts.
func _ausfahrten(n: Netz) -> void:
	for c in range(n.spuren, n.teile.size()):
		if str(n.teile[n.von[c]].k) != "motorway" or str(n.teile[n.nach[c]].k) == "motorway": continue
		var weg := PackedFloat32Array(); weg.resize(n._n[c]); var ja := false; var u := n.umkreis(n.flach(c, 0), 12.0); var da := {}
		for i in range(0, u.size(), 2): for o in n.nx[u[i]]:
			if da.has(o) or n.von[o] == n.von[c] or n.richtung(o, 0.0).dot(n.richtung(c, 0.0)) < .9 or n.flach(o, 0).distance_to(n.flach(c, 0)) > 9.0: continue
			da[o] = true
			for k in weg.size():
				var p := n.flach(c, k); var r := n.richtung(c, k / n._st[c]); var bd := 1e9; var q := Vector2.ZERO
				for m in range(maxi(0, k - 8), mini(n._n[o], k + 9)): var e := n.flach(o, m); var d := e.distance_squared_to(p); if d < bd: bd = d; q = e
				var y := (p - q).dot(Vector2(-r.y, r.x)); if y > .3 and y < 3.0: weg[k] = maxf(weg[k], 3.0 - y); ja = true
		if not ja: continue
		_weich(weg); var neu := PackedVector2Array(); var f := n._o[c] * 3
		for k in weg.size(): var r := n.richtung(c, k / n._st[c]); neu.append(n.flach(c, k) + Vector2(-r.y, r.x) * weg[k] * clampf(minf(k, weg.size() - 1 - k) / 6.0, 0.0, 1.0))
		for k in weg.size(): n._f[f + k * 3] = neu[k].x; n._f[f + k * 3 + 1] = neu[k].y
		versetzt += 1
## Enge Kurven als Engstelle fuer Bus und Sattelzug merken (letzter Wert 1): kommt einer, wartet der Gegenverkehr davor
func _kurvenzonen(n: Netz) -> void:
	for t: int in _scharf.keys():
		var g := gegen(n, t)
		if g < 0 or n._autobahn(t) or zone[t].any(func(z): return z[5] > 0.0 and int(z[2]) == g): continue
		var b: PackedByteArray = _scharf[t]; var k := 0
		while k < b.size():
			if not b[k]: k += 1; continue
			var e := k
			while e + 1 < b.size() and b.slice(e + 1, e + 6).count(1) > 0: e += 1
			var a0 := maxf(0.0, k / n._st[t] - 4.0); var a1 := minf(n.l[t], e / n._st[t] + 4.0); var pa := n.flach(t, int(a0 * n._st[t])); var pb := n.flach(t, int(a1 * n._st[t])); var da := 1e9; var db := 1e9; var ma := 0; var mb := 0
			for m in n._n[g]: var x := n.flach(g, m).distance_squared_to(pa); if x < da: da = x; ma = m
			for m in n._n[g]: var y := n.flach(g, m).distance_squared_to(pb); if y < db: db = y; mb = m
			if ma > mb and a1 - a0 < 60.0: zone[t].append(PackedFloat32Array([a0, a1, g, mb / n._st[g], ma / n._st[g], 1.0])); zone[g].append(PackedFloat32Array([mb / n._st[g], ma / n._st[g], t, a0, a1, 1.0]))
			k = e + 1
## Liegt auf den naechsten Metern eine enge Kurve (Halbmesser unter 16 m)?
var _scharf := {}
func scharf(t: int, s: float, weit: float) -> bool:
	if not _scharf.has(t): return false
	var b: PackedByteArray = _scharf[t]; var f := b.size() / maxf(_laenge[t], .1)
	for k in range(maxi(0, int(s * f)), mini(b.size(), int((s + weit) * f) + 1)): if b[k]: return true
	return false
func haus_nah(p: Vector2) -> bool: return _haus.has(Vector2i((p / 16.0).floor()))
## Steht ein Haus so weit in der Strasse, dass auch nach dem Versetzen kein Auto vorbeikommt, faehrt dort kein Verkehr (samt Spuren, die dann ins Leere fuehren)
## Stellen, an denen von Hand gesperrt wird. Bis 0.2.1 stand hier die Baustelle im Steinkauzweg; seit 0.2.2 ist sie weg und die Strasse frei
const ZU: Array[Vector2] = []
func _sperren(n: Netz, schub: Dictionary) -> void:
	var zu := false
	for s in ZU:
		var u := n.umkreis(s, 3.0)
		for x in range(0, u.size(), 2): if u[x] < n.spuren and n.gut[u[x]]: n.gut[u[x]] = 0; gesperrt.append(u[x]); zu = true
	for t: int in schub:
		var i := t if t < n.spuren else n.von[t]
		if not n.gut[i]: continue
		for k in n._n[t]:
			var p := n.flach(t, k); var ri := n.richtung(t, k / n._st[t]); var re := Vector2(-ri.y, ri.x)
			if _haus.has(Vector2i((p / 16.0).floor())) and (minf(wand_rechts(p, re), wand_rechts(p, -re)) < 1.0 or _drin(p)): n.gut[i] = 0; gesperrt.append(i); zu = true; break
	var ab := zu
	while ab:
		ab = false
		for i in n.spuren:
			if not n.gut[i] or n.teile[i].rand: continue
			var raus := false; for c in n.nx[i]: raus = raus or n.gut[n.nach[c]] == 1
			var rein: bool = n.teile[i].ein == 1; for c in hin[i]: rein = rein or n.gut[n.von[c]] == 1
			if not raus or not rein: n.gut[i] = 0; gesperrt.append(i); ab = true
	for c in range(n.spuren, n.teile.size()): n.gut[c] = 1 if n.gut[n.von[c]] and n.gut[n.nach[c]] else 0
func _drin(p: Vector2) -> bool:
	for h: PackedVector2Array in _haus.get(Vector2i((p / 16.0).floor()), []): if Geometry2D.is_point_in_polygon(p, h) and Geometry2D.is_point_in_polygon(p + Vector2(.013, .007), h): return true
	return false
## Verdecken Haeuser oder ein Huegel die Sicht von a nach b? Tastet die Linie alle 3 m ab
func verdeckt(a: Vector3, b: Vector3) -> bool:
	var weit := Vector2(b.x - a.x, b.z - a.z).length(); var n := int(weit / 3.0); var d := (b - a) / float(maxi(n, 1)); var q := a
	for i in range(1, n):
		q += d; var p := Vector2(q.x, q.z); var c := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
		if i % 6 == 0 and Geo.height(q.x, q.z) > q.y + .8: return true
		if not _haus.has(c): continue
		var l: Array = _haus[c]
		for k in l.size(): if Geometry2D.is_point_in_polygon(p, l[k]) and Geo.height(q.x, q.z) + _dach[c][k] > q.y: return true
	return false
## Wo sich Gegenspuren auf unter 2 m naehern, passt nur ein Wagen durch: Abschnitt fuer beide Richtungen merken
func _engstelle(n: Netz, t: int) -> void:
	var nahe := {}
	for k in range(0, n._n[t], 4): var u := n.umkreis(n.flach(t, k), 3.0); for i in range(0, u.size(), 2): if u[i] != t and n.flach(u[i], u[i + 1]).distance_squared_to(n.flach(t, k)) < 90.0: nahe[u[i]] = true
	for b: int in nahe:
		if zone[t].any(func(z): return int(z[2]) == b): continue
		var a0 := 1e9; var a1 := -1e9; var b0 := 1e9; var b1 := -1e9
		var pb := _reihe(n, b); var nb := pb.size(); var m0 := -1
		for k in n._n[t]:
			var p := n.flach(t, k); var bd := 1e9; var von := 0 if m0 < 0 else maxi(0, m0 - 7); var bis := nb if m0 < 0 else mini(nb, m0 + 8)
			for m in range(von, bis): var d := pb[m].distance_squared_to(p); if d < bd: bd = d; m0 = m      # naechster Punkt der anderen Spur, wandert mit
			if bd > 3.8: continue
			var r := n.richtung(t, k / n._st[t])
			for m in range(maxi(0, m0 - 3), mini(nb, m0 + 4)):
				if pb[m].distance_squared_to(p) > 3.8 or n.richtung(b, m / n._st[b]).dot(r) > -.6: continue
				a0 = minf(a0, k / n._st[t]); a1 = maxf(a1, k / n._st[t]); b0 = minf(b0, m / n._st[b]); b1 = maxf(b1, m / n._st[b])
		if a1 < a0: continue
		if a1 - a0 > n.l[t] * .85 and a1 - a0 > 20.0:                                          # durchgehend schmale Gasse: beide fahren eine Handbreit weiter rechts und kommen aneinander vorbei
			for x in [t, b]: _rechts(n, x, .15)
			continue
		zone[t].append(PackedFloat32Array([a0, a1, b, b0, b1, 0.0])); zone[b].append(PackedFloat32Array([b0, b1, t, a0, a1, 0.0])); eng.append(t)
func _rechts(n: Netz, t: int, um: float) -> void:
	var neu := PackedVector2Array(); var o := n._o[t] * 3; var m := n._n[t]
	for k in m: var a := n.flach(t, k - 1); var b := n.flach(t, k + 1); neu.append(n.flach(t, k) + Vector2(-(b.y - a.y), b.x - a.x).normalized() * um * clampf(minf(k, m - 1 - k) / 3.0, 0.0, 1.0))
	for k in m: n._f[o + k * 3] = neu[k].x; n._f[o + k * 3 + 1] = neu[k].y
func _rand(s: Dictionary, t: int, ende: bool) -> float: return 0.0 if not s.has(t) else (s[t] as PackedFloat32Array)[-1 if ende else 0]
func _weich(w: PackedFloat32Array) -> void:
	for k in range(1, w.size()): if absf(w[k - 1]) - .14 > absf(w[k]): w[k] = signf(w[k - 1]) * (absf(w[k - 1]) - .14)
	for k in range(w.size() - 2, -1, -1): if absf(w[k + 1]) - .14 > absf(w[k]): w[k] = signf(w[k + 1]) * (absf(w[k + 1]) - .14)
