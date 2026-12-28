extends Node3D
## 3D-BUEHNE hinter Werkstatt und Haendler: ein Moped gross im Raum, Kamera faehrt von Bauteil zu Bauteil.
##   auf(eltern, raum := "studio")   baut die Buehne auf: "spaet" = Spaetschicht-Keller (shop/spaetschicht.gd), "laden" = Verkaufshalle (shop/showroom.gd), wenn gebaut; sonst das eigene Studio unter der Karte
##   uebersicht()                    Ueberblick (nur Verkaufshalle, sonst Blick "ganz")
##   moped(id, cfg)                  Moped zeigen bzw. umbauen (Game.config()-Form)      farben(c)   nur Farben (schnell, fuer Vorschau)
##   blick(slot|name)                Kamera: Slot aus dem Katalog oder ganz, vorn, hinten, links, rechts, motor ...
##   versatz                         Moped im Bild verschieben (Platz fuer Tafeln)      weite = Abstand beim ganzen Moped (1 = nah)
##   einbau(slots, wer)              kurzer Einbau (0,8 s): Kamera hin, Schrauber, Teile fliegen ein, Funken; einbau_laeuft(), einbau_ende() = abkuerzen; einflug(slot) = einbau([slot]); funken(slot)
##   arbeite(slot, wer, sek)         Mitarbeiter schraubt sichtbar (nur in der Spaetschicht)
##   zu()                            raeumt auf und gibt die alte Kamera zurueck
const Schau := preload("res://scripts/camera/mopedschau.gd")
const BV := preload("res://scripts/bike/bike_visual.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const Stil := preload("res://scripts/ui/stil.gd")
const PH := "res://assets/textures/ph/%s/%s.jpg"
var schau: Node3D; var visual: Node3D; var _weg: Node3D = null; var spaet: Node = null; var laden: Node = null; var kam: Camera3D; var film: Camera3D = null; var versatz := Vector2.ZERO: set = _vs; var weite := 1.0
var _alt_kamera: Camera3D = null; var _alt_spiel: Variant = null; var _halter: Node3D; var _id := ""; var _modus := -1; var _teller := 0.0; var _blende := 0.0; var _flug: Tween; var _baut := false; var _offen := false
var _kz := Transform3D(); var _kda := false
static var _himmel: Sky = null; static var _mat := {}

static func finde(n: String) -> Node:
	var t := Engine.get_main_loop() as SceneTree; var w: Node = Game.world if Game.world is Node and is_instance_valid(Game.world) else null
	if w and w.get("sys") is Dictionary and is_instance_valid(w.sys.get(n)): return w.sys[n]
	return t.root.find_child(n, true, false) if w else null

func auf(eltern: Node, raum := "studio") -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; eltern.add_child(self); _offen = true
	var vp := get_viewport(); _alt_kamera = vp.get_camera_3d(); _alt_spiel = Game.camera; _halter = Node3D.new(); add_child(_halter)
	if raum == "spaet": spaet = finde("spaetschicht"); if spaet and not (spaet.has_method("platz") and spaet.has_method("open")): spaet = null
	if raum == "laden": laden = finde("showroom"); if laden and not (laden.has_method("camera_for") and laden.has_method("open") and not (laden.plaetze as Array).is_empty()): laden = null
	if laden:
		_modus = laden.process_mode; laden.process_mode = Node.PROCESS_MODE_ALWAYS; laden.open(); kam = Camera3D.new(); kam.top_level = true; kam.near = .05; kam.far = 4000.0; kam.fov = laden.SICHT; add_child(kam); uebersicht(); kam.global_transform = _kz; kam.make_current(); Game.camera = kam; return
	if spaet:
		_modus = spaet.process_mode; spaet.process_mode = Node.PROCESS_MODE_ALWAYS
		_kommt = _hinten() and spaet.has_method("geladen") and not spaet.geladen(); if _kommt: spaet.ui_auf = true; _dunkel()          # der Keller laedt dann selbst, ein Haeppchen je Bild
		else: spaet.open()
		global_position = Vector3.ZERO; _halter.global_transform = spaet.platz(); if spaet.has_method("drin") and spaet.drin() and is_instance_valid(Game.player) and Game.player is Node3D and Game.player.visible: _weg = Game.player; _weg.visible = false   # das echte Moped steht auf derselben Buehne
	else:
		var p := Vector3(15, 0, 975); if is_instance_valid(Game.player) and Game.player is Node3D and (Game.player as Node3D).is_inside_tree(): p = Game.player.global_position
		global_position = Vector3(p.x, minf(-46.0, Geo.height(p.x, p.z) - 45.0), p.z); _studio()
	schau = Schau.new(); add_child(schau); schau.drehen = 1.1; schau.versatz = versatz
	if spaet == null: schau.cam.far = 45.0; schau.cam.environment = _umgebung(); schau.cam.compositor = Compositor.new(); var a := CameraAttributesPractical.new(); a.dof_blur_far_enabled = str(Game.settings.get("preset", "hoch")) != "niedrig"; a.dof_blur_far_distance = 5.0; a.dof_blur_far_transition = 7.0; a.dof_blur_amount = .05; schau.cam.attributes = a
func _vs(v: Vector2) -> void: versatz = v; if schau: schau.versatz = v
func uebersicht() -> void:
	if laden: _id = ""; _kz = laden.camera_total()
	else: blick("ganz")
func moped(id: String, cfg: Dictionary) -> void:
	if laden: _id = id; laden.show_bike(id, cfg); _kz = laden.camera_for(id); return
	_soll = []; var pf := _datei(id); var da := _vorrat.has(pf) or ResourceLoader.has_cached(pf) or not _hinten()
	if not da or _kommt:                                 # Modell erst im Hintergrund lesen (sonst steht das Bild gut 0,1 s), solange bleibt stehen, was da ist
		_soll = [id, cfg.duplicate(), pf]; if not da and _holt.get(pf) == null: _holt[pf] = ResourceLoader.load_threaded_request(pf) == OK
		if visual == null: _dunkel()
		return
	_merke(pf)
	var neu := id != _id; if visual == null or Fahrzeug.sicht_auto(visual) != Fahrzeug.auto(id):          # Moped und Auto haben verschiedene Modellskripte
		visual = Fahrzeug.sicht(id, visual); visual.name = "Schaustueck"; schau.ziel = null; if visual.get_parent() == null: _halter.add_child(visual)
	var bild := _bild(id, cfg); if not neu and bild == _gezeigt: return                  # sieht genauso aus (Kolben, Getriebe, dasselbe Teil nach der Vorschau): nichts neu bauen
	_id = id; visual.setup(id, cfg); _gezeigt = _bild(id, cfg); visual.parken(true); visual.licht(false)
	if schau.ziel == null: schau._versatz = versatz; schau._za = (6.4 if Fahrzeug.auto(id) else 3.9) * weite; schau.zeige(visual)
	_hell()
	if neu: blick("ganz")
## Alles, was man am Moped sieht, als eine Zahl
var _gezeigt := 0
func _bild(id: String, cfg: Dictionary) -> int:
	var l := [id, cfg.get("colors"), cfg.get("design"), cfg.get("kennzeichen"), cfg.get("startnummer"), cfg.get("pflege")]; var p: Dictionary = cfg.get("parts", {}); for s: String in p: l.append(visual._variante(s, p[s]) if visual.bike == id else p[s])
	return hash(l)
## Die letzten drei Modelle bleiben im Speicher: beim naechsten Oeffnen stehen sie sofort da
static var _vorrat := {}; static var _holt := {}; static var hinten := false; var _soll := []; var _kommt := false; var _vor: ColorRect          # hinten: auch ohne Bild im Hintergrund lesen (Pruefung) · _kommt: Keller wird noch geladen
static func _hinten() -> bool: return hinten or DisplayServer.get_name() != "headless"
## Dunkle Flaeche hinter den Tafeln, bis Raum und Moped stehen
func _dunkel() -> void:
	if _vor or not get_parent() is Control: return
	_vor = ColorRect.new(); _vor.color = Color(.022, .024, .028); _vor.set_anchors_preset(Control.PRESET_FULL_RECT); _vor.mouse_filter = Control.MOUSE_FILTER_IGNORE; get_parent().add_child(_vor); get_parent().move_child(_vor, 0)
func _hell() -> void:
	if _vor == null: return
	var v := _vor; _vor = null; var t := v.create_tween(); t.tween_interval(.05); t.tween_property(v, "modulate:a", 0.0, .2); t.tween_callback(v.queue_free)
static func _datei(id: String) -> String: var p := Fahrzeug.datei(id); return p if p != "" else BV.ORT + "s51.glb"
static func _merke(pf: String) -> void:
	var r: Resource = _vorrat.get(pf); if r == null: r = load(pf)
	_vorrat.erase(pf); _vorrat[pf] = r; while _vorrat.size() > 3: _vorrat.erase(_vorrat.keys()[0])
func _geholt() -> void:
	var pf: String = _soll[2]
	if _holt.has(pf):
		var st := ResourceLoader.load_threaded_get_status(pf) if _holt[pf] else ResourceLoader.THREAD_LOAD_INVALID_RESOURCE; if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
		_holt.erase(pf); _vorrat[pf] = ResourceLoader.load_threaded_get(pf) if st == ResourceLoader.THREAD_LOAD_LOADED else load(pf); return          # aufgebaut wird im naechsten Bild
	if not _kommt: var s := _soll; moped(s[0], s[1])
## Sind Modell und Bilder dieses Teils schon im Speicher? Wenn nicht, holt sie ein Nebenfaden. true = jetzt umbauen, es ruckelt nicht (frueher bis 390 ms, weil im Hauptfaden geladen wurde)
static var _teile_da := {}
func bereit(id: String, slot: String, teil: String) -> bool:
	if Fahrzeug.auto(id): return load("res://scripts/bike/vierrad_teile.gd").holen(not _hinten())          # alle Teile vom Auto liegen in einer Datei
	var gut := true; var wie := str(Game.part(teil).get("groesse_von", teil))
	for n: String in BV.Zub.braucht(visual, id, slot, wie):
		if not _hinten(): BV.Zub._szene(n)
		elif not BV.Zub.da(n): gut = false
	for p: String in _dateien(id, slot, teil):
		if _teile_da.has(p): continue
		if not _hinten(): _teile_da[p] = load(p); continue
		match ResourceLoader.load_threaded_get_status(p):
			ResourceLoader.THREAD_LOAD_LOADED: _teile_da[p] = ResourceLoader.load_threaded_get(p)
			ResourceLoader.THREAD_LOAD_IN_PROGRESS: gut = false
			ResourceLoader.THREAD_LOAD_FAILED: _teile_da[p] = null
			_: gut = false; if ResourceLoader.load_threaded_request(p) != OK: _teile_da[p] = null
	return gut
## Dieser Platz ist jetzt offen (Liste in der Werkstatt oder im Laden): seine Teile schon einmal holen, dann ist auch der erste Klick sofort da
var _platz := ""
func vorladen(id: String, slot: String) -> void:
	if _platz == id + "/" + slot: return
	_platz = id + "/" + slot; if Fahrzeug.auto(id): bereit(id, slot, ""); return
	if _hinten(): BV.Zub.vorladen(visual, id, slot)
## Teile an den eigenen Mopeds: die braucht gleich das Moped draussen
static func _eigene() -> Array[String]:
	var o: Array[String] = []; var l: Dictionary = Game.state.get("bikes", {})
	for m: String in l:
		var p: Dictionary = (l[m] as Dictionary).get("parts", {}); for s: String in p: var e: Dictionary = BV.Zub.eintrag(m, s, str(p[s])); if e.has("netz"): o.append(BV.Zub.netz(m, e))
	return o
static func _dateien(id: String, slot: String, teil: String) -> Array:
	var o := []
	if slot == "design": var v := str(Game.part(teil).get("visual", "")); for p: String in [BV.ORT + "tex/design_%s_%s.png" % [id, v], BV.ORT + "tex/design_%s.png" % v]: if ResourceLoader.exists(p): o.append(p); break
	return o.filter(func(p: String) -> bool: return ResourceLoader.exists(p))
func farben(c: Dictionary) -> void:
	if not _soll.is_empty(): (_soll[1] as Dictionary).colors = c; return
	if laden: if _id != "": laden.show_bike(_id, {bike = _id, parts = Game.stock_config(_id).parts, colors = c})
	if visual: visual.farben(c); _gezeigt = 0
func blick(n: String) -> void:
	if schau == null or schau.ziel == null: return
	schau.blick(n); schau._za = clampf(schau._za * 1.22 * weite * weite, .9, 5.6 if Fahrzeug.auto(_id) else 4.0) if n != "ganz" else schau._za * weite     # zwischen den Tafeln ist nur die Mitte frei
func eingabe(an: bool) -> void: if schau: schau.eingabe = an
func _process(dt: float) -> void:
	if not _offen: return
	BV.Zub.takt()
	if _kommt:
		var bis := Time.get_ticks_msec() + 7; while Time.get_ticks_msec() < bis and is_instance_valid(spaet) and not spaet.geladen(): spaet._raum_laden(); if spaet._raum == null: break
		if not is_instance_valid(spaet) or spaet.geladen(): _kommt = false; if is_instance_valid(spaet): spaet.open(); _halter.global_transform = spaet.platz()
	elif not _soll.is_empty(): _geholt()
	if _offen and is_instance_valid(film) and film.is_inside_tree():          # Schrauben wie im Film (schraub_szene.gd) fuehrt die Kamera selbst
		if spaet: _halter.global_transform = spaet.platz()
		if not film.current: film.make_current()
		Game.camera = film; return
	if _offen and laden and kam:
		if not kam.current: kam.make_current()
		Game.camera = kam; var k := 1.0 - exp(-minf(dt / maxf(Engine.time_scale, .05), .1) * 3.2); kam.global_transform = Transform3D(Basis(kam.global_basis.get_rotation_quaternion().slerp(_kz.basis.get_rotation_quaternion(), k)), kam.global_position.lerp(_kz.origin, k)); var d := 2.0 * tan(deg_to_rad(kam.fov) * .5) * 4.0; kam.h_offset = lerpf(kam.h_offset, -versatz.x * d * .8, k); return
	if not _offen or schau == null or schau.ziel == null: return
	if spaet: _halter.global_transform = spaet.platz()
	if not schau.cam.current: schau.cam.make_current()                # die Menue-Fahrt will die Kamera zurueckholen
	Game.camera = schau.cam
func arbeite(slot: String, wer: String, sek: float) -> void: if spaet and spaet.has_method("arbeite"): spaet.arbeite(slot, wer, sek)

func zu() -> void:
	if not _offen: return
	_offen = false; _kommt = false; _soll = []; if is_instance_valid(_vor): _vor.queue_free()
	if schau: schau.zeige(null); schau.cam.current = false
	if laden and is_instance_valid(laden): kam.current = false; laden.close(); laden.process_mode = _modus as Node.ProcessMode
	if is_instance_valid(_weg): _weg.visible = true
	if spaet and is_instance_valid(spaet): spaet.close(); spaet.process_mode = _modus as Node.ProcessMode
	if is_instance_valid(_alt_kamera): _alt_kamera.make_current()
	if is_instance_valid(_alt_spiel) and _alt_spiel is Camera3D: Game.camera = _alt_spiel
	elif is_instance_valid(_alt_kamera): Game.camera = _alt_kamera
	BV.Zub.freigeben(_eigene()); _teile_da.clear()
	visible = false; queue_free()
func _exit_tree() -> void: if _offen: zu()

# ------------------------------------------------------------------ Teil fliegt ein
func _teile(slot: String) -> Array[Node3D]:
	var o: Array[Node3D] = []; if visual == null: return o
	var v := str(visual.varianten.get(slot, "")); if v == "": return o
	for k: String in visual.kn: if (k == slot + "__" + v or k.begins_with(slot + "__" + v + "__")) and is_instance_valid(visual.kn[k]) and visual.kn[k].visible: o.append(visual.kn[k])
	return o
func ort(slot: String) -> Vector3:
	if visual == null: return global_position
	var f: Dictionary = visual.fokus(slot) if visual.has_method("fokus") else {}; if f.has("pos"): return visual.global_transform * (f.pos as Vector3) if (f.pos as Vector3).length() < 5.0 else f.pos
	return visual.global_transform * Vector3(0, .5, 0)
func einflug(slot: String) -> void: einbau([slot])
## Kurzer Einbau (hoechstens EINBAU Sekunden): Kamera schwenkt hin, Schrauber laeuft, die Teile fliegen an ihren Platz, Funken. Rein zum Anschauen, das Teil ist da schon dran.
const EINBAU := .78
func einbau(slots: Array, wer := "") -> void:
	einbau_ende(); if slots.is_empty(): return
	var s0: String = slots[0]; blick(s0); if wer != "": arbeite(s0, wer, 1.6)
	var l: Array[Node3D] = []; for s: String in slots: if l.size() < 9: l.append_array(_teile(s))
	Stil.ton("schlagschrauber" if slots.size() > 1 else "ratsche"); _baut = true
	if Stil.ruhig or not is_inside_tree(): l.clear()
	l = l.slice(0, 9); var stufe := minf(.05, .28 / maxf(l.size(), 1)); _flug = create_tween().set_parallel(); var i := 0
	for n in l:
		var ziel: Transform3D = n.transform; var seite := visual.global_transform.basis.x * (.55 if schau.cam.global_position.x > global_position.x else -.55) + Vector3(0, .28, 0); var pb: Basis = (n.get_parent() as Node3D).global_transform.basis.inverse()
		n.position = ziel.origin + pb * seite; _flug.tween_property(n, "position", ziel.origin, .40).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN).set_delay(i * stufe); i += 1
	_flug.tween_interval(.40 + stufe * maxi(i - 1, 0)); _flug.chain().tween_callback(func() -> void: Stil.ton("teil_einbau"); funken(s0)); _flug.chain().tween_interval(.08); _flug.chain().tween_callback(func() -> void: _baut = false)
