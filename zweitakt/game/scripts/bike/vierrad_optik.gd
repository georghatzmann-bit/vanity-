extends Node3D
## BILD DES OPEL ROCKS (assets/models/autos/rocks.glb, gebaut von blender/auto_rocks.py). Laedt das Modell, gibt ihm Lack, Kunststoff, Glas und Licht und bewegt alles, was sich bewegt:
## Raeder, Federung, Lenkung, Lenkrad, Handbremse, Pedale, Tueren, Klappfenster, Wischer, Blinker, Anzeige. Liest nur st (vierrad_stand.gd, fehlende Felder sind erlaubt), aendert nichts.
## Gleiche Aufrufe wie bike_visual.gd: setup, update_state, marker, zeige, farben, parken, kick, licht, zustand, putzen, fokus. Fehlt das Modell, steht ein Kasten mit vier Zylindern da.
## NUR HIER, fuer Ein- und Aussteigen, Szenen, Regen:
##   tuer("l"|"r", 0..1, sofort)       Tuer auf und zu (l = Fahrer). Signal tuer_bewegt(seite, "auf"|"zu") kommt, wenn sie losgeht bzw. ins Schloss faellt (Klang)
##   fenster("l"|"r", 0..1, sofort)    untere Scheibe hochklappen
##   blinken(-1|0|1|2)                 links, aus, rechts, Warnblinker
##   wischen(true)                     Wischer laufen, bis man sie ausstellt (faehrt zu Ende, bleibt unten stehen)
##   anzeige({...})                    Werte der Anzeige von Hand: tempo, stufe (0 R, 1 N, 2 D), akku 0..1, rest, km, minute, leistung -1..1. update_state setzt sie sonst selbst
signal tuer_bewegt(seite: String, was: String)
const MODELL := "res://assets/models/autos/rocks.glb"
const TEX := "res://assets/models/autos/tex/"
const FEIN := "res://assets/models/mopeds/tex/material.png"
const SH := "res://shaders/"
const RAD := ["vl", "vr", "hl", "hr"]
const NAH := 55.0                                              ## m, ab hier zeigt das Spiel die ferne Stufe (Knoten "fern")
const TUER := 75.0                                             ## Grad, so weit geht die Tuer auf
const FENSTER := 88.0
const SCHEIBE := Vector3(0, 1.05, .06)                         ## Mitte der Kabine (innen und aussen am Glas)
const PEDAL := 14.0
## Werksgrau: "#a6a8b0" ist am Foto gemessen (Kunststoff in der Sonne). Als Materialfarbe waere es im Spiellicht fast weiss,
## darum rechnet das Spiel mit dem Ton, der in der Sonne so aussieht wie auf dem Foto. Folien und andere Farben bleiben wie gewaehlt.
const WERKSGRAU := "#a6a8b0"
const WERKSGRAU_STOFF := "#858791"
const Teile := preload("res://scripts/bike/vierrad_teile.gd")
## Marker im Fahrzeug (x rechts, y hoch, z hinten, in m), falls das Modell keine mitbringt. Werte aus dem Massblatt
const ORTE := {sitz_fahrer = Vector3(-.24, .575, .505), sitz_beifahrer = Vector3(.24, .575, .35), augen = Vector3(-.24, 1.215, .50), cam_fp = Vector3(-.24, 1.215, .50), aus_l = Vector3(-1.15, 0, -.25), aus_r = Vector3(1.15, 0, .25),
	speedo = Vector3(-.222, .985, -.277), licht_vorn = Vector3(0, .62, -1.19), light_head = Vector3(0, .62, -1.19), licht_hinten = Vector3(0, .68, 1.19), light_tail = Vector3(0, .68, 1.19), laden = Vector3(.64, .70, .545)}
