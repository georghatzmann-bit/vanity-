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
	if a.has("netz"): _box(Vector3(12, 5, 1), Vector3(340, 2.5, -30.5), Color(.72, .68, .60), Vector3.ZERO, "brick", 2)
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
		for i: int in (range(int(a.zufall)) if not a.has("nr") else Array(str(a.nr).split(",")).map(func(q: String) -> int: return int(q))): seed(saat * 1000 + i); rng.seed = saat * 1000 + i; await _sturz("zufall", i)
	else: for art: String in (ARTEN if str(a.get("art", "alle")) == "alle" else Array(str(a.art).split(","))): seed(saat); rng.seed = saat; await _sturz(art, 0)
	_auswertung(); print("\n%d Stuerze, %d Ausreisser" % [zahl, ausreisser]); quit(mini(ausreisser, 100))
func _licht() -> void:
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(.60, .68, .76); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, .95); env.ambient_light_energy = .7; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, -.7, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 26.0; w.add_child(so)
	kam = Camera3D.new(); kam.fov = 34.0; kam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; w.add_child(kam); kam.make_current()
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
	tief = minf(tief, (B * Vector3(0, 1.45, .1)).y - .14)          # auch der Kopf darf nicht im Boden anfangen
	var o := Vector3(b.global_position.x, b.global_position.y - tief + hoch, b.global_position.z); b._tele_x = Transform3D(B, o); b._tele = true; b.global_transform = b._tele_x; b.st.transform = b._tele_x; b.reset_physics_interpolation(); b._tick = 0; await physics_frame; b._tick = 0; await physics_frame      # _tick unter 20: beim Hinstellen zaehlt noch keine Beruehrung als Sturz (sonst faellt er mit 0 km/h herunter und das Moped faehrt allein weiter)
	b._tick = 30; b.linear_velocity = v; b.angular_velocity = dreh; b._v_set = v; b._w_set = dreh; b._v = v; b._w = dreh; b.st.velocity = v; for wh in [b.wf, b.wr]: wh.w = absf(v.dot(-b.global_basis.z)) / wh.R

## --rig: die echte Spielkamera laeuft mit. Gemessen wird, wie ruhig sie ist und ob der Fahrer im Bild bleibt
var rig: Node; var _rl: Array = []
class Welt extends Node3D: var sys := {}
class Grund extends Node3D:
	func ground_y(x: float, z: float, y := 5.0) -> float: var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y + 1.0, z), Vector3(x, y - 30.0, z), 1)); return h.position.y if not h.is_empty() else 0.0
func _rig_an() -> void:
	if not a.has("rig"): return
	if rig == null: var we := Welt.new(); we.sys.ground = Grund.new(); root.add_child(we); we.add_child(we.sys.ground); g.world = we; rig = load("res://scripts/camera/camera_rig.gd").new(); w.add_child(rig); rig.follow(b)
	g.player = b; g.fuss = f; rig.schnitt(); rig.cam.make_current(); _rl.clear()
func _rig_mess(t: float) -> void:
	if rig == null: return
	var c: Transform3D = rig.cam.global_transform; var r: Node3D = b.rider; var p: Vector3 = r.global_transform * (r.P[r.bi.spine_02] as Vector3); _rl.append([t, c.origin, c.basis.get_rotation_quaternion(), (-c.basis.z).angle_to(p - c.origin), c.origin.distance_to(p), b.global_position, f.zustand])
