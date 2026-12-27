extends Node3D
## STURZ-PUPPE: 13 Koerper mit echten Gewichten, Gelenke mit den Grenzen eines Menschen und MUSKELN (Motoren in den Gelenken, begrenzte Kraft in Nm).
## Kein nasser Sack und keine Gummipuppe: In der Luft rudert er und reisst vor dem Aufschlag die Arme vor den Kopf, beim Aufprall gibt der Koerper nach, beim Ueberschlagen macht er sich klein,
## beim Rutschen haelt er den Kopf hoch, die Spannung laesst nach, bis er liegt. Danach nimmt er die Lage ein, aus der er aufsteht (zufuss_gang.gd aus_puppe).
##   var p := Puppe.new(); p.los(rider, tempo, {w = Drehung in der Welt (rad/s), art = "highsider"|"rutscher"|"ueberschlag"|"lenker"|"wand"|"auto"|"landung"|"umgekippt"|..., moped = RigidBody3D})
##   p.koerper: [Becken, Brust, Kopf, Oberarm l, Unterarm l, Oberarm r, Unterarm r, Oberschenkel l, Unterschenkel l, Oberschenkel r, Unterschenkel r, Fuss l, Fuss r] · p.liegt() · p.bauch() · p.ziel (Weltort oder INF: Mitspieler, dahin zieht es ihn beim Rutschen)
## ZAHLEN: Unfallforschung: bekleideter Koerper auf Asphalt bremst mit 0,66 bis 0,79 g (Searle), darum REIB .70. Maximale Muskelkraft eines Erwachsenen je Gelenk: KRAFT.
## Vorzeichen: Jolt/Godot zaehlt Gelenkwinkel und Motortempo andersherum als die Drehung des zweiten Koerpers gegen den ersten (nachgemessen), das steht nur in _gelenk() und _muskeln().
const REIB := .76
const REIB_GLIED := .50                      ## Haende, Unterschenkel, Fuesse, Helm: rutschen leichter, sonst reisst der Asphalt sie herum
const SCHWER := [0, 1, 7, 9]                 ## Becken, Brust, Oberschenkel tragen das Gewicht
const FREI := 32                             ## Ebene der Puppe
const TEMPO_BILD := 24.0; const LUFT := .02   ## Bild: schneller dreht kein Gelenk (rad/s), weiter ueber die Grenze (rad) geht keins
const TEMPO_GLIED := 17.0                    ## rad/s: schneller dreht kein Glied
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
var r: Node3D; var koerper: Array[RigidBody3D] = []; var gelenke: Array[Generic6DOFJoint3D] = []; var art := ""; var ziel := Vector3.INF; var ziel_v := Vector3.ZERO; var moped: RigidBody3D
var alter := 0.0; var spannung := .5; var getroffen := false; var aufprall := 0.0                  ## aufprall: Tempo des ersten Aufschlags am Boden (m/s), 0 = noch in der Luft
const GLEITEN := {rutscher = 6.0, umgekippt = 5.0, ueberschlag = 4.0, stolpern = 3.0}          ## 1/s: so schnell hoert das Ueberrollen beim Rutschen auf (uebrige Arten 1.2: sie ueberschlagen sich)
var _falt_t := 0.0; var _blech := false; var _kopfstand := false; var _haengt := false; var _haeng_t := 0.0; var _weg := Vector3.ZERO; var _vorn := Vector3.ZERO
signal schlag(ort: Vector3, wucht: float)
var _ja: Array[Quaternion] = []; var _jb: Array[Quaternion] = []; var _rel0: Array[Quaternion] = []          ## Gelenkachsen im Eltern- und im Kindkoerper; Anfangshaltung
var _am_moped: Array[RigidBody3D] = []          ## Glieder, die sich noch nicht vom Moped geloest haben (er sitzt ja mitten drin): so lange kein Zusammenstoss mit ihm
var _glatt := PhysicsMaterial.new(); var _grenze: Array[Array] = []; var _weit := {}; var _bild: Array[Quaternion] = []
var _luft := 0.0; var _still := 0.0; var _v_alt := Vector3.ZERO; var _takt := 0.0; var _phase := 0.0; var _ruhig := false; var _hoch := 1.0; var _tg := 9.0; var _sq: PhysicsRayQueryParameters3D; var _p_alt: Array[Vector3] = []; var _ton_t := 0.0; var _v0 := 0.0; var _y0 := 0.0; var _seite := 0.0; var _ist: Array[Quaternion] = []
static var _posen := {}                      ## Bauplan -> Name -> 13 Drehungen gegen den Elternkoerper

