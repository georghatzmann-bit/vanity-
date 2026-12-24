extends Node
## STARTKLAR: alles, was auf einem fremden Rechner beim ersten Start schiefgehen kann. main.gd legt den Knoten an (Gruppe "startklar").
##   Grafikstufe   beim allerersten Start nach der Karte raten (stufe_fuer), dann im Menue und beim Fahren nachmessen: ruckelt es, eine Stufe runter.
##                 Aendert der Spieler die Stufe selbst, ist Schluss damit (settings.stufe_auto = false).
##   kein Vulkan   hindernis() sagt warum, meldung() zeigt eine verstaendliche Seite statt eines leeren Fensters
##   Protokoll     user://logs/godot.log (Godot schreibt es selbst, die letzten 5 bleiben): Kopf mit Rechnerdaten, danach alle Fehler. ordner() zeigt es im Explorer
##   Absturzmerker user://lauf.json lebt nur, solange das Spiel laeuft. Liegt es beim Start noch da, war das letzte Ende keins. Ging schon das Laden schief: abgesicherter Start
##   Fenster       fenster(voll) passt die Groesse an den Bildschirm an, F11 oder Alt+Eingabe schaltet um
const MERKER := "user://lauf.json"
const STUFEN := ["niedrig", "mittel", "hoch", "ultra"]
const NAMEN := {niedrig = "Niedrig", mittel = "Mittel", hoch = "Hoch", ultra = "Ultra"}
const ZU_LANGSAM := 34.0                   ## Bilder pro Sekunde, darunter geht es eine Stufe runter
const FENSTER_S := 5.0                     ## so lange wird je Messung gesammelt
const RUHIG := 8                           ## so viele gute Messungen beim Fahren, dann steht die Stufe fest

static var letztes_ende := ""              ## "" = sauber beendet, sonst wo es aufgehoert hat: start | laden | menue | fahrt
static var zaehler: Zaehler                ## zaehlt Fehlermeldungen (Selbsttest, Protokoll)

var _dt := PackedFloat32Array(); var _sum := 0.0; var _warte := 6.0; var _gut := 0; var _menue := true; var an := false          ## an: main.gd, sobald das Menue da ist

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
		var t := OS.get_video_adapter_driver_info(); l.append("Grafikkarte: %s (%s), Treiber %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(), " ".join(t) if t.size() > 0 else "unbekannt"])
		l.append("Grafikart: %s, %s, %s" % [RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_api_version()])
		var b := DisplayServer.window_get_current_screen(); l.append("Bildschirm: %d x %d, %.0f Hz, %d Bildschirme" % [DisplayServer.screen_get_size(b).x, DisplayServer.screen_get_size(b).y, _hertz(), DisplayServer.get_screen_count()])
	l.append("Einstellung: Grafik %s, Bildschärfe %d %%, %s" % [s.get("preset", "?"), roundi(float(s.get("render_scale", 1.0)) * 100.0), "Vollbild" if s.get("fullscreen", true) else "Fenster"])
	return l

# ------------------------------------------------------------------ Start: vor allem anderen aufrufen
static func anfang() -> void:
	if zaehler == null: zaehler = Zaehler.new(); OS.add_logger(zaehler)
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game")
	if selbsttest(): g.fluechtig = true; g.leer(); g.settings = g.default_settings(); g.settings.fullscreen = false; g.settings.preset = wert("--stufe", "mittel")          # fasst weder Spielstand noch Einstellungen an
	var s: Dictionary = g.settings
	if FileAccess.file_exists(MERKER) and not selbsttest():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MERKER)); letztes_ende = str(d.get("ort", "start")) if d is Dictionary else "start"
	var karte := "" if ohne_bild() else RenderingServer.get_video_adapter_name()
	if hindernis() == "" and not ohne_bild() and not arg("--fenster") and not selbsttest() and (not FileAccess.file_exists(g.SETTINGS) or s.has("karte") and s.karte != karte):          # erster Start oder andere Grafikkarte
		s.karte = karte; s.stufe_auto = true; s.preset = stufe_fuer(karte, RenderingServer.get_video_adapter_type()); s.render_scale = schaerfe_fuer(DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())); g.save_settings()
	elif letztes_ende in ["start", "laden"] and not arg("--fenster"):                              # letztes Mal nicht bis ins Menue gekommen: so sparsam wie moeglich
		s.stufe_auto = false; s.preset = "niedrig"; s.render_scale = minf(float(s.get("render_scale", 1.0)), .8); s.fullscreen = false
	print("\n".join(rechner())); if letztes_ende != "": print("Letztes Mal nicht sauber beendet (%s)" % letztes_ende)
	ort("start")

