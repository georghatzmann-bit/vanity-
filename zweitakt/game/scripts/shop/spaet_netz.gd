extends RefCounted
## WERKSTATT MIT MEHREREN: Jeder faehrt mit seinem eigenen Aufzug in seine eigene Werkstatt und hat dort seine eigene Buehne. So kann keiner den anderen einsperren oder in ihm stehen.
## Die anderen sind trotzdem da: Jeder sagt, was er gerade macht (Nachricht "werkstatt": Zustand aus spaetschicht.gd, bei jedem Wechsel und dann alle 3 s). Wer unten ist, steht bei mir auf einem freien Parkplatz im Keller,
## mit seinem Namen und allem, was er gerade anbaut. Wer im Aufzug ist, ist unsichtbar und durchlaessig. Das Tor oben geht auch bei mir auf, wenn einer hinein- oder herausfaehrt: Dann kann ich gleich hinterher.
## Aufgerufen aus spaetschicht.gd:  takt(dt) · oben() / unten() -> -1 egal, 0 Tor zu, 1 Tor auf · ausfahrt() -> freie Stelle vor dem Tor · leute_unten() -> Zahl
## Die Mitfahrer (net/mitfahrer.gd) bekommen: halle 0 = normal, 1 = nicht zu sehen, 2 = steht auf "lage", 3 = zu sehen, aber durchlaessig; unten = nicht auf der Strasse (Autos bremsen nicht fuer ihn)
const Paket := preload("res://scripts/net/paket.gd")
## Parkplaetze im Rahmen der Kabine: x, z, Drehung, 1 = hinten an der Buehne vorbei. Die ersten drei stehen gut im Bild der Werkstatt-Kamera
const PLATZ: Array[Vector4] = [Vector4(3.0, -5.0, -1.15, 0), Vector4(3.0, -3.75, -1.15, 0), Vector4(3.0, -6.25, -1.15, 0), Vector4(4.3, -10.2, -.12, 1), Vector4(5.6, -10.2, -.12, 1), Vector4(1.75, -10.3, .12, 1), Vector4(.55, -10.3, .12, 1)]
const HIN := 3.4                                 ## Sekunden vom Aufzug zum Parkplatz
const ALT := 11.0                                ## so lange gilt die letzte Meldung
var s: Node3D; var net: Node = null
var stand := {}                                  ## nr -> {z, t, frisch, platz, k, zellen, hinter}
var _mein := -1; var _t := 0.0; var _noch := 0; var _suche := 0.0; var _wege: Array[Curve3D] = []
func _init(werkstatt: Node3D) -> void: s = werkstatt

func takt(dt: float) -> void:
	if not is_instance_valid(net):
		net = null; _suche -= dt; if _suche > 0.0 or not s.is_inside_tree(): return
		_suche = 1.0; net = s.get_tree().get_first_node_in_group("net"); if net == null or not "arten" in net: net = null; return
		net.arten["werkstatt"] = _vom_netz; for q: String in ["player_joined", "wieder"]: net.connect(q, func(_nr: int) -> void: _t = 0.0; _noch = 2)
		net.connect("player_left", vergiss)
	if not net.online or net.players.size() < 2:
		if stand.size(): for nr: int in stand.keys(): vergiss(nr)
		_mein = -1; return
	_t -= dt
	if s.zustand != _mein: _mein = s.zustand; _noch = 2; _melde()
	elif _t <= 0.0 and (_mein != s.Z.ZU or _noch > 0): _noch -= 1; _melde()
	for nr: int in stand: if net.players.has(nr): _stelle(nr, stand[nr], dt)
func _melde() -> void:
	_t = 3.0; var d := {t = "werkstatt", z = _mein}; if net.gastgeber: d.nr = net.ich; net.an_alle(d)
	else: net._an(1, d)
func _vom_netz(von: int, d: Dictionary) -> void:
	var z := int(Paket.zahl(d, "z", 0, s.Z.size() - 1, 0)) if is_instance_valid(s) else 0; if not is_instance_valid(s): return
	if net.gastgeber: net.an_alle({t = "werkstatt", nr = von, z = z}, true, net._pid.get(von, 0))
	else: von = int(Paket.zahl(d, "nr", 1, net.MAX, 0))
	if von != net.ich and net.players.has(von): setze(von, z)
func setze(nr: int, z: int) -> void:
	var Z: Dictionary = s.Z; var e: Dictionary = stand.get_or_add(nr, {z = -1, t = 0.0, frisch = 0.0, platz = -1, k = 0.0, zellen = [], hinter = false}); e.frisch = 0.0; if e.z == z: return
	var alt: int = e.z; e.z = z; e.t = 0.0
	if z in [Z.RAUS_U, Z.DRIN, Z.REIN_U, Z.SCHLUSS_U]:
		if e.platz < 0: e.platz = _frei(); e.k = 0.0 if z == Z.RAUS_U else 1.0
		if alt != Z.RAUS_U and z == Z.DRIN: e.k = 1.0
	else: _platz_weg(e)
