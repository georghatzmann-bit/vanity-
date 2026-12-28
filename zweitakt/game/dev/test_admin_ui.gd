extends SceneTree
## Klicktest fuer das Admin-Panel, den Admin-Code und die Tafeln, mit echten Maus-, Tasten- und Pad-Ereignissen gegen die Attrappe (dev/admin_attrappe.gd). Ohne Grafik:
## godot --headless --path . --script res://dev/test_admin_ui.gd [-- --laut] [--nur=panel,code] [--echt = mit net/admin.gd und dem Probeschluessel statt der Attrappe]      Rueckgabewert = Zahl der Fehler
const LEUTE := [{nr = 1, name = "Max", ich = true, admin = true}, {nr = 2, name = "Mia", ich = false, admin = false}, {nr = 3, name = "Fabian", ich = false, admin = true}, {nr = 4, name = "Mert", ich = false, admin = false}]
var b: RefCounted; var ad: Node; var fails := 0; var checks := 0; var laut := false; var s: Control
func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info: Variant = "") -> void:
	checks += 1; if not c: fails += 1
	if not c or laut: print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func taste(k: Key, u := 0) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.unicode = u if an else 0; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
func strg(k: Key) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.ctrl_pressed = true; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
func schreibe(t: String) -> void: for i in t.length(): await taste(OS.find_keycode_from_string(t[i].to_upper()), t.unicode_at(i))
func pad(k: JoyButton) -> void:
	for an in [true, false]: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	await process_frame
## Klick genau auf eine Stelle im Fenster (canvas_items: Bildpunkte = Flaeche mal Skala)
func klick(p: Vector2) -> void:
	var f := root.get_final_transform() * p; var m := InputEventMouseMotion.new(); m.position = f; m.global_position = f; root.push_input(m, false); await process_frame
	for an in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = an; e.position = f; e.global_position = f; e.button_mask = MOUSE_BUTTON_MASK_LEFT if an else 0; Input.parse_input_event(e); await process_frame; await process_frame
func auf(c: Control) -> void: await klick(c.get_global_rect().get_center())
func letzter() -> Array: return ad.protokoll.back() if not ad.protokoll.is_empty() else []
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); var nur := PackedStringArray(); for x in OS.get_cmdline_user_args(): if x.begins_with("--nur="): nur = x.trim_prefix("--nur=").split(",")
	b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); if "--echt" in OS.get_cmdline_user_args(): await _echt(); b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100)); return
	ad = load("res://dev/admin_attrappe.gd").new(); ad.leute = LEUTE.duplicate(true); root.add_child(ad); root.get_node("Game").settings.keys = {}; load("res://scripts/core/input_setup.gd").setup(); await b.bilder(3); b.ui.start_game(); await b.warte(.4)
	for t: String in ["recht", "panel", "werte", "spieler", "show", "nachricht", "pad", "platz", "code", "tafel", "umzug"]: if nur.is_empty() or t in nur: print("== ", t); await call("_" + t); b.ui.schliesse_alle(); ad.stopp(); ad.show = {}; ad.recht = true; ad.grund = ""; ad.leute = LEUTE.duplicate(true); await b.warte(.1)
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func panel() -> void:
	if not b.ui.offen("admin_panel"): await taste(KEY_F8); await b.warte(.35)
	s = b.ui.oberster()
func _recht() -> void:
	ad.recht = false; await taste(KEY_F8); ok("Ohne Recht tut F8 nichts", not b.ui.offen()); b.ui.pause(); await b.warte(.2); ok("Ohne Recht kein Punkt in der Pause", not _pause_punkt(), ""); b.ui.zurueck(); await b.warte(.2)
	ad.recht = true; b.ui.pause(); await b.warte(.3); var p := _pause_punkt(); ok("Punkt Admin in der Pause", p != null)
	if p: await auf(p); await b.warte(.3); ok("Pause, Admin oeffnet das Panel", b.ui.offen("admin_panel") and not b.ui.offen("pause")); ok("Das Spiel laeuft weiter", not b.ui._angehalten)
	await taste(KEY_ESCAPE); await b.warte(.2); ok("Esc schliesst, keine Pause danach", not b.ui.offen()); await panel(); ok("F8 oeffnet", b.ui.offen("admin_panel")); await taste(KEY_F8); await b.warte(.2); ok("F8 schliesst", not b.ui.offen())
	await panel(); ad.recht = false; await b.warte(.4); ok("Recht weg: Panel geht von selbst zu", not b.ui.offen())
