extends Node3D
## Fahrer: Haltung komplett berechnet (eigener Zwei-Knochen-Loeser), dazu Koerperdynamik, Tricks, Gesten, Gesicht, Sturz-Puppe.
##
##   setup("fahrer", visual)            visual = bike_visual.gd (oder irgendein Knoten mit marker(name)); null = Figur steht frei
##   update_state(st, dt)               je Bild vom Moped aufgerufen
##   ragdoll(an, tempo)                 Sturz-Puppe auf Ebene 6 · emote("jubel"|"angst"|"lachen"|"schimpfen"|"winken"|"daumen")
##   warte(blickziel)                   freies Stehen am Treffpunkt (atmet, schaut, winkt, tippt) · aufsteigen(sek) sanft aufs Moped
##   absteigen(sek)                     runter vom Moped und daneben stehen; Signal abgestiegen
##   schieben_k                         0..1: laeuft neben dem liegengebliebenen Moped und schiebt (links daneben, Haende am Lenker).
##                                      Kommt von selbst: Moped tot + Gas halten; steigt wieder auf, sobald es laeuft oder bergab davonrollt
##   first_person(an)                   Kopf ausblenden (wirft weiter Schatten) · helm("integral"|"jet"|"ohne")
##   aussehen({jacke, hose, helm, helm2, handschuhe: "#rrggbb", helm_art, visier, matt, metallic})   leere/fehlende Schluessel = Serie; LOOKS = fertige Vorschlaege
##   Eigener Fahrer: Game.state.figur = dieses Dictionary, dann Events.bike_config_changed.emit() – wird sofort uebernommen
##
## Stellschrauben: FEDER_* Oberkoerper-Federung · KOPF_AUFRECHT · die Haltung in _ziel_fahrer
const ORT := "res://assets/models/figuren/"
const FEDER_K := 95.0
const FEDER_D := 11.0
const KOPF_AUFRECHT := 0.72
## In der Kurve: [Becken nach innen (m bei voller Schraeglage), Brust in die Kurve (rad), Becken tiefer (m), Knie innen auf]. Ohne Eintrag entscheidet die Sitzhaltung: aufrecht wie auf der S51 wenig, geduckt wie im Rennen viel
const KURVE := {beta = [.040, -.10, .004, .62], eride = [.040, -.10, .004, .62], sr50 = [.058, .10, .010, .20], jet = [.062, .12, .010, .20], schwalbe = [.056, .08, .008, .22], ninja = [.115, .20, .022, .62]}
const KURVE_AUF: Array[float] = [.062, .10, .010, .34]; const KURVE_LANG: Array[float] = [.105, .18, .020, .58]          ## alle anderen: aufrecht, lang gemacht
## Wie stark der Belag den Koerper bewegt (Asphalt = 1)
const RAU := {asphalt = 1.0, concrete = 1.15, metal = 1.3, cobble = 2.1, gravel = 2.4, dirt = 2.5, grass = 2.9, forest = 3.1}
const ERSATZ := {ik_seat = Vector3(0, .764, .345), ik_hand_l = Vector3(-.31, 1.0, -.30), ik_hand_r = Vector3(.31, 1.0, -.30), ik_foot_l = Vector3(-.138, .259, .123), ik_foot_r = Vector3(.138, .259, .123)}
const EMOTE_ZEIT := {jubel = 2.2, angst = 1.8, lachen = 2.4, schimpfen = 2.6, winken = 2.6, daumen = 1.8, drei = 1.6, zwei = 1.6, eins = 1.6, los = .55}          ## drei, zwei, eins, los: Startzeichen auf dem Moped (life/mert_rennen.gd)
const SEITE := Vector3(-.62, 0, .34)      ## Standplatz neben dem Moped beim Auf-/Absteigen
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
	burger = [[.42, .50, .30], [.46, .54, .32], [.50, .58, .34], [.55, .60, .36], [.30, .62]],
	becher = [[.62, .72, .40], [.68, .78, .44], [.72, .82, .46], [.78, .84, .46], [.34, .62]],
	tablett = [[.20, .30, .16], [.22, .32, .18], [.24, .34, .18], [.26, .36, .20], [.22, .30]],
	aufsteller = [[.95, 1.00, .55], [1.00, 1.05, .60], [1.05, 1.10, .60], [1.08, 1.10, .60], [.45, .70]],
	zwicken = [[.72, .78, .38], [.86, .88, .46], [1.02, 1.05, .60], [1.12, 1.10, .62], [.52, .60]],
	zeigen = [[.10, .12, .08], [1.10, 1.30, .80], [1.18, 1.35, .85], [1.18, 1.30, .85], [.55, .75]],
	eins = [[-.02, .06, .04], [1.40, 1.55, .95], [1.40, 1.55, .95], [1.40, 1.50, .95], [.70, .85]],
	zwei = [[-.02, .06, .04], [-.02, .06, .04], [1.40, 1.55, .95], [1.40, 1.50, .95], [.70, .85]],
	drei = [[-.02, .06, .04], [-.02, .06, .04], [-.02, .08, .05], [1.40, 1.50, .95], [.70, .85]],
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
const GRUND := {fahrer_jacke = [Vector3(1.273, .839, .615), .0445], fahrer_hose = [Vector3(.621, .944, 1.665), .0539], fahrer_handschuhe = [Vector3(.891, .827, .737), .0213]}
const RUECK := {jacke = .55, hose = .30, kapuze = .35}          ## wie stark die Flaeche im Windschatten flattert
const VISIER := {dunkel = Color(.035, .038, .045, .86), klar = Color(.60, .64, .68, .16), gold = Color(.42, .24, .05, .90), blau = Color(.05, .13, .30, .90)}

const Figurdaten := preload("res://scripts/bike/figur_daten.gd")
signal abgestiegen
var gang: RefCounted = null             ## zufuss_gang.gd: Figur ist zu Fuss unterwegs, Haltung und Ort kommen von dort

static var _mat_lager := {}

var kind := "fahrer"
var muster := "fahrer"                   ## Bauplan der Kleidung (fahrer = Leder/Stiefel, nylon = Nylon/Turnschuhe), steht in <kind>.json
var visual: Node3D; var _id := ""
var skel: Skeleton3D
var masse := {}
var mesh := {}                           ## Name -> MeshInstance3D
var mats := {}                           ## Name -> ShaderMaterial/StandardMaterial3D (nur diese Figur)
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
var _tief := 0.0          ## Springen: 1 = tief in die Federn gedrueckt, -1 = abgedrueckt und gestreckt (folgt st.hocke)
var _schau := 0.0; var _steh := 0.0; var _whe := 0.0; var _haeng := 0.0; var _sto := 0.0; var _tuck := 0.0; var _rueck := 0.0; var _gas := 0.0
var _kurv := 0.0; var _kw := []; var _kw_id := "?"; var _kw_fest := false; var _a_lang := 0.0; var _str := Vector3.ZERO; var _w1 := 0.0; var _w2 := 0.0; var _rau := 1.0; var _ich := false      ## Kurvenlage -1..1, Kurvenwerte dieses Mopeds, gewohnter Schub, Strasse im Koerper (Nicken, Hub, Rollen)
var _gk := Vector2.ZERO; var _gk_z := Vector2.ZERO; var _gk_t := 7.0                                      ## kurzer Blick auf Tacho oder Spiegel
var _fuss := {l = 0.0, r = 0.0}; var _fuss_t := {l = Vector3.ZERO, r = Vector3.ZERO}
var _gang := 0; var _schalt := 0.0; var _schalt_r := 1.0; var _kup := 0.0; var _br := 0.0; var _bh := 0.0
var _trick := {superman = 0.0, nohander = 0.0, tabletop = 0.0, heelclicker = 0.0}
var _streck := 0.0                       ## weiche Zusatz-Vorneigung, damit die Arme reichen
var _steh_z := 0.0                       ## Ziel fuers Stehen, laeuft in den Trick weich aus
var _trick_v := {superman = 0.0, nohander = 0.0, tabletop = 0.0, heelclicker = 0.0}
var _t := 0.0; var _emo := ""; var _emo_t := 0.0; var _emo_k := 0.0; var _lang := 0.0
var _blinz := 2.0; var _sag := 0.0; var _auf := 1.0; var _ab := false; var _versetzt := false; var _auf_d := 1.3; var _auf_von := Transform3D()
var _wind := Vector3.ZERO; var _sitz := 1.0; var _blick := Vector2.ZERO; var _bl_ziel := Vector2.ZERO; var _bl_t := 0.0; var _air := 0.0
# Stehen
var _stehend := false; var _st_t := 0.0; var _st_w := 1.0; var _gewicht := 0.0; var _st_yaw := 0.0
# Sturz
var schieben_k := 0.0; var _sch_soll := false; var _sch_t := 0.0; var _sch_ph := 0.0; var _sch_v := 0.0; var _sch_kraft := 0.0; var _sch_lang := .45; var _sch_y := 0.0
var _puppe := false; var _koerper: Array[RigidBody3D] = []; var _nach := 1.0

