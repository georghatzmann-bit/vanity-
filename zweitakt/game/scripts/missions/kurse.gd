extends RefCounted
## RENNSTRECKEN auf echten Heimsheimer Strassen. Benutzt von Missionen, Gegnern und dem Mehrspieler.
##   ids() -> Array[String] · info(id) -> {name, text, rund, runden, farbe}
##   strecke(id) -> {id, name, pts: PackedVector2Array (alle 2 m, ganze Fahrt inkl. Runden), m, tore: Array[Dictionary], start: Vector2, dir: Vector2, ziel: Vector2}
##       tor = {i: Punkt in pts, pos: Vector2, dir: Vector2, halb: halbe Breite, art: "tor"|"ziel"}
##   medaillen(id) -> [Bronze, Silber, Gold] in Sekunden (GEMESSEN mit Serien-S51 und nachgemachtem Tastaturfahrer, siehe GEMESSEN)
##   profil(pts, w) -> PackedFloat32Array   fahrbares Tempo je Punkt fuer ein Moped mit Werten w {ps, vmax (m/s), masse, quer, brems}
##   durchfahren(tor, alt, neu) -> bool     wurde das Tor zwischen zwei Positionen durchfahren?
## Alles wird einmal gerechnet und gemerkt.
const Strecke := preload("res://scripts/jobs/strecke.gd")
const SCHRITT := 2.0
const VORLAUF := 7                                ## Punkte vor der Startlinie (Platz fuer die Startaufstellung)
## Sekunden mit Serien-S51 (3,7 PS, 62 km/h), Tasten nur an und aus, 0,2 s Reaktion, am 26.12. mit der ruhigen Lenkung und der neuen Karte gefahren: [ruhig (hoechstens 46 km/h), zuegig (60), alles was geht]
## Bronze = ankommen, egal wann (die Zeit hier ist ruhig + 50 % und dient nur noch den Rennen), Silber = zuegig + 15 %, Gold = alles was geht + 3 %
const GEMESSEN := {
	altstadt = [137.2, 127.1, 122.2], panorama = [123.4, 112.1, 107.3], nord = [187.2, 170.0, 164.2], roemer = [288.8, 263.2, 250.9], a8 = [99.6, 87.2, 82.6], burger = [223.3, 185.2, 174.4],
	wanne = [157.8, 148.5, 143.6], feld = [151.2, 143.3, 138.3], wald = [268.2, 248.7, 239.0], pforz = [100.3, 84.3, 79.0], finale = [378.7, 340.2, 319.4],
}

const KURSE := {
	altstadt = {name = "Altstadtring", text = "Marktplatz, Schloss, Stadtkirche. Eng, holprig, wunderschön.", rund = true, runden = 2, farbe = "#ffb020", via = [[15, 975], [35, 939], [0, 804], [-36, 852], [-77, 869], [-121, 946], [-121, 969]]},
	panorama = {name = "Panoramastraße", text = "Oben am Hang entlang. Bitte nicht die Aussicht genießen.", rund = true, runden = 1, farbe = "#6fd6ff", via = [[540, 531], [690, 520], [820, 533], [870, 630], [700, 655], [466, 675], [450, 632], [475, 575]]},
	nord = {name = "Nordtangente", text = "Vom Supermarkt einmal außenrum. Hier darf der Gasgriff auch mal rechts anschlagen.", rund = true, runden = 1, farbe = "#ff7a4d", via = [[-330, 310], [-450, 285], [-690, 250], [-656, 333], [-637, 484], [-458, 610], [-234, 589], [-270, 420]]},
	roemer = {name = "Römerring", text = "Durchs Gewerbegebiet. Breite Straßen, harte Bordsteine.", rund = true, runden = 2, farbe = "#c58bff", via = [[480, -1160], [600, -1200], [770, -1300], [640, -1360], [500, -1400], [480, -1260]]},
	a8 = {name = "Unter der A8", text = "Unter der Autobahn durch und zurück. Oben Stau, unten du.", rund = false, runden = 1, farbe = "#8fa4ff", via = [[440, -1150], [375, -1200], [420, -1500], [504, -1790], [540, -2000]]},
	burger = {name = "Marktplatz – McDonald's", text = "Die wichtigste Strecke der Stadt. Kalorienbedarf: hoch.", rund = false, runden = 1, farbe = "#ffcf3a", via = [[17, 1010], [0, 804], [-93, 509], [-104, 135], [172, -645], [356, -1141], [440, -1140]]},
	wanne = {name = "Wannen-Runde", text = "Wohngebiet, Sportplatz, Wohngebiet. Bitte leise. Haha.", rund = true, runden = 1, farbe = "#8bd6a4", via = [[330, 402], [470, 250], [625, 170], [730, 205], [830, 290], [730, 350], [690, 470], [600, 530], [480, 490]]},
	feld = {name = "Feldweg-Rallye", text = "Schotter, Erde, Schlaglöcher. Deine Bandscheiben lassen grüßen.", rund = true, runden = 1, farbe = "#d9a066", via = [[545, 1540], [700, 1535], [865, 1510], [868, 1610], [705, 1672], [765, 1850], [695, 1870], [610, 1690]]},
	wald = {name = "Mittelberg-Rallye", text = "Waldwege am Mittelberg. Wildschweine haben Vorfahrt.", rund = true, runden = 1, farbe = "#5fbf7a", via = [[-165, -745], [-330, -930], [-430, -1200], [-370, -1600], [-225, -1745], [-150, -1600], [-20, -1440], [20, -1280]]},
	pforz = {name = "Pforzheimer Straße", text = "Lange Gerade in den Wald. Hier trennt sich die Serie vom Rest.", rund = false, runden = 1, farbe = "#ff5a7a", via = [[-765, 385], [-803, 354], [-1080, -60], [-1276, -385], [-1440, -440]]},
	finale = {name = "Heimsheim komplett", text = "Einmal alles. Rathaus, Markt, Schule, Nordtangente. Wer hier gewinnt, hat gewonnen.", rund = true, runden = 1, farbe = "#ffd34d", via = [[15, 975], [59, 1127], [241, 1004], [509, 877], [597, 845], [444, 704], [224, 569], [63, 464], [-93, 509], [-124, 448], [-266, 325], [-566, 245], [-656, 333], [-637, 484], [-376, 752], [-310, 889], [-121, 969]]},
}
static var _s := {}
static var _m := {}

