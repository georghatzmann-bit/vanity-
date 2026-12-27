extends Node3D
## KLANG IM SCHNELLRESTAURANT: Raumton und Gemurmel (kein Wort zu verstehen), Fritteuse, Kuechenwecker, Kaffeemaschine, Geschirr, Tuer und alles, was der Spieler anfasst.
## Drinnen: breit und klar, draussen klingt die Stadt dumpf und leise (Tiefpass auf "Umgebung" und "Motor"), der Hall wird klein (scripts/audio/raum.gd, drinnen).
## Draussen: dieselben Klaenge kommen dumpf aus der Tuer, offen deutlich, zu nur ganz leise. Aufnahmen: tools/klang_mcd.py, Lizenzen in docs/QUELLEN.md.
##   go(name, ort, db) ein Klang, nie zweimal in 0,3 s · tuer(auf) · leute = 0..1, wie voll es ist
const Raum := preload("res://scripts/audio/raum.gd"); const Sfx := preload("res://scripts/audio/sfx.gd")
const TUER := Vector2(4.9, .1); const KUECHE := Vector3(15.6, 1.4, 11.2); const KAFFEE := Vector3(10.1, 1.2, 11.0); const RUECK := Vector3(7.72, 1.0, .46)
var mcd: Node3D
var drin := 0.0; var leute := .4
var _bett := {}; var _aussen := {}; var _fritt: AudioStreamPlayer3D; var _wann := {piep = 9.0, geschirr = 5.0, dampf = 25.0}; var _zul := {}; var _dumpf: AudioEffectLowPassFilter; var _bus := -1; var _fx: Array = []; var _t := 0.0; var _an := false

func _ready() -> void:
	name = "klang"; transform = mcd.form
	_bus = AudioServer.get_bus_index("McdDumpf")
	if _bus < 0: AudioServer.add_bus(); _bus = AudioServer.bus_count - 1; AudioServer.set_bus_name(_bus, "McdDumpf"); AudioServer.set_bus_send(_bus, &"FX"); AudioServer.add_bus_effect(_bus, AudioEffectLowPassFilter.new())
	_dumpf = AudioServer.get_bus_effect(_bus, 0); _dumpf.cutoff_hz = 500.0
	for n: String in ["mcd_raum", "mcd_stimmen"]:
		var p := AudioStreamPlayer.new(); p.stream = Sfx.stream(n); p.bus = &"FX"; add_child(p); _bett[n] = p
		var q := AudioStreamPlayer3D.new(); q.stream = p.stream; q.bus = &"McdDumpf"; q.unit_size = 5.0; q.max_distance = 60.0; q.position = Vector3(TUER.x, 1.6, -TUER.y); q.attenuation_filter_cutoff_hz = 20500.0; add_child(q); _aussen[n] = q
	_fritt = AudioStreamPlayer3D.new(); _fritt.stream = Sfx.stream("mcd_fritteuse"); _fritt.bus = &"FX"; _fritt.unit_size = 3.0; _fritt.max_distance = 30.0; _fritt.position = Vector3(KUECHE.x, KUECHE.y, -KUECHE.z); add_child(_fritt)
	for b: String in ["Umgebung", "Motor"]:
		var i := AudioServer.get_bus_index(b); if i < 0: continue
		for k in range(AudioServer.get_bus_effect_count(i) - 1, -1, -1): if AudioServer.get_bus_effect(i, k).resource_name.begins_with("Mcd"): AudioServer.remove_bus_effect(i, k)
		var l := AudioEffectLowPassFilter.new(); l.resource_name = "McdDumpf"; var a := AudioEffectAmplify.new(); a.resource_name = "McdLeise"; AudioServer.add_bus_effect(i, l); AudioServer.add_bus_effect(i, a); var n := AudioServer.get_bus_effect_count(i); _fx.append([b, n - 2, l, a]); AudioServer.set_bus_effect_enabled(i, n - 2, false); AudioServer.set_bus_effect_enabled(i, n - 1, false)
