extends SceneTree
## Figuren ohne Bild pruefen: godot --headless --path game --script res://dev/test_figuren.gd     (letzte Zeile: "FIGUREN OK" oder "FEHLER n")
## Griffe/Rasten getroffen, keine kaputten Gelenke, Auf-/Absteigen ohne Sprung, Sturz-Puppe stabil und sauber zurueck, Aussehen, alle Mopeds.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Rider := preload("res://scripts/bike/rider.gd")
const Optik := preload("res://scripts/bike/bike_visual.gd")
class Halter extends RigidBody3D:
	var rider: Node3D; var st: RefCounted = null; var remote := false
var fehler := 0
func _initialize() -> void: _run.call_deferred()
func pruef(ok: bool, was: String) -> void:
	print(("  ok      " if ok else "  FEHLER  ") + was); if not ok: fehler += 1
func ausweich(f: Node3D, s: String) -> Vector3: var a: Vector3 = f._platz_ist.get(s, Vector3.ZERO); return Vector3(a.x * (-1.0 if s == "l" else 1.0), 0, -a.y)      # Platz neben einem hohen Auspuff
## Motor tot: absteigen, schieben, aufsteigen. Haende bleiben am Lenker, Sohlen auf der Strasse, stehende Fuesse rutschen nicht
func schieben(f: Node3D, st: RefCounted) -> void:
	var dt := 1.0 / 60.0; st.speed = 1.6; st.throttle = 1.0; st.engine_on = false; st.lean = 0.0; st.pitch = 0.0; st.steer = 0.0; st.wheelie = false; st.velocity = Vector3(0, 0, -1.6); var spr := 0.0; var alt: Vector3 = f.P[0]
	for i in 100: f.update_state(st, dt); spr = maxf(spr, alt.distance_to(f.P[0])); alt = f.P[0]
	pruef(f.schieben_k == 1.0 and spr < .03, "Absteigen zum Schieben, groesster Schritt %.1f cm je Bild" % (spr * 100.0))
	var hand := 0.0; var tief := 9.0; var rutsch := 0.0; var knie := 9.0; var vor := {}
	for i in 120:
		f.update_state(st, dt)
		for s: String in ["l", "r"]:
			hand = maxf(hand, handmitte(f, s).distance_to(f._marke("ik_hand_" + s).origin)); var so := sohle(f, s); tief = minf(tief, so.y)
			if vor.has(s) and so.y < .006 and vor[s].y < .006: rutsch = maxf(rutsch, absf(so.z - vor[s].z - 1.6 * dt))
			vor[s] = so
		knie = minf(knie, minf(f.P[f.bi.calf_r].x, f.P[f.bi.calf_l].x) * -1.0)
	pruef(hand < .035, "Schieben: Haende am Lenker, Abweichung %.1f cm" % (hand * 100.0)); pruef(tief > -.02, "Schieben: Sohlen nicht im Boden (%.1f cm)" % (tief * 100.0)); pruef(rutsch < .012, "Schieben: stehende Fuesse rutschen hoechstens %.1f mm je Bild" % (rutsch * 1000.0)); pruef(knie > .10, "Schieben: Beine neben dem Moped (%.2f m)" % knie)
	st.engine_on = true; st.throttle = .2; st.speed = 5.0; st.velocity = Vector3(0, 0, -5); spr = 0.0
	for i in 100: f.update_state(st, dt); if i > 0: spr = maxf(spr, alt.distance_to(f.P[0])); alt = f.P[0]
	pruef(f.schieben_k == 0.0 and sohle(f, "r").distance_to(f._marke("ik_foot_r").origin + ausweich(f, "r")) < .04, "Nach dem Schieben wieder auf dem Moped")
