extends "res://scripts/ui/schirm.gd"
## "WELCHES MOPED FÄHRST DU IN ECHT?" Ein Moped gross auf der Buehne (raum3d.gd), Pfeile blaettern, Maus oder rechter Stick drehen, ein Knopf: Das ist meins.
##   ui.oeffne("startwahl", {weiter = "start_new"})        neues Spiel: menue.gd, danach Fahrhilfe-Karten und los
##   ui.oeffne("startwahl", {weiter = "continue_game"})    Spielstand aus 0.1: genau einmal, das Moped kommt geschenkt dazu (Game.start_dazu)
##   ui.oeffne("startwahl", {danach = Callable})           Mehrspieler: lobby.gd macht danach selbst weiter
##   dazu angebot = true                                   erster Start von 0.2.2 mit altem Spielstand: nur die neuen Mopeds, genau eins geschenkt oder keins (Game.angebot_nehmen)
## Erst der letzte Knopf aendert den Spielstand, vorher geht Zurueck ohne Folgen. Welche Mopeds es gibt, sagt der Katalog (mit Modell).
const Raum := preload("res://scripts/ui/raum3d.gd")
const GLB := "res://assets/models/mopeds/%s.glb"
## Reihenfolge: [Moped, kurzer Name, ein Satz, das Besondere]
const REIHE := [
	["s51", "S51", "Leicht, wendig und mit den meisten Teilen.", "Lässt sich am besten umbauen"],
	["s50", "S50", "Vorgänger der S51. Drei Gänge, der Motor dreht gern hoch.", "Weiche, gutmütige Gabel"],
	["s51e", "Enduro", "Die S51 fürs Gelände: Auspuff hoch, Lenker breit, Federn hart.", "Am besten auf Wiese und Waldweg"],
	["schwalbe", "Schwalbe", "Weich gefedert und bequem.", "Am weichsten gefedert"],
	["star", "Star", "Der Älteste. Klein, leicht und mit Gebläse.", "Der Leichteste von allen"],
	["habicht", "Habicht", "Bequem und trotzdem flott in Kurven. Nur selten gebaut.", "Ein echtes Sammlerstück"],
	["jet", "Jetforce", "Roller mit 70 cm³ und 15 PS, ganz ohne Schalten. Auf der Straße ist das nicht erlaubt.", "Automatik mit richtig Druck"],
	["sr50", "SR50", "Roller mit richtiger Schaltung. Kleine Räder, sehr wendig.", "Lenkt am schnellsten"],
	["beta", "Beta", "Kleine Supermoto mit sechs Gängen. In der Werkstatt machst du sie schneller.", "Bremst am besten"],
	["ninja", "Ninja", "Echte 125er mit sechs Gängen, ohne Topf und ohne Blinker. Großes Kennzeichen ist dran.", "Die Lauteste von allen"],
	["eride", "E Ride", "Fährt mit Strom, ganz ohne Schalten. In der Werkstatt machst du sie schneller.", "Volle Kraft ab dem ersten Meter"],
]
var raum: Node3D; var id := ""
var _l: Array = []; var _weiter := ""; var _danach := Callable(); var _alt := false; var _neue := false; var _nichts := false; var _keins: B.Knopf; var _i := 0; var _stick := 0; var _da := {}; var _steht := ""; var _t := 0.0; var _fertig := false
var _glas: Control; var _hoch := 0.0; var _reiter: B.Reiter; var _name: Label; var _satz: Label; var _ps: Label; var _kmh: Label; var _bes: Label; var _ja: B.Knopf; var _laedt: Label

func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["links_rechts", "Blättern"], ["ui_accept", "Das ist meins"], ["ui_cancel", "Zurück"]]
static func mopeds() -> Array: return REIHE.filter(func(q: Array) -> bool: return Game.catalog.get("bikes", {}).has(q[0]) and ResourceLoader.exists(GLB % q[0]))

