extends Node
## Gebrauchtmarkt: Teile, Wracks/Scheunenfunde, eigene Sachen verkaufen, Verhandeln, Gesuche.
##   offers() -> [{id, art = "teil", part_id, slot, slot_name, name, bike, moped_name, preis, neu, zustand (0-100), laune (-1 billig .. 1 teuer), verkaeufer, text, verhandelt, vorhanden}]
##   wracks() -> [{id, art = "wrack", scheune: bool, bike, name, preis, transport, zustand, fehlt: [slot], fehlt_text, teile_kosten, wert, verkaeufer, text, ort: Vector2, ortsname, vor_ort: bool, verhandelt}]
##   buy(id) -> bool                    Teil oder Wrack kaufen (Wrack per Handy: plus Transport; direkt davor: ohne)
##   verhandeln(id, gebot) -> String    "ja" (Preis gilt jetzt) | "gegen" (neuer Preis steht im Angebot) | "nein" (bleibt) | "weg" (Verkaeufer ist beleidigt)
##   gesuche() -> [{id, part_id, name, zustand_min, preis, ort, ortsname, kunde, text, moeglich}] · gesuch_annehmen(id) -> bool  (du faehrst das Teil hin, Bezahlung bei Uebergabe)
##   verkaufbar() -> [{bike, part_id, name, zustand, preis, eingebaut}] · sell_part(bike, part_id) -> bool · preis_teil(bike, part_id) -> int
##   sell_bike(bike) -> bool · preis_moped(bike) -> int         nie das letzte fahrbereite, nie das, auf dem du sitzt
##   zustand(bike, part_id) -> 0..1 · aufarbeiten(bike, part_id) -> bool · preis_aufarbeiten(...)
##   Werkstatt fuer Wracks: meine_wracks() -> [{id, bike, name, parts, fehlt, zustand, fertig, wert, behaltbar}] · wrack_teil(id, slot, part_id = "") -> bool ("" = neues Serienteil kaufen)
##                          wrack_verkaufen(id) -> bool · wrack_behalten(id) -> bool · wrack_config(id) -> Dictionary (Farben + Teile)
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Satz := preload("res://scripts/bike/motorsatz.gd")
const LEUTE := [["Teile-Toni", "Hab zehn Kisten davon. Wirklich."], ["Flohmarkt-Fritz", "Anfassen kostet nix."], ["Garagen-Gabi", "Mein Ex wollte es nicht abholen."], ["Rost-Rolf", "Das ist kein Rost, das ist Patina."], ["Uschi vom Hof", "Lag im Hühnerstall. Funktioniert aber."], ["Schnäppchen-Schorsch", "Letzter Preis steht dran. Fast."],
	["Keller-Kalle", "Trocken gelagert, seit 1996."], ["Heidi H.", "Privatverkauf, keine Rückgabe, kein Umtausch."], ["Zweitakt-Zeki", "Nur drei Rennen gefahren. Alle verloren."], ["Dachboden-Dieter", "Weiß nicht genau, was es ist. War an einer Simson."]]
const SCHEUNE := [["Bauer Eugen", "Steht seit der Wende hinterm Heu. Abholen musst du selbst."], ["Erbin Sabine", "Vom Großonkel. Ich will nur, dass der Schuppen leer wird."], ["Hof-Hanne", "Steht unter einer Plane. Zustand unbekannt."], ["Alt-Schultes Karl", "Lief beim letzten Mal. Das war 1991."], ["Schäfer Matz", "Der Bock hat sie umgeworfen. Seither liegt sie da."]]
const STEHT := [["Bastel-Boris", "Projekt aufgegeben. Meine Frau hat gesagt: sie oder das Moped."], ["Umzugs-Ute", "Muss bis Sonntag weg."], ["Student Till", "Brauche das Geld."], ["Motoren-Mehmet", "Rahmen gut, Rest ist Ansichtssache."]]
const LUECKEN := ["zylinder", "vergaser", "auspuff", "sitzbank", "scheinwerfer", "lenker", "felgen", "reifen", "gabel", "daempfer", "kotfluegel", "luftfilter", "bremsen", "spiegel", "kette", "zuendung", "kolben", "tacho", "kruemmer"]
var j: Node
var meldung := ""
var letzter_betrag := 0
var _da: Node3D                              ## Scheunenfund als 3D-Modell in der Welt
var _da_id := ""; var _t := 0.0
var _zone := ""

