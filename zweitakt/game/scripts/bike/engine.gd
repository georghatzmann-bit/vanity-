extends RefCounted
## Einzylinder-Zweitakter mit Kupplung, Getriebe und Kette. Rechnet alles aus dem Teilekatalog (data/parts.json).
##
## WICHTIGSTE STELLSCHRAUBEN
##   ccm, bmep        Hubraum und Arbeitsdruck -> Drehmoment (Nm = 0,0159 * bar * ccm)
##   n_port           Drehzahl, fuer die die Steuerzeiten des Zylinders gemacht sind (hoch = spitz, unten schwach)
##   res_n/_gain/_w   Resonanzband des Auspuffs: wo, wie stark, wie breit. Davor gibt es ein "Loch" (res_loch).
##   kr_d, kr_l       Kruemmer: Durchmesser und Laenge in mm. aus_d/aus_kl = dafuer ist der Auspuff gebaut.
##                    Laenge: kuerzer = Band rutscht nach oben (Welle ist frueher zurueck), laenger = nach unten.
##                    Dicke: zu duenn staut oben (ccm x Drehzahl / Querschnitt), zu dick macht unten lahm, und ein Sprung zum Auspuff
##                    schwaecht die Welle. Resonanz und Steuerzeiten (n_port) muessen zusammenpassen, sonst wird das Loch tiefer.
##   verd             Verdichtung (9,5 Serie): mehr Kraft unten und in der Mitte, weniger Ueberdrehen, mehr Hitze
##   hitze, kuehl     Waermehaushalt, siehe heat(). Ab 1.0 klemmt der Kolben (bike.gd). Mit Einstellung 0/0 passiert das nie.
##   turbo_x/_n/_lag  Turbolader: Mehrkraft bei vollem Druck, Drehzahl fuer vollen Druck, Verzoegerung in s
##   carb             Vergaserdurchmesser in mm: zu klein = oben zu, zu gross = unten lahm
##   n_zuend, n_welle Drehzahlgrenze durch Zuendung bzw. Kurbelwelle (die kleinere zaehlt)
##   nm_welle         so viel Nm haelt die Kurbelwelle; darueber geht Leistung verloren
##   kupplung_nm      so viel Nm (an der Kurbelwelle) uebertraegt die Kupplung, bevor sie rutscht
##   schwung          Schwungmasse kg m2: viel = zieht ruhig durch, schnalzt kraeftig; wenig = dreht sofort hoch
##   gaenge, prim, ritzel, kranz  Uebersetzung. Gesamt = prim * gang * kranz / ritzel
##   KNALL_X/_T       harte Kupplung: so viel mal kupplung_nm greift sie beim Schnalzenlassen, so lange hoechstens (s)
##   KETTE_X          so viel mal kette_nm haelt die Kette in diesem kurzen Schlag aus
##   VORWAHL          Automatik nimmt fuer den Kupplungs-Wheelie den kleinsten Gang, in dem das Rad hoechstens diesen Anteil der Hoechstdrehzahl braucht (gemessen: bis 0,66 kommt das Vorderrad ueberall gut hoch). Traegt der naechste Gang das Vorderrad nicht mehr (traegt, kommt von bike.gd), bleibt er bis VORWAHL_Z im kleineren
##   BAND_*           wie weit der Fahrer beim Anfahren die Kupplung schleifen laesst: bis das Hinterrad so schnell ist, dass der Motor eingekuppelt mindestens diesen Anteil seines groessten Drehmoments hat
##                    (BAND_VOLL bei Vollgas, BAND_WENIG bei wenig Gas). BAND_HALT = dort haelt er die Drehzahl solange. Kommt nur aus der Drehmomentkurve, nicht aus den PS: ein breiter Serienmotor kuppelt frueh ein, ein spitzer spaet
##   GAS_WEG          darunter gilt das Gas als losgelassen: dann schaltet die Automatik nicht hoch (ausser der Motor ueberdreht bergab)
##   UMKEHR_T         so lange (s) schaltet sie nach einem Wechsel nicht wieder in die andere Richtung. So pendelt sie nicht, wenn man die Gastaste tippt
##   FREI_X           ausgekuppelt dreht der Motor so viel mal traeger hoch (Gas, Vergaser und Schwung brauchen Zeit). Schwache Motoren sammeln darum erst nach etwa 0,4 s genug
##                    Energie fuer den Hochgang, starke schon nach einem Tipper. FREI_NM = Mindestmoment dabei. knall_e = Energie (J) beim Loslassen, daraus rechnet bike.gd _knall() den Winkel
##
## KUPPLUNGS-KNALL: Kupplung ziehen + Gas = Kurbelwelle dreht frei hoch. Loslassen: Schwungmasse (schwung) und Motor schlagen ueber die
## rutschende Kupplung auf Kette und Hinterrad, bis beide Seiten gleich schnell drehen. NUR LESEN: knall 0..1 = Staerke, klingt in 0,4 s ab.
##
## Teile-Werte ("mods") im Katalog: "ccm": 70 setzt, "bmep_x": 1.1 multipliziert, "masse_p": -2 addiert.
## Feineinstellung (cfg.setup, Regler = "tuning" im Katalog): duese, zuendung, druck_v, druck_h, feder_v, feder_h.
##
## Fuer andere Module: params(cfg) · missing(cfg, id) · klang(cfg) · heat(p) · full(p, n) · hinweise(p) (Abstimmungs-Tipps in Klartext)

const DEF := {
	# Motor
	antrieb = "benzin", nm = 0.0, kw = 0.0, kw_dauer = 0.0, akku_wh = 0.0, v_grenze = 0.0,      # elektro (elektro.gd): Moment am Motor, Spitzen- und Dauerleistung, Akku, Tempogrenze in km/h (0 = keine)
	kw_akku = 999.0, kw_ctrl = 999.0, kw_motor = 999.0, kwd_motor = 999.0, volt = 72.0, lade_x = 1.0,      # elektro: das schwaechste Glied (Akku, Controller, Motor) bestimmt die Leistung
	ccm = 50.0, bmep = 6.95, n_port = 5250.0, port_lo = 1.05, port_hi = 0.50, res_n = 5200.0, res_gain = 0.06, res_w = 1600.0, res_loch = 0.0,
	carb = 16.0, n_zuend = 6900.0, n_welle = 8200.0, nm_welle = 11.0, zuend = 1.0, luft = 1.0, reib = 1.0, leerlauf = 1350.0, schwung = 0.0034,
	bar_max = 99.0, bar_knie = 0.90,             # was der Zylinder hergibt: hoechster Mitteldruck in bar (Kanaele und Spuelung setzen die Grenze). Vergaser, Auspuff, Kopf und Zuendung holen es nur heraus, sie schaukeln sich nicht hoch
	verd = 9.5, hitze = 0.0, kuehl = 1.0, kr_d = 28.0, kr_l = 380.0, kr_heiss = 1.0, kr_konus = 0.0, aus_d = 28.0, aus_kl = 380.0, flammen = 0.0, turbo_x = 0.0, turbo_n = 6500.0, turbo_lag = 0.8,
	achs = 12.0, i_max = 2.55, i_min = 0.78, vario_n = 7000.0, gew = 6.0, feder = 1.0, n_ein = 3700.0, kup_fest = 1.35, eta_achs = 0.95, eta_riemen = 0.875,      # Roller mit Riemen und Fliehkraftkupplung (vario.gd)
	# Antrieb
	kupplung_nm = 13.5, gaenge = [4.4, 2.5, 1.895, 1.545], prim = 3.25, ritzel = 15.0, kranz = 34.0, schaltzeit = 0.24, eta = 0.90, kette_nm = 380.0,
	# Fahrwerk
	masse = 79.5, radstand = 1.21, rad_v = 0.27, rad_h = 0.27, sp_hoehe = 0.46, sp_hinten = 0.605, fahrer_hoehe = 1.0, fahrer_hinten = 0.38, lenkkopf = 27.0,
	fw_v = 0.130, fw_h = 0.085, k_v = 7600.0, k_h = 15500.0, vor_v = 250.0, vor_h = 330.0, zug_v = 640.0, druck_v = 330.0, zug_h = 1050.0, druck_h = 520.0, prog = 0.5,
	i_nick = 30.0, i_gier = 17.0, i_roll = 15.0,
	bremse_v = 150.0, bremse_h = 170.0, grip = 1.12, grip_off = 0.88, grip_nass = 0.92, rollwid = 1.0, cda = 0.60, rad_traeg = 0.26, wendig = 1.0, bequem = 1.0,
	# Extras
	nitro_x = 1.0, nitro_s = 0.0, rakete_n = 0.0, rakete_s = 0.0, duese_n = 0.0, duese_s = 0.0, duese_an = 1.5, sprung_v = 0.0, licht = 1.0, spiegel = 1.0,
	ab_v = 0.0, ab_h = 0.0,                      # Abtriebsflaeche vorn/hinten in m2 (Bugspoiler, Heckfluegel)
	schnalz = 1.0,                               # so viel vom Schwung kommt beim Kupplung-Schnalzen hinten an (die Werksdrossel der Beta laesst den Motor im Leerlauf nicht hochdrehen: 0)
	schraeg = 0.0, schutz = 0.0,                 # mehr Schraeglage (rad) durch Rasten, mehr Schlagfestigkeit (m/s) durch Sturzbuegel
	laden = 1.0, stil = 0.0, polizei = 0.0,      # Lieferungen auf einmal, Stil-Punkte, Auffaelligkeit 0..1+ (fuer Jobs/Polizei)
}
const KNALL_X := 1.75
const KNALL_T := 0.42
const KETTE_X := 1.7
const VORWAHL := 0.66
const VORWAHL_Z := 0.92
const FREI_X := 1.55
const FREI_NM := 0.95
const BAND_VOLL := 0.85
const BAND_WENIG := 0.50
const BAND_HALT := 0.97
const GAS_WEG := 0.15
const SANFT_T := 0.15
const UMKEHR_T := 2.0
const SCHON_T := 0.8                              ## Einfahren: so lange darf er ueber "schonen" drehen, dann nimmt die Automatik den naechsten Gang (Beschleunigen bleibt so fluessig)
const SCHON_ZUG := 0.15                           ## ... und nur, wenn er im naechsten Gang mit Vollgas noch so viel zulegen wuerde (m/s2). Am steilen Berg bleibt der kleine Gang drin
const SCHON_RUHE := 6.0                           ## ... aber nicht gleich wieder, wenn sie gerade erst zurueckgeschaltet hat (Berg)
const SETZT := ["nitro_x", "turbo_x", "lade_x"]            ## enden auf _x, sind aber feste Werte
## Regler ohne Eintrag im Katalog fallen auf diese Mitte zurueck
const SETUP := {duese = [-3.0, 3.0, 0.0], zuendung = [-4.0, 4.0, 0.0], druck_v = [1.0, 2.6, 1.6], druck_h = [1.2, 3.0, 2.0], feder_v = [-5.0, 5.0, 0.0], feder_h = [-5.0, 5.0, 0.0]}
const ROHR := 7.686e6                            ## mm * 1/min: Abstimmlaenge = 1700 ft/s x 178 Grad Auslass / Drehzahl

