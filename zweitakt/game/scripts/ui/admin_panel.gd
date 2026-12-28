extends "res://scripts/ui/schirm.gd"
## ADMIN: Pult unten im Bild. Das Spiel laeuft weiter und bleibt darueber zu sehen (Himmel, Strasse, die anderen). Nur mit Adminrechten (net/admin.gd darf()).
##   links      wer ist gemeint: Alle oder ein Spieler (Q/E, LB/RB wechselt)
##   Mitte      alle Befehle aus net/admin_liste.gd in fuenf Gruppen. Ein Klick und es passiert. Werte stehen als kleine Felder im Knopf, jedes Feld ist selbst ein Klick
##   oben       die Show "Admin Abuse": Dauer, Vorlauf, was darin vorkommt ("Auswählen" macht aus den Knoepfen Schalter)
##   unten      Nachricht an alle, daneben die Antwort auf den letzten Klick
##   ueber dem Pult: was gerade laeuft, mit Restzeit. Klick darauf stoppt es
## Alle Masse gelten fuer 1920 Breite und werden mit k umgerechnet (kleine Fenster, grosse Schrift): so passt es immer.
const HOCH := 608.0; const RA := 56.0; const FELD := 372.0; const KOPF := 38.0
## Gruppe, Spalten, Anteil an der Breite, Befehle in dieser Reihenfolge. "admin" = geben oder nehmen, je nach Spieler. Was hier fehlt, haengt sich an die Gruppe aus der Liste an
const GRUPPEN := [["Geschenke", 1, 338.0, ["geldregen", "geld_mal", "paket", "geld"]], ["Himmel und Wetter", 1, 396.0, ["wetter", "zeit", "feuerwerk", "boellerregen", "disco"]],
	["Ärgern", 2, 368.0, ["rakete", "umwerfen", "ballon", "kaefig", "verkehrt", "dickkopf", "winzig", "riesig"]], ["Helfen", 1, 182.0, ["turbo", "mond", "volltank", "sterne"]], ["Runde", 1, 200.0, ["hierher", "hin", "admin", "kick"]]]
## Zweite Seite. Umgeschaltet wird mit den zwei Reitern oben am Pult
const GRUPPEN_2 := [["Live-Event", 1, 500.0, ["enthuellung", "countdown", "treffpunkt", "musik"]], ["Effekte für alle", 1, 520.0, ["farbe", "regnet", "ufo", "beben"]], ["Ärgern", 1, 230.0, ["eis", "glatteis", "hopser", "schub"]], ["Dazu", 1, 230.0, ["licht", "hupen"]]]
const SEITEN := [["Geschenke, Himmel, Spaß", GRUPPEN], ["Live-Event und Effekte", GRUPPEN_2]]; static var seite := 0
const KURZ := {paket = "Paket", geld = "Geld", admin_an = "Admin geben", admin_aus = "Admin nehmen", sterne = "Polizei"}; const KURZ_WERT := {sterne = ["Weg", "Alle"], enthuellung = ["Für alle", "Nur zeigen"], treffpunkt = ["Markt", "McD", "Esso"], geld_mal = ["x2", "x5"]}          ## damit es in die Knoepfe passt
const DAUER := [[5, "5 min"], [10, "10 min"], [15, "15 min"]]; const VORLAUF := [[10, "10 s"], [60, "1 min"], [300, "5 min"]]
class M:
	static var k := 1.0                    ## Umrechnung 1920 -> Fenster
static var wahl := {minuten = 10, vorlauf = 60, aus = {}}      ## bleibt, solange das Spiel laeuft
var a: Node; var liste := {}; var ziel := 0; var auswahl := false      ## auswahl: Die Knoepfe sind gerade Schalter fuer die Show
var _pult: Control; var _wer: VBoxContainer; var _tasten := {}; var _lauf: HFlowContainer; var _text: LineEdit; var _antwort: Antwort; var _oben: HBoxContainer; var _t := 0.0; var _wer_k := ""; var _oben_k := ""; var _titel_l := []
func _init() -> void: super(); haelt_an = false; vorhang = -1.0; hud_an = true
func hinweise() -> Array: return []

