extends SceneTree
## BLEIBT DIE STREIFE AUF DER STRASSE? Misst fuenfmal je Sekunde an jedem sichtbaren Wagen: Stehen alle vier Raeder auf der Fahrbahn (Strassendaten, nicht die eigene Linie)?
## Beruehrt das ganze Blech einen Zaun, eine Hecke, Mauer, Laterne, einen Baum, ein Haus oder ein parkendes Auto? Ohne Bild. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_strasse.gd -- --art=streife,neugierig,anhalten,suche,jagd,feld,hof,fuss,uhr [--minuten=4] [--saat=1] [--haerte=normal] [--wo] [--grenzen]
##   streife = zwei Wagen fahren Runden · neugierig = sie schauen dem Moped nach · anhalten = Blaulicht, Moped rollt noch weiter · jagd/feld/hof/fuss = Flucht auf der Strasse / quer ueber Wiesen / durch Hoefe / zu Fuss
##   uhr = ganz normales Spiel ueber lange Zeit: wie oft und wie lange sieht man eine Streife?
##   --grenzen: am Ende pruefen (0 Beruehrungen, Streife 0 %, Jagd unter 1 %)
const Kram := preload("res://scripts/life/police_kram.gd")
const Autobahn := ["motorway", "motorway_link"]
const RICHTIG := {secondary = true, tertiary = true, residential = true, living_street = true, motorway = true, motorway_link = true, busway = true}
var a := {}; var game: Node; var geo: Node; var ev: Node; var welt: Node3D; var leben: Node3D; var pol: Node3D; var puppe: Node3D; var kam: Camera3D
var kasten := PhysicsShapeQueryParameters3D.new(); var fehler := 0; var staemme: PackedFloat32Array; var st_z := {}; var z := {}; var orte := {}; var gesamt := {}

class Puppe:
	extends AnimatableBody3D
	## Moped auf einer beliebigen Linie (auch quer durchs Gelaende)
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new()
	var remote := false; var frei := true; var weg := PackedVector2Array(); var tempo := PackedFloat32Array(); var i := 0; var v := 0.0; var pol: Node3D; var h := Vector2(0, -1); var ort := Vector2.ZERO; var aktiv := false; var halt: Array = []; var halt_an := false
	func _init() -> void: collision_layer = 16; collision_mask = 0; sync_to_physics = false; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(.5, 1.2, 1.8); c.shape = b; c.position.y = .8; add_child(c)
	func set_input_enabled(x: bool) -> void: frei = x
	func moped_ort() -> Vector3: return global_position
	func setze(q: Vector2, r: Vector2) -> void: ort = q; h = r; v = 0.0; _lege(); reset_physics_interpolation()
	func _lege() -> void:
		var y: float = pol.netz._y(ort.x, ort.y); global_transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Vector3(ort.x, y, ort.y)); st.transform = global_transform; st.velocity = Vector3(h.x, 0, h.y) * v; st.speed = v; st.throttle = 0.6; set_meta("velocity", st.velocity)
	func _physics_process(dt: float) -> void:
		if i >= weg.size(): v = move_toward(v, 0.0, 4.0 * dt); _lege(); return
		var z := weg[i] - ort; while z.length() < maxf(1.2, v * 0.12) and i < weg.size() - 1: i += 1; z = weg[i] - ort
		if z.length() < 1.3 and i >= weg.size() - 1: i += 1
		var soll := h.angle_to(z); h = h.rotated(clampf(soll, -2.6 * dt, 2.6 * dt)); var t: float = 0.0 if halt_an or not frei else tempo[mini(i, tempo.size() - 1)] * clampf(1.2 - absf(soll), 0.25, 1.0); v = move_toward(v, t, (2.5 if t > v else 5.0) * dt); ort += h * v * dt; _lege()

func _initialize() -> void: _lauf.call_deferred()
func pruefe(was: String, gut: bool, mehr := "") -> void:
	print("  ok      " if gut else "  FEHLER  ", was, "  ", mehr); fehler += int(not gut)

