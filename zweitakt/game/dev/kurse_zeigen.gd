extends SceneTree
## Rennstrecken pruefen und als JSON ausgeben: godot --headless --path . --script res://dev/kurse_zeigen.gd -- /pfad/kurse.json
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var K: GDScript = load("res://scripts/missions/kurse.gd"); var geo := root.get_node("Geo"); var St: GDScript = load("res://scripts/jobs/strecke.gd"); var aus := {}
	for id: String in K.ids():
		var t := Time.get_ticks_usec(); var s: Dictionary = K.strecke(id); var m: Array = K.medaillen(id); var knick := 0; var ab := 0.0
		for i in range(2, s.pts.size() - 2): if absf((s.pts[i] - s.pts[i - 2]).angle_to(s.pts[i + 2] - s.pts[i])) > 1.9: knick += 1
		for i in s.pts.size(): ab = maxf(ab, float(geo.road_near(s.pts[i], 40.0, St.erlaubt).get("dist", 99.0)))
		print("%-9s %5d m  Tore %2d  Medaillen %s  Kehren %d  groesste Abweichung %.1f m  Halt %s  %.1f ms" % [id, s.m, s.tore.size(), m, knick, ab, s.start, (Time.get_ticks_usec() - t) * .001])
		aus[id] = {pts = Array(s.pts).map(func(p: Vector2) -> Array: return [p.x, p.y]), tore = s.tore.map(func(q: Dictionary) -> Array: return [q.pos.x, q.pos.y, q.dir.x, q.dir.y, q.halb])}
	var a := OS.get_cmdline_user_args(); if a.size() > 0: var f := FileAccess.open(a[0], FileAccess.WRITE); f.store_string(JSON.stringify(aus)); f.close()
	quit()
