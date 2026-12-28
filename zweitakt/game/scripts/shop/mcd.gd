extends Node3D
## McDONALD'S VON INNEN (0.2.3): Raum, Tuer, Klang und der Besuch. world.gd legt den Knoten nach landmarks an (Game.world.sys.mcd, Gruppe "mcd").
## Orte und Masse: data/mcd_plaetze.json, geschrieben von blender/wz_mcd_plan.py. Alles dort ist lokal (x entlang der Front, y nach hinten, Grad: 0 = +x, 90 = +y).
## UMRECHNEN NUR HIER:
##   welt(Vector2, hoch := 0) -> Vector3     lokal -> Welt, hoch = ueber dem Fussboden innen
##   lokal(Vector3) -> Vector2               Welt -> lokal · innen(ort) -> bool
##   gier(grad) -> float                     Blickrichtung aus der Datei -> rotation.y (0 = Blick -Z wie ueberall im Spiel)
## ORTE (alle in Welt):
##   platz(nr)   {nr, art "stuhl"|"bank", lehne, ort, gier, hoch, gang, weg [Vector3], tisch, tisch_ort, tisch_hoch, tisch_gr, tablett Transform3D, nummer Transform3D, stuhl, raus, einstieg}
##   tisch(nr)   {nr, ort, gier, hoch, gr, nummer Transform3D, tabletts [Transform3D], gang (Netz), stell (dort steht die Mitarbeiterin beim Abstellen), stell_gier, plaetze [nr]}
##   saeule(nr)  {nr, ort, gier, steh, schirm Node3D (+Z zum Gast), schirm_gr, halter, karte, bon, code: Node3D}
##   rueckgabe(nr) {nr, art, steh, gier, ablage Transform3D, klappe Vector3} · kueche() {start, ausgabe Transform3D, weg} · orte (die rohe Datei, lokal)
## STUEHLE: stuhl(nr) -> Transform3D (Ruhelage) · stuhl_jetzt(nr) · stuhl_setze(nr, x) · stuhl_sperrt(nr, bool) Kollision an/aus
## LADEN: ab 60 bis 150 m (shop/raeume.gd) im Hintergrund, in Haeppchen; geladen() -> bool, Signal bereit. Bis dahin bleibt die Tuer zu. raum: Node3D, Ursprung = lokaler Nullpunkt auf dem Fussboden, x = lokal x, z = -lokal y.
## F: f_meins() innen gehoert F gerade dem Laden · hinweis() {} | {taste, text} · druck() einmal F
const Faeden := preload("res://scripts/core/faeden.gd")
const Raeume := preload("res://scripts/shop/raeume.gd")
signal zustand(neu: int)
signal bereit
enum B {DRAUSSEN, DRIN, SAEULE, HAT_NUMMER, SITZT, WARTET, ESSEN_DA, TRAEGT}
const DATEN := "res://data/mcd_plaetze.json"
const MODELL := "res://assets/models/mcd/mcd_innen.glb"
const TEILE := {netz = "res://scripts/net/mcd_netz.gd", tuer = "res://scripts/shop/mcd_tuer.gd", klang = "res://scripts/shop/mcd_klang.gd", besuch = "res://scripts/shop/mcd_besuch.gd", wege = "res://scripts/shop/mcd_wege.gd", bedienung = "res://scripts/shop/mcd_bedienung.gd", gaeste = "res://scripts/shop/mcd_gaeste.gd"}
const SAEULE := "res://scripts/ui/mcd_saeule.gd"
const START := [0.00037, 0.67908, 0.17542, 0.99084]          ## Startbild im Atlas (blender/wz_mcd_bilder.json), bis die Saeule ihr eigenes hat
const TABLETT := "res://scripts/shop/mcd_tablett.gd"
const STARTBILD := "res://assets/ui/mcd/start.webp"
var orte := {}                               ## data/mcd_plaetze.json
var form := Transform3D()                    ## lokal (x, hoch, -y) -> Welt
var raum: Node3D                             ## alles, was nur geladen da ist
var stand: int = B.DRAUSSEN
var netz: Node; var wege: Variant; var bedienung: Node; var gaeste: Node; var saeulen_ui: Node
var tuer: Node3D; var klang: Node; var besuch: Node
var _platz_t := {}; var _stuehle: Array = []; var _knoten := {}; var _fertig := false

func _init() -> void: name = "mcd"; add_to_group("mcd"); add_to_group("raum"); process_mode = Node.PROCESS_MODE_PAUSABLE; _daten()
func _daten() -> void:
	orte = JSON.parse_string(FileAccess.get_file_as_string(DATEN)); var u: Array = orte.ursprung; var a := Vector2(orte.achse_x[0], orte.achse_x[1])
	form = Transform3D(Basis(Vector3.UP, a.angle()), Vector3(u[0], float(u[1]) + float(orte.boden), u[2]))
	for p: Dictionary in orte.plaetze: _platz_t[int(p.nr)] = p
