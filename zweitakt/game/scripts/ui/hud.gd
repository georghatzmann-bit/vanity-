extends Control
## ANZEIGE BEIM FAHREN UND ZU FUSS. Liest Game.player.st / Events, aendert nichts. Einstellung hud: voll | wenig | aus.
## Was wo steht (Bezug 1920x1080):
##   unten links    kleine Karte in der Ecke, mit Ziel ein gelber Streifen darueber (minikarte.gd), darueber der laufende Auftrag
##   daneben        Strasse und Tempolimit, nur beim Wechsel der Strasse oder wenn man zu schnell ist
##   unten rechts   Tempo, Gang, Drehzahl (tacho.gd). Steht man und kann etwas tun, macht es Platz fuer das EINE Wort mit Taste
##   am Moped       zu Fuss steht "Aufsteigen" direkt neben dem Moped (fuss_schild.gd)
##   oben Mitte     Wheelie, Scrape, Stoppie, Drift, Burnout, Sprung: Wort, Meter, Sekunden (bike_state.gd kunst_*). Keine Gradzahl, kein Bogen
##   oben rechts    Polizei, und das Geld nur, wenn es sich aendert
##   oben links     Meldungen (meldungen.gd)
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
const Tipps := preload("res://scripts/ui/tipps.gd")
const RAND := 64.0; const UNTEN := 56.0
var ui: Node
var tacho: Control; var mini: Control; var _z := Control.new(); var tipps := Tipps.new(); var _hilfe: Control      ## tipps: Tasten erklaeren, eine nach der anderen (tipps.gd)
var auftrag := {}                          ## letzter Stand aus mission_started/updated
var ziel := Vector2.INF; var ziel_name := ""  ## eigenes Ziel von der Karte (setze_ziel); geht vor, bis du da bist oder etwas Neues annimmst
var rest := 0.0                            ## Meter bis zum Ziel auf der Strasse
var _halt := Vector2.INF; var _marke: Node3D; var _weg := Weg.new(); var _ziel_a := 0.0; var _weg_t := 0.0; var _t := 0.0; var _st_t := 0.0; var _stunde := 15.0; var _sturz := 0.0
var _strasse := ""; var _str_n := 0; var _limit := 0; var _str_t := 0.0; var _str_a := 0.0; var _defekt: Array = []; var _def_t := 0.0; var _def_seit := {}; var _tat := {}; var _polizei := 0.0; var _pol_t := 0.0; var _stufe := 0
var _aa := 0.0; var _letzt := {}; var _auf_t := 0.0; var _auf_k := ""        ## Auftrag: Deckkraft, letzter Stand, seit wann, welcher Schritt
var _geld := 0.0; var _geld_von := 0.0; var _geld_z := 1.0; var _geld_t := 0.0; var _delta := 0; var _delta_t := 0.0
var _za := 0.0; var _tu := {}; var _ta := 1.0; var _malt := true               ## _tu = der eine Hinweis mit Taste, _za seine Deckkraft, _ta Deckkraft von Tempo und Gang
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; add_to_group("hud"); mini = Mini.new(); tacho = Tacho.new(); _z.set_anchors_preset(PRESET_FULL_RECT); _z.mouse_filter = MOUSE_FILTER_IGNORE; _z.draw.connect(_male); add_child(mini); add_child(tacho); add_child(_z); resized.connect(_ordne)
func _ready() -> void:
	Events.money_changed.connect(_geld_neu); Events.stunt.connect(_stunt)
	Events.mission_started.connect(func(d: Dictionary) -> void: setze_ziel(Vector2.INF); auftrag = d); Events.mission_updated.connect(func(d: Dictionary) -> void: auftrag = d); Events.mission_ended.connect(func(_d: Dictionary, _o: bool) -> void: auftrag = {}; _weg_t = 0.0)
	Events.police_seen.connect(func(a: float) -> void: _polizei = a; if a > 0.0: _pol_t = 1.2); Events.wanted_changed.connect(func(n: int) -> void: _stufe = n)
	Events.crash.connect(func(i: float, _p: Vector3) -> void: if i > 3.0: _sturz = 1.0); Events.respawned.connect(func() -> void: _sturz = 0.0); Events.time_changed.connect(func(h: float) -> void: _stunde = h)
	Events.bike_config_changed.connect(func() -> void: _def_t = 0.0); tipps.verbinden(self); _ordne()
	if DisplayServer.get_name() != "headless": Z.vorwaermen(Stil.wort(), 108, "WheliScrapStoDftBunkgHs"); Z.vorwaermen(Stil.liste(), 62, "0123456789,ms €")
