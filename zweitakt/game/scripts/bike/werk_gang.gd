extends "res://scripts/bike/zufuss_gang.gd"
## HALTUNG BEIM SCHRAUBEN: wie zu Fuss (zufuss_gang.gd), dazu auf ein Knie gehen und sich zum Teil hinlehnen, bis die Haende wirklich dran sind.
##   knie 0..1 (Ziel, geht weich) · seite "l" | "r" welches Knie am Boden ist · tief 0 aufrecht auf dem Knie .. 1 sitzt auf der Ferse · ruhig: true = keine Suche nach Boden, y ist fest (Garage)
##   greif, blick, beuge, hocke, bild_vor, bild_nach wie dort. lehn (Bogenmass) stellt sich von selbst ein: so weit, dass jede Hand mit k > .5 ihr Ziel erreicht
##   fehler {l, r}: m zwischen Hand und Ziel im letzten Bild (Pruefstand)
const ARM := .885                            ## bequem: so viel der Armlaenge (Schulter bis Handgelenk), ab da lehnt er sich vor
var knie := 0.0; var seite := "r"; var tief := .0; var boden_y := 0.0; var hoehe := Callable();                ## hoehe: func(ort) -> y, falls der Boden eine Stufe hat (Drehscheibe)
var fehler := {l = 0.0, r = 0.0}; var knie_dauer := .75
var spreiz := 0.0;                         ## 0..1: das vordere Bein steht weiter aussen und naeher bei ihm (am Rad: das Knie ist nicht zwischen Kamera und Haenden)
var stemm := 0.0;                          ## stemm: Bogenmass, wippt beim Ziehen am Werkzeug mit
var _fehlt := 0.0; var wohin := 0.0; var kk := 0.0; var lehn := 0.0; var neig := 0.0; var dreh := 0.0; var _tief_w := 0.0; var _dt := .016; var _kh := 0.0

func _boden(i: int, p_: Vector3) -> void: _zy[i] = hoehe.call(p_) if hoehe.is_valid() else boden_y; _zn[i] = Vector3.UP

func _haende(dt: float) -> void:
	_dt = dt; kk = move_toward(kk, clampf(knie, 0.0, 1.0), dt / knie_dauer); _tief_w = _weich(_tief_w, tief, dt, 4.0); var k := kk * kk * (3.0 - 2.0 * kk)
	if k > .0005: _knien(k)
	_lehnen(dt); super(dt)
	for s: String in S: _frei_vom_rumpf(s, dt)
	_kopf_frei(dt)
	_eng = maxf(_eng - dt * .12, maxf(durch("l") if greif.has("l") else 0.0, durch("r") if greif.has("r") else 0.0))
	for s: String in S:
		var q: Dictionary = greif.get(s, {}); fehler[s] = hand_welt(s).origin.distance_to((q.x as Transform3D).origin) if q.has("x") and float(q.k) > .98 else 0.0

