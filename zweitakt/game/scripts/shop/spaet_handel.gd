extends RefCounted
## Preise und Nachtangebote der Spätschicht (22 bis 5 Uhr), Schraub-Handlung.
##   angebote() -> Array                 [{id, wer, art: "teil"|"heil"|"fein", slot, titel, text, alt, preis, teil}] je Person höchstens eins, gilt die ganze Nacht
##   annehmen(id) -> bool                bezahlen, die Person schraubt sichtbar, danach ist es drin (auch wenn man vorher losfährt)
##   zeige(i = 0)                        Angebote als Dialog durchblättern (ui.gd frage)
##   schrauben(slot, wohin) -> float     Einbau zum Mitmachen (ui/schraube.gd), 0..1; nur ein kleiner Bonus, nie eine Strafe
##   abbrechen()                         offene Arbeit sofort fertig machen
## Speicher: Game.state.spaet_nacht = {nacht: int, weg: [ids], gezeigt: bool, wahl: {moped/person: Teil-ID}} (einmal gewürfelt bleibt es die Nacht über gleich)
const TOPF := {toni = ["zylinder", "kolben", "kurbelwelle", "kopf", "kupplung", "getriebe", "ritzel", "kette", "primaer"], jessi = ["vergaser", "luftfilter", "zuendung", "kerze", "membran", "scheinwerfer", "ruecklicht", "blinker", "hupe", "unterlicht"], olaf = ["auspuff", "kruemmer", "reifen", "felgen", "gabel", "daempfer", "bremsen", "sitzbank", "lenker"]}
const NAME := {toni = "Toni", jessi = "Jessi", olaf = "Olaf"}
const FEIN_KM := 150.0
var s: Node3D
var _offen := Callable(); var _nr := 0

func _eco() -> Node: return s.get_tree().get_first_node_in_group("economy")
func _pannen() -> Node:
	var v: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null
	return v if is_instance_valid(v) else null
func _nacht_nr() -> int: var j: Node = s.get_tree().get_first_node_in_group("jobs"); var t := int(j.get("tag")) if j and j.get("tag") != null else 0; return t if s.stunde() >= 12.0 else t - 1
func _fach() -> Dictionary:
	var n := _nacht_nr(); var f: Variant = Game.state.get("spaet_nacht"); if not f is Dictionary or int(f.get("nacht", -99)) != n: Game.state.spaet_nacht = {nacht = n, weg = [], gezeigt = false, wahl = {}}
	return Game.state.spaet_nacht
func gezeigt() -> bool: return bool(_fach().get("gezeigt", false))
func satz(wer: String) -> float: var sp: Node = s.get_tree().get_first_node_in_group("spaet"); return snappedf(.20 + (float(sp.rabatt(wer)) if sp else 0.0) * .5, .01)

func angebote() -> Array:
	if not s.nacht() or not Game.state is Dictionary or not Game.state.has("bikes"): return []
	var weg: Array = _fach().weg; var o := []; for wer: String in TOPF: var a := _angebot(wer); if not a.is_empty() and not a.id in weg and not (a.wer + "*") in weg: o.append(a)
	return o
func _angebot(wer: String) -> Dictionary:
	var rn := RandomNumberGenerator.new(); rn.seed = hash("%d/%s/%s" % [_nacht_nr(), wer, Game.state.current]); var v := _pannen(); var c: Dictionary = Game.config()
	if wer == "olaf" and v and v.has_method("kosten_alles"):
		var k := int(v.kosten_alles("werkstatt", false)); if k >= 12: return {id = "olaf_heil", wer = wer, art = "heil", slot = "reifen", teil = "", titel = "Einmal alles heil", text = "Olaf richtet heute Nacht alles, was kaputt oder müde ist. Leise und für ein Drittel weniger.", alt = k, preis = maxi(1, roundi(k * .67))}
	if wer == "jessi" and v and c.get("pannen") is Dictionary and float(c.pannen.get("gut", 0.0)) < 40.0 and rn.randf() < .5:
		return {id = "jessi_fein", wer = wer, art = "fein", slot = "vergaser", teil = "", titel = "Feinabstimmung", text = "Jessi stellt Vergaser und Zündung aufs Haar genau ein. %d km lang läuft alles in Bestform." % int(FEIN_KM), alt = 30, preis = roundi(30 * (1.0 - satz(wer)))}
	var e := _eco(); if e == null: return {}
	var L: Array[Dictionary] = []; for p: Dictionary in Game.catalog.get("parts", []):
		if not str(p.slot) in TOPF[wer] or int(p.get("price", 0)) < 25: continue
		var q: Dictionary = e.pruefe(p.id); if q.besitzt or q.eingebaut or not (q.fehlt as Array).is_empty() or (not q.ok and not str(q.grund).begins_with("Dir fehlen")): continue
		L.append(p)
	if L.is_empty(): return {}
	var F: Dictionary = _fach().get_or_add("wahl", {}); var k2 := "%s/%s" % [Game.state.current, wer]; var fest := L.filter(func(p: Dictionary) -> bool: return str(p.id) == str(F.get(k2, ""))); if not fest.is_empty(): L.assign(fest)
	else:
		var m := maxf(float(Game.state.get("money", 0)), 120.0) * 1.35; var nah := L.filter(func(p: Dictionary) -> bool: return float(p.price) <= m); if not nah.is_empty(): L.assign(nah)
		L.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var w: Dictionary = L[rn.randi() % L.size()]; F[k2] = str(w.id); var r := satz(wer)
	return {id = "%s_%s" % [wer, w.id], wer = wer, art = "teil", slot = str(w.slot), teil = str(w.id), titel = str(w.name), text = str(w.get("desc", "")) + " Heute Nacht %d %% günstiger, Einbau inklusive." % roundi(r * 100.0), alt = int(w.price), preis = int(e.preis(w.id, r))}