func einbau_laeuft() -> bool: return _baut and _flug != null and _flug.is_valid()
## Abkuerzen: alles sitzt sofort
func einbau_ende() -> void:
	if _flug and _flug.is_valid(): _flug.custom_step(9.0); _flug.kill()
	_baut = false
func funken(slot: String) -> void:
	var p := GPUParticles3D.new(); p.amount = 46; p.lifetime = .55; p.one_shot = true; p.explosiveness = .96; p.local_coords = false; var m := ParticleProcessMaterial.new(); m.direction = Vector3(0, .6, 0); m.spread = 80.0; m.initial_velocity_min = 1.2; m.initial_velocity_max = 4.2; m.gravity = Vector3(0, -8.5, 0); m.scale_min = .5; m.scale_max = 1.3; m.particle_flag_align_y = true
	var g := Gradient.new(); g.colors = PackedColorArray([Color(1, .93, .72), Color(1, .55, .12), Color(.6, .12, .02, 0)]); g.offsets = PackedFloat32Array([0, .5, 1]); var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt; p.process_material = m
	var q := BoxMesh.new(); q.size = Vector3(.0028, .036, .0028); var s := StandardMaterial3D.new(); s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; s.vertex_color_use_as_albedo = true; s.albedo_color = Color(5, 5, 5); s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; q.material = s; p.draw_pass_1 = q
	add_child(p); p.global_position = ort(slot); p.emitting = true; p.finished.connect(p.queue_free)
	var l := OmniLight3D.new(); l.light_color = Color(1, .7, .35); l.light_energy = 2.2; l.omni_range = 1.6; add_child(l); l.global_position = p.global_position + Vector3(0, .1, 0); var t := l.create_tween(); t.tween_property(l, "light_energy", 0.0, .28); t.tween_callback(l.queue_free)

