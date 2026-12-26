extends SceneTree
## Doppelt liegende Flaechen suchen (sie flimmern beim Fahren). Schreibt alle nahen Netze eines Kartenstuecks als rohe Dreiecke, tools/pruef_flaechen.py rechnet:
##   cd game && godot --headless --path . --script res://dev/pruef_flaechen.gd -- --x0=-260 --x1=260 --z0=480 --z1=1000 --ziel=/pfad/ordner && python3 ../tools/pruef_flaechen.py /pfad/ordner
var a := {x0 = "-260", x1 = "260", z0 = "480", z1 = "1000", ziel = "/tmp"}; var aus: FileAccess; var farb: FileAccess; var namen: Array = []; var _n := 0
func _initialize() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var r := Rect2(float(a.x0), float(a.z0), float(a.x1) - float(a.x0), float(a.z1) - float(a.z0)); aus = FileAccess.open(str(a.ziel) + "/dreiecke.bin", FileAccess.WRITE); farb = FileAccess.open(str(a.ziel) + "/farben.bin", FileAccess.WRITE); var flur := ["gelaende", "strasse", "gehweg", "bordstein", "markierung", "stahl"]
	for c in range(int((r.position.x + 1536) / 128), int((r.end.x + 1536) / 128) + 1):
		for q in range(int((r.position.y + 2048) / 128), int((r.end.y + 2048) / 128) + 1):
			var m := ResourceLoader.load("res://baked/ground/t_%d_%d.res" % [c, q], "", ResourceLoader.CACHE_MODE_IGNORE) as ArrayMesh
			if m: for s in m.get_surface_count(): _netz(m, s, Transform3D(), "boden_" + str(flur[int(m.surface_get_name(s))]))
	for k in 4:
		for z in ResourceLoader.load("res://baked/buildings_nah%d.res" % k, "", ResourceLoader.CACHE_MODE_IGNORE).get_meta("zellen"):
			if not r.grow(40).has_point(Vector2(z.o.x, z.o.z)): continue
			for s in z.netz.get_surface_count(): _netz(z.netz, s, Transform3D(Basis(), z.o), "haus_%s_%s_%s" % [z.i, z.j, z.flaechen[s]])
	aus.close(); farb.close(); FileAccess.open(str(a.ziel) + "/namen.json", FileAccess.WRITE).store_string(JSON.stringify(namen)); print("%d Dreiecke, %d Netze" % [_n, namen.size()]); quit()
func _netz(m: ArrayMesh, s: int, x: Transform3D, n: String) -> void:
	var A := m.surface_get_arrays(s); var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var I: PackedInt32Array = A[Mesh.ARRAY_INDEX] if A[Mesh.ARRAY_INDEX] != null else PackedInt32Array(); var o := PackedVector3Array()
	V = x * V
	if I.is_empty(): o = V
	else:
		o.resize(I.size()); for i in I.size(): o[i] = V[I[i]]
	var C: PackedColorArray = A[Mesh.ARRAY_COLOR] if A[Mesh.ARRAY_COLOR] != null else PackedColorArray(); var F := PackedInt32Array(); F.resize(o.size() / 3)          # Farbe samt Schicht je Dreieck: gleiche Farben uebereinander sieht keiner
	if C.size(): for i in F.size(): F[i] = C[I[i * 3] if I.size() else i * 3].to_rgba32()
	farb.store_buffer(F.to_byte_array()); aus.store_buffer(o.to_byte_array()); namen.append([n, o.size() / 3]); _n += o.size() / 3
