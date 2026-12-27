extends RefCounted
## Netze, Farben und Bewegungen der Fussgaenger (assets/models/leute, gebaut von blender/passanten.py). Auch fuer Kunden, Zuschauer usw.
##   da() · namen() · person(name) -> {m0, m1 (Netze), clips, hoehe, frau} · bringe(name, eltern) -> Figur (Node3D)
##   Figur: clip("gehen", uebergang) · weiter(dt, tempo) · stoff(Color) · sieh(Winkel) dreht den Kopf (nur Menschen) · groesse, eile = kleine Unterschiede
##   GAESTE (Schnellrestaurant, scripts/shop/mcd_gaeste.gd): gaeste() · bringe_gast(name, eltern) -> Gast: dieselben Leute mit Fingern, Mund und Lidern, dazu die Bewegungen
##   sitzen_ruhe, sitzen_essen(_nimm, _halt), sitzen_pommes, sitzen_trinken, sitzen_reden(2), sitzen_lachen, sitzen_nicken, sitzen_handy(_nimm), setzen, aufstehen, ranruecken, tippen, gehen_tablett, stehen_tablett, tablett_nimm, tablett_weg (gebaut von blender/gaeste.py)
const ORT := "res://assets/models/leute/"
static var _js := {}                           ## Name -> Angaben (Menschen und Tiere)
static var _menschen: Array = []
static var _bis: Array = []
static var _fertig := {}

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
	var d: Dictionary = _js[n]; var _bi: PackedByteArray = _bis[int(d.b)]; var o := {hoehe = float(d.hoehe), frau = bool(d.frau), clips = d.clips}
	var kb: Array = d.bild; var roh := _bi.slice(int(kb[0]), int(kb[0]) + int(kb[1]) * 2)
	if n in _menschen: o.clips = (d.clips as Dictionary).duplicate(); roh = _sitzen(o.clips, roh, int(kb[2]) * 8)
	var im := Image.create_from_data(int(kb[2]), roh.size() / (int(kb[2]) * 8), false, Image.FORMAT_RGBAH, roh); var kt := ImageTexture.create_from_image(im); var tx: Texture2D = load(ORT + n + ".png"); var mat: Array = []
	for s: String in ["leute", "leute_haar"]: var m := ShaderMaterial.new(); m.shader = load("res://shaders/" + s + ".gdshader"); m.set_shader_parameter("knochen", kt); m.set_shader_parameter("farbe", tx); mat.append(m)
	for k in 2:
		var s: Dictionary = d.stufen[k]; var p := _bi.slice(int(s.p[0]), int(s.p[0]) + int(s.p[1]) * 4).to_float32_array(); var q := _bi.slice(int(s.n[0]), int(s.n[0]) + int(s.n[1]) * 4).to_float32_array(); var u := _bi.slice(int(s.uv[0]), int(s.uv[0]) + int(s.uv[1]) * 4).to_float32_array(); var z := p.size() / 3; var pv := PackedVector3Array(); var nv := PackedVector3Array(); var uv := PackedVector2Array(); pv.resize(z); nv.resize(z); uv.resize(z)
		for i in z: pv[i] = Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2]); nv[i] = Vector3(q[i * 3], q[i * 3 + 1], q[i * 3 + 2]); uv[i] = Vector2(u[i * 2], u[i * 2 + 1])
		var am := ArrayMesh.new(); var c0 := _bi.slice(int(s.kn[0]), int(s.kn[0]) + int(s.kn[1])); var c1 := _bi.slice(int(s.gw[0]), int(s.gw[0]) + int(s.gw[1]))
		for j in 2:
			var ix := _bi.slice(int(s["i%d" % j][0]), int(s["i%d" % j][0]) + int(s["i%d" % j][1]) * 4).to_int32_array()
			if ix.is_empty(): continue
			var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = pv; a[Mesh.ARRAY_NORMAL] = nv; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_CUSTOM0] = c0; a[Mesh.ARRAY_CUSTOM1] = c1; a[Mesh.ARRAY_INDEX] = ix
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)); am.surface_set_material(am.get_surface_count() - 1, mat[j])
		if k == 0 and n in _menschen: var hals := _hals(pv, c0, c1); for m: ShaderMaterial in mat: m.set_shader_parameter("hals", hals)
		am.custom_aabb = AABB(Vector3(-1.1, -.4, -1.1), Vector3(2.2, 2.9, 2.2)); o["m%d" % k] = am
	_fertig[n] = o; return o
