extends RefCounted
## TEILE UND WERKZEUG ZUM ANFASSEN: was der Fahrer aus dem Karton nimmt, ans Moped haelt und weglegt (ui/schraub_szene.gd).
##   finde(visual, slot, seite, hinten) -> {knoten: [Node3D am Moped], mitte, box (Moped-Raum), halb: 0 | +-1}    leer, wenn das Moped dafuer kein eigenes Modell hat
##   baue(visual, fund) -> Node3D        das echte Teil des Mopeds noch einmal, Ursprung in seiner Mitte, Achsen wie am Moped (x rechts, z hinten)
##   ersatz(slot, id) -> Node3D          kein Modell am Moped (Kerze, Kolben, Kupplung ...): eigenes Netz, x = Achse nach aussen
##   werkzeug(art) -> Node3D             ratsche, kerzen, schrauber, schluessel, zange: Ursprung an der Schraube, +X zum Schrauber, Griff siehe GRIFF_AN
##   punkte(node) -> PackedVector3Array  alle Netzpunkte im Raum des Knotens (fuer die Haende: greifen, wo wirklich etwas ist)
const Z := preload("res://scripts/world/zapfsaeule.gd")
const RAD := ["reifen", "felgen"]
const PAAR := ["verkleidung", "griffe", "blinker", "fussrasten", "bremsen", "kotfluegel", "spiegel", "gabel"]
## Werkzeug: Art -> [Ort der Hand, Laengsachse des Griffs, dreht um +X (true) oder zieht]
const GRIFF_AN := {ratsche = [Vector3(.030, .150, 0), Vector3.UP], kerzen = [Vector3(.120, .140, 0), Vector3.UP], schluessel = [Vector3(.006, .150, 0), Vector3.UP], schrauber = [Vector3(.175, 0, 0), Vector3.RIGHT], imbus = [Vector3(.02, .11, 0), Vector3.UP], zange = [Vector3(.125, 0, 0), Vector3.RIGHT]}
static var _netze := {}

# ================================================================ Am Moped suchen
static func _top(v: Node3D, slot: String) -> Array[Node3D]:
	var l: Array[Node3D] = []
	for k: String in v.kn:
		if not k.begins_with(slot + "__"): continue
		var n: Variant = v.kn[k]; if not is_instance_valid(n) or not n is Node3D or not (n as Node3D).visible: continue
		var drin := false; var e: Node = (n as Node3D).get_parent()
		while e and e != v: if str(e.name).begins_with(slot + "__"): drin = true; break
		else: e = e.get_parent()
		if not drin: l.append(n)
	var an: Variant = v.get("anbau"); if an is Node and an.has_method("teile"): for n: Variant in an.teile(slot): if is_instance_valid(n) and n is Node3D and (n as Node3D).visible: l.append(n)          # Zubehoer, das bike_anbau dranhaengt
	return l
static func _box(v: Node3D, l: Array) -> AABB:
	var inv := v.global_transform.affine_inverse(); var a := AABB(); var leer := true
	for n: Node3D in l:
		for m: Node in [n] + n.find_children("*", "MeshInstance3D", true, false):
			if m is MeshInstance3D and (m as MeshInstance3D).mesh and _sichtbar(m, n): var b: AABB = (inv * (m as MeshInstance3D).global_transform) * (m as MeshInstance3D).get_aabb(); a = b if leer else a.merge(b); leer = false
	return a
static func _sichtbar(m: Node, bis: Node) -> bool:
	while m and m != bis: if m is Node3D and not (m as Node3D).visible: return false
	else: m = m.get_parent()
	return true
static func finde(v: Node3D, slot: String, seite: float, hinten := false) -> Dictionary:
	if v == null: return {}
	if slot in RAD: var w: Node3D = v.kn.get("wheel_r" if hinten else "wheel_f"); if w: var b := _box(v, [w]); return {knoten = [w], mitte = b.get_center(), box = b, halb = 0}
	var l: Array = _top(v, slot); if l.is_empty(): return {}
	if slot in PAAR and l.size() > 1:          # nur das eine auf unserer Seite, vorn oder hinten
		var gut: Array = []; var best := INF
		for n: Node3D in l:
			var b := _box(v, [n]); if b.size.length() < .01: continue
			var c := b.get_center(); var w := (0.0 if signf(c.x) == seite or absf(c.x) < .035 else 1.0) + (0.0 if (c.z > 0.0) == hinten or slot in ["griffe", "fussrasten", "spiegel"] else .4)
			if w < best - .01: best = w; gut = [n]
			elif absf(w - best) < .01 and slot in ["bremsen", "gabel"]: gut.append(n)
		l = gut
	if slot == "armaturen" and l.size() > 1: var uns := l.filter(func(n: Node3D) -> bool: var x := _box(v, [n]).get_center().x; return absf(x) > .035 and signf(x) == seite); if not uns.is_empty(): l = uns          # links und rechts sind zwei Teile: sonst haelt er beide, 70 cm auseinander, mit nichts dazwischen
	if l.is_empty(): return {}
	var bx := _box(v, l); if bx.size.length() < .01: return {}
	var ha := int(seite) if slot in ["daempfer", "fussrasten", "spiegel", "armaturen"] and absf(bx.get_center().x) < .04 and bx.size.x > .20 else 0
	if ha != 0: bx = AABB(Vector3(0 if ha > 0 else bx.position.x, bx.position.y, bx.position.z), Vector3(bx.end.x if ha > 0 else -bx.position.x, bx.size.y, bx.size.z))
	if slot in ["auspuff", "endtopf"] and l.size() == 1 and bx.size.y > .30: var kn := _ohne_haken(v, l[0]); if kn.size() > 1: bx = kn[1]; return {knoten = l, mitte = bx.get_center(), box = bx, halb = 0, ersetzt = kn[0]}
	return {knoten = l, mitte = bx.get_center(), box = bx, halb = ha}
