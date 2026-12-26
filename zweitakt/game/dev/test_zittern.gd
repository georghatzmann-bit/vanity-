extends SceneTree
## ZITTERN UND FLIEGENDE SACHEN beim Fahren mit hoher Bildrate. Braucht ein Bild (tools/run.sh) und eine feste Bildrate:
##   tools/run.sh 320x180 --fixed-fps 144 --script res://dev/test_zittern.gd -- --nur=welt [--weg=30] [--kmh=50] [--bilder=Ordner]
##   --nur=welt      Faehrt durch den Ort und liest je Bild zurueck, wo Baeume, Buesche, Gras und Kleinkram WIRKLICH gezeichnet werden. Nichts davon darf sich je bewegen.
##                   (Bis 0.2.1 flogen sie bei jedem Nachladen fuer ein paar Bilder quer durchs Bild: Godot blendete zwischen dem alten und dem neuen Baum auf demselben Platz.)
##   --nur=vektor    Kamera steht, die Welt laedt nach: Die Bewegungsvektoren (FSR, Unschaerfe) muessen Null bleiben, sonst flimmern und verschmieren stehende Baeume.
var a := {}; var g: Node; var geo: Node; var welt: Node3D; var cam: Camera3D; var fehler := 0
func _initialize() -> void: _lauf.call_deferred()
func gut(ok: bool, s: String) -> void:
	print(("  ok     " if ok else "  FEHLER ") + s); if not ok: fehler += 1
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "mittel")); g.state = g.new_state(); g.state.hour = 15.5; g.state.weather = "klar"; g.in_menu = false
	var nur := str(a.get("nur", "welt,vektor")).split(","); cam = Camera3D.new(); cam.far = float(a.get("sicht", "400")); cam.near = .1; cam.fov = 60; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; root.add_child(cam); cam.make_current(); _stelle(0.0)
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(Array(str(a.get("teile", "ground,nature,props")).split(",")))
	if not a.has("teile") or not "sky" in str(a.teile): var l := DirectionalLight3D.new(); l.rotation = Vector3(-.8, .6, 0); root.add_child(l); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .68, .82); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.7, .75, .8); var we := WorldEnvironment.new(); we.environment = e; root.add_child(we)
	for i in 6: await process_frame
	if "welt" in nur: await _welt()
	if "vektor" in nur: await _vektor()
	print("FEHLER: %d" % fehler if fehler else "ALLES GUT"); quit(1 if fehler else 0)
# Strecke: gerade durch ein Wohngebiet
var von := Vector2(290, 640); var nach := Vector2(120, 860)
func _stelle(weg: float) -> void:
	var r := (nach - von).normalized(); var p := von + r * weg; var h: float = geo.height(p.x, p.y); cam.look_at_from_position(Vector3(p.x, h + 2.4, p.y), Vector3(p.x + r.x * 10.0, h + 2.0, p.y + r.y * 10.0))
