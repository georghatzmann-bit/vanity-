extends Node
## BESTELLSAEULE im Schnellrestaurant: Die Kamera geht an den Bildschirm, man bestellt wie in echt. Alle Bilder sind eigene Bilder unseres Essens (blender/mcd_essen.py), kein Firmenzeichen.
##   oeffne(s)      s = mcd.saeule(nr): {nr, schirm Node3D (Bildmitte, +Z zum Gast), schirm_gr Vector2 (m)} · schliesse(grund) · offen()
##   Maus: zeigen, klicken, rollen, ziehen · Pfeile/WASD/Steuerkreuz/Stick + Enter/Leertaste/F/A · zurueck = Ruecktaste/Esc/B/rechte Maustaste
##   Ablauf: start (hier essen, mitnehmen, wie letztes Mal) -> karte -> gericht (alles auf einer Seite: Menue, Groesse, Beilage, Getraenk, Sosse) -> nummer -> zahlen -> fertig. Fuer mehrere Sachen ueber den Warenkorb. Nummer und Geld laufen ueber net/mcd_netz.gd (Gruppe "mcd_netz")
##   Gezeichnet wird auf 900 x 1600 in einen SubViewport, nur wenn sich etwas aendert. Die drei anderen Saeulen zeigen startbild().
signal bestellt(sachen: Array, summe_ct: int, hier: bool)
signal geschlossen(grund: String)          ## "fertig" | "weg" | "zeit" | "abbruch" (Sturz, Festnahme, Menue ...)
signal tippt(ort: Vector3)
signal nimmt_nummer(n: int)
signal zahlt()
signal bon_da()
const Karte := preload("res://scripts/shop/mcd_karte.gd")
const GR := Vector2(900, 1600)
const BILD := "res://assets/ui/mcd/%s.webp"
const FAHRT := .6                          ## s bis die Kamera am Schirm ist
const NEBEN := .32; const HELM := .17      ## so weit seitlich geht sie am eigenen Kopf vorbei (m) · Umkreis des Helms um das Kopfgelenk (m)
const ABSTAND := .45                       ## m vom Glas: dort sind die Augen der Figur (Kopfgelenk .54). Weiter weg steht die Kamera hinter dem eigenen Kragen, und die Jacke verdeckt die Knoepfe
const RUHE := 45.0; const RUHE2 := 15.0
static var ruhe_s := RUHE                  ## Pruefstand macht es kuerzer
var netz: Node
var _s := {}; var _vp: SubViewport; var _sch: Schirm; var _cam: Camera3D; var _stoff: ShaderMaterial; var _bild: MeshInstance3D; var _alt_stoff: Material
var _von := Transform3D(); var _von_fov := 70.0; var _alt_cam: Camera3D; var _u := 0.0; var _zu := false; var _grund := ""; var _still := 0.0; var _stick := Vector2.ZERO; var _wied := 0.0; var _augen := false; var _gerade := false          ## _augen: Er schaut durch die eigenen Augen, der Kopf ist die ganze Zeit weg · _gerade: Kamera ist schon am Kopf, kein Bogen

## Leuchtender Schirm mit richtigen Farben, auch fuer die Startbilder der anderen Saeulen (mcd.gd)
static func stoff(b: Texture2D) -> ShaderMaterial: var m := ShaderMaterial.new(); m.shader = load("res://shaders/mcd_schirm.gdshader"); m.set_shader_parameter("bild", b); return m
static func startbild() -> Texture2D: return load(BILD % "start") if ResourceLoader.exists(BILD % "start") else null
func _init() -> void: name = "mcd_saeule"; add_to_group("mcd_saeule"); set_process(false); set_process_input(false)
func offen() -> bool: return not _s.is_empty() and not _zu
func schirm() -> Schirm: return _sch                      ## fuer Pruefstaende

func oeffne(s: Dictionary) -> bool:
	if not _s.is_empty() or not is_instance_valid(s.get("schirm")): return false
	netz = get_tree().get_first_node_in_group("mcd_netz"); _s = s; _zu = false; _grund = ""; _u = 0.0; _still = 0.0; _stick = Vector2.ZERO
	_vp = SubViewport.new(); _vp.size = GR; _vp.size_2d_override = GR; _vp.size_2d_override_stretch = true; _vp.disable_3d = true; _vp.msaa_2d = Viewport.MSAA_4X; _vp.render_target_update_mode = SubViewport.UPDATE_ONCE; _vp.gui_disable_input = true; add_child(_vp)
	_sch = Schirm.new(); _sch.wer = self; _vp.add_child(_sch); _sch.zeige("start")
	var q := QuadMesh.new(); q.size = s.get("schirm_gr", Vector2(.45, .8)); _stoff = stoff(_vp.get_texture()); q.material = _stoff
	_bild = MeshInstance3D.new(); _bild.name = "live"; _bild.mesh = q; _bild.position.z = .0022; _bild.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; (s.schirm as Node3D).add_child(_bild)
	_alt_cam = get_viewport().get_camera_3d(); _cam = Camera3D.new(); _cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _cam.near = .03; _cam.far = _alt_cam.far if _alt_cam else 4000.0; _cam.attributes = _alt_cam.attributes if _alt_cam else null; _cam.environment = _alt_cam.environment if _alt_cam else null; add_child(_cam)
	_von = _alt_cam.global_transform if _alt_cam else _ziel(); _von_fov = _alt_cam.fov if _alt_cam else 70.0; _cam.global_transform = _von; _cam.fov = _von_fov; _cam.make_current(); Game.camera = _cam; _groesse(); _weg_waehlen()
	_spieler(false); _stell(); set_process(true); set_process_input(true); return true
func schliesse(grund := "weg") -> void:
	if _s.is_empty() or _zu: return
	_zu = true; _grund = grund; if _u >= 1.0: _weg_waehlen()
	if grund != "fertig" and netz and int((netz.meine() as Dictionary).get("st", 0)) == 1: netz.wunsch("storno")          # Aufsteller wieder zurueck
	if grund == "abbruch" or not is_instance_valid(_alt_cam): _ende()
func _ende() -> void:
	if _s.is_empty(): return
	if is_instance_valid(_alt_cam) and is_instance_valid(_cam) and _cam.current: _alt_cam.make_current(); Game.camera = _alt_cam
	for k: Node in [_bild, _cam, _vp]: if is_instance_valid(k): k.queue_free()
	_s = {}; _zu = false; set_process(false); set_process_input(false); _spieler(true); geschlossen.emit(_grund)
func _exit_tree() -> void: if not _s.is_empty(): _grund = "abbruch"; _ende()
## Spieler festhalten und wieder loslassen, Maus frei
func _spieler(frei: bool) -> void:
	var p: Node = Game.player if is_instance_valid(Game.player) else null; if p and p.has_method("set_input_enabled"): p.set_input_enabled(frei)
	var f: Node = Game.fuss if is_instance_valid(Game.fuss) else null
	if f:
		if frei: f.halt.erase("saeule")
		elif not "saeule" in f.halt: f.halt.append("saeule")
		if frei: _kopf_weg(_aussen_ohne())
	var u := get_tree().get_first_node_in_group("ui") if is_inside_tree() else null
	if u and "fremd" in u: u.fremd = null if frei else self; u._zustand()

# ------------------------------------------------------------------ Kamera
func _fov() -> float: var h: float = (_s.get("schirm_gr", Vector2(.45, .8)) as Vector2).y; return rad_to_deg(2.0 * atan(h * .5 / .86 / ABSTAND))
func _ziel() -> Transform3D:
	var x := (_s.schirm as Node3D).global_transform.orthonormalized(); var o := x.origin + x.basis.z * ABSTAND; return Transform3D(x.basis, o)