func _exit_tree() -> void:
	Raum.drinnen = 0.0
	for f: Array in _fx:
		var i := AudioServer.get_bus_index(f[0])
		for k in 2: if i >= 0 and AudioServer.get_bus_effect_count(i) > int(f[1]) + k: AudioServer.set_bus_effect_enabled(i, int(f[1]) + k, false)

func _offen() -> float: return mcd.tuer.u if mcd.tuer else 0.0
func _laut(p: Node, v: float) -> void:
	if v > .004:
		p.volume_db = linear_to_db(v); if not p.playing: p.play(randf() * (p.stream as AudioStream).get_length() if p.stream else 0.0)
	elif p.playing: p.stop()
func _process(dt: float) -> void:
	var c := get_viewport().get_camera_3d(); if c == null: return
	var o := c.global_position; var weit: float = mcd.lokal(o).distance_to(TUER); var an: bool = mcd.geladen() and weit < 60.0; _t -= dt
	if not an and not _an: return
	_an = an; var innen: bool = an and mcd.innen(o); drin = move_toward(drin, 1.0 if innen else 0.0, dt * 3.0); var of := _offen()
	if _t <= 0.0: _t = 1.0; var g: Node = mcd.gaeste; leute = clampf(.22 + .07 * float(g.liste.size()), .22, 1.0) if g and "liste" in g else .4
	for n: String in _bett: var st := leute if n == "mcd_stimmen" else 1.0; _laut(_bett[n], drin * st * 1.25); _laut(_aussen[n], (1.0 - drin) * st * lerpf(.22, 1.3, of) if an else 0.0)
	_laut(_fritt, .7 * lerpf(lerpf(.12, .4, of), 1.0, drin) if an else 0.0)
	_dumpf.cutoff_hz = lerpf(420.0, 5200.0, of * of); Raum.drinnen = drin
	for f: Array in _fx:
		var i := AudioServer.get_bus_index(f[0]); if i < 0 or AudioServer.get_bus_effect_count(i) <= int(f[1]) + 1: continue
		var ja := drin > .02; for k in 2: if AudioServer.is_bus_effect_enabled(i, int(f[1]) + k) != ja: AudioServer.set_bus_effect_enabled(i, int(f[1]) + k, ja)
		if ja: f[2].cutoff_hz = exp(lerpf(log(20000.0), log(lerpf(750.0, 4200.0, of)), drin)); f[3].volume_db = lerpf(0.0, lerpf(-13.0, -4.0, of), drin)
	if an and (innen or weit < 25.0): _einzeln(dt)
## Kueche und Theke: unregelmaessig, nie im Takt
func _einzeln(dt: float) -> void:
	for k: String in _wann:
		_wann[k] -= dt; if _wann[k] > 0.0: continue
		match k:
			"piep": _wann[k] = randf_range(12.0, 40.0); go("mcd_piep", _w(KUECHE), randf_range(-3.0, 1.0))
			"geschirr": _wann[k] = randf_range(6.0, 21.0); go("mcd_geschirr", _w(KUECHE if randf() < .65 else KAFFEE), randf_range(-5.0, 0.0))
			"dampf": _wann[k] = randf_range(45.0, 130.0); go("mcd_dampf", _w(KAFFEE), randf_range(-3.0, 0.0))
func _w(p: Vector3) -> Vector3: return mcd.welt(Vector2(p.x, p.z), p.y)
func go(n: String, ort: Vector3, db := 0.0) -> void:
	var j := Time.get_ticks_msec(); if j - int(_zul.get(n, -9999)) < 300: return
	_zul[n] = j; if mcd.innen(ort) and drin < .5: db -= lerpf(16.0, 5.0, _offen())
	Sfx.go(n, ort, db)
func tuer(auf: bool) -> void: go("schiebetuer", mcd.welt(TUER, 1.9), -3.0 if auf else -5.0)
