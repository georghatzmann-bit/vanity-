extends "res://scripts/bike/bike.gd"
## VIERRAD-SIMULATION (Rocks). Ein starrer Koerper, dazu je Rad Federweg, Raddrehung und Reifenverformung wie beim Moped (bike.gd). Rund 240 Hz intern, laeuft mit 60 und 120 Takten/s gleich.
## Erbt von bike.gd: Alles, was andere Skripte am Moped benutzen (st, cfg, p, motor, crash, strom, drive, wf, wr, teleport, setup, set_remote, faktoren, rumble ...), gibt es hier genauso.
## Neu sind raeder[4] (vorn links, vorn rechts, hinten links, hinten rechts) und die Zusatzfelder in st (vierrad_stand.gd). wf/wr sind nur noch die Mittelwerte der Achsen zum Lesen.
##
## BEDIENEN: Gas, Bremse (im Stand weiter halten = rueckwaerts), links/rechts, Umschalt = Handbremse (Heck rutscht), Zuruecksetzen stellt ihn wieder auf. Sonst nichts.
## SO LENKT ES: Taste -> weicher Befehl -> Wunsch-Gierrate aus Tempo und Haftung -> Radeinschlag. Die Vorderraeder werden nie weiter eingeschlagen, als der Reifen noch greift
##   (gemessen an der Richtung, in die er wirklich faehrt): voll gedrueckte Taste = engste Kurve, die geht, und im Drift lenkt er von selbst mit gegen.
## KIPPEN: Bis KIPP_AB km/h (ab Werk ist bei 45 Schluss) rutscht er, bevor er kippt, wie das echte Auto auf glatter Strasse. Darueber zieht die Kurvenkraft staerker am hohen Aufbau (KIPP_X):
##   Mit Chip-Tuning hebt er in engen Kurven die inneren Raeder, wer weiter haelt, legt ihn auf die Seite, wer loslaesst oder gegenlenkt, faengt ihn. Breite Spur und tiefes Fahrwerk kippen spaeter.
##   Quer an den Bordstein gerutscht kippt er immer, wenn er schnell genug ist.
##
## STELLSCHRAUBEN (Fahrzeugwerte: GRUND, spaeter data/parts.json "rocks")
##   KURVE       Anteil der Haftung, den die voll gedrueckte Taste nutzt (Fahrhilfe leicht / normal / echt)
##   LENK_V      wie schnell die Raeder einschlagen (rad/s) im Stand / bei 70 km/h · GIER_K wie stark er Drehungen ausregelt (weniger = Heck lebendiger)
##   HAND_*      Handbremse: Haftung der Hinterraeder blockiert / mit Gas (Drift)
##   KIPP_AB/BIS/X  siehe oben · KIPP_ZAEH bremst das Hochkommen der Raeder (Zeit zum Fangen)
##   ABS_AB      ab diesem Schlupf laesst die Bremse nach (nur mit Fahrhilfe) · FADE = so viel Bremskraft fehlt bei heissen Bremsen

const Antrieb := preload("res://scripts/bike/vierrad_motor.gd")
const Saft := preload("res://scripts/bike/vierrad_strom.gd")
const Schaden := preload("res://scripts/bike/vierrad_schaden.gd")
const Stand := preload("res://scripts/bike/vierrad_stand.gd")
const TEIL4 := 240.0
const KT4 := 150000.0                            ## Reifenfeder radial (N/m)
const CT4 := 700.0
const MU4 := 17.0                                ## ungefederte Masse je Rad (kg)
const KAPPA4 := 0.10
const ALPHA4 := 0.10
const RUTSCH4 := 0.84
const BREIT := 0.0775                            ## halbe Reifenbreite (m)
const ROLLZ := 0.15                              ## Hoehe des Rollzentrums (m)
const KURVE := [0.90, 1.0, 1.04]
const LENK_V := [3.2, 1.7]
const GIER_K := 0.16
const HAND_ZU := 0.72
const HAND_GAS := 0.46
const DRIFT_MAX := 0.80                          ## rad, so weit laesst die Fahrhilfe das Heck hoechstens heraus
const DRIFT_K := 6000.0
const DRIFT_D := 1500.0
const KIPP_AB := 46.0
const KIPP_BIS := 57.0
const KIPP_X := 0.50
const KIPP_G0 := 0.60                            ## erst wer die Kurve fast bis zur Haftgrenze zieht (g quer), bekommt den Zuschlag: normale Boegen bleiben friedlich
const KIPP_G1 := 0.74
const KIPP_ZAEH := 900.0
const FANG := 0.9                                ## losgelassen auf zwei Raedern: so stark lenkt er von selbst in die Kipprichtung (Fahrhilfe)
const ABS_AB := 0.085
const FADE := 0.25
const L_EIN := 16.0                              ## Lenkbefehl: so schnell folgt er der Taste (1/s) / geht er beim Loslassen zurueck
const L_AUS := 19.0
const ANTIPP := 0.64                            ## eine Taste gibt sofort diesen Anteil und nach ANTIPP_T Sekunden alles: kurze Tipper werden dadurch fein
const ANTIPP_T := 0.16
## Fahrzeugwerte aus dem Massblatt. Gilt fuer alles, was der Katalog (noch) nicht angibt. Schluessel wie engine.gd DEF, dazu die neuen fuer vier Raeder
const GRUND := {
	raeder = 4, antrieb = "elektro", nm = 44.0, kw = 6.0, kw_dauer = 6.0, akku_wh = 5400.0, v_grenze = 45.0, gaenge = [10.0], prim = 1.0, ritzel = 1.0, kranz = 1.0, eta = 0.90, n_zuend = 14000.0, n_welle = 14000.0,
	masse = 485.0, radstand = 1.728, rad_v = 0.268, rad_h = 0.268, sp_hoehe = 0.46, sp_hinten = 0.985, fahrer_hoehe = 0.72, fahrer_hinten = 0.40, lenkkopf = 0.0,
	fw_v = 0.11, fw_h = 0.11, k_v = 12400.0, k_h = 11600.0, vor_v = 800.0, vor_h = 660.0, zug_v = 950.0, druck_v = 650.0, zug_h = 950.0, druck_h = 650.0, prog = 0.3,
	i_nick = 240.0, i_gier = 235.0, i_roll = 118.0, bremse_v = 791.0, bremse_h = 308.0, grip = 0.85, grip_off = 0.645, grip_nass = 1.03, rollwid = 0.667, cda = 0.95, rad_traeg = 0.55, wendig = 1.0, schutz = 0.0,
	kw_ctrl = 10.0, kw_motor = 10.0, kw_akku = 10.0, kupplung_nm = 999.0, kette_nm = 9999.0, spur = 1.21, stabi = 2500.0, lenk_max = 34.0, hand_n = 900.0, brems_hitze = 1.0, seitenhalt = 1.0,
}

class Rad extends Wheel:
	var seite := 1.0                             ## -1 links, +1 rechts
	var sn := Vector3.ZERO; var sp := Vector3.ZERO; var san := 0          ## Kante neben dem Rad (Bordstein quer): Richtung, Ort, wie viele Takte noch
	var st_f := 0.0                              ## Kraft des Stabilisators
	var halbk := 0.0                             ## 1 / Federweg
	var achse := Vector3.RIGHT
	var aus := 0.0                               ## s ohne Bodenkontakt

