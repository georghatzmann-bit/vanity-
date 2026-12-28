extends SceneTree
## Prüfstand fürs DRAG RACE (scripts/rennen/): erst die reine Rechnung, dann echte Straße und echte Fahrphysik ohne Bild gegen einen aus der Liste.
##   cd game && XDG_DATA_HOME=$(mktemp -d) timeout 180 godot --headless --fixed-fps 60 --path . --script res://dev/test_rennen.gd [-- --only=rechnung,wirt,lauf,frueh,abbruch,runde,geld,zettel --moped=s51,ninja --laut]
var a := {}; var g: Node; var welt: Node3D; var b: RigidBody3D; var k: Node; var gut := 0; var rot := 0; var toasts := []; var enden := []; var S: GDScript; var L: GDScript; var D: GDScript; var U: GDScript; var W: GDScript
func _initialize() -> void: _lauf.call_deferred()
func ok(x: bool, t: String) -> void:
	print("  %s %s" % ["ok    " if x else "ROT   ", t])
	if x: gut += 1
	else: rot += 1
func takt(n: int) -> void: for i in n: await physics_frame
func warte(bed: Callable, sek: float) -> bool:
	var t := 0; while not bed.call() and t < sek * 60.0: await takt(1); t += 1
	return bed.call()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	await process_frame; S = load("res://scripts/rennen/strecken.gd"); L = load("res://scripts/rennen/gegner_liste.gd"); D = load("res://scripts/rennen/drag.gd"); U = load("res://scripts/rennen/uhr.gd"); W = load("res://scripts/rennen/wirt.gd")
	g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state = g.new_state(); g.state.weather = "klar"; g.state.hour = 12.0; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	var ev := root.get_node("Events"); ev.toast.connect(func(t: String, u: String, _k: String) -> void: toasts.append([t, u]); if a.has("laut"): print("      [%s] %s" % [t, u])); var nur := str(a.get("only", "rechnung,wirt,lauf,frueh,abbruch,runde,geld,zettel")).split(",")
	for t: String in nur:
		if t in ["lauf", "frueh", "abbruch", "runde", "geld", "zettel"] and welt == null: await _welt()
		print(t.to_upper()); await call("t_" + t)
	print("ERGEBNIS rennen: %d gut, %d rot" % [gut, rot]); quit(mini(rot, 1))
func raum(ort: String, s: float) -> Vector3: var p: Vector2 = S.punkt(ort, s); return Vector3(p.x, S.Strecke.hoehe(p), p.y)
func _welt() -> void:
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); g.world = welt; await welt.build(["ground"]); b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.stock_config("s51")); b.motor.auto = true; g.player = b; b.freeze = true; b.global_position = raum("moensheimer", -30) + Vector3.UP * 2.0; await takt(20)
	for s in range(-60, 640, 60): welt.sys.ground.ensure_collision(raum("moensheimer", s), 80.0); await takt(3)
	b.freeze = false; k = load("res://scripts/rennen/rennen.gd").new(); root.add_child(k); k.fertig.connect(func(r: Dictionary, l: Array) -> void: enden.append([r.duplicate(), l, k.ergebnis.duplicate()]))

