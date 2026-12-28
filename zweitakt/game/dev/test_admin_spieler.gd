extends "res://dev/admin_buehne.gd"
## ADMIN-WIRKUNGEN AM SPIELER, ohne Bild: jeder Befehl auf dem Moped, zu Fuss, im Wheelie, neben einer Hauswand, unter einer Bruecke, doppelt, abgebrochen; dazu, was ein Mitspieler davon sieht.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_admin_spieler.gd -- [--nur=rakete,ballon] [--bike=s51]
var fehl := 0; var gut := 0; var unfall := 0; var werte := {}; var toasts: Array[String] = []; var hoechst := 0.0; var sprung := 0.0; var _alt := Vector3.INF; var krachen := 0
const SEK := {rakete = 14.0, ballon = 15.0, kaefig = 10.0}
func ok(was: String, x: bool, mehr := "") -> void:
	if x: gut += 1
	else: fehl += 1
	if not x or a.has("laut"): print("   %s  %s %s" % ["ok    " if x else "FEHLER", was, mehr])
func _ende() -> int: print("\n%d ok, %d Fehler" % [gut, fehl]); return mini(fehl, 100)
func _spur() -> void:
	var o: Vector3 = g.ich().global_position; hoechst = maxf(hoechst, o.y); if _alt != Vector3.INF: sprung = maxf(sprung, o.distance_to(_alt))
	_alt = o
func _merke() -> void: hoechst = 0.0; sprung = 0.0; _alt = Vector3.INF
func _fig() -> Node3D:
	var k := b.rider.skel.get_parent() as Node3D; while k.get_parent() != b.rider: k = k.get_parent()
	return k
## Danach muss alles wie vorher sein
func normal(was: String, zu_fuss := false, liegt := false) -> void:
	var o: Vector3 = g.ich().global_position; var fe: Array[String] = []
	if adm._griff or adm._ph != "" or adm._kid != "": fe.append("Griff haengt (%s/%s)" % [adm._kid, adm._ph])
	if adm.get_child_count() > 0: fe.append("%d Modelle uebrig" % adm.get_child_count())
	if not adm._schau.is_empty(): fe.append("Schau haengt")
	if absf(b.visual.scale.x - 1.0) + absf(b.rider.scale.x - 1.0) + absf(_fig().scale.x - 1.0) + (b.rider.skel.get_bone_pose_scale(b.rider.bi.head) - Vector3.ONE).length() > .002: fe.append("Groesse")
	if b.visual.position.distance_to(werte.vp) > .001: fe.append("Modell verrutscht")
	for k: String in ["gut", "_kup", "_kette"]: if werte.has(k) and absf(float(b.motor.get(k)) - float(werte[k])) > .001: fe.append("Motor %s %.2f statt %.2f" % [k, b.motor.get(k), werte[k]])
	if b.verschleiss and b.verschleiss.sperre: fe.append("sperre")
	if b.get("lenk_mal") != null and b.lenk_mal != 1.0: fe.append("Lenkung")
	if unfall > 0: fe.append("%d Unfaelle gemeldet" % unfall)
	if int(g.state.stats.get("crashes", 0)) != 0: fe.append("Unfall gezaehlt")
	if absf(o.y - (w.sys.ground as Node).ground_y(o.x, o.z)) > .12 and not liegt: fe.append("Hoehe %.2f" % o.y)
	if not f.is_physics_processing() or not f.is_processing_unhandled_input(): fe.append("zufuss steht still")
	if zu_fuss:
		if f.zustand != f.Z.LAUFEN: fe.append("Zustand %d" % f.zustand)
		elif not f._frei(f.global_position): fe.append("steckt")
		else:
			var p := f.global_position; f.fern = {weg = Vector2(0, 1)}; await warte(1.0); f.fern = {}; if f.global_position.distance_to(p) < .7: fe.append("laeuft nur %.2f m" % f.global_position.distance_to(p))
	elif not liegt:
		if f.zustand != f.Z.FAHREN or b.geparkt or b.freeze or b.st.crashed: fe.append("Moped geparkt %s fest %s gestuerzt %s" % [b.geparkt, b.freeze, b.st.crashed])
		elif not b.crash._platz_frei(b, b.global_position, b.global_rotation.y): fe.append("Moped steckt")
		elif b.global_basis.y.y < .97: fe.append("schief %.2f" % b.global_basis.y.y)
		else:
			b.drive = {gas = .8}; await warte(2.5); b.drive = {}
			if b.st.speed < 3.0 or b.st.crashed: fe.append("faehrt nicht (%.1f m/s)" % b.st.speed)
	ok(was, fe.is_empty(), ", ".join(fe)); unfall = 0; g.state.stats.crashes = 0
