extends Node3D
## Umgebung: Voegel nach Tageszeit und Ort, Wind, A8-Rauschen aus der richtigen Richtung, Kirchenglocken der Stadtkirche, Grillen, Brunnen, Regen, Gewitter.
## Laeuft von selbst (hoert auf Events.time_changed / weather_changed und die aktive Kamera). Legt auch den Raumklang (raum.gd) an.
const Sfx := preload("res://scripts/audio/sfx.gd")
const Raum := preload("res://scripts/audio/raum.gd")
const CHURCH := Vector2(-56, 894)
const PARKPLATZ := Vector2(-206, 428)       ## Edeka: Einkaufswagen, Autotuer, Schiebetuer (7 bis 22 Uhr, leise)
const LUEFTER := Vector2(489, -1212)        ## McDonald's: nur die Lueftung auf dem Dach
var _markt := 4.0; var _luft: AudioStreamPlayer3D
var hour := 15.0; var weather := "klar"; var raum: Node3D
var _wald := 0.0; var _ort := 0.0; var _offen := 1.0     ## Umfeld am Ohr 0..1
var _beds := {}; var _bv := {}
var _a8: AudioStreamPlayer3D; var _brunnen: AudioStreamPlayer3D; var _bach: AudioStreamPlayer3D; var _bell := {}   ## Glocke -> Player, damit die Schlaege ineinander ausklingen
var _motorway := PackedVector2Array(); var _wells := PackedVector2Array(); var _streams: Array[PackedVector2Array] = []; var _forest: Array = []; var _cells := {}
var _t := 0.0; var _scan := 0.0; var _bird := 3.0; var _dog := 20.0; var _thunder := 8.0
var _queue: Array = []; var _last_q := -1; var _bell_ms := -999999
var _voices: Array[AudioStreamPlayer3D] = []

func _ready() -> void:
	name = "ambience"; process_mode = Node.PROCESS_MODE_ALWAYS
	raum = Raum.new(); add_child(raum)
	Events.time_changed.connect(_on_time); Events.weather_changed.connect(func(k: String): weather = k; _thunder = randf_range(2.0, 6.0))
	for r in Geo.map.get("roads", []): if r.k == "motorway": for i in r.p: _motorway.append(Geo.node_pos(i))
	for p in Geo.map.get("pts", []): if p[0] == "fountain": _wells.append(Vector2(p[1], p[2]))
	for l in Geo.map.get("lines", []):
		if l[0] == "stream":
			var a := PackedVector2Array(); for q in l[2]: a.append(Vector2(q[0], q[1]))
			_streams.append(a)
	for a in Geo.map.get("areas", []):
		if a[0] == "F" or a[0] == "O":
			var pg := PackedVector2Array(); var lo := Vector2.INF; var hi := -Vector2.INF
			for q in a[1]: var v := Vector2(q[0], q[1]); pg.append(v); lo = lo.min(v); hi = hi.max(v)
			_forest.append([Rect2(lo, hi - lo).grow(40.0), pg, 1.0 if a[0] == "F" else .55])
	for b in Geo.buildings: var c := Vector2i(int(floorf(b.c[0] / 64.0)), int(floorf(b.c[1] / 64.0))); _cells[c] = int(_cells.get(c, 0)) + 1
	for n in ["wind_baeume", "wind_offen", "grillen", "regen", "stadt_tag", "stadt_nacht"]:
		var p := AudioStreamPlayer.new(); p.stream = Sfx.stream(n); p.bus = &"Umgebung"; add_child(p); _beds[n] = p; _bv[n] = 0.0
	_a8 = _far("autobahn", 60.0); _brunnen = _far("brunnen", 5.0); _bach = _far("bach", 5.0); _luft = _far("lueftung", 4.0); _luft.volume_db = -6.0
	for n in ["glocke_viertel1", "glocke_viertel2", "glocke_stunde"]: var p := _far(n, 70.0); p.max_distance = 3500.0; p.max_polyphony = 4; p.volume_db = -4.0; p.position = Vector3(CHURCH.x, Geo.height(CHURCH.x, CHURCH.y) + 27.0, CHURCH.y); _bell[n] = p
	for i in 5: var v := _far("", 9.0); _voices.append(v)

