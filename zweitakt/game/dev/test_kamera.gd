extends SceneTree
## Kamera-Pruefstand ohne Grafik: echtes Moped, echte Strassen. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_kamera.gd -- [--nur=ruck,wheelie,eingabe,orte,enge] [--rig=/pfad/camera_rig.gd] [--n=200] [--spur]
## ruck: Spruenge je Bild auf einer Runde (Anfahren, Kurven, Bremsen) · wheelie: Kupplungs-Wheelie in jeder Ansicht, was ist im Bild · eingabe: Tasten, Pad, Maus, Menue-Werte
## orte: zufaellige Stellen der Stadt, steckt die Kamera in Boden, Haus, Hecke, Auto? · enge: dicht an Hauswaenden      Rueckgabewert = Zahl der Fehler
const MODI := ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]
const SEITEN := 1.7778
const STRASSE := [-95.5, 625.0, -166.76]       ## gerade, frei, fast eben
var args := {}; var fails := 0; var checks := 0; var G: Node; var ev: Node; var geo: Node; var w: Node3D; var b: RigidBody3D; var rig: Node; var alt := {}

func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	G = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); load("res://scripts/core/input_setup.gd").setup(); alt = G.settings.duplicate(true); G.settings = G.default_settings(); G.state = G.new_state(); G.in_menu = false
	var nur: Array = Array(str(args.get("nur", "ruck,wheelie,eingabe,orte,enge")).split(","))
	w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(args.sys).split(",")) if args.has("sys") else ["ground", "buildings", "nature", "props"] if "orte" in nur or "enge" in nur else ["ground"])
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(G.stock_config("s51")); G.player = b
	var sk: GDScript = load(str(args.get("rig", "res://scripts/camera/camera_rig.gd"))); if sk == null or not sk.can_instantiate(): print("FEHLER Kamera-Skript laesst sich nicht laden"); quit(1); return
	rig = sk.new(); root.add_child(rig); rig.follow(b)
	for n: String in nur: print("\n== ", n); var t := Time.get_ticks_msec(); await call("t_" + n); print("   (%.1f s)" % ((Time.get_ticks_msec() - t) * .001))
	G.settings = alt; G.save_settings(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))

# ------------------------------------------------------------------ Helfer
func stelle(x: float, z: float, grad: float, v := 0.0) -> void:
	if b.st.crashed: b.reset_upright(); await bilder(5)
	var gr: Node = w.sys.ground; var p := Vector3(x, geo.height(x, z), z); gr.ensure_collision(p, 90.0); p.y = gr.ground_y(p.x, p.z, p.y) + .05; b.teleport(p, deg_to_rad(grad)); b.drive = {gas = 0.0}
	for i in 4: await physics_frame
	if v > 0.0: b.add_impulse(-Basis(Vector3.UP, deg_to_rad(grad)).z * v)
func bilder(n: int) -> void: for i in n: await process_frame
func lage() -> Transform3D: return b.get_global_transform_interpolated()
## Wo liegt ein Weltpunkt im Bild? x, y = -1..1 (Rand), z = Abstand nach vorn (negativ = hinter der Kamera)
func im_bild(p: Vector3) -> Vector3:
	var c: Camera3D = rig.cam; var q := c.global_transform.affine_inverse() * p; var h := tan(deg_to_rad(c.fov) * .5); return Vector3(q.x / (maxf(-q.z, .001) * h * SEITEN), q.y / (maxf(-q.z, .001) * h), -q.z)
func drin(p: Vector3, rand := 1.0) -> bool: var q := im_bild(p); return q.z > 0.0 and absf(q.x) <= rand and absf(q.y) <= rand
func rad_v() -> Vector3: return lage() * (Vector3(0, .31, -.62))
func rad_h() -> Vector3: return lage() * (Vector3(0, .31, .62))
func kopf() -> Vector3: return lage() * Vector3(0, 1.55, .32)
## Abstand der Kamera zu Koerper und Kopf von Fahrer (und Mitfahrerin) als Kapseln
func koerper_abstand() -> float:
	var x := lage(); var c: Vector3 = rig.cam.global_position; var d := 9.0; var l := [[Vector3(0, .78, .36), Vector3(0, 1.30, .22), .20], [Vector3(0, 1.30, .22), Vector3(0, 1.52, .18), .15]]
	if b.has_passenger: l.append([Vector3(0, .80, .68), Vector3(0, 1.36, .58), .20]); l.append([Vector3(0, 1.36, .58), Vector3(0, 1.58, .54), .15])
	for k: Array in l: d = minf(d, Geometry3D.get_closest_point_to_segment(c, x * (k[0] as Vector3), x * (k[1] as Vector3)).distance_to(c) - float(k[2]))
	return d

