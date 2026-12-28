extends "res://scripts/bike/auf_ab.gd"
## EIN- UND AUSSTEIGEN INS AUTO (Rocks): von t = 0 (steht vor der Tuer) bis t = 1 (sitzt, Haende am Lenkrad). Einsteigen laeuft vorwaerts, Aussteigen rueckwaerts. rider.gd ruft bild() nach der Sitzhaltung auf.
##   Hand an den Griff, Tuer auf, zwei Schritte in die Oeffnung, das innere Bein ueber den Schweller, setzen, das andere Bein nach, Tuer zu. Die Haende bleiben an der Tuer, solange sie sich bewegt.
##   Aufrufe wie auf_ab.gd: merke, vergiss, los, platz, seite (-1 Fahrer links, +1 Beifahrer rechts), boden_y
## Masse in m, im Rahmen des Autos: x hier immer nach aussen gezaehlt (mal seite)
const EIN_S := 2.7                        ## so lange dauert es (s)
const AUS_S := 2.6
const STEHT := Vector2(1.10, .72)         ## Platz vor dem Griff (nach aussen, Abstand laengs)
const OEFF := .92                         ## da steht er in der Oeffnung
const GRIFF_T := Vector3(.690, .855, .52) ## Kante der Tuer am Griff
const SCHLAUFE := Vector3(.570, .80, .09) ## Stoffschlaufe innen
const SCHWELLE := .50                     ## so hoch hebt er den Fuss ueber den Schweller
func _init(rider: Node3D) -> void: super(rider)
func _zs() -> float: return seite                                          ## Fahrertuer: Griff vorn (-z), Beifahrertuer: Griff hinten (+z)
func _s() -> String: return "l" if seite < 0.0 else "r"
func stand_gier() -> float: return seite * (PI * .5 - .20 * _zs())
func platz() -> Transform3D: return Transform3D(Basis(Vector3.UP, stand_gier()), Vector3(STEHT.x * seite, boden_y, STEHT.y * _zs()))
func _tuer(auf: float) -> void: if is_instance_valid(r.visual) and r.visual.has_method("tuer") and not is_equal_approx(_tz, auf): _tz = auf; r.visual.tuer(_s(), auf)
var _tz := -1.0
func los() -> void: super(); _tz = -1.0; _el.clear()
## Punkt an der Tuer (bei geschlossener Tuer gemessen) dort, wo er jetzt ist, dazu die Drehung der Tuer
func _an_tuer(p: Vector3) -> Array:
	var x := Vector3(p.x * seite, p.y, p.z * _zs()); var v: Node3D = r.visual
	if not is_instance_valid(v) or not v.get("kn") is Dictionary or not v.kn.has("tuer_" + _s()): return [x, Basis()]
	var t: Transform3D = v.kn["tuer_" + _s()].transform; var t0: Transform3D = v._ruhe["tuer_" + _s()]; var d := t * t0.affine_inverse(); return [d * x, d.basis]