var bau: Teile                                                 ## haengt die Tuningteile an (vierrad_teile.gd)
var bike := ""; var varianten := {}; var mats := {}; var kn := {}; var model: Node3D; var lampe: SpotLight3D; var ruecklicht: SpotLight3D; var schatten_scheinwerfer := false
var _ruhe := {}; var _marker := {}; var _licht := -1.0; var _brems := -1.0; var _t := {l = 0.0, r = 0.0}; var _t_ziel := {l = 0.0, r = 0.0}; var _t_v := {l = 0.0, r = 0.0}; var _f := {l = 0.0, r = 0.0}; var _f_ziel := {l = 0.0, r = 0.0}
var _blink := 0; var _blink_t := 0.0; var _blink_an := -1; var _wisch := false; var _wisch_t := 0.0; var _gas := 0.0; var _bremse := 0.0; var _zeigt := {}; var _seit := 9.0; var _farben := {}; var _pal: Array = []; var _dreh_alt := 0.0; var _nah: Array[GeometryInstance3D] = []; var km := 12.0
func setup(id: String, cfg: Dictionary) -> void:
	bike = id
	if model == null: _bauen()
	bau.setzen(cfg)
	farben(cfg.get("colors", {}))
	if cfg.has("km"): km = float(cfg.km)
# ---------------------------------------------------------------- Modell und Material
func _bauen() -> void:
	if ResourceLoader.exists(MODELL): var s: Variant = load(MODELL); if s is PackedScene: model = s.instantiate()
	if model == null: model = _ersatz()
	model.name = "Modell"; add_child(model); _material_bauen()
	for n: Node in model.find_children("*", "Node3D", true, false): kn[String(n.name)] = n; _ruhe[String(n.name)] = (n as Node3D).transform
	for n: Node in model.find_children("*", "MeshInstance3D", true, false): _kleiden(n as MeshInstance3D)
	bau = Teile.new(self)                                     # tauschbare Teile heissen <platz>__<aussehen>[__ecke]
	lampe = SpotLight3D.new(); var kegel := FEIN.get_base_dir() + "/kegel.png"; if ResourceLoader.exists(kegel): lampe.light_projector = load(kegel) as Texture2D
	lampe.spot_range = 46.0; lampe.spot_angle = 40.0; lampe.spot_attenuation = .75; lampe.spot_angle_attenuation = .25; lampe.light_color = Color(.95, .97, 1.0); lampe.light_energy = 0.0; lampe.light_specular = .6; lampe.visible = false; lampe.position = Vector3(0, .66, -1.20); lampe.rotation.x = deg_to_rad(-3.0)
	lampe.distance_fade_enabled = true; lampe.distance_fade_begin = 90.0; lampe.distance_fade_length = 40.0; model.add_child(lampe)
	ruecklicht = SpotLight3D.new(); ruecklicht.light_color = Color(1, .05, .02); ruecklicht.spot_range = 3.4; ruecklicht.spot_angle = 74.0; ruecklicht.spot_angle_attenuation = 1.4; ruecklicht.light_specular = .12; ruecklicht.light_energy = 0.0; ruecklicht.visible = false
	ruecklicht.position = Vector3(0, .66, 1.27); ruecklicht.rotation = Vector3(deg_to_rad(-24.0), PI, 0); ruecklicht.distance_fade_enabled = true; ruecklicht.distance_fade_begin = 45.0; model.add_child(ruecklicht)
	licht(false); anzeige({})
