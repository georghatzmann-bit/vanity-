extends SceneTree
## Shader uebersetzen ohne Bild und ohne Grafikplatz (3 s): zeigt Schreibfehler mit Zeile.
## godot --headless --path game --script res://dev/shader_pruefen.gd -- res://shaders/bld_teil.gdshader ...   (ohne Liste: alle in shaders/)
func _init() -> void:
	var l := OS.get_cmdline_user_args(); var n := 0; var f := 0
	if l.is_empty():
		for d in DirAccess.get_files_at("res://shaders"): if d.ends_with(".gdshader"): l.append("res://shaders/" + d)
	for p in l:
		var s: Shader = load(p); n += 1
		if s == null or s.get_shader_uniform_list().is_empty() and s.code.contains("\nuniform "): f += 1; print("FEHLER ", p)
	print("Shader geprueft: ", n, " fehlerhaft: ", f); quit()
