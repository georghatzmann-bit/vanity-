extends SceneTree
## STURZ-BUEHNE: echtes Moped mit Fahrer (bike.gd, rider.gd, crash.gd, zufuss.gd) auf einer Platte, ohne das ganze Spiel.
##   Messen (ohne Bild): cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/sturz_studio.gd -- --art=highsider,wand45 [--bike=s51] [--saat=1] [--spur=/ordner/] [--sek=9]
##   Zufall:             ... -- --zufall=100 --saat=1
##   Bildbogen:          ZT_TIMEOUT=280 tools/run.sh 480x360 --fixed-fps 60 --script res://dev/sturz_studio.gd -- --art=highsider --out=/tmp/x.png [--zeiten=0,.1,.2] [--kam=seite|spiel]
## Druckt je Sturz: Wurfweite Fahrer und Moped, mittlere Verzoegerung, hoechste Hoehe, groesstes Tempo, Zeit bis Ruhe, groesste Drehung, Gelenkfehler, Zittern beim Liegen. Letzte Zeile: "n Stuerze, m Ausreisser".
var Bike: GDScript
var Fuss: GDScript
const ARTEN := ["highsider", "lowsider", "hinten", "vorn", "wand25", "wand45", "wand80", "auto25", "auto45", "auto80", "schraeg45", "bordstein", "stand", "landung", "treppe", "hang", "stolpern"]
const KN := ["pelvis", "spine_01", "spine_03", "neck_01", "head", "upperarm_l", "lowerarm_l", "hand_l", "middle_01_l", "upperarm_r", "lowerarm_r", "hand_r", "middle_01_r", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
var g: Node; var w: Node3D; var b: RigidBody3D; var f: Node3D; var a := {}; var rng := RandomNumberGenerator.new(); var bild := false; var kam: Camera3D; var ausreisser := 0; var zahl := 0; var auto: AnimatableBody3D
var zeilen: Array[Dictionary] = []

func _initialize() -> void: _los.call_deferred()
func _box(gr: Vector3, p: Vector3, farbe: Color, rot := Vector3.ZERO, surf := "asphalt", eb := 1) -> StaticBody3D:
	var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = gr; c.shape = x; s.add_child(c); s.position = p; s.rotation = rot; s.collision_layer = eb; s.set_meta("surface", surf)
	if bild: var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = gr; m.mesh = bm; var st := StandardMaterial3D.new(); st.albedo_color = farbe; st.roughness = .9; m.material_override = st; s.add_child(m)
	w.add_child(s); return s
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	bild = a.has("out"); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.assist = .6; g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); if root.has_node("Geo"): root.get_node("Geo").free()
	Bike = load("res://scripts/bike/bike.gd"); Fuss = load("res://scripts/bike/zufuss.gd"); w = Node3D.new(); root.add_child(w); var saat := int(a.get("saat", "1")); rng.seed = saat; seed(saat)
	_box(Vector3(2400, 2, 2400), Vector3(0, -1, 0), Color(.30, .30, .32))
	_box(Vector3(8, .12, 200), Vector3(204, .06, 0), Color(.6, .58, .55), Vector3.ZERO, "concrete")                      # Gehweg, Kante bei x = 200
	_box(Vector3(24, 5, 1), Vector3(300, 2.5, -30.5), Color(.72, .68, .60), Vector3.ZERO, "brick", 2)                    # Hauswand, Vorderseite bei z = -30
	_box(Vector3(60, 1, 160), Vector3(500, 0, -60), Color(.28, .36, .20), Vector3(deg_to_rad(-9), 0, 0), "grass")
	for i in 8: _box(Vector3(6, .17, .32 + .001 * i), Vector3(400, 1.36 - .085 - i * .17, -30 - i * .32), Color(.6, .6, .6), Vector3.ZERO, "concrete", 2)      # Treppe hinunter, oben Podest
	_box(Vector3(6, 1.36, 60), Vector3(400, .68, .16), Color(.5, .5, .5), Vector3.ZERO, "concrete", 2)
	if bild: _licht()
	b = Bike.new(); w.add_child(b); g.player = b; b.setup(g.stock_config(str(a.get("bike", "s51")))); f = Fuss.new(); w.add_child(f); f.verbinde(b)
	auto = AnimatableBody3D.new(); auto.sync_to_physics = false; auto.collision_layer = 8; w.add_child(auto)
	for q: Array in [[Vector3(1.76, .62, 4.2), Vector3(0, .53, 0)], [Vector3(1.5, .62, 2.2), Vector3(0, 1.14, .25)]]:
		var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = q[0]; c.shape = x; c.position = q[1]; auto.add_child(c)
		if bild: var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = q[0]; m.mesh = bm; m.position = q[1]; var st := StandardMaterial3D.new(); st.albedo_color = Color(.20, .28, .42); st.metallic = .4; st.roughness = .4; m.material_override = st; auto.add_child(m)
	auto.position = Vector3(0, -50, 0); for i in 30: await physics_frame
	if a.has("zufall"):
		for i in int(a.zufall): seed(saat * 1000 + i); rng.seed = saat * 1000 + i; await _sturz("zufall", i)
	else: for art: String in (ARTEN if str(a.get("art", "alle")) == "alle" else Array(str(a.art).split(","))): seed(saat); rng.seed = saat; await _sturz(art, 0)
	_auswertung(); print("\n%d Stuerze, %d Ausreisser" % [zahl, ausreisser]); quit(mini(ausreisser, 100))
