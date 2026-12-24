extends SceneTree
## ZEITMESSER: das ganze Spiel ohne Bild, Menue und Fahrt durch den Ort mit Verkehr. Sagt, was wie viel Rechenzeit braucht und wo es haengt.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/zeitmesser.gd -- [Schalter] </dev/null
##   --menue=6 --fahrt=60     Sekunden Spielzeit (0 = weglassen)          --tempo=60   km/h auf der Schiene          --verkehr=0.7
##   --autopilot              echte Physik mit Gas und Lenkung statt Schiene (jeder Lauf etwas anders)
##   --profil                 Zeit je Funktion (davor zusaetzlich die Godot-Schalter  -d --ignore-error-breaks); bremst alles, nur die Anteile zaehlen
##   --aus=life,props,jobs    Teilsysteme anhalten (Name in world.sys, main.mod oder Kind von life): der Unterschied zum vollen Lauf ist ihr Preis
##   --bildkosten             mit Bild (tools/run.sh 640x360): Zeichenaufrufe und Prozessorzeit fuers Zeichnen an festen Orten, je Teilsystem (Unterschied ohne es)
##   --knoten                 Stoppuhr je Knoten (ruft _process/_physics_process selbst auf): Tabelle und Schuldige je Haenger, ohne dass etwas bremst
##   --haenger=25             Bilder ueber so viel ms einzeln nennen          --baum=1 Knoten zaehlen
##   --ereignisse             waehrend der Fahrt: Tageszeit, neuer Tag, Speichern, Regen, Handy, Karte, Auftrag (alle 4 s eins; mit --haenger=8 lesen)
##   --kamera                 Kameraspruenge ueber 8 m melden                 --zeilen=20 Laenge der Tabellen
## --fixed-fps 60: jedes Bild ist genau 1/60 s Spielzeit, egal wie schnell der Rechner ist. Gemessen wird Uhrzeit; dreimal messen, der kleinste Wert gilt.
var Strecke: GDScript                    # erst spaeter laden: beim Uebersetzen dieses Skripts gibt es die Autoloads noch nicht
const ZIELE := [Vector2(-155, 499), Vector2(489, -1212), Vector2(-270, 1240), Vector2(632, 807), Vector2(15, 975)]

class Uhr extends Node:
	var c := Callable()
	func _process(d: float) -> void: c.call(0, d)
	func _physics_process(d: float) -> void: c.call(1, d)

var main: Node; var G: Node
var _tp := 0; var _tp1 := 0; var _tb := 0; var _tb1 := 0                     # Zeitpunkte: Schritt Anfang/Ende der Skripte, Bild Anfang/Ende der Skripte
var _misst := false; var _wo := ""
var _s_skript := PackedFloat32Array(); var _s_motor := PackedFloat32Array(); var _b_skript := PackedFloat32Array(); var _bild := PackedFloat32Array(); var _hg := []
var _haenger := 25.0; var _rahmen := 0
var _pts := PackedVector2Array(); var _i := 0; var _f := 0.0; var _ziel := 0; var _auto := false; var _faehrt := false; var _tempo := 16.67; var _steht := 0.0; var _weg := 0.0; var _pro_schritt := 0