## Ein Knie am Boden: Oberschenkel fast senkrecht, Fuss dahinter auf den Zehen, der andere Fuss flach davor. Alles im Figurraum, y = 0 ist der Boden
func _knien(k: float) -> void:
	var L: Array[Quaternion] = r.L; var R: Array[Quaternion] = r.R; var P: PackedVector3Array = r.P; var rh: PackedVector3Array = r.rh; var bi: Dictionary = r.bi; var sg := 1.0 if seite == "r" else -1.0; var o := "l" if seite == "r" else "r"
	var lt: Vector2 = r.laenge["thigh_" + seite]; var a := lerpf(.10, .86, _tief_w); var kn := Vector3(sg * .115, .062, lerpf(-.02, -.16, _tief_w)); var fq := Quaternion(Vector3.RIGHT, lerpf(-1.02, -1.18, _tief_w))
	# hinteres Bein: Knie liegt fest, Knoechel ergibt sich aus der Unterschenkellaenge
	var ba: Vector3 = rh[bi["ball_" + seite]]; var fu: Vector3 = rh[bi["foot_" + seite]]; var ab := Vector3(0, ba.y + r._sohle - fu.y + .012, 0) - fq * (ba - fu); var an_ := Vector3(sg * .105, ab.y, kn.z + sqrt(maxf(lt.y * lt.y - pow(ab.y - kn.y, 2.0), .01)))
	var hu := kn + Vector3(-sg * .012, cos(a), sin(a)) * lt.x; var bq := Quaternion(Vector3.UP, sg * .10) * Quaternion(Vector3.RIGHT, -lerpf(.06, .20, _tief_w)) * Quaternion(Vector3.BACK, -sg * .035); var hm := hu - bq * Vector3(sg * _hx, 0, 0)
	# vorderes Bein: Fuss flach vor der Huefte
	var bo: Vector3 = rh[bi["ball_" + o]]; var fo: Vector3 = rh[bi["foot_" + o]]; var qo := Quaternion(Vector3.UP, sg * (.20 + .40 * spreiz)); var vo := Vector3(-sg * (.165 + .13 * spreiz), bo.y + r._sohle - fo.y, kn.z - lerpf(.40, .36, _tief_w) + .13 * spreiz) - qo * (bo - fo)
	# Mischung mit dem Stand: das Becken sinkt senkrecht, der hintere Fuss geht flach ueber den Boden zurueck
	var alt_l: Quaternion = R[bi.foot_l]; var alt_r: Quaternion = R[bi.foot_r]; var pl: Vector3 = P[bi.foot_l]; var pr: Vector3 = P[bi.foot_r]; var kpl: Vector3 = P[bi.calf_l]; var kpr: Vector3 = P[bi.calf_r]; var h0: Vector3 = P[0] + R[0] * (r._hip_off as Vector3); var q0: Quaternion = R[0]
	var ks := smoothstep(0.0, .72, k); var kb := smoothstep(.05, 1.0, k); var h := h0.lerp(hm, kb); h.x = lerpf(h0.x, hm.x, kb); var bq2 := q0.slerp(bq, kb); bq2 = Quaternion(Vector3.RIGHT, -.16 * sin(PI * k)) * bq2
	L[0] = bq2; r.wurzel = h - bq2 * (r._hip_off as Vector3) - rh[0]; r._fk(); P = r.P; R = r.R
	for s: String in S:
		var hint: bool = s == seite; var ziel := an_ if hint else vo; var fz := fq if hint else qo; var p0 := pl if s == "l" else pr; var f0 := alt_l if s == "l" else alt_r; var kz: Vector3 = kpl if s == "l" else kpr; var e := ks if hint else smoothstep(0.0, .5, k)
		var p := p0.lerp(ziel, e) + Vector3.UP * (.07 if hint else .035) * sin(PI * e); var f := f0.slerp(fz, smoothstep(.15, 1.0, e)); var th: int = bi["thigh_" + s]
		var pol0 := kz - (P[th] + p0) * .5; var kn1 := (kn if hint else (P[th] + ziel) * .5 + Vector3(-sg * (.10 + .22 * spreiz), .10, -.40)) - (P[th] + ziel) * .5; var pol := pol0.normalized().lerp(kn1.normalized(), e); if pol.length() < .05: pol = Vector3(0, 0, -1)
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
	zl -= clampf(_eng - .015, 0.0, .10) * 9.0 * (1.0 - clampf(_fehlt * 20.0, 0.0, 1.0))          # ein Arm klemmt am Bauch: aufrichten, solange beide Haende trotzdem hinkommen
	if _schwenk > .35: zl = maxf(minf(zl, zl * (1.0 - .70 * smoothstep(.35, 1.1, _schwenk))), lehn + clampf(_hart + .035, -.3, .3) * 3.0)          # dreht er sich zu etwas ganz anderem hin, richtet er sich dabei auf, statt gebueckt mit dem Kopf am Moped entlangzufegen
	lehn = _weich(lehn, clampf(zl, -.04, 1.22), dt, 11.0 if n > 0 else 5.0); neig = _weich(neig, clampf(sn / maxf(n, 1) * .75, -.30, .30) + _dseite * .34 if n > 0 else 0.0, dt, 6.0); dreh = _weich(dreh, clampf(dr / maxf(n, 1) * .80, -.95, .95) if n > 0 else 0.0, dt, 7.0)
	var ri := 0.0; var rn := 0.0; var rf := 0.0          # gebeugt wird dorthin, wo die Hand gerade ist; das naechste Ziel dreht ihn erst, wenn er sich wieder aufrichtet. Eine Hand, die nur auf dem Knie liegt (ruht), zaehlt kaum
	for s: String in greif:
		var q: Dictionary = greif[s]; if not q.has("x"): continue
		var z: Vector3 = lage().affine_inverse() * (q.x if float(q.k) > .4 else q.get("fern", q.x) as Transform3D).origin; var gw := .06 if q.get("ruht", false) else 1.0; ri += atan2(-z.x, -minf(z.z, -.16)) * gw; rn += gw; var zf: Vector3 = lage().affine_inverse() * (q.get("fern", q.x) as Transform3D).origin; rf += atan2(-zf.x, -minf(zf.z, -.16)) * gw
	_schwenk = absf(clampf(rf / rn, -1.1, 1.1) - wohin) if rn > .5 and kopf_nah.is_valid() else 0.0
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
	var m := -.3; var inv := lage().affine_inverse(); _hart = -.3
	for s: String in greif:
		var q: Dictionary = greif[s]; if not q.has("x"): continue
		var sch: Vector3 = r.P[r.bi["upperarm_" + s]]; var lg: Vector2 = r.laenge["upperarm_" + s]; var arm := (lg.x + lg.y) * lerpf(reich, .965, _druck); m = maxf(m, _gelenk(inv * (q.get("fern", q.x) as Transform3D)).distance_to(sch) - arm)
		if float(q.k) > .5: var ab := _gelenk(inv * (q.x as Transform3D)).distance_to(sch); m = maxf(m, ab - arm); _hart = maxf(_hart, ab - lg.x - lg.y)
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
## Steckt dieser Arm im eigenen Rumpf? Tiefe in m (0 = frei). Rumpf = Ellipse um die Wirbelsaeule, der Oberarm zaehlt erst ab der Haelfte: oben gehoert er an die Schulter
func durch(s: String) -> float: return _im_rumpf(r.P[r.bi["upperarm_" + s]], r.P[r.bi["lowerarm_" + s]], r.P[r.bi["hand_" + s]])
const RUMPF := Vector3(.150, .120, .035)          # halbe Breite, halbe Tiefe, so weit liegt die Mitte vor der Wirbelsaeule
func _im_rumpf(sch: Vector3, ell: Vector3, ha: Vector3) -> float:
	var bi: Dictionary = r.bi; var w: Array[Vector3] = [r.P[bi.pelvis], r.P[bi.spine_03], r.P[bi.neck_01]]; var re: Vector3 = (r.P[bi.upperarm_r] as Vector3) - (r.P[bi.upperarm_l] as Vector3); var m := 0.0
	for i in 8:
		var p := sch.lerp(ell, .55 + i * .15) if i < 4 else ell.lerp(ha, (i - 3) * .25)
		for k in 2:
			var a := w[k]; var ac := w[k + 1] - a; var t := (p - a).dot(ac) / ac.length_squared(); if t < 0.0 or t > 1.0: continue
			var auf := ac.normalized(); var x := (re - auf * re.dot(auf)).normalized(); var vor := auf.cross(x); var v := p - a - ac * t - vor * RUMPF.z; m = maxf(m, (1.0 - Vector2(v.dot(x) / RUMPF.x, v.dot(vor) / RUMPF.y).length()) * RUMPF.y)
	return m
