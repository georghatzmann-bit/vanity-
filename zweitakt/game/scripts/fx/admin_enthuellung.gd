extends Node3D
## LIVE-EVENT: die Doppel-Enthuellung (Admin-Befehl "enthuellung", fx/admin_show.gd ruft). Alle sehen dasselbe zur selben Zeit.
##   los(d, sek) · halt() bricht ab · weg() sofort · wert "alle" = beide stehen danach in der Garage, "zeigen" = danach beim Haendler
## ABLAUF: 0 Ansage, Uhr laeuft, der Himmel wird Nacht, ueber dem Ort reisst er auf · 5 Kamera: der Riss, die Lichtsaeule, die Druckwelle · 9,7 Flug hinein · 12 Lichttunnel, dahinter die Buehne schwebt ueber dem Ort, zwei Tuecher · 20 Fantic · 34 alles dunkel, Herzschlag · 40 die Rieju kommt aus dem Rauch · 46 Tuch weg, Feuer, Raketen · 52 Wheelie · 62 beide · 76 vorbei
## EROEFFNUNG: Bei t = 17 steht diese Uhr 22 Sekunden still, solange laeuft u: 0 der Rocks faellt aus dem Riss, 11 die Yamaha springt aus dem Riss auf die Buehne. Die wirkliche Zeit ist zeit
## Alles haengt nur an der Zeit zeit: Wer spaeter dazukommt, steigt an derselben Stelle ein. Wer gerade nicht kann (Werkstatt, Kontrolle, Rennen, drinnen), sieht nur die Schrift und bekommt trotzdem alles.
## Kein Stroboskop: Helle Augenblicke gehen ueber show.hell_frei(), das Licht wechselt weich.
const Disco := preload("res://scripts/fx/admin_disco.gd"); const Stil := preload("res://scripts/ui/stil.gd"); const Sfx := preload("res://scripts/audio/sfx.gd"); const Fz := preload("res://scripts/bike/fahrzeug.gd"); const Regie := preload("res://scripts/szene/regie.gd"); const Zustand := preload("res://scripts/bike/bike_state.gd")
const DAUER := 98.0; const F := "fantic"; const R := "rieju"; const HOCH := 170.0; const T_BUEHNE := 12.0; const T_F := 20.0; const T_DUNKEL := 34.0; const T_LIFT := 40.0; const T_R := 46.0; const T_BEIDE := 62.0; const T_ENDE := 74.6; const HINTEN := .70
## Gas: [an, aus]. Beim Zumachen knallt es
const GAS := {"rocks": [[4.2, 6.6], [8.0, 9.2]], "r125": [[11.2, 12.5], [13.4, 13.8], [14.4, 16.6], [17.6, 18.0], [18.6, 20.6], [71.0, 71.5], [73.8, 76.0]], F: [[22.4, 22.8], [23.1, 23.5], [24.6, 26.6], [30.2, 30.6], [31.0, 32.6], [65.4, 65.9], [68.2, 70.6]], R: [[42.2, 42.5], [43.4, 43.7], [47.6, 48.0], [48.4, 48.8], [50.2, 51.2], [51.9, 55.6], [57.6, 58.0], [58.6, 59.0], [59.6, 61.2], [66.4, 66.9], [68.6, 71.0]]}
## Kamera: [ab, von, nach, auf, mm, sek] (Buehne = Ursprung, x rechts, z zum Zuschauer)
const BLICK := [[12.0, Vector3(20, 8.5, 25), Vector3(7, 3.4, 13), Vector3(0, 1.2, 0), 26.0, 5.0], [17.0, Vector3(-3.6, .7, 4.4), Vector3(-2.2, 1.1, 4.0), Vector3(0, .75, 0), 34.0, 3.0], [20.0, Vector3(-1.2, .8, 5.2), Vector3(.8, 1.1, 4.5), Vector3(0, .72, 0), 34.0, 3.4],
	[23.4, Vector3(2.7, .45, 1.9), Vector3(1.5, .62, 2.1), Vector3(.5, .62, 0), 40.0, 3.4], [26.8, Vector3(-1.7, .35, 1.9), Vector3(-.7, .55, 1.8), Vector3(-.15, .50, 0), 42.0, 3.2], [30.0, Vector3(4.0, 2.6, 4.6), Vector3(-2.6, 1.0, 4.6), Vector3(0, .7, 0), 34.0, 4.0],
	[34.0, Vector3(0, 1.0, 8.5), Vector3(0, 1.1, 6.2), Vector3(0, .8, 0), 36.0, 6.0], [40.0, Vector3(-2.4, .35, 5.4), Vector3(-1.0, .65, 4.4), Vector3(0, .75, 0), 32.0, 6.0], [46.0, Vector3(-3.4, .55, 3.8), Vector3(2.6, .85, 4.2), Vector3(0, .46, 0), 32.0, 5.6],
	[51.6, Vector3(.5, .65, 5.3), Vector3(-.4, 1.1, 4.6), Vector3(-.15, .95, 0), 33.0, 5.6], [57.2, Vector3(1.9, .7, 1.7), Vector3(1.45, .95, 1.5), Vector3(.55, .70, 0), 48.0, 2.2], [59.4, Vector3(-2.3, 1.05, 1.35), Vector3(-1.75, .95, 1.6), Vector3(-.45, .72, 0), 46.0, 2.6],
	[62.0, Vector3(4.6, 1.0, 7.4), Vector3(-3.6, 1.5, 7.2), Vector3(0, .85, 0), 30.0, 7.0], [69.0, Vector3(0, 1.0, 6.4), Vector3(0, 5.0, 17.0), Vector3(0, 1.4, 0), 28.0, 6.0]]
const K := "rocks"; const Y := "r125"; const NEU := 22.0
const AKT := [[0.0, Vector3(-5.2, .5, 6.2), Vector3(-4.5, .6, 5.5), Vector3(0, 2.3, 0), 22.0, 2.6], [2.6, Vector3(3.8, 1.0, 5.0), Vector3(-2.8, 1.4, 5.2), Vector3(0, .75, 0), 30.0, 4.0], [6.6, Vector3(-2.8, .6, 3.1), Vector3(-1.6, .9, 3.0), Vector3(0, .75, 0), 32.0, 4.4],
	[11.0, Vector3(1.6, .45, 6.8), Vector3(1.1, .5, 6.0), Vector3(0, 1.7, -1), 23.0, 2.4], [13.4, Vector3(-3.3, .7, 4.0), Vector3(2.3, .9, 4.2), Vector3(0, .62, 0), 31.0, 3.8], [17.2, Vector3(2.0, .6, 2.1), Vector3(1.2, .75, 2.3), Vector3(.15, .62, 0), 36.0, 4.8]]
