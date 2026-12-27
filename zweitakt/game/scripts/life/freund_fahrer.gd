extends RefCounted
## EIN FREUND FAEHRT MOPED (aus der Vorarbeit missions/kumpel.gd): steht, folgt der Spur eines Spielers oder faehrt eine Linie ab, rollt mit ausgegangenem Motor an den Rand. Tempo aus den Kurven gerechnet, keine Physik.
##   f.n = Moped (bike.gd im Fernsteuer-Betrieb, darf null sein: dann rechnet er nur) · steh(ort, dir) · linie(punkte alle 2 m, km/h) · folge(abstand) · aus() Motor aus, ausrollen
##   takt(dt, spieler, tempo) beim Fuehrenden · paket() -> kleine Liste fuers Netz · nimm(liste) + zeig(dt) bei den anderen · zeichne(dt) setzt das Moped · ort, dir, v, s (gefahrene m), steht()
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const W := {ps = 4.4, vmax = 18.5, masse = 165.0, quer = 4.2, brems = 4.4}
var n: Node3D; var st := Zustand.new(); var modus := "steht"         ## steht | linie | folgt | aus
var ort := Vector2.ZERO; var dir := Vector2(0, -1); var v := 0.0; var s := 0.0; var quer := .9; var an := false; var fertig := false
var _pts := PackedVector2Array(); var _pr := PackedFloat32Array(); var _x := 0.0; var _vmax := 11.0; var _weit := 9.0; var _q := 0.0; var _lean := 0.0; var _soll := 0.0; var _rand := .9; var _t := 0.0
var _z := []; var _alter := 0.0; var _y := NAN
func steht() -> bool: return modus == "steht"
func steh(o: Vector2, d: Vector2) -> void: modus = "steht"; v = 0.0; ort = o; dir = d.normalized(); _q = 0.0; _z = []; _lean = 0.0; _y = NAN
func linie(p: PackedVector2Array, kmh := 40.0) -> void:
	if p.size() < 3: fertig = true; return
	_pts = p; _pts.insert(0, ort); _pr = Kurse.profil(_pts, W); _pr[-1] = 0.0; for i in range(_pts.size() - 2, -1, -1): _pr[i] = minf(_pr[i], sqrt(_pr[i + 1] * _pr[i + 1] + 2.0 * 3.0 * Kurse.SCHRITT))
	_x = 0.0; _vmax = kmh / 3.6; modus = "linie"; fertig = false; s = 0.0; _q = 0.0
func folge(abstand := 9.0) -> void: modus = "folgt"; _weit = abstand; _pts = PackedVector2Array([ort]); _x = 0.0; fertig = false; s = 0.0; _q = 0.0
## Motor geht aus: rollt aus und zieht dabei neben die Fahrbahn, wenn dort Platz ist
func aus() -> void:
	an = false; if modus == "steht": return
	modus = "aus"; var q: Dictionary = Strecke.naechste(ort, 9.0); _rand = _q
	if not q.is_empty():
		var b := float((Engine.get_main_loop() as SceneTree).root.get_node("Geo").map.roads[q.road].w) * .5; var re := Vector2(-dir.y, dir.x); var jetzt: float = (ort - (q.pos as Vector2)).dot(re); var soll := b + .95
		for k in 3:
			var p: Vector2 = (q.pos as Vector2) + dir * 12.0 + re * soll; if not Strecke.im_haus(p, .9) and absf(Strecke.hoehe(p) - Strecke.hoehe((q.pos as Vector2) + dir * 12.0)) < .35: break
			soll = b - .45 if k == 0 else jetzt
		_rand = _q + soll - jetzt
	if _pts.size() - _x < 30.0:                                          # Spur zu Ende: gerade weiter, an der Strasse entlang
		var d2 := dir; var p := _pts[-1] if _pts.size() else ort; if _pts.is_empty(): _pts.append(p)
		for i in 26:
			var h := Strecke.naechste(p + d2 * 2.0, 7.0); if not h.is_empty(): var e: Vector2 = h.dir; e = e if e.dot(d2) > 0.0 else -e; if e.dot(d2) > .7: d2 = d2.slerp(e, .5)
			p += d2 * 2.0; _pts.append(p)
