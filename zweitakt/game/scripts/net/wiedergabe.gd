extends RefCounted
## WIEDERGABE: macht aus den Paketen eines Mitspielers eine weiche Fahrt. Reine Rechnung, keine Knoten: Die Uhrzeit kommt als Zahl herein, darum kann der Pruefstand sie mit gerechneter Zeit testen.
##   nimm(d, an)            Paket (Paket.entpacke) mit Ankunftszeit in ms        lauf(jetzt, echt)   ein Bild weiter (beides ms)
##   danach: ort, dreh, tempo (m/s), dreht (rad/s), t (Zeit des Gezeigten auf der Uhr des Anderen), rollt (geraten statt gewusst)
##   nah 0..1, laufzeit ms (von ihm zu mir): setzt mitfahrer.gd · boden: Callable(Vector3) -> Hoehe
##   Das Tempo im Paket gilt fuer den Punkt am Boden zwischen den Raedern (Paket.packe rechnet um), nicht fuer den Schwerpunkt: Beim Umlegen sind das bis zu 2 m/s Unterschied, das sah man frueher als Zittern.
## SO GEHT ES
##   Uhr:        Jedes Paket traegt die Physik-Uhr des Absenders. Aus den schnellsten Paketen folgt, wie weit seine Uhr gegen meine versetzt ist. Die Anzeige laeuft gleichmaessig und holt nur mit wenigen Prozent Tempo auf, springt also nie.
##   Abstand:    So viel wie die Leitung braucht (Takt + Schwankung), abzueglich VORAUS: So weit darf vorhergesagt werden. Gute Leitung = fast kein Abstand, schlechte = etwas mehr.
##   Vorhersage: Bogen mit seinem Kurventempo, Beschleunigen und Bremsen laufen aus, Bremsen endet im Stand, in der Luft zaehlt die Schwerkraft, Neigen und Nicken klingen ab. Ohne Nachschub rollt er nach 0,2 s sanft aus.
##   Fehler:     Kommt ein Paket, das etwas anderes sagt, wird der Unterschied (Ort und Winkel, samt Tempo) gemerkt und weich abgebaut. Man sieht keinen Sprung, er faehrt nie rueckwaerts und nie durch den Boden.
const Paket := preload("res://scripts/net/paket.gd")
const VORAUS := 95.0                         ## ms, die hoechstens planmaessig vorhergesagt werden
const VORAUS_NAH := 70.0                     ## ms zusaetzlich, wenn er direkt neben mir faehrt (bis zu seiner echten Gegenwart)
const WEITER := .20                          ## s ohne Nachschub in voller Fahrt, danach sanft aus
const NAEHE := 14.0                          ## m: bis hierhin wird ein falsch geratener Ort weich ausgeglichen, darueber neu hingestellt
const FEDER := 7.0                           ## 1/s: so schnell verschwindet der Fehler
const DREHFEDER := 9.0
const TIEF := .06                            ## m: So tief liegt der Bezugspunkt in Schraeglage auch in echt unter der Fahrbahn
const T_LAENGS := .30; const T_KURVE := .35; const T_NICK := .11; const T_HUB := .15
class Probe:
	var z := 0.0; var p := Vector3.ZERO; var q := Quaternion.IDENTITY; var v := Vector3.ZERO; var w := Vector3.ZERO; var d: Dictionary
	var a := Vector4(); var b := Vector4(); var c := Vector4(); var e := Vector4()          ## alles, was gemischt wird
var ort := Vector3.ZERO; var dreh := Quaternion.IDENTITY; var tempo := Vector3.ZERO; var dreht := Vector3.ZERO; var t := INF; var rollt := false
var nah := 0.0; var laufzeit := 0.0; var boden := Callable()
var abstand := 40.0; var schwank := 6.0; var takt := 33.0; var versatz := INF; var neu_gesetzt := false          ## neu_gesetzt: Teleport oder erster Zustand
var l: Array[Probe] = []                     ## nach Zeit sortiert, hoechstens 24
var _an := PackedFloat32Array(); var _basis := 0.0; var _tief := 0.0; var _voll := -1.0; var _gang := 0.0
var _rest := Vector3.ZERO; var _rest_v := Vector3.ZERO; var _dr := Vector3.ZERO; var _dr_v := Vector3.ZERO
var _p := Vector3.ZERO; var _q := Quaternion.IDENTITY; var _v := Vector3.ZERO; var _w := Vector3.ZERO          ## Rohwert zur Zeit t
var _vp := Vector3.ZERO; var _vq := Quaternion.IDENTITY; var _vv := Vector3.ZERO; var _vw := Vector3.ZERO; var _neu := false          ## Rohwert vor dem neuen Paket
var _laengs := 0.0; var _kurve := 0.0; var _i := 0; var _seg := -1.0; var _seg_r := Vector3.ZERO

