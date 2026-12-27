extends SceneTree
## Stehen Maxis Plaetze sicher neben der Fahrbahn? Echte Welt, ohne Bild. Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_freunde_ort.gd              prueft freund_maxi.gd ORTE (frei, eben, nicht auf der Fahrbahn, nicht im Haus, Strasse gleich daneben)
##   ... -- --suche [--zahl=60]    sucht neue Plaetze: rechts neben oeffentlichen Strassen, ohne Hindernis, weit weg von Kreuzungen und geparkten Autos
const Strecke := preload("res://scripts/jobs/strecke.gd")
var welt: Node3D; var geo: Node; var kam: Camera3D; var autos := {}
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	var arg := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.state = g.new_state(); g.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); g.world = welt; await welt.build(["ground", "buildings", "landmarks", "props", "nature"]); kam = Camera3D.new(); root.add_child(kam); kam.current = true
	for a: Array in geo.map.cars: var c := Vector2i(int(floor(a[0] / 8.0)), int(floor(a[1] / 8.0))); autos.get_or_add(c, []).append(Vector2(a[0], a[1]))
	if arg.has("suche"): await _suche(int(arg.get("zahl", "60"))); quit(); return
	var f := 0; var M: GDScript = load("res://scripts/life/freund_maxi.gd"); var n := 0
	for o: Array in M.ORTE:
		var e := await _pruefe(Vector2(o[0], o[1]), deg_to_rad(float(o[2])), true); n += 1; if e != "": f += 1
		print("  %s %-22s (%.1f, %.1f) %s" % ["OK    " if e == "" else "FEHLER", o[3], o[0], o[1], e])
	print("FREUNDE ORT: %d Plaetze, %d Fehler" % [n, f]); quit(f)
func _auto_nah(p: Vector2, r: float) -> bool:
	var c := Vector2i(int(floor(p.x / 8.0)), int(floor(p.y / 8.0)))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for a: Vector2 in autos.get(c + Vector2i(i, j), []): if a.distance_to(p) < r: return true
	return false
func _pruefe(p: Vector2, gier: float, genau: bool) -> String:
	kam.global_position = Vector3(p.x, geo.height(p.x, p.y) + 6.0, p.y)
	await physics_frame; await process_frame; welt.sys.ground.ensure_collision(kam.global_position, 20.0); for i in 14: await physics_frame
	var q: Dictionary = Strecke.naechste(p, 14.0, true); if q.is_empty(): return "keine Strasse"
	var b: float = float(geo.map.roads[q.road].w) * .5; if q.dist < b + .75: return "auf der Fahrbahn (%.2f von %.2f)" % [q.dist, b]
	if q.dist > b + 2.6: return "zu weit weg (%.2f von %.2f)" % [q.dist, b]
	if Strecke.im_haus(p, 1.6): return "am Haus"
	if _auto_nah(p, 4.2): return "geparktes Auto"
	var x := Basis(Vector3.UP, gier); var h: Array[float] = []; var raum := root.get_world_3d().direct_space_state
	for k: Vector2 in [Vector2.ZERO, Vector2(0, -.7), Vector2(0, .7), Vector2(-.7, .2), Vector2(.8, .2), Vector2(-1.4, 1.4), Vector2(-1.2, -1.4)]:
		var w: Vector3 = x * Vector3(k.x, 0, k.y); var t := raum.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x + w.x, geo.height(p.x, p.y) + 1.8, p.y + w.z), Vector3(p.x + w.x, geo.height(p.x, p.y) - 2.0, p.y + w.z), 3))
		if t.is_empty(): return "kein Boden"
		h.append(t.position.y)
	var lo: float = h.min(); var hi: float = h.max(); if hi - lo > .30: return "uneben (%.2f m)" % (hi - lo)
	if absf(h[1] - h[2]) > .10: return "zu steil (%.2f)" % absf(h[1] - h[2])
	var qu := PhysicsShapeQueryParameters3D.new(); var ka := BoxShape3D.new(); ka.size = Vector3(2.6, 1.5, 3.4); qu.shape = ka; qu.transform = Transform3D(x, Vector3(p.x, hi + 1.15, p.y) + x * Vector3(-.1, 0, 0)); qu.collision_mask = 0xFFFFFFFF
	var hit := raum.intersect_shape(qu, 2); if not hit.is_empty(): return "im Weg: " + str(hit[0].collider.name)
	if genau:                                                          # frei zur Strasse hin (losfahren)
		var qp: Vector2 = q.pos; var vo := Vector3(p.x, hi + .7, p.y); var na := Vector3(qp.x, hi + .7, qp.y); var t2 := raum.intersect_ray(PhysicsRayQueryParameters3D.create(vo, na, 0xFFFFFFFF)); if not t2.is_empty() and t2.position.distance_to(vo) > .1 and t2.collider.name != "ground": return "Weg zur Strasse zu: " + str(t2.collider.name)
	return ""
