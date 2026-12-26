extends RefCounted
## Wegsuche ueber das echte Strassennetz (A* in C++ ueber AStar2D, Ergebnisse gemerkt) und Haltepunkte vor Haeusern.
##
##   route(von, nach) -> {ok, m, sek, pts: PackedVector2Array}   m = echte Fahrstrecke, sek = geschaetzte Fahrzeit mit normalem Moped
##   naechste(p, max_d) -> wie Geo.road_near, aber auf der gebauten Mitte (auch in Kurven) und nur befahrbare Strassen, die vom Marktplatz hin UND zurueck erreichbar sind
##   kante(u, v) / teil(strasse, teil)      gebaute Mitte zwischen zwei Knoten
##   halt(p) -> {ort, haus, dir, name}      Haltepunkt am Fahrbahnrand vor einem Haus/Ort (nie Autobahn, nie Fussweg)
##   tuer(p, von) -> Vector2                Punkt vor der Hauswand auf der Strassenseite
##   gerade(von, nach, laenge) -> PackedVector2Array            Kurve fuer Rennen, in gleichen Schritten
## Alles statisch und zwischengespeichert; der Netzaufbau dauert einmalig ~40 ms.

## Klasse -> [Tempo m/s fuer die Zeitschaetzung, Umwegfaktor der Suche]
const KLASSE := {secondary = [13.2, 1.0], tertiary = [13.2, 1.0], residential = [9.6, 1.25], living_street = [5.6, 2.0], service = [6.4, 1.9], track = [7.4, 2.1]}
const MARKT := Vector2(15, 975)
## Hier steht im Spiel eine Hauswand oder ein Zaun auf dem Weg (ganzes Netz abgetastet). Keine Weglinie fuehrt dort durch: Ziele davor und dahinter gehen nur von ihrer Seite
const ZUGEBAUT: Array[Vector2] = [Vector2(598, -1179), Vector2(-57, -1304), Vector2(-98, -1458), Vector2(-504, 413), Vector2(-236, 347), Vector2(-503, 800), Vector2(419, -1236), Vector2(-809.8, 742)]
static func _zu(u: int, v: int) -> bool:
	var l := kante(u, v); var a := l[0]; var b := l[-1]
	for z: Vector2 in ZUGEBAUT:
		if Geometry2D.get_closest_point_to_segment(z, a, b).distance_to(z) > 12.0: continue
		var bd := 1e9; var t := 0.0
		for k in l.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(z, l[k], l[k + 1]); var d := q.distance_to(z); if d < bd: bd = d; t = k + l[k].distance_to(q) / maxf(l[k].distance_to(l[k + 1]), .01)
		if bd < 1.8 or Geometry2D.get_closest_point_to_segment(z, a, b).distance_to(z) < 1.8: _sperre[Vector2i(u, v)] = t; _sperre[Vector2i(v, u)] = l.size() - 1 - t; return true
	return false
## 0 = Strassenteil ist frei, -1 / 1 = die Stelle liegt vor / hinter der zugebauten Stelle
static func _seite(q: Dictionary) -> int:
	var r: Array = _geo().map.roads[q.road].p; var k := Vector2i(int(r[q.seg]), int(r[q.seg + 1])); if not _sperre.has(k): return 0
	return -1 if float(q.t) < float(_sperre[k]) else 1

static var _a: AStar2D
static var _kante := {}                 ## (kleiner Knoten << 20 | grosser) -> Strassenindex
static var _gut := {}                   ## Knoten im zusammenhaengenden Netz
static var _merk := {}
static var _merk_folge: Array = []
static var _haus_gitter := {}
static var _sperre := {}                ## zugebauter Strassenteil (von, nach) -> wo er zu ist, Nummer im Bogen + Anteil
static var _bogen := {}                 ## Kante -> Zwischenpunkte vom kleinen zum grossen Knoten (data/strassen_linie.json aus tools/bake_linie.py). Die Fahrbahn ist in Kurven rund gebaut, die Rohpunkte der Karte liegen dort bis 8 m daneben
static var _stueck := PackedVector2Array(); static var _st_wo := PackedInt32Array(); static var _gitter := {}      ## fuer naechste(): Anfang und Ende jedes geraden Stuecks, [Strasse, Teil, Nummer im Bogen], 32-m-Zellen

