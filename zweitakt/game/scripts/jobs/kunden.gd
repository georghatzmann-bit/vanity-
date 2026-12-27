extends Node
## Kundenauftraege in der eigenen Werkstatt.
##   orders() -> Array[Dictionary]     {id, name, info, typ (leistung|look|reparatur), titel, text, bike, moped_name, lohn, budget, rest, status (offen|an), frist (Tage), ziele: [{text, ok, ist}], pruefungen}
##   annehmen(id) -> bool · ablehnen(id)
##   moped(id) -> Dictionary            Konfiguration des Kundenmopeds {bike, parts, colors} – direkt in bike_visual/Pruefstand steckbar (Kopie)
##   einbauen(id, part_id, quelle = "neu"|"lager") -> bool     "neu" zahlt das Kundenbudget (reicht es nicht: dein Geld), "lager" nimmt dein eigenes Teil
##   ausbauen(id, slot) -> bool         zurueck auf Serie, Geld kommt zurueck (nicht bei Reparaturen)
##   lackieren(id, bereich, "#rrggbb") -> bool
##   Reparatur: verdacht(id) -> [{slot, name, preis, geprueft}] · pruefen(id, slot) -> String · tauschen(id, slot) -> bool
##   check(id) -> {ok, punkte: [{text, ok, ist}], text}      deliver(id) -> bool (zahlt aus) · meldung = Grund, wenn etwas false liefert
const W := preload("res://scripts/jobs/wirtschaft.gd")
const T := preload("res://scripts/jobs/kunden_texte.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Satz := preload("res://scripts/bike/motorsatz.gd")
const FARBE := {rot = "Rot", orange = "Orange", gelb = "Gelb", gruen = "Grün", blau = "Blau", lila = "Lila", rosa = "Rosa", weiss = "Weiß", grau = "Grau", schwarz = "Schwarz", braun = "Braun"}
const ZIEL := {ps = ["mindestens %s PS", "PS", 1], vmax = ["mindestens %s km/h Spitze", "km/h", 0], wheelie = ["Wheelie-Zug mindestens %s von 100", "von 100", 0], bremsweg50 = ["Bremsweg aus 50 km/h höchstens %s m", "m", 1], gelaende_n = ["Gelände-Wert mindestens %s von 100", "von 100", 0]}
const LACK_PREIS := 15
var j: Node
var meldung := ""

func fach() -> Dictionary: return j.fach("kunden", {liste = [], tag = 0, nr = 0})
func plaetze() -> int: return 3 + (j.betrieb.kunden_plus() if j.betrieb else 0)
func neu_laden() -> void: _uhr = 1.0
func neuer_tag(_a: float) -> void:
	var f := fach(); f.liste = (f.liste as Array).filter(func(o: Dictionary): return o.status == "an" or int(o.tag) + 1 >= j.tag); f.tag = 0; _uhr = 1.0

## Neue Kunden kommen nacheinander herein (je Rechnen ein paar Leistungskurven) -> kein Ruckler beim Fahren. orders() holt den Rest sofort.
var _uhr := 1.0; var _versuch := 0; var _an_tag := 0
func takt(dt: float, _p: Node3D) -> void:
	_uhr -= dt
	if _uhr <= 0.0: _uhr = .5; _einer()
func _auffuellen() -> void: while _einer(): pass
func _einer() -> bool:
	var f := fach(); if int(f.tag) == j.tag: return false
	if _an_tag != j.tag: _an_tag = j.tag; _versuch = 0
	if (f.liste as Array).size() >= plaetze() or _versuch >= 14: f.tag = j.tag; _versuch = 0; j.melden(); return false
	var arten := ["reparatur", "leistung", "look", "leistung", "reparatur", "look"]; var r := RandomNumberGenerator.new(); r.seed = hash("kunde%d/%d/%d" % [j.tag, int(f.nr), _versuch])
	var o := neu(arten[(_versuch + int(f.nr)) % arten.size()], r); _versuch += 1
	if o.is_empty() or (f.liste as Array).any(func(q: Dictionary): return q.titel == o.titel): return true
	f.nr = int(f.nr) + 1; o.id = "K%d" % int(f.nr); f.liste.append(o); return true

# ------------------------------------------------------------------ Auftraege erzeugen
func neu(typ: String, r: RandomNumberGenerator) -> Dictionary:
	var bikes := W.mopeds(); if bikes.is_empty(): return {}
	var bike: String = bikes[r.randi() % bikes.size()]; var c := Game.stock_config(bike)
	c.colors.lack = ["#7a1f1c", "#1d4f7a", "#2f5d3a", "#c9c4b4", "#d08a2a", "#3b3f45", "#8a2f4a"][r.randi() % 7]
	match typ:
		"leistung": return _leistung(bike, c, r)
		"look": return _look(bike, c, r)
		_: return _reparatur(bike, c, r)

func _bau(wer: String, typ: String, titel: String, text: String, c: Dictionary) -> Dictionary:
	return {id = "", wer = wer, typ = typ, titel = titel.replace("{m}", W.moped_name(c.bike)), text = text.replace("{m}", W.moped_name(c.bike)), moped = c, status = "offen", tag = j.tag, ziele = [], gezahlt = {}, geprueft = [], fehler = 0, anfang = c.parts.duplicate()}

static func wert(c: Dictionary, k: String) -> float:
	match k:
		"ps": var m := 0.0; for q: Vector3 in Dyno.curve(c): m = maxf(m, q.y)
		"vmax": return roundf(Dyno.vmax(Motor.params(c)) * 3.6)
		"wheelie", "gelaende_n": return roundf(float(Dyno.stats(c).get(k, 0.0)) * 100.0)
		"bremsweg50": return float(Dyno.stats(c).get(k, 99.0))
	var ps := 0.0; for q: Vector3 in Dyno.curve(c): ps = maxf(ps, q.y)
	return snappedf(ps, .1)

func _kandidaten(slot: String, bike: String, stufe: int) -> Array:
	return W.teile().filter(func(p: Dictionary): return p.slot == slot and int(p.get("price", 0)) > 0 and int(p.get("level", 1)) <= stufe and W.passt(p, bike))

## Erst einen erreichbaren Umbau wuerfeln, dann alles Ueberfluessige wieder ausbauen -> Ziel ist sicher machbar und das Budget ehrlich.
func _leistung(bike: String, c: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var keys := ["ps", "ps", "vmax", "wheelie", "bremse", "gelaende"]; var k: String = keys[r.randi() % keys.size()]; var stat: String = {bremse = "bremsweg50", gelaende = "gelaende_n"}.get(k, k); var klein := stat == "bremsweg50"
	var slots: Array = {ps = ["zylinder", "vergaser", "auspuff", "kruemmer", "luftfilter", "zuendung", "kolben", "kurbelwelle"], vmax = ["zylinder", "vergaser", "auspuff", "zuendung", "ritzel", "luftfilter", "lenker", "kolben"], wheelie = ["zylinder", "ritzel", "auspuff", "kupplung", "getriebe", "vergaser"],
		bremse = ["bremsen", "reifen", "gabel"], gelaende = ["reifen", "gabel", "daempfer"]}[k]
	var alt := wert(c, stat); var deckel: float = [420, 750, 1500, 3000, 6000][j.level - 1]; var stufe := mini(j.level + 1, 5)
	for v in 9:
		var b := c.duplicate(true); var neu_: Array = []
		for s: String in slots:
			if r.randf() > .62: continue
			var l := _kandidaten(s, bike, stufe); if l.is_empty(): continue
			_rein(b, l[r.randi() % l.size()].id, neu_)
		if neu_.is_empty(): continue
		var w := wert(b, stat); var gut := w < alt * .86 if klein else w > alt * (1.12 if k == "vmax" else 1.22) + (6.0 if stat in ["wheelie", "gelaende_n"] else 0.0)
		if not gut: continue
		var ziel := ceilf(w * 1.03 * 2.0) / 2.0 if klein else (floorf(w * .96 * 2.0) / 2.0 if k == "ps" else floorf(w * .97))
		var alle := neu_.duplicate(); alle.sort_custom(func(a: String, e: String): return W.teil_neu(a) > W.teil_neu(e))
		for id: String in alle:                                      # sparen, solange das Ziel haelt
			var p := W.teil(id); var t := b.duplicate(true); t.parts[p.slot] = c.parts.get(p.slot, "")
			var mit_: Array = [id] if p.slot != "zylinder" else neu_.filter(func(q: String): return q == id or W.teil(q).slot in Satz.PLATZ.values()); for q: String in mit_: t.parts[W.teil(q).slot] = c.parts.get(W.teil(q).slot, "")          # Zylinder raus: Kolben, Kopf und Welle dazu auch
			if neu_.any(func(q: String): return not q in mit_ and not Motor.missing(t, q).is_empty()) or not Satz.zum_zylinder(t, Satz.zylinder(t)).is_empty(): continue
			var x := wert(t, stat); if (x <= ziel) if klein else (x >= ziel): b = t; for q: String in mit_: neu_.erase(q)
		var kosten := 0.0; for id: String in neu_: kosten += W.teil_neu(id)
		if kosten > deckel or kosten < 25.0: continue
		neu_ = _reihenfolge(c, neu_); if neu_.is_empty(): continue
		var tx: Array = T.WUNSCH[k][r.randi() % T.WUNSCH[k].size()]; var zt := W.komma(ziel, 1 if fmod(ziel, 1.0) > .01 else 0); var o := _bau(tx[0], "leistung", str(tx[1]).replace("{z}", zt), str(tx[2]).replace("{z}", zt), c)
		o.ziele = [{art = "stat", key = stat, wert = ziel}]; o.budget = W.rund(ceilf((kosten * 1.05 + 12.0) / 10.0) * 10.0, 10); o.rest = o.budget; o.lohn = W.rund(W.rate(j.level) * (1.85 + .28 * neu_.size())); o.loesung = neu_; return o
	return {}
## So sortieren, dass jedes Teil beim Einbau schon alles vorfindet, was es braucht (leer = geht nicht)
func _reihenfolge(c: Dictionary, teile: Array) -> Array:
	var b := c.duplicate(true); var rest := teile.duplicate(); var aus := []
	while not rest.is_empty():
		var id := ""; for q: String in rest: if Motor.missing(b, q).is_empty(): id = q; break
		if id == "": return []
		rest.erase(id); aus.append(id); b.parts[W.teil(id).slot] = id
	return aus

func _rein(b: Dictionary, id: String, liste: Array, tiefe := 0) -> void:
	if not Satz.ist_groesse(id): id = Satz.fuer(id, b)
	var p := W.teil(id); if p.is_empty() or tiefe > 4: return
	var alt: String = str(b.parts.get(p.slot, "")); liste.erase(alt); b.parts[p.slot] = id; if not id in liste: liste.append(id)
	var w: Dictionary = Satz.angleichen(b); for s: String in w: liste.erase(w[s][0]); if not w[s][1] in liste: liste.append(w[s][1])
	for q: Dictionary in Motor.missing(b, id): if W.passt(q, b.bike): _rein(b, q.id, liste, tiefe + 1)

func _gibt(bike: String, slot: String, vis: Array) -> Array:
	return W.teile().filter(func(p: Dictionary): return p.slot == slot and str(p.get("visual", "")) in vis and W.passt(p, bike))

func _look(bike: String, c: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var l := T.LOOK.duplicate(); var st: int = mini(j.level + 2, 5)
	for v in 14:
		var t: Dictionary = l[r.randi() % l.size()]; var o := _bau(t.wer, "look", t.titel, t.text, c); var kosten := 0.0
		if t.get("original", false):                                 # kommt verbastelt an
			var ser := W.serie(bike); var n := 0; var sl := ["lenker", "kotfluegel", "spiegel", "auspuff", "reifen", "scheinwerfer", "sitzbank", "felgen"]
			for s: String in sl:
				var k := _kandidaten(s, bike, 5); if not ser.has(s) or k.is_empty() or n >= 4 or r.randf() < .35: continue
				c.parts[s] = k[r.randi() % k.size()].id; n += 1; kosten += W.ersatz(s); o.ziele.append({art = "teil", slot = s, teil = ser[s]})
			if n < 2: continue
			o.anfang = c.parts.duplicate()
		else:
			for b: Array in t.b:
				if b[0] == "farbe":
					if farbton(Color(str(c.colors.get(b[1], "#777777")))) in b[2]: c.colors[b[1]] = "#8b8d90" if not "grau" in b[2] else "#7a1f1c"
					o.ziele.append({art = "farbe", key = b[1], ton = b[2]}); kosten += LACK_PREIS; continue
				var q := _gibt(bike, b[0], b[1]).filter(func(p: Dictionary): return int(p.get("level", 1)) <= st)
				if q.is_empty(): continue
				var billig: Dictionary = q[0]; for p: Dictionary in q: if float(p.get("price", 0)) < float(billig.get("price", 0)): billig = p
				if str(c.parts.get(b[0], "")) == billig.id and b[1].size() == 1:
					var weg := _kandidaten(b[0], bike, 3).filter(func(p: Dictionary): return not str(p.get("visual", "")) in b[1]); if weg.is_empty(): continue
					c.parts[b[0]] = weg[r.randi() % weg.size()].id; o.anfang = c.parts.duplicate(); kosten += W.ersatz(b[0])
				var nb: float = 0.0; for e: Dictionary in Motor.missing(c, billig.id): nb += float(e.get("price", 0))
				o.ziele.append({art = "bild", slot = b[0], bilder = b[1]}); kosten += float(billig.get("price", 0)) + nb
			if o.ziele.size() < 2: continue
		if kosten > [420, 800, 1600, 3000, 6000][j.level - 1]: continue
		o.budget = W.rund(ceilf((kosten * 1.05 + 12.0) / 10.0) * 10.0, 10); o.rest = o.budget; o.lohn = W.rund(W.rate(j.level) * (1.5 + .23 * o.ziele.size())); return o
	return {}

func _reparatur(bike: String, c: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var ser := W.serie(bike); var l := T.FEHLER.filter(func(q: Dictionary): return ser.has(q.slot)); if l.is_empty(): return {}
	var q: Dictionary = l[r.randi() % l.size()]; var o := _bau(q.wer, "reparatur", q.titel, q.text, c)
	var v: Array = [q.slot]; for s: String in q.falsch: if ser.has(s): v.append(s)
	for i in v.size(): var k := r.randi_range(i, v.size() - 1); var t: String = v[i]; v[i] = v[k]; v[k] = t
	o.verdacht = v; o.defekt = q.slot; o.ziele = [{art = "defekt"}]; o.budget = W.rund(W.ersatz(q.slot) * 1.25 + 12.0, 5); o.rest = o.budget; o.lohn = W.rund(W.rate(j.level) * 1.9); return o

# ------------------------------------------------------------------ Lesen
func _hol(id: String) -> Dictionary:
	for o: Dictionary in fach().liste: if o.id == id: return o
	return {}
func orders() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	_auffuellen()
	for o: Dictionary in fach().liste:
		var p: Array = T.LEUTE.get(o.wer, ["Kunde", ""]); var c := check(o.id)
		out.append({id = o.id, name = p[0], info = p[1], typ = o.typ, titel = o.titel, text = o.text, bike = o.moped.bike, moped_name = W.moped_name(o.moped.bike), lohn = int(o.lohn), budget = int(o.budget), rest = int(o.rest), status = o.status, frist = maxi(0, int(o.tag) + 1 - j.tag), ziele = c.punkte, ok = c.ok, pruefungen = o.geprueft.size(), symbol = {leistung = "blitz", look = "stern", reparatur = "schluessel"}[o.typ]})
	return out
func moped(id: String) -> Dictionary: return (_hol(id).get("moped", {}) as Dictionary).duplicate(true)
func eingebaut(id: String) -> Array: return (_hol(id).get("gezahlt", {}) as Dictionary).keys()

static func farbton(c: Color) -> String:
	if c.v < .20: return "schwarz"
	if c.s < .14: return "weiss" if c.v > .78 else "grau"
	var h := c.h * 360.0
	if (h > 12.0 and h < 45.0) and c.v < .52: return "braun"
	if h < 14.0 or h >= 345.0: return "rosa" if c.s < .5 and c.v > .75 else "rot"
	if h < 42.0: return "orange"
	if h < 68.0: return "gelb"
	if h < 170.0: return "gruen"
	if h < 252.0: return "blau"
	if h < 300.0: return "lila"
	return "rosa"

func check(id: String) -> Dictionary:
	var o := _hol(id); if o.is_empty(): return {ok = false, punkte = [], text = "Diesen Auftrag gibt es nicht mehr."}
	var p := []; var c: Dictionary = o.moped; var alles := true
	for q: Dictionary in o.ziele:
		var ok := false; var text := ""; var ist := ""
		match str(q.art):
			"stat":
				var z: Array = ZIEL[q.key]; var v := wert(c, q.key); ok = v <= float(q.wert) + .001 if q.key == "bremsweg50" else v >= float(q.wert) - .001
				text = str(z[0]) % W.komma(float(q.wert), 1 if fmod(float(q.wert), 1.0) > .01 else 0); ist = "jetzt %s %s" % [W.komma(v, int(z[2])), z[1]]
			"farbe": var t := farbton(Color(str(c.colors.get(q.key, "#777777")))); ok = t in q.ton; text = "%s in %s" % [{lack = "Lack", lack2 = "Zweitfarbe", felge = "Felgen", sitz = "Sitz"}.get(q.key, q.key), " oder ".join((q.ton as Array).map(func(x: String): return FARBE.get(x, x)))]; ist = "jetzt " + str(FARBE.get(t, t))
			"bild": var v := str(W.teil(str(c.parts.get(q.slot, ""))).get("visual", "stock")); ok = v in q.bilder; text = "%s: %s" % [W.slot_name(q.slot), _bildname(c.bike, q.slot, q.bilder)]; ist = "jetzt " + str(W.teil(str(c.parts.get(q.slot, ""))).get("name", "Serie"))
			"teil": ok = str(c.parts.get(q.slot, "")) == str(q.teil); text = "%s wieder original" % W.slot_name(q.slot); ist = "jetzt " + str(W.teil(str(c.parts.get(q.slot, ""))).get("name", "?"))
			"defekt": ok = bool(o.get("repariert", false)); text = "Fehler gefunden und behoben"; ist = "erledigt" if ok else "%d geprüft" % o.geprueft.size()
		p.append({text = text, ok = ok, ist = ist}); alles = alles and ok
	var fehlt := p.filter(func(x: Dictionary): return not x.ok); return {ok = alles, punkte = p, text = "Alles erfüllt. Gib das Moped zurück!" if alles else "Es fehlt noch: %s (%s)." % [fehlt[0].text, fehlt[0].ist]}

func _bildname(bike: String, slot: String, vis: Array) -> String:
	var n := []; for v: String in vis: var g := _gibt(bike, slot, [v]); if g.size() > 0 and n.size() < 3: n.append(str(g[0].name))
	return " oder ".join(n)

# ------------------------------------------------------------------ Handeln
func _nein(t: String) -> bool: meldung = t; Events.toast.emit("Geht nicht", t, "warn"); return false
func annehmen(id: String) -> bool:
	var o := _hol(id); if o.is_empty(): return _nein("Der Kunde ist schon weg.")
	if (fach().liste as Array).filter(func(q: Dictionary): return q.status == "an").size() >= 2 + (1 if j.betrieb and j.betrieb.stufe() > 1 else 0): return _nein("Deine Werkstatt ist voll. Mach erst ein Moped fertig.")
	o.status = "an"; j.melden(); return true
func ablehnen(id: String) -> void: fach().liste = (fach().liste as Array).filter(func(q: Dictionary): return q.id != id or not q.gezahlt.is_empty()); j.melden()

func _dran(id: String) -> Dictionary:
	var o := _hol(id); if o.is_empty(): _nein("Der Kunde ist schon weg."); return {}
	if o.status != "an": o.status = "an"
	return o
func _zahle(o: Dictionary, preis: int, text: String) -> bool:
	var aus_budget := mini(preis, int(o.rest)); var selbst := preis - aus_budget
	if selbst > 0 and not j.konto.buche(-selbst, "Kundenteil: " + text, "kunden"): return _nein("Das Budget reicht nicht und dein Geld auch nicht. Es fehlen %s." % W.geld(selbst - int(Game.state.money)))
	o.rest = int(o.rest) - aus_budget; return true

func einbauen(id: String, teil: String, quelle := "neu") -> bool:
	var o := _dran(id); if o.is_empty(): return false
	var c: Dictionary = o.moped; if not Satz.ist_groesse(teil): teil = Satz.fuer(teil, c)
	var p := W.teil(teil); if p.is_empty() or not W.passt(p, c.bike): return _nein("Das Teil passt nicht an dieses Moped.")
	if str(c.parts.get(p.slot, "")) == teil and not (o.typ == "reparatur" and not o.get("repariert", false)): return _nein("Das Teil ist schon dran.")
	var fehlt := Motor.missing(c, teil); if not fehlt.is_empty(): return _nein("Dazu brauchst du erst: %s." % fehlt[0].name)
	var preis := int(p.get("price", 0)); if preis == 0: preis = W.ersatz(p.slot)
	if quelle == "lager":
		var eigen: Dictionary = Game.state.owned.get(c.bike, {}); if not eigen.has(teil): return _nein("Das Teil liegt nicht in deinem Lager.")
		if Game.state.bikes.get(c.bike, {}).get("parts", {}).get(p.slot, "") == teil: return _nein("Das Teil ist gerade in deinem eigenen Moped.")
		eigen.erase(teil); if j.markt: j.markt.zustand_weg(c.bike, teil)
		preis = 0
	if o.typ != "reparatur": ausbauen(id, p.slot, true, teil)
	if not _zahle(o, preis, p.name):
		if o.typ != "reparatur": c.parts[p.slot] = o.anfang.get(p.slot, ""); _haltlos(id, p.slot)
		return false
	c.parts[p.slot] = teil; o.gezahlt[p.slot] = {teil = teil, preis = preis, quelle = quelle}; _defekt_weg(o, p.slot); j._klang("teil_einbau"); j.melden(); return true

## neu = kommt gleich an dieselbe Stelle: dann faellt nur heraus, was auch damit nicht geht
func ausbauen(id: String, slot: String, still := false, neu := "") -> bool:
	var o := _hol(id); if o.is_empty() or not o.gezahlt.has(slot): return false if still else _nein("Hier hast du nichts eingebaut.")
	if o.typ == "reparatur": return _nein("Das Ersatzteil bleibt drin.")
	var g: Dictionary = o.gezahlt[slot]; o.gezahlt.erase(slot); o.moped.parts[slot] = neu if neu != "" else o.anfang.get(slot, "")
	if g.quelle == "lager": var e: Dictionary = Game.state.owned.get(o.moped.bike, {}); e[g.teil] = true; Game.state.owned[o.moped.bike] = e
	else: _zurueck(o, int(g.preis))
	_haltlos(id, slot)
	if not still: j.melden()
	return true
## Teile, die darauf aufbauen, fallen mit heraus. Ist der Zylinder weg, auch Kolben, Kopf und Welle in seiner Groesse
func _haltlos(id: String, slot: String) -> void:
	var o := _hol(id); for s: String in o.gezahlt.keys(): if o.gezahlt.has(s) and s != slot and (not Motor.missing(o.moped, o.gezahlt[s].teil).is_empty() or slot == "zylinder" and not Satz.passt(o.gezahlt[s].teil, o.moped)): ausbauen(id, s, true)
func _zurueck(o: Dictionary, preis: int) -> void:
	var frei := int(o.budget) - int(o.rest); var z := mini(preis, frei); o.rest = int(o.rest) + z
	if preis > z: j.konto.buche(preis - z, "Kundenteil zurückgegeben", "kunden")

func lackieren(id: String, key: String, farbe: String) -> bool:
	var o := _dran(id); if o.is_empty(): return false
	if str(o.moped.colors.get(key, "")) == farbe: return true
	if not o.get("lack", {}).has(key):
		if not _zahle(o, LACK_PREIS, "Farbe"): return false
		var l: Dictionary = o.get("lack", {}); l[key] = true; o.lack = l
	o.moped.colors[key] = farbe; j.melden(); return true

# --- Reparatur
func verdacht(id: String) -> Array:
	var o := _hol(id); var l := []; for s: String in o.get("verdacht", []): l.append({slot = s, name = W.slot_name(s), preis = W.ersatz(s), geprueft = s in o.geprueft})
	return l
func _symptom(o: Dictionary) -> Dictionary:
	for q: Dictionary in T.FEHLER: if q.titel == o.titel: return q
	return {fund = "Da ist der Fehler!", tipp = "Lies noch mal genau, was der Kunde sagt."}
func pruefen(id: String, slot: String) -> String:
	var o := _dran(id); if o.is_empty() or o.typ != "reparatur": return ""
	if not slot in o.geprueft: o.geprueft.append(slot)
	j.melden(); return str(_symptom(o).fund) if slot == o.defekt else str(T.GESUND.get(slot, "Hier ist alles in Ordnung."))
func tauschen(id: String, slot: String) -> bool:
	var o := _dran(id); if o.is_empty() or o.typ != "reparatur": return false
	if not _zahle(o, W.ersatz(slot), W.slot_name(slot)): return false
	o.gezahlt[slot] = {teil = "serie", preis = W.ersatz(slot), quelle = "neu"}; _defekt_weg(o, slot); j.melden(); return true
func _defekt_weg(o: Dictionary, slot: String) -> void:
	if o.typ != "reparatur" or o.get("repariert", false): return
	if slot == o.defekt: o.repariert = true; Events.toast.emit("Läuft wieder!", _symptom(o).fund, "ok")
	else: o.fehler = int(o.fehler) + 1; Events.toast.emit("Das war's nicht", _symptom(o).tipp, "warn")

func deliver(id: String) -> bool:
	var o := _hol(id); var c := check(id)
	if o.is_empty() or not c.ok: return _nein(c.text)
	var s := 5
	if o.typ == "reparatur": s = clampi(5 - maxi(0, o.geprueft.size() - 1) - int(o.fehler), 2, 5)
	elif int(o.rest) <= 0: s = 4
	var rest := int(int(o.rest) * .5); var tip := roundi(int(o.lohn) * float(W.TRINK[s])); var bb := roundi(int(o.lohn) * (j.betrieb.auftrag_plus() if j.betrieb else 0.0)); var summe := int(o.lohn) + rest + tip + bb
	var name_: String = T.LEUTE.get(o.wer, ["Kunde"])[0]
	j.letztes = {titel = o.titel, sterne = s, zeilen = [["Arbeitslohn", int(o.lohn)], ["Gespartes Budget (Hälfte)", rest], ["Trinkgeld", tip], ["Eigene Werkstatt", bb]].filter(func(q: Array): return q[1] > 0), summe = summe, ruf = (s - 1) * 7, spruch = T.FERTIG[randi() % T.FERTIG.size()], wer = name_}
	fach().liste = (fach().liste as Array).filter(func(q: Dictionary): return q.id != id)
	j.konto.buche(summe, "Kunde %s: %s" % [name_, o.titel], "kunden"); j.gib_ruf((s - 1) * 7); j.zaehl("kunden"); j.zaehl("kunden_" + str(o.typ))
	Events.toast.emit("★".repeat(s) + "☆".repeat(5 - s) + "  +" + W.geld(summe), "%s ist zufrieden." % name_, "money"); Events.say.emit(name_, j.letztes.spruch, 3.5); j.finished.emit(id, summe, s); Game.save(); j.melden(); return true
