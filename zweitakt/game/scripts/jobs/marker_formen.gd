extends RefCounted
## Baut die 3D-Symbole der Weltmarken (rund 1 m gross, Mitte = Ursprung, Vorderseite +Z). Alles gerechnet, keine Dateien.
## Eckpunktfarbe = sRGB, Alpha = Glanz. form(art, farbe) ist zwischengespeichert.
static var _da := {}

static func form(art: String, farbe: Color) -> ArrayMesh:
	var k := art + farbe.to_html(false)
	if not _da.has(k): var b := new(); b.f = farbe; b.st.begin(Mesh.PRIMITIVE_TRIANGLES); b.bauen(art); _da[k] = b.st.commit()
	return _da[k]

var st := SurfaceTool.new()
var f := Color.WHITE
var x := Transform3D()

func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
	var g := (b - a).cross(c - a); if g.length_squared() < 1e-12: return
	var l := [[a, na], [b, nb], [c, nc]] if g.dot(na + nb + nc) < 0.0 else [[a, na], [c, nc], [b, nb]]      # Godot: im Uhrzeigersinn = vorn
	for q: Array in l: st.set_color(col); st.set_normal((x.basis * (q[1] as Vector3)).normalized()); st.add_vertex(x * (q[0] as Vector3))
func viereck(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Array, col: Color) -> void: tri(a, b, c, n[0], n[1], n[2], col); tri(a, c, d, n[0], n[2], n[3], col)

## Umriss mit gerundeter Kante in die Tiefe ziehen (Vorder- und Rueckseite)
func platte(p: PackedVector2Array, z0: float, z1: float, col: Color, fase := .03, glanz := .4) -> void:
	col.a = glanz; if Geometry2D.is_polygon_clockwise(p): p.reverse()
	var n := p.size(); var nor := []; var zmin := minf(z0, z1); var zmax := maxf(z0, z1); fase = minf(fase, (zmax - zmin) * .5)
	for i in n:
		var a := (p[i] - p[(i + n - 1) % n]).normalized(); var b := (p[(i + 1) % n] - p[i]).normalized(); var m := Vector2(a.y, -a.x) + Vector2(b.y, -b.x); nor.append(m.normalized() if m.length() > .01 else Vector2(a.y, -a.x))
	var stufen := 3; var profil := []                                   # [Einzug, z, Normale quer, Normale z] von hinten nach vorn
	for s in stufen + 1: var w := PI * .5 * s / stufen; profil.append([fase * (1.0 - sin(w)), zmin + fase * (1.0 - cos(w)), sin(w), -cos(w)])
	for s in stufen + 1: var w := PI * .5 * s / stufen; profil.append([fase * (1.0 - cos(w)), zmax - fase + fase * sin(w), cos(w), sin(w)])
	for i in n:
		var j := (i + 1) % n
		for k in profil.size() - 1:
			var q: Array = profil[k]; var r: Array = profil[k + 1]
			var P := func(e: int, h: Array) -> Vector3: var v: Vector2 = p[e] - nor[e] * float(h[0]); return Vector3(v.x, v.y, h[1])
			var N := func(e: int, h: Array) -> Vector3: return Vector3(nor[e].x * h[2], nor[e].y * h[2], h[3])
			viereck(P.call(i, q), P.call(j, q), P.call(j, r), P.call(i, r), [N.call(i, q), N.call(j, q), N.call(j, r), N.call(i, r)], col)
	var innen := PackedVector2Array(); for i in n: innen.append(p[i] - nor[i] * fase)
	var ix := Geometry2D.triangulate_polygon(innen); if ix.is_empty(): ix = Geometry2D.triangulate_polygon(p); innen = p
	for t in range(0, ix.size(), 3):
		var a := innen[ix[t]]; var b := innen[ix[t + 1]]; var c := innen[ix[t + 2]]
		for s: Array in [[zmax, Vector3.BACK], [zmin, Vector3.FORWARD]]: tri(Vector3(a.x, a.y, s[0]), Vector3(b.x, b.y, s[0]), Vector3(c.x, c.y, s[0]), s[1], s[1], s[1], col)

