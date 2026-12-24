extends Node3D
## Weltmarke: Lichtsaeule, schwebendes 3D-Symbol, Bodenring, Name. Fuer Auftraege, Missionen, Laeden, Rennen ...
##   const Marker := preload("res://scripts/jobs/marker.gd")
##   var m := Marker.make("pizza", Color("#ff7a3c"), "Pizzeria"); add_child(m); m.global_position = boden
##   m.radius = 5.5        Ringgroesse (0 = kein Ring) · m.fuellung(0..1) Fortschrittsbogen · m.leuchten(0..1) "jetzt!" in Gruen
##   m.kraft = .5          zurueckhaltender (z. B. uebernaechstes Ziel) · m.saeule = false   nur Symbol und Ring
## art: pizza doener burger brezel zeitung paket kreuz blume torte kiste zahnrad moped kamera haus matte flagge stern geld schrott schluessel blitz kerze frage pfeil eis
##      dazu Namen wie ziel, start, rennen, stunt, flucht, werkstatt, haendler, tanken, wette, foto, scheune (siehe GLEICH)
const Formen := preload("res://scripts/jobs/marker_formen.gd")
const GLEICH := {ziel = "flagge", finish = "flagge", rennen = "flagge", race = "flagge", checkpoint = "flagge", start = "pfeil", stunt = "blitz", flucht = "blitz", werkstatt = "schluessel", kunde = "schluessel", haendler = "moped", scheune = "moped", wrack = "moped", tanken = "kanister", tankstelle = "kanister",
	wette = "geld", geld_ = "geld", foto = "kamera", broetchen = "brezel", apotheke = "kreuz", blumen = "blume", getraenke = "kiste", eilkurier = "zahnrad", ersatzteil = "zahnrad", leihmoped = "moped", zuendkerze = "kerze", mcdonalds = "burger", fund = "schrott", liefern = "haus", nachschub = "eis", spaetschicht = "schluessel", crew = "schluessel"}
static var _sh := {}
static var _zyl: CylinderMesh
static var sofort := true                  ## false = Symbol im Nebenfaden bauen (main.gd stellt das nach dem Laden um); es blendet ohnehin weich ein

var art := "pfeil"
var farbe := Color(1, .75, .2)
var text := ""
var kraft := 1.0
var saeule := true
var radius := 5.5:
	set(v): radius = v; _ring_neu = true
var hoehe := 2.35                          ## Schwebehoehe des Symbols
var _licht: MeshInstance3D; var _ring: MeshInstance3D; var _sym: MeshInstance3D; var _name: Label3D
var _ring_neu := true; var _t := randf() * 6.0; var _fuell := 0.0; var _gut := 0.0; var _gut_ziel := 0.0; var _ein := 0.0

static func make(art_: String, farbe_: Color, text_: String) -> Node3D:
	var m: Node3D = (load("res://scripts/jobs/marker.gd") as GDScript).new(); m.art = GLEICH.get(art_, art_); m.farbe = farbe_; m.text = text_; return m

static func _mat(n: String) -> ShaderMaterial:
	if not _sh.has(n): _sh[n] = load("res://scripts/jobs/marker_%s.gdshader" % n)
	var m := ShaderMaterial.new(); m.shader = _sh[n]; return m

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_to_group("weltmarken")
	if _zyl == null: _zyl = CylinderMesh.new(); _zyl.top_radius = 1.0; _zyl.bottom_radius = 1.0; _zyl.height = 1.0; _zyl.cap_top = false; _zyl.cap_bottom = false; _zyl.radial_segments = 40; _zyl.rings = 1
	_licht = MeshInstance3D.new(); _licht.mesh = _zyl; _licht.material_override = _mat("licht"); _licht.material_override.set_shader_parameter("farbe", farbe); _still(_licht); _licht.visible = saeule
	_sym = MeshInstance3D.new(); _sym.mesh = Formen.form(art, farbe) if sofort else Formen.form_bald(art, farbe); _sym.material_override = _mat("symbol"); _still(_sym)
	if text != "":
		_name = Label3D.new(); _name.text = text; _name.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _name.font_size = 64; _name.pixel_size = .0042; _name.outline_size = 14; _name.modulate = Color(1, 1, 1, 0); _name.outline_modulate = Color(0, 0, 0, 0); _name.no_depth_test = false; _name.shaded = false; _name.double_sided = true
		var f: Font = _schrift(); if f: _name.font = f
		add_child(_name)

static func _schrift() -> Font:
	for p: String in ["res://assets/ui/fonts/barlow_condensed_700.ttf"]: if ResourceLoader.exists(p): return load(p)
	return null

func _still(m: MeshInstance3D) -> void: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; add_child(m)
func fuellung(x: float) -> void: _fuell = x
func leuchten(x: float) -> void: _gut_ziel = x