func _geld_neu(v: int, d: int) -> void:
	if d == 0: _geld = v; _geld_z = 1.0; return
	_delta = _delta + d if _delta_t > 0.0 else d; _delta_t = 1.9; _geld_t = 2.9 if _geld_t <= 0.0 else maxf(_geld_t, 2.83); _geld_von = _geld; _geld_z = 0.0
func neu_start(neues_spiel: bool) -> void:
	_geld = float(Game.state.get("money", 0)); _geld_z = 1.0; _geld_t = 0.0; _delta_t = 0.0; _stufe = 0; _polizei = 0.0; auftrag = {}; setze_ziel(Vector2.INF); _stunde = float(Game.state.get("hour", 15.0)); _tr_weg(); _def_seit = {}; _strasse = ""; _str_t = 0.0; tipps.neu_start(neues_spiel)
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary: auftrag = j.current
func _ordne() -> void: mini.position = Vector2(0, size.y - Mini.G.y); tacho.position = Vector2(size.x - RAND - Tacho.BREIT, size.y - UNTEN - Tacho.HOCH); _malt = true
## Eigenes Ziel (Karte, Handy): Weg, gelber Streifen und der Zielpfeil. Vector2.INF = loeschen
func setze_ziel(p: Vector2, name_ := "") -> void:
	if is_instance_valid(_marke): _marke.queue_free()
	_marke = null; ziel = p; ziel_name = name_ if p != Vector2.INF else ""; _weg_t = 0.0; _halt = p; if p == Vector2.INF: return
	var h: Dictionary = Strecke.halt(p, 60.0, false); if not h.is_empty() and p.distance_to(h.ort) > 7.0: _halt = h.ort
	if is_instance_valid(Game.world) and Game.world.is_inside_tree() and (DisplayServer.get_name() != "headless" or has_meta("marken")): _marke = (load("res://scripts/jobs/marker.gd") as GDScript).make("ziel", Stil.SCHILD, name_); Game.world.add_child(_marke); _marke.global_position = Vector3(_halt.x, Strecke.hoehe(_halt), _halt.y)
func zone_neu() -> void: _za = minf(_za, .4)
## Zu Fuss einmal alle Tasten auf einen Blick (fuss_schild.gd). Beim Fahren macht das tipps.gd, eine Taste nach der anderen
## Sie steht ueber Karte und Auftrag. Reicht eine Meldung oder ein Zettel bis dorthin, ist sie so lange weg
var hilfe_weg := false                   ## setzt net/anzeige.gd: dort steht gerade etwas anderes
func _hilfe_takt() -> void:
	var h := Fuss.HILFE.size() * Fuss.Hilfe.ZEILE; _hilfe.oben = minf(size.y * .40, links_oben() - h - 14.0); _hilfe.visible = not hilfe_weg and (ui == null or ui.meldungen == null or ui.meldungen.unterkante() < _hilfe.oben - 10.0)
