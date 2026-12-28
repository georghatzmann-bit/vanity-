extends MultiMeshInstance3D
## LICHTHOF: der weiche Schein um Scheinwerfer und Ruecklichter bei Nacht. Autos aus dem Verkehr (life.verkehr.wagen) und alle Mopeds (Lampen der Gruppe "zt_lampe", bike_visual.gd).
## Ein Zeichenaufruf fuer alle, hoechstens MAX Scheine. Hell nur, wenn man in die Lampe hineinschaut. Aus, wenn sky.gd glanz aus ist (letzter Sparschritt von "niedrig").
const MAX := 48; const WEIT := 260.0
var an := true; var zahl := 0
func _init() -> void:
	name = "Lichthof"; var q := QuadMesh.new(); q.size = Vector2(2, 2); multimesh = MultiMesh.new(); multimesh.transform_format = MultiMesh.TRANSFORM_3D; multimesh.use_custom_data = true; multimesh.mesh = q; multimesh.instance_count = MAX; multimesh.visible_instance_count = 0
	var m := ShaderMaterial.new(); m.shader = load("res://shaders/licht_hof.gdshader"); material_override = m; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0); visible = false; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
func _punkt(p: Vector3, r: Vector3, k: Vector3, f: Color, gr: float) -> void:
	if zahl >= MAX: return
	var zk := k - p; var d := zk.length(); if d > WEIT or d < .6: return
	var s := smoothstep(.35, .985, r.dot(zk / d)) * smoothstep(.6, 5.0, d) * (1.0 - smoothstep(WEIT * .7, WEIT, d)); if s < .01: return
	multimesh.set_instance_transform(zahl, Transform3D(Basis(), p)); multimesh.set_instance_custom_data(zahl, Color(f.r * s, f.g * s, f.b * s, gr)); zahl += 1
func bild(cam: Camera3D, nacht: float) -> void:
	visible = an and nacht > .05; if not visible: return
	zahl = 0; var k := cam.global_position; var vorn := Color(1.0, .92, .78) * 1.5 * nacht; var rot := Color(1.0, .05, .03) * .55 * nacht
	for l: Node in get_tree().get_nodes_in_group("zt_lampe"):
		var s := l as SpotLight3D; if s and s.is_visible_in_tree(): var f := s.light_color; _punkt(s.global_position, -s.global_basis.z.normalized(), k, Color(f.r, f.g, f.b) * 1.7 * nacht, .9)
	var life: Node = Game.world.sys.get("life") if Game.world and Game.world.get("sys") else null
	if life and life.get("verkehr"):
		for w in life.verkehr.wagen:
			if w.ab > WEIT or not (int(w.bits) & 1): continue
			var x: Transform3D = w.nah.global_transform if is_instance_valid(w.nah) else (w.ferne.global_transform if is_instance_valid(w.ferne) else w.xf); var li: Dictionary = w.info.get("licht", {}); var v: Array = li.get("schein", []); var h: Array = li.get("brems", []); if v.size() < 3 or h.size() < 3: continue
			var r := -x.basis.z.normalized()
			for i: float in [-1.0, 1.0]: _punkt(x * Vector3(float(v[0]) * i, v[1], v[2]), r, k, vorn, 1.0); _punkt(x * Vector3(float(h[0]) * i, h[1], h[2]), -r, k, rot * (2.2 if int(w.bits) & 2 else 1.0), .7)
	multimesh.visible_instance_count = zahl
