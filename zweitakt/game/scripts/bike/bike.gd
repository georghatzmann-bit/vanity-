extends RigidBody3D
## Zweirad-Simulation (kein Autocontroller). Ein starrer Koerper mit 6 Freiheitsgraden, dazu je Rad: Federweg, ungefederte
## Masse, Raddrehung und Reifenverformung. Intern 960 Hz (SUB Teilschritte je Physik-Takt), Strahlen mit 480 Hz.
## Jolt kuemmert sich nur um harte Zusammenstoesse des Rahmens (Waende, Autos, lose Teile).
##
## WICHTIGSTE STELLSCHRAUBEN (Rest: data/parts.json -> engine.gd DEF)
##   LEAN_W        wie schnell sich das Moped in die Kurve legt (rad/s, hoeher = nervoeser)
##   LEAN_KP/KD    Haerte/Daempfung der Schraeglagen-Regelung ueber echtes Gegenlenken
##   R_MIN         kleinster Kurvenradius im Schritttempo (m)
##   PULL_IMPULS   Ruck am Lenker beim Druecken von "gewicht_hinten" (Nm), PULL_HALTEN = Dauerzug (waechst mit der Antriebskraft, siehe _pitch_rear)
##   POPP_ZUG/_LEHNEN  Kupplungs-Knall: so stark zieht der Fahrer von selbst am Lenker bzw. rutscht nach hinten (0..1). Nur mit Fahrhilfe, bei assist = 0 aus.
##   AUSHOLEN      mit gezogener Kupplung und Gas verlagert der Fahrer schon etwas Gewicht nach hinten (nur mit Fahrhilfe)
##   HALTEN_T      so lange nach dem Knall hilft er mit dem Gewicht beim Obenbleiben (s, nur mit Fahrhilfe)
##   FANGEN        so hart bremst der Fahrer nach einem Knall die Drehung kurz vor dem Kipppunkt, ab dem Winkel FANG_AB in rad (nur mit Fahrhilfe)
##   VOR           Fahrer schaut so weit voraus (s), wenn ein starker Motor nach dem Knall hochreisst
##   ZUG_MIN       bei schwachen Motoren (_kz unter Motor.GEWICHT_REICHT) bringt der Dauerzug am Lenker unten nur diesen Anteil; ist das Rad oben, zieht er voll
##   GAS_HOCH/_T   voll getunt, nur Gas: so viel hoeher (rad) darf das Vorderrad mit Fahrhilfe steigen, so lange (s). Lenken oder nach vorn lehnen haelt es unten
##   GAS_ZUG       und bei Vollgas haelt er leicht am Lenker dagegen (Nm, nur wenn der Motor das Rad fast allein hebt, mal assist)
##   SOZIUS_ZUG    mit Leonie zieht der Koerperschwung so viel mal staerker (zwei Leute lehnen sich zurueck)
##   LEHNEN_H/V    so weit rutscht der Fahrer nach hinten/vorn (m) -> verschiebt den Schwerpunkt
##   WHEELIE_D     Daempfung der Nickbewegung im Wheelie (Fahrer gleicht aus), waechst mit Game.settings.assist
##   FLIP_MOMENT   Kraft fuer Flips in der Luft (Nm), FLIP_RATE = Ziel-Drehrate (rad/s)
##   BODEN         Haftung trocken/nass, Rollwiderstand, Rauheit je Untergrund
##   FELGE_AB      ab so viel Eindruecken (m) schlaegt der Reifen bis auf die Felge durch: wird hart und federt kaum zurueck (FELGE_WEG = so viel vom Rueckstoss ist weg). Nur harte Landungen
##   ANSCHLAG      Daempfung im letzten Stueck Federweg (Ns/m): Gummipuffer. Beides zusammen: Landung aus 2,5 m sitzt, statt wie ein Gummiball zu springen
##   KT, CT        Reifenfeder/-daempfer radial · KAPPA_P/ALPHA_P Schlupf beim Haftungsmaximum · RUTSCH Resthaftung im Rutschen
##   SCHIEB_V      so schnell (m/s) schiebst du ein liegengebliebenes Moped mit den Fuessen, Gas halten; der Berg wird fast ganz ausgeglichen
##   ZIEHEN        so weit (rad) legt sich das Moped mit ganz verbogenem Lenker von selbst schief (faktor "zieht" = 1)
##   FLATTERN      so weit (rad je m Hoehenschlag) zittert der Lenker bei eierndem Vorderrad
##   WARM/KUEHL    Sekunden, bis der Motor heiss bzw. wieder kuehl ist · KLEMMT = so lange steht er nach einem Kolbenklemmer
##
## NUR LESEN, fuer HUD, Klang und Effekte (alle 0..1, wenn nicht anders gesagt):
##   boost Ladedruck Turbo · abblasen Turbo-Ventil zischt · duese Schub Strahltriebwerk · sprung Huepf-Zylinder feuert · flamme Feuer am Auspuff
##   st.clutch_kick Schlag im Antrieb beim Kupplung-Schnalzen: springt auf 0,12..1 und faellt in 0,4 s linear auf 0. Verschleiss: die steigende Flanke
##     (oder motor.knall_neu > 0, nur einen Takt lang) = ein Schlag auf Kupplung und Kette, Wert = Haerte. motor.kratzt 0..1 = Gang ohne Kupplung reingedrueckt
##   verschleiss   Kind-Knoten fuer Pannen (verschleiss.gd). Er meldet ueber faktoren(f), was kaputt ist; faktoren() ohne Angabe = gerade geltende Werte
##   hitze Motorwaerme (0,6 normal, ab 0,93 gelb, 1,0 klemmt) · klemmer Restzeit in s, bis er wieder laeuft · nitro_fill Vorrat (Nitro, Rakete, Kerosin, Druckluft)

