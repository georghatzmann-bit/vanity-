extends Node3D
## ADMIN, WIRKUNGEN AM SPIELER. net/admin.gd ruft (Befehle: net/admin_liste.gd):
##   an(id, d)      d = {id, ziel, wert, sek, von, same, ort, bei, nach}      aus(id, ziel) Zeit um oder abgebrochen      alles_aus() Runde verlassen, Hauptmenue
## ZWEI HAELFTEN
##   1. MEIN KOERPER (nur wenn ich gemeint bin). Rakete, Ballon und Kaefig nehmen das Moped in den GRIFF: geparkt + eingefroren wie beim Abstellen, jeder Takt setzt die Lage. Zu Fuss wird die Figur gesetzt.
##      Es gibt immer nur EINEN Griff. Losgelassen wird nur ueber _lass_los(): bike.teleport() oder zufuss._versetze() auf einen freien Fleck. Damit steht das Moped danach immer frei und normal da.
##      Setzt jemand anderes das Moped um (Auftrag, Schnellreise), laesst der Griff sofort los. Verkehrt, Turbo und Mond gelten je Takt, solange die Sache laeuft, und sind im selben Takt wieder weg.
##   2. WAS MAN SIEHT (class Schau, je Spieler eine): Raketen, Fallschirm, Ballonkopf, Kaefig, Groesse, dicker Kopf. Das wird JEDES BILD aus der Liste der laufenden Sachen gerechnet, nicht einmal beim Start gesetzt:
##      Wer erst spaeter ins Bild kommt oder ein neues Modell bekommt, sieht trotzdem richtig aus. Bei Mitspielern sagt ihre Bewegung, ob gerade die Rakete brennt oder der Schirm offen ist.
## Nichts davon zaehlt als Unfall, macht etwas kaputt oder geht in den Spielstand.
const Modelle := preload("res://scripts/fx/admin_modelle.gd")
const Raeume := preload("res://scripts/shop/raeume.gd")
const KOERPER := ["rakete", "ballon", "kaefig", "eis"]
const DAUERND := ["rakete", "ballon", "kaefig", "verkehrt", "winzig", "riesig", "dickkopf", "turbo", "mond", "eis", "glatteis", "halt"]          ## halt = steht still fuer das Live-Event, ohne Bild
const NAMEN := {rakete = "Rakete", ballon = "Ballon", kaefig = "Käfig", umwerfen = "Umwerfen", hierher = "Herholen", treffpunkt = "Treffpunkt", eis = "Einfrieren", hopser = "Hopser", schub = "Anschub", sterne = "Polizei"}
const HOCH := 25.0                    ## m, so hoch geht die Rakete
const SCHWEBE := 4.0                  ## m, so hoch schwebt der Ballon
const GROSS := {winzig = .45, riesig = 1.8}
const KOPF := 1.95
const MOND := .22                     ## Anteil der Schwerkraft
const GRIP := .30                     ## Haftung auf Glatteis
const ORTE := {markt = "marktplatz", mcd = "mcdonalds", esso = "esso"}
const FEST := 3                       ## Ebenen: Boden und Haeuser
var _an := {}                         ## "id/ziel" -> d
var _nr := 0                          ## laufende Nummer, die neueste Sache gewinnt
var _schau := {}                      ## Spieler -> Schau
# ---- Griff
var _kid := ""; var _ph := ""; var _t := 0.0; var _danach := ""; var _eile := false
var _griff := false; var _zu_fuss := false; var _b: RigidBody3D; var _f: Node3D
var _p := Vector3.ZERO; var _gier := 0.0; var _nick := 0.0; var _roll := 0.0; var _v := Vector3.ZERO; var _start := Vector3.ZERO; var _start_gier := 0.0; var _oben := 0.0; var _letzt := Vector3.ZERO; var _q0 := Quaternion.IDENTITY; var _ein := 1.0; var _luft_t := 0.0; var _pr := 0.0; var _lenkt := 0.0
var _sig := 0                         ## was die eigene Schau zeigt: 0 nichts, 1 Raketen zuenden, 2 steigt, 3 am Schirm
# ---- Turbo, verkehrt, Sterne
var _tm: Object; var _tb: Node; var _tw := {}; var _tsperre := false; var _lb: Node; var _stern_t := 0.0

func _init() -> void: name = "admin_spieler"; process_mode = Node.PROCESS_MODE_PAUSABLE; process_priority = 400; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
func _exit_tree() -> void: alles_aus()

# ================================================================ Von net/admin.gd
func an(id: String, d: Dictionary) -> void:
	var ziel := int(d.get("ziel", 0)); _nr += 1
	if id in DAUERND: var e := d.duplicate(); e.nr = _nr; _an["%s/%d" % [id, ziel]] = e
	if not _mich(d): return
	match id:
		"rakete", "ballon", "kaefig", "eis", "halt": if not (bool(d.get("nach", false)) and (id == "rakete" or float(d.get("sek", 9.0)) < 3.0)): _koerper_an(id)
		"umwerfen": _umwerfen()
		"verkehrt": pass          # die Ansage macht ui/admin_tafel.gd
		"volltank": _volltank()
		"geld": _geld(int(d.get("wert", 0)) if d.get("wert") != null else 0)
		"sterne": _sterne(str(d.get("wert", "weg")))
		"hierher": _hierher(d)
		"treffpunkt": _treffpunkt(str(d.get("wert", "markt")))
		"hopser": _stoss(Vector3.UP * 6.2, id)
		"schub": _stoss(Vector3.FORWARD * 13.0, id)
		"hupen": _hupen(int(d.get("same", 1)))
func aus(id: String, ziel: int) -> void:
	_an.erase("%s/%d" % [id, ziel])
	if _danach == id and not _fuer_mich(id): _danach = ""
	if _kid == id and not _fuer_mich(id): _koerper_aus()
## Alles sofort weg, auch mitten im Flug
func alles_aus() -> void:
	_an.clear(); _danach = ""; _stern_t = 0.0; _koerper_sofort(); _turbo(false); _verkehrt(false); _glatt(false)
	for s: Schau in _schau.values(): s.weg()
	_schau.clear()

func _admin() -> Node: return get_tree().get_first_node_in_group("admin") if is_inside_tree() else null
func _netz() -> Node: return get_tree().get_first_node_in_group("net") if is_inside_tree() else null
func _ich() -> int: var n := _netz(); return int(n.ich) if n and bool(n.online) else 1
func _mich(d: Dictionary) -> bool:
	var a := _admin(); if a and a != self and a.has_method("meint_mich"): return bool(a.meint_mich(d))
	return int(d.get("ziel", 0)) in [0, _ich()]
func _fuer_mich(id: String) -> bool: return _an.values().any(func(d: Dictionary) -> bool: return d.id == id and _mich(d))
func _spieler() -> RigidBody3D: var p: Variant = Game.player; return p if is_instance_valid(p) and p is RigidBody3D and p.is_inside_tree() and bool(p.get("_ready_ok")) and not bool(p.get("remote")) else null
func _figur() -> Node3D: var f: Variant = Game.fuss; return f if is_instance_valid(f) and f.is_inside_tree() and f.get("b") == Game.player else null
func _sys(n: String) -> Node: var w: Variant = Game.world; var s: Variant = w.sys.get(n) if is_instance_valid(w) and w.get("sys") is Dictionary else null; return s if is_instance_valid(s) else null
func _ton(n: String, p: Vector3, vol := 0.0, hoehe := 1.0) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n, p, vol, hoehe)

