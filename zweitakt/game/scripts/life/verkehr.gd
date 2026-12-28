extends Node3D
## FAHRENDER VERKEHR. So viel, wie in einer kleinen Stadt wirklich faehrt: Regler auf Vorgabe (0,7) hoechstens 13 Wagen im Umkreis von 460 m, fast alle auf den Hauptstrassen,
## in Wohnstrassen alle paar Minuten einer, nachts so gut wie keiner. Nur die Autobahn ist voll (eigene Zahl, nur in ihrer Naehe). Rechnung: _bedarf(). Dazu die Buslinie. Jeder Wagen faehrt auf dem Spurnetz (netz.gd) und
## haelt Abstand (IDM), beachtet Vorfahrt, rechts vor links, Ampeln und Kreisel. Das Moped sieht er immer (_rad): 1,7 s Abstand, bremst rechtzeitig, weicht im Notfall aus,
## wartet hinter einem Stehenden ein paar Sekunden und faehrt dann langsam vorbei. Beruehrt er es doch, bleibt er stehen. Gehupt wird nur mit Grund (_hupen).
## RECHENZEIT: Jeder Wagen denkt und faehrt in seinem eigenen Takt (takt: 15-mal je Sekunde am Moped, 3-mal in der Ferne), dazwischen gleitet nur das Bild (pose).
##   wagen: Array[Wagen] · setze(art, spur, s, opt) -> Wagen · fahre(art, teile, opt) -> Wagen · weg(w) · getroffen(w, staerke, richtung)
## Darstellung: nah (< 34 m) echte Knoten mit Raedern, dahinter gesammelt (MultiMesh). Koerper zum Anstossen nur in der Naehe des Mopeds (Ebene 4).
const Kat := preload("res://scripts/life/auto_katalog.gd")
const Fz := preload("res://scripts/life/fahrzeug.gd")
const Netz := preload("res://scripts/life/netz.gd")
const VNetz := preload("res://scripts/life/verkehr_netz.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Fahrton := preload("res://scripts/audio/vorbeifahrt.gd")
const HOECHSTENS := 62                         ## alles zusammen, mit Autobahn
const ORT_VORGABE := 13                        ## Wagen im Ort bei Vorgabe (Regler 0,7) im Umkreis R_WEG, auch zum Feierabend nie mehr
const JE_KM := {secondary = 2.5, tertiary = 1.5, motorway_link = 1.5, residential = .27, living_street = .05, service = .05}      ## Wagen je km Fahrspur bei Vorgabe zum Feierabend
## Uhrzeit -> Anteil im Ort (Feierabend = 1). Autobahn: _tag_a8()
const TAG := [[0.0, .04], [4.5, .04], [5.5, .22], [6.5, .62], [7.5, .90], [9.0, .72], [12.0, .74], [14.5, .78], [16.0, 1.0], [18.0, 1.0], [19.5, .60], [21.0, .30], [22.5, .12], [24.0, .04]]
const REGLER := [[0.0, 0.0], [.35, .4], [.7, 1.0], [1.0, 2.4]]      ## Reglerstellung -> Vielfaches der Vorgabe (ganz oben rund 31 Wagen: gut die Haelfte von frueher)
const R_NAH := 34.0
const R_MITTE := 125.0
const Himmel := preload("res://scripts/world/sky.gd")
const KARG := [[20.0, 55.0], [16.0, 42.0], [13.0, 32.0], [10.0, 22.0]]          ## "niedrig" je Sparschritt der Automatik (sky.gd karg()): ab hier das einfache und das ganz einfache Bild. Nur fuers Auge, die Autos fahren gleich
var _rn := R_NAH; var _rm := R_MITTE
const R_WEG := 460.0
const R_WEG_SICHT := 820.0                     ## wen man noch sieht, der bleibt bis hierhin
const R_SETZ := 90.0                           ## naeher wird nie ein Wagen eingesetzt oder weggenommen
const R_WEG_A8 := 950.0
const R_KOERPER := 46.0
const G := 9.81
const FOLGE_T := 1.7                           ## Abstand zum Moped in Sekunden
const HUPE_WAGEN := 25.0                       ## derselbe Wagen hupt fruehestens nach so vielen Sekunden wieder
const HUPE_ALLE := 10.0                        ## und im ganzen Umkreis hoechstens einer in dieser Zeit
const ZELLE := 48.0                            ## Raster fuer die Suche nach Nachbarn (m)
enum {ROT, ROTGELB, GRUEN, GELB}                 ## wie props.gd

class Wagen extends RefCounted:
	var klemmt := false                         ## langer Wagen, dessen Weg irgendwann durch eine Ecke fuehrt, um die er nicht kommt
	var nr := 0; var art := ""; var info := {}; var farbe := 0; var kz := 0; var zufall := 0.0
	var bug := 2.0; var heck := 2.0; var hinten := 2.0; var breit := 1.8; var rs := 1.3        ## hinten = Heck samt Anhaenger, rs = halber Radstand
	var pfad := PackedInt32Array(); var pi := 0; var s := 0.0                                 ## s = Wagenmitte auf dem aktuellen Teil
	var v := 0.0; var a := 0.0; var wunsch := 0.0; var vmax := 50.0; var stil := 1.0; var zug := 1.6
	var vers := 0.0; var vers_z := 0.0; var vers_v := 0.0                                     ## seitlicher Versatz (+ = rechts)
	var bits := 256; var denk := 0.0; var warte := 0.0; var block := 0.0; var frei := -1; var frei2 := -1
	var schock := 0.0; var halt_t := 0.0; var hupe_t := 0.0; var alarm := 0.0
	var p := Vector3.ZERO; var h := Vector2(0, -1); var xf := Transform3D(); var ab := 999.0    ## ab = Abstand zur Kamera
	var nick := 0.0; var nick_v := 0.0; var roll := 0.0; var roll_v := 0.0; var lenk := 0.0; var lenk_b := 0.0; var fs := Vector3(0, 0, 1); var a_ist := 0.0; var gier := 0.0
	var nah: Node3D = null; var koerper: AnimatableBody3D = null
	var fest := false; var kreis := false; var halte: Array = []; var halt_i := -1             ## feste Strecke / Rundkurs / Haltestellen
	var melde := PackedInt32Array()
	var anh: Anhang = null
	var ueber := false; var nass := 1.0; var bild := 0
	var grund := -1; var grund_art := 0                                                       ## auf wen er wartet (nr; -1 niemand, -2 Moped/Streife/Fussgaenger) und warum: 1 Vordermann, 2 Vorfahrt, 3 kein Platz dahinter, 4 Engstelle
	var vorgel := 0.0; var laesst := -1; var runde := 0; var weich := 0.0; var weich_a := 0.0; var weich_t := -9.0; var bitte_t := -99.0; var bitte_zu := 0.0; var nerv := 0.0; var stand := 0.0                    ## Vortritt bekommen (s) · wen er gerade vorlaesst · wie lange das Moped ihn schon aufhaelt · wie lange er steht
	var takt := .1; var uhr := 0.0; var faellig := 0.0                                        ## eigener Takt: zuletzt gerechnet, naechstes Mal faellig
	# Bild: die letzten gerechneten Lagen mit ihrer Uhrzeit. Gezeigt wird der Wagen, wo er vor `verzug` Sekunden war; der Verzug aendert sich nur langsam,
	# so faehrt das Bild auch dann gleichmaessig weiter, wenn der Takt wechselt (sonst ruckt es bei jeder Rechnung und an jeder Taktgrenze).
	var bt := PackedFloat64Array(); var bx: Array[Transform3D] = []; var ba: Array[Transform3D] = []; var va := .1; var vz := .1; var vt := 0.0
	var ferne: MeshInstance3D = null; var stufe := -1; var fbits := -1                       ## Bild ab 34 m (ein Knoten je Wagen, zwei Stufen)
	var zelle := Vector2i(99999, 0); var nahe: Array[Wagen] = []; var nahe_t := -1.0; var tot := false; var mab := 999.0      ## Raster, Nachbarn, Abstand zum Moped
	var ueber_s := -1.0; var folgt := 0.0; var ausw := 0.0; var ausw_t := 0.0; var sperre := 0.0; var br_t := 0.0; var hupe_bis := 0.0; var quer_v := 0.0; var fh := Vector2(0, -1); var kl := Vector2(9, 9); var kl_t := -1.0; var schraeg := 0.0; var rueck := 0.0; var rammt := 0.0      ## Seite beim Vorbeifahren · wie lange schon dahinter · Notausweichen · steht nach Beruehrung · Seitentempo · Richtung der Fahrlinie (h ist die Nase, schraeg = Winkel dazwischen) · setzt zurueck (m)
	func teil() -> int: return pfad[pi]
	var vr := .03                                                                             ## so schnell aendert sich der Verzug (s je s). Weit weg halb so schnell: Bei 60 km/h sah der Wechsel des Takts sonst aus wie ein harter Tritt auf die Bremse
	func verzug(t: float) -> float: return move_toward(va, vz, maxf(t - vt, 0.0) * vr)
	func _spur(l: Array[Transform3D], t: float) -> Transform3D:
		var k := bt.size() - 2
		if k < 0: return l[0]
		var z := t - verzug(t)
		while k > 0 and bt[k] > z: k -= 1
		return l[k].interpolate_with(l[k + 1], clampf((z - bt[k]) / maxf(bt[k + 1] - bt[k], .001), 0.0, 1.35))
	func pose(t: float) -> Transform3D: return _spur(bx, t)
	func pose_anh(t: float) -> Transform3D: return _spur(ba, t)
	## Neue Lage merken; t = Uhrzeit, dtp = Rechenschritt. Danach steht in takt, wann wieder gerechnet wird.
	func merken(t: float, dtp: float, wunsch: float) -> void:
		va = verzug(t - dtp); vt = t - dtp; vr = .014 if mab > 90.0 else .03; vz = wunsch + dtp * 1.25; takt = clampf(va - dtp * 1.25, .05, wunsch)
		while bt.size() > 2 and bt[1] < t - va - dtp * 2.0:
			bt.remove_at(0); bx.pop_front(); if anh: ba.pop_front()
		bt.append(t); bx.append(xf); if anh: ba.append(anh.xf)
## Ein Zweirad, auf das alle aufpassen: der Spieler oder ein Mitspieler
class Rad extends RefCounted:
	var knoten: Node3D = null; var q := Vector2.ZERO; var ve := Vector2.ZERO; var h := Vector2(0, -1); var y := 0.0; var tempo := 0.0
	var sturz := false; var sturz_t := -99.0; var wild := 0.0; var steht := 0.0; var reihe := false; var wege := {}; var spur := -1; var letzte := -1; var letzte_t := -9.0; var s := 0.0; var ab := 0.0; var auf_linie := false; var falsch := 0.0; var dreh := 0.0; var gegen_t := 0.0; var vorfahrt_t := -99.0; var ich := false; var zuletzt := -1.0
class Anhang extends RefCounted:
	var art := ""; var info := {}; var vorn := 1.6; var achse := 8.7; var q := Vector2.ZERO; var h := Vector2(0, -1); var xf := Transform3D(); var nah: Node3D = null; var ferne: MeshInstance3D = null; var stufe := -1; var fbits := -1; var koerper: AnimatableBody3D = null; var breit := 2.5

var netz: Netz
var nz := VNetz.new()
var wagen: Array[Wagen] = []
var auf: Array = []                            ## Teil -> Array[Wagen] (wer faehrt gerade darauf)
var kommt: Array = []                          ## Verbindung -> Array[Wagen] (wer will demnaechst darueber)
var dichte := 0.7; var stunde := 15.0; var nacht := false; var naesse := 0.0
var props: Node = null; var boden: Node = null
var hindernisse: Array = []                    ## [Vector2 Ort, Vector2 Tempo, Radius, Hoehe, Art] - Mopeds, Streife, Fussgaenger auf der Fahrbahn
var fuss: Array = []                           ## fuellt passanten.gd
var streife: Node = null
var kamera := Vector3.ZERO; var blick := Vector3.FORWARD
var spieler := {}                              ## {p, v, y, spur, s}
var statistik := {haenger = 0, sichtbar = 0, knoten = 0, vortritt = 0, umgeplant = 0, ueberholt = 0, gesetzt = 0, entfernt = 0, hupen = 0, treffer = 0, hupe_vorfahrt = 0, hupe_entgegen = 0, hupe_blockiert = 0, hupe_ramm = 0, beruehrt = 0, notbremse = 0, ausgewichen = 0}
var bilder := true
signal treffer(w: Wagen, staerke: float)
const VORRAT := {kompakt = 3, kombi = 3, klein = 2, suv = 2, limo = 2, transporter = 2, oldie = 1, bus = 1, traktor = 1}
signal vorfall(art: String, w: Wagen)          ## "vorfahrt" | "entgegen" | "blockiert" | "ramm" | "rot" (ohne Wagen): was das Moped einem Wagen angetan hat (die Streife hoert mit)
var _nr := 0; var _fpool: Array[MeshInstance3D] = []; var _pool := {}; var _kpool := {}; var _rng := RandomNumberGenerator.new(); var _gibt := PackedByteArray(); var _zip: Array = []; var _amp_s := PackedFloat32Array(); var _amp_i := PackedInt32Array()
var _a8: PackedInt32Array = []; var _a8_mitte := PackedVector2Array(); var _t := 0.0; var _nach_t := 0.0; var _sp_t := 0.0; var _erst := true; var _kam := Vector3.ZERO; var _fahrton: Fahrton = null; var _ton_t := 0.0; var _bild := 0; var _licht_t := 0.0
var _busse: Array[Wagen] = []; var _gaeste: Array = []; var _bitte := {}; var _loes_t := 0.0; var _gassen := {}; var _lange: Array[Wagen] = []
var raeder: Array[Rad] = []; var _ich := Rad.new(); var _raster := {}; var _hupe_bis := 0.0; var _um_mich: Array[Wagen] = []; var _um_t := 0.0; var _dtp := 1.0 / 60.0; var _fern_bild := 0; var _ist_bahn := PackedByteArray(); var _hind_t := 0.0; var _andere: Array[Node] = []
# Fahrweg des gerade denkenden Wagens (wiederverwendet, damit nichts neu angelegt wird)
var _bu := PackedFloat32Array(); var _bp := PackedVector2Array(); var _br := PackedVector2Array(); var _bz := 0; var _b_wer := -1; var _b_t := -1.0; var _b_weit := 0.0
var _z := 0.0; var _zmin := -4.1; var _zmax := .9; var _dran := false; var _haelt := false; var _folge := false

func _guete(stufe: String) -> void: Fz.Leute.guete(stufe); Kat.guete(stufe)
func setup(n: Netz) -> void:
	netz = n; if not gerichtet: nz.richten(n)
	if not Events.graphics_changed.is_connected(_guete): Events.graphics_changed.connect(_guete)
	_guete(str(Game.settings.get("preset", "hoch")))
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.randomize()
	var z := netz.teile.size(); _ist_bahn.resize(z); _bu.resize(48); _bp.resize(48); _br.resize(48); auf.resize(z); kommt.resize(z); _gibt.resize(z); _zip.resize(z); _amp_s.resize(z); _amp_i.resize(z)
	for i in z:
		auf[i] = []; kommt[i] = []; _amp_i[i] = -1; _ist_bahn[i] = 1 if netz.art(i).begins_with("motorway") else 0
		if i < netz.spuren:
			var t: Dictionary = netz.teile[i]
			if t.amp != null: _amp_i[i] = int(t.amp[0]); _amp_s[i] = float(t.amp[1])
			if str(t.k) == "motorway" and netz.gut[i]: _a8.append(i); _a8_mitte.append(netz.flach(i, int(t.n) / 2))
		else:
			var zi := PackedInt32Array(); var bahn := str(netz.teile[netz.nach[i]].k) == "motorway"
			for f: PackedFloat32Array in netz.kf[i]:
				if bahn and netz.nach[int(f[0])] == netz.nach[i]: zi.append(int(f[0])); zi.append(int(f[1])); zi.append(int(f[3]))             # Autobahn: Reissverschluss statt anhalten
				elif f[5] == 1.0: _gibt[i] = 1
			_zip[i] = zi
	_stuecke()
	if bilder and not vorrat_spaeter: for art: String in VORRAT: vorrat(art)
## Nahe Modelle schon beim Laden bauen: im Spiel gaebe jedes neue einen kleinen Ruckler. life.gd macht das Art fuer Art, damit das Ladebild nicht steht
var vorrat_spaeter := false; var gerichtet := false
func vorrat(art: String) -> void:
	var l: Array = []                          # erst alle holen, dann alle zurueck: sonst laege derselbe Wagen mehrfach im Vorrat, und zwei Autos teilten sich ein Bild
	for i in int(VORRAT[art]): l.append(_pool_holen(art))
	for f: Node3D in l: _pool_zurueck(f)

# ================================================================ Wagen anlegen und entfernen
func setze(art: String, teil: int, s: float, opt := {}) -> Wagen:
	var i := Kat.info(art)
	if i.is_empty(): return null
	var w := Wagen.new(); w.nr = _nr; _nr += 1; w.art = art; w.info = i; w.farbe = int(opt.get("farbe", Kat.farbe(art, _rng.randi() & 0xffff))); w.kz = int(opt.get("kz", _rng.randi_range(0, 89))); w.zufall = float(opt.get("zufall", _rng.randf()))
	w.bug = i.bug; w.heck = i.heck; w.hinten = i.heck; w.breit = i.B; var ax: Array = i.achsen; w.rs = (float(ax[-1]) - float(ax[0])) * .5
	w.stil = float(opt.get("stil", _rng.randf_range(.90, 1.06))); w.zug = 1.7; w.vmax = 60.0
	match art:
		"zugmaschine": w.vmax = 24.4; w.zug = .75; w.stil = minf(w.stil, .98)
		"traktor": w.vmax = 11.4; w.zug = .8
		"bus": w.vmax = 23.0; w.zug = 1.0; w.stil = .92
		"transporter": w.vmax = 36.0; w.zug = 1.3
		"oldie": w.vmax = 25.0; w.zug = 1.0; w.stil = .88
	if opt.has("tempo"): w.vmax = float(opt.tempo)
	w.pfad = PackedInt32Array(opt.get("teile", [teil])); w.fest = opt.has("teile"); w.kreis = opt.get("kreis", false); w.s = s
	if art in ["zugmaschine", "traktor"] and not opt.get("solo", false):
		var x := Anhang.new(); x.art = "auflieger" if art == "zugmaschine" else "anhaenger"; x.info = Kat.info(x.art)
		if not x.info.is_empty():
			var ac: Array = x.info.achsen; x.vorn = float(i.get("sattel", i.get("haken", 2.0))); x.achse = (float(ac[0]) + float(ac[-1])) * .5; x.breit = x.info.B; w.anh = x; w.hinten = x.vorn + float(x.info.heck)
	auf[w.teil()].append(w); wagen.append(w); _verlaengern(w); _melden(w); w.v = float(opt.get("v", minf(netz.tempo(w.teil(), s) * w.stil, w.vmax))); w.bits = 256; statistik.gesetzt += 1; w.uhr = _t; w.takt = .1; w.faellig = _t + _rng.randf() * .1
	_stellen(w, 0.0, true); w.vz = w.takt + _dtp * 1.25; w.va = w.vz; w.vt = _t
	w.bt = [_t - .5, _t]; w.bx = [Transform3D(w.xf.basis, w.xf.origin + w.xf.basis.z * w.v * .5), w.xf]            # faehrt vom ersten Bild an
	if w.anh: w.ba = [Transform3D(w.anh.xf.basis, w.anh.xf.origin + w.anh.xf.basis.z * w.v * .5), w.anh.xf]
	return w

## Wagen auf fester Strecke fahren lassen (Missionen, Begleitfahrzeuge). opt: tempo m/s, farbe, kz, ab (Meter), kreis
func fahre(art: String, teile: PackedInt32Array, opt := {}) -> Wagen:
	if teile.is_empty(): return null
	var o: Dictionary = opt.duplicate(); o.teile = teile; return setze(art, teile[0], float(opt.get("ab", 0.0)), o)

func weg(w: Wagen) -> void:
	w.tot = true; auf[w.teil()].erase(w); _abmelden(w); wagen.erase(w); _busse.erase(w); _um_mich.erase(w); if _raster.has(w.zelle): _raster[w.zelle].erase(w)
	_nah_weg(w); _koerper_weg(w); statistik.entfernt += 1

func _melden(w: Wagen) -> void:
	_abmelden(w)
	for i in range(w.pi + 1, mini(w.pfad.size(), w.pi + 7)): if w.pfad[i] >= netz.spuren: kommt[w.pfad[i]].append(w); w.melde.append(w.pfad[i])
func _abmelden(w: Wagen) -> void:
	for c in w.melde: kommt[c].erase(w)
	w.melde.clear()

## Naechste Strassen auswuerfeln: eher geradeaus und auf groesseren Strassen, Lkw meiden enge Ecken
func _verlaengern(w: Wagen) -> void:
	if w.pi > 6:
		var ab := w.pi - 4; w.pfad = w.pfad.slice(ab); w.pi -= ab
	if w.fest:
		if w.kreis and w.pfad.size() - w.pi < 14 and w.has_meta("runde"): w.pfad.append_array(w.get_meta("runde"))
		return
	var sp := netz.spuren
	while w.pfad.size() - w.pi < 13:
		var t := w.pfad[-1]
		if t >= sp: w.pfad.append(netz.nach[t]); continue
		var best := -1; var bw := 0.0; var bzu := false; var gross := w.art in ["zugmaschine", "traktor", "bus"]; var vonk := str(netz.teile[t].k)
		for c in netz.nx[t]:
			var z := netz.nach[c]
			if not netz.gut[z]: continue
			var k := str(netz.teile[z].k); var g: float = {motorway = 1.0, motorway_link = .22, secondary = 1.0, tertiary = .7, residential = .34, living_street = .05, service = .12}.get(k, .1); var x := absf(netz.winkel[c])
			if k == "residential" and vonk in ["secondary", "tertiary"]: g = .26                      # von der Hauptstrasse biegt nur selten einer ins Wohngebiet ab
			if vonk == "motorway" and k == "motorway_link": g = .6
			if vonk == "motorway" and k == "motorway" and int(netz.teile[z].ns) > int(netz.teile[t].ns) and int(netz.teile[z].li) == 0: g *= .07      # Ausfaedelspur nur, wer abfahren will
			if vonk != "motorway" and k == "motorway_link": g = .5
			if w.art == "traktor" and k.begins_with("motorway"): g = .0001
			g *= 1.0 if x < 35.0 else (.55 if x < 120.0 else .04)
			if gross and x > 60.0: g *= .03 if k == "residential" or vonk == "residential" else .12
			if netz.teile[z].schmal: g *= .12
			if gross and nz.eng_kurvig(z): g *= .02
			if gross and w.art != "traktor" and x > 25.0 and not nz.bus_passt(netz, c): g *= .01         # hier kaeme er nicht um die Hausecke
			var zu := gross and vonk != "motorway" and (x > 12.0 and not nz.lang_frei(netz, c, w.art) or not k.begins_with("motorway") and not nz.lang_frei(netz, z, w.art)); if zu: g *= .0001      # Hausecke, Schilderrohr oder Zaun im Weg: hier biegt nie ein langer Wagen ab
			if gross and float(netz.teile[z].w) < 6.4 and not k.begins_with("motorway"): g *= .02      # Lkw bleiben auf breiten Strassen
			if netz.teile[t].j and netz.teile[z].j: g *= 1.1 if w.runde < 5 else .02                       # nicht ewig im Kreis fahren
			g *= .25 + _rng.randf()
			if g > bw: bw = g; best = c; bzu = zu
		if best < 0: break
		if bzu: w.klemmt = true                                                                    # kein anderer Weg: So ein Wagen wird gar nicht erst gesetzt und verschwindet, bevor er dort ist (_regeln, _setzen)
		w.pfad.append(best); w.runde = w.runde + 1 if netz.teile[netz.nach[best]].j else 0

# ================================================================ Hauptschleife
func _process(dt: float) -> void:
	if netz == null or not netz.ok or not bilder: return
	var cam := get_viewport().get_camera_3d()
	if cam: kamera = cam.global_position; blick = -cam.global_basis.z
	_zeichnen(minf(dt, .1)); _toene(dt)

func _physics_process(dt: float) -> void:
	if netz == null or not netz.ok: return
	_dtp = dt; schritt(dt); _koerper(dt)

## Ein Rechenschritt. Es rechnen immer nur die Wagen, die gerade faellig sind; so verteilt sich die Arbeit gleichmaessig.
func schritt(dt: float) -> void:
	_t += dt; _spieler_lesen(dt)
	var i := wagen.size() - 1
	while i >= 0:
		if i < wagen.size(): var w := wagen[i]; if w.faellig <= _t: _wagen_schritt(w, _t - w.uhr)
		i -= 1
	_loes_t -= dt
	if _loes_t <= 0.0: _loes_t = 1.0; _verklemmt()
	_nach_t -= dt
	if kamera.distance_squared_to(_kam) > 40000.0: _erst = true                                    # Spieler versetzt: gleich neu fuellen
	_kam = kamera
	if _nach_t <= 0.0 or _erst: _nach_t = .12; _nachschub()

func _wagen_schritt(w: Wagen, dt: float) -> void:
	w.uhr = _t; w.mab = 999.0; for r in raeder: w.mab = minf(w.mab, Vector2(w.p.x, w.p.z).distance_to(r.q))
	w.sperre = maxf(0.0, w.sperre - dt); w.schock = maxf(0.0, w.schock - dt); w.alarm = maxf(0.0, w.alarm - dt); w.vorgel = maxf(0.0, w.vorgel - dt); w.ausw_t = maxf(0.0, w.ausw_t - dt)
	_denken(w, dt)
	var ruhig := w.mab > 30.0 and w.a > -3.0 and w.a_ist > -3.2                                   # sanft in die Bremse und wieder heraus, solange nichts eilig ist; vor dem Moped und in der Not sofort
	w.a_ist += (w.a - w.a_ist) * (1.0 - exp(-dt * ((4.5 if ruhig else 14.0) if w.a < w.a_ist else (2.6 if ruhig else 6.0)))); var v1 := w.v + w.a_ist * dt
	if v1 <= 0.0 or v1 < .04 and w.a <= 0.0: w.s += minf(w.v * dt, w.v * w.v / maxf(-2.0 * w.a_ist, 1.0)); w.v = 0.0
	else:
		var ds := (w.v + v1) * .5 * dt; w.v = v1
		if w.mab < 14.0:
			var m := _vor_blech(w)
			if ds > m: ds = maxf(0.0, m); w.v = 0.0; w.a_ist = 0.0; if w.sperre <= 0.0: w.sperre = 2.0; statistik.beruehrt += 1      # Stossstange am Moped: stehen bleiben, nie schieben
		w.s += ds
	if w.rueck > 0.0:                                                                             # ein Stueck zuruecksetzen, um am Stehenden vorbeizukommen
		var zr := minf(w.rueck, 1.1 * dt); w.rueck -= zr
		if w.v < .1 and w.s - w.hinten > 5.0 and _hinten_leer(w): w.s -= zr
		else: w.rueck = 0.0
	var l := netz.l[w.teil()]
	while w.s >= l:
		if w.pi + 1 >= w.pfad.size(): weg(w); return
		w.s -= l; auf[w.teil()].erase(w); w.pi += 1; auf[w.teil()].append(w); l = netz.l[w.teil()]
		_verlaengern(w)
		_melden(w)
		if w.frei == w.teil() or w.frei2 == w.teil(): w.frei = w.frei2 if w.frei2 != w.teil() else -1; w.frei2 = -1
	var sanft := w.mab > 28.0 and not w.ueber and w.ausw_t <= 0.0 and w.v > 4.0                    # niemand in der Naehe: ruhig hinueberziehen statt zucken
	var qz := signf(w.ausw - w.vers) * minf(4.4, w.v * .55) if w.ausw_t > 0.0 else clampf((w.vers_z - w.vers) * (1.5 if sanft else 2.6), -2.6, 2.6)      # Seitentempo: hoechstens so schraeg, wie die Raeder einschlagen
	var qm := w.v * (.55 if w.ueber or w.ausw_t > 0.0 else .20); w.quer_v = move_toward(w.quer_v, clampf(qz, -qm, qm), dt * (30.0 if w.ausw_t > 0.0 else (2.2 if sanft else 7.0))); w.quer_v = clampf(w.quer_v, -qm, qm)
	var qe := w.ausw if w.ausw_t > 0.0 else w.vers_z; if w.mab < 9.0 and w.quer_v != 0.0 and _seite_zu(w): w.quer_v = 0.0; qe = w.vers
	var qd := w.quer_v * dt; w.vers = qe if absf(qe - w.vers) < absf(qd) and signf(qd) == signf(qe - w.vers) else w.vers + qd
	w.stand = w.stand + dt if w.v < .3 and w.halt_t <= 0.0 else 0.0
	_stellen(w, dt); var z := Vector2i(floori(w.p.x / ZELLE), floori(w.p.z / ZELLE))
	if z != w.zelle:
		if _raster.has(w.zelle): _raster[w.zelle].erase(w)
		w.zelle = z; if not _raster.has(z): _raster[z] = []
		_raster[z].append(w)
	var ab := minf(w.ab, w.mab); w.merken(_t, _dtp, .05 if w.mab < 60.0 else (.07 if ab < 100.0 else (.10 if ab < 170.0 else (.17 if ab < 280.0 else .30)))); w.faellig = _t + w.takt - _dtp * .3

## Wagen in der Naehe (etwa 50 m), aus dem Raster, ein paarmal je Sekunde aufgefrischt
func _nachbarn(w: Wagen) -> Array[Wagen]:
	if _t < w.nahe_t: return w.nahe
	w.nahe_t = _t + (.4 if w.ab < 150.0 else .8); w.nahe.clear()
	for z in range(w.zelle.y - 1, w.zelle.y + 2): for x in range(w.zelle.x - 1, w.zelle.x + 2):
		var l: Variant = _raster.get(Vector2i(x, z))
		if l != null: for o: Wagen in l: if o != w and o.p.distance_squared_to(w.p) < 4225.0: w.nahe.append(o)
	return w.nahe

# ================================================================ Fahrer-Kopf
func _idm(w: Wagen, vz: float, luft: float, vl: float, zeit := 1.25, rest := 2.0) -> float:
	var frei := 1.0 - pow(w.v / maxf(vz, .3), 4.0) if w.v <= vz else -minf(1.0, (w.v - vz) * .55) * 1.4
	if luft > 400.0: return w.zug * frei
	var s_ := rest + maxf(0.0, w.v * zeit + w.v * (w.v - vl) / (2.0 * sqrt(w.zug * 2.2))); var g := maxf(luft, .15)
	return clampf(minf(w.zug * frei, w.zug * (frei if frei < 0.0 else 1.0) - w.zug * (s_ / g) * (s_ / g)), -8.5, w.zug)
func _halten(w: Wagen, d: float) -> float:
	if d < .25: return -4.0 if w.v > .05 else -1.0
	return minf(w.zug, _idm(w, 60.0, d + 1.35, 0.0)) if w.v * w.v / (2.0 * d) < 3.0 else -clampf(w.v * w.v / (2.0 * d) + .4, 0.0, 9.0)

func _denken(w: Wagen, dt: float) -> void:
	var sp := netz.spuren; var n := w.pfad.size(); var cur := w.teil(); var st := w.stil * (1.0 - .16 * naesse); var vz := minf(netz.tempo(cur, w.s) * st, w.vmax)
	var look := w.v * w.v * .28 + w.v * 1.4 + 14.0
	# --- Tempo voraus (Kurven, Limits)
	var d := netz.l[cur] - w.s; var i := w.pi + 1
	while i < n and d < look:
		var vn := netz.tempo(w.pfad[i], 0.0) * st; vz = minf(vz, sqrt(vn * vn + 3.2 * d)); d += netz.l[w.pfad[i]]; i += 1
	if i >= n and d < look and w.fest and not w.kreis: vz = minf(vz, sqrt(3.0 * maxf(0.0, d - w.bug)))
	# --- Vordermann (auch das Heck von Wagen, die an einer Gabelung in die andere Richtung abbiegen)
	var luft := 999.0; var vl := 0.0; var vorn := -1; d = -w.s; i = w.pi; w.grund = -1; w.grund_art = 0
	while i < n and d < look + 20.0:
		var t := w.pfad[i]
		for o: Wagen in auf[t]:
			if o == w or i == w.pi and (o.s < w.s or o.s == w.s and o.nr < w.nr): continue
			var g := d + o.s - o.hinten - w.bug
			if g < luft: luft = g; vl = o.v; vorn = o.nr
		if t >= sp:
			var gb := nz.gabel[t]
			for k in range(0, gb.size(), 2):
				var c := int(gb[k]); var frei_ab := gb[k + 1]
				if i == w.pi and w.s - w.hinten > frei_ab: continue
				for o: Wagen in auf[c]:
					if o == w or o.s - o.hinten > frei_ab or i == w.pi and (o.s < w.s or o.s == w.s and o.nr < w.nr): continue
					var g := d + o.s - o.hinten - w.bug
					if g < luft: luft = g; vl = o.v; vorn = o.nr
				for o: Wagen in auf[netz.nach[c]]:
					if o == w or o.pi < 1 or o.pfad[o.pi - 1] != c or netz.l[c] + o.s - o.hinten > frei_ab: continue
					var g := d + netz.l[c] + o.s - o.hinten - w.bug
					if g < luft: luft = g; vl = o.v; vorn = o.nr
		if luft < 900.0: break
		d += netz.l[t]; i += 1
	# Zusammenlauf auf dieselbe Spur: wer naeher am Ziel ist, faehrt voraus
	i = w.pi if cur >= sp else w.pi + 1
	if i < n and (cur >= sp or w.frei == w.pfad[i]):
		var c := w.pfad[i]; var bis_ := netz.l[c] - w.s if cur >= sp else netz.l[cur] - w.s + netz.l[c]
		for f: PackedFloat32Array in netz.kf[c]:
			var o2 := int(f[0])
			if netz.nach[o2] != netz.nach[c] or _im_zip(c, o2): continue
			for o: Wagen in auf[o2]:
				var dx := netz.l[o2] - o.s
				if dx > bis_ or dx == bis_ and o.nr < w.nr: continue
				var g := bis_ - dx - o.hinten - w.bug
				if g < luft: luft = maxf(g, .3); vl = o.v; vorn = o.nr
	var acc := _idm(w, vz, luft, vl, 1.25, 4.3 if luft < 14.0 and w.v < 6.0 and nz.scharf(cur, w.s, w.bug + 9.0) else 2.0)      # in der Haarnadel stehen die Ecken naeher beisammen
	if luft < 7.0 and vl < .6: w.grund = vorn; w.grund_art = 1
	# --- Engstelle: nur einer passt durch, wer zuerst da ist
	d = -w.s; i = w.pi
	while i < n and d < look:
		for z: PackedFloat32Array in nz.zone[w.pfad[i]]:
			if z[5] > 0.0 and _lange.is_empty(): continue
			var da := d + z[0] - w.bug - 1.5
			if da < -1.0 or da > look: continue
			var tw := da / maxf(w.v, 1.5)
			for o: Wagen in auf[int(z[2])]:
				if o.s - o.hinten > z[4] or z[5] > 0.0 and w.bug + w.hinten < 9.0 and o.bug + o.hinten < 9.0: continue      # enge Kurve: nur Bus und Sattelzug brauchen beide Spuren
				var hin := z[3] - o.s - o.bug - 1.5; var to := hin / maxf(o.v, 1.5)
				if hin > -1.0 and (to > tw + .4 or to > tw - .4 and w.nr < o.nr or w.vorgel > 0.0 and o.v < .3): continue
				acc = minf(acc, _halten(w, maxf(0.0, da)))
				if w.v < .6 and da < 3.0: w.grund = o.nr; w.grund_art = 4
		d += netz.l[w.pfad[i]]; i += 1
	# --- Einfaedeln: wer naeher an der Engstelle ist, faehrt zuerst; der andere laesst eine Luecke
	d = netz.l[cur] - w.s; i = w.pi
	while _ist_bahn[cur] and i < n and d < 190.0:
		var c := w.pfad[i]
		if c >= sp and not (_zip[c] as PackedInt32Array).is_empty():
			var zz: PackedInt32Array = _zip[c]
			for j in range(0, zz.size(), 3):
				var o2 := zz[j]; var mein := d - netz.l[c] + zz[j + 1]
				for li: Array in [auf[o2], kommt[o2]]: for x: Wagen in li:
					if x == w: continue
					var dx := netz.l[o2] - x.s if x.teil() == o2 else _bis(x, o2) + netz.l[o2]; var sein := dx - netz.l[o2] + zz[j + 2]
					var tw := mein / maxf(w.v, 4.0); var tx := sein / maxf(x.v, 4.0)
					if tx > tw + .15 or absf(tx - tw) <= .15 and (dx > d or dx == d and x.nr < w.nr): continue
					var g := d - dx - x.hinten - w.bug
					if dx < -x.hinten: continue
					acc = minf(acc, _idm(w, vz, g, x.v)) if g > 3.0 else minf(acc, _halten(w, maxf(.3, mein - w.bug - 2.0)) if mein > w.bug + 3.0 else clampf((x.v - w.v) * .5 - 2.5, -6.0, -1.5))
			break
		i += 1
		if i < n: d += netz.l[w.pfad[i]]
	# --- Kreuzungen und Ampeln
	if (w.frei != -1 or w.frei2 != -1) and cur < sp and w.v < .1 and w.stand > 2.0: w.frei = -1; w.frei2 = -1      # zugesagt, aber steckt fest: die Zusage zuruecknehmen, sonst warten alle aufeinander
	d = netz.l[cur] - w.s - w.bug; i = w.pi; var steht_vor := false
	while i < n - 1 and d < look + 4.0:
		var t := w.pfad[i]
		if t < sp:
			if _amp_i[t] >= 0 and props:
				var da := d - netz.l[t] + _amp_s[t]
				if da > -1.5 and da < look:
					var z := int(props.signal_state(_amp_i[t]))
					if z == ROT or z == ROTGELB or (z == GELB and da > w.v * w.v / 7.0): acc = minf(acc, _halten(w, da - .3)); steht_vor = da < 3.0
			var c := w.pfad[i + 1]
			if _gibt[c] and (w.frei != c and w.frei2 != c): acc = minf(acc, _idm(w, sqrt(16.0 + 3.4 * maxf(0.0, d)), 999.0, 0.0))
			if (w.frei != c and w.frei2 != c) and not (netz.kf[c] as Array).is_empty() and d > -1.5:
				var dh := d - netz.zurueck[c]; var bi: Array = _bitte.get(c, [])
				if not bi.is_empty() and i == w.pi and bi[1] > _t and int(bi[0]) != w.nr and (w.laesst == int(bi[0]) or w.v < 15.0 and dh > w.v * w.v / 3.6 + .5) and dh > -.5: w.laesst = int(bi[0]); acc = minf(acc, _halten(w, dh - .4)); break      # jemand wartet schon ewig: vorlassen
				if _darf(w, c, d):
					if dh < maxf(2.0, w.v * w.v / 5.0):
						if i == w.pi or w.frei == -1:
							w.frei = c
							if i + 3 < n and netz.l[w.pfad[i + 2]] < w.bug + w.hinten + 3.0 and not (netz.kf[w.pfad[i + 3]] as Array).is_empty(): w.frei2 = w.pfad[i + 3]      # kurzes Zwischenstueck: gleich beide zusagen, sonst stehen sich zwei mitten in der Kreuzung gegenueber
						else: w.frei2 = c
						w.laesst = -1
						if _t < w.bitte_t + 12.0: for k in _bitte.keys(): if int(_bitte[k][0]) == w.nr: _bitte.erase(k)
				else: acc = minf(acc, _halten(w, dh - .4)); steht_vor = steht_vor or dh < 3.5; break
		i += 1; d += netz.l[w.pfad[i]]
	# --- Blech an Blech: steht an der Kreuzung jemand quer in meiner Bahn? Grosse Fahrzeuge brauchen im Gegenverkehr Platz.
	w.weich = 0.0
	if w.ab < 330.0: acc = minf(acc, _quer(w, cur >= sp or netz.l[cur] - w.s - w.bug < 9.0 or w.s < 14.0 or nz.scharf(cur, w.s, w.bug + 10.0)))
	if w.weich == 0.0 and _t < w.weich_t: w.weich = w.weich_a                                 # nicht gleich wieder zurueck: An der Grenze schaltete das sonst zehnmal in der Sekunde um, und der Wagen wackelte
	if w.bug + w.heck > 8.0 or w.anh:                                                         # lange Fahrzeuge holen beim Abbiegen aus
		var c := cur if cur >= sp else (w.pfad[w.pi + 1] if w.pi + 1 < n and netz.l[cur] - w.s < 12.0 else (w.pfad[w.pi - 1] if w.pi > 0 and w.s < 3.0 else -1))
		if c >= sp and netz.winkel[c] < 0.0 and (cur == c and w.s > netz.l[c] * .5 or cur == netz.nach[c]): c = -1      # nach dem Linksbogen nicht mehr nach rechts druecken: da schwenkt die Nase schon hin
		if c >= sp and absf(netz.winkel[c]) > 50.0 and w.weich == 0.0 and not nz.nachbar(netz, netz.von[c]) and not nz.nachbar(netz, netz.nach[c]): w.weich = -signf(netz.winkel[c]) * clampf(absf(netz.winkel[c]) / 85.0, .5, 1.1)
		if w.ab < 400.0: w.weich = _wand_klemme(w, w.weich)
	# --- Haltestelle
	if not w.halte.is_empty(): acc = minf(acc, _haltestelle(w, look, dt))
	# --- Kommt mir ein Ueberholer auf meiner Spur entgegen? Bremsen und Platz machen
	if cur < sp:
		var ge := nz.gegen(netz, cur)
		if ge >= 0: for o: Wagen in auf[ge]:
			if not o.ueber or o.vers > -.9: continue
			var ab := netz.l[cur] - w.s - o.s - w.bug - o.bug
			if ab > -4.0 and ab < 20.0 + (w.v + o.v) * 3.2: w.weich = maxf(w.weich, .7); acc = minf(acc, _halten(w, maxf(.5, (ab - 6.0) * w.v / maxf(w.v + o.v, 1.0))))
	# --- Mopeds, Streife, Fussgaenger
	acc = minf(acc, _im_weg(w, dt, look))
	if w.schock > 0.0 or w.sperre > 0.0: acc = minf(acc, -6.5)
	w.a = acc; w.wunsch = vz
	if w.v < .4 and steht_vor: w.warte += dt
	elif w.v > 1.5: w.warte = 0.0
	if w.v < .2 and w.warte <= 0.0: w.block += dt
	elif w.v > 1.0: w.block = 0.0
	if w.grund_art == 3 and w.warte > 9.0 + float(w.nr % 5): _umplanen(w)
	# --- Lichter
	var b := 256
	if nacht: b |= Kat.LICHT
	if acc < -1.15 or w.v < .3: w.br_t = .9                                                        # wer nur vom Gas geht, zeigt kein Bremslicht; einmal an, bleibt es an, bis er wirklich wieder rollt
	elif acc > -.45: w.br_t = maxf(0.0, w.br_t - dt)
	if w.br_t > 0.0: b |= Kat.BREMSE
	if w.rueck > 0.0: b |= Kat.RUECK
	if w.schock > 0.0 or w.alarm > 0.0: b |= Kat.BLINK_L | Kat.BLINK_R
	elif w.halt_t > 0.0: b |= Kat.BLINK_R
	else:
		var c := w.teil() if cur >= sp else (w.pfad[w.pi + 1] if w.pi + 1 < n and netz.l[cur] - w.s < 16.0 + w.v * 2.4 else -1)
		if c >= sp and absf(netz.winkel[c]) <= 38.0 and w.pi + 3 < n:                              # hier geradeaus, aber kurz dahinter biegt er ab: jetzt schon blinken
			var j := w.pi + (1 if cur >= sp else 2); var c2 := w.pfad[j + 1] if j + 1 < n and w.pfad[j] < sp else -1
			if c2 >= sp and absf(netz.winkel[c2]) > 38.0 and netz.l[w.pfad[j]] < 25.0 and netz.l[cur] - w.s + netz.l[w.pfad[j]] + (netz.l[c] if cur < sp else 0.0) < 16.0 + w.v * 2.4: c = c2
		if c >= sp:
			var x := netz.winkel[c]; var raus: bool = netz.teile[netz.von[c]].j and not netz.teile[netz.nach[c]].j
			if raus or x > 38.0 and not netz.teile[netz.nach[c]].j: b |= Kat.BLINK_R
			elif x < -38.0: b |= Kat.BLINK_L
			elif netz.art(c) == "motorway" and int(netz.teile[netz.nach[c]].li) != int(netz.teile[netz.von[c]].li): b |= Kat.BLINK_L if int(netz.teile[netz.nach[c]].li) > int(netz.teile[netz.von[c]].li) else Kat.BLINK_R
		if w.ueber: b |= Kat.BLINK_L
	w.bits = b

## Tastet den eigenen Weg bis zum Bremspunkt ab und haelt vor fremdem Blech, das hineinragt
func _quer(w: Wagen, kreuzung: bool) -> float:
	var p2 := Vector2(w.p.x, w.p.z); var acc := 99.0; var re := Vector2(-w.h.y, w.h.x); var weit := w.v * w.v / 7.0 + 2.0; var bahn := PackedVector2Array(); var r := w.breit * .5 + (.35 if w.bug + w.heck > 8.0 else 0.0)
	var kreis := minf(45.0, weit + w.bug + 20.0); kreis *= kreis
	for o in _nachbarn(w):
		if o.p.distance_squared_to(w.p) > (kreis if o.hinten < 6.0 else 2025.0) or o.tot or absf(o.p.y - w.p.y) > 3.5: continue
		var q := Vector2(o.p.x, o.p.z) - p2; var vor := q.dot(w.h)
		if vor < -4.0: continue
		if o.breit + w.breit > 4.1 and o.h.dot(w.h) < (-.5 if w.breit < 2.2 else -.15) and absf(q.dot(re)) < (7.0 if w.breit < 2.2 else 12.0): w.weich = .55 if w.breit < 2.2 else .35; w.weich_a = w.weich; w.weich_t = _t + 1.6
		if not kreuzung or o.grund == w.nr and o.v < .3 and (w.nr < o.nr and w.stand > 3.0 or w.vorgel > 0.0): continue
		if bahn.is_empty(): var u := w.bug + .3; while u < w.bug + weit + 1.0: var a := _auf(w, u); bahn.append(Vector2(a.x, a.z)); u += 1.0
		for teil in (2 if o.anh else 1):
			var m := p2 + q; var h := o.h; var bu := o.bug; var he := o.heck; var br := o.breit * .5
			if teil == 1: h = o.anh.h; m = m - o.h * o.anh.vorn; bu = float(o.anh.info.bug); he = float(o.anh.info.heck); br = o.anh.breit * .5
			if o.hinten > 6.0 and o.teil() >= netz.spuren: br += .3
			var rh := Vector2(-h.y, h.x)
			var kr := h.dot(w.h)
			for k in bahn.size():
				var e := bahn[k] - m
				if absf(e.dot(rh)) > br + r - .05: continue
				var x := e.dot(h); var tw := k / maxf(w.v, 1.5)
				if x < -he - .25: continue
				if x > bu + .25:                                                                    # noch nicht da: wer erreicht den Schnittpunkt zuerst?
					if o.v < 1.0 or kr < -.82 or o.teil() < netz.spuren or teil == 1: continue
					var to := (x - bu) / o.v
					if to > 2.6 or tw + (w.bug + w.hinten) / maxf(w.v, 2.5) + .3 < to or tw < to - .15 or tw < to + .15 and w.nr < o.nr: continue
				if o.v > 1.5 and kr < .6 and (x + he) / o.v + .35 < tw: break                       # bis ich da bin, ist er durch
				var b := _halten(w, maxf(0.0, k - .4)) if o.v < 1.0 or kr < .5 else _idm(w, 60.0, k + .2, o.v * kr); if b < acc: acc = b; if w.v < .5: w.grund = o.nr; w.grund_art = 2
				break
	return acc

## Seitlicher Versatz fuer lange Wagen: nur so weit, wie die Hauswaende es zulassen, und weg von der Wand, wenn sie zu nahe kommt (vorn, hinten und unter dem Wagen gemessen)
func _wand_klemme(w: Wagen, z: float) -> float:
	if _t > w.kl_t: w.kl_t = _t + .18; w.kl = _wand_luft(w)
	var rl := w.kl.x; var li := w.kl.y; return (rl - li) * .5 if rl + li < 0.0 else clampf(z, -li, rl)
var _wand_merk := {}
func _wand_am(t: int, k: int) -> Vector2:          ## Luft zur Wand rechts und links an einem Spurpunkt, einmal gemessen und gemerkt
	var s := t * 8192 + k
	if not _wand_merk.has(s):
		var p := netz.flach(t, k); var ri := netz.richtung(t, k / netz._st[t]); var rq := Vector2(-ri.y, ri.x); _wand_merk[s] = nz.wand_beide(p, rq)
	return _wand_merk[s]
func _wand_luft(w: Wagen) -> Vector2:
	var re := Vector2(-w.h.y, w.h.x); var m := Vector2(w.p.x, w.p.z) - re * w.vers; var li := 9.0; var rl := 9.0
	for u: float in [-w.heck, -w.heck * .5, 0.0, w.bug * .5, w.bug]:
		var p := m + w.h * u
		if nz.haus_nah(p): var wb := nz.wand_beide(p, re); rl = minf(rl, wb.x); li = minf(li, wb.y)
	if w.anh:                                                                                    # solange der Auflieger noch an der Wand entlang laeuft, bleibt auch die Zugmaschine drueben
		var ra := Vector2(-w.anh.h.y, w.anh.h.x)
		for u: float in [-2.5, 0.0, 3.0, 6.0]:
			var p := w.anh.q + w.anh.h * u
			if nz.haus_nah(p): var wb := nz.wand_beide(p, ra); rl = minf(rl, wb.x + w.vers); li = minf(li, wb.y - w.vers)
	var i := w.pi; var d := -w.s                                                                 # und voraus auf dem Weg, damit er rechtzeitig hinueberzieht
	for u: float in [2.5, 5.0, 7.5, 10.0, 12.5, 15.0]:
		while i < w.pfad.size() - 1 and u - d > netz.l[w.pfad[i]]: d += netz.l[w.pfad[i]]; i += 1
		var t := w.pfad[i]; var wa := _wand_am(t, clampi(int((u - d) * netz._st[t]), 0, netz._n[t] - 1)); rl = minf(rl, wa.x + .1); li = minf(li, wa.y + .1)
	return Vector2(rl - w.breit * .5 - .3, li - w.breit * .5 - .3)

func _im_zip(c: int, o: int) -> bool:
	var z: PackedInt32Array = _zip[c]
	for j in range(0, z.size(), 3): if z[j] == o: return true
	return false

func _bis(x: Wagen, c: int) -> float:
	var d := netz.l[x.teil()] - x.s
	for i in range(x.pi + 1, x.pfad.size()):
		if x.pfad[i] == c: return d
		d += netz.l[x.pfad[i]]
	return 9999.0

## Darf w jetzt ueber die Verbindung c? d = Weg der Stossstange bis zum Kreuzungsrand
func _darf(w: Wagen, c: int, d: float, tief := 0) -> bool:
	var geduld := w.warte > 7.0 + float(w.nr % 5); var ziel := netz.nach[c]; var ring := nz.ring_von[c] >= 0; var lang := w.bug + w.hinten
	# Nur hinein, wenn der ganze Wagen dahinter auch wieder herauspasst. In den Kreisel nur, wenn die eigene Ausfahrt frei ist.
	if d < 16.0 and not ring:
		var k := w.pfad.find(c, w.pi)
		if nz.ring_ein[c] >= 0:
			if not _kreis_frei(w, k): return false
		elif not _raum(w, k, lang + 1.0): return false
	# Bus und Sattelzug brauchen beim Abbiegen die ganze Breite: nie zusammen mit jemandem, der aus der Gegenrichtung um dieselbe Ecke kommt
	if lang > 9.0:
		for ge in nz.gegenueber(netz, c, true):
			for x: Wagen in auf[ge]: if x != w and not (x.v < .3 and w.vorgel > 0.0): return _nein(w, x)
			for x: Wagen in kommt[ge]: if x != w and (x.frei == ge or x.frei2 == ge) and (x.v > .5 or w.nr > x.nr): return _nein(w, x)
			for x: Wagen in auf[netz.nach[ge]]: if x != w and x.s - x.hinten < 1.0 and (x.v > .3 or w.vorgel <= 0.0): return _nein(w, x)
		var gz := nz.gegen(netz, ziel) if absf(netz.winkel[c]) > 40.0 else -1                      # zwei Lange kommen direkt hinter der Ecke nicht aneinander vorbei
		if gz >= 0: for x: Wagen in auf[gz]: if x.bug + x.hinten > 9.0 and x.s + x.bug > netz.l[gz] - 28.0 - x.v * 4.0 and not (x.v < .3 and w.vorgel > 0.0): return _nein(w, x)
	var langer := false
	for x in _lange: if x != w and x.p.distance_squared_to(w.p) < 4900.0: langer = true; break
	if langer:
		for ge in nz.gegenueber(netz, c, false):
			for l: Array in [auf[ge], kommt[ge], auf[netz.nach[ge]]]:
				for x: Wagen in l: if x != w and x.bug + x.hinten > 9.0 and not (x.v < .3 and w.vorgel > 0.0) and (l == auf[ge] or l == kommt[ge] and (x.frei == ge or x.frei2 == ge) or l == auf[netz.nach[ge]] and x.s < x.hinten + 1.0): return _nein(w, x)
	# Engstelle gleich hinter der Kreuzung: vorher warten, nicht mittendrin
	for z: PackedFloat32Array in nz.zone[ziel]:
		if z[0] < lang + 3.0:
			for o: Wagen in auf[int(z[2])]:
				if z[5] > 0.0 and lang < 9.0 and o.bug + o.hinten < 9.0: continue
				if o.s - o.hinten < z[4] and o.s + o.bug > z[3] - 2.0 - o.v * 2.5 and not (w.vorgel > 0.0 and o.v < .3): return _nein(w, o)
	# kurzes Stueck zwischen zwei Kreuzungen: nur losfahren, wenn auch die naechste frei ist
	if tief < 2 and not ring and nz.ring_ein[c] < 0 and netz.l[ziel] < lang + 3.0:
		var k := w.pfad.find(c, w.pi)
		if k >= 0 and k + 2 < w.pfad.size() and not (netz.kf[w.pfad[k + 2]] as Array).is_empty() and not _darf(w, w.pfad[k + 2], d + netz.l[c] + netz.l[ziel], tief + 1): return false
	var vm := maxf(minf(netz.tempo(c, netz.l[c] * .5) * w.stil, w.vmax), 2.5); var zieh := w.zug * .75; var gast := false; var p2 := Vector2(w.p.x, w.p.z)
	for g: Dictionary in _gaeste: if (g.p as Vector2).distance_squared_to(p2) < 22500.0: gast = true; break
	for f: PackedFloat32Array in netz.kf[c]:
		var o := int(f[0])
		if not gast and not langer and (auf[o] as Array).is_empty() and (kommt[o] as Array).is_empty() and (auf[netz.nach[o]] as Array).is_empty() or f[5] >= 0.0 and _im_zip(c, o): continue
		var ich: float = maxf(d + f[2] + lang, .1); var t1 := maxf(0.0, vm - w.v) / zieh; var w1 := (w.v + vm) * .5 * t1; var tb := t1 + (ich - w1) / vm if w1 < ich else (-w.v + sqrt(w.v * w.v + 2.0 * zieh * ich)) / zieh; var hin_ := maxf(0.0, d + f[1]); var ta := hin_ / w.v if w.v >= vm else (sqrt(w.v * w.v + 2.0 * zieh * hin_) - w.v) / zieh
		for x: Wagen in auf[o]:
			if x == w or x.s - x.hinten > f[4] + .6: continue
			var davor: bool = x.s + x.bug < f[3] - .5                                             # steht noch vor der gemeinsamen Flaeche
			if w.vorgel > 0.0 and x.v < .1 and w.stand > 10.0: continue                            # verkeilt: vorbeitasten, wenn Blech an Blech Platz ist (_quer bremst sonst)
			if davor and (f[5] == 2.0 and x.v < .6 or x.schock > 0.0 or w.vorgel > 0.0 and x.v < .3): continue
			if (x.frei != o and x.frei2 != o) and f[5] != 1.0 and davor and (f[3] - x.s - x.bug) / maxf(x.v, .5) > tb: continue
			if x.v > 2.5 and x.a > -1.0 and ta > (f[4] + x.hinten - x.s) / x.v + 1.0: continue        # bis ich da bin, ist er durch
			return _nein(w, x)
		for x: Wagen in auf[netz.nach[o]]:                                                        # Heck haengt noch in der Kreuzung
			if x == w or x.pi < 1 or x.pfad[x.pi - 1] != o or netz.nach[o] == ziel: continue
			var rest := f[4] + x.hinten - x.s - netz.l[o]
			if rest > -.6 and (x.v < 2.5 or ta < rest / x.v + .8): return _nein(w, x)
		if langer: for x in _lange:                                                               # Sattelzug oder Bus: das Ende kann noch zwei Kreuzungen weiter hinten sein
			if x == w or absf(x.p.x - w.p.x) + absf(x.p.z - w.p.z) > 60.0: continue
			var hin := x.s; var j := x.pi - 1
			while j >= 0 and hin < x.hinten + 1.0:
				hin += netz.l[x.pfad[j]]
				if x.pfad[j] == o and j < x.pi - 2 and f[4] + x.hinten - hin > -.6: return _nein(w, x)
				j -= 1
		for x: Wagen in kommt[o]:                                                                 # hat sich schon entschieden und kann nicht mehr halten
			if x == w or (x.frei != o and x.frei2 != o) or (w.frei == c or w.frei2 == c): continue
			var hin := _bis(x, o); var tx := (hin + f[3] - x.bug) / maxf(x.v + 1.5, 2.5); var tr := (hin + f[4] + x.hinten) / maxf((x.v + minf(x.v, netz.tempo(o, netz.l[o] * .5))) * .5, 2.0)
			if tb + .7 < tx or ta > tr + (1.8 if netz.nach[o] == ziel else .9): continue
			if w.vorgel > 0.0 and x.v < .1: x.frei = -1; x.frei2 = -1; continue
			return _nein(w, x)
		if f[5] == 1.0:
			var eng := .72 if geduld else 1.0; var dahin := .32 if netz.nach[o] == ziel else 0.0
			for x: Wagen in kommt[o]:
				if x == w or x.schock > 0.0 or x.laesst == w.nr and x.v < 6.0: continue
				if x.v < .5 and (x.warte > .3 or geduld): continue                                 # der wartet selbst
				var weg_ := _bis(x, o) + f[3] - x.bug; var vx := maxf(x.v, 2.0) if x.a <= .2 else maxf(x.v, 2.0) * .5 + minf(x.wunsch, x.v + 5.0) * .5; var tx := weg_ / vx; var tr := (weg_ + f[4] - f[3] + x.bug + x.hinten) / minf(vx, maxf((x.v + netz.tempo(o, netz.l[o] * .5)) * .5, 2.0))
				if tx < (tb + 1.1 + dahin * maxf(0.0, x.v - 5.0)) * eng and tr > ta - (1.4 if netz.nach[o] == ziel else .6):         # in dieselbe Strasse: nicht knapp hinter ihm, er koennte bremsen
					if w.warte > 2.0 and w.warte > 10.0 - 2.6 * _hinter_mir(w): _bitten(w, c)
					return _nein(w, x)
			if gast: for g: Dictionary in _gaeste:
				if float(g.tempo) < 1.2 or not (g.wege as Dictionary).has(o): continue
				if (float(g.wege[o]) + f[3]) / float(g.tempo) < tb + 1.6: w.grund = -2; w.grund_art = 2; return false
		else:                                                                                      # er muesste warten, kommt aber ungebremst oder ist schon drauf: lieber stehen bleiben
			if gast: for g: Dictionary in _gaeste:
				if float(g.tempo) < 3.0 or g.sonder or not (g.wege as Dictionary).has(o): continue
				var weit_ := float(g.wege[o]) + f[3]
				if weit_ < 3.0 + float(g.tempo) * float(g.tempo) / 11.0 and weit_ / float(g.tempo) < tb + .5: w.grund = -2; w.grund_art = 2; return false
	# Blaulicht hat immer Vorfahrt
	if gast: for g: Dictionary in _gaeste:
		if not g.sonder or float(g.tempo) < 3.0 or int(g.spur) == netz.von[c]: continue
		var q := netz.flach(c, netz._n[c] / 2) - (g.p as Vector2); var ab := q.length()
		if ab < 12.0 + float(g.tempo) * 3.0 and q.dot(g.h) > ab * .6: w.grund = -2; w.grund_art = 2; return false
	return true
func _nein(w: Wagen, x: Wagen) -> bool: w.grund = x.nr; w.grund_art = 2; return false

## Passt der Wagen (lang Meter) hinter die Verbindung an Stelle k seines Weges? Wer schon unterwegs dorthin ist, zaehlt mit.
func _raum(w: Wagen, k: int, lang: float) -> bool:
	if k < 0 or k + 1 >= w.pfad.size(): return true
	var belegt := 0.0
	for c in nz.hin[w.pfad[k + 1]]:
		for o: Wagen in auf[c]: if o != w: belegt += o.bug + o.hinten + 1.5
		for o: Wagen in kommt[c]: if o != w and (o.frei == c or o.frei2 == c): belegt += o.bug + o.hinten + 1.5
	return _hinten_frei(w, k + 1, lang + belegt)
func _hinten_frei(w: Wagen, i: int, lang: float) -> bool:
	var d := 0.0
	while i < w.pfad.size() and d < lang:
		for o: Wagen in auf[w.pfad[i]]: if o != w and o.v < 1.5 and o.a < .4 and d + o.s - o.hinten < lang: w.grund = o.nr; w.grund_art = 3; return false
		d += netz.l[w.pfad[i]]; i += 1
	return true
## Kreisverkehr: hinein nur, wenn die Bahn nicht voll ist und an der eigenen Ausfahrt Platz bleibt. So kommt jeder, der drin ist, auch wieder heraus.
func _kreis_frei(w: Wagen, k: int) -> bool:
	if k < 0: return true
	var nr := nz.ring_ein[w.pfad[k]]; var r: VNetz.Ring = nz.ringe[nr]; var raus := k + 1
	while raus < w.pfad.size() and nz.ring_von[w.pfad[raus]] == nr: raus += 1
	var aus := w.pfad[raus] if raus < w.pfad.size() else -1; var zahl := 0; var belegt := 0.0; var letzter := -1
	for t in r.teile: for o: Wagen in auf[t]:
		zahl += 1 if o.bug + o.hinten < 9.0 else 2; letzter = o.nr
		if aus >= 0 and o.pfad.find(aus, o.pi) >= 0: belegt += o.bug + o.hinten + 1.5
	for t in r.ein:
		for l: Array in [auf[t], kommt[t]]: for o: Wagen in l:
			if o == w or l == kommt[t] and (o.frei != t and o.frei2 != t): continue
			zahl += 1 if o.bug + o.hinten < 9.0 else 2; letzter = o.nr
			if aus >= 0 and o.pfad.find(aus, o.pi) >= 0: belegt += o.bug + o.hinten + 1.5
	if zahl >= r.plaetze: w.grund = letzter; w.grund_art = 2; return false
	if aus < 0: return true
	for o: Wagen in auf[aus]: belegt += o.bug + o.hinten + 1.5
	return _hinten_frei(w, raus + 1, w.bug + w.hinten + 1.0 + belegt)

## Wer sehr lange wartet, wird vorgelassen: der Querverkehr laesst fuer ein paar Sekunden eine Luecke
## Wie viele stehen hinter mir in der Schlange? Je laenger, desto eher wird man vorgelassen.
func _hinter_mir(w: Wagen) -> int:
	var z := 0; var t := w.teil()
	for o: Wagen in auf[t]: if o != w and o.s < w.s and o.v < .5: z += 1
	if netz.l[t] < 30.0 and t < netz.spuren: for c in nz.hin[t]: for l: Array in [auf[c], auf[netz.von[c]]]: for o: Wagen in l: if o.v < .5 and o.stand > 1.0 and netz.l[o.teil()] - o.s < 20.0: z += 1
	return z
func _bitten(w: Wagen, c: int) -> void:
	if _t < w.bitte_zu and _t > w.bitte_t + 1.0: return
	if _t >= w.bitte_zu: w.bitte_t = _t; w.bitte_zu = _t + 17.0; statistik.vortritt += 1
	if nz.ring_ein[c] >= 0:                                                                    # Kreisel: die Bahn bleibt frei, die anderen Einfahrten warten kurz
		for o in nz.ringe[nz.ring_ein[c]].ein: if o != c and (not _bitte.has(o) or _bitte[o][1] < _t): _bitte[o] = [w.nr, w.bitte_t + 12.0]
		return
	for f: PackedFloat32Array in netz.kf[c]:
		if f[5] != 1.0: continue
		var l := PackedInt32Array([int(f[0])]); if netz.l[netz.von[l[0]]] < 9.0: l.append_array(nz.hin[netz.von[l[0]]])      # doppelter Knoten: schon davor anhalten
		for o in l: if o != c and (not _bitte.has(o) or _bitte[o][1] < _t): _bitte[o] = [w.nr, w.bitte_t + 12.0]
## Geradeaus ist dicht: andere Strasse nehmen (nur Wagen ohne festen Weg)
func _umplanen(w: Wagen) -> void:
	if w.fest or w.teil() >= netz.spuren or w.has_meta("um") and float(w.get_meta("um")) > _t: return
	w.set_meta("um", _t + 12.0); var alt := w.pfad[w.pi + 1] if w.pi + 1 < w.pfad.size() else -1; var frei_: Array[int] = []
	for c in netz.nx[w.teil()]:
		if c == alt or not netz.gut[netz.nach[c]] or absf(netz.winkel[c]) > 130.0 or w.bug + w.hinten > 9.0 and absf(netz.winkel[c]) > 60.0: continue
		var steht := false
		for o: Wagen in auf[netz.nach[c]]: steht = steht or o.v < 1.0 and o.s - o.hinten < w.bug + w.hinten + 2.0
		if not steht: frei_.append(c)
	if frei_.is_empty(): return
	_abmelden(w); w.pfad = w.pfad.slice(0, w.pi + 1); w.pfad.append(frei_[_rng.randi() % frei_.size()]); w.frei = -1; w.frei2 = -1; statistik.umgeplant += 1; _verlaengern(w); _melden(w)

## Verklemmt? Einmal je Sekunde: Wer wartet auf wen? Schliesst sich der Kreis, bekommt der Geduldigste Vortritt.
## Hilft das nicht, wird einer der Beteiligten ausser Sicht herausgenommen (der Nachschub setzt ihn anderswo neu ein).
func _verklemmt() -> void:
	var steht := {}
	for w in wagen: if w.stand > 4.0: steht[w.nr] = w
	_lange = wagen.filter(func(x): return x.hinten > 6.0)
	for k in _bitte.keys(): if _bitte[k][1] < _t: _bitte.erase(k)
	var fertig := {}
	for nr: int in steht:
		if fertig.has(nr): continue
		var kette: Array[int] = []; var x := nr
		while steht.has(x) and not fertig.has(x): fertig[x] = true; kette.append(x); x = steht[x].grund
		var a := kette.find(x)
		if a < 0: continue
		var best: Wagen = null; statistik.knoten += 1
		for k in range(a, kette.size()): var w: Wagen = steht[kette[k]]; if w.grund_art in [2, 4] and w.vorgel <= 0.0 and (best == null or w.stand > best.stand): best = w
		if best: best.vorgel = 5.0
	for nr: int in steht:
		var w: Wagen = steht[nr]; var lim := 40.0 if w.grund != -2 else 120.0
		if w.stand < lim or w.fest and not w in _busse or w.halt_t > 0.0: continue
		var rot: bool = w.teil() < netz.spuren and _amp_i[w.teil()] >= 0 and w.stand < 90.0
		if rot or w.ab < R_SETZ or _sichtbar(w.p): continue
		statistik.haenger += 1; weg(w); return                                                    # hoechstens einer je Sekunde, dann laeuft es meist wieder

func _haltestelle(w: Wagen, look: float, dt: float) -> float:
	if w.halt_t > 0.0:
		w.halt_t -= dt
		if w.halt_t <= 0.0: w.halt_i = w.get_meta("naechster_halt", -1); w.halt_t = 0.0
		return -3.0
	var d := -w.s
	for i in range(w.pi, mini(w.pfad.size(), w.pi + 8)):
		for k in w.halte.size():
			var h: Array = w.halte[k]
			if int(h[0]) != w.pfad[i] or k == w.halt_i: continue
			var x := d + float(h[1]) - w.bug * .6
			if x < -4.0 or x > look: continue
			w.vers_z = minf(.45, _halt_luft(h)) if x < 30.0 else 0.0
			if x < 1.2 and w.v < .3: w.halt_t = 8.5; w.set_meta("naechster_halt", k); w.vers_z = 0.0; Sfx.go("auto_tuer", w.p) if w.ab < 40.0 else null
			return _halten(w, x)
		d += netz.l[w.pfad[i]]
		if d > look: break
	w.vers_z = 0.0; return 99.0

## Wie weit darf der Bus an der Haltestelle nach rechts (Hauswand)?
func _halt_luft(h: Array) -> float:
	var k := "%d_%d" % [int(h[0]), int(h[1])]
	if not _gassen.has(k):
		var m := .45
		for ds: float in [-7.0, -3.0, 1.0, 5.0]:
			var s := clampf(float(h[1]) + ds, 0.0, netz.l[int(h[0])]); var ri := netz.richtung(int(h[0]), s); m = minf(m, nz.wand_rechts(netz.flach(int(h[0]), int(s * netz._st[int(h[0])])), Vector2(-ri.y, ri.x)) - 1.55)
		_gassen[k] = maxf(0.0, m)
	return _gassen[k]

# ================================================================ Mopeds, Streife, Fussgaenger
## Der Spieler wird in jedem Schritt gelesen, Mitspieler, Streife und Leute auf der Fahrbahn 20-mal je Sekunde. Wo auf dem Netz die Mopeds sind und wohin sie gleich koennen: 5-mal je Sekunde.
func _spieler_lesen(dt: float) -> void:
	var b: Node3D = Game.player if Game.player and is_instance_valid(Game.player) else null; var da := false
	if b and b.is_inside_tree() and b.get("st") != null:
		var st: Object = b.st; var xf: Transform3D = st.transform; da = true
		_rad_lesen(_ich, xf, st.velocity, bool(st.get("crashed")), dt); _ich.ich = true; _ich.knoten = b
		if spieler.is_empty(): spieler = {spur = -1, s = 0.0, wild = 0.0, reihe = false}
		spieler.p = _ich.q; spieler.v = _ich.ve; spieler.y = _ich.y; spieler.tempo = _ich.tempo; spieler.wild = _ich.wild
		if Game.zu_fuss(): var zf: Node3D = Game.fuss; spieler.p = Vector2(zf.global_position.x, zf.global_position.z); spieler.v = Vector2(zf.st.velocity.x, zf.st.velocity.z); spieler.y = zf.global_position.y; spieler.tempo = zf.st.speed; spieler.wild = 0.0
	elif not spieler.is_empty(): spieler = {}
	_sp_t -= dt; _hind_t -= dt; var neu := _sp_t <= 0.0
	if _hind_t > 0.0 and not neu and hindernisse.is_empty() != da: return
	var dh := .05 - _hind_t; _hind_t = .05; hindernisse.clear(); raeder.clear()
	if neu: _sp_t = .2; _gaeste.clear(); if is_inside_tree(): _andere = get_tree().get_nodes_in_group("mitspieler")
	if da: raeder.append(_ich)
	for m in _andere:
		if not is_instance_valid(m) or not m is Node3D: continue
		if not m.has_meta("rad"): m.set_meta("rad", Rad.new())
		var r: Rad = m.get_meta("rad"); r.knoten = m; _rad_lesen(r, m.global_transform, m.get_meta("velocity", Vector3.ZERO), false, dh); raeder.append(r)
		var mf: Variant = m.get("fuss"); if mf != null and mf.an: var mo: Vector3 = mf.ort; hindernisse.append([Vector2(mo.x, mo.z), Vector2.ZERO, .5, mo.y, 3, false, false])      # Mitspieler zu Fuss (net/mitfuss.gd)
	for r in raeder:
		if neu: _einordnen(r)
		hindernisse.append([r.q, r.ve, .75 if not r.sturz else 1.3, r.y, 0, r.reihe, r.wild > 0.0])
	if da: spieler.spur = _ich.spur; spieler.s = _ich.s; spieler.reihe = _ich.reihe
	if streife: for x: Node3D in streife.wagen:
		var h: Vector2 = x.h; var art := 2 if x.sonder else 1
		if x.get("fern") == true: continue                                                             # unsichtbar weit weg: stoert niemanden
		if neu:                                                                                        # letzte Spur merken: sonst ist die Streife mitten auf der Kreuzung unsichtbar
			var sp := int(x.get_meta("letzte", -1)); var g := _gast(x.p + h * 1.3, h, absf(float(x.v)), x.sonder, sp); x.set_meta("reihe", g.reihe)
			if int(g.spur) >= 0 and not netz.teile[g.spur].j: x.set_meta("letzte", g.spur); x.set_meta("letzte_t", _t)
			elif sp >= 0 and _t - float(x.get_meta("letzte_t", 0.0)) > 6.0: x.set_meta("letzte", -1)
		for u: float in [-.2, 1.3, 2.8]: hindernisse.append([x.p + h * u, h * float(x.v), 1.0, x.y, art, x.get_meta("reihe", false), false])
	for f: Array in fuss: hindernisse.append([f[0], f[1], .45, f[2], 3, false, false])
	if Game.zu_fuss():                                                                             # der Spieler zu Fuss: nur auf oder dicht an der Fahrbahn wird gebremst
		var zf: Node3D = Game.fuss; var zp := Vector2(zf.global_position.x, zf.global_position.z); _steht_t = _steht_t + dh if float(zf.st.speed) < .35 else 0.0
		if not netz.naechste_spur(zp, Vector2.ZERO, 2.6, true).is_empty(): hindernisse.append([zp, Vector2(zf.st.velocity.x, zf.st.velocity.z), .5, zf.global_position.y, 3 if _steht_t < 5.0 else 1, false, false])      # bleibt er einfach stehen, fahren sie nach ein paar Sekunden mit Abstand vorbei
var _steht_t := 0.0

func _rad_lesen(r: Rad, xf: Transform3D, ve: Vector3, sturz: bool, dt: float) -> void:
	var q := Vector2(xf.origin.x, xf.origin.z); var v2 := Vector2(ve.x, ve.z); var vorn := Vector2(-xf.basis.z.x, -xf.basis.z.z)
	if r.zuletzt >= 0.0 and q.distance_to(r.q) > 12.0 + v2.length() * dt * 3.0: _versetzt(q)
	r.zuletzt = _t; r.q = q; r.ve = v2; r.y = xf.origin.y; r.tempo = v2.length(); vorn = vorn.normalized() if vorn.length_squared() > .01 else r.h
	r.dreh = lerpf(r.dreh, clampf(r.h.angle_to(vorn) / maxf(dt, .001), -2.0, 2.0) if r.tempo > 1.0 else 0.0, minf(1.0, dt * 5.0)); r.h = vorn
	if sturz: r.sturz_t = _t
	r.sturz = sturz; r.steht = r.steht + dt if r.tempo < .6 else 0.0; r.wild = maxf(0.0, r.wild - dt)
	# Wheelie oder Schlangenlinie: Autos bleiben hinten und ueberholen nicht
	if -xf.basis.z.y - ve.y / maxf(r.tempo, 3.0) > .17 and r.tempo > 1.5 or r.tempo > 2.0 and absf(v2.dot(Vector2(-vorn.y, vorn.x))) > 1.4: r.wild = 2.5
## Das Moped ist ploetzlich woanders (Abschlepper, Speicherstand): wer gerade darauf zufaehrt, ist langsam genug, um noch anzuhalten
func _versetzt(q: Vector2) -> void:
	for w in wagen:
		var e := q - Vector2(w.p.x, w.p.z); var d := e.length()
		if d < 60.0 and e.dot(w.h) > 0.0: w.v = minf(w.v, sqrt(maxf(0.0, 9.0 * (d - w.bug - 3.0))))

## Wo ist das Moped auf dem Spurnetz, und welche Abzweige kann es gleich nehmen?
func _einordnen(r: Rad) -> void:
	var ri := r.ve / r.tempo if r.tempo > 1.0 and r.ve.dot(r.h) > 0.0 else r.h; var alt := r.ab; var g := _gast(r.q, ri, r.tempo, false, r.letzte)
	if r.ich and props and r.spur >= 0 and r.spur < netz.spuren and _amp_i[r.spur] >= 0 and r.tempo > 2.0 and r.s < _amp_s[r.spur]:       # ueber die Haltelinie, obwohl Rot ist
		if (g.spur == r.spur and g.s >= _amp_s[r.spur] or g.spur != r.spur and _amp_s[r.spur] - r.s < 9.0) and int(props.signal_state(_amp_i[r.spur])) == ROT: vorfall.emit("rot", null)
	r.spur = g.spur; r.s = g.s; r.reihe = g.reihe; r.wege = g.wege; r.ab = g.ab; r.auf_linie = g.spur >= 0 and absf(r.ab) < 1.35 and float(g.gleich) > .96
	if r.spur >= 0:
		if r.letzte == r.spur and r.tempo > 2.0 and absf(r.ab - alt) > .28 and absf(r.ab - alt) < 3.0: r.wild = maxf(r.wild, 1.6)
		r.letzte = r.spur; r.letzte_t = _t
	elif _t - r.letzte_t > 6.0: r.letzte = -1
	# Wie lange schon auf der Gegenspur?
	var fa := false
	if r.tempo > 3.0 and absf(r.dreh) < .7 and (r.spur < 0 or absf(r.ab) > 1.5): var o := netz.naechste_spur(r.q, -ri, 1.3, true); fa = not o.is_empty() and ri.dot(o.dir) < -.9 and int(o.id) < netz.spuren
	r.falsch = r.falsch + .2 if fa else 0.0
## Moped oder Streife auf dem Spurnetz einordnen. reihe = steht oder faehrt in der Schlange, vor einer Kreuzung oder an der Ampel: da wird nicht ueberholt. wege: Abzweig -> Meter bis dahin
func _gast(p: Vector2, ri: Vector2, tempo: float, sonder: bool, letzte := -1) -> Dictionary:
	var n := netz.naechste_spur(p, ri, 5.0, true); var w := {}; var g := {p = p, h = ri, tempo = tempo, sonder = sonder, spur = -1, s = 0.0, reihe = false, wege = w, ab = 0.0, gleich = 0.0}
	if not n.is_empty() and ri.dot(n.dir) > .3:
		g.spur = n.id; g.s = n.s; g.ab = float(n.d) * float(n.seite); g.gleich = ri.dot(n.dir); var rest := netz.l[n.id] - float(n.s)
		if rest < 22.0: for c in netz.nx[n.id]: if not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: g.reihe = true
		if netz.teile[n.id].j or _amp_i[n.id] >= 0 and rest < 40.0: g.reihe = true
		for o: Wagen in auf[n.id]: if o.s > float(n.s) and o.s - o.hinten - float(n.s) < 12.0 + tempo and o.v < tempo + 2.0 and o.v < 6.0: g.reihe = true
		if rest < 90.0: for c in netz.nx[n.id]:
			w[c] = rest; var z := netz.nach[c]; var bis := rest + netz.l[c] + netz.l[z]
			if bis < 90.0: for c2 in netz.nx[z]: if not w.has(c2): w[c2] = bis
	if letzte >= 0: for c in netz.nx[letzte]:                                                      # gerade mitten auf der Kreuzung
		var bd := 9.0; var bk := -1; var k := 0; var m: int = netz._n[c]; var sc := maxi(1, m / 8)
		while k < m:
			var d := netz.flach(c, k).distance_squared_to(p); k += sc
			if d < bd: bd = d; bk = k - sc
		if bk > 0 and bk < m - 2 and ri.dot(netz.richtung(c, bk / netz._st[c])) > .2: w[c] = -bk / netz._st[c]; g.reihe = true
	var z0 := Vector2i(floori(p.x / ZELLE), floori(p.y / ZELLE))
	for z in range(z0.y - 1, z0.y + 2): for x in range(z0.x - 1, z0.x + 2):                            # steht vor ihm Blech, kann es nicht weg
		var li: Variant = _raster.get(Vector2i(x, z))
		if li != null: for o: Wagen in li: var e := Vector2(o.p.x, o.p.z) - p; var vor := e.dot(ri); if o.v < 2.0 and vor > 0.0 and vor < 11.0 and absf(e.dot(Vector2(-ri.y, ri.x))) < 2.2: g.reihe = true
	_gaeste.append(g); return g

## Der Weg, den der Wagen mit seiner Nase nimmt: Punkte ab Wagenmitte, zwei Meter auseinander (ferner vier)
func _bahn(w: Wagen, weit: float) -> void:
	if _b_wer == w.nr and _b_t == _t and _b_weit >= weit: return
	_b_wer = w.nr; _b_t = _t; _b_weit = weit; _bz = 0; var i := w.pi; var u := 0.0; var s := w.s; var n := w.pfad.size(); var l := netz.l[w.pfad[i]]
	while _bz < 48 and u < weit:
		while s > l and i + 1 < n: s -= l; i += 1; l = netz.l[w.pfad[i]]
		if s > l: break
		var t := w.pfad[i]; var x := s * netz._st[t]; var k := mini(int(x), netz._n[t] - 2); var a := netz.flach(t, k); var ab := netz.flach(t, k + 1) - a; var r := ab.normalized()
		_bu[_bz] = u; _bp[_bz] = a + ab * minf(x - k, 1.0); _br[_bz] = r; _bz += 1; var sch := 2.0 if u < 26.0 else 4.0; u += sch; s += sch
var _lx := 0.0; var _ly := 0.0; var _lr := Vector2.ZERO; var _lk := 0
## Wo liegt p auf diesem Weg? _lx = Meter voraus, _ly = Meter rechts der Fahrlinie, _lr = Fahrtrichtung dort. ab_k: Suche nur in der Naehe des letzten Treffers
func _lage(p: Vector2) -> float:
	var bd := 1.0e9; var bk := 0
	for k in _bz: var d := _bp[k].distance_squared_to(p); if d < bd: bd = d; bk = k
	var e := p - _bp[bk]; _lr = _br[bk]; _lk = bk; _lx = _bu[bk] + e.dot(_lr); _ly = e.dot(Vector2(-_lr.y, _lr.x)); return bd

## Moped als Kapsel (1,7 m lang) im Rahmen des Wagens: wie weit darf der Wagen noch vor, bis Blech an Reifen kommt?
func _vor_blech(w: Wagen) -> float:
	var m := 99.0; var p2 := Vector2(w.p.x, w.p.z); var re := Vector2(-w.h.y, w.h.x); var halb := w.breit * .5
	for r in raeder:
		if absf(r.y - w.p.y) > 2.0 or r.q.distance_squared_to(p2) > 225.0: continue
		for u: float in [-.62, 0.0, .62]:
			var e := r.q + r.h * u - p2; var x := e.dot(w.h)
			if absf(e.dot(re)) < halb + .26 and x > 0.0: m = minf(m, x - w.bug - .34)
	return m
## Steht oder faehrt auf der Seite, zu der ich gerade rutsche, ein Moped dicht neben mir?
func _seite_zu(w: Wagen) -> bool:
	var re := Vector2(-w.h.y, w.h.x)
	for r in raeder:
		var e := r.q - Vector2(w.p.x, w.p.z); var y := e.dot(re) * signf(w.quer_v); var x := e.dot(w.h)
		if y > 0.0 and y < w.breit * .5 + .85 and x < w.bug + .9 and x > -w.hinten - 1.2 and absf(r.y - w.p.y) < 2.0: return true
	return false
func _hinten_leer(w: Wagen) -> bool:
	var p2 := Vector2(w.p.x, w.p.z)
	for r in raeder: var e := r.q - p2; if e.dot(w.h) < 0.0 and e.dot(w.h) > -w.hinten - 5.0 and absf(e.dot(Vector2(-w.h.y, w.h.x))) < 2.5: return false
	for o in _nachbarn(w): var e := Vector2(o.p.x, o.p.z) - p2; if not o.tot and e.dot(w.h) < 0.0 and e.length() < w.hinten + o.bug + 3.5: return false
	return true

func _im_weg(w: Wagen, dt: float, look: float) -> float:
	var acc := 99.0; var p2 := Vector2(w.p.x, w.p.z); var fh := w.fh; var re := Vector2(-fh.y, fh.x); var halb := w.breit * .5; var platz := false; _z = 0.0; _dran = false; _haelt = false; _folge = false
	for r in raeder: acc = minf(acc, _wache(w, r, dt, look))
	for o: Array in hindernisse:
		var art := int(o[4])
		if art == 0: continue
		var q: Vector2 = o[0] - p2; var dl := q.length_squared(); var weit := look + 14.0
		if dl > weit * weit or absf(float(o[3]) - w.p.y) > 4.0: continue
		var vor := q.dot(fh); var ov: Vector2 = o[1]; var rad := float(o[2])
		if art == 2 and vor < 4.0 and vor > -75.0 and absf(q.dot(re)) < 9.0 and ov.dot(fh) > 4.0: platz = true; continue      # Martinshorn von hinten: Platz machen
		if art == 2 and vor > 0.0 and vor < 60.0 and ov.dot(fh) < -4.0: _z = maxf(_z, .6); acc = minf(acc, _idm(w, 8.0, 999.0, 0.0))      # kommt mit Blaulicht entgegen: rechts halten, langsamer
		var laengs := ov.dot(fh)
		if w.ueber and art != 3 and vor > -w.hinten - 4.5 - maxf(0.0, laengs) * .35 and vor <= -.5 and absf(q.dot(re)) < 6.0:      # daneben oder knapp vorbei: erst mit Abstand wieder einscheren
			_dran = true; _z = minf(_z, w.vers + q.dot(re) - (halb + rad + .95) if vor > -w.hinten - 1.0 else w.vers); continue
		if w.breit > 2.2 and art != 3 and laengs < -1.0 and vor > 0.0 and vor < 45.0 and absf(q.dot(re)) < 7.0: _z = maxf(_z, _wand_klemme(w, .45))      # Bus und Sattelzug halten sich bei Gegenverkehr rechts
		if vor < -.5: continue
		var x := vor; var y := q.dot(re) + w.vers
		if vor > 9.0:
			_bahn(w, weit)
			if _lage(o[0]) > 90.0: continue
			x = _lx; y = _ly; laengs = ov.dot(_lr)
		var luft := x - w.bug - rad; var quer := y - w.vers; var eng := halb + rad + .22
		if art != 3 and not w.ueber and w.v > .8 and luft > .3 and absf(quer) > eng and absf(quer) < 14.0:      # Streife rollt quer in meine Bahn: rechtzeitig langsamer, nicht erst wenn sie darin steht
			var qs := ov.dot(Vector2(-_lr.y, _lr.x) if vor > 9.0 else re)
			if qs * quer < 0.0 and absf(qs) > .5:
				var t0 := (absf(quer) - eng) / absf(qs); var t1 := (absf(quer) + eng + 3.0) / absf(qs)      # so lange ist meine Bahn belegt
				if t0 < 3.2 and w.v * t1 > luft - .5 and maxf(0.0, w.v * t0 - w.bug - w.hinten) < luft + 2.0 * rad: acc = minf(acc, _idm(w, 60.0, maxf(luft - 1.8, .1), maxf(0.0, laengs)))
		if absf(quer) > eng + 1.9 and art != 3 and not w.ueber: continue
		if art == 3: eng += .9
		if luft < -.6 or absf(quer) >= eng:
			if absf(quer) < eng + .5 and luft > -w.hinten and luft < 22.0 and not w.ueber: _z = -signf(quer) * .30      # eng, aber es passt: etwas zur Seite
			if not w.ueber or luft > 30.0 or luft < -w.hinten - w.bug: continue
		if laengs < -1.2 and not w.ueber:                                                        # kommt mir auf meiner Spur entgegen: bremsen, hoechstens an den rechten Rand, nie in die Gegenspur
			if maxf(luft, .1) / (w.v - laengs) < 3.4: acc = minf(acc, -7.5); _z = .85 if quer < .5 else -.25
			else: acc = minf(acc, -2.0)
			continue
		var g := _idm(w, 60.0, maxf(luft - (.6 if o[5] or art == 3 or laengs > 4.0 else 3.8), .1), maxf(0.0, laengs))
		if art == 3 and luft < 12.0: g = minf(g, _halten(w, maxf(0.0, luft - 2.2)))
		if art != 3 and laengs < maxf(2.5, w.wunsch * .68) and w.wunsch > 4.0 and luft < 28.0 + laengs * 1.5:
			var g2 := _vorbei(w, y, quer, luft, laengs, rad, .55, eng, o[5] or w.schock > 0.0 or not (w.block > .8 or laengs > 1.0))
			if w.ueber: g = g2
		acc = minf(acc, g)
		if w.v < .5 and luft < 6.0: w.grund = -2; w.grund_art = 1
	w.nerv = w.nerv + dt if _haelt else maxf(0.0, w.nerv - dt * 2.0); w.folgt = w.folgt + dt if _folge else maxf(0.0, w.folgt - dt * .7)
	if w.nerv > 8.0 and _haelt: _aerger(w, _ich, "blockiert")
	if w.ueber and not _dran: w.ueber = false
	if platz: _z = maxf(_z, .85) if not w.ueber else _z; acc = minf(acc, _idm(w, 3.5 if w.teil() < netz.spuren else 8.0, 999.0, 0.0))
	if w.halt_t <= 0.0 and (w.halte.is_empty() or w.weich != 0.0) or _z != 0.0: w.vers_z = clampf(_z if _z != 0.0 else w.weich, -4.1, .9)
	return acc

## Vorbeifahren an etwas Langsamem oder Stehendem. y = Seite des Hindernisses ab Fahrlinie, seite = gewuenschter lichter Abstand
func _vorbei(w: Wagen, y: float, quer: float, luft: float, laengs: float, rad: float, seite: float, eng: float, warten: bool) -> float:
	var halb := w.breit * .5; var noetig := y - (halb + rad + seite)
	if w.ueber:
		if luft > 1.5 and not _links_frei(w, luft, laengs, true): w.ueber = false                        # Gegenverkehr taucht auf und ich bin noch dahinter: abbrechen
	elif noetig < -.4 and noetig > -4.1 and not warten and _links_frei(w, luft, laengs, false): w.ueber = true; statistik.ueberholt += 1
	if not w.ueber: return 99.0
	_dran = true; _z = minf(_z, noetig); var frei_ := absf(quer) - halb - rad; var g: float; var genug := seite * (.85 if laengs > 1.2 else .7)
	if frei_ > genug: g = _idm(w, laengs + 5.5 if laengs > 1.2 else 2.6 + 1.6 * clampf(frei_, 0.0, 1.0), 999.0, 0.0)      # neben ihm genug Platz
	else: g = _halten(w, maxf(0.0, luft - .5)) if laengs < 1.2 else _idm(w, laengs + 2.0 if luft < 6.0 else laengs + 4.0, 999.0, 0.0)
	if laengs < 1.2 and frei_ <= genug: g = maxf(minf(g, _idm(w, 2.2, 999.0, 0.0)), _idm(w, 1.3, 999.0, 0.0) if frei_ > .3 else -9.0)      # im Schritttempo ausscheren
	if absf(quer) < halb + rad - .1 and luft < 2.0 and laengs > 1.2: g = minf(g, -5.0)                       # zieht mir vor die Haube
	return g

## Die WACHE: passt auf ein Moped auf, egal auf welcher Spur es ist, ob es schraeg steht, abbiegt, liegt oder gerade erst da ist. Liefert die Beschleunigung, die noch erlaubt ist.
func _wache(w: Wagen, r: Rad, dt: float, look: float) -> float:
	var p2 := Vector2(w.p.x, w.p.z); var q := r.q - p2; var weit := look + 16.0
	if q.length_squared() > weit * weit or absf(r.y - w.p.y) > 4.0: return 99.0
	var fh := w.fh; var re := Vector2(-fh.y, fh.x); var vor := q.dot(fh); var halb := w.breit * .5; var laengs_ := absf(r.h.dot(fh)); var rad := .95 if r.sturz else maxf(.42, .10 + .32 * laengs_ + .95 * sqrt(maxf(0.0, 1.0 - laengs_ * laengs_))); var lang := .95      # steht es quer oder driftet es, ist es so breit wie es lang ist
	if is_instance_valid(r.knoten) and r.knoten.get("raeder") is Array: lang = 1.2; rad = 1.2 if r.sturz else .60 * laengs_ + 1.2 * sqrt(maxf(0.0, 1.0 - laengs_ * laengs_))      # Rocks: 1,39 m breit, 2,41 m lang
	if vor < -w.hinten - 1.5 and not w.ueber: return 99.0                                           # hinter mir
	var x := vor; var y := q.dot(re) + w.vers; var vl := r.ve.dot(fh); var vq := r.ve.dot(re); var weg_ := false
	if vor > w.bug - .5:
		_bahn(w, weit); weg_ = _lage(r.q) > 160.0
		if not weg_: x = _lx; y = _ly; vl = r.ve.dot(_lr); vq = r.ve.dot(Vector2(-_lr.y, _lr.x))
	var luft := x - w.bug - lang; var quer := y - w.vers; var frei_ := absf(quer) - halb - rad; var acc := 99.0
	# --- Es ist neben mir
	if not weg_ and vor <= w.bug + .2:
		if w.ueber and absf(quer) < 6.0 and vor > -w.hinten - 4.0 - maxf(0.0, vl) * .5:                 # beim Vorbeifahren: Abstand halten, erst spaeter wieder einscheren
			_dran = true; _z = minf(_z, y - (halb + rad + 1.1) if vor > -w.hinten - 1.0 else w.vers)
			return _idm(w, vl + 5.5 if vl > 1.2 else 3.6, 999.0, 0.0) if frei_ > .3 or vor < 0.0 else -3.0
		if frei_ < .08 and vor > w.bug * .3 and w.v > 0.0: return -9.0                                 # klebt an meiner Ecke: stehen bleiben
		if vor > -w.hinten - .5 and frei_ < .8:
			if quer != 0.0: _z = -signf(quer) * .35
			if w.v > 2.0 and vl > w.v - 3.0 and frei_ < .5: return -1.5                                  # faehrt dicht neben mir: es darf vor
		return acc
	# --- Es ist vor mir, in meiner Bahn oder so dicht daneben, dass ich nicht mit Abstand vorbeikomme
	var mit := vl > 1.2; var seit := (.35 if r.auf_linie or r.steht > 0.0 else .5) if vl < -1.2 else (1.3 if r.wild > 0.0 else 1.0) if mit else .8
	if not weg_ and (frei_ < seit or w.ueber and vl > -1.2 and absf(quer) < 5.0):
		if vl < -1.2:
			if r.auf_linie and frei_ > .05: _z = maxf(_z, .3) if quer < 0.0 else minf(_z, -.3)             # enge Strasse, beide halten sich rechts
			elif r.auf_linie and nz.gegen(netz, w.teil()) < 0 or r.auf_linie and frei_ > -.4: acc = _idm(w, 4.0, 999.0, 0.0) if luft < 30.0 else 99.0; _z = maxf(_z, .6)
			else:                                                                                      # kommt auf meiner Spur entgegen: stehen, bevor es da ist
				var t := maxf(luft, .1) / (w.v - vl)
				if t < 4.5: acc = -clampf(w.v / maxf(t - .5, .15), 1.5, 8.5); _z = .85 if quer < .5 else -.25
				if t < 2.4 and r.falsch > .5 and frei_ < -.1 and w.teil() < netz.spuren and not r.auf_linie: _aerger(w, r, "entgegen")
			return acc
		if frei_ > .45 and not mit and not w.ueber:                                                                # steht am Rand: langsam vorbei, etwas Abstand nehmen
			if luft < 25.0: _z = -signf(quer) * minf(.6, 1.05 - frei_ + .1); acc = _idm(w, 5.0 + (frei_ - .45) * 14.0, 999.0, 0.0)
			return acc
		_folge = luft < 26.0 + vl; var steht := r.tempo < .8 or vl < .8
		var rest := (1.6 if r.reihe else 4.6) if steht else 2.4; var g := _idm(w, 60.0, luft, maxf(0.0, vl), FOLGE_T, rest)
		# Reicht der Weg, wenn es jetzt voll bremst oder stuerzt?
		var er := maxf(0.0, vl) * maxf(0.0, vl) / 19.0; var need := w.v * w.v / (2.0 * maxf(.3, luft - .7 + er - w.v * .08))
		if frei_ > .3 and w.ueber: need = 0.0
		if need > 4.0: g = minf(g, -minf(need, 9.0))
		if vl > w.v - .8 and luft > .8: g = maxf(g, -4.5)                                              # gerade eingeschert: Luecke zuegig, aber ohne Vollbremsung aufmachen
		if need > 9.2 and w.v > 3.0 and vl < w.v - 2.0 and (r.tempo < 2.5 or vl > r.tempo * .7 and r.ve.dot(fh) > 0.0): _ausweichen(w, y, rad)      # nur, wenn es in meiner Richtung faehrt oder steht; kreuzt es, hilft nur bremsen
		if g < -7.0 and w.v > 4.0: statistik.notbremse += 1
		if luft < 9.0 and steht and w.v < .5 and not r.reihe and not r.sturz: _haelt = true
		if w.v < .5 and luft < 8.0: w.grund = -2; w.grund_art = 1
		if vl < maxf(2.5, w.wunsch * .68) and w.wunsch > 4.0 and luft < 28.0 + vl * 1.5:
			var geduld := (2.6 + 1.6 * w.zufall if steht else 1.5) + (6.0 if r.reihe else 0.0); var warten := r.wild > 0.0 or w.schock > 0.0 or w.folgt < geduld
			var rechts := y + halb + rad + .8
			if steht and not warten and rechts < .95 and y < 0.0:                                     # steht links: in der eigenen Spur rechts vorbei
				_z = rechts; if frei_ >= .4: return _idm(w, 3.0, 999.0, 0.0)
				# Zur Seite kommt er nur im Rollen. Bis 0.2.2 blieb er 4,6 m davor stehen und wartete ewig: Stand das Moped knapp links in der Spur, stand die ganze Schlange dahinter (108 s an der Kontrollstelle).
				if luft < 2.6 and w.v < .1 and w.rueck <= 0.0 and w.folgt > geduld + 1.5: w.rueck = 4.6 - luft
				return _idm(w, 1.6 if luft > 2.0 else 1.1, 999.0, 0.0) if (luft > .9 or frei_ > .08) and w.rueck <= 0.0 else g
			if steht and not warten and frei_ < .3 and luft < 3.6 and w.v < .1 and w.rueck <= 0.0 and w.folgt > geduld + 1.5: w.rueck = 4.4 - luft; w.ueber = false      # zu dicht dran zum Ausscheren: ein Stueck zurueck
			if r.falsch > .1:                                                                       # Moped faehrt selbst links: nicht ueberholen, angefangenes Ueberholen abbrechen
				warten = true
				if w.ueber and luft > -.5: w.ueber = false
			var g2 := _vorbei(w, y, quer, luft, vl, rad, 1.15, 0.0, warten or steht and luft < 3.0 and w.rueck <= 0.0 and w.folgt < geduld + 6.0 or w.rueck > 0.0)
			if w.ueber: g = g2
		return minf(acc, g)
	# --- Noch nicht in meiner Bahn. Kommt es gleich hinein (Kreuzung, Ausfahrt, zieht herueber)?
	if r.tempo < .8 or vor < -2.0 or r.auf_linie and vl < -.8 * r.tempo: return acc
	_bahn(w, weit); var dv := r.ve; var pos := r.q; var hin := w.v
	for k in range(1, 8):
		dv = dv.rotated(r.dreh * .35 * (.85 if k > 3 else 1.0)); pos += dv * .35; var t := k * .35
		if _lage(pos) > 25.0: continue
		var fr := absf(_ly - w.vers) - halb - rad
		if fr > .3 or _lx < 0.0: continue
		if _lx + 1.2 < w.v * t - w.hinten: break                                                   # bis dahin bin ich laengst vorbei
		var a := 2.0 * (_lx - w.bug - lang - .7 - hin * t) / (t * t); var laeuft := dv.dot(_lr)
		if laeuft > 2.0 and a < 0.0: a = maxf(a, -4.5) if laeuft > w.v - 2.0 else a
		if a < acc: acc = a
		if a < -6.0 and t < 1.5 and r.tempo > 3.5 and w.v > 4.0 and laeuft < r.tempo * .8 and _hab_vorfahrt(w, r): _aerger(w, r, "vorfahrt")
	if acc < -9.0 and w.v > 3.0 and r.ve.dot(w.fh) > r.tempo * .5: _ausweichen(w, _ly, rad)            # kreuzt es, waere jede Seite falsch: nur bremsen
	return maxf(acc, -9.0)

## Muesste das Moped mich nach den Regeln vorlassen? (Schild, rechts vor links, rote Ampel, Ausfahrt)
func _hab_vorfahrt(w: Wagen, r: Rad) -> bool:
	if r.letzte >= 0 and _amp_i[r.letzte] >= 0 and props and (r.spur == r.letzte or r.spur < 0): return int(props.signal_state(_amp_i[r.letzte])) == ROT
	var c := w.teil() if w.teil() >= netz.spuren else (w.pfad[w.pi + 1] if w.pi + 1 < w.pfad.size() and netz.l[w.teil()] - w.s < 30.0 else -1)
	if r.wege.is_empty(): return r.spur < 0 and r.letzte < 0                                       # kommt vom Hof oder von der Wiese
	if c < 0: return false
	for f: PackedFloat32Array in netz.kf[c]: if f[5] == 2.0 and r.wege.has(int(f[0])) and float(r.wege[int(f[0])]) < 3.0: return true
	return false

## Zum Anhalten reicht es nicht mehr: an der freien Seite vorbei
func _ausweichen(w: Wagen, y: float, rad: float) -> void:
	if w.ausw_t > .15: return
	var halb := w.breit * .5; var li := y - halb - rad - .45; var re := y + halb + rad + .45; var p2 := Vector2(w.p.x, w.p.z); var rv := Vector2(-w.h.y, w.h.x)
	var geht_l := li > -3.7; var geht_r := re < 1.5 and nz.wand_rechts(p2 + w.h * w.bug, rv) > halb + re + .3
	if geht_l: for o in _nachbarn(w):
		var e := Vector2(o.p.x, o.p.z) - p2; var v_ := e.dot(w.h)
		if not o.tot and v_ > -w.hinten - 2.0 and v_ < 12.0 + (w.v + o.v) * 1.2 and e.dot(rv) < -.8 and e.dot(rv) > -5.5 and o.h.dot(w.h) < .5: geht_l = false; break
	if not geht_l and not geht_r: return
	w.ausw = re if geht_r and (not geht_l or absf(re - w.vers) < absf(li - w.vers)) else li; w.ausw_t = .8; statistik.ausgewichen += 1

## Das Moped hat etwas Aergerliches getan. Die Streife erfaehrt es; gehupt wird hoechstens einmal kurz.
func _aerger(w: Wagen, r: Rad, art: String) -> void:
	if art == "entgegen": if _t - r.gegen_t < 6.0: return
	if art == "vorfahrt": if _t - r.vorfahrt_t < 6.0: return
	if art == "blockiert" and (r.sturz or _t - r.sturz_t < 20.0 or r.reihe): return
	if art == "entgegen": r.gegen_t = _t
	if art == "vorfahrt": r.vorfahrt_t = _t
	if r.ich and (art != "blockiert" or _t > w.hupe_bis): vorfall.emit(art, w)
	if not r.sturz and _t - r.sturz_t > 8.0: _hupen(w, art)

## Reicht die freie Gegenspur zum Ueberholen? luft = Abstand zum Hindernis, vo = dessen Tempo. laeuft = schon ausgeschert (dann zaehlt nur, was wirklich kommt)
func _links_frei(w: Wagen, luft: float, vo: float, laeuft: bool) -> bool:
	var t := w.teil()
	if t >= netz.spuren: return laeuft
	if str(netz.teile[t].k).begins_with("motorway") or netz.teile[t].j: return false
	var dv := maxf(3.0, minf(w.wunsch, vo + 6.0) - vo); var dauer := (maxf(0.0, luft) + w.bug + w.hinten + 5.0) / dv + (.8 if w.v > 2.0 else 2.2); var strecke := (vo + dv) * dauer
	if dauer > 11.0: return false
	if not laeuft and netz.l[t] - w.s < strecke + 6.0:                                             # nicht in eine Kreuzung hinein
		var c := w.pfad[w.pi + 1] if w.pi + 1 < w.pfad.size() else -1
		if c < 0 or not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: return false
	if not laeuft and nz.zone[t].any(func(z): return z[5] == 0.0 and z[1] > w.s and z[0] < w.s + strecke): return false      # Engstelle
	var weit := strecke + (netz.tempo(t, w.s) + 1.0) * dauer + 8.0
	if laeuft: weit = (w.v + 14.0) * (maxf(0.0, luft) + w.bug + w.hinten) / dv
	# Gegenspuren entlang des eigenen Weges absuchen
	var d := -w.s; var i := w.pi; var gegen_da := false
	while i < w.pfad.size() and d < weit:
		var x := w.pfad[i]
		if x < netz.spuren:
			var g := nz.gegen(netz, x)
			if g < 0 and i == w.pi: return false
			if g >= 0:
				gegen_da = true
				for o: Wagen in auf[g]: var ab := d + netz.l[x] - o.s; if ab > -w.hinten - 4.0 and ab < weit and o.stand < 6.0: return false
				for c in nz.hin[g]: for o: Wagen in auf[c]: if d + netz.l[x] < weit: return false
		d += netz.l[x]; i += 1
	if not gegen_da: return false
	for o: Wagen in auf[t]: if o != w and o.ueber and absf(o.s - w.s) < 40.0: return false             # einer reicht
	for o: Wagen in auf[t]: if o != w and o.s > w.s and o.s - w.s < luft + 16.0 + strecke * .5 and o.v < vo + 3.0: return false      # vorne ist kein Platz zum Einscheren
	var p2 := Vector2(w.p.x, w.p.z)
	for o: Array in hindernisse: var q: Vector2 = o[0] - p2; if (o[1] as Vector2).dot(w.h) < -1.5 and q.dot(w.h) > 0.0 and q.length() < weit * .8: return false
	return true

func _hupen(w: Wagen, grund: String) -> void:
	if _t < w.hupe_bis or _t < _hupe_bis: return
	w.hupe_bis = _t + HUPE_WAGEN; _hupe_bis = _t + HUPE_ALLE; statistik.hupen += 1; statistik["hupe_" + grund] += 1
	if w.ab < 160.0 and bilder: Sfx.go("lkw_hupe" if w.art in ["zugmaschine", "bus"] else ("auto_hupe_tief" if w.nr % 3 == 0 else "auto_hupe"), w.p, 0.0, .94 + .12 * w.zufall)

## Das Moped ist in den Wagen gefahren
func getroffen(w: Wagen, staerke: float, richtung := Vector2.ZERO) -> void:
	statistik.treffer += 1; w.schock = clampf(2.5 + staerke * .6, 3.0, 9.0); w.roll_v += richtung.dot(Vector2(-w.h.y, w.h.x)) * staerke * .10; w.nick_v += richtung.dot(w.h) * staerke * .06; treffer.emit(w, staerke)
	if staerke > 2.5: _hupen(w, "ramm"); vorfall.emit("ramm", w)
	if get_parent().has_method("rempler"): get_parent().rempler(staerke, w.p)

# ================================================================ Lage im Raum
func _auf(w: Wagen, ds: float) -> Vector3:
	var s := w.s + ds; var i := w.pi
	while s < 0.0 and i > 0: i -= 1; s += netz.l[w.pfad[i]]
	while s > netz.l[w.pfad[i]] and i + 1 < w.pfad.size(): s -= netz.l[w.pfad[i]]; i += 1
	if s < 0.0: var r := netz.richtung(w.pfad[i], 0.0); return netz.ort(w.pfad[i], 0.0) + Vector3(r.x, 0, r.y) * s
	return netz.ort(w.pfad[i], s)

func _stellen(w: Wagen, dt: float, sofort := false) -> void:
	var vo := _auf(w, w.rs); var hi := _auf(w, -w.rs); var f := vo - hi
	if w.ab < 190.0:                                                                              # Fahrlinie ueber fuenf Stellen gemittelt, je schneller desto weiter: an den Stoessen zwischen zwei Fahrspuren zuckte die Nase sonst um ein paar Grad. In engen Kurven faehrt er langsam, da macht es nur Zentimeter aus
		var g := .8 + w.v * .06; var r1 := w.rs; vo = (vo * 4.0 + (_auf(w, r1 + g) + _auf(w, r1 - g)) * 3.0 + _auf(w, r1 + g * 2.0) + _auf(w, r1 - g * 2.0)) / 12.0; hi = (hi * 4.0 + (_auf(w, g - r1) + _auf(w, -g - r1)) * 3.0 + _auf(w, g * 2.0 - r1) + _auf(w, -g * 2.0 - r1)) / 12.0; f = vo - hi
	if f.length_squared() < .01: f = Vector3(w.h.x, 0, w.h.y)
	f = f.normalized(); var h2 := Vector2(f.x, f.z).normalized(); var alt := w.h; w.fh = h2
	var sz := clampf(w.quer_v / maxf(w.v, 3.0), -.5, .5) * clampf(w.v - .4, 0.0, 1.0); var sm := w.v * dt * (.32 if w.hinten < 6.0 else .16)          # Seitlich fahren dreht die Nase, aber ruhig und nur, waehrend der Wagen rollt: sonst schlug sie beim Kriechen hin und her
	w.schraeg += clampf((sz - w.schraeg) * (1.0 - exp(-dt * (10.0 if w.ausw_t > 0.0 else 3.0))), -sm, sm)
	if absf(w.vers) > .01 or absf(w.schraeg) > .002:
		var r2 := Vector3(-h2.y, 0, h2.x); vo += r2 * w.vers; hi += r2 * w.vers; h2 = h2.rotated(w.schraeg); f = Vector3(h2.x * sqrt(1.0 - f.y * f.y), f.y, h2.y * sqrt(1.0 - f.y * f.y))
	w.h = h2; w.p = (vo + hi) * .5; var qn := netz.quer(w.teil(), w.s); var re := Vector3(-h2.y, qn, h2.x).normalized(); var up := re.cross(f).normalized(); w.xf = Transform3D(Basis(f.cross(up), up, -f), w.p); w.ab = w.p.distance_to(kamera)
	if w.anh:
		var x := w.anh; var kupp := Vector2(w.p.x, w.p.z) - h2 * x.vorn
		if sofort or x.q == Vector2.ZERO or x.q.distance_to(kupp) > x.achse * 1.6: var e := _auf(w, -x.vorn - x.achse); x.q = Vector2(e.x, e.z)
		x.h = (kupp - x.q).normalized(); x.q = kupp - x.h * x.achse; var yk := w.p.y - f.y * x.vorn; var ya := _auf(w, -x.vorn - x.achse).y; var ff := Vector3(x.h.x, (yk - ya) / x.achse, x.h.y).normalized(); var rr := Vector3(-x.h.y, 0, x.h.x); x.xf = Transform3D(Basis(rr, rr.cross(ff).normalized(), -ff).orthonormalized(), Vector3(kupp.x, yk, kupp.y))
	if w.nah and dt > 0.0:
		# Federung: nicken beim Bremsen (Nase nach unten = minus; bis 0.2.1 war es verkehrt herum), neigen in Kurven, nachschwingen nach einem Stoss
		var gier := alt.angle_to(h2) / dt; w.gier += (gier - w.gier) * minf(1.0, dt * 8.0); var sn := .042 * tanh(w.a_ist * .20) * (1.0 if w.v > .1 else .3); var sr := clampf(w.gier * w.v * .0075, -.06, .06); var schw := .75 if w.art in ["zugmaschine", "bus"] else 1.0
		w.fs = Vector3(sn, sr, schw); w.lenk = lerpf(w.lenk, clampf(h2.angle_to(netz.richtung(w.teil(), minf(w.s + w.rs, netz.l[w.teil()]))) * 1.7 + w.gier * w.rs * 1.2 / maxf(w.v, 2.0), -.6, .6), minf(1.0, dt * 8.0))
## Federung und Lenkung in jedem gezeichneten Bild (vorher nur im Takt des Wagens: das sah man als kleine Rucke)
## Aufbau auf den Federn: Nicken und Neigen, dazu das leichte Wippen auf Strassenwellen (haengt am gefahrenen Weg, also ruhig im Stand)
func _wippen(w: Wagen) -> Transform3D:
	var k := minf(w.v / 9.0, 1.0); var s := w.p.x * .8 + w.p.z * .6 + w.nr * 3.7
	return Transform3D(Basis(Vector3.RIGHT, w.nick + k * .0022 * sin(s * 1.15)) * Basis(Vector3.BACK, w.roll + k * .0030 * sin(s * .71 + 1.3)), Vector3(0, k * (.0050 * sin(s * .93) + .0022 * sin(s * 2.3)), 0))
func _federn(w: Wagen, dt: float) -> void:
	var z := w.fs
	w.nick_v += ((z.x - w.nick) * 62.0 - w.nick_v * 8.5) * dt * z.z; w.nick += w.nick_v * dt; w.roll_v += ((z.y - w.roll) * 55.0 - w.roll_v * 7.0) * dt * z.z; w.roll += w.roll_v * dt
	w.lenk_b += (w.lenk - w.lenk_b) * (1.0 - exp(-dt * 9.0))

# ================================================================ Nachschub
static func _kurve(k: Array, x: float) -> float:
	for i in range(1, k.size()): if x <= float(k[i][0]): return lerpf(k[i - 1][1], k[i][1], clampf((x - float(k[i - 1][0])) / (float(k[i][0]) - float(k[i - 1][0])), 0.0, 1.0))
	return k[-1][1]
func _tag_a8() -> float:
	if stunde < 5.0 or stunde > 23.0: return .30
	if stunde > 6.0 and stunde < 9.0 or stunde > 15.0 and stunde < 19.0: return 1.0
	return .55 if stunde > 21.0 or stunde < 6.0 else .85
## Alle befahrbaren Strassen (ohne Autobahn) in Stuecken von rund 40 m: [Spur, s] mit Ort, Wagen je km und ob Hauptstrasse
var _st_teil := PackedInt32Array(); var _st_s := PackedFloat32Array(); var _st_ort := PackedVector2Array(); var _st_zahl := PackedFloat32Array(); var _st_haupt := PackedByteArray()
func _stuecke() -> void:
	for t in netz.spuren:
		var k := str(netz.teile[t].k); if not netz.gut[t] or k == "motorway" or netz.teile[t].j or not JE_KM.has(k): continue
		var n := maxi(1, int(netz.l[t] / 40.0)); var z: float = JE_KM[k] * netz.l[t] / n / 1000.0 * (.3 if netz.teile[t].schmal else 1.0); var gross := 1 if k in ["secondary", "tertiary", "motorway_link"] else 0
		for i in n: var s: float = netz.l[t] * (i + .5) / n; _st_teil.append(t); _st_s.append(s); _st_ort.append(netz.flach(t, int(s * netz._st[t]))); _st_zahl.append(z); _st_haupt.append(gross)
## Wie viele Wagen gehoeren jetzt hierher? Einmal je Sekunde: Strassenkilometer im Umkreis mal Wagen je km, mal Uhrzeit, mal Regler, dazu ein langsames Auf und Ab (mal kommt eine Weile keiner)
var soll_haupt := 0; var soll_wohn := 0; var _bed_t := 0.0; var _welle := 1.0; var _welle_z := 1.0; var _welle_t := 0.0; var _nah_haupt := PackedInt32Array(); var _nah_wohn := PackedInt32Array(); var _rest_h := .5; var _rest_w := .5
func _bedarf() -> void:
	_welle_t -= 1.0
	if _welle_t <= 0.0: _welle_t = _rng.randf_range(25.0, 70.0); _welle_z = _rng.randf_range(.55, 1.2); _rest_h = _rng.randf(); _rest_w = _rng.randf()
	_welle = move_toward(_welle, _welle_z, .03); var k2 := Vector2(kamera.x, kamera.z); var h := 0.0; var w := 0.0; _nah_haupt.clear(); _nah_wohn.clear()
	for i in _st_ort.size():
		var d := _st_ort[i].distance_squared_to(k2)
		if d > R_WEG * R_WEG: continue
		var gross := _st_haupt[i] == 1; h += _st_zahl[i] if gross else 0.0; w += 0.0 if gross else _st_zahl[i]
		if d > 2500.0: (_nah_haupt if gross else _nah_wohn).append(i)
	var m := _kurve(REGLER, clampf(dichte, 0.0, 1.0)); var f := m * _kurve(TAG, stunde) * _welle; var grenze := int(round(ORT_VORGABE * m))
	soll_wohn = int(w * f + _rest_w) if dichte > .01 else 0; soll_haupt = clampi(int(h * f + _rest_h) if dichte > .01 else 0, 0, maxi(0, grenze - soll_wohn))      # Bruchteile werden ausgewuerfelt: 0,3 Wagen heisst, meistens keiner
func _art_wuerfeln(k: String, li: int) -> String:
	var z := _rng.randf()
	if k == "motorway":
		if li == 0 and z < .42: return "zugmaschine"
		z = _rng.randf()
	elif k in ["secondary", "tertiary"]:
		if z < .035 and not wagen.any(func(x): return x.art == "zugmaschine" and not netz._autobahn(x.teil())): return "zugmaschine"
		if z < .060 and stunde > 6.5 and stunde < 21.0 and not wagen.any(func(x): return x.art == "traktor"): return "traktor"
	z = _rng.randf()
	return "klein" if z < .19 else ("kompakt" if z < .43 else ("kombi" if z < .64 else ("suv" if z < .80 else ("limo" if z < .90 else ("transporter" if z < .985 else "oldie")))))

## Kann man diese Stelle gerade sehen? Blickfeld grosszuegig (75 Grad nach jeder Seite), Haeuser und Huegel verdecken. Was naeher als R_SETZ ist, gilt immer als gesehen.
func _sichtbar(q: Vector3, weit := R_WEG_SICHT) -> bool:
	var d := q - kamera; var l := d.length()
	if l < R_SETZ: return true
	if l > weit or d.dot(blick) / l < .22: return false
	return not nz.verdeckt(kamera, q + Vector3(0, 1.4, 0))
## Freie Stelle? Kein Wagen quer in der Naehe, in derselben Richtung genug Weg zum Bremsen (Sattelzuege sind lang)
func _platz(t: int, s: float, lang: float) -> bool:
	var q := netz.ort(t, s); var ri := netz.richtung(t, s); var weit := lang + 26.0 if not _erst else lang + 8.0
	for r in raeder:                                                                              # nie dicht vor oder hinter ein Moped setzen
		var e := Vector2(q.x, q.z) - r.q; var d2 := e.length_squared()
		if d2 < 3600.0 or d2 < 9000.0 and absf(e.dot(r.h)) > .8 * sqrt(d2): return false
	for x in wagen:
		var dx := x.p.x - q.x; var dz := x.p.z - q.z
		if absf(dx) > weit or absf(dz) > weit: continue
		var d2 := dx * dx + dz * dz
		if d2 < 196.0 or d2 < weit * weit and x.h.dot(ri) > .2: return false
	return true

## Tempo beim Einsetzen: bis zur naechsten Kreuzung bleiben 4,5 s, damit die anderen ihn kommen sehen
func _anlauf(t: int, s: float) -> float:
	var v := netz.tempo(t, s) * .85; var rest := netz.l[t] - s
	for c in netz.nx[t]: if not (netz.kf[c] as Array).is_empty() or nz.ring_ein[c] >= 0: return minf(v, (rest - 5.0) / 4.5)
	return v

func _nachschub() -> void:
	_bed_t -= .12
	if _bed_t <= 0.0 or _erst: _bed_t = 1.0; if _erst: _welle = _rng.randf_range(.7, 1.1); _welle_z = _welle
	if _bed_t == 1.0: _bedarf()
	var a8 := 0; var haupt := 0; var wohn := 0; var ueberzahl: Wagen = null
	for i in range(wagen.size() - 1, -1, -1):
		var w := wagen[i]
		if w.fest: continue
		var t := w.teil(); var bahn := netz._autobahn(t) and netz.art(t) == "motorway"
		if w.klemmt and w.ab > 110.0 and not _sichtbar(w.p): weg(w); continue
		if w.ab > (R_WEG_A8 if bahn else R_WEG) and (_erst or w.ab > (R_WEG_A8 if bahn else R_WEG_SICHT) or not _sichtbar(w.p)): weg(w); continue
		if bahn: a8 += 1; continue
		if netz.art(t) in ["residential", "living_street", "service"]: wohn += 1
		else: haupt += 1
		if ueberzahl == null or w.ab > ueberzahl.ab: ueberzahl = w
	# Regler herunter, Abend, kleinere Strasse: wer zu viel ist, faellt weg, aber nur, wenn ihn keiner sieht
	if haupt + wohn > soll_haupt + soll_wohn + 1 and ueberzahl and ueberzahl.ab > 130.0 and _rng.randf() < .2 and not _sichtbar(ueberzahl.p):
		haupt -= 1; weg(ueberzahl)
	var nah8 := 9999.0; var k2 := Vector2(kamera.x, kamera.z)
	for m in _a8_mitte: nah8 = minf(nah8, m.distance_to(k2))
	var soll8 := 0 if nah8 > 800.0 else int(round(clampf(dichte, 0.0, 1.0) * 60.0 * _tag_a8()) * (.80 if nah8 < 300.0 else (.55 if nah8 < 500.0 else .28))); var n := 60 if _erst else 2
	for _v in n:
		if a8 < soll8 and wagen.size() < HOECHSTENS and (_erst or _rng.randf() < .6):
			var t := _a8[_rng.randi() % _a8.size()]; var s := _rng.randf() * netz.l[t]
			if not _erst and netz.teile[t].ein and _rng.randf() < .7: s = 8.0
			var q := netz.ort(t, s); var d8 := q.distance_to(kamera)
			if (_erst or d8 > 620.0 or d8 > R_SETZ and not _sichtbar(q)) and d8 < R_WEG_A8 - 80.0:
				var art := _art_wuerfeln("motorway", int(netz.teile[t].li))
				if _platz(t, s, 34.0): var w := setze(art, t, s, {stil = _rng.randf_range(.80, .92) + .11 * int(netz.teile[t].li)}); a8 += 1; w.ab = d8
		if haupt + wohn < soll_haupt + soll_wohn and wagen.size() < HOECHSTENS:
			var h := haupt < soll_haupt and (wohn >= soll_wohn or _rng.randf() < .6)
			if not h and wohn >= soll_wohn: continue
			if _setzen(_nah_haupt if h else _nah_wohn):
				if h: haupt += 1
				else: wohn += 1
	_erst = false
	# Buslinie: ein Wagen (nur bei ganz viel Verkehr zwei), abends spaet und nachts keiner. Nach einer guten Runde macht er ausser Sicht Pause.
	_bus_pause -= .12
	for w: Wagen in _busse.duplicate(): if (_t - float(w.get_meta("seit", _t)) > 600.0 or stunde > 22.5 or stunde < 5.0 or dichte <= .05) and w.ab > 200.0 and not _sichtbar(w.p): weg(w); _bus_pause = _rng.randf_range(150.0, 280.0)
	var lin := nz.bus
	if lin.size() > 4 and dichte > .05 and _busse.size() < (2 if dichte > .9 else 1) and _bus_pause <= 0.0 and Kat.da("bus") and stunde > 5.5 and stunde < 22.0:
		var ab := _rng.randi() % lin.size(); ab -= ab % 2 if int(lin[0]) < netz.spuren else 0
		while ab < lin.size() - 1 and int(lin[ab]) >= netz.spuren: ab += 1
		var r := PackedInt32Array(); for i in lin.size(): r.append(int(lin[(ab + i) % lin.size()]))
		if r[0] < netz.spuren and netz.l[r[0]] > 30.0 and _platz(r[0], netz.l[r[0]] * .5, 20.0) and not _sichtbar(netz.ort(r[0], netz.l[r[0]] * .5)) and _busse.all(func(x): return x.p.distance_to(netz.ort(r[0], 0.0)) > 500.0):
			var w := setze("bus", r[0], netz.l[r[0]] * .5, {teile = r, kreis = true, farbe = 19})
			if w: w.set_meta("runde", r); w.set_meta("seit", _t); w.halte = netz.bus.halte; _busse.append(w)
var _bus_pause := 0.0
## Einen Wagen auf eins dieser Strassenstuecke setzen, wo ihn gerade niemand sieht
func _setzen(l: PackedInt32Array) -> bool:
	if l.is_empty(): return false
	var i := l[_rng.randi() % l.size()]; var t := _st_teil[i]
	var i2 := l[_rng.randi() % l.size()]; if _st_zahl[i2] > _st_zahl[i] and _rng.randf() > _st_zahl[i] / _st_zahl[i2]: i = i2; t = _st_teil[i]      # wo mehr faehrt, kommt auch eher einer dazu (Hofzufahrten und Gassen fast nie)
	if netz.l[t] < 14.0: return false
	var s := clampf(_st_s[i] + _rng.randf_range(-20.0, 20.0), 5.0, netz.l[t] - 5.0); var q := netz.ort(t, s); var v0 := _anlauf(t, s)
	if v0 < 3.5 or q.distance_to(kamera) < (45.0 if _erst else R_SETZ) or not _platz(t, s, 22.0) or not _erst and (_sichtbar(q) or _sichtbar(netz.ort(t, minf(s + 14.0, netz.l[t])))): return false      # auch die Stelle, an der er gleich ist: sonst springt er hinter einer Hausecke hervor
	var art_ := _art_wuerfeln(str(netz.teile[t].k), 0)
	if art_ in ["zugmaschine", "traktor"] and (s < 20.0 or wagen.any(func(x): return x.bug + x.hinten > 9.0 and x.p.distance_squared_to(q) < 3600.0)): art_ = "kombi"      # Gespanne nur auf gestreckter Bahn und nicht neben einem anderen langen Wagen
	var w := setze(art_, t, s, {v = v0}); if w and w.klemmt: weg(w); w = setze("kombi", t, s, {v = v0})
	if w: w.ab = q.distance_to(kamera)
	return w != null

# ================================================================ Darstellung
## Jeder Wagen hat sein eigenes Bild: nah das volle Modell aus dem Vorrat, weiter weg einen Knoten mit einfacherem Netz. Vorher lagen alle fernen Wagen
## durchnummeriert in Sammelbildern; rueckte einer auf, hielten FSR und Bewegungsunschaerfe zwei fremde Wagen fuer denselben und verwischten sie.
func grafik(p: String) -> void:
	var k: Array = KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)] if p == "niedrig" else [R_NAH, R_MITTE]; _rn = k[0]; _rm = k[1]