var zeit := 0.0; var show: Node; var t := -1.0; var _d := {}; var _dabei := false; var _gab := false; var _neu := []; var _blick := -1; var _mal := {}
var _buehne: Node3D; var _rad := {}; var _tuch := {}; var _ton := {}; var _licht: Array[SpotLight3D] = []; var _kegel: Array[MeshInstance3D] = []; var _km: Array[ShaderMaterial] = []; var _stab: ShaderMaterial; var _ring: StandardMaterial3D; var _feuer: OmniLight3D; var _fz := 0.0
var _cl: CanvasLayer; var _bild: Bild; var _mu: AudioStreamPlayer; var _mz := 0.0; var _him := [false, false]; var _halt := false; var _s := 0.0
var _himmel3: Node3D; var _riss: ShaderMaterial; var _saeule: MeshInstance3D; var _tunnel: MeshInstance3D; var _hinten: ShaderMaterial; var _glut: OmniLight3D; var _wellen: Array = []; var _blitze: Array = []; var _bz := 0.0; const RISS := 300.0
func _ready() -> void: physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; set_process(false); process_priority = 60
func los(d: Dictionary, sek: float) -> void:
	weg(); _d = d; zeit = clampf(DAUER - sek, 0.0, DAUER) if d.get("nach", false) else 0.0; t = _uhr(); _gab = false; _dabei = false; _neu = []; _blick = -1; _mal = {}; _halt = false; set_process(true)
	for b: String in [F, R, K, Y]: ResourceLoader.load_threaded_request(Fz.datei(b))
	if _cl == null: _cl = CanvasLayer.new(); _cl.layer = 57; add_child(_cl); _bild = Bild.new(); _bild.e = self; _cl.add_child(_bild)
	_cl.visible = true; _bild.beide = str(d.get("wert", "alle")) == "alle"
	if show._himmel == null: show._himmel = show._kind(show.Himmel)
	_him = [not show._laeuft.has("zeit"), not show._laeuft.has("wetter")]
	if _him[0]: show._himmel.zeit(22.6)
	if _him[1]: show._himmel.wetter("klar")
func halt() -> void:
	if t < 0.0: return
	if t >= T_R: _gib()
	weg()
func weg() -> void:
	if t < 0.0 and _buehne == null and _himmel3 == null: return
	t = -1.0; set_process(false); _loslassen()
	if _cl: _cl.visible = false
	if _mu: _mu.stop()
	if is_instance_valid(_buehne): _buehne.queue_free()
	if is_instance_valid(_himmel3): _himmel3.queue_free()
	if is_instance_valid(_tunnel): _tunnel.queue_free()
	_himmel3 = null; _wellen.clear(); _blitze.clear(); _tunnel = null; _hinten = null
	_buehne = null; _rad = {}; _tuch = {}; _ton = {}; _licht.clear(); _kegel.clear(); _km.clear()
	if is_instance_valid(show._himmel):
		if _him[0] and not show._laeuft.has("zeit"): show._himmel.zeit_zurueck()
		if _him[1] and not show._laeuft.has("wetter"): show._himmel.wetter_zurueck()
	_him = [false, false]
func _loslassen() -> void:
	if _dabei: _dabei = false; Regie.hole().kamera_aus(self, 0.0)
	if _halt: _halt = false; var sp: Variant = _spieler_knoten(); if sp: sp.aus("halt", 0)
func _spieler_knoten() -> Variant: var a: Variant = show.admin; var k: Variant = a.knoten.get("spieler") if is_instance_valid(a) and a.get("knoten") is Dictionary else null; return k if is_instance_valid(k) else null
func _gib() -> void:
	if _gab: return
	_gab = true; var alle := str(_d.get("wert", "alle")) == "alle"; _neu = Game.enthuelle([K, Y, F, R] if alle else [F, R], alle); Events.money_changed.emit(int(Game.state.get("money", 0)), 0)
func _uhr() -> float: return zeit if zeit < 17.0 else (17.0 if zeit < 17.0 + NEU else zeit - NEU)
func _akt() -> bool: return zeit >= 17.0 and zeit < 17.0 + NEU
func _u_einmal(nr: String, ab: float) -> bool:
	var u := zeit - 17.0; if _mal.has(nr) or u < ab: return false
	_mal[nr] = true; return u < ab + .6
func _einmal(nr: String, ab: float) -> bool:                # genau einmal, sobald t dort ankommt. Wer spaeter einsteigt, holt nichts nach
	if _mal.has(nr) or t < ab: return false
	_mal[nr] = true; return t < ab + .6
# ---------------------------------------------------------------- Der Riss im Himmel
func _stoff(n: String) -> ShaderMaterial: var m := ShaderMaterial.new(); m.shader = load("res://shaders/admin_%s.gdshader" % n); return m
func _frei(m: Mesh, ma: Material, an: Node3D) -> MeshInstance3D: var i := MeshInstance3D.new(); i.mesh = m; i.material_override = ma; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; an.add_child(i); return i
static func _rohr(r: float, h: float) -> CylinderMesh: var c := _zyl(r, r, h, 64); c.cap_top = false; c.cap_bottom = false; return c
func _reiss() -> void:
	_himmel3 = Node3D.new(); add_child(_himmel3); _himmel3.global_position = show._mitte(_d.ort if _d.get("ort") is Vector3 else Vector3.INF)
	var pl := PlaneMesh.new(); pl.size = Vector2(900, 900); _riss = _stoff("riss"); _riss.set_shader_parameter("auf", 0.0); _frei(pl, _riss, _himmel3).position.y = RISS
	_saeule = _frei(_rohr(1.0, 1.0), _stoff("saeule"), _himmel3); _saeule.visible = false; _glut = OmniLight3D.new(); _glut.omni_range = 700.0; _glut.omni_attenuation = .6; _glut.light_energy = 0.0; _glut.light_specular = .3; _himmel3.add_child(_glut); _glut.position.y = RISS - 60.0
func _welle(ort: Vector3, weit: float, sek: float, f: Color, hoch: float) -> void:
	var m := _stoff("saeule"); m.set_shader_parameter("welle", 1.0); m.set_shader_parameter("a", f); var w := _frei(_rohr(1.0, 1.0), m, _himmel3); w.global_position = ort + Vector3.UP * hoch * .5; w.scale = Vector3(1, hoch, 1); _wellen.append([w, m, 0.0, weit, sek])
## Ein Blitz aus dem Riss: gezackt, leuchtet auf und verglimmt. Hoechstens einer je Sekunde
func _blitz(nr: int) -> void:
	var z := RandomNumberGenerator.new(); z.seed = nr * 77 + int(_d.get("same", 0)); var w := z.randf() * TAU; var o := Vector3(cos(w) * 90.0, RISS - 4.0, sin(w) * 90.0); var ziel := Vector3(cos(w) * z.randf_range(130, 240), z.randf_range(20, 70), sin(w) * z.randf_range(130, 240)); var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pu: Array[Vector3] = []; for i in 15: var k := i / 14.0; pu.append(o.lerp(ziel, k) + Vector3(z.randfn(0, 1), z.randfn(0, .4), z.randfn(0, 1)) * 9.0 * sin(k * PI))
	for i in 14:
		var d1 := 1.5 * (1.0 - i / 15.0); for x: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(.7, 0, .7)]: for p: Vector3 in [pu[i] - x * d1, pu[i] + x * d1, pu[i + 1] + x * d1 * .9, pu[i] - x * d1, pu[i + 1] + x * d1 * .9, pu[i + 1] - x * d1 * .9]: st.add_vertex(p)
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; m.disable_fog = true
	_blitze.append([_frei(st.commit(), m, _himmel3), m, 1.0]); _bz = 1.0; show.schall("boeller_dick", _himmel3.global_position + ziel, 2.0, 90.0, .1, .42)
