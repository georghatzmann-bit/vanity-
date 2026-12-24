extends Node3D
## Raumklang nach der echten Umgebung: tastet mit Strahlen Decke und Waende um das Ohr ab und stellt Hall und Echo auf dem Bus "Welt" ein.
## Unterfuehrung/Bruecke -> langer Hall. Enge Altstadtgasse -> kurzer dichter Hall. Hausfront -> Echo mit der wirklichen Laufzeit (2 x Abstand / 343 m/s).
## Ausserdem: dumpf bei Pause und Zeitlupe, und im Helm (Ansicht "helm"): Hoehen weg, Droehnen dazu. Am Lenker klingt es normal.
const DIRS := 8
static var klar_bis := 0                   ## ms: solange kein Pausenfilter (Hoerprobe in den Einstellungen)
static var helm := 0.0                     ## 0..1: der Kopf steckt im Helm (lesen engine_audio.gd und roll_audio.gd)
const HELM_DB := [1.5, 3.0, 1.0, -2.5, -7.0, -12.0]                ## Baender 32, 100, 320, 1000, 3200, 10000 Hz
var _eq: AudioEffectEQ; var _hv := -1.0
var tunnel := 0.0; var gasse := 0.0        ## 0..1, auch fuer andere lesbar
var _d := PackedFloat32Array(); var _up := 99.0; var _i := 0
var _bus := -1; var _echo: AudioEffectDelay; var _hall: AudioEffectReverb; var _lp: AudioEffectLowPassFilter
var _tap := [[45.0, -60.0], [70.0, -60.0]]  ## [ms, dB]
var _t := 0.0; var _g := 0.0; var _cut := 20500.0; var _slow := 1.0
var _q := PhysicsRayQueryParameters3D.new()

func _ready() -> void:
	name = "Raum"; process_mode = Node.PROCESS_MODE_ALWAYS; _d.resize(DIRS); _d.fill(60.0); _q.collision_mask = 3; _q.hit_from_inside = false
	_bus = AudioServer.get_bus_index("Welt")
	if _bus >= 0 and AudioServer.get_bus_effect_count(_bus) >= 3: _echo = AudioServer.get_bus_effect(_bus, 0); _hall = AudioServer.get_bus_effect(_bus, 1); _lp = AudioServer.get_bus_effect(_bus, 2); _eq = AudioServer.get_bus_effect(_bus, 3) as AudioEffectEQ if AudioServer.get_bus_effect_count(_bus) >= 4 else null; helm = 0.0
	else: set_process(false); set_physics_process(false)

func _physics_process(_dt: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c == null: return
	var sp := get_world_3d().direct_space_state
	if sp == null: return
	var o := c.global_position + Vector3.UP * .3; var dir := Vector3.UP; var r := 26.0
	if _i < DIRS: var a := TAU * _i / DIRS; dir = Vector3(cos(a), .06, sin(a)); r = 45.0
	_q.from = o; _q.to = o + dir * r
	var h := sp.intersect_ray(_q); var dist: float = o.distance_to(h.position) if not h.is_empty() else r + 15.0
	if _i < DIRS: _d[_i] = dist
	else: _up = dist
	_i = (_i + 1) % (DIRS + 1)

func _process(dt: float) -> void:
	_t += dt
	var near := 0; var width := 99.0
	for i in DIRS: near += int(_d[i] < 14.0)
	for i in DIRS / 2: width = minf(width, _d[i] + _d[i + DIRS / 2])
	var tt := clampf((11.0 - _up) / 5.0, 0.0, 1.0) * clampf((near - 1) / 3.0, .25, 1.0); var tg := clampf((17.0 - width) / 9.0, 0.0, 1.0) * clampf(near / 5.0, 0.0, 1.0)
	var k := 1.0 - exp(-dt * 5.0); tunnel = lerpf(tunnel, tt, k); gasse = lerpf(gasse, tg, k)
	var wet := maxf(tunnel * .40, gasse * .17); AudioServer.set_bus_effect_enabled(_bus, 1, wet > .006)
	if wet > .006:
		var m := tunnel / maxf(tunnel + gasse, .001); _hall.wet = wet; _hall.room_size = lerpf(.42, .78, m); _hall.damping = lerpf(.55, .22, m); _hall.predelay_msec = lerpf(20.0, 24.0, m)
	# Echo: naechste Wand links/rechts der Blickrichtung
	var c := get_viewport().get_camera_3d(); var any := false; _helm(c, dt)
	if c:
		var b := c.global_basis.x; var dl := 60.0; var dr := 60.0
		for i in DIRS:
			var a := TAU * i / DIRS; var s := cos(a) * b.x + sin(a) * b.z
			if s > .35: dr = minf(dr, _d[i])
			elif s < -.35: dl = minf(dl, _d[i])
		any = _echo_tap(0, dl, dt) or any; any = _echo_tap(1, dr, dt) or any
	AudioServer.set_bus_effect_enabled(_bus, 0, any)
	# Pause und Zeitlupe
	var probe := Time.get_ticks_msec() < klar_bis; var pause := get_tree().paused and not Game.in_menu and not probe; var ts := clampf(Engine.time_scale, .1, 1.0)
	_slow = lerpf(_slow, lerpf(1.0, ts, .55), 1.0 - exp(-minf(.05, dt / ts) * 9.0)); AudioServer.playback_speed_scale = _slow if _slow < .985 else 1.0
	_cut = lerpf(_cut, 900.0 if pause else (20500.0 if ts > .95 else 2600.0), 1.0 - exp(-minf(.05, dt / ts) * (45.0 if probe else 7.0))); AudioServer.set_bus_effect_enabled(_bus, 2, _cut < 19000.0); _lp.cutoff_hz = _cut

func _echo_tap(i: int, d: float, dt: float) -> bool:
	var ms := clampf(2000.0 * d / 343.0, 12.0, 260.0); var tg := -60.0 if d > 40.0 or d < 2.2 else clampf(-9.0 - 14.0 * log(d / 4.0) / log(10.0), -30.0, -8.0); var tp: Array = _tap[i]
	if absf(ms - tp[0]) > tp[0] * .15:                                          # Laufzeit nur wechseln, waehrend der Abgriff stumm ist
		if tp[1] <= -44.0: tp[0] = ms; _echo.set("tap%d_delay_ms" % (i + 1), ms)
		else: tg = -60.0
	tp[1] = move_toward(tp[1], tg, dt * (260.0 if tg < tp[1] else 90.0)); _echo.set("tap%d_level_db" % (i + 1), tp[1]); return tp[1] > -50.0

func _helm(c: Camera3D, dt: float) -> void:
	var rig := c.get_parent() if c else null; var auf := rig != null and str(rig.get("mode")) == "helm" and not Game.in_menu
	helm = move_toward(helm, 1.0 if auf else 0.0, dt * 6.0)
	if _eq == null or absf(helm - _hv) < .002: return
	_hv = helm; AudioServer.set_bus_effect_enabled(_bus, 3, helm > .01)
	for i in HELM_DB.size(): _eq.set_band_gain_db(i, float(HELM_DB[i]) * helm)
