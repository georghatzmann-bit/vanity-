extends SceneTree
## Tastet das fertige Bodennetz auf dem Edeka-Parkplatz ab (1-m-Raster im Rahmen der Fassade) und schreibt blender/wz_edeka_boden.f32 fuer blender/wz_edeka_park.py.
## Nur noetig, wenn das Boden-Modul neu gebacken wurde: godot --headless --path game --script res://dev/shop_boden.gd
const S := Vector2(-178.19, 454.25)
const X := Vector2(-.2965093, -.95502996)
const Y := Vector2(-.95502996, .2965093)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["ground"])
	var g: Node = w.sys.ground; var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(-178, 60, 420); cam.make_current()
	for i in 20: await process_frame
	if g.has_method("flush"): g.flush()
	for i in 10: await physics_frame
	var ds := root.world_3d.direct_space_state; var F := PackedFloat32Array(); var n := 0
	for yi in range(-50, 31):
		for xi in range(-26, 127):
			var p := S + X * xi + Y * yi; var h := ds.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 90, p.y), Vector3(p.x, -20, p.y), 1)); F.append(h.position.y if h else -999.0); n += 1 if h else 0
	if n < F.size(): print("FEHLER: nur ", n, " von ", F.size(), " Treffern, nichts geschrieben"); quit(1); return
	FileAccess.open(ProjectSettings.globalize_path("res://") + "../blender/wz_edeka_boden.f32", FileAccess.WRITE).store_buffer(F.to_byte_array()); print("Bodenraster geschrieben: ", n); quit()
