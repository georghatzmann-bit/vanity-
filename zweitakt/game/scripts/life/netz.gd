extends RefCounted
## Fahrspurnetz des Verkehrs (gebacken: tools/bake_life.py). Ein "Teil" ist eine Fahrspur (id < spuren) oder eine Verbindung ueber eine Kreuzung (id >= spuren).
##   naechste_spur(p: Vector2, richtung := Vector2.ZERO, weit := 14.0) -> {id, s, d, pos: Vector2, dir: Vector2, tempo: m/s, name, seite} oder {}
##   route(von: Vector2, nach: Vector2, richtung := Vector2.ZERO) -> PackedInt32Array      Teile in Fahrreihenfolge (Spur, Verbindung, Spur, ...)
##   linie(teile, ab := 0.0, schritt := 2.0) -> PackedVector3Array                       fahrbare Linie mit Hoehe
##   ort(id, s) -> Vector3 · richtung(id, s) -> Vector2 · tempo(id, s) -> float · laenge(id) -> float · weiter(id) -> PackedInt32Array
const ORT := "res://baked/leben/"
var ok := false
var spuren := 0                            ## Anzahl Fahrspuren; Rest = Verbindungen
var teile: Array = []
var l := PackedFloat32Array()              ## Laenge
var bus := {}
var blitzer: Array = []
var wege: Array = []                       ## Gehwege: [[ab, anzahl, art], ...] art 0 Gehweg, 1 Fussweg, 2 Wohnstrasse
var an: Array = []                         ## Anschluesse je Wegende (i = Anfang von Weg i, i + n = Ende)
var gang := PackedVector2Array()
var boden: Node = null
var nx: Array[PackedInt32Array] = []       ## Spur -> Verbindungen
var nach := PackedInt32Array()             ## Verbindung -> Spur (Index id)
var von := PackedInt32Array()
var kf: Array = []                         ## Verbindung -> [[andere, a0, a1, b0, b1, 0|1 ich warte|2 der andere wartet], ...]
var zurueck := PackedFloat32Array()        ## Haltelinie liegt so viele Meter vor dem Spurende
var winkel := PackedFloat32Array()         ## Abbiegewinkel in Grad, + = rechts
var gut := PackedByteArray()               ## 1 = normaler Verkehr faehrt hier
var _f := PackedFloat32Array()
var _o := PackedInt32Array(); var _n := PackedInt32Array(); var _st := PackedFloat32Array()
var _p: Array[PackedVector3Array] = []     ## Punkte mit Hoehe, erst bei Bedarf
var _q: Array[PackedFloat32Array] = []     ## Querneigung (m je m, + = rechts hoeher)
var _gitter := {}                          ## 32-m-Zelle -> PackedInt32Array [id, punkt, ...]
var _stern: AStar2D = null

func laden() -> bool:
	if not FileAccess.file_exists(ORT + "netz.json"): return false
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORT + "netz.json")); var b := FileAccess.get_file_as_bytes(ORT + "netz.bin").to_float32_array()
	spuren = int(j.spuren); teile = j.teile; bus = j.bus; blitzer = j.blitzer; wege = j.wege; an = j.an; var nf := int(j.fahr) * 3; _f = b.slice(0, nf); var g := b.slice(nf); gang.resize(int(j.gang))
	for i in gang.size(): gang[i] = Vector2(g[i * 2], g[i * 2 + 1])
	var z := teile.size(); l.resize(z); nach.resize(z); von.resize(z); winkel.resize(z); zurueck.resize(z); gut.resize(z); _o.resize(z); _n.resize(z); _st.resize(z); _p.resize(z); _q.resize(z); nx.resize(z); kf.resize(z)
	for i in z:
		var t: Dictionary = teile[i]; _o[i] = int(t.o); _n[i] = int(t.n); l[i] = maxf(float(t.l), .01); _st[i] = (_n[i] - 1) / l[i]
		if i < spuren:
			nx[i] = PackedInt32Array(t.nx); gut[i] = int(t.g); nach[i] = -1; von[i] = -1
			for k in range(0, _n[i], 4): _merke(i, k)
			_merke(i, _n[i] - 1)
		else:
			nach[i] = int(t.b); von[i] = int(t.a); winkel[i] = float(t.w); zurueck[i] = float(t.h); gut[i] = 1 if gut[von[i]] else 0
			var q: Array = []
			for c: Array in t.kf: q.append(PackedFloat32Array(c))
			kf[i] = q
	ok = true; return true
func _merke(i: int, k: int) -> void:
	var o := (_o[i] + k) * 3; var c := Vector2i(floori(_f[o] / 32.0), floori(_f[o + 1] / 32.0))
	if not _gitter.has(c): _gitter[c] = PackedInt32Array()
	_gitter[c].append(i); _gitter[c].append(k)