static func _netz_knoten(n: Node) -> Array: return ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false)
static func baue(v: Node3D, f: Dictionary, halb := 0) -> Node3D:
	var o := Node3D.new(); var inv := Transform3D(Basis.IDENTITY, -(f.mitte as Vector3)) * v.global_transform.affine_inverse(); var h: int = halb if halb != 0 else int(f.halb)
	for n: Node3D in f.knoten:
		for m: MeshInstance3D in _netz_knoten(n):
			if m.mesh == null or not _sichtbar(m, n): continue
			var q := MeshInstance3D.new(); q.mesh = f.ersetzt if f.has("ersetzt") else m.mesh if h == 0 else _haelfte(m, v, h); q.transform = inv * m.global_transform; q.material_override = m.material_override
			if q.mesh and q.mesh.get_surface_count() == m.mesh.get_surface_count(): for i in m.mesh.get_surface_count(): q.set_surface_override_material(i, m.get_surface_override_material(i))
			for p: Dictionary in m.get_property_list(): if str(p.name).begins_with("instance_shader_parameters/"): q.set(p.name, m.get(p.name))
			if q.mesh: o.add_child(q)
			else: q.free()
	return o
static var _haken := {}
## Auspuff ohne den langen Haltebuegel, der bis zum Stossdaempfer hinaufgeht: der bleibt am Moped, getragen wird der Topf. [Netz im Moped-Raum, Kasten]
static func _ohne_haken(v: Node3D, n: Node3D) -> Array:
	var l := _netz_knoten(n); if l.size() != 1: return []
	var m: MeshInstance3D = l[0]; if _haken.has(m.mesh): return _haken[m.mesh]          # das Rechnen dauert, darum je Netz nur einmal
	_haken[m.mesh] = []
	var x := v.global_transform.affine_inverse() * m.global_transform; var pt := PackedVector3Array()
	for i in m.mesh.get_surface_count(): pt.append_array(x * (m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	var st := 0.0; var y0 := 0.0; var gr := .30
	for runde in 6:
		var sz := 0.0; var sy := 0.0; var szz := 0.0; var szy := 0.0; var k := 0
		for q in pt: if runde == 0 or absf(q.y - y0 - st * q.z) < gr: sz += q.z; sy += q.y; szz += q.z * q.z; szy += q.z * q.y; k += 1
		if k < 10: return []
		st = (k * szy - sz * sy) / maxf(k * szz - sz * sz, .0001); y0 = (sy - st * sz) / k; gr = maxf(gr * .72, .085)
	var ds := PackedFloat32Array(); for q in pt: var dy := absf(q.y - y0 - st * q.z); if dy < .10: ds.append(dy)
	ds.sort(); var dick := clampf((ds[int(ds.size() * .85)] if ds.size() else .08) * 1.25 + .006, .05, .10)          # so dick ist der Topf, alles weiter draussen ist Haltebuegel
	var am := ArrayMesh.new(); var a0 := Vector3.INF; var a1 := -Vector3.INF
	for i in m.mesh.get_surface_count():
		var a := m.mesh.surface_get_arrays(i); var p: PackedVector3Array = x * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array); var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(p.size())); var neu := PackedInt32Array(); var k := 0
		while k < ix.size():
			var c := (p[ix[k]] + p[ix[k + 1]] + p[ix[k + 2]]) / 3.0
			if absf(c.y - y0 - st * c.z) < dick: for j in 3: neu.append(ix[k + j]); a0 = a0.min(p[ix[k + j]]); a1 = a1.max(p[ix[k + j]])
			k += 3
		if neu.is_empty(): return []
		a[Mesh.ARRAY_INDEX] = neu; am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (m.mesh as ArrayMesh).surface_get_format(i) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if m.mesh is ArrayMesh else 0); am.surface_set_material(am.get_surface_count() - 1, m.mesh.surface_get_material(i))
	_haken[m.mesh] = [am, AABB(a0, a1 - a0)]; return _haken[m.mesh]
## Nur die Dreiecke auf einer Seite (Stossdaempfer links und rechts sind ein Netz)
static func _haelfte(m: MeshInstance3D, v: Node3D, h: int) -> ArrayMesh:
	var x := v.global_transform.affine_inverse() * m.global_transform; var am := ArrayMesh.new(); var me := m.mesh
	for i in me.get_surface_count():
		var a := me.surface_get_arrays(i); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix: Variant = a[Mesh.ARRAY_INDEX]; var neu := PackedInt32Array(); if ix == null: continue
		var id: PackedInt32Array = ix; var k := 0
		while k < id.size() - 2:          # nie einzeilig schreiben: das k += 3 stand einmal ausserhalb der Schleife, das Spiel blieb beim Spiegel der Ninja stehen
			if (x * p[id[k]]).x * h > 0.0: neu.append(id[k]); neu.append(id[k + 1]); neu.append(id[k + 2])
			k += 3
		a[Mesh.ARRAY_INDEX] = neu if neu.size() > 2 else PackedInt32Array([0, 0, 0]); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, (me as ArrayMesh).surface_get_format(i) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if me is ArrayMesh else 0); am.surface_set_material(i, me.surface_get_material(i))
	return am
