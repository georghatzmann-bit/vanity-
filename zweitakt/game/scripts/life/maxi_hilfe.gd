extends "res://scripts/bike/werk_gang.gd"
## HELFEN AN MAXIS SCHWALBE: Der Spieler geht hin, kniet sich hin und macht es mit den Haenden. Laeuft auf jedem Rechner gleich: beim eigenen Fahrer (zufuss.gd) und bei Mitspielern (net/mitfuss.gd), eingehaengt ueber deren gang.haltung.
##   var h := Hilfe.new(); h.los(gang, moped, "kerze"|"sprit"|"kette"|"kabel", eltern, zufuss oder null) · h.takt() je Bild (haengt sich ein, sobald die Figur da ist) · h.fertig · h.schluss() raeumt auf · h.dauer()
## Orte in Metern am Moped: x rechts, y hoch, -z vorn.
const T := preload("res://scripts/bike/teil_bild.gd"); const Z := preload("res://scripts/world/zapfsaeule.gd"); const Tanken := preload("res://scripts/bike/tanken.gd"); const TankBild := preload("res://scripts/bike/tank_bild.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd"); const Sfx := preload("res://scripts/audio/sfx.gd")
const ARTEN := ["kerze", "sprit", "kette", "kabel"]
const PLATZ := {kerze = [Vector3(.61, 0, -.07), 1.0], kabel = [Vector3(.61, 0, -.07), 1.0], kette = [Vector3(-.665, 0, .60), -1.0]}          # wo er kniet, +1 schaut nach links, -1 nach rechts
const ZUG := .62                               ## rad: so weit dreht er das Hinterrad je Zug. Mehr geht nicht, sonst endet die Hand weiter unten, als der Arm reicht
const LANG := {kerze = 10.4, kabel = 6.4, kette = 7.6}
const KZ := Vector3(0, .583, -.103)            ## der kleine Deckel vorn auf dem Tunnel, darunter die Kerze (gemessen am Modell)
const KZ_R := Vector3(0, .7071, .7071)         ## so steht sie heraus: senkrecht zur Schraege
const ABLAGE := Vector3(.175, .312, -.06)      ## rechtes Trittbrett
const RAD := Vector3(-.10, .27, .60)           ## Kettenrad hinten links
var art := ""; var moped: Node3D; var wirt: RefCounted; var fuss: Node3D = null; var fertig := false; var t := 0.0; var stufe := "hin"
var _weg_pts: Array[Vector3] = []; var _eltern: Node; var _dinge := {}; var _tb: RefCounted; var _kan: Node3D; var _ton := 0; var _st_zeit := 0.0; var _rad0 := 0.0; var _an := false; var dreh_rad := 0.0; var gemessen := 0.0
func dauer() -> float: return 13.5 if art == "sprit" else float(LANG[art])
func los(g_: RefCounted, m: Node3D, a_: String, eltern: Node, z: Node3D = null) -> void:
	wirt = g_; moped = m; art = a_ if a_ in ARTEN else "kerze"; _eltern = eltern; fuss = z; hoehe = _hoehe; if fuss and not "maxi" in fuss.halt: fuss.halt.append("maxi")
func _hoehe(p: Vector3) -> float: return _boden_y(p)
var _rq: PhysicsRayQueryParameters3D
func _boden_y(p: Vector3) -> float:
	var y: float = moped.global_position.y if is_instance_valid(moped) else p.y; if not is_instance_valid(moped) or not moped.is_inside_tree(): return y
	if _rq == null: _rq = PhysicsRayQueryParameters3D.new(); _rq.collision_mask = 3
	_rq.from = Vector3(p.x, y + .7, p.z); _rq.to = Vector3(p.x, y - .9, p.z); var h := moped.get_world_3d().direct_space_state.intersect_ray(_rq); return h.position.y if not h.is_empty() else Strecke.hoehe(Vector2(p.x, p.z))
func M() -> Transform3D: var o: Transform3D = moped.global_transform; return Transform3D(Basis(Vector3.UP, atan2(o.basis.z.x, o.basis.z.z)), o.origin)
## Haengt sich beim Wirt ein. Mitspieler laufen vielleicht noch, dann eben ein Bild spaeter
func takt() -> void:
	if fertig or wirt == null: return
	if wirt.r == null or not is_instance_valid(wirt.r) or not is_instance_valid(moped): return
	if wirt.haltung != Callable(self, "_halt"): wirt.haltung = _halt
func schluss() -> void:
	if _tb: _tb.ende(); _tb = null
	for k: String in _dinge: if is_instance_valid(_dinge[k]): _dinge[k].queue_free()
	_dinge.clear(); if is_instance_valid(_kan): _kan.queue_free()
	if wirt and wirt.haltung == Callable(self, "_halt"):
		wirt.haltung = Callable(); if wirt.r != null and is_instance_valid(wirt.r) and not wirt.r.get("_puppe") and r == wirt.r: wirt.an(r, ort, gier, true); wirt.greif = {}; wirt.beuge = 0.0; wirt.hocke = 0.0
	if is_instance_valid(fuss): fuss.halt.erase("maxi")
	fertig = true; r = null

