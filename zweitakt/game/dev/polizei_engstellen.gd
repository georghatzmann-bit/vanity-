extends SceneTree
## Wo ragt im gebauten Spiel etwas auf die Fahrbahn, das die Karte nicht kennt? Quelle fuer ENGSTELLEN und VERBAUT in scripts/life/police_netz.gd
##   godot --headless --path . --script res://dev/polizei_engstellen.gd             ein Kasten in Wagengroesse faehrt jede Linie der Streife ab, soll: 0 Engstellen
##   ... -- --punkte                                                                 alle 50 cm quer ueber jede Fahrbahn: Punkte fuer ENGSTELLEN
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var game := root.get_node("Game"); game.fluechtig = true; game.settings = game.default_settings(); game.start_new(); game.fluechtig = true
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); welt.sys.ground.load_all_collision()
	for i in 3: await physics_frame
	var N: Script = load("res://scripts/life/police_netz.gd"); N.Kram.setup(welt.sys.get("props")); var netz: RefCounted = N.new(); netz.boden = welt.sys.ground
	if "--punkte" in OS.get_cmdline_user_args(): _punkte(welt, N, netz); return
	var geo := root.get_node("Geo"); var q := PhysicsShapeQueryParameters3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1.84, .8, 4.6); q.shape = b; q.collision_mask = 2; var ra := root.get_world_3d().direct_space_state; var gesehen := {}; var stellen := 0; var meter := 0; var blech := 0
	for r: Dictionary in geo.map.roads:
		if not netz._streife_darf(r): continue
		if range(r.p.size() - 1).any(func(i: int) -> bool: return not netz._kante.has((int(r.p[i]) << 24) | int(r.p[i + 1]))): continue          # verbautes Stueck darin: hier faehrt sie nie
		for rueck in 2:
			var ids := PackedInt64Array(); for x in r.p: ids.append(int(x))
			if rueck: ids.reverse()
			var l: RefCounted = netz.linie(ids, true); if l.n() < 8: continue
			for i in range(2, l.n() - 2):
				meter += 1; var m: Vector2 = l.p[i]; var h: Vector2 = l.richtung(i); q.transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Vector3(m.x, netz._y(m.x, m.y) + 1.0, m.y))
				var bl: bool = N.Kram.blech(m, h, 2.3, .92); if bl: blech += 1
				var t := ra.intersect_shape(q, 2); if t.is_empty() and not bl: continue
				var k := (m / 6.0).round(); if gesehen.has(k): continue
				gesehen[k] = 1; stellen += 1; var was := ""
				for x: Dictionary in t:
					var o: Node = x.collider; was += " %s<%s [%s]" % [o.name, o.get_parent().name, str(o.get_child(x.shape).shape if x.shape < o.get_child_count() and o.get_child(x.shape) is CollisionShape3D else "?")]
				var wd: Vector2 = N._wand_bei(m); print("  %s %s w %.1f  zaun %s  %s  Karte-Wand %.2f m" % [m.round(), r.get("n", "?"), r.w, bl, was, wd.distance_to(m) if wd != Vector2.INF else 99.0])
	print("ENGSTELLEN %d auf %d m, Blech %d m" % [stellen, meter, blech]); _netz(netz); quit()

## Haengt das Netz noch zusammen?
func _netz(netz: RefCounted) -> void:
	for a: AStar2D in [netz._a_j, netz._a_s]:
		var gruppen := []; var da := {}
		for k in a.get_point_ids():
			if da.has(k): continue
			var st := [k]; var n := 0; da[k] = 1
			while st.size():
				var x: int = st.pop_back(); n += 1
				for y in a.get_point_connections(x): if not da.has(y): da[y] = 1; st.append(y)
			gruppen.append(n)
		gruppen.sort(); gruppen.reverse(); print("NETZ %d Knoten, Gruppen %d, groesste %s" % [a.get_point_count(), gruppen.size(), gruppen.slice(0, 8)])

func _punkte(welt: Node3D, N: Script, netz: RefCounted) -> void:
	var geo := root.get_node("Geo"); var q := PhysicsShapeQueryParameters3D.new(); var b := BoxShape3D.new(); b.size = Vector3(.3, .8, .3); q.shape = b; q.collision_mask = 2; var ra := root.get_world_3d().direct_space_state; var da := {}; var zahl := 0
	for r: Dictionary in geo.map.roads:
		if not netz._streife_darf(r): continue
		var hb := float(r.w) * .5
		for i in r.p.size() - 1:
			var st: PackedVector2Array = N.stueck(int(r.p[i]), int(r.p[i + 1]))
			for j in st.size() - 1:
				var d := st[j + 1] - st[j]; var le := d.length(); if le < .05: continue
				var h := d / le; var n := Vector2(-h.y, h.x); var s := 0.0
				while s <= le:
					var x := -hb
					while x <= hb + .01:
						var m := ((st[j] + h * s + n * x) * 2.0).round() * .5; x += .5
						if da.has(m): continue
						zahl += 1; q.transform = Transform3D(Basis(), Vector3(m.x, netz._y(m.x, m.y) + 1.0, m.y)); var t := ra.intersect_shape(q, 1); da[m] = not t.is_empty()
						if da[m]: print("P %.1f %.1f %s %s<%s" % [m.x, m.y, r.get("n", "?"), t[0].collider.name, t[0].collider.get_parent().name])
					s += .5
	print("FERTIG ", zahl); quit()