## --- Teile zusammenrechnen ------------------------------------------------------------------------------------------
const Satz := preload("res://scripts/bike/motorsatz.gd")
static var _ohne_spiel := {}
static func _catalog() -> Dictionary:
	var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	if g and not (g.catalog as Dictionary).is_empty(): return g.catalog
	if not FileAccess.file_exists("res://data/parts.json"): return {}
	if _ohne_spiel.is_empty(): _ohne_spiel = JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json")); Satz.erweitere(_ohne_spiel)
	return _ohne_spiel

static var _index := {}
static func part(id: String) -> Dictionary:
	if _index.is_empty(): for p in _catalog().get("parts", []): _index[p.id] = p
	return _index.get(id, {})

static func params(cfg: Dictionary) -> Dictionary:
	var p := DEF.duplicate(true)
	var bikes: Dictionary = _catalog().get("bikes", {})
	var id: String = cfg.get("bike", "s51")
	if not bikes.has(id): id = "s51"
	var b: Dictionary = bikes.get(id, {})
	for k in b.get("base", {}): p[k] = b.base[k]
	var st: Dictionary = b.get("stock", {})
	var mounted := {}
	for s in st: mounted[s] = st[s]
	for s in cfg.get("parts", {}): mounted[s] = cfg.parts[s]
	# erst setzen, dann addieren, dann multiplizieren - so ist die Reihenfolge der Teile egal
	for phase in 3:
		for s in mounted:
			var t := part(str(mounted[s])); if t.has("nur_an") and not str(mounted.get("zylinder", "")) in t.nur_an: continue      # eine Membran ohne Membran-Kasten am Zylinder tut nichts
			var m: Dictionary = t.get("mods", {})
			for k: String in m:
				var add := k.ends_with("_p"); var mul := k.ends_with("_x") and not SETZT.has(k)
				if phase == 0 and not add and not mul: p[k] = m[k]
				elif phase == 1 and add: p[k.left(-2)] = float(p.get(k.left(-2), 0.0)) + float(m[k])
				elif phase == 2 and mul: p[k.left(-2)] = float(p.get(k.left(-2), 1.0)) * float(m[k])
	if p.antrieb == "elektro": _strecke(p, float((b.get("base", {}) as Dictionary).get("kw", 25.0)))
	elif p.antrieb == "vario": p.gaenge = [float(p.i_max), minf(float(p.i_min), float(p.i_max))]; p.prim = p.achs; p.ritzel = 1.0; p.kranz = 1.0; p.eta = float(p.eta_achs) * float(p.eta_riemen)      # kürzeste und längste Übersetzung, dazwischen stufenlos
	_setup(p, cfg.get("setup", {}))
	_abstimmen(p)
	return p

## Elektro: Akku, Controller und Motor haengen hintereinander. Das schwaechste Glied bestimmt die Leistung, wie in echt. Die Drossel gilt nur fuer ECO und SPORT (dro_kw, dro_v), RACE ist ab Werk frei
const E_MOTOR := 1.2                     ## so viel mehr haelt der Motor ab Werk aus, als Akku und Controller liefern
static func _strecke(p: Dictionary, werk: float) -> void:
	if int(p.get("raeder", 2)) == 4: p.kw = minf(minf(float(p.kw), float(p.kw_ctrl)), minf(float(p.kw_motor), float(p.kw_akku))); p.dro_v = float(p.v_grenze); p.dro_kw = float(p.kw); p.kw_dauer = minf(float(p.kw_dauer), float(p.kw)); return      # vier Raeder (Rocks): der Chip ist ein Glied mehr, seine Tempogrenze gilt immer
	p.dro_v = float(p.v_grenze); p.dro_kw = float(p.kw); p.v_grenze = 0.0
	var a := float(p.kw_akku) if float(p.kw_akku) < 900.0 else werk; var c := float(p.kw_ctrl) if float(p.kw_ctrl) < 900.0 else werk; var m := float(p.kw_motor) if float(p.kw_motor) < 900.0 else werk * E_MOTOR
	p.kw = minf(minf(a, c), m)
	p.dro_kw = minf(p.dro_kw, p.kw); p.kw_dauer = minf(minf(float(p.kw_dauer), float(p.kwd_motor)), float(p.kw))
	p.n_zuend = float(p.n_zuend) * float(p.volt) / 72.0; p.n_welle = maxf(float(p.n_welle), float(p.n_zuend))

## Feineinstellung aus cfg.setup: kostet nichts, wirkt sofort. Unbekanntes und Unsinn wird ignoriert.
static func _setup(p: Dictionary, s: Variant) -> void:
	for k: String in SETUP:
		var g: Array = SETUP[k]; var v: Variant = s.get(k, g[2]) if s is Dictionary else g[2]
		var x := float(v) if (v is float or v is int) else float(g[2])
		p["s_" + k] = clampf(x, g[0], g[1]) if is_finite(x) else float(g[2])
	for a: String in ["v", "h"]:
		var p0: float = SETUP["druck_" + a][2]; var d: float = float(p["s_druck_" + a]) / p0 - 1.0; var w := maxf(-d, 0.0)
		p["haft_" + a] = 1.0 + 0.16 * w - 0.40 * w * w - 0.07 * maxf(d, 0.0)          # etwas weniger Luft klebt besser, viel weniger walkt
		p["haft_off_" + a] = 1.0 - 0.30 * d
		p["roll_" + a] = pow(1.0 + d, -0.55); p["reifen_k_" + a] = pow(1.0 + d, 0.75)
	p.wendig = float(p.wendig) * (1.0 + 0.06 * (float(p.s_druck_v) / 1.6 - 1.0))
	p.vor_v = maxf(40.0, float(p.vor_v) + 22.0 * float(p.s_feder_v)); p.vor_h = maxf(60.0, float(p.vor_h) + 45.0 * float(p.s_feder_h))