## Warum er gerade nicht durch die Luft fliegen darf: Menue, Werkstatt, Restaurant, Kontrolle, Zwischenszene. "" = alles frei
func _nicht() -> String:
	var b := _spieler(); if b == null or bool(Game.in_menu): return "aus"
	var u := get_tree().get_first_node_in_group("ui"); var pult: bool = u != null and u.has_method("offen") and bool(u.offen("admin_panel")) and u.stapel.size() == 1          # am Admin-Pult laeuft das Spiel weiter: Der Admin darf auch sich selbst treffen
	if not pult and u and u.has_method("offen") and (bool(u.offen()) or u.has_method("dialog_offen") and bool(u.dialog_offen())): return "menue"
	if not pult and not bool(b.input_enabled): return "szene"
	var f := _figur(); var lauf := f != null and int(f.zustand) != int(f.Z.FAHREN)
	if f and (not (f.halt as Array).is_empty() or int(f.zustand) == int(f.Z.SITZT)): return "haelt"
	if not _griff and bool(b.geparkt) and not lauf: return "geparkt"
	var po := _sys("police"); if po and int(po.phase) == int(po.Ph.KONTROLLE): return "kontrolle"
	if lauf and Raeume.bei(f.global_position) != null: return "innen"
	var s := get_tree().get_first_node_in_group("spaetschicht"); if s and (bool(s.get("_haelt")) or s.has_method("drin") and bool(s.drin())): return "werkstatt"
	return ""
func _geht(id: String) -> bool:
	if _nicht() == "": return true
	Events.toast.emit(str(NAMEN.get(id, "Admin")), "Geht hier gerade nicht.", "info"); return false

# ================================================================ Platz finden
var _rq := PhysicsRayQueryParameters3D.new(); var _sq := PhysicsShapeQueryParameters3D.new(); var _kasten := BoxShape3D.new()
func _ausser() -> Array[RID]:
	var o: Array[RID] = []
	for n: Variant in [Game.player, Game.fuss]: if is_instance_valid(n) and n is CollisionObject3D: o.append((n as CollisionObject3D).get_rid())
	return o
## Boden unter p oder INF
func _boden(p: Vector3, hoch := 1.0, tief := 60.0) -> Vector3:
	_rq.from = p + Vector3.UP * hoch; _rq.to = p - Vector3.UP * tief; _rq.collision_mask = FEST; _rq.exclude = _ausser(); var t := get_world_3d().direct_space_state.intersect_ray(_rq)
	return t.position if not t.is_empty() and (t.normal as Vector3).y > .80 else Vector3.INF
func _echter_boden(p: Vector3) -> bool:                    ## kein Dach, kein Haus
	if _sys("ground") == null or not is_inside_tree() or get_tree().root.get_node_or_null("Geo") == null: return true
	var q := Vector2(p.x, p.z); var S: GDScript = load("res://scripts/jobs/strecke.gd"); return absf(p.y - float(S.hoehe(q))) < 1.3 and not bool(S.im_haus(q, .3))
func _frei(p: Vector3, gier: float) -> bool:
	if _zu_fuss and is_instance_valid(_f): return _f._frei(p)
	var b := _spieler(); return b == null or b.crash._platz_frei(b, p, gier)
func _sieht(a: Vector3, c: Vector3) -> bool: _rq.from = a; _rq.to = c; _rq.collision_mask = 2; _rq.exclude = _ausser(); return get_world_3d().direct_space_state.intersect_ray(_rq).is_empty()
## Naechster freier Fleck um p. Es gibt immer einen: zur Not die Strasse oder der letzte sichere Platz des Mopeds
func _fleck(p: Vector3, gier: float, hoch := 1.0) -> Vector3:
	for r: float in [0.0, .8, 1.6, 2.6, 4.0, 6.0, 9.0, 13.0, 18.0]:
		for i in (1 if r == 0.0 else 12):
			var a := gier + TAU * i / 12.0; var q := _boden(p + Vector3(sin(a), 0, cos(a)) * r, hoch)
			if q != Vector3.INF and (r == 0.0 or absf(q.y - p.y) < 2.5 + r * .15 or hoch > 1.5) and _echter_boden(q) and _frei(q, gier) and (r == 0.0 or r > 6.0 or _sieht(Vector3(p.x, q.y + 1.0, p.z), q + Vector3.UP)): return q
	if _sys("ground") and get_tree().root.get_node_or_null("Geo"):
		var S: GDScript = load("res://scripts/jobs/strecke.gd"); var h: Dictionary = S.halt(Vector2(p.x, p.z), 120.0)
		if not h.is_empty(): return Vector3(h.ort.x, S.hoehe(h.ort), h.ort.y)
	var b := _spieler(); return b.safe_pos if b and b.safe_pos != Vector3.ZERO else _boden(p, 3.0) if _boden(p, 3.0) != Vector3.INF else p
func _kasten_an(p: Vector3, gier: float, k := 1.0) -> void:
	_kasten.size = (Vector3(.7, 1.7, .7) if _zu_fuss else Vector3(1.0, 1.7, 2.3)) * k; _sq.shape = _kasten; _sq.collision_mask = 2; _sq.exclude = _ausser(); _sq.transform = Transform3D(Basis(Vector3.UP, gier), p + Vector3.UP * 1.05)
## So weit kommt er auf dem Weg w, ohne an ein Haus zu stossen (0..1)
func _weg(p: Vector3, gier: float, w: Vector3) -> float:
	if w.length_squared() < 1e-8: return 1.0
	var sp := get_world_3d().direct_space_state; var eng := true
	for k: float in [1.0, .75, .5]:                        # steht er schon ganz nah an der Wand, zaehlt der schmalere Koerper
		_kasten_an(p, gier, k); if sp.intersect_shape(_sq, 1).is_empty(): eng = false; break
	if eng: return 1.0                                     # steckt schon drin (Baum, Schild): dann lieber heraus
	_sq.motion = w; var r := sp.cast_motion(_sq); return r[0] if r.size() else 1.0
func _schieb(w: Vector3) -> void:                          ## bewegt _p, rutscht an Waenden entlang
	if _weg(_p, _gier, w) >= .999: _p += w; return
	for e: Vector3 in [Vector3(w.x, 0, 0), Vector3(0, 0, w.z), Vector3(0, w.y, 0)]:
		if _weg(_p, _gier, e) >= .999: _p += e
		else: _v -= _v * Vector3(signf(absf(e.x)), signf(absf(e.y)), signf(absf(e.z)))

# ================================================================ Der Griff
func _hoehe() -> float: var q := _boden(_p, .6); return _p.y - (q.y if q != Vector3.INF else _start.y)
func _greife() -> bool:
	if _griff: return true
	_b = _spieler(); if _b == null: return false
	_f = _figur(); _zu_fuss = false
	if _f and int(_f.zustand) != int(_f.Z.FAHREN):
		if int(_f.zustand) == int(_f.Z.GESTUERZT) and not bool(_f._vom_moped): _f._aufstehen(_f.global_position, _f.gier)          # gestolpert: gleich wieder auf den Beinen
		if int(_f.zustand) == int(_f.Z.LAUFEN): _zu_fuss = true
		else: _b.teleport(_fleck(_b.global_position, _b.global_rotation.y), _b.global_rotation.y)                                    # steigt gerade auf oder ab, liegt nach einem Sturz: sitzt wieder
	elif bool(_b.st.crashed): _b.teleport(_fleck(_b.global_position, _b.global_rotation.y), _b.global_rotation.y)
	if _zu_fuss: _p = _f.global_position; _gier = _f.gier; _v = _f.velocity; _f.set_physics_process(false); _f.set_process_unhandled_input(false); _f.nahe = false; _f._schild = {}; _f.tempo = 0.0; _f._sprung = false; _f._echt = 0.0
	else:
		_p = _b.global_position; _gier = _b.global_rotation.y; _v = _b._v if _b._v.is_finite() else Vector3.ZERO; _q0 = _b.global_basis.orthonormalized().get_rotation_quaternion()
		var fw := -_b.global_basis.z; if Vector2(fw.x, fw.z).length() > .25: _gier = atan2(-fw.x, -fw.z)
		_b.geparkt = true; _b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; _b.freeze = true; _b.linear_velocity = Vector3.ZERO; _b.angular_velocity = Vector3.ZERO; _b._v = Vector3.ZERO; _b._w = Vector3.ZERO; _b._v_set = Vector3.ZERO; _b._w_set = Vector3.ZERO; _b._dv = Vector3.ZERO; _b._dw = Vector3.ZERO; _b.st.wheelie = false; _b.st.stoppie = false; _b._nitro_f = 0.0; _b.st.nitro = 0.0
	_ein = 0.0; _nick = 0.0; _roll = 0.0; _luft_t = 0.0; _letzt = _p; _griff = true; _start_gier = _gier; _start = _fleck(_p, _gier, .6); _lenkt = 0.0; return true