func build(_w: Node3D) -> void: pass
var _shader := {}; var _vor := {}                            ## gleich am Anfang und nie im zweiten Faden: dort geladen und zugleich gezeichnet kann die Engine stehen bleiben
func _ready() -> void:
	for n: String in ["mcd_raum", "mcd_holz", "mcd_bild", "mcd_glas", "mcd_schirm", "mcd_klar"]: if ResourceLoader.exists("res://shaders/%s.gdshader" % n): _shader[n] = load("res://shaders/%s.gdshader" % n); _vor[n] = ShaderMaterial.new(); _vor[n].shader = _shader[n]          # der erste Stoff uebersetzt den Shader (je 15 bis 25 ms): hier, solange die Welt noch laedt
	netz = _teil_neu("netz"); tuer = _teil_neu("tuer"); klang = _teil_neu("klang"); besuch = _teil_neu("besuch"); if Events.has_signal("graphics_changed"): Events.graphics_changed.connect(func(_p: String) -> void: _aussen.call_deferred())
func _teil_neu(n: String) -> Variant:          # Kind aus TEILE, null solange es die Datei nicht gibt
	if not ResourceLoader.exists(TEILE[n]): return null
	var g: GDScript = load(TEILE[n]); if g == null or not g.can_instantiate(): return null
	var k: Object = _gaeste_vor if n == "gaeste" and _gaeste_vor else g.new(); k.mcd = self; if n == "gaeste": _gaeste_vor = null
	if k is Node: add_child(k)
	return k

# ================================================================ Umrechnung
func welt(p: Vector2, hoch := 0.0) -> Vector3: return form * Vector3(p.x, hoch, -p.y)
func lokal(o: Vector3) -> Vector2: var q := form.affine_inverse() * o; return Vector2(q.x, -q.z)
func gier(grad: float) -> float: return wrapf(form.basis.get_euler().y + deg_to_rad(grad - 90.0), -PI, PI)
func innen(o: Vector3) -> bool: var q := form.affine_inverse() * o; var r: Array = orte.raum; return q.x > float(r[0]) and q.x < float(r[1]) and -q.z > float(r[2]) - .1 and -q.z < float(r[3]) and q.y > -1.0 and q.y < 3.6
static func v2(a: Array) -> Vector2: return Vector2(a[0], a[1])
func _x(p: Vector2, hoch: float, dreh: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, dreh), welt(p, hoch))

# ================================================================ Orte
func platz(nr: int) -> Dictionary:
	if not _platz_t.has(nr): return {}
	var p: Dictionary = _platz_t[nr]; var t: Dictionary = orte.tische[int(p.tisch) - 1]; var g := gier(p.blick); var w: Array[Vector3] = []
	for q: Array in p.weg: w.append(welt(v2(q)))
	var quer := absf(sin(deg_to_rad(float(p.blick)))) > .7; var tb: Array = t.tablett[int(p.tablett)]; var num := v2(t.nummer)
	if float(t.masse[0]) > 1.5: var f := Vector2.from_angle(deg_to_rad(float(p.blick))); num = v2(tb) + (f * .27 + f.orthogonal() * -.12 if absf(f.y) > .7 else f.orthogonal() * -.30)          # lange Theke: jeder stellt die Nummer hinter sein eigenes Tablett, die Mitte waere 1,9 m weg
	else:
		var f := Vector2.from_angle(deg_to_rad(float(p.blick))); var weit := .63; var zg := float(t.stell[0]) - float(t.mitte[0])
		if float(t.masse[0]) < .7 and absf(zg) > .3: num = Vector2(float(t.mitte[0]) + signf(zg) * (float(t.masse[0]) * .5 - .055), float(t.mitte[1])) + f * .10; weit = .76          # kleiner Tisch: auf den Streifen neben dem Tablett zum Gang hin, sonst greift die Bedienung quer vor ihm vorbei
		elif (orte.tische[int(p.tisch) - 1].tablett as Array).size() > 2: num -= f * (.067 if (v2(p.ort) - v2(t.mitte)).dot(Vector2(-f.y, f.x)) <= .12 else .20)          # vier Plaetze: die Nummern stehen hintereinander in der Gasse zwischen den Tabletts
		num -= f * maxf(0.0, (num - v2(p.ort)).dot(f) - weit)          # so weit reicht der Arm im Sitzen
		num -= f * maxf(0.0, (num - v2(t.mitte)).dot(f) + .06)          # jeder auf seiner Haelfte: sonst stehen die Nummern zweier Freunde ineinander
	return {nr = nr, art = "bank" if p.art == "bank" else "stuhl", lehne = p.art != "hocker", ort = welt(v2(p.ort)), gier = g, hoch = float(p.hoch), gang = welt(v2(p.gang)), weg = w, einstieg = w[-1] if not w.is_empty() else welt(v2(p.gang)), tisch = int(p.tisch),
		tisch_ort = welt(v2(t.mitte)), tisch_hoch = float(t.hoch), tisch_gr = Vector2(t.masse[0], t.masse[1]) if quer else Vector2(t.masse[1], t.masse[0]), tablett = _x(v2(tb), t.hoch, g), nummer = _x(num, t.hoch, _zum_gang(t)), stuhl = int(p.get("stuhl", 0)), raus = float(p.get("raus", 0.0))}
