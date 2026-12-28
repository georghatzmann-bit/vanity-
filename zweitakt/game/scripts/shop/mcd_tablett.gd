extends Node3D
## TABLETT MIT ESSEN, alles eigene Formen (blender/mcd_essen.py baut assets/models/mcd/essen.bin). Ursprung = Tablettmitte unten, vorne = +Z zum Esser, 0,42 x 0,31 m.
##   static baue(sachen: Array) -> Node3D            sachen = Liste von nr aus data/mcd_karte.json (nr + 100 = grosses Getraenk), Menues duerfen drin sein
##   dinge() -> [{i, nr, name, art, griff, knoten, stufen}]     knoten = was in die Hand kommt. griff "zwei" (hand_l, hand_r) | "eine" (hand_r) | "happen" (happen(i)) | "tunken" (Dip)
##   stufe(i) wie viele Bissen noch da sind (0 = aufgegessen) · weniger(i) -> bool ein Bissen · leer() · stufen_liste()/setze_stufen(a) = schon GEGESSENE Bissen je Ding, genau wie netz.bestellungen().stufen · oeffne(i) Schachtel auf, Papier weg
##   happen(i) -> Node3D kleines Teil fuer die Finger, Knoten "mund" (+Z zum Gesicht)
##   Knoten "griff_l"/"griff_r" am Tablettrand. Alle Griffe: Ursprung Handflaeche, +X vom Handgelenk zu den Fingerspitzen, +Y vom Zeigefinger zum kleinen Finger
##   static vor(sachen) -> bool Netze in Haeppchen vorladen
##   static nummer(n) Tischaufsteller, Schrift nach +Z, Knoten "griff" · static bon(d) · static karte() · static tuete(sachen := [])
const ORT := "res://assets/models/mcd/"
const Karte := preload("res://scripts/shop/mcd_karte.gd")
const HAPPEN := {schuette_pommes_m = "griff_pommes", schuette_pommes_l = "griff_pommes", tuete_pommes_s = "griff_pommes", becher_eis = "griff_eis", schale_salat = "griff_salat"}
const INNEN := Vector2(.386, .272)      ## Stellflaeche
static var _plan := {}; static var _netze := {}; static var _stoffe := {}; static var _datei: PackedByteArray
var _platte: Node3D                      ## das leere Tablett selbst
var _l: Array = []                       ## je Ding {i, nr, d (Plan), rest, voll, auf, knoten, wurzel, netze [{k, t}]}

# ================================================================ Netze und Stoffe
static func plan() -> Dictionary:
	if _plan.is_empty(): _plan = JSON.parse_string(FileAccess.get_file_as_string(ORT + "essen.json"))
	return _plan
static func gibt(nr: int) -> bool: return (plan().dinge as Dictionary).has(str(nr))
static func netz(name_: String) -> ArrayMesh:
	if _netze.has(name_): return _netze[name_]
	var m := ArrayMesh.new(); _netze[name_] = m
	if not (plan().netze as Dictionary).has(name_): return m
	var f := FileAccess.open(ORT + "essen.bin", FileAccess.READ)
	for s: Array in plan().netze[name_]:
		f.seek(int(s[3])); var n := int(s[1]); var k := int(s[2]); var b := f.get_buffer(int(s[4])).decompress(n * 48 + k * 4, FileAccess.COMPRESSION_DEFLATE); if b.size() != n * 48 + k * 4: continue
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = b.slice(0, n * 12).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = b.slice(n * 12, n * 24).to_vector3_array(); a[Mesh.ARRAY_TEX_UV] = b.slice(n * 24, n * 32).to_vector2_array(); a[Mesh.ARRAY_COLOR] = b.slice(n * 32, n * 48).to_color_array(); a[Mesh.ARRAY_INDEX] = b.slice(n * 48).to_int32_array()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); m.surface_set_material(m.get_surface_count() - 1, stoff(str(s[0])))
	return m
