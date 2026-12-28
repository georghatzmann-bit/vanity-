extends SceneTree
## Kamera-Pruefstand. Zwei Arten:
## A) AUFZEICHNUNG (Standard, ohne Stadt, wenige Sekunden): echte Fahrten auf einer kleinen Buehne werden einmal aufgenommen (Lage je Physikschritt)
##    und danach fuer jede Kamera gleich abgespielt, mit 30, 60, 144 und stark schwankenden Bildern je Sekunde.
##      cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_kamera.gd -- --nur=fahrten [--rig=/pfad/camera_rig.gd] [--fahrten=/pfad/x.bin] [--neu] [--m=verfolger] [--f=slalom,kreisel] [--zeilen]
##      --neu nimmt neu auf (nach einer Aenderung an der Lenkung) · --zeilen druckt den Verlauf
##      --nur=verlauf: Tasten druecken wie ein Spieler (halten, tippen, links-rechts) und Bild gegen Moped vergleichen (seit 0.2.2)
##      Bilder: tools/run.sh 960x540 --fixed-fps 60 --script res://dev/test_kamera.gd -- --nur=folge --f=kreisel --out=/pfad/a_ [--rig=...] [--von=2 --bis=9 --anzahl=8]
## B) LIVE in der Stadt: --nur=ruck,wheelie,eingabe,orte,enge  ruck: Runde fahren · wheelie: was ist im Bild · eingabe: Tasten, Pad, Maus · orte: zufaellige Stellen, steckt die Kamera wo drin? · enge: dicht an Hauswaenden
## Rueckgabewert = Zahl der Fehler
const MODI := ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]
const SEITEN := 1.7778
const STRASSE := [-95.5, 625.0, -166.76]       ## gerade, frei, fast eben
const TAKT := 60.0                              ## muss zu physics/common/physics_ticks_per_second passen. Stand bis 26.12. auf 120, da war das Spiel laengst bei 60: alle Aufnahmen liefen hier doppelt so schnell ab
const Buehne := preload("res://dev/kamera_buehne.gd")
var args := {}; var fails := 0; var checks := 0; var G: Node; var ev: Node; var geo: Node; var w: Node3D; var b: RigidBody3D; var rig: Node; var alt := {}

func _initialize() -> void: _run.call_deferred()
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	G = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); load("res://scripts/core/input_setup.gd").setup(); G.fluechtig = true; alt = G.settings.duplicate(true); G.settings = G.default_settings(); G.state = G.new_state(); G.in_menu = false
	var nur: Array = Array(str(args.get("nur", "fahrten")).split(","));
	# Die Freifahrt-Tests brauchen leeren Boden, die Orts-Tests die ganze Stadt: zusammen faehrt das Moped in Haeuser und alles wird rot
	if nur.any(func(n: String) -> bool: return n in ["orte", "enge", "ort"]):
		for n: String in ["ruck", "eingabe"]: if n in nur: nur.erase(n); print("HINWEIS: --nur=%s bitte einzeln starten (uebersprungen)" % n)
	var stadt := nur.any(func(n: String) -> bool: return n in ["ruck", "wheelie", "eingabe", "orte", "enge", "bilder", "ort"])
	var sk: GDScript = load(str(args.get("rig", "res://scripts/camera/camera_rig.gd"))); if sk == null or not sk.can_instantiate(): print("FEHLER Kamera-Skript laesst sich nicht laden"); quit(1); return
	if stadt:
		w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(args.sys).split(",")) if args.has("sys") else ["ground", "buildings", "nature", "props"] if "orte" in nur or "enge" in nur or "ort" in nur else ["ground"])
		b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(G.stock_config("s51")); G.player = b; rig = sk.new(); root.add_child(rig); rig.follow(b)
	else:
		w = Buehne.new(); root.add_child(w); w.baue("folge" in nur); G.world = w; for i in 3: await physics_frame
		await _fahrten_holen(); rig = sk.new(); root.add_child(rig); rig.set_process(false)
	for n: String in nur: print("\n== ", n); var t := Time.get_ticks_msec(); await call("t_" + n); print("   (%.1f s)" % ((Time.get_ticks_msec() - t) * .001))
	G.settings = alt; print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))

# ================================================================== A) Aufzeichnung
const FELDER := ["velocity", "speed", "lean", "pitch", "steer", "throttle", "contact_f", "contact_r", "airborne", "air_time", "wheelie", "stoppie", "crashed", "clutch_kick", "nitro", "surface_r"]
var fahrten := {}
func _fahrten_holen() -> void:
	var pf := str(args.get("fahrten", OS.get_user_data_dir() + "/kamera_fahrten.bin"))
	if FileAccess.file_exists(pf) and not args.has("neu"): fahrten = FileAccess.open(pf, FileAccess.READ).get_var(); return
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(G.stock_config("s51")); G.player = b
	for n: String in Buehne.NAMEN: if not args.has("f") or args.has("neu") and n in str(args.f).split(",") or not FileAccess.file_exists(pf): await _aufnehmen(n)
	for n: String in IDEAL: _ideal(n)
	var f := FileAccess.open(pf, FileAccess.WRITE); f.store_var(fahrten); f.close(); G.player = null; b.queue_free(); b = null; await physics_frame
	print("   aufgenommen: ", pf)

## Ein Fahrer, der einem Weg folgt (verfolgt einen Punkt voraus) und das Tempo haelt
func _aufnehmen(n: String) -> void:
	var weg: PackedVector2Array = Buehne.weg(n); var x0: float = Buehne.ort(n); var a := weg[0]; var r := (weg[1] - weg[0]).normalized()
	var tempo: float = {slalom = 7.5, kreisel = 6.6, kurve = 6.2, bordstein = 5.5, wheelie = 4.0, stoppie = 13.0, gasse = 3.2, landstrasse = 14.5, volllenken = 8.0, rueckwaerts = 0.0, huegel = 13.0, stand = 0.0, sturz = 11.0, mauer = 0.0, pfosten = 7.0}[n]
	var dauer: float = {slalom = 11.0, kreisel = 13.0, kurve = 11.0, bordstein = 9.0, wheelie = 8.0, stoppie = 5.0, gasse = 16.0, landstrasse = 16.0, volllenken = 14.0, rueckwaerts = 7.0, huegel = 11.5, stand = 3.0, sturz = 6.0, mauer = 7.0, pfosten = 9.0}[n]
	if n in ["mauer", "rueckwaerts", "stand"]: a = Vector2(x0, 0.0)
	if b.st.crashed: b.reset_upright(); for i in 5: await physics_frame
	b.drive = {gas = 0.0}; b.teleport(Vector3(a.x, .03, a.y), atan2(-r.x, -r.y)); for i in 40: await physics_frame
	if tempo > 0.0: b.add_impulse(-b.global_basis.z * tempo)
	var i0 := 0; var spur := {x = [], k = n}; for f: String in FELDER: spur[f] = []
	for i in int(dauer * TAKT):
		var t := i / TAKT; var p := Vector2(b.global_position.x, b.global_position.z); var v: float = b.st.speed; var vor := maxf(1.7 if n == "gasse" else 2.6, v * .55)
		while i0 < weg.size() - 2 and weg[i0].distance_to(p) < vor: i0 += 1
		var z := weg[i0] - p; var f := -b.global_basis.z; var w1 := wrapf(z.angle() - Vector2(f.x, f.z).angle(), -PI, PI); var d := {gas = clampf((tempo - v) * .6 + .25, 0.0, 1.0), lenk = clampf(w1 * 2.4, -1.0, 1.0), bremse = clampf((v - tempo - 1.0) * .4, 0.0, .6)}
		match n:
			"wheelie": d.gas = 1.0; d.kupplung = 1.0 if t > 1.0 and t < 1.6 else 0.0; d.hinten = 1.0 if t > 1.5 and float(b.st.pitch) < .66 and t < 5.6 else 0.0; d.bremse = 0.0; if t > 5.6: d.gas = .1
			"stoppie": if t > 1.2: d = {gas = 0.0, vorn = 1.0 if t < 3.0 else 0.0, hinten = -1.0, lenk = 0.0}
			"volllenken": d = {gas = clampf((tempo - v) * .5 + .3, 0.0, 1.0), lenk = 0.0 if t < 1.0 else 1.0 if fmod(t, 4.0) < 2.0 else -1.0}
			"rueckwaerts": d = {gas = 0.0, bremse = 1.0 if t > 1.0 and t < 5.0 else 0.0, lenk = .6 if t > 2.0 else 0.0}
			"stand": d = {gas = 0.0}
			"mauer": d = {gas = 0.0 if t < 2.0 else .6, lenk = 0.0 if t < 3.0 else .5}
			"sturz": d = {gas = 1.0, lenk = 0.0}
		if n == "stoppie": break
		b.drive = d; await physics_frame
		spur.x.append(b.global_transform); for q: String in FELDER: spur[q].append(b.st.get(q))
	if n == "stoppie": _stoppie(spur, x0)
	fahrten[n] = spur; print("   aufgenommen %-12s %4.1f s  Tempo %4.1f m/s, Schraeglage %2.0f°, Neigung %3.0f..%2.0f°%s" % [n, dauer, (spur.speed as Array).max(), rad_to_deg((spur.lean as Array).map(func(q: float) -> float: return absf(q)).max()), rad_to_deg((spur.pitch as Array).min()), rad_to_deg((spur.pitch as Array).max()), "  STURZ" if true in spur.crashed else ""])

## Stoppie nach Drehbuch (rechnerisch, damit er unabhaengig von der Physik immer gleich ist): 12 m/s, voll vorn bremsen, Hinterrad steigt auf 48 Grad, ausrollen, absetzen
func _stoppie(spur: Dictionary, x0: float) -> void:
	var z := 0.0; var v := 12.0
	for i in int(6.0 * TAKT):
		var t := i / TAKT; if t > 1.0 and t < 2.9: v = maxf(v - 5.4 / TAKT, 1.6)
		z -= v / TAKT; var w1 := -.84 * smoothstep(1.05, 1.9, t) * (1.0 - smoothstep(2.9, 3.5, t)); var bas := Basis(Vector3.RIGHT, w1); var o := Vector3(x0, .31, z - .62) - bas * Vector3(0, .31, -.62)
		var f := {velocity = Vector3(0, 0, -v), speed = v, lean = 0.0, pitch = w1, steer = 0.0, throttle = 0.0, contact_f = true, contact_r = w1 > -.01, airborne = false, air_time = 0.0, wheelie = false, stoppie = w1 < -.05, crashed = false, clutch_kick = 0.0, nitro = 0.0, surface_r = "asphalt"}
		spur.x.append(Transform3D(bas, o)); for q: String in FELDER: spur[q].append(f[q])

