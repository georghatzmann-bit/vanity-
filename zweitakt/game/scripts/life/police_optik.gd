extends Node3D
## Alles, was man vom Streifenwagen sieht und hoert: Karosserie, Raeder, Leuchten, Blaulicht mit Schein auf den Haeusern, Martinshorn, Motor, zwei Beamte, Kelle.
## Haengt unter dem Wagen (police_wagen.gd, Ursprung = Mitte zwischen den Achsen am Boden, Blick -Z). Regie ruft:
##   setup(wagen) · aussteigen(moped) · am_moped() -> bool · zeigen() · einsteigen() · im_wagen() -> bool · sofort_rein()
## Kontrollstelle (police_stelle.gd): Merkmal "posten" am Wagen > 0 = beide Beamte stehen rechts neben dem Wagen (2 = Kelle hoch, 3 = der Fahrer prueft das Auto bei "posten_auto"), 0 = sie steigen wieder ein
const Sfx := preload("res://scripts/audio/sfx.gd")
const Beamter := preload("res://scripts/life/police_beamter.gd")
const Auto := preload("res://scripts/life/police_auto.gd")
const BLEND := preload("res://shaders/fx_leuchten.gdshader")
const BLAU := Color(.045, .20, 1.0)
const BALKEN := Vector3(.40, 1.615, .10)          ## Mitte einer Blaulichthaube (rechts; links gespiegelt), wird vom Modell ueberschrieben
const GRILL := Vector3(.17, .585, -2.27)
## Blitzfolge einer Seite: Doppelblitz, danach die andere Seite. Zeiten in Sekunden je Umlauf
const UMLAUF := 0.54
const BLITZE := [[0.0, .055], [.095, .055], [.185, .045]]
const SITZ := {lenken = Vector3(-.375, .44, .02), beifahrer = Vector3(.375, .44, .02)}
const TUER := Vector2(1.34, -.10)                 ## neben der Beifahrertuer (x rechts, z)
const FIGUR_WEIT := 42.0
const POSTEN_WEIT := 95.0                        ## an der Kontrollstelle sieht man sie von weitem
const FIGUR_VOR := 140.0                         ## ab hier werden die Beamten vorbereitet
const FIGUR := "res://assets/models/figuren/beamter.glb"
const LICHT_WEIT := 170.0

var w: AnimatableBody3D
var auto: RefCounted                               ## Karosserie (police_auto.gd)
var beamte: Array = []                             ## [Fahrer, Beifahrer]
var _figur_da: Resource; var _figur_laedt := false; var _figur_t := 0.0
var blau := [0.0, 0.0]                             ## Helligkeit rechts, links (0..1)
var _spar := 0.0; var _licht: Array[Light3D] = []; var _wand: Array[SpotLight3D] = []; var _blend: Array[MeshInstance3D] = []; var _lampen: Array[MeshInstance3D] = []; var _schein: SpotLight3D; var _rueck: OmniLight3D
var _horn: AudioStreamPlayer3D; var _motor: AudioStreamPlayer3D; var _rollen: AudioStreamPlayer3D; var _quietsch: AudioStreamPlayer3D
var _t := 0.0; var _bl_t := 0.0; var _drehz := 800.0; var _gang := 1; var _nacht := 0.0; var _hv := 0.0; var _d := 999.0; var _bremst := false
var _z := "drin"                                   ## Beifahrer: drin | raus | hin | da | zeigt | zurueck | rein | posten
var _fz := "drin"; var _fa := 0; var _koll2: AnimatableBody3D       ## Fahrer: drin | draussen | zurueck · woran er an der Kontrollstelle gerade ist
var _zt := 0.0; var _moped: Node3D = null; var _ziel := Vector2.ZERO; var _koll: AnimatableBody3D; var _naechste := false; var _tuer := 0.0; var _tuer_z := 0.0
var szene: Node3D = null                           ## Kontrolle oder Festnahme (polizei_szene.gd): fuehrt dann beide Beamte
func in_szene() -> bool: return szene != null and is_instance_valid(szene)

