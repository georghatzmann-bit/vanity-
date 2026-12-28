extends SceneTree
## Schreibt fuer ein Moped jedes sichtbare Netz (Weltlage) und fuer jedes Katalogteil, welche Netze dann zu sehen sind. Auswertung: blender/moped_stoss.py
##   godot --headless --path . --script res://dev/stoss_dump.gd -- --bike=s51 --out=/ordner [--nur=slot,slot]
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var id: String = a.get("bike", "s51"); var out: String = a.out; var nur: PackedStringArray = str(a.get("nur", "")).split(",", false); var g: Node = root.get_node("Game"); var mo: GDScript = load("res://scripts/bike/engine.gd")
	var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(v); var f := FileAccess.open("%s/%s.bin" % [out, id], FileAccess.WRITE); var netz := {}; var liste := []; var faelle := []; var pos := 0
	var c0: Dictionary = g.stock_config(id); var alle := [["serie", "", "", "", c0]]
	for p: Dictionary in g.catalog.parts:
		if not id in p.fits or not nur.is_empty() and not p.slot in nur: continue
		var c: Dictionary = c0.duplicate(true); for q: Dictionary in mo.missing(c, p.id): c.parts[q.slot] = q.id
		c.parts[p.slot] = p.id; alle.append([p.id, p.slot, str(p.get("visual", "")), str(p.get("wie", "")), c])
	for q: Array in alle:
		v.setup(id, q[4]); await process_frame; var inv: Transform3D = v.model.global_transform.affine_inverse(); var ids := []
		for n: MeshInstance3D in v.model.find_children("*", "MeshInstance3D", true, false):
			if not n.is_visible_in_tree() or n.mesh == null: continue
			var x := inv * n.global_transform; var pf := str(v.model.get_path_to(n)); var k := "%s|%d|%s" % [pf, n.mesh.get_rid().get_id(), x]
			if not netz.has(k):
				var fl: PackedVector3Array = x * n.mesh.get_faces(); netz[k] = liste.size(); liste.append([pf, pos, fl.size() / 3]); f.store_buffer(fl.to_byte_array()); pos += fl.size() / 3
			ids.append(netz[k])
		faelle.append([q[0], q[1], q[2], q[3], ids])
	f.close(); var j := FileAccess.open("%s/%s.json" % [out, id], FileAccess.WRITE); j.store_string(JSON.stringify({netze = liste, faelle = faelle})); j.close(); print("%s: %d Faelle, %d Netze, %d Dreiecke" % [id, faelle.size(), liste.size(), pos]); quit()
