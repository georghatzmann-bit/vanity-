extends SceneTree
## Pruefstand fuer den Hinweis "Neue Version da" (net/fassung.gd, ui/neuversion.gd), ohne Grafik und ohne Internet: Ein kleiner Server auf diesem Rechner spielt GitHub.
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --path . --script res://dev/test_fassung.gd [-- --laut]
## Prueft: Versionen vergleichen, kaputte Antworten, Umleitung, tote Leitung, haengender Server (Start wartet nie), was gesendet wird, Launcher finden, Bildschirm, Online-Sperre, Startwahl vom Launcher.
var F: GDScript; var b: RefCounted; var fails := 0; var checks := 0; var laut := false; var srv: Server
class Server extends RefCounted:
	var s := TCPServer.new(); var l: Array = []; var antwort := {}; var anfragen: Array[String] = []; var offen := []; var tor := 0
	func auf() -> void: for p in range(24901, 24960): if s.listen(p, "127.0.0.1") == OK: tor = p; return
	func takt() -> void:
		while s.is_connection_available(): l.append({c = s.take_connection(), t = ""})
		for x: Dictionary in l.duplicate():
			x.c.poll(); var n: int = x.c.get_available_bytes(); if n > 0: x.t += (x.c.get_data(n)[1] as PackedByteArray).get_string_from_utf8()
			if x.t.contains("\r\n\r\n"):
				anfragen.append(x.t); l.erase(x); var pfad: String = str(x.t).get_slice(" ", 1).get_slice("?", 0); var a: Variant = antwort.get(pfad); if a == null: x.c.put_data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer()); continue
				if a is String and a == "stumm": offen.append(x.c); continue          # Leitung bleibt offen, es kommt nie etwas
				if a is Array: x.c.put_data(("HTTP/1.1 302 Found\r\nLocation: %s\r\nContent-Length: 0\r\nConnection: close\r\n\r\n" % a[0]).to_utf8_buffer()); continue
				var r := str(a).to_utf8_buffer(); x.c.put_data(("HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % r.size()).to_utf8_buffer()); x.c.put_data(r)
func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); F = load("res://scripts/net/fassung.gd"); srv = Server.new(); srv.auf()
	_vergleich(); _adresse(); await _netz(); _launcher(); await _bild(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func _vergleich() -> void:
	print("== Vergleichen"); for q: Array in [["0.2.3", "0.2.2", true], ["0.2.2", "0.2.2", false], ["0.2.1", "0.2.2", false], ["0.2.10", "0.2.9", true], ["0.3", "0.2.9", true], ["1.0", "0.9.9.9", true], ["0.2", "0.2.0", false], ["0.2.0.1", "0.2", true]]: ok("%s neuer als %s = %s" % q, F.neuer(q[0], q[1]) == q[2])
	for t: String in ["", "x", "[]", "{}", "{\"version\":3}", "{\"version\":\"abc\"}", "{\"version\":\"1.2; calc\"}", "{\"version\":\"99999.1\"}", "<html>Anmelden</html>", "{\"version\":\"1\"}", "{\"version\":[\"9.9\"]}"]: ok("Unsinn zaehlt nicht: " + t, F.lies(t) == "", F.lies(t))
	ok("echte Datei", F.lies("{\"format\":2,\"name\":\"X\",\"version\":\"0.2.3\",\"neu\":[]}") == "0.2.3"); ok("eigene Nummer steht im Projekt", F.lies("{\"version\":\"%s\"}" % F.meine()) == F.meine(), F.meine())
	var P: GDScript = load("res://scripts/net/paket.gd"); ok("Freund neuer: ich muss aktualisieren", F.streit(P.PROTO + 1) == F.NEU); ok("Freund aelter: er muss", F.streit(P.PROTO - 1) == F.ALT and F.streit(0) == F.ALT)
func _adresse() -> void:
	print("== Dieselbe Datei wie der Launcher"); var p := ProjectSettings.globalize_path("res://").path_join("../installer/paket.json"); if not FileAccess.file_exists(p): print("   (paket.json liegt hier nicht, uebersprungen)"); return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p)); ok("Adresse", F.ADRESSE == "%s/%s/manifest.json" % [d.basis, d.fest], F.ADRESSE); ok("Seite", F.SEITE == d.seite); ok("verschluesselt", F.ADRESSE.begins_with("https://"))
