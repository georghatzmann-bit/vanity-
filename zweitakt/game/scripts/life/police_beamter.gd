extends "res://scripts/bike/rider.gd"
## Streifenbeamter (erfundene Figur). Nutzt Skelett, Arm-/Bein-Loeser und Gesicht der Figuren, hat aber eigene Haltungen und einen Gang.
##   baue(netz)                      Modell laden, Block, Stift und Kelle anstecken
##   gehe([Vector2...], blick)       zu Fuss den Punkten folgen; angekommen() -> bool
##   tu("stehen"|"schauen"|"schreiben"|"gruss"|"zeigen"|"abriss"|"kelle"|"lenken"|"beifahrer")
##   sitze(platz, rolle)             im Wagen sitzen ("lenken" oder "beifahrer"), Marker = Sitzmitte
const TEILE := "res://assets/models/polizei/"
const TEMPO := 1.75                      ## Gehtempo m/s (zuegig, niemand wartet gern)
const SCHRITT := 0.84                    ## Schrittlaenge m

var netz: RefCounted
var modus := "stehen"
var weg := PackedVector2Array()
var h2 := Vector2(0, -1)                 ## Blickrichtung am Boden
var v := 0.0
var ziel_blick: Node3D = null            ## dorthin schaut er
var schau_punkt := Vector3.INF
var kelle_raus := 0.0                    ## 0..1 Arm mit Kelle aus dem Fenster
var lenkung := 0.0                       ## Lenkrad (rad)
var _ph := 0.0; var _gang_k := 0.0; var _mt := 0.0; var _y := 0.0; var _hz := {}; var _neig := 0.0; var _nyaw := 0.0; var _bz := Vector2.ZERO; var _endblick := Vector2.ZERO
var _block: Node3D; var _stift: Node3D; var _kelle: Node3D; var _sitzt := false; var _sitz_y := 0.0; var _gewicht2 := 0.4; var _gt := 3.0
static var _mats := {}

func helm(_a: String) -> void: pass
func farbe(_c: Color) -> void: pass

func baue(n: RefCounted) -> void:
	netz = n; kind = "beamter"; _laden()
	if skel == null: return
	_stehend = true; _sitz = 0.0; helm_art = "muetze"
	if ResourceLoader.exists(TEILE + "teile.glb"):
		var sz: Node = (load(TEILE + "teile.glb") as PackedScene).instantiate()
		for t: String in ["block", "stift", "kelle"]:
			var m := sz.find_child(t, true, false) as MeshInstance3D
			if m == null: continue
			var k := MeshInstance3D.new(); k.mesh = m.mesh; k.name = t.capitalize(); k.visible = false; skel.add_child(k)
			for i in k.mesh.get_surface_count(): var o := k.mesh.surface_get_material(i); k.set_surface_override_material(i, _teil_mat(str(o.resource_name) if o else ""))
			set("_" + t, k)
		sz.free()
	for s: String in ["l", "r"]: _hz[s] = {z = Vector3.ZERO, v = Vector3.DOWN, q = Vector3.BACK, p = Vector3.BACK, neu = true}

static func _teil_mat(n: String) -> Material:
	if _mats.has(n): return _mats[n]
	var m := StandardMaterial3D.new(); m.roughness = 0.6
	match n:
		"kelle": m.albedo_texture = load(TEILE + "kelle.png"); m.roughness = 0.28; m.clearcoat_enabled = true; m.clearcoat_roughness = 0.12; m.emission_enabled = true; m.emission_texture = m.albedo_texture; m.emission = Color(1, 1, 1); m.emission_energy_multiplier = 0.22
		"karte": m.albedo_texture = load(TEILE + "karte.png"); m.roughness = 0.9
		"gummi": m.albedo_color = Color(.016, .016, .018); m.roughness = 0.7
		"brett": m.albedo_color = Color(.02, .035, .075); m.roughness = 0.5
		"metall": m.albedo_color = Color(.68, .69, .71); m.metallic = 1.0; m.roughness = 0.25
		"stift": m.albedo_color = Color(.02, .06, .20); m.roughness = 0.25
		"rot": m.albedo_color = Color(.7, .02, .02); m.roughness = 0.3
	_mats[n] = m; return m

