extends Control
## MELDUNGEN (Events.toast), Untertitel (Events.say), Wichtiges (Kontrolle, Blitzer, Auftrag fertig) und die Abrechnung. Liegt ueber Fahranzeige und Menues.
## Beim Fahren: ein heller Balken kommt oben links vom Bildrand. Ein Wort gross, darunter hoechstens zwei kurze Saetze. Es steht IMMER nur einer da, der naechste wartet.
## In einem Menue verdecken sie nichts: Was vom Fahren noch dasteht, wartet, bis das Menue wieder zu ist. Neues (z. B. "Gekauft") steht in der leeren Stelle der Kopfzeile
## (schirm.gd kopf_frei), im Handy unten neben den Tasten, sonst oben rechts.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const DRINGEND := {bad = 0, warn = 1, epic = 2, money = 2, ok = 3, info = 3, nachricht = 2}      ## was von den Wartenden zuerst drankommt
const OBEN := 64.0                         ## Abstand vom oberen Rand
var oben := OBEN; var ruhe := false        ## Drag Race (rennen/anzeige.gd): unter der Ampel; ruhe = der Zettel liegt da, nur Warnungen kommen durch
var ui: Node; var _liste := Control.new(); var _warte: Array = []; var _sagt := B.spalte(8); var _mitte := Control.new(); var _letzt := ""          ## _liste = die eine Meldung, _mitte = Wichtiges am selben Platz (geht vor)
var _halt: Array = []; var _menue := false; var _im_kopf := false; var _platz := Rect2()      ## Fahr-Meldungen in der Warteschleife: [Titel, Text, Art, Restzeit]
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE
	for c: Control in [_liste, _mitte]: add_child(c); c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_sagt); _sagt.alignment = BoxContainer.ALIGNMENT_END; resized.connect(_ordne)
func _ready() -> void:
	Events.toast.connect(toast); Events.say.connect(sage); Events.busted.connect(func(f: int) -> void: balken("Kontrolle", "Das kostet dich %s." % Stil.geld(f))); Events.mission_ended.connect(_auftrag_ende)
	Events.speed_camera.connect(func(k: float, l: float, f: int) -> void: _blitz(); balken("Geblitzt", "%d statt %d km/h.%s" % [roundi(k), roundi(l), " Das kostet %s." % Stil.geld(f) if f > 0 else ""]))
	if ui: ui.schirm_gewechselt.connect(_schirm)
	_ordne()
## Ein Menue geht auf oder zu
func _schirm(_n: String) -> void:
	var m: bool = ui.im_spiel and ui.oberster() != null
	if m and not _menue:
		for k: Node in _liste.get_children(): if k is ToastKarte and k.zeit > .3: _halt.append(k.get_meta("was") + [maxf(k.zeit, 2.6)])
		for w: Array in _warte: _halt.append(w.slice(0, 3) + [0.0])
		B.leeren(_liste); _warte.clear(); for c: Control in _mitte.get_children(): c.visible = false; c.set_meta("halt", true)
	elif _menue and not m:
		for c: Control in _mitte.get_children(): if c.has_meta("halt"): c.visible = true; c.remove_meta("halt")
		var l := _halt; _halt = []; for w: Array in l: toast(w[0], w[1], w[2], w[3])
	_menue = m; _ordne(); await get_tree().process_frame; _stelle()
## Freie Stelle im offenen Menue: in der Kopfzeile, sonst in der Fusszeile rechts neben den Tasten. Leer = keine
func _kopfplatz() -> Rect2:
	var s: Control = ui.oberster() if ui else null; if s == null: return Rect2()
	var f: Control = s.kopf_frei; if f and f.is_inside_tree(): return f.get_global_rect() if f.size.x > 340.0 else Rect2()
	var u: Control = s._fuss; if u == null or not u.is_inside_tree() or u.size.x < 700.0: return Rect2()
	var r := u.get_global_rect(); if u.get_child_count() > 0: var x: float = (u.get_child(-1) as Control).get_global_rect().end.x; r = Rect2(x, r.position.y, r.end.x - x, r.size.y)
	return r
func _stelle() -> void:
	_platz = _kopfplatz(); _im_kopf = _platz.size.x > 0.0
	for k: Node in _liste.get_children(): if k is ToastKarte: _setze(k)
	for k: Node in _mitte.get_children(): (k as Control).position = Vector2(0, oben)
