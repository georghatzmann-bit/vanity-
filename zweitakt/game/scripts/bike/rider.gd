extends Node3D
## Fahrer und Mitfahrerin: Haltung komplett berechnet (eigener Zwei-Knochen-Loeser), dazu Koerperdynamik, Tricks, Gesten, Gesicht, Sturz-Puppe.
##
##   setup("fahrer"|"leonie", visual)   visual = bike_visual.gd (oder irgendein Knoten mit marker(name)); null = Figur steht frei
##   update_state(st, dt)               je Bild vom Moped aufgerufen
##   ragdoll(an, tempo)                 Sturz-Puppe auf Ebene 6 · emote("jubel"|"angst"|"lachen"|"schimpfen"|"winken"|"daumen")
##   warte(blickziel)                   freies Stehen am Treffpunkt (atmet, schaut, winkt, tippt) · aufsteigen(sek) sanft aufs Moped
##   absteigen(sek)                     runter vom Moped und daneben stehen; Signal abgestiegen
##   schieben_k                         0..1: laeuft neben dem liegengebliebenen Moped und schiebt (Fahrer links, Haende am Lenker; Mitfahrerin hinten, Haende am Buegel).
##                                      Kommt von selbst: Moped tot + Gas halten; steigt wieder auf, sobald es laeuft oder bergab davonrollt
##   first_person(an)                   Kopf ausblenden (wirft weiter Schatten) · helm("integral"|"jet"|"ohne")
##   aussehen({jacke, hose, helm, helm2, handschuhe: "#rrggbb", helm_art, visier, matt, metallic})   leere/fehlende Schluessel = Serie; LOOKS = fertige Vorschlaege
##   Eigener Fahrer: Game.state.figur = dieses Dictionary, dann Events.bike_config_changed.emit() – wird sofort uebernommen
##
## Stellschrauben: FEDER_* Oberkoerper-Federung · KOPF_AUFRECHT · die Haltungen in _ziel_fahrer/_ziel_leonie
const ORT := "res://assets/models/figuren/"
const FEDER_K := 95.0
const FEDER_D := 11.0
const KOPF_AUFRECHT := 0.72
const ERSATZ := {ik_seat = Vector3(0, .764, .345), ik_pass_seat = Vector3(0, .767, .64), ik_hand_l = Vector3(-.31, 1.0, -.30), ik_hand_r = Vector3(.31, 1.0, -.30), ik_foot_l = Vector3(-.138, .259, .123), ik_foot_r = Vector3(.138, .259, .123), ik_pass_foot_l = Vector3(-.168, .268, .437), ik_pass_foot_r = Vector3(.168, .268, .437), ik_pass_hand_l = Vector3(-.084, .812, .846), ik_pass_hand_r = Vector3(.084, .812, .846)}
const EMOTE_ZEIT := {jubel = 2.2, angst = 1.8, lachen = 2.4, schimpfen = 2.6, winken = 2.6, daumen = 1.8}
const SEITE := Vector3(-.62, 0, .72)      ## Standplatz neben dem Moped beim Auf-/Absteigen
const FINGER := ["index", "middle", "ring", "pinky"]
## Fingerhaltungen: [Grundglied, Mittelglied, Endglied (rad), Spreizung], Daumen [beugen, einwaerts]
const GRIFF := {
	locker = [[.28, .35, .25], [.32, .42, .28], [.36, .46, .30], [.40, .48, .30], [.15, .10]],
	lenker = [[1.05, 1.25, .75], [1.10, 1.30, .80], [1.12, 1.30, .80], [1.10, 1.25, .80], [.55, .75]],
	hebel = [[.42, .62, .40], [.52, .72, .45], [1.12, 1.30, .80], [1.10, 1.25, .80], [.55, .75]],
	offen = [[-.06, .04, .02], [-.03, .05, .02], [-.02, .06, .03], [.0, .08, .04], [-.10, -.15]],
	faust = [[1.35, 1.55, .95], [1.40, 1.55, .95], [1.40, 1.55, .95], [1.40, 1.50, .95], [.70, .85]],
	daumen = [[1.35, 1.55, .95], [1.40, 1.55, .95], [1.40, 1.55, .95], [1.40, 1.50, .95], [-.35, -.35]],
	umarmung = [[.40, .48, .30], [.44, .50, .30], [.48, .52, .32], [.52, .55, .34], [.12, .20]],
	handy = [[.70, .75, .40], [.75, .80, .45], [.80, .85, .45], [.85, .85, .45], [.45, .50]],
}
## Vorschlaege fuer die Umkleide (Namen sichtbar)
const LOOKS := [
	{name = "Klassik", jacke = "", hose = "", helm = "", helm2 = "", helm_art = "integral"},
	{name = "Nachtschwarz", jacke = "#17181b", hose = "#22252c", helm = "#141518", helm2 = "#e8a21c", helm_art = "integral", visier = "gold"},
	{name = "Rennrot", jacke = "#a01a17", hose = "", helm = "#b3201b", helm2 = "#f2efe8", helm_art = "integral", metallic = true},
	{name = "Himmelblau", jacke = "#24507f", hose = "#3a3f47", helm = "#dfe7ec", helm2 = "#1f6fb4", helm_art = "integral", visier = "blau"},
	{name = "Feldweg", jacke = "#4a5136", hose = "#6b5a3f", helm = "#5b6142", helm2 = "#d9c79a", helm_art = "jet", matt = true},
	{name = "Sandsturm", jacke = "#b08a55", hose = "", helm = "#e6d7b8", helm2 = "#8a3b1c", helm_art = "jet"},
]
## Grundton je Stoff: [Farbe / Helligkeit, mittlere Helligkeit] der gebackenen Farbtextur
const GRUND := {fahrer_jacke = [Vector3(1.273, .839, .615), .0445], leonie_jacke = [Vector3(.328, 1.13, 1.073), .0865], fahrer_hose = [Vector3(.621, .944, 1.665), .0539], leonie_hose = [Vector3(.69, 1.003, 1.544), .1641], fahrer_handschuhe = [Vector3(.891, .827, .737), .0213]}
const VISIER := {dunkel = Color(.035, .038, .045, .86), klar = Color(.60, .64, .68, .16), gold = Color(.42, .24, .05, .90), blau = Color(.05, .13, .30, .90)}

signal abgestiegen

static var _mat_lager := {}

var kind := "fahrer"
var muster := "fahrer"                   ## Bauplan der Kleidung (fahrer = Leder/Stiefel, leonie = Nylon/Turnschuhe), steht in <kind>.json
var visual: Node3D
var skel: Skeleton3D
var masse := {}
var mesh := {}                           ## Name -> MeshInstance3D
var mats := {}                           ## Name -> ShaderMaterial/StandardMaterial3D (nur diese Figur)
var driver: Node3D                       ## bei Leonie: der Fahrer davor
var helm_art := "integral"
var blickziel: Node3D
var preset := "hoch"
var eigener := true                      ## false = Mitspieler im Netz: Aussehen kommt ueber aussehen(), nicht aus dem Spielstand

var bi := {}                             ## Knochenname -> Nummer
var pa := PackedInt32Array(); var rh := PackedVector3Array(); var rb: Array[Quaternion] = []; var rl := PackedVector3Array(); var rbi: Array[Quaternion] = []
var L: Array[Quaternion] = []; var R: Array[Quaternion] = []; var P := PackedVector3Array()
var rn := {}                             ## Ruhe-Ebenen der Gelenkketten
var laenge := {}
var wurzel := Vector3.ZERO
var _fing := {}; var _fing_ist := {}
var _hip0 := Vector3.ZERO; var _hip_off := Vector3.ZERO; var _handachse := {}; var _hand_x := {}
var _sohle := 0.10

# Dynamik
var _v_alt := Vector3.ZERO; var _acc := Vector3.ZERO; var _n := Vector3.ZERO; var _nv := Vector3.ZERO      ## x = vor/zurueck, y = Stauchung, z = seitlich
var _yaw := 0.0; var _schau := 0.0; var _steh := 0.0; var _whe := 0.0; var _sto := 0.0; var _tuck := 0.0; var _rueck := 0.0; var _gas := 0.0; var _fest := 0.0
var _fuss := {l = 0.0, r = 0.0}; var _fuss_t := {l = Vector3.ZERO, r = Vector3.ZERO}; var _bein := 0.0
var _gang := 0; var _schalt := 0.0; var _schalt_r := 1.0; var _kup := 0.0; var _br := 0.0; var _bh := 0.0
var _trick := {superman = 0.0, nohander = 0.0, tabletop = 0.0, heelclicker = 0.0}
var _streck := 0.0                       ## weiche Zusatz-Vorneigung, damit die Arme reichen
const HAND_L := Vector3(-.130, .080, -.190)   ## Leonies linke Handmitte am Fahrer (Raum von spine_01)
const HAND_A := .86                           ## Armstreckung beim Festhalten: etwas gebeugt, damit der Ellbogen am Fahrer vorbeigeht
const HAND_P := Vector3(1, -.35, 0)             ## dorthin zeigt der Ellbogen (aussen am Fahrer vorbei)
var _abst := 0.0                         ## so weit lehnt Leonie zurueck, damit die Helme sich nicht beruehren
const HAND_D := Vector3(-.002, 0, -.0265)          ## links steht die Jacke weiter vor
const HAND_V := Vector3(.45, -.08, -.89)     ## Richtung der Finger, folgt der Rundung des Bauchs
var _trick_v := {superman = 0.0, nohander = 0.0, tabletop = 0.0, heelclicker = 0.0}
var _t := 0.0; var _emo := ""; var _emo_t := 0.0; var _emo_k := 0.0; var _whe_t := 0.0; var _fahrt := 0.0; var _lang := 0.0
var _blinz := 2.0; var _sag := 0.0; var _auf := 1.0; var _ab := false; var _versetzt := false; var _auf_d := 1.3; var _auf_von := Transform3D()
var _wind := Vector3.ZERO; var _sitz := 1.0; var _blick := Vector2.ZERO; var _bl_ziel := Vector2.ZERO; var _bl_t := 0.0; var _air := 0.0
# Stehen
var _stehend := false; var _st_t := 0.0; var _st_was := "schauen"; var _st_w := 1.0; var _handy: MeshInstance3D; var _helm_hand: MeshInstance3D; var _gewicht := 0.0; var _st_yaw := 0.0
# Sturz
var schieben_k := 0.0; var _sch_soll := false; var _sch_t := 0.0; var _sch_ph := 0.0; var _sch_v := 0.0; var _sch_kraft := 0.0; var _sch_lang := .45; var _sch_y := 0.0
var _puppe := false; var _koerper: Array[RigidBody3D] = []; var _kn := PackedInt32Array(); var _kx: Array[Transform3D] = []; var _gelenke: Array[Joint3D] = []; var _nach := 1.0; var _L_alt: Array[Quaternion] = []

# ================================================================ Aufbau
func setup(k: String, vis: Node3D) -> void:
	kind = k; visual = vis
	if skel == null: _laden()
	if skel == null: return
	if kind == "leonie":
		helm("jet")
		if visual:
			_stehend = false
			var p := get_parent(); var schnell := false
			if p and p.get("st") != null: schnell = absf(float(p.st.speed)) > 1.0 or p.get("remote") == true
			_auf = 1.0
			if not schnell and p and p.get("rider") != null: aufsteigen(1.5)
		else: warte(blickziel)
	else:
		var a := "integral"; var g := get_node_or_null("/root/Game")
		if g and g.state is Dictionary: a = str(g.state.get("helm", "integral"))
		helm(a); var pa_ := get_parent(); if pa_ and pa_.get("remote") == true: eigener = false
		_aussehen_lesen()
		if visual == null: warte(blickziel)

