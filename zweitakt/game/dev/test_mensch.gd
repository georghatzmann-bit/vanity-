extends "res://dev/pruef_lenken.gd"
## Ein nachgemachter Mensch faehrt mit reinen An/Aus-Tasten (A D W S) echte Strassen aus den Spieldaten. Er sieht hoechstens 25 m voraus, reagiert 0,2 s zu spaet,
## haelt jede Taste mindestens 0,08 s und kennt sein Moped nur aus einem kurzen Probelenken. Kein Bild noetig. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_mensch.gd -- [--only=ecken,slalom,land,ort] [--moped=s51,eride] [--assist=0.6] [--laut]
## ecken, slalom, land: ebene Platte mit den Strassen als Linien (unter 2 Minuten fuer alle neun). ort: das echte Heimsheim mit Haeusern, je Moped ein eigener Aufruf.
const EBENE := 600.0
## 90-Grad-Ecken: Verbindungen aus baked/leben/netz.json, von eng (Wohnstrasse) bis weit (Hauptstrasse). + = rechts, - = links
const ECKEN := [["Leonberger > Hauptstrasse", 607], ["Moensheimer > J.-Hornung", 1550], ["Blossenberg > Linden", 1080], ["Linden > Blossenberg", 1077], ["Moensheimer > Flachter Pfad", 1272], ["Moensheimer > Graf-Eberhard", 1505]]
const LAND := [["Pforzheimer Strasse", 278], ["Hausener Strasse", 123], ["Leonberger Strasse", 300], ["Moensheimer Strasse", 394]]
## Quer durch den Ort, rund 3 km
const ORT := [Vector2(17, 1088), Vector2(-160, 345), Vector2(413, 604), Vector2(14, 975), Vector2(-160, 345), Vector2(-293, 330)]
var netz: RefCounted; var karte: Dictionary; var platte: StaticBody3D; var netz_da := false
func liste() -> Array: return ["ecken", "slalom", "land"]