# ---------------------------------------------------------------- je Bild
func _halt(dt: float) -> bool:
	if fertig or not is_instance_valid(moped) or r != null and r != wirt.r and not is_instance_valid(wirt.r): return false
	if not _an or r != wirt.r: _an = true; an(wirt.r, wirt.ort, wirt.gier, true); r.set("gang", wirt); boden_y = moped.global_position.y; _planen()
	t += dt; _st_zeit += dt
	if stufe != "tut": _hin_gehen(dt)
	elif art == "sprit": _sprit(dt)
	else: _tun(dt)
	r.global_transform = lage(); if bild_vor.is_valid(): bild_vor.call(dt); _sprit_haltung()
	var va := maxf(v, 0.0); _acc = _weich(_acc, clampf((va - _v) / dt, -8.0, 8.0), dt, 5.0); _v = va; _dreh = _weich(_dreh, clampf(wrapf(gier - _gier_alt, -PI, PI) / dt, -8.0, 8.0), dt, 6.0); _gier_alt = gier
	_lk = _weich(_lk, smoothstep(2.0, 3.6, _v), dt, 8.0); _gk = _weich(_gk, smoothstep(.08, .8, _v), dt, 7.0); _hock = _weich(_hock, hocke, dt, 7.0 if hocke < _hock else 11.0)
	_sprung(dt); _aufnahme(dt); _fuesse(dt); _pose(dt); if bild_nach.is_valid(): bild_nach.call()
	_dinge_nach()
	wirt.ort = ort; wirt.gier = gier; wirt.v = 0.0
	if is_instance_valid(fuss): fuss.global_position = Vector3(ort.x, fuss.global_position.y if absf(fuss.global_position.y - ort.y) < .05 else ort.y, ort.z); fuss.gier = gier; fuss.velocity = Vector3.ZERO; fuss.tempo = 0.0
	return true
## Weg im Rahmen des Mopeds: nie quer durch das Moped, sondern hinten herum
func _planen() -> void:
	var x := M(); var zi: Vector3; if art == "sprit": _sprit_an(); zi = _tb_platz().origin
	else: zi = x * (PLATZ[art][0] as Vector3)
	_route(zi)
func _route(zi: Vector3) -> void:
	var x := M(); var a := x.affine_inverse() * ort; var b := x.affine_inverse() * zi; _weg_pts.clear()
	if signf(a.x) != signf(b.x) and absf(a.z) < 1.5 or absf(a.x) < .55 and absf(a.z) < 1.2: var sz := 1.25 if a.z > -.9 else -1.35; _weg_pts.append(x * Vector3(signf(a.x) * .62, 0, sz)); _weg_pts.append(x * Vector3(signf(b.x) * .62, 0, sz))
	_weg_pts.append(zi); t = 0.0
func _hin_gehen(dt: float) -> void:
	knie = 0.0; greif = {}; blick = blick.lerp(Vector2(0, -.15), 1.0 - exp(-dt * 6.0))
	if not _weg_pts.is_empty():
		var z := _weg_pts[0]; var d := Vector2(z.x - ort.x, z.z - ort.z); var w := d.length(); var rest := w; for i in range(1, _weg_pts.size()): rest += _weg_pts[i].distance_to(_weg_pts[i - 1])
		if w < (.10 if _weg_pts.size() == 1 else .25): _weg_pts.pop_front(); return
		v = move_toward(v, minf(1.55, sqrt(2.0 * 1.8 * rest) + .15), dt * 3.0); var gz := atan2(-d.x, -d.y); if w > .35 or _weg_pts.size() > 1: gier = rotate_toward(gier, gz, dt * 5.5)
		else: gier = rotate_toward(gier, _soll_gier(), dt * 4.0)
		var s := minf(v * dt, w); ort += Vector3(d.x, 0, d.y) / w * s; ort.y = lerpf(ort.y, _boden_y(ort), 1.0 - exp(-dt * 12.0)); if t < 7.0: return
		ort = _weg_pts[-1]; _weg_pts.clear()                                   # haengt fest: dann eben gleich da
	v = move_toward(v, 0.0, dt * 6.0); ort.y = lerpf(ort.y, _boden_y(ort), 1.0 - exp(-dt * 12.0))
	if stufe == "weg": fertig = fertig or v < .05 and t > .5
	elif absf(wrapf(_soll_gier() - gier, -PI, PI)) > .06 and t < 9.0: gier = rotate_toward(gier, _soll_gier(), dt * 3.4)
	elif v < .05: stufe = "tut"; t = 0.0; _ton = 0
func _soll_gier() -> float:
	if stufe == "weg": return gier
	if art == "sprit" and _tb: return _tb_platz().basis.get_euler().y
	return M().basis.get_euler().y + PI * .5 * float(PLATZ[art][1])