## Der Ellbogen weicht dem eigenen Koerper aus: er dreht um die Linie Schulter bis Hand, die Hand bleibt genau, wo sie ist. Gesucht wird der kleinste Winkel, bei dem der Arm frei ist und das Handgelenk heil bleibt
var _aus := {l = 0.0, r = 0.0}; var _war := {l = 0.0, r = 0.0}; var _eng := 0.0
## Der Kopf weicht einem grossen Teil aus (Rad, Gabel): er neigt ihn zur Seite oder zurueck, statt mit dem Gesicht hindurchzugehen
var kopf_nah := Callable(); var _kv := Vector2.ZERO          ## kopf_nah: (Kopfmitte in Welt) -> Punkte des Teils in der Naehe (Welt)
const KOPF := .135
var reich := ARM; var _schwenk := 0.0; var _hart := -.3; var _druck := 0.0; var _dseite := 0.0          ## reicht das Neigen nicht: wie sehr das Teil noch am Kopf ist (0 bis 1), nach welcher Seite er weg will. Dann streckt er die Arme weiter und lehnt sich zur Seite, siehe _lehnen
func _kopf_frei(dt: float) -> void:
	if not kopf_nah.is_valid(): return
	var hi: int = r.bi["head"]; var ni: int = r.bi["neck_01"]; var N: Vector3 = r.P[ni]; var v: Vector3 = (r.P[hi] as Vector3) - N; v += v.normalized() * .07; var lg := lage(); var pk: PackedVector3Array = kopf_nah.call(lg * (N + v)); var best := Vector2.ZERO; var rest := 0.0; var weg := 0.0
	if pk.size() > 0:
		var iv := lg.affine_inverse(); var bw := INF
		for i in pk.size(): pk[i] = iv * pk[i]
		for i in 25:
			var k := Vector2.ZERO if i == 0 else Vector2.from_angle(((i - 1) % 8) * PI / 4.0) * (.22 * (1 + (i - 1) / 8)); var m := N + (v if i == 0 else v.rotated(Vector3(k.x, 0, k.y).normalized(), k.length())); var b := 9.0
			var bp := m
			for p in pk:
				var bq := m.distance_squared_to(p); if bq < b: b = bq; bp = p
			var ko := maxf(0.0, KOPF - sqrt(b)) * 40.0 + k.length() * .8 + k.distance_to(_kv) * .5
			if ko < bw: bw = ko; best = k; rest = clampf((KOPF - sqrt(b)) * 12.0, 0.0, 1.0); weg = (m - bp).normalized().x
	_druck = _weich(_druck, rest, dt, 9.0); _dseite = _weich(_dseite, weg * rest, dt, 7.0)
	_kv = _kv.lerp(best, 1.0 - exp(-9.0 * dt)); if _kv.length() < .004: return
	var q := Quaternion(Vector3(_kv.x, 0, _kv.y).normalized(), _kv.length()); var qn: Quaternion = q * (r.R[ni] as Quaternion); var qh: Quaternion = q * (r.R[hi] as Quaternion); r.P[hi] = N + q * ((r.P[hi] as Vector3) - N); r._setz(ni, qn); r._setz(hi, qh)
