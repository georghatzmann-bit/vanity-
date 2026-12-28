extends SceneTree
## Pruefstand Fabians Hund (ohne Bild): tools/... godot --headless --path game --script res://dev/test_hund.gd
## Pfoten rutschen nicht und stehen auf dem Boden (eben, Bordstein, Hang), Bewegung ohne Spruenge, jedes Glied so lang wie es ist, Fahrzeugen ausweichen, folgen, Austausch online, Dreiecke, Rechenzeit
const Leib := preload("res://scripts/life/hund_leib.gd"); var Hund: GDScript
var gut := 0; var schlecht := 0; var art := "eben"
class Verkehr extends Node:
	var hindernisse := []; var wagen := []
class Leben extends Node:
	var verkehr: Verkehr
class Boden extends RefCounted:
	func ground_y(_x: float, _z: float, _y := 0.0) -> float: return 0.0
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _run.call_deferred()
func ok(n: String, w: bool, t := "") -> void:
	if w: gut += 1
	else: schlecht += 1
	print(("gut      " if w else "FEHLER   ") + n + ("  (" + t + ")" if t != "" else ""))
func hoehe(_x: float, z: float, _y: float) -> float:
	match art:
		"bord": return 0.0 + .12 * smoothstep(.0, -.12, z)
		"hang": return -z * .18
	return 0.0
func _run() -> void:
	await process_frame; Hund = load("res://scripts/life/hund.gd"); var t0 := Time.get_ticks_msec(); while not Leib.lade(): await process_frame
	print("geladen nach %d ms" % (Time.get_ticks_msec() - t0)); var d: Dictionary = Leib._d; var dr := {}
	for n: String in d.netz: dr[n] = (d.netz[n] as ArrayMesh).surface_get_array_index_len(0) / 3
	var nah: int = dr.haut0 + dr.fell + dr.kram; ok("Dreiecke nah hoechstens 25000", nah <= 25000, "nah %d, mittel %d, fern %d" % [nah, dr.haut1 + dr.kram, dr.haut2])
	for bo: String in ["eben", "bord", "hang"]: for v: float in [.55, 1.05, 2.5, 4.8, 7.0]: _gang(bo, v, 0.0)
	_gang("eben", 1.1, 1.2); _gang("eben", 2.6, 1.6); _gang("eben", 0.0, 1.8); _wechsel(); _rechenzeit(); _klang(); await _kopfteil(); await _ausweichen(); await _mauer(); await _netz()
	print("ERGEBNIS gut %d schlecht %d" % [gut, schlecht]); quit(1 if schlecht else 0)
func _neu() -> Node3D: var h: Node3D = Leib.new(); h.boden = hoehe; root.add_child(h); h.bauen(); return h
func _laengen(h: Node3D) -> float:              ## groesste Abweichung einer Gliedlaenge (m): Beine duerfen sich nicht dehnen
	var m := 0.0
	for q: Array in [["blatt_", "oarm_"], ["oarm_", "uarm_"], ["uarm_", "hand_"], ["hand_", "vzeh_"], ["ober_", "unter_"], ["unter_", "fuss_"], ["fuss_", "hzeh_"]]:
		for s: String in ["l", "r"]: var a := Leib._idx(q[0] + s); var b := Leib._idx(q[1] + s); m = maxf(m, absf((h._g[a].origin - h._g[b].origin).length() - (h._r[a] - h._r[b]).length()))
	return m
