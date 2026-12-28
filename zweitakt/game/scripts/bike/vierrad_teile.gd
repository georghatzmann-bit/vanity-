extends RefCounted
## TUNINGTEILE AM OPEL ROCKS: welches Teil wie aussieht. Gehoert zu vierrad_optik.gd (eigen = das Bild, an dem die Teile haengen).
## Serienteile stecken in rocks.glb, alles zum Nachkaufen in rocks_teile.glb (blender/auto_rocks_teile.py). Geladen wird das erst, wenn etwas davon verbaut ist, und eingehaengt nur, was man sieht.
##   setzen(cfg)              alle Teile aus cfg.parts, dazu das Kennzeichen
##   zeige(platz, aussehen)   ein Platz (Namen wie im Katalog, die alten Knotennamen dekor, licht, lenkrad, extra gehen auch)
##   aussehen(platz, teil)    Katalog-id -> aussehen
##   uhr(dt)                  Regenbogenlicht
##   holen(warten) -> bool    Teile-Datei lesen; warten = false macht ein Nebenfaden, true = liegt bereit
const DATEI := "res://assets/models/autos/rocks_teile.glb"
const Schild := preload("res://scripts/bike/bike_anbau.gd")
const RAD := ["vl", "vr", "hl", "hr"]
const PLAETZE := ["reifen", "felgen", "daempfer", "bremsen", "handbremse", "spoiler", "verkleidung", "kotfluegel", "unterboden", "design", "scheiben", "gepaeck", "buegel", "scheinwerfer", "ruecklicht", "blinker", "unterlicht", "spiegel", "kennzeichen", "sitzbank", "lenker", "tacho", "musik", "innen", "deko"]
const NAME := {dekor = "design", licht = "scheinwerfer", lenkrad = "lenker", extra = "buegel"}      ## Knoten im Modell -> Platz im Katalog
const LEER := ["design", "spoiler", "gepaeck", "buegel", "unterlicht", "musik", "innen", "deko"]    ## hier heisst "nichts dran" ohne, sonst stock
## Aussehen ohne eigenes Netz: Farbe, Hoehe, Glas
const OHNE_NETZ := {daempfer = ["tief", "hoch"], scheiben = ["rundum", "blau"], scheinwerfer = ["gelb"], ruecklicht = ["dunkel"], unterlicht = ["weiss", "bunt", "blau", "rot", "gruen", "lila"], innen = ["lila"], kennzeichen = ["ohne"]}
## Dieses Aussehen nimmt auch noch jenes Netz
const AUCH := {"bremsen/rund": ["gross"], "sattel/rund": ["gross"], "scheiben/keil": ["stock"], "scheiben/rundum": ["toenung"], "scheiben/blau": ["toenung"], "innen/lila": ["blau"],
	"unterlicht/weiss": ["an"], "unterlicht/bunt": ["an"], "unterlicht/blau": ["an"], "unterlicht/rot": ["an"], "unterlicht/gruen": ["an"], "unterlicht/lila": ["an"]}
const HOEHE := {roc_fw_federn = -.03, roc_fw_gewinde = -.05, roc_fw_hoch = .04}
const LICHT := {weiss = Color(.9, .95, 1.0), blau = Color(.05, .25, 1.0), rot = Color(1.0, .04, .03), gruen = Color(.05, 1.0, .18), lila = Color(.55, .08, 1.0)}
static var _netze := {}                                        ## Name -> [Netz, Elternknoten, Lage]
static var _faden := 0
var o: Node3D; var teile := {}                                 ## platz -> {aussehen: [[Knoten, Ecke], ...]}
var _rad_x := {}; var _feder_y := {}; var _platte: MeshInstance3D; var _unter: Array[OmniLight3D] = []; var _innen: OmniLight3D; var _bunt := false; var _farbton := 0.0; var _da := {}
func _init(eigen: Node3D) -> void:
	o = eigen
	for n: String in o.kn.keys():
		var q := n.split("__"); if q.size() < 2: continue
		_dazu(str(NAME.get(q[0], q[0])), q[1], q[2] if q.size() > 2 else "", o.kn[n])
	for p: String in PLAETZE: o.varianten[p] = _nichts(p)
	for r: String in RAD:
		if o.kn.has("wheel_" + r): _rad_x[r] = (o._ruhe["wheel_" + r] as Transform3D).origin.x
		if o.kn.has("feder_" + r): _feder_y[r] = (o._ruhe["feder_" + r] as Transform3D).origin.y
