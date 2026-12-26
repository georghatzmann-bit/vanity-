extends RefCounted
## WAERME. Echte Temperaturen in Grad C fuer jedes Moped, 0.2.2. bike.gd _waerme() ruft takt() je Physikschritt, verschleiss.gd bremse() mit 10 Hz. Laeuft auch ohne Moped (dev/test_verschleiss.gd balance).
##
## RECHNUNG: Ein Klotz Metall. Rein kommt Waerme je nach Last und Drehzahl, raus geht sie mit dem Fahrtwind (Luft), dem Geblaese (Star, Habicht) oder dem Kuehler (Beta, Jetforce, Ninja).
##   Motor.heat(p) bestimmt, wie heiss er bei Dauervollgas mit Fahrtwind wird: 0,6 normal, ab 0,9 wird es eng, ab 1,0 klemmt er auch in voller Fahrt nach rund drei Minuten Vollgas (mager, viel Fruehzuendung). Im Stand fehlt der Wind, darum macht ein Burnout JEDEN Motor heiss, normales Fahren keinen.
##   Gemessen (dev/test_hitze.gd burnout, W und S im Stand, ab Stadttemperatur): S51 Serie nach rund 70 s heiss, nach 150 s klemmt er. Voll getunt 55 und 120 s. E Ride 90 s, nach 145 s schaltet er ab. Jetforce 70er 66 und 147 s, 95er 56 und 126 s, Ninja Serie 87 und 233 s, Beta Serie rund 90 s. Star und Habicht haben ein Geblaese und werden nicht heiss, die Serien-Jetforce schafft gar keinen Burnout.
## Quellen: Zweitakter luftgekuehlt, Kopf an der Kerze: Bummeln 140-165, normal 175-200, ab 205-230 zu heiss, 260 kurz vor Schluss (yamaha-enduros.com 20005, modernvespa.com 194822).
##   Wasser: 90-95 normal, Warnlampe 110 (motor-talk.de 5984003). E-Antrieb: Regler nimmt ab 85 Grad linear Strom weg, bei 100 ist Schluss (VESC-Standard).
##
## LESEN  T Motor (E Ride: heissestes Teil im Verhaeltnis) · anteil 0..1: 0,3 kalt, 0,6 normal, 0,9 heiss, 1,0 Schluss (bike.hitze) · stufe() 0 gut, 1 heiss, 2 gleich ist Schluss, 3 Schluss · leistung() Faktor
##        teil "Motor" | "Regler" | "Akku" · grad() ganze Grad C zum Anzeigen · bremse_v, bremse_h Grad C · bremst_v(), bremst_h() Faktor (heisse Bremsen lassen nach)
## NULL Aufwand: ein paar Rechnungen je Takt, keine Objekte.

enum {LUFT, GEBLAESE, WASSER, VIERTAKT, STROM}
## normal = Kopf bei Dauervollgas (heat 0,6) · je_heat, je_ps Aufschlaege · heiss, schluss Schwellen · c Waermespeicher J/K bei 50 cm3 · steh = so viel Kuehlung bleibt ohne Fahrtwind
const W := [
	{normal = 190.0, je_heat = 150.0, je_ps = 9.0, heiss = 220.0, schluss = 250.0, c = 1750.0, steh = 0.24},
	{normal = 190.0, je_heat = 150.0, je_ps = 9.0, heiss = 220.0, schluss = 250.0, c = 1750.0, steh = 0.0},
	{normal = 92.0, je_heat = 50.0, je_ps = 3.0, heiss = 105.0, schluss = 118.0, c = 4600.0, steh = 0.25},
	{normal = 92.0, je_heat = 50.0, je_ps = 0.0, heiss = 106.0, schluss = 119.0, c = 8000.0, steh = 0.25},
	{normal = 70.0, je_heat = 0.0, je_ps = 0.0, heiss = 85.0, schluss = 100.0, c = 900.0, steh = 0.5}]