## Kruemmer, Auspuff und Zylinder zusammenbringen (einmal je Umbau)
static func _abstimmen(p: Dictionary) -> void:
	p.n_max = minf(p.n_zuend, p.n_welle)
	p.end = float(p.prim) * float(p.kranz) / float(p.ritzel)
	var lang := maxf(ROHR / float(p.res_n) - float(p.aus_kl) + float(p.kr_l), 260.0)
	p.res_da = ROHR / lang * float(p.kr_heiss)                                      # Resonanz mit DIESEM Kruemmer
	var m := (float(p.kr_d) - float(p.aus_d)) / float(p.aus_d) / (0.15 + 0.11 * float(p.kr_konus))
	p.fit_rohr = exp(-m * m)                                                         # Durchmesser-Sprung am Flansch
	var z := log(float(p.res_da) / (float(p.n_port) * 1.07)) / 0.17
	p.fit_zeit = exp(-z * z)                                                         # Welle kommt zurueck, solange der Auslass offen ist
	p.res_kraft = float(p.res_gain) * (0.35 + 0.65 * float(p.fit_rohr)) * (0.60 + 0.55 * float(p.fit_zeit))
	p.res_tief = clampf(float(p.res_loch) * (1.0 + 0.6 * (1.0 - float(p.fit_rohr)) + 0.7 * (1.0 - float(p.fit_zeit))), 0.0, 0.6)
	p.wirkung = (1.0 - pow(float(p.verd), -0.35)) / 0.54524                          # Otto-Wirkungsgrad gegen 9,5 : 1
	p.kr_grenze = 1150.0 * (1.0 + 0.1 * float(p.kr_konus))                              # ccm x 1/min je mm2: ab hier staut es
	var q := float(p.ccm) * float(p.n_port) / (float(p.kr_d) * float(p.kr_d)) / float(p.kr_grenze)
	p.stau = q                                                                       # 0,3 Serie .. 0,7 eng .. 1 verstopft
	p.passung = clampf(sqrt(float(p.fit_rohr) * float(p.fit_zeit)) * (1.0 / sqrt(1.0 + pow(q, 4.0))) * 1.06, 0.0, 1.0)

## Zugkraft bei Vollgas (nm an der Kurbelwelle, Gesamtuebersetzung i) gegen die Kraft, die das Vorderrad ganz ohne Hilfe hebt.
## m, y, z = Gesamtmasse (fahrfertig + Fahrer) und Schwerpunkt (Hoehe, laengs ab Mitte). 1 = hebt allein mit Gas. Reine Physik: Zug x Hoehe gegen Gewicht x Abstand, nichts extra je Moped oder PS.
## Fahrphysik (bike.gd _kz, _wheelie) und Pruefstand (dyno.gd) nehmen beide diese Rechnung.
static func hebt(p_: Dictionary, nm: float, i: float, m: float, y: float, z: float) -> float:
	return minf(minf(nm, float(p_.kupplung_nm)) * i, float(p_.kette_nm)) * float(p_.eta) / float(p_.rad_h) * maxf(y, 0.3) / (m * 9.81 * maxf(float(p_.radstand) * 0.5 - z, 0.2)) / hochdrehen(p_, i, m)

## Beim Anfahren muss der Motor seine eigene Schwungmasse mit hochdrehen: im kurzen Gang schluckt das 10 bis 30 % vom Zug
## (Roller: Der Riemen hält die Drehzahl fest, da gibt es nichts hochzudrehen)
static func hochdrehen(p_: Dictionary, i: float, m: float) -> float: return 1.0 if p_.antrieb == "vario" else 1.0 + float(p_.schwung) * i * i * float(p_.eta) / (float(p_.rad_h) * float(p_.rad_h) * m)
## Lehnt sich der Fahrer zurueck, wandert sein Schwerpunkt hoechstens KOERPER Meter nach hinten (mehr schafft kein Mensch). Um so viel leichter hebt es dann: bei einer S51 17 %, bei schweren Motorraedern 9 %
const FAHRER := 75.0
const KOERPER := 0.15
const GAS_REICHT := 1.02
const GAS_ALLEIN := 1.20                ## Benziner: erst mit so viel (Zug gegen das, was zum Heben noetig ist) kommt das Vorderrad im ersten Gang ganz ohne Kupplung hoch. Darunter braucht es einen Schnalzer
static func zurueck(p_: Dictionary, m: float, z: float) -> float: var d := maxf(float(p_.radstand) * 0.5 - z, 0.2); return d / maxf(d - FAHRER * KOERPER / m, 0.05)

## Welche Teile fehlen, damit "id" eingebaut werden darf? Ein hoeherwertiges Teil im selben Slot zaehlt auch. Leer = passt.
static func missing(cfg: Dictionary, id: String) -> Array:
	var out := []
	var ist_zyl: bool = part(id).get("slot", "") == "zylinder"; var z: Dictionary = part(id) if ist_zyl else Satz.zylinder(cfg)                # Mass von Kolben, Kopf und Welle: siehe motorsatz.gd
	for n in part(id).get("needs", []):
		var q := part(n); if q.is_empty(): continue
		var bike: String = cfg.get("bike", "s51")
		if not bike in q.get("fits", [bike]):                                       # gibt es fuer dieses Moped nicht -> guenstigstes gleichwertiges Teil nennen
			var e := {}
			for x: Dictionary in _catalog().get("parts", []):
				if x.slot == q.slot and bike in x.get("fits", []) and int(x.get("level", 0)) >= int(q.get("level", 0)) and (e.is_empty() or float(x.price) < float(e.price)): e = x
			if not e.is_empty(): q = e
		q = part(Satz.fuer(str(q.id), cfg, z)); var cur := part(str(cfg.get("parts", {}).get(q.slot, "")))
		if cur.is_empty() or int(cur.get("level", 0)) < int(q.get("level", 0)) or not Satz._passt(cur, z): out.append(q)
	var nur: Array = part(id).get("nur_an", []); if not nur.is_empty() and not str(z.get("id", "")) in nur:
		for n: String in nur: if str(cfg.get("bike", "s51")) in part(n).get("fits", []): var q := part(n).duplicate(); q.nur = nur; out.append(q); break          # nur: "mindestens so gut" reicht hier nicht, es muss einer von denen sein
	if ist_zyl: for q: Dictionary in Satz.zum_zylinder(cfg, z): if not out.any(func(x: Dictionary) -> bool: return x.slot == q.slot): out.append(q)
	return out

## --- Volllast-Drehmoment an der Kurbelwelle in Nm (ohne Reibung) ----------------------------------------------------
static func indicated(p: Dictionary, n: float) -> float:
	var x := n / float(p.n_port)
	var w: float = p.port_lo if x < 1.0 else p.port_hi
	var port := 1.0 / (1.0 + pow(absf(x - 1.0) / w, 2.4))
	var rn := float(p.res_da)
	var r := (n - rn) / float(p.res_w)
	var l := (n - rn * 0.64) / (rn * 0.15)
	var res := 1.0 + float(p.res_kraft) * exp(-r * r) - float(p.res_tief) * exp(-l * l)
	var gas := float(p.ccm) * n / (float(p.kr_d) * float(p.kr_d))         # Abgasmenge gegen Kruemmerquerschnitt
	var rohr := 1.0085 / sqrt(1.0 + pow(gas / float(p.kr_grenze), 4.0)) * (1.0 - 0.30 * exp(-gas / 75.0))
	var druck := float(p.wirkung) / (1.0 + maxf(float(p.verd) - 9.5, 0.0) * 0.115 * maxf(x - 1.0, 0.0))
	var zz := float(p.s_zuendung); var funke := 1.0 + 0.028 * zz * clampf(1.05 - x, -0.5, 0.6) - 0.0012 * zz * zz
	var du := float(p.s_duese); var mager := maxf(-du, 0.0); var fett := maxf(du, 0.0)
	var gemisch := (1.0 + 0.022 * mager - 0.003 * mager * mager - 0.02 * fett - 0.002 * fett * fett) * (1.0 + 0.02 * du * clampf(1.0 - x / 0.6, 0.0, 1.0))
	var q := float(p.ccm) * n / (float(p.carb) * float(p.carb))          # Luftbedarf gegen Vergaserquerschnitt
	var qmax := 1950.0 * float(p.luft)
	var carb := 1.0 / sqrt(1.0 + pow(q / qmax, 4.0)) * (1.0 - 0.38 * exp(-q / 190.0))
	var bar := float(p.bmep) * port * res * carb * rohr * druck * funke * gemisch * float(p.zuend)
	var knie := float(p.bar_max) * float(p.bar_knie)
	if bar > knie: var rest := float(p.bar_max) - knie; bar = knie + rest * (1.0 - exp((knie - bar) / rest))      # weich in die Grenze
	return 0.015915 * float(p.ccm) * bar

