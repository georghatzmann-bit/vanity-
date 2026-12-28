extends Node3D
## KLANG DER NINJA 125: Einzylinder-Viertakter mit offenem Rohr. engine_audio.gd legt es statt der Zweitakt-Saetze an (wie elektro_audio.gd)
## und ruft takt() je Bild. Schleifen, Schuesse und Patschen sind ECHTE Arbeitsspiele aus Aufnahmen einer Ninja ohne Endtopf (tools/synth_audio_ninja_echt.py), Lage in ninja_table.gd.
##
## OHRENBETAEUBEND (Wunsch des Auftraggebers): dichte Schleifen (Mehrband und Saettigung im Generator, fett()), dazu drueckt sie Musik, Umgebung und Effekte weg (_druecken).
## Mindestens 6 dB ueber der Beta, Spitze trotzdem unter DECKEL. Die Regler in den Einstellungen gelten unveraendert (alles sitzt VOR den Reglern). Stimmen und UI bleiben frei.
##   Rohr      8 Drehzahlen x Zug/Teillast/Schub, dazu der Begrenzer (Zuendung setzt gruppenweise aus)
##   Block     Mechanik und Ansaugen · Ort  Haeuserhall, aus der Ferne traegt er den Klang
##   Schlaege  ninja_patsch (Brabbeln im Schub), ninja_knall, ninja_schuss (ganze Fehlzuendung), ninja_fern (Antwort der Haeuser), ninja_anlasser, ninja_ab.
##             Wann es knallt, steht bei _schuesse; dieselbe Aufnahme kommt nie zweimal kurz hintereinander (schlag). Erzeugt von tools/synth_audio_ninja_knall.py
## KNACKSER: AudioStreamSynchronized setzt neue Pegel mitten in der Welle auf einen Schlag. Darum laeuft das Rohr des eigenen Mopeds doppelt (_ex, _ex2 auf zwei kleinen Bussen):
## Neue Anteile bekommt immer der stumme Zwilling, dann blenden die Busse um (_umblenden). Weich ziehen in Godot 4.7 nur AudioEffectAmplify und Spieler, nicht AudioStreamPolyphonic.
const Faeden := preload("res://scripts/core/faeden.gd")
const T := preload("res://scripts/audio/ninja_table.gd")
signal backfire(strength: float)           ## Schuss aus dem Rohr 0..1 - fuer Flammen (bike_fx)
const N := 8
const AUFFRISCHEN := 40.0                  ## s
const WEITE := 420.0                       ## bis hier ist sie zu hoeren (m), steht genauso in engine_audio.gd
const OFF := -80.0
const LAUT := {offen = 5.0, topf = -3.0}   ## dB am Rohr
const DATEI := {ninja_offen = [3, 1, true], ninja_topf = [2, 2, false], ninja_motor = [2, 1, false], ninja_hall = [1, 4, true]}      ## Name -> [Reihen zu je N, Teiler der Rate, Begrenzer am Ende]
const SCHLAEGE := {ninja_schuss = 8, ninja_knall = 10, ninja_patsch = 12, ninja_fern = 4, ninja_anlasser = 0, ninja_ab = 0}
const LAUTER := 5.0                        ## dB auf die fertige Welt bei vollem Laerm
const DECKEL := -1.5                       ## dBFS, hoechste Spitze der Welt
const DRUECK := {Umgebung = -14.0, FX = -9.0}                                ## dB bei vollem Laerm; LAUTER kommt darauf, zu hoeren sind also 9 und 4 dB (Martinshorn muss noch durchkommen)
const TAUB_NACH := 3.5                     ## s voller Laerm im Stand, dann klingeln danach kurz die Ohren (ganz leise)
static var _satz := {}                     ## Name -> Array[AudioStreamWAV]
static var _schlag := {}
static var _jobs := {}
static var _laerm := {}                    ## Ninja -> [0..1 alles andere weg, 0..1 selbst angehoben]
static var _taub := 0.0                    ## 0..1: Ohren noch zu vom Laerm, die Umgebung kommt erst langsam wieder

var offen := true
var rpm := 0.0                             ## hoerbare Drehzahl
var _ex: AudioStreamPlayer3D; var _mo: AudioStreamPlayer3D; var _ha: AudioStreamPlayer3D; var _one: AudioStreamPlayer3D
var _s := {}                               ## Spieler -> [AudioStreamSynchronized, gesetzte Pegel]
var _da := ""; var _on := false; var _erst := true; var _seq := -1.0; var _gain := 0.0; var _load := 0.0; var _peak := 0.0; var _lim := 0.0; var _lim_x := 0.0; var _t := 0.0
var _gang := -1; var _folge: Array = []; var _patsch_t := 0.0; var _one_t := 0.0; var _druck := 0.0; var _stoss := 0.0; var _eigen := false; var _ort_neu := true; var _gas := 0.0; var _d := 4.0; var _stand := 0.0; var _n_alt := 0.0
var _noise := FastNoiseLite.new()
var _ex2: AudioStreamPlayer3D; var _amp: Array[AudioEffectAmplify] = []; var _seite := 0; var _pos := -1.0; var _schief := 0      ## Zwilling des Rohrs, _seite = wer gerade zu hoeren ist
var _zuletzt := {}                         ## Klangname -> zuletzt gespielte Nummern
var _glut := 0.0; var _schub := -1.0; var _wild := 0.0; var _naechst := 0.0      ## Hitze im Rohr 0..1, s seit Gas weg (-1 = am Gas), wie wild es diesmal knallt, s bis zum naechsten Schlag
var _hub := 0.0; var _voll := 0.0; var _ohr: AudioStreamPlayer; var _ohr_t := -1.0; var _raum: Node; var _raum_t := 0.0