## Vorladen in Haeppchen, damit beim Abstellen nichts ruckelt: je Aufruf ein Netz, true = alles da. mcd_netz.gd ruft das, sobald bezahlt ist
static func vor(sachen: Array) -> bool:
	for n: String in ["tablett", "einlage", "serviette", "nummer"]: if not _netze.has(n): netz(n); return false
	for nr: int in Karte.flach(sachen):
		var d: Dictionary = plan().dinge.get(str(nr), {}); var g: String = HAPPEN.get(Karte.form(nr), ""); if g != "" and not _netze.has(g): netz(g); return false
		for l: String in ["dabei", "pack", "teile"]:
			for t: Dictionary in d.get(l, []):
				for s in (range(int(t.von), mini(int(t.bis), Karte.stufen(nr) + 1)) if "#" in str(t.m) else [0]):
					var n: String = str(t.m).replace("#", str(s)); if not _netze.has(n): netz(n); return false
	return true
const STOFF := {   # rauh, Glanz, Koernung
	kruste = [.42, .5, "fein"], krume = [.95, .2, "krume"], kern = [.45, .4, ""], fleisch = [.44, .55, "grob"], panade = [.60, .45, "grob"], faser = [.75, .3, "fein"], kaese = [.34, .5, ""], salat = [.36, .5, "fein"], tomate = [.16, .6, ""], gemuese = [.22, .5, ""], sosse = [.14, .6, ""], speck = [.30, .6, "fein"], pommes = [.48, .45, "fein"], teig = [.78, .3, "fein"],
	kaffee = [.12, .5, ""], eis = [.55, .3, "fein"], broesel = [.5, .4, ""], karton = [.78, .3, "fein"], zucker = [.85, .3, "grob"], tablett = [.50, .4, "fein"], druck = [.58, .4, ""], papier = [.85, .3, ""], trank = [.06, .5, ""], wasser = [.03, .5, ""]}
static func stoff(n: String) -> Material:
	if _stoffe.has(n): return _stoffe[n]
	if n == "glas": var g := ShaderMaterial.new(); g.shader = load("res://shaders/mcd_klar.gdshader"); g.render_priority = 2; _stoffe[n] = g; return g
	var w: Array = STOFF.get(n, [.6, .4, ""]); var m := StandardMaterial3D.new(); _stoffe[n] = m; m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = w[0]; m.metallic_specular = w[1]
	match n:
		"druck": m.albedo_texture = _bild("druck.png"); m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		"papier": m.albedo_texture = _bild("papier.png")
		"wasser": m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(.62, .82, .92, .16); m.render_priority = 1
		_: if w[2] != "": m.albedo_texture = _bild("koern_%s.png" % w[2]); m.albedo_color = Color(1.25, 1.25, 1.25)
	return m
static func _bild(n: String) -> Texture2D: return load(ORT + n) if ResourceLoader.exists(ORT + n) else null
static func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
static func _x(t: Dictionary) -> Transform3D: var d := _v(t.d) * (PI / 180.0); return Transform3D(Basis(Vector3.UP, d.y) * Basis(Vector3.BACK, d.z) * Basis(Vector3.RIGHT, d.x) * float(t.get("s", 1.0)), _v(t.p))
static func _punkt(a: Array, n: String) -> Node3D: var k := Node3D.new(); k.name = n; var x := _v(a[1]).normalized(); var y := _v(a[2]).normalized(); k.transform = Transform3D(Basis(x, y, x.cross(y)), _v(a[0])); return k
static func _teil(n: String, x := Transform3D(), weit := 16.0) -> MeshInstance3D: var k := MeshInstance3D.new(); k.mesh = netz(n); k.transform = x; k.visibility_range_end = weit; k.visibility_range_end_margin = 1.0; return k

# ================================================================ Aufbau
static func baue(sachen: Array) -> Node3D:
	var t: Node3D = (load("res://scripts/shop/mcd_tablett.gd") as GDScript).new(); t._bau(sachen); return t
func _bau(sachen: Array) -> void:
	name = "tablett"; _platte = _teil("tablett", Transform3D(), 40.0); add_child(_platte); add_child(_teil("einlage", Transform3D(), 30.0))
	for g: float in [-1.0, 1.0]: var x := Vector3(-g * .55, -.10, -.83).normalized(); add_child(_punkt([[g * .207, .008, .010], [x.x, x.y, x.z], [-g * .20, -.97, .13]], "griff_r" if g > 0 else "griff_l"))
	var i := 0; var nrn := Karte.flach(sachen).filter(func(n: int) -> bool: return gibt(n)); var lage := _ordne(nrn)
	for nr: int in nrn: _stell(i, nr, lage[i]); i += 1
	var frei := _such(_belegt, Vector2(.100, .100), Vector2(-.12, .08)); var s := _teil("serviette", Transform3D(Basis(Vector3.UP, .16), Vector3(frei.x, .0045, frei.y) if frei.x < 9.0 else Vector3(-.12, .0040, .075))); add_child(s)