func leer() -> void: l.clear(); _an.clear(); t = INF; versatz = INF; _rest = Vector3.ZERO; _rest_v = Vector3.ZERO; _dr = Vector3.ZERO; _dr_v = Vector3.ZERO; _neu = false; _voll = -1.0; _gang = 0.0; _seg = -1.0
func letzte() -> Probe: return l[-1] if l.size() else null
const SP := Vector3(0, .68, .05)                ## Schwerpunkt: In der Luft dreht sich das Moped um ihn
static func _probe(d: Dictionary) -> Probe:
	var o := Probe.new(); o.z = float(d.zeit); o.p = d.pos; o.q = d.rot; o.v = d.velocity; o.w = d.angular; o.d = d
	o.a = Vector4(d.lean, d.pitch, d.steer, d.throttle); o.b = Vector4(d.brake_f, d.brake_r, d.clutch, d.rpm); o.c = Vector4(d.load, d.susp_f, d.susp_r, d.spin_r); o.e = Vector4(d.slip_side, d.body_x, d.body_z, d.nitro); return o

## true = angenommen, false = alt oder doppelt
func nimm(d: Dictionary, an: float) -> bool:
	var z := float(d.zeit)
	if _voll >= 0.0:
		if z <= _voll and _voll - z < 5000.0: return false
		if absf(z - _voll) > 5000.0: leer()                                                          # sein Spiel wurde neu gestartet
	var n := _probe(d); var alt := letzte()
	if alt: takt = lerpf(takt, clampf(z - _voll, 8.0, 250.0), .08 if z - _voll > takt else .3)
	if alt and alt.p.distance_to(n.p) > 25.0 + alt.v.length() * clampf((z - alt.z) * .001, 0.0, 1.5): var u := t; l.clear(); _rest = Vector3.ZERO; _rest_v = Vector3.ZERO; _dr = Vector3.ZERO; _dr_v = Vector3.ZERO; _neu = false; neu_gesetzt = true; t = u; alt = null          # Teleport: nicht quer durch die Stadt gleiten
	_messen(an - z); _voll = z
	if alt and not _neu and is_finite(t): _roh(t); _vp = _p; _vq = _q; _vv = _v; _vw = _w; _neu = true
	if d.has("alt"): for x: Dictionary in d.alt: _dazwischen(x, n)
	l.append(n); while l.size() > 24: l.pop_front()
	if l.size() == 1: ort = n.p; dreh = n.q; tempo = n.v; neu_gesetzt = true
	_seg = -1.0; _trend(); return true
## Aeltere Stuetzpunkte aus dem Paket: fuellen Luecken, die ein verlorenes Paket gerissen hat
func _dazwischen(x: Dictionary, n: Probe) -> void:
	var z := n.z - float(x.vor); if l.size() and z <= l[0].z: return
	var i := l.size(); while i > 0 and l[i - 1].z >= z - 5.0:
		if l[i - 1].z < z + 5.0: return
		i -= 1
	var o := Probe.new(); o.z = z; o.p = x.pos; o.q = x.rot; o.v = x.velocity; var g := l[i - 1] if i > 0 else n; o.w = g.w.lerp(n.w, .5); o.d = n.d; o.a = (g.a + n.a) * .5; o.b = (g.b + n.b) * .5; o.c = (g.c + n.c) * .5; o.e = (g.e + n.e) * .5; l.insert(i, o)
## Laufzeit der letzten Pakete: das schnelle Zehntel ist die Uhr, der Rest ist Schwankung
func _messen(v: float) -> void:
	if _an.is_empty(): _basis = v
	_an.append(v - _basis); if _an.size() > 64: _an.remove_at(0)
	var k := _an.duplicate(); k.sort(); var n := k.size() - 1; _tief = _basis + k[int(n * .1)]; var s := k[int(n * .95)] - k[int(n * .1)]; schwank = lerpf(schwank, s, .25 if s > schwank else .03)
	if versatz == INF or absf(_tief - versatz) > 1000.0:
		versatz = _tief; if n > 0: t = INF
	elif n < 8: versatz = minf(versatz, _tief)