func _zeichnen(dt: float) -> void:
	var t := _t - _dtp * (1.0 - Engine.get_physics_interpolation_fraction())                       # derselbe Augenblick, in dem auch das Moped gezeichnet wird
	for w in wagen:
		var x := w.pose(t); var ab := x.origin.distance_to(kamera)
		if ab < _rn + (4.0 if w.nah else 0.0):
			var neu := w.nah == null
			if neu: _nah_holen(w)
			var gerollt := 0.0 if neu else (x.origin - w.nah.position).dot(-x.basis.z)                  # so weit, wie das Bild wirklich weiterrueckt: die Raeder rutschen nie
			_federn(w, dt); w.nah.transform = x; w.nah.bits = w.bits; w.nah.koerper.transform = _wippen(w); w.nah.rollen(gerollt if absf(gerollt) < 4.0 else 0.0, w.lenk_b)
			if neu: w.nah.versetzt()
			if w.ferne: w.ferne.visible = false
		else:
			if w.nah: _pool_zurueck(w.nah); w.nah = null
			w.ferne = _fern(w, w, w.art, x, ab)
		if w.anh:
			var y := w.anh; var xy := w.pose_anh(t); var dx := xy.origin.distance_to(kamera)
			if dx < _rn + (8.0 if y.nah else 4.0):
				var neu := y.nah == null
				if neu: y.nah = _pool_holen(y.art); y.nah.umfaerben(w.farbe, w.kz, w.zufall)
				y.nah.transform = xy; y.nah.bits = w.bits; y.nah.rollen(w.v * dt, 0.0)
				if neu: y.nah.versetzt()
				if y.ferne: y.ferne.visible = false
			else:
				if y.nah: _pool_zurueck(y.nah); y.nah = null
				y.ferne = _fern(y, w, y.art, xy, dx)
	if nacht or _licht_t > 0.0:
		_licht_t -= dt
		if _licht_t <= 0.0:                                                                  # Scheinwerferlicht nur bei den sechs naechsten
			_licht_t = .25; var l := wagen.filter(func(x): return x.nah != null); l.sort_custom(func(a, b): return a.ab < b.ab)
			for i in l.size(): l[i].nah.scheinwerfer(nacht and i < 6)
			if not nacht: _licht_t = 0.0
