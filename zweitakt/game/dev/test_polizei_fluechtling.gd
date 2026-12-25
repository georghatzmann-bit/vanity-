extends RefCounted
## Ein nachgemachter Mensch, der vor der Streife abhaut. Er drueckt nur Tasten (Gas, Bremse, links, rechts: 0 oder 1), alles 200 ms zu spaet.
## Er kennt nur, was er sieht: Strassen und Wege im Umkreis SICHT (weiter nur, was er schon gefahren ist), Streifen nur mit freier Sicht (oder das Horn in der Naehe), keine Rollen, keine Plaene.
##   koennen: "anfaenger" | "gut" | "koenner"
##   var f = new(); f.setup(geo, welt3d, pol, koennen, saat); f.start(knoten_a, knoten_b); je Takt: f.tick(dt, bike)  -> drueckt die echten Tasten
const REAKTION := 0.2
const HALTEN := 0.05
const NACHLAUF := 0.11
const KANN := {
	anfaenger = {kurve = 2.6, tempo = 13.0, sicht = 70.0, wuerfel = 1.5, eng = 0.92, voraus = 0.70, wach = 0.62, feld = 7.5, fuss = 5.0, hinten = 55.0},
	gut = {kurve = 4.0, tempo = 30.0, sicht = 95.0, wuerfel = 0.8, eng = 0.68, voraus = 0.62, wach = 0.85, feld = 12.0, fuss = 8.0, hinten = 80.0},
	koenner = {kurve = 5.6, tempo = 40.0, sicht = 120.0, wuerfel = 0.4, eng = 0.54, voraus = 0.56, wach = 1.0, feld = 15.0, fuss = 10.5, hinten = 100.0}}
## Wert einer Strassenart: er nimmt lieber, wo ein Auto nicht hinkommt - wenn er so weit denkt
const LUST := {
	anfaenger = {secondary = 1.2, tertiary = 1.0, residential = 0.9, living_street = 0.4, service = -0.8, track = -0.3, footway = -2.4, path = -2.2, steps = -9.0, busway = 0.0},
	gut = {secondary = 0.2, tertiary = 0.3, residential = 0.6, living_street = 0.6, service = -0.3, track = 0.7, footway = 0.6, path = 0.8, steps = -4.0, busway = 0.0},
	koenner = {secondary = -0.2, tertiary = 0.1, residential = 0.5, living_street = 0.6, service = 0.0, track = 1.0, footway = 1.5, path = 1.7, steps = -1.5, busway = 0.0}}
var geo: Node; var raum: World3D; var pol: Node; var art := "gut"; var kann: Dictionary; var lust: Dictionary
var nb := {}                                      ## Knoten -> [[Nachbar, Strasse], ...]
var wuerfel := RandomNumberGenerator.new()
var ids: Array[int] = []                          ## geplanter Weg
var p := PackedVector2Array(); var breit := PackedFloat32Array(); var vart := PackedFloat32Array(); var vmax := PackedFloat32Array(); var k := 0
var quer := 0.0; var quer_z := 0.0                ## seitlich daneben fahren (Ausweichen)
var gesehen := {}                                 ## Streife -> [Ort, Tempo-Vektor, wann]
var hinter := 999.0                               ## naechste Streife hinter ihm, soweit er weiss
var ruhig := 0.0                                  ## Sekunden, seit er keine mehr sieht oder hoert
var versteckt := 0.0; var aufgegeben := 0.0; var zeit := 0.0; var gewendet := 0; var enge := 0; var warum := ""
var _alt: Array = []; var _taste: Array = []; var _lenk := 0; var _seit := 0.0; var _t_denk := 0.0; var _t_seh := 0.0; var _kugel := SphereShape3D.new(); var _q := PhysicsShapeQueryParameters3D.new(); var _ray := PhysicsRayQueryParameters3D.new()
var _brems := 99.0; var _fest := 0.0; var _wende_t := -9.0; var _zu := {}; var _bike: Node3D; var _fehler := 0.0; var klemmt := 0

func setup(g: Node, w: World3D, po: Node, koennen: String, saat: int) -> void:
	geo = g; raum = w; pol = po; art = koennen; kann = KANN[koennen]; lust = LUST[koennen]; wuerfel.seed = saat; _q.shape = _kugel; _q.collision_mask = 2 | 8; _ray.collision_mask = 1 | 2
	for ri in geo.map.roads.size():
		var r: Dictionary = geo.map.roads[ri]
		if not lust.has(str(r.k)) or r.get("sv") in ["parking_aisle", "drive-through"]: continue
		for i in r.p.size() - 1:
			var a := int(r.p[i]); var b := int(r.p[i + 1]); if a == b: continue
			if not nb.has(a): nb[a] = []
			if not nb.has(b): nb[b] = []
			nb[a].append([b, ri]); nb[b].append([a, ri])