## Beim Fahren am linken Rand; im Menue schmal in der Kopfzeile; sonst frei oben rechts
func _setze(k: ToastKarte) -> void:
	var fahrt: bool = ui == null or ui.im_spiel and ui.oberster() == null
	if fahrt: k.form(0, _breit()); k.position = Vector2(0, oben)
	elif _im_kopf: var b := minf(_platz.size.x - 20.0, 760.0); k.form(1, b); k.position = Vector2(_platz.get_center().x - k.size.x * .5, clampf(_platz.get_center().y - k.size.y * .5, 6.0, maxf(6.0, size.y - k.size.y - 6.0)))
	else: k.form(1, 620.0); k.position = Vector2(size.x - 64.0 - k.size.x, OBEN)
## Nicht breiter, als dass oben in der Mitte noch Platz fuer Wheelie, Meter und Sekunden ist
func _breit() -> float: return clampf(size.x * .5 - 214.0, 480.0, 640.0)
## Steht gerade ein Untertitel da? Dann macht der Strassenname daneben Platz (hud.gd)
func spricht() -> bool: return _sagt.get_child_count() > 0
func _ordne() -> void: _stelle(); _sagt.size = Vector2(minf(1040, size.x - 2.0 * 540.0), 200); _sagt.position = Vector2((size.x - _sagt.size.x) * .5, size.y - 200 - (124 if ui and ui.oberster() else 44))          # beim Fahren unter dem Moped: weiter oben lag der Name auf Ruecklicht und Kennzeichen
func leeren() -> void: B.leeren(_liste); B.leeren(_sagt); B.leeren(_mitte); _warte.clear(); _halt.clear(); _menue = false; _letzt = ""; _ordne()

# ------------------------------------------------------------------ Meldungen
func _besetzt() -> bool: return _liste.get_child_count() > 0 or _mitte.get_children().any(func(c: Node) -> bool: return (c as Control).visible)
func toast(titel: String, text: String, art: String, rest := 0.0) -> void:
	if "Moped" in titel or "Moped" in text: titel = _auto_wort(titel); text = _auto_wort(text)
	var k := titel + "|" + text; if k == _letzt and _liste.get_child_count() > 0: return
	if not _besetzt(): _toast_neu(titel, text, art, rest); return
	for w: Array in _warte: if w[0] == titel and w[1] == text: return
	_warte.append([titel, text, art, rest]); if _warte.size() > 6: _warte.erase(_naechste(true))
## Wer gerade im Auto sitzt, liest "dein Auto" statt "dein Moped". Mehrzahl und "ein zweites Moped" bleiben
static func _auto_wort(t: String) -> String:
	var F: GDScript = load("res://scripts/bike/fahrzeug.gd"); if F.wort() != "Auto": return t
	var r := RegEx.create_from_string("(?i)\\b(dein|deinem|deines|das|dem|am|vom|im|ins|zum|aufs|ans) Moped\\b"); return r.sub(t, "$1 Auto", true)
## Rechte Kante davon, damit Wheelie und Meter oben in der Mitte nicht darauf liegen
func rechtskante() -> float:
	var x := 0.0; for c: Control in _liste.get_children() + _mitte.get_children(): if c.visible and c.position.x < 200.0: x = maxf(x, c.position.x + c.size.x)
	return x
## Bis wohin reicht, was gerade oben links steht? 0 = nichts da (net/anzeige.gd legt seine Freundeskarte darunter)
func unterkante() -> float:
	var y := 0.0; for c: Control in _liste.get_children() + _mitte.get_children(): if c.visible and c.position.x < 200.0: y = maxf(y, c.position.y + c.size.y)
	return y
## Aus der Schlange: das Dringendste (bei gleichem Rang das aelteste) oder das Unwichtigste
func _naechste(unwichtig := false) -> Array:
	var b: Array = _warte[0]
	for w: Array in _warte: var d: int = DRINGEND.get(w[2], 3) - DRINGEND.get(b[2], 3); if (d > 0 if unwichtig else d < 0): b = w
	return b
func _weiter() -> void:
	if _warte.is_empty() or _besetzt() or not is_inside_tree() or ruhe and str(_naechste()[2]) != "warn": return
	var w := _naechste(); _warte.erase(w); _toast_neu(w[0], w[1], w[2], w[3])
func _toast_neu(titel: String, text: String, art: String, rest := 0.0) -> void:
	_stelle(); _letzt = titel + "|" + text; var k := ToastKarte.new(titel, text, art); k.set_meta("was", [titel, text, art]); _liste.add_child(k); _setze(k); Stil.herein(k, Vector2(-k.size.x * .7, 0) if k.am_rand else Vector2(0, -16), 0.0, Stil.MITTEL)
	k.lebt(rest if rest > 0.0 else clampf(2.4 + (titel.length() + text.length()) * .036, 3.2, 6.5) * (1.0 if _warte.is_empty() else .8)); k.vorbei.connect(func() -> void: _raus(k, _liste))