func setup(wagen: AnimatableBody3D) -> void:
	w = wagen; auto = Auto.new(); auto.baue(self); _t = randf() * 9.0; _bl_t = randf()
	var bp: Vector3 = auto.punkte.get("balken", BALKEN); var gp: Vector3 = auto.punkte.get("grill", GRILL)
	for s: float in [1.0, -1.0]:
		var o := OmniLight3D.new(); o.position = Vector3(s * (bp.x + .10), bp.y + .16, bp.z); o.light_color = BLAU; o.omni_range = 30.0; o.omni_attenuation = 1.05; o.light_specular = .8; o.light_volumetric_fog_energy = 3.0; o.shadow_enabled = false; o.visible = false; add_child(o); _licht.append(o)
		# Breiter Streifen zur Seite: laeuft als blauer Schein ueber Hauswaende, mit Schatten von Zaeunen, Laternen und Mopeds
		var sp := SpotLight3D.new(); sp.position = Vector3(s * (bp.x + .18), bp.y + .10, bp.z); sp.rotation = Vector3(deg_to_rad(3.0), -s * deg_to_rad(62.0), 0); sp.light_color = BLAU; sp.spot_range = 46.0; sp.spot_angle = 62.0; sp.spot_attenuation = .85; sp.spot_angle_attenuation = .55; sp.light_specular = .6; sp.light_volumetric_fog_energy = 2.0; sp.shadow_enabled = false; sp.visible = false; add_child(sp); _wand.append(sp)
	for i in 4:
		var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1, 1); m.mesh = q; var sm := ShaderMaterial.new(); sm.shader = BLEND; sm.set_shader_parameter("farbe", Vector3(.10, .32, 1.0)); sm.set_shader_parameter("gerichtet", 0.0 if i < 2 else .85); sm.set_shader_parameter("groesse", 1.25 if i < 2 else .55); sm.set_shader_parameter("strahlen", 1.4); m.material_override = sm; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.extra_cull_margin = 6.0
		var s := 1.0 if i % 2 == 0 else -1.0; m.position = Vector3(s * bp.x, bp.y, bp.z) if i < 2 else Vector3(s * gp.x, gp.y, gp.z - .03); m.visible = false; add_child(m); _blend.append(m)
	for s: float in [1.0, -1.0]:                       # Blendung der beiden Scheinwerfer, wenn man hineinsieht
		var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = Vector2(1, 1); m.mesh = q; var sm := ShaderMaterial.new(); sm.shader = BLEND; sm.set_shader_parameter("farbe", Vector3(1.0, .95, .86)); sm.set_shader_parameter("gerichtet", .9); sm.set_shader_parameter("groesse", .62); sm.set_shader_parameter("strahlen", 1.0); m.material_override = sm; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.position = Vector3(s * .71, .665, -2.24); m.visible = false; add_child(m); _lampen.append(m)
	_schein = SpotLight3D.new(); _schein.position = Vector3(0, .72, -2.2); _schein.rotation.x = deg_to_rad(-3.2); _schein.spot_range = 46.0; _schein.spot_angle = 42.0; _schein.spot_attenuation = .8; _schein.spot_angle_attenuation = .8; _schein.light_color = Color(1, .965, .90); _schein.light_volumetric_fog_energy = .7; _schein.light_specular = .2; _schein.visible = false; _schein.distance_fade_enabled = true; _schein.distance_fade_begin = 120.0; _schein.distance_fade_length = 40.0
	if ResourceLoader.exists("res://assets/models/bikes/tex/kegel.png"): _schein.light_projector = load("res://assets/models/bikes/tex/kegel.png")
	add_child(_schein)
	_rueck = OmniLight3D.new(); _rueck.position = Vector3(0, .85, 2.45); _rueck.light_color = Color(1, .05, .02); _rueck.omni_range = 3.4; _rueck.light_specular = .1; _rueck.visible = false; add_child(_rueck)
	_motor = Sfx.loop("auto_diesel", self); _fahr = Sfx.loop("auto_sport", self, 0.0, false); _rollen = Sfx.loop("auto_rollen", self); _horn = Sfx.loop("sirene", self, 0.0, false); _horn.position = Vector3(0, .6, -2.0); _quietsch = Sfx.loop("reifen_quietschen", self, -80.0, false)
	for p: AudioStreamPlayer3D in [_motor, _fahr, _rollen, _horn]: p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED      # eigener Doppler in _klang: die Kamera meldet kein Tempo
	_koll = AnimatableBody3D.new(); _koll.collision_layer = 0; _koll.collision_mask = 0; _koll.sync_to_physics = false; _koll.top_level = true; _koll.set_meta("surface", "stoff"); _koll.set_meta("velocity", Vector3.ZERO); var c := CollisionShape3D.new(); var k := CapsuleShape3D.new(); k.radius = .24; k.height = 1.78; c.shape = k; c.position.y = .92; _koll.add_child(c); add_child(_koll); _koll2 = _koll.duplicate(); _koll2.set_meta("surface", "stoff"); _koll2.set_meta("velocity", Vector3.ZERO); add_child(_koll2)

