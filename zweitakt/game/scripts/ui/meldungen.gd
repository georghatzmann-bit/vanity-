extends Control
## Meldungen (Events.toast), Untertitel (Events.say) und Balken quer ueber den Schirm (Sturz, Kontrolle, Blitzer, Auftrag fertig). Liegt ueber HUD und Menues.
## Beim Fahren stehen die Karten rechts oben. In einem Menue verdecken sie nichts: Was vom Fahren noch dasteht, wartet, bis das Menue wieder zu ist.
## Neues (z. B. "Gekauft") steht einzeln in der leeren Stelle der Kopfzeile (schirm.gd kopf_frei). Das Handy hat keine Kopfzeile, dort steht es unten neben den Tasten. Auf der Karte ist rechts oben frei.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const ART := {info = "info", ok = "haken", warn = "warnung", bad = "zu", money = "geld", epic = "stern", nachricht = "nachricht"}
const MAX := 2                             ## so viele Karten auf einmal (im Kopf eines Menues eine); der Rest wartet und steht als kleine Zahl daneben
const DRINGEND := {bad = 0, warn = 1, epic = 2, money = 2, ok = 3, info = 3, nachricht = 2}      ## was von den Wartenden zuerst drankommt
var ui: Node; var _liste := B.spalte(10); var _warte: Array = []; var _mehr := Mehr.new(); var _sagt := B.spalte(8); var _mitte := Control.new(); var _ergebnis: Control; var _letzt := ""
var _halt: Array = []; var _menue := false; var _im_kopf := false      ## Fahr-Meldungen in der Warteschleife: [Titel, Text, Art, Restzeit]
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; add_child(_liste); add_child(_mehr); _mehr.oben = _liste; add_child(_mitte); add_child(_sagt); _mitte.set_anchors_preset(PRESET_FULL_RECT); _mitte.mouse_filter = MOUSE_FILTER_IGNORE; _sagt.alignment = BoxContainer.ALIGNMENT_END; resized.connect(_ordne)
func _ready() -> void:
	Events.toast.connect(toast); Events.say.connect(sage); Events.busted.connect(func(f: int) -> void: balken("KONTROLLE", "Bußgeld: %s" % Stil.geld(f), Stil.POLIZEI, "polizei")); Events.mission_ended.connect(_auftrag_ende)
	Events.speed_camera.connect(func(k: float, l: float, f: int) -> void: _blitz(); balken("GEBLITZT", "%d statt %d km/h%s" % [roundi(k), roundi(l), " · " + Stil.geld(f) if f > 0 else ""], Color("#ff6a4a"), "kamera"))
	if ui: ui.schirm_gewechselt.connect(_schirm)
	_liste.minimum_size_changed.connect(_stelle.call_deferred); _ordne()
## Ein Menue geht auf oder zu
func _schirm(_n: String) -> void:
	var m: bool = ui.im_spiel and ui.oberster() != null
	if m and not _menue:
		for k: Node in _liste.get_children(): if k is ToastKarte and k.zeit > .3: _halt.append(k.get_meta("was") + [maxf(k.zeit, 2.6)])
		for w: Array in _warte: _halt.append(w.slice(0, 3) + [0.0])
		B.leeren(_liste); _warte.clear(); _zaehle(); for c: Control in _mitte.get_children(): c.visible = false; c.set_meta("halt", true)
	elif _menue and not m:
		var l := _halt; _halt = []; for w: Array in l: toast(w[0], w[1], w[2], w[3])
		for c: Control in _mitte.get_children(): if c.has_meta("halt"): c.visible = true
	_menue = m; _stelle(); await get_tree().process_frame; _stelle()
