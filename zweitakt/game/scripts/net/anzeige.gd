extends CanvasLayer
## EINBLENDUNGEN im Netz: Chat (Eingabetaste, darin 1 bis 8 = schneller Spruch), Tafel mit Spielern, Code und Regeln (Tab), Regeln beim Beitreten, Ergebnis.
## Bewusst nur zwei Tasten: B gehoert dem Radio, F1 bis F7 der Kamera. Rennen und Spiele startet der Gastgeber in der Pause.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Symbole := preload("res://scripts/ui/symbole.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
var net: Node; var _b: Bild; var _feld: LineEdit; var zeilen := []; var tafel := false; var _an := 0.0; var erg := {}; var erg_t := 99.0; var hilfe_t := 0.0; var karte_t := 99.0; var links := 40.0          ## linker Rand des Chats; weicht der Tastenhilfe des HUD aus
const KARTE := 11.0                          ## so lange stehen die Regeln nach dem Beitritt da
class Bild extends Control:
	var a: CanvasLayer
	func _draw() -> void:
		var f: Font = Stil.kopf(); var h := size.y; var w := size.x; var y: float = h - (352.0 if a.links < 100.0 else 176.0)
		for i in range(a.zeilen.size() - 1, -1, -1):                                               # Chat waechst nach oben, links ueber der Minikarte
			var z: Dictionary = a.zeilen[i]; var al: float = 1.0 if a._feld.visible else 1.0 - smoothstep(7.0, 8.0, z.alter); if al <= .01 or y < h - 580.0: continue
			var nb := Z.breite(z.name, f, 21); var tb := Z.breite(z.text, f, 21); draw_style_box(Stil.box(Color(Stil.FLAECHE, .74 * al), 8), Rect2(a.links, y - 24, minf(nb + tb + 34, 560), 32)); draw_string(f, Vector2(a.links + 12, y), z.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(z.farbe, al)); draw_string(f, Vector2(a.links + 20 + nb, y), z.text, HORIZONTAL_ALIGNMENT_LEFT, 480 - nb, 21, Color(Stil.TEXT, al)); y -= 37.0
		if a._an > .01: _tafel(f, w, h, a._an)
		if a.karte_t < KARTE: _regeln(f, w, h, smoothstep(0.0, .3, a.karte_t) * (1.0 - smoothstep(KARTE - .6, KARTE, a.karte_t)) * (1.0 - a._an))
		if a._feld.visible: _sprueche(f, h)
		if a.erg_t < 8.0: _ergebnis(f, w, h, smoothstep(0.0, .2, a.erg_t) * (1.0 - smoothstep(7.5, 8.0, a.erg_t)))
	## Nach dem Beitritt: Welche Regeln gelten hier? Oben in der Mitte, damit die Strasse frei bleibt
	func _regeln(f: Font, w: float, h: float, al: float) -> void:
		if al <= .01: return
		var l: Array = Regeln.liste(Game.runden_regeln); var br := 860.0; var ho := 246.0; var p := Vector2(w * .5 - br * .5, h * .085 - (1.0 - al) * 12.0 * float(not Stil.ruhig)); draw_style_box(Stil.box(Color(Stil.FLAECHE, .92 * al), 16, Color(1, 1, 1, .08 * al)), Rect2(p, Vector2(br, ho)))
		draw_string(f, p + Vector2(28, 46), a.net.runde.name if a.net.runde.name != "" else "Deine Runde", HORIZONTAL_ALIGNMENT_LEFT, 520, 32, Color(Stil.TEXT, al)); draw_string(f, p + Vector2(28, 45), "Regeln: " + Regeln.kurz(Game.runden_regeln), HORIZONTAL_ALIGNMENT_RIGHT, br - 56, 22, Color(Stil.AKZENT, al))
		for i in l.size(): var q := p + Vector2(28 + (i % 3) * 274, 84 + (i / 3) * 46); draw_string(f, q, l[i][0], HORIZONTAL_ALIGNMENT_LEFT, 250, 16, Color(Stil.TEXT3, al)); draw_string(f, q + Vector2(0, 21), l[i][1], HORIZONTAL_ALIGNMENT_LEFT, 250, 21, Color(Stil.TEXT, al))
		draw_string(f, p + Vector2(28, ho - 14), "Die Regeln macht der Gastgeber. Du findest sie in der Pause.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(Stil.TEXT2, al))
	func _sprueche(f: Font, h: float) -> void:
		var x: float = a.links; var y: float = h + a._feld.offset_bottom + 10.0
		for i in a.net.SCHNELL.size():
			var t: String = a.net.SCHNELL[i]; var b := Z.breite(t, f, 18) + 52.0; if x + b > a.links + 600.0: x = a.links; y += 34.0
			draw_style_box(Stil.box(Color(Stil.FLAECHE, .86), 7), Rect2(x, y, b, 29)); draw_string(f, Vector2(x + 10, y + 21), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Stil.AKZENT); draw_string(f, Vector2(x + 30, y + 21), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Stil.TEXT); x += b + 6.0
	func _tafel(f: Font, w: float, h: float, al: float) -> void:
		var n: Node = a.net; var ids: Array = n.players.keys(); ids.sort(); var cs: Array = n.codes(); var br := 720.0; var ho := 206.0 + ids.size() * 46.0 + maxi(1, cs.size()) * 40.0; var p := Vector2(w * .5 - br * .5, h * .5 - ho * .5 + (1.0 - al) * 14.0 * float(not Stil.ruhig)); draw_style_box(Stil.box(Color(Stil.FLAECHE, .95 * al), 16, Color(1, 1, 1, .08 * al)), Rect2(p, Vector2(br, ho)))
		draw_string(f, p + Vector2(28, 48), n.runde.name if n.runde.name != "" else "Auf der Strecke", HORIZONTAL_ALIGNMENT_LEFT, 430, 32, Color(Stil.TEXT, al)); var mo := str(n.Modus.NAMEN[n.modus.art]); draw_string(f, p + Vector2(28, 48), mo + "   %d von %d" % [ids.size(), n.runde.max], HORIZONTAL_ALIGNMENT_RIGHT, br - 56, 22, Color(Stil.TEXT2, al)); var y := p.y + 72.0
		for i: int in ids:
			var s: Dictionary = n.players[i]; draw_style_box(Stil.box(Color(Stil.FLAECHE2, al * (1.0 if s.ich else .55)), 8), Rect2(p.x + 20, y, br - 40, 40)); draw_circle(Vector2(p.x + 42, y + 20), 7.0, Color(s.farbe, al), true, -1, true); draw_string(f, Vector2(p.x + 62, y + 27), s.name, HORIZONTAL_ALIGNMENT_LEFT, 300, 23, Color(Stil.TEXT, al))
			var bk: Dictionary = Game.catalog.get("bikes", {}).get(s.cfg.get("bike", "s51"), {}); draw_string(f, Vector2(p.x + 350, y + 27), str(bk.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, 210, 19, Color(Stil.TEXT2, al)); var ms := int(s.ping); var tx := "Gastgeber" if s.gastgeber else "%d ms" % ms; draw_string(f, Vector2(p.x + 20, y + 27), tx, HORIZONTAL_ALIGNMENT_RIGHT, br - 58, 19, Color(Stil.TEXT2 if s.gastgeber or ms < 90 else (Stil.WARNUNG if ms < 180 else Stil.SCHLECHT), al)); y += 46.0
		y += 22.0
		for c: Dictionary in cs: draw_string(f, Vector2(p.x + 28, y + 14), str(c.name), HORIZONTAL_ALIGNMENT_LEFT, 170, 20, Color(Stil.TEXT2, al)); draw_string(f, Vector2(p.x + 200, y + 16), str(c.code), HORIZONTAL_ALIGNMENT_LEFT, -1, 29, Color(Stil.AKZENT, al)); draw_string(f, Vector2(p.x + 28, y + 14), str(c.text), HORIZONTAL_ALIGNMENT_RIGHT, br - 56, 18, Color(Stil.TEXT3, al)); y += 40.0
		draw_string(f, Vector2(p.x + 28, y + 10), "Regeln", HORIZONTAL_ALIGNMENT_LEFT, 170, 20, Color(Stil.TEXT2, al)); draw_string(f, Vector2(p.x + 200, y + 10), Regeln.kurz(Game.runden_regeln) + ("" if n.gastgeber else " (vom Gastgeber)"), HORIZONTAL_ALIGNMENT_LEFT, br - 228, 20, Color(Stil.TEXT, al))
		var x := p.x + 28.0; y = p.y + ho - 46.0
		for k: Array in [["Enter", "Schreiben und zurufen"], ["Esc", "Regeln ändern, Rennen starten" if n.gastgeber else "Regeln ansehen"]]: x += Z.tastenkappe(self, k[0], Vector2(x, y), 26.0) + 9.0; draw_string(f, Vector2(x, y + 20), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(Stil.TEXT2, al)); x += Z.breite(k[1], f, 19) + 26.0
	func _ergebnis(f: Font, w: float, h: float, al: float) -> void:
		var st: Array = a.erg.stand; var br := 560.0; var ho := 98.0 + st.size() * 44.0; var p := Vector2(w * .5 - br * .5, h * .20); draw_style_box(Stil.box(Color(Stil.FLAECHE, .94 * al), 16, Color(1, 1, 1, .08 * al)), Rect2(p, Vector2(br, ho))); draw_string(f, p + Vector2(28, 48), a.erg.titel, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(Stil.TEXT, al)); if a.erg.geld > 0: draw_string(f, p + Vector2(28, 48), "+" + Stil.geld(a.erg.geld), HORIZONTAL_ALIGNMENT_RIGHT, br - 56, 30, Color(Stil.GUT, al))
		for i in st.size():
			var y := p.y + 72.0 + i * 44.0; var ich: bool = st[i][0]; if ich: draw_style_box(Stil.box(Color(Stil.FLAECHE2, al), 8), Rect2(p.x + 16, y - 2, br - 32, 40))
			var y2 := p.y + 72.0 + i * 44.0; draw_string(f, Vector2(p.x + 30, y2 + 26), "%d." % (i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color([Color("#ffca4a"), Color("#cfd6e2"), Color("#d08a52")][i] if i < 3 else Stil.TEXT2, al)); draw_string(f, Vector2(p.x + 72, y2 + 26), st[i][1], HORIZONTAL_ALIGNMENT_LEFT, 300, 24, Color(Stil.TEXT, al)); draw_string(f, Vector2(p.x + 30, y2 + 26), st[i][2], HORIZONTAL_ALIGNMENT_RIGHT, br - 60, 24, Color(Stil.TEXT, al))
func _ready() -> void:
	layer = 18; process_mode = Node.PROCESS_MODE_ALWAYS; _b = Bild.new(); _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b)
	_feld = LineEdit.new(); _feld.placeholder_text = "Schreib etwas …"; _feld.max_length = 120; _feld.visible = false; _feld.add_theme_font_override("font", Stil.kopf()); _feld.add_theme_font_size_override("font_size", 22); for s: String in ["normal", "focus"]: var bx := Stil.box(Color(Stil.FLAECHE, .95), 8, Stil.AKZENT, 1); bx.content_margin_left = 14; bx.content_margin_right = 14; bx.content_margin_top = 6; bx.content_margin_bottom = 6; _feld.add_theme_stylebox_override(s, bx)
	_feld.anchor_top = 1.0; _feld.anchor_bottom = 1.0; _feld.offset_left = 40; _feld.offset_right = 600; _feld.offset_top = -340; _feld.offset_bottom = -300; add_child(_feld); _feld.text_submitted.connect(func(t: String) -> void: net.chat(t); _schreiben(false))
	net.chat_neu.connect(func(nr: int, t: String) -> void: zeilen.append({name = net.name_von(nr), text = t, farbe = net.players[nr].farbe if net.players.has(nr) else Color.WHITE, alter = 0.0}); if zeilen.size() > 8: zeilen.pop_front())
	net.player_joined.connect(func(nr: int) -> void: if nr == net.ich: zeilen.clear(); hilfe_t = 1.0; if not net.gastgeber: karte_t = -1.2)
func _schreiben(an: bool) -> void:
	_feld.visible = an; _feld.clear(); if an: _feld.grab_focus()
	else: _feld.release_focus()
	if is_instance_valid(Game.player) and Game.player.has_method("set_input_enabled"): Game.player.set_input_enabled(not an)
func _ui() -> Node: return get_tree().get_first_node_in_group("ui")
func _input(e: InputEvent) -> void:
	if not net.online or Game.in_menu or not e is InputEventKey or not e.pressed or e.echo: return
	if _feld.visible and e.physical_keycode == KEY_ESCAPE: _schreiben(false); get_viewport().set_input_as_handled()
	if _feld.visible and _feld.text == "" and e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_8: net.schnell(e.physical_keycode - KEY_1); _schreiben(false); get_viewport().set_input_as_handled(); return
	if _feld.visible or e.physical_keycode == KEY_ESCAPE: return
	var u := _ui(); if u and u.has_method("offen") and u.offen(): return
	var k: int = e.physical_keycode
	if k == KEY_ENTER or k == KEY_KP_ENTER: _schreiben(true)
	elif k == KEY_TAB: tafel = not tafel; karte_t = 99.0
	else: return
	get_viewport().set_input_as_handled()
func ergebnis(art: String, st: Array, geld: int) -> void:
	var l := []; for q: Array in st: l.append([q[0] == net.ich, net.name_von(q[0]), {rennen = ("%d:%05.2f" % [int(q[1] / 60.0), fmod(q[1], 60.0)]).replace(".", ",") if q[2] else "nicht im Ziel", wheelie = "%d m" % int(q[1]), fangen = "%d s Fänger" % int(q[1])}[art]])
	erg = {titel = net.Modus.NAMEN[art], stand = l, geld = geld}; erg_t = 0.0
func _process(dt: float) -> void:
	visible = net.online and not Game.in_menu; if not visible: tafel = false; if _feld.visible: _schreiben(false)
	if not visible: return
	if hilfe_t > 0.0: hilfe_t -= dt; if hilfe_t <= 0.0: zeilen.append({name = "Tipp", text = "Tab: Spieler, Code, Regeln. Enter: schreiben.", farbe = Stil.AKZENT, alter = 0.0})
	for z: Dictionary in zeilen: z.alter += dt
	var hud := get_tree().get_first_node_in_group("hud"); links = 446.0 if hud and hud.get("_hilfe") != null else 40.0; _feld.offset_left = links; _feld.offset_right = links + 560.0; _feld.offset_top = -340.0 if links < 100.0 else -164.0; _feld.offset_bottom = _feld.offset_top + 40.0
	var war := _an > .01 or erg_t < 8.1 or karte_t < KARTE + .1; _an = move_toward(_an, 1.0 if tafel else 0.0, dt * 7.0); erg_t += dt; karte_t += dt; if war or tafel or zeilen.any(func(z: Dictionary) -> bool: return z.alter < 8.2) or _feld.visible: _b.queue_redraw()
