extends Control
## ANZEIGE WAEHREND DER FAHRT. Liest Game.player.st / Events, aendert nichts. Einstellung hud: voll | wenig | aus.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Tacho := preload("res://scripts/ui/tacho.gd")
const Mini := preload("res://scripts/ui/minikarte.gd")
const Weg := preload("res://scripts/jobs/strecke.gd")
const RAND := 40.0
const DEFEKT := {motor = "motor", zug = "kette", auspuff = "auspuff", antrieb = "ritzel", reifen = "reifen", bremse = "bremsen", fahrwerk = "daempfer", licht = "scheinwerfer", rahmen = "warnung", kennzeichen = "kennzeichen"}
const HILFE := [["gas", "Gas geben"], ["bremse", "Bremsen, rückwärts"], ["gewicht_hinten", "Nach hinten: Wheelie"], ["kupplung", "Halten, Gas, loslassen: poppt hoch"], ["vorderbremse", "Vorderbremse: Stoppie"], ["interagieren", "Benutzen, reden"], ["karte", "Karte"], ["handy", "Handy: Aufträge, Markt"], ["reset", "Zurück auf die Straße"], ["kamera", "Kamera, halten = Blick zurück"], ["schaltmodus", "Automatik an oder aus"]]
var ui: Node
var tacho: Control; var mini: Control; var _z := Control.new(); var _hilfe: Control
var auftrag := {}                          ## letzter Stand aus mission_started/updated
var ziel := Vector2.INF; var ziel_name := ""  ## eigenes Ziel von der Karte (setze_ziel)
var _aa := 0.0; var _geld := 0.0; var _delta := 0; var _delta_t := 0.0; var _polizei := 0.0; var _pol_t := 0.0; var _stufe := 0; var _wh := [0.0, 0.0, 0.0]; var _wha := 0.0; var _wh_best := 0.0
var _ka := 0.0; var _kp := 0.0; var _kpuls := 0.0; var _kende := []; var _kende_t := 0.0; var _t := 0.0; var _st_t := 0.0; var _strasse := ""; var _limit := 0; var _defekt: Array = []; var _def_t := 0.0; var _za := 0.0; var _zt := ""; var _weg_t := 0.0; var _sturz := 0.0; var _stunde := 15.0; var _rot := 0.0; var _strasse_a := 0.0; var _wege_ort := Vector2.INF; var _tat := {}
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; add_to_group("hud"); add_to_group("zt_tasten"); mini = Mini.new(132.0); tacho = Tacho.new(300.0); _z.set_anchors_preset(PRESET_FULL_RECT); _z.mouse_filter = MOUSE_FILTER_IGNORE; _z.draw.connect(_male); add_child(mini); add_child(tacho); add_child(_z); resized.connect(_ordne)
func _ready() -> void:
	Events.money_changed.connect(_geld_neu)
	Events.mission_started.connect(func(d: Dictionary) -> void: auftrag = d; _weg_t = 0.0); Events.mission_updated.connect(func(d: Dictionary) -> void: auftrag = d); Events.mission_ended.connect(func(_d: Dictionary, _o: bool) -> void: auftrag = {}; _weg_t = 0.0)
	Events.police_seen.connect(func(a: float) -> void: _polizei = a; if a > 0.0: _pol_t = 1.2); Events.wanted_changed.connect(func(n: int) -> void: _stufe = n)
	Events.wheelie_live.connect(_wheelie)
	Events.crash.connect(func(i: float, _p: Vector3) -> void: if i > 3.0: _sturz = 1.0); Events.respawned.connect(func() -> void: _sturz = 0.0); Events.time_changed.connect(func(h: float) -> void: _stunde = h)
	Events.bike_config_changed.connect(func() -> void: _def_t = 0.0); _wirtschaft.call_deferred(); _ordne()
func _geld_neu(v: int, d: int) -> void:
	if d == 0: _geld = v; return
	_delta = _delta + d if _delta_t > 0.0 else d; _delta_t = 2.6
func _wheelie(m: float, s: float, a: float) -> void:
	if m > 0.0: _wh = [m, s, a]; _wha = 1.0; _wh_best = maxf(_wh_best, m)
	else: _wha = minf(_wha, .99)
