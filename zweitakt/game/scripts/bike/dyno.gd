extends RefCounted
## Leistungspruefstand fuer die Werkstatt. Nutzt genau dieselbe Rechnung wie die Fahrphysik (engine.gd).
##   curve(cfg)            [(Drehzahl, PS, Nm)]  mit vollem Turbo-Druck
##   stats(cfg)            alle Werte fuer Balken und Karten; *_n = 0..1. Dazu passung, hitze, stil, polizei, laden, komfort
##   hinweise(cfg)         [{text, art}] Tipps zur Abstimmung (Kruemmer, Vergaser, Kupplung, Hitze ...) in einfachen Worten
##   wheelie_art(cfg)      Satz fuer Werkstatt/Handy, z. B. "Wheelie: kurz, mit Kupplung". wheelie_stufe(cfg) = 0 nur Kupplung, 1 Gas und zurücklehnen, 2 Gas reicht
##   vergleich(cfg, teil)  {vorher, nachher, plus: {ps, nm, vmax ...}}  fuer die Vorschau vor dem Kauf
const Motor := preload("res://scripts/bike/engine.gd")
const Vario := preload("res://scripts/bike/vario.gd")
const G := 9.81
const FAHRER := Motor.FAHRER
const HAFTET := 0.88                       ## Anteil der Reifenhaftung, den er beim Anfahren wirklich auf die Strasse bringt (gemessen)
const T_GAS := 0.10                        ## bis das Gas offen ist (s). Danach dreht der Motor hoch, dann greift die Kupplung
const T_SCHALT := 0.10                     ## so lange braucht die Kupplung nach dem Gangwechsel, bis wieder voller Zug da ist

## [Vector3(Drehzahl, PS, Nm), ...] von Leerlauf bis Drehzahlgrenze
static func curve(cfg: Dictionary) -> Array[Vector3]:
	var p := Motor.params(cfg); var out: Array[Vector3] = []
	var n := 1500.0 if p.antrieb != "elektro" else 100.0
	while n <= float(p.n_max) + 1.0:
		var t := maxf(0.0, Motor.full(p, n)); out.append(Vector3(n, t * n * 0.10471976 / 735.5, t)); n += 100.0
	return out

static func _nitro(_p: Dictionary, on: float) -> float: return lerpf(1.0, float(_p.nitro_x), on)

static func resist(p: Dictionary, v: float, m: float) -> float:
	return 0.6 * float(p.cda) * v * v + 0.018 * float(p.rollwid) * (float(p.roll_v) * 0.4 + float(p.roll_h) * 0.6) * (m * G + 0.6 * (float(p.ab_v) + float(p.ab_h)) * v * v) * (1.0 + v * 0.008)

## Zugkraft am Hinterrad (N): Kupplung und Kette begrenzen
static func force(p: Dictionary, nm: float, i: float) -> float:
	var t := minf(nm, float(p.kupplung_nm)) * i
	if t > float(p.kette_nm): t = float(p.kette_nm) + (t - float(p.kette_nm)) * 0.35
	return t * float(p.eta) / float(p.rad_h)

