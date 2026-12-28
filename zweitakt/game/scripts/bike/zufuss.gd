extends CharacterBody3D
## ZU FUSS: absteigen, laufen, Moped stehen lassen, aufheben, aufsteigen. main.gd legt den Knoten neben das Moped, erreichbar als Game.fuss.
##   Game.zu_fuss() / aktiv      der Spieler ist gerade NICHT auf dem Moped (ab dem Absteigen bis er wieder faehrt)
##   Game.ich()                  Ort des Spielers: dieser Knoten (mit .st wie beim Moped) oder das Moped
##   nahe                        F gehoert gerade dem eigenen Moped · hinweis() -> {} | {taste, text} · schild() -> {} | {name, umbauten, original, ort}
##   absteigen() -> bool · geht_ab() -> "" | Grund · aufsteigen() · aufs_moped() sofort wieder drauf · zum_moped() Figur ans Moped · holen() -> "" | Grund · holen_preis()
##   moped_ort() · moped_liegt · abgestellt (Moped steht/liegt fest, Fahrer weg) · stolpern(v) umgerempelt, steht von selbst wieder auf
##   halt: Array von Knoten/Namen, die den Spieler festhalten (z. B. Polizei am Arm): solange nicht leer, laeuft er nicht
##   Signale: runter (steht neben dem Moped) · drauf (faehrt wieder) · gestolpert · aufgestanden(vom_moped)
## Das Moped gehoert weiter bike.gd: geparkt = fest an seinem Platz (steht auf dem Seitenstaender oder liegt), abgestiegen = Tasten gelten ihm nicht.
## bike.teleport() (Schnellreise, Mission, Werkstatt, Zuruecksetzen) setzt den Fahrer immer von selbst wieder drauf.
## Spielstand: Game.state.zufuss {ort [x,y,z], gier, moped [12 Zahlen], liegt}. Fehlt das Feld, sitzt der Spieler auf dem Moped (alte Staende).
signal runter
signal drauf
signal gestolpert
signal aufgestanden(vom_moped: bool)
const AufAb := preload("res://scripts/bike/auf_ab.gd")
const EinAus := preload("res://scripts/bike/ein_aus.gd")          ## dasselbe durch die Autotuer (Rocks)
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Gang := preload("res://scripts/bike/zufuss_gang.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Tanken := preload("res://scripts/bike/tanken.gd")
const Raeume := preload("res://scripts/shop/raeume.gd")
const Sitz := preload("res://scripts/bike/zufuss_sitz.gd")
const Verwahrt := preload("res://scripts/law/verwahrung.gd")          ## Moped steht bei der Polizei (Game.state.verwahrt)
const BRINGEN := 15                                       ## ein anderes eigenes Moped aus der Garage herbringen lassen (Euro)
enum Z {FAHREN, STEIGT_AB, LAUFEN, HIN, AUFRICHTEN, STEIGT_AUF, GESTUERZT, SITZT, MITFAHRT}          ## SITZT = von den letzten Schritten zum Stuhl bis er wieder steht (zufuss_sitz.gd), MITFAHRT = hinten auf dem Moped eines Freundes (net/sozius.gd)
const GEHEN := 1.70; const RENNEN := 4.8                  ## m/s
const FALL := 9.81 * 1.15                                 ## Fallbeschleunigung zu Fuss
const SPRUNG := .53                                       ## so hoch springt man (m)
const HUEFTE := 1.05                                      ## bis zu dieser Hoehe kommt man mit einem Sprung hinueber oder hinauf (m)
const STUFE := .38                                        ## so hoch steigt man ohne Springen (m)
const R := .25; const H := 1.72                           ## Koerper
const AUF_S := 1.40; const AB_S := 1.35                    ## so lange dauert Auf- und Absteigen (s)
const NAH := 1.95                                         ## so nah am Moped heisst F Aufsteigen (m)
const SEITEN := [Vector3(-.62, 0, .34), Vector3(.70, 0, .30), Vector3(-.30, 0, 1.55), Vector3(.30, 0, 1.55), Vector3(-.2, 0, -1.65)]
var b: RigidBody3D; var r: Node3D; var gang := Gang.new(); var st := Zustand.new()
var zustand := Z.FAHREN; var aktiv := false; var nahe := false; var moped_liegt := false; var abgestellt := false
var fern := {}                                            ## Fernsteuerung (Tests): {weg: Vector2 (x, z), rennen: bool, springen: bool}
var halt: Array = []
var tanken: Node = null                                    ## Zapfsaeule und Kanister (tanken.gd)
var sitz: Node = null                                      ## sitzen, tragen, essen (zufuss_sitz.gd)
var sperre := ""                                           ## F gehoert gerade der Kontrolle zu Fuss (Text fuer die Taste), police.gd setzt das
var kontrolle := ""                                        ## Kontrolle auf dem Moped: dieser Text steht bei F (Absteigen), police_fuss.gd setzt das
var gier := 0.0; var tempo := 0.0
var _form: CollisionShape3D; var _kaps := CapsuleShape3D.new(); var _pq := PhysicsShapeQueryParameters3D.new(); var _aq := PhysicsShapeQueryParameters3D.new(); var _rq := PhysicsRayQueryParameters3D.new()
var _t := 0.0; var _steh := Transform3D(); var _ziel := Transform3D(); var _von := Transform3D(); var _neig := 0.0; var _neig_k := 1.0; var _neig_a := 0.0; var _weg: Array[Vector3] = []; var _ab_platz := Vector3.ZERO
var _vom_moped := false; var _wucht := 0.0; var _lieg_t := 0.0; var _mlieg_t := 0.0; var _ruhe_x := Transform3D(); var _ruhig := 0.0; var _steif := 0.0; var _luft := 0.0; var _fall := 0.0; var _y := 0.0; var _licht := true; var _pr := 0.0; var _still := 0.0; var _gesucht := 0; var _merk := 0.0; var _eigenes_ziel := false; var _selbst := false
var _krumen: Array[Vector3] = []; var _fest_t := 0.0; var _fest_o := Vector3.ZERO; var _fest_r: Array[float] = []; var _fest_n := 0; var _fest_h := 0.0; var _schild := {}; var _alt := Vector3.ZERO; var _echt := 0.0; var _ruhe_t := 0.0; var _anstoss := 0.0
static var _winkel := {}; const Sfx := preload("res://scripts/audio/sfx.gd")

func _init() -> void:
	name = "ZuFuss"; process_mode = Node.PROCESS_MODE_PAUSABLE; collision_layer = 0; collision_mask = 1 | 2 | 4 | 8 | 16; floor_snap_length = .32; floor_max_angle = deg_to_rad(50.0); floor_block_on_wall = true; safe_margin = .02; max_slides = 5; platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING; platform_floor_layers = 0; platform_wall_layers = 0
	_kaps.radius = R; _kaps.height = H; _form = CollisionShape3D.new(); _form.shape = _kaps; _form.position = Vector3(0, H * .5 + .01, 0); _form.disabled = true; add_child(_form)
	var k := CapsuleShape3D.new(); k.radius = R - .02; k.height = H - .16; _pq.shape = k; var a := CapsuleShape3D.new(); a.radius = R + .10; a.height = H - .30; _aq.shape = a; _aq.collision_mask = 8; _rq.collision_mask = 3
func _ready() -> void:
	add_to_group("zufuss"); add_to_group("boden_anker"); Events.wanted_changed.connect(func(n: int) -> void: _gesucht = n); Events.bike_config_changed.connect(_neues_moped); gang.tritt = _tritt
func _exit_tree() -> void:
	if Game.fuss == self: Game.fuss = null
	if is_instance_valid(b): b.zufuss = null
## Einmal nach dem Anlegen des Mopeds
func verbinde(moped: RigidBody3D) -> void:
	b = moped; b.zufuss = self; r = b.rider; auto = Fahrzeug.ist_auto(b); Game.fuss = self; _id = str(Game.state.get("current", "")); global_position = b.global_position; _alt = global_position
	if tanken == null: tanken = Tanken.new(); tanken.z = self; add_child(tanken)
	if sitz == null: sitz = Sitz.new(); sitz.z = self; sitz.gang = gang; add_child(sitz)
	if r and not r.abgestiegen.is_connected(_unten): r.abgestiegen.connect(_unten)
	_staender(false)                                                                       # beim Fahren ist er eingeklappt

## Vom Moped ins Auto oder zurueck gewechselt (fahrzeug.gd): ab jetzt gehoert der Spieler zu n. Ist er zu Fuss, steht es dort, wo das alte stand (x)
func neues_fahrzeug(n: RigidBody3D, x: Transform3D) -> void:
	if is_instance_valid(b): b.zufuss = null
	b = n; b.zufuss = self; r = b.rider; auto = Fahrzeug.ist_auto(b); if r and not r.abgestiegen.is_connected(_unten): r.abgestiegen.connect(_unten)
	if zustand == Z.FAHREN: _staender(false); return
	b.abgestiegen = true; _parken(false); _steh = _nur_aufrecht(x); var y := _steh.basis.get_euler().y; var p := x.origin; p.y = _boden(p, 1.4); _steh = _auf_raeder(p, y); _neig = _staender_winkel(); _neig_k = 1.0; _staender(true); _setze_moped(_schraeg(_steh, _neig)); b.reset_physics_interpolation()
	if gang.r != null and zustand in [Z.LAUFEN, Z.HIN, Z.SITZT]: gang.an(r, global_position, gier)
	if zustand == Z.HIN: zustand = Z.LAUFEN; _weg.clear()
var auto := false                                          ## er gehoert gerade zum Auto (Rocks): ein- und aussteigen durch die Tuer, kein Staender
func _dauer(auf: bool) -> float: return (EinAus.EIN_S if auf else EinAus.AUS_S) if auto else (AUF_S if auf else AB_S)
## Standplatz am Fahrzeug, Seite sd
func _stand(sd: float) -> Vector3: return Vector3(EinAus.STEHT.x * sd, 0, EinAus.STEHT.y * sd) if auto else Vector3(.62 * sd, 0, .34)
## So weit weg vom Blech (Auto) oder von der Mitte (Moped)
func _abstand() -> float: var l := b.global_transform.affine_inverse() * global_position; return Vector2(maxf(absf(l.x) - .70, 0.0), maxf(absf(l.z) - 1.20, 0.0)).length() + .85 if auto else Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
## Geht die Fahrertuer hier ganz auf? Sie schwingt nach hinten und braucht einen Meter
func _tuer_frei(x: Transform3D) -> bool:
	var k := BoxShape3D.new(); k.size = Vector3(.66, .7, 1.25); var q := PhysicsShapeQueryParameters3D.new(); q.shape = k; q.collision_mask = 3 | 8; q.exclude = [get_rid(), b.get_rid()]; q.transform = x * Transform3D(Basis(), Vector3(-1.12, .85, -.22)); return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# ================================================================ Absteigen
func geht_ab() -> String:
	if zustand != Z.FAHREN: return "Du bist schon zu Fuß."
	if b == null or not is_instance_valid(b) or r == null or not is_instance_valid(r) or r.get("skel") == null: return "Gerade nicht."
	var s: RefCounted = b.st; if s.crashed: return "Steh erst mal wieder auf."
	if not b.drive.is_empty() or b.freeze or b.remote: return "Gerade nicht."
	if absf(s.speed) > 1.6 or (s.velocity as Vector3).length() > 2.0 or s.airborne or absf(s.lean) > .5: return "Halt erst an."
	if not (s.contact_f and s.contact_r) and (absf(s.speed) > .5 or not (s.contact_f or s.contact_r) or absf(s.pitch) > .35): return "Halt erst an."          # ein Rad haengt ueber der Bordsteinkante: im Stand geht es trotzdem
	if r.get("_stehend") or r.get("_puppe") or float(r.get("_auf")) < 1.0: return "Gerade nicht."
	if _im_rennen(): return "Nicht mitten im Rennen."
	if _hinten_wer(): return "Gerade nicht."          # erst steigt der hinten ab, dann er: absteigen() bittet ihn darum, _will_takt versucht es weiter
	return ""
func _hinten_wer() -> bool: var so := _sozius(); return so != null and so.hinter_mir() != 0
func _im_rennen() -> bool:
	var m := get_tree().get_first_node_in_group("missions"); if m and (is_instance_valid(m.get("lauf")) or m.has_method("im_rennen_netz") and m.im_rennen_netz()): return true
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("wetten") and bool(j.wetten.get("laeuft")): return true
	var p := get_tree().get_first_node_in_group("probefahrt"); return p != null and p.has_method("laeuft") and bool(p.laeuft())
## F gehoert gerade jemand anderem (Laden, Auftrag, Flicken, Kontrolle)
func _f_vergeben() -> bool: return _f_wem() != ""
func _f_wem() -> String:
	if not b.input_enabled or not halt.is_empty(): return "gesperrt"
	var u := get_tree().get_first_node_in_group("ui"); if u and (u.has_method("offen") and bool(u.offen()) or str(u.get("zone")) != "" and u.zone_text() != "" and not tanken.gilt()): return "ort"
	var j := get_tree().get_first_node_in_group("jobs"); if j and j.get("current") is Dictionary and str(j.current.get("typ", "")) in ["abholen", "liefern"]:
		var z: Variant = j.current.get("ziel"); if z is Vector2 and Vector2(b.global_position.x, b.global_position.z).distance_to(z) < 6.5: return "auftrag"
	elif j and j.get("current") is Dictionary and str(j.current.get("typ", "")) == "werfen": var h: Variant = j.current.get("ziel"); if h is Vector2 and Vector2(b.global_position.x, b.global_position.z).distance_to(h) < 24.0: return "auftrag"          # im Stehen die Zeitung werfen
	var v: Variant = b.verschleiss; if is_instance_valid(v) and v.has_method("aktion") and not v.aktion().is_empty(): return "panne"
	return ""
func absteigen() -> bool:
	if geht_ab() != "":
		if zustand == Z.FAHREN and _hinten_wer() and absf(b.st.speed) < 1.6: _sozius().runter()
		return false
	_ab_platz = _platz_neben(b.global_transform); if _ab_platz == Vector3.INF: Events.toast.emit("Kein Platz", "Hier geht die Tür nicht auf. Fahr ein Stück weiter." if auto else "Hier kannst du nicht absteigen. Roll ein Stück weiter.", "info"); return false
	zustand = Z.STEIGT_AB; _t = 0.0; aktiv = true; nahe = false; _vom_moped = false; moped_liegt = false; _licht = b.st.headlight; b.abgestiegen = true; _neig_a = asin(clampf(b.global_basis.x.y, -.3, .3)); _steh = _nur_aufrecht(b.global_transform); var schief := _schraeg(_steh, _neig_a); if auto: _steh = b.global_transform.orthonormalized(); schief = _steh
	_parken(false); r.absteigen(_dauer(false)); r.auf_ab.seite = 1.0 if _ab_platz.x > .5 else -1.0; r.auf_ab.boden_y = _seit_y(_steh, r.auf_ab.seite); _staender(true); _neig_k = 0.0; _neig = _staender_winkel(); if auto: _neig_k = 1.0
	_setze_moped(schief); gier = b.global_rotation.y; global_position = b.global_transform * Vector3(0, 0, .3); _y = global_position.y; reset_physics_interpolation(); return true
func _unten() -> void:
	if zustand != Z.STEIGT_AB: return
	var p: Vector3 = _steh * _ab_platz; p.y = _boden(p, 1.2); gier = r.global_rotation.y; _auf_die_fuesse(p); gang.an(r, p, gier, true); zustand = Z.LAUFEN; _krumen.clear(); _gelernt(); runter.emit(); merken()
func _auf_die_fuesse(p: Vector3, versetzt_ := true) -> void:
	if versetzt_: _sitz_weg()
	_satz_weg(); global_position = p; global_rotation = Vector3.ZERO; velocity = Vector3.ZERO; tempo = 0.0; _y = p.y; _alt = p; _luft = 0.0; _fall = 0.0; collision_layer = 32; collision_mask = 1 | 2 | 4 | 8 | 16; _form.set_deferred("disabled", false); reset_physics_interpolation(); _fest_t = 0.0; _fest_o = p
## Freier Stehplatz am Moped (im Rahmen des Mopeds) oder INF
func _platz_neben(x: Transform3D) -> Vector3:
	if auto and not _tuer_frei(x): return Vector3.INF
	for s: Vector3 in ([_stand(-1.0)] if auto else SEITEN):
		var p := x * s; var y := _boden(p, 1.0); if absf(y - x.origin.y) < .7 and _frei(Vector3(p.x, y, p.z)) and _sicht(x.origin + Vector3.UP * .9, Vector3(p.x, y + .9, p.z)): return s
	return Vector3.INF

# ================================================================ Moped abstellen
func _parken(liegt: bool) -> void:
	abgestellt = true; moped_liegt = liegt; _ruhe_t = 0.0; b.geparkt = true; b.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC; b.freeze = true; b.linear_velocity = Vector3.ZERO; b.angular_velocity = Vector3.ZERO; b._v = Vector3.ZERO; b._w = Vector3.ZERO; b._v_set = Vector3.ZERO; b._w_set = Vector3.ZERO; b._dv = Vector3.ZERO; b._dw = Vector3.ZERO
	var s: RefCounted = b.st; s.velocity = Vector3.ZERO; s.angular = Vector3.ZERO; s.speed = 0.0; s.throttle = 0.0; s.rpm = 0.0; s.load = 0.0; s.engine_on = false; s.horn = false; s.wheelie = false; s.stoppie = false; s.airborne = false; s.air_time = 0.0; s.nitro = 0.0; s.spin_r = 0.0; s.slip_side = 0.0; s.brake_light = false; s.headlight = false; s.crashed = liegt; s.contact_f = true; s.contact_r = true; s.pitch = 0.0; s.body_x = 0.0; s.body_z = 0.0; s.trick = ""; b.motor.running = false
	if b._shapes.size() > b.crash.rider_shape: b._shapes[b.crash.rider_shape].set_deferred("disabled", true)
func _staender(an: bool) -> void: if b.visual and b.visual.has_method("parken"): b.visual.parken(an)
## So weit lehnt es auf dem Seitenstaender: bis der Fuss des Staenders den Boden beruehrt. Hauptstaender: fast gerade
func _staender_winkel() -> float:
	if auto: return 0.0
	var id := str(b.cfg.get("bike", "")); if _winkel.has(id): return _winkel[id]
	var w := .13; var k: Node3D = b.visual.find_child("kickstand", true, false) if b.visual else null
	if k:
		w = .20; var inv := b.global_transform.affine_inverse(); var l: Array = k.find_children("*", "MeshInstance3D", true, false); if k is MeshInstance3D: l.append(k)
		var ruhe := k.transform.basis; if k.has_meta("ruhe"): ruhe = (k.get_meta("ruhe") as Transform3D).basis
		for m: MeshInstance3D in l:
			if m.mesh == null: continue
			var x := inv * k.global_transform * Transform3D(k.transform.basis.inverse() * ruhe, Vector3.ZERO) * (k.global_transform.affine_inverse() * m.global_transform)
			for f in m.mesh.get_surface_count():
				var a: Variant = m.mesh.surface_get_arrays(f)[Mesh.ARRAY_VERTEX]; if a is PackedVector3Array: for i in range(0, a.size(), 3): var q: Vector3 = x * a[i]; if q.x < -.05: w = minf(w, atan2(q.y, -q.x))
		w = clampf(w, .0, .20)
	_winkel[id] = w; return w
static func _schraeg(x: Transform3D, w: float) -> Transform3D: return x * Transform3D(Basis(Vector3.BACK, w), Vector3.ZERO)
## Gleicher Ort, gleiche Richtung und Steigung, aber nicht schraeg
func _nur_aufrecht(x: Transform3D) -> Transform3D:
	var f := -x.basis.z.normalized(); if absf(f.y) > .8: f = Vector3.UP.cross(x.basis.x).normalized()
	var s := f.cross(Vector3.UP).normalized(); return Transform3D(Basis(s, s.cross(f), -f), x.origin)
## Aufrechter Platz fuer ein liegendes Moped: beide Raeder auf dem Boden, dort, wo auch Platz ist
func _aufrecht_da(x: Transform3D) -> Transform3D:
	var f := -x.basis.z; if Vector2(f.x, f.z).length() < .35: f = Vector3.UP.cross(x.basis.x)
	var yaw := atan2(-f.x, -f.z); var q := Basis(Vector3.UP, yaw)
	for w: Vector3 in [Vector3.ZERO, Vector3(.35, 0, 0), Vector3(-.35, 0, 0), Vector3(0, 0, .6), Vector3(0, 0, -.6), Vector3(.8, 0, 0), Vector3(-.8, 0, 0), Vector3(0, 0, 1.3), Vector3(1.2, 0, .6), Vector3(-1.2, 0, .6), Vector3(0, 0, -1.3)]:
		var p := x.origin + q * w; p.y = _boden(p, 1.4); if not b.crash._platz_frei(b, p, yaw): continue
		return _auf_raeder(p, yaw)
	return Transform3D(Basis(), Vector3.INF)
func _auf_raeder(p: Vector3, yaw: float) -> Transform3D:
	var q := Basis(Vector3.UP, yaw); var l: float = float(b.p.radstand) * .5; var v := _boden(p + q * Vector3(0, 0, -l), 1.2); var h := _boden(p + q * Vector3(0, 0, l), 1.2)
	if absf(v - h) < l * 1.4: p.y = (v + h) * .5; q = q * Basis(Vector3.RIGHT, atan2(v - h, l * 2.0))
	if auto: var li := _boden(p - q.x * .605, 1.2); var re := _boden(p + q.x * .605, 1.2); if absf(li - re) < .5: q = q * Basis(Vector3.BACK, atan2(re - li, 1.21))          # vier Raeder: am Hang auch zur Seite schief
	return Transform3D(q, p + Vector3.UP * .01)
func _setze_moped(x: Transform3D) -> void: b.global_transform = x; b.st.transform = x; b._tele_x = x; b.st.lean = asin(clampf(-x.basis.x.y, -1.0, 1.0))
func moped_ort() -> Vector3: return b.global_position if is_instance_valid(b) else Vector3.INF
## Ist das Moped hier dabei (er sitzt drauf oder es steht gleich nebenan)? Fuer Klebeband, Nitro, Probefahrt
func moped_da() -> bool: return zustand == Z.FAHREN or not Verwahrt.da() and global_position.distance_to(moped_ort()) < 40.0
## Teil gekauft oder Moped gewechselt, waehrend es hier steht: bike.setup() macht die Fahrerform wieder an
func _neues_moped() -> void:
	var id := str(Game.state.get("current", "")); var anders := id != _id; _id = id; if zustand == Z.FAHREN or not abgestellt: return
	await get_tree().process_frame; if zustand == Z.FAHREN or not is_instance_valid(b) or not abgestellt: return
	r = b.rider; if zustand == Z.LAUFEN and (gang.r != r or r.get("gang") != gang or r.get("_stehend")): gang.an(r, global_position, gier)
	_parken(moped_liegt); _staender(true); if not moped_liegt: _neig = _staender_winkel(); _neig_k = 0.0
	if anders and zustand == Z.LAUFEN and global_position.distance_to(moped_ort()) > 25.0: var x := _platz_hier(); if x.origin != Vector3.INF: stelle(x)          # neues Moped, das alte stand weit weg: es kommt zum Spieler
var _id := ""

# ================================================================ Je Takt
func _physics_process(dt: float) -> void:
	if b == null or not is_instance_valid(b) or r == null or not is_instance_valid(r): return
	_pr -= dt; _anstoss = maxf(0.0, _anstoss - dt); _f_los(); _will_takt(dt); _halten_takt()
	if zustand != Z.FAHREN: _moped_takt(dt)
	match zustand:
		Z.FAHREN: _still = _still + dt if absf(b.st.speed) < 1.3 and not b.st.crashed else 0.0; global_position = b.global_position; _alt = global_position
		Z.STEIGT_AB: _t += dt; global_position = _steh * (_ab_platz * smoothstep(.15, .88, _t / _dauer(false)))          # rechtzeitig am Stehplatz: hinkte er nach, zuckte die Figur beim Uebergeben fuer ein Bild zurueck
		Z.STEIGT_AUF:
			_t += dt; var au := float(r.get("_auf")); global_position = global_position.lerp(_ziel * (_stand(r.auf_ab.seite) * (1.0 - smoothstep(.1, .8, au))), 1.0 - exp(-dt * 12.0))
			if _neig_k > 0.0 and _neig > 0.0 and not auto: _setze_moped(_schraeg(_steh, _neig * (1.0 - smoothstep(.70, .94, au))))          # es lehnt auf dem Staender, bis er sitzt, dann richtet er es auf
			if au > .28: _lenker_gerade(dt)
			if au >= 1.0 or _t > _dauer(true) + 1.5: _drauf()
		Z.LAUFEN: _laufen(dt, _wunsch())
		Z.HIN: _hin(dt)
		Z.AUFRICHTEN: _aufrichten(dt)
		Z.GESTUERZT: _liegen(dt)
		Z.SITZT: _sitzen(dt)
		Z.MITFAHRT: if not halt.is_empty(): _mit_weg()                                       # jemand haelt ihn fest (Kontrolle): runter
	if aktiv: _schreibe_st(); _merk -= dt; if _merk <= 0.0: _merk = 2.0; merken()
	if _pr <= 0.0: _pr = .1; _umschau()

func _schreibe_st() -> void:
	if zustand == Z.MITFAHRT: return          # hinten_takt()
	st.transform = Transform3D(Basis(Vector3.UP, gier), global_position); st.velocity = get_real_velocity() if zustand in [Z.LAUFEN, Z.HIN] else Vector3.ZERO; st.velocity.y = 0.0 if is_on_floor() else st.velocity.y; st.speed = Vector2(st.velocity.x, st.velocity.z).length(); st.crashed = zustand == Z.GESTUERZT; st.contact_f = true; st.contact_r = true; st.airborne = _luft > .2; st.engine_on = false; st.headlight = false
## Moped: legt sich auf den Staender, faellt um, wenn es angefahren wird, bleibt liegen, wo es liegt
func _moped_takt(dt: float) -> void:
	if abgestellt:
		if not moped_liegt and _neig_k < 1.0 and zustand in [Z.STEIGT_AB, Z.LAUFEN, Z.HIN, Z.GESTUERZT, Z.MITFAHRT]: _neig_k = minf(1.0, _neig_k + dt / .40); _setze_moped(_schraeg(_steh, lerpf(_neig_a, _neig, smoothstep(0.0, 1.0, _neig_k)))); _neig_a = _neig_a if _neig_k < 1.0 else 0.0
		if not moped_liegt and zustand == Z.LAUFEN and Engine.get_physics_frames() % 6 == 0: _angefahren()
	elif zustand != Z.FAHREN and b.st.crashed:                                          # faellt oder rutscht noch
		# Ruhe nach dem, was es wirklich zuruecklegt: im Liegen meldet der Koerper immer noch .13 m/s und .21 rad/s (die Schwerkraft eines Takts), damit galt es nie als ruhig und liess sich erst nach 11 s aufheben
		var x := b.global_transform; var weit := maxf(x.origin.distance_to(_ruhe_x.origin), maxf((x.basis.x - _ruhe_x.basis.x).length(), (x.basis.z - _ruhe_x.basis.z).length()) * .6)
		if weit > .02: _ruhe_x = x; _ruhe_t = 0.0
		else: _ruhe_t += dt
		_mlieg_t += dt
		if _ruhe_t > .8 or _mlieg_t > 11.0: _parken(true)
func _angefahren() -> void:
	if not b.is_inside_tree() or auto: return          # ein geparktes Auto faellt nicht um
	var k := BoxShape3D.new(); k.size = Vector3(.5, .8, 1.7); var q := PhysicsShapeQueryParameters3D.new(); q.shape = k; q.collision_mask = 8; q.exclude = [b.get_rid()]; q.transform = Transform3D(b.global_basis, b.global_position + Vector3.UP * .55)
	for t: Dictionary in b.get_world_3d().direct_space_state.intersect_shape(q, 3):
		var o: Object = t.collider; var v := _tempo_von(o); if v.length() > 1.2: umwerfen(v * .55); return
## Moped kippt um und bleibt liegen (angefahren, geschubst)
func umwerfen(v: Vector3) -> void:
	if zustand == Z.FAHREN or not abgestellt or moped_liegt or auto: return
	abgestellt = false; _mlieg_t = 0.0; _ruhe_t = 0.0; _staender(false); b.crash.t = 0.0; b.st.crashed = true; b._mass_props(false); b.physics_material_override.friction = .52; b.physics_material_override.bounce = .1; b.geparkt = false; b.freeze = false; b._tele = false; b._dv = v.limit_length(7.0) + Vector3.UP * .4; b._dw = b.global_basis.z * (1.6 if v.dot(b.global_basis.x) < 0.0 else -1.6); b.sleeping = false; _ton("aufprall_leicht", b.global_position)
static func _tempo_von(o: Object) -> Vector3:
	if o == null: return Vector3.ZERO
	if o.has_meta("velocity"): return o.get_meta("velocity")
	if o.get("remote") == true and o.get("st") != null: return o.st.velocity
	return o.linear_velocity if o is RigidBody3D else Vector3.ZERO

# ---------------------------------------------------------------- Tasten
func _bereit() -> bool: return b.input_enabled and halt.is_empty()
func _wunsch() -> Vector2:
	if not fern.is_empty(): return fern.get("weg", Vector2.ZERO)
	if not _bereit() or not InputMap.has_action(&"gas"): return Vector2.ZERO
	var x: float = (Input.get_action_strength(&"rechts") - Input.get_action_strength(&"links")) * b.lenk_mal; var y := Input.get_action_strength(&"gas") - Input.get_action_strength(&"bremse"); var sy := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y); if absf(sy) > .18: y -= sy
	var k := get_viewport().get_camera_3d(); var g := gier; if k: var f := -k.global_basis.z; if Vector2(f.x, f.z).length() > .1: g = atan2(-f.x, -f.z)
	return Vector2(-sin(g) * y + cos(g) * x, -cos(g) * y - sin(g) * x).limit_length(1.0)
