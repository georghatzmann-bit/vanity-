extends SceneTree
## SITZEN MIT DEM GANZEN ZUFUSS-TEIL, ohne Bild: echter Raum (mcd.gd), echtes Moped, zufuss.gd, fuss_kamera.gd.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_sitz.gd -- [--plaetze=1-63] [--teil=plaetze,abbruch,weg,tragen,speichern,kamera,freunde] [--bilder=ordner/ (dann ohne --headless)]
## plaetze: an jedem Platz hinsetzen und aufstehen, danach muss er laufen koennen · abbruch: mitten im Setzen aufstehen · weg: Sturz, Moped holen, Laden mitten im Sitzen · kamera: ganz herum schauen, nie in einer Wand
var g: Node; var bike: Node3D; var f: Node3D; var m: Node3D; var rig: Node; var fails := 0; var checks := 0; var arg := {}; var out := ""
class Boden extends Node3D:
	var h := 0.0
	func ground_y(_x: float, _z: float, _h := INF) -> float: return h
class Welt extends Node3D:
	var sys := {}
func neuer_laden() -> Node3D: return load("res://scripts/shop/mcd.gd").new()
func _initialize() -> void: _run.call_deferred()
func ok(name_: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	if not gut or info != "": print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name_, info])
func takte(n: int) -> void: for i in n: await physics_frame
func bis(n: int, c: Callable) -> bool:
	for i in n:
		await physics_frame; if c.call(): return true
	return false
func taste(n: String) -> void: var e := InputEventAction.new(); e.action = n; e.pressed = true; f._unhandled_input(e); await physics_frame; e = InputEventAction.new(); e.action = n; e.pressed = false; f._unhandled_input(e)
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var q := a.trim_prefix("--").split("="); arg[q[0]] = q[1] if q.size() > 1 else "ja"
	out = str(arg.get("bilder", "")); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w; m = neuer_laden(); if m.get("leute_an") != null: m.leute_an = false
	root.add_child(m); m.lade_jetzt(); w.sys.mcd = m; if m.get("_teil") is Dictionary and m._teil.get("grob"): m._teil.grob.visible = false          # die einfachen Koerper fuer weit weg
	m.set_process(false)
	var be: Variant = m.get("besuch"); if be is Node and OS.get_environment("ZT_TEIL") == "freund": be.set_process(false); be.set_process_unhandled_input(false)          # hier wird nur die Figur geprueft, nicht der Ablauf mit Bestellen
	var b := StaticBody3D.new(); b.collision_layer = 1; var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(300, 1, 300); c.shape = x; b.add_child(c); root.add_child(b); var o: Vector3 = m.welt(Vector2(5, -8)); var h: float = m.welt(Vector2(5, 5)).y; b.global_position = Vector3(o.x, h - .55, o.z)
	w.sys.ground.h = h - .05; bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(o + Vector3.UP * .05, 0.0); f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike)
	rig = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); await takte(60); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("abgestiegen", f.zustand == f.Z.LAUFEN)
	if out != "": licht(); m.raum.visible = true; root.disable_3d = true; for k: Node in m.find_children("*", "", true, false): if k is ReflectionProbe or k is SubViewport or k is CPUParticles3D: k.set("visible", false)
	var pl: Array[int] = []; var s := str(arg.get("plaetze", "1-63")).split("-")
	for i in range(int(s[0]), int(s[-1]) + 1): pl.append(i)
	for t in str(arg.get("teil", OS.get_environment("ZT_TEIL") if OS.has_environment("ZT_TEIL") else "plaetze,abbruch,weg,tragen,speichern,kamera")).split(","): print(t); await call("t_" + t, pl)
	print("geprueft: %d fehlerhaft: %d" % [checks, fails]); quit(1 if fails else 0)
func licht() -> void:
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-52, 40, 0); so.light_energy = 1.1; root.add_child(so); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.62, .66, .70); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.86, .88, .95); e.ambient_light_energy = .75; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; root.add_child(we)
func hin(p: Dictionary) -> void:
	if f.zustand == f.Z.SITZT: f._sitz_weg(); await takte(3)
	var d: Vector3 = p.einstieg - p.gang; f._auf_die_fuesse(p.gang); f.gier = atan2(-d.x, -d.z); f.gang.setze(p.gang, f.gier); await takte(8)