static var _stufen := PackedFloat64Array()
## Hoechste Geschwindigkeit in m/s aus Leistung, Uebersetzung und Fahrwiderstand
static func vmax(p: Dictionary, nitro := 0.0) -> float:
	var m := float(p.masse) + FAHRER; var best := 0.0
	if _stufen.is_empty():                                                 # erst fertig bauen, dann hinlegen: zwei Nebenfaeden der Werkstatt rechnen zugleich
		var l := PackedFloat64Array(); var w := 4.0
		while w < 140.0: l.append(w); w += 0.1
		_stufen = l
	if p.antrieb == "vario":                                               # stufenlos: bei jedem Tempo die Übersetzung, die der Riemen dort hat. Von oben grob in Metern je Sekunde, dann fein: gleiches Ergebnis wie Stufe für Stufe, rund achtmal schneller
		var los := Vario.n_los(p); var mx := _nitro(p, nitro); var sx := float(p.rakete_n) + float(p.duese_n) if nitro > 0.0 else 0.0; var k := _stufen.size() - 1
		while k >= 0 and Vario.lage(p, _stufen[k], los).z * mx + sx <= resist(p, _stufen[k], m): k -= 10
		var o := mini(k + 9, _stufen.size() - 1) if k >= 0 else 9
		while o > maxi(k, -1) and Vario.lage(p, _stufen[o], los).z * mx + sx <= resist(p, _stufen[o], m): o -= 1
		return _stufen[o] if o >= 0 else 0.0
	# Von oben nach unten: das erste Tempo, bei dem noch Kraft uebrig ist, ist die Spitze dieses Gangs. Gleiche Stufen und gleiches Ergebnis wie von unten, aber rund zehnmal schneller (die Werkstatt rechnet das fuer jedes Teil)
	var schub := float(p.rakete_n) + float(p.duese_n) if nitro > 0.0 else 0.0; var mal := _nitro(p, nitro); var n_max := float(p.n_max); var rad := float(p.rad_h); var unten := -1
	for g in p.gaenge:
		var i := float(g) * float(p.end); var k := mini(_stufen.bsearch(n_max * rad / maxf(i * 9.5492966, 0.001), false), _stufen.size() - 1)
		while k >= 0 and _stufen[k] / rad * i * 9.5492966 > n_max: k -= 1
		while k > unten:
			var v := _stufen[k]
			if force(p, Motor.full(p, v / rad * i * 9.5492966) * mal, i) + schub > resist(p, v, m): unten = k; best = v; break
			k -= 1
	return best

## Kraft am Hinterrad im besten Punkt des Gangs (N)
static func pull(p: Dictionary, gear: int) -> float:
	var i := float(p.gaenge[gear]) * float(p.end); var t := 0.0; var n := 1500.0
	while n < float(p.n_max): t = maxf(t, Motor.full(p, n)); n += 100.0
	return force(p, t, i)