func _setze(dt: float) -> void:
	_luft_t = _luft_t + dt if _p.y > _start.y + .15 or _ph in ["steigt", "schirm", "schwebt", "runter"] else 0.0
	if _zu_fuss:
		_f.global_position = _p; _f.gier = _gier; _f.velocity = Vector3(0, _v.y if _luft_t > 0.0 else 0.0, 0); _f._luft = _luft_t; _f._fall = 0.0; _f._alt = _p; _f._echt = 0.0; _f.gang.faellt = 9.0 if _v.y > -.5 else clampf(_hoehe() / maxf(-_v.y, .5), 0.0, 9.0)
		_f.st.transform = Transform3D(Basis(Vector3.UP, _gier), _p); _f.st.velocity = _v; _f.st.speed = 0.0; _f.st.airborne = _luft_t > .2
	else:
		_ein = minf(1.0, _ein + dt / .45); var h := (Basis(Vector3.UP, _gier) * Basis(Vector3.RIGHT, _nick) * Basis(Vector3.BACK, _roll)).get_rotation_quaternion(); var x := Transform3D(Basis(_q0.slerp(h, smoothstep(0.0, 1.0, _ein))), _p)
		_b.global_transform = x; _b._tele_x = x; var s: RefCounted = _b.st; s.transform = x; s.velocity = _v; s.speed = 0.0; s.lean = asin(clampf(-x.basis.x.y, -1.0, 1.0)); s.airborne = _luft_t > .1; s.throttle = 0.0; s.brake_light = false
		for r: Object in [_b.wf, _b.wr]: r.w = move_toward(float(r.w), 0.0, dt * 30.0 + absf(float(r.w)) * dt * 1.5); r.angle = fposmod(float(r.angle) + float(r.w) * dt, TAU)          # die Raeder drehen aus
		_b._p_wf = _b.wf.angle; _b._p_wr = _b.wr.angle; _b._n_wf = 0.0; _b._n_wr = 0.0; _b._n_lenk = lerpf(_b._n_lenk, _lenkt, 1.0 - exp(-dt * 6.0)); _b._p_lenk = _b._n_lenk; _b._p_sf = _b.wf.s; _b._p_sr = _b.wr.s; _b.motor.w = lerpf(_b.motor.w, _b.motor._idle if "_idle" in _b.motor and not _b.motor.elektro else 0.0, 1.0 - exp(-dt * 3.0)); if "rpm" in s: s.rpm = _b.motor.w * 9.5492966
	_letzt = _p
## Los und sauber hinstellen. ort = INF: genau da, wo er ist (oder der naechste freie Fleck)
func _lass_los(ort := Vector3.INF) -> void:
	if not _griff: return
	_griff = false; _sig = 0; var da := is_instance_valid(_b) and _b.is_inside_tree()
	if _zu_fuss:
		if is_instance_valid(_f):
			_f.set_physics_process(true); _f.set_process_unhandled_input(true); _f._luft = 0.0
			if _f.is_inside_tree() and int(_f.zustand) == int(_f.Z.LAUFEN): _f._versetze(_fleck(ort if ort != Vector3.INF else _p, _gier), _gier)
	elif da:
		_b.geparkt = false; _b.freeze = false; _b.teleport(_fleck(ort if ort != Vector3.INF else _p, _gier), _gier)
	_b = null; _f = null; _zu_fuss = false
## Hat jemand anderes ihn versetzt? Dann gehoert er uns nicht mehr
func _verloren() -> bool:
	if not is_instance_valid(_b) or _b != Game.player: return true
	if _zu_fuss: return not is_instance_valid(_f) or int(_f.zustand) != int(_f.Z.LAUFEN) or _f.global_position.distance_to(_letzt) > 1.5
	return _b.global_position.distance_to(_letzt) > 1.5 or not bool(_b.geparkt) or _figur() != null and int(_figur().zustand) != int(_figur().Z.FAHREN)
func _gib_auf() -> void:
	if _zu_fuss and is_instance_valid(_f): _f.set_physics_process(true); _f.set_process_unhandled_input(true); _f._luft = 0.0
	elif is_instance_valid(_b) and (_figur() == null or int(_figur().zustand) == int(_figur().Z.FAHREN)): _b.geparkt = false; _b.freeze = false
	_griff = false; _b = null; _f = null; _zu_fuss = false; _kid = ""; _ph = ""; _sig = 0; _danach = ""
func _koerper_sofort() -> void:
	if _griff:
		if _verloren(): _gib_auf()
		else: _lass_los(_start)
	_kid = ""; _ph = ""; _sig = 0; _danach = ""; _eile = false

func _koerper_an(id: String) -> void:
	if _griff and id in ["kaefig", "eis", "halt"] and _hoehe() > .6: _danach = id; _koerper_aus(); _eile = true; return          # erst herunter, dann der Kaefig
	if not _griff:
		if not _geht(id): return
		if id != "rakete" and not _greife(): return
	_kid = id; _t = 0.0; _eile = false; _danach = ""
	match id:
		"rakete":
			_sig = 1; _ph = "zuendet"; _ton("rakete_start", _wo(), 2.0)
		"ballon": _sig = 0; _ph = "schwebt"; _pr = 0.0; _ton("sprung_zisch", _wo(), 0.0, .7)
		"kaefig", "halt": _sig = 0; _ph = "bremst"
		"eis": _sig = 0; _ph = "bremst"; _ton("plastik_bruch", _wo(), 0.0, 1.6)
func _wo() -> Vector3:
	if _griff: return _p
	var i: Variant = Game.ich(); return i.global_position if is_instance_valid(i) else Vector3.ZERO
func _koerper_aus() -> void:
	match _ph:
		"zuendet":
			if _griff: _ph = "schirm"; _sig = 3; _t = 0.0; _eile = true
			else: _kid = ""; _ph = ""; _sig = 0
		"steigt": _gipfel(); _eile = true
		"schirm": _eile = true
		"schwebt": _ph = "runter"; _t = 0.0
		"bremst", "steht": _ph = "hebt"; _t = 0.0

func _physics_process(dt: float) -> void:
	_turbo(_fuer_mich("turbo")); _verkehrt(_fuer_mich("verkehrt")); _glatt(_fuer_mich("glatteis")); if _fuer_mich("mond"): _mond(dt)
	if _stern_t > 0.0: _stern_warten(dt)
	if _griff and _verloren(): _gib_auf(); return
	if _ph == "": return
	_t += dt
	var po := _sys("police") if _griff else null; if po and "_halt_t" in po: po._halt_t = 0.0                         # in der Luft und im Kaefig nimmt ihn keiner fest
	match _ph:
		"zuendet":
			if _griff: _v = _v.lerp(Vector3.ZERO, 1.0 - exp(-dt * 3.0)); _schieb(_v * dt)
			if _t > .75: _hebt_ab()
		"steigt":
			var u := maxf(_oben - _p.y, 0.0); _v.y = minf(_v.y + 15.0 * dt, sqrt(18.0 * u) + .8); _flach(dt, 2.4); _nick = sin(_t * 9.0) * .02; _roll = sin(_t * 7.3) * .03; _schieb_hoch(dt)
			if u < .15 or _t > 5.0: _gipfel()
		"schirm": _am_schirm(dt)
		"schwebt": _schweben(dt)
		"runter": _herunter(dt)
		"bremst":
			var k := maxf(_v.length() - maxf(_v.length() / .28, 9.0) * dt, 0.0); _v = Vector3(_v.x, 0, _v.z).limit_length(k); _schieb(_v * dt); _auf_boden(dt); if _v.length() < .05 and _p.y - _start.y < .03: _v = Vector3.ZERO; _ph = "steht"
		"steht": _v = Vector3.ZERO; _auf_boden(dt)
		"hebt": if _t > .45: _kid = ""; _ph = ""; _lass_los(); return
	if _griff: _setze(dt)
