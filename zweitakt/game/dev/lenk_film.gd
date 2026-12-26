extends SceneTree
## Lenk-Film (tools/ci_film.sh): echte Stadt, echtes Moped, echte Kamera des Spiels, echte Tasten (Input). --strecke= --moped= --von=Sek --bis=Sek --tempo= [--bild] [--teile=...]
const Basis1 := preload("res://dev/fahrer_tastatur.gd")
const Orte := {
	haupt = [Vector2(17, 1088), Vector2(-160, 345)], kreisel = [Vector2(-293, 330), Vector2(14, 975)], altstadt = [Vector2(-77, 870), Vector2(-258, 495)], wohnen = [Vector2(413, 604), Vector2(14, 975)],
	zurueck = [Vector2(14, 975), Vector2(-293, 330)], wohnen2 = [Vector2(14, 975), Vector2(413, 604)], pforz = [Vector2(-775, 384), Vector2(-160, 345)], leon = [Vector2(1023, 780), Vector2(413, 604)] }
## Ruhige Hand: drueckt erst, wenn die Nase sichtbar daneben zeigt, und haelt dann, bis es passt
class Hand extends "res://dev/fahrer_tastatur.gd":
	var auf := .11; var zu := .015; var rausch := .46; var kurz := .13; var pause := .14
	func tick(dt: float, bike: Object) -> Dictionary:
		var d := super(dt, bike); var x: Vector3 = bike.global_position; var v: Vector3 = bike.linear_velocity; var bl: Vector3 = -bike.global_transform.basis.z
		var t := Vector2(v.x, v.z).length(); var z := p[mini(k + roundi(3.0 + t * .95), p.size() - 1)]; var w := z - Vector2(x.x, x.z); var g: float = atan2(bl.x, -bl.z) - bike.angular_velocity.y * rausch
		var e: float = wrapf(atan2(w.x, -w.y) - g, -PI, PI); _hs += dt; var nun := _h
		if _h == 0:
			if absf(e) > auf and _hs > pause: nun = int(signf(e))
		elif _hs > kurz and e * _h < zu: nun = 0
		if nun != _h: _h = nun; _hs = 0.0; if nun != 0: druecke += 1
		d.lenk = float(_h); return d
	var _h := 0; var _hs := 9.0; var druecke := 0
## Der Fahrer von heute: haelt die Taste durch die Kurve (Regel steht in fahrer_tastatur.gd). Hand darueber ist die alte Regel vor der neuen Lenkung, nur noch mit --alte_hand zum Vergleichen
class Neu extends "res://dev/fahrer_tastatur.gd":
	var _h: int:
		get: return _lenk
	var druecke: int:
		get: return anschlaege
class Tasten extends Control:
	var film; const F := preload("res://scripts/ui/stil.gd")
	func _draw() -> void:
		var s := 46.0; var o := Vector2(44, size.y - 150)
		for q: Array in [["W", Vector2(s + 6, 0), &"gas"], ["A", Vector2(0, s + 6), &"links"], ["S", Vector2(s + 6, s + 6), &"bremse"], ["D", Vector2((s + 6) * 2, s + 6), &"rechts"]]:
			var an := Input.is_action_pressed(q[2]); var r := Rect2(o + q[1], Vector2(s, s)); var b := StyleBoxFlat.new(); b.set_corner_radius_all(8); b.bg_color = Color("#ffb02e") if an else Color(.05, .06, .07, .72); draw_style_box(b, r)
			draw_string(F.kopf(), r.position + Vector2(0, 33), q[0], HORIZONTAL_ALIGNMENT_CENTER, s, 26, Color("#101215") if an else Color(1, 1, 1, .85))
		draw_string(F.kopf(), Vector2(size.x - 344, size.y - 74), "%d km/h" % roundi(film.b._v.length() * 3.6), HORIZONTAL_ALIGNMENT_RIGHT, 300, 46, Color.WHITE)
		draw_string(F.inter(), Vector2(size.x - 344, size.y - 44), "Schräglage %d°" % absi(roundi(rad_to_deg(film.b.st.lean))), HORIZONTAL_ALIGNMENT_RIGHT, 300, 18, Color(1, 1, 1, .8))
var a := {}; var g: Node; var geo: Node; var netz: RefCounted; var welt: Node3D; var b: RigidBody3D; var kam: Node; var last := {}
var _t0 := 0; var _nr := 0
## jedes gezeichnete Bild als Datei (30 je Spielsekunde), das Moped steht waehrenddessen nicht: die Zeit laeuft mit --fixed-fps
func _knips() -> void:
	var im := root.get_texture().get_image(); im.save_jpg("%s/%05d.jpg" % [a.ziel, _nr], .93); _nr += 1
	if _nr <= 5 or _nr % 25 == 0: print("Bild %d nach %.0f s, %s" % [_nr, (Time.get_ticks_msec() - _t0) * .001, im.get_size()])