# ================================================================ Aufbau
func setup(k: String, vis: Node3D) -> void:
	kind = k; visual = vis; _id = str(vis.get("bike")) if vis else ""
	if skel == null: _laden()
	if skel == null: return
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
		_fing_ist[s] = {ruhig = false, probe = Quaternion.IDENTITY, griff = "", ziel = "locker", w = PackedFloat32Array(), soll = PackedFloat32Array()}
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
		"haar": return sm.call("fig_haar", {tex = "haar.png"}, {kurz = 1.0, wurzel = Color(.170, .115, .080), spitze = Color(.33, .235, .165)})
		"teile": return sm.call("fig_teile", {}, {})
		"helm_integral", "helm_jet": return sm.call("fig_helm", {tex_a = n + "_a.jpg"}, {})
	var s := StandardMaterial3D.new(); var tx := func(f: String) -> Texture2D: return load(ORT + "tex/" + f) if ResourceLoader.exists(ORT + "tex/" + f) else null
	match n:
		"visier": s.albedo_color = Color(.035, .038, .045, .86); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .035; s.metallic = .35; s.metallic_specular = .9; s.cull_mode = BaseMaterial3D.CULL_DISABLED; s.clearcoat_enabled = true; s.clearcoat_roughness = .02
		"glas": s.albedo_color = Color(.55, .38, .20, .22); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .03; s.metallic_specular = .8; s.cull_mode = BaseMaterial3D.CULL_DISABLED
		"brauen": s.albedo_texture = tx.call(kind + "_brauen.png"); s.albedo_color = Color(.165, .110, .078); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; s.roughness = .75; s.metallic_specular = .2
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
	var tief := p == "niedrig"; _wind_alt = Vector4(9, 9, 9, 9)
	for n: String in RUECK: if mats.has(n) and mats[n] is ShaderMaterial: (mats[n] as ShaderMaterial).set_shader_parameter("rueck", RUECK[n])
	if mats.has("haar"): (mats.haar as ShaderMaterial).shader = load(ORT + ("fig_haar_einfach.gdshader" if tief or p == "mittel" else "fig_haar.gdshader"))
	if mats.has("haut"): (mats.haut as ShaderMaterial).set_shader_parameter("streuung", 0.0 if tief else .34)
	for n: String in mesh: (mesh[n] as MeshInstance3D).lod_bias = {niedrig = .5, mittel = .8, hoch = 1.0, ultra = 1.6}.get(p, 1.0)
	for n: String in ["haar_offen", "haar_helm"]: if mesh.has(n): (mesh[n] as MeshInstance3D).lod_bias = {niedrig = 1.5, mittel = 3.0, hoch = 5.0, ultra = 8.0}.get(p, 5.0)
	for n: String in ["brille", "haar_helm"]: if mesh.has(n): (mesh[n] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if tief else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Helm wechseln: "integral", "jet" (mit Brille) oder "ohne"
func helm(art: String) -> void:
	helm_art = art; if helm_weg: art = "ohne"
	var z := func(n: String, an: bool) -> void: if mesh.has(n): (mesh[n] as MeshInstance3D).visible = an
	z.call("helm_integral", art == "integral"); z.call("helm_jet", art == "jet"); z.call("brille", art == "jet"); z.call("haar_offen", art == "ohne"); z.call("haar_helm", art != "ohne")

## Helm abgenommen (zufuss_sitz.gd): helm_art bleibt, wie sie ist, nur zu sehen ist er am Kopf nicht mehr
var helm_weg := false
func helm_ab(an: bool) -> void: helm_weg = an; helm(helm_art)
var kaut := 0.0; var mund := 0.0             ## Sekunden, die er noch kaut; so weit ist der Mund zum Beissen offen (0..1)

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
	if mats.has("haut"): var t: Color = Figurdaten.HAUT.get(str(d.get("haut", "hell")), Color.WHITE); (mats.haut as ShaderMaterial).set_shader_parameter("tint", Vector3(t.r, t.g, t.b))
	if mats.has("haar"): var q: Array = Figurdaten.HAARE.get(str(d.get("haare", "braun")), Figurdaten.HAARE.braun); (mats.haar as ShaderMaterial).set_shader_parameter("wurzel", q[0]); (mats.haar as ShaderMaterial).set_shader_parameter("spitze", q[1]); if mats.has("brauen"): (mats.brauen as StandardMaterial3D).albedo_color = (q[0] as Color).lerp(q[1], .12)
	if d.has("helm_art"): helm(str(d.helm_art))

func _aussehen_lesen() -> void:
	if kind != "fahrer" or not eigener: return
	var g := get_node_or_null("/root/Game"); if g and g.state is Dictionary and g.state.get("figur") is Dictionary: aussehen(g.state.figur)

func first_person(an: bool) -> void:
	_ich = an
	for n: String in ["koerper", "helm_integral", "helm_jet", "brille", "haar_offen", "haar_helm", "kapuze"]:
		if mesh.has(n): (mesh[n] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if an else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Durch die eigenen Augen, der Koerper laeuft aber quer oder rueckwaerts zum Blick: Jacke und Haende sind dann nur noch als Schatten da, sonst schaut er von oben auf den eigenen Ellbogen
func arme_weg(an: bool) -> void:
	for n: String in ["jacke", "handschuhe"]:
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
	if f.griff == f.ziel and f.get("ruhig", false) and L[bi["middle_01_" + s]] == f.probe: return          # Hand steht still: nichts zu rechnen
	if f.griff != f.ziel or f.has("extra"):
		var so := PackedFloat32Array(); for k in 4: for j in 3: so.append(g[k][j])
		so.append(g[4][0]); so.append(g[4][1]); f.soll = so; f.griff = f.ziel
		if f.w.size() != so.size(): f.w = so.duplicate()
	var w: PackedFloat32Array = f.w; var k := 1.0 - exp(-dt * 14.0); var ax: Basis = _handachse[s]; var sg := 1.0 if s == "l" else -1.0
	var so_: PackedFloat32Array = f.soll; var rest := 0.0
	for i in w.size(): var u := so_[i] - w[i]; w[i] += u * k; rest = maxf(rest, absf(u))
	f.w = w; f.ruhig = rest < .002
	for a in 4:
		var na: String = FINGER[a]
		for j in 3: L[bi["%s_0%d_%s" % [na, j + 1, s]]] = Quaternion(ax.y * sg, w[a * 3 + j])
	# Daumen: beugt ueber die Handflaeche
	var dq := Quaternion(ax.x, sg * w[13] * .9); L[bi["thumb_01_" + s]] = dq * Quaternion(ax.y * sg, -w[12] * .35); var da := (rh[bi["thumb_03_" + s]] - rh[bi["thumb_02_" + s]]).normalized(); var db := da.cross(ax.z + ax.x * .6).normalized(); L[bi["thumb_02_" + s]] = Quaternion(db, w[12] * .7); L[bi["thumb_03_" + s]] = Quaternion(db, w[12] * .7); f.probe = L[bi["middle_01_" + s]]

var _geschr: Array[Quaternion] = []          ## zuletzt geschriebene Drehung: Knochen in Ruhe (meist 30 Fingerglieder) bleiben unberuehrt
func _schreiben() -> void:
	if _geschr.size() != L.size(): _geschr.resize(L.size()); _geschr.fill(Quaternion(9, 9, 9, 9))
	for i in L.size():
		var q := L[i] if pa[i] >= 0 else R[i]
		if q == _geschr[i]: continue
		_geschr[i] = q; skel.set_bone_pose_rotation(i, (rbi[pa[i]] * q * rb[i]) if pa[i] >= 0 else (q * rb[i]))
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
	_kippen(dt)
	if _puppe: _puppe_lesen(dt); return
	if _stehend or gang: return
	# Fremde Fahrer in der Ferne: ab 45 m 30-mal, ab 140 m 6-mal je Sekunde
	_fern_dt += dt; var ka := get_viewport().get_camera_3d() if is_inside_tree() else null
	if ka and _auf >= 1.0:
		var fe := ka.global_position.distance_squared_to(global_position)
		if fe > 2025.0 and _fern_dt < (.033 if fe < 19600.0 else .16): return
	dt = minf(_fern_dt, .05); _fern_dt = 0.0
	_dynamik(st, dt)
	_halt_takt(st, dt)
	_ziel_fahrer(st, dt)
	_schieb_takt(st, dt)
	if _auf < 1.0: _aufsteig_mischung(dt)
	_fertig(dt)

var _fern_dt := 0.0
func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))