## Hat die Kamera zu Fuss den eigenen Kopf gerade ausgeblendet (durch die eigenen Augen oder ganz dicht dran)?
func _aussen_ohne() -> bool: var k := get_tree().get_first_node_in_group("kamera_zufuss") if is_inside_tree() else null; return k != null and Game.zu_fuss() and (k.get("ich") == true or k.get("_weg") == true)
func _weg_waehlen() -> void: _augen = _aussen_ohne(); _gerade = _augen or not is_instance_valid(_alt_cam) or _alt_cam.global_position.distance_to(_kopf()) < .75
func _kopf() -> Vector3: var f: Variant = Game.fuss; return f.kopf() if is_instance_valid(f) and f.has_method("kopf") else _ziel().origin
func _kopf_weg(an: bool) -> void:
	var f: Variant = Game.fuss; if not is_instance_valid(f) or not is_instance_valid(f.get("r")) or not f.r.get("mesh") is Dictionary: return
	var k: Variant = f.r.mesh.get("koerper"); if k is GeometryInstance3D and (k.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY) != an: f.r.first_person(an)
## Die Kamera bei _u: 0 = wo sie vorher war, 1 = vor dem Glas. Von hinten geht sie neben dem eigenen Kopf vorbei und erst vor ihm in die Mitte: nie durch den Helm hindurch.
## Kopf und Helm sind genau so lange zu sehen, wie sie im Bild sind. Zurueck ist es derselbe Weg rueckwaerts
func _stell() -> void:
	var a := _alt_cam.global_transform if is_instance_valid(_alt_cam) else _von; var z := _ziel(); var x := (_s.schirm as Node3D).global_transform.orthonormalized(); var inv := x.affine_inverse(); var p := inv * a.origin; var q := inv * z.origin; var u := _u
	var kopf := _kopf(); var h := inv * kopf; var o := p.lerp(q, smoothstep(0.0, 1.0, u))
	if not _gerade:
		var seit := 1.0 if p.x - h.x > -.02 else -1.0; var vorn := p.z < .4          # steht sie vor ihm, muss sie erst um die Saeule herum
		o.x = lerpf(lerpf(p.x, h.x + seit * (.50 if vorn else NEBEN), smoothstep(0.0, .32 if vorn else .55, u)), q.x, smoothstep(.62, 1.0, u)); o.y = lerpf(p.y, q.y, smoothstep(0.0, .80, u)); o.z = lerpf(p.z, q.z, smoothstep(.16 if vorn else 0.0, .78, u))
	var va := a.basis.get_euler(); var vz := z.basis.get_euler(); var w := smoothstep(0.0, .78, u); _cam.global_transform = Transform3D(Basis.from_euler(Vector3(lerp_angle(va.x, vz.x, w), lerp_angle(va.y, vz.y, w), lerp_angle(va.z, vz.z, w))), x * o)
	_cam.fov = lerpf(_alt_cam.fov if is_instance_valid(_alt_cam) else _von_fov, _fov(), smoothstep(0.0, 1.0, u))
	var weit := _cam.global_position.distance_to(kopf); var weg := _augen or u >= 1.0 or weit < HELM + .05
	if not weg and weit < .55: for e: Plane in _cam.get_frustum(): if e.distance_to(kopf) > HELM: weg = true; break
	_kopf_weg(weg)
func _groesse() -> void: var h := clampf(float(get_window().size.y) * .86, 640.0, 2160.0); var g := Vector2i(roundi(h * GR.x / GR.y), roundi(h)); if _vp.size != g: _vp.size = g; _neu()
func _neu() -> void: if is_instance_valid(_vp): _vp.render_target_update_mode = SubViewport.UPDATE_ONCE
func _process(dt: float) -> void:
	if not is_instance_valid(_s.get("schirm")): _grund = "abbruch"; _ende(); return
	if _zu:
		if not is_instance_valid(_alt_cam): _ende(); return
		_u = maxf(0.0, _u - dt / FAHRT); _stell(); if _u <= 0.0: _ende()
		return
	_u = minf(1.0, _u + dt / FAHRT); _stell(); _groesse()
	var b: Variant = Game.player.get("st") if is_instance_valid(Game.player) else null; if b != null and b.get("crashed") and not Game.zu_fuss(): schliesse("abbruch"); return
	var u := get_tree().get_first_node_in_group("ui")
	if u:
		if u.get("im_spiel") == false: schliesse("abbruch"); return
		if u.offen(): return
	if _stick != Vector2.ZERO: _wied -= dt; if _wied <= 0.0: _wied = .16; _sch.richtung(_stick)
	_sch.schritt(dt); _still += dt
	if _sch.schirm in ["nummer", "zahlen", "fertig"]: _still = 0.0
	elif _sch.schirm == "start":
		if _still > ruhe_s + RUHE2: schliesse("zeit")
	elif _still > ruhe_s:
		var f := ceili(ruhe_s + RUHE2 - _still); if _still > ruhe_s + RUHE2: schliesse("zeit"); return
		if f != _sch.frage: _sch.frage = f; _sch.neu()

# ------------------------------------------------------------------ Eingabe
func _input(e: InputEvent) -> void:
	if _s.is_empty(): return
	var u := get_tree().get_first_node_in_group("ui")
	if u:
		if u.has_method("offen") and u.offen(): return
		if u.has_method("_geraet"): u._geraet(e)
	var tu := true
	if _sch.frage > 0 and e.is_pressed() and not e.is_echo() and not e is InputEventMouseMotion:          # "Bist du noch da?": egal was er drueckt, es heisst nur ja
		_still = 0.0; _sch.frage = 0; _sch.neu(); get_viewport().set_input_as_handled(); return
	if e is InputEventMouseMotion:
		var o: Variant = _punkt(e.position); _sch.zeigt = o != null; if o != null: _sch.maus(o); if e.relative.length() > 1.5: _wach(false)
	elif e is InputEventMouseButton:
		var o: Variant = _punkt(e.position)
		match e.button_index:
			MOUSE_BUTTON_LEFT:
				if o != null: _sch.maus(o); _sch.klick(o, e.pressed)
				elif not e.pressed: _sch.klick(Vector2(-99, -99), false)
				if e.pressed: _wach()
			MOUSE_BUTTON_WHEEL_UP: if e.pressed: _wach(); _sch.rolle(-150.0)
			MOUSE_BUTTON_WHEEL_DOWN: if e.pressed: _wach(); _sch.rolle(150.0)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_XBUTTON1: if e.pressed: _wach(); _sch.zurueck()
	elif e is InputEventKey and e.pressed:
		_wach(); var k: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode; var r: Vector2 = {KEY_LEFT: Vector2.LEFT, KEY_A: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_D: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_W: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_S: Vector2.DOWN}.get(k, Vector2.ZERO)
		if r != Vector2.ZERO: _sch.richtung(r)
		elif e.echo: pass
		elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_F]: _sch.druecke()
		elif k in [KEY_BACKSPACE, KEY_ESCAPE]: _sch.zurueck()
		elif k == KEY_PAGEUP: _sch.rolle(-700.0)
		elif k == KEY_PAGEDOWN: _sch.rolle(700.0)
	elif e is InputEventJoypadButton and e.pressed:
		_wach()
		match e.button_index:
			JOY_BUTTON_A, JOY_BUTTON_Y: _sch.druecke()
			JOY_BUTTON_B: _sch.zurueck()
			JOY_BUTTON_DPAD_LEFT: _sch.richtung(Vector2.LEFT)
			JOY_BUTTON_DPAD_RIGHT: _sch.richtung(Vector2.RIGHT)
			JOY_BUTTON_DPAD_UP: _sch.richtung(Vector2.UP)
			JOY_BUTTON_DPAD_DOWN: _sch.richtung(Vector2.DOWN)
			_: pass
	elif e is InputEventJoypadMotion:
		if e.axis == JOY_AXIS_LEFT_X or e.axis == JOY_AXIS_LEFT_Y:
			var v := Vector2(Input.get_joy_axis(e.device, JOY_AXIS_LEFT_X), Input.get_joy_axis(e.device, JOY_AXIS_LEFT_Y))
			if e.axis == JOY_AXIS_LEFT_X: v.x = e.axis_value
			else: v.y = e.axis_value
			var n := Vector2.ZERO; if v.length() > .55: n = Vector2(signf(v.x), 0) if absf(v.x) > absf(v.y) else Vector2(0, signf(v.y))
			if n != _stick: _stick = n; _wied = .42; if n != Vector2.ZERO: _wach(); _sch.richtung(n)
	elif not (e is InputEventKey or e is InputEventJoypadButton): tu = false
	if tu: get_viewport().set_input_as_handled()
