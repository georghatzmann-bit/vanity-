extends Node3D
## KLANG DER E RIDE. engine_audio.gd legt es statt der Zweitakt-Saetze an und ruft takt() je Bild. Im Stand still, beim Einschalten ein kurzer Ton.
## Eigene Klangtabelle: vier Schleifen (je 1 s, werden beim ersten Mal im Hintergrund gerechnet, keine Dateien), Tonhoehe laeuft mit der Drehzahl mit.
##   surren  Motorwicklung und Drehmomentpuls · kette  Kettensingen, rund 400 Hz bei 50 km/h · regler  feiner hoher Ton der Steuerung unter Last · schub  Vorspannen bei gehaltenem Umschalt
const Sfx := preload("res://scripts/audio/sfx.gd")
const RATE := 22050
## je Schleife: [Teiltoene [Hz, Staerke], Rauschen 0..1, Rauschband Hz]. Alle Frequenzen ganzzahlig, damit die Schleife nahtlos ist
const TABELLE := {
	surren = [[[66, .22], [132, .10], [330, .42], [660, .20], [990, .16], [1980, .07], [2310, .04]], .05, 900],
	kette = [[[400, .34], [401, .18], [397, .14], [800, .20], [803, .09], [1200, .10], [1600, .05]], .22, 1500],
	regler = [[[6800, .22], [6806, .12], [7400, .05]], .0, 0],
	schub = [[[220, .20], [440, .30], [446, .16], [880, .20], [1320, .12]], .04, 1200]}
const N_REF := 4000.0; const V_REF := 50.0 / 3.6
static var _satz := {}; static var _job := -1
var _p := {}; var _v := {}; var _an := false; var _erst := true; var _last := 0.0; var _n := 0.0

static func _bauen() -> void:
	var out := {}
	for k: String in TABELLE:
		var t: Array = TABELLE[k]; var y := PackedFloat32Array(); y.resize(RATE); var r := RandomNumberGenerator.new(); r.seed = hash(k)
		for q: Array in t[0]:
			var ph := r.randf() * TAU; var w := TAU * float(q[0]) / RATE; for i in RATE: y[i] += sin(w * i + ph) * float(q[1])
		if float(t[1]) > 0.0:                                                                 # Rauschen als viele leise Teiltoene: bleibt nahtlos
			for j in 40:
				var f := roundi(float(t[2]) * r.randf_range(.5, 1.7)); var ph := r.randf() * TAU; var w := TAU * f / RATE; var a := float(t[1]) * .16; for i in RATE: y[i] += sin(w * i + ph) * a
		var g := 0.0; for x in y: g = maxf(g, absf(x))
		var d := PackedByteArray(); d.resize(RATE * 2 + 16); for i in RATE + 8: d.encode_s16(i * 2, int(y[i % RATE] / g * 26000.0))
		var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = RATE; s.data = d; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_end = RATE; out[k] = s
	_fertig.call_deferred(out)
static func _fertig(o: Dictionary) -> void: _satz = o; if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job); _job = -1
static func vorladen() -> void: if _satz.is_empty() and _job < 0: _job = WorkerThreadPool.add_task(_bauen, false, "E-Klang")

func _init() -> void: name = "Elektroklang"; vorladen()
func _spiel(k: String, bus: StringName, ort: Vector3, us: float, eigen: bool) -> void:
	var p := AudioStreamPlayer3D.new(); p.stream = _satz[k]; p.bus = bus; p.position = ort; p.unit_size = us; p.max_db = 0.0; p.attenuation_filter_cutoff_hz = 6000.0; p.panning_strength = .6; p.set_meta(&"schnell", eigen and k != "kette"); add_child(p); _p[k] = p; _v[k] = 0.0
func _pegel(k: String, ziel: float, hoehe: float, dt: float, auf := 16.0, ab := 10.0) -> void:
	var v: float = lerpf(_v[k], ziel, 1.0 - exp(-dt * (auf if ziel > _v[k] else ab))); _v[k] = v; var p: AudioStreamPlayer3D = _p[k]
	if v < .003 and ziel < .003: if p.playing: p.stop(); return
	if not p.playing: p.play(randf() * .9)
	p.volume_db = linear_to_db(maxf(v, .0001)); p.pitch_scale = clampf(hoehe, .05, 3.2)

func aus() -> void: for k: String in _p: _v[k] = 0.0; if _p[k].playing: _p[k].stop()

## st = Zustand vom Moped, dop = Doppler, eigen = eigenes Moped. Leiser als jeder Zweitakter: voll im Zug hoert man vor allem Reifen, Wind und Kette
func takt(st: RefCounted, dt: float, dop: float, eigen: bool, bus: StringName) -> void:
	if _satz.is_empty(): return
	if _p.is_empty(): _spiel("surren", bus, Vector3(0, .33, .10), 2.6, eigen); _spiel("kette", bus, Vector3(.05, .30, .45), 2.2, eigen); _spiel("regler", bus, Vector3(0, .62, -.1), 1.2, eigen); _spiel("schub", bus, Vector3(0, .33, .10), 2.4, eigen)
	var an := bool(st.engine_on); if an != _an: _an = an; if not _erst and eigen: Sfx.go("ui_auf" if an else "ui_zu", null, -7.0, 1.7 if an else 1.3)
	_erst = false; var v := absf(float(st.speed)); var last := clampf(float(st.load), 0.0, 1.0) if an else 0.0; _last = lerpf(_last, last, 1.0 - exp(-dt * 12.0)); _n = lerpf(_n, float(st.rpm) if an else 0.0, 1.0 - exp(-dt * 24.0))
	var roll := smoothstep(.3, 4.0, v); var x := _n / N_REF; var los := smoothstep(120.0, 900.0, _n); var brems := 1.0 if an and float(st.throttle) < .05 and v > 3.0 else 0.0
	_pegel("surren", los * (.10 + .34 * _last + .13 * brems) * lerpf(.75, 1.0, clampf(x, 0.0, 1.5)), x * dop * (1.0 - .035 * brems), dt)
	_pegel("kette", roll * (.10 + .20 * clampf(v / 25.0, 0.0, 1.0)) * (.7 + .5 * _last), v / V_REF * dop, dt)
	_pegel("regler", los * (.02 + .07 * _last), (.94 + .10 * clampf(x, 0.0, 2.0)) * dop, dt)
	_pegel("schub", float(st.spann) * .30 if an else 0.0, (.7 + .9 * float(st.spann)) * dop, dt, 26.0, 7.0)
