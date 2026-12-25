extends SceneTree
## Pruefstand fuer die Freundesliste (net/freunde.gd): drei Spieler in einem Prozess (1 = Gastgeber, 2 und 3 = Gaeste), nachgebauter Nachrichtendienst. Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_freunde.gd [-- --laut]
const PORT := 24791
class Netz extends Node:
	signal player_joined(nr: int)
	signal player_left(nr: int)
	const MAX := 8
	var online := false; var gastgeber := false; var ich := 0; var players := {}; var runde := {name = "Runde von Anna", max = 8, privat = false}; var _lauf := 0; var _pid := {}; var code := "K7Q-M3X"; var alle := {}; var fr: Node; var mit := []
	func my_code() -> String: return code
	func _name() -> String: return players[ich].name if players.has(ich) else "Weg"
	func _an(p: int, d: Dictionary, _s := true) -> void: var j: Dictionary = JSON.parse_string(JSON.stringify(d)); mit.append(d); alle[p].fr.nachricht.call_deferred(ich, j)
	func an_alle(d: Dictionary, _s := true, ausser := 0) -> void: for p: int in _pid: if p != ausser: _an(p, d)
var fails := 0; var checks := 0; var n := {}; var py := 0; var laut := false
func _initialize() -> void: _run.call_deferred()
func ok(t: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", t, info])
func bis(s: float, c: Callable) -> bool:
	var e := Time.get_ticks_msec() + int(s * 1000); while Time.get_ticks_msec() < e: await process_frame; if c.call(): return true
	return c.call()
func ruf(weg: String, post := true) -> String:
	var h := HTTPClient.new(); h.connect_to_host("127.0.0.1", PORT); while h.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING]: h.poll(); OS.delay_msec(1)
	if h.get_status() != HTTPClient.STATUS_CONNECTED: return ""
	h.request(HTTPClient.METHOD_POST if post else HTTPClient.METHOD_GET, weg, ["Content-Length: 0"] if post else []); while h.get_status() == HTTPClient.STATUS_REQUESTING: h.poll(); OS.delay_msec(1)
	var b := PackedByteArray(); while h.get_status() == HTTPClient.STATUS_BODY: h.poll(); b.append_array(h.read_response_body_chunk())
	return b.get_string_from_utf8()
func spieler(nr: int) -> Node:
	var x := Netz.new(); x.ich = nr; x.alle = n; n[nr] = x; root.add_child(x); var f: Node = load("res://scripts/net/freunde.gd").new(); f.net = x; f.datei = "user://freunde_test%d.json" % nr; if FileAccess.file_exists(f.datei): DirAccess.remove_absolute(f.datei)
	x.fr = f; x.add_child(f); f.dienst = "http://127.0.0.1:%d" % PORT; return x
func runde(an: Array) -> void:                                                                # alle aus der Liste sind zusammen in einer Runde
	for nr: int in an: n[nr].players = {}; n[nr]._lauf += 1; n[nr].gastgeber = nr == 1; n[nr]._pid = {}; for q: int in an: n[nr].players[q] = {nr = q, name = ["", "Anna", "Ben", "Cem"][q], farbe = Color.RED}; if nr == 1 and q != 1: n[1]._pid[q] = q
	for nr: int in an: n[nr].online = true; n[nr].player_joined.emit(nr); for q: int in an: if q != nr: n[nr].player_joined.emit(q)
