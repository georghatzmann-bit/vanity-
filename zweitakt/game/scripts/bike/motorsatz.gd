extends RefCounted
## MOTORSATZ. Was im Motor zwingend zusammengehoert: Kolben und Kopf muessen das Mass vom Zylinder haben, ein langer Hub braucht seine Welle.
##
## DATEN (data/parts.json, keine Sonderfaelle im Code):
##   Zylinder   mass = {kolben: 45, kopf: 45, hub: 48}   Bohrung und Hub in mm. Fehlt ein Mass, gilt das vom Serienmotor. Ein Wort statt einer Zahl ("S51-Motor 70") = ganzer Motor mit eigenen Teilen
##              satz = ["kolben", "kopf"]                 kommt in echt als Satz: diese Teile liegen dabei und kosten nichts extra
##   Teile      groessen = {mass: "kolben", preis: 39, name: "Kolben"}   gibt es in jeder Groesse, die ein passender Zylinder braucht (name = so heisst das Serienteil in fremder Groesse)
##              passt_alle = true                         Langhub-Wellen: passen unter jeden Zylinder (Distanzplatte liegt bei)
## erweitere(katalog) macht daraus beim Laden echte Teile mit eigener id: kol_sport + 45 mm = "kol_sport_45" (groesse_von = "kol_sport", mass = {kolben: 45}).
## Die id ohne Zusatz ist immer das Serienmass vom Moped. Dadurch kennen Regal, Bestellung, Spielstand, Kunden und Netz nur ganz normale Teile.
##
## fehlt(cfg)         alles, was diesem Moped zum Fahren fehlt: [Teil, ...]. Motor.missing(cfg, id) fragt hier mit nach
## fuer(id, cfg)      dasselbe Teil in der Groesse, die der Zylinder in cfg braucht ("kol_sport" -> "kol_sport_45")
## grund(id)          andersherum: "kol_sport_45" -> "kol_sport"
## passt(id, cfg)     hat das Teil das Mass vom Zylinder?
## baustelle(cfg)     bewusst unfertig eingebaut (conf.baustelle) und es fehlt noch etwas: springt nicht an, steht in der Garage
const PLATZ := {kolben = "kolben", kopf = "kopf", hub = "kurbelwelle"}
const WORT := {kolben = "Kolben", kopf = "Kopf", hub = "Kurbelwelle"}
static var _teil := {}; static var _serie := {}; static var _gr := {}                    ## id -> Teil; Moped -> Serienteile; Grund-id -> {Masswort: id}

static func erweitere(kat: Dictionary) -> void:
	var l: Array = kat.get("parts", []); if l.is_empty(): return
	_teil = {}; _serie = {}; _gr = {}; for b: String in kat.get("bikes", {}): _serie[b] = kat.bikes[b].get("stock", {})
	var zyl := l.filter(func(p: Dictionary) -> bool: return p.slot == "zylinder" and p.get("mass") is Dictionary); var neu := []; var da := l.any(func(p: Dictionary) -> bool: return p.has("groesse_von"))
	var stufe := {}; for p: Dictionary in l: stufe[p.id] = [p.slot, int(p.get("level", 0))]
	if not da: for p: Dictionary in l: if p.get("groessen") is Dictionary: neu.append_array(_groessen(p, zyl.filter(func(z: Dictionary) -> bool: return not (z.get("needs", []) as Array).any(func(n: String) -> bool: return stufe.has(n) and stufe[n][0] == p.slot and stufe[n][1] > int(p.level)))))          # verlangt der Zylinder eine staerkere Welle, gibt es die schwache in seiner Groesse gar nicht
	l.append_array(neu)
	for p: Dictionary in l:
		_teil[p.id] = p
		if p.has("groesse_von"):
			if not _gr.has(p.groesse_von): _gr[p.groesse_von] = {}
			_gr[p.groesse_von][wort(p.mass.values()[0])] = str(p.id)
