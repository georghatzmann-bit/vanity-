extends SceneTree
## Bilder der Missionen im Spiel (Tore, Gegner, Einblendungen, Mitspieler). Aufruf:
## tools/run.sh 1280x720 --script res://dev/missionen_studio.gd -- --sys=sky,ground,buildings --out=/pfad/ [--nur=start,rennen,tor,kerze,ergebnis,nacht,netz,weg,karte,handy] [--ohne3d] [--skala=0.5] [--stufe=niedrig] [--sparsam]
const Strecke := preload("res://scripts/jobs/strecke.gd")
var g: Node; var ev: Node; var geo: Node; var m: Node; var p: Node3D; var cam: Camera3D; var a := {}; var aus := "/tmp/"; var b: RefCounted
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	aus = a.get("out", "/tmp/"); g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); var alt := {}
	for f: String in [g.SAVE, g.SETTINGS]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	g.state = g.new_state(); sparsam = a.has("sparsam"); RenderingServer.render_loop_enabled = not sparsam; g.settings = g.default_settings(); g.settings.preset = a.get("stufe", "hoch"); g.state.money = 1240; g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); cam = Camera3D.new(); cam.far = 6000; cam.near = .05; cam.fov = 68; root.add_child(cam); cam.make_current(); g.camera = cam
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(a.get("sys", "sky,ground")).split(","))); g.world = w
	p = load("res://scripts/bike/bike.gd").new(); root.add_child(p); p.set_remote(true); p.setup(g.config()); p.collision_layer = 0; g.player = p; p.st.engine_on = true; p.st.headlight = true
	for f: String in ["res://scripts/career/economy.gd", "res://scripts/ui/ui.gd"]: var n: Node = load(f).new(); root.add_child(n)
	m = load("res://scripts/missions/missions.gd").new(); root.add_child(m); await m.build(w); m.set_physics_process(false); m.fach("geschichte").kap = 8; g.in_menu = false
	var ui := get_first_node_in_group("ui"); if ui.has_method("start_game"): ui.start_game()
	if a.has("ohne3d"): root.disable_3d = true                                                         # nur Oberflaeche: viel schneller
	root.scaling_3d_scale = float(a.get("skala", "1")); setze(Vector2(15, 975), Vector2(0, -1), 0.0); await takt(3)
	for n: String in str(a.get("nur", "start,rennen,tor,ziel,kerze,ergebnis,nacht")).split(","): var t := Time.get_ticks_msec(); await call("b_" + n); print("%s %d ms" % [n, Time.get_ticks_msec() - t])
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	quit()
func setze(q: Vector2, d: Vector2, v: float) -> void:
	var y := Strecke.hoehe(q); p.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(q.x, y, q.y)); p.st.transform = p.global_transform; p.st.speed = v; p.st.velocity = Vector3(d.x, 0, d.y) * v; p.st.contact_f = true; p.st.contact_r = true; p.st.gear = 0 if v < 1.0 else 3; p.st.rpm = 1500 if v < 1.0 else 6200; p.st.susp_f = .035; p.st.susp_r = .045; p.apply_remote(p.st); p.global_transform = p.st.transform
func takt(n: int, dt := 1.0 / 30.0) -> void:
	for i in n: m._physics_process(dt); if i % 3 == 0: await process_frame
func kam(zurueck: float, hoch: float, seite := 0.0, vor := 6.0) -> void:
	var o := p.global_position; var f := -p.global_basis.z; var r := p.global_basis.x; cam.look_at_from_position(o - f * zurueck + r * seite + Vector3.UP * hoch, o + f * vor + Vector3.UP * 1.0)
var sparsam := false                                                                              ## --sparsam: nur die letzten Bilder vor jedem Foto zeichnen
func foto(n: String, bilder := 8) -> void:
	p.st.velocity = Vector3.ZERO; p.apply_remote(p.st); p.global_transform = p.st.transform                            # langsame Bilder: Ferngesteuerte rollen sonst Meter weit weg
	if m.lauf: for q: Node3D in m.lauf.gegner: q.st.velocity = Vector3.ZERO; q.n.apply_remote(q.st); q.n.global_transform = q.st.transform
	for i in bilder: await process_frame
	if sparsam: RenderingServer.render_loop_enabled = true; await process_frame; await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(aus + n + ".png"); RenderingServer.render_loop_enabled = not sparsam
func stunde(h: float) -> void: g.state.hour = h; ev.time_changed.emit(h)
func frei() -> void: for id: String in m.Katalog.ids(): m.fach("liste")[id] = {mal = 1, medaille = 1, best = 9999.0}
func fahre(pts: PackedVector2Array, von: int, bis: int, v: float) -> void:
	for j in range(von, bis): var i := posmod(j, pts.size() - 1); var d := (pts[i + 1] - pts[i]).normalized(); setze(pts[i], d, v); m._physics_process(2.0 / v); if j % 4 == 0: await process_frame
