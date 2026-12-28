extends Node3D
## GRUNDLAGE fuer Kontrolle (polizei_kontrolle.gd) und Festnahme (polizei_festnahme.gd): zwei Beamte, der Spieler, Papiere in den Haenden, Kamera, Wege, F-Taste. Bewegt nur, rechnet keine Strafe.
##   starte(polizei, streifenwagen, grund) -> bool   false = geht hier nicht (kein Modell), dann laeuft der einfache Ablauf in police.gd
##   fenster: bool    die ersten Sekunden darf er noch abhauen (police.gd fragt) · abbruch() Beamte laufen zurueck in den Wagen, alles frei · ergebnis() sofort zum Schluss (F halten)
##   Signale: buchen (genau einmal, police.gd rechnet und setzt erg) · frei (Eingabe wieder frei) · fertig (Beamte sitzen, Wagen darf fahren)
## Ablauf: schritte = [{f = Callable(dt) -> bool, max = s}], neu = erster Aufruf dieses Schritts. Jeder Schritt endet spaetestens nach max, nach GRENZE s ist immer Schluss. Die Eingabe wird nie ohne Ende gesperrt.
signal buchen
signal frei
signal fertig
const Figur := preload("res://scripts/life/polizei_figur.gd")
const Haende := preload("res://scripts/life/polizei_haende.gd")
const Regie := preload("res://scripts/szene/regie.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Beamter := preload("res://scripts/life/police_beamter.gd")
const GRENZE := 38.0; const HALTEN := .6
class Spaet extends Node:          ## nach allen Figuren: Papiere in die Haende legen
	var was := Callable()
	func _init(c: Callable) -> void: was = c; process_priority = 80
	func _process(_dt: float) -> void: was.call()
var pol: Node3D; var w: Node3D; var o: Node3D; var f: Node3D; var b: Node3D; var grund := {}; var erg := {}
var fig: Array = []; var ich: RefCounted; var schritte: Array = []; var i := -1; var t := 0.0; var gesamt := 0.0; var neu := false; var fenster := false; var zuschauer := false
var _eil := false; var _fd := -1.0; var _gebucht := false; var _frei := false; var _vorbei := false; var _weg_ := false; var _kam := false; var _dinge := {}; var _sd := -1.0; var _haelt := false; var _schwarz: ColorRect; var _gz := NAN; var _nacht := false; var _g1 := Vector3.ZERO; var _p1 := Vector3.ZERO; var rennt := false; var vorgerueckt := false          ## im Schnitt naeher gesetzt

func starte(p: Node3D, wagen: Node3D, g: Dictionary) -> bool:
	pol = p; w = wagen; grund = g; o = p._optik(wagen); f = Game.fuss if is_instance_valid(Game.get("fuss")) else null; b = Game.player
	if o == null or f == null or b == null or not is_same(f.get("b"), b) or b.get("rider") == null or f.get("r") == null or f.r.get("skel") == null: return false
	o._figuren(); if o.beamte.size() < 2 or o.beamte[0].skel == null: return false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; process_mode = Node.PROCESS_MODE_PAUSABLE; process_priority = -10; o.add_child(self); add_child(Spaet.new(_dinge_takt)); _nacht = bool(p._nacht)
	if is_instance_valid(o.szene): fig = o.szene.fig; o.szene.gib_ab(self)
	else:
		for n in 2:
			var x: Node3D = Figur.new(); add_child(x); x.neu(o.beamte[n]); fig.append(x)
			if not bool(o.beamte[n].get("_sitzt")): x.hier()
	o.szene = self; o._z = "szene"; o._fz = "szene"; ich = Haende.new(f.gang); _sd = _seite(); _bereite(); _weiter(); return true
func _bereite() -> void: pass
## Eine neue Szene uebernimmt die Beamten dieser hier (er bleibt nach dem Weglaufen gleich wieder stehen)
func gib_ab(an: Node3D) -> void:
	for x: Node3D in fig: x.reparent(an); x.pfad.clear(); x.ziel = Vector3.INF
	if not _frei: abbruch(false)
	_vorbei = true; fig = []; queue_free()          # fig neu, nicht geleert: die neue Szene hat dasselbe Feld

# ================================================================ Orte. Rahmen des Mopeds: vor (h), rechts (r)
func _v3(q: Vector2) -> Vector3: return Vector3(q.x, w.netz._y(q.x, q.y), q.y)
static func _v2(p: Vector3) -> Vector2: return Vector2(p.x, p.z)
static func gier_zu(von: Vector3, nach: Vector3) -> float: return atan2(-(nach.x - von.x), -(nach.z - von.z))
func _h() -> Vector2: var z := -b.global_transform.basis.z; var q := Vector2(z.x, z.z); return q.normalized() if q.length() > .1 else Vector2(0, -1)
func _r() -> Vector2: var h := _h(); return Vector2(-h.y, h.x)
## Ort neben dem Moped: vor m nach vorn, seit m nach rechts
func am(vor: float, seit: float) -> Vector3: var p := b.global_position; var q := _v2(p) + _h() * vor + _r() * seit; return Vector3(q.x, _boden(Vector3(q.x, p.y, q.y)), q.y)
func _boden(p: Vector3) -> float: return fig[1].boden(p) if fig.size() > 1 and fig[1].is_inside_tree() else p.y
func im_wagen(rechts: float, hinten: float) -> Vector3: return _v3(o._welt2(Vector2(rechts, hinten)))
func ort_ich() -> Vector3: return f.global_position if f.aktiv else b.global_position
func zu_fuss() -> bool: return f.aktiv and f.zustand == f.Z.LAUFEN
func moped_nah() -> bool: return _v2(ort_ich()).distance_to(_v2(b.global_position)) < 6.0 and not f.moped_liegt
## Auf welcher Seite steigt er ab? Dort steht auch der Beamte
func _seite() -> float:
	if f.aktiv: var l: Vector3 = b.global_transform.affine_inverse() * f.global_position; return 1.0 if l.x > .1 and l.length() < 3.0 else -1.0
	if f.auto: return -1.0
	var p: Vector3 = f._platz_neben(b.global_transform); return 1.0 if p != Vector3.INF and p.x > .1 else -1.0
var _pk := PhysicsShapeQueryParameters3D.new(); var _ps := PhysicsRayQueryParameters3D.new()
func _ausser() -> Array[RID]:
	var a: Array[RID] = [w.get_rid(), o._koll.get_rid(), o._koll2.get_rid()]; if b is CollisionObject3D: a.append(b.get_rid())
	if f is CollisionObject3D: a.append(f.get_rid())
	return a
func frei_ort(p: Vector3) -> bool:
	if _pk.shape == null: var k := CapsuleShape3D.new(); k.radius = .24; k.height = 1.5; _pk.shape = k; _pk.collision_mask = 2 | 8 | 16
	_pk.exclude = _ausser(); _pk.transform = Transform3D(Basis(), p + Vector3.UP * 1.05); if absf(p.y - b.global_position.y) > 1.1 and _v2(p).distance_to(_v2(b.global_position)) < 4.0: return false
	return get_world_3d().direct_space_state.intersect_shape(_pk, 1).is_empty()
func frei_linie(a: Vector3, c: Vector3, maske := 2 | 8 | 16) -> bool:
	_ps.from = a; _ps.to = c; _ps.collision_mask = maske; _ps.exclude = _ausser(); return get_world_3d().direct_space_state.intersect_ray(_ps).is_empty()
## Hindernisse am Boden: Wagen, Moped, Spieler: [Mitte, vor, halbe Breite, halbe Laenge]
func _klotz() -> Array:
	var a := [[w.mitte(), w.h, .95, 2.32], [_v2(b.global_position), _h(), .34 if not f.auto else .72, .95 if not f.auto else 1.25]]; if zu_fuss(): a.append([_v2(f.global_position), Vector2(0, -1), .24, .24])
	return a
static func _im_weg(a: Vector2, c: Vector2, k: Array, rand: float) -> bool:
	var h: Vector2 = k[1]; var r := Vector2(-h.y, h.x); var p := a - (k[0] as Vector2); var d := c - a; var t0 := 0.0; var t1 := 1.0
	for ax: Array in [[r, float(k[2]) + rand], [h, float(k[3]) + rand]]:
		var x := p.dot(ax[0]); var v := d.dot(ax[0]); if absf(v) < 1e-6:
			if absf(x) >= float(ax[1]): return false
			continue
		var u := (-float(ax[1]) - x) / v; var u2 := (float(ax[1]) - x) / v; t0 = maxf(t0, minf(u, u2)); t1 = minf(t1, maxf(u, u2))
	return t1 > t0 + 1e-4
## Weg zu Fuss um Wagen, Moped und Spieler herum: Ecken der Hindernisse als Zwischenpunkte
func weg(von: Vector3, nach: Vector3) -> Array[Vector3]:
	var kl := _klotz(); var n: Array[Vector2] = [_v2(von), _v2(nach)]; var g: Array[Vector3] = [nach]
	var gut := func(a: Vector2, c: Vector2) -> bool:
		for k: Array in kl:
			if _im_weg(a, c, k, .30) and not (_im_weg(a, a + Vector2(.001, 0), k, .30) and (c - a).dot(a - (k[0] as Vector2)) > 0.0) and not (_im_weg(c, c + Vector2(.001, 0), k, .30) and (a - c).dot(c - (k[0] as Vector2)) > 0.0): return false
		var y := _v3(a).y + .95; return frei_linie(Vector3(a.x, y, a.y), Vector3(c.x, _v3(c).y + .95, c.y), 2)
	if gut.call(n[0], n[1]): return g
	for k: Array in kl:
		var h: Vector2 = k[1]; var r := Vector2(-h.y, h.x)
		for e: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]: n.append((k[0] as Vector2) + r * e.x * (float(k[2]) + .46) + h * e.y * (float(k[3]) + .46))
	var ko := PackedFloat32Array(); ko.resize(n.size()); ko.fill(INF); var vor := PackedInt32Array(); vor.resize(n.size()); vor.fill(-1); var zu := {}; ko[0] = 0.0
	for runde in n.size():
		var a := -1; for q in n.size(): if not zu.has(q) and ko[q] < INF and (a < 0 or ko[q] < ko[a]): a = q
		if a < 0 or a == 1: break
		zu[a] = true; for q in n.size(): if not zu.has(q) and ko[a] + n[a].distance_to(n[q]) < ko[q] and gut.call(n[a], n[q]): ko[q] = ko[a] + n[a].distance_to(n[q]); vor[q] = a
	if vor[1] < 0: return g
	g.clear(); var q2 := 1; while q2 > 0: g.push_front(_v3(n[q2]) if q2 != 1 else nach); q2 = vor[q2]
	return g