# ------------------------------------------------------------------ Bauteile
## Gemeinsam: Schrift in Pultgroesse
static func g(n: float) -> int: return maxi(8, roundi(n * M.k))
## Ein Befehl. Klick auf das Wort oder Enter: sofort, mit dem Wert, der zuletzt dran war. Klick auf ein Feld: sofort mit diesem Wert
class Befehl extends B.Druck:
	var id := ""; var titel := ""; var werte: Array = []; var i := 0; var maus := -1; var rest := 0.0; var ganz := 1.0; var geht := true; var blitz := 0.0; var fehler := ""; var _ft := 0.0; var gross := 30
	var schalter := false; var kann := true; var an := true          ## Auswahl fuer die Show
	signal los(b: Befehl, wert: Variant)
	func _init(was: String, name_: String, w: Array) -> void:
		super(); id = was; titel = name_; werte = w; accessibility_name = name_; action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; pressed.connect(_los); mouse_exited.connect(func() -> void: maus = -1; queue_redraw())
	func _los() -> void:
		if maus >= 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not schalter: i = maus
		los.emit(self, werte[i][0] if not werte.is_empty() else null)
	func zeig(ok: bool, warum := "") -> void: blitz = 1.0; fehler = "" if ok else warum; _ft = 0.0 if ok else 1.8; _wach()
	func _felder() -> Array[Rect2]:
		var r: Array[Rect2] = []; if werte.is_empty(): return r
		var s := size.y * Stil.SCHRAEGE; var hoch := size.y > 66.0 * M.k; var h := roundf(minf(34.0 * M.k, size.y * .46)); var y := size.y - h - 7.0 * M.k if hoch else (size.y - h) * .5; var x0 := (14.0 * M.k + s * .3) if hoch else size.x * .42; var br := size.x - s - 8.0 * M.k - x0; var luft := 5.0 * M.k; var ges := 0.0; var b: Array[float] = []
		for w: Array in werte: b.append(Z.breite(str(w[1]), Stil.schmal(), KG()) + 16.0 * M.k); ges += b[-1]
		var mehr := maxf(0.0, br - ges - luft * (werte.size() - 1)) / werte.size(); var eng := minf(1.0, (br - luft * (werte.size() - 1)) / ges)
		for n in werte.size(): var w := b[n] * eng + mehr; r.append(Rect2(x0, y, w, h)); x0 += w + luft
		return r
	static func KG() -> int: return maxi(8, roundi(23.0 * M.k))
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouse:
			var m := -1; if not schalter: for n in werte.size(): if _felder()[n].grow_individual(3, 6, 3, 8).has_point(e.position): m = n
			if m != maus: maus = m; queue_redraw()
		elif werte.size() > 1 and not schalter:          # links/rechts erst durch die Werte, am Ende weiter zum Nachbarn
			var d := 1 if e.is_action_pressed("ui_right", true) else -1 if e.is_action_pressed("ui_left", true) else 0
			if d != 0 and i + d >= 0 and i + d < werte.size(): i += d; maus = -1; queue_redraw(); accept_event()
	func _process(dt: float) -> void:
		super(dt); if blitz <= 0.0 and _ft <= 0.0: return
		dt = minf(dt / maxf(Engine.time_scale, .05), .05); blitz = maxf(0.0, blitz - dt / .45); _ft = maxf(0.0, _ft - dt); queue_redraw(); set_process(true)
	func _draw() -> void:
		var e := weich(); var an_ := e > .45; var s := size.y * Stil.SCHRAEGE; var fl := Stil.FLAECHE2.lerp(Stil.PAPIER, e); var tx := Stil.RUSS if an_ else Stil.TEXT; var tot := not geht and not schalter or schalter and not kann
		if tot: fl = Color(Stil.FLAECHE2, .45).lerp(Stil.FLAECHE3, e); tx = Stil.TEXT3 if not an_ else Stil.TEXT2
		elif schalter and not an and not an_: tx = Stil.TEXT3
		if blitz > 0.0 and not Stil.ruhig or _ft > 0.0:
			var bl := 1.0 if _ft > 0.0 else Stil.sanft(blitz * 1.6); fl = fl.lerp(Stil.verlust() if _ft > 0.0 else Stil.SCHILD, bl); if bl > .5: tx = Stil.PAPIER if _ft > 0.0 else Stil.RUSS
		Z.schraege(self, Rect2(0, 0, size.x - s, size.y), fl); var f := Stil.schmal(); var hoch := size.y > 66.0 * M.k and not werte.is_empty(); var gr_ := maxi(8, roundi(27.0 * M.k)); var y := (size.y * .5 + gr_ * .345) if not hoch else 31.0 * M.k; var x := 14.0 * M.k + s * (.62 if hoch else .5); var re := size.x - s * (.4 if hoch else .7) - 10.0 * M.k
		if _ft > 0.0:          # Warum es nicht ging, gleich im Knopf
			var gf := roundi(23.0 * M.k); var ze := Z.zeilen(fehler, Stil.satz(), gf, re - x, 3 if size.y > 76.0 * M.k else 1); var y0 := size.y * .5 - (ze.size() - 1) * gf * .56 + gf * .33; for q in ze: Z.schreibe(self, q, Vector2(x, y0), Stil.satz(), gf, tx, 0, re - x); y0 += gf * 1.12
			return
		var neben := ("Ja" if an else "Nein") if schalter and kann else Stil.dauer(rest) if rest > 0.0 and not schalter else ""; var stark := Stil.satz() if schalter else f
		if neben != "" and werte.is_empty() and size.y > 66.0 * M.k: y = size.y * .5 - 4.0 * M.k; Z.schreibe(self, neben, Vector2(x, y + 29.0 * M.k), stark, roundi(24.0 * M.k), tx)          # hoher Knopf: Zeit unter das Wort
		elif neben != "": re -= Z.schreibe(self, neben, Vector2(re, y), stark, roundi(24.0 * M.k), tx, 2) + 12.0 * M.k
		var platz := (_felder()[0].position.x - 8.0 * M.k if not hoch and not werte.is_empty() else re) - x; Z.schreibe(self, titel, Vector2(x, y), f, Z.passend(titel, f, gr_, platz, 8), tx, 0, platz)
		if not schalter:
			var fe := _felder(); for n in fe.size():
				var ist := n == maus or an_ and maus < 0 and n == i; var r := fe[n]; var sr := r.size.y * Stil.SCHRAEGE; var c := Color(Stil.RUSS, .14) if an_ or blitz > .3 else Color(Stil.PAPIER, .10 if not tot else .04)
				Z.schraege(self, Rect2(r.position, Vector2(r.size.x - sr, r.size.y)), Stil.RUSS if ist and (an_ or blitz > .3) else c); var fg := Z.passend(str(werte[n][1]), f, KG(), r.size.x - sr - 4.0, 8)
				Z.schreibe(self, str(werte[n][1]), Vector2(r.get_center().x, r.get_center().y + fg * .345), f, fg, Stil.PAPIER if ist and (an_ or blitz > .3) else (tx if an_ or tot or blitz > .3 else Stil.TEXT), 1)
			if rest > 0.0: var b := (size.x - s) * clampf(rest / maxf(ganz, .1), 0.0, 1.0); draw_rect(Rect2(0, size.y - 5.0 * M.k, b, 5.0 * M.k), Stil.RUSS if an_ else Stil.PAPIER)
