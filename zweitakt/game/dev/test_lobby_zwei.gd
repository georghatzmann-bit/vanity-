extends SceneTree
## ZWEI SPIELER, ZWEI PROZESSE: echte Lobby (ui/lobby.gd), echtes Netz (net/net.gd), echte Freundesliste, nachgebaute Dienste. Ohne Welt, darum klein und schnell.
## Gestartet von dev/test_lobby_zwei.sh (baut zwei Rechner in einem eigenen Netz auf). Rollen: --rolle=anton (macht auf) | mia (kommt mit --beitreten=CODE, spaeter mit einem Klick auf den Freund)
var b: RefCounted; var n: Node; var a := {}; var fehl := 0; var zahl := 0; var meld := []; var o := ""
func _initialize() -> void: _run.call_deferred()
func ok(was: String, gut: bool, dazu := "") -> void: zahl += 1; fehl += int(not gut); print("%s  %s  %s" % ["gut " if gut else "FEHL", was, dazu])
func bis(f: Callable, s: float) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		if f.call(): return true
		await process_frame
	return bool(f.call())
func setze(k: String, v := "1") -> void: var d := FileAccess.open(o + k, FileAccess.WRITE); d.store_string(v); d.close()
func warte_auf(k: String, s := 60.0) -> String: await bis(func() -> bool: return FileAccess.file_exists(o + k) and FileAccess.get_file_as_string(o + k) != "", s); return FileAccess.get_file_as_string(o + k) if FileAccess.file_exists(o + k) else ""
func lobby() -> Control: var s: Control = b.ui.oberster(); return s if s and s.get("_platz") != null and s.has_method("_join") else null
func knopf(titel: String) -> BaseButton:
	var s := lobby(); if s: for k: Node in s.find_children("*", "BaseButton", true, false): if str(k.get("titel")) == titel and k.is_visible_in_tree() and not k.disabled: return k
	return null
func wer(w: String) -> BaseButton:
	var s := lobby(); if s: for k: Node in s.find_children("*", "BaseButton", true, false): if str(k.get_meta("wer", "")) == w and not k.disabled: return k
	return null
func fahre() -> void:                        # macht im echten Spiel main.gd
	b.g.in_menu = false; if not b.ui.im_spiel: b.ui.start_game()
	b.ui.schliesse_alle(); await b.warte(.4)
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	o = a.ordner + "/"; var ich: String = a.rolle; b = load("res://dev/ui_buehne.gd").new(self); b.g.settings.name = {anton = "Anton", mia = "Mia"}[ich]; b.g.state.erase("frisch"); b.g.state.angebot_022 = true; b.g.state.angebot_025 = true          # die einmalige Frage nach einem neuen Moped (0.2.2) kaeme sonst vor der Runde dazwischen; die prueft test_startwahl
	load("res://scripts/bike/figur_daten.gd").nimm({}); var zh: GDScript = load("res://scripts/shop/zuhause.gd"); zh.setze(int(zh.liste()[0 if ich == "anton" else 5][0]))          # Charakter und Haus kommen seit 0.2.3 vor der ersten Runde, die prueft dev/test_zuhause.gd
	root.get_node("Events").net_status.connect(func(t: String, g: bool) -> void: meld.append([t, g])); b.ui.start_multiplayer.connect(func(_m: String, _c: String, _p: String) -> void: fahre())
	n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; root.add_child(n); await b.bilder(3)
	await b.ui.show_menu(); await call("_" + ich); ok("Keine Karteileichen im Netz", true); n.leave(); await b.warte(.8); n.queue_free(); await b.bilder(2); print("%s: %d Pruefungen, %d Fehler" % [ich, zahl, fehl]); setze("fertig_" + ich, str(fehl)); b.zurueck(); quit(mini(fehl, 100))

