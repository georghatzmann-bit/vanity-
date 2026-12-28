extends SceneTree
## Bleibt das Bild fuer immer stehen, wenn der Laden im Hintergrund ein Moped backt und das Spiel dabei auf eine andere Hintergrundarbeit wartet? (core/faeden.gd)
## Nachgestellt: Alle Plaetze fuer Hintergrundarbeit sind mit Netz-Arbeit belegt, die beim Hauptfaden nachfragt. Dahinter steht eine kleine Aufgabe an, und der Hauptfaden wartet auf sie.
## Aufruf: godot --headless --path . --script res://dev/test_faeden.gd [-- --alt]     --alt = so wie frueher warten: muss haengen, der Waechter beendet das nach 6 s mit 3
var fehl := 0; var zahl := 0; var fertig := false
func ok(n: String, g: bool, i := "") -> void: zahl += 1; fehl += int(not g); print(("gut   " if g else "FEHLER ") + n + "  " + i)
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var alt := "--alt" in OS.get_cmdline_user_args(); var F: GDScript = load("res://scripts/core/faeden.gd"); var wache := Thread.new(); wache.start(_wache)
	var k := SphereMesh.new(); k.radial_segments = 48; k.rings = 24; var netz := ArrayMesh.new(); netz.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, k.get_mesh_arrays()); await process_frame
	for lauf in 3:
		var auf: Array[int] = []; for i in OS.get_processor_count() + 2: auf.append(WorkerThreadPool.add_task(_backe.bind(netz), false, "backen"))
		var hin := [false]; var klein := WorkerThreadPool.add_task(func() -> void: hin[0] = true, false, "klein"); var t := Time.get_ticks_msec()
		if alt: WorkerThreadPool.wait_for_task_completion(klein)
		else: F.warte(klein)
		ok("Lauf %d: kleine Aufgabe hinter der Netz-Arbeit kommt dran" % (lauf + 1), hin[0], "%d ms" % (Time.get_ticks_msec() - t)); for a in auf: F.warte(a)
	# aus einem anderen Faden warten (Speichern beim Beenden): fragt den Grafikserver nicht, wartet nur
	var n := WorkerThreadPool.add_task(func() -> void: OS.delay_msec(40), false, "nebenbei"); var th := Thread.new(); th.start(F.warte.bind(n)); th.wait_to_finish(); ok("Warten aus einem Nebenfaden", true)
	F.warte(-1); ok("Ohne Auftrag kehrt es sofort zurueck", true)
	fertig = true; wache.wait_to_finish(); print("ERGEBNIS faeden: %d gut, %d rot" % [zahl - fehl, fehl]); quit(mini(fehl, 100))
static func _backe(m: ArrayMesh) -> void: for i in 60: var s := SurfaceTool.new(); s.append_from(m, 0, Transform3D.IDENTITY); s.commit_to_arrays()
func _wache() -> void:
	for i in 600 if not "--alt" in OS.get_cmdline_user_args() else 60: OS.delay_msec(100); if fertig: return
	print("FEHLER haengt: Hauptfaden und Nebenfaden warten aufeinander"); OS.kill(OS.get_process_id())