static func vorladen(topf := false, wer := "ninja") -> void:
	for n: String in [wer + ("_topf" if topf else "_offen"), wer + "_motor", wer + "_hall"]:
		if not _satz.has(n) and not _jobs.has(n): _jobs[n] = WorkerThreadPool.add_task(_bauen.bind(n), false, "Ninjaklang")
static func bereit(topf := false, wer := "ninja") -> bool: return _satz.has(wer + ("_topf" if topf else "_offen")) and _satz.has(wer + "_motor") and _satz.has(wer + "_hall")
## Laeuft im Hintergrund: Datei holen und in Schleifen schneiden
static func _bauen(n: String) -> void:
	var out := []; var p := "res://assets/audio/motor/%s.wav" % n; var w: AudioStreamWAV = load(p) if ResourceLoader.exists(p) else null; var d: Array = DATEI["ninja_" + n.get_slice("_", 1)]; var fx := {}
	if w:
		var b := w.data; var o := 0; var teil: int = d[1]
		for r: int in int(d[0]) + int(d[2]):
			for i in N:
				if r == int(d[0]) and i < N - 1: continue                                       # letzte Reihe: nur der Begrenzer
				var m := 2 if n.ends_with("_motor") and r == 1 else teil; var len_: int = T.SPR[i] * T.REV[i] / m; var s := AudioStreamWAV.new(); s.format = AudioStreamWAV.FORMAT_16_BITS; s.mix_rate = int(T.SPR[i] * T.REF / m)
				var q := b.slice(o * 2, (o + len_) * 2); q.append_array(q.slice(0, 16)); s.data = q; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = len_; out.append(s); o += len_
	if n.ends_with("_hall"):
		if not n.begins_with("ninja"): for k: String in ["_anlasser", "_ab"]: var e := "res://assets/audio/fx/%s%s.wav" % [n.get_slice("_", 0), k]; fx[n.get_slice("_", 0) + k] = [load(e)] if ResourceLoader.exists(e) else []
		for k: String in SCHLAEGE:
			var a := []
			for i in maxi(1, SCHLAEGE[k]):
				var f := "res://assets/audio/fx/%s%s.wav" % [k, "_%d" % (i + 1) if SCHLAEGE[k] > 0 else ""]
				if ResourceLoader.exists(f): a.append(load(f))
			fx[k] = a
	_fertig.call_deferred(n, out, fx)
static func _fertig(n: String, out: Array, fx: Dictionary) -> void:
	if _jobs.has(n): Faeden.warte(_jobs[n]); _jobs.erase(n)
	if out.is_empty(): push_warning("Ninjaklang fehlt: " + n)
	_satz[n] = out; _schlag.merge(fx, true)

func _init() -> void: name = "Ninjaklang"; _noise.seed = get_instance_id() & 0xffff; _noise.frequency = .6
## topf = Serienanlage mit Endtopf verbaut (leise), sonst offenes Rohr
## wer = Klangsatz: "ninja" (offenes Rohr, ohrenbetaeubend) oder "r125" (Yamaha, tools/synth_audio_r125.py). l und k = laut und knall aus dem Teilekatalog, nur fuer die R125:
## sie wird mit dem Auspuff lauter, uebertoent aber nicht die ganze Welt, und patscht nur mit offenem Topf ab und zu
func setup(topf := false, wer := "ninja", l := 0.0, k := 1.0) -> void:
	offen = not topf; _ort_neu = true; satz = wer; vorladen(topf, wer)
	if wer == "ninja": wucht = 1.0; knallt = 1.0; weite = WEITE; grund = LAUT.offen if offen else LAUT.topf; mech = 0.0; return
	mech = -3.0 if offen else -6.0
	wucht = clampf((l - 2.0) * .2, 0.0, .35); knallt = clampf(k, 0.0, 1.0); weite = clampf(190.0 + 50.0 * l, 190.0, 360.0); grund = lerpf(-1.5, 3.0, clampf((l - .6) / 3.0, 0.0, 1.0)) if offen else -4.0 + 2.0 * clampf(l, 0.0, 1.0)
var satz := "ninja"; var wucht := 1.0; var knallt := 1.0; var weite := WEITE; var grund: float = LAUT.offen; var mech := 0.0      ## wucht = wie stark sie alles andere wegdrueckt, grund = dB am Rohr

