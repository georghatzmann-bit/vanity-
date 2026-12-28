extends Node
## VORLAUF: laesst die Grafikkarte alles uebersetzen, WAEHREND die Stadt laedt, statt alles auf einmal in einem Bild danach (das stand auf langsamen Rechnern minutenlang, und
## Godot schaltet unter Windows die Meldung "Keine Rueckmeldung" ab: So ein Fenster sieht tot aus und wird im Task-Manager abgewuergt).
## Wie: Godot uebersetzt im Hintergrund, sobald irgendein 3D-Fensterchen zeichnet, auch fuer Dinge, die gerade unsichtbar sind. Warten muss es nur, wenn etwas Unfertiges ins Bild kommt.
## Darum laeuft ab dem ersten Ladebild ein leeres Fensterchen (32 Punkte) mit, das alles verlangt, was die Stufen dieses Rechners brauchen. main.gd legt es an und wartet mit warten(),
## bevor die Stadt zum ersten Mal gezeichnet wird: Der Ladeschirm laeuft weiter und zaehlt mit.
## Gezeichnet wird das Fensterchen nur, wenn gerade kein Shader-Text mehr uebersetzt wird: Sonst wartet der Hauptfaden doch wieder darauf (gemessen: bis zu einer Minute je Bild).
## Gemessen auf Software-Grafik (dev/vorlauf_studio.gd): Ohne Vorlauf wartet das erste Stadtbild auf 37 Fassungen, mit Vorlauf auf keine. In Sekunden sieht man das nur auf echten Karten: Software-Vulkan
## uebersetzt erst beim Zeichnen zu Ende, da steht das erste Bild so oder so.
## Fertig oder nicht: Der Vorrat arbeitet der Reihe nach. Ein leerer Auftrag hinten angestellt ist also erst dran, wenn alles davor dran war (_marke).
const Startklar := preload("res://scripts/core/startklar.gd")
const ORDNER := ["res://shaders/", "res://scripts/jobs/", "res://scripts/missions/"]          ## wie core/vorzeichnen.gd
const RUHE := 150000                       ## so lange darf nichts vorangehen, dann geht es trotzdem weiter
var _vp: SubViewport; var _dateien: Array = []; var _halte: Array = []
var _roh := -1                             ## Marke hinter den Shader-Texten (dringende Auftraege)
var _marken: Array = []                    ## [Marke, Fassungen bis dahin] hinter den Fassungen (Auftraege nebenher)
var _da := 0; var _zuletzt := 0; var _leer := 0; var _bild := 0
var _satt := false; var _fragen := 0; var _menge := 1          ## _satt: die letzte Marke musste warten; _menge: so viele Dateien auf einmal

static func braucht() -> int:              ## hoechste Stufe, die hier vorkommen kann: 0 niedrig .. 3 ultra
	if Startklar.mobil(): return 0
	var s: Dictionary = Game.settings; var a: Variant = s.get("auto_stand"); var n := str((a as Dictionary).get("hoechste", "hoch")) if Startklar.auto() and a is Dictionary else str(s.get("preset", "hoch"))
	return maxi(0, Startklar.Regler.STUFEN.find(n))
func _init() -> void: name = "vorlauf"; process_mode = Node.PROCESS_MODE_ALWAYS
func _ready() -> void:
	var st := braucht(); _vp = SubViewport.new(); _vp.size = Vector2i(32, 32); _vp.own_world_3d = true; _vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; _vp.positional_shadow_atlas_size = 256; _vp.positional_shadow_atlas_16_bits = true
	_vp.use_taa = st > 0 and RenderingServer.get_video_adapter_type() != RenderingDevice.DEVICE_TYPE_CPU          # ab mittel laeuft FSR 2: das braucht Bewegungsvektoren, TAA verlangt dieselben Fassungen (world/sky.gd viewport_anwenden, auf Software-Grafik nie)
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.ssao_enabled = st > 0; e.ssr_enabled = st > 2; var we := WorldEnvironment.new(); we.environment = e; _vp.add_child(we)
	var c := Camera3D.new(); c.position.z = 2.0; _vp.add_child(c); var b := MeshInstance3D.new(); b.mesh = BoxMesh.new(); b.material_override = StandardMaterial3D.new(); _vp.add_child(b)
	for i in 3: var l: Light3D = OmniLight3D.new() if i < 2 else SpotLight3D.new(); l.shadow_enabled = i != 1; l.position.z = 1.0; _vp.add_child(l)
	# Kein Spiegelbild (ReflectionProbe) hier: Es legt fuer jede Welt einen eigenen grossen Bildvorrat an. Darum kuemmert sich vorzeichnen.gd _lichter()
	add_child(_vp); c.make_current()
	for o: String in ORDNER:
		for f: String in ResourceLoader.list_directory(o): if f.ends_with(".gdshader"): _dateien.append(o + f)
