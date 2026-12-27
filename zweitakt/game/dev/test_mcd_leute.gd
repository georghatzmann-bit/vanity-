extends SceneTree
## Pruefstand Gaeste und Bedienung im Schnellrestaurant (ohne Bild): tools/run.sh --headless --script res://dev/test_mcd_leute.gd -- [wege|bringen|griff|gaeste|spieler|netz|zeit|alles]
var m: Node; var gut := 0; var schlecht := 0
func p(ok: bool, t: String) -> void:
	if ok: gut += 1
	else: schlecht += 1
	print(("ok   " if ok else "FEHLER ") + t)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var was := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "alles"
	m = load("res://scripts/shop/mcd.gd").new(); root.add_child(m); m.lade_jetzt(); await process_frame
	if was in ["wege", "alles"]: _wege()
	for t: String in ["bringen", "griff", "gaeste", "spieler", "netz", "zeit"]: if was in [t, "alles"] and has_method("_" + t): await call("_" + t)
	print("gut %d, schlecht %d" % [gut, schlecht]); quit(1 if schlecht else 0)
static func v(a: Variant) -> Vector2: return Vector2(a[0], a[1])
func _wege() -> void:
	var w: RefCounted = load("res://scripts/shop/mcd_wege.gd").new(); w.mcd = m; var t := Time.get_ticks_usec(); w.baue(); print("Netz ", (Time.get_ticks_usec() - t) / 1000.0, " ms")
	for i in m.orte.stuehle.size(): w.sperre("stuhl%d" % (i + 1), v(m.orte.stuehle[i].ruhe), .38)
	var tuer := Vector2(4.9, .9); var ziele := {}; for x: Dictionary in m.orte.tische: ziele["Tisch %d gang" % x.nr] = v(x.gang)
	for x: Dictionary in m.orte.plaetze: ziele["Platz %d gang" % x.nr] = v(x.gang)
	for x: Dictionary in m.orte.saeulen: ziele["Saeule %d" % x.nr] = v(x.steh)
	for x: Dictionary in m.orte.rueckgabe: ziele["Rueckgabe %d" % x.nr] = v(x.steh)
	ziele["Abholung"] = v(m.orte.abholung.steh); ziele["Kueche"] = v(m.orte.kueche.weg[-1]); ziele["McCafe"] = v(m.orte.mccafe.steh[0]); var weit := 0.0; var lang := 0.0; t = Time.get_ticks_usec(); var fehlt := []; var eng := 9.0; var eng_n := ""
	for start: Vector2 in [tuer, v(m.orte.kueche.weg[-1])]:
		for n: String in ziele:
			var q: PackedVector2Array = w.pfad(start, ziele[n]); if q.size() < 2: fehlt.append(n); continue
			lang = maxf(lang, w.laenge(q)); var luft := 9.0
			for i in q.size() - 1: for k in 20: var o := q[i].lerp(q[i + 1], k / 20.0); if o.distance_to(ziele[n]) > .3 and o.distance_to(start) > .3: luft = minf(luft, w.abstand(o))
			if luft < eng: eng = luft; eng_n = n
	print("%d Wege, laengster %.1f m, %.2f ms je Weg, engste Stelle %.2f m (%s)" % [ziele.size() * 2, lang, (Time.get_ticks_usec() - t) / 2000.0 / ziele.size(), eng, eng_n]); p(fehlt.is_empty(), "alle Ziele erreichbar " + str(fehlt)); p(eng > .2, "nirgends naeher als 20 cm an Moebeln")
	w.sperre("spieler", Vector2(2.0, 4.0), .45); var q2: PackedVector2Array = w.pfad(tuer, Vector2(2.02, 5.12)); var na := 9.0
	for i in q2.size() - 1: for k in 20: na = minf(na, q2[i].lerp(q2[i + 1], k / 20.0).distance_to(Vector2(2, 4)))
	p(q2.size() > 1 and na > .4, "Weg um den Spieler herum (%.2f m)" % na); w.frei("spieler"); p(w.frei_bei(Vector2(2, 4)), "Hindernis wieder weg")
