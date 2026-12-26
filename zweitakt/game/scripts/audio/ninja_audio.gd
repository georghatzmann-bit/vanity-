extends Node3D
## KLANG DER NINJA 125: Einzylinder-Viertakter mit offenem Rohr. engine_audio.gd legt es statt der Zweitakt-Saetze an (wie elektro_audio.gd)
## und ruft takt() je Bild. Schleifen, Schuesse und Patschen sind ECHTE Arbeitsspiele aus Aufnahmen einer Ninja ohne Endtopf (tools/synth_audio_ninja_echt.py), Lage in ninja_table.gd.
##
## Laut wirkt sie durch Dichte, tiefe Schlaege und dadurch, dass sie Musik, Umgebung und Effekte kurz wegdrueckt (_druecken) - nicht durch Uebersteuern:
## Dauerpegel hoechstens 6 dB ueber der Beta, die Regler in den Einstellungen gelten unveraendert (alles sitzt VOR den Reglern). Stimmen und UI bleiben frei.
##   Rohr      8 Drehzahlen x Zug/Teillast/Schub, dazu der Begrenzer (Zuendung setzt gruppenweise aus)
##   Block     Mechanik und Ansaugen · Ort  Haeuserhall, aus der Ferne traegt er den Klang
##   Schlaege  ninja_schuss (Gas weg, Begrenzer), ninja_patsch (Schub), ninja_fern (Antwort der Haeuser), ninja_anlasser, ninja_ab
const T := preload("res://scripts/audio/ninja_table.gd")
signal backfire(strength: float)           ## Schuss aus dem Rohr 0..1 - fuer Flammen (bike_fx)
const N := 8
const WEITE := 420.0                       ## bis hier ist sie zu hoeren (m)
const OFF := -80.0
const LAUT := {offen = 5.0, topf = -3.0}   ## dB am Rohr
const DATEI := {ninja_offen = [3, 1, true], ninja_topf = [2, 2, false], ninja_motor = [2, 1, false], ninja_hall = [1, 4, true]}      ## Name -> [Reihen zu je N, Teiler der Rate, Begrenzer am Ende]
const SCHLAEGE := {ninja_schuss = 4, ninja_patsch = 6, ninja_fern = 2, ninja_anlasser = 0, ninja_ab = 0}
const LAUTER := 1.8                        ## dB auf die fertige Welt bei vollem Laerm (mehr als 6 dB ueber der Beta darf es nicht werden)
const DECKEL := -1.5                       ## dBFS, hoechste Spitze der Welt
const DRUECK := {Umgebung = -5.5, FX = -4.0}                                 ## dB bei vollem Laerm (Martinshorn muss noch durchkommen)
static var _satz := {}                     ## Name -> Array[AudioStreamWAV]
static var _schlag := {}
static var _jobs := {}
static var _laerm := {}                    ## Ninja -> 0..1, wie laut sie gerade ist

var offen := true
var rpm := 0.0                             ## hoerbare Drehzahl
var _ex: AudioStreamPlayer3D; var _mo: AudioStreamPlayer3D; var _ha: AudioStreamPlayer3D; var _one: AudioStreamPlayer3D
var _s := {}                               ## Spieler -> [AudioStreamSynchronized, gesetzte Pegel]
var _da := ""; var _on := false; var _erst := true; var _seq := -1.0; var _gain := 0.0; var _load := 0.0; var _peak := 0.0; var _lim := 0.0; var _lim_x := 0.0; var _t := 0.0
var _gang := -1; var _folge: Array = []; var _patsch_t := 0.0; var _one_t := 0.0; var _druck := 0.0; var _stoss := 0.0; var _eigen := false; var _ort_neu := true; var _gas := 0.0; var _d := 4.0; var _stand := 0.0; var _n_alt := 0.0
var _noise := FastNoiseLite.new()

static func vorladen(topf := false) -> void:
	for n: String in ["ninja_topf" if topf else "ninja_offen", "ninja_motor", "ninja_hall"]:
		if not _satz.has(n) and not _jobs.has(n): _jobs[n] = WorkerThreadPool.add_task(_bauen.bind(n), false, "Ninjaklang")