func _far(n: String, us: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.bus = &"Umgebung"; p.unit_size = us; p.attenuation_filter_cutoff_hz = 4500.0; p.attenuation_filter_db = -14.0; p.max_db = 3.0
	if n != "": p.stream = Sfx.stream(n)
	add_child(p); return p

func _bed(n: String, v: float, dt: float) -> void:
	var p: AudioStreamPlayer = _beds[n]; _bv[n] = lerpf(_bv[n], v, 1.0 - exp(-dt * 1.4))
	if _bv[n] > .004:
		Sfx.pegel(p, linear_to_db(_bv[n]))
		if not p.playing and p.stream: p.play(randf() * p.stream.get_length())
	elif p.playing: p.stop()

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	_t += dt; _scan -= dt; var e := cam.global_position; var e2 := Vector2(e.x, e.z); var up := maxf(0.0, e.y - Geo.height(e.x, e.z))
	if _scan <= 0.0: _scan = .5; _look_around(e, e2)
	var night := 1.0 if hour < 5.0 or hour > 21.5 else (clampf(6.5 - hour, 0.0, 1.0) if hour < 7.0 else clampf(hour - 20.5, 0.0, 1.0)); var rain := weather == "regen" or weather == "gewitter"
	var storm := 1.9 if weather == "gewitter" else (1.35 if rain else 1.0); var inside: float = 1.0 - float(raum.tunnel) * .8
	_bed("wind_baeume", clampf(.20 + _wald * .75, 0.0, 1.0) * storm * .8 * inside, dt); _bed("wind_offen", clampf(.25 * _offen + clampf(up / 60.0, 0.0, 1.0) * .8, 0.0, 1.0) * storm * .8 * inside, dt)
	_bed("stadt_tag", _ort * (1.0 - night) * .8 * inside, dt); _bed("stadt_nacht", (.35 + .65 * _ort) * night * .8 * inside, dt)      # im Ort: ferner Verkehr und Betrieb, nachts nur das dumpfe Rauschen der Autobahn
	_bed("grillen", night * (1.0 - _ort * .55) * (0.0 if rain or weather == "nebel" else 1.0) * .9, dt); _bed("regen", (1.0 if weather == "gewitter" else .8) * (1.0 - float(raum.tunnel) * .6) if rain else 0.0, dt)
	# Einzelstimmen
	_bird -= dt
	if _bird <= 0.0: _sing(e, night, rain)
	_dog -= dt
	if _dog <= 0.0:
		_dog = randf_range(35.0, 110.0)
		if _ort > .25 and up < 60.0: _voice("hund", e, randf_range(70.0, 160.0), 1.0, -3.0, 26.0)
	if weather == "gewitter":
		_thunder -= dt
		if _thunder <= 0.0: _thunder = randf_range(9.0, 26.0); Sfx.go("donner", null, randf_range(-5.0, 4.0), randf_range(.85, 1.08))
	# Edeka und McDonald's: man merkt, dass dort Leute sind, mehr nicht
	_markt -= dt
	if _markt <= 0.0:
		var auf := hour >= 7.0 and hour < 22.0; var voll := 1.0 if hour > 10.0 and hour < 19.0 else .45; _markt = randf_range(5.0, 16.0) / voll
		if auf and e2.distance_to(PARKPLATZ) < 110.0 and up < 40.0:
			var a := PARKPLATZ + Vector2(randf_range(-24.0, 24.0), randf_range(-14.0, 14.0)); var x := randf(); Sfx.go("einkaufswagen" if x < .5 else ("auto_tuer" if x < .8 else "schiebetuer"), Vector3(a.x, Geo.height(a.x, a.y) + .8, a.y), -5.0, randf_range(.92, 1.08))
	# Glocken
	while not _queue.is_empty() and _queue[0][0] <= _t:
		_bell[_queue.pop_front()[1]].play()

func _look_around(e: Vector3, e2: Vector2) -> void:
	_wald = 0.0
	for f in _forest:
		if f[0].has_point(e2):
			if Geometry2D.is_point_in_polygon(e2, f[1]): _wald = maxf(_wald, f[2])
			else:
				var d := 40.0; var pg: PackedVector2Array = f[1]
				for i in pg.size(): d = minf(d, Geometry2D.get_closest_point_to_segment(e2, pg[i], pg[(i + 1) % pg.size()]).distance_to(e2))
				_wald = maxf(_wald, f[2] * (1.0 - d / 40.0))
	var c := Vector2i(int(floorf(e2.x / 64.0)), int(floorf(e2.y / 64.0))); var n := 0
	for j in range(-1, 2): for i in range(-1, 2): n += int(_cells.get(c + Vector2i(i, j), 0))
	_ort = clampf(n / 40.0, 0.0, 1.0); _offen = clampf(1.0 - _ort * .7 - _wald * .6, 0.0, 1.0)
	# A8: naechster Punkt, daraus Richtung und Pegel
	var best := INF; var at := Vector2.ZERO
	for m in _motorway: var d := m.distance_squared_to(e2); if d < best: best = d; at = m
	if best < INF:
		var d := maxf(sqrt(best), 20.0); _place(_a8, Vector3(at.x, Geo.height(at.x, at.y) + 3.0, at.y), d < 1900.0); _a8.volume_db = 2.0 + 5.0 * clampf((d - 60.0) / 600.0, 0.0, 1.0) - _ort * 4.0
	best = INF
	for w in _wells: var d := w.distance_squared_to(e2); if d < best: best = d; at = w
	_place(_luft, Vector3(LUEFTER.x, Geo.height(LUEFTER.x, LUEFTER.y) + 5.2, LUEFTER.y), e2.distance_squared_to(LUEFTER) < 60.0 * 60.0)
	_place(_brunnen, Vector3(at.x, Geo.height(at.x, at.y) + .8, at.y), best < 70.0 * 70.0)
	best = INF
	for s in _streams:
		for i in s.size() - 1: var q := Geometry2D.get_closest_point_to_segment(e2, s[i], s[i + 1]); var d := q.distance_squared_to(e2); if d < best: best = d; at = q
	_place(_bach, Vector3(at.x, Geo.height(at.x, at.y) + .2, at.y), best < 60.0 * 60.0); _bach.volume_db = -2.0

func _place(p: AudioStreamPlayer3D, pos: Vector3, on: bool) -> void:
	if on:
		p.global_position = pos
		if not p.playing and p.stream: p.play(randf() * p.stream.get_length())
	elif p.playing: p.stop()

func _voice(n: String, e: Vector3, r: float, pitch := 1.0, db := 0.0, us := 9.0, h := 6.0) -> void:
	for v in _voices:
		if v.playing: continue
		var a := randf() * TAU; var x := e.x + cos(a) * r; var z := e.z + sin(a) * r; v.stream = Sfx.stream(n)
		if v.stream == null: return
		v.global_position = Vector3(x, Geo.height(x, z) + randf_range(.6, 1.3) * h, z); v.unit_size = us; v.pitch_scale = pitch * randf_range(.95, 1.05); v.volume_db = db + randf_range(-4.0, 1.0); v.play(); return

func _sing(e: Vector3, night: float, rain: bool) -> void:
	var dawn := exp(-pow((hour - 5.8) / 1.5, 2.0)); var dusk := exp(-pow((hour - 20.3) / 1.2, 2.0)); var act := clampf(.45 + dawn * 1.4 + dusk * .9, 0.0, 2.0) * (1.0 - night) * (.15 if rain else 1.0)
	_bird = randf_range(1.2, 4.5) / maxf(act, .12)
	if night > .7:
		if _wald > .3 and randf() < .3: _voice("eule", e, randf_range(50.0, 130.0), 1.0, 2.0, 22.0, 9.0)
		return
	if act < .1: return
	var w := {amsel = .5 + dawn * 2.0 + dusk * 2.0 + _ort * .5, spatz = _ort * 2.2, meise = .5 + _wald * .5, buchfink = .25 + _wald * 1.3, taube = .2 + _wald * .3 + _ort * .3, kraehe = .15 + _offen * .5}; var sum := 0.0
	for k in w: sum += w[k]
	var x := randf() * sum
	for k in w:
		x -= w[k]
		if x <= 0.0: _voice(k, e, randf_range(12.0, 55.0) * (2.0 if k == "kraehe" else 1.0), 1.0, 2.0, 16.0 if k in ["kraehe", "taube"] else 11.0, 4.0 if k == "spatz" else 9.0); break

# --- Kirchturmuhr -------------------------------------------------------------------------------------------------------------
func _on_time(h: float) -> void:
	var old := hour; hour = fposmod(h, 24.0); var q := int(floorf(hour * 4.0)); var step := fposmod(hour - old, 24.0)
	if _last_q >= 0 and q != _last_q and step < .3: chime(q)
	_last_q = q

## Viertel (0..95) schlagen: Viertelstunden als Zweiklang, zur vollen Stunde danach die Stundenglocke
func chime(q: int, force := false) -> void:
	var now := Time.get_ticks_msec(); var full := q % 4 == 0
	if not force and now - _bell_ms < (60000 if full else 80000): return                    # laeuft die Spielzeit schnell, nicht pausenlos laeuten
	_bell_ms = now; _queue.clear(); var t := _t + .2
	for i in (4 if full else q % 4): _queue.append([t, "glocke_viertel1"]); _queue.append([t + .85, "glocke_viertel2"]); t += 2.3
	if full:
		var n := (q / 4) % 12; t += .9
		for i in (12 if n == 0 else n): _queue.append([t, "glocke_stunde"]); t += 2.1