var raeder: Array[Rad] = []
var zweirad_t := 0.0                             ## s auf zwei Raedern
var brems_warm := 0.0                            ## 0 kalt .. 1 heiss (laesst nach)
var kipp := 0.0                                  ## 0..KIPP_X, gerade geltender Zuschlag
var insassen := 1                                ## 2 = mit Beifahrer (schwerer, hoeher); danach setup() rufen
var _r3 := 0.0; var _abs := true; var _halb := 0.605; var _stabi := Vector2.ZERO; var _lenk := 0.0; var _gier := 0.0; var _zw := 0.0; var _luft_t := 0.0; var _rein_t := 9.0; var _scout := 0; var _ph := PackedFloat32Array([0, 0, 0, 0]); var _pd := PackedFloat32Array([0, 0, 0, 0]); var _nd := PackedFloat32Array([0, 0, 0, 0])
var _wegzeug := {}                               ## leichte Teile, die die Raeder gerade nicht sehen: {Koerper: Restzeit}
var _in_steer_d := 0.0; var _ankl := 0.0; var _zwei_jetzt := false; var _halte := 0.0; var _halte_r := 0.0

func _init() -> void:
	super()
	st = Stand.new(); crash = Schaden.new(); motor = Antrieb.new()
	for i in 4: var r := Rad.new(); r.seite = -1.0 if i % 2 == 0 else 1.0; r.front = i < 2; r.rc = 0.03; r.ax = Vector3.UP; raeder.append(r)

## Steht diese Fahrzeug-id auf vier Raedern? (fuer main.gd: welches Skript wird gebraucht)
static func ist_vierrad(id: String) -> bool:
	var k: Dictionary = Motor._catalog().get("bikes", {}).get(id, {}); return int((k.get("base", {}) as Dictionary).get("raeder", 4 if id == "rocks" else 2)) == 4

## Fahrzeugwerte: Katalog, wenn es ihn dort gibt, sonst GRUND. Leistung = schwaechstes Glied
static func werte(c: Dictionary) -> Dictionary:
	var kat: Dictionary = Motor._catalog().get("bikes", {}); var id := str(c.get("bike", "rocks")); var q: Dictionary
	if kat.has(id):
		q = Motor.params(c); var ba: Dictionary = kat[id].get("base", {})
		for k: String in GRUND: if not q.has(k) or not ba.has(k) and Motor.DEF.has(k) and q[k] == Motor.DEF[k]: q[k] = GRUND[k]
	else:
		q = Motor.DEF.duplicate(true); for k: String in GRUND: q[k] = GRUND[k]
		Motor._setup(q, c.get("setup", {}))
	Motor._abstimmen(q)
	q.kw = minf(minf(q.kw, q.kw_ctrl), minf(q.kw_motor, q.kw_akku)); return q

# --- Aufbau ----------------------------------------------------------------------------------------------------------
func setup(c: Dictionary) -> void:
	var neu: bool = cfg.get("bike", "") != c.get("bike", "rocks") or visual == null
	if not ist_vierrad(str(c.get("bike", "rocks"))): push_warning("vierrad.gd: %s hat keine vier Raeder, hier gehoert bike.gd hin" % str(c.get("bike", ""))); return
	cfg = c.duplicate(true); cfg.bike = str(c.get("bike", "rocks")); p = werte(cfg)
	motor.setup(cfg, p); st.elektro = true
	if not strom is Saft: strom = Saft.new()
	strom.setup(self); crash.laden(self); _heil(); klemmer = 0.0; waerme.setup(str(cfg.bike), p, motor.ps_peak); if neu: waerme.kalt()
	hitze = 0.35; brems_warm = 0.0
	var L2 := float(p.radstand) * 0.5; _L2 = L2; _halb = float(p.spur) * 0.5; _mass_props(true); _r3 = deg_to_rad(float(p.lenk_max))
	for i in 4:
		var r := raeder[i]; var s := "v" if r.front else "h"
		r.R = p["rad_" + s]; r.trav = p["fw_" + s]; r.halbk = 1.0 / r.trav; r.k = p["k_" + s]; r.pre = p["vor_" + s]; r.reb = p["zug_" + s]; r.comp = p["druck_" + s]; r.prog = p.prog; r.J = p.rad_traeg
		r.kt = KT4 * float(p["reifen_k_" + s]); r.haft = p["haft_" + s]; r.haft_off = p["haft_off_" + s]; r.roll = p["roll_" + s]; r.boden_id = 0
		var last := M * G * ((L2 - com0.z) if r.front else (L2 + com0.z)) / (4.0 * L2)
		r.s0 = _static_sag(r, last); r.s = r.s0; var pen := last / r.kt
		r.hub = Vector3(r.seite * _halb, r.R - pen - r.s0, -L2 if r.front else L2)                      # Ursprung liegt im Stand genau auf dem Boden
	_stabi = Vector2(0.6, 0.4) * float(p.stabi) / (4.0 * _halb * _halb)
	_build_shapes(); st.rpm_max = p.n_max; _env_t = 0.0; _achsen()
	var s: Variant = _game("settings"); if s is Dictionary: assist = _regel("assist")
	motor.hilfe = assist > 0.15; _abs = assist > 0.15
	_attach(neu); _ready_ok = true; crash._zeigen(self)
	if verschleiss:
		if not verschleiss.geaendert.is_connected(_abgleich): verschleiss.geaendert.connect(_abgleich)
		_abgleich()
	if eng == null and not remote: eng = (load("res://scripts/bike/vierrad_eng.gd") as GDScript).new(self); add_child(eng)

func _static_sag(wh: Wheel, load_n: float) -> float:
	var a := 0.0; var b := wh.trav
	for i in 24:
		var m := (a + b) * 0.5; var x := m / wh.trav
		if wh.pre + wh.k * m * (1.0 + wh.prog * x * x) > load_n: b = m
		else: a = m
	return (a + b) * 0.5

func _mass_props(with_rider: bool) -> void:
	var L2 := float(p.radstand) * 0.5; var mb := float(p.masse); var mr := 75.0 * insassen if with_rider else 0.0; M = mb + mr
	com0 = (Vector3(0, p.sp_hoehe, L2 - float(p.sp_hinten)) * mb + Vector3(0, p.fahrer_hoehe, L2 - float(p.fahrer_hinten)) * mr) / M; com = com0
	I = Vector3(p.i_nick, p.i_gier, p.i_roll) * (0.75 + 0.25 * M / 560.0); mass = M; center_of_mass = com0; inertia = I

## Unterteil und Kabine als eine Huelle: unten breit, oben schmaler. Unten frei, damit Bordsteine nur an die Raeder kommen
var eng: Node                      ## sagt, wenn eine Stelle zu eng fuers Auto ist
func _abgleich() -> void: crash.abgleich(self)
func _build_shapes() -> void:
	for s in _shapes: s.queue_free()
	_shapes.clear(); var pts := PackedVector3Array()
	for q: Array in [[0.155, 0.56, -1.10, 1.10], [0.30, 0.68, -1.20, 1.20], [0.80, 0.69, -1.18, 1.17], [1.48, 0.50, -0.42, 0.88], [1.52, 0.46, -0.36, 0.80]]:
		for x: float in [-1.0, 1.0]: pts.append(Vector3(x * q[1], q[0], q[2])); pts.append(Vector3(x * q[1], q[0], q[3]))
	var h := ConvexPolygonShape3D.new(); h.points = pts; var c := CollisionShape3D.new(); c.shape = h; add_child(c); _shapes.append(c); crash.rider_shape = 99

## Modell, Insasse, Ton und Effekte. Die Pfade darf der Einbau aendern; was es noch nicht gibt, bleibt weg (visual hat einen Ersatz aus Kasten und vier Zylindern)
var pfad_modell := "res://scripts/bike/vierrad_optik.gd"
var pfad_insasse := "res://scripts/bike/vierrad_insasse.gd"
func _attach(neu: bool) -> void:
	var id: String = cfg.bike; var bild := DisplayServer.get_name() != "headless"
	if visual == null: visual = _teil(pfad_modell)
	if visual: visual.setup(id, cfg); visual.transform = Transform3D.IDENTITY
	if rider == null and not get_meta("no_rider", false): rider = _teil(pfad_insasse)
	if rider and rider.has_method("setup") and neu: rider.setup("fahrer", visual)
	if verschleiss == null and not remote: verschleiss = _teil("res://scripts/bike/verschleiss.gd")
	if audio == null and bild and Motor._catalog().get("bikes", {}).has(id): audio = _teil("res://scripts/audio/engine_audio.gd")
	if audio and audio.has_method("setup"): audio.setup(id, cfg)
	if fx == null and bild: fx = _teil("res://scripts/fx/bike_fx.gd")
	if fx and fx.has_method("setup"): fx.setup(id, cfg); fx.set("qualm", 0.0)                          # Elektromotor: kein Auspuffrauch