## Drehkoerper um Y: Profil [[r, y], ...]
func dreh(pr: Array, col: Color, glanz := .4, N := 28) -> void:
	col.a = glanz
	for k in pr.size() - 1:
		var a := Vector2(pr[k][0], pr[k][1]); var b := Vector2(pr[k + 1][0], pr[k + 1][1]); var t := (b - a).normalized(); var n := Vector2(t.y, -t.x)
		var na := n; var nb := n
		if k > 0: var u := (a - Vector2(pr[k - 1][0], pr[k - 1][1])).normalized(); if u.dot(t) > .55: na = (n + Vector2(u.y, -u.x)).normalized()
		if k < pr.size() - 2: var u := (Vector2(pr[k + 2][0], pr[k + 2][1]) - b).normalized(); if u.dot(t) > .55: nb = (n + Vector2(u.y, -u.x)).normalized()
		for i in N:
			var w := TAU * i / N; var v := TAU * (i + 1) / N; var P := func(q: Vector2, c: float) -> Vector3: return Vector3(q.x * cos(c), q.y, q.x * sin(c))
			viereck(P.call(a, w), P.call(a, v), P.call(b, v), P.call(b, w), [P.call(na, w), P.call(na, v), P.call(nb, v), P.call(nb, w)], col)

## Rohr entlang einer Kurve
func rohr(p: PackedVector3Array, r: float, col: Color, glanz := .5, zu := false, dick := Callable()) -> void:
	col.a = glanz; var n := p.size(); var ring := []; var N := 12; var up := Vector3(0, 0, 1)
	for i in n:
		var t := (p[(i + 1) % n] - p[(i + n - 1) % n] if zu else p[mini(i + 1, n - 1)] - p[maxi(i - 1, 0)]).normalized(); if absf(t.dot(up)) > .97: up = Vector3(0, 1, 0)
		var b := t.cross(up).normalized(); var c := b.cross(t); var l := []; var rr: float = r * (dick.call(float(i) / (n - 1)) if dick.is_valid() else 1.0)
		for k in N: var w := TAU * k / N; var d := b * cos(w) + c * sin(w); l.append([p[i] + d * rr, d])
		ring.append(l)
	for i in (n if zu else n - 1):
		for k in N:
			var a: Array = ring[i][k]; var b: Array = ring[i][(k + 1) % N]; var c: Array = ring[(i + 1) % n][(k + 1) % N]; var d: Array = ring[(i + 1) % n][k]
			viereck(a[0], b[0], c[0], d[0], [a[1], b[1], c[1], d[1]], col)
	if not zu: kugel(p[0], ring[0][0][0].distance_to(p[0]), col, glanz); kugel(p[-1], ring[-1][0][0].distance_to(p[-1]), col, glanz)

func kugel(m: Vector3, r: float, col: Color, glanz := .5, sk := Vector3.ONE) -> void:
	var fein := 4 if r < .03 else 8; var pr := []; for i in fein + 1: var w := -PI * .5 + PI * i / fein; pr.append([maxf(.0005, cos(w)) * r, sin(w) * r])
	var alt := x; x = x * Transform3D(Basis.from_scale(sk), m); dreh(pr, col, glanz, fein * 2); x = alt

func kiste(m: Vector3, g: Vector3, col: Color, fase := .03, glanz := .3) -> void:
	var alt := x; x = x * Transform3D(Basis(), m); platte(eck(g.x, g.y, .02), -g.z * .5, g.z * .5, col, fase, glanz); x = alt

static func eck(b: float, h: float, r: float, m := Vector2.ZERO) -> PackedVector2Array:
	var o := PackedVector2Array(); r = minf(r, minf(b, h) * .5)
	for q in 4:
		var c := Vector2([1, -1, -1, 1][q] * (b * .5 - r), [1, 1, -1, -1][q] * (h * .5 - r))
		for i in 6: var w := PI * .5 * q + PI * .5 * i / 5; o.append(m + c + Vector2(cos(w), sin(w)) * r)
	return o
static func kreis(r: float, m := Vector2.ZERO, n := 32) -> PackedVector2Array:
	var o := PackedVector2Array(); for i in n: o.append(m + Vector2(cos(TAU * i / n), sin(TAU * i / n)) * r)
	return o
static func strich(a: Vector2, b: Vector2, d: float) -> PackedVector2Array:
	var l := Geometry2D.offset_polyline(PackedVector2Array([a, b]), d * .5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND); return l[0]
static func aus(l: Array) -> PackedVector2Array:
	var o := PackedVector2Array(); for i in range(0, l.size(), 2): o.append(Vector2(l[i], l[i + 1]))
	return o

func bauen(art: String) -> void:
	if has_method("_" + art): call("_" + art)
	else: _pfeil()

const BROT := Color("#d9954a"); const KRUSTE := Color("#a8632a"); const WEISS := Color("#f4f2ec"); const DUNKEL := Color("#23262c"); const STAHL := Color("#b9c2cc"); const ROT := Color("#e23a2e"); const GRUEN := Color("#5fbf3a")