func _laden() -> void:
	var weg := ORT + kind + ".glb"
	if not ResourceLoader.exists(weg): push_warning("Figur fehlt: " + weg); return
	var sz: Node = (load(weg) as PackedScene).instantiate(); add_child(sz)
	skel = sz.find_children("*", "Skeleton3D", true, false)[0]
	var f := FileAccess.get_file_as_string(ORT + kind + ".json"); var j: Variant = JSON.parse_string(f) if f != "" else null
	masse = j if j is Dictionary else {}
	muster = str(masse.get("basis", kind))
	for m: MeshInstance3D in sz.find_children("*", "MeshInstance3D", true, false): mesh[str(m.name)] = m
	_knochen(); _materialien()
	var ev := get_node_or_null("/root/Events")
	if ev:
		if ev.has_signal("graphics_changed") and not ev.graphics_changed.is_connected(_qualitaet): ev.graphics_changed.connect(_qualitaet)
		if ev.has_signal("bike_config_changed") and not ev.bike_config_changed.is_connected(_aussehen_lesen): ev.bike_config_changed.connect(_aussehen_lesen)
		if ev.has_signal("say") and not ev.say.is_connected(_gesagt): ev.say.connect(_gesagt)
	var g := get_node_or_null("/root/Game")
	if g and g.settings is Dictionary: _qualitaet(str(g.settings.get("preset", "hoch")))
	extra_grenzen()

func extra_grenzen() -> void:
	for n: String in mesh: (mesh[n] as MeshInstance3D).extra_cull_margin = 0.6

func _knochen() -> void:
	var n := skel.get_bone_count(); L.resize(n); R.resize(n); P.resize(n); rh.resize(n); rb.resize(n); rbi.resize(n); rl.resize(n); pa.resize(n)
	for i in n:
		bi[str(skel.get_bone_name(i))] = i; pa[i] = skel.get_bone_parent(i); var g := skel.get_bone_global_rest(i); rh[i] = g.origin; rb[i] = g.basis.get_rotation_quaternion(); rbi[i] = rb[i].inverse(); rl[i] = skel.get_bone_rest(i).origin; L[i] = Quaternion.IDENTITY; R[i] = Quaternion.IDENTITY; P[i] = rh[i]
	for s: String in ["l", "r"]:
		for k: Array in [["upperarm_", "lowerarm_", "hand_"], ["thigh_", "calf_", "foot_"]]:
			var a := rh[bi[k[0] + s]]; var b := rh[bi[k[1] + s]]; var c := rh[bi[k[2] + s]]; var d := (c - a).normalized()
			rn[k[0] + s] = d.cross((b - a) - d * (b - a).dot(d)).normalized(); laenge[k[0] + s] = Vector2(a.distance_to(b), b.distance_to(c))
		# Handachsen in Ruhe: laengs (zu den Fingern), quer (Zeigefinger -> kleiner Finger), Handflaeche
		var w := rh[bi["hand_" + s]]; var mi := rh[bi["middle_01_" + s]]; var qu := rh[bi["pinky_01_" + s]] - rh[bi["index_01_" + s]]; var la := (mi - w).normalized(); qu = (qu - la * qu.dot(la)).normalized(); var fl := la.cross(qu) * (-1.0 if s == "l" else 1.0)
		_handachse[s] = Basis(la, qu, fl)
		_fing_ist[s] = {griff = "", ziel = "locker", w = PackedFloat32Array(), soll = PackedFloat32Array()}
	_hip0 = (rh[bi.thigh_l] + rh[bi.thigh_r]) * .5; _hip_off = _hip0 - rh[bi.pelvis]
	_sohle = rh[bi.foot_l].y + float(masse.get("sohle", .027))

func _mat(n: String) -> Material:
	var sm := func(sh: String, tex: Dictionary, par: Dictionary) -> ShaderMaterial:
		var m := ShaderMaterial.new(); m.shader = load(ORT + sh + ".gdshader")
		for k: String in tex:
			var w := ORT + "tex/" + str(tex[k])
			if ResourceLoader.exists(w): m.set_shader_parameter(k, load(w))
		for k: String in par: m.set_shader_parameter(k, par[k])
		return m
	var stoff := func(basis: String, fein: String, kach: Vector2, par: Dictionary, sitz_ns := true) -> ShaderMaterial:
		return sm.call("fig_stoff", {tex_a = basis + "_a.jpg", tex_n = basis + "_n.jpg", tex_ns = basis + ("_ns.jpg" if sitz_ns else "_n.jpg"), tex_m = basis + "_m.png", tex_f = "detail_%s.png" % fein}, par.merged({kachel = kach}))
	var b := kind + "_" + n
	match n:
		"jacke": return stoff.call(b, "leder", Vector2(4.0, 4.0), {fein = .75, fein_farbe = .5, glanz = .42, lack = .08, falten = 1.0}) if muster == "fahrer" else stoff.call(b, "nylon", Vector2(23.0, 23.0), {fein = .35, fein_farbe = .5, glanz = .32, flaum = .30, falten = 1.0})
		"hose": return stoff.call(b, "denim", Vector2(5.6, 5.6), {fein = .9, fein_farbe = .85, glanz = .25, flaum = .12, falten = 1.0})
		"kapuze": return stoff.call(b, "trikot", Vector2(7.5, 7.5), {fein = .8, fein_farbe = .8, glanz = .2, flaum = .5}, false)
		"handschuhe": return stoff.call(b, "leder", Vector2(1.4, 2.0), {fein = .6, fein_farbe = .4, glanz = .4, lack = .1}, false)
		"schuhe": return stoff.call(b, "leder", Vector2(1.6, 1.6), {fein = .55 if muster == "fahrer" else .35, fein_farbe = .5 if muster == "fahrer" else .15, glanz = .4, lack = .15}, false)
		"haut": return sm.call("fig_haut", {tex_a = b + "_a.jpg", tex_n = b + "_n.jpg", tex_m = b + "_m.png", tex_f = "detail_haut.png"}, {})
		"auge": return sm.call("fig_auge", {tex_a = "auge_a.jpg"}, {})
		"haar": return sm.call("fig_haar", {tex = "haar.png"}, {kurz = 0.0, wurzel = Color(.225, .148, .102), spitze = Color(.375, .255, .172)} if muster == "leonie" else {kurz = 1.0, wurzel = Color(.170, .115, .080), spitze = Color(.33, .235, .165)})
		"teile": return sm.call("fig_teile", {}, {})
		"helm_integral", "helm_jet": return sm.call("fig_helm", {tex_a = n + "_a.jpg"}, {})
	var s := StandardMaterial3D.new(); var tx := func(f: String) -> Texture2D: return load(ORT + "tex/" + f) if ResourceLoader.exists(ORT + "tex/" + f) else null
	match n:
		"visier": s.albedo_color = Color(.035, .038, .045, .86); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .035; s.metallic = .35; s.metallic_specular = .9; s.cull_mode = BaseMaterial3D.CULL_DISABLED; s.clearcoat_enabled = true; s.clearcoat_roughness = .02
		"glas": s.albedo_color = Color(.55, .38, .20, .22); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .03; s.metallic_specular = .8; s.cull_mode = BaseMaterial3D.CULL_DISABLED
		"brauen": s.albedo_texture = tx.call(kind + "_brauen.png"); s.albedo_color = Color(.115, .066, .042) if muster == "leonie" else Color(.165, .110, .078); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .75; s.metallic_specular = .2
		"wimpern": s.albedo_texture = tx.call("wimpern.png"); s.albedo_color = Color(.03, .02, .016); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .7; s.cull_mode = BaseMaterial3D.CULL_DISABLED
		"zaehne": s.albedo_texture = tx.call("zaehne_a.jpg"); s.albedo_color = Color(.80, .76, .72); s.roughness = .22
	return s

func _materialien() -> void:
	for n: String in mesh:
		var mi: MeshInstance3D = mesh[n]
		for i in mi.mesh.get_surface_count():
			var o := mi.mesh.surface_get_material(i); var nm := str(o.resource_name) if o else "teile"
			if not mats.has(nm): mats[nm] = _mat(nm)
			mi.set_surface_override_material(i, mats[nm])
		if n == "brille" or n == "haar_offen" or n == "haar_helm": mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

func _qualitaet(p: String) -> void:
	preset = p; if skel == null: return
	var tief := p == "niedrig"
	if mats.has("haar"): (mats.haar as ShaderMaterial).shader = load(ORT + ("fig_haar_einfach.gdshader" if tief or p == "mittel" else "fig_haar.gdshader"))
	if mats.has("haut"): (mats.haut as ShaderMaterial).set_shader_parameter("streuung", 0.0 if tief else .34)
	for n: String in mesh: (mesh[n] as MeshInstance3D).lod_bias = {niedrig = .5, mittel = .8, hoch = 1.0, ultra = 1.6}.get(p, 1.0)
	for n: String in ["haar_offen", "haar_helm"]: if mesh.has(n): (mesh[n] as MeshInstance3D).lod_bias = {niedrig = 1.5, mittel = 3.0, hoch = 5.0, ultra = 8.0}.get(p, 5.0)
	for n: String in ["brille", "haar_helm"]: if mesh.has(n): (mesh[n] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tief else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Helm wechseln: "integral", "jet" (mit Brille) oder "ohne"
func helm(art: String) -> void:
	if art == "integral" and not mesh.has("helm_integral"): art = "jet"
	helm_art = art
	var z := func(n: String, an: bool) -> void: if mesh.has(n): (mesh[n] as MeshInstance3D).visible = an
	z.call("helm_integral", art == "integral"); z.call("helm_jet", art == "jet"); z.call("brille", art == "jet"); z.call("haar_offen", art == "ohne"); z.call("haar_helm", art != "ohne")

func farbe(c: Color) -> void: aussehen({jacke = "#" + c.to_html(false), helm_art = helm_art})

## Kleidung und Helm umfaerben. Schluessel siehe Kopf der Datei; "" oder fehlend = Serienfarbe
func aussehen(d: Dictionary) -> void:
	if skel == null: return
	var um := func(mat: String, schl: String, par: String) -> void:
		if not mats.has(mat): return
		var h := str(d.get(schl, "")); var an := h != "" and Color.html_is_valid(h); var c := Color.html(h) if an else Color.WHITE; c.a = 1.0 if an else 0.0; var m := mats[mat] as ShaderMaterial
		m.set_shader_parameter(par, c); var g: Array = GRUND.get(kind + "_" + mat, []); if g.size() == 2: m.set_shader_parameter("grund", g[0]); m.set_shader_parameter("grund_hell", g[1])
	um.call("jacke", "jacke", "farbe"); um.call("hose", "hose", "farbe"); um.call("handschuhe", "handschuhe", "farbe")
	for h: String in ["helm_integral", "helm_jet"]:
		um.call(h, "helm", "farbe"); um.call(h, "helm2", "farbe2")
		if mats.has(h): (mats[h] as ShaderMaterial).set_shader_parameter("matt", 1.0 if d.get("matt", false) else 0.0); (mats[h] as ShaderMaterial).set_shader_parameter("metallisch", 1.0 if d.get("metallic", false) else 0.0)
	if mats.has("visier"): (mats.visier as StandardMaterial3D).albedo_color = VISIER.get(str(d.get("visier", "dunkel")), VISIER.dunkel)
	if d.has("helm_art") and not (_stehend and kind == "leonie"): helm(str(d.helm_art))

func _aussehen_lesen() -> void:
	if kind != "fahrer" or not eigener: return
	var g := get_node_or_null("/root/Game"); if g and g.state is Dictionary and g.state.get("figur") is Dictionary: aussehen(g.state.figur)

func first_person(an: bool) -> void:
	for n: String in ["koerper", "helm_integral", "helm_jet", "brille", "haar_offen", "haar_helm", "kapuze"]:
		if mesh.has(n): (mesh[n] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if an else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func _gesagt(wer: String, _text: String, sek: float) -> void: if wer.to_lower() == kind: _sag = maxf(sek * .8, .6)

# ================================================================ Skelett-Rechnung (Figurraum, Drehungen relativ zur Ruhehaltung)
func _fk(von := 0) -> void:
	for i in range(von, L.size()):
		var p := pa[i]
		if p < 0: R[i] = L[i]; P[i] = rh[i] + wurzel
		else: R[i] = R[p] * L[i]; P[i] = P[p] + R[p] * (rh[i] - rh[p])

func _setz(i: int, g: Quaternion) -> void:
	var p := pa[i]; L[i] = (R[p].inverse() * g) if p >= 0 else g; R[i] = g

func _pkt(i: int, ruhe: Vector3) -> Vector3: return P[i] + R[i] * (ruhe - rh[i])

func _rahmen(x: Vector3, n: Vector3) -> Basis:
	x = x.normalized(); var y := n.cross(x).normalized(); return Basis(x, y, x.cross(y))

## Arm/Bein: Ziel fuer das Handgelenk/den Knoechel, pol = Richtung von Ellbogen/Knie
func _ik(a: int, b: int, c: int, ziel: Vector3, pol: Vector3, ruhe_n: Vector3, l: Vector2) -> void:
	var A := P[a]; var d := ziel - A; var D := clampf(d.length(), absf(l.x - l.y) + .02, (l.x + l.y) * .9992); d = d.normalized() if d.length_squared() > 1e-8 else Vector3.DOWN
	var ca := clampf((l.x * l.x + D * D - l.y * l.y) / (2.0 * l.x * D), -1.0, 1.0); var q := pol - d * pol.dot(d)
	if q.length_squared() < 1e-6: q = d.cross(Vector3.RIGHT)
	q = q.normalized(); var K := A + (d * ca + q * sqrt(maxf(0.0, 1.0 - ca * ca))) * l.x; var T := A + d * D; var n := d.cross(q)
	_setz(a, (_rahmen(K - A, n) * _rahmen(rh[b] - rh[a], ruhe_n).transposed()).get_rotation_quaternion()); P[b] = K
	_setz(b, (_rahmen(T - K, n) * _rahmen(rh[c] - rh[b], ruhe_n).transposed()).get_rotation_quaternion()); P[c] = T

func _hand(s: String, ziel: Vector3, laengs: Vector3, quer: Vector3, pol: Vector3) -> void:
	## ziel = Handmitte am Griff; laengs = Richtung Handgelenk -> Finger; quer = Zeigefinger -> kleiner Finger
	var h: int = bi["hand_" + s]; laengs = laengs.normalized(); quer = (quer - laengs * quer.dot(laengs)).normalized(); var fl := laengs.cross(quer) * (-1.0 if s == "l" else 1.0)
	var g := (Basis(laengs, quer, fl) * (_handachse[s] as Basis).transposed()).get_rotation_quaternion()
	var w := ziel - laengs * .082 - fl * .030
	_ik(bi["upperarm_" + s], bi["lowerarm_" + s], h, w, pol, rn["upperarm_" + s], laenge["upperarm_" + s])
	# Unterarm traegt die halbe Drehung mit, damit das Handgelenk nicht auswringt
	var lo: int = bi["lowerarm_" + s]; var ach := (P[h] - P[lo]).normalized(); var rel := g * R[lo].inverse(); var dreh := _drall(rel, ach) * .55; _setz(lo, Quaternion(ach, dreh) * R[lo]); _setz(h, g)

func _drall(q: Quaternion, a: Vector3) -> float: return wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(a), q.w), -PI, PI)

