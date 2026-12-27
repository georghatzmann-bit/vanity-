extends SceneTree
## BEDIENUNG UND SITZENDE: An jedem Platz sitzt einer (echte Figur, zufuss_sitz.gd), die Bedienung bringt ihm das Tablett. Wie nah kommen sich die beiden? Knochen als Kapseln, 60 Bilder je Sekunde. Dazu: Haende am Tablett, Tablett gegen seine Haende.
##   tools/run.sh --headless --script res://dev/test_mcd_nah.gd -- [--plaetze=16,18-24] [--voll=1 alle Plaetze am Tisch besetzt] [--viel=1 jede Zeile zeigen]
##   mit Bild: tools/run.sh 640x360 --script res://dev/test_mcd_nah.gd -- --plaetze=20 --bild=/tmp/r --kam=seite,vorn,spieler --von=-1.6 --bis=2.4 --n=8       (von/bis = Sekunden um das Hinstellen)
const DT := 1.0 / 60.0; const GRENZE := -.02          ## so weit duerfen sich die Kapseln ueberschneiden (Stoff und Haut geben nach)
var m: Node; var arg := {}; var gut := 0; var schlecht := 0; var nz: Node; var b: Node3D
class Nummern extends Node:
	var d := {}
	func nummer_knoten(n: int) -> Node3D: return d.get(n)
class Esser extends RefCounted:
	var r: Node3D; var g: RefCounted; var s: Node; var nr := 0
const TEILE := [["Rumpf", "pelvis", "neck_01", .115], ["Schultern", "upperarm_l", "upperarm_r", .065], ["Kopf", "neck_01", "head", .06], ["Schaedel", "head", "", .105], ["Oberarm_l", "upperarm_l", "lowerarm_l", .046], ["Oberarm_r", "upperarm_r", "lowerarm_r", .046], ["Unterarm_l", "lowerarm_l", "hand_l", .037], ["Unterarm_r", "lowerarm_r", "hand_r", .037], ["Hand_l", "hand_l", "middle_01_l", .030], ["Hand_r", "hand_r", "middle_01_r", .030], ["Schenkel_l", "thigh_l", "calf_l", .072], ["Schenkel_r", "thigh_r", "calf_r", .072], ["Wade_l", "calf_l", "foot_l", .052], ["Wade_r", "calf_r", "foot_r", .052]]
func _initialize() -> void: _run.call_deferred()
func p(ok: bool, t: String) -> void:
	if ok: gut += 1
	else: schlecht += 1
	print(("ok   " if ok else "FEHLER ") + t)
static func kapseln(r: Node3D) -> Array:
	var o := []; var x: Transform3D = r.global_transform
	for t: Array in TEILE:
		var a: Vector3 = x * (r.P[r.bi[t[1]]] as Vector3); var e: Vector3 = x * (r.P[r.bi[t[2]]] as Vector3) if t[2] != "" else x * ((r.P[r.bi.head] as Vector3) + r.R[r.bi.head] * Vector3(0, .09, -.015))
		if t[0] == "Schaedel": a = e
		if t[0].begins_with("Hand"): var h: int = r.bi[t[1]]; e = a + x.basis * ((r.R[h] as Quaternion) * ((r.rh[r.bi[t[2]]] as Vector3) - r.rh[h]))          # die Finger rechnet die Figur erst spaeter, ihr Ort in P ist von vorher
		o.append([t[0], a, e, t[3]])
	return o
