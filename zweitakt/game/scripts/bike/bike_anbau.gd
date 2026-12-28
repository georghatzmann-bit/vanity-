extends Node
## Teile-Bausatz: schraubt Anbauteile aus teile.glb an jedes Moped, dazu Kennzeichen mit freiem Text, Lackdesigns, Startnummer und Bewegung.
## Wird von bike_visual.gd erzeugt und gerufen; fehlende Marker oder Knoten sind erlaubt (Ersatzlagen aus Lampe, Tacho, Raedern).
##
##   setup(visual, cfg)             nach jedem bike_visual.setup(); liest visual.varianten, cfg.kennzeichen {text, farbe[, art]}, cfg.design {farbe, farbe2[, glanz, glanz2]}, cfg.startnummer
##   update_state(st, dt)           Fuchsschwanz, Fahne, Antenne, Wuerfel, Lauflicht, Turbo, Triebwerk, Tachos, Huepf-Zylinder
##   schild(text, farbe, art)       Kennzeichen neu bedrucken. farbe = "blau"|"gruen"|"schwarz"|"#rrggbb"; art = ""|"versicherung"|"gross"; text "" = Halter ohne Schild
##   design(name, werte)            Lackdesign direkt setzen (Vorschau) · nummer(text) Startnummer, "" = weg
##   verlust(slot, weg)             Teil abgefallen (Kennzeichen, Blinker ...) bzw. wieder da
##   teile(slot) -> Array[Node3D]   sichtbare Bausatz-Knoten eines Slots · plaetze() Lage aller Befestigungen (Pruefung)
const ORT := "res://assets/models/mopeds/"
const SH := "res://shaders/teile_"
const SLOTS := ["kennzeichen", "ruecklicht", "blinker", "gepaeck", "verkleidung", "spoiler", "griffe", "fussrasten", "buegel", "tacho", "deko", "extra"]
## Ersatzlage je Marker: Bezugsknoten, Versatz (Masse einer S51), haengt an der Lenkung
const ERSATZ := {anb_kennzeichen = ["light_tail", Vector3(0, -.230, -.069), false], anb_kennzeichen_seite = ["wheel_r", Vector3(-.092, 0, 0), false], anb_ruecklicht = ["light_tail", Vector3(0, 0, -.096), false],
	anb_blinker_vl = ["light_head", Vector3(-.103, -.097, .086), true], anb_blinker_vr = ["light_head", Vector3(.103, -.097, .086), true], anb_blinker_hl = ["light_tail", Vector3(-.040, .036, -.120), false], anb_blinker_hr = ["light_tail", Vector3(.040, .036, -.120), false],
	anb_raste_l = ["ik_foot_l", Vector3(.050, -.019, 0), false], anb_raste_r = ["ik_foot_r", Vector3(-.050, -.019, 0), false], anb_gepaeck = ["light_tail", Vector3(0, .088, -.176), false], anb_verkleidung = ["light_head", Vector3(0, 0, .014), true],
	anb_verkleidung_rahmen = ["light_head", Vector3(0, -.046, .173), false], anb_bug = ["wheel_f", Vector3(0, -.080, .565), false], anb_spoiler = ["light_tail", Vector3(0, .076, -.176), false], anb_buegel = ["wheel_f", Vector3(0, .060, .545), false],
	anb_deko = ["light_tail", Vector3(0, .104, -.012), false], anb_extra = ["light_tail", Vector3(0, .108, -.088), false], anb_spiegel_l = ["light_head", Vector3(-.233, .143, .226), true], anb_tacho = ["speedo", Vector3.ZERO, true]}
const NOTFALL := {light_tail = Vector3(0, .564, 1.014), light_head = Vector3(0, .842, -.46), wheel_r = Vector3(0, .27, .605), wheel_f = Vector3(0, .27, -.605), ik_foot_l = Vector3(-.138, .259, .123), ik_foot_r = Vector3(.138, .259, .123), speedo = Vector3(.074, .978, -.331)}
## Rauchglas: Leuchten und Blinker mit dunklem Glas. Ein neues dunkles Teil MUSS hier stehen, sonst leuchtet sein Glas bei Tag in der Farbe der Lampe
const RAUCH: Array[String] = ["rue_rauch", "bli_rauch", "jt_bli_rauch", "jt_rue_led", "ni_rue_dunkel", "yr_rue_dunkel", "yr_bli_rauch"]
## Antenne auf dem Gepaeck: Nullpunkt = Oberflaeche + 5,5 mm, aussen auf einer waagrechten Stelle des Deckels (gemessen am Netz). Ohne diese Teile steht sie auf dem Halter ihres Modells (Marke anb_deko__dek_antenne), an der Jetforce auf dem Heckblech.
const ANT := {s51 = {gep_koffer = Vector3(.088, 1.105, 1.0), gep_box = Vector3(.15, 1.2255, 1.05)}, schwalbe = {gep_koffer = Vector3(.05, 1.1025, .955), gep_box = Vector3(.15, 1.1995, 1.05)}, star = {gep_koffer = Vector3(.05, 1.0535, .955), gep_box = Vector3(.15, 1.1505, 1.05)},
	habicht = {gep_koffer = Vector3(.06, 1.0535, .967), gep_box = Vector3(.15, 1.1505, 1.05)}, sr50 = {gep_koffer = Vector3(.05, 1.1385, .955), gep_box = Vector3(.15, 1.2355, 1.05)}, beta = {gep_koffer = Vector3(.074, 1.2735, .818), gep_box = Vector3(.15, 1.4025, .95)},
	eride = {gep_koffer = Vector3(.08, 1.2155, .863), gep_box = Vector3(.15, 1.3065, .95), er_gep_heck = Vector3(0, .9555, .842)}, jet = {"" = Vector3(0, .910, .70), jt_gep_koffer = Vector3(.076, 1.2405, .904)}, ninja = {koffer = Vector3(.116, 1.2845, .92), lieferbox = Vector3(.15, 1.4125, 1.0)}, r125 = {gep_koffer = Vector3(.074, 1.3095, .818), gep_box = Vector3(.15, 1.4105, .95)}}
const FARBE := {blau = Color(.030, .115, .42), gruen = Color(.015, .27, .13), schwarz = Color(.025, .025, .03)}
const ZEICHEN := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-."
## Laufweiten je Versalhoehe (Ausgabe von blender/moped_teile_tex.py glyphen)
const BREITE := [.592, .424, .575, .578, .618, .588, .579, .552, .594, .579, .702, .66, .678, .671, .543, .537, .678, .666, .31, .385, .666, .532, .827, .687, .678, .629, .678, .666, .617, .534, .666, .65, .976, .601, .601, .52, .508, .253]
## Design: Rechenart im Shader, Maske, Vorgabefarben, Weiterlaufen ueber die Oberseite, gilt auch fuer Schutzbleche
const DESIGN := {streifen = [1, "streifen", "#f2ead8", "#ef8a1d", .35, false], doppelstreifen = [2, "", "#f4f2ec", "#d8b25a", 0.0, true], flammen = [8, "flammen", "#ffc21a", "#d42a0a", .50, false], blitz = [1, "blitz", "#ffd21f", "#16161a", .35, false],
	karo = [3, "karo", "#f2f1ec", "#131316", 0.0, false], camo = [4, "camo", "#6d6a45", "#2f3a26", 0.0, false], rallye = [1, "rallye", "#f2efe6", "#1f5fae", .30, false], rost = [5, "", "#b9b08f", "#6b3a1c", 0.0, true],
	neon = [6, "neon", "#17e6ff", "#ff2bd0", .35, false], carbon = [7, "streifen", "#d9b04a", "#b32018", .35, false], heimsheim = [1, "heimsheim", "#f4efe2", "#e2a52c", .20, false],
	jt_renn = [1, "jt_renn", "#c4121a", "#141417", .30, false]}   # Jetforce: rote Folie, schwarze Nadelstreifen
static var _res := {}
static var _flaechen := {}                                              ## je Moped einmal vermessen: Lackkasten, Platz fuer die Startnummer