## ---- Der Mensch -----------------------------------------------------------------------------------------------------------
class Mensch extends RefCounted:
	const SPAET := 0.2; const HALTEN := 0.08; const SICHT := 25.0
	var p := PackedVector2Array(); var frei := PackedFloat32Array(); var k := 0; var fertig := false; var tempo := 12.0; var bremst := 4.5
	var kann := [[0.0, 2.0]]            ## Probelenken: [Tempo m/s, Radius m] bei voll gehaltener Taste
	var auf := 0.12; var ab := 0.10     ## Probelenken: so traege kommt die Kurve (s), so traege geht sie weg
	var bild: Array = []; var taste: Array = []; var lenk := 0; var seit := 1.0; var gas := 0; var fuss := 0; var g_seit := 1.0; var anschlaege := 0
	var ziel := 0.0; var neben := 0.0; var summe := 0.0; var n := 0
	func radius(v: float) -> float:
		for i in kann.size() - 1: if v <= kann[i + 1][0]: return lerpf(kann[i][1], kann[i + 1][1], (v - kann[i][0]) / (kann[i + 1][0] - kann[i][0]))
		return kann[-1][1] * pow(v / kann[-1][0], 2.0)
	## So schnell traut er sich durch eine Kurve mit Radius r
	func traut(r: float) -> float:
		var v := 2.5; while v < 45.0 and radius(v + 0.25) * 1.35 <= r: v += 0.25
		return v
	## Spurmitte rein, seine Linie raus: er holt aus und schneidet, zur Strassenmitte hin bis breit Meter, zum Bordstein hin hoechstens 0,1 m
	func linie(q: PackedVector2Array, breit := 1.6) -> void:
		var o := PackedVector2Array(); var rest := 0.0; o.append(q[0])
		for i in q.size() - 1:
			var d := q[i].distance_to(q[i + 1]); var t := 1.0 - rest
			while t <= d: o.append(q[i].lerp(q[i + 1], t / d)); t += 1.0
			rest = d - (t - 1.0)
		p = o.duplicate()
		for _r in 160 if breit > 0.0 else 0:
			for i in range(3, p.size() - 3):
				var ri := (o[i + 1] - o[i - 1]).normalized(); var re := Vector2(-ri.y, ri.x); var w := p[i].lerp((p[i - 3] + p[i + 3]) * 0.5, 0.5) - o[i]
				p[i] = o[i] + re * clampf(w.dot(re), -breit, minf(breit, 0.1)) + ri * clampf(w.dot(ri), -1.0, 1.0)
		frei.resize(p.size()); k = 0; fertig = false; bild.clear(); taste.clear(); lenk = 0; anschlaege = 0; neben = 0.0; summe = 0.0; n = 0
		for i in p.size():
			var a := p[maxi(i - 3, 0)]; var c := p[mini(i + 3, p.size() - 1)]; frei[i] = traut(3.0 / maxf(absf((p[i] - a).angle_to(c - p[i])), 0.001))
	func tick(dt: float, b: Object) -> Dictionary:
		var x: Vector3 = b.global_position; var bl: Vector3 = b._B.x.cross(Vector3.UP); var q := Vector2(x.x, x.z); bild.append([q, absf(b.st.speed), atan2(-bl.x, bl.z), -b._w.y])
		var best := 1e9; for i in range(k, mini(k + 10, p.size())): var d := q.distance_squared_to(p[i]); if d < best: best = d; k = i
		if k >= p.size() - 4: fertig = true
		var quer := absf((q - p[k]).cross((p[mini(k + 1, p.size() - 1)] - p[maxi(k - 1, 0)]).normalized())); neben = maxf(neben, quer); summe += quer; n += 1
		var h := roundi(SPAET / dt); if bild.size() > h + 1: bild.pop_front()
		var alt: Array = bild[0]; var v: float = alt[1]; var dreht := v / radius(v)
		# wohin will er, was wird aus dem, was er schon gedrueckt hat
		var kommt := 0.0; var r: float = alt[3]; var w: float = alt[2]; var wo: Vector2 = alt[0]
		for t: float in taste: var zu := t * dreht; r += (zu - r) * (1.0 - exp(-dt / (auf if absf(zu) > absf(r) or zu * r < 0.0 else ab))); kommt += r * dt; wo += Vector2(sin(w + kommt), -cos(w + kommt)) * v * dt
		kommt += r * ab
		var kk := k; best = 1e9; for i in range(maxi(k - 3, 0), mini(k + 10, p.size())): var d := wo.distance_squared_to(p[i]); if d < best: best = d; kk = i
		var z := p[mini(kk + roundi(clampf(1.5 + v * (0.35 + 0.02 * v), 3.0, SICHT)), p.size() - 1)] - wo
		var fehl := wrapf(atan2(z.x, -z.y) - w - kommt, -PI, PI); var tipp := dreht * HALTEN * HALTEN / (HALTEN + auf); var zone := clampf(tipp * 1.1, 0.025, 0.12) * (0.5 if lenk != 0 and signf(fehl) == lenk else 1.0)
		var nun := int(signf(fehl)) if absf(fehl) > zone else 0; seit += dt; if seit < HALTEN: nun = lenk
		if nun != lenk: seit = 0.0; if nun != 0: anschlaege += 1
		lenk = nun; taste.append(float(nun)); if taste.size() > h: taste.pop_front()
		# Tempo: nur was er in 25 m sieht
		ziel = tempo; for i in range(kk, mini(kk + int(SICHT), p.size())): ziel = minf(ziel, sqrt(frei[i] * frei[i] + 2.0 * bremst * maxf(i - kk - v * 0.1, 0.0)))
		var g := 1 if v < ziel - 0.25 else 0; var s := 1 if v > ziel + 0.5 else 0; g_seit += dt
		if g_seit > HALTEN and (g != gas or s != fuss): gas = g; fuss = s; g_seit = 0.0
		return {gas = float(gas), bremse = float(fuss), lenk = float(nun)}

func _netz() -> void:
	if netz_da: return
	netz_da = true; netz = load("res://scripts/life/netz.gd").new(); netz.laden(); karte = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json"))
	platte = _box(Vector3(9000, 2, 9000), Vector3(0, EBENE - 1.0, 0))
func _punkte(ids: Array) -> PackedVector2Array:
	var o := PackedVector2Array(); for i: int in ids: for k in netz._n[i]: o.append(netz.flach(i, k))
	return o
## Ausschnitt einer Linie von Laenge a vor bis b nach der Stelle s
func _stueck(q: PackedVector2Array, von: float, bis: float) -> PackedVector2Array:
	var o := PackedVector2Array(); var s := 0.0
	for i in q.size(): if i > 0: s += q[i].distance_to(q[i - 1]); if s >= von and s <= bis: o.append(q[i])
	return o
