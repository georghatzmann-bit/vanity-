extends "res://dev/test_polizei.gd"
## Gegenprobe: Kreisel bei (-155, 315) mit und ohne Streife. Staut sich der Verkehr dort von allein?
##   godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_dbg.gd -- [--minuten=20] [--dichte=1.0]
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	geo = root.get_node("Geo"); game = root.get_node("Game"); ev = root.get_node("Events"); seed(int(a.get("seed", 7))); Engine.physics_ticks_per_second = 60
	var sk := GDScript.new(); sk.source_code = Welt; sk.reload(); welt = sk.new(); root.add_child(welt); game.world = welt
	await neu(); var leben: Node3D = load("res://scripts/life/life.gd").new(); leben.nur = ["nichts"]; welt.add_child(leben); await leben.build(welt); var ve: Node = leben.verkehr; ve.streife = null; game.settings.traffic = float(a.get("dichte", 1.0))
	pol.process_mode = Node.PROCESS_MODE_DISABLED; var c := Camera3D.new(); root.add_child(c); c.make_current(); c.global_position = Vector3(-155, 40, 315); var hoch := 0.0; var voll := 0; var takte := 0
	for i in int(float(a.get("minuten", 20.0)) * 3600):
		await physics_frame
		if i % 60: continue
		takte += 1; var st := 0
		for x in ve.wagen:
			if Vector2(x.p.x + 155, x.p.z - 315).length() < 24.0:
				if x.v < .3: st += 1
				hoch = maxf(hoch, x.warte)
		if st >= 4: voll += 1
		if i % 7200 == 0: print("  Minute %d: %d Autos, im Kreisel stehen %d, laengstes Warten bisher %.0f s" % [i / 3600, ve.wagen.size(), st, hoch])
	print("ohne Streife, Dichte %s: laengstes Warten %.0f s, Kreisel verstopft (4 und mehr stehen) %.0f %% der Zeit" % [str(a.get("dichte", 1.0)), hoch, 100.0 * voll / takte]); quit()
