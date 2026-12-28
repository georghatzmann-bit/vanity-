extends RefCounted
## DIE DRAG-STRECKEN. Gemessen wird entlang der Straßenmitte (die Straßen sind nie ganz gerade), Meter 0 ist die Startlinie.
##   mitte(ort)              Punkte der Straßenmitte, alle 2 m, von VOR Metern vor der Linie bis in den Auslauf
##   lage(ort, p) -> Vector2 (Meter ab Startlinie, Meter quer; rechts der Mitte ist plus)
##   punkt(ort, s, quer) · ri(ort, s)   Weltpunkt und Fahrtrichtung
##   quer_zeit(t0, s0, t1, s1, marke)   Zeit, zu der die Marke zwischen zwei Messungen überfahren wurde
const Strecke := preload("res://scripts/jobs/strecke.gd")
const DRAG := {
	"moensheimer": {name = "Mönsheimer Straße", von = Vector2(83, -467), nach = Vector2(267, -824), lang = [201, 402], wo = "Vom Ort raus Richtung Mönsheim."},
	"pforzheimer": {name = "Pforzheimer Straße", von = Vector2(-977, 126), nach = Vector2(-1160, -232), lang = [201, 402], wo = "Draußen im Westen, leicht bergauf."},
	"gewerbe": {name = "Mönsheimer Straße", von = Vector2(363, -1195), nach = Vector2(383, -1394), lang = [201], wo = "Beim Gewerbegebiet, nur die kurze Strecke.", titel = "Am Gewerbegebiet"}}
const VOR := 48                              ## so weit reicht die gemessene Mitte vor die Startlinie
const AUS := 210                             ## und so weit hinter das Ziel
const SPUR := [-1.45, 1.45]                  ## links, rechts
const AUFSTELLEN := 12.0                     ## Meter vor der Linie: hier wird warm gemacht
static var _m := {}

static func hole(ort: String) -> Dictionary: return DRAG.get(ort, DRAG.moensheimer)
static func titel(ort: String) -> String: var d := hole(ort); return str(d.get("titel", d.name))
static func ok(ort: String, lang: int) -> bool: return DRAG.has(ort) and lang in DRAG[ort].lang

static func mitte(ort: String) -> PackedVector2Array:
	if _m.has(ort): return _m[ort]
	var d := hole(ort); var geo: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Geo"); var von: Vector2 = d.von; var zu: Vector2 = d.nach; var r0 := (zu - von).normalized(); var L := von.distance_to(zu) + AUS; var st := []
	for i in geo.map.roads.size():                                             # nur diese eine Straße: Feldwege, die daneben einmünden, ziehen die Mitte sonst weg
		var r: Dictionary = geo.map.roads[i]; if str(r.get("n", "")) != str(d.name): continue
		for k in (r.p as Array).size() - 1:
			var t := Strecke.teil(i, k); if t.size() > 1 and minf(t[0].distance_to(von), t[-1].distance_to(von)) < L + 60.0: st.append(t)
	var o := PackedVector2Array(); var p := _dran(st, von); var r := r0; o.append(p)
	for i in int(VOR / 2.0): r = _weiter(st, o[0], -r if i > 0 else -r0, r0 * -1.0) * -1.0; o.insert(0, _dran(st, o[0] - r * 2.0))
	r = r0
	for i in int(L / 2.0): r = _weiter(st, o[-1], r, r0); o.append(_dran(st, o[-1] + r * 2.0))
	for n in 8: var alt := o.duplicate(); for i in range(1, o.size() - 1): o[i] = (alt[i - 1] + alt[i] * 2.0 + alt[i + 1]) * .25
	_m[ort] = _gleich(o, _naechster(o, von)); return _m[ort]
static func _weiter(st: Array, p: Vector2, r: Vector2, sonst: Vector2) -> Vector2: var q := _dran(st, p + r * 6.0) - p; return q.normalized() if q.length() > 2.0 and q.dot(sonst) > 0.0 else r
static func _dran(st: Array, p: Vector2) -> Vector2:
	var b := p; var bd := 81.0
	for t: PackedVector2Array in st:
		for i in t.size() - 1: var q := Geometry2D.get_closest_point_to_segment(p, t[i], t[i + 1]); var e := q.distance_squared_to(p); b = q if e < bd else b; bd = minf(bd, e)
	return b
static func _naechster(o: PackedVector2Array, p: Vector2) -> float:
	var bd := INF; var s := 0.0; var bs := 0.0
	for i in o.size() - 1: var q := Geometry2D.get_closest_point_to_segment(p, o[i], o[i + 1]); var e := q.distance_to(p); bs = s + o[i].distance_to(q) if e < bd else bs; bd = minf(bd, e); s += o[i].distance_to(o[i + 1])
	return bs
## gleiche Schritte von genau 2 m, so dass Punkt VOR/2 auf der Startlinie liegt
static func _gleich(o: PackedVector2Array, linie: float) -> PackedVector2Array:
	var w := PackedFloat32Array([0.0]); for i in o.size() - 1: w.append(w[-1] + o[i].distance_to(o[i + 1]))
	var a := PackedVector2Array(); var i := 0; var s := linie - VOR
	while s <= w[-1]:
		while i < o.size() - 2 and w[i + 1] < s: i += 1
		a.append(o[i] + (o[i + 1] - o[i]) * ((s - w[i]) / maxf(.001, w[i + 1] - w[i]))); s += 2.0
	return a

static func ri(ort: String, s: float) -> Vector2: var m := mitte(ort); var i := clampi(int((s + VOR) * .5), 1, m.size() - 3); return (m[i + 2] - m[i - 1]).normalized()
static func punkt(ort: String, s: float, quer := 0.0) -> Vector2:
	var m := mitte(ort); var x := clampf((s + VOR) * .5, 0.0, m.size() - 1.001); var i := int(x); var d := (m[i + 1] - m[i]).normalized(); return m[i].lerp(m[i + 1], x - i) + Vector2(-d.y, d.x) * quer
static func lage(ort: String, p: Vector2) -> Vector2:
	var m := mitte(ort); var r := (m[-1] - m[0]).normalized(); var g := int((p - m[0]).dot(r) * .5); var bd := INF; var o := Vector2(-999, 0)
	for i in range(clampi(g - 12, 0, m.size() - 2), clampi(g + 16, 1, m.size() - 1)):
		var a := m[i]; var d := m[i + 1] - a; var t := (p - a).dot(d) / maxf(.001, d.length_squared()); var tk := clampf(t, 0.0, 1.0); var q := a + d * tk; var e := q.distance_squared_to(p)
		if e < bd: bd = e; var n := Vector2(-d.y, d.x).normalized(); o = Vector2(-VOR + i * 2.0 + (t if i == 0 or i == m.size() - 2 else tk) * 2.0, (p - q).dot(n))
	return o
static func quer_zeit(t0: float, s0: float, t1: float, s1: float, marke: float) -> float: return t1 if s1 - s0 < .0001 else lerpf(t0, t1, clampf((marke - s0) / (s1 - s0), 0.0, 1.0))
## Halbe Fahrbahnbreite an einer Stelle (für das Gestell der Ampel am Rand)
static func rand_breite(ort: String, s: float) -> float: var n := Strecke.naechste(punkt(ort, s), 12.0); return float((Engine.get_main_loop() as SceneTree).root.get_node("Geo").map.roads[n.road].get("w", 7.0)) * .5 if not n.is_empty() else 3.5