func _rennt() -> bool: return bool(fern.get("rennen", false)) if not fern.is_empty() else InputMap.has_action(&"kupplung") and Input.get_action_strength(&"kupplung") > .4
func _unhandled_input(e: InputEvent) -> void:
	if b == null or not is_instance_valid(b) or Game.in_menu or get_tree().paused or not b.input_enabled or not e.is_pressed() or e.is_echo(): return
	var u := get_tree().get_first_node_in_group("ui"); if u and (bool(u.offen()) or u.dialog_offen()): return
	if zustand == Z.MITFAHRT:
		if e.is_action_pressed("interagieren") or e.is_action_pressed("reset") or InputMap.has_action(&"absteigen") and e.is_action_pressed(&"absteigen"): 
			_f_nehmen(); get_viewport().set_input_as_handled(); var so := _sozius(); if so: so.taste()
		return
	if InputMap.has_action(&"absteigen") and e.is_action_pressed(&"absteigen"):
		if zustand == Z.LAUFEN and nahe and halt.is_empty() and sperre == "": aufsteigen(); get_viewport().set_input_as_handled(); return
		if zustand == Z.FAHREN: get_viewport().set_input_as_handled(); _ab_taste(); return
	if e.is_action_pressed("interagieren"):
		if zustand == Z.LAUFEN and nahe and halt.is_empty() and sperre == "":
			if not tanken.druck(): _f_nehmen(); aufsteigen()
			get_viewport().set_input_as_handled()
		elif zustand == Z.SITZT or zustand == Z.LAUFEN and halt.is_empty() and _laden_f():
			var mc := _mcd() if zustand == Z.SITZT else _f_geber(); if halt.is_empty() and not (mc != null and mc.druck()) and zustand == Z.SITZT: sitz.aufstehen()
			get_viewport().set_input_as_handled()
		elif zustand == Z.FAHREN and not _f_vergeben():
			if _ab_taste(true): _f_nehmen(); get_viewport().set_input_as_handled()
		elif zustand == Z.LAUFEN and halt.is_empty() and sperre == "" and _f_wem() == "": var so := _sozius(); if so and so.winke(): get_viewport().set_input_as_handled()          # F sonst frei: dem Freund winken, der vorbeifaehrt
	elif zustand == Z.SITZT and (e.is_action_pressed("reset") or InputMap.has_action(&"springen") and e.is_action_pressed("springen")): _vom_tisch(); get_viewport().set_input_as_handled()
	elif e.is_action_pressed("reset") and zustand in [Z.LAUFEN, Z.GESTUERZT]: _reset(); get_viewport().set_input_as_handled()
	elif zustand == Z.LAUFEN and InputMap.has_action(&"springen") and e.is_action_pressed("springen"): if halt.is_empty(): springen(); get_viewport().set_input_as_handled()
