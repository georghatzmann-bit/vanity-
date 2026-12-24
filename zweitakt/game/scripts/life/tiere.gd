extends Node3D
## TIERE: Katzen an den Haeusern, Tauben in der Altstadt, Kraehen auf den Wiesen, ein Bussard ueber den Feldern.
## Kommt das Moped naeher, fliegen die Voegel auf und die Katze rennt weg. Niemand wird angefahren.
const Leute := preload("res://scripts/life/leute.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const R := 150.0
const TAUBEN := [Vector2(-56, 860), Vector2(-20, 905), Vector2(-85, 925), Vector2(15, 1080), Vector2(470, -1190), Vector2(505, -1235)]
class Tier extends RefCounted:
	var f: Leute.Figur; var art := 0; var p := Vector3.ZERO; var v := Vector3.ZERO; var gier := 0.0; var gier_z := 0.0; var t := 0.0; var st := 0; var ziel := Vector3.ZERO; var trupp: Trupp = null; var tempo := 0.0; var boden_t := 0.0
class Trupp extends RefCounted:
	var ort := Vector2.ZERO; var art := "taube"; var l: Array[Tier] = []; var auf := false; var t := 0.0
var leben: Node = null
var trupps: Array[Trupp] = []
var katzen: Array[Tier] = []
var bussard: Tier = null
var _pool := {}; var _rng := RandomNumberGenerator.new(); var _t := 0.0; var _stunde := 15.0; var _regen := false; var _laut := 0.0

func setup(l: Node) -> void:
	leben = l; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.randomize()
	if not Leute.hat("taube") or not l.bilder: set_process(false)
	elif is_inside_tree(): for n: String in Leute.tiere(): Leute.person(n); await get_tree().process_frame          # beim Laden, nicht erst beim ersten Auftritt
func zeit(h: float, _n: bool) -> void: _stunde = h
func wetter(k: String) -> void: _regen = k in ["regen", "gewitter"]
func _hoehe(p: Vector2) -> float: return leben.netz.boden.ground_y(p.x, p.y) if leben.netz.boden else 0.0

func _holen(n: String) -> Tier:
	var l: Array = _pool.get(n, []); var t := Tier.new()
	if l.is_empty(): t.f = Leute.bringe(n, self, 11.0 if n != "bussard" else 60.0, 130.0 if n != "bussard" else 600.0)
	else: t.f = l.pop_back(); t.f.visible = true
	return t
func _weg(t: Tier) -> void:
	t.f.visible = false
	if not _pool.has(t.f.art): _pool[t.f.art] = []
	_pool[t.f.art].append(t.f)

func _process(dt: float) -> void:
	if leben == null or leben.verkehr == null: return
	var kam: Vector3 = leben.verkehr.kamera; _t -= dt; _laut -= dt
	if _t <= 0.0: _t = 1.2; _nachschub(kam)
	var sp: Dictionary = leben.verkehr.spieler; var q: Vector2 = sp.get("p", Vector2(1e6, 0)); var tempo: float = sp.get("tempo", 0.0)
	for i in range(trupps.size() - 1, -1, -1): _trupp(trupps[i], dt, kam, q, tempo)
	for i in range(katzen.size() - 1, -1, -1): _katze(katzen[i], dt, kam, q, tempo)
	if bussard: _bussard(dt, kam)

func _nachschub(kam: Vector3) -> void:
	var k := Vector2(kam.x, kam.z); var hell := _stunde > 6.0 and _stunde < 20.5
	if hell and not _regen and trupps.size() < 3:
		var wahl: Array = TAUBEN.filter(func(o: Vector2) -> bool: return o.distance_to(k) < R - 20.0 and o.distance_to(k) > 14.0 and not trupps.any(func(x: Trupp) -> bool: return x.ort.distance_to(o) < 40.0))
		if not wahl.is_empty(): _trupp_neu("taube", (wahl.pick_random() as Vector2) + Vector2(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6)), _rng.randi_range(5, 9))
		elif not trupps.any(func(x: Trupp) -> bool: return x.art == "kraehe"):
			var o := k + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(55, 120)
			if _wiese(o): _trupp_neu("kraehe", o, _rng.randi_range(3, 6))
	if katzen.size() < 3 and not _regen:
		var w: Array = leben.netz.wege; var i := _rng.randi() % maxi(w.size(), 1)
		for _v in 40:
			i = _rng.randi() % w.size(); var g: Vector2 = leben.netz.gang[int(w[i][0]) + int(w[i][1]) / 2]; var d := g.distance_to(k)
			if d > 95.0 or d < 24.0 or g.y < -900.0: continue
			var h := g + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(1.2, 4.0)
			if not _frei(h) or not leben.netz.naechste_spur(h, Vector2.ZERO, 3.2).is_empty(): continue
			var t := _holen(["katze_grau", "katze_rot", "katze_schwarz"].pick_random()); t.p = Vector3(h.x, _hoehe(h), h.y); t.gier = _rng.randf() * TAU; t.gier_z = t.gier; t.st = 0; t.t = _rng.randf_range(4, 25); t.f.clip("sitzen", .01); katzen.append(t); break
	if hell and bussard == null and _wiese(k + Vector2(90, 60)): bussard = _holen("bussard"); bussard.ziel = kam + Vector3(_rng.randf_range(-90, 90), 0, _rng.randf_range(-90, 90)); bussard.t = _rng.randf() * TAU; bussard.f.clip("gleiten", .01)
