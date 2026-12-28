extends SceneTree
## Prüfstand für scripts/shop/spaetschicht.gd (Tor, Aufzug, Werkstatt, Versteck, Preise, Vertrauen).
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_spaetschicht.gd -- [--only=ablauf,abbruch,...] [--runden=20] [--fahrer=1] [--auto]
const Bike := preload("res://scripts/bike/bike.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
var S: Variant                                        # erst zur Laufzeit laden: braucht die Autoloads
const DIR := "res://assets/models/wahrzeichen/"
var TICK := 1.0 / Engine.physics_ticks_per_second          ## Aufruf mit --fixed-fps gleich diesem Wert (project.godot)
class Welt extends Node3D: var sys := {}
class Cop extends Node:
	var sieht := false; var phase := 1; var rufe := []
	func give_up(g := false) -> void: rufe.append(g); if not g: phase = 0
var args := {}; var checks := 0; var fails := 0; var game: Node; var ev: Node; var w: Welt; var b: RigidBody3D; var s: Node3D; var cop: Cop; var zonen := []; var sprueche := []; var kam: Camera3D

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var kv := a.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	S = load("res://scripts/shop/spaetschicht.gd"); game = root.get_node("Game"); game.settings = game.default_settings(); ev = root.get_node("Events"); game.state = game.new_state(); game.state.money = 5000; game.in_menu = false; game.settings.verschleiss = "locker"; Eingabe.setup()
	ev.zone_entered.connect(func(z, d): zonen.append(["rein", z, d])); ev.zone_left.connect(func(z): zonen.append(["raus", z])); ev.say.connect(func(a, t, _x): sprueche.append([a, t]))
	w = Welt.new(); root.add_child(w); _box(Vector3(120, 2, 120), Vector3(517.84, 54.10, -1228.15)); _schuppen()
	for k: String in ["ground", "buildings", "nature", "landmarks", "props"]: var n := Node3D.new(); w.add_child(n); w.sys[k] = n if k != "landmarks" else null
	var life := Node3D.new(); w.add_child(life); w.sys.life = life; cop = Cop.new(); cop.name = "Polizei"; life.add_child(cop)
	kam = Camera3D.new(); w.add_child(kam); kam.make_current(); game.camera = kam; await physics_frame
	if args.has("auto"): game.state.bikes["rocks"] = game.stock_config("rocks"); game.state.current = "rocks"          # --auto: mit dem Opel Rocks
	b = load("res://scripts/bike/vierrad.gd").new() if args.has("auto") else Bike.new(); if not args.has("fahrer"): b.set_meta("no_rider", true)
	root.add_child(b); game.player = b; b.setup(game.config()); b.teleport(Vector3(530, 55.1, -1200), 0.0); s = S.new(); w.add_child(s); await s.build(w); ok("gebaut", s._kab.size() == 2)
	if ResourceLoader.exists("res://scripts/jobs/spaet.gd"): var sp: Node = load("res://scripts/jobs/spaet.gd").new(); root.add_child(sp); if sp.has_method("setup"): sp.call("setup") if sp.get_method_argument_count("setup") == 0 else null
	var all := ["ankunft", "ablauf", "abbruch", "versteck", "schnittstelle", "crew", "preise", "texte"]
	for n in (Array(str(args.only).split(",")) if args.has("only") else all):
		if not has_method("t_" + n): continue
		var t0 := Time.get_ticks_msec(); print("\n== ", n); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Prüfungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _box(g: Vector3, p: Vector3) -> StaticBody3D: var q := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = g; c.shape = x; q.add_child(c); q.position = p; q.collision_layer = 1; q.set_meta("surface", "asphalt"); w.add_child(q); return q
func _schuppen() -> void:
	var D: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "3614.daten.txt")); var F := FileAccess.get_file_as_bytes(DIR + "3614.kol.txt").to_float32_array(); var i := 0
	for k in D.kol:
		var P := PackedVector3Array()
		for v in int(k[1]): P.append(Vector3(F[i], F[i + 1], F[i + 2])); i += 3
		var h := ConcavePolygonShape3D.new(); h.set_faces(P); var q := StaticBody3D.new(); var c := CollisionShape3D.new(); c.shape = h; q.add_child(c); q.collision_layer = 2 if k[0] == "kol" else 1; q.position = Vector3(D.o[0], D.o[1], D.o[2]); w.add_child(q)
