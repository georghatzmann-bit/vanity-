extends "res://scripts/ui/schirm.gd"
## ZWEIRAD-HAENDLER: Mopeds ansehen, vergleichen, Farbe waehlen, Probe fahren, kaufen (auch mit Inzahlungnahme), verkaufen, anmelden.
## Aufbau: links die feste Spalte (vier Bereiche, darunter die Mopeds), in der Mitte steht das Moped, rechts die Tafel mit Werten und dem, was man tun kann. Beide Kanten laufen gleich schraeg.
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
const WERTE := [["ps", "Leistung", "PS", 1, 1, 34.0], ["vmax", "Spitze", "km/h", 0, 1, 115.0], ["gewicht", "Gewicht", "kg", 0, -1, 160.0], ["nm", "Drehmoment", "Nm", 1, 1, 30.0], ["wendig", "Wendigkeit", "%", 0, 1, 1.5], ["komfort", "Bequemlichkeit", "%", 0, 1, 1.6]]          ## die ersten drei immer, der Rest unter "Mehr Daten"
var seite := "Neu"; var moped := ""; var farbe := ""; var tausch := ""; var raum: Node3D; var eco: Node; var jobs: Node
var _reiter: B.Reiter; var _tafel: Tafel; var _ll: VBoxContainer; var _rr: ScrollContainer; var _rv: VBoxContainer; var _ru: VBoxContainer; var _rm: VBoxContainer; var _farben: Control; var _fr: GridContainer; var _fn: Label; var _text: Label; var _mt := 0.0; var _ziel: Control; var _neu := true; var _wagen := {}; var _vt := 0.0; var _mehr := false
var _blatt := Callable(); var _bt := 0          ## Datenblatt, das beim Oeffnen erst zwei Bilder spaeter gebaut wird: alles auf einmal hielte das Bild an

static func _da(id: String) -> bool: return load("res://scripts/bike/fahrzeug.gd").datei(id) != ""
## alle Katalog-Mopeds mit Modell, billigstes zuerst. Online fehlen die, die es nur alleine gibt (Game.kaufbar)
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

## Tafel rechts: Russ bis zum Bildrand, die linke Kante laeuft genauso schraeg wie die Spalte links
class Tafel extends Control:
	var breit := 560.0
	func _init() -> void: set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE; resized.connect(queue_redraw)
	func _draw() -> void: var x := size.x - breit; draw_colored_polygon(PackedVector2Array([Vector2(x, -2), Vector2(size.x + 2, -2), size + Vector2(2, 2), Vector2(x - size.y * Stil.SCHRAEGE, size.y + 2)]), Stil.RUSS)
const LINKS := 680.0; const RECHTS := 460.0          ## Breite der Spalte und des Inhalts rechts