var v: Node3D                                                           ## bike_visual.gd
var mats := {}                                                          ## eigene Materialien dieses Mopeds
var _modell: Node3D
var _kn := {}                                                           ## Name aus teile.glb -> Node3D
var _slot := {}                                                         ## slot -> Array[Node3D] (angeschraubt)
var _sig := ""
var _aus := {}                                                          ## verdeckte Serienteile: Node3D -> true
var _weg := {}                                                          ## slot -> abgefallen
var _schild := {text = "071 ZWT", farbe = "blau", art = ""}
var _platte: MeshInstance3D
var _t := 0.0
var _v_alt := Vector3.ZERO
var _g := Vector3.ZERO                                                  ## geglaettete Beschleunigung im Moped (m/s2)
var _rute := {}                                                         ## Biegung der Ruten: name -> {p, w, q, u}
var _kette := PackedVector3Array(); var _kalt := PackedVector3Array()
var _wuerfel := [[Vector2(.06, 0), Vector2.ZERO], [Vector2(-.05, .04), Vector2.ZERO]]
var _lauf := 0.0; var _lauf_s := 0; var _lauf_n := 0.0; var _faden := [0.0, 0.0]
var vorschau_blinker := 0                                               ## Werkstatt: -1 links, 1 rechts, 2 beide, 0 = selbst
var _rad := 0.0; var _rad_w := 0.0; var _tri := 0.0; var _tri_w := 0.0; var _glut := 0.0; var _schub := 0.0
var _zeiger := 0.0
var _flicker: OmniLight3D
var _zyl := []

# ---------------------------------------------------------------- Aufbau
func setup(visual: Node3D, cfg: Dictionary) -> void:
	v = visual; if v == null or v.get("model") == null: return
	if v.model != _modell: _abbauen(); _modell = v.model; mats.clear()
	var k: Dictionary = cfg.get("kennzeichen", {}) if cfg.get("kennzeichen") is Dictionary else {}
	_schild = {text = str(k.get("text", "071 ZWT")), farbe = str(k.get("farbe", "blau")), art = str(k.get("art", ""))}
	var va := {}; for s: String in SLOTS: va[s] = _variante(s)
	va.lenker = v.varianten.get("lenker", ""); va.schein = v.varianten.get("scheinwerfer", ""); va.gr = _art() == "gross"; va.leer = _schild.text == ""; va.d = v.varianten.get("daempfer", ""); va.kot = v.varianten.get("kotfluegel", "")          # der Kennzeichenhalter sitzt am kurzen Blech tiefer
	var sig := str(va)
	if sig != _sig: _abbauen(); _sig = sig; _anbauen(va)
	else:
		for n: Variant in _aus: if is_instance_valid(n): (n as Node3D).visible = false      # bike_visual hat die Serienteile gerade wieder eingeblendet: was der Bausatz ersetzt, bleibt weg
	schild(_schild.text, _schild.farbe, _schild.art)
	var dn := "ohne"; var teile_: Dictionary = cfg.get("parts", {}) if cfg.get("parts") is Dictionary else {}
	if v.has_method("_variante"): dn = str(v._variante("design", teile_.get("design", "")))
	design(dn, cfg.get("design", {}) if cfg.get("design") is Dictionary else {}); nummer(str(cfg.get("startnummer", "")))

func _variante(slot: String) -> String:
	var q := str(v.varianten.get(slot, "stock")); return "ohne" if q == "stock" and slot in ["verkleidung", "spoiler", "buegel", "deko", "extra"] else q

func _abbauen() -> void:
	for s: String in _slot: for n: Variant in _slot[s]: if is_instance_valid(n): (n as Node).queue_free()
	for n: Variant in _aus: if is_instance_valid(n) and not String((n as Node).name).contains("__"): (n as Node3D).visible = true      # alles mit Platz (slot__variante) hat bike_visual schon richtig gestellt
	_slot.clear(); _kn.clear(); _aus.clear(); _rute.clear(); _zyl.clear(); _platte = null; _flicker = null; _sig = ""; _kette = PackedVector3Array()

static func _lade(p: String) -> Resource:
	if not _res.has(p): _res[p] = load(p) if ResourceLoader.exists(p) else null
	return _res[p]
static func _bild(n: String) -> Texture2D: return _lade(ORT + "tex/" + n + ".png") as Texture2D

func _anbauen(va: Dictionary) -> void:
	var ps := _lade(ORT + "teile.glb") as PackedScene; if ps == null: return
	var quelle := ps.instantiate(); for n: Node in quelle.find_children("*", "Node3D", true, false): _kn[String(n.name)] = n
	var kasten: bool = va.gepaeck in ["koffer", "lieferbox"]; var hoch := Vector3.ZERO                     # Extras wandern auf den Kofferdeckel
	var dk := "gepaeck__%s__oben" % va.gepaeck; if v.kn.has(dk): kasten = true; hoch = _ruhe(v.kn[dk] as Node3D).origin      # eigenes Koffermodell bringt seinen Deckel mit
	elif kasten and _kn.has(dk): hoch = _ort("anb_gepaeck") + (_kn[dk] as Node3D).position
	_kennzeichen(va)
	if va.ruecklicht != "stock": _nimm("ruecklicht", "ruecklicht__" + va.ruecklicht, "anb_ruecklicht")
	if va.blinker in ["mini", "lauflicht"]:
		var b := "blinker__" + str(va.blinker); if va.verkleidung != "voll": _nimm("blinker", b + "__l", "anb_blinker_vl"); _nimm("blinker", b + "__r", "anb_blinker_vr")
		_nimm("blinker", b + "__r", "anb_blinker_hl", PI); _nimm("blinker", b + "__l", "anb_blinker_hr", PI)
		if va.blinker == "lauflicht":
			for n: Node3D in _slot.get("blinker", []):
				var mi := n as MeshInstance3D; if mi: var i := 1 if _ruhe(mi).origin.x > 0.0 else 0; mi.set_meta("lauf_i", i); mi.set_surface_override_material(_flaeche(mi, "lauf"), _mat(["lauf_l", "lauf_r"][i]))
	for n: String in v.kn:                                                                                  # Lauflicht als eigenes Modell: Flaeche "lauf" haengt an unserer Zeituhr
		var lm := v.kn[n] as MeshInstance3D; if lm == null or not n.begins_with("blinker__" + str(va.blinker) + "__") or lm.mesh == null: continue
		for f in lm.mesh.get_surface_count():
			if lm.mesh.surface_get_material(f) == null or String(lm.mesh.surface_get_material(f).resource_name) != "lauf": continue
			var i := 1 if n.ends_with("r") else 0; lm.set_meta("lauf_i", i); lm.set_surface_override_material(f, _mat(["lauf_l", "lauf_r"][i]))
	if not va.gepaeck in ["stock", "ohne"]: _nimm("gepaeck", "gepaeck__" + va.gepaeck, "anb_gepaeck")
	match va.verkleidung:
		"windschild", "cockpit": _nimm("verkleidung", "verkleidung__" + va.verkleidung, "anb_verkleidung")
		"bugspoiler": _nimm("verkleidung", "verkleidung__bugspoiler", "anb_bug")
		"voll":
			_nimm("verkleidung", "verkleidung__voll", "anb_verkleidung_rahmen")
			for n: String in v.kn: if n.begins_with("scheinwerfer__") or n.begins_with("blinker__") and n.ends_with("__v") or n == "blinker__stock__vl" or n == "blinker__stock__vr": _verdecke(v.kn[n])
	if va.spoiler != "ohne": _nimm("spoiler", "spoiler__" + va.spoiler, "anb_spoiler", 0.0, hoch - _ort("anb_spoiler") + Vector3(0, -.02, -.10) if kasten else Vector3.ZERO)
	if va.griffe != "stock":
		for q: String in ["l", "r"]:
			var h: Node3D = v.marker("ik_hand_" + q); if h: _haenge("griffe", "griffe__" + va.griffe, h.get_parent() as Node3D, _ruhe_lokal(h))
	if va.fussrasten != "stock": _nimm("fussrasten", "fussrasten__%s__l" % va.fussrasten, "anb_raste_l"); _nimm("fussrasten", "fussrasten__%s__r" % va.fussrasten, "anb_raste_r")
	if va.buegel != "ohne": _nimm("buegel", "buegel__" + va.buegel, "anb_buegel")
	if va.tacho != "stock": _tacho(va.tacho)
	_leuchten(); _deko(str(va.deko), hoch if kasten else Vector3.ZERO); _extra(str(va.extra), kasten, hoch, va)
	quelle.free()
	for s: String in _weg: if _weg[s]: verlust(s, true)

