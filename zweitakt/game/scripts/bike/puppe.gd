extends Node3D
## STURZ-PUPPE: 13 Koerper mit echten Gewichten, Gelenke mit den Grenzen eines Menschen und MUSKELN (Motoren in den Gelenken, begrenzte Kraft in Nm).
## Kein nasser Sack und keine Gummipuppe: In der Luft rudert er und reisst vor dem Aufschlag die Arme vor den Kopf, beim Aufprall gibt der Koerper nach, beim Ueberschlagen macht er sich klein,
## beim Rutschen haelt er den Kopf hoch, die Spannung laesst nach, bis er liegt. Danach nimmt er die Lage ein, aus der er aufsteht (zufuss_gang.gd aus_puppe).
##   var p := Puppe.new(); p.los(rider, tempo, {w = Drehung in der Welt (rad/s), art = "highsider"|"rutscher"|"ueberschlag"|"lenker"|"wand"|"auto"|"landung"|"umgekippt"|..., moped = RigidBody3D})
##   p.koerper: [Becken, Brust, Kopf, Oberarm l, Unterarm l, Oberarm r, Unterarm r, Oberschenkel l, Unterschenkel l, Oberschenkel r, Unterschenkel r, Fuss l, Fuss r] · p.liegt() · p.bauch() · p.ziel (Weltort oder INF: Mitspieler, dahin zieht es ihn beim Rutschen)
## ZAHLEN: Unfallforschung: bekleideter Koerper auf Asphalt bremst mit 0,66 bis 0,79 g (Searle), darum REIB .70. Maximale Muskelkraft eines Erwachsenen je Gelenk: KRAFT.
## Vorzeichen: Jolt/Godot zaehlt Gelenkwinkel und Motortempo andersherum als die Drehung des zweiten Koerpers gegen den ersten (nachgemessen), das steht nur in _gelenk() und _muskeln().
const REIB := .70
const FREI := 32                             ## Ebene der Puppe
const TEMPO_GLIED := 24.0                    ## rad/s: schneller dreht kein Glied
## Knochen, bis Knochen, Radius, Masse kg, Eltern, Gelenk
const GLIEDER := [
	["pelvis", "spine_02", .110, 12.0, -1, ""], ["spine_02", "neck_01", .115, 25.0, 0, "rumpf"], ["head", "", .135, 6.6, 1, "hals"],
	["upperarm_l", "lowerarm_l", .050, 2.2, 1, "schulter"], ["lowerarm_l", "middle_01_l", .042, 1.8, 3, "ellbogen"], ["upperarm_r", "lowerarm_r", .050, 2.2, 1, "schulter"], ["lowerarm_r", "middle_01_r", .042, 1.8, 5, "ellbogen"],
	["thigh_l", "calf_l", .074, 7.8, 0, "huefte"], ["calf_l", "foot_l", .055, 3.6, 7, "knie"], ["thigh_r", "calf_r", .074, 7.8, 0, "huefte"], ["calf_r", "foot_r", .055, 3.6, 9, "knie"],
	["foot_l", "ball_l", .045, 1.3, 8, "fuss"], ["foot_r", "ball_r", .045, 1.3, 10, "fuss"]]