func bild(t: float) -> void:
	if r._ab: var u := 1.0 - t; t = 1.0 - (u * .50 if u < .26 else lerpf(.13, 1.0, (u - .26) / .74))          # beim Aussteigen erst die Tuer ganz aufdruecken, dann die Beine
	if r._ab: _tuer(1.0 if t < .93 and t > .27 else 0.0 if t <= .27 else _tz if _tz >= 0.0 else 0.0)
	else: _tuer(0.0 if t < .11 or t > .80 else 1.0)
	var U := rahmen(); var c := Quaternion.IDENTITY; if r.is_inside_tree(): c = (r.global_transform.basis.orthonormalized().inverse() * U.basis).get_rotation_quaternion()
	var ci := c.inverse(); var d := Transform3D(Basis(ci), Vector3.ZERO); r._fk(); var bi: Dictionary = r.bi; var L: Array[Quaternion] = r.L; var rh: PackedVector3Array = r.rh; var off: Vector3 = r._hip_off
	# Sitzhaltung (Ziel)
	var Ls := L.duplicate(); var qs := ci * (r.R[0] as Quaternion); var ps: Vector3 = d * (r.P[0] as Vector3); var hs := ps + qs * off; var fs := {}; var ks := {}; var has := {}
	for s: String in ["l", "r"]:
		fs[s] = _fuss(d, ci, s); ks[s] = _pol(d, s); var g := ci * (r.R[bi["hand_" + s]] as Quaternion); var ax: Basis = r._handachse[s]; has[s] = [d * (r.P[bi["hand_" + s]] as Vector3) + g * ax.x * .082 + g * ax.z * .030, g * ax.x, g * ax.y]
	if not _da: steh()
	var sd := seite; var zs := _zs(); var na := "r" if sd < 0.0 else "l"; var fe := _s(); var H: float = r._hip0.y + float(r.masse.get("sohle", .027)) - .022 + boden_y; var by := boden_y
	var ga := stand_gier(); var P := func(x: float, y: float, z: float) -> Vector3: return Vector3(x * sd, y, z)
	# Rumpf
	var bz := .06 * zs - .02; var psi: float = _spur([[0.0, ga], [.13, ga], [.35, sd * .30], [.50, sd * .06], [.70, 0.0]], t); var h0 := _p + _q * off
	var h: Vector3 = _spur([[0.0, h0], [.12, h0.lerp(P.call(STEHT.x - .05, H - .02, STEHT.y * zs), .7)], [.22, P.call(STEHT.x - .06, H - .025, STEHT.y * zs * .72)], [.34, P.call(OEFF, H - .03, bz)], [.45, P.call(.80, H - .10, bz + .08)], [.56, P.call(.54, .80, .30)], [.67, hs + Vector3(sd * .05, .035, -.05)], [.76, hs]], t)
	var N: float = _spur([[0.0, .02], [.11, .16], [.24, .10], [.34, .12], [.46, .52], [.57, .72], [.68, .22], [.78, -.10]], t); var innen: float = _spur([[.38, 0.0], [.54, .30], [.70, .0], [.81, -.30], [.90, -.10], [.98, 0.0]], t)
	var bn: float = _spur([[0.0, 0.0], [.45, .0], [.62, .20], [.76, .30]], t)
	# Fuesse: erst zwei Schritte in die Oeffnung, dann das innere Bein hinein, am Ende das aeussere
	var B1: Vector3 = P.call(.80, by, bz - .04); var B2: Vector3 = P.call(1.00, by, bz + .02); var n0: Vector3 = _f[na][0]; var f0: Vector3 = _f[fe][0]; var n1: Vector3 = fs[na][0]; var f1: Vector3 = fs[fe][0]
	var fn: Vector3; var ff: Vector3
	if t < .30: var e := smoothstep(.15, .27, t); fn = n0.lerp(B1, e) + Vector3.UP * .075 * sin(PI * e)
	else: fn = _spur([[.36, B1], [.42, P.call(.80, .22, bz - .10)], [.47, P.call(.70, SCHWELLE, -.10)], [.53, P.call(.42, SCHWELLE - .06, lerpf(-.10, n1.z, .5))], [.60, n1]], t)
	if t < .45: var e := smoothstep(.23, .35, t); ff = f0.lerp(B2, e) + Vector3.UP * .075 * sin(PI * e)
	else: ff = _spur([[.60, B2], [.65, P.call(.92, .20, bz - .06)], [.70, P.call(.72, SCHWELLE, -.12)], [.75, P.call(.50, SCHWELLE - .05, lerpf(-.12, f1.z, .6))], [.81, f1]], t)
	var gn := Quaternion(Vector3.UP, sd * .22); var qn := (_f[na][1] as Quaternion).slerp(gn, smoothstep(.15, .28, t)).slerp(fs[na][1], smoothstep(.42, .59, t)); var qf := (_f[fe][1] as Quaternion).slerp(gn, smoothstep(.23, .35, t)).slerp(fs[fe][1], smoothstep(.65, .80, t))
	qn *= Quaternion(Vector3.RIGHT, -.45 * sin(PI * smoothstep(.355, .46, t))); qf *= Quaternion(Vector3.RIGHT, -.45 * sin(PI * smoothstep(.59, .70, t)))
	# alles in den Rahmen, in dem er geradeaus schaut
	var F := Basis(Vector3.UP, psi); var Fi := F.inverse(); var fq := F.get_rotation_quaternion(); var fi := fq.inverse(); var lm: float = (r.laenge.thigh_l.x + r.laenge.thigh_l.y) * .994
	for x: Array in [[na, fn, qn, 1.0 - smoothstep(.36, .44, t)], [fe, ff, qf, 1.0 - smoothstep(.60, .67, t)]]:          # das Standbein reicht immer
		var kn: Vector3 = (x[1] as Vector3) - (x[2] as Quaternion) * _ballen(x[0]); var hj: Vector3 = h + F * (rh[bi["thigh_" + x[0]]] - r._hip0); var dx := Vector2(kn.x - hj.x, kn.z - hj.z).length(); var zu: float = hj.y - (kn.y + sqrt(maxf(lm * lm - dx * dx, .04))); if zu > 0.0: h.y -= zu * float(x[3])
	r._oberkoerper(Fi * h, N, -sd * innen, 0.0, bn)
	# Kopf: schaut erst zur Tuer, beim Einsteigen auf den Sitz, zieht unter der Dachkante durch
	var kg: float = _spur([[0.0, 0.0], [.12, -.35], [.26, -.25 * sd * -1.0], [.45, -sd * .30], [.60, 0.0], [.80, sd * .55], [.92, sd * .20], [1.0, 0.0]], t); var kn_: float = _spur([[0.0, -.05], [.12, -.30], [.30, -.25], [.50, -.50], [.60, -.45], [.72, -.10], [.82, -.20], [1.0, 0.0]], t); r._kopf(kg, kn_, -sd * innen * .6)
	for s: String in ["l", "r"]: r._schulter(s, .02, .04)
	# Haende
	var auf := _an_tuer(GRIFF_T); var zu_ := _an_tuer(SCHLAUFE); var vorn_in := Vector3(-sd, -.10, 0)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var sch: Vector3 = r.P[bi["upperarm_" + s]]; var ziel := sch + Vector3(sg * .10, -.54, -.07); var vor := Vector3(-sg * .04, -1.0, -.18); var qu := Vector3(-sg * .25, -.15, 1.0); var pol := Vector3(sg * .5, -.35, .8); var griff := "locker"
		var e1 := 0.0
		if s == "r":                                                       # rechte Hand oeffnet und schliesst von aussen
			e1 = smoothstep(.02, .10, t) * (1.0 - smoothstep(.22, .31, t))
			if e1 > 0.0: var o: Vector3 = auf[0]; var bx: Basis = auf[1]; var m := _mische(ziel, vor, qu, pol, Fi * o, Fi * (bx * Vector3(-sd * .72, -.10, .70 * -zs)).normalized(), Fi * Vector3(0, -1, 0), Vector3(.6, -.8, .3), e1); ziel = m[0]; vor = m[1]; qu = m[2]; pol = m[3]; if e1 > .8: griff = "hebel"
		if s == fe:                                                        # die Hand an der Tuer zieht sie zu
			var e2 := smoothstep(.735, .80, t) * (1.0 - smoothstep(.91, .97, t))
			if e2 > 0.0: var o2: Vector3 = zu_[0]; var bx2: Basis = zu_[1]; var m2 := _mische(ziel, vor, qu, pol, Fi * o2, Fi * (bx2 * Vector3(sd * .55, .10, -.80 * zs * -1.0 if sd > 0.0 else -.80)).normalized(), Fi * Vector3(0, -1, 0), Vector3(sg * .7, -.7, .3), e2); ziel = m2[0]; vor = m2[1]; qu = m2[2]; pol = m2[3]; if e2 > .8: griff = "lenker"
		var e3 := smoothstep(.50, .62, t) if s == na else smoothstep(.93, 1.0, t)          # die innere Hand stuetzt sich schon am Lenkrad ab
		if e3 > 0.0: var m3 := _mische(ziel, vor, qu, pol, Fi * (has[s][0] as Vector3), Fi * (has[s][1] as Vector3), Fi * (has[s][2] as Vector3), Vector3(sg * .55, -.85, .15), e3); ziel = m3[0]; vor = m3[1]; qu = m3[2]; pol = m3[3]; if e3 > .8: griff = str(r._fing_ist[s].ziel)
		r._fing_ist[s].ziel = griff; r._hand(s, ziel, vor, qu, _ellbogen(s, pol.normalized(), (ziel - sch).normalized()))
	# Beine
	for x: Array in [[na, fn, qn], [fe, ff, qf]]:
		var s: String = x[0]; var fu: int = bi["foot_" + s]; var sg := -1.0 if s == "l" else 1.0; var drin := smoothstep(.40, .52, t) if s == na else smoothstep(.62, .74, t); var pol: Vector3 = Vector3(sg * .16, .12, -1.0).lerp(Fi * Vector3(sd * -.05 if s == na else sd * .30, 1.0, -.35), sin(PI * clampf(drin, 0.0, 1.0)) * .9).lerp(Fi * (ks[s] as Vector3).normalized(), smoothstep(.6, 1.0, drin))
		var q: Quaternion = fi * (x[2] as Quaternion); r._ik(bi["thigh_" + s], bi["calf_" + s], fu, Fi * (x[1] as Vector3) - q * _ballen(s), pol, r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fu, q); L[bi["ball_" + s]] = Quaternion(Vector3.RIGHT, .30 * sin(PI * smoothstep(.15, .27, t) if s == na else PI * smoothstep(.23, .35, t)))
	r._fk(); var pz := c * (fq * (r.P[0] as Vector3)); L[0] = c * fq * L[0]
	# Anfang und Ende gehen weich in die Haltung davor und danach ueber
	var w0 := 1.0 - smoothstep(0.0, .11, t); var w1 := smoothstep(.90, 1.0, t)
	if w0 > 0.0:
		pz = pz.lerp(c * _p, w0); L[0] = L[0].slerp(c * _q, w0); for i in range(1, L.size()): L[i] = L[i].slerp(_L[i], w0)
	if w1 > 0.0:
		pz = pz.lerp(c * ps, w1); L[0] = L[0].slerp(c * qs, w1); for i in range(1, L.size()): L[i] = L[i].slerp(Ls[i], w1)
	r._sitz = smoothstep(.45, .78, t); r.wurzel = pz - rh[0]; r._fk()
static func _mische(a: Vector3, av: Vector3, aq: Vector3, ap: Vector3, b: Vector3, bv: Vector3, bq: Vector3, bp: Vector3, e: float) -> Array:
	var x := Basis(av.normalized(), (aq - av.normalized() * aq.dot(av.normalized())).normalized(), Vector3.ZERO); x.z = x.x.cross(x.y); var y := Basis(bv.normalized(), (bq - bv.normalized() * bq.dot(bv.normalized())).normalized(), Vector3.ZERO); y.z = y.x.cross(y.y)
	var m := Basis(x.get_rotation_quaternion().slerp(y.get_rotation_quaternion(), e)); return [a.lerp(b, e) + Vector3(0, .04, 0) * sin(PI * e), m.x, m.y, ap.normalized().lerp(bp.normalized(), e)]