func fach() -> Dictionary: return j.fach("markt", {tag = 0, teile = [], wracks = [], gesuche = [], zustand = {}, meine = [], nr = 0})
func neu_laden() -> void: _weg(); _auffrischen()
func neuer_tag(_a: float) -> void: _auffrischen()

func _auffrischen() -> void:
	var f := fach(); if int(f.tag) == j.tag: return
	var r := RandomNumberGenerator.new(); r.seed = hash("markt%d" % j.tag); f.tag = j.tag
	f.teile = (f.teile as Array).filter(func(_o: Dictionary): return r.randf() < .35); f.gesuche = []
	f.wracks = (f.wracks as Array).filter(func(o: Dictionary): return int(o.tag) + 2 > j.tag)
	var eigene: Array = Game.state.bikes.keys(); var alle := W.teile().filter(func(p: Dictionary): return int(p.get("price", 0)) >= 40 and int(p.get("level", 1)) <= j.level + 2)
	var v := 0
	while (f.teile as Array).size() < 8 and v < 60 and alle.size() > 0:
		v += 1; var p: Dictionary = alle[r.randi() % alle.size()]; var bike: String = eigene[r.randi() % eigene.size()]
		if not W.passt(p, bike) or (f.teile as Array).any(func(o: Dictionary): return o.teil == p.id): continue
		if Game.state.get("owned", {}).get(bike, {}).has(p.id) and r.randf() < .8: continue
		var z := clampf(r.randfn(.66, .18), .22, .97); var l := r.randf_range(W.LAUNE[0], W.LAUNE[1]); var wer: Array = LEUTE[r.randi() % LEUTE.size()]; f.nr = int(f.nr) + 1
		f.teile.append({id = "T%d" % int(f.nr), teil = p.id, bike = bike, z = snappedf(z, .01), echt = snappedf(clampf(z + r.randfn(0.0, .06), .15, 1.0), .01), laune = l, preis = W.teil_kauf(p.id, z, l), wer = wer[0], text = wer[1], fest = r.randf() < .2, geduld = r.randf_range(.25, .95), vh = 0})
	while (f.wracks as Array).size() < 2:
		var w := _wrack(r, (f.wracks as Array).filter(func(o: Dictionary): return o.scheune).is_empty())
		if w.is_empty(): break
		f.wracks.append(w)
	_gesuche_bauen(r); j.melden()

func _gesuche_bauen(r: RandomNumberGenerator) -> void:
	var f := fach(); var l := []
	for o: Dictionary in f.teile: l.append([o.teil, o.bike])
	for b: String in Game.state.get("owned", {}): for t: String in Game.state.owned[b]: if W.teil_neu(t) >= 40.0: l.append([t, b])
	for i in 2:
		if l.is_empty(): return
		var q: Array = l[r.randi() % l.size()]; l.erase(q); var neu := W.teil_neu(q[0]); if neu > W.rate(j.level) * 22.0: continue
		var h: Dictionary = j._haus(r, Vector2(0, 700), 200.0, 1500.0); if h.is_empty(): continue
		var zm := snappedf(r.randf_range(.45, .7), .05); f.nr = int(f.nr) + 1
		var preis := mini(int(neu * .9), int(neu * (W.TEIL_KAUF[0] + W.TEIL_KAUF[1] * (zm + .1)) + W.rate(j.level) * 2.6))
		f.gesuche.append({id = "G%d" % int(f.nr), teil = q[0], bike = q[1], z = zm, preis = W.rund(preis), ort = [h.ort.x, h.ort.y], haus = [h.haus.x, h.haus.y], ortsname = h.name, wer = LEUTE[r.randi() % LEUTE.size()][0]})

