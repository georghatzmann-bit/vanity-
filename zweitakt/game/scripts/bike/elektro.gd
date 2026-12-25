extends "res://scripts/bike/engine.gd"
## ELEKTROANTRIEB (E Ride). Gleiche Schnittstelle wie der Zweitakter in engine.gd, bike.gd tauscht nur den Motor aus.
## Der Motor sitzt fest auf der Kette: Drehzahl = Hinterrad x Uebersetzung. Es gibt nur "gear 1".
##   W                    Kraft ist sofort da (0,08 s). SCHUB_X = dieser Anteil des Moments schiebt, das ganze Moment hebt das Vorderrad (zug_hebt): so bleibt sie fahrbar und steigt trotzdem
##   Gas weg              Motorbremse REKU_N, laedt ein wenig zurueck. Unter Schritttempo weich aus
##   Umschalt             antippen = Wheelie-Modus an/aus (bike.gd _modus). Mit S = Stoppie, dann ist der Motor frei
## strom.gd setzt je Takt kraft_x (Leistung) und hebe_x (Zug) nach Fahrstufe und Akku, dazu tempo (Grenze in m/s, 0 = keine).
const SCHUB_X := 0.62
const REKU_N := 250.0
var kraft_x := 1.0
var hebe_x := 1.0
var tempo := 0.0
var modus := false                   ## Wheelie-Modus an (bike.gd)
var spann_t := 0.0                   ## so lange leuchtet der Ring im Tacho noch voll (Modus gerade eingeschaltet)
var leer := false                    ## Akku ganz leer: nur Notlauf
var reku := 0.0                      ## 0..1 Motorbremse gerade aktiv (Klang, Akku)
var _m := 0.0                        ## Moment am Motor, Nm
var _frei := false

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
	knall = 0.0; knall_neu = 0.0; seit_knall = 99.0; aus = false; kratzt = 0.0; ruck = 0.0; fehlt = false; shifting = 0.0; spann = 0.0; spann_t = 0.0; _m = 0.0; _frei = false; _zug = false; reku = 0.0; limiter = false; lim_lang = 0.0; gear = 1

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
	knall = 0.0; knall_neu = 0.0; seit_knall += dt; gear = 1; shifting = 0.0
	if aussetzer > 0.0 or springt > 0.0: _spinnen(dt)
	var zu := hand > 0.5; _zug = zu; spann_t = maxf(0.0, spann_t - dt)
	spann = move_toward(spann, 1.0 if modus and spann_t > 0.0 else 0.0, dt * (8.0 if spann_t > 0.0 else 3.0))
	throttle = 0.0 if zu else gas; _frei = zu; clutch_pos = clampf(hand, 0.0, 1.0)
	clutch_cap = 0.0 if zu or ab else _kup
	reku = 0.0 if zu or gas > 0.03 or not running or tot or ab else smoothstep(0.6, 2.6, wr * float(p.rad_h))
	limiter = false; lim_lang = 0.0

## Vollgas-Moment am Motor (Nm) bei der Drehzahl w (rad/s): Fahrstufe, Akku und Tempogrenze sind drin
func _voll(om: float, v: float) -> float:
	var x := om * 0.095492966; var i := clampi(int(x), 0, 198); var t := lerpf(tab[i], tab[i + 1], clampf(x - i, 0.0, 1.0))
	t = minf(minf(t, float(p.kw) * kraft_x * 1000.0 / maxf(om, 1.0)), float(p.nm) * hebe_x)
	if tempo > 0.0: t *= clampf((tempo * 1.035 - v) / (tempo * 0.07), 0.0, 1.0)
	return maxf(t, 0.0) * gut
func _an() -> bool: return running and not tot and not aus and not fehlt and not _frei and not ab
func zug_voll(wr: float) -> float: return minf(_voll(absf(wr) * gears[1], wr * float(p.rad_h)), float(p.nm) * SCHUB_X) * gears[1] * _eta / float(p.rad_h) if _an() else 0.0
func zug_hebt(wr: float) -> float: return _voll(absf(wr) * gears[1], wr * float(p.rad_h)) * gears[1] * _eta / float(p.rad_h) if _an() else 0.0

## Ein Teilschritt: Motor und Rad haengen fest zusammen, es gibt nichts, was rutschen koennte
func step(h: float, wr: float, _t_ext: float, _jr: float) -> float:
	var g := gears[1]; w = absf(wr) * g; slip = false; var soll := 0.0
	if _an():
		if throttle > 0.0: soll = minf(_voll(w, wr * float(p.rad_h)), float(p.nm) * SCHUB_X) * throttle
		elif reku > 0.0: soll = -REKU_N * float(p.rad_h) / g * reku
	_m = move_toward(_m, soll, float(p.nm) / 0.08 * h) if not _frei else 0.0
	if ab or ruck > 0.0: load_f = 0.0; return 0.0
	load_f = clampf(absf(_m) / (float(p.nm) * SCHUB_X), 0.0, 1.5)
	var t := _m * g; if t > _kette: t = _kette + (t - _kette) * 0.35
	return t * (_eta if t > 0.0 else 1.0)

## Was der Motor gerade aus dem Akku holt, W (negativ = laedt)
func watt() -> float: return _m * w