func geh(n: int, z: Vector3, m_s := 1.6, am_ende := NAN) -> void: var x: Node3D = fig[n]; x.lauf(weg(x.global_position if x.zustand != "raus" else x.global_position, z), m_s, am_ende)
## Sehr weiter Weg: Waehrend die Kamera den Spieler von vorn zeigt, ist der Beamte schon fast da. Ohne Kamera laeuft er den ganzen Weg
func vorruecken(n: int, m: float) -> void:
	var x: Node3D = fig[n]; if not _kam or x.rest() < m + 2.0: return
	var l: Array[Vector3] = [x.global_position, x.ziel if x.ziel != Vector3.INF else x.global_position]; l.append_array(x.pfad); var s := m; var k := l.size() - 1; var e: float = x.ende; var v: float = x.tempo
	while k > 0 and l[k].distance_to(l[k - 1]) < s: s -= l[k].distance_to(l[k - 1]); k -= 1
	if k == 0: return
	var p := l[k].move_toward(l[k - 1], s); if not frei_ort(p): return
	vorgerueckt = true; x.setze(p, gier_zu(p, l[k])); x.g._geht = true; x._v = v; x.lauf(l.slice(k), v, e)

# ================================================================ Schritte und Taste
func _weiter() -> void:
	i += 1; t = 0.0; neu = true; _eil = false
	if i >= schritte.size(): _schluss()
