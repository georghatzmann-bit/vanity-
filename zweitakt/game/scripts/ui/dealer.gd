extends "res://scripts/ui/schirm.gd"
## ZWEIRAD-HAENDLER: Mopeds ansehen, vergleichen, Farbe waehlen, Probe fahren, kaufen (auch mit Inzahlungnahme), verkaufen, anmelden.
##   ui.open_dealer()   Daten: {seite = "Neu"|"Gebraucht"|"Verkaufen"|"Anmelden", moped = "schwalbe"}
## Buehne: raum3d.gd "laden" = echte Verkaufshalle (shop/showroom.gd: Kamera faehrt von Podest zu Podest), ohne Welt das Studio. Verkauft wird nur, wovon es ein Modell gibt.
const T2 := preload("res://scripts/ui/teil2.gd")
const Raum := preload("res://scripts/ui/raum3d.gd")
const Papiere := preload("res://scripts/ui/papiere.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const Wirt := preload("res://scripts/jobs/wirtschaft.gd")          ## Neupreise nur von hier: Im Katalog kostet die S51 nichts
const SEITEN := ["Neu", "Gebraucht", "Verkaufen", "Anmelden"]
const FARBEN := [["#7a1f1c", "Kirschrot"], ["#c75a1c", "Orange"], ["#e2a72c", "Rapsgelb"], ["#efe9da", "Pastellweiß"], ["#2f6b3c", "Billardgrün"], ["#5d6b3a", "Olivgrün"], ["#8fb7c9", "Pastellblau"], ["#3c6e9e", "Atlantikblau"], ["#1f4f9c", "Olympiablau"], ["#8a5a35", "Saharabraun"], ["#b9bcc0", "Silber"], ["#151515", "Schwarz"]]
const WERTE := [["ps", "Leistung", "PS", 1, 1, 8.0, .05], ["nm", "Drehmoment", "Nm", 1, 1, 9.0, .05], ["vmax", "Spitze", "km/h", 0, 1, 90.0, .5], ["gewicht", "Gewicht", "kg", 1, -1, 110.0, .05], ["wendig", "Wendigkeit", "%", 0, 1, 1.5, .005], ["komfort", "Bequemlichkeit", "%", 0, 1, 1.6, .005]]
var seite := "Neu"; var moped := ""; var farbe := ""; var tausch := ""; var raum: Node3D; var eco: Node; var jobs: Node
var _reiter: B.Reiter; var _l: B.Glas; var _r: B.Glas; var _lk: VBoxContainer; var _ll: VBoxContainer; var _rr: ScrollContainer; var _rv: VBoxContainer; var _ru: VBoxContainer; var _farben: B.Glas; var _fr: GridContainer; var _fn: Label; var _text: Label; var _mt := 0.0; var _ziel: Control; var _neu := true; var _wagen := {}; var _vt := 0.0
var _blatt := Callable(); var _bt := 0          ## Datenblatt, das beim Oeffnen erst zwei Bilder spaeter gebaut wird: alles auf einmal hielte das Bild an

static func _da(id: String) -> bool: return ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id)
## alle Katalog-Mopeds mit Modell, billigstes zuerst. Im Mehrspieler fehlen die, die es nur alleine gibt (Game.kaufbar)
static func sortiment() -> Array:
	var l: Array = (Game.catalog.get("bikes", {}) as Dictionary).keys().filter(func(i: String) -> bool: return _da(i) and (Game.kaufbar(i) or Game.state.bikes.has(i))); l.sort_custom(func(x: String, y: String) -> bool: return Wirt.moped_neu(x) < Wirt.moped_neu(y)); return l
## Angebot des Tages: {id, preis, prozent} oder {}
static func angebot() -> Dictionary:
	var l := sortiment().filter(func(i: String) -> bool: return not Game.state.bikes.has(i)); if l.is_empty(): return {}
	var h := absi(hash(["angebot", Zul.tag()])); var id: String = l[h % l.size()]; var p := 8 + (h / 7) % 11; return {id = id, preis = int(roundf(Wirt.moped_neu(id) * (100 - p) / 1000.0)) * 10, prozent = p}