func _bein_ik(s: String, sohle: Vector3, kipp: float, yaw: float, pol: Vector3) -> void:
	## sohle = Auflagepunkt unter dem Ballen; kipp > 0 = Zehen hoch; yaw > 0 = Zehen nach aussen
	var sg := -1.0 if s == "l" else 1.0; var g := Quaternion(Vector3.UP, -yaw * sg) * Quaternion(Vector3.RIGHT, kipp); var f: int = bi["foot_" + s]; var ba := rh[bi["ball_" + s]]; ba.y = rh[f].y - _sohle
	_ik(bi["thigh_" + s], bi["calf_" + s], f, sohle - g * (ba - rh[f]), pol, rn["thigh_" + s], laenge["thigh_" + s]); _setz(f, g); L[bi["ball_" + s]] = Quaternion.IDENTITY

func _finger(s: String, dt: float) -> void:
	var f: Dictionary = _fing_ist[s]; var g: Array = GRIFF[f.ziel]
	if f.griff != f.ziel or f.has("extra"):
		var so := PackedFloat32Array(); for k in 4: for j in 3: so.append(g[k][j])
		so.append(g[4][0]); so.append(g[4][1]); f.soll = so; f.griff = f.ziel
		if f.w.size() != so.size(): f.w = so.duplicate()
	var w: PackedFloat32Array = f.w; var k := 1.0 - exp(-dt * 14.0); var ax: Basis = _handachse[s]; var sg := 1.0 if s == "l" else -1.0
	for i in w.size(): w[i] += (f.soll[i] - w[i]) * k
	f.w = w
	for a in 4:
		var na: String = FINGER[a]
		for j in 3: L[bi["%s_0%d_%s" % [na, j + 1, s]]] = Quaternion(ax.y * sg, w[a * 3 + j])
	# Daumen: beugt ueber die Handflaeche
	var dq := Quaternion(ax.x, sg * w[13] * .9); L[bi["thumb_01_" + s]] = dq * Quaternion(ax.y * sg, -w[12] * .35); var da := (rh[bi["thumb_03_" + s]] - rh[bi["thumb_02_" + s]]).normalized(); var db := da.cross(ax.z + ax.x * .6).normalized(); L[bi["thumb_02_" + s]] = Quaternion(db, w[12] * .7); L[bi["thumb_03_" + s]] = Quaternion(db, w[12] * .7)

func _schreiben() -> void:
	for i in L.size():
		skel.set_bone_pose_rotation(i, (rbi[pa[i]] * L[i] * rb[i]) if pa[i] >= 0 else (R[i] * rb[i]))
	skel.set_bone_pose_position(0, rl[0] + wurzel)

# ================================================================ Moped-Marker
func _marke(n: String) -> Transform3D:
	if visual and is_instance_valid(visual) and visual.has_method("marker"):
		var m: Node3D = visual.marker(n)
		if m and m.is_inside_tree() and is_inside_tree(): return global_transform.affine_inverse() * m.global_transform
		if m: return visual.transform * m.transform
	return Transform3D(Basis(), ERSATZ.get(n, Vector3.ZERO))

func _oberkoerper(ziel_h: Vector3, N: float, roll: float, yaw: float, bn: float) -> void:
	## N = Vorneigung der Brust; bn = Beckenkippung nach hinten; roll > 0 rechts, yaw > 0 rechts
	var p: int = bi.pelvis; var rest := N + bn
	L[p] = Quaternion(Vector3.UP, -yaw * .10) * Quaternion(Vector3.BACK, -roll * .22) * Quaternion(Vector3.RIGHT, bn); R[p] = L[p]; wurzel = ziel_h - R[p] * _hip_off - rh[p]; P[p] = ziel_h - R[p] * _hip_off
	var q := Quaternion(Vector3.UP, -yaw * .30) * Quaternion(Vector3.BACK, -roll * .26) * Quaternion(Vector3.RIGHT, -rest / 3.0)
	for n: String in ["spine_01", "spine_02", "spine_03"]: L[bi[n]] = q
	for n: String in ["spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "clavicle_r", "upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]:
		var i: int = bi[n]; var v := pa[i]; R[i] = R[v] * L[i]; P[i] = P[v] + R[v] * (rh[i] - rh[v])

func _kopf(yaw: float, nick: float, roll: float) -> void:
	## Blickrichtung im Figurraum: yaw rechts +, nick hoch +, roll rechts +
	var z := Quaternion(Vector3.UP, -yaw) * Quaternion(Vector3.RIGHT, nick) * Quaternion(Vector3.BACK, -roll); var b := R[bi.spine_03]; var rel := b.inverse() * z; var w := rel.get_angle(); if w > PI: w = TAU - w
	if w > 1.45: z = b.slerp(z, 1.45 / w)
	_setz(bi.neck_01, b.slerp(z, .42)); P[bi.head] = P[bi.neck_01] + R[bi.neck_01] * (rh[bi.head] - rh[bi.neck_01]); _setz(bi.head, z)

func _schulter(s: String, hoch: float, vor: float) -> void:
	var sg := -1.0 if s == "l" else 1.0; var c: int = bi["clavicle_" + s]; var u: int = bi["upperarm_" + s]; L[c] = Quaternion(Vector3.BACK, sg * hoch) * Quaternion(Vector3.UP, sg * vor); R[c] = R[pa[c]] * L[c]; P[u] = P[c] + R[c] * (rh[u] - rh[c])

# ================================================================ Je Bild
func update_state(st: RefCounted, dt: float) -> void:
	if skel == null: return
	dt = clampf(dt, 0.0005, 0.05); _t += dt
	if _puppe: _puppe_lesen(dt); return
	if _stehend: return
	_dynamik(st, dt)
	if kind == "leonie": _ziel_leonie(st, dt)
	else: _ziel_fahrer(st, dt)
	_schieb_takt(st, dt)
	if _auf < 1.0: _aufsteig_mischung(dt)
	_fertig(dt)

func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))

func _dynamik(st: RefCounted, dt: float) -> void:
	var B: Basis = st.transform.basis; var v: Vector3 = st.velocity; var a := (v - _v_alt) / dt; _v_alt = v
	if a.length() > 90.0: a = Vector3.ZERO
	_acc = _acc.lerp(a, 1.0 - exp(-dt * 22.0)); var al := _acc * B; var flug: bool = st.airborne
	# Traegheit: Beschleunigung kippt nach hinten, Bremsen nach vorn, Schlaege stauchen
	var F := Vector3(clampf(-al.z, -14.0, 14.0) * -.030, clampf(-al.y, -40.0, 40.0) * .0021, clampf(al.x + B.x.dot(Vector3.UP) * -0.0, -10.0, 10.0) * -.010)
	var knall: Variant = st.get("clutch_kick"); if knall != null: F.x -= float(knall) * .16; F.y += float(knall) * .03   # Kupplung knallt: Kopf und Oberkoerper reissen nach hinten
	_nv += ((F - _n) * Vector3(FEDER_K, 210.0, FEDER_K) - _nv * Vector3(FEDER_D, 15.0, FEDER_D)) * dt; _n += _nv * dt; _n = _n.clamp(Vector3(-.55, -.10, -.35), Vector3(.45, .13, .35))
	var tempo: float = absf(st.speed); var wh: bool = st.wheelie; var gel: bool = str(st.surface_r) in ["gravel", "dirt", "grass", "forest"]
	_whe = _weich(_whe, clampf(st.pitch / .75, 0.0, 1.0) if wh else 0.0, dt, 9.0); _sto = _weich(_sto, 1.0 if st.stoppie else 0.0, dt, 10.0); _air = _weich(_air, 1.0 if flug else 0.0, dt, 12.0 if flug else 7.0)
	_steh = _weich(_steh, 1.0 if (flug or (gel and tempo > 5.5 and not wh)) and st.trick == "" else 0.0, dt, 7.0 if flug else 4.5)
	_tuck = _weich(_tuck, clampf((tempo - 12.0) / 10.0, 0.0, 1.0) * clampf(st.throttle * 1.3, 0.0, 1.0) * (1.0 if st.body_z < -.25 else .45), dt, 3.0)
	_rueck = _weich(_rueck, 1.0 if st.speed < -.25 else 0.0, dt, 6.0); _gas = _weich(_gas, st.throttle, dt, 14.0); _kup = _weich(_kup, st.clutch, dt, 22.0); _br = _weich(_br, st.brake_f, dt, 18.0); _bh = _weich(_bh, st.brake_r, dt, 14.0)
	_fahrt = _weich(_fahrt, tempo, dt, 5.0); _whe_t = _whe_t + dt if wh else 0.0
	var ku: float = clampf(st.steer * 1.0 + st.lean * .55, -.95, .95); _schau = _weich(_schau, ku, dt, 6.0)
	for k: String in _trick: _trick_v[k] = _weich(_trick_v[k], 1.0 if st.trick == k else 0.0, dt, 17.0); _trick[k] = _weich(_trick[k], _trick_v[k], dt, 17.0)   # zwei Stufen: laeuft weich an
	if st.gear != _gang: _schalt_r = 1.0 if st.gear > _gang else -1.0; _gang = st.gear; _schalt = 1.0
	_schalt = maxf(0.0, _schalt - dt * 4.2)
	# Wind im Figurraum
	var w := -v * B; _wind = _wind.lerp(w, 1.0 - exp(-dt * 8.0))
	if _emo_t > 0.0: _emo_t -= dt
	else: _emo = "" if _emo_k < .02 else _emo
	_emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 9.0)

