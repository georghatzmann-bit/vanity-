extends Node3D
## EIN MITSPIELER: Moped, Fahrer und Namensschild. Bekommt Pakete (paket.gd) und bewegt sich dazwischen weich.
##   setup(id, name, farbe, cfg) · neu_cfg(cfg) · paket(d) · ort() · zeige_rolle("" | "faenger")
## Wiedergabe laeuft ein paar Hundertstel hinter dem Empfang (mindestens 80 ms, bei schlechter Leitung mehr), zwischen zwei Paketen wird mit Tempo weich verbunden, bei Luecken bis 0,25 s weitergerollt.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Paket := preload("res://scripts/net/paket.gd")
const MAX_WEITER := .25
var id := 0; var name_ := ""; var farbe := Color.WHITE; var cfg := {}
var n: Node3D                                ## bike.gd oder null (Tests ohne Bild)
var st := Zustand.new()
var alter := 99.0                            ## Sekunden seit dem letzten Paket
var letzt := {}                              ## letztes gueltiges Paket
var _puffer: Array = []; var _versatz := INF; var _schwank := 0.0; var _schild: Label3D; var _rolle := ""; var _rauch_t := 0.0; var _teile := ""; var _sozia := false; var _warte_verz := .10; var _letzte_zeit := -1

func setup(id_: int, nm: String, f: Color, c: Dictionary) -> void:
	id = id_; name_ = nm; farbe = f; cfg = c; process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; visible = false
	if DisplayServer.get_name() != "headless" and Game.world: _modell()
	_schild = Label3D.new(); _schild.text = nm; _schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _schild.fixed_size = true; _schild.pixel_size = .00072; _schild.font_size = 52; _schild.outline_size = 18; _schild.outline_modulate = Color(.04, .05, .07, .85); _schild.modulate = f.lerp(Color.WHITE, .55); _schild.no_depth_test = false; _schild.render_priority = 5; _schild.outline_render_priority = 4
	if ResourceLoader.exists("res://scripts/ui/stil.gd") and DisplayServer.get_name() != "headless": _schild.font = (load("res://scripts/ui/stil.gd") as GDScript).kopf()
	add_child(_schild); _schild.top_level = true
func _modell() -> void:
	if n == null: n = (load("res://scripts/bike/bike.gd") as GDScript).new(); n.name = "Moped"; add_child(n); n.set_remote(true)
	n.setup(cfg); _teile = ""; var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): f.aussehen({jacke = "#" + farbe.lerp(Color("#262a30"), .35).to_html(false), helm = "#" + farbe.to_html(false), helm_art = "integral", visier = "dunkel"})
func neu_cfg(c: Dictionary) -> void: cfg = c; if n: _modell()
func zeige_rolle(r: String) -> void:
	if r == _rolle: return
	_rolle = r; _schild.text = ("FÄNGER\n" if r == "faenger" else "") + name_; _schild.modulate = Color("#ff5a55") if r == "faenger" else farbe.lerp(Color.WHITE, .35)
func ort() -> Vector3: return st.transform.origin

func paket(d: Dictionary) -> void:
	var jetzt := Time.get_ticks_msec(); var z: int = d.zeit
	if _letzte_zeit >= 0 and z <= _letzte_zeit and _letzte_zeit - z < 5000: return                       # alt oder doppelt
	if _letzte_zeit >= 0 and absi(z - _letzte_zeit) > 5000: _puffer.clear(); _versatz = INF
	_letzte_zeit = z; var v := float(jetzt - z)
	if _versatz == INF: _versatz = v
	_schwank = lerpf(_schwank, absf(v - _versatz), .08); _versatz = minf(v, _versatz + .15) if v > _versatz else lerpf(_versatz, v, .5)
	if not letzt.is_empty() and (d.pos as Vector3).distance_to(letzt.pos) > 25.0: _puffer.clear()        # Teleport: nicht quer durch die Stadt gleiten
	if letzt.is_empty(): st.transform = Transform3D(Basis(d.rot as Quaternion), d.pos)                    # ort() stimmt damit ab dem ersten Paket
	letzt = d; alter = 0.0; _puffer.append(d); if _puffer.size() > 24: _puffer.pop_front()

