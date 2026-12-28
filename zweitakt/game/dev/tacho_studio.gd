extends SceneTree
## Bilder der Tachos mit echtem Himmel, Fahrer und Spielkamera, dazu die Anzeige im Bild.
## tools/run.sh 1600x900 --script res://dev/tacho_studio.gd -- --out=/pfad/ --liste=eride:37:tag:lenker,s51:88:nacht:nah[,moped:kmh:tag|nacht:lenker|helm|nah|glas|hud[:slot~teil+slot~teil]]
## glas = 24 cm vor der Scheibe, ohne Fahrer · --ohne_fahrer · --mph · --stunde=14.5 · --ohne_hud · --pose=pitch:.4,spin_r:6 (Werte aus bike_state.gd)
class Halter extends Node3D:
	var rider: Node3D; var st = null; var remote := false; var visual: Node3D; var cfg := {}; var nitro_fill := .6; var p := {}
var a := {}; var w := Node3D.new(); var himmel: Node; var ev: Node; var rig: Node; var nah := Camera3D.new(); var schicht := CanvasLayer.new(); var halter: Halter; var zuletzt := ""
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); ev = root.get_node("Events"); g.settings = g.default_settings(); g.settings.metric = not a.has("mph"); root.add_child(w); root.msaa_3d = Viewport.MSAA_DISABLED if a.has("schnell") else Viewport.MSAA_4X; root.disable_3d = true; root.add_child(schicht)
	if a.has("schnell"): _einfach()
	else: himmel = load("res://scripts/world/sky.gd").new(); w.add_child(himmel); himmel.build(w); himmel.uhr_an(false)
	_boden(); rig = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.process_mode = Node.PROCESS_MODE_DISABLED; g.camera = rig.cam; nah.near = .03; w.add_child(nah)
	for q: String in str(a.get("liste", "eride:37:tag:lenker")).split(",", false): await _bild(q)
	quit()

## --schnell: Farben, Belichtung und Lichtmengen wie sky.gd, aber glatter Himmel ohne Wolken. Zusammen mit "--rendering-method gl_compatibility --rendering-driver opengl3" vor --script laeuft das auch ohne Grafikkarte in Sekunden
var env := Environment.new(); var attr := CameraAttributesPractical.new(); var sonne := DirectionalLight3D.new(); var hs := ProceduralSkyMaterial.new()
func _einfach() -> void:
	env.background_mode = Environment.BG_SKY; env.sky = Sky.new(); env.sky.sky_material = hs; env.sky.radiance_size = Sky.RADIANCE_SIZE_128; env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.tonemap_agx_contrast = 1.22; env.tonemap_agx_white = 12.0
	env.glow_enabled = true; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN; env.glow_normalized = false; env.glow_intensity = .50; env.glow_strength = .95; env.glow_bloom = .0; env.glow_hdr_threshold = 2.1; env.glow_hdr_scale = 1.6; env.glow_hdr_luminance_cap = 24.0; attr.auto_exposure_enabled = true; attr.auto_exposure_speed = 60.0
	var we := WorldEnvironment.new(); we.environment = env; we.camera_attributes = attr; w.add_child(we); w.add_child(sonne)
func _stimmung(nacht: bool) -> void:
	RenderingServer.global_shader_parameter_set("night", 1.0 if nacht else 0.0); var m := .064 if nacht else .225; attr.auto_exposure_scale = m * (1.2 if nacht else 1.62); attr.auto_exposure_min_sensitivity = m * .78 / .00125; attr.auto_exposure_max_sensitivity = m * (1.45 if nacht else 1.22) / .00125
	if RenderingServer.get_current_rendering_method() == "gl_compatibility": env.tonemap_exposure = 1.54 if nacht else 1.45          # dort gibt es keine automatische Belichtung
	sonne.light_energy = .12 if nacht else 2.0; sonne.light_color = Color(.70, .82, 1.0) if nacht else Color(1, .94, .84); sonne.rotation = Vector3(-.85, .7, 0); hs.sky_top_color = Color(.20, .38, .72); hs.sky_horizon_color = Color(.66, .76, .88); hs.ground_bottom_color = Color(.20, .22, .14); hs.ground_horizon_color = Color(.5, .52, .5); hs.energy_multiplier = .012 if nacht else .85; hs.sun_angle_max = 0.0

func _boden() -> void:
	for q: Array in [[Vector3(60, .1, 400), Vector3(0, -.06, 0), Color(.10, .15, .05), .95], [Vector3(7, .1, 400), Vector3(1.2, -.05, 0), Color(.065, .066, .068), .9], [Vector3(.12, .012, 400), Vector3(-2.0, .0, 0), Color(.6, .6, .58), .8], [Vector3(10, 6, 14), Vector3(-10, 3, -26), Color(.62, .56, .46), .9], [Vector3(11, 5, 12), Vector3(13, 2.5, -34), Color(.55, .52, .50), .9], [Vector3(9, 7, 12), Vector3(-11, 3.5, -52), Color(.6, .45, .36), .9], [Vector3(30, 9, 4), Vector3(4, 4.5, -120), Color(.5, .5, .5), .9]]:
		var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = q[0]; var s := StandardMaterial3D.new(); s.albedo_color = (q[2] as Color).linear_to_srgb(); s.roughness = q[3]; m.mesh = b; m.material_override = s; m.position = q[1]; w.add_child(m)

