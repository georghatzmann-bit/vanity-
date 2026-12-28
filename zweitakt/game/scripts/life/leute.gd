extends RefCounted
## Netze, Farben und Bewegungen der Fussgaenger (assets/models/leute, gebaut von blender/passanten.py). Auch fuer Kunden, Zuschauer usw.
##   da() · namen() · person(name) -> {m0, m1 (Netze), clips, hoehe, frau} · bringe(name, eltern) -> Figur (Node3D)
##   Figur: clip("gehen", uebergang) · weiter(dt, tempo) · stoff(Color) · sieh(Winkel) dreht den Kopf (nur Menschen) · groesse, eile = kleine Unterschiede
##   GAESTE (Schnellrestaurant, scripts/shop/mcd_gaeste.gd): gaeste() · bringe_gast(name, eltern) -> Gast: dieselben Leute mit Fingern, Mund und Lidern, dazu die Bewegungen
##   sitzen_ruhe, sitzen_essen(_nimm, _halt), sitzen_pommes, sitzen_trinken, sitzen_reden(2), sitzen_lachen, sitzen_nicken, sitzen_handy(_nimm), setzen, aufstehen, ranruecken, tippen, gehen_tablett, stehen_tablett, tablett_nimm, tablett_weg (gebaut von blender/gaeste.py)
const Faeden := preload("res://scripts/core/faeden.gd")
const ORT := "res://assets/models/leute/"
static var _js := {}                           ## Name -> Angaben (Menschen und Tiere)
static var _menschen: Array = []
static var _bis: Array = []
static var _fertig := {}
static var _einfach := false                   ## niedrig: auch aus der Naehe ohne Falten und Streuung (leute_fern)
## Kleiderfarben (linear, mal hellem Stoff): gedeckt wie im Ort, selten kraeftig. Je Person [Oberteil], [Hose]; fehlt sie, bleibt die Farbe aus dem Bild
const OB := {grau = Color(.36, .37, .385), dunkel = Color(.075, .08, .09), marine = Color(.055, .085, .16), oliv = Color(.17, .185, .10), wein = Color(.24, .05, .06), sand = Color(.50, .39, .26), creme = Color(.80, .74, .63), petrol = Color(.055, .16, .185), wald = Color(.065, .14, .09), rost = Color(.40, .15, .065), hellblau = Color(.28, .40, .58), braun = Color(.20, .12, .07), rosa = Color(.58, .33, .32), rot = Color(.42, .055, .05), senf = Color(.50, .30, .06)}
const FARBEN := {
	jeans = [["rot", "marine", "wald", "grau", "braun"], [1, 2, 3]], pulli = [["grau", "dunkel", "marine", "oliv", "wein", "creme"], [1, 2, 3, 4]], opa = [["sand", "marine", "oliv", "braun"], ["sand", "dunkel", "grau", "braun"]], shirt = [["creme", "grau", "dunkel", "hellblau", "oliv"], [1, 2, 3]],
	studentin = [["creme", "rosa", "grau", "senf", "petrol", "wein"], [0, 1, 2]], oma = [["petrol", "wein", "sand", "marine", "braun"], ["dunkel", "grau", "marine"]], laeuferin = [["petrol", "rosa", "hellblau", "dunkel"], ["dunkel", "marine"]], kundin = [["sand", "senf", "marine", "oliv", "dunkel"], [1, 2, 3, 4]],
	handwerker = [["grau", "marine", "wald"], ["grau", "marine", "wald"]], stepp = [["marine", "dunkel", "oliv", "rost"], ["sand", "dunkel", "braun", "grau"]], cargo = [["grau", "rost", "creme", "petrol"], ["oliv", "sand", "dunkel"]], bomber = [["dunkel", "oliv", "marine"], [3, 4]], wanderin = [["petrol", "wein", "hellblau", "rost"], ["grau", "braun", "dunkel"]], mutter = [["wein", "marine", "sand", "dunkel", "wald"], [1, 2, 3]], dicker = [["marine", "grau", "dunkel", "rot", "creme"], [1, 2, 0]]}
