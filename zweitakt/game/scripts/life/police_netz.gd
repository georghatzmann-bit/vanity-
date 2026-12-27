extends RefCounted
## Strassennetz fuer die Streife: Wegsuche, fahrbare Linien (rechte Spur, runde Kurven) und die Frage "Was macht das Moped da gerade?".
##   weg(von, nach, jagd, meide) -> PackedInt64Array     Kartenknoten; Einbahnstrassen gelten (jagd: Sonderrechte, dazu Feldwege und A8)
##   linie(knoten, jagd) -> Linie                        1-m-Punkte mit Tempolimit, Kruemmung und Haltestellen (Vorfahrt, rechts vor links, Ampel)
##   lage(p, richtung, jagd) -> {a, b, t, d, road, ...}  auf welchem Strassenstueck und in welche Richtung
##   kontext(p, richtung, tempo) -> Dictionary           fuer zulassung.verstoss(): strasse, gehweg, gegenrichtung, limit
const Kram := preload("res://scripts/life/police_kram.gd")
## STRASSE BLEIBT STRASSE (0.2.2): Kombis fahren nur auf richtigen Strassen, auch in der Jagd. Feldwege, Hofzufahrten, Parkplaetze und Gassen gehoeren nicht ins Netz: Dort standen sie im Zaun.
## Nur die Motorradstreife nimmt im Einsatz auch befestigte Feldwege ab 2,5 m Breite, keine Fusswege und Pfade.
const STREIFE := {secondary = 1.0, tertiary = 1.0, residential = 1.3, living_street = 2.0}
const STREIFE_AB := 5.0                          ## m Fahrbahn: so breit muss es auf Streife sein (zwei Autos kommen aneinander vorbei, und jede Ecke geht ohne Bordstein)
const EINBAHN_AB := 3.5                         ## getrennte Arme einer grossen Strasse (vor dem Kreisel an der Nordtangente 4,2 m): Dort kommt keiner entgegen. Mit 5 m war die Moensheimer Strasse fuer die Streife zu, zwei Runden kehrten auf der Strecke um
const JAGD := {secondary = 1.0, tertiary = 1.0, residential = 1.1, living_street = 1.2, service = 1.5, track = 2.2, motorway = 1.0, motorway_link = 1.0, busway = 1.6}
const OEFFENTLICH := {secondary = true, tertiary = true, residential = true, living_street = true, motorway = true, motorway_link = true, busway = true}
static func befahrbar(r: Dictionary, krad := false) -> bool:
	var k := str(r.k); var w := float(r.get("w", 5.0))
	if k == "service": return r.has("n") and w >= 4.0 and not r.has("sv") and not r.get("pr")
	if k == "track": return krad and w >= 2.5 and int(r.get("f", 0)) != 3
	return JAGD.has(k)
const RANG := {motorway = 5, motorway_link = 4, secondary = 4, tertiary = 3, residential = 2, living_street = 1, service = 0, busway = 1, track = 0}

class Linie:
	var ids := PackedInt64Array()              ## Kartenknoten
	var p := PackedVector2Array()              ## alle 1 m
	var v := PackedFloat32Array()              ## Tempolimit m/s
	var k := PackedFloat32Array()              ## Betrag der Kruemmung 1/m
	var id := PackedInt32Array()               ## Nummer des letzten Knotens (Index in ids)
	var halt: Array = []                       ## [[Index, "vorfahrt"|"rvl", Knoten], ...] aufsteigend
	var breite := PackedFloat32Array()         ## halbe Fahrbahnbreite rechts der Linie
	var vj := PackedFloat32Array()             ## Tempo mit Blaulicht m/s: schmale Gasse, Feldweg, breite Strasse
	var knapp := PackedByteArray()             ## 1 = Haus oder Zaun dicht neben der Fahrbahn: in der Kurve langsamer, damit er nicht hinausgetragen wird
	func n() -> int: return p.size()
	func richtung(i: int) -> Vector2: i = clampi(i, 0, p.size() - 2); return (p[i + 1] - p[i]).normalized()
	func punkt(s: float) -> Vector2: var i := clampi(int(s), 0, p.size() - 2); return p[i].lerp(p[i + 1], clampf(s - i, 0.0, 1.0))

var _a_s := AStar2D.new()                      ## Streife
var _a_j := AStar2D.new()                      ## Jagd
var _kante := {}                               ## (a << 24) | b -> Strasse
var _grad := {}                                ## Knoten -> Nachbarn (fuer Autos, ohne Einbahn)
var _orts := {}                                ## Strasse -> innerorts?
var _haus := {}                                ## 64-m-Zelle -> Anzahl Gebaeude
var boden: Node = null
static var _wand := {}                         ## 8-m-Zelle -> Hauskanten [ax, az, bx, bz, ...]

## Hauskanten nahe an Strassen einsortieren (einmal je Spielstart)
static func _waende() -> void:
	for b: Dictionary in Geo.buildings:
		var p: Array = b.p; var n := p.size()
		for i in n:
			var a := Vector2(p[i][0], p[i][1]); var e := Vector2(p[(i + 1) % n][0], p[(i + 1) % n][1])
			var lo := ((a.min(e) - Vector2(2.4, 2.4)) / 8.0).floor(); var hi := ((a.max(e) + Vector2(2.4, 2.4)) / 8.0).floor()
			for z in range(int(lo.y), int(hi.y) + 1): for x in range(int(lo.x), int(hi.x) + 1):
				var c := Vector2i(x, z)
				if not _wand.has(c): _wand[c] = PackedFloat32Array()
				_wand[c].append_array(PackedFloat32Array([a.x, a.y, e.x, e.y]))
	for i in range(0, ENGSTELLEN.size(), 2):
		var q := Vector2(ENGSTELLEN[i], ENGSTELLEN[i + 1]); var lo := ((q - Vector2(2.4, 2.4)) / 8.0).floor(); var hi := ((q + Vector2(2.4, 2.4)) / 8.0).floor()
		for z in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var c := Vector2i(x, z)
				if not _wand.has(c): _wand[c] = PackedFloat32Array()
				_wand[c].append_array(PackedFloat32Array([q.x, q.y, q.x, q.y]))

