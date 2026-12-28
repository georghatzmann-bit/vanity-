extends RefCounted
## BEWEGUNG BEIM TANKEN: was Haende, Oberkoerper, Pistole, Tankdeckel und Sitzbank in jeder Phase tun. Rechnet nur aus Phase und Zeit, darum sieht es beim eigenen Fahrer (tanken.gd) und bei Mitspielern (net/mitfuss.gd) gleich aus.
## zufuss_gang.gd ruft je Bild vor(dt) (Handziele setzen) und nach() (Pistole und Deckel an die Hand haengen). Das Laufen dazwischen macht, wer uns benutzt.
## Er steht seitlich neben dem Stutzen: die Hand auf der Heckseite haelt die Pistole quer vor sich (wie einen Lenkergriff), die andere dreht den Deckel auf und behaelt ihn. Zumachen, Herausziehen und Einhaengen sind dieselben Bewegungen rueckwaerts.
## Lage der Stutzen je Moped (gemessen): data/sprit.json, "stutzen": o Mitte der Oberkante, n Richtung, r Halbmesser, h Hoehe, art deckel|klappe, bank [y, z des Gelenks, z der Griffstelle].
const Saeule := preload("res://scripts/world/zapfsaeule.gd")
const Tank := preload("res://scripts/bike/tank.gd")
enum P {AUS, HIN, AUF, SAEULE, NIMMT, MOPED, STECKT, TANKT, RAUS, ZURUECK, HAENGT, WIEDER, ZU}
static var QUER := -20.0;          ## Grad, so weit zeigt der Griff vom Heck weg zum Fahrer (je Moped "quer" in sprit.json)
static var POL := Vector3(.25, -.8, .5); var gelenk := 0.0          ## gelenk: Grad, so weit ist das Handgelenk der Pistolenhand geknickt (Pruefstand)
const D_BANK := .85; const D_DECKEL := 1.75; const D_NIMMT := 1.25; const D_STECKT := 1.20
var gang: RefCounted; var moped: Node3D; var id := ""; var seite := -1.0; var ding: Dictionary = {}; var phase := P.AUS; var t := 0.0; var fliesst := false; var fehler := 0.0      ## fehler: m, so weit ist die Hand vom Griff weg (Pruefstand)
var _st: Dictionary = {}; var _deckel: MeshInstance3D; var _ring: MeshInstance3D; var _bank: Array = []; var _bk := -1.0; var _beug := 0.0; var _hock := 0.0; var _r := {}; var _zeit := 0.0; var _druck := 0.0

func start(g: RefCounted, m: Node3D, moped_id: String, s: float, d: Dictionary, eltern: Node) -> void:
	gang = g; moped = m; id = moped_id; seite = s; ding = d; _st = Tank.daten().mopeds[id].stutzen; gang.bild_vor = vor; gang.bild_nach = nach
	_deckel = MeshInstance3D.new(); _deckel.mesh = _deckel_netz(); _deckel.top_level = true; _deckel.visible = false; eltern.add_child(_deckel); _ring = MeshInstance3D.new(); _ring.mesh = _ring_netz(); _ring.top_level = true; _ring.visible = false; eltern.add_child(_ring)
	if _st.has("bank"): for n: Node in moped.find_children("sitzbank__*", "Node3D", true, false): if not str(n.get_parent().name).begins_with("sitzbank__"): _bank.append([n, (n as Node3D).transform])
func ende() -> void:
	if gang: gang.greif = {}; gang.beuge = 0.0; gang.hocke = 0.0; gang.bild_vor = Callable(); gang.bild_nach = Callable()
	_bank_stellen(0.0); for n: Variant in [_deckel, _ring]: if is_instance_valid(n): n.queue_free()
	if not ding.is_empty() and is_instance_valid(ding.knoten): ding.knoten.global_transform = ding.halter
	gang = null; phase = P.AUS
func setze(p: int) -> void: if p != phase: phase = p as P; t = 0.0
func dauer(p: int) -> float:
	match p:
		P.AUF, P.ZU: return D_DECKEL + (D_BANK if _st.has("bank") else 0.0)
		P.NIMMT, P.HAENGT: return D_NIMMT * float(ding.get("zeit", 1.0))
		P.STECKT, P.RAUS: return D_STECKT
	return 0.0
func fertig() -> bool: return t >= dauer(phase)
func _nimmt_u() -> float: var u := t / float(ding.get("zeit", 1.0)); return u if phase == P.NIMMT else maxf(D_NIMMT - u, 0.0)          # Nehmen und Zurueckhaengen: derselbe Weg, einmal rueckwaerts