func hilfe_zeigen(sek := 8.0) -> void:
	if _hilfe: return
	var k := Fuss.Hilfe.new(); _hilfe = k; add_child(k); _hilfe_takt(); Stil.herein(k, Vector2(-30, 0), .4); await get_tree().create_timer(sek).timeout; if is_instance_valid(k) and k == _hilfe: _hilfe = null; Stil.hinaus(k, Vector2(-20, 0), Stil.LANG)

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	if Game.in_menu and ziel != Vector2.INF: setze_ziel(Vector2.INF)
	if not visible: return
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); _t += dt; var art := str(Game.settings.get("hud", "voll")); var b: Node3D = Game.player; var da: bool = is_instance_valid(b) and b.is_inside_tree() and b.get("st") != null; var zf := Game.zu_fuss(); var st: RefCounted = b.st if da else null
	mini.visible = da and art == "voll"; tacho.visible = da and not zf and art != "aus"; _sturz = maxf(0.0, _sturz - dt * .16)
	_hinweis_takt(dt, st, zf); var fl := Fuss.takt(self, dt); if da: _umgebung(Game.ich(), dt); _trick_takt(dt, st)
	var soll := float(Game.state.get("money", 0)); _geld_z = minf(1.0, _geld_z + dt / .4); _geld = lerpf(_geld_von, soll, Stil.sanft(_geld_z)) if _geld_z < 1.0 else soll; _geld_t = maxf(0.0, _geld_t - dt); _delta_t = maxf(0.0, _delta_t - dt)
	_pol_t = maxf(0.0, _pol_t - dt) if _polizei <= 0.0 else 1.2; _aa = move_toward(_aa, 1.0 if not auftrag.is_empty() else 0.0, dt * 7.0); _ziel_a = move_toward(_ziel_a, 1.0 if ziel_ort() != Vector2.INF else 0.0, dt / Stil.MITTEL)
	if da and art != "aus":
		if tacho.visible: tacho.modulate.a = _ta; if _ta > .01: tacho.aktualisiere(b, dt)
		if ziel_ort() != Vector2.INF: mini.ziel_text = Orte.hin(ziel_text()).trim_prefix("Zum ").trim_prefix("Zur ").trim_prefix("Zu ").trim_prefix("Ziel: "); mini.ziel_weit = Stil.strecke(rest)
		mini.streif = _ziel_a if Stil.ruhig else Stil.sanft(_ziel_a); if mini.visible: mini.aktualisiere(Game.ich(), dt)
	if zf or art == "aus": tipps.bild.modulate.a = 0.0          # die Tipps gehoeren zum Fahren
	elif da: tipps.takt(dt, b)
	if is_instance_valid(_hilfe): _hilfe_takt()
	var lebt := _za > .0 or fl or art != "aus" and (_aa > .0 or _tr_auf >= 0.0 or _geld_t > 0.0 or _stufe > 0 or _pol_t > 0.0 or not _defekt.is_empty() or _modus_an() or art == "wenig" and _ziel_a > 0.0); var sn := hash([_str_a, _strasse, _limit, zu_schnell(), mini.visible, Stil.kontrast]); if lebt or _malt or sn != _str_n: _malt = lebt; _str_n = sn; _z.queue_redraw()          # meistens ist hier nichts zu malen; der Strassenname steht still und wird nur neu gemalt, wenn er sich aendert
## Wohin es gerade geht (Vector2.INF = nirgends), wie der Punkt heisst und wo er an der Strasse liegt
func ziel_ort() -> Vector2:
	if ziel != Vector2.INF: return ziel
	var z: Variant = auftrag.get("ziel", auftrag.get("ort")); return z if z is Vector2 and z != Vector2.ZERO else Vector2.INF
func ziel_text() -> String: return ziel_name if ziel != Vector2.INF else str(auftrag.get("ziel_name", ""))
func ziel_halt() -> Vector2: return _halt if ziel != Vector2.INF else ziel_ort()
func _umgebung(b: Node3D, dt: float) -> void:
	var p := Vector2(b.global_position.x, b.global_position.z); _st_t -= dt; _def_t -= dt; _weg_t -= dt; _str_t = maxf(0.0, _str_t - dt)
	if _st_t <= 0.0:
		_st_t = .3; var r := Geo.road_near(p, 16.0, func(x: Dictionary) -> bool: return not x.k in ["footway", "path", "steps"] and not x.get("t", 0)); var n := str(r.get("name", "")); if n != "" and n != _strasse: _strasse = n; _str_t = 4.0
		if r.is_empty() and Geo.road_near(p, 45.0).is_empty(): _strasse = "Gelände"
		_limit = tempolimit(r, p)
	var ze := zu_schnell(); if ze: _str_t = maxf(_str_t, 1.0)
	_str_a = move_toward(_str_a, 1.0 if _str_t > 0.0 and _strasse != "" and _strasse != "Gelände" and mini.visible and not Game.zu_fuss() else 0.0, dt / Stil.MITTEL)
	if _def_t <= 0.0:
		_def_t = .25; var v: Variant = b.get("verschleiss"); if not is_instance_valid(v): v = get_tree().get_first_node_in_group("verschleiss")
		_defekt = v.anzeige() if is_instance_valid(v) and v.has_method("anzeige") else []; _tat = v.aktion() if is_instance_valid(v) and v.has_method("aktion") else {}
		var da := {}; for d: Dictionary in _defekt: var k := str(d.name) + str(d.stufe); da[k] = _def_seit.get(k, _t)
		_def_seit = da
	var z := ziel_ort(); var eig := ziel != Vector2.INF; mini.ziel = z; mini.ziel_symbol = "ziel" if eig else str(auftrag.get("symbol", "ziel"))
	if z == Vector2.INF: mini.weg = PackedVector2Array(); _weg.leer(); return
	if eig and (p.distance_to(z) < 14.0 or p.distance_to(_halt) < 10.0): Events.toast.emit("Angekommen", ziel_name, "ok"); setze_ziel(Vector2.INF); return
	# Auftraege und Missionen bringen ihre Linie mit (Rennen: die Strecke selbst). Sonst sucht die Anzeige den Weg.
	var s: Variant = null if eig else auftrag.get("strecke")
	if s is PackedVector2Array and s.size() > 1:
		mini.weg = s; rest = float(auftrag.get("rest_m", -1.0)); if rest < 0.0 or str(auftrag.get("typ", "")) in ["zeit", "rennen", "netz"]: rest = p.distance_to(z)
	elif _weg_t <= 0.0: _weg_t = .1; mini.weg = _weg.takt(p, ziel_halt(), .1); rest = _weg.rest
