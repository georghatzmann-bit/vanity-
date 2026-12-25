extends RefCounted
## Bussgelder: ausrechnen, kassieren, Raten. Rechnet nur, zeigt nichts an (ausser: Meldung, wenn eine Ratenzahlung anfaengt oder fertig ist).
##   tempo(drueber) -> int                    Euro fuer km/h ueber dem Limit
##   blitzer(kmh, limit) -> int               fertiger Betrag fuer Events.speed_camera (3 km/h Toleranz schon abgezogen, 0 = kein Foto)
##   sammeln(akte, neu) -> Array[Dictionary]  Verstoesse waehrend Beobachtung/Verfolgung merken; je Art zaehlt der schlimmste
##   flucht(stufe) -> Dictionary              Verstoss "nicht angehalten" (Stufe 1..3)
##   berechnen(verstoesse) -> {summe, posten: [{id, text, betrag, spruch}]}
##   kassieren(summe) -> {summe, bezahlt, offen, raten: bool, text}
##   offen() -> int · abbezahlen() -> int     Restschuld ansehen / auf einmal zahlen
##
## Spielregel: Strafen tun weh, machen aber nie pleite. Auf einmal gehen hoechstens 60 % des Geldes weg und 10 € bleiben immer uebrig.
## Der Rest laeuft als Rate: Von jeder Einnahme geht ein Viertel ab. Vorbild fuer die Abstufung ist der echte Bussgeldkatalog, die Hoehe ist halbiert, weil auch der Lohn im Spiel kleiner ist (0.2.1).
const Texte := preload("res://scripts/law/texte.gd")
const TEMPO := [[10, 15], [15, 20], [20, 30], [25, 50], [30, 70], [40, 95], [50, 130], [60, 165], [70, 200]]
const TEMPO_MAX := 225
## Betrag je Schwere 1, 2, 3
const TABELLE := {
	kennzeichen = [20, 25, 30], anmeldung = [45, 55, 65], ablauf = [15, 20, 30], umbau = [30, 45, 70], licht = [10, 15, 15], wheelie = [20, 30, 45],
	gehweg = [20, 30, 35], gegenrichtung = [20, 25, 35], sirene = [15, 20, 25], unterlicht = [10, 10, 15], blinker = [5, 10, 10], spiegel = [5, 10, 10], ruecklicht = [10, 10, 15], lesbar = [5, 10, 10], flucht = [45, 80, 120],
	stoppie = [10, 15, 25], drift = [15, 20, 25], gegenspur = [20, 25, 45], wiese = [10, 15, 20], rot = [30, 45, 60], vorfahrt = [20, 30, 45], laut = [10, 15, 20], gefaehrdet = [20, 30, 45], rempler = [20, 30, 45], unfallflucht = [45, 70, 100]}
const SONST := [15, 25, 40]
const HOECHST := 300                 ## mehr kostet eine Kontrolle nie
const NOTGROSCHEN := 10              ## bleibt immer uebrig
const AUF_EINMAL := 0.6              ## hoechstens dieser Anteil des Geldes sofort
const RATE := 0.25                   ## Anteil jeder Einnahme
const SCHULD_MAX := 400              ## darueber wird erlassen

static var _dran := false

static func _akte() -> Dictionary:
	var s: Dictionary = Game.state
	if not s.get("recht") is Dictionary: s.recht = {offen = 0, gezahlt = 0, kontrollen = 0, sauber = 0}
	return s.recht

static func anschliessen() -> void:
	if _dran: return
	_dran = true; Events.money_changed.connect(_einnahme, CONNECT_DEFERRED)       # verzoegert, damit das HUD die Buchungen in der richtigen Reihenfolge sieht

static func tempo(drueber: float) -> int:
	if drueber <= 0.0: return 0
	for t: Array in TEMPO: if drueber <= float(t[0]): return int(t[1])
	return TEMPO_MAX

static func blitzer(kmh: float, limit: float) -> int: return 0 if limit <= 0.0 else tempo(floorf(kmh - 3.0 - limit))

static func flucht(stufe := 1) -> Dictionary:
	var s := clampi(stufe, 1, 3); return {id = "flucht", text = "Nicht angehalten", schwere = s, wert = 0.0, sicht = 0.0}