## Alle oder ein Spieler: Farbpunkt und Name. Gewaehlt = heller Balken vom Bildrand
class Wer extends B.Druck:
	var nr := 0; var name_ := ""; var farbe := Color.WHITE; var gewaehlt := false; var marke := ""
	func _init(n: int, t: String, f: Color, m: String) -> void: super(); nr = n; name_ = t; farbe = f; marke = m; accessibility_name = t; action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; folgt_maus = false
	func _draw() -> void:
		var e := weich(); var x0 := -get_global_transform().origin.x / maxf(.01, get_global_transform().get_scale().x); var hell := gewaehlt; var tx := Stil.RUSS if hell else Stil.TEXT; var gr_ := roundi(minf(30.0 * M.k, size.y * .62)); var y := size.y * .5 + gr_ * .345
		if hell: Z.balken(self, Rect2(x0, 1, size.x - x0, size.y - 2), Stil.PAPIER)
		elif e > .01: Z.balken(self, Rect2(x0, 1, (size.x - x0) * e, size.y - 2), Stil.FLAECHE3)
		if hell and has_focus(): draw_rect(Rect2(0, size.y - 6.0 * M.k, 26.0 * M.k, 3.0 * M.k), Stil.RUSS)
		var x := 0.0; if nr > 0: draw_circle(Vector2(8.0 * M.k, size.y * .5), 7.0 * M.k, farbe, true, -1, true); x = 26.0 * M.k
		var re := size.x - size.y * Stil.SCHRAEGE - 12.0 * M.k; if marke != "": re -= Z.schreibe(self, marke, Vector2(re, y), Stil.satz(), roundi(22.0 * M.k), Color(tx, .7), 2) + 10.0 * M.k
		Z.schreibe(self, name_, Vector2(x, y), Stil.titel() if hell else Stil.liste(), Z.passend(name_, Stil.titel(), gr_, re - x, 8), tx, 0, re - x)
## Kleiner Knopf in den Leisten: Wahl (an = hell), Aktion, rot, gelb
class Feld extends B.Druck:
	var t := ""; var an := false; var art := "wahl"; var gr := 26.0
	func _init(text_: String, ar := "wahl", h := 48.0, groesse_ := 26.0) -> void: super(); art = ar; gr = groesse_; action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; custom_minimum_size.y = roundf(h * M.k); setze(text_)
	func setze(x: String) -> void: t = x; accessibility_name = x; custom_minimum_size.x = Z.breite(x, _f(), g_()) + (30.0 if art == "wahl" else 48.0) * M.k + custom_minimum_size.y * Stil.SCHRAEGE; queue_redraw()
	func g_() -> int: return roundi(gr * M.k)
	func _f() -> Font: return Stil.titel() if art == "gelb" else Stil.schmal()
	func _draw() -> void:
		var e := weich(); var s := size.y * Stil.SCHRAEGE; var fl := Stil.FLAECHE2; var tx := Stil.TEXT
		match art:
			"gelb": fl = Stil.SCHILD; tx = Stil.RUSS
			"rot": fl = Stil.verlust(); tx = Stil.PAPIER
			_: if an: fl = Stil.PAPIER; tx = Stil.RUSS
		if disabled: fl = Color(Stil.FLAECHE2, .5); tx = Stil.TEXT3; e = 0.0
		if e > 0.0 and not (art == "wahl" and an): fl = fl.lerp(Stil.PAPIER if art != "wahl" else Stil.FLAECHE3, e); if art != "wahl" and e > .45: tx = Stil.RUSS
		Z.schraege(self, Rect2(0, 0, size.x - s, size.y), fl); if art == "wahl" and an and e > .01: Z.schraege(self, Rect2(8.0 * M.k, size.y - 6.0 * M.k, (size.x - s - 16.0 * M.k) * e, 3.0 * M.k), Stil.RUSS)
		Z.schreibe(self, t, Vector2(size.x * .5, size.y * .5 + g_() * .345), _f(), g_(), tx, 1, size.x - s - 6.0)