func zu_schnell() -> bool: return _limit > 0 and tacho.kmh / (1.0 if Tacho.metrisch() else .621) > _limit + 6.0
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

# ------------------------------------------------------------------ Der eine Hinweis mit Taste
## Es steht immer nur einer da. Reihenfolge: aufstehen, flicken, was zu Fuss geht, Laden oder Mission vor der Nase
func _was_geht(st: RefCounted, zf: bool) -> Dictionary:
	var f: Node3D = Game.fuss if is_instance_valid(Game.fuss) else null
	if st and st.crashed and _sturz < .85 and not (f and f.zustand != 0): return {text = "Aufstehen", taste = "reset"}
	if not _tat.is_empty() and not (st and st.crashed):
		var fo := clampf(float(_tat.get("fortschritt", 0.0)), 0.0, 1.0); return {text = str(_tat.get("text", _tat.get("name", "Flicken"))), taste = "interagieren", satz = "Taste halten", fort = fo}
	var h: Dictionary = f.hinweis() if f else {}; var zt: String = ui.zone_text() if ui else ""; var zone: bool = zt != "" and ui.zone_frei() and (zf or not tipps.gas_zuerst())
	if not h.is_empty() and (h.taste != "reset" or not zone): return {text = str(h.text), taste = str(h.taste), moped = f.b if zf and f.nahe and str(h.taste) == "interagieren" else null}
	if zone: var n := str(ui.zone_daten.get("titel", ui.zone_daten.get("name", ""))); return {text = zt, taste = "interagieren", satz = n if n != "" and not n in zt and not zt in n else "", zone = true}
	return {}
func _hinweis_takt(dt: float, st: RefCounted, zf: bool) -> void:
	var n := _was_geht(st, zf); var gleich: bool = not n.is_empty() and not _tu.is_empty() and n.text == _tu.text and n.taste == _tu.taste and n.get("moped") == _tu.get("moped")
	if gleich: _tu = n; _za = minf(1.0, _za + dt / .07)
	else: _za = maxf(0.0, _za - dt / .05); if _za <= 0.0: _tu = n
	var steht: bool = st == null or absf(st.speed) < 1.0 and st.throttle < .12; var weg: bool = st != null and st.crashed or steht and not _tu.is_empty() and _za > 0.0; _ta = move_toward(_ta, 0.0 if weg else 1.0, dt / .1)
func _hinweis() -> void:
	if _za <= .01 or _tu.is_empty(): return
	if _tu.get("moped") != null and is_instance_valid(_tu.moped): flaechen.append(Fuss.am_moped(self, _z, _tu.moped, str(_tu.text), str(_tu.taste), _za)); return
	var p := Vector2(size.x - RAND, size.y - UNTEN - (Tacho.HOCH + 34.0) * (_ta if tacho.visible else 0.0)); var fo := float(_tu.get("fort", -1.0)); if fo >= 0.0: p.y -= 26.0
	var g := Z.passend(str(_tu.text), Stil.liste(), 60, size.x * .5, 40); var b := Z.tun(_z, str(_tu.text), str(_tu.taste), p, g, _za); var h := float(g); var s := str(_tu.get("satz", ""))
	if s != "": h += 40.0; b = maxf(b, Z.auf_bild(_z, s, p - Vector2(0, g * 1.12 + 10.0), Stil.satz(), 28, Color(Stil.PAPIER, _za), 2, size.x * .4))
	if fo >= 0.0: var r := Rect2(p.x - 300.0, p.y + 14.0, 300.0 - 2.4, 12.0); Z.schraege(_z, r, Color(Stil.PAPIER, .32 * _za)); if fo > .01: Z.schraege(_z, Rect2(r.position, Vector2(r.size.x * fo, 12.0)), Color(Stil.PAPIER, _za))
	flaechen.append(Rect2(p.x - b, p.y - h, b, h + (26.0 if fo >= 0.0 else 0.0))); _rechts_y = p.y - h - 26.0