func _gang(bo: String, v: float, dreh: float) -> void:
	art = bo; var h := _neu(); var dt := 1.0 / 60.0; var gier := 0.0; var ort := Vector3(0, 0, v * 2.0); var rutsch := 0.0; var tief := 0.0; var hoch := 0.0; var ruck := 0.0; var glied := 0.0; var alt := []; var alt2 := []; var luft := 0; var bilder := 0; var pf: Array[Vector3] = []; var fe: Array[bool] = []; var ab := [0, 0, 0, 0]; var wer := ""
	for i in 240:
		gier += dreh * dt; ort += Vector3(0, 0, -v * dt).rotated(Vector3.UP, gier); ort.y = hoehe(ort.x, ort.z, 0); h.global_transform = Transform3D(Basis(Vector3.UP, gier), ort); h.tempo = v; h.dreh = dreh; h.takt(dt)
		var p: Array[Vector3] = []; var f: Array[bool] = []; var g := []; for b in 4: p.append(h.pfote(b)); f.append(h.am_boden(b))
		for k in h._g.size(): if k not in [35, 36, 7]: g.append(h.global_transform * (h._g[k] as Transform3D).origin)
		if i > 50:
			bilder += 1; glied = maxf(glied, _laengen(h)); if not (f[0] or f[1] or f[2] or f[3]): luft += 1
			for b in 4:
				if f[b] and fe[b]: rutsch = maxf(rutsch, p[b].distance_to(pf[b]))
				if f[b] and not fe[b]: ab[b] += 1
				var dy := p[b].y - hoehe(p[b].x, p[b].z, 0); tief = maxf(tief, -dy); if f[b]: hoch = maxf(hoch, dy)
			for k in g.size(): var r: float = ((g[k] - alt[k]) - (alt[k] - alt2[k])).length() / dt / dt; if r > ruck: ruck = r; wer = str(d_n(k)) + " Bild %d" % i
		alt2 = alt; alt = g; pf = p; fe = f
	var n := "%s %.2f m/s%s" % [bo, v, " Kurve" if dreh != 0.0 else ""]; var zuck: float = {eben = 300.0, bord = 420.0, hang = 320.0}[bo] * maxf(1.0, v / 2.6)
	ok(n + ": Pfoten", rutsch < .0005 and tief < .012 and hoch < .012, "rutscht %.4f m, taucht %.3f m ein, schwebt %.3f m, Schritte %s, Flug %d%%" % [rutsch, tief, hoch, ab, luft * 100 / maxi(1, bilder)])
	ok(n + ": ruhig", ruck < zuck and glied < .004, "groesste Beschleunigung %.0f m/s2 (%s), Glied hoechstens %.4f m falsch" % [ruck, wer, glied]); h.free()
func d_n(k: int) -> String:
	var l := []; for i in 37: if i not in [35, 36, 7]: l.append(Leib._d.js.knochen[i])
	return l[k]
func _wechsel() -> void:                        ## alle Haltungen und Tempi nacheinander: nirgends ein Sprung
	art = "eben"; var h := _neu(); var dt := 1.0 / 60.0; var ort := Vector3.ZERO; var alt := []; var m := 0.0; var wo := ""; var gl := 0.0
	for s: Array in [["steh", 0.0], ["sitz", 0.0], ["steh", 0.0], ["steh", 1.1], ["steh", 2.6], ["steh", 6.5], ["steh", 0.0], ["duck", 0.0], ["steh", 1.0], ["schnueffel", 0.0], ["schuettel", 0.0], ["sitz", 0.0], ["duck", 0.0], ["steh", 0.0]]:
		h.haltung = s[0]; h.angst = 1.0 if s[0] == "duck" else 0.0
		for i in 100:
			h.tempo = move_toward(h.tempo, s[1], 9.0 * dt); ort.z -= h.tempo * dt; h.global_position = ort; h.takt(dt); var g := []; for k in h._g.size(): if k not in [35, 36, 7]: g.append((h._g[k] as Transform3D).origin)
			if alt.size(): for k in g.size(): var w: float = g[k].distance_to(alt[k]) / dt; if w > m: m = w; wo = "%s %s Bild %d" % [d_n(k), s[0], i]
			gl = maxf(gl, _laengen(h)); alt = g
	ok("Haltungen gehen weich ineinander ueber", m < 14.0 and gl < .004, "schnellstes Glied %.1f m/s (%s), Glied %.4f m" % [m, wo, gl]); h.free()
func _rechenzeit() -> void:
	art = "eben"; var h := _neu(); h.tempo = 1.1; var u := INF
	for r in 12:          # die schnellste von zwoelf Runden: was der Rechner nebenbei tut, zaehlt nicht mit
		var t := Time.get_ticks_usec(); for i in 60: h.takt(1.0 / 60.0)
		u = minf(u, (Time.get_ticks_usec() - t) / 60.0)
	ok("Rechenzeit je Bild unter 0,6 ms", u < 600.0, "%.0f us" % u); h.free()
func _klang() -> void:                         ## alle Aufnahmen da, nicht stumm lang, Hecheln laeuft in Schleife
	var da := 0; var lang := []
	for n: String in ["hund_bell_1", "hund_bell_2", "hund_bell_3", "hund_bell_4", "hund_bell_5", "hund_bell_6", "hund_winsel_1", "hund_winsel_2", "hund_winsel_3", "hund_winsel_4", "hund_winsel_5", "hund_hechel"]:
		var k: AudioStream = load("res://assets/audio/fx/%s.ogg" % n); if k: da += 1; lang.append(snappedf(k.get_length(), .01))
	ok("Klaenge da", da == 12 and (load("res://assets/audio/fx/hund_hechel.ogg") as AudioStreamOggVorbis).loop, "%s s" % str(lang))
