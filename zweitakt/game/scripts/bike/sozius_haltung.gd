extends RefCounted
## HINTEN SITZEN: haelt sich am Fahrer fest, lehnt sich mit in die Kurve, schaut am Helm vorbei. Eine je Mitfahrer, gehoert net/sozius.gd.
##   an(rider, moped, seite, gleich) · bild(dt) je Bild · ab() · phase "auf" | "sitzt" | "ab" | "unten" · platz() -> Lage neben dem Moped (Welt) · geste("klopfen" | "jubel" | "angst")
## Gerechnet wird im Rahmen des fremden Mopeds: Die Figur liegt genau auf dessen Bild, sie kann also nie nachhinken oder zittern.
const AufAb := preload("res://scripts/bike/sozius_aufab.gd")
const Platz := preload("res://scripts/bike/sozius_platz.gd")
const AUF_S := 1.7; const AB_S := 1.55
var r: Node3D; var moped: Node3D; var auf_ab: RefCounted; var phase := "auf"; var seite := -1.0
var blick := Vector2.INF                  ## (gier, nick) wohin er schaut, INF = von selbst
var _t := 0.0; var _fest := 0.0; var _yaw := 1.0; var _whe_t := 0.0; var _geste := ""; var _ges_t := 0.0; var _ges_k := 0.0; var _m := {}; var _bl := Vector2.ZERO; var _lang := .1; var _fern := 0.0
func an(rider: Node3D, m: Node3D, sd := -1.0, gleich := false) -> void:
	r = rider; moped = m; seite = sd; if auf_ab == null or auf_ab.r != r: auf_ab = AufAb.new(r)
	auf_ab.seite = seite; auf_ab.moped = moped; auf_ab.lage_m = _lage(); auf_ab.fahrer = _fahrer(); _marken(); if _m.is_empty(): return
	auf_ab.marken = _m; auf_ab.vergiss(); auf_ab.los(); if not gleich and r.is_inside_tree() and (r.global_transform * (r.P[0] as Vector3)).distance_to(platz().origin) < 2.2: auf_ab.merke(auf_ab.rahmen())          # von weiter weg wuerde er heranfliegen
	auf_ab.boden_y = _boden_y(); phase = "sitzt" if gleich else "auf"; _t = 0.0; r.set("gang", self); r.set("_stehend", false); r.set("_versetzt", false); r.set("_ab", false); r.set("_auf", 1.0); r.top_level = true; r.helm_ab(false)
func ab() -> void:
	if phase in ["ab", "unten"]: return
	_t = 0.0 if phase == "sitzt" else AB_S * (1.0 - _t / AUF_S); phase = "ab"; auf_ab.vergiss(); auf_ab.los(); auf_ab.lage_m = _lage(); auf_ab.boden_y = _boden_y()
func geste(g: String) -> void: _geste = g; _ges_t = {klopfen = .9, jubel = 1.6, angst = 1.2}.get(g, 1.0)
func _fahrer() -> Node3D: var f: Variant = moped.get("rider") if is_instance_valid(moped) else null; return f if f is Node3D and is_instance_valid(f) and f.get("skel") != null and f.get("gang") == null and not f.get("_puppe") else null
func _lage() -> Transform3D: return moped.get_global_transform_interpolated() if moped.is_physics_interpolated_and_enabled() else moped.global_transform
func _marken() -> void: var m := Platz.marken(moped); if not m.is_empty(): _m = m
## Boden am Standplatz, im Rahmen des Mopeds
func _boden_y() -> float:
	var u: Transform3D = auf_ab.rahmen(); auf_ab.boden_y = 0.0; var p: Vector3 = (u * auf_ab.platz()).origin; var w := moped.get_world_3d(); if w == null: return 0.0
	var f := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .8, p - Vector3.UP * .8, 3); if moped is CollisionObject3D: f.exclude = [(moped as CollisionObject3D).get_rid()]
	var h := w.direct_space_state.intersect_ray(f); return clampf((h.position as Vector3).y - p.y, -.35, .35) if h.size() else 0.0
