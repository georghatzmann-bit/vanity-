extends RefCounted
## ALLE FREIEN MISSIONEN. Die Geschichte steht in geschichte.gd, die Rennstrecken in kurse.gd, die Zuendkerzen in kerzen.gd.
## art: zeit | rennen | wheelie | kupplung | ziel_wheelie | stunt | mix | tempo | taxi | wild | pommes | flucht | versteck
## kap = so viele Kapitel der Geschichte muessen fertig sein · nach = diese Missionen zuerst · lohn = [Bronze, Silber, Gold] oder [Lohn] · ab_ps = Empfehlung (nur Text)
## ort = Startmarke [x, z] (bei Rennen kommt sie aus der Strecke)
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const ART := {
	zeit = {name = "Zeitrennen", symbol = "flagge", farbe = "#ffb020"}, rennen = {name = "Rennen", symbol = "flagge", farbe = "#ff5a4d"}, wheelie = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"}, kupplung = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"}, ziel_wheelie = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"},
	stunt = {name = "Stunts", symbol = "stern", farbe = "#c58bff"}, mix = {name = "Stunts", symbol = "stern", farbe = "#c58bff"}, tempo = {name = "Topspeed", symbol = "kamera", farbe = "#ffd34d"}, taxi = {name = "Taxi", symbol = "person", farbe = "#8bd6a4"}, wild = {name = "Taxi", symbol = "person", farbe = "#8bd6a4"}, pommes = {name = "Taxi", symbol = "burger", farbe = "#8bd6a4"},
	flucht = {name = "Flucht", symbol = "blitz", farbe = "#4c8dff"}, versteck = {name = "Flucht", symbol = "schluessel", farbe = "#4c8dff"}, geschichte = {name = "Geschichte", symbol = "stern", farbe = "#ffc65a"}}