func schritt() -> String: return str(schritte[i].get("n", "")) if i >= 0 and i < schritte.size() else ""
func _process(dt: float) -> void:
	if _vorbei or not is_instance_valid(w) or not is_instance_valid(f): return
	dt = minf(dt, .05); t += dt; gesamt += dt; b = f.b if is_instance_valid(f.b) else b; _taste(dt)
	if _haelt and b.get("input_enabled") == true: b.set_input_enabled(false)          # Karte oder Handy zugemacht: ui.gd gibt dabei das Gas frei
	if not is_nan(_gz) and zu_fuss() and _haelt and f.fern.is_empty(): f.gier = lerp_angle(f.gier, _gz, 1.0 - exp(-dt * 5.0)) if absf(wrapf(_gz - f.gier, -PI, PI)) < .6 else rotate_toward(f.gier, _gz, dt * 3.0)
	if i < schritte.size():
		var s: Dictionary = schritte[i]; var aus: bool = s.f.call(dt); neu = false
		if _vorbei: return
		if aus or t > float(s.max) or _eil and t > .1 and not s.get("fest", false): _weiter()
	for n in 2:
		var x: Node3D = fig[n]; x.takt(dt); var k: AnimatableBody3D = [o._koll2, o._koll][n]; k.collision_layer = 8 if x.zustand == "frei" else 0; k.global_transform = Transform3D(Basis(), x.global_position); k.set_meta("velocity", Basis(Vector3.UP, x.gier) * Vector3.FORWARD * minf(x._v, 1.0))          # hoechstens 1 m/s: ab 1,2 wirft er das abgestellte Moped um
	if ich: ich.g = f.gang; ich.takt(dt)
	if gesamt > GRENZE and not _frei: ergebnis()
