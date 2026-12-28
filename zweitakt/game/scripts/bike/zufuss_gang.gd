extends RefCounted
## HALTUNG ZU FUSS: Stehen, Gehen, Laufen, Drehen, Stufen, Springen, Fallen, Aufstehen. Arbeitet auf den Knochenhilfen von rider.gd. Fuer den eigenen Fahrer (zufuss.gd) und fuer Mitspieler (net/mitfuss.gd).
##   var g := Gang.new(); g.an(rider, ort, gier)        ab jetzt fuehrt g die Figur: rider steht frei in der Welt
##   g.ort (Boden unter dem Koerper) · g.gier (0 = Norden, wie das Moped) · g.v (m/s nach vorn) · g.luft (Sekunden ohne Boden) · g.blick (Kopf: rechts +, hoch +)
##   g.springe(v) Absprung beginnt JETZT (kurz einfedern, dann hebt der Koerper ab) · g.stuetz (Weltort) + g.stuetz_k 0..1: linke Hand liegt auf der Mauerkante
##   g.bild(dt)                                          je Bild einmal. Schreibt Ort und Knochen
##   g.aus(rider)                                        Figur gehoert wieder dem Moped
## BEWEGUNG: echte Aufnahmen (assets/models/figuren/gang.bin, gerechnet von tools/gang_daten.py; Quelle ACCAD, Ohio State University, CC BY 3.0). Vier Schleifen (gehen 1,27 und 1,74 m/s, laufen 3,98 und 4,81 m/s)
##   werden nach dem Tempo gemischt, alle setzen bei Takt 0 den linken und bei .5 den rechten Fuss auf. Der Takt haengt am Weg, nicht an der Zeit.
## FUESSE: Jeder Fuss, der aufsetzt, bleibt in der WELT stehen, bis er wieder abhebt. Darum rutscht nichts, auch nicht in Kurven, am Hang und auf Stufen.
const DATEI := "res://assets/models/figuren/gang.bin"
const S := ["l", "r"]
const ZAHL := 19                             ## Kanaele je Bild: 0 Beckenort, 1 Becken, 2 Wirbel (3x), 3 Hals, 4 Kopf, 5/6 Schluesselbein, 7/8 Oberarm, 9/10 Unterarm, 11/12 Hand, 13/14 Punkt unter dem Ballengelenk (y = 0: Zehen flach am Boden, w = Zehen), 15/16 Fuss, 17/18 Knierichtung
const GEHT := ["gehen1", "gehen2", "laufen1", "laufen2"]
static var _d := PackedVector4Array(); static var _c := {}; static var _gv := PackedFloat32Array(); static var _gw := PackedFloat32Array(); static var _gs := PackedFloat32Array(); static var _ga := PackedInt32Array()
const AufAb := preload("res://scripts/bike/auf_ab.gd")
var r: Node3D
var ort := Vector3.ZERO; var gier := 0.0; var v := 0.0; var luft := 0.0; var blick := Vector2.ZERO; var hocke := 0.0      ## hocke 0..1: in die Knie (Aufheben, Landung, Aufstehen)
var hand := 0.0                              ## 0..1: rechte Hand greift nach vorn unten (Lenker, Aufheben)
var faellt := 9.0                            ## Sekunden bis zum Boden, wenn der Koerper gerade faellt (zufuss.gd weiss es): Beine strecken sich zur Landung
var stuetz := Vector3.ZERO; var stuetz_k := 0.0
var beuge := 0.0                             ## Bogenmass: Oberkoerper beugt sich vor (Tanken, Arbeiten am Moped)
## Haende an echten Dingen: {l|r: {x Weltlage: Ursprung = Handmitte am Griff, basis.x = Handgelenk -> Finger, basis.y = Zeige- -> kleiner Finger, k 0..1, f Fingerhaltung (rider.gd GRIFF), pol Ellenbogen im Figurraum}}. bild_vor(dt) laeuft vor, bild_nach() nach jedem Bild (tank_bild.gd)
var greif := {}; var bild_vor := Callable(); var bild_nach := Callable()
var huerde := false; var hu_ort := Vector3.ZERO; var hu_vor := Vector3.FORWARD; var hu_tief := 0.0          ## Kante, ueber die er gerade springt: die Fuesse ziehen sich darueber (vordere Oberkante, Richtung, Tiefe)
var tritt := Callable()                      ## func(ort: Vector3, laut: float): ein Fuss setzt auf
var rutsch := 0.0                            ## groesster Weg eines stehenden Fusses in der Welt (m), fuer dev/test_zufuss.gd
var _o := PackedVector4Array(); var _p := PackedVector4Array()
var _v := 0.0; var _ph := 0.0; var _geht := false; var _gk := 0.0; var _lk := 0.0; var _acc := 0.0; var _dreh := 0.0; var _gier_alt := 0.0; var _huefte := 0.0; var _hock := 0.0; var _gier_fuss := 0.0
var _fp: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]; var _fn: Array[Vector3] = [Vector3.UP, Vector3.UP]; var _fg: Array[float] = [0.0, 0.0]; var _ab: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]; var _ab_g: Array[float] = [0.0, 0.0]; var _ab_y: Array[float] = [0.0, 0.0]; var _fq: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]; var _zeh: Array[float] = [0.0, 0.0]
var _schw: Array[bool] = [false, false]; var _u: Array[float] = [0.0, 0.0]; var _zn: Array[Vector3] = [Vector3.UP, Vector3.UP]; var _zy: Array[float] = [0.0, 0.0]; var _zt: Array[float] = [0.0, 0.0]; var _setzt: Array[float] = [0.0, 0.0]; var _fy: Array[float] = [0.0, 0.0]; var _yr: Array[float] = [0.0, 0.0]; var _yr0: Array[float] = [0.0, 0.0]; var _ub: Array[float] = [0.0, 0.0]; var _zs: Array[float] = [0.0, 0.0]          ## _yr: so hoch steht der Ballen beim Abrollen noch ueber dem Boden, _ub: so weit war der Schritt schon, als der Fuss abhob, _zs: Bodenhoehe am Ziel, weich nachgezogen (Stufen)
var _kopf := Vector2.ZERO; var _hx := .09; var _lm := .85; var _st := 0.0; var _um := -1.0; var _um_in := 6.0
var _zug := Vector3.ZERO; var _flog := false; var _hu_y := Vector2.ZERO; var _hu_z := Vector2.ZERO; var _arm_aus := 0.0; var _versatz := 0.0; var _fm := 0.0; var _fq0: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]; var _spr := -1.0; var _spr_v := 0.0; var _spr_k := 0.0; var _spr_dreh := false; var _spr_boden := false; var _flug := 0.0; var _spr_e := 0.0
var _abv: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]; var _oy := 0.0; var _vy := 0.0; var _ruckt := 0.0; var _lande := Vector2.ZERO          ## Schwung der Fuesse beim Abheben, Fallgeschwindigkeit, Einfedern beim Landen (Weg, Tempo)
var _mz := 0.0; var _md := .3; var _ml: Array[Quaternion] = []; var _mw := Vector3.ZERO; var _q: PhysicsRayQueryParameters3D

static func _laden() -> void:
	if not _d.is_empty(): return
	var b := FileAccess.get_file_as_bytes(DATEI); if b.size() < 16: push_error("Bewegungsdaten fehlen: " + DATEI); return
	var n := b.decode_u32(4); var k: Dictionary = JSON.parse_string(b.slice(8, 8 + n).get_string_from_utf8()); _d = b.slice(8 + n).to_vector4_array()
	for c: Dictionary in k.clips: _c[str(c.name)] = {ab = int(c.ab), n = int(c.n), v = float(c.get("v", 0.0)), weg = float(c.get("weg", 0.0)), stand = float(c.get("stand", 0.0)), fps = float(c.get("fps", 30.0)), absprung = float(c.get("absprung", 0.0)), landung = float(c.get("landung", 0.0))}
	for s: String in GEHT: _gv.append(_c[s].v); _gw.append(_c[s].weg); _gs.append(_c[s].stand); _ga.append(_c[s].ab)

## stehen = true: die Fuesse bleiben genau da, wo sie in der jetzigen Haltung stehen (nach dem Absteigen)
func an(rider: Node3D, p: Vector3, g: float, stehen := false) -> void:
	_auf = -1; r = rider; ort = p; gier = g; _gier_alt = g; v = 0.0; _v = 0.0; _geht = false; _gk = 0.0; _lk = 0.0; luft = 0.0; _hock = 0.0; _spr = -1.0; _spr_k = 0.0; stuetz_k = 0.0; huerde = false
	var alt: Transform3D = r.global_transform; merke(alt, .40 if stehen else .28); var fu := []
	if stehen: r._fk(); fu = [_steht_da(0, alt), _steht_da(1, alt)]
	r.set("gang", self); r.set("_stehend", false); r.set("_versetzt", false); r.set("_auf", 1.0); r.set("schieben_k", 0.0); r.top_level = true; r.global_transform = lage()
	_masse(); _hin()
	for i in fu.size():
		if (fu[i][0] as Vector3).distance_to(_fp[i]) > .35: continue
		_fp[i] = fu[i][0]; _boden(i, _fp[i]); _fp[i].y = _zy[i]; _fy[i] = _zy[i]; _fn[i] = _zn[i]; _fg[i] = fu[i][1]; _fq[i] = Quaternion(Vector3.UP, -gier) * (fu[i][2] as Quaternion)
