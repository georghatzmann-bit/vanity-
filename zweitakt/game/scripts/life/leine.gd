extends Node3D
## LEINE: ein rundes Seil, das zwischen Hand und Halsband richtig durchhaengt, mitschwingt und am Boden liegen bleibt. Reisst der Hund sich los, schleift das freie Ende hinter ihm her.
##   var l := Leine.new(); add_child(l)
##   l.takt(dt, hand, hals, vor)     je Bild einmal. hand = Ort in der Faust (Welt), Vector3.INF = niemand haelt sie. hals = Oese am Halsband. vor = Richtung des Unterarms (die Schlaufe haengt daran herunter)
##   l.neu()                         naechstes Bild frisch hinhaengen (nach einem Sprung) · l.boden = func(x, z) -> y
##   l.zug 0..1                      1 = straff gespannt
##   l.koerper = [[a, b, r, n, c, d], ..]  Kapseln (Welt), durch die sie nicht geht: Rumpf, Hals, Kopf, Beine. c, d (kann fehlen) = zweite Achse darunter, fuer die tiefe Brust. n = so viele Glieder am Halsband duerfen anliegen. Vor takt() setzen
const LANG := 2.05                             ## Meter von der Hand bis zum Halsband
const KURZ := 1.28                             ## so weit nimmt er sie auf, wenn der Hund dicht dabei ist: dann haengt sie in einem Bogen und schleift nicht
var lang := 1.45
const N := 15; const RUND := 6; const DICK := .0058; const FEIN := 3
const FARBE := Color(.60, .075, .05)
var boden := Callable(); var zug := 0.0; var koerper := []
var _p := PackedVector3Array(); var _a := PackedVector3Array(); var _neu := true; var _frei := true; var _rest := 0.0; var _fang := 0.0
var _seil: MeshInstance3D; var _netz := ArrayMesh.new(); var _haken: MeshInstance3D; var _schlaufe: MeshInstance3D; var _v := PackedVector3Array(); var _n := PackedVector3Array(); var _ix := PackedInt32Array(); var _fa := PackedColorArray()

func _init() -> void: name = "Leine"; top_level = true; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _p.resize(N); _a.resize(N)
func _ready() -> void:
	var m := StandardMaterial3D.new(); m.albedo_color = FARBE; m.roughness = .82; m.vertex_color_use_as_albedo = true
	_seil = MeshInstance3D.new(); _seil.mesh = _netz; _seil.material_override = m; _seil.top_level = true; _seil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; add_child(_seil); _seil.global_transform = Transform3D.IDENTITY
	var st := StandardMaterial3D.new(); st.albedo_color = Color(.62, .61, .58); st.metallic = 1.0; st.roughness = .34
	_haken = MeshInstance3D.new(); _haken.mesh = _haken_netz(); _haken.material_override = st; _haken.top_level = true; add_child(_haken)
	_schlaufe = MeshInstance3D.new(); _schlaufe.mesh = _ring_netz(); _schlaufe.material_override = m.duplicate(); _schlaufe.material_override.vertex_color_use_as_albedo = false; _schlaufe.top_level = true; add_child(_schlaufe)
	var ringe := (N - 1) * FEIN + 1; _v.resize(ringe * RUND); _n.resize(ringe * RUND)
	for i in ringe: for k in RUND: _fa.append(Color(.74, .74, .74) if (i + k) % 3 == 0 else Color(1, 1, 1))          # gedreht wie ein echtes Tau
	for i in ringe - 1: for k in RUND: var a := i * RUND + k; var b := i * RUND + (k + 1) % RUND; for q: int in [a, a + RUND, b, b, a + RUND, b + RUND]: _ix.append(q)