## Beamte bauen. alle = false: hoechstens einer je Bild (vorbeikommende Streife), alle = true: sofort beide (jetzt steigt einer aus)
func _figuren(alle := true) -> void:
	if beamte.size() == 2 or not ResourceLoader.exists(FIGUR): return
	for r: String in ["lenken", "beifahrer"]:
		if has_node("Beamter_" + r): continue
		var f: Node3D = Beamter.new(); f.name = "Beamter_" + r; add_child(f); f.baue(w.netz); f.position = auto.punkte.get("sitz_" + r, SITZ[r]); f.sitze(r); f.visible = false; beamte.append(f)
		if not alle: return
## Datei im Hintergrund holen, dann mit Abstand einen nach dem anderen bauen: so ruckelt es nicht, wenn die Streife naeher kommt
func _vorbereiten(dt: float) -> void:
	if beamte.size() == 2 or _d > FIGUR_VOR: return
	if _figur_da == null:
		if not _figur_laedt: _figur_laedt = ResourceLoader.load_threaded_request(FIGUR) == OK; return
		if ResourceLoader.load_threaded_get_status(FIGUR) != ResourceLoader.THREAD_LOAD_LOADED: return
		_figur_da = ResourceLoader.load_threaded_get(FIGUR); _figur_t = .3; return
	_figur_t -= dt
	if _figur_t <= 0.0: _figur_t = .5; _figuren(false)

# ================================================================ Je Bild
func _process(dt: float) -> void:
	if w == null: return
	var c := get_viewport().get_camera_3d(); _d = c.global_position.distance_to(global_position) if c else 999.0; visible = not w.fern or _z != "drin"
	if w.fern and _z == "drin": _ton_aus(); return
	_spar += dt
	if _d > 60.0 and not w.sonder and _spar < .06 and _z == "drin" and (beamte.is_empty() or _d > FIGUR_WEIT): return                    # weiter weg und ohne Blaulicht reicht jedes vierte Bild
	dt = _spar; _spar = 0.0; _t += dt; _nacht = _global_nacht(); _blaulicht(dt); _leuchten(dt); _klang(dt); auto.stelle(w, dt, _d)
	_vorbereiten(dt)
	for f: Node3D in beamte: f.visible = _d < (FIGUR_WEIT if _fz == "drin" else POSTEN_WEIT) or not in_szene() and not f.angekommen()
	auto.puppe(int(w.get_meta("posten", 0)) == 0 and _fz == "drin" and (beamte.size() < 2 or not beamte[0].visible))
	if beamte.size() == 2: _beamte(dt)

func _global_nacht() -> float:
	var h := fposmod(float(Game.state.get("hour", 15.0)), 24.0); return clampf(maxf(1.0 - smoothstep(5.6, 7.2, h), smoothstep(19.6, 21.0, h)), 0.0, 1.0)