func _pause_punkt() -> Control:
	for c: Control in b.ui.oberster().sp_zeilen.get_children(): if c.get("titel") == "Admin": return c
	return null
## Jeder Befehl per Klick auf sein Wort und, wenn er Werte hat, auf jedes Feld
func _panel() -> void:
	await panel(); var alle: Dictionary = s.liste; var da := {}; for q in 2: await blatt(q); for id: String in s._tasten: da[id] = true
	for q in 2: await blatt(q); s.setze_ziel(2); await b.warte(.15); await _knoepfe(alle)
	for id: String in alle: ok("Knopf fuer " + id, da.has(id) or id == "nachricht" or id in ["admin_an", "admin_aus"] and da.has("admin"))
	await blatt(0)
func _knoepfe(alle: Dictionary) -> void:
	for id: String in s._tasten:
		if id == "kick": continue
		var t: Control = s._tasten[id]; ad.protokoll.clear(); await klick(t.get_global_rect().position + Vector2(t.size.x * .5, minf(t.size.y * .5, 20.0 * s.M.k))); var l := letzter(); var soll := id if id != "admin" else "admin_an"; if id == "admin": ad.gib(2, false)
		ok("Klick auf " + id, l.size() >= 3 and l[0] == "befehl" and l[1] == soll, l); if l.size() >= 3: ok("Ziel bei " + id, int(l[2]) == (0 if str(alle.get(soll, {}).get("art", "")) == "alle" else 2), l)
		ok("genau einmal " + id, ad.protokoll.filter(func(q: Array) -> bool: return q[0] == "befehl").size() == 1, ad.protokoll.size())
## Reiter oben am Pult: wirklich klicken
func blatt(q: int) -> void:
	for c: Node in s._pult.get_children(): if str(c.get_meta("was", "")) == "seite%d" % q: await auf(c); break
	await b.warte(.2); ok("Reiter %d" % q, int(s.get_script().seite) == q and not s._tasten.is_empty())
func _werte() -> void:
	await panel(); await blatt(1); s.setze_ziel(0); await b.warte(.15); await _felder(); await blatt(0); s.setze_ziel(0); await b.warte(.15); await _felder(); await _tasten_()
func _felder() -> void:
	for id: String in s._tasten:
		var t: Control = s._tasten[id]; var fe: Array = t._felder()
		for i in fe.size(): ad.protokoll.clear(); await klick(t.get_global_transform() * (fe[i] as Rect2).get_center()); var l := letzter(); ok("%s, Feld %d" % [id, i], l.size() > 3 and l[0] == "befehl" and l[1] == id and l[3] == s.liste[id].werte[i][0], l)
func _tasten_() -> void:
	var g: Control = s._tasten.geld; g.grab_focus(); g.i = 0; g.maus = -1; await taste(KEY_RIGHT); await taste(KEY_RIGHT); ad.protokoll.clear(); await taste(KEY_ENTER); ok("Pfeiltasten waehlen den Wert, Enter loest aus", letzter().size() > 3 and letzter()[3] == 1000, letzter()); await taste(KEY_RIGHT); ok("am Ende geht es zum Nachbarn weiter", not g.has_focus())
	ad.grund = "Zu schnell"; await auf(s._tasten.rakete); ok("Nein steht im Knopf", s._tasten.rakete.fehler == "Zu schnell"); ok("Nein steht unten", s._antwort.t == "Zu schnell"); ad.grund = ""
	ad.protokoll.clear(); await auf(s._tasten.hin); ok("Hin ohne Spieler: Hinweis statt Befehl", ad.protokoll.is_empty() and s._tasten.hin.fehler != "", ad.protokoll)