func _wirtschaft() -> void:
	var e := get_tree().get_first_node_in_group("economy"); if e == null: return
	e.kombo_neu.connect(func(_k: Dictionary) -> void: _kpuls = 1.0; _kende_t = 0.0); e.kombo_ende.connect(func(p: int, g: int) -> void: _kende = [p, g]; _kende_t = 2.4 if p > 0 else 1.0)
func neu_start(hilfe: bool) -> void:
	_geld = float(Game.state.get("money", 0)); _delta_t = 0.0; _stufe = 0; _polizei = 0.0; _wha = 0.0; auftrag = {}; ziel = Vector2.INF; _stunde = float(Game.state.get("hour", 15.0)); if hilfe: hilfe_zeigen()
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary: auftrag = j.current
func neu() -> void: if _hilfe: _hilfe.queue_free(); _hilfe = null; hilfe_zeigen()
func _ordne() -> void: mini.position = Vector2(RAND, size.y - 264 - RAND); tacho.position = Vector2(size.x - 300 - RAND + 6, size.y - 300 - RAND + 14); mini.pivot_offset = Vector2(0, 264); if _hilfe: _hilfe.position = Vector2(RAND, size.y * .5 - _hilfe.size.y * .5 - 40)
func setze_ziel(p: Vector2, name_ := "") -> void: ziel = p; ziel_name = name_; _weg_t = 0.0
func zone_neu() -> void: _za = minf(_za, .4)
func hilfe_zeigen(sek := 18.0) -> void:
	if _hilfe: return
	var k := B.Flaeche.new(20); _hilfe = k; var v := B.spalte(9); k.add_child(v); v.add_child(Stil.label("SO FÄHRST DU", "klein", Stil.AKZENT)); for h: Array in HILFE: v.add_child(B.Taste.new(h[0], h[1], 27))
	add_child(k); k.size = Vector2.ZERO; _ordne.call_deferred(); Stil.herein(k, Vector2(-30, 0), .6); await get_tree().create_timer(sek).timeout; if is_instance_valid(k) and k == _hilfe: _hilfe = null; Stil.hinaus(k, Vector2(-20, 0), Stil.LANG)

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	if not visible: return
	var art := str(Game.settings.get("hud", "voll")); if art == "aus": mini.visible = false; tacho.visible = false; _z.queue_redraw(); return
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); _t += dt; var b: Node3D = Game.player; var da: bool = is_instance_valid(b) and b.is_inside_tree() and b.get("st") != null; mini.visible = da and art == "voll"; tacho.visible = da
	var soll := float(Game.state.get("money", 0)); _geld = lerpf(_geld, soll, 1.0 - exp(-dt * 7.0)) if absf(_geld - soll) > .6 else soll; _delta_t = maxf(0.0, _delta_t - dt)
	_pol_t = maxf(0.0, _pol_t - dt) if _polizei <= 0.0 else 1.2; _aa = move_toward(_aa, 1.0 if not auftrag.is_empty() or ziel != Vector2.INF else 0.0, dt * 5.0); if _wha < 1.0: _wha = maxf(0.0, _wha - dt * 1.1)
	_kpuls = move_toward(_kpuls, 0.0, dt * 5.0); _kende_t = maxf(0.0, _kende_t - dt); _sturz = maxf(0.0, _sturz - dt * .16)
	var e := get_tree().get_first_node_in_group("economy"); var laeuft: bool = e != null and e.kombo.laeuft; _ka = move_toward(_ka, 1.0 if laeuft else 0.0, dt * 6.0); if laeuft: _kp = lerpf(_kp, float(e.kombo.punkte), 1.0 - exp(-dt * 12.0))
	elif _ka <= 0.0: _kp = 0.0
	var zt: String = ui.zone_text() if ui else ""; if zt != "": _zt = zt
	_za = move_toward(_za, 1.0 if zt != "" and ui.zone_frei() else 0.0, dt * 6.0)
	if da: tacho.aktualisiere(b, dt); if mini.visible: mini.aktualisiere(b, dt)
	if da: _umgebung(b, dt)
	_z.queue_redraw()