func _teil(pfad: String) -> Node3D:
	if not ResourceLoader.exists(pfad): return null
	var s: Variant = load(pfad); if not (s is GDScript and (s as GDScript).can_instantiate()): return null
	var n: Variant = s.new(); if not n is Node3D: return null
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(n); return n

func faktoren(f := {}) -> Dictionary:
	if f.is_empty() or p.is_empty(): return _fak
	_fak = f
	for r in raeder:
		var s := "v" if r.front else "h"; var g: float = f["grip_" + s]; var d: float = f["daempf_" + s]
		r.haft = float(p["haft_" + s]) * g; r.haft_off = float(p["haft_off_" + s]) * g; r.roll = float(p["roll_" + s]) * float(f["roll_" + s]); r.kt = KT4 * float(p["reifen_k_" + s]) * float(f["luft_" + s])
		r.k = float(p["k_" + s]) * float(f["feder_" + s]); r.reb = float(p["zug_" + s]) * d; r.comp = float(p["druck_" + s]) * d; r.eiert = f["rundlauf_" + s]
	motor.verschleiss(f); _f_gas = f.gas; _fb_v = f.bremse_v; _fb_h = f.bremse_h; _f_nass = f.nass; _f_zieht = f.zieht; return _fak

func _clear_motion() -> void:
	super(); _lenk = 0.0; _in_steer_d = 0.0; _gier = 0.0; _halte = 0.0; _halte_r = 0.0; _zw = 0.0; zweirad_t = 0.0; _luft_t = 0.0; kipp = 0.0; _ankl = 0.0; _wegzeug.clear(); _rein_t = 9.0
	for r in raeder:
		r.s = r.s0; r.sd = 0.0; r.w = 0.0; r.ux = 0.0; r.uy = 0.0; r.contact = false; r.hit = false; r.ob = 0; r.N = 0.0; r.Nf = 1300.0; r.cn = Vector3.UP; r.nah = 0; r.boden_id = 0; r.san = 0; r.st_f = 0.0; r.aus = 0.0; r.vl = 0.0; r.vs = 0.0; r.slip = 0.0
	_achsen()

## sofort auf Tempo bringen (Tests, Missionen)
func anschieben(v: float) -> void: _dv += -global_basis.z * v; for r in raeder: r.w = v / r.R

# --- Eingaben ---------------------------------------------------------------------------------------------------------
func _controls(dt: float) -> void:
	var gas := 0.0; var br := 0.0; var lr := 0.0; var hb := 0.0; var horn := false
	if not drive.is_empty(): gas = drive.get("gas", 0.0); br = maxf(drive.get("bremse", 0.0), drive.get("vorn", 0.0)); lr = drive.get("lenk", 0.0); hb = maxf(drive.get("hand", 0.0), drive.get("kupplung", 0.0)); horn = drive.get("hupe", false)
	elif input_enabled and not abgestiegen and not get_meta(&"foto", false) and InputMap.has_action(&"gas"):
		gas = Input.get_action_strength(&"gas"); br = Input.get_action_strength(&"bremse"); lr = (Input.get_action_strength(&"rechts") - Input.get_action_strength(&"links")) * lenk_mal
		hb = maxf(Input.get_action_strength(&"kupplung"), Input.get_action_strength(&"handbremse")); horn = Input.is_action_pressed(&"hupe")
		if Input.is_action_just_pressed(&"licht"): st.headlight = not st.headlight
		if Input.is_action_just_pressed(&"runter"): blinke(-1)
		if Input.is_action_just_pressed(&"hoch"): blinke(1)
		if Input.is_action_just_pressed(&"reset") and _tick > 30: crash.recover(self); return
	if st.crashed: gas = 0.0; br = 0.0; lr = 0.0; hb = 0.0
	st.horn = horn; _blinken(dt)
	_gas = move_toward(_gas, gas, dt * (12.0 if gas > _gas else 16.0)); _brake = move_toward(_brake, br, dt * (6.0 if br > _brake else 14.0)); _hand = move_toward(_hand, hb, dt * 9.0)
	# Lenkbefehl wie beim Moped: folgt der Taste schnell und ohne Nachschwingen, kurzes Antippen ist fein
	var u := lr
	if absf(lr) > 0.95:
		_halte = _halte + dt if signf(lr) == _halte_r else 0.0
		_halte_r = signf(lr); u = lr * lerpf(ANTIPP, 1.0, clampf(_halte / ANTIPP_T, 0.0, 1.0))
	else: _halte_r = 0.0
	var ww := (L_EIN if absf(u) > 0.02 else L_AUS) - 3.0 * smoothstep(12.0, 22.0, absf(st.speed))
	var e := _in_steer - u; var tmp := (_in_steer_d + ww * e) * dt; var ex := exp(-ww * dt)
	_in_steer_d = (_in_steer_d - ww * tmp) * ex; _in_steer = u + (e + tmp) * ex

## Blinker: Q links, E rechts, noch einmal = aus, beide zusammen = Warnblinker. Nach der Kurve geht er von selbst aus, liegt das Auto auf der Seite, blinkt alles
var _bl := 0; var _bl_weit := false; var _bl_ms := 0
func blinke(r: int) -> void:
	var jetzt := Time.get_ticks_msec(); if _bl == -r and jetzt - _bl_ms < 260: _bl = 2
	else: _bl = 0 if _bl == r or _bl == 2 else r
	_bl_ms = jetzt; _bl_weit = false
func _blinken(_dt: float) -> void:
	if absi(_bl) == 1:
		if _lenk * _bl > 0.13: _bl_weit = true
		elif _bl_weit and _lenk * _bl < 0.035: _bl = 0; _bl_weit = false
	st.blinker = 2 if st.crashed else _bl

