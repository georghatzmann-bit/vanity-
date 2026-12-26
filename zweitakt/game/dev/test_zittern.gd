extends SceneTree
## ZITTERN UND FLIEGENDE SACHEN beim Fahren mit hoher Bildrate. Braucht ein Bild (tools/run.sh) und eine feste Bildrate:
##   tools/run.sh 320x180 --fixed-fps 144 --script res://dev/test_zittern.gd -- --nur=welt [--weg=30] [--kmh=50] [--bilder=Ordner]
##   --nur=welt      Faehrt durch den Ort und liest je Bild zurueck, wo Baeume, Buesche, Gras und Kleinkram WIRKLICH gezeichnet werden. Nichts davon darf sich je bewegen.
##                   (Bis 0.2.1 flogen sie bei jedem Nachladen fuer ein paar Bilder quer durchs Bild: Godot blendete zwischen dem alten und dem neuen Baum auf demselben Platz.)
##   --nur=vektor    Kamera steht, die Welt laedt nach: Die Bewegungsvektoren (FSR, Unschaerfe) muessen Null bleiben, sonst flimmern und verschmieren stehende Baeume.
##   --nur=zaun      Nur Bilder: an einem Zaun entlang, wie die Kamera im Spiel (--was=zaun_masche --nr=0 --abstand=4 --skala=.67 --bilder=Ordner --anzahl=12). Zeigt das Streifenmuster im Maschendraht.
##   --nur=sonne     Schatten zucken: Im Stand darf sich das Sonnenlicht 40 s lang nicht drehen, beim Fahren nur in kleinen Schritten und ohne Rueckstand (--teile=sky, geht ohne Bild).
##   --nur=luft      Kleinkram (Zaeune, Schilder) waechst am Rand der Sicht weich heran. Das geht nur, wenn jede Art spaetestens nach 12 m Fahrt neu gefuellt ist, auch schnell und mit 30 Bildern.
##                   Ohne Bild: godot --headless --path . --script res://dev/test_zittern.gd -- --nur=luft --teile=props
##   --nur=zeit      Nur messen: Rechenzeit von nature.stream und props.stream je Bild auf der Strecke (geht ohne Bild).
##   --nur=figur     Ohne Bild (godot --headless --fixed-fps 144 --path . --script res://dev/test_zittern.gd -- --nur=figur [--f=gerade,slalom,bremsen,wheelie] [--art=s51] [--schwank=12]):
##                   Moped, Fahrer, Raeder und Kamera je gezeichnetem Bild. Alles muss glatt laufen, bei 60, 75, 144, 165 und 240 Bildern gleich. Gemessen wird, was von einer glatten Kurve
##                   (45 ms links und rechts) abweicht, in Bildpunkten bei 1080 Zeilen. --schwank=ms: ohne --fixed-fps, dazu zufaellige Pausen je Bild.
var a := {}; var g: Node; var geo: Node; var welt: Node3D; var cam: Camera3D; var fehler := 0
func _initialize() -> void: _lauf.call_deferred()
func gut(ok: bool, s: String) -> void:
	print(("  ok     " if ok else "  FEHLER ") + s); if not ok: fehler += 1
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.settings.preset = str(a.get("preset", "mittel")); g.state = g.new_state(); g.state.hour = 15.5; g.state.weather = "klar"; g.in_menu = false
	var nur := str(a.get("nur", "welt,vektor")).split(",")
	if "figur" in nur: await _figur(); print("FEHLER: %d" % fehler if fehler else "ALLES GUT"); quit(1 if fehler else 0); return
	cam = Camera3D.new(); cam.far = float(a.get("sicht", "400")); cam.near = .1; cam.fov = 60; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; root.add_child(cam); cam.make_current(); _stelle(0.0)
	if a.has("alt"):                                                      # alte Fassungen aus einem Ordner zum Vergleich
		for f in DirAccess.get_files_at(a.alt):
			if not f.ends_with(".gd"): continue
			var s := GDScript.new(); s.source_code = FileAccess.get_file_as_string(str(a.alt) + "/" + f); s.take_over_path("res://scripts/world/" + f); s.reload(); _halten.append(s)
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(Array(str(a.get("teile", "nature,props")).split(",")))
	if nur[0] != "vektor" and not "sky" in str(a.get("teile", "")): var l := DirectionalLight3D.new(); l.rotation = Vector3(-.8, .6, 0); root.add_child(l); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.55, .68, .82); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.7, .75, .8); var we := WorldEnvironment.new(); we.environment = e; root.add_child(we)
	if nur[0] != "vektor":
		for i in 6: await process_frame
	if "zaun" in nur: await _zaun(); quit(); return
	if "zeit" in nur: await _rechenzeit(); quit(); return
	if "luft" in nur: await _luft()
	if "sonne" in nur: await _sonne()
	if "welt" in nur: await _welt()
	if "vektor" in nur: await _vektor()
	print("FEHLER: %d" % fehler if fehler else "ALLES GUT"); quit(1 if fehler else 0)
