extends RefCounted
## SKIZZE: ein Bild ohne Grafikkarte und ohne Render-Platz. Legt alle sichtbaren Netze samt Knochenlage ab, tools/skizze.c malt sie (flach beleuchtet, keine Texturen). Reicht, um Haltung, Haende und Durchdringen zu sehen.
##   var sk := preload("res://dev/skizze.gd").new(ordner)          (godot --headless)
##   sk.bild(baum, von, nach, fov)  je Bild          danach: tools/skizze.sh <ordner> <name.jpg> <spalten> [breite hoehe]
var o := ""; var n := 0; var da := {}; var farben := {}          ## farben: Teil des Knotenpfads -> Farbe, geht vor
const NAME := {koerper = "#d6a283", handschuhe = "#2f2a26", schuhe = "#23262b", sitzbank = "#26221f", reifen = "#1b1b1c", felgen = "#b9bcc0", wheel = "#8f9297", helm = "#d8cfae", jacke = "#3f5d8a", kapuze = "#3f5d8a", hose = "#39424f", kickstarter = "#d8d2c2", zylinder = "#7d8084", auspuff = "#a9adb2", kruemmer = "#a9adb2", swingarm = "#33363a", ground = "#6d7a62"}
func _init(ordner: String) -> void:
	o = ordner.trim_suffix("/") + "/"; DirAccess.make_dir_recursive_absolute(o); for f in DirAccess.get_files_at(o): if f.ends_with(".sz") or f.ends_with(".netz") or f.ends_with(".ppm"): DirAccess.remove_absolute(o + f)
func _netz(m: Mesh, s: int) -> String:
	var k := "%d_%d" % [m.get_rid().get_id(), s]; if da.has(k): return da[k]
	var a: Array = m.surface_get_arrays(s); if a.is_empty() or a[0] == null or (a[0] as PackedVector3Array).is_empty(): da[k] = ""; return ""
	var v: PackedVector3Array = a[0]; var ix: PackedInt32Array = a[12] if a[12] != null else PackedInt32Array(); if ix.is_empty(): ix.resize(v.size()); for i in v.size(): ix[i] = i
	var f := FileAccess.open(o + k + ".netz", FileAccess.WRITE); var kn: PackedInt32Array = PackedInt32Array(a[10]) if a[10] != null else PackedInt32Array(); var ge := PackedFloat32Array(a[11]) if a[11] != null else PackedFloat32Array(); var co: PackedColorArray = a[3] if a[3] != null and m.has_meta("bunt") else PackedColorArray()
	var je := kn.size() / v.size(); f.store_32(v.size()); f.store_32(ix.size()); f.store_32(je); f.store_32(1 if co.size() else 0); f.store_buffer(v.to_byte_array()); f.store_buffer(ix.to_byte_array()); if je: f.store_buffer(kn.to_byte_array()); f.store_buffer(ge.to_byte_array())
	if co.size(): f.store_buffer(co.to_byte_array())
	f.close(); da[k] = k + ".netz"; return da[k]
static func _m(t: Transform3D) -> String: return "%f %f %f %f %f %f %f %f %f %f %f %f" % [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]
func _farbe(k: Node, m: Material) -> Color:
	var pf := str(k.get_path()).to_lower(); for q: String in farben: if q.to_lower() in pf: var w: Variant = farben[q]; if w is Dictionary: for t: String in w: if str(k.name).begins_with(t): return Color(w[t])
	if m is BaseMaterial3D: return m.albedo_color
	for q: String in NAME: if str(k.name).to_lower().begins_with(q): return Color(NAME[q])
	return Color("#8a8f94")
func bild(baum: SceneTree, von: Vector3, nach: Vector3, fov := 35.0) -> void:
	var z := PackedStringArray(); var c := Transform3D(Basis(), von).looking_at(nach); z.append("K %s %f" % [_m(c.affine_inverse()), fov])
	for k: Node in baum.root.find_children("*", "GeometryInstance3D", true, false):
		if not (k as Node3D).is_visible_in_tree(): continue
		var ts: Array[Transform3D] = [k.global_transform]; var me: Mesh = null; var bo := ""
		if k is MeshInstance3D:
			me = k.mesh; if k.skin and k.get_node_or_null(k.skeleton):
				var sk: Skeleton3D = k.get_node(k.skeleton); var x := PackedStringArray(); for i in k.skin.get_bind_count(): var b: int = k.skin.get_bind_bone(i); b = sk.find_bone(k.skin.get_bind_name(i)) if b < 0 else b; x.append(_m(sk.global_transform * sk.get_bone_global_pose(b) * k.skin.get_bind_pose(i)))
				bo = "B %d %s" % [x.size(), " ".join(x)]
		elif k is MultiMeshInstance3D and k.multimesh: me = k.multimesh.mesh; ts.clear(); for i in (k.multimesh.instance_count if k.multimesh.visible_instance_count < 0 else k.multimesh.visible_instance_count): ts.append(k.global_transform * (k.get_parent().lagen[i] if "lagen" in k.get_parent() else k.multimesh.get_instance_transform(i)))
		if me == null or ts.is_empty() or not k.has_meta("boden") and ts[0].origin.distance_to(nach) > 14.0: continue
		if bo != "": z.append(bo)
		for s in me.get_surface_count():
			var f := _netz(me, s); if f == "": continue
			var fa := _farbe(k, k.get_active_material(s) if k is MeshInstance3D else (k.material_override if k.material_override else me.surface_get_material(s))); if fa.a < .25: continue
			for t in ts: z.append("N %s %d %f %f %f %s" % [f, 1 if bo != "" else 0, fa.r, fa.g, fa.b, _m(t)])
	var d := FileAccess.open(o + "%03d.sz" % n, FileAccess.WRITE); d.store_string("\n".join(z) + "\n"); d.close(); n += 1
