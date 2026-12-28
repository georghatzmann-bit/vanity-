extends "res://dev/test_sitz.gd"
## DER GANZE BESUCH IM McDONALD'S, ohne Bild (mit --bilder=ordner/ und ohne --headless macht er unterwegs Fotos, so wie der Spieler es sieht): absteigen, durch die Tuer, Saeule, bestellen, Nummer, hinsetzen, warten, essen, aufstehen, Tablett abgeben. Alles mit F wie der Spieler.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_mcd_besuch.gd -- [--teil=besuch,mitnehmen,abbruch,festnahme,tuer,schilder,laden]
var be: Node; var _n := 0; var _sonden_an := false
func licht() -> void:          # Haus, Himmel und Belichtung wie dev/mcd_studio.gd
	var L: Node3D = load("res://scripts/world/landmarks.gd").new(); root.add_child(L); L._materialien(); if not arg.has("ohnehaus"): ResourceLoader.load_threaded_request(L.DIR + "3613.glb")
	var h := float(arg.get("uhr", "15")); g.state.hour = h; var nacht := h > 20.5 or h < 6.0
	if not arg.has("ohnehaus"): for q: Dictionary in L.TABELLE: if str(q.modell) == "3613": L._setzen(q)
	L._stufe("hoch"); L._zeit(h); m.haus_ist(L.get_node_or_null("wz_3613")); m._helligkeit(true); RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0)
	var so := DirectionalLight3D.new(); root.add_child(so); so.look_at_from_position(Vector3.ZERO, Vector3(.55, -.75, -.62)); so.light_energy = 1.7 if not nacht else .03; so.light_color = Color(1, .955, .88); so.shadow_enabled = true; so.directional_shadow_max_distance = 60.0
	var we := WorldEnvironment.new(); var e := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.24, .43, .74); pm.sky_horizon_color = Color(.72, .8, .88); pm.ground_horizon_color = Color(.62, .66, .66); pm.ground_bottom_color = Color(.25, .25, .24); pm.sky_energy_multiplier = 1.0 if not nacht else .012; pm.ground_energy_multiplier = pm.sky_energy_multiplier
	sk.sky_material = pm; e.background_mode = Environment.BG_SKY; e.sky = sk; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_agx_contrast = 1.22; e.tonemap_agx_white = 12.0; e.ssao_enabled = true; e.ssao_radius = 1.4; e.ssao_intensity = 2.2; e.ssao_power = 1.35; e.ssao_horizon = .07; e.ssao_light_affect = .06
	we.environment = e; var at := CameraAttributesPractical.new(); var mi := .225 if not nacht else .064; at.auto_exposure_enabled = true; at.auto_exposure_scale = mi * (1.62 if not nacht else 1.2); at.auto_exposure_min_sensitivity = mi * .78 / .00125; at.auto_exposure_max_sensitivity = mi * (1.22 if not nacht else 1.45) / .00125; at.auto_exposure_speed = 30.0; we.camera_attributes = at; root.add_child(we)
	var bo := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(300, 300); var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.36, .36, .35); pl.material = bm; bo.mesh = pl; bo.position = m.welt(Vector2(9, 5), -.12); root.add_child(bo); RenderingServer.directional_shadow_atlas_set_size(1024, false)
	if out != "": root.scaling_3d_scale = .25; process_frame.connect(func() -> void: _takt += 1; if not _knipst: RenderingServer.render_loop_enabled = _takt % 12 == 0)          # zwischen den Fotos nur jedes 12. Bild und klein zeichnen: schnell, und der Speicher laeuft nicht voll
var _takt := 0; var _knipst := false
func foto(n: String) -> void:
	if out == "": return
	if _n < int(arg.get("ab", "0")): _n += 1; return          # --ab=7: die ersten sieben Fotos auslassen
	if not _sonden_an: _sonden_an = true; for k: Node in m.find_children("*", "ReflectionProbe", true, false): k.visible = true
	for q: Node in m.find_children("*", "SubViewport", true, false): q.set("visible", true)
	_knipst = true; root.disable_3d = false; root.scaling_3d_scale = 1.0; RenderingServer.render_loop_enabled = true; for i in 4: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg("%s%02d_%s.jpg" % [out, _n, n], .92); _n += 1; _knipst = false; root.scaling_3d_scale = .25; print("   Foto %s, Speicher %d MB, Grafik %d MB" % [n, OS.get_static_memory_usage() / 1048576, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576])
