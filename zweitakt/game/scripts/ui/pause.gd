extends "res://scripts/ui/schirm.gd"
## PAUSE: links die Punkte, rechts die lebende Karte (klick = Ziel, X = hinreisen). "Fortschritt" zeigt rechts statt der Karte deinen Stand: du, heute, Meilensteine.
const Api := preload("res://scripts/jobs/handy_api.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Karte := preload("res://scripts/ui/karte.gd")
const Heim := preload("res://scripts/shop/heimreise.gd")
var _karte: Control; var _stand: Control; var _pf: B.MenueZeile
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return []
func bauen() -> void:
	_karte = Karte.new(); _karte.ui = ui; _karte.nur_bild = true; add_child(_karte); _karte.bauen()
	_stand = ColorRect.new(); _stand.color = Stil.FLAECHE; _stand.set_anchors_preset(PRESET_FULL_RECT); _stand.visible = false; add_child(_stand)
	spaltenbild("", 640.0); _karte.spalte_frei = 640.0
	_punkt("Weiter", func() -> void: ui.zurueck()); _punkt("Karte", func() -> void: ui.open_map())
	if ui.gibt("handy"): _punkt("Handy", func() -> void: ui.open_phone())
	if ui.gibt("garage"): _punkt("Werkstatt", _werkstatt)
	if ui.gibt("lobby"): _punkt("Online", func() -> void: ui.open_lobby())
	_pf = _punkt("Fortschritt", func() -> void: var z := erster(sp_rechts); if z: z.grab_focus())
	var lf := Api.laeuft(); if not lf.is_empty(): _punkt("Auftrag abbrechen", func() -> void: ui.frage("Auftrag abbrechen?", "Es kostet nichts, aber du bekommst auch keinen Lohn.", [["Abbrechen", "gefahr", func() -> void: Api.tu("abbrechen"); ui.zurueck()], ["Weiterfahren", "normal", Callable()]]))
	var ad := get_tree().get_first_node_in_group("admin"); if ad and ad.darf(): _punkt("Admin", func() -> void: ui.zurueck(); ui.oeffne("admin_panel"))          # erst die Pause zu: das Spiel laeuft unter dem Panel weiter
	_punkt("Zurücksetzen", _reset); _punkt("Fotomodus", _foto); _punkt("Einstellungen", func() -> void: ui.open_settings()); _punkt("Hauptmenü", _raus)
	sp_unten.add_child(Stil.label(Stil.geld(int(Game.state.get("money", 0))), "titel2")); sp_unten.add_child(Stil.label(_wo(), "satz_leise")); sp_unten.add_child(B.luft(8)); sp_unten.add_child(B.Taste.new("musik", "Musik an oder aus", 30))
	sp_rechts.visible = false; _stand_bauen()
func _punkt(t: String, tu: Callable) -> B.MenueZeile: var m := punkt(t, tu); m.focus_entered.connect(_zeig.bind(t == "Fortschritt")); return m
func _zeig(stand: bool) -> void:
	if _stand.visible == stand: return
	_stand.visible = stand; sp_rechts.visible = stand; _pf.hier = stand; _karte.visible = not stand; _karte.process_mode = PROCESS_MODE_DISABLED if stand else PROCESS_MODE_INHERIT; if stand: Stil.herein(sp_rechts, Vector2(30, 0))
func _passe() -> void:
	super(); if spalte == null: return
	var g := 42 if size.y > 900.0 else 36; for m: B.MenueZeile in sp_zeilen.get_children(): if m.gross != g: m.groesse(g)
func auf(_d: Dictionary) -> void: _karte.auf({}); _karte._zz = 1.0; _karte._zoom = 1.0; Stil.staffel(sp_zeilen, Vector2(-40, 0), .02)
func wieder() -> void: _karte._punkte = _karte.Orte.auftraege(); _karte._tafel()
func fokus_start() -> Control: return sp_zeilen.get_child(0)
func taste(e: InputEvent) -> bool: return _karte.visible and _karte.taste(e)
func _wo() -> String:
	if not is_instance_valid(Game.player): return "Heimsheim"
	var s := Geo.street_name(Vector2(Game.ich().global_position.x, Game.ich().global_position.z)); return "%s, %s Uhr" % [s if s != "" else "Bei Heimsheim", Stil.uhr(float(Game.state.get("hour", 12.0)))]

# ------------------------------------------------------------------ Fortschritt
func _stand_bauen() -> void:
	var rs := B.rolle(); sp_rechts.add_child(rs); var r := B.reihe(72); r.size_flags_horizontal = SIZE_EXPAND_FILL; rs.add_child(r); var a := B.spalte(8); var b := B.spalte(8); for v: VBoxContainer in [a, b]: v.size_flags_horizontal = SIZE_EXPAND_FILL; v.size_flags_stretch_ratio = 1.0; r.add_child(v)
	_du(a); _tages(b); _ziele(b); _chaos(a)
func _titel(v: Node, t: String) -> void:
	if v.get_child_count() > 0: v.add_child(B.luft(26))
	v.add_child(Stil.label(t, "titel2")); v.add_child(B.luft(6))
func _wert(v: Node, a: String, b: String) -> void: var r := B.reihe(16); r.add_child(Stil.label(a, "satz")); r.add_child(B.fuell()); var l := Stil.label(b, "satz"); l.add_theme_font_override("font", Stil.schmal()); r.add_child(l); v.add_child(r)
func _du(v: Node) -> void:
	_titel(v, "Du"); var s: Dictionary = Game.state.get("stats", {}); var j := get_tree().get_first_node_in_group("jobs"); if j and j.has_method("stufe_name"): _wert(v, "Ruf", "%s, Stufe %d" % [j.stufe_name(), j.level])
	_wert(v, Fahrzeug.wort(), str(Game.catalog.get("bikes", {}).get(Game.state.get("current", ""), {}).get("name", "–"))); _wert(v, "Gefahren", Stil.komma(float(Game.state.get("km", 0.0))) + " km"); _wert(v, "Auf dem Hinterrad", Stil.strecke(float(s.get("wheelie_m", 0.0))))
	_wert(v, "Schnellste Fahrt", "%d km/h" % roundi(float(s.get("top", 0.0)))); _wert(v, "Beste Kombo", Stil.tausender(int(s.get("kombo", 0))))
func _fortschritt(v: Node, t: String, stand: float, ziel: float, lohn: int, fertig: bool, einheit := "") -> void:
	var r := B.reihe(14); var l := Stil.label(t, "satz", Stil.TEXT2 if fertig else Stil.TEXT, true); l.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(l); var w := Stil.label("Fertig" if fertig else Stil.plus(lohn), "satz", Stil.TEXT2 if fertig else Stil.TEXT); w.add_theme_font_override("font", Stil.schmal()); r.add_child(w); v.add_child(r); if fertig: return
	var u := B.reihe(18); var b := B.Balken.new(10); b.size_flags_horizontal = SIZE_EXPAND_FILL; b.size_flags_vertical = SIZE_SHRINK_CENTER; u.add_child(b); b.setze(stand / maxf(ziel, .01), stand / maxf(ziel, .01), true); u.add_child(Stil.label(("%s von %s %s" % [Stil.tausender(int(stand)), Stil.tausender(int(ziel)), einheit]).strip_edges(), "satz_leise")); v.add_child(u)
func _tages(v: Node) -> void:
	var t := get_tree().get_first_node_in_group("tagesauftrag"); if t == null or t.liste().is_empty(): return
	_titel(v, "Heute" + (", %d Tage in Folge" % t.serie if t.serie > 1 else "")); for a: Dictionary in t.liste(): _fortschritt(v, a.text, a.stand, a.ziel, a.lohn, a.fertig, a.einheit)
func _ziele(v: Node) -> void:
	var e := get_tree().get_first_node_in_group("economy"); if e == null: return
	var l: Array = e.meilensteine().filter(func(m: Dictionary) -> bool: return not m.fertig); if l.is_empty(): return
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.stand / a.ziel > b.stand / b.ziel); _titel(v, "Als Nächstes"); for m: Dictionary in l.slice(0, 3): _fortschritt(v, m.text, m.stand, m.ziel, m.lohn, false)
	v.add_child(Stil.label("%d von %d Meilensteinen geschafft" % [e.meilensteine().size() - l.size(), e.meilensteine().size()], "satz_leise"))