# ------------------------------------------------------------------ Eigenes Studio (0.2.2: ruhig und dunkel, ohne orange Lichtbaender, damit nur das Moped leuchtet): dunkle Halle, Betonboden
static func _textur(n: String, scala: float, farbe := Color.WHITE, rau := 1.0, tri := true) -> StandardMaterial3D:
	var k := "%s/%s/%s" % [n, scala, farbe]; if _mat.has(k): return _mat[k]
	var m := StandardMaterial3D.new(); m.albedo_color = farbe; m.roughness = rau; m.uv1_triplanar = tri; m.uv1_world_triplanar = false; m.uv1_scale = Vector3.ONE * scala; m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(PH % [n, "diff"]): m.albedo_texture = load(PH % [n, "diff"]); m.normal_enabled = true; m.normal_texture = load(PH % [n, "nor_gl"]); m.normal_scale = .8; m.roughness_texture = load(PH % [n, "arm"]); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN; m.ao_enabled = true; m.ao_texture = m.roughness_texture; m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_mat[k] = m; return m
func _kiste(g: Vector3, p: Vector3, m: Material, schatten := true) -> MeshInstance3D:
	var b := BoxMesh.new(); b.size = g; b.material = m; var i := MeshInstance3D.new(); i.mesh = b; i.position = p; i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schatten else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(i); return i
