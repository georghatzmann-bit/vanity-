extends RefCounted
## BAUSTEINE DER LOBBY (ui/lobby.gd) und der Tafel im Spiel (net/anzeige.gd).
##   L.Codefeld.new()   sechs grosse Zeichen auf Strichen: tippen springt weiter, Einfuegen geht (auch ein ganzer Satz mit Code), Klein/Gross egal. Gamepad: A, dann hoch/runter = Zeichen, rechts/A = weiter, links = zurueck
##       setze(code) · code() · loeschen() · stand 0 | 1 passt | -1 stimmt nicht · waehlt = Gamepad waehlt gerade · Signale neu(code), voll(code)
##   L.Schritte.new([...])   Zeilen untereinander, darunter ein Balken, der ruhig weiterlaeuft: setze(schritt, anteil)
##   L.Leitung.new(guete)    vier Balken statt Zahlen; guete 0 schlecht | 1 mittel | 2 gut | -1 unbekannt · L.male_leitung(...) fuer selbst gezeichnete Listen
##   L.start_code()   Code aus dem Startparameter --beitreten=K7QM3X oder zweitakt://K7QM3X, sonst ""
##   L.finde_code(text) -> "K7QM3X" | ""   Code aus einem Satz (Zwischenablage, Einladung, Link) · L.einladung(code) -> fertiger Satz fuer WhatsApp und Discord
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Code := preload("res://scripts/net/code.gd")
const N := 6
const LAUNCHER := "https://github.com/georghatzmann-bit/vanity-/releases/download/zweitakt/ZWEITAKT-Launcher.exe"

# ------------------------------------------------------------------ Codes und Einladung
static func rein(t: String) -> String:
	var o := ""; for c in t.to_upper(): if Code.ABC.contains(c): o += c
	return o
static func gueltig(c: String) -> bool: return c.length() == N and bool(Code.lies(c).ok)
static func zeige(c: String) -> String: var r := rein(c); return r.left(3) + "-" + r.right(3) if r.length() == N else c
## Nur, was wirklich nach Code aussieht: mit Strich oder mit einer Ziffer darin, und es steht nichts anderes da, oder davor steht "Code", oder es ist ein zweitakt-Link. "Schule" ist kein Code
static func finde_code(t: String) -> String:
	if t.length() > 2000: return ""
	var g := t.strip_edges(); if g.length() <= 9 and gueltig(rein(g)) and rein(g).length() == g.replace("-", "").replace(" ", "").length() and _echt(g): return rein(g)
	var r := RegEx.create_from_string("(?i)(?:code[^A-Z0-9]{0,12}|zweitakt:/*(?:beitreten/)?|beitreten=)([2-9A-HJ-NP-Z]{3}([- ]?)[2-9A-HJ-NP-Z]{3})(?![A-Za-z0-9])")
	for m: RegExMatch in r.search_all(t): var c := rein(m.get_string(1)); if gueltig(c) and _echt(m.get_string(1), m.get_string(0).to_lower().begins_with("zweitakt")): return c
	return ""
static func _echt(t: String, link := false) -> bool:
	if link or "-" in t: return true
	for c in t: if c.is_valid_int(): return true
	return false
## Spiel ueber einen Link oder mit --beitreten=K7QM3X gestartet (Launcher)
static func start_code() -> String:
	for a: String in OS.get_cmdline_args() + OS.get_cmdline_user_args(): if a.begins_with("--beitreten=") or a.to_lower().begins_with("zweitakt:"): return finde_code("zweitakt:" + a.get_slice("=", 1) if a.begins_with("--") else a.trim_suffix("/"))
	return ""
static func einladung(c: String) -> String: return "Fahr mit mir Moped in ZWEITAKT: HEIMSHEIM!\nCode: %s (im Spiel auf „Online“ klicken)\nSpiel noch nicht da? Hier laden: %s" % [zeige(c), LAUNCHER]