func _bauen_spieler(bus: StringName) -> void:
	var mk := func(ort: Vector3, us: float, grenz: float) -> AudioStreamPlayer3D:
		var p := AudioStreamPlayer3D.new(); p.position = ort; p.unit_size = us; p.bus = bus; p.max_db = 3.0; p.attenuation_filter_cutoff_hz = grenz; p.attenuation_filter_db = -20.0; p.panning_strength = .6; p.set_meta(&"schnell", _eigen); add_child(p); return p
	_ex = mk.call(Vector3(.16, .31, .28), 9.0, 5600.0); _mo = mk.call(Vector3(0, .45, -.05), 3.0, 5200.0); _ha = mk.call(Vector3(0, 1.5, 0), 26.0, 3000.0); _one = mk.call(Vector3(.16, .31, .33), 11.0, 6500.0)
	_ha.set_meta(&"schnell", false); _one.remove_meta(&"schnell"); var ps := AudioStreamPolyphonic.new(); ps.polyphony = 24; _one.stream = ps
	if not _eigen: return
	var k := _eigenbus("NinjaKnall", &"Welt"); if AudioServer.get_bus_effect_count(k) == 0: var h := AudioEffectHardLimiter.new(); h.resource_name = "Knallgrenze"; h.ceiling_db = 0.0; h.release = .05; AudioServer.add_bus_effect(k, h)
	var r := _eigenbus("NinjaRohr", bus); if AudioServer.get_bus_effect_count(r) == 0: var e := AudioEffectAmplify.new(); e.resource_name = "Zurueck"; AudioServer.add_bus_effect(r, e)
	_eigenbus("NinjaMass", &"NinjaRohr")
	_one.bus = &"NinjaKnall"; _ex2 = mk.call(_ex.position, 9.0, 5600.0); _ex.bus = _zwillingsbus("NinjaA", &"NinjaMass"); _ex2.bus = _zwillingsbus("NinjaB", &"NinjaMass")
static func _eigenbus(n: String, ziel: StringName) -> int:
	var b := AudioServer.get_bus_index(n); if b < 0: AudioServer.add_bus(); b = AudioServer.bus_count - 1; AudioServer.set_bus_name(b, n)
	AudioServer.set_bus_send(b, ziel); return b
## KEIN LOCH NACH DEM KNALL: Lief der Knall durch die beiden Kompressoren (Motor und Welt), drueckte er den Motor danach 0,3 s lang mit weg, die Hoehen sprangen im Schub hin und her.
## In der echten Aufnahme laeuft der Motor unter dem Knall einfach weiter. Darum hat der Knall seinen eigenen Bus an "Motor" vorbei (folgt dem Motorregler von Hand), und der Kompressor
## auf Welt hoert, solange sie laeuft, nur auf das Rohr: "NinjaMass" macht es so leise, wie es auf Welt ankommt (dort hoert er mit), "NinjaRohr" dahinter hebt es wieder an.
const MASS := -5.0                         ## dB, so viel nimmt der Kompressor auf Motor bei Vollgas weg
const KNALL_LAUT := 2.0                    ## dB ueber dem Motorregler
func _knallweg() -> void:
	var mb := AudioServer.get_bus_index("Motor"); var kb := AudioServer.get_bus_index("NinjaKnall"); var rb := AudioServer.get_bus_index("NinjaRohr"); var ms := AudioServer.get_bus_index("NinjaMass"); if mini(mini(mb, ms), mini(kb, rb)) < 0: return
	var v := AudioServer.get_bus_volume_db(mb); var ib := AudioServer.get_bus_index("MotorIch"); var w := v + KNALL_LAUT + (AudioServer.get_bus_volume_db(ib) if ib >= 0 else 0.0)
	if absf(AudioServer.get_bus_volume_db(kb) - w) > .05: AudioServer.set_bus_volume_db(kb, w)
	if AudioServer.is_bus_mute(kb) != AudioServer.is_bus_mute(mb): AudioServer.set_bus_mute(kb, AudioServer.is_bus_mute(mb))
	var g := clampf(v + MASS, -30.0, 0.0); var e := AudioServer.get_bus_effect(rb, 0) as AudioEffectAmplify; if e and absf(e.volume_db + g) > .05: e.volume_db = -g; AudioServer.set_bus_volume_db(ms, g)
	_hoert_auf(&"NinjaMass" if _gain > .001 else &"")
static func _hoert_auf(n: StringName) -> void:
	var b := AudioServer.get_bus_index("Welt"); if b < 0: return
	for i in AudioServer.get_bus_effect_count(b): var c := AudioServer.get_bus_effect(b, i) as AudioEffectCompressor; if c and c.resource_name == "Fahrmix" and c.sidechain != n: c.sidechain = n
## Kleiner Bus mit weich ziehendem Verstaerker, nur fuer das Umblenden zwischen den Zwillingen
func _zwillingsbus(n: String, ziel: StringName) -> StringName:
	var b := AudioServer.get_bus_index(n); if b < 0: AudioServer.add_bus(); b = AudioServer.bus_count - 1; AudioServer.set_bus_name(b, n); var e := AudioEffectAmplify.new(); e.resource_name = "Umblenden"; AudioServer.add_bus_effect(b, e)
	AudioServer.set_bus_send(b, ziel); var a := AudioServer.get_bus_effect(b, 0) as AudioEffectAmplify; a.volume_db = 0.0 if _amp.is_empty() else OFF; _amp.append(a); return n
