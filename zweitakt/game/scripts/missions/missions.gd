extends Node
## MISSIONEN: Zentrale. Freie Missionen (katalog.gd), Geschichte (geschichte.gd), Chaos-Schalter aus alten Spielstaenden.
## FREIWILLIG: nichts startet von selbst, nichts sperrt Mopeds, Teile, Orte oder Geld. start(id) = angenommen: Bist du nicht am Startpunkt, kommt erst die Anfahrt (Ziel, Weg, Lichtsaeule, keine Uhr).
##   build(world) · list() -> Array · start(id) -> bool · abort(text) -> bool (jederzeit, ohne Strafe, raeumt alles weg) · current -> Dictionary ({} = nichts) · start_story()
##   nochmal() -> bool: die eben verpatzte Mission sofort neu, ohne Anfahrt · kann() -> {ps, vmax, hebt} des aktuellen Mopeds, danach richten sich Ziele und Angebot
##   chaos(name, an) -> bool · chaos_liste() -> Array · karte() -> Array fuer die Stadtkarte · offen(id) -> bool · grund(id) -> String · medaillen() -> int
##   HUD laeuft ueber Events.mission_started/updated/ended mit quelle = "missionen".
## Spielstand: Game.state.missions = {liste = {id: {best, medaille, mal, zwischen}}, geschichte = {kap}, kerzen = {ids}, chaos = {}}
const Katalog := preload("res://scripts/missions/katalog.gd")
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const Weg := preload("res://scripts/jobs/weg.gd")
const Lauf := preload("res://scripts/missions/lauf.gd")
const Geschichte := preload("res://scripts/missions/geschichte.gd")
const Chaos := preload("res://scripts/missions/chaos.gd")
const Anzeige := preload("res://scripts/missions/anzeige.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const SICHT := 420.0
const NAH := 6.5
const AM_START := 26.0                       ## m; weiter weg heisst: erst hinfahren
var world: Node3D
var current := {}
var lauf: Node3D
var geschichte: Node; var chaos_: Node; var anzeige: CanvasLayer
var mit_modellen := false                    ## Tests: auch headless Figuren laden
var _marken := {}; var _t := 0.0; var _zone := ""; var _taste := true; var _ref: Variant = null; var _start := {}; var _menue := true; var _pause := 0.0
var _an := {}                                ## Anfahrt: angenommen, aber noch nicht am Start {d, ziel, marke, weg, t}
var _tipp_t := 0.0
var _noch := {}                              ## eben nicht geschafft: {id, name, t}. Kurz stehen bleiben und F druecken startet sofort neu

var _andere := {}                            ## fremde Zonen (Laden, Schuppen ...): Dort gehoert F nicht dem "Nochmal"
var _erlass := 0.0                           ## s: Das Bussgeld aus einer verpatzten Flucht-Mission kommt zurueck. Scheitern kostet nichts

func _ready() -> void:
	add_to_group("missions"); Events.busted.connect(_bussgeld_zurueck)
	Events.zone_entered.connect(func(id: String, _d: Dictionary) -> void: if id != "mission": _andere[id] = true); Events.zone_left.connect(func(id: String) -> void: _andere.erase(id))
func _bussgeld_zurueck(summe: int) -> void:
	if _erlass <= 0.0 and not (is_instance_valid(lauf) and lauf.d.art in ["flucht", "versteck"]): return
	_erlass = 0.0; zahle(summe, "Bußgeld erlassen: war nur eine Mission"); Events.toast.emit("Kostet dich nichts", "Das Bußgeld gehört zur Mission und ist schon zurück.", "ok")
func build(w: Node3D) -> void:
	world = w; anzeige = Anzeige.new(); anzeige.name = "Anzeige"; add_child(anzeige); geschichte = Geschichte.new(); geschichte.name = "Geschichte"; geschichte.m = self; add_child(geschichte);
	chaos_ = Chaos.new(); chaos_.name = "Chaos"; chaos_.m = self; add_child(chaos_); anzeige.m = self
	await get_tree().process_frame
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
	var n := 0; for id: String in fach("liste"): if Katalog.hat(id) and int(eintrag(id).get("medaille", 0)) > 0: n += 1
	return n
func grund(id: String) -> String:
	if not Katalog.hat(id): return "Diese Mission gibt es nicht."
	var d: Dictionary = Katalog.M[id]
	for v: String in d.get("nach", []): if not geschafft(v): return "Schaffe erst „%s“." % Katalog.M[v].name
	if str(d.art) in ["wheelie", "ziel_wheelie", "kupplung", "mix"] and (load("res://scripts/bike/fahrzeug.gd") as GDScript).ist_auto(Game.player): return "Das geht nur mit dem Moped. Beim Auto bleiben die Räder unten."
	if str(d.art) in ["wheelie", "ziel_wheelie", "kupplung"] and Geschichte.gedrosselt(Game.player): return "Dein Moped ist gedrosselt, das Vorderrad hebt nicht. Erst muss die Drossel raus."
	return Katalog.fehlt(d, kann())
func offen(id: String) -> bool: return grund(id) == ""
## Was schafft das aktuelle Moped? hebt = Zug gegen Gewicht (Dyno.hebt), vmax in km/h. Gerechnet nur nach einem Umbau
var _kann := {}; var _kann_h := 0
func kann() -> Dictionary:
	if not Game.state.get("bikes") is Dictionary or not Game.state.bikes.has(Game.state.get("current", "")): return {ps = 3.7, vmax = 60.0, hebt = .4}
	var c: Dictionary = Game.config(); var h := hash([c.get("bike"), c.get("parts"), c.get("setup")]); if h == _kann_h and not _kann.is_empty(): return _kann
	var dy: GDScript = load("res://scripts/bike/dyno.gd"); var s: Dictionary = dy.stats(c); _kann_h = h; _kann = {ps = float(s.ps), vmax = float(s.vmax), hebt = float(dy.wh_kraft(c)), cfg = c}; return _kann
func list() -> Array:
	var l: Array = geschichte.liste()
	for id: String in Katalog.ids():
		var d: Dictionary = Katalog.passend(_start[id] if _start.has(id) else Katalog.hol(id), kann()); var e := eintrag(id); var g := grund(id)
		l.append({id = id, name = d.name, text = d.text, art = d.art, art_name = d.art_name, symbol = d.symbol, farbe = d.farbe, pos = d.start, offen = g == "", grund = g, fertig = geschafft(id), medaille = int(e.get("medaille", 0)), best = e.get("best", null), lohn = d.lohn, ab_ps = d.get("ab_ps", 0), mal = int(e.get("mal", 0))})
	return l
## Fuer orte.gd: gleiche Form wie die Auftraege dort
func karte() -> Array:
	var l := []; for q: Dictionary in list(): if q.offen: l.append({id = q.id, name = q.name, art = "mission", symbol = q.symbol, pos = q.pos, farbe = q.farbe, wichtig = q.art == "geschichte" or not q.fertig, reise = false, zone = "", mission = q})
	var rn := rennen(); if rn: l.append_array(rn.karte())
	return l

# ------------------------------------------------------------------ Starten und Beenden
func start(id: String) -> bool:
	if not is_instance_valid(Game.player) or Game.in_menu: return false
	if Game.fuss and not Game.fuss.mit_moped(): return false
	_ankommen()
	if id.begins_with("kap"): return geschichte.beginne(int(id.trim_prefix("kap")))
	var g := grund(id); if g == "": g = _beschaeftigt()
	if g == "" and (Katalog.M[id] as Dictionary).get("nachts", false) and not nacht(): g = "Das Rennen gibt es nur zwischen 21 und 5 Uhr."
	if g == "" and Katalog.M[id].art in ["flucht", "versteck"] and str(Game.regel("polizei")) == "aus": g = "Dafür muss die Polizei eingeschaltet sein. Das geht in den Einstellungen."
	if g != "": Events.toast.emit("Geht gerade nicht", g, "warn"); return false
	_noch = {}; _zone_aus(); _marken_weg(); var d: Dictionary = Katalog.passend(_start[id] if _start.has(id) else Katalog.hol(id), kann()); var hier := Vector2(Game.player.global_position.x, Game.player.global_position.z)
	if hier.distance_to(d.start) > AM_START: _anfahrt(d, hier)
	else: _los(d)
	klang("ui_auf"); return true
func _los(d: Dictionary) -> void:
	_an_weg(); chaos_._groesse(1.0); lauf = Lauf.new(); lauf.name = "Lauf"; lauf.m = self; add_child(lauf); lauf.start(d, Game.player)

## Sofort noch einmal: kostet nichts, keine Anfahrt. Missionen mit festem Start setzen einen dorthin, alle anderen gehen gleich hier weiter
## Haengt einem gerade eine Streife im Nacken oder wird man kontrolliert? Dann wartet das "Nochmal"
func _streife_da() -> bool: var po := polizei(); return po != null and po.has_method("aktiv") and bool(po.aktiv())
func nochmal() -> bool:
	if _streife_da(): return false
	if _noch.is_empty() or Game.in_menu or not is_instance_valid(Game.player) or _beschaeftigt() != "": return false
	if Game.fuss and not Game.fuss.mit_moped(): return false
	var id: String = _noch.id; if not offen(id): _noch = {}; return false
	var d: Dictionary = Katalog.passend(_start[id] if _start.has(id) else Katalog.hol(id), kann()); _noch = {}; _zone_aus(); _marken_weg()
	if not d.has("kurs") and (d.has("nachort") or d.has("mess") or d.art == "ziel_wheelie"):
		var z := Vector2(d.nachort[0], d.nachort[1]) if d.has("nachort") else (Vector2(d.mess[0], d.mess[1]) if d.has("mess") else Vector2(372, -1178)); var w: PackedVector2Array = Strecke.gleich(Strecke.route(d.start, z).pts, 2.0)
		setz_moped(d.start, (w[mini(3, w.size() - 1)] - w[0]).normalized() if w.size() > 1 else Vector2(0, -1))
	if d.art in ["flucht", "versteck"] and polizei() and polizei().has_method("vergessen"): polizei().vergessen()          # frischer Anlauf: Die von eben erkennt einen nicht sofort wieder
	_los(d); klang("ui_auf"); return true

# --- Anfahrt: zum Startpunkt fahren
func _anfahrt(d: Dictionary, hier: Vector2) -> void:
	_an = {d = d, ziel = Vector2.INF, marke = null, weg = Weg.new(), t = 0.0}
	current = {id = d.id, titel = d.name, text = d.get("text", ""), hinweis = "", typ = "anfahrt", farbe = d.farbe, symbol = d.symbol, quelle = "missionen", zeit_rest = -1.0, ziel = d.start, ziel_name = "Start"}
	_an_schreib(hier, 0.0); Events.mission_started.emit(current); Events.toast.emit(str(d.name), "Angenommen. Der Weg ist auf der Karte.", "info")
func _an_takt(dt: float, p: Node3D) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); _an.t -= dt; if _an.t <= 0.0: _an.t = .12; _an_schreib(hier, .12); Events.mission_updated.emit(current)
	if hier.distance_to(_an.d.start) < 14.0 and absf(float(p.st.speed)) < 7.0 and not p.st.crashed and not ui_offen(): _los(_an.d)