## Absteigen mit eigener Taste (U) oder F. Rollt er noch oder sitzt er gerade erst wieder, merkt er sich das und steigt ab, sobald es geht. Geht es nicht, sagt er warum: nie einfach nichts tun
func _ab_taste(mit_f := false) -> bool:
	if not halt.is_empty(): return false
	var g := geht_ab(); if g == "": _will = 0.0; return absteigen()
	var kurz: bool = g in ["Halt erst an.", "Gerade nicht."] and (b.st.velocity as Vector3).length() < 5.0
	if kurz: _will = 3.6 if _hinten_wer() else 1.8; return true
	if mit_f and (_sag_t > 0.0 or _wirft()): return false          # F im Fahren hat auch andere Gruende (Zeitung werfen): nicht staendig melden
	_sag_nein(g); return false
var _will := 0.0; var _sag_t := 0.0
func _wirft() -> bool: var j := get_tree().get_first_node_in_group("jobs"); return j != null and j.get("current") is Dictionary and str(j.current.get("typ", "")) == "werfen"
func _sag_nein(g: String) -> void: _sag_t = 8.0; Events.toast.emit("Aussteigen" if auto else "Absteigen", "Gerade nicht. Probier es gleich noch einmal." if g == "Gerade nicht." else g, "info")
func _will_takt(dt: float) -> void:
	_sag_t = maxf(0.0, _sag_t - dt); if _will <= 0.0: return
	if zustand != Z.FAHREN or not b.input_enabled or b.st.throttle > .3: _will = 0.0; return          # gibt er wieder Gas, hat er es sich anders ueberlegt
	_will -= dt; var g := geht_ab(); if g == "Gerade nicht." and _hinten_wer(): _sozius().runter()
	if g == "":
		_will = 0.0; if absteigen() and Input.is_action_pressed(&"interagieren"): _f_nehmen()
	elif _will <= 0.0: _sag_nein(g)

## F VOR EINEM ORT (27.12.: "in online koennen andere Freunde ned absteigen"): Online starten alle vor der eigenen Garage, und dort ging mit F immer nur die Garage auf. Am Pad gab es gar keinen anderen Knopf.
## Jetzt gilt ueberall dasselbe, auch fuer Y am Pad: F kurz = was da steht (Garage, Laden, Auftrag), F halten = absteigen. Bei einer Panne umgekehrt: halten = schrauben, kurz = absteigen
## Der kurze Druck wird beim Loslassen nachgereicht, damit ihn Garage, Laden und Auftrag ganz normal bekommen
## Gemessen wird mit der echten Uhr, nicht mit der Spielzeit: Ruckelt ein schwacher Rechner, laeuft das Spiel langsamer, und aus "gehalten" wurde sonst "kurz gedrueckt"
const HALTEN := .36
var _fh := -1.0; var _fh_ab := 0; var _fh_e: InputEvent; var _nach := 0; var _nach_f := 0; var _panne_t := -1.0
func _input(e: InputEvent) -> void:
	if _nach > 0 or _fh >= 0.0 or not e.is_pressed() or e.is_echo() or not e.is_action_pressed("interagieren"): return
	if zustand != Z.FAHREN or b == null or not is_instance_valid(b) or Game.in_menu or get_tree().paused or not b.input_enabled or _still <= .15 or get_viewport().gui_get_focus_owner() is LineEdit: return
	var u := get_tree().get_first_node_in_group("ui"); if u and (bool(u.offen()) or u.dialog_offen()): return
	match _f_wem():
		"ort", "auftrag": _fh = 0.0; _fh_ab = Time.get_ticks_msec(); _fh_e = e.duplicate(); get_viewport().set_input_as_handled()
		"panne": _panne_t = 0.0; _fh_ab = Time.get_ticks_msec()
## Wie weit F gehalten ist: 0..1, sonst -1 (hud.gd zeigt den Balken)
func f_halten() -> float: return clampf(_uhr() / HALTEN, 0.0, 1.0) if _fh >= 0.0 else -1.0
func _uhr() -> float: return (Time.get_ticks_msec() - _fh_ab) * .001
func _halten_takt() -> void:
	if _panne_t < 0.0 and _fh < 0.0: return
	var an := Input.is_action_pressed(&"interagieren"); var t := _uhr()
	if _panne_t >= 0.0:
		if not an: if t < .28 and zustand == Z.FAHREN: _ab_taste()
		if not an or t >= .28: _panne_t = -1.0
	if _fh < 0.0: return
	if zustand != Z.FAHREN or not b.input_enabled or not an and t > 1.5: _fh = -1.0; return          # nach einer Pause nicht nachtraeglich
	if t >= HALTEN: _fh = -1.0; _f_nehmen(); _ab_taste(); return
	if not an: _fh = -1.0; _nach = 1; _nach_f = Engine.get_physics_frames() + 2          # kurz gedrueckt: gehoert dem Ort
## Aus _process, damit alle den Druck im selben naechsten Takt sehen (missions.gd und jobs.gd fragen die Taste dort selbst ab)
func _nachreichen() -> void:
	if _nach == 0 or Engine.get_physics_frames() < _nach_f: return
	if _nach == 3: _nach = 0; return
	var e: InputEvent = _fh_e.duplicate(); e.set("pressed", _nach == 1); Input.parse_input_event(e); _nach_f = Engine.get_physics_frames() + 3; _nach += 1
## Ein Druck auf F tut nur eine Sache: Wer damit auf- oder absteigt, startet nicht zugleich Mission, Wette oder Laden. Erst loslassen, dann neu druecken
var _f_haelt := false; var _f_takt := 0
func _f_nehmen() -> void: _f_haelt = true; _f_takt = Engine.get_physics_frames()
func _f_los() -> void: if _f_haelt and Engine.get_physics_frames() > _f_takt + 3 and not Input.is_action_pressed(&"interagieren"): _f_haelt = false
## Auch im Liegen und beim Aufstehen: sonst startete F im Startkreis die Mission, und er sass schlagartig auf dem Moped
func f_meins() -> bool: return _f_haelt or _fh >= 0.0 or _nach == 1 and Engine.get_physics_frames() < _nach_f or zustand == Z.SITZT or zustand == Z.MITFAHRT or zustand == Z.LAUFEN and _laden_f() or zustand == Z.GESTUERZT or zustand == Z.LAUFEN and _steif > 0.0 or aktiv and (nahe or sperre != "" or tanken.an()) or zustand == Z.FAHREN and _still > .15 and tanken.gilt() or kontrolle != "" and zustand == Z.FAHREN and is_instance_valid(b) and not b.input_enabled
## R: liegt das Moped in der Naehe, sofort aufrecht auf die Strasse und drauf. Sonst zu Fuss zurueck ans Moped
## Mit Freunden gibt es das nicht: aufstehen, hinlaufen, aufheben, aufsteigen. R hilft dort nur, wenn man feststeckt (an die naechste Strasse)
func _reset() -> void:
	if zustand == Z.MITFAHRT: _mit_weg(); return
	if not halt.is_empty(): return
	if zustand == Z.GESTUERZT and not _vom_moped: return
	if mit_freunden():
		if zustand != Z.LAUFEN: return
		if _fest_t > 2.0: auf_strasse()
		else: Events.toast.emit("Dein Moped steht noch, wo du es gelassen hast", "Du musst selbst hinlaufen. Auf der Karte siehst du es.", "info")
		return
	if (moped_liegt or b.st.crashed) and global_position.distance_to(b.global_position) < 30.0: b.crash.recover(b); return
	if zustand != Z.LAUFEN: return
	if _gesucht > 0: Events.toast.emit("Jetzt nicht", "Erst die Streife abhängen.", "warn"); return
	var u := get_tree().get_first_node_in_group("ui"); if u and u.has_method("abblende") and DisplayServer.get_name() != "headless": u.abblende(zum_moped)
	else: zum_moped()