## Werte fuer die Werkstatt-Balken. *_n = 0..1 (fertig fuer Anzeige), Rest in echten Einheiten.
static func stats(cfg: Dictionary) -> Dictionary:
	var p := Motor.params(cfg); var ps := 0.0; var nm := 0.0; var n_ps := 0.0; var n_nm := 0.0; var strom: bool = p.antrieb == "elektro"
	for c in curve(cfg):
		if c.y > ps: ps = c.y; n_ps = c.x
		if c.z > nm: nm = c.z; n_nm = c.x
	var m := float(p.masse) + FAHRER; var v := vmax(p); var vn := vmax(p, 1.0) if float(p.nitro_x) > 1.0 or float(p.rakete_n) + float(p.duese_n) > 0.0 else v
	# 0-50 km/h: Zug je Gang aufsummieren, Reifen begrenzt. Gleiche Regeln wie beim Fahren (engine.gd control): Kupplung schleift bis ins kraeftige Drehzahlband, danach dreht der Motor seine Schwungmasse mit hoch, geschaltet wird, wenn der naechste Gang staerker zieht
	var band := Motor.kraeftig_ab(p, n_nm, nm, Motor.BAND_VOLL) if not strom else 0.0
	var t := T_GAS + float(p.schwung) * Motor.FREI_X * maxf(n_nm * 0.97 - float(p.leerlauf), 0.0) * 0.10471976 / (Motor.FREI_NM * maxf(nm, 0.1)) if not strom else 0.0; var u := 0.0; var g := 0; var mu := float(p.grip) * (float(p.haft_v) * 0.4 + float(p.haft_h) * 0.6)
	var sp := _schwerpunkt(p, m); var grenz := HAFTET * mu * m * G * minf((1.0 - sp.y / float(p.radstand)) / maxf(1.0 - mu * sp.x / float(p.radstand), 0.3), 1.0)      # beim Beschleunigen wandert das Gewicht aufs Hinterrad: so viel traegt der Reifen
	if Motor.hebt(p, nm, float(p.gaenge[0]) * float(p.end), m, sp.x, float(p.radstand) * 0.5 - sp.y) < (Motor.GAS_REICHT if strom else Motor.GAS_ALLEIN): grenz = minf(grenz, 0.94 * m * G * sp.y / sp.x)      # reicht die Kraft nicht fuers Vorderrad, gibt der Fahrer nur so viel weiter, dass es unten bleibt
	var bis := minf(13.89, v * 0.96)                                       # wer keine 50 schafft (45er Drossel): bis kurz vor Schluss messen und hochrechnen
	if p.antrieb == "vario":                                               # Roller: der Motor springt auf die Drehzahl, bei der die Kupplung greift, danach hält der Riemen sie fest
		var los := Vario.n_los(p); t = T_GAS + float(p.schwung) * Motor.FREI_X * (los - float(p.leerlauf)) * 0.10471976 / (Motor.FREI_NM * maxf(nm, 0.1))
		while u < bis and t < 60.0:
			var f := minf(Vario.lage(p, u, los).z, grenz) + maxf(150.0 * (1.0 - u / 2.4), 0.0) - resist(p, u, m)
			if f <= 1.0: t = 60.0; break
			u += f / m * 0.02; t += 0.02
	var g_alt := -1; var fest0 := 1.0; var hoch := INF
	while u < bis and t < 60.0:
		if g != g_alt: g_alt = g; fest0 = 1.0 if strom else Motor.hochdrehen(p, float(p.gaenge[g]) * float(p.end), m); hoch = Motor.schaltpunkt(p, n_ps, float(p.gaenge[g + 1]) / float(p.gaenge[g])) if g < p.gaenge.size() - 1 else INF      # haengt nur am Gang: einmal rechnen statt in jedem Schritt
		var i := float(p.gaenge[g]) * float(p.end); var n := u / float(p.rad_h) * i * 9.5492966; var fest := fest0
		if g < p.gaenge.size() - 1 and n > hoch:
			g += 1; t += float(p.schaltzeit) + T_SCHALT; i = float(p.gaenge[g]) * float(p.end); var n2 := maxf(u / float(p.rad_h) * i * 9.5492966, n_nm * 0.97 if u / float(p.rad_h) * i * 9.5492966 < band else 0.0)
			u = maxf(u - (resist(p, u, m) / m) * float(p.schaltzeit), 0.0) + 0.8 * float(p.schwung) * maxf(n - n2, 0.0) * 0.10471976 * i * float(p.eta) / float(p.rad_h) / m; continue      # beim Einkuppeln gibt die Schwungmasse zurueck, was sie im kleineren Gang geschluckt hat
		if n < band: n = maxf(n, n_nm * 0.97); fest = 1.0
		var nm0 := Motor._mit_lader(p, Motor.net(p, n), Motor.laderate(p, n) * (1.0 - exp(-t / float(p.turbo_lag))))
		var f := minf(force(p, nm0, i) / fest, grenz) + (maxf(150.0 * (1.0 - u / 2.4), 0.0) if not strom else 0.0) - resist(p, u, m)      # in den ersten Metern schieben die Fuesse mit
		if n > float(p.n_max) or f <= 1.0: t = 60.0; break
		u += f / m * 0.02; t += 0.02
	if bis < 13.89 and t < 60.0: t *= 13.89 / maxf(bis, 1.0)
	# Wheelie: Kraftueberschuss im letzten Gang gegen das, was zum Hochkommen noetig ist
	var need := m * G * 0.40 / 0.74; var w := 0.0
	for k in p.gaenge.size() if int(p.get("raeder", 2)) != 4 else 0: w += clampf(pull(p, k) / need, 0.0, 1.0) / p.gaenge.size()
	var zieht := (float(p.bremse_v) / float(p.rad_v) + float(p.bremse_h) / float(p.rad_h) * 0.55) / (m * G); var brake := clampf(zieht, 0.0, mu * 0.92)
	var weg50 := maxf(5.0 + 0.7 * 96.5 / (G * maxf(zieht, 0.1)), 96.5 / (G * mu * 0.95))      # Bremsweg aus 50, an der gefahrenen Bremsung abgeglichen (dev/pruef_lenken.gd --only=bremsen, auf 0,8 m genau)
	return {
		ps = snappedf(ps, 0.1), nm = snappedf(nm, 0.1), n_ps = n_ps, n_nm = n_nm, n_max = float(p.n_max), vmax = roundf(v * 3.6), vmax_extra = roundf(vn * 3.6), gewicht = snappedf(float(p.masse), 0.1),
		t50 = snappedf(t, 0.1), ccm = float(p.ccm), gaenge = p.gaenge.size() if not strom and p.antrieb != "vario" else 0, elektro = strom, stufenlos = p.antrieb == "vario", reichweite = roundf(float(p.akku_wh) / 60.0), grip = snappedf(mu, 0.01), bremsweg50 = snappedf(weg50, 0.1), wheelie = snappedf(w, 0.01),
		passung = snappedf(float(p.passung), 0.01), hitze = snappedf(Motor.heat(p), 0.01), stil = roundf(float(p.stil)), polizei = snappedf(maxf(0.0, float(p.polizei)), 0.01), laden = int(p.laden), komfort = snappedf(float(p.bequem), 0.01), licht = snappedf(float(p.licht), 0.1), schutz = float(p.schutz),
		grip_off = snappedf(float(p.grip_off) * (float(p.haft_off_v) * 0.4 + float(p.haft_off_h) * 0.6), 0.01), grip_nass = snappedf(mu * float(p.grip_nass), 0.01), wendig = snappedf(float(p.wendig), 0.01),
		ps_n = clampf(ps / 56.0, 0.0, 1.0), nm_n = clampf(nm / 36.0, 0.0, 1.0), vmax_n = clampf(v * 3.6 / 200.0, 0.0, 1.0), beschl_n = clampf(1.0 - (t - 2.0) / 11.0, 0.03, 1.0), grip_n = clampf((mu - 0.7) / 0.7, 0.0, 1.0),
		gelaende_n = clampf((float(p.grip_off) - 0.6) / 1.0 * 0.6 + (float(p.fw_v) - 0.10) / 0.16 * 0.4, 0.0, 1.0), bremse_n = clampf(brake / 1.25, 0.0, 1.0), wheelie_n = w,
		fahrwerk_n = clampf((float(p.fw_v) - 0.09) / 0.17 * 0.5 + (float(p.zug_h) - 800.0) / 1600.0 * 0.5, 0.0, 1.0),
	}