# --- Kernschleife -----------------------------------------------------------------------------------------------------
func _takt(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step; var sub := maxi(2, roundi(dt * TEIL4)); var h := dt / sub
	_space = state.get_space_state(); _tick += maxi(1, roundi(dt * 120.0))
	if _tele:
		_tele = false; state.transform = _tele_x; state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; _clear_motion()
	var xf := state.transform; _B = xf.basis.orthonormalized(); _bild_vor()
	var vj := state.linear_velocity; var wj := state.angular_velocity
	if not (vj.is_finite() and wj.is_finite() and xf.origin.is_finite()) or xf.origin.y < -60.0:
		push_warning("Vierrad ausserhalb der Welt - zurueckgesetzt"); crash.recover(self); state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; return
	var hitv := vj - _v_set; vj += _dv; _w = wj + _dw
	_env_t -= dt; if _env_t <= 0.0: _env_t = 0.5; _env()
	crash.contacts(self, state, hitv, dt)
	_controls(dt)
	if _tele: return
	var cw := _B * com; _x = xf.origin + cw; _v = vj + _w.cross(cw - _B * center_of_mass)
	_F = Vector3.ZERO; _T = Vector3.ZERO
	_fahren(dt)
	if not _wegzeug.is_empty(): _vergessen(dt)
	var F0 := _F; var T0 := _T; var iinv := Vector3(1.0 / I.x, 1.0 / I.y, 1.0 / I.z); var im := 1.0 / M; var halb := sub >> 1 if sub > 3 else 99
	_achsen(); _tasten(dt, true)
	var r0 := raeder[0]; var r1 := raeder[1]; var r2 := raeder[2]; var r3 := raeder[3]
	for i in sub:
		if i == halb and (r0.nah > 0 or r1.nah > 0 or r2.nah > 0 or r3.nah > 0): _tasten(dt, false)
		_F = F0; _T = T0
		var f := (r0.s - r1.s) * _stabi.x; r0.st_f = f; r1.st_f = -f; f = (r2.s - r3.s) * _stabi.y; r2.st_f = f; r3.st_f = -f
		# Antrieb: offenes Differential mit etwas Reibung, damit ein freies Rad nicht alles verschenkt
		var td: float = motor.achse(h, (r0.w + r1.w) * 0.5) * 0.5; var sperre := clampf((r0.w - r1.w) * 14.0, -90.0, 90.0)
		_rad(r0, h, td - sperre); _rad(r1, h, td + sperre); _rad(r2, h, 0.0); _rad(r3, h, 0.0)
		_v += Vector3(_F.x * im, _F.y * im - G, _F.z * im) * h; _x += _v * h
		var wl := _w * _B; var tl := _T * _B
		wl += (tl - wl.cross(Vector3(I.x * wl.x, I.y * wl.y, I.z * wl.z))) * iinv * h
		_w = _B * wl; var an := _w.length()
		if an > 25.0: _w *= 25.0 / an; an = 25.0
		if an > 1e-7:
			var rot := Basis(_w / an, an * h); _B = rot * _B
			r0.achse = rot * r0.achse; r1.achse = rot * r1.achse; r2.achse = _B.x; r3.achse = _B.x
	_B = _B.orthonormalized()
	for r in raeder: if r.rb: _gegenstoss(r)
	var org := _x - _B * com
	_v_set = (org + _B * center_of_mass - xf.origin - xf.basis * center_of_mass) / dt
	var b0 := xf.basis.orthonormalized(); var ax := (b0.x.cross(_B.x) + b0.y.cross(_B.y) + b0.z.cross(_B.z)) * 0.5; var sa := ax.length()
	_w_set = ax * ((asin(minf(sa, 1.0)) / sa if sa > 1e-6 else 1.0) / dt)
	_dv = _v + _w.cross(_B * (center_of_mass - com)) - _v_set; _dw = _w - _w_set
	state.linear_velocity = _v_set; state.angular_velocity = _w_set
	_mitteln(); _write_state(dt, Transform3D(_B, org))
	var n := maxi(1, roundi(dt * 120.0)); for k in n: crash.tick(self, dt / n)

## Drehachsen der Raeder in der Welt. Vorn nach Ackermann: das innere Rad schlaegt weiter ein
func _achsen() -> void:
	raeder[2].achse = _B.x; raeder[3].achse = _B.x
	if absf(_lenk) < 1.0e-4: raeder[0].achse = _B.x; raeder[1].achse = _B.x; st.lenk_l = 0.0; st.lenk_r = 0.0; return
	var e := lenk_lr(_lenk, _halb / maxf(_L2 * 2.0, 0.1)); st.lenk_l = e.x; st.lenk_r = e.y
	raeder[0].achse = _B.x * cos(e.x) + _B.z * sin(e.x); raeder[1].achse = _B.x * cos(e.y) + _B.z * sin(e.y)
## Mittlerer Einschlag -> (links, rechts), v = halbe Spur / Radstand
static func lenk_lr(d: float, v := 0.35) -> Vector2: var c := 1.0 / tan(d); return Vector2(atan(1.0 / (c + v)), atan(1.0 / (c - v))) if absf(d) > 1.0e-4 else Vector2.ZERO

## Mittelwerte je Achse in wf/wr: fuer alles, was ein Moped erwartet (Klang, Effekte, Wertung, Verschleiss)
func _mitteln() -> void:
	for k in 2:
		var a := raeder[k * 2]; var b := raeder[k * 2 + 1]; var z := wf if k == 0 else wr; var q := b if b.N > a.N else a
		z.R = a.R; z.trav = a.trav; z.hub = (a.hub + b.hub) * 0.5; z.ax = Vector3.UP; z.J = a.J; z.s0 = a.s0
		z.s = (a.s + b.s) * 0.5; z.sd = (a.sd + b.sd) * 0.5; z.w = (a.w + b.w) * 0.5; z.contact = a.contact or b.contact; z.N = a.N + b.N; z.Nf = a.Nf + b.Nf; z.pen = maxf(a.pen, b.pen); z.ob = maxi(a.ob, b.ob); z.tb = a.tb + b.tb
		z.cp = (a.cp + b.cp) * 0.5 if a.contact and b.contact else q.cp; z.cn = (a.cn + b.cn).normalized() if a.contact and b.contact else q.cn; z.n1 = q.n1; z.surf = q.surf; z.rough = q.rough; z.mu = q.mu; z.vl = q.vl; z.vs = q.vs; z.vel = q.vel
		z.slip = a.slip if absf(a.slip) > absf(b.slip) else b.slip; z.hit = a.hit or b.hit

# --- Strahlen ---------------------------------------------------------------------------------------------------------
## Je Rad: 1 x zum Boden, vorn voraus als Vorposten (die Hinterraeder jeden zweiten Takt), bei Hindernissen der Faecher aus bike.gd, beim Rutschen einer zur Seite
func _tasten(dt: float, first: bool) -> void:
	_scout += 1; var rueck := st.speed < -0.3
	if _B.y.y < 0.40:                                                                # liegt auf der Seite oder dem Dach: jetzt traegt die Karosserie
		for r in raeder: r.hit = false; r.ob = 0; r.nah = 2; r.san = 0
		return
	for i in 4:
		var wh := raeder[i]; var axle := wh.achse
		var hub := _x + _B * (Vector3(wh.hub.x, wh.hub.y + wh.s, wh.hub.z) - com)
		var up := wh.n0 if wh.contact and wh.hit else Vector3.UP
		var dn := axle * axle.dot(up) - up
		if dn.length_squared() < 0.25: dn = -_B.y
		dn = dn.normalized()
		_q.from = hub - dn * 0.18; _q.to = hub + dn * (wh.R + 0.14)
		var r := _space.intersect_ray(_q); var alt := wh.hit
		if not r.is_empty() and _leicht(r.collider, hub): r = _space.intersect_ray(_q)
		wh.hit = not r.is_empty(); wh.ob = 0; wh.rbf0 = 1.0
		if first: wh.nah = maxi(0, wh.nah - 1); wh.san = maxi(0, wh.san - 1)
		if wh.hit and absf((r.normal as Vector3).dot(dn)) < 0.42: wh.hit = false; wh.nah = 5
		if wh.hit:
			var pos: Vector3 = r.position; var n: Vector3 = r.normal; var col: Object = r.collider
			if n.dot(dn) > 0.0: n = -n
			if not alt or absf((pos - wh.p0).dot(wh.n0)) > 0.012: wh.nah = maxi(wh.nah, 4)
			wh.p0 = pos; wh.n0 = n
			if col is RigidBody3D and n.y < 0.7: wh.rb = col; wh.rbf0 = clampf(wh.rb.mass / 90.0, 0.03, 1.0)
			if first:
				wh.boden_t -= dt; var id := col.get_instance_id()
				if id != wh.boden_id or wh.boden_t <= 0.0: wh.boden_id = id; wh.boden_t = 0.1; _surface(wh, col, pos)
				wh.gv = Vector3.ZERO
				if col is RigidBody3D: wh.gv = (col as RigidBody3D).linear_velocity
				elif col is AnimatableBody3D or col.has_meta(&"velocity"): wh.gv = col.get_meta(&"velocity", Vector3.ZERO)
		elif alt: wh.nah = maxi(wh.nah, 4)
		if first:
			var folgt := wh.front == rueck                                               # nachlaufende Achse: jeden zweiten Takt nachsehen, dafuer doppelt so weit
			if wh.nah <= 0 and (not folgt or _scout % 2 == 0) and absf(wh.vl) > 0.05:
				var fw := axle.cross(dn) * (-1.0 if wh.vl < 0.0 else 1.0); _q.from = hub + dn * (wh.R - 0.022); _q.to = _q.from + fw * (wh.R + 0.10 + absf(wh.vl) * dt * (2.6 if folgt else 1.5))
				if not _space.intersect_ray(_q).is_empty(): wh.nah = 5
			_seite(wh, hub, axle, dn, dt)
		if wh.nah > 0 or not wh.hit: _faecher(wh, hub, axle, dn, axle.cross(dn), dt if dt > 0.012 else dt * 2.0)

## Rutscht das Rad quer, sieht es neben sich nach einer Kante: So stolpert er am Bordstein, statt hinaufzuspringen
func _seite(wh: Rad, hub: Vector3, axle: Vector3, dn: Vector3, dt: float) -> void:
	var quer := (_v + _w.cross(hub - _x)).dot(axle)
	if absf(quer) < maxf(0.25, absf(wh.vl) * 0.35) and wh.san <= 0: return            # faehrt er schraeg darauf zu, rollt das Rad hinauf
	var sr := axle * signf(quer); var a := hub + dn * (wh.R - 0.055)
	_q.from = a - sr * 0.05; _q.to = a + sr * (BREIT + 0.03 + absf(quer) * dt * 1.4)
	var r := _space.intersect_ray(_q); if r.is_empty() or _leicht(r.collider, hub): return
	var n: Vector3 = r.normal; if n.dot(sr) > 0.0: n = -n
	if n.dot(sr) > -0.55 or absf(n.dot(dn)) > 0.6 or n.y > 0.75: return                # n.y: das ist die Strasse, nicht die Kante (er liegt schon schraeg)
	wh.sn = n; wh.sp = r.position; wh.san = 3

## Leichtes Zeug (Huetchen, Kisten, Tonnen) schiebt die Karosserie weg, die Raeder steigen nicht daran hoch
func _leicht(o: Object, _hub: Vector3) -> bool:
	if not o is RigidBody3D or (o as RigidBody3D).mass > LEICHT: return false
	if not _wegzeug.has(o): _q.exclude = _q.exclude + [(o as RigidBody3D).get_rid()]
	_wegzeug[o] = 0.6; return true
func _vergessen(dt: float) -> void:
	var weg := false
	for k in _wegzeug.keys():
		if not is_instance_valid(k): _wegzeug.erase(k); weg = true; continue
		_wegzeug[k] -= dt; if _wegzeug[k] <= 0.0: _wegzeug.erase(k); weg = true
	if weg: _q.exclude = [get_rid()] + _wegzeug.keys().map(func(q: RigidBody3D) -> RID: return q.get_rid())

# --- Ein Rad, ein Teilschritt -----------------------------------------------------------------------------------------
func _rad(wh: Rad, h: float, td: float) -> void:
	var axle := wh.achse; var a := _B.y; var s := wh.s; var sd0 := wh.sd; var R := wh.R; var ww := wh.w; var hb := wh.hub; hb.y += s
	var rh := _B * (hb - com); var hub := _x + rh
	var vh := _v + _w.cross(rh) + a * sd0 - wh.gv
	var Nv := Vector3.ZERO; var cpw := Vector3.ZERO; var sum := 0.0; var pen_max := 0.0
	if wh.hit:
		var n0 := wh.n0; var ca := axle.dot(n0); var d := axle * ca - n0; var l := d.length()
		if l > 0.12:
			var c := hub + d * (R / l) - axle * (clampf(ca * 4.0, -1.0, 1.0) * BREIT * 0.8)               # steht er schraeg, traegt die untere Reifenkante
			var pen := (wh.p0 - c).dot(n0)
			if wh.rough > 0.0:
				var u := (hub.x * 0.83 + hub.z * 0.56) * wh.wave; var u2 := (hub.z * 0.83 - hub.x * 0.56) * wh.wave
				pen += wh.rough * (sin(u) + sin(u2 * 1.13 + 1.7) + 0.6 * sin(u * 2.37 + u2 * 0.4))
			if wh.eiert > 0.0: pen += wh.eiert * sin(wh.angle)
			if pen > 0.0:
				pen = minf(pen, 0.10); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT4 * vh.dot(n0)) * wh.rbf0
				if wh.rbf0 < 1.0 and wh.rb: wh.jr -= n0 * f * h
				Nv = n0 * f; cpw = (c + n0 * pen) * f; sum = f; pen_max = pen
	if wh.ob > 0:
		var n := wh.n1; var pen := 0.0; var c := wh.p1
		if wh.ob == 1:
			var d := axle * axle.dot(n) - n; var l := d.length()
			if l > 0.12: d /= l; c = hub + d * (R - wh.rc); pen = wh.rc - (c - wh.p1).dot(n); c -= n * (wh.rc - pen)
		else:
			var e := hub - wh.p1; e -= axle * axle.dot(e); var l := e.length()
			if l > 0.03: n = e / l; pen = R - l
		if pen > 0.0:
			pen = minf(pen, 0.10)
			var vn := vh.dot(n); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT4 * vn) * wh.rbf
			if vn > 0.0: f *= 1.0 - 0.6 * minf(vn * 2.0, 1.0)                    # die Kante gibt den Schlag nicht zurueck
			if wh.rbf < 1.0 and wh.rb: wh.jr -= n * f * h
			Nv += n * f; cpw += c * f; sum += f; pen_max = maxf(pen_max, pen)
	var Fc := Vector3.ZERO; var tx := 0.0; var fxx := 0.0; var fy := 0.0; var N := 0.0; var tb := wh.tb
	wh.contact = sum > 0.0; wh.pen = pen_max
	if sum > 0.0:
		N = Nv.length(); var n := Nv / maxf(N, 0.001)
		if N > 30000.0: Nv *= 30000.0 / N; N = 30000.0
		var cp := cpw / sum; var rc := cp - _x; wh.cp = cp; wh.cn = n
		var t := n.cross(axle).normalized(); var sd := t.cross(n)
		var vc := _v + _w.cross(rc) + a * sd0 - wh.gv
		wh.vel = vc; var vl := vc.dot(t); var vs := vc.dot(sd); wh.vl = vl; wh.vs = vs
		var roll := ww * R; var sx := roll - vl; wh.slip = sx; var tr := absf(roll)
		if _abs and tb > 0.0 and absf(vl) > 1.5 and (wh.front or _hand < 0.05): tb *= clampf(1.0 - (absf(sx / vl) - ABS_AB) * 16.0, 0.25, 1.0)      # Blockierschutz
		var ux := (wh.ux + sx * h) / (1.0 + h * tr / SIG_X); var uy := (wh.uy - vs * h) / (1.0 + h * maxf(tr, absf(vl)) / SIG_Y)
		var kx := ux / (SIG_X * KAPPA4); var ky := uy / (SIG_Y * ALPHA4); var rho := kx * kx + ky * ky
		if rho > 9.0: var c := 3.0 / sqrt(rho); ux *= c; uy *= c; kx *= c; ky *= c; rho = 9.0
		wh.ux = ux; wh.uy = uy; rho = sqrt(rho)
		var lim := wh.mu * wh.aid * minf(N, 9000.0)
		if rho > 1e-6:
			var g := lim * (2.0 / (1.0 + rho * rho) if rho < 1.0 else (RUTSCH4 + (1.0 - RUTSCH4) * exp(-(rho - 1.0) * 0.9)) / rho)
			fxx = g * kx; fy = g * ky
		var dmp := 900.0 * minf(N / 1400.0, 1.5) / (1.0 + tr * 0.8)
		fxx += dmp * sx; fy -= dmp * vs
		var ft := fxx * fxx + fy * fy
		if ft > lim * lim: ft = lim / sqrt(ft); fxx *= ft; fy *= ft
		tx = -fxx * R; var Fs := sd * fy; Fc = Nv + t * fxx + Fs; _T += (rc - rh).cross(Fc)
		if kipp > 0.0: _T -= a.cross(Fs) * (kipp * com0.y)                        # hoher Aufbau: siehe KIPP_X
	else: wh.ux *= 0.98; wh.uy *= 0.98; wh.slip = 0.0; wh.vs *= 0.9
	wh.N = N; wh.Fx = fxx; wh.Fy = fy; wh.Nf += (N - wh.Nf) * h * 30.0
	if wh.san > 0:                                                               # Kante quer neben dem Rad
		var n := wh.sn; var dn := axle * axle.dot(wh.n0) - wh.n0; var c := hub + dn * (R - 0.055) - n * BREIT; var pen := (wh.sp - c).dot(n)
		if pen > 0.0 and pen < 0.25:
			var f := maxf(0.0, 1.0e6 * minf(pen, 0.12) - 7000.0 * vh.dot(n)); var K := n * minf(f, 120000.0); Fc += K; _T += (c - hub).cross(K)
			if absf(wh.vs) > 1.2: _ankl = 0.12
	# Federbein: Feder, Stabilisator, Rollzentrum, Daempfer (implizit), Anschlaggummi
	var x := s * wh.halbk; var fs := wh.pre + wh.k * s * (1.0 + wh.prog * x * x) + wh.st_f - fy * wh.seite * ROLLZ / _halb
	if x > 0.84: var e := (x - 0.84) * wh.trav; fs += 160000.0 * e + 9.0e6 * e * e
	var cd := wh.comp
	if sd0 > 0.0:
		if x > 0.70: cd += 9000.0 * minf((x - 0.70) * 4.0, 1.0)
	else: cd = wh.reb + (3000.0 * minf((x - 0.6) * 3.0, 1.0) if x > 0.6 else 0.0)
	var fa := Fc.dot(a)
	if s <= 0.0 and N <= 0.0 and fs > 0.0 and sd0 <= 0.0: fs = 0.0; cd = 0.0
	var sd1 := (sd0 + (fa - fs) / MU4 * h) / (1.0 + cd / MU4 * h); fs += cd * sd1; s += sd1 * h
	if s < 0.0:
		s = 0.0; sd1 = maxf(sd1, 0.0); fs = minf(fs, maxf(fa, 0.0) if sum > 0.0 else 0.0)
	elif s > wh.trav: s = wh.trav; sd1 = minf(sd1, 0.0); fs = maxf(fs, fa)
	wh.s = s; wh.sd = sd1
	var P := Fc + a * (fs - fa); _F += P; _T += rh.cross(P)
	# Raddrehung
	var J := wh.J; tb += wh.crr * N * R + 0.3; var hard := absf(ww) > 2.5 * tb / J * h
	var ext := td + tx - (signf(ww) * tb if hard else 0.0); var w1 := ww + ext / J * h
	if not hard: w1 = move_toward(w1, 0.0, tb / J * h)
	elif signf(w1) != signf(ww) and wh.tb > 5.0: w1 = 0.0
	w1 = clampf(w1, -260.0, 260.0); wh.w = w1; _T += axle * (J * (w1 - ww) / h)

