extends Node
## KAMERA. follow(bike) · mode: verfolger | nah | tief | seite | lenker | helm | kino | frei · shake(0..1)
##
##   naechste()                     naechste Ansicht aus der Runde (Taste "kamera" kurz; lang gehalten = Blick nach hinten)
##   waehle(name)                   Ansicht direkt waehlen und merken (Tasten F1 bis F7)
##   foto(an)                       Fotomodus: Zeit steht, frei fliegen, Bild nach user://fotos · Signal foto_modus(an), foto_gemacht(pfad)
##   zeitlupe(faktor, sekunden)     weiche Zeitlupe (Game.settings.zeitlupe = false schaltet alle ab, online immer aus)
##   schnitt()                      ohne Nachziehen neu ansetzen (nach Teleport automatisch)
##   vorgaben_heben()               einmalig: alte gespeicherte Werte (viel Wackeln, Stuntkamera) auf die ruhigen Vorgaben setzen
##   cam                            Camera3D (= Game.camera)
## Einstellungen (Game.settings): camera, kamera_ansichten (Runde), kamera_abstand (nah|normal|weit), kamera_mitlegen (0..1), kamera_empf (Maus und Stick), stuntkamera, ruhiger_horizont, fov (aussen), fov_innen (Lenker, Helm), ruhig, shake, motion_blur, zeitlupe, kamera_umkehren
##
## GRUNDSAETZE der Ansichten von aussen (0.2, nach der Rueckmeldung zu 0.1)
## - Die Kamera haengt fest am Anker: dem Punkt, an dem das Moped mit beiden Raedern stehen wuerde. Wheelie, Stoppie, Salto und Federung bewegen den Anker nicht.
## - Drehen (0.2.2, einfach und ruhig): Die Kamera zieht der Fahrtrichtung weich nach, der Blick etwas frueher als der Platz, an dem sie steht. Beides sind Filter ohne Feder: Das Bild dreht nie schneller als das Moped, eilt nie voraus und schwenkt nach der Kurve nie zurueck. (Bis 0.2.1 schaute sie in die Kurve voraus und liess kleine Bewegungen erst stehen: beides riss das Bild mit.)
## - Hoehe: folgt Steigungen ohne Rueckstand, laesst Bordsteine und Schlagloecher aus.
## - Kein Eigenleben: Seite, Abstand und Blick aendern sich nur, wenn der Spieler etwas tut (Wheelie, Stoppie, Tempo) oder eine Wand im Weg ist.
## - Buesche, Schilder, Pfosten und Autos schieben die Kamera nicht weg: Was zu nah vor der Linse steht, wird weggeschnitten (cam.near).
## - Gleiche Bilder bei jeder Bildrate: alle Filter rechnen in kleinen festen Schritten oder mit der geschlossenen Loesung.
const Faeden := preload("res://scripts/core/faeden.gd")
signal foto_modus(an: bool)
signal foto_gemacht(pfad: String)
const MODI := ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]
const NAMEN := {verfolger = "Verfolger", nah = "Nah dran", tief = "Tief am Hinterrad", seite = "Von der Seite", lenker = "Am Lenker", helm = "Helmkamera", kino = "Kino", frei = "Fotomodus"}
## abst Abstand · hoehe ueber dem Boden · ziel Drehpunkt der Kamera · schau Punkt, auf den sie blickt (hoeher = Moped tiefer im Bild) · fov Faktor · gier fester Seitenwinkel (rad, + = rechts)
## vor Blick in die Kurve (0..1) · roll Anteil am Mitlegen · luft Mindesthoehe ueber dem Boden · tempo Abstand dazu bei vollem Tempo
## w = Wheelie: [Abstand dazu, Hoehe dazu, Schwenk zur Seite (rad), Blickpunkt dazu] · s = Stoppie, gleich aufgebaut
const SITZ := {
	verfolger = {abst = 3.95, hoehe = 1.70, ziel = .95, schau = 1.28, fov = .78, gier = 0.0, vor = 1.0, roll = 1.0, luft = .30, tempo = .45, w = [.10, -.52, .42, -.18], s = [.15, .10, .30, .05]},
	nah = {abst = 2.55, hoehe = 1.34, ziel = .85, schau = 1.12, fov = .88, gier = 0.0, vor = .9, roll = 1.0, luft = .30, tempo = .30, w = [.35, -.36, .46, -.12], s = [.35, .10, .32, .05]},
	tief = {abst = 2.45, hoehe = .36, ziel = .58, schau = .66, fov = .86, gier = .62, vor = .35, roll = 1.0, luft = .16, tempo = .30, w = [.20, -.06, .10, .26], s = [.40, .05, .0, .20]},
	seite = {abst = 3.35, hoehe = .90, ziel = .74, schau = .74, fov = .66, gier = -1.42, vor = 0.0, roll = 0.0, luft = .24, tempo = .30, w = [.45, -.10, .0, .20], s = [.45, .0, .0, .20]}}
const Wagen := preload("res://scripts/camera/wagen_sicht.gd")          ## Opel Rocks: weiter weg, eigene Sicht von innen und auf der Haube
const ABSTAND := {nah = .84, normal = 1.0, weit = 1.26}
const WEICH := .32                        ## Sekunden fuer den Uebergang zwischen zwei Ansichten
const FOLGE := 5.6                        ## Drehen: so schnell (1/s) zieht die Kamera nach, weich und ohne Nachpendeln. Verzug in Sekunden = 2 / FOLGE. Weniger = traeger. In der Ecke bis FOLGE_ZU mal so zuegig
const FOLGE_ZU := 1.3
const FOLGE_MAX := .63                    ## rad/s (36 Grad/s): schneller schwenkt sie in einer normalen Ecke nicht, auch wenn das Moped fuer einen Moment doppelt so schnell dreht (27.12.: vorher S51 44, E Ride 67 Grad/s). Dafuer faengt sie frueher an (FOLGE_VOR)
const FOLGE_AB := .22; const FOLGE_MEHR := 3.0      ## rad, 1/s: steht die Nase weiter als FOLGE_AB (13 Grad) vor der Kamera, darf sie je rad darueber um so viel schneller. Das geht gleitend, ohne Sprung: in langen engen Ecken und Kehren ist sie so 0,48 s nach dem Moped da statt 0,77 und hinkt hoechstens 23 statt 30 Grad nach
const FOLGE_VOR := .65                    ## rad: haelt man die Lenktaste, schaut sie bis hierher voraus in die Kurve: so ist die Strasse nach der Ecke frueh im Bild. Nur in langsamen Ecken (voll bis 23, gar nicht mehr ab 36 km/h): in schnellen Kurven wuerde sie sonst schneller schwenken als das Moped und danach zurueckpendeln
const KURVE_BLICK := .07                  ## rad: so weit schaut sie hoechstens in die Kurve hinein, erst nach KURVE_AB Sekunden Halten und ganz langsam
const KURVE_AB := .6
const MITLEGEN := .16                     ## so viel der Schraeglage macht der Horizont mit (Regler auf voll, Standard ist die Haelfte) ...
const ROLL_MAX := .12                     ## ... aber nie mehr als 6,9 Grad
const ZUG := [.070, .34, -.26]            ## Gas laesst die Kamera etwas zurueckfallen, Bremsen holt sie heran: m je m/s2, hoechstens weiter weg, hoechstens naeher. Der Regler „Kamerawackeln“ auf 0 schaltet es ab
const TEMPO_FOV := 12.0                   ## Grad mehr Sichtfeld bei vollem Tempo (90 km/h)
const WHEELIE_SEITE := -1.0               ## immer dieselbe Seite: links, da liegt in Deutschland die freie Gegenspur
const SCHRITT := 1.0 / 240.0
const NACHLAUF := .78                # m: vom Hinterrad bis zur Mitte des Mopeds (.62), dazu etwas Schlupf der Reifen
## Baeume mit tiefen Zweigen: ab dieser Hoehe (m) haengt Laub, je halbem Meter Abstand vom Stamm (ab .5 m; aus den Netzen in assets/models/natur gemessen)
const LAUB := {linde_o = [3.2, 2.8, 3.0, 3.3, 3.5, 3.8, 3.9, 4.1, 4.1, 4.6], ahorn_o = [3.2, 3.1, 3.0, 3.0, 3.3, 3.6, 3.9, 4.4, 4.6, 5.7], linde_b = [2.7, 2.5, 2.7, 2.7, 2.8, 2.8, 3.1, 3.2, 3.7, 4.1, 4.8], ahorn_s = [2.8, 2.8, 3.1, 3.4, 3.7, 4.0], linde_g = [1.7, 1.7, 1.6, 1.6, 1.9, 2.1, 2.1, 2.6], linde_m = [1.4, 1.7, 2.1, 2.6, 2.7, 2.8, 3.7], ahorn_g = [1.8, 1.8, 2.1, 2.2, 2.0, 2.1, 1.7, 1.8], ahorn_m = [1.4, 1.5, 1.8, 2.2, 2.9, 3.9], buche_r = [1.0, 1.0, 1.1, 1.4, 1.2, 1.3, 1.5, 2.3], eiche_f = [1.6, 1.6, 1.6, 1.8, 1.8, 2.1, 2.1, 2.1], birke_1 = [2.7, 3.0, 3.2, 3.3], birke_2 = [2.2, 2.4, 2.6, 2.8], apfel_1 = [1.2, 1.2, 1.4, 1.4, 1.5, 2.2], apfel_2 = [1.3, 1.3, 1.4, 1.5, 2.3, 3.0], apfel_3 = [1.2, 1.1, 1.3, 1.8, 2.3], kirsche_1 = [1.1, 1.3, 1.5, 1.5, 1.7, 2.5, 3.2], kirsche_2 = [1.2, 1.3, 1.5, 2.0, 2.1], fichte_1 = [2.3, 3.1], fichte_2 = [.8, .6, 1.3, 1.1, 1.3, 1.5, 1.4], fichte_3 = [-.2, -.5, -.2, .1], laerche = [2.6, 2.7], jung = [.9, 1.0, 1.6]}
const RAD_H := Vector3(0, .31, .62)       ## Achsen im Rahmen des Mopeds
const RAD_V := Vector3(0, .31, -.62)
var mode := "verfolger": set = _setze_modus
var bike: Node3D; var cam: Camera3D; var _zf: Node = null                      ## Kamera zu Fuss
var _st: Variant; var _r := RandomNumberGenerator.new(); var _t := 0.0; var _neu := true
# Verfolger: Zustand der Filter (Wert, Geschwindigkeit)
var _yaw := 0.0                           ## wo die Kamera steht (Gier um den Anker)
var _yaw_f := 0.0                         ## Fahrtrichtung, leicht geglaettet
var _yaw_z := 0.0                         ## Fahrtrichtung beim letzten Bild
var _yaw_v := 0.0; var _vor := Vector2.ZERO; var _ank := Vector3.INF
var _blick_y := 0.0                       ## wohin sie schaut
var _kurve := Vector2.ZERO                ## Blick in die Kurve (rad)
var _y := 0.0; var _yv := 0.0; var _y_z := 0.0
const HUEPF := .60                        ## Springt der Fahrer selbst (Taste springen), geht das Bild nur den Rest mit: So sieht man den Sprung, und das Bild bleibt ruhig
var _hub := 0.0; var _hub_y := 0.0; var _hub_an := false
var _hang := 0.0; var _hang_s := Vector2.ZERO; var _schlupf := 0.0; var _gier_a := 0.0; var _gier_r := 0.0; var _platz_v := 0.0
var _zug := Vector2.ZERO; var _zug_x := Vector2.ZERO; var _roll := Vector2.ZERO; var _weitw := Vector2.ZERO; var _whe := Vector2.ZERO; var _sto := Vector2.ZERO; var _luftz := Vector2.ZERO; var _wandz := Vector2(1, 0); var _wand_t := 0.0; var _schw_s := WHEELIE_SEITE; var _schw_f := Vector2(1, 0); var _schw_t := 0.0; var _whe_t := 0.0; var _eng := Vector2.ZERO; var _eng_t := 0.0; var _seit := 1.0; var _nah := .06; var _hochz := Vector2.ZERO; var _heb := 0.0; var _wand := 1.0
var _fov := 60.0; var _flach_y := 0.0; var _pos_alt := Vector3.ZERO; var _v := Vector3.ZERO; var _vz := Vector3.ZERO; var _acc := Vector3.ZERO; var _blick := Vector2.ZERO
var _frei := Vector2.ZERO; var _frei_v := Vector2.ZERO; var _frei_t := -1.0; var _stups := 0.0
var _taste_t := -1.0; var _rueck := 0.0; var _rueck_an := false; var _ueb := 0.0; var _ueb_x := Transform3D(); var _ueb_fov := 60.0; var _ueb_kurz := false; var _kick := 0.0; var _kickv := 0.0; var _stunt_t := 0.0; var _stunt_zu := false; var _stunt := ""; var _pit := 0.0; var _pitv := 0.0; var _vorn := true; var _hoch_t := 0.0; var _k_erst := false; var _bu: Array[Array] = []; var _lb: Array[Array] = []; var _bu_p := Vector3.INF; var _auge := Vector3.INF; var _skel: Skeleton3D; var _skel_k := -1; var _rau := 0.0; var _trau := 0.0
var _trauma := 0.0; var _rausch := FastNoiseLite.new(); var _kopf := Vector3.ZERO; var _kopfv := Vector3.ZERO; var _hb := Basis()
var _zl := 1.0; var _zl_ziel := 1.0; var _zl_t := 0.0; var _zl_an := false; var _zl_gut := false
var _k := {}; var _kugel := SphereShape3D.new(); var _q := PhysicsShapeQueryParameters3D.new(); var _rq := PhysicsRayQueryParameters3D.new(); var _aq := PhysicsShapeQueryParameters3D.new(); var _akugel := SphereShape3D.new()
var _foto := false; var _f_pos := Vector3.ZERO; var _f_dreh := Vector3.ZERO; var _f_v := Vector3.ZERO; var _f_fov := 40.0; var _f_fokus := 4.0; var _f_blende := .0; var _f_auto := true; var _f_ui: CanvasLayer; var _f_text: Label; var _f_maus := Input.MOUSE_MODE_VISIBLE; var _f_pause := false; var _f_zeile: Label; var _f_weg := 0.0; var _f_hud := []

