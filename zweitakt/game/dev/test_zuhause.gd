extends SceneTree
## Pruefstand fuer Zuhause und Charakter (0.2.3). Aufruf: cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_zuhause.gd [-- --laut]
## Hausliste, Auswahl auf der Karte, Zone vor dem Tor, Schnellreise, Abschleppen, Charakter, Reihenfolge vor der Runde, Netzpaket. Rueckgabewert = Zahl der Fehler.
var b: RefCounted; var g: Node; var fails := 0; var checks := 0; var laut := false
func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); b = load("res://dev/ui_buehne.gd").new(self); g = b.g; b.stelle(-104, 690); await b.bilder(3)
	var Zh: GDScript = load("res://scripts/shop/zuhause.gd"); var Fi: GDScript = load("res://scripts/bike/figur_daten.gd"); var Pa: GDScript = load("res://scripts/net/paket.gd"); var He: GDScript = load("res://scripts/shop/heimreise.gd"); var Or: GDScript = load("res://scripts/ui/orte.gd")
	print("== Hausliste"); var l: Array = Zh.liste(); var geo: Node = root.get_node("Geo"); ok("Ueber tausend Haeuser zur Wahl", l.size() > 1000, str(l.size())); var weit := 0; var namen := 0; var garage := 0; var nr := {}
	for h: Array in l:
		nr[int(h[0])] = true; if Zh.mit_garage(h): garage += 1
		if Zh.ort(h).distance_to(Vector2(h[1], h[2])) > 32.0: weit += 1
		for w: String in str(h[3]).split(" "): if w.is_valid_int(): namen += 1
	ok("Jedes Haus nur einmal", nr.size() == l.size()); ok("Garage steht am Haus", weit == 0, str(weit)); ok("Nirgends eine Hausnummer", namen == 0, str(namen)); ok("Die meisten haben eine Garage", garage > l.size() * .7, str(garage))
	ok("Eintrag hat genau acht Werte", l.all(func(h: Array) -> bool: return h.size() == 8))
	print("== Ohne Zuhause"); g.state.erase("zuhause"); g.state.erase("figur"); ok("Kein Zuhause", not Zh.da() and Zh.platz().is_empty()); ok("Heimweg fuehrt zum Schuppen", He.id() == "werkstatt" and He.ziel() == He.ort())
	for kaputt: Variant in [{}, {haus = "3"}, {haus = -5}, {haus = 9999999}, "x", 7, null, {haus = null}, [1]]: g.state.zuhause = kaputt; ok("Kaputter Wert schadet nicht", not Zh.da(), str(kaputt))
	g.state.erase("zuhause"); ok("Unbekanntes Haus wird abgelehnt", not Zh.setze(-1) and not g.state.has("zuhause"))
	print("== Haus aussuchen"); var fertig := []; var s: Control = b.ui.oeffne("hauswahl", {danach = func() -> void: fertig.append(1)}); await b.bilder(6); ok("Alle Haeuser auf der Karte", s._sichtbar().size() == l.size())
	ok("Vorher nichts gewaehlt", s._wahl.is_empty()); s._nimm(); ok("Ohne Wahl passiert nichts", not Zh.da() and fertig.is_empty()); s.blaettern(1); ok("Such mir eins aus: mit Garage", not s._wahl.is_empty() and s._wahl.garage)
	var q: Dictionary = s._h[17]; s._zoom = 2.0; s._zz = 2.0; s._mitte = q.pos; var n: Dictionary = s._naechster(s._zu_bild(q.pos)); ok("Antippen trifft das Haus", n.get("id", "") == q.id, str(n.get("id")))
	s._waehle(q); s._nimm(); await b.bilder(4); ok("Haus genommen und weiter", Zh.da() and int(g.state.zuhause.haus) == q.nr and fertig.size() == 1); s._nimm(); ok("Nur einmal weiter", fertig.size() == 1); ok("Karte ist zu", b.ui.oberster() != s)
	print("== Platz und Heimweg"); var p: Array = Zh.platz(); var h2: Array = Zh.haus(); var tor := Vector2(h2[5], h2[6]); ok("Platz liegt vor dem Tor", absf(p[0].distance_to(tor) - 2.6) < .01); var vorn := Vector2(-sin(p[1]), -cos(p[1])); ok("Nase zeigt weg vom Tor", vorn.dot((p[0] - tor).normalized()) > .99)
	var p2: Array = Zh.platz([p[0]]); ok("Steht da einer, eins weiter", p2[0].distance_to(p[0]) > 1.6); ok("Heimweg fuehrt nach Hause", He.id() == "zuhause" and He.hat() and He.ziel().distance_to(p[0]) < .01)
	var o: Array = Or.liste().filter(func(x: Dictionary) -> bool: return x.id == "zuhause"); ok("Einmal auf der Karte", o.size() == 1 and o[0].pos.distance_to(p[0]) < .01); Zh.setze(int(l[40][0])); o = Or.liste().filter(func(x: Dictionary) -> bool: return x.id == "zuhause"); ok("Nach dem Umzug nur der neue Ort", o.size() == 1 and o[0].pos.distance_to(Zh.ort()) < .01)
	ok("Zone fuehrt in die Garage", b.ui.ZONEN.get("zuhause", [""])[0] == "garage")
	print("== Charakter"); var f: Dictionary = Fi.pruefe({jacke = "#A01a17", hose = "rot", helm = "#12345", helm_art = "krone", haut = "dunkel", lack = "matt", fremd = 5}); ok("Nur gueltige Werte", f.jacke == "#a01a17" and f.hose == "" and f.helm == "" and f.helm_art == "integral" and f.haut == "dunkel" and f.matt and not f.metallic and not f.has("fremd"), str(f))
	for kaputt: Variant in [null, 3, "x", [], {jacke = {}, helm_art = 2, haare = null}]: ok("Kaputte Figur wird zur Standardfigur", Fi.pruefe(kaputt) == Fi.pruefe({}), str(kaputt))
	ok("Pruefen aendert nichts mehr", Fi.pruefe(f) == f); s = b.ui.oeffne("figur", {danach = func() -> void: fertig.append(2)}); await b.bilder(6); ok("Bildschirm offen, noch nichts gespeichert", not Fi.da())
	for i in 4: s._reiter.setze(i); await b.bilder(2); ok("Rubrik %d hat etwas zum Waehlen" % i, s._erste != null and s._erste.focus_mode != Control.FOCUS_NONE)
	s._look(load("res://scripts/bike/rider.gd").LOOKS[4]); s.d.haare = "blond"; ok("Fahrer auf der Buehne traegt es", s.r.helm_art == "jet"); s._nimm(); await b.bilder(3); ok("Gespeichert und weiter", Fi.da() and g.state.figur.helm_art == "jet" and g.state.figur.haare == "blond" and g.state.helm == "jet" and fertig[-1] == 2)
	print("== Netz"); var c: Dictionary = g.stock_config("s51"); c.figur = g.state.figur; var r: Dictionary = Pa.cfg_raus(c); ok("Figur geht mit raus", r.get("figur") == g.state.figur); var an: Dictionary = Pa.cfg(JSON.parse_string(JSON.stringify(r)), g); ok("Kommt gleich an", an.get("figur") == g.state.figur, str(an.get("figur")))
	r.figur = {jacke = "javascript", helm_art = ["x"]}; ok("Muell vom Mitspieler wird sauber", Pa.cfg(r, g).figur == Fi.pruefe({})); r.erase("figur"); ok("Alte Fassung ohne Figur geht auch", not Pa.cfg(r, g).has("figur"))
	print("== Vor dem ersten Spielstand"); var alt: Dictionary = g.state.duplicate(true); g.leer(); g.vorab = {}; ok("Nichts da", not Zh.da() and not Fi.da()); Fi.nimm({haut = "braun", helm_art = "jet"}); Zh.setze(int(l[3][0])); ok("Beides gemerkt, kein Spielstand", Zh.da() and Fi.da() and not g.has_save()); g.start_new({moped = "beta"})
	ok("Neues Spiel nimmt beides mit", int(g.state.zuhause.haus) == int(l[3][0]) and g.state.figur.haut == "braun" and g.state.helm == "jet" and g.state.current == "beta" and g.vorab.is_empty()); g.start_new({moped = "s51"}); ok("Naechstes neues Spiel faengt leer an", not Zh.da() and not Fi.da())
	print("== Reihenfolge online"); var lo: Control; b.ui.im_spiel = false; g.leer(); lo = b.ui.oeffne("lobby"); await b.bilder(4); var folge := []; var noch := 0
	while lo._erst(func() -> void: pass) and noch < 5:
		noch += 1; await b.bilder(5); var x: Control = b.ui.oberster(); var weg: String = x.get_script().resource_path.get_file().get_basename(); folge.append(weg)
		match weg:
			"figur": x._nimm()
			"hauswahl": x.blaettern(1); x._nimm()
			"startwahl": g.start_new({moped = "s51"}); lo._hierher(func() -> void: pass)
		await b.bilder(4)
	ok("Charakter, Haus, Moped, dann los", folge == ["figur", "hauswahl", "startwahl"], str(folge)); b.ui.schliesse_alle(); g.state = alt
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
