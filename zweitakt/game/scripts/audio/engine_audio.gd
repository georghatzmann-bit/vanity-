extends Node3D
## Zweitakt-Klang eines Mopeds: setup(bike_id, cfg), dann je Bild update_state(st, dt). Laeuft genauso fuer andere Spieler.
##
## Zwei Bauweisen (Quellen in docs/QUELLEN.md):
## 1. BAENDER (alle Simson und die Beta, 0.2.2 zweiter Durchgang): motor_stimmen.gd spielt immer nur EINE echte Aufnahme, huepft an Naehten und blendet Stufen- und
##    Lastwechsel kurz und auf den Wert genau ueber. Saetze: motor_table.gd, gebaut mit tools/synth_audio_band.py. Ansaugen steckt in der Aufnahme, ein offener Filter hebt es an.
## 2. SCHLEIFEN (nur noch Jetforce, dort aus der eigenen Aufnahme): 11 Drehzahlen x Zug/Schub/Teillast in einem AudioStreamSynchronized (tools/synth_audio_jet.py),
##    dazu leise das Triebwerk als zweite Schallquelle. pitch_scale = Drehzahl / 750.
##
## Welche Teile was tun: engine.gd klang(cfg) sagt laut/hell/knall/basis aller Teile zusammen, dazu Auspuff-Bauart (BAUART), Hubraum, Turbo,
## Triebwerk, Rakete, Nitro, Huepf-Zylinder, Kuehlgeblaese und geradverzahnter Primaertrieb. "hell" und "dumpf" macht der Klangregler auf dem Bus MotorIch
## (nur eigenes Moped). Krankheiten (Klopfen, loser Kruemmer, Lager ...) steuert defekt_audio.gd ueber zusatz().
## Motorsaetze werden im Hintergrund geladen: vorladen(cfg). Bis ein neuer Satz da ist, laeuft der alte weiter.
const Faeden := preload("res://scripts/core/faeden.gd")
const T := preload("res://scripts/audio/engine_table.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Roll := preload("res://scripts/audio/roll_audio.gd")
const Defekt := preload("res://scripts/audio/defekt_audio.gd")
const Raum := preload("res://scripts/audio/raum.gd")
const Stimmen := preload("res://scripts/audio/motor_stimmen.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const AutoTon := preload("res://scripts/audio/auto_audio.gd")          ## Opel Rocks: tiefer, ohne Kette, mit Tueren, Blinker, Musikanlage
const Elektro := preload("res://scripts/audio/elektro_audio.gd")      ## E Ride: eigener, leiser Klang statt der Zweitakt-Saetze
const Ninja := preload("res://scripts/audio/ninja_audio.gd")         ## Kawasaki: Viertakt, offenes Rohr
var strom: Node3D
signal backfire(strength: float)           ## Knall im Auspuff 0..1 - fuer Flammen (bike_fx)
const N := 11
## Auspuff-Bauart (visual im Katalog) -> eigener Schleifensatz. Was hier fehlt, nimmt "basis" aus dem Katalog.
const BAUART := {kurz = "offen", flammen = "offen", titan = "titan"}
const SAETZE := ["stock", "sport", "resonanz", "doppel", "offen", "titan"]
## Mopeds, die ab Werk anders klingen als eine Simson: eigener Satz statt "stock"/"sport" [Satz, lauter dB, heller]. Beta = echte 50er Enduro, mit Rennauspuff eine echte 50er mit Rennsatz; Jetforce = das echte Moped des Auftraggebers (tools/synth_audio_jet.py), jet_renn genau wie aufgenommen
const EIGEN := {beta = {stock = ["50_sport", -1.0, -.25], resonanz = ["50_resonanz", 0.0, 0.0]}, jet = {stock = ["jet_stock", -1.6, -.05], sport = ["jet_sport", 0.0, -.08], resonanz = ["jet_renn", 1.0, -.25], doppel = ["jet_renn", 1.0, -.2], offen = ["jet_renn", 1.0, -.1], titan = ["jet_renn", 1.0, 0.0]}}
## Baender: welcher Satz ab Werk und bei der Beta gilt, Rest <Hubraum>_<Bauart>. Dahinter der Eintrag in T.LEVEL fuer die Lautstaerke ueber der Drehzahl
const WERK := {schwalbe = "schwalbe", star = "schwalbe", habicht = "schwalbe"}
const BETA := {stock = ["beta_stock", "50_sport"], sonst = ["beta_renn", "50_resonanz"]}
const NENN := {"50": 50.0, "80": 77.0, "125": 122.0}                 ## Hubraum, fuer den der Satz gerechnet ist
const GEBLAESE := {star = 1.0, habicht = 1.0, sr50 = .8}             ## Mopeds mit Kuehlgeblaese (im Katalog ueberschreibbar: bikes.<id>.geblaese)
const OFF := -80.0
const ANLASSER_DB := -6.0
const ANSPRINGEN_DB := -6.0
static var _bank := {}
static var _jobs := {}                     ## Satz -> Aufgabe im Hintergrund
const FREMDE := 5                          ## so viele fremde Motoren klingen hoechstens zugleich (die naechsten)
static var _fremde := {}                   ## fremde Motoren: instance_id -> [Abstand zum Ohr, ms]
var _dran := true; var _one_t := 0.0       ## fremder Motor: unter den naechsten; Knaller-Kanal: Sekunden bis er schlaeft

var cc := "50"; var kind := "stock"; var kurz := false; var filter_db := 0.0
var laut := 0.0; var hell := 0.0; var knallt := .06; var extra := "ohne"; var turbo := 0.0; var flammen := false; var geblaese := 0.0; var gerade := false
var krank: Node3D                          ## defekt_audio.gd, nur beim eigenen Moped
var aussetzer := 0.0                       ## dB, die der Motor gerade durch einen Zuendaussetzer verliert
var _will := []; var _habe := []; var _ort_neu := true; var _k := 0; var _f := 0.0; var _ps := 1.0; var _zu := {}
var _lad := 0.0; var _gas := 0.0; var _kk := 0.0; var _kratzt := 0.0; var _hebel := false; var _klemm := 0.0; var _fehl := false; var _flam := 0.0; var _flam_t := 0.0; var _ruecke := 0
var klemm_stumm := 0.0
var roller := false                       ## Riemen und E-Starter statt Kickstarter (Jetforce)
var _start := -1                           ## laufender Anlasser-Klang
var _start_db := 0.0
var _warm := -999.0; var _kalt := 0.0; var _tritt := 0.0      ## wann er zuletzt lief (kalt: ein Tritt mehr, Standgas unruhiger), Dauer des vergeblichen Tritts
var rpm := 0.0                             ## hoerbare Drehzahl
var roll: Node3D
var _ex: AudioStreamPlayer3D; var _mo: AudioStreamPlayer3D; var _one: AudioStreamPlayer3D
var _exs: AudioStreamSynchronized; var _mos: AudioStreamSynchronized
var _ev := PackedFloat32Array(); var _mv := PackedFloat32Array(); var _lev := PackedFloat32Array()
var _nit: AudioStreamPlayer3D; var _nit_kind := ""
var _ref := 18.0; var _load := 0.0; const LUFT: Array[float] = [0.0, 0.0, 0.0, 0.0, 1.0, 4.0]      ## Zweitakter: bei 8 bis 14 kHz fehlten gegen die Aufnahmen 5 bis 6 dB (Raten der Baender, Abstand der Kamera)
const MEHR := 3.0                          ## dB: das obere Ende der Baender lauter, das Standgas bleibt, wo es war
var _zu_ist := 0.0; var _zu_soll := 0.0    ## Klangfarbe bei geschlossenem Gas, 0..1 (Beta negativ)
var _last_roh := 0.0; var _last_lang := 0.0; var _peak := 0.0; var _gain := 0.0; var _t := 0.0; var _dop := 1.0; var _dist := -1.0
var _on := false; var _seq := -1.0; var _seq_n := 0; var _first := true; var _nit_was := false; var _gear := -1; var _lim := 0.0; var _cut := 0.0
var _pops: Array[float] = []; var _pop_k := 0.6
var _own := true; var _ready_ok := false
var _noise := FastNoiseLite.new()
var _st: Stimmen; var _band := ""; var _saug := 0.0; var _saug_ist := 0.0      ## Baender: Abspieler, laufender Satz, Ansaugen in dB

## Laedt alles, was dieses Moped braucht, im Hintergrund. Aufrufen, sobald feststeht, womit gefahren wird (Ladeschirm, Werkstatt, Haendler).
static func elektrisch(cfg: Dictionary) -> bool: return str((Motor._catalog().bikes.get(cfg.get("bike", "s51"), {}) as Dictionary).get("antrieb", "")) == "elektro"
static func viertakt(cfg: Dictionary) -> bool: return str((Motor._catalog().bikes.get(cfg.get("bike", "s51"), {}) as Dictionary).get("antrieb", "")) == "viertakt"
static func _topf(cfg: Dictionary) -> bool: return float(Motor.klang(cfg).laut) < (2.0 if _viertaktsatz(cfg) == "ninja" else .65)      ## Serienanlage verbaut = leise
static func _viertaktsatz(cfg: Dictionary) -> String: return "r125" if str(cfg.get("bike", "")) in ["r125", "rieju"] else "ninja"
## Schuss der Ninja: Flamme am Rohr, und neben geparkten Autos geht auch mal eine Alarmanlage an
func _schuss(x: float) -> void:
	backfire.emit(x); if x < .75 or not _own: return
	var g := get_node_or_null("/root/Game"); var w: Variant = g.world if g else null; var l: Variant = w.sys.get("life") if w is Node and w.get("sys") is Dictionary else null; if l is Node and l.get("parkend") != null and is_instance_valid(l.parkend) and randf() < .5: l.parkend.erschrecken(global_position, x)
static func vorladen(cfg: Dictionary) -> void:
	if viertakt(cfg): Ninja.vorladen(_topf(cfg), _viertaktsatz(cfg))
	if elektrisch(cfg): Elektro.vorladen()
	for n: String in _namen(cfg): _anfordern(n)
static func _namen(cfg: Dictionary) -> Array:
	if elektrisch(cfg) or viertakt(cfg): return []
	var c := _wahl(cfg); var bd := _band_satz(str(cfg.get("bike", "s51")), c); if bd != "": return ["band_" + bd, "band_" + bd]
	var e: Array = (EIGEN.get(str(cfg.get("bike", "s51")), {}) as Dictionary).get(c.kind, [])
	if not e.is_empty(): return ["auspuff_" + str(e[0]), "motor_50" if c.cc == "50" else "motor_80"]
	var g: String = "50k" if c.kurz else str(c.cc)
	return ["auspuff_%s_%s" % [g if c.kind == "stock" else c.cc, c.kind], "motor_" + g]
static func _band_satz(bike: String, c: Dictionary) -> String:
	if bike == "jet": return ""
	var n: String = "%s_%s" % [c.cc, c.kind]
	if bike == "beta": n = (BETA.stock if c.kind == "stock" else BETA.sonst)[0]
	elif c.kind == "stock" and c.cc == "50": n = WERK.get(bike, "s51")
	return n if Stimmen.gibt(n) and ResourceLoader.exists("res://assets/audio/motor/band_%s.res" % n) else ""
## Zylinderklasse und Auspuffsatz aus der Konfiguration
static func _wahl(cfg: Dictionary) -> Dictionary:
	var k: Dictionary = Motor.klang(cfg); var p: Dictionary = Motor.params(cfg); var m: Dictionary = (Motor._catalog().bikes.get(cfg.get("bike", "s51"), {}).get("stock", {}) as Dictionary).duplicate(); m.merge(cfg.get("parts", {}), true)
	var ccm := float(p.ccm); var c := "50" if ccm < 57.0 else ("80" if ccm < 105.0 else "125"); var b: String = BAUART.get(str(Motor.part(str(m.get("auspuff", ""))).get("visual", "")), str(k.basis))
	return {k = k, p = p, m = m, ccm = ccm, cc = c, kind = b if b in SAETZE else "stock", kurz = c == "50" and m.get("zylinder", "") == "zyl_alt"}

static func _anfordern(n: String) -> void:
	if not _bank.has(n) and not _jobs.has(n): _jobs[n] = WorkerThreadPool.add_task(_bauen.bind(n), false, "Motorklang")
static func bereit(n: String) -> bool: return _bank.has(n)
## Laeuft im Hintergrund: Datei holen und in Schleifen schneiden
static func _bauen(n: String) -> void:
	var out := []; var p := "res://assets/audio/motor/%s.%s" % [n, "res" if n.begins_with("band_") else "wav"]; var w: AudioStreamWAV = load(p) if ResourceLoader.exists(p) else null
	if w and n.begins_with("band_"): out = [w]
	elif w:
		var idx := []
		if n.begins_with("auspuff"): idx = range(N) + range(N) + Array(T.TEIL)
		elif n.begins_with("zusatz"): idx = range(N)
		else: idx = range(N) + range(N)
		var d := w.data; var o := 0; var nr := 0; var laen: Array = T.LAEN.get(n, []); if laen.size() != idx.size(): idx = []; push_warning("Schleifenlaengen fehlen: " + n)
		for i: int in idx:
			var len_: int = T.SPR[i] * int(laen[nr]); nr += 1; var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = int(T.SPR[i] * T.REF)
			var b := d.slice(o * 2, (o + len_) * 2); b.append_array(b.slice(0, 16))            # Anfang angehaengt: Interpolation ueber die Naht stimmt
			s.data = b; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = len_; out.append(s); o += len_
	_fertig.call_deferred(n, out)
static func _fertig(n: String, out: Array) -> void:
	if _jobs.has(n): Faeden.warte(_jobs[n]); _jobs.erase(n)
	if out.is_empty(): push_warning("Motorklang fehlt: " + n)
	_bank[n] = out
	if _bank.size() > 16: for k: String in _bank.keys(): if not k.begins_with("zusatz") and k != n: _bank.erase(k); break      # nur die letzten Saetze behalten (laufende Spieler halten ihre selbst)

func setup(bike_id: String, cfg: Dictionary) -> void:
	var c := cfg if cfg.has("bike") else cfg.merged({bike = bike_id})
	if elektrisch(c) or viertakt(c):
		if _ex == null: _build()
		_halt(); _exs = null; _mos = null; _ready_ok = false; _will = []; _habe = []; knallt = 0.0; flammen = false; extra = "ohne"; turbo = 0.0; gerade = false; geblaese = 0.0; laut = 0.0; hell = 0.0; aussetzer = 0.0; _pops.clear(); _on = false; _gain = 0.0; _seq = -1.0
		var wagen := str(c.get("bike", "")) == "rocks"; if strom and ((strom is Ninja) != viertakt(c) or (strom is AutoTon) != wagen): strom.queue_free(); strom = null
		if strom == null:
			strom = Ninja.new() if viertakt(c) else AutoTon.new() if wagen else Elektro.new(); add_child(strom)
			if strom is Ninja: strom.backfire.connect(_schuss)
		if strom is Ninja: var vk: Dictionary = Motor.klang(c); strom.setup(_topf(c), _viertaktsatz(c), float(vk.laut), float(vk.knall))
		if roll: roll.setup(bike_id, c, str(Motor.klang(c).get("hupe", "stock"))); roll.riemen = wagen
		if wagen: strom.setze(c)
		if _eigen(): _farbe()
		return
	if strom: strom.queue_free(); strom = null
	var w := _wahl(c); var k: Dictionary = w.k; var m: Dictionary = w.m; var p: Dictionary = w.p; var bikes: Dictionary = Motor._catalog().bikes
	var x := log(float(w.ccm) / float(NENN[w.cc])) / log(10.0)                               # kleiner als der Satz: leiser und heller, groesser: lauter und dunkler
	var l := float(k.laut); laut = (l if l < 3.0 else 3.0 + (l - 3.0) * .5) + 10.0 * x; hell = clampf(float(k.hell) - 1.3 * x, -1.0, 1.0); knallt = clampf(float(k.knall), 0.0, 1.0)
	extra = str(k.extra); turbo = float(p.turbo_x); flammen = float(p.flammen) > 0.0; gerade = str(m.get("primaer", "")) == "pri_gerade"; geblaese = float(bikes.get(bike_id, {}).get("geblaese", GEBLAESE.get(bike_id, 0.0)))
	filter_db = clampf(float(Motor.part(str(m.get("luftfilter", ""))).get("klang", {}).get("laut", 0.0)) * 3.2, 0.0, 9.0); cc = w.cc; kind = w.kind; kurz = w.kurz; _ort_neu = true; roller = str(p.antrieb) == "vario"
	var ei: Array = (EIGEN.get(str(c.get("bike", bike_id)), {}) as Dictionary).get(kind, []); if not ei.is_empty() and _band_satz(str(c.get("bike", bike_id)), w) == "": laut += float(ei[1]); hell = clampf(hell + float(ei[2]), -1.0, 1.0)
	if _ex == null: _build()
	var will := _namen(c)
	if will != _will: _will = will; for n: String in will: _anfordern(n)
	if _nit and extra not in ["nitro", "rakete", "duese"]: _nit.queue_free(); _nit = null; _nit_kind = ""
	_lad = 0.0
	if roll: roll.setup(bike_id, c, str(k.hupe)); roll.riemen = roller
	if _eigen(): _farbe()

func _build() -> void:
	name = "Motorklang"; _noise.seed = get_instance_id() & 0xffff; _noise.frequency = .6
	var mk := func(pos: Vector3, us: float) -> AudioStreamPlayer3D:
		var p := AudioStreamPlayer3D.new(); p.position = pos; p.unit_size = us; p.bus = _bus_name(); p.max_db = 3.0; p.attenuation_filter_cutoff_hz = 5200.0; p.attenuation_filter_db = -20.0; p.panning_strength = .6; p.set_meta(&"schnell", _eigen()); add_child(p); return p
	_ex = mk.call(Vector3(.18, .32, .72), 6.0); _mo = mk.call(Vector3(0, .42, -.05), 3.2); _one = mk.call(Vector3(.18, .32, .78), 8.0)
	var ps := AudioStreamPolyphonic.new(); ps.polyphony = 10; _one.stream = ps; _one.remove_meta(&"schnell")
	roll = Roll.new(); add_child(roll)
	if _eigen(): krank = Defekt.new(); add_child(krank); krank.setup(self)

func _eigen() -> bool: var b := get_parent(); return b == null or not bool(b.get("remote"))
## Der eigene Motor laeuft ueber einen eigenen Bus mit Klangregler, fremde Mopeds direkt auf den Motor-Bus
func _bus_name() -> StringName: return &"MotorIch" if _eigen() and AudioServer.get_bus_index("MotorIch") >= 0 else &"Motor"

func _load_bank() -> void:
	var a: Array = _bank.get(_will[0], []); var b: Array = _bank.get(_will[1], []); _habe = _will; _ready_ok = false
	if a.is_empty() or b.is_empty(): return
	if str(_will[0]).begins_with("band_"): _baender(a[0]); return
	_band = ""; if _st: _st.queue_free(); _st = null
	_exs = AudioStreamSynchronized.new(); _exs.stream_count = a.size(); _mos = AudioStreamSynchronized.new(); _mos.stream_count = b.size()
	_ev.resize(a.size()); _mv.resize(b.size()); _ev.fill(OFF); _mv.fill(OFF)
	for i in a.size(): _exs.set_sync_stream(i, a[i]); _exs.set_sync_stream_volume(i, OFF)
	for i in b.size(): _mos.set_sync_stream(i, b[i]); _mos.set_sync_stream_volume(i, OFF)
	_lev = PackedFloat32Array(T.LEVEL.get(str(_will[0]).trim_prefix("auspuff_"), []))
	if _lev.size() < a.size(): _lev.resize(a.size())
	_ref = -99.0
	for i in N: _ref = maxf(_ref, _lev[i])
	var run := _ex.playing; _ex.stop(); _mo.stop(); _ex.stream = _exs; _mo.stream = _mos; _ready_ok = true
	if run: _ex.play(); _mo.play()
	if _eigen(): _farbe()

func _baender(w: AudioStreamWAV) -> void:
	_band = str(_will[0]).trim_prefix("band_"); _ex.stop(); _mo.stop(); _exs = null; _mos = null
	if _st == null: _st = Stimmen.new(); _st.position = _ex.position; add_child(_st)
	var eigen := _eigen(); _amp = _bandbus() if eigen else null; _st.setup(_band, w, 4 if eigen else 2, &"MotorBand" if _amp else _bus_name(), 6.0, eigen)
	var l := "50_stock" if _band == "s51" else ("50k_stock" if _band == "schwalbe" else (str(BETA.stock[1]) if _band == BETA.stock[0] else (str(BETA.sonst[1]) if _band == BETA.sonst[0] else _band)))
	_lev = PackedFloat32Array(T.LEVEL.get(l, T.LEVEL["50_stock"])); _ref = -99.0
	for i in N: _ref = maxf(_ref, _lev[i])
	_ready_ok = true; _saug = 0.0; _saug_ist = 0.0; if eigen: _farbe()

## Klangregler: hell > 0 hebt Hoehen und Praesenz, hell < 0 macht dumpf und rund
## Eigener kleiner Bus fuer die Baender des eigenen Mopeds, nur ein Verstaerker: Er wirkt im naechsten Mischblock. Lautstaerken am AudioStreamPlayer3D warten dagegen auf den naechsten Physiktakt
var _amp: AudioEffectAmplify = null
static func _bandbus() -> AudioEffectAmplify:
	if AudioServer.get_bus_index("MotorIch") < 0: return null
	var b := AudioServer.get_bus_index("MotorBand")
	if b < 0:
		AudioServer.add_bus(); b = AudioServer.bus_count - 1; AudioServer.set_bus_name(b, "MotorBand"); AudioServer.set_bus_send(b, &"MotorIch")
		var e := AudioEffectAmplify.new(); e.resource_name = "Last"; AudioServer.add_bus_effect(b, e)
	return AudioServer.get_bus_effect(b, 0) as AudioEffectAmplify
func _farbe() -> void:
	var b := AudioServer.get_bus_index("MotorIch")
	if b < 0 or AudioServer.get_bus_effect_count(b) == 0: return
	var e := AudioServer.get_bus_effect(b, 0) as AudioEffectEQ; AudioServer.set_bus_effect_enabled(b, 0, _band != "" or absf(hell) > .03 or _saug_ist > .2 or absf(_zu_ist) > .03)
	for i in 6: e.set_band_gain_db(i, hell * ([-1.0, -2.0, -1.5, 1.0, 5.0, 6.5] as Array)[i] + _saug_ist * ([0.0, .35, .9, .7, .1, 0.0] as Array)[i] + _zu_ist * ([0.0, -2.5, -1.5, .5, 2.0, 3.0] as Array)[i] + (LUFT[i] if _band != "" else 0.0))

## Zusatzschleife im Takt des Motors (leck, klingeln, lager): je Bild aufrufen, db < -50 = aus. Laeuft mit derselben Drehzahl wie der Motor.
func zusatz(n: String, db: float) -> void:
	var z: Dictionary = _zu.get(n, {})
	if z.is_empty():
		if db < -50.0: return
		_anfordern("zusatz_" + n)
		if not bereit("zusatz_" + n) or (_bank["zusatz_" + n] as Array).is_empty(): return
		var b: Array = _bank["zusatz_" + n]; var s := AudioStreamSynchronized.new(); s.stream_count = N; var p := AudioStreamPlayer3D.new(); p.bus = _bus_name(); p.unit_size = 5.0; p.max_db = 3.0; p.panning_strength = .6; p.position = Vector3(.05, .42, -.25) if n == "leck" else Vector3(0, .42, -.05); p.stream = s; p.set_meta(&"schnell", _eigen())
		for i in N: s.set_sync_stream(i, b[i]); s.set_sync_stream_volume(i, OFF)
		add_child(p); z = {p = p, s = s, v = PackedFloat32Array(), db = -60.0}; z.v.resize(N); z.v.fill(OFF); _zu[n] = z
	z.db = move_toward(z.db, maxf(db, -60.0), 6.0); var an: bool = z.db > -55.0 and _gain > .05
	if z.p.playing != an:
		if an: z.p.play()
		else: z.p.stop()
	if not an: return
	z.p.pitch_scale = _ps; z.p.volume_db = z.db + linear_to_db(maxf(_gain, .001))
	for i in N:
		var w := pow(1.0 - _f, .7) if i == _k else (pow(_f, .7) if i == _k + 1 else 0.0); var g := linear_to_db(w) if w > .003 else OFF
		if absf(z.v[i] - g) > .04: z.v[i] = g; z.s.set_sync_stream_volume(i, g)

func _set_ex(i: int, db: float) -> void:
	if absf(_ev[i] - db) > .04: _ev[i] = db; _exs.set_sync_stream_volume(i, db)
func _set_mo(i: int, db: float) -> void:
	if absf(_mv[i] - db) > .04: _mv[i] = db; _mos.set_sync_stream_volume(i, db)

func shot(n: String, vol := 0.0, pitch := 1.0) -> int:
	var s := Sfx.stream(n)
	if s == null: return -1
	_one_t = 6.0; if not _one.playing: _one.play()
	var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic; var d := Sfx.def(n)
	return pb.play_stream(s, 0.0, float(d[0]) + vol, pitch * (1.0 + randf_range(-1, 1) * float(d[2]))) if pb else -1

func update_state(st: RefCounted, dt: float) -> void:
	if _ex == null or not is_inside_tree() or dt <= 0.0: return
	_t += dt; var bike := get_parent(); _own = bike == null or not bool(bike.get("remote"))
	var cam := get_viewport().get_camera_3d(); var d := cam.global_position.distance_to(global_position) if cam else 4.0
	if not _own: _dran = _unter_den_naechsten(d)
	roll.update_state(st, dt, d if _dran else 999.0, _own); _one_t -= dt; if _one_t < 0.0 and _one.playing: _one.stop()          # der Knaller-Kanal lief sonst stumm immer mit
	if not _dran or d > ((380.0 if _own else 260.0) if strom == null else (strom.weite if strom is Ninja else 130.0 if strom is AutoTon else 90.0)): _halt(); _dist = -1.0; return
	# --- Doppler: aus der Abstandsaenderung, bei der eigenen Verfolgerkamera ausgeblendet
	var vr := (d - _dist) / dt if _dist >= 0.0 else 0.0
	_dist = d
	if absf(vr) > 110.0: vr = 0.0
	_dop = lerpf(_dop, 343.0 / (343.0 + vr * smoothstep(7.0, 16.0, d)), 1.0 - exp(-dt * 9.0))
	if strom: strom.takt(st, dt, _dop, _own, _bus_name()); return
	if _will != _habe and bereit(_will[0]) and bereit(_will[1]): _load_bank()
	if _ort_neu: _orte(bike)
	_engine(st, dt)
	if _band != "":
		if _gain > .001 and _ready_ok: _mix_band(st, dt, cam, d)
		elif _st.laeuft: _st.halt()
	elif _gain > .001 and _ready_ok:
		if not _ex.playing: _ex.play(); _mo.play()
		_mix(st, dt, cam, d)
	elif _ex.playing: _ex.stop(); _mo.stop()
	_antrieb(st, dt, bike); _extras(st, dt, bike); _lader(st, dt, bike)
	if krank: krank.update_state(st, dt, bike)

## In einer vollen Runde klingen nur die naechsten Motoren. Wer schon klingt, bleibt bei gleichem Abstand dran
func _unter_den_naechsten(d: float) -> bool:
	var ich := get_instance_id(); var ms := Time.get_ticks_msec(); _fremde[ich] = [d, ms]; var n := 0; var w := d - (6.0 if _dran else 0.0)
	for k: int in _fremde: if k != ich and _fremde[k][0] < w and ms - _fremde[k][1] < 400: n += 1
	return n < FREMDE
func _exit_tree() -> void: _fremde.erase(get_instance_id())

## Schallquellen an die echte Stelle des verbauten Auspuffs setzen (hochgelegt, kurz, doppelt ...)
func _orte(bike: Node) -> void:
	_ort_neu = false; var v: Variant = bike.get("visual") if bike else null
	if v is Node3D and v.has_method("marker"):
		var m: Variant = v.marker("fx_exhaust")
		if m is Node3D and m.is_inside_tree(): var q := to_local((m as Node3D).global_position); if q.length() < 2.0: _ex.position = q; _one.position = q + Vector3(0, 0, .05)
	if _st: _st.position = _ex.position

func _halt() -> void:
	if _ex.playing: _ex.stop(); _mo.stop()
	if _st: _st.halt()
	if strom: strom.aus()
	for n: String in _zu: _zu[n].p.stop()
	for p: AudioStreamPlayer3D in [_tur, _geb, _pri]: if p and p.playing: p.stop()
	if _nit and _nit.playing: _nit.stop()
	if _one.playing: _one.stop()

# --- An, Aus, Kickstarter ------------------------------------------------------------------------------------------------
func _engine(st: RefCounted, dt: float) -> void:
	var want: bool = st.engine_on
	if _first:
		_first = false
		if want and not (_own and not bool(get_meta("sofort", false))): _on = true; _gain = 1.0; rpm = st.rpm
	if want and not _on:
		_on = true
		if absf(st.speed) > 2.5: _seq = -1.0; _gain = 0.0; rpm = st.rpm                       # im Rollen angesprungen: kein Kickstarter
		else: _seq = 0.0; _seq_n = 0; _gain = 0.0; rpm = 250.0
	elif not want and _on:
		if _band != "": _leiser(9.0); _warm = _t                                              # die letzten Umdrehungen stecken in der Aufnahme, der laufende Motor geht darunter weg
		_on = false; _seq = -1.0; _start = -1; shot("abstellen", -7.0 if not roller else -11.0, 1.0 if not roller else 1.12)
	if _seq >= 0.0 and roller: _seq += dt; _anlassen(st, dt); return
	if _seq >= 0.0 and _band != "": _seq += dt; _antreten(st, dt); return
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
	elif _band != "": rpm = maxf(300.0, rpm - dt * 1100.0); _gain = maxf(0.0, _gain - dt * 5.5)
	else:
		rpm = maxf(0.0, rpm - dt * (900.0 + rpm * 1.9))                                      # auslaufen
		_gain = clampf((rpm - 160.0) / 700.0, 0.0, 1.0) if rpm > 160.0 else 0.0

## Kickstarter (Baender): kalt geht der erste Tritt oft ins Leere, dann kommt der Motor am Stueck aus einer echten Aufnahme (Tritt, erste Zuendungen ab .1 s, laeuft ab 1,05 s hoch).
## Waehrend er hochlaeuft, blendet der laufende Motor ein. Wer vorher Gas gibt, dem springt er gleich an.
func _antreten(st: RefCounted, dt: float) -> void:
	var beta := _band.begins_with("beta"); var ab := .95 if beta else 1.30; var gas: bool = st.throttle > .4
	if _seq_n == 0:
		_seq_n = 1; _start = -1; _start_db = 0.0; _tritt = 0.0
		if _t - _warm > 240.0 and not beta and not gas: shot("kick", -7.0); _tritt = .62
		_kalt = 1.0 if _t - _warm > 240.0 else .25; _warm = _t
	if _seq_n == 1 and _seq >= _tritt: _start = shot("anspringen_beta" if beta else "anspringen", ANSPRINGEN_DB); _seq_n = 2; _seq = _tritt
	if _seq_n < 2: return
	var s := _seq - _tritt
	if _seq_n == 2:
		if s < (.32 if gas else ab): return
		_seq_n = 3; rpm = 1300.0 if gas else (1800.0 if beta else 4300.0)
	_gain = minf(1.0, _gain + dt * (9.0 if gas else 2.6))
	if gas and _start >= 0: _start_db += dt * 130.0; _leiser(_start_db)
	if _gain < 1.0 and not gas: _load = maxf(_load, .30)
	rpm = lerpf(rpm, maxf(st.rpm, 900.0), 1.0 - exp(-dt * (30.0 if gas else 2.6)))
	if s > ab + 1.0 or gas and _start < 0: _seq = -1.0; _start = -1
## laufende Anlass-Aufnahme um db leiser, ab 40 dB ganz weg
func _leiser(db: float) -> void:
	var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic if _one.playing else null
	if pb == null or _start < 0: return
	pb.set_stream_volume(_start, ANSPRINGEN_DB - db)
	if db > 40.0: pb.stop_stream(_start); _start = -1

## E-Starter: echte Aufnahme (anziehen, durchziehen, erste Zuendungen ab .82 s, laeuft hoch bis 1,6 s). Darunter blendet der laufende Motor ein.
## Wer vorher Gas gibt, dem springt er sofort an: der Anlasser wird weich weggenommen.
func _anlassen(st: RefCounted, dt: float) -> void:
	if _seq_n == 0: _start = shot("jet_anlasser", ANLASSER_DB - (3.0 if kind == "stock" else 0.0) - (0.0 if _own else 4.0)); _seq_n = 1
	if _seq_n == 1:
		var gas: bool = st.throttle > .4 and _seq > .45
		if not gas and _seq < 1.28: return
		_seq_n = 2; rpm = 1500.0 if gas else 4700.0; _seq = maxf(_seq, 1.28); _start_db = 0.0
	_gain = minf(1.0, _gain + dt * (6.0 if st.throttle > .4 else 3.4)); var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic if _one.playing else null
	if st.throttle > .4 and _start >= 0 and pb:
		_start_db += dt * 150.0; pb.set_stream_volume(_start, float(Sfx.def("jet_anlasser")[0]) + ANLASSER_DB - _start_db)
		if _start_db > 45.0: pb.stop_stream(_start); _start = -1
	if _seq > 1.52 or st.throttle > .15: rpm = lerpf(rpm, maxf(st.rpm, 900.0), 1.0 - exp(-dt * (30.0 if st.throttle > .15 else 2.8)))      # erst wenn die Aufnahme ausklingt, faellt er ins Standgas
	if _seq > 3.1 or st.throttle > .4 and _start < 0: _seq = -1.0; _start = -1

# --- Mischung -------------------------------------------------------------------------------------------------------------
func _mix_band(st: RefCounted, dt: float, cam: Camera3D, d: float) -> void:
	_lastgang(st, dt); var still := _st._kl == 3 and rpm < 2000.0                          # Standgas ist am Stueck: es bringt sein Zittern selbst mit
	_ps = maxf(.05, rpm / (60.0 * T.REF) * _dop * (1.0 + _noise.get_noise_1d(_t * 9.0) * (.006 + .03 * _kalt if still else lerpf(.016, .004, clampf(rpm / 6000.0, 0.0, 1.0)))))
	_kalt = move_toward(_kalt, 0.0, dt / 40.0)
	var k := 0
	while k < N - 2 and rpm >= T.RPM[k + 1]: k += 1
	var f := clampf(log(maxf(rpm, 1.0) / T.RPM[k]) / log(T.RPM[k + 1] / T.RPM[k]), 0.0, 1.0); _k = k; _f = f
	var front := 0.0; var helm := Raum.helm if _own else 0.0                                 # von hinten hoert man mehr Auspuff, im Helm weniger davon
	if cam and d > 1.5: front = clampf(-global_basis.z.dot((cam.global_position - global_position).normalized()), 0.0, 1.0)
	var g := linear_to_db(maxf(_gain, .0001)) + laut + (1.5 if st.nitro > .1 and extra == "nitro" else 0.0) - aussetzer - front * 2.5 - helm * 3.0
	var zug := _umfang(lerpf(_lev[k], _lev[k + 1], f)); var ab := _umfang(lerpf(_lev[N + k], _lev[N + k + 1], f))
	# Gas weg: die ersten 5 dB sofort (man hoert es im naechsten Bild), den Rest in rund 0,3 s, so wie Rohr und Topf ausklingen. Beim Schalten faellt er darum nicht in ein Loch
	var tief := clampf(zug - ab + 7.0, 10.0, 13.0); var gleich := -5.0 * pow(1.0 - _last_roh, 3.0); var v := g + zug - (tief - 5.0) * pow(1.0 - _last_lang, 3.0)
	if _amp: gleich = 0.0 if still else gleich; _amp.volume_db = gleich                         # eigenes Moped: ueber den Bus, ein Bild frueher zu hoeren
	else: v += gleich
	_st.takt(rpm, _ps, maxf(_load, .5) if _lim > 0.0 else _load, dt, PackedFloat32Array([v, v, v, g - 14.5]), -1.0 if _lim > 0.0 else _last_roh)
	if _own:                                                                                 # Gas zu bei Drehzahl: duenner und heller, der Druck fehlt (an echten Aufnahmen gemessen: 1,6 bis 14 kHz 2 bis 3,5 dB mehr, bei der Beta umgekehrt)
		var zu := (1.0 - _last_roh) * smoothstep(2600.0, 4600.0, rpm) * (-.8 if _band.begins_with("beta") else 1.0); _zu_soll = lerpf(_zu_soll, zu, 1.0 - exp(-dt * 16.0))
		if absf(_zu_soll - _zu_ist) > .12 or absf(_zu_soll) < .03 and _zu_ist != 0.0: _zu_ist = _zu_soll if absf(_zu_soll) >= .03 else 0.0; _farbe()
	if _own and (filter_db > .3 or _saug_ist > .2):                                          # offener Filter: das Ansaugen drueckt unter Last durch
		_saug = filter_db * smoothstep(.1, .8, _load) * smoothstep(1500.0, 4500.0, rpm)
		if absf(_saug - _saug_ist) > .5 or _saug < .05 and _saug_ist > 0.0: _saug_ist = move_toward(_saug_ist, _saug, 1.5); _farbe()

## Last, wie man sie hoert, samt Begrenzer: dort setzt die Zuendung hoerbar aus
func _lastgang(st: RefCounted, dt: float) -> void:
	var L: float = st.load if _on else 0.0
	if st.limiter:                                                                           # Begrenzer: Zuendung setzt hoerbar aus
		_lim = .16
	_lim -= dt
	if _lim > 0.0:
		_cut += dt * 15.0; L = 1.0 if fposmod(_cut, 1.0) < .52 else 0.0
		if knallt > .2 and not (flammen and _own) and randf() < dt * 7.0: _pop(.55)
	var band := _band != ""                                                                    # Baender: Lautstaerke folgt der Last sofort (_last_roh) und klingt langsam nach (_last_lang), _load waehlt nur die Klangfarbe
	_load = lerpf(_load, L, 1.0 - exp(-dt * (48.0 if L > _load else (60.0 if _lim > 0.0 or band else 42.0))))
	if band:                                                                                 # beim Schalten bleibt der Griff offen, die Zuendung setzt nur kurz aus: da klingt er weniger weit aus
		_last_roh = clampf(lerpf(_last_roh, L, 1.0 - exp(-dt * 130.0)), 0.0, 1.0); var lang := maxf(L, .35) if float(st.throttle) > .3 else L; _last_lang = clampf(lerpf(_last_lang, lang, 1.0 - exp(-dt * (20.0 if lang > _last_lang else 9.0))), 0.0, 1.0)

func _mix(st: RefCounted, dt: float, cam: Camera3D, d: float) -> void:
	_lastgang(st, dt)
	var jit := 1.0 + _noise.get_noise_1d(_t * 9.0) * lerpf(.022, .004, clampf(rpm / 6000.0, 0.0, 1.0))
	var ps := maxf(.05, rpm / (60.0 * T.REF) * _dop * jit); _ex.pitch_scale = ps; _mo.pitch_scale = ps; _ps = ps
	# Nachbar-Drehzahlen. Bei Dauertempo wandert die Mischung langsam zwischen den Aufnahmen hin und her (die Tonhoehe nicht): so hoert man nie eine Schleife
	var k := 0; var rw := rpm * (1.0 + _noise.get_noise_1d(_t * 1.6 + 700.0) * .14 * smoothstep(2500.0, 5000.0, rpm))
	while k < N - 2 and rw >= T.RPM[k + 1]: k += 1
	var f := clampf(log(maxf(rw, 1.0) / T.RPM[k]) / log(T.RPM[k + 1] / T.RPM[k]), 0.0, 1.0); f = f * f * (3.0 - 2.0 * f); _k = k; _f = f
	var z := smoothstep(.34, .86, _load); var s := 1.0 - smoothstep(.03, .30, _load); var m := maxf(0.0, 1.0 - z - s)
	var base := linear_to_db(maxf(_gain, .0001)) + laut + (1.5 if st.nitro > .1 and extra == "nitro" else 0.0) - aussetzer; var tw := 9.0 if roller else 0.0      # Jetforce: Ansaugen und Triebwerk stecken schon in der Aufnahme
	if roller: base += 4.0 * (1.0 - smoothstep(2200.0, 4600.0, rpm))                        # dafuer das Standgas gleich laut wie bei den anderen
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
		_set_mo(i, r - 12.0 + up * 10.0 + _load * 2.0 - tw)
		_set_mo(N + i, r - 8.0 + up * 7.0 + filter_db + linear_to_db(maxf(.05, _load)) - tw if _load > .04 else OFF)
	# Richtwirkung: von vorn hoert man mehr Motor, von hinten mehr Auspuff. Im Helm dumpf und mit viel Ansaugen
	var front := 0.0; var helm := Raum.helm if _own else 0.0
	if cam:
		var v := (cam.global_position - global_position); front = -global_basis.z.dot(v.normalized()) if d > 1.5 else 0.0
	_ex.volume_db = -clampf(front, 0.0, 1.0) * 3.0 - helm * 4.0; _mo.volume_db = clampf(front, -.5, 1.0) * 2.0 + helm * 2.0

## Schalldruck der Simulation -> Mischpegel: 0 dB beim lautesten Punkt dieses Auspuffs, Umfang auf 45 % gestaucht, nach unten begrenzt (sonst waere der Leerlauf im Spiel unhoerbar)
func _curve(l: float) -> float: return clampf((l - _ref) * .45, -11.5, 0.0)
## Baender: weniger gestaucht (echt liegen Stand und Vollgas 20 bis 28 dB auseinander, bis 0.2.4 waren es im Spiel 13). Aufdrehen heisst jetzt hoerbar lauter werden
func _umfang(l: float) -> float: return clampf((l - _ref) * .70, -15.0, 0.0) + MEHR

# --- Knaller, Schalten, Kupplung -----------------------------------------------------------------------------------------------
func _pop(a: float, melden := true) -> void:
	if roller and not flammen:                                                                # kleine echte Patscher eines 50er Rollers statt grosser Knaller
		shot("jet_patsch", -10.0 + a * 8.0 + (0.0 if kind != "stock" else -7.0), lerpf(1.12, .9, a)); if melden: backfire.emit(clampf(a * knallt + .1, 0.0, 1.0))
		return
	shot("knall", -18.0 + a * 11.0 + (0.0 if kind != "stock" else -6.0) + clampf(laut * .4, 0.0, 3.0), lerpf(1.25, .85, a) * ({"50": 1.15, "80": 1.0, "125": .88}[cc] as float))
	if melden: backfire.emit(clampf(a * knallt + .15, 0.0, 1.0))

## Alles, was hart im Antrieb schlaegt: Schalten, Kupplung ziehen und schnalzen, Gang ohne Kupplung, ueberspringende Kette, Kolbenklemmer
func _antrieb(st: RefCounted, dt: float, bike: Node) -> void:
	var mo: Variant = bike.get("motor") if _own and bike else null; var kk: float = st.clutch_kick
	if kk > _kk + .08:                                                                       # schwach = kurz und hell, stark = tiefer Ruck. Heisse Kupplung (motor.rutscht): matt
		var matt := float(mo.rutscht) if mo is RefCounted else 0.0
		shot("kupplung_knall", lerpf(-13.0, 0.0, sqrt(kk)) - (0.0 if _own else 5.0) - 7.0 * matt, lerpf(1.18, .90, kk) * lerpf(1.0, .86, matt) * ({"50": 1.08, "80": 1.0, "125": .9}[cc] as float)); _load = 1.0
	_kk = kk; klemm_stumm -= dt
	if not mo is RefCounted: return
	var kr: float = mo.kratzt; if kr > .5 and _kratzt <= .5: shot("getriebe_kratzt", 0.0, randf_range(.95, 1.06))
	_kratzt = kr
	var zu: bool = mo.gezogen(); if zu != _hebel: shot("kupplung_hebel", 0.0 if zu else -5.0, 1.0 if zu else .9); _hebel = zu
	if mo.ruecke > _ruecke: shot("kette_sprung", -3.0, randf_range(.9, 1.08))
	_ruecke = mo.ruecke
	var kl := float(bike.get("klemmer")) if bike.get("klemmer") != null else 0.0
	if kl > 0.0 and _klemm <= 0.0 and klemm_stumm <= 0.0 and rpm > 900.0: shot("kolben_klemmt", 0.0, clampf(.8 + rpm / 22000.0, .8, 1.25))
	_klemm = kl
	# Zuendaussetzer: der Motor hat kurz keinen Ton, danach patscht das Unverbrannte
	var weg: bool = mo.fehlt and _on; aussetzer = move_toward(aussetzer, 13.0 if weg else 0.0, dt * 260.0)
	if _fehl and not weg and rpm > 2200.0 and st.throttle > .3 and randf() < .4: _pops.append(_t); _pop_k = .5
	_fehl = weg

# --- Nitro, Rakete, Triebwerk, Huepf-Zylinder -----------------------------------------------------------------------------------
func _extras(st: RefCounted, dt: float, bike: Node) -> void:
	if _on and _seq < 0.0:
		_peak = maxf(_peak - dt * 2.2, st.load); var fl: Variant = bike.get("flamme") if _own and bike and flammen else null
		if fl != null:                                                                         # Flammen-Auspuff: Knall und Flamme im selben Augenblick
			_flam_t -= dt
			if float(fl) > _flam + .18 and _flam_t <= 0.0 and (st.nitro < .3 or randf() < .12): _pop(clampf(float(fl), .3, 1.0), false); _flam_t = .045
			_flam = float(fl)
		elif _peak > .55 and st.load < .10 and rpm > 4300.0 and (st.clutch < .5 or st.throttle < .2):      # Gas weg nach Volllast
			_peak = 0.0; var n := 0
			if randf() < knallt * 1.1: n = 1 + int(randf() * knallt * 5.0 * clampf(rpm / 9000.0, .3, 1.2))
			if st.gear != _gear and n > 1: n = 1                                               # beim Schalten nur einer
			var t := randf_range(.03, .10)
			for i in n: _pops.append(_t + t); t += randf_range(.05, .24)
		if _gear >= 0 and st.gear != _gear:
			shot("schalt_klack", (0.0 if _own else -6.0) - (7.0 + 6.0 * smoothstep(3000.0, 6000.0, rpm) if _band != "" else 0.0))        # ueber den Baendern war der Schlag im Zischen 12 dB lauter als der Motor
			if fl == null and kind != "stock" and randf() < knallt * .35: _pops.append(_t + .05)
		_gear = st.gear
		while not _pops.is_empty() and _pops[0] <= _t: _pops.pop_front(); _pop(randf_range(.35, 1.0) * _pop_k / .6 if _pop_k < .6 else randf_range(.35, 1.0)); _pop_k = .6
	else: _pops.clear()
	var nit: float = st.nitro
	if extra == "sprung":                                                                      # st.nitro springt beim Huepfen auf 1 und faellt ab
		if nit > .5 and not _nit_was: shot("sprung_zisch", 0.0 if _own else -4.0)
		_nit_was = nit > .3; return
	var nk := extra if extra in ["rakete", "duese"] else "nitro"
	if nit > .02:
		if _nit == null or _nit_kind != nk:
			if _nit: _nit.queue_free()
			_nit = Sfx.loop(nk + "_loop", self, 0.0, false); _nit.position = Vector3(0, .55 if nk != "nitro" else .35, .7); _nit_kind = nk; _nit.set_meta(&"schnell", _own)
		if not _nit_was: shot(nk + "_start", 0.0 if _own else -4.0); _nit_was = true
		if not _nit.playing and _nit.stream: _nit.play(randf() * 1.5)
		var g := float(Sfx.def(nk + "_loop")[0])
		if nk == "duese": _nit.volume_db = g + linear_to_db(clampf(pow(nit, 1.3), .01, 1.0)); _nit.pitch_scale = _dop * lerpf(.34, 1.0, pow(nit, .7))      # Turbine laeuft hoerbar hoch und wieder aus
		else: _nit.volume_db = g + linear_to_db(maxf(nit, .001)); _nit.pitch_scale = _dop * (.92 + .12 * nit)
		if nk == "nitro" and kind != "stock" and _own and not flammen and randf() < dt * 2.2 * st.load: _pop(randf_range(.4, .8))
	else:
		if _nit_was and nk == "nitro": shot("nitro_ende", 0.0 if _own else -4.0)
		_nit_was = false
		if _nit and _nit.playing: _nit.stop()

# --- Turbo, Geblaese, geradverzahnter Primaertrieb -------------------------------------------------------------------------------
var _tur: AudioStreamPlayer3D; var _geb: AudioStreamPlayer3D; var _pri: AudioStreamPlayer3D
func _an_aus(p: AudioStreamPlayer3D, n: String, an: bool, pos: Vector3) -> AudioStreamPlayer3D:
	if p == null and an: p = Sfx.loop(n, self, 0.0, false); p.position = pos; p.bus = _bus_name(); p.set_meta(&"schnell", _own)
	if p and p.stream and p.playing != an:
		if an: p.play(randf())
		else: p.stop()
	return p
func _lader(st: RefCounted, dt: float, bike: Node) -> void:
	var gas: float = st.throttle; var laeuft := _on and _gain > .2
	if turbo > 0.0:
		var mo: Variant = bike.get("motor") if _own and bike else null; var vor := _lad
		if mo is RefCounted: _lad = float(mo.lader)
		else: var z := smoothstep(.45, .85, rpm / maxf(float(st.rpm_max), 1.0)) * gas; _lad = lerpf(_lad, z, 1.0 - exp(-dt / (.8 if z > _lad else .22)))
		if gas < .35 and _gas >= .35 and maxf(vor, _lad) > .35: shot("turbo_abblasen", lerpf(-9.0, 0.0, maxf(vor, _lad)) + (0.0 if turbo > .5 else -2.0), randf_range(.94, 1.06) * (1.0 if turbo > .5 else 1.12))
		var an := laeuft and _lad > .04; _tur = _an_aus(_tur, "turbo_pfeifen", an, Vector3(.1, .4, -.2))
		if an: _tur.pitch_scale = _dop * lerpf(.30, 1.0, pow(_lad, .6)) * (.92 if turbo > .5 else 1.08); _tur.volume_db = float(Sfx.def("turbo_pfeifen")[0]) + linear_to_db(clampf(pow(_lad, 1.2), .001, 1.0)) + (2.0 if turbo > .5 else 0.0)
	_gas = gas
	if geblaese > 0.0:
		_geb = _an_aus(_geb, "geblaese", laeuft and _dist < 40.0, Vector3(-.1, .35, 0))
		if _geb and _geb.playing: _geb.pitch_scale = clampf(rpm / 6000.0 * _dop, .12, 2.2); _geb.volume_db = float(Sfx.def("geblaese")[0]) + linear_to_db(clampf(pow(rpm / 6000.0, 1.6), .01, 2.0) * geblaese)
	if gerade:
		_pri = _an_aus(_pri, "primaer_gerade", laeuft and _dist < 40.0, Vector3(-.1, .35, 0))
		if _pri and _pri.playing: _pri.pitch_scale = clampf(rpm / 6000.0 * _dop, .12, 2.6); _pri.volume_db = float(Sfx.def("primaer_gerade")[0]) + linear_to_db(clampf(.25 + absf(float(st.load)) * .75, .1, 1.0) * clampf(rpm / 5000.0, .1, 1.3))
