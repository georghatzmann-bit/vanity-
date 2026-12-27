extends SceneTree
## Pruefstand fuer die Streife, ohne Grafik:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei.gd -- [--only=netz,sicht,...] [--minuten=30] [--echt]
## --echt laedt Boden und Gebaeude dazu (sonst Gelaende aus Geo und Testwaende).
var geo: Node; var game: Node; var ev: Node
var pol: Node3D; var welt: Node3D; var puppe: Node3D
var a := {}; var fehler := 0; var ok := 0; var log_ := {seen = [], wanted = [], busted = [], say = [], toast = []}
const Welt := "extends Node3D\nvar sys := {}\n"

func _initialize() -> void: _lauf.call_deferred()
func pruefe(was: String, gut: bool, mehr := "") -> void:
	if gut: ok += 1; print("  ok      ", was, "  ", mehr)
	else: fehler += 1; print("  FEHLER  ", was, "  ", mehr)
func frei_dort(q: Vector2, w: Node) -> bool: return q.distance_to(Vector2(puppe.global_position.x, puppe.global_position.z)) > 12.0 and pol.wagen.all(func(x): return x == w or x.mitte().distance_to(q) > 12.0)
func auf(g: RefCounted, q: Vector2) -> float:
	var b := 0; var bd := 1e9
	for i in g.n():
		var d: float = g.p[i].distance_to(q)
		if d < bd: bd = d; b = i
	return float(b)
func will(n: String) -> bool: return not a.has("only") or n in str(a.only).split(",")

class Puppe:
	extends AnimatableBody3D
	## Einfaches Moped auf Schienen: folgt einer Linie mit echtem Gas- und Bremsverhalten
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new()
	var remote := false; var frei := true; var linie: RefCounted = null; var s := 0.0; var v := 0.0; var ziel := 13.0; var quer := 0.35; var folgt_limit := false; var netz: RefCounted; var ag := 1.6; var ab := 3.0; var ende_stopp := false; var gegen := false; var kurve := 3.2
	func _init() -> void: collision_layer = 16; collision_mask = 0; sync_to_physics = false; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(.5, 1.2, 1.8); c.shape = b; c.position.y = .8; add_child(c)
	func set_input_enabled(b: bool) -> void: frei = b
	func setze(q: Vector2, h: Vector2, tempo := 0.0) -> void: linie = null; v = tempo; _lege(q, h, 0.0); reset_physics_interpolation()
	func _lege(q: Vector2, h: Vector2, dt: float) -> void:
		var y: float = netz._y(q.x, q.y); global_transform = Transform3D(Basis(Vector3.UP, atan2(-h.x, -h.y)), Vector3(q.x, y, q.y)); st.transform = global_transform; st.velocity = Vector3(h.x, 0, h.y) * v; st.speed = v; set_meta("velocity", st.velocity)
	func _physics_process(dt: float) -> void:
		if linie == null: return
		var i := int(s); var z := ziel
		if folgt_limit: z = minf(z, linie.v[mini(i, linie.n() - 1)] * 0.98)
		var weit := v * v / (2.0 * ab) + 6.0; var j := 0.0
		while j < weit and i + int(j) < linie.n():
			var q := i + int(j); var zz := minf(sqrt(kurve / maxf(linie.k[q], .0004)), linie.v[q] * .98 if folgt_limit else 99.0)
			z = minf(z, sqrt(zz * zz + 2.0 * ab * .8 * j)); j += 1.5
		if ende_stopp: z = minf(z, sqrt(2.0 * ab * .8 * maxf(0.0, linie.n() - 3.0 - s)))
		if not frei: z = 0.0
		v = move_toward(v, z, (ag if z > v else ab * 1.3) * dt); s = minf(s + v * dt, linie.n() - 2.0)
		var h: Vector2 = linie.richtung(int(s)); _lege(linie.punkt(s) + Vector2(-h.y, h.x) * quer, h, dt)

func warte(sek: float) -> void:
	var n := int(sek * Engine.physics_ticks_per_second)
	for i in n: await physics_frame
func strecke(orte: Array, jagd := true) -> RefCounted:
	var n: RefCounted = pol.netz; var ids := PackedInt64Array([n.knoten(Vector2(orte[0][0], orte[0][1]), jagd)])
	for i in range(1, orte.size()): var z: PackedInt64Array = n.weg(ids[-1], n.knoten(Vector2(orte[i][0], orte[i][1]), jagd), jagd, ids[-2] if ids.size() > 1 else -1); ids.append_array(z.slice(1))
	return n.linie(ids, jagd)

func neu(hart := "locker", hour := 15.0) -> void:
	if pol: pol.queue_free(); await physics_frame
	if puppe: puppe.queue_free(); await physics_frame
	game.settings.polizei = hart; game.start_new(); game.state.hour = hour; game.in_menu = false; load("res://scripts/law/zulassung.gd").vergessen()
	pol = load("res://scripts/life/police.gd").new(); pol.bilder = false; welt.add_child(pol); pol.setup(welt); ev.time_changed.emit(hour)
	puppe = Puppe.new(); puppe.netz = pol.netz; root.add_child(puppe); puppe.setze(Vector2(1400, 1900), Vector2(0, -1)); game.player = puppe
	for k in log_: log_[k] = []
	await physics_frame

## Streife n auf eine Linie setzen, "vorn" Meter vor (+) oder hinter (-) dem Moped
func stelle(w: Node, l: RefCounted, wo: float) -> void: w.parken = false; w.halt_bei = Vector2.INF; w.fern = false; w.collision_layer = 8; w.setze(l, wo); w.v = 8.0; w.set_meta("vorrat", PackedInt64Array()); w.set_meta("auftrag", "streife")

func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	geo = root.get_node("Geo"); game = root.get_node("Game"); ev = root.get_node("Events"); seed(int(a.get("seed", 7)))
	Engine.physics_ticks_per_second = 60
	ev.police_seen.connect(func(x: float) -> void: log_.seen.append(x)); ev.wanted_changed.connect(func(x: int) -> void: log_.wanted.append(x)); ev.busted.connect(func(x: int) -> void: log_.busted.append(x)); ev.say.connect(func(w: String, t: String, _s: float) -> void: log_.say.append(w + ": " + t)); ev.toast.connect(func(t: String, x: String, _k: String) -> void: log_.toast.append(t + ": " + x))
	if a.has("echt"):
		welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings"]); welt.sys.ground.load_all_collision()
	else: var s := GDScript.new(); s.source_code = Welt; s.reload(); welt = s.new(); root.add_child(welt); game.world = welt
	for t: String in ["netz", "kontext", "streife", "sicht", "verdacht", "anhalten", "flucht", "feldweg", "abschuetteln", "fahrweise", "fussgaenger", "stufen", "aus", "mehrspieler", "versteck", "merken", "aufpassen", "sperre", "davor", "kraftrad", "mitfuss", "teilen", "legal", "verkehr"]:
		if will(t): print("--- ", t); await call("t_" + t)
	print("ERGEBNIS: %d ok, %d Fehler" % [ok, fehler]); quit(1 if fehler else 0)

# ================================================================ Netz und Kontext
func t_netz() -> void:
	var t0 := Time.get_ticks_msec(); await neu(); print("  Aufbau %d ms" % (Time.get_ticks_msec() - t0)); var n: RefCounted = pol.netz
	for r: Dictionary in pol.RUNDEN:
		var ids := PackedInt64Array([n.knoten(Vector2(r.p[0][0], r.p[0][1]))]); var wende := 0; var weit := 0.0
		for i in range(1, r.p.size()):
			var q := Vector2(r.p[i][0], r.p[i][1]); var k: int = n.knoten(q); weit = maxf(weit, geo.node_pos(k).distance_to(q)); if a.has("genau") and geo.node_pos(k).distance_to(q) > 12: print("     ", q, " -> ", geo.node_pos(k))
			var z: PackedInt64Array = n.weg(ids[-1], k, false, ids[-2] if ids.size() > 1 else -1)
			if z.size() < 2: wende += 100; continue
			if ids.size() > 1 and z[1] == ids[-2]: wende += 1; print("     Wende bei ", geo.node_pos(ids[-1]).round())
			if a.has("genau") and n.laenge(z) > 1.7 * geo.node_pos(z[0]).distance_to(geo.node_pos(z[-1])) + 120: print("     Umweg ", r.p[i - 1], r.p[i], " %.0f m" % n.laenge(z))
			ids.append_array(z.slice(1))
		var t := Time.get_ticks_usec(); var l: RefCounted = n.linie(ids); var us := Time.get_ticks_usec() - t; var raus := 0.0; var kmax := 0.0; var wo := Vector2.ZERO
		for i in l.n(): 
			# 0.2.2: gegen die GEBAUTE Fahrbahn messen (netz.rand), nicht gegen die Rohpunkte der Karte. Die liegen in Kurven bis 8 m neben der gebauten Strasse; bei (-105,494) meldete die alte Messung 2,2 m, obwohl der Wagen mitten auf dem Asphalt faehrt
			var d: float = n.rand(l.p[i]); if d > raus: raus = d; wo = l.p[i]
			kmax = maxf(kmax, l.k[i])
		if a.has("bild"): _linie_malen(l, str(a.bild) + r.name + ".json")
		pruefe("Runde " + r.name, wende == 0 and raus < 0.1 and kmax < 0.42, "%d m, Wenden %d, Wegpunkt daneben %.0f m, neben der Strasse %.1f m bei %s, engster Radius %.1f m, %d us, Halte %d" % [l.n(), wende, weit, raus, wo.round(), 1.0 / kmax, us, l.halt.size()])

func t_kontext() -> void:
	await neu(); var n: RefCounted = pol.netz; for k in pol.RUNDEN.size(): pol._platz_waehlen(k); print("  ", pol.RUNDEN[k].name, " parkt: ", pol._platz_an[k].map(func(x): return x[0]))
	var l: RefCounted = strecke([[15, 975], [0, 804]]); var i: int = l.n() / 2; var q: Vector2 = l.p[i]; var h: Vector2 = l.richtung(i); var t := Time.get_ticks_usec(); var c: Dictionary
	for k in 100: c = n.kontext(q, h)
	print("  kontext() %d us, lage() " % ((Time.get_ticks_usec() - t) / 100), c); t = Time.get_ticks_usec()
	for k in 100: n.lage(q, h)
	print("  lage() %d us" % ((Time.get_ticks_usec() - t) / 100))
	pruefe("Moensheimer Strasse", c.strasse and c.limit == 50.0 and not c.gegenrichtung and not c.gehweg, str(c.name))
	c = n.kontext(q, -h); pruefe("Gegenspur ist keine falsche Richtung", not c.gegenrichtung)
	var lr: Dictionary = geo.road_near(q, 10.0); var rn := Vector2(-h.y, h.x); var gw: Dictionary = n.kontext(lr.pos + rn * (float(geo.map.roads[lr.road].w) * .5 + 1.0), h)
	print("  neben der Fahrbahn: ", gw); if a.has("echt"): pruefe("Gehweg erkannt", gw.gehweg and not gw.strasse)
	# Kreisel falsch herum
	for r: Dictionary in geo.map.roads:
		if r.get("j") and r.k == "secondary" and r.p.size() > 5:
			var p0: Vector2 = geo.node_pos(int(r.p[2])); var p1: Vector2 = geo.node_pos(int(r.p[3])); var d := (p1 - p0).normalized() * float(r.o); c = n.kontext((p0 + p1) * .5, d); var c2: Dictionary = n.kontext((p0 + p1) * .5, -d)
			pruefe("Kreisel", not c.gegenrichtung and c2.gegenrichtung, str((p0 + p1) * .5)); break
	c = n.kontext(Vector2(900, 1400), Vector2(1, 0)); pruefe("Acker ist frei", not c.strasse and not c.gehweg)
	for r: Dictionary in geo.map.roads:
		if r.k == "track" and r.get("n") == "Winterhangweg": var p0: Vector2 = geo.node_pos(int(r.p[r.p.size() / 2])); c = n.kontext(p0, Vector2(1, 0)); pruefe("Feldweg", not c.strasse and c.feld, str(p0)); break