func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); ev = root.get_node("Events"); seed(int(a.get("saat", 1))); Engine.physics_ticks_per_second = 60
	game.settings = game.default_settings(); game.settings.polizei = str(a.get("haerte", "normal")); game.settings.traffic = float(a.get("dichte", 0.0)); game.start_new(); game.state.hour = float(a.get("uhr_zeit", 15.0)); game.in_menu = false
	var t0 := Time.get_ticks_msec(); welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"])
	kam = Camera3D.new(); kam.fov = 70.0; root.add_child(kam); kam.current = true; kam.global_position = Vector3(0, 60, 900)
	leben = load("res://scripts/life/life.gd").new(); leben.name = "life"; leben.nur = ["parkend", "police"]; leben.bilder = false; welt.add_child(leben); await leben.build(welt); welt.sys.life = leben; pol = leben.police; ev.time_changed.emit(float(game.state.hour))
	var c := FileAccess.get_file_as_bytes("res://baked/natur/staemme.bin"); var n := (96 * 128 + 1) * 4; staemme = c.slice(n).to_float32_array()
	for i in staemme.size() / 4: var k := Vector2i(floori(staemme[i * 4] / 16.0), floori(staemme[i * 4 + 2] / 16.0)); (st_z.get_or_add(k, []) as Array).append(i)
	var bo := BoxShape3D.new(); bo.size = Vector3(1.80, .9, 4.60); kasten.shape = bo; kasten.collision_mask = 2
	puppe = Puppe.new(); puppe.pol = pol; root.add_child(puppe); puppe.setze(Vector2(17, 1092), Vector2(0, -1)); game.player = puppe
	print("Aufbau %d ms, %d Staemme" % [Time.get_ticks_msec() - t0, staemme.size() / 4])
	for art: String in str(a.get("art", "streife,neugierig,anhalten,suche,jagd,feld,hof,fuss")).split(","): await _messe(art)
	quit(1 if fehler else 0)

func warte(sek: float) -> void: for i in int(sek * 60.0): await physics_frame

# ================================================================ Messen
## Abstand eines Rades zum Fahrbahnrand: negativ = drauf. An Einmuendungen ist die gebaute Ecke rund: dort zaehlt Asphalt oder Pflaster mit
func rand(q: Vector2) -> float:
	if flaeche.is_empty(): _bahnen()
	var best := 99.0; var innen := q; var l: PackedFloat32Array = flaeche.get(Vector2i((q / 16.0).floor()), PackedFloat32Array())
	for i in range(0, l.size(), 5):
		var c := Geometry2D.get_closest_point_to_segment(q, Vector2(l[i], l[i + 1]), Vector2(l[i + 2], l[i + 3])); var d := c.distance_to(q) - l[i + 4]
		if d < best: best = d; innen = q + (c - q).normalized() * (d + 0.3)
	if best > 0.0 and best < 3.0 and _ecke(q) and welt.sys.ground.surface(q.x, q.y) in ["asphalt", "cobble"] and welt.sys.ground.ground_y(q.x, q.y) - welt.sys.ground.ground_y(innen.x, innen.y) < 0.065 + best * 0.09: return 0.0          # kein Bordstein dazwischen
	return best
