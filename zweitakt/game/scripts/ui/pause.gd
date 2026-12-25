extends "res://scripts/ui/schirm.gd"
## Pause: links die Auswahl, rechts Stand der Dinge (Fahrer, Tagesaufgaben, naechste Meilensteine).
const Api := preload("res://scripts/jobs/handy_api.gd")
var _liste: VBoxContainer; var _erkl: Label
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Öffnen"], ["ui_cancel", "Weiterfahren"]]
func bauen() -> void:
	kopf("Pause", _wo(), true); var r := B.reihe(56); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r); var l := B.spalte(0); l.custom_minimum_size.x = 520; r.add_child(l); _liste = B.spalte(1); l.add_child(B.luft(12)); l.add_child(_liste)
	_punkt("Weiterfahren", "Zurück auf die Straße.", func() -> void: ui.zurueck(), "los"); _punkt("Karte", "Orte finden, Ziel setzen, Schnellreise.", func() -> void: ui.open_map(), "karte")
	if ui.gibt("handy"): _punkt("Handy", "Aufträge, Markt, Konto und deine Mopeds.", func() -> void: ui.open_phone(), "handy")
	var j := get_tree().get_first_node_in_group("jobs"); var lf := Api.laeuft(); if not lf.is_empty(): _punkt("Auftrag abbrechen", "Beendet „%s“. Es kostet nichts, nur den Lohn gibt es nicht." % lf.titel, func() -> void: Api.tu("abbrechen"); ui.zurueck(), "zu")
	var mi := get_tree().get_first_node_in_group("missions")
	_punkt("Zurücksetzen", "Stellt dich auf die nächste Straße.", _reset, "neu"); _punkt("Fotomodus", "Freie Kamera, Blende, Zoom.", _foto, "kamera"); _punkt("Einstellungen", "Grafik, Ton, Steuerung, Spielregeln und Anzeige.", func() -> void: ui.open_settings(), "zahnrad"); _punkt("Hauptmenü", "Speichert und geht zurück ins Hauptmenü.", _raus, "tuer")
	l.add_child(B.luft(16)); _erkl = Stil.label("", "text", Stil.TEXT2, true); _erkl.custom_minimum_size = Vector2(480, 56); l.add_child(_erkl); r.add_child(B.fuell())
	var rs := B.rolle(); rs.custom_minimum_size.x = 640; rs.size_flags_horizontal = SIZE_SHRINK_END; r.add_child(rs); var v := B.spalte(14); v.size_flags_horizontal = SIZE_EXPAND_FILL; rs.add_child(v); v.add_child(_ton()); v.add_child(_fahrer(j)); var t := _tages(); if t: v.add_child(t)
	var m := _ziele(); if m: v.add_child(m)
	var c := _chaos(mi); if c: v.add_child(c)
func auf(_d: Dictionary) -> void: Stil.staffel(_liste, Vector2(-26, 0), .025)
func fokus_start() -> Control: return _liste.get_child(0)
func _punkt(t: String, h: String, tu: Callable, sym: String) -> void: var m := B.MenueZeile.new(t, h, 36, sym); m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); m.focus_entered.connect(func() -> void: _erkl.text = h); _liste.add_child(m)
func _wo() -> String:
	if not is_instance_valid(Game.player): return "Heimsheim"
	var s := Geo.street_name(Vector2(Game.ich().global_position.x, Game.ich().global_position.z)); return ("%s, Heimsheim" % s if s != "" else "Irgendwo bei Heimsheim") + " · " + Stil.uhr(float(Game.state.get("hour", 12.0))) + " Uhr"
func _block(t: String) -> Array: var k := B.Glas.new(22); k.size_flags_horizontal = SIZE_EXPAND_FILL; var v := B.spalte(8); k.add_child(v); v.add_child(Stil.label(t, "klein", Stil.AKZENT)); return [k, v]
func _wertzeile(v: Node, a: String, b: String) -> void: var r := B.reihe(); r.add_child(Stil.label(a, "text", Stil.TEXT2)); r.add_child(B.fuell()); r.add_child(Stil.label(b, "zahl2")); v.add_child(r)
## Lautstaerke gleich hier, ohne Umweg ueber die Einstellungen
func _ton() -> Control:
	var q := _block("TON"); var v: Node = q[1]; v.add_theme_constant_override("separation", 4); v.add_child(B.TonZeile.new("vol_music", "Musik", "", true)); v.add_child(B.TonZeile.new("vol_master", "Gesamt", "", true)); v.add_child(B.RadioZeile.new(true))
	v.add_child(B.luft(2)); v.add_child(B.Taste.new("musik", "Musik aus und an, auch beim Fahren", 24)); return q[0]
