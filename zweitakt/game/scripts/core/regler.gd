extends RefCounted
## REGLER der Automatik: reine Rechnung, ohne Bild und ohne Knoten (dev/test_startklar.gd spielt ihn mit erfundenen Messwerten durch).
## startklar.gd misst, ruft einmal je Sekunde takt() und setzt um, was sich geaendert hat.
##   Karte zu langsam      1. innere Aufloesung (bild, 0,55 bis 1)  2. einzelne teure Effekte (spar, siehe sky.gd SPAREN)  3. eine ganze Stufe tiefer
##   Prozessor zu langsam  welt 0..4: weniger Verkehr, kuerzere Schatten, zuletzt Gras und Sichtweite (siehe WELT). Die Aufloesung bleibt dabei stehen: sie wuerde nichts helfen
##   Luft nach oben        derselbe Weg zurueck, aber langsamer. Ging ein Schritt nach oben schief, wartet der naechste Versuch doppelt so lange
##   schwache Karte        auf "niedrig" ist alles gespart und 60 geht trotzdem nicht: RUHIG = gleichmaessig 30 bis 40 Bilder (ruhezahl) statt 45 bis 60 mit Rucklern. startklar.gd setzt dann die Bildgrenze.
##                         Mit der gewonnenen Zeit wird das Bild wieder schaerfer. Zurueck auf 60 erst, wenn es nach der Messung sicher passt; ging das schief, wartet der naechste Versuch doppelt so lange
##   nach einer Stoerung   heim = die Stufe, die zur Karte passt. Liegt die Automatik darunter, rechnet _zurueck() aus der gemessenen Zeit voraus, mit welcher Aufloesung sie wieder passt, und springt hin
const STUFEN := ["niedrig", "mittel", "hoch"]                ## "ultra" waehlt nur der Spieler selbst
const BILD_MIN := .55; const BILD_GUT := .77                 ## darunter wird erst alles andere wieder hochgeholt
const BILD_TIEF := .33                                       ## nur RUHIG und an grossen Bildschirmen: siehe boden()
const SPAR_MAX := {niedrig = 3, mittel = 3, hoch = 4}
const VIEL := 2.2                                            ## so viel mal zu langsam: grosse Schritte
const ANTEIL := .72                                          ## so viel der Grafikzeit haengt an der Zahl der Bildpunkte
## Verkehr (Faktor), Schattenweite (Faktor), so viele Stufen tiefer fuer Gras, Baeume, Haeuser und Kleinkram
const WELT := [[1.0, 1.0, 0], [.8, .8, 0], [.6, .65, 0], [.6, .6, 1], [.45, .5, 2]]
const WELT_KOSTEN := [1.0, .88, .78, .66, .55]              ## Prozessorzeit je Schritt der Leiter (geschaetzt): daraus folgt, ob der naechste vollere Schritt wieder passt
const PROZ_REICHT := 1000.0 / 90.0                          ## ab 90 Bildern pro Sekunde bleibt die Stadt voll: 120 statt 90 sind keine leeren Strassen wert
enum {NICHTS = 0, BILD = 1, SPAR = 2, STUFE = 4, WELTSTUFE = 8, RUHE = 16}
## Rechenkraft der Karte, RTX 3060 Ti = 1. Der laengste passende Name gilt. Laptops: KLEIN
const KRAFT := {"rtx 2050": .33, "rtx 2060": .62, "rtx 2060 super": .7, "rtx 2070": .75, "rtx 2070 super": .86, "rtx 2080": .92, "rtx 2080 super": .97, "rtx 2080 ti": 1.15, "rtx 3050": .48, "rtx 3060": .76, "rtx 3060 ti": 1.0, "rtx 3070": 1.12, "rtx 3070 ti": 1.2, "rtx 3080": 1.5, "rtx 3080 ti": 1.65, "rtx 3090": 1.7,
	"rtx 4050": .62, "rtx 4060": .88, "rtx 4060 ti": 1.08, "rtx 4070": 1.4, "rtx 4070 super": 1.6, "rtx 4070 ti": 1.75, "rtx 4080": 2.2, "rtx 4090": 2.8, "rtx 5050": .68, "rtx 5060": 1.05, "rtx 5060 ti": 1.25, "rtx 5070": 1.7, "rtx 5070 ti": 2.0, "rtx 5080": 2.3, "rtx 5090": 3.4,
	"gt 710": .02, "gt 730": .03, "gt 740": .05, "gtx 650": .08, "gtx 660": .14, "gtx 670": .19, "gtx 680": .22, "gtx 745": .07, "gtx 750": .11, "gtx 750 ti": .13, "gtx 760": .18, "gtx 770": .25, "gtx 780": .33, "gtx 950": .18, "gtx 960": .24, "gtx 970": .36, "gtx 980": .42, "gtx 980 ti": .52, "gtx 1050": .19, "gtx 1050 ti": .23, "gtx 1060": .37, "gtx 1070": .5, "gtx 1070 ti": .56, "gtx 1080": .6, "gtx 1080 ti": .78, "gtx 1630": .2, "gtx 1650": .3, "gtx 1650 super": .4, "gtx 1660": .43, "gtx 1660 super": .48, "gtx 1660 ti": .49,
	"radeon hd": .10, "r5": .04, "r7": .11, "r9": .30, "rx 460": .16, "rx 470": .33, "rx 480": .37, "rx 550": .11, "rx 560": .17, "rx 570": .35, "rx 580": .39, "rx 590": .42, "rx vega": .55, "rx 5500": .4, "rx 5600": .62, "rx 5700": .74, "rx 5700 xt": .82, "rx 6400": .24, "rx 6500": .32, "rx 6600": .66, "rx 6600 xt": .78, "rx 6650": .8, "rx 6700": .88, "rx 6700 xt": .97, "rx 6750": 1.02, "rx 6800": 1.25, "rx 6800 xt": 1.5, "rx 6900": 1.6, "rx 6950": 1.7,
	"rx 7600": .84, "rx 7700": 1.25, "rx 7800": 1.5, "rx 7900": 2.0, "rx 9060": 1.05, "rx 9070": 1.8, "arc a310": .12, "arc a380": .2, "arc a580": .5, "arc a750": .58, "arc a770": .62, "arc b570": .6, "arc b580": .69, "mx": .13, "gt 1030": .09}
