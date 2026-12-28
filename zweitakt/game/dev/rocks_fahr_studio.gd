extends SceneTree
## KLEINE BUEHNE: der Rocks mit Fahrer. Bildbogen vom Ein- und Aussteigen, Lenken, Handbremse. Kein Ort, nur Boden und Licht (rund 700 MB).
##   tools/run.sh 480x360 --script res://dev/rocks_fahr_studio.gd -- --ziel=/ordner --nur=ein,aus,lenken,sitz,innen,beifahrer [--sicht=links|vorn|innen] [--bilder=12] [--messen]
const Auto := preload("res://scripts/bike/vierrad.gd")
const Insasse := preload("res://scripts/bike/vierrad_insasse.gd")
const SICHT := {links = [Vector3(-3.3, 1.55, -2.2), Vector3(-.5, .75, .05), 46.0], vorn = [Vector3(-1.4, 1.5, -3.6), Vector3(-.35, .8, 0), 40.0], hinten = [Vector3(-3.0, 1.9, 2.6), Vector3(-.5, .75, 0), 44.0], rechts = [Vector3(3.3, 1.55, 2.4), Vector3(.5, .75, .05), 46.0], oben = [Vector3(-1.2, 3.8, -.8), Vector3(-.6, .6, 0), 46.0],
	fahrer = [Vector3(-1.75, 1.25, -.55), Vector3(-.22, .85, .10), 50.0], schulter = [Vector3(.36, 1.30, .62), Vector3(-.26, .86, -.12), 72.0], augen = [Vector3(-.24, 1.215, .46), Vector3(-.20, .98, -.8), 74.0], fuss = [Vector3(.25, .95, .10), Vector3(-.2, .42, -.45), 60.0], seite = [Vector3(-3.4, .95, .15), Vector3(-.2, .85, .15), 32.0]}
var a := {}; var b: RigidBody3D; var cam: Camera3D; var bilder: Array[Image] = []
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = "mittel"; g.state = g.new_state(); g.fluechtig = true; g.in_menu = false
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .64, .74); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.75, .80, .90); e.ambient_light_energy = .9; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; we.environment = e; root.add_child(we)
	var so := DirectionalLight3D.new(); so.rotation = Vector3(-.85, -2.5, 0); so.light_energy = 1.7; so.shadow_enabled = true; root.add_child(so)
	var f := StaticBody3D.new(); f.collision_layer = 1; var cs := CollisionShape3D.new(); cs.shape = WorldBoundaryShape3D.new(); f.add_child(cs); root.add_child(f); var m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); var sm := StandardMaterial3D.new(); sm.albedo_color = Color(.42, .41, .39); sm.roughness = .95; pm.material = sm; m.mesh = pm; root.add_child(m)
	b = Auto.new(); root.add_child(b); b.setup({bike = "rocks", parts = {}, colors = {}}); b.freeze = true; b.set_physics_process(false); b.set_process(false); b.global_transform = Transform3D(); cam = Camera3D.new(); cam.near = .03; root.add_child(cam); cam.make_current(); g.camera = cam
	for i in 4: await process_frame
	b.rider.set_process(false)
	for n: String in str(a.get("nur", "ein")).split(",", false): await _szene(n)
	quit()
func _blick(n: String) -> void: var s: Array = SICHT[n]; cam.fov = s[2]; cam.look_at_from_position(s[0], s[1])
func _bild() -> void: await process_frame; await RenderingServer.frame_post_draw; bilder.append(root.get_texture().get_image())
func _bogen(n: String, sp := 4) -> void:
	if bilder.is_empty(): return
	var w := bilder[0].get_width(); var h := bilder[0].get_height(); var z := ceili(bilder.size() / float(sp)); var o := Image.create(w * sp, h * z, false, bilder[0].get_format()); var i := 0
	for q in bilder: o.blit_rect(q, Rect2i(0, 0, w, h), Vector2i((i % sp) * w, (i / sp) * h)); i += 1
	o.save_jpg(str(a.get("ziel", "/tmp")) + "/" + n + ".jpg", .82); print("[Rocks] ", n, " ", bilder.size()); bilder.clear()
func _schritt(dt: float) -> void: b.visual.update_state(b.st, dt); b.rider.update_state(b.st, dt)
func _szene(n: String) -> void:
	var r: Node3D = b.rider; var zahl := int(a.get("bilder", "12")); var si := str(a.get("sicht", "")); var st: RefCounted = b.st; st.speed = 0.0; st.lenkrad = 0.0; st.engine_on = true; st.contact_f = true; st.contact_r = true
	for i in 30: _schritt(.033)
	match n:
		"ein", "aus":
			_blick(si if si != "" else "links"); var d := 2.7 if n == "ein" else 2.6; if n == "ein": r.auf_ab.vergiss(); r.aufsteigen(d)
			else: r.absteigen(d)
			var je := d / (zahl - 1); await _bild()
			for i in zahl - 1:
				for k in 10: _schritt(je / 10.0)
				await _bild()
			_bogen(n + "_" + (si if si != "" else "links")); if n == "aus": r.transform = Transform3D.IDENTITY; r._stehend = false; r._versetzt = false; b.visual.tuer("l", 0.0, true)
		"lenken":
			_blick(si if si != "" else "schulter")
			for i in zahl:
				for k in 6: st.lenkrad += 5.0 / (zahl * 6) * 1.6 if i < zahl * .7 else -8.0 / (zahl * 6) * 2.4; st.steer = st.lenkrad / 14.0; st.lenk_l = st.steer; st.lenk_r = st.steer; _schritt(.02)
				await _bild()
			_bogen(n)
		"sitz":
			for v: String in ["fahrer", "seite", "vorn", "augen", "fuss", "schulter"]: _blick(v); await _bild()
			_bogen(n, 3)
		"hand":
			for v: Array in [["handbremse", 1.0], ["brake_f", 1.0], ["throttle", 1.0], ["horn", true]]:
				st.set(v[0], v[1]); for i in 20: _schritt(.03)
				_blick("schulter"); await _bild(); _blick("fuss"); await _bild(); st.set(v[0], false if v[0] == "horn" else 0.0)
				for i in 20: _schritt(.03)
			_bogen(n, 4)
		"beifahrer":
			var x := Insasse.new(); x.platz = "beifahrer"; b.add_child(x); x.setup("fahrer", b.visual); x.set_process(false); for i in 20: x.update_state(st, .03)
			for v: String in ["rechts", "vorn"]: _blick(v); await _bild()
			_blick("rechts"); x.absteigen(2.6); for i in 6:
				for k in 13: _schritt(2.6 / 78.0); x.update_state(st, 2.6 / 78.0)
				await _bild()
			_bogen(n, 4); x.queue_free()
