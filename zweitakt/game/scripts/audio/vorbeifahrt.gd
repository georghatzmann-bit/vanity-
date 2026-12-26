extends Node3D
## AUTOS, WIE SIE KLINGEN: jede Vorbeifahrt ist EINE echte Aufnahme am Stueck (Doppler, Klangfarbe von vorn, neben und hinten sind echt), keine Schleife mit Lautstaerke.
## verkehr.gd ruft jedes Bild takt(). Fuer jeden nahen Wagen wird ausgerechnet, wann er dem Ohr am naechsten kommt (tca) und wie nah (dmin). Dann laeuft eine passende Aufnahme so los,
## dass ihre engste Stelle genau dann kommt. Unterwegs wird nachgefuehrt: Zeit ueber hoechstens 6 % Tempo, Lautstaerke ueber den gemessenen Pegelverlauf (vorbei_table.gd):
## Entfernung der Aufnahme heraus, Entfernung im Spiel hinein. Bremst der Wagen, biegt ab oder faehrt mit, blenden die Schleifen ein (Leerlauf im Stand, Rollen in Fahrt).
## Anfahren aus dem Stand: eigene Aufnahmen. Haus dazwischen: leiser. Aufnahmen und Tabelle: tools/klang_welt.py
const Sfx := preload("res://scripts/audio/sfx.gd")
const Tab := preload("res://scripts/audio/vorbei_table.gd")
const PLAETZE := 5
const HOEREN := 75.0                       ## Schleifen bis hier (m)
const FERN := 150.0                        ## Vorbeifahrten beginnen schon so weit weg
const BEZUG := -2.0                        ## dB: Vorbeifahrt in 3 m Abstand mit 50 km/h (Datei hat an der engsten Stelle -14 dB)
const STAND := {pkw = -13.0, diesel = -10.0, transporter = -9.0, lkw = -6.0}          ## dB: Leerlauf ist viel leiser als Fahren
const GAS := {pkw = -6.0, transporter = -4.0, lkw = -1.0}                        ## dB neben BEZUG: Anfahren aus dem Stand
const ORDNER := "res://assets/audio/fx/"
class Platz extends RefCounted:
	var w: Object = null; var kl := ""; var n: Node3D; var stand: AudioStreamPlayer3D; var roll: AudioStreamPlayer3D; var auf: AudioStreamPlayer3D
	var satz: Array = []; var t := 0.0; var bl := 0.0; var an := false                    ## laufende Aufnahme · Stelle darin (s) · 0 Schleifen, 1 Aufnahme
	var zu := 0.0; var zu_z := 0.0; var strahl := 0.0; var stand_l := -60.0; var roll_l := -60.0; var ruhe := 0.0; var stand_t := 0.0
	var pf := Vector3.ZERO; var vf := Vector3.ZERO; var neu := true; var fehl := 0.0
var _pl: Array[Platz] = []; var _ohr := Vector3.INF; var _vo := Vector3.ZERO; var _wahl_t := 0.0; var _zuletzt: Array[String] = []; var _nach := {}
var boden: Object = null
var statistik := {fahrten = 0, anfahrten = 0, abgebrochen = 0, fehler_s = 0.0}

func _ready() -> void:
	name = "Vorbeifahrt"
	for z: Array in Tab.FAHRTEN:
		if not _nach.has(z[1]): _nach[z[1]] = []
		_nach[z[1]].append(z)
	for i in PLAETZE:
		var p := Platz.new(); p.n = Node3D.new(); add_child(p.n); p.stand = _spieler(p.n, 5.0, 60.0); p.roll = _spieler(p.n, 7.0, 220.0); p.auf = _spieler(p.n, 7.0, 0.0); p.auf.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED; p.auf.attenuation_filter_cutoff_hz = 20500.0; p.auf.max_db = 6.0; _pl.append(p)

