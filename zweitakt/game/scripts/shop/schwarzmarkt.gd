extends Node3D
## DER PLATZ hinter dem Drive-in: Transporter, Klapptisch, Decke mit Teilen, Kisten, Licht. Nur das, was da steht; Najib selbst ist life/freund_najib.gd, die Ware shop/markt_waren.gd.
##   laden(world)          Dateien im Hintergrund holen · takt(dt) baut in Haeppchen auf, true = steht · weg() raeumt alles ab (nichts bleibt in landmarks.gd haengen)
##   welt(p) -> Vector2    Punkt im Rahmen des Platzes (x laengs vom Schuppen weg ist negativ, y zur Wiese) -> Welt · blick(d) -> gier (Radiant) fuer eine Richtung im selben Rahmen
##   punkte                kauf (hier steht der Kunde) · tisch (Mitte der Platte) · hinten (Laderaum)
## Modell: assets/models/wahrzeichen/schwarzmarkt.* (blender/wz_markt.py). Der weisse Schuppen daneben gehoert der Spaetschicht: Tor, Auffahrt und Licht dort bleiben, wie sie sind.
const MITTE := Vector2(517.84, -1228.15)
const EX := Vector2(.6194, .785); const EY := Vector2(.785, -.6194)
const ORT := Vector2(512.5, -1232.1)
const FLAECHE := [Vector2(-10.6, -1.10), 1.75, 5.1]      ## Mitte, halbe Breite, halbe Laenge: hier waechst kein Halm
const Kat := preload("res://scripts/life/auto_katalog.gd")
const NAME := "schwarzmarkt"
var steht := false; var punkte := {}
var _w: Node; var _lm: Node; var _dir := ""; var _s := -1; var _D := {}; var modell: Node3D; var wagen: Node3D; var _licht: Array = []; var _musik: AudioStreamPlayer3D; var _an := 1.0

static func welt(p: Vector2) -> Vector2: return MITTE + EX * p.x + EY * p.y
static func welt3(p: Vector2, h: float) -> Vector3: var q := welt(p); return Vector3(q.x, h, q.y)
static func blick(d: Vector2) -> float: var q := EX * d.x + EY * d.y; return atan2(-q.x, -q.y)

func _init() -> void: name = "Schwarzmarkt"; top_level = true
func laden(world: Node) -> void:
	_w = world; _lm = world.sys.get("landmarks") if world and world.get("sys") is Dictionary else null; if _lm == null: return
	_dir = _lm.DIR + NAME; if not ResourceLoader.exists(_dir + ".glb"): return
	_D = JSON.parse_string(FileAccess.get_file_as_string(_dir + ".daten.txt")); ResourceLoader.load_threaded_request(_dir + ".glb"); var t := _wagen_datei(); if t != "": ResourceLoader.load_threaded_request(t)
	_s = 0
static func _wagen_datei() -> String: var p := Kat.ORT + "transporter_offen.glb"; return p if ResourceLoader.exists(p) and not Kat.info("transporter").is_empty() else ""
static func _da(p: String) -> bool: return p == "" or ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS
## Ein Schritt je Bild, damit beim Vorbeifahren nichts ruckelt
func takt(dt: float) -> bool:
	match _s:
		0: if _da(_dir + ".glb") and _da(_wagen_datei()): _s = 1
		1: _modell(); _s = 2
		2: _lm._kollision(modell, _D, NAME); _s = 3
		3: _wagen(); _s = 4
		4: _lampen(); _kahl(true); _s = 5; steht = true
		5: _flackern(dt)
	return steht
func _modell() -> void:
	var sc: PackedScene = ResourceLoader.load_threaded_get(_dir + ".glb"); modell = sc.instantiate(); modell.name = "Platz"; modell.position = Vector3(_D.o[0], _D.o[1], _D.o[2]); add_child(modell)
	for mi: MeshInstance3D in modell.find_children("*", "MeshInstance3D", true, false):
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.visibility_range_end = 130.0
		for i in mi.mesh.get_surface_count(): mi.set_surface_override_material(i, _lm.mats.get(mi.mesh.surface_get_material(i).resource_name, _lm.mats.flaeche))
	var h: float = _D.spots.sm_platz.y; punkte = {kauf = welt3(Vector2(-7.05, -1.72), h), tisch = welt3(Vector2(-5.74, -.18), h + .735), hinten = modell.position + _v3(_D.transporter.p) + Vector3.UP * 1.2, boden = h}
func _wagen() -> void:
	var f := _wagen_datei(); if f == "": return
	Kat._info["transporter_offen"] = Kat.info("transporter"); wagen = (load("res://scripts/life/fahrzeug.gd") as GDScript).new(); add_child(wagen); wagen.setup("transporter_offen", 1, 57, .62, false, true)
	var q: Dictionary = _D.transporter; wagen.global_transform = Transform3D(Basis(_v3(q.x), _v3(q.y), _v3(q.z)).orthonormalized(), modell.global_position + _v3(q.p))
	for g: GeometryInstance3D in wagen.find_children("*", "GeometryInstance3D", true, false): g.visibility_range_end = 260.0