static func bereit(topf := false) -> bool: return _satz.has("ninja_topf" if topf else "ninja_offen") and _satz.has("ninja_motor") and _satz.has("ninja_hall")
## Laeuft im Hintergrund: Datei holen und in Schleifen schneiden
static func _bauen(n: String) -> void:
	var out := []; var p := "res://assets/audio/motor/%s.wav" % n; var w: AudioStreamWAV = load(p) if ResourceLoader.exists(p) else null; var d: Array = DATEI[n]; var fx := {}
	if w:
		var b := w.data; var o := 0; var teil: int = d[1]
		for r: int in int(d[0]) + int(d[2]):
			for i in N:
				if r == int(d[0]) and i < N - 1: continue                                       # letzte Reihe: nur der Begrenzer
				var m := 2 if n == "ninja_motor" and r == 1 else teil; var len_: int = T.SPR[i] * T.REV[i] / m; var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = int(T.SPR[i] * T.REF / m)
				var q := b.slice(o * 2, (o + len_) * 2); q.append_array(q.slice(0, 16)); s.data = q; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = len_; out.append(s); o += len_
	if n == "ninja_hall":
		for k: String in SCHLAEGE:
			var a := []
			for i in maxi(1, SCHLAEGE[k]): var f := "res://assets/audio/fx/%s%s.wav" % [k, "_%d" % (i + 1) if SCHLAEGE[k] > 0 else ""]; if ResourceLoader.exists(f): a.append(load(f))
			fx[k] = a
	_fertig.call_deferred(n, out, fx)
static func _fertig(n: String, out: Array, fx: Dictionary) -> void:
	if _jobs.has(n): WorkerThreadPool.wait_for_task_completion(_jobs[n]); _jobs.erase(n)
	if out.is_empty(): push_warning("Ninjaklang fehlt: " + n)
	_satz[n] = out; if not fx.is_empty(): _schlag = fx

func _init() -> void: name = "Ninjaklang"; _noise.seed = get_instance_id() & 0xffff; _noise.frequency = .6
## topf = Serienanlage mit Endtopf verbaut (leise), sonst offenes Rohr
func setup(topf := false) -> void: offen = not topf; _ort_neu = true; vorladen(topf)

func _bauen_spieler(bus: StringName) -> void:
	var mk := func(ort: Vector3, us: float, grenz: float) -> AudioStreamPlayer3D:
		var p := AudioStreamPlayer3D.new(); p.position = ort; p.unit_size = us; p.bus = bus; p.max_db = 3.0; p.attenuation_filter_cutoff_hz = grenz; p.attenuation_filter_db = -20.0; p.panning_strength = .6; p.set_meta(&"schnell", _eigen); add_child(p); return p
	_ex = mk.call(Vector3(.16, .31, .28), 9.0, 5600.0); _mo = mk.call(Vector3(0, .45, -.05), 3.0, 5200.0); _ha = mk.call(Vector3(0, 1.5, 0), 26.0, 3000.0); _one = mk.call(Vector3(.16, .31, .33), 11.0, 6500.0)
	_ha.set_meta(&"schnell", false); _one.remove_meta(&"schnell"); var ps := AudioStreamPolyphonic.new(); ps.polyphony = 12; _one.stream = ps
func _einlegen() -> void:
	var satz := "ninja_offen" if offen else "ninja_topf"
	if _da == satz or not bereit(not offen): return
	var lief := _ex.playing; _stopp(); _da = satz; _s.clear()
	for q: Array in [[_ex, satz], [_mo, "ninja_motor"], [_ha, "ninja_hall"]]:
		var a: Array = _satz[q[1]]; if a.is_empty(): _da = ""; return
		var y := AudioStreamSynchronized.new(); y.stream_count = a.size(); var v := PackedFloat32Array(); v.resize(a.size()); v.fill(OFF)
		for i in a.size(): y.set_sync_stream(i, a[i]); y.set_sync_stream_volume(i, OFF)
		(q[0] as AudioStreamPlayer3D).stream = y; _s[q[0]] = [y, v, _nullen(a.size())]
	if lief: _ex.play(); _mo.play(); _ha.play()