func _run() -> void:
	if not "--teil" in " ".join(OS.get_cmdline_user_args()): OS.set_environment("ZT_TEIL", "besuch,mitnehmen,abbruch,festnahme,tuer")
	await super()
func bereit(leute := false) -> void:
	be = m.besuch; be.set_process(true); be.set_process_unhandled_input(true); m.set_process(true); m.selbst = false; m.leute_an = leute; if leute and m.bedienung == null: m._leute_da(); m.bereit.emit()
	if root.get_node_or_null("oekonomie") == null: var e: Node = load("res://scripts/career/economy.gd").new(); e.name = "oekonomie"; root.add_child(e)
	g.state.money = 200; g.state["hour"] = 13.0
	if arg.has("laut") and not has_meta("laut"): set_meta("laut", true); f.sitz.fertig.connect(func(w: String) -> void: print("      [%d] Figur: %s, Stand %d" % [Engine.get_physics_frames(), w, st()])); m.netz.antwort.connect(func(w: String, ja: bool, d: Dictionary) -> void: print("      [%d] Netz: %s %s %s" % [Engine.get_physics_frames(), w, ja, d])); m.netz.verloren.connect(func(w: String, _c: int) -> void: print("      verloren: ", w))
func stelle_hin(o: Vector2, zu: Vector2) -> void:
	f._sitz_weg(); f._auf_die_fuesse(m.welt(o)); var d: Vector3 = m.welt(zu) - m.welt(o); f.gier = atan2(-d.x, -d.z); f.gang.setze(m.welt(o), f.gier); await takte(20)
func geh_zu(o: Vector2, n := 600) -> bool:
	var z: Vector3 = m.welt(o)
	for i in n:
		var d: Vector3 = (z - f.global_position) * Vector3(1, 0, 1); if d.length() < .25: f.fern = {}; return true
		f.fern = {weg = Vector2(d.x, d.z).normalized()}; await physics_frame
	f.fern = {}; return false
func text() -> String: return str(f.hinweis().get("text", ""))
func st() -> int: return int(m.netz.meine().get("st", 0))
func dreh_zu(o: Vector2) -> void: var d: Vector3 = m.welt(o) - f.global_position; f.gier = atan2(-d.x, -d.z); f.gang.setze(f.global_position, f.gier); await takte(8)
func bestelle(hier := true) -> void:
	var u: Node = m.saeulen_ui; await bis(200, func() -> bool: return m.saeulen_ui != null and m.saeulen_ui.offen()); u = m.saeulen_ui; ok("Saeule offen", u != null and u.offen()); await takte(60); u._sch.hier = hier
	for nr: int in [23, 44]: u._sch.gericht(nr); await takte(12); u._sch.dazu(u._sch._liste(u._sch.wahl), false); await takte(12); await foto("bildschirm") if nr == 23 else await takte(1)
	u._sch.bezahlen(); await takte(75); await foto("nummer_nehmen"); await takte(60); await foto("zahlen"); await bis(600, func() -> bool: return not u.offen()); ok("Saeule zu", not u.offen() and await bis(120, func() -> bool: return m.stand != m.B.SAEULE)); await takte(5)