## Gaeste: lange Zeit im Zeitraffer. Niemand steht im anderen, niemand haengt fest, nichts springt
func _gaeste() -> void:
	var g: Node3D = m.gaeste; var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.look_at(m.welt(Vector2(2.2, 12.0), 1.5)); c.make_current()
	for n: Node in [m, g, m.bedienung, m.netz]: n.set_process(false)
	if m.tuer: m.tuer.set_physics_process(false)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = 12.5
	print("leichte Plaetze ", g._sitze.values().filter(func(x: Dictionary) -> bool: return x.leicht).map(func(x: Dictionary) -> int: return x.nr))
	g._rng.seed = int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 7; var minuten := float(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else 15.0
	var dt := 1.0 / 20.0; var alt := {}; var eng := 9.0; var eng_t := ""; var wand := 9.0; var wand_t := ""; var sprung := 0.0; var sprung_t := ""; var dreh := 0.0; var dreh_t := ""; var haengt := {}; var sah := {}; var mehr := 0; var sitzen_max := 0; var sitzen_min := 99; var da := {}; var kam := 0; var ging := 0; var schritte := {}; var laengst := {}; var fig_ms := 0.0; var k := 0
	var tuns := {}; var hy_max := 0; var fe_min := 99
	for i in int(minuten * 1200.0):
		if i % 10 == 0: m.wege._takt = -9999
		if m.tuer: m.tuer._physics_process(dt)
		var t0 := Time.get_ticks_usec(); g._process(dt); fig_ms += (Time.get_ticks_usec() - t0) / 1000.0; k += 1; var jetzt := {}
		if i % 200 == 0: await process_frame
		for a: RefCounted in g.liste:
			jetzt[a.nr] = true; if not da.has(a.nr): kam += 1; da[a.nr] = true
			var w := str(a.jetzt[0]) if not a.jetzt.is_empty() else "-"; if not schritte.has(w): schritte[w] = 0
			if alt.has(a.nr):
				var v: Array = alt[a.nr]; var d: float = a.o.distance_to(v[0]); var r: float = absf(a.r.angle_to(v[1]))
				if d > sprung and not (w in ["setz", "auf"] and absf(d - .335) < .02): sprung = d; sprung_t = "%s %s %.0f s" % [w, a.ph, i * dt]
				if r > dreh: dreh = r; dreh_t = "%s %s %.0f s" % [w, a.ph, i * dt]
				if v[2] != a.zaehl: schritte[w] += 1
			alt[a.nr] = [a.o, a.r, a.zaehl]
			if w not in ["sitz", "steh", "tipp", "fort"] and a.z > float(laengst.get(w, [0])[0]): laengst[w] = [snappedf(a.z, .1), a.platz, a.o]
			if a.z > 80.0 and w not in ["sitz"]: haengt[a.nr] = [w, a.ph, a.o, a.platz]
			if not a.fest and a.o.y > .4 and w == "geh": var q: float = m.wege.luft(a.o); if q < wand: wand = q; wand_t = "%s, Weg %s" % [a.o, a.lauf.p]
			for b: RefCounted in g.liste:
				if b.nr > a.nr and not (a.fest and b.fest): var e: float = a.o.distance_to(b.o); if e < eng: eng = e; eng_t = "%s %s / %s %s bei %.0f s" % [w, a.o, b.jetzt, b.o, i * dt]
				if b.nr > a.nr and not (a.fest and b.fest) and a.o.distance_to(b.o) < .4: mehr += 1
				if b.nr > a.nr and not (a.fest and b.fest) and a.o.distance_to(b.o) < .4 and i % 4 == 0: print("ENG %.1f " % (i * dt), a.nr, a.platz, a.jetzt, a.ph, a.fest, a.o, " / ", b.nr, b.platz, b.jetzt, b.ph, b.fest, b.o, b.plan)
		for n: int in da.keys(): if not jetzt.has(n): da.erase(n); ging += 1; alt.erase(n)
		if i % 20 == 0 and i > 1200:
			var hy := 0; var fe := 0
			for a: RefCounted in g.liste:
				if a.fest: fe += 1; var tu: String = a.tun; tuns[tu] = int(tuns.get(tu, 0)) + 1; hy += 1 if tu.begins_with("handy") else 0
			hy_max = maxi(hy_max, hy); fe_min = mini(fe_min, g.liste.size())
		var si: int = g.liste.filter(func(a: RefCounted) -> bool: return a.fest).size(); sitzen_max = maxi(sitzen_max, si); sitzen_min = mini(sitzen_min, si)
	print("Taetigkeiten im Sitzen ", tuns, " Handys zugleich hoechstens ", hy_max, ", im Raum mindestens ", fe_min)
	print("%.0f Minuten: gekommen %d, gegangen %d, sitzen %d bis %d, jetzt %d, Schritte %s" % [minuten, kam, ging, sitzen_min, sitzen_max, g.liste.size(), schritte]); print("laengste Schritte ", laengst)
	p(eng > .35, "kleinster Abstand zwischen zweien %.2f m (%s), %d Bilder unter .40" % [eng, eng_t, mehr]); p(wand > .095, "kleinster Abstand zu Moebeln beim Gehen %.2f m (%s)" % [wand, wand_t]); p(sprung < .12, "groesster Sprung je Bild %.3f m (%s)" % [sprung, sprung_t]); p(dreh < .35, "groesste Drehung je Bild %.2f rad (%s)" % [dreh, dreh_t]); p(haengt.is_empty(), "keiner haengt fest " + str(haengt)); p(ging > 0 and kam > 4, "Leute kommen und gehen")
	print("Rechenzeit je Bild %.3f ms (Ablauf und Figuren)" % (fig_ms / k))

## Bringen: zufaellige Plaetze, dazu Gaeste. Das Essen steht 18 bis 24 s nach dem Hinstellen der Nummer, sie laeuft in keinen hinein
func _bringen() -> void:
	var a := OS.get_cmdline_user_args(); var zahl := int(a[2]) if a.size() > 2 else 25; var rng := RandomNumberGenerator.new(); rng.seed = int(a[1]) if a.size() > 1 else 3
	var g: Node3D = m.gaeste; var b: Node3D = m.bedienung; m.netz.free(); var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); nz.gaeste = g; var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.look_at(m.welt(Vector2(2.2, 12.0), 1.5)); c.make_current()
	for n: Node in [m, g, b, nz]: n.set_process(false)
	if m.tuer: m.tuer.set_physics_process(false)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = 12.5
	g._rng.seed = rng.seed; var dt := 1.0 / 20.0; var zeiten: Array[float] = []; var nah := 9.0; var nah_t := ""; var offen := {}; var fertig := [0]; var naechste := 3.0; var nr := 100; var lang := 0.0; var ms_ := 0.0; var k_n := 0; var zeit := 0.0; var wand := 9.0; var wand_t := ""; var sprung := 0.0; var alt := {}; var zurueck := {}
	b.abgestellt.connect(func(n: int, _t: Node3D) -> void: zeiten.append(20.0 - float(offen[n].rest)); _spaet(n, offen[n], zeiten[-1]); nz.geliefert(n)); b.nummer_weg.connect(func(n: int) -> void: offen.erase(n); fertig[0] += 1)
	while fertig[0] < zahl and zeit < zahl * 90.0:
		zeit += dt; naechste -= dt; if int(zeit * 20) % 10 == 0: m.wege._takt = -9999
		if int(zeit * 20) % 200 == 0: await process_frame
		if naechste <= 0.0 and offen.size() < 2 and nr < 100 + zahl:
			var l: Array = g._sitze.values().filter(func(x: Dictionary) -> bool: return nz.platz_von(x.nr) == 0 and g._tisch_leer(x.tisch)); if not l.is_empty(): var x: Dictionary = l[rng.randi() % l.size()]; nr += 1; nz.bestelle(nr, x.nr, x.tisch, 20.0); offen[nr] = nz.liste[-1]; naechste = rng.randf_range(12.0, 50.0)
		var t0 := Time.get_ticks_usec(); nz._process(dt); g._process(dt); b._process(dt); for q: Node3D in b.kraefte: q.set_process(false); q._process(dt)
		ms_ += (Time.get_ticks_usec() - t0) / 1000.0; k_n += 1; if m.tuer: m.tuer._physics_process(dt)
		for q: Node3D in b.kraefte:
			if not q.visible: alt.erase(q); continue
			var o: Vector2 = b.ab(q.position); for n: String in m.wege.leute: if n.begins_with("gast"): var d: float = o.distance_to(m.wege.leute[n]); if d < nah: nah = d; nah_t = "Zustand %d bei %s, %s" % [q.stand, o, n]
			if alt.has(q): sprung = maxf(sprung, o.distance_to(alt[q]))
			alt[q] = o; var w: float = m.wege.luft(o); if q.stand in [3, 7] and w < wand: wand = w; wand_t = str(o)
		for n: int in offen.keys(): if nz.platz_von(offen[n].platz) == 1 and offen[n].st == 4 and offen[n].rest < -30.0: pass
		for e: Dictionary in nz.liste.duplicate(): if e.st == 4 and not offen.has(e.n): nz.plaetze.erase(e.platz); nz.liste.erase(e)
	zeiten.sort(); print("%d Lieferungen in %.0f s, fertig %d, Essen steht nach %.1f bis %.1f s (Mitte %.1f)" % [zeiten.size(), zeit, fertig[0], zeiten[0] if not zeiten.is_empty() else 0.0, zeiten[-1] if not zeiten.is_empty() else 0.0, zeiten[zeiten.size() / 2] if not zeiten.is_empty() else 0.0])
	p(fertig[0] >= zahl, "alle Lieferungen fertig, jede Nummer mitgenommen"); p(not zeiten.is_empty() and zeiten[0] >= 18.0 and zeiten[-1] <= 24.0, "alle zwischen 18 und 24 s"); p(nah > .35, "Bedienung kommt keinem naeher als %.2f m (%s)" % [nah, nah_t]); p(wand > .15, "Abstand zu Moebeln %.2f m %s" % [wand, wand_t]); p(sprung < .15, "groesster Sprung %.3f m" % sprung)
	print("Rechenzeit je Bild %.3f ms (Gaeste, Bedienung, Figuren)" % (ms_ / k_n))