const Motor := preload("res://scripts/bike/engine.gd")
const BikeState := preload("res://scripts/bike/bike_state.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const Crash := preload("res://scripts/bike/crash.gd")

const SUB := 8
const G := 9.81
const MASK := 1 | 2 | 4 | 8                      ## Ebenen Boden, Statisch, Lose Teile, Fahrzeuge
const LEAN_W := 6.4
const LEAN_KP := 46.0
const LEAN_KD := 11.5
const LEAN_MAX := 0.90                           ## 52 Grad
const R_MIN := 2.3
const PULL_IMPULS := 490.0
const PULL_HALTEN := 165.0
const POPP_ZUG := 1.5
const POPP_LEHNEN := 1.0
const AUSHOLEN := 0.95
const HALTEN_T := 2.8
const FANGEN := 340.0
const FANG_AB := 0.60
const VOR := 0.08
const ZUG_MIN := 0.45
const GAS_HOCH := 0.42
const GAS_HOCH_T := 3.6
const GAS_ZUG := 110.0
const SOZIUS_ZUG := 1.5
const KOMBI_T := 0.16                            ## Pad: Gang hoch und runter innerhalb dieser Zeit (s) = Automatik an/aus
const LEHNEN_H := 0.31
const LEHNEN_V := 0.22
const WHEELIE_D := 60.0
const FLIP_MOMENT := 460.0
const FLIP_RATE := 7.8
const KT := 135000.0
const CT := 420.0
const FELGE_AB := 0.020
const FELGE_WEG := 0.90
const ANSCHLAG := 5200.0
const N_MAX := 14000.0                           ## so viel Aufstandskraft zaehlt hoechstens fuer die Haftung (N), an Kanten auch fuer den Stoss
const MU_RAD := 7.5                              ## ungefederte Masse je Rad (kg)
const KAPPA_P := 0.10
const ALPHA_P := 0.115
const SIG_X := 0.12
const SIG_Y := 0.17
const RUTSCH := 0.80
const CAMBER := 0.80
const WARM := 16.0
const KUEHL := 11.0
const KLEMMT := 3.4
const SCHIEB_V := 2.5
const ZIEHEN := 0.08
const FLATTERN := 2.2
const SPRUNG_ZEIT := 0.075                       ## so lange druecken die Huepf-Zylinder (s)
## Untergrund: [Haftung trocken, Haftung nass, Rollwiderstand, Rauheit m, Wellenlaenge m, 1 = Gelaende]
const BODEN := {
	asphalt = [1.0, 0.74, 0.018, 0.0004, 0.9, 0], concrete = [0.98, 0.72, 0.018, 0.0004, 1.1, 0], cobble = [0.86, 0.54, 0.024, 0.0026, 0.23, 0],
	metal = [0.62, 0.30, 0.018, 0.0008, 0.3, 0], gravel = [0.66, 0.60, 0.045, 0.0040, 0.31, 1], dirt = [0.74, 0.52, 0.042, 0.0055, 0.62, 1],
	grass = [0.66, 0.42, 0.060, 0.0070, 0.75, 1], forest = [0.62, 0.46, 0.065, 0.0100, 0.66, 1],
}
const ANG := [16.0, 30.0, 42.0, 53.0, 64.0, 76.0, 88.0, -22.0, -48.0]

class Wheel:
	var front := false
	var R := 0.29; var rc := 0.035
	var hub := Vector3.ZERO                      ## lokal, bei s = 0 (ausgefedert)
	var ax := Vector3.UP                         ## lokale Federachse (einfedern = Rad nach oben)
	var trav := 0.13; var k := 8000.0; var pre := 250.0; var reb := 600.0; var comp := 300.0; var prog := 0.5
	var J := 0.26
	var s := 0.0; var sd := 0.0; var w := 0.0; var angle := 0.0
	var s0 := 0.03
	var tb := 0.0                                ## Bremsmoment
	var contact := false; var cp := Vector3.ZERO; var cn := Vector3.UP; var pen := 0.0
	var hit := false; var p0 := Vector3.ZERO; var n0 := Vector3.UP
	var ob := 0; var p1 := Vector3.ZERO; var n1 := Vector3.UP
	var N := 0.0; var Nf := 600.0; var Fx := 0.0; var Fy := 0.0; var ux := 0.0; var uy := 0.0
	var vl := 0.0; var vs := 0.0; var slip := 0.0
	var surf := "asphalt"; var mu := 1.0; var crr := 0.018; var rough := 0.0; var wave := 6.0; var aid := 1.0
	var eiert := 0.0                             ## Hoehenschlag in m (Plattfuss, krumme Felge)
	var vel := Vector3.ZERO                      ## Geschwindigkeit des Aufstandspunkts
	var gv := Vector3.ZERO                       ## Geschwindigkeit des Untergrunds (fahrende Autos)
	var kt := KT; var haft := 1.0; var haft_off := 1.0; var roll := 1.0      ## aus dem Reifendruck
	var near := false                            ## Hindernis im Umkreis (Kante, Rampe, Wand)
	var rb: RigidBody3D; var rbf := 1.0; var rbf0 := 1.0; var jr := Vector3.ZERO      ## loses Teil vor dem Rad: bekommt den Gegenstoss

var st := BikeState.new()
var remote := false
var cfg := {}
var p := {}                                      ## Fahrzeugwerte aus dem Katalog
var motor := Motor.new()
var crash := Crash.new()
var visual: Node3D; var rider: Node3D; var passenger: Node3D; var audio: Node3D; var fx: Node3D
var verschleiss: Node3D                          ## Pannen und Verschleiss, nur am eigenen Moped (nie bei remote)
var drive := {}                                  ## Fernsteuerung (Tests, Vorfuehrung): {gas, bremse, vorn, lenk, hinten, kupplung, hand, nitro}
var input_enabled := true
var has_passenger := false
var nitro_fill := 1.0                            ## 0..1 Vorrat Nitro/Rakete/Kerosin/Druckluft (Anzeige)
var boost := 0.0; var abblasen := 0.0; var duese := 0.0; var sprung := 0.0; var flamme := 0.0; var hitze := 0.35; var klemmer := 0.0
var spruenge := 0                                ## gezuendete Huepfer (Tests, Statistik)
var wf := Wheel.new(); var wr := Wheel.new()
var M := 153.5
var com := Vector3(0, 0.7, 0.08)                 ## aktueller Schwerpunkt (lokal), wandert mit dem Fahrer
var com0 := Vector3.ZERO
var I := Vector3(30, 17, 15)
var wet := 0.0
var assist := 0.6
var ground_n := Vector3.UP
var _willig := 1.0                               ## S51 = 1, Moped mit tiefem oder weit vorn liegendem Schwerpunkt (Schwalbe) weniger: der Dauerzug am Lenker bringt nicht so viel
var kraft := 0.0                                 ## Motor.hebt() im eingelegten Gang: ab 1 hebt das Vorderrad allein mit Gas
var _kz := 0.0                                   ## dasselbe, wie es der Fahrer am Lenker merkt (Motor.hebt_gefuehlt): entscheidet, ob Gas oder Gas + Gewicht reicht
var pitch_bal := 0.0                             ## Winkel bis zum Kipppunkt im Wheelie (rad), + = noch nicht erreicht
var safe_pos := Vector3.ZERO; var safe_yaw := 0.0

var _B := Basis(); var _x := Vector3.ZERO; var _v := Vector3.ZERO; var _w := Vector3.ZERO
var _dv := Vector3.ZERO; var _dw := Vector3.ZERO; var _v_set := Vector3.ZERO; var _w_set := Vector3.ZERO
var _F := Vector3.ZERO; var _T := Vector3.ZERO
var _steer := 0.0; var _steer_t := 0.0; var _axf := Vector3.RIGHT
var _phi_t := 0.0; var _phi_td := 0.0
var _in_steer := 0.0; var _gas := 0.0; var _brake := 0.0; var _fbrake := 0.0; var _lean_z := 0.0; var _pull := 0.0; var _pull_ready := 1.0; var _held := false
var _clutch := 0.0; var _hand := 0.0; var _nitro := false; var _nitro_f := 0.0
var _front_t := 0.0; var _rear_t := 0.0; var _air_t := 0.0; var _up_t := 0.0; var _stand := 0.0
var _q := PhysicsRayQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D
var _ready_ok := false
var _tele := false; var _tele_x := Transform3D()
var _air_ref := 0.0; var _land_n := Vector3.UP; var _land_t := 9.0; var _land_k := 0
var _crank := 0.0; var _tick := 0; var _hist := []; var _rng := RandomNumberGenerator.new()
var _cos := PackedFloat32Array(); var _sin := PackedFloat32Array()
var _shapes := []; var _rumble := 0.0; var _schub := 0.0; var _whip := 0.0; var _air_ago := 9.0
var _gezogen := false; var _satt := 0.0; var _heiss := 0.6; var _heiss_t := 0.0; var _gewarnt := false; var _pannen := true; var _nitro_alt := false; var _hop := 0.0; var _hop_dreh := 0.0
var _flam_t := 0.0; var _flam_n := 0.0; var _gas_alt := 0.0; var _schalt_alt := false; var _frng := RandomNumberGenerator.new()
var _popp := 0.0; var _popp_t := 0.0; var _gas_hoch := 0.0; var _wart := ""; var _lern_t := 0.0; var _lern_pause := 0.0; var _kann := ""; var _kick_t := 0.0; var _modus_t := 9.0; var _modus_d := 0; var _modus_g := 1; var _still_t := 0.0
var _wh_steht := 0.0; var _modus_pad := false; var _kratz_t := 0.0; var _leer_t := 0.0; var _leer_pause := 0.0
var _fak := {}; var _f_gas := 1.0; var _f_hebel := 1.0; var _fb_v := 1.0; var _fb_h := 1.0; var _f_nass := 1.0; var _f_zieht := 0.0; var _f_schraeg := 0.0; var _liegt := false; var _heiss0 := 0.6      ## siehe faktoren()
var _net_t := Transform3D(); var _net_v := Vector3.ZERO

# --- Aufbau ----------------------------------------------------------------------------------------------------------
func _init() -> void:
	custom_integrator = true; can_sleep = false; contact_monitor = true; max_contacts_reported = 6; continuous_cd = true
	collision_layer = 16; collision_mask = MASK; center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var m := PhysicsMaterial.new(); m.friction = 0.18; m.bounce = 0.0; physics_material_override = m
	wf.front = true; _q.hit_from_inside = false; _q.collision_mask = MASK
	for a in ANG: _cos.append(cos(deg_to_rad(a))); _sin.append(sin(deg_to_rad(a)))

func _ready() -> void:
	_q.exclude = [get_rid()]
	var ev := get_node_or_null("/root/Events")
	if ev: ev.bike_config_changed.connect(func(): if not remote and is_same(_game("player"), self): setup(get_node("/root/Game").config()))

func _game(k: String) -> Variant:
	var g := get_node_or_null("/root/Game"); return g.get(k) if g else null

func setup(c: Dictionary) -> void:
	var new_bike: bool = cfg.get("bike", "") != c.get("bike", "s51") or visual == null
	cfg = c.duplicate(true); p = Motor.params(cfg); motor.setup(cfg, p)
	var L: float = p.radstand; var rake := deg_to_rad(p.lenkkopf)
	wf.ax = Vector3(0, cos(rake), sin(rake)); wr.ax = Vector3(0, 0.985, 0.17).normalized()
	_setup_wheel(wf, p.rad_v, p.fw_v, p.k_v, p.vor_v, p.zug_v, p.druck_v, p.rad_traeg)
	_setup_wheel(wr, p.rad_h, p.fw_h, p.k_h, p.vor_h, p.zug_h, p.druck_h, float(p.rad_traeg) * 1.15)
	wr.rc = 0.037
	wf.kt = KT * float(p.reifen_k_v); wf.haft = p.haft_v; wf.haft_off = p.haft_off_v; wf.roll = p.roll_v
	wr.kt = KT * float(p.reifen_k_h); wr.haft = p.haft_h; wr.haft_off = p.haft_off_h; wr.roll = p.roll_h
	_heiss = Motor.heat(p); _heiss0 = _heiss; _heil(); duese = 0.0; boost = 0.0; flamme = 0.0; klemmer = 0.0; _heiss_t = 0.0; _hop = 0.0
	if new_bike: hitze = 0.35
	_mass_props(true)
	# statische Einfederung mit Fahrer -> Ursprung liegt im Stand genau auf dem Boden
	var m0 := M; var b := L * 0.5 - com0.z
	wf.s0 = _static_sag(wf, m0 * G * b / L); wr.s0 = _static_sag(wr, m0 * G * (L - b) / L)
	wf.hub = Vector3(0, wf.R, -L * 0.5) - wf.ax * wf.s0; wr.hub = Vector3(0, wr.R, L * 0.5) - wr.ax * wr.s0
	wf.s = wf.s0; wr.s = wr.s0
	_build_shapes(); st.rpm_max = p.n_max
	var s: Variant = _game("settings"); if s is Dictionary: assist = s.get("assist", 0.6); motor.auto = s.get("auto_shift", true); motor.echt = s.get("kupplung_echt", false); _pannen = _pannen_an(s)
	motor.hilfe = assist > 0.15
	_attach(new_bike); _ready_ok = true
	if verschleiss: verschleiss.neu()

## VERSCHLEISS. verschleiss.gd ruft das nur, wenn sich etwas aendert (nicht je Takt). Schluessel: verschleiss.gd NEUTRAL; alles heil = auf den Millimeter das Verhalten ohne Verschleiss.
## Ohne Angabe gibt es nur die gerade geltenden Faktoren zurueck.
func faktoren(f := {}) -> Dictionary:
	if f.is_empty() or p.is_empty(): return _fak
	_fak = f
	for a: Array in [[wf, "v"], [wr, "h"]]:
		var wh: Wheel = a[0]; var s: String = a[1]; var g: float = f["grip_" + s]; var d: float = f["daempf_" + s]
		wh.haft = float(p["haft_" + s]) * g; wh.haft_off = float(p["haft_off_" + s]) * g; wh.roll = float(p["roll_" + s]) * float(f["roll_" + s]); wh.kt = KT * float(p["reifen_k_" + s]) * float(f["luft_" + s])
		wh.k = float(p["k_" + s]) * float(f["feder_" + s]); wh.reb = float(p["zug_" + s]) * d; wh.comp = float(p["druck_" + s]) * d; wh.eiert = f["rundlauf_" + s]
	motor.verschleiss(f); _heiss = _heiss0 + float(f.hitze)
	_f_gas = f.gas; _f_hebel = f.hebel; _fb_v = f.bremse_v; _fb_h = f.bremse_h; _f_nass = f.nass; _f_zieht = f.zieht; _f_schraeg = f.schraeg; _liegt = f.antrieb < 0.1 or f.an < 0.5 or f.gas < 0.5
	return _fak
func _heil() -> void: _fak = {}; _f_gas = 1.0; _f_hebel = 1.0; _fb_v = 1.0; _fb_h = 1.0; _f_nass = 1.0; _f_zieht = 0.0; _f_schraeg = 0.0; _liegt = false; wf.eiert = 0.0; wr.eiert = 0.0

func _setup_wheel(wh: Wheel, r: float, tr: float, k: float, pre: float, reb: float, comp: float, j: float) -> void:
	wh.R = r; wh.trav = tr; wh.k = k; wh.pre = pre; wh.reb = reb; wh.comp = comp; wh.J = j; wh.prog = p.prog

func _static_sag(wh: Wheel, load_n: float) -> float:
	var a := 0.0; var b := wh.trav
	for i in 24:
		var m := (a + b) * 0.5
		if _spring(wh, m) * wh.ax.y > load_n * wh.ax.y * wh.ax.y: b = m
		else: a = m
	return (a + b) * 0.5

func _spring(wh: Wheel, s: float) -> float:
	var x := s / wh.trav; var f := wh.pre + wh.k * s * (1.0 + wh.prog * x * x)
	if x > 0.86: var e := (x - 0.86) * wh.trav; f += 90000.0 * e + 2.2e6 * e * e
	return f

## Masse, Schwerpunkt und Traegheit aus Moped + Fahrer + Leonie
func _mass_props(with_rider: bool) -> void:
	var L2: float = float(p.radstand) * 0.5; var mb: float = p.masse; var mr := 75.0 if with_rider else 0.0; var ml := 60.0 if has_passenger and with_rider else 0.0
	M = mb + mr + ml
	var cb := Vector3(0, p.sp_hoehe, L2 - float(p.sp_hinten)); var cr := Vector3(0, p.fahrer_hoehe, L2 - float(p.fahrer_hinten)); var cl := Vector3(0, float(p.fahrer_hoehe) + 0.05, L2 - 0.12)
	com0 = (cb * mb + cr * mr + cl * ml) / M; com = com0
	I = Vector3(p.i_nick, p.i_gier, p.i_roll) * (1.0 if with_rider else 0.55)
	if ml > 0.0:
		var d := cl - (cb * mb + cr * mr) / (mb + mr); var mm := ml * (mb + mr) / M
		I += Vector3(d.y * d.y + d.z * d.z, d.z * d.z, d.y * d.y) * mm + Vector3(6, 2, 5)
	mass = M; center_of_mass = com0; inertia = I

func _build_shapes() -> void:
	for s in _shapes: s.queue_free()
	_shapes.clear(); var L2: float = float(p.radstand) * 0.5
	var add := func(sh: Shape3D, pos: Vector3, rot := Vector3.ZERO) -> CollisionShape3D:
		var c := CollisionShape3D.new(); c.shape = sh; c.position = pos; c.rotation = rot; add_child(c); _shapes.append(c); return c
	var box := BoxShape3D.new(); box.size = Vector3(0.22, 0.34, 0.62); add.call(box, Vector3(0, 0.37, 0.02))                       # 0 Motor/Rahmen
	var sf := SphereShape3D.new(); sf.radius = 0.16; add.call(sf, Vector3(0, float(p.rad_v) + 0.05, -L2 + 0.03))                   # 1 Vorderrad
	var sr := SphereShape3D.new(); sr.radius = 0.16; add.call(sr, Vector3(0, float(p.rad_h) + 0.05, L2 - 0.02))                    # 2 Hinterrad
	var bar := CapsuleShape3D.new(); bar.radius = 0.05; bar.height = 0.68; add.call(bar, Vector3(0, 0.95, -0.28), Vector3(0, 0, PI * 0.5)) # 3 Lenker
	var top := CapsuleShape3D.new(); top.radius = 0.13; top.height = 0.72; add.call(top, Vector3(0, 0.74, 0.30), Vector3(PI * 0.5, 0, 0)) # 4 Tank/Sitz/Heck
	var body := CapsuleShape3D.new(); body.radius = 0.19; body.height = 0.86; add.call(body, Vector3(0, 1.24, 0.14), Vector3(-0.12, 0, 0)) # 5 Fahrer
	crash.rider_shape = 5

func _attach(new_bike: bool) -> void:
	var id: String = cfg.get("bike", "s51")
	var mk := func(path: String) -> Node3D:
		if not ResourceLoader.exists(path): return null
		var s: Variant = load(path)
		if not (s is GDScript and (s as GDScript).can_instantiate()): return null
		var n: Variant = s.new(); if not n is Node3D: return null
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(n); return n
	if visual == null: visual = mk.call("res://scripts/bike/bike_visual.gd")
	if visual and visual.has_method("setup"): visual.setup(id, cfg)
	if visual: _place_visual()
	if rider == null and not get_meta("no_rider", false): rider = mk.call("res://scripts/bike/rider.gd")
	if rider and rider.has_method("setup") and new_bike: rider.setup("fahrer", visual)
	if audio == null and DisplayServer.get_name() != "headless": audio = mk.call("res://scripts/audio/engine_audio.gd")
	if audio and audio.has_method("setup"): audio.setup(id, cfg)
	if fx == null and DisplayServer.get_name() != "headless": fx = mk.call("res://scripts/fx/bike_fx.gd")
	if fx and fx.has_method("setup"): fx.setup(id, cfg)
	if verschleiss == null and not remote: verschleiss = mk.call("res://scripts/bike/verschleiss.gd")
	if has_passenger: set_passenger(true)

## Das Modell steht ausgefedert mit beiden Reifen auf y = 0. Mit Fahrer sackt der Rahmen um s0 ein.
func _place_visual() -> void:
	var L: float = p.radstand
	var yf := -wf.s0 * wf.ax.y; var yr := -wr.s0 * wr.ax.y
	visual.transform = Transform3D(Basis(Vector3.RIGHT, atan2(yf - yr, L)), Vector3(0, (yf + yr) * 0.5, 0))

func set_passenger(on: bool) -> void:
	var was := has_passenger; has_passenger = on
	if on and passenger == null and ResourceLoader.exists("res://scripts/bike/rider.gd"):
		var s: Variant = load("res://scripts/bike/rider.gd")
		if s is GDScript and s.can_instantiate():
			passenger = s.new(); passenger.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(passenger)
			if passenger.has_method("setup"): passenger.setup("leonie", visual)
	elif not on and passenger: passenger.queue_free(); passenger = null
	if _ready_ok and not st.crashed: _mass_props(true)
	if was != on and not remote: _emit("passenger_changed", [on])

func set_input_enabled(b: bool) -> void: input_enabled = b

## Stoss: v = Geschwindigkeitsaenderung in m/s
func add_impulse(v: Vector3) -> void: _dv += v

## Aufrecht an eine Stelle setzen. pos = Boden, yaw = Drehung um Y (0 = nach -Z/Norden)
func teleport(pos: Vector3, yaw: float) -> void:
	var bas := Basis(Vector3.UP, yaw)
	if is_inside_tree() and _ready_ok:                                            # Laengsneigung dem Boden anpassen
		var sp := get_world_3d().direct_space_state; var L2 := float(p.radstand) * 0.5; var hy := []
		if sp:
			for z in [-L2, L2]:
				var o := pos + bas * Vector3(0, 0, z); _q.from = o + Vector3.UP * 1.5; _q.to = o - Vector3.UP * 1.5
				var r := sp.intersect_ray(_q); if not r.is_empty(): hy.append(r.position.y)
		if hy.size() == 2 and absf(hy[0] - hy[1]) < L2 * 1.4: pos.y = (hy[0] + hy[1]) * 0.5; bas = bas * Basis(Vector3.RIGHT, atan2(hy[0] - hy[1], L2 * 2.0))
	_tele_x = Transform3D(bas, pos + Vector3.UP * 0.01); _tele = true
	global_transform = _tele_x; linear_velocity = Vector3.ZERO; angular_velocity = Vector3.ZERO
	st.transform = _tele_x; st.velocity = Vector3.ZERO; st.speed = 0.0; _clear_motion()
	safe_pos = pos; safe_yaw = yaw; _hist.clear()
	if is_inside_tree(): reset_physics_interpolation()

func _clear_motion() -> void:
	_v = Vector3.ZERO; _w = Vector3.ZERO; _dv = Vector3.ZERO; _dw = Vector3.ZERO; _v_set = Vector3.ZERO; _w_set = Vector3.ZERO
	_steer = 0.0; _steer_t = 0.0; _phi_t = 0.0; _phi_td = 0.0; _pull = 0.0; _lean_z = 0.0; _air_t = 0.0; _up_t = 0.0; _whip = 0.0
	for wh: Wheel in [wf, wr]: wh.s = wh.s0; wh.sd = 0.0; wh.w = 0.0; wh.ux = 0.0; wh.uy = 0.0; wh.contact = false; wh.hit = false; wh.ob = 0; wh.N = 0.0; wh.cn = Vector3.UP
	motor.ruhe(); motor.gear = 0 if motor.echt and not motor.auto else 1; motor.running = true; _popp_t = 0.0; _wart = ""; _kick_t = 0.0; motor.bremst = 0.0; motor.lader = 0.0
	klemmer = 0.0; _heiss_t = 0.0; _hop = 0.0; duese = 0.0; _flam_t = 0.0

func reset_upright() -> void: crash.recover(self)

func _emit(sig: String, args := []) -> void:
	var ev := get_node_or_null("/root/Events"); if ev and ev.has_signal(sig): ev.callv("emit_signal", [sig] + args)

# --- Eingaben ---------------------------------------------------------------------------------------------------------
func _controls(dt: float) -> void:
	var gas := 0.0; var br := 0.0; var vb := 0.0; var lr := 0.0; var gz := 0.0; var cl := 0.0; var hb := 0.0; var ni := false; var tr := ""; var horn := false
	if not drive.is_empty():
		gas = drive.get("gas", 0.0); br = drive.get("bremse", 0.0); vb = drive.get("vorn", 0.0); lr = drive.get("lenk", 0.0); gz = drive.get("hinten", 0.0)
		cl = drive.get("kupplung", 0.0); hb = drive.get("hand", 0.0); ni = drive.get("nitro", false); tr = drive.get("trick", ""); horn = drive.get("hupe", false)
	elif input_enabled and InputMap.has_action("gas"):
		gas = Input.get_action_strength("gas"); br = Input.get_action_strength("bremse"); vb = Input.get_action_strength("vorderbremse")
		lr = Input.get_action_strength("rechts") - Input.get_action_strength("links"); gz = Input.get_action_strength("gewicht_hinten") - Input.get_action_strength("gewicht_vorn")
		cl = Input.get_action_strength("kupplung"); hb = Input.get_action_strength("handbremse"); ni = Input.is_action_pressed("nitro"); horn = Input.is_action_pressed("hupe")
		if Input.is_action_pressed("trick1"): tr = "superman"
		elif Input.is_action_pressed("trick2"): tr = "nohander"
		elif Input.is_action_pressed("trick3"): tr = "tabletop"
		if st.airborne and tr == "":                                             # Gamepad: in der Luft sind LB/B frei
			if cl > 0.5: tr = "superman"
			elif vb > 0.5: tr = "nohander"
		_modus_t += dt
		if Input.is_action_just_pressed("hoch"): _gangtaste(1)
		if Input.is_action_just_pressed("runter"): _gangtaste(-1)
		_kratz_hinweis(dt)
		if InputMap.has_action("schaltmodus") and Input.is_action_just_pressed("schaltmodus"): schaltmodus()
		if Input.is_action_just_pressed("licht"): st.headlight = not st.headlight
		if Input.is_action_just_pressed("reset") and _tick > 30: crash.recover(self); return
	if _f_hebel <= 0.0: cl = 0.0                                                 # Kupplungszug gerissen: der Hebel ist tot
	if st.crashed: gas = 0.0; br = 0.0; vb = 0.0; lr = 0.0; gz = 0.0; cl = 1.0; hb = 0.0; ni = false; tr = ""
	st.horn = horn; st.trick = tr if st.airborne or st.wheelie else ""
	# digitale Tasten weich machen, analoge Achsen kaum verzoegern
	_gas = move_toward(_gas, gas, dt * (7.0 if gas > _gas else 16.0))
	_brake = move_toward(_brake, br, dt * (5.5 if br > _brake else 14.0)); _fbrake = move_toward(_fbrake, vb, dt * (4.5 if vb > _fbrake else 14.0))
	var sr := lerpf(7.5, 5.0, clampf(st.speed / 25.0, 0.0, 1.0)) * (1.6 if signf(lr) != signf(_in_steer) or lr == 0.0 else 1.0)
	_in_steer = move_toward(_in_steer, lr, dt * sr)
	_clutch = move_toward(_clutch, cl, dt * 22.0); _hand = move_toward(_hand, hb, dt * 9.0); _nitro = ni
	# Gewicht: Druecken von "hinten" gibt einen Ruck am Lenker, Halten zieht weiter
	var hold := gz > 0.35
	if hold and not _held and _pull_ready >= 0.6: _pull = _pull_ready; _pull_ready = 0.0
	_held = hold
	_pull = maxf(0.0, _pull - dt / 0.42); if not hold: _pull = maxf(0.0, _pull - dt * 5.0); _pull_ready = minf(1.0, _pull_ready + dt * 2.2)
	_popp_t = maxf(0.0, _popp_t - dt); if _gas < 0.3 or gz < -0.3: _popp_t = 0.0
	var mit := _popp * clampf(_popp_t * 2.5, 0.0, 1.0)                            # beim Kupplungs-Knall geht der Koerper von selbst mit
	if motor.gezogen() and _gas > 0.5 and st.speed < 14.0 and st.speed > -0.5 and wf.contact and wr.contact: mit = maxf(mit, AUSHOLEN * clampf(assist / 0.5, 0.0, 1.0))
	elif st.wheelie and motor.seit_knall < HALTEN_T and _gas > 0.6:              # faellt das Rad zu frueh, geht er von selbst wieder etwas zurueck
		mit = maxf(mit, clampf((0.50 - st.pitch) * 2.2 - _w.dot(_B.x) * 0.9, 0.0, 0.8) * clampf(assist / 0.6, 0.0, 1.0) * clampf((HALTEN_T - motor.seit_knall) * 1.5, 0.0, 1.0))
	var gt := maxf(gz, mit) if gz > -0.05 else gz
	var bal := pitch_bal - (_w.dot(_B.x) * _vor() if motor.seit_knall < 1.6 else 0.0)
	if st.wheelie and gt > 0.0: gt = gt * clampf(bal / 0.35, -0.15 - 0.5 * float(motor.seit_knall < 1.6) * assist, 1.0)         # am Kipppunkt streckt der Fahrer die Arme
	_lean_z = move_toward(_lean_z, gt, dt * 6.0)

func _surface(wh: Wheel, col: Object, pos: Vector3) -> void:
	var s := ""
	if col and col.has_meta("surface"): s = str(col.get_meta("surface"))
	if s == "" or not BODEN.has(s):
		s = "asphalt"
		var w: Variant = _game("world")
		if w and w.get("sys") is Dictionary and w.sys.has("ground") and w.sys.ground.has_method("surface"): s = str(w.sys.ground.surface(pos.x, pos.z))
		if not BODEN.has(s): s = "asphalt"
	wh.surf = s; var d: Array = BODEN[s]
	var dry: float = p.grip; var off: float = p.grip_off
	var mu := lerpf(d[0], d[1], wet)
	mu *= off * 1.06 * wh.haft_off if d[5] == 1 else dry * wh.haft * lerpf(1.0, float(p.grip_nass) * _f_nass, wet)
	wh.mu = mu; wh.crr = d[2] * float(p.rollwid) * wh.roll * (1.0 / clampf(off, 0.8, 1.5) if d[5] == 1 else 1.0); wh.rough = d[3]; wh.wave = TAU / float(d[4])

# --- Kernschleife -----------------------------------------------------------------------------------------------------
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if remote or not _ready_ok: return
	var dt := state.step; var h := dt / SUB
	_space = state.get_space_state(); _tick += 1
	if _tele:
		_tele = false; state.transform = _tele_x; state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; _clear_motion()
	var xf := state.transform
	_B = xf.basis.orthonormalized()
	var vj := state.linear_velocity; var wj := state.angular_velocity
	if not (vj.is_finite() and wj.is_finite() and xf.origin.is_finite()) or xf.origin.y < -60.0:
		push_warning("Moped ausserhalb der Welt - zurueckgesetzt"); crash.recover(self); state.linear_velocity = Vector3.ZERO; state.angular_velocity = Vector3.ZERO; return
	var hitv := vj - _v_set                                                   # was Jolt durch Zusammenstoss geaendert hat
	vj += _dv; _w = wj + _dw
	var cj := _B * center_of_mass
	if _tick % 60 == 1: _env()
	crash.contacts(self, state, hitv, dt)
	_controls(dt)
	if _tele: return
	# Fahrer verschiebt den Schwerpunkt
	var fr := 75.0 / M if not st.crashed else 0.0
	var dz := _lean_z * (LEHNEN_H if _lean_z > 0.0 else LEHNEN_V)
	com = com0 + Vector3(-_phi_t * 0.08 * fr, -absf(_lean_z) * 0.05 * fr, dz * fr)
	var cw := _B * com
	_x = xf.origin + cw; _v = vj + _w.cross(cw - cj)
	_F = Vector3.ZERO; _T = Vector3.ZERO
	_assists(dt)
	var F0 := _F; var T0 := _T
	_axf = _B.x.rotated(_B * wf.ax, -_steer)
	var iinv := Vector3(1.0 / I.x, 1.0 / I.y, 1.0 / I.z)
	for i in SUB:
		cw = _B * com
		if i & 1 == 0:
			_probe(wf, _x + _B * (wf.hub + wf.ax * wf.s) - cw, _axf, i == 0)
			_probe(wr, _x + _B * (wr.hub + wr.ax * wr.s) - cw, _B.x, i == 0)
		_F = F0; _T = T0
		_wheel(wf, _axf, cw, h); _wheel(wr, _B.x, cw, h)
		_v += (_F / M + Vector3(0, -G, 0)) * h; _x += _v * h
		# Drehung: Euler-Gleichung mit Traegheit im Koerpersystem
		var wl := _w * _B                                                      # = B^T * w
		var tl := _T * _B
		wl += (tl - wl.cross(Vector3(I.x * wl.x, I.y * wl.y, I.z * wl.z))) * iinv * h
		_w = _B * wl
		var an := _w.length()
		if an > 40.0: _w *= 40.0 / an; an = 40.0
		if an > 1e-7:
			var rot := Basis(_w / an, an * h); _B = rot * _B; _axf = rot * _axf
	_B = _B.orthonormalized()
	for wh: Wheel in [wf, wr]:
		if wh.rb:
			if wh.jr != Vector3.ZERO and is_instance_valid(wh.rb): wh.rb.apply_impulse(wh.jr.limit_length(wh.rb.mass * (_v.length() + 1.0)), wh.p1 - wh.rb.global_position)
			wh.jr = Vector3.ZERO; wh.rb = null
	# Ergebnis als Geschwindigkeit an Jolt geben (genau die Strecke der Teilschritte), Rest merken
	var org := _x - _B * com
	var xj0 := xf.origin + xf.basis * center_of_mass; var xj1 := org + _B * center_of_mass
	_v_set = (xj1 - xj0) / dt
	var b0 := xf.basis.orthonormalized()                                          # kleine Drehung genau: Summe der Achsen-Kreuzprodukte = 2 sin(a) * Achse
	var ax := (b0.x.cross(_B.x) + b0.y.cross(_B.y) + b0.z.cross(_B.z)) * 0.5; var sa := ax.length()
	_w_set = ax * ((asin(minf(sa, 1.0)) / sa if sa > 1e-6 else 1.0) / dt)
	_dv = _v + _w.cross(_B * (center_of_mass - com)) - _v_set; _dw = _w - _w_set
	state.linear_velocity = _v_set; state.angular_velocity = _w_set
	_write_state(dt, Transform3D(_B, org))
	crash.tick(self, dt)

func _env() -> void:
	var s: Variant = _game("state"); var kind := "klar"
	if s is Dictionary: kind = str(s.get("weather", "klar"))
	wet = move_toward(wet, 1.0 if kind in ["regen", "gewitter"] else (0.15 if kind == "nebel" else 0.0), 0.05)
	var c: Variant = _game("settings"); if c is Dictionary and drive.is_empty(): var vorher := motor.echt and not motor.auto; assist = c.get("assist", 0.6); motor.auto = c.get("auto_shift", true); motor.echt = c.get("kupplung_echt", false); _pannen = _pannen_an(c); _echt_an(vorher)
	motor.hilfe = assist > 0.15

## Strahlen im Radfaecher: 1 x zum Boden, 9 x nach vorn/hinten fuer Bordsteine, Rampen und Waende
func _probe(wh: Wheel, hub: Vector3, axle: Vector3, first: bool) -> void:
	var up := wh.cn if wh.contact else Vector3.UP
	var dn := axle * axle.dot(up) - up
	if dn.length_squared() < 0.03: dn = -_B.y
	dn = dn.normalized(); var fw := axle.cross(dn)
	_q.from = hub - dn * 0.22; _q.to = hub + dn * (wh.R + 0.14)
	var r := _space.intersect_ray(_q)
	wh.hit = not r.is_empty(); wh.ob = 0; wh.rbf0 = 1.0
	if wh.hit:
		wh.p0 = r.position; wh.n0 = r.normal
		if wh.n0.dot(dn) > 0.0: wh.n0 = -wh.n0
		if r.collider is RigidBody3D and wh.n0.y < 0.7: wh.rb = r.collider; wh.rbf0 = clampf(wh.rb.mass / 90.0, 0.03, 1.0)
		if first:
			_surface(wh, r.collider, r.position)
			wh.gv = Vector3.ZERO
			if r.collider is RigidBody3D: wh.gv = r.collider.linear_velocity
			elif r.collider is AnimatableBody3D or r.collider.has_meta("velocity"): wh.gv = r.collider.get_meta("velocity", Vector3.ZERO)
	if first: wh.near = false
	elif not wh.near: return                                                       # im ganzen Takt nichts in Reichweite -> Rechenzeit sparen
	var reach := wh.R + 0.012; var far := reach + (absf(wh.vl) * 0.012 + 0.02 if first else 0.0)
	var best := 0.0015
	for i in 9:
		var d := dn * _cos[i] + fw * _sin[i]
		_q.from = hub; _q.to = hub + d * far
		r = _space.intersect_ray(_q)
		if r.is_empty(): continue
		var pos: Vector3 = r.position; var n: Vector3 = r.normal
		if n.dot(d) > 0.0: n = -n
		if wh.hit and absf((pos - wh.p0).dot(wh.n0)) < 0.005 and n.dot(wh.n0) > 0.99: continue
		wh.near = true
		if first and (pos - hub).length_squared() > reach * reach: continue
		var pn := 0.0; var kind := 2; var q1 := pos; var nn := -d
		if n.dot(dn) > -0.62:                                                      # steile Flaeche: wo ist die Oberkante?
			_q.from = pos - n * 0.03 - dn * 0.5; _q.to = pos - n * 0.03 + dn * 0.02
			var t := _space.intersect_ray(_q)
			if not t.is_empty() and (t.position - hub).dot(dn) > 0.0:
				q1 = pos + dn * ((t.position - pos).dot(dn)); var e := hub - q1; e -= axle * axle.dot(e); pn = wh.R - e.length(); nn = e.normalized()
			else:
				kind = 1; nn = n
		else:
			var ds := (axle * axle.dot(n) - n).normalized()
			if ds.dot(d) > 0.965: kind = 1; nn = n
			else: pn = wh.R - (pos - hub).length()
		if kind == 1:
			var c := (axle * axle.dot(nn) - nn)
			if c.length_squared() < 0.02: continue
			pn = wh.rc - (hub + c.normalized() * (wh.R - wh.rc) - pos).dot(nn)
		if pn > best:
			best = pn; wh.ob = kind; wh.p1 = q1; wh.n1 = nn; var o: Object = r.collider
			wh.rbf = 1.0
			if o is RigidBody3D: wh.rb = o; wh.rbf = clampf(wh.rb.mass / 90.0, 0.03, 1.0)

## Harte Landung: Der Reifen ist platt bis auf die Felge. Ab da wird es steif, der Stoss verpufft in Reifen, Felge und Beinen, und zurueck kommt fast nichts.
func _durchschlag(f: float, pen: float, vn: float) -> float:
	var x := pen - FELGE_AB; f += 4.0e5 * x + 1.4e7 * x * x
	return f - 3600.0 * minf(x * 40.0, 1.0) * vn if vn < 0.0 else f * (1.0 - FELGE_WEG * smoothstep(0.0, FELGE_AB * 1.5, x) * minf(vn * 2.0, 1.0))

## Ein Rad, ein Teilschritt: Reifenfeder, Reifenkraefte (Schlupf + Sturz, Reibungskreis), Radaufhaengung, Raddrehung
func _wheel(wh: Wheel, axle: Vector3, cw: Vector3, h: float) -> void:
	var a := _B * wh.ax; var rh := _B * (wh.hub + wh.ax * wh.s) - cw; var hub := _x + rh
	var vh := _v + _w.cross(rh) + a * wh.sd - wh.gv
	var Nv := Vector3.ZERO; var cpw := Vector3.ZERO; var sum := 0.0; var pen_max := 0.0
	if wh.hit:
		var d := axle * axle.dot(wh.n0) - wh.n0; var l := d.length()
		if l > 0.12:
			d /= l; var c := hub + d * (wh.R - wh.rc)
			var pen := wh.rc - (c - wh.p0).dot(wh.n0)
			if wh.rough > 0.0:
				var u := (wh.p0.x * 0.83 + wh.p0.z * 0.56) * wh.wave; var u2 := (wh.p0.z * 0.83 - wh.p0.x * 0.56) * wh.wave
				pen += wh.rough * (sin(u) + sin(u2 * 1.13 + 1.7) + 0.6 * sin(u * 2.37 + u2 * 0.4))
			if wh.eiert > 0.0: pen += wh.eiert * sin(wh.angle)
			if pen > 0.0:
				if wh.rbf0 < 1.0: pen = minf(pen, 0.10)
				var vn := vh.dot(wh.n0); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT * vn) * wh.rbf0
				if pen > FELGE_AB and wh.rbf0 >= 1.0: f = _durchschlag(f, pen, vn)
				if wh.rbf0 < 1.0 and wh.rb: wh.jr -= wh.n0 * f * h
				Nv = wh.n0 * f; cpw = (c - wh.n0 * (wh.rc - pen)) * f; sum = f; pen_max = pen
	if wh.ob > 0:
		var n := wh.n1; var pen := 0.0; var c := wh.p1
		if wh.ob == 1:
			var d := axle * axle.dot(n) - n; var l := d.length()
			if l > 0.12: d /= l; c = hub + d * (wh.R - wh.rc); pen = wh.rc - (c - wh.p1).dot(n); c -= n * (wh.rc - pen)
		else:
			var e := hub - wh.p1; e -= axle * axle.dot(e); var l := e.length()
			if l > 0.03: n = e / l; pen = wh.R - l
		if pen > 0.0:
			pen = minf(pen, 0.10)
			var vn := vh.dot(n); var f := maxf(0.0, wh.kt * pen * (1.0 + pen * 6.0) - CT * vn) * wh.rbf
			if pen > FELGE_AB and vn > 0.0: f *= 1.0 - FELGE_WEG * 0.6 * smoothstep(FELGE_AB, FELGE_AB * 2.5, pen) * minf(vn * 2.0, 1.0)      # Kante: der Schlag bleibt, nur das Hochschnellen wird kleiner
			if wh.rbf < 1.0 and wh.rb: wh.jr -= n * f * h
			Nv += n * f; cpw += c * f; sum += f; pen_max = maxf(pen_max, pen)
	var Fc := Vector3.ZERO; var tx := 0.0
	wh.contact = sum > 0.0; wh.pen = pen_max
	if wh.contact:
		var N := Nv.length(); var n := Nv / maxf(N, 0.001); var mehr := N_MAX if wh.ob > 0 else N_MAX * 5.0
		if N > mehr: Nv *= mehr / N
		N = minf(N, N_MAX); var cp := cpw / sum; var rc := cp - _x
		wh.cp = cp; wh.cn = n; wh.N = N
		var t := n.cross(axle); t = t.normalized(); var sd := t.cross(n)
		var vc := _v + _w.cross(rc) + a * wh.sd - wh.gv
		wh.vel = vc; var vl := vc.dot(t); var vs := vc.dot(sd); wh.vl = vl; wh.vs = vs
		var roll := wh.w * wh.R; var sx := roll - vl; wh.slip = sx
		# Reifenverformung (Relaxationslaenge): haelt auch im Stand am Hang
		var tr := absf(roll)
		wh.ux = (wh.ux + sx * h) / (1.0 + h * tr / SIG_X); wh.uy = (wh.uy - vs * h) / (1.0 + h * tr / SIG_Y)
		var kx := wh.ux / (SIG_X * KAPPA_P); var ky := wh.uy / (SIG_Y * ALPHA_P)
		var rho := sqrt(kx * kx + ky * ky)
		if rho > 4.0: var c := 4.0 / rho; wh.ux *= c; wh.uy *= c; kx *= c; ky *= c
		var mu := wh.mu * wh.aid
		var tl := -axle.dot(n)                                                  # + = Rad neigt sich nach rechts
		ky += CAMBER * tl / maxf(sqrt(1.0 - tl * tl), 0.3) / (2.0 * mu) * clampf(absf(vl) * 0.4, 0.0, 1.0)
		rho = sqrt(kx * kx + ky * ky)
		var fx := 0.0; var fy := 0.0
		if rho > 1e-6:
			var g := 2.0 * rho / (1.0 + rho * rho) if rho < 1.0 else RUTSCH + (1.0 - RUTSCH) * exp(-(rho - 1.0) * 0.9)
			fx = mu * N * g * kx / rho; fy = mu * N * g * ky / rho
		var dmp := 380.0 * minf(N / 700.0, 1.5) / (1.0 + tr * 0.6)               # Daempfung nahe Stillstand
		fx += dmp * sx; fy -= dmp * vs
		var ft := sqrt(fx * fx + fy * fy); var lim := mu * N
		if ft > lim: fx *= lim / ft; fy *= lim / ft
		wh.Fx = fx; wh.Fy = fy; tx = -fx * wh.R
		Fc = Nv + t * fx + sd * fy
		_T += (rc - rh).cross(Fc)                                                # Hebel Aufstandspunkt -> Nabe
		wh.Nf = lerpf(wh.Nf, N, h * 45.0)
	else:
		wh.N = 0.0; wh.Fx = 0.0; wh.Fy = 0.0; wh.ux *= 0.98; wh.uy *= 0.98; wh.slip = 0.0; wh.Nf = lerpf(wh.Nf, 0.0, h * 45.0)
	# Federbein
	var fs := _spring(wh, wh.s) + (wh.comp if wh.sd > 0.0 else wh.reb) * wh.sd
	if wh.sd > 0.0 and wh.s > wh.trav * 0.72: fs += ANSCHLAG * wh.sd * minf((wh.s / wh.trav - 0.72) * 4.0, 1.0)
	elif wh.sd < 0.0 and wh.s > wh.trav * 0.55: fs += ANSCHLAG * 0.3 * wh.sd * minf((wh.s / wh.trav - 0.55) * 3.0, 1.0)      # der Puffer gibt den Schlag nicht zurueck
	if not wh.front: fs += 0.22 * wh.Fx                                          # Kettenzug stellt das Heck auf
	if wh.s <= 0.0 and fs > 0.0 and wh.N <= 0.0: fs = 0.0
	wh.sd += (Fc.dot(a) - fs) / MU_RAD * h
	wh.s += wh.sd * h
	if wh.s < 0.0:                                                              # mehrzeilig lassen: sonst haengt das elif am inneren if
		wh.s = 0.0; wh.sd = maxf(wh.sd, 0.0)
		if Fc == Vector3.ZERO: fs = 0.0
	elif wh.s > wh.trav: wh.s = wh.trav; wh.sd = minf(wh.sd, 0.0); fs = maxf(fs, Fc.dot(a))
	var P := Fc + a * (fs - Fc.dot(a))                                           # quer zur Federachse starr, laengs nur Federkraft
	_F += P; _T += rh.cross(P)
	# Raddrehung: Antrieb, Bremse, Rollwiderstand
	var w0 := wh.w; var tb := wh.tb + wh.crr * wh.N * wh.R + 0.12
	var hard := absf(wh.w) > 2.5 * tb / wh.J * h
	var ext := tx - (signf(wh.w) * tb if hard else 0.0)
	var td := 0.0 if wh.front else motor.step(h, wh.w, ext, wh.J)
	wh.w += (td + ext) / wh.J * h
	if not hard: wh.w = move_toward(wh.w, 0.0, tb / wh.J * h)
	elif signf(wh.w) != signf(w0) and wh.tb > 5.0: wh.w = 0.0
	wh.w = clampf(wh.w, -400.0, 400.0)
	_T += axle * (wh.J * (wh.w - w0) / h)                                        # Gegenmoment: Gas hebt die Nase in der Luft, Bremse senkt sie
	_T += _w.cross(axle * (wh.J * wh.w))                                         # Kreiselmoment

