extends SceneTree
## KLEINE BUEHNE FUER AUTOLACK, REIFEN UND SCHMUTZ (shaders/auto_haut.gdshaderinc). Echter Himmel (sky.gd), helle Strasse, Kamera in Augenhoehe wie in dev/karten_foto.gd:
## so sieht der Lack aus wie im Spiel. (leben_studio.gd schaut gegen die Sonne, da glaenzt alles.) Braucht rund 1 GB statt 4.
##   tools/run.sh 960x540 --script res://dev/lack_studio.gd -- --voll --ziel=/ordner --nur=mcd,front [--uhr=14] [--wetter=klar] [--preset=hoch] [--licht] [--nass=1]
## --warten=/ordner/befehl.txt: bleibt offen und macht fuer jede neue Zeile "ansichten|uhr|wetter|nass|licht|anhang" neue Bilder, liest dabei die Auto-Shader frisch von der Platte (zum schnellen Einstellen). "ende" beendet.
## Eigene Ansicht: name:x/z/hoehe/blick/neigung/bildwinkel
## Ansichten: mcd (Sonne im Ruecken, Kombi von der Seite wie Foto mcd_parkplatz), front (Dreiviertel), gegen (gegen die Sonne), reihe (Parkreihe schraeg), nah (Rad und Schweller), gross (Bus, Transporter, Streife)
const Fz := preload("res://scripts/life/fahrzeug.gd")
## Modell, Farbe, x, z, Richtung (Grad, 0 = Nord), Zufall
const WAGEN := [["kombi", 4, -1.2, -7.4, 302, .35], ["transporter", 0, -.6, -11.2, 302, .5], ["limo", 1, 12.0, -17.0, 122, .2], ["suv", 5, 15.0, -19.2, 122, .6], ["kompakt", 0, 18.0, -21.4, 122, .4], ["klein", 3, 21.0, -23.6, 122, .8],
	["kompakt", 6, -30.0, -5.0, 180, .55], ["kombi", 0, -32.8, -8.5, 180, .3], ["limo", 2, -35.6, -9.0, 180, .7], ["suv", 1, -38.6, -8.6, 180, .15], ["klein", 7, -41.2, -8.9, 180, .95],
	["bus", 19, 40.0, -14.0, 250, .4], ["streife", 18, 39.0, -8.5, 250, .12], ["transporter", 0, 31.0, -12.5, 250, .9]]
## x, z, Hoehe, Blick (0 = Nord, 90 = Ost), Neigung, Bildwinkel
const SICHT := {mcd = [-4.4, 0.0, 1.3, 32.0, -4.0, 54.0], front = [-26.4, .6, 1.35, 318.0, -8.0, 50.0], gegen = [-33.5, -16.5, 1.3, 172.0, -4.0, 54.0], reihe = [7.0, -10.5, 1.3, 78.0, -5.0, 50.0], nah = [-28.3, -.9, .75, 325.0, -6.0, 46.0], gross = [36.0, .5, 1.5, 5.0, .0, 66.0]}
var a := {}
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); var ev := root.get_node("Events"); var uhr := float(a.get("uhr", "14")); var wetter := str(a.get("wetter", "klar")); var ziel := str(a.get("ziel", "/tmp")); var pr := str(a.get("preset", "hoch"))
	g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = pr; g.settings.render_scale = 1.0; g.state = g.new_state(); g.state.hour = uhr; g.state.weather = wetter; g.in_menu = false
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["sky"]); var s: Node3D = w.sys.sky; s.uhr_an(false)
	var cam := Camera3D.new(); cam.far = 6000.0; cam.near = .05; root.add_child(cam); cam.make_current(); g.camera = cam; const Y := 100.0
	_kasten(Vector3(0, Y - .1, 0), Vector3(600, .2, 600), Color(.50, .485, .465), .9); _kasten(Vector3(-20, Y + 3, -60), Vector3(60, 6, 8), Color(.86, .84, .80), .9); _kasten(Vector3(60, Y + 4, -70), Vector3(50, 8, 10), Color(.80, .80, .79), .9); _kasten(Vector3(-36, Y + 3, 16), Vector3(30, 6, 6), Color(.86, .83, .76), .9)
	for i in 14: _kasten(Vector3(-90 + i * 14, Y + 4 + i % 3, -110), Vector3(13, 8 + (i % 3) * 2, 6), Color(.16, .24, .09), 1.0)
	for x: Array in WAGEN: var f: Node3D = Fz.new(); root.add_child(f); f.setup(x[0], x[1], 7, x[5]); f.position = Vector3(x[2], Y, x[3]); f.rotation.y = -deg_to_rad(x[4]); f.rollen(.3, 0.0); _w.append(f)
	_cam = cam; _sky = s; var erst := "%s|%s|%s|%s|%s|%s" % [a.get("nur", ",".join(SICHT.keys())), uhr, wetter, a.get("nass", "-1"), "1" if a.has("licht") else "0", a.get("als", "")]; await _bilder(erst, ziel)
	if a.has("warten"):
		var alt := ""; OS.low_processor_usage_mode = true; Engine.max_fps = 4
		while true:
			root.disable_3d = true; await create_timer(.5).timeout; var t := FileAccess.get_file_as_string(str(a.warten)).strip_edges() if FileAccess.file_exists(str(a.warten)) else ""
			if t == alt or t == "": continue
			alt = t; root.disable_3d = false; Engine.max_fps = 0
			if t.begins_with("ende"): break
			if t.begins_with("zeit|"): await _zeit(t.split("|")); continue
			for n: String in ["auto_basis", "auto_haut", "auto_glas"]: var i: ShaderInclude = load("res://shaders/%s.gdshaderinc" % n); var c := FileAccess.get_file_as_string("res://shaders/%s.gdshaderinc" % n); if i.code != c: i.code = c
			for z in t.split("\n"): await _bilder(z, ziel)
			print("[Lack] fertig ", t.md5_text().left(6)); Engine.max_fps = 4
	quit()