func _spaet(n: int, b: Dictionary, t: float) -> void: if t > 23.0: print("spaet: Nr ", n, " Platz ", b.platz, " Weg ", b.get("_w"), " los bei ", b.get("_los"), " ", m.bedienung.kraefte.map(func(q: Node3D) -> String: return "%s %d %s steht %.1f" % [q.name, q.stand, m.bedienung.ab(q.position), q.steht_t]), m.wege.leute)

## Netz: der Mitspieler sieht dieselben Gaeste an fast derselben Stelle, nichts springt
func _netz() -> void:
	var a := OS.get_cmdline_user_args(); var minuten := float(a[2]) if a.size() > 2 else 8.0; var m2: Node = load("res://scripts/shop/mcd.gd").new(); root.add_child(m2); m2.lade_jetzt(); await process_frame
	var att: Script = load("res://dev/mcd_netz_attrappe.gd"); var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.look_at(m.welt(Vector2(2.2, 12.0), 1.5)); c.make_current()
	for q: Node in [m, m2]:
		q.netz.free(); q.netz = att.new(); q.add_child(q.netz); q.netz.gaeste = q.gaeste; q.netz.fuehrer = q == m
		for n: Node in [q, q.gaeste, q.bedienung, q.netz]: n.set_process(false)
		if q.tuer: q.tuer.set_physics_process(false)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = 12.5
	m.gaeste._rng.seed = int(a[1]) if a.size() > 1 else 7; var dt := 1.0 / 20.0; var byte := 0; var alt := {}; var sprung := 0.0; var sprung_t := ""; var weg_s := 0.0; var weg_n := 0; var weit := 0.0; var weit_t := ""; var spruenge := 0; var hand := -1; var warte: Array = []
	for i in int(minuten * 1200.0):
		if i % 10 == 0:
			for q: Node in [m, m2]: q.wege._takt = -9999
		if i % 200 == 0: await process_frame
		for q: Node in [m, m2]:
			if q.tuer: q.tuer._physics_process(dt)
			q.gaeste._process(dt)
		if i == int(minuten * 600.0): alt.clear(); hand = -1          # zur Haelfte steigt der Mitspieler neu ein
		if i == int(minuten * 600.0): for g: RefCounted in m2.gaeste.liste.duplicate(): m2.gaeste._fort(g)
		var h := 0; for g: RefCounted in m.gaeste.liste: h += g.zaehl * 31 + g.nr * 7
		if h != hand or i % 60 == 0: hand = h; var t := JSON.stringify(m.gaeste.netz_stand()); byte = maxi(byte, t.length()); if i % 7 != 3: warte.append([i + 3, t])
		while not warte.is_empty() and warte[0][0] <= i: m2.gaeste.vom_netz(JSON.parse_string(warte.pop_front()[1]))
		var ist := {}; for g: RefCounted in m2.gaeste.liste: ist[g.nr] = g
		for g: RefCounted in m2.gaeste.liste:
			if alt.has(g.nr): var d: float = g.o.distance_to(alt[g.nr]); if d > .36: spruenge += 1; if d > sprung: sprung = d; sprung_t = "%s %s %.0f s" % [g.jetzt, g.ph, i * dt]
			alt[g.nr] = g.o
		for g: RefCounted in m.gaeste.liste:
			if ist.has(g.nr): var d: float = g.o.distance_to(ist[g.nr].o); weg_s += d; weg_n += 1; if d > weit: weit = d; weit_t = "%s hier %s, dort %s %s bei %.0f s" % [g.jetzt, g.o, ist[g.nr].jetzt, ist[g.nr].o, i * dt]
	print("Gaeste im Stand hoechstens %d Byte; Abstand im Mittel %.2f m, groesster %.2f m (%s)" % [byte, weg_s / maxf(1, weg_n), weit, weit_t]); p(m.gaeste.liste.size() == m2.gaeste.liste.size(), "gleich viele Gaeste (%d, %d)" % [m.gaeste.liste.size(), m2.gaeste.liste.size()]); p(spruenge == 0, "beim Mitspieler springt keiner (%d, groesster %.2f m, %s)" % [spruenge, sprung, sprung_t]); p(weg_s / maxf(1, weg_n) < .5, "Lage stimmt"); m2.free()