func _moped(id: String, teile: Dictionary) -> void:
	if halter: halter.queue_free(); await process_frame
	halter = Halter.new(); w.add_child(halter); var c: Dictionary = root.get_node("Game").stock_config(id); c.parts.merge(teile, true); halter.cfg = c; var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); halter.add_child(v); v.setup(id, c); halter.visual = v
	if a.has("ohne_fahrer"): return
	var f: Node3D = load("res://scripts/bike/rider.gd").new(); halter.add_child(f); f.setup("fahrer", v); halter.rider = f

func _zustand(id: String, kmh: float, nacht: bool) -> RefCounted:
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.contact_f = true; st.contact_r = true; st.elektro = id == "eride"; st.engine_on = true; st.speed = kmh / 3.6; st.velocity = Vector3(0, 0, -st.speed); st.throttle = .6 if kmh > 0.0 else 0.0; st.load = clampf(kmh / 90.0, 0.0, 1.0); st.susp_f = .03; st.susp_r = .03
	st.rpm_max = 11500.0 if id in ["beta", "ninja", "r125"] else 7000.0; st.gear = 0 if kmh == 0.0 else clampi(int(kmh / 17.0) + 1, 1, 6 if id in ["beta", "ninja", "r125"] else 4); st.rpm = 1500.0 + (st.rpm_max - 2600.0) * (0.0 if kmh == 0.0 else fmod(kmh, 47.0) / 47.0 * .55 + .4); st.headlight = nacht or a.has("licht"); st.akku = .78 - kmh * .003; st.fahrstufe = "eco" if kmh == 0.0 else ("sport" if kmh < 60.0 else "race")
	for q in str(a.get("pose", "")).split(",", false): st.set(q.get_slice(":", 0), str_to_var(q.get_slice(":", 1)))
	return st

func _bild(q: String) -> void:
	var t := q.split(":"); var kmh := float(t[1]); var nacht := t[2] == "nacht"; var teile := {}
	if t.size() > 4: for k: String in t[4].split("+", false): teile[k.get_slice("~", 0)] = k.get_slice("~", 1)
	if zuletzt != t[0] + str(teile): await _moped(t[0], teile); zuletzt = t[0] + str(teile)
	var h := float(a.get("stunde", "14.5")) if not nacht else 23.0; root.get_node("Game").state.hour = h; ev.time_changed.emit(h); ev.weather_changed.emit("klar")
	if himmel: himmel.wetter_fest("klar"); himmel.sofort()
	else: _stimmung(nacht)
	var st := _zustand(t[0], kmh, nacht); halter.st = st; var v := halter.visual; v.tacho._zeiger = kmh * v.tacho.faktor() / 3.6
	for i in 70:
		v.update_state(st, 1.0 / 60.0)
		if halter.rider: halter.rider.update_state(st, 1.0 / 60.0)
	if t[3] == "glas":
		var s: Vector3 = (v.kn.speedo as Node3D).global_position; nah.fov = 34.0; nah.look_at_from_position(s + Vector3(0, .165, .17), s, Vector3.UP); nah.make_current()
	else:
		rig.bike = halter; rig._skel = null; rig._st = st; rig.mode = t[3] if t[3] != "hud" else "verfolger"; rig._neu = true; rig._pos_alt = Vector3.ZERO; rig._v = st.velocity; rig._vz = st.velocity
		for i in 70: rig._process(1.0 / 60.0)
		rig.cam.make_current()
	for c in schicht.get_children(): c.free()
	if not a.has("ohne_hud"):
		var u: Control = load("res://scripts/ui/tacho.gd").new(); schicht.add_child(u); u.position = root.get_visible_rect().size - Vector2(64 + u.BREIT, 56 + u.HOCH)
		for i in 60: u.aktualisiere(halter, 1.0 / 60.0)
	if halter.rider: halter.rider.visible = t[3] != "glas"
	root.disable_3d = false
	for i in int(a.get("warte", "14")): await process_frame
	await RenderingServer.frame_post_draw; root.disable_3d = true; var p := str(a.get("out", "/tmp/")) + "%s_%s_%s_%s%s.png" % [t[0], t[1], t[2], t[3], ("_" + t[4].validate_filename().left(90)) if t.size() > 4 else ""]; root.get_texture().get_image().save_png(p); prints(Time.get_ticks_msec() / 1000, "s", p, "  Zahl ", v.tacho.zahl, " Rad ", v.tacho.zahl_rad, " Ende ", v.tacho.ende)