func mit_freunden() -> bool: var n := get_tree().get_first_node_in_group("net"); return n != null and n.get("online") == true
## Zu Fuss an den naechsten Strassenrand, das Moped bleibt, wo es ist
func auf_strasse() -> void:
	_mit_weg(); _sitz_ende(); if zustand != Z.LAUFEN: return
	var h: Dictionary = Strecke.halt(Vector2(global_position.x, global_position.z), 150.0); if h.is_empty(): zum_moped(); return
	var p := Vector3(h.ort.x, 0, h.ort.y); p.y = _hoehe(p); _versetze(p); _krumen.clear(); _fest_t = 0.0; _fest_o = global_position; _fest_r.clear(); var k := get_tree().get_first_node_in_group("kamera_zufuss"); if k: k.schnitt()

# ---------------------------------------------------------------- Laufen
func _laufen(dt: float, w: Vector2) -> void:
	if sitz.an(): _hingesetzt(); return
	if _steif > 0.0: _steif -= dt; w = Vector2.ZERO; if _steif < .62: gang.hocke = 0.0
	if fern.get("springen", false): fern.springen = false; springen()
	if _satz(dt): return
	_bewege(dt, w, 1.30 if sitz.traegt() else RENNEN if _rennt() else GEHEN); _autos(); _leute(); _festgefahren(dt, w)
	var kam := get_viewport().get_camera_3d(); var z := Vector2.ZERO
	if kam and _still_s < 6.0: var f := -kam.global_basis.z; z = Vector2(-wrapf(atan2(-f.x, -f.z) - gier, -PI, PI), asin(clampf(f.y, -1.0, 1.0)) + .10); if absf(z.x) > 2.2: z = Vector2.ZERO
	gang.blick = z; _still_s = 0.0 if w != Vector2.ZERO else _still_s + dt
var _still_s := 0.0
func _bewege(dt: float, w: Vector2, vmax: float) -> void:
	var l := minf(w.length(), 1.0); var soll := 0.0; var steigt := _steig > 0.0; var am_boden := is_on_floor() or steigt or _haftet
	if l > .12:
		# Der Koerper hat Masse: Drehen und Tempo laufen erst an und klingen aus, nichts springt
		var d := wrapf(atan2(-w.x, -w.y) - gier, -PI, PI); var mx := lerpf(7.0, 3.6, clampf((tempo - .8) / 3.6, 0.0, 1.0)) * (1.5 if zustand == Z.HIN else 1.0) * (1.0 if am_boden else .22)
		_dreh = lerpf(_dreh, clampf(d * 8.5, -mx, mx), 1.0 - exp(-dt * 17.0))
		# Auf der Treppe eine Stufe je Schritt: gehend 2,7 Stufen in der Sekunde, rennend 5
		_trepp_t -= dt; if _trepp_t <= 0.0: _trepp_t = .08; _trepp = gang.treppe_vor(gang.ort, Basis(Vector3.UP, gier) * Vector3.FORWARD, .50 + tempo * .45) if gang.r != null and am_boden else 0.0
		if _trepp != 0.0: vmax = minf(vmax, absf(_trepp) * (5.0 if vmax > 3.0 else 2.7) * (1.0 if _trepp < 0.0 else .93))
		soll = vmax * (clampf(l, .35, 1.0) if vmax < 3.0 else clampf(l, .6, 1.0)) * clampf(cos(d) * 1.35, 0.0, 1.0)
	else: _dreh = lerpf(_dreh, 0.0, 1.0 - exp(-dt * 14.0))
	gier = wrapf(gier + _dreh * dt, -PI, PI)
	if am_boden or tempo < .5: _zug = move_toward(_zug, (4.6 if tempo < 1.8 else 3.9) if soll > tempo else (6.0 if tempo < 2.2 else 7.2), dt * 42.0) if absf(soll - tempo) > .02 else 1.5; tempo = move_toward(tempo, soll, dt * _zug)
	elif _sprung and soll > tempo: tempo = move_toward(tempo, minf(soll, 1.7), dt * 2.4)          # aus dem Stand nach vorn springen
	var vor := Basis(Vector3.UP, gier) * Vector3.FORWARD; velocity.x = vor.x * tempo; velocity.z = vor.z * tempo
	floor_snap_length = 0.0 if steigt or _sprung else .32
	if _sprung: velocity.y = _hoch if _hoch > 0.0 else velocity.y - FALL * dt; _hoch = 0.0; _steig = 0.0
	elif steigt: velocity.y = 0.0; _steig_t -= dt; _steig = 0.0 if _steig_t <= 0.0 or tempo < .2 else _steig - tempo * dt; _stufe(Vector3(velocity.x, 0, velocity.z) * dt)          # Treppe: die naechste Stufe kommt schon
	elif am_boden: velocity.y = minf(velocity.y, 0.0); _stufe(Vector3(velocity.x, 0, velocity.z) * dt)
	else: velocity.y = maxf(velocity.y - FALL * dt, -30.0)
	_fall = velocity.y if not am_boden or _sprung else _fall; move_and_slide(); _boden_wache()
	_haftet = not is_on_floor() and not _sprung and _steig <= 0.0 and _luft < .045 and _runter(dt)
	for i in get_slide_collision_count():                                                  # loses Zeug beiseite schieben
		var c := get_slide_collision(i); var o := c.get_collider(); if o is RigidBody3D and not o.freeze and o.mass < 60.0: o.apply_impulse(-c.get_normal() * minf(o.mass * .30, 6.0) * minf(tempo, 3.0) * .4, c.get_position() - o.global_position)
	if (is_on_floor() and (not _sprung or velocity.y <= .1)) or _steig > 0.0 or _haftet:
		if _luft > .12 or _sprung:
			gang.luft = 0.0
			if _fall < -8.5: stolpern(velocity * .5)
			else:
				if _sprung: _ton("fuss_sprung_auf", global_position)
				else: _tritt(global_position, clampf(-_fall * .2, .3, 1.0))
				_duck = clampf((-_fall - (4.6 if _sprung else 1.5)) * .10, 0.0, .55)
		_luft = 0.0; _fall = 0.0; _sprung = false
	else: _luft += dt; gang.faellt = _bis_boden() if velocity.y < 0.0 else 9.0
	if _duck > 0.0: _duck = maxf(0.0, _duck - dt * 1.6); gang.hocke = _duck if _steif <= 0.0 else gang.hocke
	var weg := global_position - _alt; _alt = global_position; _echt = lerpf(_echt, clampf(Vector2(weg.x, weg.z).dot(Vector2(vor.x, vor.z)) / dt, 0.0, 6.0), 1.0 - exp(-dt * 18.0)); if Vector2(global_position.x, global_position.z).distance_to(Vector2(_krumen.back().x, _krumen.back().z) if not _krumen.is_empty() else Vector2.INF) > 1.6 and is_on_floor(): _krumen.append(global_position); if _krumen.size() > 24: _krumen.pop_front()
## Treppe und Bordstein hinunter: der Boden ist nur eine Stufe tiefer, also steigt er hinab und faellt nicht
func _runter(dt: float) -> bool:
	if global_position.y - _boden(global_position, .1) > STUFE + .10: return false
	var k := KinematicCollision3D.new(); if not test_move(global_transform, Vector3.DOWN * (STUFE + .10), k): return false
	var ab := -k.get_travel().y; if k.get_normal().y < .95: ab = maxf(ab - .02 / maxf(k.get_normal().y, .4), 0.0)          # nicht auf die Kante druecken: sonst schiebt sie ihn ruckweise nach vorn
	global_position.y -= minf(ab, maxf(tempo * .80, .9 if _trepp == 0.0 else .3) * dt); velocity.y = 0.0; return true
var _haftet := false; var _trepp := 0.0; var _trepp_t := 0.0
var _duck := 0.0; var _steig := 0.0; var _steig_t := 0.0; var _dreh := 0.0; var _zug := 1.5
func _bis_boden() -> float: var h := maxf(global_position.y - _boden(global_position, .3), 0.0); return (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * FALL * h)) / FALL

# ---------------------------------------------------------------- Springen
var _sprung := false; var _hoch := 0.0; var _feder := -1.0; var _satz_t := -1.0; var _bahn := {}; var sprung_nr := 0          ## sprung_nr zaehlt mit, damit Mitspieler den Absprung sehen
## Einfedern, dann hebt er ab. Vor Mauer, Zaun oder Bank (bis Huefthoehe) stuetzt er sich ab und kommt hinueber oder hinauf
func springen() -> bool:
	if sitz.traegt(): return false
	if zustand != Z.LAUFEN or _steif > 0.0 or _feder >= 0.0 or _satz_t >= 0.0 or _sprung or _luft > .10 or _duck > .3: return false
	_feder = Gang.EINFEDERN; sprung_nr = (sprung_nr + 1) % 1000; gang.springe(tempo, 2.0 * sqrt(2.0 * SPRUNG / FALL)); return true
## true = diesen Takt fuehrt der Sprung ueber ein Hindernis
func _satz(dt: float) -> bool:
	if _feder >= 0.0:
		_feder -= dt; if _feder >= 0.0: return false
		_feder = -1.0; _bahn = _hindernis()
		if _bahn.is_empty(): _sprung = true; _hoch = sqrt(2.0 * FALL * SPRUNG); _ton("fuss_sprung_ab", global_position); return false
		_satz_t = 0.0; gang.flug(_bahn.T); gang.huerde = true; gang.hu_ort = _bahn.rand; gang.hu_vor = _bahn.vor; gang.hu_tief = _bahn.tief
	if _satz_t < 0.0: return false
	_satz_t += dt; var s := minf(_satz_t / float(_bahn.T), 1.0); var p: Vector3 = _bahn.von; p += (_bahn.vor as Vector3) * float(_bahn.D) * s; p.y += float(_bahn.a) * s * s + float(_bahn.b) * s
	velocity = (p - global_position) / dt; global_position = p; _luft += dt; _fall = velocity.y; gang.faellt = float(_bahn.T) - _satz_t; tempo = float(_bahn.D) / float(_bahn.T); _echt = lerpf(_echt, tempo, 1.0 - exp(-dt * 12.0)); _alt = p; _dreh = 0.0
	var so: float = maxf(float(_bahn.sm) - .13 / float(_bahn.D), .34); var wi := clampf(.15 / float(_bahn.D), .05, .12);          # er greift vor sich auf die Kante und geht dann an der Hand vorbei
	if _bahn.hand: gang.stuetz = _bahn.kante; gang.stuetz_k = smoothstep(0.0, so - wi, s) * (1.0 - smoothstep(so + wi * .8, so + .40, s))
	if s >= 1.0: _satz_t = -1.0; velocity.y = 0.0; tempo = minf(tempo, maxf(float(_bahn.v), 1.6)); _luft = 0.0; _fall = 0.0; gang.luft = 0.0; gang.stuetz_k = 0.0; gang.huerde = false; _tritt(global_position, .8)
	return true
func _satz_weg() -> void:
	_satz_t = -1.0; _feder = -1.0; _sprung = false; _hoch = 0.0; _dreh = 0.0; gang.stuetz_k = 0.0; gang.huerde = false
var _tast := BoxShape3D.new(); var _tq := PhysicsShapeQueryParameters3D.new(); var _eng := CapsuleShape3D.new()
## Was steht vor ihm? Tastet die Hoehe voraus ab. {} = nichts zum Hinueberkommen, sonst die Bahn des Sprungs
func _hindernis() -> Dictionary:
	var vor := Basis(Vector3.UP, gier) * Vector3.FORWARD; var o := global_position; var raum := get_world_3d().direct_space_state; var oben := HUEFTE + .35
	_tast.size = Vector3(.30, .08, .08); _tq.shape = _tast; _tq.collision_mask = 1 | 2 | 8 | 16; _tq.exclude = [get_rid()]
	var h: Array[float] = []; var weite := clampf(.60 + tempo * .30, .85, 1.95); var n := int((weite + 3.0) / .08)
	for i in n:
		_tq.transform = Transform3D(Basis(Vector3.UP, gier), o + vor * (.26 + .08 * i) + Vector3.UP * oben); _tq.motion = Vector3.ZERO
		if not raum.intersect_shape(_tq, 1).is_empty(): h.append(INF); break
		_tq.motion = Vector3.DOWN * (oben + 1.6); var c := raum.cast_motion(_tq); h.append(oben - .04 - (oben + 1.6) * float(c[0]) if c.size() == 2 and c[1] < 1.0 else -INF)
	var a := -1
	for i in h.size():
		if .26 + .08 * i > weite: break
		if h[i] > STUFE * .95: a = i; break
	if a < 0: return {}
	# Oberkante und Tiefe
	var top := 0.0; var z := a
	while z < h.size() and h[z] > top - .28 and z - a < 12: top = maxf(top, h[z]); z += 1
	if top > HUEFTE or z >= h.size(): return {}
	var da := .26 + .08 * a - .04; var tief := .08 * (z - a); var hinauf := z - a >= 12; var sm_o := da + minf(tief * .5, .30)
	for weit: float in [clampf(tempo * .62, 0.0, 2.6), 0.0]:
		var D := da + .52 if hinauf else da + tief + .42
		if weit > D: D = weit
		elif weit > 0.0: continue
		var li := int(round((D - .26) / .08)); if li >= h.size() or h[li] == INF or h[li] < -1.3 or h[li] > top + .10: continue
		var ende := o + vor * D; ende.y = o.y + h[li] + .01; if not _frei(ende): continue
		var y1 := ende.y - o.y; var sm := clampf(sm_o / D, .18, .82); var mit_hand := top > .62; var ym := maxf(top - (.46 if mit_hand else .30), .30); if hinauf: ym = maxf(ym, y1 * .72 + .10)
		var aa := (ym - y1 * sm) / (sm * sm - sm); if aa > -.8: aa = -.8
		var T := clampf(sqrt(-2.0 * aa / FALL), .76 if mit_hand else .44, .88); if D / T > 5.6 or D / T < .9: T = clampf(T, D / 5.6, D / .9)
		var frei := true; _eng.radius = .20; _eng.height = 1.15; _tq.shape = _eng; _tq.motion = Vector3.ZERO; _tq.collision_mask = 2 | 8 | 16
		for s: float in [.25, .45, .65, .85]:
			var p := o + vor * D * s; p.y += aa * s * s + (y1 - aa) * s; _tq.transform = Transform3D(Basis(), p + Vector3.UP * (.42 + .575 + (.17 if mit_hand else 0.0))); if not raum.intersect_shape(_tq, 1).is_empty(): frei = false; break
		if not frei: continue
		var seit := Basis(Vector3.UP, gier) * Vector3.LEFT
		return {von = o, vor = vor, D = D, a = aa, b = y1 - aa, T = T, sm = sm, v = tempo, hand = mit_hand, top = top, hinauf = hinauf, rand = o + vor * da + Vector3.UP * top, tief = 50.0 if hinauf else tief, kante = o + vor * (da + minf(tief * .5, .12)) + seit * .30 + Vector3.UP * (top + .015)}
	return {}
