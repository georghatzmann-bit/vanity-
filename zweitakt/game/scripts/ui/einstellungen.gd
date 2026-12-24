extends "res://scripts/ui/schirm.gd"
## Einstellungen. Alles wirkt sofort und wird beim Verlassen gespeichert. ergaenzen()/anwenden() ruft ui.gd beim Start.
const Eingabe := preload("res://scripts/core/input_setup.gd")
## Werte, die Game.default_settings() noch nicht kennt
const STANDARD := {fps_grenze = 0, auto_shift = true, kupplung_echt = false, stuntkamera = false, ruhiger_horizont = false, fov_innen = 72.0, zeitraffer = 30.0, zeitlupe = true, wetter_auto = true, kamera_umkehren = false, polizei = "locker", verschleiss = "locker", pannen = true, radio = 0,
	hud = "voll", karte_dreht = true, untertitel = true, untertitel_g = "normal", ui_skala = 1.0, farben = "normal", kontrast = false, ruhig = false}
const REITER := ["Grafik", "Ton", "Steuerung", "Spiel", "Hilfen", "Kamera"]
## Ansichten wie in camera_rig.gd (F1 bis F7)
const ANSICHTEN := [["verfolger", "Verfolger", "Hinter dir. Beim Wheelie geht sie runter und wird weiter."], ["nah", "Nah dran", "Dicht hinter dir, wirkt schneller."], ["tief", "Tief am Hinterrad", "Knapp über dem Boden: Reifen, Qualm und Funken ganz groß."], ["seite", "Von der Seite", "Fährt neben dir her. So siehst du den Wheelie-Winkel am besten."], ["lenker", "Am Lenker", "Tacho und Vorderrad im Blick."], ["helm", "Helmkamera", "Durch deine eigenen Augen."], ["kino", "Kino", "Kameras am Straßenrand, wie im Film."]]
const GRUPPEN := [["Fahren", ["gas", "bremse", "links", "rechts", "vorderbremse", "handbremse", "kupplung", "hoch", "runter", "schaltmodus"]], ["Tricks", ["gewicht_hinten", "gewicht_vorn", "nitro", "trick1", "trick2", "trick3"]], ["Sonstiges", ["interagieren", "handy", "karte", "kamera", "licht", "hupe", "reset", "foto", "pause"]]]
var _reiter: Control; var _rolle: ScrollContainer; var _liste: VBoxContainer; var _rechts: VBoxContainer; var _warte := -1.0; var _wartet: Array = []; var _werte := {}; var _takt := 0.0

static func ergaenzen() -> void:
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game"); for k: String in STANDARD: if not g.settings.has(k): g.settings[k] = STANDARD[k]
static func anwenden(t: SceneTree, fenster := true) -> void:
	var s: Dictionary = t.root.get_node("Game").settings; Stil.ruhig = bool(s.get("ruhig", false)); Stil.kontrast = bool(s.get("kontrast", false)); Stil.farben = str(s.get("farben", "normal")); Engine.max_fps = int(s.get("fps_grenze", 0)); skala(t)
	if fenster and DisplayServer.get_name() != "headless":
		load("res://scripts/core/startklar.gd").fenster(bool(s.fullscreen))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if s.vsync else DisplayServer.VSYNC_DISABLED)
## Groesse der Oberflaeche: Wunsch des Spielers x kleine Hilfe fuer kleine Fenster, aber nie so gross, dass etwas nicht mehr passt
static func skala(t: SceneTree) -> void:
	var w := Vector2(t.root.size); if w.y < 10.0: return
	var s := minf(w.x / 1920.0, w.y / 1080.0); var v := w / s; var f := float(t.root.get_node("Game").settings.get("ui_skala", 1.0)) * clampf(1.0 + (900.0 - w.y) / 1500.0, 1.0, 1.12); f = clampf(f, .7, minf(v.x / 1420.0, v.y / 800.0)); if absf(t.root.content_scale_factor - f) > .001: t.root.content_scale_factor = f

func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["links_rechts", "Ändern"], ["blaettern", "Bereich"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	kopf("Einstellungen"); _reiter = B.Reiter.new(REITER, 26); inhalt.add_child(_reiter); inhalt.add_child(B.trenner()); _reiter.gewechselt.connect(_zeige); var r := B.reihe(40); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r)
	_rolle = B.rolle(); r.add_child(_rolle); var m := B.rand(0, 4, 14, 24); m.size_flags_horizontal = SIZE_EXPAND_FILL; _rolle.add_child(m); _liste = B.spalte(6); m.add_child(_liste); _rechts = B.spalte(12); _rechts.custom_minimum_size.x = 400; r.add_child(_rechts)