# --- Hilfen
func sim(sek: float, drive := {}) -> void:
	b.drive = drive if not drive.is_empty() else {gas = 0.0}
	for i in int(sek / TICK): await physics_frame
func bis(f: Callable, sek: float, drive := {}) -> bool:
	b.drive = drive if not drive.is_empty() else {gas = 0.0}
	for i in int(sek / TICK):
		await physics_frame; if f.call(): return true
	return false
func vor_tor(z := 4.4, dreh := 0.0) -> void: b.drive = {gas = 0.0}; var x: Transform3D = s._welt(Vector3(0, 0, z)); b.teleport(Vector3(x.origin.x, 55.1, x.origin.z), s._gier(s.rahmen.basis) + dreh); kam.look_at_from_position(s._welt(Vector3(.4, 1.9, z + 3.2)).origin, b.global_position + Vector3.UP); await sim(.4)
func hup() -> void:
	for i in 2: await sim(.12, {gas = 0.0, hupe = true}); await sim(.25)
func rein() -> bool:
	await hup(); if s.zustand != S.Z.AUF: return false
	if not await bis(func() -> bool: return s._tore.obena.offen > .9, 4.0): return false
	var da := await bis(func() -> bool: return s.zustand == S.Z.EIN, 6.0, {gas = .35}); if not da: print("   steht bei ", s._lok(b.global_position), " v ", b.linear_velocity, " Motor ", b.st.engine_on, " Gang ", b.st.gear, " Tor ", s._tore.obena.offen, " n ", b.st.rpm)
	return da
func runter() -> bool: return await rein() and await bis(func() -> bool: return s.zustand == S.Z.DRIN, 26.0)
func raus() -> bool: s.hupen(); s.hupen(); return await bis(func() -> bool: return s.zustand == S.Z.RAUS and not s._haelt or s.zustand == S.Z.ZU, 40.0)
func frei(n: String) -> void: ok(n, not b.freeze and b.input_enabled and b.visible and game.camera == kam and kam.current and w.sys.ground.visible and b.global_position.y > 50.0, "freeze %s input %s kam %s y %.1f" % [b.freeze, b.input_enabled, game.camera == kam, b.global_position.y])

# --- Prüfungen
## Fund 27.12.: Das Handy fuehrte 7 m neben das Tor, dort hoert es die Hupe nicht. Ueberall, wo "Angekommen, hup zweimal" kommen kann, muss das Tor auch aufgehen
func t_ankunft() -> void:
	var ziel: Vector2 = load("res://scripts/shop/heimreise.gd").ort(); var r: float = load("res://scripts/ui/hud.gd").ZIEL_GENAU - .1; var zu := []; var n := 0; var ab := []
	for i in 13:
		var q := ziel + (Vector2.from_angle(TAU * i / 12.0) * r if i < 12 else Vector2.ZERO); var l: Vector3 = s._lok(Vector3(q.x, 55.1, q.y)); if l.z < 2.4: continue          # so nah an der Wand steht kein Moped mehr
		s._neu(s.Z.ZU); s._tor_an("obena", false); await sim(1.5); b.teleport(Vector3(q.x, 55.1, q.y), s._gier(s.rahmen.basis)); await sim(.5); await hup(); await sim(.3); n += 1; ab.append(Vector2(l.x, l.z).snappedf(.1)); if s.zustand != s.Z.AUF: zu.append(ab[-1])
	ok("Tor geht ueberall auf, wo das Ziel ankommt (%d Stellen)" % n, n >= 7 and zu.is_empty(), "zu bei %s" % [zu] if zu.size() else str(ab)); s._neu(s.Z.ZU); s._tor_an("obena", false); b.teleport(Vector3(530, 55.1, -1200), 0.0); await sim(2.0)
