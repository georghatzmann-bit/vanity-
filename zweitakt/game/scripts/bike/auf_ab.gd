extends RefCounted
## AUF- UND ABSTEIGEN: von t = 0 (steht neben dem Moped) bis t = 1 (sitzt). Aufsteigen laeuft vorwaerts, Absteigen dieselbe Bewegung rueckwaerts. rider.gd ruft bild() nach der Sitzhaltung auf.
##   Der nahe Fuss tritt ans Moped und traegt ihn, bis er sitzt: mindestens ein Fuss steht immer fest auf dem Boden. Die nahe Hand greift zuerst den Lenker, die andere kommt nach, beide bleiben dran.
##   Das andere Bein geht angewinkelt hinten ueber die Bank (Knie voraus, Fuss hinterher), dann setzt er sich.
##   merke()                      jetzige Haltung (von zufuss_gang.gd oder warte()) als Anfang festhalten: nichts springt, die Fuesse stehen, wo sie stehen
##   seite -1 links | +1 rechts (nach dem Aufheben eines Mopeds, das rechts liegt) · boden_y Hoehe des Bodens am Standplatz im Rahmen des Mopeds
## Rechnet im Rahmen U: Ort und Richtung des Mopeds, aber ohne Schraeglage (es lehnt noch auf dem Staender, waehrend er aufsteigt)
const GIER := .55                         ## so weit ist er am Standplatz zum Moped gedreht
var r: Node3D; var seite := -1.0; var boden_y := 0.0
var griff_name := "lenker"               ## Fingerhaltung, solange die Haende halten (hinten: umarmung)
var _da := false; var _L: Array[Quaternion] = []; var _p := Vector3.ZERO; var _q := Quaternion.IDENTITY; var _f := {}; var _kn := {}; var _hoch := .80; var _anf := {}
func _init(rider: Node3D) -> void: r = rider
## Welt -> U
func rahmen() -> Transform3D:
	var x: Transform3D = (r.get_parent() as Node3D).global_transform if r.is_inside_tree() and r.get_parent() is Node3D else Transform3D.IDENTITY; var f := -x.basis.z.normalized(); if absf(f.y) > .8: return x.orthonormalized()
	var s := f.cross(Vector3.UP).normalized(); return Transform3D(Basis(s, s.cross(f), -f), x.origin)
## Haltung, die die Figur gerade hat, als Haltung neben dem Moped nehmen. U = Rahmen des (aufrechten) Mopeds, sonst der eigene
func merke(U := Transform3D(Basis(), Vector3.INF)) -> void:
	if U.origin == Vector3.INF: U = rahmen()
	r._fk(); _nimm(U.affine_inverse() * (r.global_transform if r.is_inside_tree() else r.transform))
func _nimm(d: Transform3D) -> void:
	var q := d.basis.orthonormalized().get_rotation_quaternion(); _L = r.L.duplicate(); _q = q * (r.R[0] as Quaternion); _p = d * (r.P[0] as Vector3); _da = true
	for s: String in ["l", "r"]: _f[s] = _fuss(d, q, s); _kn[s] = _pol(d, s)