func _stell(i: int, nr: int, o: Dictionary) -> void:
	var d: Dictionary = plan().dinge[str(nr)]; var w := Node3D.new(); w.name = "ding%d" % i; w.transform = Transform3D(Basis(Vector3.UP, o.dreh), Vector3(o.ort.x, .0045 + o.hoch, o.ort.y)); add_child(w); var k := Node3D.new(); k.name = "hand"; w.add_child(k)
	var z := {i = i, nr = nr, d = d, voll = Karte.stufen(nr), rest = Karte.stufen(nr), auf = false, knoten = k, wurzel = w, netze = [], kipp = o.kipp}; _l.append(z)
	for g: Array in [[d.get("dabei", []), k], [d.get("pack", []), w], [d.get("teile", []), k]]:
		for t: Dictionary in g[0]:
			var x := _x(t)
			if t.get("g") == "auf" and o.kipp != 0.0 and str(t.m).ends_with("_d"): x.basis = Basis(Vector3.RIGHT, deg_to_rad(o.kipp))
			var m := MeshInstance3D.new(); m.transform = x; m.visibility_range_end = 14.0; m.visibility_range_end_margin = 1.0; (g[1] as Node3D).add_child(m); z.netze.append({k = m, t = t, stand = -1})
	for n: String in ["hand_l", "hand_r", "mund"]:
		if d.has(n): k.add_child(_mund(d[n]) if n == "mund" else _punkt(d[n], n))
	if d.griff == "happen":          # hierhin greifen die Finger
		if d.has("hand_r"): k.get_node("hand_r").free()
		k.add_child(_punkt([[0, float(d.h) * .85, 0], [0, -1, -.2], [1, 0, 0]], "hand_r"))
	_zeig(z)
## "mund": in der Datei steht rechts und unten, der Knoten schaut mit +Z zum Gesicht
static func _mund(a: Array) -> Node3D: var k := Node3D.new(); k.name = "mund"; var x := _v(a[1]).normalized(); var u := -_v(a[2]).normalized(); k.transform = Transform3D(Basis(x, u, x.cross(u)), _v(a[0])); return k
func _zeig(z: Dictionary) -> void:
	var s: int = z.voll - z.rest
	for e: Dictionary in z.netze:
		var t: Dictionary = e.t; var an: bool = int(t.von) <= s and s < int(t.bis) and t.get("g", "") != ("zu" if z.auf else "auf") and not (z.rest <= 0 and z.voll > 0 and z.d.griff == "zwei" and not str(t.m).contains("huelle")); var k: MeshInstance3D = e.k; k.visible = an
		if not an: continue
		var n: String = str(t.m).replace("#", str(s))
		if str(e.stand) != n: e.stand = n; k.mesh = netz(n)

# ---------------------------------------------------------------- Ordnung: Hohes nach hinten rechts, Flaches nach vorn, nichts steht ineinander
var _belegt: Array[Rect2] = []
func _such(belegt: Array[Rect2], g: Vector2, wunsch: Vector2, luft := .003, hinten := 0.0) -> Vector2:
	var best := Vector2(99, 99); var b := 1e9; var r := (INNEN - g) * .5; if r.x < 0.0 or r.y < 0.0: return best
	var nx := maxi(1, int(r.x * 2.0 / .008)); var ny := maxi(1, int(r.y * 2.0 / .008))
	for ix in nx + 1:
		for iy in ny + 1:
			var p := Vector2(-r.x + 2.0 * r.x * ix / nx, -r.y + 2.0 * r.y * iy / ny); var k := p.distance_squared_to(wunsch); if k >= b: continue
			var q := Rect2(p - g * .5 - Vector2(luft, luft + hinten), g + Vector2(luft, luft) * 2.0 + Vector2(0, hinten)); var ok := true
			for a in belegt:
				if a.intersects(q): ok = false; break
			if ok: b = k; best = p
	return best