## Rueckleuchten und Blinker (Serie und Bausatz): Shader mit Spiegel und Birne, Blinker links/rechts getrennt schaltbar
func _leuchten() -> void:
	var sh := _lade(SH + "licht.gdshader") as Shader; if sh == null: return
	for k: Array in [["licht_hinten", Color(.74, .035, .025), Color(1, .022, .012), 2.2], ["blinker", Color(1.0, .50, .06), Color(1, .33, .02), 3.0]]:
		var m := v.mats.get(k[0]) as ShaderMaterial; if m == null: continue
		if m.shader != sh: m.shader = sh; m.set_shader_parameter("farbe", k[1]); m.set_shader_parameter("schein", k[2]); m.set_shader_parameter("kraft", k[3]); m.set_shader_parameter("nur_lr", 1.0 if k[0] == "blinker" else 0.0)
	var l := []; for n: String in v.kn: if n.begins_with("ruecklicht__") or n.begins_with("blinker__"): l.append(v.kn[n])
	for q: String in ["ruecklicht", "blinker", "verkleidung", "gepaeck"]: l.append_array(_slot.get(q, []))
	for n: Node in l:
		for x: Node in [n] + n.find_children("*", "MeshInstance3D", true, false): if x is MeshInstance3D: _leuchte(x as MeshInstance3D)

func _leuchte(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i); if m == null or not m.resource_name in ["licht_hinten", "blinker"]: continue
		var key := "leuchte%d_%d" % [mi.mesh.get_instance_id(), i]
		if not _res.has(key):
			var a := Vector3(9, 9, 9); var b := -a; for p: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]: a = a.min(p); b = b.max(p)
			var g := b - a; var q := (a + b) * .5; var r := maxf(minf(g.x, g.y) * .5, .012); if absf(g.z) > maxf(g.x, .03): r = g.y * .5
			_res[key] = [Vector3(q.x, q.y, q.z), r, g]
		var o: Array = _res[key]; var hinten := m.resource_name == "licht_hinten"; var na := String(mi.name); var w := float(o[1])
		if na.contains("__led") or na.contains("_rue_led"): w = -1.0
		elif na.begins_with("gepaeck"): w = 0.0
		elif na.contains("verkleidung"): w = -2.0
		var ort: Vector3 = o[0]; ort.z += (o[2] as Vector3).z * .5 * (-1.0 if hinten or na.contains("__h") else 1.0); mi.set_instance_shader_parameter("birne", Vector4(ort.x, ort.y, ort.z, w))
		var e := mi.get_parent(); var x := mi.position.x; if e != _modell and e is Node3D and not v.kn.has(na): x = _ruhe(mi).origin.x
		if RAUCH.any(func(r: String) -> bool: return na.contains("__" + r)): mi.set_instance_shader_parameter("rauch", 1.0)
		if not hinten: mi.set_instance_shader_parameter("seite", 0.0 if na.contains("verkleidung") else signf(x))

func _kennzeichen(va: Dictionary) -> void:
	var art := str(va.kennzeichen); if art == "ohne": return
	var am := "traeger_" if _am_traeger(art) else ""
	var zub: Node3D = v.kn.get("kennzeichen__%s__%s%s" % [art, am, "schild_gross" if va.gr else "schild"])    # Halter aus dem Zubehoer (bike_zubehoer.gd): nur das Blech kommt von hier
	if zub == null: zub = v.kn.get("kennzeichen__%s__%sschild" % [art, am])
	_nur_passend(art, bool(va.gr))
	if zub:
		var z: Node3D = _kn.get("schild__gross" if va.gr else "schild__klein")
		if z and not va.leer: _platte = z.duplicate() as MeshInstance3D; zub.add_child(_platte); _platte.transform = Transform3D(); _stoffe(_platte); (_slot.get_or_add("kennzeichen", []) as Array).append(_platte)
		return
	var eigen: Node3D = v.kn.get("kennzeichen__stock")
	if art == "stock" and not v.kn.has("anb_kennzeichen"):                  # Moped bringt nur seinen eigenen Halter mit: dessen Blech bedrucken
		for n: Node in _modell.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i); if m and m.resource_name == "schild": mi.set_surface_override_material(i, _mat("schild")); _platte = null; return
	if eigen: _verdecke(eigen)
	var k := "kennzeichen__" + art; var h := _nimm("kennzeichen", k, {seitlich = "anb_kennzeichen_seite", stock = "anb_kennzeichen"}.get(art, "anb_ruecklicht"), 0.0, Vector3(0, -.046, .008) if art == "stock" and str(v.bike) in ["s51", "s50", "s51e"] and not v.kn.has("anb_kennzeichen__" + str(v.varianten.get("kotfluegel", "")).trim_prefix("kot_")) else Vector3.ZERO)      # Simson: sonst steckt die obere Zeile des Schilds im Ruecklicht. Kurzes Blech und Enduroblech haben eine eigene, tiefere Marke, dort endet auch der Ausleger
	if h == null: return
	var mk: Node3D = v.kn.get("anb_kennzeichen") if art == "stock" and str(v.get("bike")) in ["fantic", "rieju"] else null     # schraeger Halter am Moped: Das Schild uebernimmt seine Neigung, der allgemeine Halter bleibt unsichtbar
	if mk:
		h.transform.basis = h.transform.basis * _ruhe(mk).basis.orthonormalized()
		if h is MeshInstance3D: (h as MeshInstance3D).layers = 0
	var gross: bool = va.gr; var ort := h.get_node_or_null(NodePath(k + ("__schild_gross" if gross else "__schild"))) as Node3D
	var p: Node3D = _kn.get("schild__gross" if gross else "schild__klein")
	if ort and p and not va.leer: _platte = p.duplicate() as MeshInstance3D; ort.add_child(_platte); _platte.transform = _platte_lage(ort); _stoffe(_platte)

## Haengt links ein Seitentraeger, ist neben dem Reifen kein Platz fuers Schild. Seitliche Halter bringen dafuer ein zweites Blech mit (Netz __traeger, Marken __traeger_schild und __traeger_schild_gross), das hinten am Traegerrohr klemmt
const SEITENTRAEGER := ["gep_seite", "gep_seitenkoffer"]
func _am_traeger(art: String) -> bool: return str(v.varianten.get("gepaeck", "")) in SEITENTRAEGER and v.kn.has("kennzeichen__%s__traeger" % art)

## Zubehoerhalter: Rinne und Schildleuchte gibt es je Schildgroesse, __nurklein und __nurgross. Gezeigt wird, was zum Blech passt
func _nur_passend(art: String, gross: bool) -> void:
	var zeigen := [["__nurklein", not gross], ["__nurgross", gross]]; var am := _am_traeger(art)
	if v.kn.has("kennzeichen__%s__traeger" % art): zeigen = [["", not am], ["__traeger", am]]
	for p: Array in zeigen:
		var n := v.kn.get("kennzeichen__%s%s" % [art, p[0]]) as Node3D; if n == null: continue
		if p[1] and not _weg.get("kennzeichen", false): _aus.erase(n); n.visible = true
		else: _verdecke(n)

## Simson: am Serienhalter rueckt das grosse Schild in seiner Ebene tiefer, sonst steckt "ZT" im Ruecklicht (Lampe ab 517 mm, Schild dann bis 512 mm)
func _platte_lage(ort: Node3D) -> Transform3D:
	if String(ort.name) != "kennzeichen__stock__schild_gross" or v == null or not str(v.bike) in ["s51", "s50", "s51e"]: return Transform3D()
	var b := ort.transform.basis; var hoch := b.y.normalized(); if absf(hoch.y) < .7: hoch = b.z.normalized()
	return Transform3D(Basis(), b.inverse() * (hoch * -.053 * signf(hoch.y)))

