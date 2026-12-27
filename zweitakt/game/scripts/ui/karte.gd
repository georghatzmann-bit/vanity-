extends "res://scripts/ui/schirm.gd"
## GROSSE KARTE. Maus: ziehen, Mausrad, Klick = Ziel + Route. Tastatur/Gamepad: Pfeile/Stick schieben, das Fadenkreuz waehlt aus. X = Schnellreise bzw. Auftrag annehmen, C/Y = Filter, Q/E = naechster Ort.
## Das Bild fuellt den ganzen Schirm. Die Spalte links kommt nur, wenn ein Ort gewaehlt ist (was, wie weit, was tun) oder die Filter offen sind. nur_bild = true: nur das Kartenbild (Pause), ohne Spalte und Tasten.
const Bild := preload("res://scripts/ui/kartenbild.gd")
const Api := preload("res://scripts/jobs/handy_api.gd")
const Orte := preload("res://scripts/ui/orte.gd")
const Mini := preload("res://scripts/ui/minikarte.gd")
const Weg := preload("res://scripts/jobs/strecke.gd")
const Heim := preload("res://scripts/shop/heimreise.gd")          ## Schnellreise zur Garage: eigener Preis, eigene Regeln
const WELT := Rect2(-1536, -2048, 3072, 4096)
const FILTER := [["mission", "Missionen", "ziel"], ["job", "Aufträge", "paket"], ["eigen", "Händler, Werkstatt", "moped"], ["laden", "Läden", "einkauf"], ["essen", "Essen", "burger"], ["tanken", "Tankstellen", "tanken"], ["amt", "Ämter und Hilfe", "rathaus"], ["wahrzeichen", "Wahrzeichen", "burg"], ["sonst", "Alles andere", "pin"]]
const ART := {job = "Auftrag", mission = "Mission", eigen = "Rund ums Moped", laden = "Laden", essen = "Essen und Trinken", tanken = "Tankstelle", amt = "Amt oder Hilfe", wahrzeichen = "Wahrzeichen", sonst = "Ort", punkt = "Eigener Punkt", moped = "Hier hast du es abgestellt"}
const SPALTE := 600.0; const BAND := 88.0; const UMLAND := Color("#2f352c")          ## Farbe ausserhalb der Karte
const TEMPO := 11.0                       ## m/s fuer die Fahrzeit-Schaetzung
var _k: Control; var _welt := Node2D.new(); var _auf := Control.new(); var _mat: Array[ShaderMaterial] = []
var _mitte := Vector2.ZERO; var _zoom := .6; var _zz := .6; var _zmin := .2; var _anker := Vector2.INF; var _zm := Vector2.INF
var _ziehen := false; var _weit := 0.0; var _maus := Vector2.INF
var _orte: Array[Dictionary] = []; var _aus := {}; var _dran := {}; var _wahl := {}; var _route := {}; var _t := 0.0; var _i := -1; var _hilfsmaus := true
var _filter: VBoxContainer; var _karte: VBoxContainer; var _links: Control; var _sp: B.Spalte; var _tun: HBoxContainer; var _offen := 0.0; var _zeigt := ""; var nur_bild := false; var spalte_frei := 0.0; var _rueck := 0.0          ## spalte_frei: so breit ist die Spalte darueber (Pause), die Mitte rueckt nach rechts
var _namen: Array = []; var _punkte: Array[Dictionary] = []; var _warte := true
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept" if Z.gamepad or not _hilfsmaus else "klick", "Ziel setzen"], ["blaettern", "Nächster Ort"], ["y", "Filter"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	_k = Control.new(); _k.set_anchors_preset(PRESET_FULL_RECT); _k.focus_mode = FOCUS_NONE if nur_bild else FOCUS_ALL; _k.clip_contents = true; _k.mouse_filter = MOUSE_FILTER_STOP; _k.accessibility_name = "Karte"; add_child(_k); var gr := ColorRect.new(); gr.color = Stil.NACHT; gr.set_anchors_preset(PRESET_FULL_RECT); gr.mouse_filter = MOUSE_FILTER_IGNORE; _k.add_child(gr); _k.add_child(_welt)
	_auf.set_anchors_preset(PRESET_FULL_RECT); _auf.mouse_filter = MOUSE_FILTER_IGNORE; _auf.draw.connect(_male); _k.add_child(_auf); _k.gui_input.connect(_maus_auf); _aus = Game.settings.get("karte_filter", {}).duplicate(); _orte = Orte.liste(); _punkte = Orte.auftraege(); _strassennamen()
	_tun = B.reihe(20); _tun.alignment = BoxContainer.ALIGNMENT_END
	if nur_bild: grundriss(); breite_max = 9999.0; aussen.mouse_filter = MOUSE_FILTER_IGNORE; inhalt.add_child(B.fuell()); inhalt.add_child(_tun); return
	var ba := ColorRect.new(); ba.color = Stil.RUSS; ba.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE); ba.offset_top = -BAND; ba.mouse_filter = MOUSE_FILTER_STOP; add_child(ba); var br := B.rand(RAND, 0, RAND, 0); br.set_anchors_preset(PRESET_FULL_RECT); br.mouse_filter = MOUSE_FILTER_IGNORE; ba.add_child(br)
	var u := B.reihe(48); u.alignment = BoxContainer.ALIGNMENT_END; br.add_child(u); _fuss = B.reihe(32); _fuss.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(_fuss); _tun.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(_tun); fuss_neu()          # unten ein festes Band: Tasten und was man hier tun kann
	_links = Control.new(); _links.set_anchors_preset(PRESET_FULL_RECT); _links.mouse_filter = MOUSE_FILTER_IGNORE; _links.visible = false; add_child(_links); _sp = B.Spalte.new(SPALTE); _links.add_child(_sp); var m := B.rand(RAND, 48, 0, 40); m.mouse_filter = MOUSE_FILTER_STOP; m.set_anchors_preset(PRESET_LEFT_WIDE); _links.add_child(m)
	var v := B.spalte(0); v.custom_minimum_size.x = 424; m.add_child(v); _karte = B.spalte(12); v.add_child(_karte); _filter = B.spalte(0); v.add_child(_filter); _filter.add_child(Stil.label("Karte zeigt", "titel2")); _filter.add_child(B.luft(16))
	for f: Array in FILTER: var h := Haken.new(f[1], f[2], _sp); h.an = not _aus.has(f[0]); h.pressed.connect(func() -> void: h.an = not h.an; _schalte(f[0], h.an)); _filter.add_child(h)
	var hk := _filter.get_children().slice(2); for i in hk.size(): hk[i].focus_neighbor_top = hk[i].get_path_to(hk[posmod(i - 1, hk.size())]); hk[i].focus_neighbor_bottom = hk[i].get_path_to(hk[(i + 1) % hk.size()]); hk[i].focus_neighbor_left = NodePath("."); hk[i].focus_neighbor_right = hk[i].get_path_to(_k)
	_filter.visible = false
