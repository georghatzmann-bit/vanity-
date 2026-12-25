extends RefCounted
## Kleiner Netz-Baukasten fuer gerechnete Dinge (Fracht, Startampel, Verkehrskegel): Platten, Drehkoerper, Rohre, Kisten. Keine Dateien. Eckpunktfarbe = sRGB, Alpha = Glanz.
## var b := Formen.new(); b.st.begin(Mesh.PRIMITIVE_TRIANGLES); b.kiste(...); netz = b.st.commit()
var st := SurfaceTool.new()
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
