extends Node3D
## VERSCHLEISS UND PANNEN. Haengt als Kind am Moped (bike.gd legt es an, Zugriff: Game.player.verschleiss oder Gruppe "verschleiss").
## Laeuft mit 10 Hz neben der Physik, wirkt nur ueber `faktor` (bike.faktoren() rechnet das einmal ein, nicht in jedem Teilschritt).
## Alle Defekte, Texte und Preise stehen in data/defekte.json, Temperaturen rechnet waerme.gd. Regel Game.regel("verschleiss"): "locker" | "normal" (Standard) | "realistisch". "aus" gibt es nur in einer Online-Runde (Regel des Erstellers): dann ruht alles, der Spielstand bleibt, wie er ist.
##
## SELTEN: Wer normal oder flott faehrt, dem geht nichts kaputt. Schaden durch Fahrweise zaehlt erst, wenn jemand UEBERTREIBT (_quaal, MUTWILLE): lange Burnouts, dauernd im Begrenzer, Hitze ignorieren. Zwischen zwei Pannen liegen immer mindestens 10 min Fahrzeit.
## PFLEGE (pflege(), pflegen()): alle rund 3 h Fahrzeit ein Handgriff je Punkt. Gepflegt halten Teile doppelt so lange und Kleinkram passiert gar nicht. Nie gepflegt: nach 3 h faellig, nach 5 h spuerbar, dann etwa eine Kleinigkeit je Stunde.
## NEU KAUFEN: Flicken bringt dich nur nach Hause. Kaputt heisst neues Teil (braucht_teil(), angebote(), teil_kaufen(), dann reparieren()), das alte geht in die Schrottkiste. Nur Einstellen und Saubermachen braucht kein Teil.
##
## ZWEI GETRENNTE KONTEN (0.2.2), damit es trotz vieler Stuerze spielbar bleibt:
##   FAHRWEISE  Hitze, Ueberdrehen, Burnouts, Kupplung schnalzen, mageres Gemisch, trockene Kette, Bordsteine mit Tempo und viele Kilometer machen MECHANIK kaputt: takt()
##   STURZ      sturz(): macht nur Kleinkram (Lenker, Hebel und Raste krumm, Kratzer, Auspuff verschrammt, Spiegel oder Blinker ab). Das Moped faehrt immer weiter, und beim Aufheben biegt der Fahrer alles grob gerade (aufgehoben()).
##              Nur ein harter Einschlag (STUFE.hart) trifft EIN groesseres Teil (Felge, Gabel, Reifen, Kuehler), danach ist Schonzeit. Kolben und Motor gehen vom Stuerzen nie kaputt.
## ABLAUF je Defekt: Ursachen sammeln sich an -> WARNUNG (Teil faengt an zu spinnen, sanft fahren zoegert es hinaus) -> DEFEKT -> GEFLICKT am Strassenrand (Notlauf, haelt bis nach Hause) -> repariert
## HITZE: bike.gd klemmt den Kolben, wenn waerme.gd "Schluss" meldet. Jeder Klemmer kostet etwas Kraft, der letzte (STUFE.klemmer) ist ein Kolbenfresser: dann hilft nur Abschleppen. E Ride: der Regler schaltet ab und brennt irgendwann durch.
## BENZIN (bike/tank.gd): auf Reserve und mit leerem Tank faengt nichts Neues an und keine Flickstelle geht auf (_tank()), damit nie zwei Sorgen auf einmal kommen. Umgekehrt wartet tank.gd mit seiner Meldung, solange redet() stimmt, und gibt die Taste her, solange aktion() nicht leer ist.
## Im Auftrag (_schuetzt(), nicht endlos: SCHUTZ_S) und in den ersten SCHON_S Sekunden mit einem neuen Moped faengt nichts Neues an. Nur wer den Motor ueberhitzt, ist selbst schuld.
## TEILE TAUSCHEN heilt nichts: ein ausgebautes Teil nimmt seinen Schaden mit ins Regal (_weglegen(), Fach "regal") und bringt ihn beim Einbauen wieder mit. Garage: nach jedem Umbau umgebaut(moped) rufen, regal_schaden(moped, teil) sagt, was ein Teil im Regal hat.
## PREIS eines Ersatzteils (_preis()): bis zum Serienpreis voll, darueber stark gebremst. Ein teurer Tuning-Zylinder wird im Tausch neu geschliffen, nicht neu gekauft.
## EINFAHREN (0.2.3): neuer Kolben oder Zylinder = EIN_S Fahrzeit ohne hohe Drehzahl. Restzeit je Teil in pannen.ein {id: s}, 0 = eingefahren. Kurz hochdrehen macht nichts, erst langes Uebertreiben klemmt (_ein_takt). einfahren(moped) -> {} oder {rest, anteil, stufe 0..2, kurz, text}. Die Automatik schaltet solange frueher hoch (motor.schonen)
## UNFERTIG (0.2.3): fehlt dem Motor ein Teil (bike/motorsatz.gd, conf.baustelle), springt er nicht an. baustelle() -> [Teil, ...]. Gilt auch, wenn der Ersteller der Lobby Schaeden ausgeschaltet hat
##
## LESEN    zustand(slot) 0..1 · defekte() [{id, slot, name, text, schwere 1-3, symptom, erklaerung, stufe "warnung"|"defekt"|"geflickt", rest (s bzw. km), flicken (Text), flicken_s, geht (am Rand zu flicken), selbst, wieder (Flicken hat aufgegeben)}]
##          faktor {...} siehe NEUTRAL · anzeige() [{gruppe, name, stufe 1 gelb | 2 rot, text, id}] fuers HUD, leer wenn alles gut ist · temperatur() {grad, teil, stufe 0-3, anteil 0..1, text, rest s} · teile() Liste fuer Werkstatt/Handy · aktion() Fortschritt beim Flicken
##          haltbarkeit(teil_id) 1 = wie Serie, haelt_km(teil_id) grobe km bis zum Wechsel: der Balken in der Werkstatt ist der Wert, mit dem hier gerechnet wird
##          kosten(slot, "selbst"|"werkstatt") Euro · dauer(slot, art) s · kosten_alles(art) · schulden() Euro · fahrbereit() · liegen() = Moped kommt nicht mehr vom Fleck
##          pflege(moped) [{id, name, was, stand 0 gut | 1 bald dran | 2 ueberfaellig, wort, folge, mittel, mittel_name, da, sekunden, anteil, slots}] · pflege_satz(moped) hoechstens ein Satz fuer die Heimkehr · mittel(id) so oft reicht es noch · schrott() {n, wert}
##          braucht_teil(slot) neues Teil noetig? · angebote(slot) [{guete, name, preis, haltbar, zustand, kredit}] · ersatzteile(slot) im Regal
##          spur() {kratzer, lenker, hebel, raste, auspuff} vom Stuerzen · zeichen() 0..7 fuer die Mitspieler (net/net.gd): Bit 1 Dampf oder Rauch, Bit 2 liegt mit Panne, Bit 4 Notlauf
## TUN      notreparatur(id) sofort (im Spiel: stehen bleiben und "interagieren" halten, der Fahrer schraubt dann neben dem Moped: schrauben.gd) · reparieren(slot, art) -> bool: baut das Teil aus dem Regal ein. Liegt keins da, kauft es gleich ein normales neues dazu · reparieren_alles(art) -> bool
##          abschleppen() -> bool · kosten_abschleppen() · teil_kaufen(slot, moped, guete "normal") -> bool (ins Regal, Einbau dann kostenlos) · pflegen(punkt, moped) -> bool · mittel_kaufen(id) -> bool · schrott_verkaufen() -> int
##          sturz(m/s, seite) · aufgehoben() · biegen(0..1) Lenker waehrend der Bewegung geradebiegen · schaden(slot, menge 0..1, grund) fuer andere Module · tilgen(betrag) angeschriebenes Geld zurueckzahlen · bestrafe(id) Defekt sofort ausloesen (Tests, Story)
## ANDERE MOPEDS  zustand/defekte/kosten/reparieren/teile/dauer nehmen als letzten Wert eine Moped-id.
## SIGNALE  warnung(d) · defekt(d) · geflickt(d) · repariert(slot) · geaendert (irgendwas neu, z. B. fuer Balken)
## ANSCHLUSS: bike.gd legt den Knoten "verschleiss" in setup() an und ruft neu(); _rechne() gibt die Faktoren mit bike.faktoren(faktor) weiter, dort und in engine.gd verschleiss(f) wirken sie.
## Leihmopeds (Probefahrt, Auftraege), Menue und fremde Mopeds: Pause, nichts nutzt ab, nichts heilt.
## `rabatt` 0..1 auf den Arbeitslohn setzt die Spaetschicht. `sperre` = true: es geht nichts Neues kaputt, auch nicht durch Hitze (Tutorial, Zwischenszenen).

signal warnung(d: Dictionary)
signal defekt(d: Dictionary)
signal geflickt(d: Dictionary)
signal repariert(slot: String)
signal geaendert

const SFX := "res://scripts/audio/sfx.gd"                      ## erst bei Bedarf laden (braucht die Autoloads)
const DATEI := "res://data/defekte.json"
## tempo = wie schnell Teile altern · quaal = Faktor auf Schaden durch Uebertreiben · pflege = wie schnell Pflege faellig wird · klein/gross = Mindestabstand in s Fahrzeit · ruhe = wer nicht uebertreibt, hat so viel mal laenger Ruhe · warn = Vorwarnzeit-Faktor · gleichzeitig = offene Defekte
## hart = Aufprall in m/s, ab dem ein groesseres Teil etwas abbekommt, schon = Schonzeit danach in s · klemm_s = so lange kuehlt er nach einem Klemmer ab · klemmer = beim wievielten Klemmer ist es ein Kolbenfresser
const STUFE := {
	locker = {tempo = 0.5, quaal = 4.0, pflege = 0.7, klein = 1200.0, ruhe = 3.5, gross = 9000.0, warn = 1.6, gleichzeitig = 1, hart = 15.0, schon = 2400.0, klemm_s = 20.0, klemmer = 5},
	normal = {tempo = 1.0, quaal = 9.0, pflege = 1.0, klein = 600.0, ruhe = 3.5, gross = 5400.0, warn = 1.25, gleichzeitig = 2, hart = 13.0, schon = 1200.0, klemm_s = 26.0, klemmer = 4},
	realistisch = {tempo = 2.0, quaal = 14.0, pflege = 1.3, klein = 600.0, ruhe = 2.0, gross = 2700.0, warn = 1.0, gleichzeitig = 3, hart = 11.0, schon = 600.0, klemm_s = 34.0, klemmer = 3}}
## UEBERTREIBEN in Punkten je Einheit (Einheiten siehe defekte.json "_hilfe", meist Minuten). ABKLINGEN Punkte je Minute gehen von selbst weg. Bis GEDULD passiert nichts, erst darueber zaehlt der Schaden. Eine Minute Burnout am Stueck = 1 Punkt
const MUTWILLE := {burnout = 1.0, hitze = 1.6, begrenzer = 1.2, drehzahl = 0.4, mager = 0.4, schleifen = 0.5, drift = 0.12, kratzen = 0.10, knallen = 0.04, landung = 0.10, kante = 0.25, schalt_hart = 0.2, leer = 0.3, heck = 0.4}
const HALB := {vollgas = 0.25, last_welle = 0.3, last_motor = 0.3, last_kupplung = 0.3, last_kette = 0.3, wheelie = 0.1, holper = 0.3}      ## zaehlt immer ein bisschen, voll erst beim Uebertreiben
const WERKSGRENZE := 0.8                                       ## gedrosselt (Beta, Jetforce) und der Begrenzer liegt unter diesem Anteil der Hoechstdrehzahl der Kurbelwelle: zaehlt nicht
const ABKLINGEN := 0.16
const GEDULD := 1.0
const PFLEGE_S := 10800.0                                      ## alle 3 h Fahrzeit
const SPUERBAR := 1.67                                         ## Pflege nach 5 h noch nicht gemacht: ab jetzt merkt man es
## Solange die Garage keine Pflegeseite hat, macht die Spaetschicht das nebenbei: nichts wird ueberfaellig. Die Seite setzt das beim Start auf true
static var pflege_seite := true                 ## seit die Seite "Pflege" in der Garage fertig ist, gilt vergessene Pflege immer (Pruefstaende stellen es zum Vergleich ab)
const LAST_FREI := [0.10, 0.15]; const LAST_HOCH := 1.25; const LAST_MIN := 0.25      ## PS je Kubik ohne Abzug [Zweitakter, Viertakter], wie steil es faellt, Untergrenze
const HALTBAR := [1.0, 1.0, 0.9, 0.78, 0.68, 0.6, 0.52]       ## je Teile-Stufe: Rennteile bringen mehr und halten kuerzer. Einzelne Teile stehen in der JSON oder in parts.json (Feld haltbar)
const SCHON_S := 600.0                                         ## die ersten 10 min Fahrzeit mit einem neuen Moped geht nichts kaputt
const SANFT := 0.4                                             ## Warnung: wer sanft faehrt, hat 2,5-mal so lange Zeit
const KREDIT := 400                                            ## so viel schreibt die Spaetschicht an; was dich liegen laesst, repariert sie trotzdem
const SCHUTZ_S := 480.0                                        ## so lange schuetzt ein Auftrag vor neuen Schaeden, Fahrzeit zaehlt 0,4-fach: 20 min. Wer uebertreibt, hat gar keinen Schutz. Ein fertiger Auftrag fuellt es wieder auf, Abbrechen nicht
const TAUSCH := 0.25                                            ## Ersatz fuer teure Tuningteile: Grundpreis x (Preis / Grundpreis) ^ TAUSCH
const TILGUNG := 0.25                                          ## Anteil jeder Einnahme, der auf die Serviette geht
const EINGESTELLT_KM := 90.0                                   ## so lange haelt die gute Einstellung aus der Werkstatt
const NEUTRAL := {leistung = 1.0, aussetzer = 0.0, kupplung = 1.0, bremse_v = 1.0, bremse_h = 1.0, grip_v = 1.0, grip_h = 1.0, feder_v = 1.0, feder_h = 1.0, daempf_v = 1.0, daempf_h = 1.0,
	zieht = 0.0, licht = 1.0, ruecklicht = 1.0, antrieb = 1.0, antrieb_verlust = 0.0, springt = 0.0, schaltzeit = 1.0, gas = 1.0, an = 1.0, hebel = 1.0, rundlauf_v = 0.0, rundlauf_h = 0.0,
	roll_v = 1.0, roll_h = 1.0, luft_v = 1.0, luft_h = 1.0, schraeg = 0.0, hitze = 0.0, nass = 1.0, laut = 0.0, rauch = 0.0, flackern = 0.0, flackern_h = 0.0, ruettelt = 0.0, schleift = 0.0,
	kennzeichen = 1.0, spiegel = 1.0, blinker = 1.0}
const SPUR := {kratzer = 0.0, lenker = 0.0, hebel = 0.0, raste = 0.0, auspuff = 0.0, krumm = 0.0}      ## Sturzspuren. lenker, raste: + rechts, - links. krumm 1 = noch nicht geradegebogen
const NULLEN := {aus = "an", kein_gas = "gas", kein_hebel = "hebel"}
const HUD := {zuendung = "motor", gemisch = "motor", hitze = "motor", motor = "motor", gross = "motor", zug = "zug", auspuff = "auspuff", kupplung = "antrieb", kette = "antrieb", reifen = "reifen", raeder = "reifen",
	bremse = "bremse", fahrwerk = "fahrwerk", licht = "licht", sturz = "rahmen", kennzeichen = "kennzeichen"}