## [Ballen auf dem Boden, Richtung, Drehung] des Fusses i in der Welt, so wie die Figur gerade steht (x = ihre Lage)
func _steht_da(i: int, x: Transform3D) -> Array:
	var f: int = r.bi["foot_" + S[i]]; var a: Vector3 = r.rh[f]; var ba: Vector3 = r.rh[r.bi["ball_" + S[i]]]; var q := x.basis.orthonormalized().get_rotation_quaternion() * (r.R[f] as Quaternion); var v := q * Vector3.FORWARD; return [x * (r.P[f] as Vector3) + q * (Vector3(ba.x, a.y - r._sohle, ba.z) - a), atan2(-v.x, -v.z), q]
func _masse() -> void:
	_laden(); _o.resize(ZAHL); _p.resize(ZAHL); _hx = absf(r.rh[r.bi.thigh_l].x); var l: Vector2 = r.laenge.thigh_l; _lm = (l.x + l.y) * .996; _huefte = r._hip0.y - .01; _um = -1.0; _um_in = randf_range(5.0, 12.0); _st = randf() * 9.0
	if _q == null: _q = PhysicsRayQueryParameters3D.new(); _q.collision_mask = 3; _q.hit_from_inside = false
## Beide Fuesse an den Ruheplatz (nach einem Sprung im Raum)
func _hin() -> void:
	for i in 2: _fp[i] = _ruhe(i); _fg[i] = gier; _schw[i] = false; _u[i] = 0.0; _boden(i, _fp[i]); _fp[i].y = _zy[i]; _fy[i] = _zy[i]; _fn[i] = _zn[i]; _fq[i] = _steh_fuss(i); _zeh[i] = 0.0; _yr[i] = 0.0
func setze(p: Vector3, g: float) -> void: _auf = -1; ort = p; gier = g; _gier_alt = g; _mz = 0.0; _spr = -1.0; _spr_k = 0.0; _spr_e = 0.0; _lande = Vector2.ZERO; _oy = p.y; _vy = 0.0; r.global_transform = lage(); _hin()
func aus() -> void:
	_auf = -1; if r == null or not is_instance_valid(r): return
	r.set("gang", null); r.top_level = false; r.transform = Transform3D.IDENTITY; r = null
func lage() -> Transform3D: return Transform3D(Basis(Vector3.UP, gier), ort)
## Jetzige Haltung festhalten und in sek weich in die neue uebergehen. x = Lage der Figur, in der die jetzige Haltung gilt
func merke(x: Transform3D, sek: float) -> void:
	_ml = r.L.duplicate(); var d := lage().affine_inverse() * x; var q := d.basis.orthonormalized().get_rotation_quaternion(); var pe: Vector3 = d * (r.rh[0] + r.wurzel); _ml[0] = q * (r.R[0] as Quaternion); _mw = pe - r.rh[0]; _mz = 1.0; _md = maxf(sek, .05)
# ================================================================ Aufstehen nach einem Sturz
## Echte Aufnahmen (assets/models/figuren/aufstehen.bin aus tools/aufsteh_daten.py; Quelle CMU Graphics Lab Motion Capture Database): vom Ruecken, vom Bauch, von der Seite, dazu jede gespiegelt.
## Genommen wird das Bild, das am besten zu der Lage passt, in der er gerade liegt oder sitzt. Er steht also genau so auf, wie er liegt, und die Fuesse stehen am Ende dort, wo ihn die Aufnahme hinstellt.
const AUF_DATEI := "res://assets/models/figuren/aufstehen.bin"
static var _auf_d: Array[Dictionary] = []    ## {ab, n, start, merk = je Bild [oben im Rumpf, Hoehe des Beckens]}
var _auf := -1; var _auf_t := 0.0; var _auf_sp := false; var _auf_x := Transform3D.IDENTITY; var _auf_kipp := Quaternion.IDENTITY; var _auf_w := Transform3D.IDENTITY; var _auf_l: Array[Quaternion] = []; var _auf_z: Array[Quaternion] = []; var _auf_dau := .42; var _auf_u := 1.0; var auf_eilt := false
static func _auf_laden() -> void:
	if not _auf_d.is_empty(): return
	_laden(); var b := FileAccess.get_file_as_bytes(AUF_DATEI); if b.size() < 16: push_error("Bewegungsdaten fehlen: " + AUF_DATEI); return
	var n := b.decode_u32(4); var k: Dictionary = JSON.parse_string(b.slice(8, 8 + n).get_string_from_utf8()); var o := _d.size(); _d.append_array(b.slice(8 + n).to_vector4_array())
	for c: Dictionary in k.clips:
		var e := {ab = int(c.ab) + o / ZAHL, n = int(c.n), merk = []}
		for i in e.n: var f: int = (e.ab + i) * ZAHL; var w := _quat(_d[f + 2]); e.merk.append([(_quat(_d[f + 1]) * w * w).inverse() * Vector3.UP, _d[f].y])
		_auf_d.append(e)
## Welche Aufnahme ab welchem Bild? q = Drehung der Brust in der Welt, h = Hoehe des Beckens ueber dem Boden. -> [Aufnahme, Bild, gespiegelt]
static func _auf_wahl(q: Quaternion, h: float) -> Array:
	_auf_laden(); var o := q.inverse() * Vector3.UP; var best := [0, 0, false]; var bk := INF
	for c in _auf_d.size():
		for i in int(_auf_d[c].n * .5):
			var m: Array = _auf_d[c].merk[i]; var u: Vector3 = m[0]; var g := absf(float(m[1]) - h) * 1.2 + i * .006
			for sp: bool in [false, true]: var kk := (Vector3(-u.x if sp else u.x, u.y, u.z) - o).length() + g; if kk < bk: bk = kk; best = [c, i, sp]
	return best
func _auf_bilder(c: int, t: float, sp: bool) -> PackedVector4Array:
	var z := PackedVector4Array(); z.resize(ZAHL); _dazu(z, _auf_d[c].ab, _auf_d[c].n, t, 1.0, false); if sp: _spiegel(z)
	return z
## Liegt als Puppe: wo steht er, wenn er von selbst aufsteht? {p = Ort der Fuesse, g = Blick, x = Lage der Figur am Anfang, wahl}. boden = Hoehe des Bodens unter dem Becken
func auf_ort(rider: Node3D, boden: float) -> Dictionary:
	var x: Transform3D = rider.global_transform; var q := x.basis.orthonormalized().get_rotation_quaternion(); var be: Vector3 = x * (rider.P[0] as Vector3); var br: Quaternion = q * (rider.R[rider.bi.spine_02] as Quaternion); var wa := _auf_wahl(br, be.y - boden); var z := _auf_bilder(wa[0], wa[1], wa[2])
	var w := _quat(z[2]); var d := br * (_quat(z[1]) * w * w).inverse(); var g := 2.0 * atan2(d.y, d.w); var b := _quat(z[1]); var bp: Vector3 = Vector3(z[0].x, z[0].y, z[0].z) - b * (rider._hip_off as Vector3); var p := be - Basis(Vector3.UP, g) * Vector3(bp.x, 0, bp.z); p.y = boden
	return {p = p, g = wrapf(g, -PI, PI), x = Transform3D(Basis(Vector3.UP, g), p), wahl = wa}
func auf_dauer() -> float: return 0.0 if _auf < 0 else (_auf_d[_auf].n - 1 - _auf_t) / 30.0
func steht_auf() -> bool: return _auf >= 0
## Aus der Sturzpuppe heraus aufstehen, am Ende steht er bei p und schaut nach g. plan = Ergebnis von auf_ort() (fehlt es, wird es hier gerechnet: Mitspieler)
func aus_puppe(p: Vector3, g: float, _sek := 1.15, plan := {}) -> void:
	if plan.is_empty(): plan = auf_ort(r, p.y)
	var alt: Transform3D = r.global_transform; _auf_l = r.L.duplicate(); _auf_w = Transform3D(Basis(alt.basis.orthonormalized().get_rotation_quaternion() * (r.R[0] as Quaternion)), alt * (r.P[0] as Vector3))
	r.ragdoll(false); r.set("gang", self); r.top_level = true; ort = p; gier = g; _gier_alt = g; v = 0.0; _v = 0.0; _geht = false; _gk = 0.0; _lk = 0.0; luft = 0.0; _spr = -1.0; _spr_k = 0.0; _hock = 0.0; hocke = 0.0; _mz = 0.0; _masse(); _hin()
	_auf = plan.wahl[0]; _auf_t = plan.wahl[1]; _auf_sp = plan.wahl[2]; _auf_x = plan.x; _auf_u = 0.0; _auf_z.clear(); auf_eilt = false; _auf_kipp = Quaternion.IDENTITY; _q.from = _auf_x.origin + Vector3.UP * .6; _q.to = _auf_x.origin + Vector3.DOWN * .6; var t := r.get_world_3d().direct_space_state.intersect_ray(_q) if r.is_inside_tree() else {}
	if not t.is_empty() and t.normal.y > .7: _auf_kipp = Quaternion(Vector3.UP, t.normal); _auf_x.origin.y = t.position.y
	_auf_bild(0.0)
## Handgelenk um h anheben: Ellbogen beugt weiter um seine eigene Achse, Hand und Drall bleiben
func _arm_heben(s: String, h: float) -> void:
	var u: int = r.bi["upperarm_" + s]; var lo: int = r.bi["lowerarm_" + s]; var ha: int = r.bi["hand_" + s]; var A: Vector3 = r.P[u]; var E: Vector3 = r.P[lo]; var H: Vector3 = r.P[ha]; var l: Vector2 = r.laenge["upperarm_" + s]; var qu: Quaternion = r.R[u]; var ql: Quaternion = r.R[lo]; var qh: Quaternion = r.R[ha]
	var z := H + Vector3.UP * h; var d := z - A; var D := clampf(d.length(), absf(l.x - l.y) + .03, (l.x + l.y) * .999); d = d.normalized(); var n: Vector3 = qu * (r.rn["upperarm_" + s] as Vector3); var m := (H - A).normalized(); var q := n.cross(d) * .3 + (E - A - m * (E - A).dot(m)) * 8.0; q -= d * q.dot(d); if q.length_squared() < 1e-4: return
	var ca := clampf((l.x * l.x + D * D - l.y * l.y) / (2.0 * l.x * D), -1.0, 1.0); var E2 := A + (d * ca + q.normalized() * sqrt(1.0 - ca * ca)) * l.x; var H2 := A + d * D
	qu = Quaternion((E - A).normalized(), (E2 - A).normalized()) * qu; ql = Quaternion((H - E).normalized(), (H2 - E2).normalized()) * ql; r._setz(u, qu); r.P[lo] = E2; r._setz(lo, ql); r.P[ha] = H2; r._setz(ha, qh)
