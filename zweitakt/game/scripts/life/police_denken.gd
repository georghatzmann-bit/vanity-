extends RefCounted
## VORAUSDENKEN: Wohin faehrt das Moped als Naechstes, und wo kann ein Streifenwagen vorher sein?
## Das Wegenetz ist hier auf Kreuzungen zusammengezogen und kennt auch, was nur ein Moped faehrt (Fussweg, Pfad, Feldweg, Treppe).
##   setup(netz)                          einmal beim Laden
##   voraus(ort, tempo)                   neue Vorhersage anfangen (die alte gilt, bis die neue fertig ist) · schritt(n) rechnet n Kreuzungen weiter
##   zweige: Array[Zweig]                 Kreuzungen, die er erreichen kann: p = wie wahrscheinlich er dort vorbeikommt, d = Meter bis dorthin
##   abfangen(wagen, vf, belegt, ...)     beste Kreuzung, an der dieser Wagen vor ihm ist (in Scheiben: je Aufruf hoechstens zwei Wege)
##   suchziel(...) · abgesucht(...)       planvolles Suchen nach dem Verlieren
## Es lernt mit: Wer gern Fussweg oder Feldweg faehrt, wird dort auch erwartet.
const Netz := preload("res://scripts/life/police_netz.gd")
const ART := {secondary = 0, tertiary = 0, residential = 0, living_street = 0, busway = 0, motorway = 0, motorway_link = 0, service = 1, track = 2, footway = 3, path = 3, steps = 4}
const NEIGUNG := [1.0, 0.35, 0.5, 0.45, 0.04]
const WEIT := 950.0
const HOECHST := 80                             ## so viele Kreuzungen je Vorhersage
class Kante:
	var a := 0; var b := 0; var ids := PackedInt64Array(); var l := 0.0; var art := 0; var auto := true; var w := 5.0; var name := ""; var stumpf := false      ## stumpf: an einem Ende geht es nicht weiter
class Zweig:
	var n := 0; var d := 0.0; var p := 0.0; var k: Kante; var vor := -1; var ri := Vector2.ZERO; var kinder := 0; var such := 0.0; var auto := false; var voraus := true; var ort := Vector2.ZERO          ## voraus: er kommt hier vorbei, ohne umzudrehen
var netz: Netz
var an := {}                                    ## Kreuzung -> [Kante, ...]
var kanten: Array[Kante] = []
var _seg := {}                                  ## (von << 24) | nach -> [Kante, Meter vom Anfang, Richtung]
var neigung := PackedFloat32Array(NEIGUNG)
var zweige: Array[Zweig] = []; var fertig := true
var wo := {}                                    ## wo er zuletzt war: {k, ri (1|-1), rest, start (Kreuzung hinter ihm), ziel (Kreuzung vor ihm)}
var sackgasse := false                          ## vor ihm geht es nirgends hinaus: nur der Weg zurueck
var _neu: Array[Zweig] = []; var _offen: Array[int] = []; var _bei := {}; var _alt_such := {}
var weg_ := PackedInt64Array()                  ## Weg der letzten Frage an fahrzeit()

func setup(n: Netz) -> void:
	netz = n; var nb := {}
	for ri in Geo.map.roads.size():
		var r: Dictionary = Geo.map.roads[ri]; var k := str(r.k)
		if not ART.has(k) or str(r.get("sv", "")) in ["parking_aisle", "drive-through"]: continue
		var p: Array = r.p
		for i in p.size() - 1:
			var a := int(p[i]); var b := int(p[i + 1])
			if a == b: continue
			for q: Array in [[a, b], [b, a]]:
				if not nb.has(q[0]): nb[q[0]] = []
				nb[q[0]].append([q[1], ri])
	for i: int in nb:
		if not _kreuz(nb[i], i): continue
		for e: Array in nb[i]:
			var x: int = e[0]
			if _seg.has((i << 24) | x): continue
			var k := Kante.new(); var r: Dictionary = Geo.map.roads[e[1]]; k.a = i; k.ids.append(i); k.art = int(ART[str(r.k)]); k.w = float(r.get("w", 5.0)); k.name = str(r.get("n", "")) if r.get("n") != null else ""; var vor := i; var hier := x; var tr: Array = []
			for _s in 400:
				k.ids.append(hier); tr.append([vor, hier, k.l]); k.l += Geo.node_pos(vor).distance_to(Geo.node_pos(hier)); k.auto = k.auto and _auto(vor, hier)
				if hier == i or _kreuz(nb[hier], hier): break
				var l: Array = nb[hier]; var weiter: Array = l[0] if l[0][0] != vor else l[1]; k.w = minf(k.w, float(Geo.map.roads[weiter[1]].get("w", 5.0))); vor = hier; hier = weiter[0]
			k.b = hier; k.stumpf = (nb[k.a] as Array).size() == 1 or (nb[k.b] as Array).size() == 1; kanten.append(k)
			for s: Array in tr:
				var ls := Geo.node_pos(s[0]).distance_to(Geo.node_pos(s[1])); _seg[(int(s[0]) << 24) | int(s[1])] = [k, s[2], 1]; _seg[(int(s[1]) << 24) | int(s[0])] = [k, k.l - float(s[2]) - ls, -1]
			for q: int in [k.a, k.b]:
				if not an.has(q): an[q] = []
				if not k in an[q]: an[q].append(k)

