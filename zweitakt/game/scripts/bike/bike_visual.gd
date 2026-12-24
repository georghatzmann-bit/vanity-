extends Node3D
## Sichtbares Moped (S51, Schwalbe): laedt res://assets/models/mopeds/<bike>.glb, zeigt je Slot genau eine Variante, faerbt und bewegt alles.
## Braucht keine Physik - Garage, Menue und Mehrspieler benutzen dasselbe Skript.
##
##   setup(bike_id, cfg)            cfg = {parts = {slot: teil_id}, colors = {lack, lack2, felge, sitz[, rahmen, motor, feder, finish]}[, design = {farbe, farbe2}]}  (Game.config()); darf beliebig oft gerufen werden
##   update_state(st, dt)           BikeState -> Lenkung, Gabel, Schwinge, Daempfer, Raeder, Tacho, Licht, Pedale, Vibration
##   marker(name) -> Node3D         ik_*, fx_exhaust, light_head, light_tail, cam_fp, speedo ... (passend zur eingebauten Variante; null = gibt es nicht)
##   zeige(slot, variante)          Variante direkt einschalten (Vorschau in der Werkstatt) · farben(colors) nur umfaerben
##   fokus(slot) -> Dictionary      {pos, dist, seite} fuer die Garagenkamera (lokale Koordinaten)
##   kick()                         Kickstarter treten · parken(an) Staender · passagier(an) Fussrasten hinten
const ORT := "res://assets/models/mopeds/"
const SH := "res://shaders/moped_"
const SLOTS := ["zylinder", "vergaser", "luftfilter", "kruemmer", "auspuff", "reifen", "felgen", "gabel", "daempfer", "bremsen", "lenker", "sitzbank", "scheinwerfer", "spiegel", "kotfluegel", "extra", "unterlicht",
	"griffe", "fussrasten", "tacho", "ruecklicht", "blinker", "gepaeck", "kennzeichen", "verkleidung", "spoiler", "buegel", "deko"]   ## fehlt ein Slot im Modell, passiert nichts
const GRUND := {extra = "ohne", unterlicht = "ohne", reifen = "strasse"}
## Reihenfolge wie PAL in blender/moped_kit.py: Farbe (sRGB), Metall | Rauheit, Lage (0 Guss 1 Leder 2 Gummi 3 Kratzer), Staerke, Massstab | Streuung, Kratzer, Schmutz, Glanz
const PALETTE := [
	[Color(.90, .90, .915), 1.0, .055, 3, .0, 1.0, .0, .10, .55, .5],      # chrom
	[Color(.70, .70, .695), 1.0, .40, 0, .34, 2.2, .16, .14, 1.0, .5],   # motor (Alu-Guss)
	[Color(.86, .86, .865), 1.0, .27, 3, .30, 1.0, .10, .22, .8, .5],      # alu
	[Color(.80, .795, .775), 1.0, .30, 3, .2, 1.4, .10, .25, .9, .5],      # stahl (verzinkt)
	[Color(.075, .075, .078), .0, .24, 2, .10, 1.0, .06, .22, .75, .55],   # schwarz (Rahmenlack)
	[Color(.105, .105, .108), .0, .50, 2, .6, 1.6, .16, .10, .8, .45],    # plastik
	[Color(.092, .092, .092), .0, .74, 2, 1.0, 1.0, .22, .06, .95, .40],   # gummi
	[Color(.098, .097, .095), .0, .82, 2, 1.5, 1.2, .25, .04, .85, .35],   # reifen
	[Color(.085, .085, .087), .0, .46, 1, .55, 2.1, .26, .05, .7, .50],       # sitz
	[Color(.86, .86, .865), 1.0, .20, 3, .15, 1.0, .06, .14, .7, .5],      # felge
	[Color(.08, .08, .083), .0, .26, 2, .10, 1.0, .06, .12, .7, .55],      # feder
	[Color(.62, .035, .03), .75, .27, 3, .2, 1.0, .06, .14, .6, .5],       # rot (eloxiert)
	[Color(.90, .895, .87), .0, .20, 2, .0, 1.0, .05, .05, .8, .55],       # keramik
	[Color(.86, .70, .42), 1.0, .28, 3, .2, 1.0, .12, .16, .8, .5],        # messing
	[Color(.76, .74, .71), 1.0, .33, 3, .35, 1.0, .18, .24, .6, .5],       # heiss (Stahlblech roh)
	[Color(.50, .30, .10), .0, .16, 2, .0, 1.0, .05, .05, .3, .60],        # schlauch
	[Color(.96, .97, .98), 1.0, .02, 3, .0, 1.0, .0, .02, .1, .5],         # spiegel
	[Color(.90, .90, .885), .0, .42, 2, .0, 1.0, .05, .05, .4, .45],       # dekorw
	[Color(.03, .16, .56), .65, .22, 3, .0, 1.0, .05, .10, .4, .55],       # nitro
	[Color(.93, .93, .93), .0, .35, 2, .0, 1.0, .05, .05, .3, .5],         # dekor
	[Color(.88, .88, .87), .0, .22, 2, .0, 1.0, .05, .08, .5, .55],        # dekor2
	[Color(.95, .28, .06), .0, .40, 2, .0, 1.0, .0, .0, .0, .4],           # zeiger
	[Color(.22, .45, .60), .0, .06, 2, .0, 1.0, .0, .0, .2, .7],           # glas2
	[Color(.092, .092, .092), .0, .70, 2, .8, 1.0, .20, .05, .9, .40],      # gummi_flex
	[Color(.84, .83, .81), 1.0, .17, 3, .22, 1.0, .08, .14, .5, .5],       # edelstahl (poliert)
	[Color(.73, .69, .64), 1.0, .235, 3, .25, 1.0, .10, .10, .4, .5],      # titan
	[Color(.33, .27, .20), .0, .90, 2, .5, 1.0, .10, .0, .9, .35]]         # hitzeband