# --- Fahrer, Balance, Assistenz -----------------------------------------------------------------------------------------
func _assists(dt: float) -> void:
	var X := _B.x; var fwd := -_B.z
	var fl := Vector3.UP.cross(X); fl = fl.normalized() if fl.length_squared() > 0.01 else fwd
	var vf := _v.dot(fl); var v := absf(vf); var A := assist
	var front := wf.contact; var rear := wr.contact
	_front_t = 0.0 if front else _front_t + dt; _rear_t = 0.0 if rear else _rear_t + dt
	var air := not front and not rear
	_air_ago = 0.0 if _air_t > 0.3 else _air_ago + dt
	_air_t = _air_t + dt if air else 0.0
	if front or rear: ground_n = ground_n.lerp(((wf.cn if front else Vector3.ZERO) + (wr.cn if rear else Vector3.ZERO)).normalized(), 0.2).normalized()
	wf.aid = 1.0; wr.aid = 1.0
	_boost(dt, fwd, front or rear)
	_waerme(dt); _feuer(dt)
	var drag := 0.6 * float(p.cda) * (0.80 if _lean_z < -0.3 and v > 8.0 else 1.0) * (1.25 if st.trick == "superman" else 1.0) * (1.12 if has_passenger else 1.0)
	if vf > 6.0 and (p.ab_v > 0.0 or p.ab_h > 0.0):                                # Bugspoiler und Heckfluegel druecken die Raeder auf die Strasse
		var stau := 0.6 * vf * vf * (0.4 if air else 1.0); var dv := stau * float(p.ab_v); var dh := stau * float(p.ab_h)
		_F -= _B.y * (dv + dh); _T += X * (dh * (float(p.radstand) * 0.5 + 0.10 - com.z) - dv * (float(p.radstand) * 0.5 - 0.05 + com.z))
	_F -= _v * _v.length() * drag; _T += (_B.y * 0.12).cross(-_v * _v.length() * drag)
	if st.crashed:
		wf.tb = 4.0; wr.tb = 6.0; motor.control(dt, 0.0, 1.0, wr.w, true, true); _steer = move_toward(_steer, 0.55 * signf(X.y), dt * 2.0)
		if _B.y.y > 0.45: _T += Vector3.UP.cross(X).normalized() * (I.z * 6.0 * signf(-X.y))                # ohne Fahrer kippt es weg
		return
	var phi := asin(clampf(-X.y, -1.0, 1.0)); var phid := -(_w.cross(X)).y / maxf(cos(phi), 0.25); var r := -_w.y
	var q := _w.dot(X)
	st.lean = phi; st.pitch = asin(clampf(fwd.dot(ground_n), -1.0, 1.0)); if _B.y.dot(ground_n) < 0.0: st.pitch = signf(st.pitch if st.pitch != 0.0 else 1.0) * PI - st.pitch
	var gas := _gas * _f_gas if klemmer <= 0.0 else 0.0; var bf := _fbrake; var br := _brake
	# Bremse: S bremst beide Raeder, im Stand schieben die Fuesse rueckwaerts
	var back := br > 0.3 and gas < 0.1 and vf < 0.6 and not air
	if back:
		_stand += dt
		if _stand > 0.25: br = 0.0; if vf > -1.7: _F -= fl * M * 1.6 * _brake
	else: _stand = 0.0
	var tb_r := float(p.bremse_h) * br; var tb_f := maxf(float(p.bremse_v) * bf, minf(float(p.bremse_v) * 0.88, 330.0) * br * (clampf(wr.Nf / 230.0, 0.15, 1.0) if A > 0.2 else 1.0))
	if _hand > 0.05:
		wr.aid = lerpf(1.0, 0.36 if gas > 0.25 and v < 4.0 else (0.60 if gas > 0.25 else 0.72), _hand)
		if gas > 0.25:
			if v < 4.0: tb_f = maxf(tb_f, float(p.bremse_v) * 0.55 * _hand)           # Burnout: vorn halten, hinten drehen
		else: tb_r = maxf(tb_r, 420.0 * _hand)
	tb_f *= _fb_v; tb_r *= _fb_h
	if gas < 0.03 and br < 0.05 and bf < 0.05 and (v < 0.5 or (vf < 0.0 and vf > -2.5)) and not air and not back and not (_liegt and _gas > 0.3): tb_r = maxf(tb_r, 60.0); tb_f = maxf(tb_f, 40.0)   # Fuss am Boden
	if _gas < 0.2: _schub_t = 0.0
	if _liegt and _gas > 0.3 and front and rear and v < SCHIEB_V + 0.5 and absf(phi) < 0.4 and br < 0.1:
		_schieben(dt, fl, v); _schub_t += dt; if _schub_t > 1.6: gas = 0.0      # merkt, dass nichts ankommt, und laesst den Motor in Ruhe
	elif gas > 0.4 and front and rear and v < 2.4 and absf(phi) < 0.3 and _hand < 0.1 and _clutch < 0.1 and motor.gear > 0: _F += fl * (150.0 * (1.0 - v / 2.4))      # mit den Fuessen anschieben (Berg!)
	# Wheelie / Stoppie
	pitch_bal = 1.0; _willig = clampf(pow(Motor.bauform(p, com0.y, com0.z), 3.2), 0.45, 1.0); kraft = Motor.hebt(p, motor.nm_peak * motor.gut, motor.gears[motor.gear], M, com0.y, com0.z); _kz = Motor.hebt_gefuehlt(p, kraft, com0.y, com0.z)
	if rear and not air: gas = _pitch_rear(dt, q, fl, gas, tb_r)
	elif _knall_hops(): gas = minf(gas, 0.35)
	if front and not rear:
		var d := (wf.cp - _x).dot(fl); var psi := atan2(d, maxf(_x.y - wf.cp.y, 0.1)) + q * 0.28       # + = noch nicht am Kipppunkt
		_T -= X * ((40.0 + 210.0 * A) * q * clampf(_rear_t * 12.0, 0.0, 1.0))
		if A > 0.15: tb_f *= clampf((psi - 0.20) / 0.30, 0.25 if _lean_z < -0.4 else 0.0, 1.0)
	elif front and rear and A > 0.0: 
		if _lean_z < -0.3 and bf > 0.4 and v > 3.0: _T -= X * 60.0
	# Blockierschutz (je nach Fahrhilfe) - ohne Hilfe blockiert das Vorderrad wirklich
	if A > 0.25:
		if front: tb_f = minf(tb_f, (0.96 * wf.mu * wf.Nf * wf.R + 6.0) * (_fb_v if v > 0.6 else 1.0))      # verschlissene Belaege merkt man auch, wenn die Bremse sonst mehr koennte als der Reifen
		if rear and _hand < 0.1 and bf < 0.05: tb_r = minf(tb_r, (1.02 * wr.mu * wr.Nf * wr.R + 8.0) * (_fb_h if v > 0.6 else 1.0))
	wf.tb = tb_f; wr.tb = tb_r
	# Gas: Schlupfhilfe nur in Schraeglage (verhindert unfaire Highsider), Burnouts bleiben moeglich
	if A > 0.2 and _hand < 0.1 and absf(phi) > 0.22 and wr.slip > 1.2: gas *= clampf(1.0 - (wr.slip - 1.2) * 0.35 * A * absf(phi) * 1.6, 0.25, 1.0)
	motor.kick = _held and not st.wheelie
	var oben := _front_t > 0.04 and (_gezogen or st.pitch > lerpf(0.16, 0.05, smoothstep(0.95, 1.12, _kz)))                  # Vorderrad oben: die Automatik laesst den Gang drin
	motor.control(dt, gas, _clutch, wr.w, air or oben, st.wheelie or air)
	if motor.knall_neu > 0.0: _knall(motor.knall_neu)
	_anlassen(dt); _leerlauf(dt); _lernen(dt)
	st.throttle = _gas; st.brake_f = clampf(tb_f / maxf(1.0, float(p.bremse_v)), 0.0, 1.0); st.brake_r = clampf(tb_r / maxf(1.0, float(p.bremse_h)), 0.0, 1.0)
	st.brake_light = _brake > 0.05 or _fbrake > 0.05
	if air: _air(dt, X, fl, phi, phid, q); return
	_whip = 0.0; _air_ref = atan2(-fl.x, -fl.z)
	_balance(dt, X, fl, vf, phi, phid, r, front, rear)