var _hind := ""
func info() -> String: return "ziel %.1f brems %.1f fehler %.2f quer %.1f>%.1f k %d/%d fest %.1f hind %s" % [vmax[mini(k, vmax.size() - 1)], _brems, _fehler, quer, quer_z, k, p.size(), _fest, _hind]
func start(q: Vector2, l: PackedInt64Array) -> void:
	ids.assign(Array(l)); var i := _bei(q); ids = ids.slice(i, i + 2); _weiter(); _linie(); _suche(q)

# ================================================================ Sehen (5-mal je Sekunde, mit Verzug)
func _sehen(q: Vector2, y: float, blick: Vector2) -> void:
	hinter = 999.0; var eine := false
	for w: Node3D in pol.wagen:
		if w.get("fern"): continue
		var m := Vector2(w.global_position.x, w.global_position.z); var rel := m - q; var d := rel.length(); var vorn := absf(blick.angle_to(rel)) < 1.45
		if d > (140.0 if vorn else float(kann.hinten)) and not (w.has_meta("ton") and w.get_meta("ton") and d < 90.0): continue
		_ray.from = Vector3(q.x, y + 1.3, q.y); _ray.to = Vector3(m.x, w.global_position.y + 1.2, m.y); var ex: Array[RID] = [w.get_rid()]; if _bike is CollisionObject3D: ex.append((_bike as CollisionObject3D).get_rid())
		_ray.exclude = ex; var frei := raum.direct_space_state.intersect_ray(_ray).is_empty(); var hoert: bool = w.has_meta("ton") and bool(w.get_meta("ton")) and d < 90.0
		if not frei and not hoert: continue
		if not vorn and not hoert and wuerfel.randf() > float(kann.wach): continue                     # Spiegel: der Anfaenger schaut selten hinter sich
		var wo := m if frei else m + Vector2.from_angle(wuerfel.randf() * TAU) * d * 0.25               # nur gehoert: ungefaehr
		var ve: Vector2 = w.h * float(w.v); gesehen[w.nr] = [wo, ve, zeit, frei, w.h]
		if w.sonder: eine = true
		if not vorn and w.sonder: hinter = minf(hinter, d)
	for n: int in gesehen.keys(): if zeit - float(gesehen[n][2]) > 5.0: gesehen.erase(n)
	ruhig = 0.0 if eine else ruhig + 0.2

# ================================================================ Weg waehlen
func _pos(n: int) -> Vector2: return geo.node_pos(n)
## Wie weit geht es dort weiter? Sieht er in seinem Umkreis das Ende, ist es eine Sackgasse
func _sackgasse(a: int, b: int, q: Vector2) -> bool:
	var vor := a; var hier := b
	for i in 40:
		if _pos(hier).distance_to(q) > float(kann.sicht): return false
		var l: Array = nb.get(hier, []); var o := -1; var n := 0
		for e: Array in l: if e[0] != vor: n += 1; o = e[0]
		if n == 0: return true
		if n > 1: return false
		vor = hier; hier = o
	return false

func _wert(a: int, b: int, e: Array, q: Vector2) -> float:
	var c: int = e[0]; var r: Dictionary = geo.map.roads[e[1]]; var d1 := (_pos(b) - _pos(a)).normalized(); var d2 := (_pos(c) - _pos(b)).normalized(); var w := absf(d1.angle_to(d2)); var kind := str(r.k); var s := float(lust[kind])
	var alt := ""; for x: Array in nb[a]: if x[0] == b: alt = str(geo.map.roads[x[1]].k)
	if hinter > 90.0 and kind in ["footway", "path", "steps"]: s -= 0.8                                # ohne Not nicht ueber den Fussweg
	s -= w * w * (0.55 if art == "anfaenger" else 0.30 if art == "gut" else 0.20)
	if art != "anfaenger" and hinter < 60.0 and w > 0.5 and w < 1.9: s += 0.45                          # um die Ecke, aus der Sicht
	if r.get("sv") == "driveway" or r.get("pr"): s -= 1.6
	if r.get("o") != null and int(r.o) != 0 and art == "anfaenger": s -= 0.4
	if _sackgasse(b, c, q) or absf(_pos(c).x) > 1440.0 or absf(_pos(c).y) > 1950.0: s -= 5.0      # am Kartenrand ist auch Schluss
	if c in ids.slice(maxi(0, ids.size() - 14)): s -= 3.0
	if _zu.has(c) and zeit - float(_zu[c]) < 25.0: s -= 6.0
	for n: int in gesehen:                                                                              # dort steht oder kommt eine Streife
		var g: Array = gesehen[n]; var o: Vector2 = g[0]; var l := Geometry2D.get_closest_point_to_segment(o, _pos(b), _pos(b) + d2 * 70.0)
		if l.distance_to(o) < 14.0 and (o - _pos(b)).dot(d2) > 4.0: s -= 4.0
	return s + wuerfel.randfn(0.0, float(kann.wuerfel) * 0.6) + (0.4 if kind == alt else 0.0)