func ziel_ort() -> Vector2: var z: Variant = auftrag.get("ziel", auftrag.get("ort")); return z if z is Vector2 and z != Vector2.ZERO else ziel
func _umgebung(b: Node3D, dt: float) -> void:
	var p := Vector2(b.global_position.x, b.global_position.z); _st_t -= dt; _def_t -= dt; _weg_t -= dt
	if _st_t <= 0.0:
		_st_t = .3; var r := Geo.road_near(p, 16.0, func(x: Dictionary) -> bool: return not x.k in ["footway", "path", "steps"] and not x.get("t", 0)); var n := str(r.get("name", "")); if n != "" and n != _strasse: _strasse = n; _strasse_a = 0.0
		if r.is_empty() and Geo.road_near(p, 45.0).is_empty(): _strasse = "Gelände"
		_limit = tempolimit(r, p)
	_strasse_a = minf(1.0, _strasse_a + dt * 4.0)
	if _def_t <= 0.0:
		_def_t = .25; var v: Variant = b.get("verschleiss"); if not is_instance_valid(v): v = get_tree().get_first_node_in_group("verschleiss")
		_defekt = v.anzeige() if is_instance_valid(v) and v.has_method("anzeige") else []; _tat = v.aktion() if is_instance_valid(v) and v.has_method("aktion") else {}
	var z := ziel_ort(); mini.ziel = z; mini.ziel_farbe = auftrag.get("farbe", Stil.AKZENT) if not auftrag.is_empty() else Stil.AKZENT; mini.ziel_symbol = str(auftrag.get("symbol", "ziel")) if not auftrag.is_empty() else "ziel"
	if z == Vector2.INF: mini.weg = PackedVector2Array(); return
	if auftrag.is_empty() and p.distance_to(z) < 14.0: ziel = Vector2.INF; Events.toast.emit("Angekommen", ziel_name, "ok"); return
	if _weg_t <= 0.0 or p.distance_to(_wege_ort) > 25.0:
		_weg_t = 2.5; _wege_ort = p; var s: Variant = auftrag.get("strecke"); mini.weg = s if s is PackedVector2Array and s.size() > 1 else Weg.route(p, z).get("pts", PackedVector2Array())
	while mini.weg.size() > 2 and p.distance_to(mini.weg[0]) > p.distance_to(mini.weg[1]): mini.weg.remove_at(0)
static var _haus := {}
static func innerorts(p: Vector2) -> bool:
	if _haus.is_empty(): for g: Dictionary in Geo.buildings: var c := Vector2i((Vector2(g.c[0], g.c[1]) / 64.0).floor()); _haus[c] = int(_haus.get(c, 0)) + 1
	var c := Vector2i((p / 64.0).floor()); var n := 0
	for y in range(-1, 2): for x in range(-1, 2): n += int(_haus.get(c + Vector2i(x, y), 0))
	return n >= 12
## Tempolimit wie bei der Streife (life/police_netz.gd). 0 = keins, 7 = Spielstrasse
static func tempolimit(r: Dictionary, p: Vector2) -> int:
	if r.is_empty(): return 0
	var x: Dictionary = Geo.map.roads[r.road]; if x.get("v") != null: return int(x.v)
	match str(x.k):
		"living_street": return 7
		"motorway_link": return 80
		"secondary", "tertiary": return 50 if innerorts(p) else 100
		"residential": return 50
	return 0

# ------------------------------------------------------------------ Zeichnen
var flaechen: Array[Rect2] = []            ## Tafeln des letzten Bildes (fuer dev/test_ui.gd)
func _tafel(r: Rect2, a := 1.0, f := Color(.050, .057, .071, .80)) -> void: flaechen.append(r); _z.draw_style_box(Stil.box(Color(f.r, f.g, f.b, (f.a if not Stil.kontrast else .97) * snappedf(a, .05)), 10, Color(1, 1, 1, .08 * a)), r)
func _male() -> void:
	flaechen.clear(); var art := str(Game.settings.get("hud", "voll")); if art == "aus": _hinweis(); return
	_oben_rechts(); if _aa > .01: _auftrag()
	if art == "voll": _strasse_malen()
	_defekte(); _flicken(); _trick(); _hinweis()
	if _sturz > .02: _sturz_malen()
