extends Node
## STARTKLAR: alles, was auf einem fremden Rechner beim ersten Start schiefgehen kann. main.gd legt den Knoten an (Gruppe "startklar").
##   Automatik     settings.stufe_auto (Standard an): beim ersten Start schaetzen (core/regler.gd), dann im Menue und beim Fahren jede Sekunde nachmessen und in
##                 kleinen Schritten nachstellen. Waehlt der Spieler selbst Stufe oder Aufloesung, ist sie aus.
##                 Andere lesen: bild, spar, schatten, verkehr (Faktoren), nur_welt (graphics_changed gilt gerade nur fuer die Stadt), innen()
##   Leistung      Anzeige zum Einschalten (settings.leistung), nach jeder Fahrt eine Zeile [Leistung] im Protokoll
##   Bildtakt      bildtakt(): VSync und Bildgrenze aus den Einstellungen
##   kein Vulkan   hindernis() sagt warum, meldung() zeigt eine verstaendliche Seite statt eines leeren Fensters
##   Protokoll     user://logs/godot.log (Godot schreibt es selbst, die letzten 5 bleiben): Kopf mit Rechnerdaten, danach alle Fehler. ordner() zeigt es im Explorer
##   Startweg      --weg=normal|sicher|d3d12|einfach kommt vom Launcher (installer/setup/Startweg.cs), --frisch = erster Versuch auf diesem Weg: niedrig, kleines Bild, Fenster.
##                 user://startbericht.json sagt dem Launcher, wie weit dieser Start kam, mit welcher Grafik und warum es nicht ging. Es bleibt liegen, der Launcher loescht es vor dem Start
##   Absturzmerker user://lauf.json lebt nur, solange das Spiel laeuft. Liegt es beim Start noch da, war das letzte Ende keins. Ging schon das Laden schief: abgesicherter Start
##   Fenster       fenster(voll) passt die Groesse an den Bildschirm an, F11 oder Alt+Eingabe schaltet um; schirm() holt es auf den Bildschirm vom letzten Mal
const MERKER := "user://lauf.json"
const BERICHT := "user://startbericht.json"
const NAMEN := {niedrig = "Niedrig", mittel = "Mittel", hoch = "Hoch", ultra = "Ultra"}
const Regler := preload("res://scripts/core/regler.gd")
const FENSTER_S := 1.0                     ## so lange wird je Messung gesammelt

static var letztes_ende := ""              ## "" = sauber beendet, sonst wo es aufgehoert hat: start | laden | menue | fahrt
static var zaehler: Zaehler                ## zaehlt Fehlermeldungen (Selbsttest, Protokoll)

static var bild := .77                     ## innere Aufloesung der Automatik (Anteil je Kante)
static var spar := 0                       ## so viele Schritte aus sky.gd SPAREN gelten gerade
static var schatten := 1.0                 ## Faktor auf die Schattenweite
static var verkehr := 1.0                  ## Faktor auf die eingestellte Verkehrsdichte (life.gd)
static var nur_welt := false               ## true, waehrend graphics_changed nur der Stadt gilt: Himmel, Licht und Bild behalten ihre Stufe

var an := false                            ## main.gd, sobald das Menue da ist
var regler := Regler.new(); var im_menue := Regler.new()
var _ms := PackedFloat32Array(); var _gpu := PackedFloat32Array(); var _cpu := PackedFloat32Array(); var _sum := 0.0; var _warte := 6.0; var _menue := true
var _stadt := ""; var _reihe: Array = []   ## Stufe, die Gras, Baeume und Haeuser gerade haben; was davon noch umzustellen ist
var _t0 := 0; var _t1 := 0; var _tb := 0; var _rechnen := 0.0; var _rid := RID(); var _tafel: Control
static var _vor: Node                      ## vorzeichnen.gd, solange es laeuft
var _takt_da := false
var _f := {}                               ## Zaehler der laufenden Fahrt

class Zaehler extends Logger:
	var fehler := 0; var warnungen := 0; var liste := {}; var _m := Mutex.new()
	func _log_error(funktion: String, datei: String, zeile: int, code: String, grund: String, _e: bool, art: int, _s: Array[ScriptBacktrace]) -> void:
		_m.lock()
		if art == ERROR_TYPE_WARNING: warnungen += 1
		else:
			fehler += 1; var k := "%s:%d %s %s" % [datei, zeile, funktion, grund if grund != "" else code]
			if liste.has(k) or liste.size() < 60: liste[k] = int(liste.get(k, 0)) + 1
		_m.unlock()

static func ohne_bild() -> bool: return DisplayServer.get_name() == "headless"
static func arg(n: String) -> bool: return OS.get_cmdline_user_args().has(n)
## Wert hinter "--name=" in der Befehlszeile (nach dem einzelnen --), sonst def
static func wert(n: String, def := "") -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with(n + "="): return a.trim_prefix(n + "=")
	return def
## Grafikspeicher der staerksten Karte in MB, 0 = unbekannt (dann gilt die Liste in regler.gd). Der Launcher liest ihn aus Windows und gibt ihn mit: --grafikspeicher=<MB>
static func grafikspeicher() -> int: var mb := wert("--grafikspeicher", "0"); return clampi(int(mb), 0, 262144) if mb.is_valid_int() and int(mb) >= 64 else 0
static func selbsttest() -> bool: return arg("--selbsttest") or wert("--selbsttest") != ""
static func version() -> String: return str(ProjectSettings.get_setting("application/config/version_anzeige", ProjectSettings.get_setting("application/config/version", "1.0")))