const ANBAU := ["griffe", "fussrasten", "tacho", "ruecklicht", "blinker", "gepaeck", "kennzeichen", "verkleidung", "spoiler", "buegel", "deko", "extra"]
const LEUCHT := {blau = Color(.10, .35, 1.0), rot = Color(1.0, .05, .04), gruen = Color(.10, 1.0, .25), lila = Color(.62, .12, 1.0)}
const FOKUS := {                                                          ## lokale Blickpunkte: Ort, Abstand, Seite (+1 rechts)
	zylinder = [Vector3(0, .43, -.10), .75, 1], kolben = [Vector3(0, .43, -.10), .75, 1], kurbelwelle = [Vector3(0, .30, -.05), .8, 1], vergaser = [Vector3(0, .44, .02), .6, -1], luftfilter = [Vector3(0, .45, .08), .7, -1],
	auspuff = [Vector3(.12, .22, .30), 1.25, 1], zuendung = [Vector3(0, .30, -.05), .7, 1], kupplung = [Vector3(0, .30, -.05), .7, -1], getriebe = [Vector3(0, .27, .06), .8, -1], ritzel = [Vector3(.05, .27, .15), .8, 1], kette = [Vector3(.05, .27, .45), .9, 1],
	reifen = [Vector3(0, .27, -.605), 1.05, 1], felgen = [Vector3(0, .27, -.605), 1.05, 1], gabel = [Vector3(0, .55, -.50), 1.15, 1], daempfer = [Vector3(.10, .45, .51), .8, 1], bremsen = [Vector3(0, .27, -.605), .75, 1],
	lenker = [Vector3(0, .98, -.22), 1.05, 1], sitzbank = [Vector3(0, .72, .50), 1.2, 1], scheinwerfer = [Vector3(0, .84, -.45), .85, 1], spiegel = [Vector3(-.28, 1.12, -.22), .8, -1], kotfluegel = [Vector3(0, .45, -.60), 1.3, 1], extra = [Vector3(0, .74, .86), 1.1, 1], unterlicht = [Vector3(0, .22, .0), 1.7, 1], lack = [Vector3(0, .72, -.04), 1.35, 1], lack2 = [Vector3(0, .45, -.60), 1.3, 1], sitz = [Vector3(0, .72, .50), 1.2, 1],
	kruemmer = [Vector3(.06, .27, -.10), .62, 1], griffe = [Vector3(-.30, 1.02, -.20), .62, -1], fussrasten = [Vector3(.13, .25, .13), .6, 1], tacho = [Vector3(.05, .98, -.33), .55, 1], ruecklicht = [Vector3(0, .56, .96), .75, 1], blinker = [Vector3(.10, .58, .92), .95, 1],
	gepaeck = [Vector3(0, .72, .90), 1.1, 1], kennzeichen = [Vector3(0, .42, .97), .8, 1], verkleidung = [Vector3(0, .80, -.40), 1.4, 1], spoiler = [Vector3(0, .85, .95), 1.4, 1], buegel = [Vector3(.10, .35, -.10), 1.1, 1], deko = [Vector3(0, .95, .95), 1.7, 1], design = [Vector3(0, .62, .05), 1.6, 1]}