static func ab(a: Array, c: Array) -> float: var q := Geometry3D.get_closest_points_between_segments(a[1], a[2] + Vector3(0, .0001, 0), c[1], c[2] + Vector3(0, .0001, 0)); return q[0].distance_to(q[1]) - a[3] - c[3]
func esser(nr: int) -> Esser:
	var e := Esser.new(); e.nr = nr; var pl: Dictionary = m.platz(nr); e.r = load("res://scripts/bike/rider.gd").new(); root.add_child(e.r); e.r.setup("fahrer", null); e.r.helm_ab(true); e.r.set_process(false); e.g = load("res://scripts/bike/zufuss_gang.gd").new(); e.g.an(e.r, pl.gang, pl.gier); e.g.setze(pl.gang, pl.gier)
	e.s = load("res://scripts/bike/zufuss_sitz.gd").new(); root.add_child(e.s); e.s.gang = e.g; e.s.stuhl_setze = m.stuhl_setze; e.s.stuhl_ruhe = m.stuhl; e.s.helm_auto = false; e.s.zeigen = true; e.s.gleich_da(pl); for i in 100: e.s.bild(DT)
	return e
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var g: Node = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false
	m = load("res://scripts/shop/mcd.gd").new(); root.add_child(m); m.lade_jetzt(); await process_frame; b = m.bedienung
	m.netz.free(); m.besuch.free(); nz = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); var nu := Nummern.new(); m.besuch = nu; m.add_child(nu); var c := Camera3D.new(); root.add_child(c); c.global_position = m.welt(Vector2(2.2, 7.5), 1.6); c.make_current()
	for n: Node in [m, b, nz]: n.set_process(false)
	m.gaeste.free(); m.gaeste = null; if m.tuer: m.tuer.free(); m.tuer = null
	if m.klang: m.klang.free(); m.klang = null
	if arg.has("bild"): licht()
	while b.kraefte.is_empty(): b._process(.05); b._vorbereiten(); await create_timer(.02).timeout
	b.kraefte.resize(1); (b.kraefte[0] as Node).set_process(false); var liste: Array[int] = []
	for q: String in str(arg.get("plaetze", "1-63")).split(","): var z := q.split("-"); for i in range(int(z[0]), int(z[-1]) + 1): liste.append(i)
	if arg.has("suche"): await suche(liste, nu); quit(); return
	if arg.has("viele"): await viele(liste, nu); print("geprueft: %d fehlerhaft: %d" % [gut + schlecht, schlecht]); quit(1 if schlecht else 0); return
	var alle := {}; var ber := 0
	for nr in liste:
		var r: Dictionary = await bringe(nr, nu, c); if r.schlimm < GRENZE: alle[nr] = r.text
		if r.schlimm < 0.0: ber += 1
	print("Plaetze %d, davon mit Ueberschneidung %d, tiefer als %.0f cm: %d %s" % [liste.size(), ber, -GRENZE * 100, alle.size(), alle.keys()]); p(alle.is_empty(), "sie geht durch keinen hindurch"); print("geprueft: %d fehlerhaft: %d" % [gut + schlecht, schlecht]); quit(1 if schlecht else 0)
func licht() -> void:
	m.raum.visible = true; for k: Node in m.find_children("*", "", true, false): if k is ReflectionProbe or k is SubViewport or k is CPUParticles3D: k.set("visible", false)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-52, 40, 0); so.light_energy = .9; root.add_child(so); var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.62, .66, .70); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.86, .88, .95); e.ambient_light_energy = .7; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; root.add_child(we)
