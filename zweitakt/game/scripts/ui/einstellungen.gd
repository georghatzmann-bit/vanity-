extends "res://scripts/ui/schirm.gd"
## Einstellungen. Alles wirkt sofort und wird beim Verlassen gespeichert. ergaenzen()/anwenden() ruft ui.gd beim Start.
const Eingabe := preload("res://scripts/core/input_setup.gd")
## Werte, die Game.default_settings() noch nicht kennt
const STANDARD := {fps_grenze = -1, lenkung = "normal", wheelie_gas = true, wheelie_selbst = false, auto_shift = true, kupplung_echt = false, stuntkamera = false, ruhiger_horizont = false, fov_innen = 72.0, zeitlupe = true, kamera_umkehren = false, tipps = "selten",
	hud = "voll", karte_dreht = true, untertitel = true, untertitel_g = "normal", ui_skala = 1.0, farben = "normal", kontrast = false, ruhig = false}
const REITER := ["Grafik", "Ton", "Steuerung", "Fahren", "Anzeige", "Kamera"]
## Fahrhilfe in drei Stufen: Wert fuer Game.settings.assist, Name, was dann passiert, Symbol (auch fahrhilfe.gd)
const HILFEN := [[1.0, "Leicht", "Du kippst beim Wheelie nie nach hinten um. Fehler fängt das Spiel für dich ab.", "gesicht"], [.6, "Normal", "So ist das Spiel gedacht. Du balancierst selbst, und zu viel Gas wirft dich nach hinten.", "moped"], [.1, "Echt", "Nichts hilft dir. Das Vorderrad steigt sofort, und jeder Fehler wirft dich ab.", "pokal"]]
const TON := [["vol_master", "Gesamt", "Alles zusammen."], ["vol_music", "Musik", "Radio beim Fahren und die Musik im Menü."], ["vol_engine", "Motor", "Dein Moped: Motor, Auspuff und Nitro."], ["vol_umgebung", "Umgebung", "Autos, Wind, Regen, Vögel und Glocken."], ["vol_fx", "Geräusche", "Reifen, Stürze und Funken."], ["vol_stimmen", "Hinweise und Funk", "Töne bei Meldungen, Polizeifunk und Publikum."], ["vol_ui", "Menü", "Klicks in den Menüs."]]
const GASTGEBER := "Das legt der Gastgeber fest."
## Ansichten wie in camera_rig.gd (F1 bis F7)
const ANSICHTEN := [["verfolger", "Verfolger", "Hinter dir. Beim Wheelie geht sie runter und wird weiter."], ["nah", "Nah dran", "Dicht hinter dir, wirkt schneller."], ["tief", "Tief am Hinterrad", "Knapp über dem Boden: Reifen, Qualm und Funken ganz groß."], ["seite", "Von der Seite", "Fährt neben dir her. So siehst du den Wheelie-Winkel am besten."], ["lenker", "Am Lenker", "Tacho und Vorderrad im Blick."], ["helm", "Helmkamera", "Durch deine eigenen Augen."], ["kino", "Kino", "Kameras am Straßenrand, wie im Film."]]
## Die ersten sechs braucht man wirklich, alles andere steht unter "Mehr"
const WICHTIG := ["gas", "bremse", "links", "rechts", "kupplung", "springen"]
const GRUPPEN := [["Schalten und Tricks", ["hoch", "runter", "schaltmodus", "gewicht_hinten", "gewicht_vorn", "handbremse", "vorderbremse", "nitro", "trick1", "trick2", "trick3"]], ["Sonstiges", ["interagieren", "handy", "karte", "kamera", "musik", "radio", "licht", "hupe", "reset", "foto", "pause"]]]
var _g_mehr := false; var _reiter: Control; var _rolle: ScrollContainer; var _liste: VBoxContainer; var _rechts: VBoxContainer; var _warte := -1.0; var _wartet: Array = []; var _werte := {}; var _takt := 0.0; var _merken := -1.0; var _ab := -1; var _knopf: Control; var _offen := {}          ## Zugeklapptes: ab welcher Zeile, Knopf, welche Reiter offen sind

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