# ------------------------------------------------------------------ Reine Rechnung
func t_rechnung() -> void:
	for ort: String in S.DRAG:
		var m: PackedVector2Array = S.mitte(ort); var schief := 0.0; for s in range(-40, int(S.DRAG[ort].lang[-1]) + 200, 7): var q: Vector2 = S.lage(ort, S.punkt(ort, s + .3, 1.45)); schief = maxf(schief, maxf(absf(q.x - s - .3), absf(q.y - 1.45)))
		var steil := 0.0; for i in range(20, 225): steil = maxf(steil, absf((m[i + 1] - m[i]).angle_to(m[mini(i + 6, m.size() - 1)] - m[mini(i + 5, m.size() - 2)])))
		ok(schief < .06 and rad_to_deg(steil) < 6.0, "%s: hin und zurück auf %.3f m genau, größter Knick %.1f Grad auf 10 m" % [ort, schief, rad_to_deg(steil)])
	# Gleichmäßig beschleunigt: Die Zeiten sind bekannt, der Prüfstand misst nur alle 16,7 ms
	var gr := 0.0
	for versatz: float in [0.0, 4.3, 9.1, 15.8]:
		var l: RefCounted = D.new(402); l.gruen = 5000.0 + versatz; var los := .312; var bes := 4.0; var ms := 0.0; var fertig := false
		while not fertig and ms < 60000.0: ms += 1000.0 / 60.0; var t: float = (ms - l.gruen) / 1000.0 - los; var s: float = .05 + (0.0 if t <= 0.0 else .5 * bes * t * t); fertig = "ziel" in l.takt(ms, s, bes * maxf(t, 0.0))
		var t0 := los + sqrt(2.0 * .13 / bes); gr = maxf(gr, absf(l.z.reaktion - t0)); for m: int in [18, 201, 402]: gr = maxf(gr, absf(float(l.z["m%d" % m]) - (sqrt(2.0 * (m - .05) / bes) - sqrt(2.0 * .13 / bes))))
		gr = maxf(gr, absf(float(l.z.gesamt) - los - sqrt(2.0 * 401.95 / bes)))
	ok(gr < .009, "Zeitmessung gegen gerechnete Zeit: größter Fehler %.1f ms" % (gr * 1000.0))
	var f: RefCounted = D.new(201); f.gruen = 1000.0; f.takt(900.0, .1, 0.0); ok("frueh" in f.takt(916.0, .3, 6.0) and f.frueh and f.z.reaktion < 0.0, "vor Grün losgerollt: zu früh (%.3f s)" % f.z.reaktion); var h: RefCounted = D.new(201); h.takt(1.0, .1, 0.0); ok(h.takt(17.0, .3, 1.0) == [] and not h.frueh, "ohne Ampel ist nichts zu früh")
	var u: RefCounted = U.new(); var rng := RandomNumberGenerator.new(); rng.seed = 3; for i in 8: var hin := 1000.0 + i * 150.0; var w1 := 20.0 + rng.randf() * 60.0; var w2 := 20.0 + rng.randf() * 60.0; u.probe(hin, hin + w1 - 73421.0, hin + w1 + w2)
	ok(absf(u.ab + 73421.0) < 25.0 and u.gut(), "gemeinsame Uhr trotz wackliger Leitung (20 bis 80 ms je Weg): %.1f ms daneben" % absf(u.ab + 73421.0))
	var alt := 99.0; var steigt := true; var zt := PackedStringArray(); for q: Dictionary in L.alle(): var p: PackedFloat32Array = L.fahrplan(L.cfg(q.id), 402.0, "moensheimer"); var z: float = L.zeit(p, 402.0); steigt = steigt and z < alt; alt = z; zt.append("%s %.1f" % [q.name, z])
	ok(steigt, "die Liste wird von oben nach unten schneller: " + ", ".join(zt))
	ok(D.vergleich({gesamt = 12.0}, {gesamt = 12.4}) == -1 and D.vergleich({gesamt = 12.5}, {gesamt = 12.4}) == 1 and D.vergleich({gesamt = 12.0}, {gesamt = 12.0}) == 0, "vorn ist, wer ab Grün die kleinere Summe hat")

# ------------------------------------------------------------------ Der Gastgeber
class FalschNetz extends Node:
	var players := {1: {name = "Max", cfg = {}, knoten = null, fehlt = false}, 2: {name = "Kim", cfg = {}, knoten = null, fehlt = false}, 3: {name = "Jo", cfg = {}, knoten = null, fehlt = false}}; var modus := FalschModus.new(); var ich := 1
	func an_alle(_d: Dictionary, _s := true, _a := 0) -> void: pass
class FalschModus: func laeuft() -> bool: return false
class FalschKern extends Node:
	var net := FalschNetz.new(); var ms := 1000.0; var post := {1: [], 2: [], 3: []}
	func jetzt_netz() -> float: return ms
	func sende(nr: int, d: Dictionary) -> void: post[nr].append(d)
	func nachricht(_v: int, _d: Dictionary) -> void: pass
	func wo(_nr: int) -> Vector3: return Vector3.INF
	func letzte(nr: int) -> Dictionary: return post[nr][-1] if post[nr].size() else {}
func _wirt(einsatz := 50) -> Array:
	var kn := FalschKern.new(); for i in [1, 2, 3]: kn.net.players[i].cfg = g.stock_config("ninja")
	var w: RefCounted = W.new(kn); w.frage(1, 2, "moensheimer", 201, einsatz); return [kn, w]