func _farben() -> Array:
	if _akt(): return [Color(.05, .85, .62), Color(1.0, .72, .10)] if zeit < 28.0 else [Color(.10, .36, 1.0), Color(.10, .85, 1.0)]
	return [Color(1.0, .60, .14), Color(.16, .40, 1.0)] if t >= T_BEIDE else ([Color(1.0, .10, .12), Color(.14, .36, 1.0)] if t < T_DUNKEL + 1.0 else [Color(1.0, .56, .10), Color(1.0, .14, .05)])
func _himmel_lauf(dt: float) -> void:
	if _himmel3 == null: _reiss()
	var f := _farben(); var auf := (.12 * smoothstep(.8, 2.2, t) + .88 * smoothstep(3.6, 8.5, t)) * (1.0 - smoothstep(T_ENDE + .1, T_ENDE + 1.2, t)); _riss.set_shader_parameter("auf", auf); _riss.set_shader_parameter("jetzt", t); _riss.set_shader_parameter("a", f[0]); _riss.set_shader_parameter("b", f[1]); _riss.set_shader_parameter("hell", 1.0 + .8 * _bz)
	_bz = maxf(_bz - dt * 2.2, 0.0); _glut.light_color = (f[0] as Color).lerp(f[1], .5 + .5 * sin(t * .6)).lerp(Color.WHITE, .25 + .4 * _bz); _glut.light_energy = 2.2 * auf + 5.0 * _bz * auf
	# Die Saeule: erst vom Riss auf den Boden, spaeter von oben auf die Rieju
	var unten := smoothstep(7.2, 7.6, t) * (1.0 - smoothstep(11.6, 12.0, t)); var bei_r := smoothstep(T_LIFT + 1.5, T_R - .4, t) * (1.0 - smoothstep(T_R + .1, T_R + 1.3, t)); var m: ShaderMaterial = _saeule.material_override; _saeule.visible = unten + bei_r > .001; m.set_shader_parameter("jetzt", t)
	if unten > 0.0: var ra := 9.0 + 1.2 * sin(t * 7.0); _saeule.position = Vector3(0, RISS * .5, 0); _saeule.scale = Vector3(ra, RISS, ra); m.set_shader_parameter("a", (f[1] as Color).lerp(Color.WHITE, .3)); m.set_shader_parameter("stark", 1.6 * unten)
	elif _akt() and zeit < 19.4: var ra := 2.2; _saeule.visible = true; _saeule.position = Vector3(0, HOCH + 21.0, 0); _saeule.scale = Vector3(ra, 42.0, ra); m.set_shader_parameter("a", f[0]); m.set_shader_parameter("stark", .8 * smoothstep(17.0, 17.5, zeit) * (1.0 - smoothstep(18.8, 19.4, zeit)))
	elif bei_r > 0.0: var ra := 1.5 + 1.3 * smoothstep(T_R - .1, T_R + .8, t); _saeule.position = Vector3(0, HOCH + 21.0, 0); _saeule.scale = Vector3(ra, 42.0, ra); m.set_shader_parameter("a", f[0]); m.set_shader_parameter("stark", .75 * bei_r)
	for w: Array in _wellen.duplicate():
		w[2] += dt / float(w[4]); var k: float = w[2]; var g := maxf(float(w[3]) * (1.0 - pow(1.0 - minf(k, 1.0), 2.4)), .1); var n: MeshInstance3D = w[0]; n.scale = Vector3(g, n.scale.y, g); (w[1] as ShaderMaterial).set_shader_parameter("stark", 2.2 * pow(maxf(1.0 - k, 0.0), 1.4)); (w[1] as ShaderMaterial).set_shader_parameter("jetzt", t)
		if k >= 1.0: n.queue_free(); _wellen.erase(w)
	for q: Array in _blitze.duplicate():
		q[2] -= dt * 2.4; (q[1] as StandardMaterial3D).albedo_color = Color(.80, .88, 1.0) * 3.0 * Color(1, 1, 1, 1.0) if float(q[2]) > .7 else Color(.55, .70, 1.0, maxf(float(q[2]), 0.0) / .7)
		if float(q[2]) <= 0.0: (q[0] as Node).queue_free(); _blitze.erase(q)
	var o := _himmel3.global_position
	for i in 6: if _einmal("bl%d" % i, [1.6, 3.4, 4.9, 6.2, 8.3, 9.5][i]): _blitz(i); show.ruck(.16 + .05 * i)
	if _einmal("riss", .9): show.schall("rakete_start", o + Vector3.UP * 200.0, 4.0, 200.0, 0.0, .34)
	if _einmal("schlag", 7.5): Sfx.go("aufprall_schwer", null, 0.0, .34); Sfx.go("boeller_dick", null, -2.0, .5); show.ruck(.8); _welle(o, 420.0, 2.6, (f[1] as Color).lerp(Color.WHITE, .2), 26.0); _welle(o, 200.0, 1.8, f[0], 12.0)
	if t >= T_ENDE and _einmal("zu", T_ENDE + 1.0): show.schall("boeller_dick", o + Vector3.UP * 200.0, 6.0, 200.0, 0.0, .4); show.salut(o + Vector3.UP * 60.0)
## Kamera vor der Buehne: von unten in den Riss, die Stadt von oben, dann hinauf
func _vorspiel(dt: float) -> void:
	if t > 2.4 and _buehne == null and ([F, R, K, Y].all(func(b: String) -> bool: return ResourceLoader.load_threaded_get_status(Fz.datei(b)) != ResourceLoader.THREAD_LOAD_IN_PROGRESS) or t > 11.0): _baue(); _buehne.visible = false
	if t >= 5.0: _kamera_nehmen()
	if not _dabei: return
	var n := 2 if t >= 9.7 else (1 if t >= 7.1 else 0)
	if n != _blick:
		_blick = n; var o := _himmel3.global_position; var p := o; var ich: Variant = Game.ich() if Game.has_method("ich") and is_instance_valid(Game.player) else null; if ich is Node3D: p = (ich as Node3D).global_position
		var weg_ := Vector3(p.x - o.x, 0, p.z - o.z); weg_ = weg_.normalized() if weg_.length() > 1.0 else Vector3(0, 0, 1); var quer := weg_.cross(Vector3.UP)
		if n == 0: Regie.hole().einstellung({von = p + weg_ * 6.5 + Vector3.UP * 1.3 + quer * .8, nach = p + weg_ * 5.2 + Vector3.UP * 1.0, auf = p - weg_ * 60.0 + Vector3.UP * 105.0, mm = 17.0, sek = 2.4, hand = 1.4, wand = true})
		elif n == 1: Regie.hole().einstellung({von = o + weg_ * 330.0 + quer * 90.0 + Vector3.UP * 78.0, nach = o + weg_ * 270.0 + quer * 40.0 + Vector3.UP * 92.0, auf = o + Vector3.UP * 104.0, mm = 17.0, sek = 3.2, hand = .8, wand = false})
		else: Regie.hole().einstellung({von = o + weg_ * 46.0 + Vector3.UP * 40.0, nach = o + weg_ * 3.0 + Vector3.UP * (RISS - 16.0), auf = o + Vector3.UP * (RISS + 60.0), mm = 20.0, sek = 2.9, hand = 1.2, wand = false}); Sfx.go("rakete_start", null, -2.0, .8)