func _nur(n: String) -> bool: return not a.has("nur") or n in str(a.nur).split(",")
func _lauf() -> void:
	root.get_node("Events").crash.connect(func(_i: float, _p: Vector3) -> void: unfall += 1); root.get_node("Events").toast.connect(func(t: String, x: String, _k: String) -> void: toasts.append(t + ": " + x))
	for k: String in ["gut", "_kup", "_kette"]: if b.motor.get(k) != null: werte[k] = b.motor.get(k)
	werte.vp = b.visual.position
	if _nur("koerper"): await _koerper()
	if _nur("wand"): await _wand()
	if _nur("fuss"): await _fuss_()
	if _nur("doppelt"): await _doppelt()
	if _nur("umwerfen"): await _umwerfen_()
	if _nur("lang"): await _lang()
	if _nur("sonst"): await _sonst()
	if _nur("mit"): await _mit()
	if _nur("rest"): await _rest()
func eins(id: String, ort: Vector3, v := 0.0, sek := -1.0, vor := Callable(), gier := 0.0) -> void:
	await hin(ort, gier); if v > 0.0: await tempo(v)
	if vor.is_valid(): await vor.call()
	_merke(); befehl(id); var s: float = SEK.get(id, 10.0) if sek < 0.0 else sek; await warte(s, _spur); adm.aus(id, 0); await warte(4.5, _spur)
## Bleibt etwas im Speicher liegen? Jede Wirkung achtmal, danach muessen es so viele Dinge sein wie nach dem zweiten Mal
func _rest() -> void:
	print("NICHTS BLEIBT IM SPEICHER"); var z: Array[int] = []; var m: Array[int] = []
	for i in 8:
		await hin(Vector3.ZERO)
		for q: String in ["rakete", "ballon", "kaefig"]: befehl(q); await warte(3.0); adm.aus(q, 0); await warte(3.0)
		for q: String in ["winzig", "riesig", "dickkopf", "turbo", "mond", "verkehrt"]: befehl(q); await warte(.3); adm.aus(q, 0)
		await warte(2.0); z.append(int(Performance.get_monitor(Performance.OBJECT_COUNT))); m.append(int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1024.0))
	print("   Dinge ", z, " · KB ", m); ok("keine Dinge uebrig", z[7] - z[1] < 12, str(z[7] - z[1])); ok("Speicher waechst nicht", m[7] - m[1] < 600, "%d KB" % (m[7] - m[1]))