func _dreh(kn: Node, w: RefCounted, sek: float) -> void: for i in int(sek * 60.0): kn.ms += 1000.0 / 60.0; w.takt(1.0 / 60.0)
func _bis_gruen(kn: Node, w: RefCounted) -> void: w.steht(1, w.h.r, true, true); w.steht(2, w.h.r, true, true); _dreh(kn, w, .4)
func _faehrt(w: RefCounted, nr: int, reak: float, z18: float, z201: float) -> void: for q: Array in [[0, reak], [1, z18], [2, z201]]: w.marke(nr, w.h.r, w.h.lauf, q[0], q[1] * 1000.0, 25.0)
func t_wirt() -> void:
	var x := _wirt(); var kn: Node = x[0]; var w: RefCounted = x[1]; ok(kn.letzte(2).tu == "karte" and int(kn.letzte(2).einsatz) == 50, "Frage kommt an"); w.frage(3, 2, "moensheimer", 201, 0); ok(kn.letzte(3).tu == "aus" and kn.letzte(3).warum == "belegt", "zweite Frage zur gleichen Zeit: Gerade läuft eine Frage")
	w.antwort(3, w.h.r, true); ok(w.h.ph == "frage", "ein Dritter kann nicht für ihn zusagen"); w.antwort(2, w.h.r, false); ok(w.h.is_empty() and kn.letzte(1).warum == "nein", "Nein: der Fragende erfährt es")
	x = _wirt(); kn = x[0]; w = x[1]; _dreh(kn, w, 20.5); ok(w.h.is_empty() and kn.letzte(1).warum == "zeit", "20 s keine Antwort: Frage verfällt")
	x = _wirt(); kn = x[0]; w = x[1]; w.antwort(2, w.h.r, true); w.steht(1, w.h.r, true, true); _dreh(kn, w, 1.0); ok(w.h.ph == "stell", "steht nur einer, bleibt die Ampel aus"); _bis_gruen(kn, w); var warten: float = (float(w.h.gruen) - kn.ms) / 1000.0; ok(w.h.ph == "ampel" and warten > 2.0 and warten < 3.6, "beide stehen: Grün in %.2f s" % warten)
	w.marke(1, w.h.r, w.h.lauf, 0, 300.0, 1.0); ok(w.h.z[1].is_empty(), "Reaktion vor Grün gemeldet: gilt nicht"); _dreh(kn, w, warten + 1.0); _faehrt(w, 1, .30, 3.0, 12.1); w.marke(1, w.h.r, w.h.lauf, 2, 11000.0, 25.0); ok(is_equal_approx(w.h.z[1].m201, 12.1), "jede Marke zählt nur einmal"); _faehrt(w, 2, .10, 3.0, 12.2); _dreh(kn, w, .1); var e: Dictionary = kn.letzte(2)
	ok(e.tu == "ende" and int(e.sieger) == 2, "langsamer gefahren, besser reagiert: gewonnen"); w.nochmal(1, e.r); ok(w.h.ph == "ende", "Revanche braucht beide"); w.nochmal(2, e.r); ok(w.h.ph == "stell" and int(w.h.a) == 2 and int(w.h.r) != int(e.r), "Revanche: neue Nummer, Spuren getauscht")
	_bis_gruen(kn, w); w.marke(1, w.h.r, w.h.lauf, 0, -80.0, 1.0); ok(w.h.ph == "stell" and int(w.h.lauf) == 2 and kn.letzte(2).tu == "lauf" and int(kn.letzte(2).nr) == 1, "erster Frühstart: beide nochmal"); w.marke(1, w.h.r, 1, 0, -20.0, 1.0); ok(int(w.h.frueh[1]) == 1, "eine Meldung vom alten Versuch zählt nicht"); _bis_gruen(kn, w); w.marke(1, w.h.r, w.h.lauf, 0, -80.0, 1.0); e = kn.letzte(1); ok(e.tu == "ende" and int(e.sieger) == 2 and e.grund == "frueh", "zweiter Frühstart: verloren")
	x = _los(); kn = x[0]; w = x[1]; w.marke(1, w.h.r, w.h.lauf, 0, 200.0, 1.0); w.marke(1, w.h.r, w.h.lauf, 1, 2500.0, 9.0); w.marke(1, w.h.r, w.h.lauf, 2, 4000.0, 60.0); e = kn.letzte(1); ok(e.tu == "ende" and int(e.sieger) == 0 and e.grund == "zeit", "201 m in 4 s mit einer Ninja: zählt nicht")
	x = _los(); kn = x[0]; w = x[1]; w.raus(1, w.h.r, "sturz"); ok(w.h.ph == "lauf", "einer stürzt: der andere fährt zu Ende"); _faehrt(w, 2, .3, 3.0, 12.5); _dreh(kn, w, .1); e = kn.letzte(2); ok(int(e.sieger) == 2 and e.grund == "sturz", "und gewinnt"); x = _los(); kn = x[0]; w = x[1]; w.raus(1, w.h.r, "sturz"); w.raus(2, w.h.r, "sturz"); _dreh(kn, w, .1); ok(int(kn.letzte(1).sieger) == 0, "beide gestürzt: niemand")
	x = _wirt(); kn = x[0]; w = x[1]; w.antwort(2, w.h.r, true); _bis_gruen(kn, w); kn.net.players[2].fehlt = true; _dreh(kn, w, .1); ok(w.h.is_empty() and kn.letzte(1).grund == "absage", "Leitung weg vor Grün: abgesagt, keiner zahlt"); x = _los(); kn = x[0]; w = x[1]; kn.net.players[2].fehlt = true; _dreh(kn, w, 14.0); ok(not w.h.is_empty() and w.h.ph == "lauf", "Leitung weg im Lauf: 15 s Geduld"); _dreh(kn, w, 1.5); ok(kn.letzte(1).get("tu") == "ende" and int(kn.letzte(1).get("sieger", 9)) == 0 and kn.letzte(1).grund == "leitung", "danach zählt der Lauf nicht")
	x = _los(); kn = x[0]; w = x[1]; _faehrt(w, 1, .3, 3.0, 12.5); _dreh(kn, w, 46.0); ok(int(kn.letzte(1).sieger) == 1, "der Zweite kommt nie an: nach 45 s ist Schluss")
