extends SceneTree
## Misst, wie lange das Fenster beim ersten Uebersetzen steht: einmal wie bis 0.2.4 (alles kommt in einem Bild), einmal mit core/vorlauf.gd. Fuer jeden Lauf ein leeres XDG_DATA_HOME nehmen.
##   tools/run.sh 640x360 --script res://dev/vorlauf_studio.gd -- [--mit] [--stufe=mittel] [--anzahl=20] [--bild=/tmp/x.png]
var _t := 0; var _lang := 0; var _n := 0; var _ueber := 0
func _initialize() -> void: _los.call_deferred()
func _process(_d: float) -> bool:
	var j := Time.get_ticks_msec(); if _t > 0: _lang = maxi(_lang, j - _t); _n += 1; if j - _t > 1000: _ueber += 1
	_t = j; return false
func _zeile(was: String, ab: int) -> void: print("[Messung] %s: %d ms, %d Bilder, laengstes %d ms, %d Bilder ueber 1 s, Fassungen %d, beim Zeichnen bestellt %d, nebenher verfeinert %d (nur das Uebrige kann ein Bild aufhalten)" % [was, Time.get_ticks_msec() - ab, _n, _lang, _ueber, load("res://scripts/core/startklar.gd").shader(), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW), Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)]); _lang = 0; _n = 0; _ueber = 0
class Welt extends Node:
	signal progress(t: String, f: float)
	var letzter := ""
	func melde(t: String, f: float) -> void: letzter = t; progress.emit(t, f)
func _los() -> void:
	var SK: Script = load("res://scripts/core/startklar.gd"); var G: Node = root.get_node("Game"); G.fluechtig = true; G.settings.stufe_auto = false; G.settings.preset = SK.wert("--stufe", "mittel"); root.disable_3d = true
	var welt := Welt.new(); root.add_child(welt); var laden: Control = load("res://scripts/ui/laden.gd").new(); root.add_child(laden); laden.verbinde(welt); welt.melde("Gelände und Straßen", .4); await process_frame
	var ab := Time.get_ticks_msec(); var v: Node = null
	if SK.arg("--mit"): v = load("res://scripts/core/vorlauf.gd").new(); root.add_child(v); v._dateien = []          # hier zaehlen nur die Shader der Buehne: So sind beide Laeufe gleich viel Arbeit
	var dort := Node3D.new(); root.add_child(dort); dort.visible = false; var i := 0
	for f: String in ResourceLoader.list_directory("res://shaders/"):
		if not f.ends_with(".gdshader") or i >= int(SK.wert("--anzahl", "20")): continue
		var s: Shader = load("res://shaders/" + f); if s.get_mode() != Shader.MODE_SPATIAL: continue
		var m := ShaderMaterial.new(); m.shader = s; var k := MeshInstance3D.new(); k.mesh = SphereMesh.new() if i % 2 else BoxMesh.new(); k.material_override = m; k.position = Vector3(i % 6 - 2.5, i / 6 - 1.0, 0); dort.add_child(k); i += 1; await process_frame
	var b: Node3D = load("res://scripts/bike/bike_visual.gd").new(); dort.add_child(b); b.setup("s51", G.stock_config("s51")); b.position.z = 2.0
	var c := Camera3D.new(); root.add_child(c); c.position = Vector3(0, 1, 6); c.make_current(); var l := DirectionalLight3D.new(); l.shadow_enabled = true; root.add_child(l); l.rotation = Vector3(-.8, .5, 0)
	load("res://scripts/world/sky.gd").viewport_anwenden(root, str(G.settings.preset)); _zeile("laden", ab); ab = Time.get_ticks_msec()
	if v:
		var foto: bool = SK.wert("--bild") != ""; if foto: _foto.call_deferred(SK.wert("--bild"), welt)
		await v.warten(welt, .72, .86); _zeile("warten", ab); ab = Time.get_ticks_msec()
	root.disable_3d = false; dort.visible = true; for k in 6: await process_frame
	_zeile("erste 6 Bilder der Stadt", ab); quit()
func _foto(p: String, welt: Node) -> void:
	while not welt.letzter.begins_with("Grafik wird"): await process_frame
	for k in 4: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(p)
