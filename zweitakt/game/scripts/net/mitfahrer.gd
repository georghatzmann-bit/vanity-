extends Node3D
## EIN MITSPIELER: Moped, Fahrer und Namensschild. Bekommt Pakete (paket.gd) und bewegt sich dazwischen weich.
##   setup(id, name, farbe, cfg) · neu_cfg(cfg) · paket(d) · ort() · zeige_rolle("" | "faenger")
## BEWEGUNGSPUFFER: Die Wiedergabe laeuft ein Stueck hinter dem Empfang (70 bis 260 ms, je nachdem, wie ungleichmaessig die Leitung ist). Ihre Uhr laeuft gleichmaessig und holt Abweichungen
## mit hoechstens 10 % Tempo auf, springt also nie. Zwischen zwei Paketen wird mit Tempo weich verbunden. Fehlt Nachschub, rollt das Moped 0,2 s weiter und dann sanft aus; kommt wieder etwas, gleitet es ohne Sprung und ohne Rueckwaertsfahren an die richtige Stelle.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Paket := preload("res://scripts/net/paket.gd")
const WEITER := .2                           ## so lange rollt es ohne Pakete mit vollem Tempo weiter, danach sanft aus (hoechstens noch einmal so weit)
const NAEHE := 25.0                          ## bis hierhin wird ein falsch geratener Ort weich ausgeglichen, darueber neu hingestellt
var id := 0; var name_ := ""; var farbe := Color.WHITE; var cfg := {}
var n: Node3D                                ## bike.gd oder null (Tests ohne Bild)
var st := Zustand.new()
var alter := 99.0                            ## Sekunden seit dem letzten Paket
var letzt := {}                              ## letztes gueltiges Paket
var _puffer: Array = []; var _versatz := INF; var _schwank := 0.0; var _an := PackedFloat32Array(); var _uhr := INF; var _jetzt := 0.0; var _fehlt := 0.0; var _takt := 0.0; var _still := 0; var _letztes_b := -1; var _rest := Vector3.ZERO; var _rest_v := Vector3.ZERO; var _gerollt := false; var _p := Vector3.ZERO; var _v := Vector3.ZERO; var _lag := false; var _frisch := 1.5; var _schild: Label3D; var _rolle := ""; var _rauch_t := 0.0; var _teile := ""; var _warte_verz := .10; var _letzte_zeit := -1; var _basis := 0.0

func setup(id_: int, nm: String, f: Color, c: Dictionary) -> void:
	id = id_; name_ = nm; farbe = f; cfg = c; process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; visible = false
	if DisplayServer.get_name() != "headless" and Game.world: _modell()
	_schild = Label3D.new(); _schild.text = nm; _schild.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _schild.fixed_size = true; _schild.pixel_size = .00072; _schild.font_size = 52; _schild.outline_size = 18; _schild.outline_modulate = Color(.04, .05, .07, .85); _schild.modulate = f.lerp(Color.WHITE, .55); _schild.no_depth_test = false; _schild.render_priority = 5; _schild.outline_render_priority = 4
	if ResourceLoader.exists("res://scripts/ui/stil.gd") and DisplayServer.get_name() != "headless": _schild.font = (load("res://scripts/ui/stil.gd") as GDScript).kopf()
	add_child(_schild); _schild.top_level = true
func _modell() -> void:
	if n == null: n = (load("res://scripts/bike/bike.gd") as GDScript).new(); n.name = "Moped"; add_child(n); n.set_remote(true)
	n.setup(cfg); _teile = ""; var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): f.aussehen({jacke = "#" + farbe.lerp(Color("#262a30"), .35).to_html(false), helm = "#" + farbe.to_html(false), helm_art = "integral", visier = "dunkel"})
func neu_cfg(c: Dictionary) -> void:
	var nur := n != null and _ohne(cfg) == _ohne(c); cfg = c; if n == null: return
	if not nur: _lag = false; _modell()
	elif c.has("pflege") and n.get("visual") and n.visual.has_method("zustand"): n.visual.zustand(c.pflege.alter, c.pflege.schmutz)          # nur dreckiger geworden: dafuer nichts neu bauen
static func _ohne(c: Dictionary) -> Dictionary: var o := c.duplicate(); o.erase("pflege"); return o
func zeige_rolle(r: String) -> void:
	if r == _rolle: return
	_rolle = r; _schild.text = ("FÄNGER\n" if r == "faenger" else "") + name_; _schild.modulate = Color("#ff5a55") if r == "faenger" else farbe.lerp(Color.WHITE, .35)
func ort() -> Vector3: return st.transform.origin

