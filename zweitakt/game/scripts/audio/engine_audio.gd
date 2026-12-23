extends Node3D
## Zweitakt-Klang eines Mopeds: setup(bike_id, cfg), dann je Bild update_state(st, dt). Laeuft genauso fuer andere Spieler.
##
## Alle Schleifen (11 Drehzahlen x Zug/Schub/Teillast) kommen aus der Gasdynamik-Simulation (tools/synth_audio_motor.py) und laufen
## phasenstarr in EINEM AudioStreamSynchronized: pitch_scale = Drehzahl / 750. Ueberblenden klingt darum wie ein Motor, nicht wie zwei.
## Auspuff und Triebwerk (Mechanik + Ansaugen) sind zwei Schallquellen an ihrer echten Stelle.
const T := preload("res://scripts/audio/engine_table.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Roll := preload("res://scripts/audio/roll_audio.gd")
signal backfire(strength: float)           ## Knall im Auspuff 0..1 - fuer Flammen (bike_fx)
const N := 11
## je Auspuffart: Pegel bei Volllast dB, Neigung zum Knallen
const KIND := {stock = [0.0, 0.06], sport = [1.5, 0.35], resonanz = [2.8, 0.75], doppel = [2.5, 1.0]}
const OFF := -80.0
static var _bank := {}

var cc := "50"; var kind := "stock"; var rocket := false; var filter_db := 0.0
var rpm := 0.0                             ## hoerbare Drehzahl
var roll: Node3D
var _ex: AudioStreamPlayer3D; var _mo: AudioStreamPlayer3D; var _one: AudioStreamPlayer3D
var _exs: AudioStreamSynchronized; var _mos: AudioStreamSynchronized
var _ev := PackedFloat32Array(); var _mv := PackedFloat32Array(); var _lev := PackedFloat32Array()
var _nit: AudioStreamPlayer3D; var _nit_kind := ""
var _ref := 18.0; var _load := 0.0; var _peak := 0.0; var _gain := 0.0; var _t := 0.0; var _dop := 1.0; var _dist := -1.0
var _on := false; var _seq := -1.0; var _seq_n := 0; var _first := true; var _nit_was := false; var _gear := -1; var _lim := 0.0; var _cut := 0.0
var _pops: Array[float] = []; var _pop_k := 0.6
var _own := true; var _ready_ok := false
var _noise := FastNoiseLite.new()

static func bank(n: String) -> Array:
	if _bank.has(n): return _bank[n]
	var out := []; var p := "res://assets/audio/motor/%s.wav" % n
	var w: AudioStreamWAV = load(p) if ResourceLoader.exists(p) else null
	if w == null: push_warning("Motorklang fehlt: " + n); _bank[n] = out; return out
	var idx := []
	if n.begins_with("auspuff"): idx = range(N) + range(N) + Array(T.TEIL)
	else: idx = range(N) + range(N)
	var d := w.data; var o := 0
	for i: int in idx:
		var len_ := T.SPR[i] * T.REV[i]; var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = int(T.SPR[i] * T.REF)
		var b := d.slice(o * 2, (o + len_) * 2); b.append_array(b.slice(0, 16))                # Anfang angehaengt: Interpolation ueber die Naht stimmt
		s.data = b; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = len_; out.append(s); o += len_
	_bank[n] = out; return out

func setup(bike_id: String, cfg: Dictionary) -> void:
	var parts: Dictionary = cfg.get("parts", {}); var g := get_node_or_null("/root/Game")
	var part := func(slot: String) -> Dictionary: return g.part(str(parts.get(slot, ""))) if g else {}
	var ccm := float(part.call("zylinder").get("mods", {}).get("ccm", 50))
	var c := "50" if ccm < 57.0 else ("80" if ccm < 105.0 else "125"); var k := str(part.call("auspuff").get("visual", "stock"))
	if not KIND.has(k): k = "stock"
	if k == "doppel" and c == "50": k = "resonanz"
	rocket = str(part.call("extra").get("visual", "")) == "rakete"
	var lf: Dictionary = part.call("luftfilter"); filter_db = [0.0, 5.0, 9.0][clampi(int(lf.get("level", 0)), 0, 2)]
	if _ex == null: _build()
	if c != cc or k != kind or not _ready_ok: cc = c; kind = k; _load_bank()
	if roll and roll.has_method("setup"): roll.setup(bike_id, cfg)

func _build() -> void:
	name = "Motorklang"; _noise.seed = get_instance_id() & 0xffff; _noise.frequency = .6
	var mk := func(pos: Vector3, us: float) -> AudioStreamPlayer3D:
		var p := AudioStreamPlayer3D.new(); p.position = pos; p.unit_size = us; p.bus = &"Motor"; p.max_db = 3.0; p.attenuation_filter_cutoff_hz = 5200.0; p.attenuation_filter_db = -20.0; p.panning_strength = .6; add_child(p); return p
	_ex = mk.call(Vector3(.18, .32, .72), 6.0); _mo = mk.call(Vector3(0, .42, -.05), 3.2); _one = mk.call(Vector3(.18, .32, .78), 8.0)
	var ps := AudioStreamPolyphonic.new(); ps.polyphony = 10; _one.stream = ps
	roll = Roll.new(); add_child(roll)

func _load_bank() -> void:
	var a := bank("auspuff_%s_%s" % [cc, kind]); var b := bank("motor_" + cc); _ready_ok = false
	if a.is_empty(): return
	_exs = AudioStreamSynchronized.new(); _exs.stream_count = a.size(); _mos = AudioStreamSynchronized.new(); _mos.stream_count = b.size()
	_ev.resize(a.size()); _mv.resize(b.size()); _ev.fill(OFF); _mv.fill(OFF)
	for i in a.size(): _exs.set_sync_stream(i, a[i]); _exs.set_sync_stream_volume(i, OFF)
	for i in b.size(): _mos.set_sync_stream(i, b[i]); _mos.set_sync_stream_volume(i, OFF)
	_lev = PackedFloat32Array(T.LEVEL.get("%s_%s" % [cc, kind], []))
	if _lev.size() < a.size(): _lev.resize(a.size())
	_ref = -99.0
	for i in N: _ref = maxf(_ref, _lev[i])
	var run := _ex.playing; _ex.stop(); _mo.stop(); _ex.stream = _exs; _mo.stream = _mos; _ready_ok = true
	if run: _ex.play(); _mo.play()

func _set_ex(i: int, db: float) -> void:
	if absf(_ev[i] - db) > .04: _ev[i] = db; _exs.set_sync_stream_volume(i, db)
func _set_mo(i: int, db: float) -> void:
	if absf(_mv[i] - db) > .04: _mv[i] = db; _mos.set_sync_stream_volume(i, db)

func shot(n: String, vol := 0.0, pitch := 1.0) -> void:
	var s := Sfx.stream(n)
	if s == null: return
	if not _one.playing: _one.play()
	var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic; var d := Sfx.def(n)
	if pb: pb.play_stream(s, 0.0, float(d[0]) + vol, pitch * (1.0 + randf_range(-1, 1) * float(d[2])))

func update_state(st: RefCounted, dt: float) -> void:
	if _ex == null or not is_inside_tree() or dt <= 0.0: return
	_t += dt; var bike := get_parent(); _own = bike == null or not bool(bike.get("remote"))
	var cam := get_viewport().get_camera_3d(); var d := cam.global_position.distance_to(global_position) if cam else 4.0
	roll.update_state(st, dt, d, _own)
	if d > 380.0: _halt(); _dist = -1.0; return
	# --- Doppler: aus der Abstandsaenderung, bei der eigenen Verfolgerkamera ausgeblendet
	var vr := (d - _dist) / dt if _dist >= 0.0 else 0.0
	_dist = d
	if absf(vr) > 110.0: vr = 0.0
	_dop = lerpf(_dop, 343.0 / (343.0 + vr * smoothstep(7.0, 16.0, d)), 1.0 - exp(-dt * 9.0))
	_engine(st, dt)
	if _gain > .001 and _ready_ok:
		if not _ex.playing: _ex.play(); _mo.play()
		_mix(st, dt, cam, d)
	elif _ex.playing: _ex.stop(); _mo.stop()
	_extras(st, dt)

func _halt() -> void:
	if _ex.playing: _ex.stop(); _mo.stop()
	if _nit and _nit.playing: _nit.stop()

# --- An, Aus, Kickstarter ------------------------------------------------------------------------------------------------
func _engine(st: RefCounted, dt: float) -> void:
	var want: bool = st.engine_on
	if _first:
		_first = false
		if want and not (_own and not bool(get_meta("sofort", false))): _on = true; _gain = 1.0; rpm = st.rpm
	if want and not _on: _on = true; _seq = 0.0; _seq_n = 0; _gain = 0.0; rpm = 250.0
	elif not want and _on:
		_on = false; _seq = -1.0; shot("abstellen", -7.0)
	if _seq >= 0.0:
		_seq += dt
		if _seq_n == 0: shot("kick", -7.0); _seq_n = 1
		elif _seq_n == 1 and _seq > .58: shot("kick", -6.0, 1.05); _seq_n = 2
		elif _seq_n == 2 and _seq > .80: _seq_n = 3; rpm = 700.0                              # er kommt
		if _seq_n < 3 and st.throttle > .4 and _seq > .25: _seq_n = 3; rpm = 900.0; _seq = maxf(_seq, .8)
		if _seq_n == 3:
			var q := (_seq - .80) / 1.0; _gain = minf(1.0, _gain + dt * 7.0)
			var tgt := lerpf(1100.0, 3600.0, clampf(sin(clampf(q, 0.0, 1.0) * PI) * 1.25, 0.0, 1.0))
			rpm = lerpf(rpm, maxf(tgt, st.rpm if st.throttle > .3 else 0.0), 1.0 - exp(-dt * 13.0)); _load = maxf(_load, .75 * sin(clampf(q * 1.4, 0.0, 1.0) * PI))
			if q >= 1.0: _seq = -1.0
		return
	if _on: _gain = minf(1.0, _gain + dt * 6.0); rpm = lerpf(rpm, maxf(st.rpm, 500.0), 1.0 - exp(-dt * 42.0))
	else:
		rpm = maxf(0.0, rpm - dt * (900.0 + rpm * 1.9))                                      # auslaufen
		_gain = clampf((rpm - 160.0) / 700.0, 0.0, 1.0) if rpm > 160.0 else 0.0

# --- Mischung -------------------------------------------------------------------------------------------------------------
func _mix(st: RefCounted, dt: float, cam: Camera3D, d: float) -> void:
	var L: float = st.load if _on else 0.0
	if st.limiter:                                                                           # Begrenzer: Zuendung setzt hoerbar aus
		_lim = .16
	_lim -= dt
	if _lim > 0.0:
		_cut += dt * 15.0; L = 1.0 if fposmod(_cut, 1.0) < .52 else 0.0
		if kind != "stock" and randf() < dt * 7.0: _pop(.55)
	_load = lerpf(_load, L, 1.0 - exp(-dt * (48.0 if L > _load else (60.0 if _lim > 0.0 else 26.0))))
	var jit := 1.0 + _noise.get_noise_1d(_t * 9.0) * lerpf(.022, .004, clampf(rpm / 6000.0, 0.0, 1.0))
	var ps := maxf(.05, rpm / (60.0 * T.REF) * _dop * jit); _ex.pitch_scale = ps; _mo.pitch_scale = ps
	# Nachbar-Drehzahlen
	var k := 0
	while k < N - 2 and rpm >= T.RPM[k + 1]: k += 1
	var f := clampf(log(maxf(rpm, 1.0) / T.RPM[k]) / log(T.RPM[k + 1] / T.RPM[k]), 0.0, 1.0); f = f * f * (3.0 - 2.0 * f)
	var z := smoothstep(.34, .86, _load); var s := 1.0 - smoothstep(.03, .30, _load); var m := maxf(0.0, 1.0 - z - s)
	var base := linear_to_db(maxf(_gain, .0001)) + float(KIND[kind][0]) + (1.5 if st.nitro > .1 and not rocket else 0.0)
	for i in N:
		var w := (pow(1.0 - f, .7) if i == k else (pow(f, .7) if i == k + 1 else 0.0)); var ti := i - T.TEIL[0]; var has: bool = ti >= 0 and ti < T.TEIL.size()
		if w < .003:
			_set_ex(i, OFF); _set_ex(N + i, OFF); _set_mo(i, OFF); _set_mo(N + i, OFF)
			if has: _set_ex(2 * N + ti, OFF)
			continue
		var wz := z if has else z + m * .5; var ws := s if has else s + m * .5; var g := linear_to_db(w) + base
		_set_ex(i, g + linear_to_db(sqrt(wz)) + _curve(_lev[i]) if wz > .0001 else OFF)
		_set_ex(N + i, g + linear_to_db(sqrt(ws)) + _curve(_lev[N + i]) - 4.5 if ws > .0001 else OFF)
		if has: _set_ex(2 * N + ti, g + linear_to_db(sqrt(m)) + _curve(_lev[2 * N + ti]) if m > .0001 else OFF)
		var r := linear_to_db(w) + linear_to_db(maxf(_gain, .0001)); var up := clampf(rpm / 9000.0, 0.0, 1.2)
		_set_mo(i, r - 12.0 + up * 10.0 + _load * 2.0)
		_set_mo(N + i, r - 8.0 + up * 7.0 + filter_db + linear_to_db(maxf(.05, _load)) if _load > .04 else OFF)
	# Richtwirkung: von vorn hoert man mehr Motor, von hinten mehr Auspuff. Im Helm dumpf und mit viel Ansaugen
	var front := 0.0; var helm := 0.0
	if cam:
		var v := (cam.global_position - global_position); front = -global_basis.z.dot(v.normalized()) if d > 1.5 else 0.0
		if _own: helm = 1.0 - smoothstep(1.35, 2.0, d)
	_ex.volume_db = -clampf(front, 0.0, 1.0) * 3.0 - helm * 4.0; _mo.volume_db = clampf(front, -.5, 1.0) * 2.0 + helm * 2.0
	if _own: _helmet(helm, dt)

## Schalldruck der Simulation -> Mischpegel: 0 dB beim lautesten Punkt dieses Auspuffs, Umfang auf 45 % gestaucht, nach unten begrenzt (sonst waere der Leerlauf im Spiel unhoerbar)
func _curve(l: float) -> float: return clampf((l - _ref) * .45, -11.5, 0.0)

var _hv := -1.0
func _helmet(h: float, dt: float) -> void:
	h = move_toward(maxf(_hv, 0.0), h, dt * 5.0) if _hv >= 0.0 else h
	if absf(h - _hv) < .001: return
	_hv = h; var b := AudioServer.get_bus_index("Motor")
	if b < 0 or AudioServer.get_bus_effect_count(b) == 0: return
	var e := AudioServer.get_bus_effect(b, 0) as AudioEffectEQ
	if e: AudioServer.set_bus_effect_enabled(b, 0, h > .01); e.set_band_gain_db(0, 1.5 * h); e.set_band_gain_db(1, 3.0 * h); e.set_band_gain_db(2, 2.0 * h); e.set_band_gain_db(3, -1.0 * h); e.set_band_gain_db(4, -5.0 * h); e.set_band_gain_db(5, -10.0 * h)

# --- Knaller, Schalten, Nitro, Rakete -----------------------------------------------------------------------------------------
func _pop(a: float) -> void:
	shot("knall", -18.0 + a * 11.0 + (0.0 if kind != "stock" else -6.0), lerpf(1.25, .85, a) * ({"50": 1.15, "80": 1.0, "125": .88}[cc] as float)); backfire.emit(clampf(a * float(KIND[kind][1]) + .15, 0.0, 1.0))

func _extras(st: RefCounted, dt: float) -> void:
	if _on and _seq < 0.0:
		_peak = maxf(_peak - dt * 2.2, st.load)
		if _peak > .55 and st.load < .10 and rpm > 4300.0:                                     # Gas weg nach Volllast
			_peak = 0.0; var q: float = float(KIND[kind][1]); var n := 0
			if randf() < q * 1.1: n = 1 + int(randf() * q * 5.0 * clampf(rpm / 9000.0, .3, 1.2))
			if st.gear != _gear and n > 1: n = 1                                               # beim Schalten nur einer
			var t := randf_range(.03, .10)
			for i in n: _pops.append(_t + t); t += randf_range(.05, .24)
		if _gear >= 0 and st.gear != _gear:
			shot("schalt_klack", 0.0 if _own else -6.0)
			if kind != "stock" and randf() < float(KIND[kind][1]) * .35: _pops.append(_t + .05)
		_gear = st.gear
		while not _pops.is_empty() and _pops[0] <= _t: _pops.pop_front(); _pop(randf_range(.35, 1.0))
	else: _pops.clear()
	var nit: float = st.nitro; var nk := "rakete" if rocket else "nitro"
	if nit > .03:
		if _nit == null or _nit_kind != nk:
			if _nit: _nit.queue_free()
			_nit = Sfx.loop(nk + "_loop", self, 0.0, false); _nit.position = Vector3(0, .55 if rocket else .35, .7); _nit_kind = nk
		if not _nit_was: shot(nk + "_start"); _nit_was = true
		if not _nit.playing: _nit.play(randf() * 1.5)
		_nit.volume_db = float(Sfx.def(nk + "_loop")[0]) + linear_to_db(maxf(nit, .001)); _nit.pitch_scale = _dop * (.92 + .12 * nit)
	else:
		_nit_was = false
		if _nit and _nit.playing: _nit.stop()
