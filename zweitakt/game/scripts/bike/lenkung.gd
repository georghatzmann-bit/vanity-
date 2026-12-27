extends RefCounted
## LENKUNG "Masse mit Blick" (0.2.2, zweite Fassung). Gerechnet wird je Physik-Takt, benutzt von bike.gd (_controls ruft taste(), _lenken ruft takt()).
## Drei Dinge haengen hintereinander wie bei einem echten Fahrer, jedes ist eine Feder ohne Nachschwingen:
##   1. TASTE = Wunsch nach KURVE (nicht nach Schraeglage), in zwei Stufen. Antippen: feine Korrektur. Halten: normales Abbiegen (AY_N). Weiter halten: alles, was geht (AY_V).
##   2. NASE (gier) folgt dem Wunsch schnell und weich. Loslassen: sie hoert bald auf zu drehen.
##   3. MOPED (lage) legt sich als schwere Masse dahinter, nie schneller als ROLL, und richtet sich in Ruhe wieder auf. Der KOERPER des Fahrers geht vorneweg.
## BLICK: Ohne Lenktaste laeuft das Moped parallel zur Strasse aus (strassenblick.gd). Gleich nach dem Loslassen darf es dafuer hoechstens AUSROLL drehen, das ist einfach das Ende der Kurve; danach nur noch HILFE: das merkt man nicht.
## Es geht nur um die Richtung, nie zur Mitte: wer links faehrt, bleibt links (26.12. gemessen: ein leichter Zug weg vom Bordstein spart keine einzige Taste, also gibt es keinen). Zeigt die Nase mehr als FERN neben die Strasse, will er abbiegen: dann passiert nichts. Bei "Echt" ist der Blick aus.
## ECKE: Haelt man die Taste in eine Einmuendung oder enge Kurve hinein, weiss der Blick, wie eng sie ist. Die Taste wirkt dann bis EK_AUF kraeftiger oder hoechstens bis EK_AB sanfter. Von selbst dreht nie etwas, auf gerader Strasse ist alles wie ohne.
## GAS (27.12., nach 0.2.2): Die Lenkung nimmt nie Gas weg und bremst nie. Wer zu schnell ist, faehrt einen weiteren Bogen und merkt es selbst. Bis 0.2.2 ging der Fahrer von selbst vom Gas, das fuehlte sich an, als ginge Gas und Lenken nicht zusammen.
##   Eine gehaltene Taste wirkt immer mindestens zur Haelfte (RASTE).
const G := 9.81
## Je Einstellung "Lenkung": T = Faktor auf die Zeiten, N/V = Querbeschleunigung (m/s2) normal / voll, R = kleinster Kreis im Schritttempo (m), ROLL = hoechste Rollrate (Grad/s), M = wie flink die Masse folgt (1/s)
const ARTEN := {
	ruhig = {T = 1.35, N = 4.4, V = 7.8, R = 2.7, ROLL = 50.0, M = 9.0},
	normal = {T = 1.0, N = 5.6, V = 9.3, R = 2.3, ROLL = 66.0, M = 11.0},
	direkt = {T = 0.70, N = 7.2, V = 10.6, R = 2.0, ROLL = 95.0, M = 13.0}}