## Bordstein, Treppe, Tuerschwelle: hinaufsteigen statt anstossen
func _stufe(mot: Vector3) -> void:
	if mot.length() < .0015: return
	var ri := mot.normalized(); if not test_move(global_transform, ri * maxf(mot.length(), .05)): return
	if test_move(global_transform, Vector3.UP * STUFE): return
	var hoch := global_transform.translated(Vector3.UP * STUFE)
	for v: float in [.17, .30]:
		if test_move(hoch, ri * v): return
		var k := KinematicCollision3D.new(); if not test_move(hoch.translated(ri * v), Vector3.DOWN * (STUFE + .02), k): continue
		var dy := STUFE + k.get_travel().y; if k.get_normal().y < .72 or dy < .012: continue
		global_position.y += minf(dy + .006, STUFE); _steig = v + .05; _steig_t = maxf(.35, _steig / maxf(tempo, .3) + .06); velocity.y = 0.0; return
## Nie unter die Welt: fehlt der Boden (noch nicht geladen, Loch), traegt die Hoehenkarte
func _boden_wache() -> void:
	var y := _karte_y(global_position)
	if y == -INF:
		if _luft > 1.5 and _im_keller(global_position): _heraus()                             # im Raum aus Versehen neben den Boden geraten
		return
	if global_position.y < y - .9: global_position.y = y + .02; velocity.y = 0.0; _luft = 0.0; reset_physics_interpolation()
	var p := global_position; if absf(p.x) > 1520.0 or absf(p.z) > 2030.0: global_position = Vector3(clampf(p.x, -1520.0, 1520.0), p.y, clampf(p.z, -2030.0, 2030.0))
func _karte_y(p: Vector3) -> float: var y := _gelaende(p); return y if p.y > y - 25.0 else -INF
## Garagen und Hallen von innen liegen tief unter der Stadt: dort gilt nur ihr eigener Boden, nicht die Hoehenkarte
func _im_keller(p: Vector3) -> bool: return p.y < _gelaende(p) - 25.0
func _gelaende(p: Vector3) -> float:
	if absf(p.x) > 1535.0 or absf(p.z) > 2047.0: return -INF
	var g: Node = Game.world.sys.get("ground") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; return g.ground_y(p.x, p.z, p.y) if g and g.has_method("ground_y") else -INF
## Autos bremsen fuer dich. Erwischt dich doch eins, stolperst du und stehst wieder auf
func _autos() -> void:
	if _anstoss > 0.0 or zustand != Z.LAUFEN: return
	_aq.transform = Transform3D(Basis(), global_position + Vector3.UP * .95)
	for t: Dictionary in get_world_3d().direct_space_state.intersect_shape(_aq, 4):
		var o: Object = t.collider; var v := _tempo_von(o); v.y = 0.0; if v.length() < 2.0: continue
		var e := global_position - (o as Node3D).global_position; e.y = 0.0; if v.dot(e) < -v.length() * 2.2: continue
		stolpern(v * .55 + e.normalized() * .8); return
## An Leuten vorbei, nicht durch sie hindurch
func _leute() -> void:
	var mc := _mcd(); var ga: Variant = mc.get("gaeste") if mc else null          # im McDonald's: wer steht oder geht, laesst ihn nicht durch sich durch
	if ga is Object and is_instance_valid(ga) and ga.has_method("orte") and mc.innen(global_position):
		for q: Vector3 in ga.orte():
			var w := Vector2(global_position.x - q.x, global_position.z - q.z); var l := w.length(); if l < .50 and l > .01 and absf(global_position.y - q.y) < 1.2: w = w / l * (.50 - l) * .5; move_and_collide(Vector3(w.x, 0, w.y))
	var le: Node = Game.world.sys.get("life") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; if le == null or not is_instance_valid(le.get("passanten")): return
	for f in le.passanten.leute:
		var e := Vector2(global_position.x - f.p.x, global_position.z - f.p.z); var d := e.length(); if d < .52 and d > .01 and absf(global_position.y - f.p.y) < 1.2: e = e / d * (.52 - d) * .5; move_and_collide(Vector3(e.x, 0, e.y))
## Kommt man in alle Richtungen nicht vom Fleck, geht es ein paar Schritte zurueck, beim zweiten Mal ans Moped
func _festgefahren(dt: float, w: Vector2) -> void:
	_fest_h = maxf(0.0, _fest_h - dt); if w.length() < .3 or _steif > 0.0: return
	_fest_t += dt; var a := atan2(w.x, w.y); if _fest_r.is_empty() or _fest_r.all(func(x: float) -> bool: return absf(wrapf(x - a, -PI, PI)) > .6): _fest_r.append(a)
	if global_position.distance_to(_fest_o) > .6: _fest_o = global_position; _fest_t = 0.0; _fest_r.clear(); return
	if _fest_t > 5.0 and _fest_r.size() >= 4:
		_fest_n = _fest_n + 1 if _fest_h > 0.0 else 1; _fest_h = 25.0; _fest_t = 0.0; _fest_r.clear()
		if _fest_n >= 2 or _krumen.size() < 4: _heraus()
		else: _versetze(_krumen[maxi(0, _krumen.size() - 4)])
		_fest_o = global_position
func _heraus() -> void:
	if mit_freunden(): auf_strasse()
	else: zum_moped()
func _versetze(p: Vector3, g := gier) -> void: p = _freier_platz(p); gier = g; _auf_die_fuesse(p); if gang.r: gang.setze(p, g)

# ---------------------------------------------------------------- Aufheben und Aufsteigen
func aufsteigen() -> void:
	if zustand != Z.LAUFEN or not is_instance_valid(b) or _satz_t >= 0.0: return
	if Verwahrt.da(): _ausloesen(); return
	if not abgestellt: _parken(b.st.crashed)
	_ziel = _aufrecht_da(b.global_transform) if moped_liegt else _steh; if _ziel.origin == Vector3.INF: b.crash.recover(b); return          # eingeklemmt: wie R
	_satz_weg(); zustand = Z.HIN; _t = 0.0; nahe = false; collision_mask = 1 | 2; _weg.clear(); var l := _ziel.affine_inverse() * global_position
	_sd = -1.0
	if auto and not moped_liegt:                                                              # um das Auto herum zur Fahrertuer
		var vz := -1.0 if l.z < .15 else 1.0
		if l.x > -.95 and not (l.x < -.60 and absf(l.z) < 1.5): if l.x > .60: _weg.append(_ziel * Vector3(1.18, 0, 1.62 * vz))
		if l.x > -.95 and not (l.x < -.60 and absf(l.z) < 1.5): _weg.append(_ziel * Vector3(-1.18, 0, 1.62 * vz))
		_weg.append(_ziel * _stand(-1.0)); return
	if moped_liegt:                                                                       # es liegt auf der Seite: dorthin, wo Lenker und Bank sind, notfalls aussen herum
		_sd = -1.0 if b.global_basis.x.y > 0.0 else 1.0; _von = b.global_transform; _hebeseite(); l = _ziel.affine_inverse() * global_position; var h := 1.45 if l.z > -.1 else -1.45; if l.x * _sd < .35: _weg.append(_ziel * Vector3(_sd * .1, 0, h)); _weg.append(_ziel * Vector3(_sd * (.5 if _drueben else 1.15), 0, h * .8))
		var gr := _griffe(_von); if _drueben: _weg.append((gr[2] as Vector3) + _ziel.basis.x * _sd * .95); return
		_weg.append(((gr[0] as Transform3D).origin + (gr[1] as Transform3D).origin) * .5 + _ziel.basis.x * _sd * .46); return
	if l.x > -.25: _weg.append(_ziel * (Vector3(.15, 0, 1.35) if l.z > -.2 else Vector3(.1, 0, -1.45))); _weg.append(_ziel * (Vector3(-.55, 0, 1.15) if l.z > -.2 else Vector3(-.65, 0, -1.0)))
	_weg.append(_ziel * SEITEN[0])
## Auf welcher Seite hebt er es auf? Am liebsten da, wo es liegt. Steht dort eine Wand, von drueben (er zieht es zu sich hoch). Ist es auch dort eng, rueckt das Moped beim Aufrichten von ihm weg
func _hebeseite() -> void:
	var liegt := _sd; var z0 := _ziel; _drueben = false
	for w: Array in [[liegt, 0.0], [-liegt, 0.0], [-liegt, .3], [-liegt, .55], [-liegt, .8]]:
		_sd = w[0]; _drueben = _sd != liegt; _ziel = z0
		if w[1] > 0.0:
			var p := z0.origin - z0.basis.x * _sd * float(w[1]); p.y = _boden(p, 1.0); var yaw := z0.basis.get_euler().y; if not b.crash._platz_frei(b, p, yaw): continue
			_ziel = _auf_raeder(p, yaw)
		var frei := true
		for k: float in [0.0, .5, 1.0]: if not _steh_frei(_hebeplatz(_von.interpolate_with(_ziel, k), k)): frei = false
		if frei: return
	_sd = liegt; _drueben = false; _ziel = z0
var _drueben := false          ## hebt von der Seite der Raeder aus
func _steh_frei(p: Vector3) -> bool: _pq.collision_mask = 3; _pq.exclude = [get_rid(), b.get_rid()]; _pq.transform = Transform3D(Basis(), p + Vector3.UP * (H * .5 + .16)); return get_world_3d().direct_space_state.intersect_shape(_pq, 1).is_empty()
## Hier steht er, waehrend das Moped (Lage x) hochkommt, k = Fortschritt
func _hebeplatz(x: Transform3D, k: float) -> Vector3:
	var o: Vector3 = _griffe(x)[2] - Basis(Vector3.UP, _ziel.basis.get_euler().y) * Vector3(-_sd, 0, 0) * lerpf(.62 if _drueben else .50, .52, smoothstep(0.0, .5, k)); o.y = _boden(Vector3(o.x, _ziel.origin.y, o.z), 1.0); return o
func _hin(dt: float) -> void:
	_t += dt; var e := Vector2(_weg[0].x - global_position.x, _weg[0].z - global_position.z)
	if e.length() < (.10 if _weg.size() == 1 else .32): _weg.pop_front()
	if _weg.is_empty() or _t > (6.5 if auto else 3.2): _weg.clear(); zustand = Z.AUFRICHTEN; _t = 0.0; _von = b.global_transform; _alt = global_position; _form.set_deferred("disabled", true); velocity = Vector3.ZERO; return
	_bewege(dt, e.normalized() * clampf(e.length() * (3.0 if _weg.size() > 1 else 1.5), .36, 1.0), 2.4)          # wird am Moped langsamer, statt aus vollem Schritt stehenzubleiben
## Bodenhoehe am Standplatz neben dem Moped, gemessen vom Aufstandspunkt des aufrechten Mopeds x
func _seit_y(x: Transform3D, sd: float) -> float:
	if auto: var u: Transform3D = _nur_aufrecht(x); var a := u * _stand(sd); return clampf(_boden(a, .8) - a.y, -.30, .30)
	var p := x * Vector3(.62 * sd, 0, .34); return clampf(_boden(p, .8) - p.y, -.30, .30)