func _los() -> Array: var x := _wirt(); var w: RefCounted = x[1]; w.antwort(2, w.h.r, true); _bis_gruen(x[0], w); _dreh(x[0], w, 3.8); return x

# ------------------------------------------------------------------ Echte Fahrt gegen die Liste
func neu(moped: String, geld := 100) -> void:
	k._aufraeumen(); g.state.rennen = {}; g.state.money = geld; g.state.bikes[moped] = g.stock_config(moped); g.state.current = moped; b.drive = {}; b.setup(g.stock_config(moped)); b.motor.auto = true; if b.st.crashed: b.crash.recover(b)
	b.teleport(raum("moensheimer", -30) + Vector3.UP * .05, 0.0); await takt(40); toasts.clear(); enden.clear()
func lenk() -> float:
	var r: Vector2 = S.ri("moensheimer", k.ich.s + 6.0); var q: Vector2 = S.lage("moensheimer", k.vorn(b)); var hz := -b.global_basis.z; var schief: float = r.angle_to(Vector2(hz.x, hz.z)); var qv: float = Vector2(b.linear_velocity.x, b.linear_velocity.z).dot(Vector2(-r.y, r.x)); return clampf(-(q.y - S.SPUR[int(k.r.spur)]) * .10 - qv * .10 - schief * 1.6, -1.0, 1.0)
## Rollt wie ein Mensch an die Linie und wartet auf Grün
func an_die_linie(vollgas := false) -> bool:
	var t := 0
	while k.ph == "stell" and t < 1200: await takt(1); t += 1; if k.ich and k.ph == "stell": var s: float = k.ich.s; b.drive = {gas = 1.0 if vollgas else (.45 if s < -3.0 and b.st.speed < 3.0 else 0.0), lenk = lenk() if b.st.speed > .5 else 0.0}
	return k.ph == "ampel"
func fahre(reak: float, bis := 999.0) -> void:
	var t := 0
	while k.ph in ["ampel", "lauf"] and t < 60 * 70:
		var z: float = (k.jetzt() - float(k.r.gruen)) / 1000.0; b.drive = {gas = 1.0 if z >= reak else 0.0, lenk = lenk() if b.st.speed > 1.0 else 0.0}; if k.ich.s > bis: return
		await takt(1); t += 1
	b.drive = {gas = 0.0, bremse = .8, vorn = .4}
func t_lauf() -> void:
	for x: String in str(a.get("moped", "s51,ninja")).split(","):
		await neu(x); var wer := "timo" if x != "ninja" else "olli"; ok(k.allein(wer, "moensheimer", 402, 0) == "" and k.ph == "stell" and k.laeuft(), "%s gegen %s: steht an der Strecke" % [x, wer]); await takt(30); var q: Vector2 = S.lage("moensheimer", k.vorn(b)); ok(absf(q.x + S.AUFSTELLEN) < .6 and absf(q.y + 1.45) < .3, "aufgestellt bei %.1f m, %.2f m quer" % [q.x, q.y])
		var da := await an_die_linie(); ok(da, "Ampel läuft (%.2f m, steht %s)" % [k.ich.s if k.ich else -99.0, k.ich.steht if k.ich else "?"]); if not da: continue
		await fahre(.22); ok(enden.size() == 1, "Lauf zu Ende (%s)" % k.ph); if enden.is_empty(): continue
		var i: Dictionary = enden[0][2].ich_z; var e: Dictionary = enden[0][2].er_z; var p: PackedFloat32Array = L.fahrplan(g.config(), 402.0, "moensheimer"); var soll: float = L.zeit(p, 402.0) - L.zeit(p, .13); ok(i.has("m402") and absf(i.m402 / soll - 1.0) < .12, "402 m gefahren in %.2f s, gerechnet %.2f s (%+.0f %%), 18 m %.2f, 201 m %.2f, %d km/h, Reaktion %.3f" % [i.get("m402", 0.0), soll, (i.get("m402", 0.0) / soll - 1.0) * 100.0, i.m18, i.m201, i.kmh, i.reaktion])
		ok(e.has("m402") and enden[0][2].ich == (float(i.gesamt) < float(e.gesamt)), "%s: %.2f s ab Grün, ich %.2f s: %s, %+d €" % [wer, e.gesamt, i.gesamt, enden[0][2].titel, enden[0][2].geld]); ok(k.geld.beste("moensheimer", 402).size() == 6, "Bestzeit gemerkt"); await takt(360); ok(b.global_position.distance_to(raum("moensheimer", 402)) < 230.0 and k.buehne.ort == "", "steht im Auslauf, Strecke wieder frei")
	k.zettel_zu(); ok(k.ph == "" and k.gegner == null and k.r.is_empty(), "Zettel zu: alles weggeräumt")
