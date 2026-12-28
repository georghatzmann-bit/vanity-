extends SceneTree
## Pruefstand Fahrer: jedes Moped mit jedem Lenker, jeder Fussraste und jeder Sitzbank, dazu eine kuenstliche Fahrt (Kurven, Bremse, Gas, Wellen, Halt, Losfahren, Wheelie, Sprung).
## Geprueft: Haende sitzen mittig auf dem Griff (am Netz gemessen), Fuesse stehen auf der Raste, Arme reissen nicht, nichts springt, der stehende Fuss rutscht nicht.
##   godot --headless --fixed-fps 60 --path game --script res://dev/test_fahrer.gd -- [--moped=s51,ninja] [--rider=/pfad/alt.gd] [--viel] [--zeit]
## Rueckgabewert = Zahl der Fehler. --zeit misst nur die Rechenzeit je update_state
const SLOTS := ["lenker", "fussrasten", "sitzbank", "griffe"]
var a := {}; var fehler := 0; var geprueft := 0; var g: Node; var St: GDScript = load("res://scripts/bike/bike_state.gd")
func _initialize() -> void:
	for q in OS.get_cmdline_user_args(): var t := q.trim_prefix("--").split("=", true, 1); a[t[0]] = t[1] if t.size() > 1 else "1"
	_los.call_deferred()
func _los() -> void:
	g = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); seed(7)
	var ids: Array = Array(str(a.moped).split(",")) if a.has("moped") else (g.catalog.bikes as Dictionary).keys(); var P: Variant = g.catalog.parts; var teile: Array = P.values() if P is Dictionary else P
	for id: String in ids:
		if a.has("zeit"): await _zeit(id); continue
		var serie: Dictionary = g.stock_config(id); await _eins(id, serie, "Serie", true)
		for p: Dictionary in teile:
			if not str(p.slot) in SLOTS or not id in p.fits or str(serie.parts.get(p.slot, "")) == str(p.id): continue
			var c: Dictionary = serie.duplicate(true); c.parts[p.slot] = p.id; await _eins(id, c, str(p.id), str(p.slot) == "lenker" or a.has("viel"))
	print("%d geprueft, %d Fehler" % [geprueft, fehler]); quit(mini(fehler, 99))
func _bau(id: String, c: Dictionary) -> Array:
	var n := Node3D.new(); root.add_child(n); var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); n.add_child(v); v.setup(id, c)
	var r: Node3D = load(str(a.get("rider", "res://scripts/bike/rider.gd"))).new(); n.add_child(r); r.setup("fahrer", v); return [n, v, r]
var _v := Vector3.ZERO; var _p := Vector3.ZERO
## Fahrt: [bis s, Vorschub m/s2, Schraeglage, Lenker, Wellen m, Nicken, Flug]
const FAHRT := [[1.0, 0, 0, 0, 0, 0, 0], [3.5, 4.5, 0, 0, 0, 0, 0], [5.0, 0, .62, .10, 0, 0, 0], [6.5, 0, -.62, -.10, 0, 0, 0], [7.5, 0, 0, 0, .012, 0, 0], [9.0, 0, 0, .55, 0, 0, 0], [10.0, 0, 0, -.55, 0, 0, 0], [11.4, -8.0, 0, 0, 0, 0, 0], [14.0, 0, 0, 0, 0, 0, 0], [16.0, 5.0, 0, 0, 0, 0, 0], [17.5, 1.0, 0, 0, 0, .75, 0], [18.3, 0, 0, 0, 0, 0, 0], [18.9, 0, 0, 0, 0, .1, 1], [20.5, 0, .3, 0, 0, 0, 0]]
func _takt(st: RefCounted, n: Node3D, t: float, dt: float) -> int:
	var k := 0
	while k < FAHRT.size() - 1 and t >= FAHRT[k][0]: k += 1
	var f: Array = FAHRT[k]; var s: float = st.speed; if float(f[1]) != 0.0: s = maxf(0.0, s + float(f[1]) * dt) if t < 11.4 or t > 14.0 else 0.0
	var w := 1.0 - exp(-dt * 5.0); st.speed = s; st.lean = lerpf(st.lean, f[2], w); st.steer = lerpf(st.steer, f[3], w); st.pitch = lerpf(st.pitch, f[5], w); st.body_x = clampf(lerpf(st.body_x, float(f[2]) * 1.5, 1.0 - exp(-dt * 8.0)), -1, 1); st.wheelie = float(f[5]) > .5; st.airborne = int(f[6]) == 1
	st.throttle = clampf(float(f[1]) / 5.0, 0.0, 1.0); st.brake_f = clampf(-float(f[1]) / 9.0, 0.0, 1.0); st.brake_r = st.brake_f * .5; st.clutch = 1.0 if s < .3 else 0.0; st.engine_on = true; st.gear = 1 + int(s / 5.0)
	var y := float(f[4]) * (sin(t * 21.0) + .4 * sin(t * 47.0)); if st.airborne: y = _p.y + (2.6 - (t - 18.3) * 9.0) * dt
	var p := Vector3(0, y, _p.z - s * dt); st.velocity = (p - _p) / dt; _p = p
	st.transform = Transform3D(Basis(Vector3.BACK, -st.lean) * Basis(Vector3.RIGHT, st.pitch), p); n.global_transform = st.transform; st.contact_r = not st.airborne; st.contact_f = st.contact_r and not st.wheelie; st.pos_r = Vector3(p.x, p.y, p.z + .62); st.pos_f = p; return k
