extends RefCounted
## FESTE KLEINTEILE AM STRASSENRAND (Laternen, Zaeune, Mauern, Schilder) fuer die Streife.
## Koerper dafuer gibt es nur etwa 46 m um den Spieler (world/props.gd). Ein Wagen, der weiter weg faehrt, wendet oder sich querstellt, saehe sie nicht und staende dann im Zaun, sobald der Spieler naeher kommt.
## Deshalb liegen sie hier als Rechtecke am Boden, je 32-m-Zelle erst dann eingelesen, wenn eine Streife dort zu tun hat.
const Z := 8.0
static var _von: Node = null                    ## props.gd, aus dem gelesen wurde
static var _da := {}                            ## 32-m-Zellen, die schon eingelesen sind
static var _l := {}                             ## 8-m-Zelle -> [Teil, ...]
class Teil:
	var m := Vector2.ZERO; var x := Vector2.RIGHT; var hx := 0.1; var hy := 0.1; var g := -1      ## Mitte, Richtung, halbe Masse, Gruppe (umgefahren = weg)
class Fest:
	var h := Vector2.ZERO; var v := 0.0             ## steht fuer "da ist etwas Festes" (police_wagen.gd _pruef)
static var FEST := Fest.new()
static func setup(props: Node) -> void:
	if props == _von: return
	_von = props; _da.clear(); _l.clear()

static func _lies(c: Vector2i) -> void:
	_da[c] = true
	if _von == null or not is_instance_valid(_von) or _von.get("arten") == null: return
	var ze: float = _von._cell; var nx: int = _von._nx; var nz: int = _von._nz; var cx := floori((c.x * 32.0 + 16.0) / ze + nx * 0.5); var cz := floori((c.y * 32.0 + 16.0) / ze + nz * 0.5)
	if cx < 0 or cz < 0 or cx >= nx or cz >= nz: return
	var k := cz * nx + cx
	for o in _von.arten:
		if o.lose or not o.nach.has(k) or (o.meta.col as Array).is_empty(): continue
		var q: int = o.nach[k]; var buf: PackedFloat32Array = o.buf
		for t in range(o.zellen[q + 1], o.zellen[q + 1] + o.zellen[q + 2]):
			var i: int = t * 16; var bx := Vector3(buf[i], buf[i + 4], buf[i + 8]); var sx := bx.length(); var ax := Vector2(bx.x, bx.z).normalized(); var ay := Vector2(-ax.y, ax.x)
			var sy := Vector3(buf[i + 1], buf[i + 5], buf[i + 9]).length(); var sz := Vector3(buf[i + 2], buf[i + 6], buf[i + 10]).length()
			for f: Array in o.meta.col:
				var rund: bool = f[0] == "c"; var h := (float(f[5]) if rund else float(f[6])) * sy; var mitte := float(f[3]) * sy
				if mitte + h * 0.5 < 0.42 or mitte - h * 0.5 > 1.40: continue                    # Randstein oder Schild weit oben
				var z := Teil.new(); z.m = Vector2(buf[i + 3], buf[i + 11]) + ax * float(f[1]) * sx - ay * float(f[2]) * sz; z.x = ax; z.hx = maxf(0.03, float(f[4]) * sx * (1.0 if rund else 0.5)); z.hy = z.hx if rund else maxf(0.03, float(f[5]) * sz * 0.5); z.g = int(o.ref[t * 4 + 3])
				var r := Vector2(absf(ax.x) * z.hx + absf(ay.x) * z.hy, absf(ax.y) * z.hx + absf(ay.y) * z.hy) + Vector2(2.4, 2.4); var c0 := ((z.m - r) / Z).floor(); var c1 := ((z.m + r) / Z).floor()
				for yy in range(int(c0.y), int(c1.y) + 1): for xx in range(int(c0.x), int(c1.x) + 1):
					var w := Vector2i(xx, yy); if not _l.has(w): _l[w] = []
					_l[w].append(z)

## Teile, die hoechstens 2,4 m von p entfernt sind (und ein paar mehr)
static func um(p: Vector2) -> Array:
	var c := Vector2i((p / 32.0).floor())
	if not _da.has(c): for y in range(-1, 2): for x in range(-1, 2): if not _da.has(c + Vector2i(x, y)): _lies(c + Vector2i(x, y))
	return _l.get(Vector2i((p / Z).floor()), [])
static func _fort(z: Teil) -> bool: return z.g >= 0 and _von._weg.has(z.g)
## Beruehrt ein Kreis bei p etwas?
static func kreis(p: Vector2, r: float) -> bool:
	for z: Teil in um(p):
		var e := p - z.m; var dx := maxf(0.0, absf(e.dot(z.x)) - z.hx); var dy := maxf(0.0, absf(e.cross(z.x)) - z.hy)
		if dx * dx + dy * dy < r * r and not _fort(z): return true
	return false
## Beruehrt das Blech (Mitte m, Richtung h, halbe Laenge l, halbe Breite b) etwas? Drei Stellen genuegen: Bug, Mitte, Heck
static func blech(m: Vector2, h: Vector2, l: float, b: float) -> bool:
	var v := Vector2(-h.y, h.x); var alt := Vector2i(1 << 20, 0)
	for s: float in [0.75, 0.0, -0.75]:
		var q := m + h * l * s; var c := Vector2i((q / Z).floor()); if c == alt: continue
		alt = c
		for z: Teil in um(q):
			var d := z.m - m; var n := Vector2(-z.x.y, z.x.x)
			if absf(d.dot(h)) > l + absf(h.dot(z.x)) * z.hx + absf(h.dot(n)) * z.hy or absf(d.dot(v)) > b + absf(v.dot(z.x)) * z.hx + absf(v.dot(n)) * z.hy: continue
			if absf(d.dot(z.x)) > z.hx + absf(z.x.dot(h)) * l + absf(z.x.dot(v)) * b or absf(d.dot(n)) > z.hy + absf(n.dot(h)) * l + absf(n.dot(v)) * b or _fort(z): continue
			return true
	return false
## Naechster Punkt eines Teils (hoechstens bis Abstand^2 = bd), sonst INF
static func naechst(p: Vector2, bd: float) -> Vector2:
	var best := Vector2.INF
	for z: Teil in um(p):
		var e := p - z.m; var n := Vector2(-z.x.y, z.x.x); var q := z.m + z.x * clampf(e.dot(z.x), -z.hx, z.hx) + n * clampf(e.dot(n), -z.hy, z.hy); var d := q.distance_squared_to(p)
		if d < bd and not _fort(z): bd = d; best = q
	return best