## Fragt und misst dabei das laengste Bild: Der Start darf davon nichts merken
func _frage(wo: String, sek := 9.0) -> Array:
	F.neueste = ""; var n: Node = F.new(); root.add_child(n); var da := []; n.neu_da.connect(func(v: String) -> void: da.append(v)); await process_frame
	var t := Time.get_ticks_msec(); n.frage(wo); var auf := Time.get_ticks_msec() - t; var lang := 0; var u := Time.get_ticks_usec()
	while n.ergebnis == "" and Time.get_ticks_msec() - t < sek * 1000.0: srv.takt(); await process_frame; lang = maxi(lang, Time.get_ticks_usec() - u); u = Time.get_ticks_usec(); OS.delay_msec(4)
	var e: String = n.ergebnis; var ms := Time.get_ticks_msec() - t; n.queue_free(); await process_frame; return [e, da, ms, maxf(auf, lang * .001)]
func _netz() -> void:
	print("== Fragen"); var h := "http://127.0.0.1:%d" % srv.tor; var g: Node = root.get_node("Game"); g.settings.name = "Geheimname"
	var o := OS.get_executable_path().get_file(); print("   ", o, " ", F.meine()); srv.antwort = {"/neu": "{\"version\":\"9.9.9\"}", "/gleich": "{\"version\":\"%s\"}" % F.meine(), "/alt": "{\"version\":\"0.1.0\"}", "/html": "<html>Bitte anmelden</html>", "/um": [h + "/neu"], "/kreis": [h + "/kreis"], "/stumm": "stumm"}
	var r := await _frage(h + "/neu"); ok("neuere Version wird gemeldet", r[0] == "neu" and r[1] == ["9.9.9"] and F.neueste == "9.9.9" and F.veraltet(), str(r)); var a: String = srv.anfragen[-1]
	ok("nichts Persoenliches in der Anfrage", not a.to_lower().contains("geheimname"), a.replace("\r\n", " | ")); var kopf := Array(a.split("\r\n")).slice(1).filter(func(z: String) -> bool: return ":" in z).map(func(z: String) -> String: return z.get_slice(":", 0).to_lower()); ok("nur die ueblichen Zeilen", kopf.all(func(z: String) -> bool: return z in ["host", "user-agent", "cache-control", "accept", "accept-encoding", "connection"]), str(kopf)); ok("Name des Programms, sonst nichts", "User-Agent: ZWEITAKT\r\n" in a)
	r = await _frage(h + "/gleich"); ok("gleiche Version: nichts", r[0] == "gleich" and r[1] == [] and not F.veraltet(), str(r)); r = await _frage(h + "/alt"); ok("aeltere im Netz: nichts", r[0] == "gleich", str(r)); r = await _frage(h + "/um"); ok("Umleitung wie bei GitHub", r[0] == "neu", str(r))
	for w: String in ["/html", "/fehlt", "/kreis"]: r = await _frage(h + w); ok("%s: nichts passiert" % w, r[0] == "nichts" and r[1] == [], str(r))
	r = await _frage("http://127.0.0.1:9/x"); ok("niemand da: nichts passiert", r[0] == "nichts" and r[2] < 5000, str(r)); r = await _frage("https://gibt-es-nicht.invalid"); ok("kein Internet: nichts passiert", r[0] == "nichts", str(r))
	r = await _frage("http://127.0.0.1:9"); ok("Adresse ohne Pfad: nichts passiert", r[0] == "nichts", str(r))
	# Mit HTTPRequest und use_threads stand hier das ganze Spiel fuer immer, sobald die Frist um war: Darum gibt es net/holen.gd
	r = await _frage(h + "/stumm"); ok("haengender Server: nach %.0f s ist Schluss" % F.FRIST, r[0] == "nichts" and r[2] > 4000 and r[2] < 8500, "%d ms" % r[2]); ok("und das Bild steht dabei nie", r[3] < 60.0, "laengstes Bild %.1f ms" % r[3])
	var weg: Node = F.new(); root.add_child(weg); weg.frage(h + "/stumm"); await process_frame; srv.takt(); var t0 := Time.get_ticks_msec(); weg.queue_free(); await process_frame; await process_frame; ok("Spiel zu, waehrend der Server haengt: geht sofort", Time.get_ticks_msec() - t0 < 400, "%d ms" % (Time.get_ticks_msec() - t0))
	var n: Node = F.new(); root.add_child(n); ok("Pruefstaende fragen nicht von selbst", n.ergebnis == "nichts"); n.free()
