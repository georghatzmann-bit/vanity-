extends Node3D
## GAESTE IM SCHNELLRESTAURANT (alle erfunden; Netze und Bewegungen aus blender/gaeste.py, geladen von scripts/life/leute.gd bringe_gast).
##   gaeste.mcd = mcd; mcd.add_child(gaeste); mcd.netz.gaeste = gaeste. Wie viele da sind, haengt an der Uhrzeit. Jeder hat einen Plan aus Schritten: herein, an der Saeule bestellen, an der Theke warten, Tablett holen,
##   Tablett abstellen, Stuhl herausziehen, setzen, essen, aufstehen, Tablett wegbringen, hinaus. Der Gastgeber macht den Plan, die anderen spielen denselben Schritt nach (netz_stand / vom_netz).
##   orte() -> [Vector3] wer steht oder geht (fuer die Tuer und fuer zufuss) · horch(ort, laut) lautes Geraeusch, Koepfe drehen sich · ms = Rechenzeit
## Schritte [was, ...]: geh x y rx ry · tipp saeule · steh · nimm x y hoch rx ry · stell platz · zieh platz · setz platz · sitz platz · auf platz · weg nr · fort
## Raum der Figuren wie mcd.raum: x = lokal x, z = -lokal y
const Leute := preload("res://scripts/life/leute.gd")
const Wege := preload("res://scripts/shop/mcd_wege.gd")
const TABLETT := "res://scripts/shop/mcd_tablett.gd"
const NAMEN := ["jeans", "pulli", "opa", "latzhose", "anzug", "shirt", "studentin", "buero", "oma", "kundin", "parka"]
const FARBEN := [Color(1, 1, 1), Color(.78, .86, 1.0), Color(1.0, .86, .74), Color(.80, .95, .80), Color(.62, .64, .70), Color(1.0, .78, .78)]
const TEMPO := {opa = .92, oma = .86, anzug = 1.32, jeans = 1.24}
const TAG := [[6, 1, 0], [11, 3, 1], [14, 6, 2], [17, 4, 1], [21, 6, 2], [25, 3, 1]]          ## bis Stunde, sitzend, stehend oder gehend
## Gehwege draussen, von der Tuer weg gezaehlt, [hinaus, herein]: man geht rechts aneinander vorbei. Frei von Pollern, Radbuegeln, Muelleimern und Pfeilern (am Modell 3613 nachgemessen)
const RECHTS := [[Vector2(4.5, -1.2), Vector2(6.5, -1.42), Vector2(11.6, -1.45), Vector2(12.6, -2.15), Vector2(25.4, -2.15), Vector2(27.5, -1.7), Vector2(32.0, -1.7), Vector2(33.5, -1.5), Vector2(41.4, -1.5), Vector2(42.4, -.8), Vector2(42.5, 2.0)],
	[Vector2(5.35, -.8), Vector2(6.6, -1.02), Vector2(11.0, -1.05), Vector2(12.4, -1.2), Vector2(17.4, -1.12), Vector2(19.2, -1.0), Vector2(21.0, -.40), Vector2(25.4, -.40), Vector2(28.5, -1.1), Vector2(30.0, -1.3), Vector2(31.5, -.9), Vector2(41.0, -.75), Vector2(42.2, .4), Vector2(42.5, 2.0)]]
const LINKS := [[Vector2(4.35, -.75), Vector2(3.4, -.95), Vector2(2.6, -1.08), Vector2(-10.2, -1.08), Vector2(-11.4, -.6), Vector2(-14.6, -.85)],
	[Vector2(5.35, -.9), Vector2(4.4, -1.25), Vector2(3.0, -1.28), Vector2(1.6, -1.5), Vector2(-10.2, -1.5), Vector2(-11.8, -1.05), Vector2(-14.6, -.85)]]
const D := {setzen = 1.6, aufstehen = 1.5, ranruecken = 1.1, tablett_nimm = 1.5, tablett_theke = 1.5, tablett_weg = 3.4, tablett_dreh = 1.7, steh_vor = .4, stuhl_ziehen_l = 1.5, stuhl_ziehen_r = 1.5, sitzen_essen_nimm = 1.25, sitzen_essen = 2.6, sitzen_pommes = 2.7, sitzen_trinken = 3.6, sitzen_reden = 4.6, sitzen_reden2 = 4.0, sitzen_lachen = 2.4, sitzen_nicken = 1.6, sitzen_handy_nimm = 1.2}
const VOR := .335; const RAUS := .53; const HAND := .35                       ## Hocke steht so weit vor dem Sitz · Weg des Stuhls beim Herausziehen · davon macht der Arm
const LAGE := {burger = Vector3(-.02, .036, .045), pommes = Vector3(-.125, .045, -.075), becher = Vector3(.140, .070, -.070)}
const ESSEN := {burger = [12, 13, 14, 15], pommes = [34, 35, 36], becher = [44, 45, 46, 47, 48]}
class Gast extends RefCounted:
	var nr := 0; var art := ""; var farbe := 0; var gr := 1.0; var fig: Node3D; var o := Vector2.ZERO; var r := Vector2(0, 1); var v := 0.0; var lauf: RefCounted; var s := 0.0; var endr := Vector2.ZERO; var tempo := 1.2; var fest := false
	var plan: Array = []; var jetzt: Array = []; var zaehl := 0; var ph := 0; var z := 0.0; var t := 0.0; var dauer := 0.0; var ende := true; var clip := "stehen"; var platz := 0; var saeule := 0; var tab: Node3D; var tab_an := false; var warte := 0.0
	var hpause := 0; var antwort := false; var vorrat := {}; var ding := {}; var tun := ""; var tun_t := 0.0; var kau := 0.0; var partner: Gast; var redet := 0.0; var schau := 0.0; var schau_z := 0.0; var schau_t := 0.0; var nick_z := 0.0; var handy := false; var bis := 0.0; var fern := false; var eil := 1.0; var art_sitz := ""; var steht_t := 0.0; var sucht := 0.0; var seit := 0.0; var seit_z := 0.0; var voll_t := 0.0; var eng_t := 0.0; var tuer_t := 0.0; var ziel := Vector2.ZERO; var h := 0.0; var bleibt := false; var a := {}
var mcd: Node = null
var liste: Array[Gast] = []; var ms := 0.0; var bild := true
var _netze := false; var _nr := 0; var _t := 1.0; var _sitze := {}; var _voll := false; var _weg_seit := 99.0; var _frei_ab := {}; var _uhr := 0.0; var _da := false; var _rng := RandomNumberGenerator.new(); var _blick_t := 0.0; var _rede_t := 3.0; var _im_bild := {}

func _ready() -> void: transform = mcd.form; _rng.randomize(); rechne()
func rechne() -> void: if _sitze.is_empty(): for p: Dictionary in mcd.orte.plaetze: _sitze[int(p.nr)] = _sitz(p)          ## mcd.gd ruft das vorher in einem zweiten Faden (dauert 15 ms)
static func zu(p: Vector2, h := 0.0) -> Vector3: return Vector3(p.x, h, -p.y)
static func dreh(r: Vector2) -> float: return atan2(-r.x, r.y)
static func v2(a: Variant) -> Vector2: return Vector2(a[0], a[1])
func orte() -> Array[Vector3]:
	var l: Array[Vector3] = []
	for g in liste: if not g.fest: l.append(mcd.welt(g.o, g.h))
	if is_instance_valid(mcd.bedienung) and mcd.bedienung.has_method("orte"): l.append_array(mcd.bedienung.orte())
	return l