static func _v3(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
## Arbeitslampe auf dem Tisch, Licht im Laderaum und eine zweite Lampe hinten am Wagen: Man soll sehen, was da liegt, und wer da steht
func _lampen() -> void:
	for q: Dictionary in _D.lichter: _lampe(modell.position + _v3(q.p), Color(q.c[0], q.c[1], q.c[2]).linear_to_srgb(), float(q.r) * (1.35 if q.n == "akku" else 1.5), float(q.e) * (1.5 if q.n == "akku" else 4.2), bool(q.s))
	_arbeitslicht()
	if ResourceLoader.exists("res://assets/audio/musik/hardtek.ogg"): _musik = AudioStreamPlayer3D.new(); _musik.stream = load("res://assets/audio/musik/hardtek.ogg"); _musik.bus = "Umgebung"; _musik.volume_db = -27.0; _musik.unit_size = 1.6; _musik.max_distance = 24.0; add_child(_musik); _musik.global_position = punkte.hinten
func _lampe(o: Vector3, f: Color, r: float, e: float, schatten := false) -> void:
	var l := OmniLight3D.new(); l.light_color = f; l.omni_range = r; l.omni_attenuation = 1.25; l.light_energy = e; l.light_specular = .5; l.shadow_enabled = schatten and str(Game.settings.get("preset", "hoch")) != "niedrig"; l.distance_fade_enabled = true; l.distance_fade_begin = 90.0; l.distance_fade_length = 30.0; l.distance_fade_shadow = 30.0; l.shadow_bias = .03; l.shadow_normal_bias = .6; add_child(l); l.global_position = o; _licht.append([l, e])
## LED-Leiste hinten unter dem Dach vom Transporter: scheint nach vorn auf Najib, den Klapptisch und die Auslage
func _arbeitslicht() -> void:
	if not is_instance_valid(wagen): return
	var o := wagen.global_transform * Vector3(0, 2.22, 2.84); var z := welt3(Vector2(-6.55, -.80), float(punkte.boden) + .80); var k := Node3D.new(); add_child(k); k.global_transform = Transform3D(Basis.IDENTITY, o).looking_at(z, Vector3.UP)
	var l := SpotLight3D.new(); l.light_color = Color(1.0, .90, .76); l.spot_range = 9.0; l.spot_angle = 40.0; l.spot_angle_attenuation = .7; l.spot_attenuation = 1.0; l.light_energy = 6.0; l.light_specular = .5; l.light_size = .06; l.shadow_enabled = str(Game.settings.get("preset", "hoch")) != "niedrig"; l.shadow_bias = .03; l.shadow_normal_bias = .7
	l.distance_fade_enabled = true; l.distance_fade_begin = 90.0; l.distance_fade_length = 30.0; l.distance_fade_shadow = 30.0; k.add_child(l); l.position.z = -.04; _licht.append([l, 6.0])
	for i in 2:                                                                 # Gehaeuse und leuchtende Scheibe
		var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(.34, .055, .035) if i == 0 else Vector3(.31, .036, .006); m.mesh = b; var s := StandardMaterial3D.new(); s.roughness = .5; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.visibility_range_end = 90.0
		if i == 0: s.albedo_color = Color(.05, .05, .055)
		else: s.albedo_color = Color.BLACK; s.emission_enabled = true; s.emission = Color(1.0, .92, .80); s.emission_energy_multiplier = 5.0; m.position.z = -.019
		m.material_override = s; k.add_child(m)
## Die Akkulampe zittert ganz leicht, sonst wirkt das Licht wie gemalt
func _flackern(dt: float) -> void:
	_an = lerpf(_an, 1.0 if randf() > .012 else .82, 1.0 - exp(-dt * 14.0)); for q: Array in _licht: (q[0] as Light3D).light_energy = float(q[1]) * _an
	if _musik == null: return
	var i: Node3D = Game.ich(); var nah: bool = is_instance_valid(i) and i.global_position.distance_to(_musik.global_position) < 26.0
	if nah and not _musik.playing: _musik.play(randf() * 20.0)
	elif not nah and _musik.playing: _musik.stop()
func _kahl(an: bool) -> void:
	var n: Node = _w.sys.get("nature") if is_instance_valid(_w) and _w.get("sys") is Dictionary else null; if not is_instance_valid(n) or not n.get("_flur_mats") is Array: return
	var m := welt(FLAECHE[0]); for q: ShaderMaterial in n._flur_mats: q.set_shader_parameter("kahl", Vector4(m.x, m.y, FLAECHE[1], FLAECHE[2] if an else 0.0)); q.set_shader_parameter("kahl_r", EX)
func weg() -> void:
	if _s >= 5: _kahl(false)
	for c in get_children(): c.queue_free()
	modell = null; wagen = null; _musik = null; _licht.clear(); punkte = {}; steht = false; _s = -1