func los(rider: Node3D, tempo: Vector3, plan := {}) -> void:
	r = rider; name = "Sturzpuppe"; art = str(plan.get("art", "")); moped = plan.get("moped"); top_level = true; process_physics_priority = 5
	var T: Transform3D = r.global_transform; T.origin += plan.get("versatz", Vector3.ZERO) as Vector3; var bq := T.basis.orthonormalized().get_rotation_quaternion(); r._fk(); var zR: Array[Quaternion] = r.R.duplicate(); var zP: PackedVector3Array = r.P.duplicate(); var zL: Array[Quaternion] = r.L.duplicate(); var zw: Vector3 = r.wurzel
	if not _posen.has(r.kind): _posen[r.kind] = _haltungen()
	var mitte: Array[Quaternion] = _posen[r.kind].mitte; _stelle(mitte); _bauen(T.origin + Vector3(0, 500, 0)); r.L = zL; r.wurzel = zw; r._fk()
	# in die echte Haltung setzen und mit dem eigenen Schwung loslassen
	for i in 13: var b: int = r.bi[GLIEDER[i][0]]; koerper[i].global_transform = Transform3D(Basis(bq * zR[b]), T * zP[b])
	var c := Vector3.ZERO; var m := 0.0
	for k in koerper: c += (k.global_transform * (k.get_child(0) as Node3D).position) * k.mass; m += k.mass
	c /= m; var w: Vector3 = plan.get("w", (Vector3.UP.cross(tempo) * .10).limit_length(2.5) + Vector3(randf_range(-.8, .8), randf_range(-.8, .8), randf_range(-.8, .8))); w = w.limit_length(11.0)
	for k in koerper: k.linear_velocity = tempo + w.cross(k.global_position - c); k.angular_velocity = w; k.reset_physics_interpolation(); _p_alt.append(k.global_position)
	for i in 13: _rel0.append(Quaternion.IDENTITY if i == 0 else koerper[GLIEDER[i][4]].global_basis.get_rotation_quaternion().inverse() * koerper[i].global_basis.get_rotation_quaternion())
	_weiten(); _ist = _rel0.duplicate(); _v_alt = koerper[1].linear_velocity; _v0 = tempo.length(); _vorn = plan.get("vor", tempo); _y0 = c.y; _phase = randf() * TAU; _sq = PhysicsRayQueryParameters3D.new(); _sq.collision_mask = 3; _sq.hit_from_inside = false; _frei_machen()
	if moped: for k in koerper: k.add_collision_exception_with(moped); _am_moped.append(k)