const KRAFT := {rumpf = 190.0, hals = 42.0, schulter = 70.0, ellbogen = 48.0, huefte = 170.0, knie = 130.0, fuss = 45.0}
const SCHLAFF := {rumpf = 9.0, hals = 2.6, schulter = 2.6, ellbogen = 1.5, huefte = 6.0, knie = 3.5, fuss = 1.6}          ## Nm, die auch ein schlaffes Gelenk noch bremst
## Diese Glieder duerfen nicht durcheinander hindurch (Nummern oben)
const STOSSEN := [[4, 0], [4, 1], [4, 2], [4, 7], [4, 9], [4, 6], [6, 0], [6, 1], [6, 2], [6, 7], [6, 9], [7, 9], [8, 10], [8, 9], [10, 7], [11, 12], [11, 10], [12, 8]]
var r: Node3D; var koerper: Array[RigidBody3D] = []; var gelenke: Array[Generic6DOFJoint3D] = []; var art := ""; var ziel := Vector3.INF; var moped: RigidBody3D
var alter := 0.0; var spannung := .5; var getroffen := false; var aufprall := 0.0                  ## aufprall: Tempo des ersten Aufschlags am Boden (m/s), 0 = noch in der Luft
signal schlag(ort: Vector3, wucht: float)
var _ja: Array[Quaternion] = []; var _jb: Array[Quaternion] = []; var _rel0: Array[Quaternion] = []          ## Gelenkachsen im Eltern- und im Kindkoerper; Anfangshaltung
var _luft := 0.0; var _still := 0.0; var _v_alt := Vector3.ZERO; var _takt := 0.0; var _phase := 0.0; var _ruhig := false; var _hoch := 1.0; var _tg := 9.0; var _sq: PhysicsRayQueryParameters3D; var _p_alt: Array[Vector3] = []; var _ton_t := 0.0; var _v0 := 0.0; var _y0 := 0.0; var _seite := 0.0; var _ist: Array[Quaternion] = []
static var _posen := {}                      ## Bauplan -> Name -> 13 Drehungen gegen den Elternkoerper

func los(rider: Node3D, tempo: Vector3, plan := {}) -> void:
	r = rider; name = "Sturzpuppe"; art = str(plan.get("art", "")); moped = plan.get("moped"); top_level = true; process_physics_priority = 5
	var T: Transform3D = r.global_transform; var bq := T.basis.orthonormalized().get_rotation_quaternion(); r._fk(); var zR: Array[Quaternion] = r.R.duplicate(); var zP: PackedVector3Array = r.P.duplicate(); var zL: Array[Quaternion] = r.L.duplicate(); var zw: Vector3 = r.wurzel
	if not _posen.has(r.kind): _posen[r.kind] = _haltungen()
	var mitte: Array[Quaternion] = _posen[r.kind].mitte; _stelle(mitte); _bauen(T.origin + Vector3(0, 500, 0)); r.L = zL; r.wurzel = zw; r._fk()
	# in die echte Haltung setzen und mit dem eigenen Schwung loslassen
	for i in 13: var b: int = r.bi[GLIEDER[i][0]]; koerper[i].global_transform = Transform3D(Basis(bq * zR[b]), T * zP[b])
	var c := Vector3.ZERO; var m := 0.0
	for k in koerper: c += (k.global_transform * (k.get_child(0) as Node3D).position) * k.mass; m += k.mass
	c /= m; var w: Vector3 = plan.get("w", (Vector3.UP.cross(tempo) * .10).limit_length(2.5) + Vector3(randf_range(-.8, .8), randf_range(-.8, .8), randf_range(-.8, .8))); w = w.limit_length(11.0)
	for k in koerper: k.linear_velocity = tempo + w.cross(k.global_position - c); k.angular_velocity = w; k.reset_physics_interpolation(); _p_alt.append(k.global_position)
	for i in 13: _rel0.append(Quaternion.IDENTITY if i == 0 else koerper[GLIEDER[i][4]].global_basis.get_rotation_quaternion().inverse() * koerper[i].global_basis.get_rotation_quaternion())
	_ist = _rel0.duplicate(); _v_alt = koerper[1].linear_velocity; _v0 = tempo.length(); _y0 = c.y; _phase = randf() * TAU; _sq = PhysicsRayQueryParameters3D.new(); _sq.collision_mask = 3; _sq.hit_from_inside = false; _frei_machen()

