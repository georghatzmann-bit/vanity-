extends CanvasLayer
## EINBLENDUNGEN im Netz: Chat (Eingabetaste, darin 1 bis 8 = schneller Spruch), Tafel mit Spielern, Code und Regeln (Tab), Regeln beim Beitreten, Ergebnis,
## "Max ist da" / "Max ist weg", Freundeskarte ("Mit Max befreundet sein?" J = Ja, sonst in der Pause) und ein Hinweis, wenn die eigene Leitung gerade schwach ist.
## Leitung immer als vier Balken (gut, mittel, schlecht), nie als Zahl: guete(nr). Bewusst nur zwei feste Tasten (Enter, Tab): B gehoert dem Radio, F1 bis F7 der Kamera. Rennen und Spiele startet der Gastgeber in der Pause.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Symbole := preload("res://scripts/ui/symbole.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const L := preload("res://scripts/ui/lobby_teile.gd")
var net: Node; var _b: Bild; var _bt: Bild; var _lt := CanvasLayer.new();          ## _bt = Tafel (Tab), eigene Ebene ueber der Fahranzeige
var _feld: LineEdit; var zeilen := []; var tafel := false; var _an := 0.0; var erg := {}; var erg_t := 99.0; var hilfe_t := 0.0; var karte_t := 99.0; var unten := 800.0; var oben := 64.0; var chat_oben := 0.0          ## unten = Unterkante des Chats (ueber Karte, Auftrag und Tipp), oben = freie Stelle unter einer Meldung, chat_oben = nicht hoeher als hier
var _seit := 0.0; var _namen := {}; var _g := {}; var _schwach := 0.0; var schwach_an := 0.0; var _fk := {}; var _fk_an := 0.0          ## _g = gemerkte Guete je Spieler, _fk = Freundeskarte, die gerade zu sehen ist
const SCHWACH_AB := 4.0                      ## so lange muss die Leitung schlecht sein, bevor etwas da steht (und so lange gut, bis es verschwindet)
const KARTE := 11.0                          ## so lange stehen die Regeln nach dem Beitritt da
class Bild extends Control:
	var a: CanvasLayer
	func _draw() -> void:
		if self == a._bt: if a._an > .01: _tafel(size.y, a._an)
		if self == a._bt: return
		var h := size.y; var w := size.x; var x := 32.0; var y: float = a.unten - 12.0; if a._feld.visible: _sprueche(x); y = a._feld.position.y - 18.0
		var oben: float = maxf(h * .3, a.chat_oben)
		for i in range(a.zeilen.size() - 1, -1, -1):                                               # Chat waechst nach oben, links ueber der Karte, direkt auf dem Bild
			var z: Dictionary = a.zeilen[i]; var al: float = 1.0 if a._feld.visible else 1.0 - smoothstep(7.0, 8.0, z.alter); if al <= .01 or y < oben: continue
			var nb := Z.auf_bild(self, z.name, Vector2(x, y), Stil.liste(), 28, Color((z.farbe as Color).lerp(Stil.PAPIER, .35), al)); Z.auf_bild(self, z.text, Vector2(x + nb + 14.0, y), Stil.satz(), 30, Color(Stil.PAPIER, al), 0, 760.0 - nb); y -= 40.0
		if a._fk_an > .01: _freund(a._fk_an * (1.0 - a._an))
		if a.schwach_an > .01: _leitung(w, a.schwach_an * (1.0 - a._an))
	## Beim Schreiben: Zahl druecken statt tippen. Zwei Reihen unter dem Feld
	func _sprueche(x0: float) -> void:
		var x := x0; var y: float = a._feld.position.y + a._feld.size.y + 14.0
		for i in a.net.SCHNELL.size():
			var t: String = a.net.SCHNELL[i]; if i == 4: x = x0; y += 44.0
			x += Z.taste(self, str(i + 1), Vector2(x, y), 34.0) + 10.0; x += Z.auf_bild(self, t, Vector2(x, y + 26.0), Stil.satz(), 28, Stil.PAPIER) + 26.0
	## Tab: feste Spalte links wie im Menue. Wer ist da, womit, wie gut ist die Leitung; darunter der Code
	func _tafel(h: float, al: float) -> void:
		var n: Node = a.net; var ids: Array = n.players.keys(); ids.sort(); var br := 800.0; var weg := 0.0 if Stil.ruhig else (1.0 - Stil.sanft(al)) * (br + 20.0); var s := h * Stil.SCHRAEGE; draw_set_transform(Vector2(-weg, 0)); Z.balken(self, Rect2(-2, 0, br + 2, h), Color(Stil.RUSS, al if Stil.ruhig else 1.0))
		var kante := func(y: float) -> float: return br - s * (y / h) - 44.0          # rechter Rand fuer Text auf dieser Hoehe
		var ti := str(n.runde.name) if n.runde.name != "" else "Online"; Z.schreibe(self, ti, Vector2(64, 104), Stil.titel(), Z.passend(ti, Stil.titel(), 60, 600.0, 32), Stil.PAPIER, 0, 620.0); Z.schreibe(self, "%s, %d von %d" % [n.Modus.NAMEN[n.modus.art], ids.size(), n.runde.max], Vector2(64, 146), Stil.satz(), 30, Stil.TEXT2)
		var unten := h - 64.0; var y0 := 176.0; var hz := clampf((unten - 270.0 - y0) / maxf(1.0, ids.size()), 34.0, 60.0); var g := int(minf(38.0, hz * .66)); var y := y0; var fr: Node = a.freunde()
		for i: int in ids:
			var q: Dictionary = n.players[i]; var yy := y + hz * .68; var re: float = kante.call(y + hz); var fehlt: bool = q.get("fehlt", false); draw_circle(Vector2(74, yy - g * .32), 8.0, q.farbe, true, -1, true)
			var nb := Z.schreibe(self, "Du" if q.ich else str(q.name), Vector2(100, yy), Stil.liste(), g, Stil.PAPIER, 0, 260.0); if fr and str(fr.lage(i)) == "freund": Symbole.male(self, "herz", Vector2(100 + nb + 26, yy - g * .33), g * .6, Stil.PAPIER); nb += 40.0
			var bk: Dictionary = Game.catalog.get("bikes", {}).get(q.cfg.get("bike", "s51"), {}); var u := "gleich wieder da" if fehlt else str(bk.get("name", "")); if q.gastgeber: u += ", Gastgeber"
			var platz := re - 48.0 - 100.0 - nb - 24.0; Z.schreibe(self, u, Vector2(re - 48.0, yy - 1.0), Stil.satz(), 27, Stil.TEXT2, 2, platz); if not (q.ich and n.gastgeber): L.male_leitung(self, Vector2(re - 32.0, yy - 21.0), a.guete(i), al)
			y += hz
		y = maxf(y + 34.0, unten - 232.0); Z.schreibe(self, "Code für Freunde", Vector2(64, y), Stil.satz(), 27, Stil.TEXT2); var c := str(n.my_code()); if c.length() == 6: c = c.left(3) + "-" + c.right(3)
		Z.schreibe(self, c, Vector2(62, y + 68), Stil.titel(), 74, Stil.PAPIER); Z.schreibe(self, "Kopieren geht in der Pause.   Regeln: " + Regeln.kurz(Game.runden_regeln), Vector2(64, y + 112), Stil.satz(), 27, Stil.TEXT2, 0, float(kante.call(y + 112)) - 64.0)
		var x := 64.0; for k: Array in [["Enter", "Schreiben"], ["Tab", "Zu"]]: x += Z.taste(self, k[0], Vector2(x, unten - 36), 38.0) + 12.0; x += Z.schreibe(self, k[1], Vector2(x, unten - 7), Stil.satz(), 30, Stil.PAPIER) + 34.0
		draw_set_transform(Vector2.ZERO)
	## "Mit Max befreundet sein?" Heller Balken vom linken Rand, unter einer Meldung. Geht von allein wieder weg, der Strich unten zeigt wann
	func _freund(al: float) -> void:
		if al <= .01: return
		var k: Dictionary = a._fk; var t := ("%s will mit dir befreundet sein" if k.fragt else "Mit %s befreundet sein?") % k.name; var u := "Dann findet ihr euch ohne Code."; var pad: bool = Z.gamepad; var g := Z.passend(t, Stil.titel(), 46, 620.0, 28); var br := maxf(Z.breite(t, Stil.titel(), g), 470.0) + 64.0 + 80.0; var ho := 168.0; var weg := 0.0 if Stil.ruhig else (1.0 - Stil.sanft(al)) * br; var y: float = a.oben
		draw_set_transform(Vector2(-weg, y)); Z.balken(self, Rect2(-2, 0, br + 2, ho), Color(Stil.PAPIER, al if Stil.ruhig else 1.0)); Z.schreibe(self, t, Vector2(64, 62), Stil.titel(), g, Stil.RUSS); Z.schreibe(self, u, Vector2(64, 100), Stil.satz(), 28, Stil.RUSS)
		if pad: Z.schreibe(self, "Pause, dann „Online“", Vector2(64, 142), Stil.liste(), 30, Stil.RUSS)
		else: var b := Z.taste(self, "J", Vector2(64, 113), 38.0, true); Z.schreibe(self, "Ja", Vector2(64 + b + 12, 143), Stil.liste(), 32, Stil.RUSS)
		draw_rect(Rect2(0, ho - 5, (br - ho * Stil.SCHRAEGE) * clampf(float(k.t) / maxf(1.0, float(k.voll)), 0.0, 1.0), 5), Stil.RUSS); draw_set_transform(Vector2.ZERO)
	## Eigene Leitung schwach: ein ruhiger Satz ganz oben, keine Zahlen
	func _leitung(w: float, al: float) -> void:
		if al <= .01: return
		var t := "Verbindung kurz weg. Fahr einfach weiter." if a.sucht() else "Deine Leitung ist gerade schwach."; var b := Z.breite(t, Stil.satz(), 28); Z.hof(self, Rect2(w * .5 - b * .5 - 46.0, 18, b + 46.0, 32), .24 * al); L.male_leitung(self, Vector2(w * .5 - b * .5 - 46.0, 20), 0, al); Z.auf_bild(self, t, Vector2(w * .5, 44), Stil.satz(), 28, Color(Stil.PAPIER, al), 1)