static func _groessen(p: Dictionary, zyl: Array) -> Array:
	var o := []; var g: Dictionary = p.groessen; var m := str(g.mass); var je := {}                            # Mass -> [Mopeds, liegt dabei?]
	for z: Dictionary in zyl:
		if not z.mass.has(m): continue
		var b := (z.fits as Array).filter(func(x: String) -> bool: return x in p.fits); if b.is_empty(): continue
		var w := wort(z.mass[m]); if not je.has(w): je[w] = [[], false, z.mass[m]]
		for x: String in b: if not x in je[w][0]: je[w][0].append(x)
		if m in z.get("satz", []): je[w][1] = true
	for w: String in je:
		var t := p.duplicate(true); t.erase("groessen"); var serie: bool = g.has("name") and float(p.get("price", 0)) == 0.0; t.id = "%s_%s" % [p.id, w.to_lower().replace(",", "").replace(" ", "_").replace("-", "_")]
		t.groesse_von = str(p.id); t.mass = {m: je[w][2]}; t.fits = je[w][0]; t.price = 0 if serie and je[w][1] else int(g.preis)
		t.name = ("%s, %s" if je[w][2] is String else "%s %s") % [str(g.get("name", p.name)), je[w][2] if je[w][2] is String else mass_wort(je[w][2])]
		if serie: t.desc = _text(m, je[w][2], je[w][1])
		o.append(t)
	return o
static func _text(m: String, w: Variant, dabei: bool) -> String:
	if m == "kolben": return "Kommt mit dem Satz: Ringe und Bolzen sind drin." if dabei else "Passt in jeden Zylinder mit %s. Ringe und Bolzen sind dabei." % mass_wort(w)
	return "Kommt mit dem Satz: Dichtung und Schrauben sind drin." if dabei else "Passt auf jeden Zylinder mit %s. Dichtung und Schrauben sind dabei." % mass_wort(w)
## 45.0 -> "45", 63.5 -> "63,5", "S51-Motor 70" bleibt
static func wort(x: Variant) -> String: return str(x) if x is String else ("%d" % int(x) if is_equal_approx(float(x), roundf(float(x))) else ("%.1f" % float(x)).replace(".", ","))
static func mass_wort(x: Variant) -> String: return "für den " + str(x) if x is String else wort(x) + "\u00a0mm"

static func teil(id: String) -> Dictionary:
	if _teil.is_empty():
		var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game"); var k: Dictionary = g.catalog if g and not (g.catalog as Dictionary).is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json")); erweitere(k)
	return _teil.get(id, {})
static func grund(id: String) -> String: return str(teil(id).get("groesse_von", id))
static func ist_groesse(id: String) -> bool: return teil(id).has("groesse_von")
static func _drin(cfg: Dictionary, slot: String) -> String: teil(""); return str(cfg.get("parts", {}).get(slot, _serie.get(str(cfg.get("bike", "s51")), {}).get(slot, "")))
static func zylinder(cfg: Dictionary) -> Dictionary: return teil(_drin(cfg, "zylinder"))
static func _will(z: Dictionary, m: String) -> String: var x: Variant = z.get("mass", {}).get(m); return "" if x == null else wort(x)
static func _mass_von(p: Dictionary) -> String: return wort(p.mass.values()[0]) if p.has("groesse_von") else ""
static func _dim(slot: String) -> String: var k: Variant = PLATZ.find_key(slot); return "" if k == null else str(k)
## Kolben, Kopf und Welle gegen den Zylinder z halten. Alles andere passt immer
static func _passt(p: Dictionary, z: Dictionary) -> bool:
	var m := _dim(str(p.get("slot", ""))); if m == "" or p.get("passt_alle", false): return true
	return _mass_von(p) == _will(z, m)
static func passt(id: String, cfg: Dictionary) -> bool: return _passt(teil(id), zylinder(cfg))
static func fuer(id: String, cfg: Dictionary, z := {}) -> String:
	var p := teil(id); var m := _dim(str(p.get("slot", ""))); if m == "" or p.get("passt_alle", false): return id
	var w := _will(z if not z.is_empty() else zylinder(cfg), m); var g := grund(id); if w == "": return g
	var n := str(_gr.get(g, {}).get(w, "")); return n if n != "" and str(cfg.get("bike", "s51")) in (teil(n).fits as Array) else id
## Teile, die genau dieser Zylinder verlangt und die in cfg noch nicht stecken: jeweils das einfachste, das passt
static func zum_zylinder(cfg: Dictionary, z: Dictionary) -> Array:
	var o := []; var bike := str(cfg.get("bike", "s51"))
	for m: String in PLATZ:
		var s := str(PLATZ[m]); var st := str(_serie.get(bike, {}).get(s, "")); if st == "": continue
		if _passt(teil(_drin(cfg, s)), z): continue
		var n := fuer(st, {bike = bike}, z); if _passt(teil(n), z): o.append(teil(n)); continue
		var best := {}; for g: String in _gr:                                                                       # Serienwelle gibt es nicht mit langem Hub: die billigste, die es damit gibt
			var x := teil(str(_gr[g].get(_will(z, m), ""))); if x.is_empty() or x.slot != s or not bike in x.fits: continue
			if best.is_empty() or float(x.price) < float(best.price): best = x
		if not best.is_empty(): o.append(best)
	return o