func _raus(k: Control, _von: Control) -> void:
	k.set_process(false); Stil.hinaus(k, Vector2(-k.size.x * .7, 0) if k.get("am_rand") != false else Vector2(0, -16), .12, false); await get_tree().create_timer(.2, true, false, true).timeout
	if is_instance_valid(k): if k.get_parent(): k.get_parent().remove_child(k); k.queue_free()
	_weiter()
## Ein Balken. art 0 = kommt vom linken Rand, 1 = frei (Kopfzeile), beide Seiten schraeg, flach. Gelb = Rekord oder Ziel erreicht, rotes Wort = etwas ist kaputt oder weg
class ToastKarte extends Control:
	signal vorbei
	var titel := ""; var text := ""; var art := ""; var zeit := 0.0; var ges := 1.0; var am_rand := true; var _z := PackedStringArray(); var _g := 72
	## "NICHT GESCHAFFT" -> "Nicht geschafft": geschrien wird nicht
	static func normal(t: String) -> String: return t.left(1) + t.substr(1).to_lower() if t.length() > 3 and t == t.to_upper() else t
	func _init(ti: String, te: String, a: String) -> void: titel = normal(ti); text = te; art = a; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func form(wie: int, mb: float) -> void:
		am_rand = wie == 0
		if am_rand:
			_g = Z.passend(titel, Stil.titel(), 72, mb - 64.0 - 60.0, 40); _z = Z.zeilen(text, Stil.satz(), 32, mb - 64.0 - 60.0, 4); var b := Z.breite(titel, Stil.titel(), _g); for s in _z: b = maxf(b, Z.breite(s, Stil.satz(), 32))
			var h := 34.0 + _g * .72 + 26.0 + (_z.size() * 42.0 + 6.0 if not _z.is_empty() else 0.0); size = Vector2(minf(maxf(b + 64.0 + 44.0 + h * Stil.SCHRAEGE, 430.0), mb), h)
		else:
			_g = Z.passend(titel, Stil.titel(), 34, mb - 60.0, 24); _z = Z.zeilen(text, Stil.satz(), 24, mb - 60.0, 1); var b := Z.breite(titel, Stil.titel(), _g); for s in _z: b = maxf(b, Z.breite(s, Stil.satz(), 24))
			var h := 50.0 + (30.0 if not _z.is_empty() else 0.0); size = Vector2(b + 40.0 + h * Stil.SCHRAEGE, h)
		custom_minimum_size = size; queue_redraw()
	func lebt(s: float) -> void: zeit = s; ges = s
	func _process(dt: float) -> void: if zeit > 0.0: zeit -= dt / maxf(Engine.time_scale, .05); if zeit <= 0.0: vorbei.emit()
	func _draw() -> void:
		var gelb := art == "epic"; var f := Stil.SCHILD if gelb else Stil.PAPIER; var tf := Stil.verlust() if art == "bad" else Stil.RUSS
		if am_rand:
			Z.balken(self, Rect2(-2, 0, size.x + 2, size.y), f); var y := 34.0 + _g * .72; Z.schreibe(self, titel, Vector2(64, y), Stil.titel(), _g, tf, 0, size.x - 64.0 - size.y * Stil.SCHRAEGE)
			for i in _z.size(): Z.schreibe(self, _z[i], Vector2(64, y + 50.0 + i * 42.0), Stil.satz(), 32, Stil.RUSS)
		else:
			var s := size.y * Stil.SCHRAEGE; Z.viereck(self, Rect2(Vector2.ZERO, size), f, s, s); Z.schreibe(self, titel, Vector2(s + 14, 35), Stil.titel(), _g, tf); if not _z.is_empty(): Z.schreibe(self, _z[0], Vector2(s * .6 + 14, 64), Stil.satz(), 24, Stil.RUSS)

# ------------------------------------------------------------------ Untertitel
func sage(wer: String, text: String, sek: float) -> void:
	if not bool(Game.settings.get("untertitel", true)) or text == "": return
	_ordne(); while _sagt.get_child_count() > 1: var a := _sagt.get_child(0); _sagt.remove_child(a); a.queue_free()
	for c in _sagt.get_children(): if c.get_meta("wer", "") == wer: _sagt.remove_child(c); c.queue_free()
	var m := Satz.new(wer, text, {klein = 26, normal = 32, gross = 40}.get(str(Game.settings.get("untertitel_g", "normal")), 32), _sagt.size.x); m.set_meta("wer", wer); _sagt.add_child(m)
	Stil.herein(m, Vector2(0, 10), 0.0, Stil.KURZ); await get_tree().create_timer(maxf(sek, 1.4 + text.length() * .045), true, false, true).timeout; if is_instance_valid(m) and m.is_inside_tree(): Stil.hinaus(m, Vector2(0, 6))          # raeumt sich danach selbst weg