func _ende() -> void: knie = 0.0; greif = {}; blick = Vector2.ZERO; v = 0.0; stufe = "weg"; t = 0.0; _weg_pts.clear(); if art == "kette": _route(M() * Vector3(-.72, 0, 1.75))

# ---------------------------------------------------------------- Knien und schrauben
static func _kf(u: float, l: Array) -> Variant:
	for i in range(l.size() - 1, -1, -1):
		if u >= float(l[i][0]): return l[i][1] if i == l.size() - 1 else lerp(l[i][1], l[i + 1][1], smoothstep(0.0, 1.0, (u - float(l[i][0])) / (float(l[i + 1][0]) - float(l[i][0]))))
	return l[0][1]
func _tun(dt: float) -> void:
	var u := t; var d := dauer(); knie = 1.0 if u < d - .55 else 0.0; seite = "r"; knie_dauer = .70; ort.y = lerpf(ort.y, _boden_y(ort), 1.0 - exp(-dt * 12.0)); boden_y = ort.y; v = 0.0
	tief = 1.0 if art == "kette" else .25          # an der Kette sitzt er auf der Ferse: Kopf unter der Sitzbank, Haende tief
	match art:
		"kerze": _kerze(u)
		"kabel": _kabel(u)
		"kette": _kette(u)
	var p: Vector3 = _blick; var q := lage().affine_inverse() * (M() * p) - Vector3(0, 1.0, 0); var b := Vector2(atan2(q.x, -q.z), atan2(q.y, Vector2(q.x, q.z).length())); blick = blick.lerp(Vector2(clampf(b.x, -.7, .7), clampf(b.y * .8, -.6, .3)), 1.0 - exp(-dt * 5.0))
	if u >= d: _ende()
var _blick := Vector3.ZERO
## Hand: Ort, Finger und Handflaeche am Moped
func _h(s: String, p: Vector3, fi: Vector3, fl: Vector3, k: float, f := "umarmung") -> void:
	var x := M(); if k <= .002: greif.erase(s); return
	greif[s] = {x = griff(s, x * p, x.basis * fi, x.basis * fl), k = k, f = f, pol = Vector3(.45 if s == "r" else -.45, -.75, .35)}
func _klang(nr: int, n: String, p: Vector3, db := 0.0) -> void: if _ton < nr: _ton = nr; Sfx.go(n, M() * p, db)
func _ding(n: String, f: Callable) -> Node3D:
	if not is_instance_valid(_dinge.get(n)): var k: Node3D = f.call(); k.top_level = true; _eltern.add_child(k); _dinge[n] = k
	return _dinge[n]
func _dinge_nach() -> void:
	gemessen = maxf(float(fehler.l), float(fehler.r))
	for s: String in _in_hand: var e: Array = _in_hand[s]; if is_instance_valid(e[0]): e[0].visible = true; e[0].global_transform = hand_welt(s) * (e[1] as Transform3D)
var _in_hand := {}
func _nimmt(s: String, k: Node3D, x := Transform3D.IDENTITY) -> void: _in_hand[s] = [k, x]
func _leg(s: String) -> void:
	if _in_hand.has(s) and is_instance_valid(_in_hand[s][0]): _in_hand[s][0].visible = false
	_in_hand.erase(s)

## Unter dem Tunnel sitzt der Motor, vorn darin der kleine Deckel: dahinter steckt die Kerze
func _dq() -> Basis: return Basis(Vector3.RIGHT, KZ_R, Vector3.RIGHT.cross(KZ_R)).orthonormalized()
func _deckel(u: float, ab_: float, hin: float, her: float, drauf: float) -> void:          # ab_ genommen, hin abgelegt, her wieder genommen, drauf
	var d := _ding("deckel", _deckel_bauen); var lo := _ding("loch", _loch_bauen); var x := M(); lo.visible = u > ab_ + .05 and u < drauf - .02; lo.global_transform = Transform3D(x.basis * _dq(), x * (KZ + KZ_R * .0015)); d.visible = true
	if u < ab_ or u > drauf: d.global_transform = Transform3D(x.basis * _dq(), x * (KZ + KZ_R * .003))
	elif u < hin: d.global_transform = Transform3D(x.basis * _dq().slerp(Basis(), _s_(ab_ + .1, hin, u)), x * (_dh(u, ab_, hin) - Vector3(0, .012, 0)))
	elif u < her: d.global_transform = Transform3D(x.basis, x * ABLAGE)
	else: d.global_transform = Transform3D(x.basis * Basis().slerp(_dq(), _s_(her + .1, drauf - .15, u)), x * (_dh(drauf - u, 0.0, drauf - her) - Vector3(0, .012, 0)))