# ---------------------------------------------------------------- hund.gd
var welt: Welt; var vk: Verkehr
func _welt() -> void:
	if welt: return
	welt = Welt.new(); root.add_child(welt); var l := Leben.new(); vk = Verkehr.new(); l.verkehr = vk; welt.add_child(l); welt.add_child(vk); welt.sys = {ground = Boden.new(), life = l}; root.get_node("Game").world = welt
func _lauf(h: Node3D, sek: float, je := Callable()) -> void:
	h.set_process(false); var dt := 1.0 / 60.0
	for i in int(sek * 60.0):
		if je.is_valid(): je.call(dt, i)
		h._process(dt)
	await process_frame
func _kopfteil() -> void:
	_welt(); var h: Node3D = Hund.baue(welt); await process_frame; await process_frame; h.setze(Vector3.ZERO, 0.0); var z := [0]; h.angekommen.connect(func() -> void: z[0] += 1)
	h.geh(Vector3(3, 0, -4), 1.2); await _lauf(h, 7.0); ok("geh kommt an", z[0] == 1 and h.ort().distance_to(Vector3(3, 0, -4)) < .2 and h.art == "steh", "%.2f m daneben" % h.ort().distance_to(Vector3(3, 0, -4)))
	h.renn(Vector3(20, 0, 10)); await _lauf(h, 6.0); ok("renn kommt an und duckt sich", z[0] == 2 and h.art == "duck" and h.leib.haltung == "duck", "%.2f m daneben" % h.ort().distance_to(Vector3(20, 0, 10)))
	var w := Node3D.new(); welt.add_child(w); w.global_position = Vector3(20, 0, 10); h.folge(w); var ab := [0.0]
	await _lauf(h, 12.0, func(dt: float, i: int) -> void: w.rotation.y = sin(i * .004) * .8; w.global_position += w.global_basis * Vector3(0, 0, -1.25 * dt); if i > 240: ab[0] = maxf(ab[0], (h.ort() - w.global_transform * h._vs).length()))
	ok("folgt neben dem Menschen", ab[0] < .6, "hoechstens %.2f m vom Platz" % ab[0]); await _lauf(h, 3.0); ok("bleibt mit ihm stehen", h.tempo < .02)
	h.beruhigt(.05); h.versteck(w); await _lauf(h, 5.0); var lo: Vector3 = w.global_transform.affine_inverse() * h.ort(); ok("versteckt sich dahinter", lo.z > .4 and absf(lo.x) < .4 and h.leib.zitter > .3, "%s" % lo)
	h.beruhigt(1.0); h.streichel(true); await _lauf(h, 5.0); ok("streicheln: sitzt, wedelt, hechelt", h.leib.haltung == "sitz" and h.leib.freude > .8 and h.leib.hechel > .5); var ho: Vector3 = h.hand_ort(); ok("Hand oben auf dem Kopf", ho.y > .55 and ho.y < .95 and ho.distance_to(h.kopf().origin) < .16, "%.2f m hoch" % ho.y)
	h.queue_free(); w.queue_free(); await process_frame
func _ausweichen() -> void:
	_welt(); var knapp := 9.0; var schlimm := ""; var n := 0; var weit := 0.0
	for tempo: float in [3.0, 8.0, 14.0, 22.0, 33.0]: for seite: float in [-.5, -.1, 0.0, .3, .7]: for was: String in ["steh", "sitz", "duck", "geh", "folge", "streichel"]:
		var h: Node3D = Hund.new(); welt.add_child(h); h.set_process(false); h.leib.bauen(); h.setze(Vector3(seite, 0, 0), randf() * TAU); var w := Node3D.new(); welt.add_child(w); w.global_position = h.global_position
		match was:
			"geh": h.geh(Vector3(0, 0, -6), 1.2)
			"folge": h.folge(w)
			"streichel": h.streichel(true)
			_: h.call(was)
		var p := Vector2(0, tempo * 2.2 + 4.0); var auto := n % 2 == 1; var br := .95 if auto else .40; var la := 4.2 if auto else 1.9; var min_ := 9.0
		for i in int((p.y * 2.0) / tempo * 60.0):
			p.y -= tempo / 60.0; vk.hindernisse = [] if auto else [[p, Vector2(0, -tempo), .75, 0.0, 0, false, false]]; vk.wagen = [Wagen.new(Vector3(p.x, 0, p.y), tempo)] if auto else []
			if i % 3 == 0 or true: h._process(1.0 / 60.0)
			var vorn := p.y - (2.1 if auto else .9); var q: Vector3 = h.global_position; if q.z > vorn - .3 and q.z < vorn + la + .3: min_ = minf(min_, absf(q.x - p.x) - br)
		n += 1; if min_ < knapp: knapp = min_; schlimm = "%s bei %.0f m/s, Versatz %.1f, %s" % [was, tempo, seite, "Auto" if auto else "Moped"]
		weit = maxf(weit, h.global_position.distance_to(Vector3(seite, 0, 0)) if was in ["steh", "sitz"] else 0.0); h.free(); w.free()
	vk.hindernisse = []; vk.wagen = []; ok("weicht allen Fahrzeugen aus (%d Faelle)" % n, knapp > .12, "knappster Abstand Koerpermitte zur Karosserie %.2f m (%s), laeuft hoechstens %.1f m weg" % [knapp, schlimm, weit])
