extends SceneTree
## Prüft Laden und Edeka ohne Bild: Zonen, freie Stellplätze, Podeste und Kamera, Probefahrt mit Rückkehr des eigenen Mopeds.
## Aufruf: cd game && godot --headless --path . --script res://dev/test_shop.gd      Letzte Zeile: "SHOP OK" oder Zahl der Fehler
var ok := 0; var bad := 0
func p(n: String, c: bool, zusatz := "") -> void:
	if c: ok += 1
	else: bad += 1; print("FEHLER ", n, "  ", zusatz)
func warte(s: float) -> void: await create_timer(s).timeout
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var G: Node = root.get_node("Game"); var E: Node = root.get_node("Events"); G.state = G.new_state(); G.in_menu = false
	var w: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(["ground", "landmarks"])
	var lm: Node = w.sys.landmarks; var cam := Camera3D.new(); root.add_child(cam); cam.position = Vector3(-240, 22, 1246); cam.make_current(); for i in 30: await physics_frame
	# --- Zonen und Stellplätze
	var rein := []; var raus := []; E.zone_entered.connect(func(id: String, _d: Dictionary) -> void: rein.append(id)); E.zone_left.connect(func(id: String) -> void: raus.append(id))
	var b: Node3D = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(G.config()); G.player = b; b.teleport(Vector3(-100, 60, 700), 0.0)
	for id: String in ["edeka", "haendler"]:
		var o: Dictionary = lm.ort(id); p("Ort " + id, not o.is_empty() and bool(o.zone)); if o.is_empty(): continue
		cam.position = o.pos + Vector3(4, 5, 4); for i in 40: await physics_frame
		b.teleport(o.xform.origin + Vector3(0, .3, 0), 0.0); await warte(1.0); p("rein " + id, id in rein, str(rein)); p("steht " + id, absf(b.global_position.y - o.pos.y) < .8, "%.2f statt %.2f" % [b.global_position.y, o.pos.y])
		b.teleport(o.pos + Vector3(0, 40, 0) + Vector3(90, 0, 0), 0.0); await warte(.7); p("raus " + id, id in raus, str(raus))
	b.teleport(Vector3(-100, 90, 700), 0.0)
	var ds := root.world_3d.direct_space_state
	for id: String in ["edeka", "edeka_eingang", "edeka_lieferung", "haendler", "haendler_2", "haendler_innen", "haendler_probe"]:
		var t: Transform3D = lm.spot(id); cam.position = t.origin + Vector3(3, 4, 3); for i in 25: await physics_frame
		var s := BoxShape3D.new(); s.size = Vector3(.8, .8, 1.9); var q := PhysicsShapeQueryParameters3D.new(); q.shape = s; q.transform = Transform3D(t.basis, t.origin + Vector3(0, .75, 0)); q.collision_mask = 7; q.exclude = [b.get_rid()] if b is CollisionObject3D else []
		var h := ds.intersect_shape(q, 4); p("Platz frei " + id, h.is_empty(), str(h.map(func(x: Dictionary) -> String: return str(x.collider.get_path()))))
		var r := ds.intersect_ray(PhysicsRayQueryParameters3D.create(t.origin + Vector3(0, 1, 0), t.origin - Vector3(0, 2, 0), 3)); p("Boden unter " + id, not r.is_empty() and absf(r.position.y - t.origin.y) < .25, "%s" % (t.origin.y - r.position.y if r else 99.0))
	# --- Verkaufsraum
	if "--alle" in OS.get_cmdline_user_args(): G.state["enthuellt"] = ["fantic", "rieju"]          # nach dem Live-Event stehen alle da
	var sr: Node3D = load("res://scripts/shop/showroom.gd").new(); w.add_child(sr); sr.build(w); w.sys.showroom = sr; cam.position = lm.spot("haendler").origin + Vector3(0, 2, 0); var fertig := [false]; sr.ready_to_show.connect(func() -> void: fertig[0] = true); sr.open()
	var t0 := Time.get_ticks_msec()
	while not fertig[0] and Time.get_ticks_msec() - t0 < 150000: await warte(.1)          # auf einem vollen Rechner dauert das Laden laenger als eine Minute
	p("Laden steht", fertig[0] and sr.fertig()); var S: Array = sr.slots(); p("alle Mopeds haben ein Podest", S.size() == G.catalog.bikes.keys().filter(func(k: String) -> bool: return not G.geheim(k)).size(), "%d von %d" % [S.size(), G.catalog.bikes.size()]); var da := 0
	for s: Dictionary in S:
		var c: Transform3D = sr.camera_for(s.id); var z: Vector3 = sr.global_transform * (s.pos as Vector3) if (s.pos as Vector3).length() < 60.0 else s.pos; da += 1 if s.da else 0
		p("Kamera schaut auf " + s.id, (-c.basis.z).angle_to(z + Vector3(0, .7, 0) - c.origin) < .15 and c.origin.distance_to(z) < 4.2, "%.2f rad %.1f m" % [(-c.basis.z).angle_to(z + Vector3(0, .7, 0) - c.origin), c.origin.distance_to(z)])
		var r := ds.intersect_ray(PhysicsRayQueryParameters3D.create(c.origin, z + Vector3(0, .6, 0), 2)); p("Sicht frei auf " + s.id, r.is_empty(), str(r.get("position", "")))
		var kn: Node = sr.plaetze[S.find(s)].teller; p("Podest nicht leer " + s.id, kn.get_child_count() > 0)
	print("Modelle vorhanden: ", da, " von ", S.size(), ", Rest unter Tuch. Verkäufer: ", is_instance_valid(sr.verkaeufer))
	p("mindestens ein Moped", da > 0); sr.show_bike("s51", G.stock_config("s51")); await warte(.3); sr.close(); p("Hofplatz", sr.frei_platz().origin.distance_to(lm.spot("haendler").origin) < 30.0)
	# --- Gestürzt und woanders hingestellt (Schnellreise, Rennstart im Netz): steht sofort wieder, sonst bekommt man hier keine Probefahrt
	var auf := [0]; var zaehl := (func() -> void: auf[0] += 1); E.respawned.connect(zaehl); b.crash.fall(b, 8.0, "wand"); p("Sturz zählt", b.st.crashed); await warte(.3)
	var hof: Transform3D = lm.spot("haendler"); b.teleport(hof.origin + Vector3(0, .3, 0), hof.basis.get_euler().y); p("steht nach dem Umsetzen", not b.st.crashed and auf[0] == 1, "gestürzt %s, gemeldet %d" % [b.st.crashed, auf[0]]); p("Händler sagt ja", sr.probe.geht("s51") == "", str(sr.probe.geht("s51"))); E.respawned.disconnect(zaehl)
	# --- Probefahrt
	if get_nodes_in_group("verschleiss").is_empty(): b.add_child(load("res://scripts/bike/verschleiss.gd").new())
	var st: Transform3D = lm.spot("haendler"); b.teleport(st.origin + Vector3(0, .3, 0), st.basis.get_euler().y); await warte(1.0); G.state.wanted = 0; var pr: Node = sr.probe; var ende := []; pr.beendet.connect(func(i: String, g: String) -> void: ende.append([i, g]))
	var geld: int = G.state.money; var akt: String = G.state.current; var cfg := JSON.stringify(G.config()); var bes: Array = G.state.bikes.keys()
	p("Probefahrt startet", await pr.start("s51"), str(pr.geht("s51"))); p("läuft", pr.laeuft() and pr.rest() > 100.0, str(pr.rest())); p("Leihmoped", bool(b.cfg.get("leihe", false))); p("Karriere bleibt beim eigenen", G.state.current == akt)
	b.teleport(st.origin + Vector3(6, .5, 6), 0.0); await warte(.5); pr.stop(); await warte(1.2)
	p("Ende gemeldet", ende.size() == 1, str(ende)); p("läuft nicht mehr", not pr.laeuft()); p("eigenes Moped zurück", not b.cfg.has("leihe") and str(b.cfg.bike) == akt, str(b.cfg.get("bike"))); p("steht am Laden", b.global_position.distance_to(st.origin) < 12.0, "%.1f m" % b.global_position.distance_to(st.origin)); p("lenkbar", b.input_enabled)
	p("Geld gleich", G.state.money == geld); p("Besitz gleich", G.state.bikes.keys() == bes); var u := _anders(JSON.parse_string(cfg), JSON.parse_string(JSON.stringify(G.config()))); p("Umbau gleich", u == "", u)
	var pv: Variant = JSON.parse_string(cfg).get("pannen"); var pn: Variant = G.config().get("pannen"); var kv := float(pv.get("km", 0.0)) if pv is Dictionary else 0.0; var kn2 := float(pn.get("km", 0.0)) if pn is Dictionary else 0.0; p("Leihfahrt zählt nicht aufs eigene Moped", kn2 - kv < .005, "%.4f km" % (kn2 - kv))
	p("Podest wieder voll", is_instance_valid(sr.plaetze[0].mi) and sr.plaetze[0].mi.visible)
	print("Prüfungen: ", ok + bad); print("SHOP OK" if bad == 0 else "FEHLER gesamt: %d" % bad); quit(1 if bad else 0)
## Erster Unterschied zwischen zwei Mopeds, "" = gleich. Verschleiß läuft im Hintergrund weiter und zählt hier nicht
func _anders(v: Dictionary, n: Dictionary) -> String:
	for k: String in v.merged(n):
		if k in ["zustand", "km", "sprit", "tank", "schmutz", "schaden", "pannen"]: continue
		if JSON.stringify(v.get(k)) != JSON.stringify(n.get(k)): return "%s: %s -> %s" % [k, v.get(k), n.get(k)]
	return ""
