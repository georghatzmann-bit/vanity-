extends "res://scripts/ui/schirm.gd"
## Kleiner Laden-Bildschirm fuer Edeka, McDonald's und Tankstelle: Snacks (Bonus auf Trickgeld), Klebeband (flickt Pannen), Nitro, dazu Auftraege in der Naehe.
const Orte := preload("res://scripts/ui/orte.gd")
## [Name, Preis, Hilfe, Symbol, Art, Wert, Minuten]
const WARE := {
	edeka = [["Energydrink", 3, "Tricks bringen 5 Minuten lang 50 % mehr Geld.", "flasche", "bonus", 1.5, 5], ["Belegtes Brötchen", 4, "Tricks bringen 10 Minuten lang 30 % mehr Geld.", "brezel", "bonus", 1.3, 10], ["Klebeband und Kabelbinder", 6, "Flickt sofort alles, was gerade kaputt ist. Hält ein paar Kilometer.", "werkzeug", "flicken", 0, 0]],
	mcdonalds = [["Pommes", 3, "Tricks bringen 5 Minuten lang 30 % mehr Geld.", "burger", "bonus", 1.3, 5], ["Großes Menü", 11, "Tricks bringen 12 Minuten lang 60 % mehr Geld.", "burger", "bonus", 1.6, 12]],
	tankstelle = [["Nitro auffüllen", 15, "Macht die Flasche unter der Sitzbank wieder voll.", "extra", "nitro", 1.0, 0], ["Kaffee", 2, "Tricks bringen 6 Minuten lang 20 % mehr Geld.", "flasche", "bonus", 1.2, 6], ["Klebeband und Kabelbinder", 8, "Flickt sofort alles, was gerade kaputt ist. Hält ein paar Kilometer.", "werkzeug", "flicken", 0, 0]]}
const TITEL := {edeka = ["Edeka", "Mönsheimer Straße"], mcdonalds = ["McDonald's", "Drive-in, auch für Mopeds"], tankstelle = ["Tankstelle", "Benzin geht aufs Haus, der Rest nicht"]}
var _id := "edeka"; var _links: VBoxContainer; var _rechts: VBoxContainer
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Kaufen"], ["ui_cancel", "Rausgehen"]]
func auf(d: Dictionary) -> void:
	_id = str(d.get("id", "edeka")); if not WARE.has(_id): _id = "edeka"
	kopf(TITEL[_id][0], TITEL[_id][1], true); var r := B.reihe(40); r.size_flags_vertical = SIZE_EXPAND_FILL; inhalt.add_child(r); var s := B.rolle(); r.add_child(s); _links = B.spalte(6); _links.size_flags_horizontal = SIZE_EXPAND_FILL; s.add_child(_links); _rechts = B.spalte(14); _rechts.custom_minimum_size.x = 480; r.add_child(_rechts); _neu()
func _neu() -> void:
	var fo := get_viewport().gui_get_focus_owner(); var n := fo.get_index() if fo and fo.get_parent() == _links else -1; B.leeren(_links); B.leeren(_rechts)
	for w: Array in WARE[_id]:
		var z := B.aktion(w[0], w[2], _kaufe.bind(w), w[3], Stil.geld(w[1])); var g := _geht_nicht(w); if g != "": z.gesperrt = g
		_links.add_child(z)
	var e := get_tree().get_first_node_in_group("economy"); var k := B.Glas.new(24); _rechts.add_child(k); var v := B.spalte(10); k.add_child(v); v.add_child(Stil.label("Wirkt gerade", "kopf2"))
	if e and e.bonus.rest > 0.0: v.add_child(Stil.label("%s: %d %% mehr Trickgeld, noch %s" % [e.bonus.name, roundi((e.bonus.faktor - 1.0) * 100.0), Stil.dauer(e.bonus.rest)], "text", Stil.gut(), true))
	else: v.add_child(Stil.label("Du hast gerade nichts gegessen.", "text", Stil.TEXT2, true))
	var p := Vector2.INF; for o in Orte.liste(): if o.zone == _id: p = o.pos
	var l := Orte.auftraege().filter(func(o: Dictionary) -> bool: return o.has("job") and o.pos.distance_to(p) < 260.0)          # die Liste kennt auch Missionen und das eigene Moped
	if n >= 0: _links.get_child(mini(n, _links.get_child_count() - 1)).grab_focus.call_deferred()
	if l.is_empty(): return
	k = B.Glas.new(24); _rechts.add_child(k); v = B.spalte(8); k.add_child(v); v.add_child(Stil.label("Aufträge in der Nähe", "kopf2")); for o: Dictionary in l.slice(0, 4): var b := B.Knopf.new(o.name, "normal", o.symbol); b.preis = Stil.geld(int(o.job.get("lohn", 0))); b.messen(); b.pressed.connect(_auftrag.bind(o)); v.add_child(b)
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