# ================================================================ Streife fahren
func t_streife() -> void:
	await neu(); puppe.setze(Vector2(-60, 900), Vector2(0, -1)); var weg := [0.0, 0.0]; var alt := [pol.wagen[0].p, pol.wagen[1].p]; var zu_schnell := 0.0; var raus := 0.0; var fest := 0.0; var park := [0.0, 0.0]; var sprung := 0.0; var aq := 0.0; var ab := 0.0; var min_: float = float(a.get("minuten", 6.0)); var t0 := Time.get_ticks_usec(); var spur := [[], []]; var wo := ""; var gew := [-999, -999]; var kratzer := {}; var kasten := PhysicsShapeQueryParameters3D.new(); var kb := BoxShape3D.new(); kb.size = Vector3(1.78, .8, 4.5); kasten.shape = kb; kasten.collision_mask = 2
	for w in pol.wagen: w.set_meta("nie_fern", true)
	for i in int(min_ * 3600):
		await physics_frame
		for k in 2:
			var w: Node = pol.wagen[k]; var d: float = w.p.distance_to(alt[k]); weg[k] += d; alt[k] = w.p; if w.parken: park[k] += 1.0 / 60
			if d > 1.0: sprung = maxf(sprung, d)
			if a.has("genau") and k == 0 and i % 300 == 0: print("   S%d t %.0f %s v %.1f wunsch %.1f auftrag %s s %.0f/%d luft %.1f hind %s fest %.1f wend %d rueck %.1f steht %.1f fern %s vorrat %d" % [k, i / 60.0, w.mitte().round(), w.v, w._wunsch, w.get_meta("auftrag"), w.s, w.linie.n() if w.linie else 0, w.luft, w.hindernis, w.fest, w.wendet, w.rueck, w.steht_bis, w.fern, w.get_meta("vorrat").size()])
			if w.wendet != 0: gew[k] = i
			if i % 6 == 0 and w.linie and w.wendet == 0:
				zu_schnell = maxf(zu_schnell, (w.v - w.linie.v[int(w.s)]) * 3.6); aq = maxf(aq, absf(w.aq)); ab = minf(ab, w.a); fest = maxf(fest, w.fest)
				if a.has("genau") and absf(w.aq) > 3.2: print("   QUER S%d %s v %.1f wunsch %.1f aq %.1f k %.2f/%.2f versatz %.2f s %.1f/%d lenk %.2f gier %.2f" % [k, w.mitte().snapped(Vector2(0.1, 0.1)), w.v, w._wunsch, w.aq, w.linie.k[int(w.s)], w.linie.k[mini(int(w.s) + 3, w.linie.n() - 1)], w.versatz, w.s, w.linie.n(), w.lenk, w.gier])
				var r: Dictionary = geo.road_near(w.mitte(), 12.0, func(q): return not q.k in ["footway", "path", "steps", "track"]); var x: float = 9.0 if r.is_empty() else r.dist + 0.93 - float(geo.map.roads[r.road].w) * .5
				if x > raus and not w.parken and w._halt_s < 0 and i - gew[k] > 300: raus = x; if x > 2.2 and a.has("genau"): print("     raus %.2f ort %s linie %s versatz %.2f v %.1f ids %s" % [x, w.mitte().round(), w.linie.p[int(w.s)].round(), w.versatz, w.v, Array(w.linie.ids.slice(maxi(0, w.linie.id[int(w.s)] - 2), w.linie.id[int(w.s)] + 4)).map(func(q): return geo.node_pos(q).round())]); wo = str(w.mitte().round())
			if i % 30 == 0: spur[k].append(w.mitte())
			if a.has("echt") and i % 12 == 0:                # Blech in Hauswand oder Mauer?
				kasten.transform = w.global_transform * Transform3D(Basis(), Vector3(0, .95, 0)); kasten.exclude = [w.get_rid()]
				for x: Dictionary in root.get_world_3d().direct_space_state.intersect_shape(kasten, 2): var sl := "%s bei %s" % [x.collider.name, str((w.mitte() / 4.0).round() * 4.0)]; kratzer[sl] = kratzer.get(sl, 0) + 1
	var us := (Time.get_ticks_usec() - t0) / (min_ * 3600)
	for k in 2: print("  Streife %d: %.0f m in %.0f min, geparkt %.0f s, Runde %s, %s" % [k + 1, weg[k], min_, park[k], pol.RUNDEN[int(pol.wagen[k].get_meta("runde"))].name, str(pol.wagen[k].zaehler)])
	pruefe("faehrt", weg[0] > min_ * 150 and weg[1] > min_ * 150); pruefe("haelt das Limit", zu_schnell < 6.0, "%.1f km/h drueber" % zu_schnell); pruefe("bleibt auf der Strasse", raus < 3.8, "%.2f m neben dem Rand bei %s" % [raus, wo]); pruefe("haengt nicht", fest < 9.0 and sprung < 1.0, "fest %.1f s, Sprung %.1f m" % [fest, sprung]); pruefe("faehrt ruhig", aq < 3.6 and ab > -5.0, "quer %.1f, Bremse %.1f m/s2" % [aq, ab]); print("  %.0f us je Takt (mit Engine)" % us)
	if a.has("echt"): pruefe("kratzt an keiner Wand", kratzer.is_empty(), str(kratzer))
	if a.has("bild"): _malen(spur)
	# Parken am Strassenrand
	var w: Node = pol.wagen[0]; stelle(w, strecke([[-376, 752], [-310, 889], [-121, 969], [15, 975]], false), 60.0); w.parke_bei(Vector2(-240, 970)); w.set_meta("park_t", 6.0); var t := 0.0; var stand := -1.0; var q := Vector2.ZERO
	while t < 90.0 and (stand < 0 or w.parken): await physics_frame; t += 1.0 / 60; if w.parken and stand < 0: stand = t; q = w.mitte()
	var r: Dictionary = geo.road_near(q, 12.0); pruefe("parkt am Rand und faehrt weiter", stand > 0 and t < stand + 9.0 and q.distance_to(Vector2(-240, 970)) < 8.0, "nach %.0f s bei %s, %.1f m neben der Mitte" % [stand, q.round(), r.dist]); await warte(8.0); pruefe("faehrt weiter", w.v > 3.0, "v %.1f" % w.v)
	
func _linie_malen(l: RefCounted, wo: String) -> void:
	var q := []
	for x: Vector2 in l.p: q.append([x.x, x.y])
	var fo := FileAccess.open(wo, FileAccess.WRITE); fo.store_string(JSON.stringify(q)); fo.close()

func _malen(spur: Array) -> void:
	var f := FileAccess.open(str(a.bild), FileAccess.WRITE); var o := []
	for s: Array in spur:
		var q := []
		for p: Vector2 in s: q.append([p.x, p.y])
		o.append(q)
	f.store_string(JSON.stringify(o)); f.close()

# ================================================================ Sehen
func wand(p: Vector3, g: Vector3, yaw := 0.0) -> StaticBody3D:
	var s := StaticBody3D.new(); s.collision_layer = 2; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = g; c.shape = b; s.add_child(c); root.add_child(s); s.global_position = p; s.rotation.y = yaw; return s

func t_sicht() -> void:
	await neu(); game.state.bikes.s51.parts.kennzeichen = "ken_ohne"; load("res://scripts/law/zulassung.gd").abmelden("s51"); var l: RefCounted = strecke([[15, 975], [0, 804]]); var w: Node = pol.wagen[0]; stelle(pol.wagen[1], strecke([[575, 853], [330, 959]]), 10.0)
	stelle(w, l, 40.0); w.parken = true; w.set_meta("park_t", 999.0); w.v = 0.0; await warte(0.3)
	var h: Vector2 = w.h; var q: Vector2 = w.mitte() + h * 25.0; puppe.setze(q, h, 8.0); await physics_frame
	pruefe("sieht das Moped vor sich", pol.sieht_es(w, puppe)); puppe.setze(w.mitte() - h * 20.0, h, 8.0); pruefe("hinter sich nicht", not pol.sieht_es(w, puppe)); puppe.setze(w.mitte() + h.rotated(1.25) * 20.0, h, 8.0); pruefe("ausserhalb vom Kegel nicht", not pol.sieht_es(w, puppe)); puppe.setze(w.mitte() + h * 60.0, h, 8.0); pruefe("zu weit weg nicht", not pol.sieht_es(w, puppe))
	puppe.setze(q, h, 8.0); var m: Vector2 = w.mitte() + h * 14.0; var x := wand(Vector3(m.x, pol.netz._y(m.x, m.y) + 3, m.y), Vector3(12, 8, .4), w.rotation.y); await warte(0.2)
	pruefe("nicht durch die Hauswand", not pol.sieht_es(w, puppe)); log_.seen = []; await warte(6.0); pruefe("hinter der Wand: kein Verdacht", pol.verdacht == 0.0 and log_.seen.all(func(x): return x == 0.0)); x.queue_free(); await warte(0.2)
	ev.time_changed.emit(23.0); await warte(.2); puppe.setze(l.punkt(w.s + 34.0), h, 8.0); puppe.st.headlight = false; pruefe("nachts ohne Licht schlechter zu sehen", not pol.sieht_es(w, puppe)); puppe.st.headlight = true; pruefe("nachts mit Licht schon", pol.sieht_es(w, puppe))

# ================================================================ Verdacht, Anhalten, Flucht
## ohne Schild, und die Streife hat sich diesmal zur Kontrolle entschlossen (sonst entscheidet der Wuerfel)
func _illegal() -> void: pol._blick = {routine = true}; _ohne_schild()
func _ohne_schild() -> void: load("res://scripts/law/zulassung.gd").abmelden("s51"); game.state.bikes.s51.parts.kennzeichen = "ken_ohne"
func _szene(orte: Array, tempo: float, vor := 22.0) -> void:
	var l := strecke(orte); puppe.linie = l; puppe.s = 60.0; puppe.v = tempo; puppe.ziel = tempo; stelle(pol.wagen[0], strecke(orte, false), 60.0 - vor); pol.wagen[0].v = minf(tempo, 13.0); await physics_frame