# ================================================================ Bau
## Koerper und Gelenke in der Mittelstellung bauen (dort haben alle Gelenke den Winkel 0)
func _bauen(o: Vector3) -> void:
	var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var ko: Array = r.masse.get("kopf", [0, 0, 1.6]); var pm := PhysicsMaterial.new(); pm.friction = REIB; pm.bounce = .04
	for g: Array in GLIEDER:
		var i: int = bi[g[0]]; var k := RigidBody3D.new(); k.mass = g[3]; k.collision_layer = FREI; k.collision_mask = 1 | 2 | 4 | 8 | FREI; k.physics_material_override = pm; k.continuous_cd = true; k.can_sleep = true; k.max_contacts_reported = 2; k.contact_monitor = true
		k.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE; k.linear_damp = .02; k.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE; k.angular_damp = .12; k.set_meta("surface", "stoff")
		if g[1] == "": var sp := SphereShape3D.new(); sp.radius = g[2]; _form(k, sp, Vector3(ko[0], ko[2], -float(ko[1])) - rh[i], Basis())
		else:
			var d := rh[bi[g[1]]] - rh[i]; var cp := CapsuleShape3D.new(); cp.radius = g[2]; cp.height = maxf(d.length() + g[2] * .9, g[2] * 2.05); var y := d.normalized(); var x := y.cross(Vector3.BACK if absf(y.z) < .9 else Vector3.RIGHT).normalized(); _form(k, cp, d * .5 + (Vector3(0, -.035, 0) if str(g[0]).begins_with("foot") else Vector3.ZERO), Basis(x, y, x.cross(y)))
		add_child(k); k.global_transform = Transform3D(Basis(r.R[i]), r.P[i] + o); koerper.append(k)
	# Schultern und Huefte sind breit: So liegt er flach und rollt nicht wie ein Fass
	for q: Array in [[1, .085, .40, Vector3(0, rh[bi.upperarm_l].y - .02, -.01) - rh[bi.spine_02]], [0, .105, .34, Vector3(0, rh[bi.thigh_l].y, .0) - rh[bi.pelvis]]]:
		var cp := CapsuleShape3D.new(); cp.radius = q[1]; cp.height = q[2]; _form(koerper[q[0]], cp, q[3], Basis(Vector3.BACK, PI * .5))
	for a in 13:
		for b in range(a + 1, 13):
			if not [a, b] in STOSSEN and not [b, a] in STOSSEN: koerper[a].add_collision_exception_with(koerper[b])
	_ja.append(Quaternion.IDENTITY); _jb.append(Quaternion.IDENTITY)
	for n in range(1, 13):
		var g: Array = GLIEDER[n]; var i: int = bi[g[0]]; var s := str(g[0]).right(1); var li := s == "l"; var d: Vector3 = Vector3.UP if g[1] == "" else (r.P[bi[g[1]]] - r.P[i]).normalized()
		match str(g[5]):
			"rumpf": _gelenk(n, o, Vector3.UP, Vector3.RIGHT, [-.45, .45, -.95, .35, -.40, .40])
			"hals": _gelenk(n, o, Vector3.UP, Vector3.RIGHT, [-1.0, 1.0, -.75, .60, -.50, .50])
			"schulter": _gelenk(n, o, d, Vector3.RIGHT, [-1.2, 1.2, -1.35, 1.75, -.75 if not li else -1.35, 1.35 if not li else .75])
			"ellbogen": var ob: Vector3 = (r.P[i] - r.P[bi["upperarm_" + s]]).normalized(); var f := ob.angle_to(d); _gelenk(n, o, d, r.R[bi["upperarm_" + s]] * (r.rn["upperarm_" + s] as Vector3), [-1.2, 1.2, -(2.45 - f), f - .03, -.05, .05])
			"huefte": _gelenk(n, o, d, Vector3.RIGHT, [-.45, .45, -1.05, 1.30, -.75 if li else -.20, .20 if li else .75])
			"knie": _gelenk(n, o, d, Vector3.RIGHT, [-.12, .12, -1.25, 1.06, -.05, .05])
			"fuss": _gelenk(n, o, Vector3.FORWARD, Vector3.RIGHT, [-.15, .15, -.65, .35, -.12, .12])