func _tacho(art: String) -> void:
	if not (load("res://scripts/bike/bike_zubehoer.gd") as GDScript).eintrag(str(v.bike), "tacho", art).is_empty():      # eigenes Modell: Display, Zifferblatt und Schaltblitz bekommen ihre Stoffe von hier
		for n: String in v.kn:
			var mi := v.kn[n] as MeshInstance3D; if mi == null or n != "tacho__" + art and not n.begins_with("tacho__" + art + "__"): continue
			for i in mi.mesh.get_surface_count(): var q := mi.mesh.surface_get_material(i); if q and q.resource_name in ["display", "zifferblatt", "blitz"]: mi.set_surface_override_material(i, _mat(q.resource_name))
		return
	var s: Node3D = v.kn.get("speedo"); var eltern := s.get_parent() as Node3D if s else _eltern(true); var t := _ruhe_lokal(s) if s else Transform3D(Basis(), _im_eltern(eltern, _ort("anb_tacho")))
	if art == "digital":
		t.origin.x = 0.0; _haenge("tacho", "tacho__digital", eltern, t); if v.kn.has("speedo_nadel"): _verdecke(v.kn.speedo_nadel)
	else:
		for n: String in v.kn: if n.begins_with("tacho__stock"): (v.kn[n] as Node3D).visible = true      # Drehzahlmesser kommt daneben
		t.origin.x = -t.origin.x; _haenge("tacho", "tacho__drehzahl", eltern, t)

func _deko(art: String, hoch: Vector3) -> void:
	if art == "ohne": return
	if art == "wuerfel":
		var w := _nimm("deko", "deko__wuerfel", "anb_spiegel_l", 0.0, Vector3(.030, .010, .035)); if w == null: return
		var a := w.get_node_or_null("deko__wuerfel__a") as Node3D; if a == null: return
		var b := a.duplicate() as Node3D; b.name = "deko__wuerfel__b"; w.add_child(b); b.position = Vector3(.012, 0, .006); b.rotation.y = 1.1; b.set_meta("drall", 1.1); return
	var d := Vector3.ZERO; if hoch != Vector3.ZERO: d = hoch - _ort("anb_deko") + Vector3(.16, 0, .15)
	if art in ["antenne", "dek_antenne"]:                                      # steht immer auf etwas, das wirklich da ist: Deckel, sonst Halter
		var halter: Node3D = v.kn.get("deko__dek_antenne"); var marke: Node3D = v.kn.get("anb_deko__dek_antenne")
		var orte: Dictionary = ANT.get("s51" if str(v.bike) in ["s50", "s51e"] else str(v.bike), {}); var oben: Variant = orte.get(str(v.varianten.get("gepaeck", "")))
		if oben == null: oben = _ruhe(marke).origin if marke else orte.get("")
		elif halter: _verdecke(halter)
		if oben != null: d = oben - _ort("anb_deko")
		art = "antenne"
	var f := _nimm("deko", "deko__" + art, "anb_deko", 0.0, d); if f == null: return
	var l: float = {antenne = .90, fahne = 1.14, fuchsschwanz = .565}.get(art, .9)
	_rute[art] = {p = Vector2.ZERO, w = Vector2.ZERO, q = Vector2.ZERO, u = Vector2.ZERO, l = l, wuchs = 0.0}
	for m: String in ["rute", "stoff"]: if mats.has(m): (mats[m] as ShaderMaterial).set_shader_parameter("rlaenge", l)
	if art == "fuchsschwanz":
		var n := f.get_node_or_null("deko__fuchsschwanz__schweif") as MeshInstance3D
		if n: n.extra_cull_margin = .6; n.set_surface_override_material(_flaeche(n, "rute"), _mat("kette"))

func _extra(art: String, kasten: bool, hoch: Vector3, va: Dictionary) -> void:
	if art in ["ohne", "nitro", "rakete", "stock"]: return
	if va.gepaeck == "ohne" and art in ["duese", "sprung"]: for n: String in v.kn: if n.begins_with("gepaeck__stock"): (v.kn[n] as Node3D).visible = true     # braucht den Traeger
	match art:
		"ext_turbo", "ext_turbo2":                                                # eigenes Modell am Kruemmer: heisse Seite glueht, Laufrad dreht
			var lader := v.kn.get("extra__" + art) as MeshInstance3D; if lader: lader.material_overlay = _mat("glut")
		"turbo":
			var t := _nimm("extra", "extra__turbo", "anb_buegel"); if t is MeshInstance3D: (t as MeshInstance3D).material_overlay = _mat("glut")
		"duese":
			var d := _nimm("extra", "extra__duese", "anb_extra", 0.0, hoch - _ort("anb_extra") if kasten else Vector3.ZERO); if d == null: return
			if d is MeshInstance3D: (d as MeshInstance3D).material_overlay = _mat("glut")
			_flicker = OmniLight3D.new(); _flicker.light_color = Color(1, .48, .16); _flicker.omni_range = 3.2; _flicker.light_energy = 0.0; _flicker.visible = false; _flicker.distance_fade_enabled = true; _flicker.distance_fade_begin = 60.0; d.add_child(_flicker); _flicker.position = Vector3(0, .213, .45)
		"sprung":
			if not kasten:
				var g := _nimm("extra", "extra__sprung", "anb_extra")
				if g: for x: String in ["zyl", "stange"]: var k := g.get_node_or_null("extra__sprung__" + x) as Node3D; if k: k.free()                # sitzen einzeln an den Federbeinen
			_zylinder(kasten)

## Huepf-Zylinder neben die Federbeine: oben fest am Rahmen, unten auf der Schwinge
func _zylinder(kasten: bool) -> void:
	var o := Vector3(0, .600, .54); var u := Vector3(0, .285, .575); var x := .152; var da := "daempfer__" + str(v.varianten.get("daempfer", "stock")); var dm: Dictionary = v.get("_d") if v.get("_d") is Dictionary else {}
	if v.kn.has(da):
		o = _ruhe(v.kn[da]).origin; var q: Dictionary = dm.get(str(v.varianten.get("daempfer", "stock")), {})
		if q.has("unten") and v.kn.has("swingarm"): u = _ruhe(v.kn.swingarm) * (q.unten as Vector3)
		var b := 0.0
		for n: Node in (v.kn[da] as Node3D).find_children("*", "MeshInstance3D", true, false) + [v.kn[da]]: if n is MeshInstance3D: var bb := (n as MeshInstance3D).get_aabb(); b = maxf(b, maxf(absf(bb.position.x), absf(bb.end.x)))
		if b > .05: x = b + .024
	var sw: Node3D = v.kn.get("swingarm", _modell)
	for s: float in [-1.0, 1.0]:
		var a := _haenge("extra", "extra__sprung__zyl", _modell, Transform3D(Basis(), Vector3(x * s, o.y + .015, o.z))); var c := _haenge("extra", "extra__sprung__stange", _modell, Transform3D(Basis(), Vector3(x * s, u.y, u.z)))
		if a and c: _zyl.append([a, c, _ruhe(sw).affine_inverse() * Vector3(x * s, u.y + .004, u.z)])
	if kasten:
		var p := _slot.get("extra", []) as Array; for n: Variant in p: if (n as Node3D).name == "extra__sprung__schlauch": (n as Node3D).visible = false
	_zyl_stellen()

func _zyl_stellen() -> void:
	var sw: Node3D = v.kn.get("swingarm", _modell); var st := Transform3D() if sw == _modell else sw.transform
	for z: Array in _zyl:
		var a: Node3D = z[0]; var c: Node3D = z[1]; var u: Vector3 = st * (z[2] as Vector3); u.x = a.position.x; var y := (a.position - u).normalized(); var b := Basis(Vector3.RIGHT, y, Vector3.RIGHT.cross(y)); a.basis = b; c.transform = Transform3D(b, u)

# ---------------------------------------------------------------- Befestigen
func _eltern(lenkung: bool) -> Node3D: return v.kn.steer if lenkung and v.kn.has("steer") else _modell

## Ruhelage eines Modellknotens im Modell (unabhaengig von Lenkung und Federung)
func _ruhe(n: Node3D) -> Transform3D:
	var r: Dictionary = v.get("_ruhe") if v.get("_ruhe") is Dictionary else {}; var t := Transform3D(); var p: Node = n
	while p != null and p != _modell and p is Node3D: t = (r.get(String(p.name), (p as Node3D).transform) as Transform3D) * t; p = p.get_parent()
	return t
func _ruhe_lokal(n: Node3D) -> Transform3D:
	var r: Dictionary = v.get("_ruhe") if v.get("_ruhe") is Dictionary else {}; return r.get(String(n.name), n.transform)