func frei_laufen(name_: String) -> void:
	var weit := 0.0
	for k in 4:          # irgendeine Richtung muss gehen
		var a: Vector3 = f.global_position; f.fern = {weg = Vector2.from_angle(k * PI * .5)}; await takte(40); f.fern = {}; weit = maxf(weit, Vector2(f.global_position.x - a.x, f.global_position.z - a.z).length())
	ok(name_ + " laeuft weiter", weit > .5, "" if weit > .5 else "nur %.2f m" % weit)
func t_plaetze(pl: Array[int]) -> void:
	var zeiten := Vector2()
	for nr in pl:
		var p: Dictionary = m.platz(nr); await hin(p); var a: float = p.gang.y; ok("%d setzen" % nr, f.sitz.setzen(p)); var i := 0
		while i < 600 and f.sitz.phase != "sitzt": await physics_frame; i += 1
		zeiten.x = maxf(zeiten.x, i / 60.0); await takte(20); var be: Vector3 = f.r.global_transform * (f.r.P[0] as Vector3); var neben := Vector2(be.x - p.ort.x, be.z - p.ort.z).length()
		ok("%d sitzt" % nr, f.zustand == f.Z.SITZT and f.sitz.sitzt() and neben < .22, "" if neben < .22 else "Becken %.2f m daneben" % neben); ok("%d Hoehe" % nr, absf(be.y - a - float(p.hoch)) < .16, "" if absf(be.y - a - float(p.hoch)) < .16 else "%.2f" % (be.y - a - float(p.hoch)))
		ok("%d Hinweis" % nr, str(f.hinweis().get("text", "")) == "Aufstehen"); ok("%d F gehoert ihm" % nr, f.f_meins()); await taste("interagieren"); i = 0
		while i < 900 and f.zustand == f.Z.SITZT: await physics_frame; i += 1
		zeiten.y = maxf(zeiten.y, i / 60.0); ok("%d steht" % nr, f.zustand == f.Z.LAUFEN and not f.r.helm_weg, "Zustand %d" % f.zustand if f.zustand != f.Z.LAUFEN else ""); await frei_laufen(str(nr))
	print("   laengstes Setzen %.1f s, laengstes Aufstehen %.1f s" % [zeiten.x, zeiten.y])
func t_abbruch(pl: Array[int]) -> void:
	var laengst := 0.0
	for nr in pl:
		if nr % 5 != int(pl[0]) % 5: continue
		for t: int in [5, 45, 90, 140, 200, 280, 380]:
			var p: Dictionary = m.platz(nr); await hin(p); f.sitz.setzen(p); await takte(t); await taste("springen" if t % 2 else "reset"); var i := 0
			while i < 1200 and f.zustand == f.Z.SITZT: await physics_frame; i += 1
			laengst = maxf(laengst, i / 60.0); ok("%d Abbruch nach %d" % [nr, t], f.zustand == f.Z.LAUFEN and not f.sitz.an(), "%.1f s" % (i / 60.0)); if int(p.stuhl) > 0: ok("%d Stuhl zurueck" % nr, (m.stuhl_jetzt(p.stuhl) as Transform3D).origin.distance_to((m.stuhl(p.stuhl) as Transform3D).origin) < .06, "%.2f" % (m.stuhl_jetzt(p.stuhl) as Transform3D).origin.distance_to((m.stuhl(p.stuhl) as Transform3D).origin))
			await takte(5)
		await frei_laufen("%d" % nr)
	print("   laengstes Aufstehen %.1f s" % laengst)
func t_weg(_pl: Array[int]) -> void:
	for nr: int in [2, 20]:
		for art: String in ["menue", "moped", "stelle", "halt", "aufs"]:
			for t: int in [60, 150, 420]:
				var p: Dictionary = m.platz(nr); await hin(p); f.sitz.setzen(p); await takte(t)
				match art:
					"menue": f.auf_strasse()
					"moped": f.zum_moped()
					"stelle": f._versetze(p.gang + Vector3(0, .1, 0))
					"halt": f.halt.append("test"); await takte(1100); f.halt.erase("test")
					"aufs": f.aufs_moped()
				await takte(30); ok("%d %s nach %d" % [nr, art, t], f.zustand != f.Z.SITZT and not f.sitz.an() and not f.r.helm_weg, "Zustand %d" % f.zustand if f.zustand == f.Z.SITZT else "")
				if f.zustand == f.Z.FAHREN: await takte(30); f.absteigen()
				await bis(900, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("%d %s steht wieder" % [nr, art], f.zustand == f.Z.LAUFEN, "" if f.zustand == f.Z.LAUFEN else str(f.zustand)); if f.zustand != f.Z.LAUFEN: f.aufs_moped(); await takte(30); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN)