static var merker_immer := false          ## nur fuer dev/test_startklar.gd
## Merkt sich, wie weit das Spiel ist. "" = sauber beendet
static func ort(o: String) -> void:
	if selbsttest() or arg("--fenster") or ohne_bild() and not merker_immer: return          # Pruefungen ohne Bild hinterlassen keinen Merker
	if o == "":
		if FileAccess.file_exists(MERKER): DirAccess.remove_absolute(ProjectSettings.globalize_path(MERKER))
		return
	var f := FileAccess.open(MERKER, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({ort = o, zeit = Time.get_datetime_string_from_system()})); f.close()

# ------------------------------------------------------------------ Grafikstufe raten
## Vorsichtig: lieber eine Stufe zu niedrig als ein Ruckelspiel. "ultra" waehlt nur der Spieler selbst.
static func stufe_fuer(karte: String, art: int) -> String:
	var k := karte.to_lower(); var r := RegEx.new()
	if art == RenderingDevice.DEVICE_TYPE_CPU or k.contains("llvmpipe") or k.contains("swiftshader") or k.contains("basic render"): return "niedrig"
	var mobil := k.contains("laptop") or k.contains("mobile") or k.contains("max-q")
	r.compile("(rtx|gtx|gt|mx|rx|arc)\\s*(?:\\(tm\\)\\s*)?(?:pro\\s*)?([ab]?)(\\d{3,4})(m\\b)?"); var m := r.search(k)
	if m:
		var n := int(m.get_string(3)); mobil = mobil or m.get_string(4) != ""
		match m.get_string(1):
			"rtx":
				if n >= 9000: return "mittel"
				if n < 2000: return "mittel"                                                            # RTX A2000 und andere Arbeitskarten
				var rang := n % 100; var reihe := n / 1000; if rang >= (70 if reihe == 2 or mobil else 60): return "hoch"
				return "mittel"
			"gtx": return "mittel" if n >= 1650 or n in [1060, 1070, 1080, 980, 970] and not mobil else "niedrig"
			"rx":
				if n < 1000: return "mittel" if n >= 570 and not mobil else "niedrig"
				var rang := n % 1000; if n >= 6000 and rang >= (800 if mobil else 700) or n >= 9000: return "hoch"
				return "mittel" if rang >= 600 else "niedrig"
			"arc": return "mittel" if n >= 570 else "niedrig"
			_: return "niedrig"
	if art == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or k.contains("intel") or k.contains("radeon(tm) graphics") or k.contains("radeon graphics"): return "niedrig"
	return "mittel"
## Sehr feine Bildschirme (4K) nicht voll ausrechnen: Zielgroesse hoechstens etwa 2560 x 1440
static func schaerfe_fuer(g: Vector2i) -> float:
	var px := float(g.x) * float(g.y); if px < 1.0: return 1.0
	return clampf(snappedf(sqrt(2560.0 * 1440.0 / px), .05), .5, 1.0)

# ------------------------------------------------------------------ Fenster
static func fenster(voll: bool) -> void:
	if ohne_bild(): return
	var m := DisplayServer.window_get_mode(); var war := m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if voll:
		if not war: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		return
	if war: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var platz := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen()); var g := DisplayServer.window_get_size()
	if platz.size.x < 200 or (not war and g.x <= platz.size.x and g.y <= platz.size.y - 30): return          # passt schon, der Spieler hat es vielleicht selbst gezogen
	var h := minf(platz.size.y * .84, platz.size.x * .84 * 9.0 / 16.0); g = Vector2i(roundi(h * 16.0 / 9.0), roundi(h)); DisplayServer.window_set_size(g); DisplayServer.window_set_position(platz.position + (platz.size - g) / 2)