func _ready() -> void:
	layer = 18; process_mode = Node.PROCESS_MODE_ALWAYS; _b = Bild.new(); _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b)
	_lt.layer = 21; add_child(_lt); _bt = Bild.new(); _bt.a = self; _bt.set_anchors_preset(Control.PRESET_FULL_RECT); _bt.mouse_filter = Control.MOUSE_FILTER_IGNORE; _lt.add_child(_bt)
	_feld = LineEdit.new(); _feld.placeholder_text = "Schreib etwas"; _feld.max_length = 120; _feld.visible = false; _feld.add_theme_font_override("font", Stil.satz()); _feld.add_theme_font_size_override("font_size", 30); for s: String in ["normal", "focus"]: var bx := Stil.box(Stil.PAPIER); bx.content_margin_left = 32; bx.content_margin_right = 20; bx.content_margin_top = 6; bx.content_margin_bottom = 6; _feld.add_theme_stylebox_override(s, bx)
	for q: Array in [["font_color", Stil.RUSS], ["caret_color", Stil.RUSS], ["font_placeholder_color", Color(Stil.RUSS, .55)], ["selection_color", Color(Stil.RUSS, .25)], ["font_selected_color", Stil.RUSS]]: _feld.add_theme_color_override(q[0], q[1])
	add_child(load("res://scripts/net/stimme_zeichen.gd").new(net))
	add_child(_feld); _feld.size = Vector2(620, 54); _feld.text_submitted.connect(func(t: String) -> void: net.chat(t); _schreiben(false))
	net.chat_neu.connect(func(nr: int, t: String) -> void: zeilen.append({name = net.name_von(nr), text = t, farbe = net.players[nr].farbe if net.players.has(nr) else Color.WHITE, alter = 0.0}); if zeilen.size() > 8: zeilen.pop_front())
	net.player_joined.connect(func(nr: int) -> void:
		if nr == net.ich:
			zeilen.clear(); hilfe_t = 1.0; _seit = 0.0; _g = {}; _schwach = 0.0; if not net.gastgeber: karte_t = -1.2
		elif _seit > 1.5: Events.toast.emit("%s ist da" % net.name_von(nr), "fährt jetzt mit", "ok"))          # wer beim Beitreten schon da war, wird nicht einzeln gemeldet
	net.player_left.connect(func(nr: int) -> void: _g.erase(nr); if net.online and nr != net.ich: Events.toast.emit("%s ist weg" % _namen.get(nr, "Mitfahrer"), "", "info"))
	Events.net_status.connect(func(t: String, gut: bool) -> void: if gut and net.online and _seit > 4.0 and not Game.in_menu and not t.begins_with("Deine ") and not t.begins_with("Verbinde"): Events.toast.emit(t.get_slice(". ", 0).trim_suffix("."), t.substr(t.find(". ") + 2) if ". " in t else "", "ok"))          # "Max ist jetzt Gastgeber", "Max ist wieder da"
	if freunde(): freunde().neuer_freund.connect(func(n: String) -> void: Events.toast.emit("Du und %s seid jetzt Freunde" % n, "Ihr findet euch ab jetzt ohne Code, unter „Online“.", "epic"))