func _wiese(o: Vector2) -> bool:
	if leben.netz.boden == null: return false
	return str(leben.netz.boden.surface(o.x, o.y)) in ["grass", "wiese", "gras", "field", "acker", "dirt"] and leben.netz.naechste_spur(o, Vector2.ZERO, 9.0).is_empty()
func _frei(o: Vector2) -> bool:                  ## kein Haus an dieser Stelle
	if not is_inside_tree(): return true
	var p := PhysicsPointQueryParameters3D.new(); p.position = Vector3(o.x, _hoehe(o) + .5, o.y); p.collision_mask = 2; return get_world_3d().direct_space_state.intersect_point(p, 1).is_empty()

func _trupp_neu(art: String, o: Vector2, n: int) -> void:
	var g := Trupp.new(); g.ort = o; g.art = art; var weit := 2.6 if art == "taube" else 7.0
	for i in n:
		var h := o + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * weit
		if not _frei(h): continue
		var t := _holen(art); t.p = Vector3(h.x, _hoehe(h), h.y); t.gier = _rng.randf() * TAU; t.gier_z = t.gier; t.t = _rng.randf_range(.5, 5); t.trupp = g; t.f.clip("picken", .01); t.f.stoff(Color.WHITE * _rng.randf_range(.8, 1.12)); g.l.append(t)
	if not g.l.is_empty(): trupps.append(g)

func _trupp(g: Trupp, dt: float, kam: Vector3, q: Vector2, tempo: float) -> void:
	if g.ort.distance_to(Vector2(kam.x, kam.z)) > R + 30.0 or g.l.is_empty():
		for t in g.l: _weg(t); t.trupp = null                    # sonst halten sich Trupp und Tiere gegenseitig fest und bleiben fuer immer im Speicher
		trupps.erase(g); return
	if not g.auf:
		var weit := (7.0 + tempo * .9) if tempo > 1.0 else 2.2; var schreck := g.ort.distance_to(q) < weit
		if not schreck: for w in leben.verkehr.wagen: if w.v > 2.0 and Vector2(w.p.x, w.p.z).distance_squared_to(g.ort) < 30.0: schreck = true; break
		if schreck:                                                                             # alle fliegen auf, weg vom Moped
			g.auf = true; g.t = 0.0; Sfx.go("taube" if g.art == "taube" else "kraehe_%d" % _rng.randi_range(1, 2), Vector3(g.ort.x, kam.y, g.ort.y)); var weg := (g.ort - q).normalized() if q.x < 1e5 else Vector2.RIGHT; var neu := g.ort + weg.rotated(_rng.randf_range(-.9, .9)) * _rng.randf_range(45, 80)
			for _v in 6:
				if _frei(neu) and leben.netz.naechste_spur(neu, Vector2.ZERO, 4.0).is_empty(): break
				neu = g.ort + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(35, 80)
			for t in g.l: var z := neu + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.3, 3.0); t.ziel = Vector3(z.x, _hoehe(z), z.y); t.st = 1; t.t = -_rng.randf() * .35; t.v = Vector3(weg.x * 2.0, _rng.randf_range(2.6, 4.2), weg.y * 2.0) + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
			g.ort = neu
	else: g.t += dt
	var unten := true
	for t in g.l:
		if t.st == 1:                                                                            # im Flug
			unten = false; t.t += dt
			if t.t < 0.0: continue
			if t.f.c != "fliegen": t.f.clip("fliegen", .08)
			var e := t.ziel - t.p; var fl := Vector2(e.x, e.z); var a := fl.length(); var hoch := clampf(a * .30, 0.0, 9.0); var wy := (t.ziel.y + hoch - t.p.y) * 1.2; var ws := minf(11.0, 1.6 + a * .9); var wunsch := Vector3(fl.x / maxf(a, .01) * ws, clampf(wy, -3.2, 5.0), fl.y / maxf(a, .01) * ws); t.v = t.v.lerp(wunsch, minf(1.0, dt * 1.9)); t.p += t.v * dt; t.p.y = maxf(t.p.y, t.ziel.y); t.gier_z = atan2(-t.v.x, -t.v.z); t.gier = lerp_angle(t.gier, t.gier_z, minf(1.0, dt * 6.0))
			t.f.transform = Transform3D(Basis(Vector3.UP, t.gier) * Basis(Vector3.RIGHT, clampf(t.v.y * .10, -.4, .6)) * Basis(Vector3.BACK, clampf(angle_difference(t.gier, t.gier_z) * .8, -.7, .7)), t.p); t.f.weiter(dt, 0.0, 3.4 if t.v.y > 0.0 else 2.6)
			if a < .35 and t.p.y - t.ziel.y < .12: t.st = 0; t.p = t.ziel; t.t = _rng.randf_range(1, 4); t.f.clip("picken", .15)
		else:
			t.t -= dt
			if t.t <= 0.0:
				if t.f.c == "picken": t.f.clip("gehen", .12); t.t = _rng.randf_range(.8, 2.4); var z := g.ort - Vector2(t.p.x, t.p.z); t.gier_z = atan2(-z.x, -z.y) + _rng.randf_range(-1.6, 1.6)
				else: t.f.clip("picken", .15); t.t = _rng.randf_range(2, 7)
			t.gier = lerp_angle(t.gier, t.gier_z, minf(1.0, dt * 5.0))
			if t.f.c == "gehen": t.p += Vector3(-sin(t.gier), 0, -cos(t.gier)) * .32 * dt; t.boden_t -= dt
			if t.f.c == "gehen" and t.boden_t <= 0.0: t.boden_t = .2; t.p.y = _hoehe(Vector2(t.p.x, t.p.z))
			t.f.transform = Transform3D(Basis(Vector3.UP, t.gier), t.p); t.f.weiter(dt, .32 if t.f.c == "gehen" else 0.0)
	if g.auf and unten: g.auf = false