func _licht() -> void:
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(.60, .68, .76); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, .95); env.ambient_light_energy = .7; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, -.7, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 26.0; w.add_child(so)
	kam = Camera3D.new(); kam.fov = 34.0; w.add_child(kam); kam.make_current()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; var bm := BoxMesh.new(); bm.size = Vector3(.10, .006, 1.0); mm.mesh = bm; mm.instance_count = 400
	for i in 400: mm.set_instance_transform(i, Transform3D(Basis(), Vector3([1.4, 198.6, 301.4, 401.4, 501.4][i / 80] if i / 80 < 5 else 0.0, .004, 20.0 - (i % 80) * 1.0)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; w.add_child(mi)

func _tempo(v: Vector3) -> void:
	b._dv += v; var vf := v.dot(-b.global_basis.z); for wh in [b.wf, b.wr]: wh.w = vf / wh.R
	var ga := 1; while ga < b.motor.gears.size() - 1 and vf / b.wr.R * b.motor.gears[ga] * 9.55 > b.motor.n_peak * .85: ga += 1
	b.motor.gear = ga; b.motor.w = vf / b.wr.R * b.motor.gears[ga]
	if b.motor.vario: b.motor.rollt(vf / b.wr.R)
## Moped in eine Lage bringen und sofort dort stuerzen lassen (nick, roll in rad, v und w in der Welt)
func _lage(nick: float, roll: float, v: Vector3, dreh: Vector3, hoch := 0.0) -> void:
	var gi := b.global_rotation.y; var B := Basis(Vector3.UP, gi) * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, nick); var L2 := float(b.p.radstand) * .5; var tief := 9.0
	for z: float in [-L2, L2]: tief = minf(tief, (B * Vector3(0, .29, z)).y - .29)
	var o := Vector3(b.global_position.x, b.global_position.y - tief + hoch, b.global_position.z); b._tele_x = Transform3D(B, o); b._tele = true; b.global_transform = b._tele_x; b.st.transform = b._tele_x; b.reset_physics_interpolation(); await physics_frame; await physics_frame
	b._dv = v; b._dw = dreh; b._v = v; b._w = dreh; b.st.velocity = v; for wh in [b.wf, b.wr]: wh.w = absf(v.dot(-b.global_basis.z)) / wh.R

func _sturz(art: String, nr: int) -> void:
	auto.position = Vector3(0, -50, 0); auto.rotation = Vector3.ZERO; if f.zustand != f.Z.FAHREN: f.aufs_moped()
	b.drive = {}; b.crash.aufstehen(b); g.in_menu = false; var v := 12.5; var x := 0.0; var was := {}; f.fern = {weg = Vector2.ZERO}
	var gi := func(p: Vector3, yaw: float) -> void: b.teleport(p, yaw); b.set_input_enabled(true); for i in 25: await physics_frame
	var name_ := art
	match art:
		"highsider": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(0.0, -.45, Vector3(1.5, .3, -13.5), Vector3(0, .8, -9.5)); b._dv += Vector3.UP * 2.2; b.crash.fall(b, 5.0, "highsider")          # liegt rechts, Rad fasst: schnellt nach links hoch
		"lowsider": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(0.0, -.85, Vector3(0, 0, -12.5), Vector3(0, -.9, -1.2)); b.crash.fall(b, 4.0, "rutscher")
		"hinten": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(2.0, 0.0, Vector3(0, 0, -11.0), Vector3(1.6, 0, 0)); b._hinten_ueber(Vector3(0, 0, -1))
		"vorn": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(-1.15, 0.0, Vector3(0, 0, -9.0), Vector3(-1.8, 0, 0)); b.crash.fall(b, 4.5, "lenker")
		"wand25", "wand45", "wand80", "auto25", "auto45", "auto80", "schraeg45":
			v = float(art.right(2)) / 3.6; x = 300.0 if not art.begins_with("auto") else 0.0; var yaw := 0.0; var zv := 0.0
			if art.begins_with("auto"): auto.position = Vector3(0, 0, -24); auto.rotation.y = PI * .5
			else: zv = -6.0
			if art == "schraeg45": yaw = -.9; x = 293.0
			await gi.call(Vector3(x, 0, zv), yaw); var vor := -b.global_basis.z; _tempo(vor * v); await _bis_sturz(4.0, v)
		"bordstein": await gi.call(Vector3(197.2, 0, 0), 0.0); await _lage(0.0, -.9, Vector3(3.2, 0, -11.0), Vector3(0, -.6, -.8)); b.crash.fall(b, 4.0, "rutscher")
		"stand": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(0.0, -.75, Vector3(0, 0, -.6), Vector3(0, 0, -1.4)); b.crash.fall(b, 1.5, "umgekippt")
		"landung": await gi.call(Vector3(0, 0, 0), 0.0); await _lage(-.9, .35, Vector3(0, -6.0, -13.0), Vector3(-2.2, .4, 0), .25); b.crash.fall(b, 7.0, "landung")
		"treppe": await gi.call(Vector3(400, 1.36, -22), 0.0); await _lage(0.0, .8, Vector3(0, 0, -9.0), Vector3(0, .5, 1.0)); b.crash.fall(b, 3.0, "rutscher")
		"hang": await gi.call(Vector3(500, .55, 0), 0.0); await _lage(0.0, -.8, Vector3(0, 0, -10.0), Vector3(0, 0, -1.0)); b.crash.fall(b, 3.0, "rutscher")
		"stolpern": await gi.call(Vector3(0, 0, 0), 0.0); await _runter(); f.stolpern(Vector3(1.0, 0, -4.0))
		"zufall": name_ = await _zufall(nr)
	if not b.st.crashed and art != "stolpern": print("%-12s KEIN Sturz" % name_); return
	was = {name = name_, v0 = (b._v if art != "stolpern" else Vector3(1, 0, -4)), art = str(b.crash.reason)}; await _verfolge(was)
func _runter() -> void: f.absteigen(); for i in 90: await physics_frame
func _bis_sturz(sek: float, v: float) -> bool:
	for i in int(sek * 60): b.drive = {gas = clampf((v - b._v.length()) * .8, 0.0, 1.0)}; _v_vor = b._v; await physics_frame; if b.st.crashed: b.drive = {}; return true
	b.drive = {}; return false
var _v_vor := Vector3.ZERO
func _zufall(nr: int) -> String:
	var v := rng.randf_range(1.0, 27.0) if nr % 5 else rng.randf_range(15.0, 38.0); var ort: float = [0.0, 0.0, 197.5, 300.0, 400.0, 500.0][rng.randi() % 6]; var gr: String = ["highsider", "rutscher", "ueberschlag", "lenker", "wand", "auto", "landung", "umgekippt", "kopf"][rng.randi() % 9]
	if gr == "auto": ort = 0.0; auto.position = Vector3(rng.randf_range(-.8, .8), 0, rng.randf_range(-9, -3.2)); auto.rotation.y = rng.randf() * TAU
	var start := Vector3(ort + rng.randf_range(-1.5, 1.5), 1.36 if ort == 400.0 else (.55 if ort == 500.0 else 0.0), {300.0: rng.randf_range(-29.0, -20.0), 400.0: rng.randf_range(-26.0, -20.0)}.get(ort, 0.0)); if ort == 300.0 and gr == "wand": start.z = -28.9
	b.teleport(start, 0.0); for i in 20: await physics_frame
	var nick := 0.0; var roll := rng.randf_range(-1.1, 1.1); var hoch := 0.0; var vel := Vector3(rng.randf_range(-3, 3), 0, -v); var dreh := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-2, 2), rng.randf_range(-2, 2))
	match gr:
		"ueberschlag": nick = rng.randf_range(1.5, 2.3); roll *= .2; dreh.x = rng.randf_range(1.0, 5.0)
		"lenker": nick = -rng.randf_range(.8, 1.4); roll *= .2; dreh.x = -rng.randf_range(1.0, 4.0)
		"landung": nick = rng.randf_range(-1.2, 1.2); hoch = rng.randf_range(.1, 1.2); vel.y = -rng.randf_range(3.0, 9.0); dreh *= 2.0
		"highsider": dreh.z = signf(roll) * rng.randf_range(7.0, 12.0)
		"wand", "auto": roll *= .3; vel *= rng.randf_range(.1, .4); _v_vor = Vector3(0, 0, -v)
	await _lage(nick, roll, vel, dreh, hoch); var hart := clampf(v * .35, 1.5, 12.0) if not gr in ["wand", "auto"] else v * .8
	if gr == "ueberschlag": b._hinten_ueber(Vector3(0, 0, -1))
	else:
		if gr in ["wand", "auto"]: b.crash._vh.assign([Vector3(0, 0, -v)])
		b.crash.fall(b, hart, gr)
	return "%s#%d %.0f km/h" % [gr, nr, v * 3.6]

