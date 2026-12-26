extends Control
## ANZEIGE WAEHREND DER FAHRT. Liest Game.player.st / Events, aendert nichts. Einstellung hud: voll | wenig | aus.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Tacho := preload("res://scripts/ui/tacho.gd")
const Mini := preload("res://scripts/ui/minikarte.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Weg := preload("res://scripts/jobs/weg.gd")
const Orte := preload("res://scripts/ui/orte.gd")
const Fuss := preload("res://scripts/ui/fuss_schild.gd")
const RAND := 40.0
const DEFEKT := {motor = "motor", zug = "kette", auspuff = "auspuff", antrieb = "ritzel", reifen = "reifen", bremse = "bremsen", fahrwerk = "daempfer", licht = "scheinwerfer", rahmen = "warnung", kennzeichen = "kennzeichen"}
const Tipps := preload("res://scripts/ui/tipps.gd")
var ui: Node
var tacho: Control; var mini: Control; var _z := Control.new(); var tipps := Tipps.new(); var _letzt := {}; var _hilfe: Control      ## tipps: Tasten erklaeren, eine nach der anderen (tipps.gd)
var auftrag := {}                          ## letzter Stand aus mission_started/updated
var ziel := Vector2.INF; var ziel_name := ""  ## eigenes Ziel von der Karte (setze_ziel); geht vor, bis du da bist oder etwas Neues annimmst
var rest := 0.0                            ## Meter bis zum Ziel auf der Strasse
var _halt := Vector2.INF; var _marke: Node3D; var _weg := Weg.new(); var _ziel_a := 0.0; var _pill := []
var _aa := 0.0; var _geld := 0.0; var _delta := 0; var _delta_t := 0.0; var _polizei := 0.0; var _pol_t := 0.0; var _stufe := 0; var _wh := [0.0, 0.0, 0.0]; var _wha := 0.0; var _sta := 0.0; var _stw := [0.0, 0.0, 0.0]; var _wh_best := 0.0
var _ka := 0.0; var _kp := 0.0; var _kpuls := 0.0; var _kende := []; var _kende_t := 0.0; var _t := 0.0; var _st_t := 0.0; var _strasse := ""; var _limit := 0; var _defekt: Array = []; var _def_t := 0.0; var _za := 0.0; var _zt := ""; var _weg_t := 0.0; var _sturz := 0.0; var _stunde := 15.0; var _rot := 0.0; var _strasse_a := 0.0; var _tat := {}
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; add_to_group("hud"); mini = Mini.new(132.0); tacho = Tacho.new(300.0); _z.set_anchors_preset(PRESET_FULL_RECT); _z.mouse_filter = MOUSE_FILTER_IGNORE; _z.draw.connect(_male); add_child(mini); add_child(tacho); add_child(_z); resized.connect(_ordne)
func _ready() -> void:
	Events.money_changed.connect(_geld_neu)
	Events.mission_started.connect(func(d: Dictionary) -> void: setze_ziel(Vector2.INF); auftrag = d); Events.mission_updated.connect(func(d: Dictionary) -> void: auftrag = d); Events.mission_ended.connect(func(_d: Dictionary, _o: bool) -> void: auftrag = {}; _weg_t = 0.0)
	Events.police_seen.connect(func(a: float) -> void: _polizei = a; if a > 0.0: _pol_t = 1.2); Events.wanted_changed.connect(func(n: int) -> void: _stufe = n)
	Events.wheelie_live.connect(_wheelie)
	Events.crash.connect(func(i: float, _p: Vector3) -> void: if i > 3.0: _sturz = 1.0); Events.respawned.connect(func() -> void: _sturz = 0.0); Events.time_changed.connect(func(h: float) -> void: _stunde = h)
	Events.bike_config_changed.connect(func() -> void: _def_t = 0.0); _wirtschaft.call_deferred(); tipps.verbinden(self); _ordne()
func _geld_neu(v: int, d: int) -> void:
	if d == 0: _geld = v; return
	_delta = _delta + d if _delta_t > 0.0 else d; _delta_t = 2.6
func _wheelie(m: float, s: float, a: float) -> void:
	if m > 0.0: _wh = [m, s, a]; _wha = 1.0; _wh_best = maxf(_wh_best, m)
	else: _wha = minf(_wha, .99)
func _wirtschaft() -> void:
	var e := get_tree().get_first_node_in_group("economy"); if e == null: return
	e.kombo_neu.connect(func(_k: Dictionary) -> void: _kpuls = 1.0; _kende_t = 0.0); e.kombo_ende.connect(func(p: int, g: int) -> void: _kende = [p, g]; _kende_t = 2.4 if p > 0 else 1.0)
func neu_start(neues_spiel: bool) -> void:
	_geld = float(Game.state.get("money", 0)); _delta_t = 0.0; _stufe = 0; _polizei = 0.0; _wha = 0.0; auftrag = {}; setze_ziel(Vector2.INF); _stunde = float(Game.state.get("hour", 15.0)); tipps.neu_start(neues_spiel)
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary: auftrag = j.current
func _ordne() -> void: mini.position = Vector2(RAND, size.y - 264 - RAND); tacho.position = Vector2(size.x - 300 - RAND + 6, size.y - 300 - RAND + 14); mini.pivot_offset = Vector2(0, 264); if _hilfe: _hilfe.position = Vector2(RAND, size.y * .5 - _hilfe.size.y * .5 - 40)
## Eigenes Ziel (Karte, Handy): Weg, Zeile oben und der Zielpfeil. Vector2.INF = loeschen
func setze_ziel(p: Vector2, name_ := "") -> void:
	if is_instance_valid(_marke): _marke.queue_free()
	_marke = null; ziel = p; ziel_name = name_ if p != Vector2.INF else ""; _weg_t = 0.0; _halt = p; if p == Vector2.INF: return
	var h: Dictionary = Strecke.halt(p, 60.0, false); if not h.is_empty() and p.distance_to(h.ort) > 7.0: _halt = h.ort
	if is_instance_valid(Game.world) and Game.world.is_inside_tree() and (DisplayServer.get_name() != "headless" or has_meta("marken")): _marke = (load("res://scripts/jobs/marker.gd") as GDScript).make("ziel", Stil.AKZENT, name_); Game.world.add_child(_marke); _marke.global_position = Vector3(_halt.x, Strecke.hoehe(_halt), _halt.y)
func zone_neu() -> void: _za = minf(_za, .4)
## Zu Fuss einmal alle Tasten auf einen Blick (fuss_schild.gd). Beim Fahren macht das tipps.gd, eine Taste nach der anderen
func hilfe_zeigen(sek := 18.0) -> void:
	if _hilfe: return
	var k := B.Flaeche.new(20); _hilfe = k; var v := B.spalte(9); k.add_child(v); v.add_child(Stil.label("ZU FUSS", "klein", Stil.AKZENT)); for h: Array in Fuss.HILFE: v.add_child(B.Taste.new(h[0], h[1], 27))
	add_child(k); k.size = Vector2.ZERO; _ordne.call_deferred(); Stil.herein(k, Vector2(-30, 0), .6); await get_tree().create_timer(sek).timeout; if is_instance_valid(k) and k == _hilfe: _hilfe = null; Stil.hinaus(k, Vector2(-20, 0), Stil.LANG)

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	if Game.in_menu and ziel != Vector2.INF: setze_ziel(Vector2.INF)
	if not visible: return
	var art := str(Game.settings.get("hud", "voll")); if art == "aus": mini.visible = false; tacho.visible = false; _z.queue_redraw(); return
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); _t += dt; var b: Node3D = Game.player; var da: bool = is_instance_valid(b) and b.is_inside_tree() and b.get("st") != null; mini.visible = da and art == "voll"; tacho.visible = da and not Game.zu_fuss()
	var soll := float(Game.state.get("money", 0)); _geld = lerpf(_geld, soll, 1.0 - exp(-dt * 7.0)) if absf(_geld - soll) > .6 else soll; _delta_t = maxf(0.0, _delta_t - dt)
	_pol_t = maxf(0.0, _pol_t - dt) if _polizei <= 0.0 else 1.2; _aa = move_toward(_aa, 1.0 if not auftrag.is_empty() else 0.0, dt * 5.0); _ziel_a = move_toward(_ziel_a, 1.0 if ziel_ort() != Vector2.INF else 0.0, dt * 5.0); if _wha < 1.0: _wha = maxf(0.0, _wha - dt * 1.1)
	var spst: Variant = Game.player.get("st") if is_instance_valid(Game.player) else null; _sta = 1.0 if spst and spst.stoppie else maxf(0.0, _sta - dt * 1.6)
	if spst and spst.stoppie and Game.player.get("sto_bal") != null: _stw = [Game.player.crash._st_d, Game.player.crash._st_t, -rad_to_deg(spst.pitch)]
	_kpuls = move_toward(_kpuls, 0.0, dt * 5.0); _kende_t = maxf(0.0, _kende_t - dt); _sturz = maxf(0.0, _sturz - dt * .16)
	var e := get_tree().get_first_node_in_group("economy"); var laeuft: bool = e != null and e.kombo.laeuft; _ka = move_toward(_ka, 1.0 if laeuft else 0.0, dt * 6.0); if laeuft: _kp = lerpf(_kp, float(e.kombo.punkte), 1.0 - exp(-dt * 12.0))
	elif _ka <= 0.0: _kp = 0.0
	var zt: String = ui.zone_text() if ui else ""; if zt != "": _zt = zt
	var zf := Game.zu_fuss(); _za = move_toward(_za, 1.0 if zt != "" and ui.zone_frei() and (zf or not tipps.gas_zuerst()) else 0.0, dt * 6.0)
	if da: tacho.aktualisiere(b, dt); if mini.visible: mini.aktualisiere(Game.ich(), dt)
	if da: _umgebung(Game.ich(), dt)
	if zf: tipps.bild.modulate.a = 0.0          # die Tipps gehoeren zum Fahren
	elif da: tipps.takt(dt, b)
	_z.queue_redraw()
