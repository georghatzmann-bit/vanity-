extends SceneTree
## PAKET, AUSPACKEN, ANBAUEN, PFLEGE ansehen, ohne Stadt: der ruhige Raum aus raum3d.gd, echtes Moped, echter Fahrer.
## ZT_TIMEOUT=580 tools/run.sh 960x540 --fixed-fps 30 --script res://dev/auspack_studio.gd -- <pose|film> <moped> <art:slot,art:slot> <ordner/> [bilder je Reihe] [--ab=s --bis=s] [--kam=film|s|v|o|h|n]
## film: laeuft den Auftrag ab und legt n Augenblicke nebeneinander. art = auspacken | anbauen | beides | pflege (dann slot = Punkt)
const SP := 4
var g: Node; var out := ""; var raum: Node3D; var B := 480; var H := 400; var cam: Camera3D
func _initialize() -> void: _run.call_deferred()
func _opt(n: String, sonst: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.split("=")[1]
	return sonst
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[3]; DirAccess.make_dir_recursive_absolute(out)
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.preset = _opt("guete", "mittel"); g.settings.stufe_auto = false; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = true
	root.msaa_3d = Viewport.MSAA_2X; root.use_taa = false; RenderingServer.directional_shadow_atlas_set_size(1024, true); root.disable_3d = true
	raum = load("res://scripts/ui/raum3d.gd").new(); var e := Control.new(); e.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(e); raum.auf(e, "studio"); g.state.bikes = {a[1]: g.stock_config(a[1])}; g.state.current = a[1]; raum.hinten = false; raum.moped(a[1], g.config())
	for i in 4000:
		await process_frame; OS.delay_msec(4); if raum.visual and raum._soll.is_empty(): break
	for i in 12: await process_frame
	cam = Camera3D.new(); root.add_child(cam); cam.near = .03; cam.environment = raum.schau.cam.environment
	if _opt("roh", "") != "": _roh = FileAccess.open(_opt("roh", ""), FileAccess.WRITE)
	if a[0] == "pose": await _pose()
	else: for t in a[2].split(","): await _film(a[1], t.split(":")[0], t.split(":")[1], int(a[4]) if a.size() > 4 and a[4].is_valid_int() else 8)
	if _roh: _roh.store_32(0); _roh.close()
	quit()
var _roh: FileAccess; var _fest := false; var _us := 0; var _uz := 0; var _um := 0; var _uw := ""; var _nr := 0          ## --zeiten=1.6,4.2_3.0: genau diese Sekunden, je Auftrag mit _ getrennt
func bild(l: Array) -> void:          ## l = [Image, Spalte]: ein Foto mit der jetzigen Kamera
	if _roh: _dump(); return
	root.disable_3d = false; await process_frame; await process_frame; await RenderingServer.frame_post_draw; root.disable_3d = true
	var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := int(im.get_height() * float(B) / H); im = im.get_region(Rect2i((im.get_width() - br) / 2, 0, br, im.get_height())); im.resize(B, H, Image.INTERPOLATE_LANCZOS); l[0].blit_rect(im, Rect2i(0, 0, B, H), Vector2i(B * (int(l[1]) % SP), H * (int(l[1]) / SP)))
func _pose() -> void:
	var r: Node3D = load("res://scripts/bike/rider.gd").new(); raum.add_child(r); r.setup("fahrer", null); r.helm("ohne"); r.set_process(false); var G: GDScript = load("res://scripts/bike/werk_gang.gd"); var ga: RefCounted = G.new(); var o: Vector3 = raum._halter.global_position; ga.boden_y = o.y; ga.an(r, o + Vector3(-.72, 0, .1), -PI / 2); ga.setze(o + Vector3(-.72, 0, .1), -PI / 2)
	var im := Image.create(B * SP, H * 2, false, Image.FORMAT_RGB8); cam.make_current(); raum.schau.cam.current = false; raum.set_process(false); cam.fov = 34.0
	for i in 8:
		ga.knie = 1.0; ga.tief = 0.0 if i < 5 else 1.0
		for k in 8:
			if i >= 4: var t := o + Vector3(-.12, .34, .1); var f := Vector3(1, -.4, 0); for s: String in ["l", "r"]: ga.greif[s] = {x = G.griff(s, t + Vector3(0, 0, -.09 if s == "l" else .09), f, Vector3(0, 0, 1 if s == "l" else -1)), k = 1.0, f = "umarmung", pol = Vector3(-.3 if s == "l" else .3, -.7, .4)}
			ga.bild(1.0 / 30.0); r._schreiben()
		print(i, " kk ", ga.kk, " fehler ", ga.fehler, " lehn ", ga.lehn, " becken ", r.P[0])
		var p := o + Vector3(-.6, .55, .1); cam.look_at_from_position(p + (Vector3(.2, .25, 2.6) if i % 2 == 0 or i < 4 else Vector3(-1.6, .5, -2.0)), p); await bild([im, i])
	im.save_png(out + "pose.png")
func _film(id: String, art: String, slot: String, n: int) -> void:
	if art == "pakete":          # die wartenden Kartons in der Garage, von zwei Seiten
		load("res://scripts/ui/schraub_szene.gd").pakete(raum, [{slot = "auspuff"}, {slot = "kerze"}, {slot = "reifen"}, {slot = "vergaser"}]); var im0 := Image.create(B * n, H, false, Image.FORMAT_RGB8)
		for i in n: var w := TAU * (i + .5) / n; cam.look_at_from_position(raum.visual.global_position + Vector3(sin(w) * 3.2, 1.35, cos(w) * 3.2), raum.visual.global_position + Vector3.UP * .35); cam.fov = 40.0; cam.make_current(); await bild([im0, i])
		im0.save_png(out + "pakete.png"); return
	var S: GDScript = load("res://scripts/ui/schraub_szene.gd"); var s: Node3D = S.new(); var auf := {art = art, slot = slot, punkt = slot}; if _opt("hinten", "") != "": auf.hinten = true
	var kni := {}; var ende := [false]; s.fertig.connect(func(ok: bool) -> void: ende[0] = true; print("fertig ", ok)); if _opt("teil", "") != "": auf.teil = _opt("teil", "")
	s.start(raum, id, auf); s.set_process(false); var rumpf := {}; var d: float = s.dauer(); var ab := float(_opt("ab", "0")); var bis := float(_opt("bis", str(d))); var im := Image.create(B * clampi(n, 1, SP), H * maxi(1, ceili(float(n) / SP)), false, Image.FORMAT_RGB8); var i := 0; var t := 0.0; var dt := 1.0 / 30.0; var schlimm := 0.0; var wo := ""; var je := {}
	var zl := _opt("zeiten", "").split("_", false); var zeiten: PackedStringArray = zl[_nr].split(",") if _nr < zl.size() else PackedStringArray(); _nr += 1; if zeiten.size() > 0: n = zeiten.size(); im = Image.create(B * clampi(n, 1, SP), H * maxi(1, ceili(float(n) / SP)), false, Image.FORMAT_RGB8)
	print("%s %s %s: %.1f s" % [id, art, slot, d]); var kam := _opt("kam", "film")
	for q in 3000:          # hier laeuft die Zeit schneller als in echt: auf die Sichtkarte warten, die im Spiel nach etwa einer Sekunde da ist
		if s._voll_lager.has(s.karte): break
		s._dicht_takt(); OS.delay_msec(2)
	while not ende[0] and t < 60.0:
		var us := Time.get_ticks_usec(); s.takt(dt); us = Time.get_ticks_usec() - us; _us += us; _uz += 1; if us > _um: _um = us; _uw = s.schritt()
		t += dt; if ende[0]: break
		var f: float = s.fehler(); je[s.schritt()] = maxf(je.get(s.schritt(), 0.0), f * 1000.0); for sd: String in ["l", "r"]: rumpf["%s/%s" % [s.schritt(), sd]] = maxf(rumpf.get("%s/%s" % [s.schritt(), sd], 0.0), s.g.durch(sd) * 1000.0)
		if _opt("rumpf", "") != "": for sd: String in ["l", "r"]: if s.g.durch(sd) > .03: var r_: Node = s.g.r; print("  R %.2f %s/%s %d mm k %.2f  Schulter %s Ellbogen %s Hand %s  Brust %s Becken %s" % [t, s.schritt(), sd, s.g.durch(sd) * 1000.0, float(s.g.greif.get(sd, {}).get("k", 0.0)), r_.P[r_.bi["upperarm_" + sd]].snapped(Vector3.ONE * .01), r_.P[r_.bi["lowerarm_" + sd]].snapped(Vector3.ONE * .01), r_.P[r_.bi["hand_" + sd]].snapped(Vector3.ONE * .01), r_.P[r_.bi.spine_03].snapped(Vector3.ONE * .01), r_.P[r_.bi.pelvis].snapped(Vector3.ONE * .01)])
		for sd: String in ["l", "r"]: if s.g.greif.has(sd) and float(s.g.greif[sd].k) > .8: var kn: float = s.g.knick(sd); var ke := "%s/%s" % [s.schritt(), sd]; kni[ke] = maxf(kni.get(ke, 0.0), kn); if kn > 78.0 and _opt("knick", "") != "": print("   %.2f %s %.0f  Hand %s Finger %s" % [t, ke, kn, (s.g.lage() as Transform3D).affine_inverse() * (s.g.hand_welt(sd) as Transform3D).origin, (s.g.lage() as Transform3D).basis.inverse() * (s.g.hand_welt(sd) as Transform3D).basis.x])
		if _opt("knick", "") != "" and absf(fmod(t, .2) - .1) < .017:
			var lg: Transform3D = (s.g.lage() as Transform3D).affine_inverse()
			var wz := ""
			for sd: String in s.g.greif:
				var gq: Dictionary = s.g.greif[sd]
				if not gq.has("x"): continue
				var sch: Vector3 = s.g.r.P[s.g.r.bi["upperarm_" + sd]]; var lga: Vector2 = s.g.r.laenge["upperarm_" + sd]; wz += " %s: Schulter %s fehlt %.2f fern %.2f" % [sd, sch.snapped(Vector3.ONE * .01), s.g._gelenk(lg * (gq.x as Transform3D)).distance_to(sch) - lga.x - lga.y, s.g._gelenk(lg * (gq.get("fern", gq.x) as Transform3D)).distance_to(sch) - lga.x - lga.y]
			print("      je Hand", wz); print("   %.2f %-13s wohin %.2f lehn %.2f dreh %.2f neig %.2f tief %.2f fehlt %.2f  l %s r %s  gr %s eins %s" % [t, s.schritt(), s.g.wohin, s.g.lehn, s.g.dreh, s.g.neig, s.g._tief_w, s.g._fehlt, str(lg * (s.g.hand_welt("l") as Transform3D).origin), str(lg * (s.g.hand_welt("r") as Transform3D).origin), str(s.neu.hi - s.neu.lo) if s.neu else "-", s.neu.eins if s.neu else false])
		if f > schlimm: schlimm = f; wo = "%.2f s %s" % [t, s.schritt()]
		if i < n and t >= (float(zeiten[i]) if i < zeiten.size() else ab + (bis - ab) * (i + .5) / n):
			var c: Camera3D = s.kam
			if kam != "film": var z: Vector3 = s.blickziel(); var w: Vector3 = {s = Vector3(0, .35, 2.4), v = Vector3(-1.9, .7, -1.7), o = Vector3(-.5, 2.2, .6), h = Vector3(-2.4, .6, 0), n = Vector3(-.75, .5, -.55)}[kam]; w.x *= -s.seite(); cam.look_at_from_position(z + w, z); cam.fov = 38.0; c = cam
			if _opt("probe", "") != "": await _probe(s, im); n = 0; s.abbrechen(); break          # --probe=1: denselben Augenblick von 24 Plaetzen aus (welche Nahaufnahme waere die beste?)
			c.make_current(); await bild([im, i]); im.get_region(Rect2i(B * (i % SP), H * (i / SP), B, H)).save_png(out + "%s_%s_%s_%s.png" % [id, art, slot, zeiten[i] if i < zeiten.size() else str(i)]) if n > 0 and not _roh else OK; i += 1; print("  Bild %d  t=%.2f  %s  Sicht %.1f" % [i, t, s.schritt(), s._guete])
		if n > 0 and i >= n and _opt("kurz", "") != "": s.abbrechen(); break          # --kurz=1: nach dem letzten Bild aufhoeren (der Software-Zeichner braucht je Sekunde Szene mehr Speicher)
	print("  Rechenzeit je Bild: Mittel %.2f ms, laengstes %.1f ms bei %s" % [_us / 1000.0 / maxi(_uz, 1), _um / 1000.0, _uw])
	var z2 := ""; for q: String in kni: if kni[q] > 78.0: z2 += "%s %d  " % [q, kni[q]]
	print("  Handgelenk ueber 78 Grad: ", z2)
	var z_ := ""; for q: String in je: if je[q] > 5.0: z_ += "%s %d  " % [q, je[q]]
	print("  mm je Schritt: ", z_); z_ = ""; for q: String in rumpf: if rumpf[q] > 15.0: z_ += "%s %d  " % [q, rumpf[q]]
	print("  Arm im Rumpf mm: ", z_)
	print("groesster Abstand Hand zum Ziel %.1f mm bei %s, Dauer %.2f s" % [schlimm * 1000.0, wo, t]); if n > 0: im.save_png(out + "%s_%s_%s%s.png" % [id, art, slot, "" if kam == "film" else "_" + kam])

## --roh=datei: Netze statt Bilder herausschreiben (geht ohne Grafik in Sekunden), ein kleiner Zeichner macht daraus eine Bildfolge
func _dump() -> void:
	var c := root.get_camera_3d(); var cx := (c.global_transform if c else Transform3D.IDENTITY)
	if not _fest: _fest = true; _roh.store_32(4); _netze(raum, true); _roh.store_32(5)
	_roh.store_32(1); _tr(cx); _roh.store_float(c.fov); _netze(raum, false); _roh.store_32(3)
func _tr(x: Transform3D) -> void: for v: Vector3 in [x.basis.x, x.basis.y, x.basis.z, x.origin]: _roh.store_float(v.x); _roh.store_float(v.y); _roh.store_float(v.z)
func _netze(n: Node, fest: bool) -> void:
	if n is Node3D and not (n as Node3D).visible: return
	var im_moped: bool = raum.visual and (n == raum.visual or raum.visual.is_ancestor_of(n)) and _opt("ganz", "") == ""; if im_moped != fest and n is MeshInstance3D: return
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		var m := n as MeshInstance3D; var me: Mesh = m.mesh; var sk: Skeleton3D = m.get_node_or_null(m.skeleton) as Skeleton3D if m.skin else null
		for i in me.get_surface_count():
			var a := me.surface_get_arrays(i); if a.is_empty() or a[Mesh.ARRAY_VERTEX] == null: continue
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var ix := PackedInt32Array(); if a[Mesh.ARRAY_INDEX] != null: ix = a[Mesh.ARRAY_INDEX]
			else: ix.resize(v.size()); for k in v.size(): ix[k] = k
			var f := Color(.5, .5, .52); var mt: Material = m.get_active_material(i); if mt is BaseMaterial3D: f = (mt as BaseMaterial3D).albedo_color; if f.a < .15: continue
			if mt is ShaderMaterial and str((mt as ShaderMaterial).shader.resource_path).ends_with("pappe.gdshader"): f = Color(.735, .585, .415)
			elif mt is ShaderMaterial: for q: String in ["farbe", "albedo", "lack", "basis"]: var w: Variant = (mt as ShaderMaterial).get_shader_parameter(q); if w is Color: f = w
			if m.skin: f = [Color(.33, .30, .28), Color(.75, .55, .42), Color(.2, .26, .38), Color(.12, .12, .13), Color(.4, .3, .2)][i % 5]
			_roh.store_32(6 if sk else 2); _tr(sk.global_transform if sk else m.global_transform); for k: float in [f.r, f.g, f.b, 1.0]: _roh.store_float(k)
			var co: Variant = a[Mesh.ARRAY_COLOR]; var hat: bool = co is PackedColorArray and (co as PackedColorArray).size() == v.size() and not (mt is ShaderMaterial and str((mt as ShaderMaterial).shader.resource_path).ends_with("pappe.gdshader")) and mt is BaseMaterial3D and (mt as BaseMaterial3D).vertex_color_use_as_albedo
			_roh.store_32(v.size()); _roh.store_32(ix.size() / 3); _roh.store_32(1 if hat else 0); _roh.store_buffer(v.to_byte_array())
			var by_ := PackedByteArray(); if hat: by_.resize(v.size() * 4); for k in v.size(): var q: Color = co[k]; by_[k * 4] = int(q.r * 255); by_[k * 4 + 1] = int(q.g * 255); by_[k * 4 + 2] = int(q.b * 255); by_[k * 4 + 3] = 255
			if hat: _roh.store_buffer(by_)
			_roh.store_buffer(ix.to_byte_array())
			if sk == null: continue
			var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]; var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]; _roh.store_32(bo.size() / v.size()); _roh.store_32(m.skin.get_bind_count())
			for q in m.skin.get_bind_count():
				var bn := m.skin.get_bind_bone(q); if m.skin.get_bind_name(q) != &"": bn = sk.find_bone(m.skin.get_bind_name(q))
				_tr(sk.get_bone_global_pose(bn) * m.skin.get_bind_pose(q))
			_roh.store_buffer(bo.to_byte_array()); _roh.store_buffer(we.to_byte_array())
	for k in n.get_children(): _netze(k, fest)
func _probe(s: Node3D, im: Image) -> void:
	var k := 0; var m: Vector3 = s.B + s.a * .09 + s.Pj.basis.x * .03; var ku: Array = s._knochen(); var zl := [[s.B + s.a * .03, .8], [(s.g.hand_welt("r") as Transform3D).origin + s.a * .02, 1.3]]
	for li: float in [-1.0, 1.0]:
		for h: float in [.25, .55, .90]:
			for w: float in [.5, 1.0, 1.5, 2.0]:
				var d: Vector3 = (s.a * cos(w) + s.Pj.basis.x * li * sin(w)) * cos(h) + Vector3.UP * sin(h); cam.fov = 37.0; cam.look_at_from_position(m + d * 1.1, m); cam.make_current(); var o := 0.0
				for z: Array in zl: o += minf(s._verdeckt_von(m + d * 1.1, z[0], ku), 9.0) * float(z[1])
				print("  Probe %d  li %.0f h %.2f w %.1f  verdeckt %.1f  gedeckt %.2f" % [k, li, h, w, o, s._gedeckt(m + d * 1.1, m, ku) if s.has_method("_gedeckt") else -1.0]); await bild([im, k]); k += 1