func neu() -> void: _neu = true
## Weit weg vom Auge: nichts rechnen
func _fern(o: Vector3) -> bool:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null; var f := c != null and c.global_position.distance_to(o) > 42.0; visible = not f; _seil.visible = not f; _haken.visible = not f; _schlaufe.visible = not f; return f
func _am_boden(q: Vector3) -> Vector3: return Vector3(q.x, maxf(_y(q), q.y - .6), q.z)
func _y(q: Vector3) -> float: return float(boden.call(q.x, q.z)) + DICK if boden.is_valid() else -INF

func takt(dt: float, hand: Vector3, hals: Vector3, vor := Vector3.DOWN) -> void:
	var haelt := hand != Vector3.INF; if _fern(hals): _neu = true; return
	if _neu or _p[N - 1].distance_to(hals) > 6.0: lang = clampf(hand.distance_to(hals) * 1.24, KURZ, LANG) if haelt else LANG; _hinhaengen(hand if haelt else _am_boden(hals + Vector3(.3, -.4, .9)), hals); _neu = false; _frei = not haelt
	if haelt and _frei: _frei = false; _fang = 1.0          # aufgehoben: das Ende kommt in die Hand, es springt nicht
	elif not haelt: _frei = true
	_fang = move_toward(_fang, 0.0, dt / .4); if haelt and _fang > 0.0: hand = _p[0].lerp(hand, 1.0 - _fang * .92)
	_rest = minf(_rest + dt, .05); var h := 1.0 / 120.0
	while _rest >= h: _rest -= h; _schritt(h, hand if haelt else Vector3.INF, hals)
	lang = move_toward(lang, clampf(hand.distance_to(hals) * 1.24, KURZ, LANG) if haelt else LANG, dt * (.7 if haelt else 4.0))
	if haelt: _p[0] = hand
	_p[N - 1] = hals; zug = clampf((hand.distance_to(hals) / lang - .88) / .12, 0.0, 1.0) if haelt else 0.0; _zeichne(haelt, vor)
## Haengt vom ersten Bild an durch: Parabel mit der richtigen Laenge
func _hinhaengen(a: Vector3, b: Vector3) -> void:
	var d := a.distance_to(b); var tief := sqrt(maxf(lang * lang - d * d, 0.0)) * .42
	for i in N: var u := float(i) / (N - 1); var q := a.lerp(b, u) + Vector3.DOWN * tief * 4.0 * u * (1.0 - u); q.y = maxf(q.y, _y(q)); _p[i] = q; _a[i] = q
	for k in 40: _schritt(1.0 / 120.0, a, b); _a = _p.duplicate()          # erst zur Ruhe kommen lassen, sonst peitscht sie im ersten Bild hoch
func _schritt(h: float, hand: Vector3, hals: Vector3) -> void:
	var glied := lang / (N - 1); var los := hand == Vector3.INF
	for i in range(0 if los else 1, N - 1):
		var q := _p[i]; var v := (q - _a[i]) * .980; _a[i] = q; q += v.limit_length(.055) + Vector3.DOWN * 9.81 * h * h; var y := _y(q)
		if q.y < y: q.y = y; _a[i].x = lerpf(_a[i].x, q.x, .35); _a[i].z = lerpf(_a[i].z, q.z, .35)          # liegt am Boden: Reibung
		_p[i] = q
	if not los: _p[0] = hand
	_p[N - 1] = hals
	for k in 9:
		for m in N - 1:
			var i := m if k % 2 == 0 else N - 2 - m
			var d := _p[i + 1] - _p[i]; var l := d.length(); if l <= glied or l < 1e-5: continue          # ein Seil zieht, aber es drueckt nicht
			var e := d * ((l - glied) / l); var fa := i == 0 and not los; var fb := i == N - 2
			if fa and fb: continue
			if fa: _p[i + 1] -= e
			elif fb: _p[i] += e
			else: _p[i] += e * .5; _p[i + 1] -= e * .5
		if k == 4 or k == 8: _anstossen(0 if los else 1, hand if not los else hals, k == 8)
	for i in range(1, N - 1):                                                                       # knickt nicht: ein dickes Seil biegt sich in weichen Boegen
		var m := (_p[i - 1] + _p[i + 1]) * .5; _p[i] = _p[i].lerp(m, .06)
	for i in range(0 if los else 1, N - 1): var y := _y(_p[i]); if _p[i].y < y: _p[i].y = y