func handmitte(f: Node3D, s: String) -> Vector3: var h: int = f.bi["hand_" + s]; return f.P[h] + f.R[h] * ((f._handachse[s] as Basis) * Vector3(.082, 0, .030))
func sohle(f: Node3D, s: String) -> Vector3: var h: int = f.bi["foot_" + s]; var ba: Vector3 = f.rh[f.bi["ball_" + s]]; ba.y = f.rh[h].y - f._sohle; return f.P[h] + f.R[h] * (ba - f.rh[h])
func heil(f: Node3D) -> bool:
	for p: Vector3 in f.P: if not p.is_finite() or p.length() > 4.0: return false
	for q: Quaternion in f.R: if not q.is_finite() or absf(q.length() - 1.0) > .02: return false
	return true
func _run() -> void:
	var boden := StaticBody3D.new(); boden.collision_layer = 1; var c := CollisionShape3D.new(); c.shape = WorldBoundaryShape3D.new(); boden.add_child(c); root.add_child(boden)
	var ids: Array[String] = []
	for d in DirAccess.get_files_at("res://assets/models/mopeds"):
		var n := d.trim_suffix(".import").trim_suffix(".remap"); if n.ends_with(".glb") and n != "teile.glb" and not n.get_basename() in ids: ids.append(n.get_basename())
	for id in ids: await _moped(id)
	print("FIGUREN OK" if fehler == 0 else "FEHLER %d" % fehler); quit(1 if fehler else 0)