## Wie viel fehlt zum Wheelie? Zugkraft im 1. Gang gegen das, was das Vorderrad ganz ohne Hilfe hebt (1 = Gas reicht). Gleiche Rechnung und gleiche Grenzen wie die Fahrphysik (engine.gd hebt, zurueck).
static func hebt(cfg: Dictionary) -> float: return _hebt(Motor.params(cfg))[0]
## Dasselbe fuer Missionen, Wetten und Auftraege: Der Roller hat keine Kupplung zum Schnalzen, mit "fast genug" macht er nur einen Hopser
static func wh_kraft(cfg: Dictionary) -> float:
	var p := Motor.params(cfg); var y := _hebt(p); return y[0] if p.antrieb != "vario" else (maxf(y[0], 0.8) if y[1] >= HAELT_V else minf(y[0], HAELT - 0.01))
static func _hebt(p: Dictionary) -> Array:                            ## [aufrecht, zurueckgelehnt]
	if int(p.get("raeder", 2)) == 4: return [0.0, 0.0]             # Auto: vorn hebt nichts
	var nm := 0.0; var n := 0.0; var m := float(p.masse) + FAHRER
	while n <= float(p.n_max): nm = maxf(nm, Motor.full(p, n)); n += 100.0
	if p.antrieb == "vario": nm = Vario.nm_los(p)                  # die Gewichte halten die Drehzahl: nur was dort anliegt, zieht
	var s := _schwerpunkt(p, m); var z := float(p.radstand) * 0.5 - s.y
	var x := Motor.hebt(p, nm, float(p.gaenge[0]) * float(p.end), m, s.x, z); return [x, x * Motor.zurueck(p, m, z)]