## Stehplatz ohne Vorgabe (Absteigen, Mitspieler): steht da, zum Moped gedreht
func platz() -> Transform3D: return Transform3D(Basis(Vector3.UP, GIER * seite), Vector3(absf(r.SEITE.x) * seite, boden_y, r.SEITE.z))
func steh() -> void: r._pose_stehen(0.0); r._fk(); _nimm(platz())
func vergiss() -> void: _da = false
func _fuss(d: Transform3D, q: Quaternion, s: String) -> Array: var f: int = r.bi["foot_" + s]; var g := q * (r.R[f] as Quaternion); return [d * (r.P[f] as Vector3) + g * _ballen(s), g]          # [Punkt unter dem Ballen, Drehung des Fusses]
func _ballen(s: String) -> Vector3: var f: Vector3 = r.rh[r.bi["foot_" + s]]; var b: Vector3 = r.rh[r.bi["ball_" + s]]; return Vector3(b.x, f.y - r._sohle, b.z) - f
func _pol(d: Transform3D, s: String) -> Vector3: var a: Vector3 = d * (r.P[r.bi["thigh_" + s]] as Vector3); var k: Vector3 = d * (r.P[r.bi["calf_" + s]] as Vector3); var c: Vector3 = d * (r.P[r.bi["foot_" + s]] as Vector3); var m := (c - a).normalized(); var p := k - a - m * (k - a).dot(m); return p.normalized() if p.length() > .012 else Vector3(0, .1, -1)
## Was sozius_aufab.gd anders macht: Sitzpunkt im Figurraum, Moped, ueber dessen Heck das Bein muss
func _sitzpunkt() -> Vector3: return r._marke("ik_seat").origin
func _heck_figur() -> Node3D: return r.visual
## So hoch ist es hinter dem Fahrer (Bank, Gepaecktraeger, Hoecker, Koffer): darueber muss der Fuss
func _heck(U: Transform3D, sz: Vector3) -> void:
	_hoch = sz.y + .05; var hv := _heck_figur(); if not is_instance_valid(hv) or not hv.is_inside_tree(): return
	var inv := U.affine_inverse()
	for m: MeshInstance3D in hv.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree(): continue
		var a := (inv * m.global_transform) * m.get_aabb(); if a.position.z > sz.z - .25 and a.position.z < sz.z + .52 and a.end.y > _hoch and a.position.x < .12 and a.end.x > -.12: _hoch = minf(a.end.y, sz.y + .42)
func los() -> void: _anf = {}
## Weicher Lauf durch Stuetzpunkte [[t, Wert], ...]: haelt an den Enden, dazwischen rund
static func _spur(k: Array, t: float) -> Variant:
	var n := k.size() - 1; if t <= float(k[0][0]): return k[0][1]
	if t >= float(k[n][0]): return k[n][1]
	var i := 0; while t > float(k[i + 1][0]): i += 1
	var h := float(k[i + 1][0]) - float(k[i][0]); var u := (t - float(k[i][0])) / h; var a: Variant = k[i][1]; var b: Variant = k[i + 1][1]
	var ma: Variant = a * 0.0 if i == 0 else (b - k[i - 1][1]) / (float(k[i + 1][0]) - float(k[i - 1][0])) * h; var mb: Variant = a * 0.0 if i == n - 1 else (k[i + 2][1] - a) / (float(k[i + 2][0]) - float(k[i][0])) * h
	var u2 := u * u; var u3 := u2 * u; return a * (2.0 * u3 - 3.0 * u2 + 1.0) + ma * (u3 - 2.0 * u2 + u) + b * (3.0 * u2 - 2.0 * u3) + mb * (u3 - u2)
