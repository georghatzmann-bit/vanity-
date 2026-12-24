extends Node
## Autoload "Game": Spielstand, Einstellungen, Teilekatalog.
const SAVE := "user://spielstand.json"
const SETTINGS := "user://einstellungen.json"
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
	state = _load(SAVE, {})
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

func _load(path: String, def: Dictionary) -> Dictionary:
	if not FileAccess.file_exists(path): return def
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary: return def
	for k in def: if not d.has(k): d[k] = def[k]
	return d
func _store(path: String, d: Dictionary) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE); if f == null: return
	f.store_string(JSON.stringify(d)); f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path))
