extends RefCounted
## ALLE FREIEN MISSIONEN. Die Geschichte steht in geschichte.gd, die Rennstrecken in kurse.gd.
## art: zeit | rennen | wheelie | kupplung | ziel_wheelie | stunt | mix | tempo | torte | pommes | flucht | versteck
## kap = so viele Kapitel der Geschichte muessen fertig sein · nach = diese Missionen zuerst · lohn = [Bronze, Silber, Gold] oder [Lohn] · ab_ps = Empfehlung (nur Text, zurzeit braucht es niemand)
## kraft = so viel Zug (Dyno.hebt) braucht das Moped, sonst wird sie nicht angeboten · teil / stufen = Ziel richtet sich nach dem eigenen Moped, siehe passend()
## ALLES mit Serienmopeds und nachgemachtem Tastaturfahrer gemessen: Wer normal faehrt, schafft es in ein, zwei Versuchen
## ort = Startmarke [x, z] (bei Rennen kommt sie aus der Strecke)
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const ART := {
	zeit = {name = "Zeitrennen", symbol = "flagge", farbe = "#ffb020"}, rennen = {name = "Rennen", symbol = "flagge", farbe = "#ff5a4d"}, wheelie = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"}, kupplung = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"}, ziel_wheelie = {name = "Wheelie", symbol = "blitz", farbe = "#6fd6ff"},
	stunt = {name = "Stunts", symbol = "stern", farbe = "#c58bff"}, mix = {name = "Stunts", symbol = "stern", farbe = "#c58bff"}, tempo = {name = "Topspeed", symbol = "kamera", farbe = "#ffd34d"}, torte = {name = "Lieferung", symbol = "torte", farbe = "#8bd6a4"}, pommes = {name = "Lieferung", symbol = "burger", farbe = "#8bd6a4"},
	flucht = {name = "Flucht", symbol = "blitz", farbe = "#4c8dff"}, versteck = {name = "Flucht", symbol = "schluessel", farbe = "#4c8dff"}, geschichte = {name = "Geschichte", symbol = "stern", farbe = "#ffc65a"}}