var _biegt := 0.0; var _sd := -1.0          ## _sd: auf dieser Seite steht er am Moped (-1 links, +1 rechts)
const BUECK := .78; const HEBT := .95          ## Aufheben: so lange geht er in die Hocke und greift zu, so lange hebt er (s)
## Aufheben: Er steht dort, wo Lenker und Bank liegen, geht in die Hocke, eine Hand packt den Lenker, die andere die Bank. Dann drueckt er es mit den Beinen hoch und geht dabei mit. Die Haende bleiben dran
func _aufrichten(dt: float) -> void:
	if not moped_liegt: _hindrehen(dt); return
	var bi: float = b.verschleiss.krumm() if is_instance_valid(b.verschleiss) else 0.0; if _t <= 0.0: _biegt = .75 if bi > .15 else 0.0; _heb_von = global_position
	_t += dt; var da := BUECK + HEBT; var q := clampf((_t - BUECK) / HEBT, 0.0, 1.0); var k := smoothstep(0.0, 1.0, pow(q, 1.15)); _setze_moped(_von.interpolate_with(_ziel, k)); var x := b.global_transform; var v := Basis(Vector3.UP, _ziel.basis.get_euler().y) * Vector3(-_sd, 0, 0)          # v: Blick zum Moped
	var g := _griffe(x); var mitte: Vector3 = g[2]; var ort := _hebeplatz(x, k); var an := smoothstep(0.0, .72, _t / BUECK); ort = _heb_von.lerp(ort, an); var weg := ort - global_position; global_position = ort; tempo = 0.0; _echt = lerpf(_echt, clampf(Vector2(weg.x, weg.z).dot(Vector2(v.x, v.z)) / maxf(dt, .001), 0.0, 3.0), 1.0 - exp(-dt * 18.0))
	var gz := atan2(-v.x, -v.z) - _sd * .55 * smoothstep(da - .10, da + .22, _t); gier = lerp_angle(gier, gz, 1.0 - exp(-dt * 10.0))
	var na := "l" if _sd < 0.0 else "r"; var fe := "r" if _sd < 0.0 else "l"; var zu := smoothstep(.16, BUECK - .06, _t); var ab := smoothstep(da - .06, da + .36, _t)          # ab: es steht, die Hand auf der Bank laesst los und geht ruhig zurueck 
	gang.greif = {na: {x = g[0], k = zu, f = "lenker" if zu > .8 else "offen", pol = Vector3(_sd * .6, -.3, .6)}, fe: {x = g[1], k = smoothstep(.16, BUECK - .02, _t) * (1.0 - ab), f = "umarmung" if ab < .3 else "locker", pol = Vector3(-_sd * .6, -.3, .6)}}
	# So tief und so weit vor, dass beide Arme bequem reichen
	var hs := mitte.y - ort.y + lerpf(.27, .36, smoothstep(.0, .6, k)); var vs := maxf((mitte - ort).dot(v) - .24, .04); var a := maxf(asin(clampf(vs / .47, .15, .90)), lerpf(1.15, .45, k)); var hu := clampf(hs - .47 * cos(a), .44, .93); a = acos(clampf((hs - hu) / .47, .10, .99)); var ho := (.95 - hu) / .40; gang.hocke = ho * an; gang.beuge = (a - .8 * ho) * an; if _t < da: return
	if _biegt > 0.0 and _t < da + _biegt:                                                 # Lenker und Hebel mit zwei Rucken grob geradebiegen
		var w := (_t - da) / _biegt; gang.hocke += .14 * absf(sin(w * TAU)); gang.beuge += .10 * absf(sin(w * TAU)); b.verschleiss.biegen(smoothstep(0.0, .42, w) * .6 + smoothstep(.55, .92, w) * .4); return
	if _t < da + _biegt + .30 or not _steht_fest() and _t < da + _biegt + .60: return                   # erst den Fuss abstellen, auf dem er gleich steht
	_ton("staender", b.global_position); _setze_moped(_ziel); b.crash.aufgehoben(b); _parken(false); _neig = 0.0; _neig_k = 0.0; _aufsitzen()
var _heb_von := Vector3.ZERO
## Nach dem Umfallen steht der Lenker eingeschlagen. Mit beiden Haenden dran dreht er ihn beim Aufsteigen gerade, sonst springt er beim Losfahren in einem Bild
func _lenker_gerade(dt: float) -> void: var l := move_toward(float(b.st.steer), 0.0, dt * 1.2); b.st.steer = l; b._steer = l; b._p_lenk = l; b._n_lenk = l
## Wo er das Moped anpackt (Welt): [Hand am Lenker, Hand auf der Bank, Mitte dazwischen], x = Lage des Mopeds
func _griffe(x: Transform3D) -> Array:
	var inv := b.global_transform.affine_inverse(); var n := inv * (b.visual.marker("ik_hand_l" if _sd < 0.0 else "ik_hand_r") as Node3D).global_position; var f := inv * (b.visual.marker("ik_hand_r" if _sd < 0.0 else "ik_hand_l") as Node3D).global_position; var si := inv * (b.visual.marker("ik_seat") as Node3D).global_position
	var l := n.lerp(f, .16) + Vector3(0, .01, 0); var v := Basis(Vector3.UP, _ziel.basis.get_euler().y) * Vector3(-_sd, 0, 0); var qu := (x.basis.x * _sd).normalized(); var la := v * .85 + Vector3.DOWN * .35; la = (la - qu * la.dot(qu)); if la.length() < .2: la = v
	la = la.normalized(); var s := si + (Vector3(_sd * .13, -.05, .20) if _drueben else Vector3(0, .025, .24)); var ls := -x.basis.x.normalized() * _sd; var qs := x.basis.z.normalized()
	return [Transform3D(Basis(la, qu, la.cross(qu)), x * l), Transform3D(Basis(ls, qs, ls.cross(qs)), x * s), x * ((l + s) * .5)]
## Steht am Moped: zu ihm drehen (die Fuesse treten mit), dann geht es aus genau dieser Haltung hinauf
func _hindrehen(dt: float) -> void:
	_t += dt; var s := _ziel * _stand(_sd); s.y = _boden(s, 1.0); var d := s - global_position; if Vector2(d.x, d.z).length() > .12: global_position = global_position.lerp(s, 1.0 - exp(-dt * 7.0))
	global_position.y = lerpf(global_position.y, s.y, 1.0 - exp(-dt * 12.0)); tempo = 0.0; _echt = _echt * exp(-dt * 12.0); var g: float = _ziel.basis.get_euler().y + (float(r.auf_ab.stand_gier()) if auto else AufAb.GIER * _sd); var w := wrapf(g - gier, -PI, PI); gier = wrapf(gier + clampf(w * 9.0, -5.5, 5.5) * dt, -PI, PI)
	var steht := _steht_fest()          # erst wenn beide Fuesse stehen: sonst haengt der eine noch in der Luft, waehrend der andere schon ans Moped tritt
	if _t > 1.8 or steht and (_t > .9 or absf(w) < .30 and _echt < .20 and Vector2(d.x, d.z).length() < .16): _aufsitzen()
## Beide Fuesse sind wirklich unten (nach einem Schritt sinkt der Fuss noch ein paar Bilder lang)
func _steht_fest() -> bool: return not gang._schw[0] and not gang._schw[1] and maxf(gang._fp[0].y, gang._fp[1].y) - global_position.y < .025
func _aufsitzen() -> void:
	_steh = _ziel; gang.hand = 0.0; gang.hocke = 0.0; gang.beuge = 0.0; gang.greif = {}; if r.auf_ab == null: r.auf_ab = AufAb.new(r)
	r.auf_ab.seite = _sd; r.auf_ab.boden_y = _seit_y(_ziel, _sd); r.auf_ab.merke(_ziel); gang.aus(); zustand = Z.STEIGT_AUF; _t = 0.0; r.aufsteigen(_dauer(true))
func _drauf() -> void:
	if auto and not moped_liegt: var x := b.global_transform; aufs_moped(); b._clear_motion(); b._tele = false; b.global_transform = x; drauf.emit(); return          # steht mit allen vier Raedern: bleibt genau so
	var y := _ziel.basis.get_euler().y; var o := _ziel.origin; var z := _ziel; aufs_moped(); b.teleport(o - Vector3.UP * .01, y)
	if (b._tele_x.origin as Vector3).distance_to(o) < .05 and (b._tele_x.basis as Basis).get_rotation_quaternion().angle_to(z.basis.get_rotation_quaternion()) < .06: _setze_moped(z)          # es steht schon richtig da, eingefedert: sonst huepft es mit ihm 1,5 cm hoch
	_antreten(); drauf.emit()
## Er sitzt: erst der Tritt auf den Kickstarter, dann laeuft der Motor. Wer schon Gas gibt, faehrt sofort los, Roller mit Anlasser und E-Moped auch
func _antreten() -> void:
	if r and r.has_method("_tritt_da") and r._tritt_da() and b.motor.get("aus") == false and b.motor.get("vario") != true and float(b.get("_gas")) < .2 and b.drive.get("gas", 0.0) < .2 and not Input.is_action_pressed(&"gas"): b.motor.aus = true; b._still_t = .4; b._kick_t = .50
## Sofort wieder auf dem Moped, egal was gerade war
func aufs_moped() -> void:
	if zustand == Z.FAHREN: return
	_mit_weg()
	_sitz_weg()
	zustand = Z.FAHREN; aktiv = false; nahe = false; moped_liegt = false; abgestellt = false; _vom_moped = false; _still = 0.0; tempo = 0.0; collision_layer = 0; _form.set_deferred("disabled", true); _schild = {}; halt.clear(); gang.hand = 0.0; gang.hocke = 0.0; gang.beuge = 0.0; gang.greif = {}; gang.luft = 0.0
	if is_instance_valid(r):
		if r.get("_puppe"): r.ragdoll(false)
		gang.aus(); r.top_level = false; r.transform = Transform3D.IDENTITY; r.set("gang", null); r.set("_stehend", false); r.set("_versetzt", false); r.set("_ab", false); r.set("_auf", 1.0)
	b.crash.aufgehoben(b); b.geparkt = false; b.abgestiegen = false; b.freeze = false; b.st.headlight = _licht; b.motor.running = true; _staender(false); Game.state.erase("zufuss"); verwahrt_weg(); _ziel_weg()
func _ziel_weg() -> void: if _eigenes_ziel: _eigenes_ziel = false; var h := get_tree().get_first_node_in_group("hud") if is_inside_tree() else null; if h and h.get("ziel_name") == "deinem Moped": h.setze_ziel(Vector2.INF)
## bike.teleport() ruft das: jemand versetzt das Moped, also sitzt der Fahrer wieder drauf
func versetzt() -> void: if not _selbst: aufs_moped()

# ================================================================ Sturz und Aufstehen
## crash.gd fragt je Takt, solange das Moped gestuerzt ist: true = der Spieler steht selbst auf, nichts wird zurueckgesetzt
func sturz() -> bool:
	if zustand != Z.FAHREN: return true
	if not b.drive.is_empty() or r == null or not r.get("_puppe") or _im_rennen() or b.cfg.get("leihe") == true or Game.in_menu or Game.player != b: return false
	zustand = Z.GESTUERZT; _vom_moped = true; _wucht = r.puppe.wucht() if r.get("puppe") else 0.0; _lieg_t = 0.0; _mlieg_t = 0.0; _ruhig = 0.0; abgestellt = false; moped_liegt = true; _licht = b.st.headlight; b.abgestiegen = true; return true
func stolpern(v: Vector3) -> void:
	if not zustand in [Z.LAUFEN, Z.HIN]: return
	_sitz_weg(); _satz_weg(); zustand = Z.GESTUERZT; _vom_moped = false; _lieg_t = 0.0; _ruhig = 0.0; nahe = false; collision_layer = 0; _form.set_deferred("disabled", true); velocity = Vector3.ZERO; tempo = 0.0; gang.hand = 0.0; r.ragdoll(true, v.limit_length(5.0) + Vector3.UP * 1.3); _ton("aufprall_leicht", global_position); gestolpert.emit()
func _liegen(dt: float) -> void:
	_lieg_t += dt; var ks: Array = r.puppe_koerper() if r.get("_puppe") else []; if ks.is_empty() or not is_instance_valid(ks[0]): _aufstehen(global_position, gier); return
	var k: RigidBody3D = ks[0]; var p := k.global_position; global_position = p; _ruhig = _ruhig + dt if k.linear_velocity.length() < .45 else 0.0; var y := _karte_y(p)
	var liegen := .75 if not _vom_moped else lerpf(.7, 1.7, clampf((_wucht - 3.0) / 17.0, 0.0, 1.0))          # je heftiger der Sturz, desto laenger bleibt er liegen (R holt ihn jederzeit sofort zurueck)
	if (_ruhig > liegen and _lieg_t > (1.35 if _vom_moped else .8)) or _lieg_t > (11.0 if _vom_moped else 5.0) or y != -INF and p.y < y - 1.5:
		_aufstehen(p, gier)
func _aufstehen(p: Vector3, g: float) -> void:
	if gang.r == null: gang.r = r
	if r.get("_puppe"): var bo := _boden(p, .7); var pl: Dictionary = gang.auf_ort(r, bo if absf(bo - p.y) < 1.2 else p.y - .15); p = _freier_platz(pl.p, true); gier = pl.g; gang.aus_puppe(p, gier, 1.15, pl)
	else: p = _freier_platz(p); gier = g; gang.an(r, p, g)
	_auf_die_fuesse(p); zustand = Z.LAUFEN; aktiv = true; _steif = maxf(.3, gang.auf_dauer() - .12); _duck = 0.0; _anstoss = 1.6; _krumen.clear(); _still_s = 0.0; var vm := _vom_moped; _vom_moped = false
	aufgestanden.emit(vm); merken()