func _pfeil() -> void: platte(aus([-.17, .5, .17, .5, .17, .02, .42, .02, 0, -.5, -.42, .02, -.17, .02]), -.1, .1, f, .045, .7)
func _pizza() -> void:
	var a := PackedVector2Array([Vector2(0, -.55)]); var b := PackedVector2Array([Vector2(0, -.46)]); var kr := PackedVector2Array()
	for i in 13: var w := deg_to_rad(62.0 + 56.0 * i / 12); a.append(Vector2(0, -.55) + Vector2(cos(w), sin(w)) * 1.0); b.append(Vector2(0, -.46) + Vector2(cos(w), sin(w)) * (.80 + .02 * sin(i * 2.3)))
	platte(a, -.05, .035, BROT, .03, .2); platte(b, .02, .075, Color("#ffc94a"), .02, .75)
	var p3 := PackedVector3Array(); for i in 13: var w := deg_to_rad(61.0 + 58.0 * i / 12); p3.append(Vector3(cos(w), sin(w), 0) * .97 + Vector3(0, -.55, .01))
	rohr(p3, .085, KRUSTE.lightened(.12), .35)
	for q: Array in [[-.12, .12, .115], [.15, .17, .10], [.02, -.13, .095]]: platte(kreis(q[2], Vector2(q[0], q[1]), 22), .06, .10, Color("#c8321f"), .018, .8); platte(kreis(q[2] * .55, Vector2(q[0] + .01, q[1] + .01), 14), .09, .108, Color("#e8604a"), .01, .8)
	for q: Array in [[.09, .01, 40], [-.06, -.01, -30], [-.2, .25, 10]]: var d := Vector2(.05, 0).rotated(deg_to_rad(q[2])); platte(strich(Vector2(q[0], q[1]) - d, Vector2(q[0], q[1]) + d, .045), .07, .105, GRUEN, .012, .6)
func _doener() -> void:
	var b := PackedVector2Array(); for i in 21: var w := PI + PI * i / 20; b.append(Vector2(cos(w) * .5, sin(w) * .5 + .05))
	platte(b, -.17, -.06, BROT, .05, .25); platte(b, .06, .17, BROT.lightened(.08), .05, .25)
	for l: Array in [[Color("#6fce45"), .20, .055, 9.0, .11], [Color("#8c4a24"), .13, .07, 7.0, .10], [ROT, .17, .05, 5.0, .075]]:
		var p := PackedVector2Array([Vector2(-.44, -.05)]); for i in 25: var u := i / 24.0; p.append(Vector2(-.45 + .9 * u, .04 + l[1] * sin(u * PI) * .55 + l[2] * absf(sin(u * PI * l[3] * .5))))
		p.append(Vector2(.44, -.05)); platte(p, -l[4] * .5, l[4] * .5, l[0], .02, .5)
	var q := PackedVector2Array(); for i in 19: var w := PI + .42 + (PI - .84) * i / 18; q.append(Vector2(cos(w) * .52, sin(w) * .52 + .05))        # Papiertasche mit Zackenrand
	for i in 11: q.append(Vector2(lerpf(.44, -.44, (i + .5) / 11.0), -.115 if i % 2 else -.185))
	platte(q, -.19, .19, WEISS, .03, .45); var o := PackedVector2Array(); for i in 13: var w := PI + .95 + (PI - 1.9) * i / 12; o.append(Vector2(cos(w) * .525, sin(w) * .525 + .05))
	platte(o, -.197, .197, f, .02, .6)
func _burger() -> void:
	dreh([[.001, -.40], [.36, -.40], [.42, -.36], [.43, -.28], [.40, -.22], [.001, -.22]], BROT); dreh([[.001, -.21], [.42, -.21], [.45, -.16], [.45, -.10], [.42, -.06], [.001, -.06]], Color("#5d3018"), .5)
	var alt := x; x = x.rotated_local(Vector3.RIGHT, -PI * .5); platte(eck(.74, .74, .02), -.055, -.02, Color("#ffbe2e"), .01, .7); x = alt
	var g := PackedVector3Array(); for i in 60: var w := TAU * i / 60; g.append(Vector3(cos(w) * .43, .01 + sin(w * 9.0) * .025, sin(w) * .43))
	rohr(g, .045, GRUEN, .5, true); dreh([[.001, .03], [.42, .03], [.42, .06], [.001, .06]], ROT, .7)
	dreh([[.001, .07], [.42, .07], [.45, .12], [.44, .22], [.38, .33], [.27, .41], [.13, .45], [.001, .46]], Color("#dd9a48"), .75)
	var r := RandomNumberGenerator.new(); r.seed = 5
	for i in 26: var w := r.randf() * TAU; var h := r.randf_range(.35, 1.35); var d := Vector3(cos(w) * cos(h), sin(h), sin(w) * cos(h)); kugel(Vector3(d.x * .445, .07 + d.y * .39, d.z * .445), .022, Color("#fbeecb"), .4, Vector3(1, .8, 1))
