extends SceneTree
## ZEIGEFILM: kurze Szenen (6 bis 12 s) in der echten Stadt, mit echten Tasten gefahren, mit Bild UND Ton. Aufruf ueber tools/ci_film.sh, Zeile "zeig_<szene>|1280x720|||--schalter" in tools/film_auftrag.txt.
##   --szene=wheelie_s51 ...  (Liste: SZENEN)      --teil=0 --teile=3      jeder Rechner faehrt die ganze Szene, zeichnet aber nur sein Drittel
##   --bild --ziel=Ordner     zeichnen: <ziel>/00000.jpg ... (Nummer = Bild der Szene, 30 je Sekunde), daneben spur_<teil>.json (alle Werte je Takt, Tasten, Ereignisse)
##   --preset=mittel --skala=.67 --uhr=16 --kam=spiel|seite (sonst wie in der Szene) --anzeige=0 (ohne Anzeige)
##   --pruef                  ohne Bild in der echten Stadt (--headless): druckt den Verlauf und ob die Szene zeigt, was sie zeigen soll. Endet mit 1, wenn nicht
##   --buehne                 flache Strasse statt Stadt: kleiner Speicher, fuer Klang und Probe
##   --klappe                 Probe: bei t = 1, 2, 3 s ein weisses Bild und ein Ton im selben Takt (stimmt der Versatz?)
## IMMER mit --fixed-fps 60 starten: genau ein Physik-Takt je Durchlauf, wie im Spiel bei 60 Bildern. Gezeichnet wird nur jeder zweite Durchlauf (30 Bilder je Sekunde).
## TON: Godots Filmschreiber (--write-movie ton.avi) mischt je Durchlauf genau den Ton dieses Durchlaufs, egal wie lange das Zeichnen dauert. tools/film_ton.py schneidet ihn auf die Szene zu.
## Bild und Ton kommen also aus EINEM Lauf und koennen nicht auseinanderlaufen. Ohne Fenster (--headless) geht der Filmschreiber nicht.
## Das Drehbuch drueckt nur Tasten (InputEventKey) und schaut nur auf BikeState und den Ort, wie ein Spieler. Es haengt an keiner inneren Funktion von Moped, Sturz oder Kamera.
const KEYS := {W = KEY_W, A = KEY_A, S = KEY_S, D = KEY_D, Shift = KEY_SHIFT, Space = KEY_SPACE, F = KEY_F}
const REAKTION := 7                               ## Takte: so alt ist das Bild, auf das er reagiert (0,12 s)
## strasse = [von, nach] (m, Karte), ab = so weit nach dem Anfang geht es los. vor = Sekunden Anlauf vor dem Film. kam = [[ab Sekunde, spiel|seite]]
const SZENEN := {
	wheelie_s51 = {moped = "s51", teile = ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"], strasse = [Vector2(225, 726), Vector2(92, 550)], ab = 12.0, vor = 3.4, dauer = 9.0, kam = [[0.0, "spiel"], [4.6, "seite"]]},
	wheelie_eride = {moped = "eride", teile = [], strasse = [Vector2(104, 1170), Vector2(-99, 1256)], ab = 8.0, vor = 3.0, dauer = 10.0, kam = [[0.0, "spiel"], [3.4, "seite"]]},
	burnout_beta = {moped = "beta", teile = ["bt_dro_offen", "bt_aus_renn", "bt_ver_21", "bt_zyl_70", "bt_kup_verst"], strasse = [Vector2(242, 800), Vector2(326, 954)], ab = 20.0, vor = 2.0, dauer = 9.0, kam = [[0.0, "seite"], [4.6, "spiel"]]},
	stoppie_eride = {moped = "eride", teile = [], strasse = [Vector2(395, 824), Vector2(621, 784)], ab = 10.0, vor = 5.0, dauer = 7.0, kam = [[0.0, "seite"]]},
	sturz_ueberschlag = {moped = "s51", teile = ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"], strasse = [Vector2(67, 469), Vector2(216, 563)], ab = 8.0, vor = 3.4, dauer = 10.0, kam = [[0.0, "spiel"]]},
	sturz_vorn = {moped = "s51", teile = ["rit_14", "aus_sport", "zyl_60", "zue_vape"], strasse = [Vector2(604, 783), Vector2(378, 823)], ab = 10.0, vor = 6.0, dauer = 10.0, kam = [[0.0, "seite"], [1.7, "spiel"]]},
	laufen = {moped = "s51", teile = [], strasse = [Vector2(9, 821), Vector2(-38, 637)], ab = 40.0, vor = 14.0, dauer = 11.0, kam = [[0.0, "spiel"]]},
	jet_fahrt = {moped = "jet", teile = ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid"], strasse = [Vector2(30, -356), Vector2(197, -686)], ab = 6.0, vor = 2.0, dauer = 10.0, kam = [[0.0, "spiel"]]},
	ninja_fahrt = {moped = "ninja", teile = ["ni_aus_ohne"], strasse = [Vector2(-1166, -239), Vector2(-954, 169)], ab = 6.0, vor = 2.0, dauer = 14.0, kam = [[0.0, "spiel"]]},
}

## Ruhige Hand am Lenker: drueckt erst, wenn die Nase sichtbar daneben zeigt, und haelt dann, bis es passt
class Hand extends "res://dev/fahrer_tastatur.gd":
	var auf := .11; var zu := .015; var rausch := .46; var kurz := .13; var pause := .14; var _h := 0; var _hs := 9.0
	func tick(dt: float, bike: Object) -> Dictionary:
		var d := super(dt, bike); var x: Vector3 = bike.global_position; var v: Vector3 = bike.linear_velocity; var bl: Vector3 = -bike.global_transform.basis.z
		if absf(bl.y) > .75: bl = -bike.global_transform.basis.y * signf(bl.y)          # steht fast senkrecht: dann zeigt der Bauch nach vorn
		var t := Vector2(v.x, v.z).length(); var z := p[mini(k + roundi(3.0 + t * .95), p.size() - 1)]; var w := z - Vector2(x.x, x.z)
		var e: float = wrapf(atan2(w.x, -w.y) - (atan2(bl.x, -bl.z) - bike.angular_velocity.y * rausch), -PI, PI); _hs += dt; var nun := _h
		if _h == 0:
			if absf(e) > auf and _hs > pause: nun = int(signf(e))
		elif _hs > kurz and e * _h < zu: nun = 0
		if nun != _h: _h = nun; _hs = 0.0
		d.lenk = float(_h); return d
class Flach extends Node3D:                       ## die Buehne: Boden ueberall 0
	var sys := {}
	class Boden extends Node3D:
		func ground_y(_x: float, _z: float, _h := INF) -> float: return 0.0

var a := {}; var g: Node; var geo: Node; var welt: Node3D; var b: RigidBody3D; var f: Node3D; var kam: Node; var ui: Node; var hand: Hand
var S := {}; var szene := ""; var bild := false; var pruef := false; var buehne := false
var takt := -1; var t := 0.0                      ## Takte seit dem Start des Drehbuchs, t = Sekunde im Film (vor 0 = Anlauf)
var m := {}                                       ## Merkzettel des Drehbuchs
var _unten := {}; var _p_alt: Array[float] = []; var spur: Array = []; var ereignis: Array = []; var _war := {}; var _erstes := 0; var _uhr := 0
var von := 0; var bis := 0; var _gemacht := 0; var _stufe := 0; var _t0 := 0
var seite: Camera3D; var _kam := ""; var _sp := Vector3.ZERO; var _sd := Vector3.FORWARD; var _links := -1.0; var _blitz: ColorRect; var _piep: AudioStreamPlayer

func _initialize() -> void: _lauf.call_deferred()
func sagt(s: String) -> void: ereignis.append([snappedf(t, .001), s]); print("  %6.2f s  %s" % [t, s])

# ------------------------------------------------------------------ Aufbau
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	szene = str(a.get("szene", "")); bild = a.has("bild"); pruef = a.has("pruef"); buehne = a.has("buehne")
	if not SZENEN.has(szene): print("FEHLER: Szene gibt es nicht: ", szene, "  Es gibt: ", ", ".join(SZENEN.keys())); quit(2); return
	S = SZENEN[szene]; seed(7); _t0 = Time.get_ticks_msec()
	g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings()
	g.settings.merge({pannen = false, verschleiss = "aus", stufe_auto = false, traffic = 0.0, preset = str(a.get("preset", "mittel")), render_scale = float(a.get("skala", "1.0")), camera = "verfolger", vol_music = 0.0, kamera_fassung = 2, fullscreen = false}, true)
	g.state = g.new_state(); g.state.km = 120.0; g.state.hour = float(a.get("uhr", "16.0")); g.state.weather = "klar"; g.settings.tageszeit = "steht"; g.settings.wetter = "klar"
	load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; root.disable_3d = true
	var id: String = S.moped; var c: Dictionary = g.stock_config(id)
	for q: String in S.teile:
		var tl: Dictionary = g.part(q)
		if tl.is_empty(): print("Teil gibt es nicht mehr: ", q)
		else: c.parts[tl.slot] = q
	g.state.bikes = {id: c}; g.state.current = id; g.state.owned = {id: {}}
	var li := PackedVector3Array()
	if buehne: _platte(); for i in 300: li.append(Vector3(0, 0, -2.0 * i))
	else: li = await _stadt()
	hand = Hand.new(); hand.tempo = float(S.get("tempo", 200.0)); hand.linie(li.slice(int(float(S.ab) * .5)))
	if li.size() < 40: print("FEHLER: Strecke zu kurz")
	if not pruef: root.add_child(load("res://scripts/audio/sfx.gd").new()); root.add_child(load("res://scripts/audio/raum.gd").new())
	if not pruef and not buehne: root.add_child(load("res://scripts/audio/ambience.gd").new())
	b = load("res://scripts/bike/bike.gd").new(); b.name = "Moped"; root.add_child(b); b.setup(c); g.player = b
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(b); b.assist = float(g.settings.get("assist", .6)); b.motor.auto = true
	var s0 := hand.start(); var r := hand.richtung(); var y0: float = _boden(s0)
	kam = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(kam); kam.follow(b); seite = Camera3D.new(); seite.fov = 46.0; seite.far = 6000.0; seite.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; root.add_child(seite)
	b.freeze = true; b.global_position = Vector3(s0.x, y0 + 1.0, s0.y)
	for i in 50: await physics_frame
	if not buehne and welt.sys.get("ground"): welt.sys.ground.ensure_collision(b.global_position, 60.0); for i in 10: await physics_frame
	b.freeze = false; b.teleport(Vector3(s0.x, _boden(s0) + .05, s0.y), atan2(-r.x, -r.y)); kam.schnitt()
	if not pruef and a.get("anzeige", "1") != "0": ui = load("res://scripts/ui/ui.gd").new(); root.add_child(ui); ui._erst = false; ui.start_game()
	if a.has("klappe"): _klappe_bauen()
	var sk: Node = welt.sys.get("sky"); if sk and sk.has_method("sofort"): sk.sofort()
	for i in 90: await physics_frame                  # steht, Klaenge laden
	if b.audio and b.audio.get("strom") == null: for i in 900: if not b.audio.get("_will").all(func(n: String) -> bool: return b.audio.bereit(n)): OS.delay_msec(10); await physics_frame
	for i in 60: await physics_frame
	var n := roundi(float(S.dauer) * 30.0); var teil := int(a.get("teil", "0")); var teile := int(a.get("teile", "1")); von = n * teil / teile; bis = n * (teil + 1) / teile
	if a.has("nur_bilder"): bis = mini(bis, von + int(a.nur_bilder))
	print("SZENE %s, %d Bilder, davon hier %d bis %d, Aufbau %d s" % [szene, n, von, bis - 1, (Time.get_ticks_msec() - _t0) / 1000]); if not pruef: RenderingServer.render_loop_enabled = false
	_wuerfel(b, 2); _wuerfel(f, 1); _wuerfel(kam, 0); for kn: Node in b.find_children("*", "", true, false): _wuerfel(kn, 1)
	_erstes = Engine.get_process_frames() + roundi(float(S.vor) * 60.0); physics_frame.connect(_takt)
## Die drei Rechner muessen genau dieselbe Fahrt fahren, sonst springt das Bild an den Nahtstellen: der Zufall im Spiel (Unruhe im Wheelie, Sturz, Klang) bleibt, faengt aber ueberall mit derselben Zahl an
func _wuerfel(o: Object, tief: int) -> void:
	for q: Dictionary in o.get_property_list():
		if q.type != TYPE_OBJECT or not (int(q.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
		var v: Variant = o.get(q.name)
		if v is RandomNumberGenerator: v.seed = hash(q.name) + 11
		elif tief > 0 and v is RefCounted and v.get_script() != null: _wuerfel(v, tief - 1)
func _stadt() -> PackedVector3Array:
	var netz: RefCounted = load("res://scripts/life/netz.gd").new(); netz.laden(); welt = load("res://scripts/world/world.gd").new(); root.add_child(welt)
	var ck := Camera3D.new(); root.add_child(ck); ck.make_current(); var p0: Vector2 = S.strasse[0]; ck.global_position = Vector3(p0.x, geo.height(p0.x, p0.y) + 3.0, p0.y)
	await welt.build(Array(str(a.get("welt", "ground,buildings,nature,landmarks,props" if pruef else "sky,ground,buildings,nature,landmarks,showroom,props,fx")).split(","))); netz.boden = welt.sys.ground; ck.queue_free()
	return netz.linie(netz.route(S.strasse[0], S.strasse[1], (S.strasse[1] - S.strasse[0]).normalized()), 2.0, 2.0)
func _boden(p: Vector2) -> float: var y: float = 0.0 if buehne else welt.sys.ground.ground_y(p.x, p.y); return y if is_finite(y) else geo.height(p.x, p.y)
func _platte() -> void:
	welt = Flach.new(); root.add_child(welt); var bo := Flach.Boden.new(); welt.add_child(bo); welt.sys = {ground = bo}; g.world = welt
	var kiste := func(gr: Vector3, p: Vector3, farbe: Color, eb := 1, stoff := "asphalt") -> void:
		var s := StaticBody3D.new(); var cs := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = gr; cs.shape = x; s.add_child(cs); s.position = p; s.collision_layer = eb; s.set_meta("surface", stoff); var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = gr; mi.mesh = bm; var ma := StandardMaterial3D.new(); ma.albedo_color = farbe; ma.roughness = .9; mi.material_override = ma; s.add_child(mi); welt.add_child(s)
	kiste.call(Vector3(60, 2, 1400), Vector3(0, -1, -600), Color(.3, .3, .31)); for i in 120: kiste.call(Vector3(.12, .01, 3), Vector3(1.8, .003, 20 - i * 6.0), Color(.85, .85, .82), 0)
	if pruef or not bild: return
	var fx: Node3D = load("res://scripts/fx/fx.gd").new(); welt.add_child(fx); welt.sys.fx = fx; fx.build(welt)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.62, .70, .78); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.8, .85, .95); e.ambient_light_energy = .7; we.environment = e; root.add_child(we)
	var so := DirectionalLight3D.new(); so.rotation = Vector3(-.9, -.7, 0); so.light_energy = 1.3; root.add_child(so)

# ------------------------------------------------------------------ Ein Takt (60 je Sekunde), am Anfang jedes Durchlaufs
func _takt() -> void:
	var fertig := takt + 1 >= roundi((float(S.vor) + float(S.dauer)) * 60.0)
	if takt >= 0: _merken(); if bild: _zeichnen()                       # der letzte Durchlauf ist fertig gerechnet und noch nicht veraendert: genau der gehoert zu seinem Ton
	if fertig: physics_frame.disconnect(_takt); _ende(); return
	takt += 1; seed(hash(takt)); t = takt / 60.0 - float(S.vor); _kamera(); _p_alt.append(grad()); var soll: Array = call("s_" + szene); tasten(soll)
	if a.has("klappe"): _klappe()
	if not pruef and t > -1.0:                                           # nicht schneller als echt: manche Klaenge zaehlen echte Millisekunden
		var u := Time.get_ticks_usec(); if u - _uhr < 16000: OS.delay_usec(16000 - (u - _uhr))
		_uhr = Time.get_ticks_usec()
func _merken() -> void:
	var st: RefCounted = b.st; var p := b.global_position; var zf: bool = f.aktiv; var jetzt := {Wheelie = st.wheelie, Stoppie = st.stoppie, Sturz = st.crashed, "Heck kratzt" = float(st.scrape) > .1, "ueber 90 Grad" = grad() > 90.0, "zu Fuss" = zf, "in der Luft" = st.airborne}
	for k: String in jetzt: if jetzt[k] != _war.get(k, false): _war[k] = jetzt[k]; sagt(("" if jetzt[k] else "vorbei: ") + k + (" (%s)" % b.crash.reason if k == "Sturz" and jetzt[k] else "")); if jetzt[k] and not m.has("ab " + k): m["ab " + k] = t
	if not is_finite(grad()): return
	var wo: Vector3 = f.global_position if zf else p; m.max = maxf(m.get("max", 0.0), grad()); m.min = minf(m.get("min", 0.0), grad()); m.v = maxf(m.get("v", 0.0), kmh()); m.dreh = maxf(m.get("dreh", 0.0), absf(st.spin_r)); if zf: m.lauf = maxf(m.get("lauf", 0.0), f.tempo); if f.st.airborne and not m.has("sprung") and t > 0.0: m.sprung = t; sagt("springt")
	spur.append([snappedf(t, .0001), snappedf(wo.x, .001), snappedf(wo.y, .001), snappedf(wo.z, .001), snappedf(grad(), .01), snappedf(rad_to_deg(st.lean), .01), snappedf(kmh(), .01), roundi(st.rpm), int(st.gear), "".join(_unten.keys().map(func(k: String) -> String: return {Shift = "^", Space = "_"}.get(k, k)))])
	if pruef and takt % 30 == 0: print("  %6.2f s  (%6.0f,%6.0f)  %4.0f km/h  Nick %5.0f  Lage %4.0f  %6d U/min Gang %d  Tasten %-12s %s" % [t, wo.x, wo.z, kmh(), grad(), rad_to_deg(st.lean), st.rpm, st.gear, " ".join(_unten.keys()), "zu Fuss %.1f m/s, Moped %.1f m" % [f.tempo, f.global_position.distance_to(p)] if zf else ("neben %.1f m" % hand.werte[-1] if hand.werte.size() else "")])
func grad() -> float:                                                    ## Nase hoch in Grad, laeuft ueber 90 weiter
	var z := -b.global_basis.z; var v := Vector2(z.x, z.z); var w := rad_to_deg(asin(clampf(z.y, -1.0, 1.0))); return (180.0 - w if w > 0.0 else -180.0 - w) if b.global_basis.y.y < 0.0 and v.length() > .0 and not b.st.crashed else w
func kmh() -> float: return Vector2(b.linear_velocity.x, b.linear_velocity.z).length() * 3.6
func sah() -> float: return _p_alt[maxi(0, _p_alt.size() - 1 - REAKTION)]                      ## den Winkel sieht er etwas spaeter ...
func kommt() -> float: var i := _p_alt.size() - 1 - REAKTION; return sah() + (_p_alt[i] - _p_alt[i - 5]) * 2.2 if i > 5 else sah()          ## ... und merkt, wohin es geht

func tasten(soll: Array) -> void:
	for k: String in KEYS:
		if (k in soll) == _unten.has(k): continue
		var e := InputEventKey.new(); e.physical_keycode = KEYS[k]; e.keycode = KEYS[k]; e.pressed = k in soll; Input.parse_input_event(e)
		if e.pressed: _unten[k] = true
		else: _unten.erase(k)
	Input.flush_buffered_events()

# ------------------------------------------------------------------ Bild
func _zeichnen() -> void:
	var nr := t * 30.0; if absf(nr - roundf(nr)) > .01: return                                 # jeder zweite Takt ist ein Bild
	var i := roundi(nr); if i < von - 120 or i >= bis: return
	if i < von - 15:                                                                        # vier Sekunden davor klein und grob: Rauch, Funken und Licht sollen schon da sein
		if _stufe == 0: _stufe = 1; root.disable_3d = a.has("klappe"); (load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; root.scaling_3d_scale = .1
	elif _stufe != 2:
		_stufe = 2; root.disable_3d = a.has("klappe"); (load("res://scripts/world/sky.gd") as GDScript).viewport_anwenden(root); root.scaling_3d_scale = float(a.get("skala", "1.0")); root.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if root.scaling_3d_scale < .99 else Viewport.SCALING_3D_MODE_BILINEAR; _t0 = Time.get_ticks_msec(); print("BILD AB t=%.2f" % t)
	RenderingServer.force_draw(true, 1.0 / 30.0); if i < von: return
	var im := root.get_texture().get_image(); im.save_jpg("%s/%05d.jpg" % [a.ziel, i], .93); _gemacht += 1
	if _gemacht <= 3 or _gemacht % 20 == 0: print("Bild %d (Nr. %d) nach %.0f s, %s" % [_gemacht, i, (Time.get_ticks_msec() - _t0) * .001, im.get_size()])
func _kamera() -> void:
	var w := "spiel"; for q: Array in S.kam: if t >= float(q[0]) or q == S.kam[0]: w = q[1]
	w = str(a.get("kam", w)); if pruef: return
	var p: Vector3 = f.global_position if f.aktiv else b.get_global_transform_interpolated().origin; var v := b.linear_velocity; v.y = 0.0
	if _kam == "": _sp = p; _sd = Vector3(hand.richtung().x, 0, hand.richtung().y)
	if v.length() > 2.0: _sd = _sd.slerp(v.normalized(), .02).normalized()
	_sp += v / 60.0; _sp = _sp.lerp(p, .12)                                                    # laeuft mit, ohne jedes Rucken
	var q := _sd.cross(Vector3.UP) * _links; var o := _sp + q * 4.6 - _sd * .5; o.y = maxf(_boden(Vector2(o.x, o.z)), _sp.y - .6) + 1.05; seite.look_at_from_position(o, _sp + Vector3.UP * .85 + _sd * .3)
	if w != _kam: _kam = w; var c: Camera3D = seite if w == "seite" else kam.cam; c.make_current(); g.camera = c; if takt > 0: sagt("Kamera: " + w)

# ------------------------------------------------------------------ Drehbuecher: geben die Tasten zurueck, die gerade gedrueckt sind
func lenkt(d: Dictionary) -> Array: return ["D"] if float(d.lenk) > .5 else (["A"] if float(d.lenk) < -.5 else [])
func faehrt(tempo: float) -> Array:                                      ## auf der Strasse bleiben, Tempo halten
	hand.auf = .11; var o := lenkt(hand.tick(1.0 / 60.0, b)); if kmh() < tempo: o.append("W")
	elif kmh() > tempo + 8.0: o.append("S")
	return o
func haelt(ziel: float, breit := 7.0) -> Array:                              ## auf dem Hinterrad balancieren: zu tief W, zu hoch loslassen, viel zu hoch S antippen
	hand.auf = .07; hand.kurz = .10; var o := lenkt(hand.tick(1.0 / 60.0, b)); var k := kommt()
	if k < ziel: o.append("W")
	elif k > ziel + breit: o.append("S")
	return o
func s_wheelie_s51() -> Array:
	if t < .5: return faehrt(16.0)
	if t < 1.05: return ["Shift", "W"]                                         # Kupplung ziehen, Gas
	if t < 7.6: return haelt(float(S.get("winkel", 45.0))) if t > 1.5 else ["W"]
	hand.auf = .11; return lenkt(hand.tick(1.0 / 60.0, b)) + (["S"] if grad() > 12.0 else [])                # Fuss auf die Hinterradbremse, Vorderrad kommt runter
func s_wheelie_eride() -> Array:
	if t < .4: return faehrt(16.0)
	if t < .5: return ["Shift", "W"]                                           # Wheelie-Modus antippen
	if not m.has("ab ueber 90 Grad") and t < 5.0: hand.tick(1.0 / 60.0, b); return ["W"]
	if not m.has("bis"): m.bis = t + 2.6
	if t < m.bis: return haelt(97.0, 16.0)
	if t < 8.4: return haelt(35.0, 14.0)                                         # herunterholen und noch ein Stueck normal
	hand.auf = .11; return lenkt(hand.tick(1.0 / 60.0, b))
func s_burnout_beta() -> Array:
	if t < .7: return []
	if t < 5.6: return ["W", "S"] + (["A"] if t > 2.0 and t < 3.6 else (["D"] if t > 3.8 and t < 5.2 else []))
	hand.auf = .11; return lenkt(hand.tick(1.0 / 60.0, b)) + ["W"]                          # S los: ab
func s_stoppie_eride() -> Array:
	if t < 1.0: return faehrt(52.0)
	if t > 5.4: return ["W"] if t < 6.2 else []
	hand.auf = .2; var o := lenkt(hand.tick(1.0 / 60.0, b)); o.append("Shift"); var z := -kommt()
	if m.get("min", 0.0) > -8.0 or z < float(S.get("winkel", 48.0)): o.append("S")
	return o
func s_sturz_ueberschlag() -> Array:
	if t < .5: return faehrt(16.0)
	if t < 1.05: return ["Shift", "W"]
	return ["W"] if not b.st.crashed and not m.has("ab Sturz") else []                 # einfach Vollgas halten: zu viel des Guten
func s_sturz_vorn() -> Array:                                               ## viel zu lange vorn gebremst: ueber den Lenker. (Am Bordstein allein faellt man seit 0.2.2 nicht mehr)
	if m.has("ab Sturz"): return []
	return faehrt(48.0) if t < .8 else ["Shift", "S"]
func s_laufen() -> Array:
	var z := b.global_position
	if t < -13.5: return []
	if t < -13.3: return ["F"]                                                 # absteigen
	if t < -11.0: return []
	if t < -6.4: return ["W", "Shift"]                                              # vorher ein Stueck weglaufen
	if t < -5.0 or not f.aktiv or m.has("auf"): return ["W"] if m.has("auf") and t > m.auf + 2.6 and not f.aktiv else []
	schau(z); var d := f.global_position.distance_to(z)                              # mit der Maus zum Moped drehen
	if t < 0.0: return []
	if f.nahe and d < 1.9: m.da = m.get("da", t); if t - m.da > .3: m.auf = t; return ["F"]
	if m.has("da"): return []
	var o: Array = ["W"]; if t > 2.0 and d > 4.2: o.append("Shift")
	if t > 3.5 and t < 3.7: o.append("Space")
	return o
func schau(z: Vector3) -> void:                                             ## Maus mit gedrueckter rechter Taste: die Kamera weich zum Ziel drehen
	var c := root.get_camera_3d(); if c == null: return
	var v := -c.global_basis.z; var w := z - c.global_position; var e := wrapf(atan2(w.x, -w.z) - atan2(v.x, -v.z), -PI, PI)
	var mb := InputEventMouseMotion.new(); mb.button_mask = MOUSE_BUTTON_MASK_RIGHT; mb.screen_relative = Vector2(clampf(e * 12.0, -14.0, 14.0), 0); mb.relative = mb.screen_relative; mb.position = Vector2(root.size) * .5; mb.global_position = mb.position
	Input.parse_input_event(mb); Input.flush_buffered_events()
func s_jet_fahrt() -> Array:
	if t < 1.2: return []
	hand.auf = .11; return lenkt(hand.tick(1.0 / 60.0, b)) + (["W"] if t < 8.8 else [])
func s_ninja_fahrt() -> Array:
	if t < .8: return []
	if t < 3.6: return ["Shift"] + (["W"] if (t > .9 and t < 1.25) or (t > 1.7 and t < 2.05) or (t > 2.5 and t < 3.1) else [])          # Kupplung gezogen, drei Gasstoesse
	hand.auf = .11; return lenkt(hand.tick(1.0 / 60.0, b)) + (["W"] if t < 12.4 else [])

## Was die Szene zeigen muss: [Beschreibung, erreicht]
func ziele() -> Array:
	var x: Dictionary = m; var nach := func(k: String) -> float: return float(x.get("ab " + k, -99.0))
	match szene:
		"wheelie_s51": return [["Wheelie zwischen 35 und 75 Grad", x.max > 35.0 and x.max < 75.0], ["kein Sturz", not x.has("ab Sturz")], ["mindestens 4 s oben", _lang(20.0) > 4.0]]
		"wheelie_eride": return [["Heck kratzt", x.has("ab Heck kratzt")], ["ueber 90 Grad", x.max > 90.0], ["mindestens 1,5 s ueber 85 Grad", _lang(85.0) > 1.5], ["kein Sturz", not x.has("ab Sturz")], ["am Ende wieder unten", grad() < 25.0]]
		"burnout_beta": return [["Rad dreht durch (ueber 6 m/s)", x.dreh > 6.0], ["bleibt dabei fast stehen", _tempo(1.5, 5.0) < 16.0], ["faehrt danach los", _tempo(8.0, 9.0) > 18.0], ["kein Sturz", not x.has("ab Sturz")]]
		"stoppie_eride": return [["Heck ueber 25 Grad hoch", x.min < -25.0], ["kein Sturz", not x.has("ab Sturz")]]
		"sturz_ueberschlag": return [["ueber 90 Grad", x.max > 90.0], ["Sturz im Film, frueh genug", nach.call("Sturz") > 1.0 and nach.call("Sturz") < 7.0], ["steht wieder", f.zustand == f.Z.LAUFEN]]
		"sturz_vorn": return [["ueber den Lenker", b.crash.reason == "lenker"], ["Sturz im Film, frueh genug", nach.call("Sturz") > .5 and nach.call("Sturz") < 5.0], ["steht wieder", f.zustand == f.Z.LAUFEN]]
		"laufen": return [["gerannt (ueber 4 m/s)", x.get("lauf", 0.0) > 4.0], ["gesprungen", x.has("sprung")], ["sitzt wieder auf dem Moped", not f.aktiv]]
		"jet_fahrt": return [["ueber 60 km/h", x.v > 60.0], ["kein Sturz", not x.has("ab Sturz")]]
		"ninja_fahrt": return [["ueber 68 km/h", x.v > 68.0], ["Gasstoss ueber 8000 U/min", spur.any(func(q: Array) -> bool: return q[0] > .8 and q[0] < 3.6 and q[7] > 8000)], ["mindestens 3 Gaenge", spur.map(func(q: Array) -> int: return q[8]).max() >= 3], ["kein Sturz", not x.has("ab Sturz")]]
	return []
func _lang(w: float) -> float:
	var l := 0.0; var n := 0.0
	for q: Array in spur: n = n + 1.0 / 60.0 if q[4] > w else 0.0; l = maxf(l, n)
	return l
func _tempo(von_: float, bis_: float) -> float:
	var v := 0.0
	for q: Array in spur: if q[0] >= von_ and q[0] <= bis_: v = maxf(v, q[6])
	return v

# ------------------------------------------------------------------ Schluss
func _ende() -> void:
	tasten([]); var gut := true; print("%s: hoechstens %.0f Grad, tiefstens %.0f Grad, Spitze %.0f km/h, laengstens %.1f s ueber 20 Grad" % [szene, m.get("max", 0.0), m.get("min", 0.0), m.get("v", 0.0), _lang(20.0)])
	for q: Array in ziele(): print("  %s %s" % ["ok    " if q[1] else "FEHLT ", q[0]]); gut = gut and bool(q[1])
	if a.has("ziel"):
		var d := FileAccess.open("%s/spur_%s.json" % [a.get("spur", a.ziel), a.get("teil", "0")], FileAccess.WRITE)
		if d: d.store_string(JSON.stringify({szene = szene, dauer = S.dauer, bilder = roundi(float(S.dauer) * 30.0), je_sekunde = 30, takte = 60, erster_takt = _erstes, von = von, bis = bis, gut = gut, ereignis = ereignis, spur = spur})); d.close()
	print("FERTIG %s, %d Bilder, %d s" % ["gut" if gut else "ABER NICHT ALLES ERREICHT", _gemacht, (Time.get_ticks_msec() - _t0) / 1000]); quit(0 if gut or not pruef else 1)

func _klappe_bauen() -> void:
	var cl := CanvasLayer.new(); cl.layer = 90; root.add_child(cl); _blitz = ColorRect.new(); _blitz.size = Vector2(4000, 4000); _blitz.visible = false; cl.add_child(_blitz)
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 48000; var d := PackedByteArray(); d.resize(9600)
	for i in 4800: d.encode_s16(i * 2, 30000 if i % 40 < 20 else -30000)
	w.data = d; _piep = AudioStreamPlayer.new(); _piep.stream = w; root.add_child(_piep)
func _klappe() -> void:
	var an := t > .99 and absf(t - roundf(t)) < .001; if an: _piep.play(); sagt("Klappe")
	_blitz.visible = an or t > .99 and absf(t - 1.0 / 60.0 - roundf(t - 1.0 / 60.0)) < .001