const KLEIN := .74
## Karten mit wenig Grafikspeicher (GB). Alles andere zaehlt als 8. Godot verraet die Groesse nicht, darum die Liste. Gibt der Launcher die echte Groesse mit (startklar.gd grafikspeicher()), gilt die
const WENIG := {"gt 710": 2, "gt 730": 2, "gt 740": 2, "gtx 650": 2, "gtx 660": 2, "gtx 670": 2, "gtx 680": 2, "gtx 745": 2, "gtx 750": 2, "gtx 760": 2, "gtx 770": 2, "gtx 780": 3, "gtx 950": 2, "radeon hd": 2, "r5": 2, "r7": 2, "r9": 4, "rx 460": 2, "gtx 960": 2, "gtx 970": 4, "gtx 980": 4, "gtx 1050": 3, "gtx 1060 3gb": 3, "gtx 1060": 6, "gtx 1630": 4, "gtx 1650": 4, "gtx 1660": 6, "rtx 2050": 4, "rtx 2060": 6, "rtx 3050": 6, "rtx 4050": 6, "rx 470": 4, "rx 550": 2, "rx 560": 4, "rx 570": 4, "rx 580": 8, "rx 5500": 4, "rx 5600": 6, "rx 6400": 4, "rx 6500": 4, "arc a310": 4, "arc a380": 6, "mx": 2, "gt 1030": 2}
## GESCHAETZTE (auf keiner echten Karte gemessene) Grafikzeit einer RTX 3060 Ti in ms, nur fuer den allerersten Start, danach zaehlt die Messung: fester Teil, je Million innerer Bildpunkte, je Million Bildpunkte auf dem Schirm (Hochrechnen, Glanz, Linse)
const KOSTEN := {niedrig = [.6, .65, .2], mittel = [1.8, 1.7, .42], hoch = [2.6, 2.3, .45]}
const SPART := {niedrig = [1.0, .82, .68, .58]}             ## so viel bleibt auf "niedrig" je Sparschritt uebrig (dev/tempo_orte.gd), sonst 7 % je Schritt