## Saubere Fahrten nach Drehbuch: ein Moped, das sofort und ohne Pendeln tut, was man lenkt. So laesst sich die Kamera beurteilen, egal wie die Lenkung gerade eingestellt ist.
## Fahrlinie weich (0,25 s), Schraeglage passend zum Tempo, dazu feine Bodenwellen (4 mm, 0,3 Grad)
const IDEAL := {slalom = 7.5, kreisel = 6.6, kurve = 6.2, gasse = 3.4, landstrasse = 14.5, volllenken = 8.0, pfosten = 7.0}
func _ideal(n: String) -> void:
	var v: float = IDEAL[n]; var spur := {x = [], k = n}; for f: String in FELDER: spur[f] = []
	var ds := v / TAKT; var ka: Array[float] = []; var p := Vector2.ZERO; var g0 := 0.0
	if n == "volllenken":                                              # 1 s gerade, dann 2 s voll rechts, 2 s voll links, 0,8 s Antippen ...
		p = Vector2(Buehne.ort(n), 20.0); var kr := 9.81 * tan(deg_to_rad(40.0)) / (v * v)
		for i in int(14.0 * TAKT): 
			var t := i / TAKT; var a := 0.0
			if t < 9.0 and t > 1.0: a = -kr if fmod(t - 1.0, 4.0) < 2.0 else kr
			elif t > 9.0 and t < 12.5: a = -kr if fmod(t, 1.6) < .4 else (kr if fmod(t, 1.6) > .8 and fmod(t, 1.6) < 1.2 else 0.0)
			ka.append(a)
	else:
		var weg: PackedVector2Array = Buehne.weg(n); var q := PackedVector2Array(); var i0 := 0; var rest := 0.0
		while i0 < weg.size() - 1:
			var l := weg[i0].distance_to(weg[i0 + 1]); if rest > l: rest -= l; i0 += 1; continue
			q.append(weg[i0].lerp(weg[i0 + 1], rest / maxf(l, .001))); rest += ds
		for lauf in 2:                                                  # Ecken der Linie abrunden, etwa 2 m
			var u := q.duplicate(); var br := int(1.0 / ds); for i in range(br, q.size() - br): var su := Vector2.ZERO; for k in range(-br, br + 1, 4): su += q[i + k]; u[i] = su / float(range(-br, br + 1, 4).size())
			q = u
		p = q[0]; g0 = atan2(-(q[8] - q[0]).x, -(q[8] - q[0]).y); var gi := g0; var w := int(.6 / ds)
		for i in q.size() - 1: var j := mini(i + w, q.size() - 1); var k := maxi(i - w, 0); var d := q[j] - q[k]; var neu := gi + wrapf(atan2(-d.x, -d.y) - gi, -PI, PI); ka.append((neu - gi) / ds); gi = neu
	for lauf in 3:                                                      # Kruemmung glaetten: so schnell kann ein Mensch lenken
		var u: Array[float] = []; var br := int(.05 * TAKT); var su := 0.0
		for i in ka.size() + br: su += ka[i] if i < ka.size() else 0.0; su -= ka[i - 2 * br - 1] if i - 2 * br - 1 >= 0 else 0.0; if i >= br: u.append(su / (2 * br + 1))
		ka = u
	var gier := g0; var ph := 0.0; var bo: Node = w.sys.ground
	for i in mini(ka.size(), int(16.0 * TAKT)):
		gier += ka[i] * ds; var ri := Vector3(-sin(gier), 0, -cos(gier)); p += Vector2(ri.x, ri.z) * ds; ph += ds; var lean := atan(-ka[i] * v * v / 9.81); var y := .004 * sin(ph * 1.7) * sin(ph * .6) + .0015 * sin(ph * 9.0)
		var bas := Basis(Vector3.UP, gier) * Basis(Vector3.RIGHT, .005 * sin(ph * 4.0 + 1.0)) * Basis(Vector3.BACK, -lean); var f := {velocity = ri * v, speed = v, lean = lean, pitch = .005 * sin(ph * 4.0 + 1.0), steer = 0.0, throttle = .3, contact_f = true, contact_r = true, airborne = false, air_time = 0.0, wheelie = false, stoppie = false, crashed = false, clutch_kick = 0.0, nitro = 0.0, surface_r = "asphalt"}
		spur.x.append(Transform3D(bas, Vector3(p.x, bo.ground_y(p.x, p.y) + y, p.y))); for q: String in FELDER: spur[q].append(f[q])
	fahrten[n + "_ideal"] = spur

class Puppe extends Node3D:                                ## steht an Stelle des Mopeds: gibt die aufgezeichnete Lage zurueck, zwischen den Schritten gemischt wie im Spiel
	var st: Variant; var rider: Variant = null; var visual: Variant = null; var p := {}; var s: Dictionary
	func setze(t: float) -> void:
		var f := clampf(t * TAKT, 0.0, s.x.size() - 1.001); var i := int(f); global_transform = (s.x[i] as Transform3D).interpolate_with(s.x[i + 1], f - i); for q: String in FELDER: st.set(q, s[q][i + 1])
	func dauer() -> float: return (s.x.size() - 2) / TAKT

# ------------------------------------------------------------------ Abspielen und messen
## Bildzeiten: feste Rate oder "wild" (zwischen 1/144 und 1/20 s, ruckelnder Rechner). Alle treffen sich alle 1/6 s, damit man vergleichen kann
func zeiten(art: String, dauer: float) -> Array:
	var l := []; var t := 0.0; var r := RandomNumberGenerator.new(); r.seed = 4; var fest := 0.0 if art == "wild" else 1.0 / float(art)
	while t < dauer:
		var n := (floorf(t * 6.0 + .01) + 1.0) / 6.0; var d := fest if fest > 0.0 else r.randf_range(1.0 / 144.0, 1.0 / 20.0); if n - t - d < .004: d = n - t
		l.append(d); t += d
	return l
func spiele(n: String, m: String, art: String) -> Array:
	var pu := Puppe.new(); pu.s = fahrten[n]; pu.st = load("res://scripts/bike/bike_state.gd").new(); root.add_child(pu); pu.setze(0.0); G.player = pu; rig.mode = "verfolger"; rig.follow(pu); rig._r.seed = 5; rig.mode = m; rig.schnitt(); var l := []; var t := 0.0; rig._process(1.0 / 60.0)
	var innen := m in ["helm", "lenker"]; if innen: modell(); pu.visual = _modell.visual; pu.rider = _modell.rider; modell_setzen(pu, .016); rig.schnitt(); rig._process(1.0 / 60.0)
	for d: float in zeiten(art, pu.dauer() - .2):
		t += d; pu.setze(t); if innen: modell_setzen(pu, d)
		rig._process(d); var c: Camera3D = rig.cam; l.append({t = t, d = d, c = c.global_transform, fov = c.fov, near = c.near, x = pu.global_transform, v = pu.st.velocity, lean = pu.st.lean, pitch = pu.st.pitch, luft = pu.st.airborne, sturz = pu.st.crashed, sp = pu.st.speed})
	rig.bike = null; G.player = null; root.remove_child(pu); pu.free(); return l
func bildpunkt(s: Dictionary, p: Vector3) -> Vector3: var q: Vector3 = (s.c as Transform3D).affine_inverse() * p; var h := tan(deg_to_rad(s.fov) * .5); return Vector3(q.x / (maxf(-q.z, .001) * h * SEITEN), q.y / (maxf(-q.z, .001) * h), -q.z)
func gier(v: Vector3) -> float: return atan2(-v.x, -v.z)
## Wie oft kehrt eine Kurve um (nur Ausschlaege ab "ab")
func umkehr(l: Array, ab: float) -> int:
	var n := 0; var ri := 0; var ho: float = l[0]; var ti: float = l[0]
	for x: float in l:
		ho = maxf(ho, x); ti = minf(ti, x)
		if ri >= 0 and ho - x > ab: n += int(ri != 0); ri = -1; ti = x; ho = x
		elif ri <= 0 and x - ti > ab: n += int(ri != 0); ri = 1; ho = x; ti = x
	return n
func quant(l: Array, q: float) -> float: var k := l.duplicate(); k.sort(); return k[clampi(int(k.size() * q), 0, k.size() - 1)] if not k.is_empty() else 0.0
func rms3(l: Array, dt: float) -> float:              ## dritte Ableitung, quadratisches Mittel
	var s := 0.0; var n := 0; for i in range(3, l.size()): var j: float = (l[i] - 3.0 * l[i - 1] + 3.0 * l[i - 2] - l[i - 3]) / (dt * dt * dt); s += j * j; n += 1
	return sqrt(s / maxi(n, 1))