func _weiter() -> void:
	var q := _pos(ids[-1]) if _bike == null else Vector2(_bike.global_position.x, _bike.global_position.z); var weit := 0.0
	for i in range(1, ids.size()): weit += _pos(ids[i - 1]).distance_to(_pos(ids[i]))
	for _i in 60:
		if weit > 60.0 and _pos(ids[-1]).distance_to(q) > float(kann.sicht): break
		if weit > 260.0: break
		var a := ids[-2]; var b := ids[-1]; var best := -1; var bw := -8.5
		for e: Array in nb.get(b, []):
			if e[0] == a: continue
			var s := _wert(a, b, e, q); if s > bw: bw = s; best = e[0]
		if best < 0: break
		weit += _pos(b).distance_to(_pos(best)); ids.append(best)

func _linie() -> void:
	var l := PackedVector2Array(); var br := PackedFloat32Array(); var va := PackedFloat32Array()
	for i in ids.size() - 1:
		var a := _pos(ids[i]); var b := _pos(ids[i + 1]); var d := a.distance_to(b); if d < 0.05: continue
		var r := {}; for e: Array in nb[ids[i]]: if e[0] == ids[i + 1]: r = geo.map.roads[e[1]]; break
		var w := float(r.get("w", 5.0)); var kind := str(r.get("k", "")); var rs := Vector2(-(b - a).y, (b - a).x) / d; var ab := w * 0.22 if w > 4.4 else 0.0
		if art == "koenner": ab *= 0.6
		var vx: float = float(kann.fuss) if kind in ["footway", "path"] else 3.2 if kind == "steps" else float(kann.feld) if kind == "track" else 7.0 if kind == "service" and w < 3.4 else 99.0
		var n := maxi(1, int(d)); for j in n: l.append(a.lerp(b, float(j) / n) + rs * ab); br.append(w * 0.5); va.append(vx)
	l.append(_pos(ids[-1])); br.append(2.0); va.append(99.0)
	for _r in 6:
		var vor := l[0]; for i in range(1, l.size() - 1): var x := l[i]; l[i] = (vor + x * 2.0 + l[i + 1]) * 0.25; vor = x
	p = l; breit = br; vart = va; var n := p.size(); vmax.resize(n)
	for i in n:
		var a := p[maxi(i - 3, 0)]; var m := p[i]; var b := p[mini(i + 3, n - 1)]; var w := absf((m - a).angle_to(b - m)); vmax[i] = clampf(minf(sqrt(float(kann.kurve) * 3.0 / maxf(w, 0.001)), minf(va[i], float(kann.tempo))), 2.6, 60.0)
	vmax[n - 1] = 3.0
	for i in range(n - 2, -1, -1): vmax[i] = minf(vmax[i], sqrt(vmax[i + 1] * vmax[i + 1] + 2.0 * (2.4 if art == "anfaenger" else 3.4) * p[i].distance_to(p[i + 1])))
	k = 0; if _bike: _suche(Vector2(_bike.global_position.x, _bike.global_position.z))
func _suche(q: Vector2) -> void: var b := 1e9; for i in mini(p.size(), 120): var d := q.distance_squared_to(p[i]); if d < b: b = d; k = i

func _naechster(q: Vector2) -> void:
	var b := 1e9; var bis := mini(k + 25, p.size())
	for i in range(maxi(0, k - 3), bis): var d := q.distance_squared_to(p[i]); if d < b: b = d; k = i

## Umdrehen und den Weg zurueck
func _wenden(q: Vector2, blick: Vector2) -> void:
	_wende_t = zeit; gewendet += 1; if ids.size() > 2: var i := _bei(q); _zu[ids[mini(i + 1, ids.size() - 1)]] = zeit
	var a := ids[mini(_bei(q) + 1, ids.size() - 1)]; var b := ids[_bei(q)]; if a == b: return
	ids = [a, b]; quer = 0.0; quer_z = 0.0; _weiter(); _linie(); _naechster(q); if blick.dot(p[mini(k + 4, p.size() - 1)] - q) > 0.0: pass
