extends SceneTree
## FAHRER UND KAMERA ansehen und messen: echtes Moped (bike.gd) auf der kleinen Buehne, gesteuert nach Fahrplan. Ohne Stadt.
##   Bilder: tools/run.sh 960x540 --fixed-fps 60 --script res://dev/fahrer_studio.gd -- --szene=ampel --moped=s51 --kam=heck --von=2 --bis=6 --anzahl=12 --spalten=4 --out=/pfad/x.jpg
##   Messen: godot --headless --fixed-fps 60 --path . --script res://dev/fahrer_studio.gd -- --szene=slalom --mess     (Spannweiten und groesste Spruenge je Koerperteil)
##   Skizze (ohne Render-Platz, 5 s): godot --headless ... --script res://dev/fahrer_studio.gd -- --szene=ampel --skizze=/ordner --kam=heck --von= --bis= --anzahl=, danach tools/skizze.sh /ordner bild.jpg 6
##   --rider=/pfad/alt.gd --rig=/pfad/alt.gd  anderer Stand zum Vergleich · --kam=spiel (Kamera des Spiels, --ansicht=verfolger|helm|...) heck nah seite links vorn vorn34 fuss oben hand
##   --t=lenker:len_stummel,fussrasten:fus_renn Teile · --wackeln=0..1 Kamera-Einstellung · --zeilen Verlauf drucken · --klein=480 Breite je Bild
const M := preload("res://dev/moped_studio.gd")
const Skizze := preload("res://dev/skizze.gd")
const Buehne := preload("res://dev/kamera_buehne.gd")
## Fahrplan: ab Sekunde t gilt {gas, bremse, lenk, ...}; gas = -N heisst: Tempo N km/h halten
const PLAN := {
	aufab = [[0.0, {}], [1.0, {ab = 1}], [1.05, {}], [4.2, {auf = 1}], [4.25, {}], [10.0, {}]],
	kick = [[0.0, {}], [2.0, {kick = 1}], [2.05, {}], [5.0, {gas = .8}], [8.0, {}]],
	ampel = [[0.0, {gas = 0.0}], [1.5, {gas = 1.0}], [5.5, {gas = 0.0, bremse = .7}], [12.0, {gas = 1.0}], [15.0, {gas = 0.0, bremse = 1.0}], [19.0, {}]],
	slalom = [[0.0, {gas = 0.0}], [.5, {gas = -45.0}], [6.0, {gas = -45.0, lenk = 1.0}], [7.0, {gas = -45.0, lenk = -1.0}], [8.8, {gas = -45.0, lenk = 1.0}], [10.4, {gas = -45.0, lenk = -1.0}], [11.2, {gas = -45.0}], [14.0, {}]],
	kreis = [[0.0, {gas = 0.0}], [.3, {gas = -30.0}], [4.0, {gas = -30.0, lenk = 1.0}], [9.0, {gas = -30.0}], [12.0, {}]],
	bremse = [[0.0, {gas = 0.0}], [.3, {gas = 1.0}], [7.0, {gas = 0.0, bremse = 1.0}], [11.0, {}]],
	gerade = [[0.0, {gas = 0.0}], [.3, {gas = 1.0}], [16.0, {}]],
	hoch = [[0.0, {gas = 1.0}], [1.0, {gas = 1.0, kupplung = 1.0}], [1.6, {gas = 1.0, hinten = 1.0}], [5.6, {gas = .1}], [9.0, {}]],          # hinten gilt nur bis 38 Grad, sonst kippt er um
	stoppie = [[0.0, {gas = -47.0}], [6.0, {vorn = 1.0, hinten = -1.0}], [7.8, {}], [9.5, {}]],
	wheelie = [[0.0, {gas = 0.0}], [.5, {gas = 1.0}], [3.0, {gas = 1.0, wheelie = 1.0}], [8.0, {gas = .3}], [10.0, {}]]}