func _auto(a: int, b: int) -> bool: return netz._kante.has((a << 24) | b) and netz._a_j.has_point(a) and netz._a_j.has_point(b)
func _kreuz(l: Array, i: int) -> bool: return l.size() != 2 or _auto(i, l[0][0]) != _auto(i, l[1][0]) or int(ART[str(Geo.map.roads[l[0][1]].k)]) != int(ART[str(Geo.map.roads[l[1][1]].k)])
static func andere(k: Kante, n: int) -> int: return k.b if k.a == n else k.a
## Richtung, in der die Kante bei n losgeht
static func ab_richtung(k: Kante, n: int) -> Vector2:
	var m := k.ids.size(); var i := 0 if k.a == n else m - 1; var s := 1 if k.a == n else -1; var o := Geo.node_pos(k.ids[i])
	for j in range(1, m):
		var q := Geo.node_pos(k.ids[i + s * j]); if q.distance_to(o) > 6.0 or j == m - 1: return (q - o).normalized()
	return Vector2.RIGHT

## Auf welchem Weg ist er, und in welche Richtung?
func lage(p: Vector2, ri: Vector2, weit := 16.0) -> Dictionary:
	var best := {}; var bw := weit + 3.0; var c0 := Vector2i(((p - Vector2(weit, weit)) / 32.0).floor()); var c1 := Vector2i(((p + Vector2(weit, weit)) / 32.0).floor())
	for z in range(c0.y, c1.y + 1): for x in range(c0.x, c1.x + 1):
		var cell: PackedInt32Array = Geo._grid.get(Vector2i(x, z), PackedInt32Array())
		for i in range(0, cell.size(), 2):
			var r: Dictionary = Geo.map.roads[cell[i]]; var na := int(r.p[cell[i + 1]]); var nb := int(r.p[cell[i + 1] + 1])
			if not _seg.has((na << 24) | nb): continue
			var pa := Geo.node_pos(na); var ab := Geo.node_pos(nb) - pa; var l := ab.length(); if l < 0.05: continue
			var t := clampf((p - pa).dot(ab) / (l * l), 0.0, 1.0); var d := p.distance_to(pa + ab * t); if d > weit: continue
			var dot := ab.dot(ri) / l; var w := maxf(0.0, d - float(r.w) * 0.5) + d * 0.15 + (1.0 - absf(dot)) * 1.8
			if w < bw: bw = w; var vor := dot >= 0.0; best = {a = na if vor else nb, b = nb if vor else na, t = t if vor else 1.0 - t, l = l}
	if best.is_empty(): return best
	var s: Array = _seg[(int(best.a) << 24) | int(best.b)]; var k: Kante = s[0]; var rest := maxf(0.0, k.l - float(s[1]) - float(best.t) * float(best.l))
	return {k = k, ri = s[2], rest = rest, a = int(best.a), b = int(best.b), t = float(best.t), start = k.a if s[2] == 1 else k.b, ziel = k.b if s[2] == 1 else k.a}

func vergessen() -> void: zweige.clear(); _neu.clear(); _offen.clear(); _bei.clear(); _alt_such.clear(); wo = {}; fertig = true; sackgasse = false
func neuer_mensch() -> void: vergessen(); neigung = PackedFloat32Array(NEIGUNG)