func auswerten(l: Array) -> Dictionary:
	var e := {reihe = [], nach = 0.0, ort = 0.0, blick = [], schub = [], unten = [], oben = [], quer = [], roll = 0.0, rollen = 0.0, lean = 0.0, fov = [999.0, 0.0], ab = [], boden = 9.0, wand = 0, sprung = 0.0, near = 0}; var gc := []; var gn := []; var n0 := 0.0; var gm := []; var hc := []; var hm := []; var y0 := 0.0; var m0 := 0.0; var vor := {}; var dv := 0.0; var raum := w.get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .05; q.shape = ku; q.collision_mask = 3; var dalt := 0.0
	for i in l.size():
		var s: Dictionary = l[i]; var c: Transform3D = s.c; var x: Transform3D = s.x; var yc := gier(-c.basis.z)
		# Fahrtrichtung aus dem wirklich gefahrenen Weg (0,1 s um den Augenblick), nicht aus dem Tempo-Vektor des Mopeds: der zittert
		var weg: Vector3 = (l[mini(i + 3, l.size() - 1)].x as Transform3D).origin - (l[maxi(i - 3, 0)].x as Transform3D).origin; var ym := gier(weg) if Vector2(weg.x, weg.z).length() > .2 and float(s.sp) > 0.0 else gier(-x.basis.z)
		if not vor.is_empty(): yc = y0 + wrapf(yc - y0, -PI, PI); ym = m0 + wrapf(ym - m0, -PI, PI)
		gn.append(rad_to_deg(n0 + wrapf(gier(-x.basis.z) - n0, -PI, PI))); n0 = deg_to_rad(gn[-1]); gc.append(rad_to_deg(yc)); gm.append(rad_to_deg(ym)); hc.append(c.origin.y); hm.append(x.origin.y); var p := bildpunkt(s, x * Vector3(0, .31, .62) + Vector3.UP * .4); var u := bildpunkt(s, x * Vector3(0, .02, .62)); var k := bildpunkt(s, x * Vector3(0, 1.6, .2)); e.unten.append(u.y); e.oben.append(k.y); e.quer.append(p.x * 50.0)
		var a := x.origin.distance_to(c.origin); e.ab.append(a); e.fov = [minf(e.fov[0], s.fov), maxf(e.fov[1], s.fov)]; if float(s.near) > .3: e.near += 1
		if not vor.is_empty() and s.t > .6:
			var pa: Vector3 = vor.p; e.schub.append(Vector2((p.x - pa.x) * 50.0, (p.y - pa.y) * 50.0 / SEITEN).length() / (float(s.d) * 60.0)); dv = lerpf(dv, (ym - m0) / float(s.d), .15)
			if absf(dv) > .30 and not s.luft and not s.sturz and float(s.sp) > 2.0:
				var na := rad_to_deg(wrapf(ym - yc, -PI, PI)) * signf(dv); e.wo = [s.t, x.origin.round()] if na > e.nach else e.get("wo", []); e.nach = maxf(e.nach, na); e.blick.append(-na); (e.reihe as Array).append([s.t, na, ym, gier(-x.basis.z), yc, dv, s.sp]); e.ort = maxf(e.ort, rad_to_deg(wrapf(ym - gier(x.origin - c.origin), -PI, PI)) * signf(dv))
			e.sprung = maxf(e.sprung, absf(a - dalt)); if not s.sturz: e.rollen = maxf(e.rollen, absf(asin(clampf(c.basis.x.y, -1, 1)))); e.lean = maxf(e.lean, absf(float(s.lean)))
		q.transform = Transform3D(Basis(), c.origin); if raum and not raum.intersect_shape(q, 1).is_empty(): e.wand += 1
		e.boden = minf(e.boden, c.origin.y - float(w.sys.ground.ground_y(c.origin.x, c.origin.z))); vor = {p = p}; y0 = yc; m0 = ym; dalt = a
	var sek: float = l[-1].t; var d: float = l[1].d; e.pendel = maxf(0.0, umkehr(gc, .5) - umkehr(gm, .5)) / sek; e.pend_k = umkehr(gc, .5) / sek; e.pend_m = umkehr(gn, .5) / sek; e.pendel_x = umkehr(e.quer, .5) / sek; e.huepf = umkehr(hc, .012) / sek; e.huepf_m = umkehr(hm, .012) / sek; e.ruck_g = rms3(gc, d); e.ruck_h = rms3(hc, d); e.sek = sek; e.roll = e.rollen / maxf(e.lean, .05) if float(e.lean) > .15 else 0.0; return e
## Vorgabe 0.2.2: ruhig dahinter, zieht weich nach. Darum darf der Blick in ganz engen Kurven (Radius 3 bis 5 m) bis 28 Grad hinter dem gefahrenen Weg bleiben (rund 10 davon laeuft allein das Hinterrad innen nach); in 0.2.1 waren 14 verlangt, das ging nur mit Vorausschauen, und genau das riss das Bild mit. Dafuer jetzt streng: Ruck beim Drehen, Pendeln, Verschiebung, Horizont
## 27.12.: 28 -> 36 Grad (zwischendurch 41). Die Kamera soll in Ecken hoechstens 40 Grad/s schwenken (vorher 44, E Ride 67: zu hektisch). In Radien von 3 bis 5 m dreht die Nase aber 60 bis 80 Grad/s, dann bleibt der Blick eben etwas zurueck. Seit die Grenze gleitend mitwaechst (FOLGE_MEHR), sind es hoechstens 34 Grad zum gefahrenen Weg, die Nase steht gut im Bild (halbes Bild 43 Grad). Ruck 1300 -> 1500: volllenken_ideal dreht aus dem Nichts mit voller Rate, das kann kein Moped
const RUHIG := ["slalom", "kreisel", "kurve", "bordstein", "landstrasse", "huegel", "gasse", "stand", "pfosten", "volllenken"]
func t_fahrten() -> void:
	G.settings.zeitlupe = false; var ms: Array = Array(str(args.get("m", "verfolger")).split(",")); var fs: Array = Array(str(args.f).split(",")) if args.has("f") else IDEAL.keys().map(func(q: String) -> String: return q + "_ideal") + Buehne.NAMEN; var arten := ["30", "144", "wild"]; if args.has("shake"): G.settings.shake = float(args.shake)
	for m: String in ms:
		var innen_m := m in ["helm", "lenker"]; if innen_m and not args.has("f"): fs = ["kreisel_ideal", "volllenken_ideal", "landstrasse_ideal", "bordstein", "wheelie", "stoppie"]; arten = ["30", "wild"]
		print("  -- %s   (Nachlauf Grad: Blick / Ort · Blick in die Kurve Mittel · Bildverschiebung %% Breite je 1/60 s: max / 99%% · Rad unten, Kopf oben im Bild -1..1 · quer %% · Ruck Drehen Grad/s3, Hoehe m/s3 · Umkehr je s: Blick mehr als Moped / quer / Hoehe (Moped))" % m)
		for n: String in fs:
			var l := spiele(n, m, "60"); var e := auswerten(l); var bl := 0.0; for q: float in e.blick: bl += q / maxi(e.blick.size(), 1)
			var ab: Array = e.ab; var smax: float = (e.schub as Array).max(); var u99 := quant(e.unten, .98); var text := "Nachlauf %4.1f/%4.1f Mittel %5.1f | Schub %.2f/%.2f | Rad %.2f..%.2f Kopf %.2f | quer %.1f..%.1f | Ruck %5.0f %4.0f | Umkehr %.1f %.1f %.1f(%.1f) | Abst %.2f..%.2f Fov %.0f..%.0f Rollen %.0f%%%s%s" % [e.nach, e.ort, bl, smax, quant(e.schub, .99), (e.unten as Array).min(), u99, (e.oben as Array).max(), (e.quer as Array).min(), (e.quer as Array).max(), e.ruck_g, e.ruck_h, e.pendel, e.pendel_x, e.huepf, e.huepf_m, ab.min(), ab.max(), e.fov[0], e.fov[1], e.roll * 100.0, "  IN DER WAND %d" % e.wand if e.wand else "", "  freigeschnitten %d" % e.near if e.near else ""]
			var gut: bool = (innen_m or smax <= 12.0) and (e.wand == 0 or n.begins_with("pfosten")) and e.boden > .08
			var ri := n.trim_suffix("_ideal"); if m == "verfolger" and ri in RUHIG: gut = gut and e.nach <= (36.0 if ri in ["slalom", "kreisel", "kurve", "gasse", "pfosten", "volllenken"] else 14.0) and smax <= .9 and e.pendel <= .2 and e.ruck_g < 1500.0 and e.roll <= .18 and float(e.unten.min()) > (-1.2 if ri == "gasse" else -1.0) and u99 < -.30 and float(e.oben.max()) < .55
			elif m in ["verfolger", "nah", "tief", "seite"]: gut = gut and smax <= (12.0 if n == "sturz" else 6.0 if ri == "gasse" else 3.0) and e.pendel <= .6
			if innen_m: text = text.get_slice("|", 0) + "| Ruck %5.0f %4.0f | Umkehr %.1f Hoehe %.1f(%.1f) | Fov %.0f..%.0f Rollen %.0f%%" % [e.ruck_g, e.ruck_h, e.pendel, e.huepf, e.huepf_m, e.fov[0], e.fov[1], e.roll * 100.0]
			ok("%-17s" % n, gut, text)
			if args.has("um"):
				var gr := quant((e.blick as Array).map(func(q: float) -> float: return -q), .95); print("        groesster Nachlauf bei %s, 95 %% %.1f" % [e.get("wo"), gr])
				for z: Array in e.reihe: if e.has("wo") and absf(z[0] - e.wo[0]) < 1.0 and int(roundf(z[0] * 60.0)) % 6 == 0: print("        t %.2f Nachlauf %5.1f | Weg %.1f Nase %.1f Blick %.1f | dreht %.0f Grad/s, %.1f m/s" % [z[0], z[1], rad_to_deg(z[2]), rad_to_deg(z[3]), rad_to_deg(z[4]), rad_to_deg(z[5]), z[6]])
			var weit := []; for a: String in arten:
				var l2 := spiele(n, m, a); var cut := -9.0; var war := Vector3.INF; var dp := 0.0; var dw := 0.0; var j := 0; var wann := 0.0
				for s: Dictionary in l:
					var wo_: Vector3 = (s.x as Transform3D).origin; if war != Vector3.INF and war.distance_to(wo_) > 1.0: cut = s.t      # nach dem Sturz zurueckgesetzt: Zwischen zwei Aufnahmebildern liegt dann bei anderer Bildrate ein erfundener Ort mitten auf dem Weg. Den gibt es im Spiel nicht, darum hier kurz nicht vergleichen
					war = wo_; if s.t - cut < 1.2 or innen_m and s.t < .9: continue      # am Lenker setzt sich die Figur am Anfang erst hin
					if absf(s.t * 6.0 - roundf(s.t * 6.0)) > .002: continue
					while j < l2.size() - 1 and float(l2[j].t) < float(s.t) - .0005: j += 1
					if absf(float(l2[j].t) - float(s.t)) < .001: var dd := (l2[j].c as Transform3D).origin.distance_to((s.c as Transform3D).origin); wann = s.t if dd > dp else wann; dp = maxf(dp, dd); dw = maxf(dw, rad_to_deg(Quaternion((s.c as Transform3D).basis.orthonormalized()).angle_to(Quaternion((l2[j].c as Transform3D).basis.orthonormalized()))))
				weit.append([a, dp * 100.0, dw, wann])
			var hart := n in ["sturz", "stoppie", "mauer"] or n.begins_with("gasse") and m in ["tief", "seite"]; ok("   gleich bei jeder Bildrate", weit.all(func(q: Array) -> bool: return q[1] < (45.0 if hart else 15.0) and q[2] < (15.0 if hart else 2.5 if n == "volllenken" else 1.6)), "  ".join(weit.map(func(q: Array) -> String: return "%s/s: %.1f cm %.2f Grad (bei %.1f s)" % q)))
			if args.has("zeilen"): for i in range(0, l.size(), int(args.get("jedes", "15"))): var s: Dictionary = l[i]; print("      t %.2f v %4.1f neig %4.0f lean %4.0f | Lage %s Blick %s Fahrt-Gier %.1f Nase %.1f Ort %.1f Rate %.1f fov %.1f near %.2f | Rad %s" % [s.t, s.sp, rad_to_deg(s.pitch), rad_to_deg(s.lean), ((s.x as Transform3D).affine_inverse() * (s.c as Transform3D).origin).snapped(Vector3.ONE * .01), ((s.c as Transform3D).basis.get_euler() * 57.3).snapped(Vector3.ONE * .1), rad_to_deg(gier(s.v)), rad_to_deg(gier(-(s.x as Transform3D).basis.z)), rad_to_deg(gier((s.x as Transform3D).origin - (s.c as Transform3D).origin)), rad_to_deg(wrapf(gier(s.v) - gier(l[maxi(i - 3, 0)].v), -PI, PI)) / maxf(float(s.t) - float(l[maxi(i - 3, 0)].t), .01), s.fov, s.near, bildpunkt(s, (s.x as Transform3D) * Vector3(0, .02, .62)).snapped(Vector3.ONE * .01)])