var g: Node; var bike: Node3D; var cam: Camera3D; var rig: Node; var a := {}
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	await process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); root.msaa_3d = Viewport.MSAA_4X
	if a.has("wackeln"): g.settings.shake = float(a.wackeln)
	var mess := a.has("mess") or a.has("skizze"); if a.has("skizze"): _sk = Skizze.new(str(a.skizze))
	var id := str(a.get("moped", "s51")); var c: Dictionary = g.stock_config(id)
	for q: String in str(a.get("t", "")).split(",", false): c.parts[q.get_slice(":", 0)] = q.get_slice(":", 1)
	g.state.bikes[id] = c; g.state.current = id; var w := Welt.new(); root.add_child(w); var bu := Buehne.new(); w.add_child(bu); bu.baue(not mess); w.sys = bu.sys; g.world = w
	if not mess: _licht(w)
	bike = load("res://scripts/bike/bike.gd").new(); w.add_child(bike); g.player = bike; bike.setup(c)
	if a.has("stoff"): var sh := Shader.new(); sh.code = FileAccess.get_file_as_string(str(a.stoff)); (func(): for n: String in ["jacke", "hose"]: (bike.rider.mats[n] as ShaderMaterial).shader = sh).call_deferred()
	if a.has("rider"): bike.rider.free(); var r: Node3D = load(str(a.rider)).new(); bike.add_child(r); bike.rider = r; r.setup("fahrer", bike.visual)
	if not mess and not a.has("echt"): _schlicht(bike.visual); _schlicht(bike.fx)
	if str(a.get("szene", "")) == "aufab": var zf: Node3D = load("res://scripts/bike/zufuss.gd").new(); w.add_child(zf); zf.verbinde(bike)
	rig = load(str(a.get("rig", "res://scripts/camera/camera_rig.gd"))).new(); w.add_child(rig); rig.follow(bike); rig.mode = str(a.get("ansicht", "verfolger"))
	cam = Camera3D.new(); cam.near = .03; w.add_child(cam); var kam := str(a.get("kam", "spiel")); if kam != "spiel": cam.make_current()
	var plan: Array = PLAN[str(a.get("szene", "ampel"))]; var ende := float(plan[-1][0]); var von := float(a.get("von", "0")); var bis := minf(float(a.get("bis", str(ende))), ende); var n := int(a.get("anzahl", "12")); var bilder: Array[Image] = []; var zeiten := []
	bike.teleport(Vector3(Buehne.ort("wheelie"), .02, 20), 0.0); if not mess: RenderingServer.render_loop_enabled = false
	for i in 30: await physics_frame
	var t := 0.0; var i := 0; var k := 0; var naechstes := von
	if not mess: for j in 2: RenderingServer.force_draw()
	while t < bis - .001:
		while k + 1 < plan.size() and t >= float(plan[k + 1][0]): k += 1
		var d: Dictionary = (plan[k][1] as Dictionary).duplicate(); if float(d.get("gas", 0.0)) < 0.0: d.gas = clampf((-float(d.gas) / 3.6 - bike._v.length()) * .6 + .18, 0.0, 1.0)
		if d.has("hinten") and float(d.hinten) > 0.0 and float(bike.st.pitch) > .66: d.hinten = 0.0
		if d.has("bremse") and bike._v.length() < .35: d.bremse = 0.0          # sonst faehrt er rueckwaerts weiter
		for q: String in ["ab", "auf"]: if d.has(q): d.erase(q); (bike.zufuss.absteigen if q == "ab" else bike.zufuss.aufsteigen).call()
		if d.has("kick"): d.erase("kick"); bike.motor.aus = true; bike._still_t = .4; bike._kick_t = .50
		bike.drive = d; await process_frame; t += 1.0 / 60.0; i += 1
		if mess and _sk == null: _merken(t); continue
		if kam != "spiel": _stelle(kam)
		if _sk:
			if t >= naechstes and zeiten.size() < n: naechstes += (bis - von) / n; _boden(); var ca: Camera3D = cam if kam != "spiel" else rig.cam; _sk.bild(self, ca.global_position, ca.global_position - ca.global_basis.z * 4.0, ca.fov); zeiten.append("%.2f" % t)
			continue
		if t >= naechstes and bilder.size() < n:
			naechstes += (bis - von) / n; RenderingServer.force_draw(); var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(int(a.get("klein", "480")), int(float(a.get("klein", "480")) * root.size.y / root.size.x), Image.INTERPOLATE_LANCZOS); bilder.append(im); zeiten.append("%.2f" % t)
	if _sk: print("Zeiten ", " ".join(zeiten))
	elif mess: _bericht()
	else:
		var sp := int(a.get("spalten", "4")); var B := bilder[0].get_width(); var H := bilder[0].get_height(); var bo := Image.create(B * sp, H * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
		for j in bilder.size(): bo.blit_rect(bilder[j], Rect2i(0, 0, B, H), Vector2i((j % sp) * B, (j / sp) * H))
		bo.save_jpg(str(a.get("out", "/tmp/fahrer.jpg")), .88); print("Zeiten ", " ".join(zeiten))
	quit()
## Moped in schlichten Farben: ohne Grafikkarte dauert das Vorbereiten der Lack-Shader sonst Minuten (--echt laesst alles, wie es ist)
var _mt := {}
func _schlicht(n: Node) -> void:
	if n == null: return
	if n is SubViewport: n.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if n is GPUParticles3D or n is CPUParticles3D or n is Decal or n is Light3D: n.visible = false
	if n is MeshInstance3D and ("kegel" in str(n.name).to_lower() or "licht" in str(n.name).to_lower() or n.mesh is QuadMesh): n.visible = false; return
	if n is MeshInstance3D and n.mesh:
		n.material_overlay = null; if n.material_override: n.material_override = _farbe(n.material_override)
		for i in n.mesh.get_surface_count(): n.set_surface_override_material(i, _farbe(n.get_active_material(i)))
	for c in n.get_children(): _schlicht(c)
func _farbe(alt: Material) -> Material:
	if alt in _mt or alt in _mt.values(): return _mt.get(alt, alt)
	var m := StandardMaterial3D.new(); m.roughness = .45; m.metallic = .3; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.albedo_color = Color.from_hsv(.6, .05, .18 + .5 * fposmod(hash(str(alt.resource_name) if alt else "") * .0137, 1.0)); if alt is BaseMaterial3D: m.albedo_color = Color(alt.albedo_color, 1.0)
	_mt[alt] = m; return m
## Boden fuer die Skizze: Platte und Striche, stehen in der Welt fest
var _sk: RefCounted = null; var _bo: Array[MeshInstance3D] = []
var _pl: Node3D
func _Platten() -> GDScript: var q := GDScript.new(); q.source_code = "extends MultiMeshInstance3D\nvar lagen: Array[Transform3D] = []\n"; q.reload(); return q
func _boden() -> void:
	if _bo.is_empty():
		for i in 12: var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(1.5, .01, 1.5) if i == 0 else Vector3(.12, .012, 1.2); m.mesh = q; var mt := StandardMaterial3D.new(); mt.albedo_color = Color(.42, .43, .45) if i == 0 else Color(.92, .92, .90); q.material = mt; m.set_meta("boden", true); root.add_child(m); _bo.append(m)
		var mm := MultiMeshInstance3D.new(); var mu := MultiMesh.new(); mu.transform_format = MultiMesh.TRANSFORM_3D; mu.mesh = _bo[0].mesh; mu.instance_count = 225; mm.multimesh = mu; mm.material_override = _bo[0].mesh.surface_get_material(0); mm.set_meta("boden", true); mm.set_script(_Platten()); root.add_child(mm); _pl = mm; _bo[0].hide()
		for i in 225: _pl.lagen.append(Transform3D(Basis(), Vector3(i % 15 - 7, 0, i / 15 - 7) * 1.5))
	var z := snappedf(bike.global_position.z, 3.0); _pl.position = Vector3(bike.global_position.x, -.006, bike.global_position.z)
	for i in range(1, 12): _bo[i].position = Vector3(Buehne.ort("wheelie") + 1.4, .002, z + (i - 7) * 3.0)
func _licht(w: Node3D) -> void:
	var env := Environment.new(); var sky := Sky.new(); var sm := ShaderMaterial.new(); sm.shader = Shader.new(); sm.shader.code = M.HIMMEL; sm.set_shader_parameter("k", 1.0); sky.sky_material = sm; env.sky = sky; env.background_mode = Environment.BG_COLOR; env.background_color = Color(.52, .60, .68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; env.tonemap_mode = Environment.TONE_MAPPER_AGX; env.ssao_enabled = true; env.ssao_radius = .35
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.85, .75, 0); so.light_energy = 1.2; so.shadow_enabled = true; so.directional_shadow_max_distance = 14.0; w.add_child(so)
func _stelle(k: String) -> void:
	var x: Transform3D = bike.get_global_transform_interpolated(); var hin: Array = {heck = [Vector3(.0, 1.25, 2.6), .82, 38.0], nah = [Vector3(.75, 1.45, 1.9), .95, 36.0], seite = [Vector3(3.6, .95, -.1), .72, 34.0], links = [Vector3(-3.6, .95, -.1), .72, 34.0], vorn = [Vector3(0, 1.25, -3.0), .85, 34.0], vorn34 = [Vector3(-1.9, 1.15, -2.7), .78, 34.0], fuss = [Vector3(-1.7, .55, -.9), .30, 34.0], fussr = [Vector3(1.7, .55, -.9), .30, 34.0], oben = [Vector3(-.6, 2.6, .9), .72, 34.0], hand = [Vector3(-1.05, 1.35, -.95), 1.0, 26.0], handr = [Vector3(1.05, 1.35, -.95), 1.0, 26.0]}.get(k, [Vector3(3.6, 1, 0), .72, 34.0])
	var f := -x.basis.z; var b := Basis(Vector3.UP, atan2(-f.x, -f.z)); cam.fov = hin[2]; cam.global_position = x.origin + b * (hin[0] as Vector3); cam.look_at(x.origin + b * Vector3(0, hin[1], -.3 if k.begins_with("hand") else 0.0))
# ---------------------------------------------------------------- Messen
var _z := []; var _letzt := {}
func _merken(t: float) -> void:
	var r: Node3D = bike.rider; var st: RefCounted = bike.st; var bi: Dictionary = r.bi; var P: PackedVector3Array = r.P; var R: Array = r.R; var z := {t = t, kmh = st.speed * 3.6, lean = rad_to_deg(st.lean), steer = rad_to_deg(st.steer), pitch = rad_to_deg(st.pitch)}
	var ko: Quaternion = R[bi.head]; var ke := Basis(ko).get_euler(EULER_ORDER_YXZ); var br := Basis(R[bi.spine_03]).get_euler(EULER_ORDER_YXZ)
	z.kopf_x = P[bi.head].x * 1000.0; z.kopf_y = P[bi.head].y * 1000.0; z.kopf_z = P[bi.head].z * 1000.0; z.kopf_gier = -rad_to_deg(ke.y); z.kopf_nick = rad_to_deg(ke.x); z.kopf_roll = -rad_to_deg(ke.z); z.brust_nick = -rad_to_deg(br.x); z.brust_roll = -rad_to_deg(br.z); z.brust_gier = -rad_to_deg(br.y); var be: Vector3 = P[bi.pelvis]; z.becken_x = be.x * 1000.0; z.becken_y = be.y * 1000.0; z.becken_z = be.z * 1000.0
	for s: String in ["l", "r"]:
		var h: int = bi["hand_" + s]; var ax: Basis = r._handachse[s]; var g_ := (R[h] as Quaternion); var mi: Vector3 = P[h] + g_ * ax.x * .082 + g_ * ax.z * .030; z["hand_" + s] = mi.distance_to(r._marke("ik_hand_" + s) * Vector3.ZERO) * 1000.0; z["ell_" + s] = P[bi["lowerarm_" + s]].x * 1000.0; z["knie_" + s] = P[bi["calf_" + s]].x * 1000.0
		var f: int = bi["foot_" + s]; var ba: Vector3 = r.rh[bi["ball_" + s]]; ba.y = r.rh[f].y - r._sohle; var so: Vector3 = P[f] + (R[f] as Quaternion) * (ba - r.rh[f]); z["fuss_" + s] = so.distance_to(r._marke("ik_foot_" + s).origin) * 1000.0; z["sohle_" + s] = (bike.get_global_transform_interpolated() * so).y * 1000.0
	if rig and rig.cam: z.cam_fov = rig.cam.fov; var ce: Vector3 = rig.cam.global_basis.get_euler(EULER_ORDER_YXZ); z.cam_roll = -rad_to_deg(ce.z); z.cam_nick = rad_to_deg(ce.x); z.cam_ab = rig.cam.global_position.distance_to(bike.get_global_transform_interpolated().origin) * 1000.0
	_z.append(z)
func _bericht() -> void:
	var von := float(a.get("von", "0")); var zz := _z.filter(func(q: Dictionary) -> bool: return q.t >= von)
	print("%-12s %9s %9s %9s   groesster Sprung: Tempo je s / Ruck je Bild (Zeit)" % ["", "min", "max", "mittel"])
	for k: String in zz[0]:
		if k == "t": continue
		var lo := INF; var hi := -INF; var su := 0.0; var v := 0.0; var ruck := 0.0; var wo := 0.0
		for i in zz.size():
			var x: float = zz[i][k]; lo = minf(lo, x); hi = maxf(hi, x); su += x
			if i > 1: var d1: float = x - float(zz[i - 1][k]); var d0: float = float(zz[i - 1][k]) - float(zz[i - 2][k]); v = maxf(v, absf(d1) * 60.0); if absf(d1 - d0) > ruck: ruck = absf(d1 - d0); wo = zz[i].t
		print("%-12s %9.1f %9.1f %9.1f   %8.1f %8.2f (%.2f)" % [k, lo, hi, su / zz.size(), v, ruck, wo])
	if a.has("zeilen"):
		var f := str(a.zeilen).split(","); var alle := int(a.get("alle", "12"))
		for i in range(0, zz.size(), alle):
			var s := "%5.2f" % zz[i].t
			for k in f: s += "  %s %7.1f" % [k, zz[i][k]]
			print(s)
