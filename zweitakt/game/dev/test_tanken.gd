extends SceneTree
## TANKEN (bike/tank.gd, bike/tanken.gd, bike/tank_bild.gd, world/zapfsaeule.gd) ohne Bild, mit echtem Moped, echter Physik und der echten Esso-Kollision.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_tanken.gd -- [--teil=reichweite,reserve,ablauf,geld,kanister,stand,regel,netz] [--moped=s51,ninja]
## reichweite: 3 Fahrweisen je Moped, hochgerechnet auf den vollen Tank (Vorgabe: gemischt 45 min, gemuetlich bis 60, Dauervollgas ab 30)
## netz: zwei Freunde tanken zugleich an anderen Saeulen, gespeist mit den Nachrichten des eigenen Ablaufs (geprueft wie auf der Leitung); ihre Hand, Pistole und Anzeige muessen genauso stimmen
## ablauf: an der Saeule von beiden Seiten; Hand am Griff (hoechstens 15 mm daneben), Pistole im Stutzen, Volltanken 12 bis 15 s, F laesst danach aufsteigen
const Tank := preload("res://scripts/bike/tank.gd"); const TB := preload("res://scripts/bike/tank_bild.gd")
const ALLE := ["s51", "s50", "schwalbe", "star", "habicht", "s51e", "sr50", "beta", "jet", "ninja", "r125"]
var g: Node; var bike: Node3D; var f: Node3D; var w: Node3D; var fails := 0; var checks := 0; var arg := {}; var meld: Array[String] = []; var boden_y := 0.0
class Boden extends Node3D:
	var y := 0.0
	func ground_y(_x: float, _z: float, _h := INF) -> float: return y
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _run.call_deferred()
func ok(name_: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name_, info])
func takte(n: int) -> void: for i in n: await physics_frame
func bis(n: int, c: Callable) -> bool:
	for i in n:
		await physics_frame; if c.call(): return true
	return false
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var q := a.trim_prefix("--").split("="); arg[q[0]] = q[1] if q.size() > 1 else "ja"
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; seed(3); w = Welt.new(); root.add_child(w); var bo := Boden.new(); w.sys = {ground = bo}; w.add_child(bo); g.world = w
	var sb := StaticBody3D.new(); var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(4000, 2, 4000); cs.shape = bx; sb.add_child(cs); sb.position.y = -1; root.add_child(sb)
	root.get_node("Events").toast.connect(func(a: String, b: String, _k: String) -> void: meld.append(a + ": " + b))
	for t in str(arg.get("teil", "reichweite,reserve,hahn,ablauf,geld,kanister,stand,regel,netz")).split(","): print("== ", t); await call("t_" + t)
	print("ERGEBNIS tanken: %d Pruefungen, %d Fehler" % [checks, fails]); quit(1 if fails else 0)
func mopeds() -> Array: return str(arg.moped).split(",") if arg.has("moped") else ALLE
func moped(id: String, p := Vector3(0, .05, 0), gier := 0.0, tank := 1.0) -> void:
	for a: StringName in [&"gas", &"bremse", &"interagieren"]: Input.action_release(a)
	if is_instance_valid(f): f.queue_free()
	if is_instance_valid(bike): bike.queue_free()
	await process_frame; await process_frame; g.state.bikes = {id: g.stock_config(id)}; g.state.current = id; g.state.bikes[id].tank = tank; g.state.erase("tank_cent"); g.state.erase("tank_schuld"); meld.clear()
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(p, gier); f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); await takte(30)
func fahre(sek: float, soll: float, voll := false) -> float:          # Minuten, die ein voller Tank so haelt
	var a: float = bike.tank.inhalt; for i in int(sek * 60.0):
		var v: float = bike.st.speed; var gas := 1.0 if voll else clampf((soll - v) * .35, 0.0, 1.0); Input.action_press(&"gas", gas) if gas > .02 else Input.action_release(&"gas"); if i % 120 == 0 and bike.global_position.length() > 1500.0: bike.global_position = Vector3(0, bike.global_position.y, 0)
		await physics_frame
	var weg := a - float(bike.tank.inhalt); return sek / 60.0 / maxf(weg, 1e-6)
