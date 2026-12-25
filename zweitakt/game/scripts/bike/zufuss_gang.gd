extends RefCounted
## HALTUNG ZU FUSS: Stehen, Gehen, Laufen, Drehen, Stufen, Fallen, Aufstehen. Arbeitet auf den Knochenhilfen von rider.gd. Fuer den eigenen Fahrer (zufuss.gd) und fuer Mitspieler (net/mitfahrer.gd).
##   var g := Gang.new(); g.an(rider, ort, gier)        ab jetzt fuehrt g die Figur: rider steht frei in der Welt
##   g.ort (Boden unter dem Koerper) · g.gier (0 = Norden, wie das Moped) · g.v (m/s nach vorn) · g.luft (Sekunden ohne Boden) · g.blick (Kopf: rechts +, hoch +)
##   g.bild(dt)                                          je Bild einmal. Schreibt Ort und Knochen
##   g.aus(rider)                                        Figur gehoert wieder dem Moped
## FUESSE: Jeder Fuss, der aufsetzt, bleibt in der WELT stehen, bis er wieder abhebt. Darum rutscht nichts, auch nicht in Kurven, am Hang und auf Stufen. Die Schrittfolge haengt am Weg, nicht an der Zeit.
const S := ["l", "r"]
var r: Node3D
var ort := Vector3.ZERO; var gier := 0.0; var v := 0.0; var luft := 0.0; var blick := Vector2.ZERO; var hocke := 0.0      ## hocke 0..1: in die Knie (Aufheben, Landung, Aufstehen)
var hand := 0.0                              ## 0..1: rechte Hand greift nach vorn unten (Lenker, Aufheben)
var tritt := Callable()                      ## func(ort: Vector3, laut: float): ein Fuss setzt auf
var rutsch := 0.0                            ## groesster Weg eines stehenden Fusses in der Welt (m), fuer dev/test_zufuss.gd
var _v := 0.0; var _ph := 0.0; var _geht := false; var _gk := 0.0; var _lk := 0.0; var _acc := 0.0; var _dreh := 0.0; var _gier_alt := 0.0; var _huefte := 0.0; var _hock := 0.0; var _wipp := Vector2.ZERO
var _fp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]; var _fn: Array[Vector3] = [Vector3.UP, Vector3.UP]; var _fg: Array[float] = [0.0, 0.0]; var _von: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]; var _von_g: Array[float] = [0.0, 0.0]
var _schw: Array[bool] = [false, false]; var _u: Array[float] = [0.0, 0.0]; var _kipp: Array[float] = [0.0, 0.0]; var _arm: Array[float] = [0.0, 0.0]; var _hub: Array[float] = [0.0, 0.0]; var _zn: Array[Vector3] = [Vector3.UP, Vector3.UP]; var _zy: Array[float] = [0.0, 0.0]; var _zt: Array[float] = [0.0, 0.0]
var _gewicht := 0.0; var _st_w := 1.0; var _st_t := 2.0; var _kopf := Vector2.ZERO; var _bz := 0.0; var _hx := .09; var _lm := .85
var _mz := 0.0; var _md := .3; var _ml: Array[Quaternion] = []; var _mw := Vector3.ZERO; var _q: PhysicsRayQueryParameters3D

func an(rider: Node3D, p: Vector3, g: float) -> void:
	r = rider; ort = p; gier = g; _gier_alt = g; v = 0.0; _v = 0.0; _geht = false; _gk = 0.0; _lk = 0.0; luft = 0.0; _hock = 0.0
	var alt: Transform3D = r.global_transform; merke(alt, .28); r.set("gang", self); r.set("_stehend", false); r.set("_versetzt", false); r.set("_auf", 1.0); r.set("schieben_k", 0.0); r.top_level = true; r.global_transform = lage()
	_masse(); _hin()