var ziel := 60.0                                             ## Bilder pro Sekunde
var stufe := 2; var hoechste := 2; var spar := 0; var bild := BILD_GUT; var welt := 0
var heim := 2                                                ## Stufe, die zur Karte passt: aus der Schaetzung, oder schon mindestens 5 min gut gelaufen
var mp := 3.7                                                ## Millionen Bildpunkte auf dem Schirm (fuer _zurueck)
var nur_bild := false                                        ## Hauptmenue: dort nur die Aufloesung anfassen
var ruhig := false; var hertz := 60.0                        ## gleichmaessig 30 bis 40 statt 60 mit Rucklern
var _ruhig_seit := -9999.0; var _ruhig_weg := -9999.0; var _strafe_r := 120.0; var _gut_r := 0.0
var engpass := ""                                            ## "" (passt) | grafik | prozessor
var grund := ""                                              ## letzter Schritt in Worten (Protokoll)
var _t := 0.0; var _ruhe := 0.0; var _boese_g := 0; var _boese_c := 0; var _gut_g := 0.0; var _gut_c := 0.0
var _hoch_g := -99.0; var _hoch_c := -99.0; var _geduld_g := 5.0; var _geduld_c := 20.0; var _sperre := 0.0; var _strafe := 90.0
var _runter_b := -9999.0; var _runter_s := -9999.0          ## wann zuletzt die Aufloesung / ein Effekt weg musste
var _tief := 1.0          ## so weit musste sie zuletzt herunter
const HALTEN_BILD := 180.0; const HALTEN_SPAR := 300.0      ## so lange bleibt es danach dabei. Jeder Wechsel baut alle Bildpuffer neu (kurzer Ruck, ein Bild lang flimmern die Kanten): vorher ging das auf Fahrt durch volle und leere Strassen alle 20 s hin und her
var _hoch_s := -9999.0; var _gut_z := 0.0; var _mittel := 0.0          ## wann es zuletzt eine Stufe hoch ging, so lange passt es schon, geglaettete Grafikzeit

# ------------------------------------------------------------------ Startschaetzung
static func _suche(liste: Dictionary, karte: String) -> Variant:
	var k := " " + karte.to_lower().replace("(tm)", "").replace("(r)", "").replace("-", " ").replace("  ", " ") + " "; var best := ""
	for n: String in liste:
		var i := k.find(" " + n)
		if i >= 0 and n.length() > best.length() and (n == "mx" or k[i + 1 + n.length()] in [" ", "m", "x", "g"] or k.substr(i + 1 + n.length(), 1).is_empty()): best = n
	return liste[best] if best != "" else null
static func mobil(karte: String) -> bool:
	var k := karte.to_lower(); if k.contains("laptop") or k.contains("mobile") or k.contains("max-q"): return true
	var r := RegEx.create_from_string("\\b\\d{3,4}(m|s mobile)\\b"); return r.search(k) != null
## Rechenkraft im Vergleich zur RTX 3060 Ti
static func kraft(karte: String, art: int) -> float:
	var k := karte.to_lower()
	if art == RenderingDevice.DEVICE_TYPE_CPU or k.contains("llvmpipe") or k.contains("swiftshader") or k.contains("basic render"): return .01
	var w: Variant = _suche(KRAFT, karte)
	if w != null: return float(w) * (KLEIN if mobil(karte) and not k.contains("mx") else 1.0)
	if k.contains("intel") and (k.contains(" uhd") or k.contains(" hd ")): return .045
	if art == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or k.contains("intel") or k.contains("radeon(tm) graphics") or k.contains("radeon graphics"): return .16 if k.contains("780m") or k.contains("890m") or k.contains("880m") else .08
	var m := RegEx.create_from_string("rtx\\s*(\\d)0\\d0").search(k); if m and int(m.get_string(1)) >= 6: return 1.2          # neuer als diese Liste
	return .5
## Grafikspeicher in GB: vom Launcher gemessen (mb), sonst aus der Liste
static func speicher_gb(karte: String, mb := 0) -> int: var w: Variant = _suche(WENIG, karte); return maxi(1, roundi(mb / 1024.0)) if mb > 0 else (8 if w == null else int(w))
static func bekannt(karte: String, art: int) -> bool: return art == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU or _suche(KRAFT, karte) != null or kraft(karte, art) != .5
## Ganzer Teil der Bildschirmfrequenz zwischen 30 und 41: 60 -> 30, 75 -> 38, 120 -> 40, 144 -> 36. Dann steht jedes Bild gleich lang
static func ruhezahl(hz: float) -> int:
	for n in range(1, 13): if hz / n <= 41.5: return roundi(hz / n) if hz / n >= 29.5 else 30
	return 30