## Spieler: stellt sich ueberall hin (vor Saeulen, Tische, Tuer). Keiner laeuft durch ihn durch, das Essen kommt trotzdem
class Mensch extends Node3D:
	var aktiv := true; var geschoben := 0.0
	func move_and_collide(w: Vector3) -> void: geschoben += w.length(); position += w
func _spieler() -> void:
	var a := OS.get_cmdline_user_args(); var minuten := float(a[2]) if a.size() > 2 else 10.0; var rng := RandomNumberGenerator.new(); rng.seed = int(a[1]) if a.size() > 1 else 5
	var g: Node3D = m.gaeste; var b: Node3D = m.bedienung; m.netz.free(); var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); nz.gaeste = g; var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.look_at(m.welt(Vector2(2.2, 12.0), 1.5)); c.make_current()
	for n: Node in [m, g, b, nz]: n.set_process(false)
	if m.tuer: m.tuer.set_physics_process(false)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = 12.5
	for z: Node in get_nodes_in_group("zufuss"): z.remove_from_group("zufuss")
	var ich := Mensch.new(); root.add_child(ich); ich.add_to_group("zufuss"); var orte_: Array = []
	for x: Dictionary in m.orte.saeulen: orte_.append(v(x.steh))
	for x: Dictionary in m.orte.tische: orte_.append(v(x.gang))
	for x: Array in [[4.9, .9], [4.9, 2.0], [14.15, 8.4], [14.2, 6.5], [11.0, 5.0], [7.7, 1.2]]: orte_.append(v(x))
	g._rng.seed = rng.seed; var dt := 1.0 / 20.0; var ziel := Vector2(4.9, 2.0); var o := ziel; var halt := 0.0; var rein := 0; var rein_t := ""; var haengt := 0.0; var haengt_t := ""; var zeiten: Array[float] = []; var naechste := 5.0; var nr := 100; var offen := {}; var blicke := 0
	b.abgestellt.connect(func(n: int, _t: Node3D) -> void: zeiten.append(20.0 - float(offen[n].rest)); nz.geliefert(n)); b.nummer_weg.connect(func(n: int) -> void: offen.erase(n))
	for i in int(minuten * 1200.0):
		if i % 10 == 0: m.wege._takt = -9999
		m.wege._spt = -9999; if i % 200 == 0: await process_frame
		halt -= dt; if o.distance_to(ziel) > .05: o = o.move_toward(ziel, 1.6 * dt)
		elif halt < 0.0: ziel = orte_[rng.randi() % orte_.size()]; halt = rng.randf_range(6.0, 22.0)
		ich.global_position = m.welt(o, 0.0); ich.geschoben = 0.0; naechste -= dt
		if naechste <= 0.0 and offen.is_empty():
			var l: Array = g._sitze.values().filter(func(x: Dictionary) -> bool: return x.leicht and nz.platz_von(x.nr) == 0 and g._tisch_leer(x.tisch)); if not l.is_empty(): var x: Dictionary = l[rng.randi() % l.size()]; nr += 1; nz.bestelle(nr, x.nr, x.tisch, 20.0); offen[nr] = nz.liste[-1]; naechste = 25.0
		nz._process(dt); g._process(dt); b._process(dt); for q: Node3D in b.kraefte: q._process(dt)
		if m.tuer: m.tuer._physics_process(dt)
		if ich.geschoben > 0.0: o = m.lokal(ich.global_position)
		for e: Dictionary in nz.liste.duplicate(): if e.st == 4 and not offen.has(e.n): nz.plaetze.erase(e.platz); nz.liste.erase(e)
		var steht_er: bool = o.distance_to(ziel) < .06
		for q: RefCounted in g.liste:
			if absf(q.schau) > .5: blicke += 1
			if steht_er and not q.fest and q.v > .1 and q.o.distance_to(o) < .36: rein += 1; rein_t = "%s %s bei %s, %.0f s" % [q.jetzt, q.o, o, i * dt]
			if not q.fest and q.jetzt and q.jetzt[0] == "geh" and q.z > haengt: haengt = q.z; haengt_t = "%s %s, Spieler %s" % [q.jetzt, q.o, o]
		for q: Node3D in b.kraefte: if q.visible and steht_er and q.v > .15 and b.ab(q.position).distance_to(o) < .34: rein += 1; rein_t = "Bedienung %d %s bei %s, %.0f s" % [q.stand, b.ab(q.position), o, i * dt]
	zeiten.sort(); p(rein == 0, "keiner laeuft durch den Spieler (%d Bilder, %s)" % [rein, rein_t]); p(haengt < 75.0, "laengster Weg eines Gastes %.0f s (%s)" % [haengt, haengt_t]); p(not zeiten.is_empty() and zeiten[-1] < 28.5, "Essen kommt trotzdem: %d Lieferungen, %.1f bis %.1f s, Mitte %.1f" % [zeiten.size(), zeiten[0] if zeiten else 0.0, zeiten[-1] if zeiten else 0.0, zeiten[zeiten.size() / 2] if zeiten else 0.0]); p(blicke > 0, "Blicke zum Spieler: %d Bilder" % blicke)

