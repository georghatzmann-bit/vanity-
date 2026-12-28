extends Node3D
## BLITZER: nur noch EIN mobiler auf Stativ, und der ist selten da. Die Uhr des Rechners ist in Abschnitte von 15 Minuten geteilt: In etwa jedem vierten steht er an einer von sechs Stellen, sonst nirgends.
## So steht er bei allen in der Runde zur selben Zeit am selben Ort, ohne dass etwas uebers Netz geht. Taucht er auf oder verschwindet er, dann nie vor den Augen des Fahrers.
## Misst nur das Moped, nur in Fahrtrichtung. Ausloesen: Events.speed_camera(kmh, limit, strafe) - Strafe aus law/bussgeld.gd.
const Fz := preload("res://scripts/life/fahrzeug.gd")
const BLITZ := 128
var leben: Node = null
var kaesten: Array = []                        ## {n, pos: Vector2, d: Vector2, limit, knoten, licht, mobil}
var _pause := 0.0; var _letzt := -99.0; var _aus := 0.0; var _an: Dictionary = {}; var _geld: Script = null
var stellen: Array = []; var _wo := -1; var _uhr := 0.0; const ABSCHNITT := 900; const SELTEN := 4
signal geblitzt(kmh: float, limit: float, fine: int, name_: String)

func setup(l: Node) -> void:
	leben = l
	if ResourceLoader.exists("res://scripts/law/bussgeld.gd"): _geld = load("res://scripts/law/bussgeld.gd")
	stellen = l.netz.blitzer
## Welche Stelle ist im Abschnitt nr dran? -1 = heute steht nirgends einer
static func dran(nr: int, n: int) -> int: var h := absi(hash(["blitzer", nr])); return -1 if n <= 0 or h % SELTEN != 0 else (h / 64) % n
## Stellt das Stativ an Stelle i, -1 raeumt es weg
func stelle_auf(i: int) -> void:
	_wo = i; _aus = 0.0
	for e: Dictionary in kaesten: e.knoten.queue_free()
	kaesten.clear(); if i < 0 or i >= stellen.size(): return
	var b: Dictionary = stellen[i]; var d := Vector2(b.d[0], b.d[1]).normalized(); var k := Fz.new(); add_child(k); if not k.setup("blitzstativ", 2, 0, .3, false): k.queue_free(); return
	k.bits = 0; var e := {n = str(b.n), pos = Vector2(b.x, b.z), d = d, limit = float(b.limit), knoten = k, licht = null, mobil = true, alt = 0.0}; var li := SpotLight3D.new(); li.light_color = Color(1, .10, .06); li.light_energy = 0.0; li.spot_range = 34.0; li.spot_angle = 42.0; li.position = Vector3(0, 1.2, -.3); li.visible = false; k.add_child(li); e.licht = li; kaesten.append(e); _stelle(e)
func _sieht(i: int) -> bool:
	if i < 0 or i >= stellen.size() or not leben.verkehr or leben.verkehr.spieler.is_empty(): return false
	return (leben.verkehr.spieler.p as Vector2).distance_squared_to(Vector2(stellen[i].x, stellen[i].z)) < 160.0 * 160.0
func _stelle(e: Dictionary) -> void:
	var y: float = leben.netz.boden.ground_y(e.pos.x, e.pos.y) if leben.netz.boden else 0.0; var h: Vector2 = -(e.d as Vector2)      # Auge schaut dem Verkehr entgegen
	e.knoten.transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Vector3(e.pos.x, y, e.pos.y)); e.knoten.reset_physics_interpolation()

func _physics_process(dt: float) -> void:
	_pause -= dt; _uhr -= dt
	if _uhr <= 0.0:
		_uhr = 5.0; var w := dran(int(Time.get_unix_time_from_system()) / ABSCHNITT, stellen.size())
		if w != _wo and not _sieht(_wo) and not _sieht(w): stelle_auf(w)
	if _aus > 0.0:
		_aus -= dt; var x := _aus / .16; _an.licht.light_energy = 26.0 * maxf(x, 0.0)
		if _aus <= 0.0: _an.licht.visible = false; _an.knoten.bits = 0
	var sp: Dictionary = leben.verkehr.spieler if leben.verkehr else {}
	if sp.is_empty() or is_instance_valid(Game.fuss) and _pause <= 0.0 and Game.fuss.has_method("_im_rennen") and Game.fuss._im_rennen(): return          # im Rennen blitzt keiner
	for e: Dictionary in kaesten:
		var q: Vector2 = sp.p - e.pos
		if q.length_squared() > 2500.0: e.alt = 0.0; continue
		var s := q.dot(e.d); var quer := absf(q.dot(Vector2(-e.d.y, e.d.x))); var linie := -9.0      # Messlinie 9 m vor dem Kasten
		if e.alt < linie and s >= linie and quer < 9.5 and _pause <= 0.0:
			var v := (sp.v as Vector2).dot(e.d) * 3.6
			if v > e.limit + 3.0: _blitz(e, v)
		e.alt = s
func _blitz(e: Dictionary, v: float) -> void:
	_pause = 3.0; _an = e; _aus = .16; e.licht.visible = true; e.licht.light_energy = 26.0; e.knoten.bits = BLITZ; var f: int = _geld.blitzer(v, e.limit) if _geld else int(20 + maxf(0.0, v - e.limit - 10.0) * 4.0); Events.speed_camera.emit(v, e.limit, f); geblitzt.emit(v, e.limit, f, e.n)
	if leben.police and leben.police.has_method("melden") and v > e.limit + 25.0: leben.police.melden("blitzer", "Zu schnell geblitzt", 1)