func _auf_bild(dt: float) -> void:
	var n: int = _auf_d[_auf].n - 1; _auf_t += dt * 30.0 * (1.3 if auf_eilt else 1.0); _auf_u = minf(1.0, _auf_u + dt / _auf_dau); var u := clampf(_auf_t / n, 0.0, 1.0); var z := _auf_bilder(_auf, minf(_auf_t, n), _auf_sp)
	var k := smoothstep(.12, .85, u); var x := Transform3D(Basis(_auf_kipp.slerp(Quaternion.IDENTITY, smoothstep(.15, .75, u)) * Quaternion(Vector3.UP, lerp_angle(_auf_x.basis.get_euler().y, gier, k))), _auf_x.origin.lerp(ort, k)); r.global_transform = x
	var L: Array[Quaternion] = r.L; var bi: Dictionary = r.bi; var rh: PackedVector3Array = r.rh; for i in L.size(): L[i] = Quaternion.IDENTITY
	var bq := _quat(z[1]); var hm := Vector3(z[0].x, z[0].y, z[0].z); L[0] = bq; r.R[0] = bq; r.wurzel = hm - bq * (r._hip_off as Vector3) - rh[0]; var wi := _quat(z[2]); L[bi.spine_01] = wi; L[bi.spine_02] = wi; L[bi.spine_03] = wi; L[bi.neck_01] = _quat(z[3]); L[bi.head] = _quat(z[4])
	for i in 2: var s: String = S[i]; L[bi["clavicle_" + s]] = _quat(z[5 + i]); L[bi["upperarm_" + s]] = _quat(z[7 + i]); L[bi["lowerarm_" + s]] = _quat(z[9 + i]); L[bi["hand_" + s]] = _quat(z[11 + i]); r._fing_ist[s].ziel = "offen" if u < .6 else "locker"
	r._fk()
	for i in 2:
		var s: String = S[i]; var fu: int = bi["foot_" + s]; var fq := _quat(z[15 + i]); var ba: Vector3 = rh[bi["ball_" + s]]; var zi := Vector3(z[13 + i].x, z[13 + i].y + ba.y + r._sohle, z[13 + i].z) - fq * (ba - rh[fu]); r._ik(bi["thigh_" + s], bi["calf_" + s], fu, zi, Vector3(z[17 + i].x, z[17 + i].y, z[17 + i].z), r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fu, fq)
	r._fk(); if _auf_u < 1.0:                                                    # aus der Lage der Puppe weich hinein
		var e := smoothstep(0.0, 1.0, _auf_u); var inv := x.affine_inverse(); var w0 := inv * _auf_w; var q0 := w0.basis.orthonormalized().get_rotation_quaternion(); var p0: Vector3 = r.P[0]
		if _auf_z.size() != L.size():
			_auf_z = _auf_l.duplicate(); var gr := 0.0; for i in range(1, L.size()): gr = maxf(gr, _auf_l[i].angle_to(L[i]))
			_auf_dau = lerpf(.40, 1.0, clampf(gr / PI, 0.0, 1.0))                 # weiter Weg, mehr Zeit: kein Arm peitscht herum
		for i in range(1, L.size()):                                               # der Weg bleibt derselbe, auch wenn das Ziel sich mitdreht: sonst klappt der Arm bei fast 180 Grad auf die andere Seite
			var zl := L[i]; if zl.dot(_auf_z[i]) < 0.0: zl = -zl
			_auf_z[i] = zl; L[i] = _auf_l[i].slerpni(zl, e).normalized()
		L[0] = q0.slerp(bq, e); r.R[0] = L[0]; r.wurzel = w0.origin.lerp(p0, e) - rh[0]; r._fk()
	for s: String in S:                                                          # Haende stuetzen sich auf den Boden, sie stecken nie darin
		var h: int = bi["hand_" + s]; var fi: Vector3 = r.P[h] + (r.R[h] as Quaternion) * (rh[bi["middle_01_" + s]] - rh[h]) * 1.75; var t := minf(fi.y - .012, r.P[h].y - .035)
		if t < 0.0: _arm_heben(s, -t)
	r._fk(); r._emo_t = maxf(r._emo_t - dt, 0.0); r._emo_k = _weich(r._emo_k, 0.0, dt, 8.0); r._wind = r._wind.lerp(Vector3.ZERO, minf(1.0, dt * 3.0))
	if _auf_t >= n:                                                              # steht: ab hier wieder die normale Haltung, die Fuesse bleiben, wo sie sind
		_auf = -1; for i in 2: _fp[i] = x * Vector3(z[13 + i].x, 0, z[13 + i].z); _fg[i] = gier; _schw[i] = false; _u[i] = 0.0; _boden(i, _fp[i]); _fp[i].y = _zy[i]; _fy[i] = _zy[i]; _fn[i] = _zn[i]; _fq[i] = _quat(z[15 + i]); _zeh[i] = 0.0; _yr[i] = 0.0; _setzt[i] = 0.0
		_gier_alt = gier; _huefte = r.P[0].y; merke(x, .45)
## Absprung: ab jetzt federt er ein, nach EINFEDERN Sekunden muss der Koerper steigen (luft > 0). dauer = so lange ist er etwa in der Luft (flug() stellt nach)
const EINFEDERN := .11
func flug(t: float) -> void: _flug = maxf(t, .2)
func springe(tempo: float, dauer := .62) -> void: _spr = 0.0; _spr_e = 0.0; _spr_v = tempo; faellt = 9.0; _flug = maxf(dauer, .2); _spr_boden = false; _spr_dreh = _geht and fposmod(_ph + .5, 1.0) < fposmod(_ph, 1.0)

func _ruhe(i: int) -> Vector3: var c: Dictionary = _c.stehen; var f := _d[int(c.ab) * ZAHL + 13 + i]; return lage() * Vector3(f.x, 0, f.z)
func _steh_fuss(i: int) -> Quaternion: var f := _d[int(_c.stehen.ab) * ZAHL + 15 + i]; return Quaternion(f.x, f.y, f.z, f.w)
func _boden(i: int, p: Vector3) -> void:
	_zy[i] = ort.y; _zn[i] = Vector3.UP; if not r.is_inside_tree(): return
	var sp := r.get_world_3d().direct_space_state; if sp == null: return
	_q.from = Vector3(p.x, ort.y + .62, p.z); _q.to = Vector3(p.x, ort.y - .62, p.z); var t := sp.intersect_ray(_q)
	if not t.is_empty() and t.normal.y > .55: _zy[i] = t.position.y; _zn[i] = t.normal
static func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))
## Zwischen welchen zwei Schleifen liegt dieses Tempo: [erste, Anteil der zweiten]
static func _paar(t: float) -> Vector2:
	if t <= _gv[0]: return Vector2(0, 0)
	for i in 3: if t < _gv[i + 1]: return Vector2(i, (t - _gv[i]) / (_gv[i + 1] - _gv[i]))
	return Vector2(2, 1)
## Weg eines Doppelschritts und Anteil, den ein Fuss am Boden ist
static func weg(t: float) -> float: var q := _paar(t); var w := lerpf(_gw[int(q.x)], _gw[int(q.x) + 1], q.y); return w * pow(maxf(t, .15) / _gv[0], .55) if t < _gv[0] else w * maxf(1.0, t / _gv[3])
static func schritt(t: float) -> float: _laden(); return weg(t) * .5
static func stand(t: float) -> float: _laden(); var q := _paar(t); return lerpf(_gs[int(q.x)], _gs[int(q.x) + 1], q.y)

## Haltung aus der Aufnahme dazuzaehlen: Bild t (ab Beginn des Stuecks), Gewicht w
static func _dazu(z: PackedVector4Array, ab: int, n: int, t: float, w: float, kreis: bool) -> void:
	var a := int(t); var f := t - a; var b := a + 1; if kreis: a = a % n; b = b % n
	else: a = mini(a, n - 1); b = mini(b, n - 1)
	var i := (ab + a) * ZAHL; var j := (ab + b) * ZAHL; var w0 := w * (1.0 - f); var w1 := w * f
	for k in ZAHL: z[k] += _d[i + k] * w0 + _d[j + k] * w1