func _einlegen() -> void:
	var rohr := satz + ("_offen" if offen else "_topf")
	if _da == rohr or not bereit(not offen, satz): return
	var lief := _ex.playing; _stopp(); _da = rohr; _s.clear()
	for q: Array in [[_ex, rohr], [_mo, satz + "_motor"], [_ha, satz + "_hall"], [_ex2, rohr]]:
		if q[0] == null: continue
		var a: Array = _satz[q[1]]; if a.is_empty(): _da = ""; return
		var y := AudioStreamSynchronized.new(); y.stream_count = a.size(); var v := PackedFloat32Array(); v.resize(a.size()); v.fill(OFF)
		for i in a.size(): y.set_sync_stream(i, a[i]); y.set_sync_stream_volume(i, OFF)
		(q[0] as AudioStreamPlayer3D).stream = y; _s[q[0]] = [y, v, _nullen(a.size())]
	if lief: _start()
func _start() -> void: _seit = _t; _schief = -6; for p: AudioStreamPlayer3D in [_ex, _ex2, _mo, _ha]: if p: p.play()
static func _nullen(n: int) -> PackedFloat32Array: var u := PackedFloat32Array(); u.resize(n); return u
func _stopp() -> void: for p: AudioStreamPlayer3D in [_ex, _ex2, _mo, _ha]: if p and p.playing: p.stop()
## Neue Pegel springen mitten in der Welle. Darum ziehen die Anteile (w) weich nach (_zieh je Bild), Tonhoehe und Gesamtpegel (dazu) folgen sofort
const WEICH_AB := 12.0; const ABRISS := 5.0; var _zieh := 1.0; var _zieh_ab := 1.0; var _nach := 0.0
func _setz(p: AudioStreamPlayer3D, i: int, w: float, dazu: float) -> void:
	var q: Array = _s[p]; var v: PackedFloat32Array = q[1]; var u: PackedFloat32Array = q[2]; w = lerpf(u[i], w, _zieh if w > u[i] else _zieh_ab); u[i] = w; q[2] = u
	var g := linear_to_db(w) + dazu if w > .003 else OFF
	if p == _ex and _ex2: _soll[i] = g; return                                                  # geht ueber den stummen Zwilling (_umblenden)
	if absf(v[i] - g) > .04: v[i] = g; q[1] = v; (q[0] as AudioStreamSynchronized).set_sync_stream_volume(i, g)
const Waechter := preload("res://scripts/audio/waechter.gd"); var _zu_n := 0
var _soll := PackedFloat32Array(); var _vorbereitet := false; var _seit := 0.0
## Rohr des eigenen Mopeds: der stumme Zwilling bekommt die neuen Anteile, dann ziehen die beiden Busse in einem Mischgang weich hinueber. Alles unter der Tonsperre, damit beide auf den Wert
## genau gleich weit sind. In zwei Schritten, weil Godot je Block 64 Werte vorausmischt: Anteile setzen, einen Block warten, dann blenden (sonst springt es mitten in der Blende).
## Die Schleifen eines Spielers laufen ganz langsam auseinander (Godot rundet das Tempo jeder Spur einzeln), nach vielen Minuten klaenge es nach zwei Motoren. Darum fangen beim Schalten,
## wenn die Zuendung sowieso kurz weg ist, alle zusammen vorn an (_schuesse, alle AUFFRISCHEN s)
func _umblenden(ps: float) -> void:
	if not Waechter.frei() and _zu_n < 3: _zu_n += 1; return                                    # Tonfaden mischt gerade: naechstes Bild, sonst steht das Spiel bis 19 ms
	_zu_n = 0
	var an: AudioStreamPlayer3D = _ex2 if _seite == 1 else _ex; var aus_: AudioStreamPlayer3D = _ex if _seite == 1 else _ex2
	AudioServer.lock()
	an.pitch_scale = ps; aus_.pitch_scale = ps
	if an.playing and aus_.playing and an.has_stream_playback() and aus_.has_stream_playback():
		var pa := an.get_stream_playback().get_playback_position(); var pb := aus_.get_stream_playback().get_playback_position()
		var e := pa - pb; _schief = _schief + 1 if absf(e) >= .0004 else mini(_schief, 0)
		if absf(e) < .0004 and pa != _pos:                                                     # seit dem letzten Schritt wurde gemischt
			if _vorbereitet:                                                                   # Schritt 2: hinueberblenden
				_vorbereitet = false; _amp[1 - _seite].volume_db = 0.0; _amp[_seite].volume_db = OFF; _seite = 1 - _seite; aus_.pitch_scale = ps; _pos = aus_.get_stream_playback().get_playback_position()
			else:                                                                              # Schritt 1: der andere ist wirklich still und bekommt die neuen Anteile
				var q: Array = _s[aus_]; var v: PackedFloat32Array = q[1]; var neu := false; var jetzt: PackedFloat32Array = _s[an][1]
				for i in v.size(): if absf(jetzt[i] - _soll[i]) > .06: neu = true; break
				if neu:
					var y: AudioStreamSynchronized = q[0]
					for i in v.size(): if absf(v[i] - _soll[i]) > .02: v[i] = _soll[i]; y.set_sync_stream_volume(i, v[i])
					q[1] = v; _vorbereitet = true; _pos = pa
	AudioServer.unlock()
	if _schief > 3: _start()                                                                   # zwei Mischgaenge erwischt: beide noch einmal zusammen anfangen