# ------------------------------------------------------------------ Zeichnen
var flaechen: Array[Rect2] = []            ## was im letzten Bild wo stand (fuer dev/test_ui.gd)
var _rechts_y := 0.0; var _links_y := 0.0
## Obere Kante von allem, was links unten steht (Karte, Streifen, Auftrag)
func links_oben() -> float: return _links_y if _aa > .01 else size.y - (Mini.G.y + Mini.STREIFEN * (1.0 if ziel_ort() != Vector2.INF else 0.0) if mini.visible else UNTEN)
func _male() -> void:
	flaechen.clear(); _rechts_y = size.y - UNTEN - (Tacho.HOCH + 34.0 if tacho.visible and _ta > .01 else 0.0); var art := str(Game.settings.get("hud", "voll")); if art == "aus": _hinweis(); Fuss.fremd(self, _z); return
	var y := RAND - 8.0; y = _polizei_malen(y); _geld_malen(y); if _aa > .01: _auftrag()
	if art == "voll": _strasse_malen()
	elif _ziel_a > .01: var b := Z.schildbreite(mini.ziel_text + "  " + mini.ziel_weit, 48.0); Z.schild(_z, mini.ziel_text + "  " + mini.ziel_weit, Vector2(RAND, size.y - UNTEN - 48.0), 48.0, Stil.SCHILD, 0, _ziel_a); flaechen.append(Rect2(RAND, size.y - UNTEN - 48.0, b, 48))
	_hinweis(); _defekte(); _trick(); Fuss.fremd(self, _z)
## Geld nur, wenn es sich aendert: Summe, darunter das Schildchen mit dem Unterschied
func _geld_malen(y: float) -> void:
	if _geld_t <= 0.0: return
	if _stufe > 0:                          # auf der Flucht nur das Schildchen: rechts steht dann schon genug
		if _delta_t > 0.0 and _delta != 0: var bs := Z.schild(_z, Stil.plus(_delta).replace("-", "−"), Vector2(size.x - RAND - 11.0, y + 4.0), 48.0, Stil.SCHILD if _delta > 0 else Stil.verlust(), 2, clampf(_delta_t / .12, 0, 1)); flaechen.append(Rect2(size.x - RAND - 11.0 - bs, y + 4.0, bs, 48))
		return
	var a := minf(clampf(_geld_t / .15, 0, 1), clampf((2.9 - _geld_t) / .07, 0, 1)); var t := Stil.geld(roundi(_geld)); var b := Z.auf_bild(_z, t, Vector2(size.x - RAND, y + 46), Stil.liste(), 62, Color(Stil.PAPIER, a), 2)
	if _delta_t > 0.0 and _delta != 0: Z.schild(_z, Stil.plus(_delta).replace("-", "−"), Vector2(size.x - RAND - 6.0, y + 66), 54.0, Stil.SCHILD if _delta > 0 else Stil.verlust(), 2, clampf(_delta_t / .12, 0, 1))
	flaechen.append(Rect2(size.x - RAND - b, y, b, 122))
## Streife schaut her: ein Satz und ein Balken, der voll laeuft. Verfolgung: rotes Schild, Striche = Stufe. Sehen sie dich nicht mehr, laeuft der Balken leer, dann geben sie auf
func _polizei_malen(y: float) -> float:
	var a := 1.0 if _stufe > 0 else clampf(_pol_t / .4, 0, 1); if a <= .01: return y
	var x := size.x - RAND
	if _stufe > 0:
		var b := Z.schildbreite("Polizei", 58.0); Z.schild(_z, "Polizei", Vector2(x - 11.0, y), 58.0, Stil.verlust(), 2); var n := 3 if str(Game.regel("polizei")) == "locker" else 5; var w := (b - 8.0 * (n - 1) - 11.0) / n
		for i in n: Z.schraege(_z, Rect2(x - 11.0 - b + i * (w + 8.0), y + 72, w, 12), Color(Stil.PAPIER, 1.0 if i < _stufe else .34))
		flaechen.append(Rect2(x - b - 11, y, b, 84)); if _polizei >= .97: return y + 112.0
		var bt := Z.auf_bild(_z, "Sie sehen dich nicht", Vector2(x, y + 124), Stil.satz(), 30, Stil.PAPIER, 2); Z.schraege(_z, Rect2(x - bt, y + 138, bt - 3, 10), Color(Stil.PAPIER, .32)); if _polizei > .01: Z.schraege(_z, Rect2(x - bt, y + 138, (bt - 3) * clampf(_polizei, 0, 1), 10), Stil.PAPIER)
		flaechen.append(Rect2(x - bt, y + 96, bt, 54)); return y + 176.0
	var bt := Z.auf_bild(_z, "Die Streife schaut her", Vector2(x, y + 28), Stil.satz(), 32, Color(Stil.PAPIER, a), 2); Z.schraege(_z, Rect2(x - bt, y + 44, bt - 3, 10), Color(Stil.PAPIER, .32 * a)); if _polizei > .01: Z.schraege(_z, Rect2(x - bt, y + 44, (bt - 3) * clampf(_polizei, 0, 1), 10), Color(Stil.PAPIER if _polizei < .55 else Stil.verlust(), a))
	flaechen.append(Rect2(x - bt, y, bt, 56)); return y + 82.0