func _dynamik(st: RefCounted, dt: float) -> void:
	var B: Basis = st.transform.basis; var v: Vector3 = st.velocity; var a := (v - _v_alt) / dt; _v_alt = v
	if a.length() > 90.0: a = Vector3.ZERO
	_acc = _acc.lerp(a, 1.0 - exp(-dt * 22.0)); var al := _acc * B; var flug: bool = st.airborne
	# Traegheit: Gas und Kupplungsschlag reissen ihn kurz nach hinten, die Bremse drueckt ihn nach vorn; nach einer halben Sekunde haelt er dagegen. Ein Schlag von unten staucht ihn, im Flug wird er leicht
	var vor := clampf(-al.z, -14.0, 14.0); _a_lang = _weich(_a_lang, vor, dt, 2.2)
	var F := Vector3((vor - _a_lang) * .032 - _a_lang * .012, clampf(al.y, -40.0, 40.0) * .0036, clampf(al.x, -10.0, 10.0) * -.010)
	var knall: Variant = st.get("clutch_kick"); if knall != null: F.x += float(knall) * .16; F.y += float(knall) * .03   # Kupplung knallt: Kopf und Oberkoerper reissen nach hinten
	_nv += ((F - _n) * Vector3(FEDER_K, 210.0, FEDER_K) - _nv * Vector3(FEDER_D, 15.0, FEDER_D)) * dt; _n += _nv * dt; _n = _n.clamp(Vector3(-.40, -.10, -.35), Vector3(.40, .13, .35))
	var tempo: float = absf(st.speed); var wh: bool = st.wheelie; var gel: bool = str(st.surface_r) in ["gravel", "dirt", "grass", "forest"]
	_whe = _weich(_whe, clampf(st.pitch / .75, 0.0, 1.0) if wh else 0.0, dt, 9.0); _haeng = _weich(_haeng, smoothstep(1.30, 1.90, st.pitch) if wh else 0.0, dt, 7.0); _sto = _weich(_sto, 1.0 if st.stoppie else 0.0, dt, 10.0); _air = _weich(_air, 1.0 if flug else 0.0, dt, 12.0 if flug else 7.0)
	var hk: float = st.hocke; _tief = _weich(_tief, hk if hk != 0.0 or not flug else .35, dt, 26.0 if hk < 0.0 else 12.0)      # im Flug zieht er die Beine etwas an, das Moped kommt ihm entgegen
	var stz := 1.0 if flug or hk != 0.0 or (gel and tempo > 5.5 and not wh) else 0.0; _steh_z = stz if st.trick == "" else _weich(_steh_z, 0.0, dt, 14.0)      # aus dem Stehen in den Trick: weich loslassen (wie _trick_v), sonst faellt er im ersten Bild auf den Sitz und der Kopf ruckt
	_steh = _weich(_steh, _steh_z, dt, 14.0 if hk != 0.0 else (7.0 if flug else 4.5))
	_tuck = _weich(_tuck, clampf((tempo - 12.0) / 10.0, 0.0, 1.0) * clampf(st.throttle * 1.3, 0.0, 1.0) * (1.0 if st.body_z < -.25 else .45), dt, 3.0)
	_rueck = _weich(_rueck, 1.0 if st.speed < -.25 else 0.0, dt, 6.0); _gas = _weich(_gas, st.throttle, dt, 14.0); _kup = _weich(_kup, st.brake_r if st.stufenlos else st.clutch, dt, 22.0); _br = _weich(_br, st.brake_f, dt, 18.0); _bh = _weich(_bh, st.brake_r, dt, 14.0)
	var ku: float = clampf(st.steer * 1.0 + st.lean * .72 + st.body_x * .14, -.98, .98); _schau = _weich(_schau, ku, dt, 7.0)          # body_x eilt der Schraeglage voraus: erst geht der Blick in die Kurve, dann das Moped
	_kurv = _weich(_kurv, clampf(st.lean / .66 * .62 + st.body_x * .38, -1.0, 1.0) * (0.0 if flug or wh or st.stoppie else smoothstep(1.5, 6.0, tempo)), dt, 7.5)
	# Die Strasse: kleine Wellen nach Tempo und Belag. Hoechstens 10 Schwingungen je Sekunde, sonst flimmert es bei 60 Bildern. Durch die eigenen Augen fast nichts
	_rau = _weich(_rau, float(RAU.get(str(st.surface_r), 1.0)), dt, 6.0); _w1 = fposmod(_w1 + dt * TAU * clampf(tempo / 4.4, .7, 3.0), TAU * 1000.0); _w2 = fposmod(_w2 + dt * TAU * clampf(tempo / 1.6, 2.0, 7.2), TAU * 1000.0)
	var am := smoothstep(.8, 15.0, tempo) * _rau * (.15 if flug else 1.0) * (.22 if _ich else 1.0); var w1 := sin(_w1) + .6 * sin(_w1 * .618 + 1.1); var w2 := sin(_w2) * (.55 + .45 * sin(_w1 * .37)) + .5 * sin(_w2 * 1.31 + 2.0)
	_str = Vector3(.0105 * sin(_w1 * .83 + .7) + .0070 * w2, .0024 * w1 + .0016 * w2, .0120 * sin(_w1 * .53 + 2.0) + .0045 * sin(_w2 * .77)) * am
	# Ab und zu ein kurzer Blick auf den Tacho oder in den Spiegel, nur wenn gerade nichts los ist
	_gk_t -= dt
	if _gk_t < 0.0: var los := _gk_z == Vector2.ZERO and tempo > 4.0 and absf(st.lean) < .14 and absf(vor) < 2.5 and not _ich; _gk_z = [Vector2(0, -.34), Vector2(-.50, -.10), Vector2(.50, -.10), Vector2(-.24, .02)][randi() % 4] if los else Vector2.ZERO; _gk_t = randf_range(.45, .75) if los else randf_range(5.0, 13.0)
	if absf(st.lean) > .25 or absf(vor) > 4.0: _gk_z = Vector2.ZERO
	_gk = _gk.lerp(_gk_z, 1.0 - exp(-dt * (9.0 if tempo > 4.0 else 4.2)))
	for k: String in _trick: _trick_v[k] = _weich(_trick_v[k], 1.0 if st.trick == k else 0.0, dt, 14.0); _trick[k] = _weich(_trick[k], _trick_v[k], dt, 14.0)   # zwei Stufen: laeuft weich an; bei 17 riss es den Kopf beim Wechsel aus dem Superman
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
	# --- Becken
	var hs := _hs; var h0 := sitz + Vector3(hs * .020 * _ruh + .007 * sin(_t * .47) * _ruh, .095, 0); var ra := (fl + fr) * .5
	var sp := smoothstep(.40, .85, _lang); if _kw_id != _id: _kw_id = _id; _kw_fest = KURVE.has(_id); _kw = Array(KURVE.get(_id, KURVE_AUF)).duplicate()
	if not _kw_fest: for i in 4: _kw[i] = lerpf(KURVE_AUF[i], KURVE_LANG[i], sp)
	var h := h0 + Vector3(bx * .012 + _kurv * float(_kw[0]), maxf(-_n.y, -.014) * (1.0 - _steh) + maxf(_str.y, -.006) - absf(_kurv) * float(_kw[2]), clampf(bz, -1.0, 1.0) * .10 + _whe * .10 - _tuck * .0 + _tuck * .04 - _sto * .05)
	h += Vector3(0, .05, .12) * _haeng                                                 # ueber der Senkrechten haengt er gestreckt am Lenker und rutscht nach hinten von der Bank
	var auf := Vector3(bx * .05, ra.y + .76 - _n.y * 1.6 - .05 * _air * clampf(st.velocity.y * -.1, -.6, .6) - .15 * maxf(_tief, 0.0) + .07 * maxf(-_tief, 0.0), ra.z + .26 + bz * .12 + .05 * maxf(_tief, 0.0)); h = h.lerp(auf, _steh * (1.0 - _whe * .7))
	var griff := (gl.origin + gr.origin) * .5
	h = h.lerp(griff + Vector3(0, .30, .98), su); h = h.lerp(h0 + Vector3(0, .10, -.02), nh * (1.0 - su)); h = h.lerp(h0 + Vector3(.16, .20, .02), ta); h = h.lerp(griff + Vector3(0, .10, .42), hc)
	# --- Oberkoerper: Vorneigung so, dass die Arme passend gestreckt sind
	var stre := lerpf(lerpf(lerpf(.90, .83, _tuck), .86, _steh), .985, _whe); stre = lerpf(stre, .80, _sto); stre = lerpf(stre, .99, _haeng); stre = lerpf(stre, .84 if _tief > 0.0 else .93, absf(_tief)); stre = lerpf(stre, .97, su); stre += .045 * _ruh * (1.0 - _tuck); var ar: Vector2 = laenge.upperarm_l; var al := ar.x + ar.y
	var roll := _kurv * float(_kw[1]) + _n.z + _str.z + ta * .35 + (sin(_t * .47) * .022 - hs * .015) * _ruh; var yaw := _schau * .28 - _rueck * .55; var bn := .17 - .14 * _haeng - .35 * maxf(0.0, _lang) - su * 1.1; var N := _lang if _lang != 0.0 else .3
	var wl := gl.origin + Vector3(0, .045, .075); var wr_ := gr.origin + Vector3(0, .045, .075); var alt := N; var fa := 0.0
	for i in 4:
		_oberkoerper(h, N, roll, yaw, bn); var f := (P[bi.upperarm_l].distance_to(wl) + P[bi.upperarm_r].distance_to(wr_)) * .5 - stre * al
		if absf(f) < .003: break
		var g := -.42 if i == 0 or absf(N - alt) < 1e-4 else clampf((f - fa) / (N - alt), -.60, -.18); fa = f; alt = N; N = clampf(N - clampf(f / g, -.25, .25), -.40, 1.55)
	_lang = _weich(_lang, N, dt, 16.0); N = _lang - _n.x * (1.0 - _tuck * .4) + _str.x + clampf(_n.y, -.05, .10) * 1.1 + _rueck * .05; N = lerpf(N, .05, nh * (1.0 - su))
	_hahn_t = maxf(_hahn_t - dt, 0.0); var hk := smoothstep(0.0, .42, HAHN_S - _hahn_t) * smoothstep(0.0, .42, _hahn_t) * (1.0 - nh) * (1.0 - su) if _hahn_t > 0.0 else 0.0; N += hk * HB.x; roll += hk * HB.y; yaw += hk * HB.z
	_oberkoerper(h, N, roll, yaw, bn)
	var halt := 1.0 - smoothstep(0.0, .9, nh)                                          # freihaendig: Korrektur weich aus- und einblenden, sonst ruckt der Kopf
	var N0 := N
	for i in 3:                                                                        # Arme duerfen nie reissen
		var zu := maxf(P[bi.upperarm_l].distance_to(wl), P[bi.upperarm_r].distance_to(wr_)) - .992 * al
		if zu <= 0.0 or halt <= 0.0: break
		N += zu * 2.2 * halt; _oberkoerper(h, N, roll, yaw, bn)
	_streck = _weich(_streck, N - N0, dt, 30.0)
	if absf(N0 + _streck - N) > 1e-4: N = N0 + _streck; _oberkoerper(h, N, roll, yaw, bn)
	# --- Kopf: Blick in die Kurve, bleibt gegen den Horizont aufrecht
	var kn: float = -minf(float(st.pitch), 1.75) * .55 + .03 + _tuck * .10 + sin(_t * .9) * .008; var ky := _schau * .85 - _rueck * 1.65 + _gk.x; kn += _gk.y + clampf(_n.x * .34, -.11, .11) - clampf(_n.y, -.05, .10) * 1.2 - _str.x * .55; var kr: float = -float(st.lean) * KOPF_AUFRECHT + sin(_t * .7) * .01
	if _ich and tempo < .5: ky += sin(_t * .43) * .22 * (1.0 if sin(_t * .19) > .2 else .15)
	if hk > 0.0: ky += .16 * hk; kn += .30 * hk          # kurzer Blick nach unten links
	_kopf(lerpf(ky, 0.0, su), lerpf(kn, .35, su), kr)
	# --- Arme
	var ho := _tuck * .3 + _steh * .55 + _sto * .3
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var g := gl if s == "l" else gr; var qx := g.basis.x.normalized() * sg; var gz := (_gas * .55 if s == "r" else 0.0)
		var vor := Vector3(0, -.42 + gz * 1.1, -.90).normalized(); var ziel := g.origin + Vector3(0, .012, .008); var pol := Vector3(sg * .95, lerpf(-.62, .25, ho) + _str.x * 9.0 + maxf(sg * _kurv, 0.0) * .22, .50)
		_schulter(s, .04 + _tuck * .10 + _sto * .08 + clampf(_n.y * .9, -.05, .10) + _str.y * 7.0 - sg * _kurv * .05, .06 + .10 * _tuck + .16 * _whe)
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
				"drei", "zwei", "eins", "los":
					z2 = sch + Vector3(-.22, .40, -.12); v2 = Vector3(-.10, 1.0, -.08); q2 = Vector3(.80, .05, .70); f2 = _emo          # Handfläche schräg nach hinten links: dort steht der Gegner mit seiner Kamera
					if _emo == "los": var ab := smoothstep(0.0, .20, float(EMOTE_ZEIT.los) - _emo_t); z2 = z2.lerp(sch + Vector3(-.22, -.16, -.46), ab); v2 = v2.lerp(Vector3(-.15, -.35, -1.0), ab); q2 = q2.lerp(Vector3(-.9, .1, .1), ab); f2 = "offen"
			ziel = ziel.lerp(z2, e); vor = vor.slerp(v2.normalized(), e); qx = qx.lerp(q2, e); gr_ = f2 if e > .4 else "locker"; pol = pol.lerp(Vector3(sg, -.6, .2), e)
		if nh > .01:
			var o := nh * (1.0 - su); ziel = ziel.lerp(sch + Vector3(sg * .46, .26 + .03 * sin(_t * 8.0 + sg), .06), o) + Vector3(sg * .12, .10, .1) * sin(PI * o); vor = vor.slerp(Vector3(sg * .62, .78, .05).normalized(), o); qx = qx.lerp(Vector3(0, .2, 1.0), o); pol = pol.lerp(Vector3(sg * .3, -.7, .7), o); gr_ = "offen" if o > .3 else gr_
		if s == "l" and hk > .001:
			var z3 := _hahn_o + Vector3(-.035, .02, .015); var w3 := z3 - sch; var dr := smoothstep(.55, .85, HAHN_S - _hahn_t); if w3.length() > .97 * al: z3 = sch + w3.normalized() * .97 * al
			hahn_ab = minf(hahn_ab, z3.distance_to(_hahn_o)); ziel = ziel.lerp(z3, hk) + Vector3(-.07, .03, .02) * sin(PI * hk); vor = vor.slerp(Vector3(.42, -.86, -.28 + .30 * dr).normalized(), hk); qx = qx.lerp(Vector3(.10, .30 - .5 * dr, 1.0), hk); pol = pol.lerp(Vector3(-1.0, .1, .5), hk); gr_ = "umarmung" if hk > .8 else "locker"
		_fing_ist[s].ziel = gr_
		if gr_ == "hebel": _hebel(s, _kup if s == "l" else _br, dt)
		_hand(s, ziel, vor, qx, pol)
	# --- Beine
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ra_ := fl if s == "l" else fr; var ziel := ra_ + Vector3(0, 0, -.01); var kipp := -.04 - .22 * _steh * clampf(_n.y * 6.0, -1.0, 1.0); var gier := .16 + .10 * _steh; var pol := Vector3(sg * (.30 - .16 * _steh + (maxf(sg * _kurv, 0.0) * float(_kw[3]) - maxf(-sg * _kurv, 0.0) * .10) * (1.0 - _steh * .6)) + _str.z * 1.6, .45, -1.0)
		var aus := _platz(s, ziel, kipp, gier, pol); ziel += Vector3(sg * aus.x, _rast_hoch(s, ra_), -aus.y); pol.x += sg * aus.z
		if s == "r": var t_ := 0.0 if st.stufenlos else _bh; kipp -= t_ * .20; ziel.y -= t_ * .012; ziel.z -= .03 * t_      # Roller: hinten bremst die linke Hand, die Fuesse stehen still
		elif _schalt > 0.0: var k := sin(PI * (1.0 - _schalt)); kipp += k * (.34 if _schalt_r > 0.0 else -.34); ziel += Vector3(.012, .018 * _schalt_r, -.045) * k
		# Fuss runter: im Stand links, beim Rueckwaertsschieben abwechselnd, im Rutschen innen
		var innen: bool = (st.lean < 0.0) == (s == "l"); var soll := 0.0; var bo := Vector3.ZERO; var bk := 0.0; var auf_ := 3.6; var steht := false
		if _halt: soll = 1.0 if s == _halt_s else 0.0; steht = soll > .5; bo = Vector3(sg * .32, _boden(st, sg * .32, .02), .02); auf_ = 2.5
		elif st.speed < -.2 and st.speed > -3.5: soll = 1.0; var ph := fposmod(_t * 1.5 + (.5 if s == "l" else 0.0), 1.0); var hu := maxf(0.0, sin(ph * TAU)) * .10; bo = Vector3(sg * .31, _boden(st, sg * .31, .1) + hu, .05 + .20 * cos(ph * TAU)); bk = .25 * hu * 10.0
		elif innen and st.contact_r and not st.wheelie and tempo > 2.0 and tempo < 19.0 and (absf(st.slip_side) > 1.5 or (absf(st.lean) > .55 and str(st.surface_r) in ["gravel", "dirt", "grass", "forest"])): soll = 1.0; bo = Vector3(sg * .46, _boden(st, sg * .46, -.42) + .035 + .015 * sin(_t * 23.0), -.42); bk = .30
		if steht: bo = _aufgesetzt(s, bo, tempo, dt); bk = clampf((bo.y - _boden(st, bo.x, bo.z)) * -3.0, -.25, 0.0)
		else: _fw_an[s] = false
		_fuss[s] = move_toward(_fuss[s], soll, dt * (auf_ if soll > .5 else 2.2 if tempo < 6.0 else 4.0)); var w := smoothstep(0.0, 1.0, _fuss[s])
		if _auf < .45 and not _ab: _fuss[s] = soll; _fuss_t[s] = bo; w = soll          # steigt gerade auf: sein Platz auf dem Moped steht von Anfang an fest (das Sitzen sieht man noch nicht), sonst wandert das Ziel unter dem Schritt weg
		if soll > .5: _fuss_t[s] = bo if _fuss[s] < .1 or _fw_an[s] else (_fuss_t[s] as Vector3).lerp(bo, 1.0 - exp(-dt * 16.0)); _fuss_k[s] = bk
		if w > 0.0: ziel = ziel.lerp(_fuss_t[s], w) + Vector3(sg * .09, .035 if soll > .5 else .075, .03) * sin(PI * w); kipp = lerpf(kipp, float(_fuss_k[s]) - (.22 * sin(PI * w) if soll < .5 else 0.0), w); gier = lerpf(gier, .22, w); pol = pol.lerp(Vector3(sg * .45, .3, -1.0), w)
		if _tr_w > 0.0 and s == _tr_s: var tw := smoothstep(0.0, 1.0, _tr_w); ziel = ziel.lerp(_tr_ort, tw) + Vector3(sg * .06, .04, 0) * sin(PI * tw); kipp = lerpf(kipp, .10 - .32 * _tr_k, tw); gier = lerpf(gier, .30, tw); pol = pol.lerp(Vector3(sg * .55, .6, -1.0), tw)
		if su > 0.0: ziel = ziel.lerp(h + Vector3(sg * (.13 + .03 * sin(_t * 5.0)), .10 + .02 * sin(_t * 6.0 + sg), .86), su) + Vector3(sg * .16, 0, 0) * sin(PI * su); kipp = lerpf(kipp, -1.65, su); pol = pol.lerp(Vector3(sg * .3, -.8, -.4), su)
		if ta > 0.0: ziel = ziel.lerp(ra_ + (Vector3(-.10, .30, .06) if s == "l" else Vector3(.06, .06, .10)), ta); pol = pol.lerp(Vector3(sg * .5, .6, -1.0), ta)
		if hc > 0.0: ziel = ziel.lerp(griff + Vector3(sg * (.05 + .10 * absf(sin(_t * 6.0))), .26, -.34), hc) + Vector3(sg * .34, .10, -.05) * sin(PI * hc); kipp = lerpf(kipp, .5, hc); pol = pol.lerp(Vector3(sg * 1.4, .8, .2), hc)
		_bein_ik(s, ziel, kipp, gier, pol)

