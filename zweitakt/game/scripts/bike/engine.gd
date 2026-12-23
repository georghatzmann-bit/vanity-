extends RefCounted
## Einzylinder-Zweitakter mit Kupplung, Getriebe und Kette. Rechnet alles aus dem Teilekatalog (data/parts.json).
##
## WICHTIGSTE STELLSCHRAUBEN
##   ccm, bmep        Hubraum und Arbeitsdruck -> Drehmoment (Nm = 0,0159 * bar * ccm)
##   n_port           Drehzahl, fuer die die Steuerzeiten des Zylinders gemacht sind (hoch = spitz, unten schwach)
##   res_n/_gain/_w   Resonanzband des Auspuffs: wo, wie stark, wie breit. Davor gibt es ein "Loch".
##   carb             Vergaserdurchmesser in mm: zu klein = oben zu, zu gross = unten lahm
##   n_zuend, n_welle Drehzahlgrenze durch Zuendung bzw. Kurbelwelle (die kleinere zaehlt)
##   nm_welle         so viel Nm haelt die Kurbelwelle; darueber geht Leistung verloren
##   kupplung_nm      so viel Nm (an der Kurbelwelle) uebertraegt die Kupplung, bevor sie rutscht
##   schwung          Schwungmasse kg m2: viel = zieht ruhig durch, schnalzt kraeftig; wenig = dreht sofort hoch
##   gaenge, prim, ritzel, kranz  Uebersetzung. Gesamt = prim * gang * kranz / ritzel
##
## Teile-Werte ("mods") im Katalog: "ccm": 70 setzt, "bmep_x": 1.1 multipliziert, "masse_p": -2 addiert.

const DEF := {
	# Motor
	ccm = 50.0, bmep = 6.95, n_port = 5250.0, port_lo = 1.05, port_hi = 0.50, res_n = 5200.0, res_gain = 0.06, res_w = 1600.0, res_loch = 0.0,
	carb = 16.0, n_zuend = 6900.0, n_welle = 8200.0, nm_welle = 11.0, zuend = 1.0, luft = 1.0, reib = 1.0, leerlauf = 1350.0, schwung = 0.0036,
	# Antrieb
	kupplung_nm = 13.5, gaenge = [3.667, 2.5, 1.895, 1.4545], prim = 3.25, ritzel = 15.0, kranz = 34.0, schaltzeit = 0.24, eta = 0.90, kette_nm = 260.0,
	# Fahrwerk
	masse = 78.5, radstand = 1.21, rad_v = 0.292, rad_h = 0.296, sp_hoehe = 0.47, sp_hinten = 0.60, fahrer_hoehe = 0.96, fahrer_hinten = 0.46, lenkkopf = 27.0,
	fw_v = 0.130, fw_h = 0.085, k_v = 7600.0, k_h = 15500.0, vor_v = 250.0, vor_h = 330.0, zug_v = 640.0, druck_v = 330.0, zug_h = 1050.0, druck_h = 520.0, prog = 0.5,
	i_nick = 30.0, i_gier = 17.0, i_roll = 15.0,
	bremse_v = 150.0, bremse_h = 170.0, grip = 1.12, grip_off = 0.88, grip_nass = 0.92, rollwid = 1.0, cda = 0.60, rad_traeg = 0.26, wendig = 1.0, bequem = 1.0,
	# Extras
	nitro_x = 1.0, nitro_s = 0.0, rakete_n = 0.0, rakete_s = 0.0, licht = 1.0, spiegel = 1.0,
}

## --- Teile zusammenrechnen ------------------------------------------------------------------------------------------
static func _catalog() -> Dictionary:
	var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	if g and not (g.catalog as Dictionary).is_empty(): return g.catalog
	if not FileAccess.file_exists("res://data/parts.json"): return {}
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json"))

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
			var m: Dictionary = part(str(mounted[s])).get("mods", {})
			for k: String in m:
				var add := k.ends_with("_p"); var mul := k.ends_with("_x") and k != "nitro_x"
				if phase == 0 and not add and not mul: p[k] = m[k]
				elif phase == 1 and add: p[k.left(-2)] = float(p.get(k.left(-2), 0.0)) + float(m[k])
				elif phase == 2 and mul: p[k.left(-2)] = float(p.get(k.left(-2), 1.0)) * float(m[k])
	p.n_max = minf(p.n_zuend, p.n_welle)
	p.end = float(p.prim) * float(p.kranz) / float(p.ritzel)
	return p