## Wie _dazu, aber ohne Knick zwischen zwei Aufnahmebildern (30 je Sekunde): kubisch ueber vier Bilder. Fuer schnelle Stuecke, die einmal laufen (Sprung)
static func _dazu_weich(z: PackedVector4Array, ab: int, n: int, t: float, w: float) -> void:
	var a := int(t); var f := t - a; var g := 1.0 - f; var i0 := (ab + clampi(a - 1, 0, n - 1)) * ZAHL; var i1 := (ab + mini(a, n - 1)) * ZAHL; var i2 := (ab + mini(a + 1, n - 1)) * ZAHL; var i3 := (ab + mini(a + 2, n - 1)) * ZAHL
	var w0 := w * g * g * g / 6.0; var w3 := w * f * f * f / 6.0; var w1 := w * (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0; var w2 := w - w0 - w1 - w3
	for k in ZAHL: z[k] += _d[i0 + k] * w0 + _d[i1 + k] * w1 + _d[i2 + k] * w2 + _d[i3 + k] * w3
static func _spiegel(z: PackedVector4Array) -> void:
	for k in 5: var a := z[k]; z[k] = Vector4(-a.x, a.y, a.z, a.w) if k == 0 else Vector4(a.x, -a.y, -a.z, a.w)
	for k: int in [5, 7, 9, 11, 13, 15, 17]:
		var a := z[k]; var b := z[k + 1]
		if k == 13 or k == 17: z[k] = Vector4(-b.x, b.y, b.z, b.w); z[k + 1] = Vector4(-a.x, a.y, a.z, a.w)
		else: z[k] = Vector4(b.x, -b.y, -b.z, b.w); z[k + 1] = Vector4(a.x, -a.y, -a.z, a.w)
static func _quat(a: Vector4) -> Quaternion: a = a.normalized(); return Quaternion(a.x, a.y, a.z, a.w)

## Eine andere Haltung statt des Gangs: func(dt) -> bool, true = Skelett ist geschrieben (zufuss_sitz.gd: sitzen, essen). Fuesse (_fp, _fg) und Haende (greif) bleiben hier
var haltung := Callable()
func _huefte_steht() -> float: return r._hip0.y - .01
func bild(dt: float) -> void:
	if r == null or not is_instance_valid(r) or r.skel == null or r.get("_puppe"): return
	dt = clampf(dt, .0005, .05); r._t += dt
	if _auf >= 0: _auf_bild(dt); r._fertig(dt); return
	if bild_vor.is_valid(): bild_vor.call(dt)
	if haltung.is_valid() and haltung.call(dt):
		r._fertig(dt); if bild_nach.is_valid(): bild_nach.call()
		return
	r.global_transform = lage()
	var va := maxf(v, 0.0); _acc = _weich(_acc, clampf((va - _v) / dt, -8.0, 8.0), dt, 5.0); _v = va; _dreh = _weich(_dreh, clampf(wrapf(gier - _gier_alt, -PI, PI) / dt, -8.0, 8.0), dt, 6.0); _gier_alt = gier
	_lk = _weich(_lk, smoothstep(2.0, 3.6, _v), dt, 8.0); _gk = _weich(_gk, smoothstep(.08, .8, _v), dt, 7.0); _hock = _weich(_hock, hocke, dt, 7.0 if hocke < _hock else 11.0)
	var vy := (ort.y - _oy) / dt if luft > 0.0 else 0.0; _ruckt = vy - _vy if vy - _vy > 1.0 and luft > 0.0 else 0.0
	if luft > 0.0: _vy = vy
	elif _spr < 0.0 or _spr_boden: _vy = 0.0
	_oy = ort.y; _sprung(dt); _aufnahme(dt); _fuesse(dt); _pose(dt); r._fertig(dt)
	if bild_nach.is_valid(): bild_nach.call()

## Sprung: _spr laeuft durch die Aufnahme (einfedern, fliegen, landen), _spr_k mischt sie ein und aus
func _sprung(dt: float) -> void:
	if _spr < 0.0 and luft > .10: _spr = _c.sprung_lauf.absprung + .16; _spr_v = _v; _flug = .8; _spr_boden = false; _spr_dreh = false          # ueber eine Kante gelaufen
	if _spr < 0.0: _spr_k = 0.0; _spr_e = 0.0; return
	var c: Dictionary = _c.sprung_lauf; var ab: float = c.absprung; var la: float = c.landung; var rennt := smoothstep(.8, 2.6, _spr_v)
	if _spr < ab: _spr = minf(ab, _spr + dt * ab / EINFEDERN)
	elif not _spr_boden:
		if luft > .10 and faellt < .20: _spr = maxf(_spr, lerpf(_spr, lerpf(ab, la, .98), clampf(dt / maxf(faellt, dt), 0.0, 1.0)))          # kommt gleich auf: bis dahin ist auch die Aufnahme bei der Landung
		else: _spr = minf(_spr + dt * (la - ab) / _flug, lerpf(ab, la, .74))
		if luft <= 0.0 and _spr > ab + .10: _spr_boden = true; _spr = la; _lande.y = clampf(_vy, -6.0, 0.0); _landen()
	else: _spr += dt * lerpf(1.0, 1.35, rennt)
	var weg_ := 0.0; if _spr_boden: weg_ = smoothstep(la, la + lerpf(.52, .32, rennt), _spr)
	_spr_e = minf(_spr_e + dt / .15, 1.0); _spr_k = minf(smoothstep(0.0, 1.0, _spr_e), 1.0 - weg_)          # weich hinein: sonst reisst es Haende und Fuesse im ersten Bild 10 cm weit weg
	if _spr_boden and weg_ >= 1.0: _spr = -1.0; _spr_k = 0.0; _spr_e = 0.0

## Mischt die Aufnahmen: _o = Haltung, _p = nur der Gang (Fuesse)
func _aufnahme(dt: float) -> void:
	_p.fill(Vector4.ZERO); _o.fill(Vector4.ZERO); var ruhig := 1.0 - _gk
	if _gk > .001 or _geht:
		_dazu_gang()
	if ruhig > .001:
		var c: Dictionary = _c.stehen; _st += dt * c.fps; if _st >= c.n: _st -= c.n
		_um_in -= dt; if _um_in < 0.0 and _um < 0.0: _um = 0.0
		var uw := 0.0; if _um >= 0.0: var u: Dictionary = _c.umschauen; _um += dt * u.fps; uw = smoothstep(0.0, 9.0, _um) * (1.0 - smoothstep(u.n - 10.0, u.n - 1.0, _um)); if _um >= u.n - 1.0 or _gk > .99: _um = -1.0; _um_in = randf_range(9.0, 22.0); uw = 0.0          # innen
		else: _dazu(_o, u.ab, u.n, _um, uw * ruhig, false)
		_dazu(_o, c.ab, c.n, _st, (1.0 - uw) * ruhig, true)
	if _gk > .001: for k in ZAHL: _o[k] += _p[k] * _gk
	_arm_aus = 0.0
	if _spr_k > .001:
		var rennt := smoothstep(.8, 2.6, _spr_v); var s := PackedVector4Array(); s.resize(ZAHL); var c: Dictionary = _c.sprung_lauf; _dazu_weich(s, _c.sprung_stand.ab, c.n, _spr * 30.0, 1.0 - rennt); if rennt > .001: _dazu_weich(s, c.ab, c.n, _spr * 30.0, rennt)
		# Aus dem Stand: die Arme schwingen nur beim Absprung mit hoch und gehen dann locker nach unten und aussen, links etwas spaeter und weniger als rechts. Sonst haengen beide waagrecht vorn wie bei einem Schlafwandler
		var nach := smoothstep(c.absprung + .02, c.absprung + .26, _spr) * (1.0 - rennt); _arm_aus = nach * _spr_k
		if rennt < 1.0:
			var li := PackedVector4Array(); li.resize(ZAHL); _dazu_weich(li, _c.sprung_stand.ab, c.n, maxf(_spr - .06, 0.0) * 30.0, 1.0); for k: int in [7, 9, 11]: s[k] = li[k].normalized().lerp(s[k].normalized(), rennt)
		if _spr_dreh: _spiegel(s)
		for k in ZAHL: _o[k] = _o[k].normalized().lerp(s[k].normalized(), _spr_k * (.62 * (1.0 - nach * (.78 if k % 2 == 1 else .62)) if k >= 5 and k <= 12 else 1.0)) if k != 0 and k != 13 and k != 14 else _o[k].lerp(s[k], _spr_k)
		_p = _o.duplicate() if not _geht else _p; if _geht: for k in range(13, 19): _p[k] = _p[k].lerp(s[k], _spr_k)

func _setzen(i: int, laut: float) -> void:
	_schw[i] = false; _u[i] = 0.0; _fn[i] = _zn[i]; _setzt[i] = 0.0; _yr[i] = 0.0
	if tritt.is_valid(): tritt.call(_fp[i], laut)

## Fuss i nach der Aufnahme: Sohle unter dem Ballen im Figurraum, y ueber dem Boden
func _soll(i: int, skal: float) -> Vector3: var a := _p[13 + i]; return Vector3(a.x, a.y, a.z * skal)
func _hebt(i: int, soll: Vector3) -> void: _schw[i] = true; _los[i] = 0.0; _u[i] = 0.0; _ub[i] = -1.0; _ab[i] = _fp[i] - lage() * soll; _ab[i].y = 0.0; _ab_y[i] = _fp[i].y - soll.y if _fm > .5 or not _geht else _fy[i]; _ab_g[i] = wrapf(_fg[i] - gier, -PI, PI); _boden(i, _fp[i])

# ================================================================ Treppen
## Auf einer Treppe ist jeder Schritt genau eine Stufe. Setzt ein Fuss auf, sucht _plane den Platz fuer den anderen: die Kanten vor ihm werden abgetastet, der Ballen kommt auf die naechste Stufe.
## Der Takt richtet sich danach, wie weit der Koerper noch bis dorthin hat (LEAD vor dem Koerper setzt der Ballen auf). Das Becken geht auf einer geraden Linie von Stufe zu Stufe (_tw, Hoehe in der Welt),
## darum sackt nichts: hinunter kommt der vordere Fuss mit dem Ballen und gebeugtem Knie auf, und das hintere Bein beugt sich, waehrend der Koerper sinkt. Eine einzelne Kante (Bordstein) bleibt beim normalen Gang.
const LEAD := [.17, .22]                     ## hinunter, hinauf
var treppe := 0.0                            ## Tiefe der Stufen, auf denen er gerade geht (m), hinunter negativ, 0 = keine Treppe
var _tr := false; var _ti := 0; var _tz := Vector3.ZERO; var _ts := Vector3.ZERO; var _ts_g := 0.0; var _tt := .29; var _ty := Vector2.ZERO; var _td := 1.0; var _tw := 0.0; var _tk := 0.0; var _t_ort := 0.0; var _t_nick := 0.0; var _tu := 0.0
var _fv: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]          ## Tempo der Fuesse in der Welt (m/s)
var _tf: Array[bool] = [false, false]          ## Fuss steht, wo die Treppe es wollte. Wer noch im Laufschritt aufgesetzt hat, rollt auch wie im Laufschritt ab: sonst sackt der Koerper an der ersten Stufe ab
var _tg := Vector3.ZERO; var _t_neu := 0.0; var _los: Array[float] = [0.0, 0.0]; var _t_weit := .95          ## Schwung des Fusses beim Planen (Weg, den er so noch machen wuerde) · weiter weg als so viel ist das Ziel nicht mehr zu erreichen
func _hoch(p: Vector3) -> float: _q.from = Vector3(p.x, ort.y + .80, p.z); _q.to = Vector3(p.x, ort.y - 1.25, p.z); var t := r.get_world_3d().direct_space_state.intersect_ray(_q); return -INF if t.is_empty() or t.normal.y < .55 else t.position.y
## Kanten von q aus nach vorn: [+1 hinauf / -1 hinunter, Weg bis zur ersten, Hoehe danach, Weg bis zur zweiten, Anzahl]. Mauern, Abgruende und der Wechsel der Richtung beenden die Suche
func _kanten(q: Vector3, d: Vector3, weit: float, h0: float, takt := .04) -> PackedFloat32Array:
	var z := PackedFloat32Array([0.0, weit, h0, weit, 0.0]); var alt := h0; var s := 0.0
	while s <= weit:
		var h := _hoch(q + d * s); var dh := h - alt
		if absf(dh) > .055:
			if dh < -.27 and absf(_hoch(q + d * (s + .16)) - alt) < .27: s += .16; continue          # schmaler Spalt
			if absf(dh) > .27 or z[4] > 0.0 and signf(dh) != z[0]: break
			var a := maxf(s - takt, 0.0); var b := s
			for k in 3:
				var m := (a + b) * .5
				if absf(_hoch(q + d * m) - alt) > .055: b = m
				else: a = m
			if z[4] == 0.0: z[0] = signf(dh); z[1] = b; z[2] = h
			elif z[4] == 1.0: z[3] = b
			z[4] += 1.0
		alt = h; s += takt
	return z