static func friction(p: Dictionary, n: float) -> float:
	if p.antrieb == "elektro": return 0.25 + 0.00006 * n
	return float(p.reib) * pow(float(p.ccm) / 50.0, 0.8) * (0.32 + 0.000085 * n)

## Netto an der Kurbelwelle, Vollgas
static func net(p: Dictionary, n: float) -> float:
	if p.antrieb == "elektro": return _net_e(p, n)
	var t := indicated(p, n) - friction(p, n)
	var lim := float(p.nm_welle)
	if t > lim: t = lim + (t - lim) * 0.25       # weiche Kurbelwelle verwindet sich, Leistung verpufft
	return t

## Elektromotor: volles Moment ab 0, dann haelt er die Leistung. An der Tempogrenze und kurz vor der Hoechstdrehzahl laesst er weich nach
static func _net_e(p: Dictionary, n: float) -> float:
	var om := maxf(n * 0.10471976, 1.0); var t := minf(float(p.nm), float(p.kw) * 1000.0 / om) * clampf((float(p.n_max) - n) / (float(p.n_max) * 0.035), 0.0, 1.0)
	if float(p.v_grenze) > 0.0: var v := om / (float(p.gaenge[0]) * float(p.end)) * float(p.rad_h) * 3.6; t *= clampf((float(p.v_grenze) * 1.035 - v) / (float(p.v_grenze) * 0.07), 0.0, 1.0)
	return t - friction(p, n) * clampf(n / 60.0, 0.0, 1.0)

## Ladedruck 0..1, den der Turbo bei dieser Drehzahl und Vollgas auf Dauer schafft
static func laderate(p: Dictionary, n: float) -> float: return smoothstep(float(p.turbo_n) * 0.55, float(p.turbo_n), n) if float(p.turbo_x) > 0.0 else 0.0
static func _mit_lader(p: Dictionary, t: float, druck: float) -> float:
	if druck <= 0.0 or t <= 0.0: return t
	t *= 1.0 + float(p.turbo_x) * druck; var lim := float(p.nm_welle)
	return t if t <= lim else lim + (t - lim) * 0.25
## Volllast mit vollem Ladedruck - das, was der Pruefstand misst
static func full(p: Dictionary, n: float) -> float: return _mit_lader(p, net(p, n), laderate(p, n))

## Beharrungs-Temperatur bei Vollgas: 0,6 normal, ab 1,0 klemmt der Kolben. Teile allein bleiben immer unter 0,95 -
## erst mageres Gemisch und viel Fruehzuendung machen es gefaehrlich, bei scharfen Motoren frueher als bei zahmen.
static func heat(p: Dictionary) -> float:
	if p.antrieb == "elektro": return 0.5
	var ps := 0.0; var n := 2000.0
	while n <= float(p.n_max): ps = maxf(ps, full(p, n) * n * 0.000142367); n += 250.0
	var x := float(p.hitze) + 0.022 * (float(p.verd) - 9.5) + 0.5 * maxf(ps / maxf(float(p.ccm), 1.0) - 0.074, 0.0)
	var h := 0.60 + (0.34 * (1.0 - exp(-x / 0.34)) if x > 0.0 else maxf(x, -0.15))
	var du := float(p.s_duese); var zz := float(p.s_zuendung)
	h += 0.13 * maxf(-du, 0.0) - 0.05 * maxf(du, 0.0) + 0.035 * maxf(zz, 0.0) + 0.010 * minf(zz, 0.0)
	return h / sqrt(maxf(float(p.kuehl), 0.5))

## Klang aller Teile zusammen: laut (dB), hell (-1 dumpf .. +1 schrill), knall 0..1, basis = Klangbank des Auspuffs, hupe, extra, lader
static func klang(cfg: Dictionary) -> Dictionary:
	var o := {laut = 0.0, hell = 0.0, knall = 0.0, basis = "stock", hupe = "stock", extra = "ohne", lader = false}
	var m: Dictionary = (_catalog().get("bikes", {}).get(cfg.get("bike", "s51"), {}).get("stock", {}) as Dictionary).duplicate(); m.merge(cfg.get("parts", {}), true)
	for s in m:
		var t := part(str(m[s])); var k: Dictionary = t.get("klang", {})
		o.laut += float(k.get("laut", 0.0)); o.hell += float(k.get("hell", 0.0)); o.knall = minf(1.0, float(o.knall) + float(k.get("knall", 0.0)))
		if k.has("basis"): o.basis = k.basis
		if s == "hupe": o.hupe = t.get("visual", "stock")
		if s == "extra": o.extra = t.get("visual", "ohne"); o.lader = float(t.get("mods", {}).get("turbo_x", 0.0)) > 0.0
	o.laut = clampf(o.laut, -6.0, 12.0); o.hell = clampf(o.hell, -1.0, 1.0); return o

## Tipps zur Abstimmung in einfachen Worten, das Wichtigste zuerst: [{text, art: ok|warn|bad}]
static func hinweise(p: Dictionary) -> Array:
	if p.antrieb == "elektro": return _hinweise_e(p)
	var o := []; var add := func(art: String, text: String) -> void: o.append({art = art, text = text})
	var h := heat(p); var q := float(p.stau) * (0.5 if p.antrieb == "viertakt" else 1.0); var v := float(p.ccm) * float(p.n_port) / (float(p.carb) * float(p.carb)) / (1950.0 * float(p.luft))
	var druck := 0.0; var dn := 2000.0; while dn <= float(p.n_max): druck = maxf(druck, indicated(p, dn) / (0.015915 * float(p.ccm))); dn += 500.0
	if druck > float(p.bar_max) * 0.93: add.call("info", "Dieser Zylinder gibt nicht mehr her. Mehr PS kommen nur mit einem größeren oder schärferen Zylinder.")
	if h >= 1.0: add.call("bad", "Zu heiß! So klemmt der Kolben bei langem Vollgas. Stell die Düse fetter oder die Zündung später.")
	elif h > 0.93 and (float(p.s_duese) < 0.0 or float(p.s_zuendung) > 0.0): add.call("warn", "Der Motor läuft an der Grenze. Noch magerer wäre gefährlich.")
	# Der Viertakter pustet nur bei jeder zweiten Umdrehung aus: gleicher Kruemmer, halb so eng. Nur fuer den Hinweis, die Leistung ist mit stau auf die echten Werte eingestellt
	if q > 0.72: add.call("bad" if q > 0.95 else "warn", "Der Krümmer ist zu dünn für diesen Zylinder. Oben staut sich das Abgas.")
	elif q < 0.2: add.call("warn", "Der Krümmer ist zu dick für diesen Zylinder. Unten fehlt der Zug.")
	if float(p.fit_rohr) < 0.55: add.call("warn", "Krümmer und Auspuff sind verschieden dick. Am Übergang geht Leistung verloren.")
	if float(p.res_gain) > 0.1 and float(p.fit_zeit) < 0.6:
		if float(p.res_da) > float(p.n_port) * 1.07: add.call("warn", "Der Auspuff will höher drehen als der Zylinder. Längerer Krümmer, zahmerer Auspuff oder schärferer Zylinder hilft.")
		else: add.call("warn", "Der Zylinder will höher drehen als der Auspuff. Kürzerer Krümmer oder ein Renn-Auspuff hilft.")
	if v > 1.05: add.call("warn", "Der Vergaser ist zu klein. Oben bekommt der Motor zu wenig Luft.")
	elif v < 0.40: add.call("warn", "Der Vergaser ist zu groß. Unten verschluckt sich der Motor.")
	var nm := 0.0; var np := 0.0; var best := 0.0; var n := 1500.0
	while n <= 15000.0:
		var t := full(p, n); if n <= float(p.n_max): nm = maxf(nm, t)
		if t * n > best: best = t * n; np = n
		n += 250.0
	if np > float(p.n_max) * 1.02: add.call("warn", "Zündung oder Kurbelwelle bremst: Der Motor könnte noch höher drehen.")
	if p.antrieb == "vario": _hinweise_v(p, nm, np, add)
	elif nm > float(p.kupplung_nm) * 0.97: add.call("bad", "Die Kupplung rutscht durch. Du brauchst eine stärkere.")
	if nm > float(p.nm_welle) * 1.02: add.call("bad", "Die Kurbelwelle ist zu schwach für so viel Kraft.")
	if p.antrieb != "vario" and nm * float(p.gaenge[0]) * float(p.end) > float(p.kette_nm) * 1.05: add.call("warn", "Die Kette springt im ersten Gang über. Nimm eine stärkere.")
	if o.is_empty(): add.call("ok", "Alles passt gut zusammen." if float(p.passung) > 0.8 or p.antrieb == "viertakt" else "Läuft ordentlich. Mit dem passenden Krümmer geht noch etwas.")
	return o