func _mauer() -> void:                         ## Hund auf dem Gehweg, links oder rechts dicht daneben eine Hauswand: er weicht aus und geht nie in die Wand
	_welt(); var min_ := 9.0; var wand := 9.0; var n := 0; var wo := ""; var rueber := 0
	for se: float in [-1.0, 1.0]:
		var k := StaticBody3D.new(); k.collision_layer = 2; var f := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1, 6, 80); f.shape = b; k.add_child(f); welt.add_child(k); k.global_position = Vector3(se * 1.6, 1, 0)      # Wandflaeche bei 1,10 m
		await physics_frame; await physics_frame
		for tempo: float in [4.0, 12.0, 25.0]: for x: float in [.45, .15, -.15, -.6]:      # Mitte des Mopeds, von der Hundelinie aus zur Strasse hin gemessen
			var h: Node3D = Hund.new(); welt.add_child(h); h.set_process(false); h.leib.bauen(); h.setze(Vector3.ZERO, 0.0); h.steh(); var p := Vector2(x * se, tempo * 2.2 + 4.0)
			for i in int(p.y * 2.0 / tempo * 60.0):
				p.y -= tempo / 60.0; vk.hindernisse = [[p, Vector2(0, -tempo), .75, 0.0, 0, false, false]]; h._process(1.0 / 60.0); var q: Vector3 = h.global_position; wand = minf(wand, 1.10 - q.x * se)
				if q.z > p.y - 1.2 and q.z < p.y + 1.3: var d := absf(q.x - p.x) - .40; if d < min_: min_ = d; wo = "%.0f m/s, Moped %.2f m vor der Wand" % [tempo, 1.10 - x]
				if x < -.1 and q.x * se < x and q.z < p.y: rueber += 1; p.y = -99.0; break
				if i % 20 == 0: await physics_frame
			n += 1; h.free()
		k.free(); await physics_frame
	vk.hindernisse = []; ok("Wand daneben (%d Faelle)" % n, min_ > .30 and wand > .15 and rueber == 0, "knappster Abstand zum Moped %.2f m (%s), Koerpermitte zur Wand %.2f m, %d mal vor dem Moped hinueber" % [min_, wo, wand, rueber])
class Wagen extends RefCounted:
	var p := Vector3.ZERO; var h := Vector2(0, -1); var v := 0.0; var bug := 2.1; var heck := 2.1; var breit := 1.9
	func _init(o: Vector3, t: float) -> void: p = o; v = t
func _netz() -> void:                          ## zwei Hunde: einer denkt, der andere bekommt 7-mal je Sekunde zustand()
	_welt(); var a: Node3D = Hund.baue(welt); var b: Node3D = Hund.baue(welt); await process_frame; await process_frame; a.setze(Vector3.ZERO); b.setze(Vector3.ZERO); b.set_process(false); var ab := [0.0, 0.0]; var bp := [b.global_position]
	a.geh(Vector3(9, 0, -9), 2.4); await _lauf(a, 7.0, func(dt: float, i: int) -> void:
		if i % 9 == 0: b.nimm(a.zustand())
		b._process(dt); ab[0] = maxf(ab[0], a.ort().distance_to(b.ort())); ab[1] = maxf(ab[1], bp[0].distance_to(b.global_position) / dt); bp[0] = b.global_position)
	ok("online: laeuft weich hinterher", ab[0] < 1.0 and ab[1] < 4.5 and b.ort().distance_to(a.ort()) < .08 and b.art == a.art, "hoechstens %.2f m daneben, hoechstens %.1f m/s" % ab); a.queue_free(); b.queue_free()