func aus() -> void:
	if _ex: _stopp(); if _one.playing: _one.stop()
	_folge.clear(); _loslassen()
func _exit_tree() -> void: _loslassen()

func schlag(n: String, vol := 0.0, hoehe := 1.0) -> void:
	if satz != "ninja" and n.begins_with("ninja"): vol -= 5.0                                 # leiserer Motor, kleinere Schuesse
	var a: Array = _schlag.get(n, []); if a.is_empty() or _one == null: return
	var war: Array = _zuletzt.get_or_add(n, []); var k := randi() % a.size(); while war.has(k): k = (k + 1) % a.size()      # nie einer der letzten (halben) Runde
	war.append(k); if war.size() > a.size() / 2: war.pop_front()
	_one_t = 6.0; if not _one.playing: _one.play()
	var pb := _one.get_stream_playback() as AudioStreamPlaybackPolyphonic; if pb: pb.play_stream(a[k], 0.0, vol, hoehe * randf_range(.95, 1.05))
## Knall aus dem Rohr. a 0..1: bis .45 patscht es, bis .74 knallt es, darueber eine ganze Fehlzuendung, und die Haeuser antworten
func knall(a: float) -> void:
	if satz != "ninja": if randf() > knallt * 1.4: return
	if satz != "ninja": a = minf(a, .30 + knallt) * (.55 + .45 * knallt)                      # Kat und Daempfer: seltener und kleiner
	if not offen: schlag("ninja_patsch", -20.0 + a * 6.0, .8); return
	if a < .45: schlag("ninja_patsch", -3.0 + a * 19.0, lerpf(1.2, .95, a * 2.2))
	elif a < .74: schlag("ninja_knall", 6.0 + (a - .45) * 12.0, lerpf(1.1, .92, (a - .45) * 3.4)); _stoss = maxf(_stoss, .5 + .4 * a)
	else: schlag("ninja_schuss", 10.5 + (a - .74) * 10.0, lerpf(1.06, .92, (a - .74) * 3.8)); _stoss = 1.0
	if a > .55: var h := _haeuser(); schlag("ninja_fern", lerpf(-24.0, -9.0, h) + (a - .55) * 9.0 - (7.0 if _eigen else 0.0))      # eigene: am Kompressor vorbei, darum leiser, sonst droehnt es 0,4 s nach
	if a > .3: backfire.emit(clampf((a - .2) * 1.25, .1, 1.0))
## 0 = freies Feld, 1 = enge Gasse: so stark werfen die Haeuser den Knall zurueck (raum.gd tastet die Waende ab)
func _haeuser() -> float:
	if _raum == null and _t > _raum_t: _raum_t = _t + 8.0; _raum = get_tree().root.find_child("Raum", true, false)
	if _raum == null or not is_instance_valid(_raum) or not (_raum.get("_d") is PackedFloat32Array): _raum = null; return .5
	var s := 0.0; for d: float in _raum._d: s += clampf((55.0 - d) / 45.0, 0.0, 1.0)
	return clampf(maxf(s / 5.0, maxf(float(_raum.tunnel), float(_raum.gasse))), 0.0, 1.0)

## st = Zustand vom Moped, dop = Doppler, eigen = eigenes Moped
func takt(st: RefCounted, dt: float, dop: float, eigen: bool, bus: StringName) -> void:
	_eigen = eigen; if _ex == null: _bauen_spieler(bus)
	_einlegen(); _t += dt; _one_t -= dt; if _one_t < 0.0 and _one.playing: _one.stop()
	if _da == "": return
	if _ort_neu: _orte()
	_lauf(st, dt)
	if _gain > .001:
		if not _ex.playing: _start()
		_mischen(st, dt, dop)
	elif _ex.playing: _stopp()
	_schuesse(st, dt); _druecken(_d, dt); if _eigen: _ohren(st, dt)

## Rohrende von der echten Muendung des Modells
func _orte() -> void:
	_ort_neu = false; var b := get_parent(); while b and b.get("visual") == null: b = b.get_parent()
	var v: Variant = b.get("visual") if b else null; if not (v is Node3D and v.has_method("marker")): return
	var m: Variant = v.marker("fx_exhaust"); if m is Node3D and m.is_inside_tree(): var q := to_local((m as Node3D).global_position); if q.length() < 2.0: _ex.position = q; _one.position = q + Vector3(0, 0, .05); if _ex2: _ex2.position = q