func _boden(st: RefCounted, x: float, z: float) -> float:
	## Hoehe des Bodens unter (x, z) im Figurraum
	var T: Transform3D = st.transform; var n := (Vector3.UP * T.basis).normalized(); var p0 := Vector3.ZERO
	if st.contact_r: p0 = T.affine_inverse() * (st.pos_r as Vector3)
	if absf(p0.y) > .5: p0 = Vector3.ZERO
	return p0.y - (n.x * (x - p0.x) + n.z * (z - p0.z)) / maxf(n.y, .3)

func _ziel_fahrer(st: RefCounted, dt: float) -> void:
	var sitz := _marke("ik_seat").origin; var gl := _marke("ik_hand_l"); var gr := _marke("ik_hand_r"); var fl := _marke("ik_foot_l").origin; var fr := _marke("ik_foot_r").origin
	var su: float = smoothstep(0.0, 1.0, _trick.superman); var nh: float = smoothstep(0.0, 1.0, _trick.nohander); var ta: float = smoothstep(0.0, 1.0, _trick.tabletop); var hc: float = smoothstep(0.0, 1.0, _trick.heelclicker); var bx: float = st.body_x; var bz: float = st.body_z; var tempo: float = absf(st.speed)
	# Mit Leonie hintendrauf waere sie im Weg: dann Beine seitlich weg statt flach nach hinten
	var nf := 0.0; var par := get_parent(); if par and par.get("passenger") != null and is_instance_valid(par.get("passenger")): nf = su; su = 0.0
	# --- Becken
	var h0 := sitz + Vector3(0, .095, 0); var ra := (fl + fr) * .5
	var h := h0 + Vector3(bx * .045, maxf(-_n.y, -.012) * (1.0 - _steh), clampf(bz, -1.0, 1.0) * .10 + _whe * .10 - _tuck * .0 + _tuck * .04 - _sto * .05)
	var auf := Vector3(bx * .05, ra.y + .76 - _n.y * 1.6 - .05 * _air * clampf(st.velocity.y * -.1, -.6, .6), ra.z + .26 + bz * .12); h = h.lerp(auf, _steh * (1.0 - _whe * .7))
	var griff := (gl.origin + gr.origin) * .5
	h = h.lerp(griff + Vector3(0, .30, .98), su); h = h.lerp(h0 + Vector3(0, .22, -.06), nf); h = h.lerp(h0 + Vector3(0, .10, -.02), nh * (1.0 - su)); h = h.lerp(h0 + Vector3(.16, .20, .02), ta); h = h.lerp(griff + Vector3(0, .10, .42), hc)
	# --- Oberkoerper: Vorneigung so, dass die Arme passend gestreckt sind
	var stre := lerpf(lerpf(lerpf(.90, .83, _tuck), .86, _steh), .985, _whe); stre = lerpf(stre, .80, _sto); stre = lerpf(stre, .97, su); var ar: Vector2 = laenge.upperarm_l; var al := ar.x + ar.y
	var roll := -float(st.lean) * .20 + bx * .10 + _n.z + ta * .35; var yaw := _schau * .28 - _rueck * .55; var bn := .17 - .35 * maxf(0.0, _lang) - su * 1.1; var N := _lang if _lang != 0.0 else .3
	var wl := gl.origin + Vector3(0, .045, .075); var wr_ := gr.origin + Vector3(0, .045, .075); var alt := N; var fa := 0.0
	for i in 4:
		_oberkoerper(h, N, roll, yaw, bn); var f := (P[bi.upperarm_l].distance_to(wl) + P[bi.upperarm_r].distance_to(wr_)) * .5 - stre * al
		if absf(f) < .003: break
		var g := -.42 if i == 0 or absf(N - alt) < 1e-4 else clampf((f - fa) / (N - alt), -.60, -.18); fa = f; alt = N; N = clampf(N - clampf(f / g, -.25, .25), -.40, 1.55)
	_lang = _weich(_lang, N, dt, 16.0); N = _lang - _n.x * (1.0 - _tuck * .4) + _rueck * .05; N = lerpf(N, .05, nh * (1.0 - su))
	_oberkoerper(h, N, roll, yaw, bn)
	var halt := 1.0 - smoothstep(0.0, .5, nh)                                          # freihaendig: Korrektur weich ausblenden, sonst ruckt der Kopf
	var N0 := N
	for i in 3:                                                                        # Arme duerfen nie reissen
		var zu := maxf(P[bi.upperarm_l].distance_to(wl), P[bi.upperarm_r].distance_to(wr_)) - .992 * al
		if zu <= 0.0 or halt <= 0.0: break
		N += zu * 2.2 * halt; _oberkoerper(h, N, roll, yaw, bn)
	_streck = _weich(_streck, N - N0, dt, 30.0)
	if absf(N0 + _streck - N) > 1e-4: N = N0 + _streck; _oberkoerper(h, N, roll, yaw, bn)
	# --- Kopf: Blick in die Kurve, bleibt gegen den Horizont aufrecht
	var kn: float = -float(st.pitch) * .55 + .03 + _tuck * .10 + sin(_t * .9) * .008; var ky := _schau * .85 - _rueck * 1.65; var kr: float = -float(st.lean) * KOPF_AUFRECHT + sin(_t * .7) * .01
	if tempo < .5: ky += sin(_t * .43) * .22 * (1.0 if sin(_t * .19) > .2 else .15)
	_kopf(lerpf(ky, 0.0, su), lerpf(kn, .35, su), kr)
	# --- Arme
	var ho := _tuck * .3 + _steh * .55 + _sto * .3
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var g := gl if s == "l" else gr; var qx := g.basis.x.normalized() * sg; var gz := (_gas * .55 if s == "r" else 0.0)
		var vor := Vector3(0, -.42 + gz * 1.1, -.90).normalized(); var ziel := g.origin + Vector3(0, .012, .008); var pol := Vector3(sg * .95, lerpf(-.62, .25, ho), .50)
		_schulter(s, .04 + _tuck * .10 + _sto * .08, .06 + .10 * _tuck + .16 * _whe)
		var gr_: String = "lenker"
		if s == "l" and _kup > .03 or s == "r" and _br > .03 or tempo < .4: gr_ = "hebel"
		var e := _emo_k if s == "l" and nh + su < .1 else 0.0; var sch: Vector3 = P[bi["upperarm_" + s]]
		if e > .01 and _emo != "":
			var z2 := sch + Vector3(-.30, .42, -.10); var v2 := Vector3(-.2, 1.0, -.1); var q2 := Vector3(-.3, 0, 1.0); var f2 := "faust"
			match _emo:
				"winken": z2 = sch + Vector3(-.42, -.30 + .02 * sin(_t * 9.0), -.30); v2 = Vector3(-.75, -.55, -.35); q2 = Vector3(.2, -.4, .8); f2 = "offen"
				"daumen": z2 = sch + Vector3(-.12, .08, -.42); v2 = Vector3(.35, .15, -.9); q2 = Vector3(.1, -1.0, -.1); f2 = "daumen"
				"jubel": z2 += Vector3(0, .05 * sin(_t * 13.0), 0)
				"schimpfen": z2 = sch + Vector3(-.10, .22 + .05 * sin(_t * 17.0), -.32)
			ziel = ziel.lerp(z2, e); vor = vor.slerp(v2.normalized(), e); qx = qx.lerp(q2, e); gr_ = f2 if e > .4 else "locker"; pol = pol.lerp(Vector3(sg, -.6, .2), e)
		if nh > .01:
			var o := nh * (1.0 - su); ziel = ziel.lerp(sch + Vector3(sg * .46, .26 + .03 * sin(_t * 8.0 + sg), .06), o) + Vector3(sg * .12, .10, .1) * sin(PI * o); vor = vor.slerp(Vector3(sg * .62, .78, .05).normalized(), o); qx = qx.lerp(Vector3(0, .2, 1.0), o); pol = pol.lerp(Vector3(sg * .3, -.7, .7), o); gr_ = "offen" if o > .3 else gr_
		_fing_ist[s].ziel = gr_
		if gr_ == "hebel": _hebel(s, _kup if s == "l" else _br)
		_hand(s, ziel, vor, qx, pol)
	# --- Beine
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ra_ := fl if s == "l" else fr; var ziel := ra_ + Vector3(0, 0, -.01); var kipp := -.04 - .22 * _steh * clampf(_n.y * 6.0, -1.0, 1.0); var gier := .16 + .10 * _steh; var pol := Vector3(sg * (.30 - .16 * _steh), .45, -1.0)
		var aus := _platz(s, ziel, kipp, gier, pol); ziel += Vector3(sg * aus.x, 0, -aus.y); pol.x += sg * aus.z
		if s == "r": kipp -= _bh * .20; ziel.y -= _bh * .012; ziel.z -= .03 * _bh
		elif _schalt > 0.0: var k := sin(PI * (1.0 - _schalt)); kipp += k * (.34 if _schalt_r > 0.0 else -.34); ziel += Vector3(.012, .018 * _schalt_r, -.045) * k
		# Fuss runter: im Stand links, beim Rueckwaertsschieben abwechselnd, im Rutschen innen
		var innen: bool = (st.lean < 0.0) == (s == "l"); var stand: bool = st.contact_r and not st.airborne and tempo < 1.1; var soll := 0.0; var bo := Vector3.ZERO; var bk := 0.0
		if stand and st.speed >= -.2: soll = 1.0 if (s == "l" and st.lean < .10) or (s == "r" and st.lean > .10) else 0.0; bo = Vector3(sg * .33, _boden(st, sg * .33, .02), .02)
		elif st.speed < -.2 and st.speed > -3.5: soll = 1.0; var ph := fposmod(_t * 1.5 + (.5 if s == "l" else 0.0), 1.0); var hu := maxf(0.0, sin(ph * TAU)) * .10; bo = Vector3(sg * .31, _boden(st, sg * .31, .1) + hu, .05 + .20 * cos(ph * TAU)); bk = .25 * hu * 10.0
		elif innen and st.contact_r and not st.wheelie and tempo > 2.0 and tempo < 19.0 and (absf(st.slip_side) > 1.5 or (absf(st.lean) > .55 and str(st.surface_r) in ["gravel", "dirt", "grass", "forest"])): soll = 1.0; bo = Vector3(sg * .46, _boden(st, sg * .46, -.42) + .035 + .015 * sin(_t * 23.0), -.42); bk = .30
		_fuss[s] = move_toward(_fuss[s], soll, dt * (3.6 if soll > .5 else 4.4)); var w := smoothstep(0.0, 1.0, _fuss[s])
		if soll > .5: _fuss_t[s] = bo if _fuss[s] < .1 else (_fuss_t[s] as Vector3).lerp(bo, 1.0 - exp(-dt * 16.0))
		if w > 0.0: ziel = ziel.lerp(_fuss_t[s], w) + Vector3(sg * .10, .05, 0) * sin(PI * w); kipp = lerpf(kipp, bk, w); gier = lerpf(gier, .22, w); pol = pol.lerp(Vector3(sg * .45, .3, -1.0), w)
		if su > 0.0: ziel = ziel.lerp(h + Vector3(sg * (.13 + .03 * sin(_t * 5.0)), .10 + .02 * sin(_t * 6.0 + sg), .86), su) + Vector3(sg * .16, 0, 0) * sin(PI * su); kipp = lerpf(kipp, -1.65, su); pol = pol.lerp(Vector3(sg * .3, -.8, -.4), su)
		if nf > 0.0: ziel = ziel.lerp(h + Vector3(sg * (1.02 + .015 * sin(_t * 6.0)), -.40 + .03 * sin(_t * 5.0 + sg), -.10), nf); kipp = lerpf(kipp, -.45, nf); gier = lerpf(gier, .9, nf); pol = pol.lerp(Vector3(sg * .15, .7, -.7), nf)   # Beine gestreckt zur Seite, unter den Armen durch
		if ta > 0.0: ziel = ziel.lerp(ra_ + (Vector3(-.10, .30, .06) if s == "l" else Vector3(.06, .06, .10)), ta); pol = pol.lerp(Vector3(sg * .5, .6, -1.0), ta)
		if hc > 0.0: ziel = ziel.lerp(griff + Vector3(sg * (.05 + .10 * absf(sin(_t * 6.0))), .26, -.34), hc) + Vector3(sg * .34, .10, -.05) * sin(PI * hc); kipp = lerpf(kipp, .5, hc); pol = pol.lerp(Vector3(sg * 1.4, .8, .2), hc)
		_bein_ik(s, ziel, kipp, gier, pol)