func _rig_aus(name_: String) -> void:
	if _rl.size() < 10: return
	var dreh := 0.0; var dt_ := 0.0; var ruck := 0.0; var rt := 0.0; var weg := 0.0; var wt := 0.0; var nah := 99.0; var fern := 0.0; var zitt := 0
	for i in range(8, _rl.size()):          # die ersten Bilder gehoeren noch dem Schnitt auf die Buehne
		var w1: float = (_rl[i][2] as Quaternion).angle_to(_rl[i - 1][2]) * 60.0; if w1 > dreh: dreh = w1; dt_ = _rl[i][0]
		var v1: Vector3 = (_rl[i][1] - _rl[i - 1][1]) * 60.0; var v0: Vector3 = (_rl[i - 1][1] - _rl[i - 2][1]) * 60.0; if v1.distance_to(v0) > ruck: ruck = v1.distance_to(v0); rt = _rl[i][0]
		if i > 3: var va: Vector3 = (_rl[i - 2][1] - _rl[i - 3][1]) * 60.0; if (v1 - v0).dot(v0 - va) < -.0025: zitt += 1
		if _rl[i][3] > weg: weg = _rl[i][3]; wt = _rl[i][0]
		nah = minf(nah, _rl[i][4]); fern = maxf(fern, _rl[i][4])
	print("   KAMERA %-12s dreht hoechstens %.0f Grad/s (bei %.2f s), Ruck %.2f m/s je Bild (bei %.2f s), Zittern %d Bilder, Fahrer hoechstens %.0f Grad neben der Mitte (bei %.2f s), Abstand %.1f..%.1f m" % [name_, rad_to_deg(dreh), dt_, ruck, rt, zitt, rad_to_deg(weg), wt, nah, fern])
## --netz: ein Mitspieler schaut zu (40 m daneben, 90 ms Leitung mit 40 ms Schwanken). Gleicher Weg wie im Spiel: Paket, Wiedergabe, mitfahrer.gd, mitfuss.gd
class Leitung extends Node:
	var ich := 1; var gastgeber := true; var post: Array = []; var jetzt := 0.0; var bytes := 0
	func an_alle(d: Dictionary, _sicher := false) -> void: bytes += var_to_bytes(d).size(); post.append([jetzt + 90.0 + randf() * 40.0, d])
	func _an(_wer: int, d: Dictionary, s := false) -> void: an_alle(d, s)
const NEBEN := Vector3(40, 0, 0)
var mit: Node3D; var lt: Leitung; var _np := 0.0; var _nl := {}
func _netz_an() -> void:
	if mit: return
	if g.world == null: var we := Welt.new(); we.sys.ground = Grund.new(); root.add_child(we); we.add_child(we.sys.ground); g.world = we
	var M: GDScript = load("res://scripts/net/mitfahrer.gd"); M.auch_ohne_bild = true; mit = M.new(); mit.probe_ms = 0.0; root.add_child(mit); mit.setup(2, "Freund", Color.RED, g.stock_config(str(a.get("bike", "s51")))); lt = Leitung.new(); root.add_child(lt); g.fuss = f; physics_frame.connect(_netz_takt)
func _netz_takt() -> void:
	var P: GDScript = load("res://scripts/net/paket.gd"); var F: GDScript = load("res://scripts/net/mitfuss.gd"); lt.jetzt += 1000.0 / 60.0; mit.probe_ms = lt.jetzt; _np -= 1.0 / 60.0
	if _np <= 0.0: _np += .04; lt.post.append([lt.jetzt + 90.0 + randf() * 40.0, P.packe(b.st, {}, int(lt.jetzt))])
	F.sende(lt, 1.0 / 60.0)
	var rest: Array = []
	for x: Array in lt.post:
		if x[0] > lt.jetzt: rest.append(x); continue
		if x[1] is PackedByteArray: var d: Dictionary = P.entpacke(x[1]); d.pos += NEBEN; mit.paket(d, lt.jetzt)
		else:
			var d: Dictionary = (x[1] as Dictionary).duplicate(); if d.has("x"): d.x += NEBEN.x
			F.an_spieler({knoten = mit}, F.sauber(d, 2))
	lt.post = rest