func _koerper() -> void:
	print("AUF DEM MOPED")
	for v: float in [0.0, 12.0, 24.0]:
		await eins("rakete", Vector3.ZERO, v); print("   rakete %2.0f m/s: Hoehe %.1f m, groesster Schritt je Takt %.2f m" % [v, hoechst, sprung]); ok("Rakete hoch genug", hoechst > 22.0 and hoechst < 27.0, "%.1f" % hoechst); ok("Rakete weich", sprung < .55, "%.2f" % sprung); await normal("Rakete %d" % v)
		await eins("ballon", Vector3.ZERO, v); print("   ballon %2.0f m/s: Hoehe %.1f m, Schritt %.2f m" % [v, hoechst, sprung]); ok("Ballon Hoehe", hoechst > 3.6 and hoechst < 4.8, "%.1f" % hoechst); await normal("Ballon %d" % v)
		await eins("kaefig", Vector3.ZERO, v); print("   kaefig %2.0f m/s: Schritt %.2f m" % [v, sprung]); ok("Kaefig bleibt unten", hoechst < .15, "%.2f" % hoechst); await normal("Kaefig %d" % v)
	await hin(Vector3.ZERO); befehl("kaefig"); await warte(2.0); var p := b.global_position; b.drive = {gas = 1.0}; await warte(4.0); ok("im Kaefig kommt er nicht weg", b.global_position.distance_to(p) < .1); b.drive = {}; adm.aus("kaefig", 0); await warte(3.0); await normal("nach dem Kaefig")
	await hin(Vector3.ZERO); befehl("ballon"); await warte(4.0); p = b.global_position; Input.action_press("gas"); await warte(4.0); Input.action_release("gas"); var weg := b.global_position.distance_to(p); ok("Ballon laesst sich steuern", weg > 6.0 and weg < 16.0, "%.1f m" % weg); adm.aus("ballon", 0); await warte(4.5); await normal("Ballon gelenkt")
	for q: String in ["rakete", "ballon", "kaefig"]: await eins(q, Vector3.ZERO, 10.0, -1.0, func() -> void: b._dw += b.global_basis.x * 4.5; await warte(.3)); await normal(q + " im Wheelie")
func _wand() -> void:
	print("NEBEN DER HAUSWAND, UNTER DER BRUECKE")
	for q: String in ["rakete", "ballon", "kaefig"]:
		for ort: Vector3 in [Vector3(300, 0, -29.3), Vector3(287.2, 0, -33), Vector3(200, 0, 0)]:
			await eins(q, ort, 9.0 if ort.x == 300.0 else 0.0, -1.0, Callable(), PI * .5 if ort.x == 300.0 else 0.0); print("   %s bei %s: Hoehe %.1f, steht bei %s" % [q, ort, hoechst, b.global_position.snappedf(.1)]); await normal("%s bei %s" % [q, ort])
	await hin(Vector3(300, 0, -22)); befehl("ballon"); await warte(3.0); Input.action_press("gas"); await warte(9.0); Input.action_release("gas"); ok("Ballon fliegt nicht ins Haus", b.global_position.z > -29.5, str(b.global_position)); adm.aus("ballon", 0); await warte(4.5); ok("landet frei am Haus", b.crash._platz_frei(b, b.global_position, b.global_rotation.y), str(b.global_position)); await hin(Vector3.ZERO); await normal("Ballon am Haus")
	await hin(Vector3.ZERO); befehl("rakete"); await warte(5.0); auto.position = Vector3(0, 0, 0); auto.force_update_transform(); await warte(13.0); ok("Auto auf dem Landeplatz", b.global_position.length() > 1.0, str(b.global_position)); adm.aus("rakete", 0); await warte(1.0); await normal("neben dem Auto gelandet"); auto.position = Vector3(0, -50, 0)
func _fuss_() -> void:
	print("ZU FUSS")
	for q: String in ["rakete", "ballon", "kaefig"]:
		await hin(Vector3.ZERO); await runter(); _merke(); f.fern = {weg = Vector2(0, -1), rennen = true}; await warte(1.0); befehl(q); f.fern = {}; await warte(SEK[q], _spur); adm.aus(q, 0); await warte(4.5, _spur); print("   %s: Hoehe %.1f, Schritt %.2f, Moped steht noch bei %s" % [q, hoechst, sprung, b.global_position.snappedf(.1)]); await normal(q + " zu Fuss", true)
	await hin(Vector3.ZERO); await runter(); befehl("umwerfen"); await warte(.3); ok("stolpert", f.zustand == f.Z.GESTUERZT); await warte(5.0); await normal("umwerfen zu Fuss", true)
	await hin(Vector3.ZERO); f.absteigen(); await warte(.4); befehl("ballon"); await warte(6.0); adm.aus("ballon", 0); await warte(4.5); await normal("Ballon beim Absteigen", f.zustand != f.Z.FAHREN)