## SITZEN aus den vorhandenen Bewegungen rechnen (sitzen, sitzen_handy, sitzen_reden): Oberkoerper wie im Stehen, Oberschenkel nach vorn, Fuesse am Boden, Haende auf den Beinen
const LINKS := [14, 15, [15, 16, 17]]; const RECHTS := [18, 19, [19, 20, 21]]
static func _lage(b: PackedByteArray, o: int) -> Transform3D:
	var h := func(k: int) -> float: return b.decode_half(o + k * 2)
	return Transform3D(Vector3(h.call(0), h.call(4), h.call(8)), Vector3(h.call(1), h.call(5), h.call(9)), Vector3(h.call(2), h.call(6), h.call(10)), Vector3(h.call(3), h.call(7), h.call(11)))
## Wo sitzt das Gelenk zwischen zwei Knochen (Ruhehaltung)? Der Punkt, den beide in jedem Bild gleich bewegen
static func _gelenk(b: PackedByteArray, zeile: int, bilder: Array, a: int, c: int, nahe: Vector3) -> Vector3:
	var q := Basis.from_scale(Vector3.ONE * .002); var v := nahe * .002
	for i: int in bilder:
		var x := _lage(b, i * zeile + a * 24); var y := _lage(b, i * zeile + c * 24); var d := Basis(x.basis.x - y.basis.x, x.basis.y - y.basis.y, x.basis.z - y.basis.z); var e := y.origin - x.origin; var t := d.transposed(); var tt := t * d
		q = Basis(q.x + tt.x, q.y + tt.y, q.z + tt.z); v += t * e
	return q.inverse() * v
static func _um(p: Vector3, w: float) -> Transform3D: return Transform3D(Basis(), p) * Transform3D(Basis(Vector3.RIGHT, w), Vector3.ZERO) * Transform3D(Basis(), -p)
## Arm so beugen, dass das Handgelenk am Ziel liegt (Schulter a, Ellbogen e, Gelenk h, pol = wohin der Ellbogen zeigt, dreh = Handflaeche nach unten). Zurueck: Bewegung fuer Oberarm, Unterarm, Hand
static func _hand_auf(a: Vector3, e: Vector3, h: Vector3, ziel: Vector3, pol: Vector3, dreh: float) -> Array:
	var l1 := a.distance_to(e); var l2 := e.distance_to(h); var u := (ziel - a).normalized(); var d := clampf(a.distance_to(ziel), absf(l1 - l2) + .01, (l1 + l2) * .995); var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var e2 := a + u * x + (pol - u * pol.dot(u)).normalized() * sqrt(maxf(0.0, l1 * l1 - x * x)); var h2 := a + u * d; var v := (h2 - e2).normalized(); var ob := Basis(Quaternion((e - a).normalized(), (e2 - a).normalized())); var un := Basis(Quaternion((h - e).normalized(), v))
	return [Transform3D(ob, a - ob * a), Transform3D(Basis(v, dreh * .5) * un, e2 - Basis(v, dreh * .5) * un * e), Transform3D(Basis(v, dreh) * un, h2 - Basis(v, dreh) * un * h)]
