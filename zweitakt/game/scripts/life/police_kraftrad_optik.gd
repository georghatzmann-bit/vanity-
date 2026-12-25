extends Node3D
## Aussehen und Ton der Motorradstreife: eine Beta in Weiss-Blau, Fahrer mit weissem Helm und Warnjacke, Blaulicht auf einem Stab hinten, Martinshorn.
## Haengt unter dem Kraftrad (police_kraftrad.gd). Wird beim Laden gebaut, damit es in der Jagd nicht ruckelt.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const BLEND := preload("res://shaders/fx_leuchten.gdshader")
const BLAU := Color(.045, .20, 1.0)
const FARBEN := {lack = "#f2f4f5", lack2 = "#0b57a8", felge = "#1c1c1e", sitz = "#151515"}
const KLEIDUNG := {jacke = "#d7e51b", hose = "#14171e", handschuhe = "#111318", helm = "#f4f5f6", helm2 = "#0b57a8", helm_art = "integral", visier = "dunkel"}
var w: AnimatableBody3D; var n: Node3D; var st := Zustand.new()
var _horn: AudioStreamPlayer3D; var _licht: OmniLight3D; var _punkt: MeshInstance3D; var _haube: MeshInstance3D; var _t := 0.0; var _hv := 0.0; var _neig := 0.0; var _d := 999.0; var _dop := 1.0; var _d_alt := 0.0; var _gang := 1; var _drehz := 1500.0

func setup(kraftrad: AnimatableBody3D) -> void:
	w = kraftrad; n = (load("res://scripts/bike/bike.gd") as GDScript).new(); n.name = "Moped"; add_child(n); n.set_remote(true); n.collision_layer = 0; n.top_level = true
	var c: Dictionary = Game.stock_config("beta"); c.colors.merge(FARBEN, true); n.setup(c)
	var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): f.aussehen(KLEIDUNG)
	var bild: Variant = n.get("visual"); if bild is Node and (bild as Node).get("mats") is Dictionary and bild.mats.has("lack"): (bild.mats.lack as ShaderMaterial).set_shader_parameter("dekor_an", 0.0)          # weiss statt Renndekor
	# Koffer hinten drauf, daran der Stab mit dem Blaulicht. Alles haengt am Moped und legt sich mit in die Kurve
	_kiste(Vector3(.36, .26, .30), Vector3(0, 1.06, .74), Color(.90, .91, .92), .35); _kiste(Vector3(.366, .07, .306), Vector3(0, 1.05, .74), Color(.03, .16, .46), .4); _kiste(Vector3(.12, .03, .34), Vector3(0, .915, .70), Color(.04, .04, .045), .7)
	for seite: Array in [[Vector3(0, 1.137, .893), 0.0], [Vector3(.184, 1.137, .74), PI * .5], [Vector3(-.184, 1.137, .74), -PI * .5]]:
		var t := Label3D.new(); t.text = "POLIZEI"; t.font_size = 48; t.pixel_size = .00125; t.outline_size = 0; t.modulate = Color(.03, .16, .46); t.position = seite[0]; t.rotation.y = seite[1]; t.visibility_range_end = 45.0; n.add_child(t)
	var stab := MeshInstance3D.new(); var z := CylinderMesh.new(); z.top_radius = .011; z.bottom_radius = .011; z.height = .52; z.radial_segments = 6; stab.mesh = z; stab.material_override = _stoff(Color(.05, .05, .06), .5); stab.position = Vector3(.13, 1.42, .86); n.add_child(stab)
	_haube = MeshInstance3D.new(); var k := CylinderMesh.new(); k.top_radius = .036; k.bottom_radius = .042; k.height = .085; k.radial_segments = 12; _haube.mesh = k; var hm := _stoff(Color(.02, .10, .55), .15); hm.emission_enabled = true; hm.emission = Color(.05, .25, 1.0); hm.emission_energy_multiplier = 0.0; _haube.material_override = hm; _haube.position = Vector3(.13, 1.72, .86); n.add_child(_haube)
	_licht = OmniLight3D.new(); _licht.light_color = BLAU; _licht.omni_range = 24.0; _licht.omni_attenuation = 1.1; _licht.shadow_enabled = false; _licht.visible = false; _licht.position = Vector3(.13, 1.74, .86); n.add_child(_licht)
	_punkt = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1, 1); _punkt.mesh = q; var sm := ShaderMaterial.new(); sm.shader = BLEND; sm.set_shader_parameter("farbe", Vector3(.10, .32, 1.0)); sm.set_shader_parameter("gerichtet", 0.0); _punkt.material_override = sm; _punkt.position = Vector3(.13, 1.74, .86); _punkt.visible = false; _punkt.extra_cull_margin = 2.0; n.add_child(_punkt)
	_horn = Sfx.loop("sirene", self, 0.0, false); _horn.position = Vector3(0, .8, -.6); _horn.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
	_zeige(false)