## Was steht in der Spalte: "" nichts, "ort", "filter"
func _zeige(was: String) -> void:
	if nur_bild or was == _zeigt: return
	var alt := _zeigt; _zeigt = was; if was != "": _karte.visible = was == "ort"; _filter.visible = was == "filter"
	if was != "" and alt != "": return
	var t := Stil.zug(self); if was != "": _links.visible = true
	t.tween_method(_schieb, _offen, 1.0 if was != "" else 0.0, Stil.MITTEL); if was == "": t.tween_callback(func() -> void: _links.visible = _zeigt != "")
func _schieb(x: float) -> void: _offen = x; _links.position.x = -(1.0 - x) * (SPALTE + 20.0) if not Stil.ruhig else 0.0; _links.modulate.a = 1.0 if not Stil.ruhig else x
func auf(d: Dictionary) -> void:
	var p := _ich(); _mitte = d.get("ort", p if p != Vector2.INF else Vector2(15, 700)); _zoom = .85; _zz = .85; _grenzen(); var h: Control = ui.hud; if h.ziel_ort() != Vector2.INF:
		var o := _bei(h.ziel_ort()); if o.id == "punkt" and h.ziel_text() != "": o.name = h.ziel_text()
		if o.id == "punkt" and h.ziel == Vector2.INF: o.art = "job"; o.symbol = h.mini.ziel_symbol; o.farbe = h.mini.ziel_farbe
		_waehle(o, false)