# ------------------------------------------------------------------ Wracks
func _wrack(r: RandomNumberGenerator, scheune: bool) -> Dictionary:
	var f := fach(); var bikes := W.mopeds(); if bikes.is_empty(): return {}
	var bike: String = bikes[r.randi() % bikes.size()]
	for v in 6: if W.moped_neu(bike) > 2200.0 + j.level * 1400.0: bike = bikes[r.randi() % bikes.size()]     # am Anfang keine teuren
	var ser := W.serie(bike); var z := r.randf_range(.35, .75) if scheune else r.randf_range(.5, .85); var fehlt := []; var moeg := LUECKEN.filter(func(s: String): return ser.has(s)); var n := r.randi_range(3, 6) if scheune else r.randi_range(2, 4)
	while fehlt.size() < n and moeg.size() > 0: var s: String = moeg[r.randi() % moeg.size()]; moeg.erase(s); fehlt.append(s)
	var ort := Vector2.INF; var name_ := ""
	for v in 30:
		if scheune:
			var b: Dictionary = Geo.buildings[r.randi() % Geo.buildings.size()]
			if not int(b.f) in [2723, 2721, 2140, 2720]: continue
			var h := Strecke.halt(Vector2(b.c[0], b.c[1]), 45.0, false); if h.is_empty() or not j.im_rand(h.ort): continue
			ort = Strecke.tuer(h.haus, h.ort); ort += (h.ort - ort).normalized() * .9; name_ = h.name
			if ort.distance_to(h.ort) > 24.0 or Strecke.im_haus(ort, .3): ort = Vector2.INF; continue
		else:
			var h: Dictionary = j._haus(r, Vector2(0, 700), 100.0, 1700.0); if h.is_empty(): continue
			ort = Strecke.tuer(h.haus, h.ort); ort += (h.ort - ort).normalized() * 1.2; name_ = h.name
			if ort.distance_to(h.ort) > 24.0 or Strecke.im_haus(ort, .3): ort = Vector2.INF; continue
		if ort != Vector2.INF: break
	if ort == Vector2.INF: return {}
	var wert := moped_wert(bike, .55 + z * .45); var teile := 0; for s: String in fehlt: teile += W.ersatz(s)
	var gewinn := W.rate(j.level) * (6.0 + fehlt.size() * .8) * r.randf_range(.75, 1.25); var preis := maxi(int(W.moped_neu(bike) * .08), int(wert - teile - gewinn))
	f.nr = int(f.nr) + 1; var wer: Array = (SCHEUNE if scheune else STEHT)[r.randi() % (SCHEUNE.size() if scheune else STEHT.size())]
	return {id = "W%d" % int(f.nr), scheune = scheune, bike = bike, z = snappedf(z, .01), fehlt = fehlt, preis = W.rund(preis), ort = [ort.x, ort.y], ortsname = name_, wer = wer[0], text = wer[1], tag = j.tag, farbe = ["#7a1f1c", "#2f5d3a", "#1d4f7a", "#b8a878", "#4a4f55"][r.randi() % 5], geduld = r.randf_range(.3, .95), fest = false, vh = 0, dreh = r.randf() * TAU}

func moped_wert(bike: String, z: float) -> int: return int(W.moped_neu(bike) * W.MOPED_WERT * z)
func _transport() -> int: return W.rund(10.0 + W.rate(j.level) * .5)
func _wrack_teile(o: Dictionary) -> int:
	var t := 0; for s: String in o.fehlt: t += W.ersatz(s)
	return t

func wracks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	for o: Dictionary in fach().wracks:
		out.append({id = o.id, art = "wrack", scheune = o.scheune, bike = o.bike, name = ("Scheunenfund: " if o.scheune else "Wrack: ") + W.moped_name(o.bike), preis = int(o.preis), transport = _transport(), zustand = roundi(float(o.z) * 100.0), fehlt = o.fehlt.duplicate(), fehlt_text = ", ".join((o.fehlt as Array).map(func(s: String): return W.slot_name(s))), teile_kosten = _wrack_teile(o),
			wert = moped_wert(o.bike, .55 + float(o.z) * .45), verkaeufer = o.wer, text = o.text, ort = Vector2(o.ort[0], o.ort[1]), ortsname = o.ortsname, vor_ort = _vor_ort(o), verhandelt = int(o.vh)})
	return out
func _vor_ort(o: Dictionary) -> bool: var p: Node3D = Game.ich(); return is_instance_valid(p) and p.is_inside_tree() and Vector2(p.global_position.x, p.global_position.z).distance_to(Vector2(o.ort[0], o.ort[1])) < 14.0

func offers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	for o: Dictionary in fach().teile:
		var p := W.teil(o.teil); if p.is_empty(): continue
		out.append({id = o.id, art = "teil", part_id = o.teil, slot = p.slot, slot_name = W.slot_name(p.slot), name = p.name, bike = o.bike, moped_name = W.moped_name(o.bike), preis = int(o.preis), neu = int(p.price), zustand = roundi(float(o.z) * 100.0), laune = remap(float(o.laune), W.LAUNE[0], W.LAUNE[1], -1.0, 1.0), verkaeufer = o.wer, text = o.text, verhandelt = int(o.vh), vorhanden = Game.state.get("owned", {}).get(o.bike, {}).has(o.teil)})
	return out