# ---------------------------------------------------------------- Halten, Losfahren, Antreten
var _halt := false; var _halt_s := "l"; var _hs := -1.0; var _ruh := 0.0; var _fw := {l = Vector3.ZERO, r = Vector3.ZERO}; var _fw_an := {l = false, r = false}; var _fuss_k := {l = 0.0, r = 0.0}
var _schr := 0.0; var _schr_von := Vector3.ZERO
var _tr := -1.0; var _tr_w := 0.0; var _tr_k := 0.0; var _tr_s := "l"; var _tr_ort := Vector3.ZERO; var _tr_lief := true; var _tr_zwei := false; var _ks: Node3D; var _ks_ruhe := Basis(); var _ks_fern := Vector3.ZERO; var _ks_vi: Node3D; var _ks_teil := ""
## Ein Fuss geht herunter, kurz bevor das Moped steht, und erst wieder hoch, wenn es rollt
func _halt_takt(st: RefCounted, dt: float) -> void:
	var tempo := absf(float(st.speed)); var gas := float(st.throttle); var rollt: bool = bool(st.contact_r) and not bool(st.airborne) and st.speed >= -.2 and not bool(st.wheelie)
	if _halt: _halt = rollt and tempo < 2.9 and not (tempo > .65 and gas > .08)
	else:
		_halt = rollt and (tempo < .45 or gas < .08 and tempo < 2.7 and tempo < .85 * maxf(-_acc.dot(-(st.transform as Transform3D).basis.z), .3))
		if _halt: _gk_t = minf(_gk_t, randf_range(1.0, 2.2))
	if not _halt: _halt_s = "r" if st.lean > .06 else "l"
	elif st.lean > .14: _halt_s = "r"
	elif st.lean < -.14: _halt_s = "l"
	_antreten(st, tempo, gas, dt)
	if _tr >= 0.0 and tempo < .8: _halt_s = "r" if _tr_s == "l" else "l"
	_ruh = _weich(_ruh, 1.0 if _halt and tempo < .4 else 0.0, dt, 3.2)
	var hz := -1.0 if _halt_s == "l" else 1.0; _hs = hz if _ruh < .02 or _auf < .45 and not _ab else _weich(_hs, hz, dt, 5.0)          # wechselt er das Standbein (Tritt auf den Kickstarter), wandert das Becken hinueber und springt nicht
	if _halt and tempo < .3 and not _ich and _gk_t < .3 and _gk_z == Vector2.ZERO: _gk_z = [Vector2(-.72, 0), Vector2(.70, -.04), Vector2(.05, -.40), Vector2(-.34, .02), Vector2(.36, .03)][randi() % 5]; _gk_t = randf_range(1.2, 2.6)
	elif _halt and _gk_z != Vector2.ZERO and _gk_t < .06: _gk_z = Vector2.ZERO; _gk_t = randf_range(1.6, 4.6)