# --- Fahrer und Fahrhilfe ---------------------------------------------------------------------------------------------
func _fahren(dt: float) -> void:
	var X := _B.x; var fl := Vector3.UP.cross(X); fl = fl.normalized() if fl.length_squared() > 0.01 else -_B.z
	var vf := _v.dot(fl); var v := absf(vf); var A := assist; var da := 0; var links := 0; var rechts := 0; var gn := Vector3.ZERO
	for r in raeder:
		if r.contact:
			r.aus = 0.0; da += 1; if r.cn.y > 0.5: gn += r.cn
		else: r.aus += dt
		if r.aus < 0.03 and r.seite < 0.0: links += 1
		elif r.aus < 0.03: rechts += 1
	var vorn := raeder[0].contact or raeder[1].contact; var hinten := raeder[2].contact or raeder[3].contact; var air := da == 0
	_front_t = 0.0 if vorn else _front_t + dt; _rear_t = 0.0 if hinten else _rear_t + dt; _air_t = _air_t + dt if air else 0.0
	if gn.y > 0.0: ground_n = ground_n.lerp(gn.normalized(), 1.0 - exp(-dt * 20.0)).normalized()
	var phi := asin(clampf(-X.y, -1.0, 1.0)); st.lean = phi if _B.y.y >= 0.0 else signf(phi if phi != 0.0 else 1.0) * (PI - absf(phi)); st.pitch = asin(clampf((-_B.z).dot(ground_n), -1.0, 1.0))
	var q := _w.dot(X); var gier := -_w.y; var rollr := -_w.dot(_B.z)                                    # rollr: + = kippt nach rechts
	_F -= _v * _v.length() * 0.6 * float(p.cda); _ankl = maxf(0.0, _ankl - dt)
	# Zwei Raeder: eine Seite in der Luft
	var zwei := not air and not st.crashed and (links == 0) != (rechts == 0) and absf(phi - asin(clampf(ground_n.dot(_seite_flach(X)), -1.0, 1.0))) > 0.07
	_zwei_jetzt = zwei; zweirad_t = zweirad_t + dt if zwei else 0.0; st.zweirad = zweirad_t > 0.12
	kipp = 0.0 if st.crashed else KIPP_X * smoothstep(KIPP_AB / 3.6, KIPP_BIS / 3.6, _v.length()) * lerpf(1.0, 0.6, clampf((A - 0.6) / 0.4, 0.0, 1.0)) * (1.0 if zwei else smoothstep(KIPP_G0, KIPP_G1, absf(gier) * v / 9.81))
	if zwei: _T += _B.z * rollr * KIPP_ZAEH * lerpf(0.4, 1.0, clampf(A / 0.6, 0.0, 1.0)) * (1.0 if signf(rollr) == signf(phi) else 0.3)
	if st.crashed: for r in raeder: r.tb = 8.0; r.aid = 1.0
	if st.crashed: motor.control(dt, 0.0, 0.0, 0.0, false, false); motor.throttle = 0.0; strom.takt(self, dt); st.throttle = 0.0; st.brake_light = false; st.airborne = false; return
	# Pedale: S bremst, im Stand weiter gehalten faehrt er rueckwaerts. W im Rueckwaertsgang bremst erst
	var gas := _gas * _f_gas; var br := _brake; var g: int = motor.gang
	if g > 0:
		if br > 0.3 and vf > 1.0: _stand = -0.12
		if br > 0.3 and gas < 0.1 and vf < 0.5:
			_stand += dt; if _stand > 0.15 and not air: g = -1; _stand = 0.0
		elif br < 0.1: _stand = 0.0
	else:
		if gas > 0.1 and vf > -0.7: g = 1
		elif br < 0.05 and gas < 0.05 and v < 0.15: _stand += dt; if _stand > 0.8: g = 1; _stand = 0.0
	if g < 0: var x := gas; gas = br; br = x; _stand = 0.0 if gas > 0.05 or v > 0.15 else _stand
	motor.gang = g
	# Bremsen: Hitze laesst sie nach, Handbremse nur hinten
	brems_warm = maxf(0.0, brems_warm - dt * (0.006 + 0.006 * minf(v / 12.0, 1.0)))
	var fade := (1.0 - FADE * smoothstep(0.72, 0.98, brems_warm)) * lerpf(1.0, 0.68, wet); var bv := float(p.bremse_v) * 0.5 * br * fade * _fb_v; var bh := float(p.bremse_h) * 0.5 * br * fade * _fb_h
	if br > 0.05: brems_warm = minf(1.0, brems_warm + (bv * absf(raeder[0].w + raeder[1].w) + bh * absf(raeder[2].w + raeder[3].w)) * dt / 330000.0 * float(p.brems_hitze))
	if gas < 0.03 and br < 0.05 and v < 0.6 and not air: bv = maxf(bv, 130.0); bh = maxf(bh, 90.0)      # im Stand haelt er von selbst, auch am Berg
	elif gas < 0.03 and br < 0.05 and v < 2.5 and not air: bv = maxf(bv, 60.0)                          # losgelassen rollt er sanft aus
	var griff := 1.0; _zw = 0.0
	if _hand > 0.05:
		if gas > 0.25 and v > 2.0 and g > 0: griff = lerpf(1.0, HAND_GAS, _hand); bh = maxf(bh, float(p.hand_n) * 0.10 * _hand)      # Drift: Heck rutscht, die Vorderraeder ziehen
		else: griff = lerpf(1.0, HAND_ZU, _hand); bh = maxf(bh, float(p.hand_n) * 0.45 * _hand)
	for r in raeder: r.tb = bv if r.front else bh; r.aid = 1.0 if r.front else griff
	# Gas: Schlupfhilfe an den Vorderraedern
	var sl := maxf(raeder[0].slip, raeder[1].slip) * g; var hz := 1.0
	if A > 0.15 and vorn: hz = clampf(1.0 - (sl - 0.35 - 0.07 * v) * 0.8, 0.15, 1.0)
	motor.halt += (hz - motor.halt) * (1.0 - exp(-dt * 30.0))
	motor.control(dt, gas if not air else 0.0, 0.0, wf.w, false, false); strom.takt(self, dt); hitze = 0.35 + 0.65 * motor.warm
	st.throttle = _gas; st.brake_f = br; st.brake_r = maxf(br, _hand); st.brake_light = (_brake > 0.05 and g > 0) or (g < 0 and br > 0.05) or motor.reku > 0.5 and v > 4.0 and gas < 0.03
	st.handbremse = _hand; st.rueckwaerts = g < 0
	if air:
		_luft(dt, X, fl, phi, q, gier, rollr); return
	_luft_t = 0.0; _air_ref = atan2(-fl.x, -fl.z); _rein_t += dt
	_lenken4(dt, X, fl, vf, gier, phi, rollr, vorn, hinten)
