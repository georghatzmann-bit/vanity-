extends Node
## MISSIONEN: Zentrale. Freie Missionen (katalog.gd), Geschichte (geschichte.gd), Leonie, 30 Zuendkerzen, Chaos-Schalter.
##   build(world) · list() -> Array · start(id) -> bool · abort() · current -> Dictionary ({} = nichts) · start_story()
##   chaos(name, an) -> bool · chaos_liste() -> Array · karte() -> Array fuer die Stadtkarte · offen(id) -> bool · grund(id) -> String · medaillen() -> int
##   HUD laeuft ueber Events.mission_started/updated/ended mit quelle = "missionen".
## Spielstand: Game.state.missions = {liste = {id: {best, medaille, mal, zwischen}}, geschichte = {kap}, kerzen = {ids}, leonie = {laune}, chaos = {}}
const Katalog := preload("res://scripts/missions/katalog.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const Lauf := preload("res://scripts/missions/lauf.gd")
const Leonie := preload("res://scripts/missions/leonie.gd")
const Geschichte := preload("res://scripts/missions/geschichte.gd")
const Kerzen := preload("res://scripts/missions/kerzen.gd")
const Chaos := preload("res://scripts/missions/chaos.gd")
const Anzeige := preload("res://scripts/missions/anzeige.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const SICHT := 420.0
const NAH := 4.6
const CHAOS_ORT := Vector2(-30, 822)
var world: Node3D
var current := {}
var lauf: Node3D
var leonie: Node; var geschichte: Node; var kerzen: Node3D; var chaos_: Node; var anzeige: CanvasLayer
var mit_modellen := false                    ## Tests: auch headless Figuren laden
var _marken := {}; var _t := 0.0; var _zone := ""; var _zonen := {}; var _taste := true; var _ref: Variant = null; var _start := {}; var _menue := true; var _ruhe := 0.0; var _pause := 0.0

func _ready() -> void:
	add_to_group("missions")
	Events.zone_entered.connect(func(id: String, d: Dictionary) -> void: if str(d.get("aktion", "")) != "": _zonen[id] = true)
	Events.zone_left.connect(func(id: String) -> void: _zonen.erase(id))
func build(w: Node3D) -> void:
	world = w; anzeige = Anzeige.new(); anzeige.name = "Anzeige"; add_child(anzeige); leonie = Leonie.new(); leonie.name = "Leonie"; leonie.m = self; add_child(leonie); geschichte = Geschichte.new(); geschichte.name = "Geschichte"; geschichte.m = self; add_child(geschichte)
	kerzen = Kerzen.new(); kerzen.name = "Kerzen"; kerzen.m = self; add_child(kerzen); chaos_ = Chaos.new(); chaos_.name = "Chaos"; chaos_.m = self; add_child(chaos_); anzeige.m = self
	kerzen.bau(); await get_tree().process_frame
	for id: String in Katalog.ids(): _start[id] = Katalog.hol(id); if (Katalog.M[id] as Dictionary).has("kurs"): await get_tree().process_frame      # Strecken sind danach fertig gerechnet

# ------------------------------------------------------------------ Spielstand
func fach(n: String) -> Dictionary:
	if not Game.state.get("missions") is Dictionary: Game.state.missions = {}
	var f: Dictionary = Game.state.missions; if not f.get(n) is Dictionary: f[n] = {}
	return f[n]
func eintrag(id: String) -> Dictionary: return fach("liste").get(id, {})
func geschafft(id: String) -> bool: return int(eintrag(id).get("mal", 0)) > 0
func kapitel() -> int: return int(fach("geschichte").get("kap", 0))
func medaillen() -> int:
	var n := 0; for id: String in fach("liste"): if int(eintrag(id).get("medaille", 0)) > 0: n += 1
	return n
func grund(id: String) -> String:
	if not Katalog.hat(id): return "Diese Mission gibt es nicht."
	var d: Dictionary = Katalog.M[id]
	if kapitel() < int(d.get("kap", 0)): return "Erst weiter in der Geschichte."
	for v: String in d.get("nach", []): if not geschafft(v): return "Schaffe erst „%s“." % Katalog.M[v].name
	return ""
func offen(id: String) -> bool: return grund(id) == ""
func list() -> Array:
	var l: Array = geschichte.liste()
	for id: String in Katalog.ids():
		var d: Dictionary = _start[id] if _start.has(id) else Katalog.hol(id); var e := eintrag(id); var g := grund(id)
		l.append({id = id, name = d.name, text = d.text, art = d.art, art_name = d.art_name, symbol = d.symbol, farbe = d.farbe, pos = d.start, offen = g == "", grund = g, fertig = geschafft(id), medaille = int(e.get("medaille", 0)), best = e.get("best", null), lohn = d.lohn, ab_ps = d.get("ab_ps", 0), mal = int(e.get("mal", 0))})
	return l
## Fuer orte.gd: gleiche Form wie die Auftraege dort
func karte() -> Array:
	var l := []; for q: Dictionary in list(): if q.offen: l.append({id = q.id, name = q.name, art = "mission", symbol = q.symbol, pos = q.pos, farbe = q.farbe, wichtig = q.art == "geschichte" or not q.fertig, reise = false, zone = "", mission = q})
	return l

# ------------------------------------------------------------------ Starten und Beenden
func start(id: String) -> bool:
	if not is_instance_valid(Game.player) or Game.in_menu: return false
	_ankommen()
	if id.begins_with("kap"): return geschichte.beginne(int(id.trim_prefix("kap")))
	var g := grund(id); if g == "": g = _beschaeftigt()
	if g == "" and (Katalog.M[id] as Dictionary).get("nachts", false) and not nacht(): g = "Das Rennen gibt es nur zwischen 21 und 5 Uhr."
	if g == "" and Katalog.M[id].art in ["flucht", "versteck"] and str(Game.settings.get("polizei", "locker")) == "aus": g = "Dafür muss die Polizei eingeschaltet sein. Das geht in den Einstellungen."
	if g != "": Events.toast.emit("Geht gerade nicht", g, "warn"); return false
	_zone_aus(); chaos_._groesse(1.0); lauf = Lauf.new(); lauf.name = "Lauf"; lauf.m = self; add_child(lauf); lauf.start(_start[id] if _start.has(id) else Katalog.hol(id), Game.player); _marken_weg(); klang("ui_auf"); return true
func _beschaeftigt() -> String:
	if not current.is_empty() or is_instance_valid(lauf): return "Du bist schon mitten in einer Mission."
	if im_rennen_netz(): return "Gerade läuft ein Rennen mit den anderen."
	var j := get_tree().get_first_node_in_group("jobs")
	if j and j.get("current") is Dictionary and not j.current.is_empty(): return "Mach erst deinen Auftrag fertig."
	if j and j.get("wetten") and j.wetten.get("laeuft"): return "Erst die Wette, dann das Vergnügen."
	return ""
func abort() -> void:
	if is_instance_valid(lauf): var d: Dictionary = lauf.hud; lauf.weg(); lauf = null; current = {}; d.titel_ende = "Abgebrochen"; d.text_ende = "Vielleicht beim nächsten Mal."; Events.mission_ended.emit(d, false)
	elif geschichte and geschichte.laeuft(): geschichte.abbruch()
	current = {}; _pause = 2.0
func start_story() -> void:
	if not is_instance_valid(Game.player) or Game.in_menu: return
	_ankommen(); if kapitel() == 0: geschichte.beginne(0)
func zu_ende(ok: bool, text: String, medaille: int, ergebnis: float, zwischen: Array) -> void:           ## ruft lauf.gd
	var d: Dictionary = lauf.d; var h: Dictionary = lauf.hud; var id: String = d.id; var e: Dictionary = fach("liste").get_or_add(id, {}); var alt := int(e.get("medaille", 0)); var lohn: Array = d.lohn; var geld := 0; var rekord := false
	if ok:
		if d.art in ["zeit", "rennen"]:
			rekord = not e.has("best") or ergebnis < float(e.best)
			if rekord: e.best = snappedf(ergebnis, .01); e.zwischen = zwischen
		elif not e.has("best") or (ergebnis > float(e.best) if d.art in ["wheelie", "ziel_wheelie", "tempo", "stunt", "wild", "taxi", "pommes"] else ergebnis < float(e.best)): e.best = snappedf(ergebnis, .01); rekord = int(e.get("mal", 0)) > 0
		var k := medaille if medaille > 0 else 3; var voll: int = lohn[mini(k, lohn.size()) - 1]
		if d.art == "taxi": voll = int(voll * [.0, .5, .8, 1.0][k])
		geld = voll if e.get("mal", 0) == 0 or medaille > alt and lohn.size() > 1 else int(voll * .3)
		if medaille > alt and alt > 0: geld -= int(lohn[mini(alt, lohn.size()) - 1])                     # bessere Medaille: nur der Unterschied
		geld = maxi(5, int(roundf(geld / 5.0)) * 5); e.medaille = maxi(alt, medaille if medaille > 0 else 3); e.mal = int(e.get("mal", 0)) + 1
	h.titel_ende = "Geschafft!" if ok else "Nicht geschafft"; h.text_ende = text; h.grund = text; h.geld = geld; h.medaille = medaille
	var ren := d.has("kurs"); lauf.weg(); lauf = null; current = {}; _pause = 4.0
	Events.mission_ended.emit(h, ok); anzeige.ergebnis({ok = ok, titel = d.name, text = text, medaille = medaille, geld = geld, rekord = rekord, best = e.get("best", null) if ren else null, neu = _neu_frei(id) if ok and int(e.mal) == 1 else ""})
	if ok: zahle(geld, d.name, "mission")
	klang("ui_erfolg" if ok else "ui_fehler"); leonie.sag(("gold" if medaille == 3 and ren else "sieg") if ok else "niederlage"); Game.save()
func _neu_frei(id: String) -> String:
	var l := []; for q: String in Katalog.ids(): if (Katalog.M[q].get("nach", []) as Array).has(id) and offen(q): l.append(Katalog.M[q].name)
	return ", ".join(l)
func zahle(n: int, text: String, art := "mission") -> void:
	if n <= 0: return
	var k := get_tree().get_first_node_in_group("konto") if is_inside_tree() else null
	if k and k.has_method("buche"): k.buche(n, text, art)
	else: Game.add_money(n)

# ------------------------------------------------------------------ Helfer
func chaos(n: String, on: bool) -> bool: return chaos_.setze(n, on)
func chaos_liste() -> Array: return chaos_.liste()
func nacht() -> bool: var h := float(Game.state.get("hour", 12.0)); return h >= 21.0 or h < 5.0
func im_rennen_netz() -> bool: var n := get_tree().get_first_node_in_group("net") if is_inside_tree() else null; return n != null and n.get("online") == true and n.has_method("spielt") and n.spielt()
func polizei() -> Node: var l: Variant = world.sys.get("life") if world and world.get("sys") is Dictionary else null; return (l as Node).find_child("Polizei", true, false) if is_instance_valid(l) else null
func klang(n: String) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n)
func taste(a: String) -> String: return Eingabe.label(a, Input.get_connected_joypads().size() > 0 and anzeige.pad)
func zone_da() -> bool: return _zonen.keys().any(func(k: String) -> bool: return k != "leonie")
func ui() -> Node: return get_tree().get_first_node_in_group("ui") if is_inside_tree() else null
func ui_offen() -> bool: var u := ui(); return u != null and u.has_method("offen") and bool(u.offen())
func gesperrt(_wer := "") -> bool:                                     ## Leonie darf gerade nicht ein- oder aussteigen
	if is_instance_valid(lauf): return true
	if geschichte.laeuft(): return not geschichte.leonie_frei
	return ui_offen()
func setz_moped(q: Vector2, dir: Vector2) -> void:
	var p: Variant = Game.player; if not is_instance_valid(p): return
	var tu := func() -> void: if is_instance_valid(p): p.teleport(Vector3(q.x, Strecke.hoehe(q), q.y), atan2(-dir.x, -dir.y))
	tu.call(); anzeige.blende()
func moped_werte() -> Dictionary:
	var s: Dictionary = (load("res://scripts/bike/dyno.gd") as GDScript).stats(Game.config()) if ResourceLoader.exists("res://scripts/bike/dyno.gd") else {}; var ps := clampf(float(s.get("ps", 3.7)), 3.2, 60.0)
	return {ps = ps, vmax = clampf(float(s.get("vmax", 62.0)) / 3.6, 15.0, 55.0), masse = float(s.get("gewicht", 90.0)) + 78.0, quer = 4.9 + clampf(ps * .06, 0.0, 1.2), brems = 4.9 + clampf(ps * .05, 0.0, 1.0)}
func gegner_cfg(b: String, farbe: String, k: int) -> Dictionary:
	var c: Dictionary = Game.stock_config(b).duplicate(true); if c.has("farbe"): c.farbe = farbe
	if c.get("colors") is Dictionary: for t: String in c.colors: if t in ["tank", "body", "lack"]: c.colors[t] = farbe
	c.plate = "" if k % 2 else c.get("plate", ""); return c

# ------------------------------------------------------------------ Takt
func _physics_process(dt: float) -> void:
	if world == null or anzeige == null: return
	var p: Variant = Game.player
	if Game.in_menu or not is_instance_valid(p) or not (p as Node3D).is_inside_tree() or p.get("st") == null:
		if not _menue: _menue = true; _alles_weg()
		return
	_ankommen()
	_pause = maxf(0.0, _pause - dt); chaos_.takt(dt, p); leonie.takt(dt, p); kerzen.takt(dt, p)
	if is_instance_valid(lauf): lauf.takt(dt, p)
	else: geschichte.takt(dt, p)
	fach("leonie").laune = snappedf(leonie.laune, .01); _startmarken(dt, p)
## Neue Fahrt oder anderer Spielstand: einmal alles frisch. Muss VOR dem ersten Missionsstart laufen, sonst wischt der naechste Takt ihn weg.
func _ankommen() -> void:
	if _menue or not is_same(_ref, Game.state): _menue = false; _ref = Game.state; _alles_weg(); leonie.neu(bool(Game.state.get("passenger", false)))
func _alles_weg() -> void:
	if is_instance_valid(lauf): lauf.weg(); lauf = null
	current = {}; _marken_weg(); _zone = ""; _zonen.clear(); kerzen.neu(); geschichte.neu(); chaos_.aus(); anzeige.neu(); if _menue: leonie._figur_weg()
func _marken_weg() -> void:
	for k: String in _marken: _marken[k].queue_free()
	_marken.clear()
func _zone_aus() -> void: if _zone != "": _zone = ""; Events.zone_left.emit("mission")
func _startmarken(dt: float, p: Node3D) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); var druck: bool = InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu := druck and not _taste; _taste = druck
	if not current.is_empty() or is_instance_valid(lauf) or im_rennen_netz():
		_zone_aus(); _marken_weg()
	else:
		_t -= dt
		if _t <= 0.0:
			_t = .5; var l := []
			for q: Dictionary in list(): if q.offen: var e: float = hier.distance_to(q.pos); if e < SICHT: l.append([e, q])
			l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); var da := {}
			for x: Array in l.slice(0, 9):
				var q: Dictionary = x[1]; var platz: Vector2 = q.pos; da[q.id] = true
				if not _marken.has(q.id):
					var mk := Marker.make(q.symbol, q.farbe, q.name); mk.radius = 3.4; add_child(mk); mk.global_position = Vector3(platz.x, Strecke.hoehe(platz), platz.y); mk.kraft = 1.0 if q.art == "geschichte" else (.32 if q.fertig else .62); _marken[q.id] = mk
			if chaos_.frei("mond") and hier.distance_to(CHAOS_ORT) < SICHT:
				da["chaos"] = true; if not _marken.has("chaos"): var ck := Marker.make("kerze", Color("#ff7ad1"), "Chaos-Schalter"); ck.radius = 3.0; add_child(ck); ck.global_position = Vector3(CHAOS_ORT.x, Strecke.hoehe(CHAOS_ORT), CHAOS_ORT.y); ck.kraft = .5; _marken["chaos"] = ck
			for k: String in _marken.keys(): if not da.has(k): _marken[k].queue_free(); _marken.erase(k)
		var nah := ""; var ne := NAH
		if absf(float(p.st.speed)) < 5.0 and _pause <= 0.0: for k: String in _marken: var e := hier.distance_to(Vector2(_marken[k].global_position.x, _marken[k].global_position.z)); if e < ne: ne = e; nah = k
		if nah != _zone:
			_zone_aus(); _zone = nah
			if nah == "chaos": Events.zone_entered.emit("mission", {name = "Chaos-Schalter", titel = "Chaos-Schalter", text = "Freigeschaltet mit goldenen Zündkerzen.", aktion = "Chaos-Schalter öffnen", quelle = "missionen"})
			elif nah != "": var q := _suche(nah); Events.zone_entered.emit("mission", {name = q.name, titel = q.name, text = _kurztext(q), aktion = "Los: " + str(q.name), quelle = "missionen"})
		if _zone != "" and neu and not ui_offen():
			if _zone == "chaos": _chaos_frage()
			else: start(_zone)
