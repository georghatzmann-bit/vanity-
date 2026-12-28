extends Node
## ZEITLINIE: schreibt jedes Bild ins Protokoll, das laenger als GRENZE ms gedauert hat, mit dem, was darin lief: "[Bild] 640 ms bei 12.4 s: Verkehr 410, Autos 220". main.gd legt den Knoten beim Start an.
## Windows schreibt "Keine Rueckmeldung" ans Fenster, wenn es 5 s nichts verarbeitet. Beim Laden darf darum nichts lange am Stueck laufen (Ziel: nie ueber 500 ms auf einem normalen Rechner).
## notiz(text) = ab jetzt laeuft das. luft(sek) = true, wenn der Hauptfaden seit dem letzten Bild schon so lange rechnet: dann ist ein await get_tree().process_frame faellig.
const GRENZE := 250
const ZEILEN := 80                         ## danach nur noch zaehlen
static var laengstes := 0                  ## ms, seit neu()
static var anzahl := 0
static var _spur: Array = [[0, "Start"]]   ## [ab ms, was] in diesem Bild
static var _t := 0
var _n := 0
## Bleibt doch einmal etwas stehen, steht wenigstens im Protokoll, wo: ein Nebenfaden schaut, ob noch Bilder kommen, und beim Laden, ob es noch neue Schritte gibt
const STEHT := 10000
const STOCKT := 25000
static var laedt := false                  ## main.gd: zwischen Ladebild und "geladen"
static var _zuletzt := "Start"; static var _schritt := 0; static var _aus := false
var _faden: Thread
static func _wache() -> void:
	var schon := -1
	while not _aus:
		OS.delay_msec(100); var j := Time.get_ticks_msec(); if _t > 0 and j - _t > STEHT and schon != _t: schon = _t; print("[Bild] STEHT seit %d s, zuletzt: %s" % [STEHT / 1000, _zuletzt])
static func notiz(t: String) -> void: _zuletzt = t; _schritt = Time.get_ticks_msec(); if _spur.size() < 200: _spur.append([Time.get_ticks_msec(), t])
static func luft(ms := 60) -> bool: return _t > 0 and Time.get_ticks_msec() - _t > ms          # ohne den Knoten (Pruefstaende) nie
## Laeuft der Hauptfaden schon zu lange am Stueck, kommt hier erst ein Bild: das Ladebild bewegt sich weiter, und das Fenster bleibt ansprechbar.   await Zeitlinie.atmen(self)
static func atmen(n: Node, ms := 40) -> void: if luft(ms) and n.is_inside_tree(): await n.get_tree().process_frame
## Dateien (keine Skripte) im Hintergrund einlesen, waehrend das Ladebild weiterlaeuft. Das Ergebnis festhalten, sonst ist es gleich wieder weg.
static func hole(n: Node, pfade: Array) -> Array:
	var offen := []; var da := []
	for p: String in pfade: if ResourceLoader.exists(p) and not p in offen and not ResourceLoader.has_cached(p) and ResourceLoader.load_threaded_request(p) == OK: offen.append(p)
	for p: String in offen:
		while ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and n.is_inside_tree(): await n.get_tree().process_frame
		da.append(ResourceLoader.load_threaded_get(p))
	return da
## Skripte ziehen beim Einlesen alle nach, die sie brauchen: net.gd zwoelf Stueck, das waren bis zu 500 ms am Stueck. Darum die groessten einzeln vorweg, mit Bildern dazwischen.
## Absichtlich im Hauptfaden: Skripte aus mehreren Faeden gleichzeitig zu uebersetzen, ist in Godot nicht zuverlaessig genug.
const VORAB := {
	ui = ["ui/stil", "ui/zeichnen", "ui/bausteine", "ui/kartenbild", "ui/einstellungen", "net/fassung", "ui/hud", "ui/meldungen", "ui/laden"], sfx = ["audio/sfx"], music = ["audio/music"], ambience = ["audio/ambience"], economy = ["career/economy"],
	showroom = ["bike/bike_visual", "shop/verkaeufer", "shop/probefahrt"], spaetschicht = ["world/landmarks", "shop/spaet_netz", "shop/spaetschicht"], life = ["life/netz", "life/verkehr", "life/police_netz", "life/police_wagen", "bike/elektro", "bike/bike", "life/police_kraftrad", "life/police_denken", "life/police_jagd", "life/police_dienst", "life/police_beamter", "life/police_stelle", "life/police", "life/police_optik", "life/police_kraftrad_optik", "life/leute", "life/passanten"],
	missions = ["jobs/strecke", "missions/katalog", "jobs/marker", "missions/lauf", "missions/geschichte", "missions/chaos", "missions/anzeige"], jobs = ["jobs/wirtschaft", "jobs/arten", "jobs/weg", "bike/dyno", "jobs/konto", "jobs/kunden", "jobs/sammeln", "jobs/markt", "jobs/sponsoren", "jobs/wetten", "jobs/tagesauftrag", "jobs/betrieb", "jobs/spaet", "jobs/fracht"],
	net = ["net/code", "net/paket", "net/leitung", "net/vermittler", "net/bruecke", "net/weg", "net/freunde", "ui/lobby_teile", "net/mitfuss", "bike/crash", "net/mitfahrer", "net/modus", "net/umzug", "net/verteiler", "net/regeln", "net/lan", "net/anzeige", "net/net"],
	admin = ["net/admin_liste", "net/admin_schloss", "fx/admin_spieler", "fx/admin_show", "net/admin"],
	sozius = ["bike/sozius_platz", "bike/sozius_aufab", "bike/sozius_haltung", "net/sozius"],
	fahrt = ["audio/engine_audio", "fx/bike_fx", "bike/zufuss", "camera/fuss_kamera", "camera/camera_rig", "camera/mopedschau"]}
static var _halt: Array = []
static func lies(n: Node, k: String) -> void:
	for s: String in VORAB.get(k, []):
		var p := "res://scripts/" + s + ".gd"; if ResourceLoader.exists(p): notiz("Skript " + s); _halt.append(load(p)); await atmen(n)
static func neu() -> void: laengstes = 0; anzahl = 0
static func wovon(spur: Array, bis: int) -> String:
	var l := PackedStringArray()
	for i in spur.size(): var ms: int = (spur[i + 1][0] if i + 1 < spur.size() else bis) - spur[i][0]; if ms >= 40 or spur.size() == 1: l.append("%s %d" % [spur[i][1], ms])
	return ", ".join(l)
func _init() -> void: name = "zeitlinie"; process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = -1000
func _ready() -> void: print("[Bild] Programm da nach %.1f s" % (Time.get_ticks_msec() * .001)); _t = Time.get_ticks_msec(); _aus = false; _faden = Thread.new(); _faden.start(_wache, Thread.PRIORITY_LOW)
func _exit_tree() -> void: _aus = true; if _faden: _faden.wait_to_finish(); _faden = null
func _process(_d: float) -> void:
	var j := Time.get_ticks_msec(); var ms := j - _t; laengstes = maxi(laengstes, ms)
	if ms >= GRENZE:
		_spur[0][0] = maxi(_spur[0][0], _t); anzahl += 1; _n += 1; if _n <= ZEILEN: print("[Bild] %d ms bei %.1f s: %s" % [ms, j * .001, wovon(_spur, j)])
	_t = j; _spur = [[j, _spur.back()[1]]]
	if laedt and j - _schritt > STOCKT: _schritt = j; print("[Bild] Laden stockt seit %d s, zuletzt: %s" % [STOCKT / 1000, _zuletzt])