func _an_schreib(hier: Vector2, dt: float) -> void:
	var z: Vector2 = _an.d.start
	if z != _an.ziel:
		_an.ziel = z; if is_instance_valid(_an.marke): _an.marke.queue_free()
		var mk := Marker.make(str(_an.d.symbol), _an.d.farbe, "Start: " + str(_an.d.name)); mk.radius = 6.0; add_child(mk); mk.global_position = Vector3(z.x, Strecke.hoehe(z), z.y); _an.marke = mk
	current.ziel = z; current.ziel_name = "Start"; current.strecke = _an.weg.takt(hier, z, dt); current.rest_m = _an.weg.rest
	current.hinweis = "Fahr langsam an den Start" if hier.distance_to(z) < 60.0 else "Fahr zum Start. Die Zeit läuft noch nicht"
func _an_weg() -> void:
	if not _an.is_empty() and is_instance_valid(_an.marke): _an.marke.queue_free()
	_an = {}
func _beschaeftigt() -> String:
	if not current.is_empty() or is_instance_valid(lauf): return "Du bist schon mitten in einer Mission."
	if im_rennen_netz(): return "Gerade läuft ein Rennen mit den anderen."
	var j := get_tree().get_first_node_in_group("jobs")
	if j and j.get("current") is Dictionary and not j.current.is_empty(): return "Mach erst deinen Auftrag fertig."
	if j and j.get("wetten") and j.wetten.get("laeuft"): return "Erst die Wette, dann das Vergnügen."
	return ""