## Griff: an jedem Platz einmal bringen; wie weit sind die Haende von Tablett und Nummer weg?
class Nummern extends Node:
	var d := {}
	func nummer_knoten(n: int) -> Node3D: return d.get(n)
func _griff() -> void:
	var b: Node3D = m.bedienung; m.netz.free(); m.besuch.free(); var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); var nu := Nummern.new(); m.besuch = nu; m.add_child(nu); var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.make_current()
	for n: Node in [m, m.gaeste, b, nz]: n.set_process(false)
	m.gaeste.free(); m.gaeste = null; if m.tuer: m.tuer.free(); m.tuer = null
	if m.klang: m.klang.free(); m.klang = null
	while b.kraefte.is_empty(): b._process(.05); b._vorbereiten(); await create_timer(.02).timeout
	b.kraefte.resize(1); var dt := 1.0 / 30.0; var schlimm := {}; var alle := [0.0, 0.0, 0.0, 0.0]; var fertig := [0]; b.abgestellt.connect(func(n: int, _t: Node3D) -> void: nz.geliefert(n)); var nur := OS.get_cmdline_user_args().slice(1)
	for x: Dictionary in m.orte.plaetze:
		if not nur.is_empty() and str(int(x.nr)) not in nur: continue
		var ti: Dictionary = m.tisch(x.tisch); nz.bestelle(100 + x.nr, x.nr, x.tisch, 14.0); var k: Node3D = b.kraefte[0]; var h: Node3D = load("res://scripts/shop/mcd_tablett.gd").nummer(100 + x.nr); m.add_child(h); h.global_transform = m.platz(int(x.nr)).nummer; nu.d[100 + x.nr] = h; var w := [0.0, 0.0, 0.0, 0.0]; var t := 0.0; var zeile := ""; await process_frame
		while t < 40.0 and (k.stand != 7 or t < 2.0):
			t += dt; nz._process(dt); b._process(dt); k._process(dt); var f: float = maxf(k.fehl.l, k.fehl.r); if k.stand in [3, 4, 5, 6]: w[k.stand - 3] = maxf(w[k.stand - 3], f); if not nur.is_empty() and k.stand in [4, 6] and int(k.zt * 30) % 4 == 0: zeile += " %d:%.2f/%.0f,%.0f" % [k.stand, k.zt, k.fehl.l * 100, k.fehl.r * 100]
		for i in 4: alle[i] = maxf(alle[i], w[i])
		if w[1] > .035 or w[3] > .035: schlimm[x.nr] = "%.0f/%.0f cm" % [w[1] * 100, w[3] * 100]
		if zeile: print("Platz ", x.nr, zeile, " beuge ", k.b0, " vor ", k.v0)
		b._weg(k); nz.liste.clear(); nz.plaetze.clear(); for q: Node in m.get_children(): if q.has_method("dinge"): q.free()
		if is_instance_valid(h): h.queue_free()
	print("Haende neben dem Tablett: beim Gehen %.1f cm, beim Abstellen %.1f cm, Nummer %.1f cm" % [alle[0] * 100, alle[1] * 100, alle[3] * 100]); p(schlimm.is_empty(), "Haende bleiben dran " + str(schlimm))