func t_frueh() -> void:
	await neu("s51"); g.state.money = 100; k.allein("timo", "moensheimer", 201, 20); await takt(20); ok(await an_die_linie(true), "mit stehendem Gas an die Linie gerollt: sie hält ihn fest (%.2f m)" % (k.ich.s if k.ich else -9.0)); var t := 0
	while k.ph == "ampel" and k.jetzt() < float(k.r.gruen) - 900.0 and t < 400: await takt(1); t += 1; b.drive = {gas = 0.0}
	while k.ph == "ampel" and t < 600: await takt(1); t += 1; b.drive = {gas = 1.0}
	ok(k.ph == "dunkel" and k.ich.frueh, "Gas vor Grün: zu früh (%s)" % k.warnung); b.drive = {}; ok(await warte(func() -> bool: return k.ph == "stell" and k.ich.s < -1.0, 3.0) and enden.is_empty() and int(g.state.money) == 100, "er darf nochmal, noch kostet es nichts")
	var da := await an_die_linie(); if a.has("laut"): print("      da ", da, " ph ", k.ph, " s ", k.ich.s if k.ich else 0.0, " geg ", k.geg.get("s"), " steht ", k.geg.get("steht"), " t ", k._t)
	while k.ph == "ampel" and k.jetzt() < float(k.r.gruen) - 600.0: await takt(1)
	t = 0; while k.ph == "ampel" and t < 300: await takt(1); t += 1; b.drive = {gas = 1.0}
	b.drive = {gas = 0.0, bremse = 1.0}; ok(enden.size() == 1 and enden[0][2].titel == "Verloren" and int(g.state.money) == 80, "zweimal zu früh: verloren, 20 € weg (%s | %d €)" % [enden[0][2].satz if enden.size() else "-", g.state.money])
	await neu("s51"); k.allein("timo", "moensheimer", 201, 0); await takt(20); await an_die_linie(true); t = 0; while k.ph in ["ampel", "lauf"] and k.ich.los < 0.0 and t < 600: await takt(1); t += 1; b.drive = {gas = 1.0}
	ok(k.ph == "lauf" and k.ich.z.get("reaktion", 0.0) > .45, "Gas einfach stehen lassen bringt nichts: Reaktion %.2f s" % k.ich.z.get("reaktion", 0.0))
func t_abbruch() -> void:
	await neu("s51"); k.allein("timo", "moensheimer", 201, 50); await takt(20); ok(k.aufgeben() and k.ph == "" and int(g.state.money) == 100, "vor Grün aufgehört: kostet nichts")
	await neu("s51"); k.allein("timo", "moensheimer", 201, 50); await takt(20); await an_die_linie(); await fahre(.2, 40.0); k.aufgeben(); ok(enden.size() > 0 and enden[-1][2].titel == "Verloren" and int(g.state.money) == 50, "mitten im Lauf aufgegeben: Einsatz weg (%d €)" % g.state.money)
	await neu("s51"); k.allein("timo", "moensheimer", 201, 50); await takt(20); await an_die_linie(); await fahre(.2, 40.0); b.crash.fall(b, 6.0, "wand"); await takt(30); ok(enden.size() > 0 and enden[-1][2].titel == "Verloren" and enden[-1][2].satz.contains("Straße"), "Sturz: verloren (%s)" % (enden[-1][2].satz if enden.size() else k.ph))
	await neu("s51"); k.allein("timo", "moensheimer", 201, 50); await takt(20); k.abbruch("Test"); ok(k.ph == "" and int(g.state.money) == 100 and b.wr.haft == b.p.haft_h, "Abbruch von außen: Geld bleibt, Reifen wieder normal")
	await neu("s51"); k.allein("timo", "moensheimer", 201, 0); await takt(30); for i in 60 * 6: b.drive = {gas = 1.0, bremse = 1.0}; await takt(1)
	ok(k.buehne.waerme > .8 and b.wr.haft > b.p.haft_h * 1.05, "6 s W und S: Reifen %s (%.2f), Grip %+.0f %%, gerollt auf %.1f m" % [k.buehne.wort(k.buehne.waerme), k.buehne.waerme, (b.wr.haft / b.p.haft_h - 1.0) * 100.0, k.ich.s])
	ok(k.warum_nicht().contains("schon"), "im Rennen kein zweites: %s" % k.warum_nicht()); g.state.money = 10; k._aufraeumen(); ok(k.warum_nicht(20).contains("10 €"), "zu wenig Geld: " + k.warum_nicht(20)); g.state.money = 1000
	var ff := FalschFuss.new(); root.add_child(ff); g.fuss = ff; ok(g.faehrt_mit() and k.warum_nicht().contains("hinten") and k.allein("timo", "moensheimer", 201, 0) != "" and k.ph == "", "wer hinten drauf sitzt, fährt kein Rennen: %s" % k.warum_nicht())
	k.frage = {r = 7, nr = 2, name = "Max", ort = "moensheimer", lang = 201, einsatz = 0, t = 9.0, voll = 20.0}; k.antworte(true); ok(k.ph == "" and k.frage.is_empty(), "und kann auch nicht zusagen"); g.fuss = null; ff.queue_free()