func _kamera_nehmen() -> void:
	if not _dabei and not _mal.has("nein") and (show._hindernis() == "" or _halt):
		if Regie.hole().kamera_an(self, {balken = true, sperre = true, vorrang = 75}):
			_dabei = true; var u := get_tree().get_first_node_in_group("ui"); if u and u.has_method("offen") and u.offen("admin_panel"): u.zurueck()
		else: _mal.nein = true
	if _dabei and Regie.hole().besitzer() != self: _dabei = false; _mal.nein = true                    # Festnahme oder Menue geht vor
# ---------------------------------------------------------------- Aufbau
func _baue() -> void:
	_buehne = Node3D.new(); add_child(_buehne); var ort: Vector3 = show._mitte(_d.ort if _d.get("ort") is Vector3 else Vector3.INF); _buehne.global_position = ort + Vector3.UP * HOCH; var st: String = show.stufe()
	var dunkel := StandardMaterial3D.new(); dunkel.albedo_color = Color(.045, .046, .052); dunkel.metallic = .55; dunkel.roughness = .40; _ring = StandardMaterial3D.new(); _ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_netz(_zyl(7.4, 7.0, .42, 72), dunkel, Vector3(0, -.21, 0)); _netz(_zyl(6.6, 3.0, 1.5, 48), dunkel, Vector3(0, -1.15, 0))
	for q: Array in [[7.32, 7.46, -.02], [3.02, 3.08, .0], [6.9, 7.05, -.40]]: var to := TorusMesh.new(); to.inner_radius = q[0]; to.outer_radius = q[1]; to.rings = 96; to.ring_segments = 8; _netz(to, _ring, Vector3(0, q[2], 0))
	var bo := TorusMesh.new(); bo.inner_radius = 6.2; bo.outer_radius = 6.42; bo.rings = 64; bo.ring_segments = 8; _netz(bo, dunkel, Vector3(0, 8.6, -1.0))
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; var bx := BoxMesh.new(); bx.size = Vector3(.10, 1, .10); mm.mesh = bx; mm.instance_count = 29; _stab = ShaderMaterial.new(); _stab.shader = load("res://shaders/admin_stab.gdshader")
	for i in 29: var w := lerpf(PI * 1.10, PI * 1.90, i / 28.0); var h := 3.4 + 2.2 * absf(sin(i * 1.7)); mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(cos(w) * 6.9, h * .5, sin(w) * 6.9)))
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = _stab; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _buehne.add_child(mi)
	var ke := Disco._kegel(.10, 1.25, 11.0)
	for i in (6 if st == "niedrig" else 12):
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/admin_strahl.gdshader"); m.set_shader_parameter("boden", _buehne.global_position.y); var k := MeshInstance3D.new(); k.mesh = ke; k.material_override = m; k.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _buehne.add_child(k); var w := TAU * i / (6.0 if st == "niedrig" else 12.0); k.position = Vector3(cos(w) * 6.3, 8.5, -1.0 + sin(w) * 6.3); _kegel.append(k); _km.append(m)
	for q: Array in [[Vector3(3.2, 5.2, 5.6), 1.0, 26.0], [Vector3(-4.6, 3.4, 4.2), .55, 30.0], [Vector3(-3.0, 4.2, -4.6), .9, 34.0], [Vector3(3.4, 3.6, -4.4), .9, 34.0]]:
		var l := SpotLight3D.new(); l.spot_range = 15.0; l.spot_angle = q[2]; l.spot_angle_attenuation = .7; l.set_meta("stark", q[1]); l.light_energy = 0.0; l.shadow_enabled = _licht.is_empty() and st != "niedrig"; l.light_specular = .7; _buehne.add_child(l); l.position = q[0]; l.look_at_from_position(l.global_position, _buehne.global_position + Vector3(0, .6, 0)); _licht.append(l)
	var qu := QuadMesh.new(); qu.size = Vector2(64, 64); _hinten = _stoff("riss"); _hinten.set_shader_parameter("wolken", 1.0); _frei(qu, _hinten, _buehne).position = Vector3(0, 7.0, -30.0)
	_feuer = OmniLight3D.new(); _feuer.omni_range = 5.0; _feuer.light_color = Color(1.0, .55, .18); _feuer.light_energy = 0.0; _buehne.add_child(_feuer)
	for b: String in [F, R, K, Y]:
		var steht := Node3D.new(); _buehne.add_child(steht); var kipp := Node3D.new(); steht.add_child(kipp); kipp.position = Vector3(0, 0, HINTEN); var c: Dictionary = Game.stock_config(b); var v: Node3D = (load("res://scripts/bike/fahrzeug.gd") as GDScript).sicht(b); kipp.add_child(v); v.setup(b, c); v.position = Vector3(0, 0, -HINTEN)
		var gr := 1.95 if b == K else 1.45; var te := _netz(_zyl(gr, gr, .10, 64), dunkel, Vector3(0, -.03, 0), steht); te.name = "Teller"; _rad[b] = {steht = steht, kipp = kipp, v = v, rpm = 1400.0, an = false}
		if b in [F, R]:
			var tm := ShaderMaterial.new(); tm.shader = load("res://shaders/admin_tuch.gdshader"); tm.set_shader_parameter("farbe", Color(.30, .004, .012) if b == F else Color(.42, .22, .03)); var tu := _netz(_decke(), tm, Vector3.ZERO, steht); tu.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(9, 12, 14)); _tuch[b] = [tu, tm]
		if DisplayServer.get_name() != "headless":          # so laut und offen wie im Rennen, damit man sie auch hoert
			var tk: Dictionary = Game.stock_config(b); if b in [F, R]: tk.parts.auspuff = "fa_aus_renn" if b == F else "rj_aus_race"
			if b == F: tk.parts.drossel = "fa_dro_offen"
			if b == Y: tk.parts.auspuff = "yr_aus_race"
			var ro := Rolle.new(); v.add_child(ro); ro.motor = load("res://scripts/audio/engine_audio.gd").new(); ro.add_child(ro.motor); ro.motor.setup(b, tk); var z := Zustand.new(); z.engine_on = true; z.rpm = 1400.0; z.rpm_max = 11800.0 if b == F else 11200.0; z.gear = 2; _ton[b] = [ro, z]
class Rolle extends Node3D:                       ## engine_audio.gd fragt sein Elternteil, ob es ein fremdes Moped ist
	var remote := false; var motor: Node3D