func _brezel() -> void:
	var p := PackedVector3Array()
	for i in 73:                                                      # Schlinge: zwei Bogen, unten verschlungen
		var u := i / 72.0; var t := lerpf(-1.0, 1.0, u); var a := absf(t); var s := signf(t); var q := Vector2.ZERO
		if a < .62: var w := a / .62 * 2.62; q = Vector2(sin(w) * .47, -.22 + (1.0 - cos(w)) * .315)
		else: var v := (a - .62) / .38; var h := Vector2(sin(2.62) * .47, -.22 + (1.0 - cos(2.62)) * .315); q = h.bezier_interpolate(h + Vector2(-.16, -.02), Vector2(-.02, .06), Vector2(-.27, -.17), v)
		p.append(Vector3(q.x * s, -(q.y - .1), .05 * s * smoothstep(.62, .85, a) + .02))
	rohr(p, .082, Color("#9a5320"), .85, false, func(u: float) -> float: return lerpf(.55, 1.15, pow(sin(u * PI), .7)))
	var r := RandomNumberGenerator.new(); r.seed = 3
	for i in 26: var k := r.randi_range(20, 52); kugel(p[k] + Vector3(r.randf_range(-.04, .04), r.randf_range(-.05, .05), .085), .015, WEISS, .3)
func _zeitung() -> void:
	platte(eck(.78, .98, .03), -.07, .03, Color("#dcdad2"), .02, .1); platte(eck(.74, .94, .02, Vector2(.02, .01)), .02, .06, WEISS, .012, .15); platte(eck(.62, .13, .01, Vector2(.02, .36)), .055, .072, DUNKEL, .006, .2)
	platte(eck(.30, .26, .01, Vector2(-.14, .10)), .055, .07, f, .006, .3); platte(aus([-.27, -.01, -.18, .10, -.11, .04, -.03, .14, -.01, .14, -.01, -.01]), .068, .078, WEISS, .003, .3)
	for i in 5: platte(eck(.26, .028, .01, Vector2(.18, .21 - i * .055)), .055, .066, Color("#8b8d90"), .004, .1)
	for i in 4: platte(eck(.27, .028, .01, Vector2(-.14, -.13 - i * .06)), .055, .066, Color("#8b8d90"), .004, .1); platte(eck(.27, .028, .01, Vector2(.18, -.13 - i * .06)), .055, .066, Color("#8b8d90"), .004, .1)
func _matte() -> void: _zeitung()
func _paket() -> void:
	var alt := x; x = x.rotated_local(Vector3.RIGHT, .32).rotated_local(Vector3.UP, .6); kiste(Vector3.ZERO, Vector3(.74, .56, .62), Color("#c08a50"), .02, .15); kiste(Vector3.ZERO, Vector3(.13, .566, .626), Color("#e8c890"), .015, .8); kiste(Vector3.ZERO, Vector3(.746, .566, .012), Color("#8a5f33"), .004, .1)
	kiste(Vector3(.21, -.02, .312), Vector3(.24, .20, .012), WEISS, .004, .3); kiste(Vector3(.18, .02, .318), Vector3(.14, .02, .012), DUNKEL, .003, .2); kiste(Vector3(.20, -.03, .318), Vector3(.18, .05, .012), DUNKEL, .003, .2); kiste(Vector3(-.23, .03, .312), Vector3(.17, .26, .012), f, .004, .4); x = alt
func _kreuz() -> void:
	var k := func(a: float, b: float) -> PackedVector2Array: return aus([-b, a, b, a, b, b, a, b, a, -b, b, -b, b, -a, -b, -a, -b, -b, -a, -b, -a, b, -b, b])
	platte(k.call(.48, .17), -.10, .10, f, .04, .8); platte(k.call(.36, .07), .09, .125, WEISS, .015, .6)
func _blume() -> void:
	rohr(PackedVector3Array([Vector3(.03, -.52, -.04), Vector3(-.03, -.3, -.03), Vector3(.0, .1, -.02)]), .032, GRUEN.darkened(.2), .3)
	for s: float in [-1.0, 1.0]: platte(aus([0, -.34, .10 * s, -.22, .30 * s, -.18, .22 * s, -.31, .08 * s, -.37]), -.05, -.01, GRUEN, .015, .4)
	for k in 2:
		for i in 7: var alt := x; x = x * Transform3D(Basis(Vector3.BACK, TAU * (i + k * .5) / 7) * Basis(Vector3.RIGHT, -.30 - k * .22), Vector3(0, .16, .02 + k * .05)); kugel(Vector3(0, .20 - k * .045, .0), .13, f.lightened(k * .22), .35, Vector3(.82 - k * .1, 1.15, .28)); x = alt
	kugel(Vector3(0, .16, .10), .105, Color("#ffcf3a"), .3, Vector3(1, 1, .6))