func _suche(zahl: int) -> void:
	Strecke.netz(); var roads: Array = geo.map.roads; var gut := []; var grund := {}; var gz := {}; for r: Dictionary in roads: for k: Variant in r.p: gz[int(k)] = gz.get(int(k), 0) + 1
	var l := []
	for ri in roads.size():
		var r: Dictionary = roads[ri]; if not r.k in ["residential", "tertiary", "secondary"] or int(r.get("b", 0)) != 0 or int(r.get("t", 0)) != 0 or int(r.get("pr", 0)) == 1: continue
		for sg in (r.p as Array).size() - 1:
			if not Strecke.im_netz(ri, sg): continue
			var t := Strecke.teil(ri, sg); if t.size() < 2 or t[0].distance_to(t[-1]) < 30.0: continue
			for f: float in [.35, .5, .65]:
				var a := t[0].lerp(t[-1], f); var q := Strecke.naechste(a, 6.0, true); if q.is_empty(): continue
				for s: float in [1.0, -1.0]: var d: Vector2 = q.dir * s; var re := Vector2(-d.y, d.x); l.append([q.pos + re * (float(r.w) * .5 + 1.05), d, str(r.get("n", r.get("r", ""))), r.k])
	seed(7); l.shuffle(); print("Kandidaten: ", l.size()); var z := 0; var zelle := {}
	for e: Array in l:
		var p: Vector2 = e[0]; if Strecke.im_haus(p, 1.6) or _auto_nah(p, 5.0): continue
		var kr := false; for k in range(-3, 4): var w: Dictionary = Strecke.naechste(p + (e[1] as Vector2) * k * 6.0, 9.0, true); if w.is_empty() or absf((w.dir as Vector2).dot(e[1])) < .9: kr = true; break
		if not kr: zelle.get_or_add(Vector2i((p / 320.0).floor()), []).append(e)
	print("Zellen: ", zelle.size()); var folge := zelle.keys(); folge.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * 1000 + a.y * (1 if a.x % 2 == 0 else -1) < b.x * 1000 + b.y * (1 if b.x % 2 == 0 else -1))
	for c: Vector2i in folge:
		var t0 := Time.get_ticks_msec(); var da := 0
		for e: Array in (zelle[c] as Array).slice(0, 5):
			var p: Vector2 = e[0]; z += 1; var gi := atan2(-(e[1] as Vector2).x, -(e[1] as Vector2).y); var er := await _pruefe(p, gi, true); if er != "": grund[er.left(12)] = grund.get(er.left(12), 0) + 1; continue
			gut.append([p, gi]); da += 1; print("  [%.1f, %.1f, %.0f, \"%s\"],   # %s" % [p.x, p.y, rad_to_deg(gi), e[2], e[3]]); if da >= 2: break
		print("   Zelle ", c, " ", Time.get_ticks_msec() - t0, " ms")
	print("gefunden ", gut.size(), " nach ", z, " ", grund)