## Misst Spruenge: Aenderung der Bewegung von Bild zu Bild (gleichmaessige Fahrt = 0)
class Ruck:
	var p := []; var q := []; var o := []; var max_p := 0.0; var max_r := 0.0; var pm := 0.0; var wo_p := 0; var wo_r := 0; var alle_p := []; var alle_r := []
	func neu() -> void: p.clear(); q.clear(); o.clear()
	func dazu(c: Transform3D, moped: Vector3, i: int) -> void:
		p.append(c.origin); q.append(Quaternion(c.basis.orthonormalized())); o.append(moped)
		if p.size() > 3: p.pop_front(); q.pop_front(); o.pop_front()
		if p.size() < 3: return
		var dp: float = ((p[2] - p[1]) - (p[1] - p[0])).length(); var r := rad_to_deg(((q[2] * q[1].inverse()) * (q[1] * q[0].inverse()).inverse()).get_angle()); if r > 180.0: r = 360.0 - r
		pm = maxf(pm, ((o[2] - o[1]) - (o[1] - o[0])).length())
		alle_p.append(dp); alle_r.append(r)
		if dp > max_p: max_p = dp; wo_p = i
		if r > max_r: max_r = r; wo_r = i
	func text() -> String: alle_p.sort(); alle_r.sort(); var n := alle_p.size(); return "Ort max %.1f cm (Bild %d, 99%% %.1f, Moped selbst %.1f), Drehung max %.2f° (Bild %d, 99%% %.2f)" % [max_p * 100, wo_p, alle_p[int(n * .99)] * 100 if n else 0.0, pm * 100, max_r, wo_r, alle_r[int(n * .99)] if n else 0.0]

# ------------------------------------------------------------------ Fahren ohne Schnitt
## Runde: anfahren, Kurven links/rechts, Vollbremsung, wieder los. Sekunden -> Eingabe
const RUNDE := [[2.0, {gas = 1.0}], [3.4, {gas = .8, lenk = .55}], [4.8, {gas = .8, lenk = -.7}], [5.6, {gas = 1.0}], [6.6, {gas = 0.0, bremse = 1.0, vorn = .6}], [7.6, {gas = 1.0, lenk = .3}], [8.4, {gas = 1.0}]]
func t_ruck() -> void:
	for wackel: float in [0.0, .7]:
		G.settings.shake = wackel
		for m: String in MODI:
			for v0: float in [9.0, 9.2, 8.8]:                                     # die Runde endet auf der Wiese: rutscht er dort weg, noch einmal mit etwas anderem Tempo
				await stelle(STRASSE[0], STRASSE[1], STRASSE[2], v0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); await bilder(4); var r := Ruck.new(); var raus := 0; var n := 0; var nah := 9.0; var sp := []
				for i in int(8.4 * fps()):
					var t := i / fps(); for a: Array in RUNDE: if t < a[0]: b.drive = a[1]; break
					var k: Variant = rig._k.get("t", 9.0); await process_frame
					if m == "kino" and float(rig._k.get("t", 9.0)) < float(k): r.neu(); continue
					if b.st.crashed: print("     Sturz bei Bild ", i); break
					r.dazu(rig.cam.global_transform, lage().origin, i); n += 1; nah = minf(nah, koerper_abstand())
					if not (drin(rad_h()) and drin(kopf())): raus += 1; if args.has("spur") and raus == 1: print("     raus ab ", _zustand(i))
					if args.has("spur"): sp.append(_zustand(i))
				if b.st.crashed and v0 != 8.8: continue
				var grenze := 1.0 if wackel == 0.0 else 1.35; var innen := m in ["helm", "lenker"]
				ok("%s, Wackeln %.1f" % [m, wackel], r.max_p <= .03 * grenze and r.max_r <= .6 * grenze and (innen or raus == 0), r.text() + ("" if innen else ", nicht ganz im Bild %d/%d, Abstand zum Koerper min %.2f m" % [raus, n, nah]))
				if args.has("spur"): for z: int in ([r.wo_p] if r.max_p > .03 * grenze else []) + ([r.wo_r] if r.max_r > .6 * grenze else []): for q in range(maxi(z - 3, 0), mini(z + 3, sp.size())): print("       ", sp[q])
				break
	G.settings.shake = .7