static func _nichts(p: String) -> String: return "ohne" if p in LEER else "stock"
func _dazu(platz: String, v: String, ecke: String, n: Node3D) -> void:
	((teile.get_or_add(platz, {}) as Dictionary).get_or_add(v, []) as Array).append([n, ecke]); var k := platz + "__" + v + ("__" + ecke if ecke != "" else ""); o.kn[k] = n; if not o._ruhe.has(k): o._ruhe[k] = n.transform
# ---------------------------------------------------------------- Netze
static func holen(warten := true) -> bool:
	if not _netze.is_empty() or not ResourceLoader.exists(DATEI): return true
	if not warten:
		if _faden == 0: _faden = 1; if ResourceLoader.load_threaded_request(DATEI) != OK: _faden = 2
		if _faden == 1 and ResourceLoader.load_threaded_get_status(DATEI) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
	var s: Variant = ResourceLoader.load_threaded_get(DATEI) if _faden == 1 else load(DATEI); _faden = 2
	if not s is PackedScene: return true
	var w := (s as PackedScene).instantiate()
	for n: Node in w.find_children("*", "MeshInstance3D", true, false): _netze[String(n.name)] = [(n as MeshInstance3D).mesh, String(n.get_parent().name).trim_prefix("an_"), (n as Node3D).transform]
	w.free(); return true
## Haengt das Aussehen v an seinen Platz (einmal, danach wird es nur noch ein- und ausgeblendet)
func _anhaengen(platz: String, v: String) -> void:
	var k := platz + "/" + v; if _da.has(k): return
	_da[k] = true; if v in ["stock", "ohne"] or teile.has(platz) and (teile[platz] as Dictionary).has(v): return
	holen()
	for n: String in _netze:
		var q := n.split("__"); if str(NAME.get(q[0], q[0])) != platz or q[1] != v: continue
		var a: Array = _netze[n]; var wo := q[2] if q.size() > 2 else ""
		if a[1] == "rad":
			for r: String in RAD:
				if wo != "rad" and not r.begins_with(wo): continue
				var e := ("wheel_" if platz != "sattel" else "steer_" if r[0] == "v" else "feder_") + r
				_knoten(platz, v, r, a[0], e, Transform3D(Basis(Vector3.UP, PI if r[1] == "l" else 0.0), Vector3.ZERO))
		else: _knoten(platz, v, wo, a[0], a[1], (o._ruhe_im_modell(o.kn[a[1]]) as Transform3D).affine_inverse() * (a[2] as Transform3D) if o.kn.has(a[1]) else a[2])
func _knoten(platz: String, v: String, ecke: String, netz: Mesh, eltern: String, lage: Transform3D) -> void:
	var e: Node3D = o.kn.get(eltern); if e == null: return
	var mi := MeshInstance3D.new(); mi.name = platz + "__" + v + ("__" + ecke if ecke != "" else ""); mi.mesh = netz; mi.transform = lage; e.add_child(mi)
	_dazu(platz, v, ecke, mi); o._kleiden(mi); if platz in ["design", "deko", "tacho", "blinker"]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
# ---------------------------------------------------------------- Teile setzen
func aussehen(platz: String, teil: Variant) -> String:
	var id := str(teil); if id == "": return _nichts(platz)
	var g := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game"); if g == null or not g.has_method("part"): return id
	var t: Dictionary = g.part(id); var v := str(t.get("visual", "")) if not t.is_empty() else id
	return v if v != "" else _nichts(platz)
func setzen(cfg: Dictionary) -> void:
	var p: Dictionary = cfg.get("parts", {}) if cfg.get("parts") is Dictionary else {}
	for s: String in PLAETZE: zeige(s, aussehen(s, p.get(s, "")))
	_hoehe(float(HOEHE.get(str(p.get("daempfer", "")), 0.0)) + (.008 if str(o.varianten.reifen) == "gelaende" else 0.0)); schild(cfg.get("kennzeichen", {}) if cfg.get("kennzeichen") is Dictionary else {})
