extends SceneTree
## SIND ALLE AUTOS ZU SEHEN? Faehrt mit der Kamera durch den Ort und vergleicht jedes Bild mit der Wagenliste.
##   tools/run.sh 640x360 --fixed-fps 60 --script res://dev/test_autobild.gd -- --stufe=hoch --bilder=300 [--tempo=14] [--ab=Meter] [--aus=/ordner] [--alle=1] [--boden] [--kolonne]
##   --nah prueft auch ohne Grafik die nahen Wagen (ohne --nah gibt es kopflos nur die Rechnung, keine Knoten).
##   --fixed-fps 30|60|144 stellt die Bildrate nach. Ohne Grafik (godot --headless ...) laeuft nur die Pruefung der Listen, dafuer viel schneller (--liste).
## Listen: jeder Wagen im Blick steht genau einmal im Bild, an der richtigen Stelle, springt nicht (> 0,5 m neben seiner Fahrt); jeder Stosskasten hat ein Bild.
## Bild:   dasselbe Bild ohne Kantenglaettung mit und ohne Autos. Wo Autos sein muessen, muss das echte Bild (FSR 2 usw.) sie auch zeigen: Anteil 1 = ganz da, 0 = unsichtbar.
class Schein extends Node3D:
	class St:
		var transform := Transform3D()
		var velocity := Vector3.ZERO
		var crashed := false; var wheelie := 0.0; var stoppie := 0.0; var headlight := true; var steer := 0.0; var pitch := 0.0; var on_ground := true
	var st: RefCounted = St.new()