static var _teile := {}                                                    ## gemeinsam genutzte Texturen/Shader/PackedScenes

var bike := ""
var varianten := {}                                                        ## slot -> sichtbare Variante
var model: Node3D
var kn := {}                                                               ## Knotenname -> Node3D
var mats := {}                                                             ## Materialname -> Material (nur dieses Moped)
var lampe: SpotLight3D
var ruecklicht: OmniLight3D
var unterboden: OmniLight3D
var schatten_scheinwerfer := false                                         ## teuer; Einstellungen "ultra" darf es einschalten
var _ruhe := {}
var _d := {}                                                               ## Daempfer-Masse je Variante
var _t := 0.0
var _phase := 0.0
var _nadel := 0.0
var _vmax := 100.0
var _staender := 1.0
var _staender_ziel := 1.0
var _raste := 0.0
var _raste_ziel := 0.0
var _kick := 0.0
var _gang := 0
var _schalt := 0.0
var _lief := true
var _licht := 0.0
var _brems := 0.0
var _r_schwinge := Vector3(0, -.02, .39)
var _r_vorn := Vector3.ZERO                                                ## Langschwinge vorn (Schwalbe, Star, Habicht): Lager -> Achse
var _dv := {}
var _glut := 0.0                                                          ## Kruemmer: 0 kalt .. 1 glueht
var _glut_mat: ShaderMaterial
var anbau: Node                                                            ## bike_anbau.gd (Teile-Bausatz), falls vorhanden

# ---------------------------------------------------------------- Aufbau
func setup(bike_id: String, cfg: Dictionary) -> void:
	if bike_id != bike or model == null: _laden(bike_id)
	var teile: Dictionary = cfg.get("parts", {})
	for s in SLOTS: zeige(s, _variante(s, teile.get(s, "")))
	farben(cfg.get("colors", {})); _design(_variante("design", teile.get("design", "")), cfg.get("design", {}))
	if anbau == null and ResourceLoader.exists("res://scripts/bike/bike_anbau.gd"):
		var s: GDScript = load("res://scripts/bike/bike_anbau.gd"); if s and s.can_instantiate(): anbau = s.new() as Node; if anbau: add_child(anbau)
	if anbau and anbau.has_method("setup"): anbau.setup(self, cfg)
	_traeger()

## Lachgas und Rakete stehen auf dem Serientraeger: ohne ihn bleibt er stehen, auf Koffer oder Box wandern sie nach oben
func _traeger() -> void:
	var e := str(varianten.get("extra", "ohne")); var k: Node3D = kn.get("extra__" + e); if k == null: return
	k.position = (_ruhe["extra__" + e] as Transform3D).origin; var g := str(varianten.get("gepaeck", "stock")); if g == "stock": return
	if anbau and anbau.has_method("teile"):
		for t: Node3D in anbau.teile("gepaeck"):
			var o := t.get_node_or_null(NodePath(String(t.name) + "__oben")) as Node3D; if o: k.position += Vector3(0, t.position.y + o.position.y - .672, t.position.z + o.position.z - .926); return
	if kn.has("gepaeck__stock"): (kn.gepaeck__stock as Node3D).visible = true

func _laden(id: String) -> void:
	if model: model.queue_free(); model = null
	bike = id; kn.clear(); mats.clear(); _ruhe.clear(); _d.clear(); _dv.clear(); varianten.clear(); _r_vorn = Vector3.ZERO
	var p := ORT + id + ".glb"
	if not ResourceLoader.exists(p): p = ORT + "s51.glb"
	model = (load(p) as PackedScene).instantiate() if ResourceLoader.exists(p) else Node3D.new()
	model.name = "Modell"; add_child(model); _material_bauen()
	for n: Node in model.find_children("*", "Node3D", true, false): kn[String(n.name)] = n; _ruhe[String(n.name)] = (n as Node3D).transform
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D; mi.lod_bias = 2.4                      # Heldenobjekt: feinere Stufen laenger halten
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); var mn := String(m.resource_name) if m else "teil"
			if mats.has(mn): mi.set_surface_override_material(i, mats[mn])
	for v: String in ["stock", "sport", "offroad"]:
		if not kn.has("daempfer__" + v): continue
		var u: Node3D = kn.get("daempfer__%s__u" % v); var f := kn.get("daempfer__%s__f" % v) as MeshInstance3D; var o: Node3D = kn["daempfer__" + v]
		if u == null or f == null or not kn.has("swingarm"): continue
		var L := u.position.length(); var fl := f.get_aabb().size.y
		_d[v] = {L = L, f = fl, unten = (kn.swingarm as Node3D).transform.affine_inverse() * (_im_modell(o) * u.position), winkel = _im_modell(o).basis}
	if kn.has("swing_f") and kn.has("wheel_f"):
		var sw := kn.swing_f as Node3D; _r_vorn = (kn.wheel_f as Node3D).position
		for q: String in ["l", "r"]:
			var o: Node3D = kn.get("daempfer_f__" + q); var u: Node3D = kn.get("daempfer_f__%s__u" % q); var f := kn.get("daempfer_f__%s__f" % q) as MeshInstance3D
			if o and u and f: _dv[q] = {L = u.position.length(), f = f.get_aabb().size.y, unten = sw.transform.affine_inverse() * (o.transform * u.position)}
	if kn.has("wheel_r"): _r_schwinge = (kn.wheel_r as Node3D).position
	_lichter()