const M := {
	# ---------------------------------------------------------------- Zeitrennen
	z_altstadt = {art = "zeit", kurs = "altstadt", name = "Altstadtring", kap = 1, lohn = [20, 35, 60]},
	z_burger = {art = "zeit", kurs = "burger", name = "Hunger-Express", kap = 1, lohn = [25, 45, 70], text = "Vom Marktplatz zum McDonald's, bevor der Magen knurrt."},
	z_panorama = {art = "zeit", kurs = "panorama", name = "Panorama-Runde", kap = 2, lohn = [20, 35, 60]},
	z_nord = {art = "zeit", kurs = "nord", name = "Nordtangente", kap = 2, lohn = [30, 50, 85]},
	z_wanne = {art = "zeit", kurs = "wanne", name = "Wannen-Runde", kap = 2, lohn = [25, 45, 70]},
	z_roemer = {art = "zeit", kurs = "roemer", name = "Römerring", nach = ["z_burger"], lohn = [35, 65, 105]},
	z_feld = {art = "zeit", kurs = "feld", name = "Feldweg-Rallye", nach = ["z_wanne"], lohn = [30, 50, 90]},
	z_a8 = {art = "zeit", kurs = "a8", name = "Unter der A8", nach = ["z_burger"], lohn = [25, 45, 70]},
	z_wald = {art = "zeit", kurs = "wald", name = "Mittelberg-Rallye", nach = ["z_feld"], lohn = [40, 70, 120]},
	z_pforz = {art = "zeit", kurs = "pforz", name = "Pforzheimer Sprint", nach = ["z_nord"], lohn = [25, 50, 90]},
	z_finale = {art = "zeit", kurs = "finale", name = "Heimsheim komplett", nach = ["z_altstadt", "z_nord", "z_panorama"], lohn = [65, 110, 185]},
	# ---------------------------------------------------------------- Rennen gegen andere
	r_altstadt = {art = "rennen", kurs = "altstadt", name = "Rund um die Kirche", kap = 4, lohn = [15, 40, 80], gegner = [["Bremsen-Benno", "#58b8ff", .76], ["Kurven-Kira", "#ff7ad1", .85]], text = "Zwei Leute, zwei Runden, ein Brunnen im Weg."},
	r_nord = {art = "rennen", kurs = "nord", name = "Tangenten-Duell", nach = ["r_altstadt"], lohn = [25, 55, 105], gegner = [["Kurven-Kira", "#ff7ad1", .84], ["Vollgas-Vito", "#ff5a4d", .89], ["Öl-Olli", "#c9a24a", .76]], text = "Drei Gegner, eine Umgehungsstraße. Umgehen musst du sie auch."},
	r_feld = {art = "rennen", kurs = "feld", name = "Acker-Grand-Prix", nach = ["r_altstadt"], lohn = [25, 55, 105], gegner = [["Matsch-Moni", "#8bd6a4", .80], ["Trecker-Timo", "#d98a3a", .70]], text = "Moni wohnt quasi auf dem Feldweg. Timo ist der Feldweg."},
	r_roemer = {art = "rennen", kurs = "roemer", name = "Gewerbegebiet-GP", nach = ["r_nord"], lohn = [35, 75, 135], gegner = [["Vollgas-Vito", "#ff5a4d", .90], ["Öl-Olli", "#c9a24a", .81], ["Kurven-Kira", "#ff7ad1", .85], ["Bremsen-Benno", "#58b8ff", .76]], text = "Vier Gegner, zwei Runden, null Parkplätze."},
	r_nacht = {art = "rennen", kurs = "panorama", name = "Mitternachtsrennen", nach = ["r_nord"], lohn = [35, 80, 145], gegner = [["Die Unbekannte", "#e8e4da", .86]], text = "Nur nachts, 21 bis 5 Uhr. Niemand weiß, wer sie ist. Sie ist schnell.", nachts = true},
	r_finale = {art = "rennen", kurs = "finale", name = "Der große Preis von Heimsheim", nach = ["r_roemer", "r_feld", "z_finale"], lohn = [80, 180, 360], gegner = [["Die Unbekannte", "#e8e4da", .93], ["Vollgas-Vito", "#ff5a4d", .89], ["Kurven-Kira", "#ff7ad1", .85], ["Matsch-Moni", "#8bd6a4", .79]], text = "Alle sind da. Sogar der Bäcker schaut zu."},
	# ---------------------------------------------------------------- Wheelies
	w_30 = {art = "wheelie", ort = [128, -540], ziel = 10.0, zeit = 300.0, kraft = .62, name = "Zehn Meter Himmel", kap = 2, lohn = [20], text = "Zehn Meter am Stück auf dem Hinterrad. Du hast fünf Minuten und so viele Versuche, wie du willst."},
	w_kupplung = {art = "kupplung", ort = [-268, 332], ziel = 5.0, zeit = 300.0, kraft = .30, name = "Fünfmal ploppen", kap = 2, lohn = [30], text = "Kupplung halten, Gas, loslassen: fünfmal das Vorderrad hochschnalzen. Ein kurzer Hopser zählt."},
	w_100 = {art = "wheelie", ort = [-1010, 30], ziel = 30.0, zeit = 300.0, kraft = .76, name = "Dreißig auf einem", nach = ["w_30"], lohn = [35], text = "30 Meter am Stück. Lang genug, um kurz nachzudenken, was du da machst."},
	w_burger = {art = "ziel_wheelie", ort = [265, -880], ziel = 8.0, stufen = [4, 4, 8], zeit = 600.0, kraft = .76, name = "Auf einem Rad zum McDonald's", nach = ["w_100"], lohn = [60], text = "Fahr beim Zieltor vor dem McDonald's %d Meter am Stück auf dem Hinterrad. Kurz davor oder kurz danach zählt auch."},
	w_300 = {art = "wheelie", ort = [-1130, -190], ziel = 60.0, stufen = [45, 45, 60], zeit = 600.0, kraft = .76, name = "Vorderrad im Urlaub", nach = ["w_100"], lohn = [80], text = "%d Meter am Stück auf dem Hinterrad. Du hast zehn Minuten."},
	w_1000 = {art = "wheelie", ort = [-70, -40], ziel = 100.0, stufen = [60, 60, 100], zeit = 900.0, kraft = .76, name = "Der lange Wheelie", nach = ["w_300"], lohn = [150], text = "%d Meter auf dem Hinterrad. Danach grüßt dich sogar die Feuerwehr."},
	# ---------------------------------------------------------------- Stunts
	p_600 = {art = "stunt", ort = [-196, 300], ziel = 450.0, zeit = 420.0, name = "Lidl-Akrobatik", kap = 2, lohn = [30], text = "450 Punkte in sieben Minuten. Stoppie, Drift, Wheelie, alles zählt."},
	p_2000 = {art = "stunt", ort = [560, -1190], ziel = 1000.0, zeit = 600.0, name = "Zirkus Gewerbegebiet", nach = ["p_600"], lohn = [60], text = "1000 Punkte in zehn Minuten. Die Leute vom Gewerbegebiet machen gerade Pause und schauen zu."},
	p_mix = {art = "mix", ort = [-385, 940], ziel = 3.0, stufen = [2, 2, 3], zeit = 600.0, name = "Von allem etwas", nach = ["p_600"], lohn = [50], text = "%d verschiedene Tricks in zehn Minuten. Stoppie, Drift, ein kurzer Hopser vorn, knapp vorbei, Flug …"},
	p_5000 = {art = "stunt", ort = [700, 270], ziel = 1500.0, zeit = 720.0, name = "Wannen-Show", nach = ["p_2000", "p_mix"], lohn = [150], text = "1500 Punkte in zwölf Minuten. Dafür braucht man Mut und wenig Verstand."},
	# ---------------------------------------------------------------- Topspeed am Blitzer
	t_58 = {art = "tempo", ort = [-60, 984], mess = [-249.5, 963.4], dir = [-.996, -.093], ziel = 58.0, teil = .72, zeit = 360.0, name = "Passfoto, bitte", kap = 1, lohn = [20], text = "Mit %d am Blitzer in der Pforzheimer Straße vorbei. Lächeln."},
	t_85 = {art = "tempo", ort = [-90, 95], mess = [155.1, -597.9], dir = [.448, -.894], ziel = 85.0, zeit = 240.0, name = "Bewerbungsfoto", nach = ["t_58"], lohn = [65], text = "85 am Blitzer an der Mönsheimer Straße."},
	t_120 = {art = "tempo", ort = [-96, 120], mess = [155.1, -597.9], dir = [.448, -.894], ziel = 120.0, zeit = 240.0, name = "Beweisfoto", nach = ["t_85"], lohn = [200], text = "120 am Blitzer. Auf dem Bild sieht man nur noch einen Strich."},
	# ---------------------------------------------------------------- Lieferungen
	x_sanft = {art = "torte", ort = [-150, 512], nachort = [622, 838], zeit = 360.0, name = "Torte an Bord", kap = 3, lohn = [50], text = "Auf deinem Gepäckträger steht eine Torte für die Feuerwehr. Fahr, wie du magst. Nur hinfallen mag sie nicht."},
	x_pommes = {art = "pommes", ort = [470, -1090], nachort = [15, 985], zeit = 480.0, name = "Heiße Pommes", nach = ["x_sanft"], lohn = [70], text = "Vom McDonald's zum Marktplatz, solange die Pommes warm sind."},
	# ---------------------------------------------------------------- Polizei
	f_ab = {art = "flucht", ort = [-118, 1012], zeit = 600.0, name = "Fang mich doch", kap = 4, lohn = [105], text = "Fahr zur Streife und hup sie an. Dann halte eine Minute durch oder häng sie ab. Gassen und Feldwege helfen."},
	f_versteck = {art = "versteck", ort = [350, -1010], zeit = 720.0, name = "Unterschlupf", nach = ["f_ab"], kap = 6, lohn = [160], text = "Hup die Streife an und fahr zur Spätschicht. Wer es bis zum Schuppen schafft, ist weg."},
}