func takt(dt: float, spieler := Vector2.INF, tempo := 0.0) -> void:
	_t += dt; _soll = 0.0
	if modus == "folgt" and _pts.is_empty(): _pts.append(ort); _x = 0.0                          # Gastgeber weg, wir fuehren ab jetzt: die Spur faengt hier neu an
	elif modus == "linie" and (_pts.is_empty() or _pr.is_empty()): modus = "steht"; v = 0.0; fertig = true
	match modus:
		"linie": _soll = minf(_vmax, _pr[mini(int(_x) + 1 + int(v * .2), _pr.size() - 1)]); if _x >= _pts.size() - 1.6: fertig = true; _soll = 0.0
		"folgt":
			if spieler != Vector2.INF:
				if _pts[-1].distance_to(spieler) > 1.5 and _pts[-1].distance_to(spieler) < 40.0: _pts.append(spieler)
				elif _pts[-1].distance_to(spieler) >= 40.0: fertig = true                       # wurde versetzt (Schnellreise): nicht quer durch die Haeuser
			if _pts.size() > 700: _pts = _pts.slice(200); _x = maxf(0.0, _x - 200.0)
			var rest := 0.0; for k in range(int(_x), _pts.size() - 1): rest += _pts[k].distance_to(_pts[k + 1])
			_soll = clampf((rest - _weit) * .8 + tempo * .9, 0.0, 17.5) if rest > _weit * .6 else 0.0; if _soll > 0.0: _soll = minf(minf(_soll, _kurve()), sqrt(2.0 * 3.5 * maxf(rest - 3.6, 0.0)))          # nie hinten drauf
			if rest > 190.0: fertig = true                                                    # abgehaengt
		"aus": _soll = 0.0
	if modus == "aus": v = maxf(0.0, v - (1.15 + .10 * v) * dt)
	else: v = minf(_soll, v + 3.0 * dt) if _soll > v else maxf(_soll, v - 6.0 * dt)
	s += v * dt
	if modus != "steht" and _pts.size() > 1 and v > .02:
		var weg := v * dt
		while weg > 0.0 and _x < _pts.size() - 1.001:
			var i := int(_x); var l := maxf(.05, _pts[i].distance_to(_pts[i + 1])); var r2 := (1.0 - (_x - i)) * l; var z := minf(weg, r2); _x += z / l + (.00001 if z == r2 else 0.0); weg -= maxf(z, .0005)
		var k := mini(int(_x), _pts.size() - 2); var a := _pts[k].lerp(_pts[k + 1], _x - k); var h := _pts[mini(k + 3, _pts.size() - 1)] - _pts[maxi(0, k - 1)]
		if h.length() > .3: var w := dir.angle_to(h); dir = dir.rotated(clampf(w * (1.0 - exp(-dt * 7.0)), -2.3 * dt, 2.3 * dt)); v = minf(v, 9.0 / maxf(absf(w), .5) + (0.0 if absf(w) > 1.2 else 99.0))
		_q = lerpf(_q, _rand if modus == "aus" else quer, 1.0 - exp(-dt * (.55 if modus == "aus" else .7))); var neu := a + Vector2(-dir.y, dir.x) * _q
		# nie seitlich springen: hoechstens etwas mehr als das eigene Tempo
		ort = ort.move_toward(neu, v * dt * 1.35 + .004)
	if modus == "aus" and v <= .05: v = 0.0; modus = "steht"
	_lage(dt, _kruemmung())
func _kruemmung() -> float:
	if _pts.size() < 9 or modus == "steht": return 0.0
	var d2 := _pts[mini(int(_x) + 6, _pts.size() - 1)] - _pts[mini(int(_x) + 2, _pts.size() - 1)]; return clampf(dir.angle_to(d2.normalized()) / 8.0, -.25, .25) if d2.length() > .5 else 0.0
func _kurve() -> float:
	var i := int(_x); var m := 99.0
	for k in range(2, 14, 3):
		var a := mini(i + k, _pts.size() - 1); var b := mini(i + k + 3, _pts.size() - 1); var c := mini(i + k + 6, _pts.size() - 1); var p := _pts[b] - _pts[a]; var q := _pts[c] - _pts[b]; if p.length() < 1.0 or q.length() < 1.0: break
		var kr := absf(p.angle_to(q)) / maxf((p.length() + q.length()) * .5, 1.0); if kr > .01: m = minf(m, sqrt(4.2 / kr) + k * .35)
	return maxf(m, 2.4)