## Wohin es gerade geht (Vector2.INF = nirgends), wie der Punkt heisst und wo er an der Strasse liegt
func ziel_ort() -> Vector2:
	if ziel != Vector2.INF: return ziel
	var z: Variant = auftrag.get("ziel", auftrag.get("ort")); return z if z is Vector2 and z != Vector2.ZERO else Vector2.INF
func ziel_text() -> String: return ziel_name if ziel != Vector2.INF else str(auftrag.get("ziel_name", ""))
func ziel_halt() -> Vector2: return _halt if ziel != Vector2.INF else ziel_ort()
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
	var z := ziel_ort(); var eig := ziel != Vector2.INF; mini.ziel = z; mini.ziel_farbe = Stil.AKZENT if eig else auftrag.get("farbe", Stil.AKZENT); mini.ziel_symbol = "ziel" if eig else str(auftrag.get("symbol", "ziel"))
	if z == Vector2.INF: mini.weg = PackedVector2Array(); _weg.leer(); return
	if eig and (p.distance_to(z) < 14.0 or p.distance_to(_halt) < 10.0): Events.toast.emit("Angekommen", ziel_name, "ok"); setze_ziel(Vector2.INF); return
	# Auftraege und Missionen bringen ihre Linie mit (Rennen: die Strecke selbst). Sonst sucht die Anzeige den Weg.
	var s: Variant = null if eig else auftrag.get("strecke")
	if s is PackedVector2Array and s.size() > 1:
		mini.weg = s; rest = float(auftrag.get("rest_m", -1.0)); if rest < 0.0 or str(auftrag.get("typ", "")) in ["zeit", "rennen", "netz"]: rest = p.distance_to(z)
	elif _weg_t <= 0.0: _weg_t = .1; mini.weg = _weg.takt(p, ziel_halt(), .1); rest = _weg.rest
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
	flaechen.clear(); var art := str(Game.settings.get("hud", "voll")); if art == "aus": _hinweis(); Fuss.male(self, _z); return
	_oben_rechts(); if _aa > .01: _auftrag()
	if _ziel_a > .01: _zielzeile()
	if art == "voll": _strasse_malen()
	_defekte(); _flicken(); _trick(); _hinweis(); Fuss.male(self, _z)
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
		var n := 3 if str(Game.regel("polizei")) == "locker" else 5; var bb := 40.0 + n * 34 + 44; _tafel(Rect2(px - bb, y, bb, 58), 1.0, Color(.05, .09, .19, .90) if blink else Color(.17, .05, .06, .90)); Sym.male(_z, "polizei", Vector2(px - bb + 32, y + 29), 30, Color("#a9c8ff") if blink else Color("#ffb1a9"))
		for i in n: Sym.male(_z, "stern", Vector2(px - bb + 74 + i * 34, y + 29), 27, Stil.AKZENT if i < _stufe else Color(1, 1, 1, .16))
		if _polizei < .97: _z.draw_rect(Rect2(px - bb + 14, y + 51, (bb - 28) * clampf(_polizei, 0.0, 1.0), 3), Stil.AKZENT)      # sie sehen dich nicht mehr: laeuft leer, dann geben sie auf
	else:
		var f := Stil.TEXT.lerp(Stil.AKZENT, clampf(_polizei * 2.0, 0, 1)).lerp(Stil.schlecht(), clampf(_polizei * 2.0 - 1.0, 0, 1)); var tt := "Die Streife schaut" if _polizei > .15 else ""; var tb := Z.breite(tt, Stil.inter(600), 16) + 22.0 if tt != "" else 0.0; _tafel(Rect2(px - 58 - tb, y, 58 + tb, 58), pa); var m := Vector2(px - 29, y + 29); _z.draw_arc(m, 23, 0, TAU, 40, Color(1, 1, 1, .12 * pa), 3.5, true); if _polizei > .01: _z.draw_arc(m, 23, -PI * .5, -PI * .5 + TAU * minf(_polizei, 1.0), 40, Color(f, pa), 3.5, true)
		Sym.male(_z, "auge", m, 27 + (2.0 * sin(_t * 9.0) if _polizei > .6 and not Stil.ruhig else 0.0), Color(f, pa)); if tt != "": Z.schreibe(_z, tt, Vector2(px - 60, y + 35), Stil.inter(600), 16, Color(f, pa), 2)

