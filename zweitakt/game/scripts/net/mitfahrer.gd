extends Node3D
## EIN MITSPIELER: Moped, Fahrer und Namensschild. Bekommt Pakete (paket.gd) und bewegt sich dazwischen weich (wiedergabe.gd).
##   setup(id, name, farbe, cfg) · neu_cfg(cfg) · paket(d, Ankunft ms) · ort() · zeige_rolle("" | "faenger") · wartet(an) = Leitung weg, "gleich wieder da" · hinter() -> ms, die er hinter der Gegenwart gezeigt wird
## Zu Fuss kann er weit weg von seinem Moped sein: Gemessen wird immer dahin, wo ich naeher bin, das Namensschild gehoert zu ihm.
## SPAREN: Ab 140 m rechnet er jedes zweite Bild, ab 450 m zehnmal je Sekunde und unsichtbar. Das Modell laedt im Hintergrund, bis dahin faehrt nur das Namensschild. Hoechstens ein neues Moped je Viertelsekunde wird aufgebaut.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Wiedergabe := preload("res://scripts/net/wiedergabe.gd")
const Crash := preload("res://scripts/bike/crash.gd")
const MOPEDS := "res://assets/models/mopeds/"
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const FIGUR := "res://assets/models/figuren/fahrer.glb"
var id := 0; var name_ := ""; var farbe := Color.WHITE; var cfg := {}
var n: Node3D                                ## bike.gd oder null (Tests ohne Bild, Modell laedt noch)
var st := Zustand.new()
var w := Wiedergabe.new(); var _tv: Array[Vector3] = []
var alter := 99.0                            ## Sekunden seit dem letzten Paket
var letzt := {}                              ## letztes gueltiges Paket
var fuss: RefCounted = null                  ## mitfuss.gd, sobald er einmal abgestiegen ist
var fehlt := false                           ## seine Leitung (oder meine) ist gerade weg
var probe_ms := -1.0                         ## Tests: gerechnete Uhr
var halle := 0                               ## Werkstatt (shop/spaet_netz.gd): 0 normal, 1 nicht zu sehen, 2 steht auf "lage", 3 zu sehen, aber durchlaessig
var lage := Transform3D(); var lage_v := Vector3.ZERO; var unten := false          ## unten = im Keller: die Autos auf der Strasse sehen ihn nicht
static var auch_ohne_bild := false          ## Pruefstand: Modelle auch ohne Bild aufbauen (dev/test_garage_netz.gd)
static var _lager := {}; static var _bau_ms := 0          ## fertig geladene Modelle bleiben da
var _jetzt := 0.0; var _luecke := 0.0; var _lag := false; var _frisch := 1.5; var _schild: Label3D; var redet := 0.0; var _ton: Sprite3D; var _rolle := ""; var _rauch_t := 0.0; var _teile := ""; var _laedt: Array = []; var _echt := 0.0; var _e := 0.0; var _stufe := 0; var _geist := false; var _stehend_war: Node3D = null

## Wer bestimmt, ob und wo man ihn sieht (Werkstatt, Garage, Szene, Rennen): jeder traegt nur seinen Wunsch ein, der wichtigste gilt. halle und lage nie direkt schreiben
const HALLE_VOR := {szene = 60, heim = 50, spaet = 50, rennen = 20}
var _hallen := {}
func halle_setze(wer: StringName, wert: int, x := Transform3D(), v := Vector3.ZERO, keller := false) -> void: _hallen[wer] = [wert, x, v, keller]; _halle_neu()
func halle_frei(wer: StringName) -> void: if _hallen.erase(wer): _halle_neu()
func _halle_neu() -> void:
	var best := -1; var e: Array = [0, Transform3D(), Vector3.ZERO, false]
	for k: StringName in _hallen: var r: int = HALLE_VOR.get(str(k), 10); if int(_hallen[k][0]) != 0 and r > best: best = r; e = _hallen[k]
	halle = e[0]; lage = e[1]; lage_v = e[2]; unten = e[3]