func _hebel(s: String, zug: float) -> void:
	var f: Dictionary = _fing_ist[s]; f.griff = ""; f.w = f.w if f.w.size() == 14 else PackedFloat32Array([.4, .6, .4, .5, .7, .4, 1.1, 1.3, .8, 1.1, 1.2, .8, .5, .7]); var a: Array = GRIFF.hebel; var b: Array = GRIFF.lenker
	for k in 2: for j in 3: f.w[k * 3 + j] = lerpf(f.w[k * 3 + j], lerpf(a[k][j], float(b[k][j]) * .92, zug), .35)

# ---------------------------------------------------------------- Leonie
func _ziel_leonie(st: RefCounted, dt: float) -> void:
	var sitz := _marke("ik_pass_seat").origin; var fl := _marke("ik_pass_foot_l").origin; var fr := _marke("ik_pass_foot_r").origin; var par := get_parent(); driver = par.get("rider") if par and par.get("rider") is Node3D else driver
	var dr: bool = driver != null and is_instance_valid(driver) and driver.get("skel") != null and not bool(driver.get("_puppe")); var wh: float = _whe
	if _whe_t > .55 and _whe_t < .60 and _emo == "": emote("jubel")
	if st.stoppie and _emo == "" and _sto > .5: emote("angst")
	_fest = _weich(_fest, clampf(_gas * 1.1 + wh * .8 + _sto + _air + (1.0 if _emo == "angst" else 0.0), 0.0, 1.0), dt, 5.0)
	var h := sitz + Vector3(float(st.body_x) * .02, .095 + maxf(-_n.y, -.012) * .9 + _air * .05, .02 - _fest * .035)
	var roll := -float(st.lean) * .12 + _n.z * 1.1; var yaw := _schau * .15; var ar: Vector2 = laenge.upperarm_l; var al := ar.x + ar.y
	# Haende am Bauch des Fahrers – oder am Haltebuegel, wenn vorn keiner sitzt
	var zl := _marke("ik_pass_hand_l").origin; var zr := _marke("ik_pass_hand_r").origin; var vl := Vector3(0, -.35, .93); var vr := vl; var ql := Vector3(-1, 0, 0); var qr := Vector3(1, 0, 0); var kopf_f := Vector3(0, 1.6, .2); var dq := Quaternion.IDENTITY
	if dr:
		# Flach an der Taille entlang: Flaeche der sitzenden Jacke liegt seitlich bei z -.19, vorn bei -.25 (Raum von spine_01, geprueft in dev/test_figuren.gd)
		var sp: int = driver.bi.spine_01; dq = driver.R[sp]; kopf_f = driver._pkt(driver.bi.head, driver.rh[driver.bi.head] + Vector3(0, .09, -.02)); var ba: Vector3 = driver._pkt(sp, driver.rh[sp])
		zl = ba + dq * (HAND_L + HAND_D); zr = ba + dq * Vector3(-HAND_L.x, HAND_L.y - .03, HAND_L.z); vl = dq * HAND_V; vr = dq * Vector3(-HAND_V.x, HAND_V.y, HAND_V.z); ql = dq * Vector3(0, -1, 0); qr = ql
		var auf_brett := smoothstep(.85, 1.0, driver._sitz); zl += dq * Vector3(0, 0, -.010) * auf_brett; zr += dq * Vector3(0, 0, -.004) * auf_brett      # Roller: Fahrer sitzt aufrechter, Finger sonst in der Jacke
	var N := lerpf(.10, .30, _fest) - _n.x * .55 + _tuck * .12; var bn := .12 - .2 * maxf(0.0, N)
	for i in 5:
		_oberkoerper(h, N, roll, yaw, bn); var zu := maxf(P[bi.upperarm_l].distance_to(zl), P[bi.upperarm_r].distance_to(zr)) - (HAND_A if dr else .97) * al
		if zu <= 0.0: break
		N += zu * 1.7
	# Helm an Helm vermeiden: seitlich vorbeischauen
	var seite := -1.0 if _schau < -.02 else 1.0; _yaw = _weich(_yaw, seite, dt, 2.2); var ko := _pkt(bi.head, rh[bi.head] + Vector3(0, .09, -.02)); var ab := Vector2(ko.x - kopf_f.x, ko.z - kopf_f.z).length(); var eng := clampf((.40 - ab) / .16, 0.0, 1.0) if dr else 0.0
	roll += _yaw * (.10 + .20 * eng); N -= .05 * eng; _oberkoerper(h, N, roll, yaw + _yaw * .10, bn)
	if dr:                                                                             # Helme duerfen sich nie durchdringen (Wheelie: Fahrer kommt nach hinten) -> zuruecklehnen
		var N0 := N
		for i in 5:
			var fehlt := .300 - _pkt(bi.head, rh[bi.head] + Vector3(0, .09, -.02)).distance_to(kopf_f)
			if fehlt <= .001: break
			N -= fehlt * 1.9; _oberkoerper(h, N, roll, yaw + _yaw * .10, bn)
		_abst = _weich(_abst, N0 - N, dt, 16.0); N = N0 - _abst; _oberkoerper(h, N, roll, yaw + _yaw * .10, bn)
	var ky := _schau * .7 + _yaw * (.22 + .10 * eng) + sin(_t * .37) * .30 * clampf(1.0 - _fahrt * .05, .25, 1.0); var kn: float = -float(st.pitch) * .5 + .02; var kr: float = -float(st.lean) * .62 + _yaw * .08
	if _emo == "angst": kn = lerpf(kn, -.45, _emo_k); ky = lerpf(ky, _yaw * .9, _emo_k)
	if _emo == "lachen": kn += _emo_k * (.18 + .05 * sin(_t * 16.0))
	if _emo == "schimpfen": ky += _emo_k * .18 * sin(_t * 9.0)
	_kopf(ky, kn, kr)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ziel := zl if s == "l" else zr; var vor := (vl if s == "l" else vr).normalized(); var q := ql if s == "l" else qr; var pol := Vector3(sg, HAND_P.y, HAND_P.z) if dr else Vector3(sg * 1.0, -.38, .25); _schulter(s, .05 + .06 * _fest, .22 + .10 * _fest); var gr := "umarmung" if dr else "lenker"; var sch: Vector3 = P[bi["upperarm_" + s]]; var e := 0.0; var z2 := ziel; var v2 := vor; var q2 := q; var f2 := gr
		match _emo:
			"jubel": if s == "l": e = _emo_k; z2 = sch + Vector3(-.17, .47 + .05 * sin(_t * 12.0), -.02 + .05 * sin(_t * 6.0)); v2 = Vector3(-.15, 1.0, -.05); q2 = Vector3(-.3, 0, 1.0); f2 = "faust"
			"winken": if s == "r": e = _emo_k; z2 = sch + Vector3(.30 + .07 * sin(_t * 10.0), .34, -.08); v2 = Vector3(.25 * sin(_t * 10.0) + .1, 1.0, -.1); q2 = Vector3(1.0, 0, .15); f2 = "offen"
			"daumen": if s == "r": e = _emo_k; z2 = sch + Vector3(.18, .05, -.36); v2 = Vector3(-.3, .2, -.9); q2 = Vector3(-.1, -1.0, -.1); f2 = "daumen"
			"schimpfen": if s == "r" and dr: e = _emo_k; z2 = driver.P[driver.bi.upperarm_r] + Vector3(.02, .115 + .05 * absf(sin(_t * 11.0)), .03); v2 = Vector3(-.25, -.15, -.95); q2 = Vector3(1.0, .1, -.2); f2 = "offen"
		if e > .01: ziel = ziel.lerp(z2, smoothstep(0.0, 1.0, e)) + Vector3(sg * .16, 0, .03) * sin(PI * e); vor = vor.slerp(v2.normalized(), e); q = q.lerp(q2, e); pol = pol.lerp(Vector3(sg, -.5, .3), e); gr = f2 if e > .35 else "locker"
		_fing_ist[s].ziel = gr; _hand(s, ziel, vor, q, pol)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var z := (fl if s == "l" else fr) + Vector3(0, .0, -.015); var pol := Vector3(sg * (.42 - .14 * _fest), .40, -1.0); var aus := _platz(s, z, -.03 - .10 * _fest, .14, pol); _bein_ik(s, z + Vector3(sg * aus.x, 0, -aus.y), -.03 - .10 * _fest, .14, pol + Vector3(sg * aus.z, 0, 0))

# ---------------------------------------------------------------- Platz neben dem Auspuff
## Hochgelegte Auspuffe laufen da, wo sonst die Wade ist. Dann steht der Fuss weiter vorn auf der Raste, etwas weiter aussen, und das Knie geht auf: so weit wie noetig.
static var _platz_buch := {}; var _platz_ist := {}; var _platz_key := ""; var _platz_uhr := 0
## -> (nach aussen, nach vorn, Knie auf) fuer ein Bein auf der Raste
func _platz(s: String, z: Vector3, kipp: float, gier: float, pol: Vector3) -> Vector3:
	if s == "l": _platz_uhr -= 1
	if _platz_uhr < 0 and visual and visual.get("varianten") is Dictionary:
		_platz_uhr = 30; var key := "%s/%s/%s" % [kind, visual.get("bike"), visual.varianten.get("auspuff", "stock")]
		if key != _platz_key: _platz_key = key; _platz_ist = _platz_buch.get(key, {})
	if _platz_key == "": return Vector3.ZERO
	if not _platz_ist.has(s): _platz_ist[s] = _platz_suchen(s, z, kipp, gier, pol); _platz_buch[_platz_key] = _platz_ist
	return _platz_ist[s]