class Codefeld extends LineEdit:
	signal neu(code: String)
	signal voll(code: String)
	var stand := 0: set = _stand_
	var waehlt := false; var _w := 0; var _r := 0.0; var _blink := 0.0; var _alt := ""; var _pos := 0
	const B1 := 78.0; const H1 := 96.0; const LUFT := 7.0; const MITTE := 46.0; const G := 86
	func _init() -> void:
		custom_minimum_size = Vector2(B1 * 6 + LUFT * 4 + MITTE, H1 + 10); size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; context_menu_enabled = false; selecting_enabled = false; caret_blink = false; keep_editing_on_text_submit = true; drag_and_drop_selection_enabled = false; accessibility_name = "Code"; mouse_default_cursor_shape = Control.CURSOR_IBEAM; virtual_keyboard_enabled = true
		for s: String in ["normal", "focus", "read_only"]: add_theme_stylebox_override(s, StyleBoxEmpty.new())
		for c: String in ["font_color", "font_selected_color", "caret_color", "selection_color", "font_placeholder_color"]: add_theme_color_override(c, Color(0, 0, 0, 0))
		text_changed.connect(_getippt); focus_entered.connect(_rein); focus_exited.connect(func() -> void: waehlt = false; queue_redraw())
	func code() -> String: return text
	func _stand_(s: int) -> void:
		stand = s; queue_redraw(); if s < 0: _r = 1.0
	func loeschen() -> void: text = ""; _alt = ""; stand = 0; _pos = 0; neu.emit(""); queue_redraw()
	func setze(c: String) -> void: text = _teile_rein(c).left(6); _alt = text; caret_column = text.length(); _pruefe(true)
	static func _teile_rein(t: String) -> String:
		var o := ""; for c in t.to_upper(): if Code.ABC.contains(c): o += c
		return o
	func _rein() -> void:
		_blink = 0.0; queue_redraw(); if not Z.gamepad: edit.call_deferred()
	func _getippt(t: String) -> void:
		var c := caret_column; var sauber := _teile_rein(t); var dazu := t.length() - _alt.length(); var falsch := false
		if dazu > 1:                                                                               # eingefuegt: vielleicht steckt der Code in einem ganzen Satz
			var g: String = (load("res://scripts/ui/lobby_teile.gd") as GDScript).finde_code(t); if g == "" and _alt == "" and sauber.length() > 6: sauber = ""; falsch = true
			if g != "": sauber = g
			elif sauber.length() != t.replace("-", "").replace(" ", "").strip_edges().length(): sauber = _alt; falsch = true          # da war kein Code drin
			c = sauber.length()
		elif dazu == 1:
			falsch = _teile_rein(t.substr(c - 1, 1)) == ""; c = _teile_rein(t.left(c)).length(); if sauber.length() > 6: sauber = sauber.left(c) + sauber.substr(c + 1)          # voll: das naechste Zeichen wird ersetzt
		else: c = _teile_rein(t.left(c)).length()
		text = sauber.left(6); caret_column = mini(c, 6); var war := _alt; _alt = text; if falsch: _r = 1.0; set_process(true)
		else: Stil.ton("ui_klick")
		if text != war: _pruefe(text.length() == 6)
		queue_redraw()
	func _pruefe(melden: bool) -> void:
		var ok := text.length() == 6 and bool(Code.lies(text).ok); stand = 0 if text.length() < 6 else (1 if ok else -1); neu.emit(text); if melden and ok: voll.emit(text)
	func _ort(i: int) -> Rect2: return Rect2(i * (B1 + LUFT) + (MITTE - LUFT if i > 2 else 0.0), 4, B1, H1)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				grab_focus(); edit(); var k := 5; for i in range(5, -1, -1): if e.position.x < _ort(i).end.x + 5.0: k = i
				caret_column = mini(k, text.length())
			accept_event(); queue_redraw()
		elif e is InputEventKey: _blink = 0.0; queue_redraw.call_deferred()
		elif (e is InputEventJoypadButton or e is InputEventJoypadMotion) and Z.gamepad:
			if not waehlt:
				if e.is_action_pressed("ui_accept"): waehlt = true; _pos = text.length() if text.length() < 6 else 0; _lade(); accept_event(); queue_redraw()
				return
			if e.is_action_pressed("ui_up"): _dreh(1)
			elif e.is_action_pressed("ui_down"): _dreh(-1)
			elif e.is_action_pressed("ui_right") or e.is_action_pressed("ui_accept"): _weiter()
			elif e.is_action_pressed("ui_left"): _pos = maxi(0, _pos - 1); _lade()
			accept_event(); queue_redraw()
	func _lade() -> void: _w = maxi(0, Code.ABC.find(text[_pos])) if _pos < text.length() else 0
	func _dreh(d: int) -> void: _w = posmod(_w + d, Code.ABC.length()); Stil.ton("ui_klick")
	func _weiter() -> void:
		var c: String = Code.ABC[_w]; text = text.left(_pos) + c + text.substr(_pos + 1); _alt = text; _pos += 1; Stil.ton("ui_klick"); if _pos >= 6: waehlt = false; _pos = 5
		else: _lade()
		_pruefe(not waehlt)
	func _process(dt: float) -> void:
		_blink += dt; var war := _r; _r = maxf(0.0, _r - dt * 3.2); if war > 0.0 or has_focus() and (int((_blink - dt) * 2.0) != int(_blink * 2.0)): queue_redraw()
	func _draw() -> void:
		var f := Stil.titel(); var hier := has_focus(); var akt := _pos if waehlt else mini(caret_column, 5); var x := 0.0 if Stil.ruhig else sin(_r * 22.0) * _r * 9.0; var fa := Stil.schlecht() if stand < 0 else Stil.TEXT
		for i in 6:
			var r := _ort(i); r.position.x += x; var m := r.get_center().x; var y := r.end.y - 18.0; var c := text[i] if i < text.length() else ""; var an := hier and i == akt and (stand != 1 or waehlt)
			if waehlt and i == _pos: Z.balken(self, Rect2(r.position.x - 2, r.position.y, B1 + 18.0, H1 - 4.0), Stil.PAPIER); Z.schreibe(self, Code.ABC[_w], Vector2(m, y), f, G - 14, Stil.RUSS, 1); Sym.male(self, "pfeil_o", Vector2(m + 6, r.position.y + 9), 16, Stil.RUSS); Sym.male(self, "pfeil_u", Vector2(m, r.end.y - 12), 16, Stil.RUSS); continue
			if c != "": Z.schreibe(self, c, Vector2(m + 6, y), f, Z.passend(c, f, G, B1 + 6.0, 40), fa, 1)
			var hell := an and (c != "" or fmod(_blink, 1.0) < .55); Z.schraege(self, Rect2(r.position.x + 4, r.end.y - 7, B1 - 8, 6), Stil.PAPIER if hell else (fa if stand < 0 else (Stil.TEXT3 if is_hovered_() or hier else Stil.FLAECHE3)))
		Z.schraege(self, Rect2(_ort(2).end.x + MITTE * .5 - 13 + x, H1 * .5 + 4, 22, 9), Stil.TEXT if text.length() > 3 else Stil.TEXT3)
	func is_hovered_() -> bool: return get_global_rect().has_point(get_global_mouse_position())