## Womit er gerade beschleunigt und wie eng die Kurve ist: aus den letzten 60 ms
func _trend() -> void:
	var b := l[-1]; _laengs = 0.0; _kurve = b.w.y; var vb := Vector2(b.v.x, b.v.z); var i := l.size() - 2
	while i > 0 and b.z - l[i].z < 45.0: i -= 1
	if i < 0: return
	var a := l[i]; var h := (b.z - a.z) * .001; if h < .012 or h > .3: return
	var va := Vector2(a.v.x, a.v.z); _laengs = clampf((vb.length() - va.length()) / h, -14.0, 14.0)
	if vb.length() > 1.5 and va.length() > 1.5: _kurve = clampf(lerpf(-va.angle_to(vb) / h, b.w.y, .5), -4.0, 4.0)          # Winkel im Grundriss laeuft andersherum als die Drehung um Y

func lauf(jetzt: float, echt: float) -> void:
	if l.is_empty(): return
	# Uhr
	versatz += (_tief - versatz) * (1.0 - exp(-echt / (250.0 if _tief < versatz else 900.0)))
	var soll := maxf(takt * 1.15 + schwank - VORAUS, 0.0) - nah * minf(laufzeit, VORAUS_NAH); abstand += (soll - abstand) * (1.0 - exp(-echt / 500.0)); var ziel := jetzt - versatz - abstand
	if _neu: _roh(t); _uebernehmen()
	if not is_finite(t): t = ziel; _gang = 0.0; abstand = soll
	elif absf(ziel - t) > 600.0: _roh(t); _vp = _p; _vq = _q; _vv = _v; _vw = _w; t = ziel; _gang = 0.0; _roh(t); _uebernehmen()
	else:
		var e := ziel - t; var g := .12 if absf(e) > 150.0 else .05; _gang = lerpf(_gang, clampf(e / 500.0, -g, g), 1.0 - exp(-echt * .008)); t += echt * (1.0 + _gang)
	while l.size() > 3 and l[1].z < t - 250.0: l.pop_front()
	_roh(t)
	# Fehler abbauen: gedaempfte Feder, genau gerechnet (egal wie lang das Bild war)
	var s := echt * .001
	if _rest != Vector3.ZERO or _rest_v != Vector3.ZERO:
		var x := _rest_v + _rest * FEDER; var ab := exp(-s * FEDER); _rest = (_rest + x * s) * ab; _rest_v = (_rest_v - x * FEDER * s) * ab
		if _rest.length_squared() < 1e-7 and _rest_v.length_squared() < 1e-6: _rest = Vector3.ZERO; _rest_v = Vector3.ZERO
	if _dr != Vector3.ZERO or _dr_v != Vector3.ZERO:
		var x := _dr_v + _dr * DREHFEDER; var ab := exp(-s * DREHFEDER); _dr = (_dr + x * s) * ab; _dr_v = (_dr_v - x * DREHFEDER * s) * ab
		if _dr.length_squared() < 1e-8 and _dr_v.length_squared() < 1e-7: _dr = Vector3.ZERO; _dr_v = Vector3.ZERO
	var p := _p + _rest; var b := l[-1]; var liegt: bool = b.d.crashed
	if _rest != Vector3.ZERO and not neu_gesetzt and not liegt:                                      # zu weit gerollt: warten, bis er da ist, nicht zurueckfahren
		var vor := _q * Vector3.FORWARD; var vf := _v.dot(vor); var mind := minf(vf, 0.0) * s; var weg := (p - ort).dot(vor)
		if weg < mind: p += vor * (mind - weg); _rest = p - _p; _rest_v -= vor * (_rest_v.dot(vor) + maxf(vf, 0.0))
	if rollt and (_v.y < -.8 or _rest.y < -.02) and boden.is_valid(): var h: float = boden.call(p) - TIEF - p.y; if h > 0.0 and h < 3.0: p.y += h; _rest.y += h; _rest_v.y = maxf(_rest_v.y, -_v.y)
	ort = p; dreh = (_exp(_dr) * _q).normalized() if _dr != Vector3.ZERO else _q; tempo = _v + _rest_v; dreht = _w + _dr_v; neu_gesetzt = false