func _seite_flach(X: Vector3) -> Vector3: var y := Vector3(X.x, 0.0, X.z); return y.normalized() if y.length_squared() > 0.001 else Vector3.RIGHT

## Radeinschlag aus dem Lenkbefehl
func _lenken4(dt: float, X: Vector3, fl: Vector3, vf: float, gier: float, phi: float, _rollr: float, vorn: bool, hinten: bool) -> void:
	var v := absf(vf); var A := assist; var L := _L2 * 2.0; var u := _in_steer; var rw := signf(vf) if v > 0.4 else (-1.0 if motor.gang < 0 else 1.0)
	var quer := _v.dot(_seite_flach(X)); var mug := minf(raeder[0].mu, raeder[1].mu) * G
	var k := lerpf(KURVE[2], KURVE[1], clampf(A / 0.6, 0.0, 1.0)) if A < 0.6 else lerpf(KURVE[1], KURVE[0], clampf((A - 0.6) / 0.4, 0.0, 1.0))
	if vf < -0.5: k *= lerpf(1.0, 0.55, clampf(A / 0.6, 0.0, 1.0))     # rueckwaerts sanfter, sonst schwingt die Nase herum
	var ay := mug * k; var voll := _r3 * float(p.wendig); var dk := minf(atan(L * ay / maxf(v * v, 0.1)), voll)      # Einschlag fuer die engste Kurve, die die Reifen schaffen
	var d := u * dk
	if v > 3.0:
		var ein := smoothstep(3.0, 7.0, v); var soll := u * minf(ay / v, v * tan(voll) / L) * rw
		var bf := atan2(quer + gier * _L2 * rw, v) if vf > 0.0 else 0.0                                  # wohin die Vorderachse wirklich faehrt
		var w := d + (soll - gier) * GIER_K * lerpf(0.6, 1.25, A) * minf(8.0 / v, 1.0) * rw
		if vf > 0.0:                                                             # je weiter das Heck schon draussen ist, desto weniger dreht er noch hinein
			var al := ALPHA4 * lerpf(1.5, 1.05, clampf(A, 0.0, 1.0)); var dr := clampf(-atan2(quer, v) / DRIFT_MAX, -1.0, 1.0) * A; w = clampf(w, bf - al * (1.0 + minf(dr, 0.0) * 1.3), bf + al * (1.0 - maxf(dr, 0.0) * 1.3))
			if _zwei_jetzt and absf(u) < 0.3: w += phi * FANG * minf(A * 1.7, 1.0)
		d = lerpf(d, w, ein * (1.0 if vf > 0.0 else 0.5))
	if _f_zieht != 0.0: d += _f_zieht * ZIEHEN * voll
	d = clampf(d, -voll, voll); _lenk = move_toward(_lenk, d, dt * lerpf(LENK_V[0], LENK_V[1], smoothstep(5.0, 20.0, v))); _steer = _lenk
	# Schleuderhilfe: nimmt nur Drehung weg, die niemand bestellt hat. Mit Handbremse laesst sie ihn weiter herum
	if A > 0.15 and v > 3.0 and hinten:
		var drift := atan2(quer, v); var frei := lerpf(0.12, DRIFT_MAX * 0.75, _hand); var zuviel := maxf(absf(drift) - frei, 0.0); var hier := minf(A * 1.7, 1.0) * minf(v / 6.0, 1.0)
		if zuviel > 0.0 and signf(gier) != signf(drift): _T += Vector3.UP * (gier * DRIFT_D * hier * minf(zuviel * 5.0, 1.0))      # dreht noch weiter hinaus: auffangen
		if zuviel > 0.0: _T -= Vector3.UP * (signf(drift) * minf(zuviel, 0.6) * DRIFT_K * hier)
	_phi_t = 0.0