# ---------------------------------------------------------------- Lagen
func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
func stutzen() -> Vector3: return moped.global_transform * _v(_st.o)
func _n() -> Vector3: return (moped.global_basis * _v(_st.n)).normalized()
func _heck() -> Vector3: var z := moped.global_basis.z; z.y = 0.0; return z.normalized()
func _quer() -> Vector3: var h := _heck(); return Vector3(h.z, 0, -h.x) * seite          # vom Moped zum Fahrer
## Hier steht er am Moped: seitlich, den Stutzen vor sich
func platz() -> Transform3D:
	var o := stutzen(); var p := o + _quer() * float(_st.get("abstand", .47)) + _heck() * float(_st.get("nach_hinten", .07)); var w := -_quer(); return Transform3D(Basis(Vector3.UP, atan2(-w.x, -w.z)), Vector3(p.x, moped.global_position.y, p.z))
func hand_p() -> String: return "r" if seite < 0.0 else "l"
func _hand_d() -> String: return "l" if seite < 0.0 else "r"
## Lage der Pistole im Stutzen, vor = so weit noch draussen
func fuell(vor_ := 0.0) -> Transform3D:
	var qw := deg_to_rad(float(ding.get("quer", _st.get("quer", QUER)))); var h := (_heck() * cos(qw) + _quer() * sin(qw)).normalized(); var ta := float(_st.get("neigung", ding.neigung)); var d := (-_n() * cos(ta) - h * sin(ta)).normalized(); var b := (h - d * h.dot(d)).normalized(); var be: float = ding.knick
	var z := -cos(be) * d + sin(be) * b; var y := -sin(be) * d - cos(be) * b; var bs := Basis(y.cross(z), y, z).orthonormalized(); return Transform3D(bs, stutzen() - bs * (ding.punkt as Vector3) - d * vor_)
## So traegt er sie vor sich her: Rohr nach innen und etwas hoch, damit nichts tropft
func _trage() -> Transform3D:
	var g := 1.0 if hand_p() == "r" else -1.0; var q: Array = ding.trage; var z := Vector3(g * float(q[1].x), q[1].y, q[1].z).normalized(); var y := (Vector3.UP - z * z.y).normalized(); var w := sin(_zeit * 6.0) * .004 * clampf(float(gang.v), 0.0, 1.0)
	return gang.lage() * Transform3D(Basis(y.cross(z), y, z), Vector3(g * float(q[0].x), float(q[0].y) + w, q[0].z))
## Hand am Griff: roll = wie weit die Hand um den Griff herum liegt (0 oben, 90 Grad seitlich)
func _am_griff(x: Transform3D, roll: float) -> Transform3D: return x * _rel(roll)
func _rel(roll: float) -> Transform3D:
	var g := 1.0 if hand_p() == "r" else -1.0; var la := Vector3(g * cos(roll), -sin(roll), 0.0); var qu := Vector3.BACK; return Transform3D(Basis(la, qu, la.cross(qu)), ding.get("griff", Vector3(0, -.012, .012)))
func _halt() -> float: return float(ding.get("halt", .62))          # so liegt die Hand beim Tragen am Griff
## Hand flach auf dem Deckel, um seine Achse gedreht
func _am_deckel(o: Vector3, n: Vector3, dreh: float) -> Transform3D:
	var g := 1.0 if _hand_d() == "r" else -1.0; var la := -_quer(); la = (la - n * la.dot(n)).normalized().rotated(n, dreh); var qu := g * la.cross(n); return Transform3D(Basis(la, qu, la.cross(qu)), o - la * .012 + n * .004)
func _schau() -> float: var a: Vector3 = gang.lage().affine_inverse() * (ding.get("anzeige", stutzen()) as Vector3); return clampf(atan2(-a.x, -a.z), -1.5, 1.5)          # Blick zur Anzeige der Saeule
func _pol(s: String) -> Vector3: var g := 1.0 if s == "r" else -1.0; return Vector3(g * POL.x, POL.y, POL.z)          # Ellbogen am Koerper: der Unterarm kommt von hinten an den Griff, sonst faltet sich das Handgelenk
func _s(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)