# ------------------------------------------------------------------ Kaufen und handeln
func _nein(t: String) -> bool: meldung = t; Events.toast.emit("Geht nicht", t, "warn"); return false
func _find(id: String) -> Dictionary:
	var f := fach(); for l: Array in [f.teile, f.wracks]: for o: Dictionary in l: if o.id == id: return o
	return {}

func buy(id: String) -> bool:
	var o := _find(id); if o.is_empty(): return _nein("Das ist schon verkauft.")
	var f := fach()
	if o.has("fehlt"):
		if (f.meine as Array).size() >= 3: return _nein("In deiner Werkstatt stehen schon drei Wracks. Mach erst eins fertig.")
		var preis := int(o.preis) + (0 if _vor_ort(o) else _transport())
		if not j.konto.buche(-preis, "Wrack: " + W.moped_name(o.bike), "markt"): return _nein("Dir fehlen %s." % W.geld(preis - int(Game.state.money)))
		f.wracks.erase(o); var parts := W.serie(o.bike).duplicate(); for s: String in o.fehlt: parts[s] = ""
		f.meine.append({id = o.id, bike = o.bike, z = o.z, parts = parts, bezahlt = preis, farbe = o.farbe}); j.zaehl("wracks"); _weg()
		Events.toast.emit("Gekauft!", "%s steht jetzt in deiner Werkstatt. Es fehlen %d Teile." % [W.moped_name(o.bike), o.fehlt.size()], "ok"); j._klang("kasse"); Game.save(); j.melden(); return true
	var eigen: Dictionary = Game.state.owned.get(o.bike, {})
	if eigen.has(o.teil): return _nein("Das Teil hast du schon.")
	if not j.konto.buche(-int(o.preis), "Gebraucht: " + str(W.teil(o.teil).name), "markt"): return _nein("Dir fehlen %s." % W.geld(int(o.preis) - int(Game.state.money)))
	f.teile.erase(o); eigen[o.teil] = true; Game.state.owned[o.bike] = eigen; load("res://scripts/bike/verschleiss.gd").vergiss(o.bike, o.teil); _setz_zustand(o.bike, o.teil, float(o.echt)); j.zaehl("teile_gekauft")
	var d := roundi((float(o.echt) - float(o.z)) * 100.0); Events.toast.emit("Gekauft: " + str(W.teil(o.teil).name), "Zustand in echt: %d %%%s" % [roundi(float(o.echt) * 100.0), " – besser als gedacht!" if d >= 4 else (" – schlechter als beschrieben." if d <= -4 else "")], "ok"); j._klang("kasse"); Game.save(); j.melden(); return true

## Einfaches Risiko: Je frecher das Gebot, desto eher ist der Verkaeufer beleidigt. Hoechstens zwei Versuche, nie mehr als 18 % Rabatt.
func verhandeln(id: String, gebot: int) -> String:
	var o := _find(id); if o.is_empty(): _nein("Das ist schon verkauft."); return "weg"
	if gebot >= int(o.preis): meldung = "Das ist kein Rabatt."; return "nein"
	if int(o.vh) >= 2 or o.get("fest", false): o.vh = int(o.vh) + 1; meldung = "Festpreis. Nimm es oder lass es."; j.melden(); return "nein"
	if not o.has("start"): o.start = int(o.preis)
	o.vh = int(o.vh) + 1; var r := RandomNumberGenerator.new(); r.seed = hash("%s/%d/%d" % [id, int(o.vh), j.tag])
	var minus := 1.0 - float(gebot) / float(o.start); var grenze := W.HANDELN * float(o.geduld) * (1.0 + (.12 if _vor_ort_o(o) else 0.0)); grenze = minf(grenze, W.HANDELN); var aus := "nein"
	if minus <= grenze * r.randf_range(.75, 1.0): o.preis = gebot; aus = "ja"; meldung = "Na gut. Weil du es bist."
	elif minus > W.HANDELN * 2.2 or (minus > grenze * 1.8 and r.randf() < .45):
		var f := fach(); f.teile.erase(o); f.wracks.erase(o); aus = "weg"; meldung = "Nein. Dann behalt ich es."
	elif r.randf() < .65: o.preis = mini(int(o.preis), maxi(gebot + 1, int(float(o.start) * (1.0 - grenze * .6)))); aus = "gegen"; meldung = "Sagen wir %s. Letztes Wort." % W.geld(int(o.preis))
	else: meldung = "Nein. Der Preis ist fair."
	Events.say.emit(str(o.wer), meldung, 3.0); j.melden(); return aus