func _init() -> void: name = "startklar"; add_to_group("startklar"); process_mode = Node.PROCESS_MODE_ALWAYS
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_F11 or e.alt_pressed and e.keycode in [KEY_ENTER, KEY_KP_ENTER]):
		Game.settings.fullscreen = not Game.settings.fullscreen; fenster(Game.settings.fullscreen); Game.save_settings(); get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ Nachmessen
## Laeuft nur, solange die Stufe automatisch ist. Median statt Mittelwert: einzelne Haenger (Nachladen, Shader) zaehlen nicht.
func _process(dt: float) -> void:
	if not an or not Game.settings.get("stufe_auto", false) or ohne_bild(): return
	if get_tree().paused or not DisplayServer.window_is_focused() or get_viewport().disable_3d or Engine.time_scale < .9: _neu(2.0); return
	if Game.in_menu != _menue: _menue = Game.in_menu; _neu(8.0); _gut = 0
	messen(dt)
## Ein Bild auswerten (vom Test auch direkt aufgerufen)
func messen(dt: float) -> void:
	if _warte > 0.0: _warte -= minf(dt, .25); return
	_dt.append(dt); _sum += dt; if _sum < FENSTER_S or _dt.size() < 8: return
	_dt.sort(); var bps := 1.0 / maxf(_dt[_dt.size() / 2], .0001); _neu(1.0)
	if bps < minf(ZU_LANGSAM, _hoechstens() * .85): _runter(bps); return
	if _menue: return                                                   # im Menue ist wenig los: gut heisst da noch nichts
	_gut += 1
	if _gut >= RUHIG: Game.settings.stufe_auto = false; Game.save_settings(); print("Grafikstufe %s passt (%.0f Bilder pro Sekunde)" % [Game.settings.preset, bps])
## Mehr Bilder kann es gar nicht geben (Begrenzung in den Einstellungen oder traeger Bildschirm)
func _hoechstens() -> float:
	var h := float(Engine.max_fps) if Engine.max_fps > 0 else 999.0
	if not ohne_bild() and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED: h = minf(h, _hertz())
	return h
func _neu(warte: float) -> void: _dt.clear(); _sum = 0.0; _warte = maxf(_warte, warte)
func _runter(bps: float) -> void:
	var i := STUFEN.find(str(Game.settings.preset)); _gut = 0
	if i > 0: Game.settings.preset = STUFEN[i - 1]; Events.toast.emit("Grafik angepasst", "Jetzt auf „%s“, damit es flüssig läuft. Ändern kannst du das in den Einstellungen." % NAMEN[STUFEN[i - 1]], "info")
	elif float(Game.settings.render_scale) > .62: Game.settings.render_scale = maxf(.6, float(Game.settings.render_scale) - .2); Events.toast.emit("Grafik angepasst", "Das Bild wird etwas gröber gerechnet, damit es flüssig läuft.", "info")
	else: Game.settings.stufe_auto = false; Game.save_settings(); return
	print("Zu langsam (%.0f Bilder pro Sekunde): Grafik %s, Bildschärfe %.2f" % [bps, Game.settings.preset, Game.settings.render_scale])
	Game.save_settings(); Events.graphics_changed.emit(str(Game.settings.preset)); _neu(8.0)
## "Passende Stufe suchen" in den Einstellungen
func neu_suchen() -> void:
	Game.settings.preset = stufe_fuer(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type()); Game.settings.render_scale = schaerfe_fuer(DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())); Game.settings.stufe_auto = true
	Game.save_settings(); Events.graphics_changed.emit(str(Game.settings.preset)); _gut = 0; _neu(6.0)

# ------------------------------------------------------------------ Grafik geht nicht
static func hindernis() -> String:
	if ohne_bild(): return ""
	if RenderingServer.get_current_rendering_method() != "forward_plus": return "kein_vulkan"
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU and not arg("--fenster") and not selbsttest(): return "ohne_karte"
	return ""