func bauen() -> void:
	_l = mopeds(); _alt = Game.has_save()
	kopf("Welches Moped fährst du in echt?", "Such es dir aus. Mit der Maus kannst du es drehen."); var m := inhalt
	_reiter = B.Reiter.new(_l.map(func(q: Array) -> String: return q[1])); _reiter.gewechselt.connect(_zeige); m.add_child(_reiter)
	var r := B.reihe(); r.size_flags_vertical = SIZE_EXPAND_FILL; m.add_child(r); r.add_child(_pfeil(-1)); r.add_child(B.fuell()); r.add_child(_pfeil(1))
	_laedt = Stil.label("Moped wird geholt", "hinweis"); _laedt.size_flags_horizontal = SIZE_SHRINK_CENTER; _laedt.modulate.a = 0.0; m.add_child(_laedt)
	var g := B.Glas.new(28); g.size_flags_horizontal = SIZE_SHRINK_CENTER; m.add_child(g); _glas = g; var u := B.reihe(40); g.add_child(u)
	var v := B.spalte(4); v.custom_minimum_size.x = 440; v.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(v); _name = Stil.label("", "titel2"); v.add_child(_name); _satz = Stil.label("", "text", Stil.TEXT2, true); _satz.custom_minimum_size = Vector2(440, 54); v.add_child(_satz)
	_ps = _wert(u, "LEISTUNG", 112, "zahl"); _kmh = _wert(u, "TEMPO", 112, "zahl"); _bes = _wert(u, "DAS BESONDERE", 212, "text"); _bes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _bes.custom_minimum_size.x = 212
	_ja = B.Knopf.new("Das ist meins", "haupt", "haken"); _ja.hoehe = 64.0; _ja.messen(); _ja.size_flags_vertical = SIZE_SHRINK_CENTER; _ja.pressed.connect(_nimm)
	var kn := B.spalte(8); kn.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(kn); kn.add_child(_ja); _keins = B.Knopf.new("Keins davon", "normal"); _keins.visible = false; _keins.pressed.connect(_nimm.bind(true)); kn.add_child(_keins)
## Unten sanft dunkler, damit die Tastenhinweise ueber dem hellen Ring der Buehne lesbar bleiben
func _draw() -> void:
	var h := size.y * .16; var o := size.y - h; var k := Color(.02, .025, .03, .0); var d := Color(k, .85)
	draw_polygon(PackedVector2Array([Vector2(0, o), Vector2(size.x, o), size, Vector2(0, size.y)]), PackedColorArray([k, k, d, d]))
func _wert(z: Node, t: String, b: float, art: String) -> Label:
	var v := B.spalte(6); v.custom_minimum_size.x = b; v.size_flags_vertical = SIZE_SHRINK_CENTER; z.add_child(v); v.add_child(Stil.label(t, "klein", Stil.AKZENT)); var l := Stil.label("", art, Stil.TEXT); l.custom_minimum_size.y = 54; l.vertical_alignment = VERTICAL_ALIGNMENT_TOP; v.add_child(l); return l
func _pfeil(d: int) -> Control:
	var k := Pfeil.new(d); k.size_flags_vertical = SIZE_SHRINK_CENTER; k.pressed.connect(func() -> void: _reiter.blaettern(d)); return k

func auf(d: Dictionary) -> void:
	_weiter = str(d.get("weiter", "")); _danach = d.get("danach", Callable()); _alt = Game.has_save() and _weiter != "start_new"
	_neue = bool(d.get("angebot", false))
	if _neue:                                                                      # nur die neuen zur Wahl, und man darf auch Nein sagen
		_l = _l.filter(func(q: Array) -> bool: return q[0] in Game.angebot()); _reiter.namen = _l.map(func(q: Array) -> String: return q[1]); _reiter.neu(); _keins.visible = true
		_unter("Zwei neue Mopeds sind da. Gehört dir eins davon in echt? Dann bekommst du es jetzt geschenkt. Die Frage kommt nur einmal.", "Gehört dir eins davon?")
	elif _alt: _unter("Alter Spielstand, neue Frage: Fehlt dir dein Moped noch, steht es danach geschenkt in deiner Garage. Alles andere bleibt.")
	raum = Raum.new(); raum.auf(self); raum.versatz = Vector2(0, .155); raum.weite = 1.1; resized.connect(_einpassen)
	var jetzt := str(Game.state.get("current", "s51")) if _alt else "s51"; for i in _l.size(): if _l[i][0] == jetzt: _i = i
	_reiter.setze(_i, false); _zeige(_i); Stil.staffel(inhalt, Vector2(0, 14), .04)