func fps() -> float:
	for a in OS.get_cmdline_args(): if a.is_valid_int() and int(a) >= 24: return float(a)
	return 60.0

func _zustand(i: int) -> String:
	var x := lage(); return "%d t=%.2f v=%.1f yaw=%.3f wand=%.3f heb=%.3f hoch=%.2f seite=%.3f eng=%.2f zug=%.2f y=%.3f roll=%.3f trauma=%.3f luft=%s boden=%s platz=%s Lage=%s Blick=%s Moped lean %.2f pitch %.2f Hinterrad %s Kopf %s" % [i, i / fps(), b.st.speed, rig._yaw, rig._wand, rig._heb, rig._hoch, rig._seit_w, rig._eng, rig._zug, rig._y - x.origin.y, rig._roll, rig._trauma, b.st.airborne, b.st.surface_r, rig._platz, (rig.cam.global_position - x.origin).snapped(Vector3.ONE * .001), (rig.cam.global_basis.get_euler() * 57.3).snapped(Vector3.ONE * .01), b.st.lean, b.st.pitch, im_bild(rad_h()).snapped(Vector3.ONE * .01), im_bild(kopf()).snapped(Vector3.ONE * .01)]

# ------------------------------------------------------------------ Wheelie
func t_wheelie() -> void:
	for sozius in [false, true]:
		for m: String in MODI:
			b.set_passenger(sozius); await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); await bilder(3); var r := Ruck.new(); var o := {vorn = 0, hinten = 0, kopf = 0, n = 0, wn = 0, pit = 0.0, nah = 9.0, fov = [999.0, 0.0], y = [], frei = 0, rad = []}
			for i in int(5.0 * fps()):
				var t := i / fps(); b.drive = {gas = 1.0, kupplung = 1.0 if t < .4 else 0.0, hinten = 1.0 if t > .3 and t < .9 or t >= .9 and float(b.st.pitch) < .62 else 0.0}
				if t > 3.4: b.drive = {gas = 0.0, bremse = .4}
				var k: Variant = rig._k.get("t", 9.0); await process_frame
				if m == "kino" and float(rig._k.get("t", 9.0)) < float(k): r.neu(); continue
				if b.st.crashed: print("     Sturz bei ", t); break
				r.dazu(rig.cam.global_transform, lage().origin, i); o.n += 1; o.nah = minf(o.nah, koerper_abstand()); o.pit = maxf(o.pit, b.st.pitch)
				if b.st.wheelie and float(b.st.pitch) > .3:
					o.wn += 1; o.vorn += int(drin(rad_v())); o.hinten += int(drin(rad_h())); o.kopf += int(drin(kopf())); o.fov = [minf(o.fov[0], rig.cam.fov), maxf(o.fov[1], rig.cam.fov)]; o.frei += int(_rad_frei())
				if args.has("spur") and i % 6 == 0: print("     %.1f s  Winkel %2.0f°  Kamera %s fov %.0f  Vorderrad %s Hinterrad %s" % [t, rad_to_deg(b.st.pitch), (lage().affine_inverse() * rig.cam.global_position).snapped(Vector3.ONE * .01), rig.cam.fov, im_bild(rad_v()).snapped(Vector3.ONE * .01), im_bild(rad_h()).snapped(Vector3.ONE * .01)])
			var innen := m in ["helm", "lenker"]; var gut: bool = o.wn > 20 and (innen or o.vorn == o.wn and o.hinten == o.wn and o.kopf == o.wn and o.nah > .15)
			ok("%s%s" % [m, " mit Leonie" if sozius else ""], gut and r.max_p <= .03 and r.max_r <= .6, "%d Bilder Wheelie bis %.0f°: Vorderrad %d, nicht vom Fahrer verdeckt %d, Hinterrad %d, Kopf %d im Bild; Koerperabstand %.2f m; fov %.0f-%.0f; %s" % [o.wn, rad_to_deg(o.pit), o.vorn, o.frei, o.hinten, o.kopf, o.nah, o.fov[0], o.fov[1], r.text()])
	b.set_passenger(false)