## Etwas, das gerade laeuft: Name, Restzeit, Stopp. Liegt ueber dem Pult auf dem Spielbild
class Lauf extends B.Druck:
	var id := ""; var t := ""; var rest := 0.0
	func _init(was: String) -> void: super(); id = was; action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS; custom_minimum_size.y = roundf(44.0 * M.k)
	func setze(text_: String, r: float) -> void:
		if text_ == t and ceili(r) == ceili(rest): return
		rest = r; t = text_; accessibility_name = "%s stoppen" % t; custom_minimum_size.x = Z.breite(t, Stil.schmal(), roundi(25.0 * M.k)) + Z.breite("0:00", Stil.schmal(), roundi(25.0 * M.k)) + Z.breite("Stopp", Stil.schmal(), roundi(25.0 * M.k)) + 74.0 * M.k; queue_redraw()
	func _draw() -> void:
		var e := weich(); var s := size.y * Stil.SCHRAEGE; var gr_ := roundi(25.0 * M.k); var y := size.y * .5 + gr_ * .345; var sb := Z.breite("Stopp", Stil.schmal(), gr_) + 24.0 * M.k; Z.schraege(self, Rect2(0, 0, size.x - s, size.y), Stil.RUSS); Z.schraege(self, Rect2(size.x - s - sb, 0, sb, size.y), Stil.FLAECHE3.lerp(Stil.verlust(), e))
		var x := 16.0 * M.k + s * .5; x += Z.schreibe(self, t, Vector2(x, y), Stil.schmal(), gr_, Stil.TEXT) + 12.0 * M.k; Z.schreibe(self, Stil.dauer(rest), Vector2(x, y), Stil.schmal(), gr_, Stil.TEXT2); Z.schreibe(self, "Stopp", Vector2(size.x - s * .5 - sb * .5, y), Stil.schmal(), gr_, Stil.TEXT, 1)
## Antwort auf den letzten Klick, rechts unten. Verblasst von selbst
class Antwort extends Control:
	var t := ""; var gut := true; var zeit := 0.0
	func _init() -> void: mouse_filter = MOUSE_FILTER_IGNORE; size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func sag(x: String, ok: bool) -> void: t = x; gut = ok; zeit = 4.0; queue_redraw()
	func _process(dt: float) -> void: if zeit > 0.0: zeit -= dt; if zeit < .4: queue_redraw()
	func _draw() -> void: if zeit > 0.0 and t != "": Z.schreibe(self, t, Vector2(0, size.y * .5 + 9.0 * M.k), Stil.satz(), roundi(27.0 * M.k), Color(Stil.TEXT if gut else Stil.schlecht(), clampf(zeit / .4, 0.0, 1.0)), 0, size.x)
class Pult extends Control:
	func _init() -> void: mouse_filter = MOUSE_FILTER_STOP
	func _draw() -> void: draw_rect(Rect2(Vector2.ZERO, size), Stil.RUSS)

# ------------------------------------------------------------------ Aufbau
func bauen() -> void:
	add_to_group("admin_panel")          # camera_rig.gd und fx/admin_paket.gd ruecken dafuer hoeher
	kopf_frei = Control.new(); kopf_frei.mouse_filter = MOUSE_FILTER_IGNORE; kopf_frei.position = Vector2(48, 44); kopf_frei.size = Vector2(480, 84); add_child(kopf_frei)          # Meldungen oben links ueber dem Spielbild
	a = get_tree().get_first_node_in_group("admin"); liste = befehle(a); resized.connect(_neu); if a: a.geaendert.connect(_geaendert); if a.has_signal("abgelehnt"): a.abgelehnt.connect(_abgelehnt)
	_neu()
func zu() -> void:
	if not is_instance_valid(a): return
	if a.geaendert.is_connected(_geaendert): a.geaendert.disconnect(_geaendert)
	if a.has_signal("abgelehnt") and a.abgelehnt.is_connected(_abgelehnt): a.abgelehnt.disconnect(_abgelehnt)
## Der Gastgeber sagt nein (kommt einen Augenblick nach dem Klick)
func _abgelehnt(id: String, grund: String) -> void:
	var b: Befehl = _tasten.get("admin" if id in ["admin_an", "admin_aus"] else id); if b: b.zeig(false, grund)
	if _antwort: _antwort.sag(grund, false)
## Befehle als id -> Eintrag, egal ob die Liste ein Verzeichnis oder eine Reihe ist
static func befehle(von: Node) -> Dictionary:
	var p := "res://scripts/net/admin_liste.gd"; var r: Variant = null; if von != null and von.get_script() and (von.get_script() as Script).get_script_constant_map().has("BEFEHLE"): r = (von.get_script() as Script).get_script_constant_map().BEFEHLE
	elif ResourceLoader.exists(p): r = (load(p) as Script).get_script_constant_map().get("BEFEHLE")
	if r is Dictionary: return r
	var d := {}; if r is Array: for q: Dictionary in r: d[str(q.get("id", ""))] = q
	return d