func _netz_mess(t: float) -> void:
	if mit == null or not is_instance_valid(mit.n) or mit.n.get("rider") == null: return
	var r: Node3D = mit.n.rider; var e: Node3D = b.rider; var p: Vector3 = r.global_transform * (r.P[0] as Vector3) - NEBEN; var o: Vector3 = e.global_transform * (e.P[0] as Vector3); var x := _nl
	if x.is_empty(): x.merge({an = -1.0, art = "", ab = 0.0, abmax = 0.0, lieg = -1.0, sp = 0.0, spt = 0.0, auf = -1.0, bytes = lt.bytes, tief = 0.0})
	if r._puppe and x.an < 0.0: x.an = t; x.art = r.puppe.art
	if x.an >= 0.0 and x.auf < 0.0 and not r._puppe: x.auf = t
	var ab := Vector2(p.x - o.x, p.z - o.z).length(); if x.an >= 0.0: x.ab = ab; if ab > x.abmax: x.abmax = ab; x.abt = t
	if e._puppe and e.puppe.liegt() and x.lieg < 0.0: x.lieg = ab
	var alle: PackedVector3Array = []; for q: String in KN: alle.append(r.global_transform * (r.P[r.bi[q]] as Vector3))
	if x.has("alt") and x.an >= 0.0: for i in alle.size(): var s := alle[i].distance_to(x.alt[i]); if s > x.sp: x.sp = s; x.spt = t; x.spw = KN[i]
	if a.has("zeig") and t < .5: print("%.3f puppe %s Becken %s Hand %s Moped %s crash %s echt %s" % [t, r._puppe, alle[0] - NEBEN, alle[12] - NEBEN, mit.st.transform.origin - NEBEN, mit.st.crashed, o])
	x.alt = alle; if x.an >= 0.0: for q in alle: x.tief = minf(x.tief, q.y)
func _netz_aus(name_: String) -> void:
	if _nl.is_empty(): return
	print("   MITSPIELER %-12s sieht den Sturz nach %.2f s als \"%s\", Abstand zum echten Ort hoechstens %.1f m (bei %.2f s), beim Liegen %.1f m, am Ende %.2f m, steht auf nach %.2f s, groesster Schritt je Bild %.2f m (%s bei %.2f s), tiefster Punkt %.2f m, dafuer %d Byte" % [name_, _nl.an, _nl.art, _nl.abmax, _nl.get("abt", 0.0), _nl.lieg, _nl.ab, _nl.auf, _nl.sp, _nl.get("spw", ""), _nl.spt, _nl.tief, lt.bytes - int(_nl.bytes)]); _nl.clear()