func _blaulicht(dt: float) -> void:
	_bl_t = fposmod(_bl_t + dt, UMLAUF)
	for i in 2:
		var t := fposmod(_bl_t + UMLAUF * .5 * i, UMLAUF); var an := 0.0
		if w.sonder: for b: Array in BLITZE: if t >= b[0] and t < b[0] + b[1]: an = 1.0
		blau[i] = an if an > blau[i] else lerpf(blau[i], an, 1.0 - exp(-dt * 34.0))                    # LED: sofort an, ganz kurzes Nachglimmen
		if blau[i] < .004: blau[i] = 0.0
	var nah := _d < LICHT_WEIT; var tag := lerpf(.045, 1.0, _nacht)                    # am hellen Tag sieht man fast nur die Hauben selbst
	for i in 2:
		var x: float = blau[i]; _licht[i].visible = nah and x > .01; _licht[i].light_energy = x * 5.5 * tag; _wand[i].visible = nah and x > .01 and _d < 110.0; _wand[i].light_energy = x * 26.0 * tag; _wand[i].shadow_enabled = _d < 45.0 and _nacht > .3 and int(Game.settings.get("quality", 2)) >= 2
	for i in 4: var x: float = blau[i % 2] if i < 2 else blau[1 - i % 2]; _blend[i].visible = x > .01; if x > .01: (_blend[i].material_override as ShaderMaterial).set_shader_parameter("staerke", x * (lerpf(1.6, 3.4, _nacht) if i < 2 else lerpf(.8, 1.6, _nacht)))
	auto.blaulicht(blau[0], blau[1])

func _leuchten(dt: float) -> void:
	var an: bool = not w.parken or w.sonder; var licht: bool = an and (_nacht > .12 or w.sonder); _schein.visible = licht and _nacht > .05 and _d < 160.0; _schein.light_energy = 13.0 * _nacht; _schein.shadow_enabled = _d < 35.0
	var lh := float(w.get_meta("lichthupe", 0.0)); var hell := false                              # Lichthupe: dreimal kurz aufblenden
	if lh > 0.0:
		if lh > 1.05 and _d < 200.0: Sfx.go("anhaltesignal", global_position + Vector3(0, 1.4, 0), -9.0)
		lh -= dt; w.set_meta("lichthupe", lh); hell = fposmod(lh, .37) > .15
		if hell: _schein.visible = _d < 160.0; _schein.light_energy = maxf(_schein.light_energy, 5.0) * 2.2
		else: _schein.light_energy *= .35                                                         # nachts brennt das Licht schon: dazwischen dunkler, dann sieht man das Blinken
	if w.has_meta("blip"): w.remove_meta("blip"); if _d < 90.0: Sfx.go("funk", global_position + Vector3(0, 1.1, 0), -1.0)      # sie haben dich bemerkt
	for m in _lampen: m.visible = (licht or hell) and _d < 220.0; if m.visible: (m.material_override as ShaderMaterial).set_shader_parameter("staerke", (4.6 + 2.4 * _nacht) if hell else lerpf(.35, 2.6 if lh <= 0.0 else .8, _nacht))
	_bremst = w.bremse > .12 and an; _rueck.visible = _d < 60.0 and _nacht > .1 and (licht or _bremst); _rueck.light_energy = (1.0 if _bremst else .22) * _nacht
	var bv: int = w.blinker; auto.sonder(w.sonder); auto.leuchten(licht, an, _bremst, bv == -1 or bv == 2, bv == 1 or bv == 2, w.v < -.05)
	auto.anzeige(("STOP" if fposmod(_t, 2.2) < 1.3 else "FOLGEN") if bool(w.get_meta("kelle", false)) or w.sonder and _z != "drin" else "")

# ================================================================ Klang
func _ton_aus() -> void:
	for p: AudioStreamPlayer3D in [_motor, _fahr, _rollen, _horn, _quietsch]: if p.playing: p.stop()