## Welche Teile fehlen, damit "id" eingebaut werden darf? Ein hoeherwertiges Teil im selben Slot zaehlt auch. Leer = passt.
static func missing(cfg: Dictionary, id: String) -> Array:
	var out := []
	for n in part(id).get("needs", []):
		var q := part(n); if q.is_empty(): continue
		var cur := part(str(cfg.get("parts", {}).get(q.slot, "")))
		if cur.is_empty() or int(cur.get("level", 0)) < int(q.get("level", 0)): out.append(q)
	return out

## --- Volllast-Drehmoment an der Kurbelwelle in Nm (ohne Reibung) ----------------------------------------------------
static func indicated(p: Dictionary, n: float) -> float:
	var x := n / float(p.n_port)
	var w: float = p.port_lo if x < 1.0 else p.port_hi
	var port := 1.0 / (1.0 + pow(absf(x - 1.0) / w, 2.4))
	var r := (n - float(p.res_n)) / float(p.res_w)
	var l := (n - float(p.res_n) * 0.64) / (float(p.res_n) * 0.15)
	var res := 1.0 + float(p.res_gain) * exp(-r * r) - float(p.res_loch) * exp(-l * l)
	var q := float(p.ccm) * n / (float(p.carb) * float(p.carb))          # Luftbedarf gegen Vergaserquerschnitt
	var qmax := 1950.0 * float(p.luft)
	var carb := 1.0 / sqrt(1.0 + pow(q / qmax, 4.0)) * (1.0 - 0.38 * exp(-q / 190.0))
	return 0.015915 * float(p.bmep) * float(p.ccm) * port * res * carb * float(p.zuend)

static func friction(p: Dictionary, n: float) -> float:
	return float(p.reib) * pow(float(p.ccm) / 50.0, 0.8) * (0.32 + 0.000085 * n)

## Netto an der Kurbelwelle, Vollgas
static func net(p: Dictionary, n: float) -> float:
	var t := indicated(p, n) - friction(p, n)
	var lim := float(p.nm_welle)
	if t > lim: t = lim + (t - lim) * 0.25       # weiche Kurbelwelle verwindet sich, Leistung verpufft
	return t

## --- Laufzeit -------------------------------------------------------------------------------------------------------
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
var kick := false                    ## Kickdown: Fahrer zieht am Lenker, also runterschalten
var n_peak := 5500.0                 ## Drehzahl der Hoechstleistung
var ps_peak := 3.7
var nm_peak := 5.0
var n_nm := 4800.0
var _dump := 0.0; var _was_on := false
var _hand := 0.0
var _lim_t := 0.0
var _next := 0
var _shift_total := 0.24
var _wait := 0.0
var _j := 0.0036
var _kup := 13.5
var _eta := 0.9
var _nmax := 720.0
var _idle := 141.0

func setup(cfg: Dictionary, params_ready := {}) -> void:
	p = params(cfg) if params_ready.is_empty() else params_ready
	tab.resize(200); fri.resize(200); var best := 0.0; nm_peak = 0.0
	for i in 200:
		var n := i * 100.0
		tab[i] = net(p, n); fri[i] = friction(p, n)
		if n <= float(p.n_max):
			if tab[i] * n > best: best = tab[i] * n; n_peak = n
			if tab[i] > nm_peak: nm_peak = tab[i]; n_nm = n
	ps_peak = best * 0.10471976 / 735.5
	gears.resize(p.gaenge.size() + 1); gears[0] = 0.0
	for i in p.gaenge.size(): gears[i + 1] = float(p.gaenge[i]) * float(p.end)
	_j = p.schwung; _kup = p.kupplung_nm; _eta = p.eta; _nmax = float(p.n_max) * 0.10471976; _idle = float(p.leerlauf) * 0.10471976
	gear = mini(gear, gears.size() - 1); w = _idle; shifting = 0.0

func rpm() -> float: return w * 9.5492966

func ratio() -> float: return gears[gear] if shifting <= 0.0 else 0.0

func shift(d: int) -> void:
	var t := clampi((_next if shifting > 0.0 else gear) + d, 0, gears.size() - 1)
	if t == gear and shifting <= 0.0: return
	_next = t; shifting = p.schaltzeit; _shift_total = shifting