# ------------------------------------------------------------------ Zu zweit, mit nachgebautem Netz: ich (1) und Kim (2)
class Runde extends Node:
	var online := true; var gastgeber := true; var wirt := 1; var ich := 1; var umzug: Variant = null; var modus := FalschModus.new(); var _pid := {2: 2, 3: 3}; var post: Array = []; var players := {1: {name = "Max", cfg = {}, knoten = null}, 2: {name = "Kim", cfg = {}, knoten = null}, 3: {name = "Jo", cfg = {}, knoten = null}}; var _ms := 1000.0
	func _physics_process(dt: float) -> void: _ms += dt * 1000.0
	func name_von(nr: int) -> String: return players[nr].name if players.has(nr) else "?"
	func ort_von(_nr: int) -> Vector3: return Vector3.INF
	func an_alle(d: Dictionary, _s := true, _a := 0) -> void: post.append(d)
	func _an(_p: int, d: Dictionary, _s := true) -> void: post.append(d)
class Besetzt extends Node:          # steht fuer Missionen und Probefahrt
	var current := {}; var lauf: Variant = null; var an := false
	func laeuft() -> bool: return an
func _zu_zweit(einsatz := 50) -> Node:
	if is_instance_valid(k.net) and k.net is Runde: k.net.queue_free()
	k._aufraeumen(); k.wirt.h = {}; k.gefragt = {}; k.frage = {}; k.andere = {}; await neu("s51"); g.state.money = 200; var n := Runde.new(); root.add_child(n); for i in [1, 2, 3]: n.players[i].cfg = g.stock_config("s51")
	k.net = n; var w: String = k.frag(2, "moensheimer", 201, einsatz); if w != "": ok(false, "Frage geht nicht raus: " + w)
	return n