## Wo er sitzt (Welt)
func lage() -> Transform3D: var x := _lage(); return Transform3D(x.basis, x * (_m.get("sitz", Vector3(0, .8, .6)) as Vector3 - Vector3(0, .8, 0)))
func platz() -> Transform3D: var u: Transform3D = auf_ab.rahmen(); return u * auf_ab.platz()
func bild(dt: float) -> void:
	if not is_instance_valid(r) or not is_instance_valid(moped) or r.skel == null or r.get("_puppe") or phase == "unten" or not is_same(r.get("gang"), self): return
	dt = clampf(dt, .0005, .05); var ka := r.get_viewport().get_camera_3d() if r.is_inside_tree() else null; var x := _lage(); r.global_transform = x
	if phase == "sitzt" and ka: _fern += dt; var fe := ka.global_position.distance_squared_to(x.origin); if fe > 2025.0 and _fern < (.033 if fe < 19600.0 else .16): return          # weit weg: seltener neu rechnen, die Lage stimmt trotzdem jedes Bild
	if phase == "sitzt" and _fern > dt: dt = minf(_fern, .05)
	_fern = 0.0; r._t += dt; if _m.is_empty() or Engine.get_process_frames() % 30 == 0: _marken(); if _m.is_empty(): return
	var fa := _fahrer(); auf_ab.marken = _m; auf_ab.fahrer = fa; auf_ab.lage_m = x; var st: RefCounted = moped.st; r._dynamik(st, dt); _sitzen(st, fa, dt)
	if phase == "auf":
		_t += dt; auf_ab.bild(clampf(_t / AUF_S, 0.0, 1.0)); if _t >= AUF_S: phase = "sitzt"; auf_ab.vergiss()
	elif phase == "ab":
		_t += dt; auf_ab.bild(clampf(1.0 - _t / AB_S, 0.0, 1.0)); if _t >= AB_S: phase = "unten"; _steht(); return
	else: r._sitz = 1.0
	r._fertig(dt)
## Ganz unten: Die Figur gehoert ab jetzt dem Boden. Haltung und Ort bleiben genau, nur gerechnet wird sie nun vom Stehplatz aus (wie rider._abgestiegen)
func _steht() -> void:
	r._fertig(.016); var p := platz(); var z := p.affine_inverse() * r.global_transform; var q := z.basis.orthonormalized().get_rotation_quaternion(); var pe: Vector3 = z * ((r.rh[0] as Vector3) + (r.wurzel as Vector3)); r.L[0] = q * (r.L[0] as Quaternion); r.wurzel = pe - (r.rh[0] as Vector3); r.global_transform = p; r._fk()