static func _geo() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Geo")

static func erlaubt(r: Dictionary) -> bool: return KLASSE.has(r.k)
static func _faktor(r: Dictionary) -> float:
	var f: float = KLASSE[r.k][1]
	if r.k == "track": f = [1.7, 1.9, 2.3, 3.0][clampi(int(r.get("f", 0)), 0, 3)]
	return f * (3.0 if int(r.get("pr", 0)) == 1 else 1.0)

static func netz() -> AStar2D:
	if _a != null: return _a
	var g := _geo(); var roads: Array = g.map.roads; var a := AStar2D.new(); a.reserve_space(g.map.nodes.size())
	var roh: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/strassen_linie.json")) if FileAccess.file_exists("res://data/strassen_linie.json") else {}
	for k: String in roh if roh is Dictionary else {}:
		var q: Array = roh[k]; var l := PackedVector2Array(); for i in range(0, q.size() - 1, 2): l.append(Vector2(q[i], q[i + 1]))
		_bogen[(int(k.get_slice(",", 0)) << 20) | int(k.get_slice(",", 1))] = l
	var vor := {}; var rueck := {}; var gew := {}
	for ri in roads.size():
		var r: Dictionary = roads[ri]
		if not KLASSE.has(r.k): continue
		var f := _faktor(r); var p: Array = r.p; var o := int(r.get("o", 0))
		for i in p.size(): gew[int(p[i])] = minf(gew.get(int(p[i]), 99.0), f)
		for i in p.size() - 1:
			var u := int(p[i]); var v := int(p[i + 1])
			if u == v or _zu(u, v): continue
			_kante[(mini(u, v) << 20) | maxi(u, v)] = ri
			if o >= 0: _an(vor, u, v); _an(rueck, v, u)
			if o <= 0: _an(vor, v, u); _an(rueck, u, v)
	for n: int in gew: a.add_point(n, g.node_pos(n), maxf(gew[n], 0.01))
	for u: int in vor: for v: int in vor[u]: a.connect_points(u, v, false)
	# nur was vom Marktplatz hin und zurueck erreichbar ist
	var start := a.get_closest_point(MARKT); var h := _flut(vor, start); var z := _flut(rueck, start)
	for n: int in h: if z.has(n): _gut[n] = true
	for ri in roads.size():
		if KLASSE.has(roads[ri].k): for i in (roads[ri].p as Array).size() - 1: _ins_gitter(ri, i)
	_a = a; return a

static func _ins_gitter(ri: int, seg: int) -> void:
	var l := teil(ri, seg)
	for k in l.size() - 1:
		var n := _stueck.size(); _stueck.append(l[k]); _stueck.append(l[k + 1]); _st_wo.append_array([ri, seg, k]); var m := int(l[k].distance_to(l[k + 1]) / 16.0) + 1; var alt := Vector2i(99999, 0)
		for i in m + 1:
			var c := Vector2i((l[k].lerp(l[k + 1], float(i) / m) / 32.0).floor()); if c == alt: continue
			alt = c; if not _gitter.has(c): _gitter[c] = PackedInt32Array()
			_gitter[c].append(n)

## Gebaute Mitte von Knoten u nach v, beide Enden dabei
static func kante(u: int, v: int) -> PackedVector2Array:
	var g := _geo(); var o := PackedVector2Array([g.node_pos(u)]); var z: PackedVector2Array = _bogen.get((mini(u, v) << 20) | maxi(u, v), PackedVector2Array())
	if u > v: z = z.duplicate(); z.reverse()
	o.append_array(z); o.append(g.node_pos(v)); return o
static func teil(ri: int, seg: int) -> PackedVector2Array: var p: Array = _geo().map.roads[ri].p; return kante(int(p[seg]), int(p[seg + 1]))

static func _an(d: Dictionary, u: int, v: int) -> void:
	if not d.has(u): d[u] = PackedInt32Array()
	d[u].append(v)