## Chaos-Schalter: nur bei alten Spielstaenden, die sie schon freigeschaltet hatten (missions/chaos.gd)
func _chaos(v: Node) -> void:
	var mi := get_tree().get_first_node_in_group("missions"); if mi == null: return
	var frei: Array = mi.chaos_liste().filter(func(q: Dictionary) -> bool: return q.frei); if frei.is_empty(): return
	_titel(v, "Chaos"); for c: Dictionary in frei: var z := B.schalter(c.name, c.text, c.an, func(an: bool) -> void: mi.chaos(c.id, an)); z.still = true; v.add_child(z)
func _werkstatt() -> void:
	var g := Heim.werkstatt(); if g != "": Events.toast.emit("Werkstatt", g, "warn"); return
	Heim.abstellen(); ui.open_garage()
func _reset() -> void:
	ui.zurueck(); var f: Node3D = Game.fuss
	if f != null and is_instance_valid(f) and f.mit_freunden() and f.zustand != f.Z.FAHREN: f.auf_strasse(); return          # mit Freunden nie von selbst zurueck aufs Moped
	if is_instance_valid(Game.player) and Game.player.has_method("reset_upright"): Game.player.reset_upright()
func _foto() -> void:
	ui.zurueck(); await get_tree().process_frame; var c := get_tree().root.find_child("cam", true, false)
	if c and c.has_method("foto"): c.foto(true)
func _raus() -> void: ui.frage("Ins Hauptmenü?", "Dein Stand wird gespeichert. Ein laufender Auftrag bricht ab.", [["Hauptmenü", "haupt", func() -> void: ui.los(ui.quit_to_menu)], ["Weiterfahren", "normal", Callable()]])
