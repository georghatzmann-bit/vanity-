extends Node
## KARRIERE: Geld fuer Tricks (mit Kombo), Kilometergeld, Meilensteine und die ganze Kauf- und Einbaulogik. Auftraege, Markt, Tagesaufgaben und Kontobuch macht game/scripts/jobs/.
## Finden: get_tree().get_first_node_in_group("economy")
##   TEILE    pruefe(teil, bike := "") -> {ok, grund, fehlt: [{slot, teile: [id, ...]}], preis, besitzt, eingebaut}     fehlt = was vorher eingebaut sein muss
##            kaufen(teil, bike := "") -> bool · einbauen(teil, bike := "") -> bool · serie(slot, bike := "") -> bool (Serienteil zurueck) · preis(teil) -> int · eingebaut(slot, bike) -> teil-id
##            besitzt(teil, bike) -> bool · letzter_grund: String (warum etwas nicht ging)
##   MOPEDS   moped_kaufen(id, farben := {}) -> bool · wechseln(id) -> bool · hat(id) · farbe(bereich, wert, bike := "", kosten := 0) -> bool
##   KOMBO    kombo -> {punkte, faktor, rest 0..1, anzahl, text, laeuft} · Signal kombo_neu(kombo) · Signal kombo_ende(punkte, geld)
##   ZIELE    meilensteine() -> [{id, titel, text, stand, ziel, lohn, fertig}] · Signal meilenstein(m)
##   BONUS    bonus_an(faktor, sekunden, name) z. B. Snack: mehr Trickgeld; bonus -> {faktor, rest, name}
## Preise: rabatt 0..1 je Laden setzt der Aufrufer (kaufen(teil, bike, rabatt)).
signal kombo_neu(k: Dictionary)
signal kombo_ende(punkte: int, geld: int)
signal meilenstein(m: Dictionary)

const Motor := preload("res://scripts/bike/engine.gd")
const W := preload("res://scripts/jobs/wirtschaft.gd")
const U := preload("res://scripts/ui/umbau.gd")
const Satz := preload("res://scripts/bike/motorsatz.gd")
const PUNKT_GELD := 0.008                 ## Euro je Kombopunkt; dazu Obergrenze je Minute, damit niemand mit Donuts reich wird
const MINUTE_MAX := [6.0, 8.0, 11.0, 15.0, 20.0]   ## Euro Trickgeld je Minute, je Ruf-Stufe
const KM_GELD := 1.0                      ## Euro je gefahrenem km (Spritgeld der Fans)
const KOMBO_ZEIT := 4.2                   ## Sekunden bis die Kombo endet
const FAKTOR := [1.0, 1.0, 1.5, 2.0, 2.5, 3.0, 3.5, 4.0, 5.0]   ## nach Anzahl verschiedener Tricks in der Kombo
const NAME := {wheelie = "Wheelie", stoppie = "Stoppie", scrape = "Scrape", backflip = "Backflip", frontflip = "Frontflip", whip = "Whip", drift = "Drift", air = "Sprung", nearmiss = "Knapp vorbei", speed = "Vollgas", smash = "Umgenietet"}
## Meilensteine: Wert aus dem Spielstand -> [Schwelle, Lohn]
const ZIELE := {
	km10 = ["10 km gefahren", "Fahr zusammen 10 km", "km", 10, 15], km50 = ["50 km gefahren", "Fahr zusammen 50 km", "km", 50, 50], km200 = ["200 km gefahren", "Fahr zusammen 200 km", "km", 200, 160],
	wh100 = ["100 m Wheelie", "Fahr zusammen 100 m Wheelie", "wheelie_m", 100, 10], wh1000 = ["1 km Wheelie", "Fahr zusammen 1 km Wheelie", "wheelie_m", 1000, 50], wh10000 = ["10 km Wheelie", "Fahr zusammen 10 km Wheelie", "wheelie_m", 10000, 300],
	flip1 = ["Erster Flip", "Lande deinen ersten Flip", "flips", 1, 20], flip25 = ["25 Flips", "Lande 25 Flips", "flips", 25, 130], top80 = ["80 km/h", "Fahr 80 km/h", "top", 80, 20], top110 = ["110 km/h", "Fahr 110 km/h", "top", 110, 60], top150 = ["150 km/h", "Fahr 150 km/h", "top", 150, 230],
	luft60 = ["Eine Minute in der Luft", "Sei zusammen 60 s in der Luft", "air_s", 60, 60], sturz10 = ["Zehn Stürze", "Stürz zehnmal", "crashes", 10, 10], sturz100 = ["Hundert Stürze", "Stürz hundertmal", "crashes", 100, 40],
	teile5 = ["5 Tuningteile", "Kauf 5 Tuningteile", "teile", 5, 20], teile25 = ["25 Tuningteile", "Kauf 25 Tuningteile", "teile", 25, 100], moped2 = ["Zweites Moped", "Besitz 2 Mopeds", "mopeds", 2, 50], moped5 = ["Fünf Mopeds", "Besitz 5 Mopeds", "mopeds", 5, 250], geld5000 = ["5.000 € gespart", "Hab 5.000 € auf einmal", "geld", 5000, 60]}