func vergiss(nr: int) -> void:
	if not stand.has(nr): return
	_platz_weg(stand[nr]); stand.erase(nr); var k: Variant = net.players[nr].knoten if is_instance_valid(net) and net.players.has(nr) else null; if is_instance_valid(k) and k.has_method("halle_frei"): k.halle_frei(&"spaet"); k.steht(false)
func _platz_weg(e: Dictionary) -> void: _wege_frei(e); e.platz = -1; e.k = 0.0
func _frei() -> int:
	var l := stand.values().map(func(e: Dictionary) -> int: return e.platz); for i in PLATZ.size(): if not l.has(i): return i
	return PLATZ.size() - 1
func leute_unten() -> int: return stand.values().filter(func(e: Dictionary) -> bool: return e.platz >= 0).size()

# ------------------------------------------------------------------ Tore
func _da(nr: int) -> bool: return net.players.has(nr) and not net.players[nr].get("fehlt", false)
## Tor zur Strasse: Wer gerade hinein- oder herausfaehrt, haelt es offen. Faehrt einer hinunter oder hoch, ist es fuer den Moment zu
func oben() -> int:
	var Z: Dictionary = s.Z; var r := -1
	for nr: int in stand:
		var e: Dictionary = stand[nr]; if not _da(nr): continue
		if e.z in [Z.AUF, Z.EIN, Z.AUF_O] or e.z == Z.RAUS and e.t < 14.0: return 1
		if e.z in [Z.SCHLUSS, Z.RUNTER, Z.HOCH] and e.t < 8.0: r = 0
	return r
## Tor im Keller: zu, solange der Aufzug mit einem anderen unterwegs ist
func unten() -> int:
	var Z: Dictionary = s.Z; var r := -1
	for nr: int in stand:
		var e: Dictionary = stand[nr]; if not _da(nr): continue
		if e.z == Z.RAUS_U or e.z == Z.REIN_U: return 1
		if e.z in [Z.RUNTER, Z.SCHLUSS_U, Z.HOCH] and e.t < 8.0: r = 0
	return r
## Kommen mehrere kurz nacheinander hoch, stellt sich jeder woanders hin. Rahmen der Kabine
## an = true: Schnellreise zur Garage. Reisen mehrere im selben Moment, weiss noch keiner vom anderen: Jeder faengt die Suche bei einer anderen Stelle an
func ausfahrt(an := false) -> Vector3:
	var Z: Dictionary = s.Z; var vor := 0; var P := [Vector3(0, 0, 4.7), Vector3(1.5, 0, 5.1), Vector3(-1.5, 0, 5.1), Vector3(0, 0, 7.4), Vector3(1.5, 0, 7.8), Vector3(-1.5, 0, 7.8), Vector3(3.0, 0, 6.2), Vector3(-3.0, 0, 6.2)]; if not is_instance_valid(net) or not net.online: return P[0]
	if an: P = P.slice((net.ich - 1) % P.size()) + P.slice(0, (net.ich - 1) % P.size())
	var orte: Array[Vector3] = []
	for nr: int in net.players:
		var k: Variant = net.players[nr].knoten; if nr == net.ich or not is_instance_valid(k): continue
		var e: Dictionary = stand.get(nr, {}); var z: int = e.get("z", -1); if z in [Z.HOCH, Z.AUF_O] or z == Z.RAUS and e.t < 2.8:
			if nr < net.ich: vor += 1          # noch unterwegs: die kleinere Nummer hat Vortritt
		else: orte.append(s._lok(k.ort()))
	for p: Vector3 in P:
		if orte.any(func(o: Vector3) -> bool: return Vector2(o.x - p.x, o.z - p.z).length() < 1.35) or not _leer(p): continue
		if vor == 0: return p
		vor -= 1
	return P[0]