func _shader(name_: String, werte: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = load(SH + name_ + ".gdshader"); for k: String in werte: m.set_shader_parameter(k, werte[k])
	return m
## Lack mit Dellen: derselbe Shader wie bei den Mopeds, nur mit rocks_dellen.gdshaderinc davor
static var _delle: Shader
static func dellen_shader() -> Shader:
	if _delle: return _delle
	var q: Shader = load(SH + "moped_lack.gdshader"); var c := q.code; var n := 0
	for x: Array in [["void vertex() { ZUSTAND_VERTEX", "#include \"res://shaders/rocks_dellen.gdshaderinc\"\nvoid vertex() { ZUSTAND_VERTEX ROCKS_VERTEX"], ["vec3 ng = NORMAL;", "vec3 ng = rocks_normale(NORMAL);"],
			["	a = mix(a, a * vec3(0.30, 0.25, 0.20), z.oel * 0.75);", "	a = mix(a, a * 1.30 + 0.065, rocks_schramme() * 0.8);\n	a = mix(a, a * vec3(0.30, 0.25, 0.20), z.oel * 0.75);"]]:
		if c.count(x[0]) == 1: c = c.replace(x[0], x[1]); n += 1
	if n < 3: push_warning("Rocks: moped_lack.gdshader sieht anders aus, keine Dellen"); _delle = q; return q
	_delle = Shader.new(); _delle.code = c; return _delle
## l = [[Ort im Rahmen des Autos (m), Staerke 0..1], ...] vom Zusammenstoss (vierrad_schaden.gd stellen), leer = heil
func dellen(l: Array) -> void:
	var o := PackedVector4Array(); var r := PackedVector4Array(); o.resize(8); r.resize(8); var n := mini(l.size(), 8)
	for i in n:
		var p: Vector3 = l[i][0]; var k := clampf(float(l[i][1]), 0.0, 1.0); var hin := Vector3(-signf(p.x), 0, 0)
		if p.y > 1.30: hin = Vector3.DOWN
		elif absf(p.z) / 1.20 > absf(p.x) / .69: hin = Vector3(0, 0, -signf(p.z))
		o[i] = Vector4(p.x, p.y, p.z, lerpf(.004, .022, sqrt(k))); r[i] = Vector4(hin.x, hin.y, hin.z, fposmod(p.x * 37.0 + p.y * 91.0 + p.z * 53.0, 6.0))
	for k: String in ["lack", "lack2"]: if mats.has(k): var m := mats[k] as ShaderMaterial; m.set_shader_parameter("dellen", o); m.set_shader_parameter("dellen_r", r); m.set_shader_parameter("dellen_n", n)
func _leuchte(farbe: Color, schein: Color, metall: float, rauh: float, feld := .75) -> ShaderMaterial:
	return _shader("rocks_licht", {farbe = farbe, schein = schein, metall = metall, rauh = rauh, feld = feld, hell = 0.0})
func _hell(k: String, w: float) -> void: (mats[k] as ShaderMaterial).set_shader_parameter("hell", w)
func _material_bauen() -> void:
	var f: Variant = load(FEIN) if ResourceLoader.exists(FEIN) else null; var achsen := Vector4(864, 268, -864, 268)
	mats.teil = _shader("moped_teil", {fein = f, achsen = achsen, alter = .04, schmutz = .06})
	# durchgefaerbter Kunststoff: matt, kein Klarlack, kein Rost unter dem Lack (alter = 0)
	mats.lack = _shader("moped_lack", {fein = f, achsen = achsen, dekor_an = 0.0, matt = 1.0, orangenhaut = .5, alter = 0.0, schmutz = .06}); mats.lack2 = _shader("moped_lack", {fein = f, achsen = achsen, dekor_an = 0.0, matt = 1.0, orangenhaut = .7, alter = 0.0, schmutz = .06})
	for k: String in ["lack", "lack2"]: (mats[k] as ShaderMaterial).shader = dellen_shader()
	mats.glas = _shader("rocks_glas", {staub = .05}); mats.glas_rot = _shader("rocks_glas", {ton = Color("#7c0508"), dicht = .42, staub = .02, spiegel = .5}); mats.glas_dunkel = _shader("rocks_glas", {ton = Color("#050607"), dicht = .86, spiegel = .62, staub = .02})
	mats.tacho = _shader("rocks_tacho", {ziffern = load(TEX + "rocks_ziffern.png") if ResourceLoader.exists(TEX + "rocks_ziffern.png") else null})
	mats.stand = _leuchte(Color("#e4e7ec"), Color("#f0f4ff"), .82, .13); mats.abblend = _leuchte(Color("#e4e7ec"), Color("#f0f4ff"), .82, .13)
	mats.rueck = _leuchte(Color("#7a070c"), Color("#ff0500"), .85, .09); mats.brems = _leuchte(Color("#7a070c"), Color("#ff0500"), .85, .09)
	for s: String in ["blinker_l", "blinker_r"]: mats[s] = _leuchte(Color("#c9cace"), Color("#ff6400"), .0, .30, .35)
	mats.licht_zusatz = _leuchte(Color("#e4e7ec"), Color("#eef3ff"), .75, .12)
	var u := StandardMaterial3D.new(); u.emission_enabled = true; u.emission_energy_multiplier = 6.0; mats.unterlicht = u
	for l: Array in [["ambiente", "#2050ff", 2.2], ["sterne", "#e8f0ff", 1.6], ["kette_licht", "#ffc860", 3.0]]: var w := StandardMaterial3D.new(); w.albedo_color = Color(l[1]); w.emission_enabled = true; w.emission = Color(l[1]); w.emission_energy_multiplier = l[2]; mats[l[0]] = w
	for l: Array in [["holz", "#4a2410", .32], ["cognac", "#7a3e18", .52], ["leder", "#17171a", .46], ["rosa", "#d868a4", .95], ["fell", "#cfc3a6", 1.0], ["gelb", "#eab808", .38], ["gruen", "#1f6b2a", .7], ["orange", "#d85a10", .6], ["schirm", "#0c2430", .16]]: var w := StandardMaterial3D.new(); w.albedo_color = Color(l[1]); w.roughness = l[2]; mats[l[0]] = w
	(mats.schirm as StandardMaterial3D).emission_enabled = true; (mats.schirm as StandardMaterial3D).emission = Color("#0c2836"); mats.brems3 = mats.brems
	mats.glas_blau = _shader("rocks_glas", {ton = Color("#0b2f8c"), dicht = .50, staub = .03})
	var t := FileAccess.get_file_as_string(TEX + "rocks_palette.json"); var j: Variant = JSON.parse_string(t) if t != "" else null; _pal = (j as Dictionary).get("palette", []) if j is Dictionary else []; _palette({})
func _palette(aus: Dictionary) -> void:                        ## aus = {name: [Farbe, Metall, Rauheit]}
	var a := PackedVector4Array(); var b := PackedVector4Array(); var c := PackedVector4Array(); var d := PackedVector4Array()
	for z: Array in _pal:
		var p := z.slice(2); var f := Color(str(z[1])); if aus.has(z[0]): f = aus[z[0]][0]; p[0] = aus[z[0]][1]; p[1] = aus[z[0]][2]
		f = f.srgb_to_linear(); a.append(Vector4(f.r, f.g, f.b, p[0])); b.append(Vector4(p[1], p[2], p[3], p[4])); c.append(Vector4(p[5], p[6], p[7], p[8])); d.append(Vector4(p[9], p[10], p[11], p[12]))
	if a.is_empty(): return
	var m := mats.teil as ShaderMaterial; m.set_shader_parameter("pal_a", a); m.set_shader_parameter("pal_b", b); m.set_shader_parameter("pal_c", c); m.set_shader_parameter("pal_d", d)
## welches Leuchtenmaterial gehoert zu diesem Knoten
static func _leuchtname(n: String, stoff: String) -> String:
	if stoff == "blinker" or n.begins_with("blinker_"): return "blinker_l" if n.ends_with("l") else "blinker_r"
	if n.begins_with("licht_stand"): return "stand"
	if n.begins_with("licht_abblend"): return "abblend"
	if n.begins_with("licht_rueck"): return "rueck"
	if n.begins_with("licht_brems"): return "brems"
	return {licht_vorn = "abblend", licht_hinten = "rueck"}.get(stoff, stoff)
func _kleiden(mi: MeshInstance3D) -> void:
	var n := String(mi.name); mi.lod_bias = 2.0; if mi.mesh == null: return
	var ruhe := _ruhe_im_modell(mi); var im_rad := false; var e: Node = mi
	while e != model and e != null: im_rad = im_rad or String(e.name).begins_with("wheel_"); e = e.get_parent()
	mi.set_instance_shader_parameter("lage", Vector4() if im_rad else Vector4(ruhe.origin.y, ruhe.origin.z, ruhe.basis.y.normalized().y, ruhe.basis.y.normalized().z)); mi.set_instance_shader_parameter("rocks_ort", ruhe.origin); var glas := false
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i); var mn := String(m.resource_name) if m else "teil"
		if mn in ["licht_vorn", "licht_hinten", "blinker"]: mn = _leuchtname(n, mn)
		if mn.begins_with("glas"): glas = true
		if mats.has(mn): mi.set_surface_override_material(i, mats[mn])
	if glas: var o := ruhe.affine_inverse() * SCHEIBE; mi.set_instance_shader_parameter("mitte", Vector4(o.x, o.y, o.z, 1.0))
	if glas and mi.mesh.get_surface_count() == 1: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n == "fern": mi.visibility_range_begin = NAH; mi.visibility_range_begin_margin = 3.0; mi.visible = true
	else: mi.visibility_range_end = NAH; mi.visibility_range_end_margin = 3.0