func t_reichweite() -> void:
	for id: String in mopeds():
		await moped(id); Input.action_press(&"gas", 1.0); await takte(240); var lang := await fahre(20.0, 30.0 / 3.6); var voll := await fahre(20.0, 99.0, true); var misch := 0.0; var s := 0.0
		# Gemischt heisst seit dem 27.12. mit Ampeln, Anfahren, Ort und Landstrasse. Vorher rollte der Test nur gleichmaessig dahin: 45 Minuten hier waren im Spiel nur 38. Vorgabe: gemischt 42 bis 48, gemuetlich bis etwa 60, Dauervollgas ab 30
		for i in 2:
			for x: Array in [[0.0, 5.0], [50.0, 14.0], [22.0, 5.0], [50.0, 10.0], [68.0 if not id in ["ninja", "r125"] else 85.0, 16.0], [0.0, 5.0], [40.0, 8.0]]:
				var a: float = bike.tank.inhalt; if x[0] < 25.0: Input.action_press(&"bremse", .6)
				await fahre(x[1], x[0] / 3.6); Input.action_release(&"bremse"); misch += a - float(bike.tank.inhalt); s += x[1] / 60.0
		var gem := s / misch; ok("%-9s" % id, gem > 41.5 and gem < 48.5 and voll > 29.0 and voll < 38.0 and lang > 50.0 and lang < 63.0, "gemischt %.0f min, 30 km/h %.0f min, Vollgas %.0f min  |  %.1f l, voll %.2f €" % [gem, lang, voll, Tank.liter(id), Tank.voll_preis(id)])
		if id == "s51":
			for a: StringName in [&"gas"]: Input.action_release(a)
			var stand: float = bike.tank.inhalt; Input.action_press(&"bremse", 1.0); await bis(900, func() -> bool: return bike.st.speed < .1); Input.action_release(&"bremse"); await ab(); await takte(60); stand = bike.tank.inhalt; await takte(120); ok("Motor aus: kein Verbrauch", not bike.st.engine_on and is_equal_approx(stand, bike.tank.inhalt)); g.in_menu = true
			bike.input_enabled = false; bike.motor.aus = false; await takte(2); stand = bike.tank.inhalt; await takte(60); ok("Menue: kein Verbrauch", is_equal_approx(stand, bike.tank.inhalt)); bike.input_enabled = true; g.in_menu = false
func t_reserve() -> void:
	for id: String in ["s51", "ninja"]:
		await moped(id, Vector3(0, .05, 0), 0.0, .1503); Input.action_press(&"gas", .6); var min_ps := false; var r := await bis(60 * 25, func() -> bool: return bike.st.reserve); ok(id + ": Reserve kommt", r, "bei %.3f" % bike.st.tank); await takte(80)
		ok(id + ": Meldung mit Minuten und Esso", meld.any(func(m: String) -> bool: return m.begins_with("Reserve") and "Esso" in m), str(meld.slice(-1))); ok(id + ": Motor laeuft weiter", bike.st.engine_on); if id == "s51": ok("s51: Hand war am Benzinhahn", bike.rider.hahn_ab < .06, "%.0f mm" % (bike.rider.hahn_ab * 1000.0))
		ok(id + ": rund 7 Minuten Rest", absf(bike.tank.minuten() - 6.75) < .4, "%.1f min" % bike.tank.minuten())
		bike.tank.inhalt = .0008; var leer := await bis(60 * 25, func() -> bool: return bike.tank.leer); ok(id + ": laeuft leer, Motor aus", leer and not bike.st.engine_on, "%.1f km/h beim Ausgehen" % (bike.st.speed * 3.6)); await takte(20); ok(id + ": Meldung leer", meld.any(func(m: String) -> bool: return m.begins_with("Tank leer")))
		var v0: float = bike.st.speed; await takte(60); ok(id + ": rollt aus", bike.st.speed > .5 and bike.st.speed < v0, "%.1f -> %.1f km/h" % [v0 * 3.6, bike.st.speed * 3.6]); Input.action_release(&"gas"); await bis(60 * 40, func() -> bool: return bike.st.speed < .3); Input.action_press(&"gas", 1.0); await takte(240); ok(id + ": schieben geht", bike.st.speed > .6 and bike.st.speed < 3.0 and not bike.st.engine_on, "%.1f km/h" % (bike.st.speed * 3.6))
		Input.action_release(&"gas"); await takte(90); bike.tank.fuellen(bike, .3); Input.action_press(&"gas", 1.0); var an := await bis(240, func() -> bool: return bike.st.engine_on and bike.st.speed > 3.0); ok(id + ": nach dem Tanken springt er an", an and not bike.st.reserve, "%.1f km/h" % (bike.st.speed * 3.6)); Input.action_release(&"gas")