## Ein Gang: hinstellen, Satz, Nummer, wegdrehen. Gemessen wird ab 1,5 m vor dem Tisch bis 1,5 m danach
func bringe(nr: int, nu: Node, c: Camera3D) -> Dictionary:
	var pl: Dictionary = m.platz(nr); var ti: Dictionary = m.tisch(pl.tisch); var es: Array[Esser] = [esser(nr)]; seed(nr)
	if arg.has("voll"): for q: Dictionary in m.orte.plaetze: if int(q.nr) != nr and m.lokal(pl.ort).distance_to(m.v2(q.ort)) < 1.35: es.append(esser(int(q.nr))); nz.plaetze[int(q.nr)] = 2
	nz.bestelle(100 + nr, nr, pl.tisch, float(arg.get("start", "14"))); var k: Node3D = b.kraefte[0]; var h: Node3D = load("res://scripts/shop/mcd_tablett.gd").nummer(100 + nr); m.add_child(h); h.global_transform = pl.nummer; nu.d[100 + nr] = h
	var tab: Array = [null, -1.0]; var fertig := func(n: int, t: Node3D) -> void: tab[0] = t; tab[1] = 0.0; nz.geliefert(n)
	b.abgestellt.connect(fertig); var t := 0.0; var mn := {}; var bilder := {}; var wann := {}; var schlimm := 9.0; var hand := 0.0; var hand_n := 0.0; var tief := 0.0; var tab_n := 9.0; var tab_t := ""; var moebel := 9.0; var spaet := 0.0; await process_frame; m.wege._takt = -9999; m.wege.takt()
	var kams := str(arg.get("kam", "seite")).split(","); var n := int(arg.get("n", "8")); var von := float(arg.get("von", "-1.6")); var bis := float(arg.get("bis", "2.4")); var i_b := 0; var zu := -1.0; var zeile := ""
	var lief := false; if arg.has("st"): var q: PackedFloat64Array = str(arg.st).split_floats(","); b.probe = {st = Vector2(q[0], q[1]), bl = Vector2(q[2], q[3])}
	while t < 45.0 and (k.stand != b.S.KUECHE or not lief):
		lief = lief or k.stand != b.S.KUECHE; t += DT; nz._process(DT); b._process(DT); k._process(DT); for e: Esser in es: e.s.bild(DT)
		if tab[1] >= 0.0: tab[1] += DT
		if k.stand == b.S.STELLT_AB: zu = k.zt - b.AB
		elif tab[1] >= 0.0: zu = tab[1]
		else: zu = -9.0
		var o: Vector2 = b.ab(k.position); if k.stand in [b.S.HOLT, b.S.NIMMT, b.S.KUECHE] or o.distance_to(m.lokal(pl.ort)) > 2.4: continue
		if k.stand in [b.S.STELLT_AB, b.S.SAGT, b.S.NUMMER]: moebel = minf(moebel, minf(m.wege.luft(o), m.wege.stuhl_luft(o)))
		if arg.has("spur") and int(t * 60) % 12 == 0 and k.stand in [4, 5, 6]: for e: Esser in es: print("   %d %.2f Ort %s blick %s beuge %.2f | %d lehnt %.2f soll %.2f %s Schulter %s" % [k.stand, k.zt, o, k.blick, k.beuge_ist, e.nr, e.s._platz_s, e.s._platz_soll, e.s.phase, m.lokal(e.r.global_transform * (e.r.P[e.r.bi.neck_01] as Vector3))])
		var ks := kapseln(k); if k.stand == b.S.STELLT_AB: hand = maxf(hand, maxf(k.fehl.l, k.fehl.r))
		if k.stand == b.S.NUMMER: hand_n = maxf(hand_n, maxf(k.fehl.l, k.fehl.r)) if k.hand_heim <= 0.0 else hand_n
		for e: Esser in es:
			for a: Array in ks:
				for q: Array in kapseln(e.r):
					var d := ab(a, q); if d >= .0: continue
					var key := "%s%s%s / %s" % ["TABLETT " if k.stand in [3, 4, 5] else "NUMMER " if k.stand in [6, 8] else "ZURUECK ", "" if e.nr == nr else "Nachbar %d: " % e.nr, a[0], q[0]]; bilder[key] = int(bilder.get(key, 0)) + (1 if d < -.01 else 0)
					if d < float(mn.get(key, 0.0)): mn[key] = d; wann[key] = "Zustand %d nach %.2f s" % [k.stand, k.zt]
					schlimm = minf(schlimm, d)
			var tb: Node3D = k.tab if k.tab else null
			if tb: var inv := tb.global_transform.affine_inverse(); for q: Array in kapseln(e.r): if q[0].begins_with("Unterarm") or q[0].begins_with("Hand") or q[0] in ["Rumpf", "Schultern", "Schaedel"]: for j in 9: var x: Vector3 = inv * (q[1] as Vector3).lerp(q[2], j / 8.0); var d := Vector3(maxf(absf(x.x) - .205, 0), maxf(maxf(x.y - .03, -x.y), 0), maxf(absf(x.z) - .15, 0)).length() - float(q[3]); if d < tab_n: tab_n = d; tab_t = "%s %d nach %.2f" % [q[0], k.stand, k.zt]
		while arg.has("bild") and i_b < n and zu >= lerpf(von, bis, float(i_b) / maxi(n - 1, 1)) and zu > -8.0:
			for w: String in kams: await foto(w, c, k, pl, es[0], "%s/p%02d_%s_%02d.jpg" % [arg.bild, nr, w, i_b])
			print("   Bild %d: Zustand %d %.2f, beuge %.2f vor %.2f, Ort %s" % [i_b, k.stand, k.zt, k.beuge_ist, k.vor, o]); i_b += 1
	b.abgestellt.disconnect(fertig); spaet = t; var st: Vector2 = nz.liste[0].get("_st", Vector2.ZERO); var tx := ""; var l := mn.keys(); l.sort_custom(func(x: String, y: String) -> bool: return mn[x] < mn[y])
	for x: String in l.slice(0, 4 if not arg.has("viel") else 20): tx += "%s %.1f cm (%d Bilder, %s)  " % [x, mn[x] * 100, bilder[x], wann[x]]
	print("PLATZ %d %s Tisch %d steht %s: %s| Haende %.1f, Nummer %.1f cm, Tablett an ihm %.1f cm (%s), Luft %.2f, %.0f s" % [nr, pl.art, pl.tisch, st, tx if tx else "beruehrt ihn nicht ", hand * 100, hand_n * 100, tab_n * 100, tab_t, moebel, spaet])
	b._weg(k); nz.liste.clear(); nz.plaetze.clear(); for q: Node in m.get_children(): if q.has_method("dinge"): q.queue_free()
	if is_instance_valid(h): h.queue_free()
	for e: Esser in es: e.s.weg(); e.s.queue_free(); e.r.queue_free()
	await process_frame; return {schlimm = schlimm, text = tx}