func _studio() -> void:
	var beton := _textur("concrete_slab_wall", .22, Color(.115, .118, .112), .95); var boden := _textur("concrete_wall_008", .30, Color(.13, .134, .13), .62); var stahl := StandardMaterial3D.new(); stahl.albedo_color = Color("#1a1d22"); stahl.metallic = .85; stahl.roughness = .38
	var gummi := StandardMaterial3D.new(); gummi.albedo_color = Color("#15171a"); gummi.roughness = .88
	_kiste(Vector3(16, .2, 16), Vector3(0, -.171, 0), boden, false); _kiste(Vector3(16, 6, .3), Vector3(0, 2.6, -7.2), beton, false); _kiste(Vector3(16, 6, .3), Vector3(0, 2.6, 7.2), beton, false); _kiste(Vector3(.3, 6, 16), Vector3(-7.2, 2.6, 0), beton, false); _kiste(Vector3(.3, 6, 16), Vector3(7.2, 2.6, 0), beton, false)
	_kiste(Vector3(16, .2, 16), Vector3(0, 5.0, 0), gummi, false)
	# flache Hebebuehne mit Riffelgummi, darunter ein schmaler Rand
	var z := CylinderMesh.new(); z.top_radius = 1.52; z.bottom_radius = 1.56; z.height = .07; z.radial_segments = 96; z.material = stahl; var zi := MeshInstance3D.new(); zi.mesh = z; zi.position.y = -.037; add_child(zi)
	var r := CylinderMesh.new(); r.top_radius = 1.42; r.bottom_radius = 1.42; r.height = .006; r.radial_segments = 96; r.material = gummi; var ri := MeshInstance3D.new(); ri.mesh = r; ri.position.y = -.003; add_child(ri)
	var saum := StandardMaterial3D.new(); saum.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; saum.albedo_color = Color("#3a3a33"); var t := TorusMesh.new(); t.inner_radius = 1.545; t.outer_radius = 1.562; t.rings = 96; t.ring_segments = 8; t.material = saum; var ti := MeshInstance3D.new(); ti.mesh = t; ti.position.y = -.066; ti.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(ti)
	var hell := StandardMaterial3D.new(); hell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; hell.albedo_color = Color(1.0, .97, .92) * 1.7
	for x: float in [-2.6, 0.0, 2.6]: _kiste(Vector3(.14, .05, 5.6), Vector3(x, 4.55, 0), hell, false); _kiste(Vector3(.26, .10, 5.8), Vector3(x, 4.62, 0), stahl, false)
	# Hauptlicht mit weichem Schatten, Kantenlicht kalt, Aufhellung, je Wand ein Streiflicht
	for l: Array in [[Vector3(2.4, 4.2, -2.6), Vector3(0, .4, 0), Color(1, .955, .89), 11.0, 46.0, true, .34], [Vector3(-3.0, 3.6, 2.8), Vector3(0, .5, 0), Color(.72, .84, 1), 7.0, 44.0, true, .22], [Vector3(-3.4, 1.7, -2.6), Vector3(0, .45, 0), Color(.86, .92, 1), 3.2, 56.0, false, .5], [Vector3(2.9, 1.5, 3.2), Vector3(0, .5, 0), Color(1, .94, .86), 3.2, 56.0, false, .5]]:
		var s := SpotLight3D.new(); s.light_color = l[2]; s.light_energy = l[3]; s.spot_angle = l[4]; s.spot_range = 11.0; s.spot_attenuation = 1.3; s.spot_angle_attenuation = .8; s.shadow_enabled = l[5]; s.light_size = l[6]; s.shadow_bias = .02; s.shadow_normal_bias = .8; add_child(s); s.look_at_from_position(global_position + l[0], global_position + l[1])
	for w: Vector3 in [Vector3(-6.4, .3, -3), Vector3(-6.4, .3, 3), Vector3(6.4, .3, -3), Vector3(6.4, .3, 3), Vector3(-3, .3, -6.4), Vector3(3, .3, -6.4), Vector3(-3, .3, 6.4), Vector3(3, .3, 6.4)]: var o := OmniLight3D.new(); o.light_color = Color(.93, .95, 1); o.light_energy = .30; o.omni_range = 5.0; o.position = w; add_child(o)
	if str(Game.settings.get("preset", "hoch")) != "niedrig": var so := ReflectionProbe.new(); so.size = Vector3(14.8, 5.2, 14.8); so.position.y = 2.3; so.origin_offset = Vector3(0, -1.2, 0); so.box_projection = true; so.interior = true; so.ambient_mode = ReflectionProbe.AMBIENT_DISABLED; so.update_mode = ReflectionProbe.UPDATE_ONCE; so.intensity = .55; so.max_distance = 30.0; add_child(so)