## Liegengeblieben: absteigen und schieben (Gas halten). Kommt jeden Berg hoch, nur langsam.
var _schritt := 0.0; var _schub_t := 0.0
func _schieben(dt: float, fl: Vector3, v: float) -> void:
	_schritt = fposmod(_schritt + dt * (4.0 + 1.6 * v), TAU)
	_F += fl * (M * (G * clampf(-ground_n.dot(fl), 0.0, 0.35) * 0.94 + 2.6 * maxf(1.0 - v / SCHIEB_V, -0.5) * _gas * (0.72 + 0.28 * sin(_schritt))))

func _vor() -> float: return VOR * smoothstep(0.42, 0.66, kraft)                  # starke Motoren: frueher gegenhalten
## Nach dem Knall huepft das Hinterrad oft kurz (die Feder schnellt zurueck). Das ist noch der Wheelie und kein Sprung: kein Salto, der Fahrer faengt es ab
func _knall_hops() -> bool: return motor.seit_knall < 1.2 and _air_t > 0.0 and _air_t < 0.40
## Kupplung ist geschnalzt: Der Fahrer zieht im selben Moment am Lenker und geht nach hinten (Fahrhilfe). Den Schlag selbst macht der Antrieb.
func _knall(k: float) -> void:
	var a := clampf(assist / 0.5, 0.0, 1.0); _popp = POPP_LEHNEN * a; _popp_t = 1.1 if _lean_z > -0.3 else 0.0
	if _lean_z > -0.3: _pull = maxf(_pull, sqrt(k) * maxf(POPP_ZUG * a, float(_held))); _pull_ready = 0.0
	rumble(0.35 + 0.45 * k)