func _fahrer(j: Node) -> Control:
	var q := _block("DU"); var v: Node = q[1]; var s: Dictionary = Game.state.get("stats", {}); if j and j.has_method("stufe_name"): _wertzeile(v, "Ruf", "%s (Stufe %d)" % [j.stufe_name(), j.level])
	_wertzeile(v, "Moped", str(Game.catalog.get("bikes", {}).get(Game.state.get("current", ""), {}).get("name", "–"))); _wertzeile(v, "Gefahren", Stil.komma(float(Game.state.get("km", 0.0))) + " km"); _wertzeile(v, "Auf dem Hinterrad", Stil.strecke(float(s.get("wheelie_m", 0.0)))); _wertzeile(v, "Schnellste Fahrt", "%d km/h" % roundi(float(s.get("top", 0.0)))); _wertzeile(v, "Beste Kombo", Stil.tausender(int(s.get("kombo", 0)))); return q[0]
func _fortschritt(v: Node, t: String, stand: float, ziel: float, lohn: int, fertig: bool, einheit := "") -> void:
	var r := B.reihe(10); r.add_child(Sym.rect("haken" if fertig else "ziel", 20, Stil.gut() if fertig else Stil.TEXT3)); var l := Stil.label(t, "text", Stil.TEXT if not fertig else Stil.TEXT2); l.size_flags_horizontal = SIZE_EXPAND_FILL; l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; r.add_child(l); if not fertig: r.add_child(Stil.label("%s / %s %s" % [Stil.tausender(int(stand)), Stil.tausender(int(ziel)), einheit], "hinweis"))
	r.add_child(Stil.label(Stil.plus(lohn), "zahl2", Stil.AKZENT if not fertig else Stil.TEXT3)); v.add_child(r); if not fertig: var b := B.Balken.new(5); v.add_child(b); b.setze(stand / maxf(ziel, .01), stand / maxf(ziel, .01), true)
func _tages() -> Control:
	var t := get_tree().get_first_node_in_group("tagesauftrag"); if t == null or t.liste().is_empty(): return null
	var q := _block("HEUTE" + ("  ·  SERIE %d" % t.serie if t.serie > 0 else "")); for a: Dictionary in t.liste(): _fortschritt(q[1], a.text, a.stand, a.ziel, a.lohn, a.fertig, a.einheit)
	return q[0]
func _ziele() -> Control:
	var e := get_tree().get_first_node_in_group("economy"); if e == null: return null
	var l: Array = e.meilensteine().filter(func(m: Dictionary) -> bool: return not m.fertig); if l.is_empty(): return null
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.stand / a.ziel > b.stand / b.ziel); var q := _block("NÄCHSTE MEILENSTEINE  ·  %d VON %d" % [e.meilensteine().size() - l.size(), e.meilensteine().size()]); for m: Dictionary in l.slice(0, 3): _fortschritt(q[1], m.text, m.stand, m.ziel, m.lohn, false)
	return q[0]
## Chaos-Schalter: nur bei alten Spielstaenden, die sie schon freigeschaltet hatten (missions/chaos.gd)
func _chaos(mi: Node) -> Control:
	if mi == null: return null
	var frei: Array = mi.chaos_liste().filter(func(q: Dictionary) -> bool: return q.frei); if frei.is_empty(): return null
	var q := _block("CHAOS"); for c: Dictionary in frei: (q[1] as Node).add_child(B.schalter(c.name, c.text, c.an, func(an: bool) -> void: mi.chaos(c.id, an)))
	return q[0]
func _reset() -> void:
	ui.zurueck(); var f: Node3D = Game.fuss
	if f != null and is_instance_valid(f) and f.mit_freunden() and f.zustand != f.Z.FAHREN: f.auf_strasse(); return          # mit Freunden nie von selbst zurueck aufs Moped
	if is_instance_valid(Game.player) and Game.player.has_method("reset_upright"): Game.player.reset_upright()
func _foto() -> void:
	ui.zurueck(); await get_tree().process_frame; var c := get_tree().root.find_child("cam", true, false)
	if c and c.has_method("foto"): c.foto(true)
func _raus() -> void: ui.frage("Ins Hauptmenü?", "Dein Stand wird gespeichert. Ein laufender Auftrag bricht ab.", [["Hauptmenü", "haupt", func() -> void: ui.los(ui.quit_to_menu)], ["Weiterfahren", "normal", Callable()]])