# ---------------------------------------------------------------- vor dem Bild: Handziele
func vor(dt: float) -> void:
	if phase == P.AUS or not is_instance_valid(moped): return
	t += dt; _zeit += dt; var g := {}; var hp := hand_p(); var hd := _hand_d(); var am := phase in [P.AUF, P.STECKT, P.TANKT, P.RAUS, P.ZU]; var o := stutzen(); var hoch: float = o.y - float(gang.ort.y)
	var bs := clampf(1.32 - hoch, .22, .62) if am else 0.0; var hs := clampf((.84 - hoch) * 1.5, 0.0, .5) if am else 0.0
	if am and float(ding.get("hoch", 0.0)) > 0.0 and phase != P.AUF and phase != P.ZU: bs *= 1.0 - .65 * float(ding.hoch); hs *= .3
	if phase == P.NIMMT or phase == P.HAENGT:
		bs = float(ding.get("beuge", .12))
		if ding.has("hocke"): var u := _nimmt_u(); var h := _s(0.0, .24, u) * (1.0 - (_s(.62, 1.15, u) if phase == P.NIMMT else _s(.95, 1.25, u))); hs = float(ding.hocke) * h; bs *= h          # der Kanister steht am Boden: in die Knie, greifen, aufstehen
	_beug = lerpf(_beug, bs, 1.0 - exp(-dt * 5.0)); _hock = lerpf(_hock, hs, 1.0 - exp(-dt * 7.0)); gang.beuge = _beug; gang.hocke = _hock
	if am: var l: Vector3 = gang.lage().affine_inverse() * o; var gu := 1.0 if phase == P.TANKT and fmod(t, 5.2) > 3.6 else 0.0; gang.blick = Vector2(atan2(-l.x, -l.z) * (1.0 - gu) + gu * _schau(), lerpf(-.5, .05, gu))
	if _deckel.visible and _st.art == "deckel" and phase not in [P.AUF, P.ZU]: g[hd] = {k = 0.0, f = "umarmung", x = Transform3D.IDENTITY}          # Deckel liegt in der Hand
	match phase:
		P.AUF: _auf(t, g)
		P.ZU: _auf(maxf(dauer(P.ZU) - t, 0.0), g)
		P.NIMMT, P.HAENGT:
			var u := _nimmt_u(); var e := _s(.55, D_NIMMT, u); var x: Transform3D = (ding.halter as Transform3D).interpolate_with(_trage(), e); x.origin += (ding.weg as Vector3) * sin(PI * e)
			g[hp] = {x = _am_griff(x, lerpf(ding.roll, _halt(), e)), k = _s(0.0, .46, u), f = "offen" if u < .36 else "lenker", pol = _pol(hp)}; _r = {x = x, fest = u < .55, roll = lerpf(ding.roll, _halt(), e)}
		P.MOPED, P.ZURUECK: var x := _trage(); g[hp] = {x = _am_griff(x, _halt()), k = 1.0, f = "lenker", pol = _pol(hp)}; _r = {x = x, fest = false, roll = _halt()}
		P.STECKT, P.RAUS:
			var u := t if phase == P.STECKT else maxf(D_STECKT - t, 0.0); var e := _s(0.0, .75, u); var x := _trage().interpolate_with(fuell(.115), e); if u > .70: x = fuell(.115 * (1.0 - _s(.70, 1.12, u)))
			x.origin.y += .05 * sin(PI * e); if phase == P.RAUS and u < 1.0 and u > .55: x.origin.y += .006 * sin(t * 40.0) * _s(.55, .7, u) * (1.0 - _s(.85, 1.0, u))          # abtropfen
			g[hp] = {x = _am_griff(x, _halt()), k = 1.0, f = "lenker", pol = _pol(hp)}; _r = {x = x, fest = false, roll = _halt()}
		P.TANKT:
			_druck = move_toward(_druck, 1.0 if fliesst else 0.0, dt * 6.0); var x := fuell(.0); x.origin += Vector3(sin(_zeit * 61.0), sin(_zeit * 53.0), sin(_zeit * 47.0)) * .0005 * _druck; g[hp] = {x = _am_griff(x, _halt()), k = 1.0, f = "faust" if fliesst else "lenker", pol = _pol(hp)}; _r = {x = x, fest = true, roll = _halt()}
		_: _r = {}
	gang.greif = g