func auf(d: Dictionary) -> void: _reiter.setze(int(d.get("reiter", 0)), false); _zeige(_reiter.i)
func zu() -> void: _fertig()
func blaettern(d: int) -> void: if _wartet.is_empty(): _reiter.blaettern(d)
func fokus_start() -> Control: return erster(_liste)
func _setze(k: String, sofort := true) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; if sofort: anwenden(get_tree())
func _verzoegert(k: String) -> Callable: return func(v: Variant) -> void: Game.settings[k] = v; _warte = .35
func _fertig() -> void:
	if _warte > 0.0: Events.graphics_changed.emit(str(Game.settings.preset)); _warte = -1.0
	Game.save_settings()
func _titel(t: String) -> void: var l := Stil.label(t.to_upper(), "klein", Stil.AKZENT); l.custom_minimum_size.y = 40; l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; _liste.add_child(l)
func _an(k: String, titel: String, hilfe: String, sofort := false) -> Control: var z := B.schalter(titel, hilfe, bool(Game.settings.get(k, STANDARD.get(k, false))), _setze(k, sofort)); _liste.add_child(z); return z
func _regl(k: String, titel: String, hilfe: String, von: float, bis: float, st: float, form := Callable(), spaet := false) -> void: _liste.add_child(B.regler(titel, hilfe, float(Game.settings.get(k, STANDARD.get(k, von))), von, bis, st, _verzoegert(k) if spaet else _setze(k), form))
func _wahl(k: String, titel: String, hilfe: String, o: Array, tu := Callable()) -> void: _liste.add_child(B.auswahl(titel, hilfe, Game.settings.get(k, STANDARD.get(k)), o, tu if tu.is_valid() else _setze(k)))
func _zeige(i: int) -> void:
	_fertig(); B.leeren(_liste); B.leeren(_rechts); _werte.clear(); _rolle.scroll_vertical = 0; var S: Dictionary = Game.settings
	match i:
		0:
			_wahl("preset", "Grafik", "Stellt alles auf einmal ein. Ruckelt es, geh eine Stufe runter.", [["niedrig", "Niedrig"], ["mittel", "Mittel"], ["hoch", "Hoch"], ["ultra", "Ultra"]], func(v: Variant) -> void: Game.settings.preset = v; Game.settings.stufe_auto = false; _warte = .35)
			_liste.add_child(B.aktion("Passende Stufe suchen", "Schaut nach deiner Karte und misst beim Fahren nach. Ruckelt es, geht es von selbst runter.", func() -> void: get_tree().call_group("startklar", "neu_suchen"); _zeige(0)))
			_regl("render_scale", "Bildschärfe", "Weniger = schneller, mehr = schärfer. 100 % passt genau zum Bildschirm.", .5, 1.25, .05, Callable(), true); _an("fullscreen", "Vollbild", "Aus zeigt das Spiel in einem Fenster.", true); _an("vsync", "Bild ruhig halten (VSync)", "Verhindert zerrissene Bilder, kostet etwas Reaktion.", true)
			_wahl("fps_grenze", "Bilder pro Sekunde begrenzen", "Hält den Lüfter leise.", [[0, "Keine Grenze"], [30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"], [240, "240"]]); _an("motion_blur", "Bewegungsunschärfe", "Verwischt den Rand bei hohem Tempo.")
			_werte_block("Dein Rechner", [["gpu", "Grafikkarte"], ["fenster", "Bildschirm"], ["render", "Berechnet mit"], ["fps", "Bilder pro Sekunde"]])
		1:
			_regl("vol_master", "Gesamt", "Alles zusammen.", 0, 1, .05); _regl("vol_engine", "Motor", "Dein Zweitakter, Auspuff und Nitro.", 0, 1, .05); _regl("vol_fx", "Geräusche", "Reifen, Stürze, Verkehr, Wetter.", 0, 1, .05); _regl("vol_music", "Musik", "Radio und Menümusik.", 0, 1, .05); _regl("vol_ui", "Menüklänge", "Klicks und Hinweise.", 0, 1, .05)
			var m := get_tree().get_first_node_in_group("music")
			if m: var o := range(m.STATIONS.size()).map(func(k: int) -> Array: return [k, m.STATIONS[k][0]]); _wahl("radio", "Radiosender", "Welcher Sender beim Fahren läuft.", o, func(v: Variant) -> void: S.radio = int(v); m.station = int(v); if m.has_method("_update_track"): m._update_track(true))
			_an("untertitel", "Untertitel", "Zeigt als Text, was Leute zu dir sagen."); _werte_block("Gerade läuft", [["sender", "Sender"], ["titel", "Titel"]])
		2: _steuerung()
		3:
			_titel("Fahren"); _regl("assist", "Fahrhilfe", "Hilft beim Balancieren und Landen. 0 % = nur du und die Physik.", 0, 1, .05); _wahl("auto_shift", "Schalten", "Automatik schaltet für dich. Von Hand ist schneller, wenn du es kannst.", [[true, "Automatik"], [false, "Von Hand"]]); _an("kupplung_echt", "Kupplung wie in echt", "Nur beim Schalten von Hand. Ohne Kupplung kratzt es oder der Motor geht aus."); _an("zeitlupe", "Zeitlupe bei großen Tricks", "Bremst die Zeit kurz, wenn etwas Krasses passiert.");
			_titel("Regeln"); _wahl("polizei", "Polizei", "Wie hartnäckig die Streife ist. Wer legal fährt, wird nie verfolgt.", [["aus", "Aus"], ["locker", "Locker"], ["normal", "Normal"], ["hart", "Hart"]]); _wahl("verschleiss", "Verschleiß", "Ob Teile mit der Zeit kaputtgehen.", [["aus", "Aus"], ["locker", "Locker"], ["realistisch", "Wie in echt"]]); _an("pannen", "Motor kann klemmen", "Bei Überhitzung geht der Motor kurz aus.")
			_titel("Welt"); _regl("traffic", "Verkehr", "Wie viele Autos unterwegs sind.", 0, 1, .1); _wahl("zeitraffer", "Tageslänge", "Wie lange ein ganzer Spieltag dauert.", [[15.0, "96 Minuten"], [30.0, "48 Minuten"], [60.0, "24 Minuten"], [0.0, "Zeit steht still"]], func(v: Variant) -> void: S.zeitraffer = v; _himmel("zeitraffer", v)); _an("wetter_auto", "Wetter wechselt", "Aus = es bleibt, wie es ist."); _wahl("metric", "Einheiten", "Anzeige im Tacho.", [[true, "km/h"], [false, "mph"]], func(v: Variant) -> void: S.metric = v; ui.hud.tacho._cfg = -1)
			_werte_block("So spielst du", [["schwer", "Schwierigkeit"], ["polizei_t", "Streife"], ["panne_t", "Moped"]])
		4:
			_titel("Lesen"); _wahl("ui_skala", "Größe der Anzeige", "Macht Schrift und Knöpfe überall größer oder kleiner.", [[.85, "Klein"], [1.0, "Normal"], [1.15, "Groß"], [1.3, "Sehr groß"]]); _an("untertitel", "Untertitel", "Zeigt als Text, was Leute zu dir sagen."); _wahl("untertitel_g", "Untertitel-Größe", "", [["klein", "Klein"], ["normal", "Normal"], ["gross", "Groß"]]); _an("kontrast", "Mehr Kontrast", "Dunklere Flächen hinter der Schrift.", true)
			_titel("Sehen"); _wahl("farben", "Farben für Gut und Schlecht", "Andere Farbpaare, falls du Rot und Grün oder Blau und Gelb schlecht unterscheidest.", [["normal", "Grün und Rot"], ["rot_gruen", "Blau und Orange"], ["blau_gelb", "Türkis und Pink"]], func(v: Variant) -> void: S.farben = v; anwenden(get_tree()); _vorschau()); _an("ruhig", "Weniger Bewegung", "Keine Blitze, kein Blinken, ruhige Übergänge.", true)
			_titel("Fahranzeige"); _wahl("hud", "Anzeige beim Fahren", "Wie viel beim Fahren zu sehen ist.", [["voll", "Alles"], ["wenig", "Nur Tacho"], ["aus", "Nichts"]]); _wahl("karte_dreht", "Minikarte", "Mitdrehen oder Norden immer oben.", [[true, "Dreht mit"], [false, "Norden oben"]])
			_titel("Etwas klappt nicht?"); _liste.add_child(B.aktion("Protokoll zeigen", "Öffnet den Ordner mit den Protokolldateien. Schick uns die neueste, dann finden wir den Fehler.", func() -> void: load("res://scripts/core/startklar.gd").ordner())); _liste.add_child(B.aktion("Rechnerdaten kopieren", "Grafikkarte, Treiber und Einstellungen in die Zwischenablage. Keine Namen, keine Passwörter.", func() -> void: DisplayServer.clipboard_set("\n".join(load("res://scripts/core/startklar.gd").rechner())); Events.toast.emit("Kopiert", "Mit Strg und V fügst du die Angaben ein.", "ok")))
			_vorschau()
		5: _kamera()
	_fokus_neu.call_deferred()
func _kamera() -> void:
	var grad := func(v: float) -> String: return "%d°" % roundi(v)
	_titel("Bild"); _regl("fov", "Sichtfeld von außen", "Größer = du siehst mehr vom Rand und es wirkt schneller.", 55, 100, 1, grad); _regl("fov_innen", "Sichtfeld am Lenker und im Helm", "Eigener Wert, damit Tacho und Straße zusammen ins Bild passen.", 55, 100, 1, grad); _regl("shake", "Kamerawackeln", "Wie stark Motor, Bodenwellen und Stürze das Bild schütteln.", 0, 1, .05)
	_an("ruhiger_horizont", "Ruhiger Horizont", "Lenker und Helm bleiben in Kurven gerade. Hilft, wenn dir schlecht wird."); _an("stuntkamera", "Stuntkamera", "Wechselt bei langen Wheelies von selbst zur Seite und wieder zurück."); _an("kamera_umkehren", "Kamera hoch und runter tauschen", "Maus nach oben schaut nach unten.")
	_titel("Welche Ansichten durchgeschaltet werden"); var l: Array = Game.settings.get("kamera_ansichten", []); var alle := l.is_empty()
	for i in ANSICHTEN.size(): var a: Array = ANSICHTEN[i]; var z := B.schalter(a[1], a[2], alle or a[0] in l, _ansicht.bind(a[0])); z.set_meta("ansicht", a[0]); _liste.add_child(z)
	var h := B.Glas.new(24); _rechts.add_child(h); var v := B.spalte(12); h.add_child(v); v.add_child(Stil.label("So wechselst du", "kopf2")); v.add_child(B.Taste.new("kamera", "Nächste Ansicht", 27)); v.add_child(Stil.label("Länger halten = Blick zurück. Mit der Maus oder dem rechten Stick schaust du dich um.", "text", Stil.TEXT2, true)); v.add_child(B.trenner()); v.add_child(Stil.label("Direkt auswählen", "hinweis")); for i in ANSICHTEN.size(): v.add_child(_kappe("F%d" % (i + 1), ANSICHTEN[i][1]))
## Ansicht in die Runde nehmen oder herausnehmen. Eine bleibt immer an, sonst haette die Kamerataste nichts zu tun
func _ansicht(an: bool, m: String) -> void:
	var l := []; for z: Node in _liste.get_children(): if z.has_meta("ansicht") and (an if z.get_meta("ansicht") == m else bool(z.wert)): l.append(z.get_meta("ansicht"))
	if l.is_empty(): l = ["verfolger"]; Events.toast.emit("Eine bleibt an", "Ohne Ansicht hätte die Kamerataste nichts zu tun.", "info"); for z: Node in _liste.get_children(): if z.has_meta("ansicht") and z.get_meta("ansicht") == "verfolger": z.wert = true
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
			"titel": t = str(m.title()) if m and m.title() != "" else "Stille"
			"polizei_t": t = {aus = "Keine Streife", locker = "Gibt schnell auf", normal = "Bleibt länger dran", hart = "Bis zu fünf Sterne"}.get(S.polizei, "–")
			"panne_t": t = {aus = "Unkaputtbar", locker = "Selten mal eine Kleinigkeit", realistisch = "Braucht Pflege"}.get(S.verschleiss, "–")
			"schwer": var p: float = {aus = 0.0, locker = .6, normal = 1.4, hart = 2.6}.get(S.polizei, .6) + {aus = 0.0, locker = .5, realistisch = 1.8}.get(S.verschleiss, .5) + (1.0 - float(S.assist)) * 2.4 + (.5 if not S.auto_shift else 0.0); t = "Entspannt" if p < 1.4 else ("Ausgewogen" if p < 3.0 else ("Fordernd" if p < 5.0 else "Knüppelhart"))
		(_werte[k] as Label).text = t
func _process(dt: float) -> void:
	_takt -= dt; if _takt < 0.0: _takt = .4; _werte_neu()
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
		return {"Shift": "Umschalt", "Ctrl": "Strg", "Space": "Leertaste", "Escape": "Esc", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→"}.get(v, OS.get_keycode_string(_lage(OS.find_keycode_from_string(v))))
	static func _lage(k: Key) -> Key: var d := DisplayServer.keyboard_get_keycode_from_physical(k) if DisplayServer.get_name() != "headless" else k; return d if d != KEY_NONE else k
	func _draw() -> void:
		var e := weich(); draw_style_box(Stil.box(Stil.AKZENT if wartet else Color(0, 0, 0, .28).lerp(Color(1, 1, 1, .14), e), 7, Color(1, 1, 1, .09)), Rect2(Vector2.ZERO, size)); if e > .01 and not wartet: draw_style_box(Stil.rahmen(Color(Stil.AKZENT, e), 7, 2), Rect2(Vector2.ZERO, size))
		Z.schreibe(self, "Drück …" if wartet else text_(), Vector2(size.x * .5, size.y * .5 + 7), Stil.kopf(), 20, Stil.AUF_AKZENT if wartet else (Stil.TEXT if text_() != "–" else Stil.TEXT3), 1, size.x - 12)
func _steuerung() -> void:
	var k := B.reihe(8); k.add_child(B.fuell()); for t: String in ["Taste", "Zweite Taste", "Gamepad"]: var l := Stil.label(t, "klein"); l.custom_minimum_size.x = 150; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; k.add_child(l)
	_liste.add_child(k)
	for g: Array in GRUPPEN:
		_titel(g[0]); for a: String in g[1]:
			var f := B.Flaeche.new(0, Color(1, 1, 1, .035)); f.linie = Color(0, 0, 0, 0); f.innen_rand(18, 6); var r := B.reihe(8); f.add_child(r); var l := Stil.label(str(Eingabe.NAMES.get(a, a)), "text"); l.size_flags_horizontal = SIZE_EXPAND_FILL; l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; r.add_child(l); r.set_meta("aktion", a)
			for s in 3: var b := Belegung.new(a, s); b.accessibility_name = "%s, %s" % [Eingabe.NAMES.get(a, a), ["Taste", "zweite Taste", "Gamepad"][s]]; b.pressed.connect(_warten.bind(b)); r.add_child(b)
			_liste.add_child(f)
	_titel("Alles auf Anfang"); _liste.add_child(B.aktion("Standard wiederherstellen", "Setzt alle Tasten zurück.", func() -> void: ui.frage("Tasten zurücksetzen?", "Deine eigene Belegung geht verloren.", [["Zurücksetzen", "gefahr", func() -> void: Eingabe.reset_keys(); _zeige(2)], ["Behalten", "normal", Callable()]]), "neu"))
	var h := B.Glas.new(24); _rechts.add_child(h); var v := B.spalte(12); h.add_child(v); v.add_child(Stil.label("So geht's", "kopf2")); v.add_child(Stil.label("Feld auswählen, dann die neue Taste drücken. War sie schon vergeben, tauschen die beiden.", "text", Stil.TEXT2, true)); v.add_child(B.Taste.new("ui_cancel", "Abbrechen", 27)); v.add_child(_kappe("Entf", "Feld leeren")); v.add_child(B.trenner()); v.add_child(Stil.label("Fest belegt", "hinweis")); v.add_child(_kappe("F1", "bis F7: Ansicht direkt wählen")); v.add_child(Stil.label("Am Gamepad: Gang hoch und Gang runter zusammen drücken schaltet die Automatik an oder aus.", "text", Stil.TEXT2, true)); v.add_child(B.trenner()); var pads := Input.get_connected_joypads(); v.add_child(Stil.label("Gamepad", "hinweis")); v.add_child(Stil.label(Input.get_joy_name(pads[0]) if not pads.is_empty() else "Keins angeschlossen", "fett", null, true))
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
			if neu in Game.settings.keys.get(a, Eingabe.DEFAULT[a]): Game.settings.keys[a] = q[0] + q[1]; Events.toast.emit("Getauscht", "„%s“ hatte diese Taste schon." % Eingabe.NAMES.get(a, a), "info")
		if i < l.size(): l[i] = neu
		else: l.append(neu)
	Game.settings.keys[b.aktion] = t[0] + t[1]; Game.save_settings(); Eingabe.setup(); _ende_warten(); for n in _liste.find_children("*", "Button", true, false): (n as Control).queue_redraw()
	get_tree().call_group("zt_tasten", "neu")
