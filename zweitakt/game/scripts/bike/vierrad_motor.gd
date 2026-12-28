extends "res://scripts/bike/elektro.gd"
## ELEKTROANTRIEB VIERRAD (Rocks): Motor vorn, ein Gang, treibt beide Vorderraeder. Schnittstelle wie elektro.gd, aber ohne Schub, ohne Kupplung und mit Rueckwaertsgang.
##   Kraft      nm konstant, bis die Leistung kw erreicht ist, danach Leistung konstant. kw = schwaechstes Teil (Chip, Controller, Motor, Akku), siehe vierrad.gd werte()
##   AUFBAU     so lange (s) braucht das Gas von 0 auf voll · REGEL auf den letzten km/h vor der Tempogrenze nimmt er weich Kraft weg
##   REKU_*     Motorbremse beim Gaswegnehmen, unter 8 km/h weich aus · RUECK Tempogrenze rueckwaerts (km/h)
##   Hitze      ueber der Dauerleistung wird er warm: bei 1,5-facher Last nach HEISS_S Sekunden, dann nur noch Dauerleistung, bis er abgekuehlt ist
const AUFBAU := 0.4
const REGEL := 4.0
const REKU_ZUG := 650.0
const REKU_KW := 4.0
const RUECK := 15.0
const HEISS_S := 300.0
var gang := 1                        ## 1 = vorwaerts, -1 = rueckwaerts
var kw_dauer := 6.0
var warm := 0.0                      ## 0 kalt .. 1 zu heiss
var heiss := false                   ## gerade gedrosselt
var halt := 1.0                      ## 0..1 Zugregelung: nimmt weg, wenn die Vorderraeder durchdrehen (vierrad.gd)
var arbeit := 0.0                    ## J, die der Motor seit dem letzten Abholen geleistet hat (vierrad_strom.gd), negativ = geladen

func setup(cfg: Dictionary, params_ready := {}) -> void:
	p = params(cfg) if params_ready.is_empty() else params_ready
	var i := float(p.gaenge[0]) * float(p.end); gears = PackedFloat32Array([0.0, i]); gear = 1; kw_dauer = maxf(float(p.get("kw_dauer", 0.0)), 1.0); if float(p.get("kw_dauer", 0.0)) <= 0.0: kw_dauer = 999.0
	n_peak = float(p.kw) * 1000.0 / maxf(float(p.nm), 1.0) * 9.5492966; n_nm = n_peak * 0.5; nm_peak = p.nm; ps_peak = float(p.kw) / 0.7355
	tab.resize(200); fri.resize(200); fri.fill(0.0)
	for k in 200: tab[k] = minf(float(p.nm), float(p.kw) * 1000.0 / maxf(k * 10.471976, 1.0))
	_nmax = float(p.n_max) * 0.10471976; _eta = p.eta; _kette = 1.0e6; _kup = 1.0e6; _idle = 0.0
	gut = 1.0; aussetzer = 0.0; springt = 0.0; schalt_x = 1.0; tot = false; ab = false; hebel_da = true; ruhe()

func ruhe() -> void: super.ruhe(); gang = 1; throttle = 0.0; arbeit = 0.0; halt = 1.0

## je Takt: gas 0..1 in Fahrtrichtung von "gang", wr = mittlere Drehzahl der Vorderraeder
func control(dt: float, gas: float, _hand: float, wr: float, _a: bool, _b: bool) -> void:
	knall = 0.0; knall_neu = 0.0; gear = gang; shifting = 0.0; spann = 0.0; clutch_pos = 0.0; limiter = false; lim_lang = 0.0
	if aussetzer > 0.0: _spinnen(dt)
	throttle = move_toward(throttle, gas, dt * (1.0 / AUFBAU if gas > throttle else 9.0))
	reku = 0.0 if gas > 0.03 or not running or tot or ab else smoothstep(0.6, 2.4, absf(wr) * float(p.rad_v))
	var last := absf(_m) * w * 0.001 / kw_dauer
	warm = clampf(warm + dt / HEISS_S * (((last - 1.0) * 2.0) if last > 1.0 else (last - 1.0) * 1.6), 0.0, 1.0)
	if warm >= 1.0: heiss = true
	elif warm < 0.80: heiss = false

func grenze_kw() -> float: return minf(float(p.kw), kw_dauer) if heiss else float(p.kw)

## Ein Teilschritt: Moment an der Vorderachse (beide Raeder zusammen), Nm, + = vorwaerts. wr mit Vorzeichen
func achse(h: float, wr: float) -> float:
	var g := gears[1]; w = absf(wr) * g; var v := wr * float(p.rad_v) * gang; var soll := 0.0
	if running and not tot and not aus and not fehlt:
		if throttle > 0.0:
			var voll := minf(float(p.nm), grenze_kw() * kraft_x * 1000.0 / maxf(w, 1.0)); var t := RUECK / 3.6 if gang < 0 else tempo
			if t > 0.0: voll *= clampf((t + 0.25 * REGEL / 3.6 - v) / (REGEL / 3.6), 0.0, 1.0)
			soll = voll * throttle * gut * halt * gang
		elif reku > 0.0: soll = -signf(wr) * minf(REKU_ZUG * float(p.rad_v) / g, REKU_KW * 1000.0 / maxf(w, 1.0)) * reku
	_m = move_toward(_m, soll, float(p.nm) / 0.06 * h)
	if ab: load_f = 0.0; return 0.0
	load_f = clampf(absf(_m) / float(p.nm), 0.0, 1.0) * (0.35 + 0.65 * clampf(absf(_m) * w * 0.001 / maxf(float(p.kw), 0.1), 0.0, 1.0)); arbeit += _m * signf(wr) * w * h
	return _m * g * (_eta if _m * wr >= 0.0 else 1.0)

func watt() -> float: return _m * signf(gang) * w