## Echte Orte: alles, was es in der Welt gibt, je Netzart nach Ort sortiert
var _orte := {}
func _ort(x: float, z: float) -> int: return int(floorf(x * 20.0)) * 200000 + int(floorf(z * 20.0))
func _welt() -> void:
	print("== WELT: steht alles still, waehrend nachgeladen wird? (%d Bilder je Sekunde, %s km/h)" % [roundi(1.0 / maxf(root.get_process_delta_time(), 1e-4)), a.get("kmh", "50")])
	var na: Node3D = welt.sys.nature; var nb: PackedFloat32Array = na._nah; for i in nb.size() / 16: _orte[_ort(nb[i * 16 + 3], nb[i * 16 + 11])] = true
	var v := float(a.get("kmh", "50")) / 3.6; var weg := 0.0; var ziel := float(a.get("weg", "30")); var bilder := 0; var schlecht := 0; var am_meisten := 0; var gras_schlecht := 0; var gras_weit := 0.0; var ordner := str(a.get("bilder", "")); var arten := {}
	while weg < ziel:
		weg += v * root.get_process_delta_time(); _stelle(weg); await RenderingServer.frame_post_draw; bilder += 1; var c := cam.global_position; var falsch := 0
		for k: String in na._mm:
			var n: MultiMeshInstance3D = na._mm[k]; if not n.visible: continue
			var m := n.multimesh; var b := RenderingServer.multimesh_get_buffer(m.get_rid()); var anz := m.visible_instance_count if m.visible_instance_count >= 0 else m.instance_count
			for i in anz: var o := i * 16; var x := b[o + 3]; var z := b[o + 11]; if not (_orte.has(_ort(x, z)) or _orte.has(_ort(x + .02, z)) or _orte.has(_ort(x, z + .02)) or _orte.has(_ort(x + .02, z + .02)) or _orte.has(_ort(x - .02, z)) or _orte.has(_ort(x, z - .02)) or _orte.has(_ort(x - .02, z - .02))): falsch += 1; arten[k] = int(arten.get(k, 0)) + 1
		var gf := 0
		for R: Dictionary in na._ringe:
			for q: MeshInstance3D in R.da.values(): var d := q.get_global_transform_interpolated().origin.distance_to(q.global_position); if d > .01: gf += 1; gras_weit = maxf(gras_weit, d)
		if falsch > 0: schlecht += 1; am_meisten = maxi(am_meisten, falsch)
		if gf > 0: gras_schlecht += 1
		if ordner != "": root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [ordner, bilder], .9)
		if a.has("laut") and (falsch or gf): print("   Bild %4d  %5.1f m  falsche Baeume %5d  falsche Graskacheln %3d (bis %.0f m daneben)" % [bilder, weg, falsch, gf, gras_weit])
	gut(schlecht == 0, "Baeume und Buesche stehen, wo sie hingehoeren: %d von %d Bildern falsch, hoechstens %d Stueck auf einmal %s" % [schlecht, bilder, am_meisten, arten.keys().slice(0, 6) if arten else ""])
	gut(gras_schlecht == 0, "Graskacheln: %d von %d Bildern falsch, bis %.0f m daneben" % [gras_schlecht, bilder, gras_weit])
## Bewegungsvektoren aus dem Bildpuffer holen
class Lese extends CompositorEffect:
	var roh: PackedByteArray; var gr := Vector2i.ZERO; var fmt := -1
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT; needs_motion_vectors = true; access_resolved_color = true; access_resolved_depth = true
	func _render_callback(_t: int, rda: RenderData) -> void:
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; if b == null or not b.has_texture("render_buffers", "velocity"): gr = Vector2i.ZERO; return
		var rd := RenderingServer.get_rendering_device(); var t := b.get_velocity_layer(0); gr = b.get_internal_size(); fmt = rd.texture_get_format(t).format; roh = rd.texture_get_data(t, 0)
func _vektor() -> void:
	print("== VEKTOR: Kamera steht, Welt laedt nach: bewegt sich etwas im Bewegungsbild?")
	root.use_taa = true; var l := Lese.new(); var co := Compositor.new(); co.compositor_effects = [l]; cam.compositor = co; var na: Node3D = welt.sys.nature; var pr: Node3D = welt.sys.get("props"); welt.set_process(false)
	RenderingServer.global_shader_parameter_set("wind", Vector3.ZERO); _stelle(0.0); var c := cam.global_position; for i in 5: await process_frame
	var schlimm := 0; var bilder := 0; var weg := 0.0; var anteil := 0.0; var weit := 0.0
	while weg < 24.0:
		weg += 14.0 * root.get_process_delta_time(); var p := c + Vector3(weg * .6, 0, weg * .8); na.stream(p); if pr: pr.stream(p)
		await RenderingServer.frame_post_draw; bilder += 1; if l.gr == Vector2i.ZERO: continue
		var im := Image.create_from_data(l.gr.x, l.gr.y, false, Image.FORMAT_RGH, l.roh); var n := 0
		for y in range(0, l.gr.y, 2):
			for x in range(0, l.gr.x, 2): var f := im.get_pixel(x, y); if f.r > -.9 and (absf(f.r) > .002 or absf(f.g) > .002): n += 1; weit = maxf(weit, maxf(absf(f.r), absf(f.g)))
		var q := float(n) / (l.gr.x * l.gr.y / 4.0); if q > .0005: schlimm += 1; anteil = maxf(anteil, q)
		if a.has("laut") and n: print("   Bild %4d  %4.1f %% des Bildes mit falscher Bewegung" % [bilder, q * 100.0])
	gut(schlimm == 0 and bilder > 0 and l.gr != Vector2i.ZERO, "Bewegungsbild ruhig: %d von %d Bildern mit falscher Bewegung, bis %.1f %% der Bildflaeche, bis %.0f %% der Bildbreite weit (Puffer %s)" % [schlimm, bilder, anteil * 100.0, weit * 100.0, l.gr])