## Was gerade passiert, eine Zeile je Schritt. Darunter ein Balken, der ruhig weiterlaeuft
class Schritte extends Control:
	var namen: Array; var i := 0; var ziel := 0.0; var _x := 0.0; var schlecht := false
	func _init(n: Array) -> void: namen = n; custom_minimum_size = Vector2(480, n.size() * 52 + 40); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func setze(schritt: int, anteil: float) -> void: i = schritt; ziel = clampf(anteil, 0.0, 1.0)
	func _process(dt: float) -> void: _x = lerpf(_x, ziel, 1.0 - exp(-minf(dt, .05) * 5.0)); queue_redraw()
	func _draw() -> void:
		for k in namen.size(): var jetzt := k == i; Z.schreibe(self, namen[k], Vector2(0, k * 52 + 38), Stil.titel() if jetzt else Stil.liste(), 34, Stil.TEXT if jetzt else (Stil.TEXT2 if k < i else Stil.TEXT3))
		var y := namen.size() * 52.0 + 14.0; Z.schraege(self, Rect2(0, y, size.x - 4, 12), Stil.FLAECHE3); Z.schraege(self, Rect2(0, y, maxf(6.0, (size.x - 4) * _x), 12), Stil.PAPIER)

## Leitung als Balken: 2 gut (4 Balken), 1 mittel (2), 0 schlecht (1)
static func male_leitung(ci: CanvasItem, p: Vector2, guete: int, al := 1.0, g := 1.0) -> void:
	var voll: int = [1, 2, 4][guete] if guete >= 0 else 0; var f: Color = [Stil.schlecht(), Stil.TEXT, Stil.TEXT][maxi(0, guete)]
	for k in 4: var h := (6.0 + k * 5.0) * g; ci.draw_rect(Rect2(p.x + k * 8.0 * g, p.y + 21.0 * g - h, 5.0 * g, h), Color(f if k < voll else Stil.FLAECHE3, al))
class Leitung extends Control:
	var guete := -1: set = _g
	func _init(g := -1) -> void: guete = g; custom_minimum_size = Vector2(32, 22); mouse_filter = Control.MOUSE_FILTER_IGNORE; size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _g(g: int) -> void: guete = g; accessibility_name = "Leitung " + WORT[g + 1]; queue_redraw()
	func _draw() -> void: (load("res://scripts/ui/lobby_teile.gd") as GDScript).male_leitung(self, Vector2.ZERO, guete)
const WORT := ["unbekannt", "schlecht", "mittel", "gut"]
## Aus Laufzeit (ms) und Verlust (0..1) wird gut, mittel oder schlecht
static func guete(ms: float, verlust := 0.0) -> int: return 0 if ms > 190.0 or verlust > .08 else (1 if ms > 95.0 or verlust > .025 else 2)