## Laufender Auftrag ueber der kleinen Karte, von unten nach oben: Zustand der Ware, was zu tun ist, Name (nur kurz), Zeit
func _auftrag() -> void:
	if not auftrag.is_empty(): _letzt = auftrag
	var a := _aa; var d := _letzt; var titel := str(d.get("titel", d.get("name", ""))); var k := titel + str(d.get("schritt", 1)); if k != _auf_k: _auf_k = k; _auf_t = _t
	var x := RAND - 32.0; var y: float = size.y - (Mini.G.y + Mini.STREIFEN if mini.visible else UNTEN + 60.0) - 22.0; var unten := y; var breit := 0.0; var bal: Array = []; var zu := float(d.get("zustand", -1.0)); if zu >= 0.0 and zu < .995 and d.get("geladen", false): bal.append(["Heil", zu, zu < .35])          # nur zeigen, wenn wirklich etwas kaputt ist
	if float(d.get("waerme", -1.0)) >= 0.0: bal.append(["Kalt" if d.get("kalt", false) else "Warm", float(d.waerme), float(d.waerme) < .3])
	if float(d.get("fuellung", 0.0)) > .01: bal = [["Laden" if d.get("typ", "") == "abholen" else "Abgeben", float(d.fuellung), false]]
	for i in range(bal.size() - 1, -1, -1):
		Z.auf_bild(_z, bal[i][0], Vector2(x, y), Stil.satz(), 28, Color(Stil.PAPIER, a)); var r := Rect2(x + 118, y - 16, 190, 12); Z.schraege(_z, r, Color(Stil.PAPIER, .32 * a)); if bal[i][1] > .01: Z.schraege(_z, Rect2(r.position, Vector2(190.0 * clampf(bal[i][1], 0, 1), 12)), Color(Stil.verlust() if bal[i][2] else Stil.PAPIER, a))
		y -= 38.0; breit = maxf(breit, 312.0)
	var z: PackedStringArray = Z.zeilen(str(d.get("hinweis", d.get("text", ""))), Stil.satz(), 28, 460.0, 2); for i in range(z.size() - 1, -1, -1): breit = maxf(breit, Z.auf_bild(_z, z[i], Vector2(x, y), Stil.satz(), 28, Color(Stil.PAPIER, a))); y -= 35.0
	var ta := a * clampf((6.0 - (_t - _auf_t)) / .2, 0, 1); if titel != "" and ta > .01: breit = maxf(breit, Z.auf_bild(_z, titel, Vector2(x, y - 3.0), Stil.liste(), Z.passend(titel, Stil.liste(), 36, 520.0, 24), Color(Stil.PAPIER, ta), 0, 560.0))
	if ta > .01: y -= 46.0 * ta
	var zr := float(d.get("zeit_rest", -1.0)); if zr >= 0.0: var eng := zr < 15.0; breit = maxf(breit, Z.auf_bild(_z, Stil.dauer(zr), Vector2(x, y - 4.0), Stil.liste(), 62, Color(Stil.schlecht() if eng and (fmod(_t, .6) < .4 or Stil.ruhig) else Stil.PAPIER, a))); y -= 62.0
	flaechen.append(Rect2(x, y + 24.0, breit, unten - y - 16.0)); _links_y = y + 24.0