func zeige(platz: String, v: String) -> void:
	platz = str(NAME.get(platz, platz)); if not PLAETZE.has(platz) and platz != "sattel": return
	_anhaengen(platz, v); for w: String in AUCH.get(platz + "/" + v, []): _anhaengen(platz, w)
	var t: Dictionary = teile.get(platz, {}); if not t.has(v) and not v in OHNE_NETZ.get(platz, []) and not AUCH.has(platz + "/" + v): v = _nichts(platz)
	if platz != "sattel": o.varianten[platz] = v
	var soll: Array = [v] + AUCH.get(platz + "/" + v, []); var netz := false; for w: String in soll: netz = netz or t.has(w)
	if not netz: soll.append("stock")
	for w: String in t:
		for k: Array in t[w]:
			if k[1] in RAD: (k[0] as Node3D).visible = _an_der_ecke(t, soll, k[1]) == w
			else: (k[0] as Node3D).visible = w in soll
	match platz:
		"bremsen": zeige("sattel", v)
		"felgen": _spur(.03 if v == "tief" else 0.0)
		"handbremse": var h := o.kn.get("handbremse") as VisualInstance3D; if h: h.layers = 0 if v == "hydro" else 1
		"scheiben": _glas(v)
		"scheinwerfer": _lampen(v == "gelb")
		"ruecklicht": _rueck(v == "dunkel")
		"unterlicht": _unterlicht(v)
		"innen": _innenlicht(v)
		"kennzeichen": if _platte: _platte.visible = v != "ohne"
static func _an_der_ecke(t: Dictionary, soll: Array, ecke: String) -> String:
	for w: String in soll + ["stock"]:
		for k: Array in t.get(w, []): if k[1] == ecke: return w
	return ""
## Spurplatten und tiefe Felgen: Raeder stehen weiter aussen
func _spur(x: float) -> void:
	for r: String in _rad_x:
		var t: Transform3D = o._ruhe["wheel_" + r]; t.origin.x = float(_rad_x[r]) + (x if r[1] == "r" else -x); o._ruhe["wheel_" + r] = t; (o.kn["wheel_" + r] as Node3D).position.x = t.origin.x
## Tiefer oder hoeher: die Karosserie sinkt, die Raeder bleiben am Boden
func _hoehe(h: float) -> void:
	if o.model == null: return
	o.model.position.y = h
	for r: String in _feder_y:
		var t: Transform3D = o._ruhe["feder_" + r]; var d := float(_feder_y[r]) - h - t.origin.y; if absf(d) < .0001: continue
		t.origin.y += d; o._ruhe["feder_" + r] = t; (o.kn["feder_" + r] as Node3D).position.y += d
# ---------------------------------------------------------------- Glas und Licht
func _glas(v: String) -> void:
	for n: String in ["tuer_l", "tuer_r", "fenster_l", "fenster_r", "scheiben__toenung"]:
		var mi := o.kn.get(n) as MeshInstance3D; if mi == null or mi.mesh == null: continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); if m == null or not String(m.resource_name) in ["glas", "glas_dunkel"]: continue
			var hinten := n == "scheiben__toenung"; mi.set_surface_override_material(i, o.mats["glas_blau" if v == "blau" and hinten else "glas_dunkel" if v == "rundum" or hinten else "glas"])
func _lampen(gelb: bool) -> void:
	for k: String in ["stand", "abblend"]:
		var m := o.mats[k] as ShaderMaterial; m.set_shader_parameter("farbe", Color("#e8cf6a") if gelb else Color("#e4e7ec")); m.set_shader_parameter("schein", Color("#ffc21e") if gelb else Color("#f0f4ff"))
	if o.lampe: o.lampe.light_color = Color(1.0, .78, .28) if gelb else Color(.95, .97, 1.0)