func t_ablauf() -> void:
	var n := int(args.get("runden", "20")); var gut := 0; var zeit := []; var maxsprung := 0.0; var kamfern := 0.0
	for i in n:
		await vor_tor(); var t := 0.0; var a := Engine.get_physics_frames(); var wach := {k = 0.0, s = 0.0, vor = b.global_position}
		var f := func() -> void:
			if s._haelt and s.zustand not in [S.Z.RUNTER, S.Z.HOCH]: wach.s = maxf(wach.s, b.global_position.distance_to(wach.vor))
			wach.vor = b.global_position; if s._kam_an: wach.k = maxf(wach.k, s._kam.global_position.distance_to(b.global_position))
		physics_frame.connect(f); var r := await runter(); t = (Engine.get_physics_frames() - a) * TICK
		if not r: ok("Runde %d runter" % i, false, "Zustand %s" % S.Z.find_key(s.zustand)); physics_frame.disconnect(f); s._notaus(); continue
		if i == 0:
			ok("unten auf der Bühne", b.global_position.distance_to(s.platz().origin) < .05, str(b.global_position)); ok("Zone werkstatt", zonen.any(func(z): return z[0] == "rein" and z[1] == "werkstatt")); ok("versteckt", s.versteckt()); ok("Oberwelt aus", not w.sys.ground.visible); ok("Raum da", s._raum != null and s._raum.visible)
			await sim(5.0); ok("Bühne oben", absf(s._hub - S.HUB) < .01 and b.global_position.distance_to(s.platz().origin) < .01)
		else: await sim(1.4)
		r = await raus(); physics_frame.disconnect(f); maxsprung = maxf(maxsprung, wach.s); kamfern = maxf(kamfern, wach.k)
		if not r: ok("Runde %d hoch" % i, false, "Zustand %s" % S.Z.find_key(s.zustand)); s._notaus(); continue
		if i == 0: frei("oben frei")
		var p0 := b.global_position; await sim(2.6, {gas = .6}); var d := b.global_position.distance_to(p0); var v: float = b.st.speed
		if d < 3.0 or b.freeze or b.st.crashed: ok("Runde %d fährt danach" % i, false, "%.1f m, %.1f m/s, sturz %s" % [d, v, b.st.crashed]); continue
		if not await bis(func() -> bool: return s.zustand == S.Z.ZU and s._tore.obena.offen < .01, 12.0, {gas = .3}): ok("Runde %d Tor zu" % i, false); continue
		zeit.append(t); gut += 1
	ok("%d× rein und raus" % n, gut == n, "%d gut, runter %.1f s" % [gut, zeit.max() if zeit.size() else -1.0]); ok("Moped ohne Sprung geführt", maxsprung < .12, "größter Schritt %.3f m" % maxsprung); ok("Kamera bleibt dabei", kamfern < 5.5, "%.1f m" % kamfern)