func t_verdacht() -> void:
	await neu(); _illegal(); await _szene([[15, 975], [0, 804], [-124, 448]], 11.0, 14.0); var t := 0.0; var hoch := 0.0
	while pol.phase == 0 and t < 20.0: await physics_frame; t += 1.0 / 60; hoch = maxf(hoch, pol.verdacht)
	pruefe("ohne Kennzeichen vor der Streife: Verdacht bis zum Anhalten", pol.phase == 1, "nach %.1f s" % t); print("  ", log_.say)
	# kurz gesehen, dann weg: Verdacht geht zurueck
	await neu(); _illegal(); await _szene([[15, 975], [0, 804], [-124, 448]], 11.0, 14.0); await warte(1.2); var v1: float = pol.verdacht; puppe.setze(Vector2(900, 1400), Vector2(0, 1)); await warte(14.0); pruefe("Verdacht baut sich ab", v1 > 0.1 and pol.verdacht == 0.0 and pol.phase == 0, "%.2f -> %.2f" % [v1, pol.verdacht])
	# legal: nie
	await neu(); await _szene([[15, 975], [0, 804], [-124, 448]], 13.0, 14.0); await warte(20.0); pruefe("legal: kein Verdacht", pol.verdacht == 0.0 and pol.phase == 0)
	# Papiere und Teile: selten, und nur ueber den Wuerfel je Begegnung
	await neu(); _ohne_schild(); await _szene([[15, 975], [0, 804], [-124, 448]], 11.0, 14.0); pol._blick = {routine = false}; await warte(15.0); pruefe("ohne Schild, aber sauber gefahren: nichts passiert", pol.verdacht == 0.0 and pol.phase == 0)
	var pa: Array[Dictionary] = []; pa.assign(load("res://scripts/law/zulassung.gd").maengel("s51")); var ch: float = pol._routine(pa); pruefe("ohne Schild und Anmeldung: Kontrolle nur selten (unter 15 % je Begegnung)", ch > 0.02 and ch < 0.15, "%.1f %%" % (ch * 100.0))
	await neu(); game.state.bikes.s51.parts.blinker = "bli_ohne"; pa.assign(load("res://scripts/law/zulassung.gd").maengel("s51")); ch = pol._routine(pa); pruefe("nur Blinker ab: fast nie", ch < 0.06, "%.1f %%" % (ch * 100.0)); game.state.bikes.s51.parts.blinker = "bli_stock"
	pa.clear(); pruefe("alles in Ordnung: nie", pol._routine(pa) == 0.0)
	# Wheelie vor der Streife
	await neu(); await _szene([[15, 975], [0, 804], [-124, 448]], 13.0, 18.0); puppe.st.wheelie = true; var folge: Array = []; pol.zustand_neu.connect(func(n_: String, _d: Dictionary) -> void: folge.append(n_)); await warte(14.0)
	pruefe("Wheelie: erst gucken, dann ermahnen, dann anhalten", folge.slice(0, 2) == ["guckt", "ermahnt"] and "haelt_an" in folge, str(folge)); pruefe("sie sagen warum", str(pol._grund.get("satz", "")).contains("Hinterrad"), str(pol._grund.get("satz", ""))); print("  ", log_.say + log_.toast)
	# Nach der Ermahnung sauber weiterfahren: Aufmerksamkeit baut sich ab
	await neu(); await _szene([[15, 975], [0, 804], [-124, 448], [-166, 310]], 11.0, 18.0); puppe.st.wheelie = true; t = 0.0
	while pol.zustand != "ermahnt" and t < 20.0: await physics_frame; t += 1.0 / 60
	puppe.st.wheelie = false; await warte(12.0); pruefe("nach der Ermahnung sauber gefahren: keine Kontrolle", pol.statistik.anhalten == 0 and pol.verdacht == 0.0 and pol.zustand == "ruhe", "%s %.2f" % [pol.zustand, pol.verdacht])

func _zeige(t: float) -> void:
	if a.has("genau") and int(t * 60 + .5) % 60 == 0: for w: Node in pol.wagen: print("     t %.0f verd %.2f puppe v %.1f halt %.1f frist %.1f | wagen v %.2f wunsch %.2f d %.1f sieht %s sonder %s wendet %d luft %.1f fest %.1f rueck %.1f parken %s ort %s" % [t, pol.verdacht, puppe.v, pol._halt_t, pol._frist, w.v, w._wunsch, w.get_meta("abstand"), w.get_meta("sieht"), w.sonder, w.wendet, w.luft, w.fest, w.rueck, w.parken, w.mitte().round()])
func t_anhalten() -> void:
	await neu(); game.state.money = 500; _illegal(); await _szene([[15, 975], [0, 804], [-124, 448], [-166, 310]], 11.0, 14.0); var t := 0.0
	while pol.phase == 0 and t < 20.0: await physics_frame; t += 1.0 / 60; _zeige(t)
	await warte(1.5); puppe.ziel = 0.0; t = 0.0; var nah := 99.0
	while pol.phase == 1 and t < 25.0:
		await physics_frame; t += 1.0 / 60; nah = minf(nah, puppe.global_position.distance_to(pol.wagen[0].global_position))
		_zeige(t)
	pruefe("angehalten -> Kontrolle", pol.phase == 4, "nach %.1f s, Abstand %.1f m" % [t, nah]); pruefe("Eingabe gesperrt", not puppe.frei); t = 0.0
	while pol.phase == 4 and t < 40.0: await physics_frame; t += 1.0 / 60
	pruefe("Kontrolle geht vorbei", pol.phase == 0 and puppe.frei, "%.1f s" % t); pruefe("Bussgeld", log_.busted.size() == 1 and log_.busted[0] > 0 and game.state.money < 500, "%s, Geld %d" % [log_.busted, game.state.money]); pruefe("nur Stufe 1 (Kelle), keine Verfolgung", log_.wanted.max() == 1 and log_.wanted[-1] == 0, str(log_.wanted)); print("  ", "\n  ".join(log_.say + log_.toast))
	puppe.ziel = 11.0; await warte(40.0); pruefe("danach Ruhe (Schonfrist)", pol.phase == 0 and pol.verdacht == 0.0)

func _jagd(orte: Array, tempo: float, sek: float, haerte := "locker", ag := 1.6) -> Dictionary:
	await neu(haerte); _illegal(); await _szene(orte, minf(tempo, 11.5), 14.0); var o := {verfolgt = -1.0, nah = 99.0, stufe = 0, ende = -1.0, abstand = [], fest = 0.0, vmax = 0.0, aq = 0.0}
	for i in int(sek * 60):
		await physics_frame; var t := i / 60.0
		if pol.phase != 0: puppe.ziel = tempo; puppe.ag = ag; puppe.kurve = 5.0
		if pol.phase == 2 and o.verfolgt < 0: o.verfolgt = t
		if o.verfolgt >= 0 and pol.phase == 0 and o.ende < 0: o.ende = t; break
		o.stufe = maxi(o.stufe, pol.stufe)
		for w in pol.wagen:
			var lk := _luecke(w); if absf(w.v) > 0.5: o.nah = minf(o.nah, lk)      # das Moped faehrt hier auf Schienen und kann einem stehenden Wagen nicht ausweichen
			if a.has("nah") and lk < 0.6 and i % 6 == 0: var rel: Vector2 = Vector2(puppe.global_position.x, puppe.global_position.z) - w.mitte(); print("   NAH t %.1f nr %d %s %.2f m, vor %.1f rechts %.1f, v %.1f moped %.1f ueber %d wendet %d rueck %.1f quer %s versatz %.1f vz %.1f winkel %.0f bei %s" % [t, w.nr, str(w.get_meta("rolle", "")), lk, rel.dot(w.h), rel.dot(Vector2(-w.h.y, w.h.x)), w.v, puppe.v, w.ueber, w.wendet, w.rueck, str(w.steht_quer) + str(not w.quer.is_empty()), w.versatz, w._vz, rad_to_deg(w.h.angle_to(puppe.linie.richtung(int(puppe.s)))), w.mitte().round()])
			if w.sonder: o.fest = maxf(o.fest, w.fest); o.vmax = maxf(o.vmax, w.v * 3.6); o.aq = maxf(o.aq, absf(w.aq))
		if i % 300 == 0: o.abstand.append(int(puppe.global_position.distance_to(pol.wagen[0].global_position)))
		if puppe.s > puppe.linie.n() - 30: puppe.ziel = tempo; break
	return o
func _luecke(w: Node) -> float:                    ## Blech zu Moped
	var q: Vector2 = Vector2(puppe.global_position.x, puppe.global_position.z) - w.mitte(); var l: float = absf(q.dot(w.h)) - (w.BUG + w.HECK) * 0.5; var c: float = absf(q.dot(Vector2(-w.h.y, w.h.x))) - w.HALB;          # das Kraftrad ist schmaler und kuerzer als ein Kombi
	return Vector2(maxf(l, 0), maxf(c, 0)).length()

const LANG := [[17, 1092], [15, 975], [0, 804], [-124, 448], [-166, 310], [-266, 325], [-566, 245], [-656, 333], [-637, 484], [-458, 610], [-310, 889], [-121, 969], [15, 975], [17, 1092], [59, 1127], [241, 1004], [575, 853], [984, 811]]
func t_flucht() -> void:
	if a.has("nah"):
		for i in 2: var x := await _jagd([[15, 975], [0, 804], [-93, 509], [167, 448], [224, 569], [327, 760], [233, 745], [330, 959], [286, 878], [-6, 452], [-93, 509], [0, 804], [15, 975]], 16.0, 130.0); print("   nah ", x.nah)
		return
	var o := await _jagd(LANG, 17.0, 150.0); pruefe("weiterfahren -> Verfolgung", o.verfolgt > 0, str(o)); pruefe("hoert nicht von selbst auf", o.ende < 0.0 or pol.phase == 4, "%.0f s" % o.ende); pruefe("rammt nie", o.nah > 0.45, "naechster Abstand %.1f m" % o.nah); pruefe("locker: hoechstens Stufe 3", o.stufe == 3, "Stufe %d" % o.stufe); pruefe("haengt nicht", o.fest < 5.0, "%.1f s" % o.fest)
	o = await _jagd(LANG, 27.0, 120.0, "locker", 3.2); pruefe("getuntes Moped (97 km/h) kann davonfahren", o.ende > 0, str(o))
	o = await _jagd([[15, 975], [0, 804], [-93, 509], [167, 448], [224, 569], [327, 760], [233, 745], [330, 959], [286, 878], [-6, 452], [-93, 509], [0, 804], [15, 975]], 16.0, 130.0); pruefe("Verfolgung durch Wohnstrassen", o.nah > 0.45 and o.fest < 5.0, str(o))