func _ready() -> void:
	name = "Kamera"; process_mode = Node.PROCESS_MODE_ALWAYS; process_priority = 60; _r.seed = 7; _rausch.frequency = .9; _rausch.fractal_octaves = 2; _kugel.radius = .20; _q.shape = _kugel; _q.collision_mask = 3; _rq.collision_mask = 3; _aq.shape = _akugel; _akugel.radius = .16
	cam = Camera3D.new(); cam.name = "Auge"; cam.near = .06; cam.far = 7000.0; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; cam.top_level = true; add_child(cam)
	_zf = preload("res://scripts/camera/fuss_kamera.gd").new(); add_child(_zf)
	vorgaben_heben(); mode = str(Game.settings.get("camera", "verfolger"))
	for s in [["crash", _auf_sturz], ["stunt", _auf_stunt]]: Events.connect(s[0], s[1])
	Events.respawned.connect(func() -> void: schnitt())
## Hinten bei einem Freund: dieselben Ansichten, nur um sein Moped herum. fig = die eigene Figur, durch deren Augen man im Helm schaut. mitfahren(null, null) = zurueck
var gast: Node3D = null; var _gast_e := Vector3.ZERO
func mitfahren(b: Node3D, fig: Node3D) -> void:
	_kopf_weg(false); gast = fig; if is_instance_valid(b): follow(b); _kopf_weg(mode == "helm" and fig != null)
func follow(b: Node3D) -> void:
	bike = b; _st = b.get("st"); _neu = true; cam.make_current(); Game.camera = cam; _anmelden()
func _anmelden() -> void: var p := _post(); if p: p.moped = bike
func _sky() -> Node: return Game.world.sys.get("sky") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
func _post() -> Node: var s := _sky(); return s.get("post") if s else null
func schnitt() -> void: _neu = true; _ueb = 0.0; if _zf: _zf.schnitt()
## Einmalig nach dem Umstieg von 0.1: gespeichertes starkes Wackeln und die Stuntkamera waren die alten Vorgaben und machen das Bild unruhig. Danach gilt wieder, was der Spieler einstellt
static func vorgaben_heben() -> void:
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node("Game"); var s: Dictionary = g.settings; if int(s.get("kamera_fassung", 1)) >= 2: return
	s.kamera_fassung = 2; if float(s.get("shake", .25)) > .5: s.shake = .25
	s.stuntkamera = false; g.save_settings()
func shake(a: float) -> void: _trauma = clampf(_trauma + a, 0.0, 1.0)
func naechste() -> void:
	var an: Array = MODI.filter(func(m: String) -> bool: return m in (Game.settings.get("kamera_ansichten", MODI) as Array)); if an.is_empty(): an = MODI
	var i := MODI.find(_stunt if _stunt != "" else mode); for k in MODI.size(): i = (i + 1) % MODI.size(); if MODI[i] in an: break
	waehle(MODI[i])
func waehle(m: String) -> void:
	if not m in MODI: return
	_stunt = ""; _stunt_zu = true; mode = m; Game.settings.camera = mode; if Game.has_method("save_settings"): Game.save_settings()
	Events.toast.emit("Kamera", (Wagen.NAMEN if Wagen.ist(bike) else NAMEN)[mode], "info")
func _setze_modus(m: String) -> void:
	if m == "frei": foto(true); return
	var alt := mode; mode = m if m in MODI else "verfolger"
	if mode != alt and bike and cam and not _neu:      # weich hinueber; nur in den Helm und an den Lenker (und heraus) wird geschnitten
		if alt in ["helm", "lenker"] or mode in ["helm", "lenker"]: _ueb = 0.0
		else: _ueb_kurz = false; _ueb = 1.0; _ueb_x = _flach(bike.get_global_transform_interpolated() if bike.is_inside_tree() else bike.global_transform).affine_inverse() * cam.global_transform; _ueb_fov = cam.fov
	_neu = true; _k = {}; _k_erst = mode == "kino"; _kopf_weg(mode == "helm")
func _kopf_weg(an: bool) -> void:
	if is_instance_valid(gast): gast.first_person(an); return
	if bike and bike.get("rider") and bike.rider.has_method("first_person"): bike.rider.first_person(an)
func _exit_tree() -> void:
	if _zl_an: Engine.time_scale = 1.0
	_kopf_weg(false); if _foto: get_tree().paused = false; _maus_foto(false)
	var s := _sky(); if s and s.has_method("attribute"): _tiefe(0, 0, 0, 0, 0)
	var p := _post(); if p: p.moped = null; for k in ["nitro", "schock", "tempo", "tropfen", "scharf"]: p.setze(k, 0.0)

# ---------------------------------------------------------------- Zeitlupe
func zeitlupe(f: float, sek: float) -> void:
	if not bool(Game.settings.get("zeitlupe", true)) or _online(): return
	_zl_ziel = clampf(f, .15, 1.0); _zl_t = maxf(_zl_t, sek); _zl_an = true
func _online() -> bool: var n: Node = get_tree().get_first_node_in_group("net"); return n != null and n.get("online") == true
func _auf_sturz(impact: float, p: Vector3) -> void:
	if bike and p.distance_to(bike.global_position) < 6.0 and impact > 5.5: zeitlupe(.38, .75)
func _auf_stunt(_a: String, _p: int, _x: String) -> void: pass
func _zeit(dt: float) -> void:
	if not _zl_an: return
	_zl_t -= dt; if _zl_t <= 0.0: _zl_ziel = 1.0
	_zl = lerpf(_zl, _zl_ziel, 1.0 - exp(-dt * (9.0 if _zl_ziel < _zl else 3.2))); if _zl_ziel >= 1.0 and _zl > .985: _zl = 1.0; _zl_an = false
	Engine.time_scale = _zl

# ---------------------------------------------------------------- Eingabe
func _unhandled_input(e: InputEvent) -> void:
	if bike == null: return
	if _foto: _foto_eingabe(e); return
	if get_tree().paused: return
	if _zf and _zf.eingabe(self, e): return                                        # zu Fuss: fuss_kamera.gd
	if e.is_action_pressed("kamera") and not e.is_echo(): _taste_t = 0.0; get_viewport().set_input_as_handled()
	elif e.is_action_released("kamera"):
		if _taste_t >= 0.0 and not _rueck_an: naechste()
		_taste_t = -1.0; _rueck_an = false; get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.is_echo() and e.physical_keycode >= KEY_F1 and e.physical_keycode < KEY_F1 + MODI.size() and not (e.alt_pressed or e.ctrl_pressed or e.meta_pressed): waehle(MODI[e.physical_keycode - KEY_F1]); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("foto") and not e.is_echo(): foto(true); get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or e.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		# Ein Stups an der Maus auf dem Tisch darf den Blick nicht verziehen: erst eine richtige Bewegung zaehlt, dann aber jeder Punkt
		var weg: Vector2 = e.screen_relative      # echte Mauspunkte: gleich schnell bei jeder Fenstergroesse
		_stups += weg.length(); if _frei_t <= 0.0 and _stups < 14.0: return
		_frei += Vector2(-weg.x, weg.y * (-1.0 if bool(Game.settings.get("kamera_umkehren", false)) else 1.0)) * .0034 * _empf(); _frei_t = 1.5; _frei_v = Vector2.ZERO
func _empf() -> float: return clampf(float(Game.settings.get("kamera_empf", 1.0)), .1, 4.0)
func _stick() -> Vector2: var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)); return v if v.length() > .16 else Vector2.ZERO