## Lichtzelt als Spiegelbild: Chrom braucht helle Flaechen, sonst bleibt es schwarz
## Was beim ersten Oeffnen am laengsten dauert, in Haeppchen: main.gd ruft das hinter dem Ladeschirm auf
static func vorrat() -> Array[Callable]:
	return [_spiegel, _textur.bind("concrete_slab_wall", .22, Color(.115, .118, .112), .95), _textur.bind("concrete_wall_008", .30, Color(.13, .134, .13), .62)]
static func _spiegel() -> Sky:
	if _himmel: return _himmel
	var w := 256; var h := 128; var i := Image.create(w, h, false, Image.FORMAT_RGBF)
	for y in h:
		var hoch := 1.0 - 2.0 * (y + .5) / h; var g := Color(.040, .044, .052).lerp(Color(.012, .012, .014), clampf(-hoch * 3.0, 0, 1))
		for x in w:
			var u := (x + .5) / w; var c := g; if hoch > .60 and hoch < .93: var s := absf(fposmod(u * 6.0, 1.0) - .5); c += Color(1.0, .97, .92) * 1.7 * smoothstep(.5, .36, s) * smoothstep(.60, .66, hoch) * smoothstep(.93, .87, hoch)
			var a := absf(fposmod(u - .12, .5) - .25); if hoch > .05 and hoch < .42: c += Color(.80, .88, 1.0) * .60 * smoothstep(.075, .045, a) * smoothstep(.05, .10, hoch) * smoothstep(.42, .36, hoch)
			if absf(hoch - .02) < .012: c += Color(.90, .93, 1.0) * .45
			i.set_pixel(x, y, c)
	i.generate_mipmaps(); var p := PanoramaSkyMaterial.new(); p.panorama = ImageTexture.create_from_image(i); _himmel = Sky.new(); _himmel.sky_material = p; _himmel.radiance_size = Sky.RADIANCE_SIZE_256; return _himmel
func _umgebung() -> Environment:
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color("#07080a"); e.sky = _spiegel(); e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 1.6; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.3
	var fein := not str(Game.settings.get("preset", "hoch")) in ["niedrig", "mittel"]; e.ssao_enabled = fein; e.ssao_radius = .35; e.ssao_intensity = 1.6; e.ssr_enabled = fein; e.ssr_max_steps = 40; e.ssr_fade_in = .2; e.ssr_fade_out = 1.4; e.glow_enabled = true; e.glow_intensity = .14; e.glow_bloom = .0; e.glow_hdr_threshold = 2.0; e.adjustment_enabled = true; e.adjustment_contrast = 1.04; e.adjustment_saturation = 1.04; return e
