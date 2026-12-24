extends SceneTree
## Prueft startklar.gd ohne Bild: Grafikstufe je Karte, Bildschaerfe je Bildschirm, Absturzmerker, Rechnerdaten.   godot --headless --path . --script res://dev/test_startklar.gd
const D := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
const I := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
const KARTEN := [
	["NVIDIA GeForce RTX 4090", D, "hoch"], ["NVIDIA GeForce RTX 5060 Ti", D, "hoch"], ["NVIDIA GeForce RTX 5050", D, "mittel"], ["NVIDIA GeForce RTX 3060", D, "hoch"], ["NVIDIA GeForce RTX 3060 Laptop GPU", D, "mittel"], ["NVIDIA GeForce RTX 4070 Laptop GPU", D, "hoch"], ["NVIDIA GeForce RTX 3050", D, "mittel"],
	["NVIDIA GeForce RTX 2060", D, "mittel"], ["NVIDIA GeForce RTX 2070 SUPER", D, "hoch"], ["NVIDIA RTX A2000", D, "mittel"], ["NVIDIA GeForce GTX 1650", D, "mittel"], ["NVIDIA GeForce GTX 1660 Ti", D, "mittel"], ["NVIDIA GeForce GTX 1080", D, "mittel"], ["NVIDIA GeForce GTX 1050 Ti", D, "niedrig"], ["NVIDIA GeForce GTX 960M", D, "niedrig"],
	["NVIDIA GeForce MX450", D, "niedrig"], ["NVIDIA GeForce GT 1030", D, "niedrig"], ["AMD Radeon RX 570 Series", D, "mittel"], ["Radeon RX 580 Series", D, "mittel"], ["AMD Radeon RX 550", D, "niedrig"], ["AMD Radeon RX 6400", D, "niedrig"], ["AMD Radeon RX 6600", D, "mittel"], ["AMD Radeon RX 6700 XT", D, "hoch"], ["AMD Radeon RX 7800 XT", D, "hoch"], ["AMD Radeon RX 9070 XT", D, "hoch"],
	["AMD Radeon RX 6600M", D, "mittel"], ["AMD Radeon(TM) Graphics", I, "niedrig"], ["AMD Radeon 780M Graphics", I, "niedrig"], ["Intel(R) UHD Graphics 630", I, "niedrig"], ["Intel(R) Iris(R) Xe Graphics", I, "niedrig"], ["Intel(R) Arc(TM) A770 Graphics", D, "mittel"], ["Intel(R) Arc(TM) B580 Graphics", D, "mittel"], ["Intel(R) Arc(TM) A380 Graphics", D, "niedrig"],
	["llvmpipe (LLVM 20.1.2, 256 bits)", RenderingDevice.DEVICE_TYPE_CPU, "niedrig"], ["Microsoft Basic Render Driver", RenderingDevice.DEVICE_TYPE_CPU, "niedrig"], ["Irgendeine neue Karte", D, "mittel"], ["", RenderingDevice.DEVICE_TYPE_OTHER, "mittel"]]
var fails := 0
func ok(n: String, c: bool, i := "") -> void:
	if not c: fails += 1
	print("   %s %s %s" % ["OK    " if c else "FEHLER", n, i])
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var S: Script = load("res://scripts/core/startklar.gd"); var g := root.get_node("Game")
	for k: Array in KARTEN: var s: String = S.stufe_fuer(k[0], k[1]); ok(k[0], s == k[2], s if s == k[2] else "%s statt %s" % [s, k[2]])
	for q: Array in [[Vector2i(1920, 1080), 1.0], [Vector2i(2560, 1440), 1.0], [Vector2i(3840, 2160), .65], [Vector2i(1366, 768), 1.0], [Vector2i(3440, 1440), .85], [Vector2i.ZERO, 1.0]]: ok("Schaerfe %s" % q[0], is_equal_approx(S.schaerfe_fuer(q[0]), q[1]), str(S.schaerfe_fuer(q[0])))
	var alt := {}; for f: String in [g.SETTINGS, S.MERKER]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	S.ort("laden"); ok("ohne Bild kein Merker", not FileAccess.file_exists(S.MERKER) or alt[S.MERKER] != null); S.merker_immer = true
	S.ort("laden"); S.letztes_ende = ""; S.anfang(); ok("Absturz beim Laden erkannt", S.letztes_ende == "laden"); ok("abgesicherter Start", g.settings.preset == "niedrig" and not g.settings.fullscreen and not g.settings.stufe_auto)
	S.ort("fahrt"); S.letztes_ende = ""; g.settings = g.default_settings(); S.anfang(); ok("Absturz beim Fahren: Grafik bleibt", S.letztes_ende == "fahrt" and g.settings.preset == "hoch")
	S.ort(""); S.letztes_ende = ""; S.anfang(); ok("sauber beendet", S.letztes_ende == ""); S.ort(""); ok("Merker weg", not FileAccess.file_exists(S.MERKER))
	var r := "\n".join(S.rechner()); ok("Rechnerdaten ohne Namen und Pfade", not r.contains("/home") and not r.contains("\\Users") and not r.contains(OS.get_environment("USER") if OS.get_environment("USER") != "" else "#"))
	push_error("Absichtlicher Fehler fuer die Zaehlung"); ok("Fehler werden gezaehlt", S.zaehler.fehler >= 1, str(S.zaehler.liste.keys()))
	var n: Node = S.new(); root.add_child(n); g.settings = g.default_settings(); g.settings.stufe_auto = true; g.fluechtig = true; n._menue = false; n._warte = 0.0
	for i in 2000: n.messen(1.0 / 60.0)
	ok("60 Bilder/s: Stufe bleibt", g.settings.preset == "hoch" and g.settings.stufe_auto); for i in 1200: n.messen(1.0 / 60.0)
	ok("danach steht die Stufe fest", not g.settings.stufe_auto and g.settings.preset == "hoch"); g.settings.stufe_auto = true; n._gut = 0
	for i in 400: n.messen(1.0 / 60.0 if i % 9 else .3)
	ok("einzelne Haenger zaehlen nicht", g.settings.preset == "hoch"); n._neu(0.0); for i in 180: n.messen(1.0 / 20.0)
	ok("20 Bilder/s: eine Stufe runter", g.settings.preset == "mittel", g.settings.preset); for i in 2000: n.messen(1.0 / 20.0)
	ok("bleibt langsam: niedrig und groeber", g.settings.preset == "niedrig" and is_equal_approx(g.settings.render_scale, .6) and not g.settings.stufe_auto, "%s %.2f" % [g.settings.preset, g.settings.render_scale]); g.fluechtig = false
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	print("%d Fehler" % fails); quit(fails)