## Womit ein Moped zu genug Kraft kommt: der Reihe nach, was am meisten bringt. Genannt wird nur, was wirklich fehlt, und mit genau diesen Teilen geht die Mission auf (test_missionen: serie)
const REZEPT := {s51 = ["zyl_70", "aus_reso", "ver_21", "krm_32", "rit_13"], schwalbe = ["zyl_70", "aus_reso", "ver_21", "krm_32", "rit_13"], s51e = ["zyl_70", "aus_reso", "ver_21", "krm_32", "rit_13"], sr50 = ["zyl_70", "aus_reso", "ver_21", "krm_32", "rit_r15"],
	s50 = ["zyl_75", "aus_reso", "ver_21", "krm_32", "rit_13"], star = ["zyl_75", "aus_reso", "ver_21", "krm_32", "rit_13"], habicht = ["zyl_75", "aus_reso", "ver_21", "krm_32"], beta = ["bt_dro_offen", "bt_aus_renn", "bt_ver_21", "bt_zyl_70"],
	jet = ["jt_dro_offen", "jt_zyl_70", "jt_gew_29", "jt_aus_renn", "jt_ver_24", "jt_kup_sport", "jt_pri_kurz", "jt_luf_offen", "jt_mem_v"], ninja = ["ni_rit_14", "ni_kra_60", "ni_zyl_183", "ni_aus_sport"]}
