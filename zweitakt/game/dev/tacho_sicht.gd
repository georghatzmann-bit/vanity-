extends SceneTree
## Sieht man den Tacho in der Lenker- und Helmansicht? godot --headless --path . --script res://dev/tacho_sicht.gd -- [--mopeds=s51,eride] [--teile=lenker~len_enduro+tacho~tac_digital | --lenker=alle] [--haltung=alle] [--kamera=/pfad/camera_rig.gd]
## Je Moped: wie viel vom Blatt selbst (Flaeche mit Zifferblatt oder Display) frei liegt, wer es verdeckt, Ober- und Unterkante im Bild (-1 = Bildrand unten) und die Hoehe des Horizonts.
## Fahrer = wie viel Prozent der Bildmitte Jacke, Arme oder Helm verdecken (100 = Auge steckt im Koerper). --haltung=alle prueft auch nach vorn gelehnt, Kurve, Lenker voll, Wheelie ...
const HALTUNG := {sitzt = {}, vorn = {body_z = -1.0}, vorn_bremst = {body_z = -1.0, brake_f = 1.0, throttle = 0.0}, hinten = {body_z = 1.0}, schnell = {speed = 25.0, throttle = 1.0}, schnell_vorn = {speed = 25.0, throttle = 1.0, body_z = -1.0}, steht = {speed = 0.0, throttle = 0.0}, kurve = {lean = .6, steer = .1, body_x = 1.0}, kurve_vorn = {lean = .6, steer = .1, body_x = 1.0, body_z = -1.0}, lenker_voll = {speed = 1.0, steer = .6}, wheelie = {pitch = .6, wheelie = true, contact_f = false, body_z = .6}}
class Halter extends Node3D:
	var rider: Node3D; var st = null; var remote := false; var visual: Node3D
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var g := root.get_node("Game"); g.settings = g.default_settings(); var a := {mopeds = "", teile = "", lenker = "", haltung = "", kamera = "res://scripts/camera/camera_rig.gd"}; var schlecht := 0
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var cg: Node = load(a.kamera).new(); root.add_child(cg)
	for m: String in (str(a.mopeds).split(",") if a.mopeds != "" else PackedStringArray(mopeds(g))):
		var t0 := {}; for t: String in str(a.teile).split("+", false): t0[t.get_slice("~", 0)] = t.get_slice("~", 1)
		for l: String in (lenker(g, m) if a.lenker != "" else [""]):
			var t := t0.duplicate(); if l != "": t.lenker = l
			var h := halter(root, g, m, t)
			for w: Array in [["lenker", "sitzt"], ["helm", "sitzt"]] if a.haltung == "" else HALTUNG.keys().map(func(x: String) -> Array: return ["lenker", x]):
				var art: String = w[0]; setzt(h, w[1]); var e := miss(h, cg, art); var f := fahrer(h, cg) if art == "lenker" else 0; var gut: bool = e.frei >= (90 if w[1] != "lenker_voll" else 70) and e.unten >= -1.0 and f <= 3; schlecht += int(not gut)
				print("%-9s %-12s %-7s %-12s Fahrer %3d %%  frei %3d %%  im Bild y %+.2f bis %+.2f  Horizont %+.2f  Auge (%.2f %.2f %.2f)  %s %s" % [m, l, art, w[1], f, e.frei, e.unten, e.oben, e.horizont, e.auge.x, e.auge.y, e.auge.z, "" if e.wer.is_empty() else e.wer, "" if gut else "<<<"])
			h.queue_free(); await process_frame
	print("%d Ansichten schlecht" % schlecht); quit(mini(schlecht, 100))
static func mopeds(g: Node) -> Array: return g.catalog.bikes.keys().filter(func(id: String) -> bool: return ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id))
static func lenker(g: Node, id: String) -> Array: return g.catalog.parts.filter(func(p: Dictionary) -> bool: return p.slot == "lenker" and id in p.get("fits", [])).map(func(p: Dictionary) -> String: return p.id)
static func halter(wo: Node, g: Node, id: String, teile: Dictionary) -> Halter:
	var h := Halter.new(); wo.add_child(h); var c: Dictionary = g.stock_config(id); c.parts.merge(teile, true); var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); h.add_child(v); v.setup(id, c); h.visual = v; var f: Node3D = load("res://scripts/bike/rider.gd").new(); h.add_child(f); f.setup("fahrer", v); h.rider = f
	setzt(h, "sitzt"); return h
static func setzt(h: Halter, haltung: String) -> void:
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); st.contact_f = true; st.contact_r = true; st.engine_on = true; st.elektro = str(h.visual.bike) == "eride"; st.speed = 12.0; st.throttle = .3; st.susp_f = .035; st.susp_r = .03; h.st = st
	for k: String in HALTUNG[haltung]: st.set(k, HALTUNG[haltung][k])
	for i in 90: h.visual.update_state(st, 1.0 / 60.0); h.rider.update_state(st, 1.0 / 60.0)