func _zum_gang(t: Dictionary) -> float: var d := v2(t.stell) - v2(t.mitte); return gier(rad_to_deg(roundf(d.angle() / (PI * .5)) * PI * .5) + 180.0)          # Schrift (+Z) zeigt zum Gang
func tisch(nr: int) -> Dictionary:
	if nr < 1 or nr > orte.tische.size(): return {}
	var t: Dictionary = orte.tische[nr - 1]; var tb: Array[Transform3D] = []; var pl: Array[int] = []
	for q: Array in t.tablett: tb.append(_x(v2(q), t.hoch, gier(q[2])))
	for p: Dictionary in orte.plaetze: if int(p.tisch) == nr: pl.append(int(p.nr))
	var d := v2(t.mitte) - v2(t.stell); return {nr = nr, ort = welt(v2(t.mitte)), hoch = float(t.hoch), gr = v2(t.masse), nummer = _x(v2(t.nummer), t.hoch, _zum_gang(t)), tabletts = tb, gang = welt(v2(t.gang)), stell = welt(v2(t.stell)), stell_gier = gier(rad_to_deg(d.angle())), plaetze = pl, lokal = t}
func saeule(nr: int) -> Dictionary:
	if nr < 1 or nr > orte.saeulen.size(): return {}
	var s: Dictionary = orte.saeulen[nr - 1]; var d := {nr = nr, ort = welt(v2(s.ort)), gier = gier(s.blick), steh = welt(v2(s.steh)), schirm_gr = v2(s.schirm_masse), lokal = s}
	for k: String in ["schirm", "halter", "karte", "bon", "code"]: d[k] = _knoten.get(str(s[k]))
	return d
func rueckgabe(nr: int) -> Dictionary:
	for r: Dictionary in orte.rueckgabe:
		if int(r.nr) == nr: var a: Array = r.get("ablage", [r.ort[0], r.ort[1], r.hoch]); var k: Array = r.get("klappe", a); return {nr = nr, art = str(r.art), steh = welt(v2(r.steh)), gier = gier(r.blick), ablage = _x(v2(a), a[2], gier(r.blick)), klappe = welt(v2(k), k[2])}
	return {}
func kueche() -> Dictionary:
	var k: Dictionary = orte.kueche; var w: Array[Vector3] = []; for q: Array in k.weg: w.append(welt(v2(q)))
	return {start = welt(v2(k.start)), ausgabe = _x(v2(k.brett), k.brett[2], gier(90)), weg = w}
## Knoten im Raum nach Namen (z. B. "saeule1_schirm"), null solange nicht geladen
func knoten(n: String) -> Node3D: return _knoten.get(n)

# ================================================================ Stuehle
func stuhl(nr: int) -> Transform3D: var s: Dictionary = orte.stuehle[nr - 1]; return _x(v2(s.ruhe), 0.0, gier(s.blick))
func stuhl_jetzt(nr: int) -> Transform3D: return _stuehle[nr - 1].x if nr >= 1 and nr <= _stuehle.size() else stuhl(nr)
func stuhl_setze(nr: int, x: Transform3D) -> void:
	if nr < 1 or nr > _stuehle.size(): return
	var s: Dictionary = _stuehle[nr - 1]; if klang and _fertig and x.origin.distance_squared_to(s.x.origin) > .000004 and Time.get_ticks_msec() > int(s.get("ton", 0)): s.ton = Time.get_ticks_msec() + 900; klang.go("mcd_stuhl", x.origin, -4.0)
	s.x = x; var l: Transform3D = raum.global_transform.affine_inverse() * x
	if s.has("mm"): (s.mm as MultiMesh).set_instance_transform(s.i, l)
	elif s.has("k"): (s.k as Node3D).transform = l
	if s.has("form"): (s.form as Node3D).transform = l * Transform3D(Basis(), Vector3(0, .42, 0))
func stuhl_sperrt(nr: int, an: bool) -> void: if nr >= 1 and nr <= _stuehle.size() and _stuehle[nr - 1].has("form"): (_stuehle[nr - 1].form as CollisionShape3D).set_deferred("disabled", not an)

# ================================================================ Laden
func geladen() -> bool: return _fertig
## Sofort ganz laden (Buehnen, Tests). Im Spiel macht das _process in Haeppchen
func lade_jetzt() -> void:
	if raum == null: _anfangen()
	while not _schritte.is_empty(): if (_schritte[0] as Callable).call() != false: _schritte.pop_front()
var _schritte: Array[Callable] = []          ## jeder Schritt unter 4 ms; gibt er false zurueck, kommt er im naechsten Bild wieder
var _sofort := true; var _modell: Node3D; var _echt := false; var _laenge := 0.0
func _anfangen() -> void:
	raum = Node3D.new(); raum.name = "raum"; raum.transform = form; raum.visible = false; add_child(raum); _echt = ResourceLoader.exists(MODELL)
	if _echt: _schritte = [_laden_an, _laden_da, _hinein, _stoffe.bind(0), _stoffe.bind(1), _stoffe.bind(2), _stoffe.bind(3), _stoffe.bind(4), _stoffe.bind(5), _belegen, _deckenbild, _kollision.bind(0), _kollision.bind(1), _kollision.bind(2), _stuhl_bau.bind(0), _stuhl_bau.bind(12), _stuhl_bau.bind(24), _lichter, _bildschirme, _neben_an, _neben_da, _wege_bau, _halter, _leute_da.bind(0), _leute_da.bind(1), _ende]
	else: _schritte = [_kollision.bind(-1), _kisten, _stuhl_bau.bind(-1), _wege_bau, _leute_da.bind(0), _leute_da.bind(1), _ende]
func _ende() -> void:
	_res.clear(); _fertig = true; _aussen(); bereit.emit()
