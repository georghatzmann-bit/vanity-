extends SceneTree
## Haengt nach dem Laden noch etwas? Baut eine kleine Welt, laesst core/vorzeichnen.gd laufen und holt danach alles hervor, was in der Fahrt neu auftaucht.
## Jede Shader-Fassung, auf die ein Bild warten muss, zaehlt als Fehler.   tools/run.sh 480x270 --script res://dev/test_vorzeichnen.gd -- --voll [--sys=sky,fx] [--ohne] [--stufe=hoch]
##   --nur=_teilchen,_wetter   nur diese Schritte vorzeichnen und danach nur diese pruefen (der Software-Renderer braucht fuer alles ueber zehn Minuten)
##   --ohne   ohne Vorzeichnen (zeigt, wie es vorher war)
var S: Script
var _alt := 0; var summe := 0
func _initialize() -> void: _run.call_deferred()
func _zahl() -> Array:
	var l := []; for m: int in [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]: l.append(int(Performance.get_monitor(m)))
	return l
func _da(n: String) -> bool: return S.wert("--nur") == "" or n in S.wert("--nur").split(",")
func _schau(was: String, bilder := 4) -> void:
	var u := Time.get_ticks_msec(); var lang := 0; for i in bilder: var v := Time.get_ticks_msec(); await process_frame; lang = maxi(lang, Time.get_ticks_msec() - v)
	var z: int = S.uebersetzt(); summe += z - _alt; print("   %s %-26s %3d neue Fassungen, längstes Bild %d ms, %s" % ["OK    " if z == _alt else "FEHLER", was, z - _alt, lang, _zahl()]); _alt = z
func _run() -> void:
	S = load("res://scripts/core/startklar.gd"); var G := root.get_node("Game"); var ev := root.get_node("Events"); var st: String = S.wert("--stufe", "hoch"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.fullscreen = false; G.settings.preset = st; G.settings.stufe_auto = true; G.settings.auto_stand = {stufe = st, hoechste = "hoch", bild = .7, spar = 0, welt = 0}; S._uebernehme(G.settings)
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); var cam := Camera3D.new(); cam.far = 6000; cam.near = .05; cam.fov = 68; root.add_child(cam); cam.make_current(); G.camera = cam
	root.disable_3d = true; await w.build(Array(S.wert("--sys", "sky,fx").split(","))); root.disable_3d = false; w.sys.sky.uhr_an(false); G.world = w; var hoehe: float = root.get_node("Geo").height(2, 986); cam.look_at_from_position(Vector3(2, hoehe + 2.0, 986), Vector3(-30, hoehe + 2.5, 925))
	for i in 4: await process_frame
	if not S.arg("--ohne"): var v: Node = load("res://scripts/core/vorzeichnen.gd").new(); root.add_child(v); v.nur = PackedStringArray(S.wert("--nur").split(",", false)); await v.laufen()
	for i in 6: await process_frame
	_alt = S.uebersetzt(); print("Vorbereitet: ", _zahl(), "  Videospeicher %d MB" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)); var h: Node = w.sys.sky; var vor := cam.global_position - cam.global_basis.z * 4.0; await _schau("nichts Neues")
	if _da("_moped"): for id: String in ["s51", "schwalbe", "sr50"]: var m: Node3D = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(m); m.setup(id, G.stock_config(id)); m.global_position = vor + Vector3.DOWN; await _schau("Moped " + id); m.queue_free()
	if _da("_fahrer"):
		var f: Node3D = load("res://scripts/bike/rider.gd").new(); root.add_child(f); f.setup("fahrer", null); f.global_position = vor + Vector3.DOWN; await _schau("Fahrer")
	if _da("_auto"): for a: String in ["streife", "bus", "kombi"]: var n: Node3D = load("res://scripts/life/fahrzeug.gd").new(); root.add_child(n); n.setup(a); n.global_position = vor + Vector3.DOWN * 2.0; await _schau("Auto " + a); n.queue_free()
	if _da("_streife"):                                                       # wie im Spiel: erst ohne, dann mit Blaulicht und Leuchtschrift
		var po: Node3D = load("res://scripts/core/vorzeichnen.gd").Attrappe.new(); root.add_child(po); po.global_position = vor + Vector3.DOWN; var pa: RefCounted = load("res://scripts/life/police_auto.gd").new(); pa.baue(po); await _schau("Streife faehrt vorbei")
		pa.sonder(true); pa.leuchten(true, true, true, false, false, false); pa.blaulicht(1.0, .0); await _schau("Blaulicht"); pa.anzeige("STOP"); await _schau("Anhaltesignal STOP"); po.queue_free()
	if _da("_marker"):
		var mk: Node3D = load("res://scripts/jobs/marker.gd").make("flagge", Color.ORANGE, "Ziel"); root.add_child(mk); mk.global_position = vor; await _schau("Marker")
	if _da("_teilchen"):
		w.sys.fx.explosion(vor); w.sys.fx.wasser(vor, Vector3.ZERO, 20); for i in 8: w.sys.fx.spur("x", vor + Vector3(.3 * i, -1.5, 0), Vector3.UP, Vector3.RIGHT, .1, .8)
	if _da("_teilchen"): await _schau("Explosion, Wasser, Spuren", 6)
	if _da("_wetter"): ev.weather_changed.emit("gewitter" if h.WETTER.has("gewitter") else "regen"); h.sofort(); await _schau("Regen", 6); h.wfx.blitzstrahl(Vector3(0, .3, -1), 1500.0); await _schau("Blitz"); ev.time_changed.emit(23.0); h.sofort(); await _schau("Nacht", 6)
	for l: Light3D in [OmniLight3D.new(), SpotLight3D.new()]: l.shadow_enabled = true; root.add_child(l); l.global_position = vor + Vector3.UP; await _schau("Lampe mit Schatten")
	ev.weather_changed.emit("klar"); ev.time_changed.emit(12.0); h.sofort(); await _schau("Tag"); for s: String in ["mittel", "niedrig", "mittel", "hoch"]: h.preset = s; h.umstellen(); await _schau("Stufe " + s, 5)
	for i in 4: S.spar = i + 1; h.umstellen(); await _schau("gespart %d" % (i + 1))
	S.spar = 0; S.bild = .6; h.schaerfe(); await _schau("Auflösung 60 %")
	print("%d Fassungen zu spät" % summe); quit(mini(summe, 99))