func _oben_rechts() -> void:
	var x := size.x - RAND; var y := RAND; var t := Stil.geld(roundi(_geld)); var bg := Z.breite(t, Stil.zahl_fett(), 38); var u := Stil.uhr(_stunde); var bu := Z.breite(u, Stil.zahl(), 24); var b := bg + bu + 74.0
	_tafel(Rect2(x - b, y, b, 58)); Z.schreibe(_z, u, Vector2(x - b + 20, y + 38), Stil.zahl(), 24, Stil.TEXT2); _z.draw_rect(Rect2(x - b + 20 + bu + 16, y + 15, 1, 28), Color(1, 1, 1, .14)); Z.schreibe(_z, t, Vector2(x - 20, y + 42), Stil.zahl_fett(), 38, Stil.TEXT, 2)
	if _delta_t > 0.0: var a := clampf(_delta_t / .5, 0, 1); Z.schreibe(_z, Stil.plus(_delta), Vector2(x - 20, y + 88 - (1.0 - Stil.sanft((2.6 - _delta_t) * 4.0)) * 12), Stil.zahl_fett(), 28, Color(Stil.gut() if _delta > 0 else Stil.schlecht(), a), 2)
	# Polizei: Auge fuellt sich mit dem Verdacht, bei Verfolgung Sterne
	var pa := clampf(_pol_t / .5, 0, 1); if _stufe > 0: pa = 1.0
	if pa <= 0.01: return
	var px := x - b - 16.0; var blink := fmod(_t, .7) < .35 and not Stil.ruhig
	if _stufe > 0:
		var n := 5 if str(Game.settings.get("polizei", "locker")) == "hart" else 2; var bb := 40.0 + n * 34 + 44; _tafel(Rect2(px - bb, y, bb, 58), 1.0, Color(.05, .09, .19, .90) if blink else Color(.17, .05, .06, .90)); Sym.male(_z, "polizei", Vector2(px - bb + 32, y + 29), 30, Color("#a9c8ff") if blink else Color("#ffb1a9"))
		for i in n: Sym.male(_z, "stern", Vector2(px - bb + 74 + i * 34, y + 29), 27, Stil.AKZENT if i < _stufe else Color(1, 1, 1, .16))
	else:
		var f := Stil.TEXT.lerp(Stil.AKZENT, clampf(_polizei * 2.0, 0, 1)).lerp(Stil.schlecht(), clampf(_polizei * 2.0 - 1.0, 0, 1)); var tt := "Die Streife schaut" if _polizei > .5 else ""; var tb := Z.breite(tt, Stil.inter(600), 16) + 22.0 if tt != "" else 0.0; _tafel(Rect2(px - 58 - tb, y, 58 + tb, 58), pa); var m := Vector2(px - 29, y + 29); _z.draw_arc(m, 23, 0, TAU, 40, Color(1, 1, 1, .12 * pa), 3.5, true); if _polizei > .01: _z.draw_arc(m, 23, -PI * .5, -PI * .5 + TAU * minf(_polizei, 1.0), 40, Color(f, pa), 3.5, true)
		Sym.male(_z, "auge", m, 27 + (2.0 * sin(_t * 9.0) if _polizei > .6 and not Stil.ruhig else 0.0), Color(f, pa)); if tt != "": Z.schreibe(_z, tt, Vector2(px - 60, y + 35), Stil.inter(600), 16, Color(f, pa), 2)