## GEBAUTE Fahrbahn: Kurven sind rund gebaut (data/strassen_linie.json), die Rohpunkte der Karte liegen dort bis 8 m daneben
var flaeche := {}
func _bahnen() -> void:
	var bogen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/strassen_linie.json"))
	for r: Dictionary in geo.map.roads:
		if not RICHTIG.has(str(r.k)) and not (str(r.k) == "service" and r.has("n") and float(r.w) >= 3.5 and not r.has("sv")): continue
		for i in (r.p as Array).size() - 1:
			var u := int(r.p[i]); var v := int(r.p[i + 1]); var l := PackedVector2Array([geo.node_pos(mini(u, v))]); var z: Array = bogen.get("%d,%d" % [mini(u, v), maxi(u, v)], [])
			for j in range(0, z.size() - 1, 2): l.append(Vector2(z[j], z[j + 1]))
			l.append(geo.node_pos(maxi(u, v)))
			for j in l.size() - 1:
				var c0 := ((l[j].min(l[j + 1]) - Vector2(9, 9)) / 16.0).floor(); var c1 := ((l[j].max(l[j + 1]) + Vector2(9, 9)) / 16.0).floor()
				for y in range(int(c0.y), int(c1.y) + 1): for x in range(int(c0.x), int(c1.x) + 1):
					var c := Vector2i(x, y); if not flaeche.has(c): flaeche[c] = PackedFloat32Array()
					flaeche[c].append_array(PackedFloat32Array([l[j].x, l[j].y, l[j + 1].x, l[j + 1].y, float(r.w) * 0.5]))
var ecken := {}
func _ecke(q: Vector2) -> bool:
	if ecken.is_empty():
		for k: int in pol.netz._grad: if (pol.netz._grad[k] as PackedInt64Array).size() > 2: var p: Vector2 = geo.node_pos(k); (ecken.get_or_add(Vector2i((p / 16.0).floor()), []) as Array).append(p)
	var c := Vector2i((q / 16.0).floor())
	for y in range(-1, 2): for x in range(-1, 2): for p: Vector2 in ecken.get(c + Vector2i(x, y), []): if p.distance_squared_to(q) < 170.0: return true
	return false

## Was beruehrt das Blech? "" = nichts
func beruehrt(w: Node3D) -> String:
	var ho := Vector2(-w.global_transform.basis.z.x, -w.global_transform.basis.z.z).normalized(); var m: Vector2 = w.mitte() + ho * (w.BUG - w.HECK - w.RADSTAND) * 0.5; var l: float = (w.BUG + w.HECK) * 0.5; var b: float = w.HALB; var krad: bool = w.krad
	if Kram.blech(m, ho, l - 0.04, b - 0.04): return "zaun"
	(kasten.shape as BoxShape3D).size = Vector3(b * 2.0 - 0.12, .8, l * 2.0 - 0.12); kasten.transform = Transform3D(Basis(w.global_transform.basis.x.normalized(), w.global_transform.basis.y.normalized(), w.global_transform.basis.z.normalized()), Vector3(m.x, w._hub + 1.0, m.y)); kasten.exclude = [w.get_rid()]
	var tr: Array = root.get_world_3d().direct_space_state.intersect_shape(kasten, 1); if not tr.is_empty(): return "haus (%s)" % tr[0].collider.name
	var k0 := Vector2i((m / 16.0).floor())
	for y in range(-1, 2): for x in range(-1, 2): for i: int in st_z.get(k0 + Vector2i(x, y), []):
		var e := Vector2(staemme[i * 4], staemme[i * 4 + 2]) - m; var r := staemme[i * 4 + 3]; if absf(e.dot(ho)) < l + r and absf(e.cross(ho)) < b + r: return "baum"
	for x: RefCounted in w.umfeld:
		if x.get("nr") == null or x.get("art") != null or float(x.bug) < 1.0: continue
		var c2: Vector2 = Vector2(x.p.x, x.p.z) + x.h * (float(x.bug) - float(x.heck)) * 0.5
		if absf(x.p.y - w.y) < 2.5 and w._nah(m, ho, l - 0.05, b - 0.05, c2, x.h, (float(x.bug) + float(x.heck)) * 0.5 - 0.05, float(x.breit) * 0.5 - 0.05): return "parkend"
	if krad: return ""
	return ""