func _dh(u: float, von: float, bis: float) -> Vector3: return _kf(u, [[von, KZ + KZ_R * .015], [von + (bis - von) * .35, KZ + KZ_R * .08 + Vector3(.05, 0, 0)], [bis, ABLAGE + Vector3(0, .012, 0)]])
## Kerze: Deckel ab, Schluessel vom Trittbrett, sechs Zuege, herausnehmen, buersten, pusten, wieder hinein, Deckel drauf
func _kerze(u: float) -> void:
	var a := KZ_R; var kz := _ding("kerze", func() -> Node3D: return T.ersatz("kerze")); var sl := _ding("schluessel", func() -> Node3D: return T.werkzeug("kerzen")); var bu := _ding("buerste", _buerste); var x := M()
	_deckel(u, 1.0, 1.65, 8.45, 9.2); var brust := Vector3(.30, .78, -.12); _blick = brust if u > 4.0 and u < 6.5 else KZ
	var liegt := ABLAGE + Vector3(-.01, .015, -.10); var dreht := 0.0; if u > 2.35 and u < 3.65: dreht = .5 - .5 * cos((u - 2.35) / 1.3 * TAU * 3.0)
	elif u > 7.15 and u < 8.0: dreht = .5 - .5 * cos((u - 7.15) / .85 * TAU * 2.0)
	var w := (-.55 + 1.1 * dreht) * (1.0 if u < 5.0 else -1.0); var y0 := (Vector3(0, .707, -.707) * .85 + Vector3(.52, 0, 0)).normalized(); var y1 := y0.rotated(a, w); var tq := Basis(y1.cross(a.cross(y1)).normalized(), y1, a.cross(y1)); var am := KZ + a * .02 + a * T.GRIFF_AN.kerzen[0].x + y1 * T.GRIFF_AN.kerzen[0].y
	var schl := u > 2.25 and u < 3.75 or u > 7.05 and u < 8.1; var rp: Vector3
	if u < 1.0: rp = KZ + a * .015
	elif u < 1.65: rp = _dh(u, 1.0, 1.65)
	elif u < 8.45: rp = _kf(u, [[1.65, ABLAGE + Vector3(0, .012, 0)], [1.85, liegt], [2.25, am], [3.75, am], [4.15, brust + Vector3(.0, 0, .05)], [6.2, brust + Vector3(.0, 0, .05)], [6.75, KZ + a * .05], [7.05, am], [8.1, am], [8.45, ABLAGE + Vector3(0, .012, 0)]])
	elif u < 9.2: rp = _dh(9.2 - u, 0.0, .75)
	else: rp = KZ + a * (.015 + .03 * absf(sin((u - 9.2) * 9.0)) * (1.0 - _s_(9.5, 9.7, u)))
	var vorn := _s_(3.8, 4.1, u) * (1.0 - _s_(6.2, 6.6, u)); var fi := Vector3(-1, -.15, -.12).lerp(Vector3(-.50, .35, -.70), vorn); var fl := (-a).lerp(Vector3(-.75, -.1, .6), vorn); stemm = .025 * dreht
	_h("r", rp, fi, fl, _s_(.25, .95, u) * (1.0 - _s_(9.7, 10.1, u)), "faust" if schl else ("offen" if u > 9.2 else "zwicken"))
	var kl := _s_(3.6, 4.25, u) * (1.0 - _s_(5.95, 6.5, u)); var hub_ := sin(u * 19.0) * .022 * _s_(4.3, 4.5, u) * (1.0 - _s_(5.5, 5.7, u))
	if kl > .01: _h("l", brust + Vector3(-.03, .045 + hub_, -.05), Vector3(-.45, .25, .85), Vector3(0, -.6, -.4), kl, "zwicken")
	else: _h("l", Vector3(.10, .47, .13), Vector3(-1, -.25, -.1), Vector3(0, -1, 0), _s_(.5, 1.2, u) * (1.0 - _s_(3.2, 3.6, u)) + _s_(6.5, 6.95, u) * (1.0 - _s_(9.5, 10.0, u)), "offen")
	sl.visible = true; if schl or u > 2.0 and u <= 2.25: sl.global_transform = Transform3D(x.basis * tq, x * (KZ + a * .02 if schl else rp - tq * (T.GRIFF_AN.kerzen[0] as Vector3)))
	else: sl.global_transform = Transform3D(x.basis * Basis(Vector3.BACK, 0) * Basis(Vector3.UP, 1.3) * Basis(Vector3.RIGHT, PI * .5), x * (liegt - Vector3(.02, .006, -.02)))
	if u >= 3.75 and u < 7.0: _nimmt("r", kz, Transform3D(Basis(Vector3.BACK, PI * .5), Vector3(.045, -.02, .0)))
	else: _leg("r"); kz.visible = false
	if kl > .35: _nimmt("l", bu, Transform3D(Basis(), Vector3(.05, -.01, 0)))
	else: _leg("l"); bu.visible = true; bu.global_transform = Transform3D(x.basis * Basis(Vector3.UP, 1.2), x * (ABLAGE + Vector3(.03, .008, .09)))
	var lo: Node3D = _dinge.loch; (lo.get_node("isolator") as Node3D).visible = u < 3.75 or u > 7.0; beuge = .10 * _s_(5.55, 5.75, u) * (1.0 - _s_(6.0, 6.2, u))          # pusten
	if u > 1.05: _klang(1, "teil_einbau", KZ, -10.0)
	if u > 2.4: _klang(2, "ratsche", KZ, -4.0)
	if u > 4.4: _klang(3, "mcd_papier", KZ, -4.0)
	if u > 7.2: _klang(4, "ratsche", KZ, -4.0)
	if u > 9.15: _klang(5, "teil_einbau", KZ, -4.0)