func _masse() -> void:
	_bz = r.rh[r.bi.ball_l].z; _hx = absf(r.rh[r.bi.thigh_l].x); var l: Vector2 = r.laenge.thigh_l; _lm = (l.x + l.y) * .992; _huefte = r._hip0.y
	if _q == null: _q = PhysicsRayQueryParameters3D.new(); _q.collision_mask = 3; _q.hit_from_inside = false
## Beide Fuesse an den Ruheplatz (nach einem Sprung im Raum)
func _hin() -> void:
	for i in 2: _fp[i] = _ruhe(i); _fg[i] = gier; _schw[i] = false; _u[i] = 0.0; _kipp[i] = 0.0; _boden(i, _fp[i]); _fp[i].y = _zy[i]; _fn[i] = _zn[i]
func setze(p: Vector3, g: float) -> void: ort = p; gier = g; _gier_alt = g; _mz = 0.0; r.global_transform = lage(); _hin()
func aus() -> void:
	if r == null or not is_instance_valid(r): return
	r.set("gang", null); r.top_level = false; r.transform = Transform3D.IDENTITY; r = null
func lage() -> Transform3D: return Transform3D(Basis(Vector3.UP, gier), ort)
## Jetzige Haltung festhalten und in sek weich in die neue uebergehen. x = Lage der Figur, in der die jetzige Haltung gilt
func merke(x: Transform3D, sek: float) -> void:
	_ml = r.L.duplicate(); var d := lage().affine_inverse() * x; var q := d.basis.orthonormalized().get_rotation_quaternion(); var pe: Vector3 = d * (r.rh[0] + r.wurzel); _ml[0] = q * (r.R[0] as Quaternion); _mw = pe - r.rh[0]; _mz = 1.0; _md = maxf(sek, .05)
## Aus der Sturzpuppe heraus: vorher Lage merken, dann rider.ragdoll(false)
func aus_puppe(p: Vector3, g: float, sek := 1.15) -> void:
	var alt: Transform3D = r.global_transform; var l: Array[Quaternion] = r.L.duplicate(); var rr: Quaternion = r.R[0]; var w: Vector3 = r.wurzel
	r.ragdoll(false); r.set("gang", self); r.top_level = true; ort = p; gier = g; _gier_alt = g; v = 0.0; _v = 0.0; _geht = false; _gk = 0.0; _lk = 0.0; luft = 0.0; r.global_transform = lage(); _masse(); _hin()
	r.L = l; r.R[0] = rr; r.wurzel = w; merke(alt, sek); _hock = 1.0; hocke = 1.0

func _ruhe(i: int) -> Vector3: var sg := -1.0 if i == 0 else 1.0; return lage() * Vector3(sg * .098, 0, _bz)
func _boden(i: int, p: Vector3) -> void:
	_zy[i] = ort.y; _zn[i] = Vector3.UP; if not r.is_inside_tree(): return
	var sp := r.get_world_3d().direct_space_state; if sp == null: return
	_q.from = Vector3(p.x, ort.y + .62, p.z); _q.to = Vector3(p.x, ort.y - .62, p.z); var t := sp.intersect_ray(_q)
	if not t.is_empty() and t.normal.y > .55: _zy[i] = t.position.y; _zn[i] = t.normal
static func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))
## Schrittlaenge (Fuss zu Fuss) und Anteil, den ein Fuss am Boden ist
static func schritt(t: float) -> float: return .73 * pow(maxf(t, .12) / 1.7, .60) if t < 1.7 else lerpf(.73, 1.72, clampf((t - 1.7) / 3.4, 0.0, 1.0))
static func stand(t: float) -> float: return lerpf(.59, .29, smoothstep(1.9, 3.4, t))