func _katze(t: Tier, dt: float, kam: Vector3, q: Vector2, tempo: float) -> void:
	var p := Vector2(t.p.x, t.p.z); var d := p.distance_to(Vector2(kam.x, kam.z))
	if d > 120.0 or t.st == 3 and d > 45.0: _weg(t); katzen.erase(t); return
	t.t -= dt; var weit := 5.0 + tempo * .75
	if t.st != 2 and p.distance_to(q) < weit and tempo > 1.2:                                    # weg da!
		t.st = 2; t.t = _rng.randf_range(1.8, 2.8); var a := (p - q).normalized(); var best := a
		for w: float in [0.0, .7, -.7, 1.3, -1.3]:
			var r := a.rotated(w); if _frei(p + r * 2.0) and _frei(p + r * 5.0) and leben.netz.naechste_spur(p + r * 6.0, Vector2.ZERO, 2.5).is_empty(): best = r; break
		t.gier_z = atan2(-best.x, -best.y); t.f.clip("rennen", .1)
	match t.st:
		0:
			t.tempo = 0.0
			if t.t <= 0.0: t.st = 1; t.t = _rng.randf_range(3, 8); t.gier_z = t.gier + _rng.randf_range(-1.4, 1.4); t.f.clip("gehen", .4)
		1:
			t.tempo = move_toward(t.tempo, .62, dt)
			if t.t <= 0.0: t.st = 0; t.t = _rng.randf_range(8, 30); t.f.clip("sitzen", .5)
		2:
			t.tempo = move_toward(t.tempo, 6.2, dt * 16.0)
			if t.t <= 0.0: t.st = 1; t.t = 1.5; t.f.clip("gehen", .3)
	t.gier = lerp_angle(t.gier, t.gier_z, minf(1.0, dt * (9.0 if t.st == 2 else 2.0)))
	if t.tempo > 0.0:
		var r := Vector2(-sin(t.gier), -cos(t.gier)); t.boden_t -= dt
		if t.boden_t <= 0.0:
			t.boden_t = .1
			if not _frei(p + r * .6): t.gier_z += 1.5; r = Vector2.ZERO
			elif t.st == 1 and not leben.netz.naechste_spur(p + r * 1.5, Vector2.ZERO, 2.4).is_empty(): t.gier_z += PI * .7; r = Vector2.ZERO
		p += r * t.tempo * dt; t.p = Vector3(p.x, lerpf(t.p.y, _hoehe(p), minf(1.0, dt * 14.0)), p.y)
	t.f.transform = Transform3D(Basis(Vector3.UP, t.gier), t.p); t.f.weiter(dt, t.tempo, .5)

func _bussard(dt: float, kam: Vector3) -> void:
	var t := bussard; t.t += dt * .17; var m := t.ziel; m.x += (kam.x - m.x) * dt * .01; m.z += (kam.z - m.z) * dt * .01; t.ziel = m
	if Vector2(m.x - kam.x, m.z - kam.z).length() > 420.0 or _stunde > 20.8 or _regen: _weg(t); bussard = null; return
	var r := 38.0 + 10.0 * sin(t.t * .31); var h := _hoehe(Vector2(m.x, m.z)) + 44.0 + 9.0 * sin(t.t * .23); t.p = Vector3(m.x + cos(t.t) * r, lerpf(t.p.y, h, dt) if t.p.y != 0.0 else h, m.z + sin(t.t) * r)
	t.f.transform = Transform3D(Basis(Vector3.UP, -t.t + PI) * Basis(Vector3.BACK, -.30), t.p); t.f.weiter(dt, 0.0, .4)
