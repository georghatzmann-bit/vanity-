extends "res://scripts/bike/zufuss_gang.gd"
## HALTUNG BEIM SCHRAUBEN: wie zu Fuss (zufuss_gang.gd), dazu auf ein Knie gehen und sich zum Teil hinlehnen, bis die Haende wirklich dran sind.
##   knie 0..1 (Ziel, geht weich) · seite "l" | "r" welches Knie am Boden ist · tief 0 aufrecht auf dem Knie .. 1 sitzt auf der Ferse · ruhig: true = keine Suche nach Boden, y ist fest (Garage)
##   greif, blick, beuge, hocke, bild_vor, bild_nach wie dort. lehn (Bogenmass) stellt sich von selbst ein: so weit, dass jede Hand mit k > .5 ihr Ziel erreicht
##   fehler {l, r}: m zwischen Hand und Ziel im letzten Bild (Pruefstand)
const ARM := .885                            ## bequem: so viel der Armlaenge (Schulter bis Handgelenk), ab da lehnt er sich vor
var knie := 0.0; var seite := "r"; var tief := .0; var boden_y := 0.0; var hoehe := Callable();                ## hoehe: func(ort) -> y, falls der Boden eine Stufe hat (Drehscheibe)
var fehler := {l = 0.0, r = 0.0}; var knie_dauer := .75
var stemm := 0.0;                          ## stemm: Bogenmass, wippt beim Ziehen am Werkzeug mit
var _fehlt := 0.0; var wohin := 0.0; var kk := 0.0; var lehn := 0.0; var neig := 0.0; var dreh := 0.0; var _tf := 0.0; var _dt := .016; var _kh := 0.0

func _boden(i: int, p_: Vector3) -> void: _zy[i] = hoehe.call(p_) if hoehe.is_valid() else boden_y; _zn[i] = Vector3.UP

func _haende(dt: float) -> void:
	_dt = dt; kk = move_toward(kk, clampf(knie, 0.0, 1.0), dt / knie_dauer); _tf = _weich(_tf, tief, dt, 4.0); var k := kk * kk * (3.0 - 2.0 * kk)
	if k > .0005: _knien(k)
	_lehnen(dt); super(dt)
	for s: String in S:
		var q: Dictionary = greif.get(s, {}); fehler[s] = hand_welt(s).origin.distance_to((q.x as Transform3D).origin) if q.has("x") and float(q.k) > .98 else 0.0