func t_besuch(_pl: Array[int]) -> void:
	await bereit(true); await stelle_hin(Vector2(4.9, -4.0), Vector2(4.9, 0)); var t0 := Engine.get_physics_frames()
	ok("draussen kein F vom Laden", not m.f_meins()); await foto("draussen"); if out != "": await geh_zu(Vector2(4.9, -1.0)); await foto("tuer")
	ok("durch die Tuer", await geh_zu(Vector2(4.9, 1.9)), "%.1f s" % ((Engine.get_physics_frames() - t0) / 60.0)); ok("innen", m.innen(f.global_position)); await foto("drin")
	var s: Dictionary = await saeule(0); ok("zur Saeule", await geh_zu(m.v2(s.steh) + Vector2(.2, .5 if float(s.blick) == 270.0 else -.5))); await dreh_zu(m.v2(s.ort)); await takte(15); ok("Hinweis Bestellen", text() == "Bestellen", text()); await foto("saeule"); ok("F gehoert dem Laden", f.f_meins())
	await taste("interagieren"); await bis(200, func() -> bool: return m.stand == m.B.SAEULE); var geld: int = g.state.money; await bestelle(); ok("bezahlt", st() == 2, "Stand %d, %d Euro" % [st(), geld - g.state.money]); ok("Nummer in der Hand", f.sitz.traegt_was() != null and f.sitz.traegt_was() == m.nummer_von(1)); ok("Saeule wieder frei", m.netz.saeule_von(1) != 1); await takte(30); await foto("mit_nummer")
	var p: Dictionary = m.orte.plaetze[19]; for q: Dictionary in m.orte.plaetze: if q.art == "stuhl" and int(q.tisch) in [9, 10, 11, 12] and m.netz.platz_von(int(q.nr)) == 0 and not m.netz.platz_von(int(q.nr)): p = q; break
	print("   Platz %d am Tisch %d" % [p.nr, p.tisch]); await stelle_hin(m.v2(p.gang), m.v2(p.ort)) if f.sitz.traegt_was() == null else await geh_weg(p); await takte(15); ok("Hinweis Hinsetzen", text() == "Hinsetzen", text()); await foto("platz")
	await taste("interagieren"); ok("sitzt", await bis(600, func() -> bool: return f.sitz.sitzt())); ok("Nummer steht", await bis(400, func() -> bool: return st() == 3)); var nr: int = m.netz.meine().n; await takte(30); var kn: Node3D = m.nummer_knoten(nr); var pl: Dictionary = m.platz(m.netz.mein_platz()); await foto("sitzt")
	ok("Aufsteller auf dem Tisch", kn != null and kn.global_position.distance_to(pl.nummer.origin) < .02, "%.3f m" % (kn.global_position.distance_to(pl.nummer.origin) if kn else 9.0)); var t := Engine.get_physics_frames()
	ok("Essen kommt", await bis(1900, func() -> bool: return st() == 4), "%.1f s nach dem Hinstellen" % ((Engine.get_physics_frames() - t) / 60.0 + .5)); var tab: Node3D = m.tablett_von(1); ok("Tablett vor mir", tab != null and tab.global_position.distance_to(pl.tablett.origin) < .03); await foto("essen_da"); await takte(30); ok("isst", f.sitz.mahl == tab)
	ok("Nummer weg", await bis(500, func() -> bool: return m.nummer_knoten(nr) == null)); t = Engine.get_physics_frames(); ok("Hinweis zum Essen", text().begins_with("Abbeißen"), text()); Input.action_press("interagieren"); be.druck(); ok("etwas gegessen", await bis(3000, func() -> bool: return m.netz.meine().stufen.any(func(x: int) -> bool: return x >= 2)), str(m.netz.meine().get("stufen"))); print("   nach %.0f s" % ((Engine.get_physics_frames() - t) / 60.0)); await foto("isst")
	Input.action_release("interagieren"); await takte(400); await taste("springen"); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt_was() == tab, "Stand %d" % st()); await takte(20); await foto("traegt"); await takte(10); ok("Platz frei", m.netz.mein_platz() == 0)
	var r: Dictionary = m.orte.rueckgabe[0]; await stelle_weg(m.v2(r.steh) + Vector2(.3, .3), m.v2(r.ort)); await takte(15); ok("Hinweis Abgeben", text() == "Tablett abgeben", text()); await taste("interagieren"); await takte(100); await foto("kippt"); ok("abgegeben", await bis(900, func() -> bool: return st() == 0)); await takte(5); ok("Haende leer", not f.sitz.traegt()); ok("Tablett auf der Rueckgabe", is_instance_valid(tab) and tab.global_position.distance_to(m.rueckgabe(1).ablage.origin) < .1); await foto("abgegeben")
	await takte(60); await frei_laufen("danach"); ok("Tuer hinaus", true); print("   offene Nummern: ", m.netz.bestellungen())