## Gang-Tasten. Am Pad beide auf einmal (Steuerkreuz: schnell von einer Seite zur anderen) = Automatik/Handschaltung umschalten.
## Auf der Tastatur gilt das nicht: Dort gibt es dafuer eine eigene Taste, und schnell hoch und wieder runter ist normales Schalten.
func _gangtaste(d: int) -> void:
	var pad := _vom_pad("hoch" if d > 0 else "runter")
	if _modus_d == -d and _modus_t < KOMBI_T and pad and _modus_pad: motor.shifting = 0.0; motor.gear = _modus_g; motor.kratzt = 0.0; _modus_d = 0; _kratz_t = 0.0; schaltmodus(); return
	_modus_d = d; _modus_t = 0.0; _modus_g = motor.gear; _modus_pad = pad; motor.shift(d)
	if motor.kratzt >= 1.0: rumble(0.35); _kratz_t = KOMBI_T + 0.02 if pad else 0.001      # am Pad erst abwarten, ob es die Kombination wird
func _kratz_hinweis(dt: float) -> void:
	if _kratz_t <= 0.0: return
	_kratz_t -= dt
	if _kratz_t <= 0.0: _hinweis("gang", 3, "Kupplung ziehen", "Halte [%s], dann geht der Gang rein." % _taste("kupplung"))