func _form(k: RigidBody3D, s: Shape3D, p: Vector3, b: Basis) -> void: var c := CollisionShape3D.new(); c.shape = s; c.position = p; c.basis = b; k.add_child(c)
## x = Achse laengs des Glieds, y = Beugeachse. g = Grenzen der Drehung des Kindes gegen die Eltern: [Drall von, bis, Beugen von, bis, Seite von, bis]
func _gelenk(n: int, o: Vector3, x: Vector3, y: Vector3, g: Array) -> void:
	x = x.normalized(); y = (y - x * y.dot(x)).normalized(); var j := Generic6DOFJoint3D.new(); var i: int = r.bi[GLIEDER[n][0]]; add_child(j); j.global_transform = Transform3D(Basis(x, y, x.cross(y)), r.P[i] + o); j.exclude_nodes_from_collision = true
	for a in 3: var c: String = "xyz"[a]; j.set("angular_limit_%s/enabled" % c, true); j.set("angular_limit_%s/lower_angle" % c, -float(g[a * 2 + 1])); j.set("angular_limit_%s/upper_angle" % c, -float(g[a * 2])); j.set("angular_motor_%s/enabled" % c, true); j.set("angular_motor_%s/target_velocity" % c, 0.0); j.set("angular_motor_%s/force_limit" % c, SCHLAFF[GLIEDER[n][5]])
	var ka := koerper[GLIEDER[n][4]]; var kb := koerper[n]; j.node_a = j.get_path_to(ka); j.node_b = j.get_path_to(kb); gelenke.append(j); var q := j.global_basis.get_rotation_quaternion(); _ja.append(ka.global_basis.get_rotation_quaternion().inverse() * q); _jb.append(kb.global_basis.get_rotation_quaternion().inverse() * q)
	j.set_meta("la", ka.global_transform.affine_inverse() * j.global_position); j.set_meta("lb", kb.global_transform.affine_inverse() * j.global_position)

# ================================================================ Haltungen
## Haltung aus 13 Drehungen in die Knochen des Fahrers schreiben (nur zum Bauen)
func _stelle(h: Array[Quaternion]) -> void:
	for i in r.L.size(): r.L[i] = Quaternion.IDENTITY
	r.wurzel = Vector3.ZERO; var bi: Dictionary = r.bi; r.L[0] = Quaternion.IDENTITY; r.L[bi.spine_02] = h[1]; r.L[bi.head] = h[2]
	for n in range(3, 13): r.L[bi[GLIEDER[n][0]]] = h[n]
	r._fk()
## r = rechts, vorn = -Z. beug > 0 = Rumpf nach vorn, hk = Kopf hoch, haende gegen die Brust (Figur aufrecht), Beine: [Huefte beugen, spreizen, Knie beugen, Fuss strecken]
func _haltung(beug: float, hk: float, hl: Vector3, hr: Vector3, pol: Vector3, bl: Array, br: Array) -> Array[Quaternion]:
	var h: Array[Quaternion] = []; h.resize(13); h.fill(Quaternion.IDENTITY); h[1] = Quaternion(Vector3.RIGHT, -beug); h[2] = Quaternion(Vector3.RIGHT, hk)
	for i in r.L.size(): r.L[i] = Quaternion.IDENTITY
	r.wurzel = Vector3.ZERO; r._fk(); var bi: Dictionary = r.bi
	for s: String in ["l", "r"]:
		var u: int = bi["upperarm_" + s]; var lo: int = bi["lowerarm_" + s]; var p := pol; if s == "l": p.x = -p.x
		r._ik(u, lo, bi["hand_" + s], hl if s == "l" else hr, p, r.rn["upperarm_" + s], r.laenge["upperarm_" + s]); var o := 3 if s == "l" else 5; h[o] = r.R[u]; h[o + 1] = (r.R[u] as Quaternion).inverse() * r.R[lo]
		var b: Array = bl if s == "l" else br; var n := 7 if s == "l" else 9; h[n] = Quaternion(Vector3.BACK, float(b[1]) * (-1.0 if s == "l" else 1.0)) * Quaternion(Vector3.RIGHT, b[0]); h[n + 1] = Quaternion(Vector3.RIGHT, -float(b[2])); h[11 if s == "l" else 12] = Quaternion(Vector3.RIGHT, -float(b[3]))
	return h