var arg := {}; var G: Node; var v: Node; var pk: Node; var netz: RefCounted; var cam: Camera3D; var schein := Schein.new(); var linie := PackedVector3Array(); var weg := 0.0; var tempo := 14.0
var vp_b: SubViewport; var vp_c: SubViewport; var alt := {}; var zahl := {bilder = 0, wagen = 0, fehlt = 0, doppelt = 0, falsch = 0, sprung = 0, kasten = 0, schwach = 0, bildwagen = 0, ruck = 0, ruckzahl = 0, ruckwert = 0.0, parkend = 0, parkfehlt = 0}; var _sorten := {}
const WEG := [Vector2(-155, 315), Vector2(-40, 940), Vector2(500, 860), Vector2(-420, 900), Vector2(-40, 940), Vector2(470, -1300), Vector2(480, -1720), Vector2(-155, 315)]
var sitz := Vector3(0, 1.75, 0)

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var kopf := DisplayServer.get_name() != "headless"; G = root.get_node("Game"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.fullscreen = false; G.settings.preset = arg.get("stufe", "hoch"); G.settings.motion_blur = false; G.in_menu = false
	seed(int(arg.get("saat", 3))); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); cam = Camera3D.new(); cam.far = 4000; cam.near = .05; cam.fov = 70; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; root.add_child(cam); cam.make_current(); G.camera = cam
	if kopf and arg.has("einfach"):                      # schlichter Himmel: auf der Software-Karte zehnmal so schnell
		var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-48, 35, 0); l.light_energy = 1.4; root.add_child(l); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .65, .8); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .88, 1.0); e.ambient_light_energy = .7; we.environment = e; root.add_child(we)
	elif kopf: await w.build(["sky"] + (["ground"] if arg.has("boden") else []))
	if not w.sys.has("ground"): boden = load("res://scripts/world/ground.gd").new(); boden._load_fields(); w.sys.ground = boden      # nur die Hoehen; gezeichnet wird ein einfaches Gelaende (_gelaende), sonst dauert ein Bild auf der Software-Karte Sekunden
	var life: Node3D = load("res://scripts/life/life.gd").new(); life.nur = ["parkend"] if arg.has("einfach") else ["parkend", "passanten"]; if arg.has("nah"): life.bilder = true                   # auch ohne Grafik die nahen Wagen als Knoten aufstellen und pruefen
	w.add_child(life); await life.build(w); w.sys.life = life; w._strom.append(life)
	v = life.verkehr; pk = life.parkend; netz = life.netz; v._rng.seed = int(arg.get("saat", 3)); G.setze_regel("traffic", float(arg.get("dichte", "1")))
	var teile := PackedInt32Array(); var erste := -1
	for o: Vector2 in WEG:
		var id := int(netz.naechste_spur(o, Vector2.ZERO, 40.0, true).get("id", -1)); if id < 0: continue
		if erste >= 0: var r: PackedInt32Array = netz.route_spuren(erste, id); teile.append_array(r.slice(1) if not teile.is_empty() else r)
		erste = id
	linie = netz.linie(teile, 0.0, 1.0); weg = float(arg.get("ab", 0)); print("[Weg] %d Teile, %d m" % [teile.size(), linie.size()])
	print("[Hoehe] ", linie[int(weg)], " Geo ", root.get_node("Geo").height(linie[int(weg)].x, linie[int(weg)].z))
	tempo = float(arg.get("tempo", 14)); schein.set_meta("x", 1); root.add_child(schein); G.player = schein
	if arg.has("dichteste"):
		var liste: Array = []; for k in range(0, linie.size() - 200, 20): var c := 0; for i in pk.n: if pk.da[i] and Vector2(pk.ort[i].x - linie[k + 30].x, pk.ort[i].z - linie[k + 30].z).length() < 45.0: c += 1; liste.append([c, k])
		liste.sort_custom(func(a, b): return a[0] > b[0]); print("[Parkende] ", liste.slice(0, 20)); quit(); return
	if not kopf and not arg.has("nah"): v.bilder = false
	physics_frame.connect(_takt); process_frame.connect(_kamera)
	if kopf:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true); var Sky_: Script = load("res://scripts/world/sky.gd"); if arg.has("fsr"): _fsr(Sky_)
		if arg.has("unschaerfe"):                          # Bewegungsunschaerfe wie im Spiel, nur im Hauptbild
			var Post: Script = load("res://scripts/fx/post.gd"); var u: CompositorEffect = Post.Unschaerfe.new(); u.staerke = clampf(.0085 * float(arg.get("fps", 60)), .1, 1.0); u.enabled = true; var co := Compositor.new(); co.compositor_effects = [u]; cam.compositor = co
		vp_b = _vp(root.size, 0xfffff); vp_c = _vp(root.size, 0xfffff & ~2)
		if w.sys.has("sky"): w.sys.sky.uhr_an(false); root.get_node("Events").time_changed.emit(float(arg.get("hour", 15.0))); w.sys.sky.sofort()
	if not kopf: v.kamera = _platz(weg)[0]; v.blick = _platz(weg)[1]
	for i in 12: await process_frame
	if arg.has("kolonne"):                              # viele fahrende Wagen vor die Kamera stellen, in der eigenen Richtung und entgegen
		var arten := ["kombi", "klein", "suv", "limo", "transporter", "kompakt"]; var z := 0
		for k in range(12, 300, 18):
			var p := linie[mini(int(weg) + k, linie.size() - 2)]; var q := linie[mini(int(weg) + k + 1, linie.size() - 1)]; var ri := Vector2(q.x - p.x, q.z - p.z).normalized()
			for r: Vector2 in [ri, -ri]:
				var sp: Dictionary = netz.naechste_spur(Vector2(p.x, p.z), r, 8.0, true); if sp.is_empty() or (sp.dir as Vector2).dot(r) < .5: continue
				var x = v.setze(arten[z % 6], int(sp.id), float(sp.s), {v = 12.0}); z += 1; if x: x.vmax = 9.0 + z % 5 * 2.0
		print("[Kolonne] ", v.wagen.size())
	if arg.has("boden"): w.sys.ground.flush()
	elif kopf: _gelaende()
	print("[Bild] %s Stufe %s Kante %d, Skala %.2f (Art %d), TAA %s, takt %d, Bilder je Sekunde %s" % [RenderingServer.get_video_adapter_name(), G.settings.preset, root.screen_space_aa, root.scaling_3d_scale, root.scaling_3d_mode, root.use_taa, Engine.physics_ticks_per_second, arg.get("fps", "?")])
	var n := int(arg.get("bilder", 300)); var t0 := Time.get_ticks_msec()
	for i in n:
		if kopf: await RenderingServer.frame_post_draw
		else: await create_timer(0.0).timeout               # kommt nach allen _process, also mit den Lagen dieses Bildes
		_listen(i, kopf or arg.has("nah")); if kopf and i % 7 == 0: _parkende(i, life.parkend)
		if kopf and i % 20 == 0 and arg.has("boden"): w.sys.ground.flush()
		if kopf and i % 60 == 30 and not arg.has("boden"): _gelaende()
		if i % 60 == 0: print("[Ort] ", i, " ", cam.global_position.round(), " Moped ", schein.global_position.round(), " Wagen im Umkreis 120 m ", v.wagen.filter(func(x): return x.p.distance_to(cam.global_position) < 120.0).size())
		if kopf and i % int(arg.get("alle", 1)) == 0: _bild(i)
	if not anteile.is_empty():
		var l := anteile.map(func(x): return x[0]); var m := 0.0; for x: float in l: m += x
		var s := anteile.duplicate(); s.sort_custom(func(a, b): return a[0] > b[0]); print("[Fehlende Punkte] im Mittel %.1f %%, schlimmste Bilder %s" % [m / l.size() * 100.0, s.slice(0, 12)]); print("[Verlauf] ", l)
	print("[Ergebnis] ", zahl, " ", _sorten, " %d ms" % (Time.get_ticks_msec() - t0)); quit(0)