func _luft() -> void:
	print("== LUFT: wie weit faehrt man, bis jede Art Kleinkram wieder neu gefuellt ist? (hoechstens 12 m)")
	var p: Node3D = welt.sys.props; welt.set_process(false); var kopflos := DisplayServer.get_name() == "headless"
	for f: Array in [[50.0, 60.0], [100.0, 60.0], [100.0, 30.0], [140.0, 60.0]]:
		var c := Vector3(-150, 30, 300); p.stream(c); var gross := 0.0; var seit := {}
		for k in 420:
			if k >= 60: c += Vector3(.7, 0, .714) * (f[0] / 3.6 / f[1]) * (1.0 if k < 240 else -1.0)
			p.stream(c)
			for o in p.arten:
				if kopflos and o.tausch > 0:                                  # ohne Bild zaehlt Godot keine gezeichneten Bilder: den Tausch zwei Bilder spaeter nachstellen
					seit[o.i] = seit.get(o.i, 0) + 1
					if seit[o.i] > 2: o.tausch = 0; seit[o.i] = 0
				if k > 180 and o.r[2] - o.r[1] > 60.0: gross = maxf(gross, o.bei.distance_to(c))
			if not kopflos or k % 60 == 0: await process_frame
		gut(gross < 12.0, "%d km/h bei %d Bildern je Sekunde: hoechstens %.1f m" % [f[0], f[1], gross])
# Strecke: gerade durch ein Wohngebiet
var von := Vector2(290, 640); var nach := Vector2(120, 860)
func _stelle(weg: float) -> void:
	var r := (nach - von).normalized(); var p := von + r * weg; var h: float = geo.height(p.x, p.y); cam.look_at_from_position(Vector3(p.x, h + 2.4, p.y), Vector3(p.x + r.x * 10.0, h + 2.0, p.y + r.y * 10.0))