static func betrag(v: Dictionary) -> int:
	if str(v.get("id", "")) == "tempo": return tempo(float(v.get("wert", 11.0)))
	return int((TABELLE.get(str(v.get("id", "")), SONST) as Array)[clampi(int(v.get("schwere", 1)), 1, 3) - 1])

static func sammeln(akte: Array, neu: Array) -> Array[Dictionary]:
	var o: Array[Dictionary] = []; var ort := {}
	for l: Array in [akte, neu]:
		for v: Dictionary in l:
			var k := str(v.get("id", "sonst"))
			if not ort.has(k): ort[k] = o.size(); o.append(v.duplicate()); continue
			var a := o[ort[k]]
			if int(v.get("schwere", 1)) > int(a.get("schwere", 1)) or float(v.get("wert", 0.0)) > float(a.get("wert", 0.0)): o[ort[k]] = v.duplicate()
	return o

static func berechnen(liste: Array) -> Dictionary:
	var posten: Array[Dictionary] = []; var hoch := 0; var alle := 0
	for v: Dictionary in sammeln([], liste):
		var b := betrag(v); hoch = maxi(hoch, b); alle += b
		var topf := "karte_" + str(v.get("id", "sonst")); if not Texte.T.has(topf): topf = "karte_sonst"
		posten.append({id = v.get("id", "sonst"), text = str(v.get("text", "Verstoß")), betrag = b, spruch = Texte.hole(topf, {wert = roundi(float(v.get("wert", 0.0))), limit = roundi(float(v.get("limit", 50.0)))})})
	posten.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.betrag > b.betrag)
	# Das Teuerste zaehlt voll, alles andere halb - wie bei echten Kontrollen wird nicht einfach zusammengezaehlt
	var summe := 0
	for i in posten.size():
		if i > 0: posten[i].betrag = int(posten[i].betrag) / 2
		posten[i].betrag = mini(int(posten[i].betrag), HOECHST - summe); summe += int(posten[i].betrag)
	return {summe = summe, posten = posten}

static func offen() -> int: return int(_akte().get("offen", 0))

static func kassieren(summe: int) -> Dictionary:
	anschliessen()
	if summe <= 0: return {summe = 0, bezahlt = 0, offen = offen(), raten = false, text = ""}
	var a := _akte(); var geld := int(Game.state.get("money", 0))
	var jetzt := clampi(mini(int(geld * AUF_EINMAL), geld - NOTGROSCHEN), 0, summe)
	var rest := summe - jetzt; a.offen = mini(int(a.get("offen", 0)) + rest, SCHULD_MAX); a.gezahlt = int(a.get("gezahlt", 0)) + jetzt
	if jetzt > 0: _buchen(-jetzt, "Bußgeld")
	return {summe = summe, bezahlt = jetzt, offen = int(a.offen), raten = rest > 0, text = Texte.hole("raten", {bezahlt = jetzt, offen = int(a.offen)}) if rest > 0 else ""}

## Betrag ohne Strafe auf die Rechnung setzen (Moped ausgeloest, aber kein Geld da)
static func anschreiben(n: int) -> void: anschliessen(); var a := _akte(); a.offen = mini(int(a.get("offen", 0)) + maxi(0, n), SCHULD_MAX)

static func abbezahlen() -> int:
	var a := _akte(); var n := mini(offen(), int(Game.state.get("money", 0)))
	if n > 0: _tilgen(a, n)
	return n

static func _einnahme(_stand: int, d: int) -> void:
	if d <= 0 or not Game.state.has("money"): return
	var a := _akte()
	if int(a.get("offen", 0)) > 0: _tilgen(a, clampi(roundi(d * RATE), 1, mini(int(a.offen), int(Game.state.money))) if int(Game.state.money) > 0 else 0)

static func _tilgen(a: Dictionary, n: int) -> void:
	if n <= 0: return
	a.offen = int(a.offen) - n; a.gezahlt = int(a.get("gezahlt", 0)) + n; _buchen(-n, "Rate fürs Bußgeld")
	if int(a.offen) <= 0: Events.toast.emit("Abbezahlt", Texte.hole("raten_fertig"), "ok")

## Geld bewegen; das Kontobuch (jobs/konto.gd) bekommt eine Beschriftung, falls es laeuft.
static func _buchen(d: int, text: String) -> void:
	beschriften(text, "strafe"); Game.add_money(d)

static func beschriften(text: String, art: String) -> void:
	for n: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("konto"): if n.has_method("merke"): n.merke(text, art)