func _mat(n: String) -> Material:
	var m := super(n)
	if m is ShaderMaterial and n == "hose": for k: Array in [["tex_f", load(ORT + "tex/detail_nylon.png")], ["kachel", Vector2(24, 24)], ["fein", .45], ["fein_farbe", .4], ["glanz", .2], ["flaum", .15]]: (m as ShaderMaterial).set_shader_parameter(k[0], k[1])
	if m is ShaderMaterial and n == "haar": (m as ShaderMaterial).set_shader_parameter("wurzel", Color(.10, .075, .055)); (m as ShaderMaterial).set_shader_parameter("spitze", Color(.20, .16, .125))
	return m

# ================================================================ Befehle
func tu(n: String) -> void:
	if n != modus: modus = n; _mt = 0.0
func gehe(p: PackedVector2Array, blick := Vector2.ZERO) -> void: weg = p; _endblick = blick; tu("stehen")
func angekommen() -> bool: return weg.is_empty() and v < 0.05
func stelle(q: Vector2, h: Vector2) -> void:
	_sitzt = false; _sitz = 0.0; h2 = h.normalized(); v = 0.0; weg = PackedVector2Array(); _y = netz._y(q.x, q.y) if netz else 0.0; top_level = true; global_transform = Transform3D(Basis(Vector3.UP, atan2(-h2.x, -h2.y)), Vector3(q.x, _y, q.y)); reset_physics_interpolation()
	for s: String in _hz: _hz[s].neu = true
func sitze(rolle: String) -> void: _sitzt = true; top_level = false; weg = PackedVector2Array(); v = 0.0; tu(rolle); for s: String in _hz: _hz[s].neu = true
func ort() -> Vector2: return Vector2(global_position.x, global_position.z)

# ================================================================ Je Bild
func _process(dt: float) -> void:
	if skel == null or gang != null or not is_visible_in_tree(): return          # gang: eine Szene fuehrt ihn mit den Aufnahmen (polizei_figur.gd)
	dt = clampf(dt, .0005, .05); _t += dt; _mt += dt
	if _emo_t > 0.0: _emo_t -= dt
	_emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 8.0)
	if _sitzt: _pose_sitz(dt)
	else: _sitz = 0.0; _laufen(dt); _pose(dt)        # Stehform: sonst behaelt die Kleidung die Sitzfalten
	if _ue_z > 0.0: _uebergang(dt)
	_fertig(dt); _dinge()

## Jetzige Haltung festhalten und in sek weich in die neue uebergehen (setzt sich in den Wagen). x = Lage, in der die jetzige Haltung gilt
var _ue_z := 0.0; var _ue_d := .5; var _ue_l: Array[Quaternion] = []; var _ue_w := Vector3.ZERO
func merke(x: Transform3D, sek: float) -> void:
	_ue_l = L.duplicate(); var d := global_transform.affine_inverse() * x; _ue_l[0] = d.basis.orthonormalized().get_rotation_quaternion() * (R[0] as Quaternion); _ue_w = d * (rh[0] + wurzel) - rh[0]; _ue_z = 1.0; _ue_d = maxf(sek, .05)
func _uebergang(dt: float) -> void:
	_ue_z = maxf(0.0, _ue_z - dt / _ue_d); var k := smoothstep(0.0, 1.0, 1.0 - _ue_z); for i in _ue_l.size(): L[i] = _ue_l[i].slerp(L[i], k)
	wurzel = _ue_w.lerp(wurzel, k); _fk()