## 5-mal je Sekunde fuer jeden sichtbaren Wagen
var _war := {}; var _letzte := {}; var _arg := {}
func miss(dt: float) -> void:
	for w: Node3D in pol.wagen:
		if w.fern: _war.erase(w.nr); continue
		z.zeit += dt; var m: Vector2 = w.mitte(); var r := Vector2(-w.h.y, w.h.x); var schlimm := -9.0
		for v: float in [-0.5, 0.5]: for s: float in [-1.0, 1.0]: schlimm = maxf(schlimm, rand(m + w.h * w.RADSTAND * v + r * w.SPUR * s))
		if absf(w.v) > 0.3: z.fahrt += dt
		if a.has("spur"):                                         # letzte 3 s vor einem Fehler zeigen
			var sp: Array = _letzte.get_or_add(w.nr, []); sp.append("%s v %.1f h %s wend %d rueck %.1f neben %.2f s %.0f/%d linie %.2f id %d %s %s" % [w.mitte().snapped(Vector2(.1, .1)), w.v, w.h.snapped(Vector2(.01, .01)), w.wendet, w.rueck, schlimm, w.s, w.linie.n() if w.linie else 0, w.mitte().distance_to(w.linie.punkt(w.s)) if w.linie else 0.0, (w.linie.get_instance_id() % 10000) if w.linie else 0, _art(w), w.get_meta("rolle", "")]); if sp.size() > 16: sp.pop_front()
			var arg := schlimm > 0.25 or beruehrt(w) != ""; if arg and not _arg.get(w.nr, false): print("   SPUR ", w.nr, "\n      ", "\n      ".join(PackedStringArray(sp)))
			_arg[w.nr] = arg
		if schlimm > 0.12:
			z.neben += dt; z.max = maxf(z.max, schlimm); if schlimm > 0.6: z.weit += dt
			_wo("neben %s" % ("krad" if w.krad else "fahrt" if absf(w.v) > 0.3 else "steht"), w, schlimm)
		var b := beruehrt(w); if b != "":
			z.blech += dt; if _war.get(w.nr, "") != b: z.stoss += 1; _wo("STOSS " + b, w, schlimm)
		_war[w.nr] = b
func _wo(was: String, w: Node3D, d: float) -> void:
	var q: Vector2 = (w.mitte() / 5.0).round() * 5.0; var k := "%s %s" % [was, q]; if not orte.has(k): orte[k] = [0, 0.0, "auftrag %s rolle %s v %.1f wendet %d rueck %.1f vers %.2f quer %s halt %.0f steht %s weg %s · drin %s y %.2f nick %.3f schwimm %.2f ring %.2f" % [w.get_meta("auftrag"), w.get_meta("rolle", ""), w.v, w.wendet, w.rueck, w.versatz, str(not w.quer.is_empty()), w._halt_s, str(w.steht_quer), _art(w), str(w._drin(w.p, w.h, w.schwimm)), w.y - w._hub, w._nick, w.schwimm, w._ring]]
	orte[k][0] += 1; orte[k][1] = maxf(orte[k][1], d)
func _art(w: Node3D) -> String:
	if w.linie == null or w.linie.n() < 2: return "-"
	var i: int = w.linie.id[clampi(int(w.s), 0, w.linie.n() - 1)]; var r: Dictionary = pol.netz.strasse(w.linie.ids[i], w.linie.ids[mini(i + 1, w.linie.ids.size() - 1)]); return "%s %.1f m %s" % [r.get("k", "?"), float(r.get("w", 0)), r.get("n", "")]

