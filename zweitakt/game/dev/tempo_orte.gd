extends SceneTree
## TEMPO DER GRAFIK an sechs festen Orten (0.2.4.1): Zeichenaufrufe, Dreiecke, Schattendurchgaenge, Lichter, Bildzeit der Karte je Stufe und Sparschritt. Baut die Stadt einmal auf, mit parkenden Autos und einem stehenden Moped.
##   ZT_TIMEOUT=900 tools/run.sh 640x360 --script res://dev/tempo_orte.gd -- --voll --konf=niedrig:0:.67,niedrig:1:.5,mittel:0:.77 [--orte=hauptstrasse,mcd] [--uhr=15] [--wetter=klar] [--bilder=ordner] [--name=neu] [--je_system] [--zeit=5] [--moped=s51]
##   --konf      Stufe:Sparschritte:innere Aufloesung (gleich fuer alt und neu aufrufen, um zwei Staende zu vergleichen)
##   --zeit=n    n Bilder messen. "Arbeit" = Rechenzeit aller Faeden je Bild (Software-Grafik: das ist die Arbeit der Karte, unabhaengig davon, was sonst laeuft), "Karte" = schnellstes Bild nach der Uhr
##   --wie=1920  Dreiecke und Fernstufen so waehlen, als waere das Bild so breit (Godot rechnet die Fernstufen in Bildpunkten)
##   --aus=a,b   teure Dinge einzeln abschalten und die Zeit noch einmal messen: himmel, schatten, glanz, linse, luft, belichtung, farben, kante, gras, licht
const ORTE := {
	hauptstrasse = [Vector2(17.4, 1087.9), 343.0], marktplatz = [Vector2(-56.1, 989.2), 112.0], mcd = [Vector2(467, -1178), 32.0], finkenweg = [Vector2(-240, 1262), 233.4], waldrand = [Vector2(832.5, -1145.2), 130.0], garage = [Vector2(15, 975), 40.0]}
var a := {}; var G: Node; var geo: Node; var welt: Node3D; var cam: Camera3D; var _bike: Node3D
func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var kn: Array = Array(str(a.get("konf", "niedrig:0:.67")).split(",")).map(func(s: String) -> PackedStringArray: return s.split(":")); var Sk: GDScript = load("res://scripts/core/startklar.gd")
	seed(7); G = root.get_node("Game"); geo = root.get_node("Geo"); var ev := root.get_node("Events"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.stufe_auto = true; G.settings.traffic = 0.0; G.settings.motion_blur = false; G.settings.preset = kn[0][0]; Sk.spar = int(kn[0][1]); Sk.bild = float(kn[0][2])
	G.state = G.new_state(); G.state.hour = float(a.get("uhr", "15")); G.state.weather = str(a.get("wetter", "klar")); G.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); cam = Camera3D.new(); cam.far = 6000.0; cam.near = .05; cam.fov = 72.0; root.add_child(cam); cam.make_current(); G.camera = cam
	var orte: Array = str(a.get("orte", ",".join(ORTE.keys()))).split(","); _hin(ORTE[orte[0]]); root.disable_3d = true
	await welt.build(str(a.get("sys", "sky,ground,buildings,nature,landmarks,showroom,props")).split(","))
	if not a.has("ohne_autos"): var l: Node = load("res://scripts/life/life.gd").new(); l.name = "life"; l.nur = ["parkend"]; welt.add_child(l); welt.sys.life = l; await l.build(welt); welt._strom.append(l)
	if a.get("moped", "s51") != "0": _bike = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(_bike); _bike.setup(str(a.get("moped", "s51")), G.stock_config(str(a.get("moped", "s51")))); if ResourceLoader.exists("res://scripts/bike/rider.gd"): _reiter()
	ev.graphics_changed.emit(kn[0][0]); if welt.sys.has("sky"): welt.sys.sky.uhr_an(false)
	if welt.sys.has("nature"): welt.sys.nature.anker = _bike if _bike else cam
	root.disable_3d = false; var R := RenderingServer; var v := root.get_viewport_rid(); R.viewport_set_measure_render_time(v, true); print("[Tempo] Speicher %d MB (Bilder %d, Netze %d)" % [R.get_rendering_info(R.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, R.get_rendering_info(R.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576, R.get_rendering_info(R.RENDERING_INFO_BUFFER_MEM_USED) / 1048576])
	var letzte := str(kn[0][0]); var nz := int(a.get("zeit", "3"))
	for o: String in orte:
		for k: PackedStringArray in kn:
			Sk.spar = int(k[1]); Sk.bild = float(k[2]); G.settings.preset = k[0]
			if k[0] != letzte or kn.size() > 1: letzte = k[0]; ev.graphics_changed.emit(k[0])
			_hin(ORTE[o]); ev.time_changed.emit(float(a.get("uhr", "15"))); ev.weather_changed.emit(str(a.get("wetter", "klar"))); var s: Node = welt.sys.sky; s._sek = 100.0; s._zug = Vector2.ZERO; s.sofort()
			if welt.sys.has("nature"): welt.sys.nature.sofort()
			for i in int(a.get("frames", "9")): s._sofort = 2; await process_frame
			root.mesh_lod_threshold *= root.size.x / float(a.get("wie", "1920"))
			print("[Tempo] %-12s %-18s %s" % [o, ":".join(k), await _mess(nz)])
			if a.has("bilder"): root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [a.bilder, a.get("name", "bild"), "_".join(k), o])
			if a.has("je_system"):
				for n: String in welt.sys.keys() + ["moped"]:
					var q: Node3D = _bike if n == "moped" else welt.sys[n]; if q == null or n == "sky": continue
					if n == "props": _props(false)
					else: q.visible = false
					await process_frame; await process_frame; print("[Tempo]     ohne %-11s %s" % [n, await _mess(2)])
					if n == "props": _props(true)
					else: q.visible = true
			for w: String in str(a.get("aus", "")).split(",", false): _aus(w, false); await process_frame; await process_frame; print("[Tempo]     aus  %-11s %s" % [w, await _mess(nz)]); _aus(w, true)
	print("[Tempo] fertig"); quit()
## Kleinkram zeichnet ohne Knoten, darum einzeln
func _props(an: bool) -> void:
	for o: RefCounted in welt.sys.props.arten:
		for i: RID in o.inst + o.inst2: RenderingServer.instance_set_scenario(i, welt.get_world_3d().scenario if an else RID())
var _alt := {}
func _aus(w: String, an: bool) -> void:
	var s: Node = welt.sys.sky; var e: Environment = s.env
	match w:
		"himmel": e.background_mode = Environment.BG_SKY if an else Environment.BG_COLOR
		"schatten": s.sonne.shadow_enabled = an
		"sonne": s.sonne.visible = an
		"glanz":
			if an: e.glow_enabled = _alt.glanz
			else: _alt.glanz = e.glow_enabled; e.glow_enabled = false
		"luft": s.post._luft.enabled = an
		"linse": s.post._ebene.visible = an
		"belichtung": s._attr.auto_exposure_enabled = an
		"farben": e.adjustment_enabled = an
		"nebel": e.fog_enabled = an
		"gras":
			for r: Dictionary in welt.sys.nature._ringe:
				for n: Node3D in r.da.values(): n.visible = an
		"boden": welt.sys.ground.visible = an
		"kante":
			if an: root.screen_space_aa = _alt.aa
			else: _alt.aa = root.screen_space_aa; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
func _reiter() -> void: var r: Node3D = load("res://scripts/bike/rider.gd").new(); _bike.add_child(r); r.setup("fahrer", _bike)
func _y(x: float, z: float) -> float: var g: Node = welt.sys.get("ground"); return g.ground_y(x, z) if g else geo.height(x, z)
func _hin(o: Array) -> void:
	var p: Vector2 = o[0]; var w := deg_to_rad(o[1]); var h := Vector3(sin(w), 0, -cos(w)); var q := Vector3(p.x, _y(p.x, p.y), p.y); cam.look_at_from_position(q + Vector3.UP * 1.75 - h * 3.4, q + h * 6.0 + Vector3.UP * .9)          # wie die Kamera hinter dem Moped
	if _bike: _bike.global_transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.z)), q)