## GEBAUTE ENGSTELLEN: Hier steht im Spiel eine Hausecke, Treppe oder ein Vordach auf der Fahrbahn, die Karte weiss davon nichts (gemessen alle 50 cm auf 28 km Strasse mit dev/polizei_engstellen.gd). Die Linie weicht ihnen aus wie einer Wand [x, z, x, z, ...]
const ENGSTELLEN := [-812, 719, -811.5, 719, -811.5, 726.5, -811.5, 727, -811.5, 728, -811, 719, -811, 721, -811, 721.5, -811, 722, -801.5, 514, -801, 514, -800.5, 514, -800, 514, -800, 514.5, -799.5, 517.5, -799.5, 518, -799.5, 518.5, -799, 521.5, -799, 522, -691, 706, -691, 706.5, -688.5, 707, -688, 707, -685, 707.5, -684.5, 707.5, -684, 707.5, -683, 706.5, -683, 707, -681.5, 496, -680.5, 496.5, -679.5, 497, -678.5, 497.5, -677.5, 498, -664, 504.5, -594.5, 795, -594.5, 795.5, -594.5, 796, -594, 791, -594, 791.5, -593.5, 791, -592.5, 775.5, -592.5, 776, -592.5, 776.5, -592, 771.5, -592, 772, -592, 772.5, -591.5, 768, -591, 768, -590.5, 768, -589, 754, -589, 754.5, -588.5, 751, -588.5, 751.5, -588, 748, -588, 748.5, -547, 620.5, -534.5, 625, -461.5, 823, -459.5, 823.5, -459, 823.5, -356.5, 1172, -300.5, 889, -300, 889.5, -299.5, 889.5, -299, 889.5, -295.5, 890, -295, 890, -294.5, 890, -293, 889, -293, 889.5, -291.5, 890.5, -291, 890.5, -290.5, 890.5, -287, 891, -286.5, 891, -286, 891, -262.5, 693, -262, 693, -258.5, 693.5, -258, 693.5, -257.5, 693.5, -254.5, 694, -254, 694, -253.5, 694, -250, 694.5, -249.5, 694.5, -249, 694.5, -246, 695, -245.5, 695, -188, 946.5, -188, 947, -187.5, 943.5, -187.5, 944, -142, 1043.5, -141.5, 1044, -141, 1044.5, -140.5, 1045, -140, 1045.5, -139.5, 1046, -139, 1046.5, -138.5, 1039.5, -138.5, 1047, -138, 1040, -138, 1047.5, -137.5, 1048, -137, 1048.5, -135, 1044, -134.5, 1044.5, -134, 1045, -129.5, 554.5, -129, 556, -128.5, 557.5, -128.5, 558, -128, 559.5, -127.5, 561, -127, 562.5, -126.5, 564, -119, 581, -118.5, 1039.5, -112, 998, -111.5, 996, -111, 994, -109.5, 987, -106.5, 996, -92.5, 1008.5, -92, 1008.5, -91.5, 1008.5, -91, 1008.5, -90.5, 1008.5, -90, 1008.5, -89.5, 1008.5, -89, 1008.5, -88.5, 1008.5, -88, 1008.5, -86, 1008.5, -65, 808, -65, 808.5, -65, 809, -65, 809.5, -61, 1012.5, -60.5, 1012.5, -58, 1012, -57.5, 1012, -55.5, 1011.5, -55, 1011.5, -52.5, 1011, -52, 1011, -51.5, 1065, -51, 1065, -50, 1010.5, -49.5, 1010.5, -47, 1010, -47, 1064.5, -46.5, 1064.5, -44.5, 1009.5, -44, 981.5, -44, 1009.5, -43.5, 981.5, -42, 1009, -41.5, 1009, -39, 1008.5, -38.5, 1008.5, -36.5, 1008, -36, 1008, -33.5, 856.5, -33.5, 857.5, -33.5, 858, -33.5, 1007.5, -33, 859.5, -33, 1007.5, -30, 1309, -29, 1308.5, -18.5, 909, -18, 927.5, -18, 928, -18, 928.5, 51, 572, 52.5, 574, 60, 584, 61.5, 586, 62, 586.5, 64, 589, 65.5, 591, 66, 591.5, 67.5, 592, 68, 594, 84.5, 1234, 85, 1233.5, 86.5, 1234.5, 87, 1235, 117.5, 654.5, 118, 655, 118.5, 655.5, 119, 656, 121, 657.5, 122, 658.5, 122.5, 656.5, 122.5, 658.5, 123, 657, 123, 658, 217.5, 1157.5, 218.5, 1157, 219.5, 1156.5, 220.5, 1156, 221.5, 1155.5, 424, 955.5, 425, 955.5, 426.5, 955, 427.5, 954.5, 430, 953.5, 431.5, 952, 431.5, 952.5, 431.5, 953, 432.5, 952.5, 434, 952, 435, 951.5, 436.5, 951, 437.5, 950.5, 439, 950, 440, 949.5, 441.5, 949, 442.5, 948.5, 443.5, 946.5, 444, 947, 444, 947.5, 444, 948, 445, 947.5, 446.5, 947, 447.5, 946.5, 449, 946, 450, 945.5, 451.5, 943.5, 451.5, 945, 452, 944.5, 824.5, 644]
## VERBAUT: Hier ist neben Haus oder Zaun kein Platz mehr fuer einen Kombi (gemessen mit dev/polizei_engstellen.gd). Diese Stuecke nimmt die Polizei nie, sie faehrt aussen herum
const VERBAUT := [Vector2(121.5, 657), Vector2(69.5, 596.5), Vector2(-284, 891), Vector2(-292, 890), Vector2(-300, 889.5), Vector2(-64, 815), Vector2(154, 1218), Vector2(-596, 793), Vector2(-592, 780), Vector2(-591, 767), Vector2(-590, 755), Vector2(-588, 747), Vector2(-808.5, 741), Vector2(453, 943.5), Vector2(446, 947), Vector2(438.5, 950.5)]
static func _verbaut(a: int, b: int) -> bool:
	var m := (Geo.node_pos(a) + Geo.node_pos(b)) * 0.5; var weit := Geo.node_pos(a).distance_to(m) + 12.0
	for q: Vector2 in VERBAUT:
		if absf(q.x - m.x) > weit or absf(q.y - m.y) > weit: continue
		var l := stueck(a, b)
		for i in l.size() - 1:
			if Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1]).distance_to(q) < 2.6: return true
	return false

