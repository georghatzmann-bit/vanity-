extends "res://scripts/audio/elektro_audio.gd"
## KLANG DES OPEL ROCKS (engine_audio.gd legt ihn statt der E Ride an). Derselbe echte Elektromotor, aber tiefer und dumpfer: er sitzt vorn unter der Haube, eine Kette gibt es nicht.
## Dazu Tueren (Signal vierrad_optik.tuer_bewegt), Blinkerrelais, Wischer und die Musikanlage (Platz "musik"): der Fahrer hoert sein Radio mit mehr Bass, wer draussen steht hoert es aus dem Auto, bei offener Tuer klar, sonst nur das Wummern.
## Von innen klingt alles gedaempft: raum.gd macht das mit der Ansicht "Von innen".
const Mus := preload("res://scripts/audio/music.gd")
const TIEFER := .30                           ## Umlaeufe der Aufnahme je Motorumdrehung (E Ride .42)
const ANLAGE := {box = [.35, 1.05, 14.0], tuer = [.55, 1.18, 22.0], bass = [.85, 1.7, 55.0], wand = [1.0, 2.2, 130.0]}      ## Platz musik (visual) -> [laut, Bass im eigenen Radio, hoerbar bis m]
const BUS := &"AutoMusik"                     ## Musik aus einem geschlossenen Auto: nur die Tiefen kommen durch
static var _bass: AudioEffectLowShelfFilter; static var _bass_i := -1
var anlage := "ohne"; var _bl := 0; var _bl_t := 0.0; var _bl_an := false; var _wi := 0.0; var _dran_an: Node; var _mp: AudioStreamPlayer3D; var _mt := 0.0; var _stueck := ""

func _init() -> void: name = "Autoklang"; vorladen()
func _exit_tree() -> void: _eigen_bass(1.0)
## Tueren haengen am Modell. Das kommt manchmal spaeter als der Klang
func _horche() -> void:
	var b := get_parent().get_parent() if get_parent() else null; var v: Variant = b.get("visual") if b else null
	if v == null or not is_instance_valid(v) or v == _dran_an or not (v as Object).has_signal("tuer_bewegt"): return
	_dran_an = v; v.tuer_bewegt.connect(_tuer)
func _tuer(seite: String, was: String) -> void:
	var o := global_transform * Vector3(-.7 if seite == "l" else .7, .7, .1)
	if was == "zu": Sfx.go("auto_tuer", o, -5.0, randf_range(1.10, 1.18))                       # leichte Kunststofftuer: heller als bei einem grossen Auto
	else: Sfx.go("kupplung_hebel", o, -5.0, randf_range(.62, .70))
func aus() -> void:
	super(); if _mp and _mp.playing: _mp.stop()

func takt(st: RefCounted, dt: float, dop: float, eigen: bool, bus: StringName) -> void:
	_horche()
	if _st == null and (ResourceLoader.has_cached(DATEI) or ResourceLoader.load_threaded_get_status(DATEI) == ResourceLoader.THREAD_LOAD_LOADED):
		_st = Stimmen.new(); _st.position = Vector3(0, .40, -.75); add_child(_st); _st.setup("eride", load(DATEI), 4 if eigen else 2, bus, 2.2, eigen); _zit.frequency = .5
	var an := bool(st.engine_on); if an != _an: _an = an; if not _erst and eigen: Sfx.go("ui_auf" if an else "ui_zu", null, -9.0, 1.35 if an else 1.05)
	_erst = false; var v := absf(float(st.speed)); var last := clampf(float(st.load), 0.0, 1.0) if an else 0.0; _last = lerpf(_last, last, 1.0 - exp(-dt * 9.0)); _n = lerpf(_n, float(st.rpm) if an else 0.0, 1.0 - exp(-dt * 20.0))
	var los := smoothstep(90.0, 800.0, _n); var brems := 1.0 if an and float(st.throttle) < .05 and v > 3.0 else 0.0
	if _st:
		_t += dt; var n := _n * TIEFER; var laut := los * lerpf(.65, 1.0, clampf(_n / N_REF, 0.0, 1.5))
		if laut > .01:
			var g := linear_to_db(laut) + 4.0; _st.takt(n, maxf(.05, n / 750.0 * dop * (1.0 + _zit.get_noise_1d(_t * 9.0) * .003)), _last, dt, PackedFloat32Array([g + linear_to_db(.22 + .78 * _last) - 3.0, g - 12.0 + 5.0 * _last, g - 16.0 + 4.0 * brems, OFF]))
		elif _st.laeuft: _st.halt()
	_blinker(st, dt, eigen); _wischer(dt, eigen); _musik(st, dt, eigen)

