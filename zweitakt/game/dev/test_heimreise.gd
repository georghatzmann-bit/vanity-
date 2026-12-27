extends SceneTree
## Pruefstand fuer die Schnellreise zur Garage (shop/heimreise.gd, Karte, Handy), ohne Grafik. Mit mehreren echten Prozessen: dev/test_garage_netz.gd --only=reise
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --path . --script res://dev/test_heimreise.gd [-- --laut]
class Schicht extends Node3D:
	var _haelt := false; var zustand := 0; var rahmen := Transform3D(Basis(), Vector3(518, 0, -1224)); var netz := Netz.new()
	class Netz: func ausfahrt(_an := false) -> Vector3: return Vector3(0, 0, 4.7)
	func _init() -> void: add_to_group("spaetschicht")
	func _welt(p: Vector3, b := Basis(), _u := false) -> Transform3D: return Transform3D(b, rahmen * p)
	func _boden(p: Vector3) -> float: return Engine.get_main_loop().root.get_node("Geo").height(p.x, p.z)
	static func _gier(b: Basis) -> float: return atan2(b.z.x, b.z.z)
class Leitung extends Node:
	var online := false; var gastgeber := false
	func _init() -> void: add_to_group("net")
var b: RefCounted; var H: GDScript; var fails := 0; var checks := 0; var laut := false; var meld := []
func _initialize() -> void:
	_run.call_deferred(); create_timer(150.0).timeout.connect(func() -> void: print("ABGEBROCHEN: nach 150 s nicht fertig (Skriptfehler oben?)"); quit(101))          # ein Fehler im Ablauf liess den Test frueher ewig stehen
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _text() -> String: return " ".join(b.ui.oberster().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
func _knopf(n: String) -> Button:
	for k: Button in b.ui.oberster().find_children("*", "Button", true, false): if str(k.get("titel")) == n and k.get("schluessel") == null and k.is_visible_in_tree(): return k
	return null
## Karte seit 0.2.2: ein Knopf "Zur Garage", online mit Preis dahinter ("Zur Garage  15 €"), allein ohne, weil es nichts kostet (frueher eigenes Feld preis)
func _reise() -> Button:
	for k: Button in b.ui.oberster().find_children("*", "Button", true, false): if str(k.get("titel")).begins_with("Zur Garage") and k.is_visible_in_tree(): return k
	return null
func _weg() -> void: b.ui.schliesse_alle(); await b.warte(.4); b.stelle(-104, 690); await b.bilder(2)
## 0.2.2 (Vorgabe: gesperrt nur mit Fracht, frueher bei jedem Auftrag): Ladung, Leihmoped und laufende Rennen halten fest, alles andere darf mit nach Hause
func _auftraege(h: Node) -> void:
	h.auftrag = b.auftrag(); ok("nicht mit Ladung vom Lieferjob", "Ladung" in H.grund(), H.grund())
	for x: Array in [["jobs", "zeitung", "werfen", "Ladung"], ["jobs", "leihmoped", "abholen", "Leihmoped"], ["jobs", "spaet_probe", "durch", "Leihmoped"], ["jobs", "foto", "foto", ""], ["missionen", "", "torte", "Ladung"], ["missionen", "", "pommes", "Ladung"], ["missionen", "", "rennen", "Mission"], ["missionen", "", "zeit", "Mission"], ["missionen", "", "wheelie", ""], ["missionen", "", "mix", ""], ["missionen", "", "anfahrt", ""], ["missionen", "", "geschichte", ""], ["netz", "", "netz", "Runde"], ["probefahrt", "", "", "Leihmoped"]]:
		h.auftrag = {quelle = x[0], art = x[1], typ = x[2]}; ok("Auftrag %s %s%s: %s" % [x[0], x[1], x[2], "gesperrt" if x[3] != "" else "darf heim"], x[3] in H.grund() if x[3] != "" else H.grund() == "", H.grund())
	h.auftrag = {quelle = "missionen", typ = "geschichte", id = "kap4", schritt = 0}; ok("Geschichte: vor dem Aufladen darf man", H.grund() == "", H.grund()); h.auftrag.schritt = 2; ok("... mit den Kisten nicht", "Ladung" in H.grund(), H.grund())
	h.auftrag = {quelle = "jobs", typ = "wette", wette = true}; ok("nicht mitten in einer Wette", "Wette" in H.grund(), H.grund()); h.auftrag = {}
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); H = load("res://scripts/shop/heimreise.gd"); var g: Node = b.g; var u: Node = b.ui; g.in_menu = false; u.im_spiel = true
	b.ev.toast.connect(func(t: String, x: String, _a: String) -> void: meld.append(t + ": " + x))
	ok("ohne Werkstatt in der Welt: geht nicht, kein Fehler", H.grund() != ""); var s := Schicht.new(); root.add_child(s); var n := Leitung.new(); root.add_child(n); g.state.spaetschicht = {entdeckt = false}
	print("== Regeln"); ok("noch nicht gefunden", "finden" in H.grund(), H.grund()); g.state.spaetschicht.entdeckt = true; var j := get_first_node_in_group("spaet"); if j: j.fach().entdeckt = true
	ok("allein: geht, kostenlos", H.grund() == "" and H.preis() == 0 and H.preis_text() == "kostenlos", H.grund()); n.online = true; ok("online: 15 €", H.preis() == 15 and H.preis_text() == "15 €"); g.state.money = 14; ok("online ohne Geld: geht nicht", "Geld" in H.grund(), H.grund()); n.online = false; g.state.money = 0; ok("allein auch ganz ohne Geld", H.grund() == "", H.grund()); g.state.money = 1240
	u.hud._stufe = 1; ok("nicht in der Verfolgung", "Polizei" in H.grund(), H.grund()); u.hud._stufe = 0; _auftraege(u.hud); b.p.st.crashed = true; ok("nicht im Sturz", "Steh" in H.grund(), H.grund()); b.p.st.crashed = false
	b.p.global_position = Vector3(520, 0, -1215); ok("nicht, wenn man schon davor steht", "schon da" in H.grund(), H.grund()); await _weg()
	print("== Karte"); u.open_map(); await b.warte(.6); var k: Control = u.oberster(); var o: Dictionary = k._orte.filter(func(q: Dictionary) -> bool: return q.id == "werkstatt")[0]; k._waehle(o); await b.bilder(3); var kn := _reise(); ok("Knopf da, allein kein Preis", kn != null and kn.titel == "Zur Garage" and not kn.disabled, str(kn.titel) if kn else _text())
	n.online = true; k._waehle(o); await b.bilder(3); kn = _reise(); ok("online steht der Preis vorher da", kn != null and "15 €" in kn.titel, str(kn.titel) if kn else ""); var vor := int(g.state.money); if kn: kn.pressed.emit()
	ok("bezahlt", vor - int(g.state.money) == 15, str(vor - int(g.state.money))); await b.warte(1.6); ok("steht vor dem Tor, Nase zum Tor", Vector2(b.p.ziel.x, b.p.ziel.z).distance_to(Vector2(518, -1219.3)) < .3 and absf(b.p.rotation.y) < .02, "%s %.2f" % [b.p.ziel, b.p.rotation.y]); ok("Karte ist zu", u.oberster() == null)
	n.online = false; await _weg(); var a: Dictionary = b.ui.get("hud").auftrag; ok("anderer Ort behaelt seinen Preis", a.is_empty()); u.open_map(); await b.warte(.5); k = u.oberster(); var e: Dictionary = k._orte.filter(func(q: Dictionary) -> bool: return q.id == "edeka")[0]; b.stelle(300, 1000); k._waehle(e); ok("Edeka kostet allein weiter", k.reise_preis(e) > 0, str(k.reise_preis(e)))
	var hu: Node = b.ui.get("hud"); g.state.money = 500; hu.auftrag = {quelle = "missionen", typ = "wheelie"}; ok("andere Orte: mit einer Wheelie-Mission geht es", k.reise_grund(e) == "", k.reise_grund(e)); hu.auftrag = {quelle = "missionen", typ = "torte"}; ok("... mit der Torte nicht", "Ladung" in k.reise_grund(e), k.reise_grund(e)); hu.auftrag = {}
	print("== Handy"); await _weg(); u.open_phone("karte"); await b.warte(.6); var h: Control = u.oberster(); var po: Control = h._finde("heim"); ok("Zeile im Handy mit Preis", po != null and po.titel == "Zur Garage" and po.rechts == "kostenlos", str(po.get("rechts"))); h._finde("heim").grab_focus(); await b.bilder(3); kn = _knopf("Zur Garage"); ok("Knopf im Handy", kn != null and not kn.disabled); ok("sagt, was es online kostet", "Online kostet es 15 €" in _text())
	vor = int(g.state.money); if kn: kn.pressed.emit()
	ok("allein kostenlos", vor == int(g.state.money)); await b.warte(1.6); ok("und hingereist", b.p.ziel.z < -1200.0, str(b.p.ziel))
	await _weg(); g.state.spaetschicht.entdeckt = false; u.open_phone("karte"); await b.warte(.6); u.oberster()._finde("heim").grab_focus(); await b.bilder(3); ok("noch keine Werkstatt: nur ein Tipp und der Weg", _knopf("Zur Garage") == null and _knopf("Dorthin führen") != null and "McDonald's" in _text(), _text().left(200))
	u.schliesse_alle(); b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