func tablett() -> Node3D: var t: Node3D = load("res://scripts/shop/mcd_tablett.gd").baue([11, 35, 44, 9]); root.add_child(t); return t
func t_tragen(_pl: Array[int]) -> void:
	var p: Dictionary = m.platz(20); await hin(p); f.sitz.setzen(p); await bis(600, func() -> bool: return f.sitz.sitzt()); var t := tablett(); t.global_transform = p.tablett; f.sitz.mahl = t; var n := [0]; f.sitz.fertig.connect(func(x: String) -> void: if x == "biss": n[0] += 1)
	await takte(60 * 40); ok("isst von selbst", n[0] >= 3, "%d Bissen in 40 s" % n[0]); var fest := 0.0
	f.sitz.aufstehen(t); await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("steht mit Tablett", f.zustand == f.Z.LAUFEN and f.sitz.traegt_was() == t); ok("springt nicht", not f.springen()); f.fern = {weg = Vector2(1, 0), rennen = true}
	for i in 90: await physics_frame; fest = maxf(fest, f.tempo)
	f.fern = {}; ok("geht langsam", fest < 1.45 and fest > .6, "%.2f m/s" % fest); await takte(20); ok("Tablett bei ihm", t.global_position.distance_to(f.global_position + Vector3.UP * .95) < .75, "%.2f m, Neigung %.0f Grad" % [t.global_position.distance_to(f.global_position + Vector3.UP * .95), rad_to_deg(t.global_basis.y.angle_to(Vector3.UP))])
	f._auf_die_fuesse(m.rueckgabe(1).steh, false); f.gang.setze(m.rueckgabe(1).steh, m.rueckgabe(1).gier); f.gier = m.rueckgabe(1).gier; await takte(10); f.sitz.kipp_aus(m.rueckgabe(1).klappe); await bis(400, func() -> bool: return not f.sitz.beschaeftigt()); f.sitz.leg_ab(m.rueckgabe(1).ablage); await bis(400, func() -> bool: return not f.sitz.traegt()); await takte(30); ok("abgestellt", not f.sitz.traegt() and t.global_position.distance_to(m.rueckgabe(1).ablage.origin) < .02); t.queue_free()
	t = tablett(); t.global_transform = m.rueckgabe(1).ablage; f.sitz.trage(t); await takte(100); ok("traegt", f.sitz.traegt(), str(f.sitz._tun.size())); f.aufs_moped(); await takte(5); ok("Moped: Haende leer", not f.sitz.traegt()); t.queue_free(); f.absteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN)
func t_speichern(_pl: Array[int]) -> void:
	for nr: int in [2, 20, 44]:
		var p: Dictionary = m.platz(nr); await hin(p); f.sitz.setzen(p); await takte(420); f.merken(); var d: Dictionary = g.state.get("zufuss", {}).duplicate(true); ok("%d gespeichert" % nr, not d.is_empty()); g.state.zufuss = JSON.parse_string(JSON.stringify(d)) if d.get("x") == null else d; f._sitz_weg(); f.aufs_moped(); await takte(20); g.state.zufuss = d; var gut: Variant = f.laden(); await takte(30); ok("%d geladen" % nr, f.zustand == f.Z.LAUFEN, str(gut)); ok("%d draussen" % nr, not m.innen(f.global_position), str(m.lokal(f.global_position)))