static func preis(id: String) -> int: var a := angebot(); return int(a.preis) if a.get("id", "") == id else int(Wirt.moped_neu(id))
## Drei Gebrauchte am Tag: {id, preis, zustand, farbe, km, text}
static func gebrauchte() -> Array:
	var o := []; var l := sortiment().filter(func(i: String) -> bool: return not Game.state.bikes.has(i)); var r := RandomNumberGenerator.new(); r.seed = hash(["gebraucht", Zul.tag()])
	while o.size() < 3 and not l.is_empty():
		var id: String = l.pop_at(r.randi() % l.size()); var z := r.randf_range(.42, .84); var f: Array = FARBEN[r.randi() % FARBEN.size()]
		o.append({id = id, zustand = z, preis = int(roundf(Wirt.moped_neu(id) * (.34 + z * .42) / 10.0)) * 10, farbe = f[0], farbname = f[1], km = r.randi_range(9, 68) * 1000 + r.randi_range(0, 999), text = ["Stand zehn Jahre in einer Scheune.", "Aus erster Hand, vom Opa.", "Läuft. Zieht etwas nach links.", "Der Vorbesitzer fährt jetzt Fahrrad. Nicht freiwillig.", "Springt an, manchmal erst beim dritten Mal."][r.randi() % 5]})
	return o

func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Wählen"], ["ui_cancel", "Zurück"], ["blaettern", "Bereich"]]
func bauen() -> void:
	add_child(T2.Saum.new())
	eco = get_tree().get_first_node_in_group("economy"); jobs = get_tree().get_first_node_in_group("jobs"); kopf("Zweirad-Händler", "", true); _reiter = B.Reiter.new(SEITEN, 24); _reiter.gewechselt.connect(func(i: int) -> void: _seite(SEITEN[i])); inhalt.add_child(_reiter); var r := B.reihe(24); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r)
	_l = B.Glas.new(18); _l.custom_minimum_size.x = 452; r.add_child(_l); var lv := B.spalte(12); _l.add_child(lv); _lk = B.spalte(2); lv.add_child(_lk); var lr := B.rolle(); lv.add_child(lr); var lm := B.rand(0, 2, 10, 6); lm.size_flags_horizontal = SIZE_EXPAND_FILL; lr.add_child(lm); _ll = B.spalte(8); lm.add_child(_ll)
	var m := B.spalte(12); m.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(m); m.add_child(B.fuell()); _text = Stil.label("", "kopf2", Stil.TEXT, true); _text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _text.add_theme_constant_override("outline_size", 8); _text.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7)); m.add_child(_text)
	_farben = B.Glas.new(12); _farben.size_flags_horizontal = SIZE_SHRINK_CENTER; m.add_child(_farben); var fv := B.spalte(6); _farben.add_child(fv); _fn = Stil.label("", "leise", Stil.TEXT); _fn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; fv.add_child(_fn); _fr = GridContainer.new(); _fr.columns = 6; _fr.add_theme_constant_override("h_separation", 2); _fr.add_theme_constant_override("v_separation", 2); fv.add_child(_fr)
	for f: Array in FARBEN: var k := T2.Farbfeld.new(Color(f[0]), f[1], 42); k.pressed.connect(_farbe.bind(f[0], f[1])); k.focus_entered.connect(func() -> void: _fn.text = f[1]); _fr.add_child(k)
	_r = B.Glas.new(22); _r.custom_minimum_size.x = 520; r.add_child(_r); var rv := B.spalte(14); _r.add_child(rv); _rr = B.rolle(); rv.add_child(_rr); var rm := B.rand(0, 0, 10, 0); rm.size_flags_horizontal = SIZE_EXPAND_FILL; _rr.add_child(rm); _rv = B.spalte(10); rm.add_child(_rv); _ru = B.spalte(10); rv.add_child(_ru); _rv.child_entered_tree.connect(_fest.bind(464.0)); _ru.child_entered_tree.connect(_fest.bind(474.0)); _ll.child_entered_tree.connect(_fest.bind(404.0))
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func auf(d: Dictionary) -> void:
	raum = Raum.new(); raum.auf(self, "laden"); move_child(raum, 0); raum.versatz = Vector2(-.02, .06); var l := sortiment(); moped = str(d.get("moped", "")); if not moped in l: moped = ""
	if raum.laden and raum.laden.has_method("angebot"): var a := angebot(); if not a.is_empty(): raum.laden.angebot(a.id, a.preis)
	var i := SEITEN.find(d.get("seite", "Neu")); if i > 0: _reiter.setze(i, false)
	_seite(SEITEN[maxi(i, 0)]); if raum.laden: raum.uebersicht()
	Stil.herein(_l, Vector2(-40, 0), .05); Stil.herein(_r, Vector2(40, 0), .1); Stil.herein(_reiter, Vector2(0, -10), .02)
