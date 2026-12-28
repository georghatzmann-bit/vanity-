extends SceneTree
## Macht aus game/baked/bld_raw/* (tools/bake_buildings.py, blender/fenster.py) die Laufzeitdateien game/baked/buildings_*.res
## Aufruf: godot --headless --path game --script res://dev/bake_buildings.gd [-- nur=tex|atlas|netze|teile|umfeld]
const RAW := "res://baked/bld_raw/"
const OUT := "res://baked/buildings_"
func _initialize() -> void:
	var a := OS.get_cmdline_user_args(); var nur := a[0].get_slice("=", 1) if a.size() else ""
	if nur == "" or nur == "tex" or nur == "atlas": texturen(nur == "atlas")
	if nur == "" or nur == "teile": teile()
	if nur == "" or nur == "netze": netze()
	if nur == "" or nur == "umfeld": umfeld()
	quit()
func ladbild(f: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(RAW + f))
func texturen(nur_atlas := false) -> void:
	var t := Time.get_ticks_msec()
	for art in [] if nur_atlas else ["alb", "nor", "orm"]:
		var L: Array[Image] = []
		for i in 16:
			var im := ladbild("tex/%02d_%s.png" % [i, art]); im.convert(Image.FORMAT_RGB8)
			if art == "nor": im.generate_mipmaps(true); im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
			else: im.generate_mipmaps(); im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB if art == "alb" else Image.COMPRESS_SOURCE_GENERIC)
			L.append(im)
		var arr := Resource.new(); arr.set_meta("bilder", L); ResourceSaver.save(arr, OUT + "tex_%s.res" % art, ResourceSaver.FLAG_COMPRESS); print("Textur-Feld ", art, " ", L[0].get_format(), " ", L[0].get_size())
	for n in ["dachatlas", "schilder"] if nur_atlas else ["dachatlas", "raeume", "schilder"]:
		if not FileAccess.file_exists(RAW + n + ".png"): continue
		var im := ladbild(n + ".png")
		if n == "schilder": im.convert(Image.FORMAT_L8); im.generate_mipmaps(); im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC)
		else: im.convert(Image.FORMAT_RGB8); im.generate_mipmaps(); im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
		ResourceSaver.save(ImageTexture.create_from_image(im), OUT + n + ".res", ResourceSaver.FLAG_COMPRESS)
	print("Texturen %d ms" % (Time.get_ticks_msec() - t))
## Umfeldkarte fuer Spiegelungen (tools/bake_buildings_umfeld.py): Hoehe als halbe Kommazahl, Farbe + Art gepackt
func umfeld() -> void:
	var B := FileAccess.get_file_as_bytes(RAW + "umfeld_h.f16"); var h := Image.create_from_data(1536, 2048, false, Image.FORMAT_RH, B); var f := ladbild("umfeld_f.png"); f.convert(Image.FORMAT_RGBA8); f.generate_mipmaps(); f.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	var r := Resource.new(); r.set_meta("hoch", ImageTexture.create_from_image(h)); r.set_meta("farbe", ImageTexture.create_from_image(f)); ResourceSaver.save(r, OUT + "umfeld.res", ResourceSaver.FLAG_COMPRESS); print("Umfeldkarte ", h.get_size())
func teile() -> void:
	var B := FileAccess.get_file_as_bytes(RAW + "teile.bin"); var M: Array = JSON.parse_string(FileAccess.get_file_as_string(RAW + "teile.json")); var D := {}
	for m in M:
		var o := int(m.off); var n := int(m.nv); var A := []; A.resize(Mesh.ARRAY_MAX)
		A[Mesh.ARRAY_VERTEX] = v3(B, o, n); o += n * 12; A[Mesh.ARRAY_NORMAL] = v3(B, o, n); o += n * 12; A[Mesh.ARRAY_TEX_UV] = v2(B, o, n); o += n * 8; A[Mesh.ARRAY_CUSTOM0] = B.slice(o, o + n * 4)
		var lods := {}
		for i in m.lods.size():
			var I := B.slice(int(m.lods[i][0]), int(m.lods[i][0]) + int(m.lods[i][1]) * 4).to_int32_array()
			if i == 0: A[Mesh.ARRAY_INDEX] = I
			else: lods[float(m.edge[i])] = I
		var me := ArrayMesh.new(); me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, A, [], lods, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT); me.resource_name = m.name; D[m.name] = me
	var r := Resource.new(); r.set_meta("teile", D); ResourceSaver.save(r, OUT + "teile.res", ResourceSaver.FLAG_COMPRESS); print("Teile: ", D.size())