func _taste(dt: float) -> void:
	if zuschauer or _frei or not InputMap.has_action(&"interagieren"): return
	if Input.is_action_pressed(&"interagieren"):
		if _fd < 0.0 and gesamt < .4: return          # noch vom Fahren gedrueckt
		_fd = maxf(_fd, 0.0) + dt
		if fenster:
			if _fd <= dt * 1.5: _ab_im_fenster()
		elif _fd >= HALTEN and _fd < 90.0: _fd = 99.0; ergebnis()
	elif _fd >= 0.0: if _fd < HALTEN and not fenster and t > .25: _eil = true
	if not Input.is_action_pressed(&"interagieren"): _fd = -1.0
## Solange er noch abhauen darf, heisst F wie immer Absteigen
func _ab_im_fenster() -> void:
	if f.zustand == f.Z.FAHREN: pol.zuf.steig_ab(b)
	elif f.zustand == f.Z.STEIGT_AB: f.kontrolle = ""; f.sperre = "Weiter"; pol.zuf._ort0 = pol._ort(f)
const TASTE := "Weiter"; const TASTE_LANG := "Weiter (halten: überspringen)"
## Ab jetzt bleibt er da: Tasten aus, Fuesse still
func halte() -> void:
	fenster = false; if zuschauer or _frei: return
	_haelt = true; if b.has_method("set_input_enabled"): b.set_input_enabled(false)
	if not (f.halt as Array).has(self): f.halt.append(self)
	f.sperre = TASTE; f.kontrolle = TASTE
func gib_frei() -> void:
	if _frei: return
	_frei = true; _haelt = false; fenster = false; _gz = NAN; f.fern = {}; (f.halt as Array).erase(self); f.sperre = ""; f.kontrolle = ""; if ich: ich.alle_weg(.4)
	frei.emit()
func buche() -> void: if not _gebucht: _gebucht = true; buchen.emit()
## F halten oder zu lange: gleich zum Schluss. Gebucht wird trotzdem genau einmal
func ergebnis() -> void:
	if _frei: return
	buche(); lege_ab(); if erg.get("sauber", false) == false: Sfx.go("mcd_papier", ort_ich() + Vector3.UP, -6.0)
	kamera_aus(.5); _hell(); gib_frei(); i = schritte.size() - 1; for n in schritte.size(): if schritte[n].get("n", "") == "heim": i = n
	t = 0.0; neu = true