func _sturz(art: String, nr: int) -> void:
	if a.has("netz"): _netz_an()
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
			x += float(a.get("seit", "0"))                                      # --seit=1.8: nicht mittig, sondern an der Ecke vom Auto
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
	_rig_an(); _nl.clear(); was = {name = name_, v0 = (b._v if art != "stolpern" else Vector3(1, 0, -4)), art = str(b.crash.reason)}; await _verfolge(was)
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
	var r: Node3D = b.rider; var sek := float(a.get("sek", "9")); var n := int(sek * 60); var spur: Array = []; var p0 := Vector3.INF; var m0 := b.global_position; var hoch := 0.0; var vmax := 0.0; var ruhe := -1.0; var mruhe := -1.0; var gelenk := 0.0; var tief := 0.0; var zit := 0.0; var zit_n := 0; var auf := -1.0; var pv := {}; var mhoch := 0.0; var knick := 0.0; var vorher: PackedVector3Array = []; var sprung := 0.0; var pe := Vector3.ZERO; var spin := 0.0; var mende := m0; var liegt := 0; var v1 := Vector3.ZERO; var alt_v := {}; var bilder: Array[Image] = []; var zeiten: Array = []; var ruck_wo := ""; var spin_n := 0; var gel_n := 0; var alt_w := {}; var um := 0; var bspin := 0.0; var btief := 0.0; var btief_n := 0; var bspin_n := 0; _bd.clear()
	for z in str(a.get("zeiten", "0,.12,.25,.4,.55,.75,1.0,1.3,1.7,2.2,2.8,3.4,3.9,4.3,4.7,5.2")).split(","): zeiten.append(float(z))
	var k := 0; if bild: RenderingServer.render_loop_enabled = false
	for i in n:
		var t := i / 60.0; var ks: Array = r.puppe_koerper() if r.get("_puppe") else []; var o := b.global_transform; mhoch = maxf(mhoch, o.origin.y)
		var gp := PackedVector3Array()
		for s: String in KN: gp.append(r.global_transform * (r.P[r.bi[s]] as Vector3))
		if vorher.size():
			for j in gp.size(): var d := gp[j].distance_to(vorher[j]); if d > sprung and i > 1: sprung = d; ruck_wo = "%s@%.2f" % [KN[j], t]
		vorher = gp; _rig_mess(t); if mit: _netz_mess(t)
		_dw_alt = _moped_mess(t, ks, _dw_alt)
		if ks.size() == 13 and is_instance_valid(ks[0]):
			var c := Vector3.ZERO; var m := 0.0
			for q: RigidBody3D in ks: c += q.global_position * q.mass; m += q.mass
			c /= m; if p0 == Vector3.INF: p0 = c; v1 = ks[0].linear_velocity
			pe = c; hoch = maxf(hoch, c.y); var vm := 0.0
			for q: RigidBody3D in ks: vm = maxf(vm, q.linear_velocity.length()); spin = maxf(spin, q.angular_velocity.length()); spin_n += 1 if q.angular_velocity.length() > 26.0 else 0; if a.has("spin") and q.angular_velocity.length() > 26.0: print("   Glied %d %.2f s: %.0f rad/s" % [ks.find(q), t, q.angular_velocity.length()])
			vmax = maxf(vmax, vm)
			for q: RigidBody3D in ks: tief = minf(tief, _unter(q))
			for j: Joint3D in r.puppe.gelenke: var ka: Node3D = j.get_node(j.node_a); var kb: Node3D = j.get_node(j.node_b); gelenk = maxf(gelenk, (ka.global_transform * (j.get_meta("la", Vector3.ZERO) as Vector3)).distance_to(kb.global_transform * (j.get_meta("lb", Vector3.ZERO) as Vector3)) if j.has_meta("la") else 0.0)
			gel_n += 1 if gelenk > .05 and _gel_jetzt(r) > .05 else 0; var kn_ := _verdreht(r); if kn_ > knick: knick = kn_; if a.has("knick") and kn_ > .2: print("   Knick %.2f bei %.2f s: Arme/Beine %.2f, Hals %.0f Grad, Rumpf %.0f Grad" % [kn_, t, _kn_arm, rad_to_deg(_kn_hals), rad_to_deg(_kn_rumpf)])
			var bd := _bild_dreh(r); bspin = maxf(bspin, bd); bspin_n += 1 if bd > 30.0 else 0; var bt := _bild_tief(r); btief = minf(btief, bt); btief_n += 1 if bt < -.08 else 0; var lang: float = (ks[0] as RigidBody3D).linear_velocity.length()
			if lang < .45: liegt += 1
			else: liegt = 0; ruhe = -1.0
			if liegt == 12: ruhe = t - .2
			if ruhe >= 0.0:
				for q: RigidBody3D in ks:
					if t > ruhe + .5 and q.angular_velocity.length() > .5: if alt_w.has(q) and (alt_w[q] as Vector3).dot(q.angular_velocity) < -.2: um += 1
					alt_w[q] = q.angular_velocity
				zit = um
		elif auf < 0.0 and p0 != Vector3.INF: auf = t
		if b.linear_velocity.length() > .3 and not b.freeze: mruhe = -1.0
		elif mruhe < 0.0: mruhe = t
		mende = o.origin
		if a.has("spur"):
			var e := []; var bm := []
			for q in gp: e.append_array([snappedf(q.x, .001), snappedf(q.y, .001), snappedf(q.z, .001)])
			for q in [o.basis.x, o.basis.y, o.basis.z, o.origin]: bm.append_array([snappedf(q.x, .001), snappedf(q.y, .001), snappedf(q.z, .001)])
			spur.append({p = e, b = bm, z = f.zustand})
		if bild and k < zeiten.size() and t >= float(zeiten[k]) - .001: _kamera(gp[0], o.origin, was) if rig == null else rig.cam.make_current(); RenderingServer.render_loop_enabled = true; await RenderingServer.frame_post_draw; RenderingServer.render_loop_enabled = false; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bilder.append(im); k += 1; if a.has("einzeln"): im.save_png(str(a.out).replace("%", "%s_%02d" % [str(was.name), k])); print("   Bild %d bei %.2f s (%d s)" % [k, t, Time.get_ticks_msec() / 1000])
		if bild and k >= zeiten.size(): break
		if not bild and not a.has("spur") and auf >= 0.0 and mruhe >= 0.0 and t > auf + (.3 if mit == null else 1.4) and (absf(b.global_basis.x.y) > .7 or t > auf + 4.0): break      # ein Moped, das gerade noch umkippt, darf ausliegen
		await physics_frame
	if p0 == Vector3.INF: print("%-12s kein Fahrer" % was.name); return
	var wf_ := Vector2(pe.x - p0.x, pe.z - p0.z).length(); var wm := Vector2(mende.x - m0.x, mende.z - m0.z).length(); var vv := Vector2(v1.x, v1.z).length(); zahl += 1
	var z := {name = was.name, grund = was.art, mseite = absf(b.global_basis.x.y), v = vv, weite = wf_, a = vv * vv / maxf(2.0 * wf_, .01), moped = wm, hoch = hoch, mhoch = mhoch, vmax = vmax, ruhe = ruhe, mruhe = mruhe, auf = auf, spin = spin, tief = tief, gelenk = gelenk, knick = knick, zit = zit, sprung = sprung, wo = "%s spin%d gel%d b%.0f/%d f%.2f/%d" % [ruck_wo, spin_n, gel_n, bspin, bspin_n, btief, btief_n], gel_n = gel_n, spin_n = spin_n, bspin = bspin, btief = btief, btief_n = btief_n, bspin_n = bspin_n}; zeilen.append(z); var fe: Array[String] = _fehl(z)
	if fe.size(): ausreisser += 1
	_rig_aus(str(was.name)); _netz_aus(str(was.name))
	if zeilen.size() == 1: print("%-24s %-10s %5s %6s %5s %6s %5s %5s %5s %5s %5s %5s %5s %6s %5s %5s %5s %5s" % ["Sturz", "Grund", "v0", "weit", "a", "Moped", "hoch", "Mhoch", "vmax", "Ruhe", "Mruh", "auf", "spin", "tief", "Gel", "Knick", "Zit", "Sprng"])
	print("%-24s %-10s %5.1f %6.1f %5.1f %6.1f %5.2f %5.2f %5.1f %5.2f %5.2f %5.2f %5.1f %6.2f %5.2f %5.2f %5.2f %5.2f %s %s" % [z.name, z.grund, z.v, z.weite, z.a, z.moped, z.hoch, z.mhoch, z.vmax, z.ruhe, z.mruhe, z.auf, z.spin, z.tief, z.gelenk, z.knick, z.zit, z.sprung, z.wo, " ".join(fe)])
	print("   Moped dreht sich %.0f Grad im Kreis, hoechstens %.0f Grad/s, bis %.1f s. Fahrer steckt %.2f s im Moped, hoechstens %.0f cm %s" % [rad_to_deg(_mm.gier), rad_to_deg(_mm.wm), _mm.dreht, _mm.drin, _mm.tief * 100.0, "(%s bei %.2f s)" % [_mm.wer, _mm.drin_t] if _mm.tief > .05 else ""])
	if a.has("spur"): var fa := FileAccess.open(str(a.spur).path_join(str(was.name).replace("/", "_").replace(" ", "_") + ".json"), FileAccess.WRITE); fa.store_string(JSON.stringify(spur)); fa.close()
	if bilder.size():
		var iw := bilder[0].get_width(); var ih := bilder[0].get_height(); var sp := 4; var bogen := Image.create(iw * sp, ih * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
		for i in bilder.size(): bogen.blit_rect(bilder[i], Rect2i(0, 0, iw, ih), Vector2i(i % sp * iw, i / sp * ih))
		bogen.save_png(str(a.out).replace("%", str(was.name)))
## Moped: wie weit es sich nach dem Sturz noch im Kreis dreht (Grad um die Hochachse), wie lange es dreht, und wie lange Rumpf oder Kopf des Fahrers mitten im Moped stecken (Sekunden, tiefste Stelle in m). --takt = je 0,1 s eine Zeile
var _dw_alt := {}; var _mm := {}
func _moped_mess(t: float, ks: Array, alt: Dictionary) -> Dictionary:
	if t < .01: _mm = {gier = 0.0, dreht = 0.0, drin = 0.0, tief = 0.0, drin_t = 0.0, wm = 0.0}; alt = {}
	var w := b.angular_velocity; _mm.gier += absf(w.y) / 60.0; _mm.wm = maxf(_mm.wm, absf(w.y)); if absf(w.y) > .8: _mm.dreht = t
	var tief := 0.0; var wer := ""
	if ks.size() == 13 and is_instance_valid(ks[0]) and t > .35:
		for i: int in [0, 1, 2]:
			var k: RigidBody3D = ks[i]; var c: Vector3 = k.global_transform * (k.get_child(0) as Node3D).position; var rk: float = load("res://scripts/bike/puppe.gd").GLIEDER[i][2]
			for j in 5:
				var sh: CollisionShape3D = b._shapes[j]; var q: Vector3 = sh.global_transform.affine_inverse() * c; var d := 9.0
				if sh.shape is SphereShape3D: d = q.length() - sh.shape.radius
				elif sh.shape is CapsuleShape3D: var h: float = sh.shape.height * .5 - sh.shape.radius; d = Vector3(q.x, q.y - clampf(q.y, -h, h), q.z).length() - sh.shape.radius
				else: var e: Vector3 = q.abs() - (sh.shape as BoxShape3D).size * .5; d = e.max(Vector3.ZERO).length() + minf(maxf(e.x, maxf(e.y, e.z)), 0.0)
				if rk - d > tief: tief = rk - d; wer = "%s in Form %d" % [["Becken", "Brust", "Kopf"][i], j]
	if tief > .05: _mm.drin += 1.0 / 60.0; if tief > _mm.tief: _mm.tief = tief; _mm.drin_t = t; _mm.wer = wer
	if a.has("takt") and t < 4.0 and roundi(t * 60.0) % 6 == 0: print("   %.1f s Moped v %.1f gier %.1f w %.1f Nase %.0f Vorderrad %.2f Hinterrad %.2f liegt %.2f (%.1f, %.1f) %s | Fahrer drin %.2f %s %s" % [t, b.linear_velocity.length(), w.y, w.length(), rad_to_deg(asin(clampf(b.global_basis.z.y, -1, 1))), b._shapes[1].global_position.y - .43, b._shapes[2].global_position.y - .40, absf(b.global_basis.x.y), b.global_position.x, b.global_position.z, "beruehrt" if b.crash._touch > 0.0 else "", tief, wer, (ks[1] as RigidBody3D).global_position.snappedf(.1) if ks.size() == 13 and is_instance_valid(ks[1]) else ""])
	return alt
## Was man wirklich sieht: schnellste Drehung zwischen zwei Gliedern im Bild (rad/s) und wie tief Kopf, Haende oder Fuesse im Boden stecken
var _bd := {}
func _bild_dreh(r: Node3D) -> float:
	var m := 0.0
	for q: Array in [["upperarm_l", "lowerarm_l"], ["upperarm_r", "lowerarm_r"], ["thigh_l", "calf_l"], ["thigh_r", "calf_r"], ["spine_02", "head"], ["pelvis", "thigh_l"], ["pelvis", "thigh_r"], ["spine_02", "upperarm_l"], ["spine_02", "upperarm_r"]]:
		var x: Quaternion = r.R[r.bi[q[0]]].inverse() * r.R[r.bi[q[1]]]; if _bd.has(q[1]): m = maxf(m, (_bd[q[1]] as Quaternion).angle_to(x) * 60.0)
		_bd[q[1]] = x
	return m
func _bild_tief(r: Node3D) -> float:
	var m := 0.0; var sp := w.get_world_3d().direct_space_state; if r.puppe.koerper[1].linear_velocity.length() > 12.0: return 0.0
	for q: String in ["head", "hand_l", "hand_r", "foot_l", "foot_r", "lowerarm_l", "lowerarm_r", "calf_l", "calf_r"]:
		var p: Vector3 = r.global_transform * (r.P[r.bi[q]] as Vector3); var h := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * .6, p, 3)); if not h.is_empty() and h.normal.y > .7: m = minf(m, p.y - h.position.y)
	return m