## Freie Stelle im offenen Menue: in der Kopfzeile, sonst in der Fusszeile rechts neben den Tasten. Leer = keine
func _kopfplatz() -> Rect2:
	var s: Control = ui.oberster() if ui else null; if s == null: return Rect2()
	var f: Control = s.kopf_frei; if f and f.is_inside_tree(): return f.get_global_rect() if f.size.x > 340.0 else Rect2()
	var u: Control = s._fuss; if u == null or not u.is_inside_tree() or u.size.x < 700.0: return Rect2()
	var r := u.get_global_rect(); if u.get_child_count() > 0: var x: float = (u.get_child(-1) as Control).get_global_rect().end.x; r = Rect2(x, r.position.y, r.end.x - x, r.size.y)
	return r
func _stelle() -> void:
	var f := _kopfplatz(); _im_kopf = f.size.x > 0.0; _mehr.neben = _im_kopf; var b := 430.0 if not _im_kopf else clampf(f.size.x - 100.0, 280.0, 620.0 if f.position.y < size.y * .5 else 860.0); _liste.size = Vector2(b, 0)
	_liste.position = Vector2(size.x - b - 40.0, 176 if ui == null or ui.im_spiel else 130) if not _im_kopf else Vector2(f.get_center().x - b * .5 - 14.0, clampf(f.get_center().y - _liste.size.y * .5, 10.0, maxf(10.0, size.y - _liste.size.y - 10.0)))
func _ordne() -> void:
	_stelle(); _sagt.size = Vector2(minf(980, size.x - 960), 160); _sagt.position = Vector2((size.x - _sagt.size.x) * .5, size.y - 160 - 104)
func leeren() -> void:
	B.leeren(_liste); B.leeren(_sagt); B.leeren(_mitte); _warte.clear(); _halt.clear(); _menue = false; _zaehle(); _ergebnis = null; _ordne()

# ------------------------------------------------------------------ Meldungen
func toast(titel: String, text: String, art: String, rest := 0.0) -> void:
	var k := titel + "|" + text; if k == _letzt and _liste.get_child_count() > 0: return
	_letzt = k; _ordne(); if _liste.get_child_count() < (MAX if not _im_kopf else 1): _toast_neu(titel, text, art, rest); return
	for w: Array in _warte: if w[0] == titel and w[1] == text: return
	_warte.append([titel, text, art, rest]); if _warte.size() > 6: _warte.erase(_naechste(true))
	_zaehle()
## Aus der Schlange: das Dringendste (bei gleichem Rang das aelteste) oder das Unwichtigste
func _naechste(unwichtig := false) -> Array:
	var b: Array = _warte[0]
	for w: Array in _warte: var d: int = DRINGEND.get(w[2], 3) - DRINGEND.get(b[2], 3); if (d > 0 if unwichtig else d < 0): b = w
	return b
func _zaehle() -> void:
	var f: Color = {bad = Stil.schlecht(), warn = Stil.WARNUNG, ok = Stil.gut(), money = Stil.AKZENT, epic = Stil.AKZENT}.get("" if _warte.is_empty() else str(_naechste()[2]), Stil.TEXT2)
	_mehr.zeige(_warte.size(), f)
func _toast_neu(titel: String, text: String, art: String, rest := 0.0) -> void:
	var f: Color = {ok = Stil.gut(), warn = Stil.WARNUNG, bad = Stil.schlecht(), money = Stil.AKZENT, epic = Stil.AKZENT, nachricht = Stil.AKZENT_HELL}.get(art, Stil.TEXT2); var k := ToastKarte.new(f, art == "epic"); k.set_meta("was", [titel, text, art]); var r := B.reihe(14); k.add_child(r); r.add_child(B.luft(0, 2)); r.add_child(Sym.rect(ART.get(art, "info"), 26, f)); var v := B.spalte(1); v.size_flags_horizontal = SIZE_EXPAND_FILL; v.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(v)
	var t := Stil.label(titel, "kopf2", null, true); t.add_theme_constant_override("line_spacing", -2); v.add_child(t); if text != "": v.add_child(Stil.label(text, "hinweis", null, true))
	_liste.add_child(k); Stil.herein(k, Vector2(60, 0) if not _im_kopf else Vector2(0, -18)); var dauer := rest if rest > 0.0 else clampf(2.6 + (titel.length() + text.length()) * .045, 3.2, 8.0) * (1.0 if _warte.is_empty() else .72); k.lebt(dauer); k.vorbei.connect(func() -> void:
		Stil.hinaus(k, Vector2(40, 0)); await get_tree().create_timer(.2, true, false, true).timeout; if not _warte.is_empty(): var w := _naechste(); _warte.erase(w); _zaehle(); _toast_neu(w[0], w[1], w[2], w[3]))
