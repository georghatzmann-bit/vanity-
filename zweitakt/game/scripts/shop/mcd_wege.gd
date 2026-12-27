extends RefCounted
## WEGE IM SCHNELLRESTAURANT fuer Gaeste und Bedienung: ein Netz mit 12,5-cm-Feldern aus den Koerpern in mcd_plaetze.json, dazu bewegliche Hindernisse (Spieler, Stuehle, andere Leute).
## Alles lokal wie im Plan (Vector2 x entlang der Front, y nach hinten).
##   baue(schritte) -> bool            liest das Netz in Haeppchen, true = fertig
##   pfad(von, nach, ohne) -> PackedVector2Array   geglaettet, erster Punkt = von, letzter = nach; leer = kein Weg. ohne = [Namen], die gerade nicht zaehlen (man selbst)
##   sperre(wer, ort, r) · frei(wer)   Hindernis setzen, verschieben, wegnehmen
##   frei_bei(ort, ohne) -> bool · abstand(ort) -> m bis zum naechsten festen Koerper (hoechstens .8)
##   leute[name] = ort (jedes Bild selbst eintragen, wer steht oder geht) · takt() macht daraus und aus Spielern und Stuehlen alle halbe Sekunde Sperren · steht_da(ort, richtung, ich) -> Name | "" wer im Weg steht
##   Lauf = ein Weg mit runden Ecken: neu(punkte) · punkt(s) · richtung(s) · lang
const F := .125; const R := .25; const NX := 152; const NY := 98
var mcd: Node = null
var fertig := false
var _netz := AStarGrid2D.new(); var _fest := PackedByteArray(); var _nah := PackedFloat32Array(); var _bew := PackedByteArray(); var _wer := {}; var _i := 0; var _kisten: Array = []

var leute := {}; var _takt := 0
class Lauf extends RefCounted:
	var p := PackedVector2Array(); var l := PackedFloat32Array(); var lang := 0.0
	static func neu(q: PackedVector2Array, rund := .32) -> Lauf:
		var o := Lauf.new(); if q.is_empty(): return o
		o.p.append(q[0])
		for i in range(1, q.size() - 1):
			var a := q[i - 1] - q[i]; var b := q[i + 1] - q[i]; var r := minf(rund, minf(a.length(), b.length()) * .48); var A := q[i] + a.normalized() * r; var B := q[i] + b.normalized() * r
			for k in 6: var t := k / 5.0; o.p.append(A.lerp(q[i], t).lerp(q[i].lerp(B, t), t))
		if q.size() > 1: o.p.append(q[-1])
		o.l.append(0.0)
		for i in range(1, o.p.size()): o.lang += o.p[i].distance_to(o.p[i - 1]); o.l.append(o.lang)
		return o
	func punkt(s: float) -> Vector2:
		if p.size() < 2: return p[0] if p.size() == 1 else Vector2.ZERO
		var i := clampi(l.bsearch(s), 1, p.size() - 1); return p[i - 1].lerp(p[i], clampf((s - l[i - 1]) / maxf(l[i] - l[i - 1], .0001), 0.0, 1.0))
	func richtung(s: float, voraus := .22) -> Vector2: var d := punkt(minf(s + voraus, lang)) - punkt(maxf(minf(s, lang - .04), 0.0)); return d.normalized() if d.length() > .001 else Vector2.ZERO

func takt() -> void:
	var j := Time.get_ticks_msec(); if j - _spt > 90: _spt = j; _spieler()
	if j - _takt < 480: return
	_takt = j
	for n: String in leute: sperre(n, leute[n], .44)
	for n: String in _wer.keys(): if not leute.has(n) and not n.begins_with("stuhl"): frei(n)
	_stuhl_o.resize(mcd.orte.stuehle.size())
	for i in _stuhl_o.size():
		var x: Transform3D = mcd.stuhl_jetzt(i + 1); var o: Vector2 = mcd.lokal(x.origin); var raus: bool = x.origin.distance_squared_to(mcd.stuhl(i + 1).origin) > .003          # herausgezogen: mehr Platz lassen, vor allem hinter der Lehne
		_stuhl_o[i] = o; sperre("stuhl%d" % (i + 1), mcd.lokal(x * Vector3(0, 0, .07)) if raus else o, .42 if raus else .36)