# ---------------------------------------------------------------- Laufend
func _process(dt_: float) -> void:
	if bike == null or not is_instance_valid(bike): return
	var dt := minf(dt_ / maxf(Engine.time_scale, .05), .1)
	if _pult_w != 0.0: cam.global_basis = cam.global_basis * Basis(Vector3.RIGHT, _pult_w); _pult_w = 0.0          # erst zurueck auf den eigenen Blick, dann neu rechnen
	if _foto: _foto_bild(dt); return
	if get_tree().paused: return
	_st = bike.get("st"); if _st == null: return
	if _zf and _zf.bild(self, dt): _pult_blick(dt_); return
	_zeit(dt); _t += dt_; var x := bike.get_global_transform_interpolated() if bike.is_inside_tree() else bike.global_transform; var st: Variant = _st; var p := x.origin
	var v: Vector3 = st.velocity; var sp := v.length(); var g := maxf(dt_, .001)
	if _pos_alt.distance_to(p) > 3.0 + sp * g * 3.0: _neu = true                      # versetzt: sauberer Schnitt statt Durchflug
	_pos_alt = p; _flach(x); if _neu: _vz = v; _acc = Vector3.ZERO
	var vz := _vz.lerp(v, 1.0 - exp(-g * 9.0)); _acc = (v - _vz) * 9.0 if g > .1 else (vz - _vz) / g; _vz = vz; _v = vz          # Beschleunigung ohne die Stufen der Physikschritte
	var s := _stick(); if s != Vector2.ZERO: _frei += Vector2(-s.x * 2.8, s.y * 1.6) * s.length() * _empf() * dt; _frei_t = 1.5; _frei_v = Vector2.ZERO
	_frei_t -= dt; _stups = maxf(0.0, _stups - dt * 40.0); _frei.y = clampf(_frei.y, -.75, .9); _frei.x = wrapf(_frei.x, -PI, PI)
	if _frei_t < 0.0 and (sp > 1.5 or mode in ["helm", "lenker"]): var fa := _zieh(Vector2(_frei.x, _frei_v.x), 0.0, 3.2, dt); var fb := _zieh(Vector2(_frei.y, _frei_v.y), 0.0, 3.2, dt); _frei = Vector2(fa.x, fb.x); _frei_v = Vector2(fa.y, fb.y)
	_trauma = maxf(0.0, _trauma - dt * (.75 + _trauma * .7))
	if _taste_t >= 0.0 and not Input.is_action_pressed("kamera"): _taste_t = -1.0; _rueck_an = false      # Loslassen in der Pause verpasst
	if _taste_t >= 0.0: _taste_t += dt; _rueck_an = _taste_t > .30
	if (_rueck > .5) != _rueck_an: _rueck = 1.0 if _rueck_an else 0.0; _wandz = Vector2(1, 0); _wand_t = 0.0; _heb = 0.0; _hochz = Vector2.ZERO; _nah = .06      # Blick zurueck: ein Schnitt, kein Schwenk um das Moped herum
	_gefuehl(st, g, dt); _grund(x, st, g)
	if float(st.air_time) > .62 and not _zl_gut and not bool(st.crashed) and p.y - _boden(p) > 1.8 and v.y < 1.5: _zl_gut = true; zeitlupe(.5, .55)
	elif not bool(st.airborne): _zl_gut = false
	match mode:
		"helm" when Wagen.ist(bike): Wagen.innen(self, x, st, dt_, dt)
		"lenker" when Wagen.ist(bike): Wagen.haube(self, x, st, dt_, dt)
		"helm" when is_instance_valid(gast) and not gast.get("_puppe"): _helm_hinten(x, st, dt_, dt)
		"helm": _helm(x, st, dt_, dt)
		"lenker": _lenker(x, st, dt_, dt)
		"kino": _kino(x, st, dt_, dt)
		_: _verfolger(x, st, dt_, dt)
	if _ueb > 0.0:                               # alter Blick, am Moped mitgefuehrt, blendet im Bogen um das Moped in den neuen
		_ueb = maxf(0.0, _ueb - dt / (.35 if _ueb_kurz else WEICH)); var a := _flach(x) * _ueb_x; var w := smoothstep(0.0, 1.0, 1.0 - _ueb); var o := p + Vector3.UP * .8; var da := a.origin - o; var db := cam.global_position - o
		var ya := atan2(da.x, da.z); var gi := ya + wrapf(atan2(db.x, db.z) - ya, -PI, PI) * w; var ho := lerpf(da.y, db.y, w); var fl := lerpf(Vector2(da.x, da.z).length(), Vector2(db.x, db.z).length(), w); var pos := o + Vector3(sin(gi) * fl, ho, cos(gi) * fl) if not _ueb_kurz else a.origin.lerp(cam.global_position, w)          # aus den eigenen Augen zu Fuss in den Helm: gerade hinueber
		var raum := bike.get_world_3d(); if not _ueb_kurz and raum and raum.direct_space_state: _rq.from = o; _rq.to = pos; var tr := raum.direct_space_state.intersect_ray(_rq); if not tr.is_empty(): pos = o.lerp(tr.position, .92)
		cam.global_transform = Transform3D(Basis(Quaternion(a.basis.orthonormalized()).slerp(Quaternion(cam.global_basis.orthonormalized()), w)), pos); cam.fov = lerpf(_ueb_fov, cam.fov, w)
	_ruetteln(st, sp, dt); _neu = false; _pult_blick(dt_)
	var po := _post(); if po:
		po.moped = bike; var sprung := false; if bike.get("p") is Dictionary: sprung = float(bike.p.get("sprung_v", 0.0)) > 0.0
		po.setze("nitro", 0.0 if sprung else float(st.nitro) * (.55 if mode == "kino" else 1.0)); po.setze("schock", _trauma * _trauma * .8 if bool(st.crashed) else 0.0); po.setze("tempo", clampf(sp / 28.0, 0.0, 1.0)); po.setze("scharf", 0.0); po.setze("tropfen", {helm = 1.0, lenker = 1.0, kino = .4, seite = .25}.get(mode, .35))
## Das Admin-Panel deckt die untere Haelfte zu: Der Blick neigt sich so weit, dass der Fahrer darueber zu sehen bleibt
var _pult_u := 0.0; var _pult_w := 0.0
func _pult_blick(dt: float) -> void:
	var q := get_tree().get_first_node_in_group("admin_panel") as Control; var an := q != null and q.is_visible_in_tree(); if not an and _pult_u == 0.0: return
	_pult_u = move_toward(_pult_u, 1.0 if an else 0.0, dt / .22); _pult_w = smoothstep(0.0, 1.0, _pult_u) * atan((.28 if mode in ["helm", "lenker"] else .61) * tan(deg_to_rad(cam.fov * .5)))
	cam.global_basis = cam.global_basis * Basis(Vector3.RIGHT, -_pult_w)
## Was der Koerper spuert: Kupplungsschlag, Aufsetzen nach dem Wheelie, eigene Stuntkamera
func _gefuehl(st: Variant, g: float, dt: float) -> void:
	var ki := _feder(_kick, _kickv, float(st.clutch_kick) * (.35 if bool(Game.settings.get("ruhig", false)) else 1.0) * clampf(_wackeln() * 2.0, 0.0, 1.0), 3.4, .85, g); _kick = ki.x; _kickv = ki.y; var pit := float(st.pitch); _pitv = lerpf(_pitv, (pit - _pit) / g, 1.0 - exp(-g * 20.0)); _pit = pit; if _neu: _pitv = 0.0
	if bool(st.wheelie) and not bool(st.contact_f): _hoch_t += g
	elif bool(st.contact_f):
		if _hoch_t > .22 and not _vorn: var s := clampf(-_pitv / 2.4, .12, 1.0); _kopfv += Vector3(0, -1.15, -.55) * s * clampf(_wackeln() * 1.6, 0.0, 1.3)      # Vorderrad schlaegt auf
		_hoch_t = 0.0
	_vorn = bool(st.contact_f)
	# Wheelie und Stoppie als weiche Werte 0..1. Kurze Huepfer zaehlen nicht, sonst wippt die Kamera an jedem Bordstein
	var hoch: bool = st.wheelie and not st.crashed and not st.airborne and pit > .20; _whe_t = maxf(_whe_t, 0.0) + g if hoch else minf(_whe_t, 0.0) - g
	if _neu: _whe = Vector2.ZERO; _sto = Vector2.ZERO; _whe_t = 0.0
	else: _whe = _zieh(_whe, smoothstep(.18, .55, pit) if _whe_t > .22 else (0.0 if _whe_t < -.25 else _whe.x), 3.0, g); _sto = _zieh(_sto, smoothstep(.20, .60, -pit) if st.stoppie and not st.crashed else 0.0, 3.4, g)
	# Stuntkamera. Waehlt der Spieler waehrend eines Wheelies selbst eine Ansicht, gilt seine Wahl, bis dieser Wheelie vorbei ist (_stunt_zu)
	if not bool(Game.settings.get("stuntkamera", false)):
		if _stunt != "": var alt := _stunt; _stunt = ""; mode = alt                  # mitten im Wheelie abgeschaltet: zurueck zur eigenen Ansicht
		_stunt_t = 0.0; return
	if mode == "kino" and _stunt == "": return
	if bool(st.wheelie) and not bool(st.crashed): _stunt_t = maxf(_stunt_t, 0.0) + dt
	else: _stunt_t = minf(_stunt_t, 0.0) - dt
	if _stunt_t < -.3: _stunt_zu = false
	if _stunt == "" and not _stunt_zu and _stunt_t > 1.0 and not mode in ["seite", "tief"]: _stunt = mode; mode = "seite" if _r.randf() < .65 else "tief"
	elif _stunt != "" and _stunt_t < -.7: var z := _stunt; _stunt = ""; mode = z
func _boden(p: Vector3) -> float:
	var g: Node = Game.world.sys.get("ground") if Game.world and is_instance_valid(Game.world) else null; return g.ground_y(p.x, p.z, p.y) if g and g.has_method("ground_y") else Geo.height(p.x, p.z)
## Lage ohne Nicken und Rollen (nur Ort und Fahrtrichtung). Die Richtung kommt aus der Querachse, nicht aus der Nase: dorthin rollen die Raeder. Die Nase zeigt im Wheelie und Stoppie zur Seite, sobald das Moped schraeg liegt (37 Grad hoch und 40 Grad schraeg: 26 Grad daneben)
func _flach(x: Transform3D) -> Transform3D:
	var f := -x.basis.z; var q := Vector3.UP.cross(x.basis.x); if q.dot(f if _neu or x.basis.y.y > 0.0 else Basis(Vector3.UP, _flach_y) * Vector3.FORWARD) < 0.0: q = -q      # kopfueber (Salto, Rolle): so herum wie eben noch
	f = f.lerp(q, smoothstep(.25, .45, q.length()))      # liegt es ganz auf der Seite, sagt nur noch die Nase, wo vorn ist
	if Vector2(f.x, f.z).length() > .25: _flach_y = atan2(-f.x, -f.z)
	return Transform3D(Basis(Vector3.UP, _flach_y), x.origin)
func _weit(innen: bool) -> float: var a := float(Game.settings.get("fov", 72.0)); return float(Game.settings.get("fov_innen", a)) if innen else a
static func _feder(x: float, v: float, ziel: float, f: float, d: float, dt: float) -> Vector2:      # gedaempfte Feder, stabil bei jeder Bildrate
	var n := maxi(1, ceili(dt / .008)); var h := dt / n; var w := TAU * f
	for i in n: v += ((ziel - x) * w * w - v * 2.0 * d * w) * h; x += v * h
	return Vector2(x, v)

## Gedaempftes Nachziehen ohne Ueberschwingen (geschlossene Loesung, gleich bei jeder Bildrate). z.x = Wert, z.y = Geschwindigkeit
static func _zieh(z: Vector2, ziel: float, w: float, dt: float) -> Vector2:
	var d := z.x - ziel; var e := exp(-w * dt); var c := z.y + w * d
	return Vector2(ziel + (d + c * dt) * e, (z.y - w * c * dt) * e)

## Der ruhige Punkt, an dem die Kamera haengt: dort stuende das Moped, wenn beide Raeder am Boden waeren.
## Im Wheelie dreht es sich um die Hinterachse, im Stoppie um die Vorderachse, in der Luft und im Sturz um den Schwerpunkt.
func _anker(x: Transform3D, st: Variant, g: float) -> Vector3:
	var vor := -x.basis.z; var fl := Basis(Vector3.UP, _flach_y) * Vector3.FORWARD; var vorn := vor.dot(fl); var welt := atan2(vor.y / maxf(Vector2(x.basis.x.x, x.basis.x.z).length(), .5), vorn); var frei: bool = st.airborne or st.crashed      # Drehung um die eigene Querachse, auch in Schraeglage
	var hang := wrapf(atan2(vor.y, Vector2(vor.x, vor.z).length() * (1.0 if vorn >= 0.0 else -1.0)) - float(st.pitch), -PI, PI)
	if not frei and absf(hang) < .6: _hang = hang if _neu else lerpf(_hang, hang, 1.0 - exp(-g * 8.0))      # Neigung der Strasse unter dem Moped
	var rel := wrapf(welt - _hang, -PI, PI); var achse := RAD_H if rel >= 0.0 else RAD_V
	var p := x * achse - x.basis * (Basis(Vector3.RIGHT, -rel) * achse)
	var luft := 1.0 if st.crashed or bool(st.airborne) and float(st.air_time) > .18 else 0.0; _luftz = Vector2(luft, 0) if _neu else _zieh(_luftz, luft, 9.0, g)
	return p.lerp(x * Vector3(0, .55, 0) - Vector3.UP * .55, smoothstep(0.0, 1.0, _luftz.x))

