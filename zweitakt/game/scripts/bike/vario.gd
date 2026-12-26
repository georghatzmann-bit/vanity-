extends "res://scripts/bike/engine.gd"
## ROLLER-ANTRIEB (Jetforce): Fliehkraftkupplung und Riemen mit stufenloser Übersetzung. Gleiche Schnittstelle wie engine.gd, bike.gd tauscht nur den Motor aus.
## Es gibt keinen Gang und keinen Kupplungshebel ("gear" ist immer 1, gears[1] = Übersetzung gerade jetzt).
##   Gas auf      Der Motor dreht frei hoch, ab n_ein greift die Kupplung weich, bei n_ein x kup_fest ist sie zu. Ausgehen kann er nicht
##   Beschleunigen Die Gewichte im Riementrieb halten die Drehzahl fast fest (n_halt), die Übersetzung wird immer länger. Erst am Anschlag (i_min) steigt sie weiter
##   Gas weg      Übersetzung läuft lang, schwache Motorbremse. Unter 0,85 x n_ein trennt die Kupplung, er rollt frei
## WERTE im Katalog: achs Endgetriebe · i_max/i_min kürzeste und längste Riemenübersetzung · vario_n Haltedrehzahl mit 6-g-Gewichten · gew Gramm je Gewicht (leichter = dreht höher)
##   feder Gegendruckfeder (härter = dreht höher, schaltet schneller zurück) · n_ein, kup_fest, kupplung_nm Fliehkraftkupplung · eta_achs, eta_riemen Wirkungsgrad
## engine.gd params() macht daraus gaenge = [i_max, i_min], prim, eta: So rechnen Prüfstand, Werkstatt und Wheelie mit denselben Formeln wie bei allen anderen.
const WEG := 2.6                     ## so schnell wandert der Riemen höchstens (Übersetzung je Sekunde)
const WENIG := 0.62                  ## Anteil der Haltedrehzahl ohne Gas
const LOS := 0.85                    ## Hysterese: so weit unter n_ein lassen die Backen erst wieder los
const FREI := 1.12                   ## höher dreht er im Stand nicht frei, dann packen die Backen

var _gas_z := 0.0                    ## geglättetes Gas für den Riemen
var _i := 2.5                        ## Riemenübersetzung jetzt
var _ziel := 2.5
var _n_los := 5000.0                 ## 1/min: hier steht der Motor beim Anfahren mit Vollgas (Kupplung = Motormoment)
var _nm_los := 5.0                   ## Nm, siehe nm_los()
var _zu := false                     ## Kupplung hat gepackt

func _init() -> void: vario = true

## Drehzahl, die die Gewichte bei Vollgas halten
static func n_halt(q: Dictionary) -> float: return float(q.vario_n) * sqrt(6.0 / maxf(float(q.gew), 1.0) * float(q.feder))
## So viel Moment (an der Kurbelwelle) überträgt die Kupplung bei n und Riemenübersetzung i
static func traegt_nm(q: Dictionary, n: float, i: float, ein: float) -> float:
	var x := n / ein * float(q.i_max) / maxf(i, 0.1)      # je länger die Übersetzung, desto schneller drehen die Backen
	return float(q.kupplung_nm) * clampf((x * x - 1.0) / (float(q.kup_fest) * float(q.kup_fest) - 1.0), 0.0, 1.6)
## Drehzahl beim Anfahren mit Vollgas: Kupplung trägt genau so viel, wie der Motor leistet
static func n_los(q: Dictionary) -> float:
	var n := float(q.n_ein)
	while n < float(q.n_ein) * float(q.kup_fest) + 400.0 and traegt_nm(q, n, float(q.i_max), float(q.n_ein)) < full(q, n): n += 25.0
	return n
## Staerkstes Moment, das beim Losfahren wirklich anliegt: Der Motor steht zwischen Greifen der Kupplung und Haltedrehzahl. Mit zu schweren Gewichten kommt er nie an seine Kraft, dann hebt auch ein getunter nicht
static func nm_los(q: Dictionary) -> float:
	var n := minf(n_los(q), n_halt(q)); var bis := maxf(n_halt(q), n); var o := 0.0
	while n <= bis: o = maxf(o, full(q, n)); n += 50.0
	return o
## Vollgas bei Tempo v (m/s), eingeschwungen: Vector3(Drehzahl, Riemenübersetzung, Zug am Hinterrad in N). Für Prüfstand und Wetten
static func lage(q: Dictionary, v: float, los := 0.0) -> Vector3:
	var rad := v / float(q.rad_h) * 9.5492966 * float(q.achs); var i := clampf(n_halt(q) / maxf(rad, 1.0), float(q.i_min), float(q.i_max)); var n := rad * i
	if n < (los if los > 0.0 else n_los(q)): n = los if los > 0.0 else n_los(q)
	if n > float(q.n_max): return Vector3(n, i, 0.0)
	return Vector3(n, i, maxf(full(q, n), 0.0) * i * float(q.achs) * float(q.eta) / float(q.rad_h))

func setup(cfg: Dictionary, params_ready := {}) -> void:
	super.setup(cfg, params_ready)
	gears = PackedFloat32Array([0.0, float(p.i_max) * float(p.achs)]); gear = 1; _kup = float(p.kupplung_nm); _n_los = n_los(p); _nm_los = nm_los(p); zug_stand = maxf(full(p, _n_los), 0.0) * gears[1] * float(p.eta) / float(p.rad_h); ruhe()

func ruhe() -> void:
	super.ruhe(); _gas_z = 0.0; _zu = false; gear = 1
	if not p.is_empty(): _i = float(p.i_max); _ziel = _i
	if gears.size() > 1: gears[1] = _i * float(p.get("achs", 12.0))