func _ruhe_im_modell(n: Node3D) -> Transform3D:
	var t: Transform3D = _ruhe.get(String(n.name), n.transform); var p := n.get_parent()
	while p != null and p != model: t = (_ruhe.get(String(p.name), (p as Node3D).transform) as Transform3D) * t; p = p.get_parent()
	return t
static func _col(v: Variant, sonst: String) -> Color: return v if v is Color else Color.from_string(str(v), Color(sonst))
## colors: lack, lack2, felge, sitz als "#rrggbb" oder Color; finish = "matt" (ab Werk) | "uni" | "metallic" | "perl" (Vollfolie oder Lackierung)
func farben(c: Dictionary) -> void:
	_farben = c; if not mats.has("lack"): return
	for k: String in ["lack", "lack2"]:
		var f := _col(c.get(k, ""), WERKSGRAU if k == "lack" else "#17181b"); var art := str(c.get("finish", "matt")) if k == "lack" else "matt"; var m := mats[k] as ShaderMaterial
		if k == "lack" and art == "matt" and f.is_equal_approx(Color(WERKSGRAU)): f = Color(WERKSGRAU_STOFF)
		m.set_shader_parameter("farbe", f); m.set_shader_parameter("glimmer", 1.0 if art in ["metallic", "perl"] else 0.0); m.set_shader_parameter("matt", 1.0 if art == "matt" else 0.0); m.set_shader_parameter("perl", .75 if art == "perl" else 0.0); m.set_shader_parameter("perlfarbe", Color.from_hsv(fposmod(f.h + .28, 1.0), minf(1.0, f.s + .25), clampf(f.v, .35, .8)))
	var aus := {}; if str(c.get("felge", "")) != "": aus["felge"] = [_col(c.felge, "#b4b9c4"), 0.0, .40]
	if str(c.get("sitz", "")) != "": aus["sitz"] = [_col(c.sitz, "#24262b"), 0.0, .86]
	_palette(aus)