# ================================================================ Bau
## Koerper und Gelenke in der Mittelstellung bauen (dort haben alle Gelenke den Winkel 0)
func _bauen(o: Vector3) -> void:
	var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var ko: Array = r.masse.get("kopf", [0, 0, 1.6]); var pm := PhysicsMaterial.new(); pm.friction = REIB; pm.bounce = .04
	_glatt.friction = REIB_GLIED; _glatt.bounce = .02; var n_ := -1
	for g: Array in GLIEDER:
		n_ += 1; var i: int = bi[g[0]]; var k := RigidBody3D.new(); k.mass = g[3]; k.inertia = Vector3.ONE * (.05 if g[1] == "" else maxf(float(g[3]) * maxf(rh[i].distance_squared_to(rh[bi[g[1]]]), .06) / 7.0, .045)); k.collision_layer = FREI; k.collision_mask = 1 | 2 | 4 | 8 | FREI; k.physics_material_override = pm if n_ in SCHWER else _glatt; k.continuous_cd = true; k.can_sleep = true; k.max_contacts_reported = 2; k.contact_monitor = true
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
	_grenze.append(g); _grenzen(j, g)
	for a in 3: var c: String = "xyz"[a]; j.set("angular_limit_%s/enabled" % c, true); j.set("angular_motor_%s/enabled" % c, true); j.set("angular_motor_%s/target_velocity" % c, 0.0); j.set("angular_motor_%s/force_limit" % c, SCHLAFF[GLIEDER[n][5]])
	var ka := koerper[GLIEDER[n][4]]; var kb := koerper[n]; j.node_a = j.get_path_to(ka); j.node_b = j.get_path_to(kb); gelenke.append(j); var q := j.global_basis.get_rotation_quaternion(); _ja.append(ka.global_basis.get_rotation_quaternion().inverse() * q); _jb.append(kb.global_basis.get_rotation_quaternion().inverse() * q)
	j.set_meta("la", ka.global_transform.affine_inverse() * j.global_position); j.set_meta("lb", kb.global_transform.affine_inverse() * j.global_position)

func _grenzen(j: Generic6DOFJoint3D, g: Array) -> void:
	for a in 3: var c: String = "xyz"[a]; j.set("angular_limit_%s/lower_angle" % c, -float(g[a * 2 + 1])); j.set("angular_limit_%s/upper_angle" % c, -float(g[a * 2]))
## Auf dem Moped sitzt mancher krummer, als die Gelenke hier duerfen (Kopf im Nacken beim Racer). Die Grenze faengt dort an, wo er gerade ist, und zieht sich in einer halben Sekunde zusammen: kein Ruck beim Loslassen
func _weiten() -> void:
	for n in range(1, 13):
		var q := _ja[n].inverse() * _rel0[n] * _jb[n]; if q.w < 0.0: q = -q
		var tw := 2.0 * atan2(q.x, q.w); var sw := q * Quaternion(Vector3.RIGHT, tw).inverse(); var ist := [tw, 2.0 * atan2(sw.y, sw.w), 2.0 * atan2(sw.z, sw.w)]; var g: Array = _grenze[n - 1]; var zu := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]; var ja := false
		for a in 3:
			var e: float = ist[a]; if e < float(g[a * 2]) + .03: zu[a * 2] = e - float(g[a * 2]) - .06; ja = true
			if e > float(g[a * 2 + 1]) - .03: zu[a * 2 + 1] = e - float(g[a * 2 + 1]) + .06; ja = true
		if ja: _weit[n] = zu
	_enger(1.0)