func _doppelt() -> void:
	print("DOPPELT UND ABGEBROCHEN")
	var arten := ["rakete", "ballon", "kaefig"]
	for x: String in arten:
		for y: String in arten:
			for t: float in [.4, 2.5, 6.0]:
				await hin(Vector3.ZERO); await tempo(8.0); befehl(x); await warte(t); adm.aus(x, 0); befehl(y); await warte(3.0)
				if y == "kaefig": await warte(3.0); ok("%s dann %s: eingesperrt" % [x, y], adm._ph == "steht", adm._ph)
				adm.aus(y, 0); await warte(8.0); await normal("%s nach %.1f s %s" % [x, t, y])
	for x: String in arten:
		for t: float in [.2, 1.2, 3.0, 5.0]: await hin(Vector3.ZERO); befehl(x); await warte(t); adm.alles_aus(); ok("alles aus wirkt sofort", b.global_position.y < .1 and not b.geparkt, str(b.global_position)); await warte(.5); await normal("%s nach %.1f s alles aus" % [x, t])
	await hin(Vector3.ZERO); befehl("ballon"); befehl("kaefig", 1); await warte(5.0); adm.aus("kaefig", 1); await warte(3.0); ok("alter Ballon kommt nicht wieder", not adm._griff and b.global_position.y < .1); adm.aus("ballon", 0); await warte(2.0); await normal("Ballon fuer alle, Kaefig fuer mich")
	await hin(Vector3.ZERO); befehl("rakete"); await warte(3.0); b.teleport(Vector3(50, 0, 50), 0.0); await warte(1.0); ok("jemand versetzt ihn: Griff laesst los", b.global_position.distance_to(Vector3(50, 0, 50)) < 1.0 and not adm._griff, str(b.global_position)); adm.aus("rakete", 0); await warte(2.0); await normal("versetzt im Flug")
	await hin(Vector3.ZERO); await tempo(9.0); b._w += b.global_basis.z * 3.0; b.crash.fall(b, 3.0, "rutscher"); await warte(.8); unfall = 0; g.state.stats.crashes = 0; befehl("rakete"); await warte(14.0); adm.aus("rakete", 0); await warte(4.0); await normal("Rakete mitten im Sturz", f.zustand != f.Z.FAHREN)
	await hin(Vector3.ZERO); b.set_input_enabled(false); toasts.clear(); befehl("rakete"); await warte(2.0); ok("Zwischenszene: nichts passiert", b.global_position.y < .1 and not adm._griff and toasts.size() == 1, str(toasts)); adm.aus("rakete", 0); b.set_input_enabled(true); await warte(1.0); await normal("Zwischenszene")
func _umwerfen_() -> void:
	print("UMWERFEN")
	for v: float in [0.0, 8.0, 18.0]:
		await hin(Vector3.ZERO); if v > 0.0: await tempo(v)
		befehl("umwerfen"); await warte(.2); ok("faellt bei %.0f m/s" % v, b.st.crashed); await warte(9.0); ok("steht wieder auf (%.0f)" % v, f.zustand == f.Z.LAUFEN, str(f.zustand)); ok("Moped liegt", b.global_basis.y.y < .6 or f.moped_liegt); var z: Dictionary = g.config().get("pannen", {}); ok("kein Schaden", (z.get("liste", []) as Array).is_empty() and float((z.get("spur", {}) as Dictionary).get("kratzer", 0.0)) == 0.0, str(z.get("spur"))); await normal("umwerfen %.0f" % v, false, true)
		f.aufsteigen(); await warte(9.0); print("   %.0f m/s: danach Zustand %d" % [v, f.zustand])
	await hin(Vector3.ZERO); befehl("rakete"); await warte(4.0); befehl("umwerfen"); await warte(9.5); ok("erst landen, dann umfallen", b.st.crashed or f.zustand == f.Z.GESTUERZT, "y %.1f" % b.global_position.y); adm.aus("rakete", 0); await warte(5.0); unfall = 0