func _lang(q: PackedVector2Array) -> float:
	var s := 0.0; for i in q.size() - 1: s += q[i].distance_to(q[i + 1])
	return s
## Alle Strassenstuecke in der Naehe: [a, b, halbe Breite]
func _strassen(m: Vector2, weit := 90.0) -> Array:
	var o := []
	for ro: Dictionary in karte.roads:
		if ro.k in ["footway", "path", "steps", "track"]: continue
		for i in ro.p.size() - 1:
			var a := Vector2(karte.nodes[ro.p[i]][0], karte.nodes[ro.p[i]][1]); var c := Vector2(karte.nodes[ro.p[i + 1]][0], karte.nodes[ro.p[i + 1]][1])
			if Geometry2D.get_closest_point_to_segment(m, a, c).distance_to(m) < weit: o.append([a, c, float(ro.w) * 0.5])
	return o
## Meter neben der Fahrbahn (0 = drauf). In den Ecken 4 m ausgerundet wie der echte Bordstein
func _daneben(q: Vector2, st: Array) -> float:
	var a := 1e9; var c := 1e9; var ra := Vector2.ZERO
	for s: Array in st:
		var f := Geometry2D.get_closest_point_to_segment(q, s[0], s[1]); var d: float = f.distance_to(q) - s[2]; var r := (q - f).normalized()
		if d < a:
			if absf(r.dot(ra)) < 0.6: c = a
			a = d; ra = r
		elif d < c and absf(r.dot(ra)) < 0.6: c = d
	if a <= 0.0: return 0.0
	return minf(a, maxf(0.0, 4.0 - Vector2(4.0 - a, 4.0 - c).length())) if c < 4.0 and a < 4.0 else a

## Kurzes Probelenken: wie eng faehrt das Ding bei 20, 30, 45 und 70 km/h? Danach weiss er, was er sich trauen kann
var _probe_t := {}
func _kennen(id: String, m: Mensch) -> void:
	var key := id + str(args.get("assist", ""))
	if not _probe_t.has(key):
		var t := [[0.0, 2.0]]
		for v: float in [20.0, 30.0, 45.0, 70.0]:
			rein(id); await place(0, 0, 0, EBENE); launch(v / 3.6); await sim(0.4, func(_t): fest(v); return false); var s := [0.0, 0.0]
			await sim(1.3, func(tt):
				fest(v, 1.0)
				if tt > 0.7: s[0] += absf(b._w.y); s[1] += Vector2(b._v.x, b._v.z).length()
				return b.st.crashed)
			t.append([v / 3.6, s[1] / maxf(s[0], 0.01)])
			if v == 45.0:                                                     # wie schnell kommt die Kurve, wie schnell geht sie weg (Flaeche unter der Antwort)
				var voll := absf(b._w.y); var z := [0.0, 0.0]; await sim(0.8, func(_t): fest(v); z[1] += absf(b._w.y) / voll / HZ; return false)
				await sim(0.8, func(_t): fest(v, 1.0); z[0] += (1.0 - absf(b._w.y) / voll) / HZ; return false); _probe_t[key + "z"] = z
		_probe_t[key] = t
	m.kann = _probe_t[key]; m.auf = clampf(_probe_t[key + "z"][0], 0.04, 0.5); m.ab = clampf(_probe_t[key + "z"][1], 0.04, 0.5)
func _hin(m: Mensch, v: float) -> void:
	var r := (m.p[4] - m.p[0]).normalized(); await place(m.p[0].x, m.p[0].y, atan2(-r.x, -r.y), EBENE); launch(v / 3.6)