## Mehrere bestellen fast gleichzeitig (0,4 s auseinander): Wann steht das Essen, kommt man sich ins Gehege, taucht ein Tablett aus dem Nichts auf?
func viele(liste: Array[int], nu: Node) -> void:
	var seit := {}; var auf := {}; var nah := 9.0; var nah_t := ""; var t := 0.0; var nr_i := 0; var st_alt := {}; var ms_max := 0.0; var ms_sum := 0.0; var ms_n := 0
	var fertig := func(n: int, tb: Node3D) -> void: auf[n] = seit[n]; nz.geliefert(n); var w: Node3D = b._bei(n); print("   Platz %d: Essen steht nach %.1f s%s" % [n - 100, seit[n], "" if w else "  (OHNE BEDIENUNG)"]); if w == null: p(false, "Platz %d: Tablett taucht einfach auf" % (n - 100)); tb.set_meta("n", n)
	b.abgestellt.connect(fertig)
	while t < 90.0 and (auf.size() < liste.size() or b.kraefte.any(func(k: Node3D) -> bool: return k.stand != b.S.KUECHE)):
		if nr_i < liste.size() and t >= nr_i * float(arg.get("abstand", ".4")):
			var nr := liste[nr_i]; nr_i += 1; var pl: Dictionary = m.platz(nr); nz.bestelle(100 + nr, nr, pl.tisch, 20.0); seit[100 + nr] = 0.0; var h: Node3D = load("res://scripts/shop/mcd_tablett.gd").nummer(100 + nr); m.add_child(h); h.global_transform = pl.nummer; nu.d[100 + nr] = h
		t += DT; for n: int in seit: seit[n] += DT
		nz._process(DT); m.wege._takt = -9999; var t0 := Time.get_ticks_usec(); b._process(DT); for k: Node3D in b.kraefte: k.set_process(false); if k.visible: k._process(DT)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0; if b.kraefte.any(func(k: Node3D) -> bool: return k.visible): ms_max = maxf(ms_max, ms); ms_sum += ms; ms_n += 1
		if arg.has("spur"): for k: Node3D in b.kraefte: var id := "%d%s" % [k.stand, "h" if k.halt_an else ""]; if st_alt.get(k.name, "") != id: st_alt[k.name] = id; print("   %5.2f %-16s %s noch %.2f m Tempo %.2f" % [t, k.name, id, k.lauf.lang - k.s if k.lauf else 0.0, k.v])
		for i in b.kraefte.size(): for j in i: var x: Node3D = b.kraefte[i]; var y: Node3D = b.kraefte[j]; if x.visible and y.visible: var d := x.position.distance_to(y.position); if d < nah: nah = d; nah_t = "t %.1f, %s %d und %s %d bei %s" % [t, x.name, x.stand, y.name, y.stand, b.ab(x.position)]
		if int(t * 60) % 30 == 0: await process_frame
	var z := auf.values(); print("   %d Kraefte, naechster Abstand %.2f m (%s), je Bild im Mittel %.2f ms, hoechstens %.1f ms" % [b.kraefte.size(), nah, nah_t, ms_sum / maxf(ms_n, 1), ms_max]); p(auf.size() == liste.size(), "alle bekommen ihr Essen"); p(z.min() > 17.9 and z.max() < 24.1, "18 bis 24 s: %.1f bis %.1f" % [z.min(), z.max()]); p(nah > .40, "Bedienungen laufen nicht ineinander")
