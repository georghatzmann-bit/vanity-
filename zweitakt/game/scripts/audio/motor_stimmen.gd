extends Node3D
## Motorklang aus EINER echten Aufnahme zur Zeit (0.2.2, zweiter Durchgang). setup(satz, eigen), dann je Bild takt(...).
## Ein Satz (audio/motor/band_*.wav) enthaelt Baender: Last x Drehzahl, echte Umdrehungen am Stueck, 1000 Werte je Umdrehung (motor_table.gd).
## Alle Baender haben an ihren Naehten kurz dieselbe Stelle. Der hoerbare Abspieler laeuft vorwaerts und huepft an zufaelligen Naehten zurueck
## (loop_begin/loop_end werden im Lauf versetzt, das Audiosystem springt auf den Wert genau): nie dieselbe Folge, keine Schleife.
## Drehzahl- oder Lastwechsel: ein zweiter, stummer Abspieler steht schon im neuen Band, auf dieselbe Kurbelstellung ausgerichtet, und wird in 50-150 ms uebergeblendet. Wie laut es wird, sagt allein die Last (engine_audio.gd), das Band gibt nur die Klangfarbe: so springt beim Wechsel nichts.
## Alle Abspieler starten im selben Augenblick und haben immer dieselbe Tonhoehe, darum bleiben sie auf den Wert genau zusammen (Spuren im AudioStreamSynchronized
## mit verschiedenen Raten laufen dagegen langsam auseinander). Godot holt die Werte in Bloecken zu 128: get_playback_position ist nur bei gemeinsamem Start genau vergleichbar.
const T := preload("res://scripts/audio/motor_table.gd")
const Waechter := preload("res://scripts/audio/waechter.gd")
const OFF := -80.0
const RATE := T.S * T.REF
class Stimme:
	var p: AudioStreamPlayer3D; var s: AudioStreamWAV; var pb: AudioStreamPlayback; var b := -1; var w := 0.0; var ziel := 0.0; var pos := 0; var alt := 0; var tempo := 20.0; var gut := false; var jetzt := true; var daneben := 0      # gut: Kurbelstellung nachgemessen
var satz := ""; var _b: Array = []; var _park := 0; var _v: Array[Stimme] = []; var _a: Stimme
var _rpm := 0.0; var _trend := 0.0; var _kl := 3; var laeuft := false; var _bereit := false; var _warte := 0; var _zu := 0; var _stand := true      ## _stand: der Satz hat ein eigenes Standgas (der E-Motor nicht)
var fehler := 0; var wechsel := 0; var spruenge := 0     ## nur fuer Pruefungen

static func gibt(n: String) -> bool: return T.SATZ.has(n)
func setup(n: String, w: AudioStreamWAV, stimmen: int, bus: StringName, us: float, schnell: bool) -> void:
	halt(); satz = n; _b = T.SATZ[n].b; _stand = _b.any(func(z: Array) -> bool: return z[0] == 3); _park = T.SATZ[n].park
	while _v.size() > stimmen: _v.pop_back().p.queue_free()
	for i in stimmen:
		if i >= _v.size():
			var x := Stimme.new(); x.p = AudioStreamPlayer3D.new(); x.p.unit_size = us; x.p.bus = bus; x.p.max_db = 3.0; x.p.panning_strength = .6; x.p.attenuation_filter_cutoff_hz = 20500.0; x.p.volume_db = OFF; x.p.set_meta(&"schnell", schnell); add_child(x.p); _v.append(x)
		var s := w.duplicate() as AudioStreamWAV; s.loop_mode = AudioStreamWAV.LOOP_FORWARD; _v[i].s = s; _v[i].p.stream = s
func halt() -> void:
	laeuft = false; _bereit = false; _a = null
	for x in _v: x.p.stop(); x.p.volume_db = OFF; x.pb = null; x.b = -1; x.w = 0.0; x.ziel = 0.0

func _naht(b: Array, k: int) -> int: return b[2][k] if b[2] is Array else b[2] + k * b[3]
## passendes Band: Last, dann naechste Drehzahl. Wer schon laeuft, bleibt bis kurz hinter die Mitte zum Nachbarn
func _band(kl: int, rpm: float, jetzt: int) -> int:
	var bi := -1; var bd := 99.0; var lr := log(maxf(rpm, 300.0))
	for i in _b.size():
		var z: Array = _b[i]; if z[0] != kl: continue
		var d := absf(lr - log(float(z[1]))) - (.018 if i == jetzt else 0.0)
		if d < bd: bd = d; bi = i
	return bi