func _auftrag() -> void:
	var a := Stil.sanft(_aa); var d := auftrag; var eig := d.is_empty(); var f: Color = d.get("farbe", Stil.AKZENT) if not eig else Stil.AKZENT; var x := RAND - (1.0 - a) * 60.0; var y := RAND; var b := 470.0; var z := ziel_ort(); var p: Node3D = Game.player
	var bal: Array = []; if float(d.get("zustand", -1.0)) >= 0.0 and d.get("geladen", false): bal.append(["Ware", float(d.zustand), Stil.status(float(d.zustand))])
	if float(d.get("waerme", -1.0)) >= 0.0: bal.append(["Warm", float(d.waerme), Color("#ff7a3d").lerp(Color("#5aa7ff"), 1.0 - float(d.waerme))])
	if float(d.get("fuellung", 0.0)) > .01: bal = [["Laden" if d.get("typ", "") == "abholen" else "Abgeben", float(d.fuellung), Stil.AKZENT]]
	var h := 92.0 + bal.size() * 22.0; _tafel(Rect2(x, y, b, h), a); _z.draw_style_box(Stil.box(Color(f, snappedf(a, .05)), 2), Rect2(x, y + 14, 4, h - 28)); _z.draw_circle(Vector2(x + 48, y + 46), 25, Color(f, .18 * a), true, -1, true); Sym.male(_z, str(d.get("symbol", "ziel")) if not eig else "ziel", Vector2(x + 48, y + 46), 30, Color(f, a))
	var zr := float(d.get("zeit_rest", -1.0)); var bz := 0.0; if zr >= 0.0: var tz := Stil.dauer(zr); bz = Z.breite(tz, Stil.zahl_fett(), 30) + 16; var eng := zr < 15.0; Z.schreibe(_z, tz, Vector2(x + b - 18, y + 38), Stil.zahl_fett(), 30, Color(Stil.schlecht() if eng and (fmod(_t, .6) < .4 or Stil.ruhig) else Stil.TEXT, a), 2)
	var titel := str(d.get("titel", d.get("name", ""))) if not eig else (ziel_name if ziel_name != "" else "Dein Ziel"); if int(d.get("schritte", 1)) > 1: titel += "  %d/%d" % [int(d.get("schritt", 1)), int(d.schritte)]
	Z.schreibe(_z, titel, Vector2(x + 88, y + 37), Stil.kopf(), 25, Color(Stil.TEXT, a), 0, b - 106 - bz); var tx := x + 88.0
	if z != Vector2.INF and is_instance_valid(p) and p.is_inside_tree():
		var q := Vector2(p.global_position.x, p.global_position.z); var rest := float(d.get("rest_m", -1.0)); if rest < 0.0: rest = _weglaenge(q, z)
		var fw := -p.global_basis.z; var nx := z; if mini.weg.size() > 2: var s := 0.0; for i in range(1, mini.weg.size()): s += mini.weg[i].distance_to(mini.weg[i - 1]); nx = mini.weg[i]; if s > 24.0: break
		_rot = lerp_angle(_rot, (nx - q).angle() - Vector2(fw.x, fw.z).angle(), .15); _z.draw_set_transform(Vector2(tx + 9, y + 62), _rot, Vector2.ONE); Sym.male(_z, "pfeil", Vector2.ZERO, 20, Color(f, a)); _z.draw_set_transform(Vector2.ZERO); tx += 28; tx += Z.schreibe(_z, Stil.strecke(rest), Vector2(tx, y + 69), Stil.zahl_fett(), 22, Color(f, a)) + 12
	Z.schreibe(_z, str(d.get("hinweis", d.get("text", ""))) if not eig else "Folge der Linie auf der Minikarte", Vector2(tx, y + 68), Stil.inter(), 16, Color(Stil.TEXT2, a), 0, x + b - 18 - tx)
	for i in bal.size(): var yy := y + 90 + i * 22; Z.schreibe(_z, bal[i][0], Vector2(x + 88, yy + 6), Stil.klein(), 15, Color(Stil.TEXT2, a)); _z.draw_style_box(Stil.box(Color(Stil.FLAECHE3, a), 3), Rect2(x + 150, yy - 2, b - 170, 6)); if bal[i][1] > .02: _z.draw_style_box(Stil.box(Color(bal[i][2], a), 3), Rect2(x + 150, yy - 2, (b - 170) * clampf(bal[i][1], 0, 1), 6))
func _weglaenge(p: Vector2, z: Vector2) -> float:
	if mini.weg.size() < 2: return p.distance_to(z)
	var s := p.distance_to(mini.weg[0]); for i in range(1, mini.weg.size()): s += mini.weg[i].distance_to(mini.weg[i - 1])
	return s