func _bericht(art: String) -> void:
	var t: float = maxf(z.zeit, 0.1); var p: float = 100.0 * z.neben / t; var je: float = z.stoss * 600.0 / t
	print("%-10s %5.1f Wagenminuten (%.1f in Fahrt)  neben der Fahrbahn %.2f %% (davon ueber 60 cm %.2f %%, hoechstens %.2f m)  Beruehrungen %d = %.1f je 10 min, %.1f s lang%s" % [art, t / 60.0, z.fahrt / 60.0, p, 100.0 * z.weit / t, z.max, z.stoss, je, z.blech, z.get("mehr", "")])
	if a.has("wo"):
		var l := orte.keys(); l.sort_custom(func(x: String, y: String) -> bool: return (1000 if x.begins_with("STOSS") else 0) + orte[x][0] > (1000 if y.begins_with("STOSS") else 0) + orte[y][0]); for k: String in l.slice(0, int(a.get("wo", 1)) if int(a.get("wo", 1)) > 1 else 14): print("       ", k, " %d-mal, %.2f m  %s" % orte[k])
	if a.has("grenzen"): pruefe(art + ": beruehrt nichts", z.stoss == 0, str(z.stoss)); var g := 0.0 if art in ["streife", "neugierig"] else 1.0; pruefe(art + ": Raeder auf der Fahrbahn", p <= g, "%.2f %%" % p)

# ================================================================ Faelle
func _kamera() -> void: var h: Vector2 = puppe.h; kam.global_position = puppe.global_position + Vector3(-h.x * 5.5, 2.6, -h.y * 5.5); kam.look_at(puppe.global_position + Vector3(h.x * 6.0, 1.0, h.y * 6.0))
func _strasse(von: Vector2, meter: float) -> Array:                 ## Weg auf Strassen ab "von": [Punkte, Richtung]
	var n: RefCounted = pol.netz; var k: int = n.knoten(von); var ids := PackedInt64Array([k]); var m := 0.0; var davor := -1
	while m < meter:
		var ziel: Vector2 = von + Vector2.from_angle(randf() * TAU) * randf_range(200.0, 500.0); var x: PackedInt64Array = n.weg(ids[-1], n.knoten(ziel), false, davor)
		if x.size() < 2: davor = -1; m += 5.0; continue
		m += n.laenge(x); ids.append_array(x.slice(1)); davor = ids[-2]
	var l: RefCounted = n.linie(ids); return [l] if l.n() > 80 else _strasse(von + Vector2(40, 30), meter)
func _weg(l: RefCounted, ab: int, bis: int, v: float) -> void:
	for i in range(ab, mini(bis, l.n()), 2): puppe.weg.append(l.p[i]); puppe.tempo.append(minf(v, sqrt(3.4 / maxf(l.k[i], 0.0004))))

## Startstellen ueberall im Ort
func _stelle(i: int) -> Vector2:
	var r: Array = pol.RUNDEN[i % pol.RUNDEN.size()].p; var p: Array = r[(i * 5 + int(a.get("saat", 1)) * 3) % r.size()]; return Vector2(p[0], p[1])

func _messe(art: String) -> void:
	z = {zeit = 0.0, fahrt = 0.0, neben = 0.0, weit = 0.0, max = 0.0, stoss = 0, blech = 0.0}; orte = {}; var minuten := float(a.get("minuten", 4.0)); var t0 := Time.get_ticks_msec()
	if pol.get("dienst"):                                          # alles ausser "uhr": zwei Wagen dauernd auf Streife, sonst waere meist keiner da
		if art == "uhr" and not pol.dienst.an: pol.dienst.start()
		if art != "uhr" and pol.dienst.an: pol.dienst.dauernd()
	if art == "uhr": await _uhr(minuten); return
	var teil := 0; var rest := minuten * 60.0
	while rest > 0.0: var d := minf(rest, 60.0); await call("_f_" + ("jagd" if art in ["jagd", "feld", "hof", "fuss", "suche"] else art), art, _stelle(teil), d); rest -= d; teil += 1
	z.mehr = "  [%.0f s gerechnet]" % ((Time.get_ticks_msec() - t0) / 1000.0); _bericht(art); await _ruhe()
func _ruhe() -> void:
	game.fuss = null; puppe.aktiv = false; puppe.frei = true; if pol.phase != 0: pol._ende()
	pol.vergessen(); pol._ruhe = 0.0; pol.verdacht = 0.0; pol.akte.clear()
	for w: Node in pol.wagen.duplicate(): if w.has_meta("reserve"): pol._einruecken(w)
	await physics_frame