## Echte Orte: alles, was es in der Welt gibt, je Netzart nach Ort sortiert
var _halten := []
var _orte := {}
func _ort(x: float, z: float) -> int: return int(floorf(x * 20.0)) * 200000 + int(floorf(z * 20.0))
func _welt() -> void:
	print("== WELT: steht alles still, waehrend nachgeladen wird? (%d Bilder je Sekunde, %s km/h)" % [roundi(1.0 / maxf(root.get_process_delta_time(), 1e-4)), a.get("kmh", "50")])
	var na: Node3D = welt.sys.nature; var nb: PackedFloat32Array = na._nah; for i in nb.size() / 16: _orte[_ort(nb[i * 16 + 3], nb[i * 16 + 11])] = true
	var v := float(a.get("kmh", "50")) / 3.6; var weg := 0.0; var ziel := float(a.get("weg", "30")); var bilder := 0; var schlecht := 0; var am_meisten := 0; var gras_schlecht := 0; var gras_weit := 0.0; var ordner := str(a.get("bilder", "")); var arten := {}
	while weg < ziel:
		weg += v * root.get_process_delta_time(); _stelle(weg); await RenderingServer.frame_post_draw; bilder += 1; var c := cam.global_position; var falsch := 0
		if a.has("blind"): root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [ordner, bilder], .92); continue
		for k: String in na._mm:
			var n: MultiMeshInstance3D = na._mm[k]; if not n.visible: continue
			var m := n.multimesh; var b := RenderingServer.multimesh_get_buffer(m.get_rid()); var anz := m.visible_instance_count if m.visible_instance_count >= 0 else m.instance_count
			for i in anz: var o := i * 16; var x := b[o + 3]; var z := b[o + 11]; if not (_orte.has(_ort(x, z)) or _orte.has(_ort(x + .02, z)) or _orte.has(_ort(x, z + .02)) or _orte.has(_ort(x + .02, z + .02)) or _orte.has(_ort(x - .02, z)) or _orte.has(_ort(x, z - .02)) or _orte.has(_ort(x - .02, z - .02))): falsch += 1; arten[k] = int(arten.get(k, 0)) + 1
		var gf := 0
		for R: Dictionary in na._ringe:
			for q: MeshInstance3D in R.da.values(): var d := q.get_global_transform_interpolated().origin.distance_to(q.global_position); if d > .01: gf += 1; gras_weit = maxf(gras_weit, d)
		if falsch > 0: schlecht += 1; am_meisten = maxi(am_meisten, falsch)
		if gf > 0: gras_schlecht += 1
		if ordner != "": root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [ordner, bilder], .9)
		if a.has("laut") and (falsch or gf): print("   Bild %4d  %5.1f m  falsche Baeume %5d  falsche Graskacheln %3d (bis %.0f m daneben)" % [bilder, weg, falsch, gf, gras_weit])
	if a.has("blind"): return
	gut(schlecht == 0, "Baeume und Buesche stehen, wo sie hingehoeren: %d von %d Bildern falsch, hoechstens %d Stueck auf einmal %s" % [schlecht, bilder, am_meisten, arten.keys().slice(0, 6) if arten else ""])
	gut(gras_schlecht == 0, "Graskacheln: %d von %d Bildern falsch, bis %.0f m daneben" % [gras_schlecht, bilder, gras_weit])
func _sonne() -> void:
	var h: Node = welt.sys.sky; var l: DirectionalLight3D = h.sonne; h.uhr_an(true)
	for i in 30: await process_frame
	var weg := 0.0
	for teil: String in ["steht", "faehrt", "steht"]:
		var n := 0; var gross := 0.0; var hinter := 0.0; var alt := l.global_basis.z; var zeit := 0.0; var ab: float = h.hour
		while zeit < (40.0 if teil == "steht" else 30.0):
			await process_frame; var dt := root.get_process_delta_time(); zeit += dt
			if teil == "faehrt": weg += dt * 9.0; _stelle(weg)
			var w := rad_to_deg(alt.angle_to(l.global_basis.z)); alt = l.global_basis.z; if w > .001 and zeit > 1.5: n += 1; gross = maxf(gross, w)
		hinter = rad_to_deg(alt.angle_to(Vector3(h._s))); print("   %s %.0f s, Uhr lief %.2f h: %d Drehungen, groesste %.3f Grad, am Ende %.2f Grad hinter der Sonne" % [teil, zeit, h.hour - ab, n, gross, hinter])
		if teil == "steht": gut(n == 0 and h.hour > ab, "Schatten stehen im Stand still")
		else: gut(n > 0 and gross < .2 and hinter < .5, "Schatten holen beim Fahren in kleinen Schritten auf")
