extends SceneTree
## Steht das Moped vor der eigenen Garage wirklich frei und kann man losfahren? Echte Welt, echte Physik, ohne Bild. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_zuhause_welt.gd -- [--n=12] [--ab=0] [--laut]     nimmt jedes (Anzahl / n)-te Haus ab Nummer ab
##   ... -- --alle --teil=0/3     schiebt vor jedem Haus einen Kasten 3 m nach vorn und nennt, was im Weg steht: "ZU <Haus-Nr.> ..." (fuer tools/haeuser_zu.txt)
const Bike := preload("res://scripts/bike/bike.gd")
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	var arg := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); var geo := root.get_node("Geo"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state = g.new_state(); var Zh: GDScript = load("res://scripts/shop/zuhause.gd")
	var netz: RefCounted = load("res://scripts/life/netz.gd").new(); netz.laden(); load("res://scripts/bike/strassenblick.gd").quelle = netz
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); g.world = welt; await welt.build(["ground", "buildings", "landmarks", "props"]); if welt.sys.has("ground"): netz.boden = welt.sys.ground
	if arg.has("alle"): await _alle(arg, welt, geo, Zh); quit(); return
	var kam := Camera3D.new(); root.add_child(kam); kam.current = true; var b: RigidBody3D = Bike.new(); root.add_child(b); b.setup(g.stock_config("s51")); b.motor.auto = true; g.player = b
	var l: Array = Zh.liste(); var n := int(arg.get("n", "12")); var fehler := 0; var weit := 0.0
	for k in n:
		var h: Array = l[(int(arg.get("ab", "0")) + k * (l.size() / n)) % l.size()]; Zh.setze(int(h[0])); var p: Array = Zh.platz(); var o: Vector2 = p[0]; var y: float = geo.height(o.x, o.y); var grund := []
		kam.global_position = Vector3(o.x, y + 6.0, o.y); for i in 30: await physics_frame
		var hit: Dictionary = geo.ray_ground(root.get_world_3d(), o.x, o.y); y = hit.position.y if hit else y; b.teleport(Vector3(o.x, y + .05, o.y), p[1]); b.drive = {}
		for i in 60: await physics_frame
		var da := Vector2(b.global_position.x, b.global_position.z); if da.distance_to(o) > .45: grund.append("rutscht %.2f m weg" % da.distance_to(o))
		if b.global_basis.y.y < .93: grund.append("steht schief")
		if b.st.crashed: grund.append("liegt")
		if not welt.sys.landmarks.ort("zuhause").has("pos"): grund.append("keine Zone")
		var best := 0.0
		for i in 150:
			b.drive = {gas = .7}; kam.global_position = b.global_position + Vector3(0, 6, 0); await physics_frame; best = maxf(best, Vector2(b.global_position.x, b.global_position.z).distance_to(da)); if best > 3.0: break
		if best < 1.4: grund.append("kommt nur %.1f m weit" % best)
		weit += best; b.drive = {}; if grund.size(): fehler += 1
		if grund.size() or arg.has("laut"): print("  %s %s (%.1f, %.1f) %s %s" % ["FEHLER" if grund.size() else "OK", Zh.name_(), o.x, o.y, "Garage" if Zh.mit_garage() else "Stellplatz", ", ".join(grund)])
	print("ZUHAUSE: %d Haeuser, %d Fehler" % [n, fehler]); quit(mini(fehler, 100))

func _alle(arg: Dictionary, welt: Node3D, geo: Node, Zh: GDScript) -> void:
	var kam := Camera3D.new(); root.add_child(kam); kam.current = true; var l: Array = Zh.liste(); var te := str(arg.get("teil", "0/1")).split("/"); var zu := 0; var n := 0
	var m := l.duplicate(); m.sort_custom(func(a: Array, b: Array) -> bool: return Vector2i(int(a[1] / 90.0), int(a[2] / 90.0)) < Vector2i(int(b[1] / 90.0), int(b[2] / 90.0))); var von := m.size() * int(te[0]) / int(te[1]); var bis := m.size() * (int(te[0]) + 1) / int(te[1])          # Nachbarn hintereinander: die Welt laedt dann kaum nach
	var ka := BoxShape3D.new(); ka.size = Vector3(.7, .9, 1.7); var alt := Vector2.INF
	for h: Array in m.slice(von, bis):
		var p: Array = Zh.platz([], h); var o: Vector2 = p[0]; var y: float = geo.height(o.x, o.y); kam.global_position = Vector3(o.x, y + 6.0, o.y); for i in (24 if alt.distance_to(o) > 60.0 else 5): await physics_frame
		alt = o; n += 1; var raum := root.get_world_3d().direct_space_state; var hit: Dictionary = geo.ray_ground(root.get_world_3d(), o.x, o.y); y = hit.position.y if hit else y; var vor := Vector3(-sin(p[1]), 0, -cos(p[1])); var ziel: Dictionary = geo.ray_ground(root.get_world_3d(), o.x + vor.x * 3.0, o.y + vor.z * 3.0); var y2: float = ziel.position.y if ziel else y
		var q := PhysicsShapeQueryParameters3D.new(); q.shape = ka; q.transform = Transform3D(Basis(Vector3.UP, p[1]), Vector3(o.x, y + .85, o.y)); q.motion = vor * 3.0 + Vector3(0, y2 - y, 0); q.collision_mask = 0xFFFF
		var steht := raum.intersect_shape(q, 2); var weg := raum.cast_motion(q); if steht.is_empty() and weg[0] > .95 and absf(y2 - y) < .9: continue
		zu += 1; var was := ""; if steht.size(): was = "steht in " + str(steht[0].collider.get_path()).right(60)
		else: q.transform.origin += q.motion * weg[1]; q.motion = Vector3.ZERO; var r := raum.intersect_shape(q, 1); was = "nach %.1f m %s" % [weg[0] * 3.0, str(r[0].collider.get_path()).right(60) if r.size() else "Stufe %.2f" % (y2 - y)]
		print("ZU %d %s (%.1f, %.1f) %s" % [int(h[0]), h[3], o.x, o.y, was])
	print("ALLE: %d geprueft, %d zu" % [n, zu])