func _auftrag() -> void:
	var a := Stil.sanft(_aa); if not auftrag.is_empty(): _letzt = auftrag
	var d := _letzt; var f: Color = d.get("farbe", Stil.AKZENT); var x := RAND - (1.0 - a) * 60.0; var y := RAND; var b := 470.0
	var bal: Array = []; var zu := float(d.get("zustand", -1.0)); if zu >= 0.0 and zu < .995 and d.get("geladen", false): bal.append(["Heil %d %%" % roundi(zu * 100.0), zu, Stil.status(zu)])          # nur zeigen, wenn wirklich etwas kaputt ist
	if float(d.get("waerme", -1.0)) >= 0.0: bal.append(["Eis" if d.get("kalt", false) else "Warm", float(d.waerme), Color("#ff7a3d").lerp(Color("#5aa7ff"), 1.0 - float(d.waerme))])
	if float(d.get("fuellung", 0.0)) > .01: bal = [["Laden" if d.get("typ", "") == "abholen" else "Abgeben", float(d.fuellung), Stil.AKZENT]]
	var h := 92.0 + bal.size() * 22.0; _tafel(Rect2(x, y, b, h), a); _z.draw_style_box(Stil.box(Color(f, snappedf(a, .05)), 2), Rect2(x, y + 14, 4, h - 28)); _z.draw_circle(Vector2(x + 48, y + 46), 25, Color(f, .18 * a), true, -1, true); Sym.male(_z, str(d.get("symbol", "ziel")), Vector2(x + 48, y + 46), 30, Color(f, a))
	var zr := float(d.get("zeit_rest", -1.0)); var bz := 0.0; if zr >= 0.0: var tz := Stil.dauer(zr); bz = Z.breite(tz, Stil.zahl_fett(), 30) + 16; var eng := zr < 15.0; Z.schreibe(_z, tz, Vector2(x + b - 18, y + 38), Stil.zahl_fett(), 30, Color(Stil.schlecht() if eng and (fmod(_t, .6) < .4 or Stil.ruhig) else Stil.TEXT, a), 2)
	var titel := str(d.get("titel", d.get("name", ""))); if int(d.get("schritte", 1)) > 1: titel += "  %d/%d" % [int(d.get("schritt", 1)), int(d.schritte)]
	Z.schreibe(_z, titel, Vector2(x + 88, y + 37), Stil.kopf(), 25, Color(Stil.TEXT, a), 0, b - 106 - bz); var tx := x + 88.0
	Z.schreibe(_z, str(d.get("hinweis", d.get("text", ""))), Vector2(tx, y + 68), Stil.inter(), 16, Color(Stil.TEXT2, a), 0, x + b - 18 - tx)
	for i in bal.size(): var yy := y + 90 + i * 22; Z.schreibe(_z, bal[i][0], Vector2(x + 88, yy + 6), Stil.klein(), 15, Color(Stil.TEXT2, a)); _z.draw_style_box(Stil.box(Color(Stil.FLAECHE3, a), 3), Rect2(x + 172, yy - 2, b - 192, 6)); if bal[i][1] > .02: _z.draw_style_box(Stil.box(Color(bal[i][2], a), 3), Rect2(x + 172, yy - 2, (b - 192) * clampf(bal[i][1], 0, 1), 6))
