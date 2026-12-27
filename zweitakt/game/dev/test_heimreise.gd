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
class Fuss extends Node3D:
	var aktiv := true; var tanken: Node = null; var weit := 2.0; const BRINGEN := 15; var st := preload("res://scripts/bike/bike_state.gd").new()
	func moped_ort() -> Vector3: return global_position + Vector3(weit, 0, 0)
	func holen_preis() -> int: return 12
	func geht_ab() -> String: return ""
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
## Fund 27.12.: "Dorthin führen" zeigte 7 m neben das Tor, war 14 m vorher weg und sagte nichts vom Hupen. Jetzt: genau vor das Tor, das Ziel bleibt bis davor stehen, dann steht da, was zu tun ist
func _fuehren(u: Node) -> void:
	print("== Den Schuppen finden"); var tor: Vector2 = H.ort(); ok("Punkt kommt vom Tor selbst", tor.distance_to(Vector2(518, -1219.3)) < .1, str(tor)); ok("Handy sagt, dass man hupen muss", "hup zweimal" in _text().to_lower(), _text().left(200))
	var kn := _knopf("Dorthin führen"); if kn: kn.pressed.emit()
	await b.warte(.3); ok("Handy: Ziel genau vor dem Tor", u.hud.ziel.distance_to(tor) < .1, str(u.hud.ziel)); await _ankunft(u, tor, "Handy")
	u.schliesse_alle(); u.open_map(); await b.warte(.5); var k: Control = u.oberster(); var o: Dictionary = k._orte.filter(func(q: Dictionary) -> bool: return q.id == "werkstatt")[0]; k._waehle(o); await b.bilder(3); ok("Karte sagt, dass man hupen muss", "hup zweimal" in _text().to_lower(), _text().left(200))
	k._ziel_an(o); var z: Vector2 = u.hud.ziel; u.schliesse_alle(); await b.warte(.3); await _ankunft(u, z, "Karte")
