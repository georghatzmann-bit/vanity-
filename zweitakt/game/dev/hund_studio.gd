extends SceneTree
## Hunde-Studio: Fabians Hund (scripts/life/hund_leib.gd) in Bildstreifen. Baut nur Himmel und Boden, nicht den Ort.
## tools/run.sh 960x540 --script res://dev/hund_studio.gd -- --was=steh,schritt,trab --sicht=s,v,x --n=6 --out=/pfad/x.png [--hour=14] [--stufe=0|4|1] [--boden=eben|bord|hang] [--nah] [--weit=1.0]
## Ein Bogen je was: Zeilen = Sichten (s Seite, v vorn, h hinten, x schraeg vorn, k Kopf nah, o oben), Spalten = Zeitpunkte
const Leib := preload("res://scripts/life/hund_leib.gd")
const TEMPO := {schritt = 1.05, langsam = .55, trab = 2.5, galopp = 4.8, renn = 7.0}
var a := {}; var boden_art := "eben"
func _initialize() -> void: _run.call_deferred()
func hoehe(_x: float, z: float, _y: float) -> float:
	match boden_art:
		"bord": return 100.0 + (.12 if z < 0.0 else 0.0)
		"hang": return 100.0 - z * .22
	return 100.0
## Ohne Bild (--headless --daten=/pfad/x.json): nur die Knochen je Zeitpunkt, zum Zeichnen in einem anderen Programm und zum Messen
func _daten() -> void:
	while not Leib.lade(): await process_frame
	var o := {}
	for was in str(a.get("was", "steh")).split(","):
		var h: Node3D = Leib.new(); root.add_child(h); _stelle_ein(h, was); var v: float = TEMPO.get(was, 0.0); var dreh := float(a.get("dreh", 0)); var gier := 0.0; var dt := 1.0 / 60.0; var ab := float(a.get("ab", 2.2)); var T := float(a.get("dauer", 1.0)); var ort := Vector3(0, 0, v * (ab + T * .5) if v > 0.0 else float(a.get("z", 0.0))); var l := []; var jede := int(a.get("jede", 2)); var i := 0
		while i * dt < ab + T:
			gier += dreh * dt; ort += Vector3(0, 0, -v * dt).rotated(Vector3.UP, gier); ort.y = hoehe(ort.x, ort.z, 0); h.global_transform = Transform3D(Basis(Vector3.UP, gier), ort); h.tempo = v; h.dreh = dreh
			if a.has("blick"): h.blick = ort + Vector3(1.2, 1.5, -.9)
			h.takt(dt); i += 1
			if i * dt < ab or i % jede: continue
			var m := []; for g: Transform3D in h._g: var w := h.global_transform * g; for q in [w.basis.x, w.basis.y, w.basis.z, w.origin]: m.append_array([snappedf(q.x, .00001), snappedf(q.y, .00001), snappedf(q.z, .00001)])
			var pf := []; for b in 4: var p: Vector3 = h.pfote(b); pf.append([p.x, p.y, p.z, h.am_boden(b)])
			l.append({t = i * dt, m = m, o = [ort.x, ort.y, ort.z, gier], p = pf})
		o[was] = l; h.queue_free()
	var f := FileAccess.open(str(a.daten), FileAccess.WRITE); f.store_string(JSON.stringify(o)); f.close(); print("Daten fertig")