## Der stehende Fuss bleibt in der Welt, wo er ist. Rollt das Moped darunter weg, setzt er nach
func _aufgesetzt(s: String, bo: Vector3, tempo: float, dt: float) -> Vector3:
	if not _fw_an[s]:
		if tempo > .45 or _fuss[s] < .93: return bo + Vector3(0, .045 * clampf(tempo / .6, 0.0, 1.0), -.05 * minf(tempo, 1.6))      # schwebt knapp ueber der Strasse, bis es fast steht
		_fw_an[s] = true; _fw[s] = global_transform * (_fuss_t[s] as Vector3); _schr = 0.0
	var z: Vector3 = global_transform.affine_inverse() * (_fw[s] as Vector3)
	if _schr > 0.0:
		_schr = maxf(0.0, _schr - dt / .34); var w := smoothstep(0.0, 1.0, 1.0 - _schr); z = _schr_von.lerp(bo, w) + Vector3(0, .06 * sin(PI * w), 0); _fw[s] = global_transform * z; return z
	if Vector2(z.x - bo.x, z.z - bo.z).length() > .17 or absf(z.y - bo.y) > .03: _schr = 1.0; _schr_von = z
	return z
## Kickstarter: der Fuss geht auf den Tritt und drueckt ihn durch. Beim Abwuergen laeuft in bike.gd vorher _kick_t, beim Aufsteigen auch
func _antreten(st: RefCounted, tempo: float, gas: float, dt: float) -> void:
	var b := get_parent(); var kt: Variant = b.get("_kick_t") if b else null; var an := bool(st.engine_on); var los: bool = tempo < 2.0 and not bool(st.stufenlos) and (kt != null and float(kt) > .3 or an and not _tr_lief) and _auf >= 1.0; _tr_lief = an
	if _tr < 0.0:
		if los and _tritt_da(): _tr = 0.0; _tr_zwei = false
		elif _tr_w <= 0.0: return
	if _tr >= 0.0:
		_tr += dt
		if _tr > .30 and _tr < .60 and an and b: var au: Variant = b.get("audio"); var z: Variant = au.get("_tritt") if au is Object and is_instance_valid(au) else null; _tr_zwei = z != null and float(z) > .1      # kalter Motor: im Ton tritt er zweimal
		if tempo > 2.0 or gas > .5 and an and _tr > .6 or _tr > (1.36 if _tr_zwei else .72) or not is_instance_valid(_ks): _tr = -1.0
	_tr_w = move_toward(_tr_w, 1.0 if _tr >= 0.0 else 0.0, dt * (3.4 if _tr >= 0.0 else 2.6))
	var t2 := _tr - .62 if _tr_zwei and _tr > .80 else _tr; _tr_k = smoothstep(.33, .52, t2) * (1.0 - smoothstep(.56, .72, t2)) if _tr >= 0.0 else _weich(_tr_k, 0.0, dt, 16.0)
	if not is_instance_valid(_ks): _tr_w = 0.0; return
	var w := signf(_ks_fern.z) * _tr_k * 1.05; _ks.basis = _ks_ruhe * Basis(Vector3.RIGHT, w); visual.set("kick_w", w if _tr_w > 0.0 else -9.0)
	_tr_ort = global_transform.affine_inverse() * (_ks.global_transform * _ks_fern) + Vector3(0, .012, -.015)