func zustand(alter_: float, schmutz_: float) -> void:
	if not mats.has("teil"): return
	(mats.teil as ShaderMaterial).set_shader_parameter("alter", alter_); for k: String in ["teil", "lack", "lack2"]: (mats[k] as ShaderMaterial).set_shader_parameter("schmutz", schmutz_)
	for k: String in ["glas", "glas_dunkel"]: (mats[k] as ShaderMaterial).set_shader_parameter("staub", clampf(schmutz_ * .7, .04, .7))
func putzen(_rest := .05) -> void: zustand(.06, _rest)
# ---------------------------------------------------------------- tauschbare Teile
## zeigt das Aussehen v am Platz slot (Namen wie im Katalog); gibt es das nicht, bleibt das Serienteil
func zeige(slot: String, v: String) -> void: if bau: bau.zeige(slot, v)
func _variante(slot: String, teil: Variant) -> String: return bau.aussehen(slot, teil) if bau else str(teil)
## Werkstattkamera: [Gier, Neigung, Abstand, Blickwinkel, Punkt]
func blick(slot: String) -> Array: return bau.blick(slot) if bau else []
func fokus(slot: String) -> Dictionary: var b := blick(slot); return {pos = b[4], dist = b[2], seite = 1} if b.size() == 5 else {}
func marker(name_: String) -> Node3D:
	if kn.has(name_): return kn[name_]
	if not ORTE.has(name_): return null
	if not _marker.has(name_): var m := Node3D.new(); m.name = "m_" + name_; m.position = ORTE[name_]; add_child(m); _marker[name_] = m
	return _marker[name_]
func parken(_an: bool) -> void: pass
func kick() -> void: pass
# ---------------------------------------------------------------- Licht
func licht(an: bool) -> void: _licht_setzen(1.0 if an else 0.0, 0.0)
func _licht_setzen(vorn: float, bremse: float) -> void:
	if is_equal_approx(vorn, _licht) and is_equal_approx(bremse, _brems): return
	_licht = vorn; _brems = bremse
	_hell("stand", vorn * 2.2); _hell("abblend", vorn * 4.5)
	_hell("rueck", vorn * .60); _hell("brems", bremse * 1.75)
	var balken := str(varianten.get("scheinwerfer", "")) in ["balken", "rally"]; _hell("licht_zusatz", vorn * 5.0 if balken else 0.0); (mats.teil as ShaderMaterial).set_shader_parameter("nachtlicht", vorn)
	lampe.visible = vorn > .01; lampe.light_energy = vorn * (9.0 if not balken else 15.0); lampe.spot_range = 46.0 if not balken else 70.0; lampe.shadow_enabled = schatten_scheinwerfer
	ruecklicht.visible = vorn + bremse > .01; ruecklicht.light_energy = vorn * .10 + bremse * .42