## E Ride: [Verlust in W bei vollem Strom, Speicher J/K, Kuehlung im Stand W/K, mit Fahrtwind dazu, ab hier wird abgeregelt, hier ist Schluss]
const E := {Motor = [2300.0, 5600.0, 9.0, 26.0, 115.0, 135.0], Regler = [720.0, 900.0, 3.8, 9.0, 85.0, 100.0], Akku = [1100.0, 13500.0, 5.0, 20.0, 55.0, 65.0]}
## So viel Last zaehlt beim Burnout (W und S im Stand), je Art der Kuehlung: Das Rad dreht frei, der Motor hat wenig Moment, aber keinen Wind. Serie wird nach rund einer Minute heiss, getunt frueher
const BURNOUT := [0.46, 0.46, 0.43, 0.75, 0.85]
var bo_last := 0.46                                            ## BURNOUT fuer dieses Moped. Schwache mit Wasser (Beta Serie) quaelen sich dabei mehr, sonst wuerden sie erst nach ueber zwei Minuten heiss
const LUFT_C := 20.0
const TROMMEL := 520.0                                         ## Waermespeicher einer Bremse J/K
const BREMSE_AB := 230.0                                       ## Trommel: ab hier riecht es und sie laesst nach, 150 Grad spaeter greift nur noch gut die Haelfte
const SCHEIBE_AB := 360.0                                      ## Scheibenbremsen (Beta, E Ride, Ninja, Jetforce) halten mehr aus

var art := LUFT
var heat := 0.6                                                ## Motor.heat(p) samt Aufschlag aus Schaeden (mageres Gemisch, Kuehler undicht), darf sich jederzeit aendern
var kuehl_x := 1.0                                             ## Kuehlung noch da: 1 ganz, 0,3 Kuehler fast leer
var T := 45.0
var teil := "Motor"
var bremse_v := LUFT_C; var bremse_h := LUFT_C
var _q := 2300.0; var _c := 1450.0; var _ln := 0.0; var _v := 17.0; var _w: Dictionary = W[0]; var _e := {Motor = 30.0, Regler = 30.0, Akku = 25.0}

## Nach jedem Umbau: bike = Moped-id, p = Motor.params, ps = Spitzenleistung. Neue Mopeds brauchen in data/parts.json base.kuehlung "luft" | "geblaese" | "wasser", sonst gilt Luft
const VON_ID := {star = GEBLAESE, habicht = GEBLAESE, beta = WASSER, jet = WASSER}
func setup(bike: String, p: Dictionary, ps: float) -> void:
	teil = "Motor"; _an = false
	art = STROM if p.antrieb == "elektro" else VIERTAKT if p.antrieb == "viertakt" else {"luft": LUFT, "geblaese": GEBLAESE, "wasser": WASSER}.get(str(p.get("kuehlung", "")), VON_ID.get(bike, LUFT))
	_w = W[art]; _q = 2300.0 * pow(maxf(ps, 2.0) / 3.7, 0.42); _c = float(_w.c) * (pow(maxf(float(p.ccm), 40.0) / 50.0, 0.35) if art < VIERTAKT else 1.0); _ln = float(_w.je_ps) * log(maxf(ps, 2.5) / 3.7)
	bo_last = float(BURNOUT[art]) * (lerpf(1.33, 1.0, smoothstep(2.5, 8.0, ps)) if art == WASSER else 1.0)
	_v = clampf(pow(maxf(ps, 2.0) * 735.5 * 0.85 / (0.6 * maxf(float(p.cda), 0.3)), 1.0 / 3.0), 12.0, 40.0)      # so schnell waere er mit der Leistung: dort gilt die volle Kuehlung
## Anderes Moped oder neu im Spiel: handwarm
func kalt() -> void: _an = false; T = 45.0 if art < WASSER else 40.0; _e = {Motor = 30.0, Regler = 30.0, Akku = 25.0}; bremse_v = LUFT_C; bremse_h = LUFT_C; _e_max()

## last = abgegebene Leistung 0..1 (Nitro darueber) · dreh = Drehzahl 0..1 · v in m/s · laeuft = Motor an · strom = Anteil vom Hoechststrom (nur E Ride: last ist dort das Moment)
func takt(dt: float, last: float, dreh: float, v: float, laeuft: bool, nass := 0.0) -> void:
	var x := minf(absf(v) / _v, 1.3); var regen := 1.0 + 0.12 * nass
	if art == STROM: _strom(dt, last, dreh, x, regen); return
	var q := _q * (0.10 + 0.86 * pow(maxf(last, 0.0), 0.8) + 0.04 * dreh) if laeuft else 0.0
	var ha := _q / maxf(float(_w.normal) + (heat - 0.6 + 4.0 * maxf(heat - 0.9, 0.0)) * float(_w.je_heat) + _ln - LUFT_C, 30.0); var k := 0.0
	if art == GEBLAESE: k = 0.17 + 0.46 * (dreh if laeuft else 0.0) + 0.32 * x
	else: k = float(_w.steh) + (1.0 - float(_w.steh)) * pow(x, 0.7)
	if art >= WASSER:
		if art == VIERTAKT and T > 98.0: k = maxf(k, 0.42)                                                 # der Luefter springt an
		k = 0.06 + 1.02 * k * smoothstep(70.0, 88.0, T) * kuehl_x                                          # Thermostat: erst warm laufen, dann kuehlen
	T += dt * (q - ha * k * regen * (T - LUFT_C)) / _c; _merke()