func t_abbruch() -> void:
	await vor_tor(); var r := await rein(); r = r and await bis(func() -> bool: return s.zustand == S.Z.SCHLUSS and s._tore.obena.offen < .8, 6.0)
	await sim(.3, {bremse = 1.0}); ok("Bremse beim Schließen -> wieder raus", r and s.zustand == S.Z.RAUS, S.Z.find_key(s.zustand)); r = await bis(func() -> bool: return not s._haelt, 6.0); frei("danach frei"); ok("steht draußen", s._lok(b.global_position).z > 4.0)
	await sim(1.6, {gas = 0.0, bremse = 0.0}); await vor_tor(9.0); s._neu(S.Z.ZU); s._tor_an("obena", false); await sim(3.0)
	# Hindernis im Tor
	await vor_tor(); await hup(); var kl := RigidBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(.5, .5, .5); c.shape = x; kl.add_child(c); kl.collision_layer = 8; kl.freeze = true; await sim(2.6); w.add_child(kl); kl.global_position = s._welt(Vector3(.9, .4, 1.28)).origin
	await sim(.1); s._neu(S.Z.ZU); s._tor_an("obena", false); await sim(2.2); ok("Tor klemmt nicht auf Hindernis", s._tore.obena.offen > .5, "%.2f" % s._tore.obena.offen); kl.queue_free(); await sim(.2); s._tor_an("obena", false); await sim(2.4); ok("Tor geht danach zu", s._tore.obena.offen < .01)
	# Pause mitten in der Fahrt
	await vor_tor(); r = await rein() and await bis(func() -> bool: return s.zustand == S.Z.RUNTER and s._fahrt > 1.0, 12.0); paused = true; var y: float = s._fahrt; for i in 200: await physics_frame
	ok("Pause hält an", r and s._fahrt == y); paused = false; r = await bis(func() -> bool: return s.zustand == S.Z.DRIN, 20.0); ok("geht nach Pause weiter", r)
	# jemand setzt das Moped um (Abschleppen, Auftrag)
	await sim(1.0); b.teleport(Vector3(530, 55.1, -1200), 0.0); await sim(.5); frei("fremder Teleport lässt los"); ok("bleibt am neuen Ort", b.global_position.distance_to(Vector3(530, 55.1, -1200)) < 1.5); ok("Zustand zu", s.zustand == S.Z.ZU)
	# Moped-Wechsel unten
	await vor_tor(); r = await runter(); var alt := b; b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; b.setup(game.stock_config("s51")); alt.queue_free(); await sim(.5); ok("neues Moped steht auf der Bühne", r and b.global_position.distance_to(s.platz().origin) < .05); r = await raus(); ok("und kommt hoch", r); frei("neues Moped frei")
	await sim(3.0, {gas = .5}); await vor_tor(); r = await runter(); game.in_menu = true; await sim(.3); ok("Hauptmenü räumt auf", s.zustand == S.Z.ZU and not s._haelt and w.sys.ground.visible); game.in_menu = false; await sim(.6); frei("zurück im Spiel")
	# Tor auf, aber niemand kommt
	await vor_tor(); await hup(); ok("Tor offen", s.zustand == S.Z.AUF); b.teleport(Vector3(535, 55.1, -1205), 0.0); r = await bis(func() -> bool: return s.zustand == S.Z.ZU and s._tore.obena.offen < .01, 12.0); ok("schließt, wenn man geht", r)
	await vor_tor(4.4, PI); await hup(); ok("Hupen geht auch rückwärts stehend", s.zustand == S.Z.AUF); await sim(3.0); ok("fährt aber nicht von selbst rein", s.zustand == S.Z.AUF); b.teleport(Vector3(535, 55.1, -1205), 0.0); await bis(func() -> bool: return s.zustand == S.Z.ZU, 12.0)
	await sim(2.2); b.teleport(s._welt(Vector3(0, 0, 0)).origin, 0.0); await sim(1.0); ok("Spielstand im Schuppen: wird rausgestellt", s._lok(b.global_position).z > 3.0, str(s._lok(b.global_position)))
	game.state.spaet_unten = true; b.teleport(s._welt(Vector3(0, 0, -6.3)).origin, 0.0); await sim(1.0); ok("unten gespeichert: steht vor dem Tor", s._lok(b.global_position).z > 3.0 and not game.state.has("spaet_unten"))
	await vor_tor(); r = await runter() and await raus(); ok("und gleich noch einmal rein und raus", r and (not is_instance_valid(b.rider) or not b.rider.top_level)); await sim(3.0, {gas = .5})

func t_versteck() -> void:
	cop.rufe.clear(); cop.sieht = false; cop.phase = 2; await vor_tor(); var r := await rein(); ok("Tor offen = nicht versteckt", not s.versteckt()); r = r and await bis(func() -> bool: return s.zustand == S.Z.DRIN, 26.0); ok("ungesehen rein: Polizei gibt auf", r and cop.rufe == [false], str(cop.rufe)); await raus(); await sim(3.0, {gas = .5}); await sim(2.0)
	cop.rufe.clear(); cop.sieht = true; await vor_tor(); r = await runter(); ok("gesehen: sie warten kurz", r and cop.rufe == [true], str(cop.rufe)); cop.sieht = false; await raus(); await sim(3.0, {gas = .5})