func _leer(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new(); var x := BoxShape3D.new(); x.size = Vector3(.8, .8, 1.9); q.shape = x; q.collision_mask = 2 | 4 | 32; q.transform = s._welt(p + Vector3(0, .95, 0), s.rahmen.basis); return s.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# ------------------------------------------------------------------ Die anderen hinstellen
func _stelle(nr: int, e: Dictionary, dt: float) -> void:
	var Z: Dictionary = s.Z; e.t += dt; e.frisch += dt; var fehlt: bool = net.players[nr].get("fehlt", false); if fehlt: e.frisch = 0.0
	if e.frisch > ALT and e.z != Z.ZU: setze(nr, Z.ZU)
	var k: Variant = net.players[nr].knoten; if not is_instance_valid(k): return
	var ich_unten: bool = s._haelt and s._soll.origin.y < 0.0; var drunten: bool = e.platz >= 0; var k0: float = e.k; var h := 0; var lx := Transform3D(); var lv := Vector3.ZERO
	if drunten:
		if e.z == Z.REIN_U: e.k = move_toward(e.k, 0.0, dt / HIN) if e.t > 1.9 else e.k
		elif e.z == Z.SCHLUSS_U: e.k = move_toward(e.k, 0.0, dt * 1.5)
		elif e.z == Z.DRIN or e.t > 1.3: e.k = move_toward(e.k, 1.0, dt / HIN)
		var faehrt: bool = e.k < 1.0; h = 2 if ich_unten and not (faehrt and s.zustand != Z.DRIN) else 1          # bin ich selbst im Aufzug, faehrt keiner durch mich hindurch
		var L := lage(e.platz, e.k); lv = (L.origin - lage(e.platz, k0).origin) / maxf(dt, .001); lx = L
		if h == 2: k.steht(e.z == Z.DRIN and e.k >= 1.0); e.hinter = _im_bild(L.origin, e.hinter); if e.hinter: h = 1
		if e.zellen.is_empty() and e.k >= 1.0: _wege_zu(e)
	elif e.z in [Z.RUNTER, Z.HOCH] or ich_unten: h = 1
	elif e.z != Z.ZU and e.z != Z.AUF or s._haelt: h = 3; if s._haelt and absf(s._lok(k.ort()).x) < 1.9 and absf(s._lok(k.ort()).z) < 1.7: h = 1          # steht in derselben Kabine
	if not drunten and h != 1: k.steht(false)
	var kel: bool = drunten or e.z in [Z.RUNTER, Z.HOCH]
	if h != 0 or kel: k.halle_setze(&"spaet", h, lx, lv, kel)
	else: k.halle_frei(&"spaet")
## Steht er der Kamera im Weg (davor oder mitten drin)? Dann kurz ausblenden
func _im_bild(o: Vector3, war: bool) -> bool:
	var c := s.get_viewport().get_camera_3d(); if c == null: return false
	var a := Vector2(c.global_position.x, c.global_position.z); var p := Vector2(o.x, o.z); var g := .25 if war else 0.0; if a.distance_to(p) < 1.55 + g and absf(c.global_position.y - o.y) < 2.6: return true
	var z: Vector3 = s.rahmen * s.BUEHNE; var b := Vector2(z.x, z.z) - a; var w := b.length(); if w < .3: return false
	b /= w; var v := (p - a).dot(b); return v > 0.0 and v < w - .9 and absf((p - a).cross(b)) < 1.0 + g
## k 0 = im Aufzug, 1 = auf dem Parkplatz. Welt
func lage(i: int, k: float) -> Transform3D:
	if _wege.is_empty(): for q: Vector4 in PLATZ: _wege.append(_weg(q))
	var c := _wege[i]; var w := c.get_baked_length(); var x := k * k * (3.0 - 2.0 * k) * w; var p := c.sample_baked(x, true); var a := c.sample_baked(maxf(x - .12, 0.0), true); var b := c.sample_baked(minf(x + .12, w), true); var d := (b - a).normalized()
	return s._welt(p + Vector3(0, .004, 0), s.rahmen.basis * Basis(Vector3.UP, atan2(-d.x, -d.z)), true)
static func _weg(q: Vector4) -> Curve3D:
	var c := Curve3D.new(); c.bake_interval = .05; var z := Vector3(q.x, 0, q.y); var d := Vector3(-sin(q.z), 0, -cos(q.z)); c.add_point(Vector3.ZERO, Vector3.ZERO, Vector3(0, 0, -1.7))
	if q.w > .5: c.add_point(Vector3(1.78, 0, -5.6), Vector3(-.15, 0, 1.5), Vector3(.1, 0, -1.5))
	c.add_point(z, -d * 1.5, Vector3.ZERO); return c
## Die Leute der Werkstatt laufen um die Mopeds herum
func _wege_zu(e: Dictionary) -> void:
	var g: Variant = _netz(); if g == null: return
	var q := PLATZ[e.platz]; var d := Vector2(-sin(q.z), -cos(q.z))
	for i in range(-4, 5): for j in range(-2, 3):
		var c := Vector2i(((Vector2(q.x, q.y) + d * i * .24 + d.orthogonal() * j * .24) / .25).round()); if g.region.has_point(c) and not e.zellen.has(c): e.zellen.append(c); g.set_point_weight_scale(c, 40.0)
func _wege_frei(e: Dictionary) -> void:
	var g: Variant = _netz(); if g: for c: Vector2i in e.zellen: g.set_point_weight_scale(c, 1.0)
	e.zellen = []
func _netz() -> Variant: return s.crew.values()[0]._netz if is_instance_valid(s) and s.geladen() and not s.crew.is_empty() else null
