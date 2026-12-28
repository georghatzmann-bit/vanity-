extends "res://scripts/ui/schirm.gd"
## "WELCHES MOPED FÄHRST DU IN ECHT?" Ein Moped gross auf der Buehne (raum3d.gd), unten stehen alle nebeneinander (Reihe), links Name und Werte. Pfeile, Stick, Maus oder Mausrad blaettern, Maus ziehen oder rechter Stick drehen, ein Knopf: Das ist meins.
##   ui.oeffne("startwahl", {weiter = "start_new"})        neues Spiel: menue.gd, danach Fahrhilfe-Karten und los
##   ui.oeffne("startwahl", {weiter = "continue_game"})    Spielstand aus 0.1: genau einmal, das Moped kommt geschenkt dazu (Game.start_dazu)
##   ui.oeffne("startwahl", {danach = Callable})           Online: lobby.gd macht danach selbst weiter
##   dazu angebot = true                                   erster Start von 0.2.2 mit altem Spielstand: nur die neuen Mopeds, genau eins geschenkt oder keins (Game.angebot_nehmen)
## Erst der letzte Knopf aendert den Spielstand, vorher geht Zurueck ohne Folgen. Welche Mopeds es gibt, sagt der Katalog (mit Modell).
const Raum := preload("res://scripts/ui/raum3d.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const GLB := "res://assets/models/mopeds/%s.glb"
## Reihenfolge: [Moped, kurzer Name, ein Satz, das Besondere]
const REIHE := [
	["s51", "S51", "Leicht, wendig und mit den meisten Teilen.", "Lässt sich am besten umbauen"],
	["s50", "S50", "Vorgänger der S51. Drei Gänge, der Motor dreht gern hoch.", "Weiche, gutmütige Gabel"],
	["s51e", "Enduro", "Die S51 fürs Gelände. Auspuff hoch, Lenker breit.", "Am besten auf Wiese und Waldweg"],
	["schwalbe", "Schwalbe", "Weich gefedert und bequem.", "Am weichsten gefedert"],
	["star", "Star", "Der Älteste. Klein, leicht und mit Gebläse.", "Der Leichteste von allen"],
	["habicht", "Habicht", "Bequem und trotzdem flott. Es gibt nur wenige davon.", "Ein echtes Sammlerstück"],
	["jet", "Jetforce", "Roller ohne Schalten, 70 cm³ und 15 PS. Auf der Straße nicht erlaubt.", "Automatik mit richtig Druck"],
	["sr50", "SR50", "Roller mit richtiger Schaltung. Kleine Räder, sehr wendig.", "Lenkt am schnellsten"],
	["beta", "Beta", "Kleine Supermoto mit sechs Gängen. In der Werkstatt wird sie schneller.", "Bremst am besten"],
	["ninja", "Ninja", "Echte 125er mit sechs Gängen. Ohne Topf und sehr laut.", "Die Lauteste von allen"],
	["r125", "R125", "Die Sportliche. Dreht hoch und liegt satt in der Kurve.", "Die Schnellste ab Werk"],
	["eride", "E Ride", "Fährt mit Strom, ganz ohne Schalten. In der Werkstatt wird sie schneller.", "Volle Kraft ab dem ersten Meter"],
]
var raum: Node3D; var id := ""; var _gerechnet := {}
var _l: Array = []; var _weiter := ""; var _danach := Callable(); var _alt := false; var _neue := false; var _nichts := false; var _i := 0; var _stick := 0; var _da := {}; var _steht := ""; var _t := 0.0; var _fertig := false; var _dreh := 0
var _titel: Label; var _unter: Label; var _tafel: VBoxContainer; var _hoch := 0.0; var _reiter: Reihe; var _name: Label; var _ganz: Label; var _satz: Label; var _w: Array = []; var _ja: B.MenueZeile; var _keins: B.MenueZeile; var _laedt: Label

func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["links_rechts", "Blättern"], ["ui_accept", "Nehmen"], ["ui_cancel", "Zurück"]]
static func mopeds() -> Array: return REIHE.filter(func(q: Array) -> bool: return Game.catalog.get("bikes", {}).has(q[0]) and ResourceLoader.exists(GLB % q[0]))

