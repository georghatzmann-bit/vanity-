extends RefCounted
## WARE BEI NAJIB, alles ohne Bild: was heute Nacht da liegt, was es kostet, was man schon hat.
##   liste() -> [{id, art, preis, ...}]     art "boeller": stufe, stk, n (so oft noch da) · "teil": teil, bike, neu (Preis im Laden), n
##   geht(ware) -> "" oder der Grund, warum nicht · kaufen(id) -> bool (grund) · name_von(ware) · satz_von(ware) · wert_von(ware)
## Jede Nacht neu, der Zufall kommt aus der Nummer der Nacht (die geht bis zum Morgen, nicht bis Mitternacht). Jeder Spieler hat seine eigene Auslage, darum braucht das kein Netz.
## Gespeichert in Game.state.schwarzmarkt = {nacht, waren, gekauft}. Alte Staende (0.2.2 im Test: tag, ruf, ...) laden weiter, was es nicht mehr gibt, liegt nicht da.
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Zul := preload("res://scripts/law/zulassung.gd")
const TEILE := 4                                         ## so viele Teile je Nacht
const KNALL := [[], [6, 3, 6], [8, 1, 6], [30, 1, 1]]    ## je Sorte: Preis, Stueck pro Kauf, wie oft in einer Nacht. Den grossen gibt es genau einmal
const STUECK := ["", "3 Stück. Knallt ordentlich.", "Einer. Den hört das ganze Viertel.", "Einer pro Nacht. Mehr rückt er nicht raus."]
static var grund := ""

static func _g() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Game")
static func _gruppe(n: String) -> Node: return (Engine.get_main_loop() as SceneTree).get_first_node_in_group(n)
static func fach() -> Dictionary:
	var s: Dictionary = _g().state; if not s.get("schwarzmarkt") is Dictionary: s.schwarzmarkt = {}
	var f: Dictionary = s.schwarzmarkt
	if not (f.get("nacht") is int or f.get("nacht") is float): f.nacht = -1
	if not f.get("waren") is Array: f.waren = []
	if not (f.get("gekauft") is int or f.get("gekauft") is float): f.gekauft = 0
	return f
static func stunde() -> float: return fposmod(float(_g().state.get("hour", 15.0)), 24.0)
static func ist_nacht(h := -1.0) -> bool: var x := stunde() if h < 0.0 else fposmod(h, 24.0); return x >= 21.0 or x < 5.0
## Die Nacht vom 3. auf den 4. ist Nacht 3
static func nacht() -> int: return Zul.tag() - (1 if stunde() < 12.0 else 0)

# ================================================================ Was liegt heute da?
static func liste() -> Array:
	var f := fach(); if int(f.nacht) != nacht(): f.nacht = nacht(); f.waren = _neu(int(f.nacht))
	f.waren = (f.waren as Array).filter(_heil); return f.waren
static func _heil(w: Variant) -> bool:
	if not w is Dictionary or not (w.get("preis") is float or w.get("preis") is int) or int(w.preis) <= 0 or not w.has("id") or int(w.get("n", 1)) <= 0: return false
	match str(w.get("art", "")):
		"teil": return not W.teil(str(w.get("teil", ""))).is_empty() and _g().state.get("bikes", {}).has(w.get("bike"))
		"boeller": return int(w.get("stufe", 0)) in [1, 2, 3]
	return false
static func ware(id: String) -> Dictionary:
	for w: Dictionary in liste(): if str(w.id) == id: return w
	return {}
static func ohne_zulassung(p: Dictionary, bike: String) -> bool: return Zul.regel(p, W.serie(bike)) != "frei"
static func _hat(bike: String, id: String) -> bool: var e := _gruppe("economy"); return e.besitzt(id, bike) if e else (_g().state.get("owned", {}).get(bike, {}) as Dictionary).has(id)
static func _neu(t: int) -> Array:
	var r := RandomNumberGenerator.new(); r.seed = hash("najib%d" % t); var o := []; var g := _g()
	for s: int in [1, 2, 3]: o.append({id = "b%d" % s, art = "boeller", stufe = s, stk = KNALL[s][1], n = KNALL[s][2], preis = int(KNALL[s][0])})
	# Teile ohne Zulassung, zuerst fuer das Moped, mit dem man da ist. Zwei kleine, dann was Groesseres
	var da: Array = (g.state.get("bikes", {}) as Dictionary).keys(); da.sort(); var ich := str(g.state.get("current", "")); if da.is_empty(): return o
	var alle: Array = W.teile(); var gesehen := {}; var plaetze := {}
	for i in TEILE:
		var bike: String = ich if ich in da and (i < 2 or r.randf() < .6) else str(da[r.randi() % da.size()]); var hoch := 160 if i < 2 else 900
		var l := alle.filter(func(p: Dictionary) -> bool: return int(p.get("price", 0)) >= 25 and int(p.price) <= hoch and W.passt(p, bike) and not gesehen.has(p.id) and int(plaetze.get(bike + str(p.slot), 0)) < 1 and ohne_zulassung(p, bike) and not _hat(bike, str(p.id)))
		if l.is_empty(): continue
		var p: Dictionary = l[r.randi() % l.size()]; gesehen[p.id] = true; plaetze[bike + str(p.slot)] = 1
		var neu := int(p.price); o.append({id = "t%d_%d" % [t, i], art = "teil", teil = p.id, bike = bike, neu = neu, n = 1, preis = mini(neu - 1, W.rund(float(neu) * r.randf_range(.78, .90)))})
	return o

static func name_von(w: Dictionary) -> String: return ["", "Kracher", "Dicker Böller", "50-g-Böller"][int(w.stufe)] if str(w.art) == "boeller" else str(W.teil(str(w.teil)).get("name", "Teil"))
static func satz_von(w: Dictionary) -> String:
	if str(w.art) == "boeller": return STUECK[int(w.stufe)]
	return "%s für %s, ohne Zulassung." % [W.slot_name(str(W.teil(str(w.teil)).get("slot", ""))), W.moped_name(str(w.bike))]

# ================================================================ Kaufen
static func geht(w: Dictionary) -> String:
	if w.is_empty(): return "Das ist schon weg."
	if not ist_nacht(): return "Najib packt gerade zusammen."
	var geld := int(_g().state.get("money", 0)); if geld < int(w.preis): return "Dir fehlen %s." % W.geld(int(w.preis) - geld)
	if str(w.art) == "teil" and _hat(str(w.bike), str(w.teil)): return "Das hast du schon."
	return ""
static func kaufen(id: String) -> bool:
	var w := ware(id); grund = geht(w); if grund != "": return false
	var e := _gruppe("economy"); var g := _g(); if e == null or not e.bezahle(int(w.preis), name_von(w), "schwarzmarkt"): grund = "Dafür reicht dein Geld nicht."; return false
	if str(w.art) == "boeller": (load("res://scripts/shop/boeller.gd") as GDScript).hole().geben(int(w.stufe), int(w.stk))
	else:
		if not g.state.get("owned") is Dictionary: g.state.owned = {}
		if not g.state.owned.get(w.bike) is Dictionary: g.state.owned[w.bike] = {}
		g.state.owned[w.bike][w.teil] = true; (load("res://scripts/bike/verschleiss.gd") as GDScript).vergiss(w.bike, w.teil)
	var f := fach(); f.gekauft = int(f.gekauft) + 1; w.n = int(w.get("n", 1)) - 1; if int(w.n) <= 0: (f.waren as Array).erase(w)
	g.save(); return true