static func _nullen(n: int) -> PackedFloat32Array: var u := PackedFloat32Array(); u.resize(n); return u
func _stopp() -> void: for p: AudioStreamPlayer3D in [_ex, _mo, _ha]: if p.playing: p.stop()
## Neue Pegel springen mitten in der Welle. Darum ziehen die Anteile (w) weich nach (_zieh je Bild), Tonhoehe und Gesamtpegel (dazu) folgen sofort
var _zieh := 1.0
func _setz(p: AudioStreamPlayer3D, i: int, w: float, dazu: float) -> void:
	var q: Array = _s[p]; var v: PackedFloat32Array = q[1]; var u: PackedFloat32Array = q[2]; w = lerpf(u[i], w, _zieh); u[i] = w; q[2] = u
	var g := linear_to_db(w) + dazu if w > .003 else OFF
	if absf(v[i] - g) > .04: v[i] = g; q[1] = v; (q[0] as AudioStreamSynchronized).set_sync_stream_volume(i, g)

func aus() -> void:
	if _ex: _stopp(); if _one.playing: _one.stop()
	_folge.clear(); _loslassen()
func _exit_tree() -> void: _loslassen()

func schlag(n: String, vol := 0.0, hoehe := 1.0) -> void:
	var a: Array = _schlag.get(n, []); if a.is_empty() or _one == null: return
	_one_t = 6.0; if not _one.playing: _one.play()
	var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic; if pb: pb.play_stream(a[randi() % a.size()], 0.0, vol, hoehe * randf_range(.95, 1.05))
## Knall aus dem Rohr. a 0..1: unter .5 patscht es, darueber schiesst es und die Haeuser antworten
func knall(a: float) -> void:
	if not offen: schlag("ninja_patsch", -20.0 + a * 6.0, .8); return
	if a < .5: schlag("ninja_patsch", -13.0 + a * 14.0, lerpf(1.25, .95, a * 2.0))
	else:
		schlag("ninja_schuss", -5.0 + a * 6.0, lerpf(1.12, .9, a * 2.0 - 1.0)); _stoss = maxf(_stoss, .6 + .4 * a)
		if a > .7: schlag("ninja_fern", -17.0 + a * 5.0)
	backfire.emit(clampf(a * 1.1, .1, 1.0))

## st = Zustand vom Moped, dop = Doppler, eigen = eigenes Moped
func takt(st: RefCounted, dt: float, dop: float, eigen: bool, bus: StringName) -> void:
	_eigen = eigen; if _ex == null: _bauen_spieler(bus)
	_einlegen(); _t += dt; _one_t -= dt; if _one_t < 0.0 and _one.playing: _one.stop()
	if _da == "": return
	if _ort_neu: _orte()
	_lauf(st, dt)
	if _gain > .001:
		if not _ex.playing: _ex.play(); _mo.play(); _ha.play()
		_mischen(st, dt, dop)
	elif _ex.playing: _stopp()
	_schuesse(st, dt); _druecken(_d, dt)

## Rohrende von der echten Muendung des Modells
func _orte() -> void:
	_ort_neu = false; var b := get_parent(); while b and b.get("visual") == null: b = b.get_parent()
	var v: Variant = b.get("visual") if b else null; if not (v is Node3D and v.has_method("marker")): return
	var m: Variant = v.marker("fx_exhaust"); if m is Node3D and m.is_inside_tree(): var q := to_local((m as Node3D).global_position); if q.length() < 2.0: _ex.position = q; _one.position = q + Vector3(0, 0, .05)