func _spieler() -> void:
	await panel(); await auf(s._wer.get_child(3)); ok("Klick waehlt den Spieler", s.ziel == s._wer.get_child(3).nr and s.ziel > 0, s.ziel); s._tasten.rakete.grab_focus(); await taste(KEY_E); var z: int = s.ziel; await taste(KEY_Q); ok("Q und E wechseln", z != s.ziel, [z, s.ziel])
	ad.befehl("disco"); ad.befehl("riesig", 2); await b.warte(.3); ok("Laeuft: zwei Schilder und Alles stoppen", s._lauf.get_child_count() == 3, s._lauf.get_child_count()); ok("Restzeit im Knopf", s._tasten.disco.rest > 0.0); await auf(s._lauf.get_child(0)); await b.warte(.25); ok("Stopp stoppt nur eins", ad.laeuft().size() == 1, ad.laeuft())
	ad.befehl("disco"); await b.warte(.3); await auf(s._lauf.get_node("alles")); await b.warte(.25); ok("Alles stoppen", ad.laeuft().is_empty() and s._lauf.get_child_count() == 0)
	s.setze_ziel(2); ad.protokoll.clear(); await auf(s._tasten.kick); await b.warte(.2); ok("Rauswerfen fragt nach", b.ui.dialog_offen() and ad.protokoll.is_empty()); await taste(KEY_ESCAPE); await b.warte(.2); ok("Esc: doch nicht", not b.ui.dialog_offen() and b.ui.offen("admin_panel") and ad.protokoll.is_empty())
	await auf(s._tasten.kick); await b.warte(.2); var kn: Array = b.ui._dialog.find_children("*", "Button", true, false); if not kn.is_empty(): await auf(kn[0]); await b.warte(.2); ok("Rauswerfen", ad.protokoll.any(func(q: Array) -> bool: return q[1] == "kick" and int(q[2]) == 2), ad.protokoll)
	ad.leute = ad.leute.filter(func(q: Dictionary) -> bool: return q.nr != 2); await b.warte(.25); ok("Weg aus der Runde: Auswahl springt auf Alle", s.ziel == 0)
func feld(was: String) -> Control:
	for c: Node in s._oben.get_children(): if str(c.get_meta("was", "")) == was: return c
	return null
func _show() -> void:
	await panel(); await auf(feld("d5")); await auf(feld("v10")); await auf(feld("wahl")); await b.warte(.2); ok("Auswahl offen", s.auswahl); await auf(s._tasten.rakete); ad.protokoll.clear(); await auf(s._tasten.kaefig); ok("In der Auswahl loest nichts aus", ad.protokoll.is_empty()); ok("abgewaehlt ohne Fehlertext", s._tasten.kaefig.fehler == "" and not s._tasten.kaefig.an); await auf(s._tasten.geld); ok("Geld nur von Hand", s._tasten.geld.fehler != "" and not s.wahl.aus.has("geld")); await auf(s._tasten.disco); await auf(s._tasten.disco); ok("wieder dabei", s._tasten.disco.an and not s.wahl.aus.has("disco")); await auf(feld("fertig")); await b.warte(.2); await auf(feld("start")); await b.warte(.2); var l: Array = ad.protokoll.filter(func(q: Array) -> bool: return q[0] == "show_an")
	ok("Show startet", l.size() == 1 and l[0][1] == 5.0 and l[0][2] == 10.0, l); if not l.is_empty(): ok("ohne die zwei abgewaehlten", not "rakete" in l[0][3] and not "kaefig" in l[0][3] and "geldregen" in l[0][3] and not "geld" in l[0][3], l[0][3])
	ok("Knopf heisst jetzt Abbrechen", feld("ende") != null and feld("ende").t == "Show abbrechen"); ad.show = {phase = "an", rest = 200.0, naechstes = 5.0, was = "disco", minuten = 5.0}; await b.warte(.3); ok("Laeuft", feld("ende").t == "Show beenden" and "3:" in s._zeit_l.text, s._zeit_l.text); await auf(feld("ende")); await b.warte(.3); ok("Show beendet, Startknopf wieder da", feld("start") != null); s.wahl.aus.clear()