## Er haut ab, die Polizei geht aus, das Menue kommt: Beamte zurueck in den Wagen, alles frei, nichts wird gebucht
func abbruch(eilig := true) -> void:
	if _weg_: return
	_weg_ = true; rennt = eilig; lege_ab(); kamera_aus(.3); _hell(); _frei = true; _haelt = false; fenster = false; _gz = NAN
	if is_instance_valid(f): f.fern = {}; (f.halt as Array).erase(self); if ich: ich.alle_weg(.3)
	schritte = [{n = "heim", f = s_heim, max = 25.0}]; i = 0; t = 0.0; neu = true
func laeuft_noch() -> bool: return not _frei
## Sofort Schluss (Wagen wird umgesetzt): Beamte sitzen
func raeume() -> void:
	if laeuft_noch(): abbruch(false)
	_schluss()
func _schluss() -> void:
	if _vorbei: return
	_vorbei = true; lege_ab(); kamera_aus(.3)
	if not _frei and not _weg_: buche(); gib_frei()
	if is_instance_valid(o):
		for n in 2: if not fig[n].im_auto(): var ro: String = ["lenken", "beifahrer"][n]; fig[n].sofort_rein(ro, _platz(ro))
		o._koll.collision_layer = 0; o._koll2.collision_layer = 0; o._tuer_z = 0.0
		w.set_meta("posten", 0)          # Kontrollstelle: sonst staenden sie gleich wieder draussen
		if o.szene == self: o.szene = null; o._z = "drin"; o._fz = "drin"; o._zt = 0.0
	if ich: ich._leeren()
	fertig.emit(); queue_free()
func _exit_tree() -> void:
	if _haelt and is_instance_valid(f): (f.halt as Array).erase(self); f.fern = {}; f.sperre = ""; f.kontrolle = ""; if is_instance_valid(b) and b.has_method("set_input_enabled"): b.set_input_enabled(true)
func _platz(ro: String) -> Transform3D: return Transform3D(Basis(), o.auto.punkte.get("sitz_" + ro, o.SITZ[ro]))

# ================================================================ Gemeinsame Schritte
var _raus := [false, false]
## Beifahrer zuerst, 1,2 s spaeter der Fahrer. z1, z2 = wohin sie gehen, g1, g2 = Blick am Ende
func steigt_aus(z1: Vector3, g1: float, z2: Vector3, g2: float, m_s: float) -> void:
	if not _raus[1] and t > .55:
		_raus[1] = true; if fig[1].im_auto(): fig[1].raus(im_wagen(o.TUER.x, o.TUER.y), _gr(Vector2(1, -.5)))
		geh(1, z1, m_s, g1)
	if not _raus[0] and t > 1.35:
		_raus[0] = true; if fig[0].im_auto(): o._klapp(.4); fig[0].raus(im_wagen(-o.TUER.x, o.TUER.y), _gr(Vector2(-1, -.5)))
		geh(0, z2, m_s * .92, g2)
	if t > 1.9 and o._tuer_z > 0.0: o._tuer_z = 0.0; o._klapp(1.0)
func _gr(l: Vector2) -> float: var q: Vector2 = o._w2(l); return atan2(-q.x, -q.y)
func tuer_auf() -> void: if fig[1].im_auto(): o._tuer_z = 1.0; o._klapp(0.0)
## Zurueck zum Wagen, einsteigen, Tuer zu
func s_heim(_dt: float) -> bool:
	if neu:
		_raus = [false, false]; o._tuer_z = minf(o._tuer_z, 1.0)
		for n in 2:
			var x: Node3D = fig[n]; if x.im_auto(): continue
			x.schau_weg(); x.leuchte(Vector3.INF); x.h.alle_weg(.4); x.g.aufrecht = true; x.g.knie = 0.0; x.g.beuge = 0.0; x.g.hocke = 0.0; x.allein(); geh(n, im_wagen(o.TUER.x if n == 1 else -o.TUER.x, o.TUER.y), 2.8 if rennt else 1.75, _gr(Vector2(1.0 if n == 1 else -1.0, -.4)))
	var alle := true
	for n in 2:
		var x: Node3D = fig[n]; if x.im_auto(): continue
		alle = false; if n == 1 and x.rest() < 1.7 and o._tuer_z < 1.0 and not _raus[1]: o._tuer_z = 1.0; o._klapp(0.0)
		if x.da() and x.zustand == "frei" and (n == 0 or o._tuer > .8) and absf(wrapf(x.gier - _gr(Vector2(1.0 if n == 1 else -1.0, -.4)), -PI, PI)) < .5: _raus[n] = true; x.rein(["lenken", "beifahrer"][n], _platz(["lenken", "beifahrer"][n])); if n == 0: o._klapp(.5)
	if fig[1].im_auto() and o._tuer_z > 0.0: o._tuer_z = 0.0; o._klapp(1.0)
	return alle and o._tuer < .05