func _enger(k: float) -> void:
	for n: int in _weit:
		var g: Array = _grenze[n - 1].duplicate()
		for a in 6: g[a] = clampf(float(g[a]) + float(_weit[n][a]) * k, -3.0, 3.0)
		_grenzen(gelenke[n - 1], g)
	if k <= 0.0: _weit.clear()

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
## Wie heftig? Tempo beim Abwurf (m/s)
func wucht() -> float: return maxf(_v0, _vorn.length())
func tempo() -> Vector3: return koerper[0].linear_velocity.lerp(koerper[1].linear_velocity, .6)
func _physics_process(dt: float) -> void:
	if koerper.size() < 13 or not is_instance_valid(koerper[0]): return
	alter += dt; if _weit.size(): _enger(1.0 - smoothstep(.08, .55, alter))
	var be := koerper[0]; var br := koerper[1]; var v := tempo(); var sp := v.length(); var dreh := br.angular_velocity.length(); _waechter(dt)
	var kontakt := false
	for i: int in [0, 1, 2, 7, 9]: var z := PhysicsServer3D.body_get_direct_state(koerper[i].get_rid()); if z and z.get_contact_count() > 0: kontakt = true; break
	var stoss := (br.linear_velocity - _v_alt - Vector3.DOWN * 9.81 * dt).length(); _v_alt = br.linear_velocity; _luft = 0.0 if kontakt else _luft + dt; _ton_t -= dt
	if stoss > 1.6 and alter > .05:
		spannung = minf(spannung, lerpf(.30, .08, clampf(stoss / 7.0, 0.0, 1.0)))
		if _ton_t <= 0.0:
			_ton_t = .22; schlag.emit(br.global_position, stoss)
			if alter > .25 or moped == null: _klang("koerper", clampf(stoss * 1.6 - 11.0, -10.0, 1.0))          # den ersten Schlag macht schon sfx.gd
	if kontakt and sp > 2.5: _reib_t -= dt; if _reib_t <= 0.0: _reib_t = randf_range(.16, .34); _klang("kleidung", clampf(sp - 14.0, -11.0, -1.0))          # Jacke auf Asphalt
	if kontakt and not getroffen: getroffen = true; aufprall = maxf(stoss, .1)
	_still = _still + dt if sp < .32 and dreh < .9 and kontakt else 0.0
	if kontakt and sp > 1.5 and not _ruhig: var br_ := exp(-dt * (float(GLEITEN.get(art, 1.2)) * smoothstep(1.5, 4.0, sp))); for i: int in SCHWER: var k := koerper[i]; var aw := k.angular_velocity; k.angular_velocity = Vector3(aw.x * br_, aw.y, aw.z * br_)          # Arme und Beine ausgestellt: er rutscht, statt wie ein Fass zu rollen
	if _blech != (art == "auto" and alter < .7): _blech = not _blech; koerper[0].physics_material_override.friction = .22 if _blech else REIB          # ueber Blech und Glas rutscht man
	_haengen(dt, sp, v)
	var gf := lerpf(REIB_GLIED, .36, smoothstep(5.0, 16.0, sp)); if absf(gf - _glatt.friction) > .04 and not _haengt: _glatt.friction = gf          # schnell: Stoff und Leder gleiten, sonst wirbelt der Asphalt Haende und Fuesse herum
	if _ruhig:
		if _still <= 0.0: _wecken()
	else:
		var h: Dictionary = _posen[r.kind]; var soll: Array[Quaternion]; var s := .3; var hand := 0.0
		_boden_nah(be.global_position, v)
		if _luft > .10 or not getroffen:                                          # fliegt
			var tritt: Array[Quaternion] = (h.flug as Array[Quaternion]).duplicate(); _takt += dt
			for q: Array in [[7, 0.0], [9, PI]]: var p := _phase + _takt * TAU * 1.5 + float(q[1]); tritt[q[0]] = tritt[q[0]] * Quaternion(Vector3.RIGHT, sin(p) * .42); tritt[int(q[0]) + 1] = tritt[int(q[0]) + 1] * Quaternion(Vector3.RIGHT, sin(p + 1.2) * .40)
			for q: Array in [[3, 0.0], [5, PI]]: tritt[q[0]] = Quaternion(Vector3.RIGHT, sin(_phase + _takt * TAU * 1.2 + float(q[1])) * .35) * tritt[q[0]]
			soll = _misch(tritt, h.schutz, 1.0 - smoothstep(.14, .42, _tg)); s = .42; hand = 1.0 - smoothstep(.03, .14, alter) if not getroffen else 0.0
		elif _kopfstand: soll = h.klein; s = .05
		elif _haengt: soll = _misch(h.locker, h.klein, .55); s = .22          # laesst sich herunterrutschen
		elif dreh > 3.2 and sp > 1.0: soll = _misch(h.schutz, h.klein, smoothstep(3.5, 8.0, dreh)); s = .30
		elif sp > 1.1: var auf := br.global_basis.z.y; soll = _misch(h.ruecken, h.bauch, smoothstep(-.35, .35, auf)); s = lerpf(.10, .24, smoothstep(1.0, 5.0, sp))
		else:                                                                     # liegt gleich. Klappmesser (Gesicht an den Schienbeinen) haelt keiner aus: er streckt sich noch einmal und faellt um
			soll = h.locker; s = .04; var falt := maxf(_ist[7].angle_to(soll[7]), _ist[9].angle_to(soll[9])); if falt > .95 and _falt_t < 1.1: _falt_t += dt; _still = 0.0; s = lerpf(.10, .55, smoothstep(.95, 1.4, falt)); spannung = maxf(spannung, s * .7)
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
	for k in koerper: k.angular_damp = 10.0; k.linear_damp = 3.0          # wer liegt, zittert nicht nach
