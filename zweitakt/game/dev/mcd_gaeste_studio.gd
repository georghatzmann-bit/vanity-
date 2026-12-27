extends SceneTree
## Ein Gast im Restaurant (Kisten statt Moebel) als Bildstreifen: tools/run.sh 380x380 --script res://dev/mcd_gaeste_studio.gd -- --platz=16 --art=jeans --szene=kommen --ab=zieh --von=0 --bis=4 --n=8 --aus=/tmp/g [--cam=seite|andere|vorn|hinten|oben --weit=2.4 --hoehe=.8 --echt=1]
## szene kommen: mit Tablett zum Tisch bis er sitzt · gehen: aufstehen, Tablett wegbringen · sitzen. Zeiten zaehlen ab dem Beginn des Schrittes --ab
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var m: Node = load("res://scripts/shop/mcd.gd").new(); m.selbst = false; root.add_child(m); var echt: bool = a.get("echt", "0") == "1"
	if echt: m.lade_jetzt()
	else: m.raum = Node3D.new(); m.raum.transform = m.form; m.add_child(m.raum); m._kisten(); m._stuhl_bau(-1); m._wege_bau(); m._ende()
	m.set_process(false); var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.7, .68, .64); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(.95, .96, 1.0); u.ambient_light_energy = .62; u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; m.add_child(e)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-58, 65, 0); so.light_energy = .9; so.light_color = Color(1, .95, .87); m.add_child(so)
	for c in m.raum.get_children(): if c is MeshInstance3D and c.position.y > 1.9: c.visible = false
	var ga: Node3D = m.gaeste; ga.set_process(false); ga._voll = true; m.netz.set_process(false); if m.bedienung: m.bedienung.set_process(false)
	var cam := Camera3D.new(); m.add_child(cam); cam.fov = 38; cam.make_current(); cam.global_position = m.welt(Vector2(9, 5), 2.5)
	var g: RefCounted = ga._neu(str(a.get("art", "jeans"))); var pl := int(a.get("platz", 16)); var s: Dictionary = ga._sitze[pl]; m.netz.gast_platz(pl, true); g.platz = pl; g.vorrat = {burger = 5, pommes = 6, becher = 5}; g.bis = 999.0; var sz := str(a.get("szene", "kommen")); ga._da = true
	print("Platz ", s)
	if sz == "kommen": g.o = s.hol - s.hol_r * .1 + Vector2(s.hol_r.y, -s.hol_r.x) * .6; g.r = s.hol_r; g.tab_an = true; ga._figur(g); g.tab = ga._tablett(g); ga._an_hand(g); g.plan = ga._setz_plan(g)
	else: g.o = s.w; g.r = s.r; g.fest = true; g.plan = [["sitz", pl]]; ga._figur(g)
	var dt := 1.0 / 60; ga._t = 99.0; ga._schritt(g, dt); if sz == "gehen": ga._geht(g)
	var ab := str(a.get("ab", "zieh")); var k := 0
	while (g.jetzt.is_empty() or g.jetzt[0] != ab) and k < 4000: ga._schritt(g, dt); k += 1
	var t := 0.0; var n := int(a.get("n", 8)); var von := float(a.get("von", 0)); var bis := float(a.get("bis", 4)); var weit := float(a.get("weit", 2.4))
	for i in n:
		while t < lerpf(von, bis, float(i) / maxi(n - 1, 1)): t += dt; ga._schritt(g, dt); ga._blicke(dt)
		var r: Vector2 = s.r; var q := Vector2(r.y, -r.x); var mi: Vector2 = s.o + r * .15 if a.get("folgt", "0") == "0" else g.o; var h := float(a.get("hoehe", .8))
		var o: Vector2 = {seite = q * weit, andere = -q * weit, vorn = r * weit + q * .8, hinten = -r * weit + q * .9, oben = -r * .3}[a.get("cam", "seite")]; cam.global_position = m.welt(mi + o, h + (weit if a.get("cam", "") == "oben" else float(a.get("hoch", .5)))); cam.look_at(m.welt(mi, h))
		for j in (4 if i == 0 else 2): await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%02d.png" % [a.get("aus", "/tmp/g"), i]); print("%d %.2f s %s ph %d %s %s" % [i, t, g.jetzt, g.ph, g.clip, g.o])
	quit()