var leute_an := true                         ## false: Buehnen ohne Gaeste und Bedienung
func _abbauen() -> void:
	_faden_aus()
	_bestellt = 0; _res.clear(); _fertig = false; _schritte.clear(); _stuehle.clear(); _knoten.clear(); _lampen.clear(); _sonden.clear(); _st.clear(); _teil.clear(); _schirm.clear(); if raum: raum.queue_free(); raum = null; _aussen()
const BILDER := ["mcd_lagen.jpg", "mcd_lagen_nr.webp", "mcd_eiche.jpg", "mcd_eiche_nr.webp", "mcd_boden.jpg", "mcd_boden_nr.webp", "mcd_bilder.jpg", "mcd_licht.webp"]
const ORT := "res://assets/models/mcd/"
var _was: Array = []
func _liste() -> Array:
	if _was.is_empty(): _was = [MODELL] + BILDER.map(func(n: String) -> String: return ORT + n) + (["res://assets/ui/fonts/blinker_600.ttf", SAEULE, STARTBILD, TABLETT, TEILE.wege, TEILE.bedienung, TEILE.gaeste].filter(func(n: String) -> bool: return ResourceLoader.exists(n)) as Array)
	return _was
var _res := {}
var _bestellt := 0
func _laden_an() -> bool:          # je Bild eine Datei anfordern
	while _bestellt < _liste().size(): ResourceLoader.load_threaded_request(_was[_bestellt]); _bestellt += 1; if not _sofort: return false
	return true
func _laden_da() -> bool:
	for n: String in _liste():
		if _res.has(n): continue
		if not _sofort and ResourceLoader.load_threaded_get_status(n) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
		_res[n] = ResourceLoader.load_threaded_get(n)
		if not _sofort: return false
	return true

# ---------------------------------------------------------------- Modell und Stoffe
const EBENE := 1 << 13                       ## alles vom Raum: die sechs Lampen und die Lampensonde sind nur fuer Leute und Essen, das Licht im Raum ist eingebacken
const NAH := 28.0; const FERN := 110.0       ## m bis zum Gebaeude: davor volle Moebel, dahinter einfache Koerper, ab FERN zeigt das Haus sein Fern-Glas
var _teil := {}                              ## huelle, voll, grob, glas: MeshInstance3D
var _st := {}                                ## Stoffe: flaeche, eiche, boden, bild, glas und dieselben mit "_frei" fuer bewegliche Teile
var _netze := {}                             ## stuhl_gelb, stuhl_braun, stuhl_strich, hocker: Mesh
func _hinein() -> void:
	_modell = (_res[MODELL] as PackedScene).instantiate(); _modell.name = "modell"
	for k: Node in _modell.get_children():
		if k is MeshInstance3D:
			var mi := k as MeshInstance3D; mi.layers = EBENE; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if str(mi.name).begins_with("stuhl") or mi.name == &"hocker": _netze[str(mi.name)] = mi.mesh; mi.queue_free()
			else: _teil[str(mi.name)] = mi
		elif k is Node3D: _knoten[str(k.name)] = k
	raum.add_child(_modell)
const STOFFE := [["flaeche", "raum", "lagen.jpg", "lagen_nr.webp"], ["eiche", "holz", "eiche.jpg", "eiche_nr.webp"], ["boden", "holz", "boden.jpg", "boden_nr.webp"], ["bild", "bild", "bilder.jpg", ""], ["flaeche_frei", "raum", "lagen.jpg", "lagen_nr.webp"], ["bild_frei", "bild", "bilder.jpg", ""]]
var _werte := {}                             ## mcd_innen.json
func _stoffe(i: int) -> void:
	if i == 0: _werte = JSON.parse_string(FileAccess.get_file_as_string(ORT + "mcd_innen.json"))
	var par := PackedVector4Array(); for q: Array in _werte.par: par.append(Vector4(q[0], q[1], q[2], q[3]))
	while par.size() < 64: par.append(Vector4(0, 1, 0, 0))
	var q: Array = STOFFE[i]; var m := ShaderMaterial.new(); m.shader = _shader["mcd_" + str(q[1])]; m.set_shader_parameter("farbe", _res[ORT + "mcd_" + q[2]]); if q[3] != "": m.set_shader_parameter("nr", _res[ORT + "mcd_" + q[3]])
	m.set_shader_parameter("par", par); m.set_shader_parameter("licht", _res[ORT + "mcd_licht.webp"])
	if str(q[0]).ends_with("_frei"): var s: Array = _werte.sonde; m.set_shader_parameter("frei", true); m.set_shader_parameter("netz", Vector4(s[0][0], s[0][1], s[1][0], s[1][1])); m.set_shader_parameter("zum_raum", Projection(form.affine_inverse()))
	_st[q[0]] = m
func _belegen() -> void:
	var g := ShaderMaterial.new(); g.shader = _shader.mcd_glas; _st.glas = g
	for t: String in _teil: _belege((_teil[t] as MeshInstance3D).mesh, "")
	for t: String in _netze: _belege(_netze[t], "_frei")
	_helligkeit(true)