## Zuendkabel: der Deckel liegt schon daneben, das Kabel haengt heraus. Auf die Kerze, nachdruecken, wackeln, Deckel drauf
func _kabel(u: float) -> void:
	_blick = KZ; var a := KZ_R; var lose := Vector3(.150, .455, -.03); var ks := _ding("kabel", _kabel_netz); _deckel(u, -1.0, -.5, 4.35, 5.1); var rp: Vector3
	if u < 4.35: rp = _kf(u, [[0.0, lose], [1.05, lose], [1.35, lose + Vector3(.03, .08, 0)], [2.0, KZ + a * .10], [2.35, KZ + a * .055], [2.5, KZ + a * .045], [2.75, KZ + a * .054], [2.9, KZ + a * .045], [3.1, KZ + a * .052], [3.25, KZ + a * .045], [3.9, KZ + a * .045], [4.35, ABLAGE + Vector3(0, .012, 0)]])
	elif u < 5.1: rp = _dh(5.1 - u, 0.0, .75)
	else: rp = KZ + a * (.015 + .03 * absf(sin((u - 5.1) * 9.0)) * (1.0 - _s_(5.4, 5.6, u)))
	if u > 3.3 and u < 3.9: rp.x += sin(u * 17.0) * .006
	_h("r", rp, Vector3(-1, -.15, -.12), (-a).lerp(Vector3(-.2, -1, .2), 1.0 - _s_(1.2, 1.8, u)), _s_(.3, 1.0, u) * (1.0 - _s_(5.6, 6.0, u)), "zwicken" if u < 5.1 else "offen"); stemm = .03 * (_s_(2.2, 2.5, u) - _s_(3.3, 3.6, u))
	_h("l", Vector3(.10, .47, .13), Vector3(-1, -.25, -.1), Vector3(0, -1, 0), _s_(.5, 1.2, u) * (1.0 - _s_(5.4, 5.9, u)), "offen")
	var kp := lose if u < 1.05 else (rp - a * .035 if u < 3.9 else KZ + a * .010); ks.visible = u < 4.95; ks.setze(M(), KZ + Vector3(.028, -.012, .008), kp, a.lerp(Vector3(-.2, .55, .1), 1.0 - _s_(1.2, 1.9, u)).normalized(), .05 * (1.0 - _s_(1.2, 2.3, u)) + .012)
	if u > 2.45: _klang(1, "teil_einbau", KZ, -6.0)
	if u > 3.2: _klang(2, "teil_einbau", KZ, -3.0)
	if u > 5.05: _klang(3, "teil_einbau", KZ, -6.0)