## Wo steht sie am besten? Alle Standorte um den Tisch durchprobieren (nur Abstellen, Satz, Nummer), mit besetzten Nachbarplaetzen (--voll) oder ohne. Schreibt JSON-Zeilen
func suche(liste: Array[int], nu: Node) -> void:
	var k: Node3D = b.kraefte[0]; var sch := float(arg.get("schritt", ".12"))
	for nr in liste:
		var pl: Dictionary = m.platz(nr); var ti: Dictionary = m.tisch(pl.tisch); var nach := []
		if arg.has("voll"): for q: Dictionary in m.orte.plaetze: if int(q.nr) != nr and m.lokal(pl.ort).distance_to(m.v2(q.ort)) < 1.35 and m.platz(int(q.nr)).tisch_ort.distance_to(k.global_position) >= 0.0: nach.append(int(q.nr))
		var es: Array[Esser] = [esser(nr)]; for q: int in nach: es.append(esser(q))
		var mitte: Vector3 = Vector3.INF; if arg.has("um"): var q: PackedFloat64Array = str(arg.um).split_floats(","); mitte = m.welt(Vector2(q[0], q[1]))
		for i in 90: for e: Esser in es: var x: float = (mitte - (e.s.p.ort as Vector3)).dot(Basis(Vector3.UP, float(e.s.p.gier)) * Vector3.RIGHT) if mitte != Vector3.INF else 9.0; e.s.platz_machen(Vector3.INF, -signf(x) * .45 * (1.0 - smoothstep(.64, .80, absf(x)))); e.s.bild(DT)
		var starr := []; for e: Esser in es: starr.append(kapseln(e.r))
		if arg.has("spur"): for e: Esser in es: for q: Array in kapseln(e.r): if q[0].begins_with("Hand") or q[0].begins_with("Schenkel"): var i: Transform3D = Transform3D(Basis(Vector3.UP, float(e.s.p.gier)), e.s.p.ort).affine_inverse(); print("   %d %s %s %s r %.2f" % [e.nr, q[0], (i * (q[1] as Vector3)).snapped(Vector3.ONE * .01), (i * (q[2] as Vector3)).snapped(Vector3.ONE * .01), q[3]])
		m.wege._takt = -9999; m.wege.takt(); var z: Vector2 = m.lokal(pl.tablett.origin); var s: Vector2 = m.lokal(pl.ort); var kand := []; _beste = 999.0
		if arg.has("um"): var q: PackedFloat64Array = str(arg.um).split_floats(","); for x in range(-3, 4): for y in range(-3, 4): for w in [-.25, 0.0, .25]: kand.append([Vector2(q[0] + x * sch, q[1] + y * sch), Vector2(q[2], q[3]).rotated(w)])
		else:
			for x in range(-9, 10): for y in range(-9, 10):
				var c := z + Vector2(x, y) * sch
				for f: Vector2 in [Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0)]:
					var d := z - c; if d.dot(f) > .28 and d.dot(f) < 1.25 and absf(d.cross(f)) < .66: kand.append([c, f])
		var gut_ := []; var n_ := 0
		if arg.has("erst"):          # genuegt der Standort aus der Datei auch so? Dann nicht suchen
			var alt: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(b.STELLEN)); var q: Array = (alt.get(str(nr), [[0, 0, 0]]) as Array)[0]; var c := Vector2(q[0], q[1]); var f := Vector2.from_angle(deg_to_rad(q[2])); var w: Array = probe(k, c, f, pl, ti, nu, starr); n_ = 1; gut_.append([w[0], c.x, c.y, f.x, f.y, w[1]]); if w[0] < float(arg.erst): kand = []
		for q: Array in kand:
			var c: Vector2 = q[0]; if m.wege.luft(c) < .17 or m.wege.stuhl_luft(c) < .0 or c.distance_to(s) < .40 or c.x < .3 or c.y < .3 or c.x > 18.3 or not erreichbar(c): continue
			var w: Array = probe(k, c, q[1], pl, ti, nu, starr); n_ += 1; gut_.append([w[0], c.x, c.y, q[1].x, q[1].y, w[1]])
		gut_.sort_custom(func(a: Array, e: Array) -> bool: return a[0] < e[0])
		if arg.has("fein") and not kand.is_empty():
			var neu := []; var ge := {}
			for q: Array in gut_.slice(0, int(arg.fein)):
				for x in range(-1, 2): for y in range(-1, 2): for w: float in [-.3, 0.0, .3]:
					var c := Vector2(q[1] + x * .045, q[2] + y * .045); var f := Vector2(q[3], q[4]).rotated(w); var id := "%.2f %.2f %.2f" % [c.x, c.y, f.angle()]; if ge.has(id) or (x == 0 and y == 0 and w == 0.0) or m.wege.luft(c) < .17 or c.distance_to(s) < .40 or not erreichbar(c): continue
					ge[id] = 1; var r: Array = probe(k, c, f, pl, ti, nu, starr); n_ += 1; neu.append([r[0], c.x, c.y, f.x, f.y, r[1]])
			gut_.append_array(neu); gut_.sort_custom(func(a: Array, e: Array) -> bool: return a[0] < e[0])
		print("SUCHE %d (%d Orte)" % [nr, n_])
		for q: Array in gut_.slice(0, int(arg.get("top", "3"))): print("  WERT %d %.2f  %.3f,%.3f,%.2f,%.2f  %s" % [nr, q[0], q[1], q[2], q[3], q[4], q[5]])
		for e: Esser in es: e.s.weg(); e.s.queue_free(); e.r.queue_free()
		await process_frame