var _stuhl_o := PackedVector2Array()
## Abstand zum naechsten Stuhl, wie er gerade steht (luft() kennt nur, was fest ist)
func stuhl_luft(o: Vector2) -> float:
	var l := 9.0
	for s in _stuhl_o: l = minf(l, s.distance_to(o) - .22)
	return l
var _spt := -9999
## Wer sitzt, steht keinem im Weg und zaehlt hier nicht
func _spieler() -> void:
	for n: String in leute.keys(): if n.begins_with("spieler"): leute.erase(n)
	var z: Node = mcd.get_tree().get_first_node_in_group("zufuss"); if z is Node3D and z.get("aktiv") and mcd.innen(z.global_position) and not (z.get("sitz") != null and z.sitz.an() and z.sitz.phase in ["setzt", "sitzt"]): leute["spieler"] = mcd.lokal(z.global_position)
	for m: Node in mcd.get_tree().get_nodes_in_group("mitspieler"): if m.has_method("ort") and m.get("fuss") and m.fuss.an and mcd.innen(m.ort()) and not (m.fuss.get("sitzt") != null and int(m.fuss.sitzt._d.get("f", 0)) in [2, 3]): leute["spieler%d" % m.get_instance_id()] = mcd.lokal(m.ort())
func steht_da(ort: Vector2, r: Vector2, ich: String, weit := .95) -> String:
	for n: String in leute:
		if n == ich: continue
		var d: Vector2 = leute[n] - ort; var v := d.dot(r); if v > .05 and v < weit and absf(d.cross(r)) < .46: return n
	return ""

func _init() -> void: _netz.region = Rect2i(0, 0, NX, NY); _netz.cell_size = Vector2(F, F); _netz.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; _netz.update(); _fest.resize(NX * NY); _bew.resize(NX * NY); _nah.resize(NX * NY); _nah.fill(.8)
func baue(schritte := 999) -> bool:
	if fertig: return true
	if _kisten.is_empty():
		for k: Array in mcd.orte.koerper: if float(k[4]) < 1.7 and float(k[5]) > .06: _kisten.append(k)
		for t: Dictionary in mcd.orte.tische: _kisten.append([float(t.mitte[0]) - float(t.masse[0]) * .5, float(t.mitte[0]) + float(t.masse[0]) * .5, float(t.mitte[1]) - float(t.masse[1]) * .5, float(t.mitte[1]) + float(t.masse[1]) * .5])
	while _i < _kisten.size() and schritte > 0:
		var k: Array = _kisten[_i]; _i += 1; schritte -= 1; var x0 := float(k[0]); var x1 := float(k[1]); var y0 := float(k[2]); var y1 := float(k[3])
		for y in range(maxi(0, int((y0 - .8) / F)), mini(NY, int((y1 + .8) / F) + 2)):
			for x in range(maxi(0, int((x0 - .8) / F)), mini(NX, int((x1 + .8) / F) + 2)):
				var px := x * F; var py := y * F; var d := Vector2(maxf(maxf(x0 - px, px - x1), 0.0), maxf(maxf(y0 - py, py - y1), 0.0)).length(); var i := y * NX + x
				if d < _nah[i]: _nah[i] = d
	if _i < _kisten.size(): return false
	var r: Array = mcd.orte.raum
	for y in NY: for x in NX:
		var i := y * NX + x; var p := Vector2(x, y) * F; var zu := _nah[i] < R - .01 or p.x < float(r[0]) or p.x > float(r[1]) or p.y < float(r[2]) - .5 or p.y > float(r[3]); if p.y < .3 and absf(p.x - 4.9) > .72: zu = true
		_fest[i] = 1 if zu else 0
		if zu: _netz.set_point_solid(Vector2i(x, y))
		else: _netz.set_point_weight_scale(Vector2i(x, y), 1.0 + maxf(0.0, .55 - _nah[i]) * 5.0)
	fertig = true; return true

