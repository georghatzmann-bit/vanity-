extends RefCounted
## ZUHAUSE (0.2.3): das Haus, das man sich auf der Karte ausgesucht hat, und die Garage direkt daneben. Online startet man dort, Bestelltes kommt dorthin, "Zur Garage" fuehrt dorthin.
##   da() · setze(nr) · name_() Strasse, nie eine Hausnummer · mit_garage() · ort() Punkt vor dem Tor · platz(i) wo ein Moped steht (i = der wievielte freie Platz) · anmelden() Zone vor dem Tor
## Im Spielstand steht nur die Nummer des Hauses (state.zuhause.haus). Die Liste der waehlbaren Haeuser rechnet tools/bake_haeuser.py aus: Garage hoechstens 15 m weg, frei anfahrbar, sonst ein Stellplatz vor der Haustuer.
const LISTE := "res://data/haeuser.json"
const ZONE := "zuhause"
enum {NR, X, Z_, STR, GARAGE, TX, TZ, TW}
static var _l: Array = []; static var _nach := {}
static func liste() -> Array:
	if _l.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(LISTE)); if d is Array: _l = d
		for h: Array in _l: _nach[int(h[NR])] = h
	return _l
static func haus() -> Array:
	var z: Variant = Game.eigen("zuhause"); if not z is Dictionary or not (z.get("haus") is float or z.get("haus") is int): return []
	liste(); return _nach.get(int(z.haus), [])
static func da() -> bool: return not haus().is_empty()
static func gibt(nr: int) -> bool: liste(); return _nach.has(nr)
static func setze(nr: int) -> bool:
	if not gibt(nr): return false
	Game.eigen_setzen("zuhause", {haus = nr}); anmelden(); return true
static func name_(h := haus()) -> String: return str(h[STR]) if h.size() > STR else ""
static func mit_garage(h := haus()) -> bool: return h.size() > GARAGE and int(h[GARAGE]) == 1
## Richtung vom Tor weg
static func _raus(h: Array) -> Vector2: return Vector2(sin(float(h[TW])), cos(float(h[TW])))
static func ort(h := haus()) -> Vector2: return Vector2(h[TX], h[TZ]) + _raus(h) * 2.6 if h.size() > TW else Vector2.INF
## [Punkt, Richtung] fuers Moped: Nase zur Strasse. Steht da schon jemand, eins weiter vorn
static func platz(belegt: Array = [], h := haus()) -> Array:
	if h.size() <= TW: return []
	var t := Vector2(h[TX], h[TZ]); var r := _raus(h); var p := t + r * 2.6
	for s: float in [2.6, 4.7]: p = t + r * s; if not belegt.any(func(q: Vector2) -> bool: return q.distance_to(p) < 1.6): break
	return [p, wrapf(float(h[TW]) + PI, -PI, PI)]
## Wo gerade andere stehen (online)
static func andere() -> Array:
	var n := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("net"); var o := []; if n == null or not n.get("players") is Dictionary: return o
	for nr: int in n.players: var k: Variant = n.players[nr].get("knoten"); if is_instance_valid(k) and (k as Node3D).is_inside_tree(): o.append(Vector2(k.global_position.x, k.global_position.z))
	return o
static func _orte() -> Node:
	var w: Variant = Game.world; var lm: Variant = w.sys.get("landmarks") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	return lm if is_instance_valid(lm) and lm.has_method("ort_setzen") else null
## Zone vor dem Tor: dort geht mit F die eigene Garage auf (ui.gd ZONEN)
static func anmelden() -> void:
	var lm := _orte(); if lm == null: return
	if not da(): return
	var p := ort(); var v := Vector3(p.x, Geo.height(p.x, p.y) + .05, p.y); lm.ort_setzen(ZONE, "Deine Garage", v, 4.5, Transform3D(Basis(Vector3.UP, float(haus()[TW])), v))