func _setz(w: Node, l: RefCounted, wo: float, v := 7.0) -> void: w.parken = false; w.halt_bei = Vector2.INF; w.fern = false; w.collision_layer = 8; w.setze(l, wo); w.v = v; w.set_meta("vorrat", PackedInt64Array()); w.set_meta("auftrag", "streife"); w.sonder = false

func _f_streife(_art_: String, wo: Vector2, dauer: float) -> void:
	await _ruhe(); puppe.weg.clear(); puppe.i = 0; puppe.setze(wo + Vector2(0, 400), Vector2(0, -1)); var j := 0
	for w: Node in pol.wagen:
		w.set_meta("nie_fern", true); w.set_meta("runde", (randi() + j) % pol.RUNDEN.size()); w.fern = false; w.collision_layer = 8; if w.has_meta("park"): w.remove_meta("park")
		pol._aufsetzen(w, _stelle(randi() % 40)); w.set_meta("i", randi() % 6); j += 1
	for i in int(dauer * 60.0):
		await physics_frame
		if i % 12 == 0 and i > 60: pol.verdacht = 0.0; miss(0.2)
	for w: Node in pol.wagen: w.remove_meta("nie_fern")

func _f_neugierig(_art_: String, wo: Vector2, dauer: float) -> void:
	await _ruhe(); var l: RefCounted = _strasse(wo, dauer * 13.0)[0]; puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; _weg(l, 30, l.n(), 12.0); puppe.setze(l.p[30], l.richtung(30)); _setz(pol.wagen[0], l, 8.0); _kamera()
	for i in int(dauer * 60.0):
		await physics_frame; _kamera(); if i % 6 == 0 and pol.phase == 0: pol._ruhe = 0.0; pol.verdacht = 0.5; pol._ohne = 0.0; pol._mahn_t = 2.0; pol._erster = pol.wagen[0]
		if pol.phase != 0: pol._ende()
		if i % 12 == 0 and i > 60: miss(0.2)

func _f_anhalten(_art_: String, wo: Vector2, dauer: float) -> void:
	var t := 0.0
	while t < dauer:
		await _ruhe(); var l: RefCounted = _strasse(wo + Vector2(randf_range(-150, 150), randf_range(-150, 150)), 400.0)[0]; puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; _weg(l, 24, 24 + int(randf_range(60, 160)), 9.0); puppe.setze(l.p[24], l.richtung(24)); _setz(pol.wagen[0], l, 6.0); _kamera(); await physics_frame; pol._anhalten(pol.wagen[0])
		for i in 1500:
			await physics_frame; _kamera(); t += 1.0 / 60.0; if pol.phase == 1: pol._frist = 9.0
			if i % 12 == 0 and i > 12: miss(0.2)
			if pol.phase == 0 or t > dauer: break