func los(id: String) -> Dictionary:                                                                  ## Mission starten und das Moped (hier ferngesteuert) an den Start stellen
	frei(); m._pause = 0.0; setze(m.Katalog.hol(id).start, Vector2(0, -1), 0.0); m.start(id); m.anzeige.set_process(false); m.anzeige.visible = true; var s: Dictionary = m.lauf._s; var q: Array = m.Kurse.aufstellung(s, 0); setze(q[0], q[1], 0.0); m.lauf._alt = q[0]; return s
func fest(z := 9.0, titel := 9.0, zw := 9.0) -> void: var b_: Control = m.anzeige._b; b_.zahl_t = z; b_.titel_t = titel; b_.zw_t = zw; b_.erg_t = 99.0; b_.queue_redraw()
func voll() -> void: for x: Node in m.lauf._tore: x._k = x.kraft
func b_start() -> void:
	stunde(10.5); los("z_altstadt"); while m.lauf.t < -1.75: await takt(1)
	voll(); kam(4.6, 2.0, .7); fest(.4); await foto("start", 5); m.abort()
func b_rennen() -> void:
	stunde(17.0); var s := los("r_altstadt"); while m.lauf.t < -.4: await takt(1)
	voll(); fest(9.0, 1.2); kam(-4.6, 1.3, -1.6, -1.5); await foto("rennen_start", 6)
	while m.lauf.t < 0.0: await takt(1)
	await fahre(s.pts, 7, 20, 5.0); await takt(1); voll(); fest(); kam(7.0, 2.3, .5, 9.0); await foto("rennen", 5); m.abort()
func b_tor() -> void:
	stunde(15.0); var s := los("z_wanne"); while m.lauf.t < 0.0: await takt(2)
	var i: int = s.tore[0].i; await fahre(s.pts, 7, i - 6, 12.0); voll(); fest(); kam(4.4, 1.7, .4, 9.0); await foto("tor", 5); m.abort()
func b_ziel() -> void:
	stunde(15.0); var s := los("z_altstadt"); while m.lauf.t < 0.0: await takt(2)
	m.lauf.tor_i = s.tore.size() - 1; for x: Node in m.lauf._tore: x.queue_free()
	m.lauf._tore.clear(); m.lauf._tor_bauen(); var i: int = s.tore[-1].i; m.lauf._i = i - 12; await fahre(s.pts, i - 12, i - 6, 8.0); voll(); m.anzeige.zwischen(83.4, -.42, ""); fest(9.0, 9.0, .6); kam(4.4, 1.7, .4, 9.0); await foto("tor_ziel", 6); m.abort()
func b_kerze() -> void:
	stunde(12.0); var o: Vector2 = m.kerzen.orte[3]; setze(o + Vector2(3.2, 2.2), Vector2(-.8, -.55).normalized(), 0.0); await takt(26); kam(2.6, 1.5, .8, 3.0); await foto("kerze", 6)
func b_ergebnis() -> void:
	stunde(16.0); frei(); m.anzeige.set_process(false); var s: Dictionary = m.Kurse.strecke("panorama"); setze(s.pts[20], s.dir, 9.0); await takt(6); m.anzeige.ergebnis({ok = true, titel = "Panorama-Runde", text = "Gold: 1:16,67", medaille = 3, geld = 150, rekord = true, best = 76.67, neu = "Heimsheim komplett"}); m.anzeige._b.erg_t = 1.2; m.anzeige._b.queue_redraw(); kam(4.4, 1.7, .4, 9.0); await foto("ergebnis", 12)
func b_nacht() -> void:
	stunde(22.6); var s := los("r_nacht"); while m.lauf.t < .3: await takt(1)
	await fahre(s.pts, 7, 30, 9.0); voll(); fest(); kam(4.6, 1.9, .5, 9.0); await foto("nacht", 6); m.abort()