## Freundesliste (freunde.gd), falls es sie gibt
func freunde() -> Node: var x: Variant = net.get("freunde"); return x if x is Node else null
## 0 schlecht | 1 mittel | 2 gut | -1 unbekannt. Springt nicht hin und her: schlechter sofort, besser erst mit etwas Luft
func guete(nr: int) -> int:
	if not net.players.has(nr): return -1
	var s: Dictionary = net.players[nr]; if s.gastgeber and not net.gastgeber: return guete(net.ich)          # der Weg zum Gastgeber ist meine eigene Leitung
	if s.get("fehlt", false): return 0
	if s.gastgeber: return 2
	var v: float = net.verlust(nr) if net.has_method("verlust") else 0.0; var roh := L.guete(s.ping, v); var alt: int = _g.get(nr, roh); if roh > alt and L.guete(s.ping * 1.2, v * 1.4) <= alt: roh = alt
	_g[nr] = roh; return roh
## Suche ich gerade den Weg zurueck in die Runde? (umzug.gd)
func sucht() -> bool: var u: Variant = net.get("umzug"); return u is Node and bool(u.get("laeuft"))
## Meine eigene Leitung: Mitfahrer wissen es genau, der Gastgeber nur, wenn es bei allen (mindestens zwei) zugleich hakt
func eigene() -> int:
	if not net.gastgeber: return guete(net.ich)
	var l: Array = net.players.keys().filter(func(i: int) -> bool: return i != net.ich); return 0 if l.size() > 1 and l.all(func(i: int) -> bool: return guete(i) == 0) else 2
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
	elif k == KEY_J and _fk.size() and _fk_an > .3 and freunde(): freunde().will(_fk.nr); Events.toast.emit("Gefragt" if not _fk.fragt else "Alles klar", "%s bekommt jetzt die Frage." % _fk.name if not _fk.fragt else "Ihr werdet Freunde.", "ok")
	else: return
	get_viewport().set_input_as_handled()