func voraus(p: Vector2, ve: Vector2) -> void:
	var ri := ve.normalized() if ve.length() > 1.0 else Vector2.RIGHT; var l := lage(p, ri)
	if l.is_empty(): l = lage(p, ri, 45.0)                            # quer ueber die Wiese
	if l.is_empty(): return
	# Hat er sich an einer Kreuzung entschieden? Daraus lernen
	if not wo.is_empty() and wo.k != l.k:
		var n: int = wo.ziel
		if (l.k as Kante).a == n or (l.k as Kante).b == n:
			for k: Kante in an[n]:
				if k == wo.k: continue
				neigung[k.art] = clampf(neigung[k.art] * (1.45 if k == l.k else 0.9) + (0.08 if k == l.k else 0.0), 0.03, 2.5)
	var faehrt := ve.length() > 2.0
	wo = l; _neu = []; _offen = []; _bei = {}; fertig = false
	_dazu(l.ziel, float(l.rest), 0.92 if faehrt else 0.6, l.k, -1, true); _dazu(l.start, (l.k as Kante).l - float(l.rest), 0.08 if faehrt else 0.4, l.k, -1, not faehrt)

func _dazu(n: int, d: float, p: float, k: Kante, vor: int, voraus_ := true) -> void:
	if _bei.has(n):
		var y: Zweig = _neu[_bei[n]]; y.p += p; y.d = minf(y.d, d); y.voraus = y.voraus or voraus_; return
	var z := Zweig.new(); z.voraus = voraus_; z.n = n; z.d = d; z.p = p; z.k = k; z.vor = vor; z.ri = -ab_richtung(k, n); z.ort = Geo.node_pos(n); z.auto = netz._a_j.has_point(n); _bei[n] = _neu.size(); _neu.append(z)
	if d < WEIT and p > 0.012: _offen.append(_neu.size() - 1)

func schritt(n := 12) -> void:
	if fertig: return
	for _i in n:
		if _offen.is_empty() or _neu.size() >= HOECHST: _fertig(); return
		var bi := 0; var bp := -1.0
		for j in _offen.size(): var x := _neu[_offen[j]]; var g := x.p / (1.0 + x.d * 0.0015); if g > bp: bp = g; bi = j
		var zi := _offen[bi]; _offen.remove_at(bi); var z := _neu[zi]; var l: Array = an.get(z.n, []); var gew := PackedFloat32Array(); var sum := 0.0
		for k: Kante in l:
			var g := 0.0
			if k != z.k: var w := z.ri.angle_to(ab_richtung(k, z.n)); g = exp(-w * w * 0.42) * neigung[k.art] * (1.5 if k.name != "" and k.name == z.k.name else 1.0) * (0.12 if k.stumpf and k.l < 160.0 else 1.0)
			gew.append(g); sum += g
		if sum <= 0.0: continue
		for j in l.size():
			if gew[j] > 0.0: var k: Kante = l[j]; z.kinder += 1; _dazu(andere(k, z.n), z.d + k.l, z.p * gew[j] / sum, k, zi, z.voraus)

func _fertig() -> void:
	fertig = true
	for z in _neu: if _alt_such.has(z.n): z.such = 1.0                # was schon abgesucht ist, bleibt es
	zweige = _neu; _neu = []; var ziel: int = wo.get("ziel", -1); sackgasse = true
	for z in zweige: if z.d > 260.0 and z.p > 0.02 and _kommt_von(z, ziel): sackgasse = false; break
func _kommt_von(z: Zweig, n: int) -> bool:
	for _i in 60:
		if z.n == n: return true
		if z.vor < 0: return false
		z = zweige[z.vor]
	return false

# ================================================================ Wo abfangen?
## Fahrzeit eines Wagens zu einer Kreuzung (s). 999 = kein Weg
var sperrt := true                                ## solange sie ihn sehen; bei der Suche faehrt man gerade dorthin, wo er zuletzt war
func fahrzeit(w: Node, n: int, vmax: float) -> float:
	var nz: Netz = w.netz
	weg_ = PackedInt64Array(); var m: Vector2 = w.mitte(); var lw: Dictionary = nz.lage(m, w.h, true, 16.0); var a := int(lw.get("a", -1)); var b := int(lw.get("b", nz.knoten(m, true))); var o := PackedInt64Array([b])
	# Am Moped vorbei kommt er nicht: Das Stueck, auf dem es gerade faehrt, gilt als zu. Wer dahinter ist, muss aussen herum
	var ast := nz._a_j; var ma := int(wo.get("a", -1)); var mb := int(wo.get("b", -1)); var hin := false; var her := false
	if sperrt and ma >= 0 and ast.has_point(ma) and ast.has_point(mb): hin = ast.are_points_connected(ma, mb, false); her = ast.are_points_connected(mb, ma, false)
	if hin or her: ast.disconnect_points(ma, mb)
	if sperrt and a == ma and b == mb and float(lw.get("t", 0.0)) < float(wo.t): b = a; a = mb; o[0] = b                # selbes Stueck, hinter ihm: erst umdrehen
	if n != b: o = ast.get_id_path(b, n)
	if hin: ast.connect_points(ma, mb, false)
	if her: ast.connect_points(mb, ma, false)
	if o.is_empty(): return 999.0
	var t := 0.0 if o.size() < 2 or o[1] != a else 5.0; var vor := m
	for i in o.size():
		var q := Geo.node_pos(o[i]); var v := vmax
		if i > 0: v = minf(vmax, nz.jagdtempo(nz.strasse(o[i - 1], o[i])))
		t += vor.distance_to(q) / v; vor = q
	if a >= 0 and not (o.size() > 1 and o[1] == a): weg_.append(a)                       # liegt der Weg hinter ihm, wendet er gleich hier
	weg_.append_array(o); return t * 1.18 + 1.0