## Sieht man das Vorderrad am Koerper vorbei?
func _rad_frei() -> bool:
	var x := lage(); var c: Vector3 = rig.cam.global_position; var z := rad_v(); var a := x * Vector3(0, .70, .36); var k := x * Vector3(0, 1.55, .20); var s := Geometry3D.get_closest_points_between_segments(c, z, a, k); return s[0].distance_to(s[1]) > .20

# ------------------------------------------------------------------ Bilder (nur mit Grafik, ueber tools/run.sh)
## Ein Kupplungs-Wheelie je Ansicht, vier Zeitpunkte. --m=tief,seite --out=/pfad/ --stunde=15 --sozius --ruhig --zurueck --ort=x,z,grad
##   tools/run.sh 960x540 --fixed-fps 60 --script res://dev/test_kamera.gd -- --nur=bilder --sys=sky,ground,fx,nature,props,buildings --out=/pfad/
func t_bilder() -> void:
	var o := Array(str(args.get("ort", "%f,%f,%f" % STRASSE)).split(",")).map(func(v: String) -> float: return float(v)); w.sys.sky.uhr_an(false); ev.time_changed.emit(float(args.get("stunde", 15))); ev.weather_changed.emit("klar"); w.sys.sky.sofort(); G.settings.ruhiger_horizont = args.has("ruhig"); b.set_passenger(args.has("sozius"))
	for sy: Node in w.sys.values(): if sy.has_method("stream"): sy.stream(Vector3(o[0], geo.height(o[0], o[1]), o[1]))
	for m: String in str(args.get("m", ",".join(MODI))).split(","):
		await stelle(o[0], o[1], o[2], 3.0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); rig.cam.make_current(); G.camera = rig.cam;
		if args.has("zurueck"): taste(KEY_V, true)
		root.disable_3d = true; var halt := [.30, .95, 2.60, 99.0]; var war := false; var k := 0; var i := 0; var unten := -1
		while k < 4 and i < int(7.0 * fps()):
			var t := i / fps(); b.drive = {gas = 1.0, kupplung = 1.0 if t < .4 else 0.0, hinten = 1.0 if t > .3 and t < .9 or t >= .9 and float(b.st.pitch) < .62 else 0.0}
			if t > 2.7: b.drive = {gas = 0.0, bremse = .25}
			if b.st.wheelie: war = true
			if war and t > 2.7 and unten < 0 and b.st.contact_f: unten = i; halt[3] = t + 5.0 / fps()
			if unten < 0 and t > 2.7 and float(b.st.pitch) < .22 or t > halt[k] - 4.0 / fps(): root.disable_3d = false
			await process_frame; i += 1
			if t >= halt[k]: await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s%s_%d.png" % [args.out, m, k]); print("%d ms  %s_%d  %.2f s  Winkel %.0f°  v %.1f  fov %.0f  Kipppunkt %.0f°" % [Time.get_ticks_msec(), m, k, t, rad_to_deg(b.st.pitch), b.st.speed, rig.cam.fov, rad_to_deg(b.pitch_bal)]); k += 1; root.disable_3d = true
	root.disable_3d = false; b.set_passenger(false); if args.has("zurueck"): taste(KEY_V, false)