func _stoff(farbe: Color, rau: float) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = farbe; m.roughness = rau; return m
func _kiste(gross: Vector3, wo: Vector3, farbe: Color, rau: float) -> void: var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = gross; mi.mesh = b; mi.material_override = _stoff(farbe, rau); mi.position = wo; n.add_child(mi)

func _zeige(an: bool) -> void:
	visible = an; if n: n.visible = an; n.process_mode = Node.PROCESS_MODE_INHERIT if an else Node.PROCESS_MODE_DISABLED
	if not an and _horn and _horn.playing: _horn.stop()

func _process(dt: float) -> void:
	if w == null: return
	if w.fern or not w.visible:
		if visible: _zeige(false)
		return
	if not visible: _zeige(true)
	var c := get_viewport().get_camera_3d(); _d = c.global_position.distance_to(w.global_position) if c else 999.0; var v: float = w.v
	# Fahrwerte wie bei einem Mitspieler: das Moped und sein Fahrer lehnen, lenken und klingen von selbst
	_neig = lerpf(_neig, clampf(atan(float(w.aq) / 9.81), -.85, .85), 1.0 - exp(-dt * 7.0)); var h: Vector2 = w.h; var lage := Basis(Vector3.UP, atan2(-h.x, -h.y)) * Basis(Vector3.BACK, -_neig)
	st.transform = Transform3D(lage, w.global_position); st.speed = v; st.velocity = Vector3(h.x, 0, h.y) * v; st.lean = _neig; st.steer = w.lenk; st.throttle = w.gas; st.brake_f = w.bremse; st.brake_light = w.bremse > .1; st.engine_on = true; st.headlight = true; st.contact_f = true; st.contact_r = true; st.load = w.gas
	st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - v * dt / .29, TAU)
	var stufen := [0.0, 5.0, 9.0, 13.5, 18.5, 24.0, 99.0]; while _gang < 6 and v > stufen[_gang]: _gang += 1
	while _gang > 1 and v < stufen[_gang - 1] * .75: _gang -= 1
	_drehz = lerpf(_drehz, lerpf(2600.0, 8800.0, clampf(v / stufen[_gang], 0.0, 1.0)) if v > .5 else 1500.0, 1.0 - exp(-dt * 6.0)); st.gear = _gang if v > .5 else 0; st.rpm = _drehz; st.rpm_max = 10500.0
	n.apply_remote(st); n.set("_net_v", Vector3.ZERO); n.global_transform = st.transform
	# Blaulicht: Doppelblitz
	_t = fposmod(_t + dt, .5); var an: bool = w.sonder and (_t < .06 or _t > .11 and _t < .17); var nacht: float = w.get_meta("nacht", 0.0)
	_licht.visible = an and _d < 150.0; _licht.light_energy = 5.0 * lerpf(.05, 1.0, nacht); _punkt.visible = an; (_haube.material_override as StandardMaterial3D).emission_energy_multiplier = 9.0 if an else 0.0
	if an: (_punkt.material_override as ShaderMaterial).set_shader_parameter("staerke", lerpf(1.6, 3.4, nacht))
	_dop = Sfx.doppler(_dop, _d_alt, _d, dt); _d_alt = _d; _hv = move_toward(_hv, 1.0 if bool(w.get_meta("ton", false)) else 0.0, dt * 5.0); var horn := _hv > .01 and _d < 600.0
	if _horn.playing != horn: _horn.play(randf() * 2.0) if horn else _horn.stop()
	_horn.volume_db = 2.0 + linear_to_db(maxf(_hv, .001)); _horn.pitch_scale = 1.06 * _dop