func _haltungen() -> Dictionary:
	var v := func(x: float, y: float, z: float) -> Array: return [Vector3(-x, y, z), Vector3(x, y, z)]
	var o := {}; var q: Array
	q = v.call(.30, 1.30, -.40); o.mitte = _haltung(0.0, 0.0, q[0], q[1], Vector3(.7, -.7, .2), [.75, .12, 1.10, 0.0], [.75, .12, 1.10, 0.0])
	q = v.call(.42, 1.50, -.46); o.flug = _haltung(.10, .25, q[0], q[1], Vector3(.8, -.5, .3), [.55, .22, .75, .3], [.35, .20, .95, .3])          # rudert, Beine weg vom Koerper
	q = v.call(.13, 1.74, -.24); o.schutz = _haltung(.42, -.35, q[0], q[1], Vector3(.45, -.55, -.8), [1.05, .14, 1.35, .2], [.90, .14, 1.25, .2])          # Haende vor den Helm, Knie an den Bauch
	q = v.call(.10, 1.62, -.30); o.klein = _haltung(.60, -.45, q[0], q[1], Vector3(.35, -.8, -.5), [1.45, .10, 1.75, .3], [1.35, .10, 1.65, .3])          # macht sich klein beim Ueberschlagen
	q = v.call(.52, 1.20, -.16); o.ruecken = _haltung(.28, -.45, q[0], q[1], Vector3(.6, -.4, .8), [.45, .20, .70, .2], [.30, .20, .50, .2])          # auf dem Ruecken rutschen: Kopf hoch, Arme zur Seite
	q = v.call(.34, 1.62, -.40); o.bauch = _haltung(-.12, .40, q[0], q[1], Vector3(.9, -.3, .1), [.05, .18, .25, .5], [.12, .20, .40, .5])          # auf dem Bauch: Haende vorn, Kopf hoch
	q = v.call(.36, 1.02, -.12); o.locker = _haltung(.06, -.05, q[0], q[1], Vector3(.6, -.2, .9), [.18, .12, .30, .4], [.10, .12, .20, .4]); return o
## Alle Drehungen zwischen zwei Haltungen
static func _misch(a: Array[Quaternion], b: Array[Quaternion], k: float) -> Array[Quaternion]:
	if k <= 0.0: return a.duplicate()
	if k >= 1.0: return b.duplicate()
	var o: Array[Quaternion] = []; for i in 13: o.append(a[i].slerp(b[i], k))
	return o