## z = Merkzettel je Wagen, damit nie mehr als zwei Wege je Aufruf gesucht werden. vf = Tempo des Fluechtenden, von_d..bis_d = so weit vor ihm soll es sein,
## belegt = Orte, um die sich schon ein Kollege kuemmert. -> true, wenn alle Kandidaten durch sind (z.best: Zweig oder null, z.weg, z.luft = Sekunden Vorsprung)
func abfangen(w: Node, z: Dictionary, vf: float, vmax: float, belegt: Array, von_d: float, bis_d: float) -> bool:
	if not z.has("liste"):
		var l: Array = []
		for x in zweige:
			if not x.voraus or not x.auto and not (w.krad and w.netz._a_j.has_point(x.n)) or x.d < von_d or x.d > bis_d or x.p < 0.05: continue
			var g := x.p / (1.0 + absf(x.d - von_d) * 0.0012); for o: Vector2 in belegt: if o.distance_to(x.ort) < 70.0: g *= 0.12
			l.append([g, x])
		l.sort_custom(func(p: Array, q: Array) -> bool: return p[0] > q[0]); z.liste = l.slice(0, 8); z.i = 0; z.wert = 0.0; z.best = null
	for _i in 2:
		if z.i >= (z.liste as Array).size(): return true
		var e: Array = z.liste[z.i]; z.i += 1; var x: Zweig = e[1]; var t := fahrzeit(w, x.n, vmax); var luft := x.d / vf - t; if luft < 1.0: continue
		var g: float = e[0] * (1.0 if luft < 22.0 else 0.7); if g > float(z.wert): z.wert = g; z.best = x; z.weg = weg_; z.luft = luft
	return z.i >= (z.liste as Array).size()

# ================================================================ Suchen
## Wo ist er jetzt wahrscheinlich? t = Sekunden seit dem letzten Blick. Gibt die beste noch nicht abgesuchte Kreuzung fuer diesen Wagen
func suchziel(w: Node, t: float, vf: float, belegt: Array, nie := {}) -> Zweig:
	var best: Zweig = null; var bg := 0.0; var weit := 12.0 + vf * t; var breit := 60.0 + weit * 0.55; var m: Vector2 = w.mitte()
	for x in zweige:
		if nie.has(x.n) or not x.auto and not (w.krad and w.netz._a_j.has_point(x.n)): continue
		var e := (x.d - weit) / breit; var g := (2.0 if not x.auto else 1.0) * x.p * (exp(-e * e) + 0.30 * exp(-x.d / 160.0)) * (1.0 - x.such) / (1.0 + m.distance_to(x.ort) * 0.006)
		for o: Vector2 in belegt: if o.distance_to(x.ort) < 90.0: g *= 0.15
		if g > bg: bg = g; best = x
	return best
## Kreuzungen im Blick eines Wagens sind abgesucht
func abgesucht(m: Vector2, weit := 34.0) -> void:
	for x in zweige: if x.such < 1.0 and x.ort.distance_squared_to(m) < weit * weit: x.such = 1.0; _alt_such[x.n] = 1.0
func neu_suchen() -> void:
	_alt_such.clear(); for x in zweige: x.such = 0.0
## Geht hier ein Weg ab, auf dem kein Auto faehrt? Dorthin schaut der Wagen, waehrend er wartet
func schlupfloch(n: int) -> Vector2:
	for k: Kante in an.get(n, []): if not k.auto or k.art >= 2: return ab_richtung(k, n)
	return Vector2.ZERO
func strassenname(n: int) -> String:
	for k: Kante in an.get(n, []): if k.name != "": return k.name
	return ""
func name_bei(p: Vector2, ri: Vector2) -> String:
	var l := lage(p, ri); if l.is_empty(): return ""
	return (l.k as Kante).name if (l.k as Kante).name != "" else strassenname(l.ziel)
