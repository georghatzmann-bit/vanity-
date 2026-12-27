extends SceneTree
## Randsteine richten: der Gehweg stach stellenweise durch die Oberkante (die Steine verschwanden stueckweise und flimmerten beim Fahren).
## Hebt die oberen Punkte jedes Steins ueber den hoechsten Gehweg/Boden darunter (+6 mm). Nach jedem dev/bake_ground.gd einmal laufen lassen; ein zweiter Lauf aendert kaum noch etwas (sind die Steine schon gehoben: weglassen).
##   godot --headless --path . --script res://dev/bord_heben.gd -- [--nur=12,20] [--trocken]
const KACHEL := 128.0; const LUFT := .006; const HOECHST := .12
var netze := {}; var ziel := {}; var a := {}
func _initialize() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var K: Array[Vector2i] = []
	if a.has("nur"): for t in str(a.nur).split(";"): var q := t.split(","); K.append(Vector2i(int(q[0]), int(q[1])))
	else:
		for f in DirAccess.get_files_at("res://baked/ground"): if f.begins_with("t_") and f.ends_with(".res"): var q := f.get_basename().split("_"); K.append(Vector2i(int(q[1]), int(q[2])))
	K.sort(); var n := 0; var ge := 0; var hoch := 0.0; var dat := 0
	for k in K:
		for x: Vector2i in netze.keys(): if absi(x.x - k.x) > 1: netze.erase(x)
		var r := _kachel(k); n += int(r.x); ge += int(r.y); hoch = maxf(hoch, r.z); dat += 1 if r.y > 0.0 else 0
	print("%d Kacheln, %d obere Punkte, %d gehoben (hoechstens %.0f mm), %d Dateien neu" % [K.size(), n, ge, hoch * 1000.0, dat]); quit()

func _netz(k: Vector2i) -> Dictionary:
	if netze.has(k): return netze[k]
	var D := {}; var p := "res://baked/ground/t_%d_%d.res" % [k.x, k.y]
	if ResourceLoader.exists(p):
		var m: ArrayMesh = ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_IGNORE); D.m = m; D.p = p; var T := {}
		for s in m.get_surface_count():
			if not int(m.surface_get_name(s)) in [0, 1, 2]: continue          # 1 = Asphalt: auch asphaltierte Geh- und Radwege decken sonst die Steine zu (dm, Kreisel Lidl)
			var A := m.surface_get_arrays(s); var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]
			for i in range(0, I.size(), 3):          # Dreiecke in ein 2-m-Raster einsortieren
				var u := V[I[i]]; var v := V[I[i + 1]]; var w := V[I[i + 2]]; if (v - u).cross(w - u).y > -1e-5: continue          # nur von oben sichtbare
				for gx in range(floori(minf(u.x, minf(v.x, w.x)) * .5), floori(maxf(u.x, maxf(v.x, w.x)) * .5) + 1):
					for gz in range(floori(minf(u.z, minf(v.z, w.z)) * .5), floori(maxf(u.z, maxf(v.z, w.z)) * .5) + 1):
						var g := Vector2i(gx, gz); if not T.has(g): T[g] = PackedVector3Array()
						T[g].append_array([u, v, w])
		D.T = T
	netze[k] = D; return D
## Hoechster Boden unter p (innerhalb +- HOECHST), sonst -INF
func _boden(k: Vector2i, p: Vector3) -> float:
	var g := Vector2i(floori(p.x * .5), floori(p.z * .5)); var best := -INF; var q := Vector2(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var D: Dictionary = _netz(k + Vector2i(dx, dz)) if absf(p.x + 1536.0 - (k.x + .5) * KACHEL) > 60.0 or absf(p.z + 2048.0 - (k.y + .5) * KACHEL) > 60.0 or (dx == 0 and dz == 0) else {}
			if not D.has("T") or not D.T.has(g): continue
			var L: PackedVector3Array = D.T[g]
			for i in range(0, L.size(), 3):
				var A := Vector2(L[i].x, L[i].z); var B := Vector2(L[i + 1].x, L[i + 1].z) - A; var C := Vector2(L[i + 2].x, L[i + 2].z) - A; var d := B.cross(C); if absf(d) < 1e-9: continue
				var r := q - A; var s := r.cross(C) / d; var t := B.cross(r) / d
				if s < -.002 or t < -.002 or s + t > 1.002: continue
				var y := L[i].y + s * (L[i + 1].y - L[i].y) + t * (L[i + 2].y - L[i].y); if absf(y - p.y) < HOECHST: best = maxf(best, y)
	return best
func _kachel(k: Vector2i) -> Vector3:
	var D := _netz(k); if not D.has("m"): return Vector3()
	var m: ArrayMesh = D.m; var S: Array = m.get("_surfaces"); var n := 0; var ge := 0; var hoch := 0.0
	for s in m.get_surface_count():
		if int(m.surface_get_name(s)) != 3: continue
		var A := m.surface_get_arrays(s); var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]; var C: PackedColorArray = A[Mesh.ARRAY_COLOR]; var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]; var N: PackedVector3Array = A[Mesh.ARRAY_NORMAL]
		# Oberkante: Dreiecke, die nach oben zeigen, nur Randsteine (COLOR.r = 0), nicht Mauern
		var oben := {}                           # gerundeter Ort -> noetige Hoehe
		for i in range(0, I.size(), 3):
			var u := V[I[i]]; var v := V[I[i + 1]]; var w := V[I[i + 2]]; if C[I[i]].r > .5: continue
			var nn := (w - u).cross(v - u).normalized(); if nn.y < .8: continue
			for e: Array in [[u, v], [v, w], [w, u]]:
				for t: float in [0.0, .25, .5, .75]:
					var p: Vector3 = (e[0] as Vector3).lerp(e[1], t); var b := _boden(k, p); if b == -INF: continue
					var f := b + LUFT - p.y; if f <= .0005: continue
					for x: Vector3 in ([e[0]] if t == 0.0 else [e[0], e[1]]): var o := (x * 1000.0).round(); oben[o] = maxf(oben.get(o, 0.0), f)
			n += 3
		if oben.is_empty(): continue
		var B: PackedByteArray = S[s].vertex_data; var bb: AABB = S[s].aabb
		if B.size() < V.size() * 12: push_error("anderes Format"); return Vector3()
		for i in V.size():
			var f: float = oben.get((V[i] * 1000.0).round(), 0.0); if f <= 0.0: continue
			if absf(B.decode_float(i * 12 + 4) - V[i].y) > .001: push_error("Punktlage passt nicht"); return Vector3()
			B.encode_float(i * 12 + 4, V[i].y + f); ge += 1; hoch = maxf(hoch, f); bb = bb.expand(V[i] + Vector3.UP * f)
		S[s].vertex_data = B; S[s].aabb = bb
	if ge > 0 and not a.has("trocken"):
		m.set("_surfaces", S); var neu: String = str(a.get("ziel", "res://baked/ground")) + "/neu_%d_%d.res" % [k.x, k.y]
		if ResourceSaver.save(m, neu, ResourceSaver.FLAG_COMPRESS) != OK: push_error("Speichern ging nicht"); return Vector3()
		if not a.has("ziel"): DirAccess.rename_absolute(ProjectSettings.globalize_path(neu), ProjectSettings.globalize_path(D.p))
	return Vector3(n, ge, hoch)
