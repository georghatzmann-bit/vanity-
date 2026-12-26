extends "res://scripts/ui/schirm.gd"
## GROSSE KARTE. Maus: ziehen, Mausrad, Klick = Ziel + Route. Tastatur/Gamepad: Pfeile/Stick schieben, das Fadenkreuz waehlt aus. X = Schnellreise bzw. Auftrag annehmen, C/Y = Filter, Q/E = naechster Ort.
const Bild := preload("res://scripts/ui/kartenbild.gd")
const Api := preload("res://scripts/jobs/handy_api.gd")
const Orte := preload("res://scripts/ui/orte.gd")
const Mini := preload("res://scripts/ui/minikarte.gd")
const Weg := preload("res://scripts/jobs/strecke.gd")
const Heim := preload("res://scripts/shop/heimreise.gd")          ## Schnellreise zur Garage: eigener Preis, eigene Regeln
const WELT := Rect2(-1536, -2048, 3072, 4096)
const FILTER := [["mission", "Missionen", "ziel"], ["job", "Aufträge", "paket"], ["eigen", "Händler und Werkstatt", "moped"], ["laden", "Läden", "einkauf"], ["essen", "Essen", "burger"], ["tanken", "Tankstellen", "tanken"], ["amt", "Ämter und Hilfe", "rathaus"], ["wahrzeichen", "Wahrzeichen", "burg"], ["sonst", "Weitere Orte", "pin"]]
const ART := {job = "Auftrag", mission = "Mission", eigen = "Rund ums Moped", laden = "Laden", essen = "Essen und Trinken", tanken = "Tankstelle", amt = "Amt oder Hilfe", wahrzeichen = "Wahrzeichen", sonst = "Ort", punkt = "Eigener Punkt", moped = "Hier hast du es abgestellt"}
const TEMPO := 11.0                       ## m/s fuer die Fahrzeit-Schaetzung
var _k: Control; var _welt := Node2D.new(); var _auf := Control.new(); var _mat: Array[ShaderMaterial] = []
var _mitte := Vector2.ZERO; var _zoom := .6; var _zz := .6; var _zmin := .2; var _anker := Vector2.INF; var _zm := Vector2.INF
var _ziehen := false; var _weit := 0.0; var _maus := Vector2.INF
var _orte: Array[Dictionary] = []; var _aus := {}; var _dran := {}; var _wahl := {}; var _route := {}; var _t := 0.0; var _i := -1; var _hilfsmaus := true
var _filter: Control; var _karte: PanelContainer; var _namen: Array = []; var _punkte: Array[Dictionary] = []; var _warte := true
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array:
	var x := "Auftrag annehmen" if _wahl.has("job") else ("Mission starten" if _wahl.has("mission") else "Schnellreise"); return [["schieben", "Verschieben"], ["zoomen", "Zoom"], ["ui_accept", "Ziel setzen"] if Z.gamepad or not _hilfsmaus else ["klick", "Ziel setzen"], ["x", x], ["blaettern", "Nächster Ort"], ["y", "Filter"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	_k = Control.new(); _k.set_anchors_preset(PRESET_FULL_RECT); _k.focus_mode = FOCUS_ALL; _k.clip_contents = true; _k.mouse_filter = MOUSE_FILTER_STOP; _k.accessibility_name = "Karte"; add_child(_k); var gr := ColorRect.new(); gr.color = Color("#0d1014"); gr.set_anchors_preset(PRESET_FULL_RECT); gr.mouse_filter = MOUSE_FILTER_IGNORE; _k.add_child(gr); _k.add_child(_welt)
	_auf.set_anchors_preset(PRESET_FULL_RECT); _auf.mouse_filter = MOUSE_FILTER_IGNORE; _auf.draw.connect(_male); _k.add_child(_auf); _k.gui_input.connect(_maus_auf); _aus = Game.settings.get("karte_filter", {}).duplicate(); _orte = Orte.liste(); _punkte = Orte.auftraege(); _strassennamen()
	grundriss(); breite_max = 9999.0; inhalt.mouse_filter = MOUSE_FILTER_IGNORE; var r := B.reihe(20); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r); var l := B.Glas.new(22); l.custom_minimum_size.x = 330; l.size_flags_vertical = SIZE_SHRINK_BEGIN; r.add_child(l); _filter = B.spalte(2); l.add_child(_filter)
	var t := B.reihe(14); t.add_child(TitelStrich.new()); t.add_child(Stil.label("KARTE", "titel2")); _filter.add_child(t); _filter.add_child(B.luft(6)); for f: Array in FILTER: var h := Haken.new(f[1], f[2], Orte.FARBE.get(f[0], Stil.AKZENT)); h.an = not _aus.has(f[0]); h.pressed.connect(func() -> void: h.an = not h.an; _schalte(f[0], h.an)); _filter.add_child(h)
	var hk := _filter.get_children().slice(2); for i in hk.size(): hk[i].focus_neighbor_top = hk[i].get_path_to(hk[posmod(i - 1, hk.size())]); hk[i].focus_neighbor_bottom = hk[i].get_path_to(hk[(i + 1) % hk.size()]); hk[i].focus_neighbor_left = NodePath("."); hk[i].focus_neighbor_right = hk[i].get_path_to(_k)
	r.add_child(B.fuell()); _karte = B.Glas.new(24); _karte.custom_minimum_size.x = 380; _karte.size_flags_vertical = SIZE_SHRINK_BEGIN; _karte.visible = false; r.add_child(_karte)
	var fz := B.reihe(0); inhalt.add_child(fz); var fk := B.Glas.new(0, 8); fk.innen_rand(18, 9); fz.add_child(fk); _fuss = B.reihe(26); fk.add_child(_fuss); fuss_neu()
func auf(d: Dictionary) -> void:
	var p := _ich(); _mitte = d.get("ort", p if p != Vector2.INF else Vector2(15, 700)); _zoom = .85; _zz = .85; _grenzen(); var h: Control = ui.hud; if h.ziel_ort() != Vector2.INF:
		var o := _bei(h.ziel_ort()); if o.id == "punkt" and h.ziel_text() != "": o.name = h.ziel_text()
		if o.id == "punkt" and h.ziel == Vector2.INF: o.art = "job"; o.symbol = h.mini.ziel_symbol; o.farbe = h.mini.ziel_farbe
		_waehle(o, false)
func zu() -> void: Game.settings["karte_filter"] = _aus
func fokus_start() -> Control: return _k
func _schalte(a: String, an: bool) -> void:
	if an: _aus.erase(a)
	else: _aus[a] = true
func _ich() -> Vector2: var p: Node3D = Game.ich(); return Vector2(p.global_position.x, p.global_position.z) if is_instance_valid(p) and p.is_inside_tree() else Vector2.INF

# ------------------------------------------------------------------ Bewegen und Zoomen
func _grenzen() -> void: if size.y > 10.0: _zmin = minf(size.y / WELT.size.y, size.x / WELT.size.x) * .96; _zz = clampf(_zz, _zmin, 4.5); _mitte = _mitte.clamp(WELT.position, WELT.end)
func _passe() -> void: super(); _grenzen()
func _zu_welt(p: Vector2) -> Vector2: return _mitte + (p - size * .5) / _zoom
func _zu_bild(w: Vector2) -> Vector2: return (w - _mitte) * _zoom + size * .5
func _zoome(f: float, um := Vector2.INF) -> void: _zz = clampf(_zz * f, _zmin, 4.5); _zm = um if um != Vector2.INF else size * .5; _anker = _zu_welt(_zm)
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05); _t += dt
	if _warte:
		if not Bild.fertig(): return
		_mat = Bild.ebenen(_welt, true, 1.1); _warte = false; _welt.modulate.a = 0.0; Stil.zug(self).tween_property(_welt, "modulate:a", 1.0, Stil.LANG)
	if _k.has_focus():
		var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down"); for q: Array in [[KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]: if Input.is_physical_key_pressed(q[0]): v += q[1]
		v = v.limit_length(1.0); var z := 0.0; for i in Input.get_connected_joypads(): z += Input.get_joy_axis(i, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(i, JOY_AXIS_TRIGGER_LEFT)
		if Input.is_physical_key_pressed(KEY_KP_ADD) or Input.is_physical_key_pressed(KEY_BRACKETRIGHT): z += 1.0
		if Input.is_physical_key_pressed(KEY_KP_SUBTRACT) or Input.is_physical_key_pressed(KEY_SLASH): z -= 1.0
		if absf(z) > .08: _zoome(exp(z * dt * 1.9))
		if v.length() > .12:
			if _hilfsmaus: _hilfsmaus = false; fuss_neu()
			_mitte += v * v.length() * dt * 900.0 / _zoom * (.45 if not _dran.is_empty() else 1.0); _i = -1; _anker = Vector2.INF
		elif not _hilfsmaus and not _dran.is_empty() and _i < 0: _mitte = _mitte.lerp(_dran.pos, 1.0 - exp(-dt * 7.0))
	_zoom = lerpf(_zoom, _zz, 1.0 - exp(-dt * 14.0)); if _anker != Vector2.INF: _mitte = _anker - (_zm - size * .5) / _zoom; if absf(_zoom - _zz) < .0005 * _zz: _anker = Vector2.INF
	if _i >= 0: _mitte = _mitte.lerp(_wahl.get("pos", _mitte), 1.0 - exp(-dt * 9.0))
	_mitte = _mitte.clamp(WELT.position, WELT.end); _welt.transform = Transform2D(0.0, Vector2(_zoom, _zoom), 0.0, size * .5 - _mitte * _zoom); for m in _mat: m.set_shader_parameter("px", 1.0 / _zoom); m.set_shader_parameter("klein", smoothstep(.45, 1.1, _zoom))
	_dran = _naechster(_maus if _hilfsmaus else size * .5); _auf.queue_redraw()
func _maus_auf(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_maus = e.position; if not _hilfsmaus and e.relative.length() > 1.0: _hilfsmaus = true; fuss_neu()
		if _ziehen: _weit += e.relative.length(); _mitte -= e.relative / _zoom; _anker = Vector2.INF; _i = -1
		_k.mouse_default_cursor_shape = CURSOR_DRAG if _ziehen and _weit > 6.0 else (CURSOR_POINTING_HAND if not _dran.is_empty() else CURSOR_ARROW)
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _i = -1; _zoome(1.22, e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _i = -1; _zoome(1.0 / 1.22, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed: _ziehen = true; _weit = 0.0; _k.grab_focus()
			else: _ziehen = false; if _weit < 6.0 and e.button_index == MOUSE_BUTTON_LEFT: _maus = e.position; _hilfsmaus = true; _dran = _naechster(_maus); _setze()
		elif e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _loesche()
func taste(e: InputEvent) -> bool:
	if _k.has_focus():
		if e.is_action_pressed("ui_accept"): _setze(); return true
		for a in ["ui_left", "ui_right", "ui_up", "ui_down"]: if e.is_action(a): return true
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_DELETE: _loesche(); return true
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_X or e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_X: _x(); return true
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_C or e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_Y:
		if _k.has_focus(): erster(_filter).grab_focus()
		else: _k.grab_focus()
		return true
	return false
func zurueck() -> bool:
	var f := get_viewport().gui_get_focus_owner(); if f == null or f == _k: return false
	_k.grab_focus(); return true
func blaettern(d: int) -> void:
	var l := _sichtbar().filter(func(o: Dictionary) -> bool: return o.wichtig); if l.is_empty(): return
	var a := _ich() if _ich() != Vector2.INF else _mitte; l.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return a.distance_squared_to(x.pos) < a.distance_squared_to(y.pos)); var j := -1; for k in l.size(): if l[k].id == _wahl.get("id", ""): j = k
	j = posmod(j + d, l.size()) if j >= 0 else 0; _hilfsmaus = false; _waehle(l[j]); _i = j; _zz = maxf(_zz, .75); _anker = Vector2.INF; Stil.ton("ui_hover")

# ------------------------------------------------------------------ Auswahl, Ziel, Schnellreise
func _sichtbar() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; for q in _orte + _punkte: if not _aus.has(q.art): o.append(q)
	return o
func _naechster(p: Vector2) -> Dictionary:
	if p == Vector2.INF: return {}
	var b := {}; var d := 24.0; for o in _sichtbar(): if o.wichtig or _zoom > .8: var e := _zu_bild(o.pos).distance_to(p); if e < d: d = e; b = o
	return b
func _bei(w: Vector2) -> Dictionary:
	for o in _orte + _punkte: if o.pos.distance_to(w) < 12.0: return o
	var h: Control = ui.hud; var n: String = h.ziel_name if h.ziel != Vector2.INF and h.ziel.distance_to(w) < 2.0 and h.ziel_name != "" else ""
	if n == "": var s := Geo.street_name(w); n = s if s != "" else "Punkt im Gelände"
	return {id = "punkt", name = n, art = "punkt", symbol = "ziel", pos = w, farbe = Stil.AKZENT, wichtig = false, reise = false, zone = ""}
func _setze() -> void:
	var o: Dictionary = _dran if not _dran.is_empty() else _bei(_zu_welt(_maus if _hilfsmaus and _maus != Vector2.INF else size * .5)); if not WELT.has_point(o.pos): return
	if ui.hud.ziel != Vector2.INF and ui.hud.ziel.distance_to(o.pos) < 3.0: _loesche(); return
	_waehle(o); _ziel_an(o); Stil.ton("ui_ok"); _tafel()
func _ziel_an(o: Dictionary) -> void:
	ui.hud.setze_ziel(o.pos, o.name)
func _loesche() -> void:
	if ui.hud.ziel != Vector2.INF: Stil.ton("ui_zurueck")
	ui.hud.setze_ziel(Vector2.INF); _wahl = {}; _route = {}; _i = -1; _karte.visible = false; fuss_neu()
func _waehle(o: Dictionary, _laut := true) -> void: _wahl = o; var p := _ich(); _route = Weg.route(p, o.pos) if p != Vector2.INF else {}; _tafel(); fuss_neu()
func reise_preis(o: Dictionary) -> int: return Heim.preis() if o.get("id", "") == "werkstatt" else 3 + int(roundf(float(_route.get("m", _ich().distance_to(o.pos) if _ich() != Vector2.INF else 0.0)) / 500.0))
func reise_grund(o: Dictionary) -> String:
	if o.get("id", "") == "werkstatt" and o.get("reise", false): return Heim.grund()
	if not o.get("reise", false): return "Schnellreise geht nur zu bekannten Orten."
	if Game.zu_fuss(): return "Steig erst auf dein Moped."
	if is_instance_valid(Game.player) and Game.player.st.crashed: return "Steh erst wieder auf."
	if not ui.hud.auftrag.is_empty(): return "Nicht während eines Auftrags."
	if ui.hud._stufe > 0: return "Nicht, solange die Streife hinter dir her ist."
	if _ich() != Vector2.INF and _ich().distance_to(o.pos) < 80.0: return "Du bist schon da."
	if int(Game.state.get("money", 0)) < reise_preis(o): return "Dafür fehlt dir das Geld."
	return ""
func _tafel() -> void:
	B.leeren(_karte); if _wahl.is_empty(): _karte.visible = false; return
	var neu := not _karte.visible; _karte.visible = true; var v := B.spalte(10); _karte.add_child(v); var k := B.reihe(14); v.add_child(k); k.add_child(Sym.rect(str(_wahl.symbol), 34, _wahl.farbe)); var kv := B.spalte(-2); kv.size_flags_horizontal = SIZE_EXPAND_FILL; k.add_child(kv); kv.add_child(Stil.label(_wahl.name, "kopf", null, true)); kv.add_child(Stil.label(ART.get(_wahl.art, "Ort"), "hinweis"))
	if _wahl.id == "werkstatt" and _wahl.name == "???": v.add_child(Stil.label("Hinter dem McDonald's soll nachts noch Licht brennen. Fahr hin und schau nach.", "text", Stil.TEXT2, true))
	if _route.get("ok", false) or _route.has("m"): var r := B.reihe(26); v.add_child(r); for q: Array in [["Strecke", Stil.strecke(float(_route.m))], ["Fahrzeit", "%d min" % maxi(1, roundi(float(_route.m) / TEMPO / 60.0))]]: var z := B.spalte(-2); z.add_child(Stil.label(q[0], "hinweis")); z.add_child(Stil.label(q[1], "zahl2")); r.add_child(z)
	var ist: bool = ui.hud.ziel != Vector2.INF and ui.hud.ziel.distance_to(_wahl.pos) < 3.0; v.add_child(B.trenner())
	if _wahl.has("job"):
		var j: Dictionary = _wahl.job; if str(j.get("text", "")) != "": v.add_child(Stil.label(str(j.text), "text", Stil.TEXT2, true))
		var kn := B.Knopf.new("Annehmen", "haupt", "haken", "x"); kn.pressed.connect(_x); if int(j.get("lohn", 0)) > 0: kn.preis = Stil.geld(int(j.lohn)); kn.messen()
		v.add_child(kn)
	elif _wahl.has("mission"):
		var mi: Dictionary = _wahl.mission; v.add_child(Stil.label(str(mi.get("text", "")), "text", Stil.TEXT2, true)); var mk := B.Knopf.new("Nochmal fahren" if mi.get("fertig", false) else "Annehmen", "haupt", "haken", "x"); mk.pressed.connect(_x); var lo: Variant = mi.get("lohn", 0); var geld := int(lo.max()) if lo is Array and not lo.is_empty() else (int(lo) if lo is int or lo is float else 0); if geld > 0: mk.preis = "bis " + Stil.geld(geld) if lo is Array and lo.size() > 1 else Stil.geld(geld); mk.messen()
		v.add_child(mk)
	else:
		var g := reise_grund(_wahl); if _wahl.reise: var heim: bool = _wahl.id == "werkstatt"; var kn := B.Knopf.new("Zur Garage" if heim else "Schnellreise", "haupt", "weg", "x"); kn.preis = Heim.preis_text() if heim else Stil.geld(reise_preis(_wahl)); kn.disabled = g != ""; kn.messen(); kn.pressed.connect(_x); v.add_child(kn)
		if g != "" and _wahl.reise: v.add_child(Stil.label(g, "hinweis", null, true))
	var c := Api.laeuft(); if not c.is_empty() and c.ziel is Vector2 and c.ziel != Vector2.INF and _wahl.pos.distance_to(c.ziel) < 12.0:
		v.add_child(Stil.label("Läuft gerade: " + str(c.titel), "text", Stil.AKZENT, true)); var ab := B.Knopf.new("Auftrag abbrechen", "normal", "zu"); ab.pressed.connect(func() -> void: Api.tu("abbrechen"); _wahl = {}; _route = {}; _karte.visible = false; _punkte = Orte.auftraege(); _k.grab_focus()); v.add_child(ab)
	var zb := B.Knopf.new("Ziel löschen" if ist else "Ziel setzen", "normal", "zu" if ist else "ziel"); zb.pressed.connect(_ziel_knopf.bind(ist)); v.add_child(zb); if neu: Stil.herein(_karte, Vector2(24, 0))
func _ziel_knopf(ist: bool) -> void:
	if ist: _loesche()
	else: _ziel_an(_wahl); _tafel()
	_k.grab_focus()
func _x() -> void:
	if _wahl.is_empty() and _dran.is_empty(): return
	if _wahl.is_empty(): _waehle(_dran)
	if _wahl.has("job"):
		var j := get_tree().get_first_node_in_group("jobs"); if j and j.accept(str(_wahl.job.id)): ui.schliesse_alle()
		else: Events.toast.emit("Geht gerade nicht", str(j.meldung) if j and str(j.get("meldung")) != "" else "Schau im Handy nach.", "warn")
		return
	if _wahl.has("mission"):
		var mi := get_tree().get_first_node_in_group("missions"); if mi and mi.start(str(_wahl.id)): ui.schliesse_alle()
		return
	var g := reise_grund(_wahl); if g != "": Events.toast.emit("Keine Schnellreise", g, "warn"); return
	if _wahl.id == "werkstatt": Heim.los(ui); return
	var h := Weg.halt(_wahl.pos, 90.0); var p: Node3D = Game.player; var e := get_tree().get_first_node_in_group("economy"); if h.is_empty() or not is_instance_valid(p) or e == null or not e.bezahle(reise_preis(_wahl), "Schnellreise", "fahrt"): return
	ui.hud.setze_ziel(Vector2.INF); ui.abblende(ui.reise.bind(h.ort, h.dir))

# ------------------------------------------------------------------ Zeichnen
func _ort(i: int) -> Vector2: var n: Array = Geo.map.nodes[i]; return Vector2(n[0], n[1])
func _strassennamen() -> void:
	var b := {}; for r: Dictionary in Geo.map.roads:
		var n := str(r.get("n", "")); if n == "" or not r.k in ["motorway", "secondary", "tertiary", "residential", "living_street", "service"]: continue
		var l := 0.0; for i in range(1, r.p.size()): l += _ort(r.p[i]).distance_to(_ort(r.p[i - 1]))
		if not b.has(n) or l > b[n][0]: b[n] = [l, r]
	for n: String in b:
		var r: Dictionary = b[n][1]; var h: float = b[n][0] * .5; for i in range(1, r.p.size()):
			var p := _ort(r.p[i - 1]); var q := _ort(r.p[i]); var d := p.distance_to(q); if h > d and i < r.p.size() - 1: h -= d; continue
			var w := (q - p).angle(); if absf(w) > PI * .5: w -= PI * signf(w)
			_namen.append([n, p.lerp(q, clampf(h / maxf(d, .01), 0, 1)), w, .3 if r.k in ["motorway", "secondary", "tertiary"] else .95, b[n][0]]); break
	_namen.sort_custom(func(x: Array, y: Array) -> bool: return x[4] > y[4])
func _text(t: String, p: Vector2, f: Font, g: int, c: Color, a := 1) -> void: var b := Z.breite(t, f, g); var o := Vector2(p.x - b * .5 * a, p.y); _auf.draw_string_outline(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, 6, Color(.04, .047, .06, .92 * c.a)); _auf.draw_string(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, c)
func _male() -> void:
	if _warte: Z.schreibe(_auf, "Karte wird gezeichnet …", size * .5, Stil.kopf(), 24, Stil.TEXT2, 1); return
	_rand_blende(); var f := Stil.inter(500); var sicht := Rect2(Vector2(-40, -40), size + Vector2(80, 80)); var belegt: Array[Rect2] = []; var l := _sichtbar(); var pun: Array = []
	for o in l: if o.wichtig or _zoom > .8: var p := _zu_bild(o.pos); if sicht.has_point(p): var r := lerpf(11.0, 15.0, clampf((_zoom - .25) / .5, 0, 1)) if o.wichtig else 9.5; pun.append([o, p, r]); belegt.append(Rect2(p - Vector2(r, r), Vector2(r, r) * 2))
	var schild: Array = []; for x: Array in pun: if x[0].id != _dran.get("id", "") and x[0].id != _wahl.get("id", "") and (x[0].wichtig and _zoom > .3 or _zoom > 1.9): if _namensschild(x, belegt, false): schild.append(x)
	for q: Array in _namen:
		if _zoom < q[3]: continue
		var p := _zu_bild(q[1]); if not sicht.has_point(p): continue
		var g := 15 if q[3] < .5 else 14; var b := Z.breite(q[0], f, g); if b > q[4] * _zoom * 1.25: continue
		var h := Vector2(absf(cos(q[2])) * b + 16, absf(sin(q[2])) * b + 16); var re := Rect2(p - h * .5, h); if belegt.any(func(x: Rect2) -> bool: return x.intersects(re)): continue
		belegt.append(re); _auf.draw_set_transform(p, q[2]); _text(q[0], Vector2(0, 5), f, g, Color(Stil.TEXT, .82)); _auf.draw_set_transform(Vector2.ZERO)
	_weg_malen(); var i := pun.size() - 1
	while i >= 0:
		var x: Array = pun[i]; i -= 1; if x[0].id != _dran.get("id", "") and x[0].id != _wahl.get("id", ""): _nadel(x[0], x[1], x[2])
	for x: Array in schild: _namensschild(x, belegt, false, true)
	for w: Node3D in Mini.streifen(): if not _aus.has("amt"): var p := _zu_bild(Vector2(w.global_position.x, w.global_position.z)); _auf.draw_circle(p, 13, Color(0, 0, 0, .5), true, -1, true); _auf.draw_circle(p, 11, Stil.POLIZEI, true, -1, true); Sym.male(_auf, "polizei", p, 15, Color.WHITE)
	_du(); var zo: Vector2 = ui.hud.ziel_ort(); if zo != Vector2.INF: var p := _zu_bild(zo); var g := 1.0 + (.18 * sin(_t * 4.0) if not Stil.ruhig else 0.0); _auf.draw_circle(p, 25 * g, Color(Stil.AKZENT, .9), false, 3.0, true); if _wahl.is_empty() or _wahl.pos != zo: _auf.draw_circle(p, 7, Stil.AKZENT, true, -1, true)
	for x: Array in pun: if x[0].id == _dran.get("id", "") or x[0].id == _wahl.get("id", ""): _nadel(x[0], x[1], x[2] * 1.3, true); _namensschild(x, belegt, true)
	if not _hilfsmaus: var m := size * .5; var c := Stil.AKZENT if not _dran.is_empty() else Color.WHITE; for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: _auf.draw_line(m + d * 9, m + d * 23, Color(0, 0, 0, .6), 5.0, true); _auf.draw_line(m + d * 10, m + d * 22, c, 2.5, true)
	_massstab()
## Die Karte laeuft am Weltrand weich in den Hintergrund aus
func _rand_blende() -> void:
	var a := _zu_bild(WELT.position); var e := _zu_bild(WELT.end); var t := 190.0 * _zoom; var c := Color("#0d1014"); var o := Color(c, 0.0); var f := PackedColorArray([c, c, o, o])
	for q: Array in [[a, Vector2(e.x, a.y), Vector2(e.x, a.y + t), Vector2(a.x, a.y + t)], [Vector2(a.x, e.y), e, Vector2(e.x, e.y - t), Vector2(a.x, e.y - t)], [a, Vector2(a.x, e.y), Vector2(a.x + t, e.y), Vector2(a.x + t, a.y)], [Vector2(e.x, a.y), e, Vector2(e.x - t, e.y), Vector2(e.x - t, a.y)]]: _auf.draw_polygon(PackedVector2Array(q), f)
	for q: Rect2 in [Rect2(0, 0, a.x, size.y), Rect2(e.x, 0, size.x - e.x, size.y), Rect2(0, 0, size.x, a.y), Rect2(0, e.y, size.x, size.y - e.y)]: if q.size.x > 0.0 and q.size.y > 0.0: _auf.draw_rect(q, c)
## Sucht rechts, links oder unter dem Symbol Platz fuer den Namen. malen = false: nur Platz belegen (Seite steht dann in x[3])
func _namensschild(x: Array, belegt: Array[Rect2], stark: bool, malen := false) -> bool:
	var t: String = x[0].name; var g := 17 if x[0].wichtig else 14; var fo := Stil.inter(600); var b := Z.breite(t, fo, g); var p: Vector2 = x[1]; var r: float = x[2] * (1.3 if stark else 1.0)
	var l := [[Vector2(r + 7, 6), 0, Rect2(p + Vector2(r + 5, -g * .6), Vector2(b + 6, g * 1.2))], [Vector2(-r - 7, 6), 2, Rect2(p + Vector2(-r - 11 - b, -g * .6), Vector2(b + 6, g * 1.2))], [Vector2(0, r + g + 2), 1, Rect2(p + Vector2(-b * .5, r + 3), Vector2(b, g * 1.2))], [Vector2(0, -r - 7), 1, Rect2(p + Vector2(-b * .5, -r - 5 - g), Vector2(b, g * 1.2))]]
	if stark or malen: var o: Array = l[x[3] if malen else 0]; _text(t, p + o[0], fo, g, Color.WHITE if stark else Stil.TEXT, o[1]); return true
	for i in l.size():
		if belegt.any(func(q: Rect2) -> bool: return q.intersects(l[i][2])): continue
		belegt.append(l[i][2]); x.append(i); return true
	return false
func _nadel(o: Dictionary, p: Vector2, r: float, stark := false) -> void:
	_auf.draw_circle(p, r + 2.0, Color(0, 0, 0, .5), true, -1, true); _auf.draw_circle(p, r, o.farbe if stark or o.art == "job" else Color("#171b22"), true, -1, true)
	if not stark and o.art != "job": _auf.draw_circle(p, r - .75, Color(o.farbe, .95 if o.wichtig else .55), false, 1.75, true)
	Sym.male(_auf, str(o.symbol), p, r * 1.3, Stil.AUF_AKZENT if stark or o.art == "job" else o.farbe)
func _weg_malen() -> void:
	var h: Control = ui.hud; if h.ziel_ort() != Vector2.INF and h.mini.weg.size() > 1 and h.mini.ziel == h.ziel_ort(): _linie(h.mini.weg, h.mini.ziel_farbe if _wahl.is_empty() or h.ziel == Vector2.INF else Stil.AKZENT, 5.5)
	if not _wahl.is_empty() and (h.ziel_ort() == Vector2.INF or h.mini.ziel != h.ziel_ort() or _wahl.pos.distance_to(h.ziel_ort()) > 12.0): _linie(_route.get("pts", PackedVector2Array()), Stil.AKZENT if h.ziel == _wahl.pos else Color.WHITE, 4.0 if h.ziel != _wahl.pos else 5.5)
func _linie(w: PackedVector2Array, f: Color, b: float) -> void:
	if w.size() < 2: return
	var q := PackedVector2Array(); for p in w: q.append(_zu_bild(p))
	_auf.draw_polyline(q, Color(.02, .025, .03, .75), b + 4.5, true); _auf.draw_polyline(q, f, b, true)
func _du() -> void:
	var p := _ich(); if p == Vector2.INF: return
	var c := _zu_bild(p); var v: Vector3 = -Game.player.global_basis.z if not Game.zu_fuss() else Game.fuss.st.transform.basis * Vector3.FORWARD; var h := Vector2(v.x, v.z).normalized(); var n := Vector2(-h.y, h.x); var pu := fmod(_t, 1.8) / 1.8; if not Stil.ruhig: _auf.draw_circle(c, 16 + pu * 26, Color(1, 1, 1, .35 * (1.0 - pu)), false, 2.0, true)
	for q: Array in [[4.5, Color(0, 0, 0, .7)], [0.0, Color.WHITE]]: var e: float = q[0]; _auf.draw_colored_polygon(PackedVector2Array([c + h * (18 + e), c - h * (12 + e) + n * (12 + e), c - h * 6, c - h * (12 + e) - n * (12 + e)]), q[1])
func _massstab() -> void:
	var m := 1000.0; for s: float in [1000.0, 500.0, 200.0, 100.0, 50.0]: m = s; if s * _zoom < 190.0: break
	var b := m * _zoom; var p := Vector2(size.x - float(aussen.get_theme_constant("margin_right")) - b, size.y - float(aussen.get_theme_constant("margin_bottom")) - 10.0); _auf.draw_line(p, p + Vector2(b, 0), Color(0, 0, 0, .6), 5.0); _auf.draw_line(p, p + Vector2(b, 0), Stil.TEXT, 2.0); for x in [0.0, b]: _auf.draw_line(p + Vector2(x, -6), p + Vector2(x, 1), Stil.TEXT, 2.0)
	_text(Stil.strecke(m), p + Vector2(b * .5, -10), Stil.zahl(), 17, Stil.TEXT, 1)

class Haken extends B.Druck:
	var an := true: set = _an_
	var t := ""; var s := ""; var f := Color.WHITE
	func _init(titel: String, sym: String, farbe: Color) -> void: super(); t = titel; s = sym; f = farbe; accessibility_name = titel; toggle_mode = false; custom_minimum_size = Vector2(286, 40)
	func _an_(x: bool) -> void: an = x; queue_redraw()
	func _draw() -> void:
		var e := weich(); if e > .01: draw_style_box(Stil.box(Color(1, 1, 1, .09 * e), 7, Color(Stil.AKZENT, e)), Rect2(Vector2.ZERO, size))
		Sym.male(self, s, Vector2(24, size.y * .5), 22, f if an else Stil.TEXT3); Z.schreibe(self, t, Vector2(48, size.y * .5 + 6), Stil.inter(500), 16, Stil.TEXT if an else Stil.TEXT3, 0, size.x - 92); var q := Rect2(size.x - 34, size.y * .5 - 10, 20, 20)
		draw_style_box(Stil.box(Stil.AKZENT if an else Color(1, 1, 1, .05), 5, Color(1, 1, 1, 0.0 if an else .25)), q); if an: Sym.male(self, "haken", q.get_center(), 15, Stil.AUF_AKZENT)