# ------------------------------------------------------------------ Protokoll
static func protokoll() -> String: return ProjectSettings.globalize_path("user://logs")
## Bisher uebersetzte Shader-Fassungen (Pipelines)
static func shader() -> int:
	var n := 0; for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]: n += int(Performance.get_monitor(m))
	return n
static func _hertz() -> float: var r := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()); return r if r > 10.0 else 60.0          # manche Treiber melden Unsinn
static func ordner() -> void: OS.shell_show_in_file_manager(protokoll().path_join("godot.log"))
## Rechnerdaten fuer Protokoll und "Angaben kopieren". Keine Namen, keine Pfade.
static func rechner() -> PackedStringArray:
	var g := Engine.get_main_loop() as SceneTree; var s: Dictionary = g.root.get_node("Game").settings; var m := OS.get_memory_info(); var l := PackedStringArray()
	l.append("ZWEITAKT: HEIMSHEIM, Version %s (Godot %s)" % [version(), Engine.get_version_info().string])
	l.append("System: %s %s" % [OS.get_distribution_name(), OS.get_version()])
	l.append("Prozessor: %s, %d Kerne, %.1f GB Speicher" % [OS.get_processor_name(), OS.get_processor_count(), float(m.get("physical", 0)) / 1e9])
	if not ohne_bild():
		var t := OS.get_video_adapter_driver_info(); l.append("Grafikkarte: %s (%s), Treiber %s%s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(), " ".join(t) if t.size() > 0 else "unbekannt", ", %d MB" % grafikspeicher() if grafikspeicher() > 0 else ""])
		l.append("Grafikart: %s, %s, %s" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_api_version()])
		var b := DisplayServer.window_get_current_screen(); l.append("Bildschirm: %d x %d, %.0f Hz, %d Bildschirme" % [DisplayServer.screen_get_size(b).x, DisplayServer.screen_get_size(b).y, _hertz(), DisplayServer.get_screen_count()])
	l.append("Einstellung: Grafik %s%s, Auflösung %d %%, %s, VSync %s, Bildgrenze %s" % ["automatisch, gerade " if auto() else "", s.get("preset", "?"), roundi(innen() * 100.0), "Vollbild" if s.get("fullscreen", true) else "Fenster", "an" if s.get("vsync", true) else "aus", s.get("fps_grenze", 0)])
	return l

# ------------------------------------------------------------------ Start: vor allem anderen aufrufen
static func anfang() -> void:
	if zaehler == null: zaehler = Zaehler.new(); OS.add_logger(zaehler)
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game")
	if selbsttest(): g.fluechtig = true; g.leer(); g.settings = g.default_settings(); g.settings.fullscreen = false; g.settings.preset = wert("--stufe", "mittel"); g.settings.render_scale = .75; g.settings.stufe_auto = arg("--auto")          # fasst weder Spielstand noch Einstellungen an
	var s: Dictionary = g.settings
	if FileAccess.file_exists(MERKER) and not selbsttest():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MERKER)); letztes_ende = str(d.get("ort", "start")) if d is Dictionary else "start"
	if not ohne_bild() and hindernis() == "" and not arg("--fenster") and (not selbsttest() or auto()): _einrichten(s, RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type(), DisplayServer.screen_get_size(DisplayServer.window_get_current_screen()), _hertz())
	if (letztes_ende in ["start", "laden"] or arg("--frisch")) and not arg("--fenster"):         # letztes Mal nicht bis ins Menue gekommen: so sparsam wie moeglich
		s.preset = "niedrig"; s.render_scale = minf(float(s.get("render_scale", 1.0)), .67); s.fullscreen = false; bild = .67; spar = 0
		s.sicher_starts = int(s.get("sicher_starts", 0)) + 1; if s.get("auto_stand") is Dictionary: s.auto_stand.merge({stufe = "niedrig", hoechste = "mittel", bild = .67, spar = 0, welt = 0}, true)
	if not ohne_bild(): g.save_settings()
	print("\n".join(rechner())); if letztes_ende != "": print("Letztes Mal nicht sauber beendet (%s)" % letztes_ende)
	if weg() != "": print("Startweg: %s%s" % [weg(), ", erster Versuch" if arg("--frisch") else ""])
	ort("start")

## Zwei misslungene Starts deckeln die Grafik auf "mittel". Lag es nur an einem Overlay oder am Treiber, waere das auf einer starken Karte fuer immer zu wenig:
## Nach drei guten Starts darf sie EINMAL wieder hoeher. Geht es dann noch einmal schief, bleibt der Deckel.
static func _bewaehrt(s: Dictionary, sparsam: bool) -> void:
	if int(s.get("sicher_starts", 0)) < 2 or sparsam or s.get("deckel_fest", false): s.gute_starts = 0; return
	s.gute_starts = int(s.get("gute_starts", 0)) + 1
	if s.gute_starts >= 3: s.sicher_starts = 1; s.gute_starts = 0; s.deckel_fest = true