func setup(id_: int, nm: String, f: Color, c: Dictionary) -> void:
	id = id_; name_ = nm; farbe = f; cfg = c; process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; visible = false; w.boden = _boden
	_schild = Label3D.new(); _schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _schild.fixed_size = true; _schild.pixel_size = .00072; _schild.font_size = 56; _schild.outline_size = 12; _schild.outline_modulate = Color(.047, .043, .031, .85); _schild.line_spacing = -6.0; _schild.no_depth_test = false; _schild.render_priority = 5; _schild.outline_render_priority = 4
	if ResourceLoader.exists("res://scripts/ui/stil.gd") and DisplayServer.get_name() != "headless": _schild.font = (load("res://scripts/ui/stil.gd") as GDScript).liste()
	add_child(_schild); _schild.top_level = true; _beschrifte()
func _beschrifte() -> void:
	_schild.text = ("Fänger\n" if _rolle == "faenger" else "") + name_ + ("\ngleich wieder da" if fehlt else "\nPanne" if _panne else "\n" + _wunsch if _wunsch != "" else ""); _schild.modulate = Color("#c0bcae") if fehlt else (Color("#ff5a41") if _rolle == "faenger" else farbe.lerp(Color("#f6f3ea"), .6))
func zeige_rolle(r: String) -> void: if r != _rolle: _rolle = r; _beschrifte()
func wartet(an: bool) -> void: if an != fehlt: fehlt = an; _beschrifte()
var _panne := false                                    ## liegt mit einer Panne: steht unter dem Namen
## Sitzt er hinten bei jemandem (net/sozius.gd), ist er dort, wo dessen Moped ist
var sitz_bei: Node3D = null; var _wunsch := ""
func zeige_wunsch(t: String) -> void: if t != _wunsch: _wunsch = t; _beschrifte()
func ort() -> Vector3: return sitz_bei.global_position if is_instance_valid(sitz_bei) and sitz_bei.is_inside_tree() else fuss.ort if fuss and fuss.an else st.transform.origin
func hinter() -> float: return (_uhr() - w.versatz - w.t) if is_finite(w.t) and is_finite(w.versatz) else 0.0
func _uhr() -> float: return probe_ms if probe_ms >= 0.0 else Time.get_ticks_usec() * .001

# ------------------------------------------------------------------ Modell
static func _wege(c: Dictionary) -> Array: var p := Fahrzeug.datei(str(c.get("bike", "s51"))); return [p if p != "" else MOPEDS + "s51.glb", MOPEDS + "teile.glb", FIGUR].filter(func(x: String) -> bool: return ResourceLoader.exists(x))
## Erst im Hintergrund laden, dann aufbauen
func _bestelle() -> void:
	_laedt = _wege(cfg); for p: String in _laedt: if not _lager.has(p) and ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS: ResourceLoader.load_threaded_request(p)
func _lade_weiter() -> void:
	for p: String in _laedt:
		if _lager.has(p): continue
		match ResourceLoader.load_threaded_get_status(p):
			ResourceLoader.THREAD_LOAD_LOADED: _lager[p] = ResourceLoader.load_threaded_get(p); return          # hoechstens eins je Bild
			ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
			_: _lager[p] = null
	if Time.get_ticks_msec() - _bau_ms < 250: return
	_bau_ms = Time.get_ticks_msec(); _laedt = []; _lag = false; _modell()
func _modell() -> void:
	var art := str(cfg.get("bike", "s51")); if n and not Fahrzeug.passt(n, art): _wegwerfen()                # vom Moped ins Auto umgestiegen
	if n == null: n = Fahrzeug.neu(art); n.name = "Moped"; add_child(n); n.set_remote(true)
	n.setup(cfg); _teile = ""; var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): f.aussehen(cfg.figur if cfg.get("figur") is Dictionary else {jacke = "#" + farbe.lerp(Color("#262a30"), .35).to_html(false), helm = "#" + farbe.to_html(false), helm_art = "integral", visier = "dunkel"})
