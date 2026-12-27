extends SceneTree
## Rechnet, wo man in der Altstadt um Rathaus und Schloss zu Fuss gehen kann (fuer Fabian und seinen Hund, scripts/life/freund_fabian.gd). Einmal vorab, nicht im Spiel:
##   godot --headless --path game --script res://dev/fabian_wege.gd -- <ausgabe.bin>
## Je Zelle (0,5 m) 8 Byte: frei fuer Mensch (0/1), frei fuer Hund, Untergrund (Nummer), Abstand zur Fahrlinie x 20 (255 = weit), Hoehe (float). Danach tools/fabian_wege.py (Runde, ruhige Ecken, data/fabian_wege.json)
const X0 := -200.0; const Z0 := 742.0; const NX := 500; const NZ := 560; const ZELLE := .5
const BODEN := ["asphalt", "cobble", "concrete", "grass", "gravel", "dirt", "forest", "metal"]
class Puppe extends Node3D:
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new()
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var g := root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); var m := Puppe.new(); root.add_child(m); g.player = m; m.global_position = Vector3(-60, 0, 890)
	var cam := Camera3D.new(); root.add_child(cam); cam.make_current(); var w: Node = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["ground", "buildings", "landmarks", "nature", "props"])
	var l: Node3D = load("res://scripts/life/life.gd").new(); l.bilder = false; l.nur = ["passanten", "parkend"]; w.add_child(l); await l.build(w); l.set_process(false); l.verkehr.set_process(false); l.verkehr.set_physics_process(false)
	for n: Node in [l.passanten, l.parkend]: n.set_process(false); n.set_physics_process(false)
	var bo: Node = w.sys.ground; var aus := StreamPeerBuffer.new(); aus.resize(NX * NZ * 8); var sp := root.get_viewport().get_world_3d().direct_space_state if root.get_viewport() is Viewport else null
	var q := PhysicsShapeQueryParameters3D.new(); var ka := CapsuleShape3D.new(); ka.radius = .30; ka.height = 1.30; q.shape = ka; q.collision_mask = 2 | 4; var q2 := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .22; q2.shape = ku; q2.collision_mask = 2 | 4
	var K := 80; var t0 := Time.get_ticks_msec()
	var autos: Array = []; for i in l.parkend.n: var o: Vector3 = l.parkend.ort[i]; if o.x < 2000.0: autos.append([Vector2(o.x, o.z), float(l.parkend.gier[i])])
	for bz in range(0, NZ, K): for bx in range(0, NX, K):
		var c := Vector3(X0 + (bx + K * .5) * ZELLE, 0, Z0 + (bz + K * .5) * ZELLE); c.y = bo.ground_y(c.x, c.z); m.global_position = c; m.st.transform = m.global_transform; cam.global_position = c + Vector3.UP * 3.0
		bo.ensure_collision(c, 60.0)
		for _i in 30: await physics_frame
		var nahe := autos.filter(func(a: Array) -> bool: return a[0].distance_to(Vector2(c.x, c.z)) < 40.0)
		sp = m.get_world_3d().direct_space_state
		for z in range(bz, mini(bz + K, NZ)): for x in range(bx, mini(bx + K, NX)):
			var p := Vector2(X0 + (x + .5) * ZELLE, Z0 + (z + .5) * ZELLE); var y: float = bo.ground_y(p.x, p.y); q.transform = Transform3D(Basis(), Vector3(p.x, y + .32 + .65, p.y)); q2.transform = Transform3D(Basis(), Vector3(p.x, y + .42, p.y))
			var frei := sp.intersect_shape(q, 1).is_empty(); var hund := sp.intersect_shape(q2, 1).is_empty()
			var dach := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 60.0, p.y), Vector3(p.x, y + .5, p.y), 2); var tr := sp.intersect_ray(dach); if not tr.is_empty() and float(tr.position.y) > y + 1.0 or l.verkehr.nz._drin(p): frei = false; hund = false          # unter einem Dach oder im Haus
			for a: Array in nahe:
				var d: Vector2 = p - a[0]; var h := Vector2(-sin(a[1]), -cos(a[1])); if absf(d.dot(h)) < 2.6 and absf(d.cross(h)) < 1.25: frei = false; hund = false; break
			var s: Dictionary = l.passanten._spur(p, 6.0); var i := (z * NX + x) * 8; aus.seek(i); aus.put_u8(1 if frei else 0); aus.put_u8(1 if hund else 0); aus.put_u8(maxi(0, BODEN.find(bo.surface(p.x, p.y)))); aus.put_u8(255 if s.is_empty() else clampi(int(float(s.d) * 20.0), 0, 254)); aus.put_float(y)
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE); f.store_buffer(aus.data_array); f.close(); print("Raster fertig in %.1f s, Autos %d" % [(Time.get_ticks_msec() - t0) * .001, autos.size()]); quit()