## Roller: Gewichte und Kupplung müssen zum Motor passen
static func _hinweise_v(p: Dictionary, nm: float, np: float, add: Callable) -> void:
	var n := float(p.vario_n) * sqrt(6.0 / float(p.gew) * float(p.feder))
	if nm > float(p.kupplung_nm) * 1.5: add.call("bad", "Die Kupplung rutscht durch. Du brauchst eine stärkere.")
	if np > 0.0 and np <= float(p.n_max):
		if n < np * 0.88: add.call("warn", "Die Gewichte sind zu schwer. Der Motor kommt nicht auf seine beste Drehzahl.")
		elif n > np * 1.10: add.call("warn", "Die Gewichte sind zu leicht. Der Motor dreht über seine beste Drehzahl hinaus.")
		if float(p.n_ein) < np * 0.45: add.call("warn", "Die Kupplung greift zu früh für diesen Motor. Er kommt schlecht vom Fleck.")

static func _hinweise_e(p: Dictionary) -> Array:
	var kmh := float(p.n_max) * 0.10471976 / (float(p.gaenge[0]) * float(p.end)) * float(p.rad_h) * 3.6; var o := []
	if minf(float(p.kw_akku), float(p.kw_ctrl)) < float(p.kw_motor) * 0.95 and float(p.kw_motor) < 900.0: o.append({art = "warn", text = "%s bremst: Der Motor könnte mehr." % ("Der Akku" if float(p.kw_akku) < float(p.kw_ctrl) else "Der Controller" if float(p.kw_ctrl) < float(p.kw_akku) else "Akku und Controller")})
	o.append({art = "ok", text = "In RACE läuft sie rund %d km/h. SPORT fährt höchstens %d." % [int(kmh), int(float(p.dro_v)) if float(p.dro_v) > 0.0 and float(p.dro_v) < 80.0 else 80]})
	if o.is_empty(): o.append({art = "ok", text = "Alles passt zusammen. Ein voller Akku reicht rund %d Kilometer." % int(float(p.akku_wh) / 60.0)})
	return o

## --- Laufzeit -------------------------------------------------------------------------------------------------------
var elektro := false                 ## true = elektro.gd
var vario := false                   ## true = vario.gd (Roller: kein Gang, kein Kupplungshebel)
var spann := 0.0                     ## elektro: 0..1 aufgebaute Kraft fuer den Schub (Umschalt + W)
var p := {}
var tab := PackedFloat32Array()      ## Volllast netto je 100/min
var fri := PackedFloat32Array()
var gears := PackedFloat32Array()    ## Gesamtuebersetzung Kurbelwelle -> Hinterrad, Index 1..n
var w := 0.0                         ## Kurbelwelle rad/s
var gear := 1
var throttle := 0.0
var slip := false                    ## Kupplung rutscht
var limiter := false
var running := true
var load_f := 0.0
var auto := true
var shifting := 0.0                  ## Restzeit des Schaltvorgangs
var clutch_cap := 0.0                ## aktuell uebertragbare Nm
var clutch_pos := 0.0                ## 1 = gezogen (fuer Anzeige/Hebel)
var boost := 1.0                     ## Nitro
var lader := 0.0                     ## Ladedruck 0..1 (Turbo), baut sich mit Verzoegerung auf
var bremst := 0.0                    ## zusaetzliches Reibmoment (Kolbenklemmer)
var kick := false                    ## Kickdown: Fahrer zieht am Lenker, also runterschalten
var schleif := 0.0                   ## 1 = Wheelie: der Fahrer laesst die Kupplung schleifen, der Motor bleibt im Drehzahlband
var echt := false                    ## Einstellung kupplung_echt (nur ohne Automatik): schalten nur mit gezogener Kupplung, Abwuergen moeglich
var sanft := false                   ## der Spieler zieht die Kupplung selbst: in den ersten SANFT_T s dreht der Motor noch nicht hoch (es koennte nur ein Antippen sein), danach holt er es auf
var hilfe := true                    ## Fahrhilfe: kurzes Antippen der Kupplung genuegt
var knall := 0.0                     ## Schlag beim harten Einkuppeln 0..1, klingt in 0,4 s ab
var knall_neu := 0.0                 ## > 0 nur in dem Takt, in dem es knallt
var seit_knall := 99.0               ## s
var knall_n := 0.0                   ## Drehzahl dabei, 1 = Hoechstdrehzahl
var rutscht := 0.0                   ## 0..1 Kupplung ist zu heiss (zu oft hintereinander geschnalzt, bike.gd _knall): sie haelt dann weniger, als der Motor hergibt
var knall_e := 0.0                   ## Schwung-Energie beim letzten Loslassen (J)
var traegt := 9                      ## hoechster Gang, der das Vorderrad noch traegt (setzt bike.gd)
var lim_lang := 0.0                  ## so lange dreht er schon am Anschlag (s)
var aus := false                     ## abgewuergt
var kratzt := 0.0                    ## 0..1 Getriebe kracht (Schalten ohne Kupplung), klingt ab
var n_peak := 5500.0                 ## Drehzahl der Hoechstleistung
var ps_peak := 3.7
var nm_peak := 5.0
var n_nm := 4800.0
var _dump := 0.0; var _was_on := false
var _hoch := PackedFloat32Array(); var _zug := false; var _zug_t := 0.0; var _gewaehlt := false; var _wuerg := 0.0; var _stark := 0.0
var _lim_t := 0.0
var _next := 0
## Sauber schalten (0.2.3, "Gangschaltung cleaner"). Bis 0.2.2 fiel die Drehzahl beim Hochschalten kaum, und der ganze Schwung des Motors kam beim Einkuppeln als Schlag ans Hinterrad (Ninja 1. in 2. Gang: 6 statt 2,7 m/s2).
## Jetzt gleitet die Drehzahl waehrend des Schaltens auf den neuen Gang, danach kommt das Gas weich wieder. Der Schwung ist weg, dafuer dauert es kuerzer: unterm Strich gleich schnell (dyno.gd rechnet unveraendert)
const KURZ := 0.58                   ## Anteil der Schaltzeit aus dem Katalog, in dem wirklich kein Zug da ist
const WEICH := 0.10                  ## s, so lange kommt das Gas danach zurueck
var _seit_gang := 9.0
var _shift_total := 0.24
var _wait := 0.0
var _g_auf := 0.0; var _g_ab := 0.0; var _g_lang := 1.0; var _voll_t := 0.0; var _hoch_t := 0.0      ## geglaettetes Gas fuer die Automatik (siehe _automatik)
var _dir := 0; var _dir_t := 99.0; var _rad_g := 0.0    ## letzter Wechsel der Automatik: Richtung und wie lange her
var _j := 0.0036
var _kup := 13.5
var _eta := 0.9
var _nmax := 720.0
var _idle := 141.0
var _kette := 380.0
var _turbo := 0.0
## Verschleiss (setzt bike.faktoren(); so wie hier = heil):
var gut := 1.0                       ## Anteil der Leistung, der noch da ist
var aussetzer := 0.0                 ## Anteil der Zeit ohne Zuendfunken
var springt := 0.0                   ## 0..1 Kette springt ueber bzw. Gang springt raus
var schalt_x := 1.0                  ## Schaltzeit mal so viel
var schonen := 0.0                   ## 1/min, neuer Kolben (setzt verschleiss.gd): darueber schaltet die Automatik frueher hoch, und bei Handschaltung kommt der Pfeil frueher. 0 = eingefahren
var _schon_t := 0.0
var tot := false                     ## kein Funke, kein Sprit: der Motor geht nicht an
var ab := false                      ## Kette gerissen: nichts kommt am Hinterrad an
var hebel_da := true                 ## Kupplungszug heil (sonst schaltet er auch bei echter Kupplung ohne Hebel, knurrend)
var fehlt := false                   ## gerade kein Funke
var ruck := 0.0                      ## Restzeit, in der die Kette gerade ueberspringt
var ruecke := 0                      ## Zaehler dazu (Klang, Ruckeln)
var _prng := RandomNumberGenerator.new(); var _fehl_t := 0.0; var _ruck_t := 0.0
var _band := PackedFloat32Array()    ## rad/s je 10 % Gas: darunter faellt der Motor ins Drehzahlloch, also laesst der Fahrer die Kupplung schleifen (siehe BAND_*)
var _zieh := 0.0                                 ## Gas, nach dem sich die Kupplung richtet: faellt langsam. Wer das Gas nur kurz lupft, laesst sie nicht gleich zuschnappen
var _band_oben := 250.0              ## rad/s: dasselbe mit dem Vorderrad oben. Da kuppelt er frueher ganz ein, denn der Schwung des Motors haelt es oben
var _halt := 480.0                   ## rad/s: dort haelt er den Motor dabei

