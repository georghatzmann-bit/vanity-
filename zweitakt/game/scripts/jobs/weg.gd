extends RefCounted
## WEG ZUM ZIEL auf den Strassen: eine Stelle fuer Auftraege, Missionen, Wetten und eigene Ziele.
##   takt(hier, ziel, dt) -> PackedVector2Array    kuerzester Weg, faengt immer bei dir an · rest = Meter auf der Strasse · leer()
## Gesucht wird nur, wenn das Ziel ein anderes ist oder du abgebogen bist, hoechstens alle RUHE Sekunden (eine Suche: 1 bis 5 ms). Sonst wird die Linie nur gekuerzt.
const Strecke := preload("res://scripts/jobs/strecke.gd")
const AB := 20.0                           ## m neben der Linie = abgebogen
const RUHE := 2.5
const VORAUS := 140.0                      ## so weit nach vorn darf die Stelle auf der Linie springen
var linie := PackedVector2Array()
var rest := 0.0
var gesucht := 0                           ## Zahl der Suchen (Messung)
var _p := PackedVector2Array(); var _r := PackedFloat32Array(); var _z := Vector2.INF; var _i := 0; var _uhr := 0.0; var _neben := 0.0; var _punkt := Vector2.ZERO; var _abst := 0.0; var _stand := 0.0

func leer() -> void: linie = PackedVector2Array(); rest = 0.0; _p = PackedVector2Array(); _z = Vector2.INF; _uhr = 0.0; _neben = 0.0
func takt(hier: Vector2, ziel: Vector2, dt: float) -> PackedVector2Array:
	_uhr = maxf(0.0, _uhr - dt); if ziel == Vector2.INF: leer(); return linie
	if ziel != _z or _p.size() < 2: _suche(hier, ziel)
	_folge(hier); _neben = _neben + dt if _abst > AB else 0.0
	if _neben > .3 and _uhr <= 0.0: _suche(hier, ziel); _folge(hier)
	linie = PackedVector2Array([_punkt]); linie.append_array(_p.slice(_i + 1)); if linie.size() < 2: linie.append(_z)
	var luft := hier.distance_to(ziel); rest = luft if luft < 25.0 and _abst + _stand < 60.0 else maxf(luft, _abst + _stand); return linie
func _suche(hier: Vector2, ziel: Vector2) -> void:
	gesucht += 1; _z = ziel; _uhr = RUHE; _neben = 0.0; _i = 0; _p = Strecke.route(hier, ziel).pts; if _p.size() < 2: _p = PackedVector2Array([hier, ziel])
	_r.resize(_p.size()); _r[-1] = 0.0; for i in range(_p.size() - 2, -1, -1): _r[i] = _r[i + 1] + _p[i].distance_to(_p[i + 1])
	_stand = _r[0]; _punkt = _p[0]
## Stelle auf der Linie, wo du gerade bist: nur nach vorn, und weit nach vorn nur, wenn es dort klar naeher ist (Schleifen, Auffahrten, Kreuzungen)
func _folge(hier: Vector2) -> void:
	var b := INF; var j := _i; var ab := _stand; var pt := _punkt
	for i in range(_i, _p.size() - 1):
		if ab - _r[i] > VORAUS: break
		var q := Geometry2D.get_closest_point_to_segment(hier, _p[i], _p[i + 1]); var e := hier.distance_to(q); var k := e + .12 * maxf(0.0, ab - _r[i + 1] - q.distance_to(_p[i + 1]))
		if k < b: b = k; j = i; pt = q; _abst = e
	_i = j; _punkt = pt; _stand = _r[_i + 1] + pt.distance_to(_p[_i + 1])