static func sparwert(st: String, s: int) -> float: var l: Array = SPART.get(st, []); return float(l[mini(s, l.size() - 1)]) if not l.is_empty() else 1.0 - .07 * s
## Tiefste innere Aufloesung: ruhig darf an grossen Bildschirmen groeber rechnen, aber nie unter rund 480 Zeilen
static func boden(mpx: float) -> float: return clampf(sqrt(.42 / maxf(mpx, .2)), BILD_TIEF, BILD_MIN)
static func zielbild(hertz: float, grenze := 0) -> float: var z := clampf(hertz, 60.0, 120.0); return minf(z, float(grenze)) if grenze > 0 else z
static func kosten(st: String, px: Vector2i, b: float) -> float: var mp := float(px.x) * float(px.y) / 1e6; return KOSTEN[st][0] + KOSTEN[st][1] * mp * b * b + KOSTEN[st][2] * mp
## Beim ersten Start: Karte + Bildschirm + Speicher -> {stufe, bild, hoechste}. Lieber etwas zu vorsichtig, der Regler geht von selbst hoeher.
## mb = Grafikspeicher vom Launcher (0 = unbekannt). Kennt niemand die Karte, faengt sie auf "niedrig" an und steigt nach ein paar Sekunden von selbst (heim), statt mit Rucklern zu beginnen
static func schaetzen(karte: String, art: int, px: Vector2i, hertz: float, mb := 0) -> Dictionary:
	var k := kraft(karte, art); var eigen := art != RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU; var gb := speicher_gb(karte, mb if eigen else 0); if px.x * px.y < 100000: px = Vector2i(1920, 1080)
	var fremd := not bekannt(karte, art); if fremd and mb > 0: k = minf(k, .1 if gb <= 2 else (.2 if gb <= 3 else (.3 if gb <= 4 else .5)))
	var deckel := 2 if gb >= 6 else (1 if gb >= 4 else 0); if not eigen: deckel = 1 if k >= .16 else 0          # im Prozessor: der Speicher ist der vom Rechner, da ist weniger mehr
	var klein := fremd or k < .2 or gb < 4; var start := mini(deckel, 2 if k >= .72 else (1 if k >= .28 else 0)); var mp := float(px.x) * float(px.y) / 1e6
	var platz := 1000.0 / minf(zielbild(hertz), 90.0 if k >= .72 else 75.0) * .85 * k          # so viele ms duerfte die 3060 Ti dafuer brauchen
	for i in range(start, -1, -1):
		var c: Array = KOSTEN[STUFEN[i]]; var frei := (platz - float(c[0]) - float(c[2]) * mp) / float(c[1]); var b := clampf(sqrt(maxf(frei, 0.0) / mp), 0.0, 1.0)
		if i > 0 and _reicht(b, i, mp):
			if fremd: return {stufe = "niedrig", bild = .67, hoechste = STUFEN[deckel], heim = STUFEN[i], mp = mp, spar = 2, ruhig = false}
			return {stufe = STUFEN[i], bild = snappedf(clampf(b, BILD_MIN, 1.0), .01), hoechste = STUFEN[deckel], heim = STUFEN[i], mp = mp, spar = 0, ruhig = false}
	# niedrig: so wenig Sparschritte wie noetig, kleine und unbekannte Karten fangen mit zweien an. Reicht auch das nicht fuer 60, gleich ruhig mit 30 bis 40
	var u := {stufe = "niedrig", hoechste = STUFEN[deckel], heim = "niedrig", mp = mp, ruhig = false}
	for r: bool in [false, true]: for s in range(2 if klein else 0, SPAR_MAX.niedrig + 1):
		var b := _passt(1000.0 / (float(ruhezahl(hertz)) if r else minf(zielbild(hertz), 75.0)) * .85 * k / sparwert("niedrig", s), "niedrig", mp)
		if b >= (.62 if s < SPAR_MAX.niedrig and not r else (BILD_MIN if not r or s < SPAR_MAX.niedrig else 0.0)): u.ruhig = r; u.spar = s; u.bild = snappedf(clampf(b, boden(mp) if r else BILD_MIN, .67 if klein else 1.0), .01); return u
	return u.merged({bild = BILD_MIN, spar = SPAR_MAX.niedrig})