const JEANS := [Color(.92, .90, .85), Color(.68, .69, .70), Color(.44, .46, .51), Color(.26, .28, .34), Color(.15, .15, .16)]
## Aufloesung der Leute umstellen (Grafikstufe): wirkt sofort auf alle
static func guete(stufe: String) -> void:
	var e := stufe == "niedrig"
	if e == _einfach: return
	_einfach = e
	for n: String in _fertig: if int(_fertig[n].get("stufen", 0)) > 2: for k in int(_fertig[n].stufen) - 1: for j in (_fertig[n]["m%d" % k] as ArrayMesh).get_surface_count(): (_fertig[n]["m%d" % k] as ArrayMesh).surface_set_material(j, _fertig[n].mat[j + (2 if e else 0)])

static func einfach() -> bool: return _einfach
## Wer am Steuer sitzen kann. Schwere Wagen fahren Leute in Arbeitskleidung
static func fahrer(wagen: String) -> Array:
	_lies()
	if _am_steuer.is_empty(): _am_steuer = {alle = _menschen.filter(func(n: String) -> bool: return n != "laeuferin"), arbeit = _menschen.filter(func(n: String) -> bool: return n in ["handwerker", "latzhose", "dicker", "stepp", "jeans", "cargo"])}
	return _am_steuer.arbeit if wagen in ["zugmaschine", "bus", "traktor", "transporter"] else _am_steuer.alle
static var _am_steuer := {}

static func _lies() -> void:
	if not _js.is_empty(): return
	for q: String in ["leute", "tiere"]:
		if not FileAccess.file_exists(ORT + q + ".json") or not FileAccess.file_exists(ORT + q + ".bin"): continue
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORT + q + ".json")).leute; _bis.append(FileAccess.get_file_as_bytes(ORT + q + ".bin"))
		for n: String in j: j[n].b = _bis.size() - 1; _js[n] = j[n]
		if q == "leute": _menschen = j.keys()
static func da() -> bool: _lies(); return not _menschen.is_empty()
static func hat(n: String) -> bool: _lies(); return _js.has(n)
static func namen() -> Array: _lies(); return _menschen
static func tiere() -> Array: _lies(); return _js.keys().filter(func(n: String) -> bool: return not n in _menschen)
static func person(n: String) -> Dictionary:
	if _fertig.has(n): return _fertig[n]
	_lies()
	if not _js.has(n): return {}
	var d: Dictionary = _js[n]; var _bi: PackedByteArray = _bis[int(d.b)]; if d.has("ab"): _bi = _bi.slice(int(d.ab[0]), int(d.ab[0]) + int(d.ab[1])).decompress(int(d.roh), FileAccess.COMPRESSION_DEFLATE)          # Leute: je Person ein gepacktes Stueck
	var o := {hoehe = float(d.hoehe), frau = bool(d.frau), clips = d.clips}
	var kb: Array = d.bild; var roh := _bi.slice(int(kb[0]), int(kb[0]) + int(kb[1]) * 2)
	var im := Image.create_from_data(int(kb[2]), roh.size() / (int(kb[2]) * 8), false, Image.FORMAT_RGBAH, roh); var kt := ImageTexture.create_from_image(im); var tx: Texture2D = load(ORT + n + ".png"); var rt: Texture2D = load(ORT + n + "_r.png") if n in _menschen else null; var mat: Array = []; o.stufen = d.stufen.size()
	for s: String in ["leute", "leute_haar", "leute_fern", "leute_haar_fern"]:
		var m := ShaderMaterial.new(); m.shader = load("res://shaders/" + s + ".gdshader"); m.set_shader_parameter("knochen", kt); m.set_shader_parameter("farbe", tx); mat.append(m)
		if rt: m.set_shader_parameter("zone" if s == "leute_fern" else "relief", rt)
	o.mat = mat
	for k: int in o.stufen:
		var s: Dictionary = d.stufen[k]; var am := ArrayMesh.new(); var fern := rt == null or _einfach or k == int(o.stufen) - 1
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _bi.slice(int(s.p[0]), int(s.p[0]) + int(s.p[1]) * 4).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = _bi.slice(int(s.n[0]), int(s.n[0]) + int(s.n[1]) * 4).to_vector3_array(); a[Mesh.ARRAY_TEX_UV] = _bi.slice(int(s.uv[0]), int(s.uv[0]) + int(s.uv[1]) * 4).to_vector2_array()
		a[Mesh.ARRAY_CUSTOM0] = _bi.slice(int(s.kn[0]), int(s.kn[0]) + int(s.kn[1])); a[Mesh.ARRAY_CUSTOM1] = _bi.slice(int(s.gw[0]), int(s.gw[0]) + int(s.gw[1]))
		for j in 2:
			var ix := _bi.slice(int(s["i%d" % j][0]), int(s["i%d" % j][0]) + int(s["i%d" % j][1]) * 4).to_int32_array()
			if ix.is_empty(): continue
			a[Mesh.ARRAY_INDEX] = ix
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)); am.surface_set_material(am.get_surface_count() - 1, mat[j + (2 if fern else 0)])
		if k == 0 and n in _menschen: var hals := _hals(a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_CUSTOM0], a[Mesh.ARRAY_CUSTOM1]); for m: ShaderMaterial in mat: m.set_shader_parameter("hals", hals)
		am.custom_aabb = AABB(Vector3(-1.1, -.4, -1.1), Vector3(2.2, 2.9, 2.2)); o["m%d" % k] = am
	_fertig[n] = o; return o