static func _sitzen(clips: Dictionary, b: PackedByteArray, zeile: int) -> PackedByteArray:
	if zeile != 552 or not clips.has("gehen") or not clips.has("stehen") or not clips.has("handy") or not clips.has("reden"): return b
	var bi: Array = []; for k: String in ["gehen", "rennen", "schimpfen"]: if clips.has(k): bi.append_array(range(int(clips[k].z), int(clips[k].z) + int(clips[k].n), 4))
	var hu := [_gelenk(b, zeile, bi, 0, 14, Vector3(0, .95, 0)), _gelenk(b, zeile, bi, 0, 18, Vector3(0, .95, 0))]; var kn := [_gelenk(b, zeile, bi, 14, 15, hu[0]), _gelenk(b, zeile, bi, 18, 19, hu[1])]
	var sc := [_gelenk(b, zeile, bi, 6, 7, Vector3(0, 1.4, 0)), _gelenk(b, zeile, bi, 10, 11, Vector3(0, 1.4, 0))]; var el := [_gelenk(b, zeile, bi, 7, 8, sc[0]), _gelenk(b, zeile, bi, 11, 12, sc[1])]; var hg := [el[0] * 1.98 - sc[0] * .98, el[1] * 1.98 - sc[1] * .98]; var o := b.duplicate(); var z := b.size() / zeile
	for k: Array in [["sitzen", "stehen", 12], ["sitzen_handy", "handy", 12], ["sitzen_reden", "reden", 24]]:
		var c: Dictionary = clips[k[1]]; clips[k[0]] = {z = z, n = k[2], rund = 1, weg = 0.0}; z += int(k[2]) + 1
		for i in int(k[2]) + 1:
			var ab := (int(c.z) + int(round(float(i) / k[2] * float(c.n)))) * zeile; var m: Array[Transform3D] = []; for q in 23: m.append(_lage(b, ab + q * 24))
			var hp := [m[0] * hu[0], m[0] * hu[1]]; var kp := [m[14] * kn[0], m[18] * kn[1]]; var tief := 0.0
			var neu := m.duplicate(); var kz: Array = []
			for s in 2: kz.append(_um(hp[s], 1.50) * (kp[s] as Vector3)); tief += (kp[s].y - kz[s].y) * .5                    # so weit sinkt das Becken: Knie bleiben auf ihrer Hoehe, Fuesse am Boden
			var ganz := Transform3D(Basis(), Vector3(0, tief, .12)); var lehn := ganz * _um((hp[0] + hp[1]) * .5, -.10)
			for q in 23: if q < 14 or q == 22: neu[q] = lehn * m[q]
			for s in 2:
				var g: Array = [LINKS, RECHTS][s]; neu[g[0]] = ganz * _um(hp[s], 1.50) * m[g[0]]; var unten := Transform3D(Basis(), ganz * kz[s] - kp[s]) * _um(kp[s], -.10 + .22 * s)
				for q: int in g[2]: neu[q] = unten * m[q]
				if s == 0 or k[1] == "stehen":                       # freie Hand liegt auf dem Oberschenkel
					var ar := [[7, 8, [9]], [11, 12, [13, 22]]][s] as Array; var sp: Vector3 = lehn * (m[ar[0]] * sc[s]); var ep: Vector3 = lehn * (m[ar[0]] * el[s]); var gp: Vector3 = lehn * (m[ar[1]] * hg[s]); var au := signf(hp[s].x)
					var arm := _hand_auf(sp, ep, gp, (ganz * (hp[s] as Vector3)).lerp(ganz * (kz[s] as Vector3), .60) + Vector3(-au * .01, .105, 0), Vector3(au * .45, -.6, .6), -au * 1.1)
					neu[ar[0]] = arm[0] * lehn * m[ar[0]]; neu[ar[1]] = arm[1] * lehn * m[ar[1]]
					for q: int in ar[2]: neu[q] = arm[2] * lehn * m[q]
			var r := PackedByteArray(); r.resize(zeile)
			for q in 23:
				var t: Transform3D = neu[q]; var e := [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y, t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]
				for u in 12: r.encode_half(q * 24 + u * 2, e[u])
			o.append_array(r)
	return o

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
	var art := ""; var p := {}; var c := ""; var t := 0.0; var alt_z := 0.0; var misch := 0.0; var dauer := .25; var zufall := .5; var g0: MeshInstance3D; var g1: MeshInstance3D; var fertig := false      ## fertig = einmaliger Ablauf zu Ende
	var _alt := Vector4(-1, 0, 0, 0); var blick := 0.0; var groesse := 1.0; var eile := 1.0
	func bauen(nah: float, fern: float) -> void:
		c = "stehen" if p.clips.has("stehen") else p.clips.keys()[-1]
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; zufall = randf(); t = randf()
		g0 = MeshInstance3D.new(); g0.mesh = p.m0; g0.visibility_range_end = nah; add_child(g0); g1 = MeshInstance3D.new(); g1.mesh = p.m1; g1.visibility_range_begin = nah; g1.visibility_range_end = fern; add_child(g1)
		for g: MeshInstance3D in [g0, g1]: g.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	func clip(n: String, ueber := .25) -> void:
		if n == c and not fertig: return
		alt_z = zeile(); misch = 1.0; dauer = maxf(ueber, .01); c = n; fertig = false; t = 0.0 if not p.clips[n].rund else randf() if n != "gehen" else 0.0
	func zeile() -> float: var k: Dictionary = p.clips[c]; return float(k.z) + clampf(t, 0.0, .9999) * float(k.n)
	## tempo in m/s fuer gehen/rennen; sonst laeuft die Bewegung mit fester Dauer (30 Bilder je Sekunde mal schnell)
	func weiter(dt: float, tempo := 0.0, schnell := 1.0) -> void:
		var k: Dictionary = p.clips[c]; var r: float = tempo / maxf(float(k.weg) * groesse * eile, .2) if c in ["gehen", "rennen"] else 30.0 / float(k.n) * (.55 if c in ["stehen", "handy"] else (.12 if c.begins_with("sitzen") else (.72 if c == "reden" else schnell))) * eile; t += dt * r
		if k.rund: t = fposmod(t, 1.0)
		elif t >= 1.0: t = 1.0; fertig = true
		misch = maxf(0.0, misch - dt / dauer); var x := Vector4(zeile(), alt_z, misch * misch * (3.0 - 2.0 * misch), zufall)
		if x != _alt: _alt = x; g0.set_instance_shader_parameter("gang", x); g1.set_instance_shader_parameter("gang", x)
	func stoff(f: Color) -> void: var v := Vector3(f.r, f.g, f.b); g0.set_instance_shader_parameter("stoff", v); g1.set_instance_shader_parameter("stoff", v)
	## Kopf (und etwas die Schultern) um die Hochachse drehen, Bogenmass, + = links
	func sieh(w: float) -> void:
		if absf(w - blick) < .004: return
		blick = w; g0.set_instance_shader_parameter("schau", w); g1.set_instance_shader_parameter("schau", w)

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
		if not _gjob.has(n): _gjob[n] = []; ResourceLoader.load_threaded_request(bild); return false
		if _gjob[n].is_empty():
			if ResourceLoader.load_threaded_get_status(bild) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
			var d: Dictionary = _gjs[n]; var fach := []; var tx: Texture2D = ResourceLoader.load_threaded_get(bild)
			_gjob[n] = [WorkerThreadPool.add_task(func() -> void: fach.append(_gast_bau(n, d, tx)), false, "gast"), fach]; return false
		if not WorkerThreadPool.is_task_completed(_gjob[n][0]): return false
		_gast_holen(n)
	return true