## Den Tritt am Netz suchen: der Punkt, der am weitesten von der Welle weg ist
func _tritt_da() -> bool:
	if visual == null or not visual.get("kn") is Dictionary or not visual.get("_ruhe") is Dictionary: return false
	var k: Variant = visual.kn.get("kickstarter"); if not k is MeshInstance3D or not is_instance_valid(k) or not k.is_visible_in_tree() or k.mesh == null or not visual._ruhe.has("kickstarter"): return false
	if k != _ks:
		var v: PackedVector3Array = k.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]; var we := 0.0; for q in v: we = maxf(we, q.y * q.y + q.z * q.z)
		var su := Vector3.ZERO; var n := 0
		for q in v:
			if q.y * q.y + q.z * q.z > we * .80: su += q; n += 1
		_ks = k; _ks_fern = su / maxf(1.0, n); _ks_ruhe = (visual._ruhe.kickstarter as Transform3D).basis
	_tr_s = "l" if (global_transform.affine_inverse() * (_ks.global_transform * _ks_fern)).x < 0.0 else "r"; return true
## Im Stand lehnt das Moped leicht auf das Standbein. Nur das Bild: die Physik bleibt gerade
var _kb := 0.0; var _kb_sitzt := false; var _kb_v: Node3D; var _kb_alt := Transform3D(); var _kb_ist := Transform3D()
func _kippen(dt: float) -> void:
	var z := (.052 if _halt_s == "l" else -.052) * _ruh if not (_puppe or _stehend or gang != null or _auf < 1.0 or schieben_k > .01) else 0.0
	if visual == null or not is_instance_valid(visual): return
	var sitzt := not (_puppe or _stehend or gang != null or _auf < 1.0); if sitzt != _kb_sitzt: _kb_sitzt = sitzt; visual.set("besetzt", sitzt)
	if _kb == 0.0 and absf(z) < .0005: return
	if _kb_v != visual or visual.transform != _kb_ist: _kb_v = visual; _kb_alt = visual.transform; _kb_ist = _kb_alt; _kb = 0.0; return          # neu gebaut oder ein anderer stellt es gerade (Admin-Effekte): dessen Lage gilt, wer jedes Bild schreibt, behaelt recht
	_kb = _weich(_kb, z, dt, 5.0)
	if absf(_kb) < .0006 and absf(z) < .0005: _kb = 0.0
	visual.transform = Transform3D(Basis(Vector3.BACK, _kb) * _kb_alt.basis, _kb_alt.origin) if _kb != 0.0 else _kb_alt; _kb_ist = visual.transform
## Lage des Moped-Bilds ohne das Anlehnen. Wer sie sich merkt, um sie spaeter zurueckzustellen, muss diese nehmen, sonst bleibt das Moped schief
func gerade() -> Transform3D: return _kb_alt if _kb_v == visual and visual.transform == _kb_ist else visual.transform

func _hebel(s: String, zug: float, dt: float) -> void:
	var f: Dictionary = _fing_ist[s]; f.griff = ""; f.w = f.w if f.w.size() == 14 else PackedFloat32Array([.4, .6, .4, .5, .7, .4, 1.1, 1.3, .8, 1.1, 1.2, .8, .5, .7]); var a: Array = GRIFF.hebel; var b: Array = GRIFF.lenker
	for k in 2: for j in 3: f.w[k * 3 + j] = lerpf(f.w[k * 3 + j], lerpf(a[k][j], float(b[k][j]) * .92, zug), 1.0 - exp(-dt * 26.0))

# ---------------------------------------------------------------- Platz neben dem Auspuff
## Hochgelegte Auspuffe laufen da, wo sonst die Wade ist. Dann steht der Fuss weiter vorn auf der Raste, etwas weiter aussen, und das Knie geht auf: so weit wie noetig.
static var _platz_buch := {}; var _platz_ist := {}; var _platz_key := ""; var _platz_uhr := 0
## -> (nach aussen, nach vorn, Knie auf) fuer ein Bein auf der Raste
func _platz(s: String, z: Vector3, kipp: float, gier: float, pol: Vector3) -> Vector3:
	if s == "l": _platz_uhr -= 1
	if _platz_uhr < 0 and visual and visual.get("varianten") is Dictionary:
		_platz_uhr = 30; var key := "%s/%s/%s" % [kind, visual.get("bike"), visual.varianten.get("auspuff", "stock")]
		if key != _platz_key: _platz_key = key; _platz_ist = _platz_buch.get(key, {})
		key = "%s/%s" % [visual.get("bike"), visual.varianten.get("fussrasten", "stock")]
		if key != _rast_key: _rast_key = key; _rast_ist = _rast_buch.get(key, {})
	if _platz_key == "": return Vector3.ZERO
	if not _platz_ist.has(s): _platz_ist[s] = _platz_suchen(s, z, kipp, gier, pol); _platz_buch[_platz_key] = _platz_ist
	return _platz_ist[s]
## Wie hoch die Trittflaeche ueber der Marke liegt: jede Raste ist anders dick, sonst steckt die Sohle im Gummi oder schwebt ueber den Zacken
static var _rast_buch := {}; var _rast_ist := {}; var _rast_key := ""
func _rast_hoch(s: String, m: Vector3) -> float:
	if _rast_key == "" or (not _rast_ist.has(s) and not visual.is_visible_in_tree()): return 0.0          # noch versteckt: spaeter messen
	if not _rast_ist.has(s):
		var oben := -INF; var hin := global_transform.affine_inverse()
		for k: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			var na := String(k.name); if k.mesh == null or not k.is_visible_in_tree() or not (na.begins_with("fussrasten") or na.begins_with("trittbrett")): continue
			var T := hin * k.global_transform; if not (T * k.mesh.get_aabb()).grow(.04).has_point(m): continue
			for f in k.mesh.get_surface_count():
				for v in (k.mesh.surface_get_arrays(f)[Mesh.ARRAY_VERTEX] as PackedVector3Array): var q := T * v; if absf(q.y - m.y) < .032 and Vector2(q.x - m.x, q.z - m.z).length() < .036: oben = maxf(oben, q.y)
		_rast_ist[s] = clampf(oben - m.y - .002, -.022, .028) if oben > -INF else 0.0; _rast_buch[_rast_key] = _rast_ist
	return _rast_ist[s]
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
	var k := smoothstep(.08, .95, schieben_k); var bo := sin(PI * clampf((schieben_k - .05) / .85, 0.0, 1.0))
	for i in L.size(): L[i] = zl[i].slerp(L[i], k)
	wurzel = zw.lerp(wurzel, k) + Vector3(0, .15 * bo, 0)
	L[bi.thigh_r] = Quaternion(Vector3.BACK, bo * 1.20) * Quaternion(Vector3.RIGHT, -bo * .55) * L[bi.thigh_r]; L[bi.calf_r] = L[bi.calf_r] * Quaternion(Vector3.RIGHT, -bo * .75)
	_fk(); _schieb_haende()

## Hoehe des Bodens unter (x, z) im Figurraum, folgt der Strasse auch am Berg (beide Aufstandspunkte)
func _boden_lang(st: RefCounted, x: float, z: float) -> float:
	if not (st.contact_f and st.contact_r): return _boden(st, x, z)
	var i: Transform3D = (st.transform as Transform3D).affine_inverse(); var a: Vector3 = i * (st.pos_r as Vector3); var b: Vector3 = i * (st.pos_f as Vector3)
	if absf(a.y) > .5 or absf(b.y) > .5 or absf(a.z - b.z) < .5: return _boden(st, x, z)
	var n: Vector3 = Vector3.UP * (st.transform as Transform3D).basis; return a.y + (b.y - a.y) * (z - a.z) / (b.z - a.z) - n.x / maxf(n.y, .3) * (x - a.x)