func _lang() -> void:
	print("GROESSE, KOPF, TURBO, MOND, VERKEHRT")
	for q: String in ["winzig", "riesig", "dickkopf"]:
		await hin(Vector3.ZERO); befehl(q); await warte(2.5); var k: float = b.visual.scale.x; var h: float = b.rider.skel.get_bone_pose_scale(b.rider.bi.head).x; print("   %s: Moped %.2f, Kopf %.2f" % [q, k, h]); ok(q, absf(k - {winzig = .45, riesig = 1.8, dickkopf = 1.0}[q]) < .01 and absf(h - (1.95 if q == "dickkopf" else 1.0)) < .01)
		await runter(); ok(q + " zu Fuss", absf(_fig().scale.x - k) < .01 and absf(b.visual.scale.x - k) < .01, "%.2f %.2f" % [_fig().scale.x, b.rider.scale.x]); adm.aus(q, 0); await warte(2.0); await normal(q + " zu Fuss vorbei", true)
	var hopp := {}
	for m: String in ["", "mond"]:
		await hin(Vector3.ZERO); await tempo(12.0); if m != "": befehl(m)
		b._dv += Vector3.UP * 3.0; _merke(); var t := 0; var x := b.global_position; for i in 600: netz_takt(); await physics_frame; _spur(); t += 1; if i > 10 and (b.wr.contact or b.wf.contact): break
		hopp[m] = [hoechst, t / 60.0, x.distance_to(b.global_position)]; await warte(1.5); ok("Landung " + m, not b.st.crashed)
		if m != "": adm.aus(m, 0)
	print("   Sprung normal %.1f m hoch, %.1f s, %.0f m weit · Mond %.1f m, %.1f s, %.0f m" % (hopp[""] + hopp.mond)); ok("Mond springt hoeher", hopp.mond[0] > hopp[""][0] * 2.5); await warte(1.0); await normal("Mond")
	var ti := {}
	for m: String in ["", "turbo"]:
		await hin(Vector3.ZERO); if m != "": befehl(m)
		b.drive = {gas = 1.0}; await warte(6.0); ti[m] = b.st.speed; ok("Vollgas ohne Sturz " + m, not b.st.crashed); b.drive = {}
	print("   nach 6 s Vollgas: normal %.0f km/h, Turbo %.0f km/h" % [ti[""] * 3.6, ti.turbo * 3.6]); ok("Turbo ist schneller", ti.turbo > ti[""] * 1.08); adm.aus("turbo", 0); await warte(.2); await hin(Vector3.ZERO); await normal("Turbo")
	if b.get("lenk_mal") == null: print("   verkehrt: Stelle in bike.gd fehlt noch"); return
	var kurs := {}
	for m: String in ["", "verkehrt"]:
		await hin(Vector3.ZERO); await tempo(9.0); if m != "": befehl(m)
		await warte(.1); Input.action_press("rechts"); await warte(1.5); Input.action_release("rechts"); kurs[m] = b.global_rotation.y
	print("   rechts gedrueckt: Kurs %.2f, verkehrt %.2f" % [kurs[""], kurs.verkehrt]); ok("verkehrt lenkt andersherum", kurs[""] * kurs.verkehrt < 0.0); adm.aus("verkehrt", 0); await hin(Vector3.ZERO); await normal("verkehrt")
	await hin(Vector3.ZERO); await runter(); var ka := Camera3D.new(); w.add_child(ka); ka.global_position = Vector3(0, 2, 8); ka.make_current(); befehl("verkehrt"); await warte(.1); var g0: Vector3 = f.global_position; Input.action_press("rechts"); await warte(1.0); Input.action_release("rechts"); var weg_: Vector3 = f.global_position - g0; adm.aus("verkehrt", 0); await warte(.5); g0 = f.global_position; Input.action_press("rechts"); await warte(1.0); Input.action_release("rechts"); ok("verkehrt zu Fuss", weg_.x < -.5 and f.global_position.x - g0.x > .5, "%.1f m und %.1f m" % [weg_.x, f.global_position.x - g0.x]); ka.free(); await normal("verkehrt zu Fuss", true)