func _rechenzeit() -> void:
	welt.set_process(false); var weg := 0.0; var T := {}
	for k: String in ["ground", "nature", "props"]: if welt.sys.get(k) is Node3D: T[k] = []
	while weg < float(a.get("weg", "120")):
		weg += 50.0 / 3.6 / 144.0; _stelle(weg); await process_frame
		for k in T: var t := Time.get_ticks_usec(); welt.sys[k].stream(cam.global_position); T[k].append(Time.get_ticks_usec() - t)
	for k in T: var l: Array = T[k]; l.sort(); print("%s: Mittel %.0f us, Mitte %.0f, 95 %% %.0f, 99 %% %.0f, laengstes %.0f (%d Bilder)" % [k, l.reduce(func(x, y): return x + y, 0) / float(l.size()), l[l.size() / 2], l[l.size() * 95 / 100], l[l.size() * 99 / 100], l[-1], l.size()])
func _zaun() -> void:
	var pr: Node3D = welt.sys.props; var o = pr.art[str(a.get("was", "zaun_masche"))]; if not o is Object: o = pr.arten[int(o)]
	var gut_i := -1; var nr := int(a.get("nr", "0"))
	for t in o.buf.size() / 16:                                          # eine lange gerade Reihe suchen
		var x: Transform3D = pr._xf(o.buf, t); var n := 0
		for u in range(maxi(0, t - 12), mini(o.buf.size() / 16, t + 13)): var y: Transform3D = pr._xf(o.buf, u); if absf(x.basis.x.normalized().dot(y.basis.x.normalized())) > .999 and absf((y.origin - x.origin).dot(x.basis.z.normalized())) < .4 and x.origin.distance_to(y.origin) < 26.0: n += 1
		if n >= 9: nr -= 1; if nr < 0: gut_i = t; break
	if gut_i < 0: print("kein gerader Zaun gefunden"); return
	var x: Transform3D = pr._xf(o.buf, gut_i); var lang := x.basis.x.normalized(); var quer := Vector3.UP.cross(lang).normalized(); var p0 := x.origin - lang * 13.0 + quer * float(a.get("abstand", "4")); print("Zaun bei ", x.origin)
	var bo := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(400, 400); var ma := StandardMaterial3D.new(); ma.albedo_color = Color(.13, .2, .07); pm.material = ma; bo.mesh = pm; bo.position = x.origin; root.add_child(bo)
	root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2; root.scaling_3d_scale = float(a.get("skala", ".67")); var weg := 0.0; var je := int(a.get("anzahl", "12")) + 6; var neu: Shader = pr._mat.netz.shader
	for i in je * (2 if a.has("vergleich") else 1):                       # --vergleich=alter.gdshader: dieselbe Fahrt noch einmal mit dem alten Netz (Bilder alt_*.png)
		if i == je: weg = 0.0; var sh := Shader.new(); sh.code = FileAccess.get_file_as_string(str(a.vergleich)); pr._mat.netz.shader = sh
		weg += 32.0 / 3.6 * root.get_process_delta_time(); var p := p0 + lang * weg + Vector3.UP * 1.9; cam.look_at_from_position(p, p + (lang * 10.0).rotated(Vector3.UP, deg_to_rad(float(a.get("blick", "0"))) * signf(lang.cross(quer).y) * -1.0) - Vector3.UP * 1.2); await RenderingServer.frame_post_draw
		if i % je >= 6: root.get_texture().get_image().save_png("%s/%s_%02d.png" % [str(a.get("bilder", "/tmp")), "neu" if i < je else "alt", i % je - 6])
	pr._mat.netz.shader = neu
## Bewegungsvektoren aus dem Bildpuffer auszaehlen: wie viele Bildpunkte tragen eine Bewegung, wie weit hoechstens (in Bildbreiten)
class Lese extends CompositorEffect:
	const CODE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in; layout(set = 0, binding = 0) uniform sampler2D v; layout(set = 0, binding = 1, std430) buffer B { uint n; uint weit; uint alle; uint rest; } b;