func _rueck(dunkel: bool) -> void:
	for k: String in ["rueck", "brems"]: (o.mats[k] as ShaderMaterial).set_shader_parameter("farbe", Color("#1a0506") if dunkel else Color("#7a070c"))
	(o.mats.glas_rot as ShaderMaterial).set_shader_parameter("ton", Color("#160304") if dunkel else Color("#7c0508")); (o.mats.glas_rot as ShaderMaterial).set_shader_parameter("dicht", .66 if dunkel else .42)
func _unterlicht(v: String) -> void:
	var an := v != "ohne"; _bunt = v == "bunt"
	if an and _unter.is_empty() and o.model:
		for z: float in [-.62, .62]:
			var l := OmniLight3D.new(); l.position = Vector3(0, .13, z); l.omni_range = 1.55; l.omni_attenuation = .9; l.light_energy = 2.4; l.light_specular = .3; l.shadow_enabled = false; l.distance_fade_enabled = true; l.distance_fade_begin = 32.0; l.distance_fade_length = 12.0
			o.model.add_child(l); _unter.append(l)
	for l in _unter: l.visible = an
	if an: _unter_farbe(LICHT.get(v, LICHT.weiss))
func _unter_farbe(c: Color) -> void:
	var m := o.mats.unterlicht as StandardMaterial3D; m.albedo_color = c; m.emission = c; for l in _unter: l.light_color = c
func _innenlicht(v: String) -> void:
	var an := v in ["blau", "lila"]; var c: Color = LICHT.get(v, LICHT.blau); var m := o.mats.ambiente as StandardMaterial3D; m.albedo_color = c; m.emission = c
	if an and _innen == null and o.model:
		_innen = OmniLight3D.new(); _innen.position = Vector3(0, .72, -.50); _innen.omni_range = 1.15; _innen.omni_attenuation = 1.1; _innen.light_energy = .55; _innen.light_specular = .1; _innen.shadow_enabled = false; _innen.distance_fade_enabled = true; _innen.distance_fade_begin = 14.0; _innen.distance_fade_length = 6.0; o.model.add_child(_innen)
	if _innen: _innen.visible = an; _innen.light_color = c
func uhr(dt: float) -> void:
	if _bunt: _farbton = fmod(_farbton + dt * .12, 1.0); _unter_farbe(Color.from_hsv(_farbton, .95, 1.0))
# ---------------------------------------------------------------- Kennzeichen (nur hinten, wie am Moped: klein, Farbe des Versicherungsjahrs)
func schild(k: Dictionary) -> void:
	var ort: Node3D = o.kn.get("anb_kennzeichen"); var text := str(k.get("text", "071 ZWT")).strip_edges().to_upper()
	if _platte == null and ort and text != "":
		var s: Variant = load(Schild.ORT + "teile.glb") if ResourceLoader.exists(Schild.ORT + "teile.glb") else null; if not s is PackedScene: return
		var w := (s as PackedScene).instantiate(); var p := w.find_child("schild__klein", true, false) as MeshInstance3D
		if p: _platte = MeshInstance3D.new(); _platte.name = "kennzeichen_blech"; _platte.mesh = p.mesh; ort.add_child(_platte); _platte.visibility_range_end = 55.0; _platte.visibility_range_end_margin = 3.0
		w.free(); if _platte == null: return
		var m := ShaderMaterial.new(); m.shader = load(Schild.SH + "schild.gdshader")
		for x: Array in [["glyphen", "schild_glyphen"], ["druck", "schild_klein"], ["detail", "detail"]]: m.set_shader_parameter(x[0], load(Schild.ORT + "tex/" + x[1] + ".png"))
		o.mats.schild = m
		for i in _platte.mesh.get_surface_count(): var q := _platte.mesh.surface_get_material(i); _platte.set_surface_override_material(i, m if q == null or q.resource_name == "schild" else o.mats.teil)
	if _platte == null: return
	_platte.visible = text != "" and str(o.varianten.kennzeichen) != "ohne"; if text == "": return
	var f: Variant = k.get("farbe", "blau"); var m := o.mats.schild as ShaderMaterial; m.set_shader_parameter("farbe", Schild.FARBE.get(str(f), Color.from_string(str(f), Schild.FARBE.blau))); m.set_shader_parameter("gross", false); m.set_shader_parameter("mass", Vector2(101, 130)); m.set_shader_parameter("hoehe", 43.0)
	var z: Array[Vector4] = []; var zeilen := Schild._zeilen(text, false); Schild._zeile(z, zeilen[0], 50.5, 34.5, 43.0, 83.0); Schild._zeile(z, zeilen[1], 50.5, 92.0, 43.0, 83.0)
	while z.size() < 10: z.append(Vector4(0, 0, 1, -1))
	m.set_shader_parameter("zeichen", z)