func _auf(u: float, g: Dictionary) -> void:
	var hd := _hand_d(); var bank := _st.has("bank")
	if bank:
		if u < D_BANK:
			var e := _s(.32, D_BANK - .02, u); _bank_stellen(e); g[hd] = {x = _am_sitz(e), k = _s(0.0, .30, u), f = "offen" if u < .22 else "umarmung", pol = _pol(hd)}; _deckel.visible = false; _ring.visible = u > .30; if _ring.visible: _deckel_lage(0.0, 0.0); _deckel.visible = true
			return
		_bank_stellen(1.0); u -= D_BANK
	var n := _n(); var o := stutzen(); var an := g.has(hd); var kl: bool = _st.art == "klappe"
	if not an: g[hd] = {}
	if kl:
		var w := _s(.75, 1.20, u); var li := _klappe(w); var dr := -.7 * _s(.40, .62, u) * (1.0 - _s(.66, .78, u)); var am := _am_deckel(o, n, dr); if w > 0.0: am = am.interpolate_with(_an_klappe(li), _s(0.0, .35, w))
		g[hd] = {x = am, k = _s(0.0, .38, u) * (1.0 - _s(1.16, 1.6, u)), f = "umarmung" if u < 1.2 else "locker", pol = _pol(hd)}; _ring.visible = w > .0; _deckel.visible = w > 0.0; _ring.global_transform = _lage_n(o, n); _deckel.global_transform = li; return
	var dreh := lerpf(.55, -.75, _s(.42, 1.02, u)); var hebt := .055 * _s(1.02, 1.28, u); _ring.visible = u > .36 or bank; _deckel.visible = _ring.visible; _r.deckel_los = u > 1.02
	g[hd] = {x = _am_deckel(o + n * (hebt + .010 * _s(.42, 1.02, u)), n, dreh), k = _s(0.0, .40, u) * (1.0 - _s(1.24, D_DECKEL, u)), f = "offen" if u < .30 else "umarmung", pol = _pol(hd)}
	if u <= 1.02: _deckel_lage(.010 * _s(.42, 1.02, u), dreh)
func _lage_n(o: Vector3, n: Vector3) -> Transform3D: var z := _heck(); z = (z - n * z.dot(n)).normalized(); return Transform3D(Basis(n.cross(z), n, z), o)
func _deckel_lage(raus: float, dreh: float) -> void: var x := _lage_n(stutzen() + _n() * raus, _n()); x.basis = x.basis.rotated(_n(), dreh); _deckel.global_transform = x; _ring.global_transform = _lage_n(stutzen(), _n())
## Klappe (Ninja, Jetforce): Gelenk vorn, geht nach vorn auf
func _klappe(w: float) -> Transform3D: var x := _lage_n(stutzen(), _n()); return _um(x, x * Vector3(0, 0, -float(_st.r)), x.basis.x, -1.83 * w)
func _um(x: Transform3D, p: Vector3, achse: Vector3, w: float) -> Transform3D: var b := Basis(achse.normalized(), w); return Transform3D(b * x.basis, p + b * (x.origin - p))
func _an_klappe(li: Transform3D) -> Transform3D: var n := li.basis.y; var g := 1.0 if _hand_d() == "r" else -1.0; var la := -_quer(); la = (la - n * la.dot(n)).normalized(); var qu := g * la.cross(n); return Transform3D(Basis(la, qu, la.cross(qu)), li * Vector3(0, .004, float(_st.r) * .8) - la * .02)
## Sitzbank: Gelenk vorn, die Hand fasst sie an der Seite
var bank_w := 1.20          ## so weit geht sie auf (Bogenmass); Maxis Panne (life/maxi_hilfe.gd) macht sie weiter auf, sonst stoesst der Kopf an
func _bank_stellen(e: float) -> void:
	if absf(e - _bk) < .0001 or _bank.is_empty(): return
	_bk = e; var b: Array = _st.bank; var ge := Vector3(0, b[0], b[1])
	for q: Array in _bank: if is_instance_valid(q[0]): var n: Node3D = q[0]; var elt := moped.global_transform.affine_inverse() * (n.get_parent() as Node3D).global_transform; n.transform = elt.affine_inverse() * _um(elt * (q[1] as Transform3D), ge, Vector3.RIGHT, -bank_w * e) if e > 0.0 else q[1]
func _am_sitz(e: float) -> Transform3D:
	var b: Array = _st.bank; var ge := Vector3(0, b[0], b[1]); var l := _um(Transform3D(Basis.IDENTITY, Vector3(seite * float(b[3] if b.size() > 3 else .125), float(b[0]) + .02, b[2])), ge, Vector3.RIGHT, -bank_w * e); var x := moped.global_transform * l
	var g := 1.0 if _hand_d() == "r" else -1.0; var la := (-_quer() + x.basis.y * .35).normalized(); var n := x.basis.y; n = (n - la * n.dot(la)).normalized(); var qu := -g * la.cross(n); return Transform3D(Basis(la, qu, la.cross(qu)), x.origin)          # Handflaeche nach oben, Finger unter der Kante