func _ankunft(u: Node, z: Vector2, wo: String) -> void:
	meld.clear(); b.p.global_position = Vector3(z.x, 55.0, z.y + 9.0); await b.warte(.3); ok(wo + ": 9 m davor steht das Ziel noch", u.hud.ziel != Vector2.INF and meld.is_empty(), str(meld))
	b.p.global_position = Vector3(z.x, 55.0, z.y + 3.0); await b.warte(.3); ok(wo + ": davor kommt der Satz mit dem Hupen", u.hud.ziel == Vector2.INF and meld.any(func(t: String) -> bool: return t.begins_with("Angekommen") and "Hup zweimal" in t), str(meld))
	var st: Node = get_first_node_in_group("spaetschicht"); var alt: int = st.zustand; st.zustand = 1; ok(wo + ": Tor schon offen, dann nicht mehr vom Hupen reden", "Fahr rein" in H.hupen(), H.hupen()); st.zustand = alt
	var zg: GDScript = load("res://scripts/ui/zeichnen.gd"); var tast: String = H.hupen(); zg.gamepad = true; ok(wo + ": Gamepad zeigt den eigenen Knopf", H.hupen() != tast, H.hupen()); zg.gamepad = false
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
	print("== Moped faehrt nicht")          # Fund 27.12.: mit festem Motor und leerem Tank war die Schnellreise gratis. Jetzt steht an derselben Stelle das Abschleppen mit Preis
	await _weg(); var v: Node = b.p.verschleiss; ok("faehrt: keine Hilfe noetig", H.hilfe().is_empty() and H.grund() == "", H.grund()); v.fest = true; ok("fester Motor: keine Schnellreise", "fährt nicht" in H.grund() and not H.los(u), H.grund()); ok("... aber Abschleppen mit Preis", H.hilfe().get("preis", 0) == 35)
	u.open_map(); await b.warte(.5); k = u.oberster(); ok("auch nicht woandershin", "fährt nicht" in k.reise_grund(e), k.reise_grund(e)); k._waehle(k._orte.filter(func(q: Dictionary) -> bool: return q.id == "werkstatt")[0]); await b.bilder(3); var hk: Array = k.find_children("*", "Button", true, false).filter(func(q: Button) -> bool: return str(q.get("titel")).begins_with("Abschleppen lassen") and q.is_visible_in_tree()); ok("Karte: Knopf Abschleppen mit Preis", hk.size() == 1 and "35 €" in hk[0].titel, str(hk.map(func(q: Button) -> String: return q.titel))); if hk.size() == 1: hk[0].pressed.emit()
	ok("... und er ruft den Transporter", v.geholt == 1 and b.p.global_position.z > 0.0); u.schliesse_alle(); await b.warte(.4)
	for seite: String in ["karte", "teile", "mopeds"]:
		u.open_phone(seite); await b.warte(.5); var q: Control = u.oberster()._finde({karte = "heim", teile = "hilfe", mopeds = "x:s51"}[seite]); ok("Handy %s: Eintrag da" % seite, q != null); if q: q.grab_focus(); await b.bilder(3)
		ok("Handy %s: Pannenhilfe" % seite, _knopf("Pannenhilfe rufen") != null and not _knopf("Pannenhilfe rufen").disabled and _knopf("Zur Garage") == null, _text().left(160)); u.schliesse_alle(); await b.warte(.3)
	v.fest = false; b.p.klemmer = 12.0; ok("Kolben klemmt: erst abkuehlen", "abkühlen" in H.grund() and H.hilfe().is_empty(), H.grund()); b.p.klemmer = 0.0; b.p.st.tank = 0.0; ok("Tank leer: keine Schnellreise, aber Abschleppen", "Tank" in H.grund() and not H.hilfe().is_empty(), H.grund()); b.p.st.tank = -1.0; ok("Kein Tank (E Ride): geht", H.grund() == "", H.grund()); b.p.st.tank = 1.0
	var fu := Fuss.new(); root.add_child(fu); var fu0: Variant = g.fuss; g.fuss = fu; ok("zu Fuss: keine Schnellreise, sie holen euch beide", "Moped" in H.grund() and not H.hilfe().is_empty(), H.grund()); u.hud.auftrag = b.auftrag(); ok("... aber nicht mit Ladung und heilem Moped", H.hilfe().is_empty()); u.hud.auftrag = {}
	v.fest = true; u.open_phone("mopeds"); await b.warte(.5); u.oberster()._finde("x:s51").grab_focus(); await b.bilder(3); ok("zu Fuss neben dem festen Moped: Pannenhilfe statt Herbringen", _knopf("Pannenhilfe rufen") != null and _knopf("Moped herbringen lassen") == null, _text().left(200)); fu.weit = 400.0; u.oberster()._zeige("mopeds"); await b.bilder(3); u.oberster()._finde("x:s51").grab_focus(); await b.bilder(3); ok("weit weg: beides", _knopf("Pannenhilfe rufen") != null and _knopf("Moped herbringen lassen") != null, _text().left(200)); u.schliesse_alle(); v.fest = false; g.fuss = fu0; fu.queue_free(); await b.warte(.4)
	print("== Handy"); await _weg(); u.open_phone("karte"); await b.warte(.6); var h: Control = u.oberster(); var po: Control = h._finde("heim"); ok("Zeile im Handy mit Preis", po != null and po.titel == "Zur Garage" and po.rechts == "kostenlos", str(po.get("rechts"))); h._finde("heim").grab_focus(); await b.bilder(3); kn = _knopf("Zur Garage"); ok("Knopf im Handy", kn != null and not kn.disabled); ok("sagt, was es online kostet", "Online kostet es 15 €" in _text())
	vor = int(g.state.money); if kn: kn.pressed.emit()
	ok("allein kostenlos", vor == int(g.state.money)); await b.warte(1.6); ok("und hingereist", b.p.ziel.z < -1200.0, str(b.p.ziel))
	await _weg(); g.state.spaetschicht.entdeckt = false; u.open_phone("karte"); await b.warte(.6); u.oberster()._finde("heim").grab_focus(); await b.bilder(3); ok("noch keine Werkstatt: nur ein Tipp und der Weg", _knopf("Zur Garage") == null and _knopf("Dorthin führen") != null and "McDonald's" in _text(), _text().left(200))
	await _fuehren(u)
	u.schliesse_alle(); b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