## Griff an den Benzinhahn in der Fahrt: die linke Hand kommt wirklich hin (gemessen am Knochen, Handmitte 8 cm davor) und ist nach 1,4 s zurueck am Lenker
func t_hahn() -> void:
	for id: String in mopeds():
		if not Tank._m(id).has("hahn"): continue
		await moped(id); Input.action_press(&"gas", .4); await takte(150); var h: Array = Tank._m(id).hahn; var o := Vector3(h[0], h[1], h[2]); var r: Node3D = bike.rider; r.hahn(o); var nah := INF; var knochen: int = r.skel.find_bone("hand_l"); for i in 100:
			await process_frame; nah = minf(nah, (bike.visual.global_transform.affine_inverse() * r.skel.global_transform * r.skel.get_bone_global_pose(knochen).origin).distance_to(o))
		ok(id + ": Hand am Hahn", r.hahn_ab < .075 and nah < .20, "Ziel %.0f mm, Handgelenk %.0f mm davor" % [r.hahn_ab * 1000.0, nah * 1000.0]); Input.action_release(&"gas")

# ---------------------------------------------------------------- Saeule
var L: Node3D
func esso() -> Node:
	if L == null:
		L = load("res://scripts/world/landmarks.gd").new(); w.add_child(L); L._materialien()
		for m: Dictionary in L.TABELLE: if str(m.modell) == "3616": ResourceLoader.load_threaded_request(L.DIR + "3616.glb"); L._setzen(m)
		w.sys.ground.y = 57.07; await takte(3)
	return get_first_node_in_group("zapfsaeulen")
func an_saeule(id: String, nr: int, tank: float, richtung := 1.0, abstand := 1.95) -> void:
	var s: RefCounted = (await esso()).stelle(nr); var p: Vector3 = s.x * Vector3(.15, 0, abstand); p.y = 57.12; var vor: Vector3 = s.x.basis.x * richtung; await moped(id, p, atan2(-vor.x, -vor.z), tank); await takte(40)
func ab() -> bool: f.absteigen(); var r := await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(30); return r
## Laeuft den ganzen Ablauf durch. halten(liter) -> bool: Taste
func durch(halten: Callable) -> Dictionary:
	var e := {fehler = 0.0, wo = -1, tankt = 0.0, spitze = 0.0, zeit = 0.0, phasen = {}, seil = 0.0}; var t := 0
	while f.tanken.an() and t < 60 * 90:
		await physics_frame; await process_frame; t += 1; if not f.tanken.an(): break
		var b: RefCounted = f.tanken.bild; var ph := int(b.phase); e.phasen[ph] = float(e.phasen.get(ph, 0.0)) + 1.0 / 60.0; f.tanken.fern_f = halten.call(f.tanken.liter); if b.fehler > e.fehler: e.fehler = b.fehler; e.wo = ph
		if f.tanken.fliesst: e.tankt += 1.0 / 60.0
		if ph == TB.P.TANKT: e.spitze = maxf(e.spitze, ((b.ding.knoten as Node3D).global_transform * (b.ding.punkt as Vector3)).distance_to(b.stutzen()))
		if f.tanken.stelle: var q: RefCounted = f.tanken.stelle; e.seil = maxf(e.seil, q.seil.p[25].distance_to(q.pistole.global_transform * Vector3(0, -.004, .150)))
	f.tanken.fern_f = false; e.zeit = t / 60.0; return e
func t_ablauf() -> void:
	for id: String in mopeds():
		for ri: float in ([1.0, -1.0] if not arg.has("seite") else [float(str(arg.seite))]):
			g.state.money = 100; await an_saeule(id, 8, .02, ri); if ri > 0.0: ok(id + ": Hinweis im Sattel", str(f.hinweis().get("text", "")) == "Absteigen und tanken", str(f.hinweis()))
			var geld := int(g.state.money); if not await ab(): ok(id + " steigt ab", false); continue
			if ri > 0.0: ok(id + ": Hinweis zu Fuss", str(f.hinweis().get("text", "")) == "Tanken", str(f.hinweis()))
			var los: bool = f.tanken.druck(); var liter := Tank.liter(id) * .98; var e := await durch(func(_l: float) -> bool: return true); var preis := liter * Tank.preis(id)
			ok("%s Seite %+d" % [id, int(ri)], los and e.fehler < .015 and e.spitze < .004 and e.seil < .03 and bike.tank.inhalt > .999 and absf(e.tankt - 13.5) < 1.6, "Hand %.0f mm (Phase %d), Rohr %.0f mm, tankt %.1f s, ganz %.1f s, Schlauch %.0f mm" % [e.fehler * 1000.0, e.wo, e.spitze * 1000.0, e.tankt, e.zeit, e.seil * 1000.0])
			ok("%s bezahlt" % id, absf(float(geld - int(g.state.money)) + int(g.state.get("tank_cent", 0)) / 100.0 - preis) < .02, "%d € und %d Cent, gerechnet %.2f" % [geld - int(g.state.money), int(g.state.get("tank_cent", 0)), preis]); if ri > 0.0: await takte(20); ok(id + ": danach F = Aufsteigen", str(f.hinweis().get("text", "")) == "Aufsteigen", str(f.hinweis()))