func t_feldweg() -> void:
	await neu(); _illegal(); await _szene(LANG, 11.0, 14.0); var t := 0.0
	while pol.phase != 2 and t < 60.0: await physics_frame; t += 1.0 / 60; puppe.ziel = 11.0 if pol.phase == 0 else 17.0
	pruefe("Verfolgung laeuft", pol.phase == 2); await warte(3.0)
	# quer ueber die Wiese davon (kein Weg fuer Autos)
	var q := Vector2(puppe.global_position.x, puppe.global_position.z); var h := Vector2(1, 0.12).normalized(); t = 0.0; puppe.linie = null
	while pol.phase != 0 and t < 90.0: await physics_frame; t += 1.0 / 60; q += h * 9.0 / 60.0; puppe.v = 9.0; puppe._lege(q, h, .016)
	pruefe("ueber Wiese und Gassen abgehaengt", pol.phase == 0, "nach %.0f s" % t); pruefe("Funk meldet Verlust", log_.say.any(func(x): return x.begins_with("Funk")), str(log_.say.slice(-2))); pruefe("Stufe wieder 0", log_.wanted[-1] == 0, str(log_.wanted))
	puppe.setze(Vector2(1300, 1800), Vector2(0, 1)); await warte(40.0)          # weit weg damit: die Puppe blieb sonst mit 9 m/s auf dem Tacho am Feldrand stehen, wurde wiedergefunden und die Jagd ging von vorn los
	var w: Node = pol.wagen[0]; var ab: Vector2 = w.mitte(); var weg := 0.0          # ueber 15 s statt eines einzigen Blicks: an einer Haltlinie darf er gerade stehen
	for i in 15:
		await warte(1.0); weg = maxf(weg, w.mitte().distance_to(ab))
		if a.has("genau"): print("   W %s v %.1f wunsch %.1f s %.0f/%d wend %d rueck %.1f fest %.1f klemm %.1f steht %.1f halt %d luft %.1f hind %s daneben %.2f k %.2f auftrag %s phase %d sonder %s parken %s wer %s" % [w.mitte().snapped(Vector2(0.1, 0.1)), w.v, w._wunsch, w.s, w.linie.n(), w.wendet, w.rueck, w.fest, w._klemm_t, w.steht_bis, w._halt_i, w.luft, w.hindernis, w._daneben(w.p, w.h), w.linie.k[int(w.s)], w.get_meta("auftrag"), pol.phase, w.sonder, w.parken, str(log_.say.slice(-3))])
	pruefe("Streife faehrt wieder normal", not w.sonder and (weg > 8.0 or w.parken or w.fern), "in 15 s %.0f m weit, v %.1f fest %.1f fern %s" % [weg, w.v, w.fest, w.fern])
	# Er bleibt 30 bis 50 m abseits der Strasse einfach stehen: Der Wagen bleibt auf der Strasse, die Beamten laufen hin
	stelle(w, strecke([[15, 975], [0, 804], [-124, 448], [-166, 310]], false), 30.0); await warte(1.0); var platz := Vector2.INF
	for r in [44.0, 36.0, 30.0]:
		for i in 24:
			var z: Vector2 = w.mitte() + Vector2.RIGHT.rotated(TAU * i / 24.0) * r; var st := PhysicsRayQueryParameters3D.create(Vector3(w.mitte().x, pol.netz._y(w.mitte().x, w.mitte().y) + 1.5, w.mitte().y), Vector3(z.x, pol.netz._y(z.x, z.y) + 1.2, z.y), 2)
			if platz == Vector2.INF and pol.netz.lage(z, Vector2.RIGHT, true, 12.0).is_empty() and pol.get_world_3d().direct_space_state.intersect_ray(st).is_empty(): platz = z
	if platz == Vector2.INF: print("   kein freier Platz abseits gefunden"); return
	_illegal(); puppe.setze(platz, Vector2(0, 1), 0.0); pol._ruhe = 0.0; pol._anhalten(w); pol._neu(pol.Ph.VERFOLGUNG); pol.jagd.beginn(); t = 0.0; var neben := 0.0
	while pol.phase != 4 and t < 60.0: await physics_frame; t += 1.0 / 60; neben = maxf(neben, w._daneben(w.p, w.h))
	pruefe("steht abseits: sie laufen hin", pol.phase == 4 and neben < 0.05, "nach %.0f s, Phase %d, Wagen %.0f m weg, Raeder %.2f m neben der Strasse" % [t, pol.phase, platz.distance_to(pol._erster.mitte()) if pol._erster else -1.0, maxf(0.0, neben)])

func t_stufen() -> void:
	var o := await _jagd(LANG + LANG, 16.5, 260.0); pruefe("locker: nie ueber 3", o.stufe <= 3 and o.stufe >= 2, str(o)); o = await _jagd(LANG + LANG, 16.5, 150.0, "normal"); pruefe("normal: steigert sich", o.stufe >= 3, str(o)); o = await _jagd(LANG + LANG, 16.5, 200.0, "hart"); pruefe("hart: bis 5", o.stufe >= 4, str(o)); pruefe("hart: rammt trotzdem nie", o.nah > 0.45, "%.2f m" % o.nah)
func t_aus() -> void:
	var o := await _jagd(LANG, 17.0, 60.0, "aus"); pruefe("aus: keine Reaktion", o.verfolgt < 0 and pol.verdacht == 0.0 and log_.seen.filter(func(x): return x > 0.0).is_empty() and pol.wagen[0].v + pol.wagen[1].v >= 0.0, str(o))
func t_mehrspieler() -> void:
	await neu(); _illegal(); var l := strecke(LANG); var fremd := Puppe.new(); fremd.netz = pol.netz; fremd.remote = true; root.add_child(fremd); fremd.linie = l; fremd.s = 60.0; fremd.v = 12.0; fremd.ziel = 12.0; fremd.st.wheelie = true; stelle(pol.wagen[0], strecke(LANG, false), 45.0); puppe.setze(Vector2(-300, 1000), Vector2(0, 1)); await warte(20.0)
	pruefe("fremder Fahrer loest nichts aus", pol.phase == 0 and pol.verdacht == 0.0); game.player = fremd; await warte(3.0); pruefe("ferngesteuertes Moped als Spieler: nichts", pol.phase == 0); game.player = puppe; fremd.queue_free()
func t_versteck() -> void:
	await neu(); _illegal(); await _szene(LANG, 11.0, 14.0); var t := 0.0
	while pol.phase != 2 and t < 60.0: await physics_frame; t += 1.0 / 60; puppe.ziel = 11.0 if pol.phase == 0 else 17.0
	pol.give_up(true); pruefe("beim Reinfahren gesehen: wartet noch", pol.phase == 2); await warte(16.0); pruefe("dann Abbruch", pol.phase == 0); await neu(); _illegal(); await _szene(LANG, 11.0, 14.0); t = 0.0
	while pol.phase != 2 and t < 60.0: await physics_frame; t += 1.0 / 60; puppe.ziel = 11.0 if pol.phase == 0 else 17.0
	pol.give_up(); pruefe("ungesehen: sofort Ruhe", pol.phase == 0 and pol.stufe == 0)

# ================================================================ Fahrweise: jeder Grund einzeln, und der Satz dazu
func t_fahrweise() -> void:
	const ORT := [[15, 975], [0, 804], [-124, 448], [-166, 310]]
	for f: Array in [["tempo", func() -> void: puppe.ziel = 20.0; puppe.v = 20.0; puppe.kurve = 9.0; puppe.ag = 2.5, "mit "], ["stoppie", func() -> void: puppe.st.stoppie = true, "Hinterrad"], ["drift", func() -> void: puppe.st.slip_side = 4.0, "quer"], ["licht", func() -> void: puppe.st.headlight = false, "Licht"]]:
		await neu("normal", 23.0 if f[0] == "licht" else 15.0); await _szene(ORT, 11.0, 12.0); f[1].call(); var t := 0.0
		while pol.zustand in ["ruhe", "guckt"] and t < 25.0: await physics_frame; t += 1.0 / 60
		var g: Dictionary = pol.grund(); pruefe("%s faellt auf" % f[0], pol.zustand in ["ermahnt", "haelt_an"] and g.id == f[0], "%s nach %.1f s: %s" % [pol.zustand, t, g.satz]); pruefe("%s: Satz passt" % f[0], str(g.satz).contains(f[2]))
	for e: Array in [["rot", 2, "Rot"], ["vorfahrt", 2, "Vorfahrt"], ["gefaehrdet", 2, "springen"], ["rempler", 3, "angefahren"], ["unfallflucht", 3, "weitergefahren"]]:
		await neu("normal"); await _szene(ORT, 11.0, 12.0); await warte(.5); pol.melden(e[0], e[0], e[1]); await warte(.5)
		pruefe("%s: Reaktion" % e[0], pol.zustand != "ruhe" and str(pol.grund().satz).contains(e[2]), "%s %.2f %s" % [pol.zustand, pol.verdacht, pol.grund().satz])
	await neu("normal"); await _szene(ORT, 11.0, 12.0); puppe.setze(Vector2(900, 1400), Vector2(0, 1)); pol.melden("rot", "Rot", 2); await warte(2.0); pruefe("niemand hat es gesehen: nichts", pol.verdacht == 0.0 and pol.zustand == "ruhe")
	# Tempo-Satz mit echten Zahlen
	var s1: String = pol.grund_von([{id = "tempo", schwere = 2, wert = 38.0, limit = 30.0, kmh = 71.0, text = ""}]).satz; pruefe("Satz Tempo 30", s1 == "Du warst mit 71 in der 30er-Zone.", s1)
	# Rempler, dann abhauen
	await neu("normal"); await _szene(ORT, 11.0, 40.0); pol.melden("rempler", "Auto angefahren", 2); pol._extern.clear(); await warte(7.0); pruefe("weitergefahren nach dem Rempler: Fahrerflucht", pol.akte.any(func(x): return x.id == "unfallflucht") or pol._unfall.is_empty() == false, str(pol.akte))

# ================================================================ Fussgaenger springt weg: Schuld hat nur, wer ihn wirklich fast erwischt haette
class Boden extends Node:
	var n: RefCounted
	func ground_y(x: float, z: float, _y := INF) -> float: return n._y(x, z)
## Ein Mitspieler steht zu Fuss auf der Fahrbahn (net/mitfuss.gd): Die Streife bremst oder faehrt mit Abstand vorbei
class Freund extends Node3D:
	class Lauf:
		var an := true; var ort := Vector3.ZERO
	var fuss := Lauf.new()
func t_mitfuss() -> void:
	for quer: float in [0.4, 1.4, 2.6]:
		await neu(); var l := strecke([[15, 975], [0, 804], [-124, 448]]); var w: Node = pol.wagen[0]; for x in pol.wagen: x.set_meta("nie_fern", true)
		stelle(w, l, 20.0); w.v = 12.0; var h: Vector2 = l.richtung(75); var q: Vector2 = l.p[75] + Vector2(-h.y, h.x) * quer
		var fr := Freund.new(); root.add_child(fr); fr.add_to_group("mitspieler"); fr.fuss.ort = Vector3(q.x, pol.netz._y(q.x, q.y), q.y); var nah := 99.0
		for i in 60 * 16:
			await physics_frame; var e: Vector2 = q - w.mitte(); if absf(w.v) > .2: nah = minf(nah, Vector2(maxf(absf(e.dot(w.h)) - 2.34, 0.0), maxf(absf(e.dot(Vector2(-w.h.y, w.h.x))) - .94, 0.0)).length())
		pruefe("Mitspieler zu Fuss %.1f m rechts der Mitte" % quer, nah > .25, "naechster Abstand %.2f m, Tempo am Ende %.1f" % [nah, w.v]); fr.queue_free(); await physics_frame