## Liegt das Becken vor dem Auto (true: er rutscht zurueck) oder schon drauf und drueber (weiter nach vorn hinunter)?
func _vor_ihm(o: Vector3) -> bool:
	var p := koerper[0].global_position; _sq.from = p; _sq.to = p + Vector3.DOWN * .7; _sq.collision_mask = 8; var t := get_world_3d().direct_space_state.intersect_ray(_sq); _sq.collision_mask = 3; return t.is_empty() and o != Vector3.ZERO
## Er haengt ueber einer Motorhaube, einem Dach oder dem Moped: Die Knie geben nach, er rutscht herunter. Aufgestanden wird erst vom Boden
func _haengen(dt: float, sp: float, _v: Vector3) -> void:
	if art == "" or not getroffen: return
	# steht er auf dem Kopf, traegt ihn der Hals nicht: Das Becken kippt in Fahrtrichtung weiter, aus dem Kopfstand wird eine Rolle
	_kopfstand = _luft < .1 and sp < 3.5 and koerper[1].global_basis.y.y < -.55 and koerper[0].global_position.y > koerper[2].global_position.y + .35
	if _kopfstand:
		var o := Vector3(_v.x, 0, _v.z); o = o.normalized() if o.length() > .8 else Vector3(_vorn.x, 0, _vorn.z).normalized(); spannung = minf(spannung, .06); for i: int in [0, 7, 8, 9, 10]: koerper[i].linear_velocity += o * 11.0 * dt
	if not _haengt:
		_haeng_t = _haeng_t + dt if sp < .9 and _hoch > .32 and _luft < .1 else 0.0
		if _haeng_t < .28: return
		_haengt = true; _haeng_t = 0.0; _still = 0.0; if _ruhig: _wecken()
		var pm := koerper[0].physics_material_override; pm.friction = .10; _glatt.friction = .10; var o := Vector3(_vorn.x, 0, _vorn.z); _weg = o.normalized() * (-1.0 if _vor_ihm(o.normalized()) else 1.0) if o.length() > .3 else Vector3(randf() - .5, 0, randf() - .5).normalized()
	_haeng_t += dt; _still = 0.0
	if _hoch < .14 or _haeng_t > 3.0: _haengt = false; _haeng_t = -99.0 if _hoch >= .14 else 0.0; koerper[0].physics_material_override.friction = REIB; _glatt.friction = REIB_GLIED; return
	var schub := _weg * 4.5 * dt * (1.0 if koerper[1].linear_velocity.dot(_weg) < 1.3 else 0.0); for i: int in [0, 1, 7, 9]: koerper[i].linear_velocity += schub
## Etwas stoesst ihn noch einmal an: Daempfung wie vorher
func _wecken() -> void:
	_ruhig = false; for k in koerper: k.angular_damp = .12; k.linear_damp = .02
var _reib_t := 0.0
func _klang(n: String, laut: float) -> void:
	if DisplayServer.get_name() == "headless": return
	var k := get_viewport().get_camera_3d(); var o := koerper[1].global_position; if k == null or k.global_position.distance_squared_to(o) > 3600.0: return
	var s := get_tree().get_first_node_in_group("sfx"); if s and s.has_method("play"): s.play(n, o, laut, randf_range(.92, 1.08))
## Hoehe ueber dem Boden und Sekunden bis zum Aufschlag
func _boden_nah(p: Vector3, v: Vector3) -> void:
	_sq.from = p + Vector3.UP * .1; _sq.to = p - Vector3.UP * 9.0 + Vector3(v.x, 0, v.z) * .15; var t := get_world_3d().direct_space_state.intersect_ray(_sq); _hoch = maxf(p.y - t.position.y - .25, 0.0) if not t.is_empty() else 9.0; _tg = (v.y + sqrt(v.y * v.y + 19.62 * _hoch)) / 9.81
	if Vector2(v.x, v.z).length() > 2.5:                                         # oder bis zur Wand
		_sq.from = p; _sq.to = p + v * .4; _sq.collision_mask = 2 | 8; t = get_world_3d().direct_space_state.intersect_ray(_sq); _sq.collision_mask = 3; if not t.is_empty(): _tg = minf(_tg, p.distance_to(t.position) / v.length())