## In der Luft: er bleibt ruhig liegen und nimmt die Nase in Flugrichtung, mehr geht mit einem Auto nicht
func _luft(dt: float, X: Vector3, _fl: Vector3, phi: float, q: float, _gier4: float, rollr: float) -> void:
	_luft_t += dt; var A := assist; if _B.y.y < 0.3: return
	var vh := maxf(Vector2(_v.x, _v.z).length(), 0.1); var ziel := clampf(atan2(_v.y, vh) * 0.7, -0.6, 0.35); var nase := asin(clampf(-_B.z.y, -1.0, 1.0))
	if vh > 4.0: _T += X * (I.x * A * clampf((ziel - nase) * 14.0 - q * 5.0, -8.0, 8.0))
	_T += _B.z * (I.z * A * clampf(phi * 8.0 + rollr * 4.0, -6.0, 6.0))
	_lenk = move_toward(_lenk, _in_steer * 0.25, dt * 1.5); _steer = _lenk

# --- Anzeige ----------------------------------------------------------------------------------------------------------
func _write_state(dt: float, xf: Transform3D) -> void:
	st.transform = xf; st.velocity = _v; st.angular = _w; var fl := -_B.z; var boden := wf.contact or wr.contact
	st.speed = _v.dot(fl) if boden else _v.length() * signf(_v.dot(fl) + 0.01)
	_n_lenk = _lenk; st.steer = _lenk; st.lenkrad = _lenk * 14.0; st.clutch = 0.0; st.rpm = motor.rpm(); st.gear = motor.gang; st.engine_on = motor.running and not motor.tot; st.limiter = false; st.load = motor.load_f; st.automatik = true
	st.susp_f = wf.s; st.susp_r = wr.s
	for i in 4:
		var r := raeder[i]; _nd[i] = r.w * dt; r.angle = fposmod(r.angle + r.w * dt, TAU)
		st.hub[i] = r.s - r.s0; st.dreh[i] = r.angle; st.boden[i] = r.contact; st.ort[i] = r.cp; st.quer[i] = r.vs if r.contact else 0.0; st.schlupf[i] = r.slip if r.contact else 0.0; st.last[i] = r.N
	wf.angle = raeder[0].angle; wr.angle = raeder[2].angle; st.wheel_f = wf.angle; st.wheel_r = wr.angle
	st.spin_r = wr.slip if wr.contact else 0.0; st.slip_side = wr.vs if wr.contact else 0.0
	st.contact_f = wf.contact; st.contact_r = wr.contact; st.pos_f = wf.cp; st.pos_r = wr.cp; st.surface_f = wf.surf; st.surface_r = wr.surf
	st.airborne = _air_t > 0.10; st.air_time = _air_t; st.wheelie = false; st.stoppie = false; st.wheelie_art = ""; st.clutch_kick = 0.0; st.shift_hint = 0.0; st.spann = 0.0; st.trick = ""; st.nitro = 0.0
	st.body_x = clampf(_w.y * st.speed / 9.0, -1.0, 1.0); st.body_z = 0.0      # Oberkoerper pendelt nach aussen

