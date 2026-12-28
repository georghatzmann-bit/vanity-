extends SceneTree
## Faehrt mit reiner Tastatur (dev/fahrer_tastatur.gd) durch das echte Heimsheim: Boden, Haeuser, Schilder. Ohne Verkehr, ohne Bild. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_ort.gd -- [--strecke=haupt,kreisel,altstadt,wohnen] [--moped=s51,s51+ende] [--hilfe=0.6] [--tempo=45] [--laut]
const Fahrer := preload("res://dev/fahrer_tastatur.gd")
const Bike := preload("res://scripts/bike/bike.gd")
## Orte entlang der Strecke (x, z); dazwischen sucht das Spurnetz den Weg
const STRECKEN := {
	haupt = [Vector2(17, 1088), Vector2(-160, 345)],                                       # Hauptstrasse, Moensheimer Strasse
	kreisel = [Vector2(-293, 330), Vector2(14, 975)],                                      # Nordtangente, Kreisel, Moensheimer Strasse
	altstadt = [Vector2(-77, 870), Vector2(-258, 495)],                                    # Kirchstrasse, Pforzheimer Strasse, Schlossgartenweg, Schulstrasse
	markt = [Vector2(-30, 1000), Vector2(-258, 495)],                                      # Brunnenstrasse, Im Doerfle, dann wie oben (nur auf Wunsch)
	wohnen = [Vector2(413, 604), Vector2(14, 975)] }                                       # Rosenstrasse, Gartenstrasse, Heerstrasse, Grabenstrasse, Moensheimer Strasse
## Grenzen seit 0.2.2: Der Fahrer zappelt nicht mehr (10 bis 20 Tasten je 100 m statt 25 bis 67), dafuer laesst er sich bis 0,5 m neben der Spurmitte treiben, wie ein Mensch. Bis 0.2.1 galt: Mittel 0,5 m, hoechstens 1,2 m, Tasten egal.
## Eine Spur ist 2,5 bis 3 m breit: mit 1,8 m Abweichung bleibt er auf der Fahrbahn. Seit 26.12. (Lenkung "Masse mit Blick") hoechstens 8 Tasten je 100 m statt 26: man haelt die Taste durch die Kurve, statt zu tippen. Schafft er das nicht mehr, ist die Lenkung wieder hektisch. Dafuer 2,1 m statt 1,8 m in den zwei engsten Ecken (Altstadt), im Mittel ist er jetzt naeher dran als vorher (0,2 bis 0,45 m)
var arg := {}; var welt: Node3D; var netz: RefCounted; var b: RigidBody3D; var kam: Camera3D; var fehler := 0; var geo: Node; var game: Node

const AUSBAU := preload("res://dev/test_physik.gd").SETS
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); game.settings = game.default_settings(); game.settings.pannen = false; game.settings.verschleiss = "aus"; game.state = game.new_state()
	netz = load("res://scripts/life/netz.gd").new(); netz.laden(); if not arg.has("ohneblick"): load("res://scripts/bike/strassenblick.gd").quelle = netz      # im Spiel holt sich die Lenkung das Netz selbst
	if arg.has("orte"): _orte(); quit(); return
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); if welt.sys.has("ground"): netz.boden = welt.sys.ground
	kam = Camera3D.new(); root.add_child(kam); kam.current = true
	if arg.has("was"): await _was(); quit(); return
	if arg.has("quer"): var z := str(arg.quer).split(","); await _quer(float(z[0]), float(z[1])); quit(); return
	for n: String in (str(arg.strecke).split(",") if arg.has("strecke") else ["haupt", "kreisel", "altstadt", "wohnen"]):
		for m: String in str(arg.get("moped", "s51")).split(","): await _strecke(n, m)
	print("ORT: %d Fehler" % fehler); quit(1 if fehler else 0)

## Was steht hier im Weg? --was=x,z,x,z (Umkreis 1,2 m, ab 0,25 m ueber dem Boden)
func _was() -> void:
	var z := str(arg.was).split(",")
	for i in range(0, z.size() - 1, 2):
		var x := float(z[i]); var y := float(z[i + 1]); var h: Dictionary = geo.ray_ground(root.get_world_3d(), x, y, 60.0); var so := SphereShape3D.new(); so.radius = 1.2; var q := PhysicsShapeQueryParameters3D.new(); q.shape = so; q.collision_mask = 0xFFFF
		var g: float = welt.sys.ground.ground_y(x, y); kam.global_position = Vector3(x, g + 5.0, y); for t in 40: await physics_frame
		q.transform.origin = Vector3(x, g + 1.5, y); print("(%.1f, %.1f) Boden %.2f, oberster Treffer %.2f %s" % [x, y, g, h.position.y if h else -1.0, h.collider.get_path() if h else ""])
		for r in root.get_world_3d().direct_space_state.intersect_shape(q, 8): print("    ", r.collider.get_path(), " Form ", r.shape, " Ort ", r.collider.global_position.round(), " Schicht ", r.collider.collision_layer)