func t_geld() -> void:
	g.state.money = 5; await an_saeule("s51", 8, .1); await ab(); f.tanken.druck(); var e := await durch(func(_l: float) -> bool: return true); ok("Geld reicht nicht: stoppt beim letzten Cent", int(g.state.money) == 0 and absf((bike.tank.inhalt - .1) * 8.7 * Tank.preis("s51") - 5.0) < .011, "%.2f € getankt, %d € uebrig, %s" % [(bike.tank.inhalt - .1) * 8.7 * Tank.preis("s51"), g.state.money, meld.filter(func(m: String) -> bool: return "Geld" in m)])
	g.state.money = 50; await an_saeule("s51", 8, .1); await ab(); f.tanken.druck(); e = await durch(func(l: float) -> bool: return l < 2.0); ok("loslassen: hoert auf, haengt ein, bezahlt", bike.tank.inhalt > .3 and bike.tank.inhalt < .36 and int(g.state.money) < 50 and not f.tanken.an(), "%.2f, %d €" % [bike.tank.inhalt, g.state.money])
	g.state.money = 50; await an_saeule("s51", 8, .1); await ab(); f.tanken.druck(); await bis(1200, func() -> bool: return f.tanken.bild.phase == TB.P.MOPED); Input.action_press(&"links"); await takte(40); Input.action_release(&"links"); e = await durch(func(_l: float) -> bool: return false); var s: RefCounted = (await esso()).stelle(8); ok("weglaufen bricht sauber ab", int(g.state.money) == 50 and not f.tanken.an() and s.frei and s.pistole.global_position.distance_to(s.halter.origin) < .001 and f.halt.is_empty(), "ganz %.1f s" % e.zeit)
	await an_saeule("s51", 8, .1); await ab(); f.tanken.druck(); await bis(1200, func() -> bool: return f.tanken.bild != null and f.tanken.bild.phase == TB.P.TANKT); f.tanken.fern_f = true; await takte(120); f.stolpern(Vector3(2, 0, 0)); await takte(10); f.tanken.fern_f = false; ok("umgerannt: Pistole haengt wieder, bezahlt", not f.tanken.an() and s.frei and int(g.state.money) < 50, "%d €" % g.state.money)
	await an_saeule("s51", 8, 1.0); ok("voll: kein Hinweis", f.tanken.angebot().is_empty()); await an_saeule("s51", 8, .4); s.frei = false; await takte(20); ok("besetzt", f.tanken.angebot().get("art", "") != "saeule" or f.tanken.angebot().nr != 8, str(f.tanken.angebot())); s.frei = true