static func _zyl(o: float, u: float, h: float, n: int) -> CylinderMesh: var c := CylinderMesh.new(); c.top_radius = o; c.bottom_radius = u; c.height = h; c.radial_segments = n; return c
func _netz(m: Mesh, ma: Material, o: Vector3, an: Node3D = null) -> MeshInstance3D: var i := MeshInstance3D.new(); i.mesh = m; i.material_override = ma; (an if an else _buehne).add_child(i); i.position = o; return i
## Ein Tuch, das ueber einer Supermoto haengt: oben die Linie Kotfluegel, Lampe, Lenker, Tank, Bank, Heck, an den Seiten Falten bis auf den Boden
static func _decke() -> ArrayMesh:
	var li := [[-1.30, .0, .10], [-1.12, .62, .14], [-1.0, .94, .17], [-.78, 1.14, .26], [-.58, 1.29, .46], [-.38, 1.33, .52], [-.20, 1.25, .46], [.08, 1.06, .26], [.45, 1.02, .21], [.84, 1.05, .19], [1.10, .98, .17], [1.20, .55, .14], [1.32, .0, .10]]; var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var nz := 72; var nx := 64
	for j in nz + 1:
		var q := j / float(nz) * (li.size() - 1); var i := mini(int(q), li.size() - 2); var a: Array = li[i]; var b: Array = li[i + 1]; var f := smoothstep(0.0, 1.0, q - i) * .6 + (q - i) * .4; var z: float = lerpf(a[0], b[0], f); var h: float = lerpf(a[1], b[1], f) + .03; var hw: float = lerpf(a[2], b[2], f)
		for k in nx + 1:
			var s := k / float(nx) * 2.0 - 1.0; var g := signf(s); var u := absf(s); var p := Vector3(0, h, z); var fa := sin(z * 13.0 + g * 1.3) * .6 + sin(z * 23.0 + g) * .4
			if u < .28: p.x = g * hw * u / .28; p.y = h - .02 * u / .28
			elif u < .86: var w := (u - .28) / .58; p.x = g * (hw + (.10 + .07 * fa) * w + .10 * w * w); p.y = lerpf(h - .02, .02, pow(w, 1.15))
			else: var w := (u - .86) / .14; p.x = g * (hw + .20 + .07 * fa + w * (.20 + .05 * fa)); p.y = .02 + .012 * absf(sin(z * 17.0 + w * 5.0))
			st.set_uv(Vector2(u, z)); st.add_vertex(p)
	for j in nz: for k in nx: var a := j * (nx + 1) + k; for i: int in [a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]: st.add_index(i)
	st.generate_normals(); return st.commit()
# ---------------------------------------------------------------- Eroeffnung: Rocks und Yamaha
func _eroeffnung(_dt: float) -> void:
	var u := zeit - 17.0; var k: Dictionary = _rad[K]; var y: Dictionary = _rad[Y]; var zwei := t >= T_BEIDE; var o := _buehne.global_position
	for q: Dictionary in [k, y]:
		var te: Node3D = q.steht.get_node_or_null("Teller"); if te: te.visible = q.steht.position.y < .6
		if not q.has("licht"): var li := OmniLight3D.new(); li.omni_range = 6.0; li.light_energy = 3.2; li.light_color = Color(1.0, .95, .88); li.position = Vector3(0, 2.3, -2.7); q.steht.add_child(li); q.licht = li
		q.licht.visible = zwei
	k.steht.visible = _akt() and u > .5 and u < 11.0 or zwei; y.steht.visible = _akt() and u > 11.35 or zwei
	if zwei: k.steht.position = Vector3(-3.9, .03, -1.5); k.steht.rotation.y = PI + .62; y.steht.position = Vector3(3.9, .03, -1.2); y.steht.rotation.y = PI - .62; k.kipp.rotation.x = 0.0; y.kipp.rotation.x = 0.0; y.v.parken(true); return
	if not _akt(): return
	# Rocks: faellt 45 Meter durch die Lichtsaeule, federt nach, dreht zwei Kreisel, faehrt nach unten weg
	var fall := clampf((u - .6) / 1.3, 0.0, 1.0); var feder := .30 * absf(sin((u - 1.9) * 6.5)) * exp(-(u - 1.9) * 3.0) if u > 1.9 else 0.0
	k.steht.position = Vector3(0, .03 + 45.0 * (1.0 - fall * fall) + feder - 2.6 * smoothstep(10.0, 11.0, u), 0); k.kipp.rotation.x = .05 * sin((u - 1.9) * 9.0) * exp(-(u - 1.9) * 2.2) if u > 1.9 else .10
	k.steht.rotation.y = PI + .9 - u * .06 + TAU * 2.0 * smoothstep(4.2, 6.8, u)
	# Yamaha: springt ueber die Lichtstaebe, landet, dreht sich mit rauchendem Reifen
	var s := clampf((u - 11.4) / 1.35, 0.0, 1.0); var nach := maxf(u - 12.75, 0.0); y.steht.position = Vector3(0, .03 + 9.0 * (1.0 - s) * (1.0 - s * .4) + 9.0 * s * (1.0 - s), lerpf(-27.0, .1, s)) if u < 12.75 else Vector3(0, .03 + .16 * absf(sin(nach * 8.0)) * exp(-nach * 4.0) - 2.6 * smoothstep(21.0, 22.0, u), .1)
	y.kipp.rotation.x = .42 * sin(s * PI) if u < 12.75 else .10 * exp(-nach * 5.0) * sin(nach * 11.0); y.steht.rotation.y = PI + PI * .5 * smoothstep(14.3, 16.6, u) + .05 * maxf(u - 16.6, 0.0); y.v.parken(u > 16.8)
	y.v._staender = move_toward(y.v._staender, y.v._staender_ziel, _dt * 2.5)
	if not _dabei: return
	var f := _farben()
	if _u_einmal("k0", .1): Sfx.go("rakete_start", null, -5.0, .6); Sfx.go("sprung_zisch", null, -3.0, .6)
	if _u_einmal("k1", 1.9): Sfx.go("aufprall_schwer", null, 0.0, .55); Sfx.go("boeller_dick", null, -4.0, .7); Sfx.go("jubel", null, -6.0); show.ruck(.6); _welle(o, 24.0, 1.2, f[0], 2.6); _rauch(4, 4.0, .6); _saeulen(f[0], 7)
	if _u_einmal("k2", 3.0): Sfx.go("hupe_ente", null, -5.0)
	if _u_einmal("k3", 4.3): Sfx.go("sprung_zisch", null, -4.0, .9)
	for i in 5: if _u_einmal("kr%d" % i, 4.4 + i * .45): _rauch(1, 2.2, .45)
	if _u_einmal("k4", 7.4): Sfx.go("hupe_ente", null, -5.0); show.salut(o - Vector3(0, 28, 0))
	if _u_einmal("y0", 11.1): Sfx.go("rakete_start", null, -4.0, .9); _saeulen(f[1], 5)
	if _u_einmal("y1", 12.75): Sfx.go("aufprall_schwer", null, -1.0, .8); Sfx.go("jubel", null, -4.0); show.ruck(.5); _welle(o, 24.0, 1.1, f[0], 2.4); _saeulen(f[1], 9); _rauch(2, 3.6, .5); show.salut(o - Vector3(0, 28, 0))
	for i in 6: if _u_einmal("yr%d" % i, 14.4 + i * .4): show.qualm(o + Vector3(-1.9, .1, -1.0), .32)
	if _u_einmal("y2", 18.6): _saeulen(f[0], 5)