static func fehlt(cfg: Dictionary) -> Array:
	var o := []; var M: GDScript = load("res://scripts/bike/engine.gd"); var bike := str(cfg.get("bike", "s51")); teil(""); var am: Dictionary = (_serie.get(bike, {}) as Dictionary).duplicate(); am.merge(cfg.get("parts", {}), true)
	for s: String in am: for q: Dictionary in (M.missing(cfg, str(am[s])) if passt(str(am[s]), cfg) else []):          # was gar nicht passt, kommt weg: dessen Wuensche zaehlen nicht
		var i := o.find_custom(func(x: Dictionary) -> bool: return x.slot == q.slot)
		if i < 0: o.append(q)
		elif int(q.get("level", 0)) > int(o[i].get("level", 0)): o[i] = q                                          # zwei wollen dasselbe: das bessere reicht fuer beide
	return o
static func baustelle(cfg: Dictionary) -> Array: return fehlt(cfg) if cfg.get("baustelle", false) else []
## Kolben, Kopf und Welle in cfg auf die Groesse vom Zylinder bringen, dieselbe Sorte (alte Spielstaende, Kunden, Funde). -> {Platz: [alt, neu]}
static func angleichen(cfg: Dictionary) -> Dictionary:
	var o := {}; if not cfg.get("parts") is Dictionary: return o
	var z := zylinder(cfg); if z.is_empty(): return o
	for s: String in PLATZ.values():
		var alt := str(cfg.parts.get(s, "")); if alt == "" or teil(alt).is_empty() or _passt(teil(alt), z): continue
		var n := fuer(alt, cfg, z); if _passt(teil(n), z): cfg.parts[s] = n; o[s] = [alt, n]
	for q: Dictionary in zum_zylinder(cfg, z): if cfg.parts.has(q.slot): o[q.slot] = [str(cfg.parts[q.slot]), str(q.id)]; cfg.parts[q.slot] = str(q.id)
	return o
## Alles, was irgendwo in einem alten Spielstand ein Moped ist (Kunden, Markt)
static func angleichen_alle(x: Variant, tiefe := 0) -> void:
	if tiefe > 6: return
	if x is Array: for y: Variant in x: angleichen_alle(y, tiefe + 1)
	if x is Dictionary: if x.get("parts") is Dictionary and x.get("bike") is String: angleichen(x)
	if x is Dictionary: for y: Variant in x.values(): if y is Dictionary or y is Array: angleichen_alle(y, tiefe + 1)
## Einmal fuer Spielstaende vor 0.2.3: Wer schon einen Zylinder hatte, bekommt die Kolben, Koepfe und Wellen dazu geschenkt. regal = Game.state.owned[bike]
static func schenke(c: Dictionary, regal: Dictionary) -> void:
	var w := angleichen(c); var am: Dictionary = c.parts; var p: Variant = c.get("pannen"); if not p is Dictionary: c.ein_alt = true          # noch nie gefahren: trotzdem nichts mehr einzufahren
	for s: String in w:
		var alt: String = w[s][0]; var neu: String = w[s][1]; if grund(neu) == alt and alt != str(_serie.get(str(c.bike), {}).get(s, "")): regal[alt] = true
		if p is Dictionary: for f: String in ["teile", "weg"]: if p.get(f) is Dictionary and str(p[f].get(s, "")) == alt: p[f][s] = neu           # der Verschleiss vom alten Teil bleibt dran
	var zyl := regal.keys().filter(func(i: Variant) -> bool: return i is String and teil(i).get("slot", "") == "zylinder"); if not am.get("zylinder") in zyl: zyl.append(am.get("zylinder"))
	for i: Variant in regal.keys():
		if not i is String or not str(teil(i).get("slot", "")) in PLATZ.values(): continue
		for zi: Variant in zyl: var n := fuer(i, c, teil(str(zi))); if n != i and teil(n).has("groesse_von"): regal[n] = true
	for zi: Variant in zyl: for q: Dictionary in zum_zylinder(c, teil(str(zi))): if float(q.price) > 0.0: regal[q.id] = true
## "Kolben und Kopf sind schon dabei." oder ""
static func dabei(id: String) -> String:
	var l: Array = (teil(id).get("satz", []) as Array).map(func(m: String) -> String: return WORT.get(m, m)); if l.is_empty(): return ""
	return "%s %s schon dabei." % [" und ".join(l), "ist" if l.size() == 1 else "sind"]