## Steuerung einmal je Physik-Takt: Schaltung, Kupplung, Gas.
## wr = Hinterraddrehzahl rad/s, hand = Kupplungshebel 0..1, hold = kein automatisches Hochschalten (Wheelie, Luft)
func control(dt: float, gas: float, hand: float, wr: float, hold_up: bool, hold_down: bool) -> void:
	if shifting > 0.0:
		shifting -= dt
		if shifting <= 0.0: gear = _next; shifting = 0.0; _wait = 0.28
	_wait -= dt
	var g := gears[gear]
	if auto and shifting <= 0.0 and hand < 0.3 and _wait <= 0.0 and gear > 0:
		var n := absf(wr) * g * 9.5492966
		var up := minf(lerpf(n_peak * 0.66, n_peak * 1.07, clampf(gas, 0.0, 1.0)), float(p.n_max) * 0.985)
		if gear < gears.size() - 1 and n > up and not hold_up: shift(1)
		elif gear > 1 and not hold_down:
			var n_dn := absf(wr) * gears[gear - 1] * 9.5492966
			var dn := lerpf(n_nm * 0.52, n_nm * 0.80, gas)
			if kick and gas > 0.7: dn = n_nm * 0.96
			if n < dn and n_dn < up * (0.98 if kick else 0.93): shift(-1)
	throttle = gas * (0.0 if shifting > 0.0 and _next > gear else 1.0)
	if shifting > 0.0 and _next < gear: throttle = maxf(throttle, 0.55)      # Zwischengas
	# Kupplung: von Hand, beim Schalten oder automatisch (Fliehkraft-artig beim Anfahren)
	if hand > 0.5: _hand = 1.0
	elif _hand > 0.0: _hand = 0.0; _dump = 0.45                              # losgelassen = schnalzen lassen
	_dump = maxf(0.0, _dump - dt)
	var cap := _kup
	var lock_n := wr * g
	if gear == 0 or shifting > 0.0 or hand > 0.5: cap = 0.0
	else:
		cap *= 1.0 - clampf(hand * 2.0, 0.0, 1.0)
		if lock_n < _idle * (1.22 if not slip and _was_on else 1.5):            # Rad zu langsam fuer eingekuppelt
			var bite := lerpf(_idle * 1.12, n_nm * 0.10471976 * 0.80, gas)
			var s := clampf((w - bite * 0.80) / (bite * 0.30), 0.0, 1.0)
			if _dump > 0.0 and w > _idle * 1.25: s = 1.0
			cap *= s * s if gas > 0.02 or _dump > 0.0 else 0.0
	clutch_cap = cap; _was_on = cap > _kup * 0.6
	clutch_pos = clampf(maxf(hand, 1.0 - cap / _kup), 0.0, 1.0)
	limiter = _lim_t > 0.0
	_lim_t = maxf(0.0, _lim_t - dt)

## Ein Teilschritt. wr = Raddrehzahl, t_ext = Moment, das von aussen auf das Rad wirkt, jr = Radtraegheit.
## Rueckgabe: Moment am Hinterrad (Nm). Die Kupplung wird so gerechnet, dass sie nie ueberschwingt.
func step(h: float, wr: float, t_ext: float, jr: float) -> float:
	var x := w * 0.095492966                                                 # /100 min-1
	var i := clampi(int(x), 0, 198); var f := clampf(x - i, 0.0, 1.0)
	var full := lerpf(tab[i], tab[i + 1], f) * boost
	var drag := lerpf(fri[i], fri[i + 1], f)
	var thr := throttle
	if not running: thr = 0.0
	if w > _nmax: _lim_t = 0.05
	if _lim_t > 0.0 and w > _nmax * 0.982: thr = 0.0                          # Zuendaussetzer
	var te := lerpf(-drag * 1.25, full, thr)
	if running and w < _idle * 1.06: te = maxf(te, (_idle * 1.06 - w) * 0.09) # Leerlaufgemisch haelt ihn am Leben
	load_f = clampf(te / maxf(nm_peak, 0.1), 0.0, 1.5)
	var g := gears[gear] if shifting <= 0.0 else 0.0
	if g <= 0.0 or clutch_cap <= 0.0:
		w = maxf(0.0, w + te / _j * h); slip = false; return 0.0
	# Moment, das beide Seiten in diesem Schritt gleich schnell machen wuerde
	var t_lock := ((w - wr * g) / h + te / _j - g * t_ext / jr) / (1.0 / _j + g * g * _eta / jr)
	var t := clampf(t_lock, -clutch_cap, clutch_cap)
	slip = absf(t_lock) > clutch_cap
	w = maxf(0.0, w + (te - t) / _j * h)
	return t * g * (_eta if t > 0.0 else 1.0)