static func _flut(nb: Dictionary, s: int) -> Dictionary:
	var o := {s: true}; var q := [s]; var i := 0
	while i < q.size():
		for v: int in nb.get(q[i], PackedInt32Array()): if not o.has(v): o[v] = true; q.append(v)
		i += 1
	return o

## Strasse gehoert zum befahrbaren, erreichbaren Netz
static func im_netz(ri: int, seg: int) -> bool:
	netz(); var g := _geo(); var r: Dictionary = g.map.roads[ri]
	return KLASSE.has(r.k) and _gut.has(int(r.p[seg])) and _gut.has(int(r.p[seg + 1]))

static func naechste(p: Vector2, max_d := 90.0, oeffentlich := false) -> Dictionary:
	netz(); var roads: Array = _geo().map.roads; var bd := max_d; var b := -1; var bt := 0.0; var bp := Vector2.ZERO; var w := int(ceil(max_d / 32.0)); var c := Vector2i((p / 32.0).floor())
	for dj in range(-w, w + 1):
		for di in range(-w, w + 1):
			for n: int in _gitter.get(c + Vector2i(di, dj), PackedInt32Array()):
				var a := _stueck[n]; var ab := _stueck[n + 1] - a; var l2 := ab.length_squared(); if l2 < .0001: continue
				var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0); var q := a + ab * t; var d := q.distance_to(p); if d >= bd: continue
				var r: Dictionary = roads[_st_wo[n / 2 * 3]]
				if int(r.get("b", 0)) != 0 or int(r.get("t", 0)) != 0 or oeffentlich and (r.k == "track" or int(r.get("pr", 0)) == 1) or not _gut.has(int(r.p[_st_wo[n / 2 * 3 + 1]])) or not _gut.has(int(r.p[_st_wo[n / 2 * 3 + 1] + 1])): continue
				bd = d; b = n; bt = t; bp = q
	if b < 0: return {}
	var ri := _st_wo[b / 2 * 3]; var ro: Dictionary = roads[ri]
	return {road = ri, seg = _st_wo[b / 2 * 3 + 1], k = _st_wo[b / 2 * 3 + 2], t = _st_wo[b / 2 * 3 + 2] + bt, dist = bd, pos = bp, dir = (_stueck[b + 1] - _stueck[b]).normalized(), name = ro.get("n", ro.get("r", ""))}

static func route(von: Vector2, nach: Vector2) -> Dictionary:
	var key := Vector4i(roundi(von.x / 6.0), roundi(von.y / 6.0), roundi(nach.x / 6.0), roundi(nach.y / 6.0))
	if _merk.has(key): return _merk[key]
	var a := netz(); var g := _geo(); var s := naechste(von, 160.0); var e := naechste(nach, 160.0)
	if s.is_empty() or e.is_empty(): return {ok = false, m = von.distance_to(nach) * 1.35, sek = von.distance_to(nach) * 0.16, pts = PackedVector2Array([von, nach])}
	var best := {}; var rs: Dictionary = g.map.roads[s.road]; var re: Dictionary = g.map.roads[e.road]
	if s.road == e.road and s.seg == e.seg and _seite(s) == _seite(e) and (int(rs.get("o", 0)) == 0 or float(e.t) >= float(s.t) == (int(rs.o) > 0)):
		var l := teil(s.road, s.seg); var mitte := l.slice(s.k + 1, e.k + 1) if s.k <= e.k else l.slice(e.k + 1, s.k + 1); if s.k > e.k: mitte.reverse()
		var pts := PackedVector2Array([von, s.pos]); pts.append_array(mitte); pts.append(e.pos); pts.append(nach); best = _messen(pts, PackedFloat32Array(), s.road)
	else:
		for i in _enden(rs, s, true):
			for j in _enden(re, e, false):
				var ids := a.get_id_path(i, j)
				if ids.is_empty(): continue
				var pts := PackedVector2Array([von, s.pos]); pts.append_array(_bis(s, i)); pts.append(g.node_pos(i)); var vs := PackedFloat32Array(); vs.resize(pts.size()); vs.fill(float(KLASSE[rs.k][0]))
				for x in ids.size() - 1:
					var l := kante(ids[x], ids[x + 1]); l.remove_at(0); pts.append_array(l); var vk: float = KLASSE.get(g.map.roads[_kante.get((mini(ids[x], ids[x + 1]) << 20) | maxi(ids[x], ids[x + 1]), s.road)].k, [8.0])[0]; for q in l.size(): vs.append(vk)
				var zu := _bis(e, j); zu.reverse(); pts.append_array(zu); pts.append(e.pos); pts.append(nach); var r := _messen(pts, vs, s.road)
				if best.is_empty() or r.sek < best.sek: best = r
	if best.is_empty(): best = {ok = false, m = von.distance_to(nach) * 1.35, sek = von.distance_to(nach) * 0.16, pts = PackedVector2Array([von, nach])}
	_merk[key] = best; _merk_folge.append(key)
	if _merk_folge.size() > 400: _merk.erase(_merk_folge.pop_front())
	return best