func zu() -> void: if not nur_bild: Game.settings["karte_filter"] = _aus
func fokus_start() -> Control: return _k
func _schalte(a: String, an: bool) -> void:
	if an: _aus.erase(a)
	else: _aus[a] = true
func _ich() -> Vector2: var p: Node3D = Game.ich(); return Vector2(p.global_position.x, p.global_position.z) if is_instance_valid(p) and p.is_inside_tree() else Vector2.INF

# ------------------------------------------------------------------ Bewegen und Zoomen
func _grenzen() -> void: if size.y > 10.0: _zmin = minf(size.y / WELT.size.y, size.x / WELT.size.x) * .96; _zz = clampf(_zz, _zmin, 4.5); _mitte = _mitte.clamp(WELT.position, WELT.end)
func _passe() -> void: super(); _grenzen()
## Mitte des freien Bildes: rueckt nach rechts, wenn links eine Spalte steht
func _m() -> Vector2: return Vector2(size.x * .5 + _rueck, size.y * .5 if nur_bild else (size.y - BAND) * .5)
func _zu_welt(p: Vector2) -> Vector2: return _mitte + (p - _m()) / _zoom
func _zu_bild(w: Vector2) -> Vector2: return (w - _mitte) * _zoom + _m()
func _zoome(f: float, um := Vector2.INF) -> void: _zz = clampf(_zz * f, _zmin, 4.5); _zm = um if um != Vector2.INF else _m(); _anker = _zu_welt(_zm)
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05); _t += dt
	if _warte:
		if not Bild.fertig(): return
		_mat = Bild.ebenen(_welt, true, 1.1); _warte = false; _welt.modulate.a = 0.0; Stil.zug(self).tween_property(_welt, "modulate:a", 1.0, Stil.LANG)
	var ru := spalte_frei * .42 if nur_bild else SPALTE * .42 * _offen; if absf(ru - _rueck) > .01:          # mit der Maus bleibt das Bild stehen, mit dem Fadenkreuz bleibt der Ort darunter
		if _hilfsmaus and not nur_bild: _mitte.x += (ru - _rueck) / _zoom
		_rueck = ru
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
	_zoom = lerpf(_zoom, _zz, 1.0 - exp(-dt * 14.0)); if _anker != Vector2.INF: _mitte = _anker - (_zm - _m()) / _zoom; if absf(_zoom - _zz) < .0005 * _zz: _anker = Vector2.INF
	if _i >= 0: _mitte = _mitte.lerp(_wahl.get("pos", _mitte), 1.0 - exp(-dt * 9.0))
	_mitte = _mitte.clamp(WELT.position, WELT.end); _welt.transform = Transform2D(0.0, Vector2(_zoom, _zoom), 0.0, _m() - _mitte * _zoom); for m in _mat: m.set_shader_parameter("px", 1.0 / _zoom); m.set_shader_parameter("klein", smoothstep(.45, 1.1, _zoom))
	_dran = _naechster(_maus if _hilfsmaus else _m()); _auf.queue_redraw()