func _platz_suchen(s: String, z: Vector3, kipp: float, gier: float, pol: Vector3) -> Vector3:
	var sg := -1.0 if s == "l" else 1.0; var raster := {}; var hin := global_transform.affine_inverse()
	for m: MeshInstance3D in visual.find_children("auspuff__*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree() or String(m.name).contains("flamme"): continue
		var T := hin * m.global_transform
		for f in m.mesh.get_surface_count():
			var vv: PackedVector3Array = m.mesh.surface_get_arrays(f)[Mesh.ARRAY_VERTEX]
			for n in range(0, vv.size(), 3):
				var q := T * vv[n]
				if q.x * sg > .06 and q.y > z.y + .012 and q.y < z.y + .45 and q.z > z.z - .30 and q.z < z.z + .34: raster[Vector3i((q * 50.0).round())] = q
	if raster.is_empty(): return Vector3.ZERO
	var pu := PackedVector3Array(raster.values()); var bester := Vector3.ZERO; var alt: Array[Quaternion] = L.duplicate(); var wert := -INF
	for i: int in 22:                                               # erst grob, dann rund um den besten Wert fein
		var aus := Vector3((i % 4) * .030, (i / 4 % 2) * .05, (i / 8) * .3) if i < 16 else Vector3(clampf(bester.x + [-.018, .018, -.009, .009, -.0045, .0045][i - 16], 0.0, .10), bester.y, bester.z)
		_bein_ik(s, z + Vector3(sg * aus.x, 0, -aus.y), kipp, gier, pol + Vector3(sg * aus.z, 0, 0)); _fk(); var frei := .005
		for g: Array in [["thigh_" + s, "calf_" + s, .080, .060], ["calf_" + s, "foot_" + s, .058, .045], ["foot_" + s, "ball_" + s, .040, .040]]:
			var A: Vector3 = P[bi[g[0]]]; var AB: Vector3 = P[bi[g[1]]] - A; var ll := AB.length_squared()
			for q: Vector3 in pu: var t := clampf((q - A).dot(AB) / ll, 0.0, 1.0); frei = minf(frei, q.distance_to(A + AB * t) - lerpf(g[2], g[3], t))
		var w := frei * 20.0 - aus.x - aus.y * .6 - aus.z * .08      # erst frei, dann so wenig wie moeglich verbiegen
		if w > wert: wert = w; bester = aus
		if i == 0 and frei >= .004: break
	for i in L.size(): L[i] = alt[i]
	_fk(); return bester

# ---------------------------------------------------------------- Schieben (Motor tot)
const SCHIEB_AB := .85                    ## Sekunden zum Ab- und Aufsteigen
const SCHIEB_SCHRITT := Vector2(.34, .70) ## Schrittlaenge bei 0 und bei 2,5 m/s
## Muss geschoben werden? Am eigenen Moped sagt es die Physik (_liegt), bei Mitspielern der tote Motor
func _schieb_noetig(st: RefCounted) -> bool:
	var p := get_parent(); var tot: bool = p.get("_liegt") == true if p and p.get("remote") == false and p.get("_liegt") != null else not st.engine_on
	if not tot or st.crashed or st.airborne or st.wheelie or absf(st.lean) > .6 or st.trick != "": return false
	var v := absf(float(st.speed)); return v < 3.4 if _sch_soll else v < 2.9 and st.throttle > .3 and st.contact_f and st.contact_r

func _schieb_takt(st: RefCounted, dt: float) -> void:
	var an := _schieb_noetig(st); _sch_t = _sch_t + dt if an != _sch_soll else 0.0
	if _sch_t > (.12 if an else .30): _sch_soll = an; _sch_t = 0.0; if not an: _nv = Vector3.ZERO
	if not _sch_soll and schieben_k <= 0.0: return
	schieben_k = move_toward(schieben_k, 1.0 if _sch_soll else 0.0, dt / SCHIEB_AB)
	if schieben_k <= 0.0: return
	var zl: Array[Quaternion] = L.duplicate(); var zw := wurzel; _pose_schieben(st, dt)
	if schieben_k >= 1.0: return
	# Ueberblenden Sitz <-> Schieben: das aeussere Bein schwingt ueber die Bank, die Haende bleiben am Lenker
	var k := smoothstep(.08, .95, schieben_k); var bo := sin(PI * clampf((schieben_k - .05) / .85, 0.0, 1.0)); var l := kind == "leonie"
	for i in L.size(): L[i] = zl[i].slerp(L[i], k)
	wurzel = zw.lerp(wurzel, k) + Vector3(0, (.24 if l else .15) * bo, 0)
	for s: String in (["l", "r"] if l else ["r"]):
		var sg := -1.0 if s == "l" else 1.0; L[bi["thigh_" + s]] = Quaternion(Vector3.BACK, sg * bo * (.80 if l else 1.20)) * Quaternion(Vector3.RIGHT, -bo * (.15 if l else .55)) * L[bi["thigh_" + s]]; L[bi["calf_" + s]] = L[bi["calf_" + s]] * Quaternion(Vector3.RIGHT, -bo * (.35 if l else .75))
	_fk(); _schieb_haende(1.0 if not l else smoothstep(.45, .9, schieben_k))

## Hoehe des Bodens unter (x, z) im Figurraum, folgt der Strasse auch am Berg (beide Aufstandspunkte)
func _boden_lang(st: RefCounted, x: float, z: float) -> float:
	if not (st.contact_f and st.contact_r): return _boden(st, x, z)
	var i: Transform3D = (st.transform as Transform3D).affine_inverse(); var a: Vector3 = i * (st.pos_r as Vector3); var b: Vector3 = i * (st.pos_f as Vector3)
	if absf(a.y) > .5 or absf(b.y) > .5 or absf(a.z - b.z) < .5: return _boden(st, x, z)
	var n: Vector3 = Vector3.UP * (st.transform as Transform3D).basis; return a.y + (b.y - a.y) * (z - a.z) / (b.z - a.z) - n.x / maxf(n.y, .3) * (x - a.x)

func _pose_schieben(st: RefCounted, dt: float) -> void:
	var l := kind == "leonie"; var v := float(st.speed); _sch_v = _weich(_sch_v, v, dt, 9.0); var va := absf(_sch_v); var geht := smoothstep(.06, .45, va)
	_sch_kraft = _weich(_sch_kraft, clampf(float(st.throttle), 0.0, 1.0) * (1.0 - .45 * clampf(va / 2.5, 0.0, 1.0)) + clampf(float(st.pitch), 0.0, .2) * 1.5, dt, 4.0)
	# Schrittfolge haengt am Weg, nicht an der Zeit: so rutscht kein Fuss
	var schritt := lerpf(SCHIEB_SCHRITT.x, SCHIEB_SCHRITT.y, clampf(va / 2.5, 0.0, 1.0)) * (.94 if l else 1.0); _sch_ph = fposmod(_sch_ph + _sch_v * dt / (2.0 * schritt), 1.0); var stand := lerpf(.66, .58, clampf(va / 2.5, 0.0, 1.0)); var A := stand * schritt * geht
	var ph := _sch_ph * TAU + (1.1 if l else 0.0); var wipp := cos(ph * 2.0) * .016 * geht; var wieg := sin(ph) * .016 * geht
	var gl := _marke("ik_hand_l").origin; var gr := _marke("ik_hand_r").origin; var hl := _marke("ik_pass_hand_l").origin; var hr := _marke("ik_pass_hand_r").origin
	# Standplatz: Fahrer links neben dem Tank, Mitfahrerin hinter dem Ruecklicht
	var x0 := -.43; var z0 := gl.z + .50
	if l: x0 = 0.0; z0 = (hl.z + hr.z) * .5 + .74
	_sch_y = _weich(_sch_y, _boden_lang(st, x0, z0), dt, 14.0) if schieben_k > .05 else _boden_lang(st, x0, z0)
	var steh: float = _hip0.y + float(masse.get("sohle", .027)) - .045 - .050 * geht - .055 * _sch_kraft; var h := Vector3(x0 + wieg, _sch_y + steh + wipp, z0 - .03 * _sch_kraft)
	var N := (.34 + .20 * _sch_kraft) if not l else (.42 + .26 * _sch_kraft); var roll := .20 if not l else 0.0; var yaw := (.34 if not l else 0.0) + sin(ph) * .06 * geht; var ar: Vector2 = laenge.upperarm_l; var al := ar.x + ar.y; var zl := gl if not l else hl; var zr := gr if not l else hr
	var wl := zl + Vector3(0, .045, .075); var wr_ := zr + Vector3(0, .045, .075)
	for i in 6:                                                                        # so weit vorbeugen, bis beide Haende bequem hinkommen
		_oberkoerper(h, N, roll, yaw, .06); var zu := maxf(P[bi.upperarm_l].distance_to(wl), P[bi.upperarm_r].distance_to(wr_)) - (.93 if not l else .90) * al
		if zu <= .002: break
		N += zu * 1.1; roll += zu * (.55 if not l else 0.0); h.x += zu * (.25 if not l else 0.0); h.z -= zu * .30
	_kopf((-.10 if not l else .32 * (1.0 - .6 * _sch_kraft)) + sin(_t * .5) * .16, -.02 - float(st.pitch) * .3 + (.10 if l else 0.0), -float(st.lean) * .5)
	_schieb_haende(1.0)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var p := fposmod(_sch_ph + (0.0 if s == "l" else .5) + (.18 if l else 0.0), 1.0); var zf := 0.0; var hoch := 0.0; var kipp := 0.0
		if p < stand: var q := p / stand; zf = lerpf(-A, A, q); kipp = lerpf(.26, 0.0, smoothstep(0.0, .22, q)) * geht - .62 * smoothstep(.62, 1.0, q) * geht
		else: var q := (p - stand) / (1.0 - stand); zf = lerpf(A, -A, smoothstep(0.0, 1.0, q)); hoch = sin(PI * q) * (.055 + .035 * geht) * geht; kipp = lerpf(-.62, .26, smoothstep(.05, .8, q)) * geht
		var breit := (.085 if l else .075) + .035 * (1.0 - geht); var x := x0 + sg * breit + (.0 if l else -.03); var z := z0 + (.10 + .16 * _sch_kraft) * lerpf(.55, 1.0, geht) + zf + (0.0 if geht > .5 else sg * .06 * (1.0 - geht * 2.0)); if kipp > 0.0: hoch += .012 * kipp
		_bein_ik(s, Vector3(x, _boden_lang(st, x, z) + hoch, z), kipp, .10, Vector3(sg * .10, .15, -1.0))

## Haende an Lenker (Fahrer) bzw. Haltebuegel (Mitfahrerin). k = 0..1 von der jetzigen Handlage dorthin
func _schieb_haende(k: float) -> void:
	var l := kind == "leonie"
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var m := _marke(("ik_pass_hand_" if l else "ik_hand_") + s); var ziel := m.origin + Vector3(0, .012, .008); var qx := Vector3(sg, 0, 0) if l else m.basis.x.normalized() * sg; var vor := Vector3(0, -.38, -.92).normalized(); var pol := Vector3(sg * .85, -.70, .35)
		if not l: vor = (Vector3(.55, -.40, -.75) if s == "r" else Vector3(.10, -.45, -.88)).normalized(); pol = Vector3(-.9, -.45, .5) if s == "l" else Vector3(.15, -1.0, .35)
		if k < 1.0: var h: int = bi["hand_" + s]; var ax: Basis = _handachse[s]; ziel = (P[h] + R[h] * (ax * Vector3(.082, 0, .030))).lerp(ziel, k); vor = (R[h] * ax.x).slerp(vor, k); qx = (R[h] * ax.y).lerp(qx, k)
		_schulter(s, .05, .20 + .10 * _sch_kraft); _fing_ist[s].ziel = "lenker"; _hand(s, ziel, vor.normalized(), qx, pol)

# ---------------------------------------------------------------- Aufsteigen
func aufsteigen(sek := 1.5) -> void:
	if _versetzt: transform = Transform3D.IDENTITY; _versetzt = false
	_auf = 0.0; _ab = false; _auf_d = maxf(sek, .1); _stehend = false; _helm_weg(); if kind == "leonie": helm("jet")

func absteigen(sek := 1.4) -> void:
	if _puppe or _stehend: return
	_ab = true; _auf = minf(_auf, .999); _auf_d = maxf(sek, .1)

## Steht jetzt links neben dem Moped (Platz SEITE, leicht zum Moped gedreht) und wartet
func _abgestiegen() -> void:
	_ab = false; _auf = 1.0; _versetzt = true; var v := SEITE + Vector3(0, 0, 0.0 if kind == "leonie" else -.38); transform = transform * Transform3D(Basis(Vector3.UP, -.55), v); warte(blickziel); abgestiegen.emit()

func _aufsteig_mischung(dt: float) -> void:
	if _ab:
		_auf = maxf(0.0, _auf - dt / _auf_d)
		if _auf <= 0.0: _abgestiegen(); _pose_stehen(dt, true); return
	else: _auf = minf(1.0, _auf + dt / _auf_d)
	var zl: Array[Quaternion] = L.duplicate(); var zw := wurzel; _pose_stehen(0.0, false); var k := smoothstep(.12, .95, _auf); var dreh := Quaternion(Vector3.UP, lerpf(-.55, 0.0, smoothstep(0.0, .5, _auf))); var von := SEITE + Vector3(0, 0, 0.0 if kind == "leonie" else -.38); var wu := R[0]; L[0] = dreh * wu; var hv := von + dreh * (_hip0 + wurzel); var wa := hv - L[0] * _hip_off - rh[0]
	for i in L.size(): L[i] = L[i].slerp(zl[i], k)
	wurzel = wa.lerp(zw, k) + Vector3(0, .20 * sin(PI * clampf((_auf - .15) / .75, 0.0, 1.0)), 0); var sw := sin(PI * clampf((_auf - .12) / .70, 0.0, 1.0)); L[bi.thigh_r] = Quaternion(Vector3.BACK, sw * 1.25) * Quaternion(Vector3.RIGHT, -sw * .35) * L[bi.thigh_r]; L[bi.calf_r] = L[bi.calf_r] * Quaternion(Vector3.RIGHT, -sw * .5); _sitz = k; _fk()

# ================================================================ Stehen und Warten
func warte(ziel: Node3D = null) -> void:
	schieben_k = 0.0; _sch_soll = false; _stehend = true; blickziel = ziel; _st_t = 0.0; _st_was = "schauen"; _sitz = 0.0
	if skel and kind == "leonie": helm("ohne"); _helm_in_hand()

func _helm_in_hand() -> void:
	if _helm_hand or not mesh.has("helm_jet"): return
	_helm_hand = MeshInstance3D.new(); _helm_hand.mesh = (mesh.helm_jet as MeshInstance3D).mesh; skel.add_child(_helm_hand)
	for i in _helm_hand.mesh.get_surface_count(): _helm_hand.set_surface_override_material(i, (mesh.helm_jet as MeshInstance3D).get_surface_override_material(i))
	_handy = MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(.072, .150, .009); _handy.mesh = b; var m := StandardMaterial3D.new(); m.albedo_color = Color(.02, .02, .025); m.roughness = .12; m.metallic_specular = .7; _handy.material_override = m; var q := MeshInstance3D.new(); var qm := QuadMesh.new(); qm.size = Vector2(.064, .138); q.mesh = qm; var e := StandardMaterial3D.new(); e.albedo_color = Color(.1, .12, .15); e.emission_enabled = true; e.emission = Color(.55, .70, .95); e.emission_energy_multiplier = .55; e.roughness = .1; q.material_override = e; q.position = Vector3(0, 0, .0051); _handy.add_child(q); skel.add_child(_handy); _handy.visible = false

func _helm_weg() -> void:
	if _helm_hand: _helm_hand.queue_free(); _helm_hand = null
	if _handy: _handy.queue_free(); _handy = null

func _process(dt: float) -> void:
	if not _stehend or skel == null or _puppe: return
	_t += dt; dt = minf(dt, .05); _pose_stehen(dt, true); _wind = _wind.lerp(Vector3(sin(_t * .31) * 1.4, 0, 1.2 + sin(_t * .23)), dt)
	if _emo_t > 0.0: _emo_t -= dt
	else: _emo = "" if _emo_k < .02 else _emo
	_emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 8.0); _fertig(dt)