func _strom(dt: float, strom_: float, leist: float, x: float, regen: float) -> void:
	for n: String in E:
		var a: Array = E[n]; var i := leist if n == "Akku" else strom_
		_e[n] = float(_e[n]) + dt * (float(a[0]) * i * i - (float(a[2]) + float(a[3]) * pow(x, 0.7)) * kuehl_x * regen * (float(_e[n]) - LUFT_C)) / float(a[1])
	_e_max(); _merke()
## Das Zeichen flackert nicht an der Schwelle: heiss bleibt heiss, bis er ein Stueck darunter ist
var _an := false
func _merke() -> void: var h := heiss_ab(); _an = T >= h or _an and T > h - (0.1 if art == STROM else 0.2) * (schluss_ab() - h)
func _e_max() -> void:
	if art != STROM: return
	var b := -9.0
	for n: String in E: var r := (float(_e[n]) - float(E[n][4])) / (float(E[n][5]) - float(E[n][4])); if r > b: b = r; teil = n
	T = float(_e[teil])
func heiss_ab() -> float: return float(E[teil][4]) if art == STROM else float(_w.heiss)
func schluss_ab() -> float: return float(E[teil][5]) if art == STROM else float(_w.schluss)

## 0..1+: darauf hoeren Klang, Rauch und Anzeige. Setzen geht auch (Tests, abkuehlen lassen)
var anteil: float:
	get:
		if T >= heiss_ab(): return 0.9 + 0.1 * (T - heiss_ab()) / (schluss_ab() - heiss_ab())
		var n := minf(float(_w.normal), heiss_ab() - 10.0); return 0.3 + 0.3 * (T - LUFT_C) / (n - LUFT_C) if T < n else 0.6 + 0.3 * (T - n) / (heiss_ab() - n)
	set(x):
		var n := minf(float(_w.normal), heiss_ab() - 10.0); var t := LUFT_C + (n - LUFT_C) * (x - 0.3) / 0.3 if x < 0.6 else n + (heiss_ab() - n) * (x - 0.6) / 0.3 if x < 0.9 else heiss_ab() + (schluss_ab() - heiss_ab()) * (x - 0.9) / 0.1
		if art == STROM:
			for q: String in E: _e[q] = lerpf(LUFT_C, float(E[q][4]), clampf((x - 0.3) / 0.6, 0.0, 1.0))      # alle Teile gleich warm, das empfindlichste darueber
			_e[teil] = t; _e_max()
		else: T = t
func stufe() -> int: var h := heiss_ab(); var s := schluss_ab(); return int(_an) if T < h else 1 if T < h + (s - h) * 0.55 else 2 if T < s else 3
func grad() -> int: return roundi(T)
## Heiss zieht er etwas schlechter. E Ride: der Regler nimmt deutlich Strom weg
func leistung() -> float: return 1.0 - (0.34 if art == STROM else 0.13) * clampf((T - heiss_ab()) / (schluss_ab() - heiss_ab()), 0.0, 1.0) if T > heiss_ab() else 1.0
## Abkuehlen im Stand nach einem Klemmer: in `sek` Sekunden wieder unter die Schwelle
func ruhe(dt: float, sek: float) -> void:
	var z := heiss_ab() - 0.45 * (schluss_ab() - heiss_ab())
	if art == STROM: for n: String in E: var a := float(E[n][4]) - 0.45 * (float(E[n][5]) - float(E[n][4])); if float(_e[n]) > a: _e[n] = move_toward(float(_e[n]), a, dt * (float(E[n][5]) - a) / maxf(sek, 1.0))
	if art == STROM: _e_max()
	elif T > z: T = move_toward(T, z, dt * (schluss_ab() - z) / maxf(sek, 1.0))

## Bremsen: j_v, j_h = Reibarbeit in J in diesem Zeitraum
func bremse(dt: float, j_v: float, j_h: float, v: float) -> void:
	var k := (5.0 + 1.1 * absf(v)) * dt / TROMMEL
	bremse_v += j_v / TROMMEL - k * (bremse_v - LUFT_C); bremse_h += j_h / TROMMEL - k * (bremse_h - LUFT_C)
func greift(t: float) -> float: var ab := BREMSE_AB if art < WASSER else SCHEIBE_AB; return 1.0 if t < ab else 1.0 - 0.45 * smoothstep(ab, ab + 150.0, t)