## Naechster Punkt einer Hauswand (hoechstens etwa 2,4 m weit), sonst INF
static func _wand_bei(p: Vector2) -> Vector2:
	var l: PackedFloat32Array = _wand.get(Vector2i((p / 8.0).floor()), PackedFloat32Array()); var best := Vector2.INF; var bd := 5.8
	for i in range(0, l.size(), 4):
		var q := Geometry2D.get_closest_point_to_segment(p, Vector2(l[i], l[i + 1]), Vector2(l[i + 2], l[i + 3])); var d := q.distance_squared_to(p)
		if d < bd: bd = d; best = q
	var kl := Kram.naechst(p, minf(bd, 2.1)); return kl if kl != Vector2.INF else best

var pfade := false
func _init(mit_pfaden := false) -> void:
	pfade = mit_pfaden
	if _wand.is_empty(): _waende()
	if _bogen.is_empty(): _boegen()
	for b: Dictionary in Geo.buildings:
		var c := Vector2i(floori(float(b.c[0]) / 64.0), floori(float(b.c[1]) / 64.0)); _haus[c] = int(_haus.get(c, 0)) + 1
	for ri in Geo.map.roads.size():
		var r: Dictionary = Geo.map.roads[ri]; var k := str(r.k); var s := _streife_darf(r)
		if not befahrbar(r, pfade): continue
		var wert := float(JAGD.get(k, 2.0)); _flaeche(r)
		var o := int(r.get("o", 0)) if r.get("o") != null else 0; var p: Array = r.p
		for i in p.size(): 
			var id := int(p[i]); var q := Geo.node_pos(id)
			if not _a_j.has_point(id): _a_j.add_point(id, q, wert)
			else: _a_j.set_point_weight_scale(id, minf(_a_j.get_point_weight_scale(id), wert))
			if s:
				if not _a_s.has_point(id): _a_s.add_point(id, q, float(STREIFE[k]))
				else: _a_s.set_point_weight_scale(id, minf(_a_s.get_point_weight_scale(id), float(STREIFE[k])))
		var autobahn := k.begins_with("motorway")
		for i in p.size() - 1:
			var a := int(p[i]); var b := int(p[i + 1])
			if a == b or k in ["service", "track"] and _durchs_haus(Geo.node_pos(a), Geo.node_pos(b)) or _verbaut(a, b): continue
			_kante[(a << 24) | b] = ri; _kante[(b << 24) | a] = ri
			if o == 0:
				_a_j.connect_points(a, b, true)
				if s: _a_s.connect_points(a, b, true)
			else:
				var x := a if o > 0 else b; var y := b if o > 0 else a
				_a_j.connect_points(x, y, false)
				if s: _a_s.connect_points(x, y, false)
				# Sonderrechte: kurze Einbahnstrassen im Ort duerfen sie auch andersherum, Kreisel und Autobahn nicht
				if not autobahn and not r.get("j") and k in ["residential", "service", "living_street"]: _a_j.connect_points(y, x, false)
			if s or k != "track":
				for q: Array in [[a, b], [b, a]]:
					if not _grad.has(q[0]): _grad[q[0]] = PackedInt64Array()
					if not q[1] in _grad[q[0]]: _grad[q[0]].append(q[1])
	for n: AStar2D in [_a_j, _a_s]: _inseln(n)

## Ecken, zu denen kein Weg fuehrt (hinter einem verbauten Stueck, abgeschnittene Karte), sind kein Ziel: Die Streife faehrt so nah heran, wie es geht
func _inseln(n: AStar2D) -> void:
	if n.get_point_count() == 0: return
	var st := PackedInt64Array([n.get_closest_point(Vector2(15, 975))]); var da := {st[0]: true}
	while st.size():
		var x := st[-1]; st.resize(st.size() - 1)
		for y in n.get_point_connections(x):
			if not da.has(y): da[y] = true; st.append(y)
	for x in n.get_point_ids():
		if not da.has(x): n.set_point_disabled(x)