func zu() -> void: if raum: raum.zu(); raum = null
func wieder() -> void: _seite(seite)
func blaettern(d: int) -> void: _reiter.blaettern(d)
func fokus_start() -> Control:
	for p in _ll.get_children(): if p is T2.Posten and p.schluessel != "" and p.schluessel == moped: return p
	var c := erster(_ll); return c if c else erster(_r)
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05)
	if _mt > 0.0: _mt -= dt; if _mt <= 0.0: var t := Stil.zug(_text, .3); t.tween_property(_text, "modulate:a", 0.0, .3)
	if _blatt.is_valid(): _bt -= 1; if _bt <= 0: _blatt.call()
	if _vt > 0.0 and raum: _vt -= dt; if _vt <= 0.0: raum.moped(_wagen.id, _wagen.cfg)
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
func _melde(t: String, ton := "") -> void: _text.text = t; _text.modulate.a = 1.0; _mt = 6.0; if ton != "": Stil.ton(ton)
func _geld_da() -> int: return int(Game.state.get("money", 0))
func _name(id: String) -> String: return str(Game.catalog.bikes[id].name)
func _kurz(id: String) -> String: return _name(id).trim_prefix("Simson ").trim_prefix("Peugeot ").trim_prefix("Kawasaki ")      # ohne Marke, wenn der Platz knapp ist
func _knopf(ziel: Node, t: String, art: String, tu: Callable, sym := "", pr := "") -> B.Knopf: var k := B.Knopf.new(t, art, sym); k.preis = pr; k.messen(); k.size_flags_horizontal = SIZE_EXPAND_FILL; k.pressed.connect(tu); ziel.add_child(k); return k
func _posten(sym: String, t: String, u := "", re := "") -> T2.Posten: var p := T2.Posten.new(sym, t, u, re, 68); _ll.add_child(p); return p
func _titel(t: String, u: String) -> void: _lk.add_child(Stil.label(t, "kopf")); var h := Stil.label(u, "hinweis", null, true); h.custom_minimum_size.x = 414; _lk.add_child(h)
func _nach_rechts() -> void: var f := erster(_ru); if f: f.grab_focus()
func _stelle_hin(id: String, cfg: Dictionary, sofort := false) -> void: _wagen = {id = id, cfg = cfg}; _vt = .001 if sofort else .16
func _seite(n: String) -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo); seite = n; _blatt = Callable(); for v: Node in [_lk, _ll, _rv, _ru]: B.leeren(v)
	_farben.visible = n == "Neu"; _rr.scroll_vertical = 0
	match n:
		"Neu": _s_neu()
		"Gebraucht": _s_gebraucht()
		"Verkaufen": _s_verkaufen()
		"Anmelden": _s_anmelden()
	if war and not _neu: _ziel = fokus_start()
	_neu = false

