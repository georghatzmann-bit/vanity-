extends RefCounted
## Sichtbare Dinge rund um die Auftraege: Ladung auf dem Gepaecktraeger, abgelegte Ware vor der Tuer, geworfene Zeitung, Wracks.
##   anbauen(player, art, gepaeck) -> Node3D|null · ablegen(parent, art, ort, haus) · zeitung() -> Node3D · wrack(cfg, zustand) -> Node3D · ding(name) -> ArrayMesh · material(rost) -> ShaderMaterial
const Formen := preload("res://scripts/jobs/marker_formen.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
static var _mesh := {}
static var _mat := {}
const PAPPE := Color("#b98a58"); const PAPPE2 := Color("#a57843"); const BAND := Color("#d9b67c"); const PAPIER := Color("#e9e5da"); const TINTE := Color("#33363c"); const BRAUN := Color("#a9804f"); const STAHL := Color("#b9c0c6"); const GUMMI := Color("#232427")

static func material(rost := 0.0) -> ShaderMaterial:
	var k := snappedf(rost, .25)
	if not _mat.has(k): var m := ShaderMaterial.new(); m.shader = load("res://scripts/jobs/ding.gdshader"); m.set_shader_parameter("rost", k); _mat[k] = m
	return _mat[k]

static func knoten(name_: String, sicht := 90.0, rost := 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = ding(name_); m.material_override = material(rost); m.visibility_range_end = sicht; m.visibility_range_end_margin = 6.0; m.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF; return m

## Ursprung = Mitte der Unterseite
static func ding(n: String) -> ArrayMesh:
	if _mesh.has(n): return _mesh[n]
	var b := Formen.new(); b.st.begin(Mesh.PRIMITIVE_TRIANGLES); b.x = Transform3D()
	match n:
		"paket":
			b.kiste(Vector3(0, .13, 0), Vector3(.36, .26, .28), PAPPE, .006, .06); b.kiste(Vector3(0, .13, 0), Vector3(.055, .2615, .2815), BAND, .003, .72); b.kiste(Vector3(0, .13, 0), Vector3(.3612, .2612, .004), PAPPE2, .001, .05)
			b.kiste(Vector3(.10, .2595, .06), Vector3(.11, .003, .085), PAPIER, .001, .35); for i in 3: b.kiste(Vector3(.085, .2612, .035 + i * .016), Vector3([.06, .07, .04][i], .0012, .005), TINTE, .0004, .2)
			for i in 9: b.kiste(Vector3(.07 + i * .0072, .2612, .088), Vector3(.0022 + .0016 * (i % 3), .0012, .014), TINTE, .0003, .2)
			b.kiste(Vector3(-.105, .13, .1405), Vector3(.09, .055, .002), Color("#d23b2e"), .0008, .4); b.kiste(Vector3(-.105, .13, .1417), Vector3(.07, .008, .0014), PAPIER, .0004, .3); b.kiste(Vector3(-.105, .145, .1417), Vector3(.05, .008, .0014), PAPIER, .0004, .3)
		"getraenke":
			var f := Color("#1f5fae"); b.kiste(Vector3(0, .012, 0), Vector3(.40, .024, .30), f.darkened(.25), .006, .45)
			for s: float in [-1.0, 1.0]: b.kiste(Vector3(0, .075, s * .144), Vector3(.40, .10, .012), f, .005, .5); b.kiste(Vector3(0, .215, s * .144), Vector3(.40, .05, .014), f, .006, .5); b.kiste(Vector3(s * .194, .075, 0), Vector3(.012, .10, .30), f, .005, .5); b.kiste(Vector3(s * .194, .222, 0), Vector3(.014, .036, .30), f, .006, .5); b.kiste(Vector3(0, .078, s * .1505), Vector3(.20, .06, .002), PAPIER, .001, .4)
			for s: float in [-1.0, 1.0]: for t: float in [-1.0, 1.0]: b.kiste(Vector3(s * .186, .12, t * .136), Vector3(.03, .24, .03), f, .007, .5)
			for i in 4: for k in 3:
				var o := b.x; b.x = o.translated_local(Vector3((i - 1.5) * .092, .024, (k - 1) * .092)); var g := Color("#2c5a34") if (i * 3 + k) % 5 else Color("#6b3f16")
				b.dreh([[.001, 0], [.034, 0], [.036, .006], [.036, .165], [.030, .195], [.016, .225], [.0135, .262], [.001, .262]], g, .97, 14); b.dreh([[.0365, .06], [.0365, .13]], PAPIER, .4, 14); b.dreh([[.001, .272], [.012, .272], [.0155, .268], [.0155, .256], [.001, .256]], Color("#c9a53a"), .8, 12); b.x = o
		"pizza":                                                      # zwei Pizzaschachteln in roter Warmhaltetasche
			var r := Color("#b8261f"); b.kiste(Vector3(0, .085, 0), Vector3(.40, .17, .40), r, .022, .22); b.kiste(Vector3(0, .172, 0), Vector3(.36, .008, .36), r.darkened(.2), .003, .2); b.kiste(Vector3(0, .055, 0), Vector3(.403, .022, .403), Color("#d8dadb"), .003, .86)
			b.kiste(Vector3(0, .085, .2005), Vector3(.22, .012, .004), GUMMI, .001, .4); for s: float in [-1.0, 1.0]: b.rohr(PackedVector3Array([Vector3(s * .09, .176, -.10), Vector3(s * .09, .205, -.06), Vector3(s * .09, .205, .06), Vector3(s * .09, .176, .10)]), .008, GUMMI, .3)
		"tuete", "burger", "doener":
			var c := {tuete = Color("#c49a63"), burger = Color("#d8b27a"), doener = Color("#e6e2d6")}[n] as Color
			b.platte(Formen.aus([-.085, 0, .085, 0, .092, .20, .083, .235, .05, .245, -.05, .24, -.085, .23, -.092, .20]), -.052, .052, c, .010, .12); b.kiste(Vector3(0, .232, .0), Vector3(.165, .02, .035), c.darkened(.12), .004, .1); b.kiste(Vector3(0, .115, .0525), Vector3(.07, .07, .002), {tuete = Color("#8a5a2c"), burger = Color("#c8321f"), doener = Color("#c8321f")}[n], .001, .3)
			if n == "burger": var o := b.x; b.x = o.translated_local(Vector3(.135, 0, 0)); b.dreh([[.001, 0], [.030, 0], [.041, .13], [.001, .13]], PAPIER, .5, 18); b.dreh([[.001, .142], [.030, .142], [.044, .134], [.044, .126], [.001, .126]], Color("#f4f4f2"), .85, 18); b.rohr(PackedVector3Array([Vector3(0, .13, 0), Vector3(.012, .20, .004)]), .004, Color("#d23b2e"), .6); b.x = o
		"apotheke":
			b.platte(Formen.aus([-.09, 0, .09, 0, .098, .22, .09, .25, -.09, .25, -.098, .22]), -.045, .045, PAPIER, .010, .35); b.kiste(Vector3(0, .13, .0455), Vector3(.09, .028, .003), Color("#2a9c58"), .001, .5); b.kiste(Vector3(0, .13, .0455), Vector3(.028, .09, .003), Color("#2a9c58"), .001, .5)
		"blumen":
			var o := b.x; b.x = o * Transform3D(Basis(Vector3.RIGHT, -.35), Vector3(0, .02, .05)); b.dreh([[.022, 0], [.030, .06], [.085, .30], [.088, .31]], Color("#e6d9c2"), .35, 20); b.dreh([[.028, .06], [.034, .075], [.030, .09]], Color("#c2407a"), .8, 18); var rn := RandomNumberGenerator.new(); rn.seed = 8
			for i in 15: var w := i * 2.4; var r := sqrt(i / 15.0) * .078; var p := Vector3(cos(w) * r, .315 + .03 * (1.0 - r / .08) + rn.randf() * .02, sin(w) * r); var c := [Color("#d6225a"), Color("#f2a0b8"), Color("#f6f1e6"), Color("#e8a42a")][i % 4] as Color; b.kugel(p + Vector3.UP * .008, .009, Color("#f0c83c") if i % 4 == 2 else c.darkened(.25), .2); for k in 5: b.kugel(p + Vector3(cos(k * 1.257) * .013, .0, sin(k * 1.257) * .013), .014, c, .25, Vector3(1, .7, 1))
			for i in 9: var w := i * .7; b.platte(Formen.aus([0, .27, .02, .31, .0, .36, -.02, .31]), -.004 + sin(w) * .06, .0 + sin(w) * .06, Color("#3f7a35"), .001, .4)
			b.x = o
		"torte":
			b.kiste(Vector3(0, .11, 0), Vector3(.32, .22, .32), Color("#f1eee8"), .008, .35); b.kiste(Vector3(0, .222, 0), Vector3(.325, .02, .325), Color("#f1eee8"), .006, .35); b.kiste(Vector3(0, .12, 0), Vector3(.022, .226, .326), Color("#d85a8c"), .003, .82); b.kiste(Vector3(0, .12, 0), Vector3(.326, .226, .022), Color("#d85a8c"), .003, .82)
			for s: float in [-1.0, 1.0]:
				var p := PackedVector3Array(); for i in 13: var w := TAU * i / 12; p.append(Vector3(s * (.045 - .045 * cos(w)), .243 + .025 * sin(w) * (.6 + .4 * absf(sin(w * .5))) + .012, .018 * sin(w)))
				b.rohr(p, .007, Color("#d85a8c"), .82)
		"eilkurier", "ersatzteil":
			b.kiste(Vector3(0, .085, 0), Vector3(.30, .17, .20), PAPPE2, .006, .06); b.kiste(Vector3(0, .085, 0), Vector3(.302, .05, .202), Color("#e0a91c"), .002, .5); b.kiste(Vector3(.0, .1712, .0), Vector3(.10, .002, .07), PAPIER, .0008, .3); for i in 6: b.kiste(Vector3(-.125 + i * .05, .085, .1016), Vector3(.02, .05, .001), TINTE, .0003, .4)
		"zeitung":                                                     # gerollt, mit Gummi
			var sp := PackedVector2Array(); for i in 44: var w := TAU * i / 14.0; var r := .010 + i * .00062; sp.append(Vector2(cos(w) * r, sin(w) * r))
			var o := b.x; b.x = o * Transform3D(Basis(Vector3.UP, PI * .5), Vector3(0, .038, 0)); var dick := Geometry2D.offset_polyline(sp, .0021, Geometry2D.JOIN_ROUND, Geometry2D.END_BUTT); for d in dick: if d.size() > 3 and not Geometry2D.is_polygon_clockwise(d): b.platte(d, -.155, .155, PAPIER, .0006, .1)
			b.x = o * Transform3D(Basis(Vector3.BACK, PI * .5), Vector3(.155, .038, 0)); b.dreh([[.0375, 0], [.0378, .31]], PAPIER, .12, 24); b.dreh([[.0383, .145], [.0395, .149], [.0383, .153]], Color("#b8392b"), .5, 20)
			for i in 14: var w := .4 + (i % 7) * .16; var y := .02 + (i / 7) * .17; var q := b.x; b.x = q * Transform3D(Basis(Vector3.UP, w), Vector3.ZERO); b.kiste(Vector3(0, y + .045, .0379), Vector3(.0032, .085, .0012), TINTE.lightened(.25), .0002, .1); b.x = q
			b.x = o
		"bund":                                                        # Zeitungsbuendel auf dem Traeger
			for i in 7: b.kiste(Vector3([.0, .004, -.003, .002, -.004, .003, 0][i], .012 + i * .021, [0, -.003, .002, .004, -.002, 0, .002][i]), Vector3(.30, .020, .21), PAPIER.darkened(.04 * (i % 3)), .006, .1)
			b.kiste(Vector3(0, .1495, -.07), Vector3(.24, .002, .028), TINTE, .0006, .15); b.kiste(Vector3(-.06, .1495, .03), Vector3(.12, .002, .09), Color("#7d8894"), .0006, .15); for i in 5: b.kiste(Vector3(.075, .1495, -.01 + i * .02), Vector3(.10, .0014, .006), TINTE.lightened(.4), .0004, .1)
			b.kiste(Vector3(0, .075, 0), Vector3(.012, .156, .22), Color("#2d3b4d"), .003, .6); b.kiste(Vector3(0, .075, 0), Vector3(.31, .156, .012), Color("#2d3b4d"), .003, .6)
		"gurt":
			b.rohr(PackedVector3Array([Vector3(-.10, 0, .0), Vector3(-.19, .10, .0), Vector3(-.17, .25, 0), Vector3(0, .272, 0), Vector3(.17, .25, 0), Vector3(.19, .10, 0), Vector3(.10, 0, 0)]), .0065, GUMMI, .3)
	_mesh[n] = b.st.commit(); return _mesh[n]

const AUF := {paket = "paket", getraenke = "getraenke", pizza = "pizza", doener = "tuete", burger = "burger", broetchen = "paket", zeitung = "bund", apotheke = "apotheke", blumen = "blumen", torte = "torte", eilkurier = "eilkurier", ersatzteil = "ersatzteil"}
const HOCH := {getraenke = .285, paket = .262, pizza = .18, bund = .155, torte = .235, eilkurier = .172, ersatzteil = .172}

## Ware sichtbar auf den Traeger schnallen. In Koffer und Lieferbox liegt sie innen.
static func anbauen(player: Node3D, art: String, gepaeck: String) -> Node3D:
	var v: Variant = player.get("visual"); if not is_instance_valid(v) or gepaeck in ["koffer", "lieferbox"] or not AUF.has(art): return null
	var n := Node3D.new(); n.name = "Ladung"; (v as Node3D).add_child(n); var wo := Vector3(0, .815, .86); var m: Node3D = v.marker("anb_gepaeck") if v.has_method("marker") else null
	if m: wo = (v as Node3D).to_local(m.global_position) + Vector3(0, .035, .13)
	elif v.has_method("marker") and v.marker("ik_pass_hand_l"): var q: Vector3 = (v as Node3D).to_local(v.marker("ik_pass_hand_l").global_position); wo = Vector3(0, q.y + .012, q.z + .02)
	if gepaeck == "ohne": wo.y -= .03
	n.position = wo; var d := knoten(AUF[art], 120.0); n.add_child(d); var h: float = HOCH.get(AUF[art], .0)
	if h > .0: for z: float in ([-.09, .09] if h > .2 else [0.0]): var g := knoten("gurt", 60.0); g.scale = Vector3(1.0, h / .272, 1.0); g.position.z = z; n.add_child(g)
	return n

## Ware bleibt vor der Tuer stehen und verschwindet, wenn du lange weg bist.
static func ablegen(parent: Node, art: String, ort: Vector2, haus: Vector2) -> void:
	if not AUF.has(art): return
	var p := Strecke.tuer(haus, ort); if p.distance_to(ort) > 26.0: p = ort + (haus - ort).normalized() * 3.0
	var n := knoten("tuete" if art in ["broetchen", "doener"] else AUF[art], 110.0); parent.add_child(n); n.global_position = Vector3(p.x, Strecke.hoehe(p) + .02, p.y); var r := (ort - p); n.rotation.y = atan2(r.x, r.y) + randf_range(-.4, .4)
	n.get_tree().create_timer(75.0).timeout.connect(func(): if is_instance_valid(n): n.queue_free())

static func zeitung() -> Node3D: return knoten("zeitung", 70.0)

## Unvollstaendiges Moped: gleiche Modelle wie beim Fahren, fehlende Teile ausgeblendet, matt und staubig
static func wrack(cfg: Dictionary, z: float) -> Node3D:
	var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); v.name = "Wrack"; var c := cfg.duplicate(true); c.colors.finish = "matt"; v.setup.call_deferred(c.bike, c)
	(func():
		if not is_instance_valid(v): return
		var kn: Dictionary = v.get("kn"); if v.has_method("parken"): v.parken(true)
		for s: String in cfg.get("fehlt", []):
			for k: String in kn: if k.begins_with(s + "__") and kn[k] is Node3D: kn[k].visible = false
		for l: Node in v.find_children("*", "Light3D", true, false): (l as Light3D).visible = false
		for g: Node in v.find_children("*", "GeometryInstance3D", true, false): (g as GeometryInstance3D).visibility_range_end = 140.0
		v.set_meta("zustand", z)).call_deferred()
	return v