func t_fussgaenger() -> void:
	const ORT := [[15, 975], [0, 804], [-124, 448], [-166, 310]]
	await neu("normal"); pol.queue_free(); pol = null; var traffic: Variant = game.settings.get("traffic"); game.settings.traffic = 0.0
	var l: Node3D = load("res://scripts/life/life.gd").new(); l.nur = ["passanten"]; l.bilder = false; welt.add_child(l); await l.build(welt)
	pol = load(str(a.get("pol", "res://scripts/life/police.gd"))).new(); pol.bilder = false; l.add_child(pol); pol.setup(welt); l.police = pol; l.verkehr.streife = pol; var bo := Boden.new(); bo.n = pol.netz; root.add_child(bo); l.netz.boden = bo
	var pa: Node = l.passanten; pa.bilder = false; pa.dichte = 0.0; var f: RefCounted = pa._neu(0, 5.0, 1); var freund := Node3D.new(); root.add_child(freund)
	var hin := func(q: Vector2) -> void:
		if not f in pa.leute: pa.leute.append(f)
		f.st = pa.STEHEN; f.t = 99.0; f.p = Vector3(q.x, pol.netz._y(q.x, q.y), q.y); f.y_z = f.p.y; l.verkehr.kamera = f.p
	for fall: String in ["steht", "weit weg", "Mitspieler", "bremst", "Abstand", "zu knapp"]:
		pol._ende(); pol._ruhe = 0.0; for x in pol.wagen: x.set_meta("nie_fern", true)
		var v0 := 0.0 if fall in ["steht", "Mitspieler"] else 8.0; await _szene(ORT, v0, 12.0); puppe.quer = 0.35; puppe.frei = true; pol.wagen[0].v = v0; var hoch := 0.0; var gesehen := false; var akte: Array = []; var satz := ""; var n0: int = pa.statistik.spruenge
		var wo := func(vor: float, quer: float) -> Vector2: var i := int(puppe.s + vor); var h: Vector2 = puppe.linie.richtung(i); return puppe.linie.punkt(float(i)) + Vector2(-h.y, h.x) * quer
		hin.call(wo.call(6.0, 2.6) if fall in ["steht", "Mitspieler"] else (wo.call(30.0, 70.0) if fall == "weit weg" else wo.call(26.0, {"Abstand": 0.35 + 1.12}.get(fall, 0.5))))
		for i in 420:
			if i % 30 == 5 and (fall == "steht" or fall == "weit weg" and i < 40): pa._springen(f, Vector2(1, 0))
			if fall == "Mitspieler":
				if i == 1: freund.add_to_group("mitspieler")
				var d: Vector2 = puppe.linie.richtung(int(puppe.s + 6.0)); var q: Vector2 = Vector2(f.p.x, f.p.z) if i == 1 else Vector2.ZERO; if i == 1: freund.set_meta("ab", q - d * 30.0)
				if i > 0: var z: Vector2 = freund.get_meta("ab") + d * 9.0 * i / 60.0; freund.global_transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y)), Vector3(z.x, pol.netz._y(z.x, z.y), z.y)); freund.set_meta("velocity", Vector3(d.x, 0, d.y) * 9.0)
			if fall == "bremst" and pa.statistik.spruenge > n0: puppe.frei = false
			await physics_frame; hoch = maxf(hoch, pol.verdacht); gesehen = gesehen or pol.sieht
			if not pol.akte.is_empty(): akte = pol.akte.map(func(x: Dictionary) -> String: return x.id); satz = pol.grund().satz
		if freund.is_in_group("mitspieler"): freund.remove_from_group("mitspieler")
		var n: int = pa.statistik.spruenge - n0; var schuld: bool = hoch > 0.0 or not akte.is_empty()
		pruefe("Fußgänger springt, %s: %s" % [fall, "faellt auf" if fall == "zu knapp" else "keine Schuld"], n > 0 and gesehen and schuld == (fall == "zu knapp"), "Spruenge %d, Verdacht %.2f, %s, %s" % [n, hoch, pol.zustand, satz])
		if fall == "zu knapp": pruefe("nur einmal gezaehlt, Satz passt", akte == ["gefaehrdet"] and satz.contains("springen"), "%s %s" % [akte, satz])
	game.settings.traffic = traffic; l.queue_free(); freund.queue_free(); bo.queue_free(); pol = null; await physics_frame

# ================================================================ Abschuetteln: kurz aus der Sicht, dann ist nach 25 bis 60 s Ruhe
func t_abschuetteln() -> void:
	for h: Array in [["locker", 12.0, 55.0], ["normal", 40.0, 135.0], ["hart", 50.0, 170.0]]:
		await neu(h[0]); _illegal(); await _szene(LANG, 11.0, 14.0); var t := 0.0
		while pol.phase != 2 and t < 60.0: await physics_frame; t += 1.0 / 60; puppe.ziel = 11.0 if pol.phase == 0 else 16.5
		await warte(4.0); t = 0.0; var q := Vector2(puppe.global_position.x, puppe.global_position.z); var r2: Vector2 = puppe.linie.richtung(int(puppe.s)); var ri := Vector2(-r2.y, r2.x); puppe.linie = null
		while pol.phase != 0 and t < 300.0: await physics_frame; t += 1.0 / 60; puppe.v = 10.0; q += ri * puppe.v / 60.0; puppe._lege(q if t < 20.0 else Vector2(1400, 1900), ri, .016)      # querfeldein zur Seite weg, nach 200 m gut versteckt
		pruefe("%s: abgehaengt" % h[0], t > h[1] and t < h[2], "nach %.0f s" % t); pruefe("%s: Zustand verloren" % h[0], pol.zustand == "verloren", pol.zustand)

# ================================================================ Fahndung, Umdrehen, Schlangenlinien, Knall, Gehoer
func t_merken() -> void:
	await neu("normal"); game.state.figur = {jacke = "#aa0000", hose = "#222222", helm = "#ffffff", helm_art = "integral"}
	var M: GDScript = load("res://scripts/life/police_merken.gd"); pol.merken.merken(puppe, [], {id = "tempo"}); var bild: Dictionary = pol.merken.bild
	pruefe("gleich: passt", M.gleich(bild, M.aussehen(puppe)) >= 0.99); game.state.figur.jacke = "#00aa00"; pruefe("umgezogen: passt nicht mehr", M.gleich(bild, M.aussehen(puppe)) < 0.75, "%.2f" % M.gleich(bild, M.aussehen(puppe)))
	game.state.figur.jacke = "#aa0000"; var alt: String = game.state.current; if not game.state.bikes.has("schwalbe"): game.state.bikes.schwalbe = game.stock_config("schwalbe")
	game.state.current = "schwalbe"; pruefe("anderes Moped: passt nicht mehr", M.gleich(bild, M.aussehen(puppe)) < 0.75); game.state.current = alt
	for f: Array in [["gleiches Aussehen: wird wiedererkannt", "#aa0000", true], ["umgezogen: faehrt unbehelligt vorbei", "#00aa00", false]]:
		pol._ende(); pol._ruhe = 0.0; game.state.figur.jacke = "#aa0000"; pol.merken.merken(puppe, [], {id = "tempo"}); game.state.figur.jacke = f[1]; await _szene([[15, 975], [0, 804], [-124, 448], [-166, 310]], 11.0, 16.0); var t := 0.0
		while pol.phase == 0 and t < 9.0: await physics_frame; t += 1.0 / 60
		pruefe(f[0], (pol.phase == 1) == f[2], "nach %.1f s, %s" % [t, pol.grund().satz])
	pol.merken.merken(puppe, [], {}); pol.merken.schau(puppe, false, 999.0, 601.0); pruefe("nach zehn Minuten vergessen", not pol.merken.aktiv())

func t_aufpassen() -> void:
	const ORT := [[15, 975], [0, 804], [-124, 448], [-166, 310]]
	# Schlangenlinien
	await neu("normal"); await _szene(ORT, 11.0, 12.0); var t := 0.0
	while pol.zustand in ["ruhe", "guckt"] and t < 20.0: await physics_frame; t += 1.0 / 60; puppe.quer = 0.35 + 1.1 * sin(t * 5.0); puppe.st.velocity = Vector3(puppe.st.velocity.x, 0, puppe.st.velocity.z).rotated(Vector3.UP, 0.42 * cos(t * 5.0))
	pruefe("Schlangenlinien fallen auf", pol.zustand in ["ermahnt", "haelt_an"] and pol.akte.any(func(x): return x.id == "slalom"), "%s nach %.1f s" % [pol.zustand, t])
	# Vor der Streife umdrehen
	var zahl := 0
	for i in 4:
		await neu("hart"); var l := strecke(ORT, false); var w: Node = pol.wagen[0]; stelle(w, l, 120.0); stelle(pol.wagen[1], strecke([[575, 853], [330, 959]]), 10.0); var ids: PackedInt64Array = l.ids.duplicate(); ids.reverse(); var g: RefCounted = pol.netz.linie(ids, false); puppe.linie = g; puppe.s = auf(g, l.punkt(195.0)); puppe.v = 9.0; puppe.ziel = 9.0; await warte(1.6)
		puppe.linie = l; puppe.s = auf(l, Vector2(puppe.global_position.x, puppe.global_position.z)); puppe.v = 5.0; await warte(3.0); if pol.akte.any(func(x): return x.id == "umgedreht") or pol.zustand != "ruhe": zahl += 1
	pruefe("vor der Streife umgedreht: sie schauen nach", zahl >= 3, "%d von 4" % zahl)
	# Boeller
	await neu("normal"); await _szene(ORT, 0.0, 60.0); var wk: Node = pol.wagen[0]; puppe.setze(wk.mitte() - wk.h * 75.0, wk.h); puppe.st.throttle = 0.0; var ort: Vector2 = strecke(ORT, false).punkt(170.0); pol.knall(Vector3(ort.x, 0, ort.y)); var nah := 999.0; t = 0.0
	while t < 30.0:
		await physics_frame; t += 1.0 / 60; nah = minf(nah, wk.mitte().distance_to(ort))
		if a.has("zeig") and int(t * 60.0) % 120 == 0: print("   %.0f s  %s v %.1f soll %.1f rest %.0f nach %.0f m  %s stil %s max %.0f park %s halt %s fest %.1f knall %s" % [t, wk.mitte().round(), wk.v, wk.soll if "soll" in wk else -1.0, wk.rest(), wk.mitte().distance_to(ort), wk.get_meta("auftrag"), wk.stil.get("name", ""), wk.tempo_max, wk.parken, wk.halt_bei, wk.fest, pol._knall.get("t")])
	pruefe("Knall lockt eine Streife an", nah < 26.0, "bis auf %.0f m" % nah); pruefe("Funk dazu", log_.say.any(func(x): return x.contains("Knall")), str(log_.say)); await warte(30.0); pruefe("danach wieder Streife", pol._knall.is_empty() and str(wk.get_meta("auftrag")) == "streife")
	# Gehoer: lauter Auspuff um die Ecke
	for f: Array in [["lauter Auspuff wird gehoert", 1.5, true], ["leises Moped nicht", 0.3, false]]:
		await neu("normal"); var l := strecke(ORT); var w: Node = pol.wagen[0]; stelle(w, l, 60.0); w.parken = true; w.v = 0.0; w.set_meta("park_t", 999.0); stelle(pol.wagen[1], strecke([[575, 853], [330, 959]]), 10.0); puppe.set_meta("laut", f[1]); puppe.st.throttle = 1.0; puppe.st.rpm = 6500.0; var hoch := 0.0; t = 0.0
		while t < 4.0: await physics_frame; t += 1.0 / 60; puppe.setze(w.mitte() - w.h * (45.0 - t), w.h, 8.0); hoch = maxf(hoch, pol.verdacht)
		pruefe(f[0], (hoch > 0.05) == f[2], "Aufmerksamkeit %.2f" % hoch)