func _flach(dt: float, k: float) -> void: var h := Vector2(_v.x, _v.z) * exp(-dt * k); _v.x = h.x; _v.z = h.y
func _schieb_hoch(dt: float) -> void: _p.y += _v.y * dt; _schieb(Vector3(_v.x, 0, _v.z) * dt)
## Steht auf dem Boden, Laengsneigung wie der Untergrund
func _auf_boden(dt: float) -> void:
	var q := _boden(_p, .8); if q == Vector3.INF: q = _start
	_p.y = lerpf(_p.y, q.y, 1.0 - exp(-dt * 12.0)) if absf(_p.y - q.y) < .5 else maxf(q.y, _p.y - dt * 6.0); _start = _p; _start.y = q.y; _start_gier = _gier; var fw := Vector3(-sin(_gier), 0, -cos(_gier)); var v := _boden(_p + fw * .62, .8); var h := _boden(_p - fw * .62, .8); if v != Vector3.INF and h != Vector3.INF and absf(v.y - h.y) < .8: _nick = lerpf(_nick, atan2(v.y - h.y, 1.24), 1.0 - exp(-dt * 10.0))
	_roll = lerpf(_roll, 0.0, 1.0 - exp(-dt * 8.0))

# ---------------------------------------------------------------- Rakete
func _hebt_ab() -> void:
	if not _griff and (_nicht() != "" or not _greife()): _kid = ""; _ph = ""; _sig = 0; return
	_kasten_an(_p + Vector3.UP * .25, _gier); _sq.motion = Vector3.UP * (HOCH + 3.0); var r := get_world_3d().direct_space_state.cast_motion(_sq); var frei: float = (r[0] if r.size() else 1.0) * (HOCH + 3.0) - 2.4          # Bruecke, Dach, Tunnel darueber: nur so hoch, wie Platz ist
	var bo := _start.y; _oben = maxf(_p.y + .5, minf(bo + HOCH, _p.y + frei)); _v.y = maxf(_v.y, 1.0); _ph = "steigt"; _sig = 2; _t = 0.0; _ton("rakete_start", _p, 4.0, .85)
	var fx := _sys("fx"); if fx: fx.blitzlicht(_p + Vector3.UP * .4, Color(1.0, .65, .30), 9.0, 12.0, .25); fx.staub(_p, Vector3(0, .8, 0), "asphalt", 1.5)
	if not _zu_fuss: _b.rumble(1.0)
func _gipfel() -> void: _ph = "schirm"; _sig = 3; _t = 0.0; _ton("kleidung", _p, 3.0, .7)
func _am_schirm(dt: float) -> void:
	var h := _p.y - _start.y; var auf := smoothstep(.25, .9, _t)
	if h < 5.0 and h > .8: _pr -= dt; if _pr <= 0.0: _pr = .3; _start = _fleck(_start, _start_gier, .8)                         # unten hat inzwischen einer geparkt: daneben landen
	var soll := -(8.5 if _eile else 3.5) if h > (3.5 if _eile else 1.6) else -(3.0 if _eile else 1.7); _v.y = lerpf(_v.y - 9.81 * dt * (1.0 - auf), soll, (1.0 - exp(-dt * 4.0)) * auf); if _v.y < -12.0: _v.y = -12.0
	var z := Vector2(_start.x - _p.x, _start.z - _p.z); var rest := maxf(h / maxf(-soll, 1.0) - 1.2, .5); var w := (z / rest).limit_length(9.0); var k := 1.0 - exp(-dt * 2.2); _v.x = lerpf(_v.x, w.x, k); _v.z = lerpf(_v.z, w.y, k)
	if h < 1.2: _v.x = z.x * 4.0; _v.z = z.y * 4.0
	var pe := smoothstep(0.0, 6.0, h) * auf; _roll = lerpf(_roll, sin(_t * 1.55) * .11 * pe, 1.0 - exp(-dt * 5.0)); _nick = lerpf(_nick, (sin(_t * 1.1 + 1.0) * .06 + .05) * pe, 1.0 - exp(-dt * 5.0)); _gier = lerp_angle(_gier, _start_gier + sin(_t * .5) * .35 * pe, 1.0 - exp(-dt * 1.5))
	_p += _v * dt; if _p.y <= _start.y + .01: _p.y = _start.y; _gelandet()
func _gelandet() -> void:
	var n := _danach; var fx := _sys("fx"); if fx: fx.staub(_p, Vector3(0, .5, 0), "asphalt", .8)
	_ton("fuss_sprung_auf" if _zu_fuss else "landung", _p, -4.0); var o := _p; _danach = ""; _eile = false; _kid = ""; _ph = ""; _sig = 0; _v = Vector3.ZERO; _setze(0.0)
	if n == "kaefig" and _fuer_mich("kaefig"): _start = o; _koerper_an("kaefig"); return
	_lass_los(); if n == "umwerfen": _umwerfen.call_deferred()

# ---------------------------------------------------------------- Ballon
func _tasten() -> Vector2:                                 ## x rechts, y vor
	if not InputMap.has_action(&"gas") or _nicht() != "": return Vector2.ZERO
	var x := Input.get_action_strength(&"rechts") - Input.get_action_strength(&"links"); return Vector2(-x if _fuer_mich("verkehrt") else x, Input.get_action_strength(&"gas") - Input.get_action_strength(&"bremse"))
func _schweben(dt: float) -> void:
	var q := _boden(_p, .6); var bo := q.y if q != Vector3.INF else _start.y; _pr -= dt
	if _pr <= 0.0:
		_pr = .2; if q != Vector3.INF and _echter_boden(q) and _frei(q, _gier): _start = q; _start_gier = _gier          # hier kann er wieder herunter
		_rq.from = Vector3(_p.x, bo + .6, _p.z); _rq.to = _rq.from + Vector3.UP * (SCHWEBE + 2.6); _rq.collision_mask = 2; _rq.exclude = _ausser(); var o := get_world_3d().direct_space_state.intersect_ray(_rq); _oben = SCHWEBE if o.is_empty() else clampf(o.position.y - bo - 2.7, .4, SCHWEBE)
	var an_ := smoothstep(.5, 1.6, _t); var e := _tasten(); _lenkt = -e.x * .35; _gier -= e.x * 1.15 * dt * an_; var fw := Vector3(-sin(_gier), 0, -cos(_gier)); var w := fw * (e.y * (3.2 if e.y > 0.0 else 1.8)); var k := 1.0 - exp(-dt * 1.7)
	_v.x = lerpf(_v.x, w.x, k); _v.z = lerpf(_v.z, w.z, k); var ab := bo + _oben + sin(_t * 1.7) * .16 - _p.y; var soll := clampf(ab * 1.5, -2.2 - clampf(-ab - 1.5, 0.0, 7.0), 2.4) * an_; _v.y = lerpf(_v.y, soll, 1.0 - exp(-dt * 2.6)); if _p.y <= bo and _v.y < 0.0: _v.y = 0.0; _p.y = bo
	var ho := clampf((_p.y - bo) / 1.5, 0.0, 1.0); _roll = lerpf(_roll, (sin(_t * 1.35) * .075 - e.x * .10) * ho, 1.0 - exp(-dt * 3.0)); _nick = lerpf(_nick, (.10 + sin(_t * .95) * .05 - e.y * .08) * ho, 1.0 - exp(-dt * 3.0)); _schieb(_v * dt)
func _herunter(dt: float) -> void:
	var z := Vector2(_start.x - _p.x, _start.z - _p.z); var h := _p.y - _start.y; var k := 1.0 - exp(-dt * 3.0); var weit := z.length()
	var w := z * 1.6 if weit < .6 else z.normalized() * minf(1.0 + weit, 7.0); _v.x = lerpf(_v.x, w.x, k); _v.z = lerpf(_v.z, w.y, k)
	var soll := 0.0 if weit > .6 and h > 1.0 else -clampf(h * 1.6 + .5, .5, (5.0 if _eile else 1.9) + clampf((h - 4.5) * 1.2, 0.0, 6.0)); _v.y = lerpf(_v.y, soll, 1.0 - exp(-dt * 4.0)); _nick = lerpf(_nick, 0.0, k * .5); _roll = lerpf(_roll, sin(_t * 1.35) * .05 * clampf(h, 0.0, 1.0), k); _lenkt = 0.0; _p += _v * dt
	if h < 4.5 and weit < 1.0: _pr -= dt; if _pr <= 0.0: _pr = .3; _start = _fleck(_start, _gier, .8)
	if _p.y <= _start.y + .01: _p.y = _start.y; _gelandet()