var STUFE := 0.62                        ## bis hierher (0..1) geht normales Abbiegen, darueber volle Kraft
var T1 := 0.42; var T2 := 0.45           ## s halten bis STUFE / von dort bis voll
var FORM := 0.80                         ## 0..1: so sanft faengt eine Taste an. Antippen bleibt damit eine feine Korrektur, erst Halten lenkt kraeftig
var T_LOS := 0.11; var GEGEN := 1.7      ## s: so schnell laesst der Wunsch nach / so viel schneller mit der Gegentaste
var W_NASE := 14.5                       ## 1/s: so schnell folgt die Nase
var RUCK := 300.0                        ## Grad/s2: so weich kommt das Umlegen in Gang
var AUF := 0.25; var AUF_T := Vector2(0.10, 0.70); var AUF_NEU := 0.45      ## Loslassen richtet das Moped erst zoegernd auf (AUF = Anteil von ROLL, volles Tempo zwischen diesen Sekunden). So bleibt es liegen, wenn man nur kurz loslaesst, nachtippt oder kurz dagegen tippt, statt auf- und wieder umzuklappen (gemessen 25 km/h: 23 -> 2 -> 23 Grad). AUF_NEU s nach dem Wiederdruecken bleibt es so. Die Fahrlinie aendert das nicht, nur die Schraeglage
var W_KOERPER := 8.0                     ## 1/s: so schnell geht der Koerper mit
var HILFE := 4.0; var HILFE_AY := 0.6    ## so viel dreht der Blick hoechstens mit: Grad/s, und nie mehr Kurve als so viel m/s2 (0,7 = 4 Grad Schraeglage, das sieht keiner)
var AUSROLL := 14.0; var AUSROLL_AY := 1.9      ## dasselbe gleich nach dem Loslassen: da gehoert es zur Kurve
var RAST_AB := 0.035                     ## rad: so weit muss die Nase beim Druecken neben die Strasse gezeigt haben, dann hat die Taste zurueck zur Strasse gefuehrt
var RASTE := 0.22; var RAST_F := 0.50    ## s / Anteil: Wer zurueck zur Strasse lenkt, laesst wie jeder Mensch ein bisschen zu spaet los. Zeigt die Nase gerade wieder mit der Strasse, dreht die Taste darum einen Moment nur halb. Nie weniger (bis 0.2.2 fast gar nicht mehr, das fuehlte sich an wie geradeaus)
var AUS_T := 0.95                        ## s: so lange klingt das ab
var BLICK_K := 2.0; var WEG_K := 0.9; var WEG_T := 0.8                       ## 1/s: so zuegig stellt er sich parallel. WEG_K/WEG_T = dasselbe, wenn man von der Strasse WEG gelenkt hat (Spur wechseln, ausweichen): langsamer und erst nach WEG_T Sekunden, sonst zoege es einen zurueck
var FERN := 0.42; var FERN_AUS := 0.56   ## rad: bis hierher ganz, ab da gar nicht mehr
var EK_AUF := 1.35; var EK_AB := 0.80; var EK_W := 6.0      ## EK_W = 1/s, so weich geht das ineinander ueber
var ZAPPEL := 0.65; var ZAPPEL_T := 0.5  ## wer auf gerader Strasse immer schneller links, rechts, links tippt, schaukelt sich selbst auf: dann wirken kurze Tipper nur noch so viel, bis es wieder ruhig ist (1/s, so schnell vergeht das). Halten wirkt wie immer
var eilig := 0.0                         ## 0..1, setzt bike.gd: Wand gestreift oder harte Bremse, da richtet es sich ohne Zoegern auf
var _ecken_u := 0.0; var _ecken_t := 9.0
var stark := 0.0                         ## 0..1, setzt bike.gd: der Motor reisst das Vorderrad allein hoch (E Ride, grosse Umbauten). Da ist man in einer Sekunde viel zu schnell fuer die Ecke, darum hilft er frueher und kraeftiger (gemessen: E Ride kommt damit nicht mehr von der Strasse ab)

var rege := 0.0                          ## 0..1, setzt bike.gd: starke Bremsen (Jetforce, E Ride, Ninja). Man kommt damit langsamer an der Ecke an als mit der S51, lenkt deshalb leicht zu frueh ein und tippt mitten in der Ecke dagegen. Ohne Hilfe schwenkt sie dann mit 40 Grad/s in die falsche Richtung und kommt nicht mehr herum (27.12. gemessen)

var art: Dictionary = ARTEN.normal
var druck := 0.0                         ## -1..1: wie weit die Taste schon wirkt
var hand := 0.0                          ## -1..1: dieselbe Taste ohne Stufen, nach 1/3 s voll da: fuer Wheelie und Luft
var anteil := 0.0                        ## -1..1: Kurve im Verhaeltnis zur engsten (Kette, Effekte, Wheelie)
var gier := 0.0; var gier_d := 0.0       ## rad/s, + = rechts
var lage := 0.0; var lage_d := 0.0       ## rad, + = rechts
var koerper := 0.0; var koerper_d := 0.0
var blick := 0.0                         ## rad/s, die der Blick gerade dreht (Pruefstand)
var _u := 0.0; var halt := 0.0; var _los := 9.0; var _h := 0.0; var _nach := 0.0; var _kn := 0.5; var _war := 0.0; var _ra := 0.0; var _rf := 0.0; var _zu := false; var _heim := false; var zappel := 0.0; var _seite := 0.0; var _gerade := false; var _auf := 9.0; var _ek := 1.0

