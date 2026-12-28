extends SceneTree
## Pruefung der Tachos ohne Grafik: Zeigerwinkel je Skala, km/h und mph, Wheelie, durchdrehendes Rad, Mitspieler, Kilometerstand, Skala mit Lachgas, freie Sicht in der Lenkeransicht. cd game && godot --headless --path . --script res://dev/test_tacho.gd
const T := preload("res://scripts/bike/tacho_moped.gd"); const Z := preload("res://scripts/bike/bike_state.gd")
class Moped extends Node3D:
	var st: RefCounted = Z.new(); var visual: Node3D; var cfg := {}; var nitro_fill := 0.0
var n := 0; var f := 0; var g: Node
func ok(t: String, b: bool, i := "") -> void: n += 1; f += int(not b); if not b: print("   FEHLER %s  %s" % [t, i])
func _initialize() -> void: _los.call_deferred()
func moped(id: String, teile := {}) -> Moped:
	var m := Moped.new(); root.add_child(m); m.cfg = g.stock_config(id); m.cfg.parts.merge(teile, true); m.visual = load("res://scripts/bike/bike_visual.gd").new(); m.add_child(m.visual); m.visual.setup(id, m.cfg); m.st.elektro = id == "eride"; m.st.contact_f = true; m.st.contact_r = true; m.st.engine_on = true; return m
func fahre(m: Moped, kmh: float, nick := 0.0, schlupf := 0.0) -> void:
	var v := kmh / 3.6; m.st.velocity = Vector3(0, 0, -v); m.st.pitch = nick; m.st.transform = Transform3D(Basis(Vector3.RIGHT, nick), Vector3.ZERO); m.st.speed = v * cos(nick) if nick <= .5 else v; m.st.spin_r = schlupf
	for i in 150: m.visual.update_state(m.st, 1.0 / 60.0)
func _koerper(Sicht: GDScript, h: Node3D, cg: Node, id: String, l: String) -> void:
	for w: String in ["sitzt", "vorn", "schnell_vorn", "kurve_vorn", "lenker_voll"]: Sicht.setzt(h, w); Sicht.miss(h, cg, "lenker"); var f: int = Sicht.fahrer(h, cg); ok("%s mit %s, %s: Fahrer nicht im Bild" % [id, l, w], f <= 3, "%d %%" % f)
func wert(m: Moped, k: String) -> Variant: return (m.visual.mats.tacho as ShaderMaterial).get_shader_parameter(k)
## Zeigerwinkel zurueck in Tempo: 0 = unten links (-130 Grad), Ende = +130 Grad, so zeichnet der Shader die Teilung
func zeiger(m: Moped) -> float:
	var k: Node3D = m.visual.kn.speedo_nadel; var b: Basis = (m.visual._ruhe.speedo_nadel as Transform3D).basis.inverse() * k.basis; var w := rad_to_deg(b.get_euler().y); return (130.0 - w) / 260.0 * float(wert(m, "skala"))