## Oben die Frage, links Name, Werte und "Das ist meins", rechts gross das Moped, unten stehen alle nebeneinander
func bauen() -> void:
	_l = mopeds(); _alt = Game.has_save(); grundriss(); breite_max = 9999.0; inhalt.add_theme_constant_override("separation", 0)
	_titel = Stil.label("Welches Moped fährst du in echt?", "titel"); inhalt.add_child(_titel); _unter = Stil.label("", "satz", null, true); _unter.custom_minimum_size.x = 900; _unter.size_flags_horizontal = SIZE_SHRINK_BEGIN; _unter.visible = false; inhalt.add_child(_unter); inhalt.add_child(B.fuell())
	var v := B.spalte(4); v.custom_minimum_size.x = 600; v.size_flags_horizontal = SIZE_SHRINK_BEGIN; inhalt.add_child(v); _tafel = v
	_ganz = Stil.label("", "satz_leise"); v.add_child(_ganz); _name = Stil.label("", "wort"); v.add_child(_name); _satz = Stil.label("", "satz", null, true); _satz.custom_minimum_size = Vector2(500, 74); _satz.size_flags_horizontal = SIZE_SHRINK_BEGIN; v.add_child(_satz)          # schmal: rechts daneben beginnt das Licht der Buehne
	v.add_child(B.luft(6))
	for t: String in ["Leistung", "Spitze", "Gewicht"]: var w := B.Vergleich.new(t, 26); w.custom_minimum_size.x = 440; w.size_flags_horizontal = SIZE_SHRINK_BEGIN; v.add_child(w); _w.append(w)
	v.add_child(B.luft(14)); _ja = _knopf("Das ist meins", 58); _ja.pressed.connect(_nimm); v.add_child(_ja); _keins = _knopf("Keins davon", 40); _keins.visible = false; _keins.pressed.connect(_nimm.bind(true)); v.add_child(_keins)
	inhalt.add_child(B.luft(20)); _reiter = Reihe.new(_l); _reiter.gewechselt.connect(_zeige); inhalt.add_child(_reiter); inhalt.add_child(B.luft(16))
	_fuss = B.reihe(32); _fuss.alignment = BoxContainer.ALIGNMENT_END; _fuss.custom_minimum_size.y = 32; inhalt.add_child(_fuss); _fuss_bild = true; fuss_neu()
	_laedt = Stil.label("Wird geholt", "satz_leise"); _laedt.modulate.a = 0.0; add_child(_laedt)
func _knopf(t: String, g: int) -> B.MenueZeile: var m := B.MenueZeile.new(t, "", g); m.auf_bild = true; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; return m
func _passe() -> void:
	super(); if _name == null: return
	var eng := size.y < 950.0; _name.add_theme_font_size_override("font_size", 72 if eng else 104); _name.add_theme_constant_override("line_spacing", 0); _name.custom_minimum_size.y = 84 if eng else 116; _reiter.hoehe(96.0 if eng else 128.0); if _ja.gross != (48 if eng else 58): _ja.groesse(48 if eng else 58)
	_einpassen.call_deferred()

func auf(d: Dictionary) -> void:
	_weiter = str(d.get("weiter", "")); _danach = d.get("danach", Callable()); _alt = Game.has_save() and _weiter != "start_new"
	_neue = bool(d.get("angebot", false))
	if _neue:                                                                      # nur die neuen zur Wahl, und man darf auch Nein sagen
		_l = _l.filter(func(q: Array) -> bool: return q[0] in Game.angebot()); _reiter.setze_liste(_l); _keins.visible = true
		_text("Fährst du eins davon in echt, bekommst du es geschenkt. Die Frage kommt nur einmal.", "Neu da: Gehört dir eins davon?")
	elif _alt: _text("Fehlt dir dein Moped noch, bekommst du es geschenkt. Alles andere bleibt.")
	raum = Raum.new(); raum.auf(self); raum.versatz = Vector2(.24, .10)
	var jetzt := str(Game.state.get("current", "s51")) if _alt else "s51"; for i in _l.size(): if _l[i][0] == jetzt: _i = i
	_reiter.setze(_i, false); _zeige(_i); Stil.herein(_tafel, Vector2(-40, 0)); Stil.herein(_reiter, Vector2(0, 40))
