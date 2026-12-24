extends SceneTree
## Bilder der Spätschicht. tools/run.sh 960x540 --script res://dev/spaet_studio.gd -- --bilder=raum1,raum2,... [--stimmung=arbeit|nacht] [--aus=/ordner] [--fahrer=1] [--b=12]
## Außen: --aussen=1 --sys=sky,ground,buildings,landmarks --bilder=weg_15,tor_22,auf_22,drin_22 (Name_Stunde; viel Speicher, nur mit flock)
## Ohne Stadt: nur Himmel und die Werkstatt. Bilder: raum1..raum4, buehne, kabine, toni, jessi, olaf, arbeit_toni ...
const Eingabe := preload("res://scripts/core/input_setup.gd")
class Welt extends Node3D: var sys := {}
const B := {                                              # Kamera, Blick (x rechts, y hoch, -z in den Raum), Bildwinkel
	raum1 = [Vector3(-6.2, 2.1, -2.2), Vector3(1.6, .8, -7.6), 74], raum2 = [Vector3(6.3, 2.3, -11.3), Vector3(-1.5, .7, -5.6), 74], raum3 = [Vector3(-6.1, 1.9, -11.2), Vector3(1.8, .8, -5.2), 74], raum4 = [Vector3(1.1, 1.65, -2.0), Vector3(-2.6, 1.0, -9.0), 72],
	buehne = [Vector3(-2.7, 1.45, -4.4), Vector3(0, .95, -6.4), 50], tafel = [Vector3(1.2, 1.7, -8.4), Vector3(4.0, 1.7, -12.0), 60], bank = [Vector3(-3.4, 1.7, -4.4), Vector3(-6.6, 1.1, -6.6), 62], sofa = [Vector3(2.6, 1.6, -5.2), Vector3(5.6, .8, -2.4), 62], kabine = [Vector3(-1.62, 1.92, .98), Vector3(.3, .7, -.2), 68], tor = [Vector3(-.6, 1.65, -4.6), Vector3(0, 1.1, 0), 62]}
const AUSSEN := {weg = [Vector3(11.0, 1.75, 10.5), Vector3(-.5, 1.1, -.5), 52], tor = [Vector3(-3.4, 1.65, 7.6), Vector3(.2, 1.1, .6), 56], auf = [Vector3(-2.6, 1.6, 7.0), Vector3(.1, 1.0, .4), 56], drin = [Vector3(-1.62, 1.92, .98), Vector3(.3, .7, -.2), 68], seite = [Vector3(9.5, 2.2, 8.5), Vector3(-1, 1.1, -3), 58]}
var a := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var game := root.get_node("Game"); var ev := root.get_node("Events"); game.state = game.new_state(); game.in_menu = false; Eingabe.setup(); var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(a.get("sys", "sky")).split(",")))
	var cam := Camera3D.new(); cam.near = .05; cam.far = 4000; root.add_child(cam); cam.make_current(); game.camera = cam; ev.time_changed.emit(23.0 if a.get("stimmung", "") == "nacht" else 15.0)
	if a.has("aussen"): await _aussen(w, cam, ev, game); quit(); return
	var s: Node3D = load("res://scripts/shop/spaetschicht.gd").new(); w.add_child(s); await s.build(w); var t := Time.get_ticks_msec(); s.open(); print("Raum laden %d ms" % (Time.get_ticks_msec() - t)); if a.has("stimmung"): s.stimmung(a.stimmung)
	var b: RigidBody3D = load("res://scripts/bike/bike.gd").new(); if not a.has("fahrer"): b.set_meta("no_rider", true)
	root.add_child(b); b.setup(game.config()); b.freeze = true; var pl: Transform3D = s.platz(); b.teleport(pl.origin, s._gier(pl.basis)); b.global_transform = pl; b.st.transform = pl; game.player = b; s._klapp = 1.0; s._buehne_stellen()
	var aus := str(a.get("aus", "/tmp")); var L := str(a.get("bilder", "raum1,raum2,raum3")).split(",")
	for i in 6: await process_frame
	if a.has("warte"): for i in int(a.warte): await process_frame
	for n in L:
		cam.fov = 60.0; var x := Transform3D()
		if B.has(n): var o: Vector3 = s._welt(B[n][0], Basis(), true).origin; x = Transform3D(Basis.looking_at(s._welt(B[n][1], Basis(), true).origin - o), o); cam.fov = B[n][2]
		elif n.begins_with("slot_"): x = s.camera_for(n.trim_prefix("slot_")); cam.fov = 46.0
		elif has_method("b_figur"): x = await call("b_figur", n, s, cam)
		cam.global_transform = x; b.global_transform = pl; var fr := int(a.get("b", "10")); var tt := Time.get_ticks_msec()
		for i in fr: await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/%s.png" % [aus, n]); print("%s %d ms/Bild Zeichenaufrufe %d Dreiecke %d" % [n, (Time.get_ticks_msec() - tt) / fr, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()
func _aussen(w: Node3D, cam: Camera3D, ev: Node, game: Node) -> void:
	var s: Node3D = load("res://scripts/shop/spaetschicht.gd").new(); w.add_child(s); var o: Vector3 = s._welt(Vector3(0, 1.6, 9)).origin; cam.global_position = o; cam.look_at(s.MITTE); await s.build(w); var b: RigidBody3D
	if a.has("moped"): b = load("res://scripts/bike/bike.gd").new(); if not a.has("fahrer"): b.set_meta("no_rider", true)
	if b: root.add_child(b); b.setup(game.config()); var x: Transform3D = s._welt(Vector3(.0, 0, 4.4)); b.teleport(x.origin, s._gier(s.rahmen.basis)); game.player = b
	for i in 25: await process_frame
	for n: String in str(a.bilder).split(","):
		var t := n.split("_"); var k: Array = AUSSEN[t[0]]; ev.time_changed.emit(float(t[1])); var offen := t[0] in ["auf", "drin"]; s._tore.obena.setze(1.0 if offen else 0.0); s._tore.obena.set_meta("ziel", 1.0 if offen else 0.0); s.zustand = s.Z.AUF if offen else s.Z.ZU; s._zt = 0.0
		var p: Vector3 = s._welt(k[0]).origin; cam.look_at_from_position(p, s._welt(k[1]).origin); cam.fov = k[2]
		if t.size() > 2: ev.weather_changed.emit(t[2])
		for i in 14: s._zt = 0.0; await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s/a_%s.png" % [a.get("aus", "/tmp"), n]); print(n, " ms fertig")
