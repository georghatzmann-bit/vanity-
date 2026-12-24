extends SceneTree
## Figuren ansehen: tools/run.sh 960x540 --script res://dev/figuren_studio.gd -- <modi,mit,komma> <zielordner/>
## Modi: stehen gesicht kopf nah sitz verfolger wheelie tricks emote sturz farben   |  SOLO=1: ohne Leonie, TRICK=<name>: nur dieser Trick, NUR=leonie|fahrer, MOPED=<id>, HAAR=1: Haare aus $ZT_FIG/haar_<wer>.glb statt aus der Figur (figuren.py haarprobe)
const Zustand := preload("res://scripts/bike/bike_state.gd")
var cam: Camera3D; var out := ""
func _initialize() -> void: _run.call_deferred()
func bild(n: String, von: Vector3, nach: Vector3, fov := 32.0, k := 3) -> void:
	cam.fov = fov; cam.look_at_from_position(von, nach)
	for i in k: var tt := Time.get_ticks_msec(); await process_frame; if tt > 0 and OS.has_environment("ZEIT"): print("  bild ", i, " ", Time.get_ticks_msec() - tt, " ms")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out + n + ".png"); print(n, "  Dreiecke ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " Aufrufe ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
func studio() -> void:
	var e := WorldEnvironment.new(); var en := Environment.new(); var sk := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.22, .38, .66); pm.sky_horizon_color = Color(.68, .74, .80); pm.ground_horizon_color = Color(.55, .55, .53); pm.ground_bottom_color = Color(.22, .21, .20); pm.sun_angle_max = 20; sk.sky_material = pm; en.background_mode = Environment.BG_SKY; en.sky = sk; en.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; en.ambient_light_energy = .9; en.tonemap_mode = Environment.TONE_MAPPER_AGX; en.tonemap_exposure = 1.15; en.ssao_enabled = true; en.ssao_radius = .35; en.ssao_intensity = 1.6; e.environment = en; root.add_child(e)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-36, 38, 0); s.light_energy = 2.4; s.light_color = Color(1, .94, .85); s.shadow_enabled = true; s.directional_shadow_max_distance = 14; s.light_angular_distance = .5; root.add_child(s)
	var b := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(60, 60); b.mesh = pl; var m := StandardMaterial3D.new(); m.albedo_color = Color(.22, .22, .215); m.roughness = .9; b.material_override = m; root.add_child(b)
	var st := StaticBody3D.new(); st.collision_layer = 1; var c := CollisionShape3D.new(); c.shape = WorldBoundaryShape3D.new(); st.add_child(c); root.add_child(st)
	cam = Camera3D.new(); cam.near = .03; root.add_child(cam); cam.make_current(); root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if OS.get_environment("MSAA") == "" else 0; if OS.has_environment("MSAA"): root.msaa_3d = Viewport.MSAA_4X
const ARBEIT := "/tmp/claude-0/s/774785565310/scratchpad/figuren/"
class Halter extends Node3D:
	var rider: Node3D; var passenger: Node3D; var st = null; var remote := false
class HalterFest extends RigidBody3D:
	var rider: Node3D; var passenger: Node3D; var st = null; var remote := false
class Moped extends "res://scripts/bike/bike_visual.gd":
	func _enter_tree() -> void:
		if model == null: setup(OS.get_environment("MOPED") if OS.has_environment("MOPED") else "s51", {}); if has_method("passagier"): call("passagier", true)
## Frisch gebaute Haare einsetzen (ohne Import)
func haarprobe(f: Node3D) -> void:
	var weg: String = ARBEIT + "haar_" + f.kind + ".glb"
	if not OS.has_environment("HAAR") or not FileAccess.file_exists(weg): return
	var d := GLTFDocument.new(); var gs := GLTFState.new(); if d.append_from_file(weg, gs) != OK: return
	var sz := d.generate_scene(gs)
	for n: String in ["haar_offen", "haar_helm"]:
		var q := sz.find_children(n, "MeshInstance3D", true, false)
		if q.size() > 0 and f.mesh.has(n): (f.mesh[n] as MeshInstance3D).mesh = q[0].mesh; (f.mesh[n] as MeshInstance3D).skin = q[0].skin; (f.mesh[n] as MeshInstance3D).set_surface_override_material(0, f.mats.haar)
	var im := Image.load_from_file("res://assets/models/figuren/tex/haar.png"); im.generate_mipmaps(); (f.mats.haar as ShaderMaterial).set_shader_parameter("tex", ImageTexture.create_from_image(im)); sz.free()