func _strasse_malen() -> void:
	if _str_a <= .01: return
	var x: float = Mini.G.x + 2.0; var y := size.y - UNTEN - 12.0; var a := _str_a
	if _limit > 0:
		var zu := zu_schnell(); var r := 38.0 if zu else 30.0; var m := Vector2(x + 34, y - 10); _z.draw_circle(m + Vector2(0, 2), r + 2.0, Color(.047, .043, .031, .35 * a), true, -1, true)
		if _limit == 7: _z.draw_rect(Rect2(m - Vector2(r, r), Vector2(r, r) * 2.0), Color(Color("#2b66b8"), a)); Sym.male(_z, "leute", m, r * 1.35, Color(Stil.PAPIER, a))
		else: _z.draw_circle(m, r, Color(Color("#c8102e"), a), true, -1, true); _z.draw_circle(m, r * .76, Color(1, 1, 1, a), true, -1, true); Z.schreibe(_z, str(_limit), m + Vector2(0, r * .29), Stil.satz(), int(r * (.86 if _limit < 100 else .70)), Color(Stil.RUSS, a), 1)
		x += 84
	else: x += 8
	var mb := clampf(size.x - x - Tacho.BREIT - RAND - 60.0, 300.0, 560.0); var b := Z.auf_bild(_z, _strasse, Vector2(x, y), Stil.satz(), Z.passend(_strasse, Stil.satz(), 34, mb, 24), Color(Stil.PAPIER, a), 0, mb); flaechen.append(Rect2(Mini.G.x + 6.0, y - 44, x + b - Mini.G.x - 6.0, 60))
## Kaputtes ueber dem Tempo. Fast kaputt: sechs Sekunden lang ein Satz. Ganz kaputt: rotes Schild, bis es heil ist
func _defekte() -> void:
	if _defekt.is_empty() or not tacho.visible: return
	var x := size.x - RAND; var y := _rechts_y; var n := 0; var l: Array = _defekt.duplicate(); l.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return int(p.stufe) > int(q.stufe))
	for d: Dictionary in l:
		if n >= (1 if _stufe > 0 else 2): break          # auf der Flucht nur das Schlimmste
		var seit: float = _t - float(_def_seit.get(str(d.name) + str(d.stufe), _t)); var b := 0.0
		if int(d.stufe) >= 2: b = Z.schild(_z, str(d.name), Vector2(x - 10.0, y - 48), 48.0, Stil.verlust(), 2); flaechen.append(Rect2(x - b, y - 48, b, 48)); y -= 62.0; n += 1
		elif seit < 6.0: b = Z.auf_bild(_z, str(d.name), Vector2(x, y - 10), Stil.satz(), 32, Color(Stil.PAPIER, clampf((6.0 - seit) / .2, 0, 1)), 2); flaechen.append(Rect2(x - b, y - 40, b, 40)); y -= 46.0; n += 1

# ------------------------------------------------------------------ Kunststuecke: Wort, Meter, Sekunden
const KUNST := {wheelie = "Wheelie", scrape = "Scrape", stoppie = "Stoppie", drift = "Drift", burnout = "Burnout", sprung = "Sprung"}
const AB_S := 1.0; const AB_M := 5.0        ## erst ab so viel Sekunden oder Metern steht es da
var _tr := {}; var _tr_auf := -1.0; var _tr_ende := -1.0; var _tr_pop := 9.0; var _tr_k := ""; var _tr_neben := 9.0          ## _tr {wort, m, s, rek, g}, _tr_auf = steht seit (s, -1 = nichts da), _tr_ende = bleibt noch (s), _tr_k = laufendes Kunststueck
func _tr_weg() -> void: _tr = {}; _tr_auf = -1.0; _tr_ende = -1.0; _tr_k = ""
func _wort(w: String) -> void: if _tr.get("wort", "") != w or _tr_auf < 0.0: _tr_pop = 0.0
func _trick_takt(dt: float, st: RefCounted) -> void:
	_tr_pop += dt; _tr_neben += dt; var k: String = st.kunst if not st.crashed and not Game.zu_fuss() else ""; if _tr_auf >= 0.0: _tr_auf += dt
	if st.crashed and _tr_auf >= 0.0 and _tr_ende < 0.0: _tr_ende = .15; _tr_k = ""
	if k != "":
		if _tr_auf >= 0.0 and _tr_ende < 0.0 or st.kunst_s >= AB_S or st.kunst_m >= AB_M:
			var w: String = KUNST.get(k, k.capitalize()); _wort(w); if _tr_auf < 0.0: _tr_auf = 0.0
			_tr = {wort = w, m = st.kunst_m, s = st.kunst_s, rek = false, g = 108}; _tr_ende = -1.0; _tr_k = k
	elif _tr_k != "":
		if _tr_neben < .3: _tr.m = st.kunst_m; _tr.s = st.kunst_s          # Salto und Sprung zugleich: das bessere Wort bleibt
		else: _tr.m = st.kunst_m; _tr.s = st.kunst_s; _tr.rek = st.kunst_rekord; _tr_ende = 2.0 if _tr.rek else 1.2
		_tr_k = ""
	if _tr_ende >= 0.0: _tr_ende -= dt; if _tr_ende < 0.0: _tr_weg()