func _pose_schieben(st: RefCounted, dt: float) -> void:
	var v := float(st.speed); _sch_v = _weich(_sch_v, v, dt, 9.0); var va := absf(_sch_v); var geht := smoothstep(.06, .45, va)
	_sch_kraft = _weich(_sch_kraft, clampf(float(st.throttle), 0.0, 1.0) * (1.0 - .45 * clampf(va / 2.5, 0.0, 1.0)) + clampf(float(st.pitch), 0.0, .2) * 1.5, dt, 4.0)
	# Schrittfolge haengt am Weg, nicht an der Zeit: so rutscht kein Fuss
	var schritt := lerpf(SCHIEB_SCHRITT.x, SCHIEB_SCHRITT.y, clampf(va / 2.5, 0.0, 1.0)); _sch_ph = fposmod(_sch_ph + _sch_v * dt / (2.0 * schritt), 1.0); var stand := lerpf(.66, .58, clampf(va / 2.5, 0.0, 1.0)); var A := stand * schritt * geht
	var ph := _sch_ph * TAU; var wipp := cos(ph * 2.0) * .016 * geht; var wieg := sin(ph) * .016 * geht
	var gl := _marke("ik_hand_l").origin; var gr := _marke("ik_hand_r").origin
	# Standplatz: links neben dem Tank
	var x0 := -.43; var z0 := gl.z + .50
	_sch_y = _weich(_sch_y, _boden_lang(st, x0, z0), dt, 14.0) if schieben_k > .05 else _boden_lang(st, x0, z0)
	var steh: float = _hip0.y + float(masse.get("sohle", .027)) - .045 - .050 * geht - .055 * _sch_kraft; var h := Vector3(x0 + wieg, _sch_y + steh + wipp, z0 - .03 * _sch_kraft)
	var N := .34 + .20 * _sch_kraft; var roll := .20; var yaw := .34 + sin(ph) * .06 * geht; var ar: Vector2 = laenge.upperarm_l; var al := ar.x + ar.y
	var wl := gl + Vector3(0, .045, .075); var wr_ := gr + Vector3(0, .045, .075)
	for i in 6:                                                                        # so weit vorbeugen, bis beide Haende bequem hinkommen
		_oberkoerper(h, N, roll, yaw, .06); var zu := maxf(P[bi.upperarm_l].distance_to(wl), P[bi.upperarm_r].distance_to(wr_)) - .93 * al
		if zu <= .002: break
		N += zu * 1.1; roll += zu * .55; h.x += zu * .25; h.z -= zu * .30
	_kopf(-.10 + sin(_t * .5) * .16, -.02 - float(st.pitch) * .3, -float(st.lean) * .5)
	_schieb_haende()
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var p := fposmod(_sch_ph + (0.0 if s == "l" else .5), 1.0); var zf := 0.0; var hoch := 0.0; var kipp := 0.0
		if p < stand: var q := p / stand; zf = lerpf(-A, A, q); kipp = lerpf(.26, 0.0, smoothstep(0.0, .22, q)) * geht - .62 * smoothstep(.62, 1.0, q) * geht
		else: var q := (p - stand) / (1.0 - stand); zf = lerpf(A, -A, smoothstep(0.0, 1.0, q)); hoch = sin(PI * q) * (.055 + .035 * geht) * geht; kipp = lerpf(-.62, .26, smoothstep(.05, .8, q)) * geht
		var breit := .075 + .035 * (1.0 - geht); var x := x0 + sg * breit - .03; var z := z0 + (.10 + .16 * _sch_kraft) * lerpf(.55, 1.0, geht) + zf + (0.0 if geht > .5 else sg * .06 * (1.0 - geht * 2.0)); if kipp > 0.0: hoch += .012 * kipp
		_bein_ik(s, Vector3(x, _boden_lang(st, x, z) + hoch, z), kipp, .10, Vector3(sg * .10, .15, -1.0))

## Beide Haende am Lenker
func _schieb_haende() -> void:
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var m := _marke("ik_hand_" + s); var ziel := m.origin + Vector3(0, .012, .008); var qx := m.basis.x.normalized() * sg
		var vor := (Vector3(.55, -.40, -.75) if s == "r" else Vector3(.10, -.45, -.88)).normalized(); var pol := Vector3(-.9, -.45, .5) if s == "l" else Vector3(.15, -1.0, .35)
		_schulter(s, .05, .20 + .10 * _sch_kraft); _fing_ist[s].ziel = "lenker"; _hand(s, ziel, vor.normalized(), qx, pol)

# ---------------------------------------------------------------- Aufsteigen
## Die Bewegung selbst rechnet auf_ab.gd (ein Fuss steht immer, die Haende halten den Lenker). auf_ab.seite: -1 links, +1 rechts
const AufAb := preload("res://scripts/bike/auf_ab.gd")
var auf_ab: RefCounted = null
func aufsteigen(sek := 1.5) -> void:
	if auf_ab == null: auf_ab = AufAb.new(self)
	if _stehend and not auf_ab._da: auf_ab.merke()          # so, wie er gerade dasteht
	if _versetzt: transform = Transform3D.IDENTITY; _versetzt = false
	auf_ab.los(); _auf = 0.0; _ab = false; _auf_d = maxf(sek, .1); _stehend = false

func absteigen(sek := 1.4) -> void:
	if _puppe or _stehend: return
	if auf_ab == null: auf_ab = AufAb.new(self)
	auf_ab.vergiss(); auf_ab.los(); _ab = true; _auf = minf(_auf, .999); _auf_d = maxf(sek, .1)

## Steht jetzt neben dem Moped (Platz SEITE, leicht zum Moped gedreht) und wartet
func _abgestiegen() -> void:
	var u: Transform3D = auf_ab.rahmen(); var x: Transform3D = global_transform.affine_inverse() * u * auf_ab.platz() if is_inside_tree() else auf_ab.platz(); auf_ab.vergiss()
	_ab = false; _auf = 1.0; _versetzt = true; transform = transform * x; warte(blickziel); _pose_stehen(0.0); abgestiegen.emit()          # erst die Haltung am neuen Platz, dann melden: zufuss_gang uebernimmt sie ohne Sprung

func _aufsteig_mischung(dt: float) -> void:
	if _ab:
		_auf = maxf(0.0, _auf - dt / _auf_d)
		if _auf <= 0.0: _abgestiegen(); _pose_stehen(dt); return
	else: _auf = minf(1.0, _auf + dt / _auf_d)
	if _auf >= 1.0: auf_ab.vergiss(); return
	auf_ab.bild(_auf)

# ================================================================ Stehen und Warten
func warte(ziel: Node3D = null) -> void:
	schieben_k = 0.0; _sch_soll = false; _stehend = true; blickziel = ziel; _st_t = 0.0; _sitz = 0.0

func _process(dt: float) -> void:
	if not _stehend or skel == null or _puppe or gang: return
	_t += dt; dt = minf(dt, .05); _pose_stehen(dt); _wind = _wind.lerp(Vector3(sin(_t * .31) * 1.4, 0, 1.2 + sin(_t * .23)), dt)
	if _emo_t > 0.0: _emo_t -= dt
	else: _emo = "" if _emo_k < .02 else _emo
	_emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 8.0); _fertig(dt)