# ---------------------------------------------------------------- Ablauf
func _process(dt: float) -> void:
	if t < 0.0: return
	zeit += dt; t = _uhr(); _bild.queue_redraw(); _himmel_lauf(dt)
	if t >= T_BEIDE + 1.5: _gib()
	if t < T_BUEHNE:
		var n := ceili(T_BUEHNE - t); if n <= 5 and _einmal("z%d" % n, T_BUEHNE - n): Sfx.go("ui_level", null, -5.0, .7 if n > 1 else 1.0)
		if t > T_BUEHNE - 5.0 and _einmal("steig", T_BUEHNE - 5.0): Sfx.go("rakete_start", null, -9.0, .55)
		if t > 4.0 and not _halt and show._hindernis() == "": var sp: Variant = _spieler_knoten(); if sp: _halt = true; sp.an("halt", {id = "halt", ziel = 0, wert = null, sek = DAUER, von = 0, same = 0, nach = false})
		_vorspiel(dt); return
	if t >= T_ENDE and _dabei: _loslassen(); if is_instance_valid(_buehne): _buehne.visible = false
	if t >= T_ENDE:
		for b: String in _ton: (_ton[b][1] as Object).set("engine_on", false); (_ton[b][0] as Rolle).motor.update_state(_ton[b][1], dt)
		_musik(dt, 0.0); return
	if _buehne == null: _baue()
	if _tunnel == null and t < 15.0: _tunnel = _frei(_rohr(3.0, 60.0), _stoff("tunnel"), self); (_tunnel.material_override as ShaderMaterial).render_priority = 90; _blick = -1
	_kamera_nehmen()
	if is_instance_valid(_tunnel):
		var kam := get_viewport().get_camera_3d(); _tunnel.visible = _dabei and t < 14.6; if kam and _tunnel.visible: _tunnel.global_transform = Transform3D(kam.global_basis * Basis(Vector3.RIGHT, -PI * .5), kam.global_position - kam.global_basis.z * 28.0); var tm: ShaderMaterial = _tunnel.material_override; tm.set_shader_parameter("jetzt", t); tm.set_shader_parameter("deck", 1.0 - smoothstep(13.3, 14.5, t))
	_buehne.visible = _dabei; _szene(dt)
	if _dabei:
		var n := -1; for i in BLICK.size(): if t >= float(BLICK[i][0]): n = i
		if _akt(): for i in AKT.size(): if zeit - 17.0 >= float(AKT[i][0]): n = 100 + i
		if n != _blick and n >= 0: _blick = n; var q: Array = AKT[n - 100] if n >= 100 else BLICK[n]; var o := _buehne.global_position; Regie.hole().einstellung({von = o + q[1], nach = o + q[2], auf = o + q[3], mm = q[4], sek = q[5], hand = .5, wand = false})
func _szene(dt: float) -> void:
	_s += dt; var o := _buehne.global_position; var f: Dictionary = _rad[F]; var r: Dictionary = _rad[R]; var zwei := t >= T_BEIDE
	# Wo die beiden stehen: Die Fantic faehrt im Dunkeln nach unten weg, die Rieju kommt aus der Buehne hoch
	f.steht.visible = not _akt() and zeit >= 17.0 and t < T_DUNKEL + 1.2 or zwei; r.steht.visible = t >= T_LIFT
	f.steht.position = Vector3(-1.55, .03, .1) if zwei else Vector3(0, .03 - 2.6 * smoothstep(T_DUNKEL + .2, T_DUNKEL + 1.2, t) - 2.6 * (1.0 - smoothstep(17.0, 18.5, t)), 0); r.steht.position = Vector3(1.55, .03, .1) if zwei else Vector3(0, .03 - 2.6 * (1.0 - smoothstep(T_LIFT, T_LIFT + 4.2, t)), 0)
	f.steht.rotation.y = -PI * .5 - (t - 27.0) * .055 if not zwei else -2.30 - (t - T_BEIDE) * .02; r.steht.rotation.y = -PI * .5 - .35 * (1.0 - smoothstep(T_LIFT, T_R + 4.0, t)) if not zwei else 2.30 + (t - T_BEIDE) * .02
	r.kipp.rotation.x = _wheelie(); f.kipp.rotation.x = 0.0; r.v.parken(t < 51.4 or t > 57.0)
	_eroeffnung(dt)
	for q: Dictionary in [f, r]: q.v._staender = move_toward(q.v._staender, q.v._staender_ziel, dt * 2.5);
	for b: String in [K, Y]: _motor(b, dt)
	for b: String in [F, R]:
		var ab := T_F if b == F else T_R; var tu: Array = _tuch[b]; var w := clampf((t - ab) / 1.7, 0.0, 1.0); (tu[0] as MeshInstance3D).visible = w < 1.0; (tu[1] as ShaderMaterial).set_shader_parameter("weg", w); (tu[1] as ShaderMaterial).set_shader_parameter("jetzt", _s); _motor(b, dt)
	# Licht: Dunkel ist wirklich dunkel, danach geht es weich an
	var hell := smoothstep(T_BUEHNE + .3, T_BUEHNE + 2.5, t) * (1.0 - smoothstep(T_DUNKEL, T_DUNKEL + .5, t)); var spaet := smoothstep(T_LIFT, T_LIFT + 2.0, t); var puls := exp(-fposmod(t - T_DUNKEL - .6, 1.1) * 4.5) * smoothstep(T_DUNKEL + .5, T_DUNKEL + 1.0, t) * (1.0 - spaet)
	var a := Color(1.0, .08, .10) if t < T_DUNKEL else Color(1.0, .56, .10); var b2 := Color(.14, .36, 1.0) if t < T_DUNKEL else Color(1.0, .12, .04); if zwei: a = Color(1.0, .60, .14); b2 = Color(.16, .40, 1.0)
	if _akt(): a = _farben()[0]; b2 = _farben()[1]
	var voll := hell * (.45 + .55 * smoothstep(T_F - .2, T_F + .6, t)) + spaet * (.35 + .65 * smoothstep(T_R - .2, T_R + .5, t))
	if _akt(): var u := zeit - 17.0; voll = .22 + .78 * (smoothstep(.2, 1.4, u) * (1.0 - smoothstep(10.2, 10.8, u)) + smoothstep(11.3, 12.4, u) * (1.0 - smoothstep(21.0, 21.8, u)))
	_stab.set_shader_parameter("a", a); _stab.set_shader_parameter("b", b2); _stab.set_shader_parameter("jetzt", _s); _stab.set_shader_parameter("hell", 1.7 * voll + puls * .5); _ring.albedo_color = a * (1.5 * voll + puls * 1.4 + .04)
	for l in _licht: var i := _licht.find(l); l.light_color = Color(1.0, .96, .90) if i < 2 else (a if i == 2 else b2).lerp(Color.WHITE, .25); l.light_energy = float(l.get_meta("stark")) * (17.0 if i < 2 else 18.0) * voll
	for i in _kegel.size():
		var k := _kegel[i]; var z := Vector3(sin(_s * .5 + i * 1.3) * 2.6, 0, cos(_s * .41 + i * 1.9) * 2.2) * (1.0 if t < T_DUNKEL or zwei else .55); var ri := (z - k.position).normalized(); k.basis = Basis(Quaternion(Vector3.DOWN, ri)); _km[i].set_shader_parameter("farbe", a if i % 2 == 0 else b2); _km[i].set_shader_parameter("hell", .34 * voll); _km[i].set_shader_parameter("jetzt", _s)
	_hinten.set_shader_parameter("a", a); _hinten.set_shader_parameter("b", b2); _hinten.set_shader_parameter("jetzt", t); _hinten.set_shader_parameter("auf", .55 + .55 * voll); _hinten.set_shader_parameter("hell", .30 * voll + .10 * puls + (.7 * smoothstep(10.9, 11.4, zeit - 17.0) * (1.0 - smoothstep(11.6, 12.6, zeit - 17.0)) if _akt() else 0.0))
	_fz = maxf(_fz - dt * 5.0, 0.0); _feuer.light_energy = 9.0 * _fz
	_musik(dt, 0.0 if t > T_DUNKEL - .3 and t < T_R - .1 else 1.0)
	if not _dabei: return
	# Einmaliges: Klang, Rauch, Funken, Raketen
	if _einmal("start", T_BUEHNE): Sfx.go("boeller_dick", null, -6.0, .6); _rauch(8, 5.0)
	if _einmal("trommel", T_F - 1.4): Sfx.go("rakete_start", null, -8.0, .8)
	if _einmal("f", T_F): Sfx.go("sprung_zisch", null, 0.0, .7); Sfx.go("jubel", null, -6.0); _saeulen(a, 5); _welle(o, 14.0, .9, a, 1.6)
	if _einmal("f2", T_F + 1.0): show.salut(o - Vector3(0, 30, 0))
	if _einmal("aus", T_DUNKEL): Sfx.go("aufprall_schwer", null, 0.0, .5); _rauch(6, 3.0)
	for i in 5: if _einmal("herz%d" % i, T_DUNKEL + .6 + i * 1.1): Sfx.go("aufprall_schwer", null, -4.0, .42); get_tree().create_timer(.26).timeout.connect(func() -> void: Sfx.go("aufprall_schwer", null, -8.0, .36))
	for i in 9: if _einmal("rauch%d" % i, T_LIFT - .4 + i * .55): _rauch(4, 2.2)
	if _einmal("lift", T_LIFT): Sfx.go("rakete_start", null, -4.0, .42)
	if _einmal("r", T_R): Sfx.go("boeller_dick", null, 0.0, .75); Sfx.go("jubel", null, -2.0); show.hell_frei(true); show.ruck(.5); _saeulen(a, 9); _fz = 1.5; _welle(o, 26.0, 1.3, a, 3.0); _welle(o, 12.0, .8, Color(1, .9, .7), 1.4); show.salut(o - Vector3(0, 30, 0))
	for i in 5: if _einmal("fo%d" % i, T_R + .7 + i * .7): _saeulen(a if i % 2 == 0 else Color(1.0, .85, .5), 5)
	if _einmal("r2", T_R + 3.0): show.salut(o - Vector3(0, 26, 0))
	if _einmal("oben", 53.4): Sfx.go("jubel", null, -3.0); _saeulen(a, 7)
	for i in 3: if _einmal("ende%d" % i, T_BEIDE + .4 + i * 3.6): show.salut(o - Vector3(0, 28, 0)); _saeulen(b2 if i == 1 else a, 9)
	if _einmal("jubel", T_BEIDE + 1.5): Sfx.go("ui_erfolg", null, 0.0); Sfx.go("jubel", null, -3.0)
