extends SceneTree
## HINTEN MITFAHREN (net/sozius.gd, bike/sozius_*.gd) auf der kleinen Buehne, mit einer Attrappe statt des Netzes.
##   godot --headless --fixed-fps 60 --path . --script res://dev/test_sozius.gd -- [--teil=platz,wirt,gast,sturz,faelle] [--moped=s51]
##   Skizze: ... -- --teil=wirt|gast --skizze=/ordner [--kam=links|seite|vorn34|heck34|nah] [--moped=...], danach tools/skizze.sh /ordner bild.jpg 6
const Buehne := preload("res://dev/kamera_buehne.gd")
const Skizze := preload("res://dev/skizze.gd")
class Modus extends RefCounted: var art := "frei"
class Umzug extends RefCounted: var laeuft := false
class Rennt extends Node:
	func laeuft(nr := 0) -> bool: return nr == 2
class Netz extends Node:
	signal player_joined(nr: int); signal player_left(nr: int); signal wieder(nr: int)
	var online := true; var gastgeber := true; var ich := 1; var players := {}; var arten := {}; var _pid := {}; var umzug := Umzug.new(); var modus := Modus.new(); var post: Array = []
	func an_alle(d: Dictionary, _sicher := true, _ausser := 0) -> void: post.append(bytes_to_var(var_to_bytes(d)))
	func _an(_pid_: int, d: Dictionary, _sicher := true) -> void: post.append(bytes_to_var(var_to_bytes(d)))
	func letzte() -> Dictionary: return post[-1] if post.size() else {}
class Welt extends Node3D:
	var sys := {}