const EIN_S := 600.0                                           ## so lange dauert das Einfahren (s Fahrzeit)
const EIN_HOCH := 0.72                                         ## Anteil der Drehzahl, die die Kurbelwelle aushaelt: darueber ist es fuer einen neuen Kolben zu viel. S51: 53 km/h im letzten Gang
const EIN_SCHALT := 0.70                                       ## ab hier schaltet die Automatik beim Einfahren frueher hoch (engine.gd schonen), bei Handschaltung kommt der Pfeil
const EIN_ZU := [25.0, 55.0, 85.0]                             ## Konto in s: erste Warnung, letzte Warnung, ab hier kann er klemmen. Vollgas auf der Geraden zaehlt gut halb, der Begrenzer voll
const EIN_AB := 0.6                                            ## so schnell baut es sich wieder ab
const EIN_KRAFT := 0.97                                        ## so viel Kraft hat er ganz am Anfang
const EIN_PLATZ := ["kolben", "zylinder"]
const Satz := preload("res://scripts/bike/motorsatz.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Krumm := preload("res://scripts/bike/krumm.gd")
const Schrauben := preload("res://scripts/bike/schrauben.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const CREW := ["Toni", "Jessi", "Olaf"]

static var _d := {}                                            ## Inhalt der JSON
static var _def: Array = []; static var _def_id := {}; static var _urs := {}; static var _teil_idx := {}

var faktor := NEUTRAL.duplicate()
var rabatt := 0.0
var sperre := false
var immer := false                                             ## auch bei Fernsteuerung (bike.drive) rechnen: nur Tests
var stumm := false                                             ## keine Texte (Simulation)
var fortschritt := 0.0                                         ## 0..1 beim Flicken am Strassenrand
var b: RigidBody3D
var moped := ""
var _meine: Array = []                                         ## die Defekte, die dieses Moped haben kann
var _conf := {}; var _f := {}                                  ## Moped-Eintrag im Spielstand und sein Fach "pannen"
var _von_hand := false                                         ## an(conf) gerufen: laeuft ohne Moped (Simulation)
var _summe := {}; var _qual := {}; var _quaal := 0.0; var _t := 0.0; var _pruef := 0.0; var _an_war := false
var _rng := RandomNumberGenerator.new()
var _landung := {}; var _klemmte := false; var _gang := -1; var _durch_v := false; var _durch_h := false; var _kante := 0.0; var _smax_v := 0.0; var _smax_h := 0.0
var _mission := false; var _gesucht := 0; var _schraub := Schrauben.new(); var _brems_alt := 1.0; var _brems_warn := false; var _krumm_v: Node; var _frz := 0.0; var _zonen := {}
var _flick := ""; var _losgelassen := true; var _hinweis_t := 0.0
var _baut: Array = []; var _bau_t := 0.0; var _ein_zu := 0.0; var _ein_warn := 0; var _ein_z := 0.0; var _ein_teil := false
var _licht_war := true; var _licht_gemerkt := false; var _flacker := 0.0; var _heck_aus := false
var _sagt_t := 0.0; var _gesagt: Array = []
var _frng := RandomNumberGenerator.new()
var _tilgt := false; var _rohr: Node3D; var _rz := 0.0; var _fz := 0.0; var _rauchart := "blau"
var _knaelle := 0.0; var _kratzer := 0.0; var _kr_alt := 0.0; var _ruecke := 0; var _kick_t := 0.0; var _steht := 0.0; var _schob := 0.0; var _anhaenger := false

# ------------------------------------------------------------------------------------------------ Daten
static func daten() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(DATEI)); _def = _d.defekte; var neu: Array = []
		for x: Dictionary in _def:
			if x.has("auch") and not _def_id.has(x.id):                                 # Beta und Jetforce haben keinen eigenen Kolben-Platz: dort sitzt der Schaden am Zylinder. Ebenso Kuehler/Kuehlung und Regler/Controller
				var y := x.duplicate(true); y.id = x.id + "_" + x.auch; y.slot = x.auch; y.statt = x.slot; y.art_id = x.id; y.erase("auch"); if x.has("auch_anteil"): y.reparatur.teil = float(x.auch_anteil)
				neu.append(y)
			_def_id[x.id] = x
		_def.append_array(neu)
		for x: Dictionary in _def:
			_def_id[x.id] = x; var nr := PackedInt32Array(); var r := PackedFloat32Array()
			for k: String in x.ursachen:
				if not _urs.has(k): _urs[k] = _urs.size()
				nr.append(_urs[k]); r.append(1.0 / float(x.ursachen[k]))
			x.nr = nr; x.r = r
	return _d
static func def(id: String) -> Dictionary: daten(); return _def_id.get(id, {})
## Derselbe Schaden mit den Saetzen fuer dieses Moped (JSON "anders"): Scheibenbremse, Roller-Kupplung und Einspritzung flickt man anders als bei der Simson. Nur zum Anzeigen, gerechnet wird mit def()
static func fuer(x: Dictionary, bike: String) -> Dictionary:
	if not x.has("anders"): return x
	var k := "%s/%s" % [x.id, bike]; if _fuer.has(k): return _fuer[k]
	var y := x; for ks: String in x.anders: if bike in ks.split(","): y = x.duplicate(true); y.merge(x.anders[ks], true); y.notreparatur.text = x.anders[ks].get("flicken", y.notreparatur.text); y.vorwarnung.text = x.anders[ks].get("warnung", y.vorwarnung.text)
	_fuer[k] = y; return y
static var _fuer := {}
## Hat dieses Moped so ein Teil? Die E Ride hat keinen Zylinder und keine Zuendkerze: nichts davon geht kaputt oder steht in einer Liste
static func hat_slot(bike: String, slot: String) -> bool:
	var g := _spiel(); var s: Variant = g.catalog.get("bikes", {}).get(bike, {}).get("stock") if g else null; if not s is Dictionary or s.is_empty(): return true
	if s.has(slot): return true
	var e: Dictionary = daten().eigen.get(slot, {}); return not e.is_empty() and (bike in e.mopeds or "*" in e.mopeds) and not s.has(e.get("statt", "-"))
const NICHT_AM_ROLLER := ["kupplung_zug", "speichen_lose"]      ## Fliehkraftkupplung ohne Hebel, Gussräder ohne Speichen
const NICHT_VIERTAKT := ["bremszug_v", "bremse_h_los", "unterbrecher", "kondensator", "kerze_veroelt", "kerze_bruecke", "ziehkeil", "speichen_lose", "schwimmer"]      ## Ninja: Viertakter verölt keine Kerze, richtiges Getriebe, Gussräder, Scheibenbremsen, Einspritzung statt Vergaser
const ALTE_TECHNIK := ["bremszug_v", "bremse_h_los", "unterbrecher", "kondensator"]      ## Seilzug-Bremsen und Unterbrecher: haben E Ride und Beta nicht
static func _passt(x: Dictionary, bike: String) -> bool:
	if x.has("mopeds") and not bike in x.mopeds or x.has("nicht") and bike in x.nicht: return false
	if not hat_slot(bike, x.slot) or x.has("statt") and hat_slot(bike, x.statt): return false
	var g := _spiel(); if g == null: return true
	if x.id in NICHT_AM_ROLLER and g.stufenlos(bike): return false
	if x.id in NICHT_VIERTAKT and str(g.catalog.get("bikes", {}).get(bike, {}).get("antrieb", "")) == "viertakt": return false
	return not (x.id in ALTE_TECHNIK and g.catalog.get("bikes", {}).get(bike, {}).has("klein_kmh")) and not (x.id == "gaszug" and g.elektrisch(bike))
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
static func katalogteil(id: String) -> Dictionary:
	if _teil_idx.is_empty():
		var g := _spiel(); if g: for p: Dictionary in g.catalog.get("parts", []): _teil_idx[p.id] = p
	return _teil_idx.get(id, {})
static func slot_name(slot: String) -> String:
	var g := _spiel(); if g: for s: Dictionary in g.catalog.get("slots", []): if s.id == slot: return s.name
	var e: Dictionary = daten().eigen.get(slot, {}); return str(e.get("name", slot.capitalize()))
## Zustand eines beliebigen Mopeds ohne Knoten (Handy, Menue). Alte Spielstaende: alles 1.0
static func zustand_von(bike: String, slot: String) -> float:
	var g := _spiel(); return clampf(float(g.state.get("bikes", {}).get(bike, {}).get("zustand", {}).get(slot, 1.0)), 0.0, 1.0) if g else 1.0

func modus() -> String:
	var g := _spiel(); var s: String = str(g.regel("verschleiss")) if g else "normal"; return s if STUFE.has(s) or s == "aus" else "normal"
func _stufe() -> Dictionary: return STUFE.get(modus(), STUFE.locker)

# ------------------------------------------------------------------------------------------------ Aufbau
func _init() -> void: add_to_group("verschleiss"); name = "verschleiss"; daten(); _frng.seed = 5
func _ready() -> void:
	if b == null: b = get_parent() as RigidBody3D
	var ev := get_node_or_null("/root/Events"); if ev == null: return
	ev.crash.connect(_sturz)
	ev.mission_started.connect(func(_x: Dictionary) -> void: _mission = true); ev.mission_ended.connect(func(_x: Dictionary, ok: bool) -> void: _mission = false; if ok and not _f.is_empty(): _f.schutz = 0.0)
	ev.wanted_changed.connect(func(n: int) -> void: _gesucht = n); ev.money_changed.connect(_geld)
	ev.zone_entered.connect(func(id: String, _x: Dictionary) -> void: _zonen[id] = true); ev.zone_left.connect(func(id: String) -> void: _zonen.erase(id))

## Ohne Moped betreiben (Simulation, Tests): conf = Eintrag wie Game.state.bikes[id]
func an(conf: Dictionary) -> void: _von_hand = true; _binde(conf)

## Laeuft das hier gerade? Nur am Moped des Spielers, nie an fremden, nie bei Vorfuehrungen
func laeuft() -> bool:
	if _von_hand: return true
	var g := _spiel(); if g == null or b == null or not is_same(g.player, b) or b.remote or modus() == "aus" or not bool(g.regel("pannen")) or (not immer and not (b.drive as Dictionary).is_empty()): return false      # pannen = false gibt es nur noch fuer Pruefstaende
	return g.state.get("bikes", {}).has(b.cfg.get("bike", "")) and not _geliehen()
## Leihmoped (Probefahrt, Auftrag "Tonis Umbau"): da geht nichts kaputt, und am eigenen aendert sich nichts
func _geliehen() -> bool:
	if b.cfg.get("leihe", false): return true
	var j := get_tree().get_first_node_in_group("jobs"); return j != null and j.get("_leih_an") == true

func _binde(conf: Dictionary) -> void:
	_conf = conf; moped = str(conf.get("bike", "s51")); _qual.clear(); _summe.clear(); _flick = ""; fortschritt = 0.0
	_meine = _def.filter(func(x: Dictionary) -> bool: return _passt(x, moped))
	if not conf.has("zustand") or not conf.zustand is Dictionary: conf.zustand = {}
	var neu: bool = not conf.has("pannen") or not conf.pannen is Dictionary or not conf.pannen.has("last")
	if neu: conf.pannen = {v = 2, saat = randi() % 1000000 if not stumm else hash(moped) % 1000000}
	_f = conf.pannen
	for k: String in ["last", "schwelle", "n", "teile", "weg", "lager", "regal", "ersatz", "ersatz_g", "guete", "pflege"]: if not _f.get(k) is Dictionary: _f[k] = {}
	for k: String in ["saat", "km", "zeit", "ruhe", "gross", "sturz", "geduld", "gut", "klemmt", "schutz"]: if not (_f.get(k) is float or _f.get(k) is int): _f[k] = 0.0
	if not _f.get("liste") is Array: _f.liste = []
	if not _f.get("spur") is Dictionary: _f.spur = {}
	for k: String in SPUR: if not (_f.spur.get(k) is float or _f.spur.get(k) is int): _f.spur[k] = SPUR[k]
	if int(_f.get("v", 1)) < 2: _f.v = 2; _f.sturz = 0.0; conf.zustand.erase("fussrasten")      # Spielstand vor 0.2.2: verbogene Lenker und Rasten sind jetzt Sturzspuren und fallen unten aus der Liste
	_f.liste = (_f.liste as Array).filter(func(e: Variant) -> bool: return e is Dictionary and _def_id.has(e.get("id", "")) and int(e.get("stufe", 0)) in [1, 2, 3] and _passt(def(e.id), moped))
	for e: Dictionary in _f.liste: e.merge({rest = 0.0, start = 10.0, flick = 0})
	if neu:
		var z0 := _markt_moped(); if z0 < 0.97: _f.zeit = SCHON_S * 0.6                                                  # Moped vom Gebrauchtmarkt: alles schon etwas muede
		for x: Dictionary in _meine:
			_rng.seed = hash([_f.saat, x.id]); _schwelle(x.id)
			if z0 < 0.97 and not _conf.zustand.has(x.slot): _conf.zustand[x.slot] = snappedf(clampf(z0 + _rng.randf_range(-0.12, 0.10), 0.3, 1.0), 0.001)
			_f.last[x.id] = float(x.get("start", _rng.randf_range(0.0, 0.32))) * float(_f.schwelle[x.id]) if x.get("art", "") != "sturz" else _rng.randf_range(0.0, 0.8) * float(_f.schwelle[x.id])
			_alt_start(x)
	_ein_start(neu)
	for k: String in _punkte(moped): if not (_f.pflege.get(k) is float or _f.pflege.get(k) is int): _f.pflege[k] = 0.0
	_quaal = 0.0; _ein_zu = 0.0; _ein_warn = 0; _bau_t = 0.0; _teile_pruefen(); _rechne(); _krumm_v = null

## gebrauchte Teile starten nicht bei null
func _alt_start(x: Dictionary) -> void:
	if not _f.schwelle.has(x.id): _schwelle(x.id)      # Defekt ist erst mit einem Update dazugekommen
	var z := zustand(x.slot); if z < 0.95 and x.get("art", "") != "sturz": _f.last[x.id] = maxf(float(_f.last.get(x.id, 0.0)), (1.0 - z) * float(x.abnutzung) * float(_f.schwelle[x.id]))
func _schwelle(id: String) -> void:
	_rng.seed = hash([_f.saat, id, int(_f.n.get(id, 0))]); _f.schwelle[id] = snappedf(_rng.randf_range(0.78, 1.3), 0.001)

func _markt() -> Dictionary:
	var g := _spiel(); var m: Variant = g.state.get("jobs", {}).get("markt", {}).get("zustand", null) if g and not _von_hand else null; return m if m is Dictionary else {}
func _markt_moped() -> float: return float(_markt().get("moped/" + moped, 1.0))

## Wurde ein Teil getauscht? Das alte geht mit seinem Zustand ins Regal, das neue bringt seinen mit.
func _teile_pruefen() -> void:
	for s: String in _conf.get("parts", {}):
		var id: String = str(_conf.parts[s]); var alt: String = str(_f.teile.get(s, id)); if id == alt: continue
		var ab: String = str(_f.weg.get(s, "")); var m := _markt(); var g := _spiel(); var im_markt: bool = g != null and not _von_hand and g.state.get("jobs", {}).has("markt")
		var echt := ab if ab != "" else alt                                        # abgefallenes Teil: das Original war gemeint
		if ab == "":
			if im_markt: m[moped + "/" + echt] = snappedf(zustand(s), 0.01)
			else: _f.lager[echt] = snappedf(zustand(s), 0.01)
		_weglegen(s, echt); _f.weg.erase(s); _f.teile[s] = id
		var z := clampf(float(m.get(moped + "/" + id, 1.0)) if im_markt else float(_f.lager.get(id, 1.0)), 0.05, 1.0)
		if ab != "" and id == ab: z = 1.0
		if s in EIN_PLATZ and _f.get("ein") is Dictionary and not _f.ein.has(id): _f.ein[id] = EIN_S; _ein_zu = 0.0; _ein_warn = 0; _ein_teil = false
		_conf.zustand[s] = z; _qual.clear(); _hervorholen(s, id)
		for x: Dictionary in _meine: if x.slot == s: _f.last[x.id] = 0.0; _alt_start(x)
		repariert.emit(s)
	_f.teile = (_conf.get("parts", {}) as Dictionary).duplicate(); _baut = Satz.baustelle(_conf)

const RIEFEN := "zylinder_riefen"
## Plaetze, an denen dieser Schaden mit repariert werden muss (Fresser: Kolben und Zylinder). mit_ok = dort steckt inzwischen ein anderes Teil
static func mit(e: Dictionary) -> String: return "" if e.get("mit_ok", false) else str(def(e.get("id", "")).get("reparatur", {}).get("mit", ""))
## Kaputt bleibt kaputt, auch im Regal: das ausgebaute Teil nimmt Schaden, Klemmer und Qualitaet mit. Sturz-Kleinkram (Spiegel, Blinker) nicht
func _weglegen(s: String, id: String) -> void:
	var l: Array = _im_slot(s).filter(func(e: Dictionary) -> bool: return def(e.id).get("art", "") != "sturz" and not def(e.id).get("weg", false)); var r := {}; _loesche(s)
	for e: Dictionary in _f.liste: if mit(e) == s: e.mit_ok = true; l.append(_riefen())                      # Zylinder raus, der gefressene Kolben bleibt drin: beide haben etwas abbekommen
	for e: Dictionary in l:
		var m := mit(e); if m == "" or m == s: continue
		e.mit_ok = true; if hat_slot(moped, m) and not _im_slot(m).any(func(q: Dictionary) -> bool: return q.id == RIEFEN): _f.liste.append(_riefen()); _conf.zustand[m] = minf(zustand(m), 0.3)
	if not l.is_empty(): r.liste = l
	if s in [def(_hier("kolben_klemmer")).slot, def(_hier("regler_durch")).slot] and float(_f.klemmt) > 0.0: r.klemmt = _f.klemmt; _f.klemmt = 0.0
	if _f.guete.has(s): r.guete = _f.guete[s]; _f.guete.erase(s)
	if r.is_empty(): _f.regal.erase(id)
	else: _f.regal[id] = r
static func _riefen() -> Dictionary: return {id = RIEFEN, stufe = 2, rest = 0.0, start = 8.0, flick = 0}
func _hervorholen(s: String, id: String) -> void:
	var r: Variant = _f.regal.get(id); _f.regal.erase(id); if not r is Dictionary: return
	if r.get("liste") is Array: for e: Variant in r.liste: if e is Dictionary and def(str(e.get("id", ""))).get("slot", "") == s and int(e.get("stufe", 0)) in [1, 2, 3]: e.merge({rest = 0.0, start = 10.0, flick = 0}); _f.liste.append(e)
	if r.has("klemmt"): _f.klemmt = maxf(float(_f.klemmt), float(r.klemmt))
	if r.has("guete"): _f.guete[s] = float(r.guete)
## Gleich nach einem Umbau abgleichen (in der Garage steht das Spiel, der Takt kaeme zu spaet)
func umgebaut(m := "") -> void:
	var c := _fach_von(m); if c.is_empty() or not c.get("pannen") is Dictionary or not c.pannen.has("teile"): return
	if is_same(c, _conf):
		if c.parts != _f.teile or not _baut.is_empty(): _teile_pruefen(); _rechne(); geaendert.emit()
	elif c.parts != c.pannen.teile: var v: Node3D = (get_script() as GDScript).new(); v.stumm = true; v.process_mode = PROCESS_MODE_DISABLED; add_child(v); v._binde(c); v.free()
## Hat ein ausgebautes Teil einen Schaden? {} oder wie in defekte()
func regal_schaden(m: String, id: String) -> Dictionary:
	var r: Variant = _fach_von(m).get("pannen", {}).get("regal", {}).get(id); if not r is Dictionary or not r.get("liste") is Array: return {}
	for e: Variant in r.liste: if e is Dictionary and int(e.get("stufe", 0)) >= 2 and not def(str(e.get("id", ""))).is_empty(): return _info(e, m)
	return {}
## Neu gekauft: von einem frueheren Teil gleicher Art haengt nichts mehr daran
static func vergiss(m: String, id: String) -> void:
	var g := _spiel(); var f: Variant = g.state.get("bikes", {}).get(m, {}).get("pannen") if g else null
	if f is Dictionary: for k: String in ["regal", "lager", "ein"]: if f.get(k) is Dictionary: f[k].erase(id)
	var z: Variant = g.state.get("jobs", {}).get("markt", {}).get("zustand") if g else null; if z is Dictionary: z.erase(m + "/" + id)

func _teil(slot: String) -> Dictionary: return katalogteil(str(_f.get("weg", {}).get(slot, _conf.get("parts", {}).get(slot, ""))))
## Wie lange haelt ein Teil? 1 = wie Serie. Kommt aus parts.json (Feld haltbar), sonst aus defekte.json, sonst nach Stufe. Genau damit rechnet takt()
static func haltbarkeit(id: String) -> float:
	var t := katalogteil(id); if t.has("haltbar"): return clampf(float(t.haltbar), 0.2, 5.0)
	return float(daten().haltbar.get(Satz.grund(id), HALTBAR[clampi(int(t.get("level", 0)), 0, 6)]))
## Wie viel holt der Motor aus jedem Kubik? Je mehr PS aus demselben Hubraum, desto kuerzer halten Kolben und Laufbuchse. 1 = bis hierher haelt er wie Serie, darueber faellt es ab.
## Richtwerte aus der Praxis (0.2.3): Serie rund 40.000 km, 50er Sport mit 6 PS 15.000 km je Kolben, 90er mit 15 PS 10.000 bis 15.000 km, 120er hoechstens 10.000 km, Rennmotoren staendig pruefen. Fuers Spiel gestaucht, unter ein Viertel faellt es nie.
static func last(ps: float, ccm: float, viertakt: bool) -> float:
	var x := ps / maxf(ccm, 1.0); var frei: float = LAST_FREI[1 if viertakt else 0]
	return 1.0 if x <= frei else maxf(pow(frei / x, LAST_HOCH), LAST_MIN)
static func last_von(conf: Dictionary) -> float:
	var p := Motor.params(conf); if p.antrieb == "elektro": return 1.0
	var ps := 0.0; for c: Vector3 in Dyno.curve(conf): ps = maxf(ps, c.y)
	return last(ps, float(p.ccm), p.antrieb == "viertakt")
## Grobe Kilometer bis zum Wechsel, gepflegt und normal gefahren, in der Stufe Normal (fuer die Werkstatt). 0 = nutzt sich nicht ab
static func haelt_km(id: String) -> int:
	var t := katalogteil(id); var k := 0.0; for x: Dictionary in daten().defekte: if x.slot == t.get("slot", "") and x.ursachen.has("km") and float(x.reparatur.teil) > 0.5 and (k == 0.0 or float(x.ursachen.km) < k): k = float(x.ursachen.km)
	return roundi(2.0 * k * haltbarkeit(id) / float(STUFE.normal.tempo) / 10.0) * 10
func _haltbar(slot: String) -> float:
	if not _qual.has(slot):
		var h := haltbarkeit(str(_teil(slot).get("id", ""))) * float(_f.guete.get(slot, 1.0)); if slot in ["kolben", "zylinder"] and _conf.get("parts", {}).has("zylinder"): h *= last_von(_conf)      # es zaehlt, was der ganze Motor am Ende leistet, nicht das einzelne Teil
		_qual[slot] = h
	return _qual[slot]

# ------------------------------------------------------------------------------------------------ Takt
func _physics_process(dt: float) -> void:
	if b == null or _von_hand: return
	# Spitzen zwischen zwei Messungen merken (billig: ein paar Vergleiche)
	_smax_v = maxf(_smax_v, b.wf.s); _smax_h = maxf(_smax_h, b.wr.s); if b.wf.ob > 0 and b.wf.pen > _kante: _kante = b.wf.pen
	var mo: RefCounted = b.motor; _knaelle += mo.knall_neu; if mo.kratzt > _kr_alt + 0.5: _kratzer += 1.0
	_kr_alt = mo.kratzt
	_t += dt; if _t < 0.1: return
	var z := _t; _t = 0.0
	if b.geparkt: b.kuehlt(z)
	if not laeuft():
		mo.schonen = 0.0; if _an_war: _ruhe()
		_unfertig(); if not _baut.is_empty(): _bau_hinweis(z)
		return
	var c: Dictionary = _spiel().state.bikes[b.cfg.bike]
	if not is_same(c, _conf) or not _an_war: _an_war = true; _binde(c)
	elif c.parts != _f.teile: _teile_pruefen(); _rechne()
	_wirke(z); takt(z, _messen(z)); var mr: bool = mo.running and not mo.aus and not mo.tot; _ein_takt(z, mr and absf(b.st.speed) > 1.5 and not b.st.crashed, mo.rpm() / maxf(float(b.p.n_welle), 1.0) if mr else 0.0)
	mo.schonen = EIN_SCHALT * float(b.p.n_welle) if _ein_rest(_conf) > 0.0 else 0.0
	_flicken(z); _licht(z); _liegen(z); _sagt_t -= z; _rede_t -= z

## Pause (Menue, Leihmoped, Vorfuehrung): faehrt heil, der Spielstand bleibt, wie er ist
func _ruhe() -> void:
	_an_war = false; moped = ""
	_flick = ""; fortschritt = 0.0; faktor = NEUTRAL.duplicate(); if b.has_method("faktoren"): b.faktoren(faktor)
	if _licht_gemerkt: b.st.headlight = _licht_war; _licht_gemerkt = false
	_heck_aus = false; _conf = {}; _f = {}; _baut = []; geaendert.emit()

## Runde ohne Schaeden (oder Pruefstand): nichts geht kaputt, aber ein Motor ohne Kolben laeuft auch dort nicht
func _unfertig() -> void:
	var g := _spiel(); var c: Variant = g.state.get("bikes", {}).get(b.cfg.get("bike", "")) if g and is_same(g.player, b) and not b.remote and (immer or (b.drive as Dictionary).is_empty()) and not _geliehen() else null
	var l: Array = Satz.baustelle(c) if c is Dictionary and c.get("baustelle", false) else []; if l.is_empty() == _baut.is_empty(): return
	_baut = l; _bau_t = 0.0; faktor = NEUTRAL.duplicate(); faktor.an = 1.0 if l.is_empty() else 0.0; if b.has_method("faktoren"): b.faktoren(faktor)
func _bau_hinweis(dt: float) -> void:
	_bau_t -= dt
	if b._gas > 0.3 and _bau_t <= 0.0: _bau_t = 25.0; _melde("Springt nicht an", baustelle_satz(_baut) + " Das baust du in der Werkstatt ein.", "warn")
## Teile, die zum Fahren noch fehlen. m = anderes Moped
func baustelle(m := "") -> Array: return _baut if m == "" or m == moped else Satz.baustelle(_fach_von(m))
static func baustelle_satz(l: Array) -> String:
	var n := l.map(func(q: Dictionary) -> String: return str(q.name)); return "" if n.is_empty() else "Es fehlt: %s." % (n[0] if n.size() == 1 else ", ".join(n.slice(0, -1)) + " und " + n[-1])

# ------------------------------------------------------------------------------------------------ Einfahren
## Was schon da ist, ist eingefahren: das Startmoped, alte Spielstaende, Gebrauchte. Neu ist nur, was danach dazukommt
func _ein_start(neu: bool) -> void:
	if _f.get("ein") is Dictionary: return
	_f.ein = {}; var g := _spiel(); var st: Dictionary = g.catalog.get("bikes", {}).get(moped, {}).get("stock", {}) if g else {}; var frisch: bool = neu and not _von_hand and not _conf.has("original") and not _conf.get("ein_alt", false) and _markt_moped() >= 0.97
	for s: String in EIN_PLATZ:
		if st.has(s): _f.ein[str(st[s])] = 0.0
		var id := str(_conf.get("parts", {}).get(s, "")); if id != "" and not _f.ein.has(id): _f.ein[id] = EIN_S if frisch else 0.0
	if not frisch and g and not _von_hand: for id: Variant in g.state.get("owned", {}).get(moped, {}): if katalogteil(str(id)).get("slot", "") in EIN_PLATZ: _f.ein[str(id)] = 0.0
	_conf.erase("ein_alt")
static func _ein_rest(c: Dictionary) -> float:
	var e: Variant = c.get("pannen", {}).get("ein") if c.get("pannen") is Dictionary else null; var r := 0.0; if not e is Dictionary: return r
	for s: String in EIN_PLATZ: var x: Variant = e.get(str(c.get("parts", {}).get(s, "")), 0.0); if (x is float or x is int) and is_finite(float(x)): r = maxf(r, clampf(float(x), 0.0, EIN_S))
	return r
## {} = eingefahren (oder Runde ohne Schaeden), sonst {rest s, anteil 0..1, stufe 0 gut | 1 zu hoch | 2 gleich klemmt er, kurz (Wort fuers HUD), text}
func einfahren(m := "") -> Dictionary:
	var c := _fach_von(m); if modus() == "aus" or (m == "" or m == moped) and not _von_hand and b != null and not laeuft(): return {}
	var r := _ein_rest(c); if r <= 0.0 or not Satz.baustelle(c).is_empty(): return {}        # springt nicht an: nichts einzufahren
	var s := _ein_warn if is_same(c, _conf) else 0; return {rest = r, anteil = 1.0 - r / EIN_S, stufe = s, kurz = ["", _ein_rat(true), "Gas weg!"][s], text = ["Fahr noch ohne Vollgas.", "Zu hohe Drehzahl. " + _ein_rat(), "Gas weg, sonst klemmt der Kolben!"][s]}
## Ein repariertes Teil ist wieder neu. Gebrauchte aus dem Regal sind schon gelaufen
static func _ein_neu(c: Dictionary, slot: String, z: float) -> void:
	if slot in EIN_PLATZ and z > 0.97 and c.get("pannen") is Dictionary and c.pannen.get("ein") is Dictionary and c.get("parts", {}).has(slot): c.pannen.ein[str(c.parts[slot])] = EIN_S
func _ein_wieder_neu(c: Dictionary) -> void: if is_same(c, _conf): _ein_zu = 0.0; _ein_warn = 0; _ein_teil = false
## faehrt = Motor laeuft und das Moped rollt · x = Drehzahl durch das, was die Kurbelwelle aushaelt
func _ein_takt(dt: float, faehrt: bool, x: float) -> void:
	var r := _ein_rest(_conf); if r <= 0.0: _ein_zu = 0.0; _ein_warn = 0; return
	if not faehrt: _ein_zu = maxf(0.0, _ein_zu - EIN_AB * dt); _ein_stufe(); return
	if r >= EIN_S and not _ein_teil: _ein_teil = true; _melde("Neuer Kolben und Zylinder" if _f.ein.get(str(_conf.parts.get("kolben", "")), 0.0) > 0.0 and _f.ein.get(str(_conf.parts.get("zylinder", "")), 0.0) > 0.0 else "Neuer Zylinder" if _f.ein.get(str(_conf.parts.get("zylinder", "")), 0.0) > 0.0 else "Neuer Kolben", "Fahr ihn 10 Minuten ohne Vollgas ein. Dann hält er lange.", "info")
	for s: String in EIN_PLATZ: var id := str(_conf.parts.get(s, "")); if _f.ein.has(id): _f.ein[id] = maxf(0.0, float(_f.ein[id]) - dt)
	var viel := clampf((x - EIN_HOCH) / (1.0 - EIN_HOCH), 0.0, 1.0); _ein_zu = maxf(0.0, _ein_zu + (dt * (0.3 + viel) if viel > 0.0 else -EIN_AB * dt)); _ein_stufe()
	_ein_z += dt; if _ein_z > 20.0: _ein_z = 0.0; _rechne()
	if _ein_rest(_conf) <= 0.0: _ein_zu = 0.0; _ein_warn = 0; _rechne(); _melde("Eingefahren", "Jetzt darfst du Vollgas geben. Er zieht ein bisschen besser als vorher.", "ok"); return
	var tempo: float = {locker = 1.6, realistisch = 0.75}.get(modus(), 1.0)
	if b and _ein_zu > EIN_ZU[2] * tempo and viel > 0.0 and not sperre and not _schuetzt() and _gesucht <= 0 and float(b.klemmer) <= 0.0 and _frng.randf() < dt * (0.3 + viel) / 25.0:
		_ein_zu = 0.0; _ein_warn = 0; b.klemmen(klemm_s()); _melde("Kolben geklemmt", "Er war noch neu und hat zu viel Vollgas bekommen. Lass ihn kurz abkühlen.", "bad")
## Was hilft gerade? Hochschalten kann nur, wer selbst schaltet und noch einen Gang hat. Automatik und Roller: weniger Gas
func _ein_rat(kurz := false) -> String:
	var m: RefCounted = b.motor if b else null; var hoch: bool = m != null and not (m.auto or m.vario or m.elektro) and m.gear < m.gears.size() - 1
	if hoch: return "Schalte hoch" if kurz else "Schalte einen Gang hoch."
	return "Weniger Gas" if kurz else "Geh etwas vom Gas."
func _ein_stufe() -> void:
	var tempo: float = {locker = 1.6, realistisch = 0.75}.get(modus(), 1.0); var s := 2 if _ein_zu > EIN_ZU[1] * tempo else 1 if _ein_zu > EIN_ZU[0] * tempo else 0
	if s > _ein_warn: _melde(["", "Nicht so hoch drehen", "Gas weg!"][s], ["", "Der Motor ist noch nicht eingefahren. " + _ein_rat(), "Sonst klemmt der Kolben. Fahr kurz gemütlich."][s], "warn"); _ein_warn = s; _rechne()
	elif s < _ein_warn and _ein_zu < EIN_ZU[_ein_warn - 1] * tempo * 0.5: _ein_warn = s; _rechne()

## Neu aufgebautes Moped (bike.setup): Faktoren gelten weiter
func neu() -> void:
	_qual.clear(); _rohr = null; if (_an_war or not _baut.is_empty()) and b and b.has_method("faktoren"): b.faktoren(faktor)

## Was ist in den letzten dt Sekunden passiert? Einheiten siehe defekte.json "_hilfe"
## Gedrosselt ab Werk: Der Begrenzer greift weit unter dem, was der Motor aushaelt. Der Tacho blinkt dann auch nicht
static func werksdrossel(p: Dictionary) -> bool: return float(p.get("schnalz", 1.0)) <= 0.0 and float(p.get("n_max", 0.0)) < float(p.get("n_welle", 0.0)) * WERKSGRENZE
func _messen(dt: float) -> Dictionary:
	var s: RefCounted = b.st; var m: RefCounted = b.motor; var p: Dictionary = b.p; var v := absf(float(s.speed)); var boden: bool = s.contact_f or s.contact_r
	var u := {}; var mi := dt / 60.0; var km := v * dt / 1000.0 if boden else 0.0
	if s.crashed: return u
	if v > 1.0 or (s.engine_on and s.throttle > 0.3): u.fahrt = dt
	if km > 0.0: u.km = km
	if b.hitze > 0.9: u.hitze = mi * clampf((float(b.hitze) - 0.88) * 9.0, 0.2, 1.5)
	if b.strom and b.strom.get("akku") != null and float(b.strom.akku) < 0.05: u.leer = mi
	if m.running:
		var n: float = m.rpm(); var x := n / maxf(float(p.n_max), 1.0); var last := clampf(m.load_f, 0.0, 1.5); var nm: float = last * m.nm_peak
		if s.throttle > 0.9 and last > 0.5: u.vollgas = mi
		# Die Drossel ab Werk regelt weit unter dem ab, was der Motor aushaelt (Jetforce 7750 von 11500/min). Mit Vollgas haengt sie dort von Haus aus: das schadet nicht und ist kein Uebertreiben
		if m.limiter and not werksdrossel(p): u.begrenzer = mi
		if s.throttle > 0.8 and last > 0.5 and float(p.get("s_duese", 0.0)) < -0.5: u.mager = mi * minf(-float(p.s_duese), 3.0) * 0.5
		if x < 0.55 and last < 0.45: u.bummeln = mi
		if float(p.get("s_duese", 0.0)) > 0.3: u.fett = mi * float(p.s_duese) / 3.0
		if faktor.rauch > 0.45: u.kerze_oel = mi
		if n > float(p.n_welle) * 0.97: u.drehzahl = mi
		u.last_welle = mi * maxf(0.0, nm / float(p.nm_welle) - 1.0); u.last_motor = mi * maxf(0.0, nm / 11.0 - 1.0) * 0.5
		if m.clutch_cap > 0.0:
			u.last_kupplung = mi * maxf(0.0, nm / float(p.kupplung_nm) - 0.85)
			u.last_kette = mi * maxf(0.0, nm * float(m.gears[m.gear]) / float(p.kette_nm) - 0.8)
			var dw: float = absf(m.w - b.wr.w * float(m.gears[m.gear])) if m.gear > 0 else 0.0
			if m.slip and dw > 12.0: u.schleifen = mi * clampf(dw / 260.0, 0.0, 1.6) * clampf(m.clutch_cap / maxf(float(p.kupplung_nm), 1.0), 0.0, 1.0)
		u.ruetteln = mi * (clampf((n - 4200.0) / 3400.0, 0.0, 1.6) * 0.7 + (0.5 if b.wr.rough > 0.002 and v > 4.0 else 0.0))
		if s.headlight: u.licht = mi
	if _knaelle > 0.0: u.knallen = _knaelle * clampf(m.nm_peak / (float(p.kupplung_nm) * 0.6), 0.5, 2.0); _knaelle = 0.0      # Kupplung schnalzen lassen: Schlag auf Kupplung, Kette, Getriebe
	if _kratzer > 0.0: u.kratzen = _kratzer; _kratzer = 0.0
	if m.gear != _gang:
		if _gang >= 0 and v > 1.0: u.schalten = 0.01; if m.throttle > 0.8 and s.clutch < 0.5: u.schalt_hart = 0.004
		_gang = m.gear
	if boden:
		if float(s.spin_r) > 2.5: u["burnout" if v < 9.0 else "drift"] = mi * clampf(float(s.spin_r) / 8.0, 0.3, 2.0)
		if absf(float(s.slip_side)) > 2.0 and v > 4.0: u.drift = float(u.get("drift", 0.0)) + mi
		if s.wheelie: u.wheelie = mi
		if float(s.scrape) > 0.1 and v > 2.0: u.heck = mi * clampf(float(s.scrape), 0.2, 1.0)
		if int(b.BODEN[b.wr.surf][5]) == 1: u.dreck = km
		if b.wet > 0.5: u.regen = km
		var jv: float = b.wf.tb * absf(b.wf.w) * dt; var jh: float = b.wr.tb * absf(b.wr.w) * dt; u.bremse_v = jv * 1e-5; u.bremse_h = jh * 1e-5; b.waerme.bremse(dt, jv, jh, v)      # 100 kJ
	# Durchschlagen und Bordsteine
	var dv: bool = _smax_v > b.wf.trav * 0.95; var dh: bool = _smax_h > b.wr.trav * 0.95; var h := 0.0
	if dv and not _durch_v and v > 2.0: h += 0.6
	if dh and not _durch_h and v > 2.0: h += 0.4
	if _kante > 0.022 and v > 5.0: h += clampf(_kante * 22.0 * v / 10.0, 0.2, 2.0)
	if h > 0.0: u.holper = h
	if _kante > 0.045 and v > 12.0: u.kante = clampf((v - 9.0) / 8.0, 0.3, 1.6)                                     # mit ueber 45 gegen die Bordsteinkante
	_durch_v = dv; _durch_h = dh; _smax_v = 0.0; _smax_h = 0.0; _kante = 0.0
	var l: Dictionary = b.crash.last_landing
	if not l.is_empty() and not is_same(l, _landung):
		_landung = l; var hart := maxf(0.0, (absf(float(l.get("vn", 0.0))) - 3.0) / 4.0) * sqrt(0.13 / maxf(b.wf.trav, 0.05)) * lerpf(1.5, 0.9, clampf(float(l.get("quality", 1.0)), 0.0, 1.0))
		if hart > 0.0: u.landung = pow(hart, 1.3)
	return u

## Kern: Ursachen aufsummieren, zweimal je Sekunde auswerten. u = Mengen in diesem Zeitraum.
func takt(dt: float, u: Dictionary) -> void:
	if _f.is_empty(): return
	for k: String in u: _summe[k] = float(_summe.get(k, 0.0)) + float(u[k])
	if u.has("landung") and _f.liste.any(func(e: Dictionary) -> bool: return int(e.stufe) == 3): _flick_ruck(float(u.landung))
	_pruef += dt; if _pruef < 0.5: return
	var zeit := _pruef; _pruef = 0.0; var fahrt := float(_summe.get("fahrt", 0.0)); var km := float(_summe.get("km", 0.0)); var st := _stufe()
	_f.km = float(_f.km) + km; _f.zeit = float(_f.zeit) + fahrt; _schutz_takt(fahrt); var ruhig: bool = _f.zeit < SCHON_S or _schuetzt() or sperre or _tank() > 0; _f.gut = maxf(0.0, float(_f.gut) - km); if _f.gut <= 0.0 and faktor.leistung > 1.0: _rechne()
	for k: String in ["ruhe", "gross", "sturz"]: _f[k] = maxf(0.0, float(_f[k]) - fahrt)
	_laufende(fahrt, km); _pflege_takt(fahrt)
	# Uebertreibt er? Punkte sammeln sich und klingen von selbst ab
	_quaal = maxf(0.0, _quaal - ABKLINGEN * zeit / 60.0); for k: String in MUTWILLE: if _summe.has(k): _quaal += float(MUTWILLE[k]) * float(_summe[k])
	_quaal = minf(_quaal, GEDULD + 1.8); var zuviel := clampf(_quaal - GEDULD, 0.0, 1.0); for k: String in _summe: if MUTWILLE.has(k): _summe[k] = float(_summe[k]) * zuviel * float(st.quaal)
	for k: String in HALB: if _summe.has(k): _summe[k] = float(_summe[k]) * lerpf(float(HALB[k]), float(st.quaal), zuviel)
	var tempo: float = float(st.tempo) * (0.85 if _f.gut > 0.0 else 1.0); var best := {}; var bw := 0.0
	var offen: int = (_f.liste as Array).filter(func(e: Dictionary) -> bool: return int(e.stufe) < 3 and def(e.id).get("art", "") != "sturz").size()
	var q := PackedFloat32Array(); q.resize(_urs.size()); for k: String in _summe: if _urs.has(k): q[_urs[k]] = _summe[k]
	var lasten: Dictionary = _f.last; var zust: Dictionary = _conf.zustand
	for x: Dictionary in _meine:
		var a := 0.0; var ks: PackedInt32Array = x.nr; var r: PackedFloat32Array = x.r
		for i in ks.size(): a += q[ks[i]] * r[i]
		var id: String = x.id; var last := float(lasten.get(id, 0.0))
		if a <= 0.0 and last < float(_f.schwelle.get(id, 1.0)): continue
		var s: String = x.slot; if _f.weg.has(s) or _aktiv_im_slot(s): continue
		if x.has("ohne_teil") and str(_conf.parts.get(s, "")) in x.ohne_teil: continue
		if x.has("nur_level") and int(_teil(s).get("level", 0)) != int(x.nur_level): continue
		if not _f.schwelle.has(id): _schwelle(id)
		var g := float(_f.schwelle[id]); a *= tempo * _pflegt(id, s) / _haltbar(s)
		if x.has("vorher") and float(zust.get(s, 1.0)) > float(x.vorher): a *= 0.7
		last = minf(last + a, g * 1.12); lasten[id] = last
		if a > 0.0: zust[s] = clampf(float(zust.get(s, 1.0)) - a / g * float(x.abnutzung) * 0.62, 0.03, 1.0)
		if last < g or ruhig: continue
		if x.has("vorher") and zustand(s) > float(x.vorher): continue
		if _f.ruhe > 0.0 or offen >= int(st.gleichzeitig): continue
		if x.get("liegenbleiber", false) and zuviel <= 0.0 and not _ueberzogen.get(id, false): continue      # stehen bleibt nur, wer uebertreibt oder nicht pflegt. Der Verschleiss bleibt gemerkt und meldet sich dann
		if int(x.schwere) == 3 and _f.gross > 0.0: continue
		if x.has("zusammen") and _f.liste.any(func(e: Dictionary) -> bool: return def(e.id).get("zusammen", "") == x.zusammen): continue
		var los := last / g * _frng.randf_range(0.6, 1.0) * (0.93 if int(x.schwere) == 3 else 1.0)                          # mehrere sind faellig: der Zufall entscheidet, nicht die Reihenfolge
		if los > bw: bw = los; best = x
	if not best.is_empty(): _warne(best)
	_summe.clear()

## Im Auftrag kommt nichts Unverschuldetes dazwischen. Wer uebertreibt, hat keinen Schutz, und wer einen Auftrag nur annimmt und nie fertig macht, verbraucht ihn
func _schuetzt() -> bool: return _mission and _quaal <= GEDULD and float(_f.schutz) < SCHUTZ_S
func _schutz_takt(fahrt: float) -> void: _f.schutz = clampf(float(_f.schutz) + fahrt * (0.4 if _mission else -0.5), 0.0, SCHUTZ_S)
func _aktiv_im_slot(s: String) -> bool:
	for e: Dictionary in _f.liste: var x := def(e.id); if x.slot == s and x.get("art", "") != "sturz" and x.get("art_id", x.id) != "kolben_klemmer": return true      # Riefen vom Klemmen verhindern nichts Weiteres
	return false

## Warnungen laufen ab, Flicken halten nur ein paar Kilometer
func _laufende(fahrt: float, km: float) -> void:
	var quaelt := false; for k: String in ["vollgas", "begrenzer", "burnout", "drift", "knallen", "hitze", "landung", "kante", "mager"]: quaelt = quaelt or _summe.has(k)
	for e: Dictionary in (_f.liste as Array).duplicate():
		var x := def(e.id); if x.get("art", "") == "sturz" or not _geht(x) and int(e.stufe) != 1: continue
		if int(e.stufe) == 1:
			if _schuetzt() or _gesucht > 0 or sperre or _tank() > 0: continue                                                              # nicht mitten im Auftrag und nicht auf der Flucht
			e.rest = float(e.rest) - fahrt * (1.15 if quaelt else SANFT)
			if e.rest <= 0.0:
				if _bremse_waere_weg(x): e.rest = 20.0; continue
				_f.ruhe = maxf(float(_f.ruhe), _abstand()); _breche(e)                                                          # die Ruhe danach zaehlt ab der Panne
		elif int(e.stufe) == 3:
			var alt := float(e.rest); e.rest = maxf(alt - km, minf(alt, 0.4)) if _schuetzt() or _gesucht > 0 or _tank() > 0 else alt - km
			var grenze := minf(1.5, float(e.start) * 0.2)
			if alt > grenze and e.rest <= grenze: _melde("Geflickt hält nicht ewig", "%s: noch etwa %s km. %s" % [fuer(x, moped).name, String.num(maxf(e.rest, 0.1), 1).replace(".", ","), _woher(x.slot)], "warn")
			if e.rest <= 0.0:
				if _bremse_waere_weg(x): e.rest = 0.3; continue
				e.stufe = 2; e.rest = 0.0; _verliere(x); _rechne(); _melde(fuer(x, moped).name, "Die Flickstelle ist wieder auf. " + _wie(fuer(x, moped)), "bad"); _sprich("flicken_vorbei"); defekt.emit(_info(e))
static func _geht(x: Dictionary) -> bool: return bool((x.notreparatur as Dictionary).get("geht", true))
func _flick_ruck(h: float) -> void: for e: Dictionary in _f.liste: if int(e.stufe) == 3: e.rest = maxf(0.2, float(e.rest) - h * 0.8)
## Es faellt immer nur EINE Bremse aus
func _bremse_waere_weg(x: Dictionary) -> bool:
	var w: Dictionary = x.wirkung; return w.has("bremse_v") and faktor.bremse_h < 0.5 or w.has("bremse_h") and faktor.bremse_v < 0.5

func _warne(x: Dictionary) -> void:
	var st := _stufe(); var t := float(x.vorwarnzeit) * float(st.warn) * (0.7 if x.get("liegenbleiber", false) else 1.0); t = maxf(t, 40.0)
	_rng.seed = hash([_f.saat, x.id, "ruhe", int(_f.n.get(x.id, 0))]); _f.ruhe = _abstand() * _rng.randf_range(1.0, 1.3) * (1.4 if int(x.schwere) == 3 else 1.0)
	if int(x.schwere) == 3: _f.gross = st.gross
	var e := {id = x.id, stufe = 1, rest = t, start = t, flick = 0}; _f.liste.append(e); _rechne()
	var neu: bool = float(x.reparatur.teil) > 0.0 and int(x.schwere) == 2 and x.gruppe != "hitze"; _melde(fuer(x, moped).vorwarnung.text, _tipp(x) + (" " + _woher(x.slot) if neu else ""), "warn"); _klang("ui_warnung"); warnung.emit(_info(e))
## So lange ist nach einer Panne Ruhe: wer nicht uebertreibt, sondern nur die Pflege vergisst, hat bei Normal mindestens 35 min
func _abstand() -> float: return float(_stufe().klein) * (1.0 if _quaal > GEDULD else float(_stufe().ruhe))
func _tipp(x: Dictionary) -> String: return str(x.get("tipp", _d.tipp.get(x.gruppe, "")))

# ------------------------------------------------------------------------------------------------ Pflege
static func _punkte(m: String) -> Array:
	var o := []; var p: Dictionary = daten().pflege; for k: String in p: if (not p[k].has("nur") or m in p[k].nur) and not m in p[k].get("nicht", []): o.append(k)
	return o
func _pflege_takt(fahrt: float) -> void:
	if fahrt <= 0.0: return
	var st := _stufe(); var p: Dictionary = _f.pflege; var je := fahrt / PFLEGE_S * float(st.pflege); var nass := (float(_summe.get("regen", 0.0)) + float(_summe.get("dreck", 0.0))) / 60.0; var deckel := 0.95 if not pflege_seite else 9.0
	for k: String in p: p[k] = minf(float(p[k]) + je + (nass if k == "kette" else nass * 0.4 if k == "filter" or k == "strom" else 0.0) * float(st.pflege), maxf(deckel, float(p[k])) if pflege_seite else deckel)
	_pflege_t -= fahrt; if _pflege_t <= 0.0: _pflege_t = 60.0; _pflege_cache.clear(); _rechne()
var _pflege_t := 0.0; var _pflege_cache := {}; var _ueberzogen := {}      # Pflege faellig, je Defekt
## So schnell altert dieses Teil: gepflegt halb so schnell, und was der Handgriff verhindert, passiert gar nicht. Vergessen: erst normal, nach 5 h immer schneller
func _pflegt(id: String, slot: String) -> float:
	if not _pflege_cache.has(id):
		var q := -1.0; var direkt := false; var sum := 0.0
		for k: String in _f.pflege:
			var a := float(_f.pflege[k]); var y: Dictionary = _d.pflege.get(k, {}); sum += a
			if def(id).get("art_id", id) in y.get("ids", []): q = a; direkt = true
			elif slot in y.get("slots", []) and not direkt: q = maxf(q, a)
		if q < 0.0: q = sum / maxf(_f.pflege.size(), 1.0)                                                   # Licht, Auspuff, Federung: haengt an der Pflege insgesamt
		_ueberzogen[id] = q >= 1.0; _pflege_cache[id] = (0.0 if q < 1.0 else lerpf(0.2, 0.6, (q - 1.0) / (SPUERBAR - 1.0)) if q < SPUERBAR else minf(0.6 + (q - SPUERBAR) * 0.3, 1.15)) if direkt else (0.5 if q < 1.0 else lerpf(0.5, 0.8, (q - 1.0) / (SPUERBAR - 1.0)) if q < SPUERBAR else minf(0.8 + (q - SPUERBAR) * 0.2, 1.2))
	return _pflege_cache[id]
## Was man von vergessener Pflege hoert (defekt_audio.gd): {Tonname: 0..1}
func pflege_laut() -> Dictionary:
	var o := {}; for q: Array in [["kette", "kette", .45], ["bremsen", "quietschen", .5], ["riemen", "heulen", .4], ["oel", "lager", .3]]: var a := clampf((_faellig(q[0]) - SPUERBAR) * 1.5, 0.0, 1.0); if a > 0.0: o[q[1]] = float(q[2]) * a
	return o
func _faellig(k: String) -> float: return float(_f.get("pflege", {}).get(k, 0.0))
## Alles fuer die Pflegeseite in der Garage. Leer, wenn die Runde ohne Schaeden laeuft
func pflege(m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if modus() == "aus": return o
	var id := m if m != "" else moped; var p: Dictionary = _fach_von(m).get("pannen", {}).get("pflege", {})
	for k: String in _punkte(id):
		var x: Dictionary = _d.pflege[k]; var a := float(p.get(k, 0.0)); var s := 0 if a < 0.8 else 1 if a < 1.2 else 2
		o.append({id = k, name = x.name, was = x.was, stand = s, wort = ["Gut", "Bald dran", "Überfällig"][s], folge = x.folge, mittel = x.mittel, mittel_name = _d.mittel[x.mittel][0] if x.mittel != "" else "", da = x.mittel == "" or mittel(x.mittel) > 0, sekunden = float(x.sekunden), anteil = a, slots = x.slots})
	return o
## Hoechstens ein Satz, wenn man nach Hause kommt. Leer = alles gut
func pflege_satz(m := "") -> String:
	var l := pflege(m).filter(func(x: Dictionary) -> bool: return x.stand == 2); if l.is_empty() or not pflege_seite: return ""
	return "%s überfällig. %s" % [l[0].name, l[0].folge] if l.size() == 1 else "Dein Moped braucht Pflege: %d Sachen sind überfällig." % l.size()
## Ein Handgriff ist gemacht (die Bewegung dazu macht die Garage). false = Mittel fehlt oder gibt es an diesem Moped nicht
func pflegen(punkt: String, m := "") -> bool:
	var c := _fach_von(m); if modus() == "aus" or not c.has("pannen") or not punkt in _punkte(str(c.get("bike", m))): return false
	var x: Dictionary = _d.pflege[punkt]; if x.mittel != "":
		if mittel(x.mittel) <= 0: _melde("%s fehlt" % _d.mittel[x.mittel][0], "Das gibt es im Laden für %d Euro." % int(_d.mittel[x.mittel][1]), "warn"); return false
		var g := _spiel(); if g: g.state.mittel[x.mittel] = mittel(x.mittel) - 1
	if not c.pannen.get("pflege") is Dictionary: c.pannen.pflege = {}
	c.pannen.pflege[punkt] = 0.0; var f: Dictionary = c.pannen
	for id: String in x.ids: if f.last.has(id): f.last[id] = minf(float(f.last[id]), 0.25 * float(f.schwelle.get(id, 1.0)))
	f.liste = (f.liste as Array).filter(func(e: Dictionary) -> bool: return not (int(e.stufe) == 1 and def(e.id).get("art_id", e.id) in x.ids))      # wer bei der Warnung pflegt, hat das Problem los
	_pflege_cache.clear(); if is_same(c, _conf): _rechne()
	geaendert.emit(); return true
## So oft reicht es noch. Eine angebrochene Dose von Toni gibt es am Anfang geschenkt
func mittel(id: String) -> int:
	var g := _spiel(); if g == null: return 99
	if not g.state.get("mittel") is Dictionary: g.state.mittel = {}; for k: String in _d.mittel: g.state.mittel[k] = 3
	return int(g.state.mittel.get(id, 0))
func mittel_kaufen(id: String) -> bool:
	if not _d.mittel.has(id): return false
	var n := mittel(id); if not _zahle(int(_d.mittel[id][1]), str(_d.mittel[id][0]), false): return false
	_spiel().state.mittel[id] = n + int(_d.mittel[id][2]); _klang("kasse"); geaendert.emit(); return true

func _breche(e: Dictionary) -> void:
	var x := def(e.id); e.stufe = 2; e.rest = 0.0; _f.n[x.id] = int(_f.n.get(x.id, 0)) + 1; _f.last[x.id] = float(_f.schwelle.get(x.id, 1.0))
	_conf.zustand[x.slot] = snappedf(minf(zustand(x.slot), float(x.get("restzustand", 0.32))), 0.001); _verliere(x); _rechne()
	var y := fuer(x, moped); _melde(y.name, y.text + " " + _wie(y), "bad"); _sprich(x.gruppe); _zerbrich(x); defekt.emit(_info(e))

func _wie(x: Dictionary) -> String:
	if not _geht(x): return str(x.notreparatur.text)
	return "Halt an und halte %s: %s" % ["die Taste" if b == null else _taste(), x.notreparatur.text]
## Wo das neue Teil herkommt. Steht hinter jeder Meldung, nach der man noch weiterfaehrt: sonst flickt jemand und weiss nicht, wie es weitergeht
func _woher(slot: String) -> String:
	var best := get_tree().get_first_node_in_group("bestellung") if is_inside_tree() else null; var e: Dictionary = best.fuer("ersatz", moped, slot) if best else {}
	if ersatzteile(slot) > 0 or not e.is_empty() and e.da: return "Das neue Teil liegt schon in deiner Garage."
	if not e.is_empty(): return "Das neue Teil ist schon bestellt."
	if not braucht_teil(slot): return "Ganz heil wird es in deiner Garage."
	return "Neues Teil: am Handy%s bestellen, in deiner Garage anbauen." % (" [%s]" % b._taste("handy") if b and b.has_method("_taste") else "")
func _taste() -> String:
	var s: Script = load("res://scripts/core/input_setup.gd"); return str(s.label("interagieren")) if s and s.has_method("label") else "F"

## Abgefallenes Teil: im Spielstand steht dann das "ohne"-Teil (die Polizei liest genau das)
func _verliere(x: Dictionary) -> void:
	if not x.get("weg", false) or _f.weg.has(x.slot): return
	var ohne := _ohne(x.slot); if ohne == "": return
	_f.weg[x.slot] = str(_conf.parts.get(x.slot, "")); _conf.parts[x.slot] = ohne; _f.teile[x.slot] = ohne; _zeige(x.slot, "ohne")
func _wieder_dran(slot: String) -> void:
	var id: String = str(_f.weg.get(slot, "")); if id == "": return
	_f.weg.erase(slot); _conf.parts[slot] = id; _f.teile[slot] = id; _zeige(slot, str(katalogteil(id).get("visual", "stock")))
func _ohne(slot: String) -> String:
	var g := _spiel(); if g: for p: Dictionary in g.catalog.get("parts", []): if p.slot == slot and p.visual == "ohne" and moped in p.get("fits", [moped]): return p.id
	return ""
func _zeige(slot: String, v: String) -> void:
	if b and b.visual and is_same(_conf, _spiel().state.get("bikes", {}).get(b.cfg.get("bike", ""), {})) and b.visual.has_method("zeige"): b.visual.zeige(slot, v)
	if b and str(b.cfg.get("bike", "")) == moped and b.cfg.has("parts"): b.cfg.parts[slot] = _conf.parts[slot]

# ------------------------------------------------------------------------------------------------ Wirkung
func _rechne() -> void:
	var f := NEUTRAL.duplicate(); _rauchart = "blau"; var links := -1.0 if int(_f.get("saat", 0)) % 2 == 0 else 1.0
	for e: Dictionary in _f.liste:
		var x := def(e.id); var w: Dictionary = x.wirkung
		match int(e.stufe):
			1: w = x.vorwarnung.wirkung
			3: w = x.notreparatur.wirkung
		if w.has("rauch") and x.get("rauchart", "blau") != "blau": _rauchart = x.rauchart
		if x.get("art_id", x.id) == "kolben_klemmer": f.leistung *= pow(float(w.leistung), maxf(float(_f.klemmt), 1.0)); continue      # jeder Klemmer kostet noch einmal
		for k: String in w:
			if NULLEN.has(k): f[NULLEN[k]] = 0.0; continue
			var v := float(w[k])
			if k == "zieht": f.zieht += v * links
			elif float(NEUTRAL[k]) == 1.0: f[k] = float(f[k]) * v
			elif k in ["aussetzer", "springt", "flackern", "flackern_h"]: f[k] = 1.0 - (1.0 - float(f[k])) * (1.0 - v)
			else: f[k] = float(f[k]) + v
	if f.bremse_v < 0.35 and f.bremse_h < 0.35: f.bremse_h = 0.5                       # Notnagel: nie ganz ohne Bremse
	f.leistung = maxf(f.leistung, 0.35)
	# muede Teile merkt man ein bisschen, gute (ab 90 %) gar nicht
	for s: String in ["kolben", "luftfilter", "kerze", "zuendung"]: f.leistung *= 1.0 - 0.025 * _muede(s)
	f.bremse_v *= 1.0 - 0.08 * _muede("bremsen"); f.bremse_h *= 1.0 - 0.08 * _muede("bremsen")
	f.grip_h *= 1.0 - 0.05 * _muede("reifen"); f.daempf_h *= 1.0 - 0.15 * _muede("daempfer"); f.daempf_v *= 1.0 - 0.15 * _muede("gabel")
	if float(_f.gut) > 0.0: f.leistung *= 1.02
	if b and not _von_hand: f.bremse_v *= b.waerme.greift(b.waerme.bremse_v); f.bremse_h *= b.waerme.greift(b.waerme.bremse_h)
	for k: String in _f.pflege:                                                                                      # vergessene Pflege merkt man, bevor etwas kaputtgeht
		var a := clampf((float(_f.pflege[k]) - SPUERBAR) * 1.5, 0.0, 1.0); if a <= 0.0: continue
		match k:
			"kette", "riemen": f.leistung *= 1.0 - 0.03 * a
			"kerze", "filter": f.leistung *= 1.0 - 0.04 * a
			"getriebe": f.schaltzeit *= 1.0 + 0.25 * a
			"reifen": f.grip_v *= 1.0 - 0.03 * a; f.grip_h *= 1.0 - 0.03 * a; f.roll_h *= 1.0 + 0.12 * a
			"bremsen": f.bremse_v *= 1.0 - 0.10 * a; f.bremse_h *= 1.0 - 0.10 * a
			"wasser", "oel": f.hitze += 0.04 * a
			"strom": f.aussetzer = maxf(f.aussetzer, 0.01 * a)
	f.zieht += float(_f.spur.lenker) * (0.35 if float(_f.spur.krumm) > 0.0 else 0.04)                                # grob gerade merkt man fast nicht
	var er := _ein_rest(_conf); if er > 0.0: f.leistung *= lerpf(1.0, EIN_KRAFT, er / EIN_S); f.hitze += 0.02 + 0.06 * _ein_warn          # neu = sitzt noch stramm, wird waermer
	if not _baut.is_empty(): f.an = 0.0
	faktor = f; if b and not _von_hand and b.has_method("faktoren"): b.faktoren(f)
	geaendert.emit()

func _muede(s: String) -> float: return maxf(0.0, 0.9 - zustand(s)) / 0.9
var _z_alt := 0.0
## Alle paar Sekunden den schleichenden Teil nachziehen, dazu Kolbenklemmer und heisse Bremsen aus der Waermerechnung der Physik
func _wirke(dt: float) -> void:
	_z_alt += dt; var g: float = minf(b.waerme.greift(b.waerme.bremse_v), b.waerme.greift(b.waerme.bremse_h)); if _z_alt > 8.0 or absf(g - _brems_alt) > 0.04: _z_alt = 0.0; _brems_alt = g; _rechne()
	if g < 0.96 and not _brems_warn: _brems_warn = true; _melde("Die Bremse riecht verbrannt", "Sie ist zu heiß und greift schlechter. Lass sie kurz in Ruhe.", "warn")
	elif g >= 1.0: _brems_warn = false
	var k: bool = float(b.klemmer) > 0.0
	if _klemmte and not k: _klemmer_vorbei()
	_klemmte = k

func klemm_s() -> float: return float(_stufe().klemm_s) if not _f.is_empty() else 20.0
## So heisst der Defekt an diesem Moped (Beta und Jetforce: Kolben am Zylinder, Jetforce und Ninja: Kuehler am Platz kuehlung)
func _hier(id: String) -> String:
	for x: Dictionary in _meine: if x.get("art_id", x.id) == id: return x.id
	return id
func _haelt_klemmer() -> int: return maxi(2, roundi(float(_stufe().klemmer) * clampf(_haltbar("kolben" if _hier("kolben_klemmer") == "kolben_klemmer" else "zylinder"), 0.6, 1.3)))
## Der Kolben hat geklemmt und ist wieder kuehl (bike.gd). Jedes Mal bleibt etwas zurueck, beim letzten Mal ist er fest. E Ride: der Regler hat abgeschaltet
func _klemmer_vorbei() -> void:
	if _f.is_empty() or sperre: return
	var e_antrieb: bool = b != null and b.motor.elektro; var x := def(_hier("regler_durch" if e_antrieb else "kolben_klemmer")); var s: String = x.slot; var n := _haelt_klemmer()
	_f.klemmt = float(_f.klemmt) + 1.0; _conf.zustand[s] = snappedf(maxf(0.08, zustand(s) - 0.7 / n), 0.001); var neu: bool = _f.zeit < SCHON_S
	if _f.klemmt >= n and not neu:
		var y := x if e_antrieb else def(_hier("kolben_loch" if (int(_teil(s).get("level", 0)) >= 2 or b and float(b.p.get("s_duese", 0.0)) < -0.5) and _frng.randf() < 0.6 else "kolben_fresser")); _loesche(s)
		var e := {id = y.id, stufe = 1, rest = 0.0, start = 8.0, flick = 0}; _f.liste.append(e); _f.gross = float(_stufe().gross); _breche(e); return
	if e_antrieb: _melde("Der Regler läuft wieder", "Das hat ihm nicht gutgetan. Zu oft, und er brennt durch.", "warn"); _rechne(); return
	if not _f.liste.any(func(q: Dictionary) -> bool: return q.id == x.id): _f.liste.append({id = x.id, stufe = 2, rest = 0.0, start = 8.0, flick = 0})
	_rechne(); _melde("Er läuft wieder", "Der Kolben hat jetzt Riefen." + (" Noch einmal hält er das nicht aus!" if _f.klemmt >= n - 1 and not neu else " Fahr ihn nicht mehr so heiß.") + " " + _woher(s), "warn"); geaendert.emit()

func _zerbrich(x: Dictionary) -> void:
	if b == null or _von_hand: return
	b.rumble(0.35 + 0.2 * int(x.schwere))
	_klang({kette_riss = "kette_riss", kette_ab = "kette_riss", riemen_riss = "kette_riss", motorlager = "kette_sprung", kolben_fresser = "kolben_fresser", kolben_loch = "knall", regler_durch = "knall", kw_lager = "kolben_fresser", ritzel_zaehne = "kette_sprung", spiegel_ab = "glas", platt_h = "knall", platt_v = "knall", kennzeichen_ab = "staender", auspuff_halter = "heck_aufsetzen", kruemmer_riss = "heck_aufsetzen", kupplung_zug = "kupplung_hebel"}.get(x.get("art_id", x.id), "gabel_schlag"))

## Sturz: impact in m/s (Events.crash kommt nur vom Moped des Spielers)
func _sturz(impact: float, pos: Vector3) -> void:
	if not laeuft() or _f.is_empty() or b and pos.distance_squared_to(b.global_position) > 25.0: return
	sturz(impact, signf(-b.global_basis.x.y) if b and absf(b.global_basis.x.y) > 0.05 else 0.0)
## Kleinkram wird krumm und verkratzt, das Moped faehrt weiter. seite: + faellt nach rechts. Nur ein harter Einschlag trifft ein groesseres Teil, danach ist Schonzeit
func sturz(imp: float, seite := 0.0) -> void:
	if _f.is_empty(): return
	var st := _stufe(); var h := clampf((imp - 1.2) / 10.0, 0.06, 1.0) / (1.0 + float(b.p.get("schutz", 0.0)) * 0.25 if b else 1.0); var s: Dictionary = _f.spur; if seite == 0.0: seite = 1.0 if _frng.randf() < 0.5 else -1.0
	s.kratzer = minf(1.0, float(s.kratzer) + 0.04 + 0.10 * h); s.krumm = 1.0
	if _frng.randf() < 0.5 + 0.5 * h: s.lenker = clampf(float(s.lenker) * 0.3 + seite * _frng.randf_range(0.25, 0.45 + 0.55 * h), -1.0, 1.0)
	if _frng.randf() < 0.45 + 0.4 * h: s.hebel = clampf(seite * _frng.randf_range(0.4, 1.0), -1.0, 1.0)
	if _frng.randf() < 0.45 + 0.4 * h: s.raste = clampf(seite * _frng.randf_range(0.35, 0.6 + 0.4 * h), -1.0, 1.0)
	if _frng.randf() < 0.4: s.auspuff = minf(1.0, float(s.auspuff) + 0.12 + 0.2 * h)
	if b and b.get("raeder") is Array: s.krumm = 0.0; s.lenker = 0.0; s.hebel = 0.0; s.raste = 0.0; s.auspuff = 0.0; s.kratzer = maxf(float(b.crash.beulen), 0.02)          # Auto: kein Lenker, der sich verbiegt. Was zerbeult ist, zaehlt vierrad_schaden.gd
	_conf.zustand.rahmen = snappedf(1.0 - 0.65 * float(s.kratzer), 0.001); if sperre: _krumm_zeigen(1.0); return
	var ab: Array[String] = []; for id: String in ["spiegel_ab", "blinker_ab"]:
		var x := def(id); if imp > 5.0 and _frng.randf() < 0.42 * h and _passt(x, moped) and not _f.weg.has(x.slot) and not _im_slot(x.slot).any(func(e: Dictionary) -> bool: return e.id == id) and _teil(x.slot).get("visual", "") != "ohne": _brich_ab(x); ab.append(slot_name(x.slot))
	var gross := {}
	if imp >= float(st.hart) and _f.sturz <= 0.0 and _f.ruhe <= 0.0 and _f.zeit >= SCHON_S and not _schuetzt():
		var k: Array = _meine.filter(func(x: Dictionary) -> bool: return x.has("hart") and not _aktiv_im_slot(x.slot) and not _f.weg.has(x.slot)); var sum := 0.0; for x: Dictionary in k: sum += float(x.hart)
		var w := _frng.randf() * sum; for x: Dictionary in k: w -= float(x.hart); if w <= 0.0: gross = x; break
	if not gross.is_empty(): _f.sturz = float(st.schon); _f.ruhe = maxf(float(_f.ruhe), float(st.klein)); var e := {id = gross.id, stufe = 1, rest = 0.0, start = 8.0, flick = 0}; _f.liste.append(e); _breche(e)
	elif not ab.is_empty(): geaendert.emit()                                                                          # Kleinkram haelt das Spiel nicht an: keine Meldung, die Garage richtet es fuer ein paar Euro
	_rechne(); _krumm_zeigen(1.0)
func _brich_ab(x: Dictionary) -> void:
	_f.liste.append({id = x.id, stufe = 2, rest = 0.0, start = 8.0, flick = 0}); _conf.zustand[x.slot] = 0.0; _verliere(x); _klang("glas" if x.id == "spiegel_ab" else "gabel_schlag")
## Muss beim Aufheben etwas geradegebogen werden? 0 = nein, sonst wie schlimm
func krumm() -> float: return maxf(absf(float(_f.spur.lenker)), absf(float(_f.spur.hebel)) * 0.8) if not _f.is_empty() and float(_f.spur.krumm) > 0.0 else 0.0
## Waehrend der Fahrer am Lenker zieht (zufuss.gd): k 0 krumm .. 1 grob gerade
func biegen(k: float) -> void: if not _f.is_empty(): _krumm_zeigen(1.0 - k)
## Das Moped steht wieder: alles grob gerade, gratis (crash.gd aufstehen())
func aufgehoben() -> void:
	if _f.is_empty() or float(_f.spur.krumm) <= 0.0: return
	var s: Dictionary = _f.spur; s.krumm = 0.0; s.lenker = float(s.lenker) * 0.22; s.hebel = float(s.hebel) * 0.3; s.raste = float(s.raste) * 0.4; _rechne(); _krumm_zeigen(1.0)
func spur() -> Dictionary: return _f.spur if not _f.is_empty() else SPUR
## k = so viel vom Weg zwischen grob gerade und krumm (nur beim Biegen kleiner als 1)
func _krumm_zeigen(k: float) -> void:
	if b == null or b.visual == null or _f.is_empty() or b.get("raeder") is Array: return
	_krumm_v = b.visual; var s: Dictionary = _f.spur; Krumm.setze(b.visual, float(s.lenker) * lerpf(0.22, 1.0, k), float(s.raste) * lerpf(0.4, 1.0, k), float(s.hebel) * lerpf(0.3, 1.0, k))

# ------------------------------------------------------------------------------------------------ Lesen
func _fach_von(m: String) -> Dictionary:
	if m == "" or m == moped: return _conf
	var g := _spiel(); return g.state.get("bikes", {}).get(m, {}) if g else {}
func zustand(slot: String, m := "") -> float:
	var c := _fach_von(m); return clampf(float(c.get("zustand", {}).get(slot, 1.0)), 0.0, 1.0)
func _info(e: Dictionary, m := "") -> Dictionary:
	var x := fuer(def(e.id), m if m != "" else moped); var s := int(e.stufe)
	return {id = x.id, art_id = x.get("art_id", x.id), slot = x.slot, mit = mit(e), slot_name = slot_name(x.slot), name = x.name, text = x.vorwarnung.text if s == 1 else x.text, schwere = int(x.schwere), symptom = x.symptom, erklaerung = x.erklaerung, gruppe = HUD.get(x.gruppe, "motor"),
		stufe = ["", "warnung", "defekt", "geflickt"][s], rest = float(e.rest), flicken = x.notreparatur.text, flicken_s = float(x.notreparatur.sekunden), geht = _geht(x), art = x.get("art", ""), neu = float(x.reparatur.teil) > 0.0, selbst = bool(x.reparatur.selbst), liegenbleiber = x.get("liegenbleiber", false) and s == 2, wieder = s == 2 and int(e.get("flick", 0)) > 0}
func defekte(m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; for e: Dictionary in _fach_von(m).get("pannen", {}).get("liste", []): if not def(e.get("id", "")).is_empty(): o.append(_info(e, m))
	return o
## Kleine Symbole fuers HUD: je Baugruppe das Schlimmste
func anzeige() -> Array[Dictionary]:
	var g := {}
	for d: Dictionary in defekte():
		if d.art == "sturz": continue                                              # Spiegel und Blinker stoeren beim Fahren nicht
		var s := 2 if d.stufe == "defekt" else 1; if d.id.begins_with("kolben_klemmer"): s = 1
		if not g.has(d.gruppe) or int(g[d.gruppe].stufe) < s: g[d.gruppe] = {gruppe = d.gruppe, name = d.name, stufe = s, text = d.text, id = d.id}
	if not _baut.is_empty(): g.motor = {gruppe = "motor", name = "Nicht fertig", stufe = 2, text = baustelle_satz(_baut), id = "unfertig"}
	var t := temperatur(); if int(t.stufe) > 0: g.motor = {gruppe = "motor", name = "Zu heiß" if int(t.stufe) > 1 else "Heiß", stufe = 2 if int(t.stufe) > 1 else 1, text = t.text, id = "hitze"}
	var o: Array[Dictionary] = []; o.assign(g.values()); return o
## Fuers HUD: stufe 0 normal (nichts zeigen), 1 heiss, 2 gleich ist Schluss, 3 geklemmt oder abgeschaltet (rest = Sekunden, bis es weitergeht)
func temperatur() -> Dictionary:
	if b == null or not laeuft(): return {grad = 0.0, teil = "Motor", stufe = 0, anteil = 0.3, text = "", rest = 0.0}
	var k := float(b.klemmer); var s: int = 3 if k > 0.0 else mini(b.waerme.stufe(), 2); var e: bool = b.motor.elektro
	return {grad = b.waerme.grad(), teil = b.waerme.teil, stufe = s, anteil = float(b.hitze), rest = k, text = ["", "%s ist heiß. Fahr kurz locker." % b.waerme.teil, "Gas weg!", ("Zu heiß, schaltet gleich wieder ein." if e else "Festgeklemmt. Lass ihn abkühlen.")][s]}
func liegen() -> bool: return faktor.antrieb < 0.1 or faktor.an < 0.5 or faktor.gas < 0.5
func fahrbereit() -> bool: return not liegen()
## Alle Teile mit Balken und Preisen, das Schlimmste zuerst
func teile(m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; var kaputt := {}; for d: Dictionary in defekte(m): if not kaputt.has(d.slot) or d.stufe == "defekt": kaputt[d.slot] = d
	for s: String in _d.teile:
		if not hat_slot(m if m != "" else moped, s): continue
		o.append({slot = s, name = slot_name(s), zustand = zustand(s, m), defekt = kaputt.get(s, {}), selbst = kosten(s, "selbst", m), werkstatt = kosten(s, "werkstatt", m), geht_selbst = selbst_moeglich(s, m), wer = _d.teile[s][1], ersatzteile = ersatzteile(s, m), braucht_teil = braucht_teil(s, m), schoenheit = s in KLEINKRAM})
	o.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (0.0 if p.defekt.is_empty() else -1.0) + p.zustand < (0.0 if q.defekt.is_empty() else -1.0) + q.zustand); return o
const KLEINKRAM := ["rahmen", "lenker", "fussrasten", "spiegel", "blinker"]      ## leidet nur beim Stuerzen, kostet fast nichts

# ------------------------------------------------------------------------------------------------ Reparieren
func _im_slot(slot: String, m := "") -> Array: return (_fach_von(m).get("pannen", {}).get("liste", []) as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot == slot)
func selbst_moeglich(slot: String, m := "") -> bool: return _im_slot(slot, m).all(func(e: Dictionary) -> bool: return bool(def(e.id).reparatur.selbst))
func _preis(slot: String, m := "") -> float:
	var c := _fach_von(m); var t := katalogteil(str(c.get("pannen", {}).get("weg", {}).get(slot, c.get("parts", {}).get(slot, "")))); var serie := float(_d.teile.get(slot, [20])[0]); if slot == "rahmen" and c.get("bike", m) == "rocks": serie = 320.0          # am Auto sind das Tueren, Stossfaenger und Kotfluegel
	var grund := maxf(serie, 80.0); var p := maxf(serie, float(t.get("price", 0))); return p if p <= grund else roundf(grund * pow(p / grund, TAUSCH))
## Kostet der Ersatz viel weniger als das Teil neu? Dann kommt er im Tausch gegen das alte (die Garage sagt das dazu)
func im_tausch(slot: String, m := "") -> bool: var c := _fach_von(m); return float(katalogteil(str(c.get("pannen", {}).get("weg", {}).get(slot, c.get("parts", {}).get(slot, "")))).get("price", 0)) > _preis(slot, m) * 1.25
## Muss ein neues Teil her? false = einstellen, sauber machen oder nichts zu tun
func braucht_teil(slot: String, m := "") -> bool: return _im_slot(slot, m).any(func(e: Dictionary) -> bool: return float(def(e.id).reparatur.teil) > 0.0) or _im_slot(slot, m).is_empty() and not slot in KLEINKRAM and zustand(slot, m) < 0.8
## Was es im Laden fuer diesen Platz gibt, vom gebrauchten bis zum besseren Teil. haltbar 1 = wie das alte
func angebote(slot: String, m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; for k: String in _d.guete: var x: Array = _d.guete[k]; o.append({guete = k, name = x[0], preis = preis_ersatzteil(slot, m, k), haltbar = float(x[2]), zustand = float(x[3]), kredit = k == "gebraucht"})
	return o
## Euro. art = "selbst": nur Material (0, wenn das Teil im Regal liegt). "werkstatt": Material + Arbeitslohn. Kaputt = neues Teil zum vollen Preis, muede = neues Teil, das alte wird angerechnet
func kosten(slot: String, art := "werkstatt", m := "") -> int:
	var l := _im_slot(slot, m); var z := zustand(slot, m); if l.is_empty() and z > 0.97: return 0
	var teil := 0.0; var fest := 0.0; var minuten := 0.0; var mit := ""
	for e: Dictionary in l:
		var r: Dictionary = def(e.id).reparatur; teil = maxf(teil, float(r.teil)); fest += float(r.fest); minuten += float(r.minuten) * (0.7 if int(e.stufe) == 1 else 1.0); mit = str(mit(e)) if mit(e) != "" else mit      # frueh gekommen = weniger Arbeit
	if l.is_empty(): teil = 1.0 - z; fest = 0.0; minuten = 8.0 + 14.0 * (1.0 - z)
	var x := _preis(slot, m) * teil; if ersatzteile(slot, m) > 0: x = 0.0
	if mit != "" and mit != slot and hat_slot(str(_fach_von(m).get("bike", m)), mit) and ersatzteile(mit, m) == 0: x += _preis(mit, m)
	x += fest if ersatzteile(slot, m) == 0 else 0.0
	if art == "werkstatt": x += minuten / 60.0 * float(_d.stundenlohn) * (1.0 - clampf(rabatt, 0.0, 0.9))
	return maxi(1, roundi(x)) if x > 0.0 else 0
## Wie lange die Schraub-Handlung dauern soll (s)
func dauer(slot: String, art := "selbst", m := "") -> float:
	var mi := 10.0; for e: Dictionary in _im_slot(slot, m): mi = maxf(mi, float(def(e.id).reparatur.minuten))
	return clampf(2.2 + mi * (0.07 if art == "selbst" else 0.04), 2.5, 9.0)

func reparieren(slot: String, art := "werkstatt", m := "") -> bool:
	var c := _fach_von(m); var l := _im_slot(slot, m); if c.is_empty() or (l.is_empty() and zustand(slot, m) > 0.97): return false
	if art == "selbst" and not selbst_moeglich(slot, m): _melde("Das geht nur in der Werkstatt", "Dafür muss der Motor auseinander. Die Spätschicht hilft dir.", "warn"); return false
	var neu := braucht_teil(slot, m); var mit := ""; for e: Dictionary in l: if mit(e) != "": mit = mit(e)
	var preis := kosten(slot, art, m); var not_dienst := l.any(func(e: Dictionary) -> bool: var x := def(e.id); return x.get("liegenbleiber", false) or int(x.schwere) == 3 or x.gruppe == "bremse")
	if not _zahle(preis, ("Reparatur: " if art == "werkstatt" else "Neues Teil: " if neu else "Einstellen: ") + slot_name(slot), art == "werkstatt", not_dienst): return false
	var g := _nimm(c, slot) if neu else []; if neu: _schrotten(slot, m)
	if mit != "" and mit != slot and hat_slot(str(c.get("bike", m)), mit): var g2 := _nimm(c, mit); _schrotten(mit, m); _heile(c, mit, float(g2[1])); _guete(c, mit, float(g2[0])); _ein_neu(c, mit, float(g2[1]))
	_heile(c, slot, float(g[1]) if neu else maxf(zustand(slot, m), 0.9) if slot in KLEINKRAM or l.is_empty() else clampf(zustand(slot, m) + 0.3, 0.6, 1.0)); if neu: _guete(c, slot, float(g[0])); _ein_neu(c, slot, float(g[1])); _ein_wieder_neu(c)
	if slot == "rahmen" or slot == "lenker" or slot == "fussrasten": _glatt(c, slot)
	if slot in ["kolben", "zylinder", "regler", "controller"] and c.has("pannen"): c.pannen.klemmt = 0.0
	if art == "werkstatt" and c.has("pannen"): c.pannen.gut = EINGESTELLT_KM
	if is_same(c, _conf): _rechne(); _krumm_zeigen(1.0)
	_klang("schlagschrauber" if art == "werkstatt" else "teil_einbau"); _melde(slot_name(slot) + (": neues Teil ist drin" if neu else " ist wieder in Ordnung"), "Sauber eingestellt. Er läuft jetzt sogar etwas besser." if art == "werkstatt" else "Selbst geschraubt.", "ok")
	if art == "werkstatt": _sprich("repariert")
	repariert.emit(slot); return true
## Bestes Teil aus dem Regal: [Haltbarkeit x, Zustand]. Leer = es wurde eben ein normales neues gekauft
func _nimm(c: Dictionary, slot: String) -> Array:
	var f: Dictionary = c.get("pannen", {}); var n := int(f.get("ersatz", {}).get(slot, 0)); if n <= 0: return [1.0, 1.0]
	f.ersatz[slot] = n - 1; if not f.get("ersatz_g") is Dictionary: f.ersatz_g = {}
	var l: Array = f.ersatz_g.get(slot, []); var best := "normal"; var w := -1.0; for k: Variant in l: if _d.guete.has(k) and float(_d.guete[k][2]) * float(_d.guete[k][3]) > w: w = float(_d.guete[k][2]) * float(_d.guete[k][3]); best = k
	l.erase(best); f.ersatz_g[slot] = l; return [float(_d.guete[best][2]), float(_d.guete[best][3])]
func _guete(c: Dictionary, slot: String, x: float) -> void:
	if not c.has("pannen"): return
	if not c.pannen.get("guete") is Dictionary: c.pannen.guete = {}
	c.pannen.guete[slot] = x; _qual.clear()
func _glatt(c: Dictionary, slot: String) -> void:
	var s: Variant = c.get("pannen", {}).get("spur"); if not s is Dictionary: return
	for k: String in {rahmen = ["kratzer", "auspuff"], lenker = ["lenker", "hebel"], fussrasten = ["raste"]}[slot]: s[k] = 0.0
## Das alte Teil kommt in die Schrottkiste
func _schrotten(slot: String, m := "") -> void:
	var g := _spiel(); if g == null: return
	if not g.state.get("schrott") is Dictionary: g.state.schrott = {n = 0, wert = 0.0}
	g.state.schrott.n = int(g.state.schrott.get("n", 0)) + 1; g.state.schrott.wert = snappedf(float(g.state.schrott.get("wert", 0.0)) + minf(_preis(slot, m) * float(_d.schrott), 25.0), 0.01)
func schrott() -> Dictionary: var g := _spiel(); var x: Variant = g.state.get("schrott") if g else null; return {n = int(x.get("n", 0)), wert = floori(float(x.get("wert", 0.0)))} if x is Dictionary else {n = 0, wert = 0}
func schrott_verkaufen() -> int:
	var x := schrott(); if int(x.wert) <= 0: return 0
	_spiel().state.schrott = {n = 0, wert = 0.0}; _buche(int(x.wert), "Altteile verkauft"); _klang("kasse"); return int(x.wert)

func _heile(c: Dictionary, slot: String, z: float) -> void:
	if not c.has("zustand"): c.zustand = {}
	c.zustand[slot] = maxf(z, zustand(slot, str(c.get("bike", ""))) if _im_slot(slot, str(c.get("bike", ""))).is_empty() else 0.0)
	if not c.has("pannen"): return
	var f: Dictionary = c.pannen; f.liste = (f.liste as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot != slot)
	for x: Dictionary in _def:
		if x.slot != slot: continue
		f.n[x.id] = int(f.n.get(x.id, 0)) + 1; _rng.seed = hash([f.saat, x.id, int(f.n[x.id])]); f.schwelle[x.id] = snappedf(_rng.randf_range(0.78, 1.3), 0.001); f.last[x.id] = (1.0 - z) * 0.5
	if f.weg.has(slot):
		if is_same(c, _conf): _wieder_dran(slot)
		else: c.parts[slot] = f.weg[slot]; f.teile[slot] = f.weg[slot]; f.weg.erase(slot)
func _loesche(slot: String) -> void: _f.liste = (_f.liste as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot != slot)

func _zu_tun(nur_defekt: bool, m := "") -> Array:
	var o := []; for s: String in _d.teile: if hat_slot(m if m != "" else moped, s): if not _im_slot(s, m).is_empty() or (not nur_defekt and zustand(s, m) < (0.8 if s in KLEINKRAM else 0.45)): o.append(s)
	return o
## Alles, was kaputt ist (nur_defekt = false: auch alles unter 80 %)
func kosten_alles(art := "werkstatt", nur_defekt := true, m := "") -> int:
	var x := 0; for s: String in _zu_tun(nur_defekt, m): x += kosten(s, art, m)
	return x
func reparieren_alles(art := "werkstatt", nur_defekt := true, m := "") -> bool:
	var gut := true; var war := stumm; var l := _zu_tun(nur_defekt, m)
	for s: String in l: stumm = true; if not reparieren(s, art, m): gut = false
	stumm = war; if gut and not l.is_empty(): _melde("Alles repariert", "%d Teile sind wieder in Ordnung." % l.size() if l.size() > 1 else slot_name(l[0]) + " ist wieder in Ordnung.", "ok"); _sprich("repariert")
	return gut

func ersatzteile(slot: String, m := "") -> int: return int(_fach_von(m).get("pannen", {}).get("ersatz", {}).get(slot, 0))
## Preis fuer das neue Teil. Ist nur ein Stueck davon kaputt (Schlauch, Unterbrecher, Bremsbelaege), kostet es auch nur das. Fuers Regal auf Vorrat gilt immer das ganze Teil
func preis_ersatzteil(slot: String, m := "", guete := "normal") -> int:
	var anteil := 0.0; var fest := 0.0
	if ersatzteile(slot, m) == 0: for e: Dictionary in _im_slot(slot, m): var r: Dictionary = def(e.id).reparatur; if float(r.teil) > 0.0: anteil = maxf(anteil, float(r.teil)); fest += float(r.fest)
	return maxi(2, roundi((_preis(slot, m) * (anteil if anteil > 0.0 else 1.0) + fest) * float(_d.guete.get(guete, _d.guete.normal)[1])))
func teil_kaufen(slot: String, m := "", guete := "normal") -> bool:
	var c := _fach_von(m); if not c.has("pannen") or not _d.teile.has(slot) or not _d.guete.has(guete): return false
	if not _zahle(preis_ersatzteil(slot, m, guete), "Ersatzteil: " + slot_name(slot), guete == "gebraucht", true): return false
	ins_regal(slot, m, guete); _klang("kasse"); return true
## Teil ist da (Laden, spaeter Paket): liegt jetzt in der Garage und kann eingebaut werden
func ins_regal(slot: String, m := "", guete := "normal") -> void:
	var c := _fach_von(m); if not c.has("pannen"): return
	c.pannen.ersatz[slot] = ersatzteile(slot, m) + 1; if not c.pannen.get("ersatz_g") is Dictionary: c.pannen.ersatz_g = {}
	var l: Array = c.pannen.ersatz_g.get(slot, []); l.append(guete); c.pannen.ersatz_g[slot] = l; geaendert.emit()

# ------------------------------------------------------------------------------------------------ Geld, Anschreiben, Abschleppen
func schulden() -> int: var g := _spiel(); return int(g.state.get("anschreiben", 0)) if g else 0
func _zahle(preis: int, text: String, kredit: bool, not_dienst := false) -> bool:
	if preis <= 0: return true
	var g := _spiel(); if g == null or not g.state.has("money"): return true
	if int(g.state.money) >= preis: _buche(-preis, text); return true
	if not kredit: _melde("Zu wenig Geld", "Das kostet %d Euro. Die Spätschicht schreibt auch mal an." % preis, "bad"); return false
	var bar := int(g.state.money); var rest := preis - bar
	if schulden() + rest > KREDIT and not not_dienst: _melde("Die Serviette ist voll", "Du hast schon %d Euro offen. Verdien erst ein bisschen was." % schulden(), "bad"); return false
	if bar > 0: _buche(-bar, text)
	g.state.anschreiben = schulden() + rest; _melde("Angeschrieben", "%d Euro stehen jetzt auf der Serviette." % schulden(), "money"); _sprich("anschreiben"); return true
func _buche(betrag: int, text: String) -> void:
	if is_inside_tree(): var k := get_tree().get_first_node_in_group("konto"); if k and k.has_method("merke"): k.merke(text, "werkstatt")
	_tilgt = true; _spiel().add_money(betrag); _tilgt = false
## Von jeder Einnahme geht ein Teil auf die Serviette
func _geld(_stand: int, d: int) -> void: if d > 3 and not _tilgt and schulden() > 0 and _bin_dran(): tilgen.call_deferred(mini(schulden(), ceili(d * TILGUNG)))
func _bin_dran() -> bool: return _von_hand or b and is_same(_spiel().player, b)
func tilgen(betrag: int) -> int:
	var g := _spiel(); var x := mini(mini(betrag, schulden()), int(g.state.get("money", 0))); if x <= 0: return 0
	g.state.anschreiben = schulden() - x; _buche(-x, "Serviette abbezahlt")
	if schulden() == 0: _melde("Schulden bezahlt", "Die Serviette der Spätschicht ist leer.", "ok")
	return x

## Stellplatz vor der Spaetschicht. Weiss die Karte es genauer, gilt die Karte (Zone "werkstatt")
func platz_werkstatt() -> Transform3D:
	var zh: GDScript = load("res://scripts/shop/zuhause.gd"); if _spiel() and zh.da(): var h: Array = zh.platz(); return Transform3D(Basis(Vector3.UP, h[1]), Vector3(h[0].x, get_node("/root/Geo").height(h[0].x, h[0].y), h[0].y))          # abgeschleppt wird nach Hause
	var g := _spiel(); var w: Variant = g.get("world") if g else null
	if is_instance_valid(w) and w.get("sys") is Dictionary:
		var lm: Variant = w.sys.get("landmarks"); if is_instance_valid(lm) and lm.has_method("ort") and not (lm.ort("werkstatt") as Dictionary).is_empty(): return lm.spot("werkstatt")
	var o: Array = _d.abschleppen.ort; var p := Vector3(o[0], 0, o[1]); var geo := get_node_or_null("/root/Geo") if is_inside_tree() else null
	if geo and geo.has_method("height"): p.y = geo.height(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(_d.abschleppen.yaw))), p)
func ort_werkstatt() -> Vector3: return platz_werkstatt().origin
func kosten_abschleppen() -> int:
	var km := 0.0; if b: var o := ort_werkstatt(); km = Vector2(b.global_position.x - o.x, b.global_position.z - o.z).length() / 1000.0
	return roundi((float(_d.abschleppen.grund) + km * float(_d.abschleppen.je_km)) * (1.0 - clampf(rabatt, 0.0, 0.9) * 0.5))
## Holt dich ab und stellt das Moped vor die Spaetschicht. Geht immer, notfalls auf Pump. Nur nicht, wenn die Polizei hinter dir her ist.
func abschleppen() -> bool:
	if b == null or not laeuft() or _anhaenger: return false
	if _gesucht > 0: _melde("Jetzt nicht", "Die Polizei ist hinter dir her. Da kommt keiner mit dem Transporter.", "warn"); return false
	if absf(b.st.speed) > 3.0: _melde("Erst anhalten", "Bleib stehen, dann holen sie dich ab.", "warn"); return false
	var preis := kosten_abschleppen(); if not _zahle(preis, "Abschleppen", true, true): return false
	var ui := get_tree().get_first_node_in_group("ui"); _anhaenger = true
	if ui and ui.has_method("abblende"): ui.abblende(_aufladen.bind(preis, ui))                # Bild kurz schwarz, dann steht das Moped da
	else: _aufladen(preis, null)
	return true
func _aufladen(preis: int, ui: Node) -> void:
	if ui and ui.has_method("schliesse_alle"): ui.schliesse_alle()
	_klang("staender"); var x := platz_werkstatt(); var war := stumm; stumm = true; if b.st.crashed: b.reset_upright()
	stumm = war; b.teleport(x.origin, x.basis.get_euler().y); _anhaenger = false
	if ui:                                                                        # noch ist das Bild dunkel: das Gelaende wird erst nachgeladen, so lange bleibt das Moped am Haken
		for i in 180:
			await get_tree().physics_frame; if not is_inside_tree() or b == null: return
			var q := PhysicsRayQueryParameters3D.create(x.origin + Vector3.UP * 1.5, x.origin - Vector3.UP * 1.5, 1, [b.get_rid()])
			var da := not b.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
			if da and i >= 6: b.teleport(x.origin, x.basis.get_euler().y); break
			if b.global_position.y < x.origin.y - 0.3: b.teleport(x.origin, x.basis.get_euler().y)
		for i in 12: await get_tree().physics_frame
	_melde("Abgeschleppt", ("Dein Moped steht vor deiner Garage. Kosten: %d Euro." if load("res://scripts/shop/zuhause.gd").da() else "Dein Moped steht bei der Spätschicht. Kosten: %d Euro.") % preis, "info"); _sprich("abschleppen")

# ------------------------------------------------------------------------------------------------ Notreparatur am Strassenrand
func _naechster() -> Dictionary:                                                     ## was man gerade flicken koennte: Liegenbleiber zuerst
	var o := {}; var bw := -1
	for e: Dictionary in _f.get("liste", []):
		var x := def(e.id); if int(e.stufe) != 2 or not _geht(x) or x.get("art", "") == "sturz": continue
		var w := int(x.schwere) + (10 if x.get("liegenbleiber", false) else 0) + (5 if x.gruppe == "bremse" else 0); if w > bw: bw = w; o = e
	return o
## fuers HUD: {} oder {id, name, text, taste, fortschritt 0..1, sekunden}
func aktion() -> Dictionary:
	if b == null or b.get("abgestiegen") == true and not _schraub.an() or _f.is_empty() or absf(b.st.speed) > 0.8 or b.st.crashed or b.st.airborne or not _zonen.is_empty(): return {}      # in einer Zone gehoert die Taste dem Laden
	var e := _naechster(); if e.is_empty() or _tank() == 2 and not liegen(): return {}                                       # Tank leer und sonst faehrt er noch: erst das Benzin, dann die Schrauberei
	var x := fuer(def(e.id), moped); return {id = x.id, name = x.name, text = x.notreparatur.text, taste = _taste(), fortschritt = fortschritt, sekunden = float(x.notreparatur.sekunden)}
func _flicken(dt: float) -> void:
	var a := aktion(); var drueckt: bool = b.input_enabled and InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren")
	if immer and (b.drive as Dictionary).has("flicken"): drueckt = bool(b.drive.flicken)
	if not drueckt: _losgelassen = true
	if a.is_empty() or not drueckt or not _losgelassen:
		if _schraub.an(): _schraub.ende(false)
		if a.is_empty() and _flick != "": _flick = ""; fortschritt = 0.0; geaendert.emit()                                # wegfahren faengt von vorn an, kurz loslassen nicht
		return
	if _flick != a.id: _flick = a.id; fortschritt = 0.0; _haelt_t = 0.0
	_haelt_t += dt; if _haelt_t < 0.25 or not _schraub.takt(b, def(a.id).slot, dt): return
	var alt := fortschritt; fortschritt += dt / float(a.sekunden)
	if floori(alt * float(a.sekunden) / 0.9) != floori(fortschritt * float(a.sekunden) / 0.9): _klang("ratsche", -4.0)
	if fortschritt >= 1.0: _losgelassen = false; _flick = ""; fortschritt = 0.0; _haelt_t = 0.0; notreparatur(a.id); _schraub.ende(true)
var _haelt_t := 0.0
## Sofort flicken (Handy, Tests). Haelt jedes Mal etwas kuerzer, aber immer weiter als quer durch die ganze Karte (8 km). Der Notlauf bleibt, bis ein neues Teil drin ist.
func notreparatur(id: String) -> bool:
	for e: Dictionary in _f.get("liste", []):
		if e.id != id or int(e.stufe) == 3: continue
		var x := def(id); var n := int(e.get("flick", 0)); if not _geht(x): return false
		var km := maxf(8.0, float(x.notreparatur.km) * pow(0.8, n))
		if int(e.stufe) == 1: _f.n[id] = int(_f.n.get(id, 0)) + 1
		e.flick = n + 1; e.stufe = 3; e.rest = km; e.start = km
		if x.get("weg", false): _wieder_dran(x.slot)
		_rechne(); _klang("teil_einbau"); _melde("Notdürftig geflickt", "%s. Hält ungefähr %d km." % [fuer(x, moped).name, roundi(km)] + " " + _woher(x.slot), "ok"); _sprich("geflickt"); geflickt.emit(_info(e)); return true
	return false

## Schaden von aussen: menge 0..1 vom Teil, grund = Ursache aus defekte.json ("sturz", "vollgas" ...) oder freier Text
func schaden(slot: String, menge: float, grund := "") -> void:
	if _f.is_empty() or menge <= 0.0: return
	_conf.zustand[slot] = snappedf(clampf(zustand(slot) - menge * 0.7, 0.03, 1.0), 0.001); var hat := false; var l: Array = _meine.filter(func(x: Dictionary) -> bool: return x.slot == slot)
	for x: Dictionary in l: if x.ursachen.has(grund): hat = true
	for x: Dictionary in l: if not hat or x.ursachen.has(grund): _f.last[x.id] = minf(float(_f.last.get(x.id, 0.0)) + menge, float(_f.schwelle.get(x.id, 1.0)) * 1.12)
	_f.ruhe = minf(_f.ruhe, 30.0); _rechne()
## Defekt gezielt setzen: stufe 1 Warnung, 2 kaputt
func bestrafe(id: String, stufe := 2) -> bool:
	var x := def(id); if x.is_empty() or _f.is_empty() or _aktiv_im_slot(x.slot): return false
	if not _f.schwelle.has(id): _schwelle(id)
	var e := {id = id, stufe = 1, rest = float(x.vorwarnzeit), start = float(x.vorwarnzeit), flick = 0}; _f.liste.append(e)
	if stufe == 2: _breche(e)
	else: _rechne(); _melde(slot_name(x.slot) + ": da stimmt was nicht", x.vorwarnung.text, "warn"); warnung.emit(_info(e))
	return true

# ------------------------------------------------------------------------------------------------ Licht, Klang, Sprueche
func _licht(dt: float) -> void:
	var st: RefCounted = b.st; var ohne: bool = faktor.licht < 0.45
	if ohne:
		if not _licht_gemerkt: _licht_gemerkt = true; _licht_war = st.headlight
		elif st.headlight: _licht_war = true; _hinweis_t -= dt; if _hinweis_t <= 0.0: _hinweis_t = 20.0; _melde("Das Licht bleibt aus", "Die Birne ist durchgebrannt.", "warn")
		st.headlight = false
	elif _licht_gemerkt and faktor.flackern <= 0.0: st.headlight = _licht_war; _licht_gemerkt = false
	if faktor.flackern > 0.0 and not ohne:
		if not _licht_gemerkt: _licht_gemerkt = true; _licht_war = st.headlight
		if _licht_war: st.headlight = _frng.randf() > float(faktor.flackern)
	_heck_aus = faktor.ruecklicht < 0.45 or (faktor.flackern_h > 0.0 and _frng.randf() < float(faktor.flackern_h))

func _process(dt: float) -> void:
	if b == null or _von_hand or not _an_war or _f.is_empty(): return
	if _heck_aus and b.visual and b.visual.get("mats") is Dictionary and b.visual.mats.has("licht_hinten"):           # Birne tot, Bremslicht hat einen eigenen Faden
		var br := 1.0 if b.st.brake_light else 0.0; (b.visual.mats.licht_hinten as ShaderMaterial).set_shader_parameter("an", br * 1.4)
		if b.visual.get("ruecklicht"): b.visual.ruecklicht.light_energy = br * 1.1
	if DisplayServer.get_name() != "headless": _rauchen(dt)

static var _sfx_s: GDScript
static func _sfx() -> GDScript:
	if _sfx_s == null: _sfx_s = load(SFX)
	return _sfx_s
## Dauergeraeusche der Defekte (Rasseln, Mahlen, Klopfen, Scheppern ...) macht scripts/audio/defekt_audio.gd aus defekte() und zustand()
func _klang(n: String, vol := 0.0, pitch := 1.0) -> void:
	if stumm or b == null or not b.is_inside_tree() or DisplayServer.get_name() == "headless": return
	_sfx().go(n, null if n.begins_with("ui_") else b.global_position + Vector3(0, 0.4, 0), vol, pitch)
## Qualm: blau = verbrennt Oel (Kerze, Kolbenring, Simmerring), weiss = heiss gelaufen oder undicht. Kommt zur normalen Zweitakt-Fahne dazu.
func _rauchen(dt: float) -> void:
	var g := _spiel(); var w: Variant = g.get("world"); if not is_instance_valid(w) or not w.get("sys") is Dictionary or not is_instance_valid(w.sys.get("fx")): return
	var fx: Node = w.sys.fx; var st: RefCounted = b.st; var x: Transform3D = st.transform; var v: Vector3 = st.velocity; var r: float = faktor.rauch
	if faktor.schleift > 0.0 and st.contact_r and st.lean > 0.35 and v.length() > 3.0 and st.surface_r in ["asphalt", "concrete", "cobble"]:      # der Auspuff haengt rechts herunter
		_fz += dt * 9.0; if _fz >= 1.0: _fz = 0.0; fx.funken(x * Vector3(0.20, 0.07, 0.35), x.basis.z + Vector3.UP * 0.15, 4, 2.0 + v.length() * 0.3)
	if r < 0.05 or not st.engine_on: return
	if not is_instance_valid(_rohr): _rohr = b.visual.marker("fx_exhaust") if b.visual and b.visual.has_method("marker") else null
	var p: Vector3 = _rohr.global_position if is_instance_valid(_rohr) else x * Vector3(0.16, 0.30, 0.90); var u := clampf(st.rpm / maxf(st.rpm_max, 1000.0), 0.0, 1.2)
	var c := Color(0.27, 0.39, 0.72) if _rauchart == "blau" else Color(0.92, 0.93, 0.94); _rz += dt * r * (10.0 + 34.0 * clampf(st.load, 0.0, 1.0) + 14.0 * u + 3.0 * minf(v.length(), 12.0))
	_rz = minf(_rz, 4.0)
	while _rz >= 1.0:
		_rz -= 1.0; c.a = clampf((0.18 + 0.34 * r) * _frng.randf_range(0.6, 1.2), 0.05, 0.55)
		fx.rauch(p - v * dt * _frng.randf() + x.basis.z * 0.05, v * 0.20 + x.basis.z * (0.9 + 3.2 * u) + Vector3(_frng.randfn(0, 0.2), _frng.randfn(0.15, 0.15), _frng.randfn(0, 0.2)), _frng.randf_range(0.10, 0.17), c, _frng.randf_range(1.5, 3.0), 4.5)
		if _rauchart == "weiss" and _frng.randf() < 0.35: fx.rauch(x * Vector3(_frng.randf_range(-0.08, 0.08), 0.46, -0.12), v * 0.6 + Vector3.UP * 0.6, 0.07, Color(0.92, 0.93, 0.94, 0.26), 1.2, 5.0)

## Alles, was man beim Fahren nur spuert: Kette springt ueber, Lager ruettelt, Anlassversuche, Hinweis zum Schieben
func _liegen(dt: float) -> void:
	var m: RefCounted = b.motor; var v := absf(b.st.speed); _kick_t = maxf(0.0, _kick_t - dt)
	if m.ruecke != _ruecke: _ruecke = m.ruecke; b.rumble(0.45); b.crash.shake(b, 0.10)
	if faktor.ruettelt > 0.0 and b.st.engine_on: b.rumble(float(faktor.ruettelt) * clampf(b.st.rpm / 6000.0, 0.2, 1.0) * 0.6)
	var ei: float = b.wf.eiert * float(b.wf.contact) + b.wr.eiert * float(b.wr.contact); if ei > 0.0 and v > 2.0: b.rumble(clampf(ei * 60.0, 0.0, 0.5) * (0.5 + 0.5 * sin(b.wf.angle)))      # eierndes Rad im Lenker
	if not liegen() or b.st.crashed: _steht = 0.0; _schob = 0.0; return
	if not _baut.is_empty(): _bau_hinweis(dt)
	if v < 0.6 and _flick == "": _steht += dt
	if faktor.an < 0.5 and v < 0.6 and b._gas > 0.5 and _kick_t <= 0.0: _kick_t = 1.7; _klang("kick", -2.0, _frng.randf_range(0.92, 1.05))
	if v > 0.8 and v < 3.2 and b._gas > 0.5: _schob += dt; if _schob > 2.5: _schob = -90.0; _sprich("schieben")
	if _steht > 7.0 and _steht < 100.0: _steht = 100.0; b._hinweis("schieben", 3, "Keine Lust zu schrauben?" if _baut.is_empty() else "Es fährt noch nicht", "Gas halten = schieben. Oder ruf mit dem Handy [%s] die Spätschicht, die holt dich ab." % b._taste("handy"))

func _melde(titel: String, text: String, art: String) -> void:
	if stumm or not is_inside_tree(): return
	_rede_t = 12.0; var ev := get_node_or_null("/root/Events"); if ev: ev.toast.emit(Fahrzeug.text(titel, moped), Fahrzeug.text(text, moped), art)
## Benzin im Tank: 0 genug (oder gar kein Tank), 1 auf Reserve, 2 leer
func _tank() -> int: return 0 if b == null or float(b.st.tank) < 0.0 else 2 if float(b.st.tank) <= 0.0 else int(b.st.reserve)
## Fuer tank.gd: gerade steht eine Panne im Bild, der Kolben klemmt oder das Moped liegt mit einem Schaden. Dann mit Reserve und "Tank leer" noch warten
func redet() -> bool: return _rede_t > 0.0 or b != null and not _f.is_empty() and (liegen() or float(b.klemmer) > 0.0)
var _rede_t := 0.0
## Spruch zur Lage. Saetze ohne Sprecher kommen immer, die Crew redet erst mit, wenn man sie kennt. Nichts wiederholt sich so schnell.
func _sprich(gruppe: String) -> void:
	if stumm or _sagt_t > 0.0 or not is_inside_tree(): return
	var kennt := kennt_werkstatt()
	var l: Array = (_d.texte.get(gruppe, []) as Array).filter(func(t: Array) -> bool: return not t[1] in _gesagt and (kennt or t[0] == ""))
	if l.is_empty(): return
	var t: Array = l[_frng.randi() % l.size()]; _gesagt.append(t[1]); if _gesagt.size() > 40: _gesagt.pop_front()
	_sagt_t = 14.0; var ev := get_node_or_null("/root/Events"); if ev: ev.say.emit(t[0], t[1], clampf(1.6 + str(t[1]).length() * 0.055, 2.5, 6.5))
## Was die Mitspieler sehen (net/net.gd): Bit 1 qualmt oder dampft, Bit 2 liegt mit Panne, Bit 4 Notlauf
func zeichen() -> int:
	if b == null or _f.is_empty(): return 0
	return int(faktor.rauch > 0.3 or b.waerme.stufe() >= 1 and not b.motor.elektro) | int(liegen() or float(b.klemmer) > 0.0) << 1 | int((_f.liste as Array).any(func(e: Dictionary) -> bool: return int(e.stufe) == 3)) << 2
func kennt_werkstatt() -> bool:
	var g := _spiel(); if g == null: return false
	var s: Variant = g.state.get("spaetschicht", {}); return s is Dictionary and bool(s.get("entdeckt", s.get("gefunden", false))) or bool(g.state.get("werkstatt_entdeckt", false))
