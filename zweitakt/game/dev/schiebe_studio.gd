extends "res://dev/figuren_studio.gd"
## Bilder: Schieben, Bein neben hohem Auspuff, Tacho im Blick, Anbauteile.   ZT_TIMEOUT=580 tools/run.sh 640x360 --script res://dev/schiebe_studio.gd -- <modi> <zielordner/>
## Modi: seite (Schrittfolge) vorn hinten blende steil (MOPED=<id>, SOLO=1 ohne Mitfahrerin) · bein (Enduro, Resonanz-Auspuff) · tacho (Schwalbe: Lenker, Helm, Helm beim Schieben) · teile (Antenne aus 2,5 m, Rennverkleidung bei Volleinschlag)
class Rad extends Halter:
	var visual: Node3D; var has_passenger := false
var h: Rad; var mo: Node3D; var f: Node3D; var l: Node3D; var st: RefCounted
func baue(bike: String, teile := {}, solo := false) -> void:
	if h: h.queue_free(); await process_frame
	OS.set_environment("MOPED", bike); h = Rad.new(); var q := paar(h); mo = q[0]; f = q[1]; l = q[2]; h.visual = mo; h.remote = true
	if not teile.is_empty(): mo.setup(bike, {parts = teile})
	if solo: h.passenger = null; l.queue_free(); l = null
	st = Zustand.new(); st.contact_f = true; st.contact_r = true; st.susp_f = .035; st.susp_r = .03; h.st = st
func lauf(t: float, v: float, gas: float) -> void:
	st.speed = v; st.throttle = gas; st.lean = -.075 if v < .6 else 0.0; var T := Transform3D(Basis(Vector3.BACK, -st.lean), Vector3.ZERO); h.transform = T; st.transform = T; st.pos_r = T * Vector3(0, 0, .605); st.pos_f = T * Vector3(0, 0, -.605); st.velocity = Vector3(0, 0, -v)
	for i in int(t * 60.0): mo.update_state(st, 1.0 / 60.0); f.update_state(st, 1.0 / 60.0); (l.update_state(st, 1.0 / 60.0) if l else null)
func _run() -> void:
	var a := OS.get_cmdline_user_args(); var modi := (a[0] if a.size() > 0 else "seite").split(","); out = a[1] if a.size() > 1 else "/tmp/"; studio()
	if "seite" in modi or "vorn" in modi or "hinten" in modi or "blende" in modi or "steil" in modi:
		await baue(OS.get_environment("MOPED") if OS.has_environment("MOPED") else "s51", {}, OS.has_environment("SOLO")); st.engine_on = false
		if "blende" in modi:
			lauf(1.0, 0.0, 0.0); lauf(.30, .2, 1.0)
			for i in 4: lauf(.2, .5, 1.0); await bild("blende_%d" % i, Vector3(-3.0, 1.3, -1.9), Vector3(-.1, .85, .3), 34, 2)
		lauf(2.5, 1.6, 1.0)
		if "vorn" in modi: await bild("vorn", Vector3(-1.9, 1.35, -3.2), Vector3(-.15, .85, .3), 32, 2); await bild("rechts", Vector3(3.4, 1.4, -1.2), Vector3(-.1, .85, .4), 32, 2)
		if "seite" in modi:
			for i in 3: lauf(.2, 1.6, 1.0); await bild("seite_%d" % i, Vector3(-4.2, 1.15, .45), Vector3(0, .82, .45), 28, 2)
		if "hinten" in modi: await bild("hinten", Vector3(.35, 1.8, 4.2), Vector3(-.1, .85, 0), 34, 2); await bild("haende", Vector3(-1.05, 1.55, -1.0), Vector3(-.05, .95, -.1), 30, 2)
		if "steil" in modi: st.pitch = .10; lauf(1.0, .5, 1.0); await bild("steil", Vector3(-4.2, 1.15, .45), Vector3(0, .82, .45), 28, 2)
	if "bein" in modi:
		await baue("s51e", {auspuff = "resonanz"}); st.engine_on = true; lauf(1.5, 9.0, .3); await bild("bein", Vector3(1.9, .75, -1.1), Vector3(.12, .52, .25), 30, 2); await bild("bein_h", Vector3(1.25, 1.0, 1.9), Vector3(.12, .5, .15), 32, 2)
	if "teile" in modi:
		await baue("s51", {deko = "antenne", verkleidung = "voll"}, true); st.engine_on = true; lauf(1.0, 9.0, .3); f.visible = false; await bild("antenne", Vector3(-1.9, 1.35, 2.5), Vector3(0, 1.05, .75), 40, 2)
		st.steer = .45; st.susp_f = .095; st.susp_r = .08; for i in 60: mo.update_state(st, 1.0 / 60.0)
		await bild("voll_ein", Vector3(1.1, .62, -2.0), Vector3(0, .62, -.45), 34, 2); st.steer = 0.0; st.susp_f = .035; for i in 60: mo.update_state(st, 1.0 / 60.0)
		await bild("voll", Vector3(.9, .95, -2.3), Vector3(0, .68, -.35), 34, 2)
	if "tacho" in modi:
		await baue("schwalbe"); st.engine_on = true; lauf(1.5, 12.0, .3); var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.set_process(false); rig.set_physics_process(false); rig.bike = h
		for art: String in ["lenker", "helm", "schieb"]:
			if art == "schieb": st.engine_on = false; lauf(2.5, 1.6, 1.0)
			f.first_person(art != "lenker"); rig.mode = "helm" if art == "schieb" else art; rig._neu = true
			for i in 90: rig.call("_" + str(rig.mode), h.transform, st, 1.0 / 60.0, 1.0 / 60.0); rig._neu = false
			cam.global_transform = rig.cam.global_transform; cam.near = .035; cam.fov = rig.cam.fov; cam.make_current(); for i in 2: await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(out + "tacho_" + art + ".png"); print("tacho_", art)
	quit()