static func weg() -> String: var w := wert("--weg"); return w if w in ["normal", "sicher", "d3d12", "einfach"] else ""
static var hindernis_grund := ""          ## kein_vulkan | ohne_karte, solange die Seite dazu steht
static var _im_menue := false
static func _berichte(o: String) -> void:
	_im_menue = _im_menue or o == "menue"; if o in ["laden", "menue"]: hindernis_grund = ""
	var f := FileAccess.open(BERICHT, FileAccess.WRITE); if f == null: return
	f.store_string(JSON.stringify({ort = o, menue = _im_menue, weg = weg(), grund = hindernis_grund, version = version(), grafik = "" if ohne_bild() else RenderingServer.get_current_rendering_driver_name(), sekunden = Time.get_ticks_msec() / 1000})); f.close()
static var merker_immer := false          ## nur fuer dev/test_startklar.gd
## Merkt sich, wie weit das Spiel ist. "" = sauber beendet
static func ort(o: String) -> void:
	if selbsttest() or arg("--fenster") or ohne_bild() and not merker_immer: return          # Pruefungen ohne Bild hinterlassen keinen Merker
	if o == "menue" and not _im_menue: _bewaehrt(_spiel().settings, letztes_ende in ["start", "laden"] or arg("--frisch")); _spiel().save_settings()
	_berichte(o if o != "" else "ende")
	if o == "":
		if FileAccess.file_exists(MERKER): DirAccess.remove_absolute(ProjectSettings.globalize_path(MERKER))
		return
	var f := FileAccess.open(MERKER, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({ort = o, zeit = Time.get_datetime_string_from_system()})); f.close()

# ------------------------------------------------------------------ Automatik: Startwerte
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Game")
static func auto() -> bool: return bool(_spiel().settings.get("stufe_auto", false))
## Kleine Karte (nie ueber "niedrig") oder "niedrig" von Hand: Bilder der Stadt kleiner laden (core/bilder_lader.gd). Schwankt die Automatik nur gerade unten, bleiben sie gross
static func knapp() -> bool: var s: Dictionary = _spiel().settings; return str((s.get("auto_stand", {}) as Dictionary).get("hoechste", "")) == "niedrig" if auto() else str(s.get("preset", "")) == "niedrig"
## Innere Aufloesung, mit der gerade gerechnet wird
static func innen() -> float: return bild if auto() else clampf(float(_spiel().settings.get("render_scale", 1.0)), .4, 1.5)
## Wer 0.1 gespielt hat, hat dort fest "hoch" oder eine andere Stufe gespeichert: einmal auf Automatik stellen (Merkmal auto_02).
static func _einrichten(s: Dictionary, karte: String, art: int, px: Vector2i, hertz: float) -> void:
	if not s.get("auto_02", false): s.auto_02 = true; s.stufe_auto = true; s.erase("auto_stand"); s.render_scale = 1.0
	if not s.get("grenze_02", false): s.grenze_02 = true; if int(s.get("fps_grenze", 0)) == 0: s.fps_grenze = -1          # 0 war bis 0.1 die Vorgabe, also keine bewusste Wahl. Jede andere Zahl bleibt
	if not s.stufe_auto: s.karte = karte; return
	var d: Variant = s.get("auto_stand"); if not d is Dictionary or str(d.get("karte", "")) != karte or str(d.get("schirm", "")) != "%dx%d" % [px.x, px.y]: s.auto_stand = neuer_stand(karte, art, px, hertz)
	else:                                                                # war die Karte letztes Mal nur gestoert (Aufnahme, Download), darf das nicht haengen bleiben: Ziel und Deckel kommen immer frisch von der Karte
		var n := Regler.schaetzen(karte, art, px, hertz, grafikspeicher()); d.mp = n.mp; if Regler.STUFEN.find(str(d.get("heim", ""))) < Regler.STUFEN.find(n.heim): d.heim = n.heim
		if int(s.get("sicher_starts", 0)) < 2: d.hoechste = n.hoechste          # zweimal beim Laden abgestuerzt: der Deckel vom abgesicherten Start bleibt
	s.karte = karte; _uebernehme(s)
static func neuer_stand(karte: String, art: int, px: Vector2i, hertz: float) -> Dictionary:
	var d := Regler.schaetzen(karte, art, px, hertz, grafikspeicher()); d.karte = karte; d.schirm = "%dx%d" % [px.x, px.y]; d.welt = 0; return d
## Weg "einfach" des Launchers: Godot zeichnet mit "mobile". Dem fehlen FSR 2, Eckenschatten, automatische Belichtung und Rechenschritte im Bild, darum bleibt es dort bei "niedrig"
static func mobil() -> bool: return RenderingServer.get_current_rendering_method() == "mobile"
static func _uebernehme(s: Dictionary) -> void:
	var d: Dictionary = s.auto_stand; if mobil(): d.merge({stufe = "niedrig", hoechste = "niedrig"}, true)
	s.preset = str(d.get("stufe", "mittel")); bild = clampf(float(d.get("bild", .77)), Regler.BILD_TIEF if d.get("ruhig", false) else Regler.BILD_MIN, 1.0); spar = int(d.get("spar", 0)); _stadtwerte(int(d.get("welt", 0)))
static func _stadtwerte(w: int) -> void: var q: Array = Regler.WELT[clampi(w, 0, Regler.WELT.size() - 1)]; verkehr = q[0]; schatten = q[1]