## Wird die Aktion gerade am Gamepad gedrueckt?
func _vom_pad(a: String) -> bool:
	for e in InputMap.action_get_events(a):
		for g in 8:
			if e is InputEventJoypadButton and Input.is_joy_button_pressed(g, e.button_index): return true
			if e is InputEventJoypadMotion and Input.get_joy_axis(g, e.axis) * signf(e.axis_value) > 0.4: return true
	return false
## Echte Kupplung wird im Stand eingeschaltet (Menue oder Umschalten auf Hand): Leerlauf rein, sonst ginge der Motor sofort aus
func _echt_an(vorher: bool) -> void:
	if vorher or not motor.echt or motor.auto or motor.gear == 0 or absf(st.speed) > 3.0 / 3.6 or st.airborne: return
	motor.shifting = 0.0; motor.gear = 0; _leer_pause = 0.0
func schaltmodus() -> void:
	var vorher := motor.echt and not motor.auto; motor.auto = not motor.auto; _echt_an(vorher); var s: Variant = _game("settings")
	if s is Dictionary: s.auto_shift = motor.auto; get_node("/root/Game").save_settings()
	if motor.auto and motor.gear == 0: motor.gear = 1
	if motor.auto: _emit("toast", ["Automatik", "Das Moped schaltet für dich. [%s] wechselt zurück." % _taste("schaltmodus"), "info"])
	else: _emit("toast", ["Handschaltung", "[%s] hoch, [%s] runter%s." % [_taste("hoch"), _taste("runter"), ". Zieh dabei [%s]" % _taste("kupplung") if motor.echt else ""], "info"])
## Name der Taste auf dem Geraet, mit dem gerade Gas gegeben wird
func _taste(a: String) -> String:
	var pads := Input.get_connected_joypads(); var pad := pads.size() > 0 and absf(Input.get_joy_axis(pads[0], JOY_AXIS_TRIGGER_RIGHT)) > 0.2
	return Eingabe.label("runter", true) + " + " + Eingabe.label("hoch", true) if pad and a == "schaltmodus" else Eingabe.label(a, pad)
## Lernhinweis, hoechstens n-mal je Spielstand (Zaehler in Game.state.lern)
func _hinweis(id: String, n: int, titel: String, text: String) -> bool:
	var s: Variant = _game("state"); if not s is Dictionary or not crash.mine(self): return false
	if not s.get("lern") is Dictionary: s.lern = {}
	if int(s.lern.get(id, 0)) >= n: return false
	s.lern[id] = int(s.lern.get(id, 0)) + 1; _emit("toast", [titel, text, "info"]); return true

## Abgewuergt (nur echte Kupplung): Kupplung ziehen + Gas = kurzer Tritt auf den Kickstarter. Rollt es schnell genug, springt er auch so an.
func _anlassen(dt: float) -> void:
	if not motor.aus: _kick_t = 0.0; _still_t = 0.0; return
	if _still_t <= 0.0 and crash.mine(self): _emit("toast", ["Abgewürgt!", "Halte [%s] und gib Gas, dann tritt er ihn wieder an." % _taste("kupplung"), "warn"])
	_still_t += dt
	if _kick_t > 0.0:
		_kick_t -= dt
		if _kick_t <= 0.0: motor.antreten()
	elif _still_t > 0.35 and (motor.auto or not motor.echt or (_gas > 0.2 and (motor.gezogen() or motor.gear == 0))): _kick_t = 0.55
	elif motor.clutch_pos < 0.3 and motor.w > motor._idle * 1.1: motor.antreten()

## Gas im Leerlauf und nichts passiert -> sagen, wie der erste Gang reingeht
func _leerlauf(dt: float) -> void:
	_leer_pause = maxf(0.0, _leer_pause - dt)
	_leer_t = _leer_t + dt if motor.gear == 0 and motor.shifting <= 0.0 and _gas > 0.4 and not motor.gezogen() and not motor.aus and not st.airborne else 0.0
	if _leer_t < 0.9 or _leer_pause > 0.0 or not crash.mine(self): return
	_leer_pause = 9.0; _emit("toast", ["Leerlauf", ("Halte [%s] und drücke [%s] für den 1. Gang." % [_taste("kupplung"), _taste("hoch")]) if motor.echt and motor.hebel_da else "Drücke [%s] für den 1. Gang." % _taste("hoch"), "info"])

## Zu schwaches Moped, Gas und Gewicht gehalten, nichts passiert -> Kupplung erklaeren (hoechstens 3-mal, danach nie wieder)
func _lernen(dt: float) -> void:
	_lern_pause = maxf(0.0, _lern_pause - dt)
	if st.wheelie:
		_lern_t = 0.0; var s: Variant = _game("state")
		if st.wheelie_art == "kupplung" and _front_t > 1.0 and _kann != "kupplung" and s is Dictionary and crash.mine(self):
			_kann = "kupplung"
			if not s.get("lern") is Dictionary: s.lern = {}
			s.lern.kupplung = 3
		return
	if _gas > 0.85 and _held and motor.seit_knall > 3.0 and motor.gear > 0 and _kz < Motor.GEWICHT_REICHT and st.speed > -0.5 and st.speed < 12.0 and wr.contact and st.pitch < 0.25: _lern_t += dt
	else: _lern_t = maxf(0.0, _lern_t - dt * 2.0)
	if _lern_t > 1.2 and _lern_pause <= 0.0:
		_lern_t = 0.0; _lern_pause = 25.0; var k := _taste("kupplung"); _hinweis("kupplung", 3, "Zu wenig Kraft", "Halte [%s], gib Gas und lass [%s] los." % [k, k])

## Taste "nitro": Nitro, Rakete, Strahltriebwerk (halten) oder Huepf-Zylinder (tippen). Der Turbo arbeitet von allein.
func _boost(dt: float, fwd: Vector3, boden: bool) -> void:
	var kick := _nitro and not _nitro_alt; _nitro_alt = _nitro
	var alt := boost; boost = motor.lader
	abblasen = move_toward(abblasen, 0.0, dt * 3.2)
	if _gas < _gas_alt - 0.02 and alt > 0.45 and _gas < 0.35 and abblasen < 0.05: abblasen = alt
	sprung = move_toward(sprung, 0.0, dt * 2.6)
	if float(p.sprung_v) > 0.0: _huepfen(dt, kick, boden); return
	var rocket := float(p.rakete_n) > 0.0; var jet := float(p.duese_n) > 0.0; var secs := float(p.rakete_s) if rocket else float(p.duese_s) if jet else float(p.nitro_s)
	var on := _nitro and secs > 0.0 and nitro_fill > 0.0 and not st.crashed and (klemmer <= 0.0 or rocket or jet)
	if on: nitro_fill = maxf(0.0, nitro_fill - dt / secs)
	elif secs > 0.0 and not _nitro: nitro_fill = minf(1.0, nitro_fill + dt / 28.0)
	if jet:                                                                       # Turbine: laeuft langsam hoch und schiebt beim Loslassen noch nach
		duese += ((1.0 if on else 0.0) - duese) * (1.0 - exp(-dt * 2.2 / (float(p.duese_an) if on else 1.1))); if duese < 0.004 and not on: duese = 0.0
		_nitro_f = duese; _F += fwd * float(p.duese_n) * duese * duese
	else:
		_nitro_f = move_toward(_nitro_f, 1.0 if on else 0.0, dt * 5.0)
		if rocket and _nitro_f > 0.0: _F += fwd * float(p.rakete_n) * _nitro_f
	st.nitro = _nitro_f; motor.boost = lerpf(1.0, float(p.nitro_x), _nitro_f)

## Druckluft-Zylinder: ein Drittel Vorrat je Sprung. Nach hinten lehnen = Nase hoch, nach vorn = Heck hoch, Lenken = seitlich versetzen.
func _huepfen(dt: float, kick: bool, boden: bool) -> void:
	if kick and boden and nitro_fill >= 0.32 and _hop <= 0.0 and not st.crashed:
		nitro_fill -= 0.333; _hop = SPRUNG_ZEIT; _hop_dreh = clampf(_lean_z, -1.0, 1.0); sprung = 1.0; spruenge += 1; rumble(0.7)
	elif boden and _hop <= 0.0: nitro_fill = minf(1.0, nitro_fill + dt / 15.0)
	st.nitro = sprung
	if _hop <= 0.0: return
	var k := minf(_hop, dt) / SPRUNG_ZEIT / dt; _hop -= dt; var A: Vector3 = (_B.y * 0.5 + Vector3.UP * 0.5).normalized()
	_F += A * (M * float(p.sprung_v) * k); _T += _B.x * (I.x * (0.75 * _hop_dreh + 0.12) * k)
	var seite := Vector3(-_B.z.z, 0, _B.z.x)                                       # rechts, waagrecht
	_F += seite * (M * 1.6 * _in_steer * k)