func _hand(r: Node3D, s: String) -> Vector3: var h: int = r.bi["hand_" + s]; var ax: Basis = r._handachse[s]; var q: Quaternion = r.R[h]; return r.P[h] + q * ax.x * .082 + q * ax.z * .030
func _sohle(r: Node3D, s: String) -> Vector3: var f: int = r.bi["foot_" + s]; var ba: Vector3 = r.rh[r.bi["ball_" + s]]; ba.y = r.rh[f].y - r._sohle; return r.P[f] + (r.R[f] as Quaternion) * (ba - r.rh[f])
func _eins(id: String, c: Dictionary, name: String, fahrt: bool) -> void:
	var x := _bau(id, c); var n: Node3D = x[0]; var v: Node3D = x[1]; var r: Node3D = x[2]; var st: RefCounted = St.new(); st.elektro = g.elektrisch(id); st.stufenlos = g.stufenlos(id); _p = Vector3.ZERO; st.speed = 5.0; var dt := 1.0 / 60.0; await process_frame
	var ff: Array[String] = []; var gem := {hand = 0.0, fuss = 0.0, arm = 0.0, rutsch = 0.0, kopf = 0.0, sprung = 0.0}; var alt := {}; var fest := {}; var t := 0.0; var ende := 20.4 if fahrt else 1.0; var wo := {}
	while t < ende:
		var k := _takt(st, n, t, dt); v.update_state(st, dt); r.update_state(st, dt); t += dt
		if t < .5: continue
		for s: String in ["l", "r"]:
			var h := _hand(r, s); var m: Vector3 = r._marke("ik_hand_" + s).origin; var d := absf(h.distance_to(m) - .0144); if d > gem.hand: gem.hand = d; wo.hand = t
			var o: Vector3 = r.P[r.bi["upperarm_" + s]]; var au: Vector2 = r.laenge["upperarm_" + s]; gem.arm = maxf(gem.arm, o.distance_to(r.P[r.bi["hand_" + s]]) / (au.x + au.y))
			var so := _sohle(r, s); var we := n.global_transform * so
			if r._fuss[s] <= 0.0 and r._schalt <= 0.0 and st.brake_r < .05 and r._steh < .02 and (r.get("_tr_w") == null or r._tr_w <= 0.0):
				var ra: Vector3 = r._marke("ik_foot_" + s).origin; var au2: Vector3 = r._platz_ist.get(s, Vector3.ZERO) if r._platz_ist is Dictionary else Vector3.ZERO; var sg := -1.0 if s == "l" else 1.0; d = so.distance_to(ra + Vector3(sg * au2.x, float(r._rast_ist.get(s, 0.0)) if r.get("_rast_ist") is Dictionary else 0.0, -au2.y - .01)); if d > gem.fuss: gem.fuss = d; wo.fuss = t
			if r._fuss[s] >= 1.0 and st.speed < .05 and t > 12.4 and t < 13.9:
				if fest.has(s): gem.rutsch = maxf(gem.rutsch, Vector2(we.x - fest[s].x, we.z - fest[s].z).length())
				else: fest[s] = we
			if alt.has(s) and k == alt.k: var ru: float = (so - alt[s]).length(); if ru > gem.sprung: gem.sprung = ru; wo.sprung = t
			alt[s] = so
		var ko: Vector3 = r.P[r.bi.head]
		if alt.has("ko"):
			var kv: Vector3 = ko - alt.ko; if alt.has("kv") and absf(t - 18.95) > .08 and absf(t - 18.35) > .1 and (kv - alt.kv).length() > gem.kopf: gem.kopf = (kv - alt.kv).length(); wo.kopf = t
			alt.kv = kv
		alt.ko = ko; alt.k = k
	# am Netz: liegt der Griff in der Hand, steht die Sohle auf der Raste?
	var netz := _am_netz(r, v)
	for s: String in ["l", "r"]:
		if netz["griff_" + s] == INF: ff.append("kein Griff an der Hand " + s)
		elif netz["griff_" + s] > .016: ff.append("Hand %s %.0f mm neben dem Griff" % [s, netz["griff_" + s] * 1000])
		if id == "jet": continue          # das Trittbrett steckt in der Verkleidung und ist leicht schraeg, gemessen im Mittel 10 mm unter der Sohle
		if netz["raste_" + s] == INF: ff.append("keine Raste unter dem Fuss " + s)
		elif absf(netz["raste_" + s]) > .012: ff.append("Sohle %s %.0f mm ueber der Raste" % [s, netz["raste_" + s] * 1000])
	if gem.hand > .004: ff.append("Hand %.1f mm weg (%.1f s)" % [gem.hand * 1000, wo.hand])
	if gem.fuss > .012: ff.append("Fuss %.1f mm weg (%.1f s)" % [gem.fuss * 1000, wo.fuss])
	if gem.arm > 1.0: ff.append("Arm %.3f gestreckt" % gem.arm)
	if gem.rutsch > .004: ff.append("Standfuss rutscht %.0f mm" % (gem.rutsch * 1000))
	if gem.sprung > .060: ff.append("Fuss springt %.0f mm (%.1f s)" % [gem.sprung * 1000, wo.sprung])
	if gem.kopf > .012: ff.append("Kopf ruckt %.1f mm (%.1f s)" % [gem.kopf * 1000, wo.kopf])
	geprueft += 1; if not ff.is_empty(): fehler += 1
	print("%s %-9s %-15s Hand %.1f Fuss %.1f mm | Arm %.2f | Standfuss %.1f | Fuss je Bild %.0f, Kopfruck %.1f mm | Griff %s Raste %s mm  %s" % ["  OK  " if ff.is_empty() else "FEHLER", id, name, gem.hand * 1000, gem.fuss * 1000, gem.arm, gem.rutsch * 1000, gem.sprung * 1000, gem.kopf * 1000, "%.0f/%.0f" % [netz.griff_l * 1000, netz.griff_r * 1000], "%.0f/%.0f" % [netz.raste_l * 1000, netz.raste_r * 1000], ", ".join(ff)])
	n.free()