func _strasse_malen() -> void:
	if not mini.visible: return
	var x := RAND + 264.0 + 14.0; var y := size.y - RAND - 44.0; var g := _strasse; if g == "": return
	if _limit > 0:
		var zu: bool = tacho.kmh / (1.0 if Tacho.metrisch() else .621) > _limit + 6.0; var m := Vector2(x + 22, y + 22); if zu: _z.draw_circle(m, 26 + (1.5 * sin(_t * 8.0) if not Stil.ruhig else 0.0), Color(Stil.schlecht(), .30), true, -1, true)
		if _limit == 7: _z.draw_style_box(Stil.box(Color("#2b66b8"), 5, Color.WHITE), Rect2(x, y, 44, 44)); Sym.male(_z, "leute", m, 30)
		else: _z.draw_circle(m, 22, Color("#c8102e"), true, -1, true); _z.draw_circle(m, 16.5, Color.WHITE, true, -1, true); Z.schreibe(_z, str(_limit), m + Vector2(0, 7.5), Stil.kopf(), 22 if _limit < 100 else 18, Color("#15171b"), 1)
		x += 56
	var b := Z.breite(g, Stil.kopf(), 21) + 32; _tafel(Rect2(x, y + 2, b, 40), 1.0); Z.schreibe(_z, g, Vector2(x + 16, y + 29), Stil.kopf(), 21, Color(Stil.TEXT, _strasse_a))
func _defekte() -> void:
	if _defekt.is_empty() or not tacho.visible: return
	var x: float = tacho.position.x - 8.0; var y: float = size.y - RAND - 48.0; var l: Array = _defekt.duplicate(); l.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return int(p.stufe) > int(q.stufe)); var mehr := maxi(0, l.size() - 2)
	if mehr > 0: l.resize(2)                   # hoechstens zwei Symbole, der Rest als kleine Zahl daneben
	for i in l.size():
		var d: Dictionary = l[i]; var rot := int(d.stufe) >= 2; var f := Stil.schlecht() if rot else Stil.AKZENT; var q := Rect2(x - 48 - i * 56, y, 48, 48); _z.draw_style_box(Stil.box(Color(.05, .057, .071, .86), 10, Color(f, .75), 2), q); var a := 1.0 if not rot or Stil.ruhig else .65 + .35 * sin(_t * 6.0); Sym.male(_z, DEFEKT.get(str(d.gruppe), "warnung"), q.get_center(), 28, Color(f, a))
	if mehr > 0: var q := Rect2(x - 48 - 2 * 56 + 10, y + 9, 38, 30); _z.draw_style_box(Stil.box(Color(.05, .057, .071, .80), 15, Color(1, 1, 1, .12)), q); Z.schreibe(_z, "+%d" % mehr, q.get_center() + Vector2(0, 7), Stil.zahl_fett(), 19, Stil.TEXT, 1)
	var sl: Dictionary = _defekt[0]; for d: Dictionary in _defekt: if int(d.stufe) > int(sl.stufe): sl = d
	_schatten(str(sl.name), Vector2(x, y - 12), Stil.inter(600), 16, Stil.schlecht().lerp(Color.WHITE, .25) if int(sl.stufe) >= 2 else Stil.AKZENT, 2)
## Am Strassenrand flicken (verschleiss.aktion()): Taste halten, Balken laeuft
func _flicken() -> void:
	if _tat.is_empty() or _sturz > .02 and Game.player.st.crashed: return
	var ta := Z.taste_name("interagieren"); var kb := Z.kappenbreite(ta, 34); var t := str(_tat.get("text", _tat.get("name", "Flicken"))); var u := "Halten zum Flicken" if float(_tat.get("fortschritt", 0.0)) <= .0 else str(_tat.get("name", "")); var b := maxf(Z.breite(t, Stil.kopf(), 23), Z.breite(u, Stil.inter(), 15)) + kb + 58; var r := Rect2(size.x * .5 - b * .5, size.y * .58, b, 66); _tafel(r, 1.0, Color(.050, .057, .071, .90))
	Z.tastenkappe(_z, ta, r.position + Vector2(16, 14), 34); Z.schreibe(_z, t, r.position + Vector2(30 + kb, 30), Stil.kopf(), 23, Stil.TEXT); Z.schreibe(_z, u, r.position + Vector2(30 + kb, 50), Stil.inter(), 15, Stil.TEXT2); var fo := clampf(float(_tat.get("fortschritt", 0.0)), 0, 1); if fo > .0: _z.draw_rect(Rect2(r.position + Vector2(10, 61), Vector2((b - 20) * fo, 3)), Stil.AKZENT)