## Mitte des Halses in Ruhehaltung (Knochen 4): darum dreht sich der Kopf. w = 1 schaltet das Drehen ein
static func _hals(pv: PackedVector3Array, kn: PackedByteArray, gw: PackedByteArray) -> Vector4:
	var s := Vector3.ZERO; var g := 0.0
	for i in pv.size(): if kn[i * 4] == 4 and gw[i * 4] > 150: s += pv[i]; g += 1.0
	if g < 3.0: return Vector4.ZERO
	s /= g; return Vector4(s.x, s.y, s.z, 1.0)
static func bringe(n: String, eltern: Node, nah := 26.0, fern := 190.0) -> Figur:
	var p := person(n)
	if p.is_empty(): return null
	var f := Figur.new(); f.art = n; f.p = p; eltern.add_child(f); f.bauen(nah, fern); return f

class Figur extends Node3D:
	var art := ""; var p := {}; var c := ""; var will := ""; var t := 0.0; var alt_z := 0.0; var misch := 0.0; var dauer := .25; var zufall := .5; var g0: MeshInstance3D; var g1: MeshInstance3D; var fertig := false      ## fertig = einmaliger Ablauf zu Ende
	var _alt := Vector4(-1, 0, 0, 0); var blick := 0.0; var groesse := 1.0; var eile := 1.0
	var g2: MeshInstance3D; var alle: Array[MeshInstance3D] = []
	func bauen(nah: float, fern: float) -> void:
		c = "stehen" if p.clips.has("stehen") else p.clips.keys()[-1]; will = c
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; zufall = randf(); t = randf(); var z := int(p.get("stufen", 2)); var ab: Array = [0.0, nah, fern] if z == 2 else [0.0, nah * .54, nah * 1.25, fern]
		for k in z: var g := MeshInstance3D.new(); g.mesh = p["m%d" % k]; g.visibility_range_begin = ab[k]; g.visibility_range_end = ab[k + 1]; g.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; add_child(g); alle.append(g)
		g0 = alle[0]; g1 = alle[1]; g2 = alle[2] if z > 2 else null
	func schatten(an: bool) -> void: for g: MeshInstance3D in alle: g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if an else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	## Bewegung von Hand stellen (0 bis 1), statt sie laufen zu lassen: die Haende am Lenkrad
	func stelle(wo: float) -> void: t = wo; misch = 0.0; _alt = Vector4(zeile(), zeile(), 0.0, zufall); setze("gang", _alt)
	func setze(n: String, w: Variant) -> void: for g: MeshInstance3D in alle: g.set_instance_shader_parameter(n, w)
	## Bewegung waehlen. "stehen" und "handy" gibt es in mehreren Arten: hier sucht sich jeder selbst eine aus (c = was wirklich laeuft, will = was verlangt wurde)
	func clip(n: String, ueber := .25) -> void:
		if n == will and not fertig: return
		will = n; _starte(_art(n), ueber)
	func _starte(n: String, ueber: float) -> void:
		alt_z = zeile(); misch = 1.0; dauer = maxf(ueber, .01); c = n; fertig = false; t = 0.0 if not p.clips[n].rund else randf() if n != "gehen" else 0.0
	func _art(n: String) -> String:
		if n == "stehen" and p.clips.has("stehen3"): return ["stehen", "stehen2", "stehen3"][randi() % 3]
		if n == "handy" and p.clips.has("telefon") and randf() < .3: return "telefon"
		return n
	func zeile() -> float: var k: Dictionary = p.clips[c]; return float(k.z) + clampf(t, 0.0, .9999) * float(k.n)
	## tempo in m/s fuer gehen/rennen (die Fuesse bleiben am Boden liegen); sonst laeuft die Bewegung mit fester Dauer (fps der Aufnahme, sonst 30 Bilder je Sekunde mal schnell)
	func weiter(dt: float, tempo := 0.0, schnell := 1.0) -> void:
		var k: Dictionary = p.clips[c]; var r: float
		if c in ["gehen", "rennen"] and float(k.weg) > 0.0: r = tempo / maxf(float(k.weg) * groesse, .2)
		elif k.has("fps"): r = float(k.fps) / float(k.n) * schnell * eile
		else: r = 30.0 / float(k.n) * (.55 if c in ["stehen", "handy"] else (.12 if c.begins_with("sitzen") else (.72 if c == "reden" else schnell))) * eile
		t += dt * r
		if k.rund:
			if t >= 1.0 and will == "stehen" and c != "gehen" and p.clips.has("stehen3") and randf() < .6: _starte(_art("stehen"), .9)          # nach einem Durchgang anders weiterstehen
			else: t = fposmod(t, 1.0)
		elif t >= 1.0: t = 1.0; fertig = true
		misch = maxf(0.0, misch - dt / dauer); var x := Vector4(zeile(), alt_z, misch * misch * (3.0 - 2.0 * misch), zufall)
		if x != _alt: _alt = x; setze("gang", x)
	func stoff(f: Color) -> void: setze("stoff", Vector3(f.r, f.g, f.b))
	## Zufaellige, gedeckte Kleidung und leicht andere Haarfarbe (dieselbe Zahl = dieselbe Kleidung)
	func anziehen(zahl: int) -> void:
		var r := RandomNumberGenerator.new(); r.seed = zahl * 7919 + art.hash(); var h := r.randf_range(.72, 1.28); setze("haarf", Vector3(h * r.randf_range(.95, 1.12), h, h * r.randf_range(.86, 1.02)))
		if not FARBEN.has(art): return
		var q: Array = FARBEN[art]; var u: Variant = q[1][r.randi() % q[1].size()]; var f: Color = OB[q[0][r.randi() % q[0].size()]]; var w: Color = JEANS[u] if u is int else OB[u]; var k := r.randf_range(.88, 1.10); stoff(f * k); setze("hose", Vector3(w.r, w.g, w.b) * r.randf_range(.9, 1.08))
	## Kopf (und etwas die Schultern) um die Hochachse drehen, Bogenmass, + = links
	func sieh(w: float) -> void:
		if absf(w - blick) < .004: return
		blick = w; setze("schau", w)

