extends RefCounted
## HANDY: alles aus dem Geld-Modul an einer Stelle, fertig zum Anzeigen. Kein Zustand, nur Lesen und Knopfdruecke. Fehlt ein Modul, kommen leere Listen.
##   const Handy := preload("res://scripts/jobs/handy_api.gd")
##   Neu zeichnen bei:  Handy.zentrale().changed   (Brett, Auftrag, Ruf, Geld, Vertrauen) – nicht jedes Bild
##
## LESEN
##   jobs()       App Jobs: {ruf: {ruf, stufe, stufe_name, naechste, fortschritt, serie, tag, tageszeit, platz}, aktuell: {} | jobs.current, letztes: Abrechnung, brett: [Angebote], crew: [Angebote der Spaetschicht],
##                  tages: {liste, serie, bonus}, wetten: [Plaetze], sponsor: {vertrag, angebote}, kunden: [Werkstatt-Auftraege], werkstatt: {uebersicht, ausbauten}}
##                  Angebot: {id, art, art_name, titel, text, lohn, km, zeit (s), schwer 1..3, ort, halte, kunde, wunsch, symbol, farbe, dabei (passt aufs Moped), braucht, crew, vertrauen}
##   markt()      {teile, wracks, gesuche, verkaufbar, meine_wracks}      Felder siehe Kopf von markt.gd
##   konto()      {stand, heute, gesamt, liste, schulden: [{wer, betrag, text}]}
##   mopeds()     [{id, name, aktiv, zustand 0..1, defekte, papiere: {text, legal}, preis}] · pannenhilfe() -> {da, preis, defekte, liegt, faehrt (nein auch bei leerem Tank)}
##   crew()       wie spaet.uebersicht(), dazu trinkgeld: [Betraege]
##   karte()      Punkte fuer die Karten-App: [{id, art, name, text, ort: Vector2, symbol, farbe: Color, umkreis (m, 0 = genau), wichtig}]
##   nachrichten()   [{id, wer, text, app, ziel, neu}] neueste oben · gelesen(id) / alle_gelesen()
##   laeuft()     {} oder was gerade laeuft, egal ob Auftrag, Mission oder Wette: {von: job|mission|wette, titel, hinweis, ziel, ziel_name, symbol, farbe, lohn}
##   missionen()  Liste aus missions.list() (Geschichte zuerst)
##   zahlen()     {jobs, markt, nachrichten, mopeds} kleine rote Zahlen auf den Symbolen
## KNOEPFE
##   tu(was, id = "", wert = null) -> {ok: bool, text: String}     text = Grund, wenn es nicht geht
##     annehmen · abbrechen (Auftrag, Mission oder Wette, ohne Strafe) · mission · kunde_annehmen · kunde_ablehnen · kaufen · verhandeln (wert = Gebot, Antwort in text: ja|gegen|nein|weg) · gesuch · teil_verkaufen (id = Teil, wert = Moped) · moped_verkaufen
##     wrack_verkaufen · wrack_behalten · sponsor · kuendigen · ausbauen · trinkgeld (wert = Betrag) · abschleppen
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Best := preload("res://scripts/career/bestellung.gd")
const RECHT := "res://scripts/law/zulassung.gd"

static func _baum() -> SceneTree: return Engine.get_main_loop() as SceneTree
static func _game() -> Node: return _baum().root.get_node("Game")
static func zentrale() -> Node: return _baum().get_first_node_in_group("jobs")
static func da() -> bool: return zentrale() != null and not (_game().state as Dictionary).is_empty()
static func _teil(n: String) -> Node: var j := zentrale(); return j.get(n) if j else null
static func _panne() -> Node:
	var p: Variant = _game().player; if not is_instance_valid(p): return null
	var v: Variant = p.get("verschleiss"); if not is_instance_valid(v): v = _baum().get_first_node_in_group("verschleiss")
	return v if is_instance_valid(v) and v is Node else null