func t_kanister() -> void:
	w.sys.ground.y = 0.0; await moped("s51", Vector3(0, .05, 0), 0.0, .0004); g.state.money = 3; Input.action_press(&"gas", .5); await bis(1500, func() -> bool: return bike.tank.leer); Input.action_release(&"gas"); await bis(1800, func() -> bool: return bike.st.speed < .2); var p: int = f.tanken.kanister_preis(); ok("Kanister rufen ohne Geld geht", f.tanken.kanister_rufen() == "" and int(g.state.money) == 0 and int(g.state.tank_schuld) == p - 3, "%d €, davon %d angeschrieben" % [p, g.state.tank_schuld])
	ok("zweimal rufen geht nicht", f.tanken.kanister_rufen() != ""); var s := 0; while not f.tanken.kanister.da and s < 100 * 60: await physics_frame; s += 1
	ok("kommt in 60 bis 90 s", s >= 59 * 60 and s <= 91 * 60, "%d s" % (s / 60)); await takte(20); ok("Hinweis im Sattel", "Kanister" in str(f.hinweis().get("text", "")), str(f.hinweis())); await ab(); ok("Hinweis zu Fuss", "Kanister" in str(f.hinweis().get("text", "")), str(f.hinweis())); f.tanken.druck(); var e := await durch(func(_l: float) -> bool: return false)
	ok("2 Liter im Tank", absf(bike.tank.inhalt * 8.7 - 2.0) < .02 and not f.tanken.an(), "%.2f l, Hand %.0f mm (Phase %d), ganz %.1f s" % [bike.tank.inhalt * 8.7, e.fehler * 1000.0, e.wo, e.zeit]); ok("Hand am Kanister", e.fehler < .02)
	await takte(20); f.aufsteigen(); await bis(400, func() -> bool: return f.zustand == f.Z.FAHREN); await takte(20); Input.action_press(&"gas", 1.0); ok("faehrt wieder", await bis(300, func() -> bool: return bike.st.speed > 4.0), "%.1f km/h" % (bike.st.speed * 3.6)); Input.action_release(&"gas"); g.add_money(20); await takte(3); ok("Schuld wird abgezogen", int(g.state.tank_schuld) == 0 and int(g.state.money) == 20 - (p - 3), "%d €" % g.state.money)
func t_stand() -> void:
	await moped("s51"); g.state.bikes.s51.erase("tank"); bike.setup(g.config()); await takte(5); ok("alter Spielstand startet voll", bike.st.tank > .999 and not bike.st.reserve); g.state = g.new_state(); bike.setup(g.config()); ok("neues Spiel startet voll", Tank.stand("s51") == 1.0)
	await moped("s51", Vector3(0, .05, 0), 0.0, .42); await takte(90); ok("je Moped gespeichert", absf(float(g.state.bikes.s51.tank) - .42) < .01, str(g.state.bikes.s51.tank)); var c: Dictionary = g.stock_config("beta"); c.bike = "beta"; c.leihe = true; bike.setup(c); await takte(90); ok("Leihmoped ist betankt und verbraucht nichts", bike.st.tank == 1.0 and absf(float(g.state.bikes.s51.tank) - .42) < .01)
	await moped("eride"); ok("E Ride hat keinen Tank", bike.tank == null and bike.st.tank == -1.0 and f.tanken.kanister_geht() != "")
func t_regel() -> void:
	await moped("s51", Vector3(0, .05, 0), 0.0, .3); g.setze_runde(g.eigene_regeln().merged({tanken = false}, true), true); Input.action_press(&"gas", 1.0); await takte(300); ok("Regel aus: kein Verbrauch, kein Kanister", absf(bike.tank.inhalt - .3) < .0001 and f.tanken.kanister_geht() != "" and Tank.aus()); bike.tank.inhalt = 0.0; bike.tank.leer = true; await takte(120); ok("Regel aus: auch ein leerer Tank faehrt", bike.st.engine_on and bike.st.speed > 1.0)
	g.setze_runde({}); Input.action_release(&"gas"); await takte(5); ok("allein immer an", not Tank.aus()); var R: GDScript = load("res://scripts/net/regeln.gd"); for v: String in ["entspannt", "stunts", "normal", "hart"]: ok("Vorlage " + v, R.VORLAGEN[v].regeln.tanken == (v in ["normal", "hart"]) if R.VORLAGEN[v].has("regeln") else R.VORLAGEN[v].get("tanken") == (v in ["normal", "hart"]))
func freund(nr: int, id: String, st: RefCounted) -> Dictionary:
	var m: Node3D = load("res://scripts/net/mitfahrer.gd").new(); m.auch_ohne_bild = true; root.add_child(m); m.setup(nr, "Freund %d" % nr, Color.RED, g.stock_config(id)); var z: RefCounted = load("res://scripts/bike/bike_state.gd").new(); return {knoten = m, st = st, z = z, id = id, fehler = 0.0, wo = 0, spitze = 0.0, phasen = {}, besetzt = false, text = "", seil = 0.0}