## Oben in der Mitte: Pfeil, "Zum Bäcker", Entfernung auf der Straße. Der Pfeil zeigt den Weg entlang, nicht durch die Häuser
func _zielzeile() -> void:
	var a := Stil.sanft(_ziel_a); var z := ziel_ort(); var p: Node3D = Game.ich()
	if z != Vector2.INF and is_instance_valid(p) and p.is_inside_tree():
		var q := Vector2(p.global_position.x, p.global_position.z); var fw := -p.global_basis.z; var nx := ziel_halt(); if mini.weg.size() > 2 and rest > 25.0: var s := 0.0; for i in range(1, mini.weg.size()): s += mini.weg[i].distance_to(mini.weg[i - 1]); nx = mini.weg[i]; if s > 24.0: break
		_rot = lerp_angle(_rot, (nx - q).angle() - Vector2(fw.x, fw.z).angle(), .15); _pill = [Orte.hin(ziel_text()) + ",", Stil.strecke(rest), mini.ziel_farbe]
	if _pill.is_empty(): return
	var f: Color = _pill[2]; var bt := minf(Z.breite(_pill[0], Stil.kopf(), 25), 430.0); var bm := Z.breite(_pill[1], Stil.zahl_fett(), 27); var b := 62.0 + bt + 12.0 + bm + 24.0; var r := Rect2(size.x * .5 - b * .5, RAND - (1.0 - a) * 40.0, b, 58); _tafel(r, a); var m := r.position + Vector2(33, 29)
	_z.draw_circle(m, 20, Color(f, .20 * a), true, -1, true); _z.draw_set_transform(m, _rot, Vector2.ONE); Sym.male(_z, "pfeil", Vector2.ZERO, 27, Color(f, a)); _z.draw_set_transform(Vector2.ZERO)
	Z.schreibe(_z, _pill[0], r.position + Vector2(62, 38), Stil.kopf(), 25, Color(Stil.TEXT, a), 0, 431.0); Z.schreibe(_z, _pill[1], r.position + Vector2(74 + bt, 39), Stil.zahl_fett(), 27, Color(f, a))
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
	if _sta > .01: _bogen_stoppie(Vector2(m, y + 58.0), clampf(_sta * 2.0, 0.0, 1.0))
	elif _wha > .01 or _modus_an(): _bogen(Vector2(m, y + 58.0), clampf(_wha * 2.0, 0.0, 1.0))