func _schatten(t: String, p: Vector2, f: Font, g: int, c: Color, ausr := 1) -> void: Z.schreibe(_z, t, p + Vector2(0, 2), f, g, Color(0, 0, 0, .55 * c.a), ausr); Z.schreibe(_z, t, p, f, g, c, ausr)
func _trick() -> void:
	var m := size.x * .5; var y := maxf(size.y * .17, 172.0); var e := get_tree().get_first_node_in_group("economy")
	if _ka > .01 and e:
		var k: Dictionary = e.kombo; var a := Stil.sanft(_ka); var g := int(66 * (1.0 + .12 * _kpuls * (0.0 if Stil.ruhig else 1.0))); var t := Stil.tausender(roundi(_kp)); var b := Z.breite(t, Stil.gross(), g); var fk := "×" + Stil.komma(float(k.faktor), 1 if fmod(float(k.faktor), 1.0) > .01 else 0); var bf := Z.breite(fk, Stil.gross(), 34) if float(k.faktor) > 1.0 else 0.0
		_schatten(t, Vector2(m - (bf + 22 if bf > 0 else 0.0) * .5, y), Stil.gross(), g, Color(Color.WHITE, a)); if bf > 0.0: var r := Rect2(m + b * .5 - (bf + 22) * .5 + 12, y - 38, bf + 20, 40); Z.schraege(_z, r, Color(Stil.AKZENT, a)); Z.schreibe(_z, fk, r.get_center() + Vector2(4, 12), Stil.gross(), 34, Color(Stil.AUF_AKZENT, a), 1)
		_schatten(str(k.text), Vector2(m, y + 30), Stil.kopf(), 24, Color(Stil.TEXT, a)); _z.draw_rect(Rect2(m - 90, y + 42, 180, 4), Color(0, 0, 0, .4 * a)); _z.draw_rect(Rect2(m - 90 * float(k.rest), y + 42, 180 * float(k.rest), 4), Color(Stil.AKZENT, a))
	elif _kende_t > 0.0 and _kende.size() == 2:
		var a := clampf(_kende_t / .5, 0, 1)
		if _kende[0] > 0: _schatten("+" + Stil.tausender(_kende[0]), Vector2(m, y), Stil.gross(), 58, Color(Stil.AKZENT, a))
		if _kende[1] > 0: _schatten(Stil.plus(_kende[1]), Vector2(m, y + 32), Stil.zahl_fett(), 27, Color(Stil.gut(), a))
		if _kende[0] <= 0: _schatten("VERLOREN", Vector2(m, y), Stil.gross(), 46, Color(Stil.schlecht(), a))
	if _wha > .01:
		var yy := y + 104.0; var a := clampf(_wha * 2.0, 0, 1); var b := 300.0; var r := Rect2(m - b * .5, yy, b, 10); var pl: Node3D = Game.player; var bal := float(pl.get("pitch_bal")) if is_instance_valid(pl) and pl.get("pitch_bal") != null else 0.0; var x := clampf(-bal / .42, -1.0, 1.0); var gut := absf(x) < .28
		_tafel(Rect2(m - b * .5 - 22, yy - 46, b + 44, 82), a, Color(.05, .057, .071, .66)); Z.schreibe(_z, "WHEELIE", Vector2(m - b * .5, yy - 15), Stil.gross(), 25, Color(Stil.TEXT, a)); Z.schreibe(_z, "%d m" % int(_wh[0]), Vector2(m + b * .5, yy - 14), Stil.zahl_fett(), 30, Color(Stil.AKZENT, a), 2); Z.schreibe(_z, Stil.komma(_wh[1]) + " s", Vector2(m + b * .5 - Z.breite("%d m" % int(_wh[0]), Stil.zahl_fett(), 30) - 14, yy - 15), Stil.zahl(), 21, Color(Stil.TEXT2, a), 2)
		_z.draw_style_box(Stil.box(Color(Stil.FLAECHE3, snappedf(a, .1)), 5), r); _z.draw_style_box(Stil.box(Color(Stil.gut(), snappedf(.75 * a, .05)), 4), Rect2(m - b * .14, yy, b * .28, 10)); _z.draw_style_box(Stil.box(Color(Stil.schlecht(), snappedf(.6 * a, .05)), 4), Rect2(m + b * .36, yy, b * .14, 10)); _z.draw_circle(Vector2(m + x * b * .5, yy + 5), 9, Color(0, 0, 0, .5 * a), true, -1, true); _z.draw_circle(Vector2(m + x * b * .5, yy + 5), 7.5, Color(Color.WHITE if gut else Stil.AKZENT, a), true, -1, true)
		Z.schreibe(_z, "%d°" % roundi(rad_to_deg(float(pl.st.pitch)) if is_instance_valid(pl) and pl.get("st") != null else 0.0), Vector2(m + 3, yy + 31), Stil.zahl_fett(), 21, Color(Color.WHITE if gut else Stil.AKZENT, a), 1)
		Z.schreibe(_z, "flach", Vector2(m - b * .5, yy + 27), Stil.klein(), 14, Color(Stil.TEXT3, a)); Z.schreibe(_z, "kippt", Vector2(m + b * .5, yy + 27), Stil.klein(), 14, Color(Stil.TEXT3, a), 2)