## Kommt sie dort hin, ohne sich durch einen Tisch oder Stuhl zu druecken?
func erreichbar(c: Vector2) -> bool:
	var w: PackedVector2Array = b._pfad(b._brett(), c, "crew_svenja"); if w.is_empty() or w[-1].distance_to(c) > .05: return false
	for i in w.size() - 1:
		var n := int(w[i].distance_to(w[i + 1]) / .05) + 1; if w[i].y > 9.5 and w[i].x > 13.5: continue
		for j in n: var o := w[i].lerp(w[i + 1], float(j) / n); if m.wege.luft(o) < .155 or m.wege.stuhl_luft(o) < -.02: return false
	return true
func probe(k: Node3D, c: Vector2, f: Vector2, pl: Dictionary, ti: Dictionary, nu: Node, starr: Array) -> Array:
	var n := 100 + int(pl.nr); var ab_ := {n = n, wer = 1, st = 3, rest = 1.5, platz = pl.nr, tisch = pl.tisch, sachen = [11], stufen = [], hier = true}; nz.liste = [ab_]; nz.plaetze[pl.nr] = 1; b._fertig_n.clear(); ab_["_st"] = c; ab_["_bl"] = f; ab_["_bo"] = float(arg.get("bogen", "0"))
	var h := Node3D.new(); var gr := Node3D.new(); gr.name = "griff"; gr.transform = _griff_x(); h.add_child(gr); gr.owner = null; m.add_child(h); h.global_transform = pl.nummer; nu.d[n] = h
	k.b = ab_; k.tisch = ti; k.ziel_tab = pl.tablett; k.rest = 1.5; k.tab = Node3D.new(); b.add_child(k.tab); var vo: Vector2 = b._vorplatz(c, f); k.hin(vo, f); k.visible = true; k.nummer = null; k.halt_welt = null; k.gehe_lokal(PackedVector2Array([vo, c]) if vo != c else PackedVector2Array([c, c + f * .001]), 1.2, f); k.halt = k.trag(0.0); k.kl = 1.0; k.kr = 1.0; k.beuge = 0.0; k.vor = 0.0; k.wring = 0.0; k.eng = 0.0; k.tisch_k = 0.0; k.stand = b.S.GEHT; k._wende = 0.0
	for i in 8: k._process(D2)
	k.v = .7 if vo != c else 0.0; var mn := {}; var fe := 0.0; var fn := 0.0; var be := 0.0; var t := 0.0; var takt := 0
	while t < 9.0:
		t += D2; b._schritt(k, D2, true); k._process(D2); if k.stand == b.S.KUECHE: break
		if k.stand == b.S.ZURUECK and k.zt > 1.2: break
		if k.stand == b.S.SAGT and k.zt < .05 and _strafe(mn) + maxf(0.0, fe - .012) * 250.0 > _beste * 1.3 + 12.0: break
		if k.stand == b.S.STELLT_AB: fe = maxf(fe, maxf(k.fehl.l, k.fehl.r))
		if k.stand == b.S.NUMMER and k.hand_heim <= 0.0: fn = maxf(fn, maxf(k.fehl.l, k.fehl.r))
		if k.stand == b.S.ZUR_NUMMER: mn["N umsetzen"] = -.25
		be = maxf(be, k.beuge_ist); takt += 1; if takt % 2 != 0: continue
		if k.tab: for i in starr.size(): var g: Array = am_tablett(k.tab, starr[i]); if g[0] < .015: var key := "T Tablett/%s%s" % [g[1], "" if i == 0 else "*"]; mn[key] = minf(g[0], mn.get(key, 9.0))
		for a: Array in kapseln(k): for i in starr.size(): for q: Array in starr[i]: var d := ab(a, q); if d < .035: var key := "%s%s/%s%s" % ["T " if k.stand < 6 else "N ", a[0], q[0], "" if i == 0 else "*"]; mn[key] = minf(d, mn.get(key, 9.0))
	var wert := _strafe(mn); var tx := ""
	var l := mn.keys(); l.sort_custom(func(x: String, y: String) -> bool: return mn[x] < mn[y]); for x: String in l.slice(0, 4): tx += "%s %.1f  " % [x, mn[x] * 100]
	wert += maxf(0.0, fe - .012) * 250.0 + maxf(0.0, fn - .015) * 200.0 + maxf(0.0, be - .55) * 14.0 + maxf(0.0, .20 - m.wege.luft(c)) * 100.0 + maxf(0.0, .14 - m.wege.stuhl_luft(c)) * 60.0
	tx = "beuge %.2f Hand %.1f Nr %.1f Luft %.2f/%.2f schieb %.0f %s | %s" % [be, fe * 100, fn * 100, m.wege.luft(c), m.wege.stuhl_luft(c), k.schieb, k.nh, tx]
	for q: Node in m.get_children(): if q != h and q.get_script() == null and q is Node3D and q.get_child_count() == 0 and q.global_transform.origin.distance_to(pl.tablett.origin) < .01: q.free()
	b._weg(k); if is_instance_valid(h): h.free()
	nz.liste.clear(); nz.plaetze.erase(pl.nr); _beste = minf(_beste, wert); return [wert, tx]