func t_kamera(pl: Array[int]) -> void:
	var raum := bike.get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); var k := SphereShape3D.new(); k.radius = .10; q.shape = k; q.collision_mask = 1 | 2; q.exclude = [f.get_rid()]; var kurz := 9.0; var wo := ""; var kopf := 9.0; var ruck := 0.0; var nah := 0; var alle := 0
	if arg.has("ich"): rig._zf._wechsel(rig)
	for nr in pl:
		var p: Dictionary = m.platz(nr); await hin(p); await takte(30); var alt: Vector3 = rig.cam.global_position; f.sitz.setzen(p); var drin := 0
		for i in 760:
			await physics_frame; await process_frame; if i == 480 and arg.has("ich"): var tb := tablett(); tb.global_transform = p.tablett; f.sitz.mahl = tb          # durch die eigenen Augen: Blick aufs Tablett, dann isst er
			var o: Vector3 = rig.cam.global_position; if i > 400 and not arg.has("ich"): rig._zf._drehe(TAU / 360.0, 0.0)
			if i > 5: ruck = maxf(ruck, o.distance_to(alt)); if arg.has("dbg") and o.distance_to(alt) > .3: print("     Sprung %.2f Bild %d %s ab %.2f kurz %.2f sk %.2f " % [o.distance_to(alt), i, f.sitz.phase, rig._zf._ab, rig._zf._kurz, rig._zf._sk], m.lokal(alt), m.lokal(o))
			alt = o; q.transform = Transform3D(Basis(), o); var tr := raum.intersect_shape(q, 1); if not tr.is_empty(): drin += 1; if arg.has("dbg") and drin % 8 == 1: print("     Bild ", i, " ", f.sitz.phase, " Kamera ", m.lokal(o), " hoch %.2f" % (o.y - m.welt(Vector2.ZERO).y), " ab %.2f hub %.2f kurz %.2f nick %.2f" % [rig._zf._ab, rig._zf._hub, rig._zf._kurz, rig._zf._nick], " Mitte ", m.lokal(rig._zf._sm), " in ", tr[0].collider.name, " ", tr[0].shape)
			if i > 400:
				alle += 1; var l := o.distance_to(rig._zf._sm); if l < .9: nah += 1
				if l < kurz: kurz = l; wo = "Platz %d" % nr
				kopf = minf(kopf, o.distance_to(f.kopf()))
			if out != "" and i in ([380, 430, 520, 610, 700] if not arg.has("ich") else [430, 520, 600, 640, 680, 720]): await foto("%s%d_%d" % ["ich" if arg.has("ich") else "k", nr, i])
		ok("%d Kamera frei" % nr, drin == 0, "" if drin == 0 else "%d Bilder in etwas" % drin)
	print("   kuerzester Abstand zum Tischpunkt %.2f m (%s), unter 0,9 m in %.1f %% der Bilder, zum Kopf %.2f m, groesster Schritt %.2f m je Bild" % [kurz, wo, 100.0 * nah / maxi(1, alle), kopf, ruck])
## Mit dem echten Ablauf (mcd_besuch.gd), nur ueber die Tasten: F hinsetzen, F aufstehen, F hinsetzen, Leertaste aufstehen, F und gleich wieder F.
func t_tasten(pl: Array[int]) -> void:
	for nr in pl:
		var p: Dictionary = m.platz(nr); await hin(p); await takte(40)
		for wie: String in ["interagieren", "springen", "sofort"]:
			var hw: Dictionary = f.hinweis(); ok("%d %s: Hinweis davor" % [nr, wie], str(hw.get("text", "")) == "Hinsetzen", "" if str(hw.get("text", "")) == "Hinsetzen" else str(hw)); await taste("interagieren"); var da: bool = await bis(120, func() -> bool: return f.zustand == f.Z.SITZT); ok("%d %s: geht los" % [nr, wie], da); if not da: continue
			if wie == "sofort": await takte(50)
			else: ok("%d sitzt" % nr, await bis(700, func() -> bool: return f.sitz.sitzt())); await takte(40); ok("%d Hinweis im Sitzen" % nr, str(f.hinweis().get("text", "")) == "Aufstehen", str(f.hinweis().get("text", "-")))
			await taste("springen" if wie == "springen" else "interagieren"); ok("%d %s: steht wieder" % [nr, wie], await bis(700, func() -> bool: return f.zustand == f.Z.LAUFEN)); await takte(60); f.gang.setze(p.gang, atan2(p.gang.x - p.einstieg.x, p.gang.z - p.einstieg.z)); f._auf_die_fuesse(p.gang); f.gier = f.gang.gier; await takte(20)
		await frei_laufen(str(nr))
func foto(n: String) -> void: root.disable_3d = false; await process_frame; await RenderingServer.frame_post_draw; var b := root.get_texture().get_image(); b.save_png(out + n + ".png"); root.disable_3d = true
