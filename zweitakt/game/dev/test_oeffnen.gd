extends SceneTree
## Wie lange steht das Bild beim ersten und zweiten Oeffnen von Werkstatt, Haendler, Handy ... und bei einem fremden Moped auf der Buehne? Ganzes Spiel ohne Bild:
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --script res://dev/test_oeffnen.gd   (Ruckler beim Fahren: dev/messfahrt.gd)
var g: Node; var main: Node; var _v := 0; var _lang := 0.0; var _wann := 0; var _n := 0; var _cv := 0; var _cpu := 0.0
func _initialize() -> void: _run.call_deferred()
## Rechenzeit des Hauptfadens in us (nur Linux, sonst 0): anders als die Uhr haengt sie nicht davon ab, was der Rechner nebenher tut
func cpu() -> int: var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ); return int(f.get_line().get_slice(" ", 0)) / 1000 if f else 0
func _bild() -> void: var ct := cpu(); _cpu = maxf(_cpu, (ct - _cv) / 1000.0); _cv = ct; var u := Time.get_ticks_usec(); var d := (u - _v) / 1000.0; _v = u; _n += 1; if d > _lang: _lang = d; _wann = _n
func ab() -> void: _lang = 0.0; _wann = 0; _n = 0; _v = Time.get_ticks_usec(); _cv = cpu(); _cpu = 0.0
func bis(sek: float, f := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame
		if f.is_valid() and f.call(): return true
	return false
func _run() -> void:
	Engine.max_fps = 60; g = root.get_node("Game"); g.fluechtig = true; g.settings.hilfe_gefragt = true; g.settings.fps_grenze = 60; process_frame.connect(_bild)
	main = load("res://scenes/main.tscn").instantiate(); main.name = "main"; root.add_child(main)
	if not await bis(110.0, func() -> bool: return main.ui != null and main.ui.offen("menue") and main.ui._laden == null): print("[Oeffnen] FEHLER: Menue kam nicht"); quit(2); return
	main.ui.los(main.ui.start_new)
	if not await bis(40.0, func() -> bool: return main.ui.im_spiel and is_instance_valid(g.player)): print("[Oeffnen] FEHLER: Spiel startet nicht"); quit(2); return
	await bis(2.0); if main.mod.get("missions"): main.mod.missions.abort()
	ab(); await bis(3.0); print("[Oeffnen] Ruhe: laengstes Bild %.0f ms" % _lang); var ui: Node = main.ui
	var R0: GDScript = load("res://scripts/ui/raum3d.gd"); R0.set("hinten", not OS.get_cmdline_user_args().has("--alt"))
	ab(); ui.open_garage(); var u0 := Time.get_ticks_usec(); await process_frame; var stand := await bis(20.0, func() -> bool: var r: Node = ui.oberster().raum; return r != null and r.visual != null and (r.spaet == null or r.spaet.geladen()))          # seit 0.2.2 steht das Moped in der eigenen Garage oder im Studio, nicht mehr im Spaetschicht-Keller: dann ist spaet leer
	print("[Oeffnen] Werkstatt zum ersten Mal, Raum und Moped stehen: %s nach %.0f ms, laengstes Bild %.0f ms (Bild %d), davon Rechenzeit %.0f ms" % [stand, (Time.get_ticks_usec() - u0) / 1000.0, _lang, _wann, _cpu]); if OS.get_cmdline_user_args().has("--nur=garage"): quit(0); return
	for runde in 2:
		for n: String in ["garage", "dealer", "handy", "karte", "rathaus", "pause"]:
			ui.schliesse_alle(); await bis(.6); ab(); var u := Time.get_ticks_usec(); ui.oeffne(n) if n in ["karte", "pause"] else ui._teil2(n, ""); var auf := (Time.get_ticks_usec() - u) / 1000.0; _v = Time.get_ticks_usec(); await bis(1.6)
			print("[Oeffnen] %d. Mal %-9s oeffne() %4.0f ms, danach laengstes Bild %4.0f ms (Bild %d)" % [runde + 1, n, auf, _lang, _wann])
	ui.schliesse_alle(); await bis(.5); ui.open_garage(); await bis(1.0); var ra: Node = ui.oberster().get("raum") if ui.oberster() else null
	if ra:
		var R: GDScript = ra.get_script()
		for h: bool in [false, true]:
			R.set("hinten", h)
			for id: String in ["schwalbe", "sr50", "star", "habicht"] if not h else ["s50", "s51e", "beta", "eride"]:
				if not ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id): continue
				ab(); var u := Time.get_ticks_usec(); ra.moped(id, g.stock_config(id)); var z := (Time.get_ticks_usec() - u) / 1000.0; _v = Time.get_ticks_usec(); await bis(2.0); print("[Oeffnen] fremdes Moped %-9s %s: Aufruf %4.0f ms, laengstes Bild danach %4.0f ms (Bild %d), steht: %s" % [id, "Hintergrund" if h else "sofort     ", z, _lang, _wann, ra.visual.bike])
		R.set("hinten", false); ab(); var u2 := Time.get_ticks_usec(); ra.moped(str(g.player.cfg.bike), g.config()); print("[Oeffnen] eigenes Moped wieder: %.0f ms" % ((Time.get_ticks_usec() - u2) / 1000.0))
	ui.schliesse_alle(); await bis(.5)
	print("[Oeffnen] FERTIG"); quit(0)