func abort(text := "Kein Problem. Es kostet dich nichts.") -> bool:
	var rn := rennen(); if rn and rn.laeuft(): return rn.aufgeben()
	var d := {}; if is_instance_valid(lauf): d = lauf.hud; lauf.weg(); lauf = null
	elif not _an.is_empty(): d = current
	elif geschichte == null or not geschichte.laeuft(): current = {}; return false
	_an_weg(); current = {}; _pause = 2.0; anzeige.neu()
	if d.is_empty(): geschichte.abbruch(text)
	else: d.titel_ende = "Abgebrochen"; d.text_ende = text; d.abgebrochen = true; Events.mission_ended.emit(d, false)
	if not Game.in_menu: Events.toast.emit("Abgebrochen", text, "info")
	return true
## Neues Spiel: freie Fahrt. Nur ein kleiner Hinweis, wo es etwas zu tun gibt.
func start_story() -> void:
	if not is_instance_valid(Game.player) or Game.in_menu: return
	_ankommen(); if tipps() != "aus": Events.toast.emit("Freie Fahrt", "Fahr, wohin du willst. Aufträge und Missionen gibt es, wenn du magst.", "info")
## Einstellung "Tipps": an | selten | aus
func tipps() -> String: return str(Game.settings.get("tipps", "selten"))
## Kleiner Hinweis auf die Geschichte, nie waehrend du etwas anderes machst. selten: einmal in der Stunde, an: alle zwoelf Minuten
func _tipp(dt: float) -> void:
	_tipp_t += dt; var t := tipps(); if t == "aus" or _tipp_t < (420.0 if t == "an" else 900.0): return
	if kapitel() >= Geschichte.KAP.size() or not geschichte._bereit(kapitel()) or _beschaeftigt() != "" or ui_offen(): return
	_tipp_t = -300.0 if t == "an" else -2700.0; Events.toast.emit("Tipp", "„%s“ liegt als Stern auf der Karte. Nur wenn du magst." % Geschichte.KAP[kapitel()].name, "info")