func _text(t: String, titel := "") -> void: _unter.text = t; _unter.visible = true; if titel != "": _titel.text = titel
func zu() -> void:
	for a: String in _da: if _da[a] == null and ResourceLoader.load_threaded_get_status(GLB % a) == ResourceLoader.THREAD_LOAD_LOADED: ResourceLoader.load_threaded_get(GLB % a)
	_da.clear(); if raum: raum.zu()
func fokus_start() -> Control: return _ja
func blaettern(d: int) -> void: _reiter.blaettern(d)
## Links und rechts blaettern immer, egal was gerade den Fokus hat: Pfeile, A und D, Steuerkreuz, linker Stick (einmal je Ausschlag)
func taste(e: InputEvent) -> bool:
	if e is InputEventJoypadMotion:
		if e.axis != JOY_AXIS_LEFT_X: return false
		var r := int(signf(e.axis_value)) if absf(e.axis_value) > (.35 if _stick != 0 else .55) else 0; if r != _stick: _stick = r; if r != 0: _reiter.blaettern(r)
		return true
	var d := 0
	if e is InputEventKey and e.pressed and not e.echo: d = {KEY_A: -1, KEY_D: 1}.get(e.physical_keycode, 0)
	if e.is_action_pressed("ui_left"): d = -1
	elif e.is_action_pressed("ui_right"): d = 1
	if d == 0: return false
	_reiter.blaettern(d); return true

# ------------------------------------------------------------------ Zeigen
func _zeige(i: int) -> void:
	if not _l.is_empty() and _steht != "": _dreh = 1 if posmod(i - _i, _l.size()) * 2 <= _l.size() else -1
	_i = i; var q: Array = _l[i]; id = q[0]; var k: Dictionary = Game.catalog.bikes[id]; var w: Dictionary = k.get("daten", {}).duplicate(); w.merge(k.get("start", {}).get("daten", {}), true); w.merge(_werte(), true)          # Kraft, Spitze, Gewicht rechnet dyno.gd aus dem Moped, das da steht: dieselben Zahlen wie im Hauptmenue, beim Haendler und in der Werkstatt
	_name.text = q[1]; _ganz.text = "%s, %s" % [k.name, str(w.get("bauzeit", ""))] if str(w.get("bauzeit", "")) != "" else str(k.name); _satz.text = q[2]; _t = 0.0
	for z: Array in [[0, "ps", 34.0, Stil.komma(float(w.get("ps", 0.0))) + " PS"], [1, "vmax", 115.0, "%d km/h" % roundi(float(w.get("vmax", 0.0)))], [2, "gewicht", 160.0, "%d kg" % roundi(float(w.get("gewicht", 0.0)))]]: var f := float(w.get(z[1], 0.0)) / float(z[2]); (_w[z[0]] as B.Vergleich).setze(f, f, z[3])
	for c: Control in [_name, _ganz, _satz]: Stil.herein(c, Vector2(24 * (_dreh if _dreh != 0 else 1), 0), 0.0)
	# dieses Moped und die beiden daneben im Hintergrund laden, dann blaettert es ohne Ruckeln; den Rest wieder freigeben
	var nah := [id, _l[posmod(i + 1, _l.size())][0], _l[posmod(i - 1, _l.size())][0]]
	for a: String in _da.keys(): if not a in nah and _da[a] != null: _da.erase(a)
	for a: String in nah: if not _da.has(a): _da[a] = null; ResourceLoader.load_threaded_request(GLB % a)
	_stelle_hin()