func _torte() -> void:
	for t: Array in [[.46, -.45, .28], [.33, -.17, .25], [.21, .08, .22]]:
		var r: float = t[0]; var y: float = t[1]; var h: float = t[2]; dreh([[.001, y], [r, y], [r, y + h - .03], [r - .03, y + h], [.001, y + h]], WEISS, .55); var g := PackedVector3Array(); for i in 48: var w := TAU * i / 48; g.append(Vector3(cos(w) * r, y + h - .02 - absf(sin(w * 6.0)) * .055, sin(w) * r))
		rohr(g, .032, f, .7, true)
	kugel(Vector3(0, .37, 0), .075, ROT, .95); rohr(PackedVector3Array([Vector3(0, .43, 0), Vector3(.03, .49, 0), Vector3(.09, .53, 0)]), .012, GRUEN.darkened(.3), .3)
func _eis() -> void:                                                     # drei Eiswuerfel, einer obendrauf
	for q: Array in [[Vector3(-.25, -.21, .05), .30, .10], [Vector3(.24, -.22, -.03), -.42, -.08], [Vector3(.0, .20, .03), .82, .16]]:
		var o := x; x = x * Transform3D(Basis(Vector3.UP, q[1]) * Basis(Vector3.RIGHT, .18) * Basis(Vector3.BACK, q[2]), q[0]); kiste(Vector3.ZERO, Vector3(.43, .43, .43), f.lerp(WEISS, .08), .075, .97); kiste(Vector3(0, 0, 0), Vector3(.30, .30, .434), f.lerp(WEISS, .55), .05, .97)
		kiste(Vector3(-.09, .10, .2185), Vector3(.10, .05, .008), WEISS, .003, .9); x = o
	for q: Vector3 in [Vector3(-.50, -.38, .16), Vector3(.52, -.40, .12)]: kugel(q, .05, f, .97, Vector3(1.2, .6, 1.2))
func _kiste() -> void:
	var alt := x; x = x.rotated_local(Vector3.RIGHT, .34).rotated_local(Vector3.UP, .55); kiste(Vector3(0, -.40, 0), Vector3(.82, .05, .58), f.darkened(.25))
	for z: float in [-.28, .28]: kiste(Vector3(0, -.29, z), Vector3(.84, .18, .05), f); kiste(Vector3(0, .0, z), Vector3(.84, .11, .05), f)
	for a: float in [-.40, .40]: kiste(Vector3(a, -.29, 0), Vector3(.05, .18, .60), f); kiste(Vector3(a, .0, 0), Vector3(.05, .11, .60), f)
	for a: float in [-.40, .40]: for z: float in [-.28, .28]: kiste(Vector3(a, -.17, z), Vector3(.075, .5, .075), f)
	for i in 3: for k in 2: var o := x; x = x.translated_local(Vector3((i - 1) * .24, -.36, (k - .5) * .25)); dreh([[.001, 0], [.10, 0], [.10, .44], [.085, .53], [.04, .62], [.036, .72], [.001, .72]], Color("#2f7d4a") if (i + k) % 2 else Color("#8a5a22"), .95, 16); dreh([[.001, .71], [.047, .71], [.047, .755], [.001, .765]], STAHL, .9, 14); x = o
	x = alt
func _zahnrad() -> void:
	var p := PackedVector2Array(); for i in 10: for q: Array in [[-.32, .37], [-.20, .49], [.20, .49], [.32, .37]]: var w: float = TAU * (i + float(q[0])) / 10; p.append(Vector2(cos(w), sin(w)) * q[1])
	platte(p, -.09, .09, STAHL, .025, .8); platte(kreis(.27), .07, .125, f, .02, .7); platte(kreis(.115), .11, .14, DUNKEL, .01, .4)
	for i in 5: platte(kreis(.028, Vector2(cos(TAU * i / 5), sin(TAU * i / 5)) * .195, 12), .12, .15, STAHL, .01, .8)