# ================================================================ Gaeste
const GORT := "res://assets/models/gaeste/"
static var _gjs := {}; static var _gfertig := {}
static func gaeste() -> Array:
	if _gjs.is_empty() and FileAccess.file_exists(GORT + "gaeste.json"): _gjs = JSON.parse_string(FileAccess.get_file_as_string(GORT + "gaeste.json")).leute
	return _gjs.keys()
static func gast(n: String) -> Dictionary:
	if _gfertig.has(n): return _gfertig[n]
	if not n in gaeste(): return {}
	if not (_gjob.get(n, []) as Array).is_empty(): _gast_holen(n); return _gfertig[n]
	_gfertig[n] = _gast_bau(n, _gjs[n]); return _gfertig[n]
## Alle Gaeste nebenher laden, damit beim Hereinkommen nichts ruckelt. true = alle da. Jedes Bild rufen
## Einer nach dem anderen, Bild und Shader holt der Hauptfaden: mit load() in elf Auftraegen zugleich warteten alle Arbeitsfaeden aufeinander und das Spiel blieb in der Physik stehen
static var _gjob := {}; static var _gsh := {}
static func _gshader(n: String) -> Shader:
	if not _gsh.has(n): _gsh[n] = load("res://shaders/" + n + ".gdshader")
	return _gsh[n]
