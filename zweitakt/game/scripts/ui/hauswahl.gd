extends "res://scripts/ui/karte.gd"
## "WO WOHNST DU?" Dieselbe Karte wie im Spiel, aber mit allen Haeusern zum Aussuchen. Ein Haus antippen, links steht die Strasse und ob eine Garage danebensteht, "Hier wohne ich" nimmt es.
##   ui.oeffne("hauswahl", {danach = Callable})   Online vor dem Start (ui/lobby.gd). Ohne danach: umziehen, danach zurueck
## Hausnummern stehen nirgends, auch nicht in den Daten. Mehrere duerfen im selben Haus wohnen.
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const HELL := Color("#ffb020"); const MATT := Color("#8bd6a4")
var _danach := Callable(); var _h: Array[Dictionary] = []; var _fertig := false; var _kopf: Control
func hinweise() -> Array: return [["ui_accept" if Z.gamepad or not _hilfsmaus else "klick", "Haus aussuchen"], ["blaettern", "Such mir eins aus"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	super(); _aus = {}; _orte = []; _punkte = []
	for h: Array in Zuhause.liste(): _h.append({id = "haus%d" % int(h[0]), nr = int(h[0]), name = str(h[3]), art = "haus", symbol = "haus", pos = Vector2(h[1], h[2]), tor = Zuhause.ort(h), garage = int(h[4]) == 1, farbe = HELL, wichtig = false, reise = false, zone = ""})
	var t := B.spalte(4); t.mouse_filter = MOUSE_FILTER_IGNORE; t.set_anchors_and_offsets_preset(PRESET_CENTER_TOP); t.grow_horizontal = GROW_DIRECTION_BOTH; t.offset_top = 40; add_child(t); _kopf = t
	for x: Array in [["Wo wohnst du?", "titel"], ["Tipp ein Haus an. Dort startest du, und deine Garage ist gleich daneben.", "satz"]]: var l := Stil.label(x[0], x[1]); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_color_override("font_outline_color", Stil.RUSS); l.add_theme_constant_override("outline_size", 10); l.mouse_filter = MOUSE_FILTER_IGNORE; t.add_child(l)
func auf(d: Dictionary) -> void:
	_danach = d.get("danach", Callable()); _mitte = Vector2(-40, 900); _zoom = .85; _zz = 1.25; _grenzen()
	for o in _h: if Zuhause.da() and o.nr == int(Zuhause.haus()[0]): _mitte = o.pos; _zz = 1.8; _waehle(o)
func zu() -> void: pass
func _sichtbar() -> Array[Dictionary]: return _h
func _naechster(p: Vector2) -> Dictionary:
	if p == Vector2.INF: return {}
	var w := _zu_welt(p); var b := {}; var d := 26.0 / _zoom; for o in _h: var e: float = o.pos.distance_to(w); if e < d: d = e; b = o
	return b
func _setze() -> void:
	if _dran.is_empty(): return
	_waehle(_dran); Stil.ton("ui_ok")
func _loesche() -> void: _wahl = {}; _route = {}; _i = -1; _tafel()
func _waehle(o: Dictionary, _laut := true) -> void: _wahl = o; _route = {}; _tafel(); fuss_neu()
## Such mir eins aus: mit Garage, nicht weit vom Marktplatz
func blaettern(_d: int) -> void:
	var l := _h.filter(func(o: Dictionary) -> bool: return o.garage and o.pos.distance_to(Vector2(15, 975)) < 650.0 and o.id != _wahl.get("id", "")); if l.is_empty(): return
	_waehle(l.pick_random()); _i = 0; _zz = maxf(_zz, 1.8); _anker = Vector2.INF; Stil.ton("ui_hover")
func taste(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and e.physical_keycode in [KEY_C, KEY_DELETE] or e is InputEventJoypadButton and e.button_index == JOY_BUTTON_Y: return true
	return super(e)
func _x() -> void: if not _wahl.is_empty(): _nimm()
func _tafel() -> void:
	_kopf.visible = _wahl.is_empty(); B.leeren(_tun); if _wahl.is_empty(): _zeige(""); return
	var k := B.Tun.new("Hier wohne ich", "x", 46, true); k.pressed.connect(_nimm); _tun.add_child(k)
	B.leeren(_karte); _karte.add_child(Stil.label(_wahl.name, "titel2", null, true)); _karte.add_child(Stil.label("Garage gleich nebenan" if _wahl.garage else "Stellplatz direkt vor der Tür", "satz")); _karte.add_child(B.luft(4))
	_karte.add_child(Stil.label("Hier startest du, wenn du online fährst. Was du bestellst, kommt hierher.", "satz_leise", null, true)); _karte.add_child(B.luft(12)); _zeile("Hier wohne ich", _nimm); _zeile("Such mir eins aus", blaettern.bind(1))
	_zeige("ort")
func _nimm() -> void:
	if _fertig or _wahl.is_empty() or not Zuhause.setze(int(_wahl.nr)): return
	_fertig = true; Stil.ton("ui_erfolg"); var w := _danach; ui.zurueck(); if w.is_valid(): w.call()
	else: Events.toast.emit("Du wohnst jetzt hier", "%s. %s" % [_wahl.name, "Die Garage steht gleich nebenan." if _wahl.garage else "Dein Stellplatz ist direkt vor der Tür."], "ok")
## Haeuser als Punkte, von nah als Haus-Zeichen. Alles andere (Strassennamen, Rand) malt die Karte
func _male() -> void:
	if _warte: Z.schreibe(_auf, "Karte wird gezeichnet …", _m(), Stil.satz(), 28, Stil.TEXT2, 1); return
	_rand_blende(); var f := Stil.satz(); var sicht := Rect2(Vector2(-20, -20), size + Vector2(40, 40)); var belegt: Array[Rect2] = []; var r := clampf(3.6 * _zoom, 2.6, 13.0)
	for o in _h: var p := _zu_bild(o.pos); if sicht.has_point(p): _auf.draw_circle(p, r + 1.6, Color(Stil.RUSS, .75), true, -1, _zoom > 1.0); _auf.draw_circle(p, r, HELL if o.garage else MATT, true, -1, _zoom > 1.0)
	for q: Array in _namen:
		if _zoom < q[3]: continue
		var p := _zu_bild(q[1]); if not sicht.has_point(p): continue
		var g := 20 if q[3] < .5 else 18; var b := Z.breite(q[0], f, g); if b > q[4] * _zoom * 1.25: continue
		var h := Vector2(absf(cos(q[2])) * b + 16, absf(sin(q[2])) * b + 16); var re := Rect2(p - h * .5, h); if belegt.any(func(x: Rect2) -> bool: return x.intersects(re)): continue
		belegt.append(re); _auf.draw_set_transform(p, q[2]); _text(q[0], Vector2(0, 6), f, g, Color(Stil.TEXT, .9)); _auf.draw_set_transform(Vector2.ZERO)
	for o: Dictionary in [_dran, _wahl]:
		if o.is_empty(): continue
		var p := _zu_bild(o.pos); var t := _zu_bild(o.tor); if o == _wahl and _zoom > 1.2: _auf.draw_line(p, t, Stil.RUSS, 7.0); _auf.draw_line(p, t, Stil.PAPIER, 3.0); _auf.draw_circle(t, 7, Stil.RUSS); _auf.draw_circle(t, 4.5, Stil.PAPIER)
		_nadel(o, p, 17.0, true); _text(o.name, p + Vector2(0, -28), f, 24, Stil.PAPIER, 1)
	if not _hilfsmaus: var m := _m(); for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: _auf.draw_line(m + d * 9, m + d * 23, Stil.RUSS, 7.0); _auf.draw_line(m + d * 10, m + d * 22, Stil.PAPIER, 4.0)
	var y := size.y - BAND - 30.0; for q: Array in [[HELL, "Haus mit Garage"], [MATT, "Haus mit Stellplatz"]]: var x := size.x - RAND - 210.0; _auf.draw_circle(Vector2(x, y), 9, Stil.RUSS); _auf.draw_circle(Vector2(x, y), 7, q[0]); _text(q[1], Vector2(x + 18, y + 7), f, 22, Stil.PAPIER, 0); y -= 34.0
	_massstab()
