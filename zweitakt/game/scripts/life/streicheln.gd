extends RefCounted
## HALTUNG AM HUND, fuer Fabian, den eigenen Spieler und Mitspieler: in die Hocke gehen und die Hand auf den Kopf legen, oder die Leine halten. Haengt sich in den Gang (bike/zufuss_gang.gd bild_vor).
##   var h := Haltung.new(gang) · h.hund = Hundeknoten (hand_ort(), kopf()) · h.kraul = true/false · h.leine = "" | "l" | "r" · h.takt(dt) je Bild
##   h.k 0..1 = wie weit er unten ist · h.zug = Richtung und Kraft, mit der der Hund zieht (Welt) · h.weg() = alles loslassen
##   Haltung.platz(kopf, hund_gier, von) -> [Vector3, gier]   wo man sich hinstellt, damit die rechte Hand auf dem Kopf liegt
var gang: RefCounted; var hund: Node3D; var kraul := false; var leine := ""; var k := 0.0; var zug := Vector3.ZERO
var _l := {l = 0.0, r = 0.0}; var _t := 0.0; var _hand := 0.0; var _tief := 0.0
func _init(g: RefCounted) -> void: gang = g
func frei() -> bool: return k < .01 and _l.l < .01 and _l.r < .01 and not kraul and leine == ""
func takt(dt: float) -> void:
	k = move_toward(k, 1.0 if kraul else 0.0, dt / .75); for s: String in _l: _l[s] = move_toward(_l[s], 1.0 if leine == s else 0.0, dt / .35)
	if kraul: _t += dt
	elif k <= 0.0: _t = 0.0
	if gang and not frei() and not gang.bild_vor.is_valid(): gang.bild_vor = _vor
	elif frei(): _los()
func _los() -> void: if gang and gang.bild_vor == _vor: gang.bild_vor = Callable(); gang.greif = {}; gang.hocke = 0.0; gang.beuge = 0.0
func weg() -> void: kraul = false; leine = ""; k = 0.0; _l.l = 0.0; _l.r = 0.0; _los()
static func _weich(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)
func _vor(_dt: float) -> void:
	if gang.r == null or not is_instance_valid(gang.r): return
	var g := {}; _tief = _weich(0.0, .8, k); gang.hocke = _tief; gang.beuge = _tief * .27
	for s: String in _l:
		if _l[s] <= .002: continue
		var v := -1.0 if s == "l" else 1.0; var la: Transform3D = gang.lage(); var sch: Vector3 = gang.r.P[gang.r.bi["upperarm_" + s]]; var z: Vector3 = la.affine_inverse().basis * zug
		var x := Vector3(0, -.50, -.86).normalized(); var y := Vector3(0, -.86, .50).normalized(); var o := sch + Vector3(v * .07, -.43, -.23) + z.limit_length(1.0) * Vector3(.05, .04, .13)
		g[s] = {x = la * Transform3D(Basis(x, y, x.cross(y)), o), k = _weich(0.0, 1.0, _l[s]), f = "faust", pol = Vector3(v * .5, -.5, .7)}
	if k > .01 and is_instance_valid(hund):
		var s := "l" if leine == "r" else "r"; var v := -1.0 if s == "l" else 1.0; var ko: Vector3 = hund.hand_ort(); var kb: Basis = hund.kopf().basis.orthonormalized(); var hin: Vector3 = ko - gang.ort; hin.y = 0.0; hin = hin.normalized() if hin.length() > .05 else Basis(Vector3.UP, gang.gier) * Vector3.FORWARD
		var nah := _weich(.45, 1.0, k); var hin_her := sin(_t * 3.4) * nah; var o := ko + kb.z * (.022 + .038 * hin_her) + Vector3.UP * (.012 + .10 * (1.0 - nah) + .012 * maxf(0.0, -cos(_t * 3.4)) * nah)          # streicht zum Nacken, hebt ab, setzt vorn wieder auf
		var x := (hin + Vector3.DOWN * (.10 + .10 * hin_her)).normalized(); var y := Vector3.UP.cross(hin).normalized() * -v; y = (y - x * y.dot(x)).normalized()
		g[s] = {x = Transform3D(Basis(x, y, x.cross(y)), o), k = _weich(.15, .75, k), f = "offen" if nah < .6 else "locker", pol = Vector3(v * .7, -.35, .5)}
	gang.greif = g
static func platz(kopf_ort: Vector3, hund_gier: float, von: Vector3, geht := Callable(), kosten := Callable()) -> Array:
	var best := []; var bd := INF; var hin := Vector2(von.x - kopf_ort.x, von.z - kopf_ort.z).normalized()
	for a: float in [0.0, .7, -.7, 1.3, -1.3, 1.8, -1.8]:
		var d := Basis(Vector3.UP, hund_gier + a) * Vector3.FORWARD; var g := atan2(d.x, d.z); var o := kopf_ort + d * .60 - Basis(Vector3.UP, g) * Vector3(.15, 0, 0); o.y = von.y
		var w := 1.0 - hin.dot(Vector2(d.x, d.z)); if geht.is_valid() and not geht.call(Vector2(o.x, o.z)): w += 5.0
		if kosten.is_valid(): w += float(kosten.call(Vector2(o.x, o.z)))
		if w < bd: bd = w; best = [o, g]
	return best