func _laufen(dt: float) -> void:
	var q := ort(); var zt := 0.0
	if not weg.is_empty():
		var d := weg[0] - q; var rest := d.length(); for i in weg.size() - 1: rest += weg[i].distance_to(weg[i + 1])
		if d.length() < (0.35 if weg.size() > 1 else 0.06): weg.remove_at(0)
		zt = minf(TEMPO, 0.25 + rest * 1.6)
		if d.length() > 0.02: var w := h2.angle_to(d); h2 = h2.rotated(clampf(w, -3.4 * dt, 3.4 * dt)); zt *= clampf(1.25 - absf(w) * .9, .15, 1.0)
	elif _endblick != Vector2.ZERO: h2 = h2.rotated(clampf(h2.angle_to(_endblick), -2.6 * dt, 2.6 * dt))
	v = move_toward(v, zt, 3.2 * dt); q += h2 * v * dt if weg.is_empty() or weg[0].distance_to(q) > v * dt else Vector2.ZERO
	_y = lerpf(_y, netz._y(q.x, q.y) if netz else 0.0, 1.0 - exp(-dt * 12.0)); global_transform = Transform3D(Basis(Vector3.UP, atan2(-h2.x, -h2.y)), Vector3(q.x, _y, q.y)); _ph = fposmod(_ph + v * dt / (SCHRITT * 2.0), 1.0); _gang_k = _weich(_gang_k, clampf(v / .7, 0.0, 1.0), dt, 9.0)

func _hoehe(x: float, z: float) -> float:
	if netz == null: return 0.0
	var p := global_transform * Vector3(x, 0, z); return clampf(netz._y(p.x, p.z) - _y, -.18, .18)