# ------------------------------------------------------------------ Fenster
## VOLLBILD ist ein randloses Fenster (WINDOW_MODE_FULLSCREEN). Godot 4.7 macht es unter Windows zwei Punkte groesser als den Schirm und beschneidet es: So schaltet der Grafiktreiber
## nie in seinen exklusiven Betrieb. Startmenue, Overlay und der zweite Bildschirm liegen einfach darueber oder daneben, nichts wird schwarz, nichts minimiert sich. Windows 10 und 11
## reichen das Bild trotzdem ohne Umweg durch, und G-Sync laeuft mit der Einstellung "Fenster und Vollbild" weiter. EXCLUSIVE_FULLSCREEN ist genau so gross wie der Schirm: NVIDIA
## schaltet dann um, und jeder Fensterwechsel flackert. Das gibt es nur noch auf Wunsch (settings.vollbild_exklusiv, Einstellungen, Grafik, Mehr).
## Bildschirm: der, auf dem das Fenster zuletzt war (settings.schirm = Lage und Groesse, denn die Nummern wechseln). Gibt es ihn nicht mehr, der Hauptbildschirm.
static func schirm_merken() -> void:
	if ohne_bild() or selbsttest() or arg("--fenster"): return
	var i := DisplayServer.window_get_current_screen(); var p := DisplayServer.screen_get_position(i); var g := DisplayServer.screen_get_size(i); if g.x > 200: _spiel().settings.schirm = [p.x, p.y, g.x, g.y]
static func schirm_wahl(merk: Variant, schirme: Array, haupt: int) -> int:
	if not merk is Array or merk.size() != 4: return haupt
	for i in schirme.size(): if schirme[i] == Rect2i(int(merk[0]), int(merk[1]), int(merk[2]), int(merk[3])): return i
	for i in schirme.size(): if schirme[i].position == Vector2i(int(merk[0]), int(merk[1])): return i          # gleicher Platz, andere Aufloesung
	return haupt
static func schirm() -> void:
	if ohne_bild(): return
	var i := schirm_wahl(_spiel().settings.get("schirm"), range(DisplayServer.get_screen_count()).map(func(k: int) -> Rect2i: return Rect2i(DisplayServer.screen_get_position(k), DisplayServer.screen_get_size(k))), DisplayServer.get_primary_screen())
	if i != DisplayServer.window_get_current_screen(): DisplayServer.window_set_current_screen(i)
static func fenster(voll: bool) -> void:
	if ohne_bild(): return
	var m := DisplayServer.window_get_mode(); var war := m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if voll:
		var w := DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if bool(_spiel().settings.get("vollbild_exklusiv", false)) else DisplayServer.WINDOW_MODE_FULLSCREEN; if m != w: DisplayServer.window_set_mode(w)
		return
	if war: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var platz := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()); var g := DisplayServer.window_get_size()
	if platz.size.x < 200 or (not war and g.x <= platz.size.x and g.y <= platz.size.y - 30): return          # passt schon, der Spieler hat es vielleicht selbst gezogen
	var h := minf(platz.size.y * .84, platz.size.x * .84 * 9.0 / 16.0); g = Vector2i(roundi(h * 16.0 / 9.0), roundi(h)); DisplayServer.window_set_size(g); DisplayServer.window_set_position(platz.position + (platz.size - g) / 2)

## VSync und Bildgrenze. An = "adaptiv": Kommt ein Bild rechtzeitig, wartet es auf den Bildschirm (nichts reisst). Kommt es zu spaet, wird es sofort gezeigt, statt
## die Bildrate auf die Haelfte fallen zu lassen (60 -> 30). Kann ein Treiber das nicht, nimmt Godot normales VSync. Grenze -1 = passend zum Bildschirm: knapp unter seiner
## Frequenz (G-Sync, FreeSync), bei VSync an einem Bildschirm bis 75 Hz knapp darueber: Der kann das fast nie, 58 Bilder auf 60 Hz waeren dort zwei Ruckler pro Sekunde.
static var _grenze := 0
static var _wunsch := 0                    ## Bildgrenze ohne ruhe
static var ruhe := 0                       ## schwache Karte: gleichmaessig so viele Bilder (regler.gd ruhig), 0 = aus. Gilt erst ab dem Menue, das Laden soll nicht warten
static var hinten := false                 ## das Spiel ist gerade nicht vorn (core/fokus.gd)
static func bildtakt() -> void:
	var s: Dictionary = _spiel().settings; _grenze = grenze(int(s.get("fps_grenze", -1)), 60.0 if ohne_bild() else _hertz(), bool(s.get("vsync", true))); if _grenze == 0: _grenze = 400          # "Keine Grenze": ueber 400 sieht niemand etwas, der Tonserver bekaeme zu wenig Luft (audio/waechter.gd)
	_wunsch = _grenze; if ruhe > 0 and auto(): _grenze = mini(_grenze, ruhe)
	Engine.max_fps = _grenze; if hinten: bildtakt_weg(false)
	if ohne_bild(): return
	var v := DisplayServer.VSYNC_ADAPTIVE if bool(s.get("vsync", true)) else DisplayServer.VSYNC_DISABLED; if DisplayServer.window_get_vsync_mode() != v: DisplayServer.window_set_vsync_mode(v)