var g: Node; var w: Node3D; var bike: Node3D; var f: Node3D; var so: Node; var net: Netz; var fr: Node3D; var rig: Node; var fails := 0; var checks := 0; var a := {}; var id := "s51"; var meld: Array[String] = []; var ms := 1000.0; var _sk: RefCounted; var Pa: GDScript; var fst: RefCounted; var pumpe := true; var fnr := 0; var fuss2 := {}
func _initialize() -> void: _run.call_deferred()
func ok(n: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	print("   %s %s  %s" % ["gut   " if gut else "FEHLER", n, info])
func _run() -> void:
	await process_frame
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	id = str(a.get("moped", "s51")); g = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; load("res://scripts/core/input_setup.gd").setup(); Pa = load("res://scripts/net/paket.gd")
	root.get_node("Events").toast.connect(func(x: String, y: String, _c: String) -> void: meld.append(x + ": " + y)); if a.has("skizze"): _sk = Skizze.new(str(a.skizze))
	w = Welt.new(); root.add_child(w); var bu := Buehne.new(); w.add_child(bu); bu.baue(false); w.sys = bu.sys; g.world = w
	var teile := str(a.get("teil", "platz,wirt,gast,sturz,faelle")).split(","); var t0 := Time.get_ticks_msec()
	if "platz" in teile: await t_platz()
	for t: String in teile: if t != "platz": print("== ", t); await call("t_" + t)
	print("\n%d Pruefungen, %d Fehler, %.0f s" % [checks, fails, (Time.get_ticks_msec() - t0) * .001]); quit(mini(fails, 100))
func cfg_von(b: String) -> Dictionary:
	var c: Dictionary = g.stock_config(b); if b == "eride": c.parts.fussrasten = "er_fus_sozius"
	return c
## Frische Runde: ich (1) und ein Freund (2). ort = wo mein Moped steht, frei = wo seins steht
func runde(meins := "s51", seins := "s51", seitlich := 3.0) -> void:
	for n: Variant in [so, rig, f, bike, fr, net]: if is_instance_valid(n): (n as Node).queue_free()
	g.fuss = null; await process_frame; await process_frame
	meld.clear(); g.state.bikes[meins] = cfg_von(meins); g.state.current = meins; net = Netz.new(); net.add_to_group("net"); root.add_child(net); bike = load("res://scripts/bike/bike.gd").new(); w.add_child(bike); g.player = bike; bike.setup(cfg_von(meins)); f = load("res://scripts/bike/zufuss.gd").new(); w.add_child(f); f.verbinde(bike)
	rig = load("res://scripts/camera/camera_rig.gd").new(); w.add_child(rig); rig.follow(bike); var x := Buehne.ort("wheelie"); bike.teleport(Vector3(x, .02, 20), 0.0)
	fr = load("res://scripts/net/mitfahrer.gd").new(); fr.auch_ohne_bild = true; root.add_child(fr); fr.setup(2, "Freund", Color.RED, cfg_von(seins)); net.players = {1: {name = "Ich", knoten = null, cfg = cfg_von(meins)}, 2: {name = "Freund", knoten = fr, cfg = cfg_von(seins)}}
	fst = load("res://scripts/bike/bike_state.gd").new(); fst.transform = Transform3D(Basis(), Vector3(x + seitlich, 0.0, 20)); fst.contact_f = true; fst.contact_r = true; fst.engine_on = true
	so = load("res://scripts/net/sozius.gd").new(); root.add_child(so); fuss2 = {}
	for i in 1500: await takt(1); if is_instance_valid(fr.n) and is_instance_valid(fr.n.rider) and fr.n.rider.get("skel") != null and i > 60: break
	ok("Freund ist da", is_instance_valid(fr.n) and fr.n.rider.skel != null)
## Ein Takt: der Freund schickt sein Moped (30 mal je Sekunde) und, wenn er laeuft, seine Fuesse
func takt(n: int) -> void:
	for i in n:
		ms += 1000.0 / 60.0; fr.probe_ms = ms; fnr += 1
		if pumpe and fnr % 2 == 0: fr.paket(Pa.entpacke(Pa.packe(fst, {}, int(ms))), ms)
		if not fuss2.is_empty() and fnr % 6 == 0: fuss2.s = fnr; load("res://scripts/net/mitfuss.gd").an_spieler(net.players[2], load("res://scripts/net/mitfuss.gd").sauber(bytes_to_var(var_to_bytes(fuss2)), 2))
		await physics_frame; await process_frame; if _sk: _foto()
func bis(n: int, c: Callable) -> bool:
	for i in n: await takt(1); if c.call(): return true
	return false
## Der Freund faehrt: v m/s geradeaus oder im Kreis
func fahr_freund(sek: float, v: float, kurve := 0.0) -> void:
	for i in int(sek * 60): 
		var t: Transform3D = fst.transform; var gi := t.basis.get_euler(EULER_ORDER_YXZ).y - kurve / 60.0; var q := Basis.from_euler(Vector3(0, gi, -atan(v * kurve / 9.81) if absf(kurve) > .01 else 0.0), EULER_ORDER_YXZ); fst.lean = atan(v * kurve / 9.81); fst.velocity = Basis(Vector3.UP, gi) * Vector3(0, 0, -v); fst.transform = Transform3D(q, t.origin + fst.velocity / 60.0); fst.speed = v; await takt(1)
var _bild_t := 0.0; var _bild_n := 0; var foto_an := false; var foto_dt := .15
func _foto() -> void:
	if not foto_an or _bild_n >= int(a.get("anzahl", "24")): return
	_bild_t -= 1.0 / 60.0; if _bild_t > 0.0: return
	_bild_t = foto_dt; _bild_n += 1; var m: Node3D = so.moped_von(so.fahrer_von(2) if so.sitze.has(2) else so.fahrer_von(1) if so.sitze.has(1) else foto_m); var x: Transform3D = m.get_global_transform_interpolated() if m.is_physics_interpolated_and_enabled() else m.global_transform; var fw := -x.basis.z; var b := Basis(Vector3.UP, atan2(-fw.x, -fw.z))
	var hin: Array = {links = [Vector3(-3.4, 1.1, .2), .8, 34.0], seite = [Vector3(3.4, 1.1, .2), .8, 34.0], vorn34 = [Vector3(-2.2, 1.5, -2.6), .85, 34.0], heck34 = [Vector3(-2.0, 1.6, 2.6), .85, 34.0], nah = [Vector3(-1.5, 1.35, -.6), 1.05, 40.0], heck = [Vector3(0, 1.5, 3.2), .9, 34.0]}[str(a.get("kam", "links"))]
	if str(a.get("kam", "")) == "spiel": var c: Camera3D = rig.cam; _sk.bild(self, c.global_position, c.global_position - c.global_basis.z * 4.0, c.fov); return
	_sk.bild(self, x.origin + b * (hin[0] as Vector3), x.origin + b * Vector3(0, hin[1], .25), hin[2])
var foto_m := 1

# ------------------------------------------------------------------ Darf man hier sitzen, und passen die Marken?
func t_platz() -> void:
	print("== platz"); var P: GDScript = load("res://scripts/bike/sozius_platz.gd")
	for b: String in g.catalog.bikes:
		var c: Dictionary = g.stock_config(b); ok("Serie " + b, P.geht(c) == ({eride = "rasten", rocks = "auto"}.get(b, "")), P.geht(c)); if b == "rocks": continue
		for p: Dictionary in g.catalog.parts: if str(p.get("slot", "")) == "sitzbank" and p.get("fits", []) is Array and b in p.get("fits", []): c = cfg_von(b); c.parts.sitzbank = p.id; var eins: bool = "ocker" in str(p.name) or "Höcker" in str(p.name) or "Einsitzer" in str(p.name) or str(p.id) in ["er_sit_kurz", "er_sit_dick", "ni_sit_race"]; if (P.geht(c) == "einsitz") != eins: ok("Sitzbank %s auf %s" % [p.id, b], false, P.geht(c))
		await runde(b, b); var m: Dictionary = P.marken(bike); ok("Marken " + b, not m.is_empty() and m.sitz.z - m.vorn.z >= .28 and m.fuss_l.y > .15 and m.fuss_l.x < 0.0 and m.fuss_r.x > 0.0, str(m))
# ------------------------------------------------------------------ Ich fahre, der Freund sitzt hinten
func t_wirt() -> void:
	await runde(id, "s51", 40.0); var M0: float = bike.M; var I0: Vector3 = bike.I; var c0: Vector3 = bike.com0; foto_an = true
	var p := bike.global_transform * Vector3(-.62, 0, .70); fuss2 = {t = "fuss", nr = 2, a = 1, x = p.x, y = p.y, z = p.z, g = -.5, v = 0.0, l = 0, u = 0, b = 0.0, j = 0, h = 0.0}; await takt(200); net.arten.sozius.call(2, {t = "sozius", a = "will", f = 1, s = -1})
	ok("Platz vergeben", so.fahrer_von(2) == 1 and so.hinter_mir() == 2, str(so.sitze)); ok("Liste geht an alle", net.letzte().get("l", []) == [[2, 1, 1, -1]], str(net.letzte())); fuss2 = {}; load("res://scripts/net/mitfuss.gd").an_spieler(net.players[2], load("res://scripts/net/mitfuss.gd").sauber({t = "fuss", s = fnr + 1, a = 0, mf = 1}, 2))
	var r: Node3D = fr.n.rider; var sprung := 0.0; var alt := Vector3.INF; var ko := 0.0
	for i in 110:
		await takt(1); var be: Vector3 = r.global_transform * (r.P[0] as Vector3); if alt != Vector3.INF and i > 2: sprung = maxf(sprung, be.distance_to(alt))
		if a.has("laut") and alt != Vector3.INF and be.distance_to(alt) > .03: print("     Bild %d: %.3f m, %s" % [i, be.distance_to(alt), bike.global_transform.affine_inverse() * be])
		alt = be; ko = maxf(ko, (r.global_transform * (r.P[r.bi.head] as Vector3)).y)
	ok("steigt ohne Sprung auf", sprung < .055, "groesster Schritt des Beckens %.3f m je Bild" % sprung); net.arten.sozius.call(2, {t = "sozius", a = "da"}); await takt(60); ok("faehrt mit", int(so.sitze.get(2, {p = 0}).p) == 2)
	ok("Gewicht", absf(bike.M - M0 - 65.0) < .1, "%.0f statt %.0f kg" % [bike.M, M0]); ok("Schwerpunkt hoeher und weiter hinten", bike.com0.y > c0.y and bike.com0.z > c0.z, "%s -> %s" % [c0, bike.com0]); ok("Traegheit groesser", bike.I.x > I0.x and bike.I.y > I0.y and bike.I.z > I0.z, "%s -> %s" % [I0, bike.I]); _haltung(r, bike.rider, bike)
	foto_dt = .5; bike.drive = {gas = 1.0}; await takt(240); ok("faehrt mit zwei Leuten los", bike._v.length() > 4.0 and not bike.st.crashed, "%.0f km/h" % (bike._v.length() * 3.6)); _haltung(r, bike.rider, bike)
	bike.drive = {gas = .6, lenk = 1.0}; await takt(80); _haltung(r, bike.rider, bike); bike.drive = {gas = .6, lenk = -1.0}; await takt(80); _haltung(r, bike.rider, bike)
	bike.drive = {bremse = .7}; await bis(600, func() -> bool: return bike._v.length() < .3); bike.drive = {}; await takt(40); ok("absteigen geht erst, wenn der hinten unten ist", f.geht_ab() == "Gerade nicht.", str(so.sitze)); ok("nachsehen allein wirft niemanden runter", int(so.sitze.get(2, {p = 0}).p) == 2); foto_dt = .15; f._ab_taste(); await takt(2); ok("er steigt ab", int(so.sitze.get(2, {p = 0}).p) == 3, str(so.sitze))
	await takt(100); var sf: Vector3 = r.global_position; ok("steht neben dem Moped", sf.distance_to(bike.global_position) < 1.6 and absf(sf.y - bike.global_position.y) < .15, "%.2f m" % sf.distance_to(bike.global_position)); fuss2 = {t = "fuss", nr = 2, a = 1, x = sf.x, y = sf.y, z = sf.z, g = r.global_rotation.y, v = 0.0, l = 0, u = 0, b = 0.0, j = 0, h = 0.0}
	await takt(60); ok("Platz wieder frei, Gewicht wie vorher", so.sitze.is_empty() and absf(bike.M - M0) < .01 and bike.I.distance_to(I0) < .001 and bike.com0.distance_to(c0) < .0001, "%.1f kg" % bike.M); ok("laeuft wieder selbst", r.get("gang") == fr.fuss.gang and r.global_position.distance_to(sf) < .4); ok("und danach von selbst auch ich", f.zustand != f.Z.FAHREN, f.geht_ab()); foto_an = false
## Sitzt er gut? Haende am Fahrer oder Halter, Fuesse auf den Rasten, Koepfe getrennt, Brust nicht im Ruecken
func _haltung(r: Node3D, fa: Node3D, m: Node3D) -> void:
	var P: Dictionary = load("res://scripts/bike/sozius_platz.gd").marken(m); var inv: Transform3D = so._h[2 if fa == bike.rider else 1].auf_ab.lage_m.affine_inverse()          # process_frame kommt vor _process: alle Werte stammen aus dem Bild davor
	var x := inv * r.global_transform; var fu := 0.0; for s: String in ["l", "r"]: var i: int = r.bi["foot_" + s]; var ba: Vector3 = r.rh[r.bi["ball_" + s]]; ba.y = r.rh[i].y - r._sohle; fu = maxf(fu, (x * ((r.P[i] as Vector3) + (r.R[i] as Quaternion) * (ba - (r.rh[i] as Vector3)))).distance_to(P["fuss_" + s]))
	var k: Vector3 = x * ((r.P[r.bi.head] as Vector3) + (r.R[r.bi.head] as Quaternion) * Vector3(0, .09, -.02)); var kf: Vector3 = (fa.P[fa.bi.head] as Vector3) + (fa.R[fa.bi.head] as Quaternion) * Vector3(0, .09, -.02); var br: Vector3 = x * ((r.P[r.bi.spine_03] as Vector3) + (r.R[r.bi.spine_03] as Quaternion) * Vector3(0, .02, -.13)); var ru: Vector3 = (fa.P[fa.bi.spine_03] as Vector3) + (fa.R[fa.bi.spine_03] as Quaternion) * Vector3(0, .02, .125)
	var ha := 0.0; var ba2: Vector3 = (fa.P[fa.bi.spine_01] as Vector3) + (fa.R[fa.bi.spine_01] as Quaternion) * Vector3(0, .055, -.168); for s: String in ["l", "r"]: ha = maxf(ha, (x * (r.P[r.bi["hand_" + s]] as Vector3)).distance_to(ba2))
	ok("Haltung", fu < .06 and k.distance_to(kf) > .27 and br.z - ru.z > -.03 and ha < .24, "Fuss %.0f mm neben der Raste, Koepfe %.0f mm, Brust %.0f mm vom Ruecken, Haende %.0f mm vom Bauch" % [fu * 1000, k.distance_to(kf) * 1000, (br.z - ru.z) * 1000, ha * 1000])

# ------------------------------------------------------------------ Der Freund faehrt, ich sitze hinten
func t_gast() -> void:
	foto_m = 2; await runde("s51", id, 3.0); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN); await takt(30); foto_an = true
	so.will(2); ok("geht hin", so._ziel == 2, str(meld)); var auf := await bis(400, func() -> bool: return so.sitze.has(1)); await takt(2); ok("darf aufsteigen", auf and f.sitzt_hinten(), str([so.sitze, f.zustand, f.global_position, meld])); if not auf: return
	var r: Node3D = bike.rider; var alt: Vector3 = r.global_transform * (r.P[0] as Vector3); var sprung := 0.0; await takt(2)
	for i in 120:
		await takt(1); var be: Vector3 = r.global_transform * (r.P[0] as Vector3); if i > 0: sprung = maxf(sprung, be.distance_to(alt))
		if a.has("laut") and be.distance_to(alt) > .03: print("     Bild %d: %.3f m, %s" % [i, be.distance_to(alt), fr.n.global_transform.affine_inverse() * be])
		alt = be
	ok("steigt ohne Sprung auf", sprung < .06, "%.3f m je Bild" % sprung); ok("sitzt", int(so.sitze.get(1, {p = 0}).p) == 2 and Game_().faehrt_mit(), str(so.sitze)); ok("Kamera am Moped des Freundes", rig.bike == fr.n and rig.gast == r); _haltung(r, fr.n.rider, fr.n); foto_dt = .4
	await fahr_freund(1.5, 6.0); await fahr_freund(2.0, 12.0); var x: Transform3D = fr.st.transform; if a.has("laut"): print("     interp ", fr.n.is_physics_interpolated_and_enabled(), " r ", r.global_transform.origin, " n ", x.origin, " ni ", fr.n.get_global_transform_interpolated().origin, " h ", so._h[1].auf_ab.lage_m.origin)
	ok("bleibt genau auf dem Moped", r.global_transform.origin.distance_to(x.origin) < .001, "%.4f m" % r.global_transform.origin.distance_to(x.origin)); ok("mein Ort faehrt mit", f.global_position.distance_to(x.origin) < 1.5 and f.st.speed > 8.0, "%.1f m, %.1f m/s" % [f.global_position.distance_to(x.origin), f.st.speed]); _haltung(r, fr.n.rider, fr.n)
	await fahr_freund(2.0, 10.0, .6); _haltung(r, fr.n.rider, fr.n); await fahr_freund(2.0, 10.0, -.6); _haltung(r, fr.n.rider, fr.n); so.taste(); ok("in Fahrt: klopfen statt springen", so.sitze.has(1) and int(so.sitze[1].p) == 2 and net.post.any(func(d: Dictionary) -> bool: return d.get("w", "") == "klopft"))
	rig.waehle("helm"); await takt(20); var ks: Vector3 = r.global_transform * (r.P[r.bi.head] as Vector3); ok("mit eigenen Augen", rig.cam.global_position.distance_to(ks) < .30, "%.2f m vom Kopf" % rig.cam.global_position.distance_to(ks)); rig.waehle("verfolger"); await takt(10); ok("mein Moped steht noch da", bike.geparkt and bike.global_position.distance_to(Vector3(Buehne.ort("wheelie"), 0, 20)) < .3)
	await fahr_freund(.5, 0.0); await takt(20); foto_dt = .15; so.taste(); ok("steigt ab", int(so.sitze.get(1, {p = 0}).p) == 3, str(so.sitze)); var unten := await bis(130, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("steht wieder", unten and f.global_position.distance_to(fr.n.global_position) < 1.7, "%.2f m" % f.global_position.distance_to(fr.n.global_position))
	alt = r.global_transform * (r.P[0] as Vector3); sprung = 0.0
	for i in 40:
		await takt(1); var be: Vector3 = r.global_transform * (r.P[0] as Vector3); if a.has("laut") and be.distance_to(alt) > .03: print("     unten %d: %.3f m  %s %s top %s gang %s" % [i, be.distance_to(alt), be, r.global_transform.origin, r.top_level, r.gang])
		sprung = maxf(sprung, be.distance_to(alt)); alt = be
	ok("ohne Sprung auf den Fuessen", sprung < .05, "%.3f" % sprung); await takt(80); ok("Liste leer, Kamera wieder bei mir", so.sitze.is_empty() and rig.bike == bike and rig.gast == null); f.fern = {weg = Vector2(-1, 0)}; var p0 := f.global_position; await takt(60); f.fern = {}; ok("kann loslaufen", f.global_position.distance_to(p0) > .8, "%.2f m" % f.global_position.distance_to(p0)); foto_an = false
func Game_() -> Node: return g
# ------------------------------------------------------------------ Gemeinsam gestuerzt
func t_sturz() -> void:
	await runde("s51", "s51", 3.0); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN); so.will(2); await bis(400, func() -> bool: return so.sitze.has(1)); await takt(130); await fahr_freund(3.0, 11.0); foto_an = true; foto_dt = .12
	fst.crashed = true; fst.angular = Vector3(0, 0, 2.0); fst.velocity *= .7; for i in 60: fst.transform.origin += fst.velocity / 60.0; fst.velocity *= .96; await takt(1)
	ok("ich falle auch", f.zustand == f.Z.GESTUERZT and bike.rider.get("_puppe"), str(f.zustand)); ok("Platz ist frei", so.sitze.is_empty()); fst.velocity = Vector3.ZERO; var auf := await bis(900, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("stehe selbst wieder auf", auf, "nach dem Sturz %.1f m vom Moped des Freundes" % f.global_position.distance_to(fr.n.global_position)); ok("nicht ploetzlich auf meinem Moped", bike.geparkt)
	# umgekehrt: ich fahre und stuerze, der Freund fliegt mit
	await runde("s51", "s51", 40.0); var p := bike.global_transform * Vector3(-.62, 0, .70); fuss2 = {t = "fuss", nr = 2, a = 1, x = p.x, y = p.y, z = p.z, g = -.5, v = 0.0, l = 0, u = 0, b = 0.0, j = 0, h = 0.0}; await takt(200); net.arten.sozius.call(2, {t = "sozius", a = "will", f = 1, s = -1}); fuss2 = {}; load("res://scripts/net/mitfuss.gd").an_spieler(net.players[2], load("res://scripts/net/mitfuss.gd").sauber({t = "fuss", s = fnr + 1, a = 0, mf = 1}, 2)); await takt(130)
	foto_m = 1; bike.drive = {gas = 1.0}; await takt(300); bike.crash.fall(bike, 6.0, "lenker"); await takt(20); var r: Node3D = fr.n.rider; ok("der Freund fliegt mit", r.get("_puppe") == true and bike.rider.get("_puppe") == true and so.sitze.is_empty(), str(so.sitze)); await takt(60); var v := 0.0; for k: RigidBody3D in r.puppe_koerper(): v = maxf(v, k.linear_velocity.length()); ok("niemand wird weggesprengt", v < 16.0, "%.1f m/s" % v); ok("Gewicht wieder ohne Mitfahrer", bike._soz == 0.0); foto_an = false
# ------------------------------------------------------------------ Alles, was dazwischenkommen kann
func auf_den_platz() -> void:
	await runde("s51", "s51", 3.0); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN); so.will(2); await bis(400, func() -> bool: return so.sitze.has(1)); await takt(130); if not f.sitzt_hinten(): ok("sitzt hinten", false, str([so.sitze, meld]))