static func _passt(platz: float, st: String, mpx: float) -> float: var c: Array = KOSTEN[st]; return clampf(sqrt(maxf(platz - float(c[0]) - float(c[2]) * mpx, 0.0) / float(c[1]) / mpx), 0.0, 1.0)
## Sieht Stufe i mit innerer Aufloesung b noch gut genug aus? niedrig ist deutlich schlichter: vorher lieber etwas groeber rechnen
static func _reicht(b: float, i: int, mpx: float) -> bool: return b >= .67 or b >= BILD_MIN and b * b * mpx >= (1.6 if i == 2 else .85)

# ------------------------------------------------------------------ Regeln
func setze(d: Dictionary) -> void:
	hoechste = maxi(0, STUFEN.find(str(d.get("hoechste", "hoch")))); stufe = clampi(STUFEN.find(str(d.get("stufe", "mittel"))), 0, hoechste); ruhig = bool(d.get("ruhig", false)) and stufe == 0; mp = maxf(.2, float(d.get("mp", mp))); bild = clampf(float(d.get("bild", BILD_GUT)), boden(mp) if ruhig and not nur_bild else BILD_MIN, 1.0); spar = clampi(int(d.get("spar", 0)), 0, SPAR_MAX[STUFEN[stufe]]); welt = clampi(int(d.get("welt", 0)), 0, WELT.size() - 1); neu()
	heim = clampi(maxi(stufe, STUFEN.find(str(d.get("heim", "")))), 0, hoechste)
func stand() -> Dictionary: return {stufe = STUFEN[stufe], hoechste = STUFEN[hoechste], bild = bild, spar = spar, welt = welt, heim = STUFEN[heim], mp = mp, ruhig = ruhig}
## Alles Gemessene vergessen (nach Laden, Pause, Umstellen)
func neu(ruhe := 0.0) -> void: _ruhe = maxf(_ruhe, ruhe); _boese_g = 0; _boese_c = 0; _gut_g = 0.0; _gut_c = 0.0; _gut_z = 0.0; _gut_r = 0.0

## Eine Messung (etwa 1 s): Bildzeit, Grafikzeit, Prozessorzeit, jeweils der mittlere Wert in ms. Einzelne Haenger zaehlen so nicht.
## Rueckgabe: was sich geaendert hat (BILD | SPAR | STUFE | WELTSTUFE)
func takt(sek: float, ms: float, gpu: float, cpu: float) -> int:
	_t += sek; _ruhe -= sek; var b := 1000.0 / (minf(ruhezahl(hertz), ziel) if ruhig else ziel); var fehlt := ms > b * 1.07
	if gpu <= .01: gpu = ms if fehlt and cpu < ms * .75 else minf(ms, b) * .75          # die Karte misst nicht: was der Prozessor nicht erklaert, ist Grafik
	var g := gpu > b * .95 or fehlt and gpu > b * .78; var c := cpu > b * .95 or fehlt and cpu > b * .78
	engpass = ("grafik" if gpu >= cpu else "prozessor") if g and c else ("grafik" if g else ("prozessor" if c else ""))
	_boese_g = _boese_g + 1 if g and (gpu >= cpu or gpu > b * .95) else 0; var bc := maxf(b, PROZ_REICHT)
	_boese_c = _boese_c + 1 if c and (cpu > bc * .95 or ms > bc * 1.07 and cpu > bc * .78) else 0
	_gut_g = _gut_g + sek if gpu < b * .70 and (not fehlt or c) else 0.0; _gut_c = _gut_c + sek if welt > 0 and cpu * WELT_KOSTEN[welt - 1] / WELT_KOSTEN[welt] < bc * .84 and ms <= bc * 1.07 else 0.0
	_gut_z = _gut_z + sek if gpu < b * .92 and (not fehlt or c) else 0.0; _mittel = gpu if _gut_z <= sek else lerpf(_mittel, gpu, .25)
	if stufe > heim and _t - _hoch_s > 300.0: heim = stufe
	if _ruhe > 0.0: return NICHTS
	if ruhig and not nur_bild:
		_gut_r = _gut_r + sek if not fehlt or not g else 0.0; if _gut_r >= 12.0 and _t - _ruhig_seit > _strafe_r and _wieder_60(gpu, cpu): return RUHE | STUFE | BILD
	if _boese_g >= (1 if gpu > b * 1.6 else 2): return _weniger_grafik(ms, gpu, b)
	var luft := _gut_g >= _geduld_g or _gut_z >= _geduld_g * 3.0 + 5.0          # viel Luft: bald hoeher. Ein bisschen Luft: erst nach langer Ruhe
	if nur_bild: return _mehr_grafik(gpu if _gut_g >= _geduld_g else _mittel, b) if luft else NICHTS
	if _boese_c >= 3: return _weniger_welt(ms, cpu)
	if stufe < heim and not ruhig and _gut_z >= 8.0 and _t > _sperre and _zurueck(b): return STUFE | BILD
	if luft: var r := _mehr_grafik(gpu if _gut_g >= _geduld_g else _mittel, b); if r != NICHTS: return r
	if _gut_c >= _geduld_c and welt > 0:
		welt -= 1; _hoch_c = _t; grund = "Prozessor hat Luft (%.1f ms)" % cpu; neu(4.0); return WELTSTUFE
	return NICHTS