func _nachricht() -> void:
	await panel(); await auf(s._text); ok("Klick ins Feld", s._text.has_focus()); await schreibe("queen"); ok("Q und E schreiben im Feld", s._text.text == "queen", s._text.text); ad.protokoll.clear(); await taste(KEY_ENTER); ok("Enter sendet", letzter().size() > 3 and letzter()[1] == "nachricht" and letzter()[3] == "queen", letzter()); ok("Feld ist wieder leer", s._text.text == "")
	s._text.text = "noch eine"; await auf(_knopf("Senden")); ok("Knopf sendet", letzter()[3] == "noch eine", letzter()); s._text.grab_focus(); await taste(KEY_F8); await b.warte(.2); ok("F8 schliesst auch aus dem Feld", not b.ui.offen())
	var g := root.get_node("Game"); g.settings.keys = {admin = ["key:J"]}; load("res://scripts/core/input_setup.gd").setup(); await taste(KEY_J); await b.warte(.3); ok("Eigene Taste J oeffnet", b.ui.offen("admin_panel")); s = b.ui.oberster(); if s: s._text.grab_focus(); await schreibe("ja"); ok("J schreibt im Feld und schliesst nicht", b.ui.offen("admin_panel") and s._text.text == "ja"); g.settings.keys = {}; load("res://scripts/core/input_setup.gd").setup()
func _knopf(t: String) -> Control:
	for c: Node in s.find_children("*", "Button", true, false): if c.get("t") == t: return c
	return null
func _pad() -> void:
	await panel(); ok("Fokus steht auf Alle", s._wer.get_child(0).has_focus()); await pad(JOY_BUTTON_RIGHT_SHOULDER); ok("RB wechselt den Spieler", s.ziel != 0)
	# jeder Knopf ist mit dem Steuerkreuz erreichbar
	var ziele := {}; var auf_ := [s._wer.get_child(0)]
	while not auf_.is_empty():
		var c: Control = auf_.pop_back(); if ziele.has(c): continue
		ziele[c] = true; for si: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: var n := c.find_valid_focus_neighbor(si); if n and s.is_ancestor_of(n): auf_.append(n)
	var alle: Array = s.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree()); for c: Control in alle: ok("Steuerkreuz erreicht " + str(c.accessibility_name), ziele.has(c))
	s._tasten.turbo.grab_focus(); ad.protokoll.clear(); await pad(JOY_BUTTON_A); ok("A loest aus", letzter().size() > 1 and letzter()[1] == "turbo", letzter()); await pad(JOY_BUTTON_B); await b.warte(.2); ok("B schliesst", not b.ui.offen())
## Nichts liegt uebereinander, nichts ragt hinaus: vier Fenstergroessen, acht Spieler, viel laeuft
func _platz() -> void:
	var alt: Array = ad.leute.duplicate(true); while ad.leute.size() < 8: ad.leute.append({nr = 20 + ad.leute.size(), name = "Ein langer Name %d" % ad.leute.size(), ich = false, admin = true})
	for g: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1366, 768)]:
		root.size = g; load("res://scripts/ui/einst.gd" if ResourceLoader.exists("res://scripts/ui/einst.gd") else "res://scripts/ui/einstellungen.gd").skala(self); await b.bilder(3); await panel(); for id: String in ["disco", "geld_mal", "wetter", "zeit", "feuerwerk"]: ad.befehl(id, 0, s.liste[id].werte[0][0] if not s.liste[id].werte.is_empty() else null)
		for id: String in ["riesig", "turbo", "mond"]: ad.befehl(id, 2)
		await b.warte(.4); var ra := Rect2(Vector2.ZERO, s.size); var l: Array = s.find_children("*", "Control", true, false).filter(func(c: Control) -> bool: return c.is_visible_in_tree() and (c is Button or c is LineEdit or c is Label) and c.size.x > 1.0)
		for c: Control in l: ok("%s ganz im Bild bei %s" % [str(c.accessibility_name), g], ra.grow(1.0).encloses(c.get_global_rect()), c.get_global_rect())
		for i in l.size():
			for j in range(i + 1, l.size()): var u: Rect2 = l[i].get_global_rect().grow(-1.0).intersection(l[j].get_global_rect().grow(-1.0)); ok("%s ueber %s bei %s" % [l[i].accessibility_name, l[j].accessibility_name, g], u.size.x <= 1.0 or u.size.y <= 1.0, u)
		b.ui.schliesse_alle(); ad.stopp(); await b.warte(.1)
	ad.leute = alt; root.size = Vector2i(1920, 1080); await b.bilder(3)