## Wheelie-Modus der E Ride ist an, das Vorderrad aber noch unten
func _modus_an() -> bool: return is_instance_valid(Game.player) and Game.player.get("wh_modus") == true and not Game.player.st.crashed
## Balancieren: schmaler Bogen, nur waehrend Wheelie und Stoppie. Oben in der Mitte ist der Kipppunkt. Wheelie: links faellt das Vorderrad, rechts sinkst du aufs Heck, ganz rechts kratzt es (Scrape). Stoppie: rechts geht es ueber den Lenker.
## Gruen = hier steht es, gelb = aufpassen, rot = gleich vorbei
const BOGEN_R := 165.0; const BOGEN_W := .92               ## Radius (px) und halbe Breite (rad)
func _bogen(o: Vector2, a: float) -> void:
	var p: Node3D = Game.player; if not is_instance_valid(p) or p.get("heck") == null: return
	var auf := a > .01; var xs := clampf(float(p.heck.x_auf), .05, 1.2); var x := -float(p.pitch_bal) if auf else -1.0; var kr: bool = auf and p.scrape
	var orange := Color("#ff8a1f"); var gelb := Color("#ffd23f"); var knapp := kr and float(p._sc_voll) > .55
	var c := _bogen_band(o, a if auf else .55, xs, [[-.62, -.36, Color(Stil.TEXT3, .8)], [-.355, -.17, gelb], [-.165, xs * .22, Stil.gut()], [xs * .25, xs * .76, gelb], [xs * .80, xs, orange]])
	var mitte := c + Vector2(0, -BOGEN_R); var ew := -PI * .5 + BOGEN_W; _schatten("Scrape", c + Vector2(cos(ew), sin(ew)) * BOGEN_R + Vector2(30, 26), Stil.kopf(), 17, Color(orange, .9 * (a if auf else .55)))
	if not auf: _schatten("Wheelie-Modus an", mitte + Vector2(0, 44), Stil.kopf(), 22, Color(Stil.TEXT, .85)); return
	var f := (Stil.schlecht() if knapp else orange) if kr else (Stil.gut() if x > -.17 and x < xs * .22 else (gelb if x > -.36 else Stil.TEXT))
	_bogen_punkt(c, x if not kr else xs, xs, f, a); var cr: Variant = p.crash; var sk: bool = float(cr._sk_t) > .15
	_bogen_zahl(mitte, "%d°" % roundi(rad_to_deg(float(p.st.pitch))), (("Scrape  %s s   %d m" % [Stil.komma(float(cr._sk_t)), int(cr._sk_d)]) if sk else Stil.komma(_wh[1]) + " s   %d m" % int(_wh[0])), f, a)