## Was keine Meter hat: Salto, knapp vorbei, neues Hoechsttempo. Wheelie, Stoppie und so weiter zaehlt schon _trick_takt
func _stunt(art: String, _p: int, text: String) -> void:
	if art in ["wheelie", "scrape", "stoppie"] or text.ends_with("Flug") or art == "drift" and text != "Donut" or _tr_k in ["wheelie", "scrape", "stoppie"]: return
	var w := text.get_slice(" – ", 0).trim_suffix("!"); var rek := false; var g := 84
	if art == "speed": w = w.get_slice(": ", 1).capitalize().replace("Km/h", "km/h"); rek = true
	elif art == "nearmiss": w = "Haarscharf"
	elif art in ["backflip", "frontflip", "whip", "air"]: g = 108
	if w == "": return
	var sp: bool = _tr_k == "sprung" or _tr.get("wort", "") == "Sprung"; _wort(w); _tr = {wort = w, m = _tr.get("m", 0.0) if sp else 0.0, s = _tr.get("s", 0.0) if sp else 0.0, rek = rek, g = g}; if _tr_auf < 0.0: _tr_auf = 0.0
	_tr_ende = 2.0 if rek else 1.2; _tr_neben = 0.0; if not sp: _tr_k = ""
func _trick() -> void:
	var m := size.x * .5
	if _tr_auf < 0.0 or _tr.is_empty():
		if _modus_an(): Z.auf_bild(_z, "Wheelie an", Vector2(m, 112), Stil.satz(), 34, Stil.PAPIER, 1)
		return
	var a := clampf(_tr_ende / .15, 0, 1) if _tr_ende >= 0.0 else clampf(_tr_auf / .05, 0, 1); var w: String = _tr.wort; var g := Z.passend(w, Stil.wort(), int(_tr.g), size.x - 2.0 * 620.0, 56); if ui and ui.meldungen: m = maxf(m, ui.meldungen.rechtskante() + Z.breite(w, Stil.wort(), g) * .5 + 24.0)
	var k := 1.0 if Stil.ruhig else lerpf(1.12, 1.0, clampf(_tr_pop / .08, 0, 1)); var y := 138.0
	_z.draw_set_transform(Vector2(m, y - g * .33), 0.0, Vector2(k, k)); var b := Z.auf_bild(_z, w, Vector2(0, g * .33), Stil.wort(), g, Color(Stil.PAPIER, a), 1); _z.draw_set_transform(Vector2.ZERO)
	var l: Array[String] = []; if float(_tr.m) >= 1.0: l.append("%d m" % int(_tr.m))
	if float(_tr.s) >= .1: l.append(Stil.komma(_tr.s, 1) + " s")
	var unten := y + 12.0
	if not l.is_empty():
		var f := Stil.liste(); var luft := 30.0; var b0 := Z.breite(_leer_ziffern(l[0]), f, 62); var b1 := Z.breite(_leer_ziffern(l[1]), f, 62) if l.size() > 1 else 0.0; var ges := b0 + (luft + b1 if l.size() > 1 else 0.0); var x := m - ges * .5; unten = y + 84.0          # Breite nach Stellen, nicht nach Ziffern: so wackelt nichts
		Z.auf_bild(_z, l[0], Vector2(x, unten), f, 62, Color(Stil.PAPIER, a)); if l.size() > 1: Z.auf_bild(_z, l[1], Vector2(x + b0 + luft, unten), f, 62, Color(Stil.PAPIER, a))
		b = maxf(b, ges)
	if _tr.rek and _tr_ende >= 0.0: Z.schild(_z, "Rekord", Vector2(m - 6.0, unten + 28.0), 60.0, Stil.SCHILD, 1, a); unten += 88.0
	flaechen.append(Rect2(m - b * .5, y - g * .76, b, unten - y + g * .76))
static func _leer_ziffern(t: String) -> String:
	var o := ""
	for c in t: o += "0" if c >= "0" and c <= "9" else c
	return o
## Wheelie-Modus (E Ride, Roller) ist an, das Vorderrad aber noch unten
func _modus_an() -> bool: return is_instance_valid(Game.player) and Game.player.get("wh_modus") == true and not Game.player.st.crashed and not Game.player.st.wheelie