## Anker, Fahrtrichtung und Hoehe, geglaettet. Laeuft in jeder Ansicht mit, damit nach dem Umschalten alles schon stimmt
func _grund(x: Transform3D, st: Variant, g: float) -> void:
	# Fahrtrichtung: langsam zaehlt, wohin das Moped zeigt, schnell zaehlt mit, wohin es faehrt. Im Sturz bleibt die Kamera, wie sie ist
	_ank = _anker(x, st, g); var v: Vector3 = st.velocity; var sp := Vector2(v.x, v.z).length(); var gier := _flach_y; var fahrt := atan2(-v.x, -v.z) if sp > .5 else gier; var k := smoothstep(2.5, 9.0, sp) * .65
	if absf(wrapf(fahrt - gier, -PI, PI)) > 1.2: k = 0.0                    # rueckwaerts
	if st.airborne and float(st.air_time) > .18 and sp > 3.0: k = 1.0
	if _neu:
		_schlupf = wrapf(fahrt - gier, -PI, PI) * k; var ziel := gier + _schlupf; _yaw = ziel; _yaw_f = ziel; _yaw_z = ziel; _blick_y = ziel; _kurve = Vector2.ZERO; _vor = Vector2.ZERO; _gier_a = gier; _gier_r = 0.0; _yaw_v = 0.0; _platz_v = 0.0; _y = _ank.y; _yv = 0.0; _y_z = _ank.y; _hang_s = Vector2(_hang, 0); _hub = 0.0; _hub_an = false; return
	# Wer lenkt, faehrt ein Stueck weiter in die Kurve, als die Nase zeigt (das Hinterrad laeuft innen nach). Das folgt aus Drehung und Tempo; nur der Rest (echtes Rutschen) kommt aus der zappelnden Geschwindigkeit
	_gier_r = lerpf(_gier_r, wrapf(gier - _gier_a, -PI, PI) / maxf(g, .001), 1.0 - exp(-g * 4.0)); _gier_a = gier
	var innen := clampf(atan(NACHLAUF * _gier_r / maxf(sp, 2.0)), -.22, .22) * smoothstep(1.5, 4.0, sp) * (0.0 if k == 0.0 and sp > 2.5 else 1.0)
	_schlupf = lerpf(_schlupf, (wrapf(fahrt - gier, -PI, PI) - innen) * k, 1.0 - exp(-g * 2.0)); var z := gier + _schlupf;
	if st.crashed: z = _yaw      # der Nase sofort nach, dem Rutschen gemaechlich: ein Stoss von der Bordsteinkante verreisst das Bild nicht
	var hu: bool = bike.get("huepfer") == true; if hu and not _hub_an: _hub_y = _ank.y
	_hub_an = hu; _hub = HUEPF * clampf(_ank.y - _hub_y, 0.0, .6) if hu else _hub * exp(-g * 10.0)
	_drehen(_yaw_z + wrapf(z - _yaw_z, -PI, PI), _ank.y - _hub, g)

var _sturz_m := Vector3.ZERO              ## im Sturz: vom Moped zum Fahrer
var _sturz_p := Vector3.ZERO; var _sturz_v := Vector3.INF; var _sturz_z := Vector3.INF; var _sturz_t := Vector3.ZERO; var _sturz_a := 0.0
## Tempo des Ziels, geglaettet: so laeuft die Feder nicht hinterher
func _sturz_tempo(z: Vector3, g: float) -> Vector3:
	if _sturz_z == Vector3.INF: _sturz_t = _sturz_v
	elif g > .0005: _sturz_t = _sturz_t.lerp(((z - _sturz_z) / g).limit_length(40.0), 1.0 - exp(-g * 10.0))
	_sturz_z = z; return _sturz_t
func _verfolger(x: Transform3D, st: Variant, g: float, _dt: float) -> void:
	var sitz: Dictionary = Wagen.SITZ if Wagen.ist(bike) else SITZ; var c: Dictionary = sitz.get(mode, sitz.verfolger); var v: Vector3 = st.velocity; var sp := Vector2(v.x, v.z).length(); var p := _ank; var weit: float = ABSTAND.get(str(Game.settings.get("kamera_abstand", "normal")), 1.0) if mode in ["verfolger", "nah", "kino"] else 1.0
	if _neu: _roll = Vector2.ZERO; _frei = Vector2.ZERO; _frei_v = Vector2.ZERO; _frei_t = -1.0; _weitw = Vector2(clampf(sp / 25.0, 0.0, 1.0), 0); _zug = Vector2(sp, 0); _zug_x = Vector2.ZERO; _heb = 0.0; _wand_t = 0.0; _nah = .06; _schw_f = Vector2(1, 0); _seit = 1.0; _eng = Vector2.ZERO; _eng_t = 0.0
	# Sturz: Sie bleibt ruhig hinter dem FAHRER (weiche Feder, startet mit seinem Tempo) und geht etwas zurueck, damit das Moped moeglichst mit im Bild ist
	if bool(st.crashed) and bike.get("rider") is Node3D and bike.rider.get("_puppe"):
		var zr: Vector3 = bike.rider.get_global_transform_interpolated().origin; var zi := Vector3(zr.x, p.y, zr.z).lerp(p, .12); if _sturz_v == Vector3.INF or _neu: _sturz_p = p + _sturz_m; _sturz_v = Vector3(v.x, 0, v.z)
		_sturz_v += ((zi - _sturz_p) * 49.0 - _sturz_v * 14.0 + _sturz_tempo(zi, g) * 14.0) * minf(g, .03); _sturz_p += _sturz_v * minf(g, .03); _sturz_p.y = p.y; _sturz_m = _sturz_p - p; _sturz_a = lerpf(_sturz_a, clampf(Vector2(zr.x - p.x, zr.z - p.z).length() * .45, .6, 3.0), 1.0 - exp(-g * 2.5))
	else: _sturz_m = Vector3.ZERO if _neu else _sturz_m.lerp(Vector3.ZERO, 1.0 - exp(-g * 3.0)); _sturz_v = Vector3.INF; _sturz_z = Vector3.INF; _sturz_a = 0.0 if _neu else lerpf(_sturz_a, 0.0, 1.0 - exp(-g * 3.0))
	p += _sturz_m
	# 1) Anker und Fahrtrichtung kommen aus _grund()
	# 2) Was der Spieler gerade macht: Tempo, Wheelie, Stoppie
	var t01 := clampf(sp / 25.0 + .3 * float(st.nitro), 0.0, 1.0); _weitw = _zieh(_weitw, t01, 2.2, g); var tw := _weitw.x * sqrt(maxf(_weitw.x, 0.0))
	var wh := clampf(_whe.x, 0.0, 1.0); var so := clampf(_sto.x, 0.0, 1.0) * (1.0 - wh); var cw: Array = c.w; var cs: Array = c.s
	_zug = _zieh(_zug, sp, 2.6, g); var zz := clampf((sp - _zug.x) * 1.3 * float(ZUG[0]), float(ZUG[2]), float(ZUG[1])) * clampf(_wackeln() * 4.0, 0.0, 1.0) * (0.0 if st.crashed or bool(Game.settings.get("ruhig", false)) or mode in ["seite", "kino"] else 1.0); _zug_x = _zieh(_zug_x, zz, 6.0, g)          # gemessen wird, wie weit das Tempo einem traegen Mitlaeufer davonzieht: weich, ohne Zittern
	var ab := float(c.abst) * weit + _zug_x.x + float(c.tempo) * tw + float(cw[0]) * wh + float(cs[0]) * so + _sturz_a; var ho := (float(c.hoehe) - float(c.ziel)) * lerpf(weit, 1.0, .35) + float(c.ziel) + float(cw[1]) * wh + float(cs[1]) * so; var zh := float(c.ziel)
	# 3) Seitenwinkel: fest je Ansicht. Im Wheelie ein Stueck zur Seite, immer dieselbe, solange dort Platz ist
	var gi := float(c.gier)
	if gi == 0.0: _schwenk(p, g, ab, wh + so); gi = (float(cw[2]) * wh + float(cs[2]) * so) * _schw_s * _schw_f.x
	else: gi = _nebenan(p, g, ab, gi + signf(gi) * float(cw[2]) * wh)
	# 4) Umsehen und Blick zurueck
	var fx := _frei.x; if _rueck > .5: fx = PI - gi
	var vorn := clampf(cos(fx), 0.0, 1.0) if _rueck < .5 else 0.0; var steil := clampf(_hang_s.x, -.22, .22) * .75 * cos(gi + fx)
	var y := _yaw + gi + fx; var ne := clampf(atan2(ho - zh, ab) + _frei.y - steil, -.5, 1.35); var auge := Vector3(p.x, _y + zh, p.z); var pos := auge + Basis.from_euler(Vector3(-ne, y, 0)) * Vector3(0, 0, ab)
	# 5) Boden und Waende
	_kugel.radius = .11 if mode == "tief" else .20; pos = _frei_stellen(auge, _ueber_boden(auge, pos, float(c.luft), g), g); var bo := _boden(pos) + float(c.luft); if pos.y < bo and bo - pos.y < 3.0: pos.y = bo
	var rest := pos.distance_to(auge); var kurz := smoothstep(minf(3.0, ab * .85), 1.55, rest); if kurz > .01: pos += Vector3.UP * _hoch_frei(pos, .45 * kurz)      # nah heran: etwas hoeher und mehr nach unten schauen, damit das Moped ganz im Bild bleibt
	var zu := smoothstep(1.75, .55, rest); _hochz = Vector2(zu, 0) if _neu else _zieh(_hochz, zu, 10.0, g)      # kein Platz (Hauswand im Ruecken): nicht in den Fahrer hinein, sondern ueber ihn hinauf
	if _hochz.x > .01: pos += Vector3.UP * _hoch_frei(pos, 1.55 * _hochz.x)
	# 6) Blick: auf den Punkt ueber dem Moped, dazu ein wenig in die Kurve hinein. Horizont bleibt fast gerade
	var schau := Vector3(p.x, _y + float(c.schau) + (float(cw[3]) * wh + float(cs[3]) * so), p.z).lerp(auge - Vector3.UP * .15, kurz).lerp(auge - Vector3.UP * .30, _hochz.x); var d := schau - pos; if Vector2(d.x, d.z).length() < .05: d = Basis(Vector3.UP, _yaw) * Vector3(0, d.y, -.05)
	var bas := Basis(Vector3.UP, wrapf(_blick_y - _yaw, -PI, PI) * float(c.vor) * vorn) * Basis.looking_at(d, Vector3.UP)
	_roll = _zieh(_roll, clampf(float(st.lean) * MITLEGEN * clampf(float(Game.settings.get("kamera_mitlegen", .5)), 0.0, 1.0) * float(c.roll), -ROLL_MAX, ROLL_MAX) if not st.crashed else 0.0, 7.0, g); cam.global_transform = Transform3D(bas * Basis(Vector3.BACK, -_roll.x * cos(fx)), pos)
	_fov = _weit(false) * float(c.fov) + TEMPO_FOV * tw; cam.fov = clampf(_fov + 16.0 * _hochz.x, 30.0, 105.0); _freischneiden(auge, pos, bas, g); _tiefe(0, 0, 0, 0, 0)