func _init() -> void: los.call_deferred()
func _an(n: String) -> bool: return OS.get_cmdline_user_args().has("--" + n)
func _w(n: String, def: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return a.trim_prefix("--" + n + "=")
	return def
static func _faden_ms() -> PackedFloat64Array:          # reine Rechenzeit [Hauptfaden, alle Faeden] in ms (Schrittweite 10 ms)
	var r := PackedFloat64Array(); var id := OS.get_process_id()
	for p: String in ["/proc/%d/task/%d/stat" % [id, id], "/proc/%d/stat" % id]: var fa := FileAccess.open(p, FileAccess.READ); var t := fa.get_line() if fa else ""; var w := t.substr(t.rfind(")") + 2).split(" "); r.append((float(w[11]) + float(w[12])) * 10.0 if w.size() > 12 else 0.0)
	return r

func los() -> void:
	Strecke = load("res://scripts/jobs/strecke.gd"); G = root.get_node("Game"); G.fluechtig = true; G.leer(); G.settings = G.default_settings(); G.settings.traffic = float(_w("verkehr", "0.7")); G.settings.preset = _w("stufe", "hoch"); _haenger = float(_w("haenger", "25")); _tempo = float(_w("tempo", "60")) / 3.6; _auto = _an("autopilot")
	seed(4711); var t := Time.get_ticks_msec(); main = load("res://scripts/core/main.gd").new(); main.name = "Main"; root.add_child(main)
	while main.ui == null or not main.ui.offen("menue") or main.ui._laden != null: await process_frame
	print("[Zeit] Menue nach %.1f s" % ((Time.get_ticks_msec() - t) * .001))
	var a := Uhr.new(); a.name = "UhrAnfang"; a.process_mode = Node.PROCESS_MODE_ALWAYS; a.process_priority = -100000; a.process_physics_priority = -100000; a.c = _anfang; root.add_child(a)
	var z := Uhr.new(); z.name = "UhrEnde"; z.process_mode = Node.PROCESS_MODE_ALWAYS; z.process_priority = 100000; z.process_physics_priority = 100000; z.c = _ende; root.add_child(z)
	for n: String in _w("aus", "").split(",", false): _anhalten(n)
	if _an("bildkosten"): await _bildkosten(); quit(); return
	var m := float(_w("menue", "6")); if m > 0.0: await _sek(3.0); await _abschnitt("MENUE", m)
	var f := float(_w("fahrt", "60"))
	if f > 0.0:
		main.ui.los(main.ui.start_new)
		while not main.ui.im_spiel or not is_instance_valid(G.player): await process_frame
		await _sek(1.0); if main.mod.get("missions"): main.mod.missions.abort()
		for n: String in _w("aus", "").split(",", false): _anhalten(n)
		await _sek(1.0); _weiter(); _faehrt = true; await _sek(float(_w("vorlauf", "8")))
		if _an("ereignisse"): _ereignisse()
		await _abschnitt("FAHRT", f); _faehrt = false; print("[Zeit] gefahren %.0f m" % _weg)
	if _an("ende_menue"): main.ui.los(main.ui.quit_to_menu); await _sek(5.0); await _abschnitt("MENUE DANACH", 4.0)
	quit()

## Alles, was im Spiel nebenbei passiert und haengen koennte, alle 4 Sekunden eins
func _ereignisse() -> void:
	var ev := root.get_node("Events"); var j: Node = main.mod.get("jobs"); var ui: Node = main.ui
	var uhr := func(h: float) -> void: G.state.hour = h; ev.time_changed.emit(h)
	var L := [["Abend", uhr.bind(18.01)], ["neuer Tag", uhr.bind(23.9999)], ["frueh", uhr.bind(5.1)], ["Speichern", G.save], ["Regen", func() -> void: ev.weather_changed.emit("regen")], ["klar", func() -> void: ev.weather_changed.emit("klar")],
		["Handy auf", ui.open_phone], ["Handy zu", ui.zurueck], ["Handy noch einmal", ui.open_phone], ["Handy zu", ui.zurueck], ["Karte auf", ui.open_map], ["Karte zu", ui.zurueck], ["Pause auf", ui.pause], ["Pause zu", ui.zurueck],
		["Auftrag annehmen", func() -> void: var b: Array = j.board().filter(func(o: Dictionary) -> bool: return o.dabei); if b.size(): j.start_auftrag(b[0])]]
	for e: Array in L: await _sek(4.0); print("[Zeit]     Bild %5d: EREIGNIS %s" % [_rahmen, e[0]]); (e[1] as Callable).call()
func _sek(s: float) -> void:
	for i in int(s * 60.0): await process_frame
# ------------------------------------------------------------------ Stoppuhr je Knoten
var _kn := [[], []]; var _kz := {}; var _kb := {}; var _knoten := false
func _kn_an() -> void:
	if _knoten: return
	_knoten = true; node_added.connect(func(n: Node) -> void: if n.get_script() and not n is CanvasItem: _kn_dazu.call_deferred(n))
	for n: Node in main.find_children("*", "", true, false): if n.get_script() and not n is CanvasItem: _kn_dazu(n)
func _kn_dazu(n: Node) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree() or n is Uhr: return
	var q: String = (n.get_script() as GDScript).source_code
	if n.is_processing() and not q.contains("set_process("): n.set_process(false); _kn[0].append(n)
	if n.is_physics_processing() and (not q.contains("set_physics_process(") or q.contains("## BODEN:")): n.set_physics_process(false); _kn[1].append(n)
	for a: Array in _kn: a.sort_custom(func(x: Node, y: Node) -> bool: return x.process_priority < y.process_priority or x.process_priority == y.process_priority and is_instance_valid(x) and is_instance_valid(y) and x.is_inside_tree() and y.is_inside_tree() and y.is_greater_than(x))
func _kn_lauf(art: int, d: float) -> void:
	var weg := false
	for n: Variant in _kn[art].duplicate():
		if not is_instance_valid(n): weg = true; continue
		if not n.can_process(): continue
		var c := root.get_camera_3d()
		if n == main.world and art == 0:                          # stream() je Teilsystem einzeln
			for y: String in main.world.sys:
				var q: Node = main.world.sys[y]
				if c and q.has_method("stream") and q.can_process(): var a := Time.get_ticks_usec(); q.stream(c.global_position); _buche("Strom   " + y, Time.get_ticks_usec() - a)
			continue
		var u := Time.get_ticks_usec(); var name_ := ("%s " % ["Bild   ", "Schritt"][art]) + (n.get_script() as Script).resource_path.get_file()
		if art == 0: n._process(d)
		else: n._physics_process(d)
		_buche(name_, Time.get_ticks_usec() - u)
	if weg: _kn[art] = _kn[art].filter(func(n: Variant) -> bool: return is_instance_valid(n))
func _buche(k: String, u: int) -> void:
	if not _misst: return
	_kb[k] = _kb.get(k, 0) + u; var e: Array = _kz.get_or_add(k, [0, 0, 0, PackedFloat32Array()]); e[0] += u; e[1] = maxi(e[1], u); e[2] += 1; e[3].append(u * .001)
func _anhalten(n: String) -> void:
	var k: Node = main.world.sys.get(n); if k == null: k = main.mod.get(n)
	if k == null and main.world.sys.has("life"): k = main.world.sys.life.get_node_or_null(n)
	if k == null and n == "moped": k = G.player
	if k == null: return
	k.process_mode = Node.PROCESS_MODE_DISABLED; print("[Zeit] angehalten: ", n)

func _anfang(art: int, _d: float) -> void:
	var u := Time.get_ticks_usec()
	if art == 1:
		if _tp1 > 0 and _misst: _s_motor.append((u - _tp1) * .001)
		_tp = u; _pro_schritt += 1; _fahren(_d)
		if _knoten: _kn_lauf(1, _d)
		return
	var ka := root.get_viewport().get_camera_3d()
	if ka and _misst and _an("kamera"):
		if ka.global_position.distance_to(_ka_alt) > 8.0: print("[Zeit]     Bild %5d: Kamera springt %.0f m nach %s (%s)" % [_rahmen, ka.global_position.distance_to(_ka_alt), ka.global_position, ka.get_path()])
		_ka_alt = ka.global_position
	if _tp1 > 0 and _misst: _s_motor.append((u - _tp1) * .001)
	if _tb > 0 and _misst:
		var ganz := (u - _tb) * .001; _bild.append(ganz)
		if ganz > _haenger: _hg.append([_rahmen, ganz, (_tb1 - _tb) * .001, _s_letzt, _pro_schritt, _ort(), _schuld()])
	_kb.clear(); _tp1 = 0; _s_letzt = 0.0; _pro_schritt = 0; _rahmen += 1; _tb = u
	if _knoten: _kn_lauf(0, _d)
func _schuld() -> String:
	var k := _kb.keys(); k.sort_custom(func(a: String, b: String) -> bool: return _kb[a] > _kb[b]); return ", ".join(k.slice(0, 4).map(func(a: String) -> String: return "%s %.1f" % [a, _kb[a] * .001]))
var _s_letzt := 0.0
func _ende(art: int, _d: float) -> void:
	var u := Time.get_ticks_usec()
	if art == 1:
		_tp1 = u; _s_letzt += (u - _tp) * .001
		if _misst: _s_skript.append((u - _tp) * .001)
	else:
		_tb1 = u
		if _misst: _b_skript.append((u - _tb) * .001)
var _ka_alt := Vector3.ZERO
func _ort() -> String:
	if not is_instance_valid(G.player): return ""
	return "(%.0f, %.0f)" % [G.player.global_position.x, G.player.global_position.z]

func _zahl(n: String, a: PackedFloat32Array) -> void:
	if a.is_empty(): return
	var b := a.duplicate(); b.sort(); var s := 0.0; for x in b: s += x
	print("[Zeit]   %-34s Mittel %6.3f   Median %6.3f   95%% %6.3f   99%% %6.3f   Max %7.2f ms   (%d)" % [n, s / b.size(), b[b.size() / 2], b[int(b.size() * .95)], b[int(b.size() * .99)], b[-1], b.size()])
static func _ruhig(a: PackedFloat32Array) -> float:
	if a.is_empty(): return 0.0
	var b := a.duplicate(); b.sort(); var n := maxi(1, int(b.size() * .97)); var s := 0.0; for i in n: s += b[i]
	return s / n
static func _mittel(a: PackedFloat32Array) -> float:
	var s := 0.0; for x in a: s += x
	return s / maxi(a.size(), 1)
func _abschnitt(n: String, sek: float) -> void:
	_s_skript.clear(); _s_motor.clear(); _b_skript.clear(); _bild.clear(); _hg.clear(); _kz.clear(); _wo = n; if _an("knoten"): _kn_an()
	var prof := _an("profil"); if prof: EngineDebugger.profiler_enable("scripts", true)
	await process_frame; _misst = true; _rahmen = 0; var c0 := _faden_ms(); await _sek(sek); _misst = false; var c1 := _faden_ms(); var cpu := c1[0] - c0[0]
	if prof: EngineDebugger.profiler_enable("scripts", false)
	var P := Performance; print("[Zeit] ===== %s: %.1f s Spielzeit, Hauptfaden %.0f ms Rechenzeit = %.2f ms je Bild (alle Faeden %.2f)" % [n, sek, cpu, cpu / _bild.size(), (c1[1] - c0[1]) / _bild.size()])
	_zahl("Schritt: Skripte", _s_skript); _zahl("Schritt: Jolt (+Moped im 2. Schritt)", _s_motor); _zahl("Bild: Skripte", _b_skript); _zahl("Bild: alles zusammen", _bild)
	print("[Zeit]   je Schritt %.3f ms, Bildskripte %.3f ms" % [_mittel(_s_skript) + _mittel(_s_motor), _mittel(_b_skript)])
	print("[Zeit]   ruhig (ohne die laengsten 3 %%, die macht meist der Rechner): je Schritt %.3f ms (Skripte %.3f, Jolt %.3f), Bildskripte %.3f ms, Bild %.3f ms" % [_ruhig(_s_skript) + _ruhig(_s_motor), _ruhig(_s_skript), _ruhig(_s_motor), _ruhig(_b_skript), _ruhig(_bild)])
	print("[Zeit]   Knoten %d, Objekte %d, Physik: aktive Koerper %d, Paare %d, Inseln %d; Waisen %d" % [P.get_monitor(P.OBJECT_NODE_COUNT), P.get_monitor(P.OBJECT_COUNT), P.get_monitor(P.PHYSICS_3D_ACTIVE_OBJECTS), P.get_monitor(P.PHYSICS_3D_COLLISION_PAIRS), P.get_monitor(P.PHYSICS_3D_ISLAND_COUNT), P.get_monitor(P.OBJECT_ORPHAN_NODE_COUNT)])
	print("[Zeit]   Haenger ueber %.0f ms: %d" % [_haenger, _hg.size()]); for h: Array in _hg.slice(0, 40): print("[Zeit]     Bild %5d: %6.1f ms (Bildskripte %.1f, Schrittskripte %.1f in %d Schritten) bei %s  %s" % h)
	if _knoten:
		var ks := _kz.keys(); var ru := {}; for k: String in ks: ru[k] = _ruhig(_kz[k][3]) * float(_kz[k][2]) / _bild.size()
		ks.sort_custom(func(a: String, b: String) -> bool: return ru[a] > ru[b])
		for k: String in ks.slice(0, int(_w("zeilen", "24"))): print("[Zeit]     %-34s %6.3f (ruhig) %6.3f ms je Bild   Max %6.2f   %5.2f Aufrufe" % [k, ru[k], _kz[k][0] * .001 / _bild.size(), _kz[k][1] * .001, float(_kz[k][2]) / _bild.size()])
	if _an("baum"): _baum()
func _baum() -> void:
	var z := {}; var art := {}; var kp := {}; var st := [main]
	while not st.is_empty():
		var n: Node = st.pop_back(); var p := str(main.get_path_to(n)).split("/"); var k := "/".join(p.slice(0, 3)); z[k] = z.get(k, 0) + 1; art[n.get_class()] = art.get(n.get_class(), 0) + 1; st.append_array(n.get_children())
		if n is CollisionObject3D: var kk := n.get_class() + " " + "/".join(p.slice(0, 2)); var e: Array = kp.get_or_add(kk, [0, 0]); e[0] += 1; e[1] += PhysicsServer3D.body_get_shape_count(n.get_rid()) if n is PhysicsBody3D else 0
	for d: Dictionary in [z, art]: var ks := d.keys(); ks.sort_custom(func(a, b) -> bool: return d[a] > d[b]); print("[Baum] ", ", ".join(ks.slice(0, 45).map(func(k) -> String: return "%s %d" % [k, d[k]])))
	print("[Baum] Koerper [Zahl, Formen]: ", kp)

# ------------------------------------------------------------------ Zeichnen
const BLICKE := [["Marktplatz", Vector3(15, 1.9, 975), Vector3(-56, 3, 894)], ["Ortsmitte Strasse", Vector3(-110, 1.9, 470), Vector3(-95, 2, 330)], ["McDonald's", Vector3(540, 3, -1150), Vector3(489, 2, -1212)], ["Finkenweg", Vector3(-240, 1.9, 1262), Vector3(-275, 2, 1236)], ["Uebersicht", Vector3(180, 70, 1180), Vector3(-56, 5, 894)]]
func _messbild(n: int) -> Array:
	var R := RenderingServer; var v := root.get_viewport_rid(); var c := 1e9; var cs := 1e9
	for i in n: await process_frame; await R.frame_post_draw; c = minf(c, R.viewport_get_measured_render_time_cpu(v)); cs = minf(cs, R.get_frame_setup_time_cpu())
	return [c + cs, R.viewport_get_render_info(v, 0, 2), R.viewport_get_render_info(v, 1, 2), R.viewport_get_render_info(v, 0, 0), R.viewport_get_render_info(v, 1, 0), (R.viewport_get_render_info(v, 0, 1) + R.viewport_get_render_info(v, 1, 1)) / 1e6]
func _bildkosten() -> void:
	var geo: Node = root.get_node("Geo"); RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true); main.set_process(false); main.ui.visible = false if "visible" in main.ui else false
	if main._schau: main._schau.studio(false); main._schau.zeige(null)
	var cam: Camera3D = main._menu_cam; cam.fov = 72.0; cam.make_current(); G.camera = cam
	for b: Array in BLICKE.slice(0, int(_w("orte", "5"))):
		cam.look_at_from_position(b[1] + Vector3.UP * geo.height(b[1].x, b[1].z), b[2] + Vector3.UP * geo.height(b[2].x, b[2].z)); for i in 14: await process_frame
		var a: Array = await _messbild(4); print("[Bild] %-18s Prozessor %6.2f ms   Aufrufe %d + Schatten %d   Objekte %d + %d   %.2f Mio Dreiecke   Shader %d" % ([b[0]] + a + [0]))
		if _w("bilder", "") != "": root.get_texture().get_image().save_png(_w("bilder", "").path_join(str(b[0]).replace(" ", "_").replace("'", "") + ".png"))
		if _an("je_system"):
			for k: String in main.world.sys:
				var s: Node3D = main.world.sys[k]; if k in ["sky", "fx"]: continue
				s.visible = false; var o: Array = await _messbild(3); s.visible = true
				print("[Bild]    ohne %-14s %6.2f ms   Aufrufe %5d + %5d   Objekte %5d + %5d   %.2f Mio" % [k, a[0] - o[0], a[1] - o[1], a[2] - o[2], a[3] - o[3], a[4] - o[4], a[5] - o[5]])