func blinken(wie: int) -> void:
	if wie != _blink: _blink = wie; _blink_t = 0.0
func _blinker(dt: float) -> void:
	_blink_t += dt; var an := 0; if _blink != 0 and fmod(_blink_t, .68) < .36: an = 1 if _blink == -1 else (2 if _blink == 1 else 3)
	if an == _blink_an: return
	_blink_an = an; _hell("blinker_l", 1.7 if an & 1 else 0.0); _hell("blinker_r", 1.7 if an & 2 else 0.0); (mats.tacho as ShaderMaterial).set_shader_parameter("blinker", an)
# ---------------------------------------------------------------- Tueren, Fenster, Wischer
func tuer(seite: String, auf: float, sofort := false) -> void:
	var z := clampf(auf, 0.0, 1.0); if not _t.has(seite): return
	if z > 0.0 and _t_ziel[seite] <= 0.0 and not sofort: tuer_bewegt.emit(seite, "auf")
	_t_ziel[seite] = z; if sofort: _t[seite] = z; _t_v[seite] = 0.0; _tuer_setzen(seite)
func tuer_offen(seite: String) -> float: return _t.get(seite, 0.0)
func fenster(seite: String, auf: float, sofort := false) -> void:
	if not _f.has(seite): return
	_f_ziel[seite] = clampf(auf, 0.0, 1.0); if sofort: _f[seite] = _f_ziel[seite]; _tuer_setzen(seite)
func wischen(an: bool) -> void: _wisch = an
func _tuer_setzen(s: String) -> void:
	_setze("tuer_" + s, Transform3D(Basis(Vector3.UP, deg_to_rad(TUER) * _t[s]))); _setze("fenster_" + s, Transform3D(Basis(Vector3.BACK, deg_to_rad(FENSTER) * smoothstep(0.0, 1.0, _f[s]) * (1.0 if s == "r" else -1.0))))
func _klappen(dt: float) -> void:
	for s: String in ["l", "r"]:
		var neu := false
		if not is_equal_approx(_t[s], _t_ziel[s]) or absf(_t_v[s]) > .001:
			# leichte Kunststofftuer: schwingt an, bremst am Ende am Fangband, faellt zu und rastet ein
			var weg: float = _t_ziel[s] - _t[s]; var zu: bool = _t_ziel[s] <= 0.0; _t_v[s] = move_toward(_t_v[s], clampf(weg * (7.0 if not zu else 11.0), -2.6, 1.9), dt * 9.0); var alt: float = _t[s]; _t[s] = clampf(_t[s] + _t_v[s] * dt, 0.0, 1.0)
			if absf(_t_ziel[s] - _t[s]) < .004 and absf(_t_v[s]) < .25 or zu and _t[s] <= .02: _t[s] = _t_ziel[s]; _t_v[s] = 0.0; if zu and alt > 0.0: tuer_bewegt.emit(s, "zu")
			neu = true
		if not is_equal_approx(_f[s], _f_ziel[s]): _f[s] = move_toward(_f[s], _f_ziel[s], dt * 1.5); neu = true
		if neu: _tuer_setzen(s)
	if _wisch or _wisch_t > 0.0:                               # ein Wisch hin und her dauert 1,3 s
		_wisch_t += dt / 1.3; if _wisch_t >= 1.0: _wisch_t = fmod(_wisch_t, 1.0) if _wisch else 0.0
		_setze("wischer", Transform3D(Basis(Vector3.BACK, deg_to_rad(WISCH) * (.5 - .5 * cos(TAU * _wisch_t)))))
const WISCH := 100.0
func _setze(n: String, t: Transform3D) -> void: var k: Node3D = kn.get(n); if k: k.transform = (_ruhe[n] as Transform3D) * t
# ---------------------------------------------------------------- Anzeige
func anzeige(w: Dictionary) -> void:
	var m := mats.get("tacho") as ShaderMaterial; if m == null: return
	var voll := {tempo = 0, stufe = 1, akku = 1.0, rest = 75, km = int(km), minute = 860, leistung = 0.0}; voll.merge(_zeigt, true); voll.merge(w, true)
	for k: String in voll:
		if _zeigt.has(k) and _zeigt[k] == voll[k]: continue
		m.set_shader_parameter("zahl" if k == "tempo" else k, voll[k])
	_zeigt = voll
