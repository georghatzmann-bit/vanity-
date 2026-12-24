extends Control
## SCHRAUB-HANDLUNG: kurzes Einbauen ueber dem 3D-Bild.
##   Schraube.new(titel, art, sek)     art "selbst": drei Schrauben, Taste halten und im gruenen Feld loslassen. Sonst Name des Mitarbeiters: Fortschritt mit Spruch
##   signal fertig(guete)              0..1 (Anteil sauber angezogener Schrauben; Mitarbeiter = 1). Nie eine Strafe, nur ein kleiner Bonus
##   ueberspringen()                   sofort fertig (guete 0 beim Selberschrauben)
signal fertig(guete: float)
signal schraube(n: int)                    ## eine Schraube sitzt (Funken am Bauteil)
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const SPRUCH := {toni = ["Gib mir den Zehner. Nein, den anderen.", "Das sitzt gleich besser als ab Werk.", "Motoren lügen nicht. Kunden schon."], jessi = ["Kabel sind wie Spaghetti, nur leckerer.", "Kurz halten, ich hab's gleich.", "Wenn's funkt, war's Absicht."], olaf = ["Fest ist fest. Und ab ist ab.", "Erst denken, dann Hammer.", "Das hält länger als der Feldweg."]}
const NAME := {toni = "Toni", jessi = "Jessi", olaf = "Olaf"}
const BREITE := 620.0
var titel := ""; var art := "selbst"; var sek := 2.4; var guete := 0.0
var _n := 0; var _gut := 0; var _m := 0.0; var _halt := false; var _ziel := .76; var _weit := .12; var _t := 0.0; var _blitz := 0.0; var _ok := false; var _ende := false; var _pause := 0.0; var _text := ""; var _dreh := 0.0; var _da := 0.0; var _takt := 0.0
func _init(t := "", a := "selbst", s := 2.4) -> void:
	titel = t; art = a; sek = s; set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_STOP; focus_mode = Control.FOCUS_ALL; accessibility_name = t; accessibility_description = "Halten und im grünen Feld loslassen"
	for k: String in ["left", "right", "top", "bottom"]: set("focus_neighbor_" + k, NodePath("."))
	focus_next = NodePath("."); focus_previous = NodePath("."); _text = (SPRUCH.get(a, [""]) as Array).pick_random(); _neu()
func _ready() -> void: grab_focus.call_deferred(); Stil.ton("ui_auf")
func _neu() -> void: _m = 0.0; _halt = false; _ziel = randf_range(.62, .84); _weit = .135 - .018 * _n
func ueberspringen() -> void: if not _ende: _schluss(1.0 if art != "selbst" else float(_gut) / 3.0)
func _schluss(g: float) -> void: _ende = true; guete = g; fertig.emit(g)
func _druck(an: bool) -> void:
	if art != "selbst" or _ende or _pause > 0.0: return
	if an and not _halt: _halt = true; _takt = 0.0
	elif not an and _halt: _halt = false; _werten()
func _werten() -> void:
	if _m < .12: _m = 0.0; return                                   # nur angetippt
	_ok = absf(_m - _ziel) <= _weit * .5; if _ok: _gut += 1
	_blitz = 1.0; _pause = .42; _n += 1; Stil.ton("schlagschrauber" if _ok else "ratsche"); schraube.emit(_n)
func _gui_input(e: InputEvent) -> void:
	if e.is_action("ui_accept"): _druck(e.is_pressed()); accept_event()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT: _druck(e.pressed); accept_event()
func _notification(w: int) -> void: if w == NOTIFICATION_FOCUS_EXIT and _halt: _druck(false)
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05); _t += dt; _da = minf(1.0, _da + dt / .22); _blitz = maxf(0.0, _blitz - dt * 2.6); queue_redraw(); if _ende: return
	if art != "selbst":
		_dreh += dt * 9.0; _takt += dt; if _takt > .8: _takt = 0.0; Stil.ton("ratsche"); schraube.emit(_n)
		if _t >= sek: _schluss(1.0)
		return
	if _pause > 0.0:
		_pause -= dt
		if _pause <= 0.0:
			if _n >= 3: _schluss(_gut / 3.0)
			else: _neu()
		return
	if _halt:
		_m += dt * (.42 + .75 * _m); _dreh += dt * (7.0 - 4.5 * _m); _takt += dt; if _takt > .16: _takt = 0.0; Stil.ton("ratsche")
		if _m >= 1.0: _m = 1.0; _halt = false; _werten()