## Last in Stufen mit Abstand zwischen Hin und Zurueck, damit es bei Halbgas nicht flattert
## roh = Last ohne Glaettung: Wer das Gas zumacht oder aufreisst, kommt ohne Umweg ueber die Teillast an
func _klasse(rpm: float, last: float, roh: float) -> int:
	var k := _kl
	if roh >= 0.0 and k < 3:
		if k < 2 and roh < .08 and last < .7: return 2
		if k > 0 and roh > .5 and last > .2: return 0
	if not _stand: k = 2 if _kl == 3 else _kl
	elif _kl == 3: k = 3 if rpm < 1950.0 and last < .45 else 2
	elif rpm < 1720.0 and last < .30: return 3
	if k == 0: k = 0 if last > .42 else (1 if last > .14 else 2)
	elif k == 1: k = 0 if last > .56 else (2 if last < .10 else 1)
	elif k == 2: k = 0 if last > .56 else (1 if last > .19 else 2)
	return k
func _lies(x: Stimme) -> int: return roundi(x.pb.get_playback_position() * RATE)
## alle zugleich starten, stumm am Dateiende. Lief das Audiosystem zwischen zwei Starts weiter, nochmal
func _anfangen() -> bool:
	if _bereit: return true
	if _warte == 0:
		for x in _v: x.s.loop_begin = _park; x.s.loop_end = _park + T.S * 14; x.p.play(float(_park) / RATE)
	_warte += 1
	for x in _v: if not x.p.playing or not x.p.has_stream_playback(): return false
	for x in _v: x.pb = x.p.get_stream_playback()
	if _warte < 2: return false
	var p0 := _lies(_v[0]); var ok := p0 > _park
	for x in _v: ok = ok and _lies(x) == p0
	ok = ok and _lies(_v[0]) == p0; _bereit = ok
	if not ok and _warte > 6: _warte = 0; fehler += 1
	return ok

## roh = Last ohne Glaettung (-1: unbekannt). rpm = hoerbare Drehzahl, ps = Tonhoehe (rpm / 750 mal Doppler), last 0..1, db = Lautstaerke je Last: [Zug, Teil, Schub, Standgas]
func takt(rpm: float, ps: float, last: float, dt: float, db: PackedFloat32Array, roh := -1.0) -> void:
	if _b.is_empty(): return
	_trend = lerpf(_trend, (rpm - _rpm) / maxf(dt, .001) if laeuft else 0.0, 1.0 - exp(-dt * 14.0)); _rpm = rpm
	if not _bereit: for x in _v: x.p.pitch_scale = ps
	if not laeuft: laeuft = true; _warte = 0; _trend = 0.0; _kl = 3 if _stand and rpm < 1950.0 and last < .45 else (0 if last > .5 else 2)
	if not _anfangen(): return
	if Waechter.frei() or _zu > 2: _zu = 0; _stellen(rpm, ps, last, roh)
	else: _zu += 1                                                                           # der Tonfaden mischt gerade: nicht auf ihn warten, Tonhoehe und Stellen ein Bild spaeter
	for x in _v:
		x.w = move_toward(x.w, x.ziel, dt * x.tempo)
		if x.w <= .002 or x.b < 0: x.p.volume_db = OFF; continue
		var v := db[_b[x.b][0]] + linear_to_db(pow(x.w, .7)); x.p.volume_db = v; x.p.max_db = clampf(v + 3.0, -24.0, 6.0)      # die Obergrenze wandert mit: nah am Ohr (Lenkersicht) waeren sonst Vollgas und Schub gleich laut und das Ueberblenden wirkungslos