func ergebnis(art: String, st: Array, geld: int) -> void:
	var l := []; for q: Array in st: l.append([q[0] == net.ich, net.name_von(q[0]), {rennen = ("%d:%05.2f" % [int(q[1] / 60.0), fmod(q[1], 60.0)]).replace(".", ",") if q[2] else "nicht im Ziel", wheelie = "%d m" % int(q[1]), fangen = "%d s Fänger" % int(q[1])}[art]])
	erg = {titel = net.Modus.NAMEN[art], stand = l, geld = geld}; erg_t = 0.0; var z := []; for i in l.size(): z.append({l = "%d.  %s" % [i + 1, "Du" if l[i][0] else l[i][1]], r = l[i][2], ich = l[i][0]})
	_zettel({titel = erg.titel, zeilen = z, schilder = [["+" + Stil.geld(geld), Stil.SCHILD]] if geld > 0 else []}, 8.0)
## Heller Zettel oben links (ui/meldungen.gd)
func _zettel(d: Dictionary, sek: float) -> void: var u := _ui(); if u and u.get("meldungen") != null: u.meldungen.zeige(u.meldungen.Zettel.new(d), sek)
## Nach dem Beitritt: Welche Regeln gelten hier?
func _regeln_zeigen() -> void: var un: Array = Regeln.unterschied(Game.REGELN, Game.runden_regeln) if not Game.runden_regeln.is_empty() else []; _zettel({titel = str(net.runde.name) if net.runde.name != "" else "Online", vor = ["Hier gelten die normalen Regeln."] if un.is_empty() else ["Hier ist etwas anders:"], zeilen = un.map(func(q: Array) -> Dictionary: return {l = str(q[0]), r = str(q[1])}), saetze = ["Alle Regeln: Pause, dann „Online“."]}, KARTE - 2.0)
## Wo ist Platz? Chat ueber allem, was die Fahranzeige links unten hat; Freundeskarte unter der Meldung oben links
func _plaetze() -> void:
	var hud := get_tree().get_first_node_in_group("hud"); var h := _b.size.y; unten = h - 72.0; chat_oben = 0.0
	if hud is Control: hud._z.modulate.a = 1.0 - _an          # Tafel offen: Strasse, Geld und Hinweise machen Platz
	if hud is Control and hud.visible:
		unten = hud.links_oben() - 14.0; for r: Rect2 in hud.flaechen: if r.position.x < 160.0 and r.position.y > h * .35: unten = minf(unten, r.position.y - 14.0)
		if is_instance_valid(hud.get("_hilfe")): hud.hilfe_weg = tafel or _feld.visible or _fk_an > .01; if hud._hilfe.visible: chat_oben = hud._hilfe.oben + 250.0          # die Lauf-Tasten machen Platz
	var u := _ui(); oben = 64.0; if u and u.get("meldungen") != null: oben = maxf(oben, u.meldungen.unterkante() + 18.0)
	if _feld.visible: _feld.position = Vector2(0, unten - 54.0 - 14.0 - 34.0 * 2.0 - 10.0 - 8.0)