# ================================================================ Umwerfen
## Faellt wie bei einem echten Sturz. Der Rest des Spiels erfaehrt nichts davon: kein Unfall, kein Schaden, kein Aerger, kein verlorener Auftrag
func _umwerfen() -> void:
	if _griff or _ph != "":
		if _kid != "kaefig": _danach = "umwerfen"          # in der Luft: erst landen, dann umfallen. Im Kaefig faellt er nicht um
		return
	if not _geht("umwerfen"): return
	var b := _spieler(); var f := _figur(); var se := 1.0 if randf() < .5 else -1.0
	if f and int(f.zustand) != int(f.Z.FAHREN):
		if int(f.zustand) in [int(f.Z.LAUFEN), int(f.Z.HIN)]: var g: float = f.gier; f.stolpern(Vector3(-sin(g), 0, -cos(g)) * 2.6 + Vector3(cos(g), 0, -sin(g)) * se * 1.4)
		return
	if bool(b.st.crashed): return
	var st: Dictionary = Game.state.get("stats", {}); var alt: Variant = st.get("crashes"); var v: float = b._v.length(); var B: Basis = b.global_basis
	b._w += B.z * se * (1.5 if v < 3.0 else 2.2); b._dw += B.z * se * (1.5 if v < 3.0 else 2.2); Events.set_block_signals(true)
	b.crash.fall(b, clampf(v * .3, 1.5, 4.0), "umgekippt" if v < 3.0 else "rutscher"); Events.set_block_signals(false)
	if alt != null: st.crashes = alt
	_ton("aufprall_leicht", b.global_position)

# ================================================================ Verkehrt, Turbo, Mond (je Takt)
func _verkehrt(an_: bool) -> void:
	var b := _spieler()
	if is_instance_valid(_lb) and (not an_ or _lb != b): _lb.set("lenk_mal", 1.0); _lb = null
	if an_ and b and _lb == null: _lb = b; b.set("lenk_mal", -1.0)
## Doppelte Kraft: Motor, Kupplung und Kette. Setzt das Spiel einen der Werte selbst neu (Schaden, Hitze, anderes Teil), gilt sofort das Doppelte davon
func _turbo(an_: bool) -> void:
	var b := _spieler() if an_ else null; var m: Object = b.motor if b else null
	if _tm != null and _tm != m:
		for k: String in _tw: if is_instance_valid(_tm) and _tm.get(k) == _tw[k][1]: _tm.set(k, _tw[k][0])
		if is_instance_valid(_tb) and is_instance_valid(_tb.get("verschleiss")): _tb.verschleiss.sperre = _tsperre
		_tm = null; _tb = null; _tw = {}
	if m == null: return
	if _tm == null:
		_tm = m; _tb = b
		if is_instance_valid(b.verschleiss): _tsperre = b.verschleiss.sperre; b.verschleiss.sperre = true
	for k: String in ["gut", "_kup", "_kette"]:
		var x: Variant = m.get(k); if x == null: continue
		if not _tw.has(k) or _tw[k][1] != x: _tw[k] = [x, float(x) * 2.0]; m.set(k, _tw[k][1])
	if b.waerme.stufe() > 0 and float(b.klemmer) <= 0.0: b.waerme.anteil = .80
## Glatteis: Die Haftung im Fahrzeug sinkt. Setzt das Spiel sie selbst neu (anderer Reifen), gilt sofort wieder der Anteil davon
var _gp := {}; var _gb: RigidBody3D
func _glatt(an_: bool) -> void:
	var b := _spieler() if an_ else null
	if _gb != b:
		if is_instance_valid(_gb): for k: String in _gp: if _gb.p.get(k) == _gp[k][1]: _gb.p[k] = _gp[k][0]
		_gp = {}; _gb = b
	if b == null: return
	for k: String in ["grip", "grip_off"]: if b.p.has(k) and (not _gp.has(k) or _gp[k][1] != b.p[k]): _gp[k] = [b.p[k], float(b.p[k]) * GRIP]; b.p[k] = _gp[k][1]
## Ein Stoss fuer das Moped, das am Boden rollt: hoch oder nach vorn (im Raum des Mopeds, ohne Neigung)
func _stoss(v: Vector3, id: String) -> void:
	if _griff or not _geht(id): return
	var b := _spieler(); var f := _figur(); if b == null: return
	var lauf := f != null and int(f.zustand) != int(f.Z.FAHREN)
	if lauf and v.y > 0.0 and int(f.zustand) == int(f.Z.LAUFEN): f.velocity.y = v.y * .8
	if not lauf and not bool(b.st.crashed) and not bool(b.geparkt): b.add_impulse(Basis(Vector3.UP, b.global_rotation.y) * v)
	_ton("sprung_zisch", _wo(), 0.0, .9)
func _hupen(saat: int) -> void:
	var r := RandomNumberGenerator.new(); r.seed = saat; var n := _netz(); var o: Array[Vector3] = [_wo()]
	if n and bool(n.online): for nr: int in n.players: var k: Variant = n.players[nr].get("knoten"); if nr != int(n.ich) and is_instance_valid(k) and k.has_method("ort") and (k.ort() as Vector3).is_finite(): o.append(k.ort())
	for i in 14: var w := r.randf() * TAU; var p: Vector3 = o[i % o.size()] + Vector3(cos(w), .3, sin(w)) * r.randf_range(3.0, 16.0); get_tree().create_timer(r.randf() * 3.6).timeout.connect(_ton.bind(["hupe_s51", "auto_hupe", "hupe_ente", "hupe_mehrklang"][i % 4], p, 0.0, r.randf_range(.85, 1.2)))
func _treffpunkt(wo: String) -> void:
	for q: Array in (load("res://scripts/ui/orte.gd") as GDScript).HAUPT:
		if q[0] != ORTE.get(wo, "marktplatz"): continue
		var lm := _sys("landmarks"); var p := Vector2(q[4], q[5]); if q[6] != "" and lm and lm.has_method("ort"): var e: Dictionary = lm.ort(q[6]); if e.has("pos"): p = Vector2(e.pos.x, e.pos.z)
		if load("res://scripts/ui/orte.gd").has_method("anfahrt"): p = load("res://scripts/ui/orte.gd").anfahrt(p)
		_hierher({bei = Vector3(p.x, Geo.height(p.x, p.y) if Geo.has_method("height") else 0.0, p.y), von = -2, text = "Alle treffen sich: %s" % q[1]}); return
func _mond(dt: float) -> void:
	if _griff: return
	var b := _spieler(); var f := _figur(); if b == null: return
	if f and int(f.zustand) != int(f.Z.FAHREN):
		if int(f.zustand) == int(f.Z.LAUFEN) and not f.is_on_floor() and float(f._satz_t) < 0.0: f.velocity.y += float(f.FALL) * (1.0 - MOND * 1.4) * dt
		return
	if bool(b.geparkt) or b.wf.contact or b.wr.contact: return
	b.add_impulse(Vector3.UP * 9.81 * (1.0 - MOND) * dt)
	if not bool(b.st.crashed) and Vector3(b._v).y < 1.0: var B: Basis = b.global_basis; b._dw += (B.y.cross(Vector3.UP) * 7.0 - (b._w - Vector3.UP * b._w.y) * 2.2) * dt          # lange in der Luft: er kommt gerade wieder herunter

