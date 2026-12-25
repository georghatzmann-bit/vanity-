extends RefCounted
## FUNKSPRUECHE der Einsatzfahrt: kurz, wie echter Funk. {w} = Rufname, {s} = Strasse, {r} = Himmelsrichtung
const T := {
	zu_fuss = ["{w}, er läuft zu Fuß weiter, Richtung {r}.", "{w}, Fahrer ist abgestiegen und rennt. {s}."],
	dran_fuss = ["{w}, sehe ihn, {s}.", "{w}, er läuft Richtung {r}.", "{w}, bleibe auf seiner Höhe."],
	weg_fuss = ["{w}, sehe ihn nicht mehr. Zuletzt {s}, zu Fuß.", "{w}, er ist zwischen den Häusern weg."],
	wieder_fuss = ["{w}, da läuft er. {s}.", "{w}, sehe ihn wieder, Richtung {r}."],
	moped_da = ["{w}, sein Moped steht hier, {s}. Bitte abholen lassen.", "Leitstelle: Moped {s} wird abgeholt."],
	moped_ohne = ["{w}, {s} steht ein Moped ohne gültiges Kennzeichen. Bitte abholen lassen.", "Leitstelle: Moped ohne Kennzeichen, {s}. Wird abgeholt."],
	flucht = ["{w}, Moped flüchtet, {s}, Richtung {r}.", "Hier {w}, Fahrer hält nicht an. {s}, Richtung {r}.", "{w} an alle: Verfolgungsfahrt Richtung {r}."],
	dran = ["{w}, bin dran. {s}, Richtung {r}.", "{w}, Sichtkontakt, {s}.", "{w}, fährt weiter Richtung {r}.", "{w}, bleibe dahinter."],
	feld = ["{w}, er fährt ins Feld. Richtung {r}.", "{w}, Feldweg, Richtung {r}. Komme schlecht hinterher."],
	fussweg = ["{w}, er nimmt den Fußweg. Ich komme da nicht durch.", "{w}, Fußweg Richtung {r}. Fangt ihn am anderen Ende ab."],
	zweite = ["{w}, verstanden, fahre zu.", "{w}, bin unterwegs. Komme über {s}.", "Leitstelle: {w} fährt zu."],
	abfangen = ["{w}, schneide ihm den Weg ab, {s}.", "{w}, fahre vor, {s}.", "{w}, bin gleich vor ihm."],
	davor = ["{w}, bin vor ihm. Werde langsamer.", "{w}, setze mich davor.", "{w}, bremse ihn aus. Bleibt hinten dran."],
	sperre = ["{w}, stehe quer, {s}.", "{w}, Sperre steht.", "{w}, {s} ist dicht."],
	kraftrad = ["Leitstelle: Kraftrad fährt zu.", "{w}, Kraftrad kommt dazu."],
	aussen = ["{w}, übernehme den Ortsausgang, {s}.", "{w}, warte außen."],
	alle = ["Leitstelle an alle: Verfolgungsfahrt, {s}. Alle freien Wagen.", "Leitstelle: alle Kräfte Richtung {r}."],
	weg = ["{w}, Sicht verloren. Zuletzt {s}, Richtung {r}.", "{w}, habe ihn nicht mehr. Zuletzt Richtung {r}."],
	suche = ["{w}, sehe Nähe {s} nach.", "{w}, fahre {s} ab.", "{w}, suche weiter."],
	warte = ["{w}, stehe Höhe {s}.", "{w}, bleibe hier stehen und schaue."],
	gehoert = ["{w}, ich höre ihn. Nähe {s}.", "{w}, Motorgeräusch Richtung {r}."],
	wieder = ["{w}, da ist er. {s}, Richtung {r}.", "{w}, Sichtkontakt, Richtung {r}."],
	verloren = ["Leitstelle: Suche beendet. Beschreibung geht an alle.", "{w}, nichts gefunden. Wir halten die Augen offen."],
	erkannt = ["{w}, Moped passt zur Fahndung. Ich halte an.", "{w}, das ist er von vorhin."],
	gestellt = ["{w}, Fahrer steht. {s}.", "{w}, haben ihn."],
	umgedreht = ["{w}, der dreht vor uns um. Den schauen wir uns an."],
	knall = ["{w}, Knall Nähe {s}. Sehe nach.", "{w}, Knallgeräusch. Fahre hin."]}
const NAME := ["Heckengäu 1", "Heckengäu 2", "Heckengäu 3", "Kraftrad 1", "Heckengäu 4"]
const RI := ["Norden", "Nordosten", "Osten", "Südosten", "Süden", "Südwesten", "Westen", "Nordwesten"]
var _alt := {}
static func richtung(v: Vector2) -> String: return RI[posmod(roundi(atan2(v.x, -v.y) / (TAU / 8.0)), 8)]
static func rufname(nr: int) -> String: return NAME[clampi(nr, 0, NAME.size() - 1)]
## Spruch holen (nie zweimal derselbe hintereinander). Ohne Strassennamen einer, der keinen braucht
func hole(topf: String, nr: int, strasse: String, ri: Vector2) -> String:
	var l: Array = (T.get(topf, T.dran) as Array).duplicate()
	if strasse == "": var o := l.filter(func(x: String) -> bool: return not x.contains("{s}")); if not o.is_empty(): l = o
	var i := randi() % l.size(); if l.size() > 1 and l[i] == _alt.get(topf, ""): i = (i + 1) % l.size()
	_alt[topf] = l[i]; return str(l[i]).format({w = rufname(nr), s = strasse if strasse != "" else "hier", r = richtung(ri)})