# ------------------------------------------------------------------ Lesen
static func jobs() -> Dictionary:
	if not da(): return {ruf = {}, aktuell = {}, letztes = {}, brett = [], crew = [], tages = {liste = [], serie = 0, bonus = 0}, wetten = [], sponsor = {vertrag = {}, angebote = []}, kunden = [], werkstatt = {uebersicht = {}, ausbauten = []}}
	var j := zentrale(); var b: Array = j.board(); var t: Node = j.tagesauftrag
	return {ruf = j.uebersicht(), aktuell = j.current, letztes = j.letztes, brett = b.filter(func(o: Dictionary) -> bool: return str(o.get("crew", "")) == ""), crew = b.filter(func(o: Dictionary) -> bool: return str(o.get("crew", "")) != ""),
		tages = {liste = t.liste(), serie = int(t.serie), bonus = t.bonus()}, wetten = j.wetten.orte(), sponsor = {vertrag = j.sponsoren.vertrag(), angebote = j.sponsoren.angebote()}, kunden = j.kunden.orders(), werkstatt = {uebersicht = j.betrieb.uebersicht(), ausbauten = j.betrieb.ausbauten()}}
static func missionen_knoten() -> Node: return _baum().get_first_node_in_group("missions")
static func laeuft() -> Dictionary:
	if not da(): return {}
	var j := zentrale(); var m := missionen_knoten(); var c: Dictionary = j.current; var von := "job"
	if c.is_empty() and m: c = m.current; von = "mission"
	if c.is_empty() and j.wetten.laeuft: c = j.wetten.hud(); von = "wette"
	if c.is_empty(): return {}
	return {von = von, titel = str(c.get("titel", "Auftrag")), hinweis = str(c.get("hinweis", "")), ziel = c.get("ziel", Vector2.INF), ziel_name = str(c.get("ziel_name", "")), symbol = str(c.get("symbol", "ziel")), farbe = c.get("farbe", Color("#ffb020")), lohn = int(c.get("lohn", 0))}
static func missionen() -> Array: var m := missionen_knoten(); return m.list() if da() and m else []
static func markt() -> Dictionary:
	if not da(): return {teile = [], wracks = [], gesuche = [], verkaufbar = [], meine_wracks = []}
	var m := _teil("markt"); return {teile = m.offers(), wracks = m.wracks(), gesuche = m.gesuche(), verkaufbar = m.verkaufbar(), meine_wracks = m.meine_wracks()}
static func konto() -> Dictionary:
	if not da(): return {stand = 0, heute = {ein = 0, aus = 0, arten = {}}, gesamt = {ein = 0, aus = 0, arten = {}}, liste = [], schulden = []}
	var k := _teil("konto"); var s: Dictionary = _game().state; var o := []; var a := int((s.get("recht", {}) as Dictionary).get("offen", 0)); var b := int(s.get("anschreiben", 0))
	if a > 0: o.append({wer = "Bußgeldstelle", betrag = a, text = "Von jeder Einnahme geht ein Viertel ab."})
	if b > 0: o.append({wer = "Spätschicht", betrag = b, text = "Steht auf der Serviette. Wird nach und nach abgezogen."})
	return {stand = int(s.get("money", 0)), heute = k.heute(), gesamt = k.gesamt(), liste = k.liste(), schulden = o}
static func mopeds() -> Array:
	var o := []; if not da(): return o
	var s: Dictionary = _game().state; var v := _panne(); var z: GDScript = load(RECHT) if ResourceLoader.exists(RECHT) else null
	for id: String in s.get("bikes", {}):
		var c: Dictionary = s.bikes[id]; var x := 1.0; var n := 0
		for k: String in c.get("zustand", {}): x += float(c.zustand[k]); n += 1
		var st: Dictionary = z.status(id) if z else {}; var p := "Keine Papiere"
		if not st.is_empty(): p = ("Angemeldet, noch %d Tage" % maxi(0, int(st.bis_tag) - _teil("konto").j.tag) if st.legal else str((st.gruende as Array)[0] if not (st.gruende as Array).is_empty() else "Nicht angemeldet"))
		o.append({id = id, name = W.moped_name(id), aktiv = id == str(s.current), zustand = 1.0 if n == 0 else (x - 1.0) / n, defekte = v.defekte(id) if v else [], papiere = {text = p, legal = bool(st.get("legal", false))}, preis = _teil("markt").preis_moped(id)})
	return o
static func pannenhilfe() -> Dictionary:
	var v := _panne(); return {da = false, preis = 0, defekte = [], liegt = false, faehrt = true} if v == null or not da() else {da = true, preis = v.kosten_abschleppen(), defekte = v.defekte(), liegt = v.liegen(), faehrt = load("res://scripts/shop/heimreise.gd").panne() == ""}