# ------------------------------------------------------------------ Neue Mopeds
func _s_neu() -> void:
	_titel("Im Laden", "Alle frisch gemacht."); var l := sortiment(); var a := angebot(); var erst := moped if moped in l else ""
	for id: String in l:
		var b: Dictionary = Game.catalog.bikes[id]; var hat: bool = Game.state.bikes.has(id); var pr := int(a.preis) if a.get("id", "") == id else int(Wirt.moped_neu(id)); var p := _posten("moped", b.name if str(b.name).length() < 21 else _kurz(id), "%s PS · %d km/h" % [Stil.komma(float(b.daten.ps)), int(b.daten.vmax)], Stil.geld(pr) if not hat else ""); p.schluessel = id; p.an = hat; p.rechts_farbe = Stil.AKZENT if _geld_da() >= pr else Stil.TEXT2
		if hat: p.marke = "Gehört dir"
		elif a.get("id", "") == id: p.marke = "Heute −%d %%" % a.prozent; p.marke_farbe = Stil.gut(); p.titel = _kurz(id)          # neben Schild und Preis ist wenig Platz
		p.focus_entered.connect(_zeige.bind(id)); p.pressed.connect(_nach_rechts)
		if erst == "" and not hat: erst = id
	if erst == "" and not l.is_empty(): erst = l[0]
	if l.size() < 3: _ll.add_child(Stil.label("Mehr steht heute nicht im Laden. Wracks und Scheunenfunde gibt es im Handy unter Markt.", "hinweis", null, true))
	moped = ""; if erst != "": _zeige(erst)
func _zeige(id: String) -> void:
	if moped == id: return
	moped = id; farbe = str(Game.catalog.bikes[id].colors.lack); tausch = ""; var c := Game.stock_config(id); if Game.state.bikes.has(id): c = Game.state.bikes[id]; farbe = str(c.colors.get("lack", farbe))
	_farben.visible = not Game.state.bikes.has(id); _farbe_an(); _stelle_hin(id, c)
	if _neu: _blatt = _datenblatt.bind(id, c, {}); _bt = 3
	else: _datenblatt(id, c, {})
func _farbe_an() -> void:
	var n := "Serienfarbe"; for k: T2.Farbfeld in _fr.get_children(): k.an = k.farbe.is_equal_approx(Color(farbe)); k.queue_redraw(); if k.an: n = k.titel
	_fn.text = n
func _farbe(h: String, n: String) -> void:
	farbe = h; _farbe_an(); _fn.text = n; Stil.ton("spraydose"); var c := Game.stock_config(moped); c.colors.lack = h
	if raum.laden: raum.moped(moped, c)
	else: raum.farben(c.colors)