## Kleine Zahl unter den Karten: so viele Meldungen warten noch ("+2")
class Mehr extends Control:
	var oben: Control; var neben := false; var n := 0; var f := Color.WHITE; var _a := 0.0; var _puls := 0.0; var _y := -1.0
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE; set_process(false)
	func zeige(zahl: int, farbe: Color) -> void:
		if zahl > n: _puls = 1.0
		if zahl > 0: n = zahl; f = farbe
		set_meta("zahl", zahl); set_process(true); queue_redraw()
	func _process(dt: float) -> void:
		dt = minf(dt / maxf(Engine.time_scale, .05), .1); var an: bool = int(get_meta("zahl", 0)) > 0; _a = move_toward(_a, 1.0 if an else 0.0, dt * 6.0); _puls = move_toward(_puls, 0.0, dt * 4.0)
		if oben:
			var u := 0.0
			for c: Control in oben.get_children(): u = maxf(u, c.position.y + c.size.y)
			var z := oben.position.y + u + 8.0; _y = z if _y < 0.0 or Stil.ruhig else lerpf(_y, z, 1.0 - exp(-dt * 16.0)); position = Vector2(oben.position.x + oben.size.x, _y) if not neben else Vector2(oben.position.x + oben.size.x + 10.0 + Z.breite("+%d" % n, Stil.zahl_fett(), 21) + 40.0, oben.position.y + u * .5 - 15.0)
		queue_redraw(); if not an and _a <= 0.0: n = 0; _y = -1.0; set_process(false)
	func _draw() -> void:
		if _a <= .01 or n <= 0: return
		var t := "+%d" % n; var b := Z.breite(t, Stil.zahl_fett(), 21) + 40.0; var g := 1.0 + (0.0 if Stil.ruhig else .10 * _puls); draw_set_transform(Vector2(-b * .5, 15), 0.0, Vector2(g, g)); var r := Rect2(-b * .5, -15, b, 30)
		draw_style_box(Stil.box(Color(.055, .063, .078, (.93 if not Stil.kontrast else 1.0) * snappedf(_a, .05)), 15, Color(1, 1, 1, .09 * _a)), r); draw_circle(Vector2(r.position.x + 16, 0), 4.5, Color(f, _a), true, -1, true); Z.schreibe(self, t, Vector2(r.end.x - 13, 7.5), Stil.zahl_fett(), 21, Color(Stil.TEXT, _a), 2)
class ToastKarte extends PanelContainer:
	signal vorbei
	var f: Color; var gross := false; var zeit := 0.0; var ges := 1.0
	func _init(farbe: Color, g := false) -> void: f = farbe; gross = g; add_theme_stylebox_override("panel", Stil.leer(18, 13, 18, 14)); custom_minimum_size = Vector2(0, 62); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func lebt(s: float) -> void: zeit = s; ges = s
	func _process(dt: float) -> void: if zeit > 0.0: zeit -= dt / maxf(Engine.time_scale, .05); queue_redraw(); if zeit <= 0.0: vorbei.emit()
	func _draw() -> void:
		draw_style_box(Stil.box(Color(.055, .063, .078, .93 if not Stil.kontrast else 1.0), 8, Color(f, .45) if gross else Color(1, 1, 1, .09)), Rect2(Vector2.ZERO, size)); draw_style_box(Stil.box(f, 2), Rect2(0, 10, 4, size.y - 20)); draw_rect(Rect2(14, size.y - 3, (size.x - 28) * clampf(zeit / ges, 0, 1), 2), Color(f, .55))

