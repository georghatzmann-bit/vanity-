extends Node
## ENDEPROBE: bringt das Spiel in eine bestimmte Lage und schliesst es dort so, wie es der Spieler tut (X, Alt+F4, "Beenden"). Gemessen wird von aussen: dev/test_ende.gd, tools/fenster_pruefung.ps1
##   ... -- --endeprobe=menue|laden10|laden50|laden90|fahrt|pause|handy|wirt|gast|zurueck [--code=ADRESSCODE] [--zahl=4711] [--weiter=0.5] [--router=stumm]
##   zahl kommt kurz vor dem Schliessen in den Spielstand: steht sie danach in der Datei, ist nichts verloren gegangen. zurueck = ins Hauptmenue und melden, wie lange das laengste Bild war
## Schreibt [Ende] ab <Unixzeit in ms> ins Protokoll, sobald geschlossen wird.
const Startklar := preload("res://scripts/core/startklar.gd")
const ANTEIL := {laden10 = .10, laden50 = .50, laden90 = .90}
var main: Node
var _lage := ""; var _welt: Node; var _f := 0.0; var _fertig := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; _lage = Startklar.wert("--endeprobe"); Startklar.merker_immer = true
	if not ANTEIL.has(_lage): _los()
func _process(_d: float) -> void:
	if _fertig or not ANTEIL.has(_lage): return
	if _welt == null and main.world != null: _welt = main.world; _welt.progress.connect(func(_t: String, f: float) -> void: _f = maxf(_f, f))
	if _f >= ANTEIL[_lage]: _zu()
func _warte(s: float) -> void: await get_tree().create_timer(s, true, false, true).timeout
func _bis(c: Callable, s: float) -> bool:
	var e := Time.get_ticks_msec() + int(s * 1000.0)
	while not c.call():
		if Time.get_ticks_msec() > e: print("[Ende] FEHLER: %s kam nicht zustande" % _lage); return false
		await get_tree().process_frame
	return true
func _los() -> void:
	await get_tree().process_frame
	if not await _bis(func() -> bool: return main.ui != null and main.ui.offen("menue") and main.ui._laden == null, 240.0): _zu(); return
	var ui: Node = main.ui; await _warte(.3)
	if _lage == "menue": _zu(); return
	var net: Node = main.mod.get("net")
	if _lage in ["wirt", "gast"]:
		net.upnp_an = Startklar.arg("--mit-upnp"); net.treff_an = not Startklar.arg("--ohne-treff"); if Startklar.wert("--router") == "stumm": net.upnp_an = true; (load("res://scripts/net/upnp.gd") as GDScript).stumm = 20000          # Router antwortet beim Suchen und beim Loeschen ewig nicht
		if not Game.has_save(): Game.start_new()
		var ok: bool = await net.host() if _lage == "wirt" else await net.join(Startklar.wert("--code")); if not ok: print("[Ende] FEHLER: online geht nicht"); _zu(); return
		if _lage == "wirt": print("[Ende] code ", net.codes().map(func(c: Dictionary) -> String: return str(c.code)))
		await main._begin(false)
	else: ui.los(ui.start_new)
	if not await _bis(func() -> bool: return ui.im_spiel and is_instance_valid(Game.player), 60.0): _zu(); return
	Game.state.erase("frisch"); Input.action_press("gas"); await _warte(float(Startklar.wert("--weiter", "1.5")))
	match _lage:
		"pause": Input.action_release("gas"); ui.pause(); await _warte(.3)
		"handy": Input.action_release("gas"); ui.open_phone(); await _warte(.3)
		"zurueck":
			var t := Time.get_ticks_usec(); var lang := 0; ui.los(ui.quit_to_menu); var m := {}; var bis := Time.get_ticks_msec() + 4000
			while Time.get_ticks_msec() < bis: await get_tree().process_frame; var j := Time.get_ticks_usec(); lang = maxi(lang, j - t); t = j
			print("[Ende] zurueck: laengstes Bild %d ms" % (lang / 1000))
	_zu()
func _zu() -> void:
	if _fertig: return
	_fertig = true; Game.state.probe = int(Startklar.wert("--zahl", "0")); print("[Ende] ab %d" % int(Time.get_unix_time_from_system() * 1000.0))
	if Startklar.arg("--gegen"):                                         # so ging es bis 0.2.1: speichern, dann baut Godot die ganze Stadt ab. Nur zum Vergleichen
		if main.bike: main._remember()
		Game.save(); Game.sichern_fertig(); Startklar.ort(""); print("[Ende] zeiten alter Weg"); get_tree().quit(); return
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