func _unter(t: String, titel := "") -> void:
	var v: Node = aussen.get_child(0).get_child(0).get_child(1); if titel != "" and v.get_child(0) is Label: (v.get_child(0) as Label).text = titel.to_upper()
	if v.get_child_count() > 1 and v.get_child(1) is Label: (v.get_child(1) as Label).text = t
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
	_i = i; var q: Array = _l[i]; id = q[0]; var k: Dictionary = Game.catalog.bikes[id]; var w: Dictionary = k.get("daten", {}).duplicate(); w.merge(k.get("start", {}).get("daten", {}), true)          # die Jetforce steht umgebaut da: dann zaehlen ihre Startwerte
	_name.text = str(k.name); _satz.text = q[2]; _ps.text = Stil.komma(float(w.get("ps", 0.0))) + " PS"; _kmh.text = "%d km/h" % roundi(float(w.get("vmax", 0.0))); _bes.text = q[3]; _t = 0.0
	for c: Control in [_name, _satz, _bes]: Stil.herein(c, Vector2(10, 0), 0.0)
	# dieses Moped und die beiden daneben im Hintergrund laden, dann blaettert es ohne Ruckeln; den Rest wieder freigeben
	var nah := [id, _l[posmod(i + 1, _l.size())][0], _l[posmod(i - 1, _l.size())][0]]
	for a: String in _da.keys(): if not a in nah and _da[a] != null: _da.erase(a)
	for a: String in nah: if not _da.has(a): _da[a] = null; ResourceLoader.load_threaded_request(GLB % a)
	_stelle_hin()
func _cfg() -> Dictionary: return Game.state.bikes[id] if _alt and Game.state.bikes.has(id) else Game.start_config(id)
func _stelle_hin() -> void:
	if raum == null or _steht == id or _da.get(id) == null: return
	_steht = id; raum.moped(id, _cfg()); if raum.visual: raum.visual.visible = true; _hoch = _hoehe(raum.visual); _einpassen()
## So weit weg, dass auch ein hohes Moped zwischen die Namen oben und die Tafel unten passt, und genau dazwischen
func _einpassen() -> void:
	if raum == null or raum.schau == null or _hoch <= 0.0 or size.y < 10.0: return
	var o := _reiter.get_global_rect().end.y / size.y; var u := _glas.get_global_rect().position.y / size.y; if u - o < .2: return
	var ab := clampf(_hoch * 1.08 / (tan(deg_to_rad(15.0)) * 2.0 * (u - o) * .96), 3.9, 6.0); raum.weite = ab / 3.9; raum.versatz = Vector2(0, 1.0 - (o + u) + .085 - (_hoch * .5 - .56) / (tan(deg_to_rad(15.0)) * ab)); raum.blick("ganz")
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

## Grosser Pfeil am Rand (nur Maus, die Tasten blaettern sowieso)
class Pfeil extends B.Druck:
	var d := 1
	func _init(r: int) -> void: super(); d = r; focus_mode = Control.FOCUS_NONE; custom_minimum_size = Vector2(76, 116); accessibility_name = "Weiter" if d > 0 else "Zurück"
	func _draw() -> void:
		var e := weich(); Z.schraege(self, Rect2(Vector2(0, 0), size).grow(-2.0 * gedr - 2.0), Color(Stil.AKZENT, 1.0).lerp(Color(1, 1, 1, .08), 1.0 - e))
		Sym.male(self, "pfeil_r" if d > 0 else "pfeil_l", size * .5, 44, Stil.TEXT.lerp(Stil.AUF_AKZENT, e))