# ------------------------------------------------------------------ Untertitel
func sage(wer: String, text: String, sek: float) -> void:
	if not bool(Game.settings.get("untertitel", true)) or text == "": return
	_ordne(); while _sagt.get_child_count() > 2: var a := _sagt.get_child(0); _sagt.remove_child(a); a.queue_free()
	for c in _sagt.get_children(): if c.get_meta("wer", "") == wer: _sagt.remove_child(c); c.queue_free()
	var g: int = {klein = 18, normal = 22, gross = 29}.get(str(Game.settings.get("untertitel_g", "normal")), 22); var m := CenterContainer.new(); m.mouse_filter = MOUSE_FILTER_IGNORE; m.set_meta("wer", wer); _sagt.add_child(m); var k := B.Flaeche.new(12, Color(.03, .035, .045, .78), 8); k.linie = Color(0, 0, 0, 0); k.innen_rand(20, 9); m.add_child(k); var r := B.reihe(12); k.add_child(r)
	if wer != "": var w := Stil.label(wer, "kopf2", Color("#8db8ff") if wer.begins_with("Polizei") or wer.begins_with("Streife") else Stil.AKZENT_HELL); w.add_theme_font_size_override("font_size", g + 2); w.size_flags_vertical = SIZE_SHRINK_BEGIN; r.add_child(w)
	var breit := Stil.inter().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x; var platz := _sagt.size.x - 80.0 - Z.breite(wer, Stil.kopf(), g + 2); var t := Stil.label(text, "text", null, breit > platz); t.add_theme_font_size_override("font_size", g); t.custom_minimum_size.x = minf(breit + 2, platz); r.add_child(t)
	Stil.herein(m, Vector2(0, 10), 0.0, Stil.KURZ); await get_tree().create_timer(maxf(sek, 1.4 + text.length() * .045), true, false, true).timeout; if is_instance_valid(m) and m.is_inside_tree(): Stil.hinaus(m, Vector2(0, 6))

# ------------------------------------------------------------------ Balken in der Mitte
func balken(titel: String, text: String, f: Color, sym: String, sek := 3.4) -> void:
	B.leeren(_mitte); var q := Quer.new(); q.titel = titel; q.text = text; q.f = f; q.sym = sym; q.set_anchors_preset(PRESET_FULL_RECT); _mitte.add_child(q); await get_tree().create_timer(sek, true, false, true).timeout; if is_instance_valid(q) and q.is_inside_tree(): Stil.hinaus(q, Vector2.ZERO, Stil.LANG)
class Quer extends Control:
	var titel := ""; var text := ""; var f := Color.WHITE; var sym := ""; var t := 0.0
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(dt: float) -> void: t += dt / maxf(Engine.time_scale, .05); queue_redraw(); if t > .6: set_process(false)
	func _draw() -> void:
		var e := Stil.sanft(t / .32) if not Stil.ruhig else 1.0; var y := size.y * .30; var h := 104.0; var m := size.x * .5; var b := 640.0 * e; var n := PackedColorArray([Color(.03, .035, .045, 0), Color(.03, .035, .045, .9), Color(.03, .035, .045, .9), Color(.03, .035, .045, 0)]); var xs := [m - b, m - b * .55, m + b * .55, m + b]
		for i in 3: draw_polygon(PackedVector2Array([Vector2(xs[i], y - h * .5), Vector2(xs[i + 1], y - h * .5), Vector2(xs[i + 1], y + h * .5), Vector2(xs[i], y + h * .5)]), PackedColorArray([n[i], n[i + 1], n[i + 1], n[i]]))
		draw_rect(Rect2(m - b * .5, y - h * .5, b, 3), f); var bt := Z.breite(titel, Stil.gross(), 50); var a := smoothstep(.3, 1.0, e); Sym.male(self, sym, Vector2(m - bt * .5 - 36, y - 12), 40, Color(f, a)); Z.schreibe(self, titel, Vector2(m + 4, y + 6), Stil.gross(), 50, Color(Stil.TEXT, a), 1); Z.schreibe(self, text, Vector2(m, y + 36), Stil.inter(600), 20, Color(Stil.TEXT2, a), 1)