func t_runde() -> void:
	var alt: Node = k.net; var n: Node = await _zu_zweit(); k.nachricht(2, {t = "rennen", tu = "ja", r = k.gefragt.r}); await takt(5); ok(k.ph == "stell" and int(k.r.nr) == 2, "Kim sagt zu: wir stehen an der Strecke (%s)" % k.ph)
	k.nachricht(2, {t = "rennen", tu = "raus", r = k.r.r, warum = "wollte"}); await takt(5); ok(k.ph == "" and k.wirt.h.is_empty() and int(g.state.money) == 200, "Kim geht vor Grün: abgesagt, keiner zahlt"); var absagen: Array = n.post.filter(func(d: Dictionary) -> bool: return d.get("grund", "") == "absage"); ok(absagen.size() == 1 and int(absagen[0].wer) == 2, "genau eine Absage, und Kim ist gegangen (%s)" % str(absagen.map(func(d: Dictionary) -> int: return int(d.wer))))
	n = await _zu_zweit(); k.nachricht(2, {t = "rennen", tu = "ja", r = k.gefragt.r}); await takt(5); k.aufgeben(); await takt(5); absagen = n.post.filter(func(d: Dictionary) -> bool: return d.get("grund", "") == "absage"); ok(k.ph == "" and absagen.size() == 1 and int(absagen[0].wer) == 1, "ich gehe vor Grün: genau eine Absage")
	# zweimal zu frueh, und ich bin selbst der Gastgeber
	n = await _zu_zweit(); k.nachricht(2, {t = "rennen", tu = "ja", r = k.gefragt.r}); await takt(5)
	for i in 2: k.wirt.h.ph = "ampel"; k.ph = "ampel"; k.ich.z.reaktion = -.1; k._mein("frueh"); if i == 0: ok(k.ph == "dunkel", "einmal zu früh: nochmal"); await warte(func() -> bool: return k.ph == "stell", 3.0)
	ok(k.ph == "ende" and k.ergebnis.get("titel") == "Verloren" and int(g.state.money) == 150, "zweimal zu früh als Gastgeber: Zettel steht (%s, %d €)" % [k.ph, g.state.money]); k._mein("ziel"); ok(k.ph == "ende", "eine späte Zielmeldung reißt ihn nicht wieder auf"); await takt(60 * 11); ok(k.ph != "dunkel" and not toasts.any(func(q: Array) -> bool: return q[1].contains("antworten nicht")), "und bleibt stehen")
	# der Gastgeber geht
	for fall: String in ["ich uebernehme", "ein anderer uebernimmt"]:
		n = await _zu_zweit(); n.gastgeber = false; n.wirt = 2; k.gefragt = {}; k.wirt.h = {}; k._beginne(77, 2, "moensheimer", 201, 50, 0); await takt(10); ok(k.ph == "stell", "Rennen läuft, Kim ist Gastgeber"); if fall == "ich uebernehme": n.gastgeber = true; n.wirt = 1; k.erbe()
		else: n.wirt = 3
		await takt(3); ok(k.ph == "" and int(g.state.money) == 200 and k.warum_nicht() == "", "Gastgeber weg, %s: Rennen abgebrochen, alles frei" % fall)
	# in der Zwischenzeit ist etwas anderes los
	n = await _zu_zweit(); var m := Besetzt.new(); m.add_to_group("missions"); root.add_child(m); m.current = {id = "x", name = "Mission"}; k.nachricht(2, {t = "rennen", tu = "ja", r = k.gefragt.r}); await takt(5); ok(k.ph == "" and m.current.get("id") == "x" and k.wirt.h.is_empty(), "Zusage mitten in meiner Mission: die Mission bleibt (%s)" % str(m.current)); m.current = {}; m.remove_from_group("missions"); m.add_to_group("probefahrt"); m.an = true; ok(k.warum_nicht().contains("Leihmoped"), "bei der Probefahrt kein Rennen: " + k.warum_nicht()); m.free()
	# der Gastgeber ist gerade beschaeftigt: er sagt sofort ab
	n = await _zu_zweit(); k.nachricht(2, {t = "rennen", tu = "nein", r = k.gefragt.r}); await takt(2); k.nachricht(2, {t = "rennen", tu = "ja", r = 1}); g.state.money = 200; k.gefragt = {nr = 3, name = "Jo", t = 9.0, voll = 9.0}; k.nachricht(2, {t = "rennen", tu = "frage", an = 1, ort = "moensheimer", lang = 201, einsatz = 0}); ok(k.wirt.h.is_empty() and n.post[-1].get("tu") == "aus", "Gastgeber beschäftigt: Absage kommt an (%s)" % str(n.post[-1]))
	# ein Rennen, das ich nie wollte
	n = await _zu_zweit(20); n.gastgeber = false; n.wirt = 2; k.wirt.h = {}; var auf := {t = "rennen", tu = "auf", r = 55, a = 2, b = 1, ort = "moensheimer", lang = 201, einsatz = 100}; k.nachricht(2, auf); ok(k.ph == "", "anderer Einsatz als gefragt: geht nicht los"); k.gefragt = {}; k.nachricht(2, auf); ok(k.ph == "" and int(g.state.money) == 200, "ungefragtes Rennen: geht nicht los")
	k.nachricht(2, {t = "rennen", tu = "karte", r = 56, von = 2, ort = "moensheimer", lang = 201, einsatz = 100}); k.antworte(true); auf.r = 56; k.nachricht(2, auf); await takt(3); ok(k.ph == "stell" and int(k.r.einsatz) == 100, "zugesagt: geht los")
	k._ende(1, "zeit", 0, {}); k.r.nr = 2; k.noch_ich = true; auf.r = 57; auf.a = 1; auf.b = 2; k.nachricht(2, auf); await takt(3); ok(k.ph == "stell" and int(k.r.r) == 57, "Revanche: geht los"); k.abbruch("")
	k._aufraeumen(); k.gefragt = {}; k.net = alt; n.queue_free()
class FalschFuss extends Node3D:
	var aktiv := true
	func an() -> bool: return true
	func sitzt_hinten() -> bool: return true
	func f_meins() -> bool: return false