func _vor_ort_o(o: Dictionary) -> bool: return o.has("ort") and _vor_ort(o)

# ------------------------------------------------------------------ Verkaufen
## Zustand eines Teils. Ist es gerade eingebaut, zaehlt der echte Verschleiss vom Moped (scripts/bike/verschleiss.gd schreibt ihn beim Ausbauen hierher zurueck).
func zustand(bike: String, teil: String) -> float:
	var x := float(fach().zustand.get(bike + "/" + teil, .92)); var c: Dictionary = Game.state.get("bikes", {}).get(bike, {}); var s := str(W.teil(teil).get("slot", ""))
	if str(c.get("parts", {}).get(s, "")) == teil and c.get("zustand") is Dictionary and c.zustand.has(s): x = float(c.zustand[s])
	return clampf(x, .03, 1.0)
func _setz_zustand(bike: String, teil: String, z: float) -> void: fach().zustand[bike + "/" + teil] = snappedf(z, .01)
func zustand_weg(bike: String, teil: String) -> void: fach().zustand.erase(bike + "/" + teil)
func preis_teil(bike: String, teil: String) -> int: return W.teil_verkauf(teil, zustand(bike, teil), j.betrieb.verkauf_plus() if j.betrieb else 0.0)
func preis_aufarbeiten(bike: String, teil: String) -> int: return maxi(5, int(ceil(W.teil_neu(teil) * W.AUFARBEITEN * maxf(0.0, .95 - zustand(bike, teil)))))
func aufarbeiten(bike: String, teil: String) -> bool:
	if zustand(bike, teil) >= .95: return _nein("Das Teil ist schon top.")
	if Game.state.get("bikes", {}).get(bike, {}).get("pannen", {}).get("regal", {}).has(teil): return _nein("Das Teil ist kaputt. Aufpolieren hilft da nicht.")
	if not j.konto.buche(-preis_aufarbeiten(bike, teil), "Aufgearbeitet: " + str(W.teil(teil).get("name", "Teil")), "markt"): return _nein("Dafür reicht dein Geld nicht.")
	_setz_zustand(bike, teil, .95); var c: Dictionary = Game.state.bikes.get(bike, {}); var sl := str(W.teil(teil).get("slot", ""))
	if str(c.get("parts", {}).get(sl, "")) == teil and c.get("zustand") is Dictionary and c.zustand.has(sl): c.zustand[sl] = maxf(.95, float(c.zustand[sl]))
	j._klang("teil_einbau"); j.melden(); return true

func verkaufbar() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	for b: String in Game.state.get("owned", {}):
		for t: String in Game.state.owned[b]:
			var p := W.teil(t); if p.is_empty() or int(p.get("price", 0)) <= 0: continue
			out.append({bike = b, part_id = t, name = p.name, slot = p.slot, moped_name = W.moped_name(b), zustand = roundi(zustand(b, t) * 100.0), preis = preis_teil(b, t), eingebaut = str(Game.state.bikes.get(b, {}).get("parts", {}).get(p.slot, "")) == t})
	return out

func sell_part(bike: String, teil: String) -> bool:
	var e: Dictionary = Game.state.get("owned", {}).get(bike, {}); var p := W.teil(teil)
	if not e.has(teil) or p.is_empty(): return _nein("Das Teil hast du nicht.")
	if int(p.get("price", 0)) <= 0: return _nein("Serienteile will keiner kaufen.")
	var c: Dictionary = Game.state.bikes.get(bike, {}); var war: bool = str(c.get("parts", {}).get(p.slot, "")) == teil
	if war:
		var danach := c.duplicate(true); danach.parts[p.slot] = W.serie(bike).get(p.slot, "")
		for s: String in c.parts:                                    # haengt noch etwas anderes davon ab?
			if s != p.slot and not (p.slot == "zylinder" and str(c.parts[s]) == str(W.serie(bike).get(s, ""))) and not Motor.missing(danach, str(c.parts[s])).is_empty(): return _nein("Das brauchst du noch für: %s." % W.teil(str(c.parts[s])).name)
		c.parts[p.slot] = W.serie(bike).get(p.slot, ""); for q: Dictionary in Satz.zum_zylinder(c, Satz.zylinder(c)): c.parts[q.slot] = q.id          # Zylinder verkauft: Kolben und Kopf dazu liegen wieder im Regal
	letzter_betrag = preis_teil(bike, teil); e.erase(teil); zustand_weg(bike, teil); j.konto.buche(letzter_betrag, "Verkauft: " + str(p.name), "markt"); j.zaehl("teile_verkauft")
	if j.tagesauftrag: j.tagesauftrag.melde("verkauft", 1)
	if war and bike == Game.state.current: Events.bike_config_changed.emit()
	j._klang("kasse"); Events.toast.emit("Verkauft", "%s: +%s" % [p.name, W.geld(letzter_betrag)], "money"); Game.save(); j.melden(); return true