## ANTON macht auf
func _anton() -> void:
	b.ui.open_lobby(); await b.warte(.5); ok("Lobby offen", lobby() != null); var t := Time.get_ticks_msec(); var k := knopf("Runde aufmachen"); ok("Grosser Knopf da und mit einem Klick erreichbar", k != null and k.has_focus()); k.pressed.emit()
	ok("Runde offen", await bis(func() -> bool: return n.online and lobby() and lobby()._leute != null, 6), "%d ms vom Klick bis zum Code" % (Time.get_ticks_msec() - t)); ok("Kurzer Code", n.my_code().length() == 7, n.my_code()); await bis(func() -> bool: return n.internet != "", 8); print("Internet: ", n.internet, " ", n.grund)
	knopf("Einladung kopieren").pressed.emit(); ok("Einladung fertig", n.my_code() in str(lobby().get_meta("kopiert", "")) and "ZWEITAKT-Launcher.exe" in str(lobby().get_meta("kopiert", "")))
	knopf("Losfahren").pressed.emit(); await b.warte(1.0); ok("Faehrt sofort, ohne Warteraum", b.ui.im_spiel and not b.ui.offen()); setze("code1", n.my_code())
	ok("Mia kommt mitten ins Spiel", await bis(func() -> bool: return n.players.size() == 2, 90)); ok("Mia fragt nach Freundschaft", await bis(func() -> bool: return n.freunde.lage(2) == "fragt", 40)); ok("Karte im Spiel fragt mich", n.freunde.karte().get("fragt") == true and n.freunde.karte().get("name") == "Mia")
	b.ui.oeffne("lobby", {reiter = 0}); await b.warte(.4); ok("Ja-Knopf in der Runde", wer("ja2") != null); wer("ja2").pressed.emit(); ok("Freund", await bis(func() -> bool: return n.freunde.lage(2) == "freund", 20)); b.ui.schliesse_alle()
	await warte_auf("mia_freund"); await b.warte(3.0); var alt: String = n.my_code()
	# Gastgeber geht, die Runde laeuft ohne ihn weiter, und er kommt mit einem Klick zurueck
	b.ui.oeffne("lobby", {reiter = 0}); await b.warte(.4); knopf("Runde verlassen").pressed.emit(); await b.warte(.4); var ja: BaseButton = null
	for q: Node in b.ui.find_children("*", "BaseButton", true, false): if str(q.get("titel")) == "Ja, verlassen": ja = q
	ok("Nachfrage vor dem Verlassen", ja != null); ja.pressed.emit(); await b.warte(.5); ok("Raus", not n.online); setze("anton_weg"); ok("Mia ist Gastgeberin", await warte_auf("mia_wirt", 40) != "")
	if lobby() == null: b.ui.oeffne("lobby", {}); await b.warte(.4)
	n.freunde._lesen_t = -99.0; n.freunde.frage_ab(); var id: String = n.freunde.liste()[0].id; ok("Mia faehrt noch", await bis(func() -> bool: return wer(id) != null, 15), str(n.freunde.liste())); var t2 := Time.get_ticks_msec(); if wer(id): wer(id).pressed.emit()
	ok("Zurueck mit einem Klick", await bis(func() -> bool: return n.online and not n.gastgeber and not b.ui.offen(), 25), "%d ms, Code %s wie vorher %s" % [Time.get_ticks_msec() - t2, n.my_code(), alt]); ok("Gleicher Code", n.my_code() == alt); await b.warte(1.5); n.leave(); setze("anton_weg2")
	await warte_auf("mia_allein"); b.ui.oeffne("lobby", {}); await b.warte(.5); knopf("Runde aufmachen").pressed.emit(); await bis(func() -> bool: return n.online, 6); ok("Neue Runde, neuer Code", n.online and n.my_code() != alt, n.my_code()); knopf("Weiterfahren").pressed.emit()
	await bis(func() -> bool: return n.freunde._liegt, 15); await b.warte(1.0); setze("code2", n.my_code()); ok("Mia kommt ohne Code", await bis(func() -> bool: return n.players.size() == 2, 60)); ok("Wird gleich als Freundin erkannt", await bis(func() -> bool: return n.freunde.lage(2) == "freund", 10)); ok("Name in der Liste", n.freunde.liste()[0].name == "Mia" and n.freunde.liste()[0].hier)
	await warte_auf("mia_fertig", 90); print("Nachrichten Anton: ", n.freunde.bilanz)