func t_schnittstelle() -> void:
	b.teleport(Vector3(540, 55.1, -1200), 0.0); await sim(.5); s.open(); ok("open ohne Fahrt", s.geladen() and s._raum.visible); var p: Transform3D = s.platz(); ok("platz im Raum", absf(p.origin.y + 50.0 - S.HUB) < .1, str(p.origin))
	for slot: String in ["", "zylinder", "vergaser", "auspuff", "reifen", "gabel", "sitzbank", "scheinwerfer"]: var c: Transform3D = s.camera_for(slot); var k: Vector3 = s._lok(c.origin); ok("camera_for " + slot, absf(k.x) < 6.6 and k.z < -1.6 and k.z > -12.0 and k.y > .2 and k.y < 3.4, str(k.snappedf(.01)))
	ok("Mitarbeiter", s.mitarbeiter().size() == 3); var t0 := Engine.get_physics_frames(); await s.arbeite("zylinder", "toni", 1.5); ok("arbeite kommt zurück", (Engine.get_physics_frames() - t0) * TICK < 20.0, "%.1f s" % ((Engine.get_physics_frames() - t0) * TICK)); s.close(); ok("close räumt auf", not s._raum.visible)

## Drei Leute: laufen, arbeiten an jedem Bauteil, stehen dem Aufzug nie im Weg
func t_crew() -> void:
	await vor_tor(); if not await runter(): ok("Crew: runter", false, str(s.zustand)); return
	await sim(3.0); ok("Crew ist da", s.crew.size() == 3, str(s.crew.keys()))
	for z: Array in [["toni", "zylinder"], ["jessi", "vergaser"], ["olaf", "reifen"], ["toni", "auspuff"], ["olaf", "gabel"]]:
		var c: Node3D = s.crew.get(z[0]); if c == null: continue
		c.arbeite(z[1], 3.0); var da := await bis(func() -> bool: return c._phase == "arbeit" and c._zeit < 1.0, 22.0); await sim(.2)
		var h: Vector3 = c.global_transform * c.P[c.bi.hand_r]; var m: Vector3 = s._raum.to_global(c._punkt); ok("%s an %s" % z, da and h.distance_to(m) < .34, "Hand %.2f m vom Teil, Fuesse %.2f m davon, Phase %s, Geste %s" % [h.distance_to(m), Vector2(c.global_position.x - m.x, c.global_position.z - m.z).length(), c._phase, c._emo if c._emo_k > .02 else "keine"]); await bis(func() -> bool: return not c.arbeitet(), 8.0)
	var im := 0; for i in 40: await sim(1.0); for c: Node3D in s.crew.values(): var q: Vector2 = c._r(c.ort()); if absf(q.x) < .42 and absf(q.y + 6.3) < 1.1: im += 1
	ok("keiner läuft durch die Bühne", im == 0, str(im)); s.crew.toni.arbeite("zylinder", 60.0); await sim(6.0); var t0 := Engine.get_physics_frames(); ok("raus trotz Arbeit", await raus(), "%.1f s" % ((Engine.get_physics_frames() - t0) * TICK)); await sim(1.0); frei("Crew: danach frei")