## Drehen und Hoehe in kleinen festen Schritten: dieselbe Kurve bei 30 wie bei 144 Bildern je Sekunde
func _drehen(ziel: float, hoehe: float, g: float) -> void:
	var n := maxi(1, ceili(g / SCHRITT)); var s := g / n; var y0 := _y_z; var a0 := _yaw_z; var le: Variant = bike.get("lenk"); var kz := 0.0
	if le != null and not _st.crashed and not _st.airborne: kz = clampf(-float(le.gier) * .16, -KURVE_BLICK, KURVE_BLICK) * smoothstep(KURVE_AB, KURVE_AB + .4, float(le.halt))
	var vz := -clampf(float(le.gier) / .7, -1.0, 1.0) * FOLGE_VOR * smoothstep(.12, .55, float(le.halt)) * (1.0 - smoothstep(6.5, 10.0, _st.speed)) if le != null and not _st.crashed and not _st.airborne else 0.0
	for i in n:
		var f := float(i + 1) / n; var a := lerpf(a0, ziel, f)
		var z := _zieh(Vector2(_yaw_f, _yaw_v), a, 60.0, s); _yaw_f = z.x; _yaw_v = z.y
		_vor = _zieh(_vor, vz, 12.0, s); var weit := absf(_yaw_f - _yaw); z = _zieh(Vector2(_yaw, _platz_v), _yaw_f + _vor.x, FOLGE * lerpf(1.0, FOLGE_ZU, smoothstep(.08, .35, weit)), s)
		var frei := (z.x - _yaw) / s; var hoch := FOLGE_MAX + FOLGE_MEHR * maxf(weit - FOLGE_AB, 0.0); var zug := clampf(frei, -hoch, hoch); _yaw += zug * s; _platz_v = zug if absf(frei) > absf(zug) else z.y      # wo sie steht
		_kurve = _zieh(_kurve, kz, 2.5, s); _blick_y = _yaw + _kurve.x                                     # wohin sie schaut: aufs Moped, in langen Kurven ein wenig hinein
		var r := lerpf(y0, hoehe, f) - _y; var q2 := 1.0 + r * r / .0225; _yv += 9.0 * q2 * r * s; _y += (_yv + 6.0 * sqrt(q2) * r) * s                  # folgt Steigungen ohne Rueckstand, glaettet Stufen
	_yaw_z = ziel; _y_z = hoehe; if absf(hoehe - _y) > .6: _y = hoehe - signf(hoehe - _y) * .6
	_hang_s = _zieh(_hang_s, _hang, 2.6, g)

## Wheelie-Schwenk: Die Seite steht fest, sobald er beginnt. Ist dort kein Platz, gilt die andere; wird es unterwegs eng, geht er sanft zurueck
func _schwenk(p: Vector3, g: float, ab: float, wie_weit: float) -> void:
	_schw_t -= g; var ruht := wie_weit < .03 and _whe_t < 0.0
	if ruht: _schw_s = WHEELIE_SEITE; _eng_ziel = 1.0; _schw_f = Vector2(1, 0); _schw_t = 0.0; return
	if _schw_t <= 0.0:
		_schw_t = .12; if wie_weit < .06: _schw_s = -WHEELIE_SEITE if _platz(p, ab, WHEELIE_SEITE * .42) < .9 and _platz(p, ab, -WHEELIE_SEITE * .42) > .95 else WHEELIE_SEITE
		var frei := _platz(p, ab, _schw_s * .42); _eng_ziel = 1.0 if frei > .97 else (0.0 if frei < .9 else _eng_ziel)
	_schw_f = Vector2(_eng_ziel, 0) if wie_weit < .06 else _zieh(_schw_f, _eng_ziel, 2.5, g)
var _eng_ziel := 1.0
## Ansichten mit festem Seitenwinkel: Seite wird nur beim Schnitt gewaehlt. Steht eine Wand dazwischen, rueckt die Kamera sanft nach hinten und spaeter wieder zurueck
func _nebenan(p: Vector3, g: float, ab: float, gi: float) -> float:
	_schw_t -= g
	if _neu: _seit = -1.0 if _platz(p, ab, gi) < .85 and _platz(p, ab, -gi) > .95 else 1.0
	if _neu or _schw_t <= 0.0:
		_schw_t += .08; if _schw_t < 0.0 or _neu: _schw_t = .08
		var zu := _platz(p, ab, gi * _seit, [0.0, .5, 1.0]) < .85; _eng_t = maxf(_eng_t, 0.0) + .08 if zu else minf(_eng_t, 0.0) - .08
		if zu and (_neu or _eng_t > .2): _eng_ziel = 0.0      # was nur kurz vorbeihuscht, zaehlt nicht
		elif _eng_t < -1.2 or _neu: _eng_ziel = 1.0
		if _neu: _eng = Vector2(1.0 - _eng_ziel, 0)
	_eng = _zieh(_eng, 1.0 - _eng_ziel, 4.5 if _eng_ziel < .5 else 2.6, g); return lerpf(gi, signf(gi) * minf(absf(gi), .30), _eng.x) * _seit
## Wie viel vom Weg zur Kamera waere frei, stuende sie im Winkel gi? Jetzt und ein Stueck voraus
func _platz(p: Vector3, ab: float, gi: float, wann := [0.0, .5]) -> float:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return 1.0
	var f := 1.0; var a := Vector3(p.x, _y + .95, p.z); var b := Basis(Vector3.UP, _yaw + gi) * Vector3(0, .1, ab)
	for vor: float in wann: var q := a + _voraus(w.direct_space_state, a, vor); f = minf(f, _wurf(w.direct_space_state, q, q + b))
	return f
## Boeschung oder Kuppe zwischen Moped und Kamera: anheben, bevor man dort ist (schaut .35 s voraus)
func _ueber_boden(a: Vector3, b: Vector3, luft: float, g: float) -> Vector3:
	var v := Vector3(_v.x, 0, _v.z) * .35; var steigt := _boden(a + v) - _boden(a); if absf(steigt) > 3.0: steigt = 0.0
	var fest := 0.0; var bald := 0.0
	for k: float in [.4, .7, 1.0]:
		var q := a.lerp(b, k); var h := (_boden(q) + luft + .04 - q.y) / k; if h > 0.0 and h < 3.0: fest = maxf(fest, h)
		q += v; h = (_boden(q) + luft + .04 - q.y - steigt) / k; if h > 0.0 and h < 3.0: bald = maxf(bald, h)
	bald = maxf(bald, fest); _heb = fest if _neu else lerpf(_heb, bald, 1.0 - exp(-g * (7.0 if bald > _heb else 2.4))); _heb = maxf(_heb, fest - .03); return b + Vector3.UP * _heb
## Wand zwischen Moped und Kamera: rechtzeitig heran (schaut .3 s voraus und ein Stueck zu beiden Seiten), erst nach einer Weile wieder zurueck. Pfosten, Baumstaemme, Laub und Autos zaehlen nicht, die schneidet _freischneiden weg
func _frei_stellen(a: Vector3, b: Vector3, g: float) -> Vector3:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return b
	var r3 := w.direct_space_state; _q.exclude = [bike.get_rid()] if bike is CollisionObject3D else []; _pfosten = false; var f := _wurf(r3, a, b); _im_weg = _pfosten; var bald := f; var v := _voraus(r3, a, .3)
	if v.length() > .4: bald = minf(bald, _wurf(r3, a + v, b + v))
	for s: float in [-.21, .21]: bald = minf(bald, lerpf(1.0, _wurf(r3, a, a + Basis(Vector3.UP, s) * (b - a)), .6))
	f = clampf(f, .14, 1.0); bald = clampf(minf(bald, f), .14, 1.0)
	if _neu: _wandz = Vector2(f, 0); _wand_t = 0.0
	elif bald < _wandz.x - .002: _wandz = _zieh(_wandz, bald, 11.0, g); _wand_t = .45; _wandz = _wandz if _wandz.x > bald else Vector2(bald, 0)      # nie naeher als noetig (kein "if" hier: das "else" darunter wuerde sich daran haengen)
	else: _wand_t -= g; _wandz = _zieh(_wandz, bald if _wand_t <= 0.0 else _wandz.x, 2.6, g)
	if _wandz.x > f: _wandz = Vector2(f, minf(_wandz.y, 0.0))
	if _wandz.x < .14: _wandz = Vector2(.14, 0)
	_wand = _wandz.x; return a + (b - a) * _wand
var _pfosten := false; var _im_weg := false
## So weit kommt das Moped in t Sekunden, hoechstens bis vor die naechste Wand
func _voraus(r3: PhysicsDirectSpaceState3D, a: Vector3, t: float) -> Vector3:
	var v := _v * t; if v.length() < .3: return Vector3.ZERO
	_rq.collision_mask = 3; _rq.from = a; _rq.to = a + v * 1.15; var r := r3.intersect_ray(_rq); return v if r.is_empty() else v.normalized() * maxf(a.distance_to(r.position) - .5, 0.0)