## Quer stehende Wagen: Passt ein Lenker durch? Steht keiner in einer Mauer?
func t_sperre() -> void:
	await neu("normal"); var J: RefCounted = pol.jagd; var n := 0; var schmal := 99.0; var breit := 0.0; var quer := 0; pol.stufe = 4; var w: Node = pol.wagen[0]
	for p: Array in [[-124, 448], [0, 804], [-310, 889], [330, 640], [-458, 610], [575, 853], [59, 1127], [-160, 757], [233, 745], [-566, 245]]:
		var kn: int = pol.netz.knoten(Vector2(p[0], p[1]), true); var kk := -1; var bd := 1e9
		for q: int in J.d.an: var dd: float = geo.node_pos(q).distance_to(geo.node_pos(kn)); if dd < bd and pol.netz._a_j.has_point(q): bd = dd; kk = q
		for k: RefCounted in J.d.an.get(kk, []):
			var x: Dictionary = J._sperrplatz(w, {k = k, n = kk, ort = geo.node_pos(kk), ri = -J.d.ab_richtung(k, kk)}); if x.is_empty(): continue
			n += 1; schmal = minf(schmal, x.luecke); breit = maxf(breit, x.luecke); var ids: PackedInt64Array = k.ids.duplicate(); if ids[0] != kk: ids.reverse()
			var li: RefCounted = pol.netz.linie(ids, true); w.setze(li, maxf(0.0, auf(li, x.ort) - 8.0)); w.v = 6.0          # wie im Spiel (police_jagd.gd): erst 5 bis 13 m davor. Seit 0.2.2 muss die ganze Rutschbahn auf der Fahrbahn liegen, von der Kreuzung aus quer ueber die Kurve geht es nicht mehr
			if w.quer_an(x.ort, x.h):
				for i in 200:
					w._quer_takt(1.0 / 60.0)
					if w.steht_quer: break
			if w.steht_quer: quer += 1
			w.loesen(); await physics_frame
	pruefe("Sperrplaetze gefunden", n >= 6, "%d" % n); pruefe("Luecke fuer einen Lenker (0,75 m) mit Luft", schmal >= 1.9, "schmalste %.2f m, breiteste %.2f m" % [schmal, breit]); pruefe("Wagen rutscht quer hinein", quer >= n - 1, "%d von %d" % [quer, n])

## Die Motorradstreife kommt auch ueber Fusswege hinterher, der Kombi nicht
## Faehrt eine Streife vor ihm her, bremst sie ihn aus; hinten haengt die andere: Er steht und wird kontrolliert
func t_davor() -> void:
	await neu("normal"); _illegal(); await _szene(LANG, 11.0, 14.0); var t := 0.0
	while pol.phase != 2 and t < 60.0: await physics_frame; t += 1.0 / 60; puppe.ziel = 11.0 if pol.phase == 0 else 13.0
	pol._stufe(3); pol._verstaerkung(); await warte(0.5); var w: Node = pol.wagen.filter(func(x: Node) -> bool: return x != pol._erster and x.sonder)[0]
	pol._jagd_t = 100.0; var l := strecke(LANG); stelle(w, l, auf(l, Vector2(puppe.global_position.x, puppe.global_position.z)) + 24.0); w.v = 13.0; var drei := false; var nah := 99.0; t = 0.0
	while pol.phase == 2 and t < 45.0:
		await physics_frame; t += 1.0 / 60; drei = drei or w.ueber == 3; if absf(w.v) > 0.5: nah = minf(nah, _luecke(w))
		var rel: Vector2 = w.mitte() - Vector2(puppe.global_position.x, puppe.global_position.z); puppe.ziel = clampf(w.v + (rel.length() - 8.0) * 0.5, 0.0, 13.0) if rel.length() < 22.0 and rel.dot(w.h) > 0.0 else 13.0
		if a.has("laut") and int(t * 60) % 30 == 0: print("   %.1f s ueber %d v %.1f moped %.1f abstand %.1f %s wunsch %.1f ue_v %.1f luft %.1f k %.3f rest %.0f wendet %d" % [t, w.ueber, w.v, puppe.v, rel.length(), w.get_meta("rolle", ""), w._wunsch, w._ue_v, w.luft, w.linie.k[int(w.s) + 4], w.rest(), w.wendet])
	pruefe("vor ihm: bleibt davor und bremst aus", drei, "nach %.0f s" % t); pruefe("steht und wird kontrolliert", pol.phase == 4, "Phase %d, Moped %.1f m/s" % [pol.phase, puppe.v]); pruefe("ohne Beruehrung", nah > 0.45, "%.2f m" % nah)
## Seit 0.2.2 faehrt auch das Kraftrad nicht mehr ueber Fusswege und Pfade (Vorgabe: hoechstens befahrbare, wirklich breite Wege ohne Hindernis).
## Frueher verlangte diese Pruefung die Fahrt auf dem Fussweg; jetzt folgt es auf befestigten Feldwegen ab 2,5 m, und Fusswege duerfen gar nicht im Netz sein.
func t_kraftrad() -> void:
	await neu("hart"); var fuss := 0; var t0 := Time.get_ticks_msec(); load("res://scripts/life/police_netz.gd").new(true); print("  zweites Wegenetz bauen: ", Time.get_ticks_msec() - t0, " ms"); var n := 0; var dran := 0; var weg := []
	for r: Dictionary in geo.map.roads:
		if str(r.k) in ["path", "footway", "steps", "cycleway"]:
			for i in r.p.size() - 1:
				if int(pol.netz_krad._kante.get((int(r.p[i]) << 24) | int(r.p[i + 1]), -1)) >= 0 and str(geo.map.roads[int(pol.netz_krad._kante[(int(r.p[i]) << 24) | int(r.p[i + 1])])].k) == str(r.k): fuss += 1
		if str(r.k) != "track" or not pol.netz_krad.befahrbar(r, true) or r.p.size() < 4 or n >= 5 or pol.netz_krad._a_j.is_point_disabled(int(r.p[0])): continue
		var ids := PackedInt64Array(); for x in r.p: ids.append(int(x))
		var lang := 0.0; for i in ids.size() - 1: lang += geo.node_pos(ids[i]).distance_to(geo.node_pos(ids[i + 1]))
		if lang < 140.0 or absf(geo.node_pos(ids[0]).x) > 900.0 or absf(geo.node_pos(ids[0]).y - 500.0) > 900.0: continue
		var l: RefCounted = pol.netz_krad.linie(ids, true); if l.n() < 130: continue
		n += 1; await neu("hart"); _illegal(); l = pol.netz_krad.linie(ids, true); puppe.linie = l; puppe.s = 34.0; puppe.v = 6.5; puppe.ziel = 6.5; puppe.quer = 0.0
		pol._ruhe = 0.0; pol._anhalten(pol.wagen[0]); pol.stufe = 4; pol._neu(pol.Ph.VERFOLGUNG); pol._verstaerkung(); var k: Node = null
		for z: Dictionary in pol.dienst._kommt: z.t = 0.0          # seit 0.2.2 kommt Verstaerkung erst nach 15 bis 40 s an (police_dienst.gd). Hier zaehlt nur, wie das Kraftrad faehrt
		pol.dienst.anfahrt(0.1)
		for w: Node in pol.wagen: if w.krad: k = w
		if k == null: pruefe("Kraftrad rueckt aus", false); return
		k.setze(l, 6.0); k.fern = false; k.collision_layer = 8; k.v = 6.0; pol._erster = k
		if a.has("genau"): print("   K gesetzt ", k.mitte().round(), " versetzt ", k.get_meta("versetzt", 0)); await warte(0.1); print("   K 0,1 s ", k.mitte().round(), " fern ", k.fern, " versetzt ", k.get_meta("versetzt", 0), " netz krad ", k.netz == pol.netz_krad)
		for _x in 12:
			await warte(1.0)
			if a.has("genau"): print("   K %s v %.1f wunsch %.1f rolle %s s %.0f/%d wend %d fest %.1f klemm %.1f daneben %.2f phase %d moped %s" % [k.mitte().round(), k.v, k._wunsch, k.get_meta("rolle", ""), k.s, k.linie.n() if k.linie else 0, k.wendet, k.fest, k._klemm_t, k._daneben(k.p, k.h), pol.phase, Vector2(puppe.global_position.x, puppe.global_position.z).round()])
		var d: float = k.mitte().distance_to(Vector2(puppe.global_position.x, puppe.global_position.z)); weg.append(roundi(d)); if d < 45.0: dran += 1
	pruefe("Kraftrad folgt auf dem Feldweg", n >= 3 and dran >= n - 1, "%d von %d, Abstaende %s m" % [dran, n, weg]); pruefe("keine Fusswege im Netz des Kraftrads", fuss == 0, "%d Stuecke" % fuss)

## Zwei Rechner, ein Netz: Beide zeigen dieselben Wagen, und wer erwischt wird, bekommt fuer die Verfolgung die Leitung
class Netzkabel:
	extends Node
	signal polizei_da(nr: int, d: Dictionary)
	signal player_left(nr: int)
	var online := true; var gastgeber := false; var ich := 1; var players := {1: 1, 2: 2}; var gegen: Node; var post: Array = []; var bytes := 0; var ab := false          # ab = Leitung unterbrochen, alles geht verloren
	var wo := Vector3(1300, 0, 1800)
	func ort_von(_nr: int) -> Vector3: return wo
	func polizei(d: Dictionary, _sicher := false) -> void:
		if ab or gegen.ab: return
		var x := JSON.stringify(d); bytes += x.length(); gegen.post.append([4 + randi() % 5, x])
	func _physics_process(_dt: float) -> void:
		for e in post: e[0] -= 1
		while not post.is_empty() and post[0][0] <= 0: polizei_da.emit(2 if gastgeber else 1, JSON.parse_string(post.pop_front()[1]))
