extends SceneTree
## Headless-Bakeskript BODEN: godot --headless --path . --script res://dev/bake_ground.gd -- --stage=ortho|tex|mesh [--raw=/pfad/boden]
## Liest Zwischenstaende aus tools/bake_ground.py, komprimiert (BC1/BC7) und schreibt nach res://baked/.
var raw := "/tmp/claude-0/s/774785565310/scratchpad/boden"
func _initialize() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if OS.has_environment("ZT_RAW"): raw = OS.get_environment("ZT_RAW") + "/boden"
	raw = a.get("raw", raw)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://baked"))
	for st in str(a.get("stage", "ortho,tex,mesh,umland")).split(","):
		var t := Time.get_ticks_msec(); call("st_" + st); print("[bake_ground] %s fertig: %d ms" % [st, Time.get_ticks_msec() - t])
	quit()

## DDS mit DX10-Kopf (Array). fmt: 72 = BC1_SRGB, 71 = BC1, 78 = BC3_SRGB, 77 = BC3, 99 = BC7_SRGB, 98 = BC7, 83 = BC5
func dds_open(path: String, w: int, h: int, mips: int, layers: int, fmt: int, blk: int) -> FileAccess:
	var f := FileAccess.open(path, FileAccess.WRITE)
	for v in [0x20534444, 124, 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000, h, w, int((w + 3) / 4) * int((h + 3) / 4) * blk, 0, mips]: f.store_32(v)
	for i in 11: f.store_32(0)
	for v in [32, 4, 0x30315844, 0, 0, 0, 0, 0]: f.store_32(v)
	for v in [0x1000 | 0x400000 | 0x8, 0, 0, 0, 0]: f.store_32(v)
	for v in [fmt, 3, 0, layers, 0]: f.store_32(v)
	return f

func st_ortho() -> void:
	var f: FileAccess
	for l in 48:
		var im := Image.load_from_file("%s/ortho/%02d.png" % [raw, l]); im.convert(Image.FORMAT_RGB8); im.generate_mipmaps()
		im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
		if l == 0: print(im.get_format(), " mips ", im.get_mipmap_count()); f = dds_open("res://baked/ortho_array.dds", 2048, 2048, im.get_mipmap_count() + 1, 48, 72, 8)
		f.store_buffer(im.get_data())
	f.close()

func _dds_one(name: String, out: String, fmt: int, mode: int, src: int, blk: int) -> void:
	var im := Image.load_from_file("%s/tex/%s.png" % [raw, name]); im.generate_mipmaps(); im.compress(mode, src)
	var f := dds_open("res://baked/ground/%s.dds" % out, im.get_width(), im.get_height(), im.get_mipmap_count() + 1, 1, fmt, blk); f.store_buffer(im.get_data()); f.close()
	print("  ", out, " ", im.get_format())

## Detailschichten (BC7-Arrays) und Karten
func st_tex() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://baked/ground"))
	for k in ["a", "n"]:
		var f: FileAccess
		for l in 16:
			var im := Image.load_from_file("%s/tex/%s%02d.png" % [raw, k, l]); im.convert(Image.FORMAT_RGBA8); im.generate_mipmaps(false)
			var t := Time.get_ticks_msec(); im.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB if k == "a" else Image.COMPRESS_SOURCE_GENERIC)
			if l == 0: f = dds_open("res://baked/ground/layers_%s.dds" % k, 2048, 2048, im.get_mipmap_count() + 1, 16, 99 if k == "a" else 98, 16)
			f.store_buffer(im.get_data()); print("  Schicht ", k, l, " ", im.get_format(), " ", Time.get_ticks_msec() - t, " ms")
		f.close()
	_dds_one("cracks", "cracks", 98, Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC, 16)
	_dds_one("atlas_a", "atlas_a", 99, Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB, 16)
	_dds_one("atlas_n", "atlas_n", 98, Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC, 16)
	st_maps()
func st_maps() -> void:
	_dds_one("ctrl", "ctrl", 98, Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC, 16)
	_dds_one("tint", "tint", 72, Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB, 8)
	_dds_one("nrm", "nrm", 98, Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC, 16)

func st_umland() -> void:
	_dds_one("umland", "umland", 72, Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB, 8); _convert(raw + "/mesh/umland.bin", "res://baked/ground/umland.res", "")