## Flucht. jagd = Strassen, feld = immer wieder quer durchs Gelaende, hof = kurze Abstecher neben die Strasse, fuss = zu Fuss, suche = nach 15 s versteckt
func _f_jagd(art: String, wo: Vector2, dauer: float) -> void:
	await _ruhe(); var l: RefCounted = _strasse(wo, dauer * 16.0)[0]; puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; var i := 26; var vm := 13.0 if art != "fuss" else 3.6
	while i < l.n() - 30:
		var stk := {jagd = 9999, suche = 9999, feld = 110, hof = 60, fuss = 25}[art] as int; _weg(l, i, i + stk, vm); i += stk
		if i >= l.n() - 30: break
		var q: Vector2 = l.p[i]; var h: Vector2 = l.richtung(i); var s := 1.0 if randf() < 0.5 else -1.0; var tief: float = {feld = randf_range(60.0, 140.0), hof = randf_range(12.0, 30.0), fuss = randf_range(15.0, 50.0)}[art]; var raus := q + h.rotated(s * randf_range(0.9, 1.5)) * tief
		puppe.weg.append(raus); puppe.tempo.append(minf(vm, 8.0)); i += int(tief * 0.8); if i < l.n() - 30: puppe.weg.append((raus + l.p[i]) * 0.5); puppe.tempo.append(minf(vm, 8.0))
	puppe.setze(l.p[26], l.richtung(26)); _setz(pol.wagen[0], l, 6.0); _kamera(); await physics_frame; puppe.v = 8.0; pol._anhalten(pol.wagen[0]); pol._verfolgen()
	if art == "fuss": puppe.aktiv = true; game.fuss = puppe
	for k in int(dauer * 60.0):
		await physics_frame; _kamera(); pol._halt_t = 0.0; pol._eng_t = 0.0; pol._druck += 1.0 / 60.0                      # nie gestellt, schneller Verstaerkung: hier zaehlt nur, wie sie fahren
		if art == "suche" and k == 900: puppe.weg.clear(); puppe.setze(puppe.ort + Vector2(0, 0), puppe.h); puppe.collision_layer = 0; puppe.setze(Vector2(1400, 1900), Vector2(0, -1)); pol.ausser_sicht = 3.0
		if art == "suche" and k > 900: pol.ausser_sicht = minf(pol.ausser_sicht, 40.0)
		elif art != "suche": pol.ausser_sicht = minf(pol.ausser_sicht, 20.0)
		if pol.phase == 0 or pol.phase == 4: break
		if k % 12 == 0 and k > 30: miss(0.2)
	puppe.collision_layer = 16

## Normales Spiel: das Moped faehrt brav durch den Ort. Wann kommt die erste Streife, wie lange ist eine zu sehen, wie nah taucht sie auf?
func _uhr(minuten: float) -> void:
	await _ruhe(); puppe.setze(Vector2(17, 1092), Vector2(0, -1)); puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; var l: RefCounted = _strasse(Vector2(17, 1092), minuten * 60.0 * 8.0)[0]; _weg(l, 2, l.n(), 10.5); puppe.setze(l.p[2], l.richtung(2)); var sicht := 0.0; var nah := 0.0; var erste := -1.0; var folgen: Array = []; var war := false; var auf := 0; var hinten := 0; var fern := {}; var seit := 0.0; var pause: Array = []; var t0 := Time.get_ticks_msec(); var kon := 0
	for i in int(minuten * 3600.0):
		await physics_frame
		if i % 12 != 0: continue
		_kamera(); var t := i / 60.0; var s := false; var m: Vector2 = puppe.ort
		if pol.phase != 0: pol._ende(); kon += 1
		for w: Node3D in pol.wagen:
			var d: float = w.mitte().distance_to(m); if not w.fern and d < 120.0: nah += 0.2
			if not w.fern and d < 260.0 and pol._sichtbar(w.mitte()): s = true
			if fern.has(w.nr) and bool(fern[w.nr]) != bool(w.fern) and d < 200.0 and pol._sichtbar(w.mitte(), true): auf += 1
			fern[w.nr] = w.fern
		if s: sicht += 0.2; seit = t; if erste < 0.0: erste = t
		if s and not war: folgen.append(snappedf(t / 60.0, 0.1))
		if s or t - seit > 20.0: war = s
		miss(0.2)
	z.mehr = "\n           erste Streife in Sicht nach %.1f min · in Sicht %.1f %% der Zeit · naeher als 120 m %.1f %% · Begegnungen %d bei Minute %s · vor den Augen aufgetaucht %d · Kontrollen %d  [%.0f s gerechnet]" % [erste / 60.0, sicht / (minuten * 0.6), nah / (minuten * 0.6), folgen.size(), str(folgen), auf, kon, (Time.get_ticks_msec() - t0) / 1000.0]; _bericht("uhr")