## Er steigt vom Moped. true, sobald er steht (oder schon stand)
func steigt_ab() -> bool:
	if zu_fuss(): return true
	if f.zustand == f.Z.FAHREN and t > .1:
		if hinten_wer(): get_tree().get_first_node_in_group("sozius").runter()          # erst steigt der hinten ab
		elif f.geht_ab() == "": f.absteigen()
	return false
func hinten_wer() -> bool: var so := get_tree().get_first_node_in_group("sozius"); return so != null and so.has_method("hinter_mir") and so.hinter_mir() != 0
## Er schaut dorthin
func dreh_ich(p: Vector3) -> void: _gz = gier_zu(ort_ich(), p)

# ================================================================ Papiere, Zettel, Schluessel
func _ding(n: String) -> Dictionary:
	if _dinge.has(n): return _dinge[n]
	var m := MeshInstance3D.new(); var q := BoxMesh.new(); var ma := StandardMaterial3D.new(); ma.roughness = .85; m.mesh = q; m.top_level = true; m.visible = false; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	match n:
		"papiere": q.size = Vector3(.108, .0035, .076); ma.albedo_color = Color(.60, .67, .58)
		"zettel": q.size = Vector3(.125, .0012, .080); ma.albedo_color = Color(.90, .86, .62)
		"schluessel": q.size = Vector3(.052, .004, .018); ma.albedo_color = Color(.62, .62, .60); ma.metallic = .9; ma.roughness = .35
	m.material_override = ma; add_child(m); _dinge[n] = {k = m, wer = -2, s = "r"}; return _dinge[n]
## wer: 0 | 1 = Beamter, -1 = Spieler, -2 = niemand
func hat(n: String, wer: int, s := "r") -> void: var d := _ding(n); d.wer = wer; d.s = s; if wer == -2: d.k.visible = false
func lege_ab() -> void: for n: String in _dinge: hat(n, -2)
func _dinge_takt() -> void:
	for n: String in _dinge:
		var d: Dictionary = _dinge[n]; if int(d.wer) == -2: continue
		var g: RefCounted = f.gang if int(d.wer) == -1 else fig[int(d.wer)].g; if g == null or g.r == null: d.k.visible = false; continue
		var x: Transform3D = g.hand_welt(d.s); var fl := x.basis.z * (-1.0 if d.s == "l" else 1.0); var vor := .070 if n != "zettel" else .078; d.k.visible = true
		d.k.global_transform = Transform3D(Basis(x.basis.x, fl, x.basis.x.cross(fl)), x.origin + x.basis.x * vor - fl * (.012 if n != "zettel" else .006))
const JACKE := [Vector3(.055, 1.255, -.175), Vector3(-.88, .12, -.10), Vector3(0, 0, 1)]
## Hand des Spielers an die Innentasche
func jacke(sek := .5) -> void: ich.zu("r", Haende.griff("r", JACKE[0], JACKE[1], JACKE[2]), sek, "zwicken", Vector3(.9, -.7, .1))
## Treffpunkt der Haende zwischen Beamtem n und dem Spieler (Welt)
func mitte(n: int) -> Vector3: var p := fig[n].global_position as Vector3; var q := ort_ich(); return (p + q) * .5 + Vector3.UP * 1.13
## Beide reichen sich etwas. Der Gebende haelt es vorn, der andere fasst das andere Ende
func reiche(n: int, wer: int, sek := .6) -> void:
	var q := ort_ich(); var p: Vector3 = fig[n].global_position; var d := Vector3(q.x - p.x, 0, q.z - p.z).normalized() * (1.0 if wer == n else -1.0); var h: RefCounted = fig[n].h if wer == n else ich; var m := mitte(n) - d * .085
	h.zu("r", func() -> Transform3D: return Haende.griff("r", m, d + Vector3(0, .12, 0), Vector3.UP.cross(d) * .8 + Vector3.UP * .5), sek, "zwicken", Vector3(.5, -.9, .3))