# --- An, Aus, Anlasser -----------------------------------------------------------------------------------------------------------------
func _lauf(st: RefCounted, dt: float) -> void:
	var will: bool = st.engine_on; var ruhig := absf(float(st.speed)) < 2.5
	if _erst:
		_erst = false; var ea := get_parent()
		if will and not (_eigen and ea and not bool(ea.get_meta("sofort", false))): _on = true; _gain = 1.0; rpm = st.rpm
	if will and not _on:
		_on = true; _gain = 0.0
		if ruhig: _seq = 0.0; rpm = 480.0; schlag(satz + "_anlasser", -7.0 if _eigen else -10.0)
		else: _seq = -1.0; rpm = st.rpm
	elif not will and _on: _on = false; _seq = -1.0; _folge.clear(); schlag(satz + "_ab", -9.0)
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
	_zieh = 1.0 if _gain < .02 else 1.0 - exp(-dt * (45.0 if _ex2 else 15.0)); _zieh_ab = 1.0 if _gain < .02 else 1.0 - exp(-dt * WEICH_AB); if _ex2 and _soll.size() != (_s[_ex][1] as PackedFloat32Array).size(): _soll = (_s[_ex][1] as PackedFloat32Array).duplicate()
	_lim -= dt; _lim_x = move_toward(_lim_x, 1.0 if _lim > 0.0 and offen else 0.0, dt * 14.0); if _lim > 0.0: l = maxf(l, .9)
	if _seq < 0.0: _load = lerpf(_load, l, 1.0 - exp(-dt * (46.0 if l > _load else 60.0)))
	# Gas weg hoert man sofort (bis ABRISS dB leiser, im selben Bild), der Rest klingt in 0,3 s weich aus wie in den Aufnahmen: Hoehen, die auf einen Schlag weg sind, klingen nach Schalter
	_nach = maxf(l, lerpf(_nach, l, 1.0 - exp(-dt * WEICH_AB))) if _seq < 0.0 else _load
	var jit := 1.0 + _noise.get_noise_1d(_t * 11.0) * lerpf(.030, .009, clampf(rpm / 6000.0, 0.0, 1.0)); var ps := maxf(.05, rpm / (60.0 * T.REF) * dop * jit)
	_mo.pitch_scale = ps; _ha.pitch_scale = ps; if _ex2 == null: _ex.pitch_scale = ps
	var k := 0; while k < N - 2 and rpm >= T.RPM[k + 1]: k += 1
	var f := clampf(log(maxf(rpm, 1.0) / T.RPM[k]) / log(T.RPM[k + 1] / T.RPM[k]), 0.0, 1.0); f = f * f * (3.0 - 2.0 * f)
	var z := smoothstep(.34, .86, _load); var s := 1.0 - smoothstep(.03, .30, _load); var m := maxf(0.0, 1.0 - z - s); var hoch := clampf(rpm / 9500.0, 0.0, 1.1); var g0 := linear_to_db(maxf(_gain, .0001)); var laut: float = grund + g0 - ABRISS * clampf(_nach - l, 0.0, 1.0); var frei := sqrt(1.0 - _lim_x)
	var alt := _n_alt; _n_alt = rpm; _stand = move_toward(_stand, 1.0 if st.gear == 0 and rpm > alt - 900.0 * dt else 0.0, dt * 5.0)      # ohne Gang auf fester Drehzahl zuendet sie jedes Mal, nur im Schub setzt sie aus
	for i in N:
		var w := pow(1.0 - f, .7) if i == k else (pow(f, .7) if i == k + 1 else 0.0)
		var sr := s * (1.0 - _stand) if i > 0 else s; var mr := m + s - sr
		if offen:
			_setz(_ex, i, w * sqrt(z) * frei, laut + _kurve(T.LEVEL[i])); _setz(_ex, N + i, w * sqrt(mr) * frei, laut + _kurve(T.LEVEL[N + i])); _setz(_ex, 2 * N + i, w * sqrt(sr) * frei, laut + _kurve(T.LEVEL[2 * N + i]) - 3.0 - 6.5 * minf(1.0, i / 3.0))      # Gas weg: in den Aufnahmen faellt sie um 8 dB, erst dadurch stehen die Schuesse frei
		else: _setz(_ex, i, w * sqrt(z + m * .5), laut + _kurve(T.LEVEL[i])); _setz(_ex, N + i, w * sqrt(s + m * .5), laut + _kurve(T.LEVEL[2 * N + i]) - 3.0)
		_setz(_mo, i, w, g0 + mech - 15.0 + hoch * 8.0 + _load * 2.0); _setz(_mo, N + i, w * clampf(_load * 1.2, 0.0, 1.0), g0 - 12.0 + hoch * 8.0); _setz(_ha, i, w * frei, g0 - 3.0 + hoch * 3.0)
	if offen: _setz(_ex, 3 * N, sqrt(_lim_x), laut + _kurve(T.LEVEL[3 * N]))
	_setz(_ha, N, sqrt(_lim_x), g0)
	if _ex2: _umblenden(ps)
	# Von vorn mehr Motor, von hinten mehr Rohr; weit weg traegt der Hall. Im Helm bleibt das Rohr da: es ist einfach zu laut
	var cam := get_viewport().get_camera_3d(); var vorn := 0.0; var d := 4.0
	if cam: var v := cam.global_position - global_position; d = v.length(); vorn = -global_basis.z.dot(v.normalized()) if d > 1.5 else 0.0
	var fern := (6.0 if satz == "ninja" else 2.0) * smoothstep(90.0, 280.0, d) - 34.0 * smoothstep(weite - 65.0, weite - 3.0, d); _one.volume_db = fern      # schon aus 300 m zu hoeren (Mitspieler), an der Grenze weich aus
	_d = d; _ex.volume_db = -clampf(vorn, 0.0, 1.0) * 3.0; if _ex2: _ex2.volume_db = _ex.volume_db
	_mo.volume_db = clampf(vorn, -.5, 1.0) * 2.0; _ha.volume_db = grund - lerpf(21.0, 13.0, smoothstep(12.0, 110.0, d)) + lerpf(-6.0, 0.0, maxf(_load, hoch * .5)) + fern