func _weniger_grafik(ms: float, gpu: float, b: float) -> int:
	if _t - _hoch_g < 15.0: _geduld_g = minf(_geduld_g * 2.0, 160.0)                                   # der letzte Schritt nach oben war zu viel
	_hoch_g = -99.0; grund = "Grafik zu langsam (%.1f von %.1f ms)" % [gpu, b]; var knapp := ms > 1000.0 / 72.0 or ziel <= 60.5
	var u := (boden(mp) if ruhig and not nur_bild else BILD_MIN) if knapp else (.62 if ms > 1000.0 / 90.0 else .68)                                                                  # ab 72 Bildern pro Sekunde nicht das ganze Bild opfern, ab 90 noch weniger
	if bild > u + .005:
		var s := sqrt(maxf(bild * bild * (1.0 - (1.0 - b * .84 / gpu) / ANTEIL), 0.0)); bild = snappedf(maxf(u, clampf(s, bild - (.45 if gpu > b * VIEL else (.16 if gpu > b * 1.5 else .08)), bild - .02)), .01)
		if not nur_bild and _t - _runter_b < 420.0 and _tief < bild and _tief > bild - .14: bild = maxf(u, _tief)          # gleich dahin, wo es vorhin schon enden musste, statt in vielen kleinen Schritten
		_tief = bild; _runter_b = _t; neu(2.0); return BILD
	if nur_bild: return NICHTS
	if gpu > b * VIEL and knapp and stufe > 0: spar = SPAR_MAX[STUFEN[stufe]]                          # einzelne Effekte retten das nicht mehr: gleich die naechste Stufe
	if spar < (SPAR_MAX[STUFEN[stufe]] if knapp else mini(2, SPAR_MAX[STUFEN[stufe]])): spar += 1; _runter_s = _t; neu(3.0); return SPAR
	if knapp and stufe > 0:
		_strafe = minf(_strafe * 2.0, 1800.0) if _t - _hoch_s < 900.0 else 90.0          # gerade erst hochgegangen und schon wieder zu langsam: naechster Versuch viel spaeter
		stufe -= 1; spar = 0; bild = BILD_GUT if gpu < b * VIEL else .6; _sperre = _t + _strafe; neu(8.0); return STUFE | BILD
	return _ruhig_an("Karte schafft keine 60 (%.1f ms)" % gpu) if stufe == 0 else NICHTS