# --- An, Aus, Anlasser -----------------------------------------------------------------------------------------------------------------
func _lauf(st: RefCounted, dt: float) -> void:
	var will: bool = st.engine_on; var ruhig := absf(float(st.speed)) < 2.5
	if _erst:
		_erst = false; var ea := get_parent()
		if will and not (_eigen and ea and not bool(ea.get_meta("sofort", false))): _on = true; _gain = 1.0; rpm = st.rpm
	if will and not _on:
		_on = true; _gain = 0.0
		if ruhig: _seq = 0.0; rpm = 480.0; schlag("ninja_anlasser", -7.0 if _eigen else -10.0)
		else: _seq = -1.0; rpm = st.rpm
	elif not will and _on: _on = false; _seq = -1.0; _folge.clear(); schlag("ninja_ab", -9.0)
	if _seq >= 0.0:
		_seq += dt
		if _seq < .64 and not (st.throttle > .5 and _seq > .5): return
		_seq = maxf(_seq, .64); var q := (_seq - .64) / 1.25; _gain = minf(1.0, _gain + dt * 14.0)                                   # der erste Schlag sitzt, dann dreht sie hoch und faellt in den Leerlauf
		var ziel := lerpf(float(st.rpm), 4300.0, clampf(sin(clampf(q * 1.25, 0.0, 1.0) * PI), 0.0, 1.0)); rpm = lerpf(rpm, maxf(ziel, float(st.rpm) if st.throttle > .3 else 0.0), 1.0 - exp(-dt * 11.0)); _load = maxf(_load, .8 * sin(clampf(q * 2.2, 0.0, 1.0) * PI))
		if q >= 1.0: _seq = -1.0
		return
	if _on: _gain = minf(1.0, _gain + dt * 8.0); rpm = lerpf(rpm, maxf(float(st.rpm), 600.0), 1.0 - exp(-dt * 42.0))
	else: rpm = maxf(0.0, rpm - dt * (1500.0 + rpm * 2.4)); _gain = clampf((rpm - 260.0) / 700.0, 0.0, 1.0)