## Hier kommt keiner durch (Mauer, Poller, Haus): fuer den Rest des Spiels aus dem Netz nehmen
var _zu_n := {}
func dicht(a: int, b: int) -> void:
	var ra := int(RANG.get(str(strasse(a, b).get("k", "")), 0)); var ks := (mini(a, b) << 24) | maxi(a, b); _zu_n[ks] = int(_zu_n.get(ks, 0)) + 1
	if ra >= 3 or ra == 2 and _zu_n[ks] < 2: return                       # richtige Strassen sind nie zu, da stand er nur ungeschickt. Wohnstrassen erst beim zweiten Mal
	for n: AStar2D in [_a_j, _a_s]: if n.has_point(a) and n.has_point(b): n.disconnect_points(a, b)
	if _grad.has(a): _grad[a] = _ohne(_grad[a], b)
	if _grad.has(b): _grad[b] = _ohne(_grad[b], a)
static func _ohne(l: PackedInt64Array, x: int) -> PackedInt64Array:
	var i := l.find(x); if i >= 0: l.remove_at(i)
	return l
## Fuehrt das Stueck durch eine Hauswand? (Hausdurchfahrt, Gang, Parkdeck: zu eng fuer den Kombi)
static func _durchs_haus(a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / 6.0)); var alt := Vector2i(1 << 20, 0)
	for i in n + 1:
		var c := Vector2i((a.lerp(b, float(i) / n) / 8.0).floor()); if c == alt or not _wand.has(c): continue
		alt = c; var l: PackedFloat32Array = _wand[c]
		for j in range(0, l.size(), 4): if Geometry2D.segment_intersects_segment(a, b, Vector2(l[j], l[j + 1]), Vector2(l[j + 2], l[j + 3])) != null: return true
	return false

func _streife_darf(r: Dictionary) -> bool:
	return STREIFE.has(str(r.k)) and not r.get("pr") and float(r.w) >= (EINBAHN_AB if r.get("o") and str(r.k) in ["secondary", "tertiary"] else STREIFE_AB)

# ================================================================ Fahrbahn: Steht ein Rad drauf?
var _fb := {}                                  ## 16-m-Zelle -> Strassenstuecke [ax, az, dx, dz, 1 / Laenge^2, halbe Breite, ...]
const FB := 16.0
func _flaeche(r: Dictionary) -> void:
	var hb := float(r.get("w", 5.0)) * 0.5; var p: Array = r.p; var rz := Vector2(hb + 3.5, hb + 3.5)
	for i in p.size() - 1:
		var st := stueck(int(p[i]), int(p[i + 1]))
		for j in st.size() - 1:
			var a := st[j]; var e := st[j + 1]; var d := e - a
			if d.length_squared() < 0.003: continue
			var c0 := ((a.min(e) - rz) / FB).floor(); var c1 := ((a.max(e) + rz) / FB).floor(); var t := PackedFloat32Array([a.x, a.y, d.x, d.y, 1.0 / d.length_squared(), hb])
			for z in range(int(c0.y), int(c1.y) + 1):
				for x in range(int(c0.x), int(c1.x) + 1):
					var c := Vector2i(x, z); var m := Vector2(x + 0.5, z + 0.5) * FB
					if Geometry2D.get_closest_point_to_segment(m, a, e).distance_to(m) > hb + 3.5 + FB * 0.71: continue
					if not _fb.has(c): _fb[c] = PackedFloat32Array()
					_fb[c].append_array(t)
## GEBAUTE MITTE: Die Fahrbahn ist in Kurven rund gebaut, die Rohpunkte der Karte liegen dort bis 8 m daneben (data/strassen_linie.json aus tools/bake_linie.py). Ohne sie fuhr die Streife im Adlerweg, Uhuweg, Falkenweg ... durch die Zaeune
static var _bogen := {}                        ## (kleiner Knoten << 24) | grosser -> Punkte dazwischen
static func _boegen() -> void:
	var roh: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/strassen_linie.json")) if FileAccess.file_exists("res://data/strassen_linie.json") else {}
	for k: String in roh if roh is Dictionary else {}:
		var z: Array = roh[k]; var l := PackedVector2Array(); for i in range(0, z.size() - 1, 2): l.append(Vector2(z[i], z[i + 1]))
		_bogen[(int(k.get_slice(",", 0)) << 24) | int(k.get_slice(",", 1))] = l
## Strassenstueck von Knoten a nach b, beide Enden dabei
static func stueck(a: int, b: int) -> PackedVector2Array:
	var o := PackedVector2Array([Geo.node_pos(a)]); var z: PackedVector2Array = _bogen.get((mini(a, b) << 24) | maxi(a, b), PackedVector2Array())
	if a > b and not z.is_empty(): z = z.duplicate(); z.reverse()
	o.append_array(z); o.append(Geo.node_pos(b)); return o
## Naechster Punkt auf dem Stueck a -> b: [Punkt, Richtung (nicht normiert), Anteil 0..1]
static func _auf(a: int, b: int, p: Vector2) -> Array:
	var pa := Geo.node_pos(a); var pb := Geo.node_pos(b)
	if not _bogen.has((mini(a, b) << 24) | maxi(a, b)):
		var d := pb - pa; var t := clampf((p - pa).dot(d) / maxf(d.length_squared(), 0.0001), 0.0, 1.0); return [pa + d * t, d, t]
	var l := stueck(a, b); var best := INF; var o := [pa, pb - pa, 0.0]; var weg_ := 0.0; var ganz := 0.0; var wo := 0.0
	for i in l.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, l[i], l[i + 1]); var e := q.distance_squared_to(p); var s := l[i].distance_to(l[i + 1])
		if e < best: best = e; o[0] = q; o[1] = l[i + 1] - l[i]; wo = ganz + l[i].distance_to(q)
		ganz += s
	o[2] = wo / maxf(ganz, 0.01); return o