var _fahr: AudioStreamPlayer3D; var _ruf := -1.0          ## Motor unter Last (eigene Aufnahme), Sekunden bis zur naechsten Durchsage
var _dop := 1.0; var _d_alt := -1.0; var _hinter := 0.0; var _strahl := 0.0; var _war_kelle := false; var _war_blau := false; var _funk := 6.0
func _klang(dt: float) -> void:
	var v := absf(w.v); var weit := _d > (200.0 if _motor.playing else 180.0); _dop = Sfx.doppler(_dop, _d_alt, _d, dt); _d_alt = _d
	# Haus dazwischen: Horn dumpfer und leiser. Viermal je Sekunde ein Strahl vom Ohr zum Wagen
	_strahl -= dt
	if _strahl <= 0.0 and _hv > .01 and _d < 500.0:
		_strahl = .25; var ohr := get_viewport().get_camera_3d()
		if ohr: var q3 := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.9, 0), ohr.global_position, 1); set_meta("zu", not get_world_3d().direct_space_state.intersect_ray(q3).is_empty())
	_hinter = lerpf(_hinter, 1.0 if get_meta("zu", false) else 0.0, 1.0 - exp(-dt * 4.0))
	# Kelle raus: kurzes Anhaltesignal. Blaulicht an und danach ab und zu: Funkgeraet (nur in der Naehe zu hoeren)
	var kelle: bool = w.get_meta("kelle", false); if kelle and not _war_kelle and _d < 300.0: Sfx.go("anhaltesignal", global_position + Vector3(0, 1.4, 0), -2.0); Sfx.go("kelle", global_position + Vector3(0, 1.2, 0)); _ruf = 1.9
	# Durchsage ueber den Lautsprecher auf dem Dach: nach dem Anhaltesignal, in der Verfolgung ab und zu. Eine echte Stimme, die Woerter versteht man nicht
	if _ruf > 0.0:
		_ruf -= dt
		if _ruf <= 0.0 and _d < 160.0: Sfx.go("durchsage", global_position + Vector3(0, 1.7, 0))
	elif kelle or (w.sonder and _d < 60.0 and v > 3.0): _ruf = randf_range(9.0, 20.0)
	_war_kelle = kelle; _funk -= dt
	if (w.sonder and not _war_blau) or (_funk <= 0.0 and (w.sonder or _z != "drin")): _funk = randf_range(7.0, 18.0); if _d < 40.0: Sfx.go("funk", global_position + Vector3(0, 1.1, 0))
	_war_blau = w.sonder
	# Automatik: Drehzahl aus Tempo und Gang, faellt beim Schalten
	var stufen := [0.0, 5.2, 10.4, 16.0, 22.5, 30.0, 99.0]; while _gang < 6 and v > stufen[_gang] * (1.0 + .28 * w.gas): _gang += 1
	while _gang > 1 and v < stufen[_gang - 1] * .72: _gang -= 1
	var zd := 780.0 if v < .4 else lerpf(1250.0, 2350.0 + 1500.0 * w.gas, clampf(v / maxf(stufen[_gang] * (1.0 + .28 * w.gas), 1.0), 0.0, 1.0)); _drehz = lerpf(_drehz, zd, 1.0 - exp(-dt * 5.0))
	var motor_an: bool = not weit and not (w.parken and v < .1 and not w.sonder)
	if _motor.playing != motor_an: _motor.play(randf()) if motor_an else _motor.stop()
	# Zwei echte Aufnahmen statt einer weit gezogenen: Leerlauf im Stand, Motor unter Last beim Fahren. Tonhoehe wandert nur wenig, das Tempo hoert man an Reifen und Lautstaerke
	var last := clampf((_drehz - 850.0) / 700.0, 0.0, 1.0); _motor.pitch_scale = clampf(_drehz / 780.0, .96, 1.12) * _dop; _motor.volume_db = -8.0 + linear_to_db(maxf(cos(last * PI * .5), .001))
	if _fahr.playing != (motor_an and last > .02): _fahr.play(randf() * 4.0) if motor_an and last > .02 else _fahr.stop()
	_fahr.pitch_scale = clampf(pow(_drehz / 2500.0, .35), .80, 1.18) * _dop; _fahr.volume_db = -12.0 + 9.0 * w.gas + clampf(_drehz - 900.0, 0.0, 2600.0) / 2600.0 * 4.0 + linear_to_db(maxf(sin(last * PI * .5), .001))
	var roll_an := motor_an and v > 1.0 and _d < (100.0 if _rollen.playing else 85.0)
	if _rollen.playing != roll_an: _rollen.play(randf()) if roll_an else _rollen.stop()
	_rollen.pitch_scale = clampf(.92 + v / 160.0, .92, 1.12) * _dop; _rollen.volume_db = linear_to_db(clampf(v / 19.0, .01, 1.3)) - 2.0
	_hv = move_toward(_hv, 1.0 if bool(w.get_meta("ton", false)) else 0.0, dt * 5.0); var horn := _hv > .01 and _d < 700.0
	if _horn.playing != horn: _horn.play() if horn else _horn.stop()
	_horn.volume_db = 5.0 + linear_to_db(maxf(_hv, .001)) - 7.0 * _hinter; _horn.pitch_scale = _dop; _horn.attenuation_filter_cutoff_hz = lerpf(6500.0, 1300.0, _hinter)
	var q := clampf(maxf(float(w.schlupf) * 2.4, (float(w.bremse) - .82) * 2.2 if v > 5.0 else 0.0), 0.0, 1.0)
	if _quietsch.playing != (q > .05): _quietsch.play(randf()) if q > .05 else _quietsch.stop()
	_quietsch.volume_db = -6.0 + linear_to_db(maxf(q, .001)); _quietsch.pitch_scale = .82 + .2 * q