## Ein Knie am Boden: Oberschenkel fast senkrecht, Fuss dahinter auf den Zehen, der andere Fuss flach davor. Alles im Figurraum, y = 0 ist der Boden
func _knien(k: float) -> void:
	var L: Array[Quaternion] = r.L; var R: Array[Quaternion] = r.R; var P: PackedVector3Array = r.P; var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var sg := 1.0 if seite == "r" else -1.0; var o := "l" if seite == "r" else "r"
	var lt: Vector2 = r.laenge["thigh_" + seite]; var a := lerpf(.10, .86, _tf); var kn := Vector3(sg * .115, .062, lerpf(-.02, -.16, _tf)); var fq := Quaternion(Vector3.RIGHT, lerpf(-1.02, -1.18, _tf))
	# hinteres Bein: Knie liegt fest, Knoechel ergibt sich aus der Unterschenkellaenge
	var ba: Vector3 = rh[bi["ball_" + seite]]; var fu: Vector3 = rh[bi["foot_" + seite]]; var ab := Vector3(0, ba.y + r._sohle - fu.y + .012, 0) - fq * (ba - fu); var an_ := Vector3(sg * .105, ab.y, kn.z + sqrt(maxf(lt.y * lt.y - pow(ab.y - kn.y, 2.0), .01)))
	var hu := kn + Vector3(-sg * .012, cos(a), sin(a)) * lt.x; var bq := Quaternion(Vector3.UP, sg * .10) * Quaternion(Vector3.RIGHT, -lerpf(.06, .20, _tf)) * Quaternion(Vector3.BACK, -sg * .035); var hm := hu - bq * Vector3(sg * _hx, 0, 0)
	# vorderes Bein: Fuss flach vor der Huefte
	var bo: Vector3 = rh[bi["ball_" + o]]; var fo: Vector3 = rh[bi["foot_" + o]]; var qo := Quaternion(Vector3.UP, sg * .20); var vo := Vector3(-sg * .165, bo.y + r._sohle - fo.y, kn.z - lerpf(.40, .36, _tf)) - qo * (bo - fo)
	# Mischung mit dem Stand: das Becken sinkt senkrecht, der hintere Fuss geht flach ueber den Boden zurueck
	var alt_l: Quaternion = R[bi.foot_l]; var alt_r: Quaternion = R[bi.foot_r]; var pl: Vector3 = P[bi.foot_l]; var pr: Vector3 = P[bi.foot_r]; var kpl: Vector3 = P[bi.calf_l]; var kpr: Vector3 = P[bi.calf_r]; var h0: Vector3 = P[0] + R[0] * (r._hip_off as Vector3); var q0: Quaternion = R[0]
	var ks := smoothstep(0.0, .72, k); var kb := smoothstep(.05, 1.0, k); var h := h0.lerp(hm, kb); h.x = lerpf(h0.x, hm.x, kb); var bq2 := q0.slerp(bq, kb); bq2 = Quaternion(Vector3.RIGHT, -.16 * sin(PI * k)) * bq2
	L[0] = bq2; r.wurzel = h - bq2 * (r._hip_off as Vector3) - rh[0]; r._fk(); P = r.P; R = r.R
	for s: String in S:
		var hint: bool = s == seite; var ziel := an_ if hint else vo; var fz := fq if hint else qo; var p0 := pl if s == "l" else pr; var f0 := alt_l if s == "l" else alt_r; var kz: Vector3 = kpl if s == "l" else kpr; var e := ks if hint else smoothstep(0.0, .5, k)
		var p := p0.lerp(ziel, e) + Vector3.UP * (.07 if hint else .035) * sin(PI * e); var f := f0.slerp(fz, smoothstep(.15, 1.0, e)); var th: int = bi["thigh_" + s]
		var pol0 := kz - (P[th] + p0) * .5; var kn1 := (kn if hint else (P[th] + ziel) * .5 + Vector3(-sg * .10, .10, -.40)) - (P[th] + ziel) * .5; var pol := pol0.normalized().lerp(kn1.normalized(), e); if pol.length() < .05: pol = Vector3(0, 0, -1)
		r._ik(th, bi["calf_" + s], bi["foot_" + s], p, pol.normalized(), r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(bi["foot_" + s], f); L[bi["ball_" + s]] = Quaternion(Vector3.RIGHT, lerpf(0.0, -fq.get_euler().x * .92, e)) if hint else (L[bi["ball_" + s]] as Quaternion).slerp(Quaternion.IDENTITY, e)
	r._fk()

## Oberkoerper zum Ziel: aus der Huefte vor, zur Seite, drehen. Gemessen wird an der Schulter, darum stimmt es bei jedem Moped und jedem Platz. Der Koerper geht voraus (greif[s].fern = wo die Hand hin will)
func _lehnen(dt: float) -> void:
	var bi: Dictionary = r.bi; var sn := 0.0; var dr := 0.0; var n := 0
	for s: String in greif:
		var q: Dictionary = greif[s]; if not q.has("x"): continue
		var z: Vector3 = lage().affine_inverse() * (q.get("fern", q.x) as Transform3D).origin; var d := z - (r.P[bi["upperarm_" + s]] as Vector3); if q.get("ruht", false) and greif.size() > 1: continue
		n += 1; sn += clampf(d.x + (.02 if s == "l" else -.02), -.6, .6) * clampf((d.length() - .40) * 3.0, 0.0, 1.0); dr += atan2(-z.x, -minf(z.z, -.10))
	var zl := 0.0 if n == 0 else lehn + (_fehlt * 3.0 if _fehlt > 0.0 else clampf(_fehlt + .05, -.3, 0.0) * 2.0)
	lehn = _weich(lehn, clampf(zl, -.04, 1.22), dt, 11.0 if n > 0 else 5.0); neig = _weich(neig, clampf(sn / maxf(n, 1) * .75, -.30, .30) if n > 0 else 0.0, dt, 6.0); dreh = _weich(dreh, clampf(dr / maxf(n, 1) * .80, -.95, .95) if n > 0 else 0.0, dt, 7.0)
	var ri := 0.0; var rn := 0.0          # gebeugt wird dorthin, wo die Hand gerade ist; das naechste Ziel dreht ihn erst, wenn er sich wieder aufrichtet. Eine Hand, die nur auf dem Knie liegt (ruht), zaehlt kaum
	for s: String in greif:
		var q: Dictionary = greif[s]; if not q.has("x"): continue
		var z: Vector3 = lage().affine_inverse() * (q.x if float(q.k) > .4 else q.get("fern", q.x) as Transform3D).origin; var gw := .06 if q.get("ruht", false) else 1.0; ri += atan2(-z.x, -minf(z.z, -.16)) * gw; rn += gw
	wohin = _weich(wohin, clampf(ri / maxf(rn, .1), -1.1, 1.1) * lerpf(1.0, .55, clampf(lehn * 1.2, 0.0, 1.0) * (1.0 - kk)) if rn > 0.0 else 0.0, dt, 5.0)
	if absf(lehn) + absf(neig) + absf(dreh) + absf(stemm) > .001:
		var vk := .46 * lerpf(1.0, .45, absf(sin(wohin))); _becken(lehn * vk, dreh * .22, wohin)
		var L: Array[Quaternion] = r.L; var um := dreh * .22 * (1.0 - kk)          # er beugt sich dorthin, wo er hinlangt, nicht stur nach vorn
		for i: String in ["spine_01", "spine_02", "spine_03"]: L[bi[i]] = Quaternion(Vector3.UP, dreh * .26) * Quaternion(Vector3.BACK, -neig * cos(wohin) / 3.0) * Quaternion(Vector3(cos(wohin - um), 0, -sin(wohin - um)), -(lehn * (1.0 - vk) - stemm) / 3.0) * (L[bi[i]] as Quaternion); um += dreh * .26
		var g := Quaternion(Vector3.RIGHT, lehn * .20); L[bi.neck_01] = g * (L[bi.neck_01] as Quaternion); L[bi.head] = g * (L[bi.head] as Quaternion); r._fk()
		# ein Arm, der nichts tut, haengt nach unten und nicht nach hinten
		for s: String in S: var fr := 1.0 - (clampf(float(greif[s].get("k", 0.0)), 0.0, 1.0) if greif.has(s) else 0.0); if fr > .01 and lehn > .02: r._setz(bi["upperarm_" + s], Quaternion(Vector3.RIGHT, lehn * .80 * fr) * (r.R[bi["upperarm_" + s]] as Quaternion))
		r._fk()
	_fehlt = _weg()
## Wie viel weiter als bequem es von der Schulter bis zum weitesten Ziel ist (jetzt, mit der Haltung dieses Bildes). Negativ: er darf sich aufrichten
func _weg() -> float:
	var m := -.3; var inv := lage().affine_inverse()
	for s: String in greif:
		var q: Dictionary = greif[s]; if not q.has("x"): continue
		var sch: Vector3 = r.P[r.bi["upperarm_" + s]]; var lg: Vector2 = r.laenge["upperarm_" + s]; var arm := (lg.x + lg.y) * ARM; m = maxf(m, _gelenk(inv * (q.get("fern", q.x) as Transform3D)).distance_to(sch) - arm)
		if float(q.k) > .5: m = maxf(m, _gelenk(inv * (q.x as Transform3D)).distance_to(sch) - arm)
	return m
## Hand zum Ziel, aber mit einem heilen Handgelenk: der Ellbogen geht dahin, wo der Unterarm die Hand verlaengert, und was dann noch zu weit knickt, dreht die Hand um ihre eigene Mitte. Sie bleibt also genau am Teil
const KNICK := 1.05
func _greifen(s: String, q: Dictionary) -> void:
	if not q.has("x") or float(q.get("k", 0.0)) < .002: super(s, q); return
	var z: Transform3D = lage().affine_inverse() * (q.x as Transform3D); var b := z.basis.orthonormalized(); var sch: Vector3 = r.P[r.bi["upperarm_" + s]]; var lg: Vector2 = r.laenge["upperarm_" + s]; var sg := -1.0 if s == "l" else 1.0; var pol := Vector3.ZERO
	for runde in 10:
		var W := z.origin - b.x * .082 - b.x.cross(b.y) * sg * .030; var d := W - sch; var D := clampf(d.length(), absf(lg.x - lg.y) + .02, (lg.x + lg.y) * .9992); d = d.normalized()
		if runde == 0: pol = (q.get("pol", Vector3(0, -.6, .6)) as Vector3).normalized() * .45 + (-b.x + d * b.x.dot(d)) * .9 + Vector3(sg * .12, 0, 0); pol.y = minf(pol.y, .30)
		var ca := clampf((lg.x * lg.x + D * D - lg.y * lg.y) / (2.0 * lg.x * D), -1.0, 1.0); var o := pol - d * pol.dot(d); if o.length() < .001: break
		var u := (W - sch - (d * ca + o.normalized() * sqrt(maxf(0.0, 1.0 - ca * ca))) * lg.x).normalized(); var w := b.x.angle_to(u); if w <= KNICK: break
		var ax := b.x.cross(u); if ax.length() < .001: break
		b = Basis(ax.normalized(), w - KNICK) * b
	var n := q.duplicate(); n.x = lage() * Transform3D(b, z.origin); n.pol = pol; super(s, n)
## So weit ist das Handgelenk abgeknickt (Grad zwischen Unterarm und Handruecken). Echt gehen etwa 70 bis 80
func knick(s: String) -> float: var h: Vector3 = r.P[r.bi["hand_" + s]]; return rad_to_deg(((r.R[r.bi["hand_" + s]] as Quaternion) * (r._handachse[s] as Basis).x).angle_to(h - (r.P[r.bi["lowerarm_" + s]] as Vector3)))
## Handgelenk zu einer Handlage
func _gelenk(x: Transform3D) -> Vector3: return x.origin - x.basis.x * .082
## Becken kippt um die Hueftgelenke, die Fuesse und Knie bleiben, wo sie sind. Im Stehen geht das Gesaess dabei etwas zurueck
func _becken(vor: float, um: float, hin := 0.0) -> void:
	var L: Array[Quaternion] = r.L; var R: Array[Quaternion] = r.R; var P: PackedVector3Array = r.P; var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var off: Vector3 = r._hip_off; var steh := 1.0 - kk; var h: Vector3 = P[0] + R[0] * off + (Vector3(0, -.05 * vor * vor, 0) + Vector3(sin(hin), 0, cos(hin)) * .20 * sin(vor)) * steh
	var fu := {}; for s: String in S: fu[s] = [P[bi["foot_" + s]], R[bi["foot_" + s]], P[bi["calf_" + s]]]
	L[0] = Quaternion(Vector3.UP, um * steh) * Quaternion(Vector3(cos(hin), 0, -sin(hin)), -vor) * R[0]; r.wurzel = h - L[0] * off - rh[0]; r._fk(); P = r.P
	for s: String in S:
		var th: int = bi["thigh_" + s]; var pol: Vector3 = (fu[s][2] as Vector3) - (P[th] + (fu[s][0] as Vector3)) * .5; if pol.length() < .02: pol = Vector3(0, 0, -1)
		r._ik(th, bi["calf_" + s], bi["foot_" + s], fu[s][0], pol.normalized(), r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(bi["foot_" + s], fu[s][1])
	r._fk()
## Handlage aus Ort, Fingerrichtung und Richtung, in die die Handflaeche zeigt (alles Welt)
static func griff(s: String, o: Vector3, finger: Vector3, flaeche: Vector3) -> Transform3D:
	var la := finger.normalized(); var n := flaeche * (1.0 if s == "r" else -1.0); n = n - la * n.dot(la); n = n.normalized() if n.length() > .01 else la.cross(Vector3.UP).normalized(); var qu := n.cross(la); return Transform3D(Basis(la, qu, la.cross(qu)), o)
