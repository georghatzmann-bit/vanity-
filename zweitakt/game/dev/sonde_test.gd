extends SceneTree
## Spiegelungssonde pruefen: faehrt ein Moped durch die Stadt, misst Zeichenaufrufe je Bild und Helligkeitsspruenge auf dem Moped (Flackern beim Weitersetzen).
##   tools/run.sh 640x360 --fixed-fps 60 --script res://dev/sonde_test.gd -- --sys=sky,ground,buildings --von=-56,950 --nach=-56,890 --bilder=150 --preset=hoch --out=/pfad/s_ [--hour=15] [--weather=regen] [--bike=s51] [--farbe=#e8452a] [--zeige=0,40,80] [--ohne=1 keine Sonde] [--stand=1 steht] [--wechsel=1 mit --stand: Sonde alle 60 Bilder neu] [--kam=seite,hoch,vor] [--szenen=15:klar:0+22.5:regen:1 [--blicke=…]] [--kosten=1]
func _initialize() -> void: _run.call_deferred()
class Halter extends Node3D:
	var st := {velocity = Vector3.ZERO}
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var geo := root.get_node("Geo"); var ev := root.get_node("Events"); var g := root.get_node("Game")
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var cam := Camera3D.new(); cam.far = 3000; cam.near = .05; cam.fov = 42; root.add_child(cam); cam.make_current(); g.camera = cam; g.settings.preset = str(a.get("preset", "hoch"))
	await w.build(Array(str(a.get("sys", "sky,ground")).split(",")))
	ev.time_changed.emit(float(a.get("hour", 15))); g.state.hour = float(a.get("hour", 15)); if a.has("weather"): ev.weather_changed.emit(str(a.weather))
	var h := Halter.new(); root.add_child(h); var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); h.add_child(v); v.setup(str(a.get("bike", "s51")), {parts = {}, colors = {lack = a.get("farbe", "#e8452a"), lack2 = "#c9ccce"}}); v.licht(a.has("licht"))
	var p0: PackedStringArray = str(a.get("von", "-56,950")).split(","); var p1: PackedStringArray = str(a.get("nach", "-56,890")).split(","); var A := Vector3(float(p0[0]), 0, float(p0[1])); var B := Vector3(float(p1[0]), 0, float(p1[1])); var ri := (B - A).normalized()
	var ort := func(t: float) -> Vector3: var q := A.lerp(B, t); q.y = geo.height(q.x, q.z) + .02; return q
	var so: Node3D = null
	if not a.has("ohne"): so = load("res://scripts/bike/moped_sonde.gd").new(); so.ziel = h; root.add_child(so)
	h.basis = Basis.looking_at(ri); var n := int(a.get("bilder", "150")); var zeig := Array(str(a.get("zeige", "0,%d,%d" % [n / 2, n - 1])).split(",")); var alt: Image = null; var max_auf := 0; var min_auf := 1 << 30; var spr := []; var zeiten := []; var rufe := []
	var seite := ri.cross(Vector3.UP); var k: PackedStringArray = str(a.get("kam", "2.6,1.15,.5")).split(","); h.position = ort.call(0.0)
	for i in n + 30:
		var t := maxf(0.0, (i - 30.0) / maxf(1, n - 1)); var p: Vector3 = ort.call(0.0 if a.has("stand") else t); h.st.velocity = ri * (A.distance_to(B) / n * 60.0) if i >= 30 and not a.has("stand") else Vector3.ZERO; h.position = p
		cam.look_at_from_position(p + seite * float(k[0]) + Vector3.UP * float(k[1]) + ri * float(k[2]), p + Vector3(0, .62, 0)); var t0 := Time.get_ticks_usec(); await process_frame; await RenderingServer.frame_post_draw; zeiten.append(Time.get_ticks_usec() - t0)
		if i < 30: continue
		if a.has("wechsel") and so and (i - 30) % 60 == 0: h.st.velocity = ri * (15.0 if (i / 60) % 2 == 0 else -15.0); so._neu = true; so._seit = 99.0         # stehend: Sonde abwechselnd 9 m davor und dahinter neu aufnehmen, sichtbar ist nur das Ueberblenden
		var auf := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); max_auf = maxi(max_auf, auf); min_auf = mini(min_auf, auf); rufe.append(auf)
		var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); if str(i - 30) in zeig: im.save_png(str(a.get("out", "/tmp/s_")) + "%03d.png" % (i - 30))
		var s := im.get_size(); var c := im.get_region(Rect2i(s.x * 3 / 10, s.y * 3 / 10, s.x * 4 / 10, s.y * 4 / 10)); c.resize(24, 14, Image.INTERPOLATE_TRILINEAR)
		if alt:
			var d := 0.0
			for y in 14:
				for x in 24: d += absf(c.get_pixel(x, y).get_luminance() - alt.get_pixel(x, y).get_luminance())
			spr.append(d / 336.0 * 255.0)
		alt = c
	var sp := spr.duplicate(); sp.sort(); var mi: float = sp[sp.size() / 2] if sp.size() else 0.0
	rufe.sort(); print("SONDE %s: Aufnahmen %d · Zeichenaufrufe je Bild %d..%d, Mitte %d · Helligkeitssprung je Bild: Mitte %.2f, 95%% %.2f, groesster %.2f (Bild %d) von 255" % [a.get("preset", "hoch"), so.aufnahmen if so else 0, min_auf, max_auf, rufe[rufe.size() / 2] if rufe.size() else 0, mi, sp[int(sp.size() * .95)] if sp.size() else 0.0, sp.back() if sp.size() else 0.0, spr.find(sp.back()) if sp.size() else -1])
	# Lichtstimmungen im Stand: --szenen=15:klar:0+22.5:regen:1 (Stunde:Wetter:Scheinwerfer), je ein Bild
	for sz: String in str(a.get("szenen", "")).split("+", false):
		var q := sz.split(":"); ev.time_changed.emit(float(q[0])); g.state.hour = float(q[0]); ev.weather_changed.emit(q[1]); v.licht(q.size() > 2 and q[2] == "1"); h.st.velocity = Vector3.ZERO
		for x in get_nodes_in_group("himmel"): if x.has_method("sofort"): x.sofort()
		if so: so._ort = Vector3(1e9, 0, 0); so._warte = 0; so._oben = 0.0; so._soll = 0.0; so._p[1].blend_distance = 60.0          # Sonde sofort gueltig neu aufnehmen
		var kk := 0
		for blick: String in str(a.get("blicke", str(a.get("kam", "2.6,1.15,.5")))).split("+"):                                 # --blicke=seite,hoch,vor[,zielhoch,zielvor]+…
			var f := blick.split(","); cam.look_at_from_position(h.position + seite * float(f[0]) + Vector3.UP * float(f[1]) + ri * float(f[2]), h.position + Vector3.UP * (float(f[3]) if f.size() > 3 else .62) + ri * (float(f[4]) if f.size() > 4 else 0.0))
			for i in (int(a.get("ruhe", "20")) if kk == 0 else 4): await process_frame
			await RenderingServer.frame_post_draw; var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.save_png(str(a.get("out", "/tmp/s_")) + "sz_%s_%s_%d.png" % [q[0], q[1], kk]); kk += 1
		print("Szene ", sz)
	# Kosten einer Aufnahme: Zeichenaufrufe in sechs Richtungen mit Sichtweite und LOD der Sonde (die Zaehlung von Godot laesst Sonden aus)
	if so and a.has("kosten"):
		v.visible = false; cam.fov = 90.0; cam.far = so._cfg[0]; root.size = Vector2i(256, 256); root.mesh_lod_threshold = so._cfg[3]; var auf := []
		for r: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK, Vector3.UP, Vector3.DOWN]:
			cam.look_at_from_position(h.position + Vector3.UP * .75, h.position + Vector3.UP * .75 + r, Vector3.UP if absf(r.y) < .5 else Vector3.RIGHT)
			for i in 3: await process_frame
			auf.append(root.get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		print("KOSTEN Aufnahme (%s): Zeichenaufrufe je Seite %s, zusammen %d, verteilt auf 6 Bilder" % [a.get("preset", "hoch"), auf, auf.reduce(func(x, y): return x + y, 0)])
	print("fertig"); OS.kill(OS.get_process_id()) if a.has("schnell") else quit()