func _process(dt: float) -> void:
	_seit += dt; for i: int in net.players: _namen[i] = str(net.players[i].name)
	visible = net.online and not Game.in_menu; _lt.visible = visible; var o := _ui(); if o and o.has_method("offen") and o.offen(): tafel = false; _an = 0.0; _bt.queue_redraw()
	if not visible: tafel = false; if _feld.visible: _schreiben(false)
	if not visible: return
	if hilfe_t > 0.0: hilfe_t -= dt; if hilfe_t <= 0.0: zeilen.append({name = "Tipp", text = "Tab: Spieler, Code, Regeln. Enter: schreiben.", farbe = Stil.AKZENT, alter = 0.0})
	for z: Dictionary in zeilen: z.alter += dt
	var fr := freunde(); var ka: Dictionary = fr.karte() if fr and karte_t > KARTE and erg_t > 8.0 else {}
	if ka.size(): var vo: float = _fk.voll if _fk.get("nr", 0) == ka.nr and _fk.get("fragt") == ka.fragt else maxf(ka.t, 1.0); _fk = ka.duplicate(); _fk.voll = vo
	_fk_an = move_toward(_fk_an, 1.0 if ka.size() else 0.0, dt * 5.0); if _fk_an <= 0.0: _fk = {}
	_schwach = clampf(_schwach + (dt if eigene() == 0 and _seit > 8.0 else -dt), 0.0, SCHWACH_AB * 1.5); var zeigen := sucht() or _schwach >= SCHWACH_AB or schwach_an > 0.5 and _schwach > SCHWACH_AB * .25; schwach_an = move_toward(schwach_an, 1.0 if zeigen else 0.0, dt * 3.0)
	_plaetze()
	var war := _an > .01 or _fk_an > .0 or schwach_an > .0 or erg_t < 8.1 or karte_t < KARTE + .1; _an = move_toward(_an, 1.0 if tafel else 0.0, dt * 7.0); erg_t += dt; var kt := karte_t; karte_t += dt; if kt < 0.0 and karte_t >= 0.0: _regeln_zeigen()
	if war or tafel or zeilen.any(func(z: Dictionary) -> bool: return z.alter < 8.2) or _feld.visible: _b.queue_redraw(); _bt.queue_redraw()