func t_faelle() -> void:
	await runde("s51", "s51", 3.0); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN)
	for q: Array in [["einsitz", func() -> void: net.players[2].cfg.parts.sitzbank = "sit_hoecker", "ein Sitz"], ["allein", func() -> void: net.players[2].cfg = cfg_von("s51"); net.arten.sozius.call(2, {a = "nimmt", v = 1}), "allein"], ["ladung", func() -> void: net.arten.sozius.call(2, {a = "nimmt", v = 2}), "Ladung"]]:
		q[1].call(); meld.clear(); so.will(2); ok("sagt, warum nicht: " + q[0], so._ziel == 0 and meld.any(func(m: String) -> bool: return q[2] in m), str(meld))
	net.arten.sozius.call(2, {a = "nimmt", v = 0}); net.modus.art = "rennen"; meld.clear(); so._nimm_wunsch(1, {a = "will", f = 2, s = -1}); ok("nicht im Spielmodus", so.sitze.is_empty() and str(meld).contains("Rennen"), str(meld)); net.modus.art = "frei"; await takt(40)
	await fahr_freund(.5, 5.0); so._rate.clear(); meld.clear(); so._nimm_wunsch(1, {a = "will", f = 2, s = -1}); ok("nicht waehrend er faehrt", so.sitze.is_empty(), str(meld)); fst.velocity = Vector3.ZERO; await takt(20)
	await auf_den_platz(); await fahr_freund(1.0, 9.0); net.players[2].fehlt = true; await fahr_freund(5.6, 0.0); ok("Leitung weg: ich steige ab", f.zustand == f.Z.LAUFEN and so.sitze.is_empty(), str(meld))
	await auf_den_platz(); await fahr_freund(1.0, 9.0); net.players.erase(2); net.player_left.emit(2); fr.queue_free(); fr = Node3D.new(); fr.set_script(null); pumpe = false; for i in 40: await physics_frame; await process_frame
	ok("Freund weg: ich stehe auf der Strasse", f.zustand == f.Z.LAUFEN and rig.bike == bike, str(meld)); pumpe = true
	await auf_den_platz(); await fahr_freund(1.0, 9.0); f.aufs_moped(); await takt(30); ok("zurueck aufs eigene Moped geht immer", f.zustand == f.Z.FAHREN and so.sitze.is_empty() and rig.bike == bike and bike.rider.get("gang") == null)
	await auf_den_platz(); fr._modell(); await takt(60); ok("Freund baut sein Moped um: ich sitze noch", so.sitze.has(1) and f.sitzt_hinten() and is_same(bike.rider.get("gang"), so._h[1])); net.online = false; await takt(5); ok("Runde zu Ende: ich stehe", f.zustand == f.Z.LAUFEN and so.sitze.is_empty())
	await auf_den_platz(); net.gastgeber = false; net.ich = 1; net.arten.sozius.call(1, {t = "sozius", n = 99999, l = [], zu = []}); await takt(20); ok("Gastgeber sagt Platz weg: ich stehe", f.zustand == f.Z.LAUFEN); for m: Variant in [{}, {l = 3}, {l = [[1, 1, 1, 1]]}, {l = [["x", 2, 1, 1]]}, {n = 1000000, l = [[1, 2, 9, 1]]}, {a = "sagt", w = 5}, {a = "nein"}]: net.arten.sozius.call(1, m)
	ok("Unsinn aus dem Netz aendert nichts", so.sitze.is_empty())
	so._alt = 200; so._nr = 3; net.gastgeber = true; so._schicke(); ok("neuer Gastgeber zaehlt beim alten weiter", int(net.letzte().n) == 201, str(net.letzte())); net.ich = 1
	# ich bin Gast Nummer 2, und die Runde endet fuer mich: danach gibt es meine Nummer nicht mehr
	await runde("s51", "s51", 3.0); net.players = {2: {name = "Ich", knoten = null, cfg = cfg_von("s51")}, 1: {name = "Freund", knoten = fr, cfg = cfg_von("s51")}}; net.ich = 2; net.gastgeber = false; f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN)
	net.arten.sozius.call(1, {t = "sozius", n = 5, l = [[2, 1, 1, -1]], zu = []}); await takt(140); net.arten.sozius.call(1, {t = "sozius", n = 6, l = [[2, 1, 2, -1]], zu = []}); await takt(20); ok("Gast 2 sitzt hinten", f.sitzt_hinten(), str(so.sitze)); pumpe = false; net.online = false; fr.queue_free(); net.players = {}; net.ich = 0; fr = Node3D.new()
	for i in 40: await physics_frame; await process_frame
	ok("Runde verlassen: ich stehe, Kamera bei mir", f.zustand == f.Z.LAUFEN and rig.bike == bike, str(f.zustand)); pumpe = true
	# der Fahrer wechselt auf etwas ohne zweiten Platz
	await auf_den_platz(); net.players[2].cfg = cfg_von("rocks"); fr._modell(); await takt(60); ok("Fahrer wechselt auf den Rocks: ich steige ab", f.zustand == f.Z.LAUFEN and so.sitze.is_empty(), str([f.zustand, so.sitze]))
	# an der Startlinie steigt keiner mehr auf
	await runde("s51", "s51", 3.0); f.absteigen(); await bis(200, func() -> bool: return f.zustand == f.Z.LAUFEN); var rn := Rennt.new(); rn.add_to_group("rennen"); root.add_child(rn); meld.clear(); so._nimm_wunsch(1, {a = "will", f = 2, s = -1}); ok("nicht beim Drag Race", so.sitze.is_empty() and str(meld).contains("Rennen"), str(meld)); rn.free()
	net.gastgeber = true; net.ich = 1
	for spaet: int in [8, 60]:          # die Liste ohne mich kommt an, bevor mein Bild den Sturz zeigt (oder ich sehe ihn nie): ich falle trotzdem mit
		await auf_den_platz(); await fahr_freund(1.5, 9.0); net.gastgeber = false; net.arten.sozius.call(1, {t = "sozius", n = 1000000 + spaet, l = [], zu = [], fi = [1.0]}); await takt(3); ok("bleibt noch sitzen", f.sitzt_hinten() and so.sitze.has(1), str(so.sitze))
		await takt(spaet - 3); fst.crashed = true; await takt(6); ok("faellt mit statt brav abzusteigen (Sturz %d Bilder spaeter)" % spaet, bike.rider.get("_puppe") == true and f.zustand == f.Z.GESTUERZT and so.sitze.is_empty(), "%s %s" % [f.zustand, so.sitze])
		fst.crashed = false; await bis(900, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("und steht wieder auf", f.zustand == f.Z.LAUFEN); net.gastgeber = true
