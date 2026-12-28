extends Node
## SPIEGELBILD: gibt Glas, Lack und Wasser einen echten Himmel (mit Wolken, in Farbe) und die echte Umgebung (Haeuser, Baeume, Strasse) zum Spiegeln.
## Der Shader dazu ist shaders/spiegel.gdshaderinc (dort steht, wie man ihn einbindet). Fuer andere Module reicht eine Zeile je Material:
##   preload("res://scripts/fx/spiegel.gd").anmelden(material)
## Gebaut wird der Knoten einmal von scripts/world/buildings.gd (starten). Fehlt er oder laeuft der sparsame Weg, bleibt es beim einfachen Himmelsverlauf.
## Kosten: ein Himmelsbild 384 x 384 alle 1,5 s (etwa ein Zwanzigstel des Wolkenbildes), Umfeldkarte 6 + 4 MB Bildspeicher, im Shader je Glaspunkt SCHRITTE + 9 Zugriffe.
const SCHRITTE := {niedrig = 0, mittel = 8, hoch = 13, ultra = 18}
const KANTE := 384
const TAKT := 1.5
static var _werte := {}
static var _mats: Array[WeakRef] = []
static var _aktiv: Node                # beim Wechsel der Welt lebt der alte Knoten noch kurz neben dem neuen: nur der neue raeumt auf
var _vp: SubViewport; var _mat: ShaderMaterial; var _himmel: Node; var _namen := PackedStringArray(); var _t := 0.0; var _alt := []

static func anmelden(m: ShaderMaterial) -> void:
	_mats.append(weakref(m))
	for k: String in _werte: m.set_shader_parameter(k, _werte[k])
static func setzen(k: String, v: Variant) -> void:
	if _werte.has(k) and _werte[k] == v: return
	_werte[k] = v
	for i in range(_mats.size() - 1, -1, -1):
		var m: ShaderMaterial = _mats[i].get_ref()
		if m: m.set_shader_parameter(k, v)
		else: _mats.remove_at(i)

## himmel = Knoten von scripts/world/sky.gd (oder null), umfeld = baked/buildings_umfeld.res (oder null)
static func starten(eltern: Node, himmel: Node, umfeld: Resource) -> Node:
	var s: Node = (load("res://scripts/fx/spiegel.gd") as GDScript).new(); s.name = "Spiegelbild"; s._himmel = himmel
	if umfeld and umfeld.has_meta("hoch"): setzen("sp_hoch", umfeld.get_meta("hoch")); setzen("sp_farbe", umfeld.get_meta("farbe"))
	_aktiv = s; eltern.add_child(s); return s
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _himmel and RenderingServer.get_rendering_device() != null:
		_mat = ShaderMaterial.new(); _mat.shader = load("res://shaders/spiegel_himmel.gdshader"); for u: Dictionary in _mat.shader.get_shader_uniform_list(): if not u.name in ["fuell_satt", "zeile", "punkt", "mond_tex"]: _namen.append(u.name)
		_mat.set_shader_parameter("fuell_satt", 1.0); _mat.set_shader_parameter("zeile", 0.0); _mat.set_shader_parameter("punkt", 2.4 / KANTE)
		_vp = SubViewport.new(); _vp.disable_3d = true; _vp.use_hdr_2d = true; _vp.gui_disable_input = true; _vp.size = Vector2i(KANTE, KANTE); _vp.render_target_update_mode = SubViewport.UPDATE_DISABLED; _vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		var r := ColorRect.new(); r.material = _mat; r.size = Vector2(KANTE, KANTE); r.mouse_filter = Control.MOUSE_FILTER_IGNORE; _vp.add_child(r); add_child(_vp); setzen("sp_himmel", _vp.get_texture())
	stufe(str(Game.settings.get("preset", "hoch"))); Events.graphics_changed.connect(stufe); auffrischen()
func _exit_tree() -> void:
	if _aktiv == self: _werte.clear(); _aktiv = null

func stufe(p: String) -> void:
	setzen("sp_schritte", int(SCHRITTE.get(p, 0)) if RenderingServer.get_rendering_device() != null and _werte.has("sp_hoch") else 0); setzen("sp_bild", _vp != null and p != "niedrig"); _alt = []

func _process(d: float) -> void:
	_t += d
	if _t >= TAKT: auffrischen()

## Licht und Himmelsbild sofort nachziehen (Uhr verstellt, Wetter gewechselt, Buehne)
func auffrischen() -> void:
	_t = 0.0
	if _himmel == null or not is_instance_valid(_himmel): return
	var env: Environment = _himmel.env; var so: DirectionalLight3D = _himmel.sonne; var a := env.ambient_light_color.srgb_to_linear(); var ae := env.ambient_light_energy
	setzen("sp_grund", Vector3(a.r, a.g, a.b) * ae)
	if so: var c := so.light_color.srgb_to_linear() * (so.light_energy if so.visible else 0.0); setzen("sp_licht", Vector3(c.r, c.g, c.b))
	setzen("sp_sonne", _himmel.sonne_richtung())
	var q: ShaderMaterial = env.sky.sky_material as ShaderMaterial
	if q == null: return
	var hz: Variant = q.get_shader_parameter("dunst_farbe"); var hm: Variant = q.get_shader_parameter("himmel_mittel")
	if hz is Vector3: setzen("sp_rand", hz)
	if hm is Vector3: setzen("sp_zenit", hm)
	if _vp == null or not _werte.get("sp_bild", false): return
	for n in _namen: _mat.set_shader_parameter(n, q.get_shader_parameter(n))
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