func _code() -> void:
	ad.frei = false; b.ui.open_settings(); await b.warte(.4); s = b.ui.oberster(); var z: Array = s.sp_unten.get_children().filter(func(c: Node) -> bool: return c.get("titel") == "Admin-Code"); ok("Zeile in den Einstellungen", z.size() == 1); if z.is_empty(): return
	await auf(z[0]); await b.warte(.4); ok("Seite offen", b.ui.offen("admin_code")); s = b.ui.oberster(); if s.name != "admin_code": return
	ok("Zeichen verdeckt", s._feld.secret); ok("Fokus im Feld", s._feld.has_focus()); await schreibe("falsch"); await taste(KEY_ENTER); await b.warte(.3); ok("Falscher Code: klare Antwort", "nicht" in s._antwort.text and not ad.frei, s._antwort.text)
	await schreibe("neu"); ok("Nach dem Fehler gleich weiterschreiben", s._feld.text == "neu", s._feld.text); await strg(KEY_A); if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD): DisplayServer.clipboard_set("pro-be"); await strg(KEY_V); ok("Strg+V fuegt ein", s._feld.text == "pro-be", s._feld.text)
	else: s._feld.text = "pro-be"
	await auf(s._los); await b.warte(.3); ok("Richtiger Code schaltet frei", ad.frei and "Richtig" in s._antwort.text, s._antwort.text); ok("Der Code steht nirgends mehr", s._feld == null); await auf(s._los); await b.warte(.3); ok("Vergessen", not ad.frei and s._feld != null); await taste(KEY_ESCAPE); await b.warte(.2); ok("Esc geht zurueck zu den Einstellungen", b.ui.offen("einstellungen") or b.ui.offen("settings"), b.ui.oberster().name if b.ui.oberster() else ""); ad.frei = true