## Motorwaerme: nur mageres Gemisch, Fruehzuendung und scharfe Teile zusammen bringen den Kolben zum Klemmen.
## Abschaltbar mit Game.settings.pannen = false oder verschleiss = "aus". Keine Dauerschaeden: nach KLEMMT Sekunden laeuft er wieder.
## klemmen(sek) loest denselben Aussetzer von aussen aus (Verschleiss, Missionen).
static func _pannen_an(s: Dictionary) -> bool: return bool(s.get("pannen", true)) and str(s.get("verschleiss", "locker")) != "aus"
func klemmen(sek := KLEMMT) -> void: _heiss_t = 0.0; klemmer = maxf(klemmer, sek); rumble(0.8)
func _waerme(dt: float) -> void:
	if klemmer > 0.0:
		klemmer -= dt; motor.running = false; motor.bremst = 3.2 * minf(klemmer / KLEMMT, 1.0); hitze = move_toward(hitze, 0.70, dt * 0.09)
		if klemmer <= 0.0: klemmer = 0.0; motor.running = true; motor.bremst = 0.0; _gewarnt = false
		return
	var last := _gas * clampf(motor.w * 9.5492966 / maxf(motor.n_peak, 1.0), 0.25, 1.0) * (1.0 if motor.running else 0.0)
	var ziel := 0.32 + (_heiss - 0.32) * last + 0.04 * _nitro_f * float(p.nitro_x > 1.0) * last + 0.05 * (1.0 - clampf(absf(st.speed) / 6.0, 0.0, 1.0)) * float(motor.running) * float(p.kuehl < 1.2) * (1.0 - last)
	hitze += (ziel - hitze) * (1.0 - exp(-dt / (WARM if ziel > hitze else KUEHL)))
	if not _pannen or _heiss < 1.0: _heiss_t = 0.0; return
	if hitze > 0.93 and not _gewarnt:
		_gewarnt = true; if crash.mine(self): _emit("toast", ["Motor wird heiß", "Geh kurz vom Gas, sonst klemmt der Kolben. Eine fettere Düse hilft.", "warn"])
	elif hitze < 0.80: _gewarnt = false
	_heiss_t = _heiss_t + dt if hitze >= 1.0 else maxf(0.0, _heiss_t - dt * 2.0)
	if _heiss_t > 2.0:
		klemmen()
		if crash.mine(self): _emit("toast", ["Kolbenklemmer!", "Zu heiß gefahren. Lass rollen, gleich läuft er wieder.", "bad"])

## Flammen: beim Gaswegnehmen, Schalten und im Begrenzer knallt unverbranntes Gemisch im Auspuff
func _feuer(dt: float) -> void:
	flamme = maxf(0.0, flamme - dt * (5.0 + 7.0 * (1.0 - flamme)))
	var f: float = p.flammen; var n := motor.w * 9.5492966 / maxf(float(p.n_max), 1.0); var schalt := motor.shifting > 0.0
	if f > 0.0 and motor.running:
		if _gas_alt > 0.55 and _gas <= 0.55 and n > 0.45: _flam_t = 0.35 + 0.9 * n; _flam_n = 0.0
		if schalt and not _schalt_alt and _gas > 0.4 and n > 0.4: _flam_t = maxf(_flam_t, 0.12); _flam_n = 0.0
		if motor.limiter: _flam_t = maxf(_flam_t, 0.06)
		if _nitro_f > 0.3 and float(p.nitro_x) > 1.0: flamme = maxf(flamme, f * (0.55 + 0.25 * _frng.randf()) * _nitro_f)
		if _flam_t > 0.0:
			_flam_t -= dt; _flam_n -= dt
			if _flam_n <= 0.0: _flam_n = _frng.randf_range(0.05, 0.19); flamme = maxf(flamme, minf(1.0, f * _frng.randf_range(0.55, 1.05) * lerpf(0.7, 1.1, n)))
	else: _flam_t = 0.0
	_gas_alt = _gas; _schalt_alt = schalt

## Hinterrad am Boden: Ziehen, Wheelie halten, Ueberschlag
func _pitch_rear(_dt: float, q: float, fl: Vector3, gas: float, _tb: float) -> float:
	var X := _B.x; var d := (_x - wr.cp).dot(fl); var ht := maxf(_x.y - wr.cp.y, 0.05)
	pitch_bal = atan2(d, ht)
	var up := clampf(_front_t * 10.0, 0.0, 1.0)
	var frisch := clampf(1.3 - motor.seit_knall * 1.2, 0.0, 1.0); var nach := clampf(2.2 - motor.seit_knall, 0.0, 1.0)      # Kupplungs-Knall: erst frei hochschwingen, dann am Kipppunkt abfangen
	var lever := clampf((pitch_bal - maxf(q, 0.0) * _vor() * nach) / 0.45, 0.0, 1.0)
	var zwei := lerpf(1.0, SOZIUS_ZUG, smoothstep(1.5, 2.6, st.speed)) if has_passenger else 1.0                               # sie lehnt sich beim Wheelie mit nach hinten
	var reicht := smoothstep(0.56, 0.59, _kz); _satt = maxf(_satt, reicht) if _front_t > 0.0 else 0.0; var wil := lerpf(_willig, 1.0, maxf(nach, reicht * lerpf(1.0, 0.6, smoothstep(0.62, 0.78, _kz))))      # Gas + Gewicht genuegt gerade so (gleiche Grenze wie der Pruefstand): dann muss es auch klappen. Mit Reserve merkt man das traege Moped wieder
	var oben_h := maxf(_satt, float(_wart == "kupplung")); var arm := lerpf(clampf(1.0 - (_front_t - 0.20) * 2.2, 0.0, 1.0), 1.0, maxf(oben_h, nach))      # zu wenig Kraft und ohne Kupplung: nur ein kurzer Huepfer, dann lassen die Arme nach
	if _pull > 0.0: _T += X * (PULL_IMPULS * zwei * wil * arm * _pull * lever * (0.45 + 0.55 * clampf(gas * 1.5, 0.0, 1.0)))
	_schub = lerpf(_schub, maxf(wr.Fx, 0.0), 0.08)                                # geglaettete Antriebskraft: je mehr Druck am Hinterrad, desto mehr bringt das Ziehen
	var halt := maxf(reicht, smoothstep(0.24, 0.42, st.pitch) * oben_h)                                     # nur mit der Kupplung hochgekommen: oben haelt er trotzdem
	if _lean_z > 0.3 and gas > 0.15: _T += X * (minf(PULL_HALTEN * maxf(ZUG_MIN, halt) + 0.45 * maxf(_schub - 300.0, 0.0) * maxf(ZUG_MIN, maxf(halt, nach)), 340.0) * zwei * wil * arm * _lean_z * lever)
	if gas > 0.9 and _lean_z > -0.2 and _lean_z < 0.3 and absf(_in_steer) < 0.3: _T += X * (GAS_ZUG * smoothstep(0.95, 1.12, _kz) * assist * lever * clampf(1.0 - _gas_hoch / GAS_HOCH_T, 0.0, 1.0))
	if _front_t <= 0.0: _gezogen = false; _gas_hoch = 0.0
	elif _held or _lean_z > 0.25 or motor.seit_knall < 1.0: _gezogen = true
	if up <= 0.0: return gas
	if assist > 0.15 and (_lean_z < -0.25 or not _gezogen):                       # starker Motor, aber keiner zieht am Lenker: Vorderrad schwebt nur, statt sich im Dauer-Wheelie festzufahren
		_gas_hoch += _dt                                                             # Motor hebt allein mit Gas: darf erst richtig hoch, dann kommt es sanft runter
		var satt := GAS_HOCH * smoothstep(0.95, 1.12, _kz) * clampf((GAS_HOCH_T - _gas_hoch) / 1.4, 0.0, 1.0) * clampf(2.2 - absf(_in_steer) * 5.0, 0.0, 1.0)
		var hoch := lerpf(0.21 + satt, 0.07, clampf(-_lean_z * 2.5, 0.0, 1.0)) + (1.0 - assist) * 0.22
		gas *= clampf((hoch - st.pitch - q * 0.20) / 0.13, 0.12, 1.0)
	var fa := FANG_AB - (0.11 if has_passenger else 0.0)                          # zu zweit liegt der Kipppunkt tiefer
	var hoch_t := smoothstep(fa, fa + 0.34, st.pitch + maxf(q, 0.0) * 0.14)          # wie nah der Kipppunkt schon ist
	_T -= X * ((WHEELIE_D + 150.0 * assist) * lerpf(1.0, 0.45, frisch * (1.0 - hoch_t)) * q * up)
	if q > 0.0: _T -= X * (FANGEN * (1.5 if has_passenger else 1.0) * assist * nach * hoch_t * q * up)
	if _lean_z < -0.3: _T -= X * (110.0 * -_lean_z * up)
	if _up_t < 0.7 and not _held and _air_ago < 0.8: _T -= X * (320.0 * assist * clampf(0.6 - pitch_bal, 0.0, 0.8))      # nach Spruengen drueckt der Fahrer vorn runter
	if assist > 0.15:
		# Wheelie-Hilfe: kurz vor dem Kipppunkt nimmt der Fahrer von selbst Gas weg. Wer weiter zieht, kippt trotzdem.
		var pre := pitch_bal + 0.10 * frisch - q * lerpf(0.30, 0.20, frisch)
		var wild := float(_held) * smoothstep(0.50, 0.85, kraft)                    # nur starke Motoren reissen sich trotz Hilfe ueber den Kipppunkt
		var lo := 0.42 * wild
		gas *= clampf((pre - 0.05) / 0.16, lo, 1.0)
		if pre < 0.0: _T += X * (maxf(pre * 520.0 * assist, -170.0) * (3.0 if has_passenger else 1.0) * (1.0 - wild))
	return gas