# --- Schuesse und Patschen ------------------------------------------------------------------------------------------------------------------
## Unverbranntes Gemisch zuendet im heissen Rohr. In der Aufnahme (von 11000/min hinunter): rund 10 Schlaege je Sekunde in unregelmaessigem Abstand, die meisten klein, einzelne gross.
## Je hoeher Last, Drehzahl und Hitze vorher, desto wilder; ungefaehr jedes sechste Mal bleibt es fast ruhig
func _schuesse(st: RefCounted, dt: float) -> void:
	if not _on or _seq >= 0.0: _peak = 0.0; _schub = -1.0; return
	var gas: float = st.throttle; var last: float = st.load; _peak = maxf(_peak - dt * 1.4, last); var heiss := smoothstep(2400.0, 8500.0, rpm); var zuend := 120.0 / maxf(rpm, 900.0)
	var warm := clampf(last * smoothstep(2500.0, 8000.0, rpm) * 1.15, .12, 1.0); _glut = lerpf(_glut, warm, 1.0 - exp(-dt / (2.6 if warm > _glut else 8.0)))
	if _lim > 0.0:                                                                           # Begrenzer: die Zuendung setzt aus, das Gemisch knallt im Rohr
		_naechst -= dt; if _naechst <= 0.0: _naechst = maxf(.045, -log(randf_range(.02, 1.0)) * .13); knall(randf_range(.76, 1.0) if randf() < .18 + .3 * _glut else randf_range(.3, .73))
	elif _peak > .45 and last < .15 and gas < .25 and rpm > 2400.0:                          # Gas weg
		var a := _peak; _peak = 0.0; _schub = 0.0; _wild = clampf((.30 + .70 * heiss) * (.60 + .40 * _glut) * lerpf(.6, 1.0, a) * randf_range(.7, 1.35), 0.0, 1.15); if randf() < .16: _wild *= .3
		var t := _t + randf_range(.03, .11); _naechst = .16
		if randf() < .25 + .75 * _wild:
			_folge.append([t, clampf(.42 + .56 * _wild * randf_range(.8, 1.1), 0.0, 1.0)])
			if randf() < .55 * _wild: for i in randi_range(1, 3): t += maxf(.05, zuend * randi_range(3, 7)); _folge.append([t, clampf(randf_range(.45, .7) + .35 * _wild * randf(), 0.0, 1.0)])      # Salve
			_naechst = t - _t + .06
	elif _schub >= 0.0:
		_schub += dt; if gas > .3 or last > .35 or rpm < 1750.0: _schub = -1.0
		_naechst -= dt
		if _schub >= 0.0 and _naechst <= 0.0:
			var je := lerpf(2.5, 15.0, minf(_wild, 1.0)) * (.25 + .75 * heiss) * exp(-_schub * .42); _naechst = maxf(.032, zuend * maxf(1.0, roundf(-log(randf_range(.02, 1.0)) / je / zuend))); var u := randf()      # immer im Takt der Zuendungen
			if je > .7: knall(randf_range(.76, .98) if u < .13 * _wild else (randf_range(.47, .73) if u < .46 * _wild else randf_range(.08, .44)))
	if _gang >= 0 and st.gear != _gang and rpm > 4800.0 and _t > 1.0 and randf() < .40 + .5 * _glut:      # schnell geschaltet: ein Schlag, manchmal zwei
		_folge.append([_t + .025, clampf(randf_range(.5, .8) + .25 * _glut, 0.0, 1.0)]); if randf() < .35: _folge.append([_t + .025 + maxf(.05, zuend * randi_range(4, 7)), randf_range(.35, .72)])
	if _gang >= 0 and st.gear != _gang and _ex2 and _t - _seit > AUFFRISCHEN: _start()
	_gang = st.gear
	if gas > .45 and _gas < .2 and _folge.size() > 1: _folge.resize(1)                      # wieder am Gas: Ruhe im Rohr
	_gas = gas
	while not _folge.is_empty() and _folge[0][0] <= _t: knall(_folge.pop_front()[1])