func _wach(ganz := true) -> void:
	var war := _still; if ganz or _sch.frage == 0: _still = 0.0
	if war > ruhe_s and ganz: _sch.frage = 0; _sch.neu()
## Bildschirmpunkt -> Punkt auf dem Glas (900 x 1600), null = daneben
func _punkt(p: Vector2) -> Variant:
	if _u < 1.0 or _zu: return null
	var x := (_s.schirm as Node3D).global_transform.orthonormalized(); var a := _cam.project_ray_origin(p); var d := _cam.project_ray_normal(p); var t: Variant = Plane(x.basis.z, x.origin).intersects_ray(a, d); if t == null: return null
	var l: Vector3 = x.affine_inverse() * (t as Vector3); var g: Vector2 = _s.get("schirm_gr", Vector2(.45, .8)); var q := Vector2(l.x / g.x + .5, .5 - l.y / g.y); return q * GR if q.x >= 0 and q.y >= 0 and q.x <= 1 and q.y <= 1 else null
func ort(p: Vector2) -> Vector3: var x := (_s.schirm as Node3D).global_transform.orthonormalized(); var g: Vector2 = _s.get("schirm_gr", Vector2(.45, .8)); return x * Vector3((p.x / GR.x - .5) * g.x, (.5 - p.y / GR.y) * g.y, .004)

