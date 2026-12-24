extends Node
## WOLKENBILDER fuer den Himmel. Die Haufenwolken werden in zwei HDR-Bilder der oberen Halbkugel gerechnet (shaders/sky_wolken.gdshader):
## eines ist zu sehen, das andere entsteht kachelweise ueber viele Bilder; danach wird weich ueberblendet und getauscht. Wind und Fahrt
## seit der Aufnahme verschiebt der Himmel-Shader (global himmel_bild). So kostet jedes Bild nur einen kleinen Teil, egal wie gross der Bildschirm ist.
##   setup(texturen, himmel_material) · stufe(kante, teile, schritte, licht_fein)
##   bild(werte, versatz, ruht)      einmal je Bild; werte = Shaderwerte, versatz = Wind + Kamera in km
##   voll(werte, versatz)            alles in einem Rutsch (Laden, Ortswechsel, Wetter im Menue)
const SPRUNG := .22                               ## km: weiter als das seit der Aufnahme bewegt = sofort neu
var anteil := 0.0                                 ## Anteil von Bild B (0..1)
var _vp: Array[SubViewport] = []; var _r: Array[ColorRect] = []; var _mat := ShaderMaterial.new(); var _himmel: ShaderMaterial
var _kante := 0; var _teile := 6; var _ab: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]; var _vorn := 0; var _k := -1; var _blende := false; var _leer := true; var _stand := []; var _merk := []; var _gez := -1; var _alt_teile := 0

func setup(tex: Dictionary, himmel: ShaderMaterial) -> void:
	_himmel = himmel; _mat.shader = load("res://shaders/sky_wolken.gdshader")
	for n: String in ["streuung", "mie", "wetter", "wolken", "wolken_fein"]: _mat.set_shader_parameter(n, tex.get(n))
	for i in 2:
		var v := SubViewport.new(); v.name = "Wolkenbild%d" % i; v.disable_3d = true; v.use_hdr_2d = true; v.transparent_bg = true; v.gui_disable_input = true; v.size = Vector2i(16, 16)
		v.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER; v.render_target_update_mode = SubViewport.UPDATE_DISABLED; v.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
		var r := ColorRect.new(); r.material = _mat; r.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(r); add_child(v); _vp.append(v); _r.append(r)
		_himmel.set_shader_parameter("wolken_a" if i == 0 else "wolken_b", v.get_texture())

func stufe(kante: int, teile: int, schritte: float, licht_fein: int) -> void:
	_teile = maxi(teile, 1); _mat.set_shader_parameter("steps", schritte); _mat.set_shader_parameter("licht_fein", licht_fein); _mat.set_shader_parameter("punkt", 2.4 / float(kante)); _himmel.set_shader_parameter("bild_n", float(kante))
	if teile != _alt_teile: _alt_teile = teile; _k = -1                   # angefangenes Bild verwerfen: die Kacheln passen nicht mehr zusammen
	if kante == _kante: return                                             # nur feiner oder groeber: gilt ab dem naechsten Bild, nichts haelt an
	_kante = kante; for v in _vp: v.size = Vector2i(kante, kante)
	_leer = true; if not _merk.is_empty(): voll(_merk[0], _merk[1])      # sonst waere der Himmel bis zum naechsten Bild leer

func _rechne(i: int, von: Vector2i, gr: Vector2i) -> void:
	_r[i].position = von; _r[i].size = gr; _vp[i].render_target_update_mode = SubViewport.UPDATE_ONCE
func _beginne(i: int, werte: Dictionary, versatz: Vector2) -> void:
	for n: String in werte: _mat.set_shader_parameter(n, werte[n])
	_mat.set_shader_parameter("versatz", versatz); _ab[i] = versatz; _stand = [versatz, werte.get("sonne"), werte.get("bedeckung")]
	RenderingServer.global_shader_parameter_set("himmel_bild", Vector4(_ab[0].x, _ab[0].y, _ab[1].x, _ab[1].y))

func voll(werte: Dictionary, versatz: Vector2) -> void:
	_merk = [werte, versatz]; if _kante == 0: return
	var i := _vorn if _leer else 1 - _vorn; _beginne(i, werte, versatz); _rechne(i, Vector2i.ZERO, Vector2i(_kante, _kante)); _vorn = i; anteil = float(i); _k = -1; _blende = false; _leer = false

func bild(werte: Dictionary, versatz: Vector2, ruht: bool) -> void:
	var g0 := Engine.get_frames_drawn(); if g0 == _gez: return      # Fenster klein oder verdeckt: es wird nicht gezeichnet, also auch keine Kachel abhaken
	_gez = g0; _merk = [werte, versatz]
	if _leer or versatz.distance_to(_ab[_vorn]) > SPRUNG: voll(werte, versatz); return
	if _blende:
		anteil = move_toward(anteil, float(_vorn), 2.0 / float(_teile * _teile))
		if anteil == float(_vorn): _blende = false
	elif _k >= 0:
		var g := ceili(float(_kante) / float(_teile)); _rechne(1 - _vorn, Vector2i(_k % _teile, _k / _teile) * g, Vector2i(g, g)); _k += 1
		if _k >= _teile * _teile: _k = -1; _vorn = 1 - _vorn; _blende = true
	elif not ruht and not (_stand[0].distance_to(versatz) < .0004 and _stand[1] == werte.get("sonne") and _stand[2] == werte.get("bedeckung")):
		_k = 0; _beginne(1 - _vorn, werte, versatz)