func _stelle_ein(h: Node3D, was: String) -> void:
	h.boden = hoehe; h.nur_mittel = a.has("mittel"); h.bauen(); h._rng.seed = 5; h.freude = float(a.get("freude", .5)); h.angst = float(a.get("angst", 0)); h.hechel = float(a.get("hechel", 0)); h.zitter = float(a.get("zitter", 0)); h.druck = float(a.get("druck", 0)); h.haltung = was if was in Leib.HALT else "steh"
	if was == "duck": h.angst = 1.0; h.zitter = 1.0; h.freude = 0.0
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	boden_art = str(a.get("boden", "eben"))
	if a.has("daten"): await _daten(); quit(); return
	var ev := root.get_node("Events"); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"])
	var cam := Camera3D.new(); cam.far = 4000; cam.near = .03; root.add_child(cam); cam.make_current(); root.get_node("Game").camera = cam; ev.time_changed.emit(float(a.get("hour", 14)))
	var m := StandardMaterial3D.new(); m.albedo_color = Color(.33, .33, .32); m.roughness = .9; var nt := NoiseTexture2D.new(); nt.width = 512; nt.height = 512; nt.noise = FastNoiseLite.new(); (nt.noise as FastNoiseLite).frequency = .09; nt.seamless = true; m.detail_enabled = false; m.albedo_texture = nt; m.albedo_color = Color(.55, .55, .53); m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 1.3
	for z in ([-40.0, 40.0] if boden_art == "bord" else [0.0]):
		var b := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(160, 2, 80 if boden_art == "bord" else 160); b.mesh = pm; b.material_override = m; b.position = Vector3(0, hoehe(0, z, 0) - 1.0, z); root.add_child(b)
		if boden_art == "hang": b.rotation.x = atan(.22); b.position = Vector3(0, 100, 0) - b.basis.y
	while not Leib.lade(): await process_frame
	var n := int(a.get("n", 6)); var out := str(a.get("out", "/tmp/hund.png")); var sichten := str(a.get("sicht", "s,x,v")).split(",")
	for was in str(a.get("was", "steh")).split(","):
		var h: Node3D = Leib.new(); root.add_child(h); _stelle_ein(h, was); var v: float = TEMPO.get(was, 0.0); var dreh := float(a.get("dreh", 0)); var vor := 2.2 if v > 0.0 else 2.6; var ort := Vector3(0, 0, (v * vor if boden_art != "eben" else 0.0) + (.25 if boden_art == "bord" else 0.0) * (1.0 if v > 0.0 else -1.0)); var gier := 0.0
		if a.has("stufe"): for q: MeshInstance3D in h._mi: q.visible = str(h._mi.find(q)) in str(a.stufe).split("+"); q.visibility_range_begin = 0.0; q.visibility_range_end = 0.0
		var T := float(a.get("dauer", {schritt = .75, langsam = 1.0, trab = .48, galopp = .42, renn = .38, schuettel = .4}.get(was, 2.4))); var dt := 1.0 / 60.0; var t := 0.0; var bilder := {}; var kopf_y := .30; var naechst := vor; var k := 0; var sp := Vector2i(root.size)
		while k < n:
			gier += dreh * dt; ort += Vector3(0, 0, -v * dt).rotated(Vector3.UP, gier); ort.y = hoehe(ort.x, ort.z, 0); h.global_transform = Transform3D(Basis(Vector3.UP, gier), ort); h.tempo = v; h.dreh = dreh; if a.has("blick"): h.blick = ort + Vector3(1.2, 1.5, -.9)
			h.takt(dt); t += dt
			if t < naechst: continue
			naechst += T / n
			for s in sichten.size():
				var c := h.global_transform * Vector3(0, kopf_y, .12); var bb := Basis(Vector3.UP, gier); var we := float(a.get("weit", 1.0)); cam.fov = 30
				match sichten[s]:
					"s": cam.look_at_from_position(c + bb * Vector3(-3.0 * we, .12, 0), c)
					"r": cam.look_at_from_position(c + bb * Vector3(3.0 * we, .12, 0), c)
					"v": cam.look_at_from_position(c + bb * Vector3(.1, .25, -3.0 * we), c)
					"h": cam.look_at_from_position(c + bb * Vector3(.3, .35, 3.0 * we), c)
					"x": cam.look_at_from_position(c + bb * Vector3(-1.9 * we, .75, -2.2 * we), c)
					"o": cam.look_at_from_position(c + bb * Vector3(.01, 3.2 * we, .02), c)
					"k", "f", "b":
						var kt: Transform3D = h.kopf_welt(); var kc := kt * Vector3(0, .0, -.07); cam.fov = 24; cam.look_at_from_position(kc + bb * ({k = Vector3(-.75, .12, -.85), f = Vector3(.05, .05, -1.1), b = Vector3(-1.1, .06, 0)}[sichten[s]]) * we, kc)
				for _q in (3 if k + s > 0 else 12): await process_frame
				await RenderingServer.frame_post_draw; bilder[[s, k]] = root.get_texture().get_image()
			k += 1
		var f := float(a.get("klein", 1.0)); var g := Vector2i(Vector2(sp) * f); var bo := Image.create(g.x * n, g.y * sichten.size(), false, Image.FORMAT_RGB8)
		for q: Array in bilder: var im: Image = bilder[q]; im.convert(Image.FORMAT_RGB8); im.resize(g.x, g.y, Image.INTERPOLATE_LANCZOS); bo.blit_rect(im, Rect2i(Vector2i.ZERO, g), Vector2i(g.x * q[1], g.y * q[0]))
		var zi := out.replace(".png", "_%s.png" % was); bo.save_png(zi); print(zi, " ", bo.get_size(), " Dreiecke im Bild ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)); h.queue_free(); await process_frame
	quit()
