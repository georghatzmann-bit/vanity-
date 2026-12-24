extends Node
## Spielablauf: Start -> Laden -> Menue ueber laufender Stadt -> Fahrt. Verbindet die Module, enthaelt selbst keine Spielregeln.
const WORLD := preload("res://scripts/world/world.gd")
const P := {
	input = "res://scripts/core/input_setup.gd", ui = "res://scripts/ui/ui.gd", bike = "res://scripts/bike/bike.gd", visual = "res://scripts/bike/bike_visual.gd",
	cam = "res://scripts/camera/camera_rig.gd", sfx = "res://scripts/audio/sfx.gd", music = "res://scripts/audio/music.gd", ambience = "res://scripts/audio/ambience.gd",
	missions = "res://scripts/missions/missions.gd", net = "res://scripts/net/net.gd", economy = "res://scripts/career/economy.gd",
	jobs = "res://scripts/jobs/jobs.gd", showroom = "res://scripts/shop/showroom.gd", spaetschicht = "res://scripts/shop/spaetschicht.gd",
}
const ORTE := ["showroom", "spaetschicht"]  ## eigene Raeume, nach der Welt gebaut
const START := Vector2(15, 975)            ## Marktplatz
## Kamerafahrten hinter dem Hauptmenue: [von, nach, Blickziel von, Blickziel nach, Sekunden]; y = Meter ueber Gelaende
const MENU_SHOTS := [
	[Vector3(22, 1.1, 984), Vector3(11, 1.5, 984), Vector3(15, .7, 975), Vector3(15, .7, 975), 14.0],
	[Vector3(-20, 9, 960), Vector3(-34, 14, 925), Vector3(-56, 11, 894), Vector3(-70, 12, 870), 13.0],
	[Vector3(540, 7, -1150), Vector3(520, 11, -1165), Vector3(489, 4, -1212), Vector3(489, 4, -1212), 13.0],
	[Vector3(180, 70, 1180), Vector3(90, 55, 1140), Vector3(-56, 5, 894), Vector3(-80, 5, 850), 16.0],
]
var world: Node3D
var ui: Node
var bike: Node3D
var cam: Node
var mod := {}
var _menu_cam: Camera3D
var _menu_t := 0.0
var _menu_i := 0
var _show: Node3D
var _busy := false
var _autosave := 0.0
var _km_from := Vector3.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	if ResourceLoader.exists(P.input): load(P.input).setup()
	_apply_window()
	for k in ["sfx", "music", "ambience", "economy"]: _mk(k)
	ui = _mk("ui")
	if ui:
		_link("start_new", _on_new); _link("continue_game", _on_continue); _link("start_multiplayer", _on_multi); _link("quit_to_menu", _to_menu)
	Events.request_pause.connect(func(on: bool): get_tree().paused = on and not _online())
	_menu_cam = Camera3D.new(); _menu_cam.fov = 42; _menu_cam.near = .05; _menu_cam.far = 6000; add_child(_menu_cam); _menu_cam.make_current(); Game.camera = _menu_cam
	world = WORLD.new(); world.process_mode = Node.PROCESS_MODE_PAUSABLE; add_child(world)
	if ui and ui.has_method("show_loading"): ui.show_loading(world)
	await world.build()
	for k in ORTE + ["missions", "jobs"]:
		var n := _mk(k, true)
		if n and n.has_method("build"): await n.build(world)
	mod.net = _mk("net")
	Events.graphics_changed.emit(Game.settings.preset)
	_to_menu()

func _mk(k: String, pausable := false) -> Node:
	if not ResourceLoader.exists(P[k]): push_warning("Modul fehlt: " + k); return null
	var skript: Script = load(P[k])
	if skript == null or not skript.can_instantiate(): push_error("Modul defekt: " + k); return null
	var n: Node = skript.new(); n.name = k
	if pausable: n.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(n); mod[k] = n; return n

func _link(sig: String, fn: Callable) -> void:
	if ui.has_signal(sig): ui.connect(sig, fn)
	else: push_warning("Oberflaeche ohne Signal " + sig)

func _online() -> bool:
	return mod.get("net") != null and not mod.net.players.is_empty()

func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--fenster"): return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if Game.settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if Game.settings.vsync else DisplayServer.VSYNC_DISABLED)