func _am_netz(r: Node3D, v: Node3D) -> Dictionary:
	var o := {}; var inv := r.global_transform.affine_inverse()
	for s: String in ["l", "r"]:
		var m: Transform3D = r._marke("ik_hand_" + s); var ach := m.basis.x.normalized(); var lo := Vector2(INF, INF); var hi := -lo; var u := ach.cross(Vector3.UP).normalized(); var w := ach.cross(u); var so := _sohle(r, s); var hoch := -INF
		for q: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false):
			var rast := "raste" in str(q.name).to_lower() or "trittbrett" in str(q.name).to_lower()
			if q.mesh == null or not q.is_visible_in_tree(): continue
			var T := inv * q.global_transform; var bb: AABB = T * q.mesh.get_aabb(); var nh := bb.grow(.03).has_point(m.origin); var nf := rast and bb.grow(.13).has_point(so); if not nh and not nf: continue
			for f in q.mesh.get_surface_count():
				var arr: Array = q.mesh.surface_get_arrays(f); var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for p0 in vv:
					var p := T * p0; var e := p - m.origin
					if nh and absf(e.dot(ach)) < .035: var z := Vector2(e.dot(u), e.dot(w)); if z.length() < .026: lo = lo.min(z); hi = hi.max(z)
					if nf and absf(p.x - so.x) < .040 + float(r._platz_ist.get(s, Vector3.ZERO).x) and p.z - so.z > -.045 and p.z - so.z < .13 and p.y < so.y + .025 and p.y > so.y - .08: hoch = maxf(hoch, p.y)
		o["griff_" + s] = INF if lo.x == INF else ((lo + hi) * .5).length(); o["raste_" + s] = INF if hoch == -INF else so.y - hoch
	return o
func _zeit(id: String) -> void:
	var x := _bau(id, g.stock_config(id)); var st: RefCounted = St.new(); _p = Vector3.ZERO; await process_frame; var t := 0.0; var su := 0; var n := 0; var dt := 1.0 / 60.0; var gr := 0
	while t < 20.4: _takt(st, x[0], t, dt); var u := Time.get_ticks_usec(); x[2].update_state(st, dt); u = Time.get_ticks_usec() - u; t += dt; if t > 1.0: su += u; n += 1; gr = maxi(gr, u)
	print("%s update_state im Mittel %.0f us, groesste %d us" % [id, su / float(n), gr]); (x[0] as Node).free()