func bild(t: float) -> void:
	var U := rahmen(); var c := Quaternion.IDENTITY; if r.is_inside_tree(): c = (r.global_transform.basis.orthonormalized().inverse() * U.basis).get_rotation_quaternion()
	var ci := c.inverse(); var d := Transform3D(Basis(ci), Vector3.ZERO); r._fk(); var bi: Dictionary = r.bi; var L: Array[Quaternion] = r.L; var rh: PackedVector3Array = r.rh; var off: Vector3 = r._hip_off
	# Sitzhaltung (Ziel), im Rahmen U
	var Ls := L.duplicate(); var qs := ci * (r.R[0] as Quaternion); var hs: Vector3 = d * (r.P[0] as Vector3) + qs * off; var fs := {}; var ks := {}; var has := {}; var el := {}; var kopf_s := ci * (r.R[bi.head] as Quaternion)
	for s: String in ["l", "r"]: fs[s] = _fuss(d, ci, s); ks[s] = _pol(d, s); var g := ci * (r.R[bi["hand_" + s]] as Quaternion); var ax: Basis = r._handachse[s]; has[s] = [d * (r.P[bi["hand_" + s]] as Vector3) + g * ax.x * .082 + g * ax.z * .030, g * ax.x, g * ax.y]; el[s] = (d * (r.P[bi["lowerarm_" + s]] as Vector3) - (d * (r.P[bi["upperarm_" + s]] as Vector3) + d * (r.P[bi["hand_" + s]] as Vector3)) * .5).normalized()
	if _anf.is_empty(): _heck(U, d * _sitzpunkt()); _anf = {ok = true}
	if not _da: steh(); L = r.L
	var sd := seite; var na := "l" if sd < 0.0 else "r"; var fe := "r" if sd < 0.0 else "l"; var H: float = r._hip0.y + float(r.masse.get("sohle", .027)) - .022
	# Fuesse. Der nahe steht waehrend des Schwungs neben dem Moped, moeglichst schon dort, wo er auch beim Sitzen steht
	var sn: Vector3 = fs[na][0]; var am_boden := smoothstep(.24, .06, sn.y); var N1 := Vector3(.35 * sd, boden_y * .55, .05 + float(_sitzpunkt().z - .342 if griff_name != "lenker" else 0.0)).lerp(Vector3(clampf(absf(sn.x), .30, .40) * sd, minf(sn.y, .10), clampf(sn.z, -.02, .16)), am_boden)          # fliessend: ein Schalter liess Fuss und Becken in einem Bild springen
	var n0: Vector3 = _f[na][0]; var weit := Vector2(N1.x - n0.x, N1.z - n0.z).length(); var gn := Quaternion(Vector3.UP, sd * .16) ; var fn: Vector3; var qn: Quaternion
	if t < .24: var e := smoothstep(.02, .22, t); fn = n0.lerp(N1, e) + Vector3(0, minf(.075, weit * .5) * sin(PI * clampf((t - .02) / .20, 0.0, 1.0)), 0); qn = (_f[na][1] as Quaternion).slerp(gn, e) * Quaternion(Vector3.RIGHT, -.30 * sin(PI * clampf((t - .02) / .13, 0.0, 1.0)) * minf(weit * 3.0, 1.0))
	else: var e := smoothstep(.80, .98, t); var w := N1.distance_to(sn); fn = N1.lerp(sn, e) + Vector3(sd * .10 * smoothstep(.10, .25, w), minf(w * .30, .06), 0) * sin(PI * e); qn = gn.slerp(fs[na][1], e)
	var f0: Vector3 = _f[fe][0]; var f1: Vector3 = fs[fe][0]; var zb := N1.z + .10; var ob := _hoch + .07
	var ff: Vector3 = _spur([[.25, f0], [.35, Vector3(lerpf(f0.x, sd * .50, .6), lerpf(f0.y, ob, .40), maxf(f0.z, zb + .42) + .05)], [.45, Vector3(sd * .28, ob + .01, zb + .56)], [.54, Vector3(-sd * .04, ob + .04, zb + .53)], [.64, Vector3(-sd * .33, lerpf(ob, f1.y, .30), zb + .34)], [.78, f1]], t)
	var kippt := smoothstep(.10, .26, t); var qf: Quaternion = (_f[fe][1] as Quaternion) * Quaternion(Vector3.RIGHT, -.62 * kippt)
	var qh := Quaternion(Vector3.UP, sd * .35) * Quaternion(Vector3.BACK, sd * .55) * Quaternion(Vector3.RIGHT, -.75)          # Fuss hinter dem Knie: Zehen haengen nach hinten unten, Sohle zeigt nach aussen
	qf = qf.slerp(qh, smoothstep(.26, .43, t)).slerp(fs[fe][1], smoothstep(.50, .76, t))
	# Becken
	var h0 := _p + _q * off; var hx := N1.x; var hub := sin(PI * clampf((t - .26) / .34, 0.0, 1.0))
	var h: Vector3 = _spur([[0.0, h0], [.14, h0.lerp(Vector3(hx * 1.12, H - .03, N1.z + .14), .49)], [.30, Vector3(hx * 1.02, H - .035, N1.z + .13)], [.45, Vector3(hx * .80, H - .015, N1.z + .15)], [.60, Vector3(hx * .34, lerpf(H - .015, hs.y, .42), lerpf(N1.z + .15, hs.z, .45))], [.80, hs]], t)
	var e1 := smoothstep(0.0, .24, t); var e2 := smoothstep(.54, .80, t); var qb := Quaternion(Vector3.UP, sd * lerpf(.40, .02, smoothstep(.25, .60, t))) * Quaternion(Vector3.BACK, -sd * .42 * hub) * Quaternion(Vector3.RIGHT, -.16 - .22 * hub)
	var q := _q.slerp(qb, e1).slerp(qs, e2)
	# Beine reichen immer bis zum stehenden Fuss: sonst geht das Becken etwas tiefer
	var lm: float = (r.laenge.thigh_l.x + r.laenge.thigh_l.y) * .994
	for x: Array in [[na, fn, qn, 1.0], [fe, ff, qf, 1.0 - smoothstep(.22, .29, t)]]:
		var kn: Vector3 = (x[1] as Vector3) - (x[2] as Quaternion) * _ballen(x[0]); var hj: Vector3 = h - q * off + q * (rh[bi["thigh_" + x[0]]] - rh[0]); var dx := Vector2(kn.x - hj.x, kn.z - hj.z).length(); var zu := hj.y - (kn.y + sqrt(maxf(lm * lm - dx * dx, .04))); if zu > 0.0: h.y -= zu * float(x[3])
	# Rumpf und Kopf
	for i in range(1, L.size()): L[i] = _L[i].slerp(Ls[i], e2)
	var vorn := .0; var gz := {}; for s: String in ["l", "r"]: gz[s] = smoothstep(.05, .23, t) if s == na else smoothstep(.27, .44, t)
	var wi0: Quaternion = _L[bi.spine_01]; var schau := e1 * (1.0 - e2); var al: float = r.laenge.upperarm_l.x + r.laenge.upperarm_l.y; var mk := {}
	for s: String in ["l", "r"]: mk[s] = _griff(s, d, has[s], t, na)
	for i in 5:
		var wi := wi0.slerp(Quaternion(Vector3.UP, sd * .05) * Quaternion(Vector3.BACK, sd * .10 * hub) * Quaternion(Vector3.RIGHT, -(.34 + vorn) / 3.0), e1).slerp(Ls[bi.spine_01], e2)
		for n: String in ["spine_01", "spine_02", "spine_03"]: L[bi[n]] = wi if e2 < 1.0 else Ls[bi[n]]
		L[0] = q; r.wurzel = h - q * off - rh[0]; r._fk(); var fehlt := 0.0
		for s: String in ["l", "r"]: var m: Array = mk[s]; fehlt = maxf(fehlt, (((m[0] as Vector3) - (m[1] as Vector3) * .082).distance_to(r.P[bi["upperarm_" + s]]) - .955 * al) * float(gz[s]))
		if fehlt < .003 or e2 >= 1.0: break
		vorn += fehlt * 2.4
	var kq := Quaternion(Vector3.UP, sd * -.0 + sd * lerpf(.10, -.12, smoothstep(.25, .5, t))) * Quaternion(Vector3.RIGHT, -.50 * (1.0 - .6 * smoothstep(.45, .7, t))); var kz := (r.R[bi.head] as Quaternion).slerp(kq, schau * .9).slerp(kopf_s, e2); r._setz(bi.neck_01, (r.R[bi.neck_01] as Quaternion).slerp(kz, .4 * maxf(schau, e2))); r.P[bi.head] = r.P[bi.neck_01] + (r.R[bi.neck_01] as Quaternion) * (rh[bi.head] - rh[bi.neck_01]); r._setz(bi.head, kz)
	# Haende: im Bogen zum Griff, dann fest
	for s: String in ["l", "r"]:
		var e: float = gz[s]; r._fing_ist[s].ziel = griff_name if e > .92 and t < .9 else ("offen" if e > .15 and e < .92 else str(r._fing_ist[s].ziel) if t > .9 else "locker"); if e < .002: _el.erase(s); continue
		var ho: int = bi["hand_" + s]; var ax: Basis = r._handachse[s]; var R: Quaternion = r.R[ho]; var von := Basis(R * ax.x, R * ax.y, (R * ax.x).cross(R * ax.y)).orthonormalized(); var o0: Vector3 = (r.P[ho] as Vector3) + R * ax.x * .082 + R * ax.z * .030; var m: Array = mk[s]
		var b := Basis(von.get_rotation_quaternion().slerp(Basis(m[1], m[2], (m[1] as Vector3).cross(m[2])).orthonormalized().get_rotation_quaternion(), e)); var sch: Vector3 = r.P[bi["upperarm_" + s]]; var p0: Vector3 = (r.P[bi["lowerarm_" + s]] as Vector3) - (sch + (r.P[ho] as Vector3)) * .5; if p0.length() < .03: p0 = Vector3(0, -.2, 1)
		var ar := -1.0 if s == "l" else 1.0; var hz: Vector3 = o0.lerp(m[0], e) + Vector3(ar * .05, .10, .02) * sin(PI * e); var arm := [r.L[bi["upperarm_" + s]], r.L[bi["lowerarm_" + s]], r.L[ho]]; r._hand(s, hz, b.x, b.y, _ellbogen(s, p0.normalized().lerp((m[3] as Vector3).lerp(el[s], smoothstep(.55, .85, t)), e), (hz - sch).normalized()))
		if e < .36: weich_ein(r, s, arm, 1.0 - pow(1.0 - e / .36, 2.0))          # rund in den vollen Weg: mit Anlauf in beidem (Weg und Anteil) riss die Hand erst spaet und dann ruckartig los
	# Beine
	for x: Array in [[na, fn, qn], [fe, ff, qf]]:
		var s: String = x[0]; var fu: int = bi["foot_" + s]; var pol: Vector3 = _kn[s]
		if s == fe: pol = _spur([[.08, _kn[s]], [.29, Vector3(-sd * .62, .06, -.78)], [.38, Vector3(-sd * .86, .12, -.52)], [.46, Vector3(-sd * .90, .20, -.40)], [.55, Vector3(-sd * .82, .26, -.55)], [.65, Vector3(-sd * .52, .32, -.90)], [.80, ks[s]]], t)
		else: pol = pol.lerp(Vector3(sd * .30, .10, -1.0).normalized(), e1).lerp(ks[s], e2)
		r._ik(bi["thigh_" + s], bi["calf_" + s], fu, (x[1] as Vector3) - (x[2] as Quaternion) * _ballen(s), pol, r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fu, x[2]); L[bi["ball_" + s]] = _L[bi["ball_" + s]].slerp(Quaternion(Vector3.RIGHT, .55 * kippt * (1.0 - smoothstep(.28, .36, t)) if s == fe else 0.0), e1)
	r._sitz = clampf(1.0 - (h.y - hs.y) / maxf(H - hs.y, .05), 0.0, 1.0) * smoothstep(.45, .75, t)
	# zurueck in den Rahmen des Mopeds
	r._fk(); var pz := c * (r.P[0] as Vector3); L[0] = c * L[0]; r.wurzel = pz - rh[0]; r._fk()