## Im Hintergrund reichen 30 Bilder. Beim Laden nicht: das geht bildweise voran und soll auch dann schnell fertig sein, wenn man solange im Browser ist
static func bildtakt_weg(laedt: bool) -> void:
	var n := (_grenze if _grenze > 0 else 60) if laedt else mini(30, _grenze if _grenze > 0 else 30); if Engine.max_fps != n: Engine.max_fps = n
static func grenze(wunsch: int, hertz: float, vsync := false) -> int: return wunsch if wunsch >= 0 else (roundi(hertz) + 3 if vsync and hertz <= 76.0 else maxi(30, roundi(hertz - maxf(2.0, hertz * hertz / 4200.0))))

func _init() -> void: name = "startklar"; add_to_group("startklar"); process_mode = Node.PROCESS_MODE_ALWAYS
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_F11 or e.alt_pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		Game.settings.fullscreen = not Game.settings.fullscreen; fenster(Game.settings.fullscreen); Game.save_settings(); get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ Messen
func _ready() -> void:
	im_menue.nur_bild = true; tree_exiting.connect(_fahrt_ende); if ohne_bild(): return
	if not arg("--ohne-vorbereiten"): Events.graphics_changed.connect(func(_p: String) -> void: _bereit = true; _vorzeichnen(), CONNECT_ONE_SHOT)          # main.gd meldet die Stufe einmal, sobald die Stadt steht
	Events.graphics_changed.connect(func(_p: String) -> void: if _bereit and not nur_welt: load("res://scripts/core/bilder_lader.gd").umstellen(get_tree()))
	_rid = get_viewport().get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(_rid, true)
	get_tree().physics_frame.connect(_los); get_tree().process_frame.connect(_los); RenderingServer.frame_pre_draw.connect(func() -> void: _t1 = Time.get_ticks_usec())
## Erster Aufruf in einem Bild (Physik oder Bildschritt): ab hier rechnet der Prozessor, bis das Zeichnen beginnt
func _los() -> void:
	if _t1 >= _t0: _rechnen = (_t1 - _t0) * .001; _t0 = Time.get_ticks_usec()

func _process(_d: float) -> void:
	if not _reihe.is_empty(): _reihe.pop_front().call()
	if ohne_bild() or not an: return
	if not _takt_da:                                                     # erstes Bild im Menue: Regler auf den geschaetzten oder gelernten Stand
		_takt_da = true; if auto() and Game.settings.has("auto_stand"): regler.setze(Game.settings.auto_stand); im_menue.setze(Game.settings.auto_stand); ruhe = Regler.ruhezahl(_hertz()) if regler.ruhig else 0
		bildtakt()
	if Engine.max_fps != _grenze: bildtakt()                             # andere Einstellungen setzen die Bildgrenze roh, ohne "passend zum Bildschirm"
	if is_instance_valid(_vor): _neu(3.0); return
	var jetzt := Time.get_ticks_usec(); var ms := (jetzt - _tb) * .001 if _tb > 0 else 0.0; _tb = jetzt; if Game.in_menu != _menue: _wechsel()
	# Prozessor = Rechnen vor dem Zeichnen + Zeichenauftraege zusammenstellen. Warten auf Karte oder Bildschirm zaehlt nicht mit.
	var g := RenderingServer.viewport_get_measured_render_time_gpu(_rid); var c := _rechnen + RenderingServer.viewport_get_measured_render_time_cpu(_rid) + RenderingServer.get_frame_setup_time_cpu()
	if _tafel or bool(Game.settings.get("leistung", false)): _anzeige(ms, g, c)
	if get_tree().paused or not DisplayServer.window_is_focused() or get_viewport().disable_3d or Engine.time_scale < .9 or not _menue and get_viewport().get_camera_3d() != Game.camera: _neu(2.0); return
	if _warte > 0.0: _warte -= minf(ms * .001, .25); return
	if not _menue: _zaehle(ms, g, c)
	_ms.append(ms); _gpu.append(g); _cpu.append(c); _sum += ms * .001
	if _sum >= FENSTER_S and _ms.size() >= 8: var h := _ms.size() / 2; var s := _sum; _ms.sort(); _gpu.sort(); _cpu.sort(); messen(s, _ms[h], _gpu[h], _cpu[h]); _neu(0.0)
func _neu(warte: float) -> void: _ms.clear(); _gpu.clear(); _cpu.clear(); _sum = 0.0; _warte = maxf(_warte, warte)

## Menue <-> Fahrt: jede Seite hat ihren eigenen Regler, im Menue wird nur die Aufloesung angefasst
func _wechsel() -> void:
	_menue = Game.in_menu; _neu(4.0 if _menue else 6.0)
	if _menue: _fahrt_ende()
	else: _f = {ab = uebersetzt()}
	if not auto() or not Game.settings.has("auto_stand"): return
	if _menue: im_menue.setze(regler.stand())
	else:
		if _stadt == "": _stadt = str(Game.settings.preset)
		regler.setze(Game.settings.auto_stand); _stadt_stellen(_stadtstufe())
	bild = im_menue.bild if _menue else regler.bild; _himmel("schaerfe")