func netze() -> void:
	var t := Time.get_ticks_msec(); var J: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RAW + "netze.json")); var f := FileAccess.open(RAW + "netze.bin", FileAccess.READ); var Z := {}; var K := []
	for m in J.netze:
		f.seek(int(m.off)); var n := int(m.nv)
		if m.art == "koll":
			var B := f.get_buffer(n * 12); var no := int(m.nocc); var ov := f.get_buffer(no * 12); var oi := f.get_buffer(int(m.ni) * 4)
			K.append({i = m.i, j = m.j, o = Vector3(m.o[0], m.o[1], m.o[2]), flaechen = v3(B, 0, n), ov = v3(ov, 0, no), oi = oi.to_int32_array()}); continue
		var B := f.get_buffer(n * 48 + int(m.ni) * 4); var o := 0; var A := []; A.resize(Mesh.ARRAY_MAX)
		A[Mesh.ARRAY_VERTEX] = v3(B, 0, n); o = n * 12; A[Mesh.ARRAY_NORMAL] = v3(B, o, n); o += n * 12; A[Mesh.ARRAY_TEX_UV] = v2(B, o, n); o += n * 8; A[Mesh.ARRAY_TEX_UV2] = v2(B, o, n); o += n * 8
		var c := PackedColorArray(); c.resize(n); var cb := B.slice(o, o + n * 4)
		for q in n: c[q] = Color8(cb[q * 4], cb[q * 4 + 1], cb[q * 4 + 2], cb[q * 4 + 3])
		A[Mesh.ARRAY_COLOR] = c; o += n * 4; A[Mesh.ARRAY_CUSTOM0] = B.slice(o, o + n * 4); o += n * 4; A[Mesh.ARRAY_INDEX] = B.slice(o).to_int32_array()
		var key := "%s_%s_%s" % ["fern" if m.art == "fern" else "nah", str(m.i), str(m.j)]
		if not Z.has(key): Z[key] = {art = "fern" if m.art == "fern" else "nah", i = m.i, j = m.j, o = Vector3(m.o[0], m.o[1], m.o[2]), teile = []}
		Z[key].teile.append([m.art, A, Vector3(m.o[0], m.o[1], m.o[2])])
	var P := {nah = [], fern = []}
	for k in Z:
		var z: Dictionary = Z[k]; var me := ArrayMesh.new(); var namen := []
		for s in z.teile:
			var A: Array = s[1]
			if s[2] != z.o:
				var d: Vector3 = s[2] - z.o; var v: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
				for q in v.size(): v[q] += d
				A[Mesh.ARRAY_VERTEX] = v
			me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, A, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | (Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)); namen.append(s[0])
		P[z.art].append({i = z.i, j = z.j, o = z.o, netz = me, flaechen = namen})
	# Nah-Netze in 4 Pakete teilen (laden in Threads)
	for q in 4:
		var r := Resource.new(); var L := []
		for i in range(q, P.nah.size(), 4): L.append(P.nah[i])
		r.set_meta("zellen", L); ResourceSaver.save(r, OUT + "nah%d.res" % q, ResourceSaver.FLAG_COMPRESS)
	var rf := Resource.new(); rf.set_meta("zellen", P.fern); ResourceSaver.save(rf, OUT + "fern.res", ResourceSaver.FLAG_COMPRESS)
	var rl := Resource.new(); rl.set_meta("koll", K); rl.set_meta("teile", J.teile); rl.set_meta("namen", J.namen); rl.set_meta("rahmen", J.rahmen); rl.set_meta("akzent", J.akzent); rl.set_meta("tueren", J.tueren); rl.set_meta("texte", J.texte)
	rl.set_meta("lage", FileAccess.get_file_as_bytes(RAW + "teile_lage.bin").to_float32_array()); ResourceSaver.save(rl, OUT + "lage.res", ResourceSaver.FLAG_COMPRESS)
	print("Netze: nah %d fern %d koll %d  %d ms" % [P.nah.size(), P.fern.size(), K.size(), Time.get_ticks_msec() - t])
func v3(b: PackedByteArray, o: int, n: int) -> PackedVector3Array: return b.slice(o, o + n * 12).to_vector3_array()
func v2(b: PackedByteArray, o: int, n: int) -> PackedVector2Array: return b.slice(o, o + n * 8).to_vector2_array()