var hin := Vector2.ZERO                        ## von dort nach drueben: naechster Punkt auf der Strassenmitte (nach rand())
## Meter neben der Fahrbahn (negativ = drauf). 9 = weit und breit keine Strasse. An Einmuendungen ist die Ecke rund ausgebaut: Asphalt ohne Bordstein zaehlt dort mit
func rand(q: Vector2) -> float:
	var l: PackedFloat32Array = _fb.get(Vector2i((q / FB).floor()), PackedFloat32Array()); var best := 9.0; hin = q
	for i in range(0, l.size(), 6):
		var a := Vector2(l[i], l[i + 1]); var d := Vector2(l[i + 2], l[i + 3]); var c := a + d * clampf((q - a).dot(d) * l[i + 4], 0.0, 1.0); var x := c.distance_to(q) - l[i + 5]
		if x < best: best = x; hin = c
	if best > 0.0 and best < 2.0 and _ecke(q):
		if boden == null: return 0.0 if best < 1.0 else best          # Pruefstand ohne gebauten Boden: Ecken wie im Spiel rund
		var innen := q + (hin - q).normalized() * (best + 0.3)
		if boden.surface(q.x, q.y) in ["asphalt", "cobble"] and boden.ground_y(q.x, q.y) - boden.ground_y(innen.x, innen.y) < 0.05 + best * 0.06: return 0.0
	return best
var _ecken := {}
func _ecke(q: Vector2) -> bool:
	if _ecken.is_empty():
		for k: int in _grad: if (_grad[k] as PackedInt64Array).size() > 2: var p := Geo.node_pos(k); (_ecken.get_or_add(Vector2i((p / 16.0).floor()), []) as Array).append(p)
	var c := Vector2i((q / 16.0).floor())
	for y in range(-1, 2): for x in range(-1, 2): for p: Vector2 in _ecken.get(c + Vector2i(x, y), []): if p.distance_squared_to(q) < 100.0: return true
	return false

## Zu schmal zum Wenden?
const WENDEN_AB := 4.8
func eng(a: int, b: int) -> bool: return float(strasse(a, b).get("w", 5.0)) < WENDEN_AB
func strasse(a: int, b: int) -> Dictionary: var i := int(_kante.get((a << 24) | b, -1)); return Geo.map.roads[i] if i >= 0 else {}
func innerorts(p: Vector2) -> bool:
	var c := Vector2i((p / 64.0).floor()); var n := 0
	for y in range(-1, 2): for x in range(-1, 2): n += int(_haus.get(c + Vector2i(x, y), 0))
	return n >= 12

## Tempolimit in km/h (0 = keins). Fehlt die Angabe in der Karte, wird sie im Zweifel zugunsten des Fahrers geschaetzt.
func limit(r: Dictionary, p: Vector2) -> float:
	if r.get("v") != null: return float(r.v)
	match str(r.k):
		"motorway": return 0.0
		"motorway_link": return 80.0
		"secondary", "tertiary": return 50.0 if innerorts(p) else 100.0
		"residential": return 50.0
		"living_street": return 20.0
		"service", "busway": return 50.0
	return 0.0

# ================================================================ Wegsuche
func knoten(p: Vector2, jagd := false) -> int: return (_a_j if jagd else _a_s).get_closest_point(p)

func weg(von: int, nach: int, jagd := false, meide := -1) -> PackedInt64Array:
	var a := _a_j if jagd else _a_s
	if not a.has_point(von) or not a.has_point(nach): return PackedInt64Array()
	if von == nach: return PackedInt64Array([von])
	if meide >= 0 and meide != nach and a.has_point(meide):
		a.set_point_disabled(meide, true); var w := a.get_id_path(von, nach); a.set_point_disabled(meide, false)
		if not w.is_empty(): return w
	return a.get_id_path(von, nach)

func laenge(ids: PackedInt64Array) -> float:
	var s := 0.0; for i in ids.size() - 1: s += Geo.node_pos(ids[i]).distance_to(Geo.node_pos(ids[i + 1]))
	return s

## Von b aus weiter geradeaus (gekommen von a), bis mindestens "meter" zusammen sind.
func geradeaus(a: int, b: int, meter: float, jagd := true) -> PackedInt64Array:
	var o := PackedInt64Array(); var ast := _a_j if jagd else _a_s; var s := 0.0
	for _i in 40:
		if s >= meter or not ast.has_point(b): break
		var pb := Geo.node_pos(b); var d := (pb - Geo.node_pos(a)).normalized(); var best := -1; var bw := -0.35; var r0 := strasse(a, b)
		for c in ast.get_point_connections(b):
			if c == a: continue
			var r1 := strasse(b, c); var w := d.dot((Geo.node_pos(c) - pb).normalized()) + (0.25 if r0.get("n", "?") == r1.get("n", "") else 0.0) - (0.4 if str(r1.get("k", "")) in ["service", "track"] and str(r0.get("k", "")) != str(r1.get("k", "")) else 0.0)
			if w > bw: bw = w; best = c
		if best < 0: break
		s += pb.distance_to(Geo.node_pos(best)); o.append(best); a = b; b = best
	return o