func _moped(id: String) -> void:
	print("== ", id); seed(id.hash())      # Blinzeln und Blicke wuerfeln mit: so ist jede Fahrt wiederholbar, und jedes Moped faehrt eine andere
	var h := Halter.new(); h.freeze = true; root.add_child(h); var mo: Node3D = Optik.new(); h.add_child(mo); mo.setup(id, {}); var f: Node3D = Rider.new(); h.add_child(f); f.setup("fahrer", mo); h.rider = f
	var st := Zustand.new(); st.contact_f = true; st.contact_r = true; h.st = st; var dt := 1.0 / 60.0
	var lauf := func(n: int) -> void: for i in n: f.update_state(st, dt)
	# Aufsteigen
	f.aufsteigen(1.3); var alt: Vector3 = f.P[0]; var spr := 0.0
	for i in 100:
		lauf.call(1); if i > 0: spr = maxf(spr, alt.distance_to(f.P[0]))
		alt = f.P[0]
	pruef(f._auf >= 1.0 and spr < .035, "Aufsteigen, groesster Schritt %.1f cm je Bild" % (spr * 100.0))
	# Griffe und Rasten in Fahrt und in Schraeglage
	var hand := 0.0; var fuss := 0.0; var schlimm := ""
	for z: Array in [[9.0, 0.0, 0.0, 0.0], [14.0, .62, 0.0, .12], [14.0, -.62, 0.0, -.12], [13.0, 0.0, .78, 0.0], [20.0, 0.0, 0.0, 0.0]]:
		st.speed = z[0]; st.lean = z[1]; st.pitch = z[2]; st.wheelie = z[2] > .3; st.steer = z[3]; st.throttle = .8; st.velocity = Vector3(0, 0, -z[0]); if mo.has_method("update_state"): for i in 5: mo.update_state(st, dt)
		lauf.call(90)
		for s: String in ["l", "r"]:
			var a := handmitte(f, s).distance_to(f._marke("ik_hand_" + s).origin); if a > hand: hand = a; schlimm = str(z)
			fuss = maxf(fuss, sohle(f, s).distance_to(f._marke("ik_foot_" + s).origin + ausweich(f, s)))
	pruef(hand < .025, "Haende am Griff: groesste Abweichung %.1f cm %s" % [hand * 100.0, schlimm]); pruef(fuss < .04, "Fuesse auf den Rasten: %.1f cm" % (fuss * 100.0))
	schieben(f, st)
	# Zufallsfahrt mit Tricks und Gesten: Lage und Tempo aendern sich so schnell wie am echten Moped (4-5 rad/s), Tricks und Abheben schlagartig
	var ok := true; var sprung := 0.0; var ruck := 0.0; var wann := ""; var kopf: Vector3 = f.P[f.bi.head]; var weg := Vector3.ZERO
	for k in 260:
		var zv := randf_range(-2, 22); var zl := randf_range(-.8, .8); var zp := randf_range(-.5, 1.1); var zs := randf_range(-.4, .4); st.throttle = randf(); st.airborne = randf() < .25; st.wheelie = zp > .5; st.trick = ["", "", "superman", "nohander", "tabletop", "heelclicker"][randi() % 6] if st.airborne else ""; st.surface_r = ["asphalt", "dirt", "grass"][randi() % 3]
		if randf() < .25: f.emote(Rider.EMOTE_ZEIT.keys()[randi() % 6])
		for i in 24:
			st.speed = move_toward(st.speed, zv, 25.0 * dt); st.lean = move_toward(st.lean, zl, 4.0 * dt); st.pitch = move_toward(st.pitch, zp, 5.0 * dt); st.steer = move_toward(st.steer, zs, 3.0 * dt); lauf.call(1); ok = ok and heil(f)
			var d: Vector3 = f.P[f.bi.head] - kopf; kopf = f.P[f.bi.head]; sprung = maxf(sprung, d.length()); var r := d.distance_to(weg); weg = d; if r > ruck: ruck = r; wann = "Bild %d %s" % [i, st.trick]
	pruef(ok, "Zufallsfahrt: alle Knochen heil"); pruef(ruck < .05 and sprung < .10, "Kopf ruckfrei: Schritt aendert sich je Bild um hoechstens %.1f cm (%s), schnellster Schritt %.1f cm" % [ruck * 100.0, wann, sprung * 100.0])
	st.airborne = false; st.trick = ""; st.pitch = 0.0; st.lean = 0.0; st.wheelie = false; st.speed = 20.0; lauf.call(40)
	# Sturz
	f.ragdoll(true, Vector3(0, 2.5, -20)); var vmax := 0.0; var tief := 9.0; var weit := 0.0
	for i in 420:
		await physics_frame
		var b: Array = f.puppe_koerper(); for k: RigidBody3D in b: vmax = maxf(vmax, k.linear_velocity.length()); tief = minf(tief, k.global_position.y)
		if b.size() > 3: weit = maxf(weit, b[1].global_position.distance_to(b[2].global_position))
		lauf.call(1)
	var ruhe: float = f.puppe_koerper()[1].linear_velocity.length(); pruef(vmax < 32.0 and tief > -.12, "Sturz: schnellstes Glied %.1f m/s, tiefster Punkt %.2f m" % [vmax, tief]); pruef(weit < .62, "Sturz: Kopf bleibt am Rumpf (%.2f m)" % weit); pruef(ruhe < 1.5, "Sturz: liegt nach 3,5 s (%.2f m/s)" % ruhe)
	f.ragdoll(false); st.speed = 0.0; st.velocity = Vector3.ZERO; lauf.call(90); pruef(heil(f) and handmitte(f, "r").distance_to(f._marke("ik_hand_r").origin) < .025, "Nach dem Sturz wieder sauber auf dem Moped")
	# Aussehen + Absteigen
	for d: Dictionary in Rider.LOOKS: f.aussehen(d)
	pruef(f.helm_art == "jet" and (f.mats.jacke as ShaderMaterial).get_shader_parameter("farbe").a > .5, "Aussehen: %d Vorschlaege anwendbar" % Rider.LOOKS.size()); var da := [false]; f.abgestiegen.connect(func() -> void: da[0] = true); f.absteigen(1.2); spr = 0.0; alt = f.P[0]
	for i in 71: lauf.call(1); spr = maxf(spr, alt.distance_to(f.P[0])); alt = f.P[0]
	lauf.call(12); pruef(da[0] and f._stehend and spr < .035, "Absteigen, groesster Schritt %.1f cm je Bild, steht bei %s" % [spr * 100.0, str(f.position.snapped(Vector3.ONE * .01))]); f.aufsteigen(.1); lauf.call(12)
	var t := Time.get_ticks_usec(); for i in 200: f.update_state(st, dt)
	print("  Rechenzeit Fahrer %.0f us je Bild" % ((Time.get_ticks_usec() - t) / 200.0)); h.queue_free(); await process_frame