var kombo := {punkte = 0, faktor = 1.0, rest = 0.0, anzahl = 0, text = "", laeuft = false}
var bonus := {faktor = 1.0, rest = 0.0, name = ""}
var letzter_grund := ""
var _stand: Variant = null                ## zu welchem Spielstand Kombo, Snack und Kilometer gehoeren
var _arten := {}; var _t := 0.0; var _wh := false; var _minute := 0.0; var _km := 0.0; var _alt := Vector3.INF; var _takt := 0.0; var _idx := {}

func _init() -> void: add_to_group("economy")
func _ready() -> void:
	Events.stunt.connect(_stunt); Events.crash.connect(_sturz); Events.wheelie_live.connect(func(m: float, _s: float, _a: float) -> void: _wh = m > 0.0)
	Events.busted.connect(func(_f: int) -> void: _verlieren()); Events.respawned.connect(func() -> void: _alt = Vector3.INF)

# ------------------------------------------------------------------ Tricks
func _buche(n: int, text: String, art: String) -> void:
	var k := get_tree().get_first_node_in_group("konto")
	if k and k.has_method("buche"): k.buche(n, text, art)
	else: Game.add_money(n)
## Kleine Ausgaben (Snacks, Schnellreise). false + letzter_grund, wenn das Geld nicht reicht
func bezahle(betrag: int, text: String, art := "sonstiges") -> bool:
	if int(Game.state.get("money", 0)) < betrag: return _nein("Dir fehlen %d €." % (betrag - int(Game.state.get("money", 0))))
	if betrag > 0: _buche(-betrag, text, art)
	return true
func _stufe() -> int: var j := get_tree().get_first_node_in_group("jobs"); return clampi(int(j.level) if j else 1, 1, 5)
func _stunt(art: String, punkte: int, text: String) -> void:
	if Game.in_menu or punkte <= 0: return
	var alt: Dictionary = _arten.get(art, {n = 0}); alt.n += 1; _arten[art] = alt; var p := punkte / sqrt(float(alt.n))                 # Wiederholung zaehlt immer weniger
	kombo.anzahl += 1; kombo.punkte += int(roundf(p / 5.0) * 5.0); kombo.faktor = FAKTOR[mini(_arten.size() + (kombo.anzahl - _arten.size()) / 4, FAKTOR.size() - 1)]; kombo.text = text if text != "" else str(NAME.get(art, art)); kombo.laeuft = true; _t = KOMBO_ZEIT; kombo.rest = 1.0; kombo_neu.emit(kombo)
func _sturz(impact: float, _p: Vector3) -> void: if impact > 3.0: _verlieren()
func _verlieren() -> void: if kombo.laeuft: _leer(); kombo_ende.emit(0, 0)
func _leer() -> void: kombo = {punkte = 0, faktor = 1.0, rest = 0.0, anzahl = 0, text = "", laeuft = false}; _arten.clear()
func bonus_an(faktor: float, sekunden: float, name_: String) -> void: bonus = {faktor = faktor, rest = sekunden, name = name_}