func _spieler(n: Node3D, us: float, weit: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.bus = &"Umgebung"; p.unit_size = us; p.max_distance = weit; p.attenuation_filter_cutoff_hz = 6500.0; p.attenuation_filter_db = -18.0; p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED; p.volume_db = -60.0; n.add_child(p); return p

static func klasse(w: Object) -> String: return "lkw" if w.art in ["zugmaschine", "bus", "traktor"] else ("transporter" if w.art == "transporter" else "pkw")
static func diesel(w: Object) -> bool: return w.nr % 3 == 0 or w.art == "transporter"

## wagen: alles mit p, h, v, a_ist, art, nr, ab (verkehr.gd). ohr: Kamera. nass 0..1
func takt(dt: float, wagen: Array, ohr: Vector3, nass := 0.0) -> void:
	if dt <= 0.0: return
	var v := (ohr - _ohr) / dt if _ohr.is_finite() else Vector3.ZERO; _ohr = ohr
	if v.length() > 90.0: v = _vo                                                             # Kameraschnitt
	_vo = _vo.lerp(v, 1.0 - exp(-dt * 6.0)); _wahl_t -= dt
	if _wahl_t <= 0.0: _wahl_t = .1; _waehlen(wagen)
	for p in _pl: if p.w: _fuehren(p, dt, nass)

func _wichtig(w: Object) -> float: return float(w.ab) - (8.0 if float(w.v) > 2.0 else 0.0)
func _waehlen(wagen: Array) -> void:
	var l := wagen.filter(func(w: Object) -> bool: return w.ab < (FERN if w.v > 6.0 else 40.0))
	l.sort_custom(func(a: Object, b: Object) -> bool: return _wichtig(a) < _wichtig(b)); l = l.slice(0, PLAETZE)
	for p in _pl: if p.w and not p.w in l and not (p.an and p.w.ab < FERN and not p.w.tot): _frei(p)
	for w: Object in l:
		var frei: Platz = null; var da := false
		for p in _pl:
			if p.w == w: da = true; break
			if p.w == null and frei == null: frei = p
		if not da and frei: frei.w = w; frei.kl = klasse(w); frei.neu = true; frei.strahl = 0.0; frei.stand_t = 9.0; frei.zu = 0.0

func _frei(p: Platz) -> void:
	p.w = null; p.an = false; p.bl = 0.0; p.satz = []; p.stand_l = -60.0; p.roll_l = -60.0
	for a: AudioStreamPlayer3D in [p.stand, p.roll, p.auf]: a.stop()
	p.stand.stream = null; p.roll.stream = null

func _fuehren(p: Platz, dt: float, nass: float) -> void:
	var w: Object = p.w; var ve := Vector3(w.h.x, 0, w.h.y) * float(w.v); var wp: Vector3 = w.p + Vector3(0, .6, 0)
	if p.neu or p.pf.distance_squared_to(wp) > 100.0: p.pf = wp; p.vf = ve; p.neu = false
	p.vf = p.vf.lerp(ve, 1.0 - exp(-dt * 8.0)); p.pf += p.vf * dt; p.pf = p.pf.lerp(wp, 1.0 - exp(-dt * 7.0)); p.n.global_position = p.pf           # ferne Wagen rechnen nur 10-mal je Sekunde: hier glatt
	var q := Vector2(p.pf.x - _ohr.x, p.pf.z - _ohr.z); var d := maxf(p.pf.distance_to(_ohr), 1.0); var vr := Vector2(p.vf.x - _vo.x, p.vf.z - _vo.z); var vv := vr.length()
	var tca := -q.dot(vr) / maxf(vv * vv, .01); var dmin := (q + vr * tca).length() if vv > .5 else d; var v := float(w.v)
	p.strahl -= dt
	if p.strahl <= 0.0 and d < 120.0: p.strahl = randf_range(.25, .4); p.zu_z = _verdeckt(p.pf)
	p.zu = lerpf(p.zu, p.zu_z, 1.0 - exp(-dt * 5.0)); var haus := -9.0 * p.zu
	p.ruhe -= dt
	# --- Aufnahme anfangen
	if not p.an and p.ruhe <= 0.0:
		p.stand_t = p.stand_t if v < .8 else p.stand_t + dt
		if v < .5: p.stand_t = 0.0
		elif p.stand_t < .6 and v > .35 and float(w.a_ist) > .4 and d < 45.0: p.stand_t = 9.0; _los(p, "an_" + p.kl, 0.0, 0.0, 0.0)
		elif vv > 5.5 and v > 4.0 and tca > .5 and tca < 9.0 and dmin < 32.0 and q.length() < 24.0 + vv * 7.0: _los(p, p.kl, tca, dmin / vv, nass)
	# --- Aufnahme fuehren
	var ziel := 0.0
	if p.an:
		var s: Array = p.satz; var ende := float(s[5]); var kurve: Array = s[6]; var ton := 1.0; ziel = 1.0
		if not str(s[1]).begins_with("an_"):
			var e := (float(s[2]) - p.t) - tca; p.fehl = e; ton = clampf(1.0 + e * .25 / maxf(absf(tca) * .35, .6), .94, 1.06)                       # Wagen kommt frueher: etwas schneller abspielen
			if absf(tca) < .2: statistik.fehler_s = lerpf(statistik.fehler_s, absf(e), .2)
			if vv < 3.0 or absf(e) > maxf(1.0, absf(tca) * .55): ziel = -1.0
		elif v < 1.0 and p.t > 1.0: ziel = -1.0
		p.t += dt * ton; var k := p.t * 4.0; var i := clampi(int(k), 0, kurve.size() - 1); var auf_l := lerpf(float(kurve[i]), float(kurve[mini(i + 1, kurve.size() - 1)]), k - floorf(k)); var spitz := float(s[3]); var nah := absf(p.t - float(s[2]))
		if not str(s[1]).begins_with("an_") and nah < 1.2: auf_l = -10.0 * log(1.0 + pow(nah / spitz, 2.0)) / log(10.0)                          # um die engste Stelle ist die Tabelle zu grob: gemessene Kurve
		var soll: float = BEZUG + float(GAS[p.kl]) if str(s[1]).begins_with("an_") else _laut(v); p.auf.pitch_scale = ton
		var lv := soll + clampf(-20.0 * log(d / 3.0) / log(10.0) - auf_l, -16.0, 11.0)
		if p.t > ende - .1 or ziel < 0.0 and p.bl <= .02: p.an = false; p.auf.stop(); p.ruhe = .6; p.satz = []; if ziel < 0.0: statistik.abgebrochen += 1
		p.bl = move_toward(p.bl, maxf(ziel, 0.0), dt / (.35 if ziel > 0.0 else .6))
		if p.an: p.auf.volume_db = clampf(lv + haus + linear_to_db(maxf(sin(p.bl * PI * .5), .001)), -70.0, 9.0)
	else: p.bl = move_toward(p.bl, 0.0, dt * 2.0)
	# --- Schleifen: Leerlauf im Stand, Rollen in Fahrt
	var rest := linear_to_db(maxf(cos(p.bl * PI * .5), .001)); var im_stand := clampf(1.0 - (v - 1.0) / 3.5, 0.0, 1.0)
	_schleife(p.stand, ("auto_lkw" if p.kl == "lkw" else ("auto_diesel" if diesel(w) else "auto_benzin")), linear_to_db(maxf(im_stand, .001)) + float(STAND["diesel" if p.kl == "pkw" and diesel(w) else p.kl]) + (0.0 if p.an and v < 4.0 else rest) + haus, d < 42.0 and im_stand > .02, .96 + .09 * float(w.zufall) + .06 * clampf(v / 4.0, 0.0, 1.0))
	_schleife(p.roll, "auto_rollen_lkw" if p.kl == "lkw" else ("auto_nass" if nass > .5 else "auto_rollen"), _laut(maxf(v, 1.0)) - 1.0 + rest + haus, d < HOEREN and v > 1.2 and p.bl < .98, .92 + clampf(v / 25.0, 0.0, 1.0) * .18)

## Reifen und Motor werden je Verdopplung des Tempos rund 9 dB lauter
func _laut(v: float) -> float: return BEZUG + clampf(30.0 * log(maxf(v, 1.0) / 13.9) / log(10.0), -18.0, 8.0)

## Leerlauf bleibt beim Anfahren noch einen Moment unter dem Gas liegen, wie in echt
func _schleife(a: AudioStreamPlayer3D, n: String, db: float, an: bool, ton: float) -> void:
	if not an or db < -45.0:
		if a.playing: a.stop()
		return
	if a.stream == null or a.get_meta(&"n", "") != n: a.stop(); a.stream = Sfx.stream(n); a.set_meta(&"n", n)
	if absf(a.pitch_scale - ton) > .006: a.pitch_scale = ton
	if absf(a.volume_db - db) >= .2: a.volume_db = db
	if not a.playing and a.stream: a.play(randf() * a.stream.get_length())

## passende Aufnahme: Art, Tempo, wie spitz (T), nass, zuletzt nicht gehoert
func _los(p: Platz, art: String, tca: float, t_spiel: float, nass: float) -> void:
	if nass > .5 and art in ["pkw", "transporter"]: art = "nass"
	elif art == "pkw" and _pflaster(p.pf): art = "pflaster"
	var l: Array = _nach.get(art, _nach.pkw); var kmh := maxf(float(p.w.v) * 3.6, 10.0); var best: Array = []; var bw := INF
	for z: Array in l:
		var vor := float(z[2]) - tca; if vor < -.05: continue                                 # Aufnahme faengt spaeter an: noch warten
		var x := randf() * .35 + (1.2 if z[0] in _zuletzt else 0.0)
		if not art.begins_with("an_"): x += absf(log(kmh / float(z[4]))) + .5 * absf(log(maxf(t_spiel, .08) / float(z[3])))
		if x < bw: bw = x; best = z
	if best.is_empty(): return
	var s: AudioStream = load(ORDNER + str(best[0]) + ".ogg"); if s == null: return
	_zuletzt.append(best[0]); if _zuletzt.size() > 6: _zuletzt.pop_front()
	p.satz = best; p.t = maxf(float(best[2]) - tca, 0.0) if not art.begins_with("an_") else 0.0; p.an = true; p.bl = 0.0 if p.roll.playing or p.stand.playing else .25; p.auf.stream = s; p.auf.volume_db = -60.0; p.auf.pitch_scale = 1.0; p.auf.play(p.t); statistik["anfahrten" if art.begins_with("an_") else "fahrten"] += 1

## Kopfsteinpflaster klingt ganz anders: eigene Aufnahmen
func _pflaster(p: Vector3) -> bool:
	if boden == null: boden = Game.world.sys.get("ground") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	return boden != null and is_instance_valid(boden) and str(boden.surface(p.x, p.z)) == "cobble"

func _verdeckt(von: Vector3) -> float:
	if not is_inside_tree(): return 0.0
	var sp := get_world_3d().direct_space_state; if sp == null: return 0.0
	var q := PhysicsRayQueryParameters3D.create(von + Vector3(0, 1.0, 0), _ohr, 1); return 1.0 if not sp.intersect_ray(q).is_empty() else 0.0
