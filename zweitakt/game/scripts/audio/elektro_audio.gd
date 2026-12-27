extends Node3D
## KLANG DER E RIDE. engine_audio.gd legt es statt der Zweitakt-Saetze an und ruft takt() je Bild. Im Stand still, beim Einschalten ein kurzer Ton.
## MOTOR: motor_stimmen.gd mit dem Satz "eride" (audio/motor/band_eride.res, gebaut mit tools/synth_audio_band.py eride): echter Radnabenmotor eines Elektrorollers und das Surren eines
##   echten Planetengetriebes. 15 Tempostufen mit der Klangfarbe, die der echte Motor beim Anfahren (Strom) und beim Ausrollen (Rueckspeisen) dort hatte. Klang folgt Drehzahl und Strom.
## Dazu zwei Schleifen (assets/audio/fx/e_*.wav): kette  Kettenlauf · schub  Vorspannen bei gehaltenem Umschalt. Reifen und Wind macht roll_audio.gd wie bei allen.
const Sfx := preload("res://scripts/audio/sfx.gd")
const Stimmen := preload("res://scripts/audio/motor_stimmen.gd")
const DATEI := "res://assets/audio/motor/band_eride.res"
const NAMEN := ["kette", "schub"]
const VOLL := {kette = 1.9, schub = 2.0}      ## Ausgleich: die Aufnahmen sind leise ausgesteuert
const N_REF := 4000.0; const V_REF := 50.0 / 3.6
const UMLAUF := .42                           ## Umlaeufe der Aufnahme je Motorumdrehung: 50 km/h klingen wie der Roller bei drei Viertel seiner Fahrt
const OFF := -80.0
static var _satz := {}
var _p := {}; var _v := {}; var _an := false; var _erst := true; var _last := 0.0; var _n := 0.0

var _st: Stimmen; var _zit := FastNoiseLite.new(); var _t := 0.0

static func vorladen() -> void:
	if ResourceLoader.load_threaded_get_status(DATEI) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and not ResourceLoader.has_cached(DATEI): ResourceLoader.load_threaded_request(DATEI)
	if _satz.is_empty(): for k: String in NAMEN: _satz[k] = Sfx.stream("e_" + k)

func _init() -> void: name = "Elektroklang"; vorladen()
func _spiel(k: String, bus: StringName, ort: Vector3, us: float, eigen: bool) -> void:
	var p := AudioStreamPlayer3D.new(); p.stream = _satz[k]; p.bus = bus; p.position = ort; p.unit_size = us; p.max_db = 0.0; p.attenuation_filter_cutoff_hz = 6000.0; p.panning_strength = .6; p.set_meta(&"schnell", eigen and k != "kette"); add_child(p); _p[k] = p; _v[k] = 0.0
func _pegel(k: String, ziel: float, hoehe: float, dt: float, auf := 16.0, ab := 10.0) -> void:
	var v: float = lerpf(_v[k], ziel, 1.0 - exp(-dt * (auf if ziel > _v[k] else ab))); _v[k] = v; var p: AudioStreamPlayer3D = _p[k]
	if v < .003 and ziel < .003:                                                             # still bleiben. Das return darf nicht hinter ein zweites if in dieselbe Zeile: es galt sonst nur, solange der Ton lief, und er startete jedes zweite Bild neu
		if p.playing: p.stop()
		return
	if not p.playing: p.play(randf() * p.stream.get_length() * .9)
	p.volume_db = linear_to_db(maxf(v * float(VOLL[k]), .0001)); p.pitch_scale = clampf(hoehe, .05, 3.2)

func aus() -> void:
	if _st: _st.halt()
	for k: String in _p: _v[k] = 0.0; if _p[k].playing: _p[k].stop()

## st = Zustand vom Moped, dop = Doppler, eigen = eigenes Moped. Leiser als jeder Zweitakter: voll im Zug hoert man vor allem Reifen, Wind und Kette
func takt(st: RefCounted, dt: float, dop: float, eigen: bool, bus: StringName) -> void:
	if _satz.is_empty(): return
	if _p.is_empty(): _spiel("kette", bus, Vector3(.05, .30, .45), 2.2, eigen); _spiel("schub", bus, Vector3(0, .33, .10), 2.4, eigen)
	if _st == null and (ResourceLoader.has_cached(DATEI) or ResourceLoader.load_threaded_get_status(DATEI) == ResourceLoader.THREAD_LOAD_LOADED):
		_st = Stimmen.new(); _st.position = Vector3(0, .33, .10); add_child(_st); _st.setup("eride", load(DATEI), 4 if eigen else 2, bus, 2.6, eigen); _zit.frequency = .5
	var an := bool(st.engine_on); if an != _an: _an = an; if not _erst and eigen: Sfx.go("ui_auf" if an else "ui_zu", null, -7.0, 1.7 if an else 1.3)
	_erst = false; var v := absf(float(st.speed)); var last := clampf(float(st.load), 0.0, 1.0) if an else 0.0; _last = lerpf(_last, last, 1.0 - exp(-dt * 12.0)); _n = lerpf(_n, float(st.rpm) if an else 0.0, 1.0 - exp(-dt * 24.0))
	var roll := smoothstep(.3, 4.0, v); var x := _n / N_REF; var los := smoothstep(120.0, 900.0, _n); var brems := 1.0 if an and float(st.throttle) < .05 and v > 3.0 else 0.0
	if _st:
		_t += dt; var n := _n * UMLAUF; var laut := los * lerpf(.75, 1.0, clampf(x, 0.0, 1.5))
		if laut > .01:                                                                       # Zug: der Strom macht ihn lauter. Schub: er speist zurueck und singt leiser
			var g := linear_to_db(laut) + 6.0; _st.takt(n, maxf(.05, n / 750.0 * dop * (1.0 + _zit.get_noise_1d(_t * 9.0) * .004)), _last, dt, PackedFloat32Array([g + linear_to_db(.20 + .80 * _last) - 3.0, g - 11.0 + 5.0 * _last, g - 13.0 + 3.0 * brems, OFF]))
		elif _st.laeuft: _st.halt()
	_pegel("kette", roll * (.10 + .20 * clampf(v / 25.0, 0.0, 1.0)) * (.7 + .5 * _last), clampf(v / V_REF, .85, 1.18) * dop, dt)
	_pegel("schub", float(st.spann) * .30 if an else 0.0, (.88 + .26 * float(st.spann)) * dop, dt, 26.0, 7.0)