func _process(dt: float) -> void:
	if Game.in_menu or Game.state.is_empty() or get_tree().paused: return
	if not is_same(_stand, Game.state): _stand = Game.state; _leer(); bonus = {faktor = 1.0, rest = 0.0, name = ""}; _minute = 0.0; _km = 0.0; _alt = Vector3.INF          # neues Spiel: nichts vom alten mitnehmen
	if bonus.rest > 0.0:
		bonus.rest -= dt; if bonus.rest <= 0.0: bonus = {faktor = 1.0, rest = 0.0, name = ""}
	_minute = maxf(0.0, _minute - dt * MINUTE_MAX[_stufe() - 1] / 60.0)
	if kombo.laeuft:
		var p: Node3D = Game.player; var luft: bool = is_instance_valid(p) and p.get("st") != null and (p.st.airborne or _wh)
		if not luft: _t -= dt
		kombo.rest = clampf(_t / KOMBO_ZEIT, 0, 1)
		if _t <= 0.0:
			var pk := int(kombo.punkte * kombo.faktor); var g := mini(int(pk * PUNKT_GELD * bonus.faktor), maxi(0, int(MINUTE_MAX[_stufe() - 1] - _minute))); _minute += g; _leer(); if g > 0: _buche(g, "Tricks", "tricks")
			Game.state.stats["kombo"] = maxi(int(Game.state.stats.get("kombo", 0)), pk); kombo_ende.emit(pk, g)
	_takt += dt
	if _takt > .5:
		_takt = 0.0; var p: Node3D = Game.player
		if is_instance_valid(p) and p.is_inside_tree():
			if _alt != Vector3.INF and p.global_position.distance_to(_alt) < 40.0: _km += p.global_position.distance_to(_alt) * .001
			_alt = p.global_position
			if _km >= 1.0: _km -= 1.0; _buche(maxi(1, int(roundf(KM_GELD))), "Kilometergeld", "fahrt")
		_ziele()

# ------------------------------------------------------------------ Meilensteine
func _wert(k: String) -> float:
	var s: Dictionary = Game.state
	match k:
		"km": return float(s.get("km", 0.0))
		"mopeds": return float((s.get("bikes", {}) as Dictionary).size())
		"geld": return float(s.get("money", 0))
		"top": var v := float(s.stats.get("top", 0.0)); return v
		"teile": return float((s.get("owned", {}) as Dictionary).values().reduce(func(n: int, d: Dictionary) -> int: return n + d.size(), 0))
	return float(s.get("stats", {}).get(k, 0.0))
func meilensteine() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for id: String in ZIELE: var z: Array = ZIELE[id]; o.append({id = id, titel = z[0], text = z[1], stand = minf(_wert(z[2]), z[3]), ziel = float(z[3]), lohn = int(z[4]), fertig = id in (Game.state.get("ziele", []) as Array)})
	return o
func _ziele() -> void:
	if not Game.state.has("ziele"): Game.state.ziele = []
	for id: String in ZIELE:
		if id in Game.state.ziele: continue
		var z: Array = ZIELE[id]; if _wert(z[2]) < float(z[3]): continue
		Game.state.ziele.append(id); _buche(int(z[4]), "Meilenstein: " + z[0], "ziel"); Events.toast.emit(z[0], "Geschafft. Dafür gibt es %d €." % int(z[4]), "epic"); meilenstein.emit({id = id, titel = z[0], text = z[1], lohn = z[4]}); return

# ------------------------------------------------------------------ Teile
func teil(id: String) -> Dictionary:
	if _idx.is_empty(): for p: Dictionary in Game.catalog.get("parts", []): _idx[p.id] = p
	return _idx.get(id, {})
func _b(bike: String) -> String: return bike if bike != "" else str(Game.state.get("current", "s51"))
func _nein(t: String) -> bool: letzter_grund = t; return false
func hat(id: String) -> bool: return (Game.state.get("bikes", {}) as Dictionary).has(id)
func preis(id: String, rabatt := 0.0) -> int: return int(roundf(float(teil(id).get("price", 0)) * (1.0 - clampf(rabatt, 0.0, .6))))
func eingebaut(slot: String, bike := "") -> String:
	bike = _b(bike); var c: Dictionary = Game.state.bikes.get(bike, {}).get("parts", {}); return str(c.get(slot, Game.catalog.get("bikes", {}).get(bike, {}).get("stock", {}).get(slot, "")))