func _cfg() -> Dictionary: return Game.state.bikes[id] if _alt and Game.state.bikes.has(id) else Game.start_config(id)
## Je Moped einmal rechnen, dann blaettert es ohne Ruckeln
func _werte() -> Dictionary:
	if not _gerechnet.has(id): var s: Dictionary = Dyno.stats(_cfg()); _gerechnet[id] = {ps = s.ps, vmax = s.vmax, gewicht = s.gewicht}
	return _gerechnet[id]
func _stelle_hin() -> void:
	if raum == null or _steht == id or _da.get(id) == null: return
	_steht = id; raum.moped(id, _cfg()); if raum.visual: raum.visual.visible = true; _hoch = _hoehe(raum.visual); _einpassen(); if _dreh != 0 and not Stil.ruhig: raum.schau._gier = raum.schau._zg - .6 * _dreh
## So nah, dass das Moped den Platz rechts neben dem Text und ueber der Reihe fuellt, und genau in dessen Mitte
func _einpassen() -> void:
	if raum == null or raum.schau == null or _hoch <= 0.0 or size.y < 10.0: return
	var t := tan(deg_to_rad(15.0)); var asp := size.x / size.y; var o := (_titel.get_global_rect().end.y - global_position.y) / size.y + .01; var u := (_reiter.get_global_rect().position.y - global_position.y) / size.y - .02; var li := clampf(520.0 / size.x, .2, .4); if u - o < .2: return
	var ab := clampf(maxf(_hoch * 1.10 / (t * 2.0 * (u - o)), 1.92 / (t * 2.0 * asp * (1.0 - li) * .94)), 3.0, 6.5); raum.weite = ab / 3.9; raum.versatz = Vector2(li, 1.0 - (o + u) - (_hoch * .5 - .56) / (t * ab)); raum.blick("ganz"); _laedt.position = Vector2(size.x * (li + (1.0 - li) * .5) - _laedt.size.x * .5, size.y * (o + u) * .5)
static func _hoehe(v: Node3D) -> float:
	var h := 0.0; var zu_v := v.global_transform.affine_inverse()
	for m: MeshInstance3D in v.find_children("*", "MeshInstance3D", true, false): if m.mesh and m.is_visible_in_tree(): h = maxf(h, (zu_v * m.global_transform * m.get_aabb()).end.y)
	return clampf(h, .8, 1.5)
func _process(dt: float) -> void:
	for a: String in _da:
		if _da[a] != null: continue
		var s := ResourceLoader.load_threaded_get_status(GLB % a)
		if s == ResourceLoader.THREAD_LOAD_LOADED or s == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: _da[a] = ResourceLoader.load_threaded_get(GLB % a) if s == ResourceLoader.THREAD_LOAD_LOADED else load(GLB % a)
	_stelle_hin(); _t += dt; var warten := _steht != id
	if warten and _t > .2 and raum and raum.visual: raum.visual.visible = false          # nie den Namen des einen und das Bild des anderen
	_laedt.modulate.a = move_toward(_laedt.modulate.a, 1.0 if warten and _t > .4 else 0.0, dt * 5.0)

# ------------------------------------------------------------------ Das ist meins
func _nimm(keins := false) -> void:
	if _fertig: return
	_nichts = keins
	if _danach.is_valid(): _fertig = true; _merke(); var w := _danach; ui.zurueck(); w.call(); return
	if _weiter == "start_new": _los([{moped = id}])
	else: _los([])
func _los(werte: Array) -> void:
	if not Game.settings.get("hilfe_gefragt", false): ui.oeffne("fahrhilfe", {weiter = _weiter, werte = werte, vorher = _merke}); return
	_fertig = true; _merke(); ui.los(ui.get(_weiter), werte)
## In den Spielstand schreiben. Neues Spiel aus dem Menue: das macht main.gd mit Game.start_new(wahl)
func _merke() -> void:
	if _weiter == "start_new": return
	if _neue:
		if Game.angebot_nehmen("" if _nichts else id): _gruss(ui, str(Game.catalog.bikes[id].name))
		return
	if not Game.has_save(): Game.start_new({moped = id}); return
	var neu: bool = not Game.state.bikes.has(id); if Game.start_dazu(id) and neu: _gruss(ui, str(Game.catalog.bikes[id].name))
