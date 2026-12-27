extends RefCounted
## WEGE FUER FABIAN UND SEINEN HUND (data/fabian_wege.json, gerechnet von tools/fabian_wege.py aus der echten Kollision der Stadt).
##   laden()                          einmal, 40 ms · da = fertig
##   lang · punkt(s) -> Vector2 · richtung(s) -> Vector2 · naechste(p) -> s        die Runde (geschlossen, s in Metern, laeuft ueber das Ende hinaus weiter)
##   frei(p) -> bool · bei(p, weit) -> naechste freie Stelle oder INF · sicht(a, b)  gerader Weg ohne Ecke dazwischen
##   pfad(a, b) -> PackedVector2Array  geglaettet, leer = kein Weg. Der Hund kommt nie auf eine Fahrbahn: Dort ist das Gitter zu
##   ecken                            ruhige Stellen zum Verstecken
const DATEI := "res://data/fabian_wege.json"
var da := false; var runde := PackedVector2Array(); var ecken := PackedVector2Array(); var lang := 0.0
var _a := AStarGrid2D.new(); var _x := 0.0; var _z := 0.0; var _ze := .5
func laden() -> void:
	if da: return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATEI)); for q: Array in j.runde: runde.append(Vector2(q[0], q[1]))
	for q: Array in j.ecken: ecken.append(Vector2(q[0], q[1]))
	lang = float(runde.size()); var g: Dictionary = j.gitter; _x = g.x; _z = g.z; _ze = g.zelle
	_a.region = Rect2i(0, 0, int(g.nx), int(g.nz)); _a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; _a.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE; _a.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE; _a.update(); _a.fill_solid_region(_a.region, true)
	for z in g.zeilen.size():
		var l: Array = g.zeilen[z]
		for i in range(0, l.size(), 3):
			var r := Rect2i(int(l[i]), z, int(l[i + 1]), 1); _a.fill_solid_region(r, false); if int(l[i + 2]) > 1: _a.fill_weight_scale_region(r, float(l[i + 2]))
	da = true
func _zelle(p: Vector2) -> Vector2i: return Vector2i(floori((p.x - _x) / _ze), floori((p.y - _z) / _ze))
func _ort(c: Vector2i) -> Vector2: return Vector2(_x + (c.x + .5) * _ze, _z + (c.y + .5) * _ze)
func punkt(s: float) -> Vector2: s = fposmod(s, lang); var i := int(s); return runde[i].lerp(runde[(i + 1) % runde.size()], s - i)
func richtung(s: float) -> Vector2: return (punkt(s + .8) - punkt(s - .8)).normalized()
func naechste(p: Vector2) -> float:
	var b := 0; var d := INF
	for i in runde.size():
		var e := runde[i].distance_squared_to(p); if e < d: d = e; b = i
	return float(b)
func frei(p: Vector2) -> bool: var c := _zelle(p); return _a.region.has_point(c) and not _a.is_point_solid(c)
func bei(p: Vector2, weit := 4.0) -> Vector2:
	if frei(p): return p
	var c := _zelle(p); var b := Vector2.INF; var d := weit * weit; var n := ceili(weit / _ze)
	for y in range(c.y - n, c.y + n + 1): for x in range(c.x - n, c.x + n + 1):
		var q := Vector2i(x, y); if not _a.region.has_point(q) or _a.is_point_solid(q): continue
		var e := _ort(q).distance_squared_to(p); if e < d: d = e; b = _ort(q)
	return b
func sicht(a: Vector2, b: Vector2) -> bool:
	var l := a.distance_to(b); var n := ceili(l / .2); var q := (b - a).orthogonal().normalized() * .16
	for i in n + 1:
		var p := a.lerp(b, float(i) / maxi(n, 1)); if not frei(p + q) or not frei(p - q): return false
	return true
func pfad(a: Vector2, b: Vector2) -> PackedVector2Array:
	a = bei(a); b = bei(b, 6.0); if a == Vector2.INF or b == Vector2.INF: return PackedVector2Array()
	var w := _a.get_id_path(_zelle(a), _zelle(b)); if w.is_empty(): return PackedVector2Array()
	var roh := PackedVector2Array([a]); for i in range(1, w.size() - 1): roh.append(_ort(w[i]))
	roh.append(b); var o := PackedVector2Array([a]); var i := 0
	while i < roh.size() - 1:                                                                       # Ecken abschneiden: so weit geradeaus wie moeglich
		var k := mini(i + 40, roh.size() - 1); while k > i + 1 and not sicht(roh[i], roh[k]): k -= 1
		o.append(roh[k]); i = k
	return o
static func laenge(w: PackedVector2Array) -> float:
	var l := 0.0; for i in w.size() - 1: l += w[i].distance_to(w[i + 1])
	return l
static func auf(w: PackedVector2Array, s: float) -> Vector2:          ## Punkt nach s Metern
	for i in w.size() - 1:
		var d := w[i].distance_to(w[i + 1]); if s <= d: return w[i].lerp(w[i + 1], s / maxf(d, .001))
		s -= d
	return w[-1] if w.size() else Vector2.INF