func _neu() -> void:
	var b := minf(size.x, 1920.0); M.k = clampf(minf(b / 1920.0, size.y / 1010.0), .55, 1.0); var war := ""; var f := get_viewport().gui_get_focus_owner(); if f is Befehl and is_ancestor_of(f): war = f.id
	var alt := _text.text if _text else ""; for c: Node in [_pult, _lauf]: if c: c.queue_free()
	_tasten = {}; _titel_l = []; _wer_k = ""; _oben_k = "-"; _pult = Pult.new(); add_child(_pult); _pult.size = Vector2(size.x, HOCH * M.k + 2.0); _pult.position = Vector2(0, size.y - HOCH * M.k)
	var x0 := maxf(RA * M.k, (size.x - b) * .5 + RA * M.k); var br := minf(b, size.x) - RA * M.k * 2.0; var y := 22.0 * M.k
	_oben = B.reihe(roundi(10.0 * M.k)); _pult.add_child(_oben); _oben.position = Vector2(x0, y); _oben.size = Vector2(br, 66.0 * M.k); y += 66.0 * M.k + 18.0 * M.k
	_wer = B.spalte(0); _pult.add_child(_wer); _wer.position = Vector2(x0, y); _wer.size = Vector2(270.0 * M.k, (KOPF + FELD) * M.k)
	var x := x0 + 306.0 * M.k; var frei := x0 + br - x - 24.0 * M.k * ((SEITEN[seite][1] as Array).size() - 1); var ges := 0.0; for gr: Array in SEITEN[seite][1]: ges += gr[2]
	var da := []; for se: Array in SEITEN: da.append_array((se[1] as Array).reduce(func(l: Array, gr: Array) -> Array: return l + gr[3], []))
	_reiter(x0 + br)
	for gr: Array in SEITEN[seite][1]:
		var w: float = frei * gr[2] / ges; var l := Stil.label(gr[0], "satz_leise"); l.add_theme_font_size_override("font_size", g(26)); _pult.add_child(l); l.position = Vector2(x, y - 4.0 * M.k); _titel_l.append(l); var ids: Array = (gr[3] as Array).filter(func(q: String) -> bool: return liste.has(q) or q == "admin" and liste.has("admin_an"))
		for id: String in liste: if not id in da and str(liste[id].get("gruppe", "")) == gr[0] and not id in ["nachricht", "admin_an", "admin_aus"]: ids.append(id)
		var sp: int = gr[1]; var n := maxi(1, ceili(ids.size() / float(sp))); var luft := 8.0 * M.k
		# hoehere Knoepfe fuer Befehle mit Werten, wenn der Platz nicht fuer alle reicht
		var hohe := ids.filter(func(q: String) -> bool: return not _werte(q).is_empty()).size() if sp == 1 else 0; var platz := FELD * M.k - luft * (n - 1); var h := platz / n; var hw := h; if hohe > 0 and h < 84.0 * M.k and n > hohe: hw = 86.0 * M.k; h = (platz - hw * hohe) / (n - hohe)
		var yy := y + KOPF * M.k; var bw := (w - luft * (sp - 1)) / sp
		for i in ids.size():
			var id: String = ids[i]; var t := Befehl.new(id, _name(id), _werte(id)); var hh := hw if not t.werte.is_empty() else h; _pult.add_child(t); t.position = Vector2(x + (i % sp) * (bw + luft), yy).round(); t.size = Vector2(bw, hh).round(); t.los.connect(_klick); _tasten[id] = t; if i % sp == sp - 1: yy += hh + luft
		x += w + 24.0 * M.k
	y += (KOPF + FELD + 18.0) * M.k; _text = LineEdit.new(); _text.max_length = 80; _text.keep_editing_on_text_submit = true; _text.placeholder_text = "Nachricht an alle"; _text.text = alt; _text.add_theme_font_size_override("font_size", g(26)); _text.add_theme_constant_override("minimum_character_width", 0); _pult.add_child(_text); _text.position = Vector2(x0, y); _text.size = Vector2(690.0 * M.k, 52.0 * M.k); _text.text_submitted.connect(func(_x: String) -> void: _senden())
	for s: String in ["normal", "focus"]: var bx := _text.get_theme_stylebox(s).duplicate() as StyleBoxFlat; bx.content_margin_top = 4; bx.content_margin_bottom = 4; bx.bg_color = Stil.NACHT; _text.add_theme_stylebox_override(s, bx)
	var u := B.reihe(roundi(22.0 * M.k)); _pult.add_child(u); u.position = Vector2(x0 + 706.0 * M.k, y); u.size = Vector2(br - 706.0 * M.k, 52.0 * M.k); var se := Feld.new("Senden", "tun", 52.0); se.pressed.connect(_senden); se.set_meta("was", "senden"); u.add_child(se); _antwort = Antwort.new(); u.add_child(_antwort); var ta := B.Taste.new("admin", "Schließen", roundf(32.0 * M.k)); ta.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(ta)
	_lauf = HFlowContainer.new(); _lauf.add_theme_constant_override("h_separation", roundi(10.0 * M.k)); _lauf.add_theme_constant_override("v_separation", roundi(8.0 * M.k)); _lauf.mouse_filter = MOUSE_FILTER_IGNORE; _lauf.reverse_fill = false; add_child(_lauf); _lauf.position = Vector2(x0, 0); _lauf.size.x = br
	_geaendert(); if war != "" and _tasten.has(war): _tasten[war].grab_focus.call_deferred()