# ================================================================ Lauf
func liegt() -> bool: return _still > .25
## Liegt er eher auf dem Bauch?
func bauch() -> bool: return koerper[1].global_basis.z.y > 0.0
func tempo() -> Vector3: return koerper[0].linear_velocity.lerp(koerper[1].linear_velocity, .6)
func _physics_process(dt: float) -> void:
	if koerper.size() < 13 or not is_instance_valid(koerper[0]): return
	alter += dt; var be := koerper[0]; var br := koerper[1]; var v := tempo(); var sp := v.length(); var dreh := br.angular_velocity.length(); _waechter(dt)
	var kontakt := false
	for i: int in [0, 1, 2, 7, 9]: var z := PhysicsServer3D.body_get_direct_state(koerper[i].get_rid()); if z and z.get_contact_count() > 0: kontakt = true; break
	var stoss := (br.linear_velocity - _v_alt - Vector3.DOWN * 9.81 * dt).length(); _v_alt = br.linear_velocity; _luft = 0.0 if kontakt else _luft + dt; _ton_t -= dt
	if stoss > 1.6 and alter > .05:
		spannung = minf(spannung, lerpf(.30, .08, clampf(stoss / 7.0, 0.0, 1.0)))
		if _ton_t <= 0.0: _ton_t = .22; schlag.emit(br.global_position, stoss)
	if kontakt and not getroffen: getroffen = true; aufprall = maxf(stoss, .1)
	_still = _still + dt if sp < .32 and dreh < .9 and kontakt else 0.0
	if _ruhig: if _still <= 0.0: _ruhig = false
	else:
		var h: Dictionary = _posen[r.kind]; var soll: Array[Quaternion]; var s := .3; var hand := 0.0
		_boden_nah(be.global_position, v)
		if _luft > .10 or not getroffen:                                          # fliegt
			var tritt: Array[Quaternion] = (h.flug as Array[Quaternion]).duplicate(); _takt += dt
			for q: Array in [[7, 0.0], [9, PI]]: var p := _phase + _takt * TAU * 1.5 + float(q[1]); tritt[q[0]] = tritt[q[0]] * Quaternion(Vector3.RIGHT, sin(p) * .42); tritt[int(q[0]) + 1] = tritt[int(q[0]) + 1] * Quaternion(Vector3.RIGHT, sin(p + 1.2) * .40)
			for q: Array in [[3, 0.0], [5, PI]]: tritt[q[0]] = Quaternion(Vector3.RIGHT, sin(_phase + _takt * TAU * 1.2 + float(q[1])) * .35) * tritt[q[0]]
			soll = _misch(tritt, h.schutz, 1.0 - smoothstep(.14, .42, _tg)); s = .42; hand = 1.0 - smoothstep(.03, .14, alter) if not getroffen else 0.0
		elif dreh > 3.2 and sp > 1.0: soll = _misch(h.schutz, h.klein, smoothstep(3.5, 8.0, dreh)); s = .30
		elif sp > 1.1: var auf := br.global_basis.z.y; soll = _misch(h.ruecken, h.bauch, smoothstep(-.35, .35, auf)); s = lerpf(.10, .24, smoothstep(1.0, 5.0, sp))
		else: soll = h.locker; s = .04
		if hand > 0.0: soll = _misch(soll, _rel0, hand)                          # die Haende lassen erst los
		spannung = move_toward(spannung, s, dt * (.9 if s > spannung else .55)); _muskeln(soll, spannung)
		if _still > .45: _ausruhen()
	if r.has_method("puppe_takt"): r.puppe_takt(dt)
## Motor jedes Gelenks: dreht zur Zielhaltung, hoechstens so stark wie die Muskeln bei dieser Spannung
func _muskeln(soll: Array[Quaternion], s: float) -> void:
	for n in range(1, 13):
		var a := koerper[GLIEDER[n][4]].global_basis.get_rotation_quaternion(); var b := koerper[n].global_basis.get_rotation_quaternion(); var ist := a.inverse() * b; _ist[n] = ist
		var q := _jb[n].inverse() * (ist.inverse() * soll[n]) * _jb[n]; if q.w < 0.0: q = -q
		var e := Vector3(q.x, q.y, q.z) * 2.0; var w := (e * 9.0).limit_length(9.0); var g: String = GLIEDER[n][5]; var m := maxf(float(KRAFT[g]) * s, SCHLAFF[g]); var j := gelenke[n - 1]
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w.x); j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w.y); j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -w.z)
		j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_FORCE_LIMIT, m); j.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_FORCE_LIMIT, m); j.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_FORCE_LIMIT, m)
## Liegt still: Motoren halten nur noch fest, die Koerper duerfen einschlafen
func _ausruhen() -> void:
	_ruhig = true
	for n in range(1, 13):
		var j := gelenke[n - 1]; for x: String in ["x", "y", "z"]: j.set("angular_motor_%s/target_velocity" % x, 0.0); j.set("angular_motor_%s/force_limit" % x, float(SCHLAFF[GLIEDER[n][5]]) * 1.5)
	for k in koerper: k.angular_damp = 3.0; k.linear_damp = 1.0