static func punkte(n: Node3D) -> PackedVector3Array:
	var o := PackedVector3Array()
	for m: MeshInstance3D in _netz_knoten(n):
		var x := Transform3D.IDENTITY; var e: Node = m; while e != n: x = (e as Node3D).transform * x; e = e.get_parent()
		if m.mesh == null: continue
		for i in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(i); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix: Variant = a[Mesh.ARRAY_INDEX]; var zahl: int = (ix as PackedInt32Array).size() if ix is PackedInt32Array else p.size(); var st := maxi(1, zahl / 9000) | 1
			for k in range(0, zahl, st):
				var v0 := x * p[ix[k] if ix is PackedInt32Array else k]; o.append(v0); if k % 3 == 2: continue
				var v1 := x * p[ix[k + 1] if ix is PackedInt32Array else k + 1]; var w := v0.distance_to(v1); if w > .03: for j in range(1, int(w / .02)): o.append(v0.lerp(v1, j * .02 / w))          # lange Rohre haben nur an den Enden Punkte: dazwischen auffuellen
			# nur Punkte, an denen wirklich ein Dreieck haengt: was abgeschnitten ist (_ohne_haken), zaehlt nicht mehr
	return o

# ================================================================ Eigene Netze
const ST := Color("#b9bcc1"); const DU := Color("#4b4d52"); const SW := Color("#1a1b1d"); const RO := Color("#a8191c"); const GU := Color("#c9b98f"); const WE := Color("#e9e7e0"); const KU := Color("#b06a3a")
static func ersatz(slot: String, id := "") -> Node3D:
	var o := Node3D.new(); var m := MeshInstance3D.new(); m.mesh = netz(slot, id); o.add_child(m); return o
static func werkzeug(art: String) -> Node3D:
	var o := Node3D.new(); var m := MeshInstance3D.new(); m.mesh = netz("w_" + art, ""); o.add_child(m); return o
## Drehteil um die X-Achse: [[x, Halbmesser], ...]
static func _dreh(st: SurfaceTool, p: Array, c: Color, o := Vector3.ZERO, sei := 24) -> void: Z.haut(st, p.map(func(q: Array) -> Array: return [o + Vector3(q[0], 0, 0), Vector2(q[1], q[1]), 2.0]), c, sei)
static func _stab(st: SurfaceTool, a: Vector3, b: Vector3, r: float, c: Color, r2 := -1.0, sei := 12) -> void: Z.haut(st, [[a, Vector2(r, r), 2.0], [b, Vector2(r if r2 < 0.0 else r2, r if r2 < 0.0 else r2), 2.0]], c, sei)
static func _weg(st: SurfaceTool, p: Array, r: float, c: Color, sei := 10) -> void: Z.haut(st, p.map(func(q: Vector3) -> Array: return [q, Vector2(r, r), 2.0]), c, sei)
static func _kasten(st: SurfaceTool, o: Vector3, h: Vector3, c: Color) -> void:
	var f := minf(minf(h.x, h.y), h.z) * .22; Z.haut(st, [[o + Vector3(-h.x, 0, 0), Vector2(h.z - f, h.y - f), 9.0], [o + Vector3(-h.x + f, 0, 0), Vector2(h.z, h.y), 9.0], [o + Vector3(h.x - f, 0, 0), Vector2(h.z, h.y), 9.0], [o + Vector3(h.x, 0, 0), Vector2(h.z - f, h.y - f), 9.0]], c, 32)
## Zahnkranz um X
static func _zahn(st: SurfaceTool, r: float, n: int, hoch: float, d: float, c: Color, o := Vector3.ZERO, loch := .25) -> void:
	st.set_color(c); var k := n * 4; var pr := PackedVector2Array()
	for i in k: var a := TAU * i / k; var rr := r + (hoch if i % 4 in [1, 2] else 0.0); pr.append(Vector2(cos(a), sin(a)) * rr)
	for i in k:
		var j := (i + 1) % k; var a := Vector3(0, pr[i].x, pr[i].y); var b := Vector3(0, pr[j].x, pr[j].y); var x := Vector3(d * .5, 0, 0); var ia := a.normalized() * r * loch; var ib := b.normalized() * r * loch
		Z._vier(st, o + a - x, o + b - x, o + b + x, o + a + x, o); Z._vier(st, o + ia + x, o + ib + x, o + b + x, o + a + x, o - x * 9); Z._vier(st, o + ia - x, o + ib - x, o + b - x, o + a - x, o + x * 9)