# ================================================================ Sitzen
## Ab jetzt fuehrt zufuss_sitz.gd den Koerper. Der Kasten zum Anstossen ist weg, damit ihn Stuhl und Tisch nicht wegschieben
func _hingesetzt() -> void:
	_satz_weg(); zustand = Z.SITZT; nahe = false; tempo = 0.0; _echt = 0.0; velocity = Vector3.ZERO; collision_layer = 0; collision_mask = 0; _form.set_deferred("disabled", true); gang.luft = 0.0; gang.treppe = 0.0; gang.ort = global_position; merken()
func _sitzen(_dt: float) -> void:
	global_position = Vector3(gang.ort.x, sitz.p.ort.y if sitz.p.has("ort") else gang.ort.y, gang.ort.z); gier = gang.gier; _alt = global_position; _y = global_position.y; tempo = 0.0
	if not halt.is_empty() and sitz.sitzt(): sitz.aufstehen()                                # jemand haelt ihn an: aufstehen
	if not sitz.an(): var o := gang.ort as Vector3; zustand = Z.LAUFEN; _auf_die_fuesse(o, false); _krumen.clear(); _still_s = 0.0; merken()
func _sitz_weg() -> void: if sitz and (sitz.an() or sitz.beschaeftigt() or sitz.traegt()): sitz.weg()
## Mitten im Sitzen weggeholt (Menue, Festnahme): sofort neben dem Stuhl stehen, mit Helm und leeren Haenden
func _sitz_ende() -> void:
	if zustand != Z.SITZT: return
	var o: Vector3 = sitz.p.get("gang", global_position); _sitz_weg(); zustand = Z.LAUFEN; _auf_die_fuesse(o); gang.setze(o, gier)
# ================================================================ Hinten mitfahren (net/sozius.gd fuehrt, sozius_haltung.gd bewegt die Figur)
func _sozius() -> Node: return get_tree().get_first_node_in_group("sozius") if is_inside_tree() else null
func sitzt_hinten() -> bool: return zustand == Z.MITFAHRT
func hinten_auf() -> bool:
	if zustand != Z.LAUFEN or not halt.is_empty() or sperre != "" or r == null or r.get("_puppe"): return false
	fern = {}; _sitz_weg(); _satz_weg(); zustand = Z.MITFAHRT; nahe = false; tempo = 0.0; _echt = 0.0; velocity = Vector3.ZERO; collision_layer = 0; collision_mask = 0; _form.set_deferred("disabled", true); _krumen.clear(); _fest_t = 0.0; gang.luft = 0.0; gang.treppe = 0.0; gang.hand = 0.0; gang.beuge = 0.0; gang.greif = {}; _schild = {}; return true
## Je Bild: Ort und Tempo sind die des Mopeds, auf dem er sitzt
func hinten_takt(x: Transform3D, s: RefCounted) -> void:
	if zustand != Z.MITFAHRT: return
	global_position = x.origin; gier = x.basis.get_euler(EULER_ORDER_YXZ).y; _alt = global_position; _y = global_position.y; st.transform = Transform3D(Basis(Vector3.UP, gier), global_position); st.velocity = s.velocity if s else Vector3.ZERO; st.speed = st.velocity.length(); st.crashed = false; st.airborne = false; st.contact_f = true; st.contact_r = true
## Wieder auf den eigenen Fuessen. stehen = die Figur steht schon genau da, die Fuesse bleiben, wo sie sind
func hinten_ab(p: Vector3, g: float, stehen: bool) -> void:
	if zustand != Z.MITFAHRT: return
	zustand = Z.LAUFEN; if not stehen: p.y = _boden(p, 1.6); p = _freier_platz(p)
	else: p.y = _boden(p, 1.0)
	gier = g; _auf_die_fuesse(p); gang.an(r, p, g, stehen); _anstoss = 1.6; _krumen.clear(); _still_s = 0.0; merken()
## Mit dem Moped gestuerzt: er fliegt mit seinem eigenen Schwung und steht danach selbst wieder auf
func hinten_sturz(v: Vector3, plan: Dictionary) -> void:
	if zustand != Z.MITFAHRT: return
	zustand = Z.GESTUERZT; _vom_moped = true; _lieg_t = 0.0; _ruhig = 0.0; tempo = 0.0; r.ragdoll(true, v, plan); _wucht = r.puppe.wucht() if r.get("puppe") else 0.0; _ton("aufprall_leicht", global_position)
func _mit_weg() -> void: if zustand == Z.MITFAHRT: var so := _sozius(); if so: so.loesen(so.ich()); if zustand == Z.MITFAHRT: hinten_ab(global_position, gier, false)
## Aufstehen mit Leertaste oder R: Steht das Essen da, nimmt er das Tablett mit
func _vom_tisch() -> void:
	var mc := _mcd(); var be: Variant = mc.get("besuch") if mc else null
	if be is Node and be.has_method("_aufstehen"): be._aufstehen()
	else: sitz.aufstehen()
func _mcd() -> Node: return get_tree().get_first_node_in_group("mcd") if is_inside_tree() else null
## F gehoert gerade dem Laden: Saeule, Stuhl, Tablett, Rueckgabe
func _laden_f() -> bool: return _f_geber() != null
## Wem F gerade gehoert: einem Raum (shop/raeume.gd: McDonald's, Garage, Laden) oder einem Freund (life/freunde.gd). Beide haben f_meins(), hinweis(), druck()
func _f_geber() -> Node:
	var m: Node = Raeume.f_geber(global_position) if is_inside_tree() else null; if m != null: return m
	var fr := _freunde(); return fr if fr != null and bool(fr.f_meins()) else null
func _freunde() -> Node: return get_tree().get_first_node_in_group("kumpels") if is_inside_tree() else null

# ================================================================ Zurueck zum Moped, Moped holen
## Etwas geht nur mit dem Moped: sitzt der Spieler drauf oder steht es gleich hier (dann sitzt er sofort auf), true. Sonst ein kurzer Hinweis und false
func mit_moped(sag := true) -> bool:
	if zustand == Z.FAHREN: return true
	if Verwahrt.da():
		if sag: Events.toast.emit("Dein Moped ist bei der Polizei", "Hol es dort ab oder lass es im Handy herbringen. Es kostet %d €." % Verwahrt.gebuehr(), "warn")
		return false
	if halt.is_empty() and zustand != Z.GESTUERZT and global_position.distance_to(moped_ort()) < (4.0 if mit_freunden() else 40.0): b.crash.recover(b) if moped_liegt or b.st.crashed else _gleich_drauf(); return true
	if sag: Events.toast.emit("Hol erst dein Moped", "Das geht nur mit Moped. Auf der Karte siehst du, wo es steht.", "info")
	return false
func _gleich_drauf() -> void: var x := _steh if abgestellt else b.global_transform; b.teleport(x.origin, x.basis.get_euler().y)
func zum_moped() -> void:
	_mit_weg(); _sitz_ende(); if zustand != Z.LAUFEN: return
	var x := _nur_aufrecht(b.global_transform) if not moped_liegt else Transform3D(Basis(Vector3.UP, b.global_rotation.y), b.global_position); var s := _platz_neben(x); var p := x * s if s != Vector3.INF else b.global_position + Vector3(1.2, 0, 0); p.y = _boden(p, 1.2); _versetze(p, x.basis.get_euler().y - .55); _krumen.clear()
	var k := get_tree().get_first_node_in_group("kamera_zufuss"); if k: k.schnitt()
func holen_preis() -> int: return 10 + 2 * int(roundf(global_position.distance_to(moped_ort()) / 500.0)) + Verwahrt.gebuehr()
## Handy: Moped herbringen lassen. "" = steht jetzt neben dir, sonst der Grund
func holen() -> String:
	if not aktiv or zustand != Z.LAUFEN: return "Du hast dein Moped doch dabei."
	if _gesucht > 0: return "Nicht, solange die Streife dich sucht."
	if global_position.distance_to(moped_ort()) < 12.0: return "Es steht gleich hier."
	var x := _platz_hier(); if x.origin == Vector3.INF: return "Hier ist kein Platz für dein Moped. Geh ein Stück weiter."
	var pr := holen_preis(); if Verwahrt.da(): var v := Verwahrt.loesen("", pr - Verwahrt.gebuehr()); _ziel_weg(); stelle(x); Events.toast.emit("Moped ausgelöst", Verwahrt.satz(v), "ok"); return ""
	var ok := _zahle(pr, "Moped gebracht")
	if not ok: return "Dafür fehlt dir das Geld."
	_ziel_weg(); stelle(x); return ""
func _zahle(pr: int, text: String) -> bool: var e := get_tree().get_first_node_in_group("economy"); return e.bezahle(pr, text, "fahrt") if e and e.has_method("bezahle") else Game.pay(pr)
## Handy: ein anderes eigenes Moped aus der Garage herbringen lassen. Das bisherige kommt dafuer nach Hause
func bringen(id: String) -> String:
	if not aktiv or zustand != Z.LAUFEN: return "Steig dafür erst ab."
	if _gesucht > 0: return "Nicht, solange die Streife dich sucht."
	if not (Game.state.bikes as Dictionary).has(id): return "Das Moped hast du nicht."
	if Verwahrt.da(id): return "Das steht noch bei der Polizei."
	var x := _platz_hier(); if x.origin == Vector3.INF: return "Hier ist kein Platz für dein Moped. Geh ein Stück weiter."
	if not _zahle(BRINGEN, "Moped gebracht"): return "Dafür fehlt dir das Geld."
	_id = id; var e := get_tree().get_first_node_in_group("economy")
	if e and e.has_method("wechseln"): e.wechseln(id)
	else: Game.state.current = id; Events.bike_config_changed.emit()
	_ziel_weg(); stelle(x); return ""
## Freier Platz fuers Moped neben dem Spieler (aufrecht), origin INF = keiner
## Freier Platz fuer das Moped neben dem Spieler, moeglichst mit 5 m freier Fahrt nach vorn
func _platz_hier() -> Transform3D:
	var x := Transform3D(Basis(), Vector3.INF); var o := Vector3(global_position.x, global_position.y, global_position.z)
	for d: float in [2.2, 3.2, 4.5, 6.0, 8.0]:
		for i in 12:
			var a := gier + TAU * i / 12.0; var p := o + Vector3(sin(a), 0, cos(a)) * d; p.y = _boden(p, 1.5); if absf(p.y - o.y) >= 1.2 or not b.crash._platz_frei(b, p, a + 1.5) or not _sicht(o + Vector3.UP * 1.1, p + Vector3.UP * .9): continue
			for g: float in [a + 1.5, a + 1.5 - PI]:
				if _sicht(p + Vector3.UP * .7, p + Vector3(-sin(g), 0, -cos(g)) * 5.0 + Vector3.UP * .9): return _auf_raeder(p, g)
			if x.origin == Vector3.INF: x = _auf_raeder(p, a + 1.5)
	return x

# ================================================================ Bei der Polizei (law/verwahrung.gd)
## Die Streife nimmt das stehen gelassene Moped mit: Es steht danach im Hof der Polizei. grund: jagd | schild
func mitnehmen(grund: String, haerte := "locker") -> void:
	if zustand == Z.FAHREN or Verwahrt.da() or not is_instance_valid(b): return
	if not abgestellt: _parken(true)
	var preis := Verwahrt.nehmen("", grund, haerte); var h := Verwahrt.HOF; h.y = _hoehe(h); stelle(_auf_raeder(h, Verwahrt.HOF_GIER)); _ziel_weg()
	Events.toast.emit("Die Polizei hat dein Moped", "%s Abholen kostet %d €. Oder lass es dir im Handy bringen." % ["Es stand nach der Verfolgung herum." if grund == "jagd" else "Es stand ohne gültiges Kennzeichen herum.", preis], "warn"); Game.save()
func _hoehe(p: Vector3) -> float: var y := _gelaende(Vector3(p.x, 1e4, p.z)); return y if y != -INF else Geo.height(p.x, p.z)
func _ausloesen() -> void: var v := Verwahrt.loesen(); Events.toast.emit("Moped ausgelöst", Verwahrt.satz(v) + " Du kannst jetzt aufsteigen.", "ok"); merken(); Game.save()
## Er sitzt schon wieder drauf (Zuruecksetzen, Mission, Mehrspieler): Gebuehr zahlen oder anschreiben, aber nie ohne Moped dastehen
func verwahrt_weg() -> void: if Verwahrt.da(): var v := Verwahrt.loesen(); Events.toast.emit("Moped ausgelöst", "Es stand bei der Polizei. " + Verwahrt.satz(v), "info")
## Moped an einen Platz stellen (aufrecht auf dem Staender), der Spieler bleibt zu Fuss. Auch fuer die Abholung bei der Polizei
func stelle(x: Transform3D) -> void:
	if zustand == Z.FAHREN: return
	b.crash.aufgehoben(b); _parken(false); _steh = x; _neig = _staender_winkel(); _neig_k = 1.0; _staender(true); _setze_moped(_schraeg(x, _neig)); b.reset_physics_interpolation(); merken()