# ================================================================ Bild
## Was man sieht: Drehung des Glieds n in der Welt, nie schneller als TEMPO_BILD und gegen das Elternglied (eltern = wie gezeigt) nie ueber die Grenzen eines Menschen hinaus.
## Trifft ihn etwas mit 100 km/h, geben die Gelenke im Rechner kurz nach. Im Bild knickt trotzdem kein Knie nach hinten
func gezeigt(n: int, eltern: Quaternion, welt: Quaternion, dt: float) -> Quaternion:
	if _bild.size() < 13: _bild.resize(13); _bild.fill(Quaternion(0, 0, 0, 0))
	var alt := _bild[n]; if alt.length_squared() > .5 and dt > 0.0: var wi := alt.angle_to(welt); if wi > TEMPO_BILD * dt: welt = alt.slerp(welt, TEMPO_BILD * dt / wi)
	var rel := eltern.inverse() * welt; var q := (_ja[n].inverse() * rel * _jb[n]).normalized(); if q.w < 0.0: q = -q
	var tw := 2.0 * atan2(q.x, q.w); if tw > PI: tw -= TAU
	elif tw < -PI: tw += TAU
	var sw := q * Quaternion(Vector3.RIGHT, tw).inverse(); if sw.w < 0.0: sw = -sw
	var g: Array = _grenze[n - 1]; var we := 1.0 - smoothstep(.08, .55, alter); var ist := [tw, 2.0 * atan2(sw.y, sw.w), 2.0 * atan2(sw.z, sw.w)]; var neu := [0.0, 0.0, 0.0]; var zuviel := false
	for a in 3:
		var u := float(g[a * 2]) - LUFT; var o := float(g[a * 2 + 1]) + LUFT
		if _weit.has(n): u += float(_weit[n][a * 2]) * we; o += float(_weit[n][a * 2 + 1]) * we
		neu[a] = clampf(ist[a], u, o); if absf(neu[a] - ist[a]) > .001: zuviel = true
	if zuviel:
		var ty := tan(clampf(neu[1], -3.0, 3.0) * .5); var tz := tan(clampf(neu[2], -3.0, 3.0) * .5); rel = (_ja[n] * (Quaternion(0.0, ty, tz, 1.0).normalized() * Quaternion(Vector3.RIGHT, neu[0])) * _jb[n].inverse()).normalized()
	_bild[n] = (eltern * rel).normalized(); return _bild[n]

## Haende, Fuesse und Kopf stecken im Bild nie im Asphalt: Der Arm (das Bein) hebt sich um Schulter oder Huefte, bis die Hand aufliegt
const ENDEN := [["upperarm_l", "middle_01_l", .035], ["upperarm_r", "middle_01_r", .035], ["thigh_l", "foot_l", .075], ["thigh_r", "foot_r", .075], ["thigh_l", "ball_l", .03], ["thigh_r", "ball_r", .03], ["neck_01", "head", .02]]
var _heb: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
func auflegen(dt: float) -> void:
	if not is_inside_tree() or koerper.is_empty(): return
	var sp := get_world_3d().direct_space_state; var o := r.global_position; var bi: Dictionary = r.bi; _sq.collision_mask = 3
	for n in ENDEN.size():
		var e: Array = ENDEN[n]; var i: int = bi[e[0]]; var p: Vector3 = o + r.P[bi[e[1]]]; _sq.from = p + Vector3.UP * .45; _sq.to = p - Vector3.UP * float(e[2]); var t := sp.intersect_ray(_sq); var v: Vector3 = p - o - r.P[i]; var l := v.length(); var h := Vector3(v.x, 0, v.z); var soll := 0.0
		if not t.is_empty() and t.normal.y > .6 and l > .1: soll = asin(clampf((v.y + maxf(t.position.y + float(e[2]) - p.y, 0.0)) / l, -1.0, 1.0)) - asin(clampf(v.y / l, -1.0, 1.0)); soll = minf(soll, .7) * smoothstep(.15, .45, h.length() / l)          # steht das Bein senkrecht, hilft Drehen nicht
		_heb[n] = move_toward(_heb[n], soll, 7.0 * dt); if _heb[n] < .002 or h.length_squared() < .001: continue
		var q := Quaternion(h.normalized().cross(Vector3.UP).normalized(), _heb[n]); var el: int = r.pa[i]; r.L[i] = (r.R[el] as Quaternion).inverse() * (q * (r.R[i] as Quaternion)); r._fk()