var boden: Node; var _stuecke := {}; var _erde: StandardMaterial3D
func _gelaende() -> void:
	if _erde == null: _erde = StandardMaterial3D.new(); _erde.albedo_color = Color(.23, .235, .22); _erde.roughness = .9; _erde.vertex_color_use_as_albedo = true
	var c := Vector2i((Vector2(cam.global_position.x, cam.global_position.z) / 64.0).floor())
	for z in range(c.y - 3, c.y + 4): for x in range(c.x - 3, c.x + 4):
		var k := Vector2i(x, z); if _stuecke.has(k): continue
		var pv := PackedVector3Array(); var nv := PackedVector3Array(); var cv := PackedColorArray(); var ix := PackedInt32Array()
		for j in 33: for i in 33:
			var q := Vector2(x * 64 + i * 2, z * 64 + j * 2); pv.append(Vector3(q.x, boden.ground_y(q.x, q.y) - .03, q.y)); nv.append(Vector3(boden.ground_y(q.x - 1, q.y) - boden.ground_y(q.x + 1, q.y), 2.0, boden.ground_y(q.x, q.y - 1) - boden.ground_y(q.x, q.y + 1)).normalized()); cv.append(Color.WHITE * (.55 + .9 * fposmod(sin(q.x * 12.9 + q.y * 78.2) * 43758.5, 1.0)))
			if i < 32 and j < 32: var o := j * 33 + i; ix.append_array([o, o + 1, o + 33, o + 1, o + 34, o + 33])
		var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = pv; a[Mesh.ARRAY_NORMAL] = nv; a[Mesh.ARRAY_COLOR] = cv; a[Mesh.ARRAY_INDEX] = ix; var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); am.surface_set_material(0, _erde)
		var m := MeshInstance3D.new(); m.mesh = am; root.add_child(m); _stuecke[k] = m

## Kantenglaettung wie auf einer echten Karte erzwingen (die Software-Karte laesst sky.gd FSR 2 sonst weg)
func _fsr(_s: Script) -> void:
	root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED; root.use_taa = false; root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2; root.scaling_3d_scale = float(arg.get("skala", .8)); root.fsr_sharpness = .9
func _vp(g: Vector2i, maske: int) -> SubViewport:
	var s := SubViewport.new(); s.size = g; s.world_3d = root.world_3d; s.render_target_update_mode = SubViewport.UPDATE_ALWAYS; s.use_debanding = false; root.add_child(s); var c := Camera3D.new(); c.fov = cam.fov; c.near = cam.near; c.far = cam.far; c.cull_mask = maske; c.name = "k"; c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; s.add_child(c); c.make_current(); return s

func _platz(m: float) -> Array:
	var k := clampf(m, 0.0, linie.size() - 2.01); var i := int(k); var a := linie[i]; var b := linie[i + 1]; return [a.lerp(b, k - i), (linie[mini(i + 6, linie.size() - 1)] - linie[maxi(0, i - 2)]).normalized()]
func _takt() -> void:
	weg += tempo / Engine.physics_ticks_per_second; if weg > linie.size() - 30: weg = 0.0
	var p: Array = _platz(weg); schein.st.transform = Transform3D(Basis.looking_at(p[1], Vector3.UP), p[0]); schein.st.velocity = p[1] * tempo; schein.global_transform = schein.st.transform