func _blitz() -> void:
	if Stil.ruhig: return
	var c := ColorRect.new(); c.color = Color(1, .96, .93); c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; c.modulate.a = .8; add_child(c); var t := Stil.zug(c); t.tween_property(c, "modulate:a", 0.0, .45); t.chain().tween_callback(c.queue_free)

# ------------------------------------------------------------------ Abrechnung nach einem Auftrag
func _auftrag_ende(d: Dictionary, ok: bool) -> void:
	if Game.in_menu or d.get("abgebrochen", false): return                        # selbst abgebrochen: kein roter Balken, eine kleine Meldung reicht
	var j := get_tree().get_first_node_in_group("jobs"); var l: Dictionary = j.get("letztes") if ok and d.get("quelle", "") == "jobs" and not d.get("wette", false) and j and j.get("letztes") is Dictionary else {}
	if l.is_empty(): balken(str(d.get("titel_ende", "GESCHAFFT" if ok else "NICHT GESCHAFFT")), str(d.get("text_ende", d.get("grund", d.get("titel", "")))), Stil.gut() if ok else Stil.schlecht(), "haken" if ok else "zu"); return
	abrechnung(l)
func abrechnung(l: Dictionary) -> void:
	B.leeren(_mitte); var k := B.Flaeche.new(28, Color(.045, .052, .066, .94), 12); k.custom_minimum_size.x = 520; k.set_anchors_preset(PRESET_CENTER_TOP); k.grow_horizontal = GROW_DIRECTION_BOTH; k.position.y = size.y * .16; _mitte.add_child(k); k.set_anchors_and_offsets_preset(PRESET_CENTER_TOP); k.offset_top = size.y * .16; _ergebnis = k; var v := B.spalte(9); k.add_child(v)
	v.add_child(Stil.label("AUFTRAG FERTIG", "klein", Stil.AKZENT)); v.add_child(Stil.label(str(l.get("titel", "")), "titel2", null, true)); var s := B.reihe(6); v.add_child(s)
	for i in 5: var st := Sym.rect("stern" if i < int(l.get("sterne", 0)) else "stern_leer", 30, Stil.AKZENT if i < int(l.get("sterne", 0)) else Stil.TEXT3); s.add_child(st); Stil.herein(st, Vector2(0, -14), .25 + i * .09)
	if str(l.get("spruch", "")) != "": v.add_child(Stil.label("„%s“ %s" % [l.spruch, ("– " + str(l.get("wer", ""))) if str(l.get("wer", "")) != "" else ""], "hinweis", null, true))
	v.add_child(B.trenner()); for z: Array in l.get("zeilen", []): var r := B.reihe(); r.add_child(Stil.label(str(z[0]), "text", Stil.TEXT2)); r.add_child(B.fuell()); r.add_child(Stil.label(Stil.plus(int(z[1])), "zahl2")); v.add_child(r)
	v.add_child(B.trenner()); var g := B.reihe(); g.add_child(Stil.label("Zusammen", "kopf")); g.add_child(B.fuell()); g.add_child(Stil.label(Stil.plus(int(l.get("summe", 0))), "zahl", Stil.AKZENT)); v.add_child(g); if int(l.get("ruf", 0)) != 0: v.add_child(Stil.label("Ruf %+d" % int(l.ruf), "leise"))
	Stil.herein(k, Vector2(0, -24)); await get_tree().create_timer(6.5, true, false, true).timeout; if is_instance_valid(k) and k.is_inside_tree(): Stil.hinaus(k, Vector2(0, -16))