## Strassenstueck unter p, moeglichst in Fahrtrichtung. {} wenn keins naeher als weit.
func lage(p: Vector2, ri: Vector2, jagd := true, weit := 14.0, vorige := -1) -> Dictionary:
	var best := {}; var bw := weit + 3.0; var c0 := Vector2i(((p - Vector2(weit, weit)) / 32.0).floor()); var c1 := Vector2i(((p + Vector2(weit, weit)) / 32.0).floor()); var a := _a_j if jagd else _a_s
	for z in range(c0.y, c1.y + 1): for x in range(c0.x, c1.x + 1):
		var cell: PackedInt32Array = Geo._grid.get(Vector2i(x, z), PackedInt32Array())
		for i in range(0, cell.size(), 2):
			var r: Dictionary = Geo.map.roads[cell[i]]; var na := int(r.p[cell[i + 1]]); var nb := int(r.p[cell[i + 1] + 1])
			if na == nb or int(_kante.get((na << 24) | nb, -1)) != cell[i] or not a.has_point(na) or not a.has_point(nb) or not (a.are_points_connected(na, nb, false) or a.are_points_connected(nb, na, false)): continue
			var lo := _auf(na, nb, p); var ab: Vector2 = lo[1]; var l := ab.length()
			if l < 0.05: continue
			var t: float = lo[2]; var d := p.distance_to(lo[0]); var dot := ab.dot(ri) / l
			if d > weit: continue
			var w := maxf(0.0, d - float(r.w) * 0.5) + d * 0.12 + (1.0 - absf(dot)) * 1.6 - (1.2 if cell[i] == vorige else 0.0)
			var vor := dot >= 0.0
			if not a.are_points_connected(na if vor else nb, nb if vor else na, false): vor = not vor; w += 1.5
			if w < bw: bw = w; best = {a = na if vor else nb, b = nb if vor else na, t = t if vor else 1.0 - t, d = d, road = cell[i], pos = lo[0], dir = (ab if vor else -ab) / l, w = float(r.w)}
	return best

# ================================================================ Fahrlinie
static func _rechts(r: Dictionary) -> float:
	var w := float(r.get("w", 5.0))
	if r.get("o") or w < 3.7: return 0.0
	return maxf(0.0, minf(w * 0.25 if w < 9.0 else w * 0.5 - 1.9, w * 0.5 - 1.12))