func t_netz() -> void:
	var F: GDScript = load("res://scripts/net/mitfuss.gd"); var Pa: GDScript = load("res://scripts/net/paket.gd"); g.state.money = 100; await an_saeule("s51", 8, .72); var sa: Node3D = await esso(); var ich: RefCounted = sa.stelle(8); var kam := Camera3D.new(); root.add_child(kam); kam.make_current(); kam.global_position = ich.x * Vector3(0, 2.0, 6.0)
	var fr := [freund(2, "s51", sa.stelle(2)), freund(3, "ninja", sa.stelle(12))]; for e: Dictionary in fr: e.st.zeige(0.0, 0.0, "", 0.0)
	await bis(1200, func() -> bool: return fr.all(func(e: Dictionary) -> bool: return is_instance_valid(e.knoten.n) and is_instance_valid(e.knoten.n.rider))); await ab(); ok("ich tanke", f.tanken.druck()); var s := 0; var t := 0; var n0: Vector3 = fr[0].st.x.origin
	while t < 60 * 60:
		var k: Dictionary = f.tanken.netz(); if t % 6 == 0:
			for e: Dictionary in fr:
				var w_: Transform3D = (e.st.x as Transform3D) * (ich.x as Transform3D).affine_inverse(); var p := w_ * f.global_position; var gi: float = f.gier + w_.basis.get_euler().y; s += 1; var kk := k.duplicate(); if not kk.is_empty() and int(kk.n) >= 0: kk.n = e.st.nr
				e.z.transform = w_ * bike.st.transform; e.knoten.paket(Pa.entpacke(Pa.packe(e.z, {}, Time.get_ticks_msec()))); var d := {t = "fuss", nr = e.knoten.id, s = s, a = 1, x = p.x, y = p.y, z = p.z, g = gi, v = f.gang.v, l = 0, u = 0, b = 0.0}; if not kk.is_empty(): d.k = kk
				F.an_spieler(e, F.sauber(bytes_to_var(var_to_bytes(d)), e.knoten.id))
		f.tanken.fern_f = true; await physics_frame; await process_frame; t += 1
		for e: Dictionary in fr:
			var mt: RefCounted = e.knoten.fuss.tankt if e.knoten.fuss else null; if mt == null or mt.bild == null: continue
			var b: RefCounted = mt.bild; var ph := int(b.phase); e.phasen[ph] = true; if b.t > .5 and b.fehler > e.fehler: e.fehler = b.fehler; e.wo = ph
			if ph == TB.P.TANKT and b.t > .5: e.spitze = maxf(e.spitze, ((b.ding.knoten as Node3D).global_transform * (b.ding.punkt as Vector3)).distance_to(b.stutzen())); e.besetzt = not e.st.frei and sa.naechste(e.knoten.n.global_position, true) != e.st.nr; e.seil = maxf(e.seil, e.st.seil.p[25].distance_to(e.st.pistole.global_transform * Vector3(0, -.004, .150)))
		if t % 300 == 0 and arg.has("laut"): print("  t ", t, " k ", k, " | ", fr.map(func(e: Dictionary) -> Array: return [is_instance_valid(e.knoten.n), e.knoten.visible, e.knoten.fuss != null and e.knoten.fuss.an, e.knoten.fuss.tankt._k if e.knoten.fuss and e.knoten.fuss.tankt else "-"]))
		if k.is_empty() and t > 200 and t % 6 == 2: break          # die letzte Nachricht (fertig) ist noch hinausgegangen
	for i in 5: await physics_frame
	for e: Dictionary in fr: ok("Freund mit %s tankt sichtbar" % e.id, e.phasen.size() >= 11 and e.fehler < .02 and e.spitze < .004 and e.seil < .03 and e.besetzt and e.st.frei and e.st.pistole.global_position.distance_to(e.st.halter.origin) < .001 and e.knoten.fuss.tankt.bild == null, "Phasen %d, Hand %.0f mm (Phase %d), Rohr %.0f mm, Schlauch %.0f mm, Saeule besetzt %s, danach frei %s" % [e.phasen.size(), e.fehler * 1000.0, e.wo, e.spitze * 1000.0, e.seil * 1000.0, e.besetzt, e.st.frei])
	ok("kaputte Nachricht wird verworfen", F.sauber({t = "fuss", s = 1, a = 1, x = 0, y = 0, z = 0, g = 0, v = 0, l = 0, u = 0, b = 0, k = {p = "x"}}, 2).get("k", {1: 1}).is_empty())
	var tw := freund(4, "s51", sa.stelle(2)); tw.knoten.queue_free(); for e: Dictionary in fr: e.knoten.queue_free()
	await takte(5); ok("geht einer weg, ist seine Saeule frei", sa.stelle(2).frei and n0 != Vector3.ZERO); kam.queue_free()