func _ordne(nrn: Array) -> Array:
	var o := []; o.resize(nrn.size()); var reihe := range(nrn.size()); var ding := func(i: int) -> Dictionary: return plan().dinge[str(nrn[i])]
	var hoch := func(i: int) -> bool: return float(ding.call(i).h) > .085 and float(ding.call(i).b) < .11
	reihe.sort_custom(func(a: int, b: int) -> bool: var ga := float(ding.call(a).b) * float(ding.call(a).t); var gb := float(ding.call(b).b) * float(ding.call(b).t); return ga > gb if ga != gb else a < b)
	_belegt.clear(); var vorn := 0; var hinten := 0; var eng := nrn.size() > 4
	for i: int in reihe:
		var d: Dictionary = ding.call(i); var g := Vector2(d.b, d.t); var dreh := 0.0; var klappe: bool = (d.get("pack", []) as Array).any(func(t: Dictionary) -> bool: return str(t.m).ends_with("_d")); var ziel: Vector2
		if d.griff == "tunken": ziel = Vector2(-.02, .11)
		elif hoch.call(i): ziel = Vector2(.15 - hinten * .10, -.09); hinten += 1
		else: ziel = [Vector2(-.09, .035), Vector2(.10, .06), Vector2(-.10, -.07)][mini(vorn, 2)]; vorn += 1
		var p := _such(_belegt, g, ziel, .004, .030 if klappe and not eng else 0.0)
		if p.x > 9.0: p = _such(_belegt, g, ziel, .001)
		if p.x > 9.0:
			p = _such(_belegt, Vector2(g.y, g.x), ziel, .001)
			if p.x < 9.0: dreh = PI * .5; g = Vector2(g.y, g.x)
		var auf := 0.0
		if p.x > 9.0:          # voll: obendrauf auf die groesste flache Schachtel
			p = Vector2(-.05, 0); var am := -1
			for j: int in reihe:
				if o[j] != null and float(ding.call(j).h) < .09 and o[j].hoch == 0.0: am = j; break
			if am >= 0: p = o[am].ort; auf = float(ding.call(am).h) + .012; o[am].drauf = true
		else: _belegt.append(Rect2(p - g * .5, g))
		o[i] = {ort = p, dreh = dreh + (sin(float(nrn[i]) * 12.9 + i * 4.1) * .055 if d.griff != "tunken" else sin(i * 7.0) * .25), hoch = auf, kipp = 0.0, klappe = klappe, g = g}
	for i in o.size():          # steht direkt dahinter etwas, geht der Deckel nur steil auf
		var a: Dictionary = o[i]; if not a.klappe: continue
		var r := Rect2(a.ort - Vector2(a.g.x * .5, a.g.y * .5 + .045), Vector2(a.g.x, .045))
		for b in _belegt:
			if b.intersects(r): a.kipp = -84.0
	return o

# ================================================================ Essen
func dinge() -> Array: return _l.map(func(z: Dictionary) -> Dictionary: return {i = z.i, nr = z.nr, name = Karte.name_(z.nr), art = Karte.form(z.nr), griff = z.d.griff, knoten = z.knoten, stufen = z.voll})
func stufe(i: int) -> int: return int(_l[i].rest) if i >= 0 and i < _l.size() else 0
## Das gewaehlte Ding hebt sich 1,5 cm vom Tablett und senkt sich nach 1,6 s wieder. -1 = alles hinlegen
func hebe(i: int) -> void:
	for z: Dictionary in _l:
		var w: Node3D = z.wurzel; if not z.has("unten"): z.unten = w.position.y
		if z.has("tw") and z.tw != null: (z.tw as Tween).kill()
		if not is_inside_tree(): w.position.y = z.unten; continue
		if z.i != i and absf(w.position.y - float(z.unten)) < .0002: z.tw = null; continue
		var tw := w.create_tween().set_trans(Tween.TRANS_SINE); z.tw = tw; if z.i == i: tw.tween_property(w, "position:y", float(z.unten) + .015, .12); tw.tween_interval(1.5)
		tw.tween_property(w, "position:y", float(z.unten), .16)
func leer() -> bool: return _l.all(func(z: Dictionary) -> bool: return z.rest <= 0)
func stufen_liste() -> Array: return _l.map(func(z: Dictionary) -> int: return z.voll - z.rest)
func setze_stufen(a: Array) -> void:
	for i in mini(a.size(), _l.size()):
		var z: Dictionary = _l[i]; var n: int = z.voll - clampi(int(a[i]), 0, z.voll)
		if n == z.rest: continue
		z.rest = n; z.auf = z.auf or n < z.voll; _zeig(z)
		if n < z.voll and z.d.griff == "happen": _dips_auf()