static func _gast_holen(n: String) -> void:
	WorkerThreadPool.wait_for_task_completion(_gjob[n][0]); _gfertig[n] = _gjob[n][1][0] if not _gjob[n][1].is_empty() else {}; _gjob.erase(n)
static func _gast_bau(n: String, d: Dictionary, bild: Texture2D = null) -> Dictionary:
	var f := FileAccess.open(GORT + "gaeste.bin", FileAccess.READ); if f == null: return {}
	f.seek(int(d.ab[0])); var b := f.get_buffer(int(d.ab[1])).decompress(int(d.roh), FileAccess.COMPRESSION_DEFLATE); var o := {hoehe = float(d.hoehe), frau = bool(d.frau), clips = d.clips, spur = {}}
	var teil := func(a: Array) -> PackedByteArray: return b.slice(int(a[0]), int(a[0]) + int(a[1]))
	var kt := ImageTexture.create_from_image(Image.create_from_data(int(d.bild[2]), int(d.bild[3]), false, Image.FORMAT_RGBAH, teil.call(d.bild))); var tx: Texture2D = bild if bild else load(ORT + n + ".png"); var mat: Array = []
	for s: String in ["gast", "gast_haar"]: var m := ShaderMaterial.new(); m.shader = _gshader(s); m.set_shader_parameter("knochen", kt); m.set_shader_parameter("farbe", tx); m.set_shader_parameter("hals", Vector4(d.hals[0], d.hals[1], d.hals[2], 1)); mat.append(m)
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
		if x != _alt: _alt = x; g0.set_instance_shader_parameter("gang", x); g1.set_instance_shader_parameter("gang", x)
		_lid_t -= dt; if _lid_t < -.16: _lid_t = randf_range(1.6, 5.5)
		var g := Vector4(clampf(1.0 - absf(_lid_t + .08) / .08, 0.0, 1.0) if _lid_t < 0.0 else 0.0, mund, laechle, nick)
		if not g.is_equal_approx(_g_alt): _g_alt = g; g0.set_instance_shader_parameter("gesicht", g); g1.set_instance_shader_parameter("gesicht", g)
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