# ================================================================ Beamte
func _beamte(dt: float) -> void:
	var f: Node3D = beamte[0]; var b: Node3D = beamte[1]; _zt += dt; var kl := bool(w.get_meta("kelle", false)); f.lenkung = clampf(float(w.lenk) * 4.2, -2.6, 2.6)
	var gesehen: bool = bool(w.get_meta("sieht", false)) and Game.player != null and is_instance_valid(Game.player); var er: Node3D = Game.ich() if gesehen else null; f.ziel_blick = er if gesehen and (w.sonder or w.v < 1.0) else null
	_tuer = move_toward(_tuer, _tuer_z, dt * 2.3); auto.tuer(_tuer); auto.fenster(b.kelle_raus)
	if in_szene(): b.kelle_raus = 0.0; return
	if _posten(f, b): return
	if _z == "drin": b.ziel_blick = er; b.kelle_raus = move_toward(b.kelle_raus, 1.0 if kl else 0.0, dt * 1.8); return
	b.kelle_raus = 0.0; var q: Vector2 = b.ort(); _koll.global_transform = Transform3D(Basis(), b.global_position); _koll.set_meta("velocity", Vector3(b.h2.x, 0, b.h2.y) * b.v)
	match _z:
		"raus":
			if _zt > .55: b.stelle(_welt2(TUER), _w2(Vector2(1, -.5))); _z = "hin"; _zt = 0.0; _koll.collision_layer = 8; _weg_hin(b)
		"hin":
			if _zt > .5: _tuer_z = 0.0
			if _naechste and is_instance_valid(_moped): b.ziel_blick = _moped
			if b.angekommen(): _z = "da"; _zt = 0.0; b.tu("gruss")
		"da":
			if _zt > 1.75 and b.modus == "gruss": b.tu("schauen")
			elif _zt > 3.1 and b.modus == "schauen": b.tu("schreiben")
		"zeigt": if _zt > 1.6 and b.modus == "abriss": b.tu("stehen")
		"zurueck":
			if q.distance_to(_welt2(TUER)) < 1.6 and _tuer_z < 1.0: _tuer_z = 1.0; _klapp(.0)
			if b.angekommen(): _z = "rein"; _zt = 0.0; _koll.collision_layer = 0; b.position = auto.punkte.get("sitz_beifahrer", SITZ.beifahrer); b.sitze("beifahrer"); b.transform = Transform3D(Basis(), auto.punkte.get("sitz_beifahrer", SITZ.beifahrer))
		"rein":
			if _zt > .35: _tuer_z = 0.0
			if _zt > .8: _z = "drin"; _klapp(1.0)

func _w2(l: Vector2) -> Vector2: var r := Vector2(-w.h.y, w.h.x); return (r * l.x - w.h * l.y).normalized()
func _welt2(l: Vector2) -> Vector2: var r := Vector2(-w.h.y, w.h.x); var m: Vector2 = w.mitte(); return m + r * l.x - w.h * l.y
func _klapp(zu: float) -> void: Sfx.go("auto_tuer", global_transform * Vector3(.9, .9, -.2), -2.0, .96 + .08 * zu)