# ------------------------------------------------------------------ Eingaben
func taste(k: Key, an: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e)
func knopf(k: JoyButton, an: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = an; Input.parse_input_event(e)
func sek(s: float) -> void: await bilder(int(s * fps()))
func vorne() -> float: return -(rig.cam.global_basis.z as Vector3).dot(-lage().basis.z)      # +1 = schaut nach vorn, -1 = nach hinten
func t_eingabe() -> void:
	G.settings.shake = 0.0; await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 8.0); b.drive = {gas = .5}; rig.waehle("verfolger"); await sek(.6)
	for i in 7: taste((KEY_F1 + i) as Key, true); await process_frame; taste((KEY_F1 + i) as Key, false); await sek(.1); ok("F%d = %s" % [i + 1, MODI[i]], rig.mode == MODI[i] and G.settings.camera == MODI[i], rig.mode)
	await sek(.4)
	for g in ["Tastatur V", "Pad R3"]:
		G.settings.kamera_ansichten = MODI.duplicate(); rig.waehle("verfolger"); await sek(.5); var folge := []
		for i in 7:
			if g[0] == "T": taste(KEY_V, true); await sek(.1); taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true); await sek(.1); knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.45); folge.append(rig.mode)
		ok("%s: Runde durch alle sieben" % g, folge == ["nah", "tief", "seite", "lenker", "helm", "kino", "verfolger"], str(folge))
		G.settings.kamera_ansichten = ["nah", "seite", "helm"]; rig.waehle("nah"); await sek(.4); folge = []
		for i in 3:
			if g[0] == "T": taste(KEY_V, true); await sek(.1); taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true); await sek(.1); knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.45); folge.append(rig.mode)
		ok("%s: nur gewaehlte Ansichten" % g, folge == ["seite", "helm", "nah"], str(folge)); G.settings.kamera_ansichten = MODI.duplicate()
		for m: String in MODI.slice(0, 6):
			rig.waehle(m); await sek(.5); var v0 := vorne()
			if g[0] == "T": taste(KEY_V, true)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true)
			await sek(.9); var v1 := vorne(); var inn: bool = m in ["helm", "lenker"] or drin(rad_v()) and drin(rad_h())
			if g[0] == "T": taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.9); ok("%s halten in %s: Blick zurueck und wieder vor" % [g, m], v1 < -.55 and rig.mode == m and absf(vorne() - v0) < .12 and inn, "%.2f -> %.2f -> %.2f" % [v0, v1, vorne()])
	# Uebergaenge: weich, hoechstens .35 s
	for p: Array in [["verfolger", "nah"], ["nah", "tief"], ["tief", "seite"], ["seite", "verfolger"], ["verfolger", "seite"], ["seite", "kino"]]:
		rig._seit = -1.0; rig.waehle(p[0]); await sek(.8); var o0: Vector3 = lage().affine_inverse() * rig.cam.global_position; rig.waehle(p[1]); var spr := 0.0; var nah := 9.0; var raus := 0; var weg := 0.0; var n := 0; var z := 0
		for i in int(.5 * fps()): await process_frame; var o1: Vector3 = lage().affine_inverse() * rig.cam.global_position; spr = maxf(spr, o1.distance_to(o0)); weg += o1.distance_to(o0); if o1.distance_to(o0) > .02: z = i; o0 = o1; nah = minf(nah, koerper_abstand()); n += 1; raus += int(not drin(lage() * Vector3(0, .8, 0)))
		ok("%s -> %s weich" % p, spr < maxf(.10, weg * 3.4 / (.32 * fps())) and nah > .1 and raus == 0, "groesster Schritt %.2f m von %.1f m, fertig nach %.2f s, Koerperabstand %.2f m" % [spr, weg, (z + 1) / fps(), nah])
	# Maus und rechter Stick
	for m: String in ["verfolger", "nah", "tief", "seite", "lenker", "helm"]:
		rig.waehle(m); await sek(.6); var a0: Basis = rig.cam.global_basis; var e := InputEventMouseMotion.new(); e.relative = Vector2(160, 0); e.button_mask = MOUSE_BUTTON_MASK_RIGHT; Input.parse_input_event(e); await sek(.15); var d := rad_to_deg(Quaternion(a0.orthonormalized()).angle_to(Quaternion(rig.cam.global_basis.orthonormalized()))); await sek(3.2); var z2 := rad_to_deg(Quaternion(a0.orthonormalized()).angle_to(Quaternion(rig.cam.global_basis.orthonormalized())))
		ok("Maus schaut um in %s und kommt zurueck" % m, d > 15.0 and z2 < 8.0, "%.0f° -> %.0f°" % [d, z2])
	var j := InputEventJoypadMotion.new(); j.axis = JOY_AXIS_RIGHT_X; j.axis_value = 1.0; rig.waehle("verfolger"); await sek(.5); var a1: Basis = rig.cam.global_basis; Input.parse_input_event(j); await sek(.4); j = j.duplicate(); j.axis_value = 0.0; Input.parse_input_event(j); var d2 := rad_to_deg(Quaternion(a1.orthonormalized()).angle_to(Quaternion(rig.cam.global_basis.orthonormalized()))); ok("Rechter Stick schaut um", d2 > 20.0, "%.0f°" % d2)
	await _stunt(); G.settings.shake = .7