func preis_moped(bike: String) -> int:
	var c: Dictionary = Game.state.get("bikes", {}).get(bike, {}); if c.is_empty(): return 0
	var x := moped_wert(bike, float(fach().zustand.get("moped/" + bike, .88)))
	for t: String in Game.state.get("owned", {}).get(bike, {}): x += int(preis_teil(bike, t) * .8)
	if c.get("zustand") is Dictionary:                                # abgenutzte Serienteile druecken den Preis, hoechstens um ein Drittel
		var ab := 0.0; for sl: String in c.zustand: if not Game.state.get("owned", {}).get(bike, {}).has(str(c.get("parts", {}).get(sl, ""))): ab += maxf(0.0, .9 - float(c.zustand[sl])) * W.ersatz(sl) * .7
		x -= int(minf(ab, x * .33))
	return x
func sell_bike(bike: String) -> bool:
	if not Game.state.bikes.has(bike): return _nein("Dieses Moped hast du nicht.")
	if Game.state.bikes.size() <= 1: return _nein("Das ist dein letztes Moped. Zu Fuß ist auch keine Lösung.")
	if Game.ist_original(bike): return _nein("Das ist dein Moped aus dem echten Leben. Das kauft dir kein Händler ab.")
	if bike == Game.state.current: return _nein("Auf dem sitzt du gerade. Nimm erst ein anderes.")
	if (load("res://scripts/law/verwahrung.gd") as GDScript).da(bike): return _nein("Das steht noch bei der Polizei. Hol es erst ab.")
	letzter_betrag = preis_moped(bike); Game.state.bikes.erase(bike); Game.state.owned.erase(bike); if Game.state.has("looks") and Game.state.looks is Dictionary: Game.state.looks.erase(bike)
	for k: String in fach().zustand.keys(): if k.begins_with(bike + "/") or k == "moped/" + bike: fach().zustand.erase(k)
	j.konto.buche(letzter_betrag, "Moped verkauft: " + W.moped_name(bike), "markt"); j._klang("kasse"); Events.toast.emit("Verkauft", "%s: +%s" % [W.moped_name(bike), W.geld(letzter_betrag)], "money"); Game.save(); j.melden(); return true

# ------------------------------------------------------------------ Gesuche: Teil persoenlich hinbringen
func gesuche() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	for g: Dictionary in fach().gesuche:
		var p := W.teil(g.teil); if p.is_empty(): continue
		out.append({id = g.id, part_id = g.teil, bike = g.bike, name = p.name, zustand_min = roundi(float(g.z) * 100.0), preis = int(g.preis), ort = Vector2(g.ort[0], g.ort[1]), ortsname = g.ortsname, kunde = g.wer, text = "Suche %s, mindestens %d %% Zustand. Zahle %s bar, wenn du es bringst." % [p.name, roundi(float(g.z) * 100.0), W.geld(int(g.preis))], moeglich = _hat(g)})
	return out
func _hat(g: Dictionary) -> bool: return Game.state.get("owned", {}).get(g.bike, {}).has(g.teil) and zustand(g.bike, g.teil) >= float(g.z) - .001 and str(Game.state.bikes.get(g.bike, {}).get("parts", {}).get(W.teil(g.teil).slot, "")) != g.teil
func gesuch_annehmen(id: String) -> bool:
	for g: Dictionary in fach().gesuche:
		if g.id != id: continue
		if not _hat(g): return _nein("Du brauchst das Teil im Lager: ausgebaut und mit mindestens %d %% Zustand." % roundi(float(g.z) * 100.0))
		if not j.z().lauf.is_empty(): return _nein("Mach erst deinen laufenden Auftrag fertig.")
		var p: Node3D = Game.ich(); var von: Vector2 = j.ort2(p) if is_instance_valid(p) and p.is_inside_tree() else Vector2(15, 975); var weg := Strecke.route(von, Vector2(g.ort[0], g.ort[1]))
		j.start_auftrag({id = g.id, art = "ersatzteil", art_name = "Teil verkaufen", titel = "%s für %s" % [W.teil(g.teil).name, g.wer], text = "Bring das Teil hin. Bezahlt wird bar.", lohn = int(g.preis), km = snappedf(weg.m * .001, .1), zeit = maxf(90.0, weg.sek * 2.4), schwer = 1, halte = 1, kunde = g.wer, wunsch = "", symbol = "zahnrad", platz = 0, sonder = {fach = "markt", id = g.id},
			stopps = [{typ = "liefern", ort = g.ort, haus = g.haus, name = g.ortsname}]}); return true
	return _nein("Das Gesuch ist schon erledigt.")