## Abstand des Tabletts (samt Bechern) zum Gast
func am_tablett(tb: Node3D, koerper: Array) -> Array:
	var inv := tb.global_transform.affine_inverse(); var o := [9.0, ""]
	for q: Array in koerper: if q[0].begins_with("Unterarm") or q[0].begins_with("Hand") or q[0] in ["Rumpf", "Schultern", "Schaedel"]: for j in 5: var x: Vector3 = inv * (q[1] as Vector3).lerp(q[2], j / 4.0); var d := Vector3(maxf(absf(x.x) - .205, 0), maxf(maxf(x.y - .03, -x.y), 0), maxf(absf(x.z) - .15, 0)).length() - float(q[3]); if d < o[0]: o = [d, q[0]]
	return o
const D2 := 1.0 / 30.0
var _beste := 999.0
func _strafe(mn: Dictionary) -> float:
	var w := 0.0; for x: String in mn: w += ((.035 - mn[x]) * 40.0 + maxf(0.0, .012 - mn[x]) * 90.0) * (2.0 if "Schaedel" in x or "Kopf" in x or "Rumpf" in x else 1.0) * (.35 if x.ends_with("*") else 1.0)
	return w
var _gx: Variant = null
func _griff_x() -> Transform3D:
	if _gx == null: var h: Node3D = load("res://scripts/shop/mcd_tablett.gd").nummer(1); var g := h.find_child("griff", true, false) as Node3D; _gx = g.transform; h.free()
	return _gx