func zu_ende(ok: bool, text: String, medaille: int, ergebnis: float, zwischen: Array) -> void:           ## ruft lauf.gd
	var d: Dictionary = lauf.d; var h: Dictionary = lauf.hud; var id: String = d.id; var e: Dictionary = fach("liste").get_or_add(id, {}); var alt := int(e.get("medaille", 0)); var lohn: Array = d.lohn; var geld := 0; var rekord := false
	if ok:
		if d.art in ["zeit", "rennen"]:
			rekord = not e.has("best") or ergebnis < float(e.best)
			if rekord: e.best = snappedf(ergebnis, .01); e.zwischen = zwischen
		elif not e.has("best") or (ergebnis > float(e.best) if d.art in ["wheelie", "ziel_wheelie", "tempo", "stunt", "torte", "pommes"] else ergebnis < float(e.best)): e.best = snappedf(ergebnis, .01); rekord = int(e.get("mal", 0)) > 0
		var k := medaille if medaille > 0 else 3; var voll: int = lohn[mini(k, lohn.size()) - 1]
		if d.art in ["torte", "pommes"]: voll = int(voll * [.0, .6, .8, 1.0][k])
		geld = voll if int(e.get("mal", 0)) == 0 or medaille > alt and lohn.size() > 1 else int(voll * .3)
		if medaille > alt and alt > 0: geld -= int(lohn[mini(alt, lohn.size()) - 1])                     # bessere Medaille: nur der Unterschied
		geld = maxi(5, int(roundf(geld / 5.0)) * 5); e.medaille = maxi(alt, medaille if medaille > 0 else 3); e.mal = int(e.get("mal", 0)) + 1
	h.titel_ende = "Geschafft!" if ok else "Nicht geschafft"; h.text_ende = text; h.grund = text; h.geld = geld; h.medaille = medaille
	var ren := d.has("kurs"); lauf.weg(); lauf = null; current = {}; _pause = 4.0 if ok else 1.5; if not ok and d.art in ["flucht", "versteck"]: _erlass = 45.0
	if not ok or ren and medaille < 3: _noch = {id = id, name = d.name, t = 15.0 if ok else 30.0}
	Events.mission_ended.emit(h, ok); anzeige.ergebnis({ok = ok, titel = d.name, text = text, medaille = medaille, geld = geld, rekord = rekord, best = e.get("best", null) if ren else null, nochmal = "" if ok else "Anhalten, dann %s: Nochmal" % taste("interagieren"), neu = _neu_frei(id) if ok and int(e.mal) == 1 else ""})
	if ok: zahle(geld, d.name, "mission")
	klang("ui_erfolg" if ok else "ui_fehler"); Game.save()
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
func rennen() -> Node: return get_tree().get_first_node_in_group("rennen") if is_inside_tree() else null          ## Drag Race (rennen/rennen.gd)
func im_rennen_netz() -> bool:
	var rn := rennen(); if rn and rn.laeuft(): return true
	var n := get_tree().get_first_node_in_group("net") if is_inside_tree() else null; return n != null and n.get("online") == true and n.has_method("spielt") and n.spielt()