# ================================================================ Plaetze ausmessen
func _sitz(p: Dictionary) -> Dictionary:
	var t: Dictionary = mcd.orte.tische[int(p.tisch) - 1]; var o := v2(p.ort); var r := Vector2.from_angle(deg_to_rad(float(p.blick))).round(); var m := v2(t.mitte); var halb := absf(r.x) * float(t.masse[0]) * .5 + absf(r.y) * float(t.masse[1]) * .5; var kante := (m - o).dot(r) - halb
	var w := o + r * clampf(kante - .24, -.09, .16); var x := {nr = int(p.nr), tisch = int(p.tisch), o = o, r = r, w = w, art = str(p.art), stuhl = int(p.get("stuhl", 0)), gang = v2(p.gang), tab = w + r * .405, leicht = false, seite = 0.0}
	var q := Vector2(-r.y, r.x)          # links vom Sitzenden
	if x.stuhl > 0:
		x.ruhe = v2(mcd.orte.stuehle[x.stuhl - 1].ruhe); x.aus = x.ruhe - r * RAUS; x.leicht = true
		var b := 0.0
		for sg: float in [1.0, -1.0]:
			var luft := 9.0; var pe: Vector2 = x.ruhe - r * .34 + q * sg * .43
			for e: Dictionary in mcd.orte.stuehle: if int(e.nr) != x.stuhl: luft = minf(luft, v2(e.ruhe).distance_to(pe))
			for k: Array in mcd.orte.koerper: if float(k[4]) < 1.0: luft = minf(luft, _abst(k, pe) + .1)
			if luft > b: b = luft; x.seite = sg
		if b < .32: x.leicht = false
	elif (p.weg as Array).size() == 1: var e := v2(p.weg[0]); x.er = (v2(p.gang) - e).normalized().round(); x.ein = e - (x.er as Vector2) * .16; x.leicht = (x.er as Vector2).length() > .9 and (x.er as Vector2).length() < 1.1 and _abst_tisch(x.ein + x.er * VOR) > .10
	# von wo man das Tablett hinstellen und holen kann: Seite mit freiem Boden
	for d: Vector2 in [(v2(t.stell) - m).normalized().round(), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
		if absf(d.x) + absf(d.y) > 1.1: continue
		var h: Vector2 = x.tab + d * .46; if _abst_tisch(h) > .13 and _abst_tisch(h, int(t.nr)) > .24 and _frei_fest(h, .22): x.hol = h; x.hol_r = -d; x.quer = absf(d.dot(r)) < .5; x.inhalt = PI if d.dot(r) > .5 else 0.0; break
	if not x.has("hol"): x.leicht = false
	return x
func _abst(k: Array, p: Vector2) -> float: return Vector2(maxf(maxf(float(k[0]) - p.x, p.x - float(k[1])), 0.0), maxf(maxf(float(k[2]) - p.y, p.y - float(k[3])), 0.0)).length()
func _abst_tisch(p: Vector2, ohne := 0) -> float:
	var a := 9.0
	for t: Dictionary in mcd.orte.tische: if int(t.nr) != ohne: a = minf(a, _abst([float(t.mitte[0]) - float(t.masse[0]) * .5, float(t.mitte[0]) + float(t.masse[0]) * .5, float(t.mitte[1]) - float(t.masse[1]) * .5, float(t.mitte[1]) + float(t.masse[1]) * .5], p))
	return a
func _frei_fest(p: Vector2, r: float) -> bool:
	for k: Array in mcd.orte.koerper: if float(k[4]) < 1.2 and float(k[5]) > .06 and _abst(k, p) < r: return false
	for s: Dictionary in mcd.orte.stuehle: if v2(s.ruhe).distance_to(p) < .21 + r: return false
	return true

# ================================================================ Je Bild
func _process(dt: float) -> void:
	if mcd == null or mcd.netz == null: return
	var t0 := Time.get_ticks_usec(); dt = minf(dt, .1); _uhr += dt; _t -= dt
	if _t <= 0.0: _t = .5; _im_bild = {}; _umsehen()
	if not _da: return
	if not _netze: _netze = Leute.gaeste_bereit()          # laedt nebenher, je Bild ein kleiner Schritt
	for g: Gast in liste.duplicate(): _schritt(g, dt)
	_blicke(dt); mcd.wege.takt(); ms = lerpf(ms, (Time.get_ticks_usec() - t0) / 1000.0, .05)
func _umsehen() -> void:
	var nah := _jemand_nah(); var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	bild = bool(mcd.geladen()) and (c == null or c.global_position.distance_to(mcd.welt(Vector2(9, 5))) < 55.0); visible = bild
	if not nah: _weg_seit += .5; _da = false; return
	if not _da and _weg_seit > 45.0 and mcd.netz.fuehrt(): _leeren(); _voll = false
	_da = true; _weg_seit = 0.0
	if bild and _netze: for g in liste: if g.fig == null: _figur(g); break          # je halbe Sekunde eine Figur anlegen
	if not mcd.netz.fuehrt(): return
	if not _voll: _voll = true; _besetzen()
	else: _nachschub()
func _jemand_nah() -> bool:
	var m: Vector3 = mcd.welt(Vector2(9, 5)); var c := get_viewport().get_camera_3d(); if c and c.global_position.distance_to(m) < 60.0: return true
	for s: Node in get_tree().get_nodes_in_group("mitspieler"): if s.has_method("ort") and (s.ort() as Vector3).distance_to(m) < 60.0: return true
	return false
func soll() -> Vector2i:
	var h := float(Game.state.get("hour", 12.0)) if Game.state is Dictionary else 12.0; if h < 1.0: h += 24.0
	for z: Array in TAG: if h < float(z[0]): return Vector2i(z[1], z[2])
	return Vector2i(3, 1)

# ================================================================ Wer kommt und geht (nur Gastgeber)
func _neu(art := "") -> Gast:
	var frei := NAMEN.filter(func(n: String) -> bool: return not liste.any(func(g: Gast) -> bool: return g.art == n)); if frei.is_empty(): return null
	_nr = _nr % 250 + 1; var g := Gast.new(); g.nr = _nr; g.art = art if art != "" and art in frei else frei[_rng.randi() % frei.size()]; g.farbe = _rng.randi() % FARBEN.size(); g.gr = _rng.randf_range(.97, 1.03); g.tempo = float(TEMPO.get(g.art, 1.15)) * _rng.randf_range(.94, 1.06); g.lauf = Wege.Lauf.new(); liste.append(g); return g
func _leeren() -> void: for g: Gast in liste.duplicate(): _fort(g)
func _fort(g: Gast) -> void:
	if g.platz > 0: mcd.netz.gast_platz(g.platz, false); _frei_ab[g.platz] = _uhr + 20.0; var s: Dictionary = _sitze[g.platz]; if s.stuhl > 0 and g.fest: _stuhl(s, s.ruhe)
	if g.saeule > 0: mcd.netz.gast_saeule(g.saeule, false)
	for n: Node in [g.tab, g.fig] + g.ding.values(): if is_instance_valid(n): n.queue_free()
	mcd.wege.leute.erase("gast%d" % g.nr); if g.partner: g.partner.partner = null
	liste.erase(g)
func _platz_ok(nr: int) -> bool: return mcd.netz.platz_von(nr) == 0 and float(_frei_ab.get(nr, 0.0)) <= _uhr and not gegenueber(nr).any(func(q: int) -> bool: return mcd.netz.platz_von(q) > 0)
## Plaetze am Nachbartisch, die am schmalen Gang fast Schulter an Schulter stehen (18-20, 22-24, 30-32, 34-36): sitzt dort ein Spieler, bleibt der Platz fuer Gaeste frei, sonst kommt die Mitarbeiterin mit dem Tablett nicht dazwischen
var _gegen := {}
func gegenueber(nr: int) -> Array:
	if _gegen.is_empty():
		for p: Dictionary in mcd.orte.plaetze: _gegen[int(p.nr)] = (mcd.orte.plaetze as Array).filter(func(q: Dictionary) -> bool: return int(q.tisch) != int(p.tisch) and mcd.v2(q.ort).distance_to(mcd.v2(p.ort)) < .95).map(func(q: Dictionary) -> int: return int(q.nr))
	return _gegen.get(nr, [])
func _tisch_leer(t: int) -> bool: return not _sitze.values().any(func(s: Dictionary) -> bool: return s.tisch == t and mcd.netz.platz_von(s.nr) != 0)
## Freie Plaetze an leeren Tischen; leicht = man kommt vor den Augen der anderen gut hin
func _such(leicht: bool, paar := false) -> Array:
	var l: Array = _sitze.values().filter(func(s: Dictionary) -> bool: return (s.leicht or not leicht) and _platz_ok(s.nr) and _tisch_leer(s.tisch)); var o: Array = []
	if not paar:
		if l.is_empty(): return []
		return [l[_rng.randi() % l.size()]]
	for a: Dictionary in l: for b: Dictionary in l: if a.nr < b.nr and a.tisch == b.tisch and (a.r as Vector2).dot(b.r) < -.9 and absf((a.o - b.o as Vector2).cross(a.r)) < .1: o.append([a, b])
	return o[_rng.randi() % o.size()] if not o.is_empty() else []
func _besetzen() -> void:
	var n := soll(); var k := n.x + (_rng.randi_range(-1, 1) if n.x > 2 else 0)
	while k > 0:
		var zwei := k >= 2 and _rng.randf() < .55; var p := _such(_rng.randf() < .7, zwei); if p.is_empty(): p = _such(false); if p.is_empty(): break
		var vor: Gast = null
		for s: Dictionary in p:
			var g := _neu(); if g == null: return
			mcd.netz.gast_platz(s.nr, true); g.platz = s.nr; g.o = s.w; g.r = s.r; g.fest = true; g.bis = _rng.randf_range(35.0, 260.0); g.vorrat = {burger = _rng.randi_range(0, 5), pommes = _rng.randi_range(0, 6), becher = _rng.randi_range(1, 5)}; g.bleibt = not s.leicht; g.plan = [["sitz", s.nr]]; if s.stuhl > 0: _stuhl(s, s.w, true)
			if vor: g.partner = vor; vor.partner = g; g.bis = vor.bis + 2.5
			vor = g; k -= 1
	for i in n.y: _kommt(true)
func _nachschub() -> void:
	var n := soll(); var da := liste.filter(func(g: Gast) -> bool: return not g.plan.is_empty() and g.plan[-1][0] != "fort" or g.bis > 0.0).size()
	if _rng.randf() < .03 and da < mini(9, n.x + n.y) and liste.size() < 9: _kommt(false, da + 2 <= mini(9, n.x + n.y) and liste.size() < 8 and _rng.randf() < .55)
	for g in liste: if g.jetzt and g.jetzt[0] == "sitz" and not g.fern:
		g.bis -= .5; if g.bis <= 0.0 and not g.bleibt and g.tun in ["", "ruhe"] and not (g.partner and g.partner.plan.any(func(x: Array) -> bool: return x[0] == "sitz")): if _raus_frei(g): _geht(g)          # auf den anderen wird gewartet
		if g.bis <= 0.0 and g.bleibt and not bild: _fort(g); break
## Aufstehen erst, wenn beim Platz keiner steht oder gerade vorbeigeht
func _raus_frei(g: Gast) -> bool:
	var s: Dictionary = _sitze[g.platz]
	for n: String in mcd.wege.leute: var o: Vector2 = mcd.wege.leute[n]; if o.distance_to(s.o) < 1.15 or o.distance_to(s.hol) < .95: return false
	return not liste.any(func(q: Gast) -> bool: return q != g and not q.jetzt.is_empty() and q.jetzt[0] in ["auf", "setz"] and q.o.distance_to(s.o) < 2.2)
## Neuer Gast: draussen, wo ihn keiner sieht. schon = beim Laden darf er schon irgendwo im Raum stehen
func _kommt(schon: bool, zwei := false) -> void:
	var s := _such(true, zwei); if s.is_empty(): s = _such(true)
	if s.is_empty(): return
	var a := _ecke(); if a == Vector2.INF and not schon: return
	var g := _neu(); if g == null: return
	if s.size() > 1 and not schon:          # zu zweit: der andere geht gleich dahinter, beide bestellen selbst und sitzen sich gegenueber
		var h := _neu(); if h: mcd.netz.gast_platz(s[1].nr, true); h.platz = s[1].nr; h.o = a + (Vector2(0, 1.1) if a.x > 5.0 else Vector2(-1.1, 0)); h.r = Vector2(0, -1) if a.x > 5.0 else Vector2(1, 0); h.bis = 280.0; h.vorrat = {burger = 5, pommes = 6, becher = 5}; h.plan = [["steh", _rng.randf_range(.3, .8)], ["geh", 5.35 + _rng.randf_range(-.1, .1), .95, 0, 0], ["bestell"]]; h.partner = g; g.partner = h
	mcd.netz.gast_platz(s[0].nr, true); g.platz = s[0].nr; g.o = a; g.r = Vector2(0, -1) if a.x > 5.0 else Vector2(1, 0); g.bis = _rng.randf_range(110.0, 280.0); g.vorrat = {burger = 5, pommes = 6, becher = 5}; g.plan = [["geh", 5.35 + _rng.randf_range(-.1, .1), .95, 0, 0], ["bestell"]]
	if schon: g.o = _warteplatz(g); g.r = Vector2(0, 1); g.plan = _essen_plan(g, _rng.randf_range(4.0, 14.0))
## Wo einer kommen oder verschwinden darf, ohne dass es einer sieht (hinter der Hausecke; am Gehweg zur Strasse nur, wenn keiner hinschaut)
func _ecke() -> Vector2:
	var l: Array = [LINKS[0][-1], RECHTS[0][-1]] if _rng.randf() < .5 else [RECHTS[0][-1], LINKS[0][-1]]
	for a: Vector2 in l: if not _gesehen(a) and not liste.any(func(g: Gast) -> bool: return g.o.distance_to(a) < 3.5): return a
	return Vector2.INF
func _gesehen(p: Vector2) -> bool:
	var c := get_viewport().get_camera_3d(); if c == null: return false
	var o: Vector3 = mcd.welt(p, 1.0); if c.is_position_behind(o) or c.global_position.distance_to(o) > 70.0: return false
	if not c.is_position_in_frustum(o): return false
	var w := get_world_3d().direct_space_state; var q := PhysicsRayQueryParameters3D.create(c.global_position, o, 3); return w.intersect_ray(q).is_empty()
## Wo man auf sein Essen wartet: nie zwei am selben Fleck, der Weg zur Theke bleibt frei
func _warteplatz(g: Gast, m := v2(mcd.orte.abholung.steh)) -> Vector2:
	var b := m + Vector2(-.9, -.6); var bw := -9.0
	for i in 14:
		var p := m + Vector2(-.95 - .85 * (i % 5) + _rng.randf_range(-.12, .12), -.25 - .85 * (i / 5) + _rng.randf_range(-.12, .12)); var luft := minf(mcd.wege.abstand(p) * 2.0, 1.2)
		for q in liste: if q != g: luft = minf(luft, minf(q.o.distance_to(p), (q.lauf.p[-1] as Vector2).distance_to(p) if q.lauf and not q.lauf.p.is_empty() else 9.0))
		if luft - i * .02 > bw: bw = luft - i * .02; b = p
	return b
func _theke_frei(g: Gast) -> bool: return not liste.any(func(q: Gast) -> bool: return q != g and (q.o.distance_to(v2(mcd.orte.abholung.ablage) + Vector2(0, -.5)) < .72 or not q.jetzt.is_empty() and (q.jetzt[0] == "nimm" and float(q.jetzt[3]) > .95 or q.jetzt[0] == "geh" and not q.plan.is_empty() and q.plan[0][0] == "nimm" and float(q.plan[0][3]) > .95)))
func _essen_plan(g: Gast, warten: float) -> Array:
	var ab: Array = mcd.orte.abholung.ablage; var h := v2(ab) + Vector2(0, -.50); return [["steh", warten], ["geh", h.x, h.y, 0, 1], ["nimm", ab[0], ab[1], ab[2], 0, 1]] + _setz_plan(g)
func _setz_plan(g: Gast) -> Array:
	var s: Dictionary = _sitze[g.platz]; var l: Array = [["geh", s.hol.x, s.hol.y, s.hol_r.x, s.hol_r.y], ["stell", s.nr]]
	if s.stuhl > 0: var p := _neben(s); l += [["geh", p.x, p.y, s.r.x, s.r.y], ["zieh", s.nr]]
	else: var e: Vector2 = s.ein + s.er * (VOR + .12); l.append(["geh", e.x, e.y, s.er.x, s.er.y])
	return l + [["setz", s.nr], ["sitz", s.nr]]
func _neben(s: Dictionary) -> Vector2: return s.ruhe - s.r * .34 + Vector2(-s.r.y, s.r.x) * float(s.seite) * .43
func _bestell_plan(g: Gast) -> Array:
	var frei: Array = []
	for i in mcd.orte.saeulen.size(): if mcd.netz.saeule_von(i + 1) == 0: frei.append(i + 1)
	if frei.is_empty(): var w0 := _warteplatz(g, Vector2(7.2, 4.4)); return ([["geh", w0.x, w0.y, -1, 0], ["steh", 4.0], ["bestell"]] if g.o.y < 1.6 else [["steh", 3.0], ["bestell"]])
	var n: int = frei[_rng.randi() % frei.size()]; if not mcd.netz.gast_saeule(n, true): return [["steh", 2.0], ["bestell"]]
	g.saeule = n; var z := _saeule(n); var w := _warteplatz(g); return [["geh", z.o.x, z.o.y, z.r.x, z.r.y], ["tipp", n, _rng.randf_range(9.0, 18.0)], ["geh", w.x, w.y, 0, 1]] + _essen_plan(g, _rng.randf_range(8.0, 20.0))
func _saeule(n: int) -> Dictionary:
	var s: Dictionary = mcd.orte.saeulen[n - 1]; var r := Vector2.from_angle(deg_to_rad(float(s.blick))).round(); var k: Node3D = mcd.knoten(str(s.schirm)) if mcd.geladen() else null; var o := v2(s.ort) - r * .062
	if k: var q: Vector2 = mcd.lokal(k.global_position); o = o + r * (q - o).dot(r)
	return {o = o - r * .50, r = r}
func _geht(g: Gast) -> void:
	var s: Dictionary = _sitze[g.platz]; var l: Array = [["auf", s.nr]]
	if g.tab: var st := _rueckgabe(); l += [["geh", s.hol.x, s.hol.y, s.hol_r.x, s.hol_r.y], ["nimm", s.tab.x, s.tab.y, .75, s.hol_r.x, s.hol_r.y], ["geh", st.o.x, st.o.y, st.r.x, st.r.y], ["weg", 1]]
	var a := _ecke(); if a == Vector2.INF: a = RECHTS[0][-1]
	g.plan = l + [["geh", a.x, a.y, 0, 0], ["fort"]]; g.jetzt = []
	if g.partner and g.partner.bis > 3.0: g.partner.bis = 3.0
func _rueckgabe() -> Dictionary: var a: Array = mcd.orte.rueckgabe[0].ablage; return {o = v2(a) + Vector2(-.30, .56), r = Vector2(0, -1)}

# ================================================================ Figur und Sachen
func _figur(g: Gast) -> void:
	g.fig = Leute.bringe_gast(g.art, self); if g.fig == null: return
	g.fig.groesse = 1.0; g.fig.stoff(FARBEN[g.farbe]); g.fig.eile = 1.0 / g.gr; _stell(g); g.fig.spiel(g.clip, .01); if g.fest: _decken(g)
func _spiel(g: Gast, n: String, ueber := .25, tempo := 1.0, rueck := false) -> void: g.clip = n; g.dauer = float(D.get(n, 1.0)) / tempo; g.t = 0.0; if g.fig: g.fig.spiel(n, ueber, tempo, rueck)
func _stell(g: Gast) -> void: if g.fig: g.fig.position = zu(g.o, g.h); g.fig.rotation.y = dreh(g.r)
func _stuhl(s: Dictionary, o: Vector2, leise := false) -> void:
	if not mcd.geladen(): return
	if leise and int(s.stuhl) <= mcd._stuehle.size(): mcd._stuehle[int(s.stuhl) - 1]["ton"] = Time.get_ticks_msec() + 400          # beim Aufbauen kein Stuhlruecken hoeren
	mcd.stuhl_setze(s.stuhl, Transform3D(Basis(Vector3.UP, mcd.gier(rad_to_deg((s.r as Vector2).angle()))), mcd.welt(o)))
## Tablett mit Essen: die Sachen liegen so, wie die Bewegungen sie greifen. "innen" = Inhalt, um 180 Grad gedreht, wenn man es von der anderen Tischseite hinstellt
func _tablett(g: Gast) -> Node3D:
	var t := Node3D.new(); add_child(t); var i := Node3D.new(); i.name = "innen"; t.add_child(i); i.rotation.y = float(_sitze[g.platz].get("inhalt", 0.0)) if g.platz > 0 else 0.0
	var sk: Script = load(TABLETT) if ResourceLoader.exists(TABLETT) else null; var nrn: Array = []; for w: String in LAGE: nrn.append(ESSEN[w][(g.nr * 7 + nrn.size() * 3) % (ESSEN[w] as Array).size()])
	var x: Node3D = sk.baue(nrn) if sk else null
	if x == null: x = Node3D.new(); _kasten(x, Vector3(.42, .012, .31), Vector3(0, .006, 0), Color(.30, .24, .19))
	i.add_child(x); g.ding = {}; var dinge: Array = x.dinge() if x.has_method("dinge") else []; var n := 0
	for w: String in LAGE:
		var h := Node3D.new(); h.name = w; h.position = LAGE[w]; i.add_child(h); g.ding[w] = h; var nr: int = nrn[n]; n += 1; var da := false
		for d: Dictionary in dinge:
			if int(d.nr) != nr or not is_instance_valid(d.knoten): continue
			var k: Node3D = d.knoten; var q: Node3D = k.get_parent(); q.transform = Transform3D(Basis(Vector3.UP, g.nr * 1.7 if w == "becher" else 0.0), Vector3(LAGE[w].x, .0045, LAGE[w].z)); k.reparent(h, false); k.transform = Transform3D(Basis(), Vector3(0, .0045 - LAGE[w].y, 0)); h.set_meta("i", d.i); da = true; break
		if da: continue
		match w:
			"burger": var m := MeshInstance3D.new(); var q := SphereMesh.new(); q.radius = .052; q.height = .07; m.mesh = q; m.material_override = _farbe(Color(.72, .42, .16)); h.add_child(m)
			"becher": var m := MeshInstance3D.new(); var q := CylinderMesh.new(); q.top_radius = .044; q.bottom_radius = .033; q.height = .13; m.mesh = q; m.material_override = _farbe(Color(.86, .85, .80)); h.add_child(m)
			"pommes": _kasten(h, Vector3(.07, .09, .035), Vector3.ZERO, Color(.70, .10, .07))
	t.set_meta("t", x); t.set_meta("innen", i); return t
static func _farbe(c: Color) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.roughness = .65; return m
static func _kasten(p: Node3D, g: Vector3, o: Vector3, f: Color) -> void: var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; m.mesh = b; m.position = o; m.material_override = _farbe(f); p.add_child(m)
func _decken(g: Gast) -> void:          # wer schon sitzt, hat sein Tablett vor sich
	if g.tab == null and g.fig: var s: Dictionary = _sitze[g.platz]; g.tab = _tablett(g); g.tab.position = zu(s.tab, .75); g.tab.rotation.y = _liegt(s); _stufen(g); if s.stuhl > 0: _stuhl(s, s.w, true)
func _liegt(s: Dictionary) -> float: return dreh(s.r) - float(s.get("inhalt", 0.0))          ## Drehung des Tabletts vor dem Sitzenden
func _stufen(g: Gast) -> void:
	if g.tab == null: return
	var x: Node3D = g.tab.get_meta("t"); if not x.has_method("weniger"): return
	for w: String in g.ding: var n := int({burger = 5, pommes = 6, becher = 5}[w]) - int(g.vorrat.get(w, 0)); if (g.ding[w] as Node).has_meta("i"): for i in n: x.weniger(int(g.ding[w].get_meta("i")))
func _weniger(g: Gast, w: String) -> void:
	g.vorrat[w] = maxi(0, int(g.vorrat.get(w, 0)) - 1); if g.tab and g.ding.has(w) and is_instance_valid(g.ding[w]) and g.ding[w].has_meta("i"): var x: Node3D = g.tab.get_meta("t"); if x.has_method("weniger"): x.weniger(int(g.ding[w].get_meta("i")))
func _greif(g: Gast, w: String) -> void: if g.fig and g.ding.has(w) and is_instance_valid(g.ding[w]): (g.ding[w] as Node3D).reparent(g.fig, true); g.fig.dinge[w] = g.ding[w]
func _lass(g: Gast) -> void:
	if g.fig == null: return
	for w: String in g.fig.dinge.keys():
		if w == "tablett": continue
		var k: Node3D = g.fig.dinge[w]; if not is_instance_valid(k): continue
		if g.tab and g.ding.get(w) == k: k.reparent(g.tab.get_meta("innen"), true)
		else: k.queue_free()
	var t: Variant = g.fig.dinge.get("tablett"); g.fig.dinge.clear(); if t: g.fig.dinge["tablett"] = t

# ================================================================ Schritte
func _weiter(g: Gast) -> void:
	if g.plan.is_empty(): g.jetzt = ["steh", 99.0] if not g.fest else g.jetzt; return
	g.jetzt = g.plan.pop_front(); g.ph = 0; g.z = 0.0
	if not g.fern: g.zaehl += 1; mcd.netz.set("_neu", true)
	if g.jetzt[0] == "bestell": g.plan = _bestell_plan(g); _weiter(g)
func _schritt(g: Gast, dt: float) -> void:
	g.z += dt; g.t += dt
	if g.jetzt.is_empty(): _weiter(g); if g.jetzt.is_empty(): return
	if not g in liste: return
	var fertig := false
	match str(g.jetzt[0]):
		"geh":
			if g.ph == 0: g.ph = 1; g.steht_t = 0.0; g.voll_t = 0.0; g.tuer_t = 0.0; g.sucht = 0.0; _los(g, Vector2(g.jetzt[1], g.jetzt[2]), Vector2(g.jetzt[3], g.jetzt[4]))
			fertig = _gang(g, dt)
		"steh": _ruhe(g, dt); fertig = not g.plan.is_empty() if g.fern else g.z > float(g.jetzt[1]) and (g.plan.size() < 2 or g.plan[1][0] != "nimm" or _theke_frei(g))
		"tipp":
			if g.ph == 0: g.ph = 1; _spiel(g, "tippen", .4, _rng.randf_range(.8, 1.1)); g.warte = float(g.jetzt[2])
			if g.z > g.warte: g.saeule = _frei_s(g); fertig = true
		"nimm": fertig = _nimm(g)
		"stell": fertig = _abstellen(g)
		"zieh": fertig = _ziehen(g, false)
		"setz": fertig = _setzen(g, dt)
		"sitz": _sitzen(g, dt)
		"auf": fertig = _aufstehen(g, dt)
		"weg": fertig = _wegbringen(g)
		"fort":
			_ruhe(g, dt); if g.fern or not _gesehen(g.o): _fort(g); return
			if g.z > 25.0: var a: Vector2 = LINKS[0][-1] if g.o.x > 5.0 else RECHTS[0][-1]; g.plan = [["geh", a.x, a.y, 0, 0], ["fort"]]; fertig = true
	if fertig: g.jetzt = []
	if g.fig and bild: g.fig.weiter(dt, g.v)
	if g.fest and not (not g.jetzt.is_empty() and g.jetzt[0] in ["setz", "auf"] and _sitze[int(g.jetzt[1])].stuhl > 0): mcd.wege.leute.erase("gast%d" % g.nr)
	else: mcd.wege.leute["gast%d" % g.nr] = g.o
func _frei_s(g: Gast) -> int:
	if g.saeule > 0: mcd.netz.gast_saeule(g.saeule, false)
	return 0
func _ruhe(g: Gast, dt: float) -> void: g.v = move_toward(g.v, 0.0, 3.0 * dt); var n := "stehen_tablett" if g.tab_an else "stehen"; if g.clip != n and g.v < .1: _spiel(g, n, .3)
## Weg suchen und gehen. Draussen und in der Tuer gerade Strecken, innen das Netz
func _los(g: Gast, z: Vector2, e: Vector2) -> void:
	var p := PackedVector2Array(); var n := ["gast%d" % g.nr]; var tor := Vector2(5.35 if _draussen(g.o) else 4.45, .72)
	var ga := _draussen(g.o); var za := _draussen(z)
	if ga and not za: p = _aussen(g.o, true); p.reverse(); p.append(Vector2(tor.x, -.3)); p.append_array(mcd.wege.pfad(tor, z, n))
	elif za and not ga: p = mcd.wege.pfad(g.o, tor, n); p.append(Vector2(tor.x, -.4)); p.append_array(_aussen(z, false))
	elif ga and (g.o.x > 4.9) == (z.x > 4.9) and g.o.distance_to(z) > 1.0:          # beide auf derselben Seite der Tuer: den Gehweg entlang, nicht erst zur Tuer zurueck
		var weg := absf(z.x - 4.9) > absf(g.o.x - 4.9); p.append(g.o); var q := _aussen(z, false) if weg else _aussen(g.o, true)
		if not weg: q.reverse(); q.append(z)
		for x: Vector2 in q: if (x.x - g.o.x) * (z.x - g.o.x) > .2 * absf(z.x - g.o.x) or x == z: p.append(x)
	elif ga: p = _aussen(g.o, true); p.reverse(); p.append_array(_aussen(z, false))
	elif g.o.distance_to(z) < .75 and mcd.wege.gerade(g.o, z) and (g.plan.is_empty() or g.plan[0][0] != "steh" or mcd.wege.stuhl_luft(z) > .15): p = PackedVector2Array([g.o, z])
	else: p = mcd.wege.pfad(g.o, z, n)
	if p.size() < 2 and g.sucht > 5.0: for w: String in mcd.wege.leute: n.append(w)
	if p.size() < 2 and g.sucht > 5.0: p = mcd.wege.pfad(g.o, z, n)
	if p.size() < 2 and (g.sucht > 12.0 or g.o.distance_to(z) < .3): p = PackedVector2Array([g.o, z])
	g.ziel = z; if p.size() < 2: g.sucht = maxf(g.sucht, .01); p = PackedVector2Array([g.o, g.o])          # alles zu: stehen bleiben und gleich nochmal suchen
	else: g.sucht = 0.0
	g.lauf = Wege.Lauf.neu(p); g.s = 0.0; g.seit = 0.0; g.endr = e.normalized()
## Weg draussen von der Tuer bis p
static func _draussen(p: Vector2) -> bool: return p.y < .3 or p.x < -.2 or p.x > 19.2
func _aussen(p: Vector2, rein: bool) -> PackedVector2Array:
	var l := PackedVector2Array(); for q: Vector2 in (RECHTS if p.x > 4.9 else LINKS)[1 if rein else 0]: if absf(q.x - 4.9) < absf(p.x - 4.9) - .05: l.append(q)
	l.append(p); return l
## Boden draussen (Gehweg faellt zur Seite ab, Rampe vor der Tuer)
func _boden(g: Gast, dt: float) -> void:
	if not _draussen(g.o): g.h = 0.0 if absf(g.h) < .01 else lerpf(g.h, 0.0, 1.0 - exp(-dt * 10.0)); return
	if not is_inside_tree() or not bild: return
	var q := PhysicsRayQueryParameters3D.create(mcd.welt(g.o, 1.0), mcd.welt(g.o, -3.0), 1); var t := get_world_3d().direct_space_state.intersect_ray(q); if t.is_empty(): return
	var z: float = (mcd.form.affine_inverse() * (t.position as Vector3)).y; g.h = z if absf(z - g.h) > .5 else lerpf(g.h, z, 1.0 - exp(-dt * 12.0))
## Wem kaeme man mit dem naechsten Schritt zu nah? "" = keinem
func _zu_nah(g: Gast, p: Vector2) -> String:
	var ich := "gast%d" % g.nr
	for n: String in mcd.wege.leute: if n != ich: var o: Vector2 = mcd.wege.leute[n]; var d := o.distance_to(p); if d < .43 and d < o.distance_to(g.o) - .0004: return n
	return ""
## Zwei kommen nicht aneinander vorbei: einer geht kurz zur Seite, laesst den anderen durch und geht dann weiter
func _platz_machen(g: Gast, wer: String) -> void:
	var q := _gast(wer); var o: Vector2 = mcd.wege.leute[wer]; var bahn := PackedVector2Array([o]); if q and not q.fest and q.lauf and q.lauf.lang > q.s: for i in 8: bahn.append(q.lauf.punkt(q.s + i * .22))
	elif mcd.bedienung: for k: Node3D in mcd.bedienung.kraefte: if k.name == wer and k.lauf: for i in 8: bahn.append(k.lauf.punkt(minf(k.lauf.lang, k.s + i * .22)))
	var b := Vector2.INF; var bw := 99.0
	for i in 32:
		var p := g.o + Vector2.from_angle(i * TAU / 16.0) * (.55 if i < 16 else 1.05); if not _draussen(p) and (mcd.wege.luft(p) < .22 or mcd.wege.stuhl_luft(p) < .20 or mcd.wege.stuhl_luft(g.o.lerp(p, .5)) < minf(mcd.wege.stuhl_luft(g.o), .20) - .02 or not mcd.wege.gerade(g.o, p)) or _zu_nah(g, p) != "" or _zu_nah(g, g.o.lerp(p, .4)) != "": continue
		var w := g.o.distance_to(p); for x in bahn: w += maxf(0.0, .62 - x.distance_to(p)) * 6.0
		if w < bw: bw = w; b = p
	g.eng_t = 1.0 if b == Vector2.INF else .0
	if b == Vector2.INF or g.jetzt.is_empty() or g.jetzt[0] != "geh": return
	g.plan.push_front(g.jetzt); g.plan.push_front(["steh", .7]); g.plan.push_front(["geh", b.x, b.y, 0, 0]); g.jetzt = []
func _gast(n: String) -> Gast:
	for g in liste: if "gast%d" % g.nr == n: return g
	return null
func _gang(g: Gast, dt: float) -> bool:
	var rest: float = g.lauf.lang - g.s; var halt := false; var durch: bool = not g.plan.is_empty() and g.plan[0][0] in ["geh", "bestell"] and g.endr == Vector2.ZERO; 
	if durch and rest < .12: return true
	if durch: rest += .8
	var ich := "gast%d" % g.nr; var hinter := 9.0; var nach := g.fern and g.eil > 1.15          # nach: beim Gastgeber ist er schon viel weiter, also nicht warten
	if g.sucht > 0.0:
		var k := int(g.sucht / .8); g.sucht += dt; g.v = move_toward(g.v, 0.0, 3.0 * dt); _ruhe(g, 0.0)
		if int(g.sucht / .8) > k: var t0 := g.sucht; _los(g, g.ziel, g.endr); if g.sucht > 0.0: g.sucht = t0
		return false
	if rest > .30:
		var wer: String = mcd.wege.steht_da(g.o, g.lauf.richtung(g.s, .5), ich, .85); var vorn := _gast(wer)
		var beide: bool = vorn != null and (g.o - vorn.o).dot(vorn.r) > .05          # jeder steht dem anderen im Weg: beide weichen nach rechts aus, der mit der kleineren Nummer geht zuerst
		g.seit_z = .26 if beide and vorn.r.dot(g.r) < -.3 else 0.0
		if beide and vorn.v > .1 and g.nr < vorn.nr or beide and vorn.r.dot(g.r) < -.6 and vorn.v > .1 and (_draussen(g.o) or mcd.wege.luft(g.o + Vector2(g.r.y, -g.r.x) * .32) > .2): pass
		elif vorn and vorn.v > .15 and vorn.r.dot(g.r) > .3: hinter = maxf(vorn.v * .92, .25)          # einer geht voraus: hinterher, nicht hindurch
		elif wer != "" and g.steht_t < 4.0 and not nach:
			halt = true; var k := int(g.steht_t / .9); g.steht_t += dt; if int(g.steht_t / .9) > k: var t0 := g.steht_t; _los(g, g.ziel, g.endr); g.steht_t = t0
			if wer.begins_with("crew") and g.steht_t > .5 and g.steht_t - dt <= .5 and not nach: _platz_machen(g, wer); if g.jetzt.is_empty(): g.steht_t = 0.0; g.v = 0.0; _ruhe(g, 0.0); _stell(g); return false          # die Bedienung hat Vorrang: gleich zur Seite, sonst warten beide aufeinander
		elif wer == "": g.steht_t = 0.0
		if rest < 1.5 and g.endr != Vector2.ZERO and g.voll_t < 40.0 and not nach and liste.any(func(q: Gast) -> bool: return q != g and not q.fest and (q.o.distance_to(g.ziel) < .62 or not q.jetzt.is_empty() and q.jetzt[0] == "geh" and q.ziel.distance_to(g.ziel) < .5 and (q.lauf.lang - q.s < rest or q.lauf.lang - q.s == rest and q.nr < g.nr))): halt = true; g.voll_t += dt          # am Ziel steht noch einer
		if g.o.y < .9 and g.o.y > -1.2 and absf(g.o.x - 4.9) < 1.5 and mcd.has_method("tuer_auf") and _draussen(g.o) != _draussen(g.ziel) and not mcd.tuer_auf(1) and g.tuer_t < 6.0: halt = true; g.tuer_t += dt          # Schiebetuer ist noch zu
	var soll_v := 0.0
	if rest > .01 and not halt: soll_v = minf(g.tempo * g.eil * (.86 if g.tab_an else 1.0), .10 + rest * 1.9); soll_v = minf(soll_v, hinter)
	if rest > .25 and not halt or g.endr == Vector2.ZERO and rest > .01 and not halt:
		var r: Vector2 = g.lauf.richtung(g.s, .28); if r != Vector2.ZERO: var w := g.r.angle_to(r); g.r = g.r.rotated(clampf(w * 6.5, -4.2, 4.2) * dt); soll_v *= clampf(1.35 - absf(w) * .9, .12, 1.0)
	elif rest <= .25 and g.endr != Vector2.ZERO: g.r = g.r.rotated(clampf(g.r.angle_to(g.endr) * 6.0, -3.4, 3.4) * dt)
	g.v = move_toward(g.v, soll_v, 2.8 * dt); if rest < .5: g.seit_z = 0.0
	var s_neu := minf(g.lauf.lang, g.s + g.v * dt); var bahn: Vector2 = g.lauf.punkt(s_neu); var re := Vector2(g.r.y, -g.r.x); var ok: bool = g.seit_z > .01 and (_draussen(bahn) or mcd.wege.luft(bahn + re * (g.seit + .06)) > .20)
	var seit := move_toward(g.seit, g.seit_z if ok else 0.0, dt * (.55 if ok else .9)); var hin := bahn + re * seit; var im_weg := _zu_nah(g, hin)
	if im_weg != "" and g.eng_t < (1.0 if nach else 9.0):
		g.eng_t += dt; g.v = 0.0; _ruhe(g, 0.0); var q := _gast(im_weg)
		if g.eng_t > .45 and (q == null or q.fest or q.v < .05) and (q == null or q.nr < g.nr or g.eng_t > 2.0): _platz_machen(g, im_weg)
		_stell(g); return false
	elif im_weg == "": g.eng_t = maxf(0.0, g.eng_t - dt * .5)
	if g.v > 0.0: g.s = s_neu; g.seit = seit; g.o = hin
	_boden(g, dt); _stell(g); var gehn := "gehen_tablett" if g.tab_an else "gehen"; var stehn := "stehen_tablett" if g.tab_an else "stehen"
	if g.v > .22 and g.clip != gehn: _spiel(g, gehn, .22)
	elif g.v < .14 and g.clip == gehn or g.clip != gehn and g.clip != stehn and g.v < .14: _spiel(g, stehn, .28)
	return rest < .012 and (g.endr == Vector2.ZERO or absf(g.r.angle_to(g.endr)) < .02)
func _nimm(g: Gast) -> bool:
	var hoch := float(g.jetzt[3])
	if g.ph == 0:
		if g.tab == null and g.fig: g.tab = _tablett(g); g.tab.position = Vector3(float(g.jetzt[1]), hoch, -float(g.jetzt[2])); g.tab.rotation.y = dreh(g.r)
		_lass(g); g.ph = 1; _spiel(g, "tablett_theke" if hoch > .95 else "tablett_nimm", .3); g.a = {x = g.tab.transform if g.tab else Transform3D()}
	if g.ph == 1 and g.t > g.dauer * .37:
		g.ph = 2; g.tab_an = true; if g.fig and g.tab: _an_hand(g)
	if g.ph == 2 and g.fig and g.tab: g.a.k = minf(1.0, float(g.a.get("k", 0.0)) + .06)
	if g.t >= g.dauer: _spiel(g, "stehen_tablett", .2); return true
	return false
func _an_hand(g: Gast) -> void: g.tab.reparent(g.fig, true); g.fig.dinge["tablett"] = g.tab
func _abstellen(g: Gast) -> bool:
	var s: Dictionary = _sitze[int(g.jetzt[1])]
	if g.ph == 0: g.ph = 1; _spiel(g, "tablett_nimm", .3, 1.0, true)
	if g.ph == 1 and g.t > g.dauer * .62:
		g.ph = 2; g.tab_an = false; if g.fig and g.tab: g.fig.dinge.erase("tablett"); g.tab.reparent(self, true); g.tab.position = Vector3(g.tab.position.x, .75, g.tab.position.z)
	if g.t >= g.dauer: _spiel(g, "stehen", .2); return true
	return false
func _ziehen(g: Gast, rein: bool) -> bool:
	var s: Dictionary = _sitze[int(g.jetzt[1])]; var n := "stuhl_ziehen_l" if float(s.seite) < 0.0 else "stuhl_ziehen_r"
	if g.ph in [0, 10]: g.ph += 1; g.a = {o = g.o}; _spiel(g, n, .3, 1.0, rein)
	var u := clampf(g.t / g.dauer, 0.0, 1.0); var k := _w(.26, .84, 1.0 - u if rein else u); g.o = (g.a.o as Vector2) + s.r * (.18 * (1.0 - k) if rein else -.18 * k); _stell(g); _stuhl(s, (s.ruhe as Vector2).lerp(s.aus, k))
	if u >= 1.0: _spiel(g, "stehen", .2); return true
	return false
static func _w(a: float, b: float, x: float) -> float: x = clampf((x - a) / (b - a), 0.0, 1.0); return x * x * x * (x * (6.0 * x - 15.0) + 10.0)

# ================================================================ Setzen und Aufstehen
## ph 0 vor den Sitz treten · 1 Haltung · 2 setzen · 3 heranruecken (Stuhl) oder auf der Bank hineindrehen und rutschen · 4 Tablett zurechtziehen
func _setzen(g: Gast, dt: float) -> bool:
	var s: Dictionary = _sitze[int(g.jetzt[1])]; var st: bool = s.stuhl > 0; var o: Vector2 = s.aus if st else s.ein; var r: Vector2 = s.r if st else s.er
	match g.ph:
		0: g.ph = 1; _los(g, o + r * VOR, r)
		1: if _gang(g, dt): g.ph = 2; _spiel(g, "steh_vor", .22)
		2: if g.t > .24: g.ph = 3; g.o = o; g.r = r; g.v = 0.0; g.fest = true; _stell(g); _spiel(g, "setzen", .01)
		3: if g.t >= g.dauer: g.ph = 4; var d: float = (s.w as Vector2).distance_to(o); var w := absf(r.angle_to(s.r)); g.a = {d = maxf(d / .34, w / 1.35), o = o, r = r}; g.z = 0.0; _spiel(g, "ranruecken", .15, 1.0)
		4:
			var u := clampf(g.z / float(g.a.d), 0.0, 1.0); var k := _w(0.0, 1.0, u); g.o = (g.a.o as Vector2).lerp(s.w, k); g.r = (g.a.r as Vector2).rotated((g.a.r as Vector2).angle_to(s.r) * _w(0.0, .8, u)); _stell(g); if st: _stuhl(s, g.o)
			if g.t >= g.dauer and u < 1.0: _spiel(g, "ranruecken", .2)
			if u >= 1.0 and g.t >= g.dauer * .9: g.ph = 5
		5:
			if g.tab == null: return true
			_spiel(g, "tablett_dreh" if s.get("quer", false) else "sitzen_ruhe", .3); g.ph = 6; g.a = {x = g.tab.transform}
		6:
			if g.tab == null: return true
			var quer: bool = s.get("quer", false); g.tab.transform = (g.a.x as Transform3D).interpolate_with(Transform3D(Basis(Vector3.UP, _liegt(s)), zu(s.tab, .75)), _w(.22, .80, g.t / 1.7)); return g.t > (1.7 if quer else 1.4)
	return false
func _aufstehen(g: Gast, dt: float) -> bool:
	var s: Dictionary = _sitze[int(g.jetzt[1])]; var st: bool = s.stuhl > 0; var o: Vector2 = s.aus if st else s.ein; var r: Vector2 = s.r if st else s.er
	match g.ph:
		0:
			_still(g)
			if g.tab and s.get("quer", false): g.ph = 20; _spiel(g, "tablett_dreh", .3); g.a = {x = g.tab.transform}
			else: g.ph = 19
		20:
			if g.tab: g.tab.transform = (g.a.x as Transform3D).interpolate_with(Transform3D(Basis(Vector3.UP, dreh(s.hol_r)), zu(s.tab, .75)), _w(.22, .80, g.t / 1.7))
			if g.t >= 1.7: g.ph = 19
		19: g.ph = 1; g.a = {d = maxf((s.w as Vector2).distance_to(o) / .36, absf(r.angle_to(s.r)) / 1.35), o = g.o, r = g.r}; g.z = 0.0; _spiel(g, "ranruecken", .2, 1.0, true)
		1:
			var u := clampf(g.z / float(g.a.d), 0.0, 1.0); g.o = (g.a.o as Vector2).lerp(o, _w(0.0, 1.0, u)); g.r = (g.a.r as Vector2).rotated((g.a.r as Vector2).angle_to(r) * _w(.2, 1.0, u)); _stell(g); if st: _stuhl(s, g.o)
			if g.t >= g.dauer and u < 1.0: _spiel(g, "ranruecken", .2, 1.0, true)
			if u >= 1.0 and g.t >= g.dauer * .9: g.ph = 2; _spiel(g, "aufstehen", .15)
		2: if g.t >= g.dauer: g.ph = 3; g.o = o + r * VOR; _stell(g); g.fest = false; _spiel(g, "steh_vor", .01)
		3: if g.t > .1: _spiel(g, "stehen", .3); if not st: _platz_weg(g); return true
	if g.ph == 3 and st and g.clip == "stehen": g.ph = 4; _los(g, _neben(s) - s.r * .18, s.r)
	if g.ph == 4: if _gang(g, dt): g.ph = 10
	if g.ph in [10, 11]: if _ziehen(g, true): _platz_weg(g); return true
	return false
func _platz_weg(g: Gast) -> void: if g.platz > 0: mcd.netz.gast_platz(g.platz, false); _frei_ab[g.platz] = _uhr + 20.0; g.platz = 0
func _wegbringen(g: Gast) -> bool:
	if g.ph == 0: g.ph = 1; _spiel(g, "tablett_weg", .3)
	if g.ph == 1 and g.t > g.dauer * .30: g.ph = 2; for w: String in g.ding: if is_instance_valid(g.ding[w]): g.ding[w].queue_free()
	if g.ph == 2 and g.t > g.dauer * .80: g.ph = 3; g.tab_an = false; g.ding = {}; if g.fig and g.tab: g.fig.dinge.erase("tablett"); g.tab.reparent(self, true); var t := g.tab; g.tab = null; get_tree().create_timer(18.0).timeout.connect(func() -> void: if is_instance_valid(t): t.queue_free())
	if g.t >= g.dauer: _spiel(g, "stehen", .25); return true
	return false

# ================================================================ Am Tisch
func _still(g: Gast) -> void: _lass(g); g.tun = ""; g.redet = 0.0; g.kau = 0.0
func _sitzen(g: Gast, dt: float) -> void:
	g.fest = true; if g.ph == 0: g.ph = 1; var s: Dictionary = _sitze[int(g.jetzt[1])]; g.o = s.w; g.r = s.r; _stell(g); g.tun = "ruhe"; g.tun_t = _rng.randf_range(.3, 4.0); if not g.clip.begins_with("sitzen"): _spiel(g, "sitzen_ruhe", .3)
	g.tun_t -= dt; g.kau = maxf(0.0, g.kau - dt); g.redet = maxf(0.0, g.redet - dt); _gesicht(g)
	if g.fig == null: return
	if g.tab == null: _decken(g)
	match g.tun:
		"ruhe": if g.tun_t <= 0.0: _was_nun(g)
		"biss":
			if g.ph == 1 and g.t > g.dauer * .46: g.ph = 2; _weniger(g, "burger"); g.kau = _rng.randf_range(2.4, 4.2)
			elif g.t >= g.dauer: g.ph = 1; g.tun = "halten"; g.tun_t = _rng.randf_range(1.2, 4.5); _spiel(g, "sitzen_essen_halt", .25)
		"nimmt": if g.t >= g.dauer: _biss(g)
		"halten":
			if g.tun_t > 0.0: pass
			elif int(g.vorrat.get("burger", 0)) > 0 and _rng.randf() < .72: _biss(g)
			else: g.tun = "legt"; _spiel(g, "sitzen_essen_nimm", .2, 1.0, true)
		"legt": if g.t >= g.dauer: _zur_ruhe(g, 1.0)
		"pommes":
			if g.ph == 1 and g.t > g.dauer * .56: g.ph = 2; _weniger(g, "pommes"); g.kau = _rng.randf_range(1.2, 2.2)
			elif g.t >= g.dauer:
				g.ph = 1
				if int(g.vorrat.get("pommes", 0)) > 0 and _rng.randf() < .55: _pommes(g)
				else: _zur_ruhe(g, .5)
		"trinkt": if g.t >= g.dauer: _weniger(g, "becher"); _zur_ruhe(g, .8)
		"handy_an": if g.t >= g.dauer: g.tun = "handy"; g.tun_t = _rng.randf_range(6.0, 18.0); _spiel(g, "sitzen_handy", .2, _rng.randf_range(.85, 1.15))
		"handy": if g.tun_t <= 0.0: g.tun = "handy_ab"; _spiel(g, "sitzen_handy_nimm", .25, 1.0, true)
		"handy_ab", "redet": if g.t >= g.dauer: _zur_ruhe(g, .6)
		"hoert": if g.t >= g.dauer:
			_zur_ruhe(g, .6); var p := g.partner; g.antwort = p != null and _rng.randf() < .6          # meistens kommt eine Antwort
			if g.antwort: g.tun_t = _rng.randf_range(.1, .6) + (maxf(0.0, p.dauer - p.t) if p.tun == "redet" else 0.0)
func _zur_ruhe(g: Gast, k: float) -> void: _lass(g); g.ph = 1; g.tun = "ruhe"; g.tun_t = _rng.randf_range(1.5, 5.5) * k; _spiel(g, "sitzen_ruhe", .35, _rng.randf_range(.92, 1.08))
func _biss(g: Gast) -> void: g.tun = "biss"; g.ph = 1; _spiel(g, "sitzen_essen", .2, _rng.randf_range(.92, 1.08))
func _pommes(g: Gast) -> void:
	g.tun = "pommes"; g.ph = 1; _spiel(g, "sitzen_pommes", .25, _rng.randf_range(.92, 1.08)); if not g.fig.dinge.has("happen"): var h := Node3D.new(); g.fig.add_child(h); _kasten(h, Vector3(.0075, .062, .0075), Vector3.ZERO, Color(.90, .72, .30)); h.position.y = -9; g.fig.dinge["happen"] = h
static func _satt(g: Gast) -> bool: return int(g.vorrat.get("burger", 0)) + int(g.vorrat.get("pommes", 0)) + int(g.vorrat.get("becher", 0)) == 0
func _was_nun(g: Gast) -> void:
	var v := g.vorrat; var w := _rng.randf(); var b := int(v.get("burger", 0)); var p := int(v.get("pommes", 0)); var c := int(v.get("becher", 0)); var satt := b + p + c == 0; g.hpause -= 1
	if satt and not g.fern and not g.bleibt and g.bis > 45.0 and (g.partner == null or _satt(g.partner)): g.bis = _rng.randf_range(12.0, 45.0)          # aufgegessen: bald gehen
	if g.partner and g.partner.tun in ["ruhe", "halten"] and g.redet <= 0.0 and (w < .40 or g.antwort): g.antwort = false; _rede(g); return
	g.antwort = false
	if b > 0 and w < .62: g.tun = "nimmt"; _greif(g, "burger"); _spiel(g, "sitzen_essen_nimm", .25)
	elif p > 0 and w < .80: _pommes(g)
	elif c > 0 and w < .90: g.tun = "trinkt"; _greif(g, "becher"); _spiel(g, "sitzen_trinken", .25, _rng.randf_range(.92, 1.08))
	elif (g.partner == null or satt or w > .97) and _handy_frei(g): g.hpause = _rng.randi_range(3, 7); g.tun = "handy_an"; _handy(g); _spiel(g, "sitzen_handy_nimm", .25)
	else: g.tun_t = _rng.randf_range(2.0, 6.0) if satt else _rng.randf_range(1.0, 3.0)
## Nie der halbe Raum am Handy: hoechstens jeder Dritte zugleich, dazwischen Pause
func _handy_frei(g: Gast) -> bool:
	var da := 0; var am := 0
	for q in liste: if q.fest: da += 1; am += 1 if q.tun.begins_with("handy") else 0
	return g.hpause <= 0 and am < maxi(1, da / 3)
func _handy(g: Gast) -> void:
	var h := Node3D.new(); g.fig.add_child(h); _kasten(h, Vector3(.071, .148, .008), Vector3.ZERO, Color(.03, .03, .035)); var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(.065, .14); m.mesh = q; m.position.z = .0045; var f := StandardMaterial3D.new(); f.albedo_color = Color(.30, .42, .52); f.emission_enabled = true; f.emission = Color(.35, .48, .60); f.emission_energy_multiplier = .5; m.material_override = f; h.add_child(m); g.fig.dinge["handy"] = h
func _rede(g: Gast) -> void:
	g.tun = "redet"; var n: String = ["sitzen_reden", "sitzen_reden2"][_rng.randi() % 2]; _spiel(g, n, .3, _rng.randf_range(.92, 1.08)); g.redet = g.dauer * .86; var p := g.partner; p.schau_z = 0.0; p.schau_t = 3.0
	if p.tun == "ruhe": p.tun = "hoert"; _spiel(p, ["sitzen_nicken", "sitzen_nicken", "sitzen_lachen"][_rng.randi() % 3], .5, _rng.randf_range(.7, .95))
func _gesicht(g: Gast) -> void:
	if g.fig == null: return
	var m := 0.0; var x := _uhr * (1.0 + .06 * (g.nr % 5)) + g.nr
	if g.redet > 0.0: m = clampf(.38 + .34 * sin(x * 16.0) + .28 * sin(x * 9.3 + 1.0), 0.0, 1.0) * minf(1.0, g.redet * 3.0)
	elif g.tun == "biss" and g.ph == 1: m = smoothstep(.22, .36, g.t / g.dauer) * (1.0 - smoothstep(.40, .48, g.t / g.dauer))
	elif g.kau > 0.0: m = .10 + .10 * sin(x * 10.5)
	elif g.tun == "pommes": m = .6 * smoothstep(.42, .52, g.t / g.dauer) * (1.0 - smoothstep(.55, .60, g.t / g.dauer))
	g.fig.mund = lerpf(g.fig.mund, m, .4); g.fig.laechle = lerpf(g.fig.laechle, .8 if g.clip == "sitzen_lachen" else (.35 if g.partner and g.redet <= 0.0 and g.partner.redet > 0.0 else 0.0), .06)

# ================================================================ Blicke: alle paar Sekunden woanders hin, einer schaut hoch, wenn der Spieler dicht vorbeigeht
func _blicke(dt: float) -> void:
	_blick_t -= dt; var sp: Variant = mcd.wege.leute.get("spieler")
	if _blick_t <= 0.0:
		_blick_t = .4; _laut_t -= .4
		if sp is Vector2 and _laut_t <= 0.0:          # er spricht laut oder rennt durch den Raum: ein paar schauen hin
			var nz := get_tree().get_first_node_in_group("net"); var st: Variant = nz.get("stimme") if nz else null; var red: float = st.redet(nz.ich) if st is Object and is_instance_valid(st) and st.has_method("redet") else 0.0; var renn: bool = _sp_alt != Vector2.INF and _sp_alt.distance_to(sp) > 1.3 and _sp_alt.distance_to(sp) < 3.5
			if red > .4 or renn: _laut_t = 9.0; horch(mcd.welt(sp, 1.6), .55 if red > .4 else .4)
		_sp_alt = sp if sp is Vector2 else Vector2.INF
		if sp is Vector2:
			for g in liste: if g.fest and g.schau_t < 1.5 and g.o.distance_to(sp) < 1.5 and not g.a.has("sah") and g.tun in ["ruhe", "halten", "handy"]: g.schau_z = clampf(g.r.angle_to((sp as Vector2) - g.o), -1.0, 1.0); g.nick_z = .28; g.schau_t = _rng.randf_range(.6, 1.2); g.a["sah"] = true; _blick_t = 5.0; break
	for g in liste:
		g.schau_t -= dt
		if g.schau_t <= 0.0:
			g.schau_t = _rng.randf_range(1.6, 5.0); g.nick_z = 0.0; g.schau_z = 0.0
			if g.tun in ["ruhe", "halten"] and _rng.randf() < .5 or not g.fest and g.v < .1 and g.jetzt and g.jetzt[0] == "steh": g.schau_z = _rng.randf_range(-.75, .75); g.nick_z = _rng.randf_range(0.0, .22)
			if sp is Vector2 and g.a.has("sah") and g.o.distance_to(sp) > 3.0: g.a.erase("sah")
		if g.fig: g.schau = lerpf(g.schau, g.schau_z, 1.0 - exp(-dt * 5.0)); g.fig.sieh(g.schau); g.fig.nick = lerpf(g.fig.nick, g.nick_z, 1.0 - exp(-dt * 5.0))
var _laut_t := 0.0; var _sp_alt := Vector2.INF
func horch(ort: Vector3, laut := 1.0) -> void:
	var p: Vector2 = mcd.lokal(ort)
	for g in liste: if g.o.distance_to(p) < 9.0 * laut and g.o.distance_to(p) > .3 and _rng.randf() < .75: g.schau_z = clampf(g.r.angle_to(p - g.o), -1.1, 1.1); g.nick_z = .2; g.schau_t = _rng.randf_range(.8, 1.7)

# ================================================================ Mit anderen: der Gastgeber sagt je Gast den laufenden Schritt
func netz_stand() -> Array:
	var l: Array = []
	for g in liste:
		var j: Array = []; for x: Variant in g.jetzt: j.append(snappedf(float(x), .01) if x is float or x is int else x)
		l.append([g.nr, NAMEN.find(g.art), g.farbe, g.zaehl, g.platz, g.partner.nr if g.partner else 0, snappedf(g.o.x, .01), snappedf(g.o.y, .01), int(g.vorrat.get("burger", 0)), int(g.vorrat.get("pommes", 0)), int(g.vorrat.get("becher", 0)), 1 if g.tab_an else 0, j])
	return l
func vom_netz(a: Array) -> void:
	if mcd.netz.fuehrt(): return
	var da := {}
	for x: Variant in a.slice(0, 12):
		if not x is Array or x.size() < 13 or not x[12] is Array: continue
		for i in 12: if not (x[i] is float or x[i] is int) or not is_finite(float(x[i])): return
		var n := int(x[0]); da[n] = true; var g: Gast = null
		for q in liste: if q.nr == n: g = q
		var j := _pruef(x[12]); if j.is_empty(): continue
		if g == null:
			if liste.size() >= 12: continue
			g = Gast.new(); g.nr = n; g.fern = true; g.art = NAMEN[clampi(int(x[1]), 0, NAMEN.size() - 1)]; g.farbe = clampi(int(x[2]), 0, FARBEN.size() - 1); g.lauf = Wege.Lauf.new(); g.tempo = float(TEMPO.get(g.art, 1.15)); g.o = Vector2(clampf(x[6], -30, 46), clampf(x[7], -30, 40)); g.zaehl = -1; g.vorrat = {burger = clampi(int(x[8]), 0, 5), pommes = clampi(int(x[9]), 0, 6), becher = clampi(int(x[10]), 0, 5)}; g.tab_an = int(x[11]) == 1; liste.append(g)
		g.fern = true; g.platz = clampi(int(x[4]), 0, _sitze.size())
		if g.zaehl != int(x[3]):
			g.zaehl = int(x[3]); g.plan = [j] if g.jetzt.is_empty() and g.plan.is_empty() or j[0] == "sitz" else g.plan.slice(-3) + [j]; if g.jetzt and (g.jetzt[0] in ["sitz", "steh", "tipp"] or g.plan.size() > 3): g.jetzt = []
			if g.jetzt and g.jetzt[0] == "geh" and g.plan.all(func(q: Array) -> bool: return q[0] == "geh"): g.plan = [j]; g.jetzt = []          # nur Wege offen: gleich zum neuesten Ziel
			if j[0] == "sitz" or g.o.distance_to(Vector2(x[6], x[7])) > 7.0: g.o = Vector2(clampf(x[6], -30, 46), clampf(x[7], -30, 40)); g.jetzt = []; g.plan = [j]
		for q in liste: if q.nr == int(x[5]): g.partner = q
		var noch: bool = not g.jetzt.is_empty() and g.jetzt[0] == "geh" and not g.plan.is_empty()
		g.eil = clampf(1.16 + g.o.distance_to(Vector2(x[6], x[7])) * .06, 1.16, 1.4) if noch else 1.0 if j[0] != "geh" else clampf(1.0 + (g.o.distance_to(Vector2(j[1], j[2])) - Vector2(x[6] - j[1], x[7] - j[2]).length()) * .14, .85, 1.4)          # hinterher: etwas schneller, voraus: langsamer
	for g: Gast in liste.duplicate(): if not da.has(g.nr): _fort(g)
func _pruef(j: Array) -> Array:
	if j.is_empty() or not j[0] is String or not j[0] in ["geh", "tipp", "steh", "nimm", "stell", "zieh", "setz", "sitz", "auf", "weg", "fort"]: return []
	for i in range(1, j.size()): if not (j[i] is float or j[i] is int) or not is_finite(float(j[i])) or absf(float(j[i])) > 400.0: return []
	if j.size() - 1 < int({geh = 4, tipp = 2, steh = 1, nimm = 5, stell = 1, zieh = 1, setz = 1, sitz = 1, auf = 1, weg = 1, fort = 0}[j[0]]): return []
	if j[0] in ["stell", "zieh", "setz", "sitz", "auf"] and (not _sitze.has(int(j[1])) or j[0] == "zieh" and int(_sitze[int(j[1])].stuhl) == 0 or j[0] in ["setz", "auf", "stell"] and not _sitze[int(j[1])].leicht): return []
	return j