func _los() -> void:
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); var Bild: GDScript = load("res://scripts/ui/tacho.gd"); var alle: Dictionary = g.catalog.bikes
	for metrisch: bool in [true, false]:
		g.settings.metric = metrisch; var e := 3.6 if metrisch else 2.236936; print("== ", "km/h" if metrisch else "mph")
		for id: String in alle:
			if not ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % id): continue
			var m := moped(id); var h: Control = Bild.new(300.0); root.add_child(h)
			for kmh: float in [0.0, 5.0, 37.0, 50.0, 64.0, 88.0]:
				fahre(m, kmh); for i in 90: h.aktualisiere(m, 1.0 / 60.0)
				var soll := kmh / 3.6 * e; ok("%s %d: Zahl am Moped" % [id, kmh], absf(m.visual.tacho.zahl - soll) <= .58, "%d statt %.1f" % [m.visual.tacho.zahl, soll]); ok("%s %d: Bild = Moped" % [id, kmh], h.zahl == m.visual.tacho.zahl, "%d / %d" % [h.zahl, m.visual.tacho.zahl])
				ok("%s %d: Tempo im Bild" % [id, kmh], absf(h.kmh - soll) < .3, "%.1f statt %.1f" % [h.kmh, soll])          # seit 0.2.2 steht im Bild nur die Zahl, kein Zeiger mehr (Entwurf A): geprueft wird der Wert dahinter, gleiche Toleranz
				if T.DISPLAY.has(id): ok("%s %d: Display" % [id, kmh], int(wert(m, "zahl")) == m.visual.tacho.zahl and bool(wert(m, "meilen")) == not metrisch)
				elif m.visual.kn.has("speedo_nadel"): var a := zeiger(m); ok("%s %d: Zeigerwinkel" % [id, kmh], absf(a - minf(soll, float(wert(m, "skala")) * 1.03)) < .9, "%.2f statt %.2f, Ende %s" % [a, soll, wert(m, "skala")])
			fahre(m, 40.0, .45); ok(id + ": Wheelie flach zeigt Fahrtempo", m.visual.tacho.zahl == roundi(40.0 / 3.6 * e), str(m.visual.tacho.zahl)); fahre(m, 40.0, 1.2); ok(id + ": Wheelie steil", m.visual.tacho.zahl == roundi(40.0 / 3.6 * e), str(m.visual.tacho.zahl))
			m.st.speed = 40.0 / 3.6 * cos(1.2); for i in 60: m.visual.update_state(m.st, 1.0 / 60.0)          # so kommt es vom Mitspieler an
			ok(id + ": Mitspieler im Wheelie", m.visual.tacho.zahl == roundi(40.0 / 3.6 * e), str(m.visual.tacho.zahl))
			fahre(m, 20.0, 0.0, 10.0); ok(id + ": durchdrehendes Rad, Zahl im Bild bleibt Fahrtempo", m.visual.tacho.zahl == roundi(20.0 / 3.6 * e)); ok(id + ": durchdrehendes Rad am Moped", m.visual.tacho.zahl_rad == (roundi(20.0 / 3.6 * e) if id in ["beta", "ninja", "r125"] else roundi((20.0 / 3.6 + 10.0) * e)), str(m.visual.tacho.zahl_rad))          # Beta, Ninja und R125 messen vorn (tacho_moped.gd)
			fahre(m, 40.0, 0.0, .6); ok(id + ": normaler Schlupf zaehlt nicht", m.visual.tacho.zahl_rad == m.visual.tacho.zahl); m.queue_free(); h.queue_free(); await process_frame
	g.settings.metric = true; print("== Skala nach Umbau"); var zyl := {}; for p: Dictionary in g.catalog.parts: if p.slot in ["zylinder", "auspuff", "ritzel", "motor", "extra"]: zyl.get_or_add(p.slot, []).append(p.id)
	for id: String in ["s51", "s50", "schwalbe", "sr50", "star", "habicht", "s51e"]:
		for z: String in zyl.zylinder:
			var c: Dictionary = g.stock_config(id); c.parts.zylinder = z; var vm := preload("res://scripts/bike/dyno.gd").vmax(preload("res://scripts/bike/engine.gd").params(c)) * 3.6; var s := T.skala(c); ok("%s mit %s: Skala reicht" % [id, z], s >= vm or s >= 320.0, "%.0f auf %.0f" % [vm, s])
	print("== Skala mit Lachgas"); var Dy := preload("res://scripts/bike/dyno.gd"); var Mo := preload("res://scripts/bike/engine.gd"); var rng := RandomNumberGenerator.new(); rng.seed = 11; var knapp := 0.0
	for id: String in ["s51", "s50", "schwalbe", "sr50", "star", "habicht", "s51e"]:
		for i in 40:
			var c: Dictionary = g.stock_config(id); for p: Dictionary in g.catalog.parts: if id in p.get("fits", []) and p.slot != "extra" and rng.randf() < .12: c.parts[p.slot] = p.id
			c.parts.extra = "ext_nitro2" if i % 2 else "ext_nitro"; var vn := Dy.vmax(Mo.params(c), 1.0) * 3.6; var s := T.skala(c); knapp = maxf(knapp, vn / s); ok("%s Umbau %d mit Lachgas: Skala reicht" % [id, i], vn <= s, "%.0f auf %.0f" % [vn, s])
	print("   vollster Zeigerausschlag %.0f %% des Blatts" % (knapp * 100.0))
	print("== Skala bergab"); knapp = 0.0          # 8 % Gefaelle, 400 m, Vollgas im letzten Gang, Lachgas die ersten 90 m
	for i in 210:
		var id: String = ["s51", "s50", "schwalbe", "sr50", "star", "habicht", "s51e"][i % 7]; var c: Dictionary = g.stock_config(id); for p: Dictionary in g.catalog.parts: if id in p.get("fits", []) and rng.randf() < .3: c.parts[p.slot] = p.id
		var q := Mo.params(c); var ue: float = float(q.gaenge[-1]) * float(q.end); var v := Dy.vmax(q, 1.0); var hoch := v; var weg := 0.0; var ma := float(q.masse) + Dy.FAHRER; if v < 8.0: continue
		while weg < 400.0:
			var u := v / float(q.rad_h) * ue * 9.5492966; var zug := Dy.force(q, Mo.full(q, u) * (float(q.nitro_x) if weg < 90.0 else 1.0), ue) if u < float(q.n_max) else 0.0; v += (zug - Dy.resist(q, v, ma) + ma * Dy.G * .08) / ma * .05; weg += v * .05; hoch = maxf(hoch, v)
		var s := T.skala(c); knapp = maxf(knapp, hoch * 3.6 / s); ok("%s Umbau %d bergab: Skala reicht" % [id, i], hoch * 3.6 <= s * 1.03, "%.0f auf %.0f" % [hoch * 3.6, s])
	print("   vollster Zeigerausschlag %.0f %% des Blatts" % (knapp * 100.0))
	print("== Lenkeransicht: Tacho frei"); var Sicht: GDScript = load("res://dev/tacho_sicht.gd"); var cg: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(cg)
	for id: String in Sicht.mopeds(g):
		for l: String in Sicht.lenker(g, id): var hh: Node3D = Sicht.halter(root, g, id, {lenker = l}); var e: Dictionary = Sicht.miss(hh, cg, "lenker"); ok("%s mit %s: Tacho frei" % [id, l], e.frei >= 90 and e.unten >= -1.0, str(e)); _koerper(Sicht, hh, cg, id, l); hh.queue_free(); await process_frame
	cg.queue_free()
	var best := {}; var spitze := 0.0; for zy: Dictionary in g.catalog.parts:          # staerkster Umbau: zu jedem Zylinder die besten anderen Teile (der Zylinder setzt die Grenze, Teil fuer Teil von der Serie aus bliebe er stehen)
		if zy.slot != "zylinder" or not "s51" in zy.get("fits", []): continue
		var hier := {zylinder = zy.id}; var top := 0.0
		for sl: String in ["auspuff", "vergaser", "zuendung", "membran", "luftfilter", "ritzel", "auspuff", "vergaser", "ritzel"]:
			for p: Dictionary in g.catalog.parts:
				if p.slot != sl or not "s51" in p.get("fits", []): continue
				var c: Dictionary = g.stock_config("s51"); c.parts.merge(hier, true); c.parts[sl] = p.id; var vm := preload("res://scripts/bike/dyno.gd").vmax(preload("res://scripts/bike/engine.gd").params(c)); if vm > top: top = vm; hier[sl] = p.id
		if top > spitze: spitze = top; best = hier
	var m2 := moped("s51", best); var vm2 := preload("res://scripts/bike/dyno.gd").vmax(preload("res://scripts/bike/engine.gd").params(m2.cfg)) * 3.6; print("S51 ", best, ": %.0f km/h, Skala bis %.0f" % [vm2, m2.visual.tacho.ende]); ok("Skala nach Umbau groesser", m2.visual.tacho.ende >= vm2 and m2.visual.tacho.ende > 100.0)
	for x: float in [30.0, 95.0, vm2]: fahre(m2, x); print("   Tempo %.1f  Zeiger %.1f  Zahl %d" % [x, zeiger(m2), m2.visual.tacho.zahl]); ok("Zeiger nach Umbau", absf(zeiger(m2) - x) < .9)
	m2.queue_free()
	print("== Kilometer"); g.state.bikes.s51 = g.stock_config("s51"); g.state.current = "s51"; var m3 := moped("s51"); g.player = m3; m3.visual.setup("s51", m3.cfg); var k0: float = m3.visual.tacho.km; m3.visual.tacho.neu(m3.visual, m3.cfg); fahre(m3, 72.0); fahre(m3, 72.0); ok("Kilometer laufen", absf(m3.visual.tacho.km - k0 - .1) < .002, "%.4f" % (m3.visual.tacho.km - k0)); ok("Kilometer im Spielstand", absf(float(g.state.bikes.s51.get("km", 0.0)) - m3.visual.tacho.km) < .03, str(g.state.bikes.s51.get("km")))
	var k1: float = g.state.bikes.s51.km; m3.visual.setup("schwalbe", g.stock_config("schwalbe")); m3.visual.setup("s51", m3.cfg); ok("Kilometer nach Neuladen", absf(m3.visual.tacho.km - k1) < .001, "%s / %s" % [m3.visual.tacho.km, k1])
	print("%d Pruefungen, %d Fehler" % [n, f]); quit(mini(f, 100))