func linie(ids: PackedInt64Array, jagd := false) -> Linie:
	var l := Linie.new(); var kn: Array[Vector2] = []; var n: Array[int] = []        # Ortsfolge ohne Doppelpunkte
	for i in ids.size():
		var p := Geo.node_pos(ids[i])
		if kn.size() and kn[-1].distance_to(p) < 0.12: continue
		kn.append(p); n.append(ids[i])
	if kn.size() < 2: return l
	var mk := kn.size(); var st: Array[Dictionary] = []; var q: Array[Vector2] = [kn[0]]; var von := PackedInt32Array()      # q = gebaute Mitte mit allen Bogenpunkten, von = zu welchem Stueck (Knotenpaar) sie gehoert
	for i in mk - 1:
		var r := strasse(n[i], n[i + 1])
		if r.is_empty() and i > 0: r = st[i - 1]
		st.append(r); var x := stueck(n[i], n[i + 1])
		for j in range(1, x.size()): if x[j].distance_to(q[-1]) > 0.3 or j == x.size() - 1 and x[j].distance_to(q[-1]) > 0.02: q.append(x[j]); von.append(i)
	var m := q.size(); var d: Array[Vector2] = []; var o: Array[float] = []
	for i in m - 1: d.append((q[i + 1] - q[i]).normalized()); o.append(_rechts(st[von[i]]))
	# versetzte Eckpunkte (Schnitt der versetzten Geraden)
	var e: Array[Vector2] = []
	for i in m:
		if i == 0: e.append(q[0] + Vector2(-d[0].y, d[0].x) * o[0]); continue
		if i == m - 1: e.append(q[i] + Vector2(-d[i - 1].y, d[i - 1].x) * o[i - 1]); continue
		var a := Vector2(-d[i - 1].y, d[i - 1].x) * o[i - 1]; var b := Vector2(-d[i].y, d[i].x) * o[i]; var c := d[i - 1].cross(d[i])
		if absf(c) < 0.2: e.append(q[i] + (a + b) * 0.5)
		else: e.append(q[i] + a + d[i - 1] * clampf((b - a).cross(d[i]) / c, -5.0, 5.0))
	# 1-m-Raster
	var p := PackedVector2Array(); var id := PackedInt32Array(); var rest := 0.0
	for i in m - 1:
		var s := e[i].distance_to(e[i + 1]); var t := rest
		while t < s: p.append(e[i].lerp(e[i + 1], t / s)); id.append(von[i]); t += 1.0
		rest = t - s
	p.append(e[m - 1]); id.append(mk - 2)
	if p.size() < 4: return l
	# Ecken runden (1 2 1), Enden bleiben fest; enge Ecken bekommen mehr, bis ein Auto herumkommt
	var z := p.size()
	for _r in 7:
		var vor := p[0]
		for i in range(1, z - 1): var x := p[i]; p[i] = (vor + x * 2.0 + p[i + 1]) * 0.25; vor = x
	for _r in 7:
		var eng := PackedInt32Array(); var bis := 0
		for i in range(3, z - 3):
			var u := p[i] - p[i - 3]; var w := p[i + 3] - p[i]; var le := u.length() + w.length()
			if le < 0.4 or absf(u.angle_to(w)) * 2.0 / le > 0.185:
				for x in range(maxi(maxi(1, i - 7), bis), mini(z - 1, i + 8)): eng.append(x); bis = x + 1
		if eng.is_empty(): break
		for _q in 4:
			var alt := p.duplicate()
			for x in eng: p[x] = (alt[x - 1] + alt[x] * 2.0 + alt[x + 1]) * 0.25
	# Engstellen: Abstand zur Hauswand halten, in Kurven innen mehr (das Heck laeuft nach innen)
	var nah := false; var knapp := PackedByteArray(); knapp.resize(z)
	for _r in 3:
		var schub := PackedVector2Array(); schub.resize(z); var da := false
		for i in range(2, z - 2):
			var w := _wand_bei(p[i])
			if w == Vector2.INF: continue
			var weg_ := p[i] - w; var dd := weg_.length(); if dd < 2.0: knapp[i] = 1
			var u := p[i] - p[maxi(0, i - 3)]; var u2 := p[mini(z - 1, i + 3)] - p[i]; var kr := u.angle_to(u2) / 3.0; var innen := signf(u2.cross(w - p[i])) == signf(kr)
			var soll := 1.42 + (minf(1.0, absf(kr) * 4.2) if innen else 0.0)
			if dd < soll and dd > 0.05: schub[i] = weg_ / dd * (soll - dd); da = true
		if not da: break
		nah = true
		for _q in 4:
			var vor := schub[0]
			for i in range(1, z - 1): var x := schub[i]; schub[i] = (vor + x * 2.0 + schub[i + 1]) * .25 if x.length_squared() < .0004 else x * .8 + (vor + schub[i + 1]) * .1; vor = x
		for i in range(1, z - 1): p[i] += schub[i]
	if nah:
		for _r in 2:
			var vor := p[0]
			for i in range(1, z - 1): var x := p[i]; p[i] = (vor + x * 2.0 + p[i + 1]) * 0.25; vor = x
	_auf_fahrbahn(p, nah)
	var v := PackedFloat32Array(); var k := PackedFloat32Array(); var br := PackedFloat32Array(); v.resize(z); k.resize(z); br.resize(z)
	var lim := PackedFloat32Array(); for i in mk - 1: lim.append(limit(st[i], kn[i]) if not st[i].is_empty() else 30.0)
	for i in z:
		var li := lim[id[i]]; v[i] = (li if li > 0.0 else 120.0) / 3.6; br[i] = float(st[id[i]].get("w", 5.0)) * 0.5
		var a := p[maxi(0, i - 3)]; var b := p[mini(z - 1, i + 3)]; var u := p[i] - a; var w := b - p[i]
		k[i] = absf(u.angle_to(w)) / maxf(1.0, (u.length() + w.length()) * 0.5) if u.length_squared() > 0.01 and w.length_squared() > 0.01 else 0.0
	# Haltepunkte an Kreuzungen
	if not jagd: for i in range(1, mk - 1):
		var nb: PackedInt64Array = _grad.get(n[i], PackedInt64Array())
		if nb.size() < 3: continue
		var rein := int(RANG.get(str(st[i - 1].get("k", "")), 1)); var hoch := 0; var quer := false
		for c in nb:
			if c == n[i - 1] or c == n[i + 1]: continue
			var r := strasse(n[i], c); hoch = maxi(hoch, int(RANG.get(str(r.get("k", "")), 0))); quer = quer or (str(r.get("k", "")) in ["residential", "living_street"])
		var raus := int(RANG.get(str(st[i].get("k", "")), 1)); hoch = maxi(hoch, raus)
		var art := ""
		if st[i].get("j") and not st[i - 1].get("j"): art = "vorfahrt"
		elif not st[i - 1].get("j") and hoch > rein: art = "vorfahrt"
		elif rein <= 2 and quer and not st[i - 1].get("o"): art = "rvl"
		if art == "": continue
		var am := id.find(i); if am < 0: continue
		var quer_b := 3.0; for c in nb: if c != n[i - 1]: quer_b = maxf(quer_b, float(strasse(n[i], c).get("w", 5.0)) * 0.5)
		l.halt.append([maxi(1, am - int(quer_b + 1.5)), art, n[i]])
	var tj := PackedFloat32Array(); for i in mk - 1: tj.append(jagdtempo(st[i]))
	var vj := PackedFloat32Array(); vj.resize(z); for i in z: vj[i] = tj[id[i]]
	l.ids = PackedInt64Array(n); l.p = p; l.v = v; l.k = k; l.id = id; l.breite = br; l.vj = vj; l.knapp = knapp; return l

## Beim Runden und an Engstellen rutscht die Linie leicht ueber den Bordstein: dorthin zurueck, wo alle vier Raeder Fahrbahn haben
func _auf_fahrbahn(p: PackedVector2Array, alle: bool) -> void:
	var z := p.size(); var wo := PackedInt32Array()
	for i in range(3, z - 3):
		if alle or absf((p[i] - p[i - 3]).angle_to(p[i + 3] - p[i])) > 0.06:
			for x in range(maxi(2, i - 3), mini(z - 2, i + 4)): if wo.is_empty() or wo[-1] < x: wo.append(x)
	for _r in 3:
		var schub := PackedVector2Array(); schub.resize(z); var da := false
		for i in wo:
			var r := (p[mini(z - 1, i + 2)] - p[maxi(0, i - 2)]).normalized(); var n := Vector2(-r.y, r.x) * 0.95; var su := Vector2.ZERO
			for x: Vector2 in [r * 1.4 + n, r * 1.4 - n, r * -1.4 + n, r * -1.4 - n]:
				var e := rand(p[i] + x); if e > 0.0 and e < 6.0 and e > su.length(): su = (hin - p[i] - x).normalized() * (e + 0.06)
			if su != Vector2.ZERO: schub[i] = su; da = true
		if not da: return
		for _q in 3:
			var vor := schub[0]
			for i in range(1, z - 1): var x := schub[i]; schub[i] = (vor + x * 2.0 + schub[i + 1]) * .25 if x.length_squared() < .0004 else x * .84 + (vor + schub[i + 1]) * .08; vor = x
		for i in range(1, z - 1): p[i] += schub[i]