# ================================================================ Waechter
## Startet ein Glied schon in einer Wand (Arm am Lenker, Lenker an der Mauer), wird es an seine Schulter/Huefte zurueckgeholt
func _frei_machen() -> void: for n in range(1, 13): _davor(n)
## Glied n steckt hinter einer Wand, vor der der Rest steht: davor setzen, ohne Tempo in die Wand hinein
func _davor(n: int) -> bool:
	var k := koerper[n]; var e := koerper[GLIEDER[n][4]]; var m := k.global_transform * (k.get_child(0) as Node3D).position; var me := e.global_transform * (e.get_child(0) as Node3D).position; _sq.from = me; _sq.to = m; _sq.collision_mask = 3; var t := get_world_3d().direct_space_state.intersect_ray(_sq); if t.is_empty(): return false
	var no: Vector3 = t.normal; if (m - me).dot(no) > 0.0: return false
	var d: Vector3 = t.position + no * (float(GLIEDER[n][2]) + .01) - m; k.global_position += d; var vn := k.linear_velocity.dot(no); if vn < 0.0: k.linear_velocity -= no * vn
	return true
func _loesen() -> void:
	if not is_instance_valid(moped): _am_moped.clear(); return
	var sp := get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); q.collision_mask = moped.collision_layer; var i := _am_moped.size(); var weg := false; var langsam := tempo().length() < 8.0
	# Steckt noch ein Oberschenkel oder der Rumpf drin, wird auch sonst nichts fest: Der Unterschenkel war es schon, hakte ein, und das Auseinanderschieben trieb beide zusammen an (aus dem Stand bis 5 m weit)
	var stecken: Array[RigidBody3D] = []; var kern := false
	for k in _am_moped:
		var c: CollisionShape3D = k.get_child(0); q.shape = c.shape; q.transform = c.global_transform; q.margin = .02
		for t: Dictionary in sp.intersect_shape(q, 4): if t.collider == moped: stecken.append(k); kern = kern or k in [koerper[0], koerper[1], koerper[2], koerper[7], koerper[9]]; break
	langsam = langsam and not kern
	while i > 0:
		i -= 1; var k := _am_moped[i]; var drin := k in stecken
		if not drin:
			if langsam: k.remove_collision_exception_with(moped); k.collision_mask |= moped.collision_layer; _am_moped.remove_at(i)          # frei und langsam: ab jetzt ist das eigene Moped fuer ihn fest (die Ebene 16 fehlte: er sank hinterher wieder hinein). Schnell bleibt es wie es war, sonst reisst das schleudernde Moped an den Gelenken
		elif alter > .35 and not _ruhig and not weg and k in [koerper[0], koerper[1], koerper[2], koerper[7], koerper[9]]: weg = true
	if weg: _auseinander()