## Das Strassennetz hat Ecken, ein Mensch faehrt einen Bogen: --rund=6 mittelt die Linie zweimal ueber 6 m nach jeder Seite
func _rund(q: PackedVector3Array, n: int) -> PackedVector3Array:
	for mal in 2:
		var neu := q.duplicate()
		for i in range(1, q.size() - 1):
			var w := mini(n, mini(i, q.size() - 1 - i)); var m := Vector3.ZERO
			for j in range(i - w, i + w + 1): m += q[j]
			neu[i] = m / float(2 * w + 1)
		q = neu
	return q
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "mittel")); g.settings.render_scale = float(a.get("skala", "1.0")); g.state = g.new_state(); g.state.hour = float(a.get("uhr", "15.5")); g.state.weather = "klar"
	load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var bild := a.has("bild"); root.disable_3d = true
	netz = load("res://scripts/life/netz.gd").new(); netz.laden(); welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(Array(str(a.get("teile", "ground,buildings,landmarks,props")).split(","))); netz.boden = welt.sys.ground; load("res://scripts/bike/strassenblick.gd").quelle = netz      # im Spiel kommt das Netz vom Verkehr
	var li: PackedVector3Array = netz.linie(netz.route(Orte[a.strecke][0], Orte[a.strecke][1]), 2.0, 1.0); li = li.slice(int(float(a.get("ab", "0")))); if a.has("rund"): li = _rund(li, int(float(a.rund)))
	var f = Hand.new() if a.has("alte_hand") else Neu.new(); f.tempo = float(a.get("tempo", "44")); f.kurvenlust = float(a.get("lust", "4.6")); f.linie(li)
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); var c: Dictionary = g.stock_config(str(a.get("moped", "s51"))); b.setup(c); b.assist = float(g.settings.get("assist", .6)); b.motor.auto = true; g.player = b
	var s0 := f.start(); var r := f.richtung(); var ck := Camera3D.new(); if not bild: root.add_child(ck); ck.current = true; ck.global_position = Vector3(s0.x, li[0].y + 6, s0.y)
	else: kam = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(kam); kam.follow(b)
	b.freeze = true; b.global_position = Vector3(s0.x, li[0].y + 1.0, s0.y); for i in 40: await physics_frame
	b.freeze = false; var hit: Dictionary = geo.ray_ground(root.get_world_3d(), s0.x, s0.y); b.teleport(Vector3(s0.x, (hit.position.y if hit else li[0].y) + .05, s0.y), atan2(-r.x, -r.y)); for i in 40: await physics_frame
	if bild: var cl := CanvasLayer.new(); cl.layer = 50; root.add_child(cl); var t := Tasten.new(); t.film = self; t.set_anchors_preset(Control.PRESET_FULL_RECT); cl.add_child(t); process_frame.connect(t.queue_redraw)
	var von := float(a.get("von", "0")); var bis := float(a.get("bis", "400")); var n := 0; var auf := false; var ende_t := 0.0
	while not f.fertig and f.zeit < bis:
		if bild and not auf and f.zeit >= von - .5: auf = true; root.disable_3d = false; print("auf"); (load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR; root.scaling_3d_scale = float(a.get("skala", "1.0")); RenderingServer.frame_post_draw.connect(_knips); _t0 = Time.get_ticks_msec(); print("BILD AB t=%.2f " % f.zeit); print("BILD AB takt %d" % Engine.get_frames_drawn()); set_meta("ab", Engine.get_frames_drawn())
		f.druecken(f.tick(1.0 / 60.0, b)); if not bild: ck.global_position = b.global_position + Vector3(0, 5, 0)
		await physics_frame; n += 1
		if n % int(a.get("zeile", "60")) == 0 and not bild: print("%4.0f s (%6.0f,%6.0f) %3.0f km/h Lage %4.0f  neben %5.2f  Taste %2d  gedrueckt %d %s" % [f.zeit, b.global_position.x, b.global_position.z, b._v.length() * 3.6, rad_to_deg(b.st.lean), f.werte[-1], f._h, f.druecke, "STURZ" if b.st.crashed else ""])
		if b.st.crashed: ende_t += 1.0 / 60.0; if ende_t > 2.0: print("STURZ ", b.crash.reason); break
	f.loslassen(); print("%s: %.0f m, %.0f s, Mittel %.2f m, hoechstens %.2f m bei %s, %.1f Lenk-Tasten je 100 m, Bilder %d" % [a.strecke, f.weg, f.zeit, f.mittel(), f.groesste, f.wo.round(), f.druecke / maxf(f.weg, 1) * 100.0, Engine.get_frames_drawn()]); quit()