## So schnell faehrt ein Kombi mit Blaulicht hier hoechstens (dazu kommen Kurven und das Hoechsttempo der Haerte)
static func jagdtempo(r: Dictionary) -> float:
	var w := float(r.get("w", 5.0))
	match str(r.get("k", "")):
		"track": return 10.0 if w >= 3.0 else 8.0
		"service", "living_street": return 8.5 if w < 3.4 else 12.0
		"residential": return 10.5 if w < 3.8 else 15.0 if w < 4.8 else 18.5          # bis 0.2.2 9 / 13 / 17: Damit fiel die Streife in jeder Wohnstrasse hinter ein Moped mit 50 zurueck. Kurven, Kreuzungen und Sicht bremsen sie weiter
		"busway": return 14.0
		"footway", "path", "steps": return 5.4
	return 45.0
## Linie um "m" Meter am Ende kuerzen (vor einer Kreuzung stehen bleiben)
static func stutze(l: Linie, m: int) -> Linie:
	var n := l.n() - m
	if m <= 0 or n < 6: return l
	l.p = l.p.slice(0, n); l.v = l.v.slice(0, n); l.k = l.k.slice(0, n); l.id = l.id.slice(0, n); l.breite = l.breite.slice(0, n); l.vj = l.vj.slice(0, n); return l

# ================================================================ Was macht das Moped da?
func _y(x: float, z: float) -> float: return boden.ground_y(x, z) if boden else Geo.height(x, z)
func hoehe(q: Vector2, nahe: float) -> float: return boden.ground_y(q.x, q.y, nahe + 1.0) if boden else Geo.height(q.x, q.y)      ## nahe = eigene Hoehe (Bruecke/Unterfuehrung)

## strasse: auf oeffentlicher Fahrbahn · gehweg: auf erhoehtem Gehweg oder Fussweg im Ort · gegenrichtung: Einbahn/Kreisel falsch herum · limit km/h
func kontext(p: Vector2, ri: Vector2) -> Dictionary:
	var o := {strasse = false, gehweg = false, gegenrichtung = false, limit = 0.0, art = "", name = "", feld = false}
	var c0 := Vector2i(((p - Vector2(14, 14)) / 32.0).floor()); var c1 := Vector2i(((p + Vector2(14, 14)) / 32.0).floor()); var ld := 99.0; var li := 0.0; var falsch := false; var richtig := false; var rand := {}; var rd := 99.0; var fuss := 99.0; var auto := 99.0; var feld := 99.0
	for z in range(c0.y, c1.y + 1): for x in range(c0.x, c1.x + 1):
		var cell: PackedInt32Array = Geo._grid.get(Vector2i(x, z), PackedInt32Array())
		for i in range(0, cell.size(), 2):
			var r: Dictionary = Geo.map.roads[cell[i]]; var lo := _auf(int(r.p[cell[i + 1]]), int(r.p[cell[i + 1] + 1]), p); var ab: Vector2 = lo[1]
			if ab.length_squared() < 0.003: continue
			var q: Vector2 = lo[0]; var a := q - ab * 0.5; var b := q + ab * 0.5; var d := p.distance_to(q); var k := str(r.k); var ex := d - float(r.w) * 0.5
			if k in ["footway", "path"]:
				if k == "footway": fuss = minf(fuss, ex)
				continue
			if k == "track": feld = minf(feld, ex); continue
			if k == "steps": continue
			auto = minf(auto, ex)
			var oeff: bool = OEFFENTLICH.has(k) or (k == "service" and r.has("n") and not r.has("sv"))
			if not oeff: continue
			if ex < 2.5:
				var lv := limit(r, p); li = maxf(li, 999.0 if lv <= 0.0 else lv)            # an Uebergaengen gilt das hoehere Limit
			if ex < 0.45:
				if ex < ld: ld = ex; o.art = k; o.name = str(r.get("n", r.get("r", "")))
				var w := int(r.get("o", 0)) if r.get("o") != null else 0
				if w == 0: richtig = true
				elif absf(ri.length_squared() - 1.0) < 0.1:
					var dot := ab.normalized().dot(ri) * float(w)
					if dot < -0.7 and ex < -0.5: falsch = true
					elif dot > -0.3: richtig = true
			elif ex < rd and OEFFENTLICH.has(k) and not k.begins_with("motorway"): rd = ex; rand = {r = r, a = a, b = b, q = q}
	o.strasse = ld < 0.45; o.limit = 0.0 if li >= 999.0 or not o.strasse else li; o.gegenrichtung = o.strasse and falsch and not richtig
	o.feld = not o.strasse and feld < 1.0
	if not o.strasse and not o.feld and auto > 0.4 and innerorts(p):
		if not rand.is_empty() and rd < 2.1:
			var r: Dictionary = rand.r; var s: Variant = r.get("s"); var links: bool = ((rand.b as Vector2) - (rand.a as Vector2)).cross(p - (rand.a as Vector2)) < 0.0
			var da: bool = float(r.w) >= 4.2 and str(r.k) != "living_street" if s == null else (int(s) & (1 if links else 2)) != 0
			# nur wo er wirklich erhoeht ist: Einfahrten und Querungen sind abgesenkt
			var innen: Vector2 = rand.q + (p - (rand.q as Vector2)).normalized() * (float(r.w) * 0.5 - 0.5)
			o.gehweg = da and (boden == null or _y(p.x, p.y) - _y(innen.x, innen.y) > 0.075)
		elif fuss < -0.1: o.gehweg = true
	return o
