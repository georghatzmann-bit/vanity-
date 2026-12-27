extends "res://scripts/bike/werk_gang.gd"
## GANG FUER MAXI: wie werk_gang.gd (gehen, stehen, knien, Haende am Ding), dazu ein Bein, das den Kickstarter tritt.
##   tritt_k 0..1  rechter Fuss auf dem Pedal (weich vorgeben) · pedal = Weltort der Trittflaeche · hub = m, so weit hebt (+) oder senkt (-) er dabei den Koerper · wucht 0..1 Oberkoerper geht mit
var tritt_k := 0.0; var pedal := Vector3.ZERO; var hub := 0.0; var wucht := 0.0; var fuss_fehler := 0.0
func _haende(dt: float) -> void:
	if tritt_k > .002: _treten()
	super(dt)
func _treten() -> void:
	var L: Array[Quaternion] = r.L; var R: Array[Quaternion] = r.R; var P: PackedVector3Array = r.P; var bi: Dictionary = r.bi; var e := smoothstep(0.0, 1.0, tritt_k); var rh: PackedVector3Array = r.rh
	var fl: Vector3 = P[bi.foot_l]; var ql: Quaternion = R[bi.foot_l]; var fr: Vector3 = P[bi.foot_r]; var qr: Quaternion = R[bi.foot_r]; var kl: Vector3 = P[bi.calf_l]; var kr: Vector3 = P[bi.calf_r]
	# Becken: Gewicht aufs Standbein, mit dem Tritt hoch und runter. Oberkoerper dagegen
	r.wurzel += Vector3(-.035 * e, hub * e, -.03 * e * wucht); L[bi.spine_01] = Quaternion(Vector3.RIGHT, -(.10 + .20 * wucht) * e) * (L[bi.spine_01] as Quaternion); L[bi.spine_02] = Quaternion(Vector3.BACK, -.05 * e) * (L[bi.spine_02] as Quaternion); r._fk(); P = r.P; R = r.R
	# Standbein bleibt, wo es ist (streckt sich, der Fuss hebt sich dabei auf den Ballen, wenn es nicht reicht)
	_bein("l", fl, ql, kl)
	# Trittbein: Ballen auf dem Pedal, Fuss leicht nach vorn unten
	var z: Vector3 = lage().affine_inverse() * pedal; var qz := Quaternion(Vector3.UP, -.18) * Quaternion(Vector3.RIGHT, lerpf(-.12, -.30, wucht)); var ba: Vector3 = rh[bi.ball_r]; ba.y = rh[bi.foot_r].y - float(r._sohle); var ziel := z - qz * (ba - rh[bi.foot_r])
	var p := fr.lerp(ziel, e) + Vector3(.02, .10, 0) * sin(PI * e); var q := qr.slerp(qz, e); _bein("r", p, q, kr.lerp((fr + ziel) * .5 + Vector3(.10, .35, -.55), e))
	r._fk(); fuss_fehler = (r.P[bi.foot_r] as Vector3).distance_to(p)
func _bein(s: String, p: Vector3, q: Quaternion, knie_: Vector3) -> void:
	var bi: Dictionary = r.bi; var th: int = bi["thigh_" + s]; var h: Vector3 = r.P[th]; var lg: Vector2 = r.laenge["thigh_" + s]; var d := p - h; if d.length() > (lg.x + lg.y) * .998: p = h + d.normalized() * (lg.x + lg.y) * .998
	var pol: Vector3 = knie_ - (h + p) * .5; if pol.length() < .03: pol = Vector3(0, 0, -1)
	r._ik(th, bi["calf_" + s], bi["foot_" + s], p, pol.normalized(), r.rn["thigh_" + s], lg); r._setz(bi["foot_" + s], q)
## Nichts Besonderes: aufrecht, wenn gerade niemand etwas vorgibt
func ruhe() -> void: knie = 0.0; hocke = 0.0