func bild(dt: float) -> void:
	if r == null or not is_instance_valid(r) or r.skel == null or r.get("_puppe"): return
	dt = clampf(dt, .0005, .05); r._t += dt; r.global_transform = lage()
	var va := maxf(v, 0.0); _acc = _weich(_acc, clampf((va - _v) / dt, -8.0, 8.0), dt, 6.0); _v = va; _dreh = _weich(_dreh, clampf(wrapf(gier - _gier_alt, -PI, PI) / dt, -8.0, 8.0), dt, 9.0); _gier_alt = gier
	_lk = _weich(_lk, smoothstep(2.0, 3.3, _v), dt, 8.0); _gk = _weich(_gk, smoothstep(.10, .9, _v), dt, 9.0); _hock = _weich(_hock, hocke, dt, 7.0 if hocke < _hock else 11.0)
	_fuesse(dt); _pose(dt); r._fertig(dt)

func _heben(i: int) -> void: _schw[i] = true; _u[i] = 0.0; _von[i] = _fp[i]; _von_g[i] = _fg[i]
func _setzen(i: int, laut: float) -> void:
	_schw[i] = false; _u[i] = 0.0; _fn[i] = _zn[i]
	if tritt.is_valid(): tritt.call(_fp[i], laut)

func _fuesse(dt: float) -> void:
	if luft > .10:                                                                       # in der Luft: die Beine haengen unter dem Koerper
		_geht = false
		for i in 2: _schw[i] = true; _fp[i] = _fp[i].lerp(_ruhe(i) + Vector3.UP * (.10 + .06 * i) + lage().basis * Vector3(0, 0, -.06 + .16 * i), 1.0 - exp(-dt * 14.0)); _fg[i] = gier; _von[i] = _fp[i]; _von_g[i] = gier; _u[i] = .7; _kipp[i] = _weich(_kipp[i], -.45, dt, 10.0); _hub[i] = 0.0
		return
	var vor := Basis(Vector3.UP, gier) * Vector3.FORWARD; var st := stand(_v); var sl := schritt(_v)
	if not _geht and _v > .30:
		_geht = true; var a := 0 if (_fp[0] - ort).dot(vor) <= (_fp[1] - ort).dot(vor) else 1      # der hintere Fuss geht zuerst
		if _schw[0] != _schw[1]: a = 0 if _schw[0] else 1
		_ph = fposmod(st + .001 - .5 * a, 1.0); if _schw[a]: _ph = fposmod(_ph + _u[a] * (1.0 - st), 1.0)
	elif _geht and _v < .16: _geht = false
	if _geht:
		_ph = fposmod(_ph + _v * dt / (2.0 * sl), 1.0); var nach := 0.0                           # steht ein Fuss weiter hinten, als er zum Takt duerfte (Anfahren, Drehen): Schritt frueher
		for i in 2: if not _schw[i]: var p := fposmod(_ph + .5 * i, 1.0); if p < st: nach = maxf(nach, minf((st * sl - .07 * _lk - _bz * lerpf(.42, .3, _lk) - (_fp[i] - ort).dot(vor)) / (2.0 * sl), st + .02) - p)
		if nach > .03: _ph = fposmod(_ph + (nach - .03) * (1.0 - exp(-dt * 14.0)), 1.0)
	for i in 2:
		var sg := -1.0 if i == 0 else 1.0; var alt := _fp[i]; var ziel := _ruhe(i); var kz := 0.0
		if _geht:
			var p := fposmod(_ph + .5 * i, 1.0); var am := st * sl - .07 * _lk
			if p < st:
				if _schw[i]: _fp[i].y = _zy[i]; _setzen(i, lerpf(.45, 1.0, _lk))
				var q := p / st; kz = lerpf(.27, .06, _lk) * (1.0 - smoothstep(0.0, .22, q)) - lerpf(.95, .95, _lk) * smoothstep(lerpf(.50, .42, _lk), 1.0, q)
			else:
				if not _schw[i]: _heben(i)
				_u[i] = maxf(_u[i], (p - st) / (1.0 - st)); var breit := lerpf(.078, .045, _lk)
				ziel = ort + vor * ((1.0 - p) * 2.0 * sl + am - _bz * lerpf(.42, .3, _lk)) + lage().basis * Vector3(sg * breit, 0, 0); _schwung(i, ziel, _u[i], lerpf(.055, .15, _lk), dt)
				kz = lerpf(lerpf(-.95, lerpf(-.80, -1.25, _lk), smoothstep(0.0, .28, _u[i])), lerpf(.27, .06, _lk), smoothstep(.25, .88, _u[i]))
		elif _schw[i]:
			_u[i] = minf(1.0, _u[i] + dt / .27); _schwung(i, ziel, _u[i], .045, dt); kz = -.30 * sin(PI * _u[i]); if _u[i] >= 1.0: _fp[i].y = _zy[i]; _setzen(i, .25)
		else:
			var d := Vector2(ziel.x - _fp[i].x, ziel.z - _fp[i].z).length(); var w := absf(wrapf(_fg[i] - gier, -PI, PI))
			if not _schw[1 - i] and (d > .15 or w > .45 or absf(_fp[i].y - ort.y) > .5): _heben(i)
		_kipp[i] = _weich(_kipp[i], kz, dt, 32.0)
		if not _schw[i]: rutsch = maxf(rutsch, Vector2(alt.x - _fp[i].x, alt.z - _fp[i].z).length() if _hub[i] == -1.0 else 0.0); _hub[i] = -1.0
		else: _hub[i] = 0.0