func t_preise() -> void:
	var eco: Node = get_first_node_in_group("economy"); if eco == null: eco = (load("res://scripts/career/economy.gd") as GDScript).new(); w.add_child(eco)
	var H: RefCounted = s.handel; var war: Dictionary = game.state.duplicate(true); await bis(func() -> bool: return s.zustand == S.Z.ZU, 25.0, {gas = .3}); await vor_tor(); if not await runter(): ok("Preise: runter", false, str(s.zustand)); return
	s._stunde = 15.0; ok("tagsüber keine Angebote", s.nachtangebote().is_empty()); s._stunde = 23.0; game.state.money = 900; var L: Array = s.nachtangebote(); ok("nachts Angebote", L.size() >= 2, " | ".join(L.map(func(a: Dictionary) -> String: return "%s: %s %d statt %d" % [a.wer, a.titel, a.preis, a.alt])))
	ok("billiger als sonst", L.all(func(a: Dictionary) -> bool: return a.preis < a.alt and a.preis > 0 and a.text != "")); ok("bleiben gleich", str(s.nachtangebote()) == str(L)); s._stunde = 2.0; ok("nach Mitternacht noch da", s.nachtangebote().size() >= 2)
	s._stunde = 23.0; L = s.nachtangebote(); var T := L.filter(func(a: Dictionary) -> bool: return a.art == "teil"); game.state.money = 0; ok("ohne Geld geht nichts", not s.annehmen(L[0].id) and int(game.state.money) == 0)
	if not T.is_empty():
		var a: Dictionary = T[0]; game.state.money = 5000; ok("angenommen: " + a.titel, s.annehmen(a.id) and int(game.state.money) == 5000 - int(a.preis), str(game.state.money)); ok("weg nach dem Kauf", s.nachtangebote().all(func(q: Dictionary) -> bool: return q.id != a.id))
		await bis(func() -> bool: return not H._offen.is_valid(), 30.0); ok("eingebaut", eco.eingebaut(a.slot) == a.teil, eco.eingebaut(a.slot))
	var K: Array = s.nachtangebote(); if not K.is_empty(): game.state.money = 5000; s.annehmen(K[0].id); await sim(.5); H.abbrechen(); ok("Abbruch verliert nichts", not H._offen.is_valid() and (K[0].art != "teil" or eco.besitzt(K[0].teil)))
	var v: Variant = b.get("verschleiss")
	if v:
		if v.has_method("an"): v.an(game.config())
		# 0.2.2: gemacht wird erst, was unter 45 % ist (Teile halten jetzt viel laenger), darum der groessere Schaden
		v.schaden("reifen", .9, "Test"); game.state.spaet_nacht = {}; game.state.money = 3000; var O: Array = s.nachtangebote().filter(func(a: Dictionary) -> bool: return a.id == "olaf_heil"); ok("Olaf bietet: alles heil", O.size() == 1, "" if O.is_empty() else "%d statt %d" % [O[0].preis, O[0].alt])
		if not O.is_empty(): s.annehmen("olaf_heil"); await bis(func() -> bool: return not H._offen.is_valid(), 30.0); ok("alles heil und bezahlt", v.zustand("reifen") > .97 and int(game.state.money) == 3000 - int(O[0].preis), "%.2f, %d" % [v.zustand("reifen"), int(game.state.money)])
	else: print("   ohne Verschleiss-Modul")
	ok("Lohn mit Rabatt", s.lohn("zylinder", 100.0) <= 92 and s.lohn("zylinder", 100.0) >= 65, str(s.lohn("zylinder", 100.0))); s._stunde = 15.0; ok("Lohn am Tag", s.lohn("zylinder", 100.0) <= 100, str(s.lohn("zylinder", 100.0)))
	ok("Preise: raus", await raus()); for k: String in war: game.state[k] = war[k]

func t_texte() -> void:
	var X: GDScript = load("res://scripts/shop/crew_texte.gd"); var n := 0; var lang := 0; var leer := []; var lagen := {}
	for p: String in X.T: for l: String in X.T[p]: lagen[l] = int(lagen.get(l, 0)) + 1; for t: String in X.T[p][l]: n += 1; if t.length() > 92: lang += 1; if t.strip_edges() == "" or t.contains("  "): leer.append(l)
	ok("mindestens 120 Zeilen", n >= 120, str(n)); ok("alle drei können jede Lage", lagen.values().all(func(z: int) -> bool: return z == 3), str(lagen.size())); ok("kurz genug", lang == 0, str(lang)); ok("keine leeren", leer.is_empty())
	var offen := 0; for p: String in X.T: for l: String in X.T[p]: for i in 6: if X.zeile(p, l, s).contains("{"): offen += 1
	ok("alle Platzhalter gefüllt", offen == 0); var g := {}; for i in 400: s._stunde = randf() * 24.0; var a: Array = X.waehle("", s); g[a[1]] = true
	ok("Auswahl ist bunt", g.size() >= 6, ", ".join(g.keys())); var z1: String = X.zeile("toni", "warten", s); var gleich := 0; for i in 12: var z2: String = X.zeile("toni", "warten", s); gleich += int(z1 == z2); z1 = z2
	ok("nie zweimal hintereinander", gleich == 0); print("   Beispiele: ", X.zeile("toni", "kaputt", s), " / ", X.zeile("jessi", "schnell", s), " / ", X.zeile("olaf", "spaet", s))