func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["links_rechts", "Ändern"], ["blaettern", "Bereich"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Einstellungen"); _reiter = B.Reiter.new(REITER, 26); inhalt.add_child(_reiter); inhalt.add_child(B.trenner()); _reiter.gewechselt.connect(_zeige); var r := B.reihe(40); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r)
	_rolle = B.rolle(); r.add_child(_rolle); var m := B.rand(0, 4, 14, 24); m.size_flags_horizontal = SIZE_EXPAND_FILL; _rolle.add_child(m); _liste = B.spalte(6); m.add_child(_liste); _rechts = B.spalte(12); _rechts.custom_minimum_size.x = 400; r.add_child(_rechts)
func auf(d: Dictionary) -> void: Game.regeln_neu.connect(_regeln_neu); _reiter.setze(int(d.get("reiter", 0)), false); _zeige(_reiter.i)
func zu() -> void: _fertig(); if Game.regeln_neu.is_connected(_regeln_neu): Game.regeln_neu.disconnect(_regeln_neu)
func blaettern(d: int) -> void: if _wartet.is_empty(): _reiter.blaettern(d)
func fokus_start() -> Control: return erster(_liste)
## Fenster und Bildtakt nur anfassen, wenn genau die geaendert wurden: sonst sprang das Fenster bei jedem Reglerschritt unter der Maus weg
func _setze(k: String, sofort := true) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; _merken = .6; if sofort: anwenden(get_tree(), k in ["fullscreen", "vsync"])
func _verzoegert(k: String) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; _warte = .35
func _fertig() -> void:
	if _warte > 0.0: Events.graphics_changed.emit(str(Game.settings.preset)); _warte = -1.0
	_merken = -1.0; Game.save_settings()
func _titel(t: String) -> void: var l := Stil.label(t.to_upper(), "klein", Stil.AKZENT); l.custom_minimum_size.y = 40; l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; _liste.add_child(l)
func _an(k: String, titel: String, hilfe: String, sofort := false) -> Control: var z := B.schalter(titel, hilfe, bool(Game.settings.get(k, STANDARD.get(k, false))), _setze(k, sofort)); _liste.add_child(z); return z
func _regl(k: String, titel: String, hilfe: String, von: float, bis: float, st: float, form := Callable(), spaet := false) -> void: _liste.add_child(B.regler(titel, hilfe, float(Game.settings.get(k, STANDARD.get(k, von))), von, bis, st, _verzoegert(k) if spaet else _setze(k), form))
func _wahl(k: String, titel: String, hilfe: String, o: Array, tu := Callable(), wert: Variant = null) -> void: _liste.add_child(B.auswahl(titel, hilfe, wert if wert != null else Game.settings.get(k, STANDARD.get(k)), o, tu if tu.is_valid() else _setze(k)))
## Eine Spielregel: laeuft ueber Game.setze_regel(). In der Runde eines anderen sichtbar, aber zu
func _regel(k: String, titel: String, o: Array, hilfe := "") -> void:
	var z := B.auswahl(titel, hilfe, Game.regel(k), o, func(v: Variant) -> void: Game.setze_regel(k, v); _merken = .6); z.set_meta("regel", k); if Game.fremde_runde(): z.gesperrt = GASTGEBER
	_liste.add_child(z)
## Runde betreten, verlassen oder Gastgeber stellt um, waehrend die Einstellungen offen sind
func _regeln_neu() -> void: if _reiter.i == 3 and Game.fremde_runde() != _fremd: _zeige(3)
var _fremd := false
static func hilfe_stufe(w: float) -> Array:
	var b: Array = HILFEN[0]
	for q: Array in HILFEN: if absf(q[0] - w) < absf(b[0] - w): b = q
	return b
## Die drei Karten Leicht, Normal, Echt. In einer Runde darf der Gastgeber die Hilfe begrenzen
static func hilfe_karten(tu: Callable) -> Control:
	var k := B.Karten.new(HILFEN, hilfe_stufe(float(Game.regel("assist")))[0]); k.gewaehlt.connect(tu)
	for c: Control in k.get_children(): if float(c.wert) > float(Game.regel("assist_max")) + .01: c.sperre(GASTGEBER)
	return k
## Alles, was nach diesem Aufruf in die Liste kommt, ist zugeklappt, bis man "Mehr" drueckt. Je Seite sind hoechstens etwa sechs Zeilen zu sehen, Seltenes gehoert hierher
func _mehr(was: String) -> void:
	_knopf = B.aktion("Mehr", was, func() -> void: mehr(not _offen.get(_reiter.i, false)), "pfeil_u"); _liste.add_child(_knopf); _ab = _liste.get_child_count()
func mehr(auf_: bool) -> void:
	if _ab < 0: return
	_offen[_reiter.i] = auf_; _knopf.titel = "Weniger" if auf_ else "Mehr"; _knopf.symbol = "pfeil_o" if auf_ else "pfeil_u"; _knopf.queue_redraw()
	for i in range(_ab, _liste.get_child_count()): (_liste.get_child(i) as Control).visible = auf_
func _kasten(t: String) -> VBoxContainer: var h := B.Glas.new(24); _rechts.add_child(h); var v := B.spalte(12); h.add_child(v); v.add_child(Stil.label(t, "kopf2")); return v
func _zeige(i: int) -> void:
	_fertig(); B.leeren(_liste); B.leeren(_rechts); _werte.clear(); _rolle.scroll_vertical = 0; _ab = -1; var S: Dictionary = Game.settings
	match i:
		0:
			var St: Script = load("res://scripts/core/startklar.gd"); var tu := func(f: String, x: Array) -> void: get_tree().callv("call_group", ["startklar", f] + x)
			var z_auto := _an("stufe_auto", "Automatisch (empfohlen)", "Das Spiel misst mit und stellt die Grafik so ein, dass es flüssig läuft.")
			var z_stufe := B.auswahl("Grafik", "", S.preset, [["niedrig", "Niedrig", "Für Laptops und ältere Rechner."], ["mittel", "Mittel", "Für ältere und kleinere Grafikkarten."], ["hoch", "Hoch", "Für gute Grafikkarten wie die RTX 3060 Ti."], ["ultra", "Ultra", "Nur für sehr starke Grafikkarten. Braucht mehr als doppelt so viel wie Hoch."]])
			var z_aufl := B.regler("Auflösung", "Weniger läuft schneller, mehr ist schärfer.", St.innen(), .5, 1.25, .01)
			_liste.add_child(z_stufe); _liste.add_child(z_aufl)
			z_auto.geaendert.connect(func(an: bool) -> void:
				if not an: S.render_scale = St.bild
				tu.call("automatik", [an]); z_stufe.wert = S.preset; z_aufl.wert = St.innen())
			z_stufe.geaendert.connect(func(v: Variant) -> void: S.preset = v; S.render_scale = load("res://scripts/world/sky.gd").stufe(v).skala; z_auto.wert = false; z_aufl.wert = S.render_scale; if S.stufe_auto: S.stufe_auto = false; tu.call("aus", []); _warte = .35)
			z_aufl.geaendert.connect(func(v: Variant) -> void: S.render_scale = v; z_auto.wert = false; if S.stufe_auto: S.stufe_auto = false; tu.call("aus", []); _warte = .35)
			for q: Array in [["fullscreen", "Vollbild", "Aus zeigt das Spiel in einem Fenster. Auch mit F11."], ["vsync", "Bild ruhig halten (VSync)", "Verhindert zerrissene Bilder. Am besten anlassen."]]: var z := B.schalter(q[1], q[2], bool(S.get(q[0], true)), func(v: Variant) -> void: S[q[0]] = v; if q[0] == "fullscreen": St.fenster(v); St.bildtakt()); _liste.add_child(z)
			_wahl("fps_grenze", "Bilder pro Sekunde begrenzen", "", [[0, "Keine Grenze", "So viele Bilder, wie dein Rechner schafft."], [-1, "Passend zum Bildschirm", "So viele Bilder, wie dein Bildschirm zeigen kann. Sehr gleichmäßig."], [30, "30", "Spart viel Strom."], [60, "60", "Gleichmäßig und leise."], [90, "90", "Hält den Lüfter leiser."], [120, "120", "Hält den Lüfter leiser."], [144, "144", "Hält den Lüfter leiser."], [240, "240", "Für sehr schnelle Bildschirme."]], func(v: Variant) -> void: S.fps_grenze = v; St.bildtakt())
			if not _g_mehr: _liste.add_child(B.aktion("Mehr", "Bewegungsunschärfe und Messwerte.", func() -> void: _g_mehr = true; _zeige(0)))
			else: _an("motion_blur", "Bewegungsunschärfe", "Verwischt den Rand bei hohem Tempo."); _an("vollbild_exklusiv", "Vollbild exklusiv", "Nur zum Ausprobieren, wenn es sonst ruckelt. Dann flackert das Bild kurz, wenn du auf ein anderes Fenster gehst.").geaendert.connect(func(_v: Variant) -> void: St.fenster(bool(S.fullscreen))); _an("leistung", "Messwerte zeigen", "Zeigt oben im Bild, wie schnell das Spiel läuft. Hilft uns, wenn etwas ruckelt.")
			_werte_block("Dein Rechner", [["gpu", "Grafikkarte"], ["fenster", "Bildschirm"], ["render", "Berechnet mit"], ["fps", "Bilder pro Sekunde"]])
		1:
			_titel("Lautstärke"); for q: Array in TON.slice(0, 5): _liste.add_child(B.TonZeile.new(q[0], q[1], q[2]))
			var m := get_tree().get_first_node_in_group("music"); if m: _liste.add_child(B.RadioZeile.new())
			_mehr("Sender, Hinweise und Klicks im Menü.")
			if m: _liste.add_child(B.auswahl("Sender", "Beim Fahren wechselst du ihn mit der Taste %s." % Belegung.name_von("radio", 0), m.station if m.radio_an() else int(S.get("radio_vor", 0)), range(m.AUS).map(func(k: int) -> Array: return [k, m.STATIONS[k][0]]), func(v: Variant) -> void: m.waehle(int(v))))
			for q: Array in TON.slice(5): _liste.add_child(B.TonZeile.new(q[0], q[1], q[2]))
			var v := _kasten("Schnell leise"); v.add_child(B.Taste.new("musik", "Musik aus und wieder an", 30)); v.add_child(Stil.label("Geht immer, auch beim Fahren und beim Laden. Der Lautsprecher vor jedem Regler schaltet nur diesen einen stumm.", "text", Stil.TEXT2, true))
			_werte_block("Gerade läuft", [["sender", "Sender"], ["titel", "Titel"]])
		2: _steuerung()
		3:
			_fremd = Game.fremde_runde(); _titel("Wie viel hilft dir das Spiel beim Fahren?"); _liste.add_child(hilfe_karten(func(v: Variant) -> void: S.assist = float(v); _merken = .6))
			_wahl("lenkung", "Lenkung", "", [["ruhig", "Ruhig", "Noch gemütlicher: legt sich langsam in die Kurve und geht vor engen Ecken stärker vom Gas."], ["normal", "Normal", "Taste halten, bis die Kurve fertig ist, dann loslassen. Kurz tippen rückt nur ein Stück zur Seite."], ["direkt", "Direkt", "Legt sich fast doppelt so schnell um. Für Geübte, du musst öfter gegenlenken."]])      # gehoert jedem Fahrer selbst, auch in einer fremden Runde (lenkung.gd ARTEN)
			if not Game.elektrisch(str(Game.state.get("current", ""))) and not Game.stufenlos(str(Game.state.get("current", ""))): _wahl("schaltung", "Schalten", "", [["auto", "Automatik", "Die Gänge wechseln von selbst."], ["hand", "Von Hand", "Du wechselst die Gänge selbst: %s hoch, %s runter." % [Belegung.name_von("hoch", 0), Belegung.name_von("runter", 0)]], ["echt", "Wie in echt", "Von Hand und mit Kupplung (%s). Ohne Kupplung kratzt es oder der Motor geht aus." % Belegung.name_von("kupplung", 0)]], func(v: Variant) -> void: S.auto_shift = v == "auto"; S.kupplung_echt = v == "echt"; _merken = .6, "auto" if S.auto_shift else ("echt" if S.kupplung_echt else "hand"))
			if not Game.elektrisch(str(Game.state.get("current", ""))) and not Game.stufenlos(str(Game.state.get("current", ""))): _wahl("wheelie_selbst", "Kupplung beim Wheelie", "", [[false, "Selbst", "%s halten, Gas geben, loslassen. Je stärker das Moped, desto kürzer." % Belegung.name_von("kupplung", 0)], [true, "Macht der Fahrer", "%s nur antippen, dann Gas. Kuppeln tut er allein." % Belegung.name_von("kupplung", 0)]])
			if not Game.elektrisch(str(Game.state.get("current", ""))): _wahl("wheelie_gas", "Wheelie nur mit Gas", "", [[true, "Starke Mopeds", "Mit sehr viel Kraft kommt es im ersten Gang bei Vollgas von allein vorn hoch."], [false, "Nie", "Ohne %s bleibt das Vorderrad unten." % Belegung.name_von("kupplung", 0)]])
			_titel("Was im Ort los ist")
			_regel("polizei", "Polizei", [["aus", "Aus", "Es gibt keine Streife."], ["locker", "Locker", "Die Streife ermahnt dich erst und gibt bald auf."], ["normal", "Normal", "Die Streife schaut genau hin, bleibt dran und holt Verstärkung."], ["hart", "Hart", "Die Streife lässt kaum locker. Es kommen immer mehr Autos."]])
			_regel("verschleiss", "Teile gehen kaputt", [["locker", "Locker", "Da musst du es schon sehr wild treiben."], ["normal", "Normal", "Kaputt geht nur etwas, wenn du es übertreibst oder dein Moped nie pflegst."], ["realistisch", "Wie in echt", "Motor, Kette und Reifen brauchen Gefühl und Pflege."]])
			_regel("traffic", "Verkehr", [[0.0, "Keiner", "Du hast die Straßen für dich."], [.35, "Wenig", "Ab und zu ein Auto."], [.7, "Normal", "So viel wie im Ort üblich."], [1.0, "Viel", "Es ist immer etwas los."]])
			_mehr("Tageszeit, Wetter und Tipps.")
			_regel("tageszeit", "Tageszeit", [["laeuft", "Läuft weiter", "Es wird Abend, Nacht und wieder Morgen. Ein Tag dauert 48 Minuten."], ["morgen", "Immer Morgen", "Die Sonne steht tief, der Ort wacht auf."], ["mittag", "Immer Mittag", "Hell, beste Sicht."], ["abend", "Immer Abend", "Goldenes Licht."], ["nacht", "Immer Nacht", "Dunkel. Mach dein Licht an."]])
			_regel("wetter", "Wetter", [["wechselt", "Wechselt", "Mal Sonne, mal Regen, wie es kommt."], ["klar", "Immer Sonne", "Trockene Straße, die Reifen halten gut."], ["wolkig", "Immer Wolken", "Bedeckt, aber trocken."], ["regen", "Immer Regen", "Nasse Straße. Du rutschst leichter weg."], ["nebel", "Immer Nebel", "Du siehst nicht weit."], ["gewitter", "Immer Gewitter", "Regen, Blitz und Donner."]])
			_wahl("tipps", "Tipps", "", [["an", "An", "Du bekommst öfter einen Hinweis, was du tun kannst."], ["selten", "Nur selten", "Ab und zu kommt ein kleiner Hinweis."], ["aus", "Aus", "Keine Hinweise, auch nicht zu den Tasten. Die Tasten stehen unter Steuerung."]])
			_werte_block("So spielst du", [["schwer", "Insgesamt"]]); _rechts.get_child(-1).get_child(0).add_child(Stil.label(("Du fährst gerade in der Runde von jemand anderem. Was ein Schloss hat, bestimmt er." if _fremd else "Alles hier kannst du jederzeit ändern, auch mitten in der Fahrt. Fährst du bei jemand anderem mit, gelten seine Regeln."), "text", Stil.TEXT2, true))
		4:
			_titel("Lesen und Sehen"); _wahl("ui_skala", "Größe der Anzeige", "Macht Schrift und Knöpfe überall größer oder kleiner.", [[.85, "Klein"], [1.0, "Normal"], [1.15, "Groß"], [1.3, "Sehr groß"]]); _an("untertitel", "Untertitel", "Zeigt als Text, was Leute zu dir sagen.")
			_titel("Beim Fahren"); _wahl("hud", "Anzeige beim Fahren", "", [["voll", "Alles", "Tacho, Karte und Meldungen."], ["wenig", "Nur Tacho", "Der Rest bleibt weg."], ["aus", "Nichts", "Freie Sicht, gut für Bilder."]]); _wahl("karte_dreht", "Kleine Karte", "", [[true, "Dreht mit", "Oben ist immer da, wo du hinfährst."], [false, "Norden oben", "Die Karte bleibt fest."]]); _wahl("metric", "Geschwindigkeit", "Anzeige im Tacho.", [[true, "km/h"], [false, "mph"]], func(v: Variant) -> void: S.metric = v; _merken = .6; ui.hud.tacho._cfg = -1)
			_mehr("Farben, Kontrast, Zeitlupe und Hilfe bei Fehlern."); _wahl("untertitel_g", "Größe der Untertitel", "", [["klein", "Klein"], ["normal", "Normal"], ["gross", "Groß"]]); _an("kontrast", "Mehr Kontrast", "Dunklere Flächen hinter der Schrift.", true)
			_wahl("farben", "Farben für Gut und Schlecht", "Falls du manche Farben schlecht unterscheidest.", [["normal", "Grün und Rot"], ["rot_gruen", "Blau und Orange"], ["blau_gelb", "Türkis und Pink"]], func(v: Variant) -> void: S.farben = v; _merken = .6; anwenden(get_tree(), false); _vorschau())
			_an("ruhig", "Weniger Bewegung", "Keine Blitze, kein Blinken, ruhige Übergänge.", true); _an("zeitlupe", "Zeitlupe bei großen Tricks", "Bremst die Zeit kurz, wenn etwas Krasses passiert.")
			_titel("Etwas klappt nicht?"); _liste.add_child(B.aktion("Protokoll zeigen", "Öffnet den Ordner mit den Protokolldateien. Schick uns die neueste, dann finden wir den Fehler.", func() -> void: load("res://scripts/core/startklar.gd").ordner())); _liste.add_child(B.aktion("Rechnerdaten kopieren", "Grafikkarte, Treiber und Einstellungen in die Zwischenablage. Keine Namen, keine Passwörter.", func() -> void: DisplayServer.clipboard_set("\n".join(load("res://scripts/core/startklar.gd").rechner())); Events.toast.emit("Kopiert", "Mit Strg und V fügst du die Angaben ein.", "ok")))
			_vorschau()
		5: _kamera()
	mehr(_offen.get(i, false))
	_fokus_neu.call_deferred()
func _kamera() -> void:
	load("res://scripts/camera/camera_rig.gd").vorgaben_heben()
	var grad := func(v: float) -> String: return "%d°" % roundi(v)
	_titel("Bild"); _wahl("kamera_abstand", "Abstand", "Wie weit die Kamera hinter dir fährt.", [["nah", "Nah"], ["normal", "Normal"], ["weit", "Weit"]]); _regl("fov", "Sichtfeld", "Größer = du siehst mehr vom Rand und es wirkt schneller.", 55, 100, 1, grad); _regl("shake", "Kamerawackeln", "Wie stark Stürze und harte Schläge das Bild schütteln.", 0, 1, .05)
	_regl("kamera_mitlegen", "Mitlegen in Kurven", "Wie stark sich das Bild mit in die Kurve legt. 0 = immer gerade.", 0, 1, .05); _regl("kamera_empf", "Maus beim Umsehen", "Wie schnell der Blick deiner Maus oder dem rechten Stick folgt.", .3, 2.5, .1)
	# Seltenes bleibt zu, bis man es braucht
	var haupt := _liste; var mehr := B.spalte(6); mehr.visible = false; var z0: Control = B.aktion("Mehr", "Ansichten auswählen, Blick vom Lenker, Stuntkamera.", func() -> void: mehr.visible = not mehr.visible); haupt.add_child(z0); haupt.add_child(mehr); _liste = mehr
	_titel("Welche Ansichten durchgeschaltet werden"); var l: Array = Game.settings.get("kamera_ansichten", []); var alle := l.is_empty()
	for i in ANSICHTEN.size(): var a: Array = ANSICHTEN[i]; var z := B.schalter(a[1], a[2], alle or a[0] in l, _ansicht.bind(a[0])); z.set_meta("ansicht", a[0]); _liste.add_child(z)
	_titel("Am Lenker und im Helm"); _regl("fov_innen", "Sichtfeld am Lenker und im Helm", "Eigener Wert, damit Tacho und Straße zusammen ins Bild passen.", 55, 100, 1, grad); _an("ruhiger_horizont", "Ruhiger Horizont", "Lenker und Helm bleiben in Kurven gerade. Hilft, wenn dir schlecht wird.")
	_titel("Sonstiges"); _an("stuntkamera", "Stuntkamera", "Wechselt bei langen Wheelies von selbst zur Seite und wieder zurück."); _an("kamera_umkehren", "Hoch und runter tauschen", "Maus nach oben schaut nach unten.")
	_liste = haupt
	var h := B.Glas.new(24); _rechts.add_child(h); var v := B.spalte(12); h.add_child(v); v.add_child(Stil.label("So wechselst du", "kopf2")); v.add_child(B.Taste.new("kamera", "Nächste Ansicht", 27)); v.add_child(Stil.label("Länger halten = Blick zurück. Mit der Maus oder dem rechten Stick schaust du dich um. Beim Fahren kommt der Blick von selbst zurück.", "text", Stil.TEXT2, true)); v.add_child(B.trenner()); v.add_child(Stil.label("Direkt auswählen", "hinweis")); for i in ANSICHTEN.size(): v.add_child(_kappe("F%d" % (i + 1), ANSICHTEN[i][1]))
## Ansicht in die Runde nehmen oder herausnehmen. Eine bleibt immer an, sonst haette die Kamerataste nichts zu tun
func _ansicht(an: bool, m: String) -> void:
	var l := []; for z: Node in _liste.find_children("*", "", true, false): if z.has_meta("ansicht") and (an if z.get_meta("ansicht") == m else bool(z.wert)): l.append(z.get_meta("ansicht"))
	if l.is_empty(): l = ["verfolger"]; Events.toast.emit("Eine bleibt an", "Ohne Ansicht hätte die Kamerataste nichts zu tun.", "info"); for z: Node in _liste.find_children("*", "", true, false): if z.has_meta("ansicht") and z.get_meta("ansicht") == "verfolger": z.wert = true
	Game.settings.kamera_ansichten = l
func _fokus_neu() -> void: if ui.oberster() == self and is_inside_tree(): var c := fokus_start(); if c: c.grab_focus(); _rolle.scroll_vertical = 0
func _himmel(k: String, v: Variant) -> void: var h := get_tree().get_first_node_in_group("himmel"); if h and h.get(k) != null: h.set(k, v)
func _werte_block(t: String, l: Array) -> void:
	var k := B.Glas.new(24); _rechts.add_child(k); var v := B.spalte(12); k.add_child(v); v.add_child(Stil.label(t, "kopf2")); for q: Array in l: var z := B.spalte(0); z.add_child(Stil.label(q[1], "hinweis")); var w := Stil.label("–", "fett", null, true); z.add_child(w); v.add_child(z); _werte[q[0]] = w
	_werte_neu()
func _vorschau() -> void:
	B.leeren(_rechts); var k := B.Glas.new(24); _rechts.add_child(k); var v := B.spalte(14); k.add_child(v); v.add_child(Stil.label("So sieht das aus", "kopf2")); for q: Array in [["Mehr Leistung", .35, .72], ["Weniger Gewicht", .8, .55]]: v.add_child(Stil.label(q[0], "hinweis")); var b := B.Balken.new(10); v.add_child(b); b.setze(q[1], q[2])
	v.add_child(B.luft(4)); var r := B.reihe(10); r.add_child(Sym.rect("haken", 22, Stil.gut())); r.add_child(Stil.label("Gut", "text")); r.add_child(B.luft(0, 16)); r.add_child(Sym.rect("warnung", 22, Stil.schlecht())); r.add_child(Stil.label("Schlecht", "text")); v.add_child(r)
func _werte_neu() -> void:
	for k: String in _werte:
		var t := "–"; var S: Dictionary = Game.settings; var m := get_tree().get_first_node_in_group("music")
		match k:
			"gpu": t = RenderingServer.get_video_adapter_name() if DisplayServer.get_name() != "headless" else "–"
			"fenster": t = "%d × %d" % [get_tree().root.size.x, get_tree().root.size.y]
			"render": var f := get_tree().root.scaling_3d_scale; t = "%d × %d" % [int(get_tree().root.size.x * f), int(get_tree().root.size.y * f)]
			"fps": t = str(roundi(Engine.get_frames_per_second()))
			"sender": t = str(m.station_name()) if m else "–"
			"titel": t = "%s von %s" % [m.title(), m.von()] if m and m.title() != "" else "Stille"
			"schwer": var p: float = {aus = 0.0, locker = .6, normal = 1.4, hart = 2.6}.get(Game.regel("polizei"), .6) + {aus = 0.0, locker = .3, normal = .7, realistisch = 1.8}.get(Game.regel("verschleiss"), .7) + (1.0 - float(Game.regel("assist"))) * 2.4 + (.5 if not S.auto_shift else 0.0); t = "Entspannt" if p < 1.4 else ("Ausgewogen" if p < 3.0 else ("Fordernd" if p < 5.0 else "Knüppelhart"))
		(_werte[k] as Label).text = t
func _process(dt: float) -> void:
	_takt -= dt
	if _takt < 0.0: _takt = .4; _werte_neu(); if _reiter.i == 1: get_tree().call_group("music", "hoerprobe", .9)                 # im Reiter Ton spielt die Musik so laut wie beim Fahren
	if _merken > 0.0: _merken -= dt; if _merken <= 0.0: Game.save_settings()
	if _warte > 0.0: _warte -= dt; if _warte <= 0.0: Events.graphics_changed.emit(str(Game.settings.preset))

# ------------------------------------------------------------------ Tasten belegen
class Belegung extends B.Druck:
	var aktion := ""; var slot := 0; var wartet := false; var dop := false
	func _init(a: String, s: int) -> void: super(); aktion = a; slot = s; custom_minimum_size = Vector2(150, 48)
	func text_() -> String: return name_von(aktion, slot)
	static func name_von(a: String, s: int) -> String:
		var l: Array = Game.settings.keys.get(a, Eingabe.DEFAULT[a]); var t := l.filter(func(q: String) -> bool: return (q.begins_with("key") or q.begins_with("mouse")) == (s < 2)); var i := s if s < 2 else 0; if i >= t.size(): return "–"
		var q: String = t[i]; var v := q.get_slice(":", 1); if q.begins_with("joy"): return str(Eingabe.JOY.get(int(v), "Knopf " + v))
		if q.begins_with("axis"): return str(Eingabe.AXIS.get(v, "Achse " + v))
		if q.begins_with("mouse"): return "Maus " + v
		return {"Ctrl": "Strg", "Space": "Leertaste", "Escape": "Esc", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→"}.get(v, OS.get_keycode_string(_lage(OS.find_keycode_from_string(v))))
	static func _lage(k: Key) -> Key: var d := DisplayServer.keyboard_get_keycode_from_physical(k) if DisplayServer.get_name() != "headless" else k; return d if d != KEY_NONE else k
	func _draw() -> void:
		var e := weich(); draw_style_box(Stil.box(Stil.AKZENT if wartet else Color(0, 0, 0, .28).lerp(Color(1, 1, 1, .14), e), 7, Color(1, 1, 1, .09)), Rect2(Vector2.ZERO, size)); if e > .01 and not wartet: draw_style_box(Stil.rahmen(Color(Stil.AKZENT, e), 7, 2), Rect2(Vector2.ZERO, size))
		Z.schreibe(self, "Drück …" if wartet else text_(), Vector2(size.x * .5, size.y * .5 + 7), Stil.kopf(), 20, Stil.AUF_AKZENT if wartet else (Stil.TEXT if text_() != "–" else Stil.TEXT3), 1, size.x - 12)
func _anleitung(r: Node, t: String, l: Array) -> void:
	var h := B.Glas.new(20); h.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(h); var v := B.spalte(10); h.add_child(v); v.add_child(Stil.label(t, "kopf2"))
	for q: Array in l: v.add_child(B.Taste.new(q[0], q[1], 30) if q[0] != "" else Stil.label(q[1], "text", Stil.TEXT2, true))
func _steuerung() -> void:
	var o := B.reihe(12); _liste.add_child(o); var tippen: bool = Game.wheelie_antippen(); var e: bool = Game.elektrisch(str(Game.state.get("current", ""))); var oben := "Oben hältst du es mit Gas und Loslassen im Wechsel. Ganz hinten kratzt das Heck über die Straße, ein Tipp auf die Bremse holt dich zurück."
	_anleitung(o, "So geht ein Wheelie", [["kupplung", "Antippen: Wheelie-Modus an" if e else "Antippen: Der Fahrer zieht vorn hoch"], ["gas", "Hebt das Vorderrad"], ["bremse", "Antippen, wenn es zu steil wird"], ["", oben + (" Noch einmal die erste Taste: wieder runter." if e else "")]] if tippen else [["kupplung", "Halten"], ["gas", "Dazu Vollgas, der Motor dreht hoch"], ["", "Dann die erste Taste loslassen: Das Vorderrad kommt hoch. Wenig Leistung braucht viel Drehzahl, bei viel Leistung reicht kurz antippen."], ["", oben + " Dauernd kuppeln bringt nichts, davon wird die Kupplung nur heiß."]])
	_anleitung(o, "So geht ein Stoppie", [["kupplung", "Halten, wenn du rollst"], ["bremse", "Dazu bremsen: Das Hinterrad kommt hoch"], ["gas", "Holt es schnell wieder runter"], ["", "Oben hältst du es mit Bremse und Loslassen im Wechsel. Zu lange gebremst, und du fliegst über den Lenker."]])
	var sp := B.reihe(12); _liste.add_child(sp); _anleitung(sp, "So springst du", [["springen", "Kurz antippen: kleiner Hüpfer, reicht für den Bordstein"], ["springen", "Halten und loslassen: hoher Sprung"], ["", "Leichte Mopeds springen höher als schwere. Zu Fuß springst du mit derselben Taste."]])
	if "key:Shift" in Game.settings.keys.get("kupplung", Eingabe.DEFAULT.kupplung) + Game.settings.keys.get("gewicht_hinten", Eingabe.DEFAULT.gewicht_hinten):
		var f := B.Flaeche.new(0, Color(1, 1, 1, .035)); f.linie = Color(0, 0, 0, 0); f.innen_rand(18, 12); _liste.add_child(f); f.add_child(Stil.label("Fragt Windows nach der Einrastfunktion? Das kommt, wenn du oft schnell Shift tippst. Klick auf Nein. Ganz abschalten: Windows-Einstellungen, Barrierefreiheit, Tastatur, Einrastfunktion.", "text", Stil.TEXT2, true))
	var k := B.reihe(8); k.add_child(B.fuell()); for t: String in ["Taste", "Zweite Taste", "Gamepad"]: var l := Stil.label(t, "klein"); l.custom_minimum_size.x = 150; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; k.add_child(l)
	_liste.add_child(k)
	var rest: Array = Eingabe.DEFAULT.keys().filter(func(a: String) -> bool: return not a in WICHTIG and not GRUPPEN.any(func(g: Array) -> bool: return a in g[1]))
	for g: Array in [["Das brauchst du", WICHTIG]] + GRUPPEN + ([["Weitere", rest]] if not rest.is_empty() else []):
		if g[1] == GRUPPEN[0][1]: _mehr("Alle anderen Tasten.")
		_titel(g[0]); for a: String in g[1]:
			if not Eingabe.DEFAULT.has(a): continue
			var f := B.Flaeche.new(0, Color(1, 1, 1, .035)); f.linie = Color(0, 0, 0, 0); f.innen_rand(18, 6); var r := B.reihe(8); f.add_child(r); var l := Stil.label(Eingabe.name_fuer(a), "text"); l.size_flags_horizontal = SIZE_EXPAND_FILL; l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; r.add_child(l); r.set_meta("aktion", a)
			for s in 3: var b := Belegung.new(a, s); b.accessibility_name = "%s, %s" % [Eingabe.name_fuer(a), ["Taste", "zweite Taste", "Gamepad"][s]]; b.pressed.connect(_warten.bind(b)); r.add_child(b)
			_liste.add_child(f)
	_titel("Alles auf Anfang"); _liste.add_child(B.aktion("Standard wiederherstellen", "Setzt alle Tasten zurück.", func() -> void: ui.frage("Tasten zurücksetzen?", "Deine eigene Belegung geht verloren.", [["Zurücksetzen", "gefahr", func() -> void: Eingabe.reset_keys(); _zeige(2)], ["Behalten", "normal", Callable()]]), "neu"))
	var v := _kasten("Tasten ändern"); v.add_child(Stil.label("Feld auswählen, dann die neue Taste drücken. War sie schon vergeben, tauschen die beiden.", "text", Stil.TEXT2, true)); v.add_child(Stil.label("Esc bricht ab, Entf leert das Feld.", "text", Stil.TEXT2, true)); v.add_child(B.trenner()); v.add_child(Stil.label("Am Gamepad: Gang hoch und Gang runter zusammen drücken schaltet die Automatik an oder aus.", "text", Stil.TEXT2, true)); v.add_child(B.trenner()); var pads := Input.get_connected_joypads(); v.add_child(Stil.label("Gamepad", "hinweis")); v.add_child(Stil.label(Input.get_joy_name(pads[0]) if not pads.is_empty() else "Keins angeschlossen", "fett", null, true))
func _kappe(t: String, u: String) -> Control: var c := Control.new(); c.custom_minimum_size = Vector2(200, 27); c.draw.connect(func() -> void: var b := Z.tastenkappe(c, t, Vector2.ZERO, 27); Z.schreibe(c, u, Vector2(b + 10, 19), Stil.inter(), 16, Stil.TEXT2)); return c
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