func _datenblatt(id: String, c: Dictionary, g: Dictionary) -> void:
	_blatt = Callable(); B.leeren(_rv); B.leeren(_ru); _rr.scroll_vertical = 0; var b: Dictionary = Game.catalog.bikes[id]; var hat: bool = Game.state.bikes.has(id); _rv.add_child(Stil.label(b.name, "titel2")); _rv.add_child(Stil.label(b.desc if g.is_empty() else "„%s“" % g.text, "text", Stil.TEXT2, true))
	if not g.is_empty(): _rv.add_child(T2.zeile("Kilometer", Stil.tausender(int(g.km)) + " km")); _rv.add_child(T2.zeile("Zustand", "%d %%" % roundi(g.zustand * 100), Stil.status(g.zustand))); _rv.add_child(T2.zeile("Farbe", g.farbname))
	_rv.add_child(T2.zeile("Gebaut", str(b.daten.bauzeit), null, "leise")); _rv.add_child(T2.zeile("Motor", str(b.daten.motor).get_slice(",", 0) + "," + str(b.daten.motor).get_slice(",", 1), null, "leise")); _rv.add_child(T2.zeile("Gänge und Reifen", ("%d Gänge" % int(b.daten.gaenge) if int(b.daten.gaenge) > 0 else ("Automatik" if Game.stufenlos(id) else "Ohne Gänge")) + ", " + str(b.daten.reifen), null, "leise")); _rv.add_child(B.trenner())
	var ich := str(Game.state.current); _rv.add_child(Stil.label("%s im Vergleich" % ("Serie" if ich == id else "Deine " + _name(ich)), "hinweis")); var x := Dyno.stats(Game.state.bikes[ich] if ich != id else Game.stock_config(id)); var y := Dyno.stats(c)
	for k: Array in WERTE: var w := T2.Wert.new(k[1]); w.custom_minimum_size.y = 36; _rv.add_child(w); var u := float(y[k[0]]) - float(x[k[0]]); var f := 100.0 if k[2] == "%" else 1.0; w.balken.umgekehrt = k[4] < 0; w.setze(x[k[0]] / k[5], y[k[0]] / k[5], _wt(k, x[k[0]] * f), _wt(k, y[k[0]] * f), 0 if absf(u) < k[6] else int(signf(u)) * k[4])
	for t: String in b.plus: _rv.add_child(T2.punkt("haken", t, Stil.gut(), "leise"))
	for t: String in b.minus: _rv.add_child(T2.punkt("minus", t, Stil.TEXT3, "leise"))
	if hat: _ru.add_child(T2.punkt("haken", "Steht schon in deiner Garage.", Stil.AKZENT)); _knopf(_ru, "Hinfahren und umbauen", "normal", func() -> void: if Game.fuss == null or Game.fuss.mit_moped(): ui.oeffne("garage", {moped = id}), "werkzeug"); return
	_kasse(id, g)
static func _wt(k: Array, x: float) -> String: return (Stil.komma(x, k[3]) if k[3] > 0 else str(roundi(x))) + " " + k[2]
func _tauschwert() -> int: return int(jobs.markt.preis_moped(tausch) * .92) if tausch != "" and not Game.ist_original(tausch) and jobs and jobs.get("markt") else 0
func _kasse(id: String, g: Dictionary) -> void:
	B.leeren(_ru); var k := (int(g.preis) if not g.is_empty() else preis(id)); var w := _tauschwert(); var rest := maxi(0, k - w); var fehlt := rest - _geld_da(); var a := _knopf(_ru, "Kaufen", "haupt", _kaufen.bind(id, g), "schluessel", Stil.geld(rest)); a.disabled = fehlt > 0
	var l: Array = (Game.state.bikes as Dictionary).keys(); if jobs and jobs.get("markt"):
		var opt := [["", "Nichts"]]; for m: String in l: if not Game.ist_original(m): opt.append([m, "%s, %s" % [_name(m), Stil.geld(int(jobs.markt.preis_moped(m) * .92))]])
		var t := B.auswahl("In Zahlung geben", "", tausch, opt, func(m: String) -> void: tausch = m; _kasse_spaeter.call_deferred(id, g)); t.custom_minimum_size = Vector2(300, 60); _ru.add_child(t)
	var p := _probe(); var grund: String = str(p.geht(id)) if p else "Probefahrten gibt es nur im laufenden Spiel."; var q := _knopf(_ru, "Probefahrt, 2 Minuten", "normal", _fahren.bind(id), "los"); q.disabled = grund != "" or not g.is_empty()
	if fehlt > 0: _ru.add_child(Stil.label("Dir fehlen %s." % Stil.geld(fehlt), "hinweis", Stil.WARNUNG, true))
	elif w > k: _ru.add_child(Stil.label("Du bekommst %s raus." % Stil.geld(w - k), "hinweis", Stil.gut(), true))
	elif grund != "" and g.is_empty(): _ru.add_child(Stil.label(grund, "hinweis", null, true))