func auftrag_ende(id: String, ok: bool, _summe: int) -> void:
	if not ok: return
	var f := fach()
	for g: Dictionary in f.gesuche: if g.id == id: Game.state.owned.get(g.bike, {}).erase(g.teil); zustand_weg(g.bike, g.teil); f.gesuche.erase(g); j.zaehl("teile_verkauft"); break

# ------------------------------------------------------------------ Eigene Wracks fertig bauen
func _mein(id: String) -> Dictionary:
	for o: Dictionary in fach().meine: if o.id == id: return o
	return {}
func meine_wracks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []; if Game.state.is_empty(): return out
	for o: Dictionary in fach().meine:
		var l := []; for s: String in o.parts: if str(o.parts[s]) == "": l.append({slot = s, name = W.slot_name(s), preis = W.ersatz(s)})
		out.append({id = o.id, bike = o.bike, name = W.moped_name(o.bike), parts = o.parts.duplicate(), fehlt = l, zustand = roundi(float(o.z) * 100.0), fertig = l.is_empty(), wert = _wrack_wert(o), bezahlt = int(o.bezahlt), behaltbar = not Game.state.bikes.has(o.bike)})
	return out
func _wrack_wert(o: Dictionary) -> int:
	var x := moped_wert(o.bike, .55 + float(o.z) * .45); var n := 0
	for s: String in o.parts: if str(o.parts[s]) == "": x -= int(W.ersatz(s) * 1.15); n += 1
	if n > 0: x = mini(int(x * .8), int(int(o.bezahlt) * .85))           # unfertig: immer Verlust
	return maxi(10, x)
func wrack_config(id: String) -> Dictionary:
	var o := _mein(id); if o.is_empty(): o = _find(id)
	if o.is_empty(): return {}
	var c := Game.stock_config(o.bike); c.colors.lack = o.farbe; c.design = {farbe = "#6b3a1e", farbe2 = "#3a2416"}
	if float(o.z) < .7 and W.teile().any(func(p: Dictionary): return p.id == "des_rost" or (p.slot == "design" and str(p.get("visual", "")) == "rost")): for p: Dictionary in W.teile(): if p.slot == "design" and str(p.get("visual", "")) == "rost": c.parts.design = p.id
	c.fehlt = o.get("fehlt", []) if o.has("fehlt") else o.parts.keys().filter(func(s: String): return str(o.parts[s]) == ""); return c
func wrack_teil(id: String, slot: String, teil := "") -> bool:
	var o := _mein(id); if o.is_empty(): return _nein("Dieses Wrack hast du nicht.")
	if str(o.parts.get(slot, "x")) != "": return _nein("Hier fehlt nichts.")
	if teil == "":
		if not j.konto.buche(-W.ersatz(slot), "Ersatzteil: " + W.slot_name(slot), "markt"): return _nein("Dafür reicht dein Geld nicht.")
		o.parts[slot] = str(W.serie(o.bike).get(slot, "serie"))
	else:
		var e: Dictionary = Game.state.owned.get(o.bike, {}); if not e.has(teil) or W.teil(teil).get("slot", "") != slot: return _nein("Dieses Teil liegt nicht in deinem Lager.")
		if str(Game.state.bikes.get(o.bike, {}).get("parts", {}).get(slot, "")) == teil: return _nein("Das Teil ist gerade in deinem Moped.")
		e.erase(teil); zustand_weg(o.bike, teil); o.parts[slot] = teil
	j._klang("teil_einbau"); var fertig: bool = not (o.parts.values() as Array).has("")
	if fertig: Events.toast.emit("Sie lebt!", "%s ist komplett. Verkaufen oder behalten?" % W.moped_name(o.bike), "epic")
	j.melden(); return true