var hindernis := Callable()          ## (a, b in Welt) -> wie tief (m) der Unterarm durch etwas Festes geht (Kartonwand), 0 = frei
func _tief(A: Vector3, E: Vector3, H: Vector3) -> float:
	var m := _im_rumpf(A, E, H); if hindernis.is_valid(): var lg := lage(); m += float(hindernis.call(lg * E, lg * H))
	return m
func _frei_vom_rumpf(s: String, dt: float) -> void:
	var k := clampf(float(greif[s].get("k", 0.0)), 0.0, 1.0) if greif.has(s) else 0.0; if k < .002 and absf(_aus[s]) < .01: _aus[s] = 0.0; _war[s] = k; return
	var u: int = r.bi["upperarm_" + s]; var lo: int = r.bi["lowerarm_" + s]; var ha: int = r.bi["hand_" + s]; var A: Vector3 = r.P[u]; var E: Vector3 = r.P[lo]; var H: Vector3 = r.P[ha]; var ax := H - A; if ax.length() < .05: return
	ax = ax.normalized(); var hx: Vector3 = (r.R[ha] as Quaternion) * (r._handachse[s] as Basis).x; var best := 0.0; var bw := INF
	for i in 31:
		var w := (i + 1) / 2 * .20 * (1.0 if i % 2 == 0 else -1.0); if absf(w) > 3.0: continue
		var E2 := A + (E - A).rotated(ax, w); var ko := _tief(A, E2, H) * 40.0 + maxf(0.0, hx.angle_to(H - E2) - 1.20) * 2.5 + absf(w) * .22 + absf(w - float(_aus[s])) * .12
		if ko < bw: bw = ko; best = w
	var tief_ := _tief(A, A + (E - A).rotated(ax, _aus[s]), H); _aus[s] = best if float(_war[s]) < .002 and k > .9 else _weich(_aus[s], best if k > .02 else 0.0, dt, 14.0 + 40.0 * clampf(tief_ / .05, 0.0, 1.0)); _war[s] = k; var q := Quaternion(ax, _aus[s] * smoothstep(0.0, .35, k)); if absf(_aus[s]) < .005: return
	var qu: Quaternion = q * (r.R[u] as Quaternion); var ql: Quaternion = q * (r.R[lo] as Quaternion); var qh: Quaternion = r.R[ha]; r._setz(u, qu); r.P[lo] = A + q * (E - A); r._setz(lo, ql); r.P[ha] = H; r._setz(ha, qh)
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