func _himmel(f: String) -> void: var h := get_tree().get_first_node_in_group("himmel"); if h: h.call(f)
var _bereit := false                       ## das erste Vorzeichnen ist durch (oder laeuft)
func _vorzeichnen() -> void: if Game.world and not is_instance_valid(_vor): _vor = load("res://scripts/core/vorzeichnen.gd").new(); add_child(_vor); _vor.laufen()
## Ein anderer Schattenfilter hat alle uebersetzten Shader geloescht (sky.gd): noch einmal vorzeichnen, gleich in den Einstellungen statt spaeter beim Fahren
static func nochmal() -> void:
	var n := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("startklar"); if n and n._bereit: n._vorzeichnen.call_deferred()
## Fuer den Ladeschirm: wartet, bis alles einmal vorgezeichnet ist (core/vorzeichnen.gd), damit im Menue nichts mehr nachkommt. Haengt nie: nach hoechstens sek Sekunden geht es
## weiter (der Rest laeuft dann im Menue zu Ende), und kommt das Vorzeichnen 20 s lang und 60 Bilder lang keinen Schritt voran, wird es weggeraeumt.
static func vorgezeichnet(sek := 120.0) -> void:
	var t := Engine.get_main_loop() as SceneTree; var ab := Time.get_ticks_msec(); var schritt := -1; var seit := ab; var bilder := 0
	while is_instance_valid(_vor):
		if _vor.schritt != schritt: schritt = _vor.schritt; seit = Time.get_ticks_msec(); bilder = 0
		bilder += 1; var jetzt := Time.get_ticks_msec()
		if jetzt - seit > 20000 and bilder > 60: push_warning("Vorzeichnen steht bei Schritt %d, abgebrochen" % schritt); _vor.abbrechen(); _vor = null; return
		if jetzt - ab > sek * 1000.0: print("[Grafik] Vorzeichnen dauert länger als %d s, Rest läuft im Menü" % int(sek)); return
		await t.process_frame
## Shader-Fassungen, auf die ein Bild warten musste (die im Hintergrund zaehlen nicht)
static func uebersetzt() -> int:
	var n := 0; for m: int in [Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_MESH]: n += int(Performance.get_monitor(m))
	return n

## Eine Messung auswerten (vom Test auch direkt aufgerufen): mittlere Bild-, Grafik- und Prozessorzeit in ms
func messen(sek: float, ms: float, gpu: float, cpu: float, hertz := 0.0) -> void:
	var r := im_menue if _menue else regler; r.hertz = hertz if hertz > 0.0 else _hertz(); r.ziel = Regler.zielbild(r.hertz, _wunsch if ruhe > 0 else Engine.max_fps)
	if not ohne_bild(): var w := get_tree().root.size; r.mp = maxf(.2, w.x * w.y / 1e6)
	if not auto(): r.engpass = "" if ms < 1070.0 / r.ziel else ("grafik" if gpu >= cpu else "prozessor"); return
	var was := r.takt(sek, ms, gpu, cpu); if was != Regler.NICHTS: _umsetzen(was, r)
func _umsetzen(was: int, r: Regler) -> void:
	bild = r.bild; if r == im_menue: _himmel("schaerfe"); return
	if was & Regler.RUHE: ruhe = Regler.ruhezahl(r.hertz) if r.ruhig else 0; bildtakt()
	spar = r.spar; _stadtwerte(r.welt); var s: Dictionary = Game.settings; var st := r.stand(); s.preset = st.stufe; var alt: Dictionary = s.get("auto_stand", {}); st.karte = alt.get("karte", ""); st.schirm = alt.get("schirm", ""); s.auto_stand = st
	print("[Automatik] %s: Stufe %s, Auflösung %d %%, gespart %d, Stadt %d%s" % [r.grund, s.preset, roundi(bild * 100.0), spar, r.welt, ", ruhig mit %d Bildern" % ruhe if ruhe > 0 else ""])
	if was == Regler.RUHE: return
	if was == Regler.BILD: _himmel("schaerfe"); return
	var h := get_tree().get_first_node_in_group("himmel"); if h: h.preset = s.preset; h.umstellen()
	if _stadt == "": _stadt = str(alt.get("stufe", ""))
	_stadt_stellen(_stadtstufe())
	if was & Regler.STUFE and not s.get("auto_gemeldet", false): s.auto_gemeldet = true; Events.toast.emit("Grafik passt sich an", "Das Spiel stellt sich gerade auf deinen Rechner ein.", "info")
func _stadtstufe() -> String: return Regler.STUFEN[maxi(0, regler.stufe - int(Regler.WELT[regler.welt][2]))]
## Gras, Baeume, Haeuser, Kleinkram: ein Teil je Bild, damit das Umstellen selbst nicht haengt
func _stadt_stellen(n: String) -> void:
	if n == _stadt: return
	_stadt = n; _reihe.clear()
	for v: Dictionary in Events.graphics_changed.get_connections(): var c: Callable = v.callable; _reihe.append(func() -> void: if c.is_valid(): nur_welt = true; c.call(n); nur_welt = false)