## Kommt in Richtung d gleich eine Treppe? Stufentiefe, hinunter negativ, 0 = nein. zufuss.gd geht dann langsamer
func treppe_vor(p: Vector3, d: Vector3, weit: float) -> float:
	if _tr: return treppe
	if r == null or _q == null or not r.is_inside_tree(): return 0.0
	var h := _hoch(p); if h == -INF: return 0.0
	var k := _kanten(p, d, weit, h, .07); return 0.0 if k[4] < 2.0 else (k[3] - k[1]) * k[0]
## Wohin mit Fuss i? Der andere steht gerade
func _plane(i: int) -> void:
	var war := _tr; _tr = false; treppe = 0.0; var j := 1 - i; if _v < .25 or _v > 3.6 or _schw[j] or not r.is_inside_tree(): return          # im Laufen sind kurz beide in der Luft: geplant wird erst, wenn der andere steht
	var x := lage(); var d := -x.basis.z; var sj := (_fp[j] - ort).dot(d); var q := ort + d * sj + x.basis.x * (_hx if i == 1 else -_hx); var h0 := _fy[j]; var k := _kanten(q, d, 1.50, h0)
	if k[4] < 1.0 or k[4] < 2.0 and not war: return
	var ab := k[0] < 0.0; var c := k[1] - (.085 if ab else .12); if not war and c > maxf(weg(_v) * (1.0 - fposmod(_ph + .5 * i, 1.0)) + .56 - sj, .36): return          # die Treppe kommt erst uebernaechsten Schritt: Rest des Schwungs und .56 vor dem Koerper, dort setzt der Fuss sonst auf
	_tt = clampf(k[3] - k[1], .16, .90) if k[4] >= 2.0 else _tt; var s := 0.0; var h := h0; var hy: float = r._sohle + .97 * _lm
	if c >= .22: s = minf(c, clampf((_fp[i] - _fp[j]).dot(d) + .08, .55, .80) if _schw[i] else .55)          # ist er schon weit vorn, geht der Fuss nicht zurueck
	else: s = k[1] + (clampf(_tt - .085, .10, .21) if ab else clampf(_tt * .55, .09, .17)); h = k[2]; hy = r._sohle + (.005 + lerpf(.95, .922, smoothstep(1.0, 1.4, _v)) * _lm if ab else .035 + sqrt(.94 * _lm * _lm - .04) - (h - h0))          # .04 gleichen aus, dass das Becken der Linie etwas nachlaeuft
	_tz = q + d * s; _tz.y = h; _tr = true; _ti = i; treppe = _tt * k[0]; _ty = Vector2(_ty.y if war else ort.y + _huefte, h + hy); _td = maxf(_t_rest(), .05); if _tk <= 0.0: _tw = ort.y + _huefte
	_t_weit = maxf(.95, Vector2(_tz.x - ort.x, _tz.z - ort.z).length() + .10); if _schw[i]: _t_start(i)
func _t_start(i: int) -> void: _ts = _fp[i]; _ts_g = _fg[i]; _tu = _u[i]; _tg = _fv[i] * clampf(_t_rest() / maxf(_v, .5), .03, .35) if _u[i] > .02 else Vector3.ZERO
func _t_rest() -> float: return (_tz - ort).dot(Basis(Vector3.UP, gier) * Vector3.FORWARD) - (LEAD[0] if treppe < 0.0 else LEAD[1])
## Fuss auf der Treppe: steht (p unter st) oder schwingt. Winkel = so weit steht die Ferse hoeher als der Ballen
func _t_fuss(i: int, p: float, st: float, dt: float) -> void:
	var ab := treppe < 0.0; var w := 0.0; var zeh := 0.0
	if not _schw[i]:
		_fy[i] = _weich(_fy[i], _zy[i], dt, 30.0); _yr[i] *= exp(-dt * 16.0); _fp[i].y = _fy[i] + _yr[i]
		w = (.38 if ab else .12) * (1.0 - smoothstep(0.0, .11, p)) + .66 * smoothstep(.38, st + .04, p); zeh = w
	else:
		var u := clampf((_u[i] - _tu) / (1.0 - _tu), 0.0, 1.0); var q := smoothstep(0.0, .86, u) if ab else smoothstep(.10, 1.0, u); _fp[i] = Vector3(lerpf(_ts.x, _tz.x, q), 0, lerpf(_ts.z, _tz.z, q)); if _tg != Vector3.ZERO: _fp[i] += Vector3(_tg.x, 0, _tg.z) * u * (1.0 - u) * (1.0 - u)          # war er schon im Schwung, geht der Schwung weiter
		var dy := _tz.y - _ts.y
		_fp[i].y = _ts.y + dy * (smoothstep(.34, 1.03, u) / smoothstep(.34, 1.03, 1.0) if dy < .02 else smoothstep(0.0, .56, u)) + .05 * sin(PI * minf(u * (1.15 if ab else 1.0), 1.0)); _fg[i] = lerp_angle(_ts_g, gier, smoothstep(.1, .8, u)); _fy[i] = _fp[i].y; _yr[i] = 0.0; _zy[i] = _tz.y; _zn[i] = Vector3.UP
		w = lerpf(.60, .24, smoothstep(0.0, .5, u)); w = lerpf(w, .38 if ab else .12, smoothstep(.6, 1.0, u)); zeh = w * maxf(1.0 - smoothstep(0.0, .3, u), smoothstep(.75, 1.0, u))
	_fq[i] = _fq[i].slerp(Quaternion(Vector3.UP, wrapf(_fg[i] - gier, -PI, PI)) * _steh_fuss(i) * Quaternion(Vector3.RIGHT, -w), 1.0 - exp(-dt * 32.0)); _zeh[i] = _weich(_zeh[i], zeh, dt, 32.0)
func _t_aus(i: int, skal: float) -> void: _tr = false; treppe = 0.0; _merk_fuss(); if _schw[i]: _hebt(i, _soll(i, skal))
## Hoehe des Beckens in der Welt, solange er auf der Treppe ist
func _t_linie(dt: float) -> void:
	if _tk <= 0.0 and not _tr: return
	_tk = move_toward(_tk, 1.0 if _tr else 0.0, dt / .24); if _tr: _tw = _weich(_tw, lerpf(_ty.x, _ty.y, clampf(1.0 - _t_rest() / _td, 0.0, 1.1)), dt, 20.0)
	else: _tw = _weich(_tw, _ty.y, dt, 20.0)
## Hoehe des Koerpers auf der Treppe fuer Kamera und Figur: gleichmaessig statt Stufe fuer Stufe
func treppen_y(y: float) -> float: return y if _tk <= 0.0 else lerpf(y, _tw - r._sohle - .96 * _lm, smoothstep(0.0, 1.0, _tk))