# ------------------------------------------------------------------ Menue
func _to_menu() -> void:
	if bike:
		_remember(); Game.save(); bike.queue_free(); bike = null; Game.player = null
	if cam: cam.queue_free(); cam = null
	if mod.get("missions") and mod.missions.has_method("abort"): mod.missions.abort()
	if _online(): mod.net.leave()
	get_tree().paused = false; Engine.time_scale = 1.0; Game.in_menu = true
	_menu_cam.make_current(); Game.camera = _menu_cam; _menu_i = 0; _menu_t = 0.0; _show_bike()
	if ui: ui.show_menu()

func _show_bike() -> void:
	if _show: _show.queue_free(); _show = null
	if not ResourceLoader.exists(P.visual): return
	var cfg: Dictionary = Game.config() if Game.has_save() else Game.stock_config("s51")
	_show = load(P.visual).new(); add_child(_show); _show.setup(cfg.bike, cfg)
	_show.global_transform = Transform3D(Basis(Vector3.UP, -.6), Vector3(START.x, ground_y(START.x, START.y), START.y))

func ground_y(x: float, z: float) -> float:
	var g: Node = world.sys.get("ground")
	return g.ground_y(x, z) if g and g.has_method("ground_y") else Geo.height(x, z)

func _process(dt: float) -> void:
	if Game.in_menu:
		_menu_t += dt; var s: Array = MENU_SHOTS[_menu_i]
		if _menu_t > s[4]: _menu_t = 0.0; _menu_i = (_menu_i + 1) % MENU_SHOTS.size(); s = MENU_SHOTS[_menu_i]
		if world == null or not world.is_inside_tree(): return
		var f: float = smoothstep(0.0, 1.0, _menu_t / s[4]) * .35 + _menu_t / s[4] * .65
		var a: Vector3 = s[0].lerp(s[1], f); var b: Vector3 = s[2].lerp(s[3], f)
		a.y += Geo.height(a.x, a.z); b.y += Geo.height(b.x, b.z); _menu_cam.look_at_from_position(a, b)
	elif bike and not get_tree().paused:
		var p := bike.global_position
		if _km_from != Vector3.ZERO and p.distance_to(_km_from) < 60.0: Game.state.km = float(Game.state.km) + p.distance_to(_km_from) * .001
		_km_from = p; _autosave += dt
		if _autosave > 45.0: _autosave = 0.0; _remember(); Game.save()

func _remember() -> void:
	if bike: Game.state.pos = [bike.global_position.x, bike.global_position.z, bike.global_rotation.y]

# ------------------------------------------------------------------ Fahrt
func _on_new() -> void:
	Game.start_new(); await _begin(true)

func _on_continue() -> void:
	if not Game.has_save(): Game.start_new()
	await _begin(false)

func _on_multi(mode: String, code: String, player_name: String) -> void:
	if not Game.has_save(): Game.start_new()
	if player_name.strip_edges() != "": Game.settings.name = player_name.strip_edges().left(20); Game.save_settings()
	if mod.get("net") == null: Events.net_status.emit("Mehrspieler ist nicht verfügbar.", false); return
	var ok: bool = await mod.net.host() if mode == "host" else await mod.net.join(code)
	if ok: await _begin(false)

func _begin(fresh: bool) -> void:
	if _busy: return
	_busy = true; Game.in_menu = false
	if _show: _show.queue_free(); _show = null
	var at := START; var yaw := -.6; var pos: Array = Game.state.get("pos", [])
	if not fresh and pos.size() == 3: at = Vector2(pos[0], pos[1]); yaw = pos[2]
	bike = load(P.bike).new(); bike.name = "Moped"; bike.process_mode = Node.PROCESS_MODE_PAUSABLE; add_child(bike); bike.setup(Game.config()); Game.player = bike
	bike.teleport(Vector3(at.x, ground_y(at.x, at.y) + .05, at.y), yaw)
	if bike.has_method("set_passenger"): bike.set_passenger(bool(Game.state.passenger))
	cam = _mk("cam", true)
	if cam: cam.follow(bike)
	_km_from = Vector3.ZERO; Events.time_changed.emit(float(Game.state.hour)); Events.weather_changed.emit(str(Game.state.weather)); Events.money_changed.emit(int(Game.state.money), 0)
	if ui: ui.start_game()
	if fresh and mod.get("missions") and mod.missions.has_method("start_story"): mod.missions.start_story()
	Game.save(); _busy = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if bike: _remember(); Game.save()
		Game.save_settings(); get_tree().quit()