## Schalter "Automatisch" in den Einstellungen. Beim Einschalten neu schaetzen
func automatik(b: bool) -> void:
	var s: Dictionary = Game.settings; s.stufe_auto = b; s.auto_02 = true
	if b:
		var p := Vector2i(1920, 1080) if ohne_bild() else DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
		s.auto_stand = neuer_stand(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type(), p, 60.0 if ohne_bild() else _hertz()); _uebernehme(s); regler = Regler.new(); regler.setze(s.auto_stand); im_menue.setze(s.auto_stand); ruhe = Regler.ruhezahl(60.0 if ohne_bild() else _hertz()) if regler.ruhig else 0; bildtakt()
	else: aus(); return
	_stadt = str(s.preset); _reihe.clear(); Events.graphics_changed.emit(_stadt); _neu(4.0)

## Automatik weg: alles, was sie weggelassen hat, kommt wieder. Stufe und Aufloesung stehen in den Einstellungen
func aus() -> void: ruhe = 0; bildtakt(); spar = 0; _stadtwerte(0); regler.welt = 0; _stadt = str(Game.settings.preset); _reihe.clear(); Events.graphics_changed.emit(_stadt); _neu(4.0)

# ------------------------------------------------------------------ Leistung: Zeile im Protokoll, kleine Anzeige
func _zaehle(ms: float, g: float, c: float) -> void:
	if not _f.has("n"): var l := PackedInt32Array(); l.resize(400); _f.merge({n = 0, ms = 0.0, g = 0.0, c = 0.0, lang = 0, faecher = l, eng_g = 0, eng_c = 0, sehr = 0.0})
	_f.n += 1; _f.ms += ms; _f.g += g; _f.c += c; _f.faecher[mini(int(ms * 2.0), 399)] += 1; if ms > 50.0: _f.lang += 1
	if ms >= 199.5: _f.sehr += ms
	if regler.engpass == "grafik": _f.eng_g += 1
	elif regler.engpass == "prozessor": _f.eng_c += 1
## Mittel der langsamsten 1 % aller Bilder (ms). faecher = Zaehler je halbe ms, im letzten Fach steckt alles ab 199,5 ms (sehr = deren Summe)
static func schlechtestes(faecher: PackedInt32Array, n: int, sehr := 0.0) -> float:
	var anz := maxi(1, n / 100); var rest := anz; var su := 0.0
	for i in range(faecher.size() - 1, -1, -1): var k := mini(rest, faecher[i]); su += k * ((i + .5) * .5 if i < 399 or sehr <= 0.0 else sehr / faecher[i]); rest -= k; if rest <= 0: break
	return su / anz
func _fahrt_ende() -> void:
	var n := int(_f.get("n", 0)); if n < 30 or float(_f.ms) < 10000.0: _f = {}; return
	var w := get_tree().root.size; var e := "keiner"; if maxi(_f.eng_g, _f.eng_c) > n / 20: e = ("Grafikkarte (%d %% der Zeit)" % (100 * int(_f.eng_g) / n)) if _f.eng_g >= _f.eng_c else ("Prozessor (%d %% der Zeit)" % (100 * int(_f.eng_c) / n))
	print("[Leistung] %s, %d x %d bei %.0f Hz, %s, innen %d %%, gespart %d, Stadt %d | %.1f min, Mittel %.0f Bilder/s, schlechtestes 1 %% %.0f Bilder/s, %d Bilder über 50 ms | Grafik %.1f ms, Prozessor %.1f ms, Engpass: %s | Grafikspeicher %d MB, Shader beim Fahren %d" % [
		RenderingServer.get_video_adapter_name(), w.x, w.y, _hertz(), str(Game.settings.preset) + (" automatisch" if auto() else " von Hand"), roundi(innen() * 100.0), spar, regler.welt, _f.ms / 60000.0, 1000.0 * n / _f.ms, 1000.0 / schlechtestes(_f.faecher, n, _f.sehr), _f.lang, _f.g / n, _f.c / n, e,
		int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), uebersetzt() - int(_f.get("ab", 0))]); _f = {}; Game.save_settings()
var _tz := 0.0; var _tn := 0; var _tg := 0.0; var _tc := 0.0; var _ts := 0.0
func _anzeige(ms: float, g: float, c: float) -> void:
	if not bool(Game.settings.get("leistung", false)): _tafel.get_parent().queue_free(); _tafel = null; return
	if _tafel == null: var cl := CanvasLayer.new(); cl.layer = 80; add_child(cl); _tafel = Tafel.new(); cl.add_child(_tafel)
	_tz += ms * .001; _tn += 1; _tg += g; _tc += c; _ts = maxf(_ts, ms); if _tz < .5: return
	var f := get_viewport().scaling_3d_scale; var v := Vector2(get_tree().root.size) * f; var z := func(x: float) -> String: return ("%.1f" % x).replace(".", ",")
	_tafel.zeige("%d Bilder/s" % roundi(_tn / _tz), "Grafik %s ms   Prozessor %s ms   längstes Bild %d ms" % [z.call(_tg / _tn), z.call(_tc / _tn), roundi(_ts)], "%d × %d (%d %%)   %s%s" % [int(v.x), int(v.y), roundi(f * 100.0), NAMEN.get(Game.settings.preset, ""), ", automatisch" if auto() else ""]); _tz = 0.0; _tn = 0; _tg = 0.0; _tc = 0.0; _ts = 0.0