static func _enden(r: Dictionary, q: Dictionary, start: bool) -> Array:
	var u := int(r.p[q.seg]); var v := int(r.p[q.seg + 1]); var o := int(r.get("o", 0))
	var z := _seite(q); var l := [u, v] if o == 0 else ([v] if (o > 0) == start else [u])
	if z != 0: l.erase(v if z < 0 else u)
	return l

## Zwischenpunkte im Bogen von der Stelle q (aus naechste) bis zum Knoten n am Ende dieses Strassenteils
static func _bis(q: Dictionary, n: int) -> PackedVector2Array:
	var l := teil(q.road, q.seg); if int(_geo().map.roads[q.road].p[q.seg + 1]) == n: return l.slice(int(q.k) + 1, l.size() - 1)
	var o := l.slice(1, int(q.k) + 1); o.reverse(); return o

## vs: Tempo je Punkt (fuer das Stueck davor); fehlt es, gilt das letzte weiter
static func _messen(pts: PackedVector2Array, vs: PackedFloat32Array, erste: int) -> Dictionary:
	var g := _geo(); var m := 0.0; var t := 0.0; var out := PackedVector2Array(); var v := 8.0
	if erste >= 0: v = KLASSE.get(g.map.roads[erste].k, [8.0])[0]
	for i in pts.size():
		if out.size() > 0 and out[-1].distance_squared_to(pts[i]) < 0.04: continue
		if out.size() > 0:
			if i < vs.size(): v = vs[i]
			var d := out[-1].distance_to(pts[i]); m += d; t += d / v
			if out.size() > 1: t += clampf(absf((out[-1] - out[-2]).angle_to(pts[i] - out[-1])), 0.0, 2.2) * 0.85
		out.append(pts[i])
	return {ok = true, m = m, sek = t, pts = out}

## Mehrere Halte hintereinander
static func kette(orte: Array) -> Dictionary:
	var m := 0.0; var s := 0.0; var ok := true
	for i in orte.size() - 1: var r := route(orte[i], orte[i + 1]); m += r.m; s += r.sek; ok = ok and r.ok
	return {ok = ok, m = m, sek = s}

## Haltepunkt am Fahrbahnrand auf der Seite des Hauses. {} wenn nichts Passendes in der Naehe ist.
static func halt(p: Vector2, max_d := 60.0, oeffentlich := true) -> Dictionary:
	var r := naechste(p, max_d, oeffentlich)
	if r.is_empty() and oeffentlich: r = naechste(p, max_d, false)
	if r.is_empty(): return {}
	var ro: Dictionary = _geo().map.roads[r.road]; var w := float(ro.get("w", 5.0)); var d: Vector2 = r.dir; var q := Vector2(-d.y, d.x)
	if q.dot(p - r.pos) < 0.0: q = -q
	var aus := maxf(0.0, w * 0.5 - 1.25); while aus > 0.0 and im_haus(r.pos + q * aus, 0.9): aus = maxf(0.0, aus - 0.5)      # steht das Haus dicht an der Fahrbahn: naeher zur Mitte
	var ort: Vector2 = r.pos + q * aus
	return {ort = ort, haus = p, dir = d, name = _name(r, p), breite = w, art = ro.k}