func _kasse_spaeter(id: String, g: Dictionary) -> void: _kasse(id, g); for c in _ru.get_children(): if c is B.Zeile: _ziel = c
func _probe() -> Node: var n := get_tree().get_first_node_in_group("probefahrt"); return n if n and n.has_method("geht") else (raum.laden.probe if raum and raum.laden and raum.laden.get("probe") else null)
func _fahren(id: String) -> void:
	var p := _probe(); if p == null: return
	ui.schliesse_alle(); p.start(id)
func _kaufen(id: String, g: Dictionary) -> void:
	var k := int(g.preis) if not g.is_empty() else preis(id); var w := _tauschwert(); var f := {lack = farbe if g.is_empty() else g.farbe}; var t := tausch
	ui.frage("%s kaufen?" % _name(id), "%s%s. Danach musst du es anmelden, wenn du legal fahren willst." % [Stil.geld(maxi(0, k - w)), "" if t == "" else ", dafür behält der Händler deine " + _name(t)], [["Kaufen", "haupt", _gekauft.bind(id, k, w, f, t, g)], ["Noch überlegen", "normal", Callable()]])
func _gekauft(id: String, k: int, w: int, f: Dictionary, t: String, g: Dictionary) -> void:
	if t != "" and Game.ist_original(t): _melde("Dein Original nimmt dir kein Händler ab.", "ui_fehler"); return
	if not eco.moped_kaufen(id, f, maxi(0, k - w)): _melde(eco.letzter_grund, "ui_fehler"); return
	if w > k: jobs.konto.buche(w - k, "Inzahlungnahme: " + _name(t), "markt")
	if not g.is_empty() and jobs and jobs.get("markt"): jobs.markt.fach().zustand["moped/" + id] = g.zustand
	if t != "":
		if str(Game.state.current) == t: eco.wechseln(id)
		Game.state.bikes.erase(t); Game.state.owned.erase(t); if Game.state.get("looks") is Dictionary: Game.state.looks.erase(t)
		if jobs and jobs.get("markt"): for q: String in jobs.markt.fach().zustand.keys(): if q.begins_with(t + "/") or q == "moped/" + t: jobs.markt.fach().zustand.erase(q)
	else: eco.wechseln(id)
	Game.save(); tausch = ""; _melde("Die %s gehört jetzt dir." % _name(id), "kasse"); moped = id; _reiter.setze(3, false); _seite("Anmelden")

# ------------------------------------------------------------------ Gebrauchte
func _s_gebraucht() -> void:
	_titel("Hinterm Laden", "Günstiger, aber gebraucht. Jeden Tag stehen andere hier."); var l := gebrauchte()
	if l.is_empty(): _ll.add_child(Stil.label("Heute steht hier nichts, was du nicht schon hast. Wracks und Scheunenfunde gibt es im Handy unter Markt.", "text", Stil.TEXT2, true)); _knopf(_ll, "Markt im Handy öffnen", "normal", func() -> void: ui.open_phone("markt"), "handy"); var ich := str(Game.state.current); _stelle_hin(ich, Game.state.bikes[ich]); _rv.add_child(Stil.label("Tipp vom Händler", "titel2")); _rv.add_child(Stil.label("Schau dir den Zustand an, bevor du kaufst.", "text", Stil.TEXT2, true)); return
	for g: Dictionary in l: var p := _posten("", _name(g.id), "%s · %s km" % [g.farbname, Stil.tausender(int(g.km))], Stil.geld(int(g.preis))); p.farbe = Color(g.farbe); p.marke = "%d %%" % roundi(g.zustand * 100); p.marke_farbe = Stil.status(g.zustand); p.focus_entered.connect(_gebraucht.bind(g)); p.pressed.connect(_nach_rechts)
	_gebraucht(l[0])
func _gebraucht(g: Dictionary) -> void:
	if moped == "g:" + str(g.id): return
	moped = "g:" + str(g.id); tausch = ""; var c := Game.stock_config(g.id); c.colors.lack = g.farbe; _stelle_hin(g.id, c); _datenblatt(g.id, c, g)