func _fuesse(dt: float) -> void:
	var x := lage(); var inv := x.affine_inverse(); var fliegt := luft > 0.0 and (_spr_k > .01) or luft > .10
	if fliegt:                                                                           # in der Luft: Beine wie in der Aufnahme, von da, wo sie abgehoben haben
		var neu := not _flog; _flog = true; _geht = false; _tr = false; treppe = 0.0; _tk = 0.0; var e := 1.0 - smoothstep(.02, .24, faellt) if luft > .10 and not huerde else 0.0; var re := smoothstep(.8, 2.6, _spr_v); var erst := 0 if _spr_dreh else 1          # kurz vor dem Boden streckt sich das Bein, auf dem er landet. Wer laeuft, zieht das andere schon nach
		for i in 2:
			var a := _o[13 + i]; var z := x * Vector3(a.x, a.y - maxf(a.y - .015, 0.0) * e * (1.0 if i == erst else 1.0 - .75 * re), a.z * lerpf(1.0, .70 if i == erst else .20, e * re)); if neu or not _schw[i]: _schw[i] = true; _abv[i] = _fv[i] - x.basis * Vector3(0, 0, -_v); _ab[i] = _fp[i] + _fv[i] * dt - z; _ab_g[i] = wrapf(_fg[i] - gier, -PI, PI)          # neu: auch das Bein, das beim Absprung schon in der Luft war, geht von da aus weiter
			else: _abv[i].y -= _ruckt; var zu := (_abv[i] + _ab[i] * 15.0) * dt; var ek := exp(-dt * 15.0); _ab[i] = (_ab[i] + zu) * ek; _abv[i] = (_abv[i] - zu * 15.0) * ek          # der Fuss nimmt seinen Schwung mit
			var alt := _fp[i]; _ab_g[i] *= exp(-dt * 11.0); _fp[i] = z + _ab[i]; _fv[i] = (_fp[i] - alt) / dt; _fg[i] = gier + _ab_g[i]; _fq[i] = _fq[i].slerp(_quat(_o[15 + i]), 1.0 - exp(-dt * 26.0)); _zeh[i] = _weich(_zeh[i], a.w, dt, 12.0); _u[i] = .5; if huerde: _drueber(i, dt)
			_ab_y[i] = ort.y; _zy[i] = ort.y; _fn[i] = Vector3.UP; _zn[i] = Vector3.UP
		_gier_fuss = gier; return
	_flog = false; _hu_y = Vector2.ZERO; _hu_z = Vector2.ZERO
	_fm = maxf(0.0, _fm - dt / .20); var w := weg(_v); var st := stand(_v); var q := _paar(_v); var skal := w / lerpf(_gw[int(q.x)], _gw[int(q.x) + 1], q.y)
	if not _geht and _v > .28:
		_geht = true; var a := 0 if (inv * _fp[0]).z >= (inv * _fp[1]).z else 1             # der hintere Fuss geht zuerst
		if _schw[0] != _schw[1]: a = 0 if _schw[0] else 1                                 # einer ist vom Drehen schon in der Luft: der geht von da aus weiter
		_ph = fposmod(st + .001 - .5 * a, 1.0); _dazu_gang(); _merk_fuss(); if _schw[a]: _hebt(a, _soll(a, skal)); _plane(a); _t_start(a)
	elif _geht and _v < .14:                                                              # steht: der Fuss in der Luft geht von da, wo er ist, an seinen Platz
		_geht = false; _tr = false; treppe = 0.0
		for i in 2: if _schw[i]: _ab[i] = _fp[i] - _ruhe(i); _ab[i].y = 0.0; _ab_y[i] = _fp[i].y; _ab_g[i] = wrapf(_fg[i] - gier, -PI, PI); _u[i] = 0.0; _ub[i] = 0.0
	if _tr and (_t_rest() < -.20 or Vector2(_tz.x - ort.x, _tz.z - ort.z).length() > _t_weit): _t_aus(_ti, skal)          # umgedreht oder abgebogen
	if _tr: st = minf(st, .60); _ph = fposmod(_ph + minf(_v * dt * (1.0 - fposmod(_ph + .5 * _ti, 1.0)) / maxf(_t_rest(), _v * dt * .8), dt * 3.6), 1.0)
	elif _geht:
		_ph = fposmod(_ph + _v * dt / w, 1.0); var nach := 0.0                               # steht ein Fuss weiter hinten, als er zum Takt duerfte (Anfahren, Drehen): Schritt frueher
		for i in 2: if not _schw[i] and fposmod(_ph + .5 * i, 1.0) < st: nach = maxf(nach, ((inv * _fp[i]).z - _soll(i, skal).z - .05) / w)
		if nach > 0.0: _ph = fposmod(_ph + minf(nach, .25) * (1.0 - exp(-dt * 12.0)), 1.0)
	for i in 2:
		var alt := _fp[i]; var war := _schw[i]
		if _geht:
			var p := fposmod(_ph + .5 * i, 1.0); var soll := _soll(i, skal)
			if p < st:
				if _schw[i]:
					_tf[i] = _tr and i == _ti; if _tf[i]: _fp[i] = _tz; _fy[i] = _tz.y          # im Laufen sind beide in der Luft: nur der geplante Fuss landet auf _tz
					_boden(i, _fp[i]); _setzen(i, lerpf(.45, 1.0, _lk)); if not _tf[i]: _yr[i] = soll.y
					var war_t := _tr; _plane(1 - i); if war_t and not _tr: _merk_fuss()
				if _tr and _tf[i]:
					_t_fuss(i, p, st, dt); if not war: rutsch = maxf(rutsch, Vector2(alt.x - _fp[i].x, alt.z - _fp[i].z).length())
					continue
				_fy[i] = _weich(_fy[i], _zy[i], dt, 30.0); _yr[i] = lerpf(soll.y, _yr0[i], smoothstep(0.0, 1.0, _fm)) if _fm > 0.0 else soll.y; _fp[i].y = _fy[i] + _yr[i]
			else:
				if not _schw[i]:
					if not _tr: _plane(i)
					_hebt(i, soll); _t_start(i)
				elif not _tr and _u[i] < .85:                                               # beim Abheben war die Treppe noch zu weit weg oder er zu schnell: im Schwung weiter nachsehen
					_t_neu -= dt; if _t_neu <= 0.0: _t_neu = .035; _plane(i)
				if _tr and i == _ti: _u[i] = maxf(_u[i], (p - st) / (1.0 - st)); _t_fuss(i, p, st, dt); _fv[i] = (_fp[i] - alt) / dt; continue
				_u[i] = maxf(_u[i], (p - st) / (1.0 - st)); _schwung(i, x * soll, soll.y, _u[i], dt)
			var d := wrapf(_fg[i] - gier, -PI, PI); _fq[i] = Quaternion(Vector3.UP, d) * _quat(_p[15 + i]); _zeh[i] = _p[13 + i].w * (1.0 - _fm)
			if _fm > 0.0: _fq[i] = _fq[i].slerp(_fq0[i], smoothstep(0.0, 1.0, _fm))
		elif _schw[i]:
			_u[i] = minf(1.0, _u[i] + dt / .32); var ru := _ruhe(i); _schwung(i, ru, .055 * sin(PI * minf(_u[i] * 1.05, 1.0)), _u[i], dt); _fq[i] = _fq[i].slerp(Quaternion(Vector3.UP, wrapf(_fg[i] - gier, -PI, PI)) * _steh_fuss(i) * Quaternion(Vector3.RIGHT, -.42 * sin(PI * _u[i]) * (1.0 - _u[i])), 1.0 - exp(-dt * 22.0)); _zeh[i] = _weich(_zeh[i], 0.0, dt, 14.0)
			if _u[i] >= 1.0: _fy[i] = _fp[i].y; _setzen(i, .22)
		else:
			var z := _ruhe(i); var dv := inv.basis * (z - _fp[i]); var d := Vector2(dv.x * 1.25, dv.z * .5).length(); _fy[i] = _weich(_fy[i], _zy[i], dt, 26.0); _yr[i] *= exp(-dt * 12.0); _fp[i].y = _fy[i] + _yr[i]; var w2 := absf(wrapf(_fg[i] - gier, -PI, PI)); _setzt[i] += dt
			_fq[i] = _fq[i].slerp(Quaternion(Vector3.UP, wrapf(_fg[i] - gier, -PI, PI)) * _steh_fuss(i), 1.0 - exp(-dt * 12.0)); _zeh[i] = _weich(_zeh[i], 0.0, dt, 12.0)
			var j := 1 - i; if not _schw[j] and _setzt[j] > .06 and (d > .15 or w2 > .50 or absf(_fp[i].y - ort.y) > .5):
				var zj := _ruhe(j); if d + w2 * .3 >= Vector2(zj.x - _fp[j].x, zj.z - _fp[j].z).length() + absf(wrapf(_fg[j] - gier, -PI, PI)) * .3: _hebt(i, inv * z)          # der weiter entfernte zuerst
		_fv[i] = (_fp[i] - alt) / dt
		if not _schw[i] and not war: rutsch = maxf(rutsch, Vector2(alt.x - _fp[i].x, alt.z - _fp[i].z).length())
## Ueber die Kante: Der Fuss geht vor der Mauer hoch und erst dann darueber, hoechstens so schnell, wie man ein Bein anzieht
func _drueber(i: int, dt: float) -> void:
	var d := (_fp[i] - hu_ort).dot(hu_vor); var k := smoothstep(-.50, -.16, d) * (1.0 - smoothstep(hu_tief + .16, hu_tief + .48, d))
	_hu_y[i] = move_toward(_hu_y[i], maxf(hu_ort.y + .07 - _fp[i].y, 0.0) * k, dt * 7.0); _fp[i].y += _hu_y[i]
	_hu_z[i] = move_toward(_hu_z[i], clampf(d + .17, 0.0, .60) if _fp[i].y < hu_ort.y + .03 and d < hu_tief * .5 + .20 else 0.0, dt * 7.0); _fp[i] -= hu_vor * _hu_z[i]
	k *= smoothstep(0.0, .10, _hu_y[i]); _fq[i] = _fq[i].slerp(Quaternion(Vector3.RIGHT, .12), k * .85); _zeh[i] *= 1.0 - k
