extends SceneTree
## Kratzen ueber 90 Grad auf der echten Strasse an einer bestimmten Stelle (nur Boden, ohne Bild): erst das Bodenprofil, dann Anlaeufe aus verschiedenen Abstaenden, damit das Heck ueberall einmal aufsetzt.
##   godot --headless --fixed-fps 60 --script res://dev/kratz_stadt.gd -- --x=111.4 --z=498.5 --dx=.84 --dz=.545 [--weg=60,55,50] [--laut] [--profil]
const TEILE := ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"]
var a := {}; var b: RigidBody3D
func _initialize() -> void: _lauf.call_deferred()
func _strahl(x: float, z: float, y := 60.0) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, y, z), Vector3(x, y - 200.0, z), 1 | 2); return root.world_3d.direct_space_state.intersect_ray(q)
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g := root.get_node("Game"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state = g.new_state(); g.state.weather = "klar"; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	var welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground"])
	var p := Vector2(float(a.get("x", "111.4")), float(a.get("z", "498.5"))); var r := Vector2(float(a.get("dx", ".84")), float(a.get("dz", ".545"))).normalized()
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); var c: Dictionary = g.stock_config(str(a.get("moped", "s51")))
	if not a.has("moped"): for x: String in TEILE: c.parts[g.part(x).slot] = x
	b.setup(c); b.assist = .6; b.motor.auto = true; g.player = b
	b.freeze = true; b.global_position = Vector3(p.x, 40, p.y); for i in 40: await physics_frame
	welt.sys.ground.ensure_collision(Vector3(p.x, 31, p.y), 90.0); for i in 10: await physics_frame
	if a.has("profil"):
		var o := ""; for i in range(-40, 80): var q := p + r * i * .1; var h := _strahl(q.x, q.y); if not h.is_empty(): o += "%.1f:%.3f/%.2f/%s " % [i * .1, h.position.y, h.normal.y, str(h.collider.name).left(14)]
		print(o)
	b.freeze = false
	for w: String in str(a.get("weg", "60,50,40,35,30,25")).split(","):
		var s := p - r * float(w); var h := _strahl(s.x, s.y); b.drive = {gas = 0.0}; if b.st.crashed: b.crash.recover(b)
		b.teleport(h.position + Vector3.UP * .05, atan2(-r.x, -r.y)); for i in 40: await physics_frame
		var f: Vector3 = -b.global_basis.z; b._dv += f * 4.4; for wh in [b.wf, b.wr]: wh.w = 4.4 / wh.R
		b.motor.gear = 1; b.motor.w = 4.4 / b.wr.R * b.motor.gears[1]; var hoch := 0.0; var wo := Vector3.ZERO; var luft := 0; var gmax := 0.0; var bei := 0.0; var y_alt := 0.0; var vy := 0.0; var vb := Vector3.ZERO; var ab90 := 0
		for i in 60 * 12:
			await physics_frame; b.drive = {gas = 1.0, kupplung = 1.0 if i < 33 else 0.0}; var pi: float = rad_to_deg(b.st.pitch); gmax = maxf(gmax, pi)
			var hub: Vector3 = b._x + b._B * (b.wr.hub + b.wr.ax * b.wr.s - b.com); var bo := _strahl(hub.x, hub.z, hub.y + .3); var frei: float = hub.y - b.wr.R - (bo.position.y if not bo.is_empty() else hub.y)
			if b.scrape and pi > 88.0 and not b.st.crashed: ab90 += 1
			if ab90 > 0 and not b.st.crashed:
				var d: float = frei - b.wr.heb
				if d > hoch: hoch = d; wo = hub; bei = pi
				if b._v.y > vy: vy = b._v.y; vb = hub
				if not b.wr.contact: luft += 1
				if a.has("laut") and pi > float(a.get("ab", "94")): print("%.2f  %5.1f Grad (%.2f, %.2f) Boden %.3f vy %5.2f frei %.3f heb %.3f (soll %.3f) s %.3f Nf %5.0f cont %d nah %d stufe %.2f n %s hit %.2f koll %d scr %d stufe? %s" % [i / 60.0, pi, hub.x, hub.z, bo.position.y if bo else 0.0, b._v.y, frei, b.wr.heb, b.heck.heb(b.st.pitch), b.wr.s, b.wr.Nf, int(b.wr.contact), b.wr.nah, b.wr.stufe_t, b.wr.cn.snappedf(.01), (b.linear_velocity - b._v_set).length(), b.get_contact_count(), int(b.scrape), b.wr.stufe])
			if b.st.crashed: break
		print("Anlauf %s m: max %.0f Grad, ueber dem Heck hoechstens %.0f cm zu hoch bei (%.1f, %.1f) und %.0f Grad, steigt hoechstens mit %.2f m/s bei (%.1f, %.1f), %d Takte ohne Boden, %s" % [w, gmax, hoch * 100, wo.x, wo.z, bei, vy, vb.x, vb.z, luft, "STURZ " + b.crash.reason if b.st.crashed else "heil"])
	quit()