## Zeit: Rechenzeit je Bild bei 60 Bildern je Sekunde, dazu die laengsten Bilder (Ruckler) und was das Anlegen der Figuren kostet
func _zeit() -> void:
	var g: Node3D = m.gaeste; var b: Node3D = m.bedienung; m.netz.free(); var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); nz.gaeste = g; var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.look_at(m.welt(Vector2(8.0, 3.0), 1.5)); c.make_current()
	for n: Node in [m, g, b, nz]: n.set_process(false)
	if m.tuer: m.tuer.set_physics_process(false)
	var st: Node = root.get_node_or_null("Game"); if st and st.state is Dictionary: st.state["hour"] = 12.5
	for i in 60: await create_timer(.04).timeout; var t := Time.get_ticks_usec(); b._process(.05); b._vorbereiten(); var d := (Time.get_ticks_usec() - t) / 1000.0; if d > 2.0: print("Bedienung anlegen: %.1f ms" % d)
	for q: Node3D in b.kraefte: q.set_process(false)
	var dt := 1.0 / 60.0; var alle: Array[float] = []; var teile := [0.0, 0.0, 0.0]; var nr := 100; var naechste := 10.0; var lang: Array = []; b.abgestellt.connect(func(n: int, _t: Node3D) -> void: nz.geliefert(n)); g._rng.seed = 5; var an := 0
	for i in 60 * 240:
		if i % 30 == 0: m.wege._takt = -9999
		if i % 600 == 0: await process_frame
		naechste -= dt; if naechste < 0.0: naechste = 32.0; for x: Dictionary in g._sitze.values(): if x.leicht and nz.platz_von(x.nr) == 0 and g._tisch_leer(x.tisch): nr += 1; nz.bestelle(nr, x.nr, x.tisch, 20.0); break
		nz._process(dt); if m.tuer: m.tuer._physics_process(dt)
		var t0 := Time.get_ticks_usec(); g._process(dt); var t1 := Time.get_ticks_usec(); b._process(dt); var t2 := Time.get_ticks_usec(); for q: Node3D in b.kraefte: q._process(dt)
		var t3 := Time.get_ticks_usec(); teile[0] += t1 - t0; teile[1] += t2 - t1; teile[2] += t3 - t2; alle.append((t3 - t0) / 1000.0); if t3 - t0 > 4000: lang.append("%.0f s: %.1f/%.1f/%.1f" % [i * dt, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0])
		if g.liste.size() > an: an = g.liste.size()
	var su := 0.0; for x: float in alle: su += x
	alle.sort(); print("bis %d Gaeste: Mitte %.3f ms (Gaeste %.3f, Ablauf %.3f, Figur %.3f), 99 von 100 unter %.2f ms, laengstes %.1f ms" % [an, su / alle.size(), teile[0] / alle.size() / 1000.0, teile[1] / alle.size() / 1000.0, teile[2] / alle.size() / 1000.0, alle[int(alle.size() * .99)], alle[-1]]); print("Bilder ueber 4 ms (Gaeste/Ablauf/Figur): %d " % lang.size(), lang.slice(0, 14)); p(su / alle.size() < 1.0, "unter 1 ms fuer alle zusammen")