static func _name(r: Dictionary, p: Vector2) -> String:
	var n := str(r.get("name", "")); var g := _geo()
	if n != "" and not n[0].is_valid_int() and not (n.length() < 7 and n.contains(" ") and n[1] == " "): return n
	n = g.road_near(p, 90.0, func(q: Dictionary) -> bool: return q.has("n") and KLASSE.has(q.k)).get("name", "")
	return n if n != "" else "Feldweg"

static func _haeuser(c: Vector2i) -> PackedInt32Array:
	if _haus_gitter.is_empty():
		var bs: Array = _geo().buildings
		for i in bs.size():
			if int(bs[i].f) == 1800: continue      # Bruecken stehen auch in den Hausdaten: darunter und darauf darf man halten
			var k := Vector2i((Vector2(bs[i].c[0], bs[i].c[1]) / 40.0).floor())
			if not _haus_gitter.has(k): _haus_gitter[k] = PackedInt32Array()
			_haus_gitter[k].append(i)
	return _haus_gitter.get(c, PackedInt32Array())

static func umriss(i: int) -> PackedVector2Array:
	var o := PackedVector2Array(); for q: Array in _geo().buildings[i].p: o.append(Vector2(q[0], q[1]))
	return o

static func im_haus(p: Vector2, rand := 0.0) -> bool:
	var c := Vector2i((p / 40.0).floor())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for i in _haeuser(c + Vector2i(dx, dy)):
				var u := umriss(i)
				if Geometry2D.is_point_in_polygon(p, u): return true
				if rand > 0.0:
					for k in u.size(): if Geometry2D.get_closest_point_to_segment(p, u[k], u[(k + 1) % u.size()]).distance_to(p) < rand: return true
	return false

## Punkt 0,7 m vor der Wand, auf der Seite zur Strasse (fuer Zeitungen und Pakete)
static func tuer(haus: Vector2, von: Vector2) -> Vector2:
	var c := Vector2i((haus / 40.0).floor()); var best := Vector2.INF; var bd := INF
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for i in _haeuser(c + Vector2i(dx, dy)):
				var u := umriss(i)
				for k in u.size():
					var h: Variant = Geometry2D.segment_intersects_segment(von, haus + (haus - von).normalized() * 0.5, u[k], u[(k + 1) % u.size()])
					if h != null and von.distance_to(h) < bd: bd = von.distance_to(h); best = h
	if best == Vector2.INF: best = haus
	return best + (von - best).normalized() * 0.7

## Stueck einer Route in gleichmaessigen Schritten (fuer Gegner und Rennlinien)
static func gerade(von: Vector2, nach: Vector2, laenge := 0.0, schritt := 2.0) -> PackedVector2Array:
	return gleich(route(von, nach).pts, schritt, laenge)

static func gleich(pts: PackedVector2Array, schritt := 2.0, laenge := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array(); if pts.size() < 2: return pts
	out.append(pts[0]); var rest := schritt; var ges := 0.0
	for i in pts.size() - 1:
		var a := pts[i]; var b := pts[i + 1]; var L := a.distance_to(b); var s := rest
		while s <= L:
			out.append(a.lerp(b, s / L)); ges += schritt; s += schritt
			if laenge > 0.0 and ges >= laenge: return _glatt(out)
		rest = s - L
	return _glatt(out)

static func _glatt(p: PackedVector2Array) -> PackedVector2Array:
	for k in 3:
		var q := p.duplicate()
		for i in range(1, p.size() - 1): q[i] = p[i] * 0.5 + (p[i - 1] + p[i + 1]) * 0.25
		p = q
	return p

## Hoehe der echten Fahrbahn, falls der Boden geladen ist, sonst Gelaende
static func hoehe(p: Vector2) -> float:
	var ml := Engine.get_main_loop() as SceneTree; var w: Variant = ml.root.get_node("Game").get("world")
	if is_instance_valid(w) and w.get("sys") is Dictionary and w.sys.has("ground") and w.sys.ground.has_method("ground_y"): return w.sys.ground.ground_y(p.x, p.y)
	return _geo().height(p.x, p.y)
