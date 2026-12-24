extends RefCounted
## Alle Auftragsarten mit Regeln und Texten. Neue Art = neuer Eintrag hier, sonst nichts.
##
## von / nach: Suchwoerter fuer Geo.map.pois ("" = zufaellige Wohnhaeuser) · halte: [min, max] Stopps · km: erlaubte Strecke
## zeit: Uhrzeiten [von, bis] · stufe: ab welchem Ruf · platz: so viel Gepaeckplatz braucht die kleinste Fuhre · f: Lohn-Faktor
## Regeln: heiss (kuehlt ab; kalt = true: Eis, das schmilzt) · vorsicht 0..1 (Stoesse zaehlen) · kmh (schneller schadet) · kg (Ladung) · werfen · leih · foto · eile (Zeitlimit-Faktor)
##         crew + vertrauen (Punkte bei 5 Sternen, siehe spaet.gd) · spaet = noetige Vertrauens-Stufe (steht dann nur ueber spaet.gd auf dem Brett, Papiere sind dort egal) · heimlich (Streife darf nichts merken)
##         umbau (Leihmoped ist Tonis Umbau) · durch: [Orte] (Kontrollpunkte zum Durchfahren) · wuensche: [..] statt Zufall
const ARTEN := {
	pizza = {name = "Pizza-Taxi", symbol = "pizza", farbe = "#ff7a3c", von = ["Pizzeria da"], halte = [1, 2], km = [.7, 3.0], zeit = [11, 23], stufe = 1, platz = 1, f = 1.0, schwer = 1, heiss = true, vorsicht = .25, eile = 1.30, ware = "Pizza", abholen = "Pizzeria, Jakob-Hornung-Straße",
		titel = ["{n} Pizza Salami, extra scharf", "Pizza für den Spieleabend", "{n} Familienpizza, sofort", "Hunger im {s}-Eck", "Pizza Hawaii (ja, wirklich)"],
		text = ["Hol die Pizza ab und bring sie heiß zum Kunden. Je länger du brauchst, desto kälter wird sie.", "{k} wartet seit einer halben Stunde und hat schon den Tisch gedeckt. Gib Gas, aber lass den Käse auf der Pizza.", "Der Ofen ist auf Anschlag, die Schachtel dampft. Mit Lieferbox bleibt alles doppelt so lange heiß."]},
	doener = {name = "Döner-Blitz", symbol = "doener", farbe = "#ffb02e", von = ["Kösk", "Chicken Biss"], halte = [1, 2], km = [.6, 2.8], zeit = [10, 24], stufe = 1, platz = 1, f = 1.0, schwer = 1, heiss = true, vorsicht = .1, eile = 1.28, ware = "Döner", abholen = "Imbiss in der Altstadt",
		titel = ["{n}× Döner mit allem", "Dürüm-Notfall", "Einmal scharf, einmal ohne Zwiebeln", "Mittagspause auf der Baustelle", "Döner für {k}"],
		text = ["Alufolie hält warm, aber nicht ewig. Ab in den Rucksack und los.", "{k} hat bis drei gezählt und dann bestellt. Bring den Döner, bevor das Brot weich wird.", "Ganze Schicht hat Hunger. Wer schnell ist, kriegt Trinkgeld."]},
	burger = {crew = "olaf", vertrauen = 2, name = "Burger-Express", symbol = "burger", farbe = "#ffc21a", von = ["McDonald's"], halte = [1, 3], km = [1.4, 4.2], zeit = [7, 24], stufe = 1, platz = 2, f = 1.05, schwer = 2, heiss = true, vorsicht = .2, eile = 1.30, ware = "Burger-Tüte", abholen = "McDonald's an der A8",
		titel = ["{n} Menüs vom McDonald's", "Burger runter ins Städtle", "Milchshake-Mission", "Pommes müssen knusprig sein", "20 Nuggets für {k}"],
		text = ["Einmal vom McDonald's quer durch den Ort. Lange Strecke, gutes Geld. Pommes mögen keine Kälte.", "{k} traut sich nicht aufs Moped. Du schon. Bring die Tüte heil nach Hause.", "Der Shake darf nicht auslaufen: Bordsteine sind dein Feind."]},
	broetchen = {name = "Brötchen-Runde", symbol = "brezel", farbe = "#e9a75a", von = ["Haus des Bäckers"], halte = [3, 5], km = [.7, 3.2], zeit = [5, 9], stufe = 1, platz = 2, f = 1.08, schwer = 1, vorsicht = .1, eile = 1.45, ware = "Brötchentüte", abholen = "Bäcker in der Brunnenstraße",
		titel = ["{n} Haustüren vor dem Frühstück", "Laugenbrezeln, ofenwarm", "Frühschicht für Frühaufsteher"],
		text = ["Die Stadt schläft noch. Leg an jeder Haustür eine Tüte ab, bevor der Kaffee fertig ist.", "Brezeln, Seelen, Körnerbrötchen. Mehrere Haustüren, kurze Wege. Mach keinen Lärm, die Leute schlafen noch."]},
	zeitung = {name = "Zeitung werfen", symbol = "zeitung", farbe = "#7fc4ff", von = ["Wunderlich"], halte = [5, 8], km = [.8, 3.0], zeit = [5, 19], stufe = 1, platz = 1, f = 1.12, schwer = 2, werfen = true, eile = 1.6, ware = "Zeitung", abholen = "Post und Schreibwaren am Marktplatz",
		titel = ["{n} Zeitungen, {n} Treffer?", "Wochenblatt rund um {s}", "Zeitungsjunge gesucht"],
		text = ["Nicht anhalten! Fahr am Haus vorbei und wirf die Zeitung mit [F] vor die Tür. Leuchtet die Marke grün, ist der Moment richtig.", "Je schneller du fährst, desto früher musst du werfen. Volltreffer bringen extra Geld."]},
	paket = {name = "Paketdienst", symbol = "paket", farbe = "#d9a066", von = ["Wunderlich"], halte = [1, 3], km = [.8, 3.6], zeit = [8, 19], stufe = 1, platz = 2, f = 1.06, schwer = 2, vorsicht = .75, eile = 1.55, ware = "Paket", abholen = "Post am Marktplatz",
		titel = ["Achtung, Glas!", "{n} Pakete, eins davon tickt (Wecker)", "Omas Porzellan", "Aquarium-Pumpe für {k}", "Ersatzbildschirm, bitte ganz"],
		text = ["Vorsichtig fahren: Jeder harte Stoß zählt. Bordsteine langsam nehmen, nicht springen.", "Steht dreimal „Vorsicht“ drauf. {k} hört beim Auspacken ganz genau hin.", "Kein Wheelie, kein Sprung, kein Kratzer. Dafür zahlt {k} gut."]},
	apotheke = {name = "Apotheken-Bote", symbol = "kreuz", farbe = "#5fd38a", von = ["Apotheke"], halte = [1, 2], km = [.5, 2.6], zeit = [8, 19], stufe = 1, platz = 1, f = 1.08, schwer = 1, eile = 1.16, ware = "Medizin", abholen = "Apotheke, Mönsheimer Straße", nach = ["Haus Heckengäu", "Haus Sonnenbühl", ""],
		titel = ["Medizin, die nicht warten kann", "Hustensaft für {k}", "Eilrezept"],
		text = ["Hier zählt nur die Zeit. {k} braucht die Medizin jetzt gleich.", "Kleine Tüte, wichtige Fahrt. Fahr flott und sauber."]},
	blumen = {name = "Blumen-Gruß", symbol = "blume", farbe = "#ff6fa8", von = ["Blumenlädle"], halte = [1, 2], km = [.6, 3.0], zeit = [8, 19], stufe = 2, platz = 1, f = 1.10, schwer = 2, vorsicht = .3, kmh = 48, eile = 1.75, ware = "Blumenstrauß", abholen = "Blumenladen, Pforzheimer Straße",
		titel = ["Rosen gegen schlechte Laune", "Blumen zum 80. Geburtstag", "Entschuldigung, die gut riecht"],
		text = ["Über 48 km/h reißt der Fahrtwind die Blüten ab. Fahr schön ruhig.", "{k} hat den Hochzeitstag vergessen. Rette, was zu retten ist – aber langsam, die Blüten sind empfindlich."]},
	torte = {name = "Torten-Transport", symbol = "torte", farbe = "#ffd1e0", von = ["Haus des Bäckers"], nach = ["Stadthalle", "Waldhorn", "Zehntscheune", "Kindergarten Lailberg", "Vereinsgaststätte"], halte = [1, 1], km = [.4, 3.0], zeit = [10, 18], stufe = 2, platz = 3, f = 1.22, schwer = 3, vorsicht = 1.0, kmh = 58, eile = 1.9, ware = "Torte", abholen = "Bäcker in der Brunnenstraße",
		titel = ["Dreistöckige Hochzeitstorte", "Schwarzwälder für 30 Leute", "Torte mit Zuckerfiguren"],
		text = ["Das Schwerste überhaupt: Sahne auf zwei Rädern. Jeder Rumpler macht aus der Torte Pudding.", "Brautpaar wartet, Fotograf wartet, Sahne wartet nicht. Fahr, als wäre der Sattel aus Glas."]},
	getraenke = {name = "Kisten fürs Feuerwehrfest", symbol = "kiste", farbe = "#4aa3ff", von = ["Edeka", "Lidl"], nach = ["Feuerwehr Heimsheim"], halte = [1, 1], km = [.8, 3.4], zeit = [9, 21], stufe = 2, platz = 2, f = 1.15, schwer = 3, vorsicht = .4, kg = 26, eile = 1.7, ware = "Getränkekiste", abholen = "Getränkemarkt",
		titel = ["Das Fest sitzt auf dem Trockenen", "Zwei Kisten Sprudel für die Feuerwehr", "Limo-Nachschub"],
		text = ["Schwere Ladung: Das Moped bremst schlechter und will vorne hoch. Bring die Kisten zum Feuerwehrfest.", "120 Gäste, null Getränke. Die Feuerwehr löscht heute nur Durst."]},
	eilkurier = {name = "Ersatzteil-Eilkurier", symbol = "zahnrad", farbe = "#c8d2dc", von = ["Fidan", "Völter"], nach = ["Tuna Automobile", "Völter", "Esso", "tankpool24", "Tennisclub"], halte = [1, 1], km = [1.3, 4.6], zeit = [7, 20], stufe = 2, platz = 1, f = 1.16, schwer = 2, eile = 1.08, ware = "Ersatzteil", abholen = "Teilelager",
		titel = ["Lichtmaschine, vorgestern gebraucht", "Der Kunde steht schon daneben", "Dichtung für 2 Euro, Eile für 200"],
		text = ["Knappes Zeitlimit. Nimm den kürzesten Weg und lass das Gas stehen.", "Auf der Hebebühne hängt ein Auto ohne Bremse. Der Meister schaut auf die Uhr."]},
	leihmoped = {name = "Leihmoped zurückbringen", symbol = "moped", farbe = "#9be15d", von = ["Stadthalle", "McDonald's", "Sportzentrum Wanne", "Hotel-Gasthof Hirsch", "Krämer"], nach = ["haendler"], halte = [1, 1], km = [.9, 4.6], zeit = [8, 21], stufe = 2, platz = 0, f = 1.10, schwer = 2, vorsicht = .5, leih = true, eile = 1.6, ware = "Leihmoped", abholen = "Leihmoped",
		titel = ["Probefahrt mit Rückgabe", "{m} muss zurück zum Händler", "Stehen gelassen, bitte abholen"],
		text = ["Steig auf das Leihmoped um und bring es zum Zweirad-Händler im Finkenweg. Kratzer zahlst du.", "Der Mieter ist mit dem Bus heim. Jetzt darfst du eine {m} fahren – und wirst dafür noch bezahlt."]},
	nachschub = {name = "Nachschub für McDonald's", symbol = "eis", farbe = "#8fdcff", von = ["Edeka", "Lidl"], nach = ["McDonald's"], halte = [1, 1], km = [1.4, 4.6], zeit = [8, 22], stufe = 1, platz = 2, f = 1.08, schwer = 2, heiss = true, kalt = true, vorsicht = .1, kg = 12, eile = 1.34, crew = "olaf", vertrauen = 5, ware = "Eiswürfel", abholen = "Supermarkt, Kühlregal",
		titel = ["Eiswürfel-Notstand", "Der Drive-in schwitzt", "Kein Eis, keine Cola", "Nachschub, bevor es taut"],
		text = ["Beim McDonald's ist das Eis alle. Bring den Nachschub, bevor er wieder Wasser ist.", "Die Eismaschine streikt, draußen steht die Schlange. Olaf vom McDonald's schaut schon auf die Uhr.", "Zehn Beutel Eiswürfel, hinten drauf. Im Regen schmelzen sie noch schneller. Fahr zu!"]},
	spaet_teile = {name = "Teile für die Spätschicht", symbol = "zahnrad", farbe = "#ff9a3c", von = ["haendler", "Fidan", "Völter", "Tuna Automobile"], nach = ["spaet"], halte = [1, 1], km = [1.2, 5.6], zeit = [7, 22], stufe = 1, platz = 2, f = 1.26, schwer = 2, vorsicht = .6, eile = 1.5, crew = "toni", vertrauen = 8, spaet = 0, ware = "Motorteil", abholen = "Teilelager",
		titel = ["Kurbelwelle, ganz frisch", "Toni braucht einen Zylinder. Sofort.", "Ein Kolben kommt selten allein", "Lager für das Lager"],
		text = ["Hol das Teil ab und bring es zum weißen Schuppen hinter dem McDonald's. Nicht fallen lassen, sonst weint Toni.", "Toni hat den Motor schon offen. Jetzt fehlt nur noch das Teil. Fahr weich, das ist auf den Hundertstel genau geschliffen.", "Auf dem Karton steht „Fritteusen-Ersatzteil“. Ist es nicht. Harte Stöße mag es trotzdem nicht."]},
	spaet_kunde = {name = "Frisch eingestellt", symbol = "schluessel", farbe = "#ff7fd0", von = ["spaet"], halte = [1, 2], km = [1.6, 5.4], zeit = [8, 22], stufe = 1, platz = 1, f = 1.24, schwer = 2, vorsicht = .8, eile = 1.45, crew = "jessi", vertrauen = 8, spaet = 1, ware = "Vergaser", abholen = "Schuppen hinter dem McDonald's",
		titel = ["Vergaser für {k}, perfekt eingestellt", "{n}× Jessis Handarbeit", "Bitte nicht schütteln", "Zündung, auf den Punkt"],
		text = ["Jessi hat eine Stunde daran gedreht. Ein harter Stoß, und sie muss von vorn anfangen. Bring es heil zu {k}.", "{k} wartet auf den Vergaser. Bordsteine langsam, Schlaglöcher gar nicht.", "Rechnung liegt nicht bei. Fragen auch nicht. Nur hinbringen."]},
	spaet_heimlich = {name = "Unauffällige Fuhre", symbol = "frage", farbe = "#b9a2ff", von = ["Stadthalle", "Sportzentrum Wanne", "Krämer", "Reitturniergelände", "Vereinsgaststätte"], nach = ["spaet"], halte = [1, 1], km = [1.4, 5.8], zeit = [20, 5], stufe = 1, platz = 1, f = 1.32, schwer = 3, vorsicht = .2, heimlich = true, eile = 1.7, crew = "olaf", vertrauen = 10, spaet = 1, ware = "Kiste ohne Aufschrift", abholen = "Parkplatz, hintere Ecke",
		titel = ["Die Kiste ohne Aufschrift", "Olaf hat nichts gesagt", "Nachts um die Ecke", "Es ist NUR ein Auspuff"],
		text = ["Bring die Kiste zum Schuppen, ohne dass die Streife auf dich aufmerksam wird. Fahr ruhig und mit Licht.", "Was drin ist? Ein Auspuff. Warum so geheim? Weil Olaf es spannend mag. Halt dich von der Polizei fern.", "Je weniger die Streife von dir sieht, desto besser die Bezahlung. Mit Blaulicht im Rücken geht das Tor nicht auf."]},
	spaet_probe = {name = "Tonis Probefahrt", symbol = "moped", farbe = "#ff5a3c", von = ["spaet"], nach = ["spaet"], durch = ["tankpool24", "Stadthalle", "Lidl", "Edeka", "Sportzentrum Wanne", "Hotel-Gasthof Hirsch", "Krämer"], halte = [1, 1], km = [2.0, 9.0], zeit = [7, 23], stufe = 1, platz = 0, f = 1.22, schwer = 3, vorsicht = .5, leih = true, umbau = true, wuensche = ["vollgas"], eile = 1.6, crew = "toni", vertrauen = 9, spaet = 1, ware = "Tonis Umbau", abholen = "Schuppen hinter dem McDonald's",
		titel = ["Toni hat wieder gebaut: {m}", "Einfahren, aber mit Gefühl", "{m} mit zu viel von allem"],
		text = ["Fahr Tonis neuen Umbau ein: einmal durch die Kontrollpunkte, einmal richtig Vollgas, heil zurück. Achtung, der will vorne hoch.", "„Der läuft wie Serie“, sagt Toni. Dreimal. Mit rotem Kopf. Dreh deine Runde und bring ihn ganz zurück."]},
	ersatzteil = {name = "Teil verkaufen", symbol = "zahnrad", farbe = "#7fe0c0", von = [], nach = [""], halte = [1, 1], km = [.2, 6.0], zeit = [0, 24], stufe = 99, platz = 0, f = 1.0, schwer = 1, vorsicht = .3, eile = 2.4, ware = "Teil", abholen = "", titel = ["Teil verkaufen"], text = ["Bring das Teil zum Käufer. Bezahlt wird bar."]},
	foto = {name = "Fotojob", symbol = "kamera", farbe = "#c792ff", von = [], nach = ["Schlegler Schloß", "Evangelische Stadtkirche", "Zehntscheune", "Graevenitz", "McDonald's", "Hangsofa", "Justizvollzugsanstalt", "Reitturniergelände", "Feuerwehr Heimsheim", "Friedhoftürmle"], halte = [2, 3], km = [.7, 5.5], zeit = [6, 21], stufe = 1, platz = 0, f = 1.0, schwer = 1, foto = true, eile = 2.4, ware = "Foto", abholen = "",
		titel = ["Kalenderbilder: Moped trifft Mittelalter", "Neue Bilder fürs Stadtblatt", "{n} Motive, ein Moped"],
		text = ["Fahr zu jedem Motiv, stell dein Moped davor und drücke [P]. Motiv und Moped müssen aufs Bild.", "Morgens und abends ist das Licht am schönsten. Wer sich einen Wheelie traut, kriegt mehr."]},
}
const KUNDEN := ["Oma Gerda", "Opa Willi", "Kevin mit K", "Tante Ulla", "Trainer Uwe", "Schrauber-Sven", "Hausmeister Horst", "Gärtnerin Rosi", "Bademeister Bernd", "DJ Flo", "Azubi Emil", "Lea und Lou", "Cem vom Fußball", "Yusuf", "Mia aus der Zehnten", "Nachtschicht-Nico", "Kegelclub Alle Neune", "Landjugend Heckengäu", "Lehrerin Anja", "Käpt'n Klaus", "Mechthild vom Chor", "Bauer Eugen", "Svetlana", "Balkon-Bodo", "Yoga-Yvonne", "Zocker-Zoran", "Pferde-Paula", "Grill-Günther"]
## Sonderwuensche: bringen Extra-Trinkgeld
const WUENSCHE := {
	wheelie = {text = "Komm auf dem Hinterrad angefahren!", ok = "Auf dem Hinterrad! Genau so!", nein = "Schade, kein Wheelie.", plus = .22},
	leise = {text = "Bitte leise, das Baby schläft. Die letzten Meter unter 30 und ohne Hupe.", ok = "Danke, es schläft noch.", nein = "Jetzt ist das Baby wach …", plus = .16},
	hupe = {text = "Hup kurz, wenn du da bist. Die Klingel ist kaputt.", ok = "Hab dich gehört!", nein = "Ich hätte dich fast verpasst.", plus = .10},
	vollgas = {text = "Dreh ihn einmal richtig aus: mindestens {v} km/h!", ok = "Ich hab's bis hierher gehört! Herrlich!", nein = "Du hast ihn ja gar nicht ausgedreht!", plus = .24},
	flott = {text = "Wenn du richtig schnell bist, leg ich was drauf.", ok = "Das ging ja fix!", nein = "Na ja, schnell ist anders.", plus = .20}}