static func gaeste_bereit() -> bool:
	_gshader("gast"); _gshader("gast_haar")
	for n: String in gaeste():
		if _gfertig.has(n): continue
		var bild := ORT + n + ".png"
		if not _gjob.has(n): _gjob[n] = []; ResourceLoader.load_threaded_request(bild); ResourceLoader.load_threaded_request(ORT + n + "_r.png"); return false
		if _gjob[n].is_empty():
			if ResourceLoader.load_threaded_get_status(bild) == ResourceLoader.THREAD_LOAD_IN_PROGRESS or ResourceLoader.load_threaded_get_status(ORT + n + "_r.png") == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
			var d: Dictionary = _gjs[n]; var fach := []; var tx: Texture2D = ResourceLoader.load_threaded_get(bild); var rt: Texture2D = ResourceLoader.load_threaded_get(ORT + n + "_r.png")
			_gjob[n] = [WorkerThreadPool.add_task(func() -> void: fach.append(_gast_bau(n, d, tx, rt)), false, "gast"), fach]; return false
		if not WorkerThreadPool.is_task_completed(_gjob[n][0]): return false
		_gast_holen(n)
	return true
static func _gast_holen(n: String) -> void:
	Faeden.warte(_gjob[n][0]); _gfertig[n] = _gjob[n][1][0] if not _gjob[n][1].is_empty() else {}; _gjob.erase(n)
static func _gast_bau(n: String, d: Dictionary, bild: Texture2D = null, relief: Texture2D = null) -> Dictionary:
	var f := FileAccess.open(GORT + "gaeste.bin", FileAccess.READ); if f == null: return {}
	f.seek(int(d.ab[0])); var b := f.get_buffer(int(d.ab[1])).decompress(int(d.roh), FileAccess.COMPRESSION_DEFLATE); var o := {hoehe = float(d.hoehe), frau = bool(d.frau), clips = d.clips, spur = {}}
	var teil := func(a: Array) -> PackedByteArray: return b.slice(int(a[0]), int(a[0]) + int(a[1]))
	var kt := ImageTexture.create_from_image(Image.create_from_data(int(d.bild[2]), int(d.bild[3]), false, Image.FORMAT_RGBAH, teil.call(d.bild))); var tx: Texture2D = bild if bild else load(ORT + n + ".png"); var rt: Texture2D = relief if relief else load(ORT + n + "_r.png"); var mat: Array = []
	for s: String in ["gast", "gast_haar"]: var m := ShaderMaterial.new(); m.shader = _gshader(s); m.set_shader_parameter("knochen", kt); m.set_shader_parameter("farbe", tx); m.set_shader_parameter("relief", rt); m.set_shader_parameter("hals", Vector4(d.hals[0], d.hals[1], d.hals[2], 1)); mat.append(m)
	for k in 2:
		var s: Dictionary = d.stufen[k]; var am := ArrayMesh.new()
		for j in 2:
			var ix: PackedByteArray = teil.call(s["i%d" % j]); if ix.is_empty(): continue
			var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = teil.call(s.p).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = teil.call(s.n).to_vector3_array(); a[Mesh.ARRAY_TEX_UV] = teil.call(s.uv).to_vector2_array(); a[Mesh.ARRAY_CUSTOM0] = teil.call(s.kn); a[Mesh.ARRAY_CUSTOM1] = teil.call(s.gw); a[Mesh.ARRAY_CUSTOM2] = teil.call(s.c2); a[Mesh.ARRAY_CUSTOM3] = teil.call(s.c3); a[Mesh.ARRAY_INDEX] = ix.to_int32_array()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)); am.surface_set_material(am.get_surface_count() - 1, mat[j])
		am.custom_aabb = AABB(Vector3(-.9, -.2, -1.1), Vector3(1.8, 2.3, 1.9)); o["m%d" % k] = am
	for c: String in d.spur:
		o.spur[c] = {}; for w: String in d.spur[c]: o.spur[c][w] = teil.call(d.spur[c][w]).to_float32_array()
	return o