func t_teilen() -> void:
	await neu("normal"); var k1 := Netzkabel.new(); var k2 := Netzkabel.new(); k1.gegen = k2; k2.gegen = k1; k1.gastgeber = true; k2.ich = 2; root.add_child(k1); root.add_child(k2); var p2: Node3D = load("res://scripts/life/police.gd").new(); p2.bilder = false; welt.add_child(p2); p2.setup(welt); pol.teilen.verbinde(k1); p2.teilen.verbinde(k2)
	puppe.setze(Vector2(-60, 850), Vector2(0, -1)); k1.wo = Vector3(-60, 0, 850); k2.wo = k1.wo; stelle(pol.wagen[0], strecke([[15, 975], [0, 804], [-124, 448], [-166, 310]], false), 30.0); await warte(3.0); var weit := 0.0; var ruck := 0.0; var alt: Vector2 = p2.wagen[0].mitte()
	var ruck1 := 0.0; var alt1: Vector2 = pol.wagen[0].mitte()
	for i in 600: await physics_frame; var q1: Vector2 = pol.wagen[0].mitte(); ruck1 = maxf(ruck1, q1.distance_to(alt1)); alt1 = q1; weit = maxf(weit, pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte())); var q: Vector2 = p2.wagen[0].mitte(); ruck = maxf(ruck, q.distance_to(alt)); alt = q
	pruefe("beide sehen denselben Wagen", weit < 8.0, "hoechstens %.1f m auseinander (Leitungsverzug)" % weit); pruefe("laeuft weich", ruck < ruck1 + 0.12, "groesster Schritt je Bild: Gast %.2f m, Gastgeber %.2f m" % [ruck, ruck1]); pruefe("wenig Daten", k1.bytes / 13.0 < 6000.0, "%.0f Byte je Sekunde" % (k1.bytes / 13.0))
	# Der Gast (Rechner 2) wird erwischt: Rechner 1 soll dabei nichts von seinem Fahrer halten
	pol.haerte = "aus"; pol.set_meta("fest", true); var w: Node = pol.wagen[0]; puppe.setze(w.mitte() + w.h * 14.0, w.h, 9.0); await warte(1.0); p2.melden("rot", "Rot", 3); await warte(0.2); p2._anhalten(p2.wagen[0]); await warte(1.0)
	pruefe("Gast bekommt die Leitung", pol.teilen.leitung == 2 and p2.teilen.leitung == 2 and p2.phase == 1, "Leitung %d/%d, Phase %d" % [pol.teilen.leitung, p2.teilen.leitung, p2.phase]); await warte(4.0); pruefe("Gastgeber zeigt mit", pol.wagen[0].sonder and pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte()) < 7.0, "%.1f m" % pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte()))
	p2._ende(); await warte(1.0); pruefe("danach wieder der Gastgeber", pol.teilen.leitung == 1 and p2.teilen.leitung == 1 and not pol.wagen[0].sonder); await warte(5.0); pruefe("Wagen faehrt beim Gastgeber weiter", pol.wagen[0].linie != null and pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte()) < 7.0)
	# Dem Gejagten bricht das Internet weg: Die Streifen duerfen bei niemandem stehen bleiben
	# Ohne Linie bewegt sich die Puppe nicht. Seit 0.2.2 fahren die Streifen andere Runden, hier war sie dadurch laenger als 2,2 s ausser Sicht (Phase Suche). Geprueft wird aber die Leitung, darum faehrt sie jetzt auf der Strasse vor dem Wagen her.
	var jage := func() -> void:
		w = p2.wagen[0]; puppe.setze(w.mitte() + w.h * 14.0, w.h, 9.0); var li: RefCounted = pol.wagen[0].linie
		if li and li.n() > int(pol.wagen[0].s) + 90: puppe.linie = li; puppe.s = pol.wagen[0].s + 16.0; puppe.v = 9.0; puppe.ziel = 9.0; puppe.quer = 0.0
		await warte(1.0); p2.melden("rot", "Rot", 3); await warte(0.2); p2.teilen._will_t = 0.0; p2._anhalten(p2.wagen[0]); await warte(1.0); p2._neu(p2.Ph.VERFOLGUNG); p2.jagd.beginn()
	var stand := func() -> String: return "Leitung %d/%d, Phase %d, Wagen %.1f m auseinander" % [pol.teilen.leitung, p2.teilen.leitung, p2.phase, pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte())]
	await jage.call(); var los: bool = pol.teilen.leitung == 2 and p2.teilen.leitung == 2; k1.ab = true; await warte(3.0); var allein: bool = pol.teilen.leitung == 1 and p2.phase == p2.Ph.VERFOLGUNG; var s1: String = stand.call(); k1.ab = false; await warte(1.5)
	pruefe("Gejagter 3 s ohne Internet: Gastgeber lenkt, danach geht die Jagd weiter", los and allein and pol.teilen.leitung == 2 and p2.teilen.leitung == 2 and p2.phase == p2.Ph.VERFOLGUNG, s1 + ", danach " + stand.call())
	k1.ab = true; await warte(0.5); p2._ende(); await warte(3.0); k1.ab = false; await warte(2.0); var q0: Vector2 = pol.wagen[0].mitte()
	var halt := 0.0; for i in 40: if pol.wagen[0].mitte().distance_to(q0) <= 3.0: await warte(.5); halt += .5                    # an einer Kreuzung darf er auch einmal stehen
	pruefe("Jagd endet in der Pause: Streifen fahren bei beiden weiter", pol.teilen.leitung == 1 and p2.teilen.leitung == 1 and pol.wagen[0].mitte().distance_to(q0) > 3.0 and pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte()) < 7.0, stand.call() + ", gefahren %.1f m in %.1f s" % [pol.wagen[0].mitte().distance_to(q0), halt])
	await jage.call(); k1.ab = true; p2._ende(); await warte(0.4); k1.ab = false; await warte(4.0)
	pruefe("kurze Pause, Abmeldung verloren", pol.teilen.leitung == 1 and p2.teilen.leitung == 1 and pol.wagen[0].mitte().distance_to(p2.wagen[0].mitte()) < 7.0, stand.call()); p2.queue_free(); k1.queue_free(); k2.queue_free()

# ================================================================ Der harte Test: legal = nie verfolgt
func t_legal() -> void:
	await neu(); var min_ := float(a.get("minuten", 30.0)); var hoch := 0.0; var alt := 0; puppe.folgt_limit = true; puppe.ziel = 99.0; puppe.ag = 1.3; var km := 0.0; var t0 := Time.get_ticks_msec(); var runde := -1; var verst := {}; puppe.ziel = 17.4
	for i in int(min_ * 3600):
		if puppe.linie == null or puppe.s > puppe.linie.n() - 12: runde += 1; var r: Dictionary = pol.RUNDEN[runde % pol.RUNDEN.size()]; puppe.linie = strecke(r.p, false); puppe.s = 4.0; puppe.quer = randf_range(-0.6, 0.7)
		if i % 1800 == 900:       # dafuer sorgen, dass man sich oft begegnet: mal davor, mal dahinter, mal entgegen, mal geparkt
			var art := (i / 1800) % 4; var w: Node = pol.wagen[(i / 1800) % 2]; var l: RefCounted = puppe.linie; var wo: float = puppe.s + [38.0, -26.0, 95.0, 70.0][art]
			if wo > 12.0 and wo < l.n() - 60.0 and frei_dort(l.p[int(wo)], w):
				if art == 2: var ids: PackedInt64Array = l.ids.slice(0, l.id[int(wo)] + 2); ids.reverse(); var g: RefCounted = pol.netz.linie(ids, false); stelle(w, g, auf(g, l.p[int(wo)]))
				else: stelle(w, l, wo)
				if art == 3: w.parken = true; w.v = 0.0; w.versatz = 1.6; w.set_meta("park_t", 14.0)
		if i % (3600 * 6) == 3600: ev.time_changed.emit([15.0, 23.0, 8.0, 21.0][(i / 21600) % 4])
		await physics_frame; km += puppe.v / 60000.0; hoch = maxf(hoch, pol.verdacht)
		if pol.verdacht > 0 and not pol.akte.is_empty(): for x in pol.akte: verst[x.id] = verst.get(x.id, 0) + 1
	pruefe("%.0f Minuten legal, %.1f km" % [min_, km], pol.statistik.verfolgungen == 0 and pol.statistik.anhalten == 0 and pol.statistik.kontrollen == 0, str(pol.statistik)); pruefe("kein Verdacht", hoch == 0.0, "hoechster Verdacht %.3f %s" % [hoch, verst]); pruefe("viele Begegnungen", pol.statistik.begegnungen >= min_, "%d" % pol.statistik.begegnungen); print("  Rechenzeit %.0f s, Schnitt %.0f us je Takt" % [(Time.get_ticks_msec() - t0) * .001, (Time.get_ticks_msec() - t0) * 1000.0 / (min_ * 3600)])

# ================================================================ Streife und Verkehr zusammen (braucht game/baked/leben)
## Eindringtiefe zweier Rechtecke am Boden (0 = frei)
func _tief(p: Vector2, h: Vector2, l: float, b: float, q: Vector2, g: Vector2, m: float, c: float) -> float:
	var t := 99.0; var d := q - p
	for ax: Vector2 in [h, Vector2(-h.y, h.x), g, Vector2(-g.y, g.x)]:
		var r := absf(h.dot(ax)) * l + absf(h.cross(ax)) * b + absf(g.dot(ax)) * m + absf(g.cross(ax)) * c; t = minf(t, r - absf(d.dot(ax)))
	return maxf(0.0, t)