# ================================================================ Volltank, Geld, Sterne, Herholen
func _volltank() -> void:
	var b := _spieler(); if b == null: return
	if b.tank: b.tank.fuellen(b, 1.0)
	if b.strom:
		var s: RefCounted = b.strom; s.akku = 1.0; s._alt = 1.0; s._warn = 1.0; var e: Dictionary = s.eintrag(s.id) if s.eigen else {}
		if not e.is_empty(): e.akku = 1.0
		s._setze(b)
	b.waerme.kalt(); if float(b.klemmer) > 0.0: b.klemmer = .01
	var v: Variant = b.verschleiss
	if is_instance_valid(v) and not (v._f as Dictionary).is_empty() and v._conf is Dictionary:
		var c: Dictionary = v._conf; var m := str(c.get("bike", ""))
		for s: String in v._d.teile: if v.hat_slot(m, s) and (float(v.zustand(s)) < 1.0 or not (v._im_slot(s) as Array).is_empty()): v._heile(c, s, 1.0)          # fehlende Teile bleiben fehlend, nur Vorhandenes wird heil
		for s: String in ["rahmen", "lenker", "fussrasten"]: v._glatt(c, s)
		if c.get("pannen") is Dictionary: c.pannen.klemmt = 0.0
		v._rechne(); v._krumm_zeigen(1.0)
	Events.toast.emit("Volltanken", "Akku voll, Moped heil." if b.strom else "Tank voll, Moped heil, Motor kalt.", "ok"); _ton("ui_erfolg", b.global_position); if Game.has_method("save"): Game.save()
func _geld(n: int) -> void:
	if not n in [50, 200, 1000]: return
	var e := get_tree().get_first_node_in_group("economy"); if e and e.has_method("_buche"): e._buche(n, "Geschenk vom Admin", "sonstiges")
	else: Game.add_money(n)
	Events.toast.emit("%d € geschenkt" % n, "Das Geld ist auf deinem Konto.", "money")
func _sterne(w: String) -> void:
	var p := _sys("police"); if p == null: return
	if w != "voll":
		_stern_t = 0.0; if int(p.phase) == int(p.Ph.KONTROLLE): Events.toast.emit("Polizei", "Mitten in der Kontrolle geht das nicht.", "info"); return
		if p.teilen == null or not bool(p.teilen.gast()): p._ende()
		return
	if str(p.haerte) == "aus": Events.toast.emit("Polizei", "In dieser Runde gibt es keine Polizei.", "info"); return
	if _geht("sterne"): _stern_t = 6.0; _stern_warten(0.0)
## Lenkt gerade ein anderer Spieler die Polizei, dauert die Uebergabe einen Moment
func _stern_warten(dt: float) -> void:
	_stern_t -= dt; var p := _sys("police"); if p == null or int(p.phase) == int(p.Ph.KONTROLLE): _stern_t = 0.0; return
	var w: Variant = null; var o := _wo(); for x: Variant in p.wagen: if is_instance_valid(x) and not bool(x.get("krad")) and (w == null or x.global_position.distance_squared_to(o) < w.global_position.distance_squared_to(o)): w = x
	if w == null: w = p.dienst.holen(false)
	if w == null:
		if _stern_t <= 0.0: Events.toast.emit("Polizei", "Gerade ist keine Streife da.", "info")
		return
	if bool(p.teilen.gast()): p.teilen.will(w); return
	_stern_t = 0.0; if int(p.phase) in [int(p.Ph.STREIFE), int(p.Ph.ANHALTEN)]: p._erster = w; p._grund = p.grund(); p._verfolgen()
	p._stufe(int(p.hw.max))
func _hierher(d: Dictionary) -> void:
	var o: Vector3 = d.get("bei", d.get("ort", Vector3.INF)); if not o.is_finite() or int(d.get("von", -1)) == _ich(): return
	if not _geht("hierher"): return
	_koerper_sofort(); var b := _spieler(); var f := _figur(); _f = f; _zu_fuss = f != null and int(f.zustand) == int(f.Z.LAUFEN); var nr := _ich(); var ziel := Vector3.INF; var net := _netz(); var g := 0.0
	for r: float in [3.0, 4.2, 5.6, 7.5, 10.0, 14.0]:
		for i in 10:
			var a := nr * 2.4 + TAU * i / 10.0; var q := _boden(o + Vector3(sin(a), 0, cos(a)) * r, 2.0, 8.0); if q == Vector3.INF or absf(q.y - o.y) > 1.8 or not _echter_boden(q): continue
			g = atan2(-(o.x - q.x), -(o.z - q.z)) + PI * .5
			for s: float in [0.0, PI, PI * .5, -PI * .5]: if _sieht(q + Vector3.UP * .9, q + Vector3(-sin(g + s), .9, -cos(g + s)) * Vector3(7, 1, 7)): g += s; break          # nach vorn soll Platz sein
			if not _frei(q, g) or not _sieht(o + Vector3.UP * 1.2, q + Vector3.UP * 1.2): continue
			if net and bool(net.online) and (net.players as Dictionary).values().any(func(e: Dictionary) -> bool: return is_instance_valid(e.get("knoten")) and e.knoten.has_method("ort") and (e.knoten.ort() as Vector3).distance_to(q) < 1.8): continue
			ziel = q; break
		if ziel != Vector3.INF: break
	if ziel == Vector3.INF: ziel = _fleck(o, 0.0, 2.0); g = 0.0
	if _zu_fuss:
		f._versetze(ziel, g + PI * .5); var x: Transform3D = f._platz_hier() if not f.Verwahrt.da() else Transform3D(Basis(), Vector3.INF)
		if x.origin.is_finite(): f.stelle(x)                                         # sein Moped kommt mit, sonst stuende er ohne da
		var k := get_tree().get_first_node_in_group("kamera_zufuss"); if k and k.has_method("schnitt"): k.schnitt()
	else: b.teleport(ziel, g)
	_f = null; _zu_fuss = false; Events.toast.emit("Herholen" if not d.has("text") else "Treffpunkt", str(d.get("text", "Der Admin hat dich geholt.")), "info")

# ================================================================ Was man sieht
## Einmal am Anfang: die Netze rechnen, damit beim ersten Mal nichts hakt
func vorladen() -> void: for x: Node3D in [Modelle.kaefig(), Modelle.schirm(), Modelle.ballon(Color.RED), Modelle.raketen()]: x.free()
func _process(dt: float) -> void:
	if _an.is_empty() and _schau.is_empty(): return
	var da := {}; var n := _netz()
	if not _an.is_empty() or _schau.has(0): da[0] = [Game.player, Game.fuss, null]
	if n and bool(n.online): for nr: int in n.players: var k: Variant = n.players[nr].get("knoten"); if nr != int(n.ich) and is_instance_valid(k): da[nr] = [k.get("n"), null, k]
	for nr: int in _schau.keys(): if not da.has(nr): (_schau[nr] as Schau).weg(); _schau.erase(nr)
	for nr: int in da:
		var w := _wirkt(nr); if w.is_empty() and not _schau.has(nr): continue
		if not _schau.has(nr): var s := Schau.new(); s.m = self; s.nr = nr; _schau[nr] = s
		var s: Schau = _schau[nr]; s.bild(dt, w, da[nr]); if w.is_empty() and s.fertig(): s.weg(); _schau.erase(nr)
## Alles, was fuer diesen Spieler gerade laeuft: {id: laufende Nummer}
func _wirkt(nr: int) -> Dictionary:
	var o := {}
	for d: Dictionary in _an.values(): if (_mich(d) if nr == 0 else int(d.get("ziel", 0)) in [0, nr]): o[d.id] = maxi(int(o.get(d.id, 0)), int(d.nr))
	return o