## Fernes Bild von q (Wagen oder Anhaenger) an x stellen
func _fern(q: RefCounted, w: Wagen, art: String, x: Transform3D, ab: float) -> MeshInstance3D:
	var f: MeshInstance3D = q.ferne; var neu := false
	if f == null:
		if _fpool.is_empty(): f = MeshInstance3D.new(); f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; f.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; add_child(f)
		else: f = _fpool.pop_back()
		q.stufe = -1; q.fbits = -1
	if not f.visible: f.visible = true; neu = true
	var k := 0 if ab < _rm + (4.0 if q.stufe == 0 else 0.0) else 1
	if k != q.stufe:
		var m := Kat.modell(art); q.stufe = k; f.mesh = m.get("k2" if k else "k1", m.get("k1")); f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if k else GeometryInstance3D.SHADOW_CASTING_SETTING_ON; neu = true
	f.transform = x
	if q.fbits != w.bits: q.fbits = w.bits; f.set_instance_shader_parameter("daten", Vector4(w.farbe, w.kz, w.bits, w.zufall))
	if neu: RenderingServer.instance_teleport(f.get_instance())                                  # hier neu: nicht als Bewegung verwischen
	return f
func _fern_weg(q: RefCounted) -> void:
	if q.ferne: q.ferne.visible = false; _fpool.append(q.ferne); q.ferne = null