static func crew() -> Dictionary:
	if not da() or _teil("spaet") == null: return {entdeckt = false, leute = [], rabatt = 0.0, stufe = 0, trinkgeld = []}
	var d: Dictionary = _teil("spaet").uebersicht(); d.trinkgeld = _teil("spaet").TRINKGELD.keys(); return d

static func karte() -> Array:
	var o := []; if not da(): return o
	var j := zentrale(); var c: Dictionary = j.current
	if not c.is_empty(): o.append(_punkt("ziel", c.art, c.ziel_name, c.hinweis, c.ziel, c.symbol, c.farbe, 0.0, true))
	else: for a: Dictionary in j.board(): o.append(_punkt(a.id, a.art, a.art_name, "%s · %s" % [a.titel, W.geld(a.lohn)], a.ort, a.symbol, a.farbe))
	for w: Dictionary in j.wetten.orte(): if w.offen: o.append(_punkt("wette_" + str(w.id), "wette", w.name, "%s wartet. %s" % [w.wer, w.ziel_text], w.ort, "geld", w.farbe))
	for w: Dictionary in j.markt.wracks(): o.append(_punkt(w.id, "wrack", w.name, "%s, %s" % [W.geld(w.preis), w.ortsname], w.ort, "moped", Color("#c98a4b")))
	for g: Dictionary in j.markt.gesuche(): o.append(_punkt(g.id, "gesuch", "Gesuch: " + str(g.name), g.text, g.ort, "zahnrad", Color("#7fe0c0")))
	var i := 0
	for t: Dictionary in j.sammeln.tipps(): if not t.gefunden: o.append(_punkt("schrott%d" % i, "schrott", "Schrott", t.text, t.ort, "schrott", Color("#8fd0ff"), t.umkreis)); i += 1
	if j.sammeln.wert() > 0: o.append(_punkt("hof", "schrottplatz", "Wertstoffhof", "Dein Rucksack ist %s wert." % W.geld(j.sammeln.wert()), j.sammeln.hof_halt(), "schrott", Color("#8fd0ff"), 0.0, true))
	return o
static func _punkt(id: String, art: String, name: String, text: String, ort: Vector2, symbol: String, farbe: Color, umkreis := 0.0, wichtig := false) -> Dictionary: return {id = id, art = art, name = name, text = text, ort = ort, symbol = symbol, farbe = farbe, umkreis = umkreis, wichtig = wichtig}

static func _post() -> Dictionary: return zentrale().fach("post", {gelesen = []})
static func nachrichten() -> Array:
	var o := []; if not da(): return o
	var j := zentrale(); var g: Array = _post().gelesen
	for q: Dictionary in j.kunden.orders(): if q.status == "offen": o.append(_brief("k" + str(q.id), q.name, "%s Lohn: %s." % [q.text, W.geld(q.lohn)], "kunden", q.id))
	for a: Dictionary in j.board(): if str(a.get("crew", "")) != "": o.append(_brief(a.id, a.kunde, "%s %s, %s km." % [a.text, W.geld(a.lohn), W.komma(a.km)], "jobs", a.id))
	for q: Dictionary in j.markt.gesuche(): if q.moeglich: o.append(_brief("g" + str(q.id), q.kunde, q.text, "markt", q.id))
	for w: Dictionary in j.markt.wracks(): if w.scheune: o.append(_brief("w" + str(w.id), w.verkaeufer, "%s %s" % [w.text, "Kostet %s." % W.geld(w.preis)], "markt", w.id))
	var v: Dictionary = j.sponsoren.vertrag(); if not v.is_empty() and not v.pflicht_ok: o.append(_brief("s%s%d" % [v.id, j.tag], v.name, "Denk an deinen Vertrag: %s" % v.pflicht, "sponsor", v.id))
	if bool(j.spaet.fach().get("nachricht", false)): o.append(_brief("unbekannt", j.spaet.NACHRICHT.wer, j.spaet.NACHRICHT.text, "schuppen", ""))
	for e: Dictionary in Best.hol().da(): o.append(_brief("p%d" % e.nr, "Paketdienst", "Dein Paket ist da: %s%s. Es liegt in deiner Garage." % [e.name, " für %s" % Best.kurz(e.moped) if e.moped != "" else ""], "teile", e.nr))
	var fr := _baum().get_first_node_in_group("kumpels"); if fr: for q: Dictionary in fr.post(): o.append(_brief(q.id, q.wer, q.text, "freund", ""))
	for q: Dictionary in o: q.neu = not q.id in g and not (q.id == "unbekannt" and bool(_game().state.get("werkstatt_entdeckt", false)))
	o.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.neu and not b.neu); return o