## Kette: haengt durch, hochheben, aufs Kettenrad, Rad drehen bis sie draufspringt, Spannung fuehlen, Haende abwischen
func _kette(u: float) -> void:
	_blick = RAD; var k := _ding("kette", _ketten_netz); var haengt := Vector3(-.13, .15, .47); var hoch := Vector3(-.15, .365, .635)
	# rechte Hand: hebt die Kette auf den Kranz, dreht dann hinten am Reifen (oben ist das Blech davor), zweimal nachfassen, prueft unten die Spannung
	var zug := 0.0; var rw := 0.0; var frei := 0.0; for i in 2: var a0 := 3.05 + i * .95; zug += _s_(a0, a0 + .60, u); if u > a0 and u < a0 + .95: rw = _s_(a0, a0 + .60, u) - _s_(a0 + .62, a0 + .92, u) * (1.0 if i == 0 else 0.0); frei = sin(clampf((u - a0 - .62) / .30, 0.0, 1.0) * PI) if i == 0 else 0.0
	if u >= 4.95: rw = 1.0
	dreh_rad = -zug * ZUG; var w := 1.42 + rw * ZUG; var am_rad := Vector3(-.055, RAD.y, RAD.z) + Vector3(0, cos(w), sin(w)) * .285 - Vector3(.05 * frei, 0, 0); var zum := _s_(2.6, 3.0, u) * (1.0 - _s_(4.62, 5.0, u))
	var rp: Vector3 = _kf(u, [[0.0, haengt], [1.2, haengt], [2.0, Vector3(-.16, .30, .60)], [2.35, hoch], [2.6, hoch], [3.0, Vector3(-.17, .30, .80)], [4.62, Vector3(-.17, .22, .74)], [5.05, Vector3(-.15, .205, .50)], [5.9, Vector3(-.15, .205, .50)], [7.6, Vector3(-.3, .5, .6)]]); if u > 5.2 and u < 5.85: rp.y += sin((u - 5.2) * 14.0) * .012
	var fi := Vector3(1, .10, -.25).lerp(Vector3(.8, -.35, .30), zum); var fl := (Vector3(0, .9, -.4) if u < 2.4 or u > 4.8 else Vector3(.3, -1, 0)).lerp(Vector3(.1, -cos(w), -sin(w)), zum)
	_h("r", rp.lerp(am_rad, zum), fi, fl, _s_(.4, 1.1, u) * (1.0 - _s_(5.8, 6.2, u)), "zwicken" if u > 4.8 else "umarmung")
	# linke Hand: haelt die Kette vorn auf dem Kranz, waehrend das Rad dreht
	_h("l", Vector3(-.150, .352, .545), Vector3(.85, -.15, .35), Vector3(.25, -1, .1), _s_(1.95, 2.45, u) * (1.0 - _s_(4.6, 5.0, u)), "zwicken")
	var auf := _s_(3.05, 4.55, u); var rein := _s_(5.9, 6.5, u) * .05; k.visible = u < 6.6; k.setze(M(), Vector3(-.108 + rein, .335, .30), RAD + Vector3(-.010 + rein, .072, .0), Vector3(-.108 + rein, .245, .30), rp if u < 2.6 else hoch, auf)
	if u > 1.15: _klang(1, "kette_rasselt", RAD, -8.0)
	if u > 3.05: _klang(2, "kette", RAD, -4.0)
	if u > 4.55: _klang(3, "teil_einbau", RAD, -4.0)
	if u > 6.2: _klang(4, "kleidung", RAD, 0.0); hocke = 0.0
func _s_(a: float, b: float, x: float) -> float: return smoothstep(a, b, x)

# ---------------------------------------------------------------- Sprit: Maxis Kanister, alles Weitere kann bike/tank_bild.gd
func _sprit_an() -> void:
	if _tb: return
	_kan = MeshInstance3D.new(); _kan.mesh = Tanken.kanister_netz(); _kan.name = "Kanister"; _kan.top_level = true; _eltern.add_child(_kan); var x := M(); var p := x * Vector3(.80, 0, 1.02); p.y = _boden_y(p) + .305; _kan.global_transform = Transform3D(x.basis * Basis(Vector3.UP, 1.25 + PI), p)
	_tb = TankBild.new(); _tb.bank_w = BANK; _tb.start(self, moped, "schwalbe", 1.0, Tanken.ding_kanister(_kan, moped), _eltern); _tb.setze(TankBild.P.HIN)
func _an_kanister() -> Transform3D: var x := M(); return Transform3D(x.basis * Basis(Vector3.UP, PI * .5 + .35), x * Vector3(1.10, 0, .92))
var _sp_ := 0; var _von := Transform3D.IDENTITY
## Etwas weiter hinten als sonst beim Tanken: vorn steht die offene Sitzbank, da stoesst der Kopf an
func _tb_platz() -> Transform3D: var pl: Transform3D = _tb.platz(); return Transform3D(pl.basis, pl.origin + M().basis * VERSATZ)
## tank_bild.gd ist fuer den Gang ohne Hinlehnen gemacht. Hier lehnt sich werk_gang.gd selbst so weit vor, wie die Hand braucht: also kein zusaetzliches Buecken, und eine Hand ohne Ziel darf nicht am Nullpunkt der Welt ziehen
func _sprit_haltung() -> void:
	beuge = 0.0
	for s: String in greif: if float(greif[s].get("k", 0.0)) < .002: greif[s].x = lage() * Transform3D(Basis.IDENTITY, Vector3(-.24 if s == "l" else .24, 1.02, -.26))
const VERSATZ := Vector3(0, 0, .20); const BANK := 1.55          # x nach aussen, z nach hinten; BANK: so weit klappt die Sitzbank auf
func _sprit(dt: float) -> void:
	knie = 0.0; v = 0.0; var P := TankBild.P; ort.y = lerpf(ort.y, _boden_y(ort), 1.0 - exp(-dt * 12.0)); boden_y = ort.y
	match _sp_:
		0: _tb.setze(P.AUF); _sp_ = 1
		1: if _tb.fertig(): _sp_ = 2; _tb.setze(P.SAEULE); _von = lage()
		2: if _rueck(dt, _greifplatz()): _sp_ = 3; _tb.setze(P.NIMMT)
		3: if _tb.fertig(): _sp_ = 4; _tb.setze(P.MOPED)
		4: if _rueck(dt, _tb_platz()): _sp_ = 5; _tb.setze(P.STECKT)
		5: if _tb.fertig(): _sp_ = 6; _tb.setze(P.TANKT); _tb.fliesst = true; _klang(1, "tanken", Vector3(0, .74, .36), -6.0)
		6: if _tb.t > 2.6: _sp_ = 7; _tb.fliesst = false; _tb.setze(P.RAUS)
		7: if _tb.fertig(): _sp_ = 8; _tb.setze(P.ZURUECK)
		8: if _rueck(dt, _greifplatz()): _sp_ = 9; _tb.setze(P.HAENGT)
		9: if _tb.fertig(): _sp_ = 10; _tb.setze(P.WIEDER)
		10: if _rueck(dt, _tb_platz()): _sp_ = 11; _tb.setze(P.ZU)
		11: if _tb.fertig(): _sp_ = 12; _tb.ende(); _tb = null; _ende()
	if t > 26.0 and _tb: _tb.ende(); _tb = null; _ende()
