extends SceneTree
## MUSTERBOGEN der Oberflaeche: alle Bausteine auf einem Bild. Aufruf: tools/run.sh 1920x1080 --script res://dev/ui_muster.gd -- --out=/pfad/muster.png [--grund=/pfad/bild.png]
const Stil := preload("res://scripts/ui/stil.gd"); const Z := preload("res://scripts/ui/zeichnen.gd")
var a := {}; var B: GDScript
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	B = load("res://scripts/ui/bausteine.gd")
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := Control.new(); w.set_anchors_preset(Control.PRESET_FULL_RECT); w.theme = Stil.thema(); root.add_child(w); var r := TextureRect.new(); r.set_anchors_preset(Control.PRESET_FULL_RECT); r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.texture = ImageTexture.create_from_image(Image.load_from_file(a.get("grund", "res://dev/ui/hintergrund.png"))); w.add_child(r); var sp = B.Spalte.new(620); w.add_child(sp)
	var m = B.spalte(0); m.position = Vector2(64, 60); m.size = Vector2(480, 0); w.add_child(m); m.add_child(Stil.label("Werkstatt", "titel")); m.add_child(B.luft(16)); var z0: Control
	for q in ["Weiter", "Karte", "Handy", "Online", "Einstellungen", "Hauptmenü"]: var z = B.MenueZeile.new(q); m.add_child(z); z0 = z if q == "Handy" else z0
	m.add_child(B.luft(26)); m.add_child(B.Schild.new("Heimsheim", 48)); m.add_child(B.luft(16)); m.add_child(B.Schild.new("−20 €", 44, Stil.ROT)); m.add_child(B.luft(26)); var r2 = B.reihe(10); m.add_child(r2); r2.add_child(B.Knopf.new("Ja", "haupt")); r2.add_child(B.Knopf.new("Nein")); r2.add_child(B.Knopf.new("Löschen", "gefahr")); m.add_child(B.luft(16)); var r3 = B.reihe(26); m.add_child(r3); r3.add_child(B.Taste.new("ui_accept", "Auswählen", 30)); r3.add_child(B.Taste.new("ui_cancel", "Zurück", 30))
	var t = B.Glas.new(28); t.position = Vector2(700, 60); t.size = Vector2(560, 0); w.add_child(t); var l = B.spalte(0); t.add_child(l); l.add_child(Stil.label("Auspuff", "titel2")); l.add_child(B.luft(10)); var li: Control
	for q: Array in [["Serie", "45 €", "", ""], ["Sportauspuff", "190 €", "Drin", ""], ["Rennauspuff", "320 €", "", ""], ["Rennauspuff Carbon", "1.480 €", "", ""], ["Reso 70", "620 €", "", "passt nicht"]]: var z = B.Listenzeile.new(q[0], q[1]); z.marke = q[2]; l.add_child(z); li = z if q[0] == "Rennauspuff" else li; if q[3] != "": z.sperre(q[3])
	l.add_child(B.luft(18)); l.add_child(Stil.label("Laut. Zieht oben viel besser, unten etwas schlechter.", "satz_leise", null, true)); l.add_child(B.luft(14))
	for q: Array in [["Spitze", .5, .62, "63", "76 km/h"], ["Beschleunigung", .4, .46, "0 auf 50: 9,2 s", "8,1 s"], ["Bremsen", .55, .55, "24 m", ""], ["Haltbarkeit", .7, .55, "100 %", "82 %"]]: var v = B.Vergleich.new(q[0]); l.add_child(v); v.setze(q[1], q[2], q[3], q[4], true); l.add_child(B.luft(8))
	var e = B.Glas.new(24); e.position = Vector2(1300, 60); e.size = Vector2(580, 0); w.add_child(e); var le = B.spalte(0); e.add_child(le); var ra = B.Reiter.new(["Fahren", "Bild", "Ton"], 26); le.add_child(ra); le.add_child(B.luft(16)); le.add_child(B.schalter("Karte dreht mit", "Oben ist immer, wohin du fährst.", true)); le.add_child(B.schalter("Vibration", "Das Gamepad rüttelt bei Schlaglöchern.", false)); le.add_child(B.regler("Musik", "", .6, 0, 1, .05)); le.add_child(B.auswahl("Lenkung", "Ruhig und sicher.", 1, [[0, "Ruhig"], [1, "Normal"], [2, "Direkt"]])); le.add_child(B.aktion("Tasten", "Alle Tasten ändern."))
	var g = B.auswahl("Wetter", "", 1, [[0, "Regen"], [1, "Sonne"]]); g.gesperrt = "Online bestimmt das der Gastgeber."; le.add_child(g); var ka = B.Karten.new([[0, "Leicht", "Viel Hilfe."], [1, "Echt", "Keine Hilfe."]], 0); le.add_child(B.luft(16)); le.add_child(ka)
	var tu = B.Tun.new("Kaufen", "interagieren"); w.add_child(tu); tu.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT); tu.position -= Vector2(50, 40)
	(li if a.get("wahl", "0") == "0" else z0).grab_focus(); z0.h = 1.0; await create_timer(.6).timeout; await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(a.get("out", "/tmp/muster.png")); quit()
