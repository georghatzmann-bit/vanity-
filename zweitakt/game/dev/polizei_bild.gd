extends SceneTree
## Bilder von Polizei und Beamten.
##   tools/run.sh 1280x720 --script res://dev/polizei_bild.gd -- --art=figur --bilder=vorn,hinten,kopf,schreiben --aus=/pfad/praefix [--hour=15]
##   ... --art=szene --szenen=/pfad/szenen.json --aus=/pfad/praefix        (Streife im Dorf, siehe _szene)
var a := {}; var cam: Camera3D
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	cam = Camera3D.new(); cam.near = .05; cam.far = 6000.0; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam
	if a.get("art", "figur") == "figur": await _figur()
	else: await _szene()
	quit()

func _knips(n: String, bilder := 8) -> void:
	for i in bilder: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%s.png" % [a.get("aus", "/tmp/polizei"), n]); print("Bild ", n)

func _figur() -> void:
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); root.get_node("Events").time_changed.emit(float(a.get("hour", 15.0)))
	var bo := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(60, 60); bo.mesh = pm; var m := StandardMaterial3D.new(); m.albedo_color = Color(.22, .22, .21); m.roughness = .9; bo.material_override = m; root.add_child(bo); bo.position.y = 200.0
	var f: Node3D = load("res://scripts/life/police_beamter.gd").new(); root.add_child(f); f.baue(null); f.stelle(Vector2.ZERO, Vector2(.25, -1)); f.set("_y", 200.0); f.process_mode = Node.PROCESS_MODE_ALWAYS
	var ziel := Node3D.new(); root.add_child(ziel); ziel.global_position = Vector3(.3, 200.2, -2.4)
	for n: String in str(a.get("bilder", "vorn,hinten,kopf")).split(","):
		var von := Vector3(1.0, 1.35, -3.0); var nach := Vector3(0, .98, 0); var fov := 42.0; f.tu("stehen"); f.ziel_blick = null; f.weg = PackedVector2Array(); f.stelle(Vector2.ZERO, Vector2(.25, -1))
		match n:
			"hinten": von = Vector3(-1.1, 1.4, 3.0)
			"seite": von = Vector3(3.2, 1.2, .2)
			"kopf": von = Vector3(.42, 1.74, -.95); nach = Vector3(0, 1.70, 0); fov = 32.0
			"brust": von = Vector3(.4, 1.5, -1.5); nach = Vector3(0, 1.32, 0); fov = 40.0
			"guertel": von = Vector3(.9, 1.15, -1.0); nach = Vector3(0, .98, 0); fov = 40.0
			"schreiben", "abriss", "gruss", "schauen", "zeigen", "kelle": f.tu(n); f.ziel_blick = ziel; von = Vector3(1.3, 1.5, -2.2); nach = Vector3(0, 1.15, 0)
			"schreibennah": f.tu("schreiben"); f.ziel_blick = ziel; von = Vector3(.55, 1.62, -1.15); nach = Vector3(0, 1.25, -.2); fov = 45.0
			"gehen", "gehen2", "gehen3": f.gehe(PackedVector2Array([Vector2(0, -9)])); von = Vector3(3.0, 1.2, -2.6); nach = Vector3(0, .95, -1.6)
			"sitz": f.stelle(Vector2.ZERO, Vector2(0, -1)); f.sitze("lenken"); f.global_position = Vector3(0, 200.45, 0); von = Vector3(2.2, 1.3, -1.2); nach = Vector3(0, .7, -.3)
			"sitzkelle": f.stelle(Vector2.ZERO, Vector2(0, -1)); f.sitze("beifahrer"); f.kelle_raus = 1.0; f.global_position = Vector3(0, 200.45, 0); von = Vector3(1.8, 1.3, -1.9); nach = Vector3(.2, .8, -.2)
		cam.fov = fov; cam.look_at_from_position(von + Vector3.UP * 200.0, nach + Vector3.UP * 200.0)
		var schritte := {gehen = 60, gehen2 = 67, gehen3 = 74, gruss = 40, zeigen = 50}.get(n, 50) as int
		for i in schritte: f._process(.033)
		await _knips(n, 5)
func _szene() -> void: pass