## Teile, die cfg bis zu so viel Zug (Dyno.hebt) noch braucht, als [id]. Leer = mit dem Rezept nicht zu schaffen
static func teile_bis(cfg: Dictionary, kraft: float) -> Array:
	var dy: GDScript = load("res://scripts/bike/dyno.gd"); var mo: GDScript = load("res://scripts/bike/engine.gd"); var c := cfg.duplicate(true); var o := []
	for id: String in REZEPT.get(str(c.get("bike", "s51")), []):
		var t: Dictionary = mo.part(id); if t.is_empty() or str(c.parts.get(t.slot, "")) == id: continue
		if t.slot != "ritzel" and int(mo.part(str(c.parts.get(t.slot, ""))).get("level", 0)) >= int(t.get("level", 0)): continue          # hat schon etwas Gleichwertiges oder Besseres
		for q: Dictionary in mo.missing(c, id): c.parts[q.slot] = q.id; o.append(q.id)          # der 75er braucht die verstaerkte Kurbelwelle
		c.parts[t.slot] = id; o.append(id)
		if reicht(float(dy.wh_kraft(c)), float(dy.stats(c).ps), kraft): return o
	return []
static func teile_text(l: Array) -> String:
	if l.is_empty(): return "Dafür brauchst du mehr Kraft. Ein größerer Zylinder und ein kleineres Ritzel helfen am meisten."
	var n := l.map(func(id: String) -> String: var t: Dictionary = (load("res://scripts/bike/engine.gd") as GDScript).part(id); return ("Krümmer " if t.slot == "kruemmer" else "") + str(t.name)); var letzter: String = n.pop_back()
	return "Dafür brauchst du mehr Kraft. Das reicht: %s." % (letzter if n.is_empty() else ", ".join(n) + " und " + letzter)
## Lang uebersetzt, aber stark: geht auch (S50 voll ausgebaut: 0,69 und 175 m)
static func reicht(hebt: float, ps: float, kraft: float) -> bool: return hebt >= kraft or hebt >= .65 and ps >= 11.0
## Was fehlt dem aktuellen Moped fuer diese Mission? "" = geht. k = missions.kann() {ps, vmax, hebt, cfg, teile}
static func fehlt(d: Dictionary, k: Dictionary) -> String:
	if d.has("kraft") and not reicht(float(k.hebt), float(k.ps), float(d.kraft)):
		if not k.has("cfg"): return teile_text([])
		var merk: Dictionary = k.get_or_add("teile", {})          # einmal je Umbau rechnen
		if not merk.has(d.kraft): merk[d.kraft] = teile_text(teile_bis(k.cfg, float(d.kraft)))
		return merk[d.kraft]
	if d.art == "tempo" and not d.has("teil") and float(k.vmax) < float(d.ziel) * LUFT_V: return "Dein Moped fährt %d. Hier brauchst du etwa %d km/h. Mehr Tempo gibt es in der Werkstatt." % [int(k.vmax), ceili(float(d.ziel) * LUFT_V)]
	return ""
const LUFT_V := 1.08                         ## so viel schneller als das Ziel muss das Moped auf der Geraden koennen
## Ziel passend zum aktuellen Moped. teil = Anteil der eigenen Spitze (tempo), stufen = [nur Hopser, haelt den Wheelie, Gas reicht] (mix). %d im Text ist das Ziel
static func passend(d: Dictionary, k: Dictionary) -> Dictionary:
	if not (d.has("teil") or d.has("stufen")): return d
	var o := d.duplicate(); if d.has("teil"): o.ziel = minf(float(d.ziel), floorf(float(k.vmax) * float(d.teil) * (.75 if float(k.ps) < 3.2 else 1.0)))          # zum Blitzer geht es bergauf: Die Beta ab Werk schafft dort nur 30
	else: o.ziel = stufe(d.stufen, k)
	if "%d" in str(d.text): o.text = str(d.text) % int(o.ziel)
	return o
static func stufe(p: Array, k: Dictionary) -> float: return float(p[0] if float(k.hebt) < .55 else (p[1] if float(k.hebt) < 1.02 else p[2]))          # Grenzen wie in bike/dyno.gd (HAELT, Motor.GAS_REICHT)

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