const DANKE := {
	5: ["Perfekt! Der Rest ist für dich.", "Du bist die beste Lieferung seit Langem.", "Boah, so schnell? Respekt.", "Dich bestell ich jetzt immer.", "Alles heil, alles da. Spitze!"],
	4: ["Passt, danke dir!", "Gut gemacht.", "Schönes Moped übrigens.", "Fast perfekt. Danke!"],
	3: ["Na ja. Geht schon.", "Bissle spät, aber gut.", "Da ist eine Delle drin … egal."],
	2: ["Das hab ich mir anders vorgestellt.", "Hast du unterwegs Mittag gemacht?", "Oje. Wie sieht das denn aus?"],
	1: ["Das war nix.", "Beim nächsten Mal lauf ich selbst.", "Hat das ein Hund getragen?"]}
const ABHOLEN := {
	pizza = ["Heiß und fettig, los geht's!", "Schachtel gerade halten!"], doener = ["Mit alles und scharf. Fahr!", "Extra Serviette ist drin."], burger = ["Bestellung 71, das bist du!", "Vorsicht, der Shake ist offen."],
	broetchen = ["Noch warm. Vergiss die Seele nicht.", "Die Brezel obendrauf ist für dich."], zeitung = ["Immer auf die Fußmatte zielen!", "Frisch gedruckt. Gut werfen!"], paket = ["Unterschreib hier. Und schön vorsichtig!", "Wenn's klirrt, war's vorher schon kaputt …"],
	apotheke = ["Bitte direkt hinbringen.", "Dreimal täglich. Und einmal schnell."], blumen = ["Nicht rasen, sonst sind es nur noch Stängel.", "Oben ist oben!"], torte = ["Ich hab zwei Tage dran gebacken. ZWEI TAGE.", "Atme nicht zu fest."],
	getraenke = ["Uff. Gut festgezurrt!", "Achtung, beim Bremsen schiebt das."], eilkurier = ["Warum bist du noch hier? Fahr!", "Der Meister wartet schon."], leihmoped = ["Schlüssel steckt. Kratz es nicht an.", "Zieht gut. Zu gut."],
	nachschub = ["Schnell, das tropft schon!", "Zehn Beutel. Zähl lieber nicht nach."], spaet_teile = ["Für wen ist das? Ach, egal.", "Vorsicht, das ist schwerer, als es aussieht."], spaet_kunde = ["Nicht schütteln. Ich merk das.", "Gerade halten. Einfach nur gerade halten."],
	spaet_heimlich = ["Du hast mich nie gesehen.", "Licht an, Mund zu, losfahren."], spaet_probe = ["Der läuft wie Serie! Ganz ehrlich!", "Gas langsam aufmachen. LANGSAM, hab ich gesagt!"]}

static func liste(stufe: int, stunde: float) -> Array:
	var o := []
	for a: String in ARTEN:
		var d: Dictionary = ARTEN[a]
		if d.has("spaet"): continue                                  # nur ueber die Crew
		if int(d.stufe) <= stufe and stunde >= float(d.zeit[0]) and stunde < float(d.zeit[1]): o.append(a)
	return o

static func art(a: String) -> Dictionary: return ARTEN.get(a, {})
static func farbe(a: String) -> Color: return Color(str(ARTEN.get(a, {}).get("farbe", "#ffd34d")))
static func setze(t: String, w: Dictionary) -> String:
	for k: String in w: t = t.replace("{" + k + "}", str(w[k]))
	return t[0].to_upper() + t.substr(1) if t != "" else t