func _launcher() -> void:
	print("== Launcher finden"); var o := OS.get_user_data_dir() + "/Mit Leerzeichen ä"; DirAccess.make_dir_recursive_absolute(o); var p: String = o + "/" + F.NAME; var f := FileAccess.open(p, FileAccess.WRITE); f.store_string("x"); f.close(); if FileAccess.file_exists(F.MERK): DirAccess.remove_absolute(F.MERK)
	ok("ohne Hinweis: keiner da", F.launcher() == "", F.launcher()); F._merken(p); ok("gemerkter Pfad", F.launcher() == p, F.launcher()); var g := o + "/boese.exe"; f = FileAccess.open(g, FileAccess.WRITE); f.store_string("x"); f.close(); F._merken(g); ok("anderes Programm wird nie gestartet", F.launcher() == p)
	var zwei := o + "/ZWEITAKT-Launcher (1).exe"; DirAccess.rename_absolute(p, zwei); F._merken(zwei); ok("zweimal geladen: (1) im Namen geht auch", F.launcher() == zwei, F.launcher()); DirAccess.remove_absolute(zwei); ok("verschwunden: keiner da", F.launcher() == "", F.launcher()); DirAccess.remove_absolute(g); DirAccess.remove_absolute(F.MERK)
	OS.set_environment("LOCALAPPDATA", o.replace("/", "\\")); var std := o + "/Programs/ZweitaktHeimsheim"; DirAccess.make_dir_recursive_absolute(std); f = FileAccess.open(std + "/" + F.NAME, FileAccess.WRITE); f.store_string("x"); f.close(); ok("ueblicher Ordner", F.launcher() == std + "/" + F.NAME, F.launcher()); DirAccess.remove_absolute(std + "/" + F.NAME)
func _text() -> String: return " ".join(b.ui.oberster().find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
func _knoepfe() -> Array: return b.ui.oberster().find_children("*", "Button", true, false).map(func(k: Button) -> String: return str(k.get("titel")))
func _bild() -> void:
	print("== Bildschirm"); b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); var u: Node = b.ui; u.im_spiel = false; u.show_menu(); await b.warte(.3); F.neueste = ""
	var n: Node = F.new(); root.add_child(n); await b.warte(.5); ok("ohne neue Version: Menue bleibt", u.oberster().name == "menue"); F.neueste = "9.9.9"; n.ergebnis = "neu"; await b.warte(.6); var s: Control = u.oberster(); ok("Hinweis kommt im Hauptmenue", s.name == "neuversion", s.name); if s.name != "neuversion": return
	var t := _text
	ok("Text", "Neue Version da" in t.call() and "Bitte im Launcher aktualisieren." in t.call() and "9.9.9" in t.call(), t.call())
	var kn := _knoepfe
	ok("Knoepfe", kn.call() == ["Launcher öffnen", "Trotzdem allein spielen"], str(kn.call())); ok("Launcher ist ausgewaehlt", root.gui_get_focus_owner() == s._los)
	for g: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]: root.size = g; await b.bilder(3); var bild := Rect2(Vector2.ZERO, s.size); ok("passt auf %s" % g, s.find_children("*", "Button", true, false).all(func(k: Button) -> bool: return bild.encloses(k.get_global_rect())) and s.find_children("*", "Label", true, false).all(func(k: Label) -> bool: return bild.encloses(k.get_global_rect())))
	u.zurueck(); await b.warte(.5); ok("allein spielen: zurueck im Menue, kommt nicht wieder", u.oberster().name == "menue", u.oberster().name); u.open_lobby(); await b.warte(.3); s = u.oberster(); ok("Online: erst aktualisieren", s.name == "neuversion", s.name); ok("ohne Trotzdem", kn.call() == ["Launcher öffnen", "Zurück"], str(kn.call())); ok("sagt, warum", "Online geht es nur" in t.call(), t.call())
	u.zurueck(); await b.warte(.4); F.neueste = ""; u.open_lobby(); await b.warte(.3); s = u.oberster(); ok("Mit der neuesten Version geht die Lobby auf", s.name == "lobby"); ok("Sie heisst Online", "online" in str(t.call()).to_lower() and not "mehrspieler" in str(t.call()).to_lower(), str(t.call()).left(120))
	for q: Array in [[F.NEU, "Launcher öffnen"], [F.ALT, "Noch einmal versuchen"]]: s._fehler = q[0]; s._ziel_code = "K7QM3X"; s.seite = "fehler"; s._baue(); await b.bilder(3); ok("Andere Version beim Beitreten: %s" % q[1], q[0] in t.call() and q[1] in kn.call(), str(kn.call()))
	n.queue_free(); u.schliesse_alle(); b.zurueck()
