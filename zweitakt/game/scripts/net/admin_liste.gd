extends RefCounted
## BEFEHLE DES ADMINS (net/admin.gd). Eine Tabelle fuer alle: Panel, Pruefung beim Gastgeber, Wirkungs-Knoten und Show.
##   BEFEHLE[id] = {name, text, art = "alle"|"einer"|"beide", werte = [[Wert, Name], ...] oder [], sek = Dauer (0 = einmalig), gruppe, show = darf in der Show von selbst kommen,
##                  knoten = "spieler" (fx/admin_spieler.gd) | "show" (fx/admin_show.gd) | "kern" (net/admin.gd)}
##   dazu, wo noetig: text_frei = Zeichen (der Wert ist freier Text) · echt = nur mit Admin-Code, nicht mit geliehenen Rechten · pause = {Wert: Sekunden bis zum naechsten Mal} · feld = Sachen im selben Feld loesen einander ab
##   GRUPPEN = Reihenfolge der Ueberschriften im Panel · nach_gruppen() -> [[Gruppe, [id, ...]], ...] · wert(id, x) -> der Wert aus der Liste oder null · wert_name(id, x) -> "Groß"
const GRUPPEN: Array[String] = ["Live-Event", "Geschenke", "Himmel", "Effekte", "Spaß", "Spieler", "Ansage"]
const BEFEHLE := {
	enthuellung = {name = "Enthüllung", text = "Das große Live-Event mit vier Maschinen, 98 Sekunden. Danach startet der Admin Abuse von selbst.", art = "alle", werte = [["alle", "Alle bekommen alle vier"], ["zeigen", "Nur zeigen"]], sek = 100.0, gruppe = "Live-Event", show = false, knoten = "show", echt = true, pause = {alle = 20.0, zeigen = 20.0}},
	countdown = {name = "Countdown", text = "Groß im Bild. Bei null knallt es.", art = "alle", werte = [[10, "10 s"], [30, "30 s"], [60, "1 min"], [300, "5 min"]], sek = 12.0, gruppe = "Live-Event", show = false, knoten = "show"},
	treffpunkt = {name = "Alle treffen sich", text = "Holt alle an einen Ort.", art = "beide", werte = [["markt", "Marktplatz"], ["mcd", "McDonald's"], ["esso", "Esso"]], sek = 0.0, gruppe = "Live-Event", show = false, knoten = "spieler"},
	musik = {name = "Musik für alle", text = "Läuft bei allen gleichzeitig.", art = "alle", werte = [["beats", "Beats"], ["elektro", "Elektro"], ["rock", "Rock"], ["jagd", "Action"]], sek = 90.0, gruppe = "Live-Event", show = false, knoten = "show"},
	licht = {name = "Scheinwerfer", text = "Ein Lichtkegel folgt ihm überall hin.", art = "beide", werte = [], sek = 40.0, gruppe = "Live-Event", show = true, knoten = "show"},
	farbe = {name = "Farbfilter", text = "So sieht die Welt bei allen aus.", art = "alle", werte = [["sw", "Grau"], ["film", "Film"], ["nachtsicht", "Nachtsicht"], ["bunt", "Bunt"], ["pixel", "Pixel"]], sek = 45.0, gruppe = "Effekte", show = true, knoten = "show"},
	regnet = {name = "Es regnet", text = "Hüpft überall herum. Tut keinem weh.", art = "alle", werte = [["baelle", "Bälle"], ["donuts", "Donuts"], ["enten", "Enten"]], sek = 40.0, gruppe = "Effekte", show = true, knoten = "show"},
	ufo = {name = "Ufo", text = "Kreist über dem Ort und leuchtet herunter.", art = "alle", werte = [], sek = 50.0, gruppe = "Effekte", show = true, knoten = "show"},
	beben = {name = "Erdbeben", text = "Alles wackelt und grummelt.", art = "alle", werte = [], sek = 10.0, gruppe = "Effekte", show = true, knoten = "show"},
	geldregen = {name = "Geldregen", text = "Scheine fallen vom Himmel. Einsammeln!", art = "alle", werte = [["klein", "50 €"], ["mittel", "150 €"], ["gross", "500 €"]], sek = 30.0, gruppe = "Geschenke", show = true, knoten = "show"},
	geld_mal = {name = "Mehr Geld", text = "Alles, was man verdient, zählt mehrfach.", art = "alle", werte = [[2, "Doppelt"], [5, "Fünffach"]], sek = 300.0, gruppe = "Geschenke", show = true, knoten = "show"},
	paket = {name = "Überraschungspaket", text = "Jeder bekommt ein Teil für sein Moped.", art = "alle", werte = [["normal", "Normal"], ["selten", "Selten"], ["legendaer", "Legendär"]], sek = 0.0, gruppe = "Geschenke", show = true, knoten = "show", pause = {legendaer = 60.0}},
	geld = {name = "Geld schenken", text = "Kommt sofort aufs Konto.", art = "beide", werte = [[50, "50 €"], [200, "200 €"], [1000, "1000 €"]], sek = 0.0, gruppe = "Geschenke", show = false, knoten = "spieler"},
	volltank = {name = "Volltanken", text = "Tank voll, Moped heil, Motor kalt.", art = "beide", werte = [], sek = 0.0, gruppe = "Geschenke", show = true, knoten = "spieler"},
	feuerwerk = {name = "Feuerwerk", text = "Großes Feuerwerk über allen.", art = "alle", werte = [], sek = 25.0, gruppe = "Himmel", show = true, knoten = "show"},
	boellerregen = {name = "Böllerregen", text = "Es knallt überall. Tut keinem weh.", art = "alle", werte = [], sek = 12.0, gruppe = "Himmel", show = true, knoten = "show"},
	disco = {name = "Disco", text = "Der Himmel wechselt die Farbe.", art = "alle", werte = [], sek = 40.0, gruppe = "Himmel", show = true, knoten = "show", feld = "licht"},
	wetter = {name = "Wetter", text = "Für 3 Minuten, dann wie vorher.", art = "alle", werte = [["sonne", "Sonne"], ["regen", "Regen"], ["nebel", "Nebel"], ["gewitter", "Gewitter"]], sek = 180.0, gruppe = "Himmel", show = true, knoten = "show"},
	zeit = {name = "Uhrzeit", text = "Für 3 Minuten, dann wie vorher.", art = "alle", werte = [["morgen", "Morgen"], ["mittag", "Mittag"], ["abend", "Abend"], ["nacht", "Nacht"]], sek = 180.0, gruppe = "Himmel", show = true, knoten = "show"},
	rakete = {name = "Rakete", text = "Hoch in die Luft und am Schirm zurück.", art = "beide", werte = [], sek = 14.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "koerper"},
	umwerfen = {name = "Umwerfen", text = "Fällt einfach um. Nichts geht kaputt.", art = "beide", werte = [], sek = 0.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	ballon = {name = "Ballon", text = "Der Kopf wird ein Ballon, er schwebt.", art = "beide", werte = [], sek = 15.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "koerper"},
	verkehrt = {name = "Verkehrt", text = "Links ist rechts und rechts ist links.", art = "beide", werte = [], sek = 10.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	kaefig = {name = "Käfig", text = "10 Sekunden eingesperrt.", art = "beide", werte = [], sek = 10.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "koerper"},
	winzig = {name = "Winzig", text = "Fahrer und Moped werden ganz klein.", art = "beide", werte = [], sek = 30.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "groesse"},
	riesig = {name = "Riesig", text = "Fahrer und Moped werden riesengroß.", art = "beide", werte = [], sek = 30.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "groesse"},
	dickkopf = {name = "Dickkopf", text = "Eine Minute lang ein großer Kopf.", art = "beide", werte = [], sek = 60.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	turbo = {name = "Turbo", text = "Doppelte Leistung, nichts geht kaputt.", art = "beide", werte = [], sek = 60.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	mond = {name = "Mond", text = "Sprünge gehen hoch und weit.", art = "beide", werte = [], sek = 40.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	eis = {name = "Einfrieren", text = "8 Sekunden im Eisblock.", art = "beide", werte = [], sek = 8.0, gruppe = "Spaß", show = true, knoten = "spieler", feld = "koerper"},
	hopser = {name = "Hopser", text = "Springt aus dem Stand hoch.", art = "beide", werte = [], sek = 0.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	schub = {name = "Anschub", text = "Ein kräftiger Stoß nach vorn.", art = "beide", werte = [], sek = 0.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	glatteis = {name = "Glatteis", text = "Die Reifen halten kaum noch.", art = "beide", werte = [], sek = 25.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	hupen = {name = "Hupkonzert", text = "Bei allen hupt es durcheinander.", art = "alle", werte = [], sek = 0.0, gruppe = "Spaß", show = true, knoten = "spieler"},
	hierher = {name = "Herholen", text = "Holt ihn neben dich.", art = "beide", werte = [], sek = 0.0, gruppe = "Spieler", show = false, knoten = "spieler"},
	hin = {name = "Hinspringen", text = "Du springst neben ihn.", art = "einer", werte = [], sek = 0.0, gruppe = "Spieler", show = false, knoten = "kern"},
	sterne = {name = "Polizei", text = "Sterne weg oder alle Sterne.", art = "beide", werte = [["weg", "0 Sterne"], ["voll", "5 Sterne"]], sek = 0.0, gruppe = "Spieler", show = false, knoten = "spieler"},
	kick = {name = "Rauswerfen", text = "Nimmt ihn aus der Runde.", art = "einer", werte = [], sek = 0.0, gruppe = "Spieler", show = false, knoten = "kern"},
	admin_an = {name = "Admin machen", text = "Darf dann auch alles, nur für diese Runde.", art = "einer", werte = [], sek = 0.0, gruppe = "Spieler", show = false, knoten = "kern", echt = true},
	admin_aus = {name = "Admin wegnehmen", text = "Darf danach nichts mehr.", art = "einer", werte = [], sek = 0.0, gruppe = "Spieler", show = false, knoten = "kern", echt = true},
	nachricht = {name = "Nachricht", text = "Groß im Bild bei allen.", art = "alle", werte = [], text_frei = 80, sek = 7.0, gruppe = "Ansage", show = false, knoten = "kern"},
}
static func hat(id: String) -> bool: return BEFEHLE.has(id)
static func name_(id: String) -> String: return BEFEHLE[id].name if BEFEHLE.has(id) else ""
## Aus dem Netz kommt 2.0 statt 2: Es gilt immer der Wert aus der Liste. null = gibt es nicht
static func wert(id: String, x: Variant) -> Variant:
	for w: Array in BEFEHLE[id].werte:
		if x is String and w[0] is String and x == w[0]: return w[0]
		if (x is int or x is float) and (w[0] is int) and is_equal_approx(float(x), float(w[0])): return w[0]
	return null
static func wert_name(id: String, x: Variant) -> String:
	if not BEFEHLE.has(id): return ""
	for w: Array in BEFEHLE[id].werte: if str(w[0]) == str(x): return w[1]
	return str(x) if BEFEHLE[id].has("text_frei") and x != null else ""
static func nach_gruppen() -> Array:
	var l := []
	for g in GRUPPEN: l.append([g, BEFEHLE.keys().filter(func(id: String) -> bool: return BEFEHLE[id].gruppe == g)])
	return l
## Was in der Show von selbst kommen darf
static func fuer_show() -> Array: return BEFEHLE.keys().filter(func(id: String) -> bool: return BEFEHLE[id].show)