func _quer(x: float, y: float) -> void:
	kam.global_position = Vector3(x, 30, y); for t in 60: await physics_frame
	var g: float = welt.sys.ground.ground_y(x, y); var sp := root.get_world_3d().direct_space_state
	for h: float in [0.02, 0.05, 0.1, 0.15, 0.2, 0.3, 0.45, 0.7, 1.0, 1.5]:
		var o := ""; for ri: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, g + h, y), Vector3(x, g + h, y) + ri * 2.5, 0xFFFF); var r := sp.intersect_ray(q); o += "  %s" % ("%.2f n%s %s" % [r.position.distance_to(q.from), r.normal.snappedf(0.1), str(r.collider.get_path()).right(34)] if r else "-")
		print("   h %.2f: %s" % [h, o])

func _punkt(name_: String, teil := 0.5) -> Vector2:                                             # Mitte einer Strasse
	var am := Vector2.INF; var lang := 0.0
	for ro: Dictionary in geo.map.roads: if str(ro.get("n", "")) == name_ and ro.p.size() > lang: lang = ro.p.size(); am = geo.node_pos(ro.p[int((ro.p.size() - 1) * teil)])
	return am
func _orte() -> void:
	for ro: Dictionary in geo.map.roads: if ro.has("j"): print("Kreisel ", ro.get("n", ro.get("r", ro.k)), " ", geo.node_pos(ro.p[0]))
	var pk := {ring_sued = Vector2(-160, 345), haupt_n = Vector2(14, 975), haupt_s = Vector2(17, 1088), moe_n = Vector2(-84, 526), hausen = Vector2(-247, 1282), schul_n = Vector2(-293, 330), schul_s = Vector2(-258, 495), kirch_n = Vector2(-77, 870), kirch_s = Vector2(-69, 945), markt = Vector2(-30, 1000), pforz = Vector2(-775, 384), pforz2 = Vector2(-1000, 200), nord = Vector2(-429, 282), leon = Vector2(1023, 780), breit_n = Vector2(171, -85), breit_s = Vector2(0, 430), linden = Vector2(413, 604)}
	for a in pk: for c in pk:
		if a == c: continue
		var ids: PackedInt32Array = netz.route(pk[a], pk[c]); if ids.is_empty(): continue
		var li: PackedVector3Array = netz.linie(ids, 0.0, 1.0); var namen := []; var gier := 0.0
		for i in ids: if i < netz.spuren and (namen.is_empty() or namen[-1] != netz.strasse(i)): namen.append(netz.strasse(i))
		for i in range(4, li.size() - 4, 4): gier = maxf(gier, absf(Vector2(li[i].x - li[i - 4].x, li[i].z - li[i - 4].z).angle_to(Vector2(li[i + 4].x - li[i].x, li[i + 4].z - li[i].z))))
		if li.size() > 600 and li.size() < 2200 and pk[a].distance_to(pk[c]) * 1.9 > li.size(): print("%s>%s %d m, schaerfste Ecke %.0f Grad je 4 m: %s" % [a, c, li.size(), rad_to_deg(gier), ", ".join(PackedStringArray(namen))])
	for n in ["Hauptstraße", "Pforzheimer Straße", "Leonberger Straße", "Mönsheimer Straße", "Schulstraße", "Lindenstraße", "Hausener Straße", "Kirchstraße", "Schloßstraße", "Schlossstraße", "Marktplatz", "Breitenstraße", "Wannenstraße", "Nordtangente", "Römerstraße"]: print(n, " ", _punkt(n, 0.0), _punkt(n, 1.0))