func _hinweis() -> void:
	if _za < .01 or _zt == "": return
	var a := Stil.sanft(_za); var ta := Z.taste_name("interagieren"); var kb := Z.kappenbreite(ta, 34); var n := str(ui.zone_daten.get("titel", ui.zone_daten.get("name", ""))) if ui else ""; var b := maxf(Z.breite(_zt, Stil.kopf(), 25) + kb + 56, Z.breite(n, Stil.inter(), 15) + kb + 56); var r := Rect2(size.x * .5 - b * .5, size.y * .70 + (1.0 - a) * 14, b, 62 if n != "" else 54); _tafel(r, a, Color(.050, .057, .071, .90)); Z.tastenkappe(_z, ta, r.position + Vector2(16, r.size.y * .5 - 17), 34)
	Z.schreibe(_z, _zt, r.position + Vector2(30 + kb, 30 if n != "" else 35), Stil.kopf(), 25, Color(Stil.TEXT, a)); if n != "": Z.schreibe(_z, n, r.position + Vector2(30 + kb, 50), Stil.inter(), 15, Color(Stil.TEXT2, a))
func _sturz_malen() -> void:
	var a := clampf(_sturz, 0, 1); var c := Color(.45, .03, .02, .42 * a); var o := Color(c, 0.0); var h := size.y * .24; var w := size.x * .13
	for q: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, h), Vector2(0, h)], [Vector2(0, size.y), size, Vector2(size.x, size.y - h), Vector2(0, size.y - h)], [Vector2.ZERO, Vector2(0, size.y), Vector2(w, size.y), Vector2(w, 0)], [Vector2(size.x, 0), size, Vector2(size.x - w, size.y), Vector2(size.x - w, 0)]]: _z.draw_polygon(PackedVector2Array(q), PackedColorArray([c, c, o, o]))
	var p: Node3D = Game.player; if is_instance_valid(p) and p.get("st") != null and p.st.crashed and _sturz < .85: var t := "Aufstehen"; var kn := Z.taste_name("reset"); var b := Z.kappenbreite(kn, 34) + Z.breite(t, Stil.kopf(), 25) + 48; var r := Rect2(size.x * .5 - b * .5, size.y * .62, b, 54); _tafel(r); var kb := Z.tastenkappe(_z, kn, r.position + Vector2(14, 10), 34); Z.schreibe(_z, t, r.position + Vector2(kb + 28, 36), Stil.kopf(), 25, Stil.TEXT)