func _kamera() -> void:
	var p: Array = _platz(maxf(0.0, weg - 4.2 - tempo / 60.0 * (1.0 - Engine.get_physics_interpolation_fraction()))); cam.look_at_from_position(p[0] + sitz, p[0] + Vector3.UP * 1.1 + (p[1] as Vector3) * 9.0)
	if not v.bilder: v.kamera = cam.global_position; v.blick = -cam.global_basis.z
	for s in [vp_b, vp_c]: if s: s.get_node("k").global_transform = cam.global_transform
	if vp_b:
		for g: GeometryInstance3D in v.find_children("*", "GeometryInstance3D", true, false) + pk.find_children("*", "GeometryInstance3D", true, false): g.layers = 2

func _melde(art: String, i: int, w, text: String) -> void:
	zahl[art] += 1; _sorten[art + "_" + w.art] = int(_sorten.get(art + "_" + w.art, 0)) + 1
	if zahl[art] <= int(arg.get("zeilen", 12)): print("  [%s] Bild %d Wagen %d %s %.0f m: %s" % [art, i, w.nr, w.art, w.ab, text])

## Steht jeder Wagen genau einmal im Bild?
func _listen(i: int, kopf: bool) -> void:
	zahl.bilder += 1; var fern := {}
	if kopf:
		if "_mm" in v: for a: String in v._mm:
			var l: Array = []; for k in 2: var m: MultiMesh = v._mm[a][k]; for j in (m.visible_instance_count if m.visible_instance_count >= 0 else m.instance_count): var t := m.get_instance_transform(j); if t.basis.x.length_squared() > .5: l.append([t, k, j])
			fern[a] = l
	var dt := 1.0 / maxf(1.0, float(arg.get("fps", 60))); var t: float = v._t - v._dtp * (1.0 - Engine.get_physics_interpolation_fraction())
	for w in v.wagen:
		zahl.wagen += 1; var soll: Transform3D = w.pose(t); var ist := soll; var da := 0
		if kopf:
			if w.nah and w.nah.is_visible_in_tree(): da += 1; ist = w.nah.global_transform
			if "ferne" in w and w.ferne and w.ferne.is_visible_in_tree(): da += 1; ist = w.ferne.global_transform
			for x: Array in fern.get(w.art, []): if (x[0] as Transform3D).origin.distance_squared_to(soll.origin) < 1.0: da += 1; if da == 1: ist = x[0]
			if da == 0: _melde("fehlt", i, w, "nirgends gezeichnet")
			elif da > 1: _melde("doppelt", i, w, "%d-mal" % da)
			elif ist.origin.distance_to(soll.origin) > .05: _melde("falsch", i, w, "%.2f m daneben" % ist.origin.distance_to(soll.origin))
		if alt.has(w.nr):                                                                          # gleichmaessig? Tempo im Bild gegen das Tempo des Wagens, und Ruck von Bild zu Bild
			var a: Array = alt[w.nr]; var d: Vector3 = ist.origin - a[0]; var erw: float = maxf(w.v, a[1]) * dt; var vb := d.length() / dt; if d.length() > erw * 1.45 + .18: _melde("sprung", i, w, "%.2f m statt %.2f" % [d.length(), erw])
			if a[2] >= 0.0 and w.v > 4.0 and w.ab < 160.0:
				zahl.ruckwert += absf(vb - a[2]) / w.v; zahl.ruckzahl += 1; if absf(vb - a[2]) > w.v * .5: zahl.ruck += 1
			alt[w.nr] = [ist.origin, w.v, vb]
		else: alt[w.nr] = [ist.origin, w.v, -1.0]
		if w.koerper and w.koerper.global_position.distance_to(ist.origin) > .35 + w.v * v._dtp: _melde("kasten", i, w, "Kasten %.2f m neben dem Bild" % w.koerper.global_position.distance_to(ist.origin))