func b_netz() -> void:                                                                             ## zwei Mitspieler ueber echte Pakete (packen, pruefen, entpacken), Chat und Spielertafel
	var Paket: GDScript = load("res://scripts/net/paket.gd"); var n: Node = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.lan_an = false; root.add_child(n); stunde(17.6); g.settings.name = "Ben"; n.host(24777); var s: Dictionary = m.Kurse.strecke("panorama"); var k := 22; setze(s.pts[k], (s.pts[k + 1] - s.pts[k]).normalized(), 0.0)
	var c2: Dictionary = g.stock_config("schwalbe"); var c3: Dictionary = g.stock_config("sr50"); n._dazu({nr = 2, name = "Kolbenkarl", cfg = c2}, true); n._dazu({nr = 3, name = "Toni", cfg = c3}, true); n.chat_neu.emit(2, "Wer ist zuerst am Schloss?"); n.chat_neu.emit(3, "Ich. Wie immer."); kam(4.2, 1.9, .5, 9.0)
	for i in 14:
		for j in 2:
			var a: Vector2 = s.pts[k + 3 + j]; var d: Vector2 = (s.pts[k + 4 + j] - a).normalized(); var r := Vector2(-d.y, d.x); a += r * (1.3 if j == 0 else -1.5); var x: RefCounted = load("res://scripts/bike/bike_state.gd").new(); var w := 0.0 if j == 0 else .62; var b := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Basis(Vector3.RIGHT, w); var hin := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Vector3(0, 0, .6)
			x.transform = Transform3D(b, Vector3(a.x, Strecke.hoehe(a), a.y) + hin - b * Vector3(0, 0, .6)); x.pitch = w; x.wheelie = w > 0.0; x.engine_on = true; x.headlight = true; x.contact_r = true; x.contact_f = w == 0.0; x.rpm = 6000; x.gear = 3; x.throttle = .8; n.players[j + 2].knoten.paket(Paket.entpacke(Paket.packe(x, {rauch = .8 if j == 0 else 0.0, schild_weg = j == 1}, Time.get_ticks_msec())))
		await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(aus + "netz.png"); n.anzeige.tafel = true; n.anzeige._an = 1.0
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(aus + "netz_tafel.png"); n.leave(); n.queue_free()
# ------------------------------------------------------------------ Ziel, Karte, Handy
func _auftrag(art := "pizza", ruf := 700) -> Node:
	var j := get_first_node_in_group("jobs"); if j == null: j = load("res://scripts/jobs/jobs.gd").new(); root.add_child(j); j.z().ruf = ruf; j.build(g.world); j.set_physics_process(false); j._pruefe_stand()
	if j.current.is_empty(): for s in 12: var o: Dictionary = j.angebot(art, 10 + s, "A1"); if not o.is_empty(): j.start_auftrag(o); break
	return j
func _fahr_zum_ziel(j: Node, uebrig: float, v := 9.0) -> void:                                      ## der Linie nach, bis noch so viele Meter fehlen
	var pts: PackedVector2Array = Strecke.gleich(Strecke.route(Vector2(p.global_position.x, p.global_position.z), j.current.ziel).pts, 2.0); var n := maxi(4, pts.size() - int(uebrig / 2.0))
	for i in range(maxi(0, n - 14), n): setze(pts[i], (pts[i + 1] - pts[i]).normalized(), v); j.takt(.2)
	for i in 2: await process_frame
func b_weg() -> void:
	stunde(16.5); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); var j := _auftrag(); await _fahr_zum_ziel(j, 210.0); kam(4.8, 2.1, .4, 9.0); await foto("weg_weit", 5); await _fahr_zum_ziel(j, 46.0, 7.0); kam(4.8, 2.1, .4, 9.0); await foto("weg_nah", 5); j.cancel()
func b_weg2() -> void:
	stunde(22.4); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); var j := _auftrag(); await _fahr_zum_ziel(j, 150.0); kam(4.8, 2.1, .4, 9.0); await foto("weg_nacht", 5); j.cancel(); stunde(16.5); frei(); m._pause = 0.0; m.start("z_wanne"); for i in 12: m._physics_process(1.0 / 30.0)
	kam(4.8, 2.1, .4, 9.0); await foto("weg_mission", 6); m.abort()
func b_karte() -> void:
	stunde(15.0); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); var j := _auftrag(); j.takt(.2); var u := get_first_node_in_group("ui"); for i in 30: await process_frame
	u.open_map(); await create_timer(5.0, true, false, true).timeout; await foto("karte_weg", 6); var k: Control = u.schirm() if u.has_method("schirm") else root.find_child("*arte*", true, false); if k == null: k = root.find_children("*", "", true, false).filter(func(x: Node) -> bool: return x.has_method("_ziel_an"))[0]
	k._waehle(k._bei(Vector2(-102, 846)), false); k._ziel_an(k._wahl); k._tafel(); k._zz = .62; k._mitte = Vector2(60, 900); await create_timer(2.5, true, false, true).timeout; await foto("karte_ziel", 6); u.schliesse_alle(); j.cancel(); u.hud.setze_ziel(Vector2.INF)
func b_handy() -> void:
	stunde(15.0); setze(Vector2(200, 1000), Vector2(0, -1), 0.0); var j := _auftrag(); j.cancel(); j.takt(.2); var u := get_first_node_in_group("ui"); u.open_phone(); await create_timer(1.6, true, false, true).timeout; await foto("handy_start", 6); u.schliesse_alle(); await create_timer(.6, true, false, true).timeout
	u.open_phone("jobs"); await create_timer(1.6, true, false, true).timeout; var k: Control = root.find_children("*", "", true, false).filter(func(x: Node) -> bool: return x.has_method("_nimm"))[0]; var o: Dictionary = j.board().filter(func(q: Dictionary) -> bool: return q.dabei)[0]; k._nimm("annehmen", o.id, o.titel); await create_timer(1.4, true, false, true).timeout; await foto("handy_angenommen", 6)
	k._fertig = ""; k._zeige("missionen"); await create_timer(1.0, true, false, true).timeout; await foto("handy_missionen", 6); k._zeige("crew"); await create_timer(1.0, true, false, true).timeout; await foto("handy_crew", 6); u.schliesse_alle(); await create_timer(.6, true, false, true).timeout; u.pause(); await create_timer(1.2, true, false, true).timeout; await foto("pause", 6); u.schliesse_alle(); j.cancel()
