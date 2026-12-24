extends "res://scripts/bike/engine.gd"
## ELEKTROANTRIEB (E Ride). Gleiche Schnittstelle wie der Zweitakter in engine.gd, bike.gd tauscht nur den Motor aus.
## Der Motor sitzt fest auf der Kette: Drehzahl = Hinterrad x Uebersetzung. Es gibt nur "gear 1".
##   W                    Kraft baut sich in etwa 0,15 s auf. Mit Fahrhilfe (Leicht, Normal) hoechstens ZUG_MAX am Hinterrad, damit das Vorderrad unten bleibt
##   Gas weg              Motorbremse REKU_N, laedt ein wenig zurueck. Unter Schritttempo weich aus
##   Umschalt             Motor frei, rollt lautlos. Mit Gas dazu baut sich "spann" auf (0..1 in SPANN_T, Ring im Tacho)
##   Umschalt loslassen   Schub: SCHUB_T lang volle Kraft mal spann. bike.gd _knall() macht daraus den Winkel
## strom.gd setzt je Takt kraft_x (Fahrstufe, schwacher Akku) und tempo (Grenze in m/s, 0 = keine).
const ZUG_MAX := 1050.0                ## N am Hinterrad
const REKU_N := 250.0
const SPANN_T := 0.45
const SCHUB_T := 0.28
const SCHUB_KW := 30.0
var kraft_x := 1.0
var tempo := 0.0
var halt := 1.0                      ## 0..1 Zugregelung: nimmt nur so viel weg, dass das Vorderrad am Boden bleibt (strom.gd)
var leer := false                    ## Akku ganz leer: kein Schub, nur Notlauf
var reku := 0.0                      ## 0..1 Motorbremse gerade aktiv (Klang, Akku)
var schub_t := 0.0                   ## Rest des Schubs in s
var _m := 0.0                        ## Moment am Motor, Nm
var _soll_zug := 0.0
var _frei := false
var _schub_s := 0.0

func _init() -> void: elektro = true

func setup(cfg: Dictionary, params_ready := {}) -> void:
	p = params(cfg) if params_ready.is_empty() else params_ready
	tab.resize(200); fri.resize(200); var best := 0.0; nm_peak = 0.0
	for i in 200:
		var n := i * 100.0; tab[i] = net(p, n); fri[i] = friction(p, n)
		if tab[i] * n > best: best = tab[i] * n; n_peak = n
		if tab[i] > nm_peak: nm_peak = tab[i]; n_nm = n
	ps_peak = best * 0.10471976 / 735.5; gears = PackedFloat32Array([0.0, float(p.gaenge[0]) * float(p.end)]); gear = 1
	_nmax = float(p.n_max) * 0.10471976; _eta = p.eta; _kette = p.kette_nm; _kup = 200.0; _idle = 0.0
	gut = 1.0; aussetzer = 0.0; springt = 0.0; schalt_x = 1.0; tot = false; ab = false; hebel_da = true; ruhe()

func ruhe() -> void:
	knall = 0.0; knall_neu = 0.0; seit_knall = 99.0; aus = false; kratzt = 0.0; ruck = 0.0; fehlt = false; shifting = 0.0; spann = 0.0; schub_t = 0.0; _m = 0.0; _soll_zug = 0.0; _frei = false; _zug = false; reku = 0.0; limiter = false; lim_lang = 0.0; gear = 1

func verschleiss(f: Dictionary) -> void:
	gut = f.leistung; aussetzer = f.aussetzer; springt = f.springt; tot = f.an < 0.5; ab = f.antrieb < 0.1; hebel_da = f.hebel > 0.5; _eta = float(p.eta) * (1.0 - float(f.antrieb_verlust))
	if aussetzer <= 0.0: fehlt = false
	if springt <= 0.0: ruck = 0.0