const M := {
	# ---------------------------------------------------------------- Zeitrennen
	z_altstadt = {art = "zeit", kurs = "altstadt", name = "Altstadtring", kap = 1, lohn = [50, 90, 150]},
	z_burger = {art = "zeit", kurs = "burger", name = "Hunger-Express", kap = 1, lohn = [60, 110, 180], text = "Vom Marktplatz zum McDonald's, bevor der Magen knurrt."},
	z_panorama = {art = "zeit", kurs = "panorama", name = "Panorama-Runde", kap = 2, lohn = [50, 90, 150]},
	z_nord = {art = "zeit", kurs = "nord", name = "Nordtangente", kap = 2, lohn = [70, 130, 210]},
	z_wanne = {art = "zeit", kurs = "wanne", name = "Wannen-Runde", kap = 2, lohn = [60, 110, 180]},
	z_roemer = {art = "zeit", kurs = "roemer", name = "Römerring", nach = ["z_burger"], lohn = [90, 160, 260]},
	z_feld = {art = "zeit", kurs = "feld", name = "Feldweg-Rallye", nach = ["z_wanne"], lohn = [70, 130, 220]},
	z_a8 = {art = "zeit", kurs = "a8", name = "Unter der A8", nach = ["z_burger"], lohn = [60, 110, 180]},
	z_wald = {art = "zeit", kurs = "wald", name = "Mittelberg-Rallye", nach = ["z_feld"], lohn = [100, 180, 300]},
	z_pforz = {art = "zeit", kurs = "pforz", name = "Pforzheimer Sprint", nach = ["z_nord"], lohn = [60, 120, 220], ab_ps = 8},
	z_finale = {art = "zeit", kurs = "finale", name = "Heimsheim komplett", nach = ["z_altstadt", "z_nord", "z_panorama"], lohn = [160, 280, 460]},
	# ---------------------------------------------------------------- Rennen gegen andere
	r_altstadt = {art = "rennen", kurs = "altstadt", name = "Rund um die Kirche", kap = 4, lohn = [40, 100, 200], gegner = [["Bremsen-Benno", "#58b8ff", .86], ["Kurven-Kira", "#ff7ad1", .93]], text = "Zwei Leute, zwei Runden, ein Brunnen im Weg."},
	r_nord = {art = "rennen", kurs = "nord", name = "Tangenten-Duell", nach = ["r_altstadt"], lohn = [60, 140, 260], gegner = [["Kurven-Kira", "#ff7ad1", .95], ["Vollgas-Vito", "#ff5a4d", .99], ["Öl-Olli", "#c9a24a", .90]], text = "Drei Gegner, eine Umgehungsstraße. Umgehen musst du sie auch."},
	r_feld = {art = "rennen", kurs = "feld", name = "Acker-Grand-Prix", nach = ["r_altstadt"], lohn = [60, 140, 260], gegner = [["Matsch-Moni", "#8bd6a4", .96], ["Trecker-Timo", "#d98a3a", .92]], text = "Moni wohnt quasi auf dem Feldweg. Timo ist der Feldweg."},
	r_roemer = {art = "rennen", kurs = "roemer", name = "Gewerbegebiet-GP", nach = ["r_nord"], lohn = [90, 190, 340], gegner = [["Vollgas-Vito", "#ff5a4d", 1.0], ["Öl-Olli", "#c9a24a", .94], ["Kurven-Kira", "#ff7ad1", .97], ["Bremsen-Benno", "#58b8ff", .90]], text = "Vier Gegner, zwei Runden, null Parkplätze.", ab_ps = 6},
	r_nacht = {art = "rennen", kurs = "panorama", name = "Mitternachtsrennen", nach = ["r_nord"], lohn = [90, 200, 360], gegner = [["Die Unbekannte", "#e8e4da", 1.04]], text = "Nur nachts, 21 bis 5 Uhr. Niemand weiß, wer sie ist. Sie ist schnell.", nachts = true, ab_ps = 6},
	r_finale = {art = "rennen", kurs = "finale", name = "Der große Preis von Heimsheim", nach = ["r_roemer", "r_feld", "z_finale"], lohn = [200, 450, 900], gegner = [["Die Unbekannte", "#e8e4da", 1.03], ["Vollgas-Vito", "#ff5a4d", 1.01], ["Kurven-Kira", "#ff7ad1", .99], ["Matsch-Moni", "#8bd6a4", .95]], text = "Alle sind da. Sogar der Bäcker schaut zu.", ab_ps = 8},
	# ---------------------------------------------------------------- Wheelies
	w_30 = {art = "wheelie", ort = [128, -540], ziel = 30.0, zeit = 120.0, name = "Dreißig Meter Himmel", kap = 2, lohn = [60], text = "30 Meter am Stück auf dem Hinterrad. Mit Kupplung klappt es auch in Serie."},
	w_kupplung = {art = "kupplung", ort = [-268, 332], ziel = 5.0, zeit = 180.0, name = "Fünfmal ploppen", kap = 2, lohn = [80], text = "Kupplung halten, Gas, loslassen: fünf Wheelies mit der Kupplung, jeder mindestens 1 Sekunde."},
	w_100 = {art = "wheelie", ort = [-1010, 30], ziel = 100.0, zeit = 150.0, name = "Hundert auf einem", nach = ["w_30"], lohn = [140], text = "100 Meter am Stück. Lang genug, um kurz nachzudenken, was du da machst."},
	w_sozia = {art = "wheelie", ort = [-28, 1024], ziel = 50.0, zeit = 180.0, name = "Fünfzig zu zweit", nach = ["w_30"], lohn = [150], leonie = true, text = "50 Meter mit Leonie hinten drauf. Sie hat unterschrieben. Mit geschlossenen Augen."},
	w_burger = {art = "ziel_wheelie", ort = [265, -880], ziel = 60.0, zeit = 90.0, name = "Auf einem Rad zum McDonald's", nach = ["w_100"], lohn = [220], text = "Rolle auf dem Hinterrad durchs Zieltor vor dem McDonald's. Mindestens 60 Meter am Stück."},
	w_300 = {art = "wheelie", ort = [-1130, -190], ziel = 300.0, zeit = 180.0, name = "Dreihundert", nach = ["w_100"], lohn = [320], text = "300 Meter. Der Vorderreifen darf in Urlaub.", ab_ps = 10},
	w_1000 = {art = "wheelie", ort = [-70, -40], ziel = 1000.0, zeit = 300.0, name = "Der Kilometer", nach = ["w_300"], lohn = [1000], text = "Ein ganzer Kilometer auf dem Hinterrad. Danach grüßt dich sogar die Feuerwehr.", ab_ps = 14},
	# ---------------------------------------------------------------- Stunts
	p_600 = {art = "stunt", ort = [-196, 300], ziel = 600.0, zeit = 90.0, name = "Lidl-Akrobatik", kap = 2, lohn = [80], text = "600 Punkte in 90 Sekunden. Wheelie, Stoppie, Donut, alles zählt."},
	p_2000 = {art = "stunt", ort = [560, -1190], ziel = 2000.0, zeit = 120.0, name = "Zirkus Gewerbegebiet", nach = ["p_600"], lohn = [220], text = "2000 Punkte in 2 Minuten. Die Leute vom Gewerbegebiet machen gerade Pause und schauen zu.", ab_ps = 6},
	p_mix = {art = "mix", ort = [-385, 940], ziel = 4.0, zeit = 150.0, name = "Von allem etwas", nach = ["p_600"], lohn = [200], text = "Vier verschiedene Tricks in 2:30. Wheelie, Stoppie, Drift, Knapp vorbei, Flug …"},
	p_5000 = {art = "stunt", ort = [700, 270], ziel = 5000.0, zeit = 150.0, name = "Wannen-Show", nach = ["p_2000", "p_mix"], lohn = [600], text = "5000 Punkte in 2:30. Dafür braucht man Kraft, Mut und wenig Verstand.", ab_ps = 12},
	# ---------------------------------------------------------------- Topspeed am Blitzer
	t_58 = {art = "tempo", ort = [-60, 984], mess = [-249.5, 963.4], dir = [-.996, -.093], ziel = 58.0, zeit = 60.0, name = "Passfoto, bitte", kap = 1, lohn = [50], text = "Mit 58 am Blitzer in der Pforzheimer Straße vorbei. Lächeln."},
	t_85 = {art = "tempo", ort = [-90, 95], mess = [155.1, -597.9], dir = [.448, -.894], ziel = 85.0, zeit = 90.0, name = "Bewerbungsfoto", nach = ["t_58"], lohn = [160], text = "85 am Blitzer an der Mönsheimer Straße.", ab_ps = 8},
	t_120 = {art = "tempo", ort = [-96, 120], mess = [155.1, -597.9], dir = [.448, -.894], ziel = 120.0, zeit = 75.0, name = "Beweisfoto", nach = ["t_85"], lohn = [500], text = "120 am Blitzer. Auf dem Bild sieht man nur noch einen Strich.", ab_ps = 18},
	# ---------------------------------------------------------------- Taxi fuer Leonie
	x_sanft = {art = "taxi", ort = [-150, 512], nachort = [622, 838], zeit = 230.0, name = "Torte an Bord", kap = 3, lohn = [120], leonie = true, text = "Leonie hat eine Torte für die Feuerwehr dabei. Fahr weich: kein Ruck, kein Bordstein, kein Wheelie."},
	x_wild = {art = "wild", ort = [40, 1062], nachort = [-405, 440], zeit = 200.0, ziel = 500.0, name = "Achterbahn, bitte", nach = ["x_sanft"], lohn = [160], leonie = true, text = "Leonie will was erleben: 500 Stuntpunkte, bevor ihr an der Stadthalle seid."},
	x_pommes = {art = "pommes", ort = [470, -1090], nachort = [15, 985], zeit = 225.0, name = "Heiße Pommes", nach = ["x_sanft"], lohn = [170], leonie = true, text = "Vom McDonald's zum Marktplatz, solange die Pommes knusprig sind."},
	# ---------------------------------------------------------------- Polizei
	f_ab = {art = "flucht", ort = [-118, 1012], zeit = 420.0, name = "Fang mich doch", kap = 4, lohn = [260], text = "Lass dich von der Streife erwischen, wie du Quatsch machst. Dann häng sie ab. Gassen und Feldwege helfen."},
	f_versteck = {art = "versteck", ort = [350, -1010], zeit = 480.0, name = "Unterschlupf", nach = ["f_ab"], kap = 6, lohn = [400], text = "Mit der Streife im Nacken zur Spätschicht. Wer es bis in den Schuppen schafft, ist weg."},
}

static func ids() -> Array: return M.keys()
static func hat(id: String) -> bool: return M.has(id)
static func hol(id: String) -> Dictionary:
	if not M.has(id): return {}
	var d: Dictionary = (M[id] as Dictionary).duplicate(); d.id = id; var a: Dictionary = ART[d.art]; d.art_name = a.name; d.symbol = a.symbol; d.farbe = Color(str(a.farbe))
	if d.has("kurs"):
		if not d.has("text"): d.text = Kurse.info(d.kurs).text
		var s := Kurse.strecke(d.kurs); d.start = s.start if d.art == "zeit" else s.pts[mini(Kurse.VORLAUF + 26, s.pts.size() - 1)]
	else: var o := Vector2(d.ort[0], d.ort[1]); d.start = Strecke.halt(o, 60.0).get("ort", o)                # an den Strassenrand
	return d