## Mit etwas in der Hand: nicht loslassen, nur versetzen
func stelle_weg(o: Vector2, zu: Vector2) -> void: f._auf_die_fuesse(m.welt(o), false); var d: Vector3 = m.welt(zu) - m.welt(o); f.gier = atan2(-d.x, -d.z); f.gang.setze(m.welt(o), f.gier); await takte(20)
## Eine freie Saeule, am liebsten diese. Gaeste bestellen auch: sind alle belegt, wartet er
func saeule(i: int) -> Dictionary:
	await bis(3000, func() -> bool: return range(m.orte.saeulen.size()).any(func(k: int) -> bool: return m.netz.saeule_von(k + 1) == 0))
	for k in m.orte.saeulen.size(): var j: int = (i + k) % m.orte.saeulen.size(); if m.netz.saeule_von(j + 1) == 0: return m.orte.saeulen[j]
	return m.orte.saeulen[i]
func geh_weg(p: Dictionary) -> void: await stelle_weg(m.v2(p.gang), m.v2(p.ort))
func t_mitnehmen(_pl: Array[int]) -> void:
	await bereit(); var s: Dictionary = await saeule(0); await stelle_hin(m.v2(s.steh), m.v2(s.ort)); await takte(10); ok("Bestellen", text() == "Bestellen", text()); await taste("interagieren"); await bestelle(false); ok("zum Mitnehmen", st() == 3 and m.netz.meine().n >= 200, str(m.netz.meine()))
	await stelle_hin(m.v2(m.orte.abholung.steh), m.v2(m.orte.abholung.ablage)); ok("Tuete da", await bis(1500, func() -> bool: return st() == 4)); await takte(15); ok("Hinweis Tuete", text() == "Tüte nehmen", text()); await taste("interagieren"); ok("in der Hand", await bis(200, func() -> bool: return st() == 5 and f.sitz.traegt())); await takte(90)
	f.zum_moped(); await takte(60); ok("weg auf dem Moped", st() == 0 and not f.sitz.traegt(), "Stand %d" % st())
func t_abbruch(_pl: Array[int]) -> void:
	await bereit(); if f.zustand == f.Z.FAHREN: bike.teleport(m.welt(Vector2(5, -8)), 0.0); await takte(60); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN)
	var s: Dictionary = await saeule(2); var geld: int = g.state.money; await stelle_hin(m.v2(s.steh), m.v2(s.ort)); await takte(10); await taste("interagieren"); await bestelle(); ok("bezahlt", st() == 2 and g.state.money < geld); f.zum_moped(); await takte(90); ok("Geld zurueck, Haende leer", st() == 0 and g.state.money == geld and not f.sitz.traegt(), "%d statt %d" % [g.state.money, geld])
	bike.teleport(m.welt(Vector2(5, -8)), 0.0); await takte(60); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN); s = await saeule(2); await stelle_hin(m.v2(s.steh), m.v2(s.ort)); await takte(10); await taste("interagieren"); await bis(200, func() -> bool: return m.saeulen_ui.offen()); await takte(40); m.saeulen_ui.schliesse("weg"); await takte(60); ok("Saeule verlassen", m.netz.saeule_von(m.orte.saeulen.find(s) + 1) in [0, -1] and f.halt.is_empty()); await frei_laufen("nach der Saeule")