## Decke von unten als kleines Bild (weiss = Lampe): die glasierten Fliesen spiegeln es (mcd_raum.gdshader)
const DECKE_BP := 40.0                       ## Bildpunkte je m
func _deckenbild() -> void:
	var j := _werte; if not j.has("decke"): return
	var gr := Vector2i(768, 512); var b := Image.create(gr.x, gr.y, true, Image.FORMAT_L8)
	for q: Array in j.decke: var g := maxi(2, roundi(float(q[2]) * DECKE_BP)); b.fill_rect(Rect2i(roundi(float(q[0]) * DECKE_BP - g * .5), roundi(float(q[1]) * DECKE_BP - g * .5), g, g), Color.WHITE if g < 4 else Color(.22, .22, .22))
	b.generate_mipmaps(); var m: ShaderMaterial = _st.flaeche
	m.set_shader_parameter("decke", ImageTexture.create_from_image(b)); m.set_shader_parameter("decke_mass", Vector4(gr.x / DECKE_BP, gr.y / DECKE_BP, float(j.decke_z), DECKE_BP)); m.set_shader_parameter("zum_raum", Projection(form.affine_inverse())); m.set_shader_parameter("decke_licht", DECKENLICHT)
func _belege(m: Mesh, dazu: String) -> void: for i in m.get_surface_count(): var a := m.surface_get_material(i); if a and _st.has(a.resource_name + dazu): (m as ArrayMesh).surface_set_material(i, _st[a.resource_name + dazu])

# ---------------------------------------------------------------- Licht
const LAMPEN := [[4.5, 2.5, 5.5], [4.5, 6.5, 5.5], [8.8, 4.3, 5.5], [13.0, 4.5, 5.5], [15.8, 1.8, 5.0], [10.5, 8.8, 5.5]]
var _lampen: Array[OmniLight3D] = []; var _sonden: Array[ReflectionProbe] = []; var _sonde_std := -99.0; var _hell := -1.0
func _lichter() -> void:
	for i in LAMPEN.size():          # ohne Glanz: sonst stehen sie als weisse Baelle in den Scheiben des Hauses
		var l := OmniLight3D.new(); l.omni_range = LAMPEN[i][2]; l.light_color = Color(1.0, .83, .64); l.light_energy = .85; l.omni_attenuation = 1.2; l.shadow_enabled = false; l.light_cull_mask = 0xFFFFF & ~EBENE; l.light_specular = 0.0; l.light_size = .3
		l.position = Vector3(LAMPEN[i][0], 2.75, -float(LAMPEN[i][1])); l.distance_fade_enabled = true; l.distance_fade_begin = 32.0; l.distance_fade_length = 8.0; raum.add_child(l); _lampen.append(l)
	for i in 2:          # 0 fuer den Raum selbst (nur Spiegelung), 1 fuer Leute, Essen und Kleinteile (dazu das Raumlicht statt des Himmels)
		var s := ReflectionProbe.new(); s.position = Vector3(9.5, 1.6, -6.1); s.size = Vector3(19.0, 3.5, 12.2); s.origin_offset = Vector3(-1.2, -.1, 1.6); s.interior = true; s.box_projection = true; s.max_distance = 40.0; s.update_mode = ReflectionProbe.UPDATE_ONCE; s.enable_shadows = false; s.blend_distance = .25 if i == 0 else .04
		s.cull_mask = EBENE | 1; s.reflection_mask = EBENE if i == 0 else 0xFFFFF & ~EBENE; s.ambient_mode = ReflectionProbe.AMBIENT_DISABLED if i == 0 else ReflectionProbe.AMBIENT_COLOR; s.ambient_color = Color(1.0, .94, .86); s.ambient_color_energy = .4; raum.add_child(s); _sonden.append(s)
## Kunstlicht brennt immer (in echt auch tags), das Himmelslicht durch die Fenster geht mit der Sonne. Nachts stellt sich das Auge um (sky.gd): deshalb etwas weniger
func _helligkeit(neu := false) -> void:
	var std := float(Game.state.get("hour", 15.0)) if Game.state else 15.0; var tag := smoothstep(5.6, 8.2, std) * (1.0 - smoothstep(18.6, 21.2, std)); var sk: Node = Game.world.sys.get("sky") if Game.world and is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	if sk and "_w" in sk and sk._w is Dictionary: tag *= lerpf(1.0, .55, clampf(float(sk._w.get("decke", 0.0)), 0.0, 1.0))
	if not neu and absf(tag - _hell) < .004: return
	_hell = tag; var k := KUNST * lerpf(.72, 1.0, tag)
	for n: String in _st:
		if n == "glas": continue
		_st[n].set_shader_parameter("kunst", k); _st[n].set_shader_parameter("himmel", HIMMEL * tag); if n.begins_with("flaeche") or n.begins_with("bild"): _st[n].set_shader_parameter("leuchten", lerpf(.62, 1.0, tag))
	for l in _lampen: l.light_energy = .85 * lerpf(.72, 1.0, tag)
	if _sonden.size() == 2: _sonden[1].ambient_color = Color(1.0, .94, .86).lerp(Color(.95, .96, .97), tag * .45); _sonden[1].ambient_color_energy = lerpf(.30, .46, tag)
	if absf(std - _sonde_std) > .7: _sonde_std = std; for s in _sonden: s.update_mode = ReflectionProbe.UPDATE_ALWAYS; s.update_mode = ReflectionProbe.UPDATE_ONCE