# ---------------------------------------------------------------- Werkstattkamera: [Gier, Neigung, Abstand, Blickwinkel, Punkt]. Innen steht sie da, wo sonst der Kopf ist
const BLICKE := {stirn = [.34, .13, 3.1, 32.0, Vector3(0, 1.12, -.55)], kante = [2.72, .22, 2.9, 32.0, Vector3(0, 1.08, .85)], ganz = [.72, .17, 5.2, 32.0, Vector3(0, .72, 0)], rad = [1.15, .06, 2.1, 32.0, Vector3(.60, .27, -.86)], vorn = [.30, .12, 3.6, 32.0, Vector3(0, .62, -.70)], hinten = [2.80, .20, 3.7, 32.0, Vector3(0, .85, .70)], seite = [1.40, .10, 4.3, 32.0, Vector3(0, .70, 0)], dach = [.80, .42, 4.0, 32.0, Vector3(0, 1.45, 0)],
	unten = [.95, -.10, 3.6, 32.0, Vector3(0, .22, 0)], lampe = [.42, .06, 2.0, 30.0, Vector3(.30, .74, -1.10)], schluss = [2.75, .10, 2.4, 30.0, Vector3(.10, .75, 1.05)], schild = [3.0, .10, 1.5, 28.0, Vector3(0, .40, 1.18)], spiegel = [.62, .10, 1.5, 30.0, Vector3(.70, 1.0, -.44)],
	cockpit = [2.95, .30, .86, 58.0, Vector3(-.10, .98, -.30)], lenkrad = [3.05, .26, .72, 56.0, Vector3(-.21, .92, -.11)], armatur = [3.22, .22, .80, 56.0, Vector3(.10, 1.0, -.42)], fuss = [3.14, .72, .95, 58.0, Vector3(0, .40, -.30)], heck = [.0, .62, .95, 62.0, Vector3(0, .72, .88)], himmel = [3.14, -.35, .90, 74.0, Vector3(0, 1.45, -.30)], sitze = [.85, .34, 1.35, 46.0, Vector3(-.05, .80, .38)], hebel = [2.9, .80, .72, 50.0, Vector3(0, .50, .05)]}
const BLICK := {reifen = "rad", felgen = "rad", bremsen = "rad", daempfer = "seite", stabi = "rad", handbremse = "hebel", spoiler = "kante", verkleidung = "vorn", kotfluegel = "seite", unterboden = "unten", akku = "unten", motor = "vorn", controller = "vorn", kuehlung = "vorn", drossel = "cockpit", ladegeraet = "seite", design = "seite", scheiben = "hinten", gepaeck = "dach", buegel = "vorn",
	scheinwerfer = "lampe", ruecklicht = "schluss", blinker = "seite", unterlicht = "seite", spiegel = "spiegel", kennzeichen = "schild", sitzbank = "sitze", lenker = "lenkrad", tacho = "armatur", musik = "heck", innen = "cockpit", deko = "armatur", hupe = "lenkrad", lack = "ganz", farbe = "ganz"}
const GENAU := {"innen/matten": "fuss", "innen/stern": "himmel", "innen/kiste": "heck", "musik/tuer": "sitze", "deko/wimpern": "lampe", "deko/kette": "dach", "design/haube": "vorn", "design/streifen": "vorn", "spiegel/pano": "armatur", "verkleidung/diff": "schluss", "buegel/buegel": "dach", "ruecklicht/dritte": "kante", "scheinwerfer/balken": "stirn"}
func blick(n: String) -> Array:
	if BLICKE.has(n): return BLICKE[n]
	return BLICKE[GENAU.get("%s/%s" % [n, o.varianten.get(n, "")], BLICK.get(n, "ganz"))]
