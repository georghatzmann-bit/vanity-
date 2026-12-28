extends RefCounted
## WERKSTATT FUER DAS AUTO (Opel Rocks): eigene Baugruppen, Woerter und Lackflaechen. umbau.gd und garage.gd fragen hier, sobald das Fahrzeug vier Raeder hat.
##   GRUPPEN wie in umbau.gd · name_(slot) andere Namen als am Moped ("" = wie immer) · hilfe(slot) ein Satz zum Platz · blick(gruppe) wohin die Kamera faehrt · FLAECHEN was man lackieren kann
const GRUPPEN := [
	{id = "akku", name = "Akku", symbol = "akku", text = "Wie weit du kommst und wie schnell er lädt", slots = ["akku", "ladegeraet"]},
	{id = "motor", name = "Motor und Chip", symbol = "motor", text = "Tempo und Kraft", slots = ["drossel", "controller", "motor", "kuehlung"]},
	{id = "raeder", name = "Räder und Reifen", symbol = "reifen", text = "Halt auf der Straße", slots = ["reifen", "felgen"]},
	{id = "bremsen", name = "Bremsen", symbol = "bremsen", text = "Schneller stehen", slots = ["bremsen", "handbremse"]},
	{id = "fahrwerk", name = "Fahrwerk", symbol = "daempfer", text = "Tiefer, härter, weniger Wanken", slots = ["daempfer", "stabi"]},
	{id = "karosserie", name = "Karosserie", symbol = "scheinwerfer", text = "Spoiler, Schweller, Scheiben, Dach", slots = ["spoiler", "verkleidung", "kotfluegel", "unterboden", "scheiben", "gepaeck", "buegel", "spiegel", "kennzeichen"]},
	{id = "licht", name = "Licht und Hupe", symbol = "scheinwerfer", text = "Sehen und gehört werden", slots = ["scheinwerfer", "ruecklicht", "blinker", "unterlicht", "hupe"]},
	{id = "innen", name = "Innenraum", symbol = "lenker", text = "Sitze, Lenkrad, Kleinkram", slots = ["sitzbank", "lenker", "tacho", "innen", "deko"]},
	{id = "musik", name = "Musik", symbol = "hupe", text = "Laut, lauter, Nachbarn", slots = ["musik"]},
	{id = "lack", name = "Lack und Folie", symbol = "pinsel", text = "Farbe, Muster, Schild", slots = ["design"]},
]
const NAMEN := {drossel = "Chip", lenker = "Lenkrad", sitzbank = "Sitze", daempfer = "Federn und Dämpfer", tacho = "Armaturen", buegel = "Bügel", gepaeck = "Dach", verkleidung = "Schweller und Lippen", kotfluegel = "Radläufe", design = "Folie", innen = "Extras innen", deko = "Kleinkram"}
const HILFE := {drossel = "Ab Werk ist bei 45 Schluss. Ein Chip macht mehr auf.", controller = "Gibt dem Motor den Strom.", motor = "Ab Werk hat er rund 8 PS.", akku = "Größer heißt weiter fahren.", ladegeraet = "So schnell ist er wieder voll.", kuehlung = "Hält den Motor kühl, wenn du lange Vollgas fährst.",
	reifen = "Wie viel Halt du hast.", felgen = "14 Zoll, vier Stück.", bremsen = "Wie schnell du wieder stehst.", handbremse = "Zieht nur hinten. Damit fängst du den Drift an.", daempfer = "Tiefer liegt er besser. Bordsteine mag er dann nicht.", stabi = "Damit er in Kurven nicht so wankt.",
	spoiler = "Sieht schnell aus.", verkleidung = "Unten rum breiter.", kotfluegel = "Über den Rädern.", unterboden = "Schützt den Akku von unten.", scheiben = "Vorn und an den Türen erlaubt das keiner.", gepaeck = "Was oben drauf kommt.", buegel = "Schützt beim Anecken.", spiegel = "Einer muss dran sein.", kennzeichen = "Hängt nur hinten. Ohne darfst du nicht auf die Straße.",
	scheinwerfer = "Damit du nachts etwas siehst.", ruecklicht = "Ohne sieht dich hinten keiner.", blinker = "Vorn und hinten.", unterlicht = "Buntes Licht unter dem Auto.", hupe = "Leise ist anders.", sitzbank = "Zwei Plätze, mehr gibt es nicht.", lenker = "Das hast du immer in der Hand.", tacho = "Was dir das Auto anzeigt.", innen = "Licht, Matten, Ablage.", deko = "Muss nicht, macht Spaß.", musik = "Hört man auch draußen.", design = "Kommt über den Lack und geht wieder ab."}
const BLICK := {akku = "unten", motor = "vorn", raeder = "rad", bremsen = "rad", fahrwerk = "seite", karosserie = "ganz", licht = "lampe", innen = "cockpit", musik = "heck", lack = "ganz"}
## Wie BEREICHE in garage.gd: Farbe, Name, Preis, Blick
const FLAECHEN := [["lack", "Karosserie", 180, "ganz"], ["lack2", "Dach", 60, "dach"], ["felge", "Felgen", 40, "rad"], ["sitz", "Sitze", 45, "sitze"]]
## Hier gibt es keine Balken, nur Aussehen oder Klang
const OHNE_WERTE := ["musik", "innen", "scheiben", "unterboden"]
static func name_(slot: String) -> String: return NAMEN.get(slot, "")
static func hilfe(slot: String) -> String: return HILFE.get(slot, "")
static func blick(gruppe: String) -> String: return BLICK.get(gruppe, "ganz")