func _suche(id: String) -> Dictionary:
	for q: Dictionary in list(): if q.id == id: return q
	return {}
func _kurztext(q: Dictionary) -> String:
	var t := str(q.text); if q.art == "zeit" and q.get("best") != null: t = "Deine Bestzeit: %s. " % Lauf.zeit(float(q.best)) + t
	if int(q.get("ab_ps", 0)) > 0 and moped_werte().ps < float(q.ab_ps): t += " Tipp: Dafür brauchst du etwa %d PS." % int(q.ab_ps)
	return t
func _chaos_frage() -> void:
	var u := ui(); if u == null or not u.has_method("frage"): return
	var kn := []; for c: Dictionary in chaos_liste(): if c.frei: kn.append(["%s: %s" % [c.name, "AUS machen" if c.an else "AN machen"], "haupt" if c.an else "normal", func() -> void: chaos(c.id, not c.an); Events.toast.emit(c.name, "Jetzt an. " + str(c.text) if not c.an else "Jetzt aus.", "info")])
	kn.append(["Fertig", "normal", func() -> void: pass]); u.frage("Chaos-Schalter", "%d von 30 goldenen Zündkerzen gefunden.\nTipp zur nächsten: %s" % [kerzen.gefunden(), kerzen.hinweis()], kn)