func _wegwerfen() -> void:
	sitz_bei = null
	if fuss and fuss.an: fuss.weg()
	fuss = null; n.name = "Altes"; n.visible = false; n.process_mode = Node.PROCESS_MODE_DISABLED; n.collision_layer = 0; n.queue_free(); n = null; _stehend_war = null
func neu_cfg(c: Dictionary) -> void:
	var nur := n != null and _ohne(cfg) == _ohne(c); cfg = c
	if n == null:
		if _laedt.size(): _bestelle()
	elif not nur: _bestelle()
	elif c.has("pflege") and n.get("visual") and n.visual.has_method("zustand"): n.visual.zustand(c.pflege.alter, c.pflege.schmutz)          # nur dreckiger geworden: dafuer nichts neu bauen
static func _ohne(c: Dictionary) -> Dictionary: var o := c.duplicate(); o.erase("pflege"); return o

# ------------------------------------------------------------------ Bewegung
func paket(d: Dictionary, an := -1.0) -> void:
	if not w.nimm(d, an if an >= 0.0 else _uhr()): return
	if letzt.is_empty(): st.transform = Transform3D(Basis(d.rot as Quaternion), d.pos)                    # ort() stimmt damit ab dem ersten Paket
	if w.neu_gesetzt: _frisch = 1.5
	letzt = d; alter = 0.0
## Hoehe der Fahrbahn unter ihm. Wird nur gefragt, wenn er bei fehlendem Nachschub nach unten faehrt
func _boden(p: Vector3) -> float:
	if not is_inside_tree() or get_world_3d() == null: return -INF
	var f := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .7, p - Vector3.UP * .5, 3); var h := get_world_3d().direct_space_state.intersect_ray(f); return h.position.y if h.size() else -INF
func _process(dt: float) -> void:
	alter += dt; if (n == null or _laedt.size()) and Game.world and (auch_ohne_bild or DisplayServer.get_name() != "headless"):          # die Runde gibt es schon im Menue, die Welt erst spaeter
		if _laedt.is_empty(): _bestelle()
		_lade_weiter()
	# dt ist geglaettet (die Uhr des Rechners zittert je Bild), laesst aber bei Rucklern und wenig Bildern Zeit aus: die kommt hier dazu
	var jetzt := _uhr(); var echt := dt * 1000.0 / maxf(Engine.time_scale, .05); if _jetzt > 0.0: _luecke = clampf(_luecke + jetzt - _jetzt - echt, -1000.0, 60000.0); if _luecke > (4.0 if echt > 60.0 else 50.0): echt += _luecke; _luecke = 0.0
	_jetzt = jetzt; if w.l.is_empty(): return
	_echt += echt; if _stufe == 2 and Engine.get_process_frames() % 2 == id % 2 or _stufe == 3 and _echt < 100.0: return
	echt = _echt; _echt = 0.0; _nah(); w.lauf(jetzt, echt); w.fuelle(st, echt)
	if w.neu_gesetzt or w._rest.length_squared() > 6.0: _frisch = maxf(_frisch, .6)                       # weit daneben: beim Aufholen darf es niemanden rammen
	st.transform = Transform3D(Basis(w.dreh), w.ort); if halle == 2: st.transform = lage; st.velocity = lage_v; st.airborne = false; st.crashed = false
	var v := (st.velocity as Vector3).dot(Vector3.UP.cross(st.transform.basis.x).normalized()); var s := echt * .001; st.speed = v; st.wheel_f = fposmod(st.wheel_f - v * s / .29, TAU); st.wheel_r = fposmod(st.wheel_r - (v + st.spin_r) * s / .29, TAU)
	_frisch = maxf(0.0, _frisch - s); visible = (alter < 8.0 or fehlt) and _stufe < 3 and not Game.in_menu and halle != 1; _verkehr((alter < 8.0 or fehlt) and not unten); if fuss: fuss.lauf(s)
	_zeige(s)
## Die Autos auf diesem Rechner sehen ihn (life/verkehr.gd liest die Gruppe "mitspieler"): Sie bremsen und fahren nicht durch ihn hindurch
func _verkehr(da: bool) -> void:
	if da and not is_in_group("mitspieler"): add_to_group("mitspieler")
	elif not da and is_in_group("mitspieler"): remove_from_group("mitspieler")
	global_transform = st.transform; set_meta("velocity", st.velocity)