func _im_eltern(e: Node3D, ort: Vector3) -> Vector3: return ort if e == _modell else _ruhe(e).affine_inverse() * ort

func _ort(marke: String) -> Vector3:
	var m: Node3D = v.marker(marke) if v.has_method("marker") else null; if m == null and marke == "anb_spiegel_l": m = v.kn.get(marke)
	if m: return _ruhe(m).origin
	var e: Array = ERSATZ.get(marke, ["light_tail", Vector3.ZERO, false]); var b: Node3D = v.kn.get(e[0])
	return (_ruhe(b).origin if b else NOTFALL.get(e[0], Vector3(0, .6, 0)) as Vector3) + (e[1] as Vector3)

func _nimm(slot: String, name_: String, marke: String, dreh := 0.0, versatz := Vector3.ZERO) -> Node3D:
	var m: Node3D = v.marker(marke) if v.has_method("marker") else null; var e := m.get_parent() as Node3D if m else _eltern(bool((ERSATZ.get(marke, [0, 0, false]) as Array)[2]))
	var o := _ort(marke) + versatz; return _haenge(slot, name_, e, Transform3D() if e == _modell else _ruhe(e).affine_inverse(), o, dreh)

func _haenge(slot: String, name_: String, eltern: Node3D, t: Transform3D, ort := Vector3.INF, dreh := 0.0) -> Node3D:
	var q: Node3D = _kn.get(name_); if q == null or eltern == null: return null
	var n := q.duplicate() as Node3D; eltern.add_child(n); n.transform = t if ort == Vector3.INF else t * Transform3D(Basis(Vector3.UP, dreh), ort)
	for m: Node in [n] + n.find_children("*", "MeshInstance3D", true, false): if m is MeshInstance3D: _stoffe(m as MeshInstance3D)
	if not _slot.has(slot): _slot[slot] = []
	(_slot[slot] as Array).append(n); return n

func _verdecke(n: Node3D) -> void:
	if n.visible: n.visible = false; _aus[n] = true

static func _flaeche(mi: MeshInstance3D, stoff: String) -> int:
	for i in mi.mesh.get_surface_count(): var m := mi.mesh.surface_get_material(i); if m and m.resource_name == stoff: return i
	return 0

func _stoffe(mi: MeshInstance3D) -> void:
	mi.lod_bias = 2.0
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i); var n := String(m.resource_name) if m else "teil"
		mi.set_surface_override_material(i, v.mats[n] if v.mats.has(n) and n != "schild" else _mat(n))
		if n in ["lack", "lack2"]: _lage(mi)
	if String(mi.name).contains("flamme") or String(mi.name).contains("stoff") or String(mi.name).contains("rute"): mi.extra_cull_margin = .5

func _lage(mi: MeshInstance3D) -> void:
	var t := Transform3D(); var p: Node = mi
	while p != null and p != _modell and p is Node3D: t = (_ruhe_lokal(p) if v.kn.get(String(p.name)) == p else (p as Node3D).transform) * t; p = p.get_parent()
	mi.set_instance_shader_parameter("dsg_lage", Vector4(t.origin.y, t.origin.z, t.basis.y.y, t.basis.y.z))

func _mat(n: String) -> Material:
	if mats.has(n): return mats[n]
	var w := {}; var s := n; var det := _lade(ORT + "tex/detail.png")
	match n:
		"schild": w = {glyphen = _bild("schild_glyphen"), druck = _bild("schild_klein"), detail = det}
		"plexi", "carbon", "netz", "flamme", "glut": w = {detail = det} if n == "plexi" else {}
		"druck": w = {bild = _bild("teile_druck"), detail = det}
		"stoff": w = {bild = _bild("teile_fahne")}
		"rute": w = {}
		"kette": s = "rute"; w = {laenge = .456}
		"fell": w = {haar = _bild("teile_haar"), laenge = .456}
		"pluesch": s = "fell"; w = {haar = _bild("teile_haar"), wurzel = Color(.80, .78, .74), mitte = Color(.98, .97, .94), spitze = Color(.98, .97, .95), weiss_ab = 2.0, dichte = Vector2(1.7, 1.7)}
		"display": w = {glyphen = _bild("schild_glyphen")}
		"zifferblatt": var z := ShaderMaterial.new(); z.shader = _lade("res://shaders/moped_bild.gdshader"); z.set_shader_parameter("bild", _bild("teile_zifferblatt")); mats[n] = z; return z
		"blitz": var b := ShaderMaterial.new(); b.shader = _lade("res://shaders/moped_licht.gdshader"); b.set_shader_parameter("farbe", Color(.6, .03, .02)); b.set_shader_parameter("schein", Color(1, .10, .03)); b.set_shader_parameter("kraft", 9.0); mats[n] = b; return b
		"lauf", "lauf_l", "lauf_r": s = "lauf"
		_: return v.mats.get("teil")
	var m := ShaderMaterial.new(); m.shader = _lade(SH + s + ".gdshader"); for q: String in w: m.set_shader_parameter(q, w[q])
	mats[n] = m; return m

func teile(slot: String) -> Array: return (_slot.get(slot, []) as Array).duplicate()
func plaetze() -> Dictionary:
	var d := {}; for m: String in ERSATZ: d[m] = {ort = _ort(m), echt = v.kn.has(m)}
	return d

func verlust(slot: String, weg := true) -> void:
	_weg[slot] = weg; for n: Node3D in _slot.get(slot, []): n.visible = not weg
	if v == null: return
	for n: String in v.kn:
		if not n.begins_with(slot + "__"): continue
		var k: Node3D = v.kn[n]
		if weg: _verdecke(k)
		elif _aus.has(k): _aus.erase(k); k.visible = true
	if slot == "kennzeichen" and not weg: _nur_passend(str(v.varianten.get("kennzeichen", "")), _art() == "gross")

# ---------------------------------------------------------------- Kennzeichen
func _art() -> String:
	if _schild.art != "": return _schild.art
	var g := _lade("res://scripts/law/kennzeichen.gd") as GDScript; var a := str(g.art_von(_schild.text)) if g and _schild.text != "" else ""
	return a if a != "" else ("gross" if _schild.text.replace(" ", "").length() > 6 else "versicherung")

func schild(text: String, farbe: String = "blau", art: String = "") -> void:
	var war := _art(); var leer := _platte == null; _schild = {text = text.strip_edges().to_upper(), farbe = farbe, art = art}; var a := _art()
	if v and _platte and (a != war or text == ""):                          # andere Groesse: Blech tauschen
		var ort := _platte.get_parent(); var h := ort.get_parent(); var n := String(ort.name).trim_suffix("_gross") + ("_gross" if a == "gross" else ""); var liste: Array = _slot.get("kennzeichen", []); var drin := liste.has(_platte); liste.erase(_platte); _platte.queue_free(); _platte = null; _sig = ""; _nur_passend(str(v.varianten.get("kennzeichen", "")), a == "gross")
		var ps := _lade(ORT + "teile.glb") as PackedScene; var z := h.get_node_or_null(n) as Node3D
		if ps and z and text != "":
			var q := ps.instantiate(); var p := q.find_child("schild__gross" if a == "gross" else "schild__klein", true, false) as MeshInstance3D
			if p: _platte = p.duplicate() as MeshInstance3D; z.add_child(_platte); _platte.transform = _platte_lage(z); _stoffe(_platte)
			if p and drin: liste.append(_platte)                            # sonst stolpert _abbauen beim naechsten Umbau ueber das alte Blech
			q.free()
	elif leer and v == null: return
	var m := _mat("schild") as ShaderMaterial; var gr := a == "gross"; var f: Color = FARBE.get(farbe, Color.from_string(farbe, FARBE.blau)); if gr: f = Color(.03, .03, .035)
	m.set_shader_parameter("farbe", f); m.set_shader_parameter("gross", gr); m.set_shader_parameter("mass", Vector2(180, 200) if gr else Vector2(101, 130)); m.set_shader_parameter("druck", _bild("schild_gross" if gr else "schild_klein"))
	var z: Array[Vector4] = []; var zeilen := _zeilen(_schild.text, gr)
	if gr: m.set_shader_parameter("hoehe", 70.0); _zeile(z, zeilen[0], 82.0, 49.0, 70.0, 100.0); _zeile(z, zeilen[1], 90.0, 146.0, 70.0, 158.0)
	else: m.set_shader_parameter("hoehe", 43.0); _zeile(z, zeilen[0], 50.5, 34.5, 43.0, 83.0); _zeile(z, zeilen[1], 50.5, 92.0, 43.0, 83.0)
	while z.size() < 10: z.append(Vector4(0, 0, 1, -1))
	m.set_shader_parameter("zeichen", z)