func paket(d: Dictionary) -> void:
	var jetzt := Time.get_ticks_usec() * .001; var z: int = d.zeit
	if _letzte_zeit >= 0 and z <= _letzte_zeit and _letzte_zeit - z < 5000: return                       # alt oder doppelt
	if _letzte_zeit >= 0 and absi(z - _letzte_zeit) > 5000: _puffer.clear(); _an.clear(); _uhr = INF
	_letzte_zeit = z; var v := jetzt - z; if _an.is_empty(): _basis = v                      # Zahlen klein halten
	_an.append(v - _basis); if _an.size() > 60: _an.remove_at(0)
	var k := _an.duplicate(); k.sort(); _versatz = _basis + k[0]; _schwank = lerpf(_schwank, k[int((k.size() - 1) * .95)] - k[0], .1)          # schnellstes Paket der letzten 2 s = Laufzeit, der Rest ist Schwankung
	if not letzt.is_empty() and (d.pos as Vector3).distance_to(letzt.pos) > 25.0 + (letzt.velocity as Vector3).length() * clampf((z - int(letzt.zeit)) * .001, 0.0, 1.5): _puffer.clear(); _rest = Vector3.ZERO; _gerollt = false; _frisch = 1.5        # Teleport: nicht quer durch die Stadt gleiten
	if letzt.is_empty(): st.transform = Transform3D(Basis(d.rot as Quaternion), d.pos)                    # ort() stimmt damit ab dem ersten Paket
	letzt = d; alter = 0.0; _puffer.append(d); if _puffer.size() > 24: _puffer.pop_front()

func _process(dt: float) -> void:
	alter += dt; var jetzt := Time.get_ticks_usec() * .001; var echt := dt * 1000.0 / maxf(Engine.time_scale, .05); _fehlt = clampf(_fehlt + jetzt - _jetzt - echt, -1000.0, 1000.0); if _fehlt > (4.0 if echt > 60.0 else 50.0): echt += _fehlt; _fehlt = 0.0
	var hing := jetzt - _jetzt > 350.0 and _jetzt > 0.0; _jetzt = jetzt; if hing: _still = 2
	if _puffer.is_empty(): return          # dt ist geglaettet (die Uhr des Rechners zittert je Bild), laesst aber bei Rucklern und wenig Bildern Zeit aus: die kommt hier dazu
	_warte_verz = lerpf(_warte_verz, clampf(.06 + _schwank * .0012, .07, .26), 1.0 - exp(-dt * .8)); var ziel := jetzt - _versatz - _warte_verz * 1000.0
	if absf(ziel - _uhr) > 400.0 or not is_finite(_uhr): _uhr = ziel; _takt = 0.0
	else: _takt = lerpf(_takt, clampf((ziel - _uhr) / 400.0, -.1, .1), 1.0 - exp(-echt * .006)); _uhr += echt * (1.0 + _takt)
	if _still > 0: _still -= 1; _rest = Vector3.ZERO; _gerollt = false; if hing and _uhr > float(_puffer[-1].zeit): return          # der eigene Rechner stand: Bild halten, bis die Post da ist, dann gleich an die richtige Stelle
	var t := _uhr; _frisch = maxf(0.0, _frisch - dt)
	while _puffer.size() > 2 and float(_puffer[1].zeit) < t: _puffer.pop_front()
	var a: Dictionary = _puffer[0]; var b: Dictionary = _puffer[mini(1, _puffer.size() - 1)]; var p: Vector3; var q: Quaternion
	var rollt := t >= float(b.zeit) or a == b; if rollt:                                                                    # nichts Neues da: kurz weiterrollen, dann stehen
		var w := maxf((t - float(b.zeit)) * .001, 0.0); if w > WEITER: w = WEITER * (2.0 - exp(1.0 - w / WEITER))
		p = b.pos + (b.velocity as Vector3) * w; q = b.rot; var wv: Vector3 = b.angular
		if wv.length() > .01 and not b.crashed: q = (Quaternion(wv.normalized(), wv.length() * minf(w, .12)) * q).normalized()
		Paket.fuelle(st, b, b, 1.0)
	elif t <= float(a.zeit): p = a.pos; q = a.rot; Paket.fuelle(st, a, a, 1.0)
	else:
		var h := (float(b.zeit) - float(a.zeit)) * .001; var x := clampf((t - float(a.zeit)) * .001 / h, 0.0, 1.0); var x2 := x * x; var x3 := x2 * x
		if h < .5:                                                                                      # haengt der Rechner des anderen, kommt er nicht so weit, wie sein Tempo sagt: dann zaehlt der echte Weg
			var va: Vector3 = a.velocity; var vb: Vector3 = b.velocity; var soll := (va + vb).length() * .5 * h; var g := clampf((b.pos as Vector3).distance_to(a.pos) / soll, 0.0, 1.25) if soll > .02 else 1.0
			p = (a.pos as Vector3) * (2.0 * x3 - 3.0 * x2 + 1.0) + va * (x3 - 2.0 * x2 + x) * h * g + (b.pos as Vector3) * (-2.0 * x3 + 3.0 * x2) + vb * (x3 - x2) * h * g
		else: p = (a.pos as Vector3).lerp(b.pos, x)
		q = (a.rot as Quaternion).slerp(b.rot, x); Paket.fuelle(st, a, b, x)
	# Wer ueber das letzte Paket hinausrollt, hat geraten. Kommt das naechste, steht das Moped etwas woanders: der Rest wird weich abgebaut, Ort und Tempo bleiben dabei ohne Sprung
	var sek := echt * .001; var p0 := p; var vn: Vector3 = st.velocity
	if _rest != Vector3.ZERO: var o := clampf(36.0 / maxf(_rest.length(), .1), 2.5, 8.0); var z := _rest_v + _rest * o; var ab := exp(-sek * o); _rest = (_rest + z * sek) * ab; _rest_v = (_rest_v - z * o * sek) * ab          # grosse Reste laenger verteilt: holt immer mit hoechstens etwa 75 km/h mehr auf
	if _gerollt and (not rollt or int(b.zeit) != _letztes_b): _rest = _p + _v * sek - p; _rest_v = _v - vn; if _rest.length() > NAEHE: _rest = Vector3.ZERO; _frisch = 1.5
	if _rest.length_squared() > 9.0: _frisch = maxf(_frisch, .6)                                         # weit daneben: beim Aufholen darf es niemanden rammen
	_gerollt = rollt and not b.crashed; _letztes_b = int(b.zeit)
	if _rest != Vector3.ZERO:
		p = p0 + _rest
		var vor := -Basis(q).z; var vf := vn.dot(vor); var schritt := (p - _p).dot(vor); var mind := minf(vf, 0.0) * sek
		if schritt < mind and not b.crashed: p += vor * (mind - schritt); _rest = p - p0; _rest_v -= vor * (_rest_v.dot(vor) + maxf(vf, 0.0))          # zu weit gerollt: warten, bis der andere da ist, nicht zurueckfahren
		if _rest.length_squared() < .0001 and _rest_v.length_squared() < .01: _rest = Vector3.ZERO
	if rollt and alter < .25: _warte_verz = minf(_warte_verz + dt * .3, .26)                             # der Puffer war zu knapp: etwas mehr Abstand
	_v = (p - _p) / maxf(sek, .001); _p = p
	st.transform = Transform3D(Basis(q), p); var v := (st.velocity as Vector3).dot(-st.transform.basis.z); st.speed = v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - (v + st.spin_r) * dt / .29, TAU)
	visible = alter < 8.0; _zeige(dt)