const DECKENLICHT := Vector3(1.0, .95, .88) * 420.0          ## Leuchtdichte eines kleinen Strahlers in der Spiegelung (Wand = rund 0,5); die grossen Felder sind matter
const KUNST := Vector3(.92, 1.05, 1.12); const HIMMEL := Vector3(.92, 1.0, 1.12) * 1.1

# ---------------------------------------------------------------- Bildschirme der Saeulen
var _schirm: Array[MeshInstance3D] = []
func _bildschirme() -> void:
	var t: Texture2D = null; var g: Variant = load(SAEULE) if ResourceLoader.exists(SAEULE) else null; if g is GDScript and (g as GDScript).can_instantiate(): t = g.call("startbild")
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; m.albedo_color = Color(.95, .95, .95)
	if t: m.albedo_texture = t
	else: m.albedo_texture = load(ORT + "mcd_bilder.jpg"); var a := START; m.uv1_offset = Vector3(a[0], a[1], 0); m.uv1_scale = Vector3(a[2] - a[0], a[3] - a[1], 1)
	var ma: Material = g.call("stoff", t) if t else m          # leuchtet wie ein echter Bildschirm (shaders/mcd_schirm.gdshader)
	for s: Dictionary in orte.saeulen:
		var k: Node3D = _knoten.get(str(s.schirm)); if k == null: continue
		var mi := MeshInstance3D.new(); mi.name = "bild"; var q := QuadMesh.new(); q.size = v2(s.schirm_masse); q.material = ma; mi.mesh = q; mi.layers = EBENE; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.position.z = .001; k.add_child(mi); _schirm.append(mi)
## Wegenetz rechnen und den Plan der Essensmodelle lesen: nebenher in einem zweiten Faden
var _faden := -1; var _gaeste_vor: Node
func _neben_an() -> void:
	if wege == null: wege = _teil_neu("wege")
	var w: Variant = wege; var t: GDScript = load(TABLETT) if ResourceLoader.exists(TABLETT) else null; var gs: GDScript = load(TEILE.gaeste) if leute_an and gaeste == null and ResourceLoader.exists(TEILE.gaeste) else null; var tu := func() -> void:
		if w: w.baue(999)
		if t: t.call("plan"); t.call("netz", "nummer")
		if gs and gs.can_instantiate(): _gaeste_vor = gs.new(); _gaeste_vor.mcd = self; _gaeste_vor.rechne()
	if _sofort: tu.call()
	else: _faden = WorkerThreadPool.add_task(tu, false, "McDonald's Wege")
func _faden_aus() -> void:
	if _faden >= 0: Faeden.warte(_faden); _faden = -1
	if _gaeste_vor: _gaeste_vor.free(); _gaeste_vor = null
func _exit_tree() -> void: _faden_aus()
func _neben_da() -> bool:
	if _faden < 0: return true
	if not WorkerThreadPool.is_task_completed(_faden): return false
	Faeden.warte(_faden); _faden = -1; return true
func _wege_bau() -> bool:
	if wege == null: wege = _teil_neu("wege")
	return wege == null or bool(wege.baue(999))
func _halter() -> bool: return besuch == null or besuch.halter_schritt()
## Leute und Bedienung erst, wenn der Raum steht; sie bleiben danach da
func _leute_da(teil := -1) -> void:
	if not leute_an: return
	if bedienung == null and teil != 1: bedienung = _teil_neu("bedienung")
	if gaeste == null and teil != 0: gaeste = _teil_neu("gaeste"); if gaeste and netz: netz.gaeste = gaeste

# ---------------------------------------------------------------- Sehen: draussen unsichtbar, solange man nicht hineinsehen kann
var _haus: Node3D; var _fern: Array[Node3D] = []; var _an := false; var _voll := false
func _aussen() -> void:          # Fern-Glas des Hauses bleibt zu, bis der Raum steht
	if _haus == null or not is_instance_valid(_haus): return
	for f in _fern: if is_instance_valid(f): (f as GeometryInstance3D).visibility_range_begin = FERN * _weite() if _fertig else 0.0
func _weite() -> float: return {"niedrig": .5, "mittel": .8, "hoch": 1.0, "ultra": 1.3}.get(str(Game.settings.get("preset", "hoch")), 1.0) if Game.settings else 1.0
func _suche_haus() -> void:
	if _haus and is_instance_valid(_haus) or Game.world == null or not is_instance_valid(Game.world) or not Game.world.get("sys") is Dictionary: return
	var L: Node = Game.world.sys.get("landmarks"); if L: haus_ist(L.get_node_or_null("wz_3613"))
func haus_ist(h: Node3D) -> void:
	_haus = h; _fern.clear(); if h == null: return
	for k: Node in h.find_children("fern*", "GeometryInstance3D", true, false): _fern.append(k)
	_aussen(); if tuer: tuer.haus(h)
func _abstand(p: Vector2) -> float: return p.distance_to(p.clamp(Vector2.ZERO, Vector2(19, 12.2)))
func _zeigen(c: Vector3) -> void:
	var p := lokal(c); var d := _abstand(p); var drin := innen(c); var an := _fertig and (drin or d < FERN * _weite() and (p.y < .4 or p.x < .4)); var voll := an and (drin or d < NAH * minf(_weite(), 1.0) + (1.5 if _voll else 0.0))
	if an != _an or raum.visible != an: _an = an; raum.visible = an
	if _teil.is_empty(): return
	_voll = voll; (_teil.voll as Node3D).visible = voll; (_teil.grob as Node3D).visible = not voll; for s: Dictionary in _stuehle: (s.k as Node3D).visible = voll
	for m in _schirm: m.visible = voll