func _merk_fuss() -> void: _fm = 1.0; for i in 2: _fq0[i] = _fq[i]; _yr0[i] = _yr[i]
## Aufkommen: beide Fuesse stehen, wo sie gerade sind. Wer laeuft, laeuft auf dem vorderen Fuss weiter
func _landen() -> void:
	for i in 2: _boden(i, _fp[i]); _schw[i] = false; _fy[i] = _fp[i].y; _yr[i] = 0.0; _fn[i] = _zn[i]; _setzt[i] = 0.0; _u[i] = 0.0
	_merk_fuss(); if _spr_v > 1.2: _geht = true; _ph = .02 if _spr_dreh else .52; _dazu_gang()
func _dazu_gang() -> void: _p.fill(Vector4.ZERO); var q := _paar(_v); var i := int(q.x); var t := fposmod(_ph, 1.0) * 64.0; _dazu(_p, _ga[i], 64, t, 1.0 - q.y, true); if q.y > .001: _dazu(_p, _ga[i + 1], 64, t, q.y, true)

## Fuss in der Luft: Bahn der Aufnahme, dazu der Rest vom Abheben (klingt ab) und der Boden darunter (hebt sich ueber Kanten)
func _schwung(i: int, ziel: Vector3, hoch: float, u: float, dt: float) -> void:
	_zt[i] -= dt; if _zt[i] <= 0.0 or u > .8: _zt[i] = .04; _boden(i, ziel if u > .5 else ziel + Basis(Vector3.UP, gier) * Vector3.FORWARD * _v * .12)
	if _ub[i] < 0.0 or u < _ub[i]: _ub[i] = minf(u, .7)
	u = (u - _ub[i]) / (1.0 - _ub[i]); var s := 1.0 - smoothstep(0.0, .85, u); _zs[i] = _zy[i] if u < .12 else move_toward(_zs[i], _zy[i], dt * 3.2); _ab_y[i] = minf(_ab_y[i], maxf(_zs[i], ort.y) + .26); var dy := _zs[i] - _ab_y[i]; var hy := smoothstep(0.0, .5, u) if dy > 0.0 else smoothstep(.45, 1.0, u); var o := _ab[i] * s
	_fp[i] = Vector3(ziel.x + o.x, _ab_y[i] + dy * hy + hoch + (.22 if dy > 0.0 else .30) * absf(dy) * sin(PI * u), ziel.z + o.z); _fg[i] = gier + _ab_g[i] * (1.0 - smoothstep(.05, .85, u)); _fy[i] = _fp[i].y - hoch

func _pose(dt: float) -> void:
	var L: Array[Quaternion] = r.L; var R: Array[Quaternion] = r.R; var P: PackedVector3Array = r.P; var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var inv := lage().affine_inverse(); var ruhig := 1.0 - _gk; var atem := sin(r._t * lerpf(1.5, 3.2, _lk)); var am_boden := 1.0 - _spr_k
	var f: Array[Vector3] = [inv * _fp[0], inv * _fp[1]]
	# Becken: Weg und Drehung aus der Aufnahme, dazu Kurvenlage, Anfahren und Bremsen, Hocke
	var neig := clampf(-_dreh * _v * .034, -.24, .24) * _gk * am_boden; var nick := clampf(_acc, -6.0, 6.0) * .020 * am_boden + .10 * clampf(_spr_v, 0.0, 1.0) * _spr_k; var b := _o[0]
	_t_linie(dt); var tk := smoothstep(0.0, 1.0, _tk); _t_nick = _weich(_t_nick, .13 if treppe > 0.0 else (.03 if treppe < 0.0 else 0.0), dt, 5.0); nick += _t_nick
	var hx := b.x + neig * .62; var hy := b.y - .40 * _hock; var hz := b.z - nick * .35 + .05 * _hock; _versatz = _weich(_versatz, clampf((f[0].z + f[1].z) * .5 - (_o[13].z + _o[14].z) * .5, -.16, .16) * ruhig * am_boden, dt, 9.0); hz += _versatz * .7; if tk > 0.0: hy = lerpf(hy, _tw - ort.y - .40 * _hock, tk); _huefte += (_t_ort - ort.y) * tk
	_t_ort = ort.y
	var brems := clampf(maxf(_tk * 2.0, -_acc * .3), 0.0, 1.0)
	for i in 2:
		var k := _knoechel(i, f[i]); var w := 1.0
		if _schw[i]: _los[i] += dt; w = maxf(smoothstep(.6, 1.0, _u[i]), (1.0 - smoothstep(0.0, .3, _u[i])) * (1.0 - brems * smoothstep(.0, .10, _los[i])))          # beim Bremsen laeuft der Takt langsamer: der hintere Fuss ist schon weg und zieht das Becken nicht mehr herunter
		w *= am_boden; var sg := -1.0 if i == 0 else 1.0; var dx := Vector2(k.x - (hx + sg * _hx), k.z - hz).length(); var g := k.y + sqrt(maxf(_lm * _lm - dx * dx, .09)); if g < hy: hy = lerpf(hy, g, w)
	var zur := smoothstep(0.0, 1.0, stuetz_k); if zur > 0.0: hy = lerpf(hy, clampf((inv * stuetz).y + .50, .42, hy), zur)          # auf die Hand gestuetzt: Becken nur knapp ueber der Kante, sonst reicht der Arm nicht
	if _spr < 0.0 and _hock < .05 and hocke <= 0.0 and zur <= 0.0 and luft <= 0.0: _huefte += clampf(_weich(_huefte, maxf(hy, .40), dt, 30.0) - _huefte, -1.35 * dt, 1.35 * dt)          # ein Mensch sackt nicht in einem Bild ab: reicht ein Bein kurz nicht, setzt der Fuss eben etwas spaeter auf
	else: _huefte = _weich(_huefte, maxf(hy, .40), dt, 30.0) if absf(hy - _huefte) < .5 else hy
	if _lande != Vector2.ZERO:                                                            # aufgekommen: die Beine nehmen das Fallen auf (gedaempfte Feder), der Koerper bleibt nicht in einem Bild stehen
		var lz := (_lande.y + _lande.x * 13.0) * dt; var le := exp(-dt * 13.0); _lande = Vector2((_lande.x + lz) * le, (_lande.y - lz * 13.0) * le); if _lande.length() < .001: _lande = Vector2.ZERO
	var ei := clampf(_spr / float(_c.sprung_lauf.absprung), 0.0, 1.0) if _spr >= 0.0 else 0.0          # in die Knie und abdruecken: im Augenblick des Abhebens steigt das Becken schon so schnell wie gleich der ganze Koerper
	hy = maxf(_huefte + _lande.x - .33 * ei * ei * (1.0 - ei), .36)
	var bq := Quaternion(Vector3.BACK, -neig * .75 + .38 * zur) * Quaternion(Vector3.RIGHT, -nick * .5 - .30 * _hock) * _quat(_o[1]); L[0] = bq; R[0] = bq; var hm := Vector3(hx, hy, hz) + _zug * zur; r.wurzel = hm - bq * (r._hip_off as Vector3) - rh[0]; P[0] = hm - bq * (r._hip_off as Vector3)
	# Wirbel, Hals, Kopf: Blick obendrauf
	_kopf = _kopf.lerp(Vector2(clampf(blick.x, -1.0, 1.0) * lerpf(.75, .45, _gk), clampf(blick.y, -.5, .45) * .7), 1.0 - exp(-dt * 4.0))
	var wi := Quaternion(Vector3.RIGHT, -(nick * .5 + .50 * _hock + beuge + .62 * zur) / 3.0 + atem * .0035 * (ruhig + _lk)) * Quaternion(Vector3.UP, -_kopf.x * .05) * _quat(_o[2]); L[bi.spine_01] = wi; L[bi.spine_02] = wi; L[bi.spine_03] = wi
	L[bi.neck_01] = Quaternion(Vector3.UP, -_kopf.x * .34) * Quaternion(Vector3.RIGHT, _kopf.y * .35 + .18 * _hock) * _quat(_o[3]); L[bi.head] = Quaternion(Vector3.UP, -_kopf.x * .51) * Quaternion(Vector3.RIGHT, _kopf.y * .6 + .22 * _hock + nick * .5) * Quaternion(Vector3.BACK, neig * .5) * _quat(_o[4])
	# Arme
	for i in 2:
		var s: String = S[i]; var sg := -1.0 if i == 0 else 1.0; L[bi["clavicle_" + s]] = Quaternion(Vector3.BACK, sg * (atem * .010 * (ruhig + _lk))) * _quat(_o[5 + i]); L[bi["upperarm_" + s]] = Quaternion(Vector3.BACK, sg * (.34 if i == 0 else .42) * _arm_aus) * Quaternion(Vector3.RIGHT, .62 * _hock) * _quat(_o[7 + i]); L[bi["lowerarm_" + s]] = _quat(_o[9 + i]) * Quaternion(Vector3.RIGHT, (.30 if i == 0 else .42) * _arm_aus); L[bi["hand_" + s]] = _quat(_o[11 + i])
		var fi: Dictionary = r._fing_ist[s]; fi.ziel = "locker" if _lk < .5 else "handy"
	# Beine: Fuss steht, wo er steht, Knie zeigt wie in der Aufnahme
	for i in 2:
		var s: String = S[i]; var sg := -1.0 if i == 0 else 1.0; var th: int = bi["thigh_" + s]; var fu: int = bi["foot_" + s]; P[th] = P[0] + bq * (rh[th] - rh[0]); R[th] = bq
		var kn := _o[17 + i]; var pol := Quaternion(Vector3.UP, wrapf(_fg[i] - gier, -PI, PI) * .5) * Vector3(kn.x + sg * (.25 * _hock + .30 * zur), kn.y, kn.z)
		var fq := _fuss_ganz(i); var zk := _knoechel(i, f[i])
		if zur > 0.0: var ab := zk.y - P[th].y; var ns := sqrt(maxf(.44 * .44 - ab * ab, 0.0)); zk.x = lerpf(zk.x, maxf(zk.x, P[th].x + ns), smoothstep(0.0, .5, stuetz_k))          # abgestuetzt gehen beide Beine rechts an der Hand vorbei, nicht unter dem Bauch durch
		pol = _knie_weg(i, pol, (zk - P[th]).normalized(), Vector3(_o[13 + i].x, _o[13 + i].y + .12, _o[13 + i].z) - Vector3(b.x + sg * _hx, b.y, b.z), dt); r.P = P; r._ik(th, bi["calf_" + s], fu, zk, pol, r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fu, fq); P = r.P; L[bi["ball_" + s]] = Quaternion(Vector3.RIGHT, _zeh[i])
	r._fk()
	if zur > .02:                                                                        # reicht der Arm noch nicht bis zur Kante, geht der ganze Koerper das Stueck hin
		var zs := inv * stuetz - (P[bi.upperarm_l] as Vector3); var nr := zs.length() - ((r.laenge.upperarm_l as Vector2).x + (r.laenge.upperarm_l as Vector2).y + .060); _zug = (_zug + zs.normalized() * nr * (.45 if nr > 0.0 else .15)).limit_length(.38)
	else: _zug = Vector3.ZERO
	_haende(dt)
	r._emo_t = maxf(r._emo_t - dt, 0.0); r._emo_k = _weich(r._emo_k, 1.0 if r._emo_t > .25 else 0.0, dt, 8.0); r._sitz = _weich(r._sitz, _hock * .6, dt, 6.0); r._wind = r._wind.lerp(Vector3(sin(r._t * .31) * 1.2 * ruhig, 0, 1.0 + _v * 1.3), minf(1.0, dt * 3.0))
	_mischen(dt)
