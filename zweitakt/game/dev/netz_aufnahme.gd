extends "res://dev/test_physik.gd"
## Echte Fahrten der Fahrphysik fuer den Netztest aufnehmen (dev/netz_fahrt.dat). Nur noetig, wenn sich die Fahrphysik stark aendert:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/netz_aufnahme.gd
## Inhalt: Liste von Fahrten {name, n, werte = PackedFloat32Array}, FELD Zahlen je Physikschritt (60 je Sekunde). dev/test_netz.gd spielt sie ueber eine gerechnete schlechte Leitung ab.
const FELD := 30
var alle := []; var w := PackedFloat32Array(); var laeuft := false
func liste() -> Array: return ["stadt", "tasten", "wheelie", "stoppie", "buckel", "sprung", "wand"]
func merke() -> void:
	if not laeuft: return
	var s: RefCounted = b.st; var t: Transform3D = b.global_transform; var q := t.basis.orthonormalized().get_rotation_quaternion(); var f := 0
	for i in 12: if s.get(["engine_on", "limiter", "airborne", "wheelie", "stoppie", "crashed", "headlight", "brake_light", "horn", "contact_f", "contact_r", "automatik"][i]): f |= 1 << i
	w.append_array([t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w, s.velocity.x, s.velocity.y, s.velocity.z, s.angular.x, s.angular.y, s.angular.z, s.lean, s.pitch, s.steer, s.throttle, s.brake_f, s.brake_r, s.clutch, s.rpm, s.rpm_max, s.gear, s.load, s.susp_f, s.susp_r, s.spin_r, s.slip_side, s.body_x, float(f)])
func _run() -> void:
	physics_frame.connect(merke); await super._run()
func an() -> void: w = PackedFloat32Array(); laeuft = true
func aus(n: String) -> void:
	laeuft = false; alle.append({name = n, n = w.size() / FELD, werte = w}); print("   %s: %.1f s" % [n, w.size() / FELD / 60.0])
	if n == "wand": var f := FileAccess.open_compressed("res://dev/netz_fahrt.dat", FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD); f.store_var(alle); f.close()
func t_stadt() -> void:
	mount("siebz"); var l := []; for i in 700: var s := i * 1.0; l.append(Vector2(22.0 * sin(s * .035) + 9.0 * sin(s * .11), -s))
	var f: RefCounted = load("res://dev/fahrer_tastatur.gd").new(); f.tempo = 55.0; f.kurvenlust = 4.5; f.linie(l); var d: Vector2 = f.richtung(); await place(l[0].x, l[0].y, atan2(-d.x, -d.y)); an()
	await sim(35.0, func(_t): b.drive = f.tick(1.0 / HZ, b); return f.fertig or b.st.crashed); aus("stadt")
func t_tasten() -> void:
	mount("neunz"); await place(-200, 0); launch(11.0); an(); var r := RandomNumberGenerator.new(); r.seed = 4; var o := {l = 0.0, g = 1.0, br = 0.0, t = 0.0}
	await sim(16.0, func(t):
		if t >= o.t: o.t = t + r.randf_range(.12, .7); o.l = [-1.0, 0.0, 1.0][r.randi() % 3]; o.g = 1.0 if b._v.length() < 15.0 and r.randf() < .75 else 0.0; o.br = 1.0 if o.g == 0.0 and r.randf() < .6 else 0.0
		b.drive = {gas = o.g, bremse = o.br, lenk = o.l}; return b.st.crashed); aus("tasten")
func t_wheelie() -> void:
	mount("neunz"); await place(-260, 0); launch(20 / 3.6); an()
	await sim(9.0, func(t): b.drive = {gas = 1.0 if t < 6.5 else 0.0, hinten = 1.0 if t > .6 and b.st.pitch < .8 and t < 5.5 else 0.0, bremse = 1.0 if t > 7.0 else 0.0}; return b.st.crashed); aus("wheelie")
func t_stoppie() -> void:
	mount("siebz"); await place(-300, 0); launch(50 / 3.6); an()
	await sim(5.0, func(t): b.drive = {gas = .3} if t < .8 else ({bremse = 1.0, kupplung = 1.0} if t < 3.2 else {gas = 1.0}); return false); aus("stoppie")
func t_buckel() -> void:
	mount("serie"); await place(150, -20); launch(11.0); an(); await sim(6.0, func(_t): b.drive = {gas = clampf((11.0 - b._v.length()) * .8 + .1, 0, 1)}; return b.global_position.z < -75); aus("buckel")
func t_sprung() -> void:
	mount("neunz"); await place(200, -18); launch(45 / 3.6); an(); await sim(4.5, func(_t): b.drive = {gas = .5 if b.st.contact_r else 0.0}; return false); aus("sprung")
func t_wand() -> void:
	mount("siebz"); await place(300, -20); launch(14.0); an(); await sim(6.0, func(_t): b.drive = {gas = .6}; return false); aus("wand")