func da(id: String, ziel := 0, wert: Variant = null, sek := 0.0, nach := false) -> void: ad.befehl_da.emit(id, {id = id, ziel = ziel, wert = wert, sek = sek, von = 1, same = 1, ort = Vector3.ZERO, nach = nach})
func _tafel() -> void:
	var t: Control = get_first_node_in_group("admin_tafel"); ok("ui.gd legt die Tafel an", t != null); if t == null: return
	for id: String in ad.BEFEHLE:
		if not t.TEXTE.has(id): continue
		var w: Array = ad.BEFEHLE[id].werte
		for x: Variant in (w.filter(func(q: Array) -> bool: return t.TEXTE[id] is Array or t.TEXTE[id].has(str(q[0]))).map(func(q: Array) -> Variant: return q[0]) if not w.is_empty() else [null]):
			t.band.weg(); t._warte.clear(); da(id, 0 if ad.BEFEHLE[id].art != "einer" else ad.ich, x, 9.0); await process_frame; await process_frame; ok("Ansage fuer %s %s" % [id, x], not t.band.d.is_empty() and t.band.d.titel != "" and not "%s" in t.band.d.satz, t.band.d)
	for id: String in ad.BEFEHLE: ok("Text oder eigene Meldung fuer " + id, t.TEXTE.has(id) or id in ["geld", "volltank", "hierher", "hin", "kick", "admin_an", "nachricht", "enthuellung", "countdown", "treffpunkt", "musik"])
	t.band.weg(); da("geld_mal", 0, 5.0); await b.bilder(3); ok("Zahl aus dem Netz (5.0)", "x5" in str(t.band.d.get("titel", "")), t.band.d); t.band.weg(); t._warte.clear(); da("rakete", 2); await b.bilder(3); ok("Fremdes Ziel: nur die kleine Zeile", t.band.d.is_empty() and "Rakete" in t.streif._k.t, t.streif._k.t); da("rakete", 0, null, 9.0, true); await b.bilder(3); ok("Nachzuegler bekommt keine Ansage", t.band.d.is_empty())
	for i in 9: da("rakete"); da("ballon")
	ok("Warteschlange bleibt kurz", t._warte.size() <= 3, t._warte.size()); var ms := Time.get_ticks_msec(); while not (t.band.d.is_empty() and t._warte.is_empty()) and Time.get_ticks_msec() - ms < 9000: await process_frame
	ok("und ist nach wenigen Sekunden leer", Time.get_ticks_msec() - ms < 7000, Time.get_ticks_msec() - ms); da("feuerwerk"); ms = Time.get_ticks_msec(); await b.bilder(3); while not t.band.d.is_empty() and Time.get_ticks_msec() - ms < 5000: await process_frame
	ok("Eine Ansage steht hoechstens 2,3 s", Time.get_ticks_msec() - ms < 2400, Time.get_ticks_msec() - ms); ad.show = {phase = "vorlauf", rest = 2.6, naechstes = 0.0, was = "", minuten = 5.0}; await b.bilder(4); ok("Countdown steht", t.zahl.n == 3, t.zahl.n); ms = Time.get_ticks_msec(); while t.zahl.n > 0 and Time.get_ticks_msec() - ms < 6000: await process_frame
	await b.bilder(3); ok("Start: grosse Ansage", t.band.d.get("titel", "") == "Admin Abuse" and t.band.d.gross, t.band.d); ok("Schild oben", t.streif.l.any(func(q: Dictionary) -> bool: return q.k == "show")); b.ui.pause(); await b.bilder(3); ok("Im Menue ist die Tafel weg", not t.visible); b.ui.zurueck(); await b.bilder(3); ad.show.rest = 60.5; await b.warte(.9); ok("Finale", t.band.d.get("titel", "") == "Finale!" or t._warte.any(func(q: Dictionary) -> bool: return q.titel == "Finale!"), t.band.d)
	ad.show_aus(); await b.warte(.2); ok("Schluss", t.band.d.get("titel", "") == "Das war’s!", t.band.d)
func _umzug() -> void:
	var g := root.get_node("Game"); var e := load("res://scripts/core/input_setup.gd"); g.settings.keys = {hupe = ["key:F8"]}; e.setup(); ok("F8 schon vergeben: Admin nimmt F9, die Hupe bleibt", g.settings.keys.get("admin", []) == ["key:F9"] and g.settings.keys.hupe == ["key:F8"], g.settings.keys); g.settings.keys = {}; e.setup()

## Der echte Kern, allein gespielt: Code eingeben, jeden Befehl klicken, Show starten. Die Wirkungen sind Puppen, die nur mitschreiben
class Wirkung extends Node:
	var an_: Array = []
	func an(id: String, d: Dictionary) -> void: an_.append([id, d.ziel, d.wert])
	func aus(_id: String, _z: int) -> void: pass
	func alles_aus() -> void: pass