func _moped() -> void:
	for s: float in [-.44, .40]:
		var t := PackedVector3Array(); var g := PackedVector3Array(); for i in 30: var w := TAU * i / 30; t.append(Vector3(s + cos(w) * .20, -.26 + sin(w) * .20, 0)); g.append(Vector3(s + cos(w) * .155, -.26 + sin(w) * .155, 0))
		rohr(t, .042, DUNKEL, .2, true); rohr(g, .012, STAHL, .9, true); platte(kreis(.05, Vector2(s, -.26), 14), -.04, .04, STAHL, .012, .8); for i in 6: var w := PI * i / 6; rohr(PackedVector3Array([Vector3(s - cos(w) * .15, -.26 - sin(w) * .15, 0), Vector3(s + cos(w) * .15, -.26 + sin(w) * .15, 0)]), .006, STAHL, .8)
	rohr(PackedVector3Array([Vector3(-.44, -.26, .05), Vector3(-.33, .05, .05), Vector3(-.26, .27, .04)]), .022, STAHL, .9); rohr(PackedVector3Array([Vector3(-.36, .30, .0), Vector3(-.25, .31, 0), Vector3(-.18, .25, 0)]), .022, DUNKEL, .4)
	platte(aus([-.30, .20, -.20, .23, -.05, .22, .06, .14, .06, .06, -.05, .03, -.24, .06]), -.075, .075, f, .05, .95); platte(aus([.03, .16, .12, .13, .40, .14, .47, .18, .46, .10, .36, .05, .06, .05]), -.065, .065, DUNKEL, .035, .3)
	kiste(Vector3(-.03, -.12, 0), Vector3(.24, .22, .13), STAHL, .03, .7); for i in 4: kiste(Vector3(-.12, -.05 + i * .035, 0), Vector3(.10, .015, .15), STAHL.darkened(.15), .005, .7)
	rohr(PackedVector3Array([Vector3(-.15, -.05, .06), Vector3(-.21, -.18, .08), Vector3(-.08, -.29, .09), Vector3(.2, -.27, .09), Vector3(.52, -.20, .09)]), .026, STAHL.lightened(.2), .95); platte(aus([.17, .03, .26, .04, .42, -.24, .36, -.27]), .02, .05, DUNKEL, .012, .5)
	kugel(Vector3(-.36, .20, 0), .072, Color("#fff3c4"), .95); platte(aus([.22, .02, .40, .06, .60, -.03, .63, -.10, .56, -.06, .40, -.02, .24, -.05]), -.05, .05, f, .02, .9); platte(aus([-.62, -.12, -.52, -.01, -.38, .0, -.28, -.08, -.30, -.10, -.40, -.05, -.50, -.06, -.60, -.15]), -.045, .045, f, .015, .9)
func _kamera() -> void:
	platte(eck(.92, .58, .09), -.13, .13, DUNKEL, .04, .35); platte(eck(.30, .16, .04, Vector2(.0, .33)), -.10, .10, DUNKEL, .03, .35); platte(eck(.94, .16, .03, Vector2(0, .17)), -.135, .135, f, .03, .5); platte(eck(.13, .07, .03, Vector2(-.32, .32)), -.05, .05, ROT, .02, .8)
	var alt := x; x = x.rotated_local(Vector3.RIGHT, PI * .5); dreh([[.001, .30], [.15, .30], [.17, .33], [.21, .33], [.23, .30], [.23, .12], [.25, .10]], Color("#3a3f47"), .7); x = alt; kugel(Vector3(0, 0, .24), .16, Color("#3b6fb5"), 1.0, Vector3(1, 1, .45)); kugel(Vector3(-.05, .05, .305), .025, WEISS, 1.0); platte(eck(.15, .08, .02, Vector2(.32, .17)), .12, .15, Color("#fff6d8"), .01, .9)
func _haus() -> void:
	platte(aus([-.34, -.46, .34, -.46, .34, .06, 0, .36, -.34, .06]), -.16, .16, WEISS, .02, .2)
	platte(aus([-.50, .0, -.44, -.05, 0, .33, .44, -.05, .50, .0, 0, .47]), -.21, .21, f, .025, .5); platte(eck(.11, .20, .01, Vector2(.23, .32)), -.06, .06, Color("#9a4a36"), .01, .2)
	platte(eck(.17, .32, .02, Vector2(-.12, -.30)), .15, .185, Color("#7a4a26"), .012, .5); kugel(Vector3(-.065, -.30, .195), .016, Color("#ffd25a"), 1.0); platte(eck(.20, .20, .02, Vector2(.15, -.13)), .15, .175, Color("#ffe9a0"), .01, .9); platte(eck(.20, .022, .004, Vector2(.15, -.13)), .17, .185, WEISS, .004, .3); platte(eck(.022, .20, .004, Vector2(.15, -.13)), .17, .185, WEISS, .004, .3)