func _process(_d: float) -> void:
	while not _marken.is_empty() and WorkerThreadPool.is_task_completed(_marken[0][0]): var m: Array = _marken.pop_front(); WorkerThreadPool.wait_for_task_completion(m[0]); _da = m[1]
	_bild += 1
	if _roh >= 0:                          # 2. Sind die Texte aller Shader uebersetzt? Vorher zu zeichnen hiesse: der Hauptfaden wartet darauf, das Bild steht
		if not WorkerThreadPool.is_task_completed(_roh): _satt = true; return
		WorkerThreadPool.wait_for_task_completion(_roh); _roh = -1; _fragen += 1
		if _satt and _fragen < 200: _satt = false; _roh = _marke(true); _menge = 1; return          # es war viel zu tun, vielleicht kam inzwischen Neues: noch einmal hinten anstellen, bis die Marke sofort dran ist
		_satt = false; _fragen = 0; _vp.render_target_update_mode = SubViewport.UPDATE_ONCE; _bild = 0; return          # 3. einmal zeichnen: Jetzt stellt Godot alles Neue an
	if _bild < 3: return
	var n := Startklar.shader(); _leer = 0 if n > _zuletzt or not _dateien.is_empty() else _leer + 1          # 4. Marke hinter das Neue
	if n > _zuletzt: _zuletzt = n; _marken.append([_marke(false), n])
	# 1. Die naechsten Shader-Dateien als unsichtbare Kaestchen: dann ist auch uebersetzt, was erst im Laden, bei Regen oder auf dem Handy vorkommt. Geht es schnell (alles schon im Vorrat), immer mehr auf einmal
	for i in mini(_menge, _dateien.size()):
		var s: Shader = load(_dateien.pop_back()); _halte.append(s)
		if s and s.get_mode() == Shader.MODE_SPATIAL: var m := ShaderMaterial.new(); m.shader = s; var k := MeshInstance3D.new(); k.mesh = BoxMesh.new(); k.material_override = m; k.visible = false; _vp.add_child(k)
	_menge = mini(_menge * 2, 32); _roh = _marke(true)
static func _marke(dringend: bool) -> int: return WorkerThreadPool.add_task(func() -> void: pass, dringend, "Vorlauf")
func offen() -> int: return maxi(0, _zuletzt - _da)
## Bis alles uebersetzt ist, was bis jetzt da ist. Meldet dem Ladeschirm, wie weit es ist. Haengt nie: geht RUHE ms lang nichts voran, geht es trotzdem weiter
func warten(welt: Node, von: float, bis: float) -> void:
	var t := Time.get_ticks_msec(); var seit := t; var stand := _da - _dateien.size(); var ab := _da; _leer = 0
	while (_leer < 2 or not _marken.is_empty()) and Time.get_ticks_msec() - seit < RUHE:
		if _da - _dateien.size() != stand: stand = _da - _dateien.size(); seit = Time.get_ticks_msec()
		var j := Time.get_ticks_msec(); if j - t > 700 and welt: welt.melde("Grafik wird vorbereitet, %d von %d. Das dauert nur beim ersten Mal" % [_da, maxi(_zuletzt, _da)], lerpf(von, bis, float(_da - ab) / maxf(1.0, _zuletzt - ab)))
		await get_tree().process_frame
	print("[Grafik] Vorlauf: %d Fassungen, noch %d ms gewartet%s" % [_da, Time.get_ticks_msec() - t, "" if _marken.is_empty() else ", %d offen" % offen()])
func _exit_tree() -> void:
	if _roh >= 0: WorkerThreadPool.wait_for_task_completion(_roh); _roh = -1
	for m: Array in _marken: WorkerThreadPool.wait_for_task_completion(m[0])
	_marken.clear()