func _init() -> void: super(); vorhang = -1.0; sp_breit = 9000.0
func hinweise() -> Array: return [["ui_accept", "Wählen"], ["blaettern", "Bereich"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	eco = get_tree().get_first_node_in_group("economy"); jobs = get_tree().get_first_node_in_group("jobs"); _tafel = Tafel.new(); _tafel.breit = RECHTS + RAND + 36.0; add_child(_tafel); spaltenbild("Händler", LINKS); _fuss_bild = false
	if not Game.state.is_empty(): _geld = Stil.label("", "liste"); _geld.add_theme_font_size_override("font_size", 34); sp_zeilen.add_child(_geld); Events.money_changed.connect(_geld_neu); _geld_neu(_geld_da(), 0)
	sp_zeilen.add_child(B.luft(16)); _reiter = B.Reiter.new(SEITEN, 22); _reiter.tasten = false; _reiter.neu(); _reiter.gewechselt.connect(func(i: int) -> void: _seite(SEITEN[i])); sp_zeilen.add_child(_reiter); sp_zeilen.add_child(B.luft(18)); sp_zeilen.size_flags_vertical = SIZE_EXPAND_FILL; _sp_links.get_child(sp_zeilen.get_index() + 1).visible = false
	# Die Rollflaeche faengt am Bildrand an, sonst schneidet sie den hellen Balken links ab
	var lr := B.rolle(); lr.size_flags_vertical = SIZE_EXPAND_FILL; var lh := B.rand(-RAND, 0, 0, 0); lh.size_flags_vertical = SIZE_EXPAND_FILL; sp_zeilen.add_child(lh); lh.add_child(lr); lr.get_v_scroll_bar().value_changed.connect(func(_x: float) -> void: for z in _ll.get_children(): if z is CanvasItem: z.queue_redraw())
	var lm := B.rand(RAND, 0, 0, 6); lm.size_flags_horizontal = SIZE_EXPAND_FILL; lr.add_child(lm); _ll = B.spalte(0); lm.add_child(_ll); _ll.child_entered_tree.connect(_fest.bind(400.0))
	var rv := B.spalte(12); rv.custom_minimum_size.x = RECHTS; rv.size_flags_horizontal = SIZE_SHRINK_END; rv.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(rv); _rr = B.rolle(); _rr.size_flags_vertical = SIZE_EXPAND_FILL; var rh := B.rand(-18, 0, 0, 0); rh.size_flags_vertical = SIZE_EXPAND_FILL; rv.add_child(rh); rh.add_child(_rr); var rm := B.rand(18, 0, 14, 0); rm.size_flags_horizontal = SIZE_EXPAND_FILL; _rr.add_child(rm); var ri := B.spalte(12); rm.add_child(ri); _rv = B.spalte(10); ri.add_child(_rv)
	_farben = B.spalte(6); ri.add_child(_farben); _farben.add_child(B.luft(6)); _fn = Stil.label("", "satz"); _farben.add_child(_fn); _fr = GridContainer.new(); _fr.columns = 12; _fr.add_theme_constant_override("h_separation", 2); _fr.add_theme_constant_override("v_separation", 8); _farben.add_child(_fr)
	for f: Array in FARBEN: var k := T2.Farbfeld.new(Color(f[0]), f[1], 50); k.custom_minimum_size = Vector2(35, 46); k.pressed.connect(_farbe.bind(f[0], f[1])); k.focus_entered.connect(func() -> void: _fn.text = "Farbe: " + f[1]); _fr.add_child(k)
	_rm = B.spalte(10); ri.add_child(_rm); _rm.child_entered_tree.connect(_fest.bind(RECHTS - 18.0))
	_text = Stil.label("", "satz", null, true); _text.custom_minimum_size.x = RECHTS; _text.visible = false; rv.add_child(_text); _ru = B.spalte(0); rv.add_child(_ru); _rv.child_entered_tree.connect(_fest.bind(RECHTS - 18.0)); _ru.child_entered_tree.connect(_fest.bind(RECHTS))
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = "Du hast %s" % Stil.geld(w)
## Das Moped steht in der Mitte zwischen den beiden Kanten
func _passe() -> void:
	super(); if raum == null: return
	var li := LINKS - size.y * .55 * Stil.SCHRAEGE; var re := size.x - _tafel.breit - size.y * .55 * Stil.SCHRAEGE; raum.versatz = Vector2((li + re) / size.x - 1.0, .04); raum.weite = clampf(size.x / maxf(re - li, 200.0) * .5, 1.0, 1.7)
	if raum.kam and raum.laden: raum.kam.fov = clampf(raum.laden.SICHT * raum.weite, 20.0, 62.0); raum.kam.h_offset = -raum.versatz.x * tan(deg_to_rad(raum.kam.fov) * .5) * size.x / size.y * 3.4
static func _fest(n: Node, b: float) -> void:
	if n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF: n.custom_minimum_size.x = b
	elif n is HBoxContainer: for c in n.get_children(): if c is Label and c.autowrap_mode != TextServer.AUTOWRAP_OFF: c.custom_minimum_size.x = b - 34.0
func auf(d: Dictionary) -> void:
	raum = Raum.new(); raum.auf(self, "laden"); move_child(raum, 0); _passe(); var l := sortiment(); moped = str(d.get("moped", "")); if not moped in l: moped = ""
	if raum.laden and raum.laden.has_method("angebot"): var a := angebot(); if not a.is_empty(): raum.laden.angebot(a.id, a.preis)
	var i := SEITEN.find(d.get("seite", "Neu")); if i > 0: _reiter.setze(i, false)
	_seite(SEITEN[maxi(i, 0)]); if raum.laden: raum.uebersicht()
	Stil.herein(_sp_links, Vector2(-40, 0)); Stil.herein(inhalt, Vector2(40, 0), .04)
func zu() -> void: if raum: raum.zu(); raum = null
func wieder() -> void: _seite(seite)
func blaettern(d: int) -> void: _reiter.blaettern(d)
func fokus_start() -> Control:
	for p in _ll.get_children(): if p.get_meta("wer", "") == moped and moped != "": return p
	var c := erster(_ll); return c if c else erster(inhalt)
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .05)
	if _mt > 0.0: _mt -= dt; if _mt <= 0.0: _text.visible = false
	if _blatt.is_valid(): _bt -= 1; if _bt <= 0: _blatt.call()
	if _vt > 0.0 and raum: _vt -= dt; if _vt <= 0.0: raum.moped(_wagen.id, _wagen.cfg)
	if _ziel != null:
		if is_instance_valid(_ziel) and _ziel.is_visible_in_tree(): _ziel.grab_focus()
		_ziel = null
func _melde(t: String, ton := "") -> void: _text.text = t; _text.visible = t != ""; _mt = 6.0; if ton != "": Stil.ton(ton)
func _geld_da() -> int: return int(Game.state.get("money", 0))
func _name(id: String) -> String: return str(Game.catalog.bikes[id].name)
func _kurz(id: String) -> String: return _name(id).trim_prefix("Simson ").trim_prefix("Peugeot ").trim_prefix("Kawasaki ")      # ohne Marke, wenn der Platz knapp ist
## Zeile unten rechts: was man tun kann, mit Preis. zu = geht gerade nicht (der Grund steht als Satz darunter)
func _tu(t: String, tu: Callable, pr := "", g := 32, zu_ := false) -> B.Listenzeile:
	var k := B.Listenzeile.new(t, pr, g); k.x_links = 18.0; k.rand = 16.0; if zu_: k.sperre("zu")
	k.pressed.connect(tu); _ru.add_child(k); return k
## Zeile in der Liste links
func _posten(id: String, t: String, re := "", marke := "") -> B.Listenzeile: var p := B.Listenzeile.new(t, re, 30); p.x_links = RAND; p.spalte = spalte; p.marke = marke; p.set_meta("wer", id); _ll.add_child(p); return p
func _satz(z: Node, t: String, f: Variant = null, art := "satz_leise") -> void: var l := Stil.label(t, art, f, true); z.add_child(l); if z == _ll: l.size_flags_horizontal = SIZE_SHRINK_BEGIN
func _nach_rechts() -> void: var f := erster(_ru); if f: f.grab_focus()
func _stelle_hin(id: String, cfg: Dictionary, sofort := false) -> void: _wagen = {id = id, cfg = cfg}; _vt = .001 if sofort else .16
func _seite(n: String) -> void:
	var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null; var war := fo == null or is_ancestor_of(fo); seite = n; _blatt = Callable(); for v: Node in [_ll, _rv, _rm, _ru]: B.leeren(v)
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
	var l := sortiment(); var a := angebot(); var erst := moped if moped in l else ""
	for id: String in l:
		var hat: bool = Game.state.bikes.has(id); var heute: bool = a.get("id", "") == id; var pr := int(a.preis) if heute else int(Wirt.moped_neu(id)); var p := _posten(id, _kurz(id), "Deins" if hat else Stil.geld(pr), "−%d %%" % a.prozent if heute and not hat else "")
		p.focus_entered.connect(_zeige.bind(id)); p.pressed.connect(_nach_rechts)
		if erst == "" and not hat: erst = id
	if erst == "" and not l.is_empty(): erst = l[0]
	if l.size() < 3: _satz(_ll, "Mehr steht heute nicht im Laden. Wracks und Scheunenfunde gibt es im Handy unter Markt.")
	moped = ""; if erst != "": _zeige(erst)
func _zeige(id: String) -> void:
	if moped == id: return
	moped = id; farbe = str(Game.catalog.bikes[id].colors.lack); tausch = ""; var c := Game.stock_config(id); if Game.state.bikes.has(id): c = Game.state.bikes[id]; farbe = str(c.colors.get("lack", farbe))
	_farben.visible = not Game.state.bikes.has(id); _farbe_an(); _stelle_hin(id, c)
	if _neu: _blatt = _datenblatt.bind(id, c, {}); _bt = 3
	else: _datenblatt(id, c, {})
func _farbe_an() -> void:
	var n := "Serienfarbe"; for k: T2.Farbfeld in _fr.get_children(): k.an = k.farbe.is_equal_approx(Color(farbe)); k.queue_redraw(); if k.an: n = k.titel
	_fn.text = "Farbe: " + n
func _farbe(h: String, n: String) -> void:
	farbe = h; _farbe_an(); Stil.ton("spraydose"); var c := Game.stock_config(moped); c.colors.lack = h
	if raum.laden: raum.moped(moped, c)
	else: raum.farben(c.colors)
func _datenblatt(id: String, c: Dictionary, g: Dictionary) -> void:
	_blatt = Callable(); B.leeren(_rv); B.leeren(_rm); B.leeren(_ru); _rr.scroll_vertical = 0; var b: Dictionary = Game.catalog.bikes[id]; var hat: bool = Game.state.bikes.has(id); _rv.add_child(Stil.label(b.name, "titel2", null, true)); _satz(_rv, b.desc if g.is_empty() else "„%s“" % g.text)
	if not g.is_empty(): _rv.add_child(T2.zeile("Kilometer", Stil.tausender(int(g.km)) + " km", null, "zahl")); _rv.add_child(T2.zeile("Zustand", "%d %%" % roundi(g.zustand * 100), Stil.status(g.zustand), "zahl")); _rv.add_child(T2.zeile("Farbe", g.farbname, null, "zahl"))
	var ich := str(Game.state.current); var x := Dyno.stats(Game.state.bikes[ich] if ich != id else Game.stock_config(id)); var y := Dyno.stats(c); _rv.add_child(B.luft(4)); _satz(_rv, "Verglichen mit %s" % ("der Serie" if ich == id else "deiner " + _kurz(ich)))
	var mv := B.spalte(8); mv.visible = _mehr; for i in WERTE.size(): var k: Array = WERTE[i]; var f := 100.0 if k[2] == "%" else 1.0; var w := B.Vergleich.new(k[1], 26); w.balken.umgekehrt = k[4] < 0; (_rv if i < 3 else mv).add_child(w); w.setze(x[k[0]] / k[5], y[k[0]] / k[5], _wt(k, x[k[0]] * f), _wt(k, y[k[0]] * f), _neu)
	var ab := B.aktion("Weniger Daten" if _mehr else "Mehr Daten", "", Callable()); ab.still = true; ab.bund = true; ab.custom_minimum_size = Vector2(300, 56);          # sonst 520 breit: schiebt alles ueber die schraege Kante
	ab.pressed.connect(func() -> void: _mehr = not _mehr; mv.visible = _mehr; ab.titel = "Weniger Daten" if _mehr else "Mehr Daten"; ab.queue_redraw()); _rm.add_child(ab); _rm.add_child(mv)
	for z: Array in [["Gebaut", str(b.daten.bauzeit)], ["Motor", str(b.daten.motor).get_slice(",", 0) + "," + str(b.daten.motor).get_slice(",", 1)], ["Gänge", "%d" % int(b.daten.gaenge) if int(b.daten.gaenge) > 0 else ("Automatik" if Game.stufenlos(id) else "keine")], ["Reifen", str(b.daten.reifen)]]: mv.add_child(T2.zeile(z[0], z[1]))
	for t: String in b.plus: mv.add_child(T2.punkt("haken", t, Stil.gut()))
	for t: String in b.minus: mv.add_child(T2.punkt("minus", t, Stil.TEXT2))
	if hat: _satz(_ru, "Steht schon in deiner Garage.", null, "satz"); _ru.add_child(B.luft(8)); _tu("Hinfahren und umbauen", _umbauen.bind(id)); return
	_kasse(id, g)
func _umbauen(id: String) -> void: if Game.fuss == null or Game.fuss.mit_moped(): ui.oeffne("garage", {moped = id})
static func _wt(k: Array, x: float) -> String: return (Stil.komma(x, k[3]) if k[3] > 0 else str(roundi(x))) + " " + k[2]
func _tauschwert() -> int: return int(jobs.markt.preis_moped(tausch) * .92) if tausch != "" and not Game.ist_original(tausch) and jobs and jobs.get("markt") else 0
func _kasse(id: String, g: Dictionary) -> void:
	B.leeren(_ru); var k := (int(g.preis) if not g.is_empty() else preis(id)); var w := _tauschwert(); var rest := maxi(0, k - w); var fehlt := rest - _geld_da(); var p := _probe(); var grund: String = str(p.geht(id)) if p else "Probefahrten gibt es nur im laufenden Spiel."
	if fehlt > 0: _satz(_ru, "Dir fehlen %s." % Stil.geld(fehlt), Stil.schlecht())
	elif w > k: _satz(_ru, "Du bekommst %s raus." % Stil.geld(w - k))
	elif grund != "" and g.is_empty(): _satz(_ru, grund)
	_ru.add_child(B.luft(6)); _tu("Kaufen", _kaufen.bind(id, g), Stil.geld(rest), 42, fehlt > 0); if g.is_empty(): _tu("Probe fahren", _fahren.bind(id), "2 Minuten", 32, grund != "")
	if jobs and jobs.get("markt"):
		var opt := [["", "Nichts"]]; for m: String in Game.state.bikes: if not Game.ist_original(m): opt.append([m, "%s, %s" % [_kurz(m), Stil.geld(int(jobs.markt.preis_moped(m) * .92))]])
		if opt.size() > 1: var t := B.auswahl("Dafür geben", "", tausch, opt, func(m: String) -> void: tausch = m; _kasse_spaeter.call_deferred(id, g)); t.still = true; t.bund = true; t.custom_minimum_size = Vector2(300, 56); _ru.add_child(t)
func _kasse_spaeter(id: String, g: Dictionary) -> void: _kasse(id, g); for c in _ru.get_children(): if c is B.Zeile: _ziel = c
func _probe() -> Node: var n := get_tree().get_first_node_in_group("probefahrt"); return n if n and n.has_method("geht") else (raum.laden.probe if raum and raum.laden and raum.laden.get("probe") else null)
func _fahren(id: String) -> void:
	var p := _probe(); if p == null: return
	ui.schliesse_alle(); p.start(id)
func _kaufen(id: String, g: Dictionary) -> void:
	var k := int(g.preis) if not g.is_empty() else preis(id); var w := _tauschwert(); var f := {lack = farbe if g.is_empty() else g.farbe}; var t := tausch
	ui.frage("%s kaufen?" % _name(id), "%s%s. Danach musst du es anmelden, wenn du legal fahren willst." % [Stil.geld(maxi(0, k - w)), "" if t == "" else ", dafür behält der Händler " + ("deinen " if load("res://scripts/bike/fahrzeug.gd").auto(t) else "deine ") + _name(t)], [["Kaufen", "haupt", _gekauft.bind(id, k, w, f, t, g)], ["Noch überlegen", "normal", Callable()]])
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
	Game.save(); tausch = ""; _melde(("Der %s gehört jetzt dir." if load("res://scripts/bike/fahrzeug.gd").auto(id) else "Die %s gehört jetzt dir.") % _name(id), "kasse"); moped = id; _reiter.setze(3, false); _seite("Anmelden")

# ------------------------------------------------------------------ Gebrauchte
func _s_gebraucht() -> void:
	var l := gebrauchte()
	if l.is_empty(): _satz(_ll, "Heute steht hier nichts, was du nicht schon hast. Wracks und Scheunenfunde gibt es im Handy unter Markt."); _ll.add_child(B.luft(12)); _posten("", "Markt im Handy öffnen").pressed.connect(func() -> void: ui.open_phone("markt")); var ich := str(Game.state.current); _stelle_hin(ich, Game.state.bikes[ich]); _rv.add_child(Stil.label("Tipp vom Händler", "titel2")); _satz(_rv, "Schau dir den Zustand an, bevor du kaufst."); return
	for g: Dictionary in l: var p := _posten("g:" + str(g.id), _kurz(g.id), Stil.geld(int(g.preis)), "%d %% gut" % roundi(g.zustand * 100)); p.focus_entered.connect(_gebraucht.bind(g)); p.pressed.connect(_nach_rechts)
	_ll.add_child(B.luft(12)); _satz(_ll, "Jeden Tag stehen andere hier.")
	_gebraucht(l[0])
func _gebraucht(g: Dictionary) -> void:
	if moped == "g:" + str(g.id): return
	moped = "g:" + str(g.id); tausch = ""; var c := Game.stock_config(g.id); c.colors.lack = g.farbe; _stelle_hin(g.id, c); _datenblatt(g.id, c, g)

# ------------------------------------------------------------------ Verkaufen und Anmelden
func _s_verkaufen() -> void:
	for id: String in Game.state.bikes:
		var p := _posten(id, _kurz(id), Stil.geld(_wert(id)), "fährst du" if id == str(Game.state.current) else ""); p.focus_entered.connect(_verkauf.bind(id)); p.pressed.connect(_nach_rechts)
	_ll.add_child(B.luft(12)); _satz(_ll, "Der Händler zahlt bar. Eingebaute Teile zählen mit.")
	_verkauf(str(Game.state.current))
func _wert(id: String) -> int: return int(jobs.markt.preis_moped(id)) if jobs and jobs.get("markt") else 0
func _verkauf(id: String) -> void:
	if moped == id and _ru.get_child_count() > 0: return
	B.leeren(_rv); B.leeren(_ru); moped = id; _stelle_hin(id, Game.state.bikes[id]); _rv.add_child(Stil.label(_name(id), "titel2", null, true)); var st := Dyno.stats(Game.state.bikes[id]); for z: Array in [["Leistung", Stil.komma(st.ps) + " PS"], ["Spitze", "%d km/h" % roundi(st.vmax)], ["Eigene Teile", str((Game.state.owned.get(id, {}) as Dictionary).size())]]: _rv.add_child(T2.zeile(z[0], z[1], null, "zahl"))
	_rv.add_child(B.luft(8)); _satz(_rv, "Der Händler zahlt"); _rv.add_child(Stil.label(Stil.geld(_wert(id)), "preis")); _satz(_rv, "Teile, Lack und Papiere sind dann auch weg.")
	var letzte: bool = Game.state.bikes.size() < 2; var drauf := id == str(Game.state.current); var orig: bool = Game.ist_original(id)
	if orig: _satz(_ru, "Original von %s. Davon gibt es nur eins, das kauft kein Händler." % Game.original_von(id))
	elif letzte or drauf: _satz(_ru, "Das ist dein letztes Moped. Das kannst du nicht verkaufen." if letzte else "Damit bist du gerade unterwegs. Nimm in der Werkstatt erst ein anderes.", Stil.schlecht())
	_ru.add_child(B.luft(6)); _tu("Verkaufen", func() -> void: ui.frage("%s verkaufen?" % _name(id), "Du bekommst %s. Das lässt sich nicht rückgängig machen." % Stil.geld(_wert(id)), [["Verkaufen", "gefahr", func() -> void: _melde("Verkauft." if jobs.markt.sell_bike(id) else "Das ging nicht.", "kasse"); _seite("Verkaufen")], ["Behalten", "normal", Callable()]]), Stil.geld(_wert(id)), 42, letzte or drauf or orig); _tu("Lieber umbauen", _umbauen.bind(id))
func _s_anmelden() -> void:
	var erst := moped if Game.state.bikes.has(moped) else str(Game.state.current)
	for id: String in Game.state.bikes: var q := Papiere.kurz(id); var p := _posten(id, _kurz(id), "Legal" if q[2] else "Nicht legal"); p.focus_entered.connect(_papier.bind(id)); p.pressed.connect(_nach_rechts)
	_ll.add_child(B.luft(12)); _satz(_ll, "Kostet so viel wie im Rathaus."); moped = ""; _papier(erst)
func _papier(id: String) -> void:
	if moped == id: return
	moped = id; _stelle_hin(id, Game.state.bikes[id]); B.leeren(_rv); B.leeren(_ru); _rr.scroll_vertical = 0; Papiere.oben(_rv, id, false); Papiere.unten(_ru, id, "haendler", func(t: String) -> void: _melde(t); _seite("Anmelden"))