func t_ecken() -> void:
	_netz(); var ges := {}
	for id: String in mopeds(ALLE):
		var zeile := ""; var alle := 0; var gut := 0; var sch := 0.0; var weg := []
		for v: float in [30.0, 40.0, 50.0]:
			var tempo_in := 0.0; var zeit := 0.0; var drau := 0
			for e: Array in ECKEN:
				var m := Mensch.new(); await _kennen(id, m); rein(id); var t: Dictionary = netz.teile[e[1]]; var a := _punkte([int(t.a)]); var la := _lang(a); var q := _punkte([int(t.a), e[1], int(t.b)])
				m.tempo = v / 3.6; m.linie(_stueck(q, maxf(la - 42.0, 0.0), la + float(t.l) + 34.0)); var st := _strassen(netz.flach(e[1], 0)); await _hin(m, v)
				var o := {d = 0.0, min = 99.0, wo = 0}; var tt := await sim(20.0, func(_t):
					b.drive = m.tick(1.0 / HZ, b); var d := _daneben(Vector2(b.global_position.x, b.global_position.z), st); if d > o.d: o.d = d; o.wo = m.k
					o.min = minf(o.min, b.st.speed * 3.6); return m.fertig or b.st.crashed)
				var g: bool = not b.st.crashed and m.fertig and o.d < 0.25; alle += 1; if g: gut += 1; drau += 1
				else: weg.append("%s @%.0f %s" % [e[0], v, "STURZ" if b.st.crashed else ("%.1f m daneben" % o.d if m.fertig else "kommt nicht an")])
				tempo_in += o.min / ECKEN.size(); zeit += tt; sch = maxf(sch, o.d)
				if args.has("laut"): print("        %s %.0f km/h %-30s daneben %.2f m (bei %d m), neben der Linie %.2f, engste Stelle %.0f km/h, %.1f s, %d Tasten" % [id, v, e[0], o.d, o.wo, m.neben, o.min, tt, m.anschlaege])
			zeile += "%.0f: %d/%d, Ecke mit %.0f km/h, %.1f s   " % [v, drau, ECKEN.size(), tempo_in, zeit / ECKEN.size()]
		ok("%s Ecken" % id, gut == alle, "%d/%d auf der Fahrbahn (%.1f m)  %s %s" % [gut, alle, sch, zeile, " | ".join(PackedStringArray(weg))])

## Slalom: Huetchen alle 18 m, abwechselnd links und rechts vorbei, 45 km/h
func t_slalom() -> void:
	_netz()
	for id: String in mopeds(ALLE):
		var m := Mensch.new(); await _kennen(id, m); rein(id); var q := PackedVector2Array()
		for i in 240: q.append(Vector2(sin(maxf(i - 40.0, 0.0) / 18.0 * PI) * 0.0, -float(i)))
		for i in q.size(): var s := i - 31.0; if s > 0.0 and s < 180.0: q[i].x = 1.6 * sin(s / 18.0 * PI)
		m.linie(q, 0.0); m.tempo = 45.0 / 3.6; m.frei.fill(99.0); await _hin(m, 45.0); var o := {eng = 99.0, um = 0, l = Vector2.ZERO, v = 0.0, n = 0}; o.l = Vector2(b.global_position.x, b.global_position.z)
		await sim(30.0, func(_t):
			b.drive = m.tick(1.0 / HZ, b); var p := Vector2(b.global_position.x, b.global_position.z)
			for k in 10:
				var z := -(40.0 + k * 18.0); if o.l.y > z and p.y <= z: var ab := p.x * (1.0 if k % 2 == 0 else -1.0); o.eng = minf(o.eng, ab); if ab < 0.3: o.um += 1
			o.l = p; o.v += b.st.speed * 3.6; o.n += 1; return m.fertig or b.st.crashed)
		ok("%s Slalom" % id, o.um == 0 and not b.st.crashed and o.v / o.n > 41.0, "18 m bei %.0f km/h: %d von 10 Huetchen beruehrt, knappster Abstand %.2f m, %d Tasten" % [o.v / o.n, o.um, o.eng, m.anschlaege])