func t_geld() -> void:
	await neu("s51", 1000); var r := {r = 1, nr = 2, name = "Max", ort = "moensheimer", lang = 201, einsatz = 100, solo = false, gegner = "", quote = 2.0}
	var plus := []; for i in 5: r.r = 10 + i; plus.append(int(k.geld.buche(r, true, true).summe))
	ok(plus == [115, 108, 104, 100, 100], "Siege am selben Tag: %s" % str(plus)); var vor: int = g.state.money; ok(int(k.geld.buche(r, true, true).summe) == 0 and int(g.state.money) == vor, "dasselbe Rennen zahlt nur einmal"); r.r = 99; ok(int(k.geld.buche(r, false, false).summe) == 0, "zählt nicht: niemand zahlt")
	for i in 3: r.r = 200 + i; k.geld.buche(r, true, false)
	ok(int(g.state.money) == vor - 300 and k.geld.warum_nicht(20) != "" and k.geld.warum_nicht(0) == "", "300 € verloren: Schluss mit Einsätzen (%s)" % k.geld.warum_nicht(20)); g.state.money = 30; r.r = 300; k.geld.buche(r, true, false); ok(int(g.state.money) == 0, "nie unter null")
	await neu("s51", 100); var s := {r = 400, nr = 0, name = "Trecker-Timo", ort = "moensheimer", lang = 402, einsatz = 50, solo = true, gegner = "timo", quote = 1.8}; var e: Dictionary = k.geld.buche(s, true, true); ok(int(e.summe) == 60 and k.geld.heute_schon("timo"), "Timo geschlagen: 40 € aus dem Einsatz und 20 € fürs erste Mal"); s.r = 401; s.einsatz = 0; ok(int(k.geld.buche(s, true, true).summe) == 0, "beim zweiten Mal gibt es nichts mehr")
	var q := [k.geld.quote("timo", "moensheimer", 402), k.geld.quote("vroni", "moensheimer", 402), k.geld.quote("unbekannt", "moensheimer", 402)]; ok(q[0] < q[1] and q[1] <= q[2] and q[0] >= 1.1 and q[2] <= 3.0, "Quoten mit einer S51 von der Stange: %s" % str(q))

# ------------------------------------------------------------------ Einstellen und Handy
func finde(n: Node, bed: Callable) -> Node:
	if bed.call(n): return n
	for q in n.get_children(): var f := finde(q, bed); if f: return f
	return null
func t_zettel() -> void:
	await neu("s51", 100); k._aufraeumen(); g.state.rennen = {}; var jo: Node = load("res://scripts/jobs/jobs.gd").new(); root.add_child(jo); jo.build(null); var ui: Node = load("res://scripts/ui/ui.gd").new(); root.add_child(ui); await takt(3); ui.start_game(); await takt(3)
	ui.open_phone("missionen"); await takt(60); var h: Node = ui.oberster(); if a.has("laut"): print("      oben: ", h, " app ", h.app if h else "", " ", h._l.get_children().map(func(q: Node) -> String: return str(q.get("schluessel"))) if h else [])
	if h == null: ok(false, "Handy geht auf"); return
	var z := finde(h, func(n: Node) -> bool: return n.get("schluessel") == "rennen"); ok(z != null, "Handy: Drag Race steht bei den Missionen"); if z: z.grab_focus(); await takt(4); var kn := finde(h, func(n: Node) -> bool: return n is Button and str(n.get("titel")) == "Einstellen"); ok(kn != null, "mit Knopf Einstellen"); if kn: kn.pressed.emit(); await takt(6)
	var s: Node = ui.oberster(); ok(s != null and s.name == "rennen" and s.wer == "timo" and s._zeile.size() == 4, "Einstellen offen, der Erste aus der Liste ist dran (%s)" % (s.wer if s and s.get("wer") else "-")); if s == null or s.name != "rennen": return
	s.ort = "gewerbe"; s.lang = 402; s._neu(); ok(s.lang == 201, "Am Gewerbegebiet geht nur 201 Meter"); s.wer = "vroni"; s.ort = "moensheimer"; s.einsatz = 100; g.state.money = 40; s._neu(); ok(s._los.disabled and s._grund.text.contains("60 €"), "zu wenig Geld: Knopf aus (%s)" % s._grund.text)
	s.einsatz = 20; s._neu(); await takt(3); ok(not s._los.disabled, "mit 20 € geht es"); s._los.pressed.emit(); await takt(40); ok(k.ph == "stell" and k.r.gegner == "vroni" and int(k.r.einsatz) == 20 and not ui.offen(), "Losfahren: steht an der Strecke, Zettel zu (%s)" % k.ph); 
	var az: CanvasLayer = load("res://scripts/rennen/anzeige.gd").new(); az.k = k; k.anzeige = az; k.add_child(az); g.in_menu = false; ui.meldungen.leeren(); await takt(3); root.get_node("Events").toast.emit("50 km gefahren", "Geschafft.", "ok"); await takt(3); var kn2: Array = ui.meldungen._liste.get_children()
	ok(kn2.size() == 1 and kn2[0].position.y > 300.0 and not ui.hud.kunst.visible, "Meldung steht unter der Ampel, Burnout-Zähler ist so lange weg"); k.aufgeben(); await takt(3); ok(k.ph == "" and ui.meldungen.oben == 64.0 and not ui.meldungen.ruhe and ui.hud.kunst.visible, "danach ist alles wieder am alten Platz"); k.anzeige = null; az.queue_free(); ui.queue_free()