## Tonhoehe und Stellen aller Abspieler im selben Augenblick, darum unter der Tonsperre. Die Arbeit selbst dauert unter 0,1 ms, das Warten auf die Sperre kann dauern (Waechter.frei)
func _stellen(rpm: float, ps: float, last: float, roh: float) -> void:
	AudioServer.lock()
	for x in _v: x.p.pitch_scale = ps
	_kl = _klasse(rpm, last, roh); var rand_ := int(RATE * ps * .030) + 260                      # so weit laeuft das Audiosystem hoechstens schon voraus
	for x in _v:
		if x.b < 0: continue
		x.pos = _lies(x)
		if x.pos < x.alt: _fenster(x, rand_); spruenge += 1
		x.alt = x.pos
	for x in _v: if x != _a and _a and x.b >= 0 and x.w <= 0.0: _messen(x)
	var soll := _band(_kl, rpm, _a.b if _a else -1); var vor := rpm + clampf(_trend * .06, -rpm * .35, rpm * .35); var auch := -1; var auch2 := -1
	if _a and _v.size() > 2:                                                                 # vorausdenken: Gegenlast und naechste Stufe schon stumm mitlaufen lassen
		auch = _band(2 if _kl == 0 or _kl == 1 else 0, maxf(vor, 2200.0) if _kl == 3 else vor, -1); var n := _band(_kl, vor, soll); auch2 = n if n != soll else -1
	if _a == null or _a.b != soll:
		var n: Stimme = null
		for x in _v: if x != _a and x.b == soll and (x.gut and x.jetzt or _a == null) and x.w < .3: n = x
		if n:
			var hart: bool = _a != null and _b[_a.b][0] != _b[soll][0]; var tp := 1.0 / ((.04 if _b[soll][0] < 2 else .07) if hart else clampf(.06 * rpm / maxf(absf(_trend), 1.0), .055, .15))      # gleiche Last: laenger ueberblenden, beide laufen Kurbelstellung auf Kurbelstellung
			if _a: _a.ziel = 0.0; _a.tempo = tp
			if n.p.max_distance == Waechter.STUMM and (_a == null or _a.p.max_distance != Waechter.STUMM): n.p.max_distance = 0.0      # der Tonwaechter hatte ihn stillgelegt, weil er stumm war: sofort wieder hoerbar
			n.ziel = 1.0; n.tempo = tp if _a else 60.0; _a = n; wechsel += 1
		else: _los(soll, soll, soll, soll, rand_)
	if auch2 >= 0: _los(auch2, soll, auch, auch2, rand_)
	if auch >= 0: _los(auch, soll, auch, auch2, rand_)
	AudioServer.unlock()
## steht der stumme Abspieler auf derselben Kurbelstellung wie der hoerbare? Einzelne Bilder duerfen einen Block auseinander liegen, dauernd daneben: neu setzen
func _messen(x: Stimme) -> void:
	x.jetzt = true
	if _b[x.b][0] == 3 or _b[_a.b][0] == 3: x.gut = true; x.daneben = 0; return
	var d := posmod(_a.pos - x.pos, T.S)
	if mini(d, T.S - d) < 12: x.gut = true; x.daneben = 0; return
	x.daneben += 1; x.jetzt = false
	if x.daneben > 5: x.b = -1; x.gut = false; fehler += 1
## stummen Abspieler ins Band setzen, auf die Kurbelstellung des hoerbaren gerechnet
func _los(b: int, soll: int, auch: int, auch2: int, rand_: int) -> void:
	for x in _v: if x.b == b and x != _a and x.ziel == 0.0 and x.w < .3: return              # ist schon da
	for x in _v: if x != _a and x.b >= 0 and x.w <= 0.0 and x.gut and not x.jetzt: return     # gerade einen Block auseinander: naechstes Bild
	for x in _v:
		if x == _a or x.w > 0.0 or (x.b >= 0 and x.b in [soll, auch, auch2] and x.b != b): continue
		var z: Array = _b[b]; var k := randi() % maxi(1, int(z[4]) - 4); var hin := maxi(0, _naht(z, k) - int(T.S * .5)); x.s.loop_end = _park + T.S * 14; x.s.loop_begin = 0
		if _a and _b[_a.b][0] != 3 and z[0] != 3: hin += posmod(_a.pos - hin, T.S)
		x.pb.seek((hin + .5) / RATE); x.b = b; x.gut = false; x.daneben = 0; x.pos = hin; x.alt = hin; _fenster(x, rand_); return
## naechster Sprung: vorwaerts bis zu einer zufaelligen Naht, von dort zurueck zu einer frueheren
func _fenster(x: Stimme, rand_: int) -> void:
	var z: Array = _b[x.b]; var n: int = z[4]; var von := 0
	while von < n - 1 and _naht(z, von) < x.pos + rand_ * 2 + 100: von += 1
	var bis := mini(n - 1, von + 1 + randi() % maxi(1, n - von)); var zu := randi() % maxi(1, bis - 2) if bis > 2 else 0
	var e := _naht(z, bis); var a := _naht(z, zu)
	if e > x.s.loop_end: x.s.loop_end = e; x.s.loop_begin = a
	else: x.s.loop_begin = a; x.s.loop_end = e
