extends SceneTree
## Wie nah kommt der Auspuff dem Fahrerbein? godot --headless --path . --script res://dev/bein_abstand.gd -- --bike=s51e [--arten=stock,sport,...] [--wer=leonie]
## Misst je Auspuff den kleinsten Abstand (mm) der Rohroberflaeche zu Ober-, Unterschenkel und Fuss (Bein als Kegel mit Stoff). Negativ = steckt im Bein.
class Halter extends Node3D:
	var rider: Node3D; var passenger: Node3D; var st = null; var remote := false
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {bike = "s51e", arten = "stock,sport,kurz,hoch,resonanz,titan", wer = "fahrer"}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for art: String in str(a.arten).split(","):
		var h := Halter.new(); root.add_child(h); var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); h.add_child(v); v.setup(str(a.bike), {parts = {auspuff = art}}); var f: Node3D = load("res://scripts/bike/rider.gd").new(); h.add_child(f); f.setup("fahrer", v); h.rider = f
		if str(a.wer) == "leonie": var l: Node3D = load("res://scripts/bike/rider.gd").new(); h.add_child(l); l.setup("leonie", v); h.passenger = l; l._auf = 1.0; f = l
		var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.contact_f = true; st.contact_r = true; st.engine_on = true; st.susp_f = .04; st.susp_r = .035; h.st = st; var zeile := "%-9s" % art
		for lage: Array in [["fahrt", 9.0, .3], ["stand", 0.0, 0.0]]:
			st.speed = lage[1]; st.throttle = lage[2]
			for i in 90: v.update_state(st, 1.0 / 60.0); h.rider.update_state(st, 1.0 / 60.0); (h.passenger.update_state(st, 1.0 / 60.0) if h.passenger else null)
			var netze: Array = v.model.find_children("auspuff__*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree() and not String(m.name).contains("flamme"))
			for g: Array in [["thigh_r", "calf_r", .082, .062, "Ober"], ["calf_r", "foot_r", .062, .047, "Unter"], ["foot_r", "ball_r", .045, .042, "Fuss"]]:
				if not f.bi.has(g[1]): continue
				var A: Vector3 = f.global_transform * f.P[f.bi[g[0]]]; var B: Vector3 = f.global_transform * f.P[f.bi[g[1]]]; var mind := 9.0; var wo := Vector3.ZERO
				for m: MeshInstance3D in netze:
					for s in m.mesh.get_surface_count():
						for p: Vector3 in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
							var q := m.global_transform * p; if g[4] == "Fuss" and q.y < v.marker("ik_foot_r" if str(a.wer) == "fahrer" else "ik_pass_foot_r").global_position.y + .012: continue
							var t := clampf((q - A).dot(B - A) / (B - A).length_squared(), 0.0, 1.0); var d := q.distance_to(A.lerp(B, t)) - lerpf(g[2], g[3], t)
							if d < mind: mind = d; wo = q
				zeile += "  %s %s %4d (%.2f %.2f %.2f)" % [lage[0], g[4], roundi(mind * 1000.0), wo.x, wo.y, wo.z]
		print(zeile, "  Platz ", f._platz_ist); h.queue_free(); await process_frame
	quit()