func _im_modell(n: Node3D) -> Transform3D:
	var t := n.transform; var p := n.get_parent()
	while p != null and p != model: t = (p as Node3D).transform * t; p = p.get_parent()
	return t

func _variante(slot: String, teil: Variant) -> String:
	var v := ""; var id := str(teil); var g := get_node_or_null("/root/Game") if is_inside_tree() else (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	if g and id != "": v = str(g.part(id).get("visual", ""))
	if v == "" and id != "" and _gibt(slot, id): v = id                     # Vorschau: direkt der Variantenname
	return v if v != "" else str(GRUND.get(slot, "stock"))

func _gibt(slot: String, v: String) -> bool:
	if slot == "felgen" and v in ["schwarz", "gold"] or slot == "unterlicht" and LEUCHT.has(v) or v == "ohne": return true
	for k: String in kn: if k == slot + "__" + v or k.begins_with(slot + "__" + v + "__"): return true
	return slot in ANBAU and _im_satz(slot + "__" + v)

## Steht das Bauteil im Bausatz teile.glb? (Die Namen werden einmal gelesen)
static func _im_satz(n: String) -> bool:
	if not _teile.has("satz"):
		var l := {}; var ps := _res(ORT + "teile.glb") as PackedScene
		if ps:
			var s := ps.get_state()
			for i in s.get_node_count(): var q := String(s.get_node_name(i)).split("__"); if q.size() > 1: l[q[0] + "__" + q[1]] = true
		_teile.satz = l
	return (_teile.satz as Dictionary).has(n)

func zeige(slot: String, v: String) -> void:
	if not _gibt(slot, v): v = str(GRUND.get(slot, "stock"))                 # Bausatz-Teile (teile.glb) zeigt bike_anbau.gd
	varianten[slot] = v; var netz := v
	if slot == "felgen" and v in ["schwarz", "gold"]: netz = "stock"
	if slot == "unterlicht": netz = "ohne" if v == "ohne" else "led"
	for k: String in kn:
		if not k.begins_with(slot + "__"): continue
		var q := k.split("__"); if q.size() == 3 and slot == "daempfer": continue
		(kn[k] as Node3D).visible = q[1] == netz
	if slot in ["kennzeichen", "kotfluegel"] and kn.has("kennzeichen__stock__arm"): (kn["kennzeichen__stock__arm"] as Node3D).visible = varianten.get("kennzeichen", "stock") == "stock" and varianten.get("kotfluegel", "stock") != "stock"   # Halter braucht am kurzen Blech einen Ausleger
	match slot:
		"felgen": _felge_faerben()
		"lenker", "spiegel": _lenker_setzen()
		"kruemmer": _glut_zeigen()
		"unterlicht":
			var an := v != "ohne"; if unterboden: unterboden.visible = an
			if an:
				var c: Color = LEUCHT.get(v, Color(.2, .4, 1)); if unterboden: unterboden.light_color = c
				(mats.unterlicht as StandardMaterial3D).emission = c; (mats.unterlicht as StandardMaterial3D).albedo_color = c * .4
		"zylinder", "auspuff":
			_vmax = 160.0 if str(varianten.get("zylinder", "stock")).to_int() >= 70 else 100.0
			if mats.has("tacho"): (mats.tacho as ShaderMaterial).set_shader_parameter("ausschnitt", Vector4(.5, 1, .5 if _vmax > 101.0 else 0.0, 0))

## Spiegel, Seriengriffe und Lenkerendenblinker wandern mit dem Lenker
func _lenker_setzen() -> void:
	var sf := "" if varianten.get("lenker", "stock") == "stock" else "__" + str(varianten.lenker)
	for a: Array in [["spiegel__stock", "l"], ["spiegel__sport", "l"], ["spiegel__sport__r", "r"]]:
		var m: Node3D = kn.get("anb_spiegel_%s%s" % [a[1], sf]); if m and kn.has(a[0]): (kn[a[0]] as Node3D).position = m.position
	for q: String in ["l", "r"]:
		var h: Node3D = kn.get("ik_hand_%s%s" % [q, sf]); var g: Node3D = kn.get("griffe__stock__" + q); if h and g: g.transform = h.transform
		var e: Node3D = kn.get("anb_blinker_v%s%s" % [q, sf]); var b: Node3D = kn.get("blinker__stock__v" + q); if e and b and kn.has("anb_blinker_v%s__stummel" % q): b.transform = e.transform   # Lenkerendenblinker (Schwalbe, Star, Habicht)

# ---------------------------------------------------------------- Farben und Material
static func _res(pfad: String) -> Resource:
	if not _teile.has(pfad): _teile[pfad] = load(pfad) if ResourceLoader.exists(pfad) else null
	return _teile[pfad]

func _shader(name_: String, werte: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new(); m.shader = _res(SH + name_ + ".gdshader"); for k: String in werte: m.set_shader_parameter(k, werte[k])
	return m

func _material_bauen() -> void:
	var det := _res(ORT + "tex/detail.png"); var dek := _res(ORT + "tex/dekor_%s.png" % bike)
	mats.teil = _shader("teil", {detail = det}); _palette({})
	mats.lack = _shader("lack", {detail = det, dekor = dek, dekor_an = 1.0 if dek else 0.0}); mats.lack2 = _shader("lack", {detail = det, dekor_an = 0.0})
	mats.licht_vorn = _shader("licht", {spiegel = 1.0, schein = Color(1, .92, .78), kraft = 3.2}); mats.licht_hinten = _shader("licht", {kraft = 2.3}); mats.blinker = _shader("licht", {farbe = Color(.95, .36, .02), schein = Color(1, .45, .05), kraft = 3.4})
	mats.glas = _shader("glas", {})
	mats.tacho = _shader("bild", {bild = _res(ORT + "tex/tacho.png"), ausschnitt = Vector4(.5, 1, 0, 0)}); mats.schild = _shader("bild", {bild = _res(ORT + "tex/schild.png"), rauh = .32})
	mats.carbon = _shader("carbon", {})
	var u := StandardMaterial3D.new(); u.emission_enabled = true; u.emission_energy_multiplier = 6.0; mats.unterlicht = u

func _palette(aus: Dictionary) -> void:
	var a := PackedVector4Array(); var b := PackedVector4Array(); var c := PackedVector4Array()
	for i in PALETTE.size():
		var p: Array = (aus.get(i, PALETTE[i]) as Array); var f := (p[0] as Color).srgb_to_linear()
		a.append(Vector4(f.r, f.g, f.b, p[1])); b.append(Vector4(p[2], p[3], p[4], p[5])); c.append(Vector4(p[6], p[7], p[8], p[9]))
	var m := mats.teil as ShaderMaterial; m.set_shader_parameter("pal_a", a); m.set_shader_parameter("pal_b", b); m.set_shader_parameter("pal_c", c)

var _farben := {}
static func _col(v: Variant, sonst: String) -> Color:
	return v if v is Color else Color.from_string(str(v), Color(sonst))

## colors: lack, lack2, felge, sitz als "#rrggbb" oder Color; optional finish = "uni"|"metallic"|"perl"|"matt" (ohne Angabe: Silber/Gold automatisch metallic)
func farben(c: Dictionary) -> void:
	_farben = c
	for k: String in ["lack", "lack2"]:
		if not mats.has(k): continue
		var f := _col(c.get(k, "#7a1f1c" if k == "lack" else "#b9bcc0"), "#7a1f1c"); var art := str(c.get("finish", "")) if k == "lack" else ""
		var m := mats[k] as ShaderMaterial; var grau := f.s < .12 and f.v > .42
		m.set_shader_parameter("farbe", f); m.set_shader_parameter("glimmer", 1.0 if art in ["metallic", "perl"] or (art == "" and grau and f.v < .93) else 0.0); m.set_shader_parameter("matt", 1.0 if art == "matt" else 0.0)
		m.set_shader_parameter("perl", .75 if art == "perl" else 0.0); m.set_shader_parameter("perlfarbe", Color.from_hsv(fposmod(f.h + .28, 1.0), minf(1.0, f.s + .25), clampf(f.v, .35, .8)))
		m.set_shader_parameter("dekor_dunkel", 1.0 if f.get_luminance() > .52 else 0.0)
	_felge_faerben()

func _felge_faerben() -> void:
	if not mats.has("teil"): return
	var aus := {}; var p: Array = PALETTE[9].duplicate(); var v := str(varianten.get("felgen", "stock")); var f := _col(_farben.get("felge", "#d0d0d0"), "#d0d0d0")
	match v:
		"schwarz": p = [Color(.045, .045, .048), .0, .22, 3, .1, 1.0, .06, .12, .8, .6]
		"gold": p = [Color(.90, .66, .27), 1.0, .24, 3, .15, 1.0, .06, .14, .7, .5]
		_:
			if f.s > .12 or f.v < .5: p[0] = f; p[1] = .35 if f.v > .2 else .0; p[2] = .25
			elif v == "alu": p[2] = .27; p[0] = Color(.82, .82, .83)
	aus[9] = p; var s: Array = PALETTE[8].duplicate(); s[0] = _col(_farben.get("sitz", "#171717"), "#171717"); (s[0] as Color).a = 1.0; aus[8] = s
	for k: Array in [["rahmen", 4], ["motor", 1], ["feder", 10]]:            # freiwillige Farben: Rahmen, Motorgehaeuse, Federn
		if str(_farben.get(k[0], "")) == "": continue
		var q: Array = PALETTE[k[1]].duplicate(); var c := _col(_farben[k[0]], "#141414"); q[0] = c
		if k[1] == 1 and (c.s > .12 or c.v < .5): q[1] = .15; q[2] = .38      # Motor lackiert statt roh
		aus[k[1]] = q
	_palette(aus)

## Lackgestaltung ueber UV2: tex/design_<moped>_<variante>.png, sonst tex/design_<variante>.png (R = Farbe 1, G = Farbe 2, B = rau)
func _design(v: String, f: Variant) -> void:
	if not mats.has("lack"): return
	var m := mats.lack as ShaderMaterial; var t: Resource = null; if v != "ohne" and v != "stock": t = _res(ORT + "tex/design_%s_%s.png" % [bike, v]); if t == null: t = _res(ORT + "tex/design_%s.png" % v)
	m.set_shader_parameter("design", t); m.set_shader_parameter("design_an", 1.0 if t else 0.0); var d: Dictionary = f if f is Dictionary else {}
	m.set_shader_parameter("design_f1", _col(d.get("farbe", "#f0f0ec"), "#f0f0ec")); m.set_shader_parameter("design_f2", _col(d.get("farbe2", "#141414"), "#141414"))

# ---------------------------------------------------------------- Lampen
func _lichter() -> void:
	var h: Node3D = kn.get("light_head"); var t: Node3D = kn.get("light_tail")
	if h:
		lampe = SpotLight3D.new(); lampe.light_projector = _res(ORT + "tex/kegel.png") as Texture2D; lampe.spot_angle = 36.0; lampe.spot_range = 48.0; lampe.spot_attenuation = .75; lampe.spot_angle_attenuation = .25; lampe.light_color = Color(1, .93, .80)
		lampe.light_energy = 0.0; lampe.light_specular = .6; lampe.visible = false; lampe.shadow_enabled = false; lampe.distance_fade_enabled = true; lampe.distance_fade_begin = 90.0; lampe.distance_fade_length = 40.0; h.add_child(lampe)
	if t:
		ruecklicht = OmniLight3D.new(); ruecklicht.light_color = Color(1, .06, .03); ruecklicht.omni_range = 2.0; ruecklicht.light_specular = .12; ruecklicht.light_energy = 0.0; ruecklicht.visible = false; ruecklicht.distance_fade_enabled = true; ruecklicht.distance_fade_begin = 45.0; t.add_child(ruecklicht); ruecklicht.position.z = -.14
	unterboden = OmniLight3D.new(); unterboden.omni_range = 1.9; unterboden.omni_attenuation = 1.2; unterboden.light_energy = 2.2; unterboden.position = Vector3(0, .13, .04); unterboden.visible = false; unterboden.distance_fade_enabled = true; unterboden.distance_fade_begin = 50.0; model.add_child(unterboden)

func _licht_setzen(vorn: float, bremse: float) -> void:
	if is_equal_approx(vorn, _licht) and is_equal_approx(bremse, _brems): return
	_licht = vorn; _brems = bremse
	(mats.licht_vorn as ShaderMaterial).set_shader_parameter("an", vorn); (mats.glas as ShaderMaterial).set_shader_parameter("an", vorn); (mats.tacho as ShaderMaterial).set_shader_parameter("an", vorn * .55); (mats.teil as ShaderMaterial).set_shader_parameter("nachtlicht", vorn)
	(mats.licht_hinten as ShaderMaterial).set_shader_parameter("an", vorn * .38 + bremse * 1.4)
	if lampe: lampe.visible = vorn > .01; lampe.light_energy = vorn * (7.5 if varianten.get("scheinwerfer") == "stock" else 10.5); lampe.light_color = Color(1, .93, .80) if varianten.get("scheinwerfer") == "stock" else Color(.90, .95, 1.0); lampe.shadow_enabled = schatten_scheinwerfer
	if ruecklicht: ruecklicht.visible = vorn + bremse > .01 and varianten.get("ruecklicht", "stock") != "ohne"; ruecklicht.light_energy = vorn * .10 + bremse * .42

# ---------------------------------------------------------------- Bewegung
func update_state(st: Variant, dt: float) -> void:
	if st == null or model == null or not kn.has("steer"): return
	_t += dt
	_dreh("steer", Vector3.UP, -float(st.steer))
	var sf := clampf(float(st.susp_f), -.01, .16); var sr := clampf(float(st.susp_r), -.01, .14)
	if _r_vorn != Vector3.ZERO: _dreh("swing_f", Vector3.RIGHT, _schwenk(_r_vorn, sf))
	elif kn.has("fork_lower"): (kn.fork_lower as Node3D).position = (_ruhe.fork_lower as Transform3D).origin + Vector3(0, sf, 0)
	(mats.teil as ShaderMaterial).set_shader_parameter("susp", sf)
	_dreh("wheel_f", Vector3.RIGHT, -float(st.wheel_f)); _dreh("wheel_r", Vector3.RIGHT, -float(st.wheel_r))
	_dreh("swingarm", Vector3.RIGHT, _schwenk(_r_schwinge, sr)); _daempfer()
	# Tacho mit traegem Zeiger
	var z := absf(float(st.speed)) * 3.6; _nadel = lerpf(_nadel, z + (sin(_t * 31.0) * .35 + sin(_t * 17.0) * .3) * clampf(z * .08, 0, 1), 1.0 - exp(-dt * 9.0))
	_dreh("speedo_nadel", Vector3.UP, deg_to_rad(130.0 - 260.0 * clampf(_nadel / _vmax, 0, 1.035)))
	# Pedale, Kick, Schaltung, Staender, Rasten
	var lief := bool(st.engine_on); if lief and not _lief: kick()
	_lief = lief
	if int(st.gear) != _gang: _schalt = -1.0 if int(st.gear) > _gang else 1.0; _gang = int(st.gear)
	_schalt = move_toward(_schalt, 0.0, dt * 6.0); _dreh("gear_lever", Vector3.RIGHT, sin(_schalt * PI) * .16)
	_dreh("brake_pedal", Vector3.RIGHT, -float(st.brake_r) * .14)
	if _kick > 0.0: _kick = maxf(0.0, _kick - dt / .55)
	_dreh("kickstarter", Vector3.RIGHT, -sin(pow(1.0 - _kick, .7) * PI) * 1.05 if _kick > 0.0 else 0.0)
	parken(not lief and absf(float(st.speed)) < .4)
	var h := get_parent(); if h and "has_passenger" in h: passagier(bool(h.has_passenger))
	_klappen(dt); if anbau and anbau.has_method("update_state"): anbau.update_state(st, dt)
	_gluehen(st, dt)
	# Licht
	_licht_setzen(1.0 if bool(st.headlight) else 0.0, 1.0 if bool(st.brake_light) else 0.0)
	(mats.blinker as ShaderMaterial).set_shader_parameter("an", 1.0 if bool(st.crashed) and fmod(_t, .8) < .42 else 0.0)
	# Motor schuettelt: im Leerlauf sichtbar, oben fein
	_phase += float(st.rpm) / 60.0 * TAU * dt
	var amp := 0.0 if not lief else lerpf(.0011, .00035, clampf((float(st.rpm) - 1000.0) / 4500.0, 0, 1))
	model.position = Vector3(sin(_phase * .97 + _t * 41.0) * amp * .45, absf(sin(_phase)) * amp, sin(_phase * 1.03 + 1.3) * amp * .5); model.rotation.z = sin(_phase + _t * 23.0) * amp * .9
	for k: String in ["spiegel__stock", "spiegel__sport", "spiegel__sport__r"]: if kn.has(k) and (kn[k] as Node3D).visible: _dreh(k, Vector3(.7, .2, .7), sin(_phase * 1.01) * amp * 9.0)

## Kruemmer heizt sich bei Vollast auf und kuehlt langsam ab
func _gluehen(st: Variant, dt: float) -> void:
	var ziel := 0.0; if bool(st.engine_on): ziel = clampf(float(st.load) * smoothstep(.45, .95, float(st.rpm) / maxf(float(st.rpm_max), 1000.0)) * 1.15 + float(st.nitro) * .35, 0.0, 1.0)
	var war := _glut; _glut = lerpf(_glut, ziel, 1.0 - exp(-dt * (.22 if ziel > _glut else .13)))
	if (war > .06) != (_glut > .06): _glut_zeigen()
	if _glut > .06 and _glut_mat: _glut_mat.set_shader_parameter("kraft", _glut)

func _glut_zeigen() -> void:
	for k: String in kn:
		if not k.begins_with("kruemmer__"): continue
		var m := kn[k] as MeshInstance3D; if m == null: continue
		if _glut <= .06 or not m.visible: m.material_overlay = null; continue
		if _glut_mat == null: _glut_mat = _shader("glut", {})
		var a: Node3D = kn.get("auslass"); if a and a.get_parent() == m.get_parent(): _glut_mat.set_shader_parameter("mitte", m.transform.affine_inverse() * a.position)
		_glut_mat.set_shader_parameter("kraft", _glut); m.material_overlay = _glut_mat

func _dreh(n: String, achse: Vector3, w: float) -> void:
	var k: Node3D = kn.get(n); if k: k.basis = (_ruhe[n] as Transform3D).basis * Basis(achse.normalized(), w)

## Schwingenwinkel um die lokale X-Achse, damit das Achsende (r ab Lager) um hub steigt
static func _schwenk(r: Vector3, hub: float) -> float:
	var R := Vector2(r.z, r.y).length(); if R < .001: return 0.0
	var a := asin(clampf((r.y + hub) / R, -.95, .95)); if r.z < 0.0: a = (PI if r.y >= 0.0 else -PI) - a
	return atan2(r.y, r.z) - a

func _daempfer() -> void:
	for q: String in _dv: _federbein("daempfer_f__" + q, _dv[q], kn.swing_f as Node3D)
	var v := str(varianten.get("daempfer", "stock")); if not _d.has(v) or not kn.has("swingarm"): return
	_federbein("daempfer__" + v, _d[v], kn.swingarm as Node3D)

func _federbein(n: String, d: Dictionary, schwinge: Node3D) -> void:
	var o: Node3D = kn[n]; var r := o.position - schwinge.transform * (d.unten as Vector3); r.x = 0; var L := r.length()
	var y := r / L; o.basis = Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y)); (kn[n + "__u"] as Node3D).position = Vector3(0, -L, 0)
	(kn[n + "__f"] as Node3D).scale = Vector3(1, clampf((float(d.f) + L - float(d.L)) / float(d.f), .3, 1.2), 1)