func paar(h: Node3D) -> Array:
	var R: GDScript = load("res://scripts/bike/rider.gd"); root.add_child(h); var mo := Moped.new(); mo.name = "Moped"; h.add_child(mo); var f: Node3D = R.new(); h.add_child(f); f.setup("fahrer", mo); h.rider = f; var l: Node3D = R.new(); h.add_child(l); l.setup("leonie", mo); h.passenger = l; l._auf = 1.0; l._helm_weg(); haarprobe(f); haarprobe(l); return [mo, f, l]
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[1] if a.size() > 1 else "/tmp/claude-0/s/774785565310/scratchpad/shots/figuren/"; studio(); var R: GDScript = load("res://scripts/bike/rider.gd")
	var modi := a[0].split(",")
	if "stehen" in modi or "gesicht" in modi or "kopf" in modi or "farben" in modi:
		var f: Node3D = R.new(); root.add_child(f); f.setup("fahrer", null); f.position = Vector3(-.55, 0, 0); f.rotation.y = PI; var l: Node3D = R.new(); root.add_child(l); l.setup("leonie", null); l.position = Vector3(.45, 0, 0); l.rotation.y = PI; seed(3); haarprobe(f); haarprobe(l)
		for x in [f, l]: x._st_t = 99.0; x._bl_ziel = Vector2.ZERO; x._st_w = .7
		for i in 12: await process_frame
		if "stehen" in modi:
			await bild("stehen_vorn", Vector3(0, 1.15, 4.6), Vector3(0, .92, 0), 27); await bild("stehen_34", Vector3(3.0, 1.3, 3.5), Vector3(0, .92, 0), 27); await bild("stehen_hinten", Vector3(-1.2, 1.35, -4.5), Vector3(0, .92, 0), 27)
		if "gesicht" in modi or "kopf" in modi:
			f.helm("ohne"); var kl := Vector3(.45, 1.56, 0); var kf := Vector3(-.55, 1.68, 0)
			if OS.get_environment("NUR") != "fahrer": await bild("gesicht_leonie", kl + Vector3(-.12, .03, .95), kl + Vector3(0, -.03, 0), 24); await bild("gesicht_leonie_34", kl + Vector3(.70, .06, .72), kl + Vector3(0, -.04, 0), 25); await bild("gesicht_leonie_h", kl + Vector3(.75, .12, -.95), kl + Vector3(0, -.10, 0), 30)
			if OS.get_environment("NUR") != "leonie": await bild("gesicht_fahrer", kf + Vector3(.10, .01, .95), kf + Vector3(0, -.02, 0), 24); await bild("gesicht_fahrer_34", kf + Vector3(-.72, .10, .70), kf + Vector3(0, -.02, 0), 25); await bild("gesicht_fahrer_h", kf + Vector3(-.70, .15, -.95), kf + Vector3(0, -.08, 0), 30)
		if "gesicht" in modi: f.helm("jet"); l._helm_weg(); l.helm("jet"); l.mesh.brille.visible = true; await bild("helme", Vector3(-.05, 1.62, 1.9), Vector3(-.05, 1.58, 0), 32)
		if "farben" in modi:
			l.visible = false; f.position.x = 0.0; var nr := 0
			for d: Dictionary in f.LOOKS: f.aussehen(d); await bild("farbe_%d" % nr, Vector3(.9, 1.5, 2.6), Vector3(0, 1.32, 0), 24, 2); nr += 1
		f.queue_free(); l.queue_free()
	if "nah" in modi or "sitz" in modi or "verfolger" in modi or "wheelie" in modi or "tricks" in modi or "emote" in modi:
		var halter := Halter.new(); var q := paar(halter); var mo: Node3D = q[0]; var f: Node3D = q[1]; var l: Node3D = q[2]
		if OS.has_environment("SOLO"): halter.passenger = null; l.visible = false
		var st := Zustand.new(); st.contact_f = true; st.contact_r = true; halter.st = st
		var lauf := func(t: float, v: float, lean := 0.0, pitch := 0.0) -> void:
			st.speed = v; st.lean = lean; st.pitch = pitch; var B := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -lean); var T := Transform3D(B, Vector3.ZERO)
			if pitch > 0.0: var h := Vector3(0, 0, .605); T.origin = h - B * h
			halter.transform = T; st.transform = T; st.pos_r = T * Vector3(0, 0, .605); st.velocity = Vector3(0, 0, -v)
			for i in int(t * 60.0): (mo.update_state(st, 1.0 / 60.0) if mo.has_method("update_state") else null); f.update_state(st, 1.0 / 60.0); l.update_state(st, 1.0 / 60.0)
		if "nah" in modi:
			st.throttle = .3; lauf.call(2.0, 9.0); await bild("nah_hand", Vector3(-.95, 1.35, -.95), Vector3(-.22, .98, -.12), 26); await bild("nah_bauch", Vector3(-1.5, 1.15, -.35), Vector3(0, .98, .32), 30); await bild("nah_umarmung", Vector3(.10, 1.42, -.78), Vector3(0, 1.0, .12), 30)
		if "sitz" in modi:
			st.throttle = .3; lauf.call(2.0, 9.0); await bild("sitz_seite", Vector3(-3.6, 1.1, .25), Vector3(0, .92, .25), 30); await bild("sitz_34v", Vector3(-1.9, 1.35, -2.9), Vector3(0, .95, .2), 30); await bild("sitz_34h", Vector3(2.0, 1.6, 3.0), Vector3(0, .95, .2), 30)
			st.steer = .12; lauf.call(1.5, 14.0, .62); await bild("kurve", Vector3(1.2, 1.0, -3.3), Vector3(.25, .8, .1), 32); st.steer = 0.0
			st.throttle = 0.0; lauf.call(2.0, 0.0); await bild("stand", Vector3(-2.6, 1.2, -2.2), Vector3(0, .85, .1), 32)
		if "verfolger" in modi:
			st.throttle = .4; st.gear = 3; lauf.call(2.0, 12.0); await bild("verfolger", Vector3(.15, 1.75, 3.6), Vector3(0, 1.0, -.6), 48); await bild("verfolger_nah", Vector3(.7, 1.75, 2.0), Vector3(0, 1.15, .1), 40); l.visible = false; await bild("verfolger_allein", Vector3(-.5, 1.75, 2.3), Vector3(0, 1.1, 0), 40); l.visible = true
		if "wheelie" in modi:
			st.throttle = .9; st.wheelie = true; st.contact_f = false; lauf.call(1.0, 13.0, .03, .78); await bild("wheelie", Vector3(-3.4, 1.0, -.6), Vector3(0, 1.1, .35), 34); await bild("wheelie_34", Vector3(2.2, 1.0, -2.8), Vector3(0, 1.15, .35), 34); st.wheelie = false; st.contact_f = true
		if "tricks" in modi:
			st.airborne = true; st.contact_f = false; st.contact_r = false; st.throttle = 0.0
			for tr: String in ([OS.get_environment("TRICK")] if OS.has_environment("TRICK") else ["superman", "nohander", "tabletop", "heelclicker", ""]): st.trick = tr; lauf.call(1.0, 14.0, .5 if tr == "tabletop" else 0.0, .12); await bild("trick_" + (tr if tr != "" else "luft"), Vector3(-3.2, 1.2, -2.2), Vector3(0, 1.0, .3), 40, 4)
			st.airborne = false; st.trick = ""; st.contact_f = true; st.contact_r = true; st.surface_r = "dirt"; lauf.call(1.2, 11.0); await bild("gelaende", Vector3(-3.0, 1.2, -2.2), Vector3(0, 1.0, .3), 34, 4); st.slip_side = 3.0; st.steer = -.2; lauf.call(1.0, 9.0, .5); await bild("drift", Vector3(-1.4, 1.0, -3.2), Vector3(0, .8, .1), 34, 4)
		if "emote" in modi:
			st.throttle = .2; lauf.call(1.5, 8.0)
			for em: String in ["jubel", "angst", "lachen", "schimpfen", "winken"]: l.emote(em); lauf.call(.7, 8.0); await bild("emote_" + em, Vector3(-2.3, 1.45, -1.6), Vector3(0, 1.15, .4), 32)
			f.emote("daumen"); lauf.call(.7, 8.0); await bild("emote_daumen", Vector3(-2.3, 1.45, -1.6), Vector3(0, 1.15, .4), 32)
		halter.queue_free(); await process_frame
	if "sturz" in modi:
		var halter := HalterFest.new(); halter.freeze = true; var q := paar(halter); var f: Node3D = q[1]; var l: Node3D = q[2]; var st := Zustand.new(); st.contact_f = true; st.contact_r = true; st.speed = 20; st.velocity = Vector3(0, 0, -20)
		for i in 60: f.update_state(st, 1.0 / 60.0); l.update_state(st, 1.0 / 60.0)
		f.ragdoll(true, Vector3(0, 2.5, -20)); l.ragdoll(true, Vector3(.6, 3.0, -19)); var t := 0; var ps := 0; var naechst := [4, 24, 60, 150, 300]
		var bild_nr := 0; var nn := 0; var maxv := 0.0
		while bild_nr < naechst.size():
			await physics_frame
			nn += 1; var n := nn
			for k in f.puppe_koerper(): maxv = maxf(maxv, k.linear_velocity.length())
			if n >= naechst[bild_nr]:
				f.update_state(st, 1.0 / 60.0); l.update_state(st, 1.0 / 60.0); var z: Vector3 = (f.puppe_koerper()[1].global_position + l.puppe_koerper()[1].global_position) * .5; paused = true; await bild("sturz_%d" % bild_nr, z + Vector3(-3.6, 1.6, -1.8), z, 36, 3); paused = false; bild_nr += 1; print(" Zeit ", n / 120.0, " maxv ", maxv, " Fahrer ", f.puppe_koerper()[1].global_position, " v ", f.puppe_koerper()[1].linear_velocity.length())
		f.ragdoll(false); l.ragdoll(false)
		for i in 60: f.update_state(st, 1.0 / 60.0); l.update_state(st, 1.0 / 60.0)
		await bild("sturz_zurueck", Vector3(-3.4, 1.2, -1.5), Vector3(0, .95, .2), 32)
	quit()