static func ids() -> Array: return KURSE.keys()
static func info(id: String) -> Dictionary: return KURSE.get(id, {})

static func strecke(id: String) -> Dictionary:
	if _s.has(id): return _s[id]
	var k: Dictionary = KURSE[id]; var g: Node = Strecke._geo(); var netz := []
	for v: Array in k.via:
		var n := Strecke.naechste(Vector2(v[0], v[1]), 120.0); netz.append(n.get("pos", Vector2(v[0], v[1])))
	if k.rund: netz.append(netz[0])
	var roh := PackedVector2Array()
	for i in netz.size() - 1:
		for p: Vector2 in Strecke.route(netz[i], netz[i + 1]).pts:
			if roh.size() == 0 or roh[-1].distance_squared_to(p) > .25: roh.append(p)
	roh = _ohne_stummel(roh)
	if k.rund: roh.append(roh[0])
	var runde := Strecke.gleich(roh, SCHRITT); var pts := PackedVector2Array()
	for r in int(k.runden): for i in runde.size(): if r == 0 or i > 0: pts.append(runde[i])
	if k.rund: for i in range(1, VORLAUF + 6): pts.append(runde[i])                          # ueber die Linie hinaus, damit das Ziel mitten auf der Strasse liegt
	var ende := pts.size() - 6 if k.rund else pts.size() - 5
	var m := (ende - VORLAUF) * SCHRITT; var anz := clampi(roundi(m / 135.0), 6, 34); var tore := []; var brei := {}
	for t in range(1, anz + 1):
		var i := VORLAUF + roundi(float(ende - VORLAUF) * t / anz)
		if t < anz:                                                                               # lieber auf einem geraden Stueck stehen als mitten in der Kurve
			var best := i; var bw := 9.0
			for o in range(-14, 15):
				var q := clampi(i + o, 6, pts.size() - 7); var w := absf((pts[q] - pts[q - 5]).angle_to(pts[q + 5] - pts[q])) + absf(o) * .006
				if w < bw: bw = w; best = q
			i = best
		var d := (pts[mini(i + 2, pts.size() - 1)] - pts[maxi(i - 2, 0)]).normalized(); var r := g.road_near(pts[i], 12.0, Strecke.erlaubt) as Dictionary
		var w2 := float(g.map.roads[r.road].get("w", 5.0)) if not r.is_empty() else 5.0
		tore.append({i = i, pos = pts[i], dir = d, halb = clampf(w2 * .5 + .9, 3.0, 6.5), art = "ziel" if t == anz else "tor"})
	var o := {id = id, name = k.name, pts = pts, m = m, tore = tore, start = pts[VORLAUF], dir = (pts[VORLAUF + 2] - pts[VORLAUF - 2]).normalized(), ziel = pts[ende], rund = k.rund, runden = k.runden, farbe = Color(str(k.farbe))}
	_s[id] = o; return o