func _pose_stehen(dt: float) -> void:
	var bl := Vector2.ZERO; var nah := false
	if blickziel and is_instance_valid(blickziel) and is_inside_tree():
		var z := global_transform.affine_inverse() * (blickziel.global_position + Vector3(0, 1.35, 0)); var d := z - Vector3(0, 1.5, 0); nah = d.length() < 11.0
		if nah: bl = Vector2(atan2(d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	_st_t -= dt
	if _st_t <= 0.0 and dt > 0.0:
		_st_w = randf_range(-1.0, 1.0); _st_t = randf_range(2.5, 6.0); _bl_ziel = Vector2(randf_range(-.8, .8), randf_range(-.12, .08))
		if nah and _emo == "" and randf() < .45: emote("winken")
	_gewicht = _weich(_gewicht, signf(_st_w) * .8, dt, 1.6)
	var at := sin(_t * 1.45); var wo := bl if nah else _bl_ziel; _blick = _blick.lerp(wo, 1.0 - exp(-dt * (4.5 if nah else 2.4)))
	if nah: _st_yaw = _weich(_st_yaw, clampf(bl.x, -.5, .5) if absf(bl.x) > .5 else 0.0, dt, 1.5)
	var h := _hip0 + Vector3(_gewicht * .032, -.022 + float(masse.get("sohle", .027)) - absf(_gewicht) * .006, .012)
	_oberkoerper(h, -.015 + at * .006, -_gewicht * .05, _blick.x * .22, -.02 + _gewicht * 0.0)
	L[bi.pelvis] = Quaternion(Vector3.BACK, -_gewicht * -.055) * L[bi.pelvis]; _fk()
	_kopf(clampf(_blick.x, -1.2, 1.2), _blick.y * .8 + at * .006, _gewicht * .05 + sin(_t * .33) * .03)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; _schulter(s, .015 + at * .012, .0); var sch: Vector3 = P[bi["upperarm_" + s]]; var ziel := sch + Vector3(sg * .085 + _gewicht * .01, -.565, -.035 + .012 * sin(_t * .8 + sg)); var vor := Vector3(-sg * .04, -1.0, -.16); var q := Vector3(sg * .25, -.1, 1.0); var pol := Vector3(sg * .55, 0, 1.0); var gr := "locker"
		if s == "r":
			if _emo_k > .01 and _emo in ["winken", "jubel", "daumen"]:
				var e := smoothstep(0.0, 1.0, _emo_k); var wi := sin(_t * 9.5); var z2 := sch + Vector3(.24 + .06 * wi, .30, -.12); var v2 := Vector3(.10 + .28 * wi, 1.0, -.06); var q2 := Vector3(1.0, 0, .1); var f2 := "offen"
				if _emo == "jubel": z2 = sch + Vector3(.14, .47 + .05 * wi, -.03); v2 = Vector3(.1, 1, 0); q2 = Vector3(.3, 0, 1); f2 = "faust"
				elif _emo == "daumen": z2 = sch + Vector3(.02, -.10, -.36); v2 = Vector3(-.35, .2, -.9); q2 = Vector3(-.1, -1, -.1); f2 = "daumen"
				ziel = ziel.lerp(z2, e) + Vector3(.16, 0, -.06) * sin(PI * e); vor = vor.slerp(v2.normalized(), e); q = q.lerp(q2, e); pol = pol.lerp(Vector3(.8, -.7, .2), e); gr = f2 if e > .35 else gr
		_fing_ist[s].ziel = gr; _hand(s, ziel, vor.normalized(), q, pol)
		var fx := rh[bi["ball_" + s]]; var frei := maxf(0.0, _gewicht * -sg); _bein_ik(s, Vector3(sg * (.098 + .035 * frei), 0, fx.z - .035 * frei), 0.0, .14 + .16 * frei, Vector3(sg * (.18 + .15 * frei), .1, -1.0))

# ================================================================ Abschluss: Finger, Gesicht, Wind, Knochen schreiben
func _fertig(dt: float) -> void:
	_finger("l", dt); _finger("r", dt); _schreiben(); _gesicht(dt)
	# Sitzfalten der Kleidung folgen dem Hueftwinkel
	if _auf >= 1.0 and not _stehend and gang == null:                                    # zu Fuss gibt zufuss_gang.gd den Wert vor: beim Laufen sitzt niemand
		var b := (R[bi.pelvis] * Vector3.UP).angle_to(R[bi.thigh_l] * Vector3.UP); var c := (R[bi.pelvis] * Vector3.UP).angle_to(R[bi.thigh_r] * Vector3.UP); _sitz = clampf(maxf(b, c) / 1.35, 0.0, 1.0)
	if absf(_sitz - _sitz_alt) > .003:
		_sitz_alt = _sitz
		for n: String in ["jacke", "hose"]:
			if mesh.has(n): (mesh[n] as MeshInstance3D).set_blend_shape_value(0, _sitz); (mats[n] as ShaderMaterial).set_shader_parameter("sitz", _sitz)
	var w := _wind.length(); var v := Vector4(0, 0, 1, clampf(w / 24.0, 0.0, 1.0)); if w > .05: v = Vector4(_wind.x / w, _wind.y / w, _wind.z / w, clampf(w / 24.0, 0.0, 1.0))
	if preset == "niedrig": v.w = 0.0          # ohne Wind ueberspringt der Shader die Wellen ganz
	if v.distance_squared_to(_wind_alt) > .0001:
		_wind_alt = v
		for n: String in ["jacke", "hose", "kapuze", "haar"]: if mats.has(n): (mats[n] as ShaderMaterial).set_shader_parameter("wind", v)
var _sitz_alt := -1.0; var _wind_alt := Vector4(9, 9, 9, 9); var _formen: Array[String] = []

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
	kaut = maxf(0.0, kaut - dt); if kaut > 0.0: stau = maxf(stau, .16 * maxf(0.0, sin(_t * 8.6)) * minf(1.0, kaut)); la = lerpf(la, .05, minf(1.0, kaut))
	stau = maxf(stau, mund * .75)
	if _formen.is_empty(): for i in k.mesh.get_blend_shape_count(): _formen.append(str(k.mesh.get_blend_shape_name(i)))
	for i in _formen.size():
		var z := 0.0
		match _formen[i]:
			"blinzeln": z = bz
			"laecheln": z = la
			"staunen": z = stau
			"schreien": z = sch
			"boese": z = boe
			_: continue
		var a := k.get_blend_shape_value(i); if absf(a - z) > .002: k.set_blend_shape_value(i, z if _formen[i] == "blinzeln" else _weich(a, z, dt, 16.0))
	_bl_t -= dt
	if _bl_t < 0.0: _bl_t = randf_range(.6, 2.8); _hand_x["ziel"] = Vector2(randf_range(-.16, .16), randf_range(-.07, .05))
	var zi: Vector2 = _hand_x.get("ziel", Vector2.ZERO); var ist: Vector2 = _hand_x.get("ist", Vector2.ZERO); ist = ist.lerp(zi, 1.0 - exp(-dt * 26.0)); _hand_x["ist"] = ist
	if mats.has("auge"): (mats.auge as ShaderMaterial).set_shader_parameter("blick", ist)

## Reserve (bike/tank.gd): die linke Hand geht vom Lenker hinunter an den Benzinhahn, dreht ihn und kommt zurueck. ort: Lage am Moped
func hahn(ort: Vector3) -> void: if not _puppe: _hahn_o = ort; _hahn_t = HAHN_S; hahn_ab = INF
const HAHN_S := 1.35
const HB := Vector3(.86, -.35, .32)          ## so weit beugt er sich dafuer: nach vorn, zur Seite, gedreht
var _hahn_t := 0.0; var _hahn_o := Vector3.ZERO; var hahn_ab := INF          ## hahn_ab: m zwischen Hand und Hahn (Pruefstand)
func emote(n: String) -> void:
	if not EMOTE_ZEIT.has(n) or _puppe: return
	_emo = n; _emo_t = EMOTE_ZEIT[n]

# ================================================================ Sturz-Puppe
## Koerper, Gelenke, Muskeln und Phasen: puppe.gd. Hier nur: Haltung uebergeben, Haltung der Koerper zurueck in die Knochen
const Puppe := preload("res://scripts/bike/puppe.gd")
var puppe: Node3D = null
## plan (alles freiwillig): {w = Drehung in der Welt rad/s, art = Sturzart, moped}
func ragdoll(an: bool, tempo := Vector3.ZERO, plan := {}) -> void:
	if skel == null or an == _puppe: return
	if an: _puppe_bauen(tempo, plan)
	else: _puppe_weg()

func _puppe_bauen(tempo: Vector3, plan := {}) -> void:
	if not is_inside_tree(): return
	schieben_k = 0.0; _sch_soll = false; _sch_t = 0.0; _puppe = true; _emo = "angst"; _emo_k = 1.0; _emo_t = 1.5; _stehend = false; _auf = 1.0
	var welt: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root; puppe = Puppe.new(); welt.add_child(puppe); puppe.global_transform = Transform3D.IDENTITY; puppe.set_meta("besitzer", get_instance_id())
	puppe.los(self, tempo, plan); _koerper = puppe.koerper; top_level = true; _nach = 0.0; _puppe_lesen(.016)

func _puppe_lesen(dt: float) -> void:
	if _koerper.is_empty() or not is_instance_valid(_koerper[0]): return
	var k0 := _koerper[0].get_global_transform_interpolated() if _koerper[0].is_inside_tree() else _koerper[0].global_transform; global_transform = Transform3D(Basis(), k0.origin); var G: Array[Quaternion] = []
	for k in _koerper: G.append(k.get_global_transform_interpolated().basis.orthonormalized().get_rotation_quaternion())
	for n in range(1, 13): G[n] = puppe.gezeigt(n, G[Puppe.GLIEDER[n][4]], G[n], dt)
	wurzel = -rh[0]; L[0] = G[0]; R[0] = G[0]; P[0] = Vector3.ZERO; var be := G[0]; var br := G[1]
	var s1 := be.slerp(br, .45); L[bi.spine_01] = be.inverse() * s1; L[bi.spine_02] = s1.inverse() * br; L[bi.spine_03] = Quaternion.IDENTITY; var ha := br.slerp(G[2], .45); L[bi.neck_01] = br.inverse() * ha; L[bi.head] = ha.inverse() * G[2]
	for s: String in ["l", "r"]:
		var o := 3 if s == "l" else 5; L[bi["clavicle_" + s]] = Quaternion.IDENTITY; L[bi["upperarm_" + s]] = br.inverse() * G[o]; L[bi["lowerarm_" + s]] = G[o].inverse() * G[o + 1]; L[bi["hand_" + s]] = L[bi["hand_" + s]].slerp(Quaternion.IDENTITY, minf(1.0, dt * 6.0)); _fing_ist[s].ziel = "locker"
		var u := 7 if s == "l" else 9; var f := 11 if s == "l" else 12; L[bi["thigh_" + s]] = be.inverse() * G[u]; L[bi["calf_" + s]] = G[u].inverse() * G[u + 1]; L[bi["foot_" + s]] = G[u + 1].inverse() * G[f]
	_fk(); puppe.auflegen(dt); _wind = -_koerper[1].linear_velocity * .5; _emo_t = maxf(_emo_t - dt, .3 if _koerper[1].linear_velocity.length() > 2.0 else 0.0); _emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 5.0); _fertig(dt)

func _puppe_weg() -> void:
	_puppe = false; if is_instance_valid(puppe): puppe.queue_free()
	puppe = null; _koerper = []; top_level = false; transform = Transform3D.IDENTITY; _n = Vector3.ZERO; _nv = Vector3.ZERO; _acc = Vector3.ZERO; _v_alt = Vector3.ZERO; _emo = ""; _emo_k = 0.0; _emo_t = 0.0; _fuss = {l = 0.0, r = 0.0}; _lang = 0.0
	for i in L.size(): L[i] = Quaternion.IDENTITY

func puppe_koerper() -> Array[RigidBody3D]: return _koerper

func _exit_tree() -> void:
	if _puppe: _puppe_weg()