## Vorderrad: hoch ab 52,2, oben tanzt es, weich herunter
func _wheelie() -> float:
	var h := smoothstep(52.2, 53.5, t) * (1.0 - smoothstep(55.5, 56.4, t)); return h * (deg_to_rad(52.0) + sin((t - 53.0) * 4.2) * .05)
func _motor(b: String, dt: float) -> void:
	var q: Dictionary = _rad[b]; var gas := false; var u := zeit - 17.0; var x := u if b in [K, Y] else t; for g: Array in GAS[b]: if x >= g[0] and x < g[1]: gas = true
	var max_ := 11800.0 if b == F else 11200.0; q.rpm = lerpf(q.rpm, max_, 1.0 - exp(-dt * 4.2)) if gas else lerpf(q.rpm, 1450.0, 1.0 - exp(-dt * 2.6)); var laut := (t > T_F + 1.6 and t < T_DUNKEL if b == F else t > T_LIFT + 1.8) or t >= T_BEIDE
	if b in [K, Y]: laut = t >= T_BEIDE or (u > 11.0 and u < 21.2 if b == Y else u > 1.9 and u < 10.2)
	if q.an and not gas and laut and _dabei and b != K: _knall(b)
	q.an = gas
	if not _ton.has(b): return
	var z: RefCounted = _ton[b][1]; z.engine_on = laut and _dabei; z.rpm = q.rpm; z.throttle = 1.0 if gas else 0.0; z.load = .8 if gas else 0.0
	if b == K: z.speed = move_toward(float(z.speed), 9.0 if gas else 0.0, dt * 9.0)
	(_ton[b][0] as Rolle).motor.update_state(z, dt)
func _knall(b: String) -> void:
	var v: Node3D = _rad[b].v; var o := v.to_global(Vector3(.16, .84, .98) if b == R else (Vector3(.17, .78, .92) if b == F else Vector3(.16, .55, .85))); _feuer.global_position = o + Vector3(0, .1, .1); if show.hell_frei(): _fz = 1.0
	for i in 2: show.spruehe(o, [Color(1.0, .55, .14), Color(1.0, .30, .06)][i], 26, 2.6, .28)
	Sfx.go("boeller_klein", null, -7.0, 1.25); get_tree().create_timer(.11).timeout.connect(func() -> void: Sfx.go("boeller_klein", null, -10.0, 1.5))
func _saeulen(f: Color, n: int) -> void: for i in n: var w := lerpf(PI * 1.06, PI * 1.94, i / maxf(n - 1.0, 1.0)); show.spruehe(_buehne.global_position + Vector3(cos(w) * 6.2, .2, sin(w) * 6.2), f, 34, 8.5, 1.5)
func _rauch(n: int, r: float, g := .8) -> void: for i in n: var w := randf() * TAU; show.qualm(_buehne.global_position + Vector3(cos(w) * r * randf_range(.4, 1.0), .15, sin(w) * r * randf_range(.4, 1.0)), g)
func _musik(dt: float, soll: float) -> void:
	if DisplayServer.get_name() == "headless" or AudioServer.get_bus_index(&"Musik") < 0: return
	if _mu == null: _mu = AudioStreamPlayer.new(); _mu.bus = &"Musik"; add_child(_mu)
	var p := "res://assets/audio/musik/%s.ogg" % ("beats_2" if t < T_DUNKEL + 3.0 else "elektro_1"); var war: String = _mu.stream.resource_path if _mu.stream else ""
	if soll > 0.0 and (war != p or not _mu.playing) and ResourceLoader.exists(p): _mu.stream = load(p); _mu.volume_db = -40.0; _mz = 0.0; _mu.play()
	if _mu.playing: get_tree().call_group(&"music", &"fremd", .4)
	_mz = move_toward(_mz, soll, dt / (.25 if soll > _mz else .5)); _mu.volume_db = linear_to_db(maxf(_mz, .004)) - 7.0
