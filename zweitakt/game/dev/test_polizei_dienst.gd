extends SceneTree
## DIENSTPLAN UND KONTROLLSTELLE der Polizei, ohne Bild:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_dienst.gd -- [--only=plan,platz,mission,verstaerkung,stelle,spieler,flucht] [--saat=1] [--dichte=0.6]
var a := {}; var game: Node; var geo: Node; var ev: Node; var welt: Node3D; var leben: Node3D; var pol: Node3D; var puppe: Node3D; var kam: Camera3D; var fehler := 0; var gut := 0; var sagt: Array = []

func _initialize() -> void: _lauf.call_deferred()
func pruefe(was: String, ja: bool, mehr := "") -> void:
	print("  ok      " if ja else "  FEHLER  ", was, "  ", mehr); fehler += int(not ja); gut += int(ja)
func will(n: String) -> bool: return not a.has("only") or n in str(a.only).split(",")
func warte(sek: float, bis := Callable()) -> bool:
	for i in int(sek * 60.0):
		await physics_frame; _kamera()
		if bis.is_valid() and bis.call(): return true
	return not bis.is_valid()
func _kamera() -> void: var h: Vector2 = puppe.h; kam.global_position = puppe.global_position + Vector3(-h.x * 5.5, 2.6, -h.y * 5.5); kam.look_at(puppe.global_position + Vector3(h.x * 6.0, 1.0, h.y * 6.0))

