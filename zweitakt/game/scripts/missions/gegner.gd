extends Node3D
## KI-FAHRER auf einer Rennstrecke (kurse.gd). Echte Moped- und Fahrermodelle (bike.gd im Fernsteuer-Betrieb), Tempo aus Kurven und Leistung gerechnet.
##   var g := Gegner.new(); welt.add_child(g); g.setup(strecke, {name, farbe, werte: {ps, vmax, masse, quer, brems}, cfg, platz, faktor, seed})
##   g.los() Startschuss · g.takt(dt, spieler_s) je Physik-Takt · g.s gefahrene Meter · g.fertig_t Zielzeit oder -1 · g.kommentar(art)
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const GAENGE := [0.0, 6.5, 12.5, 18.5, 25.0, 999.0]
var name_ := ""; var farbe := Color.WHITE
var s := 0.0                               ## Meter ab Startlinie
var v := 0.0
var fertig_t := -1.0
var n: Node3D                              ## bike.gd
var st := Zustand.new()
var _str := {}; var _pr: PackedFloat32Array; var _w := {}; var _faktor := 1.0; var _i := 0; var _t := 0.0; var _an := false; var _quer := 0.0; var _quer_z := 0.0; var _lean := 0.0; var _nick := 0.0; var _wheelie := 0.0; var _rng := RandomNumberGenerator.new(); var _x := 0.0; var _ende := 0

func setup(strecke: Dictionary, d: Dictionary) -> void:
	_str = strecke; _w = d.werte; name_ = d.name; farbe = Color(str(d.get("farbe", "#ffffff"))); _faktor = d.get("faktor", 1.0); _rng.seed = int(d.get("seed", 1)); _pr = Kurse.profil(strecke.pts, _w); _ende = strecke.tore[-1].i
	var pl := Kurse.aufstellung(strecke, int(d.get("platz", 1))); _i = maxi(0, Kurse.VORLAUF - 1 - int(int(d.get("platz", 1)) / 2.0) * 2); _x = float(_i); _quer = 1.15 if int(d.get("platz", 1)) % 2 == 0 else -1.15; _quer_z = _quer
	if DisplayServer.get_name() != "headless" or d.get("modell", false):
		n = load("res://scripts/bike/fahrzeug.gd").neu(str(d.cfg.get("bike", "s51"))); n.name = "Moped"; add_child(n); n.set_remote(true); n.setup(d.cfg)
		var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): f.aussehen({jacke = "#" + farbe.lerp(Color("#24262b"), .30).to_html(false), helm = "#" + farbe.to_html(false), helm_art = "integral", visier = "dunkel"})
	_setzen(pl[0], pl[1], 0.0); st.engine_on = true; st.headlight = true; if n: n.global_transform = st.transform; n.apply_remote(st)

func los() -> void: _an = true; _t = -_rng.randf_range(.12, .5)
func takt(dt: float, spieler_s: float) -> void:
	_t += dt; var pts: PackedVector2Array = _str.pts; var soll := 0.0
	if _an and _t > 0.0:
		var i := mini(int(_x), pts.size() - 2); soll = _pr[i] * _faktor
		if fertig_t < 0.0:                                                                        # Gummiband zugunsten des Spielers: Wer weit vorne liegt, wartet (ab 125 m Vorsprung 30 % langsamer), wer hinten liegt, holt nicht auf
			var vor := s - spieler_s; soll *= 1.0 - clampf((vor - 20.0) / 350.0, 0.0, .30)
		else: soll = maxf(0.0, minf(soll, 9.0 - (_t - fertig_t) * 2.2))
		var a := Kurse._a(_w, v) * 1.05; var bi := mini(i + 1 + int(v * .25), pts.size() - 1); soll = minf(soll, _pr[bi] * _faktor * 1.04) if fertig_t < 0.0 else soll
		v = minf(soll, v + a * dt) if soll > v else maxf(soll, v - float(_w.brems) * dt)
	_x = minf(_x + v * dt / Kurse.SCHRITT, pts.size() - 1.01); s = (_x - Kurse.VORLAUF) * Kurse.SCHRITT
	if fertig_t < 0.0 and _x >= _ende: fertig_t = _t
	# Linie: wechselt ab und zu die Spurseite, bleibt in der rechten Haelfte der Fahrbahn wenn es eng ist
	if _an and _rng.randf() < dt * .22: _quer_z = _rng.randf_range(-1.5, 1.5)
	_quer = lerpf(_quer, _quer_z, 1.0 - exp(-dt * .9))
	var k := mini(int(_x), pts.size() - 2); var p := pts[k].lerp(pts[k + 1], _x - k); var a1 := (pts[mini(k + 2, pts.size() - 1)] - pts[maxi(0, k - 1)]).normalized(); var a2 := (pts[mini(k + 6, pts.size() - 1)] - pts[mini(k + 3, pts.size() - 2)]).normalized()
	var kr := a1.angle_to(a2) / 8.0 if a2 != Vector2.ZERO else 0.0; _lean = lerpf(_lean, clampf(atan(v * v * kr / 9.81), -.80, .80), 1.0 - exp(-dt * 5.5))
	if _an and _wheelie <= 0.0 and absf(kr) < .004 and v > 6.0 and _rng.randf() < dt * .05: _wheelie = _rng.randf_range(1.2, 2.8)      # ein bisschen angeben muss sein
	_wheelie -= dt; _nick = lerpf(_nick, .42 if _wheelie > 0.0 and fertig_t < 0.0 else 0.0, 1.0 - exp(-dt * 3.2))
	_setzen(p + Vector2(-a1.y, a1.x) * _quer, a1, dt); st.brake_light = soll < v - .3
	st.throttle = clampf((soll - v) * .8 + .35, 0, 1) if _an else (.55 + .45 * sin(_t * 5.0 + _x)); st.load = st.throttle
	var g := 1; while g < 5 and v > GAENGE[g]: g += 1
	st.gear = g if _an else 0; st.rpm_max = 9000.0; st.rpm = lerpf(4200.0, 8800.0, clampf(inverse_lerp(GAENGE[g - 1] * .7, minf(GAENGE[g], 32.0), v), 0, 1)) if _an and v > 1.0 else 1500.0 + 4300.0 * maxf(0.0, sin(_t * 5.0 + _x)); st.steer = clampf(kr * 1.3, -.4, .4)
	if n: n.apply_remote(st); n.global_transform = st.transform

func ort() -> Vector2: return Vector2(st.transform.origin.x, st.transform.origin.z)
func _setzen(q: Vector2, d: Vector2, dt: float) -> void:
	var h0 := Strecke.hoehe(q + d * .62); var h1 := Strecke.hoehe(q - d * .62); var y := (h0 + h1) * .5; var b := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Basis(Vector3.RIGHT, atan2(h0 - h1, 1.24))
	if _nick > .001: b = b * Basis(Vector3.RIGHT, _nick); y += sin(_nick) * .62
	b = b * Basis(Vector3.BACK, -_lean); st.lean = _lean; st.pitch = _nick; st.wheelie = _nick > .12; st.transform = Transform3D(b, Vector3(q.x, y + .01, q.y)); st.contact_f = _nick < .03; st.contact_r = true; st.pos_f = Vector3(q.x + d.x * .62, h0, q.y + d.y * .62); st.pos_r = Vector3(q.x - d.x * .62, h1, q.y - d.y * .62)
	st.speed = v; st.velocity = Vector3(d.x, 0, d.y) * v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - v * dt / .29, TAU); st.susp_f = .035 if _nick < .02 else .0; st.susp_r = .045
