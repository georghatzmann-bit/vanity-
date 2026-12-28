extends "res://scripts/ui/schirm.gd"
## Einstellungen. Links die Kapitel, rechts Zeilen nur mit Name und Wert. Was die Zeile bewirkt, steht einmal unten im Bild (satz() der Zeile, die gerade dran ist).
## Alles wirkt sofort und wird beim Verlassen gespeichert. ergaenzen()/anwenden() ruft ui.gd beim Start.
const Eingabe := preload("res://scripts/core/input_setup.gd")
## Werte, die Game.default_settings() noch nicht kennt
const STANDARD := {fps_grenze = -1, lenkung = "normal", wheelie_gas = true, wheelie_selbst = false, auto_shift = true, kupplung_echt = false, stuntkamera = false, ruhiger_horizont = false, fov_innen = 72.0, zeitlupe = true, kamera_umkehren = false, tipps = "selten", mitnehmen = true,
	hud = "voll", karte_dreht = true, untertitel = true, untertitel_g = "normal", ui_skala = 1.0, farben = "normal", kontrast = false, ruhig = false}
const REITER := ["Grafik", "Ton", "Steuerung", "Fahren", "Anzeige", "Kamera", "So geht’s", "Sprechen"]          ## die ersten sechs Nummern benutzen andere (Tests, Handy), Neues hinten anhaengen
## Fahrhilfe in drei Stufen: Wert fuer Game.settings.assist, Name, was dann passiert, Symbol (auch fahrhilfe.gd)
const HILFEN := [[1.0, "Leicht", "Du kippst beim Wheelie nie nach hinten um. Fehler fängt das Spiel für dich ab.", "gesicht"], [.6, "Normal", "So ist das Spiel gedacht. Du balancierst selbst, und zu viel Gas wirft dich nach hinten.", "moped"], [.1, "Echt", "Nichts hilft dir. Das Vorderrad steigt sofort, und jeder Fehler wirft dich ab.", "pokal"]]
const Reden := preload("res://scripts/ui/einst_sprechen.gd")
const TON := [["vol_master", "Gesamt", "Alles zusammen."], ["vol_music", "Musik", "Radio beim Fahren und die Musik im Menü."], ["vol_engine", "Motor", "Dein Moped: Motor, Auspuff und Nitro."], ["vol_umgebung", "Umgebung", "Autos, Wind, Regen, Vögel und Glocken."], ["vol_fx", "Geräusche", "Reifen, Stürze und Funken."], ["vol_reden", "Stimmen", "So laut hörst du die anderen, wenn sie mit dir reden."], ["vol_stimmen", "Hinweise und Funk", "Töne bei Meldungen, Polizeifunk und Publikum."], ["vol_ui", "Menü", "Klicks in den Menüs."]]
const GASTGEBER := "Das legt der Gastgeber fest."
## Ansichten wie in camera_rig.gd (F1 bis F7)
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd"); const Wagen := preload("res://scripts/camera/wagen_sicht.gd")
const ANSICHTEN := [["verfolger", "Verfolger", "Hinter dir. Beim Wheelie geht sie runter und wird weiter."], ["nah", "Nah dran", "Dicht hinter dir, wirkt schneller."], ["tief", "Tief am Hinterrad", "Knapp über dem Boden: Reifen, Qualm und Funken ganz groß."], ["seite", "Von der Seite", "Fährt neben dir her. So siehst du den Wheelie-Winkel am besten."], ["lenker", "Am Lenker", "Tacho und Vorderrad im Blick."], ["helm", "Helmkamera", "Durch deine eigenen Augen."], ["kino", "Kino", "Kameras am Straßenrand, wie im Film."]]
## Die ersten sechs braucht man wirklich, alles andere steht unter "Mehr"
const WICHTIG := ["gas", "bremse", "links", "rechts", "kupplung", "springen"]
const GRUPPEN := [["Schalten und Tricks", ["hoch", "runter", "schaltmodus", "absteigen", "gewicht_hinten", "gewicht_vorn", "handbremse", "vorderbremse", "nitro", "trick1", "trick2", "trick3"]], ["Sonstiges", ["interagieren", "handy", "karte", "kamera", "musik", "radio", "licht", "hupe", "reset", "foto", "sprechen", "boeller", "pause", "admin"]]]
var _reiter: Rubriken; var _rolle: ScrollContainer; var _liste: VBoxContainer; var _satz: Label; var _warte := -1.0; var _wartet: Array = []; var _takt := 0.0; var _merken := -1.0; var _reden: Reden; var _ab := -1; var _knopf: Control; var _offen := {}          ## Zugeklapptes: ab welcher Zeile, Knopf, welche Reiter offen sind

static func ergaenzen() -> void:
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game"); for k: String in STANDARD: if not g.settings.has(k): g.settings[k] = STANDARD[k]
static func anwenden(t: SceneTree, fenster := true) -> void:
	var s: Dictionary = t.root.get_node("Game").settings; Stil.ruhig = bool(s.get("ruhig", false)); Stil.kontrast = bool(s.get("kontrast", false)); Stil.farben = str(s.get("farben", "normal")); load("res://scripts/core/startklar.gd").bildtakt(); skala(t)
	if fenster and DisplayServer.get_name() != "headless":
		load("res://scripts/core/startklar.gd").fenster(bool(s.fullscreen))
		load("res://scripts/core/startklar.gd").bildtakt()