func _wurf(r3: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	_q.collision_mask = 2; var f := 1.0
	for i in 6:
		_q.transform = Transform3D(Basis(), a); _q.motion = b - a; var h := r3.cast_motion(_q); f = h[0] if h.size() > 0 else 1.0; if f >= .999 or not _duenn(r3, a.lerp(b, h[1]), b): break
		_pfosten = true; f = 1.0
	if f < .999 and _schmal(r3, a, b): f = 1.0; _pfosten = true
	_rq.collision_mask = 1; _rq.from = a; _rq.to = b; var r := r3.intersect_ray(_rq); _rq.collision_mask = 3      # Boden nur, wenn er steil wie eine Mauer ist; Boeschungen erledigt _ueber_boden
	return f if r.is_empty() or absf((r.normal as Vector3).y) > .35 else minf(f, a.distance_to(r.position) / maxf(a.distance_to(b), .01) - .06)
## Baumstaemme und duenne Zaeune (Gitter, Gelaender) sind nie eine Wand, auch nicht zu mehreren: fuer dieses Bild vergessen, _freischneiden nimmt sie aus dem Bild. p Stelle des Stosses, b wo die Kamera stehen will
var _dq := PhysicsShapeQueryParameters3D.new(); var _dkugel := SphereShape3D.new()      ## etwas dicker als _kugel, damit ein Streifen am Zaun entlang sicher gefunden wird
func _duenn(r3: PhysicsDirectSpaceState3D, p: Vector3, b: Vector3) -> bool:
	_dkugel.radius = _kugel.radius + .05; _dq.shape = _dkugel; _dq.collision_mask = 2; _dq.transform = Transform3D(Basis(), p); var weg: Array[RID] = _q.exclude; _dq.exclude = weg; var n := weg.size(); var zaun := false
	for t: Dictionary in r3.intersect_shape(_dq, 8):
		if (t.collider as Object).has_meta("baum"): weg.append(t.rid)
		elif _gitter(t): weg.append(t.rid); zaun = true
	if weg.size() == n: return false
	if zaun:      # ein Koerper traegt alles aus Metall in der Gegend: steht am Kameraplatz etwas Dickes, zaehlt er doch
		_dq.transform = Transform3D(Basis(), b); for t: Dictionary in r3.intersect_shape(_dq, 8): if t.rid in weg and not (t.collider as Object).has_meta("baum") and not _gitter(t): return false
	_q.exclude = weg; return true
func _gitter(t: Dictionary) -> bool:
	if str((t.collider as Object).get_meta("surface", "")) != "metal": return false
	var f := PhysicsServer3D.body_get_shape(t.rid, t.shape); var d: Variant = PhysicsServer3D.shape_get_data(f)
	match PhysicsServer3D.shape_get_type(f):
		PhysicsServer3D.SHAPE_BOX: return minf((d as Vector3).x, (d as Vector3).z) < .09
		PhysicsServer3D.SHAPE_CYLINDER: return float(d.radius) < .13
	return false
## Nur ein Pfosten oder Schild? Dann ist links und rechts daneben alles frei
func _schmal(r3: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	var q := (b - a).cross(Vector3.UP).normalized() * .55; _rq.collision_mask = 2; var frei := true
	for s: float in [-1.0, 1.0]: _rq.from = a + q * s * .4; _rq.to = b + q * s; var h := r3.intersect_ray(_rq); if not h.is_empty() and not (h.collider as Object).has_meta("baum"): frei = false; break
	_rq.collision_mask = 3; return frei
## Steht etwas Schmales, ein Busch oder ein Auto zwischen Linse und Moped, faengt das Bild erst dicht vor dem Moped an. Boden und Moped bleiben ganz
func _freischneiden(a: Vector3, pos: Vector3, bas: Basis, g: float) -> void:
	var w := bike.get_world_3d(); var soll := .06; var h := deg_to_rad(cam.fov * .5); var unten := asin(clampf(bas.z.y, -1.0, 1.0)) + h
	var grenze := minf(pos.distance_to(a) - 1.05, (pos.y - _boden(pos)) * cos(h) / maxf(sin(unten), .05) - .12 if unten > .02 else 9.0)
	if w and w.direct_space_state and grenze > .25 and _rueck < .5:
		var zu := _im_weg; _rq.collision_mask = 8; _rq.hit_from_inside = true
		for s: float in ([] if zu else [0.0, -.7, .7]): _rq.from = pos + bas.x * s; _rq.to = a; if not w.direct_space_state.intersect_ray(_rq).is_empty(): zu = true; break
		_rq.collision_mask = 3; _rq.hit_from_inside = false
		if not zu: for s: float in [0.0, -.5, .5]: if _busch(a, pos + bas.x * s) < .99 or _im_busch(pos + bas.x * s): zu = true; break
		if zu or _im_laub(pos.lerp(a, .3)) or _im_laub(pos.lerp(a, .55)): soll = grenze
		elif _im_laub(pos): soll = minf(grenze, 1.3)      # nur die Zweige dicht vor der Linse
	_nah = soll if _neu else lerpf(_nah, soll, 1.0 - exp(-g * (22.0 if soll > _nah else 9.0))); if _nah < .08: _nah = .06
	cam.near = minf(_nah, maxf(grenze, .06))
## Haengen hier Zweige? Baumkronen aus LAUB, nur gerechnet: Laub hat keine Kollision
func _im_laub(p: Vector3) -> bool:
	for q: Array in _lb:
		var l: Vector3 = (q[0] as Transform3D) * p; var i := int(Vector2(l.x, l.z).length() * 2.0) - 1; var u: Array = q[1]; if i >= 0 and i < u.size() and l.y > float(u[i]) + .15 and l.y < 9.0: return true
	return false
func _im_busch(p: Vector3) -> bool:
	for q: Array in _bu: if (q[1] as AABB).has_point((q[0] as Transform3D) * p): return true
	return false
func _im_auto(r3: PhysicsDirectSpaceState3D, p: Vector3) -> bool: _aq.collision_mask = 8; _aq.transform = Transform3D(Basis(), p); return not r3.intersect_shape(_aq, 1).is_empty()
func _hoch_frei(p: Vector3, h: float) -> float:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return h
	_rq.from = p; _rq.to = p + Vector3.UP * (h + .2); var r := w.direct_space_state.intersect_ray(_rq); return h if r.is_empty() else maxf(p.distance_to(r.position) - .2, 0.0)
## Hecken und Buesche haben keine Kollision: Kaesten der nahen Pflanzen aus nature.gd merken (nur lesen) und wie eine Wand behandeln. Anteil 0..1 des freien Wegs
func _busch(a: Vector3, b: Vector3) -> float:
	if _bu_p.distance_squared_to(bike.global_position) > 9.0: _buesche_lesen(bike.global_position)
	var f := 1.0; var mi := (a + b) * .5; var weit := a.distance_to(b) * .5 + 1.6
	for q: Array in _bu:
		if (q[2] as Vector3).distance_squared_to(mi) > weit * weit: continue
		var i: Transform3D = q[0]; var k: AABB = q[1]; var la := i * a; if k.has_point(la): continue
		var lb := i * b; var h: Variant = k.intersects_segment(la, lb); if h != null: f = minf(f, la.distance_to(h) / maxf(la.distance_to(lb), .01) - .05)
	return maxf(f, 0.0)
func _buesche_lesen(p: Vector3) -> void:
	_bu_p = p; _bu.clear(); _lb.clear(); var n: Node = Game.world.sys.get("nature") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	if n == null or n.get("ok") != true or not (n.get("_nah") is PackedFloat32Array and n.get("_idx") is PackedInt32Array and n.get("_start") is PackedInt32Array and n.get("_netz") is Array): return
	var d: PackedFloat32Array = n._nah; var ix: PackedInt32Array = n._idx; var st: PackedInt32Array = n._start; var weit := 9.5
	for z in range(clampi(int((p.z - weit + 2048.0) / 32.0), 0, 127), clampi(int((p.z + weit + 2048.0) / 32.0), 0, 127) + 1):
		for x in range(clampi(int((p.x - weit + 1536.0) / 32.0), 0, 95), clampi(int((p.x + weit + 1536.0) / 32.0), 0, 95) + 1):
			var c := z * 96 + x
			for e in range(st[c], st[c + 1]):
				var art := ix[e * 4 + 1]; var na := str(n._arten[art].name); var laub := LAUB.has(na); if not laub and not (na.begins_with("hecke") or na.begins_with("busch")): continue
				var k: AABB = (n._netz[art][0] as Mesh).get_aabb(); k = AABB(k.position + k.size * Vector3(.06, 0, .06), k.size * Vector3(.88, .97, .88))
				for i in range(ix[e * 4 + 2], ix[e * 4 + 2] + ix[e * 4 + 3]):
					var o := i * 16; if absf(d[o + 3] - p.x) > weit or absf(d[o + 11] - p.z) > weit: continue
					var t := Transform3D(Vector3(d[o], d[o + 4], d[o + 8]), Vector3(d[o + 1], d[o + 5], d[o + 9]), Vector3(d[o + 2], d[o + 6], d[o + 10]), Vector3(d[o + 3], d[o + 7], d[o + 11])); if laub: _lb.append([t.affine_inverse(), LAUB[na]])
					else: _bu.append([t.affine_inverse(), k, t * k.get_center()])

# ---------------------------------------------------------------- Helm
## Augenhoehe im Moped: folgt dem Kopf des Fahrers (lehnt sich im Wheelie zurueck, duckt sich bei Tempo), aber traege, damit nichts zittert
var _tacho_n := 0.0
func _augen(ersatz: Vector3, g: float) -> Vector3:
	var ri: Variant = bike.get("rider")
	if not is_instance_valid(_skel) and is_instance_valid(ri): var l: Array = (ri as Node).find_children("*", "Skeleton3D", true, false); _skel = l[0] if not l.is_empty() else null; _skel_k = _skel.find_bone("head") if _skel else -1
	var ziel := ersatz; if is_instance_valid(_skel) and _skel_k >= 0 and _skel.is_inside_tree(): ziel = bike.global_transform.affine_inverse() * (_skel.global_transform * _skel.get_bone_global_pose(_skel_k)).origin + Vector3(0, .045, -.105)
	var neben: float = ri.schieben_k if is_instance_valid(ri) and ri.get("schieben_k") != null else 0.0      # schiebt das Moped: die Augen laufen links daneben mit
	if not ziel.is_finite() or ziel.distance_to(ersatz) > .6 + neben: ziel = ersatz
	ziel.x *= smoothstep(0.0, 1.0, neben); _auge = ziel if _neu or not _auge.is_finite() else _auge.lerp(ziel, 1.0 - exp(-g * 7.0)); return _auge
## So viel muss der Blick tiefer, damit der Tacho unten ins Bild kommt (haengt von Moped, Kopfhoehe und Sichtfeld ab)
func _tacho_nick(auge: Vector3, g: float) -> float:
	var m: Node3D = bike.visual.kn.get("speedo") if bike.get("visual") and bike.visual.get("kn") is Dictionary else null
	var soll := 0.0; if m: var t: Vector3 = bike.global_transform.affine_inverse() * m.global_position; soll = clampf(atan2(auge.y - t.y, maxf(auge.z - t.z, .05)) - .285 - atan(.86 * tan(deg_to_rad(_fov * .5))), 0.0, .16)
	_tacho_n = soll if _neu else lerpf(_tacho_n, soll, 1.0 - exp(-g * 2.0)); return _tacho_n
var _hb_z := Quaternion.IDENTITY
## Durch die eigenen Augen, hinten sitzend: am Helm des Fahrers vorbei, Maus und Stick schauen frei herum
func _helm_hinten(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var f := gast; var k: Vector3 = x.affine_inverse() * (f.global_transform * (f.P[f.bi.head] as Vector3)); k += Vector3(signf(k.x if absf(k.x) > .01 else 1.0) * .07, .10, -.10); _gast_e = k if _neu else _gast_e.lerp(k, 1.0 - exp(-g * 9.0)); if _neu: _hb = x.basis.orthonormalized(); _fov = _weit(true)
	var e := x.basis.orthonormalized().get_euler(EULER_ORDER_YXZ); var roll := e.z * (.08 if bool(Game.settings.get("ruhiger_horizont", false)) else clampf(float(Game.settings.get("kamera_mitlegen", .5)), 0.0, 1.0) * .8); _nachdrehen(Basis.from_euler(Vector3((e.x * .58 if absf(e.x) < 1.2 else e.x * .9) - .10, e.y - float(st.lean) * .20, roll), EULER_ORDER_YXZ), 12.0, g)
	var dreh := clampf(_frei.x, -2.3, 2.3) * (1.0 - _rueck) + 2.75 * smoothstep(0.0, 1.0, _rueck)
	cam.global_transform = Transform3D(_hb * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -_frei.y * .8), x * _gast_e + _ruhig(x, .8)); _fov = lerpf(_fov, _weit(true), 1.0 - exp(-dt * 3.0)); cam.fov = _fov; cam.near = .035; _tiefe(0, 0, 0, 0, 0)
## Blick weich nachfuehren, in kleinen festen Schritten zum mitwandernden Ziel (gleich bei jeder Bildrate)
func _nachdrehen(ziel: Basis, k: float, g: float) -> void:
	var z := Quaternion(ziel.orthonormalized()); if _neu: _hb = ziel.orthonormalized(); _hb_z = z; return
	var q := Quaternion(_hb.orthonormalized()); var n := maxi(1, ceili(g / SCHRITT)); var f := 1.0 - exp(-k * g / n)
	for i in n: q = q.slerp(_hb_z.slerp(z, float(i + 1) / n), f)
	_hb = Basis(q); _hb_z = z
func _helm(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var m: Node3D = null; if bike.get("visual") and bike.visual.has_method("marker"): m = bike.visual.marker("cam_fp")
	var lo := _augen(bike.global_transform.affine_inverse() * m.global_position + Vector3(0, .13, -.08) if m else Vector3(0, 1.51, .11), g); var a := x.basis.inverse() * _acc; var ziel := Vector3(clampf(-a.x * .0035, -.05, .05), clampf(-a.y * .0030, -.055, .055), clampf(-a.z * .0060, -.08, .08)); if _neu: _kopf = ziel; _kopfv = Vector3.ZERO; _hb = x.basis.orthonormalized(); _fov = _weit(true)
	for i in 3: var r := _feder(_kopf[i], _kopfv[i], ziel[i], 2.6, .55, g); _kopf[i] = clampf(r.x, -.11, .11); _kopfv[i] = r.y
	var tm: Node3D = bike.visual.kn.get("speedo") if bike.get("visual") and bike.visual.get("kn") is Dictionary else null      # Tacho zu nah unter den Augen (E Ride, Stummellenker): Kopf etwas zurueck, statt noch tiefer zu schauen
	if tm: var t: Vector3 = bike.global_transform.affine_inverse() * tm.global_position; lo.z += clampf(t.z + (lo.y - t.y) / tan(.445 + atan(.86 * tan(deg_to_rad(_fov * .5)))) - lo.z, 0.0, .09)
	# Blick haelt den Horizont halb, schaut in die Kurve
	var wh := clampf(_whe.x, 0.0, 1.0); var e := x.basis.orthonormalized().get_euler(EULER_ORDER_YXZ); var ruhig := bool(Game.settings.get("ruhiger_horizont", false)); var nick := e.x * (.30 if ruhig else .58) if absf(e.x) < 1.2 else e.x * .9; var roll := e.z * (.08 if ruhig else clampf(float(Game.settings.get("kamera_mitlegen", .5)), 0.0, 1.0) * .8); if bool(st.airborne) and absf(e.x) > .6 or bool(st.crashed): nick = e.x; roll = e.z
	var sp := absf(float(st.speed)); var kurve := clampf(-float(st.lean) * .34 - float(st.steer) * .5 * clampf(1.0 - sp / 12.0, 0.0, 1.0), -.55, .55); var b := Basis.from_euler(Vector3(nick - .285 - _tacho_nick(lo, g) * (1.0 - wh) + .11 * wh + _kopfv.y * .02, e.y + kurve, roll), EULER_ORDER_YXZ); _nachdrehen(b, 14.0, g)
	var dreh := clampf(_frei.x, -2.2, 2.2) * (1.0 - _rueck) + 2.75 * smoothstep(0.0, 1.0, _rueck); lo += Vector3(-.38 * signf(dreh), .07, -.06) * smoothstep(1.1, 2.3, absf(dreh));      # nach hinten: Kopf zur Seite, sonst schaut man in die eigene Jacke
	cam.global_transform = Transform3D(_hb * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -_frei.y * .8), x * (lo + _kopf + Vector3(0, .012, .05) * _kick) + _ruhig(x, .8)); _fov = lerpf(_fov, _weit(true) + 6.0 * clampf(sp / 28.0 + .3 * float(st.nitro), 0.0, 1.0), 1.0 - exp(-dt * 3.0)); cam.fov = _fov + 3.5 * _kick; cam.near = .035; _tiefe(0, 0, 0, 0, 0)

## Hals und Arme schlucken Bodenwellen: so viel bleibt das Auge ruhig, waehrend das Moped wippt
func _ruhig(x: Transform3D, anteil: float) -> Vector3: return Vector3.UP * clampf(_y - _ank.y, -.035, .035) * anteil if _ank.is_finite() and _ank.distance_to(x.origin) < 2.0 else Vector3.ZERO

## Kamera am Lenker festgeschraubt: Tacho und Vorderrad im Bild, legt sich voll mit in die Kurve. Sitzt der Tacho tief hinter dem Lenker (Schwalbe, Star, Habicht), schaut sie von weiter oben darueber
func _lenker(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var m: Node3D = null; if bike.get("visual") and bike.visual.has_method("marker"): m = bike.visual.marker("speedo")
	var lo := bike.global_transform.affine_inverse() * m.global_position if m else Vector3(0, .98, -.36); var tief := clampf((.955 - lo.y) / .065, 0.0, 1.0); lo = Vector3(0, lo.y + .20 + .09 * tief, lo.z + .33 - .06 * tief); var a := x.basis.inverse() * _acc; var ziel := Vector3(0, clampf(-a.y * .0011, -.022, .022), clampf(-a.z * .0016, -.02, .02)); if _neu: _kopf = ziel; _kopfv = Vector3.ZERO; _hb = x.basis.orthonormalized(); _fov = _weit(true) + 4.0
	for i in 3: var r := _feder(_kopf[i], _kopfv[i], ziel[i], 5.5, .42, g); _kopf[i] = clampf(r.x, -.04, .04); _kopfv[i] = r.y
	var b := x.basis.orthonormalized() * Basis.from_euler(Vector3(-.20 - .13 * tief + _kopfv.y * .035, -float(st.steer) * .42 - clampf(float(st.lean), -.8, .8) * .16, 0)); _nachdrehen(b, 20.0, g); var sp := absf(float(st.speed)); var hh := _hb
	var mit := .15 if bool(Game.settings.get("ruhiger_horizont", false)) else lerpf(.3, 1.0, clampf(float(Game.settings.get("kamera_mitlegen", .5)), 0.0, 1.0)); _roll = _zieh(_roll, 1.0 if st.airborne or st.crashed else mit, 5.0, g) if not _neu else Vector2(mit, 0)      # so viel Schraeglage macht der Horizont mit
	if absf(_hb.get_euler(EULER_ORDER_YXZ).x) < 1.1: var e := _hb.get_euler(EULER_ORDER_YXZ); hh = Basis.from_euler(Vector3(e.x, e.y, e.z * _roll.x), EULER_ORDER_YXZ)
	var dreh := _frei.x * (1.0 - _rueck) + PI * smoothstep(0.0, 1.0, _rueck); lo += Vector3(0, .15, -.36) * smoothstep(.7, 2.0, absf(wrapf(dreh, -PI, PI)))      # beim Umschauen vor den Lenker, sonst steckt die Kamera im Fahrer
	cam.global_transform = Transform3D(hh * Basis(Vector3.UP, dreh) * Basis(Vector3.RIGHT, -_frei.y * .8), x * (lo + _kopf) + _ruhig(x, .5)); _fov = lerpf(_fov, _weit(true) + 4.0 + 6.0 * clampf(sp / 28.0 + .3 * float(st.nitro), 0.0, 1.0), 1.0 - exp(-dt * 3.0)); cam.fov = _fov + 3.0 * _kick; cam.near = .035; _tiefe(0, 0, 0, 0, 0)

# ---------------------------------------------------------------- Kino: Streckenkameras, Mitfahrt, Umkreisen bei Tricks
func _kino(x: Transform3D, st: Variant, g: float, dt: float) -> void:
	var p := x.origin + Vector3.UP * .75; var v := _vz; var sp := Vector2(v.x, v.z).length(); var trick := bool(st.airborne) and float(st.air_time) > .3 or bool(st.crashed); var neu := _k.is_empty() or _neu; var war := not _k.is_empty() and str(_k.art) == "hinten"
	if not neu and _k.art == "hinten":                # kein Platz fuer Kino: so lange von hinten zuschauen
		_k.t += dt; if _k.t < 3.0 or sp < 1.5 and _k.t < 12.0: _verfolger(x, st, g, dt); return
		neu = true
	if not neu:
		_k.t += dt; var d := cam.global_position.distance_to(p); if _k.art == "strecke": neu = d > float(_k.max) and _k.t > 1.2 or _k.t > 9.0 or (_verdeckt(cam.global_position, p) and _zaehle(g)) or (sp < 1.5 and _k.t > 4.0)
		else: neu = _k.t > float(_k.dauer) or (_k.art == "seite" and _verdeckt(cam.global_position, p) and _zaehle(g))
		if trick and _k.art == "strecke" and d > 14.0 and _k.t > .8: neu = true
	if neu: _kino_neu(p, x, v, sp, trick)
	if _k.art == "hinten": _neu = _neu or not war; _verfolger(x, st, g, dt); return
	var pos: Vector3 = _k.pos; var ziel := p + v * .06; var d2 := 5.0; var fz := 40.0
	match _k.art:
		"strecke": pos += (_k.fahrt as Vector3) * float(_k.t); fz = rad_to_deg(2.0 * atan(float(_k.gross) / maxf(pos.distance_to(p), .5)))
		"kreis": _k.w += dt * float(_k.tempo); pos = p + Vector3(cos(_k.w) * _k.r, float(_k.h), sin(_k.w) * _k.r); fz = 46.0
		"seite": _k.gier = lerp_angle(float(_k.get("gier", _flach(x).basis.get_euler().y)), atan2(-v.x, -v.z) if sp > 2.5 else _flach(x).basis.get_euler().y, 1.0 - exp(-g * 5.0)); var b := Basis(Vector3.UP, float(_k.gier)); pos = p + b * (_k.weg as Vector3) + b * Vector3(0, 0, -1.0) * sin(_k.t * .5) * .5; fz = float(_k.fov)
	var bo := _boden(pos) + .22; pos.y = maxf(pos.y, bo) if bo - pos.y < 6.0 else pos.y; if _k.art != "strecke": _k.weich = pos - p if neu or not _k.has("weich") else (_k.weich as Vector3).lerp(pos - p, 1.0 - exp(-g * 12.0)); pos = _frei_stellen(p, p + (_k.weich as Vector3), g); bo = _boden(pos) + .25; if bo > pos.y and bo - pos.y < 3.0: pos.y = bo
	if _k.art != "strecke": if _wand < .62: _k.zeng = float(_k.get("zeng", 0.0)) + g; if float(_k.zeng) > .5 or _wand < .3: _k = {art = "hinten", t = 0.0, pos = p}; _neu = true; _verfolger(x, st, g, dt); return
	var u := Vector2(_rausch.get_noise_2d(_t * .55, 3.0), _rausch.get_noise_2d(_t * .55, 91.0)) * .018; _blick = _blick.lerp(u, .2); var bs := Basis.looking_at(ziel - pos, Vector3.UP) * Basis.from_euler(Vector3(_blick.y, _blick.x, _blick.x * .5)); if not neu and _k.art == "strecke": bs = Basis(Quaternion(cam.global_basis.orthonormalized()).slerp(Quaternion(bs.orthonormalized()), 1.0 - exp(-g * 13.0)))
	cam.global_transform = Transform3D(bs, pos); cam.near = .06; fz = clampf(fz, 9.0, 58.0); _fov = fz if neu else lerpf(_fov, fz, 1.0 - exp(-dt * 4.0)); cam.fov = _fov; d2 = pos.distance_to(p); var tele := clampf(1.0 - _fov / 58.0, 0.0, 1.0); _tiefe(d2 + 2.0 + d2 * .12, 6.0 + d2 * 1.6, maxf(d2 * .55 - .8, 0.0), d2 * .35, .015 + .055 * tele)
func _zaehle(g: float) -> bool: _k.zu = float(_k.get("zu", 0.0)) + g; return _k.zu > .55
func _verdeckt(a: Vector3, b: Vector3) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return false
	_rq.from = a; _rq.to = b; var r := not w.direct_space_state.intersect_ray(_rq).is_empty() or _busch(b, a) < .97 or _im_auto(w.direct_space_state, a); if not r: _k.zu = 0.0
	return r
func _kino_neu(p: Vector3, x: Transform3D, v: Vector3, sp: float, trick: bool) -> void:
	if trick or sp < 1.5:
		_k = {art = "kreis", t = 0.0, w = _r.randf() * TAU, tempo = (.9 if trick else .22) * (1.0 if _r.randf() > .5 else -1.0), r = _r.randf_range(3.4, 4.8) + (1.1 if Wagen.ist(bike) else 0.0), h = _r.randf_range(-.35, .8), dauer = 2.2 if trick else 11.0, pos = p}
		if not trick and not _rundum(p, 3.0): _k = {art = "hinten", t = 0.0, pos = p}
		return
	var vor := v.normalized(); var sei := vor.cross(Vector3.UP).normalized(); var erst := _k_erst; _k_erst = false      # nach dem Umschalten zuerst eine Mitfahrt: kein harter Sprung
	if erst or _r.randf() < .36:
		var s := 1.0 if _r.randf() > .5 else -1.0; if erst and cam: var q := _flach(x).affine_inverse() * cam.global_position; s = signf(q.x) if absf(q.x) > .4 else s      # auf der Seite bleiben, auf der die Kamera schon ist
		var wahl: Array = [[Vector3(s * 2.3, -.25, -.7), 44.0], [Vector3(s * 1.5, -.42, 1.7), 50.0], [Vector3(s * .9, .1, -2.6), 42.0], [Vector3(s * 3.4, .9, .6), 38.0]][_r.randi() % 4]; _k = {art = "seite", t = 0.0, weg = (wahl[0] as Vector3) * (Vector3(1.55, 1, 1.4) if Wagen.ist(bike) else Vector3.ONE), fov = wahl[1], dauer = _r.randf_range(3.5, 6.0), pos = p}
		if not _verdeckt(p + Basis(Vector3.UP, atan2(-v.x, -v.z)) * (wahl[0] as Vector3), p): return
		if erst: _k = {art = "hinten", t = 0.0, pos = p}; return
	for i in 14:
		var w := clampf(sp * _r.randf_range(1.1, 2.1), 9.0, 46.0); var q := p + vor * w; var ri := Geo.road_near(Vector2(q.x, q.z), 26.0); var br := 3.2
		if not ri.is_empty(): q = Vector3(ri.pos.x, q.y, ri.pos.y); br = 3.4
		var s := 1.0 if _r.randf() > .5 else -1.0; var ho: float = [.28, .55, 1.5, 3.8][_r.randi() % 4]; q += sei * s * (br + _r.randf_range(.3, 4.5)); q.y = _boden(q) + ho; if absf(q.y - p.y) > 14.0: continue
		_k = {art = "strecke", t = 0.0, pos = q, max = maxf(w * 1.35, 24.0), gross = _r.randf_range(1.2, 2.5) * (1.35 if Wagen.ist(bike) else 1.0), fahrt = vor * _r.randf_range(-.4, .8) + Vector3.UP * _r.randf_range(-.03, .10)}; if _platz_da(q) and not _verdeckt(q, p): return
	_k = {art = "hinten", t = 0.0, pos = p}

## Ist ringsum so viel Platz?
func _rundum(p: Vector3, m: float) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return true
	for i in 6: _rq.from = p; _rq.to = p + Basis(Vector3.UP, i * TAU / 6.0).z * m; if not w.direct_space_state.intersect_ray(_rq).is_empty(): return false
	return true
func _platz_da(p: Vector3) -> bool:
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return true
	_aq.collision_mask = 11; _aq.transform = Transform3D(Basis(), p); return w.direct_space_state.intersect_shape(_aq, 1).is_empty()

# ---------------------------------------------------------------- Ruetteln
func _wackeln() -> float: return clampf(float(Game.settings.get("shake", .25)), 0.0, 1.0)
## Von aussen: echte Schlaege (Sturz, harter Aufprall) und ab 30 km/h ein ganz feines Zittern der Strasse, auf Asphalt bei 50 etwa ein Bildpunkt, bei 80 zwei bis drei. Fast nur hoch und runter, wie eine echte Strasse: seitlich gedreht wuerde es das ruhige Nachziehen in der Kurve stoeren. Am Lenker und im Helm mehr. Der Motor ruettelt nirgends
func _ruetteln(st: Variant, sp: float, dt: float) -> void:
	var stark := _wackeln(); if stark <= .01: return
	var innen := mode in ["helm", "lenker"]; var bo := str(st.surface_r); var da := bool(st.contact_r); var rau: float = 0.0 if not da else float({cobble = .55, gravel = .42, dirt = .34, forest = .42, grass = .30, asphalt = .03, concrete = .05}.get(bo, .05)) if innen else 0.0 if bool(Game.settings.get("ruhig", false)) else float({cobble = 1.9, gravel = 1.7, dirt = 1.6, forest = 1.8, grass = 1.5, asphalt = 1.0, concrete = 1.1}.get(bo, 1.0))
	_rau = lerpf(_rau, rau, 1.0 - exp(-dt * 6.0)); _trau = lerpf(_trau, _trauma, 1.0 - exp(-dt * (24.0 if _trauma > _trau else 60.0)))
	var k := {helm = .55, lenker = 1.1, kino = .12, nah = .7, tief = .8, seite = .22}.get(mode, .6) as float; var fahrt := _rau * clampf(sp / 16.0, 0.0, 1.0) * .10 + pow(clampf(sp / 30.0, 0.0, 1.2), 3.0) * .03 if innen else _rau * .16 * pow(clampf((sp - 7.0) / 18.0, 0.0, 1.3), 1.3); var s := (_trau * _trau + fahrt) * stark * k; if s < .0008: return
	var hart := innen or _trau > .15; var t := _t * (13.0 if hart else 7.5); var n := func(i: float) -> float: return _rausch.get_noise_2d(t, i * 57.0) * 1.6
	cam.global_transform = Transform3D(cam.global_basis * Basis.from_euler(Vector3(n.call(1.0) * .060, n.call(2.0) * (.045 if hart else .008), n.call(3.0) * .060) * s), cam.global_position + cam.global_basis * Vector3(n.call(4.0), n.call(5.0), 0.0) * s * .11)

## Schaerfentiefe ueber die gemeinsame Belichtung. staerke 0 = aus
func _tiefe(fern: float, fern_weich: float, nah: float, nah_weich: float, staerke: float) -> void:
	var s := _sky(); if s == null or not s.has_method("attribute"): return
	var a: CameraAttributesPractical = s.attribute(); var an := staerke > .002 and str(s.preset) != "niedrig"; if a.dof_blur_far_enabled != an: a.dof_blur_far_enabled = an; a.dof_blur_near_enabled = an
	if an: a.dof_blur_far_distance = fern; a.dof_blur_far_transition = fern_weich; a.dof_blur_near_distance = nah; a.dof_blur_near_transition = maxf(nah_weich, .05); a.dof_blur_amount = staerke

# ---------------------------------------------------------------- Fotomodus
func foto(an: bool) -> void:
	if an == _foto or bike == null: return
	_foto = an; bike.set_meta(&"foto", an); var p := _post(); var s := _sky()
	if an:
		_f_pause = get_tree().paused; if not _online(): get_tree().paused = true
		_maus_foto(true); _kopf_weg(false); _f_pos = cam.global_position; _f_dreh = cam.global_basis.get_euler(EULER_ORDER_YXZ); _f_fov = clampf(cam.fov, 14.0, 80.0); _f_v = Vector3.ZERO; _f_blende = .35; _f_auto = true; _f_weg = 6.0; if p: p.setze("scharf", 1.0)
		if s: RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_HIGH, true); RenderingServer.camera_attributes_set_dof_blur_bokeh_shape(RenderingServer.DOF_BOKEH_CIRCLE)
		_f_hud = []; for n in get_tree().get_nodes_in_group("hud"): if n.get("visible") == true: n.visible = false; _f_hud.append(n)
		_ui_bauen()
	else:
		if not _online(): get_tree().paused = _f_pause
		_maus_foto(false); _kopf_weg(mode == "helm"); _neu = true; if p: p.setze("scharf", 0.0)
		RenderingServer.camera_attributes_set_dof_blur_quality(RenderingServer.DOF_BLUR_QUALITY_MEDIUM, false); if _f_ui: _f_ui.queue_free(); _f_ui = null
		for n in _f_hud: if is_instance_valid(n): n.visible = true
	foto_modus.emit(an)
## Wer gerade in einem anderen Fenster ist, behaelt seine Maus (core/fokus.gd)
func _maus_foto(an: bool) -> void:
	var F := load("res://scripts/core/fokus.gd") as GDScript; if an: _f_maus = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if F.weg or F.frei else (Input.MOUSE_MODE_CAPTURED if an else _f_maus)
func _foto_eingabe(e: InputEvent) -> void:
	var e2 := false
	if e is InputEventMouseMotion: _f_dreh.y -= e.relative.x * .0022 * _f_fov / 55.0; _f_dreh.x = clampf(_f_dreh.x - e.relative.y * .0022 * _f_fov / 55.0, -1.5, 1.5); e2 = true
	elif e is InputEventMouseButton and e.pressed:
		e2 = true
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP: _f_fov = maxf(_f_fov * .94, 8.0)
			MOUSE_BUTTON_WHEEL_DOWN: _f_fov = minf(_f_fov * 1.06, 100.0)
			MOUSE_BUTTON_LEFT: _bild_speichern()
			MOUSE_BUTTON_RIGHT: _f_auto = not _f_auto
			_: e2 = false
	elif e.is_action_pressed("foto") or e.is_action_pressed("pause"): foto(false); e2 = true
	elif e is InputEventKey and e.pressed:
		e2 = true
		match e.physical_keycode:
			KEY_ENTER, KEY_SPACE: _bild_speichern()
			KEY_F: _f_blende = 0.0 if _f_blende > .9 else _f_blende + .25
			KEY_TAB: _f_weg = 0.0 if _f_weg > 0.0 else 9999.0
			_: e2 = false
	elif e is InputEventJoypadButton and e.pressed:
		e2 = true
		match e.button_index:
			JOY_BUTTON_A: _bild_speichern()
			JOY_BUTTON_X: _f_blende = 0.0 if _f_blende > .9 else _f_blende + .25
			JOY_BUTTON_B: foto(false)
			_: e2 = false
	if e2: get_viewport().set_input_as_handled()
func _taste(k: Key) -> float: return 1.0 if Input.is_physical_key_pressed(k) else 0.0
func _foto_bild(dt: float) -> void:
	var w := Vector3(_taste(KEY_D) - _taste(KEY_A), _taste(KEY_E) - _taste(KEY_Q), _taste(KEY_S) - _taste(KEY_W)) + Vector3(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)); if w.length() < .2: w = Vector3.ZERO
	var r := _stick(); _f_dreh.y -= r.x * dt * 1.6; _f_dreh.x = clampf(_f_dreh.x - r.y * dt * 1.2, -1.5, 1.5); _f_dreh.z = clampf(_f_dreh.z + (_taste(KEY_X) - _taste(KEY_Y) - _taste(KEY_Z)) * dt * .6, -1.2, 1.2)
	var b := Basis.from_euler(_f_dreh, EULER_ORDER_YXZ); _f_v = _f_v.lerp(b * w * (9.0 if Input.is_physical_key_pressed(KEY_SHIFT) else (.5 if Input.is_physical_key_pressed(KEY_CTRL) else 2.4)), 1.0 - exp(-dt * 7.0)); _f_pos += _f_v * dt
	var o := bike.global_position; if _f_pos.distance_to(o) > 60.0: _f_pos = o + (_f_pos - o).normalized() * 60.0
	_f_pos.y = maxf(_f_pos.y, _boden(_f_pos) + .06) if absf(_boden(_f_pos) - _f_pos.y) < 6.0 else _f_pos.y; cam.global_transform = Transform3D(b, _f_pos); cam.fov = _f_fov; cam.near = .03; _f_fokus = _fokus() if _f_auto else _f_fokus; _tiefe(_f_fokus + .5 + _f_fokus * .08, .6 + _f_fokus * 1.1, maxf(_f_fokus * .72 - .35, .02), _f_fokus * .3, _f_blende * .16)
	_f_weg -= dt; if _f_ui: _f_ui.visible = _f_weg > 0.0; _f_ui.werte = "Zoom %d°   Unschärfe %d %%   Schärfe %s m%s" % [roundi(_f_fov), roundi(_f_blende * 100.0), ("%.1f" % _f_fokus).replace(".", ","), "" if _f_auto else ", fest"]
func _fokus() -> float:
	var a := bike.global_position + Vector3.UP * .75; var l := (a - _f_pos); var d := l.normalized().dot(-cam.global_basis.z); if d > cos(deg_to_rad(_f_fov * .55)): return maxf(l.length(), .3)
	var w := bike.get_world_3d(); if w == null or w.direct_space_state == null: return _f_fokus
	_rq.from = _f_pos; _rq.to = _f_pos - cam.global_basis.z * 200.0; var r := w.direct_space_state.intersect_ray(_rq); return _f_pos.distance_to(r.position) if not r.is_empty() else 60.0
var _f_packt := false                                                       ## ein Foto wird gerade gespeichert
func _bild_speichern() -> void:
	if _f_packt: return
	_f_packt = true
	var an := _f_ui.visible if _f_ui else false; if _f_ui: _f_ui.visible = false
	await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw; DirAccess.make_dir_recursive_absolute("user://fotos"); var z := Time.get_datetime_dict_from_system(); var pf := "user://fotos/heimsheim_%04d%02d%02d_%02d%02d%02d.png" % [z.year, z.month, z.day, z.hour, z.minute, z.second]; var im := get_viewport().get_texture().get_image()
	if _f_ui: _f_ui.visible = an
	if im == null: _f_packt = false; return
	var k := WorkerThreadPool.add_task(im.save_png.bind(pf), false, "Foto")                         # PNG packen dauert, je nach Bildgroesse, eine Viertelsekunde und mehr: im Hintergrund
	while not WorkerThreadPool.is_task_completed(k): await get_tree().process_frame
	Faeden.warte(k); _f_packt = false
	foto_gemacht.emit(pf); Events.toast.emit("Foto gespeichert", "Es liegt im Ordner „fotos“ bei deinem Spielstand.", "ok")
func _ui_bauen() -> void:
	_f_ui = (load("res://scripts/ui/foto_tafel.gd") as GDScript).new(); add_child(_f_ui)          # Aussehen: ui/foto_tafel.gd
	_f_weg = 8.0