static func _zeilen(text: String, gross: bool) -> Array:
	var t := text.replace("-", " ").strip_edges(); var w := t.split(" ", false)
	if gross: return [w[0], " ".join(w.slice(1))] if w.size() > 1 else [t.left(3), t.substr(3)]
	if w.size() >= 2: return [w[0], "".join(w.slice(1))]
	return [t.left(3), t.substr(3)]

## legt eine Schriftzeile mittig, staucht sie bei Bedarf; Vector4(x, y, Breitenfaktor, Glyphe)
static func _zeile(aus: Array[Vector4], text: String, x: float, y: float, h: float, platz: float) -> void:
	var b := 0.0; var w: Array[float] = []; var luft := .055
	for c in text: var i := ZEICHEN.find(c); w.append(float(BREITE[i]) + luft if i >= 0 else .24); b += w[-1]
	if b <= 0.0: return
	b -= luft; var s := minf(1.0, platz / (b * h)); var p := x - b * h * s * .5
	for j in text.length():
		var i := ZEICHEN.find(text[j]); if i >= 0 and aus.size() < 10: aus.append(Vector4(p + float(BREITE[i]) * h * s * .5, y, s, i))
		p += w[j] * h * s

# ---------------------------------------------------------------- Lackdesign und Startnummer
## Lack-Shader mit Design-Einschub. Traegt moped_lack.gdshader den Einschub schon selbst, wird er unveraendert benutzt.
static func _lack_shader(s: Shader) -> Shader:
	if s == null or s.code.contains("moped_design.gdshaderinc"): return s
	if not _res.has("lack"):
		var c := s.code; var i := c.find("void vertex()"); var a := c.find("{", i); var e := c.rfind("}"); var n := Shader.new()
		n.code = c.left(i) + "#include \"res://shaders/moped_design.gdshaderinc\"\n" + c.substr(i, a - i + 1) + " dsg_vertex(VERTEX, NORMAL); " + c.substr(a + 1, e - a - 1) + "\tDSG_FRAGMENT\n}\n"; _res.lack = n
	return _res.lack

static func _farbe(x: Variant, sonst: String) -> Color: return x if x is Color else Color.from_string(str(x), Color(sonst))

func design(name_: String, werte: Dictionary = {}) -> void:
	if v == null or not v.mats.has("lack"): return
	var d: Array = DESIGN.get(name_, [0, "", "#ffffff", "#000000", 0.0, false]); var ma := [v.mats.lack, v.mats.get("lack2")]
	if d[0] != 0 or (ma[0] as ShaderMaterial).shader == _res.get("lack"): _einrichten()
	for i in 2:
		var m := ma[i] as ShaderMaterial; if m == null: continue
		var an: bool = d[0] != 0 and (i == 0 or bool(d[5])); m.set_shader_parameter("dsg_art", int(d[0]) if an else 0); if not an: continue
		if d[1] != "": m.set_shader_parameter("dsg_maske", _bild("teile_dsg_" + str(d[1])))
		m.set_shader_parameter("dsg_rost", _bild("teile_rost") if d[0] == 5 else null); m.set_shader_parameter("dsg_f1", _farbe(werte.get("farbe", d[2]), d[2])); m.set_shader_parameter("dsg_f2", _farbe(werte.get("farbe2", d[3]), d[3]))
		m.set_shader_parameter("dsg_glanz", Vector2(float(werte.get("glanz", .42)), float(werte.get("glanz2", .42)))); m.set_shader_parameter("dsg_rolle", d[4]); m.set_shader_parameter("dsg_spiegel", Vector4(88, 128, 178, 38) if name_ == "heimsheim" else Vector4())
	if name_ == "heimsheim": (ma[0] as ShaderMaterial).set_shader_parameter("dekor_an", 0.0)
	elif (ma[0] as ShaderMaterial).get_shader_parameter("dekor") != null and (name_ == "eigen" and not (v.has_method("_plastiksatz") and not v._plastiksatz().is_empty()) or not str(v.get("bike")) in ["beta", "ninja", "r125", "fantic", "rieju"]): (ma[0] as ShaderMaterial).set_shader_parameter("dekor_an", 1.0)

func _einrichten() -> void:
	var mess := _vermessen(false)
	for k: String in ["lack", "lack2"]: if v.mats.has(k): var m := v.mats[k] as ShaderMaterial; m.shader = _lack_shader(m.shader); m.set_shader_parameter("dsg_kasten", mess.kasten)
	for n: Node in _modell.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D; for i in mi.mesh.get_surface_count(): var q := mi.mesh.surface_get_material(i); if q and q.resource_name in ["lack", "lack2"]: _lage(mi); break

func nummer(text: String) -> void:
	if v == null or not v.mats.has("lack"): return
	var m := v.mats.lack as ShaderMaterial; text = text.strip_edges().to_upper().left(3)
	if text == "": m.set_shader_parameter("dsg_nummer", Vector4()); return
	_einrichten(); var f: Vector3 = _vermessen(true).nummer; var x := Vector4(0, 0, 0, 0); var id := Vector4(-1, -1, -1, -1); var b := 0.0; var g: Array[int] = []
	for c in text: var i := ZEICHEN.find(c); if i >= 0: g.append(i); b += float(BREITE[i]) + .05
	b -= .05; var p := -b * .5; for i in g.size(): x[i] = p + float(BREITE[g[i]]) * .5; id[i] = g[i]; p += float(BREITE[g[i]]) + .05
	m.set_shader_parameter("dsg_nummer", Vector4(f.x, f.y, f.z, 1)); m.set_shader_parameter("dsg_ziffern", id); m.set_shader_parameter("dsg_ziffern_x", x); m.set_shader_parameter("dsg_glyphen", _bild("schild_glyphen"))