## Wer es sagt (schraeg), darunter was. Direkt auf dem Bild; mit der Einstellung "Mehr Kontrast" auf fester Flaeche
class Satz extends Control:
	var wer := ""; var z := PackedStringArray(); var g := 32
	func _init(w: String, t: String, gr: int, breit: float) -> void: wer = w; g = gr; z = Z.zeilen(t, Stil.satz(), g, breit - 40.0, 3); custom_minimum_size = Vector2(0, z.size() * g * 1.24 + (g * 1.2 if wer != "" else 0.0) + 10.0); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var y := float(g); var m := size.x * .5; var b := Z.breite(wer, Stil.liste(), g); for s in z: b = maxf(b, Z.breite(s, Stil.satz(), g))
		if Stil.kontrast: draw_rect(Rect2(m - b * .5 - 18, -4, b + 36, size.y + 8), Stil.RUSS)
		else: Z.hof(self, Rect2(m - b * .5, 2, b, size.y - 12.0), .34)
		if wer != "": Z.auf_bild(self, wer, Vector2(m, y), Stil.liste(), g, Stil.PAPIER, 1); y += g * 1.2
		for s in z: Z.auf_bild(self, s, Vector2(m, y), Stil.satz(), g, Stil.PAPIER, 1); y += g * 1.24

# ------------------------------------------------------------------ Wichtiges: geht vor, steht am selben Platz
func balken(titel: String, text: String, _f := Color.WHITE, _sym := "", sek := 4.0, gut := false) -> void:
	_vor(); var q := ToastKarte.new(titel, text, "epic" if gut else ""); q.form(0, _breit()); _zeige_mitte(q, sek)
## Was gerade dasteht, macht Platz und kommt danach wieder, wenn es noch kaum zu lesen war
func _vor() -> void:
	for k: Node in _liste.get_children(): if k is ToastKarte and k.zeit > k.ges * .5: _warte.push_front(k.get_meta("was") + [0.0])
	B.leeren(_liste); B.leeren(_mitte)
func _zeige_mitte(q: Control, sek: float) -> void:
	_mitte.add_child(q); q.position = Vector2(0, oben); if _menue: q.visible = false; q.set_meta("halt", true)
	Stil.herein(q, Vector2(-q.size.x * .7, 0), 0.0, Stil.MITTEL); var r := sek
	while r > 0.0:
		await get_tree().create_timer(.1, true, false, true).timeout; if not is_instance_valid(q) or not q.is_inside_tree(): return
		if q.visible: r -= .1
	_raus(q, _mitte)
func _blitz() -> void:
	if Stil.ruhig: return
	var c := ColorRect.new(); c.color = Color(1, .96, .93); c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; c.modulate.a = .8; add_child(c); var t := Stil.zug(c); t.tween_property(c, "modulate:a", 0.0, .45); t.chain().tween_callback(c.queue_free)

# ------------------------------------------------------------------ Abrechnung nach einem Auftrag
func _auftrag_ende(d: Dictionary, ok: bool) -> void:
	if Game.in_menu or d.get("abgebrochen", false) or d.has("medaille"): return                        # selbst abgebrochen: eine kleine Meldung reicht. Missionen zeigen ihr Ergebnis selbst (missions/anzeige.gd)
	var j := get_tree().get_first_node_in_group("jobs"); var l: Dictionary = j.get("letztes") if ok and d.get("quelle", "") == "jobs" and not d.get("wette", false) and j and j.get("letztes") is Dictionary else {}
	if l.is_empty(): balken(str(d.get("titel_ende", "Geschafft" if ok else "Nicht geschafft")).trim_suffix("!"), str(d.get("text_ende", d.get("grund", d.get("titel", "")))), Color.WHITE, "", 4.0, ok); return
	abrechnung(l)