## Der Rohwert hat sich geaendert (neues Paket): was gerade zu sehen ist, bleibt stehen, der Unterschied wandert in den Rest
func _uebernehmen() -> void:
	_neu = false; _rest += _vp - _p; _rest_v += _vv - _v; _dr = _log(_exp(_dr) * _vq * _q.inverse()); _dr_v += _vw - _w
	if _rest.length() > NAEHE: _rest = Vector3.ZERO; _rest_v = Vector3.ZERO; _dr = Vector3.ZERO; _dr_v = Vector3.ZERO; neu_gesetzt = true
	_rest_v = _rest_v.limit_length(30.0); _dr_v = _dr_v.limit_length(20.0)
static func _exp(r: Vector3) -> Quaternion: var w := r.length(); return Quaternion(r / w, w) if w > 1e-6 else Quaternion.IDENTITY
static func _log(q: Quaternion) -> Vector3:
	if q.w < 0.0: q = -q
	var v := Vector3(q.x, q.y, q.z); var s := v.length(); return v * (2.0 * atan2(s, q.w) / s) if s > 1e-7 else v * 2.0

## Rohwert zur Zeit x: zwischen zwei Zustaenden weich verbunden, dahinter vorhergesagt
func _roh(x: float) -> void:
	var b := l[-1]; rollt = x >= b.z; if rollt: _i = l.size() - 1; _voraus(b, (x - b.z) * .001); return
	var i := l.size() - 2; while i > 0 and l[i].z > x: i -= 1
	_i = maxi(i, 0); if i < 0 or x <= l[0].z: var o := l[0]; _p = o.p; _q = o.q; _v = o.v if i >= 0 and l.size() > 1 and x > o.z - 40.0 else Vector3.ZERO; _w = Vector3.ZERO; return
	var a := l[i]; b = l[i + 1]; var h := (b.z - a.z) * .001; var u := clampf((x - a.z) * .001 / h, 0.0, 1.0)
	if _seg != b.z: _seg = b.z; _seg_r = _log(b.q * a.q.inverse())
	if h > .45: _p = a.p.lerp(b.p, u); _v = (b.p - a.p) / h; _w = _seg_r / h; _q = (_exp(_seg_r * u) * a.q).normalized(); return
	var soll := (a.v + b.v).length() * .5 * h; var g := clampf(b.p.distance_to(a.p) / soll, 0.0, 1.25) if soll > .02 else 1.0          # haengt sein Rechner, kommt er nicht so weit, wie sein Tempo sagt: dann zaehlt der echte Weg
	var u2 := u * u; var u3 := u2 * u; var ma := a.v * (h * g); var mb := b.v * (h * g); var dp := b.p - a.p
	_p = a.p + dp * (3.0 * u2 - 2.0 * u3) + ma * (u3 - 2.0 * u2 + u) + mb * (u3 - u2)
	_v = (dp * (6.0 * u - 6.0 * u2) + ma * (3.0 * u2 - 4.0 * u + 1.0) + mb * (3.0 * u2 - 2.0 * u)) / h
	var wa := a.w * h; var wb := b.w * h; var dw := _seg_r; if (wa + wb).distance_to(dw * 2.0) > .6 + dw.length(): wa = dw; wb = dw          # Drehzahl passt nicht zum Winkel (Sturz, langer Abstand)
	_q = (_exp(dw * (3.0 * u2 - 2.0 * u3) + wa * (u3 - 2.0 * u2 + u) + wb * (u3 - u2)) * a.q).normalized()
	_w = (dw * (6.0 * u - 6.0 * u2) + wa * (3.0 * u2 - 4.0 * u + 1.0) + wb * (3.0 * u2 - 2.0 * u)) / h