## Faehrt er direkt neben mir, wird er in seiner Gegenwart gezeigt und nicht ein Stueck dahinter: So sitzt er da, wo er bei sich auch ist, und Beruehrungen passen
func _nah() -> void:
	var p: Variant = Game.player; var z := 0.0; if is_instance_valid(p) and p is Node3D: var e: float = (p as Node3D).global_position.distance_to(w.ort); if e < 18.0: var u: Variant = p.get("st"); z = (1.0 - smoothstep(9.0, 18.0, e)) * (1.0 - smoothstep(6.0, 14.0, (u.velocity as Vector3).distance_to(w.tempo)) if u else 1.0)
	w.nah = z

## Abgestiegen neben dem Moped stehen (in der Werkstatt) oder wieder aufsitzen
func steht(an: bool) -> void:
	var r: Variant = n.get("rider") if is_instance_valid(n) else null; if not is_instance_valid(r) or not r.has_method("absteigen") or r.get("gang") or r.get("_puppe"): return
	if an and not r._stehend and not r._ab: r.absteigen(1.3 if _stehend_war == null else .1); _stehend_war = r          # nach einem Umbau ist der Fahrer neu: gleich wieder daneben
	elif not an and _stehend_war != null: _stehend_war = null; if r._stehend or r._ab: r.aufsteigen(1.0)
## Eben noch gefuehrt oder ineinander: erst wieder fest, wenn mein Moped und seins auseinander sind. Sonst schleudert es beide weg
func _durchlaessig() -> bool:
	if halle != 0: _geist = true
	elif _geist: var p: Variant = Game.player; _geist = is_instance_valid(p) and p is Node3D and (p as Node3D).global_position.distance_to(st.transform.origin) < 2.6
	return _geist

## Derselbe Abwurf wie beim eigenen Fahrer (crash.gd). Art, Schwung und Drehung ergeben sich aus dem, was vom Moped ohnehin ankommt
func _sturz(f: Node3D) -> void:
	if not _lag: f.ragdoll(false); return
	var B := st.transform.basis.orthonormalized(); var vor := st.velocity; for x in _tv: if x.length() > vor.length(): vor = x
	var v := st.velocity; var dr: Vector3 = w.dreht; var Bn := B
	if letzt.get("crashed", false): v = letzt.velocity; Bn = Basis(letzt.rot as Quaternion); if (letzt.angular as Vector3).length() > dr.length(): dr = letzt.angular          # das juengste Paket weiss schon, wie es liegt
	var art := Crash.art_fern(v, dr, vor, Bn)
	var ab := Crash.abwurf(art, 3.0, st.velocity, dr, vor, Bn, B * Vector3(0, .5, .2)); var zu := Vector3.ZERO
	if letzt.get("crashed", false): zu = (letzt.pos as Vector3) - st.transform.origin; zu = zu.limit_length(4.0) if zu.dot(vor) < 0.0 else Vector3.ZERO          # das Bild war schon durch die Mauer durch: er stuerzt davor
	f.ragdoll(true, ab.v, {w = ab.w, art = art, versatz = zu})
## Er spricht gerade (stimme.gd setzt redet 0..1): Lautsprecher ueber dem Namen
func _ton_bild(dt: float) -> void:
	if _ton == null:
		if DisplayServer.get_name() == "headless": return
		_ton = Sprite3D.new(); _ton.texture = (load("res://scripts/ui/symbole.gd") as GDScript).bild("ton"); _ton.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _ton.fixed_size = true; _ton.pixel_size = _schild.pixel_size * 62.0 / _ton.texture.get_height(); _ton.modulate = Color(1, 1, 1, 0); _ton.render_priority = 1; add_child(_ton); _ton.top_level = true
	_ton.modulate.a = move_toward(_ton.modulate.a, _schild.modulate.a if redet > 0.0 else 0.0, dt * (9.0 if redet > 0.0 else 3.0)); _ton.visible = _schild.visible and _ton.modulate.a > .01
	_ton.global_position = _schild.global_position; _ton.offset.y = (_schild.text.count("\n") * 34.0 + 68.0) / 62.0 * _ton.texture.get_height()