func _maus_auf(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_maus = e.position; if not _hilfsmaus and e.relative.length() > 1.0: _hilfsmaus = true; fuss_neu()
		if _ziehen: _weit += e.relative.length(); _mitte -= e.relative / _zoom; _anker = Vector2.INF; _i = -1
		_k.mouse_default_cursor_shape = CURSOR_DRAG if _ziehen and _weit > 6.0 else (CURSOR_POINTING_HAND if not _dran.is_empty() else CURSOR_ARROW)
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP: _i = -1; _zoome(1.22, e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _i = -1; _zoome(1.0 / 1.22, e.position)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if e.pressed:          # in einer Zeile gehoerte das "else" darunter zum inneren "if": die Karte liess dann nie los
				_ziehen = true; _weit = 0.0
				if not nur_bild: _k.grab_focus()
			else: _ziehen = false; if _weit < 6.0 and e.button_index == MOUSE_BUTTON_LEFT: _maus = e.position; _hilfsmaus = true; _dran = _naechster(_maus); _setze()
		elif e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _loesche()
func taste(e: InputEvent) -> bool:
	if _k.has_focus():
		if e.is_action_pressed("ui_accept"): _setze(); return true
		for a in ["ui_left", "ui_right", "ui_up", "ui_down"]: if e.is_action(a): return true
		if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_DELETE: _loesche(); return true
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_X or e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_X: _x(); return true
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_C or e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_Y:
		if nur_bild: return false
		if _zeigt != "filter": _zeige("filter"); erster(_filter).grab_focus(); Stil.ton("ui_auf")
		else: _filter_weg()
		return true
	return false
func zurueck() -> bool:
	if _zeigt == "filter": _filter_weg(); return true
	return false
func _filter_weg() -> void: _k.grab_focus(); _zeige("ort" if not _wahl.is_empty() else ""); Stil.ton("ui_zurueck")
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
	return {id = "punkt", name = n, art = "punkt", symbol = "ziel", pos = w, farbe = Stil.SCHILD, wichtig = false, reise = false, zone = ""}
func _setze() -> void:
	var o: Dictionary = _dran if not _dran.is_empty() else _bei(_zu_welt(_maus if _hilfsmaus and _maus != Vector2.INF else _m())); if not WELT.has_point(o.pos): return
	if ui.hud.ziel != Vector2.INF and ui.hud.ziel.distance_to(o.pos) < 3.0: _loesche(); return
	_waehle(o); _ziel_an(o); Stil.ton("ui_ok"); _tafel()
func _ziel_an(o: Dictionary) -> void:
	ui.hud.setze_ziel(o.pos, o.name, Heim.hupen() if o.get("id", "") == "werkstatt" else Heim.VOR_HAUS if o.get("id", "") == "zuhause" else "")
func _loesche() -> void:
	if ui.hud.ziel != Vector2.INF: Stil.ton("ui_zurueck")
	ui.hud.setze_ziel(Vector2.INF); _wahl = {}; _route = {}; _i = -1; _tafel()
func _waehle(o: Dictionary, _laut := true) -> void: _wahl = o; var p := _ich(); _route = Weg.route(p, o.pos) if p != Vector2.INF else {}; _tafel(); fuss_neu()
func reise_preis(o: Dictionary) -> int: return Heim.preis() if o.get("id", "") == Heim.id() else 3 + int(roundf(float(_route.get("m", _ich().distance_to(o.pos) if _ich() != Vector2.INF else 0.0)) / 500.0))
func reise_grund(o: Dictionary) -> String:
	if o.get("id", "") == Heim.id() and o.get("reise", false): return Heim.grund()
	if not o.get("reise", false): return "Schnellreise geht nur zu bekannten Orten."
	if Game.zu_fuss(): return "Steig erst auf dein Moped."
	if is_instance_valid(Game.player) and Game.player.st.crashed: return "Steh erst wieder auf."
	var pa := Heim.panne(); if pa != "": return pa
	var fest: String = Heim.haelt_fest(ui.hud.auftrag); if fest != "": return fest          # nur mit Ladung, Leihmoped oder mitten im Rennen
	if ui.hud._stufe > 0: return "Nicht, solange die Streife hinter dir her ist."
	if _ich() != Vector2.INF and _ich().distance_to(o.pos) < 80.0: return "Du bist schon da."
	if int(Game.state.get("money", 0)) < reise_preis(o): return "Dafür fehlt dir das Geld."
	return ""
func _lohn(q: Dictionary) -> String:
	var lo: Variant = q.get("lohn", 0); var g := int(lo.max()) if lo is Array and not lo.is_empty() else (int(lo) if lo is int or lo is float else 0); if g <= 0: return ""
	return "bis " + Stil.geld(g) if lo is Array and lo.size() > 1 else Stil.geld(g)
## Links: was ist das, wie weit, ein Satz. Unten rechts gross: was man hier mit einer Taste tun kann
func _tafel() -> void:
	B.leeren(_tun); if _wahl.is_empty(): _zeige("filter" if _zeigt == "filter" else ""); return
	var g := reise_grund(_wahl) if not _wahl.has("job") and not _wahl.has("mission") else ""; var heim: bool = _wahl.id == Heim.id(); var wort := ""
	if _wahl.has("job") or _wahl.has("mission"): wort = "Nochmal fahren" if _wahl.has("mission") and _wahl.mission.get("fertig", false) else "Annehmen"
	elif _wahl.reise and g == "": wort = ("Zur Garage" if heim else "Hinreisen") + ("" if heim and Heim.preis() == 0 else "  " + (Heim.preis_text() if heim else Stil.geld(reise_preis(_wahl))))
	elif heim and _wahl.reise and not Heim.hilfe().is_empty(): wort = "Abschleppen lassen  " + Stil.geld(int(Heim.hilfe().preis))
	if wort != "": var k := B.Tun.new(wort, "x", 52 if nur_bild else 46, not nur_bild); k.pressed.connect(_x); _tun.add_child(k)
	if nur_bild: return
	B.leeren(_karte); _karte.add_child(Stil.label(_wahl.name, "titel2", null, true)); if _wahl.id == "werkstatt" and _wahl.name == "???": _karte.add_child(Stil.label("Hinter dem McDonald's steht ein weißer Schuppen, und nachts brennt dort Licht. Stell dich vor das Tor und hup zweimal.", "satz", null, true))
	elif not _wahl.has("job") and not _wahl.has("mission") and _wahl.art != "punkt": _karte.add_child(Stil.label(ART.get(_wahl.art, "Ort"), "satz_leise"))
	if _route.has("m"): var wm: float = ui.hud.rest if ui.hud.ziel == _wahl.pos and get_tree().paused and ui.hud.rest > 0.0 else float(_route.m); var mi := maxi(1, roundi(wm / TEMPO / 60.0)); _karte.add_child(Stil.label("%s, etwa %d %s" % [Stil.strecke(wm), mi, "Minute" if mi == 1 else "Minuten"], "satz"))
	for a: String in ["job", "mission"]:
		if not _wahl.has(a): continue
		var q: Dictionary = _wahl[a]; var l := _lohn(q); if str(q.get("text", "")) != "": _karte.add_child(B.luft(4)); _karte.add_child(Stil.label(str(q.text), "satz", null, true))
		if l != "": _karte.add_child(B.luft(4)); _karte.add_child(Stil.label(l, "titel2"))
	if g != "" and _wahl.reise: _karte.add_child(B.luft(4)); _karte.add_child(Stil.label("Hinreisen: " + g, "satz_leise", null, true))
	_karte.add_child(B.luft(12)); var ist: bool = ui.hud.ziel != Vector2.INF and ui.hud.ziel.distance_to(_wahl.pos) < 3.0; _zeile("Ziel löschen" if ist else "Ziel setzen", _ziel_knopf.bind(ist))
	var c := Api.laeuft(); if not c.is_empty() and c.ziel is Vector2 and c.ziel != Vector2.INF and _wahl.pos.distance_to(c.ziel) < 12.0: _zeile("Auftrag abbrechen", func() -> void: Api.tu("abbrechen"); _wahl = {}; _route = {}; _punkte = Orte.auftraege(); _k.grab_focus(); _tafel())
	if _zeigt != "filter": _zeige("ort")
func _zeile(t: String, tu: Callable) -> void: var m := B.MenueZeile.new(t, "", 32); m.spalte = _sp; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); _karte.add_child(m)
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
	if _wahl.id == Heim.id() and _wahl.reise and Heim.grund() != "" and not Heim.hilfe().is_empty(): Heim.abschleppen(); return
	var g := reise_grund(_wahl); if g != "": Events.toast.emit("Keine Schnellreise", g, "warn"); return
	if _wahl.id == Heim.id(): Heim.los(ui); return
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
func _text(t: String, p: Vector2, f: Font, g: int, c: Color, a := 1) -> void: var b := Z.breite(t, f, g); var o := Vector2(p.x - b * .5 * a, p.y); _auf.draw_string_outline(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, 6, Color(Stil.RUSS, .85 * c.a)); _auf.draw_string(f, o, t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, c)
func _male() -> void:
	if _warte: Z.schreibe(_auf, "Karte wird gezeichnet …", _m(), Stil.satz(), 28, Stil.TEXT2, 1); return
	_rand_blende(); var f := Stil.satz(); var sicht := Rect2(Vector2(-40, -40), size + Vector2(80, 80)); var belegt: Array[Rect2] = []; var l := _sichtbar(); var pun: Array = []
	for o in l: if o.wichtig or _zoom > .8: var p := _zu_bild(o.pos); if sicht.has_point(p): var r := lerpf(11.0, 15.0, clampf((_zoom - .25) / .5, 0, 1)) if o.wichtig else 8.0; pun.append([o, p, r]); belegt.append(Rect2(p - Vector2(r, r), Vector2(r, r) * 2))
	for x: Array in pun: if x[0].id == _dran.get("id", "") or x[0].id == _wahl.get("id", ""): belegt.append(Rect2(x[1] + Vector2(x[2] * 1.3, -20), Vector2(Z.breite(x[0].name, Stil.satz(), 26) + 18, 40)))          # Platz fuer den Namen des gewaehlten Orts
	if nur_bild: belegt.append(Rect2(_tun.global_position - Vector2(10, 4), _tun.size + Vector2(20, 8))); belegt.append(Rect2(0, size.y - 100, spalte_frei + 420, 100))          # unter Schild und Taste keine Namen
	var schild: Array = []; for x: Array in pun: if x[0].id != _dran.get("id", "") and x[0].id != _wahl.get("id", "") and (x[0].wichtig and _zoom > .3 or _zoom > 1.9): if _namensschild(x, belegt, false): schild.append(x)
	for q: Array in _namen:
		if _zoom < q[3]: continue
		var p := _zu_bild(q[1]); if not sicht.has_point(p): continue
		var g := 20 if q[3] < .5 else 18; var b := Z.breite(q[0], f, g); if b > q[4] * _zoom * 1.25: continue
		var h := Vector2(absf(cos(q[2])) * b + 16, absf(sin(q[2])) * b + 16); var re := Rect2(p - h * .5, h); if belegt.any(func(x: Rect2) -> bool: return x.intersects(re)): continue
		belegt.append(re); _auf.draw_set_transform(p, q[2]); _text(q[0], Vector2(0, 6), f, g, Color(Stil.TEXT, .8)); _auf.draw_set_transform(Vector2.ZERO)
	for x: Array in pun: if float(x[0].get("umkreis", 0.0)) > 0.0: var kr: float = float(x[0].umkreis) * _zoom; _auf.draw_circle(x[1], kr, Color(Stil.SCHILD, .20), true, -1, true); _auf.draw_circle(x[1], kr, Color(Stil.SCHILD, .9), false, 2.5, true)
	_weg_malen(); var i := pun.size() - 1
	while i >= 0:
		var x: Array = pun[i]; i -= 1; if x[0].id != _dran.get("id", "") and x[0].id != _wahl.get("id", ""): _nadel(x[0], x[1], x[2])
	for x: Array in schild: _namensschild(x, belegt, false, true)
	for w: Node3D in Mini.streifen(): if not _aus.has("amt"): var p := _zu_bild(Vector2(w.global_position.x, w.global_position.z)); _auf.draw_circle(p, 13, Stil.RUSS, true, -1, true); _auf.draw_circle(p, 10, Stil.POLIZEI, true, -1, true)
	_du(); var zo: Vector2 = ui.hud.ziel_ort(); if zo != Vector2.INF: var p := _zu_bild(zo); var g := 1.0 + (.18 * sin(_t * 4.0) if not Stil.ruhig else 0.0); _auf.draw_circle(p, 27 * g, Stil.RUSS, false, 7.0, true); _auf.draw_circle(p, 27 * g, Stil.SCHILD, false, 4.0, true); if _wahl.is_empty() or _wahl.pos != zo: _auf.draw_circle(p, 13, Stil.RUSS, true, -1, true); _auf.draw_circle(p, 10, Stil.SCHILD, true, -1, true)
	for x: Array in pun: if x[0].id == _dran.get("id", "") or x[0].id == _wahl.get("id", ""): _nadel(x[0], x[1], x[2] * 1.3, true); _namensschild(x, belegt, true)
	if not _hilfsmaus: var m := _m(); var c := Stil.PAPIER; for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: _auf.draw_line(m + d * 9, m + d * 23, Stil.RUSS, 7.0); _auf.draw_line(m + d * 10, m + d * 22, c, 4.0)
	if nur_bild: _wohin()
	else: _massstab()
## Die Karte laeuft am Weltrand weich in dunkles Land aus, nicht in Schwarz: sonst stehen links und rechts zwei schwarze Balken
func _rand_blende() -> void:
	var a := _zu_bild(WELT.position); var e := _zu_bild(WELT.end); var t := 260.0 * _zoom; var c := UMLAND; var o := Color(c, 0.0); var f := PackedColorArray([c, c, o, o])
	for q: Array in [[a, Vector2(e.x, a.y), Vector2(e.x, a.y + t), Vector2(a.x, a.y + t)], [Vector2(a.x, e.y), e, Vector2(e.x, e.y - t), Vector2(a.x, e.y - t)], [a, Vector2(a.x, e.y), Vector2(a.x + t, e.y), Vector2(a.x + t, a.y)], [Vector2(e.x, a.y), e, Vector2(e.x - t, e.y), Vector2(e.x - t, a.y)]]: _auf.draw_polygon(PackedVector2Array(q), f)
	for q: Rect2 in [Rect2(0, 0, a.x, size.y), Rect2(e.x, 0, size.x - e.x, size.y), Rect2(0, 0, size.x, a.y), Rect2(0, e.y, size.x, size.y - e.y)]: if q.size.x > 0.0 and q.size.y > 0.0: _auf.draw_rect(q, c)
## Sucht rechts, links oder unter dem Symbol Platz fuer den Namen. malen = false: nur Platz belegen (Seite steht dann in x[3])
func _namensschild(x: Array, belegt: Array[Rect2], stark: bool, malen := false) -> bool:
	var t: String = x[0].name; var g := (26 if stark else 22) if x[0].wichtig else 18; var fo := Stil.satz(); var b := Z.breite(t, fo, g); var p: Vector2 = x[1]; var r: float = x[2] * (1.3 if stark else 1.0)
	var l := [[Vector2(r + 7, 6), 0, Rect2(p + Vector2(r + 5, -g * .6), Vector2(b + 6, g * 1.2))], [Vector2(-r - 7, 6), 2, Rect2(p + Vector2(-r - 11 - b, -g * .6), Vector2(b + 6, g * 1.2))], [Vector2(0, r + g + 2), 1, Rect2(p + Vector2(-b * .5, r + 3), Vector2(b, g * 1.2))], [Vector2(0, -r - 7), 1, Rect2(p + Vector2(-b * .5, -r - 5 - g), Vector2(b, g * 1.2))]]
	if stark or malen: var o: Array = l[x[3] if malen else 0]; _text(t, p + o[0], fo, g, Stil.PAPIER, o[1]); return true
	for i in l.size():
		if belegt.any(func(q: Rect2) -> bool: return q.intersects(l[i][2])): continue
		belegt.append(l[i][2]); x.append(i); return true
	return false
## Marken: Russ mit hellem Zeichen. Auftraege und Missionen gelb, der gewaehlte Ort hell und groesser
func _nadel(o: Dictionary, p: Vector2, r: float, stark := false) -> void:
	var g: bool = o.art in ["job", "mission", "moped"]; var f := Stil.PAPIER if stark else (Stil.SCHILD if g else Stil.RUSS); var q := Vector2(r, r)
	if not o.wichtig and not stark: _auf.draw_rect(Rect2(p - q, q * 2.0), Color(Stil.RUSS, .8)); Sym.male(_auf, str(o.symbol), p, r * 1.4, Stil.TEXT2); return
	_auf.draw_rect(Rect2(p - q - Vector2(3, 3), q * 2.0 + Vector2(6, 6)), Stil.RUSS); _auf.draw_rect(Rect2(p - q, q * 2.0), f); Sym.male(_auf, str(o.symbol), p, r * 1.5, Stil.PAPIER if f == Stil.RUSS else Stil.RUSS)
func _weg_malen() -> void:
	var h: Control = ui.hud; if h.ziel_ort() != Vector2.INF and h.mini.weg.size() > 1 and h.mini.ziel == h.ziel_ort(): _linie(h.mini.weg, Stil.SCHILD, 7.0)
	if not _wahl.is_empty() and (h.ziel_ort() == Vector2.INF or h.mini.ziel != h.ziel_ort() or _wahl.pos.distance_to(h.ziel_ort()) > 12.0): _linie(_route.get("pts", PackedVector2Array()), Stil.SCHILD if h.ziel == _wahl.pos else Stil.PAPIER, 5.0 if h.ziel != _wahl.pos else 7.0)
func _linie(w: PackedVector2Array, f: Color, b: float) -> void:
	if w.size() < 2: return
	var q := PackedVector2Array(); for p in w: q.append(_zu_bild(p))
	_auf.draw_polyline(q, Stil.RUSS, b + 5.0, true); _auf.draw_polyline(q, f, b, true)
func _du() -> void:
	var p := _ich(); if p == Vector2.INF: return
	var c := _zu_bild(p); var v: Vector3 = Vector3.UP.cross(Game.player.global_basis.x) if not Game.zu_fuss() else Game.fuss.st.transform.basis * Vector3.FORWARD; var h := Vector2(v.x, v.z).normalized(); var n := Vector2(-h.y, h.x); var pu := fmod(_t, 1.8) / 1.8; if not Stil.ruhig: _auf.draw_circle(c, 16 + pu * 26, Color(1, 1, 1, .35 * (1.0 - pu)), false, 2.0, true)
	for q: Array in [[5.0, Stil.RUSS], [0.0, Stil.PAPIER]]: var e: float = q[0]; _auf.draw_colored_polygon(PackedVector2Array([c + h * (18 + e), c - h * (12 + e) + n * (12 + e), c - h * 6, c - h * (12 + e) - n * (12 + e)]), q[1])
func _massstab() -> void:
	var m := 1000.0; for s: float in [1000.0, 500.0, 200.0, 100.0, 50.0]: m = s; if s * _zoom < 190.0: break
	var b := m * _zoom; var p := Vector2(size.x - RAND - b, 64.0)
	for q: Array in [[Stil.RUSS, 6.0], [Stil.PAPIER, 3.0]]: _auf.draw_polyline(PackedVector2Array([p + Vector2(0, -8), p, p + Vector2(b, 0), p + Vector2(b, -8)]), q[0], q[1])
	_text(Stil.strecke(m), p + Vector2(b * .5, -12), Stil.satz(), 22, Stil.PAPIER, 1)
## Pause: gelbes Schild, wohin es geht und wie weit noch
func _wohin() -> void:
	var h: Control = ui.hud; if h.ziel_ort() == Vector2.INF or h.ziel_text() == "": return
	var y := size.y - 40.0 - 52.0; Z.schild(_auf, Orte.hin(h.ziel_text()) + ("  " + h.mini.ziel_weit if h.mini.ziel_weit != "" else ""), Vector2(spalte_frei - y * Stil.SCHRAEGE + 34.0, y), 52.0)

## Eine Filterzeile: Zeichen wie auf der Karte, Name, rechts An oder Aus
class Haken extends B.MenueZeile:
	var an := true: set = _an_
	var s := ""
	func _init(t: String, sym: String, sp: B.Spalte) -> void: super(t, "", 32); s = sym; spalte = sp; custom_minimum_size = Vector2(424, 52); size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	func _an_(x: bool) -> void: an = x; accessibility_description = "An" if x else "Aus"; queue_redraw()
	func _draw() -> void:
		var e := weich(); var f := Stil.RUSS if e > .45 else (Stil.TEXT if an else Stil.TEXT3); var y := size.y * .5 + 11.0; if e > .003: var o := get_global_transform().origin / maxf(.01, get_global_transform().get_scale().x); var x0 := -o.x; Z.balken(self, Rect2(x0, 0, lerpf(0.0, spalte.kante(o.y) - o.x - x0, e), size.y), Color(Stil.PAPIER, minf(1.0, e * 3.0)))
		Sym.male(self, s, Vector2(14, size.y * .5), 28, f); Z.schreibe(self, titel, Vector2(46, y), Stil.titel() if e > .45 else Stil.liste(), 30, f); Z.schreibe(self, "An" if an else "Aus", Vector2(size.x - 14, y - 1), Stil.satz(), 26, f, 2)