var _w: Array = []; var _cam: Camera3D; var _sky: Node3D
func _bilder(zeile: String, ziel: String) -> void:
	var z := zeile.split("|"); var uhr := float(z[1]); var wetter := z[2]; var g := root.get_node("Game"); var ev := root.get_node("Events"); var s := _sky; var cam := _cam; const Y := 100.0; var an := z[4] == "1"; g.state.hour = uhr; g.state.weather = wetter
	for f: Node3D in _w: f.bits = 257 if an else 0; f.scheinwerfer(an)
	ev.time_changed.emit(uhr); ev.weather_changed.emit(wetter); s.hour = uhr; s.weather = wetter; s._sek = 100.0; s._zug = Vector2.ZERO
	for n0: String in z[0].split(",", false):
		var n := n0.get_slice(":", 0); var q: Array = SICHT.get(n, []) if not ":" in n0 else Array(n0.get_slice(":", 1).split("/")).map(func(x: String) -> float: return float(x))
		if q.size() < 6: print("[Lack] unbekannte Ansicht ", n0); continue
		var b := deg_to_rad(q[3]); var ne := deg_to_rad(q[4]); cam.fov = q[5]; var p := Vector3(q[0], Y + float(q[2]), q[1]); cam.look_at_from_position(p, p + Vector3(sin(b), 0, -cos(b)) * cos(ne) + Vector3.UP * sin(ne))
		if wetter == "klar" and s.hoehe > 3.0:
			for i in 60:
				s._zug = Vector2(.37, .21) * i
				if s.wolkenschatten(p) > .97 and s.wolkenschatten(p - cam.global_basis.z * 12.0) > .97: break
		s.sofort(); root.scaling_3d_scale = .25
		for i in int(a.get("bilder", "14")): await process_frame
		if float(z[3]) >= 0.0: RenderingServer.global_shader_parameter_set("wetness", float(z[3]))
		(load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.use_taa = false; root.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA; root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = 1.0; root.texture_mipmap_bias = -.25
		for i in 3: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s%s.jpg" % [ziel, n, z[5]], .93); print("[Lack] %s Umgebung %.2f Sonne %.2f %d ms" % [n, s.env.ambient_light_energy, s.sonne.light_energy, Time.get_ticks_msec()])
## "zeit|/ordner_alt|/ordner_neu": dieselbe Nahansicht (Auto fuellt das Bild) abwechselnd mit beiden Fassungen der Auto-Shader, kuerzeste Bildzeit in ms
func _zeit(z: PackedStringArray) -> void:
	_cam.fov = 14.0; _cam.look_at_from_position(Vector3(-3.4, 101.2, -2.6), Vector3(-1.0, 100.75, -7.4)); var rid := root.get_viewport_rid(); RenderingServer.viewport_set_measure_render_time(rid, true); var best := {}
	for r in 4:
		for o: String in [z[1], z[2]]:
			for n: String in ["auto_basis", "auto_haut", "auto_glas"]: (load("res://shaders/%s.gdshaderinc" % n) as ShaderInclude).code = FileAccess.get_file_as_string(o + "/%s.gdshaderinc" % n)
			for i in 14:
				await process_frame
				if i > 5: best[o] = minf(float(best.get(o, 1e9)), RenderingServer.viewport_get_measured_render_time_gpu(rid))
	print("[Lack] Zeit ", best)
func _kasten(o: Vector3, g: Vector3, f: Color, r: float) -> void:
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = g; m.mesh = b; var s := StandardMaterial3D.new(); s.albedo_color = f; s.roughness = r; m.material_override = s; m.position = o; root.add_child(m)