## Lackteile ausmessen: Kasten fuer die Design-Lage (mm vorwaerts/hoch) und groesste ebene Seitenflaeche fuer die Startnummer
func _vermessen(mit_nummer: bool) -> Dictionary:
	var vv: bool = mit_nummer and _slot.has("verkleidung") and str(v.varianten.get("verkleidung", "")) == "voll"; var key := str(v.bike) + ("+voll" if vv else ""); if not _flaechen.has(key): _flaechen[key] = {}
	var r: Dictionary = _flaechen[key]; if r.has("nummer") or (not mit_nummer and r.has("kasten")): return r
	var netze := []; var a := Vector3(9, 9, 9); var b := -a
	for n: Node in ((_slot.verkleidung[0] as Node).find_children("*", "MeshInstance3D", true, false) + [_slot.verkleidung[0]]) if vv else _modell.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D; if mi == null or (not vv and String(mi.name).contains("__") and not String(mi.name).contains("__stock")): continue
		for i in mi.mesh.get_surface_count():
			var q := mi.mesh.surface_get_material(i); if q == null or q.resource_name != "lack": continue
			var ar := mi.mesh.surface_get_arrays(i); var t := _ruhe(mi) if not vv else _ruhe(mi.get_parent() as Node3D) * mi.transform; var ve: PackedVector3Array = t * (ar[Mesh.ARRAY_VERTEX] as PackedVector3Array); netze.append([ve, ar[Mesh.ARRAY_INDEX], t.basis])
			for j in range(0, ve.size(), 3): a = a.min(ve[j]); b = b.max(ve[j])
	if netze.is_empty(): r.kasten = Vector4(20, 625, 1, 120); r.nummer = Vector3(-164, 520, 85); return r
	if not vv: r.kasten = Vector4(-(a.z + b.z) * 500.0, (a.y + b.y) * 500.0, clampf(.650 / maxf(.1, b.z - a.z), .55, 1.5), maxf(absf(a.x), absf(b.x)) * 1000.0)
	else: r.kasten = (_flaechen.get(str(v.bike), {}) as Dictionary).get("kasten", Vector4(20, 625, 1, 120))
	if not mit_nummer: return r
	const Z := .012; var w := int((b.z - a.z) / Z) + 3; var h := int((b.y - a.y) / Z) + 3; var feld := PackedFloat32Array(); feld.resize(w * h)
	for m: Array in netze:
		var ve: PackedVector3Array = m[0]; var ix: PackedInt32Array = m[1]
		for j in range(0, ix.size() - 2, 3):
			var p := ve[ix[j]]; var q := ve[ix[j + 1]]; var o := ve[ix[j + 2]]; if p.x < .02: continue
			var n := (q - p).cross(o - p); var l := n.length(); if l < 1e-9 or absf(n.x) < l * .86: continue
			var P := Vector2((p.z - a.z) / Z + 1, (p.y - a.y) / Z + 1); var Q := Vector2((q.z - a.z) / Z + 1, (q.y - a.y) / Z + 1); var O := Vector2((o.z - a.z) / Z + 1, (o.y - a.y) / Z + 1); var D := (Q - P).cross(O - P); if absf(D) < 1e-6: continue
			for y in range(maxi(0, ceili(minf(P.y, minf(Q.y, O.y)))), mini(h - 1, floori(maxf(P.y, maxf(Q.y, O.y)))) + 1):
				for x in range(maxi(0, ceili(minf(P.x, minf(Q.x, O.x)))), mini(w - 1, floori(maxf(P.x, maxf(Q.x, O.x)))) + 1):
					var c := Vector2(x, y); var s := (Q - c).cross(O - c) / D; var u := (O - c).cross(P - c) / D; if s >= -.001 and u >= -.001 and s + u <= 1.001: feld[y * w + x] = 1.0
	for y in range(1, h - 1): for x in range(1, w - 1): var i := y * w + x; if feld[i] > 0.0: feld[i] = minf(minf(feld[i - 1], feld[i - w]) + 1.0, minf(feld[i - w - 1], feld[i - w + 1]) + 1.414)
	var best := 0.0; var bi := 0
	for y in range(h - 2, 0, -1):
		for x in range(w - 2, 0, -1):
			var i := y * w + x; if feld[i] <= 0.0: continue
			feld[i] = minf(feld[i], minf(minf(feld[i + 1], feld[i + w]) + 1.0, minf(feld[i + w - 1], feld[i + w + 1]) + 1.414)); if feld[i] > best: best = feld[i]; bi = i
	var mz := ((bi % w) - 1) * Z + a.z; var my := (floorf(float(bi) / w) - 1) * Z + a.y; r.nummer = Vector3(-mz * 1000.0, my * 1000.0, clampf((best - .5) * Z * 1000.0 * .94, 45.0, 118.0)); return r

# ---------------------------------------------------------------- Bewegung
func update_state(st: Variant, dt: float) -> void:
	if v == null or _slot.is_empty() or st == null or dt <= 0.0: return
	dt = minf(dt, .05); _t += dt; var r := v.get_parent(); var bas := v.global_basis.orthonormalized() if v.is_inside_tree() else Basis()
	var vel: Vector3 = st.velocity; var roh := (bas.inverse() * ((vel - _v_alt) / dt)).limit_length(45.0); _v_alt = vel; _g = _g.lerp(roh, 1.0 - exp(-dt * 14.0))
	var fahrt := float(st.speed); var lv := bas.inverse() * vel; if lv.length() < .05: lv = Vector3(0, 0, -fahrt)
	var kraft := _g + bas.inverse() * Vector3(0, 9.81, 0)                       # Gegenkraft: so zieht es an haengenden Teilen (nach unten = -kraft)
	for k: String in _rute: _rute_schwingen(k, _rute[k], lv, dt, float(st.rpm) if bool(st.engine_on) else 0.0)
	if _slot.has("deko") and str(v.varianten.get("deko", "")) == "wuerfel": _wuerfel_schwingen(kraft, lv, dt)
	_blinken(st, fahrt, dt)
	if _slot.has("tacho") or mats.has("zifferblatt") or mats.has("display"): _tachos(st, dt)
	if not _zyl.is_empty(): _zyl_stellen()
	_antrieb(st, r, dt)

func _rute_schwingen(k: String, d: Dictionary, lv: Vector3, dt: float, rpm: float) -> void:
	var l: float = d.l; var wind := Vector2(-lv.x, -lv.z); var s := wind.length(); var zug: float = {antenne = .00042, fahne = .00075, fuchsschwanz = .00034}.get(k, .0004)
	var ziel := wind * s * zug - Vector2(_g.x, _g.z) * .0085 * l; if k == "fuchsschwanz": ziel += Vector2(.0, .055)
	ziel = ziel.limit_length(l * .48); var w0: float = {antenne = 15.0, fahne = 11.0, fuchsschwanz = 17.0}.get(k, 14.0)
	d.w += ((ziel - d.p) * w0 * w0 - d.w * w0 * .22) * dt; d.p = (d.p + d.w * dt).limit_length(l * .6)
	var z2 := Vector2(sin(_t * 23.0), cos(_t * 19.0)) * (minf(s, 25.0) * .00022 + rpm * 1.1e-7) - Vector2(_g.x, _g.z) * .0011
	d.u += ((z2 - d.q) * 2100.0 - d.u * 7.0) * dt; d.q = (d.q + d.u * dt).limit_length(.05)
	var b := Vector3(d.p.x, 0, d.p.y); var q := Vector3(d.q.x, 0, d.q.y)
	for n: String in ["rute", "stoff"]: if mats.has(n): var m := mats[n] as ShaderMaterial; m.set_shader_parameter("biegung", b); m.set_shader_parameter("peitsche", q)
	if k == "fahne" and mats.has("stoff"):
		var a := smoothstep(.6, 9.0, s); d.wuchs += (.8 + minf(s, 20.0) * .42) * dt; var m := mats.stoff as ShaderMaterial; m.set_shader_parameter("wind", a); m.set_shader_parameter("zeit", d.wuchs)
		var ri := (wind / maxf(s, .01)).lerp(Vector2(0, 1), 1.0 - smoothstep(.2, 1.5, s)) + Vector2(sin(_t * 1.3) * .12, 0); m.set_shader_parameter("richtung", ri.normalized())
	if k == "fuchsschwanz": _schweif(b, q, l, lv, dt)

## Kette aus 6 Punkten: haengt am Rutenende, wird vom Fahrtwind nach hinten gezogen
func _schweif(b: Vector3, q: Vector3, l: float, lv: Vector3, dt: float) -> void:
	const L := .456; var n := 6; var t := 1.0; var o := Vector3(0, .076 + l, 0) + b * (t * t * (3.0 - t) * .5); o.y -= Vector2(b.x, b.z).length_squared() * .6 / l
	if _kette.size() != n: _kette.resize(n); _kalt.resize(n); for i in n: _kette[i] = o - Vector3(0, L * i / 5.0, 0); _kalt[i] = _kette[i]
	var g := -_g + Vector3(0, -9.81, 0); if v.is_inside_tree(): g = -_g + v.global_basis.orthonormalized().inverse() * Vector3(0, -9.81, 0)
	for s in 2:
		var h := dt * .5
		for i in range(1, n):
			var p := _kette[i]; var ge := (p - _kalt[i]) / h; var rel := -lv - ge + Vector3(sin(_t * 11.0 + i * 1.7), sin(_t * 13.7 + i * 2.1) * .6, 0) * minf(lv.length(), 16.0) * .16
			ge += (g + rel * (1.1 + rel.length() * .16)) * h; ge *= 1.0 - minf(.6, h * 1.6); _kalt[i] = p; _kette[i] = p + ge.limit_length(12.0) * h
		_kette[0] = o; _kalt[0] = o
		for z in 5:
			for i in range(1, n):
				var e := _kette[i] - _kette[i - 1]; var w := e.length(); e *= (w - L / 5.0) / maxf(w, 1e-5)
				if i == 1: _kette[1] -= e
				else: _kette[i - 1] += e * .5; _kette[i] -= e * .5
		for i in range(1, n): var x := _kette[i]; if Vector2(x.x, x.z).length() < .012 and x.y < o.y - .1: x.z += .004; _kette[i] = x
	for m: String in ["fell", "kette"]: if mats.has(m): (mats[m] as ShaderMaterial).set_shader_parameter("kette", _kette)
	for x: Node3D in _slot.get("deko", []): var sw := x.get_node_or_null("deko__fuchsschwanz__schweif") as Node3D; if sw: sw.position = Vector3.ZERO