# ================================================================ Kamera (szene/regie.gd, Vorrang 80)
func kamera_an() -> void:
	if zuschauer or _kam: return
	_kam = Regie.hole().kamera_an(self, {balken = true, sperre = false, vorrang = 80, f_kurz = true})
func kamera_aus(sek := .5) -> void:
	if not _kam: return
	_kam = false; var e: Node = get_tree().get_first_node_in_group("regie") if is_inside_tree() else null; if e: e.kamera_aus(self, sek)
## Nimmt den ersten Ort, von dem man das Ziel wirklich sieht. orte: [[von, nach], ...] in der Welt
func bild(orte: Array, auf: Variant, sek: float, mm: float, schnitt := true, hand := .5) -> void:
	if not _kam: return
	var z: Vector3 = Regie._punkt(auf); var nimm: Array = orte[0]; var best := -1.0
	for q: Array in orte:
		var wert := 0.0
		for p: Vector3 in q: var y := _boden(p); p.y = maxf(p.y, y + .28); wert += _sicht_auf(z, p)
		wert /= q.size(); if wert > best + .05: best = wert; nimm = q
		if wert > .98: break
	var von: Vector3 = nimm[0]; var nach: Vector3 = nimm[nimm.size() - 1]; von.y = maxf(von.y, _boden(von) + .28); nach.y = maxf(nach.y, _boden(nach) + .28)
	var e := {nach = nach, auf = auf, sek = sek, mm = mm, hand = hand}; if schnitt: e.von = von
	Regie.hole().einstellung(e)
## 1 = freie Sicht, sonst der Anteil bis zum Hindernis (auch Autos, Waende, Beamte)
func _sicht_auf(z: Vector3, p: Vector3) -> float:
	_ps.from = z; _ps.to = p; _ps.collision_mask = 1 | 2 | 8 | 16; var a := _ausser(); a.erase(w.get_rid()); _ps.exclude = a; var hit := get_world_3d().direct_space_state.intersect_ray(_ps); if hit.size(): return (hit.position as Vector3).distance_to(z) / maxf(z.distance_to(p), .01)
	for x: Node3D in fig: if x.zustand == "frei" and Vector2(p.x - x.global_position.x, p.z - x.global_position.z).length() < .45: return .3
	return 1.0
func kopf_ich() -> Vector3: return f.kopf() if f.aktiv else (b.rider.global_transform * (b.rider.P[b.rider.bi.head] as Vector3))
func kopf(n: int) -> Dictionary: return {an = fig[n].r, knochen = "head"}
func brust(n: int) -> Dictionary: return {an = fig[n].r, knochen = "spine_02"}
## Schwarzblende fuer den Schnitt bei der Festnahme
func _dunkel(k: float) -> void:
	if zuschauer: return
	if _schwarz == null: var l := CanvasLayer.new(); l.layer = 45; add_child(l); _schwarz = ColorRect.new(); _schwarz.color = Color.BLACK; _schwarz.mouse_filter = Control.MOUSE_FILTER_IGNORE; _schwarz.set_anchors_preset(Control.PRESET_FULL_RECT); l.add_child(_schwarz)
	_schwarz.modulate.a = clampf(k, 0.0, 1.0); _schwarz.visible = k > .001
func _hell() -> void: if _schwarz: _schwarz.visible = false
func sag(text: String, sek := 3.0, n := 1) -> void:
	if not zuschauer: Events.say.emit("Streife", text, sek)
	if fig.size() > n: fig[n].rede(sek * .7)
