extends Node3D
## MERTS STRECKE UND SEINE E RIDE (Easter Egg, life/freund_mert.gd). Rückspur der Römerstraße im Industriegebiet hinter dem McDonald's: 209 m schnurgerade, eine Richtung, Laternen.
## Alles in Metern auf dieser Geraden: s = nach vorn ab der Ecke Frankenstraße, q = nach rechts. Der Start liegt bei START, das Ziel LANG Meter weiter unter einer Laterne.
## Merts Moped ist ein echtes bike.gd im Fernsteuer-Betrieb mit eigenem Fahrer (wie scripts/missions/gegner.gd). Er steht abgestiegen am Rand, steigt auf, rollt an die Linie und fährt danach selbst einmal um den Block zurück.
##   bauen() / zeig(an)                        Modell holen (im Hintergrund), zeigen oder verstecken
##   hin() · an_linie() · starten(plan, t) · heim() · steht()      was er gerade tun soll. Jeder Rechner rechnet das selbst, freund_mert.gd sagt nur an
##   static plan(cfg, seed, nachsicht) -> {w: Meter alle halbe Sekunde ab dem Startschuss samt Ausrollen, t: Zeit bis ins Ziel}      fair: aus dem Moped des Spielers gerechnet
##   static weg(w, t) -> Meter seit der Linie · static punkt(s, q) -> Ort auf der Karte · static lage(p) -> Vector2(s, q)
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Pylon := preload("res://scripts/jobs/pylon.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Wetten := preload("res://scripts/jobs/wetten.gd")
const ANFANG := Vector2(654, -1300); const ENDE := Vector2(489, -1172)
const START := 20.0; const LANG := 122.0; const HALT := 199.0              ## HALT = spätestens hier steht er wieder (die Gerade endet bei 209)
const MITTE := -.42; const SPUR := 1.3; const BUG := .95                    ## Fahrbahnmitte, halber Abstand der beiden, Hinterkante bis Vorderrad
const PLATZ := Vector2(9.5, 3.9)                                              ## hier parkt er: am Rand, ein Stück hinter der Linie
const ZAEHLT := [.9, 1.9, 2.9]                                                ## s: Drei, Zwei, Eins. Danach kommt LOS (freund_mert.gd)
const KLEID := {jacke = "#2f3a34", hose = "#23262b", helm = "#e9e6dc", helm2 = "#2d7a57", helm_art = "jet", haut = "mittel", haare = "schwarz", handschuhe = "#1b1c1e"}
enum {STEHT, AUF, ROLLT, LINIE, RENNT, HAELT, HEIM, AB}
var n: Node3D; var st := Zustand.new(); var art := STEHT; var v := 0.0; var steher: Node3D            ## steher = wo er zu Fuß steht (für den F-Hinweis)
var _h0 := 0.0; var _h1 := 0.0; var los_t := 0.0; var w := PackedFloat32Array(); var gegner_q := NAN                                    ## Zeit seit dem Startschuss (vorher negativ), sein Fahrplan, Spur des Spielers neben ihm
var verlust := 0.0                                                                                      ## so viele Sekunden hat ihn ein Auto auf der Strecke schon gekostet: Er ist jetzt bei weg(w, los_t - verlust)
var im_weg := 0.0                                                                                       ## so lange (s) versperrt ihm gerade jemand den Weg (freund_mert.gd setzt es nach jedem Meckern auf 0)
var unterwegs_t := 0.0                                                                                  ## s, seit er losgefahren ist (Heimweg): siehe freund_mert.gd _heimweg()
var _aus := 0.0; var _aus_z := 0.0; var _fest := 0.0; var _geist := 0.0; var _zurueck := 0.0; var _such := 0.0; var _aus_v := 0.0            ## Umfahren: Meter neben dem Weg, wohin er will, wie lange er schon steht, drückt sich durch (s), setzt zurück (m)
var _s := PLATZ.x; var _q := PLATZ.y; var _a := 0.0; var _h := Vector2(0, -1); var _neig := 0.0; var _nick := 0.0; var _lenk := 0.0; var _stand := 1.0; var _t := 0.0; var _pf := PackedVector2Array(); var _pv := PackedFloat32Array(); var _px := 0.0; var _ds := 1.0; var _nach := HAELT; var _laedt: Array = []; var _da := false; var _zeichen := 0; var _winkel := .13; var _deko: Node3D; static var _runde := PackedVector2Array()

# ------------------------------------------------------------------ Strecke
static func vorn() -> Vector2: return (ENDE - ANFANG).normalized()
static func punkt(s: float, q: float) -> Vector2: var u := vorn(); return ANFANG + u * s + Vector2(-u.y, u.x) * q
static func lage(p: Vector2) -> Vector2: var u := vorn(); var d := p - ANFANG; return Vector2(d.dot(u), d.dot(Vector2(-u.y, u.x)))
static func raum(s: float, q: float) -> Vector3: var p := punkt(s, q); return Vector3(p.x, Strecke.hoehe(p), p.y)
static func spieler_q() -> float: return MITTE - SPUR
static func mert_q() -> float: return MITTE + SPUR

# ------------------------------------------------------------------ Faire Fahrt
## So schnell wäre dieses Moped bei sauberer Fahrt. Mert braucht so lange wie jemand, der ordentlich, aber nicht perfekt losfährt.
## Er kommt etwas besser weg (Elektro) und lässt hinten nach: So liegt er erst vorn, und der Spieler holt ihn ein.
const GRIP := .86
const NACHSICHT := .75                                                        ## s: so viel darf man selbst verschenken (Reaktion und Schalten) und gewinnt noch
static func plan(cfg: Dictionary, seed_: int, extra := 0.0) -> Dictionary:
	var r := RandomNumberGenerator.new(); r.seed = seed_; var p := _fahrplan(cfg); var ideal := Wetten._zeit(p, LANG)
	var t := ideal * 1.02 + NACHSICHT + r.randf_range(-.10, .10) + clampf(extra, -.25 * ideal, 1.5); var re := r.randf_range(.24, .34); var fahrt := t - re; var o := PackedFloat32Array(); var i := 0
	while i * .5 <= t: o.append(snappedf(_vor(p, ideal, fahrt, i * .5 - re), .01)); i += 1
	var ve := (_vor(p, ideal, fahrt, fahrt) - _vor(p, ideal, fahrt, fahrt - .1)) * 10.0; var br := maxf(4.2, ve * ve * .5 / (HALT - START - LANG - 3.0)); var tz := ve / br          # Ausrollen bis zum Stand
	while true:
		var x := minf(i * .5 - t, tz); o.append(snappedf(LANG + ve * x - .5 * br * x * x, .01)); i += 1
		if x >= tz: break
	o.append(o[-1]); return {w = o, t = t, ideal = ideal, v = ve}
## Wie Wetten.fahrplan (Weg in m alle 0,1 s), aber mit so viel Zug am Hinterrad, wie die starken Mopeds hier wirklich auf die Straße bringen (E Ride gemessen: 6,3 s auf 130 m)
static func _fahrplan(c: Dictionary) -> PackedFloat32Array:
	var d: Dictionary = Wetten.Dyno.Motor.params(c); var m := float(d.masse) + 75.0; var a := PackedFloat32Array(); var grip := m * 9.81 * GRIP
	for k in 160:
		var v := k * .5; var f := 0.0
		if d.antrieb == "vario": f = Wetten.Dyno.Vario.lage(d, v).z
		else:
			for g: Variant in d.gaenge:
				var i := float(g) * float(d.end); var n := maxf(v / float(d.rad_h) * i * 9.5492966, minf(3200.0, float(d.n_max) * .5))
				if n <= float(d.n_max): f = maxf(f, Wetten.Dyno.force(d, Wetten.Dyno.Motor.full(d, n), i))
		a.append((minf(f, grip) - Wetten.Dyno.resist(d, v, m)) / (m * 1.06))
	var o := PackedFloat32Array([0.0]); var s := 0.0; var v := 0.0
	while s < LANG + 80.0 and o.size() < 1200:
		for k in 5:
			var i := clampf(v * 2.0, 0.0, 158.0); v = maxf(0.0, v + lerpf(a[int(i)], a[int(i) + 1], i - int(i)) * .02 * .93); s += v * .02
		o.append(s); if v < .2 and o.size() > 60: break
	return o
static func _vor(p: PackedFloat32Array, ideal: float, fahrt: float, t: float) -> float:
	if t <= 0.0: return 0.0
	var x := t / fahrt; x += .034 * sin(PI * minf(x, 1.0)); var i := x * ideal * 10.0; var k := mini(int(i), p.size() - 2); return lerpf(p[k], p[k + 1], minf(i - k, 1.0))
static func weg(o: PackedFloat32Array, t: float) -> float:
	if t <= 0.0 or o.size() < 3: return 0.0
	var i := t * 2.0; var k := int(i); if k >= o.size() - 1: return o[-1]
	var a := o[k]; var b := o[k + 1]; var ma := (b - o[maxi(0, k - 1)]) * .5; var mb := (o[mini(k + 2, o.size() - 1)] - a) * .5; var f := i - k; var g := b - a
	if g <= 0.0: return a
	ma = clampf(ma, 0.0, 3.0 * g); mb = clampf(mb, 0.0, 3.0 * g); var f2 := f * f; var f3 := f2 * f                      # nie rückwärts, nie über das Ziel hinaus
	return a * (2.0 * f3 - 3.0 * f2 + 1.0) + ma * (f3 - 2.0 * f2 + f) + b * (3.0 * f2 - 2.0 * f3) + mb * (f3 - f2)
static func fertig_t(o: PackedFloat32Array) -> float:
	var t := 0.0; while t < o.size() * .5 and weg(o, t) < LANG: t += .02
	return t

# ------------------------------------------------------------------ Modell
func _init() -> void: name = "MertRennen"; steher = Node3D.new(); steher.name = "Steher"; steher.top_level = true; add_child(steher)
func fertig() -> bool: return is_instance_valid(n)
func bauen(sofort := false) -> void:
	if fertig() or not _laedt.is_empty(): return
	_laedt = ["res://assets/models/mopeds/eride.glb", "res://assets/models/mopeds/teile.glb", "res://assets/models/figuren/fahrer.glb"].filter(func(p: String) -> bool: return ResourceLoader.exists(p))
	if sofort: _modell(); return
	for p: String in _laedt: if not ResourceLoader.has_cached(p): ResourceLoader.load_threaded_request(p)
func _modell() -> void:
	_laedt = []; var c: Dictionary = Game.stock_config("eride").duplicate(true); c.colors = (c.get("colors", {}) as Dictionary).duplicate(); c.colors.lack = "#2d7a57"
	n = (load("res://scripts/bike/bike.gd") as GDScript).new(); n.name = "Moped"; n.top_level = true; add_child(n); n.set_remote(true); n.setup(c); if is_instance_valid(n.rider): n.rider.eigener = false; n.rider.aussehen(KLEID)
	st.elektro = true; _staender_messen(); _zeigen()
func _lade_takt() -> void:
	if fertig() or _laedt.is_empty(): return
	for p: String in _laedt: if ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
	_modell()
func zeig(an: bool) -> void:
	_da = an
	if an: bauen(); _deko_bauen()
	elif is_instance_valid(_deko): _deko.queue_free(); _deko = null
	_zeigen()
func _zeigen() -> void:
	if not fertig(): return
	n.visible = _da; n.process_mode = Node.PROCESS_MODE_INHERIT if _da else Node.PROCESS_MODE_DISABLED; n.collision_layer = 8 if _da else 0
	if not _da and is_in_group("mitspieler"): remove_from_group("mitspieler")
	if _da: _schreib(0.0); n.global_transform = st.transform; n.reset_physics_interpolation(); if art == STEHT: _daneben(true)
## Kreide und Kegel, wie man es selbst macht: Startlinie mit zwei Plätzen, Ziellinie mit dem Wort davor
func _deko_bauen() -> void:
	if is_instance_valid(_deko) or DisplayServer.get_name() == "headless" and not has_meta("bild"): return
	_deko = Node3D.new(); _deko.name = "Kreide"; _deko.top_level = true; add_child(_deko); var l := MITTE - 2.45; var r := MITTE + 2.45
	Pylon.linie(_deko, punkt(START, l), punkt(START, r), .13); Pylon.linie(_deko, punkt(START - 2.6, MITTE), punkt(START, MITTE), .08)
	for z: float in [0.0, .45]: Pylon.linie(_deko, punkt(START + LANG + z, l), punkt(START + LANG + z, r), .15)
	Pylon.stell(_deko, [punkt(START, l - .45), punkt(START, r + .45), punkt(START + LANG, l - .45), punkt(START + LANG, r + .45), punkt(START + LANG - 1.6, l - .45), punkt(START + LANG - 1.6, r + .45), punkt(START + LANG - 3.2, l - .45), punkt(START + LANG - 3.2, r + .45)])
	var x := MITTE - 1.75          # ZIEL, zwei Meter lang auf die Straße gemalt, von vorn zu lesen
	for b: Array in [[[0, 1, .7, 1], [.7, 1, 0, 0], [0, 0, .7, 0]], [[0, 0, 0, 1]], [[0, 0, 0, 1], [0, 1, .65, 1], [0, .5, .5, .5], [0, 0, .65, 0]], [[0, 0, 0, 1], [0, 0, .65, 0]]]:
		for q: Array in b: Pylon.linie(_deko, punkt(START + LANG - 4.4 + q[1] * 2.0, x + q[0]), punkt(START + LANG - 4.4 + q[3] * 2.0, x + q[2]), .13)
		x += .55 if b.size() == 1 else 1.12
## So weit lehnt es auf dem Ständer, bis dessen Fuß den Boden berührt (wie zufuss.gd)
func _staender_messen() -> void:
	var k: Node3D = n.visual.find_child("kickstand", true, false) if n.visual else null; if k == null: return
	var g := .20; var inv := n.global_transform.affine_inverse(); var ruhe: Basis = (k.get_meta("ruhe") as Transform3D).basis if k.has_meta("ruhe") else k.transform.basis; var l: Array = k.find_children("*", "MeshInstance3D", true, false); if k is MeshInstance3D: l.append(k)
	for m: MeshInstance3D in l:
		if m.mesh == null: continue
		var x := inv * k.global_transform * Transform3D(k.transform.basis.inverse() * ruhe, Vector3.ZERO) * (k.global_transform.affine_inverse() * m.global_transform)
		for f in m.mesh.get_surface_count():
			var a: Variant = m.mesh.surface_get_arrays(f)[Mesh.ARRAY_VERTEX]; if not a is PackedVector3Array: continue
			for i in range(0, a.size(), 3): var q: Vector3 = x * a[i]; if q.x < -.05: g = minf(g, atan2(q.y, -q.x))
	_winkel = clampf(g, .0, .20)

# ------------------------------------------------------------------ Was er tun soll
func wo() -> Vector3: return st.transform.origin if art != STEHT or not fertig() else steher.global_position
func bereit() -> bool: return art == LINIE
func unterwegs() -> bool: return art in [AUF, ROLLT, HEIM, AB]
## An den Rand, ohne Weg: beim Laden
func steht() -> void: _umfahren_aus(); unterwegs_t = 0.0; _s = PLATZ.x; _q = PLATZ.y; _h = vorn(); v = 0.0; _a = 0.0; _neig = 0.0; _nick = 0.0; _stand = 1.0; art = STEHT; _schreib(0.0); _zeigen()
func an_linie() -> void: _umfahren_aus(); _s = START - BUG; _q = mert_q(); _h = vorn(); v = 0.0; _stand = 0.0; art = LINIE; _daneben(false); _schreib(0.0); _zeigen()
## Aufsteigen und an die Linie rollen
func hin() -> void:
	if art == LINIE or art == ROLLT or art == AUF and _nach == LINIE: return
	_nach = LINIE
	if art == STEHT or art == AB:
		var lang := 1.5 if art == STEHT else 1.2; art = AUF; _t = 0.0
		if _fahrer(): n.rider.aufsteigen(lang)
	else: _an_linie_rollen()
func _an_linie_rollen() -> void:
	var p := PackedVector2Array(); var a := lage(Vector2(st.transform.origin.x, st.transform.origin.z)); var z := Vector2(START - BUG, mert_q())
	if a.x > z.x - 3.0 or a.distance_to(z) > 25.0: an_linie(); return                      # zu dicht dran oder ganz woanders: gleich hinstellen (nur wenn ein Rechner hinterherhinkt)
	var k := int((z.x - a.x) / .5); for i in 4: p.append(punkt(a.x - 2.0 + i * .5, a.y))          # zwei Meter hinter ihm gehören dazu, falls er zurücksetzen muss
	for i in k + 1: var f := float(i) / k; p.append(punkt(lerpf(a.x, z.x, f), lerpf(a.y, z.y, smoothstep(.05, .85, f))))
	_folge(p, .5, 2.4, LINIE); _px = 4.0
## Startschuss kommt in -t Sekunden (t kann schon laufen, wenn jemand spät dazukommt)
func starten(plan_: PackedFloat32Array, t: float) -> void: an_linie() if art != LINIE else null; w = plan_; los_t = t; verlust = 0.0; _fluss = 1.0; _zeichen = 0; art = RENNT
## Nach Hause: geradeaus weiter, durch den Kreisel, auf der Gegenspur zurück und an seinen Platz. Ohne Eile
func heim() -> void:
	if art == HEIM or art == STEHT or art == AB: return
	if art == AUF:
		art = AB; _t = 0.0; if _fahrer(): n.rider.absteigen(1.2)
		return
	var a := lage(Vector2(st.transform.origin.x, st.transform.origin.z)); var p := PackedVector2Array(); var z := HALT + 2.0; var s := a.x; for i in 3: p.append(punkt(a.x - 3.0 + i, a.y))
	while s < z: p.append(punkt(s, lerpf(a.y, MITTE + .5, smoothstep(a.x, a.x + 14.0, s)))); s += 1.0
	p.append_array(runde()); _folge(_weich(p, 5), 1.0, 11.5, AB); _px = 3.0
## Kommt angefahren (es wird Abend, und der Spieler steht schon da): nur das letzte Stück
func kommt() -> void: var r := runde(); var p := r.slice(maxi(0, r.size() - 190)); _stand = 0.0; _daneben(false); _folge(p, 1.0, 11.5, AB); v = 9.0; var q := p[0]; var o := lage(q); _s = o.x; _q = o.y; _h = (p[1] - q).normalized(); _schreib(0.0); _zeigen()
## Der Weg um den Block, einmal gerechnet: ein Punkt je Meter
static func runde() -> PackedVector2Array:
	if not _runde.is_empty(): return _runde
	var r: PackedVector2Array = Strecke.route(punkt(HALT + 3.0, MITTE), punkt(-6.0, MITTE)).pts; var p := PackedVector2Array()
	for q: Vector2 in r: if p.is_empty() or q.distance_to(p[-1]) > .8: p.append(q)
	if p.size() > 2 and (p[1] - p[0]).dot(vorn()) < 0.0: p.remove_at(0)
	p = Strecke.gleich(p, 1.0); while p.size() > 0 and lage(p[-1]).x > -7.0 and absf(lage(p[-1]).y) < 3.0: p.remove_at(p.size() - 1)
	var a := lage(p[-1]); var k := maxi(4, roundi(a.distance_to(PLATZ))); for i in range(1, k + 1): var f := float(i) / k; p.append(punkt(lerpf(a.x, PLATZ.x, f), lerpf(a.y, PLATZ.y, smoothstep(.1, .8, f))))
	_runde = _weich(p, 6); return _runde
static func _weich(p: PackedVector2Array, mal: int) -> PackedVector2Array:
	for k in mal:
		var q := p.duplicate()
		for i in range(1, p.size() - 1): q[i] = p[i] * .5 + (p[i - 1] + p[i + 1]) * .25
		p = q
	return p
func _folge(p: PackedVector2Array, ds: float, vmax: float, nach: int) -> void:
	_umfahren_aus(); unterwegs_t = 0.0; _pf = p; _ds = ds; _px = 0.0; _nach = nach; art = ROLLT if nach == LINIE else HEIM; _pv.resize(p.size()); var m := p.size()
	for i in m:
		var a := (p[mini(i + 1, m - 1)] - p[maxi(0, i - 1)]); var b := (p[mini(i + 3, m - 1)] - p[mini(i + 1, m - 2)]); var kr := absf(a.angle_to(b)) / (2.0 * ds) if a.length() > .01 and b.length() > .01 else 0.0; _pv[i] = minf(vmax, sqrt(3.0 / maxf(kr, .001)))
	_pv[m - 1] = 0.0
	for i in range(m - 2, -1, -1): _pv[i] = minf(_pv[i], sqrt(_pv[i + 1] * _pv[i + 1] + 2.0 * (1.1 if nach == LINIE else 2.4) * ds))

# ------------------------------------------------------------------ Takt
func _fahrer() -> bool: return fertig() and is_instance_valid(n.rider)
func _daneben(an: bool) -> void:
	if not _fahrer(): return
	var r: Node3D = n.rider; if r.skel == null or r._puppe: return
	if an and not r._stehend: r.absteigen(.1)
	elif not an and (r._stehend or r._ab): r.aufsteigen(.1)
	if n.visual: n.visual.parken(an)
func rede(sek: float) -> void: if _fahrer(): n.rider.set("_sag", maxf(sek * .8, .6))
func geste(g: String) -> void: if _fahrer(): n.rider.emote(g)
func takt(dt: float) -> void:
	_lade_takt(); dt = minf(dt, .1); _t += dt; var v0 := v; var vz := 0.0; var am_boden := _stand
	match art:
		STEHT, AB: v = 0.0; am_boden = 1.0
		AUF:
			v = 0.0; am_boden = 1.0 if _t < 1.1 else 0.0
			if _t > 1.75: _an_linie_rollen() if _nach == LINIE else heim()
		ROLLT, HEIM:
			unterwegs_t += dt; var i := mini(int(_px), _pf.size() - 2); vz = maxf(_pv[i] if _px < _pf.size() - 1.05 else 0.0, .35); _umfahren(dt); vz = minf(vz, _frei()); if _naechstes < 14.0 and absf(_aus_z) > .1: vz = minf(vz, 6.5)          # langsamer, wo er an jemandem vorbeimuss
			var steckt := vz < .1
			im_weg = im_weg + dt if steckt else 0.0; _fest = _fest + dt if steckt else maxf(0.0, _fest - dt * 3.0)
			if _zurueck > 0.0: vz = -.7; _zurueck -= maxf(-v, 0.0) * dt
			v = move_toward(v, vz, dt * (1.6 if art == ROLLT else 2.6 if vz > v else 5.0)); _px = maxf(0.0, _px + v * dt / _ds); am_boden = 0.0
			var besetzt := art == HEIM and _fest > 1.5 and v < .05 and (_pf.size() - 1 - _px) * _ds < 5.0          # auf seinem Platz steht schon jemand: dann eben dahinter
			if besetzt or _px >= _pf.size() - 1.02:
				if not besetzt: _px = _pf.size() - 1.001
				v = 0.0
				if _nach == LINIE: _umfahren_aus(); art = LINIE; _s = START - BUG; _q = mert_q(); _h = vorn()
				else: art = AB; _t = 0.0; if _fahrer(): n.rider.absteigen(1.4)
			if art == ROLLT or art == HEIM or art == AB:
				i = mini(int(_px), _pf.size() - 2); var re := _rechts(i); var a0 := _aus; _aus_v = move_toward(_aus_v, clampf((_aus_z - _aus) * 2.2, -absf(v) * _schraeg(), absf(v) * _schraeg()), dt * (3.0 + absf(v) * .35)); _aus += _aus_v * dt; var gr := maxf(0.0, (_pf.size() - 1 - _px) * _ds - ENDE_FREI[0 if _nach == LINIE else 1]) * .4; _aus = clampf(_aus, -gr, gr); var p := _pf[i].lerp(_pf[i + 1], _px - i) + re * _aus; var l := lage(p); _s = l.x; _q = l.y; var d := _pf[mini(i + 2, _pf.size() - 1)] - _pf[maxi(0, i - 1)]; var hz := d.normalized() if d.length() > .01 else _h; if v > .15: hz = (hz + re * clampf((_aus - a0) / maxf(v * dt, .001), -1.0, 1.0)).normalized()
				var kr := _h.angle_to(hz) / maxf(v * dt, .02) if v > .2 else 0.0; _h = _h.slerp(hz, 1.0 - exp(-dt * 9.0)).normalized(); _neig = lerpf(_neig, clampf(atan(v * v * clampf(kr, -.4, .4) / 9.81), -.55, .55), 1.0 - exp(-dt * 4.0)); _lenk = lerpf(_lenk, clampf(kr * 1.2, -.5, .5), 1.0 - exp(-dt * 6.0))
		LINIE: v = 0.0; _neig = 0.0; _lenk = lerpf(_lenk, 0.0, 1.0 - exp(-dt * 5.0)); am_boden = 0.0
		RENNT: _renn_takt(dt); am_boden = 0.0
		HAELT: v = 0.0; am_boden = 0.0
	_stand = move_toward(_stand, am_boden, dt / .7); _a = lerpf(_a, clampf((v - v0) / maxf(dt, .001), -9.0, 9.0), 1.0 - exp(-dt * 9.0))
	if art == AB and _t > 1.7: art = STEHT
	_schreib(dt)
func _renn_takt(dt: float) -> void:
	var t0 := los_t; los_t += dt; var los: float = -los_t
	if los > 0.0:                                                                # Finger in der Luft: freund_mert.gd zählt mit derselben Uhr
		var k := 0
		for i in 3: if vor_los(los) >= ZAEHLT[i]: k = i + 1
		if k > _zeichen: _zeichen = k; geste(["drei", "zwei", "eins"][k - 1])
		v = 0.0; return
	if t0 <= 0.0: geste("los")
	var plan_v := (weg(w, los_t - verlust + .04) - weg(w, los_t - verlust)) / .04; var z := mert_q(); if not is_nan(gegner_q): z = clampf(maxf(z, gegner_q + 1.7), z, MITTE + 2.0)          # kommt der Spieler zu nah, macht Mert Platz
	var vor := _auto_vor(z); z = vor.x; _fluss = move_toward(_fluss, clampf(vor.y / maxf(plan_v, .5), 0.0, 1.0), dt * (.7 if vor.y > v else 3.0)); verlust += dt * (1.0 - _fluss)
	var a := weg(w, los_t - verlust); v = plan_v * _fluss; _s = START - BUG + a; _h = vorn()
	var q0 := _q; _q = lerpf(_q, z, 1.0 - exp(-dt * 2.0)); _neig = lerpf(_neig, clampf((_q - q0) / maxf(dt, .001) * .05, -.12, .12), 1.0 - exp(-dt * 5.0))
	if los_t - verlust > w.size() * .5 and v < .05: art = HAELT
var _fluss := 1.0
## Ein Auto vor ihm auf der Strecke: Er zieht rechts daran vorbei, und reicht der Platz nicht, bremst er dahinter ab. x = Spur, y = so schnell darf er (99 = frei)
func _auto_vor(z: float) -> Vector2:
	var o := Vector2(z, 99.0); var l: Array = []
	for a: Array in _autos(START - BUG + weg(w, los_t - verlust), 45.0): if a[0] > -3.5: l.append(a)
	for a: Array in l: if a[1] < o.x + 1.8 and a[1] > MITTE - 3.0 and a[1] + 1.8 <= MITTE + 2.5: o.x = maxf(o.x, a[1] + 1.8)
	for a: Array in l: if a[0] > 0.0 and absf(a[1] - _q) < 1.55 and (absf(a[1] - o.x) < 1.55 or a[0] < 9.0): o.y = minf(o.y, maxf(0.0, a[2]) + sqrt(maxf(0.0, 11.0 * (a[0] - 4.6))))
	return o
## Autos auf der Geraden: [Meter vor s, q, Tempo nach vorn]
func _autos(s: float, weit: float) -> Array:
	var o := []; var l: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	for a: Variant in l.autos() if is_instance_valid(l) and l.has_method("autos") else []:
		var q := lage(Vector2(a.p.x, a.p.z)); if absf(q.x - s) < weit and absf(q.y - MITTE) < 6.0: o.append([q.x - s, q.y, float(a.v) * (a.h as Vector2).dot(vorn())])
	return o
const LOS_NACH := 3.95                                                          ## s vom Beginn des Zählens bis LOS (dazu ein kleiner Zufall)
func vor_los(rest: float) -> float: return LOS_NACH - rest
## Wie schnell darf er, ohne jemanden anzufahren? 99 = frei
func _frei() -> float:
	var hier := punkt(_s, _q); var o := 99.0; if _geist > 0.0: return 1.6          # siehe _umfahren()
	for z: Array in _hindernisse():
		var d: Vector2 = (z[0] as Vector2) - hier; var l := d.dot(_h); var q := absf(d.dot(Vector2(-_h.y, _h.x))); if l > .3 and l < 3.2 + v * 1.1 and q < float(z[1]): o = minf(o, maxf(0.0, (l - 2.6) * .8))
	if o < 1.0 and absf(_aus_z - _aus) > .15 and _naechstes > 2.4: return 1.1          # er kurvt im Schritt drum herum
	return o if o > .25 else 0.0
## Steht etwas auf seinem Weg (abgestelltes Moped, jemand zu Fuß, ein Auto, das nicht weiterfährt), fährt er daran vorbei, lieber links. Steht er schon zu dicht davor, setzt er erst zurück.
## Ist wirklich alles zu, wartet er 10 s und drückt sich dann durch. So kommt er immer nach Hause
const BREIT := Vector2(-3.4, 1.5)                                              ## so weit darf er dabei neben seinen Weg (links, rechts)
const ENDE_FREI := [1.0, 5.0]                                                      ## die letzten Meter fährt er wieder genau auf seinem Weg
var _naechstes := 99.0
## So schräg zieht er hinüber: im Schritt eng, im Fahren nur leicht
func _schraeg() -> float: return 0.0 if v < 0.0 else lerpf(.7, .2, smoothstep(1.5, 7.0, absf(v)))
func _umfahren_aus() -> void: _aus = 0.0; _aus_v = 0.0; _aus_z = 0.0; _fest = 0.0; _geist = 0.0; _zurueck = 0.0; _such = 0.0; _naechstes = 99.0
func _rechts(i: int) -> Vector2: var d := _pf[mini(i + 2, _pf.size() - 1)] - _pf[maxi(0, i - 1)]; d = d.normalized() if d.length() > .01 else _h; return Vector2(-d.y, d.x)
func _umfahren(dt: float) -> void:
	_geist = maxf(0.0, _geist - dt); if _fest > 10.0: _fest = 0.0; _geist = 5.0
	if fertig(): n.collision_layer = (0 if _geist > 0.0 else 8) if _da else 0
	_such -= dt; if _such > 0.0: return
	_such = .15; var l: Array = []; var i := mini(int(_px), _pf.size() - 2); var hier := _pf[i].lerp(_pf[i + 1], _px - i); _naechstes = 99.0
	for z: Array in _hindernisse():
		if float(z[2]) > .6 or float(z[1]) > 1.5 and _fest < 5.0 and _aus_z == 0.0: continue          # was fährt, dem lässt er Zeit. Autos dürfen erst mal warten
		var q: Vector2 = z[0]; if q.distance_to(hier) > 18.0: continue
		var beste := INF; var quer := 0.0; var wo_ := 0.0
		for k in range(maxi(0, int(_px - 3.0 / _ds)), mini(_pf.size() - 1, int(_px + 15.0 / _ds))):
			var e := _pf[k].distance_to(q); if e < beste: beste = e; quer = (q - _pf[k]).dot(_rechts(k)); wo_ = (k - _px) * _ds
		if beste < 5.0 and wo_ > -2.2 and wo_ < 13.0 + v and (_nach == LINIE or (_pf.size() - 1 - _px) * _ds - wo_ > 1.5): l.append([quer, float(z[1]) + .3]); if wo_ > 0.0: _naechstes = minf(_naechstes, punkt(_s, _q).distance_to(q))
	var frei := func(o: float) -> bool: return l.all(func(z: Array) -> bool: return absf(o - float(z[0])) > float(z[1]))
	if l.is_empty() or frei.call(0.0) and (_aus_z == 0.0 or l.is_empty()): _aus_z = 0.0
	elif not frei.call(_aus_z) or _aus_z == 0.0:
		var gut := INF; var ziel := _aus_z; var o := BREIT.x
		while o <= BREIT.y + .01:
			var kost := absf(o - _aus) + (.6 if o > 0.0 else 0.0); if kost < gut and frei.call(o): gut = kost; ziel = o
			o += .2
		_aus_z = ziel if gut < INF else 0.0
	if _aus_z != 0.0 and absf(_aus_z - _aus) > .8 and _naechstes < 2.6 and v < .15 and _fest > .7 and _zurueck <= 0.0 and _px * _ds > 1.8 and _hinten_frei(): _zurueck = 2.2
	elif not _hinten_frei(): _zurueck = 0.0
func _hinten_frei() -> bool:
	var hier := punkt(_s, _q)
	for z: Array in _hindernisse(): var d: Vector2 = (z[0] as Vector2) - hier; var l := -d.dot(_h); if l > .3 and l < 3.4 and absf(d.dot(Vector2(-_h.y, _h.x))) < float(z[1]): return false
	return true
func _hindernisse() -> Array:
	var o := []; if is_instance_valid(Game.player): var p: Vector3 = Game.player.global_position; o.append([Vector2(p.x, p.z), 1.1, absf(float(Game.player.st.speed)) if Game.player.get("st") != null else 0.0])
	if is_instance_valid(Game.fuss) and Game.zu_fuss(): var f: Vector3 = Game.fuss.global_position; o.append([Vector2(f.x, f.z), .9, 0.0])
	for m: Node in get_tree().get_nodes_in_group("mitspieler"): if m != self and m is Node3D and m.is_inside_tree(): o.append([Vector2(m.global_position.x, m.global_position.z), 1.1, (m.get_meta("velocity", Vector3.ZERO) as Vector3).length()])
	var l: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	for a: Variant in l.autos() if is_instance_valid(l) else []:
		if absf(a.p.x - st.transform.origin.x) > 20.0 or absf(a.p.z - st.transform.origin.z) > 20.0: continue
		for u: float in [-1.6, 0.0, 1.6]: o.append([Vector2(a.p.x, a.p.z) + (a.h as Vector2) * u, 1.6, absf(float(a.v))])
	return o
func _schreib(dt: float) -> void:
	var p := punkt(_s, _q); var h0 := Strecke.hoehe(p + _h * .62); var h1 := Strecke.hoehe(p - _h * .62); 
	if dt > 0.0 and absf(h0 - _h0) < .5 and absf(h1 - _h1) < .5: var k := 1.0 - exp(-dt * (14.0 + v * 6.0)); h0 = lerpf(_h0, h0, k); h1 = lerpf(_h1, h1, k)          # rollt weich über den Bordstein
	_h0 = h0; _h1 = h1; var y := (h0 + h1) * .5
	_nick = lerpf(_nick, clampf((_a - 3.2) * .035, 0.0, .11) * smoothstep(.3, 2.0, v), 1.0 - exp(-dt * 7.0)) if dt > 0.0 else 0.0
	var b := Basis(Vector3.UP, atan2(-_h.x, -_h.y)) * Basis(Vector3.RIGHT, atan2(h0 - h1, 1.24)); if _nick > .001: b = b * Basis(Vector3.RIGHT, _nick); y += sin(_nick) * .62
	var kipp := -_neig + _winkel * smoothstep(0.0, 1.0, _stand); b = b * Basis(Vector3.BACK, kipp); st.lean = -kipp; st.pitch = _nick; st.transform = Transform3D(b, Vector3(p.x, y + .01, p.y))
	st.speed = v; st.velocity = Vector3(_h.x, 0, _h.y) * v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - v * dt / .29, TAU); st.steer = _lenk; st.contact_f = _nick < .03; st.contact_r = true; st.pos_f = Vector3(p.x + _h.x * .62, h0, p.y + _h.y * .62); st.pos_r = Vector3(p.x - _h.x * .62, h1, p.y - _h.y * .62)
	var faehrt: bool = art in [ROLLT, RENNT, HEIM, LINIE, HAELT] or art == AUF and _t > 1.2; st.engine_on = faehrt; st.headlight = faehrt; st.throttle = clampf(.12 * v / 6.0 + maxf(_a, 0.0) * .22, 0.0, 1.0) if v > .1 else 0.0; st.load = st.throttle; st.brake_light = _a < -1.0 and v > .3; st.brake_f = clampf(-_a * .12, 0.0, 1.0) if v > .3 else 0.0; st.brake_r = st.brake_f
	st.rpm_max = 9000.0; st.rpm = v * 260.0; st.gear = 1; st.susp_f = .035 + clampf(-_a, 0.0, 6.0) * .004 if _nick < .02 else 0.0; st.susp_r = .045 + clampf(_a, 0.0, 6.0) * .004; st.akku = .8; st.elektro = true
	set_meta("velocity", st.velocity); var auf_str := _da and art != STEHT and art != AB; if auf_str != is_in_group("mitspieler"): add_to_group("mitspieler") if auf_str else remove_from_group("mitspieler")
	if not is_inside_tree(): return
	global_transform = Transform3D(st.transform.basis.orthonormalized(), st.transform.origin)
	if fertig():
		if n.visual: n.visual.parken(_stand > .5)
		n.apply_remote(st); n.global_transform = st.transform; steher.global_position = n.rider.global_position if _fahrer() and n.rider._stehend else st.transform.origin
	else: steher.global_position = st.transform.origin
## Zurück ins Menü: alles weg
func weg_damit() -> void: zeig(false); steht()