func _bild_vor() -> void:
	_p_lenk = _n_lenk; for i in 4: _ph[i] = raeder[i].s - raeder[i].s0; _pd[i] = raeder[i].angle

func _process(dt: float) -> void:
	if not _ready_ok: return
	if remote:
		_net_t.origin += _net_v * dt; global_transform = global_transform.interpolate_with(_net_t, 1.0 - exp(-dt * 14.0)); st.transform = global_transform; _fern(dt)
	else:
		var f := Engine.get_physics_interpolation_fraction(); var l := lerpf(_p_lenk, _n_lenk, f); var e := lenk_lr(l, _halb / maxf(_L2 * 2.0, 0.1)); st.steer = l; st.lenk_l = e.x; st.lenk_r = e.y; st.lenkrad = l * 14.0
		for i in 4: st.hub[i] = lerpf(_ph[i], raeder[i].s - raeder[i].s0, f); st.dreh[i] = _pd[i] + _nd[i] * f
		st.susp_f = (st.hub[0] + st.hub[1]) * 0.5 + raeder[0].s0; st.susp_r = (st.hub[2] + st.hub[3]) * 0.5 + raeder[2].s0; st.wheel_f = st.dreh[0]; st.wheel_r = st.dreh[2]
	if visual and visual.has_method("blinken"): visual.blinken(st.blinker); visual.wischen(wet > 0.3 and st.engine_on and not abgestiegen and not st.crashed)
	for n in [visual, rider, audio, fx]: if n and n.has_method("update_state"): n.update_state(st, dt)
	if not remote and _rumble > 0.01 and Input.get_connected_joypads().size() > 0: Input.start_joy_vibration(0, clampf(_rumble * 0.6, 0.0, 1.0), clampf(_rumble, 0.0, 1.0), 0.08)
	_rumble = move_toward(_rumble, 0.0, dt * 5.0)

# --- Netz -------------------------------------------------------------------------------------------------------------
## Aus dem Netz kommt nur ein gewoehnlicher BikeState (paket.gd). Was dem Vierrad fehlt, wird hier daraus gemacht: Einschlag je Rad, Raddrehung, Wanken in der Kurve
const FERN := ["velocity", "speed", "angular", "lean", "pitch", "steer", "throttle", "brake_f", "brake_r", "rpm", "rpm_max", "gear", "engine_on", "load", "susp_f", "susp_r", "spin_r", "slip_side", "contact_f", "contact_r", "pos_f", "pos_r", "surface_f", "surface_r", "airborne", "crashed", "headlight", "brake_light", "horn", "akku"]
func apply_remote(s: RefCounted) -> void:
	if not remote: set_remote(true)
	if not is_same(s, st): for k: String in FERN: st.set(k, s.get(k))
	if not is_same(s, st): st.tuer_l = s.clutch; st.tuer_r = s.clutch_kick; st.blinker = roundi(float(s.body_z) * 2.0); st.steigt = maxi(0, STEIGT.find(str(s.trick)))
	st.elektro = true; _net_t = s.transform; _net_v = s.velocity
	if global_position.distance_to(_net_t.origin) > 12.0: global_transform = _net_t
## Vier Werte, die es beim Moped nicht gibt, fahren in Feldern mit, die das Auto nicht braucht (paket.gd packe): Tuer links, Tuer rechts, Blinker, steigt gerade aus oder ein
const STEIGT := ["", "superman", "nohander", "tabletop"]
func netz_extra() -> Array:
	var v := visual != null and visual.get("_t_ziel") is Dictionary; var r: Variant = rider; var s := 0
	if is_instance_valid(r) and r.gang == null and not r._stehend and r._auf < 1.0: s = 1 if r._ab else 2
	return [float(visual._t_ziel.l) if v else 0.0, float(visual._t_ziel.r) if v else 0.0, clampf(st.blinker * 0.5, -1.0, 1.0), STEIGT[s]]
## Jemand anderes bewegt das Auto (Aufzug in der Werkstatt): die Raeder rollen weg Meter mit
func rolle(weg: float) -> void:
	_p_lenk = _n_lenk
	for i in 4: raeder[i].angle = fposmod(raeder[i].angle + weg / raeder[i].R, TAU); _pd[i] = raeder[i].angle; _nd[i] = 0.0
## Der Mitspieler steigt aus oder ein: dieselbe Bewegung wie bei ihm. Beim Einsteigen kommt zuerst die Nachricht "nicht mehr zu Fuss" (mitfuss.gd ruft einsteigen_fern), dann der Zustand
var _st_war := 0; var _st_t := 0.0
func einsteigen_fern() -> void:
	if rider == null or rider._puppe: return
	rider.aufsteigen(rider.EinAus.EIN_S); _st_t = 0.6; _st_war = 2
func _steigt_fern(dt: float) -> void:
	if visual and visual.has_method("tuer") and (rider == null or rider._auf >= 1.0): visual.tuer("l", st.tuer_l)
	if visual and visual.has_method("tuer"): visual.tuer("r", st.tuer_r)
	if rider == null or rider._puppe or rider.gang != null: _st_war = st.steigt; return
	_st_t = maxf(0.0, _st_t - dt)
	if st.steigt == 1 and _st_war != 1 and rider._auf >= 1.0 and not rider._stehend: rider.absteigen(rider.EinAus.AUS_S)
	elif _st_war == 2 and st.steigt == 0 and _st_t <= 0.0 and rider._auf < 1.0 and not rider._ab: rider.aufsteigen(0.1)          # bei ihm sitzt er schon
	if st.steigt != 0 or _st_t <= 0.0: _st_war = st.steigt
func _fern(dt: float) -> void:
	_steigt_fern(dt)
	var e := lenk_lr(st.steer, _halb / maxf(_L2 * 2.0, 0.1)); st.lenk_l = e.x; st.lenk_r = e.y; st.lenkrad = st.steer * 14.0; st.rueckwaerts = st.gear < 0
	for i in 4:
		var r := raeder[i]; st.dreh[i] = fposmod(st.dreh[i] + (st.speed + (st.spin_r if i > 1 else 0.0)) / r.R * dt, TAU); st.hub[i] = (st.susp_f if i < 2 else st.susp_r) - r.s0
		st.boden[i] = st.contact_f if i < 2 else st.contact_r; st.quer[i] = st.slip_side if i > 1 else 0.0; st.ort[i] = (st.transform as Transform3D) * Vector3(r.hub.x, 0.0, r.hub.z)
