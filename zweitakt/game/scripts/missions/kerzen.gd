extends Node3D
## SCHNITZELJAGD: 30 goldene Zuendkerzen. gefunden() -> int · hinweis() -> Tipp zur naechsten fehlenden · takt(dt, p)
## Fund: 20 Euro, je 5 Stueck schaltet einen Chaos-Schalter frei, alle 30: 500 Euro.
const Marker := preload("res://scripts/jobs/marker.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const NAH := 2.8
const SICHT := 260.0
const K := [
	[-7, 962, "Neben dem Brunnen am Marktplatz."], [-86, 872, "Zwischen Schloss und Kirche."], [-66, 925, "Hinter der Stadtkirche."], [-30, 822, "Vor der Zehntscheune."], [-112, 800, "Am Rathaus, wo die Nummern gezogen werden."],
	[606, 842, "Vor der Feuerwehr. Nicht in der Ausfahrt parken!"], [455, -1160, "In Riechweite vom McDonald's."], [420, -1218, "Hinter der Tankstelle."], [-262, 392, "Auf dem Lidl-Parkplatz."], [-222, 448, "Beim Edeka, neben den Einkaufswagen."],
	[-420, 440, "Vor der Stadthalle."], [-330, 588, "Am Schulhof."], [648, 300, "Beim Sportzentrum Wanne."], [735, 208, "Oben an der Wanne, am Feldweg."], [-285, 1252, "Beim Händler im Finkenweg."],
	[540, 1540, "Ganz im Süden, wo sich zwei Feldwege treffen."], [868, 1560, "Am Feldweg weit draußen im Südosten."], [700, 1870, "Am südlichsten Zipfel. Nimm Proviant mit."], [1330, 1400, "Kreuzung im Nirgendwo, Südosten."], [-100, -1000, "Im Wald am Mittelberg."],
	[-360, -1600, "Tief im Wald, nordwestlich der JVA."], [0, -1455, "Am Waldrand östlich der JVA."], [-430, -1200, "Waldweg westlich der JVA."], [470, -1665, "Unter der Autobahnbrücke."], [810, -1290, "Am Ende vom Gewerbegebiet."],
	[-1080, -60, "Pforzheimer Straße, weit draußen."], [-650, 330, "Am Kreisel der Nordtangente."], [165, -620, "An der Mönsheimer Straße, beim Blitzer."], [310, 640, "Mitten im Wohngebiet am Hang."], [30, 1190, "Südlich der Altstadt."],
]
var m: Node; var orte: Array[Vector2] = []; var _da := {}; var _t := 0.0

func bau() -> void:
	orte.clear()
	for k: Array in K:                                                             # an den Rand der naechsten oeffentlichen Strasse schieben, nie in ein Haus
		var q := Vector2(k[0], k[1]); var h := Strecke.halt(q, 140.0); var e: Vector2 = h.get("ort", q)
		if not Strecke.im_haus(q, 1.2) and Strecke.naechste(q, 14.0).size() > 0: e = q
		orte.append(e)
func liste() -> Array: return m.fach("kerzen").get_or_add("ids", [])
func hat(i: int) -> bool: return liste().any(func(x: Variant) -> bool: return int(x) == i)
func gefunden() -> int: return liste().size()
func hinweis() -> String:
	for i in K.size(): if not hat(i): return str(K[i][2])
	return "Du hast alle."
func neu() -> void:
	for i: int in _da.keys(): _da[i].queue_free()
	_da.clear()
func takt(dt: float, p: Node3D) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); _t -= dt
	if _t <= 0.0:
		_t = .7
		for i in orte.size():
			var nah := hier.distance_to(orte[i]) < SICHT and not hat(i)
			if nah and not _da.has(i): var k := Marker.make("kerze", Color("#ffcf4a"), ""); k.radius = 0.0; k.saeule = false; k.hoehe = 1.25; add_child(k); k.global_position = Vector3(orte[i].x, Strecke.hoehe(orte[i]), orte[i].y); _da[i] = k
			elif not nah and _da.has(i): _da[i].queue_free(); _da.erase(i)
	for i: int in _da.keys():
		if hier.distance_to(orte[i]) < NAH and absf(p.global_position.y - _da[i].global_position.y) < 3.5: _nimm(i); break
func _nimm(i: int) -> void:
	liste().append(i); if _da.has(i): _da[i].queue_free(); _da.erase(i)
	var n := gefunden(); m.klang("ui_erfolg"); m.zahle(20, "Goldene Zündkerze", "fund")
	var frei: String = m.chaos_.bei(n)
	if n >= K.size(): m.zahle(500, "Alle 30 Zündkerzen", "fund"); Events.toast.emit("Alle 30 Zündkerzen!", "500 € und der Titel „Zündmeister“ gehören dir.", "epic")
	elif frei != "": Events.toast.emit("Chaos-Schalter frei: " + frei, "%d von 30 Zündkerzen. Schalten kannst du an der Zehntscheune." % n, "epic")
	else: Events.toast.emit("Goldene Zündkerze", "%d von 30. Nächster Tipp: %s" % [n, hinweis()], "ok")
	m.leonie.sag("kerze"); Game.save()