func _bogen_stoppie(o: Vector2, a: float) -> void:
	var p: Node3D = Game.player; if not is_instance_valid(p) or p.get("sto_bal") == null: return
	var xs := .44; var x: float = -float(p.sto_bal) if p.st.stoppie else -1.0; var gelb := Color("#ffd23f")
	var c := _bogen_band(o, a, xs, [[-.62, -.36, Color(Stil.TEXT3, .8)], [-.355, -.26, gelb], [-.255, .10, Stil.gut()], [.105, .20, gelb], [.205, xs, Stil.schlecht()]])
	var f := Stil.schlecht() if x > .20 else (Stil.gut() if x > -.26 and x < .10 else (gelb if x > -.36 else Stil.TEXT)); _bogen_punkt(c, x, xs, f, a)
	_bogen_zahl(c + Vector2(0, -BOGEN_R), "%d°" % roundi(_stw[2]), "Stoppie  %s s   %d m" % [Stil.komma(_stw[1]), int(_stw[0])], f, a)
func _bogen_wo(q: float, xs: float) -> float: return -PI * .5 + (clampf(q, -.62, 0.0) / .62 if q < 0.0 else clampf(q, 0.0, xs) / xs) * BOGEN_W      # rad hinter dem Kipppunkt -> Stelle auf dem Bogen
func _bogen_band(o: Vector2, k: float, xs: float, teile: Array) -> Vector2:
	var c := o + Vector2(0, BOGEN_R); _z.draw_arc(c, BOGEN_R, -PI * .5 - BOGEN_W - .02, -PI * .5 + BOGEN_W + .02, 48, Color(0, 0, 0, .42 * k), 13.0, true)
	for q: Array in teile: _z.draw_arc(c, BOGEN_R, _bogen_wo(q[0], xs), _bogen_wo(q[1], xs), 20, Color(q[2], .85 * k), 6.0, true)
	var mitte := c + Vector2(0, -BOGEN_R); _z.draw_line(mitte + Vector2(0, -13), mitte + Vector2(0, 9), Color(0, 0, 0, .5 * k), 6.0, true); _z.draw_line(mitte + Vector2(0, -12), mitte + Vector2(0, 8), Color(1, 1, 1, k), 3.0, true); return c