static func _brief(id: String, wer: String, text: String, app: String, ziel: Variant) -> Dictionary: return {id = id, wer = wer, text = text, app = app, ziel = str(ziel), neu = true}
static func gelesen(id: String) -> void:
	if not da(): return
	var g: Array = _post().gelesen; if id in g: return
	g.push_front(id); while g.size() > 60: g.pop_back()
	zentrale().melden()
static func alle_gelesen() -> void: for q: Dictionary in nachrichten(): gelesen(q.id)
static func zahlen() -> Dictionary:
	if not da(): return {jobs = 0, markt = 0, nachrichten = 0, mopeds = 0, teile = 0}
	var j := zentrale(); return {jobs = j.board().filter(func(o: Dictionary) -> bool: return o.dabei).size() if j.current.is_empty() else 0, markt = j.markt.gesuche().filter(func(q: Dictionary) -> bool: return q.moeglich).size(), nachrichten = nachrichten().filter(func(q: Dictionary) -> bool: return q.neu).size(), mopeds = pannenhilfe().defekte.size(), teile = Best.hol().da().size()}

# ------------------------------------------------------------------ Knoepfe
static func tu(was: String, id := "", wert: Variant = null) -> Dictionary:
	if not da(): return {ok = false, text = "Starte erst ein Spiel."}
	var j := zentrale(); var m: Node = null; var ok := false; var text := ""
	for n: String in ["markt", "kunden", "sponsoren", "betrieb", "spaet"]: j.get(n).set("meldung", "")
	j.meldung = ""
	match was:
		"annehmen": m = j; ok = j.accept(id)
		"abbrechen":
			var c := laeuft(); ok = not c.is_empty(); text = "" if ok else "Du hast gerade keinen Auftrag."
			if ok: match str(c.von):
				"job": j.cancel()
				"mission": missionen_knoten().abort()
				"wette": j.wetten.abbrechen()
		"mission": var mi := missionen_knoten(); ok = mi != null and mi.start(id); text = "" if ok else ("Mach erst fertig, was gerade läuft." if not laeuft().is_empty() else "Das geht gerade nicht.")
		"kunde_annehmen": m = j.kunden; ok = m.annehmen(id)
		"kunde_ablehnen": m = j.kunden; m.ablehnen(id); ok = true
		"kaufen": m = j.markt; ok = m.buy(id)
		"verhandeln": m = j.markt; text = m.verhandeln(id, int(wert)); ok = text == "ja"
		"gesuch": m = j.markt; ok = m.gesuch_annehmen(id)
		"teil_verkaufen": m = j.markt; ok = m.sell_part(str(wert) if wert != null else str(_game().state.current), id)
		"moped_verkaufen": m = j.markt; ok = m.sell_bike(id)
		"wrack_verkaufen": m = j.markt; ok = m.wrack_verkaufen(id)
		"wrack_behalten": m = j.markt; ok = m.wrack_behalten(id)
		"sponsor": m = j.sponsoren; ok = m.unterschreiben(id)
		"kuendigen": m = j.sponsoren; ok = not m.vertrag().is_empty(); m.kuendigen()
		"ausbauen": m = j.betrieb; ok = m.kaufen(id)
		"trinkgeld": m = j.spaet; ok = m.trinkgeld(id, int(wert))
		"abschleppen": var v := _panne(); ok = v != null and v.abschleppen(); text = "" if ok else "Gerade kann dich niemand abholen."
		"moped_holen": var f: Node3D = _game().fuss; text = (f.holen() if id == "" or id == str(_game().state.current) else f.bringen(id)) if f else "Gerade nicht."; ok = text == ""
		"ausloesen": var ve: GDScript = load("res://scripts/law/verwahrung.gd"); ok = ve.da(id); text = ve.satz(ve.loesen(id)) if ok else "Das steht nicht bei der Polizei."; _game().save()
		_: return {ok = false, text = "Unbekannt: " + was}
	if not ok and text == "" and m: text = str(m.get("meldung")) if m.get("meldung") != null else ""
	return {ok = ok, text = text}