func _boden(p: Vector3) -> float: return (load("res://scripts/jobs/strecke.gd") as GDScript).hoehe(Vector2(p.x, p.z))

## Ring liegt auf dem echten Boden auf (Strasse, Bordstein, Hang)
func _ring_bauen() -> void:
	_ring_neu = false; if _ring: _ring.queue_free(); _ring = null
	if radius <= 0.0: return
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var N := clampi(int(radius * 14.0), 40, 72); var rr := [0.0, .45, .8, .93, 1.0]; var o := global_position
	for i in N + 1:
		var w := float(i) / N; var d := Vector3(sin(w * TAU), 0, -cos(w * TAU))
		for r: float in rr: var p := d * r * radius; p.y = _boden(o + p) - o.y + .03; st.set_uv(Vector2(w, r)); st.set_normal(Vector3.UP); st.add_vertex(p)
	var k := rr.size()
	for i in N: for j in k - 1: var a := i * k + j; st.add_index(a); st.add_index(a + 1); st.add_index(a + k + 1); st.add_index(a); st.add_index(a + k + 1); st.add_index(a + k)
	_ring = MeshInstance3D.new(); _ring.mesh = st.commit(); _ring.material_override = _mat("ring"); _ring.material_override.set_shader_parameter("farbe", farbe); _ring.material_override.set_shader_parameter("radius", radius); _ring.material_override.set_shader_parameter("vor", .4 if radius < 2.0 else .035); _still(_ring); _ring.top_level = true; _ring.global_position = o

var _warte := 0.0; var _abstand_t := 0.0
func _process(dt: float) -> void:
	_warte += dt; if _warte < _abstand_t or not is_visible_in_tree(): return          # weit weg reichen 15 bis 30 Bilder je Sekunde
	dt = _warte; _warte = 0.0
	if _sym.mesh == null: _sym.mesh = Formen.form_bald(art, farbe)
	_t += dt; _ein = minf(1.0, _ein + dt * 2.2); _gut = move_toward(_gut, _gut_ziel, dt * 9.0)
	if _ring_neu: _ring_bauen()
	var c := get_viewport().get_camera_3d(); var e := 30.0 if c == null else c.global_position.distance_to(global_position); _abstand_t = 0.0 if e < 60.0 or _ein < 1.0 else (.032 if e < 160.0 else .066); var weit := smoothstep(35.0, 280.0, e); var auf := 1.0 - pow(1.0 - _ein, 3.0)
	var k := kraft * auf
	if _licht and saeule:
		var b := lerpf(minf(.75, radius * .5), 5.0, smoothstep(30.0, 620.0, e)); var h := lerpf(9.0, 70.0, smoothstep(25.0, 420.0, e)) * auf
		_licht.scale = Vector3(b, h, b); _licht.position.y = h * .5 - .25; var m: ShaderMaterial = _licht.material_override; m.set_shader_parameter("kraft", k); m.set_shader_parameter("weit", weit)
	# Symbol: schwebt, dreht sich, wird in der Ferne groesser, damit man es noch erkennt
	var gr := lerpf(1.0, 1.2, _gut) * (1.0 + maxf(0.0, e - 22.0) * .021) * auf * (1.0 if radius > 2.0 else .62); gr = minf(gr, 9.0); var y := (hoehe if radius > 2.0 else 1.25) + sin(_t * 1.7) * .07 + (gr - 1.0) * .62
	_sym.position = Vector3(0, y, 0); _sym.scale = Vector3.ONE * gr
	if c: _sym.rotation = Vector3(0, atan2(c.global_position.x - global_position.x, c.global_position.z - global_position.z) + sin(_t * .9) * .55, 0)
	var sm: ShaderMaterial = _sym.material_override; sm.set_shader_parameter("kraft", clampf(smoothstep(.8, 2.6, e) * clampf(kraft * 2.0, 0, 1), 0, 1) * smoothstep(1500.0, 1100.0, e)); sm.set_shader_parameter("gut", _gut)
	if _ring: var rm: ShaderMaterial = _ring.material_override; rm.set_shader_parameter("kraft", k); rm.set_shader_parameter("fuell", _fuell); rm.set_shader_parameter("gut", _gut)
	if _name:
		var a := (1.0 - smoothstep(38.0, 60.0, e)) * smoothstep(2.0, 5.0, e) * k; _name.visible = a > .02; _name.modulate.a = a; _name.outline_modulate.a = a * .55; _name.position = Vector3(0, y + .82 * gr, 0); _name.scale = Vector3.ONE * (1.0 + maxf(0.0, e - 14.0) * .035)

func _exit_tree() -> void: if is_instance_valid(_ring): _ring.queue_free()
func _enter_tree() -> void: _ring_neu = true