## Wer im Stand lange voll am Gas dreht, dem klingeln danach kurz die Ohren: ein ganz leiser hoher Ton, und die Umgebung kommt erst nach und nach wieder
func _ohren(st: RefCounted, dt: float) -> void:
	var voll := offen and _d < 9.0 and absf(float(st.speed)) < 2.0 and _druck > .55; _voll = minf(TAUB_NACH + 1.5, _voll + dt) if voll else maxf(0.0, _voll - dt * .6)
	if _voll >= TAUB_NACH and not voll and _druck < .5 and _ohr_t < 0.0:
		_ohr_t = 0.0; _voll = 0.0; _taub = 1.0
		if _ohr == null: _ohr = AudioStreamPlayer.new(); _ohr.stream = _klingelton(); _ohr.bus = _ha.bus; _ohr.volume_db = OFF; add_child(_ohr)
		_ohr.play()
	if _ohr_t < 0.0: return
	_ohr_t += dt; _taub = maxf(0.0, 1.0 - _ohr_t / 5.0); var g := minf(1.0, _ohr_t / .7) * _taub * _taub; var db := linear_to_db(maxf(g, .0001)) - 28.0; if absf(_ohr.volume_db - db) > .4: _ohr.volume_db = db      # wie Sfx.pegel: nicht jedes Bild neu setzen (waechter.gd)
	if _ohr_t > 5.0: _ohr_t = -1.0; _taub = 0.0; _ohr.stop()
	_anwenden()
static func _klingelton() -> AudioStreamWAV:
	var n := 22050; var b := PackedByteArray(); b.resize(n * 2)
	for i in n: b.encode_s16(i * 2, int(15000.0 * (.6 * sin(TAU * 6180.0 * i / n) + .3 * sin(TAU * 6187.0 * i / n + 1.0) + .1 * sin(TAU * 7420.0 * i / n))))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = n; w.data = b; w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = n; return w

# --- Laerm: lauter als alle anderen und alles andere weg ------------------------------------------------------------------------------------------
## Die Kompressoren auf Motor und Welt halten jeden Motor auf derselben Lautstaerke. Darum hebt die Ninja die fertige Welt an ("NinjaHub", dahinter der Begrenzer "NinjaLaut" am Ende von Welt:
## bis LAUTER dB, Spitzen bleiben unter DECKEL) und drueckt Umgebung, Effekte und Musik zurueck ("NinjaDruck" je Bus). Beides sitzt VOR den Reglern der Busse,
## die gelten also weiter; ist keine Ninja in der Naehe, sind beide aus. Mehrere Ninjas: die lauteste zaehlt.
func _druecken(d: float, dt: float) -> void:
	var nah := 1.0 if _eigen else .8 * (1.0 - smoothstep(5.0, 30.0, d)); var hoch := smoothstep(1800.0, 8500.0, rpm); _stoss = move_toward(_stoss, 0.0, dt * 3.2)
	# Ein Knall drueckt alles andere weg, hebt den Motor aber nicht mit an: im Schub faellt sie zurueck, erst dadurch knallt es frei heraus
	var zug := (.06 + .94 * maxf(maxf(_load * lerpf(.6, 1.0, hoch), hoch * .30), _lim_x)) * _gain * nah * wucht if offen else 0.0; var ziel := maxf(zug, _stoss * nah * wucht if offen else 0.0)
	_hub = lerpf(_hub, zug, 1.0 - exp(-dt * (20.0 if zug > _hub else 7.0)))
	_druck = lerpf(_druck, ziel, 1.0 - exp(-dt * (20.0 if ziel > _druck else 3.0))); var ich := get_instance_id(); if _druck > .01: _laerm[ich] = [_druck, _hub]
	else: _laerm.erase(ich)
	_anwenden(); if _eigen: _knallweg()
	if _druck > .15: get_tree().call_group(&"music", &"duck", -13.0 * _druck, .25)
static func _anwenden() -> void:
	var x := 0.0; var y := 0.0; for v: Array in _laerm.values(): x = maxf(x, v[0]); y = maxf(y, v[1])
	var mb := AudioServer.get_bus_index("Motor"); if mb >= 0: var m := 0.0 if AudioServer.is_bus_mute(mb) else smoothstep(-26.0, -8.0, AudioServer.get_bus_volume_db(mb)); x *= m; y *= m      # Motorregler unten: dann auch nichts anheben und nichts wegdruecken
	var h := _effekt("Welt", "NinjaHub", x) as AudioEffectAmplify; if h: h.volume_db = LAUTER * y      # Anheben getrennt vom Begrenzer dahinter
	_effekt("Welt", "NinjaLaut", x)
	for n: String in DRUECK: var e := _effekt(n, "NinjaDruck", maxf(x, _taub if n == "Umgebung" else 0.0)) as AudioEffectAmplify; if e: e.volume_db = float(DRUECK[n]) * x - (6.0 * _taub if n == "Umgebung" else 0.0)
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
func _loslassen() -> void:
	_druck = 0.0; _stoss = 0.0; _hub = 0.0
	var war := _laerm.erase(get_instance_id()) or (_eigen and _taub > 0.0)
	if _eigen:
		_taub = 0.0; _ohr_t = -1.0; _hoert_auf(&"")
		if _ohr: _ohr.stop()
	if war: _anwenden()