static func _schwerpunkt(p: Dictionary, m: float) -> Vector2: return Vector2(float(p.masse) * float(p.sp_hoehe) + FAHRER * float(p.fahrer_hoehe), float(p.masse) * float(p.sp_hinten) + FAHRER * float(p.fahrer_hinten)) / m      ## Hoehe, Abstand vor der Hinterachse
const HOPSER := 0.30                       ## darunter ruehrt sich vorn nichts
const HOPSER_V := 0.50                     ## Roller: ohne Kupplungshebel fehlt der harte Schlag, darum braucht er mehr eigene Kraft
const HAELT_V := 1.10                      ## Roller, zurueckgelehnt gerechnet: ab hier kommt er aus jedem Tempo hoch und bleibt oben (gemessen: 1,07 nur ein Hopser, 1,12 geht immer)
const HAELT := 0.55                        ## ab hier bleibt es nach dem Kupplungs-Schnalzen oben
static func _allein(p: Dictionary) -> float: return Motor.GAS_REICHT if p.antrieb == "elektro" else Motor.GAS_ALLEIN      ## ab hier kommt es nur mit Gas hoch
static func wheelie_stufe(cfg: Dictionary) -> int: var p := Motor.params(cfg); var x := _hebt(p); return 2 if x[0] >= _allein(p) else (1 if x[1] >= Motor.GAS_REICHT else 0)
static func wheelie_art(cfg: Dictionary) -> String:
	var p := Motor.params(cfg)
	if p.antrieb == "elektro": return "Wheelie: Shift antippen, dann Gas"
	if float(p.schnalz) <= 0.0: return "Wheelie: gedrosselt geht keiner"
	if p.antrieb == "vario":
		var y: Array = _hebt(p); return "Wheelie: geht keiner" if y[0] < HOPSER_V else ("Wheelie: nur ein Hopser" if y[1] < Motor.GAS_REICHT else ("Wheelie: Shift antippen, dann Gas" if y[0] < Motor.GAS_ALLEIN else "Wheelie: Gas reicht"))
	var x: float = _hebt(p)[0]; return "Wheelie: geht keiner" if x < HOPSER else ("Wheelie: nur ein Hopser mit Kupplung" if x < HAELT else ("Wheelie: hält, mit Kupplung" if x < Motor.GAS_ALLEIN else "Wheelie: Gas reicht"))

## Ein kurzer Satz fuer die Werkstatt, warum es vorn (nicht) hochkommt. Rechnet mit denselben Zahlen wie die Fahrphysik: Zug gegen Gewicht und Schwerpunkt
static func wheelie_grund(cfg: Dictionary) -> String:
	var p := Motor.params(cfg); if float(p.schnalz) <= 0.0: return "Erst muss die Drossel raus."
	var x: float = _hebt(p)[0]; if x >= Motor.GAS_ALLEIN: return "Genug Kraft für das Gewicht."
	if p.antrieb == "vario": return "Zu schwer für die Kraft." if _hebt(p)[1] < Motor.GAS_REICHT else "Nur mit Gas ist er knapp zu schwer."
	var ziel: float = HAELT if x < HAELT else Motor.GAS_ALLEIN; var kurz := x; var c := cfg.duplicate(true); Motor.part("")
	for id: String in Motor._index:                                    # wie weit kaeme man mit der kuerzesten Uebersetzung, die es dafuer gibt?
		var t: Dictionary = Motor._index[id]; if not t.slot in ["ritzel", "kettenrad"] or not c.get("bike", "s51") in t.get("fits", []) or not c.get("parts", {}).has(t.slot): continue
		var alt: String = c.parts[t.slot]; c.parts[t.slot] = id; kurz = maxf(kurz, hebt(c)); c.parts[t.slot] = alt
	if kurz >= ziel: return "Mit kürzerer Übersetzung ginge es." if x < HAELT else "Mit kürzerer Übersetzung reicht auch Gas."
	return "Zu schwer für die Kraft." if x < HAELT else "Nur mit Gas ist es zu schwer für die Kraft."

static func hinweise(cfg: Dictionary) -> Array: return Motor.hinweise(Motor.params(cfg))

## Was aendert sich, wenn "teil" eingebaut wird?
static func vergleich(cfg: Dictionary, teil: String) -> Dictionary:
	var a := stats(cfg); var c := cfg.duplicate(true); var t := Motor.part(teil)
	if t.is_empty(): return {vorher = a, nachher = a, plus = {}}
	if not c.has("parts"): c.parts = {}
	c.parts[t.slot] = teil; var b := stats(c); var d := {}
	for k: String in a: if (a[k] is float or a[k] is int) and not k.ends_with("_n"): d[k] = snappedf(float(b[k]) - float(a[k]), 0.01)
	return {vorher = a, nachher = b, plus = d}