func neu() -> void:
	druck = 0.0; hand = 0.0; anteil = 0.0; gier = 0.0; gier_d = 0.0; lage = 0.0; lage_d = 0.0; koerper = 0.0; koerper_d = 0.0; blick = 0.0; halt = 0.0; _los = 9.0; _h = 0.0; _nach = 0.0; _war = 0.0; _ra = 0.0; _rf = 0.0; _zu = false; _heim = false; zappel = 0.0; _gerade = false; _auf = 9.0; _ek = 1.0; _ecken_u = 0.0; _ecken_t = 9.0
## Kritisch gedaempfte Feder, genau gerechnet: x folgt z, ohne je darueber hinaus zu schwingen
static func feder(x: float, v: float, z: float, w: float, dt: float) -> Vector2: var e := x - z; var t := v + w * e; var f := exp(-w * dt); return Vector2(z + (e + t * dt) * f, (v - w * t * dt) * f)
static func kurve(v: float, ay: float, r0: float) -> float: var a := r0 * r0; var b := v * v / ay; return 1.0 / sqrt(sqrt(a * a + b * b * b * b))

## Taste (oder Stick) u -1..1. flott = Eigenart des Mopeds (1 = S51)
func taste(dt: float, u: float, flott: float) -> void:
	var los := absf(u) < 0.02; var f := flott / float(art.T); zappel = maxf(zappel - dt * ZAPPEL_T, 0.0)
	if not los and signf(u) != _u:                                            # neu gedrueckt
		if u * _seite < 0.0 and _los < 1.0: zappel = minf(zappel + 1.0, 4.0)
		_seite = signf(u)
	if _gerade: f *= lerpf(lerpf(1.0, ZAPPEL, smoothstep(1.0, 3.0, zappel)), 1.0, smoothstep(0.45, 0.85, halt))
	if los or u * druck < 0.0: druck = move_toward(druck, 0.0, dt / T_LOS * flott * maxf(absf(druck), 0.35) * (1.0 if los else GEGEN))
	else: druck = move_toward(druck, u, dt * f * (STUFE / T1 if absf(druck) < STUFE or absf(u) < absf(druck) else (1.0 - STUFE) / T2))
	hand = move_toward(hand, 0.0 if los else u, dt * (8.0 if los or u * hand < 0.0 else 3.0) * flott)
	if los: _los += dt; halt = 0.0
	else: _los = 0.0; halt += dt; if u * gier < -0.02: halt = 0.0
	_u = 0.0 if los else signf(u); anteil = _form()

## Wunsch in zwei Stufen -> Anteil der engsten Kurve. _kn = normale Stufe im Verhaeltnis zur vollen
func _form() -> float:
	var a := absf(druck); if a < 0.0005: return 0.0
	var l := minf(a / STUFE, 1.0); l = l * (1.0 - FORM) + l * l * (3.0 - 2.0 * l) * FORM; var m := clampf((a - STUFE) / (1.0 - STUFE), 0.0, 1.0); m = m * m * (3.0 - 2.0 * m)
	return signf(druck) * lerpf(l * _kn, 1.0, m)

