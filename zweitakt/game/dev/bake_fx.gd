extends SceneTree
## Wandelt baked/fx_*.bin (tools/bake_fx.py) in blockgepackte Texturen: godot --headless --path game --script res://dev/bake_fx.gd
func _initialize() -> void:
	for n in ["rauch", "feuer"]:
		var b := FileAccess.get_file_as_bytes("res://baked/fx_%s.bin" % n); var g := 1024 * 1024 * 4
		for i in 2:
			var im := Image.create_from_data(1024, 1024, false, Image.FORMAT_RGBA8, b.slice(i * g, (i + 1) * g)); im.generate_mipmaps(); im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC); var t := ImageTexture.create_from_image(im); var p := "res://baked/fx_%s_%s.res" % [n, "ab"[i]]; ResourceSaver.save(t, p, ResourceSaver.FLAG_COMPRESS); print(p, " ", im.get_format(), " ", im.get_data_size() / 1024, " KB")
	quit()