class Tafel extends Control:
	const Stil := preload("res://scripts/ui/stil.gd")
	var _a := PackedStringArray(["", "", ""])
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; set_anchors_preset(Control.PRESET_CENTER_TOP); offset_left = -265; offset_top = 10
	func zeige(a: String, b: String, c: String) -> void: _a = PackedStringArray([a, b, c]); queue_redraw()
	func _draw() -> void:
		draw_style_box(Stil.box(Color(.03, .035, .05, .72), 8), Rect2(0, 0, 530, 62)); draw_string(Stil.kopf(), Vector2(14, 40), _a[0], HORIZONTAL_ALIGNMENT_LEFT, 130, 24, Stil.AKZENT)
		draw_string(Stil.inter(), Vector2(142, 26), _a[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Stil.TEXT); draw_string(Stil.inter(), Vector2(142, 47), _a[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Stil.TEXT2)

# ------------------------------------------------------------------ Grafik geht nicht
static func hindernis() -> String:
	if ohne_bild(): return ""
	if not RenderingServer.get_current_rendering_method() in ["forward_plus", "mobile"]: return "kein_vulkan"          # mobile = Weg "einfach" des Launchers
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU and not arg("--fenster") and not selbsttest(): return "ohne_karte"
	return ""

## Schlichte Seite nur aus Grundbausteinen: laeuft auch, wenn Shader und Vorschau nicht gehen. weiter = "Trotzdem starten" (nur wenn es ueberhaupt geht)
static func meldung(eltern: Node, grund: String, weiter := Callable()) -> void:
	const Stil := preload("res://scripts/ui/stil.gd")
	print("Start angehalten: ", grund); hindernis_grund = grund; ort("start"); var cl := CanvasLayer.new(); cl.layer = 90; eltern.add_child(cl); var w := Control.new(); w.theme = Stil.thema(); w.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(w)
	var f := ColorRect.new(); f.color = Color("#0b0d11"); f.set_anchors_preset(Control.PRESET_FULL_RECT); w.add_child(f); var kante := ColorRect.new(); kante.color = Stil.AKZENT; kante.set_anchors_preset(Control.PRESET_LEFT_WIDE); kante.custom_minimum_size.x = 10; w.add_child(kante)
	var m := CenterContainer.new(); m.set_anchors_preset(Control.PRESET_FULL_RECT); w.add_child(m); var v := VBoxContainer.new(); v.custom_minimum_size.x = 980; v.add_theme_constant_override("separation", 14); m.add_child(v)
	var karte := RenderingServer.get_video_adapter_name(); v.add_child(Stil.label("Deine Grafikkarte macht hier noch nicht mit" if grund == "kein_vulkan" else "Windows benutzt deine Grafikkarte nicht", "titel"))
	v.add_child(Stil.label("ZWEITAKT braucht eine Grafikkarte, die Vulkan kann. Das können fast alle Karten seit 2016. Meistens fehlt nur ein neuer Treiber." if grund == "kein_vulkan" else "Das Bild würde gerade vom Prozessor gemalt, das ruckelt viel zu stark. Fast immer fehlt nur der richtige Treiber für deine Grafikkarte.", "text", Stil.TEXT2, true))
	for t: String in (["Schließ das Spiel und klick im Launcher noch einmal auf den Knopf. Er startet es dann von selbst auf eine andere Art."] if weg() in ["normal", "sicher", "d3d12"] else []) + ["Hol dir den neuesten Treiber direkt von NVIDIA, AMD oder Intel und starte den Rechner neu.", "Hat dein Laptop zwei Grafikkarten? Stell in Windows unter System > Bildschirm > Grafik für ZWEITAKT „Hohe Leistung“ ein.", "Klappt es dann immer noch nicht, schick uns die Protokolldatei. Der Knopf unten zeigt sie dir."]:
		var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 16); var n := Stil.label(str(v.get_child_count() - 1), "kopf", Stil.AKZENT); n.custom_minimum_size.x = 28; n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; r.add_child(n); var l := Stil.label(t, "text", null, true); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(l); v.add_child(r)
	v.add_child(Stil.label("Gefunden wurde: " + (karte if karte != "" else "keine Grafikkarte"), "hinweis", Stil.TEXT3)); var kn := HBoxContainer.new(); kn.add_theme_constant_override("separation", 12); v.add_child(kn)
	var knoepfe := [["Spiel schließen", func() -> void: ort(""); (Engine.get_main_loop() as SceneTree).quit()], ["Protokoll zeigen", func() -> void: ordner()]]; if weiter.is_valid(): knoepfe.append(["Trotzdem starten", func() -> void: cl.queue_free(); weiter.call()])
	for q: Array in knoepfe:
		var b := Button.new(); b.text = q[0]; b.custom_minimum_size = Vector2(230, 56); b.add_theme_font_override("font", Stil.kopf()); b.add_theme_font_size_override("font_size", 22); var haupt := kn.get_child_count() == 0
		for z: String in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(z, Stil.box((Stil.AKZENT if haupt else Color(1, 1, 1, .09)).lightened(.12 if z == "hover" else 0.0), 8) if z != "focus" else Stil.rahmen(Color.WHITE, 8, 2))
		for z: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]: b.add_theme_color_override(z, Stil.AUF_AKZENT if haupt else Stil.TEXT)
		b.pressed.connect(q[1]); kn.add_child(b)
	(kn.get_child(0) as Button).grab_focus.call_deferred(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