func _zeige(dt: float) -> void:
	var kam := get_viewport().get_camera_3d() if is_inside_tree() else null; var o := st.transform.origin; var e := kam.global_position.distance_to(o) if kam else 0.0
	_schild.visible = visible and e < 140.0; _schild.global_position = o + Vector3.UP * (2.05 + clampf(e * .006, 0.0, .5)); _schild.modulate.a = 1.0 - smoothstep(90.0, 140.0, e); _schild.outline_modulate.a = .85 * _schild.modulate.a
	if n == null: return
	n.apply_remote(st); n.set("_net_v", Vector3.ZERO); n.global_transform = st.transform; var l := letzt          # das Tempo steckt schon in der Stelle, sonst zittert es
	if st.crashed != _lag:                                                                              # Sturz: der Fahrer fliegt auch hier herunter
		_lag = st.crashed; var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("ragdoll"): f.ragdoll(_lag, st.velocity + Vector3.UP * 1.6)
		if not _lag: _frisch = 1.5
	var eb := 8 if bool(Game.regel("stoss")) and not _lag and _frisch <= 0.0 and alter < 1.0 else 0; if n.collision_layer != eb: n.collision_layer = eb          # Regel "Zusammenstoesse"; frisch gesetzt erst einmal durchlaessig
	var ab := "%s%s%s" % [l.schild_weg, l.spiegel_weg, l.blinker_weg]
	if ab != _teile and n.get("visual") and n.visual.has_method("zeige"):                                # abgefallene Teile fehlen auch bei den anderen
		var war := _teile; _teile = ab; if war != "" and ab.count("true") < war.count("true"): _modell(); _teile = ab
		for z: Array in [[l.schild_weg, "kennzeichen"], [l.spiegel_weg, "spiegel"], [l.blinker_weg, "blinker"]]: if z[0]: n.visual.zeige(z[1], "ohne")
	_rauch_t -= dt
	if float(l.rauch) > .08 and _rauch_t <= 0.0 and e < 110.0 and st.engine_on:                          # kaputter Motor qualmt sichtbar
		_rauch_t = lerpf(.16, .045, l.rauch); var fx: Variant = Game.world.sys.get("fx") if Game.world and Game.world.get("sys") is Dictionary else null
		if is_instance_valid(fx) and fx.has_method("rauch"): var m: Node3D = n.visual.marker("fx_exhaust") if n.get("visual") and n.visual.has_method("marker") else null; var g := lerpf(.62, .30, l.rauch); fx.rauch(m.global_position if m else o + Vector3.UP * .35, st.velocity * .25 + st.transform.basis.z * 1.1 + Vector3.UP * .35, .16 + .22 * float(l.rauch), Color(g, g, g * 1.04, .22 + .34 * float(l.rauch)), 1.7, 3.4)