func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null; if cam == null: return
	var c := cam.global_position; var d := _abstand(lokal(c)); _suche_t -= dt
	if _suche_t <= 0.0: _suche_t = .5; _suche_haus(); if raum and not _st.is_empty(): _helligkeit()
	if raum == null:
		if selbst and Raeume.darf_laden(self, c): _sofort = false; _anfangen()
		return
	if selbst and Raeume.muss_weg(self, c): _abbauen(); return
	if not _schritte.is_empty():
		var t := Time.get_ticks_usec(); var gut: Variant = (_schritte[0] as Callable).call(); if gut != false: _schritte.pop_front()
		_laenge = maxf(_laenge, (Time.get_ticks_usec() - t) * .001); return
	_zeigen(c); if _an and d < 30.0: _schattenflecken()
var _suche_t := 0.0; var selbst := true      ## false: Buehnen laden selbst
func _besetzt() -> bool: return stand != B.DRAUSSEN
## Weiche Schatten der Leute am Boden (der Raum hat keine Schattenlampen)
var _fl := PackedVector4Array()
func _schattenflecken() -> void:
	if not _st.has("boden"): return
	_fl.clear(); for q: Array in fuesse(): var o: Vector3 = q[0]; if innen(o) and _fl.size() < 24: _fl.append(Vector4(o.x, o.y, o.z, q[1]))
	var n := _fl.size(); while _fl.size() < 24: _fl.append(Vector4(0, -99, 0, 0))
	_st.boden.set_shader_parameter("fuesse", _fl); _st.boden.set_shader_parameter("fuesse_n", n)
## Orte aller Leute in der Naehe: fuer die Tuer. Auch wer auf dem Moped davor steht
func leute() -> Array[Vector3]:
	var o: Array[Vector3] = []; for q: Array in fuesse(): o.append(q[0])
	if Game and is_instance_valid(Game.player) and Game.player is Node3D and Game.player.is_inside_tree() and not (Game.get("fuss") and Game.fuss.get("aktiv")): o.append(Game.player.global_position)
	return o
func tuer_auf(_nr := 1) -> bool: return tuer == null or tuer.auf()
## [Ort (Boden), Staerke 0..1] aller Leute im Raum
func fuesse() -> Array:
	var o := []; var z := get_tree().get_first_node_in_group("zufuss"); if z is Node3D and z.get("aktiv"): o.append([z.global_position, .9])
	for m: Node in get_tree().get_nodes_in_group("mitspieler"): if m.has_method("ort") and m.get("fuss") and m.fuss.an: o.append([m.ort(), .9])
	for k: Node in [gaeste, bedienung]: if k and k.has_method("orte"): for q: Vector3 in k.orte(): o.append([q, .9])
	return o

func _kollision(teil: int) -> void:          # -1 alles, sonst 0 Boden und Decke, 1 Waende und Theken, 2 Tische
	if teil in [-1, 0]: _kol_boden()
	if teil in [-1, 1]: _kol_koerper()
	if teil in [-1, 2]: _kol_tische()
var _w_: StaticBody3D
func _kol_boden() -> void:
	var boden := StaticBody3D.new(); boden.collision_layer = 1; boden.collision_mask = 0; boden.set_meta("surface", "fliese"); raum.add_child(boden); _kasten(boden, -.02, 18.95, -.02, 12.1, -.30, 0.0)
	for m: Array in orte.matten: var mk := StaticBody3D.new(); mk.collision_layer = 1; mk.collision_mask = 0; mk.set_meta("surface", "matte"); raum.add_child(mk); _kasten(mk, m[0], m[2], m[1], m[3], -.05, .012)
	_w_ = StaticBody3D.new(); _w_.name = "koerper"; _w_.collision_layer = 2; _w_.collision_mask = 0; _w_.set_meta("surface", "fliese"); raum.add_child(_w_); _kasten(_w_, 0.0, 18.95, 0.0, 12.2, orte.decke, float(orte.decke) + .2)
## Die stehenden Glasfluegel an der Tuer bekommen einen eigenen Koerper: Leute stossen daran an, die Kamera nicht (sonst springt sie beim Hinausgehen in den Nacken)
func _kol_koerper() -> void:
	var glas := StaticBody3D.new(); glas.name = "koerper_glas"; glas.collision_layer = 2; glas.collision_mask = 0; glas.set_meta("surface", "fliese"); glas.add_to_group("kamera_durch"); raum.add_child(glas)
	for k: Array in orte.koerper: _kasten(glas if k[6] == "glas" else _w_, k[0], k[1], k[2], k[3], k[4], k[5])