func _strecke(n: String, moped: String) -> void:
	var orte: Array = STRECKEN[n]; var ids := PackedInt32Array()
	for i in orte.size() - 1:
		for t in netz.route(orte[i], orte[i + 1]): if ids.is_empty() or ids[-1] != t: ids.append(t)
	var li: PackedVector3Array = netz.linie(ids, 2.0, 1.0); var f := Fahrer.new(); f.auslauf = float(arg.get("auslauf", f.auslauf)); f.voraus = float(arg.get("voraus", f.voraus)); f.tempo = float(arg.get("tempo", {haupt = "46", kreisel = "42", altstadt = "32", markt = "32", wohnen = "36"}[n])); f.linie(li)
	var sprung := 0.0; for i in li.size() - 1: sprung = maxf(sprung, Vector2(li[i].x - li[i + 1].x, li[i].z - li[i + 1].z).length())
	if sprung > 6.0: print("  Achtung, Luecke in der Linie: %.1f m" % sprung)
	if li.size() < 100: fehler += 1; print("  FEHLER %s: keine Strecke (%d Punkte)" % [n, li.size()]); return
	if b: b.queue_free(); await physics_frame
	b = Bike.new(); root.add_child(b); var teil: PackedStringArray = moped.split("+"); var c: Dictionary = game.stock_config(teil[0])      # "s51+ende" = mit Ausbau aus test_physik.gd
	if teil.size() > 1: for id: String in AUSBAU[teil[1]]: if not game.part(id).is_empty(): c.parts[game.part(id).slot] = id
	b.setup(c); b.assist = float(arg.get("hilfe", "0.6")); b.motor.auto = true; game.player = b
	var a := f.start(); var r := f.richtung(); kam.global_position = Vector3(a.x, li[0].y + 6.0, a.y)
	for i in 30: await physics_frame
	var hit: Dictionary = geo.ray_ground(root.get_world_3d(), a.x, a.y); b.teleport(Vector3(a.x, (hit.position.y if hit else li[0].y) + 0.05, a.y), atan2(-r.x, -r.y))
	b.drive = {}; for i in 40: await physics_frame
	var stuerze := 0; var war := false; var spur := []; var leer := 0
	while not f.fertig and f.zeit < 400.0:
		b.drive = f.tick(1.0 / 60.0, b); kam.global_position = b.global_position + Vector3(0, 5, 0); await physics_frame
		if b.st.crashed and not war: stuerze += 1; spur.append("STURZ %s bei %s nach %.0f m, %.0f km/h, Schraeglage %.0f" % [b.crash.reason, b.global_position.round(), f.weg, b._v.length() * 3.6, rad_to_deg(b.st.lean)]); if stuerze > 2: break
		war = b.st.crashed
		if arg.has("genau") and absf(f.zeit - float(arg.genau)) < 0.5: print("   %.3f %s v%s ab%.2f lean%.0f p%.0f wf[%s ob%d s%.3f n%s N%.0f] wr[%s ob%d s%.3f N%.0f] trifft %s" % [f.zeit, b.global_position, b._v.snappedf(0.1), f.werte[-1], rad_to_deg(b.st.lean), rad_to_deg(b.st.pitch), b.wf.contact, b.wf.ob, b.wf.s, b.wf.cn.snappedf(0.01), b.wf.Nf, b.wr.contact, b.wr.ob, b.wr.s, b.wr.Nf, b.get_colliding_bodies().map(func(q): return str(q.get_path()).right(60))])
		if arg.has("laut") and int(f.zeit * 60.0) % int(arg.get("je", "30")) == 0: print("   %.2f s  %s  %.0f km/h  neben %.2f m  Lean %.0f  k %d Taste %d gier %.2f soll %.2f ft%.2f rt%.2f %s wh%d" % [f.zeit, b.global_position.round(), b._v.length() * 3.6, f.werte[-1], rad_to_deg(b.st.lean), f.k, f._lenk, -b._w.y, b._rz, b._front_t, b._rear_t, b.st.surface_r, b._wh])
	var ok := f.fertig and stuerze == 0 and f.mittel() <= 0.65 and f.groesste <= (2.1 if teil.size() < 2 and teil[0] not in ["eride", "ninja", "r125", "jet"] else 2.7) and f.anschlaege / f.weg * 100.0 <= 8.0 and f.weg >= 600.0; if not ok: fehler += 1
	var gut := 0; for w in f.werte: if absf(w) < 0.5: gut += 1
	print("  %s %s, %s: %.0f m in %.0f s (%.0f km/h), neben der Spur im Mittel %.2f m, hoechstens %.2f m bei %s, %d %% unter 0,5 m, %.1f Lenk-Tasten je 100 m, Stuerze %d %s" % ["OK    " if ok else "FEHLER", n, moped, f.weg, f.zeit, f.weg / f.zeit * 3.6, f.mittel(), f.groesste, f.wo.round(), gut * 100 / maxi(f.werte.size(), 1), f.anschlaege / f.weg * 100.0, stuerze, " | ".join(PackedStringArray(spur))])