# ---------------------------------------------------------------- Schrift
class Bild extends Control:
	var e: Node; var beide := true
	func _ready() -> void: set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	static func zug(t: float, ab: float, bis: float, ein := .35, aus := .3) -> float: return Stil.sanft(clampf((t - ab) / ein, 0.0, 1.0)) * clampf((bis - t) / aus, 0.0, 1.0)
	func _s(text: String, p: Vector2, font: Font, g: float, f: Color, wo := 0) -> float:
		var gr := maxi(roundi(g), 8); var b := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, gr).x; draw_string(font, p - Vector2(b * wo * .5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, gr, f); return b
	func _draw() -> void:
		var t: float = e.t; if t < 0.0: return
		var k := size.y / 1080.0; var m := size.x * .5; var ti: Font = Stil.titel(); var sa: Font = Stil.satz(); var P := Stil.PAPIER; var G := Stil.SCHILD; var da: bool = e._dabei
		if da:                                             # Blenden: hinein, im Dunkeln, hinaus
			var z := smoothstep(34.0, 34.4, t) * (1.0 - smoothstep(34.9, 36.2, t)) * .9; z = maxf(z, smoothstep(61.75, 61.98, t) * (1.0 - smoothstep(62.05, 62.5, t))); z = maxf(z, smoothstep(74.0, 74.55, t)); if z > 0.0: draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, z))
			var wz := smoothstep(11.5, 11.95, t) * (1.0 - smoothstep(12.0, 12.7, t)); if wz > 0.0: draw_rect(Rect2(Vector2.ZERO, size), Color(.92, .95, 1.0, wz * .92))
			var w := (1.0 - clampf((t - 46.0) / .7, 0.0, 1.0)) * .55 if t >= 46.0 else 0.0; if w > 0.0: draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, .93, .80, w))
		if t < 12.0 and da: var n := ceili(12.0 - t); var u := fposmod(-t, 1.0); _s(str(n), Vector2(m, size.y * .845), ti, 210.0 * k * (1.0 + .14 * pow(u, 4.0)), Color(G if n <= 3 else P, .95), 1)
		elif t < 12.0:
			var a := zug(t, .2, 12.0, .35, .15); var n := ceili(12.0 - t); var u := fposmod(-t, 1.0); var g := 150.0 * k * (1.0 + (.16 * pow(u, 4.0) if n <= 5 else 0.0)); var y := 118.0 * k + (1.0 - a) * -90.0 * k; var br := 620.0 * k; draw_rect(Rect2(m - br * .5, y - 58.0 * k, br, 236.0 * k), Color(Stil.RUSS, .94 * a)); draw_rect(Rect2(m - br * .5, y - 58.0 * k, br, 62.0 * k), Color(G, a))
			_s("LIVE-EVENT", Vector2(m, y - 12.0 * k), ti, 44.0 * k, Color(Stil.RUSS, a), 1); _s(str(n), Vector2(m, y + 124.0 * k), ti, g, Color(P, a), 1); _s("Halt an und schau nach oben", Vector2(m, y + 164.0 * k), sa, 28.0 * k, Color(P, .8 * a), 1)
		elif t < 74.6:
			if not da:
				var a := zug(t, 12.0, 74.6); draw_rect(Rect2(m - 330.0 * k, 60.0 * k, 660.0 * k, 92.0 * k), Color(Stil.RUSS, .92 * a)); _s("Das Live-Event läuft gerade", Vector2(m, 98.0 * k), ti, 34.0 * k, Color(G, a), 1); _s("Du bekommst trotzdem alles, was enthüllt wird" if beide else "Danach steht alles beim Händler", Vector2(m, 134.0 * k), sa, 25.0 * k, Color(P, .85 * a), 1); return
			if t < 19.0: var a := zug(t, 14.4, 16.95, .5); _s("VIER MASCHINEN", Vector2(m, size.y * .80), ti, 84.0 * k, Color(P, a), 1)
			_name(e.zeit - 17.0, 2.4, 10.4, "OPEL ROCKS", "Vier Räder, null Benzin", ["Elektrisch", "2 Sitze", "45 km/h"], k, ti, sa); _name(e.zeit - 17.0, 13.1, 21.2, "YAMAHA", "R125", ["Viertakt", "15 PS", "141 kg"], k, ti, sa)
			_name(t, 20.7, 33.6, "FANTIC", "Caballero 125 Motard", ["Zweitakt", "14 PS, offen über 30", "104 kg"], k, ti, sa)
			if t > 35.0 and t < 40.0: var a := zug(t, 36.3, 39.6, .8, .5); _s("UND JETZT", Vector2(m, size.y * .53), ti, (92.0 + (t - 36.3) * 7.0) * k, Color(P, a), 1)
			if t > 46.0 and t < 50.4:                      # RIEJU: Buchstabe fuer Buchstabe quer ueber das Bild
				var g := 330.0 * k; var wo := "RIEJU"; var ges := ti.get_string_size(wo, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(g)).x; var x := m - ges * .5
				for i in wo.length(): var a := zug(t, 46.35 + i * .11, 50.3, .22, .35); var b := ti.get_string_size(wo[i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(g)).x; draw_string(ti, Vector2(x, size.y * .905 - (1.0 - a) * 130.0 * k), wo[i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(g), Color(G, a * .96)); x += b
			_name(t, 50.7, 61.6, "RIEJU", "MRT 125", ["Viertakt", "15 PS", "120 kg"], k, ti, sa)
			if t > 62.0:
				var a := zug(t, 62.8, 74.0); for i in 4: _s(["OPEL ROCKS", "FANTIC", "RIEJU", "YAMAHA"][i], Vector2(size.x * [.14, .38, .62, .86][i], size.y * .80), ti, 56.0 * k, Color(P, a), 1)
				var b := zug(t, 64.4, 74.0); var s: String = (["AB JETZT IM SPIEL", "EINE NEUE MASCHINE FÜR DICH", "ZWEI NEUE MASCHINEN FÜR DICH", "DREI NEUE MASCHINEN FÜR DICH", "ALLE VIER GEHÖREN JETZT DIR"][(e._neu as Array).size()]) if beide else "AB JETZT BEIM HÄNDLER"; var br := ti.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(50.0 * k)).x + 60.0 * k; draw_rect(Rect2(m - br * .5, size.y * .845, br * b, 70.0 * k), Color(G, minf(b * 2.0, 1.0))); if b > .6: _s(s, Vector2(m, size.y * .845 + 52.0 * k), ti, 50.0 * k, Color(Stil.RUSS, (b - .6) * 2.5), 1)
		else:
			var a := zug(t, 74.7, 76.0, .2, .2); _s("Schau in deine Garage. Und jetzt: Admin Abuse!" if beide else "Alle stehen jetzt beim Händler. Und jetzt: Admin Abuse!", Vector2(m, size.y * .20), ti, 40.0 * k, Color(P, a), 1)
	func _name(t: float, ab: float, bis: float, n: String, art: String, werte: Array, k: float, ti: Font, sa: Font) -> void:
		if t < ab or t > bis: return
		var a := zug(t, ab, bis); var x := 90.0 * k - (1.0 - a) * 160.0 * k; var y := size.y * .775; _s(n, Vector2(x, y), ti, 128.0 * k, Color(Stil.PAPIER, a)); var b := zug(t, ab + .25, bis); _s(art, Vector2(x + 4.0 * k, y + 52.0 * k), ti, 46.0 * k, Color(Stil.SCHILD, b)); var xx := x + 4.0 * k
		for i in werte.size(): var c := zug(t, ab + .6 + i * .18, bis); var br := sa.get_string_size(werte[i], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(28.0 * k)).x + 30.0 * k; draw_rect(Rect2(xx, y + 74.0 * k, br, 46.0 * k), Color(Stil.RUSS, .88 * c)); _s(werte[i], Vector2(xx + 15.0 * k, y + 107.0 * k), sa, 28.0 * k, Color(Stil.PAPIER, c)); xx += br + 10.0 * k