## Greifbeginn: Der Arm aus der Haltung und der Arm am Griff liegen fast gleich, sind aber um die eigene Achse verschieden verdreht (bis 60 Grad). Das ueber den Weg verteilen
static func weich_ein(fig: Node3D, s: String, arm: Array, k: float) -> void:
	var j := 0
	for n: String in ["upperarm_", "lowerarm_", "hand_"]: var i: int = fig.bi[n + s]; fig.L[i] = (arm[j] as Quaternion).slerp(fig.L[i], k); j += 1
	fig._fk()
## Der Ellbogen dreht hoechstens so schnell um den Arm, wie ein Mensch das kann. Bei fast gestrecktem Arm schlug er sonst in einem Bild um
func _ellbogen(s: String, pol: Vector3, d: Vector3) -> Vector3:
	var q := pol - d * pol.dot(d); if q.length() < 1e-3: return pol
	if _el.has(s): var a: Vector3 = _el[s]; a -= d * a.dot(d); if a.length() > .05: var h := r.get_process_delta_time() * 10.0; a = a.normalized(); q = a.rotated(d, clampf(a.signed_angle_to(q, d), -h, h))
	_el[s] = q.normalized(); return _el[s]
var _el := {}
## Griff am Lenker: [Handmitte, Handgelenk -> Finger, Zeige- -> kleiner Finger, Ellbogen]. Neben dem Moped stehend greift die Hand etwas anders als im Sitzen
func _griff(s: String, d: Transform3D, sitz: Array, t: float, na: String) -> Array:
	var m: Transform3D = d * (r._marke("ik_hand_" + s) as Transform3D); var sg := -1.0 if s == "l" else 1.0; var qx := m.basis.x.normalized() * sg; var k := smoothstep(.55, .85, t)
	var vor := (Vector3(-seite * .10, -.45, -.88) if s == na else Vector3(-seite * .50, -.42, -.76)).normalized(); var pol := Vector3(seite * .85, -.45, .5) if s == na else Vector3(seite * -.10, -.9, .45)
	return [(m.origin + Vector3(0, .012, .008)).lerp(sitz[0], k), vor.slerp((sitz[1] as Vector3).normalized(), k), qx.lerp(sitz[2], k), pol]