## Bilderfolge einer Fahrt auf der Buehne, mit echtem Moped und Fahrer: --f=kreisel_ideal --m=verfolger --von=2 --bis=6 --anzahl=8 --out=/pfad/a_
var _modell: Node3D
func modell() -> void:
	if _modell: return
	_modell = load("res://scripts/bike/bike.gd").new(); root.add_child(_modell); _modell.setup(G.stock_config(str(args.get("moped", "s51")))); _modell.set_remote(true); _modell.set_process(false); _modell.collision_layer = 0
func modell_setzen(pu: Node3D, d: float) -> void:
	_modell.global_transform = pu.global_transform; pu.st.transform = pu.global_transform; pu.st.steer = lerpf(pu.st.steer, clampf(-pu.st.lean * .12, -.3, .3), 1.0 - exp(-d * 13.4)); pu.st.wheel_f -= pu.st.speed / .31 * d; pu.st.wheel_r = pu.st.wheel_f
	for n: Variant in [_modell.visual, _modell.rider]: if n: n.update_state(pu.st, d)
## Fuer die Bilderfolge reichen schlichte Farben: ohne Grafikkarte dauert das Vorbereiten der echten Lack-Shader sonst viele Minuten (--echt laesst alles, wie es ist)
var _schlicht := {}
func schlicht(n: Node) -> void:
	if n is SubViewport: n.render_target_update_mode = SubViewport.UPDATE_ONCE
	if n is GPUParticles3D or n is CPUParticles3D or n is Decal or n is Light3D and n != _sonne: n.visible = false
	if n is MeshInstance3D and n.mesh:
		for i in n.mesh.get_surface_count(): var alt: Material = n.get_active_material(i); if not alt in _schlicht.values(): n.set_surface_override_material(i, _stoff(alt))
		if n.material_override: n.material_override = _stoff(n.material_override)
		n.material_overlay = null
	elif n is GeometryInstance3D and not n is MeshInstance3D: n.visible = false
	for c in n.get_children(): schlicht(c)
func _stoff(alt: Material) -> Material:
	if alt in _schlicht: return _schlicht[alt]
	var m := StandardMaterial3D.new(); m.roughness = .6; m.albedo_color = Color(.35, .35, .37); m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.albedo_texture = _weiss()
	if alt is BaseMaterial3D:
		m.albedo_color = alt.albedo_color; m.albedo_color.a = 1.0; if alt.albedo_texture: m.albedo_texture = alt.albedo_texture
	elif alt is ShaderMaterial and alt.shader:
		for u: Dictionary in alt.shader.get_shader_uniform_list():
			var w1: Variant = alt.get_shader_parameter(u.name); w1 = RenderingServer.shader_get_parameter_default(alt.shader.get_rid(), u.name) if w1 == null else w1
			if args.has("farben"): print("      ", alt.shader.resource_path.get_file(), " ", u.name, " ", w1)
			if w1 is Color and w1.a > 0.0: m.albedo_color = Color(w1.r, w1.g, w1.b); break
	_schlicht[alt] = m; return m
var _weiss_t: ImageTexture
func _weiss() -> Texture2D:
	if _weiss_t == null: var im := Image.create(4, 4, false, Image.FORMAT_RGBA8); im.fill(Color.WHITE); _weiss_t = ImageTexture.create_from_image(im)
	return _weiss_t
var _sonne: DirectionalLight3D
func t_folge() -> void:
	G.settings.zeitlupe = false; modell(); if not args.has("echt"): schlicht(_modell)
	physics_interpolation = false; rig.set_process(false); _modell.set_physics_process(false); _modell.freeze = true          # sonst laeuft das Bild des Mopeds der Kamera davon
	if args.has("shake"): G.settings.shake = float(args.shake)
	var e := Environment.new(); var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(.25, .45, .75); pm.sky_horizon_color = Color(.70, .78, .86); pm.ground_horizon_color = Color(.60, .66, .70); sky.sky_material = pm; e.sky = sky; e.background_mode = Environment.BG_SKY; e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; var we := WorldEnvironment.new(); we.environment = e; root.add_child(we)
	var so := DirectionalLight3D.new(); so.rotation = Vector3(-.85, .6, 0); so.light_energy = 1.6; so.shadow_enabled = true; so.directional_shadow_max_distance = 40.0; _sonne = so; root.add_child(so)
	print("   Buehne steht nach %d ms" % Time.get_ticks_msec())
	# Ein Lauf, viele Folgen: --bilder=neu:kurve:verfolger:3.6:5.4:8,alt:kurve:verfolger:3.6:5.4:8 (alt = Kamera aus --altrig)
	var liste := []; for q: String in str(args.get("bilder", "")).split(",", false): liste.append(q.split(":"))
	if liste.is_empty(): for f: String in str(args.f).split(","): for m2: String in str(args.get("m", "verfolger")).split(","): liste.append(["neu", f, m2, args.get("von", "0"), args.get("bis", "99"), args.get("anzahl", "8")])
	var beide := {neu = rig}; if args.has("altrig"): var ar: Node = load(str(args.altrig)).new(); root.add_child(ar); ar.set_process(false); beide.alt = ar
	for a: Array in liste:
		if true:
			var n := str(a[1]); var m := str(a[2]); rig = beide[a[0]]; if not args.has("shake"): G.settings.shake = .7 if a[0] == "alt" else .25
			var pu := Puppe.new(); pu.s = fahrten[n]; pu.st = load("res://scripts/bike/bike_state.gd").new(); pu.visual = _modell.visual; pu.rider = _modell.rider; root.add_child(pu); pu.setze(0.0); G.player = pu; rig.mode = "verfolger"; rig.follow(pu); rig._r.seed = 5; rig.mode = m; rig.schnitt(); modell_setzen(pu, .016); rig._process(1.0 / 60.0); rig.cam.make_current()
			var von := float(a[3]); var bis := minf(float(a[4]), pu.dauer() - .1); var za := int(a[5]); var k := 0; var t := 0.0; root.disable_3d = true
			while k < za:
				t += 1.0 / 60.0; pu.setze(t); modell_setzen(pu, 1.0 / 60.0); rig._process(1.0 / 60.0); var ziel := lerpf(von, bis, float(k) / maxf(za - 1, 1))
				if t < ziel: if int(t * 60.0) % 12 == 0: await process_frame
				if t < ziel: continue
				if not args.has("echt"): schlicht(_modell)
				root.disable_3d = false; var c0: Transform3D = rig.cam.global_transform; for i in 3: await process_frame
				var neben: float = (_modell.visual as Node3D).get_global_transform_interpolated().origin.distance_to(pu.global_position); var ab: float = rig.cam.global_position.distance_to(pu.global_position); print("   Moped neben Soll %.3f m, Kamera verschoben %.3f m, Abstand %.2f m" % [neben, c0.origin.distance_to(rig.cam.global_position), ab])
				if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s%s_%s_%s_%d.png" % [args.get("out", "/tmp/kam_"), a[0], n, m, k])
				print("   %d ms" % Time.get_ticks_msec()); print("   %s %s %s %d  t %.2f  v %.1f  Neigung %.0f  Schraeglage %.0f" % [a[0], n, m, k, t, pu.st.speed, rad_to_deg(pu.st.pitch), rad_to_deg(pu.st.lean)]); root.disable_3d = true; k += 1
			root.disable_3d = false; rig.bike = null; G.player = null; root.remove_child(pu); pu.free()

# ================================================================== B) Live in der Stadt
# ------------------------------------------------------------------ Helfer
func stelle(x: float, z: float, grad: float, v := 0.0) -> void:
	if b.st.crashed: b.reset_upright(); await bilder(5)
	var gr: Node = w.sys.ground; var p := Vector3(x, geo.height(x, z), z); gr.ensure_collision(p, 90.0); p.y = gr.ground_y(p.x, p.z, p.y) + .05; b.teleport(p, deg_to_rad(grad)); b.drive = {gas = 0.0}
	for i in 4: await physics_frame
	if v > 0.0: b.add_impulse(-Basis(Vector3.UP, deg_to_rad(grad)).z * v)
## Die Serien-S51 huepft vorn nur kurz hoch. Fuer lange Wheelies nimmt der Test die 90er mit offenem Auspuff
func stark(an := true) -> void:
	var c: Dictionary = G.stock_config("s51")
	if an:
		for id: String in load("res://dev/test_physik.gd").SETS.neunz: c.parts[G.part(id).slot] = id
	b.setup(c); G.player = b; rig.follow(b); await bilder(3)
func bilder(n: int) -> void: for i in n: await process_frame
func lage() -> Transform3D: return b.get_global_transform_interpolated()
## Wo liegt ein Weltpunkt im Bild? x, y = -1..1 (Rand), z = Abstand nach vorn (negativ = hinter der Kamera)
func im_bild(p: Vector3) -> Vector3:
	var c: Camera3D = rig.cam; var q := c.global_transform.affine_inverse() * p; var h := tan(deg_to_rad(c.fov) * .5); return Vector3(q.x / (maxf(-q.z, .001) * h * SEITEN), q.y / (maxf(-q.z, .001) * h), -q.z)
