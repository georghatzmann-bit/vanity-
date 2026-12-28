extends SceneTree
## Hitze, Klemmer und Fresser mit echter Physik (bike.gd, waerme.gd, verschleiss.gd).
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_hitze.gd -- [--only=burnout,fahrt,klemmer,gasweg,sturz,aus] [--bike=s51,ninja] [--stufe=serie,start,voll] [--verlauf]
const Bike := preload("res://scripts/bike/bike.gd")
const V := preload("res://scripts/bike/verschleiss.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const VOLL := {s51 = ["zyl_90", "kol_schmiede", "kw_renn", "ver_28", "luf_race", "aus_reso2", "krm_36", "kup_renn", "get_5r", "zue_race", "ket_race", "rei_semi"],
	beta = ["bt_zyl_88r", "bt_dro_offen", "bt_luf_sport", "bt_mem_carbon", "bt_kup_verst", "bt_zue_innen", "bt_ver_28", "bt_aus_88"], jet = ["jt_dro_offen", "jt_zyl_95", "jt_aus_95", "jt_ver_28", "jt_mem_doppel", "jt_luf_carbon", "jt_kw_renn", "jt_zue_prog", "jt_kup_renn", "jt_gew_24", "jt_var_giga", "jt_rie_breit", "jt_fed_cnc", "jt_pri_renn2", "jt_kue_gross"], ninja = ["ni_zyl_450", "ni_kup_renn", "ni_ecu_race", "ni_kue_gross", "ni_ket_renn", "ni_schw_alu", "ni_luf_dauer"], r125 = ["yr_zyl_195", "yr_kpf_port", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_titan", "yr_kw_verst", "yr_kup_kera", "yr_get_quick2", "yr_ket_verst", "yr_kue_zusatz"], eride = ["er_akk_gross"], sr50 = ["zyl_90", "kol_schmiede", "ver_28", "aus_reso2", "zue_race"], schwalbe = ["zyl_90", "kol_schmiede", "ver_28", "aus_reso2", "zue_race"], star = ["zyl_75", "kw_verst"], habicht = []}
var TICK := 1.0 / Engine.physics_ticks_per_second
var args := {}; var checks := 0; var fails := 0; var game: Node; var ev: Node; var world: Node3D; var b: RigidBody3D; var v: Node3D; var rufe := []; var brueche := []

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); ev = root.get_node("Events"); game.state = game.new_state(); game.settings.verschleiss = str(args.get("modus", "normal")); root.get_node("Geo").free(); ev.toast.connect(func(a: String, t: String, k: String) -> void: rufe.append([a, t, k]))
	Eingabe.setup(); world = Node3D.new(); root.add_child(world); _box(Vector3(6000, 2, 40000), Vector3(0, -1, 0)); _box(Vector3(20, 4, 1), Vector3(300, 2, -60)); await physics_frame
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; b.setup(game.config()); v = b.verschleiss; v.immer = true; v.defekt.connect(func(d: Dictionary) -> void: brueche.append(d.id))
	for n in Array(str(args.get("only", "burnout,fahrt,klemmer,gasweg,fahne,sturz,aus")).split(",")): print("\n== ", n); await call("t_" + n)
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(n: String, c: bool, info := "") -> void: checks += 1; fails += int(not c); print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _box(size: Vector3, pos: Vector3) -> void:
	var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = size; c.shape = x; s.add_child(c); s.position = pos; s.collision_layer = 1; s.set_meta("surface", "asphalt"); world.add_child(s)
func sim(sek: float, drive := {}, jeder := Callable()) -> void:
	b.drive = drive if not drive.is_empty() else {gas = 0.0}
	for i in int(sek / TICK): await physics_frame; if jeder.is_valid(): jeder.call()
func frisch(bike := "s51", teile := [], setup := {}) -> void:
	game.state = game.new_state(); game.state.money = 500; var c: Dictionary = game.stock_config(bike); for id: String in teile: if not V.katalogteil(id).is_empty(): c.parts[V.katalogteil(id).slot] = id
	if teile == ["start"]: c = game.start_config(bike)                        # so steht das Startmoped in der Garage (Jetforce: 70 ccm, 15 PS)
	if not setup.is_empty(): c.setup = setup
	game.state.bikes[bike] = c; game.state.current = bike; game.settings.assist = 0.6; game.settings.auto_shift = true; b.setup(c); b.motor.auto = true; b.assist = 0.6; b.wet = 0.0; b.klemmer = 0.0; b.waerme.anteil = 0.6
	if b.st.crashed: b.reset_upright()
	b.teleport(Vector3.ZERO, 0.0); v.sperre = false; await sim(0.4); v._f.zeit = 9999.0; rufe.clear(); brueche.clear()
func mopeds() -> Array: return Array(str(args.get("bike", "s51,sr50,star,beta,eride,ninja,r125,jet")).split(","))
func stufen() -> Array: return Array(str(args.get("stufe", "serie,voll")).split(","))

## Burnout wie im Spiel: W und S halten. Schwache Mopeds bekommen das Rad mit kurz gezogener Kupplung los (Roller: nur W und S)
func brenn(sek: float, neu := false) -> void:
	if neu and not b.motor.vario: await sim(0.7, {gas = 1.0, bremse = 1.0, kupplung = 1.0}); sek -= 0.7
	await sim(maxf(sek, 0.1), {gas = 1.0, bremse = 1.0})
## Burnout im Stand bis heiss, bis zum Klemmer und wieder von vorn bis zum Fresser
func t_burnout() -> void:
	for bk: String in mopeds():
		if not game.catalog.bikes.has(bk): continue
		for st: String in stufen():
			await frisch(bk, VOLL.get(bk, []) if st == "voll" else ["start"] if st == "start" else []); var t := 0.0; var warm := -1.0; var klemmt := []; var z := ""; var lauf := []; var naechst := 0.0; var weg := b.global_position; var frisch_ := true; var dreht := 0.0
			while t < 420.0 and brueche.is_empty() and klemmt.size() < 6:
				if b.klemmer > 0.0: klemmt.append(t); await sim(b.klemmer + 0.7, {gas = 0.0}); b.waerme.anteil = maxf(b.waerme.anteil, 0.6); frisch_ = true; continue
				await brenn(1.0, frisch_); frisch_ = false; t += 1.0; dreht += 1.0 if b.st.spin_r > 2.0 else 0.0
				if warm < 0.0 and b.waerme.stufe() >= 1: warm = t
				if t >= naechst: naechst += 10.0; lauf.append("%d" % roundi(b.waerme.grad()))
				if b.global_position.distance_to(weg) > 200.0 or b.st.crashed: await sim(0.1); b.reset_upright(); b.teleport(Vector3.ZERO, 0.0); weg = b.global_position; z += "!"; frisch_ = true
			print("   %-8s %-5s %4.1f PS  heiss nach %4.0f s  Klemmer %s  Ende %s (%.0f s)  Rad dreht %.0f %% der Zeit durch %s" % [bk, st, b.motor.ps_peak, warm, klemmt.map(func(x: float) -> int: return roundi(x)), brueche, t, 100.0 * dreht / maxf(t, 1.0), z])
			if args.has("verlauf"): print("            Grad je 10 s: ", " ".join(lauf)); print("            ", rufe.slice(0, 4).map(func(q: Array) -> String: return q[0]))
			if st == "serie" and bk in ["s51", "sr50", "schwalbe"]: ok("%s Serie: heiss nach 55 bis 120 s" % bk, warm >= 55.0 and warm <= 120.0, "%.0f s" % warm)
			if not klemmt.is_empty(): ok("%s %s: von der Warnung bis zum Klemmer mindestens 12 s" % [bk, st], klemmt[0] - warm >= 12.0, "%.0f s" % (klemmt[0] - warm))
## Normale Fahrt wird nie zu heiss: Stadt (Vollgas und bremsen) und 5 min Vollgas geradeaus
func t_fahrt() -> void:
	for bk: String in mopeds():
		if not game.catalog.bikes.has(bk): continue
		for st: String in stufen():
			await frisch(bk, VOLL.get(bk, []) if st == "voll" else ["start"] if st == "start" else []); var hoch := [0.0, 0.0]; var stadt := 0.0
			for i in 9: await sim(8.0, {gas = 1.0}, func() -> void: hoch[0] = maxf(hoch[0], b.hitze)); await sim(2.5, {bremse = 1.0}); await sim(1.0)
			stadt = b.waerme.grad(); b.teleport(Vector3.ZERO, 0.0); await sim(200.0, {gas = 1.0}, func() -> void: hoch[1] = maxf(hoch[1], b.hitze))
			ok("%s %s wird beim Fahren nicht heiss" % [bk, st], hoch[0] < 0.9 and hoch[1] < 0.9, "Stadt %.2f (%.0f Grad), Vollgas %.2f (%.0f Grad) bei %.0f km/h" % [hoch[0], stadt, hoch[1], b.waerme.grad(), b.st.speed * 3.6])
## Klemmer bei 60 km/h: ohne und mit gezogener Kupplung
func t_klemmer() -> void:
	for bk: String in ["s51", "beta", "ninja", "r125", "jet", "eride"]:
		for zieht: bool in [false, true]:
			await frisch(bk); await sim(14.0, {gas = 1.0}); while b.st.speed * 3.6 > 61.0: await sim(0.1, {bremse = 0.4})
			var v0: float = b.st.speed; var lauf := []; var blo := [0.0, 0.0]; b.klemmen(20.0); var t0 := Time.get_ticks_msec(); var bremst := [0.0]; var vor := [v0]
			var mess := func() -> void:
				if b.wr.w * b.wr.R < b.st.speed * 0.4 and b.st.speed > 2.0: blo[0] += TICK
				bremst[0] = maxf(bremst[0], (vor[0] - b.st.speed) / TICK); vor[0] = b.st.speed; blo[1] = maxf(blo[1], absf(b.st.lean))
			for i in 10: await sim(0.5, {gas = 0.6, kupplung = 1.0} if zieht else {gas = 0.6}, mess); lauf.append(roundi(b.st.speed * 3.6))
			print("   %-6s %s  von %.0f km/h, je 0,5 s: %s  Hinterrad blockiert %.2f s, Schraeglage bis %.0f Grad, Sturz %s" % [bk, "Kupplung gezogen" if zieht else "Haende weg      ", v0 * 3.6, lauf, blo[0], rad_to_deg(blo[1]), b.st.crashed])
			ok("%s: kein Sturz" % bk, not b.st.crashed); await sim(17.0); var an: bool = false; for i in 8: await sim(0.5, {gas = 1.0}); an = an or b.st.engine_on and b.st.speed > 1.0
			ok("%s: laeuft nach dem Abkuehlen wieder" % bk, an, "%.0f km/h, Leistung %.2f, %s" % [b.st.speed * 3.6, v.faktor.leistung, v.defekte().map(func(d: Dictionary) -> String: return d.id)])
## Bei der Warnung Gas weg: nichts passiert
func t_gasweg() -> void:
	for bk: String in ["s51", "beta", "jet", "eride"]:
		await frisch(bk, ["start"]); var t := 0.0; while b.waerme.stufe() < 1 and t < 300.0: await brenn(1.0, t == 0.0); t += 1.0
		var h0: float = b.waerme.grad(); var kalt := 0.0; while b.waerme.stufe() > 0 and kalt < 60.0: await sim(0.5, {gas = 0.35}); kalt += 0.5
		ok("%s: Gas weg reicht" % bk, brueche.is_empty() and v.defekte().is_empty() and b.klemmer <= 0.0 and t < 300.0 and kalt < 40.0, "heiss nach %.0f s mit %.0f Grad, wieder normal nach %.0f s, Meldung %s" % [t, h0, kalt, rufe.map(func(q: Array) -> String: return q[0])])
## Sieht man es? Zaehlt die Schwaden, die bike_fx.gd am Zylinder losschickt (Farbe mit Alpha 0,34): normal keine, heiss eine duenne Fahne, geklemmt qualmt er, obwohl der Motor steht
class Zaehler extends Node3D:
	var n := 0; var menge := 1.0
	func rauch(_p: Vector3, _v: Vector3, _g: float, c: Color, _l := 1.6, _w := 3.0, _b := -1e6) -> void: n += int(absf(c.a - .34) < .0005 and absf(c.b - .88) < .001)
	func funken(_p: Vector3, _d: Vector3, _n: int, _t := 6.0) -> void: pass
	func staub(_p: Vector3, _v: Vector3, _b: String, _m: float) -> void: pass
	func wasser(_p: Vector3, _v: Vector3, _n: int, _x := .3) -> void: pass
	func scherben(_p: Vector3, _v: Vector3, _n: int) -> void: pass
	func spur(_k: Variant, _p: Vector3, _no: Vector3, _d: Vector3, _b: float, _s: float, _e := false, _f := Color()) -> void: pass
	func spur_ende(_k: Variant, _a := true) -> void: pass
class Welt extends Node3D:
	var sys := {}
func t_fahne() -> void:
	await frisch("s51"); var welt := Welt.new(); world.add_child(welt); var z := Zaehler.new(); welt.add_child(z); welt.sys.fx = z; var war: Variant = game.world; game.world = welt
	var f: Node3D = load("res://scripts/fx/bike_fx.gd").new(); b.add_child(f); f.setup("s51", game.config()); var r := []
	for h: float in [.6, .97, -1.0]:
		z.n = 0; if h < 0.0: b.klemmen(20.0)
		for i in int(2.0 / TICK):
			if h > 0.0: b.waerme.anteil = h
			b.drive = {gas = 0.0}; await physics_frame; f.update_state(b.st, TICK)
		r.append(z.n / 2.0)
	ok("Fahne am Zylinder: normal nichts, heiss duenn, geklemmt dick", r[0] == 0.0 and r[1] > 2.0 and r[2] > r[1] * 1.5 and not b.motor.running, "Schwaden je s %s" % str(r)); b.klemmer = 0.0; b.waerme.kalt(); f.queue_free(); game.world = war; welt.queue_free()
## 15 Stuerze in 15 Minuten, danach nach Hause
func t_sturz() -> void:
	for bk: String in mopeds():
		if not game.catalog.bikes.has(bk): continue
		await frisch(bk); seed(7); var hart := []
		var h := func(st: float, _p: Vector3) -> void: hart.append(snappedf(st, 0.1))
		ev.crash.connect(h)
		for i in 15:
			b.teleport(Vector3(300, 0, -20.0 - i * 1.5) if i % 3 else Vector3(0, 0, 0), 0.0); await sim(0.3); var v1 := 6.0 + i % 5 * 2.2; b._dv = Vector3(0, 0, -v1); b.wf.w = v1 / b.wf.R; b.wr.w = v1 / b.wr.R; b.motor.gear = mini(2, b.motor.gears.size() - 1)
			if i % 3 == 0: await sim(0.4, {gas = 0.4}); b.crash.fall(b, 4.0 + i % 4, "umgefallen")
			await sim(4.0, {gas = 0.6}); if b.st.crashed: b.reset_upright()
			v.takt(1.0, {fahrt = 56.0}); await sim(0.3)
		ev.crash.disconnect(h); b.teleport(Vector3.ZERO, 0.0); await sim(0.5); var x0 := b.global_position; await sim(60.0, {gas = 0.9}); var m := b.global_position.distance_to(x0); var l: Array = v.defekte().map(func(d: Dictionary) -> String: return d.id + ":" + d.stufe)
		ok("%s faehrt nach 15 Stuerzen heim" % bk, m > 400.0 and not v.liegen(), "%.0f m in 60 s, %d Aufpraelle bis %.1f m/s, %s, Meldungen %s, Heilen %d Euro" % [m, hart.size(), hart.max() if not hart.is_empty() else 0.0, l, rufe.map(func(q: Array) -> String: return q[0]), v.kosten_alles("selbst", false)])
## Runde mit "Aus": kein Schaden, kein Zeichen, keine Kraft weg
func t_aus() -> void:
	await frisch(); game.runden_regeln = game.eigene_regeln(); game.runden_regeln.verschleiss = "aus"; b.setup(game.config()); b._env(); await sim(0.5); var hoch := [0.0]
	await brenn(1.0, true); for i in 150: await brenn(1.0); hoch[0] = maxf(hoch[0], b.hitze)
	v._sturz(20.0, b.global_position)
	ok("Aus: 150 s Burnout ohne Folgen", hoch[0] < 0.9 and b.klemmer <= 0.0 and v.defekte().is_empty() and v.anzeige().is_empty() and v.pflege("s51").is_empty() and b.motor.gut == 1.0, "Waerme %.2f" % hoch[0]); game.runden_regeln = {}

## Nur Zahlen: wie viel Last liegt wirklich an? (zum Einstellen von waerme.gd)
func t_last() -> void:
	for bk: String in mopeds():
		await frisch(bk); var o := [0.0, 0.0, 0.0, 0.0, 0]; var mess := func() -> void: o[0] += clampf(b.motor.load_f, 0.0, 1.2); o[1] += b.motor.w * 9.5492966 / maxf(b.motor.n_peak, 1.0); o[2] += absf(b.motor.watt()) / 735.5 / b.motor.ps_peak if b.motor.has_method("watt") else 0.0; o[3] += b.wr.s; o[4] += 1
		var zeig := func(n: String) -> void: print("   %-8s %-10s Last %.2f  Drehzahl/Spitze %.2f  Leistung/Spitze %.2f  %.0f km/h  %d Grad" % [bk, n, o[0] / o[4], o[1] / o[4], o[2] / o[4], b.st.speed * 3.6, b.waerme.grad()]); for i in 5: o[i] = 0.0 if i < 4 else 0
		await brenn(1.0, true); b.drive = {gas = 1.0, bremse = 1.0}; await sim(8.0, {gas = 1.0, bremse = 1.0}, mess); zeig.call("Burnout"); await sim(6.0, {bremse = 1.0}); b.teleport(Vector3.ZERO, 0.0)
		await sim(5.0, {gas = 1.0}, mess); zeig.call("anfahren"); await sim(15.0, {gas = 1.0}); await sim(5.0, {gas = 1.0}, mess); zeig.call("Vollgas"); await sim(10.0, {gas = 0.4}, mess); zeig.call("rollt")
