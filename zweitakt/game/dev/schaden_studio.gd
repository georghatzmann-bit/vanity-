extends SceneTree
## SCHADEN-BUEHNE: Moped mit Fahrer auf einer Platte, ohne das ganze Spiel. Zeigt, was der Spieler von Schaeden sieht.
##   cd game && XDG_DATA_HOME=$(mktemp -d) ZT_TIMEOUT=280 ../tools/run.sh 640x480 --fixed-fps 60 --script res://dev/schaden_studio.gd -- --was=krumm,schrauben,heiss --bike=s51 --out=/tmp/x_%.png
##   ohne Bild (--headless, ohne --out): druckt nur den Ablauf
var a := {}; var g: Node; var w: Node3D; var b: RigidBody3D; var f: Node3D; var v: Node; var kam: Camera3D; var bild := false; var bilder: Array[Image] = []
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	bild = a.has("out"); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.assist = .6; g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); if root.has_node("Geo"): root.get_node("Geo").free()
	root.get_node("Events").toast.connect(func(t, x, k): print("      Meldung (%s): %s / %s" % [k, t, x]))
	w = Node3D.new(); root.add_child(w); var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(2000, 2, 2000); c.shape = x; s.add_child(c); s.position.y = -1; s.set_meta("surface", "asphalt"); w.add_child(s)
	if bild: _licht()
	for bk: String in str(a.get("bike", "s51")).split(","):
		g.state.bikes[bk] = g.stock_config(bk); g.state.current = bk
		b = (load("res://scripts/bike/bike.gd") as GDScript).new(); w.add_child(b); g.player = b; b.setup(g.config()); f = (load("res://scripts/bike/zufuss.gd") as GDScript).new(); w.add_child(f); f.verbinde(b); v = b.verschleiss; v._f.zeit = 9999.0; await _warte(1.0)
		for n: String in str(a.get("was", "krumm,schrauben,heiss")).split(","): bilder.clear(); print("== ", bk, " ", n); await call("z_" + n); _bogen(bk + "_" + n)
		f.queue_free(); b.queue_free(); await _warte(.2)
	quit(0)
func _licht() -> void:
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(.60, .68, .76); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, .95); env.ambient_light_energy = .7; env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, -.7, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 20.0; w.add_child(so); kam = Camera3D.new(); kam.fov = 32.0; w.add_child(kam); kam.make_current()
	var m := MeshInstance3D.new(); var p := PlaneMesh.new(); p.size = Vector2(2000, 2000); m.mesh = p; var st := StandardMaterial3D.new(); st.albedo_color = Color(.30, .30, .32); st.roughness = .92; m.material_override = st; w.add_child(m)
	RenderingServer.render_loop_enabled = false
func _warte(s: float) -> void: for i in int(s * 60.0): await physics_frame
## Blick auf einen Punkt am Moped (x links, z hinten), von = Richtung und Abstand
func _klick(ziel: Vector3, von: Vector3) -> void:
	if not bild: return
	kam.global_position = b.global_transform * (ziel + von); kam.look_at(b.global_transform * ziel); await process_frame; kam.make_current(); RenderingServer.render_loop_enabled = true; await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bilder.append(im)
func _bogen(n: String) -> void:
	if bilder.is_empty(): return
	var iw := bilder[0].get_width(); var ih := bilder[0].get_height(); var sp := mini(3, bilder.size()); var o := Image.create(iw * sp, ih * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
	for i in bilder.size(): o.blit_rect(bilder[i], Rect2i(0, 0, iw, ih), Vector2i(i % sp * iw, i / sp * ih))
	o.save_png(str(a.out).replace("%", n))

func z_krumm() -> void:
	for x: Array in [[0.0, 0.0, 0.0], [.9, .8, .9]]:
		v._f.spur.lenker = x[0]; v._f.spur.hebel = x[1]; v._f.spur.raste = x[2]; v._f.spur.krumm = 1.0; v._krumm_zeigen(1.0); await _warte(.3)
		await _klick(Vector3(0, .75, -.3), Vector3(0, .5, -3.2)); await _klick(Vector3(0, .75, -.3), Vector3(.9, 1.3, 2.2)); await _klick(Vector3(0, .35, .1), Vector3(-2.4, .5, -.9))
	v.aufgehoben()
func z_schrauben() -> void:
	v.bestrafe(str(a.get("panne", "kette_ab"))); await _warte(.5); print("      liegt ", v.liegen(), "  Angebot ", v.aktion()); Input.action_press("interagieren"); var t := 0.0; var naechst := 0.0; var war := -1.0
	while t < 40.0 and v.liegen():
		await _warte(.1); t += .1
		if t >= naechst: naechst += 1.0 if t < 4.0 else 4.0; print("      %4.1f s  %3d %%  Fahrer %s  zu Fuss %s  Hocke %.2f  Eingabe %s" % [t, roundi(v.fortschritt * 100.0), f.Z.keys()[f.zustand], b.get("abgestiegen"), f.gang.hocke, b.input_enabled]); await _klick(Vector3(0, .6, .1), Vector3(-3.4, .9, 1.7))
	Input.action_release("interagieren"); print("      fertig nach %.1f s, liegt noch: %s" % [t, v.liegen()]); await _warte(2.5); await _klick(Vector3(0, .8, .1), Vector3(-3.4, .9, 1.7)); print("      Fahrer %s, zu Fuss %s, faehrt %s" % [f.Z.keys()[f.zustand], b.get("abgestiegen"), v.fahrbereit()]); v.reparieren(v.defekte()[0].slot if not v.defekte().is_empty() else "kette", "selbst")
class Welt extends Node3D:
	var sys := {}
## Normal, heiss, geklemmt. Der Rauch braucht das Effekt-System und durchgehend gezeichnete Bilder
func z_heiss() -> void:
	var welt := Welt.new(); w.add_child(welt); var fx: Node3D = load("res://scripts/fx/fx.gd").new(); welt.add_child(fx); welt.sys.fx = fx; fx.build(welt); g.world = welt; kam_auf(Vector3(0, .6, 0), Vector3(-2.6, .5, .6))
	for h: float in [.6, .97]: b.waerme.anteil = h; b.drive = {gas = .3, kupplung = 1.0}; await _dampf(h); await _klick(Vector3(0, .6, 0), Vector3(-2.6, .5, .6))
	b.drive = {gas = 0.0}; b.klemmen(20.0); await _dampf(-1.0); await _klick(Vector3(0, .6, 0), Vector3(-2.6, .5, .6)); print("      Motor an: ", b.motor.running, "  Schwaden je s in bike_fx: ", 14.0 if b.klemmer > .2 else 0.0); b.klemmer = 0.0; b.waerme.kalt(); g.world = null; welt.queue_free()
func kam_auf(ziel: Vector3, von: Vector3) -> void: if kam: kam.global_position = b.global_transform * (ziel + von); kam.look_at(b.global_transform * ziel); kam.make_current()
func _dampf(h: float) -> void:
	await _warte(.5); if bild: RenderingServer.render_loop_enabled = true
	for i in 100:                                          # mit --fixed-fps 15 sind das 25 gezeichnete Bilder
		await physics_frame
		if h > 0.0: b.waerme.anteil = h
	RenderingServer.render_loop_enabled = not bild