func _sonst() -> void:
	print("VOLLTANK, GELD, STERNE, HERHOLEN")
	await hin(Vector3.ZERO); if b.tank: b.tank.inhalt = .05
	befehl("volltank"); ok("Tank voll", b.tank == null or b.tank.inhalt > .99); await normal("volltank")
	for n: int in [50, 200, 1000]: var m0 := int(g.state.money); befehl("geld", 0, {wert = n}); ok("Geld %d" % n, int(g.state.money) - m0 == n, str(int(g.state.money) - m0))
	var m1 := int(g.state.money); befehl("geld", 0, {wert = 999999}); befehl("geld", 0, {wert = -50}); befehl("geld", 0, {wert = null}); ok("falsche Betraege tun nichts", int(g.state.money) == m1)
	befehl("sterne", 0, {wert = "voll"}); befehl("sterne", 0, {wert = "weg"}); await warte(.2)
	await hin(Vector3.ZERO); befehl("hierher", 0, {bei = Vector3(300, 0, -28)}); await warte(.5); ok("hergeholt", b.global_position.distance_to(Vector3(300, 0, -28)) < 8.0, str(b.global_position)); await normal("hergeholt")
	await hin(Vector3.ZERO); await runter(); befehl("hierher", 0, {bei = Vector3(300, 0, -28)}); await warte(1.0); ok("zu Fuss hergeholt, Moped auch", f.global_position.distance_to(Vector3(300, 0, -28)) < 8.0 and b.global_position.distance_to(f.global_position) < 9.0, "%s %s" % [f.global_position, b.global_position]); await normal("hergeholt zu Fuss", true)
	await hin(Vector3.ZERO); befehl("hierher", 0, {bei = Vector3(300, 0, -28), von = 1}); await warte(.2); ok("der Admin holt sich nicht selbst", b.global_position.length() < 1.0)
	await hin(Vector3.ZERO); befehl("rakete"); await warte(3.0); befehl("hierher", 0, {bei = Vector3(300, 0, -28)}); await warte(1.0); ok("aus der Luft geholt", b.global_position.y < .1 and b.global_position.x > 280.0, str(b.global_position)); adm.aus("rakete", 0); await warte(1.0); await normal("aus der Luft geholt")
	await hin(Vector3.ZERO); befehl("rakete", 2); befehl("geld", 2, {wert = 1000}); befehl("turbo", 2); await warte(1.5); ok("fuer einen anderen: ich bleibe stehen", b.global_position.y < .1 and int(g.state.money) == m1 and b.motor.gut == werte.gut); adm.aus("rakete", 2); adm.aus("turbo", 2); await warte(.5)