func _echt() -> void:
	var A := load("res://scripts/net/admin.gd") as GDScript; A.datei = "res://dev/admin_probe.json"; A.merk = "user://admin_ui_probe.dat"; if FileAccess.file_exists(A.merk): DirAccess.remove_absolute(ProjectSettings.globalize_path(A.merk))
	ad = A.new(); root.add_child(ad); var w := Wirkung.new(); root.add_child(w); for k: String in ad.knoten: ad.knoten[k].queue_free()
	ad.knoten = {spieler = w, show = w}; root.get_node("Game").settings.keys = {}; load("res://scripts/core/input_setup.gd").setup(); await b.bilder(3); b.ui.start_game(); root.get_node("Game").in_menu = false; await b.warte(.4)
	await taste(KEY_F8); ok("Vor dem Code: kein Panel", not b.ui.offen()); b.ui.oeffne("admin_code"); await b.warte(.3); s = b.ui.oberster(); await schreibe("nix"); await taste(KEY_ENTER); await b.warte(.8); ok("Falsch", "nicht" in s._antwort.text and not ad.darf(), s._antwort.text)
	s._feld.text = "PROBEprobe-probe probe"; var ms := Time.get_ticks_msec(); await taste(KEY_ENTER); while not ad.freigeschaltet() and Time.get_ticks_msec() - ms < 4000: await process_frame
	ok("Richtig", ad.darf() and "Richtig" in s._antwort.text, s._antwort.text); print("   Freischalten: %d ms" % (Time.get_ticks_msec() - ms)); b.ui.schliesse_alle(); await b.warte(.2); await panel(); ok("Panel offen", s != null and s.name == "admin_panel"); if s == null: return
	ok("Allein: Alle und Du", s._wer.get_child_count() == 2, s._wer.get_child_count())
	for id: String in s._tasten:
		if id in ["kick", "hin", "admin"]: continue
		var t: Control = s._tasten[id]; w.an_.clear(); await b.warte(.36); await klick(t.get_global_rect().position + Vector2(t.size.x * .5, minf(t.size.y * .5, 20.0 * s.M.k))); await b.bilder(2); ok("%s kommt an" % id, w.an_.size() == 1 and w.an_[0][0] == id, [w.an_, t.fehler])
	await b.warte(.3); ok("Laeuft im Panel", s._lauf.get_child_count() > 3, s._lauf.get_child_count()); await auf(s._lauf.get_node("alles")); await b.warte(.3); ok("Alles gestoppt", ad.laeuft().is_empty())
	await b.warte(1.0); await auf(s._text); await schreibe("hallo"); var da_ := []; ad.befehl_da.connect(func(i: String, d: Dictionary) -> void: da_.append([i, d.wert])); await taste(KEY_ENTER); await b.warte(.2); ok("Nachricht", ["nachricht", "hallo"] in da_, [da_, s._antwort.t])
	await auf(feld("v10")); await auf(feld("start")); await b.warte(.4); ok("Show im Vorlauf", ad.show_stand().get("phase", "") == "vorlauf" and feld("ende") != null, ad.show_stand()); ad._show.rest = .2; await b.warte(.8); var ta: Control = get_first_node_in_group("admin_tafel"); ok("Show laeuft, grosse Ansage", ad.show_stand().get("phase", "") == "an" and ta.band.d.get("titel", "") == "Admin Abuse", [ad.show_stand(), ta.band.d]); ok("Zeile nennt das Naechste", "Als Nächstes" in s._zeit_l.text, s._zeit_l.text)
	var t0 := Time.get_ticks_usec(); for i in 2000: ta._process(.016)
	print("   Tafel je Bild waehrend der Show: %.1f us" % ((Time.get_ticks_usec() - t0) / 2000.0)); t0 = Time.get_ticks_usec(); for i in 300: s._t = 0.0; s._process(.016)
	print("   Panel je Takt (10 mal in der Sekunde): %.0f us" % ((Time.get_ticks_usec() - t0) / 300.0))
	await auf(feld("ende")); await b.warte(.4); ok("Show aus", ad.show_stand().get("phase", "aus") == "aus" and feld("start") != null, ad.show_stand()); ad.vergessen(); await b.warte(.4); ok("Vergessen schliesst das Panel", not b.ui.offen()); b.ui.pause(); await b.warte(.2); ok("und der Punkt in der Pause ist weg", _pause_punkt() == null)
