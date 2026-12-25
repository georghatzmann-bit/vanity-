extends RefCounted
## GERECHNETE LEITUNG: spielt eine echte aufgenommene Fahrt (dev/netz_fahrt.dat, siehe netz_aufnahme.gd) ueber eine schlechte Leitung und misst, was der Mitspieler sieht. Eigene Uhr, darum auf jedem Rechner dasselbe Ergebnis.
##   var x := Leitung.new(); x.messe({laufzeit = 150, schwank = 40, verlust = 3, fall = "", alt = "/pfad/mitfahrer.gd"}) -> {sprung, sprung99, sprungmax, winkel99, winkelmax, alter, alter95, neben, rueck, boden, us}
##   laufzeit = einfacher Weg in ms · fall: "" | ruckt (Absender schickt stossweise) | selbst (eigener Rechner ruckelt) | haengt (Absender steht alle 5 s fuer 0,3 s) | loch (alle 5 s 0,4 s nichts) | wlan (gut, aber alle 1,3 s kommt es 90 ms zu spaet)
const Paket := preload("res://scripts/net/paket.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Wiedergabe := preload("res://scripts/net/wiedergabe.gd")
const FELD := 30
const COM := Vector3(0, .70, .05)
const BITS := ["engine_on", "limiter", "airborne", "wheelie", "stoppie", "crashed", "headlight", "brake_light", "horn", "contact_f", "contact_r", "automatik"]
var fahrten: Array = []
func laden() -> void:
	if fahrten.size(): return
	var f := FileAccess.open_compressed("res://dev/netz_fahrt.dat", FileAccess.READ, FileAccess.COMPRESSION_ZSTD); fahrten = f.get_var(); f.close()
static func lies(st: RefCounted, w: PackedFloat32Array, i: int) -> void:
	var o := i * FELD; st.transform = Transform3D(Basis(Quaternion(w[o + 3], w[o + 4], w[o + 5], w[o + 6]).normalized()), Vector3(w[o], w[o + 1], w[o + 2])); st.velocity = Vector3(w[o + 7], w[o + 8], w[o + 9]); st.angular = Vector3(w[o + 10], w[o + 11], w[o + 12])
	st.lean = w[o + 13]; st.pitch = w[o + 14]; st.steer = w[o + 15]; st.throttle = w[o + 16]; st.brake_f = w[o + 17]; st.brake_r = w[o + 18]; st.clutch = w[o + 19]; st.rpm = w[o + 20]; st.rpm_max = w[o + 21]; st.gear = int(w[o + 22]); st.load = w[o + 23]; st.susp_f = w[o + 24]; st.susp_r = w[o + 25]; st.spin_r = w[o + 26]; st.slip_side = w[o + 27]; st.body_x = w[o + 28]
	var f := int(w[o + 29]); for k in 12: st.set(BITS[k], (f >> k) & 1 == 1)
static func wo(w: PackedFloat32Array, i: float) -> Vector3:
	var n := w.size() / FELD; i = clampf(i, 0.0, n - 1.001); var a := int(i); var u := i - a; var o := a * FELD; return Vector3(w[o], w[o + 1], w[o + 2]).lerp(Vector3(w[o + FELD], w[o + FELD + 1], w[o + FELD + 2]), u)
static func ebene(p: Vector3) -> float: return 0.0 if absf(p.x) < 90.0 or p.x < 0.0 or p.x > 260.0 else -1e9          ## Boden des Pruefstands (Platte bei 0)

func messe(o: Dictionary) -> Dictionary:
	laden(); var e := {v = [], w = [], alter = [], neben = [], rueck = 0, boden = 0.0, n = 0, us = 0, je = {}, wv = [], ww = [], fern = 0.0}
	for f: Dictionary in fahrten: if not o.has("nur") or f.name in o.nur: _fahrt(f, o, e)
	var r := {n = e.n, rueck = e.rueck, boden = e.boden, us = float(e.us) / maxi(e.n, 1), je = e.je, fern = e.fern}
	for k: Array in [["v", "sprung"], ["w", "winkel"], ["wv", "echt"], ["ww", "echtw"]]: var a: Array = e[k[0]]; a.sort(); r[k[1]] = a.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / a.size(); r[k[1] + "99"] = a[int(a.size() * .99)]; r[k[1] + "max"] = a[-1]
	(e.alter as Array).sort(); (e.neben as Array).sort(); r.alter = e.alter[e.alter.size() / 2]; r.alter95 = e.alter[int(e.alter.size() * .95)]; r.neben = e.neben[int(e.neben.size() * .99)]; r.nebenmax = e.neben[-1]; return r
func _fahrt(f: Dictionary, o: Dictionary, e: Dictionary) -> void:
	var lz := float(o.get("laufzeit", 150.0)); var sw := float(o.get("schwank", 40.0)); var ve := float(o.get("verlust", 3.0)); var fall := str(o.get("fall", "")); var w: PackedFloat32Array = f.werte; var n: int = f.n; var r := RandomNumberGenerator.new(); r.seed = hash([f.name, o.get("saat", 11)])
	var alt: Node3D = null; var neu: RefCounted = null; if o.has("alt"): alt = _altes(o.alt)
	else: neu = Wiedergabe.new(); neu.boden = ebene; neu.nah = float(o.get("nah", 0.0)); neu.laufzeit = lz
	var st := Zustand.new(); var j := 0.0; var i := 0; var post := []; var letzte_an := 0.0; var schub := 0.0; var steht := 0.0; var hw := 1000.0 / float(o.get("fps", 60.0)); var jeder := int(o.get("jeder", 2)); var p0 := Vector3.INF; var q0 := Quaternion.IDENTITY; var v0 := Vector3.INF; var w0 := Vector3.ZERO; var bild := 0; var naechst := 0.0; var schritt := 1000.0 / 60.0; var spitze := 0.0; var neb := 0.0; var hing := -1; var sprung_i := -1e6; for k in n - 1: if wo(w, k).distance_to(wo(w, k + 1)) > 3.0: sprung_i = k
	var z0 := 7000.0; var gez := []; while i < n:
		bild += 1; var echt := hw
		if fall == "selbst": echt = r.randf_range(70.0, 300.0) if bild % 60 == 0 else r.randf_range(12.0, 45.0)
		j += echt
		while i < n:                                                                                   # Absender: ein Physikschritt
			if fall == "haengt" and i % 300 == 299 and i != hing: hing = i; steht += 300.0
			if naechst + steht > j: break
			if i % jeder == 0:
				lies(st, w, i); var b := Paket.packe(st, {} if alt else {com = COM}, int(z0 + naechst + steht)); if o.get("mit_alt", 0) > 0 and i >= 2: b = Paket.mit_alten(b, _alte(w, i, int(o.mit_alt), jeder))
				var ab := naechst + steht; if fall == "ruckt": if ab > schub: schub = ab + r.randf_range(15.0, 130.0)
				var raus := maxf(ab, schub) if fall == "ruckt" else ab
				var an := raus + lz + r.randf_range(-sw, sw); if fall == "wlan": an = raus + lz - 5.0 * log(maxf(r.randf(), 1e-6)); if fall == "wlan" and fmod(raus, 1300.0) < 90.0: an = maxf(an, raus + lz + 90.0 - fmod(raus, 1300.0))
				if r.randf() * 100.0 >= ve and not (fall == "loch" and fmod(naechst, 5000.0) < 400.0 and naechst > 2500.0) and an > letzte_an: letzte_an = an; post.append([an, b])          # ueberholte Pakete wirft ENet weg
			i += 1; naechst += schritt
		while post.size() and post[0][0] <= j:
			var x: Array = post.pop_front(); var d := Paket.entpacke(x[1])
			if alt: alt.probe_ms = x[0] if o.get("faden", false) else j; alt.paket(d)
			else: neu.nimm(d, x[0])                                                                    # der Netz-Faden stempelt die echte Ankunft
		var ort: Vector3; var q: Quaternion; var u0 := Time.get_ticks_usec()
		if alt: alt.probe_ms = j + r.randf_range(-1.0, 1.0); alt._process(minf(echt, 66.7) * .001)
		else: neu.lauf(j, echt); neu.fuelle(_st, echt)
		if (alt._puffer if alt else neu.l).is_empty(): continue
		e.us += Time.get_ticks_usec() - u0; if alt: ort = alt.st.transform.origin; q = alt.st.transform.basis.get_rotation_quaternion()
		else: ort = neu.ort; q = neu.dreh
		var soll_i := (j - steht) / schritt; if soll_i > sprung_i - 5.0 and soll_i < sprung_i + 90.0: p0 = Vector3.INF; v0 = Vector3.INF; continue          # Aufstellen nach dem Sturz: das ist ein echter Sprung
		if soll_i > 60.0 and soll_i < n - 2 and p0 != Vector3.INF:
			var s := echt * .001; var v := (ort - p0) / s; var dq := q * q0.inverse(); if dq.w < 0.0: dq = -dq
			var om := Vector3(dq.x, dq.y, dq.z) * 2.0 / s; e.n += 1; e.boden = maxf(e.boden, ebene(ort) - ort.y - .06)
			if v0 != Vector3.INF:
				var sp := (v - v0).length(); e.v.append(sp); e.w.append(rad_to_deg((om - w0).length() * s)); spitze = maxf(spitze, sp); if o.has("spur") and sp > float(o.spur) and neu: print("      %s %.2f s: Sprung %.2f m/s, Rest %.3f/%.2f, rollt %s, seit Paket %.0f ms, Abstand %.0f" % [f.name, j * .001, sp, neu._rest.length(), neu._rest_v.length(), neu.rollt, neu.t - neu.l[-1].z, neu.abstand])
				var a := wo(w, soll_i); var b_ := wo(w, soll_i - s * 60.0); var c := wo(w, soll_i - s * 120.0); e.wv.append(((a - b_) - (b_ - c)).length() / s); e.ww.append(0.0)
			var vor := q * Vector3.FORWARD; var oi := int(clampf(soll_i, 0, n - 1)) * FELD; var echt_v := Vector3(w[oi + 7], w[oi + 8], w[oi + 9]); if (ort - p0).dot(vor) < -.004 and echt_v.dot(vor) > -.02 and int(w[oi + 29]) & 32 == 0: e.rueck += 1
			var best := 1e9; var wann := 0.0; for m in range(-60, 700, 20): var d2 := wo(w, soll_i - m / schritt).distance_squared_to(ort); if d2 < best - 1e-7: best = d2; wann = m
			var grob := wann; for m in range(-16, 20, 4): var d2 := wo(w, soll_i - (grob + m) / schritt).distance_squared_to(ort); if d2 < best - 1e-7: best = d2; wann = grob + m
			if echt_v.length() > 3.0: e.alter.append(wann)
			e.neben.append(sqrt(best)); neb = maxf(neb, sqrt(best)); if neu: var ti: float = (neu.t - z0 - steht) / schritt; if ti > 0.0: e.fern = maxf(e.fern, wo(w, ti).distance_to(ort))
			v0 = v; w0 = om
		p0 = ort; q0 = q
	e.je[f.name] = [snappedf(spitze, .1), snappedf(neb, .01)]; if alt: alt.free()
var _st := Zustand.new()
static func _alte(w: PackedFloat32Array, i: int, n: int, jeder: int) -> Array:
	var l := []; for k in range(1, n + 1): var q := i - k * jeder; if q >= 0: var o := q * FELD; l.append({vor = roundi(k * jeder * 1000.0 / 60.0), pos = Vector3(w[o], w[o + 1], w[o + 2]), rot = Quaternion(w[o + 3], w[o + 4], w[o + 5], w[o + 6]).normalized(), velocity = Vector3(w[o + 7], w[o + 8], w[o + 9]) - Vector3(w[o + 10], w[o + 11], w[o + 12]).cross(Quaternion(w[o + 3], w[o + 4], w[o + 5], w[o + 6]).normalized() * COM)})
	return l
## Frueheres mitfahrer.gd zum Vergleich: nur die Uhr wird getauscht
func _altes(weg: String) -> Node3D:
	var S := GDScript.new(); S.source_code = FileAccess.get_file_as_string(weg).replace("Time.get_ticks_usec() * .001", "probe_ms") + "\nvar probe_ms := 0.0\n"; if S.reload() != OK: return null
	var k: Node3D = S.new(); (Engine.get_main_loop() as SceneTree).root.add_child(k); k.set_process(false); k.setup(2, "Probe", Color.RED, {}); return k