func t_verkehr() -> void:
	await neu(); var leben: Node3D = load("res://scripts/life/life.gd").new(); leben.nur = ["parkend"]; leben.set("bilder", false); welt.add_child(leben); await leben.build(welt); var ve: Node = leben.verkehr; ve.streife = pol; pol._leben = leben; game.settings.traffic = float(a.get("dichte", .8))
	var auge := Camera3D.new(); root.add_child(auge); auge.make_current(); var w: Node = pol.wagen[0]; w.set_meta("nie_fern", true); pol.wagen[1].set_meta("nie_fern", true); var min_ := float(a.get("minuten", 12.0)); var stoss := {}; var stossp := {}; var ecke := 0; var letzt := {}; var schlange := 0.0; var schlange_max := 0.0; var nahpark := 0; var steht := 0.0; var steht_max := 0.0; var wo := Vector2.ZERO; var weg := 0.0; var alt: Vector2 = w.p; var stau := 0.0; var wer := ""; var nah := 0; var zahl := 0; var raster_falsch := 0
	for i in int(min_ * 3600):
		var m: Vector2 = w.mitte(); auge.global_position = Vector3(m.x, w.y + 3.0, m.y); ve.kamera = auge.global_position; await physics_frame
		if a.has("genau"):
			if w.p.distance_to(alt) > 2.0: print("   SPRUNG Streife t %.0f %s -> %s versetzt %s" % [i / 60.0, alt, w.p, w.get_meta("versetzt", 0)])
			if m.distance_to(Vector2(-115, 972)) < 9.0 and i % 20 == 0 and ecke < 14:
				ecke += 1; var nb := ""
				for x in w.umfeld: var e := Vector2(x.p.x, x.p.z) - m; if e.length() < 7.0: nb += " [%s nr %s vor %.1f rechts %.1f winkel %.0f bug %.1f heck %.1f breit %.1f]" % [x.get("art"), x.nr, e.dot(w.h), e.dot(Vector2(-w.h.y, w.h.x)), rad_to_deg(w.h.angle_to(x.h)), x.bug, x.heck, x.breit]
				print("   ECKE m %s v %.1f luft %.1f hind %s k %.3f versatz %.2f vz %.1f abseits %.2f%s" % [m, w.v, w.luft, w.hindernis.get("nr") if w.hindernis else "-", w.linie.k[int(w.s)], w.versatz, w._vz, m.distance_to(w.linie.punkt(w.s)), nb])
		weg += w.p.distance_to(alt); alt = w.p; zahl = maxi(zahl, ve.wagen.size())
		if i % 300 == 299:                                         # Raster gegen einfache Suche ueber alle Wagen
			pol._umfeld(w); var m2: Vector2 = w.mitte(); var soll := 0; for x in ve.wagen: if absf(x.p.x - m2.x) < 47.0 and absf(x.p.z - m2.y) < 47.0 and not x in w.umfeld: soll += 1
			raster_falsch += soll
		if absf(w.v) < .3 and not w.parken and w._im_verkehr(w.hindernis): schlange += 1.0 / 60; schlange_max = maxf(schlange_max, schlange)
		else: schlange = 0.0
		if absf(w.v) < .3 and not w.parken and not w._im_verkehr(w.hindernis):
			steht += 1.0 / 60
			if steht > steht_max: steht_max = steht; wo = m
		else: steht = 0.0
		if a.has("genau") and steht > 12.0 and int(steht * 60.0) % 900 == 10:
			print("   STEHT %.0f s bei %s blick %s v %.1f wunsch %.2f luft %.1f versatz %.1f stau %.0f wendet %d steht_bis %.1f halt %s s %.1f/%d" % [steht, m.round(), w.h.snapped(Vector2(.01, .01)), w.v, w._wunsch, w.luft, w.versatz, w._stau_t, w.wendet, w.steht_bis, str(w.linie.halt.filter(func(h): return absf(h[0] - w.s) < 30)), w.s, w.linie.n()])
			if w.hindernis: print("       hindernis ", w.hindernis.get("art"), " ", w.hindernis.get("p"), " v ", w.hindernis.get("v"), " h ", w.hindernis.get("h"))
			for x in w.umfeld: var e: Vector2 = Vector2(x.p.x, x.p.z) - m; if e.length() < 16.0: print("       %s vor %.1f rechts %.1f v %.1f winkel %.0f warte %.0f" % [x.get("art"), e.dot(w.h), e.dot(Vector2(-w.h.y, w.h.x)), x.v, rad_to_deg(w.h.angle_to(x.h)), x.warte if x.get("warte") != null else 0.0])
		if i % 4: continue
		# ab 20 cm: hier stehen Rechtecke gegeneinander, die echten Wagenecken sind rund
		for x in w.umfeld:
			if x.get("nr") != null and x.get("art") == null and not w.parken:
				var t := _tief(w.p + w.h * ((w.BUG - w.HECK) * .5), w.h, (w.BUG + w.HECK) * .5, w.HALB, Vector2(x.p.x, x.p.z) + x.h * (x.bug - x.heck) * .5, x.h, (x.bug + x.heck) * .5, x.breit * .5); nahpark += 1
				if t > .20 and t > stossp.get(x.nr, [0.0])[0]: stossp[x.nr] = [snappedf(t, .01), m.round(), snappedf(w.v, .1), snappedf(w.versatz, .1), "wendet" if w.wendet != 0 else ""]
		for x in ve.wagen:
			var q := Vector2(x.p.x, x.p.z); var d := q.distance_to(m)
			if d < 40.0: nah += 1; if x.v < .3 and x.warte > stau: stau = x.warte; wer = "%s bei %s" % [x.art, q.round()]
			if a.has("spur") and d < 14.0 and i % 12 == 0: print("   SPUR t %.1f %s %d: vor %.1f rechts %.1f winkel %.0f v %.1f a %.1f grund %d teil %d | Streife %s v %.1f luft %.1f versatz %.1f wendet %d" % [i / 60.0, x.art, x.nr, (q - m).dot(w.h), (q - m).dot(Vector2(-w.h.y, w.h.x)), rad_to_deg(w.h.angle_to(x.h)), x.v, x.a, x.grund, x.teil(), m.round(), w.v, w.luft, w.versatz, w.wendet])
			if a.has("genau") and d < 12.0:
				var tt := _tief(w.p + w.h * ((w.BUG - w.HECK) * .5), w.h, (w.BUG + w.HECK) * .5, w.HALB, q + x.h * (x.bug - x.heck) * .5, x.h, (x.bug + x.heck) * .5, x.breit * .5)
				if tt > .06 and not letzt.get(x.nr, [0, 0, 0, false])[3]: var o: Array = letzt.get(x.nr, [Vector2.INF, Vector2.INF, 0.0, false]); print("   ERSTE BERUEHRUNG %s t %.0f: Streife %s->%s (v %.1f, versetzt %s, luft %.1f, hind %s) Auto %s->%s v %.1f a %.1f vers %.1f, vor %.1f rechts %.1f winkel %.0f tief %.2f" % [x.art, i / 60.0, o[0], m, w.v, w.get_meta("versetzt", 0), w.luft, w.hindernis.get("nr") == x.nr if w.hindernis else "-", o[1], q, x.v, x.a, x.vers, (q - m).dot(w.h), (q - m).dot(Vector2(-w.h.y, w.h.x)), rad_to_deg(w.h.angle_to(x.h)), tt])
				letzt[x.nr] = [m, q, d, tt > .06]
			else: letzt.erase(x.nr)
			if d < 9.0 and absf(x.p.y - w.y) < 3.0:
				var t := _tief(w.p + w.h * ((w.BUG - w.HECK) * .5), w.h, (w.BUG + w.HECK) * .5, w.HALB, q + x.h * (x.bug - x.heck) * .5, x.h, (x.bug + x.heck) * .5, x.breit * .5)
				if t > .06 and t > stoss.get(x.nr, [0.0])[0]: stoss[x.nr] = [snappedf(t, .01), x.art, m.round(), snappedf(w.v, .1), snappedf(x.v, .1), "wendet %d rueck %.1f vz %.1f versatz %.1f stau %.0f vor %.1f rechts %.1f" % [w.wendet, w.rueck, w._vz, w.versatz, w._stau_t, (q - m).dot(w.h), (q - m).dot(Vector2(-w.h.y, w.h.x))]]
	print("  parkende Autos in der Karte: %d" % (leben.parkend.ort.size() if leben.parkend else 0))
	print("  %.0f min, %.0f m gefahren, bis %d Autos, %d Begegnungen (Takte unter 40 m), ausweichen %s" % [min_, weg, zahl, nah, str(w.zaehler)])
	pruefe("genug Verkehr getroffen", nah > min_ * 100, str(nah)); pruefe("Raster findet alle Autos ringsum", raster_falsch == 0, str(raster_falsch)); pruefe("Streife faehrt nicht in andere Autos", stoss.is_empty(), str(stoss.values())); pruefe("Streife streift keine parkenden Autos", stossp.is_empty(), "%d gesehen, beruehrt %d: %s" % [nahpark, stossp.size(), str(stossp.values().slice(0, 14))]); pruefe("Streife kommt im Verkehr voran", weg > min_ * 150 and steht_max < 45.0, "laengster eigener Halt %.0f s bei %s; in einer Autoschlange hoechstens %.0f s" % [steht_max, wo.round(), schlange_max]); pruefe("kein Stau hinter der Streife", stau < 60.0, "%.0f s %s" % [stau, wer])
	var us0 := Time.get_ticks_usec(); for i in 600: pol.takt(1.0 / 60)
	print("  Rechenzeit der Polizei allein im Verkehr: %.0f us je Takt (2 Wagen, %d Autos im Umfeld)" % [(Time.get_ticks_usec() - us0) / 600.0, w.umfeld.size()])
	# Einsatzfahrt durch den Verkehr
	stoss.clear(); var l := strecke([[-376, 752], [-310, 889], [-121, 969], [15, 975], [35, 939], [0, 804], [-93, 509], [-124, 448]]); load("res://scripts/law/zulassung.gd").abmelden("s51"); puppe.linie = l; var s0 := 45.0
	while s0 < 140.0 and ve.wagen.any(func(x): return Vector2(x.p.x, x.p.z).distance_to(l.punkt(s0)) < 16.0): s0 += 3.0          # nicht mitten in ein fahrendes Auto setzen
	if s0 > 45.0: print("  Startplatz bei 45 m war besetzt, stattdessen %.0f m" % s0)
	puppe.s = s0 + 25.0; puppe.v = 14.0; puppe.ziel = 16.5; puppe.kurve = 4.0; stelle(w, l, s0); w.v = 14.0; for i in 4: await physics_frame
	pol._erster = w; pol.phase = 1; pol._verfolgen(); var platz := 0; var fern := 0.0; var dauer := 0.0
	for i in 60 * 70:
		var m: Vector2 = w.mitte(); auge.global_position = Vector3(m.x, w.y + 3.0, m.y); ve.kamera = auge.global_position; await physics_frame
		if pol.phase == pol.Ph.STREIFE or puppe.s > l.n() - 20: break
		fern = maxf(fern, puppe.global_position.distance_to(Vector3(m.x, w.y, m.y))); dauer += 1.0 / 60
		if i % 4: continue
		for x in ve.wagen:
			var q := Vector2(x.p.x, x.p.z); var d := q.distance_to(m); if d < 45.0 and absf(x.vers) > .5: platz += 1
			if d < 9.0:
				var t := _tief(w.p + w.h * ((w.BUG - w.HECK) * .5), w.h, (w.BUG + w.HECK) * .5, w.HALB, q + x.h * (x.bug - x.heck) * .5, x.h, (x.bug + x.heck) * .5, x.breit * .5)
				if t > .06 and t > stoss.get(x.nr, [0.0])[0]: stoss[x.nr] = [snappedf(t, .01), x.art, m.round(), snappedf(w.v, .1), snappedf(x.v, .1), snappedf(x.vers, .1)]
	pruefe("Einsatzfahrt laeuft wirklich", dauer > 20.0 and fern > 5.0, "%.0f s, Phase %d" % [dauer, pol.phase]); pruefe("Einsatzfahrt ohne Blechschaden", stoss.is_empty(), "%s, Autos machten Platz (Takte) %d, groesster Abstand zum Moped %.0f m" % [str(stoss.values()), platz, fern]); ve.streife = null; pol._leben = null; leben.queue_free(); auge.queue_free(); await physics_frame