func antreten() -> void: aus = false
func hinweis() -> float: return 0.0
func gezogen() -> bool: return _zug
func ratio() -> float: return gears[1]
func shift(_d: int) -> void: pass

func control(dt: float, gas: float, hand: float, wr: float, _hoch_halten: bool, _runter_halten: bool) -> void:
	knall = maxf(0.0, knall - _stark * dt / 0.4); knall_neu = 0.0; seit_knall += dt; schub_t = maxf(0.0, schub_t - dt); gear = 1; shifting = 0.0
	if aussetzer > 0.0 or springt > 0.0: _spinnen(dt)
	var zu := hand > 0.5; var kann := running and not tot and not ab and not leer
	if zu:
		if not _zug: _zug = true; _zug_t = 0.0; spann = 0.0; schub_t = 0.0
		_zug_t += dt; spann = minf(1.0, spann + dt / SPANN_T) if gas > 0.3 and kann else maxf(0.0, spann - dt * 5.0)
	elif _zug:
		_zug = false
		if spann > 0.08 and kann: schub_t = SCHUB_T; _schub_s = spann; _stark = spann; knall = spann; knall_neu = spann; seit_knall = 0.0; knall_e = 0.0
	else: spann = maxf(0.0, spann - dt / SCHUB_T)
	throttle = 0.0 if zu else gas; _frei = zu; clutch_pos = clampf(hand, 0.0, 1.0)
	clutch_cap = 0.0 if zu or ab else _kup
	# Wunsch-Zug: mit Fahrhilfe gedeckelt, sonst alles, was der Motor hat. Die Fahrstufe nimmt nur Leistung weg, nicht den Antritt
	_soll_zug = ZUG_MAX * halt * float(p.rad_h) / gears[1] if hilfe else 1.0e6
	reku = 0.0 if zu or gas > 0.03 or not running or tot or ab else smoothstep(0.6, 2.6, wr * float(p.rad_h))
	var v := absf(wr) * float(p.rad_h); limiter = false; lim_lang = 0.0
	if tempo > 0.0 and v > tempo * 1.02 and gas > 0.5 and schub_t <= 0.0: lim_lang = 0.0

## Ein Teilschritt: Motor und Rad haengen fest zusammen, es gibt nichts, was rutschen koennte
func step(h: float, wr: float, _t_ext: float, _jr: float) -> float:
	var g := gears[1]; w = absf(wr) * g; var v := wr * float(p.rad_h); slip = false
	var soll := 0.0; var an := running and not tot and not aus and not fehlt
	if an and not _frei:
		if schub_t > 0.0 and throttle > 0.2: soll = minf(float(p.nm), SCHUB_KW * 1000.0 / maxf(w, 1.0)) * _schub_s * gut
		elif throttle > 0.0:
			var x := w * 0.095492966; var i := clampi(int(x), 0, 198); var voll := lerpf(tab[i], tab[i + 1], clampf(x - i, 0.0, 1.0))
			voll = minf(voll, float(p.kw) * kraft_x * 1000.0 / maxf(w, 1.0)); if tempo > 0.0: voll *= clampf((tempo * 1.035 - v) / (tempo * 0.07), 0.0, 1.0)
			soll = minf(maxf(voll, 0.0) * gut, _soll_zug) * throttle
		elif reku > 0.0: soll = -REKU_N * float(p.rad_h) / g * reku
		elif v < -0.2 and throttle <= 0.0: soll = 0.0
	_m = move_toward(_m, soll, float(p.nm) / 0.08 * h) if not _frei else 0.0
	if ab or ruck > 0.0: load_f = 0.0; return 0.0
	load_f = clampf(absf(_m) / float(p.nm), 0.0, 1.5)
	var t := _m * g; if t > _kette: t = _kette + (t - _kette) * 0.35
	return t * (_eta if t > 0.0 else 1.0)

## Was der Motor gerade aus dem Akku holt, W (negativ = laedt)
func watt() -> float: return _m * w