## Stuntkamera: geht nach 1 s Wheelie selbst zur Seite/ans Hinterrad und danach zurueck
func _stunt() -> void:
	G.settings.stuntkamera = true; rig.waehle("verfolger"); await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); var an := -1.0; var zurueck := -1.0; var oben := -1.0; var runter := -1.0
	for i in int(6.5 * fps()):
		var t := i / fps(); b.drive = {gas = 1.0, kupplung = 1.0 if t < .4 else 0.0, hinten = 1.0 if t > .3 and float(b.st.pitch) < .62 else 0.0}
		if t > 3.2: b.drive = {gas = 0.0, bremse = .3}
		await process_frame
		if b.st.wheelie and oben < 0.0: oben = t
		if oben > 0.0 and t > 3.2 and not b.st.wheelie and runter < 0.0: runter = t
		if rig.mode in ["seite", "tief"] and an < 0.0: an = t
		if an > 0.0 and rig.mode == "verfolger" and zurueck < 0.0: zurueck = t
	ok("Stuntkamera", an - oben > .9 and an - oben < 1.6 and zurueck > runter and zurueck - runter < 1.2 and G.settings.camera == "verfolger", "Wheelie ab %.1f s, Schnitt %.1f s, unten %.1f s, zurueck %.1f s" % [oben, an, runter, zurueck])
	# Eigene Wahl waehrend der Stuntkamera gilt bis zum Ende dieses Wheelies; mittendrin abgeschaltet kommt die eigene Ansicht zurueck
	for fall in ["wahl", "aus"]:
		G.settings.stuntkamera = true; rig.waehle("verfolger"); await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); var vor := ""; var danach := {}; var s := 0.0; var bis := 0.0
		for i in int(6.0 * fps()):
			var t := i / fps(); b.drive = {gas = 1.0, kupplung = 1.0 if t < .4 else 0.0, hinten = 1.0 if t > .3 and float(b.st.pitch) < .62 else 0.0}
			await process_frame
			if vor == "" and rig.mode in ["seite", "tief"]:
				vor = rig.mode; s = t
				if fall == "wahl": rig.waehle("nah")
				else: G.settings.stuntkamera = false; await process_frame
			if vor != "" and b.st.wheelie: danach[rig.mode] = true; bis = t
			elif vor != "": break
		var soll := "nah" if fall == "wahl" else "verfolger"
		ok("Stuntkamera: " + ("eigene Wahl gilt" if fall == "wahl" else "mitten im Wheelie abgeschaltet"), vor != "" and danach.keys() == [soll] and bis - s > .5, "%s -> %s, %.1f s lang" % [vor, danach.keys(), bis - s])
	rig.waehle("verfolger"); G.settings.stuntkamera = false

# ------------------------------------------------------------------ Orte
var _buesche := []
## Hecken und Buesche um p: [Umkehrlage, Kasten]
func buesche(p: Vector3) -> Array:
	var n: Node = w.sys.get("nature"); var l := []; if n == null or n._nah.is_empty(): return l
	for z in range(int((p.z - 14 + 2048) / 32), int((p.z + 14 + 2048) / 32) + 1): for x in range(int((p.x - 14 + 1536) / 32), int((p.x + 14 + 1536) / 32) + 1):
		var c := z * 96 + x; for e in range(n._start[c], n._start[c + 1]):
			var a: int = n._idx[e * 4 + 1]; var na: String = n._arten[a].name; if not (na.begins_with("hecke") or na.begins_with("busch")): continue
			for i in range(n._idx[e * 4 + 2], n._idx[e * 4 + 2] + n._idx[e * 4 + 3]):
				var o := i * 16; var f: PackedFloat32Array = n._nah; if Vector2(f[o + 3] - p.x, f[o + 11] - p.z).length() > 12.0: continue
				l.append([Transform3D(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10]), Vector3(f[o + 3], f[o + 7], f[o + 11])).affine_inverse(), (n._netz[a][0] as Mesh).get_aabb(), na])
	return l
