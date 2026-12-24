extends Node
## Autoload "Game": Spielstand, Einstellungen, Teilekatalog.
const SAVE := "user://spielstand.json"
const SETTINGS := "user://einstellungen.json"
const SICHERUNG := SAVE + ".bak"           ## der Spielstand davor: gilt, wenn die Datei kaputt ist
const KAPUTT := SAVE + ".kaputt"           ## unlesbare Datei, nur zum Nachsehen aufgehoben
var catalog: Dictionary                    ## data/parts.json (Schema siehe docs/ARCHITEKTUR.md)
var state := {}
var settings := {}
var player: Node3D = null                  ## aktuelles Bike (scripts/bike/bike.gd)
var world: Node3D = null
var camera: Camera3D = null
var in_menu := true

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists("res://data/parts.json"): catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json"))
	settings = _load(SETTINGS, default_settings())
	state = _heile(_lade_stand())
	if state.is_empty(): leer()
	else: state.merge(new_state())                    # aeltere Spielstaende bekommen neue Felder

func default_settings() -> Dictionary:
	return {preset = "hoch", stufe_auto = false, vsync = true, fov = 72.0, render_scale = 1.0, fullscreen = true, vol_master = .9, vol_engine = .9, vol_music = .55, vol_fx = .9, vol_ui = .8, camera = "verfolger", assist = .6, shake = .7, motion_blur = true, name = "Fahrer", metric = true, keys = {}, traffic = .7,
		auto_shift = true, kupplung_echt = false, stuntkamera = false, ruhiger_horizont = false, kamera_ansichten = ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]}

func new_state() -> Dictionary:
	return {version = 1, money = 150, bikes = {s51 = stock_config("s51")}, current = "s51", passenger = false, km = 0.0, stats = {wheelie_m = 0.0, wheelie_s = 0.0, flips = 0, top = 0.0, crashes = 0, air_s = 0.0}, missions = {}, found = [], hour = 15.0, weather = "klar", pos = [], owned = {s51 = {}}}

func stock_config(bike: String) -> Dictionary:
	var c := {bike = bike, parts = {}, colors = {}}
	if catalog.has("bikes") and catalog.bikes.has(bike): c.parts = catalog.bikes[bike].stock.duplicate(); c.colors = catalog.bikes[bike].colors.duplicate()
	return c

## Platzhalter ohne Spielstand (Menue): Module duerfen Game.state immer lesen; wird nie gespeichert.
func leer() -> void: state = new_state(); state.frisch = true
func has_save() -> bool: return not state.is_empty() and not state.get("frisch", false)
func config() -> Dictionary: return state.bikes[state.current]
func start_new() -> void: state = new_state(); save()
var fluechtig := false                     ## Selbsttest: nichts auf die Platte schreiben
func save() -> void:
	if has_save() and not fluechtig: _store(SAVE, state)
func save_settings() -> void: if not fluechtig: _store(SETTINGS, settings)

func add_money(d: int) -> void:
	state.money = maxi(0, int(state.money) + d); Events.money_changed.emit(int(state.money), d)
func pay(cost: int) -> bool:
	if int(state.money) < cost: return false
	add_money(-cost); return true
func part(id: String) -> Dictionary:
	for p in catalog.get("parts", []): if p.id == id: return p
	return {}

## Spielstand lesen. Laesst sich die Datei nicht lesen (Absturz oder Stromausfall beim Speichern), gilt die Sicherung.
func _lade_stand() -> Dictionary:
	var d := _load(SAVE, {}); if not d.is_empty(): return d
	if FileAccess.file_exists(SAVE): push_warning("Spielstand unlesbar, die Sicherung gilt"); DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE), ProjectSettings.globalize_path(KAPUTT))
	return _load(SICHERUNG, {})

static func _zahl(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x))
static func _passt(x: Variant, muster: Variant) -> bool: return _zahl(x) if muster is float or muster is int else typeof(x) == typeof(muster)
## Alte oder beschaedigte Spielstaende so herrichten, dass jedes Modul damit rechnen kann. Alles Brauchbare bleibt.
func _heile(s: Dictionary) -> Dictionary:
	if s.is_empty() or not catalog.has("bikes"): return s
	var n := new_state(); for k: String in n: if not s.has(k) or not _passt(s[k], n[k]): s[k] = n[k]
	for k: String in n.stats: if not _passt(s.stats.get(k), n.stats[k]): s.stats[k] = n.stats[k]
	s.money = maxi(0, int(s.money)); s.km = maxf(0.0, float(s.km)); s.hour = fposmod(float(s.hour), 24.0)
	if not (s.pos.size() == 3 and s.pos.all(func(x: Variant) -> bool: return _zahl(x) and absf(float(x)) < 20000.0)): s.pos = []
	var teile := {}; for p: Dictionary in catalog.get("parts", []): teile[p.id] = p.slot
	for id: Variant in s.bikes.keys():
		if not catalog.bikes.has(id) or not s.bikes[id] is Dictionary: s.bikes.erase(id); continue
		var c: Dictionary = s.bikes[id]; var serie := stock_config(id); c.bike = id
		for f: String in ["parts", "colors"]:
			if not c.get(f) is Dictionary: c[f] = serie[f]
			for k: Variant in c[f].keys(): if not c[f][k] is String: c[f].erase(k)
			for k: String in serie[f]: if not c[f].has(k): c[f][k] = serie[f][k]
		for k: Variant in c.parts.keys():
			if not serie.parts.has(k): c.parts.erase(k)
			elif teile.get(c.parts[k], "") != k: c.parts[k] = serie.parts[k]          # Teil gibt es nicht (mehr): Serienteil
		for k: String in ["setup", "design", "kennzeichen", "zulassung", "zustand", "pannen"]: if c.has(k) and not c[k] is Dictionary: c.erase(k)
	if s.bikes.is_empty(): s.bikes = n.bikes
	if not s.bikes.has(s.current): s.current = s.bikes.keys()[0]
	for id: Variant in s.owned.keys(): if not s.owned[id] is Dictionary: s.owned.erase(id)
	for id: String in s.bikes: if not s.owned.has(id): s.owned[id] = {}
	return s

func _load(path: String, def: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path): return def
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary: return def
	for k in def: if not d.has(k): d[k] = def[k]
	return d
func _store(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE); if f == null: return
	var ganz := f.store_string(JSON.stringify(d)) and f.get_error() == OK; f.close(); if not ganz: return          # Platte voll: lieber der alte Stand als ein halber
	if path == SAVE and FileAccess.file_exists(SAVE): DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE), ProjectSettings.globalize_path(SICHERUNG))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))