# --- Mischung --------------------------------------------------------------------------------------------------------------------------
func _kurve(l: float) -> float: return clampf((l - 22.0) * .32, -10.5, 0.0)          ## Umfang gestaucht: auch im Leerlauf laut
func _mischen(st: RefCounted, dt: float, dop: float) -> void:
	var l: float = st.load if _on else 0.0; if st.limiter: _lim = .14
	_zieh = 1.0 if _gain < .02 else 1.0 - exp(-dt * 15.0)
	_lim -= dt; _lim_x = move_toward(_lim_x, 1.0 if _lim > 0.0 and offen else 0.0, dt * 14.0); if _lim > 0.0: l = maxf(l, .9)
	if _seq < 0.0: _load = lerpf(_load, l, 1.0 - exp(-dt * (46.0 if l > _load else 24.0)))
	var jit := 1.0 + _noise.get_noise_1d(_t * 11.0) * lerpf(.030, .009, clampf(rpm / 6000.0, 0.0, 1.0)); var ps := maxf(.05, rpm / (60.0 * T.REF) * dop * jit)
	for p: AudioStreamPlayer3D in [_ex, _mo, _ha]: p.pitch_scale = ps
	var k := 0; while k < N - 2 and rpm >= T.RPM[k + 1]: k += 1
	var f := clampf(log(maxf(rpm, 1.0) / T.RPM[k]) / log(T.RPM[k + 1] / T.RPM[k]), 0.0, 1.0); f = f * f * (3.0 - 2.0 * f)
	var z := smoothstep(.34, .86, _load); var s := 1.0 - smoothstep(.03, .30, _load); var m := maxf(0.0, 1.0 - z - s); var hoch := clampf(rpm / 9500.0, 0.0, 1.1); var g0 := linear_to_db(maxf(_gain, .0001)); var laut: float = (LAUT.offen if offen else LAUT.topf) + g0; var frei := sqrt(1.0 - _lim_x)
	var alt := _n_alt; _n_alt = rpm; _stand = move_toward(_stand, 1.0 if st.gear == 0 and rpm > alt - 900.0 * dt else 0.0, dt * 5.0)      # ohne Gang auf fester Drehzahl zuendet sie jedes Mal, nur im Schub setzt sie aus
	for i in N:
		var w := pow(1.0 - f, .7) if i == k else (pow(f, .7) if i == k + 1 else 0.0)
		var sr := s * (1.0 - _stand) if i > 0 else s; var mr := m + s - sr
		if offen:
			_setz(_ex, i, w * sqrt(z) * frei, laut + _kurve(T.LEVEL[i])); _setz(_ex, N + i, w * sqrt(mr) * frei, laut + _kurve(T.LEVEL[N + i])); _setz(_ex, 2 * N + i, w * sqrt(sr) * frei, laut + _kurve(T.LEVEL[2 * N + i]) - 3.0 - 5.0 * minf(1.0, i / 3.0))      # Gas weg: in den Aufnahmen faellt sie um 8 dB, erst dadurch stehen die Schuesse frei
		else: _setz(_ex, i, w * sqrt(z + m * .5), laut + _kurve(T.LEVEL[i])); _setz(_ex, N + i, w * sqrt(s + m * .5), laut + _kurve(T.LEVEL[2 * N + i]) - 3.0)
		_setz(_mo, i, w, g0 - 15.0 + hoch * 8.0 + _load * 2.0); _setz(_mo, N + i, w * clampf(_load * 1.2, 0.0, 1.0), g0 - 12.0 + hoch * 8.0); _setz(_ha, i, w * frei, g0 - 3.0 + hoch * 3.0)
	if offen: _setz(_ex, 3 * N, sqrt(_lim_x), laut + _kurve(T.LEVEL[3 * N]))
	_setz(_ha, N, sqrt(_lim_x), g0)
	# Von vorn mehr Motor, von hinten mehr Rohr; weit weg traegt der Hall. Im Helm bleibt das Rohr da: es ist einfach zu laut
	var cam := get_viewport().get_camera_3d(); var vorn := 0.0; var d := 4.0
	if cam: var v := cam.global_position - global_position; d = v.length(); vorn = -global_basis.z.dot(v.normalized()) if d > 1.5 else 0.0
	_d = d; _ex.volume_db = -clampf(vorn, 0.0, 1.0) * 3.0; _mo.volume_db = clampf(vorn, -.5, 1.0) * 2.0; _ha.volume_db = (LAUT.offen if offen else LAUT.topf) - lerpf(21.0, 13.0, smoothstep(12.0, 110.0, d)) + lerpf(-6.0, 0.0, maxf(_load, hoch * .5))

# --- Schuesse und Patschen ------------------------------------------------------------------------------------------------------------------
func _schuesse(st: RefCounted, dt: float) -> void:
	if not _on or _seq >= 0.0: _peak = 0.0; return
	var gas: float = st.throttle; _peak = maxf(_peak - dt * 1.4, float(st.load)); var heiss := smoothstep(3200.0, 9000.0, rpm)
	if _lim > 0.0:                                                                           # Begrenzer: unverbrannt ins Rohr
		if randf() < dt * 5.0 and _folge.is_empty(): knall(randf_range(.35, .75))
	elif _peak > .5 and st.load < .12 and gas < .2 and rpm > 3000.0:                         # Gas weg nach Last: Schuss, dann Patschen bis sie unten ist
		var t := _t + randf_range(.05, .12); var a := _peak; _peak = 0.0
		if st.gear == _gang or randf() < .5:
			if randf() < .30 + .6 * heiss: _folge.append([t, randf_range(.6, .75) + .25 * heiss * a]); t += randf_range(.09, .22)
			for i in int(randf_range(1.0, 2.5 + 4.0 * heiss)): _folge.append([t, clampf(randf_range(.15, .5) + (.25 if randf() < .2 * heiss else 0.0), 0.0, 1.0)]); t += randf_range(.05, .19)
	elif st.load < .06 and gas < .05 and rpm > 2700.0 and absf(float(st.speed)) > 2.0:
		_patsch_t -= dt; if _patsch_t <= 0.0: _patsch_t = randf_range(.12, .75) / (.35 + heiss); knall(randf_range(.08, .42 + .2 * heiss))
	if _gang >= 0 and st.gear != _gang and rpm > 5500.0 and randf() < .55: _folge.append([_t + .04, randf_range(.35, .8)])
	_gang = st.gear
	if gas > .45 and _gas < .2 and _folge.size() > 1: _folge.resize(1)                      # wieder am Gas: Ruhe im Rohr
	_gas = gas
	while not _folge.is_empty() and _folge[0][0] <= _t: knall(_folge.pop_front()[1])

