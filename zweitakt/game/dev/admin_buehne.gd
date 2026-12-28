extends SceneTree
## BUEHNE fuer die Admin-Wirkungen am Spieler (dev/test_admin_spieler.gd misst, dev/admin_spieler_studio.gd macht Bilder): Platte, Haus, Bruecke, eigenes Moped mit Fahrer, dazu ein Mitspieler 40 m daneben,
## der genau das bekommt, was ueber die Leitung geht (Paket, Wiedergabe, mitfahrer.gd, mitfuss.gd wie in dev/sturz_studio.gd). Kein ganzes Spiel.
const NEBEN := Vector3(40, 0, 0)
var g: Node; var w: Node3D; var b: RigidBody3D; var f: Node3D; var adm: Node3D; var a := {}; var bild := false; var kam: Camera3D; var mit: Node3D; var lt: Leitung; var netz: Netz; var _np := 0.0; var auto: AnimatableBody3D
class Welt extends Node3D: var sys := {}
class Grund extends Node3D:
	func ground_y(x: float, z: float, y := 5.0) -> float: var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, y + 1.0, z), Vector3(x, y - 60.0, z), 1)); return h.position.y if not h.is_empty() else 0.0
class Netz extends Node:
	var online := true; var ich := 1; var gastgeber := true; var players := {}
class Leitung extends Node:
	var ich := 1; var gastgeber := true; var post: Array = []; var jetzt := 0.0
	func an_alle(d: Dictionary, _sicher := false) -> void: post.append([jetzt + 70.0 + randf() * 40.0, d])
	func _an(_wer: int, d: Dictionary, s := false) -> void: an_alle(d, s)

func _initialize() -> void: _los.call_deferred()
func _box(gr: Vector3, p: Vector3, farbe: Color, surf := "asphalt", eb := 1) -> StaticBody3D:
	var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = gr; c.shape = x; s.add_child(c); s.position = p; s.collision_layer = eb; s.set_meta("surface", surf)
	if bild: var m := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = gr; m.mesh = bm; var st := StandardMaterial3D.new(); st.albedo_color = farbe; st.roughness = .9; m.material_override = st; s.add_child(m)
	w.add_child(s); return s
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	bild = a.has("out"); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.assist = .6; g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); if root.has_node("Geo"): root.get_node("Geo").free()
	var we := Welt.new(); we.sys.ground = Grund.new(); root.add_child(we); we.add_child(we.sys.ground); g.world = we; w = we; seed(int(a.get("saat", "1")))
	_box(Vector3(2400, 2, 2400), Vector3(0, -1, 0), Color(.34, .34, .35))
	_box(Vector3(24, 6, 8), Vector3(300, 3, -34), Color(.78, .74, .66), "brick", 2)                       # Haus, Vorderseite z = -30
	_box(Vector3(12, .6, 8), Vector3(200, 5.6, 0), Color(.6, .6, .6), "concrete", 2)                      # Bruecke, Unterseite 5,3 m
	if bild: _licht()
	if bild and not a.has("ohne_fx"): var fx: Node = load("res://scripts/fx/fx.gd").new(); we.sys.fx = fx; we.add_child(fx); fx.build(we)
	b = load("res://scripts/bike/bike.gd").new(); w.add_child(b); g.player = b; b.setup(g.stock_config(str(a.get("bike", "s51")))); f = load("res://scripts/bike/zufuss.gd").new(); w.add_child(f); f.verbinde(b); g.fuss = f
	auto = AnimatableBody3D.new(); auto.sync_to_physics = false; auto.collision_layer = 8; w.add_child(auto); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(1.8, 1.4, 4.2); c.shape = x; c.position.y = .75; auto.add_child(c); auto.position = Vector3(0, -50, 0)
	adm = load("res://scripts/fx/admin_spieler.gd").new(); w.add_child(adm); for i in 40: await physics_frame
	await _lauf(); quit(_ende())