## Weg um den Wagen herum zum Lenker: Platz schraeg vor dem Fahrer auf der Seite, auf der die Streife kommt
func _weg_hin(b: Node3D) -> void:
	if _moped.get("gier") is float and _moped.has_method("moped_ort"):                                  # er steht zu Fuss da: einfach vor ihn hin
		var p1 := Vector2(_moped.global_position.x, _moped.global_position.z); var q1: Vector2 = b.ort(); var e := p1 - q1; _naechste = true; var l := PackedVector2Array()
		if (p1 - w.mitte()).dot(Vector2(-w.h.y, w.h.x)) < 0.0: l.append(_welt2(Vector2(1.25, -2.5))); l.append(_welt2(Vector2(-1.25, -2.5))); e = p1 - l[1]
		_ziel = p1 - e.normalized() * 1.35; l.append(_ziel); b.gehe(l, e.normalized()); return
	var m := Vector2(_moped.global_position.x, _moped.global_position.z); var bv := -_moped.global_transform.basis.z; var h := Vector2(bv.x, bv.z).normalized(); var r := Vector2(-h.y, h.x); var q: Vector2 = b.ort(); var best := Vector2.ZERO; var bd := INF; var auto: bool = _moped.get("raeder") is Array          # am Auto (Opel Rocks) ans Fenster des Fahrers
	for s: float in [1.0, -1.0]:
		var p := m + h * (-.22 if auto else .55) + r * s * (1.34 if auto else 1.28); var y0: float = w.netz._y(m.x, m.y); var frei: float = absf(w.netz._y(p.x, p.y) - y0) * 6.0
		var ray := PhysicsRayQueryParameters3D.create(Vector3(m.x, y0 + 1.0, m.y) + Vector3(r.x, 0, r.y) * s * .55, Vector3(p.x, y0 + 1.0, p.y) + Vector3(r.x, 0, r.y) * s * .35, 2 | 8, [w.get_rid()]); if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): frei += 50.0
		var d := q.distance_to(p) + frei; if auto and s > 0.0: d += 9.0
		if d < bd: bd = d; best = p
	_ziel = best; _naechste = true; var weg := PackedVector2Array(); var vorn := _welt2(Vector2(1.25, -2.5))
	# nicht durch Motorhaube oder Moped laufen
	if (best - q).dot(w.h) > 1.0 and absf((best - w.mitte()).dot(Vector2(-w.h.y, w.h.x))) < 1.3 or (best - w.mitte()).dot(Vector2(-w.h.y, w.h.x)) < 0.0: weg.append(vorn)
	var seite := signf((best - m).dot(r)); var hinten := m - h * (1.75 if auto else 1.35) + r * seite * (1.35 if auto else 1.05); if (q - m).dot(h) < -1.2: weg.append(hinten)
	weg.append(best); b.gehe(weg, (m + h * (-.40 if auto else .12) - best).normalized())

func aussteigen(b: Node3D) -> void:
	if in_szene(): return
	_moped = b; _figuren()
	if beamte.size() < 2: return
	if _z == "drin" or _z == "rein": _z = "raus"; _zt = 0.0; _tuer_z = 1.0; _klapp(0.0)
	else: _z = "hin"; _zt = 1.0; _weg_hin(beamte[1])
func am_moped() -> bool: return beamte.size() == 2 and _z in ["da", "zeigt"] and not in_szene()
func zeigen() -> void:
	if beamte.size() == 2 and _z in ["da", "hin"]: _z = "zeigt"; _zt = 0.0; beamte[1].weg = PackedVector2Array(); beamte[1].tu("abriss")
func einsteigen() -> void:
	if beamte.size() < 2 or _z == "drin" or in_szene(): return
	var b: Node3D = beamte[1]
	if _z == "raus": _z = "rein"; _zt = 0.0; return
	_z = "zurueck"; _zt = 0.0; b.ziel_blick = null; b.schau_punkt = Vector3.INF; var weg := PackedVector2Array(); var q: Vector2 = b.ort()
	if is_instance_valid(_moped): var m := Vector2(_moped.global_position.x, _moped.global_position.z); var bv := -_moped.global_transform.basis.z; var h := Vector2(bv.x, bv.z).normalized(); var r := Vector2(-h.y, h.x); var s := signf((q - m).dot(r)); if (_welt2(TUER) - m).dot(h) < -1.2: weg.append(m - h * 1.35 + r * s * 1.15)
	if (q - w.mitte()).dot(Vector2(-w.h.y, w.h.x)) < 1.0: weg.append(_welt2(Vector2(1.25, -2.5)))
	weg.append(_welt2(TUER)); b.gehe(weg, _w2(Vector2(-1, -.4)))