## Ein Takt am Boden. rmax = groesste Gierrate jetzt (Naesse, Bremse, ein Rad schon drin), rn = normale Stufe, v = Tempo laengs, sb = Strassenblick oder null
func takt(dt: float, v: float, rmax: float, rn: float, flott: float, einrad: float, sb: RefCounted) -> void:
	_kn = clampf(rn / maxf(rmax, 0.01), 0.1, 1.0); anteil = _form(); var z := anteil * rmax
	_gerade = sb != null and sb.da and absf(sb.winkel) < 0.21
	var u := _u
	if _los > 0.0:
		if _war > RAST_AB: _heim = true                                       # die letzte Taste hat zurueck zur Strasse gefuehrt
		_war = 0.0; _zu = false; _ra = 0.0
	else:
		_heim = false
		if u != 0.0 and sb != null and sb.da:
			_war = maxf(_war, u * sb.winkel)
			if not _zu and _war > RAST_AB and u * (sb.winkel - gier * 2.0 / W_NASE * 0.8) <= 0.0: _zu = true; _ra = RASTE
	_ra -= dt; _rf = move_toward(_rf, 1.0 if _ra > 0.0 else 0.0, dt / (0.05 if _ra > 0.0 else 0.20)); z *= lerpf(1.0, RAST_F, _rf)
	# Ecke: die gehaltene Taste passt sich der Kurve ein wenig an
	var ek := 1.0
	if u != 0.0 and sb and sb.ecke: ek = clampf(v * sb.k_soll * u / maxf(absf(z), 0.05), EK_AB, EK_AUF)
	if stark > 0.0:      # sehr starkes Moped, mitten in der Ecke kurz dagegen getippt: das ist eine Korrektur, keine neue Ecke. Sonst schwenkt es herum und kommt danach nicht mehr hinein
		if u != 0.0 and sb and sb.ecke and (halt > 0.5 or _ecken_u == 0.0): _ecken_u = u; _ecken_t = 0.0
		_ecken_t += dt; if _ecken_t > 1.0: _ecken_u = 0.0
		if u * _ecken_u < 0.0 and halt < 0.4: ek = lerpf(ek, minf(ek, 0.6), stark)
	if u != 0.0 and sb and sb.gegen and rege > 0.0 and halt < 0.4: ek = lerpf(ek, clampf(v * sb.k_soll * u / maxf(absf(z), 0.05), 0.4, 1.0), rege)      # mitten in der Ecke kurz dagegen getippt: nur so viel, wie die Ecke es braucht
	_ek = 1.0 if u == 0.0 else move_toward(_ek, ek, dt * EK_W); z = clampf(z * _ek, -rmax, rmax)
	# Blick: nur ohne Taste
	var an := 0.0; var hz := 0.0; var frei := _los > 0.0
	if frei and sb and sb.da:
		var kommt: float = sb.winkel - gier * 2.0 / W_NASE * 0.7 - z * 0.1               # dreht sie noch nach, zaehlt das schon mit
		an = 1.0 - smoothstep(FERN, FERN_AUS, absf(kommt)); _nach = exp(-_los / AUS_T) if _heim else 0.0; var cap := lerpf(minf(deg_to_rad(HILFE), HILFE_AY / maxf(v, 1.0)), _rollt(v), _nach)
		hz = clampf(v * sb.kruemm + (BLICK_K if _heim else WEG_K) * kommt, -cap, cap)
	_h = move_toward(_h, an, dt / (0.08 if an < _h or _heim else WEG_T)); blick = _h * hz; z += blick
	var wn := W_NASE * lerpf(1.0, 0.5, einrad); var q := feder(gier, gier_d, z, wn, dt); gier = q.x; gier_d = q.y

func _rollt(v: float) -> float: return minf(deg_to_rad(AUSROLL), AUSROLL_AY / maxf(v, 1.0)) * (1.0 + 0.7 * stark)      # sehr starkes Moped: es ist am Ausgang schneller, also muss das Ende der Kurve auch schneller kommen, sonst treibt es an den Bordstein

## Die Masse: Schraeglage folgt der Kurve. frei = ohne Rollgrenze (Drift)
func masse(dt: float, ziel: float, flott: float, einrad: float, wild: float) -> void:
	var w := float(art.M) * flott * lerpf(1.0, 0.6, einrad) * lerpf(1.0, 1.4, wild); var q := feder(lage, lage_d, ziel, w, dt)
	var c := deg_to_rad(float(art.ROLL)) * _zoegert(dt, ziel) * (1.0 + 0.3 * smoothstep(0.10, 0.35, (absf(lage) - absf(ziel)) * (1.0 if lage * ziel >= 0.0 else 0.0))) * flott * lerpf(1.0, 0.7, einrad) * lerpf(1.0, 2.2, wild)
	var a := deg_to_rad(RUCK) * flott * flott * lerpf(1.0, 2.5, wild) * dt * (float(art.ROLL) / 44.0); var nd := clampf(clampf(q.y, -c, c), lage_d - a, lage_d + a)
	lage += nd * dt; lage_d = nd
## 0..1: so viel von der hoechsten Rollrate ist beim Aufrichten gerade erlaubt
func _zoegert(dt: float, ziel: float) -> float:
	var rein := _u * lage > 0.0; _auf = 0.0 if rein else _auf + dt
	if absf(ziel) >= absf(lage) and ziel * lage > 0.0 or rein and halt > AUF_NEU: return 1.0
	return lerpf(AUF, 1.0, maxf(smoothstep(AUF_T.x, AUF_T.y, _auf), eilig))
func leib(dt: float, v: float, rmax: float) -> void: var q := feder(koerper, koerper_d, atan(v * anteil * rmax / G) + 0.10 * clampf(druck / STUFE, -1.0, 1.0), W_KOERPER, dt); koerper = q.x; koerper_d = q.y