func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); ev = root.get_node("Events"); seed(int(a.get("saat", 1))); Engine.physics_ticks_per_second = 60
	game.settings = game.default_settings(); game.settings.polizei = str(a.get("haerte", "normal")); game.settings.traffic = float(a.get("dichte", 0.6)); game.start_new(); game.state.hour = 15.0; game.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); welt.sys.ground.load_all_collision(); game.world = welt
	kam = Camera3D.new(); kam.fov = 70.0; root.add_child(kam); kam.current = true
	leben = load("res://scripts/life/life.gd").new(); leben.name = "life"; leben.nur = ["parkend", "police"]; leben.bilder = false; welt.add_child(leben); await leben.build(welt); welt.sys.life = leben; pol = leben.police; ev.time_changed.emit(15.0)
	ev.say.connect(func(w: String, t: String, _s: float) -> void: sagt.append(w + ": " + t))
	puppe = load("res://dev/test_polizei_strasse.gd").Puppe.new(); puppe.pol = pol; root.add_child(puppe); puppe.setze(Vector2(17, 1092), Vector2(0, -1)); game.player = puppe; _kamera()
	for t: String in ["plan", "platz", "mission", "verstaerkung", "stelle", "spieler", "flucht"]: if will(t): print("--- ", t); await call("t_" + t)
	print("%d gut, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)

func _leer() -> void: pol._ende(); pol._ruhe = 0.0; pol.verdacht = 0.0; pol.akte.clear(); pol._blick.clear(); pol.merken.vergessen(); pol.dienst.start(); puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; puppe.frei = true; puppe.halt_an = false; await physics_frame

## Zeiten: am Anfang keiner da, dann alle 12 bis 20 Minuten hoechstens ein Wagen
func t_plan() -> void:
	await _leer(); var d: RefCounted = pol.dienst; pruefe("am Anfang ist keine Streife im Ort", pol.wagen.is_empty() and pol.reserve.size() == 4, "%d im Dienst, %d auf der Wache" % [pol.wagen.size(), pol.reserve.size()])
	for f: Array in [["normal", 15.0, 1, 12.0, 20.5], ["normal", 23.0, 2, 9.0, 18.5], ["normal", 23.0, 5, 6.0, 14.5], ["hart", 15.0, 1, 8.0, 16.0], ["locker", 15.0, 1, 14.0, 26.0]]:
		pol.haerte = f[0]; pol._zeit(f[1]); game.state.tag = f[2]; var lo := 1e9; var hi := 0.0; var su := 0.0
		for i in 300: var x: float = (randf_range(d.PAUSE.x, d.PAUSE.y) * d._mal() + randf_range(d.DAUER.x, d.DAUER.y)) / 60.0; lo = minf(lo, x); hi = maxf(hi, x); su += x / 300.0
		pruefe("%s, %d Uhr, Tag %d: von Schicht zu Schicht" % [f[0], f[1], f[2]], lo >= f[3] - 1.0 and hi <= f[4] + 1.0, "%.1f bis %.1f min, im Schnitt %.1f" % [lo, hi, su])
	pol.haerte = "normal"; pol._zeit(15.0); game.state.tag = 1; await _leer()

## Aufgetaucht wird nie im Blick, nie nah und nie hinter dem Spieler
func t_platz() -> void:
	await _leer(); var n := 0; var hinten := 0; var nah := 1e9; var sicht := 0
	for i in 60:
		var r: Dictionary = pol.RUNDEN[randi() % pol.RUNDEN.size()]; var p: Array = r.p[randi() % r.p.size()]; var la: Dictionary = pol.netz.lage(Vector2(p[0], p[1]), Vector2.from_angle(randf() * TAU), false, 40.0); if la.is_empty() or la.a == la.b: continue
		var h: Vector2 = (geo.node_pos(la.b) - geo.node_pos(la.a)).normalized(); puppe.setze(Vector2(p[0], p[1]), h); _kamera(); await physics_frame; var q: Vector2 = pol.dienst.platz(puppe.ort, h * 10.0); if q == Vector2.INF: continue
		n += 1; nah = minf(nah, q.distance_to(puppe.ort)); hinten += int((q - puppe.ort).dot(h) < 0.0); sicht += int(pol._sichtbar(q, true))
	pruefe("Plaetze gefunden", n > 40, "%d von 60" % n); pruefe("nie nah", nah >= 200.0, "naechster %.0f m" % nah); pruefe("nie im Blick", sicht == 0); pruefe("fast nie hinter dem Spieler", hinten <= n / 12, "%d von %d (dann war vorn nichts frei)" % [hinten, n])

class Scheinlauf extends Node:
	var d := {art = "flucht"}; var fertig := false
class Scheinmission extends Node:
	var lauf: Node; var current := {id = "x"}
func t_mission() -> void:
	await _leer(); puppe.setze(Vector2(0, 804), Vector2(0, 1)); var m := Scheinmission.new(); m.lauf = Scheinlauf.new(); m.add_child(m.lauf); root.add_child(m); m.add_to_group("missions")
	pruefe("Flucht-Mission bekommt gleich eine Streife", await warte(3.0, func() -> bool: return pol.wagen.size() == 1), "%d Wagen" % pol.wagen.size())
	if pol.wagen.size() == 1:
		var w: Node3D = pol.wagen[0]; var q: Vector2 = pol._fern_ort(puppe.ort); pol._aufsetzen(w, q); w.set_meta("park_t", 400.0); w.parke_bei(w.linie.p[mini(int(w.s) + 14, w.linie.n() - 6)])
		pruefe("sie stellt sich an den Rand und wartet", await warte(20.0, func() -> bool: return w.parken)); await warte(20.0); pruefe("und bleibt da", w.parken and w in pol.wagen and not pol.dienst.geht)
	m.queue_free(); await warte(2.0)

func t_verstaerkung() -> void:
	await _leer(); puppe.setze(Vector2(0, 804), Vector2(0, 1)); pol.dienst.antreten(puppe); await physics_frame
	if pol.wagen.is_empty(): pruefe("Streife da", false); return
	var l: RefCounted = pol.netz.linie(pol.netz.weg(pol.netz.knoten(Vector2(15, 975)), pol.netz.knoten(Vector2(-93, 509)), false, -1), false); var w: Node3D = pol.wagen[0]
	w.parken = false; w.halt_bei = Vector2.INF; w.fern = false; w.collision_layer = 8; w.setze(l, 10.0); w.v = 9.0; puppe.setze(l.p[60], l.richtung(60)); for i in range(60, l.n(), 3): puppe.weg.append(l.p[i]); puppe.tempo.append(5.0)
	pol._anhalten(w); pol._verfolgen(); pol._stufe(3); pol._verstaerkung(); pruefe("Verstaerkung ist gerufen, aber noch nicht da", pol.wagen.size() == 1 and pol.dienst.unterwegs() == 1, "%d Wagen, %d unterwegs" % [pol.wagen.size(), pol.dienst.unterwegs()])
	var t := 0.0; var weit := 0.0
	while pol.wagen.size() < 2 and t < 60.0 and pol.phase in [2, 3]: await physics_frame; _kamera(); t += 1.0 / 60.0; pol.ausser_sicht = minf(pol.ausser_sicht, 20.0); pol._halt_t = 0.0; pol._eng_t = 0.0
	if pol.wagen.size() > 1: weit = pol.wagen[1].mitte().distance_to(puppe.ort)
	pruefe("sie kommt nach einer Weile, von weiter weg", t > 18.0 and t < 45.0 and weit > 160.0, "nach %.0f s, %.0f m entfernt" % [t, weit]); pol._ende(); await warte(2.0)

# ================================================================ Kontrollstelle
func _stelle_auf(ort := Vector2(-600, 330)) -> Node3D:
	await _leer(); puppe.setze(ort, Vector2(0, 1)); _kamera(); await warte(0.5); var x: Node3D = pol.dienst.holen(false); pol.dienst.w = x; pol.dienst.bis = 9999.0
	if not pol.stelle.aufbauen(x, puppe.ort): pruefe("Kontrollstelle gefunden", false); return null
	await warte(25.0, func() -> bool: return pol.stelle.steht()); return x
## Moped "vor" Meter vor dem Wagen (negativ = dahinter) auf dessen Fahrspur
func _neben(w: Node3D, vor: float) -> void: var r := Vector2(-w.h.y, w.h.x); puppe.setze(w.mitte() + w.h * vor - r * 1.9, w.h); _kamera()

func t_stelle() -> void:
	var orte := {}
	for k in 4:
		var w := await _stelle_auf(); if w == null: continue
		pruefe("%d: steht am Rand, Beamte draussen" % k, w.parken and pol.stelle.steht(), "bei %s" % w.mitte().round()); orte[str((w.mitte() / 40.0).round())] = true
		var r := Vector2(-w.h.y, w.h.x); var eng := 0; var q := PhysicsShapeQueryParameters3D.new(); var ka := CapsuleShape3D.new(); ka.radius = .25; ka.height = 1.7; q.shape = ka; q.collision_mask = 2
		# Der Spieler steht 60 m weiter hinten auf dem Gehweg und schaut zu
		puppe.setze(w.mitte() - w.h * 62.0 + r * 5.0, w.h); _kamera(); leben.verkehr.kamera = kam.global_position; await warte(3.0)
		for p: Vector2 in [Vector2(1.5, 3.3), Vector2(1.75, .8), Vector2(2.15, 3.2), Vector2(1.75, 8.5)]:
			var o: Vector2 = w.mitte() + r * p.x - w.h * p.y; q.transform = Transform3D(Basis(), Vector3(o.x, pol.netz._y(o.x, o.y) + 1.05, o.y))
			for t: Dictionary in root.get_world_3d().direct_space_state.intersect_shape(q, 1): eng += 1; print("     zu eng bei ", p, " ", t.collider.name)
		pruefe("Platz fuer die Beamten", eng == 0, "%d Stellen zu eng" % eng)
		var steht := {}; var lang := 0.0; var post := {}; var stau := 0
		for i in 200 * 60:
			await physics_frame; if i % 30: continue
			_kamera(); post[int(w.get_meta("posten", 0))] = true; var hier := 0
			for x: RefCounted in leben.verkehr.wagen:
				var e: Vector2 = Vector2(x.p.x, x.p.z) - w.mitte(); if e.length() > 90.0: continue
				if x.v < .2: steht[x.nr] = float(steht.get(x.nr, 0.0)) + 0.5; lang = maxf(lang, steht[x.nr]); hier += 1
				else: steht[x.nr] = 0.0
			stau = maxi(stau, hier)
		pruefe("Autos werden angehalten und wieder losgelassen", pol.stelle.geprueft >= 1 or float(a.get("dichte", .6)) < .3, "%d geprueft, laengster Halt %.0f s, hoechstens %d stehen, %d Autos im Ort, Bilder %s" % [pol.stelle.geprueft, lang, stau, leben.verkehr.wagen.size(), str(post.keys())])
		pruefe("kein Stau", lang < 62.0 and stau <= 6); pol.stelle.rest = 0.0
		pruefe("danach faehrt sie weg", await warte(25.0, func() -> bool: return pol.stelle.w == null and (w.v > 2.0 or not w in pol.wagen))); await warte(60.0); pruefe("kein Auto haengt noch", leben.verkehr.wagen.all(func(x: RefCounted) -> bool: return not x.has_meta("kontrolle") or x.halte.is_empty()))
		if a.has("kurz"): break
	pruefe("verschiedene Plaetze", orte.size() >= 2 or a.has("kurz"), str(orte.keys()))

func _winken(w: Node3D) -> bool:
	for v in 12:
		pol.stelle._gefragt = false; pol._ruhe = 0.0; _neben(w, -70.0); puppe.weg.clear(); puppe.tempo.clear(); puppe.i = 0; var r := Vector2(-w.h.y, w.h.x)
		for i in 50: puppe.weg.append(w.mitte() + w.h * (-68.0 + i * 3.0) - r * 1.9); puppe.tempo.append(9.0)
		puppe.v = 9.0; if await warte(9.0, func() -> bool: return pol.phase == 1): return true
	return false
func t_spieler() -> void:
	var w := await _stelle_auf(); if w == null: return
	pol.stelle.rest = 9999.0; pruefe("winkt den Spieler auch mal heraus", await _winken(w), str(sagt.slice(-1))); puppe.halt_an = true
	var ok := await warte(20.0, func() -> bool: return pol.phase == 4); pruefe("anhalten -> Kontrolle", ok, "Phase %d, Abstand %.0f m" % [pol.phase, puppe.ort.distance_to(w.mitte())]); pruefe("die Streife bleibt dabei stehen", w.parken)
	pruefe("Kontrolle geht zu Ende", await warte(40.0, func() -> bool: return pol.phase == 0), str(sagt.slice(-3))); pruefe("danach packen sie ein", await warte(30.0, func() -> bool: return pol.stelle.w == null)); pruefe("und der Dienst ist aus", await warte(200.0, func() -> bool: return pol.wagen.is_empty()), "%d Wagen" % pol.wagen.size())
func t_flucht() -> void:
	var w := await _stelle_auf(); if w == null: return
	pol.stelle.rest = 9999.0; pruefe("herausgewinkt", await _winken(w)); pruefe("weiterfahren -> Verfolgung", await warte(25.0, func() -> bool: return pol.phase in [2, 3]), "Phase %d" % pol.phase)
	pruefe("sie steigen ein und fahren hinterher", await warte(20.0, func() -> bool: return w.v > 3.0), "v %.1f" % w.v); pol._ende(); await warte(2.0)