func ist_serie(id: String, bike := "") -> bool: var p := teil(id); return not p.is_empty() and str(Game.catalog.get("bikes", {}).get(_b(bike), {}).get("stock", {}).get(p.slot, "")) == id
## "Ohne Blinker", "Ohne Spiegel" ...: kostet nichts, muss also niemand kaufen. Abnehmen geht immer
func gratis(id: String, bike := "") -> bool: var p := teil(id); return not p.is_empty() and int(p.get("price", 0)) <= 0 and ((p.get("fits", []) as Array).is_empty() or _b(bike) in p.fits)
func besitzt(id: String, bike := "") -> bool: bike = _b(bike); return ist_serie(id, bike) or gratis(id, bike) or eingebaut(str(teil(id).get("slot", "")), bike) == id or (Game.state.get("owned", {}).get(bike, {}) as Dictionary).has(id)

## Voraussetzungen rechnet das Motor-Modul (ein besseres Teil im selben Slot zaehlt auch)
func _fehlt(p: Dictionary, bike: String) -> Array:
	var o := []; for q: Dictionary in Motor.missing(Game.state.bikes[bike], str(p.get("id", ""))): o.append({slot = q.slot, teile = [q.id]})
	return o
func pruefe(id: String, bike := "") -> Dictionary:
	bike = _b(bike); var p := teil(id); var r := {ok = false, grund = "", fehlt = [], preis = preis(id), besitzt = false, eingebaut = false}
	if p.is_empty() or not hat(bike): r.grund = "Das gibt es nicht."; return r
	r.besitzt = besitzt(id, bike); r.eingebaut = eingebaut(p.slot, bike) == id; var f: Array = p.get("fits", []); r.fehlt = _fehlt(p, bike)
	if not f.is_empty() and not bike in f: r.grund = "Passt nicht an dieses Moped."
	elif not Satz.passt(id, Game.state.bikes[bike]): r.grund = "Passt nicht zu deinem Zylinder."
	elif not r.fehlt.is_empty(): r.grund = "Braucht zuerst: " + ", ".join(r.fehlt.map(func(q: Dictionary) -> String: return " oder ".join(q.teile.slice(0, 2).map(func(t: String) -> String: return str(teil(t).name)))))
	elif not r.besitzt and int(Game.state.money) < r.preis: r.grund = "Dir fehlen %d €." % (r.preis - int(Game.state.money))
	r.ok = r.grund == ""; return r
func kaufen(id: String, bike := "", rabatt := 0.0) -> bool:
	bike = _b(bike); var p := teil(id); if p.is_empty(): return _nein("Das gibt es nicht.")
	if besitzt(id, bike): return _nein("Das Teil hast du schon.")
	var f: Array = p.get("fits", []); if not f.is_empty() and not bike in f: return _nein("Passt nicht an dieses Moped.")
	var k := preis(id, rabatt); if int(Game.state.money) < k: return _nein("Dir fehlen %d €." % (k - int(Game.state.money)))
	_buche(-k, str(p.name), "teile"); if not Game.state.has("owned"): Game.state.owned = {}
	if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	Game.state.owned[bike][id] = true; load("res://scripts/bike/verschleiss.gd").vergiss(bike, id); Game.save(); return true
func einbauen(id: String, bike := "") -> bool:
	bike = _b(bike); var p := teil(id); if not besitzt(id, bike): return _nein("Das Teil hast du noch nicht.")
	if not Satz.passt(id, Game.state.bikes[bike]): return _nein("Passt nicht zu deinem Zylinder.")
	var hab := U.hat(self, bike); var f := _fehlt(p, bike).filter(func(q: Dictionary) -> bool: return p.slot != "zylinder" or not q.slot in Satz.PLATZ.values() or not besitzt(U._nimm(teil(q.teile[0]), Game.state.bikes[bike], hab), bike)); if not f.is_empty(): return _nein(pruefe(id, bike).grund)          # was schon im Regal liegt, kommt gleich mit hinein (_abhaengige)
	var alt := eingebaut(p.slot, bike); if alt != id and alt != "" and not ist_serie(alt, bike): if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	if alt != id and alt != "" and not ist_serie(alt, bike) and not gratis(alt, bike): Game.state.owned[bike][alt] = true                                         # ausgebaut = liegt im Regal
	Game.state.bikes[bike].parts[p.slot] = id; _abhaengige(bike); _melde(bike); return true