# --- Laerm: lauter als alle anderen und alles andere weg ------------------------------------------------------------------------------------------
## Die Kompressoren auf Motor und Welt halten jeden Motor auf derselben Lautstaerke. Darum hebt die Ninja die fertige Welt an ("NinjaHub", dahinter der Begrenzer "NinjaLaut" am Ende von Welt:
## bis LAUTER dB, Spitzen bleiben unter DECKEL) und drueckt Umgebung, Effekte und Musik zurueck ("NinjaDruck" je Bus). Beides sitzt VOR den Reglern der Busse,
## die gelten also weiter; ist keine Ninja in der Naehe, sind beide aus. Mehrere Ninjas: die lauteste zaehlt.
func _druecken(d: float, dt: float) -> void:
	var nah := 1.0 if _eigen else .8 * (1.0 - smoothstep(5.0, 30.0, d)); var hoch := smoothstep(1800.0, 8500.0, rpm); _stoss = move_toward(_stoss, 0.0, dt * 3.2)
	var ziel := maxf((.06 + .94 * maxf(maxf(_load * lerpf(.6, 1.0, hoch), hoch * .45), _lim_x)) * _gain, _stoss) * nah if offen else 0.0
	_druck = lerpf(_druck, ziel, 1.0 - exp(-dt * (20.0 if ziel > _druck else 3.0))); var ich := get_instance_id(); if _druck > .01: _laerm[ich] = _druck
	else: _laerm.erase(ich)
	_anwenden()
	if _druck > .15: get_tree().call_group(&"music", &"duck", -7.0 * _druck, .25)
static func _anwenden() -> void:
	var x := 0.0; for v: float in _laerm.values(): x = maxf(x, v)
	var mb := AudioServer.get_bus_index("Motor"); if mb >= 0: x *= 0.0 if AudioServer.is_bus_mute(mb) else smoothstep(-26.0, -8.0, AudioServer.get_bus_volume_db(mb))      # Motorregler unten: dann auch nichts anheben und nichts wegdruecken
	var h := _effekt("Welt", "NinjaHub", x) as AudioEffectAmplify; if h: h.volume_db = LAUTER * x      # Anheben getrennt vom Begrenzer dahinter
	_effekt("Welt", "NinjaLaut", x)
	for n: String in DRUECK: var e := _effekt(n, "NinjaDruck", x) as AudioEffectAmplify; if e: e.volume_db = float(DRUECK[n]) * x
## Eigener Effekt am Ende eines Busses: wird beim ersten Laerm angelegt, danach nur noch an- und ausgeschaltet
static func _effekt(bus: String, was: String, x: float) -> AudioEffect:
	var b := AudioServer.get_bus_index(bus); if b < 0: return null
	for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
		var e := AudioServer.get_bus_effect(b, i)
		if e.resource_name != was: continue
		if AudioServer.is_bus_effect_enabled(b, i) != (x > 0.0): AudioServer.set_bus_effect_enabled(b, i, x > 0.0)
		return e
	if x <= 0.0: return null
	var neu: AudioEffect = AudioEffectAmplify.new() if was != "NinjaLaut" else AudioEffectHardLimiter.new(); if neu is AudioEffectHardLimiter: neu.ceiling_db = DECKEL; neu.release = .08
	neu.resource_name = was; AudioServer.add_bus_effect(b, neu); return neu
func _loslassen() -> void: _druck = 0.0; _stoss = 0.0; if _laerm.erase(get_instance_id()): _anwenden()