func _anzeige_lesen(st: Variant, dt: float) -> void:
	_seit += dt; if _seit < .1: return
	_seit = 0.0; var v: float = absf(st.speed) if st.get("speed") != null else 0.0; var akku: Variant = st.get("akku"); var a := clampf(float(akku), 0.0, 1.0) if akku != null else 1.0; var gang: Variant = st.get("gear"); var ruck: Variant = st.get("rueckwaerts")
	var h := 14.3; if is_inside_tree(): var g := get_node_or_null("/root/Game"); if g and g.get("state") is Dictionary: h = float(g.state.get("hour", h))
	var stufe := 0 if ruck == true else (1 if gang != null and int(gang) == 0 else 2); var l: float = _gas - (_bremse * .8 if v > 1.0 else 0.0)
	anzeige({tempo = int(roundf(v * 3.6)), stufe = stufe, akku = snappedf(a, .01), rest = int(roundf(a * 75.0)), km = int(km), minute = int(h * 60.0) % 1440, leistung = snappedf(clampf(l, -1.0, 1.0), .02)})
# ---------------------------------------------------------------- jedes Bild
func update_state(st: Variant, dt: float) -> void:
	if st == null or model == null: return
	_blinker(dt); _klappen(dt); bau.uhr(dt); var hub: Variant = st.get("hub")
	if hub != null:
		for i in 4:
			var f: Node3D = kn.get("feder_" + RAD[i]); if f: f.position.y = (_ruhe["feder_" + RAD[i]] as Transform3D).origin.y + hub[i]
			if i < 2: _setze("steer_" + RAD[i], Transform3D(Basis(Vector3.UP, -(st.lenk_l if i == 0 else st.lenk_r))))
			_setze("wheel_" + RAD[i], Transform3D(Basis(Vector3.RIGHT, -st.dreh[i])))
		_setze("lenkrad", Transform3D(Basis(Vector3.BACK, -st.lenkrad))); _setze("handbremse", Transform3D(Basis(Vector3.RIGHT, .42 * st.handbremse)))
		var d: float = st.dreh[2]; var w := absf(d - _dreh_alt); if w < 3.0: km += w * .268 * .001
		_dreh_alt = d
	var g: Variant = st.get("throttle"); var b: Variant = st.get("brake_f"); var z := 1.0 - exp(-dt * 18.0); _gas = lerpf(_gas, float(g) if g != null else 0.0, z); _bremse = lerpf(_bremse, float(b) if b != null else 0.0, z)
	_setze("pedal_gas", Transform3D(Basis(Vector3.RIGHT, deg_to_rad(PEDAL) * _gas))); _setze("pedal_bremse", Transform3D(Basis(Vector3.RIGHT, deg_to_rad(PEDAL * .8) * _bremse)))
	_licht_setzen(1.0 if st.get("headlight") == true else 0.0, 1.0 if st.get("brake_light") == true else 0.0); _anzeige_lesen(st, dt)
# ---------------------------------------------------------------- Notbild ohne Modell
func _ersatz() -> Node3D:
	var w := Node3D.new(); var kasten := func(g: Vector3, o: Vector3, f: String) -> void: var x := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; var m := StandardMaterial3D.new(); m.albedo_color = Color(f); m.roughness = .5; b.material = m; x.mesh = b; x.position = o; w.add_child(x)
	kasten.call(Vector3(1.38, .60, 2.38), Vector3(0, .55, 0), "#a6a8b0"); kasten.call(Vector3(1.16, .62, 1.55), Vector3(0, 1.12, .14), "#1c2327")
	for i in 4:
		var f := Node3D.new(); f.name = "feder_" + RAD[i]; f.position = Vector3(-.605 if i % 2 == 0 else .605, .268, -.864 if i < 2 else .864); w.add_child(f); var e := f
		if i < 2: var s := Node3D.new(); s.name = "steer_" + RAD[i]; f.add_child(s); e = s
		var r := Node3D.new(); r.name = "wheel_" + RAD[i]; e.add_child(r); var x := MeshInstance3D.new(); var z := CylinderMesh.new(); z.top_radius = .268; z.bottom_radius = .268; z.height = .155; var m := StandardMaterial3D.new(); m.albedo_color = Color("#101012"); z.material = m; x.mesh = z; x.rotation.z = PI * .5; r.add_child(x)
	return w