## Wegpunkte neben der Strecke erzeugen kurze Stichfahrten (hin und sofort zurueck). Die werden herausgeschnitten.
static func _ohne_stummel(p: PackedVector2Array) -> PackedVector2Array:
	var fertig := false
	while not fertig:
		fertig = true
		for i in range(1, p.size() - 1):
			var a := p[i] - p[i - 1]; var b := p[i + 1] - p[i]
			if absf(a.angle_to(b)) < 2.9: continue
			if a.length() < b.length(): p.remove_at(i)                                             # zurueck bis zum kuerzeren Ende
			else: p.remove_at(i)
			if i < p.size() and p[i - 1].distance_to(p[i]) < .6: p.remove_at(i)
			fertig = false; break
	return p

static func _a(w: Dictionary, v: float) -> float:
	var x := v / float(w.vmax); return minf(3.4, float(w.ps) * 735.5 * .86 / (float(w.masse) * maxf(v, 2.0))) * maxf(0.0, 1.0 - x * x * x)
static func profil(pts: PackedVector2Array, w: Dictionary) -> PackedFloat32Array:
	var n := pts.size(); var v := PackedFloat32Array(); v.resize(n)
	for i in n:
		var a := pts[maxi(0, i - 3)]; var b := pts[i]; var c := pts[mini(n - 1, i + 3)]; var kr := absf((b - a).angle_to(c - b)) / maxf(1.0, (a.distance_to(b) + b.distance_to(c)) * .5)
		v[i] = minf(float(w.vmax), sqrt(float(w.quer) / maxf(kr, .0008)))
	for i in range(n - 2, -1, -1): v[i] = minf(v[i], sqrt(v[i + 1] * v[i + 1] + 2.0 * float(w.brems) * pts[i].distance_to(pts[i + 1])))
	return v
static func zeiten(pts: PackedVector2Array, w: Dictionary, ab := VORLAUF) -> PackedFloat32Array:   ## Ankunftszeit je Punkt, stehender Start bei "ab"
	var pr := profil(pts, w); var o := PackedFloat32Array(); o.resize(pts.size()); var v := .5; var t := 0.0
	for i in range(ab, pts.size() - 1):
		var d := pts[i].distance_to(pts[i + 1]); var v2 := minf(pr[i + 1], sqrt(v * v + 2.0 * _a(w, v) * d)); t += d / maxf(.6, (v + v2) * .5); v = v2; o[i + 1] = t
	return o
static func medaillen(id: String) -> Array:
	if _m.has(id): return _m[id]
	var g: Array = GEMESSEN[id]; _m[id] = [ceilf(g[0] * 1.5), ceilf(g[1] * 1.15), ceilf(g[2] * 1.03)]; return _m[id]

static func durchfahren(t: Dictionary, alt: Vector2, neu: Vector2) -> bool:
	var d: Vector2 = t.dir; var a := (alt - (t.pos as Vector2)).dot(d); var b := (neu - (t.pos as Vector2)).dot(d)
	if a > 0.0 or b <= 0.0 or alt.distance_to(neu) > 25.0: return false
	var q := alt.lerp(neu, a / minf(a - b, -.0001)); return absf((q - (t.pos as Vector2)).dot(Vector2(-d.y, d.x))) < float(t.halb) + 5.0          # knapp daneben zaehlt auch
## Naechster Punkt auf der Strecke ab i (sucht nur nach vorn und ein kleines Stueck zurueck)
static func naechster(pts: PackedVector2Array, p: Vector2, i: int, weit := 24) -> int:
	var b := clampi(i, 0, pts.size() - 1); var bd := pts[b].distance_squared_to(p)
	for k in range(maxi(0, i - 6), mini(pts.size(), i + weit)): var d := pts[k].distance_squared_to(p); if d < bd: bd = d; b = k
	return b
## Halteplatz fuer Startreihe n (0 = Spieler vorne rechts)
static func aufstellung(s: Dictionary, n: int) -> Array:
	var i := maxi(0, VORLAUF - 1 - int(n / 2.0) * 2); var d: Vector2 = s.dir; var q := Vector2(-d.y, d.x); var seite := 1.15 if n % 2 == 0 else -1.15; return [s.pts[i] + q * seite, d]
