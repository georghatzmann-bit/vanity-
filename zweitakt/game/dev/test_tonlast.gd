extends SceneTree
## TON-LAST: ganzes Spiel ohne Bild, viel Verkehr, Verfolgungsjagd. Zaehlt, wie oft der Tonserver neue Lautstaerken bekommt, und wie viele Toene laufen.
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --script res://dev/test_tonlast.gd -- [--sek=60] [--grenze=0 (Bilder/s, 0 = ohne)] [--wer] [--klang=ninja (Motorklang der Ninja am Startmoped)]
## Warum: Godot 4.7 legt bei JEDER neuen Lautstaerke einen Speicherblock an und loescht den alten zwei Bilder spaeter. Liest der Tonfaden gerade darin, stuerzt das Spiel ab.
## Ein AudioStreamPlayer macht das je Zuweisung, ein laufender AudioStreamPlayer3D von selbst je Physiktakt. Je Sekunde soll die Zahl darum klein bleiben.
var g: Node; var main: Node; var sek := 60.0; var _z2 := 0; var _alle := 0; var _z3 := 0; var _t0 := 0; var _b := 0; var _max3 := 0; var _name := ""; var _l2: Array[AudioStreamPlayer] = []; var _l3: Array[AudioStreamPlayer3D] = []; var _alt := {}; var _wer := {}; var gas := false
func _initialize() -> void: _run.call_deferred()
func _wert(k: String, v: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with(k + "="): return a.get_slice("=", 1)
	return v
func _merke(n: Node) -> void:
	if n is AudioStreamPlayer: _l2.append(n)
	elif n is AudioStreamPlayer3D: _l3.append(n)
func _weg(n: Node) -> void:
	if n is AudioStreamPlayer: _l2.erase(n)
	elif n is AudioStreamPlayer3D: _l3.erase(n)
func _bild() -> void:
	_b += 1
	for p in _l2: if p.playing: _alle += 1; if _alt.get(p, 999.0) != p.volume_db: _z2 += 1; _alt[p] = p.volume_db
## Vor dem Takt eingeschaltet UND nach dem Tonwaechter noch an: dann rechnet Godot diesen Ton in diesem Takt neu aus. Stille (Reichweite 1,5 cm) zaehlen nicht
var _an := {}
func _vor_takt() -> void:
	_an.clear(); for p in _l3: if p.is_physics_processing_internal(): _an[p] = true
class Zaehler extends Node:
	var t: SceneTree
	func _init() -> void: process_physics_priority = -900; process_mode = Node.PROCESS_MODE_ALWAYS
	func _physics_process(_d: float) -> void: t._takt()
func _takt() -> void:
	var n := 0
	for p in _l3:
		if not p.playing or p.max_distance == .015625: continue
		n += 1; if _an.has(p) and p.is_physics_processing_internal(): _z3 += 1; var w := str(p.get_path()).trim_prefix("/root/main/"); _wer[w] = _wer.get(w, 0) + 1
	_max3 = maxi(_max3, n)
func _abschnitt(n: String) -> void:
	var s := maxf((Time.get_ticks_msec() - _t0) * .001, .001)
	if _name != "": print("[Tonlast] %-9s %4.0f s, %4.0f Bilder/s | ohne Ort: %5.0f/s neu, %6.0f/s wenn jedes Bild gesetzt | 3D: %5.0f/s, hoechstens %d zugleich" % [_name, s, _b / s, _z2 / s, _alle / s, _z3 / s, _max3])
	if _name != "" and OS.get_cmdline_user_args().has("--wer"):
		var k := _wer.keys(); k.sort_custom(func(a: String, b: String) -> bool: return _wer[a] > _wer[b])
		for i in mini(24, k.size()): print("      %5.0f/s  %s" % [_wer[k[i]] / s, k[i]])
	_name = n; _t0 = Time.get_ticks_msec(); _b = 0; _z2 = 0; _z3 = 0; _alle = 0; _max3 = 0; _wer = {}
func bis(s: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < e: await process_frame; if c.is_valid() and c.call(): return true
	return false
func _run() -> void:
	node_added.connect(_merke); node_removed.connect(_weg); process_frame.connect(_bild); physics_frame.connect(_vor_takt); var za := Zaehler.new(); za.t = self; root.add_child(za)
	Engine.max_fps = int(_wert("--grenze", "0")); sek = float(_wert("--sek", "60")); g = root.get_node("Game"); g.fluechtig = true
	g.settings.traffic = 1.0; g.settings.polizei = "hart"; g.settings.hilfe_gefragt = true; g.settings.fps_grenze = Engine.max_fps
	main = load("res://scenes/main.tscn").instantiate(); main.name = "main"; root.add_child(main); _abschnitt("Laden")
	if not await bis(110.0, func() -> bool: return main.ui != null and main.ui.offen("menue") and main.ui._laden == null): print("[Tonlast] FEHLER: Menue kam nicht"); quit(2); return
	_abschnitt("Menue"); await bis(minf(sek * .3, 30.0))
	_abschnitt("Start"); main.ui.los(main.ui.start_new)
	if not await bis(40.0, func() -> bool: return main.ui.im_spiel and is_instance_valid(g.player)): print("[Tonlast] FEHLER: Spiel startet nicht"); quit(2); return
	await bis(2.0); if main.mod.get("missions"): main.mod.missions.abort()
	_vk = main.world.sys.life.verkehr if main.world.sys.get("life") else null; process_frame.connect(_verkehrston)
	_motor(); _abschnitt("Fahrt"); var st: Node = load("res://dev/tonlast_fahrer.gd").new(); st.main = main; main.add_child(st)
	await bis(sek * .35); _abschnitt("Jagd"); var po: Node = main.world.sys.life.police if main.world.sys.get("life") else null
	var e := Time.get_ticks_msec() + int(sek * 350.0); var jagden := 0
	while Time.get_ticks_msec() < e:
		if po and po.phase == po.Ph.STREIFE and not g.player.st.crashed: _hole(po); jagden += 1
		await bis(3.0)
	print("[Tonlast] Jagden %d, Phase %s, gefahren %.0f m, Verkehr %d Wagen" % [jagden, str(po.phase) if po else "-", st._km, main.world.sys.life.verkehr.wagen.size()]); _abschnitt("Ende"); await bis(.5); print("[Tonlast] OHNE ABSTURZ"); quit(0)
## Ohne Bild laesst verkehr.gd auch die Autotoene weg: hier von Hand, jedes Bild wie im Spiel
var _vk: Node
func _verkehrston() -> void:
	var c := root.get_camera_3d(); if _vk and c and not _vk.bilder: _vk.kamera = c.global_position; _vk._toene(root.get_process_delta_time())
## Ohne Bild legt bike.gd keinen Motorklang an, hier soll er aber mitzaehlen
func _motor() -> void:
	var b: Node3D = g.player; if b.audio == null: b.audio = load("res://scripts/audio/engine_audio.gd").new(); b.add_child(b.audio); b.audio.set_meta("sofort", true); var k := _wert("--klang", str(b.cfg.bike)); b.audio.setup(k, g.start_config(k) if k == "ninja" else b.cfg)
## Streife hinter das Moped stellen und losjagen
func _hole(po: Node) -> void:
	if po.wagen.is_empty(): return                                                       # seit 0.2.2 ist nicht immer eine Streife da
	var b: Node3D = g.player; for i in po.wagen.size(): po._aufsetzen(po.wagen[i], Vector2(b.global_position.x + 25.0 * (i + 1), b.global_position.z + 10.0))
	po._erster = po.wagen[0]; po.akte.assign([{id = "tempo", text = "zu schnell", schwere = 3, wert = 40.0, limit = 50.0, kmh = 93.0}]); po._grund = po.grund(); po._verfolgen()