func _such(n: String) -> Array: return adm.get_children().filter(func(x: Node) -> bool: return x.find_child(n, false, false) != null and not x.is_queued_for_deletion() and (x as Node3D).global_position.distance_to(mit.ort()) < 9.0)
func _mit() -> void:
	print("MITSPIELER SIEHT ES AM RICHTIGEN FAHRER"); netz_an(); await hin(Vector3.ZERO)
	for i in 40:
		await warte(.5)
		if is_instance_valid(mit.n) and mit.n.get("visual") != null and i > 3: break
	ok("Mitspieler steht da", is_instance_valid(mit.n) and mit.visible, str(mit.ort())); var s := {flamme = 0.0, schirm = 0.0, ballon = 0.0, kaefig = 0.0, hoch = 0.0}
	var se := func() -> void:
		if not _such("rakete0").is_empty(): s.flamme += 1.0 / 60.0
		if not _such("tuch").is_empty(): s.schirm += 1.0 / 60.0
		if not _such("gesicht").is_empty(): s.ballon += 1.0 / 60.0
		if adm._schau.has(2) and adm._schau[2].kz == 2: s.kaefig += 1.0 / 60.0
		s.hoch = maxf(s.hoch, mit.ort().y)
	befehl("rakete"); await warte(14.0, se); adm.aus("rakete", 0); await warte(4.0, se); print("   Rakete: %.1f s Raketen, %.1f s Schirm, %.1f m hoch" % [s.flamme, s.schirm, s.hoch]); ok("Rakete beim anderen", s.flamme > 1.5 and s.schirm > 4.0 and s.hoch > 20.0); await normal("danach")
	await hin(Vector3.ZERO); befehl("ballon"); await warte(8.0, se); ok("Ballon beim anderen", s.ballon > 5.0, "%.1f s" % s.ballon); mit_neu(); s.ballon = 0.0; await warte(9.0, se); ok("wer spaeter kommt, hat auch den Ballon", s.ballon > 3.0, "%.1f s, Modell %s" % [s.ballon, is_instance_valid(mit.n)]); adm.aus("ballon", 0); var le := [9.0]; await warte(5.0, func() -> void: if adm._schau.has(2) and adm._schau[2].ball > .9: le[0] = mit.ort().y); ok("Ballon bleibt beim anderen bis zum Boden", le[0] < .6, "zuletzt %.2f m hoch" % le[0]); await normal("Ballon beim anderen vorbei")
	await hin(Vector3.ZERO); befehl("kaefig"); await warte(8.0, se); ok("Kaefig beim anderen", s.kaefig > 5.0, "%.1f s" % s.kaefig); adm.aus("kaefig", 0); await warte(4.0, se); await normal("Kaefig beim anderen vorbei")
	await hin(Vector3.ZERO); befehl("winzig"); befehl("dickkopf", 2); await warte(2.5); var r: Node3D = mit.n.rider; ok("winzig und Dickkopf beim anderen", absf(mit.n.visual.scale.x - .45) < .01 and absf(r.skel.get_bone_pose_scale(r.bi.head).x - 1.95) < .01 and absf(b.rider.skel.get_bone_pose_scale(b.rider.bi.head).x - 1.0) < .01); mit_neu(); await warte(6.0); ok("auch am neuen Modell", is_instance_valid(mit.n) and absf(mit.n.visual.scale.x - .45) < .01); adm.aus("winzig", 0); adm.aus("dickkopf", 2); await warte(2.0); ok("beim anderen wieder normal", absf(mit.n.visual.scale.x - 1.0) < .002 and absf(mit.n.rider.skel.get_bone_pose_scale(mit.n.rider.bi.head).x - 1.0) < .002); await normal("Groessen vorbei")
	await hin(Vector3.ZERO); await runter(); s.merge({flamme = 0.0, schirm = 0.0, ballon = 0.0, kaefig = 0.0, hoch = 0.0}, true); befehl("rakete"); await warte(14.0, se); adm.aus("rakete", 0); await warte(4.0, se); print("   zu Fuss: %.1f s Raketen, %.1f s Schirm, %.1f m hoch" % [s.flamme, s.schirm, s.hoch]); ok("Rakete zu Fuss beim anderen", s.flamme > 1.5 and s.schirm > 4.0 and s.hoch > 20.0); befehl("ballon"); await warte(6.0, se); ok("Ballon zu Fuss beim anderen", s.ballon > 3.0, "%.1f" % s.ballon); adm.aus("ballon", 0); await warte(5.0); await normal("zu Fuss beim anderen", true)
	befehl("riesig", 2); befehl("ballon", 2); await warte(2.0); mit.queue_free(); netz.players = {1: {}}; await warte(.5); ok("er geht: nichts bleibt haengen", adm.get_child_count() == 0 and not adm._schau.has(2)); mit = null; adm.alles_aus(); await warte(.3); await normal("alles aus", true)