func _pool_holen(art: String) -> Node3D:
	var l: Array = _pool.get(art, []); var f: Node3D
	if l.is_empty(): f = Fz.new(); f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(f); f.setup(art, 3, 0, .3, true, true)
	else: f = l.pop_back(); f.visible = true
	return f
func _pool_zurueck(f: Node3D) -> void:
	f.visible = false; f.scheinwerfer(false)
	if not _pool.has(f.art): _pool[f.art] = []
	if f in _pool[f.art]: push_error("Wagenbild zweimal im Vorrat: " + str(f.art)); return
	_pool[f.art].append(f)
func _nah_holen(w: Wagen) -> void:
	w.nah = _pool_holen(w.art); w.nah.umfaerben(w.farbe, w.kz, w.zufall); w.nick = w.fs.x; w.roll = w.fs.y; w.nick_v = 0.0; w.roll_v = 0.0; w.lenk_b = w.lenk
	if nacht: _licht_t = minf(_licht_t, .05)
func _nah_weg(w: Wagen) -> void:
	if w.nah: _pool_zurueck(w.nah); w.nah = null
	if w.anh and w.anh.nah: _pool_zurueck(w.anh.nah); w.anh.nah = null
	_fern_weg(w); if w.anh: _fern_weg(w.anh)

# ================================================================ Koerper zum Anstossen
func _kasten(info: Dictionary, art: String) -> AnimatableBody3D:
	var l: Array = _kpool.get(art, [])
	if not l.is_empty(): var a: AnimatableBody3D = l.pop_back(); add_child(a); return a
	var b := AnimatableBody3D.new(); b.collision_layer = 8; b.collision_mask = 0; b.sync_to_physics = false; b.set_meta("surface", "metal"); b.set_meta("velocity", Vector3.ZERO); b.set_meta("auto", art)
	var bu := float(info.bug); var he := float(info.heck); var h := float(info.H); var br := float(info.B); var gross: bool = h > 2.2
	var k: Array = [[Vector3(br - .06, h - .5, bu + he - .1), Vector3(0, (h + .5) * .5, (he - bu) * .5)]] if gross else [[Vector3(br - .06, .62, bu + he - .12), Vector3(0, .56, (he - bu) * .5)], [Vector3(br - .32, h - .87, (bu + he) * .56), Vector3(0, .87 + (h - .87) * .5, (he - bu) * .5 + .25)]]
	for f: Array in k: var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = f[0]; c.shape = x; c.position = f[1]; b.add_child(c)
	add_child(b); return b