func im_busch(l: Array, p: Vector3) -> String:
	for q: Array in l: var k: AABB = q[1]; if AABB(k.position + k.size * .1, k.size * .8).has_point(q[0] * p): return q[2]
	return ""
## Mit dem Ruecken zur Hauswand, seitlich dicht daran, mitten in der engen Gasse: nie im Koerper, nie in der Wand
func t_enge() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 3; G.settings.shake = 0.0; var raum := b.get_world_3d().direct_space_state; var kq := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .07; kq.shape = ku; kq.collision_mask = 1 | 2 | 8; kq.exclude = [b.get_rid()]; var st := {}; for m: String in MODI: st[m] = {n = 0, fest = 0, nah = 9.0, koerper = 0, raus = 0, zu = 0, wo = []}
	var n := 0; var versuch := 0
	while n < int(args.get("n", "60")) and versuch < 4000:
		versuch += 1; var h: Dictionary = geo.buildings[r.randi() % geo.buildings.size()]; var u: Array = h.p; if u.size() < 4: continue
		var i := r.randi() % (u.size() - 1); var a := Vector2(u[i][0], u[i][1]); var c := Vector2(u[i + 1][0], u[i + 1][1]); if a.distance_to(c) < 5.0: continue
		var d := (c - a).normalized(); var aus := Vector2(-d.y, d.x); var mi := (a + c) * .5; var innen := Vector2(h.c[0], h.c[1]); if aus.dot(mi - innen) < 0.0: aus = -aus
		var art: int = n % 3; var q: Vector2 = mi + aus * float([1.25, .8, 1.25][art]); if absf(q.x) > 1400 or absf(q.y) > 1900: continue
		var blick: Vector2 = [aus, d, (aus + d).normalized()][art]; await stelle(q.x, q.y, rad_to_deg(atan2(-blick.x, -blick.y))); for sy: Node in w.sys.values(): if sy.has_method("stream"): sy.stream(b.global_position)
		for k in 6: await physics_frame
		kq.transform = Transform3D(Basis(), lage() * Vector3(0, 1.0, 0)); ku.radius = .45; var belegt := not raum.intersect_shape(kq, 1).is_empty(); ku.radius = .07; if belegt or b.st.crashed or absf(b.st.lean) > .3: continue
		n += 1
		for m: String in MODI:
			rig.mode = m; rig.schnitt(); await bilder(12); var s: Dictionary = st[m]; s.n += 1; var f := []; kq.transform = Transform3D(Basis(), rig.cam.global_position); if not raum.intersect_shape(kq, 1).is_empty(): s.fest += 1; f.append("fest")
			if not m in ["helm", "lenker"]:
				var ab := koerper_abstand(); s.nah = minf(s.nah, ab); if ab < .12: s.koerper += 1; f.append("im Koerper %.2f" % ab)
				if not (drin(lage() * Vector3(0, 1.35, .2)) and drin(lage() * Vector3(0, .6, 0))): s.raus += 1; f.append("raus")
			if not f.is_empty(): s.wo.append("%s Art %d %s %s" % [q.snapped(Vector2.ONE), art, f, _zustand(0) if args.has("spur") else ""])
	for m: String in MODI: var s: Dictionary = st[m]; ok("%s an %d Hauswaenden" % [m, s.n], s.fest + s.koerper + s.raus == 0, "in der Wand %d, im Fahrer %d (kleinster Abstand %.2f m), nicht ganz im Bild %d" % [s.fest, s.koerper, s.nah, s.raus]); for t: String in s.wo.slice(0, 4): print("       ", t)
	G.settings.shake = .7
