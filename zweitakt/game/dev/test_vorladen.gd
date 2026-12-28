extends SceneTree
## Vorladen in der Werkstatt (bike_zubehoer.gd vorladen, raum3d.gd): Platz auf, Teile kommen im Nebenfaden, der erste Klick auf jedes Teil darf den Hauptfaden hoechstens 8 ms aufhalten. Danach ist der Vorrat wieder leer
## cd game && godot --headless --path . --script res://dev/test_vorladen.gd [-- --mopeds=s51,schwalbe --slots=ruecklicht]        mit Bild (tools/run.sh 640x360) misst es auch den Speicher der Grafikkarte
var g: Node; var checks := 0; var fails := 0
func _initialize() -> void: _run.call_deferred()
func ok(n: String, w: bool, z := "") -> void:
	checks += 1; if not w: fails += 1; print("  FEHLER ", n, "  ", z)
func _mb() -> String: return "%.0f MB Programm, %.0f MB Grafik" % [OS.get_static_memory_usage() / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0]
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; var R: GDScript = load("res://scripts/ui/raum3d.gd"); R.set("hinten", true); var Z: GDScript = R.BV.Zub
	for m: String in str(a.get("mopeds", "s51,s50,s51e,sr50,schwalbe,star,habicht,eride,beta,ninja,r125,jet")).split(","):
		var c: Dictionary = g.stock_config(m); g.state.bikes = {m: c}; g.state.current = m; Z._netze.clear()
		var w := Control.new(); w.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(w); var r: Node3D = R.new(); r.auf(w, "studio"); r.moped(m, c)
		for i in 6000:
			await process_frame; OS.delay_msec(1); if r.visual and r._soll.is_empty(): break
		for i in 5: await process_frame
		var vor := _mb(); var slots := {}
		for p: Dictionary in g.catalog.parts: if m in p.get("fits", []) and p.slot in R.BV.SLOTS and Z.eintrag(m, p.slot, p.id).has("netz"): slots.get_or_add(p.slot, []).append(p.id)
		if a.has("slots"): for s: String in slots.keys(): if not s in str(a.slots).split(","): slots.erase(s)
		var frist := 8000 if DisplayServer.get_name() == "headless" else 60000          # mit Software-Bild dauert jedes Bild bis 1 s, je Bild kommen nur zwei Netze dazu
		var ein := []; var laden := []; var meist := 0
		for s: String in slots:
			var t := Time.get_ticks_msec(); r.vorladen(m, s)
			while (not Z._warten.is_empty() or not Z._holt.is_empty() or not Z._dehnt.is_empty() or not Z._dehn_auf.is_empty()) and Time.get_ticks_msec() - t < frist: await process_frame; OS.delay_msec(1)
			laden.append([Time.get_ticks_msec() - t, s]); meist = maxi(meist, Z._netze.size())
			for id: String in slots[s]:
				var c2 := c.duplicate(true); c2.parts[s] = id; var u := Time.get_ticks_usec(); var da: bool = r.bereit(m, s, id); r.moped(m, c2); var d := (Time.get_ticks_usec() - u) / 1000.0
				ok("%s %s:%s schon da" % [m, s, id], da); ein.append([d, id]); await process_frame
				r.moped(m, c); await process_frame
		var su := 0.0; for x: Array in ein: su += x[0]
		ein.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0]); laden.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0]); var nach := _mb()
		ok(m + " Klick im Mittel unter 8 ms", su / ein.size() < 8.0, "%.1f ms" % (su / ein.size())); ok(m + " kein Klick ueber 16 ms", ein[0][0] < 16.0, str(ein[0])); ok(m + " Vorrat begrenzt", Z._lose.size() <= Z.BEHALTEN and meist <= Z.BEHALTEN + 24, "%d Netze" % meist)
		var ueber := ein.filter(func(x: Array) -> bool: return x[0] > 8.0).size(); r.zu(); await process_frame; await process_frame
		print("%-9s %3d Teile, Klick Mittel %.1f ms, groesste %.1f (%s), ueber 8 ms: %d · Platz laden hoechstens %d ms (%s) · vorher %s, alles durchgeklickt %s, zu %s · Netze hoechstens %d, danach %d" % [m, ein.size(), su / ein.size(), ein[0][0], ein[0][1], ueber, laden[0][0], laden[0][1], vor, nach, _mb(), meist, Z._netze.size()])
		ok(m + " Vorrat danach weg", Z._lose.is_empty() and Z._holt.is_empty() and Z._netze.size() <= 24, str(Z._netze.size())); w.queue_free(); await process_frame
	print("%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