## Sie rutscht aussen am Hund (und an den Beinen) entlang. Steckt ein Glied mittendrin, kommt es auf der Seite heraus, auf der die Hand ist
func _anstossen(von: int, hand: Vector3, mitten: bool) -> void:
	for c: Array in koerper:
		var a: Vector3 = c[0]; var b: Vector3 = c[1]; var d := b - a; var l2 := maxf(d.length_squared(), 1e-6); var r: float = c[2] + DICK; var mitte := (a + b) * .5; var weit := sqrt(l2) * .5 + r; var tief := c.size() > 4; var a2: Vector3 = c[4] if tief else a; var d2: Vector3 = c[5] - c[4] if tief else d; if tief: weit += maxf(a.distance_to(a2), b.distance_to(c[5]))
		for i in range(von, N - 1 - int(c[3])):
			var p := _p[i]; if p.distance_squared_to(mitte) > weit * weit: continue
			var u := clampf((p - a).dot(d) / l2, 0.0, 1.0); var q := a + d * u; if tief: q = Geometry3D.get_closest_point_to_segment(p, q, a2 + d2 * u)
			var e := p - q; var w := e.length(); if w >= r: continue
			if w < r * .35: var s := hand - q; s -= d * (s.dot(d) / l2); e = e + s.normalized() * r * .5; w = maxf(e.length(), 1e-4)
			var neu_ := q + e * (r / w); _a[i] += (neu_ - p) * .92; _p[i] = neu_
		if not mitten: continue
		for i in range(maxi(von, 1), N - 2 - int(c[3])):          # auch die Stuecke zwischen den Gliedern schneiden nicht hinein
			var p := (_p[i] + _p[i + 1]) * .5; if p.distance_squared_to(mitte) > weit * weit: continue
			var u := clampf((p - a).dot(d) / l2, 0.0, 1.0); var q := a + d * u; if tief: q = Geometry3D.get_closest_point_to_segment(p, q, a2 + d2 * u)
			var e := p - q; var w := e.length(); if w >= r - .004 or w < 1e-4: continue
			var s := e * ((r - w) / w); _p[i] += s; _p[i + 1] += s; _a[i] += s * .92; _a[i + 1] += s * .92
func _punkt(i: int, u: float) -> Vector3:
	var a := _p[maxi(i - 1, 0)]; var b := _p[i]; var c := _p[mini(i + 1, N - 1)]; var d := _p[mini(i + 2, N - 1)]; return b.cubic_interpolate(c, a, d, u)
