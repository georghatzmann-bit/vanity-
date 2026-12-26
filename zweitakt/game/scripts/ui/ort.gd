extends "res://scripts/ui/schirm.gd"
## Kleiner Laden-Bildschirm fuer Edeka, McDonald's und Tankstelle: Snacks (Bonus auf Trickgeld), Klebeband (flickt Pannen), Nitro, dazu Auftraege in der Naehe. Alles steht in der Spalte links, daneben sieht man weiter den Ort.
const Orte := preload("res://scripts/ui/orte.gd")
const T2 := preload("res://scripts/ui/teil2.gd")
## [Name, Preis, Hilfe, Symbol, Art, Wert, Minuten]
const WARE := {
	edeka = [["Energydrink", 3, "Tricks bringen 5 Minuten lang 50 % mehr Geld.", "flasche", "bonus", 1.5, 5], ["Belegtes Brötchen", 4, "Tricks bringen 10 Minuten lang 30 % mehr Geld.", "brezel", "bonus", 1.3, 10], ["Klebeband und Kabelbinder", 6, "Flickt sofort alles, was gerade kaputt ist. Hält ein paar Kilometer.", "werkzeug", "flicken", 0, 0]],
	mcdonalds = [["Pommes", 3, "Tricks bringen 5 Minuten lang 30 % mehr Geld.", "burger", "bonus", 1.3, 5], ["Großes Menü", 11, "Tricks bringen 12 Minuten lang 60 % mehr Geld.", "burger", "bonus", 1.6, 12]],
	tankstelle = [["Nitro auffüllen", 15, "Macht die Flasche unter der Sitzbank wieder voll.", "extra", "nitro", 1.0, 0], ["Kaffee", 2, "Tricks bringen 6 Minuten lang 20 % mehr Geld.", "flasche", "bonus", 1.2, 6], ["Klebeband und Kabelbinder", 8, "Flickt sofort alles, was gerade kaputt ist. Hält ein paar Kilometer.", "werkzeug", "flicken", 0, 0]]}
const TITEL := {edeka = ["Edeka", "Mönsheimer Straße"], mcdonalds = ["McDonald's", "Drive-in, auch für Mopeds"], tankstelle = ["Tankstelle", "Benzin geht aufs Haus, der Rest nicht"]}
var _id := "edeka"; var _links: VBoxContainer; var _rechts: VBoxContainer
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Kaufen"], ["ui_cancel", "Rausgehen"]]
func auf(d: Dictionary) -> void:
	_id = str(d.get("id", "edeka")); if not WARE.has(_id): _id = "edeka"
	spaltenbild(TITEL[_id][0], 760.0); _geld = Stil.label("", "liste"); _geld.add_theme_font_size_override("font_size", 34); sp_zeilen.add_child(_geld); Events.money_changed.connect(_geld_neu); _geld_neu(int(Game.state.get("money", 0)), 0); sp_zeilen.add_child(B.luft(22))
	_links = B.spalte(6); _links.custom_minimum_size.x = 560; _links.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_zeilen.add_child(_links); _rechts = B.spalte(4); _rechts.custom_minimum_size.x = 560; _rechts.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_zeilen.add_child(_rechts); _neu()
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = "Du hast %s" % Stil.geld(w)
func fokus_start() -> Control: return erster(_sp_links)
func _neu() -> void:
	var fo := get_viewport().gui_get_focus_owner(); var n := fo.get_index() if fo and fo.get_parent() == _links else -1; B.leeren(_links); B.leeren(_rechts)
	for w: Array in WARE[_id]:
		var z := T2.Posten.new("", w[0], w[2], Stil.geld(w[1]), 74); z.x_links = RAND; z.spalte = spalte; z.pressed.connect(_kaufe.bind(w)); var g := _geht_nicht(w); if g != "": z.gesperrt = true; z.unter = g; z.accessibility_description = g
		_links.add_child(z)
	var e := get_tree().get_first_node_in_group("economy"); _rechts.add_child(B.luft(26))
	if e and e.bonus.rest > 0.0: _rechts.add_child(Stil.label("%s wirkt: %d %% mehr Geld für Tricks, noch %s" % [e.bonus.name, roundi((e.bonus.faktor - 1.0) * 100.0), Stil.dauer(e.bonus.rest)], "satz", null, true))
	var p := Vector2.INF; for o in Orte.liste(): if o.zone == _id: p = o.pos
	var l := Orte.auftraege().filter(func(o: Dictionary) -> bool: return o.has("job") and o.pos.distance_to(p) < 260.0)          # die Liste kennt auch Missionen und das eigene Moped
	if n >= 0: _links.get_child(mini(n, _links.get_child_count() - 1)).grab_focus.call_deferred()
	if l.is_empty(): return
	_rechts.add_child(B.luft(12)); _rechts.add_child(Stil.label("Aufträge in der Nähe", "satz_leise")); for o: Dictionary in l.slice(0, 4): var b := B.Listenzeile.new(o.name, Stil.geld(int(o.job.get("lohn", 0))), 30); b.x_links = RAND; b.spalte = spalte; b.pressed.connect(_auftrag.bind(o)); _rechts.add_child(b)
func _panne() -> Node: var p: Node3D = Game.player; var v: Variant = p.get("verschleiss") if is_instance_valid(p) else null; return v if is_instance_valid(v) else get_tree().get_first_node_in_group("verschleiss")
func _defekte() -> Array: var v := _panne(); return v.defekte().filter(func(d: Dictionary) -> bool: return d.stufe != "geflickt") if v else []
func _geht_nicht(w: Array) -> String:
	if int(Game.state.get("money", 0)) < int(w[1]): return "Dafür reicht dein Geld nicht."
	if w[4] in ["flicken", "nitro"] and Game.fuss and not Game.fuss.moped_da(): return "Dafür muss dein Moped hier stehen."
	if w[4] == "flicken" and _defekte().is_empty(): return "An deinem Moped ist gerade nichts kaputt."
	if w[4] == "nitro": var p: Node3D = Game.player; if not is_instance_valid(p) or ui.hud.tacho._extra == "": return "Du hast keine Nitroflasche eingebaut."
	if w[4] == "nitro" and float(Game.player.nitro_fill) > .97: return "Die Flasche ist noch voll."
	return ""
func _kaufe(w: Array) -> void:
	var e := get_tree().get_first_node_in_group("economy"); if e == null or _geht_nicht(w) != "" or not e.bezahle(w[1], w[0], "essen" if w[4] == "bonus" else "teile"): return
	match w[4]:
		"bonus": e.bonus_an(w[5], w[6] * 60.0, w[0]); Events.toast.emit("Guten Appetit", w[2], "ok")
		"flicken": var v := _panne(); for d: Dictionary in _defekte(): v.notreparatur(d.id)
		"nitro": Game.player.nitro_fill = 1.0; Events.toast.emit("Nitro ist voll", "Aber nicht hier auf dem Hof.", "ok")
	Stil.ton("kasse"); _neu()
func _auftrag(o: Dictionary) -> void: var j := get_tree().get_first_node_in_group("jobs"); if j and j.accept(str(o.job.id)): ui.schliesse_alle()