func _lauf() -> void: pass
func _ende() -> int: return 0
func _licht() -> void:
	var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(.55, .68, .82); env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(.8, .85, .95); env.ambient_light_energy = .7; env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new(); we.environment = env; w.add_child(we); var so := DirectionalLight3D.new(); so.rotation = Vector3(-.95, -.7, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 40.0; w.add_child(so)
	kam = Camera3D.new(); kam.fov = 40.0; kam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; w.add_child(kam); kam.make_current()
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; var bm := BoxMesh.new(); bm.size = Vector3(.10, .006, 1.0); mm.mesh = bm; mm.instance_count = 240
	for i in 240: mm.set_instance_transform(i, Transform3D(Basis(), Vector3([1.8, 41.8, 301.8][i / 80], .004, 60.0 - (i % 80) * 2.0)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; w.add_child(mi)

# ---------------------------------------------------------------- Mitspieler
func netz_an() -> void:
	if mit: return
	var M: GDScript = load("res://scripts/net/mitfahrer.gd"); M.auch_ohne_bild = true; netz = Netz.new(); netz.add_to_group("net"); root.add_child(netz); lt = Leitung.new(); root.add_child(lt); mit_neu()
func mit_neu() -> void:                                    ## Er kommt (wieder) dazu: ganz neuer Knoten, Modell laedt erst noch
	if mit: mit.queue_free()
	mit = load("res://scripts/net/mitfahrer.gd").new(); mit.probe_ms = 0.0; root.add_child(mit); mit.setup(2, "Freund", Color.RED, g.stock_config(str(a.get("bike", "s51")))); netz.players = {1: {}, 2: {knoten = mit}}
func netz_takt() -> void:
	if mit == null: return
	var P: GDScript = load("res://scripts/net/paket.gd"); var F: GDScript = load("res://scripts/net/mitfuss.gd"); lt.jetzt += 1000.0 / 60.0; mit.probe_ms = lt.jetzt; _np -= 1.0 / 60.0
	if _np <= 0.0: _np += .04; lt.post.append([lt.jetzt + 70.0 + randf() * 40.0, P.packe(b.st, {}, int(lt.jetzt))])
	F.sende(lt, 1.0 / 60.0); var rest: Array = []
	for x: Array in lt.post:
		if x[0] > lt.jetzt: rest.append(x); continue
		if x[1] is PackedByteArray: var d: Dictionary = P.entpacke(x[1]); d.pos += NEBEN; mit.paket(d, lt.jetzt)
		else:
			var d: Dictionary = (x[1] as Dictionary).duplicate(); if d.has("x"): d.x += NEBEN.x
			F.an_spieler({knoten = mit}, F.sauber(d, 2))
	lt.post = rest

# ---------------------------------------------------------------- Handgriffe
func warte(sek: float, je := Callable()) -> void:
	for i in int(sek * 60.0): netz_takt(); await physics_frame; if je.is_valid(): je.call()
func befehl(id: String, ziel := 0, mehr := {}) -> void: adm.an(id, {id = id, ziel = ziel, wert = null, sek = 10.0, von = 2, same = 7, ort = b.global_position, bei = b.global_position}.merged(mehr, true))
func hin(p: Vector3, gier := 0.0) -> void:
	if f.zustand != f.Z.FAHREN: f.aufs_moped()
	b.crash.aufstehen(b); b.drive = {}; b.teleport(p, gier); b.set_input_enabled(true); await warte(.5)
func tempo(v: float) -> void:
	b._dv += -b.global_basis.z * v; for wh: Object in [b.wf, b.wr]: wh.w = v / wh.R
	var ga := 1; while ga < b.motor.gears.size() - 1 and v / b.wr.R * b.motor.gears[ga] * 9.55 > b.motor.n_peak * .85: ga += 1
	b.motor.gear = ga; b.motor.w = v / b.wr.R * b.motor.gears[ga]; await warte(.15)
func runter() -> void: f.absteigen(); await warte(2.0)
