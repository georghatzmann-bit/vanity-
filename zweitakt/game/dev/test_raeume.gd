extends SceneTree
## Pruefstand shop/raeume.gd: wer ist der Raum hier, wem gehoert F, wie viele duerfen zugleich im Speicher liegen. Dazu das echte McDonald's in der Gruppe "raum".
##   cd game && godot --headless --path . --script res://dev/test_raeume.gd
class Raum extends Node:
	var o := Vector3.ZERO; var da := false; var drin := false; var meins := false; var gross := 10.0; var wechsel := 0; var R: GDScript
	func _init(n: String, ort: Vector3) -> void: name = n; o = ort; add_to_group("raum")
	func innen(p: Vector3) -> bool: return p.distance_to(o) < gross
	func geladen() -> bool: return da
	func raum_id() -> String: return String(name)
	func raum_name() -> String: return "in " + String(name)
	func klangart() -> String: return ""
	func abstand(p: Vector3) -> float: return maxf(p.distance_to(o) - gross, 0.0)
	func belegt() -> bool: return da
	func besetzt() -> bool: return drin
	func f_meins() -> bool: return meins
	func hinweis() -> Dictionary: return {}
	func druck() -> bool: return false
	func schritt(p: Vector3) -> void:
		if da and R.muss_weg(self, p): da = false; wechsel += 1
		elif not da and R.darf_laden(self, p): da = true; wechsel += 1
var gut := 0; var rot := 0; var R: GDScript
func ok(n: String, w: bool, z := "") -> void:
	if w: gut += 1
	else: rot += 1
	print("  %s %s  %s" % ["gut" if w else "ROT", n, z])
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	await process_frame; var g: Node = root.get_node("Game"); R = load("res://scripts/shop/raeume.gd"); var rr: Array[Raum] = []
	for i in 3: var r := Raum.new("r%d" % i, Vector3(i * 120.0, 0, 0)); r.R = R; root.add_child(r); rr.append(r)
	ok("drinnen im zweiten", R.bei(Vector3(121, 0, 0)) == rr[1]); ok("draussen in keinem", R.bei(Vector3(60, 0, 0)) == null)
	rr[0].meins = true; ok("F: einer von draussen", R.f_geber(Vector3(60, 0, 0)) == rr[0]); rr[1].meins = true; ok("F: der Raum, in dem man steht, geht vor", R.f_geber(Vector3(120, 0, 0)) == rr[1]); rr[0].meins = false; rr[1].meins = false; ok("F: niemand", R.f_geber(Vector3.ZERO) == null)
	for st: String in ["niedrig", "mittel", "hoch"]:
		g.settings.preset = st; var viele := 0; var grenze: int = R.stufe()[2]; var fehlt := 0
		for r in rr: r.da = false; r.wechsel = 0
		for x in range(-300, 560, 2):
			var p := Vector3(x, 0, 30)
			for r in rr: r.schritt(p)
			viele = maxi(viele, rr.filter(func(r: Raum) -> bool: return r.da).size())
			for r in rr: if r.abstand(p) < 25.0 and not r.da: fehlt += 1
		ok("%s: nie mehr als erlaubt im Speicher" % st, viele <= grenze and viele >= mini(grenze, 1), "hoechstens %d von %d" % [viele, grenze]); ok("%s: wer nah ist, ist da" % st, fehlt == 0, str(fehlt)); ok("%s: jeder kommt und geht genau einmal" % st, rr.all(func(r: Raum) -> bool: return r.wechsel == 2), str(rr.map(func(r: Raum) -> int: return r.wechsel)))
	# in der Mitte zwischen zweien hin und her: kein Laden im Wechsel
	g.settings.preset = "niedrig"
	for r in rr: r.da = false; r.wechsel = 0
	for i in 200: for r in rr: r.schritt(Vector3(60.0 + 3.0 * sin(i * .7), 0, 0))
	ok("zwischen zwei Raeumen bleibt es ruhig", rr[0].wechsel + rr[1].wechsel == 1, "%d %d" % [rr[0].wechsel, rr[1].wechsel])
	# wer drin ist, verliert den Raum nie
	for r in rr: r.da = false
	rr[0].da = true; rr[0].drin = true; for r in rr: r.schritt(Vector3(120, 0, 0))
	ok("besetzt bleibt, der andere wartet", rr[0].da and not rr[1].da); rr[0].drin = false; for i in 2: for r in rr: r.schritt(Vector3(120, 0, 0))
	ok("frei: jetzt tauschen sie", not rr[0].da and rr[1].da)
	for r in rr: r.free()
	var m: Node3D = load("res://scripts/shop/mcd.gd").new(); m.selbst = false; root.add_child(m); await process_frame
	ok("McDonald's ist ein Raum", R.alle() == [m] and m.raum_id() == "mcd"); var mitte: Vector3 = m.welt(Vector2(8, 6), 1.0); ok("sein Gastraum ist drin", R.bei(mitte) == m and m.abstand(mitte) == 0.0); ok("die Strasse davor nicht", R.bei(m.welt(Vector2(8, -12), 1.0)) == null and absf(m.abstand(m.welt(Vector2(8, -12), 1.0)) - 12.0) < .1)
	ok("noch nichts im Speicher", not m.belegt() and not m.besetzt()); m.free()
	print("ERGEBNIS raeume: %d gut, %d rot" % [gut, rot]); quit(mini(rot, 1))