func _pose_stehen(dt: float, hand_dinge: bool) -> void:
	var bl := Vector2.ZERO; var nah := false
	if blickziel and is_instance_valid(blickziel) and is_inside_tree():
		var z := global_transform.affine_inverse() * (blickziel.global_position + Vector3(0, 1.35, 0)); var d := z - Vector3(0, 1.5, 0); nah = d.length() < 11.0
		if nah: bl = Vector2(atan2(d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	_st_t -= dt
	if _st_t <= 0.0 and dt > 0.0:
		_st_w = randf_range(-1.0, 1.0); _st_t = randf_range(2.5, 6.0); _bl_ziel = Vector2(randf_range(-.8, .8), randf_range(-.12, .08)); _st_was = "schauen" if nah or randf() < .55 else "handy"
		if nah and _emo == "" and randf() < .45: emote("winken")
	_gewicht = _weich(_gewicht, signf(_st_w) * .8, dt, 1.6); var hdy := _st_was == "handy" and _emo == "" and not nah and kind == "leonie"; _bein = _weich(_bein, 1.0 if hdy and hand_dinge else 0.0, dt, 4.0)
	var at := sin(_t * 1.45); var wo := bl if nah else _bl_ziel; wo = wo.lerp(Vector2(.12, -.62), _bein); _blick = _blick.lerp(wo, 1.0 - exp(-dt * (4.5 if nah else 2.4)))
	if nah: _st_yaw = _weich(_st_yaw, clampf(bl.x, -.5, .5) if absf(bl.x) > .5 else 0.0, dt, 1.5)
	var h := _hip0 + Vector3(_gewicht * .032, -.022 + float(masse.get("sohle", .027)) - absf(_gewicht) * .006, .012)
	_oberkoerper(h, -.015 + at * .006 + _bein * .06, -_gewicht * .05, _blick.x * .22, -.02 + _gewicht * 0.0)
	L[bi.pelvis] = Quaternion(Vector3.BACK, -_gewicht * -.055) * L[bi.pelvis]; _fk()
	_kopf(clampf(_blick.x, -1.2, 1.2), _blick.y * .8 + at * .006, _gewicht * .05 + sin(_t * .33) * .03)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; _schulter(s, .015 + at * .012, .0); var sch: Vector3 = P[bi["upperarm_" + s]]; var ziel := sch + Vector3(sg * .085 + _gewicht * .01, -.565, -.035 + .012 * sin(_t * .8 + sg)); var vor := Vector3(-sg * .04, -1.0, -.16); var q := Vector3(sg * .25, -.1, 1.0); var pol := Vector3(sg * .55, 0, 1.0); var gr := "locker"
		if hand_dinge and s == "l" and _helm_hand: ziel = sch + Vector3(-.13, -.44, -.17); vor = Vector3(.45, -.55, -.70); q = Vector3(-.5, -.8, .35); pol = Vector3(-.9, -.2, .8); gr = "umarmung"
		if s == "r":
			if _bein > .01: ziel = ziel.lerp(sch + Vector3(-.10, -.16, -.30), _bein); vor = vor.slerp(Vector3(-.45, .75, -.45).normalized(), _bein); q = q.lerp(Vector3(.8, .3, .35), _bein); pol = pol.lerp(Vector3(.5, -1.0, .2), _bein); gr = "handy" if _bein > .4 else gr
			if _emo_k > .01 and _emo in ["winken", "jubel", "daumen"]:
				var e := smoothstep(0.0, 1.0, _emo_k); var wi := sin(_t * 9.5); var z2 := sch + Vector3(.24 + .06 * wi, .30, -.12); var v2 := Vector3(.10 + .28 * wi, 1.0, -.06); var q2 := Vector3(1.0, 0, .1); var f2 := "offen"
				if _emo == "jubel": z2 = sch + Vector3(.14, .47 + .05 * wi, -.03); v2 = Vector3(.1, 1, 0); q2 = Vector3(.3, 0, 1); f2 = "faust"
				elif _emo == "daumen": z2 = sch + Vector3(.02, -.10, -.36); v2 = Vector3(-.35, .2, -.9); q2 = Vector3(-.1, -1, -.1); f2 = "daumen"
				ziel = ziel.lerp(z2, e) + Vector3(.16, 0, -.06) * sin(PI * e); vor = vor.slerp(v2.normalized(), e); q = q.lerp(q2, e); pol = pol.lerp(Vector3(.8, -.7, .2), e); gr = f2 if e > .35 else gr
		_fing_ist[s].ziel = gr; _hand(s, ziel, vor.normalized(), q, pol)
		var fx := rh[bi["ball_" + s]]; var frei := maxf(0.0, _gewicht * -sg); _bein_ik(s, Vector3(sg * (.098 + .035 * frei), 0, fx.z - .035 * frei), 0.0, .14 + .16 * frei, Vector3(sg * (.18 + .15 * frei), .1, -1.0))
	if hand_dinge and _helm_hand:
		var bk := R[bi.spine_01]; var ko: Array = masse.get("kopf", [0, 0, 1.6]); var mitte := Vector3(ko[0], ko[2], -float(ko[1])); var pb := Basis(bk * Quaternion(Vector3.UP, .9) * Quaternion(Vector3.BACK, -.25)); _helm_hand.transform = Transform3D(pb, P[bi.spine_01] + bk * Vector3(-.285, .075, -.06) - pb * mitte)
		_handy.visible = _bein > .35; var hi: int = bi.hand_r; var ax: Basis = _handachse.r; var qh := R[hi]; var la := qh * ax.x; var fl := qh * ax.z; var qu := qh * ax.y; _handy.transform = Transform3D(Basis(qu, la, fl) if Basis(qu, la, fl).determinant() > 0.0 else Basis(-qu, la, fl), P[hi] + la * .105 + fl * .034)

# ================================================================ Abschluss: Finger, Gesicht, Wind, Knochen schreiben
func _fertig(dt: float) -> void:
	_finger("l", dt); _finger("r", dt); _schreiben(); _gesicht(dt)
	# Sitzfalten der Kleidung folgen dem Hueftwinkel
	if _auf >= 1.0 and not _stehend:
		var b := (R[bi.pelvis] * Vector3.UP).angle_to(R[bi.thigh_l] * Vector3.UP); var c := (R[bi.pelvis] * Vector3.UP).angle_to(R[bi.thigh_r] * Vector3.UP); _sitz = clampf(maxf(b, c) / 1.35, 0.0, 1.0)
	for n: String in ["jacke", "hose"]:
		if mesh.has(n): (mesh[n] as MeshInstance3D).set_blend_shape_value(0, _sitz); (mats[n] as ShaderMaterial).set_shader_parameter("sitz", _sitz)
	var w := _wind.length(); var v := Vector4(0, 0, 1, clampf(w / 24.0, 0.0, 1.0)); if w > .05: v = Vector4(_wind.x / w, _wind.y / w, _wind.z / w, clampf(w / 24.0, 0.0, 1.0))
	for n: String in ["jacke", "hose", "kapuze", "haar"]: if mats.has(n): (mats[n] as ShaderMaterial).set_shader_parameter("wind", v)

func _gesicht(dt: float) -> void:
	if not mesh.has("koerper"): return
	var k: MeshInstance3D = mesh.koerper; if not k.visible: return
	_blinz -= dt; if _blinz < -.16: _blinz = randf_range(1.6, 5.5)
	_sag = maxf(0.0, _sag - dt); var bz := sin(clampf(-_blinz / .16, 0.0, 1.0) * PI); var la := .16; var stau := 0.0; var sch := 0.0; var boe := 0.0
	match _emo:
		"jubel": la = lerpf(la, .85, _emo_k); stau = .55 * _emo_k
		"lachen": la = lerpf(la, 1.0, _emo_k); stau = _emo_k * (.35 + .15 * sin(_t * 15.0)); bz = maxf(bz, .35 * _emo_k)
		"angst": sch = _emo_k * .85; la = lerpf(la, 0.0, _emo_k)
		"schimpfen": boe = _emo_k * .8; la = 0.0; stau = _emo_k * maxf(0.0, sin(_t * 13.0)) * .5
		"winken", "daumen": la = lerpf(la, .70, _emo_k)
	la = maxf(la, _whe * .6); stau = maxf(stau, _air * .5)
	if _sag > 0.0: stau = maxf(stau, (.5 + .5 * sin(_t * 17.0)) * (.5 + .5 * sin(_t * 7.3 + 1.0)) * .55)
	var wt := {blinzeln = bz, laecheln = la, staunen = stau, schreien = sch, boese = boe}
	for i in k.mesh.get_blend_shape_count():
		var n := str(k.mesh.get_blend_shape_name(i)); if wt.has(n): var a := k.get_blend_shape_value(i); k.set_blend_shape_value(i, wt[n] if n == "blinzeln" else _weich(a, wt[n], dt, 16.0))
	_bl_t -= dt
	if _bl_t < 0.0: _bl_t = randf_range(.6, 2.8); _hand_x["ziel"] = Vector2(randf_range(-.16, .16), randf_range(-.07, .05))
	var zi: Vector2 = _hand_x.get("ziel", Vector2.ZERO); var ist: Vector2 = _hand_x.get("ist", Vector2.ZERO); ist = ist.lerp(zi, 1.0 - exp(-dt * 26.0)); _hand_x["ist"] = ist
	if mats.has("auge"): (mats.auge as ShaderMaterial).set_shader_parameter("blick", ist)

func emote(n: String) -> void:
	if not EMOTE_ZEIT.has(n) or _puppe: return
	_emo = n; _emo_t = EMOTE_ZEIT[n]

# ================================================================ Sturz-Puppe
## [Knochen, bis Knochen, Radius, Masse, Eltern-Nr, Gelenk]
const GLIEDER := [
	["pelvis", "spine_02", .125, 14.0, -1, ""], ["spine_02", "neck_01", .135, 23.0, 0, "rumpf"], ["head", "", .135, 6.0, 1, "hals"],
	["upperarm_l", "lowerarm_l", .050, 2.4, 1, "schulter"], ["lowerarm_l", "middle_01_l", .042, 1.9, 3, "knick"], ["upperarm_r", "lowerarm_r", .050, 2.4, 1, "schulter"], ["lowerarm_r", "middle_01_r", .042, 1.9, 5, "knick"],
	["thigh_l", "calf_l", .072, 8.5, 0, "huefte"], ["calf_l", "foot_l", .055, 3.6, 7, "knie"], ["thigh_r", "calf_r", .072, 8.5, 0, "huefte"], ["calf_r", "foot_r", .055, 3.6, 9, "knie"],
	["foot_l", "ball_l", .045, 1.3, 8, "fuss"], ["foot_r", "ball_r", .045, 1.3, 10, "fuss"]]

func ragdoll(an: bool, tempo := Vector3.ZERO) -> void:
	if skel == null or an == _puppe: return
	if an: _puppe_bauen(tempo)
	else: _puppe_weg()

func _puppe_bauen(tempo: Vector3) -> void:
	if not is_inside_tree(): return
	schieben_k = 0.0; _sch_soll = false; _sch_t = 0.0; _puppe = true; _emo = "angst"; _emo_k = 1.0; _emo_t = 1.5; _stehend = false; _auf = 1.0; var T := global_transform; var bq := T.basis.orthonormalized().get_rotation_quaternion(); var ziel_R: Array[Quaternion] = []; var ziel_P := P.duplicate(); var zl: Array[Quaternion] = L.duplicate(); var zw := wurzel
	_fk(); for i in R.size(): ziel_R.append(R[i])
	ziel_P = P.duplicate(); var welt: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root; var pm := PhysicsMaterial.new(); pm.friction = .62; pm.bounce = .08
	# Mittelstellung: daran haengen die Gelenkgrenzen
	for i in L.size(): L[i] = Quaternion.IDENTITY
	wurzel = Vector3.ZERO; for s: String in ["l", "r"]: L[bi["thigh_" + s]] = Quaternion(Vector3.RIGHT, .70); L[bi["calf_" + s]] = Quaternion(Vector3.RIGHT, -.9); L[bi["upperarm_" + s]] = Quaternion(Vector3.UP, (-.55 if s == "l" else .55))
	_fk(); _koerper.clear(); _gelenke.clear(); _kn.clear(); var halt := Node3D.new(); halt.name = "Sturzpuppe"; welt.add_child(halt); halt.global_transform = Transform3D.IDENTITY; halt.set_meta("besitzer", get_instance_id()); _hand_x["halt"] = halt; var ko: Array = masse.get("kopf", [0, 0, 1.6])
	for g: Array in GLIEDER:
		var i: int = bi[g[0]]; var k := RigidBody3D.new(); k.mass = g[3]; k.collision_layer = 32; k.collision_mask = 1 | 2 | 8 | 4; k.physics_material_override = pm; k.continuous_cd = true; k.linear_damp = .04; k.angular_damp = 1.1; k.can_sleep = true; var c := CollisionShape3D.new()
		if g[1] == "": var sp := SphereShape3D.new(); sp.radius = g[2]; c.shape = sp; c.position = Vector3(ko[0], ko[2], -float(ko[1])) - rh[i]
		else:
			var d := rh[bi[g[1]]] - rh[i]; var cp := CapsuleShape3D.new(); cp.radius = g[2]; cp.height = maxf(d.length() + g[2] * .9, g[2] * 2.05); c.shape = cp; c.position = d * .5 + (Vector3(0, -.035, 0) if str(g[0]).begins_with("foot") else Vector3.ZERO); var y := d.normalized(); var x := y.cross(Vector3.BACK if absf(y.z) < .9 else Vector3.RIGHT).normalized(); c.basis = Basis(x, y, x.cross(y))
		k.add_child(c); k.set_meta("surface", "stoff"); halt.add_child(k); k.global_transform = Transform3D(Basis(R[i]), P[i] + Vector3(0, 500, 0)); _koerper.append(k); _kn.append(i)
	for n in GLIEDER.size():
		var g: Array = GLIEDER[n]; if g[4] < 0: continue
		var i: int = bi[g[0]]; var j: Joint3D; var art: String = g[5]
		if art in ["knick", "knie", "fuss"]:
			var h := HingeJoint3D.new(); var s := str(g[0]).right(1); var ax := Vector3.RIGHT if art != "knick" else R[bi["upperarm_" + s]] * (rn["upperarm_" + s] as Vector3) * 1.0; var z := ax.normalized(); var x := z.cross(Vector3.UP if absf(z.y) < .9 else Vector3.BACK).normalized(); h.basis = Basis(x, z.cross(x), z); h.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
			var gr := {knie = Vector2(-.85, 1.30), knick = Vector2(-.12, 2.05), fuss = Vector2(-.5, .4)}[art] as Vector2; h.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, gr.x); h.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, gr.y); j = h
		else:
			var k := ConeTwistJoint3D.new(); var d := Vector3.UP
			match art: 
				"schulter", "huefte": d = (P[bi[g[1]]] - P[i]).normalized()
			var z := d.cross(Vector3.BACK if absf(d.z) < .8 else Vector3.RIGHT).normalized(); k.basis = Basis(d, z.cross(d), z); var gw := {rumpf = Vector2(.42, .35), hals = Vector2(.60, .7), schulter = Vector2(1.25, .8), huefte = Vector2(.85, .35)}[art] as Vector2; k.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, gw.x); k.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, gw.y); j = k
		j.position = P[i] + Vector3(0, 500, 0); j.exclude_nodes_from_collision = true; halt.add_child(j); j.node_a = j.get_path_to(_koerper[g[4]]); j.node_b = j.get_path_to(_koerper[n]); _gelenke.append(j)
	# benachbarte Glieder (Oberschenkel/Rumpf, Arme/Rumpf) duerfen sich ueberlappen
	for a in _koerper.size(): for b in range(a + 1, _koerper.size()): _koerper[a].add_collision_exception_with(_koerper[b])
	# in die echte Haltung setzen und loswerfen
	L = zl; wurzel = zw; var pb := get_parent() as RigidBody3D; var w := Vector3.ZERO; if pb: w = pb.angular_velocity.limit_length(7.0)
	var mitte := T * ziel_P[bi.spine_02]; var dreh := w * .8 + Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5), randf_range(-1.5, 1.5)) + (Vector3.UP.cross(tempo) * .16).limit_length(4.0)
	for n in _koerper.size(): var i := _kn[n]; var k := _koerper[n]; k.global_transform = Transform3D(Basis(bq * ziel_R[i]), T * ziel_P[i]); k.linear_velocity = tempo + dreh.cross(k.global_position - mitte); k.angular_velocity = dreh; k.reset_physics_interpolation()
	top_level = true; _nach = 0.0; _puppe_lesen(.016)