func _pose(dt: float) -> void:
	var g := _gang_k; var a := TAU * _ph; var bl := Vector2.ZERO
	var zp := schau_punkt if schau_punkt != Vector3.INF else (ziel_blick.global_position + Vector3.UP * 1.25 if ziel_blick and is_instance_valid(ziel_blick) else Vector3.INF)
	if modus == "schreiben" or modus == "abriss" and _mt < .7: bl = Vector2(-.05 + .06 * sin(_t * .7), -.62)
	elif zp != Vector3.INF: var d := global_transform.affine_inverse() * zp - Vector3(0, 1.62, 0); bl = Vector2(atan2(d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	if g > .5: bl = Vector2(clampf(bl.x, -.7, .7), clampf(bl.y, -.25, .1))
	_bz = _bz.lerp(Vector2(clampf(bl.x, -1.25, 1.25), clampf(bl.y, -.8, .5)), 1.0 - exp(-dt * 4.5)); _gt -= dt
	if _gt < 0.0: _gt = randf_range(3.0, 7.0); _gewicht2 = randf_range(-.9, .9)
	_gewicht = _weich(_gewicht, _gewicht2 * (1.0 - g), dt, 1.5); var at := sin(_t * 1.35)
	var nei := {schauen = .30, schreiben = .06}.get(modus, .0) as float; _neig = _weich(_neig, lerpf(nei, .055, g), dt, 4.0); _nyaw = _weich(_nyaw, clampf(_bz.x, -.6, .6) * .35, dt, 3.0)
	# Becken: hebt sich ueber dem Standbein, kippt und dreht mit dem Schritt
	var hub := -.022 - .014 * g + .016 * g * cos(2.0 * a); var h := _hip0 + Vector3(_gewicht * .034 + .018 * g * sin(a), hub + float(masse.get("sohle", .027)) - absf(_gewicht) * .006, .010 + .02 * _neig)
	_oberkoerper(h, _neig + at * .005, -_gewicht * .05 + .02 * g * sin(a), _nyaw - .11 * g * cos(a), -.03 + .05 * _neig)
	L[bi.pelvis] = Quaternion(Vector3.UP, .13 * g * cos(a)) * Quaternion(Vector3.BACK, _gewicht * .055 - .035 * g * sin(a)) * L[bi.pelvis]; _fk(); _kopf(_bz.x, _bz.y * .85 + at * .005 + .02, _gewicht * .04)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ph := fposmod(_ph + (0.0 if s == "l" else 0.5), 1.0); _arm(s, sg, g, a, dt)
		# Fuss: 60 % Stand (laeuft unter dem Koerper nach hinten), 40 % Schwung mit Abrollen
		var fx := rh[bi["ball_" + s]]; var st := SCHRITT * 2.0 * .60; var z := 0.0; var y := 0.0; var ki := 0.0
		if ph < .60: var u := ph / .60; z = lerpf(-st * .5, st * .5, u); ki = .30 * (1.0 - smoothstep(0.0, .16, u)) - .55 * smoothstep(.70, 1.0, u); y = .055 * smoothstep(.72, 1.0, u)
		else: var u := (ph - .60) / .40; z = lerpf(st * .5, -st * .5, u * u * (3.0 - 2.0 * u)); y = .055 * (1.0 - u) + .085 * sin(PI * minf(u * 1.12, 1.0)); ki = lerpf(-.75, .32, smoothstep(.05, .85, u))
		var frei := maxf(0.0, _gewicht * -sg); var px := lerpf(sg * (.105 + .035 * frei), sg * .075, g); var pz := lerpf(fx.z - .035 * frei, fx.z * .5 + z, g); _bein_ik(s, Vector3(px, y * g + _hoehe(px, pz), pz), ki * g, lerpf(.16 + .14 * frei, .07, g), Vector3(sg * (.16 + .12 * frei) * (1.0 - g * .6), .05, -1.0))

## Arme: Ziele je Haltung, weich ueberblendet
func _arm(s: String, sg: float, g: float, a: float, dt: float) -> void:
	_schulter(s, .012 + .01 * sin(_t * 1.35), 0.0); var sch: Vector3 = P[bi["upperarm_" + s]]; var sw := cos(a) * (-1.0 if s == "l" else 1.0)
	# Grundhaltung: haengend, im Gehen gegenlaeufig zum Bein
	var z := Vector3(sg * lerpf(.11, .085, g), -.555 + .02 * g + .03 * g * absf(sw), -.04 - .26 * g * sw - .03 * g); var vo := Vector3(-sg * .05, -1.0, -.14 - .45 * g * sw); var q := Vector3(sg * .25, -.1, 1.0); var po := Vector3(sg * .55, 0, 1.0); var gr := "locker"; var brust := P[bi.spine_03] - sch
	match modus:
		"stehen", "schauen":
			if s == "l" and g < .5: z = brust + Vector3(-.135, -.345, -.175); vo = Vector3(.72, -.42, -.42); q = Vector3(.1, -.75, .55); po = Vector3(-1.0, -.1, .55); gr = "umarmung"        # Hand am Koppel
			if modus == "schauen" and s == "r": z = brust + Vector3(.16, -.30, -.16); vo = Vector3(-.66, -.45, -.5); q = Vector3(-.1, -.75, .55); po = Vector3(1.0, -.1, .55); gr = "umarmung"
		"schreiben", "abriss":
			var ab := smoothstep(.35, .8, _mt) if modus == "abriss" else 0.0
			if s == "l": z = brust + Vector3(-.045, -.215, -.345); vo = Vector3(.62, .16, -.75); q = Vector3(.55, -.45, .42); po = Vector3(-.75, -1.0, .15); gr = "handy"
			else: z = brust + Vector3(.055 + .012 * sin(_t * 9.0) + .02 * sin(_t * 1.6), -.140 + .004 * sin(_t * 17.0), -.375 + .008 * sin(_t * 11.0)); vo = Vector3(-.62, -.42, -.55); q = Vector3(.35, -.75, .4); po = Vector3(1.0, -.75, .1); gr = "handy"
			if s == "r" and ab > 0.0: z = z.lerp(Vector3(.05, -.16, -.52), ab); vo = vo.slerp(Vector3(-.1, .05, -1.0).normalized(), ab); q = q.lerp(Vector3(.2, -1.0, .0), ab)
		"gruss": if s == "r": var k := smoothstep(0.0, .3, _mt) * (1.0 - smoothstep(1.25, 1.7, _mt)); var ko := P[bi.head] - sch; z = z.lerp(ko + Vector3(.115, .135, -.115), k) + Vector3(.16, 0, -.10) * sin(PI * k); vo = vo.slerp(Vector3(-.78, .50, -.12).normalized(), k); q = q.lerp(Vector3(.45, -.35, .75), k); po = po.lerp(Vector3(1.0, -.1, .1), k); gr = "offen" if k > .2 else gr
		"zeigen":
			if s == "r":
				var k := smoothstep(0.0, .45, _mt); var d := (global_transform.affine_inverse() * schau_punkt - sch).normalized() if schau_punkt != Vector3.INF else Vector3(.1, -.25, -1).normalized(); z = z.lerp(d * .52 + Vector3(.02, .02 + .015 * sin(_t * 5.0), 0), k); vo = vo.slerp(d, k); q = q.lerp(Vector3(.2, -1, .1), k); po = po.lerp(Vector3(.8, -1.0, .2), k); gr = "zeig" if k > .3 else gr
			else: z = brust + Vector3(-.135, -.345, -.175); vo = Vector3(.72, -.42, -.42); q = Vector3(.1, -.75, .55); po = Vector3(-1.0, -.1, .55); gr = "umarmung"
		"kelle": if s == "r": z = Vector3(.16, .16, -.26); vo = Vector3(-.30, .25, -.9); q = Vector3(.15, -1.0, -.2); po = Vector3(.9, -.8, .3); gr = "faust"
	_setze_arm(s, sch, z, vo, q, po, gr, dt, 24.0 if g > .5 and modus == "stehen" else 7.5)

func _setze_arm(s: String, sch: Vector3, z: Vector3, vo: Vector3, q: Vector3, po: Vector3, gr: String, dt: float, tempo: float) -> void:
	var o: Dictionary = _hz[s]; var k := 1.0 if o.neu else 1.0 - exp(-dt * tempo); o.neu = false; o.z = (o.z as Vector3).lerp(z, k); o.v = (o.v as Vector3).slerp(vo.normalized(), k).normalized() if (o.v as Vector3).angle_to(vo) < 3.0 else vo.normalized(); o.q = (o.q as Vector3).lerp(q, k); o.p = (o.p as Vector3).lerp(po, k)
	if gr == "zeig" and not GRIFF.has("zeig"): gr = "faust"; _fing_ist[s]["zeig"] = true
	else: _fing_ist[s]["zeig"] = gr == "zeig"
	_fing_ist[s].ziel = gr; _hand(s, sch + o.z, o.v, o.q, o.p)

func _finger(s: String, dt: float) -> void:
	super(s, dt)
	if _fing_ist[s].get("zeig", false): var ax: Basis = _handachse[s]; for j in 3: L[bi["index_0%d_%s" % [j + 1, s]]] = Quaternion(ax.y * (1.0 if s == "l" else -1.0), .04)

# ================================================================ Im Wagen
## Ursprung der Figur = Sitzflaeche (Hueftpunkt), Blick -Z
func _pose_sitz(dt: float) -> void:
	var ra := modus == "beifahrer"; var k := kelle_raus if ra else 0.0; var bl := Vector2(sin(_t * .37) * .35, -.05)
	if ziel_blick and is_instance_valid(ziel_blick): var d := global_transform.affine_inverse() * (ziel_blick.global_position + Vector3.UP) - Vector3(0, .62, 0); bl = Vector2(atan2(d.x, -d.z), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -.4, .3))
	_bz = _bz.lerp(Vector2(clampf(bl.x, -1.2, 1.2), bl.y), 1.0 - exp(-dt * 4.0)); _sitz = 1.0; var at := sin(_t * 1.35)
	_oberkoerper(Vector3(0, .09, 0), -.24 + .10 * k + at * .004, .14 * k, .10 * _bz.x + .35 * k, .38); _fk(); _kopf(_bz.x, _bz.y, 0.0)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; _schulter(s, .01 + (.10 * k if s == "r" else 0.0), -.10); var sch: Vector3 = P[bi["upperarm_" + s]]; var z := Vector3(sg * .10, .20, -.24) - sch; var vo := Vector3(-sg * .35, -.25, -1.0); var q := Vector3(sg * .6, -.6, .2); var po := Vector3(sg * .9, -.7, .5); var gr := "locker"
		if not ra: var w := lenkung * 1.0 + (PI if s == "l" else 0.0) + sg * .25; z = Vector3(.185 * cos(w), .40 + .165 * sin(w), -.44 + .05 * sin(w)) - sch; vo = Vector3(-sg * .3, .45, -.85); q = Vector3(sg * .5, -.75, -.1); gr = "lenker"
		elif s == "r": z = z.lerp(Vector3(.70, .60, -.30) - sch, k); vo = vo.normalized().slerp(Vector3(.55, .25, -.80).normalized(), k); q = q.lerp(Vector3(.25, -1.0, .05), k); po = po.lerp(Vector3(.5, -1.0, .3), k); gr = "faust" if k > .15 else gr
		_setze_arm(s, sch, z, vo, q, po, gr, dt, 9.0); _bein_ik(s, Vector3(sg * .12, -.20, -.72), .25, .08, Vector3(sg * .35, 1.0, -.55))

## Block, Stift und Kelle in die Haende legen
func _dinge() -> void:
	var sb := modus in ["schreiben", "abriss"] and not _sitzt
	if _block: _block.visible = sb; if sb: var f := _griff("l"); var hoch := (Vector3(0, .55, -.75)); var no := Vector3(0, .80, .55).normalized(); hoch = (hoch - no * hoch.dot(no)).normalized(); _block.transform = Transform3D(Basis(hoch.cross(no).normalized() , no, -hoch), f.origin + f.basis.z * .012 - hoch * .07 + Vector3(.02, .02, 0)) if false else _block_lage(f)
	if _stift: _stift.visible = modus == "schreiben" and not _sitzt; if _stift.visible: var f := _griff("r"); var ri := (Vector3(.25, .85, .35)).normalized(); var x := ri.cross(Vector3.FORWARD).normalized(); _stift.transform = Transform3D(Basis(x, ri, x.cross(ri)), f.origin + f.basis.x * .055 - ri * .035)
	if _kelle:
		_kelle.visible = modus == "kelle" or _sitzt and kelle_raus > .12
		if _kelle.visible: var f := _griff("r"); var y := -f.basis.y; var n := f.basis.z if not _sitzt else -f.basis.x; n = (n - y * n.dot(y)).normalized(); _kelle.transform = Transform3D(Basis(y.cross(n), y, n), f.origin)

## Rahmen der Hand: x = zu den Fingern, y = Zeigefinger -> kleiner Finger, z = Handflaeche; Ursprung in der Faust
func _griff(s: String) -> Transform3D:
	var i: int = bi["hand_" + s]; var ax: Basis = _handachse[s]; var r := R[i]; var la := r * ax.x; var qu := r * ax.y; var fl := r * ax.z; return Transform3D(Basis(la, qu, fl), P[i] + la * .082 + fl * .030)

func _block_lage(f: Transform3D) -> Transform3D:
	# Blattseite zum Gesicht, Unterkante auf dem Unterarm
	var n := (P[bi.head] + Vector3(0, .08, -.05) - f.origin).normalized(); var hoch := Vector3(-.12, .30, -.95); hoch = (hoch - n * hoch.dot(n)).normalized(); return Transform3D(Basis(hoch.cross(n), n, -hoch) * Basis(), f.origin - hoch * .065 + n * .012 + Vector3(.035, 0, 0))
