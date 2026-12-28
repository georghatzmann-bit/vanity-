extends "res://dev/admin_buehne.gd"
## BILDSTREIFEN der Admin-Wirkungen am Spieler (Buehne: dev/admin_buehne.gd)
##   ZT_TIMEOUT=200 tools/run.sh 960x540 --fixed-fps 60 --script res://dev/admin_spieler_studio.gd -- --was=rakete --out=/ordner/ [--zeiten=.5,1,2] [--weit=6] [--dreh=2.2] [--sp=4 Bilder je Reihe] [--ohne_fx] [--bike=s51] [--rig]
## :mit zeigt den Mitspieler 40 m daneben (so sehen es die anderen), :fuss zu Fuss, :v8 mit 8 m/s, --rig nimmt die echte Spielkamera
const ZEITEN := {rakete = [.3, .7, 1.0, 1.6, 2.6, 3.2, 3.8, 5.0, 8.0, 10.6, 11.6, 12.2], ballon = [.3, .6, .9, 1.4, 2.4, 4.0, 6.0, 9.0, 15.3, 17.0, 18.0, 18.8], kaefig = [.2, .5, .7, .85, 1.0, 1.3, 2.0, 5.0, 10.1, 10.4, 10.7, 11.2], umwerfen = [.1, .3, .5, .8, 1.2, 1.8, 2.6, 3.4, 4.0, 4.6, 5.4, 6.2], winzig = [.1, .4, 1.0, 2.0], riesig = [.1, .4, 1.0, 2.0], dickkopf = [.1, .4, 1.0, 2.0], mond = [.2, .5, .8, 1.2, 1.6, 2.0, 2.6, 3.2]}
const WEIT := {rakete = 9.0, ballon = 7.5, kaefig = 7.0, umwerfen = 6.0, riesig = 6.5, mond = 9.0}
var bilder: Array[Image] = []; var rig: Node
var _mit_ := false; var _zf := false
## --was=rakete,ballon:fuss,kaefig:mit,winzig+dickkopf:v8   mehrere Boegen in einem Lauf (das Laden dauert laenger als die Bilder)
func _lauf() -> void:
	root.disable_3d = true; print("los nach %.0f s" % (Time.get_ticks_msec() * .001)); var liste := str(a.get("was", "rakete")).split(",")
	if a.has("rig"): rig = load("res://scripts/camera/camera_rig.gd").new(); w.add_child(rig); rig.follow(b); rig.schnitt(); rig.cam.make_current(); g.camera = rig.cam
	for q in liste: await _einer(q)
func _einer(was: String) -> void:
	var art := was.split(":"); var teile := art[0].split("+"); var id := teile[0]; var weit := float(a.get("weit", WEIT.get(id, 4.5))); var v := 0.0; _zf = "fuss" in art; _mit_ = "mit" in art; bilder.clear()
	var zt: Array = Array(str(a.zeiten).split(",")).map(func(x: String) -> float: return float(x)) if a.has("zeiten") else ZEITEN.get(id, [1.0, 2.0, 3.0]); for x in art: if x.begins_with("v"): v = float(x.substr(1))
	if _mit_: netz_an()
	await hin(Vector3.ZERO); if _mit_: await warte(4.0)
	if _zf: await runter()
	if v > 0.0: await tempo(v)
	if id == "mond": b._dv += Vector3.UP * 3.0
	for q in teile: befehl(q)
	var t := 0.0; var i := 0; var aus_ := {rakete = 14.0, ballon = 15.0, kaefig = 10.0}
	while i < zt.size():
		netz_takt(); await physics_frame; t += 1.0 / 60.0
		for q in teile: if aus_.has(q) and t >= float(aus_[q]): aus_.erase(q); adm.aus(q, 0)
		_kamera(weit); root.disable_3d = t < float(zt[i]) - float(a.get("vor", ".15" if id == "rakete" else ".06"))          # ohne Grafikkarte ist jedes Bild teuer
		if t < float(zt[i]): continue
		await RenderingServer.frame_post_draw; bilder.append(root.get_texture().get_image()); i += 1
	root.disable_3d = true; _bogen("%s/%s.png" % [a.out, was.replace(":", "_").replace("+", "_") + ("_rig" if rig else "")]); adm.alles_aus(); await warte(.2)
func _kamera(weit: float) -> void:
	if rig: return
	var o: Vector3 = mit.ort() if _mit_ else g.ich().global_position; var d := Vector3(sin(float(a.get("dreh", "2.2"))), .16, cos(float(a.get("dreh", "2.2")))).normalized() * weit; var hoch := 1.0
	if adm._schau.values().any(func(s: Variant) -> bool: return s.auf > 0.0): d *= 1.6; hoch = 3.0
	kam.global_position = o + d + Vector3.UP * hoch * .9; kam.look_at(o + Vector3.UP * hoch)
func _bogen(p: String) -> void:
	var sp := int(a.get("sp", 4)); var gr := Vector2i(1600, 900) / sp; var z := ceili(bilder.size() / float(sp)); var im := Image.create(gr.x * sp, gr.y * z, false, Image.FORMAT_RGB8)
	for i in bilder.size(): var x := bilder[i]; x.resize(gr.x, gr.y, Image.INTERPOLATE_LANCZOS); x.convert(Image.FORMAT_RGB8); im.blit_rect(x, Rect2i(Vector2i.ZERO, gr), Vector2i(i % sp, i / sp) * gr)
	im.save_png(p); print("Bogen: ", p)