## Hoehe ueber dem Boden und Sekunden bis zum Aufschlag
func _boden_nah(p: Vector3, v: Vector3) -> void:
	_sq.from = p + Vector3.UP * .1; _sq.to = p - Vector3.UP * 9.0 + Vector3(v.x, 0, v.z) * .15; var t := get_world_3d().direct_space_state.intersect_ray(_sq); _hoch = maxf(p.y - t.position.y - .25, 0.0) if not t.is_empty() else 9.0; _tg = (v.y + sqrt(v.y * v.y + 19.62 * _hoch)) / 9.81
	if Vector2(v.x, v.z).length() > 2.5:                                         # oder bis zur Wand
		_sq.from = p; _sq.to = p + v * .4; _sq.collision_mask = 2 | 8; t = get_world_3d().direct_space_state.intersect_ray(_sq); _sq.collision_mask = 3; if not t.is_empty(): _tg = minf(_tg, p.distance_to(t.position) / v.length())

# ================================================================ Waechter
## Startet ein Glied schon in einer Wand (Arm am Lenker, Lenker an der Mauer), wird es an seine Schulter/Huefte zurueckgeholt
func _frei_machen() -> void: for n in range(1, 13): _davor(n)
## Glied n steckt hinter einer Wand, vor der der Rest steht: davor setzen, ohne Tempo in die Wand hinein
func _davor(n: int) -> bool:
	var k := koerper[n]; var e := koerper[GLIEDER[n][4]]; var m := k.global_transform * (k.get_child(0) as Node3D).position; var me := e.global_transform * (e.get_child(0) as Node3D).position; _sq.from = me; _sq.to = m; _sq.collision_mask = 3; var t := get_world_3d().direct_space_state.intersect_ray(_sq); if t.is_empty(): return false
	var no: Vector3 = t.normal; if (m - me).dot(no) > 0.0: return false
	var d: Vector3 = t.position + no * (float(GLIEDER[n][2]) + .01) - m; k.global_position += d; var vn := k.linear_velocity.dot(no); if vn < 0.0: k.linear_velocity -= no * vn
	return true
func _waechter(dt: float) -> void:
	# nichts fliegt schneller davon, als es kam; kein Glied kreiselt
	var vm := _v0 + 7.0 + maxf(0.0, alter - .5) * 6.0
	for i in 13:
		var k := koerper[i]; var x := k.global_position
		if not x.is_finite() or not k.linear_velocity.is_finite(): k.global_transform = Transform3D(Basis(), _p_alt[0] + Vector3.UP * .3); k.linear_velocity = Vector3.ZERO; k.angular_velocity = Vector3.ZERO; continue
		if k.linear_velocity.length() > vm: k.linear_velocity = k.linear_velocity.limit_length(vm)
		if k.angular_velocity.length() > TEMPO_GLIED: k.angular_velocity = k.angular_velocity.limit_length(TEMPO_GLIED)
	# Becken ist durch eine Wand oder den Boden gerutscht: zurueck
	var p := koerper[0].global_position; _sq.from = _p_alt[0]; _sq.to = p; _sq.collision_mask = 3
	if p.distance_squared_to(_p_alt[0]) > 1e-5:
		var t := get_world_3d().direct_space_state.intersect_ray(_sq)
		if not t.is_empty() and (p - _p_alt[0]).dot(t.normal) < 0.0:
			var d: Vector3 = t.position + t.normal * .12 - p
			for k in koerper: k.global_position += d; var vn: float = k.linear_velocity.dot(t.normal); if vn < 0.0: k.linear_velocity -= t.normal * vn * 1.05
	_p_alt[0] = koerper[0].global_position; _davor(1 + Engine.get_physics_frames() % 12); _davor(1 + (Engine.get_physics_frames() + 6) % 12)
	if ziel != Vector3.INF and getroffen: var z := ziel - koerper[0].global_position; z.y = 0.0; var zu := (z * 2.5).limit_length(4.0) * dt * 3.0; for k in koerper: k.linear_velocity += zu