func _head(f: FileAccess) -> Variant: return JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
func _part(f: FileAccess, base: int, a: Array) -> PackedByteArray: f.seek(base + int(a[0])); return f.get_buffer(int(a[1]))
## Kachelnetze -> ArrayMesh (.res), Kollisionsformen -> ConcavePolygonShape3D (.res)
func _convert(src: String, dst: String, col: String) -> Vector2i:
	var f := FileAccess.open(src, FileAccess.READ); var h: Dictionary = _head(f); var base := f.get_position(); var m := ArrayMesh.new(); var nt := 0
	for s in h.surf:
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _part(f, base, s.a[0]).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = _part(f, base, s.a[1]).to_vector3_array(); a[Mesh.ARRAY_TEX_UV] = _part(f, base, s.a[2]).to_vector2_array(); a[Mesh.ARRAY_TEX_UV2] = _part(f, base, s.a[3]).to_vector2_array(); a[Mesh.ARRAY_COLOR] = _part(f, base, s.a[4]).to_color_array(); a[Mesh.ARRAY_INDEX] = _part(f, base, s.a[5]).to_int32_array()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); m.surface_set_name(m.get_surface_count() - 1, str(int(s.id))); nt += a[Mesh.ARRAY_INDEX].size() / 3
	ResourceSaver.save(m, dst, ResourceSaver.FLAG_COMPRESS)
	if col != "" and h.phy.size():
		var r := Resource.new(); var d := {}
		for p in h.phy: var sh := ConcavePolygonShape3D.new(); sh.set_faces(_part(f, base, p.a).to_vector3_array()); d[int(p.id)] = sh
		r.set_meta("formen", d); ResourceSaver.save(r, col, ResourceSaver.FLAG_COMPRESS)
	return Vector2i(nt, 0)
func st_mesh() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://baked/ground")); var n := 0; var only := OS.get_environment("ZT_TILES")
	for r in 32:
		for c in 24:
			if only != "" and not only.split(";").has("%d,%d" % [c, r]): continue
			n += _convert("%s/mesh/t_%d_%d.bin" % [raw, c, r], "res://baked/ground/t_%d_%d.res" % [c, r], "res://baked/ground/c_%d_%d.res" % [c, r]).x
	_convert(raw + "/mesh/bridge.bin", "res://baked/ground/bridge.res", "res://baked/ground/c_bridge.res"); _convert(raw + "/mesh/water.bin", "res://baked/ground/water.res", "")
	print("  nah: ", n, " Dreiecke")
	if only != "": return
	for k in ["mid", "far"]:
		var f := FileAccess.open("%s/mesh/%s.bin" % [raw, k], FileAccess.READ); var h: Array = _head(f); var base := f.get_position(); var ms: Array[ArrayMesh] = []
		for e in h: var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = _part(f, base, [e[0], e[1]]).to_vector3_array(); a[Mesh.ARRAY_INDEX] = _part(f, base, [e[2], e[3]]).to_int32_array(); var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); ms.append(m)
		var r := Resource.new(); r.set_meta("netze", ms); ResourceSaver.save(r, "res://baked/ground/%s.res" % k, ResourceSaver.FLAG_COMPRESS)
	st_fields()
## Hoehen-/Artenraster: Feinkacheln werden als Abweichung vom 2-m-Raster einzeln komprimiert
func st_fields() -> void:
	var f := FileAccess.open(raw + "/mesh/fields.bin", FileAccess.READ); var h: Dictionary = _head(f); var r := Resource.new(); var b := 1537 * 2049 * 2; r.set_meta("hoehe", f.get_buffer(b).compress(FileAccess.COMPRESSION_ZSTD)); r.set_meta("art", f.get_buffer(3072 * 4096).compress(FileAccess.COMPRESSION_ZSTD))
	var dn := int(h.deck.nx) * int(h.deck.nz) * 4; r.set_meta("deck", f.get_buffer(dn).to_float32_array()); r.set_meta("deck_lage", Rect2i(int(h.deck.x0), int(h.deck.z0), int(h.deck.nx), int(h.deck.nz))); var fein := {}
	for t in h.tiles: fein[Vector2i(int(t[0]), int(t[1]))] = f.get_buffer(257 * 257 * 3).compress(FileAccess.COMPRESSION_ZSTD)
	r.set_meta("fein", fein); ResourceSaver.save(r, "res://baked/ground/fields.res")