func _hoehe(x: float, z: float) -> float: return boden.ground_y(x, z) if boden else Geo.height(x, z)
## Hoehen eines Teils holen (einmal). Bruecken: Hoehe der Fahrbahn liefert das Bodenmodul.
func _bereit(i: int) -> void:
	var n := _n[i]; var p := PackedVector3Array(); var q := PackedFloat32Array(); p.resize(n); q.resize(n); var o := _o[i] * 3
	for k in n: p[k] = Vector3(_f[o + k * 3], 0, _f[o + k * 3 + 1])
	var unten: bool = i < spuren and not str(teile[i].k).begins_with("motorway")
	for k in n:
		var a := p[maxi(0, k - 1)]; var b := p[mini(n - 1, k + 1)]; var r := Vector2(-(b.z - a.z), b.x - a.x).normalized() * .8; var c := p[k]
		var yr: float; var yl: float
		if boden and c.x > 400.0 and c.x < 540.0 and c.z > -1760.0 and c.z < -1650.0:
			var h := 1.0e9 if not unten and _autobahn(i) else -1.0e9; yr = boden.ground_y(c.x + r.x, c.z + r.y, h); yl = boden.ground_y(c.x - r.x, c.z - r.y, h)
		else: yr = _hoehe(c.x + r.x, c.z + r.y); yl = _hoehe(c.x - r.x, c.z - r.y)
		p[k].y = (yr + yl) * .5; q[k] = (yr - yl) / 1.6
	# kleine Hoehenspruenge glaetten (Federweg der Autos)
	for _r in 2:
		var v := p[0].y
		for k in range(1, n - 1): var y := p[k].y; p[k].y = (v + y * 2.0 + p[k + 1].y) * .25; v = y
	_p[i] = p; _q[i] = q
func _autobahn(i: int) -> bool: return str(teile[i if i < spuren else von[i]].k).begins_with("motorway")

func laenge(i: int) -> float: return l[i]
func ort(i: int, s: float) -> Vector3:
	if _p[i].is_empty(): _bereit(i)
	var u := clampf(s * _st[i], 0.0, _n[i] - 1.001); var k := int(u); return _p[i][k].lerp(_p[i][k + 1], u - k)
func quer(i: int, s: float) -> float: return _q[i][clampi(int(s * _st[i]), 0, _n[i] - 1)] if _q[i].size() else 0.0
func tempo(i: int, s: float) -> float: return _f[(_o[i] + clampi(int(s * _st[i]), 0, _n[i] - 1)) * 3 + 2]
func flach(i: int, k: int) -> Vector2: var o := (_o[i] + clampi(k, 0, _n[i] - 1)) * 3; return Vector2(_f[o], _f[o + 1])
func richtung(i: int, s: float) -> Vector2: var k := clampi(int(s * _st[i]), 0, _n[i] - 2); return (flach(i, k + 1) - flach(i, k)).normalized()
func weiter(i: int) -> PackedInt32Array: return nx[i] if i < spuren else PackedInt32Array([nach[i]])
func art(i: int) -> String: return str(teile[i if i < spuren else von[i]].k)
func strasse(i: int) -> String: return str(teile[i if i < spuren else von[i]].nm)

## Spurpunkte in einem Umkreis: [id, punkt, ...]
func umkreis(p: Vector2, r: float) -> PackedInt32Array:
	var o := PackedInt32Array(); var a := Vector2i(((p - Vector2(r, r)) / 32.0).floor()); var b := Vector2i(((p + Vector2(r, r)) / 32.0).floor())
	for z in range(a.y, b.y + 1): for x in range(a.x, b.x + 1): if _gitter.has(Vector2i(x, z)): o.append_array(_gitter[Vector2i(x, z)])
	return o

func naechste_spur(p: Vector2, ri := Vector2.ZERO, weit := 14.0, nur_verkehr := false) -> Dictionary:
	var c := umkreis(p, weit + 3.0); var best := {}; var bw := 1.0e9
	for i in range(0, c.size(), 2):
		var t := c[i]; var k0 := c[i + 1]
		if nur_verkehr and not gut[t]: continue
		if flach(t, k0).distance_squared_to(p) > (weit + 4.0) * (weit + 4.0): continue
		for k in range(maxi(0, k0 - 4), mini(_n[t] - 1, k0 + 4)):
			var a := flach(t, k); var ab := flach(t, k + 1) - a; var l2 := ab.length_squared()
			if l2 < 1.0e-6: continue
			var u := clampf((p - a).dot(ab) / l2, 0.0, 1.0); var q := a + ab * u; var d := q.distance_to(p); var dr := ab / sqrt(l2); var w := d + (0.0 if ri == Vector2.ZERO else (1.0 - dr.dot(ri)) * 4.0)
			if d <= weit and w < bw: bw = w; best = {id = t, s = (k + u) / _st[t], d = d, pos = q, dir = dr, tempo = _f[(_o[t] + k) * 3 + 2], name = str(teile[t].nm), seite = signf(dr.cross(p - q))}
	return best

func _netzstern() -> void:
	_stern = AStar2D.new(); _stern.reserve_space(spuren)
	for i in spuren: _stern.add_point(i, flach(i, _n[i] / 2), 1.0 if gut[i] and not teile[i].schmal else 1.7)
	for v in range(spuren, teile.size()): if von[v] != nach[v]: _stern.connect_points(von[v], nach[v], false)
func route(a: Vector2, b: Vector2, ri := Vector2.ZERO) -> PackedInt32Array:
	var x := naechste_spur(a, ri, 40.0); var y := naechste_spur(b, Vector2.ZERO, 60.0)
	return PackedInt32Array() if x.is_empty() or y.is_empty() else route_spuren(x.id, y.id)
func route_spuren(a: int, b: int) -> PackedInt32Array:
	if _stern == null: _netzstern()
	var w := _stern.get_id_path(a, b); var o := PackedInt32Array()
	for i in w.size():
		o.append(w[i])
		if i + 1 < w.size(): for v in nx[w[i]]: if nach[v] == w[i + 1]: o.append(v); break
	return o
func linie(ids: PackedInt32Array, ab := 0.0, schritt := 2.0) -> PackedVector3Array:
	var o := PackedVector3Array(); var s := ab
	for i in ids:
		while s < l[i]: o.append(ort(i, s)); s += schritt
		s -= l[i]
	return o
