extends Node3D
## POLIZEI. Ab und zu ist eine Streife im Ort (hoechstens ein Wagen, Dienstplan: police_dienst.gd, Kontrollstelle am Rand: police_stelle.gd). Sie reagiert nur auf das, was sie wirklich sieht: vor allem darauf, WIE du faehrst.
##   Aufmerksamkeit (verdacht 0..1) steigt mit jedem Fahrfehler vor ihren Augen und sinkt, wenn du sauber faehrst.
##   Zustand (zustand, Signal zustand_neu(name, daten)):
##     ruhe -> guckt (Funkgeraet, sie schauen) -> ermahnt (Lichthupe, ein Satz; danach ein paar Sekunden Zeit zum Bessermachen)
##          -> haelt_an (Blaulicht, Kelle) -> kontrolle   oder, wenn du abhaust,   -> verfolgung -> kontrolle | verloren -> ruhe
##   Fehlende Teile und Papiere machen sie nur etwas neugieriger (AUFFALL), beim sauberen Fahren wird selten kontrolliert.
##   Regel Game.regel("polizei"): aus | locker | normal | hart.
##   Stufen: 1 Lichthupe und Kelle · 2 ein Wagen haengt dran · 3 zweiter Wagen, Weg abschneiden, davorsetzen · 4 Sperren mit Luecke · 5 alle Wagen. locker geht bis 3.
##   Eine Verfolgung endet nie von selbst: nur, wenn sie dich lange genug nicht mehr sehen (hw.suche), oder mit der Kontrolle. Wie sie fahren: police_jagd.gd, vorausdenken: police_denken.gd.
##   Danach suchen sie dich noch zehn Minuten nach Aussehen (police_merken.gd).
## Fuer andere Module:
##   phase, zustand, stufe (0..5), verdacht (0..1), wagen (Array der Streifenwagen im Dienst, oft leer), aktiv() -> bool, grund() -> Dictionary (Hauptgrund, siehe grund_von)
##   kontrolle_beginnt(b, grund)    die EINE Stelle, an der jede Kontrolle anfaengt (Signal kontrolle_start(grund))
##   szene                          laufende Kontrolle (polizei_kontrolle.gd) oder Festnahme (polizei_festnahme.gd) als richtige Bewegung, sonst null. Gebucht wird nur hier (_szene_bucht)
##   kontrolle_endet(b, ergebnis)   die EINE Stelle, an der sie aufhoert (Signal kontrolle_fertig(ergebnis))
##   give_up(gesehen := false)      Versteck (Spaetschicht): sofort aufgeben; gesehen = true: sie warten noch kurz davor
##   knall(ort: Vector3, laut := 1.0)   Boeller, Fehlzuendung: lockt eine Streife an · geste(art) unhoefliches Handzeichen (zaehlt nur, wenn sie es sehen)
##   melden(id, text, schwere)      Verstoss von aussen (z. B. Rempler, Blitzer) - zaehlt nur, wenn eine Streife hinschaut oder es hoert
##   bestelle_jagd(stufe, sek) -> bool   Mission: Eine Streife kommt ungesehen aus der Umgebung und verfolgt dich. sek > 0: so lange durchhalten, dann geben sie auf. Signal abgehaengt(sekunden)
##   ruhe()                         Rennen, Kulisse, Show: Jagd, Suche und Nachsuche sofort und ohne Strafe vorbei · sieht_mich() -> bool  sie sind hinter dir her und haben dich in den letzten 2 s gesehen
##   Gruppe "unantastbar"           wer drin ist (Moped oder Figur), den sieht keine Streife; so ein Moped wird auch nicht abgeholt
## Verfolgt wird immer nur der eigene Spieler (Game.player). Im Mehrspieler rechnet EIN Rechner alle Streifen (police_teilen.gd): der Gastgeber, waehrend einer Verfolgung der Rechner des Verfolgten.
signal zustand_neu(name: String, daten: Dictionary)
signal kontrolle_start(grund: Dictionary)
signal phase_neu(name: String)
signal kontrolle_fertig(ergebnis: Dictionary)          ## ergebnis.festnahme: bool = nach einer Flucht gestellt
signal abgehaengt(sekunden: float)          ## entkommen: so lange hat die Jagd gedauert
const AutoKat := preload("res://scripts/life/auto_katalog.gd")
const Netz := preload("res://scripts/life/police_netz.gd")
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Z := preload("res://scripts/law/zulassung.gd")
const Bussgeld := preload("res://scripts/law/bussgeld.gd")
const Texte := preload("res://scripts/law/texte.gd")
const Jagd := preload("res://scripts/life/police_jagd.gd")
const Funk := preload("res://scripts/life/police_funk.gd")
const Merken := preload("res://scripts/life/police_merken.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Kraftrad := preload("res://scripts/life/police_kraftrad.gd")
const Teilen := preload("res://scripts/life/police_teilen.gd")
const ZuFuss := preload("res://scripts/life/police_fuss.gd")
const Dienst := preload("res://scripts/life/police_dienst.gd")
const Stelle := preload("res://scripts/life/police_stelle.gd")
const Anruf := preload("res://scripts/life/police_anruf.gd")
const Nachsuche := preload("res://scripts/life/polizei_nachsuche.gd"); const Kontrolle := preload("res://scripts/life/polizei_kontrolle.gd"); const Festnahme := preload("res://scripts/life/polizei_festnahme.gd")
enum Ph {STREIFE, ANHALTEN, VERFOLGUNG, SUCHE, KONTROLLE}
const PH_NAME := ["streife", "anhalten", "verfolgung", "suche", "kontrolle"]

# --- Stellschrauben -----------------------------------------------------------------------------------------------------------
## max = hoechste Stufe · ort/land = Hoechsttempo m/s · suche = Sekunden ausser Sicht bis zum Aufgeben · sicht = Meter bei Tag, fern = so viel weiter schauen sie im Einsatz
## davor = nach so vielen Sekunden Jagd fangen sie an, zu ueberholen und dich auszubremsen · allein = so viel laenger darfst du stehen, wenn erst eine Streife bei dir ist
## gewinn = Aufmerksamkeit steigt schneller · mahnen = so oft gibt es erst eine Lichthupe · routine = Kontrolle ganz ohne Grund je Begegnung · muede = nach so vielen Sekunden Jagd kommt niemand Neues mehr und sie suchen nur noch halb so lang · je_stufe = Sekunden je Stufe · wagen = so viele hoechstens
const HAERTE := {
	locker = {max = 3, ort = 16.6, land = 21.0, suche = 38.0, gewinn = 0.8, sicht = 45.0, fern = 1.4, je_stufe = 52.0, wagen = 2, davor = 100.0, allein = 2.2, frist = 10.0, mahnen = 2, eng = 7.0, routine = 0.0, dran = 5.0, spur = 100.0, muede = 240.0},
	normal = {max = 5, ort = 22.0, land = 31.0, suche = 105.0, gewinn = 1.15, sicht = 54.0, fern = 1.9, je_stufe = 32.0, wagen = 4, davor = 85.0, allein = 1.9, frist = 7.0, mahnen = 1, eng = 5.5, routine = 0.0, dran = 10.0, spur = 170.0, muede = 360.0},
	hart = {max = 5, ort = 27.0, land = 40.0, suche = 105.0, gewinn = 1.5, sicht = 58.0, fern = 2.4, je_stufe = 21.0, wagen = 4, davor = 35.0, allein = 1.3, frist = 5.0, mahnen = 1, eng = 5.5, routine = 0.02, dran = 10.0, spur = 170.0, muede = 420.0}}
## SPUR HALTEN: Biegt er ab, ist er gleich hinter dem naechsten Haus. Echte Polizisten haben gesehen, wo er abgebogen ist, und hoeren den Motor: So lange ausser Sicht (dran, Sekunden) und so nah (spur, Meter) bleiben sie ihm auf der Strasse auf den Fersen.
## Bis 0.2.2 fing nach 2,2 s sofort die Suche an, der Wagen fuhr woanders hin, und ein Moped mit 43 km/h war nach einer Ecke weg. Wer von der Strasse in einen Hof oder Weg faehrt, den verlieren sie wie bisher.
func spur_heiss() -> bool: return _spur_t > 0.0
var _spur_t := 0.0
const KEGEL_JAGD := 100.0                      ## im Einsatz schauen beide Beamte, auch zur Seite
const SPIEGEL := 18.0                          ## so weit hinter sich sehen sie im Spiegel
## Papiere und Bauzustand: Chance je Begegnung, dass sie deshalb anhalten (abgeschraubte Teile: ein Viertel der Chance am Teil)
const AUFFALL := {kennzeichen = 0.09, anmeldung = 0.03, ablauf = 0.04, umbau = 0.05}
const PAPIERE := ["kennzeichen", "anmeldung", "ablauf", "umbau", "blinker", "blick_blinker", "spiegel", "ruecklicht", "lesbar", "hupe", "spoiler", "gefaelscht"]
const GUCKT := 0.16                            ## ab hier schauen sie dir hinterher
const MAHNEN := 0.60                           ## ab hier Lichthupe (bei schlimmen Sachen gleich anhalten)
const MAHN_ZEIT := 3.5                         ## so lange hast du danach Zeit
const SPRUNG := {1: 0.25, 2: 0.45, 3: 0.95}    ## einmalige Ereignisse: rote Ampel, Vorfahrt, Rempler
const KEGEL := 55.0                            ## halber Sichtwinkel in Grad (zusammen 110)
const NAH := 7.0                               ## so nah merken sie auch etwas neben sich (Spiegel, Ohren)
const VERLAUF := {1: 0.20, 2: 0.40, 3: 0.62}   ## Verdacht je Sekunde nach Schwere, aus der Naehe
const ABBAU := 0.12                            ## Verdacht je Sekunde zurueck
const NEUGIER := 0.30                          ## ab hier drehen sie um und schauen genauer hin
const BLICK_NEU := 45.0                        ## so lange ausser Sicht = neue Begegnung, dann wird neu gewuerfelt, ob ihnen Teile oder Papiere auffallen
const NAECHSTE := [0.0, 0.0, 0.7, 2.4, 4.6]    ## Druck in je_stufe-Einheiten bis zur naechsten Stufe
const EIGENE := {slalom = "Du fährst Schlangenlinien.", umgedreht = "Du drehst um, sobald du uns siehst.", boeller = "Hier hat es gerade geknallt.", beleidigung = "Das Handzeichen haben wir gesehen.", wieder = "Du bist vorhin vor uns abgehauen."}
const HALT_KMH := 5.0
const HALT_S := 3.0
## Runden durchs Dorf (Wegpunkte x, z); "park" = Halt am Strassenrand
const RUNDEN := [
	{name = "Dorfrunde", p = [[17, 1092], [15, 975], [0, 804], [-93, 509], [-124, 448], [-266, 325], [-566, 245], [-656, 333], [-637, 484], [-458, 610], [-376, 752], [-310, 889], [-121, 969], [15, 975]]},
	{name = "Ostrunde", p = [[17, 1092], [59, 1127], [241, 1004], [509, 877], [597, 845], [591, 806], [444, 704], [334, 640], [224, 569], [63, 464], [-93, 509], [0, 804], [15, 975]]},
	{name = "Altstadt", p = [[15, 975], [-121, 969], [-190, 974], [-160, 757], [0, 804], [15, 975]]},
	{name = "Schule", p = [[-121, 969], [-190, 974], [-160, 757], [-198, 750], [-291, 741], [-310, 889], [-359, 941], [-473, 901], [-499, 750], [-458, 610], [-376, 752], [-310, 889], [-121, 969]]},
	{name = "Gewerbegebiet", p = [[-124, 448], [-104, 135], [172, -645], [356, -1141], [464, -1142], [470, -1157], [374, -1183], [361, -1185], [172, -645], [-104, 135], [-124, 448], [0, 804], [15, 975]]},
	{name = "Suedrunde", p = [[15, 975], [-125, 1059], [-273, 966], [-190, 974], [15, 975]]},
	{name = "Grabenrunde", p = [[15, 975], [35, 939], [262, 945], [286, 878], [233, 745], [133, 796], [19, 857], [15, 975]]},
	{name = "Wohngebiet", p = [[0, 804], [-93, 509], [8, 449], [252, 505], [414, 605], [434, 707], [591, 806], [597, 845], [391, 930], [59, 1127], [15, 975]]}]
## [Name, x, z, Sekunden]. Nur an der Hauptstrasse: Sie ist 9,5 m breit, neben dem Wagen am Rand bleiben 2,9 m der eigenen Spur frei. Marktplatz, Pforzheimer und Schulstrasse sind 5 bis 7 m breit, dort stand er im Weg.
const PLAETZE := [["hauptstrasse_oben", 36.0, 903.0, 60.0], ["hauptstrasse", 6.0, 822.0, 45.0], ["hauptstrasse_mitte", -21.0, 706.0, 50.0], ["hauptstrasse_unten", -46.0, 620.0, 55.0]]

var netz: Netz; var netz_krad: Netz          ## netz_krad kennt dazu Fusswege und Pfade
var wagen: Array[Wagen] = []
var phase := Ph.STREIFE
var stufe := 0
var verdacht := 0.0
var akte: Array[Dictionary] = []
var haerte := "locker"
var hw: Dictionary = HAERTE.locker
var sieht := false                             ## sieht gerade eine Streife das Moped?
var ausser_sicht := 0.0
var letzte := {pos = Vector2.ZERO, vel = Vector2.ZERO, y = 0.0}
var ctx := {}                                  ## letzter Kontext des Mopeds (auch fuer die Anzeige)
var statistik := {begegnungen = 0, verfolgungen = 0, kontrollen = 0, verloren = 0, sekunden = 0.0, anhalten = 0}
var bilder := true                             ## Modell, Licht, Beamter (Tests: aus)
var _welt: Node = null
var _erster: Wagen = null                      ## fuehrt die Kontrolle oder Verfolgung an
var _t := 0.0; var _t10 := 0.0; var _t5 := 0.0; var _t1 := 0.0
var _halt_t := 0.0; var _eng_t := 0.0; var _nah_n := 0; var _frist := 0.0; var _jagd_t := 0.0; var _wm := 0.0; var _ruhe := 0.0; var _ohne := 9.0; var _funk_t := -99.0; var _kt := 0.0; var _kschritt := 0
var _gemeldet := 0.0; var _limit_alt := [0.0, 0.0]; var _nacht := false; var _stunde := 15.0; var _wetter := 1.0; var _gesehen_alt := {}
var _strahl := PhysicsRayQueryParameters3D.new()
var _extern: Array[Dictionary] = []
var _warten := 0.0                             ## vor dem Versteck warten
var _ergebnis := {}
var _blick := {}                               ## diese Begegnung: routine = halten sie auch ohne Fahrfehler an?
var zustand := "ruhe"; var _zustand_t := 0.0; var _mahnungen := 0; var _mahn_t := 0.0; var _nah_t := 0.0; var _grund := {}; var _unfall := {}; var _hoert := false; var _beinah: Array[Dictionary] = []; var _fi := 0; var _tipp := false; var _anz := 0.0
var _spruch := false; var fuss := false; var _papier: Array[Dictionary] = []          ## Maengel an Papieren und Bauzustand, die man gerade sehen koennte
var zuf := ZuFuss.new(self); var jagd: Jagd; var teilen := Teilen.new(self); var merken := Merken.new(); var reserve: Array[Wagen] = []       ## reserve: fertig gebaute Wagen auf der Wache
var dienst := Dienst.new(self); var stelle := Stelle.new(self)
var anruf := Anruf.new(self)                   ## nach dem 50-g-Boeller kommt jemand nachsehen (shop/boeller.gd)
var nachsuche := Nachsuche.new(self)          ## nach dem Abhaengen fahren sie noch eine Weile ohne Blaulicht herum
var us := 0.0                                  ## Rechenzeit des letzten Takts (Mikrosekunden, zum Messen)
var _um := {}; var _knall := {}; var _lag := false; var _stuerze := 0; var _ruf := 0; var _gier := PackedFloat32Array(); var _ve_alt := Vector2.ZERO; var _zick := 0.0; var _zick_v := 0.0; var _druck := 0.0
var _platz_an := {}                            ## Runde -> Parkplaetze am Weg

func _init() -> void: name = "Polizei"

func build(world: Node) -> void:
	var m := process_mode; process_mode = Node.PROCESS_MODE_DISABLED; await setup(world); process_mode = m; dienst.start()          # setup() macht zwischendurch Pausen fuers Ladebild (nur im Spiel): solange laeuft hier noch nichts
##          # im Spiel: Dienstplan. setup() allein (Pruefstaende): zwei Wagen dauernd auf Streife
func setup(welt: Node) -> void:
	const ZL := preload("res://scripts/core/zeitlinie.gd"); _welt = welt; Netz.Kram.setup(welt.sys.get("props") if welt and welt.get("sys") is Dictionary else null); netz = Netz.new(); var b: Node = welt.sys.get("ground") if welt and welt.get("sys") is Dictionary else null
	netz.boden = b if b and b.has_method("ground_y") else null; await ZL.atmen(self); netz_krad = Netz.new(true); netz_krad.boden = netz.boden
	Events.time_changed.connect(_zeit); Events.weather_changed.connect(func(k: String) -> void: _wetter = {regen = .8, gewitter = .7, nebel = .5}.get(k, 1.0); for w in wagen: w.set_meta("nass", 1.0 if k in ["regen", "gewitter"] else 0.0))
	Events.speed_camera.connect(func(kmh: float, limit: float, _f: int) -> void: melden("tempo", "%d km/h zu schnell" % roundi(kmh - 3.0 - limit), 3 if kmh - limit > 43.0 else 2, kmh - 3.0 - limit, {limit = limit, kmh = kmh}))
	await ZL.atmen(self); ZL.notiz("Polizei Wagen"); _einstellung(); _zeit(float(Game.state.get("hour", 15.0)))
	_wagen_neu(0, Vector2(-77, 975), 2); _wagen_neu(1, Vector2(0, 804), 0)
	wagen[1].set_meta("park", Vector2(PLAETZE[0][1], PLAETZE[0][2])); wagen[1].set_meta("park_t", 45.0)                       # einer haelt am Anfang oben an der Hauptstrasse
	jagd = Jagd.new(self)
	for n in range(2, 4): await ZL.atmen(self); ZL.notiz("Polizei Reserve %d" % n); var w := _wagen_neu(n, Vector2(0, 804), 0, n == 3); wagen.erase(w); reserve.append(w); w.fern = true; w.parken = true; w.collision_layer = 0; w.visible = false       # beim Laden bauen, damit es mitten in der Jagd nicht ruckelt

func _wagen_neu(n: int, ort: Vector2, runde: int, kraftrad := false) -> Wagen:
	var w: Wagen = Kraftrad.new() if kraftrad else Wagen.new(); w.netz = netz_krad if kraftrad else netz; w.nr = n; w.name = "Streife%d" % (n + 1); add_child(w); wagen.append(w)
	w.set_meta("vorrat", PackedInt64Array()); w.set_meta("auftrag", "streife"); w.set_meta("runde", runde); w.set_meta("i", 0); w.set_meta("park_t", 0.0); w.set_meta("sieht", false); w.set_meta("abstand", 999.0)
	_aufsetzen(w, ort)
	if bilder and kraftrad: var ok: Node3D = load("res://scripts/life/police_kraftrad_optik.gd").new(); ok.name = "Optik"; w.add_child(ok); ok.setup(w)
	elif bilder and ResourceLoader.exists("res://scripts/life/police_optik.gd"):
		var o: Node3D = load("res://scripts/life/police_optik.gd").new(); o.name = "Optik"; w.add_child(o); o.setup(w); w.set_meta("optik", o)
	return w

static func _optik(w: Wagen) -> Node: return w.get_meta("optik") if w and w.has_meta("optik") else null

## Wagen auf die Strasse nahe "ort" stellen und losschicken
func _aufsetzen(w: Wagen, ort: Vector2) -> void:
	if stelle.w == w: stelle.weg(); if _optik(w): _optik(w).sofort_rein()          # eine Mission holt ihn sich
	var a := netz.knoten(ort); w.linie = null; w.set_meta("vorrat", PackedInt64Array()); w.set_meta("start", a); w.set_meta("i", 0); w.parken = false; w.halt_bei = Vector2.INF; _tour(w, true)

func _zeit(st: float) -> void: _stunde = fposmod(st, 24.0); _nacht = _stunde < 6.3 or _stunde > 20.0
func aktiv() -> bool: return phase != Ph.STREIFE
func _einstellung() -> void:
	var n := str(Game.regel("polizei"))
	if not HAERTE.has(n) and n != "aus": n = "locker"
	if n == haerte: return
	haerte = n; hw = HAERTE.get(n, HAERTE.locker)
	if n == "aus" and phase != Ph.KONTROLLE: _ende()
	stufe = mini(stufe, int(hw.max))

# ================================================================ Spieler
func _moped() -> Node3D:
	var b := Game.player
	if b == null or not is_instance_valid(b) or not b.is_inside_tree() or Game.in_menu or b.get("st") == null or b.get("remote") == true: return null
	if b.is_in_group("unantastbar") or is_instance_valid(Game.fuss) and Game.fuss.is_in_group("unantastbar") or Game.has_method("faehrt_mit") and bool(Game.call("faehrt_mit")): return null          # Kulisse, Szene oder hinten drauf bei jemand anderem: Gesucht wird nie der Mitfahrer
	fuss = Game.has_method("zu_fuss") and bool(Game.call("zu_fuss"))                         # abgestiegen (Vollversion): Wer nichts getan hat, ist fuer sie ein Fussgaenger. In der Jagd laufen sie ihm nach
	if fuss:
		if phase == Ph.STREIFE and not anruf.gesucht(): return null
		var f: Variant = Game.call("ich"); if f is Node3D and (f as Node3D).is_inside_tree() and f.get("st") != null: return f
	return b
func _ort(b: Node3D) -> Vector2: return Vector2(b.global_position.x, b.global_position.z)

# ================================================================ Takt
func _physics_process(dt: float) -> void: takt(dt)

func takt(dt: float) -> void: var t0 := Time.get_ticks_usec(); _takt(dt); us = float(Time.get_ticks_usec() - t0)
func _takt(dt: float) -> void:
	if netz == null: return
	_t += dt; _t10 += dt; _t5 += dt; _t1 += dt; statistik.sekunden += dt; var b0 := _moped()
	if _t1 >= 1.0:
		_t1 = 0.0; if teilen.net == null and is_inside_tree(): teilen.verbinde(get_tree().get_first_node_in_group("net"))
		_einstellung(); _naehe(); _pflegen(); if not teilen.gast(): dienst.takt(b0)
	var b := b0; zuf.takt(dt); anruf.takt(dt); if not teilen.gast(): nachsuche.takt(dt)
	if teilen.gast():                                              # ein anderer Rechner lenkt die Wagen, hier wird nur geschaut und gezeigt
		if phase != Ph.STREIFE: _ende()
		teilen.takt_gast(dt); if _t10 >= 0.1: _wahrnehmen(b, _t10); _t10 = 0.0
		return
	if _t10 >= 0.1: _wahrnehmen(b, _t10); _t10 = 0.0
	if b == null and phase != Ph.STREIFE: _ende()
	_regie(b, dt)
	if phase == Ph.VERFOLGUNG or phase == Ph.SUCHE: jagd.takt(b, dt)
	if phase == Ph.VERFOLGUNG or phase == Ph.SUCHE: dienst.anfahrt(dt)
	stelle.takt(b, dt)
	if not wagen.is_empty() and _t5 >= 0.2 / wagen.size():                                  # reihum, damit nie zwei Wege im selben Schritt gesucht werden
		_t5 = 0.0; _fi = (_fi + 1) % wagen.size(); _fuehren(b, wagen[_fi])
		if not wagen[_fi].fern: _umfeld(wagen[_fi])
	for w in wagen: w.takt(dt)
	teilen.takt(dt)

# ---------------------------------------------------------------- Wahrnehmen
func sichtweite(b: Node3D, w: Wagen) -> float:
	var x: float = float(hw.sicht) * _wetter
	if _nacht: x *= 0.92 if b.st.headlight else 0.62
	if phase in [Ph.VERFOLGUNG, Ph.SUCHE, Ph.ANHALTEN]: x *= float(hw.fern)
	if fuss: x *= 0.3 if phase == Ph.SUCHE else 0.6                                        # gesucht wird ein Moped: zu Fuss geht man leichter unter
	return x

## Sieht dieser Wagen das Moped? Kegel, Entfernung und ein echter Strahl vom Auge des Fahrers.
func sieht_es(w: Wagen, b: Node3D) -> bool:
	if w.fern: return false
	var m := _ort(b); var rel := m - w.mitte(); var d := rel.length()
	if d > sichtweite(b, w) or absf(b.global_position.y - w.y) > 14.0: return false
	var winkel := absf(w.h.angle_to(rel))
	if d > (26.0 if fuss and phase == Ph.ANHALTEN else NAH) and not (stelle.w == w and stelle.steht()) and winkel > deg_to_rad(KEGEL if phase == Ph.STREIFE else KEGEL_JAGD) and not (d < SPIEGEL and winkel > 2.62): return false          # dazu der Blick in den Spiegel
	var raum := get_world_3d().direct_space_state; _strahl.collision_mask = 1 | 2 | 8; var aus: Array[RID] = [w.get_rid()]
	if b is CollisionObject3D: aus.append((b as CollisionObject3D).get_rid())
	_strahl.exclude = aus; _strahl.from = w.auge()
	for hoch: float in [1.45, 0.8]:
		_strahl.to = b.global_position + Vector3.UP * hoch
		if raum.intersect_ray(_strahl).is_empty(): return true
	return false
func freier_strahl(w: Wagen, b: Node3D) -> bool:
	_strahl.collision_mask = 2; _strahl.exclude = []; _strahl.from = w.auge(); _strahl.to = b.global_position + Vector3.UP; return get_world_3d().direct_space_state.intersect_ray(_strahl).is_empty()

## Wie laut ist das Moped gerade (0..1,6)? Leerlauf 0,2 · Serie Vollgas 0,7 · offener Auspuff 1,1 · Strom fast nichts. Wer es genauer weiss, setzt am Moped set_meta("laut", x).
func lautstaerke(b: Node3D) -> float:
	if fuss: return 0.0
	var st: RefCounted = b.st; var x := 0.7
	if b.has_meta("laut"): x = float(b.get_meta("laut"))
	elif st.get("elektro") == true: x = 0.12
	elif Game.state.bikes.has(Game.state.current) and Z.pruefe(Game.state.bikes[Game.state.current]).laut: x = 1.1
	return x * (0.28 + 0.5 * clampf(float(st.throttle), 0.0, 1.0) + 0.3 * clampf(float(st.rpm) / maxf(float(st.rpm_max), 1000.0), 0.0, 1.0))

func _wahrnehmen(b: Node3D, dt: float) -> void:
	sieht = false; _ruhe = maxf(0.0, _ruhe - dt); _mahn_t = maxf(0.0, _mahn_t - dt); _zustand_t += dt
	if b == null or haerte == "aus":
		_extern.clear(); _unfall = {}; _beinah.clear(); _mahnungen = 0
		if verdacht > 0.0 or _spruch or _anz > 0.0: verdacht = 0.0; akte.clear(); _spruch = false; _zeig(0.0)
		if phase == Ph.STREIFE: _zustand("ruhe")
		return
	var st: RefCounted = b.st; var m := _ort(b); var ve := Vector2(st.velocity.x, st.velocity.z); var tempo := ve.length(); var naechst := 999.0; var hoerbar := 999.0; var wer: Wagen = null; var ohr: Wagen = null
	for w in wagen:
		var d := m.distance_to(w.mitte()); var s := sieht_es(w, b); w.set_meta("abstand", d); w.set_meta("sieht", s)
		if not w.fern and d < hoerbar: hoerbar = d; ohr = w
		if s: sieht = true
		if s: naechst = minf(naechst, d); wer = w if wer == null or _wert(w, m, ve) < _wert(wer, m, ve) else wer
		if s and not _gesehen_alt.get(w.nr, false): statistik.begegnungen += 1
		if d > 90.0 or s: _gesehen_alt[w.nr] = s
	if phase == Ph.STREIFE and (anruf.gesucht() or fuss) and _ruhe <= 0.0 and anruf.schau(b, wer, dt): return
	# Weit weg oder abseits der Strasse verlieren sie dich schneller
	if sieht: _hin_t = 0.0; letzte = {pos = m, vel = ve, y = b.global_position.y}; ausser_sicht = 0.0; _spur_t = float(hw.dran) if phase in [Ph.VERFOLGUNG, Ph.SUCHE] and not fuss else 0.0
	elif _spur_t > 0.0 and not fuss and hoerbar < float(hw.spur) and tempo > 3.0 and ctx.get("strasse", true) and phase == Ph.VERFOLGUNG:
		_spur_t -= dt; ausser_sicht += dt; letzte = {pos = m, vel = ve, y = b.global_position.y}
	elif fuss: ausser_sicht += dt; _spur_t = 0.0
	elif _hin_t > 0.0 and phase in [Ph.VERFOLGUNG, Ph.SUCHE]: _hin_t -= dt; ausser_sicht = minf(ausser_sicht + dt, 1.5); letzte = {pos = m, vel = ve, y = b.global_position.y}          # bestellte Jagd: bis sie da sind, sagt ihnen einer, wo er faehrt
	else: _spur_t = 0.0; var eile: float = {locker = 0.10, normal = 0.08, hart = 0.04}.get(haerte, 0.1); ausser_sicht += dt * (1.0 + (eile if hoerbar > 110.0 else 0.0) + (eile if not ctx.get("strasse", true) else 0.0))
	if ausser_sicht > BLICK_NEU and phase == Ph.STREIFE: _blick.clear(); _nah_t = 0.0
	if zustand == "verloren" and _zustand_t > 5.0: _zustand("ruhe")
	_wm = _wm + absf(st.speed) * dt if st.wheelie else 0.0
	_unfallwache(m, tempo, dt); _beinahe(m, ve, dt)
	if phase == Ph.STREIFE: _auffaellig(b, wer, m, ve, naechst, hoerbar, ohr, dt)
	if merken.schau(b, sieht and phase == Ph.STREIFE and _ruhe <= 0.0, naechst, dt) and wer: _erkannt(wer); return
	if phase == Ph.STREIFE and hoerbar > 150.0 and verdacht <= 0.0 and _extern.is_empty(): _zeig(0.0); return         # niemand in der Naehe: nichts zu rechnen
	# Verstoesse laufend mitrechnen (die Zeitfilter brauchen das), gewertet wird nur Gesehenes
	ctx = netz.kontext(m, ve.normalized() if tempo > 2.0 else Vector2.ZERO); _fahrkontext(st)
	_limit_alt = [maxf(float(ctx.limit) if ctx.limit > 0.0 else 0.0, _limit_alt[0] - 6.0 * dt), 0.0]                 # hinter dem Schild noch etwas ausrollen lassen
	var c := {limit = maxf(ctx.limit, _limit_alt[0]) if ctx.limit > 0.0 else 0.0, nacht = _nacht, strasse = ctx.strasse, gehweg = ctx.gehweg, gegenrichtung = ctx.gegenrichtung, gegenspur = ctx.gegenspur, wiese = ctx.wiese, wheelie_meter = _wm, dt = dt, schonfrist = haerte != "hart"}
	var liste: Array = Z.verstoss(st, c)
	if phase == Ph.KONTROLLE: return
	_papier.assign(liste.filter(func(x: Dictionary) -> bool: return x.id in PAPIERE and float(x.sicht) >= 15.0))
	var schwer := 0; var sprung := 0.0; var neu: Array[Dictionary] = []; var papier: Array[Dictionary] = []
	for x: Dictionary in liste:
		if x.id in PAPIERE: papier.append(x)
		elif sieht and _ruhe <= 0.0 and float(x.sicht) >= naechst: neu.append(x); schwer = maxi(schwer, int(x.schwere))
	var i := 0
	while i < _extern.size():                                      # einmalige Ereignisse: gesehen oder (Blech scheppert) gehoert
		var x := _extern[i]; x.t = float(x.t) - dt; var da: bool = sieht and naechst < 60.0 or x.id == "rempler" and hoerbar < 40.0
		if da and _ruhe <= 0.0: neu.append(x); sprung += float(SPRUNG[clampi(int(x.schwere), 1, 3)]); schwer = maxi(schwer, int(x.schwere)); wer = ohr if wer == null else wer
		if da or float(x.t) <= 0.0: _extern.remove_at(i)
		else: i += 1
	for x in neu: if phase == Ph.STREIFE and _mahn_t <= 0.0 and not x.has("t") and not akte.any(func(y: Dictionary) -> bool: return y.id == x.id): sprung += float(SPRUNG[3 if _schlimm(x) else clampi(int(x.schwere), 1, 3)]) * 0.5       # frisch aufgefallen: sofort aufmerksam
	if not neu.is_empty(): akte = Bussgeld.sammeln(akte, neu)
	if phase == Ph.STREIFE:
		var fak := float(hw.gewinn) * clampf(1.2 - naechst / 75.0, 0.55, 1.1)
		if sieht and naechst < 30.0 and _ruhe <= 0.0:
			_nah_t += dt
			if _nah_t > 1.5 and not _blick.has("routine"): _blick.routine = randf() < _routine(papier)
		if schwer > 0:
			_ohne = 0.0
			if _mahn_t <= 0.0 or schwer >= 3 or sprung > 0.0:             # nach der Ermahnung kurz Zeit lassen
				verdacht = minf(1.0, verdacht + (sprung * float(hw.gewinn) if sprung > 0.0 else float(VERLAUF[schwer]) * fak * (1.0 + 0.15 * (neu.size() - 1)) * (1.0 + 0.06 * papier.size()) * dt))
			_reagieren(wer, m.distance_to(wer.mitte()) if wer else 99.0, false)
		elif sieht and _ruhe <= 0.0 and bool(_blick.get("routine", false)):
			_ohne = 0.0; verdacht = minf(1.0, verdacht + 0.22 * dt); akte = Bussgeld.sammeln(akte, papier.filter(func(x: Dictionary) -> bool: return float(x.sicht) >= 15.0)); _reagieren(wer, naechst, true)
		else:
			_ohne += dt
			if _ohne > 0.8 and verdacht > 0.0:
				verdacht = maxf(0.0, verdacht - ABBAU * (1.25 if sieht else 1.0) * dt)                              # sauber fahren baut ab, vor ihren Augen am schnellsten
				if verdacht <= 0.0: akte.clear(); _spruch = false; _erster = null; _blick.erase("sonst"); if zustand != "verloren": _zustand("ruhe")
			if _ohne > 60.0: _mahnungen = 0
	# Anzeige: Auge auf, solange jemand hinschaut; bei der Suche laeuft der Balken leer
	var z := verdacht
	if phase == Ph.STREIFE: z = maxf(verdacht, 0.06) if sieht and naechst < 60.0 else verdacht
	elif phase == Ph.SUCHE or phase == Ph.VERFOLGUNG: z = clampf(1.0 - ausser_sicht / (zuf.suchzeit() * (0.5 if muede() else 1.0)), 0.05, 1.0)
	else: z = 1.0
	_zeig(z)

func _zeig(z: float) -> void:
	if z > 0.0 or _anz > 0.0: Events.police_seen.emit(z)
	_anz = z

# ---------------------------------------------------------------- Was sonst noch auffaellt
## Umdrehen vor der Streife, Schlangenlinien, lauter Auspuff um die Ecke. Laeuft 10-mal je Sekunde
func _auffaellig(b: Node3D, wer: Wagen, m: Vector2, ve: Vector2, naechst: float, hoerbar: float, ohr: Wagen, dt: float) -> void:
	var v := ve.length()
	if sieht and wer and naechst < 80.0 and v > 5.0 and ve.dot(wer.mitte() - m) > 0.55 * v * naechst: _um = {t = 4.0, ri = ve / v, w = wer}      # faehrt auf sie zu
	elif not _um.is_empty():
		_um.t = float(_um.t) - dt
		if float(_um.t) <= 0.0: _um = {}
		elif v > 3.5 and ve.dot(_um.ri) < -0.7 * v and _ruhe <= 0.0:
			var w: Wagen = _um.w; _um = {}
			if not w.fern and w.mitte().distance_to(m) < 95.0 and randf() < float({locker = 0.4, normal = 0.8, hart = 1.0}.get(haerte, 0.5)):
				verdacht = maxf(verdacht, 0.55); _ohne = 0.0; _erster = w; _blick.routine = true; letzte = {pos = m, vel = ve, y = b.global_position.y}; akte = Bussgeld.sammeln(akte, [{id = "umgedreht", text = "Vor der Streife umgedreht", schwere = 1, wert = 0.0, sicht = 80.0}]); jagd.sage("umgedreht", w, 4.0); _zustand("guckt", {wagen = w, grund = grund()}); w.set_meta("blip", true)
	# Schlangenlinien: Gierrichtung wechselt oft
	var g := _ve_alt.angle_to(ve) / maxf(dt, 0.01) if v > 5.0 and _ve_alt.length() > 5.0 else 0.0; _ve_alt = ve; _zick = maxf(0.0, _zick - dt * 0.45)
	if absf(g) > 0.4 and signf(g) != signf(_zick_v): _zick_v = g; _zick += 1.0
	if _zick >= 4.0 and sieht and naechst < 70.0 and v > 6.0: _zick = 1.5; melden("slalom", "Schlangenlinien", 1 if haerte == "locker" else 2); if not _extern.is_empty(): _extern[-1].t = 2.6
	# Lauter Auspuff: sie hoeren dich, bevor sie dich sehen, und schauen nach
	if not sieht and _ruhe <= 0.0 and ohr and hoerbar < 70.0 and v > 3.0:
		var laut := lautstaerke(b)
		if laut > 0.72 and hoerbar < 62.0 * laut: verdacht = minf(maxf(verdacht, NEUGIER + 0.05), verdacht + 0.10 * dt * float(hw.gewinn)); _ohne = 0.0; if verdacht > NEUGIER: _erster = ohr; letzte = {pos = m + Vector2.from_angle(randf() * TAU) * hoerbar * 0.2, vel = ve, y = b.global_position.y}
	if not _knall.is_empty() and v >= 0.0 and sieht and float(_knall.t) < 25.0 and m.distance_to(_knall.ort) < 26.0 and _ruhe <= 0.0: melden("boeller", "Böller gezündet", 1 if haerte == "locker" else 2); _knall = {}

## Boeller oder Fehlzuendung: die naechste freie Streife faehrt hin und sieht nach
func knall(ort: Vector3, laut := 1.0) -> void:
	if haerte == "aus" or phase != Ph.STREIFE: return
	var q := Vector2(ort.x, ort.z); var best: Wagen = null; var bd := 210.0 * laut          # nur wer wirklich in der Naehe ist, hoert es
	for w in wagen: var d := w.mitte().distance_to(q); if not w.fern and w != stelle.w and d < bd: bd = d; best = w
	if best: _knall = {ort = q, w = best, t = 0.0, da = 0.0}; best.parken = false; best.halt_bei = Vector2.INF; jagd.sage("knall", best, 4.0, jagd.d.name_bei(q, Vector2.RIGHT), true)
func geste(_art := "") -> void: melden("beleidigung", "Beleidigende Geste", 1)

## Der von vorhin: gleiches Moped, gleiche Kleidung, gleiche Farbe. Ohne Ermahnung anhalten
func _erkannt(w: Wagen) -> void:
	akte = Bussgeld.sammeln(merken.akte, [{id = "wieder", text = "Vorhin abgehauen", schwere = 3, wert = 0.0, sicht = 60.0}]); merken.vergessen(); _nochmal = nachsuche.an; nachsuche.aus(); statistik.erkannt = int(statistik.get("erkannt", 0)) + 1; jagd.sage("erkannt", w, 4.0, "", true); _anhalten(w)
func vergessen() -> void: merken.vergessen(); _knall = {}; _um = {}; _zick = 0.0

## Gegenspur und Wiese (Spurnetz vom Verkehr, Untergrund vom Moped)
func _fahrkontext(st: RefCounted) -> void:
	ctx.gegenspur = false; ctx.wiese = not ctx.strasse and not ctx.gehweg and not ctx.feld and str(st.surface_r) in ["grass", "forest"] and bool(st.contact_r)
	var fu: Variant = Game.get("fuss"); ctx.helm = not (fu is Node3D and is_instance_valid(fu) and fu.get("sitz") != null and not fu.auto and fu.sitz.get("helm_liegt") != null)          # nur der Fahrer; im Auto braucht er keinen
	if _leben == null: _leben = get_parent()
	if _leben == null: return
	var v: Object = _leben.get("verkehr")
	if v and v.get("_ich") != null: ctx.gegenspur = float(v._ich.falsch) > 0.1

## Ein Fussgaenger springt gerade zur Seite. Das zaehlt nur, wenn der Spieler selbst auf ihn zufaehrt (kein Auto, kein Mitspieler) UND danach wirklich knapp dort vorbeikommt, wo der Fussgaenger stand.
## Wer steht, bremst, ausweicht oder nur um die Kurve faehrt, hat nichts falsch gemacht.
const SPRUNG_KNAPP := 0.95; const SPRUNG_ZEIT := 1.8       # m neben der Mitte des Mopeds (Lenker und Schulter brauchen schon 0,6); s
func _gesprungen() -> void:
	var l := get_parent(); var v: Object = l.get("verkehr") if l else null; var pa: Object = l.get("passanten") if l else null
	if v == null or pa == null or v.raeder.is_empty() or v.hindernisse.is_empty() or not v.raeder[0].ich: return
	var h: Array = v.hindernisse[0]                              # erstes Hindernis = erstes Moped = der Spieler
	for f: RefCounted in pa.leute:
		if f.st == pa.SPRUNG and f.t == 0.0 and pa._nah_dran(f.spr_v, h[0], h[1], 1.25, float(h[3]) - f.p.y) != Vector2.ZERO: _beinah.append({ort = f.spr_v, t = SPRUNG_ZEIT})
func _beinahe(m: Vector2, ve: Vector2, dt: float) -> void:
	var i := _beinah.size() - 1
	while i >= 0:
		var x := _beinah[i]; x.t = float(x.t) - dt; var knapp := ve.length() > 3.0 and Geometry2D.get_closest_point_to_segment(x.ort, m - ve * dt, m).distance_to(x.ort) < SPRUNG_KNAPP
		if knapp: melden("gefaehrdet", "Fast jemanden angefahren", 2)
		if knapp or float(x.t) <= 0.0: _beinah.remove_at(i)
		i -= 1

## Nach einem Rempler anhalten ist in Ordnung. Wer wegfaehrt, faellt spaeter mit Fahrerflucht auf.
func _unfallwache(m: Vector2, tempo: float, dt: float) -> void:
	if _unfall.is_empty(): return
	_unfall.t += dt; _unfall.halt = float(_unfall.halt) + dt if tempo < 1.0 else 0.0
	if _unfall.halt > 2.5 or _unfall.t > 75.0 or phase != Ph.STREIFE: _unfall = {}
	elif sieht and m.distance_to(_unfall.ort) > 45.0: melden("unfallflucht", "Einfach weitergefahren", 3); _unfall = {}

## Chance, dass sie bei dieser Begegnung auch ohne Fahrfehler anhalten
func _routine(papier: Array[Dictionary]) -> float:
	var p := 0.0
	for x in papier: p += float(AUFFALL.get(x.id, 0.25 * float(x.get("chance", 0.1)))) * (float(x.get("chance", 1.0)) if AUFFALL.has(x.id) else 1.0)
	return minf(p * float(hw.gewinn) + float(hw.routine), 0.3)

## Aufmerksamkeit -> Reaktion: gucken, ermahnen, anhalten
func _reagieren(w: Wagen, d: float, nur_papier: bool) -> void:
	if w == null: return
	if verdacht > NEUGIER: _erster = w
	if verdacht >= GUCKT and zustand in ["ruhe", "verloren"]:
		_zustand("guckt", {wagen = w, grund = grund()}); w.set_meta("blip", true)
		if not _spruch: _spruch = true; _funk("funk_verdacht" if nur_papier else "funk_fahrweise")
	var g := grund(); var offen: bool = not nur_papier and not _schlimm(g) and _mahnungen < int(hw.mahnen)
	if offen and verdacht >= MAHNEN:
		if d < 50.0: _ermahnen(w, g)
		else: verdacht = minf(verdacht, 0.85)                       # zu weit weg: erst naeher heran
	elif verdacht >= 1.0 and not offen: _anhalten(w)

## So schlimm, dass sie ohne Ermahnung anhalten
static func _schlimm(v: Dictionary) -> bool: return int(v.schwere) >= 3 or v.id == "tempo" and float(v.wert) >= 30.0

func _ermahnen(w: Wagen, g: Dictionary) -> void:
	_mahnungen += 1; _mahn_t = MAHN_ZEIT; verdacht = 0.5; statistik.ermahnt = int(statistik.get("ermahnt", 0)) + 1; w.set_meta("lichthupe", 1.1)
	var t := "mahn_" + str(g.id); Events.say.emit("Streife", Texte.hole(t if Texte.T.has(t) else "mahn_sonst", {limit = roundi(float(g.limit)), kmh = roundi(float(g.kmh))}), 3.5); _zustand("ermahnt", {wagen = w, grund = g})

## Der Hauptgrund aus einer Akte: {id, text, satz, schwere, wert, limit, kmh, fahrweise: bool, liste: Array}. satz ist fertig zum Vorlesen.
func grund() -> Dictionary: return grund_von(akte)
static func grund_von(liste: Array) -> Dictionary:
	var best := {}; var bw := -1.0
	for v: Dictionary in liste:
		var g := float(v.get("schwere", 1)) * 10.0 + (0.0 if v.id in PAPIERE else 15.0) + minf(float(v.get("wert", 0.0)), 90.0) * 0.05 - (60.0 if v.id == "flucht" else 0.0)
		if best.is_empty() or g > bw: best = v; bw = g
	if best.is_empty(): best = {id = "routine", text = "Kurze Kontrolle", schwere = 1}
	var o := {id = str(best.id), text = str(best.get("text", "")), schwere = int(best.get("schwere", 1)), wert = float(best.get("wert", 0.0)), limit = float(best.get("limit", 50.0)), kmh = 0.0, fahrweise = not (best.id in PAPIERE or best.id == "routine"), liste = liste.duplicate()}
	o.kmh = float(best.get("kmh", o.limit + o.wert + 3.0)); var topf := "grund_" + str(o.id)
	if o.id == "tempo" and o.limit > 30.0: topf = "grund_tempo_ort"
	if EIGENE.has(o.id): o.satz = EIGENE[o.id]; return o
	o.satz = Texte.hole(topf if Texte.T.has(topf) else "grund_sonst", {kmh = roundi(o.kmh), limit = roundi(o.limit)}); return o

## Was der Verkehr meldet: Vorfahrt genommen, auf der Gegenspur entgegengekommen, bei Rot gefahren
func _vorfall(art: String, _w: RefCounted) -> void:
	match art:
		"vorfahrt": melden("vorfahrt", "Vorfahrt genommen", 2)
		"entgegen": melden("gegenspur", "Auf der Gegenspur", 3)
		"rot": melden("rot", "Bei Rot gefahren", 2)

## Verstoss von aussen (Blitzer, Rempler). Zaehlt, falls in den naechsten Augenblicken eine Streife hinschaut (oder es hoert).
func melden(id: String, text: String, schwere := 2, wert := 0.0, mehr := {}) -> void:
	if haerte == "aus" or phase == Ph.KONTROLLE: return
	if id == "fussgaenger": _gesprungen(); return                # erst pruefen, wer schuld war
	var v := {id = id, text = text, schwere = schwere, sicht = 60.0, wert = wert, t = 0.8}; v.merge(mehr); _extern.append(v)
	if id == "rempler" and _unfall.is_empty() and Game.player and is_instance_valid(Game.player): _unfall = {ort = _ort(Game.player), t = 0.0, halt = 0.0}

## Wie gut kann dieser Wagen das Moped uebernehmen? Kleiner = besser. Wer erst wenden muss, zaehlt weiter weg.
func _wert(w: Wagen, m: Vector2, ve: Vector2) -> float:
	var rel := m - w.mitte(); return rel.length() + (28.0 if w.h.dot(rel) < 0.0 else 0.0) + (26.0 if ve.length() > 2.0 and w.h.dot(ve) < 0.0 else 0.0) + (22.0 if w.wendet != 0 else 0.0) - (jagd.krad_vorteil() if w.krad and phase == Ph.VERFOLGUNG else 0.0)

## Steht ein Kollege viel besser, uebernimmt er; der andere faehrt weiter Streife
func _uebernehmen(b: Node3D) -> void:
	if _erster == null: return
	var m: Vector2 = _ort(b) if sieht else letzte.pos; var ve: Vector2 = letzte.vel; var best := _erster; var wb := _wert(_erster, m, ve) - (0.0 if _erster.steht_quer else 14.0) + (40.0 if not bool(_erster.get_meta("sieht")) else 0.0) + (60.0 if _erster.steht_quer else 0.0)
	for w in wagen: if w != _erster and not w.steht_quer and w.quer.is_empty() and (not w.sonder or phase != Ph.ANHALTEN) and (bool(w.get_meta("sieht")) or w.krad and w.sonder and not w.fern and jagd.krad_vorteil() > 100.0) and _wert(w, m, ve) < wb: best = w; wb = _wert(w, m, ve)
	if best == _erster: return
	var alt := _erster; _erster = best; best.parken = false; best.halt_bei = Vector2.INF
	if phase == Ph.ANHALTEN: _signal(alt, false, false); alt.folge = {}
	_signal(best, true, phase != Ph.SUCHE)

# ================================================================ Regie
func _neu(p: Ph) -> void: phase = p; phase_neu.emit(PH_NAME[p])
## Benannter Zustand fuer HUD, Kontrolle und andere Module
func _zustand(n: String, daten := {}) -> void:
	if n == zustand and n != "ermahnt": return
	zustand = n; _zustand_t = 0.0; zustand_neu.emit(n, daten)
func _stufe(n: int) -> void:
	n = clampi(n, 0, int(hw.max))
	if n != stufe: stufe = n; Events.wanted_changed.emit(n)
func _funk(topf: String, sek := 4.0) -> void:
	if _t - _funk_t < 5.0 and topf != "funk_verloren": return
	_funk_t = _t; Events.say.emit("Funk", Texte.hole(topf), sek)

func _anhalten(w: Wagen, satz := "") -> void:
	if teilen.gast(): teilen.will(w); return
	_erster = w; verdacht = 1.0; _halt_t = 0.0; ausser_sicht = 0.0; _frist = float(hw.frist); _jagd_t = 0.0; _tipp = false; statistik.anhalten += 1; _grund = grund(); _blick.routine = false; _neu(Ph.ANHALTEN); _signal(w, true, true)
	_stufe(1); _zustand("haelt_an", {wagen = w, grund = _grund}); Events.say.emit("Streife", satz if satz != "" else Texte.hole("anhalten"), 4.0); Events.toast.emit("Polizei", ("%s Bleib bitte stehen." if fuss else "%s Fahr bitte rechts ran und halte an.") % _grund.satz, "warn")

func _verfolgen() -> void:
	var oa := _optik(_erster); if fuss and oa and not oa.im_wagen(): oa.einsteigen()          # stand schon draussen und hat nachgesehen
	statistik.verfolgungen += 1; _jagd_t = 0.0; _halt_t = 0.0; _eng_t = 0.0; ausser_sicht = 0.0; akte = Bussgeld.sammeln(akte, [Bussgeld.flucht(1)]); _neu(Ph.VERFOLGUNG); _zustand("verfolgung", {wagen = _erster, grund = _grund}); var wer := Game.ich(); letzte = {pos = _ort(wer), vel = Vector2(wer.st.velocity.x, wer.st.velocity.z), y = wer.global_position.y}; jagd.beginn(); _druck = 0.0; _stuerze = 0; _ruf = 0; _stufe(2); _signal(_erster, true, true); _funk_t = -99.0; jagd.sage("flucht", _erster, 5.0)

## Alles auf Anfang: Blaulicht aus, zurueck auf Streife
func _ende() -> void:
	var war := phase != Ph.STREIFE; dienst.abblasen(); if jagd: jagd.ende()
	if war: teilen.fertig()
	if war: anruf.ende()
	if war and phase == Ph.KONTROLLE:          # abgebrochen (Polizei aus, Moped weg): Beamte gehen zurueck, Eingabe frei
		if _in_szene() and szene.laeuft_noch():
			if teilen.online(): szene.raeume()
			else: szene.abbruch(false)
		if _kschritt < 3: _frei(Game.player)
	zuf.frei(); _knall = {}; _um = {}; verdacht = 0.0; akte.clear(); _spruch = false; _halt_t = 0.0; _warten = 0.0; _kschritt = 0; _mahnungen = 0; _mahn_t = 0.0; _extern.clear(); _unfall = {}; _beinah.clear(); _stufe(0)
	for w in wagen: _signal(w, false, false); w.folge = {}; w.stil = Wagen.STIL.streife; w.tempo_max = 99.0; w.set_meta("auftrag", "streife"); w.set_meta("vorrat", PackedInt64Array())
	_erster = null; _ruhe = 12.0 if war else _ruhe; _sek = 0.0; _hin_t = 0.0
	if war: _neu(Ph.STREIFE)
	if zustand != "verloren": _zustand("ruhe")
	_zeig(0.0)

func give_up(gesehen := false) -> void:
	if phase == Ph.STREIFE: verdacht = 0.0; akte.clear(); return
	if phase == Ph.KONTROLLE: return
	if gesehen and sieht: _warten = 14.0; return
	if phase != Ph.ANHALTEN and Game.player and is_instance_valid(Game.player) and not zuf.Verwahrt.da(): merken.merken(Game.player, akte, _grund); zuf.nach = zuf.NACHLAUF if fuss else 0.0; _funk_t = -99.0; jagd.sage("verloren", _erster, 5.0)
	var jagd_war := phase in [Ph.VERFOLGUNG, Ph.SUCHE]; var o: Vector2 = letzte.pos; var sek := float(Nachsuche.DAUER.get(haerte, 0.0)) if jagd_war and _sek <= 0.0 and not _nochmal and not dienst.in_mission() else 0.0; var n := int(Nachsuche.ZAHL.get(haerte, 1)); var t := _jagd_t
	statistik.verloren += 1; _zustand("verloren", {sekunden = _jagd_t}); var fremd: bool = teilen.nachsuche(o, sek, n); _nochmal = false; _ende()
	if not fremd: nachsuche.beginne(o, sek, n)
	if jagd_war: abgehaengt.emit(t)
func muede() -> bool: return _jagd_t > float(hw.get("muede", 1e9))
func sieht_mich() -> bool: return phase in [Ph.ANHALTEN, Ph.VERFOLGUNG, Ph.SUCHE, Ph.KONTROLLE] and ausser_sicht < 2.0
var _nochmal := false                          ## in der Nachsuche erkannt: danach gibt es keine zweite
var _sek := 0.0; var _hin_t := 0.0; var _bestellt := {}          ## bestellte Jagd: Dauer · so lange wissen sie ungefaehr, wo er ist · wartet auf die Leitung

## Eine Jagd fuer eine Mission (Schnittstelle oben). false = geht gerade nicht (Polizei aus, schon eine Jagd, kein Wagen frei)
func bestelle_jagd(st := 2, sek := 0.0) -> bool:
	if netz == null or haerte == "aus" or phase != Ph.STREIFE or _moped() == null and not (Game.has_method("zu_fuss") and Game.zu_fuss()): return false
	_bestellt = {st = clampi(st, 1, 5), sek = sek, t = _t}
	if teilen.gast(): teilen.will(null); return true
	return _bestellung()
func _bestellung() -> bool:
	var a := _bestellt; _bestellt = {}; nachsuche.aus(); var b := Game.ich() as Node3D; if a.is_empty() or b == null or _t - float(a.t) > 6.0: return false
	fuss = bool(Game.zu_fuss()); letzte = {pos = _ort(b), vel = Vector2(b.st.velocity.x, b.st.velocity.z), y = b.global_position.y}; var w: Wagen = null
	for x in wagen: if not x.krad and x != stelle.w and (w == null or x.mitte().distance_to(letzte.pos) < w.mitte().distance_to(letzte.pos)): w = x
	if w == null: w = dienst.holen(false); if w: dienst.w = w
	if w == null: return false
	if w.fern or w.linie == null or w.mitte().distance_to(letzte.pos) > 300.0 and not _sichtbar(w.mitte(), true): _frei_aufsetzen(w)
	w.fern = false; w.collision_layer = 8; w.parken = false; w.halt_bei = Vector2.INF; _erster = w; _grund = grund(); _ruhe = 0.0; _verfolgen(); _sek = float(a.sek); _hin_t = 40.0; _tipp = true; if int(a.st) > stufe: _stufe(int(a.st)); _druck = float(hw.je_stufe) * float(NAECHSTE[maxi(stufe - 1, 0)]); _verstaerkung()
	return true
## Rennen, Kulisse, Show: sofort Ruhe, ohne Strafe
func ruhe() -> void:
	nachsuche.aus(); vergessen(); _bestellt = {}; if netz == null or teilen.gast() and phase == Ph.STREIFE: return
	if phase == Ph.KONTROLLE: _frei(Game.player)
	if phase != Ph.STREIFE: _ende()
	verdacht = 0.0; akte.clear(); _extern.clear(); _ruhe = maxf(_ruhe, 20.0)

func _signal(w: Wagen, blau: bool, ton: bool) -> void:
	if w == null: return
	w.sonder = blau; w.set_meta("ton", ton); w.set_meta("kelle", blau and phase == Ph.ANHALTEN and w == _erster)

func _regie(b: Node3D, dt: float) -> void:
	if phase == Ph.STREIFE or b == null:
		if b and _t - _funk_t > 260.0: for w in wagen: if float(w.get_meta("abstand")) < 45.0 and verdacht <= 0.0 and haerte != "aus": _funk("funk_streife", 4.5); break
		return
	var st: RefCounted = b.st; var kmh := absf(float(st.speed)) * 3.6; var d := _ort(b).distance_to(_erster.mitte()) if _erster else 999.0
	if st.crashed: kmh = Vector3(st.velocity).length() * 3.6
	if not sieht and phase in [Ph.VERFOLGUNG, Ph.SUCHE]: _halt_t = 0.0            # im Versteck zaehlt es nicht: Wer entdeckt wird, hat noch drei Sekunden zum Losfahren
	else: _halt_t = _halt_t + dt * (1.2 + 0.4 * mini(_stuerze, 6) if _lag else 1.0) if kmh < HALT_KMH else maxf(0.0, _halt_t - dt * 3.0)          # liegt er da, sind sie schneller bei ihm, bei jedem Sturz mehr
	if bool(st.crashed) != _lag: _lag = bool(st.crashed); _stuerze += int(_lag)
	match phase:
		Ph.ANHALTEN:
			if zuf.reisst_aus(b): _verfolgen(); return
			if kmh < 26.0 and d < 45.0: _frist -= dt * 0.35           # wird langsamer: Zeit lassen
			elif kmh >= HALT_KMH: _frist -= dt * (1.6 if d > 70.0 or not sieht else 1.0)
			if _halt_t >= HALT_S and _da(b): kontrolle_beginnt(b, _grund)
			elif _frist <= 0.0 and kmh > 12.0: _verfolgen()
			elif _halt_t > 25.0: give_up()                             # steht brav, aber die Streife kommt nicht hin
		Ph.VERFOLGUNG, Ph.SUCHE:
			_jagd_t += dt
			if fuss: _eng_t = 0.0; if zuf.gestellt(b): kontrolle_beginnt(b, _grund); return
			if not fuss and _halt_t >= HALT_S * (1.0 if _nah_n > 1 or _jagd_t < 4.0 else float(hw.allein)) and sieht and _da(b): kontrolle_beginnt(b, _grund); return
			var lang := clampf((_jagd_t - 180.0) / 120.0, 0.0, 1.5)          # je laenger es dauert, desto weniger Platz lassen sie ihm
			_eng_t = 0.0 if fuss else _eng_t + dt * (1.0 if _nah_n > 1 else 0.8 / float(hw.allein)) * (1.0 + lang) if sieht and kmh < 18.0 + 3.0 * lang and _dicht(b) < 11.0 else maxf(0.0, _eng_t - dt * (0.5 - 0.2 * lang))          # Sackgasse oder eingekesselt: hin und her rutschen hilft nicht ewig
			if _eng_t > float(hw.eng) and kmh < 10.0 + 2.0 * lang: kontrolle_beginnt(b, _grund); return
			if sieht:
				if phase == Ph.SUCHE:
					_neu(Ph.VERFOLGUNG); jagd.gefunden(); jagd.sage("wieder", _wer_sieht(), 4.0, "", true)
					for w in wagen: if w.sonder: w.set_meta("ton", true)
				_druck += dt * (1.0 + (0.6 if ctx.get("gehweg", false) or ctx.get("gegenrichtung", false) else 0.0) + (0.3 if kmh > 80.0 else 0.0))              # wer gefaehrlich faehrt, bekommt schneller Besuch
				if _t - _funk_t > 19.0 - 2.5 * stufe: jagd.sage("dran", _erster, 4.0)
			elif ausser_sicht > 2.2 and not spur_heiss() and phase == Ph.VERFOLGUNG:
				_neu(Ph.SUCHE); jagd.suche_beginnt(); jagd.sage("weg", _erster, 4.5, "", true)
				if not fuss and haerte != "locker" and stufe < (4 if haerte == "hart" else 3) and stufe > _ruf: _ruf = stufe; _druck = maxf(_druck, float(hw.je_stufe) * (float(NAECHSTE[stufe]) - (0.25 if stufe < 3 else 0.6)))          # allein verloren: der Funk holt gleich den Naechsten dazu
				for w in wagen: w.set_meta("ton", false)
				if not _tipp: _tipp = true; Events.toast.emit("Polizei", "Sie sehen dich gerade nicht. Bleib aus ihrer Sicht und mach wenig Lärm.", "info")
			else: _druck += dt * float({locker = 0.6, normal = 0.8, hart = 1.0}.get(haerte, 0.8))                                       # auch beim Suchen kommen Kollegen dazu
			if not fuss and stufe < int(hw.max) and not muede() and _druck > float(hw.je_stufe) * float(NAECHSTE[stufe]): _stufe(stufe + 1); _verstaerkung()
			if ausser_sicht > zuf.suchzeit() * (0.5 if muede() else 1.0) or _sek > 0.0 and _jagd_t > _sek: give_up(); return
			if _warten > 0.0:
				_warten -= dt
				if _warten <= 0.0: give_up()
		Ph.KONTROLLE: _kontrolle_schritt(b, dt)

## Ist die Streife so nah dran, dass die Kontrolle losgehen kann? Steht er schon eine Weile abseits der Strasse, laufen sie die laengere Strecke hin (der Wagen faehrt nicht ins Gelaende)
func _da(b: Node3D) -> bool:
	for w: Wagen in ([_erster] if _erster and not _erster.krad else []) + wagen.filter(func(x: Wagen) -> bool: return not x.krad) + wagen:      # Kontrolle macht die Besatzung im Kombi, das Kraftrad nur, wenn keiner da ist
		var d := _ort(b).distance_to(w.mitte())
		if w.sonder and absf(w.v) < 0.6 and d < (55.0 if _halt_t > (4.5 if fuss else 6.0) and (not fuss or phase == Ph.ANHALTEN) else 36.0 if stelle.spieler and w == stelle.w else 26.0) and bool(w.get_meta("sieht")): _erster = w; return true
	return false

## Irgendwo in der Umgebung aufsetzen, wo das Blech nicht in einer Mauer oder einem parkenden Auto steckt
var _zu_eng := {}                              ## Kreuzungen, an denen kein Platz ist
func _frei_aufsetzen(w: Wagen) -> void:
	var vorn := jagd.entgegen() if phase in [Ph.VERFOLGUNG, Ph.SUCHE] else []
	for x in vorn:                                                 # Verstaerkung kommt ihm entgegen, wenn es dort Platz gibt und keiner hinsieht
		if _zu_eng.has(x.ort) or _sichtbar(x.ort, true): continue
		_aufsetzen(w, x.ort); _umfeld(w)
		if w.linie == null: return
		if w._steckt(): _zu_eng[x.ort] = true
		elif _passt_hier(w): return
	for i in 6:
		var q := _fern_ort(); _aufsetzen(w, q); _umfeld(w)
		if w.linie == null: return
		if w._steckt(): _zu_eng[q] = true
		elif i > 4 or _passt_hier(w): return
func _passt_hier(w: Wagen) -> bool: return w.mitte().distance_to(letzte.pos) > 170.0 and not _verkehr_kommt(w) and not _sichtbar(w.mitte(), true)
## Rollt gerade jemand auf die Stelle zu? Dann tauchte der Streifenwagen direkt vor ihm auf
func _verkehr_kommt(w: Wagen) -> bool:
	var m := w.mitte()
	for x in w.umfeld:
		var rel := m - Vector2(x.p.x, x.p.z); if rel.length() < 9.0 + float(x.v) * 2.5 and (rel.length() < 9.0 or rel.dot(x.h) > 0.0): return true
	return false

## Naechster Wagen im Einsatz, der das Moped sieht (er fuehrt dann die Kontrolle)
func _dicht(b: Node3D) -> float:
	var best := 999.0; var m := _ort(b); _nah_n = 0
	for w in wagen: if w.sonder and bool(w.get_meta("sieht")): var d := m.distance_to(w.mitte()); _nah_n += int(d < 14.0); if d < best: best = d; if d < 11.0 and _eng_t > 5.0: _erster = w
	return best
func _verstaerkung() -> void:
	akte = Bussgeld.sammeln(akte, [Bussgeld.flucht(clampi(stufe - 1, 1, 3))]); var soll := mini([0, 1, 1, 2, 3, 4][stufe], int(hw.wagen)); var da := 0
	for w in wagen: if w.sonder: da += 1
	if stufe == 5: jagd.sage("alle", _erster, 5.0, "", true)
	da += dienst.unterwegs()
	while da < soll:
		da += 1; var best: Wagen = null
		for w in wagen: if not w.sonder and (best == null or float(w.get_meta("abstand")) < float(best.get_meta("abstand"))): best = w
		if best == null: dienst.rufen(); continue                   # von der Wache: Das dauert
		best.parken = false; best.halt_bei = Vector2.INF
		if best.fern or float(best.get_meta("abstand")) > 420.0 and not _sichtbar(best.mitte(), true): _frei_aufsetzen(best); best.fern = false; best.collision_layer = 8        # kommt aus der Umgebung dazu, nie vor deinen Augen
		_signal(best, true, phase != Ph.SUCHE); jagd.sage("kraftrad" if best.krad else "zweite", best, 4.0)
## Knacken im Funk zu jedem Spruch: leise, direkt am Ohr
func funkton() -> void:
	var c := get_viewport().get_camera_3d() if bilder and is_inside_tree() else null
	if c: Sfx.go("funk", c.global_position - c.global_basis.z * 1.5, -11.0)
func _wer_sieht() -> Wagen:
	for w in wagen: if w.sonder and bool(w.get_meta("sieht")): return w
	return _erster

## Kreuzung 220..500 m vom Moped entfernt, die man gerade nicht sieht
func _fern_ort(um := Vector2.INF) -> Vector2:
	var m: Vector2 = letzte.pos if um == Vector2.INF else um; var best := Vector2(0, 804)
	for i in 24:
		var q := Geo.node_pos(netz.knoten(m + Vector2.from_angle(i * 2.4) * (230.0 + i * 11.0)))
		if q.distance_to(m) > 190.0 and not _zu_eng.has(q) and not _sichtbar(q, true): return q
	return best

func _sichtbar(q: Vector2, rundum := false) -> bool:          # rundum: auch, was gerade hinter dem Spieler ist
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	if c == null: return false
	var p := Vector3(q.x, netz._y(q.x, q.y) + 1.0, q.y); var d := p.distance_to(c.global_position)
	if d < 45.0: return true
	for o in teilen.orte(): if o.distance_to(q) < 170.0: return true
	if d > 420.0 or not (rundum and d < 220.0) and not c.is_position_in_frustum(p): return false
	_strahl.from = c.global_position; _strahl.to = p; _strahl.collision_mask = 1 | 2; _strahl.exclude = []
	return get_world_3d().direct_space_state.intersect_ray(_strahl).is_empty()

## Strenger als _sichtbar, bevor ein Wagen umgesetzt wird: Bug, Mitte und Heck, jetzt und von dort aus, wo der Spieler gleich ist
func _ungesehen(q: Vector2, r: Vector2) -> bool:
	if _sichtbar(q, true): return false
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null; var b := Game.ich() as Node3D
	if c == null or b == null or not is_instance_valid(b) or b.get("st") == null: return true
	var v3: Vector3 = b.st.velocity
	for t: float in [0.0, 0.8, 1.6]:
		_strahl.from = c.global_position + Vector3(v3.x, 0.0, v3.z) * t; _strahl.collision_mask = 1 | 2; _strahl.exclude = []
		for l: float in [-2.2, 0.0, 2.2]:
			var z := q + r * l; _strahl.to = Vector3(z.x, netz._y(z.x, z.y) + 1.3, z.y); var d := _strahl.from.distance_to(_strahl.to)
			if d < 45.0 or d < 420.0 and get_world_3d().direct_space_state.intersect_ray(_strahl).is_empty(): return false
	return true

# ---------------------------------------------------------------- Kontrolle
## Hier beginnt JEDE Kontrolle. g = Hauptgrund (siehe grund_von) plus geflohen: bool, akte: Array (alles, was sie gesehen haben).
func kontrolle_beginnt(b: Node3D, g: Dictionary) -> void:
	_grund = g if not g.is_empty() else grund(); _grund.geflohen = phase in [Ph.VERFOLGUNG, Ph.SUCHE]; _grund.akte = akte.duplicate()
	statistik.kontrollen += 1; _neu(Ph.KONTROLLE); _kt = 0.0; _kschritt = 0; _ergebnis = {}; _zustand("kontrolle", {wagen = _erster, grund = _grund}); kontrolle_start.emit(_grund)
	zuf.beginnt(b)
	for w in wagen: w.set_meta("ton", false); w.set_meta("kelle", false)
	if b.has_method("set_input_enabled"): b.set_input_enabled(false)
	var o := _optik(_erster)
	if _szene_los(o): return
	if o: o.aussteigen(b)

## Kontrolle und Festnahme als richtige Bewegung (polizei_kontrolle.gd, polizei_festnahme.gd). Geht das nicht (kein Modell, Tests ohne Bilder), laeuft unten der einfache Ablauf
var szene: Node3D = null; var _letzte_k := -1e9          ## _letzte_k = wann zuletzt eine lange Kontrolle lief (s, Uhr des Rechners): danach 20 Minuten lang nur die kurze
func _szene_los(o: Node) -> bool:
	if o == null or not o.has_method("in_szene") or Game.get("fuss") == null or not is_instance_valid(Game.fuss): return false
	var f: Node3D = Game.fuss; var s: Node3D; var jetzt := Time.get_ticks_msec() * .001; var geht: bool = f.zustand != f.Z.FAHREN or f.geht_ab() == ""
	if _grund.geflohen: s = Festnahme.new(); s.wache = haerte != "locker" and stufe >= 3 and not dienst.in_mission() and not teilen.online()
	else: s = Kontrolle.new(); s.maengel = Z.maengel(str(Game.state.get("current", ""))) + akte.filter(func(x: Dictionary) -> bool: return x.id in PAPIERE); s.kurz = f.auto or not geht or dienst.in_mission() or jetzt - _letzte_k < 1200.0 or f.sitz != null and f.sitz.traegt(); if not s.kurz: _letzte_k = jetzt
	s.buchen.connect(_szene_bucht); s.frei.connect(func() -> void: _szene_frei()); s.fertig.connect(func() -> void: if szene == s: szene = null)
	if not s.starte(self, _erster, _grund): s.free(); return false
	szene = s; if not _grund.geflohen and not fuss and Game.player: Game.player.set_input_enabled(true)          # die ersten drei Sekunden darf er noch abhauen
	return true
func _szene_bucht() -> void: _stufe(0); _kschritt = 2; _ergebnis = Z.kontrolle(akte); _ergebnis.festnahme = bool(_grund.get("geflohen", false)); szene.erg = _ergebnis
## Er darf weiter: erst jetzt kommen die Meldungen, waehrend der Szene stoeren sie
func _szene_frei() -> void:
	var e := _ergebnis; if e.is_empty(): return
	if not e.sauber: Events.toast.emit("Mängelkarte", str(e.karte).trim_prefix("MÄNGELKARTE\n"), "warn" if e.verwarnung else "bad")
	if int(e.summe) > 0: Events.busted.emit(int(e.summe))
	_was_jetzt(e); kontrolle_endet(Game.ich(), e)
func _in_szene() -> bool: return szene != null and is_instance_valid(szene)
func _szene_schritt(b: Node3D) -> void:
	if szene.fenster and (zuf.reisst_aus(b) or not fuss and not Game.fuss.aktiv and _ort(b).distance_to(zuf._ort0) > 5.0): var s := szene; s.abbruch(); zuf.ausgerissen(); return          # losgefahren, bevor er am Moped war
	if _kschritt < 3 and _kt > 45.0: szene.abbruch(false); _ende()          # darf nie vorkommen

func _kontrolle_schritt(b: Node3D, dt: float) -> void:
	_kt += dt; var o := _optik(_erster)
	if _in_szene() and _kschritt < 3: _szene_schritt(b); return
	if InputMap.has_action("interagieren") and Input.is_action_just_pressed("interagieren") and _kt > 0.6: if not zuf.steig_ab(b): _kt += 2.5
	if _kschritt < 2 and zuf.reisst_aus(b): zuf.ausgerissen(); return
	match _kschritt:
		0: if _kt > 0.7: _kschritt = 1; Events.say.emit("Streife", "%s %s%s" % [Texte.hole("kontrolle_gruss") if not b.st.crashed else "Alles heil? Gut.", _grund.satz, " Und dann bist du auch noch abgehauen." if _grund.geflohen else ""], 5.5)
		1:
			if _kt > (15.0 if o else 5.0) or (o and o.am_moped() and o._zt > 1.9 and _kt > 3.4):        # erst wenn der Beamte wirklich neben dir steht
				_kschritt = 2; _kt = 0.0; _stufe(0); _ergebnis = Z.kontrolle(akte); var e := _ergebnis
				if o: o.zeigen()
				Events.say.emit("Streife", str(e.text) if str(e.text) != "" else str(e.karte).get_slice("\n", 1).trim_prefix("• "), 4.5)
				if not e.sauber: Events.toast.emit("Mängelkarte", str(e.karte).trim_prefix("MÄNGELKARTE\n"), "warn" if e.verwarnung else "bad")
				if int(e.summe) > 0: Events.busted.emit(int(e.summe))
		2:
			if _kt > 5.2:
				_kschritt = 3; _kt = 0.0; Events.say.emit("Streife", str(_ergebnis.tschuess), 3.5); _was_jetzt(_ergebnis); kontrolle_endet(b, _ergebnis)
		3: if _kt > ((16.0 if teilen.online() else 4.0) if _in_szene() else 7.0) or (o and o.im_wagen() and _kt > 1.5): _ende(); _ruhe = 20.0

## Nach der Kontrolle klar sagen, wie es weitergeht
func _was_jetzt(e: Dictionary) -> void:
	if e.get("sauber", false): return
	var t := "Du kannst weitergehen." if fuss else "Du kannst weiterfahren."
	if int(e.get("offen", 0)) > 0: t += " %d € sind noch offen und gehen von deinen nächsten Einnahmen ab." % int(e.offen)
	if haerte != "hart" and akte.any(func(x: Dictionary) -> bool: return x.id in PAPIERE): t += " Papiere und Umbauten zählen die nächsten %d Spielstunden nicht noch einmal. Bring sie so lange in Ordnung." % int(Z.SCHONFRIST)
	Events.toast.emit("Kontrolle vorbei", t, "info")

## Hier endet JEDE Kontrolle: Eingabe wieder frei, Blaulicht aus, die Beamten steigen ein. e = Ergebnis von Zulassung.kontrolle().
func kontrolle_endet(b: Node3D, e: Dictionary) -> void:
	_kschritt = 3; _kt = 0.0; _frei(b); var o := _optik(_erster)
	if o: o.einsteigen()
	for w in wagen: _signal(w, false, false)
	kontrolle_fertig.emit(e)

func _frei(b: Node3D) -> void:
	if b and is_instance_valid(b) and b.has_method("set_input_enabled"): b.set_input_enabled(true)
	if not is_same(b, Game.player) and is_instance_valid(Game.player) and Game.player.has_method("set_input_enabled"): Game.player.set_input_enabled(true)          # waehrend der Kontrolle abgestiegen oder aufgestanden
	zuf.frei()

# ================================================================ Fuehren: Wer faehrt wohin?
func _fuehren(b: Node3D, w: Wagen) -> void:
	if _in_szene() and szene.w == w: w.folge = {}; w.tempo_max = 0.0; return          # die Beamten sind noch draussen
	if anruf.lenkt(w): anruf.fuehre(w); return
	if nachsuche.lenkt(w): nachsuche.fuehre(w); return
	if stelle.w == w and (stelle.spieler and phase == Ph.ANHALTEN and int(w.get_meta("posten", 0)) > 0 or phase == Ph.STREIFE and w.parken): w.folge = {}; w.tempo_max = 0.0; return          # Kontrollstelle: stehen bleiben
	if b and phase in [Ph.ANHALTEN, Ph.VERFOLGUNG, Ph.SUCHE]: _uebernehmen(b)
	if w.fern and phase == Ph.STREIFE:
		if _knall.get("w") == w: _knall = {}
		_tour(w)
	elif b and w.sonder and phase in [Ph.ANHALTEN, Ph.VERFOLGUNG, Ph.SUCHE]: _jagen(w, b)
	elif phase == Ph.KONTROLLE and w == _erster: w.folge = {}; w.tempo_max = 0.0
	elif b and phase == Ph.STREIFE and w == _erster and verdacht > NEUGIER: _hinschauen(w, b)
	elif phase == Ph.STREIFE and not _knall.is_empty() and _knall.w == w: _zum_knall(w)
	else:
		if str(w.get_meta("auftrag")) != "streife": w.set_meta("auftrag", "streife"); w.stil = Wagen.STIL.streife; w.folge = {}; w.tempo_max = 99.0; w.set_meta("vorrat", PackedInt64Array())
		_tour(w)

## Verdacht: ohne Blaulicht umdrehen und hinterherfahren, nach Verkehrsregeln
func _zum_knall(w: Wagen) -> void:
	_knall.t = float(_knall.t) + 0.2 * wagen.size() * 0.5; w.set_meta("auftrag", "schauen"); w.stil = Wagen.STIL.neugierig; w.folge = {}
	if w.mitte().distance_to(_knall.ort) < 20.0 or float(_knall.t) > 3.0 and w.rest() < 9.0 and absf(w.v) < 1.5: _knall.da = float(_knall.da) + 0.2; w.tempo_max = 0.0 if float(_knall.da) < 7.0 else 99.0
	else: w.tempo_max = 99.0; _route(w, _knall.ort, Vector2.ZERO, false)
	if float(_knall.da) > 7.0 or float(_knall.t) > 60.0: _knall = {}; w.tempo_max = 99.0

func _hinschauen(w: Wagen, b: Node3D) -> void:
	w.set_meta("auftrag", "schauen"); w.stil = Wagen.STIL.neugierig; w.parken = false; w.halt_bei = Vector2.INF
	var ziel: Vector2 = _ort(b) if sieht else letzte.pos; var ve := Vector2(b.st.velocity.x, b.st.velocity.z) if sieht else (letzte.vel as Vector2)
	w.folge = {pos = ziel, vel = ve, ab = 4.0} if bool(w.get_meta("sieht")) else {}; _route(w, ziel, ve, false)       # nah genug, um das Kennzeichen zu lesen

## Fahrstil im Einsatz: Tempo nach Ort und Haerte. Auf der Karte langsamere Wege stehen in police_netz.gd jagdtempo()
func stil_jagd(w: Wagen) -> Dictionary:
	var st: Dictionary = Wagen.STIL.jagd.duplicate(); st.vmax = hw.ort if netz.innerorts(w.mitte()) else hw.land
	if haerte == "hart": st.aq = 6.8; st.ag = 5.0; st.druck = 2.6
	elif haerte == "locker": st.aq = 5.0; st.druck = 1.3
	return st

func _jagen(w: Wagen, b: Node3D) -> void:
	w.set_meta("auftrag", "jagd"); w.parken = false; w.halt_bei = Vector2.INF; var o := _optik(w)
	if o and not o.im_wagen(): w.folge = {}; w.tempo_max = 0.0; w.set_meta("aussteigen", true); return             # erst muessen beide wieder sitzen
	if fuss: zuf.jagen(w, b); return
	# Er liegt da oder steht schon einen Moment: anhalten und aussteigen statt weiter zu rangieren
	if phase == Ph.VERFOLGUNG and bool(w.get_meta("sieht")) and (_lag or _halt_t > 0.8) and w.mitte().distance_to(_ort(b)) < 22.0: w.folge = {}; w.tempo_max = 0.0; w.set_meta("aussteigen", true); return
	if bool(w.get_meta("aussteigen", false)): w.set_meta("aussteigen", false); w.tempo_max = 99.0
	if phase != Ph.ANHALTEN and jagd.fuehren(w, b): return
	if w.steht_quer or not w.quer.is_empty(): return
	var weiss := ausser_sicht < 0.8 or spur_heiss(); var ziel: Vector2 = _ort(b) if weiss else letzte.pos; var ve := Vector2(b.st.velocity.x, b.st.velocity.z) if weiss else (letzte.vel as Vector2)
	var st: Dictionary = Wagen.STIL.anhalten if phase == Ph.ANHALTEN else Wagen.STIL.suche if phase == Ph.SUCHE and ziel.distance_to(w.mitte()) < 40.0 else Wagen.STIL.jagd
	w.stil = st; w.tempo_max = 99.0
	if phase == Ph.VERFOLGUNG or phase == Ph.SUCHE:
		st = stil_jagd(w)
		if phase == Ph.SUCHE and ziel.distance_to(w.mitte()) < 40.0: st = Wagen.STIL.suche
		w.stil = st
	var allein := true; var kessel := false                             # nie zwei gleichzeitig daneben; faehrt vorn schon einer, schliesst der hintere auf
	for x in wagen: if x != w and x.ueber != 0: allein = false; kessel = kessel or x.ueber > 1
	w.folge = {pos = _ort(b), vel = Vector2(b.st.velocity.x, b.st.velocity.z), ab = (4.4 if phase == Ph.ANHALTEN and absf(b.st.speed) < 4.0 else 6.0) if w == _erster or kessel else 11.0, vorbei = allein and stufe >= 3 and phase == Ph.VERFOLGUNG and _jagd_t > float(hw.davor)} if bool(w.get_meta("sieht")) else {}
	if phase == Ph.SUCHE and not weiss and ziel.distance_to(w.mitte()) < 25.0 or (phase == Ph.SUCHE and str(w.get_meta("suche", "")) == "weiter"):
		w.set_meta("suche", "weiter")
		if w.rest() < 30.0: _weiter(w, true)
	else: w.set_meta("suche", ""); _route(w, ziel, ve, true)

## Einfach weiterfahren, an der naechsten Kreuzung zufaellig abbiegen
func _weiter(w: Wagen, im_einsatz: bool) -> void:
	var nz: Netz = w.netz
	var l := w.linie
	if l == null or l.n() < 4: return
	var k := l.id[clampi(int(w.s), 0, l.n() - 1)]; var ids := l.ids.slice(k); var a := ids[-2] if ids.size() > 1 else ids[0]; var b := ids[-1]; var ast := nz._a_j if im_einsatz else nz._a_s
	for _i in 3:
		var nb := ast.get_point_connections(b); var o: Array[int] = []
		for c in nb: if c != a: o.append(c)
		if o.is_empty(): break
		var c: int = o[randi() % o.size()]; ids.append(c); a = b; b = c; var g := nz.geradeaus(a, b, 60.0, im_einsatz); ids.append_array(g)
		if g.size() > 0: a = ids[-2]; b = ids[-1]
	w.neue_linie(nz.linie(ids, im_einsatz))

## Weg vom Wagen zum Moped (oder zur letzten bekannten Stelle), so dass er von hinten herankommt
func _route(w: Wagen, ziel: Vector2, ve: Vector2, im_einsatz: bool) -> void:
	var nz: Netz = w.netz
	if w.ueber != 0 and w.rest() > 30.0: return
	var lw := nz.lage(w.mitte(), w.h, true, 16.0); var lm := nz.lage(ziel, ve.normalized() if ve.length() > 1.5 else (ziel - w.mitte()).normalized(), im_einsatz, 26.0)
	if lw.is_empty(): lw = {a = nz.knoten(w.p, true), b = nz.knoten(w.bug() + w.h * 12.0, true), t = 0.5}
	if lw.a == lw.b: return
	var ids := PackedInt64Array(); var L := Geo.node_pos(lw.a).distance_to(Geo.node_pos(lw.b)); var vor := (1.0 - float(lw.t)) * L; var zur := float(lw.t) * L + (35.0 if im_einsatz else 60.0) + absf(w.v) * 3.0
	var eng: bool = not w.krad and nz.eng(lw.a, lw.b) and not nz.geradeaus(lw.a, lw.b, 5.0).is_empty(); if eng: zur += 500.0          # in einer Gasse dreht kein Kombi um: weiterfahren und aussen herum
	if lm.is_empty():                                             # Moped abseits aller Wege: so nah heran, wie es geht
		var k := nz.knoten(ziel, true); var p1 := nz.weg(lw.b, k, true, lw.a); var p2 := nz.weg(lw.a, k, true, lw.b)
		ids = _kette(lw, p1, p2, vor, zur)
	elif lm.a == lw.a and lm.b == lw.b: 
		if float(lm.t) * L > float(lw.t) * L - 4.0: ids.append_array([lw.a, lw.b]); ids.append_array(nz.geradeaus(lw.a, lw.b, 110.0, im_einsatz))
		elif eng: ids.append_array([lw.a, lw.b]); ids.append_array(nz.geradeaus(lw.a, lw.b, 110.0, im_einsatz))
		else: ids.append_array([lw.b, lw.a]); ids.append_array(nz.geradeaus(lw.b, lw.a, 110.0, im_einsatz))
	elif lm.a == lw.b and lm.b == lw.a:                           # gleiches Stueck, faehrt andersherum
		var tm := 1.0 - float(lm.t)
		if tm * L > float(lw.t) * L + 5.0: ids.append_array([lw.a, lw.b]); ids.append_array(nz.geradeaus(lw.a, lw.b, 60.0, im_einsatz))
		elif eng: ids.append_array([lw.a, lw.b]); ids.append_array(nz.geradeaus(lw.a, lw.b, 110.0, im_einsatz))
		else: ids.append_array([lw.b, lw.a]); ids.append_array(nz.geradeaus(lw.b, lw.a, 110.0, im_einsatz))
	else:
		var p1 := nz.weg(lw.b, lm.a, true, lw.a); var p2 := nz.weg(lw.a, lm.a, true, lw.b); ids = _kette(lw, p1, p2, vor, zur)
		if ids.size() > 1:
			if ids[-1] == lm.a:
				if ids[-2] == lm.b: ids.append_array(nz.geradeaus(lm.b, lm.a, 60.0, im_einsatz))      # kommt von vorn an das Moped heran
				else: ids.append(lm.b); ids.append_array(nz.geradeaus(lm.a, lm.b, 110.0, im_einsatz))
	if ids.size() < 2: return
	if _gleich(w, ids) and w.rest() > 45.0: return
	var m := -minf(L, Geo.node_pos(ids[0]).distance_to(w.mitte()))          # nur die naechsten 230 m bauen (ab dem Wagen, nicht ab der Kreuzung hinter ihm): der Rest aendert sich ohnehin, und eine lange Linie kostet Zeit
	for i in range(1, ids.size()): m += Geo.node_pos(ids[i - 1]).distance_to(Geo.node_pos(ids[i])); if m > 230.0: ids = ids.slice(0, i + 1); break
	w.neue_linie(nz.linie(ids, im_einsatz))

func _kette(lw: Dictionary, p1: PackedInt64Array, p2: PackedInt64Array, vor: float, zur: float) -> PackedInt64Array:
	var o := PackedInt64Array(); var c1 := netz.laenge(p1) + vor if not p1.is_empty() else 1e9; var c2 := netz.laenge(p2) + zur if not p2.is_empty() else 1e9
	if p1.is_empty() and p2.is_empty(): return o
	if c1 <= c2: o.append(lw.a); o.append_array(p1)
	else: o.append(lw.b); o.append_array(p2)
	return o

## Fuehrt die Linie schon dorthin? (gleiche Knotenfolge fuer die naechsten Stuecke)
func _gleich(w: Wagen, ids: PackedInt64Array) -> bool:
	if w.linie == null or w.linie.n() < 4: return false
	var alt := w.linie.ids; var k := w.linie.id[clampi(int(w.s), 0, w.linie.n() - 1)]; var i := ids.find(alt[k])
	if i < 0: i = 0
	for j in 8:
		if k + j >= alt.size() or i + j >= ids.size(): return j >= 2
		if alt[k + j] != ids[i + j]: return false
	return true

# ---------------------------------------------------------------- Streife fahren
func _tour(w: Wagen, neu := false) -> void:
	if w.parken:
		w.set_meta("park_t", float(w.get_meta("park_t")) - 0.2)
		if float(w.get_meta("park_t")) > 0.0: return
		w.parken = false
	if not neu and w.linie and w.rest() > 90.0 and not (w.get_meta("vorrat") as PackedInt64Array).is_empty(): return
	if not neu and w.linie and w.rest() > 140.0: return
	var ids := PackedInt64Array(); var vorrat: PackedInt64Array = w.get_meta("vorrat")
	if neu or w.linie == null: ids.append(int(w.get_meta("start", 0)))
	elif str(w.get_meta("auftrag")) == "streife" and not vorrat.is_empty() or _auf_streife(w):
		var k := w.linie.id[clampi(int(w.s), 0, w.linie.n() - 1)]; ids = w.linie.ids.slice(maxi(0, k - 1))
	else:                                                         # nach einem Einsatz: zurueck auf die normalen Strassen
		var lw := netz.lage(w.mitte(), w.h, true, 20.0)
		if lw.is_empty(): return
		ids.append_array([lw.a, lw.b]); var k := netz.knoten(Geo.node_pos(lw.b)); var z := netz.weg(lw.b, k, true, lw.a)
		for i in range(1, z.size()): ids.append(z[i])
	var meter := 0.0; var sperre := 0
	while meter < 150.0 and sperre < 12:                          # kurze Stuecke: eine lange Linie auf einmal zu bauen gaebe einen Ruckler
		sperre += 1
		if vorrat.is_empty(): vorrat = _naechste(w, ids[-1], ids[-2] if ids.size() > 1 else -1)
		if vorrat.is_empty(): continue
		while not vorrat.is_empty() and meter < 150.0: var n := vorrat[0]; vorrat = vorrat.slice(1); if n != ids[-1]: meter += Geo.node_pos(ids[-1]).distance_to(Geo.node_pos(n)); ids.append(n)
	w.set_meta("vorrat", vorrat)
	if ids.size() < 2: return
	var l := netz.linie(ids, false)
	if neu or w.linie == null:
		var ab := 4
		while ab < l.n() - 40 and ab < 240 and not _frei_bei(w, l.p[ab]): ab += 8
		w.setze(l, float(ab))
	elif not w.neue_linie(l): w.set_meta("vorrat", PackedInt64Array())          # nimmt sie nicht: neu planen, sonst fehlt das Stueck dazwischen
	if w.has_meta("park") and w.halt_bei == Vector2.INF: _parkplatz(w)

func _auf_streife(w: Wagen) -> bool:
	for i in w.linie.ids: if not netz._a_s.has_point(i): return false
	return w.linie.halt.size() > 0 or str(w.get_meta("auftrag")) == "streife"

func _parkplatz(w: Wagen) -> void:
	var q: Vector2 = w.get_meta("park"); w.parke_bei(q)
	if w._halt_s >= 0.0: w.remove_meta("park")
	else: w.halt_bei = Vector2.INF

## Naechster Wegpunkt der Runde; am Ende eine neue Runde, gern in der Naehe des Spielers
func _naechste(w: Wagen, von: int, davor: int) -> PackedInt64Array:
	var r: Dictionary = RUNDEN[int(w.get_meta("runde"))]; var i := int(w.get_meta("i"))
	if i >= (r.p as Array).size():
		w.set_meta("i", 0); w.set_meta("runde", _runde_waehlen(w)); i = 0; r = RUNDEN[int(w.get_meta("runde"))]
		if w.has_meta("park"): w.remove_meta("park")
		var pl := _platz_waehlen(int(w.get_meta("runde"))) if randf() < 0.75 else []
		if not pl.is_empty(): w.set_meta("park", Vector2(pl[1], pl[2])); w.set_meta("park_t", float(pl[3]) * randf_range(0.7, 1.3))
	w.set_meta("i", i + 1); var q := Vector2(r.p[i][0], r.p[i][1]); var z := netz.weg(von, netz.knoten(q), false, davor)
	return z.slice(1) if z.size() > 1 else PackedInt64Array()

## Parkplatz, an dem diese Runde wirklich vorbeifuehrt ([] = keiner)
func _platz_waehlen(runde: int) -> Array:
	if not _platz_an.has(runde):
		var r: Array = RUNDEN[runde].p; var ids := PackedInt64Array([netz.knoten(Vector2(r[0][0], r[0][1]))]); var an: Array = []
		for i in range(1, r.size()): ids.append_array(netz.weg(ids[-1], netz.knoten(Vector2(r[i][0], r[i][1])), false, ids[-2] if ids.size() > 1 else -1).slice(1))
		for p: Array in PLAETZE:
			var q := Vector2(p[1], p[2])
			for i in ids.size() - 1:
				if Geometry2D.get_closest_point_to_segment(q, Geo.node_pos(ids[i]), Geo.node_pos(ids[i + 1])).distance_to(q) < 7.0: an.append(p); break
		_platz_an[runde] = an
	var l: Array = _platz_an[runde]; return l[randi() % l.size()] if l.size() else []

func _runde_waehlen(w: Wagen) -> int:
	var b := _moped(); var alt := int(w.get_meta("runde")); var gew := PackedFloat32Array(); var summe := 0.0
	for i in RUNDEN.size():
		var g := 1.0
		if b: 
			var d := 9999.0
			for a: Array in RUNDEN[i].p: d = minf(d, _ort(b).distance_to(Vector2(a[0], a[1])))
			g = 0.5 + 3.0 * clampf(1.0 - d / 500.0, 0.0, 1.0)
		if i == alt: g *= 0.25
		for o in wagen: if o != w and int(o.get_meta("runde", -1)) == i: g *= 0.3
		gew.append(g); summe += g
	var z := randf() * summe
	for i in gew.size():
		z -= gew[i]
		if z <= 0.0: return i
	return 0

# ================================================================ Pflege (1x je Sekunde)
func _naehe() -> void:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null; var b := _moped()
	if not _hoert and get_parent() and get_parent().get("verkehr") is Object:
		var vk: Object = get_parent().get("verkehr"); _hoert = true
		if vk.has_signal("vorfall"): vk.connect("vorfall", _vorfall)
	if teilen.gast(): return
	var andere := teilen.orte()
	for w in wagen:
		var m := w.mitte(); var d := 9999.0; _umfeld(w)
		if b: d = _ort(b).distance_to(m)
		if c: d = minf(d, Vector2(c.global_position.x, c.global_position.z).distance_to(m))
		for o in andere: d = minf(d, o.distance_to(m))
		w.set_meta("nacht", 1.0 if _nacht else 0.0)
		if b == null and c == null: d = 0.0
		var soll := w.fern
		if w.has_meta("reserve") and w.fern and not w.sonder: continue
		if w.sonder or w.has_meta("nie_fern") or phase != Ph.STREIFE and w == _erster: soll = false
		elif Game.in_menu and not w.parken and not _sichtbar(m): soll = true                                    # im Hauptmenue zaehlt nur, was die Kamera sieht
		elif d > 290.0: soll = true
		elif d < 250.0: soll = false
		if soll != w.fern:
			if not soll and w.linie and w._pruef(w.mitte(), 1.3) and not w.sonder: continue             # Platz besetzt: noch kurz unsichtbar weiter
			w.fern = soll
			w.collision_layer = 0 if soll else 8

## Parkendes oder fahrendes Auto als Rechteck am Boden, auch wenn es gerade keinen Koerper hat
class Blech extends RefCounted:
	var p := Vector3.ZERO; var h := Vector2(0, -1); var v := 0.0; var bug := 2.0; var heck := 2.0; var breit := 1.8; var nr := -1
var _parkgitter := {}; var _bleche := {}; var _leben: Node = null; var _gitter_n := -1
const GITTER := 32.0
func _umfeld(w: Wagen, wo := Vector2.INF) -> void:
	w.umfeld.clear(); w.menschen.clear(); if _leben == null: _leben = get_parent()
	for n: Node in get_tree().get_nodes_in_group("mitspieler"):       # Mitspieler zu Fuss (net/mitfuss.gd): fuer sie bremst die Streife wie fuer jeden Menschen
		var mf: Variant = n.get("fuss"); if mf == null or not mf.an or mf.ort.distance_to(w.global_position) > 60.0: continue
		var o: Blech = n.get_meta("blech") if n.has_meta("blech") else Blech.new(); n.set_meta("blech", o); o.nr = -1; o.p = mf.ort; o.h = Vector2(0, 1); o.bug = .8; o.heck = .8; o.breit = 1.6; w.umfeld.append(o); w.menschen.append(Vector2(o.p.x, o.p.z))          # mit Luft ringsum
	if _leben == null: return
	var m := w.mitte() if wo == Vector2.INF else wo; var ve: Object = _leben.get("verkehr"); var pa: Object = _leben.get("parkend")
	w.wege = ve
	if ve and ve.get("_raster") is Dictionary:                     # Raster vom Verkehr (48 m), nicht alle Wagen durchsuchen
		var z0 := Vector2i((m / 48.0).floor())
		for cx in range(-1, 2): for cy in range(-1, 2): for x: RefCounted in ve._raster.get(z0 + Vector2i(cx, cy), []): if absf(x.p.x - m.x) < 60.0 and absf(x.p.z - m.y) < 60.0: w.umfeld.append(x)
	elif ve: for x: RefCounted in ve.wagen: if absf(x.p.x - m.x) < 60.0 and absf(x.p.z - m.y) < 60.0: w.umfeld.append(x)
	if pa == null or not pa.get("ort") is PackedVector3Array: return
	if _gitter_n != pa.ort.size():
		_gitter_n = pa.ort.size(); _parkgitter.clear(); _bleche.clear()
		for i in _gitter_n:
			var c := Vector2i((Vector2(pa.ort[i].x, pa.ort[i].z) / GITTER).floor()); if not _parkgitter.has(c): _parkgitter[c] = PackedInt32Array()
			_parkgitter[c].append(i)
	var c0 := Vector2i((m / GITTER).floor())
	for cx in range(-1, 2): for cy in range(-1, 2): for i: int in _parkgitter.get(c0 + Vector2i(cx, cy), PackedInt32Array()):
		if pa.da[i] == 0: continue
		var o: Blech = _bleche.get(i)
		if o == null:
			var f: Dictionary = AutoKat.info(pa.ARTEN[pa.typ[i]]); o = Blech.new(); o.nr = i; o.h = Vector2(-sin(pa.gier[i]), -cos(pa.gier[i])); o.bug = float(f.get("bug", 2.1)); o.heck = float(f.get("heck", 2.2)); o.breit = float(f.get("B", 1.8)); o.p = pa.ort[i]; o.p.y = netz._y(o.p.x, o.p.z); _bleche[i] = o
		w.umfeld.append(o)

func _einruecken(w: Wagen) -> void:
	if stelle.w == w: stelle.weg()
	wagen.erase(w); w.remove_meta("reserve"); w.set_meta("posten", 0); var o := _optik(w); if o: o.sofort_rein()
	w.fern = true; w.parken = true; w.sonder = false; w.visible = false; w.collision_layer = 0; reserve.append(w)
func _pflegen() -> void:
	if teilen.gast(): return
	for i in range(wagen.size() - 1, -1, -1):                       # Verstaerkung rueckt wieder ein, sobald sie keiner mehr sieht
		var w := wagen[i]; if w.has_meta("reserve") and not w.sonder and w != _erster and not nachsuche.hat(w) and not (_in_szene() and szene.w == w) and (w.fern or float(w.get_meta("abstand")) > 160.0 and not _sichtbar(w.mitte(), true)): _einruecken(w)
	for w in wagen:
		if w.fern or w == stelle.w or _in_szene() and szene.w == w: w.fest = 0.0; continue
		if (w.fest > (4.0 if w.sonder else 9.0) or w._klemm_t > 8.0) and (_ungesehen(w.mitte(), w.h) if w.sonder else not _sichtbar(w.mitte())): _versetzen(w)
		elif w.fest > 16.0: w.fest = 6.0; w._versuche = 0; _umdrehen(w)
		elif w.linie and w.netz.lage(w.mitte(), w.h, true, 9.0).is_empty() and _ungesehen(w.mitte(), w.h): _versetzen(w)

func _frei_bei(w: Wagen, q: Vector2) -> bool: _umfeld(w, q); return w._pruef(q, 3.2) == null
## Haengt fest und niemand schaut: ein Stueck weiter neu aufsetzen
func _versetzen(w: Wagen) -> void:
	w.set_meta("versetzt", int(w.get_meta("versetzt", 0)) + 1); var l := w.linie
	if l: for i in range(int(w.s) + 12, l.n() - 8, 8):
		if l.p[i].distance_to(_ort(Game.ich())) > 110.0 and _ungesehen(l.p[i], l.richtung(i)) and _frei_bei(w, l.p[i]): w.setze(l, float(i)); return
	_aufsetzen(w, _fern_ort())

func _umdrehen(w: Wagen) -> void:
	var nz: Netz = w.netz
	var lw := nz.lage(w.mitte(), w.h, true, 16.0)
	if lw.is_empty(): return
	var ids := PackedInt64Array([lw.b, lw.a]); ids.append_array(nz.geradeaus(lw.b, lw.a, 120.0, w.sonder)); w.set_meta("vorrat", PackedInt64Array()); w.neue_linie(nz.linie(ids, w.sonder))