func drin(p: Vector3, rand := 1.0) -> bool: var q := im_bild(p); return q.z > 0.0 and absf(q.x) <= rand and absf(q.y) <= rand
func rad_v() -> Vector3: return lage() * (Vector3(0, .31, -.62))
func rad_h() -> Vector3: return lage() * (Vector3(0, .31, .62))
func kopf() -> Vector3: return lage() * Vector3(0, 1.55, .32)
## Abstand der Kamera zu Koerper und Kopf des Fahrers als Kapseln
func koerper_abstand() -> float:
	var x := lage(); var c: Vector3 = rig.cam.global_position; var d := 9.0; var l := [[Vector3(0, .78, .36), Vector3(0, 1.30, .22), .20], [Vector3(0, 1.30, .22), Vector3(0, 1.52, .18), .15]]
	for k: Array in l: d = minf(d, Geometry3D.get_closest_point_to_segment(c, x * (k[0] as Vector3), x * (k[1] as Vector3)).distance_to(c) - float(k[2]))
	return d

## Misst Spruenge: Aenderung der Bewegung von Bild zu Bild (gleichmaessige Fahrt = 0)
class Ruck:
	var p := []; var q := []; var o := []; var max_p := 0.0; var max_r := 0.0; var pm := 0.0; var wo_p := 0; var wo_r := 0; var alle_p := []; var alle_r := []
	func neu() -> void: p.clear(); q.clear(); o.clear()
	func dazu(c: Transform3D, moped: Vector3, i: int) -> void:
		p.append(c.origin); q.append(Quaternion(c.basis.orthonormalized())); o.append(moped)
		if p.size() > 3: p.pop_front(); q.pop_front(); o.pop_front()
		if p.size() < 3: return
		var dp: float = ((p[2] - p[1]) - (p[1] - p[0])).length(); var r := rad_to_deg(((q[2] * q[1].inverse()) * (q[1] * q[0].inverse()).inverse()).get_angle()); if r > 180.0: r = 360.0 - r
		pm = maxf(pm, ((o[2] - o[1]) - (o[1] - o[0])).length())
		alle_p.append(dp); alle_r.append(r)
		if dp > max_p: max_p = dp; wo_p = i
		if r > max_r: max_r = r; wo_r = i
	func text() -> String: alle_p.sort(); alle_r.sort(); var n := alle_p.size(); return "Ort max %.1f cm (Bild %d, 99%% %.1f, Moped selbst %.1f), Drehung max %.2f° (Bild %d, 99%% %.2f)" % [max_p * 100, wo_p, alle_p[int(n * .99)] * 100 if n else 0.0, pm * 100, max_r, wo_r, alle_r[int(n * .99)] if n else 0.0]

# ------------------------------------------------------------------ Verlauf beim Lenken mit der Tastatur (Vorgabe 0.2.2: ruhig dahinter, zieht weich nach)
## Taste an, halten, los · Tipper · Links-Rechts: Das Bild dreht nie schneller als das Moped, eilt beim Tippen nicht voraus, pendelt nicht nach, und der Horizont legt sich nur ganz leicht mit. --m=verfolger,nah --zeilen zeigt den Verlauf
func t_verlauf() -> void:
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(G.stock_config("s51")); b.assist = .6; b.motor.auto = true; G.player = b; rig.set_process(true); G.settings.zeitlupe = false; var x0: float = Buehne.ort("volllenken")
	var faelle := {halten = [[1.6, 1.0], [1.6, 0.0]], tipp_100 = [[.1, 1.0], [1.5, 0.0]], tipp_200 = [[.2, 1.0], [1.5, 0.0]], links_rechts = [[.9, 1.0], [1.2, -1.0], [1.2, 1.0], [1.4, 0.0]], zickzack = [[.25, 1.0], [.25, -1.0], [.25, 1.0], [.25, -1.0], [.25, 1.0], [.25, -1.0], [1.2, 0.0]]}
	for m: String in str(args.get("m", "verfolger")).split(","):
		for v: float in [20.0, 40.0, 60.0]:
			for f: String in faelle:
				if args.has("f") and not f in str(args.f).split(","): continue
				if b.st.crashed: b.reset_upright(); for i in 5: await physics_frame
				b.drive = {}; b.teleport(Vector3(x0, .03, 20.0), 0.0); for i in 30: await physics_frame
				b.add_impulse(-b.global_basis.z * v / 3.6); rig.follow(b); rig.mode = m; rig.schnitt(); var na := PackedFloat32Array(); var bl := PackedFloat32Array(); var ro := 0.0; var t := 0.0; var plan := [[1.2, 0.0]] + (faelle[f] as Array)
				for s: Array in plan:
					var bis: float = t + s[0]
					while t < bis - .001:
						b.drive = {gas = clampf((v / 3.6 - b._v.length()) * .9 + .25, 0.0, 1.0), lenk = s[1]}; await process_frame; t += 1.0 / 60.0; var c: Transform3D = rig.cam.global_transform
						na.append(rad_to_deg(wrapf(gier(-b.global_basis.z), -PI, PI))); bl.append(rad_to_deg(wrapf(gier(-c.basis.z), -PI, PI))); ro = maxf(ro, absf(rad_to_deg(asin(clampf(c.basis.x.y, -1.0, 1.0)))))
				for r: PackedFloat32Array in [na, bl]: for i in range(1, r.size()): r[i] = r[i - 1] + wrapf(r[i] - r[i - 1], -180.0, 180.0)
				var rn := 0.0; var rb := 0.0; var vor := 0.0; var spur := 0.0; var i0 := 72; for i in range(i0, na.size() - 3): rn = maxf(rn, absf(na[i + 3] - na[i]) * 20.0); rb = maxf(rb, absf(bl[i + 3] - bl[i]) * 20.0)
				var ende := na[-1] - na[i0]; var ri := signf(ende); var spitze := 0.0; var zur := 0.0; var nachl := 0.0
				for i in range(i0, na.size()): spitze = maxf(spitze, (bl[i] - bl[i0]) * ri); zur = maxf(zur, spitze - (bl[i] - bl[i0]) * ri); vor = maxf(vor, ((bl[i] - bl[i0]) - (na[i] - na[i0])) * ri); nachl = maxf(nachl, absf(na[i] - na[i0] - bl[i] + bl[i0]))
				var tipp := f.begins_with("tipp"); var gut: bool = not b.st.crashed and rb <= rn * 1.03 + .5 and ro <= 3.6 and nachl < (30.0 if v < 25.0 else 22.0)      # 27.12.: bei 20 km/h voll eingelenkt dreht die Nase 73 Grad/s, die Kamera soll aber ruhig bleiben: bis 30 Grad zurueck, wie schon in den Gassen (ort). 26.12.: Kamera noch ruhiger (FOLGE 7), beim Wenden auf der Stelle (75 Grad/s) bleibt sie bis 20 Grad zurueck, im normalen Abbiegen um 10
				if tipp: gut = gut and vor <= .35 and spitze <= absf(ende) + .3 and zur <= .25
				elif f == "halten": gut = gut and zur <= .4 and vor <= 1.5
				ok("%s %2.0f km/h %-12s" % [m, v, f], gut, "Moped dreht %.1f Grad, hoechstens %.0f/s · Bild hoechstens %.0f/s, eilt %.1f voraus, bleibt %.1f zurueck, schwenkt %.2f zurueck, Horizont %.1f Grad" % [ende, rn, rb, vor, nachl, zur, ro])
				if args.has("zeilen"):
					var a1 := ""; var a2 := ""; for i in range(i0, na.size(), 6): a1 += "%6.1f" % (na[i] - na[i0]); a2 += "%6.1f" % (bl[i] - bl[i0])
					print("        Nase ", a1); print("        Bild ", a2)
	rig.set_process(false); rig.bike = null; G.player = null; b.queue_free(); b = null