## Die Reiter sitzen auf der Oberkante des Pults, rechts
func _reiter(rechts: float) -> void:
	for i in range(SEITEN.size() - 1, -1, -1):
		var r := Feld.new(SEITEN[i][0], "wahl", 50.0); r.an = i == seite; r.set_meta("was", "seite%d" % i); _pult.add_child(r); var w := r.get_combined_minimum_size(); r.size = w; rechts -= w.x; r.position = Vector2(rechts, -w.y).round(); rechts -= 8.0 * M.k
		r.pressed.connect(func() -> void: if seite != i: seite = i; Stil.ton("ui_klick"); _neu.call_deferred())
func _werte(id: String) -> Array:
	var w: Variant = liste.get(id, {}).get("werte"); if not w is Array: return []
	var kz: Array = KURZ_WERT.get(id, []); return w if kz.size() != w.size() else range(w.size()).map(func(i: int) -> Array: return [w[i][0], kz[i]])
func _name(id: String) -> String: return str(KURZ.get("admin_an" if id == "admin" else id, liste.get(id, {}).get("name", id.capitalize())))
func fokus_start() -> Control: return _wer.get_child(0) if _wer.get_child_count() > 0 else null
func auf(_d: Dictionary) -> void:
	if a == null or not a.darf(): _schluss.call_deferred(); return
	if not Stil.ruhig: _pult.offset_transform_enabled = true; _pult.offset_transform_position = Vector2(0, HOCH * M.k); Stil.zug(_pult).tween_property(_pult, "offset_transform_position", Vector2.ZERO, .18)
func _schluss() -> void: if ui and ui.oberster() == self: ui.zurueck()

# ------------------------------------------------------------------ Was der Klick tut
func _klick(b: Befehl, wert: Variant) -> void:
	if b.schalter:
		if not b.kann: b.zeig(false, "Geht nur von Hand"); return
		b.an = not b.an
		if b.an: wahl.aus.erase(b.id)
		else: wahl.aus[b.id] = true
		b.queue_redraw(); _oben_neu(); return
	var id := b.id; if id == "admin": id = "admin_aus" if bool(_einer(ziel).get("admin", false)) else "admin_an"
	if not b.geht: b.zeig(false, _warum(id)); Stil.ton("ui_fehler"); return
	if id == "kick":
		var n := _wen(ziel); ui.frage("%s rauswerfen?" % n, "Danach ist er nicht mehr in deiner Runde.", [["Rauswerfen", "gefahr", func() -> void: _tu(b, id, wert)], ["Doch nicht", "normal", Callable()]]); return
	_tu(b, id, wert)
func _tu(b: Befehl, id: String, wert: Variant) -> void:
	if not is_instance_valid(a): return
	var art := _art(id); var gr: String = a.befehl(id, 0 if art == "alle" else ziel, wert); b.zeig(gr == "", gr); if gr != "": Stil.ton("ui_fehler"); _antwort.sag(gr, false); return
	var w := ""; for q: Array in b.werte: if q[0] == wert: w = " (%s)" % q[1]
	_antwort.sag("%s%s für %s" % [_name(id), w, "alle" if art == "alle" or ziel == 0 else _wen(ziel)] if not id in ["hin", "kick", "admin_an", "admin_aus"] else {hin = "Du bist bei %s", kick = "%s ist draußen", admin_an = "%s ist jetzt Admin", admin_aus = "%s ist kein Admin mehr"}[id] % _wen(ziel), true); _geaendert()
## grund "" = hat geklappt
func _sag(grund: String, gut: String) -> void: _antwort.sag(gut if grund == "" else grund, grund == ""); if grund != "": Stil.ton("ui_fehler")
func _art(id: String) -> String: return "einer" if id == "admin" else str(liste.get(id, {}).get("art", "beide"))
func _einer(nr: int) -> Dictionary:
	for q: Dictionary in _leute(): if q.nr == nr: return q
	return {}
func _leute() -> Array: return a.spieler() if is_instance_valid(a) else []
func _wen(nr: int) -> String: return "dich" if bool(_einer(nr).get("ich", false)) else str(_einer(nr).get("name", "Spieler %d" % nr))
## Warum ein Befehl gerade nicht geht ("" = geht)
func _warum(id: String) -> String:
	if id != "admin" and a.has_method("gibt") and not a.gibt(id): return "Das gibt es noch nicht"
	if _art(id) != "einer": return ""
	if ziel == 0: return "Erst links jemand wählen"
	if id.begins_with("admin") and a.has_method("bin_echt") and not a.bin_echt(): return "Das geht nur mit dem Admin-Code"
	return "Das bist du selbst" if bool(_einer(ziel).get("ich", false)) else ""
func _senden() -> void:
	var t := _text.text.strip_edges(); if t == "": _text.grab_focus(); _antwort.sag("Schreib erst etwas.", false); return
	var gr: String = a.befehl("nachricht", 0, t); if gr == "": _text.clear(); _antwort.sag("Gesendet.", true)
	else: _antwort.sag(gr, false); Stil.ton("ui_fehler")