static func netz(slot: String, id: String) -> ArrayMesh:
	var key := slot + ("|" + id if slot in ["kerze", "bremsen", "kette", "kuehlung"] else ""); if _netze.has(key): return _netze[key]
	var am := ArrayMesh.new(); var st := Z.neu(0); var rund := Z.neu(1); var s2 := Z.neu(1); var m2 := "plast"; var g := Z.neu(1); var hat_g := false; var hat_2 := true; var kantig := true
	match slot:
		"kerze":          # Isolator weiss, Sechskant, Gewinde, Buegel. +X = Stecker (aussen)
			_dreh(rund, [[-.030, .0062], [-.012, .0062], [-.012, .0098], [-.004, .0098]], ST, Vector3.ZERO, 20); Z.haut(st, [[Vector3(-.004, 0, 0), Vector2(.0118, .0118), 2.0], [Vector3(.006, 0, 0), Vector2(.0118, .0118), 2.0]], ST, 6); _dreh(s2, [[.006, .0080], [.012, .0066], [.030, .0056]], WE); _dreh(rund, [[.030, .0030], [.038, .0030], [.039, .0020]], ST); _weg(rund, [Vector3(-.030, .0052, 0), Vector3(-.036, .0050, 0), Vector3(-.037, .0, 0)], .0012, DU, 6)
		"kolben":          # Kolben steht auf +Y: Boden, Ringe, Hemd, Bolzenauge
			Z.haut(rund, [[Vector3(0, -.026, 0), Vector2(.0196, .0196), 2.0], [Vector3(0, .010, 0), Vector2(.0198, .0198), 2.0], [Vector3(0, .0105, 0), Vector2(.0186, .0186), 2.0], [Vector3(0, .0125, 0), Vector2(.0186, .0186), 2.0], [Vector3(0, .013, 0), Vector2(.0197, .0197), 2.0], [Vector3(0, .0165, 0), Vector2(.0197, .0197), 2.0], [Vector3(0, .017, 0), Vector2(.0186, .0186), 2.0], [Vector3(0, .019, 0), Vector2(.0186, .0186), 2.0], [Vector3(0, .0195, 0), Vector2(.0197, .0197), 2.0], [Vector3(0, .0235, 0), Vector2(.0195, .0195), 2.0], [Vector3(0, .026, 0), Vector2(.010, .010), 2.0]], Color("#c7c9cb"), 36); _dreh(rund, [[-.0205, .0058], [.0205, .0058]], DU); hat_2 = false; kantig = false
		"kurbelwelle", "motor":
			for x: float in [-.019, .019]: _dreh(rund, [[x - .008, .036], [x - .007, .037], [x + .007, .037], [x + .008, .036]], ST, Vector3.ZERO, 40)
			_dreh(rund, [[-.072, .0055], [-.050, .0085], [-.028, .0100]], ST); _dreh(rund, [[.028, .0100], [.050, .0085], [.074, .0055]], ST); Z.haut(rund, [[Vector3(0, .022, 0), Vector2(.0045, .010), 3.0], [Vector3(0, .075, 0), Vector2(.0040, .007), 3.0]], DU, 12); _dreh(rund, [[-.006, .0125], [.006, .0125]], ST, Vector3(0, .083, 0)); hat_2 = false; kantig = false
		"zylinder", "kopf":
			var n := 9 if slot == "zylinder" else 6; var h := .085 if slot == "zylinder" else .040
			for i in n: _kasten(st, Vector3(0, -h * .5 + h * i / (n - 1), 0), Vector3(.047, .0016, .047), Color("#9a9da1"))
			Z.haut(rund, [[Vector3(0, -h * .5 - .012, 0), Vector2(.030, .030), 2.0], [Vector3(0, h * .5, 0), Vector2(.030, .030), 2.0]], Color("#8d9094"), 28); hat_2 = false
		"zuendung":
			_dreh(rund, [[-.012, .046], [-.011, .048], [.008, .048], [.010, .046]], DU, Vector3.ZERO, 40); for i in 3: var a := TAU * i / 3; _stab(s2, Vector3(.012, cos(a) * .020, sin(a) * .020), Vector3(.012, cos(a) * .040, sin(a) * .040), .0075, KU)
			_weg(s2, [Vector3(.012, -.040, 0), Vector3(.018, -.065, .010), Vector3(.012, -.085, .018)], .0028, SW)
		"vergaser":
			Z.haut(rund, [[Vector3(0, -.034, 0), Vector2(.018, .018), 3.0], [Vector3(0, -.008, 0), Vector2(.020, .020), 3.0], [Vector3(0, .000, 0), Vector2(.014, .014), 2.0], [Vector3(0, .038, 0), Vector2(.014, .014), 2.0]], Color("#a9acaf"), 24); _stab(rund, Vector3(0, .008, -.034), Vector3(0, .008, .036), .0165, Color("#a9acaf"), .019, 24); _stab(s2, Vector3(0, .038, 0), Vector3(0, .047, 0), .0155, SW); hat_2 = true; kantig = false
		"luftfilter":
			_dreh(rund, [[-.030, .030], [-.028, .032], [.026, .034], [.030, .031]], Color("#3c3f43"), Vector3.ZERO, 30); _dreh(s2, [[.030, .031], [.037, .029], [.038, .010]], RO, Vector3.ZERO, 30); kantig = false
		"membran":
			_kasten(st, Vector3(-.004, 0, 0), Vector3(.004, .030, .026), ST); Z.haut(s2, [[Vector3(-.006, 0, 0), Vector2(.018, .022), 8.0], [Vector3(-.034, 0, 0), Vector2(.018, .004), 8.0]], Color("#2b2d30"), 20)
		"kupplung", "gegenfeder", "variomatik":
			_dreh(rund, [[-.016, .050], [-.015, .052], [.004, .052], [.006, .049]], ST, Vector3.ZERO, 44); _dreh(rund, [[.006, .040], [.012, .038], [.013, .014]], Color("#8e9195"), Vector3.ZERO, 36); _zahn(st, .054, 52, .0035, .008, DU, Vector3(-.012, 0, 0), .8); for i in 5: var a := TAU * i / 5; _dreh(rund, [[.012, .0052], [.018, .0050]], ST, Vector3(0, cos(a) * .026, sin(a) * .026), 12)
			hat_2 = false
		"primaer", "getriebe":
			_stab(rund, Vector3(-.055, 0, 0), Vector3(.055, 0, 0), .0085, ST, -1.0, 16); for q: Array in [[-.034, .021, 18], [-.014, .028, 24], [.008, .033, 30], [.030, .025, 21]]: _zahn(st, q[1], q[2], .0035, .012, Color("#a4a7ab"), Vector3(q[0], 0, 0), .3)
			hat_2 = false
		"ritzel": _zahn(st, .026, 14, .007, .006, ST, Vector3.ZERO, .3); _dreh(rund, [[-.007, .014], [.007, .014]], DU); hat_2 = false
		"kettenrad":
			_zahn(st, .070, 34, .007, .0045, ST, Vector3.ZERO, .72); for i in 5: var a := TAU * i / 5; _stab(rund, Vector3(0, cos(a) * .018, sin(a) * .018), Vector3(0, cos(a) * .052, sin(a) * .052), .0050, ST)
			_dreh(rund, [[-.004, .022], [.004, .022]], DU); hat_2 = false
		"kette":          # zusammengelegt: drei Schlaufen
			for w in 3:
				var n := 40; var r0 := .030 + .011 * w
				for i in n: var a := TAU * i / n; var p := Vector3((w - 1) * .010, cos(a) * r0 * 1.25, sin(a) * r0); var t := Vector3(0, -sin(a) * 1.25, cos(a)).normalized(); if i % 2 == 0: _stab(rund, p - t * .0052, p + t * .0052, .0046, Color("#8b8478"), -1.0, 6)
				else: for x: float in [-.0045, .0045]: _stab(rund, p + Vector3(x, 0, 0) - t * .0062, p + Vector3(x, 0, 0) + t * .0062, .0034, Color("#6d675d"), -1.0, 5)
			hat_2 = false
		"riemen":
			var p := []; for i in 41: var a := TAU * i / 40; p.append([Vector3(0, sin(a) * (.036 + .008 * cos(a)), cos(a) * .118), Vector2(.0085, .0050), 6.0])
			Z.haut(g, p, SW, 10, false); hat_g = true; hat_2 = false
		"gewichte": for i in 6: var a := TAU * i / 6; _dreh(s2, [[-.0085, .0085], [.0085, .0085]], GU if i % 2 == 0 else Color("#d9d2bd"), Vector3(0, cos(a) * .016, sin(a) * .016), 18)
		"bremsen":
			for x: float in [-.008, .008]: _kasten(st, Vector3(x, 0, 0), Vector3(.0022, .021, .036), DU); _kasten(s2, Vector3(x * .45, 0, 0), Vector3(.0024, .018, .032), Color("#6b5a48"))
		"kuehlung", "kuehler":
			for i in 15: _kasten(st, Vector3(0, -.075 + .150 * i / 14, 0), Vector3(.012, .0022, .10), Color("#7d8085"))
			_kasten(s2, Vector3(0, .088, 0), Vector3(.016, .012, .102), SW); _kasten(s2, Vector3(0, -.088, 0), Vector3(.016, .010, .102), SW); _stab(s2, Vector3(0, .095, .07), Vector3(0, .115, .07), .013, SW)
		"akku": _kasten(s2, Vector3.ZERO, Vector3(.062, .125, .095), SW); Z.haut(s2, [[Vector3(0, .120, -.055), Vector2(.009, .009), 2.0], [Vector3(0, .150, -.045), Vector2(.009, .009), 2.0], [Vector3(0, .152, .045), Vector2(.009, .009), 2.0], [Vector3(0, .120, .055), Vector2(.009, .009), 2.0]], DU, 12); _kasten(st, Vector3(.062, .02, 0), Vector3(.001, .030, .060), Color("#d9d9d6"))
		"controller", "regler", "drossel":
			_kasten(st, Vector3(0, 0, 0), Vector3(.018, .042, .062), Color("#70747a")); for i in 7: _kasten(st, Vector3(.020, 0, -.048 + .016 * i), Vector3(.008, .038, .0022), Color("#70747a"))
			for i in 3: _weg(s2, [Vector3(0, -.040, -.02 + .02 * i), Vector3(.004, -.070, -.02 + .024 * i), Vector3(-.004, -.095, -.03 + .030 * i)], .0040, [RO, Color("#1f3f9a"), Color("#c7a21a")][i])
		"kruemmer": _weg(rund, [Vector3(-.05, .05, -.08), Vector3(.0, .03, -.09), Vector3(.03, -.03, -.05), Vector3(.03, -.06, .02), Vector3(.02, -.06, .09)], .014, ST, 16); hat_2 = false; kantig = false
		"w_ratsche":
			_dreh(rund, [[-.004, .0098], [.018, .0098]], ST, Vector3.ZERO, 18); _dreh(rund, [[.018, .0155], [.020, .0165], [.036, .0165], [.038, .0150]], ST, Vector3.ZERO, 22); Z.haut(rund, [[Vector3(.029, .012, 0), Vector2(.0055, .0080), 2.4], [Vector3(.029, .095, 0), Vector2(.0050, .0065), 2.4]], ST, 14); Z.haut(s2, [[Vector3(.029, .092, 0), Vector2(.0095, .0095), 2.6], [Vector3(.029, .100, 0), Vector2(.0120, .0130), 2.6], [Vector3(.029, .150, 0), Vector2(.0115, .0125), 2.6], [Vector3(.029, .196, 0), Vector2(.0125, .0140), 2.6], [Vector3(.029, .203, 0), Vector2(.0085, .0095), 2.6]], RO, 18); kantig = false
		"w_kerzen":
			_dreh(rund, [[-.004, .0125], [.050, .0125], [.055, .0070], [.108, .0070]], ST, Vector3.ZERO, 18); _dreh(rund, [[.108, .0155], [.110, .0165], [.126, .0165], [.128, .0150]], ST, Vector3.ZERO, 22); Z.haut(rund, [[Vector3(.119, .012, 0), Vector2(.0055, .0080), 2.4], [Vector3(.119, .085, 0), Vector2(.0050, .0065), 2.4]], ST, 14); Z.haut(s2, [[Vector3(.119, .082, 0), Vector2(.0095, .0095), 2.6], [Vector3(.119, .090, 0), Vector2(.0120, .0130), 2.6], [Vector3(.119, .186, 0), Vector2(.0125, .0140), 2.6], [Vector3(.119, .193, 0), Vector2(.0085, .0095), 2.6]], RO, 18); kantig = false
		"w_schluessel": Z.haut(rund, [[Vector3(.003, -.012, 0), Vector2(.0035, .008), 3.0], [Vector3(.003, .0, 0), Vector2(.0040, .0135), 3.0], [Vector3(.003, .014, 0), Vector2(.0038, .0090), 3.0], [Vector3(.004, .030, 0), Vector2(.0030, .0062), 3.0], [Vector3(.005, .160, 0), Vector2(.0030, .0062), 3.0], [Vector3(.005, .175, 0), Vector2(.0042, .0105), 2.0], [Vector3(.005, .190, 0), Vector2(.0042, .0105), 2.0], [Vector3(.005, .198, 0), Vector2(.0030, .0050), 2.0]], ST, 16); hat_2 = false; kantig = false
		"w_schrauber": _stab(rund, Vector3(-.002, 0, 0), Vector3(.105, 0, 0), .0032, ST); Z.haut(s2, [[Vector3(.100, 0, 0), Vector2(.0070, .0070), 2.0], [Vector3(.108, 0, 0), Vector2(.0105, .0105), 2.2], [Vector3(.120, 0, 0), Vector2(.0105, .0105), 2.2], [Vector3(.140, 0, 0), Vector2(.0140, .0140), 2.4], [Vector3(.195, 0, 0), Vector2(.0145, .0145), 2.4], [Vector3(.206, 0, 0), Vector2(.0085, .0085), 2.0]], RO, 18); kantig = false
		"w_imbus": _weg(rund, [Vector3(-.004, 0, 0), Vector3(.018, 0, 0), Vector3(.022, .004, 0), Vector3(.022, .150, 0)], .0030, DU, 8); hat_2 = false; kantig = false
		"w_zange":
			for y: float in [-1.0, 1.0]: Z.haut(rund, [[Vector3(-.004, y * .003, 0), Vector2(.004, .0028), 4.0], [Vector3(.030, y * .006, 0), Vector2(.0055, .0050), 4.0], [Vector3(.046, 0, 0), Vector2(.0060, .0075), 3.0]], ST, 12); Z.haut(s2, [[Vector3(.045, -y * .002, 0), Vector2(.0045, .0050), 3.0], [Vector3(.075, -y * .016, 0), Vector2(.0055, .0058), 2.4], [Vector3(.130, -y * .021, 0), Vector2(.0055, .0060), 2.4], [Vector3(.165, -y * .015, 0), Vector2(.0045, .0048), 2.4]], RO, 12)
			kantig = false
		"w_spray":          # Dose: Ursprung am Duesenloch, die Dose haengt darunter, Strahl nach -X
			Z.haut(s2, [[Vector3(.012, -.205, 0), Vector2(.029, .029), 2.0], [Vector3(.012, -.202, 0), Vector2(.0315, .0315), 2.0], [Vector3(.012, -.048, 0), Vector2(.0315, .0315), 2.0], [Vector3(.012, -.034, 0), Vector2(.024, .024), 2.0], [Vector3(.012, -.022, 0), Vector2(.016, .016), 2.0]], Color("#c9701a"), 32); Z.haut(s2, [[Vector3(.012, -.150, 0), Vector2(.0318, .0318), 2.0], [Vector3(.012, -.085, 0), Vector2(.0318, .0318), 2.0]], Color("#efece4"), 32, false); Z.haut(s2, [[Vector3(.012, -.022, 0), Vector2(.0085, .0085), 2.0], [Vector3(.012, .004, 0), Vector2(.0075, .0075), 2.0]], SW, 16); _stab(rund, Vector3(.004, -.002, 0), Vector3(-.095, -.004, 0), .0012, Color("#c62f2b"), -1.0, 6); kantig = false
		"w_flasche", "oel":          # Oelflasche: Ursprung am Ausguss, Flasche haengt darunter
			var c := Color("#2a4c86") if slot == "w_flasche" else Color("#23262b"); Z.haut(s2, [[Vector3(0, -.225, 0), Vector2(.030, .046), 5.0], [Vector3(0, -.220, 0), Vector2(.034, .050), 5.0], [Vector3(0, -.075, 0), Vector2(.034, .050), 5.0], [Vector3(0, -.045, 0), Vector2(.024, .030), 3.0], [Vector3(0, -.032, 0), Vector2(.013, .013), 2.0], [Vector3(0, -.028, 0), Vector2(.0125, .0125), 2.0]], c, 28); Z.haut(s2, [[Vector3(0, -.030, 0), Vector2(.0105, .0105), 2.0], [Vector3(0, .0, 0), Vector2(.0045, .0045), 2.0]], SW, 16); Z.haut(s2, [[Vector3(0, -.185, 0), Vector2(.0343, .0503), 5.0], [Vector3(0, -.105, 0), Vector2(.0343, .0503), 5.0]], Color("#e7e4da"), 28, false); kantig = false
		"w_lappen": Z.haut(s2, [[Vector3(0, -.012, -.05), Vector2(.03, .004), 3.0], [Vector3(.006, .006, -.02), Vector2(.055, .013), 3.0], [Vector3(-.006, .002, .015), Vector2(.060, .016), 3.0], [Vector3(.004, -.008, .055), Vector2(.032, .005), 3.0]], Color("#7e2f2a"), 18); kantig = false
		"w_pumpe":          # Standpumpe: Fuss am Boden (y 0), Rohr nach oben; die Stange ist ein eigenes Teil
			_kasten(st, Vector3(0, .010, 0), Vector3(.040, .010, .105), SW); Z.haut(rund, [[Vector3(0, .015, 0), Vector2(.018, .018), 2.0], [Vector3(0, .50, 0), Vector2(.018, .018), 2.0], [Vector3(0, .515, 0), Vector2(.012, .012), 2.0]], RO, 22); _dreh(s2, [[-.016, .034], [-.012, .036], [.004, .036]], SW, Vector3(.0, .075, .045), 28); kantig = true
		"w_stange": _stab(rund, Vector3(0, -.46, 0), Vector3(0, 0, 0), .0065, ST); _stab(s2, Vector3(0, 0, -.13), Vector3(0, 0, .13), .0145, SW, -1.0, 16); kantig = false
		"w_pruefer": _dreh(s2, [[-.004, .008], [.022, .008]], SW, Vector3.ZERO, 16); _dreh(rund, [[.020, .030], [.022, .032], [.038, .032], [.040, .030]], ST, Vector3(0, .0, 0), 30); _dreh(s2, [[.0402, .027], [.0406, .027]], WE, Vector3.ZERO, 30); kantig = false
		"w_trichter": Z.haut(s2, [[Vector3(0, -.020, 0), Vector2(.0050, .0050), 2.0], [Vector3(0, .018, 0), Vector2(.0065, .0065), 2.0], [Vector3(0, .058, 0), Vector2(.036, .036), 2.0], [Vector3(0, .062, 0), Vector2(.036, .036), 2.0], [Vector3(0, .061, 0), Vector2(.034, .034), 2.0], [Vector3(0, .024, 0), Vector2(.006, .006), 2.0]], Color("#c22a24"), 26); kantig = false
		"w_stecker": _dreh(s2, [[-.030, .016], [-.004, .017], [.0, .021], [.024, .021], [.030, .014]], SW, Vector3.ZERO, 22); _weg(s2, [Vector3(.028, 0, 0), Vector3(.060, -.006, 0), Vector3(.085, -.045, .01), Vector3(.080, -.110, .02)], .0075, DU, 12); kantig = false
		"hupe": _dreh(rund, [[-.016, .030], [-.012, .040], [.004, .043], [.008, .041], [.010, .020], [.013, .018]], SW, Vector3.ZERO, 30); _dreh(rund, [[.010, .034], [.012, .034]], ST, Vector3.ZERO, 30); _kasten(st, Vector3(-.018, .036, 0), Vector3(.0014, .030, .010), ST); hat_2 = false
		"scheinwerfer": _dreh(s2, [[-.070, .020], [-.055, .052], [-.010, .072], [.006, .074]], SW, Vector3.ZERO, 32); _dreh(rund, [[.004, .077], [.014, .078], [.018, .072]], ST, Vector3.ZERO, 36); _dreh(s2, [[.012, .071], [.018, .055], [.021, .012]], Color("#dfe4e6"), Vector3.ZERO, 32); kantig = false
		"blinker": _dreh(s2, [[-.016, .016], [-.010, .027], [.006, .029]], SW, Vector3.ZERO, 26); _dreh(s2, [[.006, .029], [.016, .026], [.021, .012]], Color("#e07a12"), Vector3.ZERO, 26); _stab(rund, Vector3(-.012, 0, 0), Vector3(-.075, 0, 0), .0065, ST); kantig = false
		"kennzeichen": _kasten(s2, Vector3.ZERO, Vector3(.0025, .066, .066), SW); _kasten(s2, Vector3(-.012, .062, 0), Vector3(.012, .008, .040), SW); for z: float in [-.03, .03]: _dreh(rund, [[.002, .006], [.006, .005]], ST, Vector3(0, .045, z), 10)
		"gehaeuse":
			Z.haut(rund, [[Vector3(-.022, 0, 0), Vector2(.112, .066), 2.8], [Vector3(-.018, 0, 0), Vector2(.118, .072), 2.8], [Vector3(.014, 0, 0), Vector2(.114, .068), 2.8], [Vector3(.022, 0, .01), Vector2(.080, .050), 2.4]], Color("#9ea2a6"), 40); _dreh(rund, [[.020, .040], [.028, .038], [.029, .016]], Color("#8d9094"), Vector3(0, .004, -.040), 30); _dreh(rund, [[.020, .026], [.027, .024], [.028, .010]], Color("#8d9094"), Vector3(0, .0, .055), 24)
			for q: Vector2 in [Vector2(.058, .06), Vector2(.058, -.06), Vector2(-.058, .06), Vector2(-.058, -.06), Vector2(.0, .108), Vector2(.0, -.108)]: _dreh(rund, [[.010, .0085], [.024, .0080]], ST, Vector3(0, q.x, q.y), 12)
			hat_2 = false
		"armaturen": _dreh(rund, [[-.018, .018], [-.016, .0195], [.016, .0195], [.018, .018]], SW, Vector3.ZERO, 24); _kasten(st, Vector3(0, 0, .020), Vector3(.011, .008, .008), ST); Z.haut(rund, [[Vector3(.006, 0, .022), Vector2(.006, .0045), 3.0], [Vector3(.045, -.001, .016), Vector2(.0055, .0042), 3.0], [Vector3(.110, -.003, .010), Vector2(.0062, .0047), 3.0], [Vector3(.145, -.004, .013), Vector2(.0080, .0070), 2.0], [Vector3(.151, -.004, .014), Vector2(.004, .004), 2.0]], ST, 14); hat_2 = false
		"schwinge":
			for x: float in [-.075, .075]: _weg(rund, [Vector3(x, 0, -.19), Vector3(x, -.004, .0), Vector3(x, 0, .17)], .0155, SW, 16); _kasten(st, Vector3(x, 0, .188), Vector3(.0035, .022, .026), ST)
			_stab(rund, Vector3(-.105, 0, -.19), Vector3(.105, 0, -.19), .020, SW, -1.0, 20); _stab(rund, Vector3(-.075, 0, -.085), Vector3(.075, 0, -.085), .013, SW, -1.0, 16); hat_2 = false
		"unterlicht": _weg(s2, [Vector3(0, .0, -.16), Vector3(0, .004, 0), Vector3(0, 0, .16)], .0045, Color("#d9dde0"), 8); for i in 9: _kasten(s2, Vector3(.0045, .003, -.14 + .035 * i), Vector3(.0010, .0025, .0045), Color("#f0e6b8")); _weg(s2, [Vector3(0, 0, .16), Vector3(0, -.03, .185), Vector3(0, -.07, .170)], .0022, RO, 6)
		"verkleidung":
			var p := []; for i in 11: var t := (i - 5) / 5.0; p.append([Vector3(-.050 * t * t, .14 * t, -.02 * t), Vector2(.115 - .045 * maxf(t, 0.0), .0018), 7.0])
			Z.haut(s2, p, Color("#3a4046"), 20); kantig = false; for z: float in [-.08, .08]: _dreh(rund, [[-.012, .007], [-.007, .0065]], ST, Vector3(0, -.105, z), 10)
		"buegel": for z: float in [-.045, .045]: _dreh(s2, [[-.030, .017], [-.026, .021], [.014, .023], [.026, .017], [.030, .006]], SW, Vector3(0, 0, z), 26); _dreh(rund, [[-.050, .005], [-.030, .005]], ST, Vector3(0, 0, z), 10)
		"ladegeraet": _kasten(s2, Vector3.ZERO, Vector3(.034, .055, .095), Color("#2a2d31")); for i in 7: _kasten(s2, Vector3(.0345, -.036 + .012 * i, -.015), Vector3(.0012, .0022, .060), SW); _kasten(s2, Vector3(.0345, .030, .072), Vector3(.0012, .004, .004), Color("#3fae52")); _weg(s2, [Vector3(0, -.03, .092), Vector3(.004, -.07, .125), Vector3(0, -.115, .100), Vector3(-.004, -.120, .02), Vector3(0, -.105, -.05)], .0042, SW, 8)
		"design":          # Folienbogen, leicht gewoelbt
			var p := []; for i in 11: var t := (i - 5) / 5.0; p.append([Vector3(.020 * t * t, .150 * t, 0), Vector2(.105, .0006), 9.0])
			Z.haut(s2, p, Color("#e9e6dd"), 16); for i in 3: _kasten(s2, Vector3(.0022 + .020 * pow((i - 1) * .5, 2.0), .075 * (i - 1), 0), Vector3(.0006, .020, .080), RO); kantig = false
		_: _kasten(s2, Vector3.ZERO, Vector3(.030, .035, .055), DU); _kasten(st, Vector3(.030, 0, 0), Vector3(.0012, .018, .035), WE)
	if kantig and _voll(st): Z.fertig(st, am, "metall")
	var m0 := "metall" if slot != "kolben" else "metall"; if _voll(rund): Z.fertig(rund, am, m0)
	if hat_2 and _voll(s2): Z.fertig(s2, am, m2)
	if hat_g and _voll(g): Z.fertig(g, am, "gummi")
	_netze[key] = am; return am
static func _voll(st: SurfaceTool) -> bool: var p: Variant = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]; return p != null and not (p as PackedVector3Array).is_empty()