## Landstrasse mit 80 bis 100. Langsame Mopeds bekommen Schub von aussen, hier geht es nur ums Lenken
func t_land() -> void:
	_netz()
	for id: String in mopeds(ALLE):
		var z := ""; var gut := true
		for v: float in [80.0, 100.0]:
			var mitte := 0.0; var weit := 0.0; var t90 := 0; var n := 0
			for e: Array in LAND:
				var m := Mensch.new(); await _kennen(id, m); rein(id); m.linie(_stueck(_punkte([e[1]]), 20.0, 640.0), 0.4); m.tempo = v / 3.6; await _hin(m, v); var o := {um = 0}
				await sim(60.0, func(_t):
					var d := m.tick(1.0 / HZ, b); b.drive = d; var X: Vector3 = b._B.x; var f := Vector3.UP.cross(X).normalized(); if d.bremse < 0.5: b._dv += f * clampf((minf(v / 3.6, m.tempo) - b._v.dot(f)) * 0.1, 0.0, 0.08)
					return m.fertig or b.st.crashed)
				gut = gut and not b.st.crashed and m.neben < 1.2; mitte += m.summe / m.n / LAND.size(); weit = maxf(weit, m.neben); t90 += m.anschlaege; n += m.p.size()
				if args.has("laut"): print("        %s %.0f km/h %-22s Mittel %.2f m, groesste %.2f m, %.1f Tasten je 100 m%s" % [id, v, e[0], m.summe / m.n, m.neben, m.anschlaege * 100.0 / m.p.size(), " STURZ " + str(b.crash.reason) if b.st.crashed else ""])
			z += "%.0f km/h: neben der Spurmitte im Mittel %.2f m, hoechstens %.2f m, %.1f Tasten je 100 m   " % [v, mitte, weit, t90 * 100.0 / n]
		ok("%s Landstrasse" % id, gut, z)

## Das echte Heimsheim (Haeuser, Bordsteine, Schilder, Baeume), rund 3 km ohne Verkehr. Angestossen = Tempo voraus bricht in einem Takt um mehr als 0,8 m/s ein
func _run() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if a.get("only", "") != "ort": await super._run(); return
	args = a; game = root.get_node("Game"); game.settings = game.default_settings(); game.settings.pannen = false; game.settings.verschleiss = "aus"; game.state = game.new_state(); Eingabe.setup()
	netz = load("res://scripts/life/netz.gd").new(); netz.laden(); netz_da = true
	var welt: Node3D = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); world = welt; netz.boden = welt.sys.ground
	platte = _box(Vector3(600, 2, 600), Vector3(0, EBENE - 1.0, 0)); var kam := Camera3D.new(); root.add_child(kam); kam.current = true
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; await physics_frame
	for id: String in mopeds(["s51"]): await _ort(id, kam)
	print("%d Pruefungen, %d Fehler" % [checks, fails]); quit(fails)
## Der Mensch sieht Laternen und Kuebel, die auf seiner Linie stehen, und faehrt daran vorbei: Linie dort bis 1,5 m verschieben, weich hin und zurueck
func _ausweichen(q: PackedVector2Array) -> PackedVector2Array:
	var r3 := b.get_world_3d().direct_space_state; var f := PhysicsShapeQueryParameters3D.new(); var k := SphereShape3D.new(); k.radius = 0.75; f.shape = k; f.collision_mask = 3; f.exclude = [b.get_rid()]
	var weg := PackedFloat32Array(); weg.resize(q.size()); var zahl := 0
	for i in range(1, q.size() - 1):
		var n := (q[i + 1] - q[i - 1]).normalized().orthogonal()
		for o: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
			var p := q[i] + n * o; f.transform.origin = Vector3(p.x, world.sys.ground.ground_y(p.x, p.y) + 0.95, p.y)
			if r3.intersect_shape(f, 1).is_empty(): weg[i] = o; break
		if weg[i] != 0.0: zahl += 1
	var weit := weg.duplicate(); for i in q.size(): for j in range(maxi(0, i - 3), mini(q.size(), i + 4)): if absf(weg[j]) > absf(weit[i]): weit[i] = weg[j]
	var aus := q.duplicate()
	for i in range(1, q.size() - 1):
		var s := 0.0; var z := 0; for j in range(maxi(0, i - 4), mini(q.size(), i + 5)): s += weit[j]; z += 1
		aus[i] = q[i] + (q[i + 1] - q[i - 1]).normalized().orthogonal() * s / z
	print("     %d m der Linie waren zugestellt" % zahl); return aus