static func _pkt(f: Node3D, i: int, q: Vector3) -> Vector3: return (f.P[i] as Vector3) + (f.R[i] as Quaternion) * q
func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))
func _sitzen(st: RefCounted, fa: Node3D, dt: float) -> void:
	var bi: Dictionary = r.bi; _ges_t = maxf(0.0, _ges_t - dt); _ges_k = _weich(_ges_k, 1.0 if _ges_t > .2 else 0.0, dt, 9.0)
	_whe_t = _whe_t + dt if st.wheelie else 0.0; if _whe_t > .7 and _whe_t < .75 and _ges_t <= 0.0: geste("jubel")
	if st.stoppie and r._sto > .5 and _ges_t <= 0.0: geste("angst")
	_fest = _weich(_fest, clampf(r._gas * 1.1 * smoothstep(1.0, 6.0, absf(st.speed)) + r._whe * .8 + r._sto + r._air + (1.0 if _geste == "angst" and _ges_t > 0.0 else 0.0), 0.0, 1.0), dt, 5.0)
	var h: Vector3 = _m.sitz + Vector3(float(st.body_x) * .02 + r._kurv * .045, .095 + maxf(-r._n.y, -.012) * .9 + r._air * .05 + maxf(r._str.y, -.006), .02 - _fest * .03 + .02 * r._sto)
	var roll: float = r._kurv * .10 + r._n.z * 1.1 + r._str.z; var yaw: float = r._schau * .15; var ar: Vector2 = r.laenge.upperarm_l; var al := ar.x + ar.y
	# Haende vor dem Bauch des Fahrers, sonst am Halter hinter dem Sitz
	var zl: Vector3 = _m.hand_l; var zr: Vector3 = _m.hand_r; var vl := Vector3(0, -.35, .93); var vr := vl; var ql := Vector3(-1, 0, 0); var qr := Vector3(1, 0, 0); var kopf_f := Vector3(0, 1.6, .2); var halt := fa != null and float(fa._auf) >= 1.0
	if halt:
		var sp: int = fa.bi.spine_01; var dq: Quaternion = fa.R[sp]; var ba := _pkt(fa, sp, Vector3(0, .055, -.168)); kopf_f = _pkt(fa, fa.bi.head, Vector3(0, .09, -.02)); var x := dq * Vector3.RIGHT; var v := dq * Vector3.FORWARD; var o := dq * Vector3.UP
		zl = ba - x * .065 + o * .015; zr = ba + x * .055 - o * .030 + v * .012; vl = x + v * .10 - o * .10; vr = -x + v * .10 - o * .05; ql = -o - x * .10; qr = -o + x * .05
	var N: float = lerpf(.10, .30, _fest) - r._n.x * .55 + r._tuck * .12 + r._str.x; var bn := .12 - .2 * maxf(0.0, N)
	for i in 5:
		r._oberkoerper(h, N, roll, yaw, bn); var zu := maxf((r.P[bi.upperarm_l] as Vector3).distance_to(zl), (r.P[bi.upperarm_r] as Vector3).distance_to(zr)) - .97 * al
		if zu <= 0.0: break
		N += zu * 1.7
	# Brust nicht in den Ruecken: Abstand halten, notfalls weniger vorbeugen
	if halt:
		var br: Vector3 = _pkt(r, bi.spine_03, Vector3(0, .02, -.13)); var ru: Vector3 = _pkt(fa, fa.bi.spine_03, Vector3(0, .02, .125)); var eng_ := ru.z + .012 - br.z; if eng_ > 0.0: h.z += minf(eng_, .09); r._oberkoerper(h, N, roll, yaw, bn)
	# Helm an Helm vermeiden: seitlich vorbeischauen, in der Kurve innen
	var se := signf(r._schau) if absf(r._schau) > .05 else signf(_yaw) if _yaw != 0.0 else 1.0; _yaw = _weich(_yaw, se, dt, 2.2); var ko := _pkt(r, bi.head, Vector3(0, .09, -.02)); var ab_ := Vector2(ko.x - kopf_f.x, ko.z - kopf_f.z).length(); var eng := clampf((.42 - ab_) / .16, 0.0, 1.0) if halt else 0.0
	h.z += .035 * eng * eng; roll += _yaw * (.10 + .20 * eng); r._oberkoerper(h, N - .05 * eng, roll, yaw + _yaw * .10, bn)
	var ruhig := clampf(1.0 - absf(st.speed) * .05, .25, 1.0); var ky: float = r._schau * .7 + _yaw * (.22 + .10 * eng) + sin(r._t * .37) * .30 * ruhig; var kn: float = -minf(float(st.pitch), 1.75) * .5 + .02 + clampf(r._n.x * .34, -.11, .11) - r._str.x * .55; var kr: float = -float(st.lean) * .62 + _yaw * .08
	if blick != Vector2.INF: _bl = Vector2(lerp_angle(_bl.x, clampf(blick.x, -1.35, 1.35), 1.0 - exp(-dt * 6.0)), _weich(_bl.y, clampf(blick.y, -.7, .6), dt, 6.0)); ky = _bl.x; kn = _bl.y
	if _geste == "angst": kn = lerpf(kn, -.45, _ges_k); ky = lerpf(ky, _yaw * .9, _ges_k)
	r._kopf(ky, kn, kr)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ziel := zl if s == "l" else zr; var vor := (vl if s == "l" else vr).normalized(); var q := ql if s == "l" else qr; var pol := Vector3(sg * 1.0, -.38, .25); r._schulter(s, .05 + .06 * _fest, .22 + .10 * _fest); var gr := "umarmung" if halt else "lenker"; var e := 0.0; var z2 := ziel; var v2 := vor; var q2 := q; var f2 := gr; var sch: Vector3 = r.P[bi["upperarm_" + s]]
		if _geste == "jubel" and s == "l": e = _ges_k; z2 = sch + Vector3(-.17, .47 + .05 * sin(r._t * 12.0), -.02 + .05 * sin(r._t * 6.0)); v2 = Vector3(-.15, 1.0, -.05); q2 = Vector3(-.3, 0, 1.0); f2 = "faust"
		elif _geste == "klopfen" and s == "r" and halt: e = _ges_k; z2 = (fa.P[fa.bi.upperarm_r] as Vector3) + Vector3(-.03, .10 + .05 * absf(sin(r._t * 11.0)), .03); v2 = Vector3(-.25, -.15, -.95); q2 = Vector3(1.0, .1, -.2); f2 = "offen"
		if e > .01: ziel = ziel.lerp(z2, smoothstep(0.0, 1.0, e)) + Vector3(sg * .16, 0, .03) * sin(PI * e); vor = vor.slerp(v2.normalized(), e); q = q.lerp(q2, e); pol = pol.lerp(Vector3(sg, -.5, .3), e); gr = f2 if e > .35 else "locker"
		r._fing_ist[s].ziel = gr; r._hand(s, ziel, vor, q, pol)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var z: Vector3 = _m["fuss_" + s] + Vector3(0, .005, -.015); r._bein_ik(s, z, -.03 - .10 * _fest, .14, Vector3(sg * (.42 - .14 * _fest + maxf(sg * r._kurv, 0.0) * .25), .40, -1.0))