func polizei() -> Node: var l: Variant = world.sys.get("life") if world and world.get("sys") is Dictionary else null; return (l as Node).find_child("Polizei", true, false) if is_instance_valid(l) else null
func klang(n: String) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n)
func taste(a: String) -> String: return Eingabe.label(a, Input.get_connected_joypads().size() > 0 and anzeige.pad)
func ui() -> Node: return get_tree().get_first_node_in_group("ui") if is_inside_tree() else null
func ui_offen() -> bool: var u := ui(); return u != null and u.has_method("offen") and bool(u.offen())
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
	_ankommen(); chaos_.takt(dt, p)          # Spasskraefte wirken in jedem Schritt; der Rest braucht nur 30 Takte je Sekunde, ausser die Zeit laeuft
	_rest += dt; if _rest < .032 and not is_instance_valid(lauf): return
	dt = _rest; _rest = 0.0
	_pause = maxf(0.0, _pause - dt); _erlass = maxf(0.0, _erlass - dt)
	if is_instance_valid(lauf): lauf.takt(dt, p)
	elif not _an.is_empty(): _an_takt(dt, p)
	else: geschichte.takt(dt, p); _tipp(dt)
	_startmarken(dt, Game.ich())
var _rest := 0.0
## Neue Fahrt oder anderer Spielstand: einmal alles frisch. Muss VOR dem ersten Missionsstart laufen, sonst wischt der naechste Takt ihn weg.
func _ankommen() -> void:
	if _menue or not is_same(_ref, Game.state): _menue = false; _ref = Game.state; _alles_weg()
func _alles_weg() -> void:
	if is_instance_valid(lauf): lauf.weg(); lauf = null
	_an_weg(); current = {}; _noch = {}; _marken_weg(); _tipp_t = 0.0; _zone = ""; geschichte.neu(); chaos_.aus(); anzeige.neu()
func _marken_weg() -> void:
	for k: String in _marken: _marken[k].queue_free()
	_marken.clear()
func _zone_aus() -> void: if _zone != "": _zone = ""; Events.zone_left.emit("mission")
func _startmarken(dt: float, p: Node3D) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); var druck: bool = InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu := druck and not _taste and not Game.f_belegt(); _taste = druck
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
					var mk := Marker.make(q.symbol, q.farbe, q.name); mk.radius = 3.4; mk.ziel = false; mk.kegel = 1; add_child(mk); mk.global_position = Vector3(platz.x, Strecke.hoehe(platz), platz.y); mk.kraft = 1.0 if q.art == "geschichte" else (.32 if q.fertig else .62); _marken[q.id] = mk
			for k: String in _marken.keys(): if not da.has(k): _marken[k].queue_free(); _marken.erase(k)
		var nah := ""; var ne := NAH
		if absf(float(p.st.speed)) < 5.0 and _pause <= 0.0: for k: String in _marken: var e := hier.distance_to(Vector2(_marken[k].global_position.x, _marken[k].global_position.z)); if e < ne: ne = e; nah = k
		if not _noch.is_empty():
			if not _streife_da(): _noch.t = float(_noch.t) - dt          # erst nach der Kontrolle laeuft die Zeit
			if _noch.t <= 0.0: _noch = {}
			elif absf(float(p.st.speed)) < 5.0 and _pause <= 0.0 and not p.st.crashed and _andere.is_empty() and not _streife_da(): nah = "nochmal"
		if nah != _zone:
			_zone_aus(); _zone = nah
			if nah == "nochmal": Events.zone_entered.emit("mission", {name = _noch.name, titel = _noch.name, text = "Kostet nichts. Es geht sofort wieder los.", aktion = "Nochmal: " + str(_noch.name), quelle = "missionen"})
			elif nah != "": var q := _suche(nah); Events.zone_entered.emit("mission", {name = q.name, titel = q.name, text = _kurztext(q), aktion = "Los: " + str(q.name), quelle = "missionen"})
		if _zone != "" and neu and not ui_offen():
			if _zone == "nochmal": nochmal()
			else: start(_zone)
func _suche(id: String) -> Dictionary:
	for q: Dictionary in list(): if q.id == id: return q
	return {}
func _kurztext(q: Dictionary) -> String:
	var t := str(q.text); if q.art == "zeit" and q.get("best") != null: t = "Deine Bestzeit: %s. " % Lauf.zeit(float(q.best)) + t
	if int(q.get("ab_ps", 0)) > 0 and moped_werte().ps < float(q.ab_ps): t += " Tipp: Dafür brauchst du etwa %d PS." % int(q.ab_ps)
	return t
