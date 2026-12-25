extends "res://dev/zeitmesser.gd"
## Messfahrt auf festen Linien, mehrere Runden, mit der ECHTEN Rechenzeit des Hauptfadens (nur Linux, /proc/self/schedstat): stimmt auch auf einem ueberlasteten Rechner.
## [Immer] = Stelle, an der es in jeder Runde haengt; [Laengste] = laengste Bilder mit Schuldigen und dem Nachladen des Bodens davor/danach. Andere Orte: L aendern.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path game --script res://dev/messfahrt.gd -- --menue=0 --vorlauf=0 --fahrt=172 --knoten --kamera --haenger=300
const L := [[Vector2(-60, -190), Vector2(-60, 40)], [Vector2(-60, 40), Vector2(-60, -190)], [Vector2(-175, -75), Vector2(55, -75)], [Vector2(55, -75), Vector2(-175, -75)]]
func _weiter() -> void:
	var l: Array = L[_ziel % L.size()]; print("[Linie] %d Bild %d %s" % [_ziel, _rahmen, l]); _linie.append([_rahmen, _ziel % L.size(), _ziel / L.size()]); _ziel += 1; _pts = PackedVector2Array(); var n := int(l[0].distance_to(l[1]) / 2.0)
	for i in n + 1: _pts.append(l[0].lerp(l[1], float(i) / n))
	_i = 0; _f = 0.0
var _linie := []                         # [Rahmen, Linie, Runde]
var _cpu := 0
var _st := 0
func _fahren(dt: float) -> void:
	super(dt)
	if _faehrt and is_instance_valid(G.player):                    # Messfahrt schiebt durch Hindernisse: Aufstehen soll HIER passieren, nicht am Start (sonst springt die Kamera 1000 m weit und alles laedt neu)
		var b: Node3D = G.player; b.safe_pos = b.global_position; b._hist.clear()
		if b.st.crashed: _st += 1
var _cl := []                            # [Rahmen, CPU ms des Hauptfadens im Bild davor, Ort, Schuld]
func _anfang(art: int, d: float) -> void:
	if art == 0:
		var c := int(FileAccess.open("/proc/self/schedstat", FileAccess.READ).get_line().get_slice(" ", 0))
		if _misst and _cpu > 0: _cl.append([_rahmen, (c - _cpu) * 1e-6, _ort(), _schuld()])
		_cpu = c
	if art == 0:
		var g: Node = main.world.sys.ground if main and main.world and main.world.sys.has("ground") else null
		if g:
			var n := [g._col.size(), g._col_want.size(), g._kol_auf.size(), g._col_queue.size(), g._near.size(), g._want.size()]
			if n != _g_alt and _misst and not _cl.is_empty(): _cl[-1][3] = "Boden[Kol %d, geholt %d, geteilt %d, Reihe %d, nah %d, will %d]->%s  " % (_g_alt + [n]) + _cl[-1][3]
			_g_alt = n
	super(art, d)
var _g_alt := [0, 0, 0, 0, 0, 0]
func _abschnitt(n: String, sek: float) -> void:
	await super(n, sek)
	var erg := {}; var al := PackedFloat32Array()
	for h: Array in _cl:
		al.append(h[1]); var o: PackedStringArray = str(h[2]).trim_prefix("(").trim_suffix(")").split(","); if o.size() < 2: continue
		var li := 0; var ru := 0
		for e: Array in _linie: if h[0] >= e[0]: li = e[1]; ru = e[2]
		var s := int((float(o[1]) if li < 2 else float(o[0])) / 6.0) * 6; var f: Dictionary = erg.get_or_add([li, s], {})
		if h[1] > f.get(ru, [0.0])[0]: f[ru] = [h[1], h[3], h[0]]
	print("[Sturz] Schritte im Sturz: %d" % _st); al.sort(); print("[CPU] Hauptfaden je Bild: Mitte %.1f, 95%% %.1f, 99%% %.1f, laengstes %.1f ms, ueber 16,7 ms: %d von %d" % [al[al.size() / 2], al[int(al.size() * .95)], al[int(al.size() * .99)], al[-1], Array(al).filter(func(x: float) -> bool: return x > 16.7).size(), al.size()])
	var l := []
	for k: Array in erg:
		if erg[k].size() < 3: continue
		var w: Array = erg[k].values().map(func(q: Array) -> float: return q[0]); l.append([w.min(), k, w, erg[k].values()])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for e: Array in l.slice(0, 14): print("[Immer] %5.1f ms  Linie %d bei %5d  %s  | %s | %s" % [e[0], e[1][0], e[1][1], e[2], e[3][1][1], e[3][2][1]])
	_cl.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	for e: Array in _cl.slice(0, 40): print("[Laengste] Bild %d %.1f ms %s  %s" % e)