func _kol_tische() -> void: for t: Dictionary in orte.tische: var mx := float(t.masse[0]) * .5; var my := float(t.masse[1]) * .5; _kasten(_w_, float(t.mitte[0]) - mx, float(t.mitte[0]) + mx, float(t.mitte[1]) - my, float(t.mitte[1]) + my, float(t.hoch) - .04, t.hoch); _kasten(_w_, float(t.mitte[0]) - .05, float(t.mitte[0]) + .05, float(t.mitte[1]) - .05, float(t.mitte[1]) + .05, 0.0, t.hoch)
func _kasten(b: StaticBody3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var c := CollisionShape3D.new(); var f := BoxShape3D.new(); f.size = Vector3(x1 - x0, z1 - z0, y1 - y0); c.shape = f; c.position = Vector3((x0 + x1) * .5, (z0 + z1) * .5, -(y0 + y1) * .5); b.add_child(c)

## Nur bis das Raum-Modell da ist: alles als einfache Kisten
func _kisten() -> void:
	var farben := {wand = Color(.82, .79, .73), theke = Color(.76, .58, .38), bank = Color(.78, .60, .36), saeule = Color(.92, .92, .9), tafel = Color(.95, .94, .9), glas = Color(.7, .8, .85, .3)}
	for k: Array in orte.koerper: if k[6] != "wand" or float(k[1]) > 0.2 and float(k[2]) > .1: _kiste(k[0], k[1], k[2], k[3], k[4], k[5], farben.get(k[6], Color.GRAY))
	_kiste(-.02, 18.95, -.02, 12.1, -.02, 0.0, Color(.72, .62, .50))
	for t: Dictionary in orte.tische: _kiste(float(t.mitte[0]) - float(t.masse[0]) * .5, float(t.mitte[0]) + float(t.masse[0]) * .5, float(t.mitte[1]) - float(t.masse[1]) * .5, float(t.mitte[1]) + float(t.masse[1]) * .5, float(t.hoch) - .03, t.hoch, Color(.93, .93, .91))
	for s: Dictionary in orte.saeulen:
		var vorn := gier(float(s.blick)) - form.basis.get_euler().y
		for k: String in ["schirm", "halter", "karte", "bon", "code"]:
			var n: Node3D
			if k == "schirm": var mi := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = v2(s.schirm_masse); mi.mesh = q; n = mi
			else: n = Node3D.new()
			var lo: Vector3 = {schirm = Vector3(0, 1.66, .062), halter = Vector3(-.36, 1.12, -.02), karte = Vector3(0, 1.10, .10), bon = Vector3(.18, 1.02, .07), code = Vector3(-.12, 1.14, .07)}[k]
			n.name = str(s[k]); n.transform = Transform3D(Basis(Vector3.UP, vorn), Vector3(s.ort[0], 0, -float(s.ort[1]))) * Transform3D(Basis(), lo); raum.add_child(n); _knoten[str(s[k])] = n
func _kiste(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, c: Color) -> void:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(x1 - x0, z1 - z0, y1 - y0); var m := StandardMaterial3D.new(); m.albedo_color = c; if c.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material = m; mi.mesh = b; mi.position = Vector3((x0 + x1) * .5, (z0 + z1) * .5, -(y0 + y1) * .5); raum.add_child(mi)
var _sk: StaticBody3D
func _stuhl_bau(ab: int) -> void:            # je zwoelf Stueck; -1 = alle
	if ab <= 0: _sk = StaticBody3D.new(); _sk.name = "stuhl_koerper"; _sk.collision_layer = 2; _sk.collision_mask = 0; raum.add_child(_sk)
	for i in range(maxi(ab, 0), orte.stuehle.size() if ab < 0 or ab >= 24 else ab + 12):
		var s: Dictionary = orte.stuehle[i]; var hocker: bool = s.art == "hocker"; var c := CollisionShape3D.new(); var f := BoxShape3D.new(); f.size = Vector3(.36, .45, .36) if hocker else Vector3(.42, .84, .44); c.shape = f; _sk.add_child(c)
		var k := Node3D.new(); var n := "hocker" if hocker else "stuhl_" + str(s.farbe)
		if _netze.has(n): var mi := MeshInstance3D.new(); mi.mesh = _netze[n]; mi.layers = EBENE; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.rotation.y = PI; k.add_child(mi)          # im Modell zeigt die Lehne nach -Z, hier ist -Z der Blick
		else:
			var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(.42, .05, .42); mi.mesh = b; mi.position.y = .425; k.add_child(mi)
			if not hocker: var l := MeshInstance3D.new(); var lb := BoxMesh.new(); lb.size = Vector3(.40, .32, .04); l.mesh = lb; l.position = Vector3(0, .66, .20); k.add_child(l)
		raum.add_child(k); _stuehle.append({x = Transform3D(), k = k, form = c}); stuhl_setze(i + 1, stuhl(i + 1))

# ================================================================ F: alles in mcd_besuch.gd
## Fuer shop/raeume.gd
func raum_id() -> String: return "mcd"
func raum_name() -> String: return "im McDonald's"
func klangart() -> String: return "gastraum"
func abstand(o: Vector3) -> float: return _abstand(lokal(o))
func belegt() -> bool: return raum != null
func besetzt() -> bool: return _besetzt()
func f_meins() -> bool: return besuch != null and besuch.f_meins()
func hinweis() -> Dictionary: return besuch.hinweis() if besuch else {}
func druck() -> bool: return besuch != null and besuch.druck()
func nummer_knoten(n: int) -> Node3D: return besuch.nummer_knoten(n) if besuch else null
func tablett_von(spieler: int) -> Node3D: return besuch.tablett_von(spieler) if besuch else null
func nummer_von(spieler: int) -> Node3D: return besuch.nummer_von(spieler) if besuch else null