func _mess(n: int) -> String:
	var R := RenderingServer; var v := root.get_viewport_rid(); var g := INF; var c := INF
	await process_frame; await R.frame_post_draw; var z0 := _rechenzeit()
	for i in n: await process_frame; await R.frame_post_draw; g = minf(g, R.viewport_get_measured_render_time_gpu(v)); c = minf(c, R.viewport_get_measured_render_time_cpu(v) + R.get_frame_setup_time_cpu())
	var z := (_rechenzeit() - z0) / n
	var i := func(t: int, k: int) -> int: return R.viewport_get_render_info(v, t, k)
	return "Aufrufe %4d + %4d Schatten  Objekte %4d + %4d  Dreiecke %5.2f + %5.2f Mio  Arbeit %6.0f ms  Karte %6.0f ms  Zeichnen %5.2f ms  Lichter %d" % [i.call(0, 2), i.call(1, 2), i.call(0, 0), i.call(1, 0), i.call(0, 1) / 1e6, i.call(1, 1) / 1e6, z, g, c, _lichter()]
## Rechenzeit aller Faeden bisher in ms (Linux): Die Software-Grafik rechnet auf dem Prozessor. Anders als die Uhrzeit haengt das kaum davon ab, was der Rechner nebenher tut
func _rechenzeit() -> float: var t := FileAccess.open("/proc/self/stat", FileAccess.READ).get_line().get_slice(") ", 1).split(" "); return (float(t[11]) + float(t[12])) * 10.0
func _lichter() -> int:
	var n := 0; var fr := cam.get_frustum()
	for l: Node in root.find_children("*", "Light3D", true, false):
		if not (l as Light3D).is_visible_in_tree() or l is DirectionalLight3D or (l as Light3D).light_energy <= 0.0: continue
		var r: float = l.omni_range if l is OmniLight3D else l.spot_range; if fr.all(func(p: Plane) -> bool: return p.distance_to(l.global_position) < r): n += 1
	return n