## Weich aus der gemerkten Haltung in die neue (merke)
func _mischen(dt: float) -> void:
	var L: Array[Quaternion] = r.L; if _mz <= 0.0 or _ml.size() != L.size(): return
	_mz = maxf(0.0, _mz - dt / _md); var k := smoothstep(0.0, 1.0, 1.0 - _mz); for i in _ml.size(): L[i] = _ml[i].slerp(L[i], k)
	r.wurzel = _mw.lerp(r.wurzel, k); r._fk()

## Wohin das Knie zeigt. Steht der Fuss woanders als in der Aufnahme (ueber einer Mauer, auf einer Stufe), dreht die Knierichtung mit dem Bein mit. Und sie dreht hoechstens so schnell um das Bein, wie ein Mensch das kann: sonst klappt das Bein in einem Bild um
func _knie_weg(i: int, pol: Vector3, d: Vector3, d0: Vector3, dt: float) -> Vector3:
	if d0.length_squared() > .01: pol = Quaternion(d0.normalized(), d) * pol
	var q := pol - d * pol.dot(d); var n := q.length(); var alt := _kn_alt[i] - d * _kn_alt[i].dot(d)
	if alt.length() < .05: _kn_alt[i] = q.normalized() if n > 1e-3 else Vector3.FORWARD; return _kn_alt[i]
	alt = alt.normalized(); if n < 1e-3: return alt
	q /= n; var w := alt.signed_angle_to(q, d); var h := dt * 11.0 * smoothstep(.04, .30, n); _kn_alt[i] = alt.rotated(d, clampf(w, -h, h)); return _kn_alt[i]
var _kn_alt: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]; var _dt_a := 1.0 / 60.0          ## Knie links, rechts, Ellbogen links, rechts

## Hand, wie sie gerade wirklich steht (Welt), Achsen wie in greif.x
func hand_welt(s: String) -> Transform3D:
	var h: int = r.bi["hand_" + s]; var ax: Basis = r._handachse[s]; var la: Vector3 = r.R[h] * ax.x; var qu: Vector3 = r.R[h] * ax.y; return lage() * Transform3D(Basis(la, qu, la.cross(qu)), (r.P[h] as Vector3) + la * .082 + (r.R[h] * ax.z) * .030)
func _greifen(s: String, q: Dictionary) -> void:
	if q.get("f", "") != "": r._fing_ist[s].ziel = q.f
	var e := float(q.k); if e < .002: return
	var h: int = r.bi["hand_" + s]; var ax: Basis = r._handachse[s]; var la: Vector3 = r.R[h] * ax.x; var qu: Vector3 = r.R[h] * ax.y; var von := Basis(la, qu, la.cross(qu)).orthonormalized(); var sch: Vector3 = r.P[r.bi["upperarm_" + s]]; var z: Transform3D = lage().affine_inverse() * (q.x as Transform3D)
	var b := Basis(von.get_rotation_quaternion().slerp(z.basis.orthonormalized().get_rotation_quaternion(), e)); var p0: Vector3 = (r.P[h] as Vector3) + la * .082 + (r.R[h] * ax.z) * .030; var pol: Vector3 = (r.P[r.bi["lowerarm_" + s]] as Vector3) - (sch + (r.P[h] as Vector3)) * .5; if pol.length() < .03: pol = Vector3(0, 0, 1)
	var arm := [r.L[r.bi["upperarm_" + s]], r.L[r.bi["lowerarm_" + s]], r.L[h]]; var hz := p0.lerp(z.origin, e); r._hand(s, hz, b.x, b.y, _knie_weg(2 if s == "l" else 3, pol.normalized().lerp((q.get("pol", Vector3(0, -.6, .6)) as Vector3).normalized(), e), (hz - sch).normalized(), Vector3.ZERO, _dt_a))
	if e < .30: AufAb.weich_ein(r, s, arm, smoothstep(0.0, .30, e))
## Haende, die etwas tun: aufheben, abstuetzen, winken
func _haende(dt: float) -> void:
	_dt_a = dt; for i in 2: if not greif.has(S[i]) or float(greif[S[i]].k) < .002: _kn_alt[2 + i] = Vector3.ZERO
	for s: String in greif: _greifen(s, greif[s])
	var win: bool = r._emo_k > .01 and r._emo in ["winken", "jubel", "daumen"]
	if hand > .01 or win:
		var h: int = r.bi.hand_r; var sch: Vector3 = r.P[r.bi.upperarm_r]; var ax: Basis = r._handachse.r; var la: Vector3 = r.R[h] * ax.x; var qu: Vector3 = r.R[h] * ax.y; var ziel: Vector3 = r.P[h] + la * .082 + (r.R[h] * ax.z) * .030; var pol: Vector3 = r.P[r.bi.lowerarm_r] - (sch + r.P[h]) * .5; if pol.length() < .03: pol = Vector3(.3, 0, 1)
		if hand > .01: var e := smoothstep(0.0, 1.0, hand); ziel = ziel.lerp(sch + Vector3(.10, -.30 - .18 * _hock, -.40), e); la = la.lerp(Vector3(0, -.45, -.9), e); qu = qu.lerp(Vector3(1, 0, 0), e); pol = pol.lerp(Vector3(.6, -.6, .4), e)
		else:
			var e := smoothstep(0.0, 1.0, r._emo_k); var wi: float = sin(r._t * 9.5); ziel = ziel.lerp(sch + Vector3(.24 + .06 * wi, .30, -.12), e) + Vector3(.16, 0, -.06) * sin(PI * e); la = la.slerp(Vector3(.10 + .28 * wi, 1.0, -.06).normalized(), e); qu = qu.lerp(Vector3(1.0, 0, .1), e); pol = pol.lerp(Vector3(.8, -.7, .2), e); if e > .35: r._fing_ist.r.ziel = "offen"
		r._hand("r", ziel, la.normalized(), qu, pol)
	if stuetz_k > .01:
		var e := smoothstep(0.0, 1.0, stuetz_k); var h: int = r.bi.hand_l; var ax: Basis = r._handachse.l; var sch: Vector3 = r.P[r.bi.upperarm_l]; var la: Vector3 = r.R[h] * ax.x; var qu: Vector3 = r.R[h] * ax.y; var ziel: Vector3 = (r.P[h] + la * .082).lerp(lage().affine_inverse() * stuetz, e)
		r._hand("l", ziel, la.lerp(Vector3(-.25, -.12, -.95), e).normalized(), qu.lerp(Vector3(-.95, 0, .25), e), Vector3(-.7, -.1, .7).lerp(r.P[r.bi.lowerarm_l] - (sch + r.P[h]) * .5, 1.0 - e)); if e > .4: r._fing_ist.l.ziel = "offen"

## Fuss mit der Neigung des Bodens unter ihm
func _fuss_ganz(i: int) -> Quaternion:
	var n := _fn[i] if not _schw[i] else _fn[i].slerp(_zn[i], clampf(_u[i], 0.0, 1.0)); if n.y > .9995: return _fq[i]
	var a := Basis(Vector3.UP, -gier) * n; var q := Quaternion(Vector3.UP, a.normalized()); return q * _fq[i]
func _knoechel(i: int, z: Vector3) -> Vector3:
	var s: String = S[i]; var fu: Vector3 = r.rh[r.bi["foot_" + s]]; var ba: Vector3 = r.rh[r.bi["ball_" + s]]; z.y += ba.y + r._sohle - fu.y; return z - _fuss_ganz(i) * (ba - fu)
