extends RefCounted
## Alle Orte auf Minikarte und Karte an einer Stelle. liste() -> [{id, name, art, symbol, pos: Vector2, farbe, wichtig: bool, reise: bool, zone}]
## art fuer die Filter: laden | essen | tanken | amt | wahrzeichen | sonst
const Sym := preload("res://scripts/ui/symbole.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const FARBE := {mission = Color("#ff5f7a"), laden = Color("#58b8ff"), essen = Color("#ff8f5a"), tanken = Color("#c58bff"), amt = Color("#8fa4c8"), wahrzeichen = Color("#8bd6a4"), sonst = Color("#8f98a8"), eigen = Color("#ffb020")}
## [id, Name, Art, Symbol, x, z, Zone]
const HAUPT := [["haendler", "Zweirad-Händler", "eigen", "moped", -270, 1240, "haendler"], ["werkstatt", "Spätschicht", "eigen", "werkzeug", 518, -1228, "werkstatt"], ["edeka", "Edeka", "laden", "einkauf", -205, 423, "edeka"], ["mcdonalds", "McDonald's", "essen", "burger", 482, -1199, "mcdonalds"],
	["lidl", "Lidl", "laden", "einkauf", -222, 363, ""], ["dm", "dm", "laden", "drogerie", -155, 499, ""], ["esso", "Esso", "tanken", "tanken", 412, -1208, "tankstelle"], ["tankpool", "tankpool24", "tanken", "tanken", 569, -1445, ""], ["rathaus", "Rathaus", "amt", "rathaus", -91, 814, "rathaus"], ["polizei", "Polizei", "amt", "polizei", -59, 969, "polizei"],
	["feuerwehr", "Feuerwehr", "amt", "feuerwehr", 632, 807, "feuerwehr"], ["schloss", "Schleglerschloss", "wahrzeichen", "burg", -102, 846, ""], ["kirche", "Stadtkirche", "wahrzeichen", "kirche", -56, 894, "kirche"], ["marktplatz", "Marktplatz", "wahrzeichen", "brunnen", 15, 975, "marktplatz"], ["baecker", "Bäcker", "essen", "brezel", -33, 1011, ""],
	["koesk", "Kösk Kebap & Pizza", "essen", "doener", 1, 968, ""], ["jva", "JVA Heimsheim", "wahrzeichen", "schloss_zu", -178, -1408, "jva"], ["stadthalle", "Stadthalle", "wahrzeichen", "leute", -411, 415, ""], ["schule", "Ludwig-Uhland-Schule", "amt", "schule", -313, 557, ""], ["wanne", "Sportzentrum Wanne", "wahrzeichen", "sport", 660, 290, ""], ["zehnt", "Zehntscheune", "wahrzeichen", "haus", -43, 804, ""]]
const ART := {restaurant = "essen", fast_food = "essen", bar = "essen", butcher = "laden", florist = "laden", convenience = "laden", bank = "amt", pharmacy = "amt", doctors = "amt", dentist = "amt", fire_station = "amt", kindergarten = "amt", hotel = "sonst", motel = "sonst", parking = "sonst", place_of_worship = "wahrzeichen", heritage = "wahrzeichen", car_repair = "laden", garden_centre = "laden"}
static var _l: Array[Dictionary] = []
## Die Spaetschicht steht als "???" auf der Karte, bis jobs/spaet.gd sie freigibt (Game.state.spaetschicht.entdeckt)
static func entdeckt(id: String) -> bool:
	if id != "werkstatt" or Game.state.is_empty(): return true
	var j := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("jobs"); var s: Variant = j.get("spaet") if j else null; if is_instance_valid(s) and s.has_method("entdeckt"): return s.entdeckt()
	return bool(Game.state.get("spaetschicht", {}).get("entdeckt", false))
static func liste() -> Array[Dictionary]:
	if _l.is_empty():
		for h: Array in HAUPT: _l.append({id = h[0], name = h[1], art = h[2], symbol = h[3], pos = Vector2(h[4], h[5]), farbe = FARBE[h[2]], wichtig = true, reise = h[6] != "" or h[0] in ["schloss", "wanne", "stadthalle"], zone = h[6]})
		for p: Array in Geo.map.get("pts", []): if p[0] == "charging_station": _l.append({id = "strom%d" % _l.size(), name = "Ladesäule", art = "tanken", symbol = "blitz", pos = Vector2(p[1], p[2]), farbe = FARBE.tanken, wichtig = false, reise = false, zone = ""})
		for p: Array in Geo.map.pois:
			var q := Vector2(p[2], p[3]); if p[1] in ["bench", "bus_stop", "police", "doctors", "dentist", "veterinary", "physiotherapist", "alternative", "medical_supply", "social_facility"] or _l.any(func(o: Dictionary) -> bool: return o.wichtig and o.pos.distance_to(q) < 26.0) or _l.any(func(o: Dictionary) -> bool: return o.name == p[0]): continue
			var a: String = ART.get(p[1], "sonst"); _l.append({id = "poi%d" % _l.size(), name = str(p[0]), art = a, symbol = str(p[1]) if Sym.gibt(str(p[1])) else {bank = "geld", florist = "blume", garden_centre = "blume", hairdresser = "person", car_repair = "werkzeug", kindergarten = "wuerfel", heritage = "haus", library = "buch", stables = "herz", bar = "flasche", butcher = "gabel_messer", convenience = "einkauf", post_office = "nachricht"}.get(p[1], "pin"), pos = q, farbe = FARBE[a], wichtig = false, reise = false, zone = ""})
	var w: Variant = Game.world; var lm: Variant = w.sys.get("landmarks") if is_instance_valid(w) and w.get("sys") is Dictionary else null
	for o in _l:
		if o.zone != "" and lm and lm.has_method("ort"): var e: Dictionary = lm.ort(o.zone); if e.has("pos"): o.pos = Vector2(e.pos.x, e.pos.z)
		if o.id == "werkstatt": var an := entdeckt("werkstatt"); o.name = "Spätschicht" if an else "???"; o.symbol = "werkzeug" if an else "frage"; o.reise = an
	_l = _l.filter(func(o: Dictionary) -> bool: return o.id != Zuhause.ZONE)
	if Zuhause.da(): _l.append({id = Zuhause.ZONE, name = "Deine Garage", art = "eigen", symbol = "haus", pos = Zuhause.ort(), farbe = FARBE.eigen, wichtig = true, reise = true, zone = Zuhause.ZONE})
	return _l
static func auftraege() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	if Game.zu_fuss(): var m: Vector3 = Game.fuss.moped_ort(); if m != Vector3.INF: o.append({id = "mein_moped", name = "Dein Moped", art = "moped", symbol = "moped", pos = Vector2(m.x, m.z), farbe = FARBE.eigen, wichtig = true, reise = false, zone = ""})
	var baum := Engine.get_main_loop() as SceneTree; var mi := baum.get_first_node_in_group("missions"); if mi and mi.has_method("karte"): for q: Dictionary in mi.karte(): o.append(q)
	var ku := baum.get_first_node_in_group("kumpels"); if ku: for w: String in ku.leute: if ku.leute[w].has_method("karte"): o.append_array(ku.leute[w].karte())          # Freunde (life/freunde.gd): mit umkreis = ungefaehrer Kreis
	var j := baum.get_first_node_in_group("jobs"); if j == null or not j.has_method("board"): return o
	for q: Dictionary in j.board(): if q.get("ort") is Vector2: o.append({id = "job:" + str(q.id), name = str(q.titel), art = "job", symbol = str(q.get("symbol", "paket")), pos = q.ort, farbe = q.get("farbe", FARBE.eigen), wichtig = true, reise = false, zone = "", job = q})
	return o
## "Zum Rathaus", "Zur Hirschgasse", "Zu Toni": fuer die Zeile oben. Passt nichts sicher, steht "Ziel: ..." da
const ZUR := ["straße", "gasse", "allee", "steige", "brücke", "schule", "halle", "kirche", "feuerwehr", "schicht", "apotheke", "post", "pizzeria", "tankstelle", "werkstatt", "polizei", "wette", "startlinie", "ecke", "scheune", "wanne", "zulassung", "runde", "siedlung", "halde"]
const ZUM := ["weg", "platz", "markt", "ring", "hof", "laden", "imbiss", "bäcker", "händler", "tor", "blitzer", "start", "ziel", "rathaus", "schloss", "mcdonald's", "burger king", "lidl", "edeka", "dm", "schuppen", "kreisel", "brunnen", "lager", "rennen", "schrott", "sportzentrum", "motiv", "friedhof", "pfad", "wertstoffhof", "zieltor", "stadion", "spielplatz", "kindergarten"]
static func hin(name_: String) -> String:
	if name_ == "": return "Zum Ziel"
	if name_ == "deinem Moped": return "Zu deinem Moped"
	if name_ in ["Toni", "Jessi", "Olaf"]: return "Zu " + name_
	var k := name_.get_slice(",", 0); for t: String in [" in ", " an ", " am ", " im ", " hinter ", " vor ", " bei "]: k = k.get_slice(t, 0)
	var w := k.split(" ", false); if w.is_empty(): return "Ziel: " + name_
	while w.size() > 1 and w[-1].is_valid_int(): w.remove_at(w.size() - 1)
	var a := w[0].to_lower(); if w.size() > 1: for t: String in ["platz", "zentrum", "garten", "gasthaus", "gasthof", "hotel"]: if a.ends_with(t): return "Zum " + name_
	if a in ["jva", "apotheke", "metzgerei"]: return "Zur " + name_
	var e := w[-1].to_lower(); if w[0] in ["Am", "Im", "An", "In", "Auf", "Beim", "Bei", "Unter", "Hinter", "Vor", "Zum", "Zur", "Ober"]: return "Ziel: " + name_
	for s: String in ZUM: if e == s or s.length() > 2 and e.ends_with(s): return "Zum " + _beugt(name_, w, "er")
	for s: String in ZUR: if e == s or e.ends_with(s): return "Zur " + _beugt(name_, w, "e")
	return "Ziel: " + name_
## "Hintere Strasse" -> "Zur Hinteren Strasse", "Alter Weg" -> "Zum Alten Weg"; "Mönsheimer Strasse" bleibt
static func _beugt(n: String, w: PackedStringArray, endung: String) -> String:
	if w.size() < 2 or not w[0].ends_with(endung): return n
	if endung == "er" and not w[0].to_lower() in ["alter", "neuer", "großer", "kleiner", "langer", "kurzer", "oberer", "unterer", "hinterer", "vorderer", "mittlerer", "hoher"]: return n
	return w[0].substr(0, w[0].length() - endung.length()) + "en" + n.substr(w[0].length())