## Steckt der Rumpf nach einer halben Sekunde immer noch im Moped (lag unter ihm, rutschte gleich schnell mit), schieben sich beide ruhig auseinander, sonst laege er am Ende mitten im Rahmen
func _auseinander() -> void:
	var d := koerper[1].global_position.lerp(koerper[0].global_position, .5) - moped.global_transform * Vector3(0, .5, .1); d.y = 0.0; if d.length() < .08: d = moped.global_basis.z; d.y = 0.0
	d = d.normalized(); var fern: bool = moped.get("remote") == true; var vr := (tempo() - moped.linear_velocity).dot(d); if vr > 1.3: return
	var s := minf(1.3 - vr, .30 + .60 * (1.0 - smoothstep(3.0, 8.0, tempo().length())))          # langsam haelt der Asphalt ihn fest, da braucht es mehr
	for k in koerper: k.linear_velocity += d * s * (1.0 if fern else .5)
	if not fern and moped.get("_dv") != null: moped._dv -= d * s * .5
func _waechter(dt: float) -> void:
	if _am_moped.size() and alter > .12 and Engine.get_physics_frames() % 3 == 0: _loesen()
	# nichts fliegt schneller davon, als es kam; kein Glied kreiselt
	var vm := _v0 + 7.0 + maxf(0.0, alter - .5) * 6.0
	for i in 13:
		var k := koerper[i]; var x := k.global_position
		if not x.is_finite() or not k.linear_velocity.is_finite(): k.global_transform = Transform3D(Basis(), _p_alt[0] + Vector3.UP * .3); k.linear_velocity = Vector3.ZERO; k.angular_velocity = Vector3.ZERO; continue
		if k.linear_velocity.length() > vm: k.linear_velocity = k.linear_velocity.limit_length(vm)
		if k.angular_velocity.length() > TEMPO_GLIED: k.angular_velocity = k.angular_velocity.limit_length(TEMPO_GLIED)
	# Gelenke halten zusammen, auch wenn ihn etwas mit 100 km/h trifft
	for n in range(1, 13):
		var j := gelenke[n - 1]; var ka := koerper[GLIEDER[n][4]]; var kb := koerper[n]; var e := ka.global_transform * (j.get_meta("la") as Vector3) - kb.global_transform * (j.get_meta("lb") as Vector3); var l := e.length()
		if l > .03: kb.global_position += e * ((l - .02) / l); kb.linear_velocity += (ka.linear_velocity - kb.linear_velocity) * .35
	# Becken ist durch eine Wand oder den Boden gerutscht: zurueck
	var p := koerper[0].global_position; _sq.from = _p_alt[0]; _sq.to = p; _sq.collision_mask = 3
	if p.distance_squared_to(_p_alt[0]) > 1e-5:
		var t := get_world_3d().direct_space_state.intersect_ray(_sq)
		if not t.is_empty() and (p - _p_alt[0]).dot(t.normal) < 0.0:
			var d: Vector3 = t.position + t.normal * .12 - p
			for k in koerper: k.global_position += d; var vn: float = k.linear_velocity.dot(t.normal); if vn < 0.0: k.linear_velocity -= t.normal * vn * 1.05
	_p_alt[0] = koerper[0].global_position; var schnell := koerper[1].linear_velocity.length_squared() > 64.0
	for i in (12 if schnell else 2): _davor(1 + (Engine.get_physics_frames() + i * (1 if schnell else 6)) % 12)
	if ziel != Vector3.INF: _hin(dt)
## Mitspieler: Er rutscht und liegt bei allen da, wo er es bei sich tut. Der Rumpf folgt dem gemeldeten Ort sacht (Tempo angleichen, nicht versetzen), Arme und Beine bleiben frei. Ist er ganz woanders (durch den Boden, andere Strassenseite), springt er einmal
func _hin(dt: float) -> void:
	var z := ziel - koerper[0].global_position; if z.length() > 9.0 or absf(z.y) > 2.5 and getroffen:
		for k in koerper: k.global_position += z + Vector3.UP * .1; k.linear_velocity = ziel_v; k.reset_physics_interpolation()
		return
	var soll := (ziel_v + z * 3.0).limit_length(ziel_v.length() + 5.0); var dv := (soll - tempo()) * (1.0 - exp(-dt * 6.0)); dv.y = 0.0
	if _ruhig and z.length() < .35 or tempo().length() < .3 and z.length() < .25: return
	for k in koerper: k.linear_velocity += dv