# ------------------------------------------------------------------ Verkaufen und Anmelden
func _s_verkaufen() -> void:
	_titel("Deine Mopeds", "Der Händler zahlt bar. Eingebaute Tuning-Teile zählen mit.")
	for id: String in Game.state.bikes:
		var p := _posten("moped", _name(id), Papiere.kurz(id)[0], Stil.geld(_wert(id))); p.schluessel = id; p.unter_farbe = Papiere.kurz(id)[1]; p.an = id == str(Game.state.current); if p.an: p.marke = "Fährst du"
		p.focus_entered.connect(_verkauf.bind(id)); p.pressed.connect(_nach_rechts)
	_verkauf(str(Game.state.current))
func _wert(id: String) -> int: return int(jobs.markt.preis_moped(id)) if jobs and jobs.get("markt") else 0
func _verkauf(id: String) -> void:
	B.leeren(_rv); B.leeren(_ru); moped = id; _stelle_hin(id, Game.state.bikes[id]); _rv.add_child(Stil.label(_name(id), "titel2")); var st := Dyno.stats(Game.state.bikes[id]); _rv.add_child(T2.zeile("Leistung", Stil.komma(st.ps) + " PS")); _rv.add_child(T2.zeile("Spitze", "%d km/h" % roundi(st.vmax))); _rv.add_child(T2.zeile("Eigene Teile", str((Game.state.owned.get(id, {}) as Dictionary).size()))); _rv.add_child(B.trenner()); _rv.add_child(T2.zeile("Der Händler zahlt", Stil.geld(_wert(id)), Stil.AKZENT)); _rv.add_child(Stil.label("Weg ist weg: Teile, Looks und Papiere gehen mit.", "hinweis", null, true))
	var letzte: bool = Game.state.bikes.size() < 2; var drauf := id == str(Game.state.current); var orig: bool = Game.ist_original(id); var a := _knopf(_ru, "Verkaufen", "gefahr", func() -> void: ui.frage("%s verkaufen?" % _name(id), "Du bekommst %s. Das lässt sich nicht rückgängig machen." % Stil.geld(_wert(id)), [["Verkaufen", "gefahr", func() -> void: _melde("Verkauft." if jobs.markt.sell_bike(id) else "Das ging nicht.", "kasse"); _seite("Verkaufen")], ["Behalten", "normal", Callable()]]), "geld", Stil.geld(_wert(id))); a.disabled = letzte or drauf or orig
	if orig: _ru.add_child(Stil.label("Original von %s. Davon gibt es nur eins, das kauft kein Händler." % Game.original_von(id), "hinweis", null, true))
	elif letzte or drauf: _ru.add_child(Stil.label("Das ist dein letztes Moped. Zu Fuß ist auch keine Lösung." if letzte else "Damit bist du gerade unterwegs. Nimm in der Werkstatt erst ein anderes.", "hinweis", Stil.WARNUNG, true))
	_knopf(_ru, "Lieber umbauen", "normal", func() -> void: if Game.fuss == null or Game.fuss.mit_moped(): ui.oeffne("garage", {moped = id}), "werkzeug")
func _s_anmelden() -> void:
	_titel("Anmelden", "Der Händler hat Schilder da. Kostet so viel wie im Rathaus."); var erst := moped if Game.state.bikes.has(moped) else str(Game.state.current)
	for id: String in Game.state.bikes: var q := Papiere.kurz(id); var p := _posten("moped", _name(id), q[0]); p.unter_farbe = q[1]; p.schluessel = id; p.focus_entered.connect(_papier.bind(id)); p.pressed.connect(_nach_rechts)
	moped = ""; _papier(erst)
func _papier(id: String) -> void:
	if moped == id: return
	moped = id; _stelle_hin(id, Game.state.bikes[id]); B.leeren(_rv); B.leeren(_ru); _rr.scroll_vertical = 0; Papiere.oben(_rv, id, false); Papiere.unten(_ru, id, "haendler", func(t: String) -> void: _melde(t); _seite("Anmelden"))