func setup(cfg: Dictionary, params_ready := {}) -> void:
	p = params(cfg) if params_ready.is_empty() else params_ready
	tab.resize(200); fri.resize(200); var best := 0.0; nm_peak = 0.0
	for i in 200:
		var n := i * 100.0
		tab[i] = net(p, n); fri[i] = friction(p, n)
		if n <= float(p.n_max):
			var t := full(p, n)
			if t * n > best: best = t * n; n_peak = n
			if t > nm_peak: nm_peak = t; n_nm = n
	ps_peak = best * 0.10471976 / 735.5
	_baender()
	gears.resize(p.gaenge.size() + 1); gears[0] = 0.0
	for i in p.gaenge.size(): gears[i + 1] = float(p.gaenge[i]) * float(p.end)
	_hoch.resize(gears.size()); _hoch.fill(n_peak * 1.07)
	for i in range(1, gears.size() - 1): _hoch[i] = schaltpunkt(p, n_peak, gears[i + 1] / gears[i])
	_j = p.schwung; _kup = _kup_neu(); _eta = p.eta; _nmax = float(p.n_max) * 0.10471976; _idle = float(p.leerlauf) * 0.10471976
	_kette = p.kette_nm; _turbo = p.turbo_x; lader = 0.0; bremst = 0.0
	gut = 1.0; aussetzer = 0.0; springt = 0.0; schalt_x = 1.0; tot = false; ab = false; hebel_da = true      # heil, bis bike.faktoren() etwas anderes sagt
	gear = mini(gear, gears.size() - 1); w = _idle; ruhe()

## Ab welcher Drehzahl hat der Motor genug Kraft? Vom Gipfel der Drehmomentkurve abwaerts gesucht, damit ein Loch davor nicht mitzaehlt
func _baender() -> void:
	_band.resize(11)
	for i in 11: _band[i] = _ab_n(lerpf(BAND_WENIG, BAND_VOLL, clampf(i * 0.1 / 0.9, 0.0, 1.0))) * smoothstep(0.0, 0.2, i * 0.1)
	_halt = _ab_n(BAND_HALT); _band_oben = _ab_n(BAND_WENIG)
func _ab_n(teil: float) -> float: return kraeftig_ab(p, n_nm, nm_peak, teil) * 0.10471976
static func kraeftig_ab(p_: Dictionary, n: float, nm: float, teil: float) -> float:
	while n > float(p_.leerlauf) and full(p_, n - 100.0) >= teil * nm: n -= 100.0
	return n
## Schaltpunkt bei Vollgas: ab dort zieht der naechste Gang (q = seine Uebersetzung durch die jetzige) staerker
static func schaltpunkt(p_: Dictionary, n: float, q: float) -> float:
	while n < float(p_.n_max) * 0.97 and net(p_, n) > net(p_, n * q) * q: n += 50.0
	return minf(n, float(p_.n_max) * 0.975)
func _band_bei(gas: float) -> float: var x := clampf(gas, 0.0, 1.0) * 10.0; var i := mini(int(x), 9); return lerpf(_band[i], _band[i + 1], x - i)

## Mit Werksdrossel (schnalz 0) greift die Kupplung weich: kein Schlag, das Vorderrad bleibt unten
func _kup_neu() -> float: return p.kupplung_nm if float(p.schnalz) > 0.0 else minf(p.kupplung_nm, nm_peak * 1.25)

## Alles auf Anfang (Umbau, Versetzen, nach einem Sturz)
func ruhe() -> void:
	_g_auf = 0.0; _g_ab = 0.0; _g_lang = 1.0; _voll_t = 0.0; _hoch_t = 0.0; _schon_t = 0.0; _dir = 0; _dir_t = 99.0
	fehlt = false; ruck = 0.0; shifting = 0.0; knall = 0.0; knall_neu = 0.0; seit_knall = 99.0; aus = false; kratzt = 0.0; _dump = 0.0; _zug = false; _wuerg = 0.0; knall_e = 0.0; lim_lang = 0.0; _gewaehlt = false

## Was gerade kaputt ist (Schluessel siehe verschleiss.gd NEUTRAL). Heil = genau die Werte aus setup()
func verschleiss(f: Dictionary) -> void:
	gut = f.leistung; aussetzer = f.aussetzer; springt = f.springt; schalt_x = f.schaltzeit; tot = f.an < 0.5; ab = f.antrieb < 0.1; hebel_da = f.hebel > 0.5
	_kup = _kup_neu(); if f.kupplung < 1.0: _kup = minf(_kup, nm_peak * 1.6) * float(f.kupplung)      # verschlissen: rutscht unter Volllast, auch wenn der Motor schwach ist
	_eta = float(p.eta) * (1.0 - float(f.antrieb_verlust))
	if aussetzer <= 0.0: fehlt = false
	if springt <= 0.0: ruck = 0.0

## Zuendaussetzer (kurze Loecher, im Mittel der Anteil aussetzer) und ueberspringende Kette (nur unter Zug)
func _spinnen(dt: float) -> void:
	if aussetzer > 0.0:
		_fehl_t -= dt
		if _fehl_t <= 0.0:
			fehlt = not fehlt; var loch := _prng.randf_range(0.04, 0.13)
			_fehl_t = loch if fehlt else loch * (1.0 - aussetzer) / aussetzer * _prng.randf_range(0.5, 1.5)
	if springt > 0.0:
		ruck = maxf(0.0, ruck - dt)
		if throttle > 0.35 and load_f > 0.3 and gear > 0 and shifting <= 0.0: _ruck_t -= dt * (0.4 + load_f)
		if _ruck_t <= 0.0: ruck = _prng.randf_range(0.08, 0.16); ruecke += 1; _ruck_t = _prng.randf_range(0.35, 0.95) / springt

## Kickstarter getreten: laeuft wieder
func antreten() -> void: aus = false; w = maxf(w, _idle * 1.25); _wuerg = 0.0

func rpm() -> float: return w * 9.5492966

## 0..1: hochschalten! (Handschaltung)
func hinweis() -> float:
	if auto or aus or gear == 0 or gear >= gears.size() - 1 or shifting > 0.0 or _zug or throttle < 0.2: return 0.0
	if schonen > 0.0 and schonen < n_peak * 0.96: return smoothstep(schonen * 0.97, schonen * 1.05, rpm())
	return smoothstep(n_peak * 0.96, minf(n_peak * 1.09, float(p.n_max) * 0.985), rpm())
func nm_hebt() -> float: return nm_peak      ## Moment, das beim Hochziehen anliegt
func gezogen() -> bool: return _zug      ## Kupplung ist (noch) getrennt

## Vollgas-Zug am Hinterrad (N) in diesem Gang beim jetzigen Tempo. zug_hebt = was davon das Vorderrad hebt (Elektromotor: mehr). Schaltet die Automatik im Wheelie, haelt der Fahrer das Vorderrad mit Schwung oben
func zug_hebt(wr: float) -> float: return zug_voll(wr) if shifting <= 0.0 or schleif <= 0.0 else _zug_im(maxi(_next, 1), wr) * 0.9
func zug_voll(wr: float) -> float: return _zug_im(gear, wr) if shifting <= 0.0 else 0.0
func _zug_im(i_: int, wr: float) -> float:
	if i_ < 1 or gear < 1 or aus or tot or ab or not running or _zug: return 0.0
	var g := gears[i_]; var n := maxf(wr, 0.0) * g * 9.5492966; var ende := clampf((float(p.n_max) - n) / (float(p.n_max) * 0.03), 0.0, 1.0)      # am Drehzahlbegrenzer ist Schluss
	n = maxf(n, n_nm * (1.0 if schleif > 0.0 or _dump <= 0.0 and n < _band[10] * 9.5492966 else 0.62))      # da schleift die Kupplung, der Motor bleibt im Drehzahlband. Nur beim Schnalzen reisst sie ihn kurz herunter
	if n > float(p.n_max): return 0.0
	var x := n * 0.01; var i := clampi(int(x), 0, 198); var t := _mit_lader(p, lerpf(tab[i], tab[i + 1], clampf(x - i, 0.0, 1.0)), lader) * gut * boost
	t = minf(t, _haelt()) * g; if t > _kette: t = _kette + (t - _kette) * 0.35
	return t * _eta / float(p.rad_h) * ende