func ende(an: Array) -> void: for nr: int in an: n[nr].online = false; n[nr].players = {}
func f(nr: int) -> Node: return n[nr].fr
func freunde(a: int, b: int) -> void: f(a).will(b); await bis(1.0, func() -> bool: return f(b).lage(a) == "fragt"); f(b).will(a); await bis(20.0, func() -> bool: return f(a).lage(b) == "freund" and f(b).lage(a) == "freund")
func zeig(nr: int) -> void: await bis(.2, func() -> bool: return false); var z: int = f(nr).bilanz.schreiben; f(nr)._raus_t = .02; await bis(3.0, func() -> bool: return f(nr).bilanz.schreiben > z and f(nr)._warte.is_empty())          # jetzt gleich Bescheid geben statt nach 4 s
func lies(nr: int) -> Array: f(nr)._lesen_t = -99.0; f(nr).frage_ab(); await bis(4.0, func() -> bool: return f(nr).stand != "laedt"); return f(nr).liste()
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); py = OS.create_process("python3", [ProjectSettings.globalize_path("res://dev/dienst_attrappe.py"), str(PORT), "--uhr=5000"])          # die Uhr des Dienstes geht absichtlich 83 Minuten vor
	await bis(8.0, func() -> bool: return ruf("/_zahl", false) != ""); for i in [1, 2, 3]: spieler(i)
	print("== Freund werden (zwei Gaeste, der Gastgeber reicht nur weiter)"); runde([1, 2, 3]); await bis(.3, func() -> bool: return false)
	f(2).will(3); ok("Frage kommt an", await bis(20.0, func() -> bool: return f(3).lage(2) == "fragt")); ok("Karte beim Gefragten", f(3).karte().get("name", "") == "Ben" and f(3).karte().fragt, str(f(3).karte())); ok("Fragender wartet", f(2).lage(3) == "gefragt"); ok("noch keine Freunde", not f(2).gibt() and not f(3).gibt())
	f(3).will(2); ok("beide befreundet", await bis(20.0, func() -> bool: return f(2).lage(3) == "freund" and f(3).lage(2) == "freund")); ok("gleiches Geheimnis", f(2)._leute[0].p == f(3)._leute[0].p and f(2)._leute[0].k == f(3)._k and f(3)._leute[0].k == f(2)._k); ok("Gastgeber hat nichts davon", not f(1).gibt()); ok("Geheimnis lief nie offen durch die Leitung", not (str(n[1].mit) + str(n[2].mit) + str(n[3].mit)).contains(f(2)._leute[0].p))
	ok("Datei da", FileAccess.file_exists(f(2).datei)); ok("hier in der Runde", f(2).liste()[0].hier)
	print("== Gleichzeitig Ja (keine Doppelten)"); f(1).will(2); f(2).will(1); ok("Gastgeber und Gast befreundet", await bis(20.0, func() -> bool: return f(1).lage(2) == "freund" and f(2).lage(1) == "freund")); await bis(.6, func() -> bool: return false); ok("je einmal in der Liste", f(2)._leute.size() == 2 and f(1)._leute.size() == 1 and f(1).lage(2) == "freund")
	print("== Nein sagen"); f(1).will(3); await bis(20.0, func() -> bool: return f(3).lage(1) == "fragt"); f(3).nein(1); ok("Nein kommt an", await bis(2.0, func() -> bool: return f(1).lage(3) == "")); ok("Karte ist weg", f(3).karte().is_empty())
	print("== Anwesenheit"); ende([1, 2, 3]); await bis(2.0, func() -> bool: return f(3)._warte.is_empty()); ruf("/_weg"); for i in [1, 2, 3]: f(i)._liegt = false
	n[2].code = "AB3-CD4"; runde([1, 2]); await zeig(2); var l: Array = await lies(3); ok("Ben faehrt, mit Code", l.size() == 1 and l[0].da and l[0].code == "AB3CD4" and l[0].name == "Ben", str(l)); ok("Runde steht dabei", l[0].runde == "Runde von Anna" and l[0].leute == 2)
	var roh := ruf("/_zahl", false); ok("Dienst sieht weder Namen noch Code", not roh.contains("Ben") and not roh.contains("AB3CD4") and not roh.contains("Anna"), roh.left(200)); print("   eine Nachricht: %d Zeichen fuer %d Freunde" % [(JSON.parse_string(roh).da.back().message as String).length(), f(2)._leute.size()])
	ende([1, 2]); await bis(1.5, func() -> bool: return f(2)._warte.is_empty() and not f(2)._liegt); l = await lies(3); ok("nach dem Aufhoeren nicht da", not l[0].da, str(l))
	runde([1, 2]); await zeig(2); l = await lies(3); ok("wieder da", l[0].da); ruf("/_alt900"); l = await lies(3); ok("abgestuerzt: nach 13 Minuten nicht mehr da", not l[0].da, str(l))
	print("== Unsichtbar"); await zeig(2); l = await lies(3); ok("sichtbar", l[0].da); f(2).setze_unsichtbar(true); await bis(1.0, func() -> bool: return f(2)._warte.is_empty()); l = await lies(3); ok("unsichtbar", not l[0].da); var z: int = f(2).bilanz.schreiben; f(2)._raus_t = .1; await bis(.5, func() -> bool: return false); ok("schreibt nichts mehr", f(2).bilanz.schreiben == z); f(2).setze_unsichtbar(false)
	print("== Wiedersehen in einer Runde"); ende([1, 2]); await bis(.5, func() -> bool: return false); runde([1, 2, 3]); ok("erkennen sich ohne Namen", await bis(3.0, func() -> bool: return f(2).lage(3) == "freund" and f(3).lage(2) == "freund" and f(1).lage(2) == "freund")); ok("Fremde bleiben fremd", f(1).lage(3) == "" and f(3).lage(1) == "")
	print("== Loeschen"); ende([1, 2, 3]); await bis(.6, func() -> bool: return false); var altk: String = f(2)._k; f(2).loesche(f(2)._leute.filter(func(q: Dictionary) -> bool: return q.name == "Cem")[0].id); ok("Kennung gewechselt", f(2)._k != altk and f(2)._k_alt == altk); ok("nur noch Anna", f(2)._leute.size() == 1)
	runde([2, 3]); n[2].gastgeber = true; n[2]._pid = {3: 3}; n[3].alle = n; await zeig(2); l = await lies(3); ok("Geloeschter sieht nichts mehr", not l[0].da, str(l)); l = await lies(1); ok("Anna sieht Ben weiter", l[0].da, str(l)); ok("Anna kennt die neue Kennung", f(1)._leute[0].k == f(2)._k); l = await lies(1); ok("auch am neuen Platz", l[0].da)
	print("== Dienst faellt aus"); ruf("/_aus"); l = await lies(1); ok("meldet sich ab, Liste bleibt", f(1).stand == "weg" and l.size() == 1); ruf("/_an"); l = await lies(1); ok("kommt wieder", f(1).stand == "gut")
	print("== Muell"); for x: Variant in [{}, {a = 5}, {a = "gruss", h = "x"}, {a = "gruss", z = "0123456789abcdef", h = [1, null, {}]}, {a = "will", k = "nix"}, {a = "paar", c = "AAAA"}, {a = "fertig", c = "=="}, {a = "neu", c = ""}, {a = "will", k = "x".repeat(5000)}]: f(2).nachricht(3, x)
	ok("Muell stoert nicht", f(2)._leute.size() == 1); ok("Stueck an falscher Stelle gilt nicht", f(2)._auf(f(2)._leute[0].p, f(2)._zu(f(2)._leute[0].p, {a = 1}, "da"), "neu").is_empty() and not f(2)._auf(f(2)._leute[0].p, f(2)._zu(f(2)._leute[0].p, {a = 1}, "da"), "da").is_empty())
	print("== Datei"); f(1)._laden(); ok("laedt wieder", f(1)._leute.size() == 1 and f(1)._leute[0].name == "Ben"); var d := FileAccess.open(f(1).datei, FileAccess.WRITE); d.store_string("{kaputt"); d.close(); f(1)._laden(); ok("kaputte Datei: leer statt Absturz", f(1)._leute.is_empty() and f(1)._k.length() == 32)
	print("   15 Freunde: %d Zeichen (hoechstens 4096)" % _gross()); ok("15 Freunde passen in eine Nachricht", _gross() <= 4096)
	var t := Time.get_ticks_msec(); f(2)._liegt = true; f(2)._tschuess(); print("   Abmelden beim Schliessen: %d ms" % (Time.get_ticks_msec() - t)); print("\n%d Pruefungen, %d Fehler" % [checks, fails])
	for i in [1, 2, 3]: DirAccess.remove_absolute(f(i).datei)
	OS.kill(py); quit(mini(fails, 100))
func _gross() -> int:
	var fr: Node = f(2); var l := []; for i in 15: l.append({id = "", name = "", k = fr._zufall(16), p = fr._zufall(32)})
	return fr._stuecke(l, {n = "Maximilian Muster1", b = 780, c = "K7QM3X", r = "Runde von Maximilian Mu", a = 8, neu = ""}).length()