func _process(dt: float) -> void:
	alter += dt; if _puffer.is_empty(): return
	_warte_verz = lerpf(_warte_verz, clampf(.075 + _schwank * .0025, .08, .26), 1.0 - exp(-dt * .8)); var t := float(Time.get_ticks_msec()) - _versatz - _warte_verz * 1000.0
	while _puffer.size() > 2 and float(_puffer[1].zeit) < t: _puffer.pop_front()
	var a: Dictionary = _puffer[0]; var b: Dictionary = _puffer[mini(1, _puffer.size() - 1)]; var p: Vector3; var q: Quaternion
	if t >= float(b.zeit) or a == b:                                                                    # nichts Neues da: kurz weiterrollen, dann stehen
		var w := clampf((t - float(b.zeit)) * .001, 0.0, MAX_WEITER); p = b.pos + (b.velocity as Vector3) * w; q = b.rot; var wv: Vector3 = b.angular
		if wv.length() > .01 and not b.crashed: q = (Quaternion(wv.normalized(), wv.length() * minf(w, .12)) * q).normalized()
		Paket.fuelle(st, b, b, 1.0)
	elif t <= float(a.zeit): p = a.pos; q = a.rot; Paket.fuelle(st, a, a, 1.0)
	else:
		var h := (float(b.zeit) - float(a.zeit)) * .001; var x := clampf((t - float(a.zeit)) * .001 / h, 0.0, 1.0); var x2 := x * x; var x3 := x2 * x
		if h < .5: p = (a.pos as Vector3) * (2.0 * x3 - 3.0 * x2 + 1.0) + (a.velocity as Vector3) * (x3 - 2.0 * x2 + x) * h + (b.pos as Vector3) * (-2.0 * x3 + 3.0 * x2) + (b.velocity as Vector3) * (x3 - x2) * h
		else: p = (a.pos as Vector3).lerp(b.pos, x)
		q = (a.rot as Quaternion).slerp(b.rot, x); Paket.fuelle(st, a, b, x)
	st.transform = Transform3D(Basis(q), p); var v := (st.velocity as Vector3).dot(-st.transform.basis.z); st.speed = v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - (v + st.spin_r) * dt / .29, TAU)
	visible = alter < 8.0; _zeige(dt)

func _zeige(dt: float) -> void:
	var kam := get_viewport().get_camera_3d() if is_inside_tree() else null; var o := st.transform.origin; var e := kam.global_position.distance_to(o) if kam else 0.0
	_schild.visible = visible and e < 140.0; _schild.global_position = o + Vector3.UP * (2.05 + clampf(e * .006, 0.0, .5)); _schild.modulate.a = 1.0 - smoothstep(90.0, 140.0, e); _schild.outline_modulate.a = .85 * _schild.modulate.a
	if n == null: return
	n.apply_remote(st); n.global_transform = st.transform; var l := letzt
	if bool(l.sozia) != _sozia: _sozia = l.sozia; n.set_passenger(_sozia)
	var ab := "%s%s%s" % [l.schild_weg, l.spiegel_weg, l.blinker_weg]
	if ab != _teile and n.get("visual") and n.visual.has_method("zeige"):                                # abgefallene Teile fehlen auch bei den anderen
		var war := _teile; _teile = ab; if war != "" and ab.count("true") < war.count("true"): _modell(); _teile = ab
		for z: Array in [[l.schild_weg, "kennzeichen"], [l.spiegel_weg, "spiegel"], [l.blinker_weg, "blinker"]]: if z[0]: n.visual.zeige(z[1], "ohne")
	_rauch_t -= dt
	if float(l.rauch) > .08 and _rauch_t <= 0.0 and e < 110.0 and st.engine_on:                          # kaputter Motor qualmt sichtbar
		_rauch_t = lerpf(.16, .045, l.rauch); var fx: Variant = Game.world.sys.get("fx") if Game.world and Game.world.get("sys") is Dictionary else null
		if is_instance_valid(fx) and fx.has_method("rauch"): var m: Node3D = n.visual.marker("fx_exhaust") if n.get("visual") and n.visual.has_method("marker") else null; var g := lerpf(.62, .30, l.rauch); fx.rauch(m.global_position if m else o + Vector3.UP * .35, st.velocity * .25 + st.transform.basis.z * 1.1 + Vector3.UP * .35, .16 + .22 * float(l.rauch), Color(g, g, g * 1.04, .22 + .34 * float(l.rauch)), 1.7, 3.4)