func im_wagen() -> bool: return beamte.size() < 2 or _z == "drin" and _fz == "drin"
## Beide sitzen sofort wieder (nur wenn keiner hinsieht: der Wagen wird umgesetzt)
func sofort_rein() -> void:
	if in_szene(): szene.raeume()
	_tuer_z = 0.0; _koll.collision_layer = 0; _koll2.collision_layer = 0; if beamte.size() < 2 or _z == "drin" and _fz == "drin": return
	for i in 2: var ro: String = ["lenken", "beifahrer"][i]; beamte[i].sitze(ro); beamte[i].transform = Transform3D(Basis(), auto.punkte.get("sitz_" + ro, SITZ[ro]))
	_z = "drin"; _fz = "drin"; _fa = 0

# ---------------------------------------------------------------- Kontrollstelle
## Plaetze neben dem Wagen (rechts, hinten): der Beifahrer winkt hinter dem Heck, der Fahrer steht daneben. true = der Beifahrer ist hier beschaeftigt
const P_WINK := Vector2(1.50, 3.30); const P_NEBEN := Vector2(1.75, .80)
func _posten(f: Node3D, b: Node3D) -> bool:
	var po := int(w.get_meta("posten", 0))
	if po > 0 and _fz == "drin" and _z == "drin":                                                      # aufgebaut wird ungesehen, sie stehen gleich richtig
		_z = "posten"; _fz = "draussen"; _fa = 0; b.stelle(_welt2(P_WINK), _w2(Vector2(-.25, 1))); f.stelle(_welt2(P_NEBEN), _w2(Vector2(-1, .35))); b.tu("stehen"); f.tu("stehen")
	if _fz != "drin":
		f.ziel_blick = null; _koll2.collision_layer = 8; _koll2.global_transform = Transform3D(Basis(), f.global_position); _koll2.set_meta("velocity", Vector3(f.h2.x, 0, f.h2.y) * f.v)
		if po == 0 and _fz == "draussen": _fz = "zurueck"; f.gehe(PackedVector2Array([_welt2(Vector2(1.35, -2.95)), _welt2(Vector2(-1.30, -2.95)), _welt2(Vector2(-1.34, -.10))]), _w2(Vector2(1, -.4)))
		elif _fz == "zurueck":
			if f.angekommen(): _fz = "drin"; _koll2.collision_layer = 0; f.sitze("lenken"); f.transform = Transform3D(Basis(), auto.punkte.get("sitz_lenken", SITZ.lenken)); _klapp(1.0)
		elif po == 3 and _fa == 0 and w.has_meta("posten_auto"):
			_fa = 1; var m: Vector2 = w.get_meta("posten_auto"); var r := Vector2(-w.h.y, w.h.x); f.gehe(PackedVector2Array([_welt2(Vector2(2.15, 3.2)), m + r * 1.75 + w.h * .1]), (-r + w.h * .15).normalized())
		elif po == 3 and _fa == 1 and f.angekommen(): _fa = 2; f.tu("schreiben")
		elif po != 3 and _fa > 0: _fa = 0; f.gehe(PackedVector2Array([_welt2(Vector2(2.15, 3.2)), _welt2(P_NEBEN)]), _w2(Vector2(-1, .35)))
	if _z != "posten": return false
	_koll.collision_layer = 8; _koll.global_transform = Transform3D(Basis(), b.global_position); _koll.set_meta("velocity", Vector3(b.h2.x, 0, b.h2.y) * b.v); b.kelle_raus = 0.0
	if po == 0: b.ziel_blick = null; b.schau_punkt = Vector3.INF; _moped = null; _z = "zurueck"; _zt = 0.0; b.gehe(PackedVector2Array([_welt2(TUER)]), _w2(Vector2(-1, -.4))); return true
	var er: Node3D = Game.ich(); b.ziel_blick = er if er and is_instance_valid(er) and er.global_position.distance_to(b.global_position) < 26.0 else null
	b.tu("kelle" if po == 2 else "stehen"); return true