func blaettern(d: int) -> void:
	var l: Array = [0] + _leute().map(func(q: Dictionary) -> int: return q.nr); setze_ziel(l[posmod(l.find(ziel) + d, l.size())]); Stil.ton("ui_klick")
func setze_ziel(nr: int) -> void:
	ziel = nr; for w: Wer in _wer.get_children(): w.gewaehlt = w.nr == nr; w.queue_redraw()
	_stand()
## Q und E wechseln den Spieler (ui.gd ruft blaettern), im Textfeld schreiben sie. F8 schliesst auch dort
func _input(e: InputEvent) -> void:
	if ui == null or ui.oberster() != self or ui.dialog_offen(): return
	if e is InputEventKey and e.unicode >= 32 and get_viewport().gui_get_focus_owner() is LineEdit: return          # eigene Taste ist ein Buchstabe: im Feld schreibt sie
	if InputMap.has_action("admin") and e.is_action_pressed("admin"): ui.zurueck(); get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ Stand
func _geaendert() -> void:
	if not is_inside_tree() or _pult == null: return
	if a == null or not a.darf(): _schluss.call_deferred(); return
	_wer_neu(); _oben_neu(); _stand()
func _wer_neu() -> void:
	var l := _leute(); var ke := str(l); if ke == _wer_k: return
	_wer_k = ke; var hatte := false; for c: Control in _wer.get_children(): hatte = hatte or c.has_focus()
	B.leeren(_wer); if ziel != 0 and _einer(ziel).is_empty(): ziel = 0
	var h := minf(54.0, (KOPF + FELD) / (l.size() + 1.0)) * M.k; var net := get_tree().get_first_node_in_group("net"); var z := [[0, "Alle", Color.WHITE, ""]]
	for q: Dictionary in l:
		var f := Color.WHITE; if net and net.get("players") is Dictionary and net.players.has(q.nr): f = net.players[q.nr].farbe
		elif q.has("farbe"): f = q.farbe
		z.append([int(q.nr), "Du" if q.get("ich", false) else str(q.name), f, "Admin" if q.get("admin", false) and not q.get("ich", false) else ""])
	for q: Array in z: var w := Wer.new(q[0], q[1], q[2], q[3]); w.custom_minimum_size = Vector2(270.0 * M.k, h); w.gewaehlt = w.nr == ziel; w.pressed.connect(setze_ziel.bind(w.nr)); _wer.add_child(w)
	if hatte: for w: Wer in _wer.get_children(): if w.nr == ziel: w.grab_focus.call_deferred()
func _stand() -> void:
	var l: Array = a.laeuft(); var je := {}
	for q: Dictionary in l:
		var m: Dictionary = je.get_or_add(str(q.id), {rest = 0.0, ziele = [], wert = q.get("wert")}); m.rest = maxf(m.rest, float(q.get("rest", 0.0))); m.ziele.append(int(q.get("ziel", 0)))
	for id: String in _tasten:
		var b: Befehl = _tasten[id]; var geht := _warum(id) == ""; var r: float = je.get(id, {rest = 0.0}).rest; if r > b.ganz or b.rest <= 0.0: b.ganz = maxf(r, float(liste.get(id, {}).get("sek", 1.0)))
		var t := b.titel; if id == "admin": t = KURZ.admin_aus if bool(_einer(ziel).get("admin", false)) and ziel != 0 else KURZ.admin_an
		var sch: bool = liste.get(id, {}).get("show", false) == true; if ceili(r) != ceili(b.rest) or r > 0.0 or geht != b.geht or t != b.titel or b.schalter != auswahl: b.rest = r; b.geht = geht; b.titel = t; b.schalter = auswahl; b.kann = sch; b.an = sch and not wahl.aus.has(id); b.queue_redraw()
	for c: Node in _lauf.get_children(): if c is Lauf and not je.has(c.id): _lauf.remove_child(c); c.queue_free()
	for id: String in je:
		var c: Lauf = null; for q: Node in _lauf.get_children(): if q is Lauf and q.id == id: c = q
		if c == null: c = Lauf.new(id); c.pressed.connect(func() -> void: _sag(a.stopp(id), "%s gestoppt." % _name(id))); _lauf.add_child(c); if _lauf.has_node("alles"): _lauf.move_child(_lauf.get_node("alles"), -1)
		var w := ""; for q: Array in _werte(id): if q[0] == je[id].wert: w = " " + str(q[1])
		var zi: Array = je[id].ziele; c.setze(_name(id) + w + ("" if 0 in zi else ": %s" % ("%d Leute" % zi.size() if zi.size() > 1 else "Du" if bool(_einer(zi[0]).get("ich", false)) else _wen(zi[0]))), je[id].rest)
	var al: Node = _lauf.get_node_or_null("alles")
	if je.size() > 1 and al == null: var f := Feld.new("Alles stoppen", "rot", 44.0, 25.0); f.name = "alles"; f.pressed.connect(func() -> void: _sag(a.stopp(""), "Alles gestoppt.")); _lauf.add_child(f)
	elif je.size() < 2 and al: _lauf.remove_child(al); al.queue_free()
	_lauf.position.y = _pult.position.y - _lauf.get_combined_minimum_size().y - 64.0 * M.k; _lauf.size.y = 0.0
	_oben_zeit()