func _bei(q: Vector2) -> int:
	var b := 0; var bd := 1e9
	for i in ids.size() - 1: var d := Geometry2D.get_closest_point_to_segment(q, _pos(ids[i]), _pos(ids[i + 1])).distance_squared_to(q); if d < bd: bd = d; b = i
	return b

# ================================================================ Vor die Raeder schauen (10-mal je Sekunde)
func _frei(q: Vector2, y: float, r: float) -> bool:
	_kugel.radius = r; _q.transform.origin = Vector3(q.x, y + r + 0.42, q.y)
	for e: Dictionary in raum.direct_space_state.intersect_shape(_q, 2): if e.collider != _bike: _hind = "%s %s" % [e.collider.name, q.round()]; return false
	return true
## Welche Spur neben der Linie ist frei? Liefert freie Meter auf der gewaehlten
func _ausweichen(v: float) -> float:
	var weit := 7.0 + v * (1.5 if art == "anfaenger" else 1.9); var r := float(kann.eng); var y := _bike.global_position.y; var best := quer_z; var bw := -1e9; var bl := 0.0
	for c: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.2, -2.2, 3.0, -3.0, 4.0, -4.0, 5.0, -5.0]:
		var j := 1.5; var l := weit; var br := breit[mini(k + 4, breit.size() - 1)]; if absf(c) > br + (2.2 if art == "koenner" else 1.6 if art == "gut" else 0.6): continue
		while j < weit:
			var i := mini(k + int(j), p.size() - 2); var ri := (p[i + 1] - p[i]).normalized(); var x := p[i] + Vector2(-ri.y, ri.x) * lerpf(quer, c, clampf(j / maxf(4.0, v * 0.55), 0.0, 1.0)); var yy: float = pol.netz._y(x.x, x.y)
			if absf(yy - y) > 6.0: yy = y
			if not _frei(x, yy, r): l = j - r; break
			j += 1.3
		var w := minf(l, weit) - absf(c) * 0.55 - absf(c - quer_z) * 0.35
		if w > bw: bw = w; best = c; bl = l
	quer_z = best; return bl if bl < weit - 0.5 else 99.0

# ================================================================ Takt
func tick(dt: float, bike: Node3D) -> void:
	_bike = bike; zeit += dt; var x := bike.global_position; var v3: Vector3 = bike.linear_velocity; var bl: Vector3 = -bike.global_transform.basis.z; var q := Vector2(x.x, x.z); var ve := Vector2(v3.x, v3.z); var v := ve.length(); var blick := Vector2(bl.x, bl.z).normalized()
	_naechster(q); _alt.append([q, ve, atan2(bl.x, -bl.z)]); if _alt.size() > maxi(1, roundi(REAKTION / dt)) + 1: _alt.pop_front()
	if bike.st.crashed: loslassen(); _lenk = 0; _brems = 99.0; return
	_t_seh -= dt; if _t_seh <= 0.0: _t_seh = 0.2; _sehen(q, x.y, blick)
	_t_denk -= dt
	if _t_denk <= 0.0:
		_t_denk = 0.1; var frei := _ausweichen(v); _brems = 99.0
		if frei < 90.0: _brems = sqrt(maxf(0.0, 2.0 * (3.0 if art == "anfaenger" else 4.5) * maxf(0.0, frei - 1.6)))
		# Weg wird kurz: neu nachdenken. Streife vorn auf dem Weg: anders abbiegen oder umdrehen
		if p.size() - k < 60: _kuerzen(q); _weiter(); _linie(); _naechster(q)
		var sperre := _streife_vorn(q, blick)
		if sperre < 48.0 and zeit - _wende_t > 4.0:
			_zu[ids[mini(_bei(q) + 1, ids.size() - 1)]] = zeit; var alt := ids.duplicate(); _kuerzen(q, true)
			if ids.size() >= 2: _weiter(); _linie(); _naechster(q)
			if _streife_vorn(q, blick) < 48.0:                                       # kein anderer Weg: durch die Luecke oder umdrehen
				if frei > 90.0 or frei > sperre + 6.0 or (art == "koenner" and frei > 14.0): enge += 1
				elif sperre < 26.0 and hinter > 14.0 and v < 7.0: _wenden(q, blick)
				else: _brems = minf(_brems, 3.0 if sperre < 20.0 else 7.0)
	quer = move_toward(quer, quer_z, (0.6 + v * 0.22) * dt)
	# steckt er irgendwo fest, wo keine Streife ist? Dann dreht er um
	if v < 0.7 and versteckt <= 0.0: _fest += dt
	else: _fest = maxf(0.0, _fest - dt * 2.0)
	if _fest > 3.0:
		var umstellt := false; for n: int in gesehen: if (gesehen[n][0] as Vector2).distance_to(q) < 9.0: umstellt = true
		if umstellt: aufgegeben += dt
		if not umstellt or art != "anfaenger" and _fest > 4.0: klemmt += 1; _fest = 0.0; _wenden(q, blick)
	_verstecken(q, dt); _fahren(dt, bike, v)

