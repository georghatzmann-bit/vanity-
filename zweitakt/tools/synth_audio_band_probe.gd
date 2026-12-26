extends SceneTree
## Prueft motor_stimmen.gd allein: faehrt einen Drehzahlplan ab, nimmt den Ton auf (f32, mono) und schreibt mit, welches Band wann klang.
##   godot --headless --audio-driver Dummy --path game --script <Pfad>/synth_audio_band_probe.gd -- --satz=s51 --wav=<band_s51.wav> --out=<x.f32> [--plan=lauf|stufen|gas]
const M := preload("res://scripts/audio/motor_stimmen.gd")
var A := {}; var plan := []
func _wert(t: float) -> Array:
	for i in range(plan.size() - 1, -1, -1):
		if t >= plan[i][0]:
			if i == plan.size() - 1: return [plan[i][1], plan[i][2]]
			var f: float = (t - plan[i][0]) / (plan[i + 1][0] - plan[i][0]); return [lerpf(plan[i][1], plan[i + 1][1], f), plan[i][2]]
	return [1350.0, 0.0]
func _initialize() -> void:
	for a in OS.get_cmdline_user_args(): var k := a.trim_prefix("--").split("=", true, 1); A[k[0]] = k[1] if k.size() > 1 else "1"
	# [Sekunde, Drehzahl (gerade Linie zum naechsten Punkt), Last]
	plan = {lauf = [[0, 1350, 0], [3, 1350, 1], [3.5, 3000, 1], [6, 7000, 1], [6.1, 7000, 0], [6.3, 5000, 1], [8.5, 7300, 1], [8.6, 7300, 0], [8.8, 5600, 1], [11, 7000, 1], [13, 7200, .35], [16, 6200, 0], [19, 2500, 0], [20.5, 1350, 0], [23, 1350, 0]],
		stufen = [[0, 6000, 1], [6, 6000, .3], [10, 6000, 0], [14, 6000, 0]],
		gas = [[0, 1350, 0], [1.5, 1350, 1], [1.9, 6500, 0], [2.7, 1350, 0], [3.2, 1350, 1], [3.6, 7000, 0], [4.6, 1350, 0], [5, 1350, 1], [5.5, 8000, 0], [7, 1350, 0], [8, 1350, 0]]}[A.get("plan", "lauf")]
	var w: AudioStreamWAV = load(A.wav) if str(A.wav).begins_with("res://") else AudioStreamWAV.load_from_file(A.wav, {"compress/mode": 2, "edit/loop_mode": 0}); var c := AudioEffectCapture.new(); c.buffer_length = 2.0; AudioServer.add_bus_effect(0, c)
	var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(0, 1.2, 3.2); cam.make_current(); Engine.max_fps = int(A.get("fps", "60")); var m := M.new(); root.add_child(m); await process_frame
	m.setup(A.satz, w, int(A.get("stimmen", "4")), &"Master", 6.0, true); var f := FileAccess.open(A.out, FileAccess.WRITE); var t := 0.0; var t0 := Time.get_ticks_usec(); var kost := 0; var n := 0; var log_ := []; var v := -1; var schief := 0; var paare := 0; var fremd := 0; var schl := []
	while t < plan[-1][0]:
		await process_frame; var tn := (Time.get_ticks_usec() - t0) / 1e6; var dt := tn - t; t = tn; var x := _wert(t); var u := Time.get_ticks_usec(); m.takt(x[0], x[0] / 750.0, x[1], dt, PackedFloat32Array([0.0, -3.0, -8.0, -10.0])); kost += Time.get_ticks_usec() - u; n += 1
		if m._a and m._a.b != v: v = m._a.b; log_.append("%.2f:%s%d" % [t, "ztsl"[m._b[v][0]], m._b[v][1]])
		if absf(log(x[0] / float(m._b[v][1]))) > .13: fremd += 1
		for s in m._v:
			if s != m._a and m._a and s.b >= 0 and s.w > .05 and m._b[s.b][0] != 3 and m._b[m._a.b][0] != 3:
				var a1: int = m._lies(m._a); var b1: int = m._lies(s); var d := posmod(a1 - b1, 1000)
				if m._lies(m._a) == a1: paare += 1; schief += int(mini(d, 1000 - d) > 30); schl.append("%.2f:%d>%d:%d" % [t, m._b[s.b][1], m._b[m._a.b][1], d if d < 500 else d - 1000])
		var k := c.get_frames_available()
		if k > 0:
			var fr := c.get_buffer(k); var by := PackedFloat32Array(); by.resize(k)
			for i in k: by[i] = (fr[i].x + fr[i].y) * .5
			f.store_buffer(by.to_byte_array())
	f.close(); print(" ".join(log_)); print(" ".join(schl.slice(0, 40))); print("Bilder %d, takt %.1f us, Wechsel %d, Spruenge %d, Notbremse %d, Paare %d davon schief %d, Tonhoehe ueber 14%% daneben: %d Bilder, Rate %d" % [n, float(kost) / n, m.wechsel, m.spruenge, m.fehler, paare, schief, fremd, int(AudioServer.get_mix_rate())]); quit()