## Schraeglage ueber Gegenlenken: gewuenschte Rollbeschleunigung -> Seitenkraft -> Schraeglaufwinkel -> Lenkeinschlag
func _balance(dt: float, X: Vector3, fl: Vector3, vf: float, phi: float, phid: float, r: float, front: bool, rear: bool) -> void:
	var v := absf(vf); var A := assist; var wend: float = p.wendig; var L: float = p.radstand
	var muf := wf.mu if front else wr.mu; var mug := minf(muf, wr.mu) * 1.0
	var offs := atan2(com.x, com.y)                                              # Fahrer drueckt das Moped unter sich weg
	var lm := LEAN_MAX + float(p.schraeg); var lim := lerpf(lm, minf(lm, atan(mug * 0.86) + 0.035 + float(p.schraeg) * 0.4), clampf(A * 1.6, 0.0, 1.0)) - _f_schraeg
	var phi_v := atan(v * v / (G * R_MIN / wend))
	if not front: phi_v = minf(phi_v, 0.62)
	var target := _in_steer * minf(lim, phi_v)
	var donut := _hand > 0.4 and _gas > 0.25 and v < 6.0 and rear and absf(_in_steer) > 0.2
	if donut: target = _in_steer * 0.42
	elif v < 0.6 and absf(_in_steer) < 0.1: target = -0.075 * clampf(1.0 - v * 1.6, 0.0, 1.0)            # im Stand: links auf dem Fuss
	if _f_zieht != 0.0: target += _f_zieht * ZIEHEN * smoothstep(1.5, 6.0, v)      # verbogen: man muss gegenhalten
	# weicher Sollwert (kritisch gedaempft)
	var wn := LEAN_W * wend * (1.0 if v < 16.0 else 16.0 / (16.0 + (v - 16.0) * 0.45))
	var acc := wn * wn * (target - _phi_t) - 2.0 * wn * _phi_td
	_phi_td += acc * dt; _phi_t += _phi_td * dt
	var want := clampf(acc, -14.0, 14.0) + LEAN_KP * (_phi_t - phi) + LEAN_KD * (_phi_td - phid)          # gewuenschte Rollbeschleunigung
	var hc := maxf((_B * com).y, 0.25); var cphi := maxf(cos(phi), 0.3); var ic := I.z + M * hc * hc / (cphi * cphi) * 0.9
	var ay := G * tan(clampf(phi + offs, -1.2, 1.2)) - ic / (M * hc) * want
	var amax := mug * G
	ay = clampf(ay, -amax, amax)
	var low := 1.0 - smoothstep(1.2, 4.0, v)
	# Lenkung
	if front:
		var b := L * 0.5 - com.z
		var rd := ay / maxf(v, 1.5) * signf(vf if absf(vf) > 0.2 else 1.0)
		var slide := clampf(absf(wr.vs) - 0.8, 0.0, 4.0)
		var fyf := M * ay * b / L + I.y * (5.0 + slide * 2.0) * (rd - r) / L
		var y := clampf(fyf / maxf(wf.mu * wf.Nf, 60.0), -0.93, 0.93)
		var rho := y / (1.0 + sqrt(1.0 - y * y))
		var tl := clampf(-_axf.dot(wf.cn), -0.9, 0.9)
		var ky := rho - CAMBER * tl / sqrt(1.0 - tl * tl) / (2.0 * wf.mu) * clampf(v * 0.4, 0.0, 1.0)
		var fn := ground_n.cross(X); fn = fn.normalized() if fn.length_squared() > 0.01 else fl      # Radspur in der Strassenebene: am Gefaelle zeigt ein schraeges Rad sonst neben die Kurve
		var vc := wf.vel; var bf := atan2(vc.dot(fn.cross(ground_n)), maxf(absf(vc.dot(fn)), 1.0)) * signf(vf)
		var dyn := (bf + clampf(ky, -0.9, 0.9) * ALPHA_P) * cos(phi) * 1.05
		var kin := atan(L * G * tan(_phi_t) * clampf(absf(_in_steer) * 5.0, 0.0, 1.0) / maxf(v * v, 0.8)) if v > 0.8 else _in_steer * 0.6
		if v < 0.8: kin = lerpf(_in_steer * 0.62, kin, v / 0.8)
		_steer_t = lerpf(dyn, clampf(kin, -0.7, 0.7), low)
	else: _steer_t = lerpf(_steer_t, _in_steer * 0.12, dt * 8.0)
	if wf.eiert > 0.0 and front and v > 2.0: _steer_t += wf.eiert * FLATTERN * sin(wf.angle + 0.7) * smoothstep(2.0, 6.0, v)
	_steer_t = clampf(_steer_t, -0.78, 0.78)
	if front and rear and v > 2.5:                                                # Lenkungsdaempfer gegen Pendeln
		_T -= Vector3.UP * clampf(I.y * 6.0 * (ay / v * signf(vf) - r), -110.0, 110.0)
	_steer = move_toward(lerpf(_steer, _steer_t, 1.0 - exp(-dt * 42.0)), _steer_t, dt * 0.6)
	# direktes Rollmoment: Fuss im Stand, Koerpereinsatz beim Fahren, alles im Wheelie
	var no_front := clampf(_front_t * 9.0, 0.0, 1.0); var landing := clampf(1.0 - _up_t * 2.0, 0.0, 1.0)
	var share := maxf(maxf(low, no_front), 0.16 + 0.30 * A + 0.5 * landing)
	var cap := lerpf(90.0 + 170.0 * A, 900.0, maxf(low, maxf(no_front * 0.8, landing * 0.6 * A)))
	if donut: share = 1.0; cap = 900.0
	_T += fl * clampf(ic * want * share, -cap, cap)
	# Gieren: im Wheelie lenkt der Koerper, beim Donut das Hinterrad, im Drift faengt der Fahrer ab
	var up := Vector3.UP
	if donut: _T -= up * clampf(I.y * 9.0 * (_in_steer * 3.6 - r), -260.0, 260.0)
	elif no_front > 0.0 and rear:
		var rw := G * tan(clampf(phi, -0.7, 0.7)) / maxf(v, 2.5) * 1.15 * signf(vf if absf(vf) > 0.3 else 1.0) * maxf(smoothstep(2.0, 5.0, v), absf(_in_steer))      # beim Anfahren geradeaus
		_T -= up * (clampf(I.y * 11.0 * (rw - r), -240.0, 240.0) * no_front)
	elif rear and v > 3.0:
		var beta := atan2(-wr.vs, maxf(v, 0.1))                                                       # Driftwinkel
		var over := absf(beta) - lerpf(1.3, 0.72, A)
		if over > 0.0: _T += up * clampf(signf(beta) * (over * 420.0) + r * 30.0, -320.0, 320.0) * A
	_up_t += dt

## In der Luft: Flips, Whips, Drehungen. Drehimpuls bleibt erhalten, der Fahrer kann nur begrenzt Moment aufbringen.
func _air(dt: float, X: Vector3, fl: Vector3, phi: float, _phid: float, q: float) -> void:
	_up_t = 0.0; var A := assist; var P := clampf(_lean_z * 1.15, -1.0, 1.0)
	if _air_t < 0.05: return
	if _land_k <= 0: _predict(); _land_k = 6
	_land_k -= 1; _land_t -= dt
	if _knall_hops(): P = 0.0; _T -= X * ((60.0 + FANGEN * (1.5 if has_passenger else 1.0) * A * smoothstep(0.15, 0.60, st.pitch + maxf(q, 0.0) * 0.14 + (0.11 if has_passenger else 0.0))) * maxf(q, 0.0))
	P *= 1.0 - 0.8 * minf(sprung * 1.6, 1.0)                                      # Huepfer: erst hoch, dann drehen
	var Tq := 0.0; var fwd := -_B.z
	if absf(P) > 0.25: Tq = clampf(I.x * 7.0 * (P * FLIP_RATE - q), -FLIP_MOMENT, FLIP_MOMENT) if absf(q) < FLIP_RATE or signf(q) != signf(P) else 0.0
	else:
		Tq = -I.x * (0.25 + 0.9 * A) * q
		# Ausrichten zur Landung: Nase folgt der Flugbahn bzw. der Landeflaeche
		var tn := _land_n if _land_t < 0.55 else Vector3.UP
		var tf := tn.cross(X) if _land_t < 0.55 else (_v.normalized() * 0.55 + fl * 0.8)
		tf -= X * X.dot(tf); tf = tf.normalized()
		var e := atan2(tf.dot(_B.y), tf.dot(fwd)) + (0.05 if _land_t < 0.55 else 0.0)
		if absf(e) < 1.75: Tq += I.x * clampf(A * (34.0 * e - 9.0 * q), -30.0 * A - 3.0, 30.0 * A + 3.0)
	_T += X * Tq
	# Rollen/Gieren: X-Achse auf Ziel drehen. Lenken = Whip (Heck schwingt raus), mit Handbremse = volle Drehung
	_whip = move_toward(_whip, _in_steer, dt * 3.4)
	if _hand > 0.4 and absf(_in_steer) > 0.2:
		var r := -_w.y; _T -= Vector3.UP * clampf(I.y * 7.0 * (_in_steer * 7.2 - r), -240.0, 240.0); _air_ref = atan2(-fl.x, -fl.z)
		_T += fl * clampf(I.z * (30.0 * (-phi) - 8.0 * _w.dot(fl)), -220.0, 220.0)
	else:
		var hv := Vector3(_v.x, 0, _v.z)
		if hv.length() > 3.0 and absf(_whip) < 0.05: _air_ref = lerp_angle(_air_ref, atan2(-hv.x, -hv.z), dt * 2.5 * A)
		var yaw := _air_ref - _whip * -0.95 * -1.0                                                       # Whip nach rechts: Nase nach rechts
		var xt := Vector3.RIGHT.rotated(Vector3.UP, yaw); var ft := Vector3.UP.cross(xt); xt = xt.rotated(ft, _whip * 0.95)
		var e := X.cross(xt); if X.dot(xt) < 0.0: e = e.normalized()
		var wp := _w - X * _w.dot(X); var k := 34.0 if absf(_whip) > 0.05 else 16.0 + 16.0 * A
		var al := e * k - wp * (2.0 * sqrt(k) * 0.8)
		if al.length() > 26.0: al = al.normalized() * 26.0
		_T += _B * (Vector3(0.0, I.y, I.z) * (al * _B))
	_steer = move_toward(_steer, _in_steer * 0.55, dt * 5.0)

func _predict() -> void:
	var a := _x; var v := _v; _land_t = 9.0; _land_n = Vector3.UP
	for i in 6:
		var b := a + v * 0.17 + Vector3(0, -G * 0.5 * 0.0289, 0); v.y -= G * 0.17
		_q.from = a; _q.to = b + (b - a).normalized() * 0.6
		var r := _space.intersect_ray(_q)
		if not r.is_empty():
			if r.normal.y > 0.35: _land_n = r.normal
			_land_t = 0.17 * i + 0.17 * clampf((r.position - a).length() / maxf((b - a).length(), 0.1), 0.0, 1.0); return
		a = b

# --- Zustand nach aussen ------------------------------------------------------------------------------------------------
func _write_state(dt: float, xf: Transform3D) -> void:
	st.transform = xf; st.velocity = _v; st.angular = _w
	var fl := -_B.z; st.speed = _v.dot(fl) if wr.contact or wf.contact else _v.length() * signf(_v.dot(fl) + 0.01)
	if st.pitch > 0.5 and wr.contact: st.speed = wr.vl
	st.steer = _steer; st.clutch = motor.clutch_pos; st.rpm = motor.rpm(); st.gear = motor.gear; st.engine_on = motor.running and not motor.aus and not motor.tot; st.limiter = motor.limiter; st.load = clampf(motor.load_f, 0.0, 1.0)
	st.susp_f = wf.s; st.susp_r = wr.s
	wf.angle = fposmod(wf.angle + wf.w * dt, TAU); wr.angle = fposmod(wr.angle + wr.w * dt, TAU); st.wheel_f = wf.angle; st.wheel_r = wr.angle
	st.spin_r = wr.slip if wr.contact else 0.0; st.slip_side = wr.vs if wr.contact else 0.0
	st.contact_f = wf.contact; st.contact_r = wr.contact; st.pos_f = wf.cp; st.pos_r = wr.cp; st.surface_f = wf.surf; st.surface_r = wr.surf
	st.airborne = _air_t > 0.08; st.air_time = _air_t
	var on := wr.contact or _rear_t < 0.12
	# Anfang ab 0,7 m/s. Steht er danach kurz fast still (Kupplungs-Wheelie aus dem Stand), ist es immer noch derselbe Wheelie
	_wh_steht = _wh_steht + dt if _v.length() < 0.15 else 0.0
	st.wheelie = not st.crashed and on and _front_t > 0.10 and st.pitch > (0.09 if st.wheelie else 0.12) and (_v.length() > 0.7 or st.wheelie and _wh_steht < 0.4)
	if st.wheelie and _wart == "": _wart = "kupplung" if motor.seit_knall < 1.3 else "gas"
	elif _front_t <= 0.0 or st.crashed: _wart = ""
	st.wheelie_art = _wart if st.wheelie else ""; st.clutch_kick = motor.knall; st.shift_hint = motor.hinweis(); st.automatik = motor.auto
	st.stoppie = not st.crashed and (wf.contact or _front_t < 0.12) and _rear_t > 0.10 and st.pitch < -0.07 and _v.length() > 0.7
	st.body_x = clampf(_phi_t * 1.3, -1.0, 1.0); st.body_z = _lean_z

func _process(dt: float) -> void:
	if not _ready_ok: return
	if remote:
		var k := 1.0 - exp(-dt * 14.0); _net_t.origin += _net_v * dt
		global_transform = global_transform.interpolate_with(_net_t, k); st.transform = global_transform
	for n in [visual, rider, passenger, audio, fx]: if n and n.has_method("update_state"): n.update_state(st, dt)
	if not remote and _rumble > 0.01 and Input.get_connected_joypads().size() > 0:
		Input.start_joy_vibration(0, clampf(_rumble * 0.6, 0.0, 1.0), clampf(_rumble, 0.0, 1.0), 0.08)
	_rumble = move_toward(_rumble, 0.0, dt * 5.0)

func rumble(a: float) -> void: _rumble = maxf(_rumble, a)

## Netz: fremdes Moped folgt nur Daten
func set_remote(on: bool) -> void:
	if on and verschleiss: verschleiss.queue_free(); verschleiss = null
	remote = on; freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC; freeze = on; collision_layer = 8 if on else 16; collision_mask = 0 if on else MASK
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
func apply_remote(s: RefCounted) -> void:
	if not remote: set_remote(true)
	st = s; _net_t = s.transform; _net_v = s.velocity
	if global_position.distance_to(_net_t.origin) > 12.0: global_transform = _net_t