## Groesse der Oberflaeche: Wunsch des Spielers x kleine Hilfe fuer kleine Fenster, aber nie so gross, dass etwas nicht mehr passt
static func skala(t: SceneTree) -> void:
	var w := Vector2(t.root.size); if w.y < 10.0: return
	var s := minf(w.x / 1920.0, w.y / 1080.0); var v := w / s; var f := float(t.root.get_node("Game").settings.get("ui_skala", 1.0)) * clampf(1.0 + (900.0 - w.y) / 1500.0, 1.0, 1.12); f = clampf(f, .7, minf(v.x / 1420.0, v.y / 800.0)); if absf(t.root.content_scale_factor - f) > .001: t.root.content_scale_factor = f

func _init() -> void: super(); vorhang = -1.0; sp_breit = 1080.0
func hinweise() -> Array: return [["links_rechts", "Ändern"], ["blaettern", "Bereich"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	spaltenbild("Einstellungen", 640.0, true); _reiter = Rubriken.new(REITER, spalte, 40); sp_zeilen.add_child(_reiter); _reiter.gewechselt.connect(_zeige); _reiter.hinein.connect(func() -> void: var z := erster(_liste); if z: z.grab_focus())
	var ad := get_tree().get_first_node_in_group("admin"); if ad and ad.moeglich(): var ac := B.MenueZeile.new("Admin-Code", "", 26); ac.spalte = spalte; ac.size_flags_horizontal = SIZE_SHRINK_BEGIN; ac.pressed.connect(func() -> void: ui.oeffne("admin_code")); sp_unten.add_child(ac)
	_rolle = B.rolle(); sp_rechts.add_child(_rolle); var m := B.rand(0, 0, 14, 12); m.size_flags_horizontal = SIZE_EXPAND_FILL; _rolle.add_child(m); _liste = B.spalte(2); m.add_child(_liste)
	_satz = Stil.label("", "satz", null, true); _satz.custom_minimum_size.y = 76; _satz.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; var sr := B.rand(20, 0, 0, 0); sr.add_child(_satz); sp_rechts.add_child(sr)          # buendig mit der Schrift der Zeilen
func _enter_tree() -> void: get_viewport().gui_focus_changed.connect(_satz_neu)
func _exit_tree() -> void: get_viewport().gui_focus_changed.disconnect(_satz_neu)
## Unten steht immer nur, was die gewaehlte Zeile tut. Auf der linken Seite: der Stand der Dinge in diesem Kapitel
func _satz_neu(c: Control) -> void: if _satz: _satz.text = c.satz() if c != null and c.has_method("satz") and _liste.is_ancestor_of(c) else _stand()
func _satz_jetzt() -> void: if is_inside_tree(): _satz_neu(get_viewport().gui_get_focus_owner())
func auf(d: Dictionary) -> void: Game.regeln_neu.connect(_regeln_neu); _reiter.setze(int(d.get("reiter", 0)), false); _zeige(_reiter.i)
func zu() -> void: _fertig(); if Game.regeln_neu.is_connected(_regeln_neu): Game.regeln_neu.disconnect(_regeln_neu)
func blaettern(d: int) -> void: if _wartet.is_empty(): _reiter.blaettern(d); _reiter.zeile().grab_focus()
func fokus_start() -> Control: return _reiter.zeile()
func zurueck() -> bool:          # von rechts erst zurueck zu den Kapiteln
	var f := get_viewport().gui_get_focus_owner(); if f == null or not _liste.is_ancestor_of(f) or not Z.gamepad and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): return false
	_reiter.zeile().grab_focus(); return true
## Fenster und Bildtakt nur anfassen, wenn genau die geaendert wurden: sonst sprang das Fenster bei jedem Reglerschritt unter der Maus weg
func _setze(k: String, sofort := true) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; _merken = .6; if sofort: anwenden(get_tree(), k in ["fullscreen", "vsync"])
func _verzoegert(k: String) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; _warte = .35
func _fertig() -> void:
	if _warte > 0.0: Events.graphics_changed.emit(str(Game.settings.preset)); _warte = -1.0
	_merken = -1.0; Game.save_settings()
func _titel(t: String) -> void: var l := Stil.label(t, "satz_leise"); l.custom_minimum_size.y = 62 if _liste.get_child_count() > 0 else 40; l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; var m := B.rand(20, 0, 0, 4); m.add_child(l); _liste.add_child(m)
func _dazu(z: Control) -> Control:
	z.still = true; z.custom_minimum_size.y = 58; _liste.add_child(z); if z.has_signal("geaendert"): z.geaendert.connect(func(_v: Variant) -> void: _satz_jetzt.call_deferred())
	return z
func _an(k: String, titel: String, hilfe: String, sofort := false) -> Control: return _dazu(B.schalter(titel, hilfe, bool(Game.settings.get(k, STANDARD.get(k, false))), _setze(k, sofort)))
func _regl(k: String, titel: String, hilfe: String, von: float, bis: float, st: float, form := Callable(), spaet := false) -> void: _dazu(B.regler(titel, hilfe, float(Game.settings.get(k, STANDARD.get(k, von))), von, bis, st, _verzoegert(k) if spaet else _setze(k), form))
func _wahl(k: String, titel: String, hilfe: String, o: Array, tu := Callable(), wert: Variant = null) -> void: _dazu(B.auswahl(titel, hilfe, wert if wert != null else Game.settings.get(k, STANDARD.get(k)), o, tu if tu.is_valid() else _setze(k)))
## Eine Spielregel: laeuft ueber Game.setze_regel(). In der Runde eines anderen sichtbar, aber zu
func _regel(k: String, titel: String, o: Array, hilfe := "") -> void:
	var z := B.auswahl(titel, hilfe, Game.regel(k), o, func(v: Variant) -> void: Game.setze_regel(k, v); _merken = .6); z.set_meta("regel", k); if Game.fremde_runde(): z.gesperrt = GASTGEBER
	_dazu(z)
## Runde betreten, verlassen oder Gastgeber stellt um, waehrend die Einstellungen offen sind
func _regeln_neu() -> void: if _reiter.i == 3 and Game.fremde_runde() != _fremd: _zeige(3)
var _fremd := false
static func hilfe_stufe(w: float) -> Array:
	var b: Array = HILFEN[0]
	for q: Array in HILFEN: if absf(q[0] - w) < absf(b[0] - w): b = q
	return b
## Alles, was nach diesem Aufruf in die Liste kommt, ist zugeklappt, bis man "Mehr" drueckt. Je Seite sind hoechstens etwa sieben Zeilen zu sehen, Seltenes gehoert hierher
func _mehr(was: String) -> void: _knopf = _dazu(B.aktion("Mehr", was, func() -> void: mehr(not _offen.get(_reiter.i, false)))); _ab = _liste.get_child_count()
func mehr(auf_: bool) -> void:
	if _ab < 0: return
	_offen[_reiter.i] = auf_; _knopf.titel = "Weniger" if auf_ else "Mehr"; _knopf.queue_redraw()
	for i in range(_ab, _liste.get_child_count()): (_liste.get_child(i) as Control).visible = auf_
func _zeige(i: int) -> void:
	_fertig(); B.leeren(_liste); _rolle.scroll_vertical = 0; _ab = -1; var S: Dictionary = Game.settings
	match i:
		0:
			var St: Script = load("res://scripts/core/startklar.gd"); var tu := func(f: String, x: Array) -> void: get_tree().callv("call_group", ["startklar", f] + x)
			var z_auto := _an("stufe_auto", "Automatisch (empfohlen)", "Das Spiel misst mit und stellt die Grafik so ein, dass es flüssig läuft.")
			var z_stufe := B.auswahl("Grafik", "", S.preset, [["niedrig", "Niedrig", "Für Laptops und ältere Rechner."], ["mittel", "Mittel", "Für ältere und kleinere Grafikkarten."], ["hoch", "Hoch", "Für gute Grafikkarten wie die RTX 3060 Ti."], ["ultra", "Ultra", "Nur für sehr starke Grafikkarten. Braucht mehr als doppelt so viel wie Hoch."]])
			var z_aufl := B.regler("Auflösung", "Weniger läuft schneller, mehr ist schärfer.", St.innen(), .5, 1.25, .01)
			_dazu(z_stufe); _dazu(z_aufl)
			z_auto.geaendert.connect(func(an: bool) -> void:
				if not an: S.render_scale = St.bild
				tu.call("automatik", [an]); z_stufe.wert = S.preset; z_aufl.wert = St.innen())
			z_stufe.geaendert.connect(func(v: Variant) -> void: S.preset = v; S.render_scale = load("res://scripts/world/sky.gd").stufe(v).skala; z_auto.wert = false; z_aufl.wert = S.render_scale; if S.stufe_auto: S.stufe_auto = false; tu.call("aus", []); _warte = .35)
			z_aufl.geaendert.connect(func(v: Variant) -> void: S.render_scale = v; z_auto.wert = false; if S.stufe_auto: S.stufe_auto = false; tu.call("aus", []); _warte = .35)
			for q: Array in [["fullscreen", "Vollbild", "Aus zeigt das Spiel in einem Fenster. Auch mit F11."], ["vsync", "Bild ruhig halten (VSync)", "Verhindert zerrissene Bilder. Am besten anlassen."]]: var z := B.schalter(q[1], q[2], bool(S.get(q[0], true)), func(v: Variant) -> void: S[q[0]] = v; if q[0] == "fullscreen": St.fenster(v); St.bildtakt()); _dazu(z)
			_wahl("fps_grenze", "Bilder pro Sekunde begrenzen", "", [[0, "Keine Grenze", "So viele Bilder, wie dein Rechner schafft."], [-1, "Passend zum Bildschirm", "So viele Bilder, wie dein Bildschirm zeigen kann. Sehr gleichmäßig."], [30, "30", "Spart viel Strom."], [60, "60", "Gleichmäßig und leise."], [90, "90", "Hält den Lüfter leiser."], [120, "120", "Hält den Lüfter leiser."], [144, "144", "Hält den Lüfter leiser."], [240, "240", "Für sehr schnelle Bildschirme."]], func(v: Variant) -> void: S.fps_grenze = v; St.bildtakt())
			_mehr("Bewegungsunschärfe, Vollbild-Art und Messwerte."); _an("motion_blur", "Bewegungsunschärfe", "Verwischt den Rand bei hohem Tempo."); _an("vollbild_exklusiv", "Vollbild exklusiv", "Nur zum Ausprobieren, wenn es sonst ruckelt. Dann flackert das Bild kurz, wenn du auf ein anderes Fenster gehst.").geaendert.connect(func(_v: Variant) -> void: St.fenster(bool(S.fullscreen))); _an("leistung", "Messwerte zeigen", "Zeigt oben im Bild, wie schnell das Spiel läuft. Hilft uns, wenn etwas ruckelt.")
		1:
			for q: Array in TON.slice(0, 5): _dazu(B.TonZeile.new(q[0], q[1], q[2]))
			var m := get_tree().get_first_node_in_group("music"); if m: _dazu(B.RadioZeile.new())
			_mehr("Sender, Stimmen, Hinweise und Klicks im Menü.")
			if m: _dazu(B.auswahl("Sender", "Beim Fahren wechselst du ihn mit der Taste %s." % Belegung.name_von("radio", 0), m.station if m.radio_an() else int(S.get("radio_vor", 0)), range(m.AUS).map(func(k: int) -> Array: return [k, m.STATIONS[k][0]]), func(v: Variant) -> void: m.waehle(int(v))))
			for q: Array in TON.slice(5): _dazu(B.TonZeile.new(q[0], q[1], q[2]))
		2: _steuerung()
		3:
			_fremd = Game.fremde_runde(); var hi := HILFEN.filter(func(q: Array) -> bool: return float(q[0]) <= float(Game.regel("assist_max")) + .01).map(func(q: Array) -> Array: return q.slice(0, 3))          # der Gastgeber kann die Hilfe begrenzen: dann fehlt "Leicht"
			_wahl("assist", "Fahrhilfe", "", hi, func(v: Variant) -> void: S.assist = float(v); _merken = .6, hilfe_stufe(float(Game.regel("assist")))[0])
			_wahl("lenkung", "Lenkung", "", [["ruhig", "Ruhig", "Legt sich langsam in die Kurve. Am gemütlichsten."], ["normal", "Normal", "Halten, bis die Kurve fertig ist. Kurz tippen rückt nur ein Stück."], ["direkt", "Direkt", "Legt sich fast doppelt so schnell um. Für Geübte."]])      # gehoert jedem Fahrer selbst, auch in einer fremden Runde (lenkung.gd ARTEN)
			if not Game.elektrisch(str(Game.state.get("current", ""))) and not Game.stufenlos(str(Game.state.get("current", ""))): _wahl("schaltung", "Schalten", "", [["auto", "Automatik", "Die Gänge wechseln von selbst."], ["hand", "Von Hand", "Du wechselst die Gänge selbst: %s hoch, %s runter." % [Belegung.name_von("hoch", 0), Belegung.name_von("runter", 0)]], ["echt", "Wie in echt", "Von Hand und mit Kupplung (%s). Ohne Kupplung kratzt es oder der Motor geht aus." % Belegung.name_von("kupplung", 0)]], func(v: Variant) -> void: S.auto_shift = v == "auto"; S.kupplung_echt = v == "echt"; _merken = .6, "auto" if S.auto_shift else ("echt" if S.kupplung_echt else "hand"))
			if not Game.elektrisch(str(Game.state.get("current", ""))) and not Game.stufenlos(str(Game.state.get("current", ""))): _wahl("wheelie_selbst", "Kupplung beim Wheelie", "", [[false, "Selbst", "%s halten, Gas geben, loslassen. Je stärker das Moped, desto kürzer." % Belegung.name_von("kupplung", 0)], [true, "Macht der Fahrer", "%s nur antippen, dann Gas. Kuppeln tut er allein." % Belegung.name_von("kupplung", 0)]])
			if not Game.elektrisch(str(Game.state.get("current", ""))): _wahl("wheelie_gas", "Wheelie nur mit Gas", "", [[true, "Starke Mopeds", "Mit sehr viel Kraft kommt es im ersten Gang bei Vollgas von allein vorn hoch."], [false, "Nie", "Ohne %s bleibt das Vorderrad unten." % Belegung.name_von("kupplung", 0)]])
			_an("mitnehmen", "Freunde mitnehmen", "Online dürfen Freunde hinten bei dir aufsteigen, wenn du stehst.")
			_titel("Was im Ort los ist")
			_regel("polizei", "Polizei", [["aus", "Aus", "Es gibt keine Streife."], ["locker", "Locker", "Die Streife ermahnt dich erst und gibt bald auf."], ["normal", "Normal", "Die Streife schaut genau hin, bleibt dran und holt Verstärkung."], ["hart", "Hart", "Die Streife lässt kaum locker. Es kommen immer mehr Autos."]])
			_regel("verschleiss", "Teile gehen kaputt", [["locker", "Locker", "Es geht nur sehr selten etwas kaputt."], ["normal", "Normal", "Kaputt geht nur etwas, wenn du es übertreibst oder dein Moped nie pflegst."], ["realistisch", "Wie in echt", "Motor, Kette und Reifen brauchen Gefühl und Pflege."]])
			_regel("traffic", "Verkehr", [[0.0, "Keiner", "Du hast die Straßen für dich."], [.35, "Wenig", "Ab und zu ein Auto."], [.7, "Normal", "So viel wie im Ort üblich."], [1.0, "Viel", "Es ist immer etwas los."]])
			_mehr("Tageszeit, Wetter und Tipps.")
			_regel("tageszeit", "Tageszeit", [["laeuft", "Läuft weiter", "Es wird Abend, Nacht und wieder Morgen. Ein Tag dauert 48 Minuten."], ["morgen", "Immer Morgen", "Die Sonne steht tief, der Ort wacht auf."], ["mittag", "Immer Mittag", "Hell, beste Sicht."], ["abend", "Immer Abend", "Goldenes Licht."], ["nacht", "Immer Nacht", "Dunkel. Mach dein Licht an."]])
			_regel("wetter", "Wetter", [["wechselt", "Wechselt", "Mal Sonne, mal Regen, wie es kommt."], ["klar", "Immer Sonne", "Trockene Straße, die Reifen halten gut."], ["wolkig", "Immer Wolken", "Bedeckt, aber trocken."], ["regen", "Immer Regen", "Nasse Straße. Du rutschst leichter weg."], ["nebel", "Immer Nebel", "Du siehst nicht weit."], ["gewitter", "Immer Gewitter", "Regen, Blitz und Donner."]])
			_wahl("tipps", "Tipps", "", [["an", "An", "Du bekommst öfter einen Hinweis, was du tun kannst."], ["selten", "Nur selten", "Ab und zu kommt ein kleiner Hinweis."], ["aus", "Aus", "Keine Hinweise, auch nicht zu den Tasten. Die Tasten stehen unter Steuerung."]])
		4:
			_wahl("ui_skala", "Größe der Anzeige", "Macht Schrift und Knöpfe überall größer oder kleiner.", [[.85, "Klein"], [1.0, "Normal"], [1.15, "Groß"], [1.3, "Sehr groß"]]); _an("untertitel", "Untertitel", "Zeigt als Text, was Leute zu dir sagen.")
			_titel("Beim Fahren"); _wahl("hud", "Anzeige beim Fahren", "", [["voll", "Alles", "Tacho, Karte und Meldungen."], ["wenig", "Nur Tacho", "Der Rest bleibt weg."], ["aus", "Nichts", "Freie Sicht, gut für Bilder."]]); _wahl("karte_dreht", "Kleine Karte", "", [[true, "Dreht mit", "Oben ist immer da, wo du hinfährst."], [false, "Norden oben", "Die Karte bleibt fest."]]); _wahl("metric", "Geschwindigkeit", "Anzeige im Tacho.", [[true, "km/h"], [false, "mph"]], func(v: Variant) -> void: S.metric = v; _merken = .6; ui.hud.tacho._cfg = -1)
			_mehr("Farben, Kontrast, Zeitlupe und Hilfe bei Fehlern."); _wahl("untertitel_g", "Größe der Untertitel", "", [["klein", "Klein"], ["normal", "Normal"], ["gross", "Groß"]]); _an("kontrast", "Mehr Kontrast", "Dunklere Flächen hinter der Schrift.", true)
			_wahl("farben", "Farben für Gut und Schlecht", "Falls du manche Farben schlecht unterscheidest.", [["normal", "Grün und Rot"], ["rot_gruen", "Blau und Orange"], ["blau_gelb", "Türkis und Pink"]], func(v: Variant) -> void: S.farben = v; _merken = .6; anwenden(get_tree(), false))
			_an("ruhig", "Weniger Bewegung", "Keine Blitze, kein Blinken, ruhige Übergänge.", true); _an("zeitlupe", "Zeitlupe bei großen Tricks", "Bremst die Zeit kurz, wenn etwas Krasses passiert.")
			_titel("Etwas klappt nicht?"); _dazu(B.aktion("Protokoll zeigen", "Öffnet den Ordner mit den Protokolldateien. Schick uns die neueste, dann finden wir den Fehler.", func() -> void: load("res://scripts/core/startklar.gd").ordner())); _dazu(B.aktion("Rechnerdaten kopieren", "Grafikkarte, Treiber und Einstellungen in die Zwischenablage. Keine Namen, keine Passwörter.", func() -> void: DisplayServer.clipboard_set("\n".join(load("res://scripts/core/startklar.gd").rechner())); Events.toast.emit("Kopiert", "Mit Strg und V fügst du die Angaben ein.", "ok")))
		5: _kamera()
		6: _anleitungen()
		7: _reden = Reden.new(); _reden.bauen(self)
	mehr(_offen.get(i, false)); _nachbarn()
	_fokus_neu.call_deferred()
func _kamera() -> void:
	load("res://scripts/camera/camera_rig.gd").vorgaben_heben()
	var grad := func(v: float) -> String: return "%d°" % roundi(v)
	_wahl("kamera_abstand", "Abstand", "Wie weit die Kamera hinter dir fährt.", [["nah", "Nah"], ["normal", "Normal"], ["weit", "Weit"]]); _regl("fov", "Sichtfeld", "Größer = du siehst mehr vom Rand und es wirkt schneller.", 55, 100, 1, grad); _regl("shake", "Kamerawackeln", "Wie stark die Straße, harte Schläge und Stürze das Bild bewegen. 0 = ganz ruhig.", 0, 1, .05)
	_regl("kamera_mitlegen", "Mitlegen in Kurven", "Wie stark sich das Bild mit in die Kurve legt. 0 = immer gerade.", 0, 1, .05); _regl("kamera_empf", "Maus beim Umsehen", "Wie schnell der Blick deiner Maus oder dem rechten Stick folgt.", .3, 2.5, .1)
	# Seltenes bleibt zu, bis man es braucht
	_mehr("Welche Ansichten es gibt, Blick vom Lenker, Stuntkamera.")
	_titel("Diese Ansichten schaltet die Kamerataste durch"); var l: Array = Game.settings.get("kamera_ansichten", []); var alle := l.is_empty()
	for i in ANSICHTEN.size():
		var a: Array = ANSICHTEN[i]
		if Fahrzeug.wort() == "Auto": a = [a[0], Wagen.NAMEN.get(a[0], a[1]), Wagen.SAETZE.get(a[0], a[2])]
		var z := B.schalter(a[1], a[2], alle or a[0] in l, _ansicht.bind(a[0])); z.set_meta("ansicht", a[0]); _dazu(z)
	_titel("Am Lenker und im Helm"); _regl("fov_innen", "Sichtfeld am Lenker und im Helm", "Eigener Wert, damit Tacho und Straße zusammen ins Bild passen.", 55, 100, 1, grad); _an("ruhiger_horizont", "Ruhiger Horizont", "Lenker und Helm bleiben in Kurven gerade. Hilft, wenn dir schlecht wird.")
	_titel("Sonstiges"); _an("stuntkamera", "Stuntkamera", "Wechselt bei langen Wheelies von selbst zur Seite und wieder zurück."); _an("kamera_umkehren", "Hoch und runter tauschen", "Maus nach oben schaut nach unten.")
## Ansicht in die Runde nehmen oder herausnehmen. Eine bleibt immer an, sonst haette die Kamerataste nichts zu tun
func _ansicht(an: bool, m: String) -> void:
	var l := []; for z: Node in _liste.find_children("*", "", true, false): if z.has_meta("ansicht") and (an if z.get_meta("ansicht") == m else bool(z.wert)): l.append(z.get_meta("ansicht"))
	if l.is_empty(): l = ["verfolger"]; Events.toast.emit("Eine bleibt an", "Ohne Ansicht hätte die Kamerataste nichts zu tun.", "info"); for z: Node in _liste.find_children("*", "", true, false): if z.has_meta("ansicht") and z.get_meta("ansicht") == "verfolger": z.wert = true
	Game.settings.kamera_ansichten = l
func _fokus_neu() -> void:
	if ui.oberster() != self or not is_inside_tree(): return
	var f := get_viewport().gui_get_focus_owner(); if f == null or not is_ancestor_of(f): _reiter.zeile().grab_focus()
	_satz_jetzt()
## Pfeile: links hoch und runter bleibt in den Kapiteln, rechts geht es in die Zeilen
func _nachbarn() -> void:
	var l := _reiter.get_children(); var z := erster(_liste)
	for i in l.size(): var m: Control = l[i]; m.focus_neighbor_top = m.get_path_to(l[posmod(i - 1, l.size())]); m.focus_neighbor_bottom = m.get_path_to(l[(i + 1) % l.size()]); m.focus_neighbor_left = NodePath("."); m.focus_neighbor_right = m.get_path_to(z) if z else NodePath(".")
	if z: z.focus_neighbor_top = NodePath(".")
func _himmel(k: String, v: Variant) -> void: var h := get_tree().get_first_node_in_group("himmel"); if h and h.get(k) != null: h.set(k, v)
## Ein Satz zum Stand der Dinge, solange links ein Kapitel gewaehlt ist
func _stand() -> String:
	var S: Dictionary = Game.settings; var w := get_tree().root
	match _reiter.i:
		0: return "" if DisplayServer.get_name() == "headless" else "%s, berechnet mit %d × %d, gerade %d Bilder pro Sekunde." % [RenderingServer.get_video_adapter_name(), int(w.size.x * w.scaling_3d_scale), int(w.size.y * w.scaling_3d_scale), roundi(Engine.get_frames_per_second())]
		1: var m := get_tree().get_first_node_in_group("music"); return "Mit %s machst du die Musik jederzeit aus und an." % Belegung.name_von("musik", 0) + (" Gerade läuft %s von %s." % [m.title(), m.von()] if m and m.title() != "" else "")
		2: var p := Input.get_connected_joypads(); return "Feld auswählen, dann die neue Taste drücken. " + ("Gamepad: %s." % Input.get_joy_name(p[0]) if not p.is_empty() else "Es ist kein Gamepad angeschlossen.")
		3:
			if _fremd: return "Du fährst gerade in der Runde von jemand anderem. Was ein Schloss hat, bestimmt er."
			var p: float = {aus = 0.0, locker = .6, normal = 1.4, hart = 2.6}.get(Game.regel("polizei"), .6) + {aus = 0.0, locker = .3, normal = .7, realistisch = 1.8}.get(Game.regel("verschleiss"), .7) + (1.0 - float(Game.regel("assist"))) * 2.4 + (.5 if not S.auto_shift else 0.0); return "So wie es jetzt steht, ist das Spiel " + ("entspannt." if p < 1.4 else ("ausgewogen." if p < 3.0 else ("fordernd." if p < 5.0 else "knüppelhart.")))
		5: return "%s wechselt die Ansicht, länger halten schaut nach hinten. Direkt geht es mit F1 bis F%d." % [Belegung.name_von("kamera", 0), ANSICHTEN.size()]
		7: return _reden.stand() if is_instance_valid(_reden) else ""
	return ""
func _process(dt: float) -> void:
	_takt -= dt
	if _takt < 0.0:
		_takt = .4; if _reiter.i in [0, 1] and get_viewport().gui_get_focus_owner() in _reiter.get_children(): _satz.text = _stand()
		if _reiter.i == 1: get_tree().call_group("music", "hoerprobe", .9)                 # im Reiter Ton spielt die Musik so laut wie beim Fahren
	if _merken > 0.0: _merken -= dt; if _merken <= 0.0: Game.save_settings()
	if _warte > 0.0: _warte -= dt; if _warte <= 0.0: Events.graphics_changed.emit(str(Game.settings.preset))

# ------------------------------------------------------------------ Tasten belegen
class Belegung extends B.Druck:
	var aktion := ""; var slot := 0; var wartet := false; var dop := false
	func _init(a: String, s: int) -> void: super(); aktion = a; slot = s; custom_minimum_size = Vector2(178, 50)
	func satz() -> String: return "Enter oder Klick, dann die neue Taste drücken. Ist sie schon vergeben, tauschen die beiden. Esc bricht ab, Entf leert das Feld."
	func text_() -> String: return name_von(aktion, slot)
	static func name_von(a: String, s: int) -> String:
		var l: Array = Game.settings.keys.get(a, Eingabe.DEFAULT[a]); var t := l.filter(func(q: String) -> bool: return (q.begins_with("key") or q.begins_with("mouse")) == (s < 2)); var i := s if s < 2 else 0; if i >= t.size(): return "–"
		var q: String = t[i]; var v := q.get_slice(":", 1); if q.begins_with("joy"): return str(Eingabe.JOY.get(int(v), "Knopf " + v))
		if q.begins_with("axis"): return str(Eingabe.AXIS.get(v, "Achse " + v))
		if q.begins_with("mouse"): return "Maus " + v
		return {"Ctrl": "Strg", "Space": "Leertaste", "Escape": "Esc", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→"}.get(v, OS.get_keycode_string(_lage(OS.find_keycode_from_string(v))))
	static func _lage(k: Key) -> Key: var d := DisplayServer.keyboard_get_keycode_from_physical(k) if DisplayServer.get_name() != "headless" else k; return d if d != KEY_NONE else k
	func _draw() -> void:
		var e := weich(); var an := e > .45 or wartet; Z.schraege(self, Rect2(0, 3, size.x - size.y * Stil.SCHRAEGE, size.y - 6), Stil.PAPIER if wartet else Stil.FLAECHE3.lerp(Stil.PAPIER, e))
		Z.schreibe(self, "Drück …" if wartet else text_(), Vector2(size.x * .5, size.y * .5 + 9), Stil.schmal(), 26, Stil.RUSS if an else (Stil.TEXT if text_() != "–" else Stil.TEXT3), 1, size.x - 28)
## Kapitel "So geht's": kurz und mit den Tasten, die gerade gelten. Zwei Spalten
func _anleitung(r: Node, t: String, l: Array) -> void:
	if r.get_child_count() > 0: r.add_child(B.luft(26))
	r.add_child(Stil.label(t, "titel2")); r.add_child(B.luft(2)); for q: Array in l: r.add_child(B.Taste.new(q[0], q[1], 32) if q[0] != "" else Stil.label(q[1], "satz_leise", null, true))
func _anleitungen() -> void:
	var o := B.reihe(56); _liste.add_child(o); var a := B.spalte(10); var c := B.spalte(10); for v: VBoxContainer in [a, c]: v.size_flags_horizontal = SIZE_EXPAND_FILL; v.size_flags_stretch_ratio = 1.0; o.add_child(v)
	var tippen: bool = Game.wheelie_antippen(); var e: bool = Game.elektrisch(str(Game.state.get("current", ""))); var oben := "Oben hältst du es mit Gas und Loslassen im Wechsel. Kippt es dir zu weit, kratzt das Heck über die Straße. Du kannst sogar über senkrecht gehen: Bremse holt dich zurück, Dauergas wirft dich hinten runter."
	_anleitung(a, "Wheelie", [["kupplung", "Antippen: Wheelie-Modus an" if e else "Antippen: Er zieht vorn hoch"], ["gas", "Hebt das Vorderrad"], ["bremse", "Antippen, wenn es zu steil wird"], ["", oben + (" Noch einmal die erste Taste: wieder runter." if e else "")]] if tippen else [["kupplung", "Halten"], ["gas", "Dazu Vollgas, der Motor dreht hoch"], ["", "Dann die erste Taste loslassen: Das Vorderrad kommt hoch. Wenig Leistung braucht viel Drehzahl, bei viel Leistung reicht kurz antippen."], ["", oben + " Dauernd kuppeln macht die Kupplung nur heiß."]])
	_anleitung(a, "Springen", [["springen", "Antippen: kleiner Hüpfer"], ["springen", "Halten und loslassen: hoher Sprung"], ["", "Leichte Mopeds springen höher als schwere. Zu Fuß springst du mit derselben Taste."]])
	_anleitung(c, "Burnout", [["bremse", "Im Stand halten"], ["gas", "Dazu halten: Das Hinterrad dreht durch"], ["links", "Schwenkt das Heck, rechts genauso"], ["", "Bremse loslassen: Du fährst mit qualmendem Reifen los. Schwache Mopeds brauchen dazu kurz die Kupplung."]])
	_anleitung(c, "Stoppie", [["kupplung", "Halten, wenn du rollst"], ["bremse", "Dazu bremsen: Das Hinterrad kommt hoch"], ["gas", "Holt es schnell wieder runter"], ["", "Oben hältst du es mit Bremse und Loslassen im Wechsel. Zu lange gebremst, und du fliegst über den Lenker."]])
func _steuerung() -> void:
	var k := B.reihe(10); k.add_child(B.fuell()); for t: String in ["Taste", "Zweite", "Gamepad"]: var l := Stil.label(t, "satz_leise"); l.custom_minimum_size.x = 178; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; k.add_child(l)
	_liste.add_child(k)
	var rest: Array = Eingabe.DEFAULT.keys().filter(func(a: String) -> bool: return not a in WICHTIG and not GRUPPEN.any(func(g: Array) -> bool: return a in g[1]))
	for g: Array in [["", WICHTIG]] + GRUPPEN + ([["Weitere", rest]] if not rest.is_empty() else []):
		if g[1] == GRUPPEN[0][1]: _mehr("Alle anderen Tasten und alles auf Anfang.")
		if g[0] != "": _titel(g[0])
		for a: String in g[1]:
			if not Eingabe.DEFAULT.has(a) or a == "admin" and not _ist_admin(): continue
			_liste.add_child(_tastenzeile(a, Eingabe.name_fuer(a)))
	_titel("Alles auf Anfang"); _dazu(B.aktion("Standard wiederherstellen", "Setzt alle Tasten zurück.", func() -> void: ui.frage("Tasten zurücksetzen?", "Deine eigene Belegung geht verloren.", [["Zurücksetzen", "gefahr", func() -> void: Eingabe.reset_keys(); _zeige(2)], ["Behalten", "normal", Callable()]])))
	var hi := "Am Gamepad schalten Gang hoch und Gang runter zusammen die Automatik an oder aus."
	if "key:Shift" in Game.settings.keys.get("kupplung", Eingabe.DEFAULT.kupplung) + Game.settings.keys.get("gewicht_hinten", Eingabe.DEFAULT.gewicht_hinten): hi += "\nFragt Windows nach der Einrastfunktion? Das kommt, wenn du oft schnell Shift tippst. Klick auf Nein. Ganz abschalten: Windows-Einstellungen, Barrierefreiheit, Tastatur, Einrastfunktion."
	var hm := B.rand(20, 14, 0, 0); hm.add_child(Stil.label(hi, "satz_leise", null, true)); _liste.add_child(hm)
## Nur wer Admin ist, sieht die Taste dafuer
func _ist_admin() -> bool: var ad := get_tree().get_first_node_in_group("admin"); return ad != null and (ad.freigeschaltet() or ad.darf())
func _tastenzeile(a: String, t: String) -> Control:
	var r := B.reihe(10); r.custom_minimum_size.y = 56; var l := Stil.label(t, "satz"); l.size_flags_horizontal = SIZE_EXPAND_FILL; l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; r.add_child(B.luft(0, 10)); r.add_child(l); r.set_meta("aktion", a)
	for s in 3: var b := Belegung.new(a, s); b.accessibility_name = "%s, %s" % [Eingabe.name_fuer(a), ["Taste", "zweite Taste", "Gamepad"][s]]; b.pressed.connect(_warten.bind(b)); b.size_flags_vertical = SIZE_SHRINK_CENTER; r.add_child(b)
	return r
func _warten(b: Belegung) -> void: if _wartet.is_empty(): _wartet = [b]; b.wartet = true; b.folgt_maus = false; b.queue_redraw()
func taste(e: InputEvent) -> bool:
	if _wartet.is_empty(): return false
	var b: Belegung = _wartet[0]; var s := ""; var pad := b.slot == 2
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE and b.aktion != "pause": _ende_warten(); return true
		if e.physical_keycode in [KEY_DELETE, KEY_BACKSPACE]: _belege(b, ""); return true
		if not pad: s = Eingabe.to_text(e)
	elif e is InputEventMouseButton and e.pressed and not pad and e.button_index != MOUSE_BUTTON_LEFT: s = Eingabe.to_text(e)
	elif e is InputEventJoypadButton and e.pressed and pad: s = Eingabe.to_text(e)
	elif e is InputEventJoypadMotion and pad and absf(e.axis_value) > .7: s = Eingabe.to_text(e)
	if s != "": _belege(b, s)
	return e is InputEventKey or e is InputEventJoypadButton or e is InputEventMouseButton or e is InputEventJoypadMotion
func _ende_warten() -> void: var b: Belegung = _wartet[0]; b.wartet = false; b.queue_redraw(); (func() -> void: _wartet = []).call_deferred()
static func _teile(a: String) -> Array: var l: Array = Game.settings.keys.get(a, Eingabe.DEFAULT[a]); return [l.filter(func(q: String) -> bool: return q.begins_with("key") or q.begins_with("mouse")), l.filter(func(q: String) -> bool: return q.begins_with("joy") or q.begins_with("axis"))]
func _belege(b: Belegung, neu: String) -> void:
	var t := _teile(b.aktion); var l: Array = t[1 if b.slot == 2 else 0]; var i := 0 if b.slot == 2 else b.slot; var alt: String = l[i] if i < l.size() else ""
	if neu == "" and i < l.size(): l.remove_at(i)
	if neu != "":
		for a: String in Eingabe.DEFAULT:
			if a == b.aktion: continue
			var q := _teile(a)
			for x: Array in q:
				var k := x.find(neu); if k < 0: continue
				if alt != "": x[k] = alt
				else: x.remove_at(k)
			if neu in Game.settings.keys.get(a, Eingabe.DEFAULT[a]): Game.settings.keys[a] = q[0] + q[1]; Events.toast.emit("Getauscht", "„%s“ hatte diese Taste schon." % Eingabe.name_fuer(a), "info")
		if i < l.size(): l[i] = neu
		else: l.append(neu)
	Game.settings.keys[b.aktion] = t[0] + t[1]; Game.save_settings(); Eingabe.setup(); _ende_warten(); for n in _liste.find_children("*", "Button", true, false): (n as Control).queue_redraw()
	get_tree().call_group("zt_tasten", "neu")