static func _gruss(u: Node, n: String) -> void:
	for i in 120:
		await u.get_tree().create_timer(.5, true, false, true).timeout
		if u.im_spiel: Events.toast.emit("%s gehört dir" % n, "Steht in deiner Garage. Umsteigen kannst du in der Werkstatt mit „Damit fahren“.", "ok"); return

## Alle Mopeds nebeneinander auf einer Linie. Das gewaehlte steht vorn auf dem hellen Balken, die anderen bleiben im Dunkeln. Bilder: dev/moped_klein.gd. Aufrufe wie bei B.Reiter
class Reihe extends Control:
	signal gewechselt(i: int)
	const BILD := "res://assets/ui/mopeds/%s.png"
	var namen: Array = []; var i := 0; var _l: Array = []; var _b: Array = []; var _h: PackedFloat32Array = []; var _maus := -1; var _hoch := 128.0
	func _init(l: Array) -> void: mouse_filter = Control.MOUSE_FILTER_STOP; mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND; setze_liste(l); mouse_exited.connect(func() -> void: _maus = -1; set_process(true)); resized.connect(queue_redraw)
	func setze_liste(l: Array) -> void:
		_l = l; namen = l.map(func(q: Array) -> String: return q[1]); i = clampi(i, 0, maxi(0, l.size() - 1)); _b = l.map(func(q: Array) -> Texture2D: return load(BILD % q[0]) if ResourceLoader.exists(BILD % q[0]) else null); _h.resize(l.size()); _h.fill(0.0); hoehe(_hoch); set_process(true)
	func neu() -> void: queue_redraw()
	func hoehe(h: float) -> void: _hoch = h; custom_minimum_size = Vector2(0, h); queue_redraw()
	func breit() -> float: return minf(size.x / maxf(1.0, _l.size()), _hoch * 1.45)
	func setze(n: int, melden := true) -> void:
		if namen.is_empty(): return
		n = posmod(n, namen.size()); if n == i: return
		i = n; set_process(true); if melden: gewechselt.emit(i)
	func blaettern(d: int) -> void: setze(i + d); Stil.ton("ui_klick")
	func _process(dt: float) -> void:
		var ruht := true; for k in _h.size(): var z := 1.0 if k == i else (.45 if k == _maus else 0.0); _h[k] = move_toward(_h[k], z, minf(dt, .05) / .13); if _h[k] != z: ruht = false
		queue_redraw(); if ruht: set_process(false)
	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouse: return
		var t := int(e.position.x / breit()); if t < 0 or t >= _l.size(): t = -1
		if t != _maus: _maus = t; set_process(true)
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT and t >= 0: setze(t); Stil.ton("ui_klick"); accept_event()
			elif e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: blaettern(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1); accept_event()
	func _draw() -> void:
		var b := breit(); var bh := minf(34.0, _hoch * .30); var y := _hoch - bh; var g := 24 if b > 128.0 else 20
		for k in _l.size():
			var e := Stil.sanft(_h[k]); var x := k * b; var s := bh * Stil.SCHRAEGE; if k == i: Z.schraege(self, Rect2(x, y, b - s - 2.0, bh), Color(Stil.PAPIER, minf(1.0, _h[k] * 2.0)))
			var t: Texture2D = _b[k]; if t: var w := b * lerpf(.86, 1.0, e); var h := w * t.get_height() / t.get_width(); draw_texture_rect(t, Rect2(x + (b - w) * .5, y - h - 2.0, w, h), false, Color(1, 1, 1).lerp(Color(.42, .42, .42), 1.0 - e))
			Z.schreibe(self, namen[k], Vector2(x + b * .5, y + bh * .5 + g * .345), Stil.schmal(), g, Stil.RUSS if k == i and _h[k] > .4 else Stil.TEXT2.lerp(Stil.TEXT, e), 1, b - 14.0)