## Vor dem Kanister, so dass er in Reichweite der Hand steht
func _greifplatz() -> Transform3D: var k: Vector3 = _tb.ding.halter.origin; var pl: Transform3D = _tb_platz(); var g := pl.basis.get_euler().y; var p := k - Basis(Vector3.UP, g) * Vector3(-.27 if _tb.hand_p() == "l" else .27, 0, -.10); return Transform3D(pl.basis, Vector3(p.x, pl.origin.y, p.z))
## Zwei, drei Schritte zur Seite, ohne sich gross zu drehen
func _rueck(dt: float, z: Transform3D) -> bool:
	var d := Vector2(z.origin.x - ort.x, z.origin.z - ort.z); var w := d.length(); if w > .02: ort += Vector3(d.x, 0, d.y) / w * minf(w, minf(.75, w * 3.0 + .1) * dt)
	gier = lerp_angle(gier, z.basis.get_euler().y, 1.0 - exp(-dt * 6.0)); return w < .03

# ---------------------------------------------------------------- kleine Netze
func _buerste() -> Node3D:
	var o := Node3D.new(); var m := MeshInstance3D.new(); var am := ArrayMesh.new(); var st := Z.neu(); Z.haut(st, [[Vector3(-.05, 0, 0), Vector2(.007, .005), 3.0], [Vector3(.05, 0, 0), Vector2(.007, .005), 3.0]], Color("#8a5a2b"), 12); Z.fertig(st, am, "plast"); st = Z.neu(); Z.haut(st, [[Vector3(.05, 0, 0), Vector2(.006, .006), 2.0], [Vector3(.085, 0, 0), Vector2(.008, .008), 2.0]], Color("#b8923c"), 10); Z.fertig(st, am, "metall"); m.mesh = am; o.add_child(m); return o
func _deckel_bauen() -> Node3D:
	var m := MeshInstance3D.new(); var am := ArrayMesh.new(); var st := Z.neu(); Z.haut(st, [[Vector3(0, -.0015, 0), Vector2(.052, .043), 4.0], [Vector3(0, .0015, 0), Vector2(.052, .043), 4.0], [Vector3(0, .003, 0), Vector2(.049, .040), 4.0]], farbe, 26); Z.fertig(st, am, "plast"); st = Z.neu(); Z.haut(st, [[Vector3(0, .003, 0), Vector2(.008, .008), 2.0], [Vector3(0, .009, 0), Vector2(.010, .010), 2.0], [Vector3(0, .012, 0), Vector2(.008, .008), 2.0]], Color("#b9bcc0"), 14); Z.fertig(st, am, "metall"); m.mesh = am; return m
var farbe := Color("#7fa7a0")
func _loch_bauen() -> Node3D:
	var o := Node3D.new(); var m := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = 1.0; c.bottom_radius = 1.0; c.height = .001; c.radial_segments = 26; m.mesh = c; m.scale = Vector3(.046, 1, .037); var ma := StandardMaterial3D.new(); ma.albedo_color = Color("#0b0b0c"); ma.roughness = 1.0; m.material_override = ma; o.add_child(m)
	var k := MeshInstance3D.new(); var st := Z.neu(); var am := ArrayMesh.new(); Z.haut(st, [[Vector3(0, 0, 0), Vector2(.009, .009), 2.0], [Vector3(0, .016, 0), Vector2(.0075, .0075), 2.0], [Vector3(0, .024, 0), Vector2(.004, .004), 2.0]], Color("#e9e6dd"), 14); Z.fertig(st, am, "plast"); k.mesh = am; k.name = "isolator"; o.add_child(k); return o