## Parkende: jeder im Umkreis genau einmal gezeichnet
func _parkende(i: int, pk: Node) -> void:
	var da := {}; var dop := 0
	for e: Array in pk._mm: for m in e:
		if m: for j in (m.visible_instance_count if m.visible_instance_count >= 0 else m.instance_count):
			var x: Transform3D = m.get_instance_transform(j); if x.basis.x.length_squared() > .5: var k := Vector2i((Vector2(x.origin.x, x.origin.z) * 20.0).round()); dop += int(da.has(k)); da[k] = true
	for f: Node3D in pk._nah.values(): if f.visible: da[Vector2i((Vector2(f.position.x, f.position.z) * 20.0).round())] = true
	var c := cam.global_position; var fehlt := 0
	for k in pk.n:
		if pk.da[k] == 0: continue
		var o: Vector3 = pk.ort[k]; if Vector2(o.x - c.x, o.z - c.z).length() > 400.0: continue
		zahl.parkend += 1; if not da.has(Vector2i((Vector2(o.x, o.z) * 20.0).round())): fehlt += 1
	if fehlt: zahl.parkfehlt += fehlt; if zahl.parkfehlt < 200: print("  [parkend] Bild %d: %d fehlen" % [i, fehlt])

var anteile: Array = []; var _a: Image; var _b: Image; var _c: Image
func _bild(i: int) -> void:
	_a = root.get_texture().get_image(); _b = vp_b.get_texture().get_image(); _c = vp_c.get_texture().get_image(); for m: Image in [_a, _b, _c]: m.convert(Image.FORMAT_RGB8)
	var g := Vector2(_a.get_size()); var schlecht := false; var da := _a.get_data(); var db := _b.get_data(); var dc := _c.get_data(); var br := int(g.x); var alle := 0; var weg_ := 0
	for o in range(0, db.size(), 3):                                                             # alle Autos zusammen, auch parkende: wie viele ihrer Punkte zeigt das echte Bild nicht?
		var r0 := db[o] - dc[o]; var r1 := db[o + 1] - dc[o + 1]; var r2 := db[o + 2] - dc[o + 2]; var q := r0 * r0 + r1 * r1 + r2 * r2
		if q < 1600: continue
		alle += 1; if (da[o] - dc[o]) * r0 + (da[o + 1] - dc[o + 1]) * r1 + (da[o + 2] - dc[o + 2]) * r2 < q * .4: weg_ += 1
	if alle > 150: anteile.append([snappedf(float(weg_) / alle, .001), i, alle])
	for w in v.wagen:
		if w.ab > 140.0: continue
		var kasten := Rect2(); var erst := true; var x: Transform3D = w.pose(v._t); var hinten := false
		for e in 8:
			var p: Vector3 = x * Vector3((e & 1) * 2 - 1, 0, 0) ; p = x * Vector3(((e & 1) * 2 - 1) * w.breit * .5, (e >> 1 & 1) * float(w.info.H), (-w.bug if e >> 2 & 1 else w.heck)); if cam.is_position_behind(p): hinten = true; break
			var s := cam.unproject_position(p); if erst: kasten = Rect2(s, Vector2.ZERO); erst = false
			else: kasten = kasten.expand(s)
		if hinten: continue
		kasten = kasten.intersection(Rect2(Vector2.ZERO, g)); if kasten.size.x < 6 or kasten.size.y < 5: continue
		var ein := 0.0; var soll := 0.0; var px := 0
		for yy in range(int(kasten.position.y), int(kasten.end.y)): for xx in range(int(kasten.position.x), int(kasten.end.x)):
			var o := (yy * br + xx) * 3; var r0 := db[o] - dc[o]; var r1 := db[o + 1] - dc[o + 1]; var r2 := db[o + 2] - dc[o + 2]; var q := r0 * r0 + r1 * r1 + r2 * r2
			if q < 900: continue
			px += 1; soll += q; ein += clampf((da[o] - dc[o]) * r0 + (da[o + 1] - dc[o + 1]) * r1 + (da[o + 2] - dc[o + 2]) * r2, 0.0, q * 1.2)
		if px < 14: continue
		var teil := ein / soll; zahl.bildwagen += 1
		if teil < .55: schlecht = true; _melde("schwach", i, w, "nur zu %d %% da (%d Punkte, %s)" % [roundi(teil * 100), px, "nah" if w.nah else "fern"])
	if arg.has("aus") and (schlecht or i % int(arg.get("jedes", 60)) == 0):
		var m := Image.create(br * 2, int(g.y), false, Image.FORMAT_RGB8); m.blit_rect(_a, Rect2i(Vector2i.ZERO, _a.get_size()), Vector2i.ZERO); m.blit_rect(_b, Rect2i(Vector2i.ZERO, _b.get_size()), Vector2i(br, 0)); m.save_png("%s/%s_%04d%s.png" % [arg.aus, arg.get("name", "b"), i, "_X" if schlecht else ""])