func foto(w: String, c: Camera3D, k: Node3D, pl: Dictionary, e: Esser, datei: String) -> void:
	var v: Vector3 = Basis(Vector3.UP, pl.gier) * Vector3.FORWARD; var q := v.cross(Vector3.UP); var mi: Vector3 = pl.tablett.origin + Vector3(0, .22, 0) - v * .15; var s := signf((k.global_position - pl.ort).dot(q)); if s == 0.0: s = 1.0
	match w:
		"seite": c.global_position = mi - q * s * 1.9 + v * .7 + Vector3(0, .65, 0)
		"vorn": c.global_position = mi + v * 1.0 - q * s * .35 + Vector3(0, .85, 0)
		"hinter": c.global_position = pl.ort - v * 1.5 - q * s * .7 + Vector3(0, 1.75, 0)
		"oben": c.global_position = mi + Vector3(0, 2.0, 0) - v * .05
		"ich": c.global_position = e.r.global_transform * (e.r.P[e.r.bi.head] as Vector3) + v * .04 + Vector3(0, .10, 0); mi = (pl.tablett.origin as Vector3) * .6 + (k.global_position + Vector3(0, 1.25, 0)) * .4
	c.near = .24 if w == "ich" else .05; c.fov = 75.0 if w in ["ich", "vorn"] else 50.0; c.look_at(mi); m._zeigen(c.global_position); for j in 2: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg(datei, .9)