## Schlichte Seite nur aus Grundbausteinen: laeuft auch, wenn Shader und Vorschau nicht gehen. weiter = "Trotzdem starten" (nur wenn es ueberhaupt geht)
static func meldung(eltern: Node, grund: String, weiter := Callable()) -> void:
	const Stil := preload("res://scripts/ui/stil.gd")
	print("Start angehalten: ", grund); var cl := CanvasLayer.new(); cl.layer = 90; eltern.add_child(cl); var w := Control.new(); w.theme = Stil.thema(); w.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(w)
	var f := ColorRect.new(); f.color = Color("#0b0d11"); f.set_anchors_preset(Control.PRESET_FULL_RECT); w.add_child(f); var kante := ColorRect.new(); kante.color = Stil.AKZENT; kante.set_anchors_preset(Control.PRESET_LEFT_WIDE); kante.custom_minimum_size.x = 10; w.add_child(kante)
	var m := CenterContainer.new(); m.set_anchors_preset(Control.PRESET_FULL_RECT); w.add_child(m); var v := VBoxContainer.new(); v.custom_minimum_size.x = 980; v.add_theme_constant_override("separation", 14); m.add_child(v)
	var karte := RenderingServer.get_video_adapter_name(); v.add_child(Stil.label("Deine Grafikkarte macht hier noch nicht mit" if grund == "kein_vulkan" else "Windows benutzt deine Grafikkarte nicht", "titel"))
	v.add_child(Stil.label("ZWEITAKT braucht eine Grafikkarte, die Vulkan kann. Das können fast alle Karten seit 2016. Meistens fehlt nur ein neuer Treiber." if grund == "kein_vulkan" else "Das Bild würde gerade vom Prozessor gemalt, das ruckelt viel zu stark. Fast immer fehlt nur der richtige Treiber für deine Grafikkarte.", "text", Stil.TEXT2, true))
	for t: String in ["Hol dir den neuesten Treiber direkt von NVIDIA, AMD oder Intel und starte den Rechner neu.", "Hat dein Laptop zwei Grafikkarten? Stell in Windows unter System > Bildschirm > Grafik für ZWEITAKT „Hohe Leistung“ ein.", "Klappt es dann immer noch nicht, schick uns die Protokolldatei. Der Knopf unten zeigt sie dir."]:
		var r := HBoxContainer.new(); r.add_theme_constant_override("separation", 16); var n := Stil.label(str(v.get_child_count() - 1), "kopf", Stil.AKZENT); n.custom_minimum_size.x = 28; n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; r.add_child(n); var l := Stil.label(t, "text", null, true); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(l); v.add_child(r)
	v.add_child(Stil.label("Gefunden wurde: " + (karte if karte != "" else "keine Grafikkarte"), "hinweis", Stil.TEXT3)); var kn := HBoxContainer.new(); kn.add_theme_constant_override("separation", 12); v.add_child(kn)
	var knoepfe := [["Spiel schließen", func() -> void: ort(""); (Engine.get_main_loop() as SceneTree).quit()], ["Protokoll zeigen", func() -> void: ordner()]]; if weiter.is_valid(): knoepfe.append(["Trotzdem starten", func() -> void: cl.queue_free(); weiter.call()])
	for q: Array in knoepfe:
		var b := Button.new(); b.text = q[0]; b.custom_minimum_size = Vector2(230, 56); b.add_theme_font_override("font", Stil.kopf()); b.add_theme_font_size_override("font_size", 22); var haupt := kn.get_child_count() == 0
		for z: String in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(z, Stil.box((Stil.AKZENT if haupt else Color(1, 1, 1, .09)).lightened(.12 if z == "hover" else 0.0), 8) if z != "focus" else Stil.rahmen(Color.WHITE, 8, 2))
		for z: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]: b.add_theme_color_override(z, Stil.AUF_AKZENT if haupt else Stil.TEXT)
		b.pressed.connect(q[1]); kn.add_child(b)
	(kn.get_child(0) as Button).grab_focus.call_deferred(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