## Obere Leiste: Show starten, Auswahl treffen oder laufende Show
var _zeit_l: Label
func _oben_neu() -> void:
	var st: Dictionary = a.show_stand(); var ph := str(st.get("phase", "")); if ph == "aus": ph = ""
	var kann := liste.keys().filter(func(q: String) -> bool: return liste[q].get("show", false) == true); var drin := kann.filter(func(q: String) -> bool: return not wahl.aus.has(q)); var ke := "%s|%s|%s|%s|%d" % [ph, auswahl, wahl.minuten, wahl.vorlauf, drin.size()]; if ke == _oben_k: return
	_oben_k = ke; var war := ""; for c: Node in _oben.get_children(): if c is Control and c.has_focus(): war = str(c.get_meta("was", ""))
	B.leeren(_oben); _zeit_l = null
	if auswahl:
		_wort("Was darf in der Show vorkommen?", Stil.TEXT, 30.0); _luft(10); _feld("Alles", "alles", func() -> void: wahl.aus.clear(); _schalter_neu()); _feld("Nichts", "nichts", _nichts); _luft(10); _feld("Fertig, %d gewählt" % drin.size(), "fertig", func() -> void: auswahl = false; _geaendert(), "tun")
	elif ph != "":
		_feld("Show abbrechen" if ph == "vorlauf" else "Show beenden", "ende", func() -> void: _sag(a.show_aus(), "Die Show ist aus."), "rot", 66.0, 32.0); _luft(14); _zeit_l = _wort("", Stil.TEXT, 30.0)
	else:
		var st_b := _feld("Admin Abuse starten", "start", _start, "gelb", 66.0, 38.0); st_b.disabled = drin.is_empty(); st_b.focus_mode = FOCUS_NONE if drin.is_empty() else FOCUS_ALL; _luft(18); _wort("Dauer", Stil.TEXT2, 26.0); for q: Array in DAUER: _feld(q[1], "d%d" % q[0], func() -> void: wahl.minuten = q[0]; _oben_neu()).an = wahl.minuten == q[0]
		_luft(18); _wort("Beginnt in", Stil.TEXT2, 26.0); for q: Array in VORLAUF: _feld(q[1], "v%d" % q[0], func() -> void: wahl.vorlauf = q[0]; _oben_neu()).an = wahl.vorlauf == q[0]
		_luft(18); _wort("Mit dabei", Stil.TEXT2, 26.0); _feld("Alles" if drin.size() == kann.size() else "%d von %d" % [drin.size(), kann.size()], "wahl", func() -> void: auswahl = true; _geaendert())
	if war != "": for c: Node in _oben.get_children(): if c is Control and str(c.get_meta("was", "")) == war: (c as Control).grab_focus.call_deferred()
	_oben_zeit()
func _schalter_neu() -> void:
	for id: String in _tasten: var b: Befehl = _tasten[id]; b.an = b.kann and not wahl.aus.has(id); b.queue_redraw()
	_oben_neu()
func _nichts() -> void:
	for q: String in liste: if liste[q].get("show", false) == true: wahl.aus[q] = true
	_schalter_neu()
func _oben_zeit() -> void:
	if _zeit_l == null: return
	var st: Dictionary = a.show_stand(); var r := float(st.get("rest", 0.0)); var n := float(st.get("naechstes", 0.0)); _zeit_l.text = "Geht los in %s" % Stil.dauer(r) if str(st.get("phase", "")) == "vorlauf" else "Läuft noch %s%s" % [Stil.dauer(r), ". Als Nächstes %s in %d s" % [_name(str(st.get("was", ""))) if liste.has(str(st.get("was", ""))) else "kommt etwas", ceili(n)] if n > 0.0 else ""]
func _start() -> void:
	var l := liste.keys().filter(func(q: String) -> bool: return liste[q].get("show", false) == true and not wahl.aus.has(q)); _sag(a.show_an(float(wahl.minuten), float(wahl.vorlauf), l), "Los geht’s in %s." % Stil.dauer(wahl.vorlauf)); _geaendert()
func _luft(b: float) -> void: _oben.add_child(B.luft(0.0, b * M.k))
func _wort(t: String, f: Color, gr: float) -> Label: var l := Stil.label(t, "satz", f); l.add_theme_font_size_override("font_size", g(gr)); l.size_flags_vertical = SIZE_SHRINK_CENTER; _oben.add_child(l); return l
func _feld(t: String, was: String, tu: Callable, art := "wahl", h := 48.0, gr := 26.0) -> Feld: var f := Feld.new(t, art, h, gr); f.set_meta("was", was); f.size_flags_vertical = SIZE_SHRINK_CENTER; f.pressed.connect(tu); _oben.add_child(f); return f
func _process(dt: float) -> void:
	_t -= dt; if _t > 0.0 or not is_instance_valid(a) or _pult == null: return
	_t = .1; if not a.darf(): _schluss(); return
	_wer_neu(); _oben_neu(); _stand()