func wrack_verkaufen(id: String) -> bool:
	var o := _mein(id); if o.is_empty(): return _nein("Dieses Wrack hast du nicht.")
	var fertig: bool = not (o.parts.values() as Array).has(""); letzter_betrag = _wrack_wert(o); fach().meine.erase(o); j.konto.buche(letzter_betrag, ("Aufgebaut verkauft: " if fertig else "Wrack abgegeben: ") + W.moped_name(o.bike), "markt")
	if fertig: j.zaehl("wracks_fertig"); j.gib_ruf(20 + j.level * 4)
	j._klang("kasse"); Events.toast.emit("Verkauft", "%s: +%s" % [W.moped_name(o.bike), W.geld(letzter_betrag)], "money"); Game.save(); j.melden(); return true
func wrack_behalten(id: String) -> bool:
	var o := _mein(id); if o.is_empty(): return _nein("Dieses Wrack hast du nicht.")
	if (o.parts.values() as Array).has(""): return _nein("Es fehlen noch Teile.")
	if Game.state.bikes.has(o.bike): return _nein("So ein Moped hast du schon. Dieses kannst du verkaufen.")
	var c := Game.stock_config(o.bike); c.colors.lack = o.farbe; var e := {}
	for s: String in o.parts: if not W.teil(str(o.parts[s])).is_empty(): c.parts[s] = o.parts[s]; if W.teil_neu(str(o.parts[s])) > 0.0: e[o.parts[s]] = true
	Satz.angleichen(c); Game.state.bikes[o.bike] = c; Game.state.owned[o.bike] = e; fach().zustand["moped/" + str(o.bike)] = snappedf(.55 + float(o.z) * .42, .01); fach().meine.erase(o); j.zaehl("wracks_fertig"); j.gib_ruf(20 + j.level * 4); Events.toast.emit("Neues Moped!", "%s gehört jetzt zu deiner Sammlung." % W.moped_name(o.bike), "epic"); Game.save(); j.melden(); return true

# ------------------------------------------------------------------ Scheunenfund in der Welt
func _weg() -> void:
	if is_instance_valid(_da): _da.queue_free()
	_da = null; _da_id = ""; if _zone != "": Events.zone_left.emit(_zone); _zone = ""

func takt(dt: float, p: Node3D) -> void:
	_t -= dt; var hier: Vector2 = j.ort2(p)
	if _t <= 0.0:
		_t = .5; var best := {}; var bd := 150.0
		for o: Dictionary in fach().wracks: var e := hier.distance_to(Vector2(o.ort[0], o.ort[1])); if e < bd: bd = e; best = o
		if best.is_empty():
			if _da_id != "": _weg()
		elif best.id != _da_id: _weg(); _da_id = best.id; _aufstellen(best)
		var z := "wrack" if not best.is_empty() and bd < 6.0 else ""
		if z != _zone:
			if _zone != "": Events.zone_left.emit(_zone)
			_zone = z; if z != "": Events.zone_entered.emit("wrack", {name = W.moped_name(best.bike), titel = "Scheunenfund" if best.scheune else "Zu verkaufen", text = "%s: „%s“ Preis: %s, es fehlen %d Teile." % [best.wer, best.text, W.geld(int(best.preis)), best.fehlt.size()], id = best.id, aktion = "Kaufen", quelle = "jobs"})
			if z != "": Events.toast.emit(("Scheunenfund: " if best.scheune else "Zu verkaufen: ") + W.moped_name(best.bike), "%s. Es fehlen %d Teile. Drücke [%s] zum Kaufen." % [W.geld(int(best.preis)), best.fehlt.size(), j.Eingabe.label("interagieren")], "info")
	if _zone == "wrack" and j.taste and absf(p.st.speed) < 2.0: buy(_da_id)

func _aufstellen(o: Dictionary) -> void:
	if DisplayServer.get_name() == "headless": return
	_da = load("res://scripts/jobs/fracht.gd").wrack(wrack_config(o.id), float(o.z)); add_child(_da)
	var q := Vector2(o.ort[0], o.ort[1]); _da.global_position = Vector3(q.x, Strecke.hoehe(q), q.y); _da.rotation.y = float(o.dreh)
	var m: Node3D = load("res://scripts/jobs/marker.gd").make("scheune", Color("#e8b04a"), "Scheunenfund" if o.scheune else "Zu verkaufen"); m.ziel = false; _da.add_child(m)