func _klappen(dt: float) -> void:
	_staender = move_toward(_staender, _staender_ziel, dt * 2.6); _raste = move_toward(_raste, _raste_ziel, dt * 3.0)
	_dreh("kickstand", Vector3.RIGHT, -(1.0 - smoothstep(0, 1, _staender)) * 1.33); var w := smoothstep(0, 1, _raste) * 1.42
	_dreh("fussraster_r", Vector3.BACK, -w); _dreh("fussraster_l", Vector3.BACK, w)

func parken(an: bool) -> void: _staender_ziel = 1.0 if an else 0.0
func passagier(an: bool) -> void: _raste_ziel = 1.0 if an else 0.0
func kick() -> void: _kick = 1.0
## Licht ohne Physik schalten (Garage)
func licht(an: bool) -> void: _licht_setzen(1.0 if an else 0.0, 0.0)

func marker(name_: String) -> Node3D:
	for s: String in ["lenker", "auspuff", "kruemmer", "sitzbank", "kotfluegel"]:
		var k := name_ + "__" + str(varianten.get(s, "")); if kn.has(k): return kn[k]
	return kn.get(name_)

func fokus(slot: String) -> Dictionary:
	var f: Array = FOKUS.get(slot, [Vector3(0, .55, 0), 2.4, 1]); return {pos = f[0], dist = f[1], seite = f[2]}