func _kuerzen(q: Vector2, weg_ := false) -> void:
	var i := _bei(q); if weg_: ids = ids.slice(i, i + 2)
	else: ids = ids.slice(i, ids.size())
	if ids.size() < 2: ids = [ids[0], (nb[ids[0]][0] as Array)[0]]

## Abstand der naechsten Streife, die vorn auf seinem Weg steht oder entgegenkommt
func _streife_vorn(q: Vector2, _blick: Vector2) -> float:
	var best := 999.0
	for n: int in gesehen:
		var g: Array = gesehen[n]; if not g[3] or zeit - float(g[2]) > 1.2: continue
		var o: Vector2 = g[0]
		for j in range(k, mini(k + 75, p.size() - 1), 2):
			if p[j].distance_to(o) < 3.6:
				var ri := (p[mini(j + 1, p.size() - 1)] - p[j]).normalized(); if (g[1] as Vector2).dot(ri) > 5.0: break               # faehrt vor ihm her
				if j - k > 2: best = minf(best, q.distance_to(o))
				break
	return best

## Wer es kann, stellt sich hin, wenn ihn keiner mehr sieht: abseits, Motor leise
func _verstecken(q: Vector2, dt: float) -> void:
	if art == "anfaenger" or versteckt < 0.0: return
	if versteckt > 0.0:
		versteckt += dt; if ruhig < 0.5 or versteckt > 70.0: versteckt = -1.0; _fest = 0.0
		return
	if ruhig > (9.0 if art == "koenner" else 14.0) and vart[mini(k, vart.size() - 1)] < 90.0: versteckt = 0.01

func _fahren(dt: float, bike: Node3D, v: float) -> void:
	var o: Array = _alt[0]; var tempo_ist: float = (o[1] as Vector2).length(); var zi := mini(k + roundi(1.6 + tempo_ist * float(kann.voraus)), p.size() - 1); var ri := (p[mini(zi + 1, p.size() - 1)] - p[maxi(zi - 1, 0)]).normalized(); var z := p[zi] + Vector2(-ri.y, ri.x) * quer; var kommt := 0.0
	for x in _taste: kommt += float(x) * dt * minf(6.6 / maxf(tempo_ist, 1.0), 1.15)
	var soll := z - (o[0] as Vector2) - (o[1] as Vector2) * REAKTION; var fehler := wrapf(atan2(soll.x, -soll.y) - (float(o[2]) + kommt), -PI, PI); _fehler = fehler
	var nun := 0; var zone := 0.045 * (0.5 if _lenk != 0 and signf(fehler) == _lenk else 1.0); _seit += dt
	if absf(fehler) > zone: nun = int(signf(fehler))
	if _seit < HALTEN: nun = _lenk
	if nun != _lenk: _seit = 0.0
	_lenk = nun; _taste.append(float(nun)); if _taste.size() > roundi((REAKTION + NACHLAUF) / dt): _taste.pop_front()
	var ziel := minf(vmax[mini(k + int(tempo_ist * 0.45), vmax.size() - 1)], _brems)
	if absf(fehler) > 1.2: ziel = minf(ziel, 2.8)                                                        # umdrehen: langsam, voll eingeschlagen
	if versteckt > 0.0: ziel = 0.0
	var hoch: bool = bike.st.wheelie and (absf(fehler) > 0.10)
	var gas := tempo_ist < ziel - 0.3 and not hoch and ziel > 0.4; var br := tempo_ist > ziel + 0.5 and v > 0.4
	_druck(&"gas", gas); _druck(&"bremse", br); _druck(&"rechts", nun > 0); _druck(&"links", nun < 0)

func _druck(a: StringName, an: bool) -> void:
	if an: Input.action_press(a)
	else: Input.action_release(a)
func loslassen() -> void: for a in [&"gas", &"bremse", &"rechts", &"links", &"reset"]: Input.action_release(a)
