extends Node
## ZU ENG FUERS AUTO: Wo ein Moped durchpasst, der Rocks (1,39 m breit) aber nicht, sagt das Spiel es, bevor er steckt. Steckt er doch, sagt es, wie er wieder rauskommt.
##   Kind von vierrad.gd (nur beim eigenen Auto). pruefe(richtung) -> 0 frei | 1 zu eng, ein Moped ginge durch | 2 Wand oder etwas anderes
const BREIT := 1.44; const MOPED := .84; const WEIT := 3.4          ## m: Auto mit etwas Luft, Moped mit Lenker, so weit schaut er nach vorn
const MASKE := 2 | 4                                                ## Haeuser, Mauern, Zaeune und feste Sachen. Autos und Leute zaehlen nicht, die fahren weg
var b: Node3D; var _t := 0.0; var _ruhe := 0.0; var _fest := 0.0; var _ab := Vector3.INF; var _vor := false; var _rueck := false
var _auto := BoxShape3D.new(); var _schmal := BoxShape3D.new(); var _q := PhysicsShapeQueryParameters3D.new()
func _init(auto: Node3D) -> void:
	b = auto; name = "Eng"; _auto.size = Vector3(BREIT, .85, .5); _schmal.size = Vector3(MOPED, .85, .5); _q.collision_mask = MASKE
func _physics_process(dt: float) -> void:
	_ruhe = maxf(0.0, _ruhe - dt); _t -= dt; if _t > 0.0: return
	_t = .3; if b.remote or b.abgestiegen or not is_same(Game.player, b) or b.st.crashed or Game.in_menu: _fest = 0.0; return
	var v: float = b.st.speed; var gas: float = b.st.throttle; var rueck: bool = b.st.gear < 0 or v < -.3
	_steckt(gas, rueck, v)
	if _ruhe > 0.0 or absf(v) > 9.0 or absf(v) < .25 and gas < .2: return
	if pruefe(-1.0 if rueck else 1.0) == 1:
		_ruhe = 25.0; Events.toast.emit("Zu eng fürs Auto", "Hier passt nur ein Moped durch. Nimm einen anderen Weg.", "info")
## Er gibt vorwaerts und rueckwaerts Gas und kommt in 5 s nicht vom Fleck
func _steckt(gas: float, rueck: bool, v: float) -> void:
	var p := b.global_position
	if _ab == Vector3.INF or p.distance_to(_ab) > .7: _ab = p; _fest = 0.0; _vor = false; _rueck = false; return
	if gas < .3 or absf(v) > 1.5: return
	_fest += .3; if rueck: _rueck = true
	else: _vor = true
	if _fest > 5.0 and _vor and _rueck and _ruhe < 22.0:
		_fest = 0.0; _ruhe = 25.0; Events.toast.emit("Steckst du fest?", "Drück %s, dann stehst du wieder auf der Straße." % _taste(), "info")
static func _taste() -> String: var bel: GDScript = load(""); return str(bel.name_von("reset", 0))
func _frei(form: BoxShape3D, x: Transform3D, seit: float, tief: float) -> bool:
	_q.shape = form; _q.transform = x.translated_local(Vector3(seit, 0, -tief)); return b.get_world_3d().direct_space_state.intersect_shape(_q, 1).is_empty()
func pruefe(ri := 1.0) -> int:
	if not b.is_inside_tree(): return 0
	var h := -b.global_transform.basis.z * ri; h.y = 0.0; if h.length_squared() < .01: return 0
	var steig: float = asin(clampf(-b.global_transform.basis.z.y * ri, -.5, .5)); var x := Transform3D(Basis.looking_at(h.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, steig), b.global_position + Vector3.UP * .88); var vorn := 1.2
	# Wie weit kommt das Auto geradeaus?
	_q.shape = _auto; _q.transform = x.translated_local(Vector3(0, 0, -vorn + .3)); _q.motion = x.basis * Vector3(0, 0, -WEIT); var f: PackedFloat32Array = b.get_world_3d().direct_space_state.cast_motion(_q); _q.motion = Vector3.ZERO
	if f.is_empty() or f[1] >= 1.0: return 0
	var d := vorn - .3 + f[1] * WEIT + .22
	# Das Moped muss auf ganzer Laenge durchkommen, irgendwo in der Breite des Autos
	var durch := false
	for s: float in [0.0, -.3, .3]:
		if not durch: durch = [0.0, .5, 1.0, 1.6, 2.4].all(func(e: float) -> bool: return _frei(_schmal, x, s, d + e))
	if not durch: return 2
	# Kommt das Auto daneben oder etwas schraeg vorbei, ist es nicht zu eng
	for w: float in [0.0, -.22, .22, -.45, .45]:
		var y := x; y.basis = Basis(Vector3.UP, w) * x.basis
		for s: float in [0.0, -.45, .45, -.9, .9, -1.4, 1.4]:
			if (w != 0.0 or s != 0.0) and [0.0, .45, .9, -.45, 1.35].all(func(e: float) -> bool: return _frei(_auto, y, s, (d + e) / cos(w))): return 2
	return 1