func _zeichne(haelt: bool, vor: Vector3) -> void:
	var o := _p[N - 1]; var ringe := (N - 1) * FEIN + 1; var alt := Vector3.ZERO; var nr := Vector3.RIGHT; var kleinst := Vector3.INF; var gross := -Vector3.INF; var q := _punkt(0, 0.0)
	for j in ringe:
		var naechst := _punkt(mini((j + 1) / FEIN, N - 2), float((j + 1) % FEIN) / FEIN if (j + 1) / FEIN < N - 1 else 1.0) if j < ringe - 1 else o; var t := (naechst - q) if j < ringe - 1 else alt
		if t.length_squared() < 1e-10: t = alt if alt != Vector3.ZERO else Vector3.DOWN
		t = t.normalized(); if j == 0: nr = t.cross(Vector3.UP if absf(t.y) < .9 else Vector3.RIGHT).normalized()
		else: nr = (nr - t * nr.dot(t)).normalized()
		var bi := t.cross(nr); alt = t; var w := q - o; kleinst = kleinst.min(w); gross = gross.max(w)
		for k in RUND: var a := TAU * k / RUND; var e := nr * cos(a) + bi * sin(a); _v[j * RUND + k] = w + e * DICK; _n[j * RUND + k] = e
		q = naechst
	var ar := []; ar.resize(Mesh.ARRAY_MAX); ar[Mesh.ARRAY_VERTEX] = _v; ar[Mesh.ARRAY_NORMAL] = _n; ar[Mesh.ARRAY_COLOR] = _fa; ar[Mesh.ARRAY_INDEX] = _ix; _netz.clear_surfaces(); _netz.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ar); _netz.custom_aabb = AABB(kleinst - Vector3.ONE * .05, gross - kleinst + Vector3.ONE * .1)
	_seil.global_transform = Transform3D(Basis(), o)          # um den Hund herum gerechnet: weit weg vom Ursprung der Welt zittert sonst alles
	var hin := (_p[N - 1] - _p[N - 2]).normalized(); _haken.global_transform = Transform3D(_achse(hin), o)
	var s := vor.normalized() if haelt and vor.length() > .01 else (_p[0] - _p[1]).normalized() if _p[0].distance_to(_p[1]) > .01 else Vector3.DOWN
	if haelt: s = (s * .35 + Vector3.DOWN).normalized()
	_schlaufe.global_transform = Transform3D(_achse(s), _p[0] if haelt else _p[0] + Vector3.UP * .004)
	if not haelt: _schlaufe.global_transform.basis = Basis(Vector3(s.x, 0, s.z).normalized().cross(Vector3.UP), Vector3(s.x, 0, s.z).normalized(), Vector3.UP) if Vector2(s.x, s.z).length() > .05 else Basis()
static func _achse(y: Vector3) -> Basis: var x := y.cross(Vector3.FORWARD if absf(y.z) < .9 else Vector3.RIGHT).normalized(); return Basis(x, y, x.cross(y))
## Karabiner am Halsband: laeuft in Richtung +y auf die Oese zu
static func _haken_netz() -> ArrayMesh:
	var l := PackedVector3Array(); for i in 13: var a := TAU * i / 12.0; l.append(Vector3(cos(a) * .0085, -.018 + sin(a) * .019, 0))
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES); _rohr(s, l, .0026, 6); _rohr(s, PackedVector3Array([Vector3(0, -.036, 0), Vector3(0, -.052, 0)]), .0062, 8); s.generate_normals(); return s.commit()
## Handschlaufe: haengt am Ende herunter (+y = vom Seil weg)
static func _ring_netz() -> ArrayMesh:
	var l := PackedVector3Array(); for i in 21: var a := TAU * i / 20.0; l.append(Vector3(sin(a) * .036 * (1.0 + .25 * sin(a * .5)), .078 - cos(a) * .078, .004 * sin(a * 2.0)))
	var s := SurfaceTool.new(); s.begin(Mesh.PRIMITIVE_TRIANGLES); _rohr(s, l, DICK, 6); s.generate_normals(); return s.commit()
static func _rohr(s: SurfaceTool, l: PackedVector3Array, r: float, k: int) -> void:
	var alt: Array[Vector3] = []; var nr := Vector3.BACK
	for i in l.size():
		var t := (l[mini(i + 1, l.size() - 1)] - l[maxi(i - 1, 0)]).normalized(); if absf(t.dot(nr)) > .95: nr = Vector3.RIGHT
		nr = (nr - t * nr.dot(t)).normalized(); var b := t.cross(nr); var ring: Array[Vector3] = []; for j in k: var a := TAU * j / k; ring.append(l[i] + (nr * cos(a) + b * sin(a)) * r)
		if not alt.is_empty(): for j in k: for q: Vector3 in [alt[j], ring[j], alt[(j + 1) % k], alt[(j + 1) % k], ring[j], ring[(j + 1) % k]]: s.add_vertex(q)
		alt = ring