void main(){ ivec2 g = textureSize(v, 0); ivec2 p = ivec2(gl_GlobalInvocationID.xy); if (p.x >= g.x || p.y >= g.y) return; vec2 q = texelFetch(v, p, 0).xy; atomicAdd(b.alle, 1u);
if (q.x > -.99) { atomicAdd(b.rest, 1u); float m = max(abs(q.x), abs(q.y)); if (m > .002) { atomicAdd(b.n, 1u); atomicMax(b.weit, uint(m * 100000.0)); } } }"""
	var n := 0; var weit := 0.0; var alle := 0; var trag := 0; var _sh: RID; var _pi: RID; var _bu: RID; var _sa: RID
	func _init() -> void: effect_callback_type = CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT; needs_motion_vectors = true
	func _render_callback(_t: int, rda: RenderData) -> void:
		var rd := RenderingServer.get_rendering_device(); alle = 0
		if not _pi.is_valid():
			var q := RDShaderSource.new(); q.source_compute = CODE; _sh = rd.shader_create_from_spirv(rd.shader_compile_spirv_from_source(q)); _pi = rd.compute_pipeline_create(_sh); _bu = rd.storage_buffer_create(16); _sa = rd.sampler_create(RDSamplerState.new())
		var b := rda.get_render_scene_buffers() as RenderSceneBuffersRD; if b == null or not b.has_texture("render_buffers", "velocity"): return
		var g := b.get_internal_size(); rd.buffer_clear(_bu, 0, 16); var u := RDUniform.new(); u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE; u.binding = 0; u.add_id(_sa); u.add_id(b.get_velocity_layer(0)); var w := RDUniform.new(); w.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER; w.binding = 1; w.add_id(_bu)
		var us := rd.uniform_set_create([u, w], _sh, 0); var l := rd.compute_list_begin(); rd.compute_list_bind_compute_pipeline(l, _pi); rd.compute_list_bind_uniform_set(l, us, 0); rd.compute_list_dispatch(l, (g.x + 7) / 8, (g.y + 7) / 8, 1); rd.compute_list_end()
		var r := rd.buffer_get_data(_bu); rd.free_rid(us); n = r.decode_u32(0); weit = r.decode_u32(4) / 100000.0; alle = r.decode_u32(8); trag = r.decode_u32(12)
func _vektor() -> void:
	print("== VEKTOR: Kamera steht, Welt laedt nach: bewegt sich etwas im Bewegungsbild?")
	root.use_taa = true; var l := Lese.new(); var co := Compositor.new(); co.compositor_effects = [l]; cam.compositor = co; var na: Node3D = welt.sys.nature; var pr: Node3D = welt.sys.get("props"); welt.set_process(false)
	# Es geht nur um die Plaetze: schlichter Stoff ueberall (die echten Stoffe wiegen sich im Wind und brauchen hier Minuten zum Uebersetzen), kein Gras
	var st := StandardMaterial3D.new(); st.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; for R: Dictionary in na._ringe: for q: Node3D in R.da.values() + R.frei: q.queue_free()
	na._ringe.clear(); for q: GeometryInstance3D in na.find_children("*", "GeometryInstance3D", true, false): q.material_override = st
	if pr:
		for o in pr.arten: for i in o.inst + (o.inst2 if "inst2" in o else []): RenderingServer.instance_geometry_set_material_override(i, st.get_rid())
	_stelle(0.0); var c := cam.global_position; for i in 5: await process_frame
	var schlimm := 0; var bilder := 0; var weg := 0.0; var anteil := 0.0; var weit := 0.0; var gesehen := 0
	while weg < float(a.get("weg", "15")):
		weg += 14.0 * root.get_process_delta_time(); var p := c + Vector3(weg * .6, 0, weg * .8); na.stream(p); if pr: pr.stream(p)
		await RenderingServer.frame_post_draw; bilder += 1; if l.alle == 0: continue
		gesehen += 1; var q := float(l.n) / l.alle; if q > .0005: schlimm += 1; anteil = maxf(anteil, q); weit = maxf(weit, l.weit)
		if a.has("laut") and l.n: print("   Bild %4d  %5.1f m  %4.1f %% des Bildes mit falscher Bewegung, bis %.2f Bildbreiten" % [bilder, weg, q * 100.0, l.weit])
	gut(schlimm == 0 and gesehen > 0, "Bewegungsbild ruhig: %d von %d Bildern mit falscher Bewegung, bis %.1f %% der Bildflaeche, bis %.1f Bildbreiten weit" % [schlimm, gesehen, anteil * 100.0, weit])

# ================================================================== Moped, Fahrer, Kamera
class Schreiber extends Node:
	var tun: Callable
	func _process(dt: float) -> void: tun.call(dt)
var _reihe := {}; var _zeit: PackedFloat64Array = []; var _an := false; var _moped: Node3D; var _rig: Node; var _T := 0.0; var _pau := 0.0
func _bis(n: Node3D) -> Transform3D:       # Lage im Moped, so wie Godot sie zeichnet (Kinder laufen ohne Zwischenbilder, der Rahmen mit)
	var x := Transform3D()
	while n != _moped: x = n.transform * x; n = n.get_parent()
	return x
func _punkt(n: String, x: Vector3) -> void:
	if not _reihe.has(n): _reihe[n] = PackedVector3Array()
	_reihe[n].append(x)
func _aufnahme(dt: float) -> void:
	_T += dt; if _pau > 0.0: OS.delay_usec(int(randf() * _pau * 1000.0))
	if not _an: return
	_zeit.append(_T); var c: Camera3D = _rig.cam; var k := c.global_transform; var M := _moped.get_global_transform_interpolated(); var fl := 540.0 / tan(deg_to_rad(c.fov) * .5)
	var bild := func(p: Vector3) -> Vector3: var q := k.affine_inverse() * p; return Vector3(q.x, q.y, 0) / maxf(-q.z, .2) * fl
	_punkt("Rahmen", bild.call(M * Vector3(0, .6, .4))); var v: Node3D = _moped.visual; var kn: Dictionary = v.kn
	for q in [["Lenker", "steer", Vector3(.3, .2, 0)], ["Vorderrad", "wheel_f", Vector3.ZERO], ["Hinterrad", "wheel_r", Vector3.ZERO]]:
		if kn.has(q[1]): _punkt(q[0], bild.call(M * _bis(kn[q[1]]) * q[2]))
	var r: Node3D = _moped.rider; var sk: Skeleton3D = r.skel; var S := M * _bis(sk)
	for q in [["Kopf", "head"], ["Brust", "spine_03"], ["Hand", "hand_r"], ["Knie", "calf_l"], ["Becken", "pelvis"]]:
		var i: int = r.bi.get(q[1], -1); if i >= 0: _punkt(q[0], bild.call(S * sk.get_bone_global_pose(i).origin))
	var e := k.basis.get_euler(); _punkt("Kamera dreht", Vector3(e.y, e.x, e.z) * fl); var w: float = fposmod(float(_moped.st.wheel_r), TAU); _punkt("_rad", Vector3(w, 0, 0)); _punkt("_ort", M.origin); _punkt("_kam", k.origin)
## Abstand von der glatten Kurve: Parabel durch alle Bilder im Umkreis von 45 ms
func _rest(t: PackedFloat64Array, y: PackedVector3Array) -> Vector2:
	var su := 0.0; var gr := 0.0; var n := 0
	for i in range(0, t.size()):
		if t[i] - t[0] < .05 or t[t.size() - 1] - t[i] < .05: continue
		var s0 := 0.0; var s1 := 0.0; var s2 := 0.0; var s3 := 0.0; var s4 := 0.0; var b0 := Vector3.ZERO; var b1 := Vector3.ZERO; var b2 := Vector3.ZERO; var j := i
		while j > 0 and t[i] - t[j - 1] <= .0451: j -= 1
		while j < t.size() and t[j] - t[i] <= .0451: var d := (t[j] - t[i]) * 40.0; var d2 := d * d; s0 += 1.0; s1 += d; s2 += d2; s3 += d2 * d; s4 += d2 * d2; var u := y[j] - y[i]; b0 += u; b1 += u * d; b2 += u * d2; j += 1
		var m := Basis(Vector3(s0, s1, s2), Vector3(s1, s2, s3), Vector3(s2, s3, s4)); if absf(m.determinant()) < 1e-9: continue
		var iv := m.inverse(); var f := (b0 * iv.x.x + b1 * iv.x.y + b2 * iv.x.z).length(); su += f * f; gr = maxf(gr, f); n += 1
	return Vector2(sqrt(su / maxi(n, 1)), gr)
func _figur() -> void:
	var fps := 0.0; _pau = float(a.get("schwank", "0")); if _pau > 0.0: Engine.max_fps = int(a.get("max", "144"))
	load("res://scripts/core/input_setup.gd").setup(); g.fluechtig = true; g.settings.camera = str(a.get("kamera", "verfolger")); g.settings.zeitlupe = false; var B: GDScript = load("res://dev/kamera_buehne.gd"); var bu: Node3D = B.new(); root.add_child(bu); bu.baue(false); g.world = bu; for i in 3: await physics_frame
	_moped = load(str(a.get("bike", "res://scripts/bike/bike.gd"))).new(); root.add_child(_moped); _moped.setup(g.stock_config(str(a.get("art", "s51")))); g.player = _moped; _rig = load(str(a.get("rig", "res://scripts/camera/camera_rig.gd"))).new(); root.add_child(_rig); _rig.follow(_moped)
	var s := Schreiber.new(); s.process_priority = 2000; s.tun = _aufnahme; root.add_child(s)
	for f: String in str(a.get("f", "gerade,slalom,bremsen,wheelie")).split(","):
		if _moped.st.crashed: _moped.reset_upright()
		_moped.drive = {gas = 0.0}; _moped.teleport(Vector3(1400, .03, 700), 0.0); for i in 50: await physics_frame
		_moped.add_impulse(-_moped.global_basis.z * (4.0 if f == "wheelie" else 9.0)); _reihe.clear(); _zeit.clear(); _an = false; var takte := int(float(a.get("dauer", "3.5")) * 60.0)
		for i in takte + 40:
			var t := (i - 40) / 60.0; var d := {gas = 1.0}
			match f:
				"slalom": d = {gas = .5, lenk = .8 * sin(t * 2.6)}
				"bremsen": d = {gas = 1.0 if fmod(t + 5.0, 1.6) < .8 else 0.0, bremse = 0.0 if fmod(t + 5.0, 1.6) < .8 else .5}
				"wheelie": d = {gas = 1.0, kupplung = 1.0 if t > .1 and t < .5 else 0.0, hinten = 1.0 if t > .45 else 0.0}
			_moped.drive = d; if i == 40: _an = true
			await physics_frame
		_an = false; fps = _zeit.size() / maxf(_zeit[_zeit.size() - 1] - _zeit[0], .001); var z := ""; var am := 0.0
		for k: String in _reihe:
			if k.begins_with("_") or str(a.get("kamera", "")) in ["helm", "lenker"] and not k in ["Lenker", "Hand", "Kamera dreht"]: continue      # von dort sieht man nur Lenker und Haende
			var q := _rest(_zeit, _reihe[k]); z += " %s %.2f/%.1f" % [k, q.x, q.y]; am = maxf(am, q.x)
		var qk := _rest(_zeit, _reihe._kam) * 1000.0; z += " | Kamera Ort %.2f/%.1f mm" % [qk.x, qk.y]; am = maxf(am, qk.x * .2)      # 1 mm sind an etwas in 5 m Abstand 0,2 Bildpunkte
		gut(am < float(a.get("grenze", "1.7" if str(a.get("kamera", "")) in ["helm", "lenker"] else "0.6")), "%-8s %3.0f Bilder/s, %4.1f m/s%s:%s" % [f, fps, _moped.st.speed, " STURZ" if _moped.st.crashed else "", z])