# ------------------------------------------------------------------ Fahren
func _weiter() -> void:
	var p := Vector2(G.player.global_position.x, G.player.global_position.z); var z: Vector2 = ZIELE[_ziel % ZIELE.size()]; var h: Dictionary = Strecke.halt(z, 120.0); var r: Dictionary = Strecke.route(p, h.get("ort", z)); _ziel += 1; _pts = Strecke.gleich(r.pts, 2.0); _i = 0; _f = 0.0
func _fahren(dt: float) -> void:
	if not _faehrt or not is_instance_valid(G.player) or _pts.size() < 3: return
	var b: RigidBody3D = G.player
	if not _auto:
		_f += _tempo * dt; _weg += _tempo * dt; var k := int(_f / 2.0); if k >= _pts.size() - 3: _weiter(); return
		var a := _pts[k].lerp(_pts[k + 1], _f / 2.0 - k); var d := (_pts[mini(k + 3, _pts.size() - 1)] - _pts[k]).normalized(); var rechts := Vector2(-d.y, d.x) * 1.6; a += rechts
		var y: float = main.world.sys.ground.ground_y(a.x, a.y, b.global_position.y); var tr := Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(a.x, y + .03, a.y)); var v := Vector3(d.x, 0, d.y) * _tempo
		b.global_transform = tr; b.linear_velocity = v; b.angular_velocity = Vector3.ZERO; return
	var q := Vector2(b.global_position.x, b.global_position.z); var v2: float = b.st.speed; _weg += absf(v2) * dt; var best := INF
	for k in range(maxi(_i - 3, 0), mini(_i + 14, _pts.size())): var d := _pts[k].distance_squared_to(q); if d < best: best = d; _i = k
	if _i >= _pts.size() - 6: _weiter(); return
	var vor := _pts[mini(_i + int(2.5 + v2 * .28), _pts.size() - 1)] - q; var fwd := Vector2(-b.global_basis.z.x, -b.global_basis.z.z); var err := fwd.angle_to(vor); var knick := 0.0
	for k in range(_i + 1, mini(_i + 5 + int(v2 * 1.1), _pts.size() - 2)): knick = maxf(knick, absf((_pts[k] - _pts[k - 1]).angle_to(_pts[mini(k + 2, _pts.size() - 1)] - _pts[k])))
	var soll := lerpf(_tempo, 3.6, clampf(knick * 1.5 + maxf(absf(err) - .25, 0.0), 0.0, 1.0)); _druck("rechts", clampf(err * 1.5, 0.0, 1.0)); _druck("links", clampf(-err * 1.5, 0.0, 1.0)); _druck("gas", clampf((soll - v2) * .35, 0.0, .75)); _druck("bremse", clampf((v2 - soll - 1.0) * .25, 0.0, .8) if v2 > 2.0 else 0.0)
	_steht = _steht + dt if absf(v2) < .7 or b.st.crashed or best > 400.0 else 0.0
	if _steht > 6.0: _steht = 0.0; b.reset_upright(); _weiter.call_deferred()
func _druck(a: String, s: float) -> void:
	if s > .02: Input.action_press(a, s)
	elif Input.is_action_pressed(a): Input.action_release(a)