func _bogen_punkt(c: Vector2, x: float, xs: float, f: Color, a: float) -> void:
	var w := _bogen_wo(x, xs); var d := c + Vector2(cos(w), sin(w)) * BOGEN_R; _z.draw_circle(d, 11.0, Color(0, 0, 0, .55 * a), true, -1, true); _z.draw_circle(d, 8.5, Color(f, a), true, -1, true); _z.draw_circle(d, 3.5, Color(1, 1, 1, a), true, -1, true)
func _bogen_zahl(mitte: Vector2, grad: String, zt: String, f: Color, a: float) -> void:
	_schatten(grad, mitte + Vector2(4, 58), Stil.zahl_fett(), 38, Color(f, a))
	var zb := roundf(Z.breite(zt, Stil.zahl_fett(), 25) / 12.0) * 12.0 + 26.0; _z.draw_style_box(Stil.box(Color(.05, .057, .071, snappedf(.74 * a, .05)), 15), Rect2(mitte + Vector2(-zb * .5, 67), Vector2(zb, 31)))      # dunkles Schild: auch vor hellem Himmel lesbar
	_schatten(zt, mitte + Vector2(0, 91), Stil.zahl_fett(), 25, Color(Stil.TEXT, a))
func _hinweis() -> void:
	if _za < .01 or _zt == "": return
	var a := Stil.sanft(_za); var ta := Z.taste_name("interagieren"); var kb := Z.kappenbreite(ta, 34); var n := str(ui.zone_daten.get("titel", ui.zone_daten.get("name", ""))) if ui else ""; var b := maxf(Z.breite(_zt, Stil.kopf(), 25) + kb + 56, Z.breite(n, Stil.inter(), 15) + kb + 56); var r := Rect2(size.x * .5 - b * .5, size.y * .70 + (1.0 - a) * 14, b, 62 if n != "" else 54); _tafel(r, a, Color(.050, .057, .071, .90)); Z.tastenkappe(_z, ta, r.position + Vector2(16, r.size.y * .5 - 17), 34)
	Z.schreibe(_z, _zt, r.position + Vector2(30 + kb, 30 if n != "" else 35), Stil.kopf(), 25, Color(Stil.TEXT, a)); if n != "": Z.schreibe(_z, n, r.position + Vector2(30 + kb, 50), Stil.inter(), 15, Color(Stil.TEXT2, a))
func _sturz_malen() -> void:
	var a := clampf(_sturz, 0, 1); var c := Color(.45, .03, .02, .42 * a); var o := Color(c, 0.0); var h := size.y * .24; var w := size.x * .13
	for q: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, h), Vector2(0, h)], [Vector2(0, size.y), size, Vector2(size.x, size.y - h), Vector2(0, size.y - h)], [Vector2.ZERO, Vector2(0, size.y), Vector2(w, size.y), Vector2(w, 0)], [Vector2(size.x, 0), size, Vector2(size.x - w, size.y), Vector2(size.x - w, 0)]]: _z.draw_polygon(PackedVector2Array(q), PackedColorArray([c, c, o, o]))
	var p: Node3D = Game.player; if is_instance_valid(p) and p.get("st") != null and p.st.crashed and _sturz < .85 and not (Game.fuss and Game.fuss.zustand != 0): var t := "Aufstehen"; var kn := Z.taste_name("reset"); var b := Z.kappenbreite(kn, 34) + Z.breite(t, Stil.kopf(), 25) + 48; var r := Rect2(size.x * .5 - b * .5, size.y * .62, b, 54); _tafel(r); var kb := Z.tastenkappe(_z, kn, r.position + Vector2(14, 10), 34); Z.schreibe(_z, t, r.position + Vector2(kb + 28, 36), Stil.kopf(), 25, Stil.TEXT)