func _gel_jetzt(r: Node3D) -> float:
	var e := 0.0
	for j: Joint3D in r.puppe.gelenke: e = maxf(e, ((j.get_node(j.node_a) as Node3D).global_transform * (j.get_meta("la") as Vector3)).distance_to((j.get_node(j.node_b) as Node3D).global_transform * (j.get_meta("lb") as Vector3)))
	return e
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
	var hb: Vector3 = R_[bi.spine_02] * Vector3.UP; var ho: Vector3 = R_[bi.head] * Vector3.UP; _kn_arm = s; _kn_hals = hb.angle_to(ho); _kn_rumpf = (R_[0] * Vector3.UP).angle_to(hb); s = maxf(s, _kn_hals - 1.15); s = maxf(s, _kn_rumpf - 1.0); return s
var _kn_arm := 0.0; var _kn_hals := 0.0; var _kn_rumpf := 0.0
func _fehl(z: Dictionary) -> Array[String]:
	var o: Array[String] = []
	if z.hoch > 4.0: o.append("ZU HOCH")
	if z.vmax > maxf(1.5 * z.v + 9.0, 12.0): o.append("ZU SCHNELL")
	if z.ruhe < 0.0 or z.ruhe > 3.5 + z.v / (.45 * 9.81): o.append("KEINE RUHE")      # so lange rutscht man bei 0,45 g wirklich, dazu Flug und Ausrollen
	if z.v < .5 and z.moped > 4.0: o.append("OHNE SCHWUNG")
	if z.btief < -.30 or z.btief_n > 12: o.append("FUSS IM BODEN")          # Bild: Kopf, Haende oder Fuesse
	if z.tief < -.12: o.append("IM BODEN")
	if z.gelenk > .30 or z.gel_n > 24: o.append("GELENK")           # nur im Rechner: das Bild haengt an den Drehungen, da klafft nichts (puppe.gezeigt). Mehr als 0,4 s waere trotzdem ein kaputtes Gelenk
	if z.bspin_n > 12 or z.spin_n > 30: o.append("GUMMI")          # im Bild ueber 30 rad/s zwischen zwei Gliedern laenger als 0,2 s (kein Glied dreht im Bild schneller als puppe.TEMPO_BILD = 24). spin_n = Takte ueber 26 rad/s im Rechner: gegen ein Auto mit 100 km/h schlagen Beine kurz so schnell wie beim Crashtest-Dummy
	if z.knick > .30: o.append("VERDREHT")
	if z.mruhe >= 0.0 and z.grund != "stolpern" and z.mseite < .6: o.append("MOPED STEHT")      # liegt nicht auf der Seite: Kopfstand, hochkant an der Wand
	if z.zit > 5: o.append("ZITTERT")
	if z.sprung > maxf(z.vmax / 60.0 * 1.4, .12): o.append("SPRUNG")
	if z.auf < 0.0 and not bild and float(a.get("sek", "9")) >= 9.0: o.append("STEHT NICHT AUF")
	return o
func _auswertung() -> void:
	if zeilen.size() < 5: return
	for q: String in ["a", "hoch", "vmax", "ruhe", "mruhe", "auf", "spin", "tief", "gelenk", "knick", "zit"]: var l := zeilen.map(func(z: Dictionary) -> float: return z[q]); l.sort(); print("   %-7s kleinster %.2f  Mitte %.2f  95%% %.2f  groesster %.2f" % [q, l[0], l[l.size() / 2], l[int(l.size() * .95)], l[-1]])
func _kamera(fa: Vector3, mo: Vector3, _was: Dictionary) -> void:
	var nah := fa.distance_to(mo) < 6.0; var m := fa.lerp(mo, .30 if nah else 0.0); var e := fa.distance_to(mo) if nah else .6; m.y = maxf(m.y * .5, .5)
	if str(a.get("kam", "seite")) == "vorn": kam.global_position = m + Vector3(1.5, 1.6, -5.0 - e * .7)
	else: kam.global_position = m + Vector3(4.4 + e * .75, 1.5 + e * .12, 1.2)
	kam.look_at(m)