func t_orte() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 11; var orte := []; var rs: Array = geo.map.roads; G.settings.shake = 0.0
	while orte.size() < int(args.get("n", "200")):
		var q: Dictionary = rs[r.randi() % rs.size()]; if q.k in ["motorway", "motorway_link", "steps", "footway"] or q.get("t", 0) or q.p.size() < 2: continue
		var i: int = r.randi() % (q.p.size() - 1); var a: Vector2 = geo.node_pos(q.p[i]); var c: Vector2 = geo.node_pos(q.p[i + 1]); if a.distance_to(c) < 3.0: continue
		var m := a.lerp(c, r.randf_range(.2, .8)); if absf(m.x) > 1450 or absf(m.y) > 1950: continue
		var d := (c - a).normalized(); m += Vector2(-d.y, d.x) * r.randf_range(.3, maxf(.5, float(q.get("w", 5)) * .42)); orte.append([m, rad_to_deg(atan2(-d.x, -d.y)) + r.randf_range(-12, 12), q.get("n", q.k)])
	var st := {}; var raum := b.get_world_3d().direct_space_state; var kq := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .07; kq.shape = ku; kq.collision_mask = 1 | 2 | 8; kq.exclude = [b.get_rid()]
	for m: String in MODI: st[m] = {n = 0, fest = 0, boden = 0, busch = 0, raus = 0, zu = 0, wo = []}
	for o: Array in orte:
		var p2: Vector2 = o[0]; await stelle(p2.x, p2.y, o[1], 0.0); w.sys.buildings.position = w.sys.buildings.position; for n: Node in w.sys.values(): if n.has_method("stream"): n.stream(b.global_position)
		for i in 5: await physics_frame
		if w.sys.has("props"): for i in 12: w.sys.props._physik_zellen(99); 
		await physics_frame; b.add_impulse(-b.global_basis.z * 4.0); b.drive = {gas = .3}; var bu := buesche(b.global_position)
		for m: String in MODI:
			rig.mode = m; rig.schnitt(); await bilder(14 if m == "seite" else 7); if b.st.crashed: break
			var s: Dictionary = st[m]; var c: Vector3 = rig.cam.global_position; s.n += 1; var f := []
			kq.transform = Transform3D(Basis(), c); if not raum.intersect_shape(kq, 1).is_empty(): s.fest += 1; f.append("fest")
			var g := PhysicsRayQueryParameters3D.create(c + Vector3.UP * .05, c - Vector3.UP * 40.0, 1); var bo := raum.intersect_ray(g); if bo.is_empty() or c.y - bo.position.y < .07: s.boden += 1; f.append("boden %s" % ("leer" if bo.is_empty() else "%.2f" % (c.y - bo.position.y)))
			var h := im_busch(bu, c); if h != "" and im_busch(bu, kopf()) == "" and im_busch(bu, lage() * Vector3(0, 1.1, -.2)) == "": s.busch += 1; f.append(h)
			if not m in ["helm", "lenker"]:
				if not (drin(lage() * Vector3(0, 1.3, .2)) and drin(rad_h()) and (drin(rad_v()) or m in ["verfolger", "nah"])): s.raus += 1; f.append("raus " + _zustand(0) if args.has("spur") else "raus")
				var ra := PhysicsRayQueryParameters3D.create(lage() * Vector3(0, 1.0, .1), c, 1 | 2 | 8, [b.get_rid()]); if not raum.intersect_ray(ra).is_empty(): s.zu += 1; f.append("verdeckt")
			if not f.is_empty(): s.wo.append("%s %s %s" % [p2.snapped(Vector2.ONE), o[2], f])
	for m: String in MODI: var s: Dictionary = st[m]; ok("%s an %d Orten" % [m, s.n], s.fest + s.boden + s.busch + s.zu + s.raus == 0, "steckt in Mauer/Haus/Auto %d, im Boden %d, in Hecke/Busch %d, Moped verdeckt %d, nicht ganz im Bild %d" % [s.fest, s.boden, s.busch, s.zu, s.raus]); for t: String in s.wo.slice(0, 6): print("       ", t)
	G.settings.shake = .7