## Fuer parkend.gd: Kasten leihen und zurueckgeben
func kasten(art: String) -> AnimatableBody3D: var b := _kasten(Kat.info(art), art); b.remove_meta("wagen"); return b
func kasten_zurueck(art: String, b: Node) -> void:
	if not _kpool.has(art): _kpool[art] = []
	b.remove_meta("parkend"); remove_child(b); _kpool[art].append(b)
func _koerper_weg(w: Wagen) -> void:
	for x: Array in [[w.koerper, w.art], [w.anh.koerper if w.anh else null, w.anh.art if w.anh else ""]]:
		if x[0] == null: continue
		if not _kpool.has(x[1]): _kpool[x[1]] = []
		remove_child(x[0]); _kpool[x[1]].append(x[0])
	w.koerper = null
	if w.anh: w.anh.koerper = null
func _exit_tree() -> void:
	for l: Array in _kpool.values(): for b: Node in l: if is_instance_valid(b) and not b.is_inside_tree(): b.queue_free()

func _koerper(dt: float) -> void:
	_um_t -= dt
	if _um_t <= 0.0:                                                                              # wer ist nah genug? viermal je Sekunde reicht
		_um_t = .25; _um_mich.clear()
		for w in wagen:
			var nah := false
			for r in raeder: if r.ich and Vector2(w.p.x, w.p.z).distance_squared_to(r.q) < pow(R_KOERPER + (6.0 if w.koerper else 0.0), 2.0): nah = true
			if not nah and Game.zu_fuss() and not spieler.is_empty() and Vector2(w.p.x, w.p.z).distance_squared_to(spieler.p) < pow(R_KOERPER + (6.0 if w.koerper else 0.0), 2.0): nah = true
			if nah: _um_mich.append(w)
			elif w.koerper: _koerper_weg(w)
	if spieler.is_empty(): return
	var sp: Vector2 = spieler.p
	for w in _um_mich:
		var x := w.pose(_t); var ve := Vector3(w.h.x, 0, w.h.y) * w.v; ve.y = -w.xf.basis.z.y * w.v
		if w.koerper == null: w.koerper = _kasten(w.info, w.art); w.koerper.set_meta("wagen", w); w.koerper.global_transform = x; w.koerper.reset_physics_interpolation()
		if w.v > 0.0 or w.koerper.position.distance_squared_to(x.origin) > 1.0e-6: w.koerper.global_transform = x; w.koerper.set_meta("velocity", ve)
		if w.anh:
			if w.anh.koerper == null: w.anh.koerper = _kasten(w.anh.info, w.anh.art); w.anh.koerper.set_meta("wagen", w)
			w.anh.koerper.global_transform = w.pose_anh(_t); w.anh.koerper.set_meta("velocity", ve)
		# Beruehrung
		var e := sp - Vector2(x.origin.x, x.origin.z)
		if e.length_squared() > 144.0 or absf(float(spieler.y) - x.origin.y) > 1.9: continue
		var vor := e.dot(w.h); var quer := e.dot(Vector2(-w.h.y, w.h.x)); var rel: Vector2 = (spieler.v as Vector2) - w.h * w.v; var al := vor < w.bug + .75 and vor > -w.heck - .75; var aq := absf(quer) - w.breit * .5
		if al and aq < .42:
			w.sperre = maxf(w.sperre, 1.5)
			if w.schock <= 0.0:
				var no := Vector2(-w.h.y, w.h.x) * signf(quer) if absf(quer) / w.breit > absf(vor) / (w.bug + w.heck) else w.h * signf(vor); var st := -rel.dot(no); var sein := -(spieler.v as Vector2).dot(no)
				if st > 1.4 and sein > .8 and not Game.zu_fuss(): getroffen(w, st, -no)

# ================================================================ Toene: echte Vorbeifahrten, Anfahren, Leerlauf (scripts/audio/vorbeifahrt.gd)
func _toene(dt: float) -> void:
	if _fahrton == null:
		if Sfx.inst == null: return
		_fahrton = Fahrton.new(); add_child(_fahrton)
	_fahrton.takt(dt, wagen, kamera, naesse); _ton_t -= dt
	if _ton_t > 0.0: return
	_ton_t = .1
	for w: Wagen in wagen:
		if w.ab > 60.0: continue
		if w.a_ist < -4.5 and w.v > 3.0 and not w.get_meta("quietscht", false): w.set_meta("quietscht", true); Sfx.go("auto_bremsen", w.p, -4.0, .94 + .12 * w.zufall)
		elif w.a_ist > -1.0 and w.get_meta("quietscht", false): w.set_meta("quietscht", false)