# ------------------------------------------------------------------ Echte Strecken durch Heimsheim mit dem Tastatur-Fahrer (dev/fahrer_tastatur.gd)
## Grenzen seit 26.12. (Kamera noch traeger, Fahrer haelt die Taste statt zu tippen): Blick bleibt bis 24 Grad hinter der Nase (vorher 14), dafuer darf sich das Bild hoechstens 0,6 % je 1/60 s verschieben (vorher 1,5) und kehrt hoechstens 0,7-mal je Sekunde um
## --strecke=haupt,kreisel,altstadt,wohnen --m=verfolger
func t_ort() -> void:
	var netz: RefCounted = load("res://scripts/life/netz.gd").new(); netz.laden(); netz.boden = w.sys.ground; load("res://scripts/bike/strassenblick.gd").quelle = netz; var ST: Dictionary = load("res://dev/test_ort.gd").STRECKEN; G.settings.zeitlupe = false; b.assist = .6; b.motor.auto = true
	for n: String in str(args.get("strecke", "haupt,kreisel,altstadt,wohnen")).split(","):
		for m: String in str(args.get("m", "verfolger")).split(","):
			var orte: Array = ST[n]; var ids := PackedInt32Array()
			for i in orte.size() - 1: for t in netz.route(orte[i], orte[i + 1]): if ids.is_empty() or ids[-1] != t: ids.append(t)
			var f: RefCounted = load("res://dev/fahrer_tastatur.gd").new(); f.tempo = {haupt = 46.0, kreisel = 42.0, altstadt = 32.0, markt = 32.0, wohnen = 36.0}[n]; f.linie(netz.linie(ids, 2.0, 1.0)); var a := f.start() as Vector2; var ri := f.richtung() as Vector2
			await stelle(a.x, a.y, rad_to_deg(atan2(-ri.x, -ri.y))); rig.mode = m; rig._r.seed = 5; rig.schnitt(); await bilder(40); var l := []; var stuerze := 0; var war := false; var t0 := 0.0
			while not f.fertig and f.zeit < 300.0 and stuerze < 2:
				b.drive = f.tick(1.0 / 60.0, b); await process_frame; var c: Camera3D = rig.cam; t0 += 1.0 / 60.0
				l.append({t = t0, d = 1.0 / 60.0, c = c.global_transform, fov = c.fov, near = c.near, x = lage(), v = b.st.velocity, lean = b.st.lean, pitch = b.st.pitch, luft = b.st.airborne, sturz = b.st.crashed, sp = b.st.speed}); if b.st.crashed and not war: stuerze += 1
				war = b.st.crashed
			var e := auswerten(l); var na: Array = e.blick.map(func(q: float) -> float: return -q); var s1: Array = e.schub
			# Nachlauf: auf der Strasse 24 Grad. In Gassen und Kehren (Schritttempo, die Nase dreht 65 Grad je s) 30: die Kamera soll dort ruhig bleiben, und mit 30 Grad steht die Nase immer noch in den inneren 60 % des halben Bildes (87 Grad breit)
			var darf := 30.0 if n in ["altstadt", "markt", "wohnen"] else 24.0
			ok("%s, %s" % [n, m], e.wand == 0 and e.boden > .08 and quant(na, .99) < darf and quant(s1, .99) < .6 and e.pend_k < maxf(.7, e.pend_m * .5), "%.0f s, %.0f m, Stuerze %d | Nachlauf max %.1f, 99%% %.1f, Mittel %.1f | Schub max %.2f, 99%% %.2f %% | Rad %.2f..%.2f, Kopf %.2f | quer %.1f..%.1f %% | Blick kehrt %.2f-mal je s um (Nase %.2f) | Ruck %.0f / %.0f | Abst %.2f..%.2f | Rollen %.0f %% | in der Wand %d" % [t0, f.weg, stuerze, e.nach, quant(na, .99), na.reduce(func(q: float, z: float) -> float: return q + z, 0.0) / maxi(na.size(), 1), s1.max(), quant(s1, .99), (e.unten as Array).min(), quant(e.unten, .99), (e.oben as Array).max(), (e.quer as Array).min(), (e.quer as Array).max(), e.pend_k, e.pend_m, e.ruck_g, e.ruck_h, (e.ab as Array).min(), (e.ab as Array).max(), e.roll * 100.0, e.wand]); print("        groesster Nachlauf bei ", e.get("wo"))
			if args.has("um") and e.has("wo"): for s: Dictionary in l: if absf(s.t - e.wo[0]) < 1.2 and int(roundf(s.t * 60.0)) % 6 == 0: print("        t %.2f v %.1f lean %.0f Nase %.1f Weg %.1f Blick %.1f Ort %s" % [s.t, s.sp, rad_to_deg(s.lean), rad_to_deg(gier(-(s.x as Transform3D).basis.z)), rad_to_deg(gier(s.v)), rad_to_deg(gier(-(s.c as Transform3D).basis.z)), (s.x as Transform3D).origin.snapped(Vector3.ONE * .01)])

# ------------------------------------------------------------------ Fahren ohne Schnitt
## Runde: anfahren, Kurven links/rechts, Vollbremsung, wieder los. Sekunden -> Eingabe
const RUNDE := [[2.0, {gas = 1.0}], [3.4, {gas = .8, lenk = .55}], [4.8, {gas = .8, lenk = -.7}], [5.6, {gas = 1.0}], [6.6, {gas = 0.0, bremse = 1.0, vorn = .6}], [7.6, {gas = 1.0, lenk = .3}], [8.4, {gas = 1.0}]]
func t_ruck() -> void:
	for wackel: float in [0.0, .25]:
		G.settings.shake = wackel
		for m: String in Array(str(args.get("m", ",".join(MODI))).split(",")):
			for v0: float in [9.0, 9.2, 8.8]:                                     # die Runde endet auf der Wiese: rutscht er dort weg, noch einmal mit etwas anderem Tempo
				await stelle(STRASSE[0], STRASSE[1], STRASSE[2], v0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); await bilder(4); var r := Ruck.new(); var raus := 0; var n := 0; var nah := 9.0; var sp := []
				for i in int(8.4 * fps()):
					var t := i / fps(); for a: Array in RUNDE: if t < a[0]: b.drive = a[1]; break
					var k: Variant = rig._k.get("t", 9.0); await process_frame
					if m == "kino" and float(rig._k.get("t", 9.0)) < float(k): r.neu(); continue
					if b.st.crashed: print("     Sturz bei Bild ", i); break
					if i > 10: r.dazu(rig.cam.global_transform, lage().origin, i)
					n += 1; nah = minf(nah, koerper_abstand())
					if not (drin(rad_h()) and drin(kopf())): raus += 1; if args.has("spur") and raus == 1: print("     raus ab ", _zustand(i))
					if args.has("spur"): sp.append(_zustand(i))
				if b.st.crashed and v0 != 8.8: continue
				var grenze := 1.0 if wackel == 0.0 else 1.35; var innen := m in ["helm", "lenker"]
				# Die Runde endet auf der Wiese mit Graben: dort zuckt das Moped selbst. Die Kamera darf nie mehr zucken als das Moped, der Kopf im Helm (1,5 m hoeher) bis zum Doppelten
				var ort: float = maxf(.03, r.pm * (2.0 if innen else 1.05)) * grenze; ok("%s, Wackeln %.2f" % [m, wackel], r.max_p <= ort and r.max_r <= (1.8 if innen else 1.0) * grenze and (innen or raus == 0), r.text() + ("" if innen else ", nicht ganz im Bild %d/%d, Abstand zum Koerper min %.2f m" % [raus, n, nah]))
				if args.has("spur"): for z: int in ([r.wo_p] if r.max_p > .03 * grenze else []) + ([r.wo_r] if r.max_r > .6 * grenze else []): for q in range(maxi(z - 3, 0), mini(z + 3, sp.size())): print("       ", sp[q])
				break
	G.settings.shake = .25
func fps() -> float:
	for a in OS.get_cmdline_args(): if a.is_valid_int() and int(a) >= 24: return float(a)
	return 60.0

func _zustand(i: int) -> String:
	if rig.mode == "kino": return "%d %s t %.2f weg %s gier %.2f fov %.1f wand %.2f Lage %s Blick %s v %s" % [i, rig._k.get("art"), float(rig._k.get("t", 0)), rig._k.get("weg", ""), float(rig._k.get("gier", 0)), rig.cam.fov, rig._wand, (rig.cam.global_position - lage().origin).snapped(Vector3.ONE * .01), (rig.cam.global_basis.get_euler() * 57.3).snapped(Vector3.ONE * .1), (b.st.velocity as Vector3).snapped(Vector3.ONE * .1)]
	var x := lage(); return "%d t=%.2f v=%.1f yaw=%.3f wand=%.3f heb=%.3f hoch=%.2f seite=%.1f eng=%.2f nah=%.2f y=%.3f roll=%.3f trauma=%.3f luft=%s boden=%s voraus=%s Lage=%s Blick=%s Moped lean %.2f pitch %.2f Hinterrad %s Kopf %s" % [i, i / fps(), b.st.speed, rig._yaw, rig._wand, rig._heb, rig._hochz.x, rig._seit, rig._eng.x, rig._nah, rig._y - x.origin.y, rig._roll.x, rig._trauma, b.st.airborne, b.st.surface_r, rig._v.snapped(Vector3.ONE * .1), (rig.cam.global_position - x.origin).snapped(Vector3.ONE * .001), (rig.cam.global_basis.get_euler() * 57.3).snapped(Vector3.ONE * .01), b.st.lean, b.st.pitch, im_bild(rad_h()).snapped(Vector3.ONE * .01), im_bild(kopf()).snapped(Vector3.ONE * .01)]

# ------------------------------------------------------------------ Wheelie
func t_wheelie() -> void:
	await stark()
	for m: String in Array(str(args.get("m", ",".join(MODI))).split(",")):
		await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); await bilder(3); var r := Ruck.new(); var o := {vorn = 0, hinten = 0, kopf = 0, n = 0, wn = 0, pit = 0.0, nah = 9.0, fov = [999.0, 0.0], y = [], frei = 0, rad = []}
		for i in int(5.0 * fps()):
			var t := i / fps(); b.drive = {gas = 1.0 if t < .9 or float(b.st.pitch) < .7 else 0.0, kupplung = 1.0 if t < .7 else 0.0, hinten = 1.0 if t > .3 and t < .9 or t >= .9 and float(b.st.pitch) < .62 else 0.0}
			if t > 3.4: b.drive = {gas = 0.0, bremse = .4}
			var k: Variant = rig._k.get("t", 9.0); await process_frame
			if m == "kino" and float(rig._k.get("t", 9.0)) < float(k): r.neu(); continue
			if b.st.crashed: print("     Sturz bei ", t); break
			if i > 10: r.dazu(rig.cam.global_transform, lage().origin, i)
			o.n += 1; o.nah = minf(o.nah, koerper_abstand()); o.pit = maxf(o.pit, b.st.pitch)
			if b.st.wheelie and float(b.st.pitch) > .3:
				o.wn += 1; o.vorn += int(drin(rad_v())); o.hinten += int(drin(rad_h())); o.kopf += int(drin(kopf())); o.fov = [minf(o.fov[0], rig.cam.fov), maxf(o.fov[1], rig.cam.fov)]; o.frei += int(_rad_frei())
			if args.has("spur") and i % 6 == 0: print("     %.1f s  Winkel %2.0f°  Kamera %s fov %.0f  Vorderrad %s Hinterrad %s" % [t, rad_to_deg(b.st.pitch), (lage().affine_inverse() * rig.cam.global_position).snapped(Vector3.ONE * .01), rig.cam.fov, im_bild(rad_v()).snapped(Vector3.ONE * .01), im_bild(rad_h()).snapped(Vector3.ONE * .01)])
		var innen := m in ["helm", "lenker"]; var gut: bool = o.wn > 20 and (innen or o.vorn == o.wn and o.hinten == o.wn and o.kopf == o.wn and o.nah > .15)
		ok(m, gut and r.max_p <= maxf(.03, r.pm * 1.05) and r.max_r <= .6, "%d Bilder Wheelie bis %.0f°: Vorderrad %d, nicht vom Fahrer verdeckt %d, Hinterrad %d, Kopf %d im Bild; Koerperabstand %.2f m; fov %.0f-%.0f; %s" % [o.wn, rad_to_deg(o.pit), o.vorn, o.frei, o.hinten, o.kopf, o.nah, o.fov[0], o.fov[1], r.text()])
## Sieht man das Vorderrad am Koerper vorbei?
func _rad_frei() -> bool:
	var x := lage(); var c: Vector3 = rig.cam.global_position; var z := rad_v(); var a := x * Vector3(0, .70, .36); var k := x * Vector3(0, 1.55, .20); var s := Geometry3D.get_closest_points_between_segments(c, z, a, k); return s[0].distance_to(s[1]) > .20