# ================================================================ Umschau: Hinweis und Schild
func _umschau() -> void:
	nahe = false; _schild = {}; if not aktiv or zustand != Z.LAUFEN: return
	var d := b.global_position - global_position; nahe = _steif <= 0.0 and halt.is_empty() and _abstand() < NAH and absf(d.y) < 1.7; if nahe: var fr := _freunde(); if fr and fr.f_meins(Vector2(d.x, d.z).length()): nahe = false          # der Freund steht naeher als das eigene Moped
	if Vector2(d.x, d.z).length() < 3.4 and absf(d.y) < 2.0: _schild = _schild_von(b, b.cfg, _mein_original(str(b.cfg.get("bike", ""))))
	else:
		var net := get_tree().get_first_node_in_group("net"); var andere: Dictionary = net.players if net and net.get("players") is Dictionary else {}
		for nr in andere:
			var k: Variant = andere[nr].get("knoten"); if not is_instance_valid(k) or not is_instance_valid(k.get("n")): continue
			var m: Node3D = k.n; if m.global_position.distance_to(global_position) > 3.4 or not m.get("cfg") is Dictionary: continue
			_schild = _schild_von(m, m.cfg, ("" if not m.cfg.get("original") is String else str(m.cfg.original) if str(m.cfg.original) != "" else str(andere[nr].get("name", "")))); _schild.von = str(andere[nr].get("name", "")); break
	if aktiv and not _eigenes_ziel and d.length() > 45.0:
		var h := get_tree().get_first_node_in_group("hud"); if h and h.has_method("ziel_ort") and h.ziel_ort() == Vector2.INF and h.is_visible_in_tree(): _eigenes_ziel = true; h.setze_ziel(Vector2(b.global_position.x, b.global_position.z), "deinem Moped")
func _mein_original(id: String) -> String: return Game.original_von(id) if Game.ist_original(id) else ""
static func _schild_von(k: Node3D, c: Dictionary, orig: String) -> Dictionary:
	var id := str(c.get("bike", "")); var kat: Dictionary = (Game.catalog.get("bikes", {}) as Dictionary).get(id, {}); var l: Array[String] = []; var serie: Dictionary = kat.get("stock", {}); var t: Dictionary = c.get("parts", {})
	for s: String in t: if str(t[s]) != str(serie.get(s, "")): var p: Dictionary = Game.part(str(t[s])); if not p.is_empty() and str(p.get("name", "")) != "": l.append(str(p.name))
	return {knoten = k, name = str(kat.get("name", id)), umbauten = l, original = orig, ort = k.global_position + Vector3.UP * 1.25, von = ""}
func schild() -> Dictionary: return _schild
## Der eine Hinweis zur Taste: {} | {taste, text}
func hinweis() -> Dictionary:
	if b == null or not is_instance_valid(b): return {}
	if zustand == Z.LAUFEN:
		if sperre != "": return {taste = "interagieren", text = sperre}
		if tanken.an() or nahe: var ta: Dictionary = tanken.hinweis(); if tanken.an() or not ta.is_empty(): return ta
		if nahe: return {taste = "interagieren", text = "Auslösen für %d €" % Verwahrt.gebuehr() if Verwahrt.da() else "Aufstellen und einsteigen" if moped_liegt and auto else "Einsteigen" if auto else "Aufheben und aufsteigen" if moped_liegt else "Aufsteigen"}
		if _laden_f(): return _f_geber().hinweis()
		return {taste = "reset", text = "Zur Straße" if mit_freunden() else "Zurück zum Auto" if auto else "Zurück zum Moped"} if _fest_t > 2.0 and _gesucht == 0 else {}
	if zustand == Z.MITFAHRT: return {taste = "interagieren", text = "Absteigen"} if float(st.speed) < 1.6 else {}
	if zustand == Z.SITZT: var mc := _mcd(); var h: Dictionary = mc.hinweis() if mc else {}; return h if not h.is_empty() else {taste = "interagieren", text = "Aufstehen"} if sitz.sitzt() else {}
	if kontrolle != "" and zustand == Z.FAHREN: return {taste = "interagieren", text = kontrolle} if geht_ab() == "" else {}
	if zustand == Z.GESTUERZT and _vom_moped and _lieg_t > .6 and not mit_freunden(): return {taste = "reset", text = "Zurück auf die Straße"}
	if zustand == Z.FAHREN and _still > .15 and tanken.gilt() and not _f_vergeben() and geht_ab() == "": return {taste = "interagieren", text = "Absteigen und tanken" if tanken.angebot().art == "saeule" else "Absteigen, Kanister einfüllen"}
	if zustand == Z.FAHREN and _still > .5: var fr := _freunde(); if fr and fr.hinweis_moped() != "" and not _f_vergeben() and geht_ab() == "": return {taste = "interagieren", text = fr.hinweis_moped()}
	if zustand == Z.FAHREN and _still > 1.4 and int(Game.settings.get("zufuss_gelernt", 0)) < 4 and not _f_vergeben() and geht_ab() == "": return {taste = "interagieren", text = "Aussteigen" if auto else "Absteigen"}
	return {}
## Zusatz ueber dem Hinweis eines Ladens, Auftrags oder einer Panne: so kommt man trotzdem runter. Steht immer da, sobald das Moped steht
func hinweis_ab() -> Dictionary:
	if zustand != Z.FAHREN or _still <= .3 or f_halten() >= .3 or not b.input_enabled or geht_ab() != "": return {}
	match _f_wem():
		"ort", "auftrag": return {taste = "interagieren", text = "Halten: absteigen"}
		"panne": return {taste = "interagieren", text = "Kurz: absteigen"}
	return {}
func _gelernt() -> void: var n := int(Game.settings.get("zufuss_gelernt", 0)); if n < 4: Game.settings["zufuss_gelernt"] = n + 1; Game.save_settings()

# ================================================================ Spielstand
func merken() -> void:
	if Game.state.is_empty(): return
	if zustand in [Z.FAHREN, Z.STEIGT_AUF, Z.STEIGT_AB, Z.AUFRICHTEN] or _im_keller(global_position) or _im_keller(b.global_position): Game.state.erase("zufuss"); return
	var x: Transform3D = _schraeg(_steh, _neig) if abgestellt and not moped_liegt else b.global_transform; var q := x.basis; var o: Vector3 = x.origin; var p := global_position; if zustand == Z.SITZT and sitz.p.has("gang"): p = sitz.p.gang          # neben dem Stuhl, nicht darauf
	if zustand == Z.GESTUERZT: p.y = _boden(p, 1.0)
	if zustand == Z.MITFAHRT: var h: Dictionary = Strecke.halt(Vector2(p.x, p.z), 60.0); p = Vector3(h.ort.x, 0, h.ort.y) if not h.is_empty() else p; p.y = _hoehe(p)          # am Strassenrand, nicht mitten auf der Fahrbahn
	Game.state["zufuss"] = {ort = [p.x, p.y, p.z], gier = gier, moped = [q.x.x, q.x.y, q.x.z, q.y.x, q.y.y, q.y.z, q.z.x, q.z.y, q.z.z, o.x, o.y, o.z], liegt = moped_liegt or b.st.crashed}
## Weiterspielen: Moped genau dorthin, wo es stand, Spieler dorthin, wo er war. false = nichts gespeichert, er sitzt auf dem Moped
func laden() -> bool:
	var d: Variant = Game.state.get("zufuss"); if not d is Dictionary or r == null or r.get("skel") == null: Game.state.erase("zufuss"); return false
	var m: Variant = d.get("moped"); var p: Variant = d.get("ort"); if not _zahlen(m, 12) or not _zahlen(p, 3): Game.state.erase("zufuss"); return false
	var q := Basis(Vector3(m[0], m[1], m[2]), Vector3(m[3], m[4], m[5]), Vector3(m[6], m[7], m[8])); if absf(q.determinant() - 1.0) > .05: Game.state.erase("zufuss"); return false
	var x := Transform3D(q.orthonormalized(), Vector3(m[9], m[10], m[11])); var o := Vector3(p[0], p[1], p[2]); var y := _gelaende(x.origin); if y != -INF and absf(y - x.origin.y) > 25.0: Game.state.erase("zufuss"); return false
	moped_liegt = d.get("liegt") == true; _licht = true; b.abgestiegen = true; b._tele = false; _parken(moped_liegt); _steh = _nur_aufrecht(x); _neig = _staender_winkel(); _neig_k = 1.0; _staender(not moped_liegt); b.crash.t = 0.0; _setze_moped(x); b.reset_physics_interpolation()
	var mc := _mcd(); if mc and mc.innen(o): var vor: Vector3 = mc.welt(mc.v2(mc.orte.absetzen.ort)); var gy := _gelaende(vor); vor.y = gy if gy != -INF else o.y; o = vor          # im McDonald's gespeichert: vor der Tuer weiter, drinnen ist noch nichts geladen
	gier = float(d.gier) if d.get("gier") is float else 0.0; zustand = Z.LAUFEN; aktiv = true; _auf_die_fuesse(o); gang.an(r, o, gier); gang._mz = 0.0; _pruefe_platz.call_deferred(); return true
func _pruefe_platz() -> void:
	for i in 12: await get_tree().physics_frame
	if zustand == Z.LAUFEN and not _frei(global_position + Vector3.UP * .03): _versetze(global_position)
static func _zahlen(l: Variant, n: int) -> bool: return l is Array and l.size() == n and l.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v)) and absf(float(v)) < 20000.0)

# ================================================================ Bild
func _process(dt: float) -> void:
	_nachreichen()
	if not aktiv or gang.r == null or not zustand in [Z.LAUFEN, Z.HIN, Z.AUFRICHTEN, Z.SITZT]: return
	if zustand == Z.SITZT: sitz.bild(dt); return
	var p := get_global_transform_interpolated().origin; _y = p.y if absf(p.y - _y) > .8 or _luft > .12 or _sprung or _satz_t >= 0.0 else lerpf(_y, p.y, 1.0 - exp(-dt * 17.0)); gang.ort = Vector3(p.x, gang.treppen_y(_y), p.z); gang.gier = lerp_angle(gang.gier, gier, 1.0 - exp(-dt * 30.0)); gang.v = _echt; gang.luft = _luft if _luft > .12 or (_sprung or _satz_t >= 0.0) and _luft > 0.0 else 0.0; sitz.bild(dt)
## Augenhoehe fuer die Kamera (Welt): der Kopf, wie er gerade ist
func kopf() -> Vector3:
	if is_instance_valid(r) and r.get("skel") != null and (gang.r != null or zustand in [Z.STEIGT_AB, Z.STEIGT_AUF]) and not r.get("_puppe"): return r.global_transform * (r.P[r.bi.head] as Vector3)
	return global_position + Vector3.UP * (1.55 if zustand != Z.GESTUERZT else .3)

# ================================================================ Boden, Platz, Ton
func _boden(p: Vector3, spiel: float) -> float:
	if is_inside_tree(): _rq.from = p + Vector3.UP * spiel; _rq.to = p - Vector3.UP * (spiel + 1.5); var t := get_world_3d().direct_space_state.intersect_ray(_rq); if not t.is_empty(): return t.position.y
	var y := _karte_y(p); return y if y != -INF else p.y
func _frei(p: Vector3, neben_moped := false) -> bool:
	_pq.collision_mask = 2 | 8 | 16; _pq.exclude = [get_rid()]; if is_instance_valid(b) and not neben_moped: _pq.exclude = [get_rid(), b.get_rid()]
	_pq.transform = Transform3D(Basis(), p + Vector3.UP * (H * .5 + .10)); return get_world_3d().direct_space_state.intersect_shape(_pq, 1).is_empty()
func _sicht(a: Vector3, c: Vector3) -> bool: _rq.from = a; _rq.to = c; return get_world_3d().direct_space_state.intersect_ray(_rq).is_empty()
## Naechster Platz, an dem man stehen kann, ohne durch eine Wand zu muessen
func _freier_platz(p: Vector3, neben_moped := false) -> Vector3:
	var y := _boden(p, .7); var o := Vector3(p.x, y, p.z); if _frei(o, neben_moped): return o
	for ohne_sicht in [false, true]:
		for d: float in [.35, .7, 1.1, 1.6, 2.3, 3.2, 4.5]:
			for i in 10: var a := TAU * i / 10.0 + d; var q := o + Vector3(sin(a), 0, cos(a)) * d; q.y = _boden(q, 1.0); if absf(q.y - y) < 1.1 and _frei(q, neben_moped) and (ohne_sicht or _sicht(o + Vector3.UP * .8, q + Vector3.UP * .8)): return q
	return o
func _ton(n: String, p: Vector3) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n, p)
func _tritt(p: Vector3, laut: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_inside_tree(): return
	var spieler := _sprecher(); spieler.global_position = p; spieler.stream = Sfx.stream(str(BODENKLANG.get(_untergrund(p), "schritt_hart"))); spieler.volume_db = lerpf(-13.0, -2.0, clampf(laut, 0.0, 1.0)) + randf_range(-1.5, 1.0); spieler.pitch_scale = randf_range(.92, 1.08); spieler.play()
	if laut > .55 and randf() < .3: Sfx.go("kleidung", p, -5.0)
const BODENKLANG := {grass = "schritt_gras", dirt = "schritt_gras", forest = "schritt_gras", gravel = "schritt_kies"}      ## echte Schritte je Untergrund (assets/audio/fx/schritt_*)
var _sprech: Array[AudioStreamPlayer3D] = []; var _sprech_i := 0
func _sprecher() -> AudioStreamPlayer3D:
	if _sprech.is_empty(): for i in 3: var a := AudioStreamPlayer3D.new(); a.top_level = true; a.unit_size = 4.0; a.max_distance = 30.0; a.bus = "FX" if AudioServer.get_bus_index("FX") >= 0 else "Master"; add_child(a); _sprech.append(a)
	_sprech_i = (_sprech_i + 1) % 3; return _sprech[_sprech_i]
func _untergrund(p: Vector3) -> String: _rq.from = p + Vector3.UP * .3; _rq.to = p - Vector3.UP * .4; var t := get_world_3d().direct_space_state.intersect_ray(_rq); return str((t.collider as Object).get_meta("surface", "asphalt")) if not t.is_empty() else "asphalt"