## Fuss in der Luft: Welt-Bogen vom Abheben zum Ziel, hebt sich ueber Kanten
func _schwung(i: int, ziel: Vector3, u: float, hoch: float, dt: float) -> void:
	_zt[i] -= dt; if _zt[i] <= 0.0 or u > .8: _zt[i] = .04; _boden(i, ziel)
	var s := u * u * (3.0 - 2.0 * u); var a := _von[i]; var dy := _zy[i] - a.y; var hy := smoothstep(0.0, .55, u) if dy > 0.0 else smoothstep(.42, 1.0, u)
	_fp[i] = Vector3(lerpf(a.x, ziel.x, s), a.y + dy * hy + (hoch + (.20 if dy > 0.0 else .35) * absf(dy)) * sin(PI * minf(u * 1.06, 1.0)) * (1.0 + .9 * _lk * (1.0 - u)), lerpf(a.z, ziel.z, s)); _fg[i] = lerp_angle(_von_g[i], gier, smoothstep(.1, .9, u))

func _pose(dt: float) -> void:
	var inv := lage().affine_inverse(); var st := stand(_v); var at := sin(r._t * lerpf(1.45, 3.4, _gk)); var ruhig := 1.0 - _gk
	_st_t -= dt; if _st_t <= 0.0: _st_w = -signf(_st_w) * randf_range(.45, 1.0); _st_t = randf_range(3.0, 7.0)
	_gewicht = _weich(_gewicht, _st_w * .8 * ruhig, dt, 1.6)
	# Fuesse im Figurraum, Beinrichtung vor/zurueck
	var f: Array[Vector3] = [inv * _fp[0], inv * _fp[1]]; var vorn: Array[float] = [0.0, 0.0]; var spanne := maxf(st * schritt(_v), .18)
	for i in 2: vorn[i] = clampf((_bz - f[i].z) / spanne, -1.2, 1.2)
	# Huefte: Gewicht geht ueber den stehenden Fuss, Hoehe so, dass beide Beine reichen
	var mitte := cos(TAU * (_ph - st * .5)); var doppelt := cos(2.0 * TAU * (_ph - st * .5)); var so := float(r.masse.get("sohle", .027)); var steh: float = r._hip0.y - .022 + so
	var hx := _gewicht * .032 - mitte * lerpf(.022, .012, _lk) * _gk; var hy := steh - absf(_gewicht) * .006 - .030 * _gk - .040 * _lk + (doppelt * lerpf(.016, -.034, _lk)) * _gk - .40 * _hock; var hz := .012 - .05 * _lk - .06 * _hock
	var neig := clampf(-_dreh * _v * .035, -.22, .22) * _gk                                                  # legt sich in die Kurve (rechts +)
	hx += neig * .25
	for i in 2:
		var sg := -1.0 if i == 0 else 1.0; var k := _knoechel(i, f[i]); var w := 1.0; if _schw[i]: w = maxf(smoothstep(.55, 1.0, _u[i]), 1.0 - smoothstep(0.0, .25, _u[i]))
		if luft > .1: w = 0.0
		var dx := Vector2(k.x - (hx + sg * _hx), k.z - hz).length(); var g := k.y + sqrt(maxf(_lm * _lm - dx * dx, .09)) + .012; if g < hy: hy = lerpf(hy, g, w)
	_huefte = _weich(_huefte, maxf(hy, .42), dt, 34.0) if _mz <= 0.0 or _mz < 1.0 else hy
	var N := -.015 + at * .006 * ruhig + .035 * _gk + .15 * _lk + clampf(_acc, -5.0, 5.0) * .022 + .95 * _hock + .10 * clampf(luft * 3.0, 0.0, 1.0); var yaw := (vorn[1] - vorn[0]) * .5 * lerpf(.13, .22, _lk) * _gk + _kopf.x * .22 * ruhig
	var roll := -_gewicht * .05 + neig - mitte * .02 * _gk; r._oberkoerper(Vector3(hx, _huefte, hz), N, roll, yaw, lerpf(-.02, -.07, _lk) + .35 * _hock)
	# Becken dreht mit dem vorderen Bein und sinkt auf der freien Seite
	r.L[0] = Quaternion(Vector3.UP, (vorn[1] - vorn[0]) * .5 * .14 * _gk) * Quaternion(Vector3.BACK, _gewicht * .055 - mitte * .045 * _gk) * r.L[0]; r._fk()
	_kopf = _kopf.lerp(Vector2(clampf(blick.x, -1.15, 1.15) * lerpf(1.0, .55, _lk), clampf(blick.y, -.6, .5)), 1.0 - exp(-dt * 6.0))
	r._kopf(_kopf.x + sin(r._t * .37) * .05 * ruhig, _kopf.y * .8 - .02 - .5 * _hock, neig * .3 + sin(r._t * .33) * .02 * ruhig)
	for i in 2:
		var s: String = S[i]; var sg := -1.0 if i == 0 else 1.0; _arm[i] = _weich(_arm[i], vorn[1 - i] * _gk, dt, 16.0); var a := _arm[i]
		r._schulter(s, .015 + at * .012 * ruhig + .03 * _lk, a * .10 * _gk); var sch: Vector3 = r.P[r.bi["upperarm_" + s]]; var la: Vector2 = r.laenge["upperarm_" + s]
		var oa := lerpf(.045 + .40 * a, -.42 + .62 * a, _lk) + N * .25 + .55 * _hock; var beug := lerpf(.16 + .16 * maxf(a, 0.0), 1.62 + .18 * a, _lk) + .25 * _hock + .8 * clampf(luft * 2.5, 0.0, 1.0)
		var auss := sg * lerpf(.13, .20, _lk) + sg * .5 * clampf(luft * 2.5, 0.0, 1.0); var inn := lerpf(-sg * .02, -sg * .34, _lk)
		var d1 := Vector3(auss, -cos(oa), -sin(oa)).normalized(); var d2 := Vector3(inn, -cos(oa + beug), -sin(oa + beug)).normalized(); var eb := sch + d1 * la.x; var ziel := eb + d2 * (la.y + .08); var q := Vector3(sg * lerpf(.25, .05, _lk), -sin(oa + beug), cos(oa + beug)); var pol := eb - (sch + ziel) * .5; if pol.length() < .02: pol = Vector3(sg * .3, 0, 1)
		var gr := "locker" if _lk < .5 else "faust"; var vo := d2 + Vector3(0, 0, -.05)
		if hand > .01 and i == 1: var e := smoothstep(0.0, 1.0, hand); ziel = ziel.lerp(sch + Vector3(.10, -.30 - .18 * _hock, -.40), e); vo = vo.lerp(Vector3(0, -.45, -.9), e); q = q.lerp(Vector3(1, 0, 0), e); pol = pol.lerp(Vector3(.6, -.6, .4), e)
		elif i == 1 and r._emo_k > .01 and r._emo in ["winken", "jubel", "daumen"]:
			var e := smoothstep(0.0, 1.0, r._emo_k); var wi: float = sin(r._t * 9.5); var z2 := sch + Vector3(.24 + .06 * wi, .30, -.12); var v2 := Vector3(.10 + .28 * wi, 1.0, -.06); var q2 := Vector3(1.0, 0, .1); ziel = ziel.lerp(z2, e) + Vector3(.16, 0, -.06) * sin(PI * e); vo = vo.slerp(v2.normalized(), e); q = q.lerp(q2, e); pol = pol.lerp(Vector3(.8, -.7, .2), e); if e > .35: gr = "offen"
		r._fing_ist[s].ziel = gr; r._hand(s, ziel, vo.normalized(), q, pol)
	for i in 2:
		var s: String = S[i]; var sg := -1.0 if i == 0 else 1.0; var ki := _kipp_ganz(i); var gz := -wrapf(_fg[i] - gier, -PI, PI) * sg; var z := f[i]; z.y += .15 * sin(maxf(_kipp[i], 0.0))
		r._bein_ik(s, z, ki, gz + lerpf(.14, .05, _gk), Vector3(sg * lerpf(.18, .05, _gk) + sg * .25 * _hock, .1, -1.0))
		r.L[r.bi["ball_" + s]] = Quaternion(Vector3.RIGHT, clampf(-_kipp[i], 0.0, .95) * (1.0 - smoothstep(.05, .45, _u[i]) if _schw[i] else 1.0))      # beim Abrollen bleiben die Zehen am Boden
	r._emo_t = maxf(r._emo_t - dt, 0.0); r._emo_k = _weich(r._emo_k, 1.0 if r._emo_t > .25 else 0.0, dt, 8.0); r._sitz = _weich(r._sitz, _hock * .6, dt, 6.0); r._wind = r._wind.lerp(Vector3(sin(r._t * .31) * 1.2 * ruhig, 0, 1.0 + _v * 1.3), minf(1.0, dt * 3.0)); r._fk()
	if _mz > 0.0 and _ml.size() == r.L.size():
		_mz = maxf(0.0, _mz - dt / _md); var k := smoothstep(0.0, 1.0, 1.0 - _mz); for i in _ml.size(): r.L[i] = _ml[i].slerp(r.L[i], k)
		r.wurzel = _mw.lerp(r.wurzel, k); r._fk()

## Fuss nach vorn/hinten gekippt, dazu die Neigung des Bodens unter ihm
func _kipp_ganz(i: int) -> float:
	var n := _fn[i] if not _schw[i] else _fn[i].slerp(_zn[i], clampf(_u[i], 0.0, 1.0)); var fv := Basis(Vector3.UP, _fg[i]) * Vector3.FORWARD; var hang := clampf(-atan2(n.dot(fv), n.y), -.5, .5); return _kipp[i] + hang * (1.0 if _kipp[i] > -.3 else .5)
func _knoechel(i: int, z: Vector3) -> Vector3:
	var s: String = S[i]; var g := Quaternion(Vector3.UP, wrapf(_fg[i] - gier, -PI, PI)) * Quaternion(Vector3.RIGHT, _kipp_ganz(i)); var fu: int = r.bi["foot_" + s]; var ba: Vector3 = r.rh[r.bi["ball_" + s]]; ba.y = r.rh[fu].y - r._sohle; return z - g * (ba - r.rh[fu])