## In die Klappe gekippt: auf dem Tablett liegt nichts mehr, auch kein leerer Becher und kein Papier
func ausgekippt() -> void:
	for k: Node in get_children(): if k is Node3D and k != _platte: k.visible = false
func oeffne(i: int) -> void: if i >= 0 and i < _l.size() and not _l[i].auf: _l[i].auf = true; _zeig(_l[i])
func oeffne_alles() -> void: for i in _l.size(): oeffne(i)
func _dips_auf() -> void:
	for z: Dictionary in _l:
		if z.d.griff == "tunken" and not z.auf: oeffne(z.i)
func weniger(i: int) -> bool:
	if stufe(i) <= 0: return false
	var z: Dictionary = _l[i]; z.auf = true; z.rest -= 1; _zeig(z); if z.d.griff == "happen": _dips_auf()
	return true
func happen(i: int) -> Node3D:
	if i < 0 or i >= _l.size(): return null
	var z: Dictionary = _l[i]; oeffne(i); var n: String = HAPPEN.get(Karte.form(z.nr), ""); if int(z.nr) == 37: n = "griff_locke"
	var o := Node3D.new(); var x := Transform3D()
	if n == "":          # Nugget, Fluegel, Kugel: das Stueck, das als naechstes fehlt
		var s: int = z.voll - z.rest + 1
		for e: Dictionary in z.netze:
			if int(e.t.bis) == s and (e.k as MeshInstance3D).visible: n = str(e.t.m); break
		if n == "": n = "nug_0"
		var a := netz(n).get_aabb(); x = Transform3D(Basis(Vector3.UP, PI * .5) if a.size.x > a.size.z * 1.3 else Basis(), Vector3.ZERO); x.origin = -(x.basis * a.get_center()) + Vector3(0, 0, maxf(a.size.x, a.size.z) * .30)
	o.add_child(_teil(n, x)); var m := Node3D.new(); m.name = "mund"; m.position = Vector3(0, 0, .03); o.add_child(m); return o

# ================================================================ Einzelne Dinge
static func nummer(n: int) -> Node3D:
	var k := Node3D.new(); k.name = "nummer%d" % n; k.add_child(_teil("nummer", Transform3D(), 30.0)); var l := Label3D.new(); l.text = str(n); l.font = load("res://assets/ui/fonts/blinker_600.ttf"); l.font_size = 150; l.pixel_size = .00034; l.modulate = Color("2b2723"); l.outline_size = 0; l.shaded = true; l.double_sided = false; l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS; l.visibility_range_end = 14.0
	var nn := Vector3(0, .22, .975).normalized(); l.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.RIGHT.cross(-nn).normalized(), nn), Vector3(0, .128, .0062) + nn * .0006); k.add_child(l)
	k.add_child(_punkt([[.046, .105, -.012], [-.35, .15, -.92], [-.1, -1, 0]], "griff")); return k
static func bon(d := {}) -> Node3D:
	var k := Node3D.new(); k.name = "bon"; k.add_child(_teil("bon")); var z := PackedStringArray(["McDonald's Heimsheim", ""]); for nr: int in d.get("sachen", []): z.append("1  %s   %s" % [Karte.name_(nr), Karte.euro(int(d.get("preise", {}).get(nr, Karte.sache(nr).ct)))])
	z.append(""); z.append("Summe  %s" % Karte.euro(int(d.get("ct", 0)))); if d.has("nummer"): z.append("Tisch  %d" % int(d.nummer))
	var l := Label3D.new(); l.text = "\n".join(z); l.font = load("res://assets/ui/fonts/blinker_400.ttf"); l.font_size = 40; l.pixel_size = .0001; l.modulate = Color("2b2723"); l.outline_size = 0; l.shaded = true; l.vertical_alignment = VERTICAL_ALIGNMENT_TOP; l.transform = Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, .0014, -.066)); k.add_child(l); return k
static func karte() -> Node3D: var k := Node3D.new(); k.name = "karte"; k.add_child(_teil("karte")); return k
static func tuete(_sachen := []) -> Node3D: var k := Node3D.new(); k.name = "tuete"; k.add_child(_teil("tuete", Transform3D(), 30.0)); k.add_child(_punkt([[0, .335, 0], [.1, -.3, -.95], [1, 0, 0]], "griff")); return k