func _wuerfel_schwingen(kraft: Vector3, lv: Vector3, dt: float) -> void:
	var w := (_slot.deko as Array)[0] as Node3D; if not w.visible: return
	var e := w.get_parent() as Node3D; var k := kraft if e == _modell or e == null else e.basis.inverse() * kraft; k.z -= lv.z * absf(lv.z) * .010
	var z := Vector2(atan2(-k.x, maxf(k.y, 2.0)), atan2(-k.z, maxf(k.y, 2.0)))                                       # Ausschlag nach rechts / hinten
	for i in 2:
		var d: Array = _wuerfel[i]; var w0 := 8.2 + i * .9; var ab: Vector2 = (d[0] as Vector2) - (_wuerfel[1 - i][0] as Vector2) + Vector2(.0001 * (i * 2 - 1), 0); var stoss := ab.normalized() * maxf(0.0, .42 - ab.length()) * 60.0
		d[1] += ((z - d[0]) * w0 * w0 - d[1] * .55 + stoss) * dt; d[0] = ((d[0] as Vector2) + d[1] * dt).limit_length(1.5)
		var n := w.get_node_or_null("deko__wuerfel__" + ["a", "b"][i]) as Node3D; if n: n.basis = Basis(Vector3.BACK, d[0].x) * Basis(Vector3.RIGHT, -d[0].y) * Basis(Vector3.UP, float(n.get_meta("drall", 0.0)) + d[0].x * .6)

## Blinker: setzt sich vor engen Kurven und beim Abbiegen selbst, Warnblinker nach einem Sturz. Relais 1,5 Hz mit Nachgluehen; Lauflicht fuellt sich von innen nach aussen
func _blinken(st: Variant, fahrt: float, dt: float) -> void:
	var seite := 0; var warn := bool(st.crashed); var l := float(st.steer) + float(st.lean) * .25
	if absf(fahrt) > .8 and absf(fahrt) < 11.0 and absf(l) > .16: seite = 1 if l > 0.0 else -1
	if vorschau_blinker != 0: seite = vorschau_blinker; warn = absi(seite) > 1
	if seite != 0: _lauf_s = seite; _lauf_n = .9
	else: _lauf_n -= dt
	if _lauf_n <= 0.0 and not warn: _lauf = 0.0
	else: _lauf = fmod(_lauf + dt / .68, 1.0)
	var aktiv := warn or _lauf_n > 0.0; var hell := aktiv and _lauf < .54
	for i in 2:
		var ein := hell and (warn or (_lauf_s > 0) == (i == 1)); _faden[i] = lerpf(_faden[i], 1.0 if ein else 0.0, 1.0 - exp(-dt * (30.0 if ein else 16.0)))
	if v.mats.has("blinker"):
		var m := v.mats.blinker as ShaderMaterial; m.set_shader_parameter("an_l", _faden[0]); m.set_shader_parameter("an_r", _faden[1])
	if not mats.has("lauf"): return
	for i in 2:
		var m := _mat(["lauf_l", "lauf_r"][i]) as ShaderMaterial
		m.set_shader_parameter("fuellung", clampf(_lauf / .36, 0.0, 1.0)); m.set_shader_parameter("an", 1.0 if hell and (warn or (_lauf_s > 0) == (i == 1)) else 0.0); m.set_shader_parameter("tag", .5 if v.get("_licht") != null and float(v._licht) > .1 and not aktiv else .10)

var _dz_alt := Vector3(-1, -1, -1)
func _tachos(st: Variant, dt: float) -> void:
	var rel := clampf(float(st.rpm) / maxf(1.0, float(st.rpm_max)), 0.0, 1.1); var heiss := rel > .93 and fmod(_t, .12) < .07; var an := 1.0 if bool(st.engine_on) or bool(st.headlight) else .0
	if mats.has("display"):
		var m := mats.display as ShaderMaterial; if absf(rel - _dz_alt.x) > .006 or _dz_alt.y != float(heiss) or _dz_alt.z != an: _dz_alt = Vector3(rel, float(heiss), an); m.set_shader_parameter("drehzahl", rel * .93); m.set_shader_parameter("warn", 1.0 if heiss else 0.0); m.set_shader_parameter("an", maxf(an, .55))          # Tempo, Gang und Kilometer setzt tacho_moped.gd
	if mats.has("zifferblatt"):
		(mats.zifferblatt as ShaderMaterial).set_shader_parameter("an", .55 if bool(st.headlight) else 0.0)
		if mats.has("blitz"): (mats.blitz as ShaderMaterial).set_shader_parameter("an", 1.0 if heiss else 0.0)
		_zeiger = lerpf(_zeiger, float(st.rpm) if bool(st.engine_on) else 0.0, 1.0 - exp(-dt * 16.0))
		var eigen := "tacho__%s__nadel_n" % v.varianten.get("tacho", "stock"); if v.kn.has(eigen): v._dreh(eigen, Vector3.UP, deg_to_rad(135.0 - 270.0 * clampf((_zeiger + sin(_t * 47.0) * 25.0) / 12000.0, 0.0, 1.02)))
		for n: Node3D in _slot.get("tacho", []): var z := n.get_node_or_null("tacho__drehzahl__nadel") as Node3D; if z: z.basis = Basis(Vector3.UP, deg_to_rad(135.0 - 270.0 * clampf((_zeiger + sin(_t * 47.0) * 25.0) / 12000.0, 0.0, 1.02)))

func _antrieb(st: Variant, r: Node, dt: float) -> void:
	var art := str(v.varianten.get("extra", "")); var eigen := v.kn.get("extra__" + art + "__rad") as Node3D if art in ["ext_turbo", "ext_turbo2"] else null
	if not art in ["turbo", "duese"] and eigen == null: return
	var an := bool(st.engine_on); var rel := clampf(float(st.rpm) / maxf(1.0, float(st.rpm_max)), 0.0, 1.1); var last := float(st.load)
	if art == "turbo" or eigen:
		var druck := float(r.get("boost")) if r and r.get("boost") != null else rel * last; var zw := (18.0 + rel * 60.0 + druck * 160.0) if an else 0.0
		_rad_w = lerpf(_rad_w, zw, 1.0 - exp(-dt * (2.4 if zw > _rad_w else .8))); _rad = fmod(_rad + _rad_w * dt, TAU); _glut = lerpf(_glut, clampf(rel * last * 1.1 + druck * .25, 0.0, 1.0) if an else 0.0, 1.0 - exp(-dt * (.55 if last > .5 else .28)))
		for n: Node3D in _slot.get("extra", []): var z := n.get_node_or_null("extra__turbo__rad") as Node3D; if z: z.rotation.x = _rad
		if eigen: eigen.rotation.x = _rad
		(_mat("glut") as ShaderMaterial).set_shader_parameter("kraft", _glut)
	else:
		var sch := float(r.get("duese")) if r and r.get("duese") != null else float(st.nitro); _schub = lerpf(_schub, sch, 1.0 - exp(-dt * 9.0)); _tri_w = lerpf(_tri_w, (22.0 if an else 0.0) + sch * 210.0, 1.0 - exp(-dt * 1.4)); _tri = fmod(_tri + _tri_w * dt, TAU); _glut = lerpf(_glut, _schub, 1.0 - exp(-dt * 1.1))
		for n: Node3D in _slot.get("extra", []):
			var z := n.get_node_or_null("extra__duese__rad") as Node3D; if z: z.rotation.z = _tri
			var f := n.get_node_or_null("extra__duese__flamme") as Node3D; if f: f.visible = _schub > .03
		if mats.has("flamme"): (mats.flamme as ShaderMaterial).set_shader_parameter("schub", _schub); (mats.flamme as ShaderMaterial).set_shader_parameter("zeit", fmod(_t, 100.0))
		(_mat("glut") as ShaderMaterial).set_shader_parameter("kraft", _glut)
		if _flicker: _flicker.visible = _schub > .03; _flicker.light_energy = _schub * (3.0 + sin(_t * 53.0) * .6 + sin(_t * 31.0) * .5)