func _puppe_lesen(dt: float) -> void:
	if _koerper.is_empty() or not is_instance_valid(_koerper[0]): return
	var k0 := _koerper[0].get_global_transform_interpolated() if _koerper[0].is_inside_tree() else _koerper[0].global_transform; global_transform = Transform3D(Basis(), k0.origin); var G: Array[Quaternion] = []
	for k in _koerper: G.append(k.get_global_transform_interpolated().basis.orthonormalized().get_rotation_quaternion())
	wurzel = -rh[0]; L[0] = G[0]; R[0] = G[0]; P[0] = Vector3.ZERO; var be := G[0]; var br := G[1]
	var s1 := be.slerp(br, .45); L[bi.spine_01] = be.inverse() * s1; L[bi.spine_02] = s1.inverse() * br; L[bi.spine_03] = Quaternion.IDENTITY; var ha := br.slerp(G[2], .45); L[bi.neck_01] = br.inverse() * ha; L[bi.head] = ha.inverse() * G[2]
	for s: String in ["l", "r"]:
		var o := 3 if s == "l" else 5; L[bi["clavicle_" + s]] = Quaternion.IDENTITY; L[bi["upperarm_" + s]] = br.inverse() * G[o]; L[bi["lowerarm_" + s]] = G[o].inverse() * G[o + 1]; L[bi["hand_" + s]] = L[bi["hand_" + s]].slerp(Quaternion.IDENTITY, minf(1.0, dt * 6.0)); _fing_ist[s].ziel = "locker"
		var u := 7 if s == "l" else 9; var f := 11 if s == "l" else 12; L[bi["thigh_" + s]] = be.inverse() * G[u]; L[bi["calf_" + s]] = G[u].inverse() * G[u + 1]; L[bi["foot_" + s]] = G[u + 1].inverse() * G[f]
	_fk(); _wind = -_koerper[1].linear_velocity * .5; _emo_t = maxf(_emo_t - dt, .3 if _koerper[1].linear_velocity.length() > 2.0 else 0.0); _emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 5.0); _fertig(dt)

func _puppe_weg() -> void:
	_puppe = false; var h: Variant = _hand_x.get("halt"); if h is Node and is_instance_valid(h): h.queue_free()
	_koerper.clear(); _gelenke.clear(); top_level = false; transform = Transform3D.IDENTITY; _n = Vector3.ZERO; _nv = Vector3.ZERO; _acc = Vector3.ZERO; _v_alt = Vector3.ZERO; _emo = ""; _emo_k = 0.0; _emo_t = 0.0; _fuss = {l = 0.0, r = 0.0}; _lang = 0.0
	for i in L.size(): L[i] = Quaternion.IDENTITY

func puppe_koerper() -> Array[RigidBody3D]: return _koerper

func _exit_tree() -> void:
	if _puppe: _puppe_weg()