func abrechnung(l: Dictionary) -> void:
	var z := []; for q: Array in l.get("zeilen", []): z.append({l = str(q[0]), r = Stil.plus(int(q[1])).replace("-", "−"), rot = int(q[1]) < 0})
	var s := []; if str(l.get("spruch", "")) != "": s.append("%s: „%s“" % [l.wer, l.spruch] if str(l.get("wer", "")) != "" else "„%s“" % l.spruch)
	var sch := [[Stil.plus(int(l.get("summe", 0))), Stil.SCHILD]]; zeige(Zettel.new({titel = str(l.get("titel", "Fertig")), sterne = int(l.get("sterne", -1)), zeilen = z, saetze = s, schilder = sch, neben = "Ruf %+d" % int(l.ruf) if int(l.get("ruf", 0)) != 0 else ""}), 6.5)
## Etwas Eigenes auf den Platz oben links legen (Ergebnis einer Mission oder eines Rennens)
func zeige(q: Control, sek := 6.0) -> void: _vor(); _zeige_mitte(q, sek)
## Heller Zettel vom linken Rand. d: titel, vor (Saetze ueber der Liste), sterne 0..5, zeilen [{l, r, rot, ich}], saetze (darunter), schilder [[Text, Farbe]], neben (klein rechts unten)
class Zettel extends Control:
	var d := {}; var br := 640.0; var vor := []; var nach := []; const X := 64.0; var am_rand := true; var titel := ""
	func _init(was: Dictionary) -> void:
		d = was; titel = str(d.get("titel", "")); mouse_filter = Control.MOUSE_FILTER_IGNORE; for s: String in d.get("vor", []): vor.append_array(Z.zeilen(s, Stil.satz(), 32, 470.0, 3))
		for s: String in d.get("saetze", []): nach.append_array(Z.zeilen(s, Stil.satz(), 28, 460.0, 2))
		var h := 92.0 + vor.size() * 42.0 + (48.0 if int(d.get("sterne", -1)) >= 0 else 0.0) + (d.get("zeilen", []) as Array).size() * 44.0 + nach.size() * 36.0 + (92.0 if not (d.get("schilder", []) as Array).is_empty() else 0.0) + 26.0
		for q: Dictionary in d.get("zeilen", []): br = maxf(br, X + Z.breite(q.l, Stil.satz(), 30) + 44.0 + Z.breite(q.r, Stil.satz(), 31) + (h + 14.0) * Stil.SCHRAEGE + 34.0)          # lange Zeilen: Zettel breiter statt Text aufeinander
		size = Vector2(br, h); custom_minimum_size = size
	func _draw() -> void:
		Z.balken(self, Rect2(-2, 0, br + 2, size.y), Stil.PAPIER); var g := Z.passend(titel, Stil.titel(), int(d.get("g", 52)), br - X - 70.0, 32); Z.schreibe(self, titel, Vector2(X, 34.0 + g * .72), Stil.titel(), g, Stil.RUSS, 0, br - X - 60.0); var y := 92.0
		var rand := func(yy: float) -> float: return br - (yy + 14.0) * Stil.SCHRAEGE - 34.0          # rechte Kante ist schraeg
		for s: String in vor: y += 42.0; Z.schreibe(self, s, Vector2(X, y - 8.0), Stil.satz(), 32, Stil.RUSS)
		if int(d.get("sterne", -1)) >= 0: for i in 5: Sym.male(self, "stern", Vector2(X + 16 + i * 38, y + 22), 30, Stil.RUSS if i < int(d.sterne) else Color(Stil.RUSS, .2))
		if int(d.get("sterne", -1)) >= 0: y += 48.0
		var re: float = rand.call(size.y)
		for q: Dictionary in d.get("zeilen", []):
			y += 44.0; var ich: bool = q.get("ich", false); if ich: Z.balken(self, Rect2(0, y - 34, re + 30, 42), Stil.RUSS)
			var f := Stil.PAPIER if ich else (Stil.verlust() if q.get("rot", false) else Stil.RUSS); Z.schreibe(self, q.l, Vector2(X, y - 3), Stil.satz(), 30, Stil.PAPIER if ich else Stil.RUSS, 0, re - X - 24.0 - Z.breite(q.r, Stil.satz(), 31)); Z.schreibe(self, q.r, Vector2(re, y - 3), Stil.satz(), 31, f, 2)
		for s: String in nach: y += 36.0; Z.schreibe(self, s, Vector2(X, y), Stil.satz(), 28, Color(Stil.RUSS, .72))
		var x := X; y += 26.0; for s: Array in d.get("schilder", []): x += Z.schild(self, s[0], Vector2(x, y), 62.0, s[1]) + 10.0
		if str(d.get("neben", "")) != "": Z.schreibe(self, d.neben, Vector2(re, y + 42), Stil.satz(), 28, Stil.RUSS, 2)