func _kabel_netz() -> Node3D: return Strang.new(9, .0042, Color("#141416"), true)
func _ketten_netz() -> Node3D: return Kette.new()
## Kabel: ein paar kurze Stuecke entlang einer Kurve, am Ende der Stecker
class Strang extends Node3D:
	var gl: Array[MeshInstance3D] = []; var kopf: MeshInstance3D
	func _init(n: int, r_: float, c: Color, stecker: bool) -> void:
		var ma := StandardMaterial3D.new(); ma.albedo_color = c; ma.roughness = .6; var cy := CylinderMesh.new(); cy.top_radius = r_; cy.bottom_radius = r_; cy.height = 1.0; cy.radial_segments = 8; cy.rings = 0
		for i in n: var m := MeshInstance3D.new(); m.mesh = cy; m.material_override = ma; add_child(m); gl.append(m)
		if stecker: kopf = MeshInstance3D.new(); var k := CylinderMesh.new(); k.top_radius = .0095; k.bottom_radius = .0125; k.height = .045; k.radial_segments = 14; kopf.mesh = k; kopf.material_override = ma; add_child(kopf)
	func setze(x: Transform3D, a: Vector3, b: Vector3, zu: Vector3, sack: float) -> void:
		global_transform = x; var b2 := b + zu * .03; var c1 := a + Vector3(.03, -.02 - sack, 0); var c2 := b2 + zu * .07 + Vector3(0, -sack * .4, 0); var alt := a; var n := gl.size()
		for i in n:
			var u := (i + 1.0) / n; var p := a.bezier_interpolate(c1, c2, b2, u); var d := p - alt; var y := d.normalized() if d.length() > .0005 else Vector3.UP; var sx := y.cross(Vector3(.3, .2, .9)).normalized(); gl[i].transform = Transform3D(Basis(sx, y * d.length() * 1.06, sx.cross(y)), (p + alt) * .5); alt = p
		if kopf: var y2 := zu.normalized(); var s2 := y2.cross(Vector3(.1, .2, .95)).normalized(); kopf.transform = Transform3D(Basis(s2, y2, s2.cross(y2)), b + zu * .01)
## Kette zwischen Ritzel und Kettenrad: obere Linie, um das Rad, untere Linie haengt in der Hand
class Kette extends Node3D:
	const N := 62
	var mm := MultiMeshInstance3D.new(); var lagen: Array[Transform3D] = []          ## lagen: fuer dev/skizze.gd, ohne Grafikkarte merkt sich das MultiMesh nichts
	func _init() -> void:
		lagen.resize(N); var b := BoxMesh.new(); b.size = Vector3(.0075, .0062, .0105); var ma := StandardMaterial3D.new(); ma.albedo_color = Color("#7a7468"); ma.metallic = .6; ma.roughness = .45; mm.multimesh = MultiMesh.new(); mm.multimesh.transform_format = MultiMesh.TRANSFORM_3D; mm.multimesh.mesh = b; mm.multimesh.instance_count = N; mm.material_override = ma; add_child(mm)
	func setze(x: Transform3D, a: Vector3, oben: Vector3, e: Vector3, hand_: Vector3, auf: float) -> void:
		# die Hand haelt das Ende der Schlaufe; was an Kette uebrig ist, haengt durch. Aufgelegt (auf = 1) laeuft sie stramm um den Kranz
		global_transform = x; var p := PackedVector3Array(); var kranz := Vector3(oben.x, oben.y - .072, oben.z); var mitte := hand_.lerp(kranz, auf); var r_ := lerpf(.022, .072, auf)
		var ri := mitte - (a + e) * .5; var de := atan2(-ri.y, ri.z) * (1.0 - auf); var ganz := (a.distance_to(kranz) + e.distance_to(kranz) + PI * .072 - PI * r_) * .5
		var o1 := mitte + Vector3(0, cos(de), sin(de)) * r_; var u1 := mitte - Vector3(0, cos(de), sin(de)) * r_
		var d1 := a.distance_to(o1); var d2 := e.distance_to(u1); var s1 := sqrt(maxf(.375 * d1 * (ganz - d1), 0.0)) * (1.0 - auf); var s2 := sqrt(maxf(.375 * d2 * (ganz - d2), 0.0)) * (1.0 - auf)
		for i in 15: var u := i / 14.0; p.append(a.lerp(o1, u) - Vector3(0, s1 * .72 * 4.0 * u * (1.0 - u), 0))
		for i in range(1, 12): var w := de + PI * i / 12.0; p.append(mitte + Vector3(0, cos(w), sin(w)) * r_)
		for i in 15: var u := i / 14.0; p.append(u1.lerp(e, u) - Vector3(0, s2 * 4.0 * u * (1.0 - u), 0))
		var l := 0.0; for i in p.size() - 1: l += p[i].distance_to(p[i + 1])
		var s := l / N; var k := 0; var rest := 0.0
		for i in N:
			var z := (i + .5) * s; while k < p.size() - 2 and rest + p[k].distance_to(p[k + 1]) < z: rest += p[k].distance_to(p[k + 1]); k += 1
			var d := p[k + 1] - p[k]; var dl := maxf(d.length(), .0001); var o := p[k] + d * clampf((z - rest) / dl, 0.0, 1.0); var y := d / dl; var up := Vector3.RIGHT.cross(y).normalized(); lagen[i] = Transform3D(Basis(Vector3.RIGHT * (1.0 if i % 2 == 0 else .55), up, y * minf(s / .0105 * .92, 2.4)), o); mm.multimesh.set_instance_transform(i, lagen[i])
