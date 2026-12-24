extends SceneTree
## Sieht man den Tacho in der Lenker- und Helmansicht? godot --headless --path . --script res://dev/tacho_sicht.gd -- [--mopeds=s51,schwalbe]
## Je Moped: Lage der Scheibe im Bild (x, y von -1 bis 1, unten = -1) und wie viel davon frei liegt (Strahlen gegen das ganze Moped mit Fahrer-Lenker)
class Halter extends Node3D:
	var rider: Node3D; var passenger: Node3D; var st = null; var remote := false; var visual: Node3D; var has_passenger := false
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {mopeds = "s51,schwalbe,s50,s51e,star,habicht,sr50"}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cg: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(cg)
	for m: String in str(a.mopeds).split(","):
		var h := Halter.new(); root.add_child(h); var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); h.add_child(v); v.setup(m, {}); h.visual = v; var f: Node3D = load("res://scripts/bike/rider.gd").new(); h.add_child(f); f.setup("fahrer", v); h.rider = f
		var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.contact_f = true; st.contact_r = true; st.engine_on = true; st.speed = 12.0; st.throttle = .3; st.susp_f = .035; st.susp_r = .03; h.st = st
		for i in 60: v.update_state(st, 1.0 / 60.0); f.update_state(st, 1.0 / 60.0)
		var netze := []; for n: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false): if n.is_visible_in_tree() and n.mesh: netze.append([n.global_transform.affine_inverse(), n.mesh.generate_triangle_mesh(), n.name])
		var t: Transform3D = v.marker("speedo").global_transform; cg.bike = h; cg._skel = null
		for art: String in ["lenker", "helm"]:
			cg.mode = art; cg._neu = true
			for i in 90: cg.call("_" + art, Transform3D(), st, 1.0 / 60.0, 1.0 / 60.0); cg._neu = false
			var c: Camera3D = cg.cam; var frei := 0; var n := 0; var wer := {}; var p := c.global_transform.affine_inverse() * t.origin; var ty := tan(deg_to_rad(c.fov * .5)); var nor := (c.global_position - t.origin).normalized(); var e1 := nor.cross(Vector3.UP).normalized(); var e2 := e1.cross(nor)
			for i in 24:
				var z := t.origin + (e1 * cos(i * 2.4) + e2 * sin(i * 2.4) * .6) * .024 * sqrt(i / 24.0) + nor * .012; var zu := ""
				for q: Array in netze:
					var r: Dictionary = q[1].intersect_segment(q[0] * c.global_position, q[0] * z) if q[1] else {}
					if not r.is_empty(): zu = str(q[2]); break
				n += 1; if zu == "": frei += 1
				else: wer[zu] = wer.get(zu, 0) + 1
			print("%-9s %-7s Bild x %+.2f y %+.2f  Abstand %.2f m  frei %3d %%  fov %.0f  Auge (%.2f %.2f %.2f) Tacho (%.2f %.2f %.2f)  %s" % [m, art, p.x / -p.z / ty / 1.78, p.y / -p.z / ty, p.length(), frei * 100 / n, c.fov, c.global_position.x, c.global_position.y, c.global_position.z, t.origin.x, t.origin.y, t.origin.z, wer])
		h.queue_free(); await process_frame
	quit()