func serie(slot: String, bike := "") -> bool: bike = _b(bike); var s := str(Game.catalog.bikes.get(bike, {}).get("stock", {}).get(slot, "")); return einbauen(s, bike) if s != "" else _nein("Kein Serienteil bekannt.")
## Faellt eine Voraussetzung weg, gehen die abhaengigen Teile zurueck auf Serie (und bleiben im Regal)
func _abhaengige(bike: String) -> void:
	var c: Dictionary = Game.state.bikes[bike]; if c.get("baustelle", false) and not Satz.fehlt(c).is_empty(): return          # bewusst unfertig: bleibt so, bis alles da ist oder "Zurueck auf Original"
	c.erase("baustelle"); if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
	for lauf in 4:
		var neu := false
		for q: Dictionary in Satz.zum_zylinder(c, Satz.zylinder(c)):                                             # Kolben, Kopf und Welle in der richtigen Groesse aus dem Regal
			var e: String = U._nimm(q, c, U.hat(self, bike)); var weg := str(c.parts.get(q.slot, "")); if not besitzt(e, bike) or e == weg: continue
			if weg != "" and not ist_serie(weg, bike) and not gratis(weg, bike): Game.state.owned[bike][weg] = true
			c.parts[q.slot] = e; neu = true
		for s: String in (Game.state.bikes[bike].parts as Dictionary).keys():
			var id := str(Game.state.bikes[bike].parts[s]); if ist_serie(id, bike) or _fehlt(teil(id), bike).is_empty(): continue
			var st := str(Game.catalog.bikes.get(bike, {}).get("stock", {}).get(s, "")); if st == "" or st == id: continue
			if not Game.state.owned.has(bike): Game.state.owned[bike] = {}
			Game.state.owned[bike][id] = true; Game.state.bikes[bike].parts[s] = st; neu = true; Events.toast.emit("Ausgebaut: %s" % teil(id).get("name", id), "Ohne das andere Teil geht es nicht. Es liegt jetzt in deinem Regal.", "info")
		if not neu: return
func _melde(bike: String) -> void: Game.save(); if bike == str(Game.state.current): Events.bike_config_changed.emit()

# ------------------------------------------------------------------ Mopeds und Farbe
func moped_kaufen(id: String, farben := {}, preis_ := -1) -> bool:
	var m: Dictionary = Game.catalog.get("bikes", {}).get(id, {}); if m.is_empty(): return _nein("Das Moped gibt es nicht.")
	if hat(id): return _nein("Das Moped hast du schon.")
	if not Game.kaufbar(id): return _nein("Das gibt es nur, wenn du alleine spielst.")
	var k := preis_ if preis_ >= 0 else int(W.moped_neu(id)); if int(Game.state.money) < k: return _nein("Dir fehlen %d €." % (k - int(Game.state.money)))
	if k > 0: _buche(-k, str(m.name), "moped")
	var c: Dictionary = Game.stock_config(id); (c.colors as Dictionary).merge(farben, true); Game.state.bikes[id] = c; if not Game.state.has("owned"): Game.state.owned = {}
	if not Game.state.owned.has(id): Game.state.owned[id] = {}
	if ResourceLoader.exists("res://scripts/law/zulassung.gd"): load("res://scripts/law/zulassung.gd").status(id)
	Game.save(); return true
func wechseln(id: String) -> bool:
	if not hat(id): return _nein("Das Moped hast du nicht.")
	if str(Game.state.current) == id: return true
	if (load("res://scripts/law/verwahrung.gd") as GDScript).da(id): return _nein("Das steht noch bei der Polizei. Im Handy kannst du es auslösen.")
	Game.state.current = id; Game.save(); Events.bike_config_changed.emit(); return true
func farbe(bereich: String, wert: String, bike := "", kosten := 0) -> bool:
	bike = _b(bike); if kosten > 0 and int(Game.state.money) < kosten: return _nein("Dir fehlen %d €." % (kosten - int(Game.state.money)))
	if kosten > 0: _buche(-kosten, "Lackierung", "lack")
	Game.state.bikes[bike].colors[bereich] = wert; _melde(bike); return true