func _mehr_grafik(gpu: float, b: float) -> int:
	var was := NICHTS; var bis := BILD_GUT if spar > 0 and not nur_bild else 1.0
	if not nur_bild and _t - _runter_b < HALTEN_BILD: return NICHTS
	if bild < bis - .005:
		var s := minf(bis, bild + clampf(bild * (sqrt(1.0 + maxf(0.0, b * .82 / maxf(gpu, .01) - 1.0) / ANTEIL) - 1.0), .04, .12)); if gpu * (1.0 + ANTEIL * (s * s / (bild * bild) - 1.0)) < b * .84: bild = snappedf(s, .01); was = BILD
	elif nur_bild: return NICHTS
	elif spar > 0:
		if gpu * 1.12 < b * .84 and _t - _runter_s > HALTEN_SPAR: spar -= 1; was = SPAR
	elif stufe < hoechste and not ruhig and _t > _sperre and gpu < b * .60: stufe += 1; spar = 0; bild = BILD_GUT; was = STUFE | BILD; _hoch_s = _t
	if was == NICHTS: return was
	_hoch_g = _t; grund = "Grafik hat Luft (%.1f von %.1f ms)" % [gpu, b]; neu(8.0 if was & STUFE else 2.0); return was
## Schwache Karte: lieber 30 bis 40 gleichmaessige Bilder als 60 mit Rucklern
func _ruhig_an(warum: String) -> int:
	if ruhig or nur_bild or ziel < 46.0: return NICHTS
	_strafe_r = minf(_strafe_r * 2.0, 3600.0) if _t - _ruhig_weg < 900.0 else 120.0
	ruhig = true; _ruhig_seit = _t; _runter_b = -9999.0; _tief = 1.0; grund = warum + ", dafür gleichmäßig %d" % ruhezahl(hertz); neu(5.0); return RUHE
## Passt es nach der Messung wieder mit 60 (oder mehr)? Erst die Stufe von vorher, sonst "niedrig" mit so wenig Sparschritten wie noetig
func _wieder_60(gpu: float, cpu: float) -> bool:
	var b := 1000.0 / ziel; if cpu > b * .80: return false
	_mittel = gpu; if stufe < heim and _t > _sperre and _zurueck(b): ruhig = false; _ruhig_weg = _t; return true
	var q: Array = KOSTEN.niedrig; var eins: float = gpu / ((q[0] + (q[1] * bild * bild + q[2]) * mp) * sparwert("niedrig", spar))
	for s in SPAR_MAX.niedrig + 1:
		var x := _passt(b * .74 / eins / sparwert("niedrig", s), "niedrig", mp)
		if x >= (.67 if s < SPAR_MAX.niedrig else BILD_MIN): ruhig = false; _ruhig_weg = _t; spar = s; bild = snappedf(minf(x, BILD_GUT if s > 0 else 1.0), .01); _hoch_g = _t; grund = "Karte schafft wieder 60 (%.1f ms)" % gpu; neu(8.0); return true
	return false
## Zurueck zur Stufe, die zur Karte passt (oder wenigstens naeher heran), sobald sie nach dem Kostenverhaeltnis samt brauchbarer Aufloesung in 82 % der Bildzeit passt
func _zurueck(b: float) -> bool:
	var q: Array = KOSTEN[STUFEN[stufe]]; var eins: float = _mittel / ((q[0] + (q[1] * bild * bild + q[2]) * mp) * sparwert(STUFEN[stufe], spar))          # so viele echte ms je geschaetzte ms
	for i in range(heim, stufe, -1):
		for sp in 3:
			var z: Array = KOSTEN[STUFEN[i]]; var s: float = sqrt(maxf((b * .82 / eins / sparwert(STUFEN[i], sp) - z[0] - z[2] * mp) / (z[1] * mp), 0.0))
			if _reicht(s, i, mp):
				stufe = i; spar = sp; bild = snappedf(minf(s, 1.0), .01); _hoch_g = _t; _hoch_s = _t; grund = "Grafik wieder frei (%.1f von %.1f ms)" % [_mittel, b]; neu(8.0); return true
	return false
func _weniger_welt(ms: float, cpu: float) -> int:
	if _t - _hoch_c < 40.0: _geduld_c = minf(_geduld_c * 2.0, 600.0)
	_hoch_c = -99.0; var knapp := ms > 1000.0 / 58.0
	if welt >= WELT.size() - 1 and knapp and stufe == 0 and cpu > 1000.0 / 48.0 and not ruhig: return _ruhig_an("Prozessor schafft keine 60 (%.1f ms)" % cpu)
	if welt >= (WELT.size() - 1 if knapp else 2): return NICHTS                                        # fuer 120 statt 90 Bilder die Stadt nicht leer raeumen
	welt += 1; grund = "Prozessor zu langsam (%.1f ms)" % cpu; neu(4.0); return WELTSTUFE