func _ort(id: String, kam: Camera3D) -> void:
	var m := Mensch.new(); await _kennen(id, m); rein(id); var ids := PackedInt32Array()
	for i in ORT.size() - 1:
		for t in netz.route(ORT[i], ORT[i + 1]): if ids.is_empty() or ids[-1] != t: ids.append(t)
	var q := PackedVector2Array(); for p: Vector3 in netz.linie(ids, 2.0, 1.0): if q.size() < int(str(args.get("meter", "3100"))): q.append(Vector2(p.x, p.z))
	if args.has("von"): q = q.slice(int(str(args.von)))      # nur ein Stueck der Strecke, zum Nachsehen
	var namen := PackedStringArray(); for i in ids: if i < netz.spuren and (namen.is_empty() or namen[-1] != netz.strasse(i)): namen.append(netz.strasse(i))
	if args.has("laut"): print("     Weg: ", ", ".join(namen))
	m.tempo = float(str(args.get("tempo", "50"))) / 3.6; m.linie(_ausweichen(q), 0.35); var r := (m.p[4] - m.p[0]).normalized(); var gy: float = world.sys.ground.ground_y(m.p[0].x, m.p[0].y)
	kam.global_position = Vector3(m.p[0].x, gy + 5.0, m.p[0].y); for i in 60: await physics_frame
	await place(m.p[0].x, m.p[0].y, atan2(-r.x, -r.y), gy + 0.05); var o := {weg = 0.0, stoss = 0, sturz = 0, alt = 0.0, war = false, l = b.global_position, t = 0.0, wo = [], ruhe = 0.0}
	await sim(float(str(args.get("sek", "420"))), func(_t):
		b.drive = m.tick(1.0 / HZ, b); kam.global_position = b.global_position + Vector3(0, 5, 0); o.t += 1.0 / HZ; o.weg += Vector2(b.global_position.x - o.l.x, b.global_position.z - o.l.z).length(); o.l = b.global_position; o.ruhe -= 1.0 / HZ
		if absf(o.alt - b.st.speed) > 0.8 and o.ruhe < 0.0: o.stoss += 1; o.ruhe = 1.0; o.wo.append("%s nach %.0f m, %.0f auf %.0f km/h, Fahrwerk %d/%d, %s%s" % [b.global_position.round(), o.weg, o.alt * 3.6, b.st.speed * 3.6, b.wf.ob, b.wr.ob, ",".join(b.get_colliding_bodies().map(func(z): return str(z.get_path()).right(40))), " STURZ " + str(b.crash.reason) if b.st.crashed else ""])
		if args.has("ab") and o.weg > float(args.ab) and o.weg < float(args.ab) + 40.0 and m.n % 6 == 0: print("     %.1f m %s k%d Linie %s neben %.2f soll %.0f ist %.0f km/h, frei %.0f, Taste %d gas %d bremse %d Lean %.0f Kurs %.2f" % [o.weg, b.global_position.snappedf(0.1), m.k, m.p[m.k].snappedf(0.1), Vector2(b.global_position.x, b.global_position.z).distance_to(m.p[m.k]), m.ziel * 3.6, b.st.speed * 3.6, m.frei[m.k] * 3.6, m.lenk, m.gas, m.fuss, deg(b.st.lean), m.bild[-1][2]])
		if args.has("genau") and o.weg > float(args.genau) and o.weg < float(args.genau) + float(str(args.get("lang", "5"))): print("     %.2f m %s v %s w %s Lean %.0f Nase %.0f Raeder %s/%s N %.0f %.0f n %s %s Weg %.2f %.2f trifft %s Schlag %s" % [o.weg, b.global_position.snappedf(0.01), b._v.snappedf(0.1), b._w.snappedf(0.1), deg(b.st.lean), deg(b.st.pitch), b.wf.ob, b.wr.ob, b.wf.N, b.wr.N, b.wf.cn.snappedf(0.01), b.wr.cn.snappedf(0.01), b.wf.s, b.wr.s, ",".join(b.get_colliding_bodies().map(func(z): return str(z.get_path()).right(30))), b.crash.last_impact])
		o.alt = b.st.speed; if b.st.crashed and not o.war: o.sturz += 1
		o.war = b.st.crashed; return m.fertig or o.sturz > 2)
	ok("%s Ort" % id, m.fertig and o.stoss == 0 and o.sturz == 0, "%.0f m in %.0f s = %.0f km/h, angestossen %d, Stuerze %d, neben der eigenen Linie im Mittel %.2f m, hoechstens %.2f m, %.1f Tasten je 100 m %s" % [o.weg, o.t, o.weg / o.t * 3.6, o.stoss, o.sturz, m.summe / m.n, m.neben, m.anschlaege * 100.0 / o.weg, " | ".join(PackedStringArray(o.wo))])