## Das Relais hoert man nur drinnen und ganz nah
func _blinker(st: RefCounted, dt: float, eigen: bool) -> void:
	var b := int(st.get("blinker")) if st.get("blinker") != null else 0
	if b != _bl: _bl = b; _bl_t = 0.0; _bl_an = false
	if b == 0 or not eigen: return
	_bl_t += dt; var an := fmod(_bl_t, .68) < .36; if an == _bl_an: return
	_bl_an = an; Sfx.go("blinker_an" if an else "blinker_aus", null, -17.0, randf_range(.985, 1.015))
func _wischer(dt: float, eigen: bool) -> void:
	var w: bool = _dran_an != null and is_instance_valid(_dran_an) and bool(_dran_an.get("_wisch")); if not w: _wi = 0.0; return
	_wi -= dt; if _wi <= 0.0: _wi += 1.3; Sfx.go("wischer", global_transform * Vector3(0, 1.05, -.55), -13.0 if eigen else -18.0, 1.0)

# ---------------------------------------------------------------- Musikanlage
func setze(cfg: Dictionary) -> void:
	var t: Variant = cfg.get("parts"); anlage = str(Game.part(str(t.get("musik", ""))).get("visual", "ohne")) if t is Dictionary else "ohne"
	if not ANLAGE.has(anlage): anlage = "ohne"
## Mein Radio laeuft ueber den Musik-Bus. Die Anlage hebt dort die Tiefen an, solange ich im Auto sitze
static func _eigen_bass(x: float) -> void:
	var b := AudioServer.get_bus_index("Musik"); if b < 0: return
	if _bass == null:
		if x <= 1.0: return
		_bass = AudioEffectLowShelfFilter.new(); _bass.cutoff_hz = 130.0; _bass.gain = 1.0; _bass_i = AudioServer.get_bus_effect_count(b); AudioServer.add_bus_effect(b, _bass)
	if absf(_bass.gain - x) > .005: _bass.gain = x; AudioServer.set_bus_effect_enabled(b, _bass_i, x > 1.01)
static func _bus_an() -> StringName:
	if AudioServer.get_bus_index(BUS) < 0:
		var i := AudioServer.bus_count; AudioServer.add_bus(i); AudioServer.set_bus_name(i, BUS); AudioServer.set_bus_send(i, &"Musik" if AudioServer.get_bus_index("Musik") >= 0 else &"Master")
		var f := AudioEffectLowPassFilter.new(); f.cutoff_hz = 420.0; f.resonance = .6; AudioServer.add_bus_effect(i, f)
	return BUS
func _musik(st: RefCounted, dt: float, eigen: bool) -> void:
	var a: Array = ANLAGE.get(anlage, []); var an := bool(st.engine_on) and not a.is_empty()
	if eigen: _eigen_bass(lerpf(_bass.gain if _bass else 1.0, float(a[1]) if an and not Game.in_menu else 1.0, 1.0 - exp(-dt * 4.0))); return
	if not an:
		if _mp and _mp.playing: _mp.stop()
		return
	_mt -= dt; if _mp == null: _mp = AudioStreamPlayer3D.new(); _mp.position = Vector3(0, .8, .5); _mp.panning_strength = .8; add_child(_mp)
	var tuer := maxf(float(st.get("tuer_l")), float(st.get("tuer_r"))) if st.get("tuer_l") != null else 0.0; var soll: StringName = &"Musik" if tuer > .3 and AudioServer.get_bus_index("Musik") >= 0 else _bus_an()
	if _mp.bus != soll: _mp.bus = soll
	_mp.unit_size = float(a[2]) * .16; _mp.max_distance = float(a[2]); _mp.volume_db = linear_to_db(float(a[0])) + (0.0 if tuer > .3 else 5.0)
	if _mt > 0.0: return
	_mt = 1.0; var z := Time.get_unix_time_from_system(); var l: Array = Mus.FAHRT; var n: String = l[int(z / 150.0) % l.size()]                       # alle hoeren aus demselben Auto dasselbe Stueck
	if n == _stueck and _mp.playing: return
	var f := "res://assets/audio/musik/%s.ogg" % Mus.TRACKS[n].file; var s := ResourceLoader.load_threaded_get_status(f)
	if s == ResourceLoader.THREAD_LOAD_LOADED or ResourceLoader.has_cached(f): var m: AudioStream = load(f); _stueck = n; _mp.stream = m; _mp.play(fmod(z, 150.0) if m.get_length() > 151.0 else fmod(z, maxf(m.get_length(), 1.0)))
	elif s == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: ResourceLoader.load_threaded_request(f)