func annehmen(id: String) -> bool:
	var L := angebote().filter(func(q: Dictionary) -> bool: return q.id == id); if L.is_empty(): return false
	var a: Dictionary = L[0]; var e := _eco(); abbrechen()
	if int(Game.state.get("money", 0)) < int(a.preis): s.spruch(a.wer, "kein_geld"); Events.toast.emit("Reicht nicht ganz", "Dir fehlen %d €." % (int(a.preis) - int(Game.state.get("money", 0))), "warn"); return false
	match str(a.art):
		"teil":
			if e == null or not e.kaufen(a.teil, "", 1.0 - float(a.preis) / maxf(float(a.alt), 1.0)): return false
			var bike := str(Game.state.current); _offen = func() -> void: if not e.einbauen(a.teil, bike): Events.toast.emit(str(a.titel), "Liegt in deinem Regal. " + str(e.letzter_grund), "info")
		"heil":
			if not _zahle(int(a.preis), "Nachtangebot: alles heil"): return false
			_offen = _alles_heil
		"fein":
			if not _zahle(int(a.preis), "Nachtangebot: Feinabstimmung"): return false
			_offen = func() -> void: var c: Dictionary = Game.config(); if c.get("pannen") is Dictionary: c.pannen.gut = maxf(float(c.pannen.get("gut", 0.0)), FEIN_KM)
	(_fach().weg as Array).append(a.wer + "*"); var sp: Node = s.get_tree().get_first_node_in_group("spaet"); if sp: sp.gib(a.wer, 2)
	Game.save(); _nr += 1
	if s.ui_auf: _fertig()                              # Werkstatt-Bildschirm offen: sofort eingebaut, damit er das neue Teil gleich zeigt; geschraubt wird trotzdem sichtbar
	_schaffen(a, _nr); return true
func _zahle(n: int, wofuer: String) -> bool: var e := _eco(); return e.bezahle(n, wofuer, "werkstatt") if e else Game.pay(n)
func _schaffen(a: Dictionary, nr: int) -> void:
	s.spruch(a.wer, "arbeit"); var schon := not _offen.is_valid(); await s.arbeite(a.slot, a.wer, 5.0); if nr != _nr or not is_instance_valid(s) or schon: return
	_fertig(); s.spruch(a.wer, "gekauft"); Events.toast.emit(str(a.titel), "%s ist fertig damit." % NAME[a.wer], "ok")
func _fertig() -> void: var o := _offen; _offen = Callable(); if o.is_valid(): o.call(); Game.save()
func abbrechen() -> void: _nr += 1; _fertig()
func _alles_heil() -> void:
	var v := _pannen(); if v == null: return
	var c: Dictionary = Game.config(); for q: Dictionary in v.teile(): if float(q.zustand) < .97 or not (q.defekt as Dictionary).is_empty(): v._heile(c, q.slot, 1.0); v.repariert.emit(q.slot)
	if c.get("pannen") is Dictionary: c.pannen.gut = maxf(float(c.pannen.get("gut", 0.0)), 60.0)
	v._rechne(); Events.bike_config_changed.emit()

func zeige(i := 0) -> void:
	var ui: Node = s.get_tree().get_first_node_in_group("ui"); if ui == null or not ui.has_method("frage") or ui.offen() or ui.dialog_offen(): return
	var L := angebote(); _fach().gezeigt = true
	if L.is_empty(): Events.toast.emit("Nachtangebote", "Heute Nacht ist alles weg." if s.nacht() else "Gibt es nur von 22 bis 5 Uhr.", "info"); return
	i = posmod(i, L.size()); var a: Dictionary = L[i]; s.set_meta("was", a.titel); if i == 0: s.spruch(a.wer, "angebot")
	var K := [["Nehmen für %d €" % a.preis, "haupt", func() -> void: annehmen(a.id)]]; if L.size() > 1: K.append(["Nächstes", "normal", func() -> void: zeige.call_deferred(i + 1)])
	K.append(["Später", "leise", Callable()]); ui.frage("%s: %s" % [NAME[a.wer], a.titel], "%s\n\nSonst %d €, heute Nacht %d €. Du hast %d €." % [a.text, a.alt, a.preis, int(Game.state.get("money", 0))], K)

func schrauben(slot: String, wohin: Node) -> float:
	var S := load("res://scripts/ui/schraube.gd") as GDScript; if S == null or not s.is_inside_tree(): return 0.0
	var v := _pannen(); var titel: String = v.slot_name(slot) if v else slot.capitalize(); var lage: CanvasLayer = null
	if wohin == null: lage = CanvasLayer.new(); lage.layer = 24; s.add_child(lage); wohin = lage
	var x: Control = S.new(titel, "selbst", 2.4); wohin.add_child(x); var g: float = await x.fertig; x.queue_free(); if lage: lage.queue_free()
	if g >= .6 and is_instance_valid(s): s.spruch(s.zustaendig(slot), "gut_geschraubt")
	return g