func _c(p: Vector2) -> Vector2i: return Vector2i((p / F).round()).clamp(Vector2i.ZERO, Vector2i(NX - 1, NY - 1))
func _zu(c: Vector2i) -> bool: var i := c.y * NX + c.x; return _fest[i] > 0 or _bew[i] > 0
func abstand(p: Vector2) -> float: var c := _c(p); return _nah[c.y * NX + c.x]
func sperre(wer: String, ort: Vector2, r := .45) -> void:
	var alt: Dictionary = _wer.get(wer, {}); if not alt.is_empty() and (alt.o as Vector2).distance_to(ort) < .04 and is_equal_approx(alt.r, r): return
	_feld(alt, -1); var d := {o = ort, r = r, z = []}; var c := _c(ort); var n := int(r / F) + 1
	for y in range(maxi(0, c.y - n), mini(NY, c.y + n + 1)):
		for x in range(maxi(0, c.x - n), mini(NX, c.x + n + 1)): if (Vector2(x, y) * F).distance_to(ort) < r: (d.z as Array).append(Vector2i(x, y))
	_wer[wer] = d; _feld(d, 1)
func frei(wer: String) -> void: if _wer.has(wer): _feld(_wer[wer], -1); _wer.erase(wer)
func _feld(d: Dictionary, um: int) -> void:
	for z: Vector2i in d.get("z", []):
		var i := z.y * NX + z.x; _bew[i] = maxi(0, _bew[i] + um); if _fest[i] == 0: _netz.set_point_solid(z, _bew[i] > 0)
func frei_bei(ort: Vector2, ohne: Array = []) -> bool:
	if _fest[_c(ort).y * NX + _c(ort).x] > 0: return false
	for w: String in _wer: if not w in ohne and (_wer[w].o as Vector2).distance_to(ort) < float(_wer[w].r): return false
	return true
func _naechste(p: Vector2) -> Vector2i:
	var c := _c(p); if not _zu(c): return c
	var b := Vector2i(-1, -1); var bd := INF; var b2 := b; var bd2 := INF
	for y in range(-9, 10): for x in range(-9, 10):
		var q := c + Vector2i(x, y); if q.x < 0 or q.y < 0 or q.x >= NX or q.y >= NY or _zu(q): continue
		var d := (Vector2(q) * F).distance_to(p); if d < bd2: bd2 = d; b2 = q
		if d < bd and gerade(p, Vector2(q) * F): bd = d; b = q
	return b if b.x >= 0 else b2
## Abstand zum naechsten Tisch oder Moebel, genau
func luft(o: Vector2) -> float:
	var l := 9.0
	for k: Array in _kisten: l = minf(l, Vector2(maxf(maxf(float(k[0]) - o.x, o.x - float(k[1])), 0.0), maxf(maxf(float(k[2]) - o.y, o.y - float(k[3])), 0.0)).length())
	return l
## Aus einer engen Stelle (dicht am Tisch) gerade heraus, nicht ueber die Tischecke
func gerade(a: Vector2, b: Vector2) -> bool:
	var m := minf(luft(a), .16) - .02
	for i in range(1, 6): if luft(a.lerp(b, i / 5.0)) < m: return false
	return true
func pfad(von: Vector2, nach: Vector2, ohne: Array = []) -> PackedVector2Array:
	if not fertig: baue()
	for w: String in ohne: if _wer.has(w): _feld(_wer[w], -1)
	var a := _naechste(von); var b := _naechste(nach); var o := PackedVector2Array()
	if a.x >= 0 and b.x >= 0:
		var P := _netz.get_point_path(a, b)
		if not P.is_empty():
			if _zu(_c(von)): P.insert(0, von)
			else: P[0] = von
			if P.size() < 2 or _zu(_c(nach)): P.append(nach)
			else: P[-1] = nach
			var i := 0
			while i < P.size():
				o.append(P[i]); var j := mini(P.size() - 1, i + 48)
				while j > i + 1 and not _sicht(P[i], P[j]): j -= 1
				i = j if i < P.size() - 1 else P.size()
	for w: String in ohne: if _wer.has(w): _feld(_wer[w], 1)
	return o
func _sicht(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / .07) + 1
	for i in range(1, n): if _zu(_c(a.lerp(b, float(i) / n))): return false
	return true
static func laenge(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size() - 1: s += p[i].distance_to(p[i + 1])
	return s