# ------------------------------------------------------------------ Bilder (nur mit Grafik, ueber tools/run.sh)
## Ein Kupplungs-Wheelie je Ansicht, vier Zeitpunkte. --m=tief,seite --out=/pfad/ --stunde=15 --ruhig --zurueck --ort=x,z,grad
##   tools/run.sh 960x540 --fixed-fps 60 --script res://dev/test_kamera.gd -- --nur=bilder --sys=sky,ground,fx,nature,props,buildings --out=/pfad/
func t_bilder() -> void:
	var o := Array(str(args.get("ort", "%f,%f,%f" % STRASSE)).split(",")).map(func(v: String) -> float: return float(v)); w.sys.sky.uhr_an(false); ev.time_changed.emit(float(args.get("stunde", 15))); ev.weather_changed.emit("klar"); w.sys.sky.sofort(); G.settings.ruhiger_horizont = args.has("ruhig")
	for sy: Node in w.sys.values(): if sy.has_method("stream"): sy.stream(Vector3(o[0], geo.height(o[0], o[1]), o[1]))
	for m: String in str(args.get("m", ",".join(MODI))).split(","):
		await stelle(o[0], o[1], o[2], 3.0); rig.mode = m; rig._r.seed = 5; rig.schnitt(); rig.cam.make_current(); G.camera = rig.cam;
		if args.has("zurueck"): taste(KEY_V, true)
		root.disable_3d = true; var halt := [.30, .95, 2.60, 99.0]; var war := false; var k := 0; var i := 0; var unten := -1
		while k < 4 and i < int(7.0 * fps()):
			var t := i / fps(); b.drive = {gas = 1.0 if t < .9 or float(b.st.pitch) < .7 else 0.0, kupplung = 1.0 if t < .7 else 0.0, hinten = 1.0 if t > .3 and t < .9 or t >= .9 and float(b.st.pitch) < .62 else 0.0}
			if t > 2.7: b.drive = {gas = 0.0, bremse = .25}
			if b.st.wheelie: war = true
			if war and t > 2.7 and unten < 0 and b.st.contact_f: unten = i; halt[3] = t + 5.0 / fps()
			if unten < 0 and t > 2.7 and float(b.st.pitch) < .22 or t > halt[k] - 4.0 / fps(): root.disable_3d = false
			await process_frame; i += 1
			if t >= halt[k]: await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s%s_%d.png" % [args.out, m, k]); print("%d ms  %s_%d  %.2f s  Winkel %.0f°  v %.1f  fov %.0f  Kipppunkt %.0f°" % [Time.get_ticks_msec(), m, k, t, rad_to_deg(b.st.pitch), b.st.speed, rig.cam.fov, rad_to_deg(b.pitch_bal)]); k += 1; root.disable_3d = true
	root.disable_3d = false; if args.has("zurueck"): taste(KEY_V, false)

# ------------------------------------------------------------------ Eingaben
func taste(k: Key, an: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e)
func knopf(k: JoyButton, an: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = k; e.pressed = an; Input.parse_input_event(e)
func sek(s: float) -> void: await bilder(int(s * fps()))
func vorne() -> float: return -(rig.cam.global_basis.z as Vector3).dot(-lage().basis.z)      # +1 = schaut nach vorn, -1 = nach hinten
func t_eingabe() -> void:
	G.settings.shake = 0.0; await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 8.0); b.drive = {gas = .5}; rig.waehle("verfolger"); await sek(.6)
	for i in 7: taste((KEY_F1 + i) as Key, true); await process_frame; taste((KEY_F1 + i) as Key, false); await sek(.1); ok("F%d = %s" % [i + 1, MODI[i]], rig.mode == MODI[i] and G.settings.camera == MODI[i], rig.mode)
	await sek(.4)
	for g in ["Tastatur V", "Pad R3"]:
		G.settings.kamera_ansichten = MODI.duplicate(); rig.waehle("verfolger"); await sek(.5); var folge := []
		for i in 7:
			if g[0] == "T": taste(KEY_V, true); await sek(.1); taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true); await sek(.1); knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.45); folge.append(rig.mode)
		ok("%s: Runde durch alle sieben" % g, folge == ["nah", "tief", "seite", "lenker", "helm", "kino", "verfolger"], str(folge))
		G.settings.kamera_ansichten = ["nah", "seite", "helm"]; rig.waehle("nah"); await sek(.4); folge = []
		for i in 3:
			if g[0] == "T": taste(KEY_V, true); await sek(.1); taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true); await sek(.1); knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.45); folge.append(rig.mode)
		ok("%s: nur gewaehlte Ansichten" % g, folge == ["seite", "helm", "nah"], str(folge)); G.settings.kamera_ansichten = MODI.duplicate()
		for m: String in MODI.slice(0, 6):
			rig.waehle(m); await sek(.5); var v0 := vorne()
			if g[0] == "T": taste(KEY_V, true)
			else: knopf(JOY_BUTTON_RIGHT_STICK, true)
			await sek(.9); var v1 := vorne(); var inn: bool = m in ["helm", "lenker"] or drin(rad_v()) and drin(rad_h())
			if g[0] == "T": taste(KEY_V, false)
			else: knopf(JOY_BUTTON_RIGHT_STICK, false)
			await sek(.9); ok("%s halten in %s: Blick zurueck und wieder vor" % [g, m], v1 < -.55 and rig.mode == m and absf(vorne() - v0) < .12 and inn, "%.2f -> %.2f -> %.2f" % [v0, v1, vorne()])
	# Uebergaenge: weich, hoechstens .35 s
	for p: Array in [["verfolger", "nah"], ["nah", "tief"], ["tief", "seite"], ["seite", "verfolger"], ["verfolger", "seite"], ["seite", "kino"]]:
		rig._seit = -1.0; rig.waehle(p[0]); await sek(.8); var o0: Vector3 = lage().affine_inverse() * rig.cam.global_position; rig.waehle(p[1]); var spr := 0.0; var nah := 9.0; var raus := 0; var weg := 0.0; var n := 0; var z := 0
		for i in int(.5 * fps()): await process_frame; var o1: Vector3 = lage().affine_inverse() * rig.cam.global_position; spr = maxf(spr, o1.distance_to(o0)); weg += o1.distance_to(o0); if o1.distance_to(o0) > .02: z = i; o0 = o1; nah = minf(nah, koerper_abstand()); n += 1; raus += int(not drin(lage() * Vector3(0, .8, 0)))
		ok("%s -> %s weich" % p, spr < maxf(.10, weg * 3.4 / (.32 * fps())) and nah > .1 and raus == 0, "groesster Schritt %.2f m von %.1f m, fertig nach %.2f s, Koerperabstand %.2f m" % [spr, weg, (z + 1) / fps(), nah])
	# Maus und rechter Stick
	for m: String in ["verfolger", "nah", "tief", "seite", "lenker", "helm"]:
		await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 8.0); b.drive = {gas = .5}      # der Blick kommt nur im Fahren von selbst zurueck, im Stand bleibt er
		rig.waehle(m); await sek(.6); var a0: Basis = lage().basis.inverse() * rig.cam.global_basis; var e := InputEventMouseMotion.new(); e.relative = Vector2(160, 0); e.screen_relative = e.relative; e.button_mask = MOUSE_BUTTON_MASK_RIGHT; Input.parse_input_event(e); await sek(.15); var d := rad_to_deg(Quaternion(a0.orthonormalized()).angle_to(Quaternion((lage().basis.inverse() * rig.cam.global_basis).orthonormalized()))); await sek(3.2); var z2 := rad_to_deg(Quaternion(a0.orthonormalized()).angle_to(Quaternion((lage().basis.inverse() * rig.cam.global_basis).orthonormalized())))
		ok("Maus schaut um in %s und kommt zurueck" % m, d > 15.0 and d < 60.0 and z2 < 8.0, "%.0f° -> %.0f°" % [d, z2])
	var j := InputEventJoypadMotion.new(); j.axis = JOY_AXIS_RIGHT_X; j.axis_value = 1.0; rig.waehle("verfolger"); await sek(.5); var a1: Basis = rig.cam.global_basis; Input.parse_input_event(j); await sek(.4); j = j.duplicate(); j.axis_value = 0.0; Input.parse_input_event(j); var d2 := rad_to_deg(Quaternion(a1.orthonormalized()).angle_to(Quaternion(rig.cam.global_basis.orthonormalized()))); ok("Rechter Stick schaut um", d2 > 20.0, "%.0f°" % d2)
	await _stunt(); G.settings.shake = .25
## Stuntkamera: geht nach 1 s Wheelie selbst zur Seite/ans Hinterrad und danach zurueck
func _stunt() -> void:
	await stark()
	G.settings.stuntkamera = true; rig.waehle("verfolger"); await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); var an := -1.0; var zurueck := -1.0; var oben := -1.0; var runter := -1.0
	for i in int(6.5 * fps()):
		var t := i / fps(); b.drive = {gas = 1.0 if t < .9 or float(b.st.pitch) < .7 else 0.0, kupplung = 1.0 if t < .7 else 0.0, hinten = 1.0 if t > .3 and float(b.st.pitch) < .62 else 0.0}
		if t > 3.2: b.drive = {gas = 0.0, bremse = .3}
		await process_frame
		if b.st.wheelie and oben < 0.0: oben = t
		if oben > 0.0 and t > 3.2 and not b.st.wheelie and runter < 0.0: runter = t
		if rig.mode in ["seite", "tief"] and an < 0.0: an = t
		if an > 0.0 and rig.mode == "verfolger" and zurueck < 0.0: zurueck = t
	ok("Stuntkamera", an - oben > .9 and an - oben < 1.6 and zurueck > runter and zurueck - runter < 1.2 and G.settings.camera == "verfolger", "Wheelie ab %.1f s, Schnitt %.1f s, unten %.1f s, zurueck %.1f s" % [oben, an, runter, zurueck])
	# Eigene Wahl waehrend der Stuntkamera gilt bis zum Ende dieses Wheelies; mittendrin abgeschaltet kommt die eigene Ansicht zurueck
	for fall in ["wahl", "aus"]:
		G.settings.stuntkamera = true; rig.waehle("verfolger"); await stelle(STRASSE[0], STRASSE[1], STRASSE[2], 3.0); var vor := ""; var danach := {}; var s := 0.0; var bis := 0.0
		for i in int(6.0 * fps()):
			var t := i / fps(); b.drive = {gas = 1.0 if t < .9 or float(b.st.pitch) < .7 else 0.0, kupplung = 1.0 if t < .7 else 0.0, hinten = 1.0 if t > .3 and float(b.st.pitch) < .62 else 0.0}
			await process_frame
			if vor == "" and rig.mode in ["seite", "tief"]:
				vor = rig.mode; s = t
				if fall == "wahl": rig.waehle("nah")
				else: G.settings.stuntkamera = false; await process_frame
			if vor != "" and b.st.wheelie: danach[rig.mode] = true; bis = t
			elif vor != "": break
		var soll := "nah" if fall == "wahl" else "verfolger"
		ok("Stuntkamera: " + ("eigene Wahl gilt" if fall == "wahl" else "mitten im Wheelie abgeschaltet"), vor != "" and danach.keys() == [soll] and bis - s > .25, "%s -> %s, %.1f s lang" % [vor, danach.keys(), bis - s])
	rig.waehle("verfolger"); G.settings.stuntkamera = false