func _voraus(b: Probe, h: float) -> void:
	var f := 1.0; if h > WEITER: f = exp(-(h - WEITER) / WEITER); h = WEITER * (2.0 - f)          # sanft ausrollen
	if b.d.crashed: var k := exp(-h * 2.5); _p = b.p + Vector3(b.v.x, 0.0, b.v.z) * ((1.0 - k) / 2.5); _v = Vector3(b.v.x, 0.0, b.v.z) * (k * f); _q = b.q; _w = Vector3.ZERO; return
	var luft: bool = b.d.airborne; if luft:                                                         # Flugbahn des Schwerpunkts, das Moped dreht sich darum
		var c := b.q * SP; var vs := b.v + b.w.cross(c); var kn := exp(-h / .8); _w = b.w * kn; _q = (_exp(b.w * (.8 * (1.0 - kn))) * b.q).normalized(); var c2 := _q * SP
		_p = b.p + c + vs * h - Vector3(0, 4.905 * h * h, 0) - c2; _v = (vs - Vector3(0, 9.81 * h, 0) - _w.cross(c2)) * f; _w *= f; return
	var vh := Vector3(b.v.x, 0.0, b.v.z); var v0 := vh.length(); var a := _laengs; var eg := exp(-h / T_LAENGS); var ga := T_LAENGS * (1.0 - eg); var v1 := v0 + a * ga; var s := v0 * h + a * T_LAENGS * (h - ga)
	if v1 < 0.0: v1 = 0.0; s = clampf(v0 * v0 / maxf(-2.0 * a, .1), 0.0, v0 * h); a = 0.0            # Bremsen endet im Stand
	var ek := exp(-h / T_KURVE); var w := _kurve * T_KURVE * (1.0 - ek); var r := vh / v0 if v0 > .01 else Vector3.ZERO; var rm := r.rotated(Vector3.UP, w * .52); var r1 := r.rotated(Vector3.UP, w)
	var ey := exp(-h / T_HUB); var y := b.v.y * T_HUB * (1.0 - ey); var vy := b.v.y * ey
	_p = b.p + rm * s + Vector3.UP * y; _v = (r1 * v1 + Vector3.UP * vy) * f
	var gier := Vector3(0, b.w.y, 0); var nick := b.w - gier; var en := exp(-h / T_NICK)
	_q = (_exp(gier * (T_KURVE * (1.0 - ek)) + nick * (T_NICK * (1.0 - en))) * b.q).normalized(); _w = (gier * ek + nick * en) * f

## Alles, was kein Ort ist, in den BikeState schreiben. Zahlen folgen weich, Schalter kommen vom naechsten Zustand
var _ma := Vector4(); var _mb := Vector4(); var _mc := Vector4(); var _me := Vector4(); var _schalter: Probe
func fuelle(st: RefCounted, echt: float) -> void:
	if l.is_empty(): return
	var a := l[mini(_i, l.size() - 1)]; var b := l[mini(_i + 1, l.size() - 1)]; var x := clampf((t - a.z) / (b.z - a.z), 0.0, 1.0) if b.z > a.z else 1.0; var k := 1.0 - exp(-echt / 45.0) if _schalter else 1.0
	_ma = _ma.lerp(a.a.lerp(b.a, x), k); _mb = _mb.lerp(a.b.lerp(b.b, x), k); _mc = _mc.lerp(a.c.lerp(b.c, x), k); _me = _me.lerp(a.e.lerp(b.e, x), k)
	st.lean = _ma.x; st.pitch = _ma.y; st.steer = _ma.z; st.throttle = _ma.w; st.brake_f = _mb.x; st.brake_r = _mb.y; st.clutch = _mb.z; st.rpm = _mb.w; st.load = _mc.x; st.susp_f = _mc.y; st.susp_r = _mc.z; st.spin_r = _mc.w; st.slip_side = _me.x; st.body_x = _me.y; st.body_z = _me.z; st.nitro = _me.w
	st.velocity = tempo; st.angular = dreht; var n := b if x > .5 else a; st.clutch_kick = move_toward(st.clutch_kick, 0.0, echt * .0025); if is_same(n, _schalter): return
	_schalter = n; var d := n.d; st.clutch_kick = maxf(st.clutch_kick, d.clutch_kick); st.rpm_max = d.rpm_max; st.gear = d.gear; st.trick = d.trick; st.wheelie_art = d.wheelie_art; st.surface_r = d.surface; st.surface_f = d.surface
	st.engine_on = d.engine_on; st.limiter = d.limiter; st.airborne = d.airborne; st.wheelie = d.wheelie; st.stoppie = d.stoppie; st.crashed = d.crashed; st.headlight = d.headlight; st.brake_light = d.brake_light; st.horn = d.horn; st.contact_f = d.contact_f; st.contact_r = d.contact_r; st.automatik = d.automatik; st.hocke = 1.0 if d.get("hocke", false) else 0.0