## Ab dem Sturz jeden Takt mitschreiben, bis er wieder steht (oder --sek)
func _verfolge(was: Dictionary) -> void:
	var r: Node3D = b.rider; var sek := float(a.get("sek", "9")); var n := int(sek * 60); var spur: Array = []; var p0 := Vector3.INF; var m0 := b.global_position; var hoch := 0.0; var vmax := 0.0; var ruhe := -1.0; var mruhe := -1.0; var gelenk := 0.0; var tief := 0.0; var zit := 0.0; var zit_n := 0; var auf := -1.0; var pv := {}; var mhoch := 0.0; var knick := 0.0; var vorher: PackedVector3Array = []; var sprung := 0.0; var pe := Vector3.ZERO; var spin := 0.0; var mende := m0; var liegt := 0; var v1 := Vector3.ZERO; var alt_v := {}; var bilder: Array[Image] = []; var zeiten: Array = []; var ruck_wo := ""
	for z in str(a.get("zeiten", "0,.12,.25,.4,.55,.75,1.0,1.3,1.7,2.2,2.8,3.4,3.9,4.3,4.7,5.2")).split(","): zeiten.append(float(z))
	var k := 0; if bild: RenderingServer.render_loop_enabled = false
	for i in n:
		var t := i / 60.0; var ks: Array = r.puppe_koerper() if r.get("_puppe") else []; var o := b.global_transform; mhoch = maxf(mhoch, o.origin.y)
		var gp := PackedVector3Array()
		for s: String in KN: gp.append(r.global_transform * (r.P[r.bi[s]] as Vector3))
		if vorher.size():
			for j in gp.size(): var d := gp[j].distance_to(vorher[j]); if d > sprung and i > 1: sprung = d; ruck_wo = "%s@%.2f" % [KN[j], t]
		vorher = gp
		if ks.size() == 13 and is_instance_valid(ks[0]):
			var c := Vector3.ZERO; var m := 0.0
			for q: RigidBody3D in ks: c += q.global_position * q.mass; m += q.mass
			c /= m; if p0 == Vector3.INF: p0 = c; v1 = ks[0].linear_velocity
			pe = c; hoch = maxf(hoch, c.y); var vm := 0.0
			for q: RigidBody3D in ks: vm = maxf(vm, q.linear_velocity.length()); spin = maxf(spin, q.angular_velocity.length())
			vmax = maxf(vmax, vm)
			for q: RigidBody3D in ks: tief = minf(tief, _unter(q))
			for j: Joint3D in r.puppe.gelenke: var ka: Node3D = j.get_node(j.node_a); var kb: Node3D = j.get_node(j.node_b); gelenk = maxf(gelenk, (ka.global_transform * (j.get_meta("la", Vector3.ZERO) as Vector3)).distance_to(kb.global_transform * (j.get_meta("lb", Vector3.ZERO) as Vector3)) if j.has_meta("la") else 0.0)
			knick = maxf(knick, _verdreht(r)); var lang: float = (ks[0] as RigidBody3D).linear_velocity.length()
			if lang < .35: liegt += 1
			else: liegt = 0; ruhe = -1.0
			if liegt == 12: ruhe = t - .2
			if ruhe >= 0.0:
				for q: RigidBody3D in ks: zit = maxf(zit, q.angular_velocity.length() if t > ruhe + .6 else 0.0)
		elif auf < 0.0 and p0 != Vector3.INF: auf = t
		if b.linear_velocity.length() > .3 and not b.freeze: mruhe = -1.0
		elif mruhe < 0.0: mruhe = t
		mende = o.origin
		if a.has("spur"):
			var e := []; var bm := []
			for q in gp: e.append_array([snappedf(q.x, .001), snappedf(q.y, .001), snappedf(q.z, .001)])
			for q in [o.basis.x, o.basis.y, o.basis.z, o.origin]: bm.append_array([snappedf(q.x, .001), snappedf(q.y, .001), snappedf(q.z, .001)])
			spur.append({p = e, b = bm, z = f.zustand})
		if bild and k < zeiten.size() and t >= float(zeiten[k]) - .001: _kamera(gp[0], o.origin, was); RenderingServer.render_loop_enabled = true; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bilder.append(im); k += 1
		if bild and k >= zeiten.size(): break
		if not bild and not a.has("spur") and auf >= 0.0 and mruhe >= 0.0 and t > auf + .3: break
		await physics_frame
	if p0 == Vector3.INF: print("%-12s kein Fahrer" % was.name); return
	var wf_ := Vector2(pe.x - p0.x, pe.z - p0.z).length(); var wm := Vector2(mende.x - m0.x, mende.z - m0.z).length(); var vv := Vector2(v1.x, v1.z).length(); zahl += 1
	var z := {name = was.name, grund = was.art, v = vv, weite = wf_, a = vv * vv / maxf(2.0 * wf_, .01), moped = wm, hoch = hoch, mhoch = mhoch, vmax = vmax, ruhe = ruhe, mruhe = mruhe, auf = auf, spin = spin, tief = tief, gelenk = gelenk, knick = knick, zit = zit, sprung = sprung, wo = ruck_wo}; zeilen.append(z); var fe: Array[String] = _fehl(z)
	if fe.size(): ausreisser += 1
	if zeilen.size() == 1: print("%-24s %-10s %5s %6s %5s %6s %5s %5s %5s %5s %5s %5s %5s %6s %5s %5s %5s %5s" % ["Sturz", "Grund", "v0", "weit", "a", "Moped", "hoch", "Mhoch", "vmax", "Ruhe", "Mruh", "auf", "spin", "tief", "Gel", "Knick", "Zit", "Sprng"])
	print("%-24s %-10s %5.1f %6.1f %5.1f %6.1f %5.2f %5.2f %5.1f %5.2f %5.2f %5.2f %5.1f %6.2f %5.2f %5.2f %5.2f %5.2f %s %s" % [z.name, z.grund, z.v, z.weite, z.a, z.moped, z.hoch, z.mhoch, z.vmax, z.ruhe, z.mruhe, z.auf, z.spin, z.tief, z.gelenk, z.knick, z.zit, z.sprung, z.wo, " ".join(fe)])
	if a.has("spur"): var fa := FileAccess.open(str(a.spur).path_join(str(was.name).replace("/", "_").replace(" ", "_") + ".json"), FileAccess.WRITE); fa.store_string(JSON.stringify(spur)); fa.close()
	if bilder.size():
		var iw := bilder[0].get_width(); var ih := bilder[0].get_height(); var sp := 4; var bogen := Image.create(iw * sp, ih * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
		for i in bilder.size(): bogen.blit_rect(bilder[i], Rect2i(0, 0, iw, ih), Vector2i(i % sp * iw, i / sp * ih))
		bogen.save_png(str(a.out).replace("%", str(was.name)))
## Wie weit steckt der Mittelpunkt eines Glieds unter dem Boden (Strahl von oben)? 0 = nicht
func _unter(k: RigidBody3D) -> float:
	var c := (k.get_child(0) as Node3D).global_position; var q := PhysicsRayQueryParameters3D.create(c + Vector3.UP * .7, c, 3); var h := w.get_world_3d().direct_space_state.intersect_ray(q); return minf(0.0, c.y - h.position.y) if not h.is_empty() and h.normal.y > .5 else 0.0
## Gelenke jenseits dessen, was ein Mensch kann (rad drueber): Knie und Ellbogen nach hinten durchgedrueckt oder seitlich weggeknickt, Kopf auf den Ruecken, Oberschenkel hinter den Ruecken
func _verdreht(r: Node3D) -> float:
	var s := 0.0; var R_: Array[Quaternion] = r.R; var bi: Dictionary = r.bi; var P: PackedVector3Array = r.P
	for l: String in ["l", "r"]:
		var q: Quaternion = R_[bi["thigh_" + l]].inverse() * R_[bi["calf_" + l]]; var e := q.get_axis() * q.get_angle() if q.get_angle() < PI else q.get_axis() * (q.get_angle() - TAU); s = maxf(s, maxf(e.x - .12, Vector2(e.y, e.z).length() - .22))          # Knie beugt um -x
		var ax: Vector3 = r.rn["upperarm_" + l]; q = R_[bi["upperarm_" + l]].inverse() * R_[bi["lowerarm_" + l]]; e = q.get_axis() * q.get_angle() if q.get_angle() < PI else q.get_axis() * (q.get_angle() - TAU); var kno: Vector3 = ((r.rh[bi["hand_" + l]] as Vector3) - r.rh[bi["lowerarm_" + l]]).normalized(); s = maxf(s, e.dot(ax) - .95); var se: Vector3 = e - ax * e.dot(ax); se -= kno * se.dot(kno); s = maxf(s, se.length() - .75)
		var o := (P[bi["calf_" + l]] - P[bi["thigh_" + l]]).normalized(); var be: Quaternion = R_[0]; s = maxf(s, (be * Vector3.BACK).dot(o) - .55)          # Oberschenkel weit nach hinten
	var hb: Vector3 = R_[bi.spine_02] * Vector3.UP; var ho: Vector3 = R_[bi.head] * Vector3.UP; s = maxf(s, hb.angle_to(ho) - 1.15); s = maxf(s, (R_[0] * Vector3.UP).angle_to(hb) - 1.0); return s
func _fehl(z: Dictionary) -> Array[String]:
	var o: Array[String] = []
	if z.hoch > 4.0: o.append("ZU HOCH")
	if z.vmax > maxf(1.5 * z.v + 9.0, 12.0): o.append("ZU SCHNELL")
	if z.ruhe < 0.0 or z.ruhe > 7.0: o.append("KEINE RUHE")
	if z.tief < -.12: o.append("IM BODEN")
	if z.gelenk > .06: o.append("GELENK")
	if z.knick > .30: o.append("VERDREHT")
	if z.zit > 2.5: o.append("ZITTERT")
	if z.sprung > maxf(z.vmax / 60.0 * 1.4, .12): o.append("SPRUNG")
	if z.auf < 0.0 and not bild and float(a.get("sek", "9")) >= 9.0: o.append("STEHT NICHT AUF")
	return o
func _auswertung() -> void:
	if zeilen.size() < 5: return
	for q: String in ["a", "hoch", "vmax", "ruhe", "mruhe", "auf", "spin", "tief", "gelenk", "knick", "zit"]: var l := zeilen.map(func(z: Dictionary) -> float: return z[q]); l.sort(); print("   %-7s kleinster %.2f  Mitte %.2f  95%% %.2f  groesster %.2f" % [q, l[0], l[l.size() / 2], l[int(l.size() * .95)], l[-1]])
func _kamera(fa: Vector3, mo: Vector3, _was: Dictionary) -> void:
	var m := fa.lerp(mo, .35 if fa.distance_to(mo) < 9.0 else 0.0); var e := clampf(fa.distance_to(mo), 0.0, 9.0); m.y = maxf(m.y * .5, .5)
	if str(a.get("kam", "seite")) == "vorn": kam.global_position = m + Vector3(1.5, 1.6, -5.0 - e * .7)
	else: kam.global_position = m + Vector3(4.4 + e * .75, 1.5 + e * .12, 1.2)
	kam.look_at(m)