func _zeige(dt: float) -> void:
	var kam := get_viewport().get_camera_3d() if is_inside_tree() else null; var o := st.transform.origin; var e := kam.global_position.distance_to(o) if kam else 0.0          # bis zum Moped
	# er = der Mensch, zu Fuss vielleicht ganz woanders
	var er := ort(); var ek := kam.global_position.distance_to(er) if kam else 0.0; _e = minf(e, ek); var neu := 3 if _e > 450.0 else (2 if _e > 140.0 else 0); if neu != _stufe: _stufe = neu; if n: n.set_process(neu < 3)
	_schild.visible = visible and ek < 140.0; if _schild.visible: _schild.global_position = er + Vector3.UP * (2.05 + clampf(ek * .006, 0.0, .5)); _schild.modulate.a = 1.0 - smoothstep(90.0, 140.0, ek); _schild.outline_modulate.a = .85 * _schild.modulate.a
	if redet > 0.0 or _ton != null: _ton_bild(dt)
	if n == null: return
	n.apply_remote(st); n.set("_net_v", Vector3.ZERO); n.global_transform = st.transform          # das Tempo steckt schon in der Stelle, sonst zittert es
	if _stufe == 3: return
	if fuss: fuss.bild(dt)
	var l := letzt; if bool(l.get("panne", false)) != _panne: _panne = not _panne; _beschrifte()
	if not st.crashed: _tv.append(st.velocity); if _tv.size() > 18: _tv.pop_front()                    # das Tempo kurz vor einem Sturz
	if st.crashed != _lag:                                                                              # Sturz: der Fahrer fliegt auch hier herunter
		_lag = st.crashed; var f: Variant = n.get("rider"); if is_instance_valid(f) and (not (fuss and fuss.an) or fuss._liegt) and f.has_method("ragdoll"): _sturz(f)
		if not _lag: _frisch = 1.5
	var eb := 8 if bool(Game.regel("stoss")) and not _lag and _frisch <= 0.0 and alter < .6 and not fehlt and not _durchlaessig() else 0
	if halle != 0: _geist = true
	if n.collision_layer != eb: n.collision_layer = eb          # Regel "Zusammenstoesse"; frisch gesetzt oder geraten erst einmal durchlaessig
	if e > 140.0: return
	var ab := "%s%s%s" % [l.schild_weg, l.spiegel_weg, l.blinker_weg]
	if ab != _teile and n.get("visual") and n.visual.has_method("zeige"):                                # abgefallene Teile fehlen auch bei den anderen
		var war := _teile; _teile = ab; if war != "" and ab.count("true") < war.count("true"): _modell(); _teile = ab
		for z: Array in [[l.schild_weg, "kennzeichen"], [l.spiegel_weg, "spiegel"], [l.blinker_weg, "blinker"]]: if z[0]: n.visual.zeige(z[1], "ohne")
	_rauch_t -= dt
	if float(l.rauch) > .08 and _rauch_t <= 0.0 and e < 110.0 and (st.engine_on or _panne):                          # kaputter Motor qualmt sichtbar
		_rauch_t = lerpf(.16, .045, l.rauch); var fx: Variant = Game.world.sys.get("fx") if Game.world and Game.world.get("sys") is Dictionary else null
		if is_instance_valid(fx) and fx.has_method("rauch"): var m: Node3D = n.visual.marker("fx_exhaust") if n.get("visual") and n.visual.has_method("marker") else null; var g := lerpf(.62, .30, l.rauch); fx.rauch(m.global_position if m else o + Vector3.UP * .35, st.velocity * .25 + st.transform.basis.z * 1.1 + Vector3.UP * .35, .16 + .22 * float(l.rauch), Color(g, g, g * 1.04, .22 + .34 * float(l.rauch)), 1.7, 3.4)