## MIA klickt den Einladungslink an, spaeter nur noch auf den Freund
func _mia() -> void:
	var t := Time.get_ticks_msec(); ok("Link fuehrt von allein ins Beitreten", await bis(func() -> bool: return lobby() != null and lobby().seite == "verbinden" or n.online, 6)); ok("Drin", await bis(func() -> bool: return n.online, 25), "%d ms" % (Time.get_ticks_msec() - t)); ok("Faehrt gleich", await bis(func() -> bool: return b.ui.im_spiel and not b.ui.offen(), 6)); ok("Ohne Stolpern", meld.all(func(q: Array) -> bool: return q[1]), str(meld)); print("Weg: ", n.weg_art())
	await b.warte(1.0); b.ui.oeffne("lobby", {reiter = 0}); await b.warte(.5); ok("Anton steht da, Knopf Freund werden", wer("ja1") != null); wer("ja1").pressed.emit(); ok("Freunde", await bis(func() -> bool: return n.freunde.lage(1) == "freund", 40)); b.ui.schliesse_alle(); setze("mia_freund"); meld.clear()
	await bis(func() -> bool: return n.freunde._liegt, 30); await warte_auf("anton_weg", 40); var t3 := Time.get_ticks_msec(); ok("Anton geht, ich mache weiter", await bis(func() -> bool: return n.online and n.gastgeber, 20), "%d ms %s" % [Time.get_ticks_msec() - t3, meld]); setze("mia_wirt"); ok("Anton kommt wieder", await bis(func() -> bool: return n.players.size() == 2, 60)); await warte_auf("anton_weg2", 40); await b.warte(.5); n.leave(); ok("Runde zu", not n.online); await b.warte(1.0)
	b.ui.oeffne("lobby", {}); n.freunde._lesen_t = -99.0; n.freunde.frage_ab(); await bis(func() -> bool: return n.freunde.stand == "gut", 8); await b.warte(1.0); ok("Anton steht da: nicht da", n.freunde.liste().size() == 1 and not n.freunde.liste()[0].da, str(n.freunde.stand)); ok("Dann auch nichts zum Anklicken", wer(n.freunde.liste()[0].id) == null)
	# falscher Code: ein Satz, ein Knopf (0.2.2 heisst er kurz "Code neu eingeben", weil er jetzt gross geschrieben ist)
	lobby()._code.setze("222222" if lobby().L.gueltig("222222") else _gueltig()); await b.warte(.2); t = Time.get_ticks_msec(); knopf("Beitreten").pressed.emit(); ok("Falscher Code: Seite mit Grund", await bis(func() -> bool: return lobby().seite == "fehler", 30), "%d ms: %s" % [Time.get_ticks_msec() - t, lobby()._fehler]); await b.warte(.3); ok("Hilfeknopf hat den Fokus", knopf("Code neu eingeben") != null and knopf("Code neu eingeben").has_focus()); knopf("Code neu eingeben").pressed.emit(); await b.warte(.4); ok("Zurueck am leeren Codefeld", lobby()._code != null and lobby()._code.text == "" and lobby()._code.has_focus())
	# abbrechen
	lobby()._code.setze(_gueltig()); await b.warte(.2); knopf("Beitreten").pressed.emit(); await b.warte(.5); t = Time.get_ticks_msec(); knopf("Abbrechen").pressed.emit(); ok("Abbrechen geht sofort", await bis(func() -> bool: return lobby().seite == "", 3), "%d ms" % (Time.get_ticks_msec() - t)); ok("Kein Fehler danach", not lobby()._warte and not n.online); setze("mia_allein")
	await warte_auf("code2"); n.freunde._lesen_t = -99.0; n.freunde.frage_ab(); var id: String = n.freunde.liste()[0].id; ok("Anton faehrt gerade", await bis(func() -> bool: return wer(id) != null, 15), str(n.freunde.liste())); t = Time.get_ticks_msec(); wer(id).pressed.emit(); ok("Mit einem Klick drin", await bis(func() -> bool: return n.online and not b.ui.offen(), 25), "%d ms, %s" % [Time.get_ticks_msec() - t, n.my_code()]); ok("Als Freund erkannt", await bis(func() -> bool: return n.freunde.lage(1) == "freund", 10)); await b.warte(1.0); setze("mia_fertig"); print("Nachrichten Mia: ", n.freunde.bilanz)
func _gueltig() -> String:
	for i in 5000:
		var c := ""; for k in 6: c += lobby().Code.ABC[randi() % lobby().Code.ABC.length()]
		if lobby().L.gueltig(c): return c
	return ""