class Schau:
	var m: Node3D; var nr := 0; var neu := 0
	var v: Node3D; var vt := Transform3D(); var r: Node3D; var gross := 1.0; var kopf := 1.0; var ball := 0.0; var sinkt := 0.0; var zul := Vector3.INF
	var ballon: Node3D; var schirm: Node3D; var rak: Node3D; var kaefig: Node3D; var licht: OmniLight3D
	var rz := 0; var rt := 0.0; var auf := 0.0; var y0 := 0.0; var y_alt := INF; var vy := 0.0; var tempo := 0.0; var o_alt := Vector3.INF; var rnr := 0; var rauch := 0.0
	var kz := 0; var kt := 0.0; var ky := 0.0; var kv := 0.0; var ko := Vector3.ZERO; var kg := 0.0; var knr := 0; var kw := 0.0
	var eisb: MeshInstance3D; var ek := 0.0
	func _eis(dt: float, x: Transform3D, an_: bool) -> void:
		ek = move_toward(ek, 1.0 if an_ else 0.0, dt / (.35 if an_ else .25)); if ek <= 0.0: if is_instance_valid(eisb): eisb.visible = false
		if ek <= 0.0: return
		if not is_instance_valid(eisb): eisb = MeshInstance3D.new(); eisb.mesh = Modelle.eis(); eisb.top_level = true; m.add_child(eisb)
		eisb.visible = true; var e := 1.0 - pow(1.0 - ek, 3.0); eisb.global_transform = Transform3D(Basis(Vector3.UP, x.basis.get_euler().y).scaled(Vector3(.7 + .3 * e, e, .7 + .3 * e)), x.origin - Vector3(0, .06, 0))
	func fertig() -> bool: return ek <= 0.0 and absf(gross - 1.0) < .001 and absf(kopf - 1.0) < .001 and ball <= 0.0 and rz == 0 and auf <= 0.0 and kz == 0
	func weg() -> void:
		gross = 1.0; kopf = 1.0; ball = 0.0; _skaliere()
		for x: Node3D in [ballon, schirm, rak, kaefig, licht, eisb]: if is_instance_valid(x): x.queue_free()
		ek = 0.0; eisb = null
		ballon = null; schirm = null; rak = null; kaefig = null; licht = null; rz = 0; auf = 0.0; kz = 0

	func bild(dt: float, w: Dictionary, wer: Array) -> void:
		var b: Variant = wer[0]; var k: Variant = wer[2]; b = b if is_instance_valid(b) else null; var rr: Variant = b.get("rider") if b else null; var vv: Variant = b.get("visual") if b else null
		if r != null and (not is_instance_valid(r) or r != rr): _los(r); r = null
		if v != null and (not is_instance_valid(v) or v != vv):
			if is_instance_valid(v): v.transform = vt
			v = null
		if v == null and is_instance_valid(vv): v = vv; vt = rr.gerade() if is_instance_valid(rr) and rr.has_method("gerade") and rr.get("visual") == vv else v.transform
		if r == null and is_instance_valid(rr) and rr.get("skel") != null: r = rr
		var zu_fuss: bool = r != null and (r.get("gang") != null); var x := Transform3D(); var da := false
		if k: var ort: Vector3 = k.ort(); da = ort.is_finite() and int(k.halle) == 0 and bool(k.visible); x = r.get_global_transform_interpolated() if zu_fuss else (b as Node3D).get_global_transform_interpolated() if b else Transform3D(Basis(), ort)
		elif b and (b as Node3D).is_inside_tree(): da = true; x = r.get_global_transform_interpolated() if zu_fuss else (b as Node3D).get_global_transform_interpolated()
		x = x.orthonormalized(); var o := x.origin
		if o_alt == Vector3.INF or o.distance_to(o_alt) > 15.0: o_alt = o
		var dd := maxf(dt, .001); vy = lerpf(vy, (o.y - o_alt.y) / dd, 1.0 - exp(-dt * 9.0)); tempo = lerpf(tempo, Vector2(o.x - o_alt.x, o.z - o_alt.z).length() / dd, 1.0 - exp(-dt * 9.0)); o_alt = o
		# Von den drei grossen Sachen gilt die neueste. Was einmal abgeloest wurde, kommt nicht wieder
		var kid := ""; for id: String in KOERPER: if int(w.get(id, 0)) > maxi(neu - 1, 0): neu = int(w[id]); kid = id
		if nr == 0: kid = m._kid if m._ph != "zuendet" or m._kid == "rakete" else ""
		var g := 1.0; var gn := 0; for id: String in GROSS: if int(w.get(id, 0)) > gn: gn = int(w[id]); g = GROSS[id]
		if nr == 0 and g > 1.0 and not zu_fuss and _im_kopf(): g = 1.0          # durch die eigenen Augen saesse man sonst im eigenen Tank
		gross = move_toward(gross, g, dt * 1.6); var bal: bool = kid == "ballon" and (nr != 0 or m._ph in ["schwebt", "runter"]); if not da and nr != 0: bal = false
		if nr != 0:                                        # beim anderen bleibt der Ballon dran, bis er wieder unten ist (man sieht ihn ja noch sinken)
			sinkt = 7.0 if bal else maxf(sinkt - dt, 0.0)
			if not bal and sinkt > 0.0: bal = kid == "" and da and (sinkt > 6.0 or vy < -.25); sinkt = sinkt if bal else 0.0
		kopf = move_toward(kopf, KOPF if w.has("dickkopf") else 1.0, dt * 1.7); ball = move_toward(ball, 1.0 if bal else 0.0, dt / (1.1 if bal else .7)); _skaliere()
		_ballon(x, zu_fuss, k); _rakete(dt, x, zu_fuss, kid == "rakete" and da, int(w.get("rakete", 0))); _kaefig(dt, x, kid == "kaefig" and da, int(w.get("kaefig", 0))); _eis(dt, x, kid == "eis" and da)
		if k: _namen_hoch(k)
	## Das Namensschild setzt net/mitfahrer.gd in jedem Bild neu. Ueber Ballon, grossem Kopf und Riesen muss es hoeher stehen, ueber dem Winzling tiefer
	func _namen_hoch(k: Variant) -> void:
		var s: Variant = k.get("_schild"); if not is_instance_valid(s) or not (s as Node3D).visible: return
		var h := (gross - 1.0) * 1.75 + (kopf - 1.0) * .32 * gross + .72 * smoothstep(.35, 1.0, ball) * gross
		if absf(h) > .001 and (s as Node3D).global_position != zul: (s as Node3D).global_position += Vector3.UP * h; zul = (s as Node3D).global_position
	func _im_kopf() -> bool: var c: Variant = Game.camera; var q: Node = c.get_parent() if is_instance_valid(c) else null; return q != null and str(q.get("mode")) in ["helm", "lenker"]

	## Groesse von Moped und Fahrer, Groesse vom Kopf. Auf dem Moped am ganzen Knoten (die Haende greifen dann weiter an den Lenker), zu Fuss und im Sturz am Koerper darin
	func _skaliere() -> void:
		var k := Vector3.ONE * gross
		if is_instance_valid(v): v.transform = Transform3D(vt.basis.scaled(k), vt.origin * gross)
		if not is_instance_valid(r) or r.get("skel") == null: return
		var ko_ := r.skel.get_parent() as Node3D; while ko_ != null and ko_.get_parent() != r: ko_ = ko_.get_parent() as Node3D
		var frei: bool = r.get("gang") != null or bool(r.get("_puppe")) or r.top_level
		if ko_: ko_.scale = k if frei else Vector3.ONE
		if not frei: r.scale = k
		var h := lerpf(kopf, .04, smoothstep(.42, .55, ball)) if ball > 0.0 else kopf
		if ball > 0.0 and ball < .5: h = lerpf(kopf, 1.75, smoothstep(0.0, .45, ball))
		(r.skel as Skeleton3D).set_bone_pose_scale(int(r.bi.head), Vector3.ONE * h)
	func _los(alt: Variant) -> void:
		if not is_instance_valid(alt) or alt.get("skel") == null: return
		var g := gross; var q := kopf; var h := ball; gross = 1.0; kopf = 1.0; ball = 0.0; _skaliere(); gross = g; kopf = q; ball = h

	## Zu Fuss sitzen die Raketen am Ruecken und drehen sich mit ihm (in der Luft haengt er schief, sonst stuenden sie neben ihm)
	func _ruecken(x: Transform3D) -> Transform3D:
		if r == null or bool(r.get("_puppe")) or not r.bi.has("spine_03"): return Transform3D(x.basis.scaled(Vector3.ONE * gross), x.origin)
		var i := int(r.bi.spine_03); var rx: Transform3D = r.get_global_transform_interpolated(); var q := x.basis.get_rotation_quaternion().slerp((rx.basis.orthonormalized() * Basis(r.R[i])).get_rotation_quaternion(), .7)
		var ba := Basis(q).scaled(Vector3.ONE * gross); return Transform3D(ba, rx * ((r.P[i] as Vector3) * gross) - ba * Vector3(0, 1.25, 0))
	func _ballon(x: Transform3D, zu_fuss: bool, k: Variant) -> void:
		if ball <= .40 or r == null:
			if ballon: ballon.queue_free(); ballon = null
			return
		if ballon == null: ballon = Modelle.ballon(_farbe(k)); m.add_child(ballon)
		var i := int(r.bi.head); var rx: Transform3D = r.get_global_transform_interpolated() if not bool(r.get("_puppe")) else r.global_transform; if zu_fuss: rx = rx * Transform3D(Basis.from_scale(Vector3.ONE * gross), Vector3.ZERO)
		var q := (rx.basis.orthonormalized() * Basis(r.R[i])).get_rotation_quaternion().slerp(Quaternion(Vector3.UP, x.basis.get_euler().y), .55)
		var s := smoothstep(.40, 1.0, ball); s = (.42 + .58 * s + .10 * sin(s * PI) * s) * gross * (1.0 + .3 * (kopf - 1.0)); ballon.global_transform = Transform3D(Basis(q).scaled(Vector3.ONE * s), rx * (r.P[i] as Vector3)); ballon.visible = not (nr == 0 and _im_kopf()) and r.is_visible_in_tree()
	func _farbe(k: Variant) -> Color:
		var fi: Variant = k.cfg.get("figur") if k else Game.state.get("figur"); var h := str((fi as Dictionary).get("helm", "")) if fi is Dictionary else ""; if h != "" and Color.html_is_valid(h): var c := Color.html(h); if c.v > .16: return c
		return (k.farbe as Color) if k else Color("#c8352b")

	func _fx() -> Node: return m._sys("fx")
	func _rakete(dt: float, x: Transform3D, zu_fuss: bool, an_: bool, nummer: int) -> void:
		var o := x.origin; rt += dt
		if nr == 0:
			if m._sig != rz:
				rz = m._sig; rt = 0.0
				if rz == 3: _gipfel(o)
		else:
			if an_ and rz == 0 and nummer != rnr: rnr = nummer; rz = 1; rt = 0.0; y0 = o.y; m._ton("rakete_start", o, 0.0)
			elif rz == 1:
				if vy > 2.2 and o.y > y0 + .5: rz = 2; rt = 0.0
				elif rt > 4.0 or not an_: rz = 0
			elif rz == 2 and (vy < .4 and rt > .3 or rt > 6.0): rz = 3; rt = 0.0; _gipfel(o)
			elif rz == 3 and (o.y < y0 + .25 or rt > 16.0 or absf(vy) < .15 and rt > 2.0): rz = 0; rt = 0.0
		if rz in [1, 2]:
			if rak != null and bool(rak.get_meta("fuss")) != zu_fuss: rak.queue_free(); rak = null
			if rak == null: rak = Modelle.raketen(zu_fuss); rak.set_meta("fuss", zu_fuss); m.add_child(rak)
			rak.global_transform = _ruecken(x) if zu_fuss else Transform3D(x.basis.scaled(Vector3.ONE * gross), o); var st := (smoothstep(.05, .7, rt) * .45 if rz == 1 else 1.0) * (.88 + .12 * sin(rt * 61.0) * sin(rt * 37.0))
			for i in 2: var f: MeshInstance3D = rak.get_node("flamme%d" % i); f.visible = true; (f.material_override as ShaderMaterial).set_shader_parameter("staerke", st)
			var u := o + x.basis * (Vector3(0, .1, .24) if zu_fuss else Vector3(0, .15, .5)) * gross
			if licht == null: licht = OmniLight3D.new(); licht.shadow_enabled = false; licht.light_color = Color(1.0, .62, .28); licht.omni_range = 9.0; m.add_child(licht)
			licht.global_position = u - Vector3.UP * .2; licht.light_energy = 3.2 * st; rauch -= dt; var fx := _fx()
			if rauch <= 0.0 and fx:
				rauch = .034 / clampf(float(fx.menge), .35, 1.0); var z := Vector3(randf_range(-.3, .3), 0, randf_range(-.3, .3)); fx.rauch(u + z * .5 - Vector3.UP * (.1 if rz == 1 else .8), z * 2.2 + Vector3.UP * (.3 if rz == 1 else -1.6), .26, Color(.74, .72, .69, .55), 2.6, 3.2)
				if rz == 2 and randf() < .5: fx.feuer(u - Vector3.UP * .5, Vector3(z.x, -4.0, z.z), .13, .30)
		else:
			if licht: licht.queue_free(); licht = null
			if rak and (rz == 0 or rt > .05): rak.queue_free(); rak = null
		auf = move_toward(auf, 1.0 if rz == 3 and rt > .12 else 0.0, dt / (.75 if rz == 3 else .55))
		if auf <= 0.0:
			if schirm: schirm.queue_free(); schirm = null
			return
		if schirm == null: schirm = Modelle.schirm(); m.add_child(schirm)
		var s := smoothstep(0.0, 1.0, auf); var pl := s + .10 * sin(s * PI) * s; var oben := Vector3(0, (1.38 if zu_fuss else 1.42) * gross, (.05 if zu_fuss else .22) * gross); var kipp := x.basis.orthonormalized()
		if rz == 3: schirm.transform = Transform3D(Basis(kipp.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, x.basis.get_euler().y), .25)).scaled_local(Vector3(lerpf(.10, 1.0, pl), lerpf(1.05, 1.0, s), lerpf(.10, 1.0, pl)) * maxf(gross, .7)), x * oben); schirm.set_meta("x", schirm.transform)
		else:                                                                       # unten: er faellt neben ihm zusammen
			var a: Transform3D = schirm.get_meta("x", schirm.transform); var z := 1.0 - s; schirm.transform = Transform3D(a.basis * Basis(Vector3.RIGHT, z * 1.25) * Basis.from_scale(Vector3(1.0 - z * .45, 1.0 - z * .75, 1.0 - z * .45)), a.origin - Vector3.UP * z * 1.0)
	func _gipfel(o: Vector3) -> void:
		var fx := _fx(); if fx and is_instance_valid(Game.world): var K: GDScript = load("res://scripts/fx/knall.gd"); var n: Node3D = K.hole(Game.world); if n: n.zeig(o + Vector3.UP * 1.6, 1)
		m._ton("boeller_klein", o + Vector3.UP, 2.0)

	func _kaefig(dt: float, x: Transform3D, an_: bool, nummer: int) -> void:
		var o := x.origin; kt += dt
		if kz == 0 and an_ and nummer != knr:
			kw += dt; if nr != 0 and kw > 4.0: knr = nummer; kw = 0.0; return                    # er macht nicht mit und faehrt einfach weiter
			if tempo > (6.0 if nr == 0 else 2.5): return
			knr = nummer; kw = 0.0; kz = 1; kt = 0.0; ky = 8.0; kv = -2.0; kaefig = Modelle.kaefig(); m.add_child(kaefig); kg = x.basis.get_euler().y
		if kz == 0: return
		if kz == 1:
			ko = o; kg = x.basis.get_euler().y; kv -= 24.0 * dt; ky += kv * dt
			if ky <= 0.0:
				ky = 0.0
				if kv < -3.0:
					m._ton("blech_scheppert", o, 4.0, .8); m._ton("heck_aufsetzen", o, 5.0, .7); kv = -kv * .16; var fx := _fx()
					if fx: for a in 4: fx.staub(o + Basis(Vector3.UP, kg) * Vector3(.9 * (1 if a % 2 else -1), .05, 1.4 * (1 if a < 2 else -1)), Vector3.UP * .4, "asphalt", 1.2)
					if nr == 0 and is_instance_valid(Game.player) and Game.player.get("crash") != null: Game.player.crash.shake(Game.player, .35)
				else: kz = 2; kv = 0.0
		elif kz == 2:
			if not an_ or nr == 0 and m._ph == "hebt" or Vector2(o.x - ko.x, o.z - ko.z).length() > 2.5: kz = 3; kv = 0.0; m._ton("kette_rasselt", ko, 0.0)
		else:
			kv = minf(kv + 16.0 * dt, 14.0); ky += kv * dt; if ky > 14.0: kaefig.queue_free(); kaefig = null; kz = 0; return
		kaefig.global_transform = Transform3D(Basis(Vector3.UP, kg).scaled(Vector3.ONE * maxf(1.0, gross)), ko + Vector3.UP * ky)