# ------------------------------------------------------------------ Orte
var _buesche := []
## Hecken und Buesche um p: [Umkehrlage, Kasten]
func buesche(p: Vector3) -> Array:
	var n: Node = w.sys.get("nature"); var l := []; if n == null or n._nah.is_empty(): return l
	for z in range(int((p.z - 14 + 2048) / 32), int((p.z + 14 + 2048) / 32) + 1): for x in range(int((p.x - 14 + 1536) / 32), int((p.x + 14 + 1536) / 32) + 1):
		var c := z * 96 + x; for e in range(n._start[c], n._start[c + 1]):
			var a: int = n._idx[e * 4 + 1]; var na: String = n._arten[a].name; if not (na.begins_with("hecke") or na.begins_with("busch")): continue
			for i in range(n._idx[e * 4 + 2], n._idx[e * 4 + 2] + n._idx[e * 4 + 3]):
				var o := i * 16; var f: PackedFloat32Array = n._nah; if Vector2(f[o + 3] - p.x, f[o + 11] - p.z).length() > 12.0: continue
				l.append([Transform3D(Vector3(f[o], f[o + 4], f[o + 8]), Vector3(f[o + 1], f[o + 5], f[o + 9]), Vector3(f[o + 2], f[o + 6], f[o + 10]), Vector3(f[o + 3], f[o + 7], f[o + 11])).affine_inverse(), (n._netz[a][0] as Mesh).get_aabb(), na])
	return l
func im_busch(l: Array, p: Vector3) -> String:
	for q: Array in l: var k: AABB = q[1]; if AABB(k.position + k.size * .1, k.size * .8).has_point(q[0] * p): return q[2]
	return ""
## Mit dem Ruecken zur Hauswand, seitlich dicht daran, mitten in der engen Gasse: nie im Koerper, nie in der Wand
func t_enge() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 3; G.settings.shake = 0.0; var raum := b.get_world_3d().direct_space_state; var kq := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .07; kq.shape = ku; kq.collision_mask = 1 | 2 | 8; kq.exclude = [b.get_rid()]; var st := {}; for m: String in MODI: st[m] = {n = 0, fest = 0, nah = 9.0, koerper = 0, raus = 0, zu = 0, wo = []}
	var n := 0; var versuch := 0
	while n < int(args.get("n", "60")) and versuch < 4000:
		versuch += 1; var h: Dictionary = geo.buildings[r.randi() % geo.buildings.size()]; var u: Array = h.p; if u.size() < 4: continue
		var i := r.randi() % (u.size() - 1); var a := Vector2(u[i][0], u[i][1]); var c := Vector2(u[i + 1][0], u[i + 1][1]); if a.distance_to(c) < 5.0: continue
		var d := (c - a).normalized(); var aus := Vector2(-d.y, d.x); var mi := (a + c) * .5; var innen := Vector2(h.c[0], h.c[1]); if aus.dot(mi - innen) < 0.0: aus = -aus
		var art: int = n % 3; var q: Vector2 = mi + aus * float([1.25, .8, 1.25][art]); if absf(q.x) > 1400 or absf(q.y) > 1900: continue
		var blick: Vector2 = [aus, d, (aus + d).normalized()][art]; await stelle(q.x, q.y, rad_to_deg(atan2(-blick.x, -blick.y))); for sy: Node in w.sys.values(): if sy.has_method("stream"): sy.stream(b.global_position)
		for k in 6: await physics_frame
		kq.transform = Transform3D(Basis(), lage() * Vector3(0, 1.0, 0)); ku.radius = .45; var belegt := not raum.intersect_shape(kq, 1).is_empty(); ku.radius = .07; if belegt or b.st.crashed or absf(b.st.lean) > .3: continue
		n += 1
		for m: String in MODI:
			rig.mode = m; rig.schnitt(); await bilder(12); var s: Dictionary = st[m]; s.n += 1; var f := []; kq.transform = Transform3D(Basis(), rig.cam.global_position); if not raum.intersect_shape(kq, 1).is_empty(): s.fest += 1; f.append("fest")
			if not m in ["helm", "lenker"]:
				var ab := koerper_abstand(); s.nah = minf(s.nah, ab); if ab < .12: s.koerper += 1; f.append("im Koerper %.2f" % ab)
				if not (drin(lage() * Vector3(0, 1.35, .2)) and drin(lage() * Vector3(0, .6, 0))): s.raus += 1; f.append("raus")
			if not f.is_empty(): s.wo.append("%s Art %d %s %s" % [q.snapped(Vector2.ONE), art, f, _zustand(0) if args.has("spur") else ""])
	for m: String in MODI: var s: Dictionary = st[m]; ok("%s an %d Hauswaenden" % [m, s.n], s.fest + s.koerper == 0 and s.raus <= s.n / 50, "in der Wand %d, im Fahrer %d (kleinster Abstand %.2f m), nicht ganz im Bild %d" % [s.fest, s.koerper, s.nah, s.raus]); for t: String in s.wo.slice(0, 4): print("       ", t)
	G.settings.shake = .25
func t_orte() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 11; var orte := []; var rs: Array = geo.map.roads; G.settings.shake = 0.0
	while orte.size() < int(args.get("n", "200")):
		var q: Dictionary = rs[r.randi() % rs.size()]; if q.k in ["motorway", "motorway_link", "steps", "footway"] or q.get("t", 0) or q.p.size() < 2: continue
		var i: int = r.randi() % (q.p.size() - 1); var a: Vector2 = geo.node_pos(q.p[i]); var c: Vector2 = geo.node_pos(q.p[i + 1]); if a.distance_to(c) < 3.0: continue
		var m := a.lerp(c, r.randf_range(.2, .8)); if absf(m.x) > 1450 or absf(m.y) > 1950: continue
		var d := (c - a).normalized(); m += Vector2(-d.y, d.x) * r.randf_range(.3, maxf(.5, float(q.get("w", 5)) * .42)); orte.append([m, rad_to_deg(atan2(-d.x, -d.y)) + r.randf_range(-12, 12), q.get("n", q.k)])
	var st := {}; var raum := b.get_world_3d().direct_space_state; var kq := PhysicsShapeQueryParameters3D.new(); var ku := SphereShape3D.new(); ku.radius = .07; kq.shape = ku; kq.collision_mask = 1 | 2 | 8; kq.exclude = [b.get_rid()]
	for m: String in MODI: st[m] = {n = 0, fest = 0, boden = 0, busch = 0, raus = 0, zu = 0, wo = []}
	for o: Array in orte:
		var p2: Vector2 = o[0]; await stelle(p2.x, p2.y, o[1], 0.0); w.sys.buildings.position = w.sys.buildings.position; for n: Node in w.sys.values(): if n.has_method("stream"): n.stream(b.global_position)
		for i in 5: await physics_frame
		if w.sys.has("props"): for i in 12: w.sys.props._physik_zellen(99); 
		await physics_frame; b.add_impulse(-b.global_basis.z * 4.0); b.drive = {gas = .3}; var bu := buesche(b.global_position)
		for m: String in MODI:
			rig.mode = m; rig.schnitt(); await bilder(14 if m == "seite" else 7); if b.st.crashed: break
			var s: Dictionary = st[m]; var c: Vector3 = rig.cam.global_position; s.n += 1; var f := []
			kq.transform = Transform3D(Basis(), c); if not raum.intersect_shape(kq, 1).is_empty(): s.fest += 1; f.append("fest")
			var g := PhysicsRayQueryParameters3D.create(c + Vector3.UP * .05, c - Vector3.UP * 40.0, 1); var bo := raum.intersect_ray(g); if bo.is_empty() or c.y - bo.position.y < .07: s.boden += 1; f.append("boden %s" % ("leer" if bo.is_empty() else "%.2f" % (c.y - bo.position.y)))
			var h := im_busch(bu, c) if rig.cam.near < .3 else ""; if h != "" and im_busch(bu, kopf()) == "" and im_busch(bu, lage() * Vector3(0, 1.1, -.2)) == "": s.busch += 1; f.append(h)
			if not m in ["helm", "lenker"]:
				if not (drin(lage() * Vector3(0, 1.3, .2)) and drin(rad_h()) and (drin(rad_v()) or m in ["verfolger", "nah"])): s.raus += 1; f.append("raus " + _zustand(0) if args.has("spur") else "raus")
				var ra := PhysicsRayQueryParameters3D.create(lage() * Vector3(0, 1.0, .1), c, 1 | 2 | 8, [b.get_rid()]); if not raum.intersect_ray(ra).is_empty(): s.zu += 1; f.append("verdeckt")
			if not f.is_empty(): s.wo.append("%s %s %s" % [p2.snapped(Vector2.ONE), o[2], f])
	for m: String in MODI: var s: Dictionary = st[m]; ok("%s an %d Orten" % [m, s.n], s.fest + s.boden + s.busch + s.zu + s.raus == 0, "steckt in Mauer/Haus/Auto %d, im Boden %d, in Hecke/Busch %d, Moped verdeckt %d, nicht ganz im Bild %d" % [s.fest, s.boden, s.busch, s.zu, s.raus]); for t: String in s.wo.slice(0, 6): print("       ", t)
	G.settings.shake = .25