func _draw() -> void:
	var a := Stil.sanft(_da); var b := minf(BREITE, size.x - 80.0); var h := 196.0; var p := Vector2((size.x - b) * .5, size.y - h - 118.0 + 26.0 * (1.0 - a)); draw_set_transform(Vector2.ZERO); modulate.a = a
	draw_rect(Rect2(Vector2.ZERO, size), Color(.02, .024, .03, .30)); draw_style_box(Stil.box(Color(.05, .058, .072, .94), 10, Color(1, 1, 1, .12)), Rect2(p, Vector2(b, h)))
	var m := p + Vector2(64, 74); _schraube(m, _dreh); var x := p.x + 122.0; var br := b - 122.0 - 32.0
	if art != "selbst":
		Z.schreibe(self, "%s schraubt: %s" % [NAME.get(art, art), titel], Vector2(x, p.y + 46), Stil.kopf(), 25, Stil.TEXT, 0, br); Z.schreibe(self, "„%s“" % _text, Vector2(x, p.y + 78), Stil.inter(), 17, Stil.TEXT2, 0, br); var r := Rect2(x, p.y + 104, br, 10); draw_style_box(Stil.box(Stil.FLAECHE3, 5), r); draw_style_box(Stil.box(Stil.AKZENT, 5), Rect2(r.position, Vector2(maxf(10.0, br * clampf(_t / sek, 0, 1)), 10)))
	else:
		Z.schreibe(self, "Einbauen: " + titel, Vector2(x, p.y + 42), Stil.kopf(), 25, Stil.TEXT, 0, br - 110)
		for i in 3: var c := Vector2(p.x + b - 40 - (2 - i) * 32, p.y + 34); draw_circle(c, 10, Stil.gut() if i < _gut else (Stil.TEXT3 if i < _n else Stil.FLAECHE3), true, -1, true); if i < _gut: Sym.male(self, "haken", c, 15, Stil.GRUND)
		var r := Rect2(x, p.y + 78, br, 26); draw_style_box(Stil.box(Stil.FLAECHE3, 6), r); var z := Rect2(x + br * (_ziel - _weit * .5), r.position.y, br * _weit, 26); draw_style_box(Stil.box(Color(Stil.gut(), .85), 4), z); draw_style_box(Stil.rahmen(Color(1, 1, 1, .5), 4, 1), z)
		if _m > .005: draw_style_box(Stil.box(Color(1, 1, 1, .30), 6), Rect2(r.position, Vector2(br * _m, 26)))
		var zx := x + br * _m; draw_line(Vector2(zx, r.position.y - 7), Vector2(zx, r.end.y + 7), Color.WHITE if _blitz <= 0.0 else (Stil.gut() if _ok else Stil.WARNUNG), 4.0)
		Z.schreibe(self, "lose", Vector2(x, r.end.y + 22), Stil.inter(), 14, Stil.TEXT3); Z.schreibe(self, "zu fest", Vector2(x + br, r.end.y + 22), Stil.inter(), 14, Stil.TEXT3, 2)
		Z.schreibe(self, ("Sitzt!" if _ok else "Geht auch.") if _blitz > 0.0 else "Schraube %d von 3" % mini(_n + 1, 3), Vector2(x + br * .5, r.end.y + 22), Stil.inter(600), 15, Stil.TEXT if _blitz > 0.0 else Stil.TEXT2, 1)
	var y := p.y + h - 22.0; var xx := p.x + 32.0
	if art == "selbst": xx += Z.tastenkappe(self, Z.taste_name("ui_accept"), Vector2(xx, y - 20), 27) + 10; xx += Z.schreibe(self, "Halten, im grünen Feld loslassen", Vector2(xx, y), Stil.inter(), 16, Stil.TEXT2) + 30
	xx += Z.tastenkappe(self, Z.taste_name("ui_cancel"), Vector2(xx, y - 20), 27) + 10; Z.schreibe(self, "Überspringen", Vector2(xx, y), Stil.inter(), 16, Stil.TEXT2)
func _schraube(m: Vector2, w: float) -> void:
	draw_circle(m, 38, Stil.FLAECHE3, true, -1, true); draw_arc(m, 38, 0, TAU, 48, Color(1, 1, 1, .12), 1.5, true); var l := PackedVector2Array(); for i in 6: l.append(m + Vector2.from_angle(w + i * TAU / 6.0) * 25.0)
	draw_colored_polygon(l, Color("#aab0bb").lerp(Color.WHITE, _blitz * .6)); l.append(l[0]); draw_polyline(l, Color("#d8dce4"), 2.0, true); draw_circle(m, 13, Color("#7b828f"), true, -1, true); draw_line(m, m + Vector2.from_angle(w) * 62.0, Color("#c3c8d2"), 8.0, true); draw_circle(m + Vector2.from_angle(w) * 62.0, 8.0, Stil.AKZENT, true, -1, true); if _blitz > 0.0: draw_arc(m, 38 + 14 * (1.0 - _blitz), 0, TAU, 48, Color(Stil.gut() if _ok else Stil.WARNUNG, _blitz), 3.0, true)