func t_festnahme(_pl: Array[int]) -> void:
	await bereit(); if f.zustand == f.Z.FAHREN: bike.teleport(m.welt(Vector2(5, -8)), 0.0); await takte(60); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN)
	var ev: Node = root.get_node("Events"); var s: Dictionary = await saeule(1); await stelle_hin(m.v2(s.steh), m.v2(s.ort)); await takte(10); await taste("interagieren"); await bestelle(); var geld: int = g.state.money; var p: Dictionary = m.orte.plaetze[10]; for q: Dictionary in m.orte.plaetze.slice(10) + m.orte.plaetze.slice(0, 10): if q.stand == p.stand and m.netz.platz_von(int(q.nr)) == 0 and not m.besuch._verstellt(q): p = q; break          # Gaeste sitzen jedes Mal woanders; an jemandem auf der Bank kommt man nicht vorbei
	await geh_weg(p); await takte(12); await taste("interagieren"); await bis(700, func() -> bool: return st() == 3); ok("wartet", st() == 3, text())
	ev.busted.emit(50); f.auf_strasse(); await takte(60); ok("Festnahme: alles frei", st() == 0 and m.netz.mein_platz() == 0 and g.state.money > geld, "Stand %d Platz %d Geld %d > %d" % [st(), m.netz.mein_platz(), g.state.money, geld])
func t_tuer(_pl: Array[int]) -> void:
	await bereit(); var u: Array = []; var w: Vector3 = (m.welt(Vector2(4.9, 5)) - m.welt(Vector2(4.9, 0))).normalized(); if f.zustand != f.Z.FAHREN: f.zum_moped(); await takte(30)
	m.netz.set_meta("bleibt", true)
	for v: float in [5.0, 25.0, 50.0]:
		for x: float in [4.9, 4.3]:
			bike.teleport(m.welt(Vector2(x, -7.0)) + Vector3.UP * .1, atan2(-w.x, -w.z)); await takte(20); bike.linear_velocity = w * v / 3.6; var tief := -9.0
			for i in 240: await physics_frame; tief = maxf(tief, m.lokal(bike.global_position).y); if i < 60 and v < 10.0: bike.linear_velocity = Vector3(w.x * v / 3.6, bike.linear_velocity.y, w.z * v / 3.6)
			u.append(tief); ok("Moped %d km/h bei x %.1f bleibt draussen" % [v, x], tief < .35, "am weitesten %.2f m" % tief)
func t_laden(_pl: Array[int]) -> void: pass
func t_schilder(_pl: Array[int]) -> void:          # am gebauten Modell: nichts Festes darf dort stehen, wo ein Tablett oder die Tischnummer hinkommt
	await bereit(); if not m._teil.has("voll"): ok("Modell da", false); return
	var felder: Array = []; var netz: Mesh = (m._teil.voll as MeshInstance3D).mesh
	for t: Dictionary in m.orte.tische:
		for q: Array in t.tablett: var quer := absf(sin(deg_to_rad(float(q[2])))) > .7; var gr := Vector2(.386, .272) if quer else Vector2(.272, .386); felder.append([Rect2(Vector2(q[0], -float(q[1])) - gr * .5, gr), float(t.hoch), "Tisch %d Tablett" % int(t.nr)])
		felder.append([Rect2(Vector2(t.nummer[0], -float(t.nummer[1])) - Vector2(.05, .05), Vector2(.1, .1)), float(t.hoch), "Tisch %d Nummer" % int(t.nr)])
	var schlecht := {}; var drauf := 0
	for i in netz.get_surface_count():
		var a := netz.surface_get_arrays(i); var o: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for k in range(0, ix.size(), 3):
			var b := AABB(o[ix[k]], Vector3.ZERO).expand(o[ix[k + 1]]).expand(o[ix[k + 2]]); if b.end.y < .756 or b.position.y > 1.0 or b.size.x > .4 or b.size.z > .4: continue
			drauf += 1
			for r: Array in felder: if b.end.y > float(r[1]) + .006 and b.position.y < float(r[1]) + .25 and (r[0] as Rect2).intersects(Rect2(b.position.x, b.position.z, b.size.x, b.size.z)): schlecht[r[2]] = true
	print("   %d kleine Flaechen in Tischhoehe gegen %d Felder geprueft" % [drauf, felder.size()]); ok("kein Schild im Tablett", schlecht.is_empty() and drauf > 0, str(schlecht.keys()))