static func bringe_gast(n: String, eltern: Node, nah := 7.0, fern := 45.0) -> Gast:
	var p := gast(n)
	if p.is_empty(): return null
	var f := Gast.new(); f.art = n; f.p = p; eltern.add_child(f); f.bauen(nah, fern); return f

## Gast: spiel(Bewegung, Uebergang, Tempo, rueckwaerts) · ding("burger", Knoten) = Sache, die er bewegt (folgt der Spur aus gaeste.bin, sonst bleibt sie liegen) · mund, lid, laechle 0..1 · nick rad
class Gast extends Figur:
	var dinge := {}; var mund := 0.0; var laechle := 0.0; var nick := 0.0; var takt := 1.0; var rueck := false; var _lid_t := 2.0; var _g_alt := Vector4.ZERO; var schau_jetzt := 0.0
	func spiel(n: String, ueber := .25, tempo := 1.0, rueckwaerts := false, ab := -1.0) -> void:
		alt_z = zeile(); misch = 1.0; dauer = maxf(ueber, .01); c = n; fertig = false; takt = tempo; rueck = rueckwaerts
		t = ab if ab >= 0.0 else (randf() if p.clips[n].rund and not n.begins_with("gehen") else (1.0 if rueckwaerts else 0.0))
	func weiter(dt: float, tempo := 0.0, _schnell := 1.0) -> void:
		var k: Dictionary = p.clips[c]; var r: float = tempo / maxf(float(k.weg) * groesse * eile, .2) if float(k.weg) > 0.0 else takt * eile / float(k.s)
		t += dt * (-r if rueck else r)
		if k.rund: t = fposmod(t, 1.0)
		elif t >= 1.0 or t <= 0.0 and rueck: t = clampf(t, 0.0, 1.0); fertig = true
		misch = maxf(0.0, misch - dt / dauer); var x := Vector4(zeile(), alt_z, misch * misch * (3.0 - 2.0 * misch), zufall)
		if x != _alt: _alt = x; setze("gang", x)
		_lid_t -= dt; if _lid_t < -.16: _lid_t = randf_range(1.6, 5.5)
		var g := Vector4(clampf(1.0 - absf(_lid_t + .08) / .08, 0.0, 1.0) if _lid_t < 0.0 else 0.0, mund, laechle, nick)
		if not g.is_equal_approx(_g_alt): _g_alt = g; setze("gesicht", g)
		if not dinge.is_empty(): _dinge()
	func _dinge() -> void:
		var s: Dictionary = p.spur.get(c, {})
		for w: String in dinge:
			if not s.has(w): continue
			(dinge[w] as Node3D).transform = lage(w)
	## Lage einer Sache in der laufenden Bewegung (im Raum der Figur)
	func lage(w: String) -> Transform3D:
		var a: PackedFloat32Array = p.spur[c][w]; var z := clampf(t, 0.0, .9999) * float(p.clips[c].n); var i := int(z) * 7; var q := z - floorf(z); var j := mini(i + 7, a.size() - 7)
		return Transform3D(Basis(Quaternion(a[i + 3], a[i + 4], a[i + 5], a[i + 6]).normalized().slerp(Quaternion(a[j + 3], a[j + 4], a[j + 5], a[j + 6]).normalized(), q)), Vector3(a[i], a[i + 1], a[i + 2]).lerp(Vector3(a[j], a[j + 1], a[j + 2]), q))
	func ding(w: String, k: Node3D) -> void:
		if k == null: dinge.erase(w); return
		if k.get_parent() != self: (k.reparent(self, false) if k.get_parent() else add_child(k))
		dinge[w] = k