var einschlag := 0.0          ## so steht der Lenker im Stand (Bogenmass, minus = links)
func _lage(dt: float, kr: float) -> void:
	_lean = lerpf(_lean, clampf(atan(v * v * kr / 9.81), -.55, .55), 1.0 - exp(-dt * 4.0)); st.brake_light = _soll < v - .3 and modus != "aus"; st.throttle = clampf((_soll - v) * .8 + .3, 0.0, 1.0) if an and (v > .5 or _soll > .5) else 0.0; st.load = st.throttle; st.steer = lerpf(st.steer, clampf(kr * 1.3 / (1.0 + v * .06), -.4, .4), 1.0 - exp(-dt * 6.0))
	var g := 1 if v < 5.0 else (2 if v < 9.0 else (3 if v < 13.5 else 4)); st.gear = g if v > .5 and an else 0; st.rpm_max = 9000.0; st.rpm = 0.0 if not an else lerpf(3000.0, 6800.0, clampf(inverse_lerp([0.0, 0.0, 4.0, 8.0, 12.0][g], [0.0, 5.0, 9.0, 13.5, 20.0][g], v), 0, 1)) if v > .5 else 1450.0 + 60.0 * sin(_t * 9.0)
# ---------------------------------------------------------------- Netz
func paket() -> Array: return [snappedf(ort.x, .01), snappedf(ort.y, .01), snappedf(atan2(-dir.x, -dir.y), .001), snappedf(v, .01), 1 if an else 0]
## Bei den anderen: [x, z, Gier, m/s, Motor], schon geprueft
func nimm(l: Array) -> void: _z = l; _alter = 0.0; if ort.distance_to(Vector2(l[0], l[1])) > 25.0: ort = Vector2(l[0], l[1]); dir = -Vector2(sin(l[2]), cos(l[2])); _y = NAN
func zeig(dt: float) -> void:
	if _z.is_empty(): _lage(dt, 0.0); return
	_t += dt; _alter += dt; an = int(_z[4]) == 1; var d := -Vector2(sin(_z[2]), cos(_z[2])); var ziel := Vector2(_z[0], _z[1]) + d * float(_z[3]) * minf(_alter, .6); var e := 1.0 - exp(-dt * 7.0); var alt := dir
	if _alter > 6.0: _z[3] = 0.0
	v = lerpf(v, _z[3], 1.0 - exp(-dt * 6.0)); _soll = v; if v < .03 and float(_z[3]) == 0.0: v = 0.0
	ort += dir * v * dt; ort = ort.lerp(ziel, e * .55); dir = dir.slerp(d, e) if dir.dot(d) > -.95 else d; modus = "steht" if v == 0.0 else "folgt"; _lage(dt, clampf(alt.angle_to(dir) / maxf(v * dt, .02), -.25, .25) if v > 1.0 else 0.0)
## Moped hinstellen. y und Neigung kommen vom Boden: Kollision, wo sie geladen ist, sonst die Karte
func zeichne(dt: float) -> void:
	var r := .62; var h0 := _boden(ort + dir * r); var h1 := _boden(ort - dir * r); var y := (h0 + h1) * .5; _y = y if is_nan(_y) or v < .1 or absf(_y - y) > .6 else lerpf(_y, y, 1.0 - exp(-dt * 18.0)); var b := Basis(Vector3.UP, atan2(-dir.x, -dir.y)) * Basis(Vector3.RIGHT, atan2(h0 - h1, r * 2.0)) * Basis(Vector3.BACK, -_lean)
	if v < .05 and modus == "steht": st.steer = lerpf(st.steer, einschlag, 1.0 - exp(-dt * 3.5))
	st.engine_on = an; st.lean = _lean; st.transform = Transform3D(b, Vector3(ort.x, _y + .005, ort.y)); st.contact_f = true; st.contact_r = true; st.pos_f = Vector3(ort.x + dir.x * r, h0, ort.y + dir.y * r); st.pos_r = Vector3(ort.x - dir.x * r, h1, ort.y - dir.y * r)
	st.speed = v; st.velocity = Vector3(dir.x, 0, dir.y) * v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - v * dt / .29, TAU); st.susp_f = .035; st.susp_r = .045; st.headlight = an
	if is_instance_valid(n): n.apply_remote(st); n.global_transform = st.transform
var _rq: PhysicsRayQueryParameters3D
func _boden(p: Vector2) -> float:
	var y := Strecke.hoehe(p); if not is_instance_valid(n) or not n.is_inside_tree(): return y
	if _rq == null: _rq = PhysicsRayQueryParameters3D.new(); _rq.collision_mask = 3
	_rq.from = Vector3(p.x, y + 1.0, p.y); _rq.to = Vector3(p.x, y - 1.2, p.y); var t := n.get_world_3d().direct_space_state.intersect_ray(_rq); return t.position.y if not t.is_empty() else y
