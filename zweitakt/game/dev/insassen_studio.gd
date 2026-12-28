extends SceneTree
## Wer sitzt im Auto? Kleine, schnelle Buehne ohne Himmel: tools/run.sh 1200x600 --script res://dev/insassen_studio.gd -- --aus=/ordner/x --autos=kombi,suv --sicht=vorn,seite,innen [--lenk=0.3] [--stufe=hoch] [--ab=4.5] [--bits=256] [--messen] (autos=polizei geht auch)
const Fz := preload("res://scripts/life/fahrzeug.gd")
## Der Streifenwagen (autos=polizei) kommt aus police_auto.gd mit zwei Beamten, ohne Regie und ohne Blaulicht
class Wagen extends Node3D:
	var nr := 3; var lenk := 0.0; var rad_dreh := .4; var rad_y := [0.0, 0.0, 0.0, 0.0]
class Streife extends Node3D:
	var w := Wagen.new(); var info := {}; var insassen: Array = []; var auto: RefCounted; var bits := 0
	func setup() -> void:
		add_child(w); info = Fz.Kat.modell("streife").info; auto = load("res://scripts/life/police_auto.gd").new(); auto.baue(self)
		for r: String in ["lenken", "beifahrer"]:
			var f: Node3D = load("res://scripts/life/police_beamter.gd").new(); add_child(f); f.baue(null); f.position = auto.punkte["sitz_" + r]; f.sitze(r); f.set_meta("art", r); insassen.append(f)
	func rollen(_m: float, l: float) -> void: w.lenk = l; auto.stelle(w, 1.0, 5.0); auto.puppe(false); auto.leuchten(bits & 1 != 0, true, bits & 2 != 0, bits & 4 != 0, bits & 8 != 0, bits & 16 != 0); auto.anzeige("STOP")
func _initialize() -> void: _run.call_deferred()
func _zahlen() -> Vector3i:
	return Vector3i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576)
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := Node3D.new(); root.add_child(w); var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.62, .70, .78); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(.80, .86, .95); u.ambient_light_energy = .8; u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; w.add_child(e)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-42, 150, 0); so.light_energy = 1.5; so.shadow_enabled = true; w.add_child(so)
	var b := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(80, 80); b.mesh = pl; var bm := StandardMaterial3D.new(); bm.albedo_color = Color(.30, .30, .31); b.material_override = bm; w.add_child(b)
	Fz.Leute.guete(str(a.get("stufe", "hoch"))); Fz.Kat.guete(str(a.get("stufe", "hoch")))
	var autos := str(a.get("autos", "kompakt,kombi,suv,limo")).split(","); var c := Camera3D.new(); c.fov = float(a.get("fov", 40)); c.near = .03; w.add_child(c); c.make_current(); var nr := 0; var ab := float(a.get("ab", 4.6))
	for si: String in str(a.get("sicht", "vorn")).split(","):
		var l: Array = []; var bilder: Array[Image] = []
		for i in autos.size():
			var f: Node3D = Streife.new() if autos[i] == "polizei" else Fz.new(); w.add_child(f)
			if autos[i] == "polizei": f.setup()
			else: f.setup(autos[i], [8, 3, 1, 5, 14, 0][i % 6], i + 2, float(a.get("zufall", .13 + i * .171)))
			f.bits = int(a.get("bits", 256)); f.rollen(.4, float(a.get("lenk", "0"))); l.append(f)
			var lr: Array = f.info.get("lenkrad", [0, 1, 0]); var z := Vector3(lr[0], lr[1] + .12, float(lr[2]) + .25); var h := float(f.info.H)
			match si:
				"vorn": c.position = Vector3(z.x * .4 - .9, h * .5 + .75, z.z - ab); c.look_at(Vector3(0, h * .62, z.z))
				"seite": c.position = Vector3(-ab, h * .5 + .55, z.z - .8); c.look_at(z)
				"innen": c.position = Vector3(z.x + .55, z.y + .28, z.z - .35); c.look_at(z + Vector3(0, -.10, 0))
				"hinten": c.position = Vector3(-1.6, h * .5 + .75, float(f.info.heck) + ab); c.look_at(Vector3(0, h * .5, 0))
			for k in 6: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); bilder.append(im)
			if a.has("messen"):                                          # Kosten eines Wagens mit und ohne Leute darin
				var mit := _zahlen()
				for x: Node3D in f.insassen: x.visible = false
				await process_frame; await process_frame; await RenderingServer.frame_post_draw; var ohne := _zahlen(); print("KOSTEN ", autos[i], " ab ", ab, " m: Aufrufe ", mit.x, " / ohne Leute ", ohne.x, ", Dreiecke ", mit.y, " / ", ohne.y, ", Texturen MB ", mit.z)
			print(si, " ", autos[i], " Leute ", f.insassen.map(func(x: Node3D) -> String: return str(x.get_meta("art", x.get("art"))) + str(x.position.snapped(Vector3.ONE * .01))))
			f.queue_free(); await process_frame
		var g := bilder[0].get_size(); var sp := mini(2, bilder.size()); var o := Image.create(g.x * sp, g.y * ceili(bilder.size() / float(sp)), false, Image.FORMAT_RGB8)
		for i in bilder.size(): o.blit_rect(bilder[i], Rect2i(Vector2i.ZERO, g), Vector2i(i % sp * g.x, i / sp * g.y))
		o.save_jpg("%s_%s.jpg" % [a.get("aus", "/tmp/insassen"), si], .88); nr += 1
	quit()