func verschleiss(f: Dictionary) -> void: super.verschleiss(f); hebel_da = true      # es gibt keinen Kupplungshebel, der reißen könnte
func nm_hebt() -> float: return _nm_los
var zug_stand := 0.0                 ## N am Hinterrad bei Vollgas, solange es steht (die Kupplung schleift, der Motor kommt noch nicht an seine Kraft)
func hinweis() -> float: return 0.0
## Rollt schon (Tests, Wetten, ausgeliehen): Riemen und Motor passend zur Raddrehzahl stellen
func rollt(rad: float) -> void:
	_i = clampf(n_halt(p) * WENIG / maxf(rad * 9.5492966 * float(p.achs), 1.0), float(p.i_min), float(p.i_max)); _ziel = _i; gears[1] = _i * float(p.achs); w = maxf(rad * gears[1], _idle)
func shift(_d: int) -> void: pass
func ratio() -> float: return gears[1]

## hand > 0,5 kommt nur vom Stoppie (Motor frei) und vom Wheelie-Modus: Gas kurz zu und wieder auf. Das geht bei einem Roller nur, solange die Backen offen sind, also langsam
func control(dt: float, gas: float, hand: float, rad: float, _hoch_halten: bool, _runter_halten: bool) -> void:
	auto = true; echt = false; gear = 1; shifting = 0.0; kratzt = 0.0; clutch_pos = 0.0
	knall = maxf(0.0, knall - _stark * dt / 0.4); knall_neu = 0.0; seit_knall += dt; _dump = maxf(0.0, _dump - dt); _wait -= dt
	if aussetzer > 0.0 or springt > 0.0: _spinnen(dt)
	var lock := maxf(rad, 0.0) * float(p.i_max) * float(p.achs); var ein := float(p.n_ein) * 0.10471976
	var zieht := hand > 0.5 and (gas < 0.05 or lock < ein)
	if zieht:
		if not _zug: _zug = true; _zug_t = 0.0
		_zug_t += dt
	elif _zug: _zug = false; _loslassen(rad * gears[1], gas)
	throttle = gas
	# Riemen: Die Gewichte halten die Drehzahl. Der Fahrer lupft das Gas oft nur kurz, darum folgt der Riemen dem Gas nach unten langsam
	_gas_z += (gas - _gas_z) * (1.0 - exp(-dt / (0.10 if gas > _gas_z else 0.45)))
	var rn := maxf(absf(rad) * 9.5492966 * float(p.achs), 1.0)
	_ziel = clampf(n_halt(p) * lerpf(WENIG, 1.0, clampf(_gas_z, 0.0, 1.0)) / rn, float(p.i_min), float(p.i_max))
	# Fliehkraftkupplung: hängt nur an der Drehzahl des Motors
	var cap := _trag()
	if _zug or tot and lock < ein: cap = 0.0
	_zu = cap > 0.0 and not slip; clutch_cap = cap; _was_on = cap > _kup * 0.6
	if _turbo > 0.0:
		var z := laderate(p, rpm()) * throttle if running else 0.0
		lader += (z - lader) * (1.0 - exp(-dt / (float(p.turbo_lag) * lerpf(1.35, 0.7, lader) if z > lader else 0.22)))
	limiter = _lim_t > 0.0; lim_lang = lim_lang + dt if limiter and gas > 0.5 else 0.0
	_lim_t = maxf(0.0, _lim_t - dt)

func _trag() -> float: return traegt_nm(p, rpm(), _i, float(p.n_ein) * (LOS if _zu else 1.0)) * minf(_kup / float(p.kupplung_nm), 1.0)      # _kup: verschlissen trägt sie weniger

## Der Riemen wandert in jedem Teilschritt ein kleines Stück, sonst gäbe es Rucke
func step(h: float, rad: float, t_ext: float, jr: float) -> float:
	_i = move_toward(_i, lerpf(_i, _ziel, 1.0 - exp(-h / 0.06)), WEG * h); gears[1] = _i * float(p.achs)
	if not _zug and not tot: clutch_cap = _trag(); _zu = clutch_cap > 0.0 and not slip      # die Backen greifen mit der Drehzahl. Solange sie rutschen, halten sie weniger als im festen Zustand
	var t := super.step(h, rad, t_ext, jr)
	if _zug: w = minf(w, float(p.n_ein) * FREI * 0.10471976)      # höher geht es nicht, ohne dass die Backen packen
	return t

## Was mit Vollgas ginge: Im Wheelie gibt der Fahrer nur so viel Gas, wie er braucht, dabei laeuft der Riemen lang. Dreht er auf, ist er sofort wieder im Drehzahlband
func zug_hebt(rad: float) -> float:
	var z := zug_voll(rad); return z if z <= 0.0 else maxf(z, lage(p, maxf(rad, 0.0) * float(p.rad_h), _n_los).z * gut * boost)
func zug_voll(rad: float) -> float:
	if aus or tot or ab or not running or _zug: return 0.0
	var g := gears[1]; var n := maxf(maxf(rad, 0.0) * g * 9.5492966, _n_los); var ende := clampf((float(p.n_max) - n) / (float(p.n_max) * 0.03), 0.0, 1.0)
	if n > float(p.n_max): return 0.0
	var x := n * 0.01; var i := clampi(int(x), 0, 198)
	return _mit_lader(p, lerpf(tab[i], tab[i + 1], clampf(x - i, 0.0, 1.0)), lader) * gut * boost * g * _eta / float(p.rad_h) * ende
func schub(rad: float, _m: float) -> float: return zug_voll(rad)