# ---------------------------------------------------------------- nach dem Bild: Dinge an die Hand
func nach() -> void:
	if phase == P.AUS or not is_instance_valid(moped): return
	var hd := _hand_d()
	if phase in [P.AUF, P.ZU]:
		if _st.art == "deckel" and _r.get("deckel_los", false): _an_hand(hd)
	elif _st.art == "deckel":
		if _deckel.visible: _an_hand(hd)
	else: _deckel.global_transform = _klappe(1.0)
	if _ring.visible: _ring.global_transform = _lage_n(stutzen(), _n())
	fehler = 0.0; if not _r.has("x") or not is_instance_valid(ding.knoten): return
	var x: Transform3D = _r.x; var h: Transform3D = gang.hand_welt(hand_p()); var soll := _am_griff(x, _r.roll); if gang.greif.has(hand_p()) and float(gang.greif[hand_p()].k) > .98: fehler = h.origin.distance_to(soll.origin)
	var r: Node3D = gang.r; gelenk = rad_to_deg((gang.lage().basis * ((r.P[r.bi["hand_" + hand_p()]] as Vector3) - (r.P[r.bi["lowerarm_" + hand_p()]] as Vector3))).angle_to(h.basis.x))
	ding.knoten.global_transform = x if _r.fest or fehler < .004 else h * _rel(_r.roll).affine_inverse()
func _an_hand(s: String) -> void:
	var h: Transform3D = gang.hand_welt(s); var g := 1.0 if s == "r" else -1.0; var n := h.basis.z * -g; var z := h.basis.y; _deckel.global_transform = Transform3D(Basis(n.cross(z), n, z), h.origin + h.basis.x * .012 - n * .004)

# ---------------------------------------------------------------- Netze: Deckel und offener Stutzen
func _deckel_netz() -> ArrayMesh:
	var r := float(_st.r) - .0015; var h := float(_st.h) - .003; var am := ArrayMesh.new(); var st := Saeule.neu(); var kl: bool = _st.art == "klappe"; var simson := id in ["s51", "s51e", "s50", "star", "habicht"]; var c := Color("#c9ccd0") if simson else Color("#1b1c1e") if not id in ["ninja", "r125"] else Color("#6d7074")
	if kl: h = .010
	Saeule.haut(st, [[Vector3(0, -h, 0), Vector2(r * .94, r * .94), 2.0], [Vector3(0, -h * .80, 0), Vector2(r, r), 2.0], [Vector3(0, -h * .30, 0), Vector2(r, r), 2.0], [Vector3(0, -h * .10, 0), Vector2(r * .95, r * .95), 2.0], [Vector3(0, 0, 0), Vector2(r * .84, r * .84), 2.0], [Vector3(0, .0012, 0), Vector2(r * .40, r * .40), 2.0]], c, 28)
	Saeule.fertig(st, am, "metall" if simson or id in ["ninja", "r125"] else "plast"); st = Saeule.neu(); Saeule.haut(st, [[Vector3(0, -h - .012, 0), Vector2(r * .62, r * .62), 2.0], [Vector3(0, -h + .001, 0), Vector2(r * .66, r * .66), 2.0]], Color("#0e0e0f"), 20); Saeule.fertig(st, am, "plast"); return am
func _ring_netz() -> ArrayMesh:
	var r := float(_st.r); var h := float(_st.h); var am := ArrayMesh.new(); var st := Saeule.neu(); var i := r * .72; var metall := id in ["s51", "s51e", "s50", "star", "habicht", "schwalbe", "sr50", "ninja", "r125"]
	Saeule.haut(st, [[Vector3(0, -h, 0), Vector2(r, r), 2.0], [Vector3(0, -.003, 0), Vector2(r, r), 2.0], [Vector3(0, .0, 0), Vector2(r * .965, r * .965), 2.0]], Color("#a7abb0") if metall else Color("#1d1e20"), 28, false)
	st.set_color(Color("#a7abb0") if metall else Color("#1d1e20")); for k in 28: var a := TAU * k / 28; var b := TAU * (k + 1) / 28; var p := Vector3(cos(a), 0, sin(a)); var q := Vector3(cos(b), 0, sin(b)); Saeule._vier(st, p * r * .965, q * r * .965, q * i, p * i, Vector3(0, -1, 0))
	Saeule.fertig(st, am, "metall" if metall else "plast"); st = Saeule.neu(); for k in 28: var a := TAU * k / 28; var b := TAU * (k + 1) / 28; Saeule._drei(st, Vector3(0, -.0008, 0), Vector3(cos(a) * i, -.0008, sin(a) * i), Vector3(cos(b) * i, -.0008, sin(b) * i), Vector3.UP)
	Saeule.fertig(st, am, "loch"); return am