static func miss(h: Halter, cg: Node, art: String) -> Dictionary:
	var v := h.visual; var netze := []; var pkt: PackedVector3Array = []; var disp: Variant = v.anbau.mats.get("display") if v.anbau and v.anbau.get("mats") is Dictionary else null
	for n: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
		if not n.is_visible_in_tree() or n.mesh == null: continue
		netze.append([n.global_transform.affine_inverse(), n.mesh.generate_triangle_mesh(), n.name])
		for s in n.mesh.get_surface_count():
			var m := n.get_active_material(s); if m == null or m != v.mats.get("tacho") and m != disp: continue
			var ar := n.mesh.surface_get_arrays(s); var p: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX]
			for i in range(0, ix.size(), 3):
				for q: Vector3 in [Vector3(.34, .33, .33), Vector3(.8, .1, .1), Vector3(.1, .8, .1), Vector3(.1, .1, .8), Vector3(.45, .45, .1), Vector3(.1, .45, .45), Vector3(.45, .1, .45)]: pkt.append(n.global_transform * (p[ix[i]] * q.x + p[ix[i + 1]] * q.y + p[ix[i + 2]] * q.z))
	cg.bike = h; cg._skel = null; cg.mode = art; cg._neu = true
	for i in 90: cg.call("_" + art, Transform3D(), h.st, 1.0 / 60.0, 1.0 / 60.0); cg._neu = false
	var c: Camera3D = cg.cam; var ty := tan(deg_to_rad(c.fov * .5)); var inv := c.global_transform.affine_inverse(); var auge := c.global_position; var frei := 0; var e := {frei = 0, unten = 9.0, oben = -9.0, horizont = tan(-c.global_rotation.x) / ty, auge = auge, wer = {}}
	for p in pkt:
		var q := inv * p; var y := q.y / -q.z / ty; e.unten = minf(e.unten, y); e.oben = maxf(e.oben, y); var ziel := p + (auge - p).normalized() * .010; var zu := ""      # 10 mm vor dem Blatt: das eigene Glas zaehlt nicht
		for n: Array in netze:
			if n[1] and not (n[1] as TriangleMesh).intersect_segment(n[0] * auge, n[0] * ziel).is_empty(): zu = str(n[2]); break
		if zu == "": frei += 1
		else: e.wer[zu] = e.wer.get(zu, 0) + 1
	e.frei = frei * 100 / maxi(pkt.size(), 1); return e
## Nach miss(): Strahlen durch die Bildmitte gegen den Fahrer in seiner Haltung
static func fahrer(h: Halter, cg: Node) -> int:
	var netze := []; for n: MeshInstance3D in h.rider.find_children("*", "MeshInstance3D", true, false):
		if not n.is_visible_in_tree() or n.mesh == null: continue
		var sk := n.get_node_or_null(n.skeleton) as Skeleton3D if n.skin else null; var t := haut(n, sk) if sk else n.mesh.generate_triangle_mesh(); if t: netze.append([(sk if sk else n).global_transform.affine_inverse(), t])
	var c: Camera3D = cg.cam; var ty := tan(deg_to_rad(c.fov * .5)); var zu := 0; var o := c.global_position
	for iy in 14: for ix in 15:
		var z := c.global_transform * (Vector3((-.42 + .06 * ix) * ty * 1.778, (-.98 + .085 * iy) * ty, -1.0) * .9)
		for q: Array in netze: if not (q[1] as TriangleMesh).intersect_segment(q[0] * o, q[0] * z).is_empty(): zu += 1; break
	return zu * 100 / 210
## Netz des Fahrers in Haltung bringen, im Raum des Skeletts (das eingebaute Backen braucht eine Grafikkarte)
static func haut(n: MeshInstance3D, sk: Skeleton3D) -> TriangleMesh:
	var bm: Array[Transform3D] = []; var fl := PackedVector3Array()
	for i in n.skin.get_bind_count():
		var b := n.skin.get_bind_bone(i); if b < 0: b = sk.find_bone(n.skin.get_bind_name(i))
		bm.append(sk.get_bone_global_pose(b) * n.skin.get_bind_pose(i) if b >= 0 else Transform3D())
	for s in n.mesh.get_surface_count():
		var ar := n.mesh.surface_get_arrays(s); var vs: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]; var bo: PackedInt32Array = ar[Mesh.ARRAY_BONES]; var ge: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]; var w := bo.size() / maxi(vs.size(), 1); var p := PackedVector3Array(); p.resize(vs.size())
		for i in vs.size():
			var q := Vector3.ZERO
			for j in w: if ge[i * w + j] > .001: q += bm[bo[i * w + j]] * vs[i] * ge[i * w + j]
			p[i] = q
		if ar[Mesh.ARRAY_INDEX] == null: fl.append_array(p)
		else: for i: int in ar[Mesh.ARRAY_INDEX]: fl.append(p[i])
	var t := TriangleMesh.new(); return t if t.create_from_faces(fl) else null