func _flagge() -> void:
	rohr(PackedVector3Array([Vector3(-.34, -.52, 0), Vector3(-.34, .54, 0)]), .028, STAHL, .9); kugel(Vector3(-.34, .55, 0), .045, f, .9)
	# Karotuch aus einem Stueck: weiche Welle, harte Farbkanten, sauberer Rand
	var P := func(u: float, v: float) -> Vector3: return Vector3(-.31 + u * .80, .50 - v * .52 - .05 * u - .035 * sin(u * 5.0 + v * .6), .085 * u * sin(u * 7.2 + v * .9))
	var N := func(u: float, v: float) -> Vector3: var a: Vector3 = P.call(u + .01, v) - P.call(u - .01, v); var c: Vector3 = P.call(u, v + .01) - P.call(u, v - .01); return c.cross(a).normalized()
	var nx := 6; var ny := 4; var fein := 4; var d := .012
	for i in nx * fein:
		for k in ny:
			var u0 := float(i) / (nx * fein); var u1 := float(i + 1) / (nx * fein); var v0 := float(k) / ny; var v1 := float(k + 1) / ny; var col := Color(WEISS if (i / fein + k) % 2 else DUNKEL, .35)
			var p: Array = [P.call(u0, v0), P.call(u1, v0), P.call(u1, v1), P.call(u0, v1)]; var n: Array = [N.call(u0, v0), N.call(u1, v0), N.call(u1, v1), N.call(u0, v1)]
			for s: float in [d, -d]: viereck(p[0] + n[0] * s, p[1] + n[1] * s, p[2] + n[2] * s, p[3] + n[3] * s, n.map(func(q: Vector3): return q * signf(s)), col)
			for r: Array in ([[0, 1, Vector3.UP]] if k == 0 else []) + ([[2, 3, Vector3.DOWN]] if k == ny - 1 else []) + ([[1, 2, Vector3.RIGHT]] if i == nx * fein - 1 else []) + ([[3, 0, Vector3.LEFT]] if i == 0 else []):
				var a: Vector3 = p[r[0]]; var b: Vector3 = p[r[1]]; viereck(a - n[r[0]] * d, b - n[r[1]] * d, b + n[r[1]] * d, a + n[r[0]] * d, [r[2], r[2], r[2], r[2]], col)
func _stern() -> void:
	var p := PackedVector2Array(); for i in 10: var w := PI * .5 + TAU * i / 10; p.append(Vector2(cos(w), sin(w)) * (.52 if i % 2 == 0 else .235))
	platte(p, -.09, .09, f, .06, .9)
func _geld() -> void:
	platte(kreis(.47, Vector2.ZERO, 44), -.07, .07, Color("#e2a92c"), .03, .95); platte(kreis(.38, Vector2.ZERO, 40), .05, .082, Color("#ffd866"), .012, .9); var c := PackedVector2Array(); for i in 15: var w := deg_to_rad(50.0 + 260.0 * i / 14); c.append(Vector2(cos(w), sin(w)) * .20 + Vector2(.045, 0))
	platte(Geometry2D.offset_polyline(c, .036, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0], .075, .115, Color("#9a6a10"), .012, .6); for y: float in [-.045, .045]: platte(strich(Vector2(-.24, y), Vector2(.06, y), .052), .075, .118, Color("#9a6a10"), .012, .6)
func _schrott() -> void:
	var a := PackedVector2Array(); for i in 21: var w := PI + PI * i / 20; a.append(Vector2(cos(w), sin(w)) * .44 + Vector2(0, -.02))
	for i in 21: var w := TAU - PI * i / 20; a.append(Vector2(cos(w), sin(w)) * .20 + Vector2(0, -.02))
	platte(a, -.11, .11, f, .035, .8); for s: float in [-.32, .32]: platte(eck(.24, .22, .01, Vector2(s, .08)), -.11, .11, f, .03, .8); platte(eck(.24, .18, .02, Vector2(s, .27)), -.112, .112, STAHL, .03, .95)
	for q: Array in [[-.52, .46, 25], [0, .52, 0], [.52, .46, -25]]: var d := Vector2(0, .07).rotated(deg_to_rad(q[2])); platte(strich(Vector2(q[0], q[1]) - d, Vector2(q[0], q[1]) + d, .045), -.03, .03, Color("#ffe27a"), .015, .8)
func _schluessel() -> void:
	var alt := x; x = x.rotated_local(Vector3.BACK, -.72); platte(eck(.17, .62, .03, Vector2(0, -.06)), -.055, .055, STAHL, .03, .95); platte(eck(.06, .40, .03, Vector2(0, -.08)), .045, .07, f, .01, .6)
	platte(aus([-.09, .20, -.23, .30, -.25, .48, -.15, .60, -.10, .60, -.10, .43, 0, .37, .10, .43, .10, .60, .15, .60, .25, .48, .23, .30, .09, .20]), -.065, .065, STAHL, .03, .95); platte(kreis(.17, Vector2(0, -.44), 26), -.065, .065, STAHL, .03, .95); platte(kreis(.085, Vector2(0, -.44), 6), .05, .072, DUNKEL, .006, .3); x = alt