## Was davon wirklich schiebt: schleift die Kupplung, dreht der Motor gleichmaessig und alles kommt an. Eingekuppelt muss er seine Schwungmasse mit hochdrehen
func _haelt() -> float: return _kup if rutscht <= 0.0 else lerpf(_kup, minf(_kup, nm_peak * gut * 0.45), rutscht)
func schub(wr: float, m: float) -> float: return zug_voll(wr) / (1.0 if wr * gears[gear] < _band[10] else hochdrehen(p, gears[gear], m))

func ratio() -> float: return gears[gear] if shifting <= 0.0 else 0.0

func shift(d: int) -> void:
	if echt and hebel_da and not auto and not _zug and gear > 0 and shifting <= 0.0: kratzt = 1.0; return          # ohne Kupplung geht der Gang nicht rein
	var t := clampi((_next if shifting > 0.0 else gear) + d, 0, gears.size() - 1)
	if t == gear and shifting <= 0.0: return
	_next = t; shifting = float(p.schaltzeit) * schalt_x * KURZ; _shift_total = shifting

## Steuerung einmal je Physik-Takt: Schaltung, Kupplung, Gas.
## wr = Hinterraddrehzahl rad/s, hand = Kupplungshebel 0..1, hold = kein automatisches Hochschalten (Wheelie, Luft)
func control(dt: float, gas: float, hand: float, wr: float, hold_up: bool, hold_down: bool) -> void:
	if shifting > 0.0:
		shifting -= dt
		if shifting <= 0.0: gear = _next; shifting = 0.0; _wait = 0.28; _seit_gang = 0.0
	_wait -= dt; _seit_gang += dt
	kratzt = maxf(0.0, kratzt - dt * 4.0); knall = maxf(0.0, knall - _stark * dt / 0.4); knall_neu = 0.0; seit_knall += dt
	if aussetzer > 0.0 or springt > 0.0: _spinnen(dt)
	var hart := echt and hebel_da and not auto                                            # echte Kupplung: nichts trennt von selbst
	# Kupplungshebel. Gedrueckt = getrennt, losgelassen = packt sofort zu. Wie hart, bestimmt nur der Schwung des Motors
	var zu := hand > 0.5
	if zu:
		if not _zug: _zug = true; _zug_t = 0.0; _gewaehlt = false
		_zug_t += dt
	elif _zug:
		_zug = false; _loslassen(wr * gears[gear], gas)
	if zu and auto and not _gewaehlt and gas > 0.3 and shifting <= 0.0 and gear > 0:      # Automatik legt EINMAL den passenden Gang bereit (auch einen hoeheren, wenn der jetzige schon ausgedreht ist), danach schaltet sie nicht mehr
		_gewaehlt = true; gear = gang_dafuer(wr)
	var g := gears[gear]
	if auto: _automatik(dt, gas, absf(wr), shifting <= 0.0 and not zu and _wait <= 0.0 and gear > 0, hold_up, hold_down)
	throttle = gas * (0.0 if shifting > 0.0 and _next > gear else (1.0 if zu else clampf(_seit_gang / WEICH, 0.12, 1.0)))
	if shifting > 0.0 and _next < gear: throttle = maxf(throttle, 0.55)      # Zwischengas
	_dump = maxf(0.0, _dump - dt)
	_zieh = gas if schleif > 0.0 else maxf(gas, _zieh - dt * 3.0)
	var cap := _haelt()
	var lock_n := wr * g
	if gear == 0 or shifting > 0.0 or zu: cap = 0.0
	else:
		cap *= 1.0 - clampf(hand * 2.0, 0.0, 1.0)
		if _dump > 0.0: cap *= lerpf(1.0, KNALL_X, _stark)
		if hart and not (hilfe and (hold_up or seit_knall < 0.45)): _abwuergen(dt, lock_n, cap)      # Vorderrad oben: die Fahrhilfe laesst die Kupplung schleifen wie bei der normalen, sonst reisst der ganze Motor es ueber den Kipppunkt
		elif lock_n < maxf(_idle * (1.22 if not slip and _was_on else 1.5), (_band_bei(_zieh) if schleif <= 0.0 else _band_oben * clampf(gas * 3.0 - 2.0, 0.0, 1.0)) * (0.86 if not slip and _was_on else 1.0)):      # Rad zu langsam fuer eingekuppelt: der Motor fiele ins Drehzahlloch
			var fest := maxf(_idle * 1.5, _band_bei(_zieh))
			var bite := maxf(lerpf(_idle * 1.12, _halt, maxf(gas, schleif * float(gas > 0.05))), minf(_band_bei(_zieh) * 1.1, _halt))      # Drehzahl, die er dabei haelt. Vorderrad oben: immer da, wo der Motor am meisten zieht
			if bite > fest and schleif <= 0.0: bite = lerpf(bite, fest, smoothstep(0.8, 1.0, lock_n / fest))      # zum Schluss sanft zusammenkommen lassen, sonst gibt es einen Ruck
			var s := clampf((w - bite * 0.80) / (bite * 0.30), 0.0, 1.0)
			if _dump > 0.0: s = maxf(s, clampf((w / maxf(_idle * 1.25, n_nm * 0.0545) - 1.0) * 6.0, 0.0, 1.0))      # nach dem Knall faengt der Fahrer die Drehzahl mit der Kupplung ab
			if _dump <= 0.0 and gas > 0.02:       # gibt genau so viel weiter, wie der Motor leistet. Sonst schnappt die Kupplung zu, wuergt ihn und das Moped hoppelt
				var i := clampi(int(w * 0.095492966), 0, 199); cap = clampf(_mit_lader(p, tab[i], lader) * gut * boost * gas - fri[i] * 1.25 * (1.0 - gas) + _j * (w - bite) / 0.07, 0.0, cap)
			else: cap *= s * s if gas > 0.02 or _dump > 0.0 else 0.0
		if tot and absf(lock_n) < _idle * 2.6: cap = 0.0                      # toter Motor: beim Schieben ist ausgekuppelt
	clutch_cap = cap; _was_on = cap > _kup * 0.6
	clutch_pos = clampf(maxf(hand, 1.0 - cap / _kup), 0.0, 1.0)
	if _turbo > 0.0:                                                          # Abgas treibt den Lader an: braucht Drehzahl, Gas und Zeit
		var z := laderate(p, rpm()) * throttle if running else 0.0
		lader += (z - lader) * (1.0 - exp(-dt / (float(p.turbo_lag) * lerpf(1.35, 0.7, lader) if z > lader else 0.22)))
	limiter = _lim_t > 0.0; lim_lang = lim_lang + dt if limiter and gas > 0.5 else 0.0
	_lim_t = maxf(0.0, _lim_t - dt)

## Gang, den die Automatik fuers Schnalzenlassen nimmt
func gang_dafuer(wr: float) -> int:
	var k := 1
	while k < gears.size() - 1 and absf(wr) * gears[k] > _nmax * (VORWAHL if k < traegt else VORWAHL_Z): k += 1
	return k