# ==================================================================================================
## Der Bildschirm selbst. Felder = alles, was man druecken kann: {r Rect2, tu Callable, rolle bool, rund}
class Schirm extends Control:
	const Stil := preload("res://scripts/ui/stil.gd")
	const WEISS := Color("#ffffff"); const GRUND := Color("#f6f3ec"); const TINTE := Color("#241f1a"); const GRAU := Color("#766e62"); const LINIE := Color("#e4ded1"); const GELB := Color("#ffc52b"); const GRUEN := Color("#1f4a33"); const HELLGRUEN := Color("#e6efe3"); const ROT := Color("#c33a22")
	const KOPF := 168.0; const FUSS := 190.0; const LEISTE := 212.0
	var wer: Node; var schirm := ""; var frage := 0; var zeigt := false
	var korb: Array = []                    ## {nrs [int], ct, n}
	var hier := true; var rubrik := ""; var wahl := {}; var n := 0; var meldung := ""; var fehlt := 0
	var _f: Array = []; var _i := -1; var _mit_tasten := false; var _y := 0.0; var _yz := 0.0; var _hoch := 0.0; var _t := 0.0; var _ein := 1.0; var _druck := -1; var _druck_t := 0.0; var _tu := Callable(); var _zieh := Vector2.INF; var _zog := false; var _zieh_y := 0.0; var _md := 0.0; var _warte := ""
	static var _bilder := {}; static var _kaesten := {}
	func _init() -> void: size = Vector2(900, 1600); texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	func neu() -> void: queue_redraw(); wer._neu()
	func _netz() -> Node: return wer.netz
	func _ready() -> void: if _netz(): _netz().antwort.connect(_antwort)

	# -------------------------------------------------------------- Ablauf
	func zeige(s: String) -> void:
		schirm = s; _t = 0.0; _y = 0.0; _yz = 0.0; _ein = 0.0; _i = -1; _druck = -1; _tu = Callable(); meldung = "" if s != "korb" else meldung; _warte = ""; _zieh = Vector2.INF
		match s:
			"start": korb.clear(); wahl = {}; n = 0; rubrik = ""
			"karte": if rubrik == "": rubrik = BELIEBT
		_baue(); _vorwahl(); neu()
	func summe() -> int: return korb.reduce(func(a: int, p: Dictionary) -> int: return a + int(p.ct) * int(p.n), 0)
	func sachen() -> Array:
		var o := []; for p: Dictionary in korb: for i in int(p.n): o.append_array(p.nrs)
		return o
	func anzahl() -> int: return korb.reduce(func(a: int, p: Dictionary) -> int: return a + int(p.n), 0)
	func passt(nrs: Array) -> bool: var l := sachen(); l.append_array(nrs); return Karte.passt(l)
	func dazu(nrs: Array, gross := false) -> void: if _rein(nrs, gross): _nach_dazu()
	func _rein(nrs: Array, gross := false) -> bool:
		if not passt(nrs): voll(); return false
		for p: Dictionary in korb: if p.nrs == nrs and p.gross == gross: p.n += 1; return true
		korb.append({nrs = nrs, ct = Karte.preis(nrs, gross), n = 1, gross = gross}); return true
	func _darf() -> bool:
		if _netz() and _netz().has_method("verfolgt") and _netz().verfolgt(): sag("Im Moment nicht möglich."); return false
		return true
	func _los_gehts(h: bool) -> void:
		if not _darf(): return
		hier = h; zeige("karte"); if _heiss(): sag("Deine Lieferung wird kalt.")
	## Warme Lieferung im Gepaeck: einmal je Auftrag erinnern, bestellen darf er trotzdem
	static var _erinnert := ""
	func _heiss() -> bool:
		var j := wer.get_tree().get_first_node_in_group("jobs") as Node; var c: Variant = j.get("current") if j else null; if not c is Dictionary or float(c.get("waerme", -1.0)) < 0.0 or c.get("kalt") == true or str(c.get("id", "")) == _erinnert: return false
		_erinnert = str(c.get("id", "")); return true
	func _nach_dazu() -> void:
		zeige("karte"); if _mit_tasten: _i = _rubs().size() + 1          # mit den Tasten steht man gleich auf dem Warenkorb
		sag("Liegt im Warenkorb.")
	func voll() -> void: sag("Mehr passt nicht auf ein Tablett.")
	func sag(t: String) -> void: meldung = t; _md = 2.6; neu()
	func letztes() -> Array:
		var a: Variant = Game.state.get("mcd_letzt"); if not a is Array: return []
		for p: Variant in a: if not p is Dictionary or not p.get("nrs") is Array or (p.nrs as Array).is_empty() or not (p.nrs as Array).all(func(x: Variant) -> bool: return (x is int or x is float) and Karte.da(int(x))): return []
		return a
	func _liste(w: Dictionary) -> Array:
		var s := Karte.sache(w.nr); var o: Array = Karte.teile(w.nr)
		if w.menue: var b: Array = Karte.daten().menue.beilagen[w.beilage]; o.append(int(b[1 if w.gross else 0])); o.append(int(w.trank) + (100 if w.gross and Karte.form(w.trank) == "becher_kalt" else 0))
		elif s.has("teile") and w.has("trank"): o[-1] = int(w.trank)
		if int(w.get("sosse", 0)) > 0: o.append(int(w.sosse))
		return o
	## Alles auf einer Seite, vorbelegt mit dem letzten Mal
	func gericht(nr: int) -> void:
		wahl = {nr = nr, menue = Karte.sache(nr).has("menue_ct"), gross = false, beilage = 0, trank = 44, sosse = 0}; var m: Variant = Game.state.get("mcd_wahl")
		if m is Dictionary:
			wahl.menue = wahl.menue and m.get("menue", true) == true; wahl.gross = m.get("gross", false) == true
			for z: String in ["beilage", "getraenk", "sosse"]:
				var k: String = "trank" if z == "getraenk" else z; var v: Variant = m.get(k); if (v is int or v is float) and int(v) in _moeglich(z): wahl[k] = int(v)
		zeige("gericht")
	func _zeilen() -> Array: return ["groesse", "beilage", "getraenk", "sosse"] if wahl.menue else ["getraenk"] if Karte.sache(wahl.nr).has("teile") else ["sosse"] if _tunkt(wahl.nr) else []
	func _moeglich(z: String) -> Array:
		match z:
			"groesse": return [false, true]
			"beilage": return range((Karte.daten().menue.beilagen as Array).size())
			"getraenk": return _getraenke().map(func(q: Variant) -> int: return int(q))
		return [0] + _sossen().map(func(q: Variant) -> int: return int(q))
	func _dreh(z: String, d: int) -> void:
		var k: String = {groesse = "gross", getraenk = "trank"}.get(z, z); var l := _moeglich(z); wahl[k] = l[posmod(l.find(wahl[k]) + d, l.size())]; neu()
	func _menue(an: bool) -> void: wahl.menue = an; var i := _i; _baue(); _i = clampi(i, 0, _f.size() - 1); neu()
	## Was wirklich in den Korb kommt: nur, was auf der Seite auch als Zeile zu sehen ist
	func _fuer_mich() -> Array:
		var z := _zeilen(); var w := {nr = wahl.nr, menue = wahl.menue, gross = wahl.gross, beilage = wahl.beilage, sosse = wahl.sosse if "sosse" in z else 0}; if "getraenk" in z: w.trank = wahl.trank
		return _liste(w)
	func _merk() -> void:
		if _zeilen().is_empty(): return
		var a: Variant = Game.state.get("mcd_wahl"); var m: Dictionary = a if a is Dictionary else {}; m.merge({beilage = wahl.beilage, trank = wahl.trank, sosse = wahl.sosse, gross = wahl.gross}, true); Game.state.mcd_wahl = m
		if Karte.sache(wahl.nr).has("menue_ct"): m.menue = wahl.menue
	func _noch() -> void: _merk(); dazu(_fuer_mich(), wahl.menue and wahl.gross)
	func _jetzt() -> void: _merk(); if _rein(_fuer_mich(), wahl.menue and wahl.gross): bezahlen()
	func _tunkt(nr: int) -> bool: return Karte.form(nr) in ["schachtel_nuggets", "schachtel_gross", "schachtel_snack"]
	func bezahlen() -> void:
		var ct := summe(); if ct <= 0: return
		if not Karte.reicht(ct): fehlt = Karte.fehlt(ct); zeige("geld"); return
		if _netz() == null: return
		var b: Dictionary = _netz().meine(); if not b.is_empty() and int(b.st) in [2, 3]: zeige("offen"); return
		if hier: zeige("nummer"); _warte = "nummer"; _netz().wunsch("nummer", {s = int(wer._s.get("nr", 1))})
		else: zahlen()
	func zahlen() -> void: zeige("zahlen")
	func _antwort(was: String, ja: bool, d: Dictionary) -> void:
		if was != _warte: return
		_warte = ""
		if was == "nummer":
			if ja: n = int(d.get("n", 0)); _t = 0.0; _baue(); neu(); wer.nimmt_nummer.emit(n)
			else: zeige("korb"); sag({voll = "Gerade ist kein Aufsteller frei.", offen = "Du hast schon bestellt."}.get(str(d.get("grund", "")), "Das hat nicht geklappt. Versuch es nochmal."))
		elif was == "bezahlt":
			if ja: n = int(d.get("n", n)); Game.state.mcd_letzt = korb.duplicate(true); Game.state.mcd_hier = hier; var l := sachen(); var s := summe(); zeige("fertig"); wer.bon_da.emit(); wer.bestellt.emit(l, s, hier)
			elif d.get("grund") == "geld" and int(d.get("fehlt", 0)) > 0: fehlt = int(d.fehlt); zeige("geld")
			else: zeige("korb"); sag("Das hat nicht geklappt. Du hast nichts bezahlt.")
	func schritt(dt: float) -> void:
		_t += dt; var malen := false
		if _ein < 1.0: _ein = minf(1.0, _ein + dt / .18); malen = true
		if absf(_y - _yz) > .5: _y = lerpf(_y, _yz, 1.0 - exp(-dt * 18.0)); malen = true
		elif _y != _yz: _y = _yz; malen = true
		if _druck_t > 0.0:
			_druck_t -= dt; malen = true
			if _druck_t <= 0.0: _druck = -1; var t := _tu; _tu = Callable(); if t.is_valid(): t.call()
		if _md > 0.0: _md -= dt; if _md <= 0.0: meldung = ""; malen = true
		match schirm:
			"nummer": malen = malen or n > 0 and _t < .6; if n > 0 and _t > 1.5: zahlen()
			"zahlen":
				malen = true; if _t > .7 and _t - dt <= .7: wer.zahlt.emit()
				if _t > 1.9 and _warte == "" and _t - dt <= 1.9: _warte = "bezahlt"; _netz().wunsch("bezahlt", {sachen = sachen(), ct = summe(), hier = hier})
			"fertig": if _t > 5.0: wer.schliesse("fertig")
		if malen: neu()

	# -------------------------------------------------------------- Eingabe
	func _wo(f: Dictionary) -> Rect2: return Rect2(f.r.position - Vector2(0, _y), f.r.size) if f.get("rolle", false) else f.r
	func _bei(p: Vector2) -> int:
		for i in range(_f.size() - 1, -1, -1): if _wo(_f[i]).has_point(p) and not (_f[i].get("rolle", false) and (p.y < KOPF or p.y > 1600.0 - FUSS)): return i
		return -1
	func maus(p: Vector2) -> void:
		if _zieh != Vector2.INF and _hoch > 0.0:
			if not _zog and absf(p.y - _zieh.y) > 16.0: _zog = true; _druck = -1
			if _zog: _yz = clampf(_zieh_y - (p.y - _zieh.y), 0.0, _hoch); _y = _yz; neu(); return
		_mit_tasten = false; var i := _bei(p); if i != _i: _i = i; neu()
	func klick(p: Vector2, an: bool) -> void:
		if frage > 0:
			if not an: frage = 0; neu()
			return
		if an:
			_zieh = p; _zog = false; _zieh_y = _yz; _druck = _bei(p); neu(); if p.x >= 0.0: wer.tippt.emit(wer.ort(p))
		else:
			var i := _druck; var z := _zog; _zieh = Vector2.INF; _zog = false; _druck = -1; neu(); if not z and i >= 0 and _bei(p) == i: _los(i)
	func _los(i: int) -> void:
		if i < 0 or i >= _f.size() or _druck_t > 0.0: return
		_druck = i; _druck_t = .09; _tu = _f[i].tu; neu()
	func druecke() -> void:
		if frage > 0: frage = 0; neu(); return
		if schirm == "fertig": wer.schliesse("fertig"); return
		_mit_tasten = true; if _i < 0 or _i >= _f.size(): _vorwahl(); neu(); return
		wer.tippt.emit(wer.ort(_wo(_f[_i]).get_center())); _los(_i)
	func zurueck() -> void:
		if frage > 0: frage = 0; neu(); return
		if _druck_t > 0.0: return
		match schirm:
			"start": wer.schliesse("weg")
			"karte": var k := korb.duplicate(true); zeige("start"); korb = k          # der Warenkorb bleibt; erst "Abbrechen" leert ihn
			"gericht": zeige("karte")
			"korb", "geld", "offen": zeige("karte" if schirm == "korb" else "korb")
			"nummer", "zahlen":
				if _warte == "" and not (schirm == "zahlen" and _t > 1.8):
					if _netz() and hier: _netz().wunsch("storno")
					n = 0; zeige("korb")
			"fertig": wer.schliesse("fertig")
	func rolle(d: float) -> void: if _hoch > 0.0: _yz = clampf(_yz + d, 0.0, _hoch); neu()
	func _vorwahl() -> void:
		_i = -1; for i in _f.size(): if _f[i].get("haupt", false): _i = i
		if _i < 0 and not _f.is_empty(): _i = 0
	func richtung(r: Vector2) -> void:
		if frage > 0 or _f.is_empty(): return
		if not _mit_tasten: _mit_tasten = true; if _i < 0: _vorwahl(); neu(); return
		if _i < 0: _vorwahl(); neu(); return
		if r.x != 0.0 and _f[_i].get("art", "") == "zeile": _dreh(_f[_i].z, int(signf(r.x))); return
		var a := _wo(_f[_i]); var best := -1; var b := 1e9
		for i in _f.size():
			if i == _i or _f[i].get("maus", false): continue
			var q := _wo(_f[i]); var d := q.get_center() - a.get_center(); var vor := d.dot(r); if vor < 8.0: continue
			var luecke := (maxf(q.position.x - a.end.x, a.position.x - q.end.x) if r.x == 0.0 else maxf(q.position.y - a.end.y, a.position.y - q.end.y)); var k := vor + maxf(0.0, luecke) * 4.0 + absf(d.dot(Vector2(r.y, r.x))) * .6 + (0.0 if bool(_f[i].get("rolle", false)) == bool(_f[_i].get("rolle", false)) else 90.0)
			if k < b: b = k; best = i
		if best < 0: return
		_i = best
		if _f[best].get("rolle", false): var q: Rect2 = _f[best].r; _yz = clampf(_yz, q.end.y - (1600.0 - FUSS) + 24.0, q.position.y - KOPF - 24.0); _yz = clampf(_yz, 0.0, _hoch)
		neu()

	# -------------------------------------------------------------- Zeichnen: Werkzeug
	static func schrift(st: int) -> Font: return Stil._var("inter", st, true)
	static func kasten(fa: Color, rund := 16.0, rand := 0.0, rf := Color.BLACK) -> StyleBoxFlat:
		var k := "%s/%s/%s/%s" % [fa.to_html(), rund, rand, rf.to_html()]; if _kaesten.has(k): return _kaesten[k]
		var b := StyleBoxFlat.new(); b.bg_color = fa; b.set_corner_radius_all(int(rund)); b.corner_detail = 10; b.set_border_width_all(int(rand)); b.border_color = rf; b.anti_aliasing_size = .7; _kaesten[k] = b; return b
	func flaeche(r: Rect2, fa: Color, rund := 16.0, rand := 0.0, rf := Color.BLACK) -> void: draw_style_box(kasten(fa, rund, rand, rf), r)
	func breite(t: String, gr: int, st := 500) -> float: return schrift(st).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, gr).x
	func umbruch(t: String, w: float, gr: int, st := 500) -> PackedStringArray:
		var o := PackedStringArray(); var z := ""
		for wort in t.split(" "):
			var v := wort if z == "" else z + " " + wort
			if z != "" and breite(v, gr, st) > w: o.append(z); z = wort
			else: z = v
		o.append(z); return o
	## y = Oberkante der ersten Zeile. aus: 0 links, 1 mitte, 2 rechts. Gibt die Unterkante zurueck
	func text(t: String, x: float, y: float, gr: int, st := 500, fa := TINTE, w := 0.0, aus := 0, hoechstens := 9) -> float:
		var f := schrift(st); var l := umbruch(t, w, gr, st) if w > 0.0 else PackedStringArray([t]); var zh := roundf(gr * 1.22)
		if l.size() > hoechstens: l = l.slice(0, hoechstens); l[-1] += " …"
		for z in l: var b := f.get_string_size(z, HORIZONTAL_ALIGNMENT_LEFT, -1, gr).x; draw_string(f, Vector2(roundf(x - (b * .5 if aus == 1 else (b if aus == 2 else 0.0))), y + roundf(gr * .97)), z, HORIZONTAL_ALIGNMENT_LEFT, -1, gr, fa); y += zh
		return y
	static func bild(n_: Variant) -> Texture2D:
		var k := str(n_); if not _bilder.has(k): _bilder[k] = load(BILD % k) if ResourceLoader.exists(BILD % k) else null
		return _bilder[k]
	func male(n_: Variant, m: Vector2, gr: float) -> void: var t := bild(n_); if t: draw_texture_rect(t, Rect2(m - Vector2(gr, gr) * .5, Vector2(gr, gr)), false)
	## weisse Becher auf weissem Grund: ein Kreis in der Farbe des Getraenks dahinter
	const TON := {44: Color("#f3d9d3"), 45: Color("#d9d6d2"), 46: Color("#fde0bd"), 47: Color("#d3ecd2"), 48: Color("#f8dfcb"), 50: Color("#faf0cf"), 49: Color("#d8eaf5")}
	func speise(nr: int, m: Vector2, gr: float) -> void:
		nr %= 100; if TON.has(nr): draw_circle(m, gr * .47, TON[nr], true, -1.0, true)
		male(nr, m, gr)
	func feld(r: Rect2, tu: Callable, mehr := {}) -> void: var d := {r = r, tu = tu}; d.merge(mehr); _f.append(d)
	func _fokus(i: int, rund: float) -> void: if i == _i and _mit_tasten: var r := _wo(_f[i]).grow(7.0); draw_style_box(kasten(Color(1, 1, 1, 0), rund + 7.0, 5.0, TINTE), r)
	func _ist(i: int) -> bool: return _druck == i
	func knopf(i: int, t: String, art := "gelb", gr := 34) -> void:
		if i >= _f.size(): return
		var r := _wo(_f[i]); if _ist(i): r = r.grow(-4.0)
		if art == "leise":
			if i == _i and not _mit_tasten and zeigt: flaeche(r, Color(TINTE, .06), 14.0)
			var c := Vector2(r.position.x + 26, r.get_center().y); if t == "Zurück": draw_polyline(PackedVector2Array([c + Vector2(6, -11), c + Vector2(-6, 0), c + Vector2(6, 11)]), TINTE, 4.5, true)
			text(t, r.position.x + (50.0 if t == "Zurück" else 20.0), c.y - gr * .61, gr, 620); _fokus(i, 14.0); return
		var fa: Color = {gelb = GELB, weiss = WEISS, dunkel = GRUEN}[art]; if i == _i and not _mit_tasten and zeigt: fa = fa.darkened(.05)
		flaeche(r, fa, 14.0, 2.0 if art == "weiss" else 0.0, LINIE.darkened(.12)); var zz := umbruch(t, r.size.x - 36.0, gr, 680); text(t, r.get_center().x, r.get_center().y - zz.size() * gr * .61, gr, 680, WEISS if art == "dunkel" else TINTE, r.size.x - 36.0, 1); _fokus(i, 14.0)

	# -------------------------------------------------------------- Felder je Schirm (Lage), in derselben Reihenfolge wird gezeichnet
	var _fest := 0                          ## so viele Felder liegen fest (Kopf, Leiste, Fuss) und stehen vorn in der Liste
	func _baue() -> void:
		_f.clear(); _hoch = 0.0; var b := 900.0
		match schirm:
			"start":
				feld(Rect2(48, 1016, 392, 296), _los_gehts.bind(true), {haupt = true}); feld(Rect2(460, 1016, 392, 296), _los_gehts.bind(false)); if not letztes().is_empty(): feld(Rect2(48, 1332, 804, 148), _wie_letztes)
			"karte":
				var rub := _rubs(); var y := KOPF + 4.0; var rh := minf(134.0, (1600.0 - FUSS - KOPF - 8.0) / rub.size() - 2.0)
				for r: String in rub: feld(Rect2(0, y, LEISTE, rh), func() -> void: rubrik = r; zeige("karte"), {rub = r}); y += rh + 2.0
				feld(Rect2(40, 1450, 220, 96), func() -> void: zeige("start")); feld(Rect2(470, 1450, 390, 96), func() -> void: if not korb.is_empty(): zeige("korb"))
				var k := 0; var x0 := LEISTE + 24.0; var w := (b - x0 - 36.0 - 18.0) * .5; var h := 372.0; y = KOPF + 92
				for s: Dictionary in _sachen(rubrik): feld(Rect2(x0 + (k % 2) * (w + 18), y + (k / 2) * (h + 18), w, h), gericht.bind(int(s.nr)), {rolle = true, nr = int(s.nr), haupt = k == 0 and not _mit_tasten}); k += 1
				_hoch = maxf(0.0, y + ceilf(k * .5) * (h + 18) - (1600.0 - FUSS) + 20.0)
				if _mit_tasten:
					for f: Dictionary in _f: f.haupt = f.get("rub", "") == rubrik
			"gericht":
				if Karte.sache(wahl.nr).has("menue_ct"): feld(Rect2(60, 640, 380, 96), _menue.bind(true), {art = "menue"}); feld(Rect2(460, 640, 380, 96), _menue.bind(false), {art = "einzeln"})
				var y0 := 760.0 if Karte.sache(wahl.nr).has("menue_ct") else 640.0; var y := y0; for z: String in _zeilen(): feld(Rect2(60, y, 780, 136), _dreh.bind(z, 1), {art = "zeile", z = z}); y += 150.0
				feld(Rect2(40, 1446, 210, 100), zurueck, {art = "zurueck"}); feld(Rect2(262, 1440, 240, 112), _noch, {art = "noch"}); feld(Rect2(518, 1440, 322, 112), _jetzt, {art = "zahlen", haupt = true})
				y = y0; for z: String in _zeilen(): feld(Rect2(634, y + 20, 92, 96), _dreh.bind(z, -1), {art = "pfeil", d = -1, maus = true}); feld(Rect2(736, y + 20, 92, 96), _dreh.bind(z, 1), {art = "pfeil", d = 1, maus = true}); y += 150.0
			"korb":
				feld(Rect2(60, 1450, 370, 100), func() -> void: zeige("karte")); feld(Rect2(450, 1450, 390, 100), bezahlen, {haupt = true}); var y := KOPF + 20.0
				for i in korb.size():
					var p: Dictionary = korb[i]; feld(Rect2(580, y + 84, 76, 76), _mehr.bind(p, -1), {rolle = true}); feld(Rect2(712, y + 84, 76, 76), _mehr.bind(p, 1), {rolle = true}); feld(Rect2(782, y + 14, 68, 60), _mehr.bind(p, -99), {rolle = true}); y += 196.0
				_hoch = maxf(0.0, y - 1230.0)
			"geld": feld(Rect2(250, 1120, 400, 110), zeige.bind("korb"), {haupt = true})
			"offen": feld(Rect2(250, 1120, 400, 110), wer.schliesse.bind("weg"), {haupt = true})
			_: pass
	const BELIEBT := "Beliebt"; const LIEBLING := [11, 15, 29, 16, 23, 35, 44, 58]
	func _rubs() -> Array: return [BELIEBT] + Karte.rubriken()
	func _sachen(r: String) -> Array: return LIEBLING.filter(func(q: int) -> bool: return Karte.da(q)).map(func(q: int) -> Dictionary: return Karte.sache(q)) if r == BELIEBT else Karte.liste(r)
	func _wie_letztes() -> void:
		if not _darf(): return
		hier = Game.state.get("mcd_hier", true) == true; korb = []; for p: Dictionary in letztes(): korb.append({nrs = (p.nrs as Array).map(func(q: Variant) -> int: return int(q)), ct = Karte.preis(p.nrs, p.get("gross", false) == true), n = clampi(int(p.get("n", 1)), 1, 6), gross = p.get("gross", false) == true})
		zeige("korb")
	func _mehr(p: Dictionary, d: int) -> void:
		if d > 0 and not passt(p.nrs): voll(); return
		p.n = int(p.n) + d; if p.n <= 0: korb.erase(p)
		var i := _i; var y := _yz; if korb.is_empty(): zeige("karte"); return
		_baue(); _i = clampi(i, 0, _f.size() - 1); _yz = clampf(y, 0.0, _hoch); neu()
	func _getraenke() -> Array: return Karte.daten().menue.getraenke
	func _sossen() -> Array: return (Karte.daten().menue.sossen as Array).filter(func(q: Variant) -> bool: return Karte.da(int(q)))
	# -------------------------------------------------------------- Malen
	func _draw() -> void:
		draw_rect(Rect2(0, 0, 900, 1600), GRUND); var e := 1.0 - pow(1.0 - _ein, 3.0)
		draw_set_transform(Vector2(0, (1.0 - e) * 22.0)); call("_m_" + schirm); draw_set_transform(Vector2.ZERO)
		if _ein < 1.0 and schirm != "start": draw_rect(Rect2(0, 0, 900, 1600), Color(GRUND, (1.0 - e) * .9))
		if meldung != "" and frage == 0: var w := breite(meldung, 32, 600) + 80.0; flaeche(Rect2(450 - w * .5, 1318, w, 84), TINTE, 14.0); text(meldung, 450, 1340, 32, 600, WEISS, 0, 1)
		if frage > 0: draw_rect(Rect2(0, 0, 900, 1600), Color(TINTE, .55)); flaeche(Rect2(100, 560, 700, 420), WEISS, 20.0); text("Bist du noch da?", 450, 640, 58, 720, TINTE, 0, 1); text("Sonst fängt die Säule in %d Sekunden von vorn an." % frage, 450, 736, 32, 450, GRAU, 560, 1); flaeche(Rect2(275, 850, 350, 92), GELB, 14.0); text("Ja, weiter", 450, 874, 36, 680, TINTE, 0, 1)
	func _m_start() -> void:
		draw_rect(Rect2(0, -40, 900, 1000), GRUEN); male("held", Vector2(450, 560), 780.0)
		text("Big Mac", 60, 60, 104, 760, WEISS); text("im Menü %s" % Karte.euro(int(Karte.sache(11).menue_ct)), 64, 188, 44, 560, GELB)
		for i in 2:
			var r := _wo(_f[i]) if i < _f.size() else Rect2(); if _ist(i): r = r.grow(-4.0)
			flaeche(r, GELB if i == 0 else WEISS, 18.0, 0.0 if i == 0 else 2.0, LINIE.darkened(.12)); male("tablett" if i == 0 else "tuete", r.position + Vector2(r.size.x * .5, 108), 196.0)
			text("Hier essen" if i == 0 else "Mitnehmen", r.get_center().x, r.position.y + 214, 44, 740, TINTE, 0, 1); _fokus(i, 18.0)
		if _f.size() > 2:
			var r := _wo(_f[2]); if _ist(2): r = r.grow(-4.0)
			var l := letztes(); var nam := PackedStringArray(); var ct := 0; for p: Dictionary in l: nam.append(_posten(p.nrs)); ct += Karte.preis(p.nrs, p.get("gross", false) == true) * clampi(int(p.get("n", 1)), 1, 6)
			flaeche(r, HELLGRUEN, 18.0, 2.0, LINIE); speise(int(l[0].nrs[0]), r.position + Vector2(82, r.size.y * .5), 124.0); text("Wie letztes Mal", r.position.x + 164, r.position.y + 28, 38, 740)
			text(", ".join(nam), r.position.x + 164, r.position.y + 82, 27, 500, GRAU, r.size.x - 370, 0, 1); text(Karte.euro(ct), r.end.x - 28, r.position.y + 48, 42, 740, TINTE, 0, 2); _fokus(2, 18.0)
		text("Tippe auf den Bildschirm. Bezahlen geht hier mit Karte.", 450, 1518, 28, 450, GRAU, 0, 1)
	func _m_karte() -> void:
		var rub := _rubs(); var nrub := rub.size(); var x0 := LEISTE + 24.0
		for i in range(nrub + 2, _f.size()):
			var f: Dictionary = _f[i]; var r := _wo(f); if r.end.y < KOPF or r.position.y > 1600.0 - FUSS: continue
			if _ist(i): r = r.grow(-4.0)
			flaeche(r, WEISS, 16.0, 2.0, LINIE)
			var s := Karte.sache(f.nr); speise(int(f.nr), r.position + Vector2(r.size.x * .5, 128), 226.0); var zz := umbruch(s.name, r.size.x - 40, 31, 680).size(); text(s.name, r.position.x + 20, r.position.y + (244 if zz > 1 else 262), 31, 680, TINTE, r.size.x - 40, 0, 2); text(Karte.euro(s.ct), r.position.x + 20, r.position.y + 322, 32, 620, TINTE)
			if s.get("aktion", false): flaeche(Rect2(r.position + Vector2(14, 14), Vector2(78, 38)), GELB, 8.0); text("Neu", r.position.x + 53, r.position.y + 20, 24, 680, TINTE, 0, 1)
			_fokus(i, 16.0)
		if _y < 60.0: text(rubrik, x0, KOPF + 20 - _y, 46, 740)
		draw_rect(Rect2(0, -40, 900, KOPF + 40), GRUND); text("Was darf es sein?", 40, 62, 54, 740); var wo := "Hier essen" if hier else "Mitnehmen"; text(wo, 860, 80, 30, 560, GRAU, 0, 2); draw_rect(Rect2(0, KOPF - 2, 900, 2), LINIE)
		draw_rect(Rect2(0, KOPF, LEISTE, 1600 - KOPF - FUSS), WEISS); draw_rect(Rect2(LEISTE - 2, KOPF, 2, 1600 - KOPF - FUSS), LINIE)
		for i in nrub:
			var r := _wo(_f[i]); var an: bool = rub[i] == rubrik; if an: draw_rect(r, GRUND); draw_rect(Rect2(r.position, Vector2(8, r.size.y)), GELB)
			speise(int(_sachen(rub[i])[0].nr), r.position + Vector2(LEISTE * .5, 36), 66.0); text(rub[i], LEISTE * .5 + 3, r.position.y + (80 if breite(rub[i], 20, 700) < 186 else 64), 20, 700 if an else 560, TINTE, 190, 1, 2)
			if i == _i and _mit_tasten: draw_style_box(kasten(Color(1, 1, 1, 0), 10.0, 5.0, TINTE), r.grow(-5.0))
		draw_rect(Rect2(0, 1600 - FUSS, 900, FUSS + 40), WEISS); draw_rect(Rect2(0, 1600 - FUSS, 900, 2), LINIE); knopf(nrub, "Abbrechen", "leise", 30)
		if korb.is_empty():
			text("Dein Warenkorb ist leer.", 860, 1482, 30, 450, GRAU, 0, 2); _fokus(nrub + 1, 14.0)
		else: knopf(nrub + 1, "Warenkorb  %s" % Karte.euro(summe()), "gelb", 34); draw_circle(Vector2(470, 1450), 26, ROT, true, -1.0, true); text(str(anzahl()), 470, 1432, 30, 700, WEISS, 0, 1)
	func _posten(nrs: Array) -> String:          # "Big Mac Menü" oder nur der Name
		var a := int(nrs[0]); for s: Dictionary in Karte.daten().sachen: if s.has("teile") and nrs.size() == (s.teile as Array).size() and nrs.slice(0, -1).map(func(x: Variant) -> int: return int(x)) == (s.teile as Array).slice(0, -1): return s.name
		return Karte.name_(a) + (" Menü" if nrs.size() > 2 and Karte.sache(a).has("menue_ct") else "")
	## Eine Seite fuer alles: oben das Essen, wie es aufs Tablett kommt, darunter je Frage eine Zeile mit Pfeilen
	func _m_gericht() -> void:
		var s := Karte.sache(wahl.nr); var zz := umbruch(s.name, 780, 52, 740).size(); text(s.name, 450, 52 if zz > 1 else 76, 52, 740, TINTE, 780, 1, 2); var nur: bool = _zeilen().is_empty() and not s.has("menue_ct"); flaeche(Rect2(60, 188, 780, 1180.0 if nur else 424.0), WEISS, 20.0, 2.0, LINIE)
		var l := _fuer_mich(); var haupt: Array = l.filter(func(q: int) -> bool: return Karte.form(q) != "schale_dip" or l.size() == 1); var dip: Array = l.filter(func(q: int) -> bool: return Karte.form(q) == "schale_dip" and l.size() > 1)
		match haupt.size():
			1:
				speise(haupt[0], Vector2(450, 700 if nur else 400), 720.0 if nur else 400.0); if nur: text(str(s.get("satz", "")), 450, 1130, 34, 450, GRAU, 660, 1); text(Karte.euro(s.ct), 450, 1262, 46, 720, TINTE, 0, 1)
			2: speise(haupt[0], Vector2(300, 400), 330.0); speise(haupt[1], Vector2(600, 400), 300.0)
			_:
				var n_ := haupt.size() - 2; for i in range(n_ - 1, -1, -1): speise(haupt[i], Vector2(248 + i * 110, 430 - i * 60), 330.0 if n_ == 1 else 270.0)
				speise(haupt[-1], Vector2(696, 384), 250.0 if haupt[-1] < 100 else 280.0); speise(haupt[-2], Vector2(486, 424), 270.0 if not wahl.gross else 310.0)
		for q: int in dip: speise(q, Vector2(646, 536), 110.0)
		for i in _f.size():
			var f: Dictionary = _f[i]; var r := _wo(f); if _ist(i): r = r.grow(-4.0)
			match str(f.art):
				"menue", "einzeln":
					var an: bool = wahl.menue == (f.art == "menue"); flaeche(r, HELLGRUEN if an else WEISS, 14.0, 5.0 if an else 2.0, GRUEN if an else LINIE.darkened(.12)); text("Menü" if f.art == "menue" else "Einzeln", r.position.x + 28, r.position.y + 27, 34, 720); text(Karte.euro(int(s.menue_ct if f.art == "menue" else s.ct)), r.end.x - 28, r.position.y + 29, 32, 620, TINTE, 0, 2); _fokus(i, 14.0)
				"zeile":
					var w := _wert(f.z); flaeche(r, WEISS, 16.0, 2.0, LINIE); var m := Vector2(r.position.x + 78, r.get_center().y); if int(w[0]) > 0: speise(int(w[0]), m, 116.0)
					elif f.z == "groesse": male("tablett", m, 124.0 if wahl.gross else 96.0)
					else: draw_arc(m, 26.0, 0, TAU, 40, LINIE.darkened(.12), 5.0, true); draw_line(m - Vector2(18, -18), m + Vector2(18, -18), LINIE.darkened(.12), 5.0, true)
					text(w[1], r.position.x + 152, r.position.y + 24, 25, 520, GRAU); text(w[2], r.position.x + 152, r.position.y + 56, 34, 700, TINTE, 400, 0, 1); if w[3] > 0: text("+ " + Karte.euro(w[3]), 560, r.position.y + 24, 26, 620, TINTE, 0, 2)
					_fokus(i, 16.0)
				"pfeil":
					flaeche(r, LINIE if i == _i and zeigt else GRUND, 14.0); var c := r.get_center(); var d := float(f.d); draw_polyline(PackedVector2Array([c + Vector2(-8 * d, -17), c + Vector2(9 * d, 0), c + Vector2(-8 * d, 17)]), TINTE, 7.0, true)
				"zurueck": knopf(i, "Zurück", "leise", 32)
				"noch": knopf(i, "Noch etwas", "weiss", 34)
				"zahlen":
					flaeche(r, GELB.darkened(.05) if i == _i and zeigt and not _mit_tasten else GELB, 14.0); text("Bezahlen", r.get_center().x, r.position.y + 14, 38, 740, TINTE, 0, 1); text(Karte.euro(summe() + Karte.preis(l, wahl.menue and wahl.gross)), r.get_center().x, r.position.y + 62, 31, 600, TINTE, 0, 1); _fokus(i, 14.0)
	## Bild, Frage, Antwort, Aufpreis in Cent
	func _wert(z: String) -> Array:
		match z:
			"groesse": return [0, "Größe", "Groß" if wahl.gross else "Mittel", int(Karte.daten().menue.gross_aufpreis_ct) if wahl.gross else 0]
			"beilage": var nr := int(Karte.daten().menue.beilagen[wahl.beilage][1 if wahl.gross else 0]); return [nr, "Beilage", Karte.name_(nr).trim_suffix(" mittel").trim_suffix(" groß"), 0]
			"getraenk": return [wahl.trank, "Getränk", Karte.name_(wahl.trank).trim_suffix(" Classic").trim_suffix(" 0,5l").trim_suffix(" 0,4l"), 0]
		return [wahl.sosse, "Soße", "Ohne Soße" if wahl.sosse == 0 else Karte.name_(wahl.sosse).trim_suffix(" 20ml").trim_suffix(" 25ml"), 0 if wahl.sosse == 0 else int(Karte.sache(wahl.sosse).ct)]
	func _m_korb() -> void:
		var y := KOPF + 20.0 - _y
		for i in korb.size():
			var p: Dictionary = korb[i]; if y > KOPF - 190.0 and y < 1240.0:
				speise(int(p.nrs[0]), Vector2(134, y + 92), 156.0); var t := _posten(p.nrs); var y2 := text(t, 236, y + 26, 31, 680, TINTE, 342, 0, 2); var rest: Array = (p.nrs as Array).slice(1); if rest.size() > 0: text(", ".join(rest.map(func(q: Variant) -> String: return Karte.name_(int(q)) + (" groß" if int(q) > 100 else ""))), 236, y2 + 4, 24, 450, GRAU, 310, 0, 3 if y2 < y + 80.0 else 2)
				var a := 2 + i * 3; _rundknopf(a, "-"); text(str(p.n), 684, y + 98, 38, 680, TINTE, 0, 1); _rundknopf(a + 1, "+"); _rundknopf(a + 2, "x"); text(Karte.euro(int(p.ct) * int(p.n)), 770, y + 30, 30, 560, TINTE, 0, 2)
				draw_rect(Rect2(60, y + 188, 780, 2), LINIE)
			y += 196.0
		draw_rect(Rect2(0, -40, 900, KOPF + 40), GRUND); text("Dein Warenkorb", 60, 62, 54, 740); text("Hier essen" if hier else "Mitnehmen", 840, 80, 30, 560, GRAU, 0, 2); draw_rect(Rect2(0, KOPF - 2, 900, 2), LINIE)
		draw_rect(Rect2(0, 1270, 900, 370), WEISS); draw_rect(Rect2(0, 1270, 900, 2), LINIE); if meldung == "": text("Summe", 60, 1322, 44, 560); text(Karte.euro(summe()), 840, 1314, 58, 740, TINTE, 0, 2)
		knopf(0, "Weiter bestellen", "weiss"); knopf(1, "Bezahlen", "gelb", 38)
	func _rundknopf(i: int, z: String) -> void:
		if i >= _f.size(): return
		var r := _wo(_f[i]); var c := r.get_center(); var g := 30.0 if z != "x" else 24.0; var fa := TINTE if z != "x" else GRAU; if z != "x": draw_circle(c, g + (0.0 if not _ist(i) else -3.0), LINIE, true, -1.0, true)
		if z == "x": draw_line(c - Vector2(12, 12), c + Vector2(12, 12), fa, 4.0, true); draw_line(c + Vector2(-12, 12), c + Vector2(12, -12), fa, 4.0, true)
		else: draw_line(c - Vector2(13, 0), c + Vector2(13, 0), fa, 5.0); if z == "+": draw_line(c - Vector2(0, 13), c + Vector2(0, 13), fa, 5.0)
		if i == _i and _mit_tasten: draw_arc(c, g + 8.0, 0, TAU, 48, TINTE, 5.0, true)
	func _m_nummer() -> void:
		text("Nimm dir einen Aufsteller", 450, 150, 56, 740, TINTE, 760, 1); male("aufsteller", Vector2(450, 700), 760.0)
		if n > 0: var e := clampf(_t / .35, 0.0, 1.0); draw_set_transform(Vector2(450, 600), 0.0, Vector2.ONE * lerpf(.7, 1.0, 1.0 - pow(1.0 - e, 3.0))); text(str(n), 0, -92, 150, 740, Color(TINTE, e), 0, 1); draw_set_transform(Vector2.ZERO)
		text("Er steht neben dem Bildschirm. Stell ihn gut sichtbar auf deinen Tisch." if n == 0 else "Das ist deine Nummer. Stell sie auf deinen Tisch.", 450, 1190, 36, 450, GRAU, 660, 1)
	func _m_zahlen() -> void:
		text(Karte.euro(summe()), 450, 220, 120, 760, TINTE, 0, 1); text("Bitte Karte an das Gerät halten", 450, 400, 46, 600, TINTE, 700, 1); var c := Vector2(450, 840); var w := sin(_t * 3.2) * 14.0 if _t < .7 else 0.0
		flaeche(Rect2(c + Vector2(-150, -60), Vector2(300, 340)), TINTE, 26.0); flaeche(Rect2(c + Vector2(-122, -32), Vector2(244, 150)), Color("#3f79b5"), 10.0)
		for i in 3: draw_arc(c + Vector2(-34, 43), 24.0 + i * 18.0, -.7, .7, 24, Color(WEISS, 1.0 if _t > .7 and int(_t * 7.0) % 4 >= i else .45), 6.0, true)
		for q in 9: flaeche(Rect2(c + Vector2(-110 + q % 3 * 78, 146 + q / 3 * 38), Vector2(64, 26)), Color("#4a443c"), 6.0)
		var k := c + Vector2(20, -230 + w + smoothstep(.5, 1.1, _t) * 96.0); flaeche(Rect2(k - Vector2(126, 80), Vector2(252, 160)), Color("#27506b"), 16.0); flaeche(Rect2(k + Vector2(-96, -22), Vector2(44, 34)), Color("#d8bd6a"), 6.0); for q in 4: draw_rect(Rect2(k + Vector2(-96 + q * 50, 38), Vector2(38, 8)), Color("#9db6c4"))
		text("Einen Moment …" if _t > 1.9 else "Das Kartengerät ist unter dem Bildschirm.", 450, 1250, 34, 450, GRAU, 700, 1)
	func _m_fertig() -> void:
		draw_rect(Rect2(0, -40, 900, 800), GRUEN); text("Danke!", 450, 130, 84, 740, WEISS, 0, 1); text("Deine Nummer", 450, 280, 40, 500, Color(WEISS, .85), 0, 1); text(str(n), 450, 330, 260, 780, GELB, 0, 1)
		text("Setz dich, wir bringen es dir." if hier else "Hol dein Essen vorn an der Theke ab.", 450, 840, 48, 680, TINTE, 700, 1); _bon(Rect2(180, 960, 540, 0)); text("Vergiss deinen Bon nicht.", 450, 1510, 30, 450, GRAU, 0, 1)
	func _bon(r: Rect2) -> void:          # so hoch wie noetig, unten gezackt wie abgerissen
		var l := korb.slice(0, 4); var h := 236.0 + l.size() * 38.0 + (30.0 if korb.size() > 4 else 0.0); var x := r.position.x + 36.0; var e := r.end.x - 36.0; var y := r.position.y + 30.0; var p := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y)])
		for i in 28: p.append(Vector2(r.end.x - r.size.x * i / 27.0, r.position.y + h + (10.0 if i % 2 == 1 else 0.0)))
		draw_colored_polygon(p, WEISS); text("McDonald's Heimsheim", x, y, 28, 680); y += 40; var d := Time.get_datetime_dict_from_system(); var u := float(Game.state.get("hour", d.hour + d.minute / 60.0)); text("%02d.%02d.%d  %02d:%02d" % [d.day, d.month, d.year, int(u) % 24, int(u * 60.0) % 60], x, y, 22, 450, GRAU); text(("Tisch %d" if hier else "Abholung %d") % n, e, y, 22, 600, TINTE, 0, 2); y += 50
		for q: Dictionary in l: text("%d  %s" % [q.n, _posten(q.nrs).replace("McSmart Menü mit ", "McSmart ")], x, y, 24, 450, TINTE, 360, 0, 1); text(Karte.euro(int(q.ct) * int(q.n)), e, y, 24, 450, TINTE, 0, 2); y += 38
		if korb.size() > 4: text("und %d mehr" % (korb.size() - 4), x, y, 22, 450, GRAU); y += 30
		draw_rect(Rect2(x, y + 8, e - x, 2), LINIE); text("Bezahlt mit Karte", x, y + 26, 26, 620); text(Karte.euro(summe()), e, y + 26, 26, 620, TINTE, 0, 2)
	func _m_geld() -> void:
		text("Nicht genug Guthaben", 450, 520, 62, 740, TINTE, 780, 1); text("Dir fehlen %d €. Es wurde nichts abgebucht." % fehlt, 450, 690, 38, 450, GRAU, 640, 1); knopf(0, "Zum Warenkorb")
	func _m_offen() -> void:
		text("Du hast schon bestellt", 450, 520, 62, 740, TINTE, 780, 1); text("Dein Essen ist unterwegs. Setz dich mit deiner Nummer an einen Tisch.", 450, 690, 38, 450, GRAU, 640, 1); knopf(0, "In Ordnung")