func _blitz() -> void: platte(aus([.10, .56, -.32, -.06, -.04, -.06, -.12, -.56, .32, .10, .04, .10]), -.09, .09, f, .05, .9)
func _person() -> void:                                                  # Mitfahrer mit Jethelm und Fliegerbrille
	var haut := Color("#e9b58c"); kugel(Vector3(0, .27, .035), .185, haut, .3); kugel(Vector3(0, .235, .222), .026, haut.darkened(.06), .35)
	var alt := x; x = x * Transform3D(Basis(Vector3.RIGHT, -.42), Vector3(0, .295, -.01)); var h := []; for i in 13: var w := lerpf(-.12, PI * .5, i / 12.0); h.append([maxf(.0005, cos(w)) * .238, sin(w) * .238])
	h.push_front([.205, -.035]); dreh(h, f, .92, 36); dreh([[.205, -.05], [.243, -.045], [.243, -.015], [.232, -.01]], DUNKEL, .5, 36); x = alt
	platte(eck(.30, .10, .045, Vector2(0, .315)), .165, .215, DUNKEL, .02, .5); platte(eck(.105, .066, .03, Vector2(-.068, .315)), .205, .226, Color("#8fd4ff"), .012, 1.0); platte(eck(.105, .066, .03, Vector2(.068, .315)), .205, .226, Color("#8fd4ff"), .012, 1.0)
	platte(aus([-.05, .165, -.02, .155, .02, .155, .05, .165, .02, .142, -.02, .142]), .185, .212, Color("#8a3b2e"), .004, .3)
	alt = x; x = x * Transform3D(Basis.from_scale(Vector3(1, 1, .72)), Vector3.ZERO); dreh([[.001, -.50], [.29, -.50], [.315, -.46], [.33, -.20], [.29, -.04], [.18, .045], [.10, .07], [.001, .07]], Color("#3a4350"), .35); dreh([[.12, .03], [.145, .04], [.15, .10], [.12, .11]], Color("#59657a"), .3); x = alt
	platte(eck(.022, .46, .004, Vector2(0, -.24)), .20, .243, STAHL, .006, .9); for s: float in [-1.0, 1.0]: platte(eck(.13, .10, .015, Vector2(.165 * s, -.17)), .15, .232, f, .01, .5)
func _kerze() -> void:
	var alt := x; x = x.rotated_local(Vector3.BACK, .45); dreh([[.001, .56], [.05, .56], [.05, .49], [.07, .47], [.07, .44], [.001, .44]], STAHL, .95); dreh([[.001, .45], [.085, .45], [.10, .38], [.085, .35], [.105, .30], [.09, .27], [.11, .20], [.125, .02], [.001, .02]], WEISS, .95); dreh([[.001, .03], [.19, .03], [.21, .0], [.21, -.13], [.19, -.16], [.001, -.16]], STAHL, .9, 6); dreh([[.001, -.15], [.14, -.15], [.14, -.18]], f, .9)
	var g := []; for i in 13: g.append([.125 if i % 2 else .105, -.18 - i * .021]); dreh(g, STAHL.darkened(.12), .9)
	dreh([[.03, -.43], [.03, -.49], [.001, -.49]], STAHL, .9, 12); rohr(PackedVector3Array([Vector3(.10, -.42, 0), Vector3(.10, -.54, 0), Vector3(.05, -.56, 0), Vector3(-.03, -.56, 0)]), .02, STAHL, .8); x = alt
func _frage() -> void:
	var c := PackedVector2Array(); for i in 14: var w := deg_to_rad(170.0 - 230.0 * i / 13); c.append(Vector2(cos(w) * .24, sin(w) * .22 + .26))
	c.append(Vector2(0, -.06)); c.append(Vector2(0, -.18)); platte(Geometry2D.offset_polyline(c, .075, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)[0], -.09, .09, f, .04, .85); kugel(Vector3(0, -.42, 0), .10, f, .85)
func _kanister() -> void:
	platte(aus([-.36, -.5, .36, -.5, .36, .24, .20, .42, -.36, .42]), -.13, .13, f, .05, .7); for s: float in [-1.0, 1.0]: platte(strich(Vector2(-.22, -.34 * s), Vector2(.22, .22 * s), .055), .12, .15, f.darkened(.25), .012, .6)
	rohr(PackedVector3Array([Vector3(-.26, .42, 0), Vector3(-.26, .54, 0), Vector3(.02, .54, 0), Vector3(.02, .42, 0)]), .035, f.darkened(.15), .5); rohr(PackedVector3Array([Vector3(.28, .34, 0), Vector3(.40, .46, 0)]), .06, DUNKEL, .4)