## Automatik. Auf der Tastatur gibt es nur 0 oder 100 % Gas, Tempo halten heisst also tippen. Damit sie dabei nicht hin und her schaltet:
##   hoch erst, wenn das Gas ansteht und die Drehzahl zum staerksten Gas der letzten Sekunden passt (_g_auf; wer lange nur tippt, bekommt den Gang etwas frueher: _g_lang)
##   runter nach dem geglaetteten Gas (_g_ab). Zieht der Fahrer am Lenker (kick), sofort.
func _automatik(dt: float, gas: float, wr: float, darf: bool, hold_up: bool, hold_down: bool) -> void:
	var n := wr * gears[gear] * 9.5492966
	_dir_t += dt; _voll_t = _voll_t + dt if gas > 0.8 else 0.0
	_g_auf += (gas - _g_auf) * (1.0 - exp(-dt / (0.10 if gas > _g_auf else 1.6)))
	_g_ab += (gas - _g_ab) * (1.0 - exp(-dt / ((0.9 if wr > _rad_g * 0.99 else 0.3) if gas > _g_ab else 0.45)))
	_g_lang += (gas - _g_lang) * (1.0 - exp(-dt / (0.2 if _voll_t > 1.5 else 3.5)))
	if n < _idle * 14.0: _g_lang = maxf(_g_lang, gas)                          # Anfahren
	if not darf: return
	var voll := minf(_hoch[gear], float(p.n_max) * 0.975)
	var up := minf(lerpf(n_peak * 0.66, voll, clampf(minf(_g_auf, _g_lang * 1.6), 0.0, 1.0)), voll)
	if gear < gears.size() - 1: up = maxf(up, minf(voll, minf(n_nm * 0.70, lerpf(3400.0, 5000.0, clampf(_g_auf, 0.0, 1.0))) * gears[gear] / gears[gear + 1]))      # der naechste Gang muss dort auch ziehen: vom kurzen ersten in den zweiten ist der Sprung gross, sonst kriecht er in langsamen Kurven im zweiten
	_rad_g += (wr - _rad_g) * (1.0 - exp(-dt / 0.35))                          # wird er gerade langsamer (enge Kurve, Berg), schaltet sie nicht hoch
	_hoch_t = _hoch_t + dt if n > up and gas > GAS_WEG and wr > _rad_g * 0.99 else 0.0                # erst sehen, wie viel Gas er wirklich gibt (die Taste laeuft in 0,14 s hoch)
	var klebt := gas > 0.8 and n > voll * 0.97 and wr < _rad_g * 1.01          # haengt schon kurz vor dem Drehzahlende fest und wird nicht mehr schneller: dann nicht erst lange ueberlegen
	var zart := schonen > 0.0 and schonen < voll and not kick                  # neuer Kolben: laenger so hoch drehen tut ihm nicht gut. Kurz ist egal, darum mit Uhr
	_schon_t = clampf(_schon_t + (dt if n > schonen else -0.5 * dt), 0.0, SCHON_T * 1.5) if zart else 0.0
	var frueh := zart and _schon_t >= SCHON_T and n > schonen and gas > GAS_WEG and (_dir >= 0 or _dir_t > SCHON_RUHE) and _zieht_noch(n, (wr - _rad_g) / 0.35)
	if gear < gears.size() - 1 and not hold_up and (n > voll or frueh or _hoch_t > (0.08 if klebt else 0.35) and (_dir >= 0 or _dir_t > UMKEHR_T)): _dir = 1; _dir_t = 0.0; _hoch_t = 0.0; _schon_t = 0.0; shift(1)
	elif gear > 1 and not hold_down:
		var n_dn := wr * gears[gear - 1] * 9.5492966
		var dn := lerpf(n_nm * 0.52, n_nm * 0.80, _g_ab); var schnell := kick and gas > 0.7
		if zart: up = minf(up, schonen)                                        # sonst holt sie den kleinen Gang gleich zurueck
		if schnell: dn = n_nm * 0.96; up = voll
		if n < dn and n_dn < up * (0.98 if schnell else (0.90 if _voll_t > 2.0 else 0.82)) and (schnell or _dir <= 0 or _dir_t > UMKEHR_T or n < n_nm * 0.45): _dir = -1; _dir_t = 0.0; shift(-1)

## Zieht das Moped auch im naechsten Gang noch? a = wie schnell das Hinterrad gerade zulegt (rad/s2). Daraus folgt, was Wind und Berg gerade schlucken
func _zieht_noch(n: float, a: float) -> bool:
	if gear >= gears.size() - 1: return false
	var i := clampi(int(n * 0.01), 0, 199); var k := clampi(int(n * gears[gear + 1] / gears[gear] * 0.01), 0, 199); var f := _eta / (float(p.rad_h) * (float(p.masse) + 75.0))
	return a * float(p.rad_h) + (tab[k] * gut * gears[gear + 1] - lerpf(-fri[i] * 1.25, tab[i] * gut, throttle) * gears[gear]) * f > SCHON_ZUG

## Kupplung packt zu: Die Drehzahl ueber dem, was das Hinterrad braucht, steckt als Energie in der Schwungmasse (J). Sie bestimmt die Staerke, zusammen mit dem Gas
func _loslassen(rad: float, gas: float) -> void:
	_dump = KNALL_T; _stark = 0.0; knall_e = 0.0; knall_n = w / _nmax
	if aus or tot or ab or not running or gear == 0 or shifting > 0.0 or w <= rad: return
	knall_e = 0.5 * _j * FREI_X * (w * w - rad * rad) * clampf(gas * 1.6 - 0.2, 0.0, 1.0)
	_stark = clampf((knall_e - 120.0) / 600.0, 0.0, 1.0)
	if _stark > 0.12: knall = _stark * (1.0 - 0.6 * rutscht); knall_neu = _stark; seit_knall = 0.0; _wait = maxf(_wait, 0.7)

## Echte Kupplung: faellt die Drehzahl im eingekuppelten Zustand zu tief, geht der Motor aus
func _abwuergen(dt: float, lock_n: float, cap: float) -> void:
	if aus or tot or ab or not running or cap < _kup * 0.5: return
	if w < _idle * 0.62 and lock_n < _idle * 0.62: _wuerg += dt
	else: _wuerg = 0.0
	if _wuerg > 0.05: aus = true; w = 0.0; _dump = 0.0

## Ein Teilschritt. wr = Raddrehzahl, t_ext = Moment, das von aussen auf das Rad wirkt, jr = Radtraegheit.
## Rueckgabe: Moment am Hinterrad (Nm). Die Kupplung wird so gerechnet, dass sie nie ueberschwingt.
func step(h: float, wr: float, t_ext: float, jr: float) -> float:
	var x := w * 0.095492966                                                 # /100 min-1
	var i := clampi(int(x), 0, 198); var f := clampf(x - i, 0.0, 1.0)
	var zug := lerpf(tab[i], tab[i + 1], f)
	if lader > 0.0: zug = _mit_lader(p, zug, lader)
	zug *= boost; zug *= gut
	var drag := lerpf(fri[i], fri[i + 1], f) + bremst
	var thr := throttle
	if not running or aus or tot or fehlt: thr = 0.0
	if w > _nmax: _lim_t = 0.05
	if _lim_t > 0.0 and w > _nmax * 0.982: thr = 0.0                          # Zuendaussetzer
	var te := lerpf(-drag * 1.25, zug, thr)
	if running and not aus and not tot and w < _idle * 1.06: te = maxf(te, (_idle * 1.06 - w) * 0.09) # Leerlaufgemisch haelt ihn am Leben
	load_f = clampf(te / maxf(nm_peak, 0.1), 0.0, 1.5)
	var g := gears[gear] if shifting <= 0.0 else 0.0
	if g <= 0.0 or clutch_cap <= 0.0 or ab or ruck > 0.0:
		if schleif > 0.0 and thr > 0.05 and w < n_nm * 0.10471976: te = maxf(te, FREI_NM * nm_peak)      # Vorderrad oben, Kupplung schleift: er dreht erst hoch und gibt dann weiter
		if thr > 0.3 and w < _nmax * 0.9 or thr > 0.08 and w < _band_bei(thr) * 1.1: te = maxf(te, thr * FREI_NM * nm_peak)      # ohne Last kommt er auch von ganz unten zuegig, mit wenig Gas wenigstens bis dahin, wo er Kraft hat
		if te > 0.0 and sanft and _zug: te *= 0.0 if _zug_t < SANFT_T else (1.75 if _zug_t < SANFT_T * 2.3 else 1.0)      # nur angetippt: kein Aufheulen
		w = maxf(0.0, w + te / (_j * FREI_X) * h); slip = false
		if shifting > 0.0 and not _zug and _next > 0 and running and not aus and not tot and not ab: w += (clampf(wr * gears[_next], _idle, _nmax * 0.99) - w) * (1.0 - exp(-h / (_shift_total * 0.28)))      # Drehzahl auf den neuen Gang gleiten lassen
		return 0.0
	# Moment, das beide Seiten in diesem Schritt gleich schnell machen wuerde
	var t_lock := ((w - wr * g) / h + te / _j - g * t_ext / jr) / (1.0 / _j + g * g * _eta / jr)
	var cap := clutch_cap
	var kette := _kette * (KETTE_X if _dump > 0.0 else 1.0)                   # kurzer Schlag: haelt mehr aus als Dauerzug
	if cap * g > kette: cap = (kette + (cap * g - kette) * 0.35) / g          # schwache Kette springt ueber: weniger Zug kommt an
	var t := clampf(t_lock, -cap, cap)
	slip = absf(t_lock) > cap
	w = maxf(0.0, w + (te - t) / _j * h)
	return t * g * (_eta if t > 0.0 else 1.0)
