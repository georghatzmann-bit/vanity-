extends RefCounted
## Gemeinsame Buehne fuer dev/ui_studio.gd (Bilder) und dev/test_ui.gd (Pruefung): Ersatz-Moped, Geld-Module, Oberflaeche. Sichert Spielstand und Einstellungen und legt sie danach zurueck.
const Zustand := preload("res://scripts/bike/bike_state.gd")
class Pannen extends Node:
	var l := []; var tat := {}; var ein := {}; var rabatt := 0.0; var fest := false; var geholt := 0          ## fest = das Moped faehrt nicht mehr
	func aktion() -> Dictionary: return tat
	func einfahren(_m := "") -> Dictionary: return ein
	func anzeige() -> Array: return l
	func defekte(_m := "") -> Array: return []
	func kosten_abschleppen() -> int: return 35
	func liegen() -> bool: return fest
	func laeuft() -> bool: return true
	func abschleppen() -> bool: geholt += 1; return true
	func notreparatur(_i: String) -> bool: return true
class Puppe extends Node3D:
	var st: RefCounted = Zustand.new(); var visual: Node3D = null; var cfg := {}; var remote := false; var nitro_fill := .7; var pitch_bal := 0.0; var klemmer := 0.0; var verschleiss := Pannen.new(); var gesperrt := false; var ziel := Vector3.INF
	func _init() -> void: add_child(verschleiss)
	func setup(c: Dictionary) -> void: cfg = c
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; ziel = p
	func reset_upright() -> void: pass
	func set_input_enabled(b: bool) -> void: gesperrt = not b
var t: SceneTree; var g: Node; var ev: Node; var geo: Node; var ui: CanvasLayer; var p: Puppe; var j: Node; var eco: Node; var _alt := {}
func _init(baum: SceneTree) -> void:
	t = baum; g = t.root.get_node("Game"); ev = t.root.get_node("Events"); geo = t.root.get_node("Geo"); for f: String in [g.SAVE, g.SETTINGS]: _alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	g.state = g.new_state(); g.state.start = {moped = "s51", schild = "klein", alt = false}; g.settings = g.default_settings(); g.settings.hilfe_gefragt = true; g.state.money = 1240; g.state.km = 84.3; g.state.stats = {wheelie_m = 1340.0, top = 74.0, kombo = 5200}; g.in_menu = true; load("res://scripts/core/input_setup.gd").setup()
	p = Puppe.new(); p.cfg = g.config(); t.root.add_child(p); g.player = p; p.global_position = Vector3(-104, geo.height(-104, 690), 690)
	eco = load("res://scripts/career/economy.gd").new(); t.root.add_child(eco); j = load("res://scripts/jobs/jobs.gd").new(); t.root.add_child(j); j.build(null)
	ui = load("res://scripts/ui/ui.gd").new(); t.root.add_child(ui)
	ev.request_pause.connect(func(an: bool) -> void: t.paused = an)
func zurueck() -> void:
	t.paused = false; for f: String in _alt:
		if _alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(_alt[f]); d.close()
func bilder(n: int) -> void: for i in n: await t.process_frame
func warte(s: float) -> void: await t.create_timer(s, true, false, true).timeout
## Stelle auf einer Strasse, Blick entlang
func stelle(x: float, z: float) -> void:
	var S := preload("res://scripts/jobs/strecke.gd"); var h := S.halt(Vector2(x, z), 90.0); var o: Vector2 = h.ort; p.teleport(Vector3(o.x, S.hoehe(o), o.y), atan2(-h.dir.x, -h.dir.y))
func auftrag() -> Dictionary: return {id = "x", titel = "Döner für die Nachtschicht", hinweis = "Bring die Tüte zur Tankstelle", text = "", symbol = "doener", farbe = Color("#ffb020"), lohn = 24, ziel = Vector2(412, -1208), ziel_name = "Esso", schritt = 2, schritte = 3, zeit_rest = 96.0, zeit = 200.0, zustand = .86, geladen = true, waerme = .7, quelle = "jobs", sterne = 4}
