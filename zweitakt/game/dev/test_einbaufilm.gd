extends SceneTree
## Pruefstand: Tuning einbauen laeuft in der Werkstatt durch den Film (ui/garage.gd _einbaufilm): mehrere Teile im Schnitt zusammen unter 45 s, gebucht wird erst am Ende,
## Esc bucht nichts, Ueberspringen bucht sofort alles. cd game && godot --headless --path . --script res://dev/test_einbaufilm.gd
var b: RefCounted; var gut := 0; var rot := 0
func _initialize() -> void: _run.call_deferred()
func ok(n: String, w: bool, z := "") -> void:
	if w: gut += 1
	else: rot += 1
	print("  %s %s  %s" % ["gut" if w else "ROT", n, z])
func ruhe(s: Control) -> void:
	var t := Time.get_ticks_msec(); await b.bilder(4); while not s.ruhig() and Time.get_ticks_msec() - t < 15000: await process_frame
func _los(s: Control, ids: Array) -> void: s._raum_zurueck(); await ruhe(s); s._anbauen(ids, ids[0])
func _teil(slot: String) -> String: return str(b.g.state.bikes.s51.parts.get(slot, ""))
func _run() -> void:
	b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); await b.warte(.5); await b.ui.show_menu(); await b.warte(.3); b.ui.start_game(); await b.warte(.5); var g: Node = b.g; var U: GDScript = load("res://scripts/ui/umbau.gd"); g.state.money = 5000
	g.state.bikes.s51 = g.stock_config("s51"); g.state.current = "s51"; g.state.owned.s51 = {}; for i: String in ["zyl_70", "kol_stock_45", "kpf_stock_45", "aus_sport", "ver_19"]: g.state.owned.s51[i] = true
	b.ui.oeffne("garage", {moped = "s51", seite = "Werkstatt"}); await b.warte(.6); var s: Control = b.ui.oberster(); await ruhe(s); var alt := g.state.bikes.s51.parts.duplicate() as Dictionary; var S: GDScript = load("res://scripts/ui/schraub_szene.gd"); S._schon.clear()
	# Esc: nichts passiert
	await _los(s, ["aus_sport"]); await b.warte(1.5); ok("Film laeuft", s._szene_da()); ok("noch nicht gebucht", _teil("auspuff") == alt.auspuff); s.zurueck(); await ruhe(s); ok("Esc: nichts gebucht", _teil("auspuff") == alt.auspuff and not s._szene_da(), _teil("auspuff"))
	s._zum_teil("aus_sport"); await ruhe(s); s._tu_es(); await b.warte(1.0); ok("Knopf startet den Film", s._szene_da()); s.zurueck(); await ruhe(s); ok("nach Esc geht der Knopf noch", s._haupt.is_valid() and s._tun_.visible); s._tu_es(); await b.warte(.5); ok("und startet den Film neu", s._szene_da()); s.zurueck(); await ruhe(s)
	s._melde("Gekauft. Jetzt einbauen?"); s._zum_teil("aus_sport"); await ruhe(s); s._tu_es(); await b.warte(.4); s._mt = 0.0; s.zurueck(); await ruhe(s); ok("alte Meldung bleibt nicht stehen", s._text.modulate.a < .05, "%.2f" % s._text.modulate.a)
	# Esc, waehrend die Tafeln gerade erst ausgeblendet werden: Danach sind sie wieder ganz da
	for bilder: int in [1, 2, 4, 7]:
		s._zum_teil("aus_sport"); await ruhe(s); var vor := {}; for c in s.get_children(): if c is CanvasItem and c.visible: vor[c] = c.modulate.a
		s._tu_es(); for i in 400: if s._szene_da() and not s._szene._blende.is_empty(): break
		else: await process_frame
		for i in bilder: await process_frame
		s.zurueck(); await b.bilder(3); var da := []; for c: CanvasItem in vor: if is_instance_valid(c) and c != s._text and (not c.visible or absf(c.modulate.a - vor[c]) > .01): da.append("%s %.2f" % [c.name, c.modulate.a])
		ok("Esc nach %d Bildern: Tafeln wieder ganz da" % bilder, da.is_empty() and vor.size() > 1, str(da)); await ruhe(s)
	# Zylinder mit Kolben und Kopf: Film und zwei Schnitte
	await _los(s, ["zyl_70"]); var teile := {}; var sek := 0.0; var gebucht := -1.0; var n := 0; var im_schnitt := ""
	while s._szene_da() and n < 9000:
		var z: Node3D = s._szene; teile[str(z.auf.slot)] = maxf(float(teile.get(str(z.auf.slot), 0.0)), z.zeit); z.set_process(false); z.takt(.05) if z.laeuft() else z._process(.05); sek += .05 if z.laeuft() else 0.0; n += 1; if _teil("zylinder") == "zyl_70" and gebucht < 0.0: gebucht = sek
		if z.laeuft() and str(z.auf.slot) != "zylinder": im_schnitt = str((z.auf.cfg.parts as Dictionary).get("zylinder", ""))
		if n % 4 == 0: await process_frame
	ok("Zylinder: gebucht am Ende", _teil("zylinder") == "zyl_70" and gebucht > sek - .11, "%s, nach %.1f s, je Teil %s" % [_teil("zylinder"), sek, teile]); ok("Kolben und Kopf kamen im Schnitt dazu", teile.size() >= 2, str(teile.keys())); ok("zusammen unter 45 s", sek > 20.0 and sek <= 45.0, "%.1f s" % sek)
	ok("im Schnitt danach sitzt der neue Zylinder", im_schnitt == "zyl_70", im_schnitt)
	await ruhe(s); ok("Tafeln sind wieder da, Kamera frei", s.raum.film == null and get_nodes_in_group("schraub_szene").is_empty() and s.get_children().any(func(c: Node) -> bool: return c is CanvasItem and c.visible))
	# Ueberspringen: alles sofort
	await _los(s, ["aus_sport"]); await b.warte(1.0); s._szene.ueberspringen(); await ruhe(s); ok("Ueberspringen bucht sofort", _teil("auspuff") == "aus_sport" and not s._szene_da(), _teil("auspuff"))
	g.state.owned.s51.spi_oval = true; s._zum_teil("spi_oval"); await ruhe(s); await b.warte(.6); s._tu_es(); await b.warte(.6); ok("Spiegel: Film laeuft", s._szene_da(), "%s %s" % [s.teil, s._tun_.titel]); if s._szene_da(): s._szene.ueberspringen(); s._tu_es(); await process_frame; await process_frame; s._tu_es(); await b.warte(.1); ok("einmal zu oft Enter nimmt das Teil nicht wieder ab", _teil("spiegel") == "spi_oval", _teil("spiegel"))
	# weniger Bewegung: ohne Film
	var St: GDScript = load("res://scripts/ui/stil.gd"); St.ruhig = true; await _los(s, ["ver_19"]); ok("Weniger Bewegung: gleich eingebaut", _teil("vergaser") == "ver_19" and not s._szene_da(), _teil("vergaser")); St.ruhig = false
	# Zurueck auf Original geht denselben Weg
	await _los(s, [str(alt.auspuff)]); await b.warte(1.0); ok("Serienteil zurueck: auch mit Film", s._szene_da() and _teil("auspuff") == "aus_sport"); b.ui.schliesse_alle(); await b.warte(.5); ok("Bildschirm zu mitten im Film: nicht gebucht", _teil("auspuff") == "aus_sport" and get_nodes_in_group("schraub_szene").is_empty())
	print("ERGEBNIS test_einbaufilm: %d gut, %d rot" % [gut, rot]); quit(1 if rot > 0 else 0)
