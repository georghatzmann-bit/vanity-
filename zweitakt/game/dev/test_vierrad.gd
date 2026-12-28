extends "res://dev/test_physik.gd"
## Pruefstand fuer das Vierrad (Rocks), ohne Grafik. Aufruf (immer --fixed-fps = Physik-Takte):
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_vierrad.gd -- [--only=vmax,kippen] [--takte=120]
## Steht der Rocks noch nicht in data/parts.json, legt der Pruefstand ihn nur fuer sich im Speicher an (Werte: vierrad.gd GRUND, Teile unten).
const Vier := preload("res://scripts/bike/vierrad.gd")
## Kurzname -> echtes Teil aus data/parts.json
const TEILE := {c45 = "roc_chip_45", c55 = "roc_chip_55", c65 = "roc_chip_65", c75 = "roc_chip_75", offen = "roc_chip_offen", con16 = "roc_con_sport", con26 = "roc_con_extrem", mot18 = "roc_mot_sport", mot25 = "roc_mot_extrem",
	akk8 = "roc_akk_8", akk11 = "roc_akk_11", sport = "roc_rei_sport", breit = "roc_fel_tief", tief = "roc_fw_federn"}
const AUSBAU := {serie = [], stufe1 = ["c55"], stufe2 = ["c65"], stufe3 = ["c75"], sport = ["offen", "con16", "mot18", "akk8"], extrem = ["offen", "con26", "mot25", "akk11"], fahrwerk = ["c75", "breit", "tief", "sport"]}
class Boden extends Node:
	func ground_y(_x: float, _z: float, _y := 0.0) -> float: return 0.0
class Welt extends Node3D:
	var sys := {}

func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("takte"): Engine.physics_ticks_per_second = int(args.takte)
	HZ = float(Engine.physics_ticks_per_second)
	game = root.get_node("Game"); game.fluechtig = true
	game.state = game.new_state(); root.get_node("Geo").free()
	for s in ["stunt", "crash"]: root.get_node("Events").connect(s, func(a = null, c = null, d = null): events.append([s, a, c, d]))
	Eingabe.setup(); _terrain(); _box(Vector3(60, 1, 80), Vector3(520, 0, -40), Vector3(0, 0, deg_to_rad(12))); await physics_frame
	b = Vier.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b
	var only: Array = Array(str(args.only).split(",")) if args.has("only") else liste()
	print("== %d Takte/s" % int(HZ))
	for n in only: t0 = Time.get_ticks_msec(); print("\n== ", n); events.clear(); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(fails)
## Gegen die Mauer: Delle vorn, steht im Spielstand und in der Werkstatt, nach dem Reparieren ist alles glatt
func t_dellen() -> void:
	game.state.money = 5000; game.state.bikes["rocks"] = game.stock_config("rocks"); game.state.current = "rocks"; b.setup(game.state.bikes.rocks); b.verschleiss.immer = true; await place(700, 0); await sim(0.4, func(_t): return false); var w := _mauer(Vector3(8, 2, .4), Vector3(700, 1, -14))
	launch(45 / 3.6); b.drive = {gas = 1.0}; await sim(2.0, func(_t): return false); var e: Dictionary = game.state.bikes.rocks; var d: Variant = e.get("dellen", [])
	ok("Delle vorn", b.crash.beulen > 0.05 and b.crash.stellen.size() > 0 and b.crash.stellen[0][0].z < -0.9, "Beulen %.2f, %s" % [b.crash.beulen, str(b.crash.stellen)]); ok("im Spielstand", float(e.get("beulen", 0.0)) > 0.05 and d is Array and d.size() > 0, str(d))
	var v: Node = b.verschleiss; var pr: int = v.kosten("rahmen"); ok("steht in der Werkstatt", v.zustand("rahmen") < 0.97 and pr > 5 and pr < 400, "Zustand %.2f, %d Euro" % [v.zustand("rahmen"), pr])
	b.setup(game.state.bikes.rocks); ok("nach dem Laden noch da", b.crash.beulen > 0.05 and b.crash.stellen.size() > 0)
	var geht: bool = v.reparieren("rahmen"); await physics_frame; ok("repariert", geht and b.crash.beulen == 0.0 and b.crash.stellen.is_empty() and float(game.state.bikes.rocks.beulen) == 0.0, "%s, Beulen %.2f" % [geht, b.crash.beulen]); 
	# Altes Auto mit Beulen, von denen die Werkstatt noch nichts weiss; danach in der Garage repariert, waehrend er gerade ein anderes Fahrzeug faehrt
	b.crash.beule(b, 9.0, Vector3(.7, .6, .2)); e.erase("beulen_werk"); e.pannen.spur.kratzer = 0.0; e.zustand.rahmen = 1.0; b.setup(e); ok("alter Spielstand", b.crash.beulen > .05 and v.kosten("rahmen") > 5, "%d Euro" % v.kosten("rahmen"))
	e.pannen.spur.kratzer = 0.0; e.zustand.rahmen = .9; b.setup(e); ok("anderswo repariert", b.crash.beulen == 0.0 and not e.get("beulen_werk", false)); v.immer = false; w.queue_free(); await physics_frame
## Zwei Mauern mit Luecke l, Auto x m daneben und w Grad schraeg: 0 frei, 1 zu eng (Moped passt), 2 Wand oder daneben vorbei (keine Meldung)
func t_eng() -> void:
	bau("serie")
	for x: Array in [[0.7, 0.0, 0.0, 2], [1.0, 0.0, 0.0, 1], [1.2, 0.2, 0.0, 1], [1.35, 0.0, 8.0, 1], [1.7, 0.0, 0.0, 0], [2.2, 0.0, 12.0, 2], [1.6, 0.5, 0.0, 2], [1.25, -.3, -10.0, 1], [0.0, 0.0, 0.0, 2], [-1.0, 0.0, 0.0, 2]]:
		var l: float = x[0]; var n: Array[Node] = []
		if l < 0.0: n.append(_mauer(Vector3(.3, 1.2, .3), Vector3(700 + .5, .6, -3.0)))          # ein einzelner Pfosten: da faehrt man drumherum
		else:
			for s: float in [-1.0, 1.0]: n.append(_mauer(Vector3(6, 1.6, .3), Vector3(700 + s * (l * .5 + 3.0), .8, -3.0)))
		await place(700 + float(x[1]), 0.0, deg_to_rad(x[2])); var e: int = b.eng.pruefe(1.0); var er: int = b.eng.pruefe(-1.0)
		ok("Luecke %.2f m, %.0f Grad" % [l, x[2]], e == x[3] and er == 0, "%d (soll %d), hinten %d" % [e, x[3], er])
		for q in n: q.queue_free()
		await physics_frame; await physics_frame
func _mauer(g: Vector3, o: Vector3) -> Node:
	var k := StaticBody3D.new(); k.collision_layer = 2; var c := CollisionShape3D.new(); var f := BoxShape3D.new(); f.size = g; c.shape = f; k.add_child(c); root.add_child(k); k.global_position = o; return k
func liste() -> Array: return ["stand", "vmax", "bremsen", "wendekreis", "kurve", "tabelle", "kippen", "fangen", "quer_bordstein", "bordstein", "rampe", "hang", "kram", "gerade", "zappeln", "drift", "rueckwaerts", "wand", "dellen", "eng", "regen", "wiese", "aufstellen", "akku", "hitze", "fern", "tasten", "bild", "umfeld", "kosten"]

func bau(k: String, assist := 0.6, leute := 1) -> void:
	var c := {bike = "rocks", parts = game.catalog.bikes.rocks.stock.duplicate(), colors = {}, akku = 1.0}; for t: String in AUSBAU[k]: c.parts[game.part(TEILE[t]).slot] = TEILE[t]
	var st: Dictionary = game.state.get("bikes", {}); if st.has("rocks"): st.rocks.akku = 1.0          # der Teil davor fuhr ihn vielleicht leer: jeder faengt voll an
	game.settings.assist = assist; b.insassen = leute; b.setup(c); b.assist = assist; b.strom.frei = true
func place(x: float, z: float, yaw := 0.0, y := 0.0) -> void:
	b.drive = {gas = 0.0}; b.st.crashed = false; b.wet = 0.0; game.state.weather = "klar"; b.crash.beulen = 0.0; b.brems_warm = 0.0; b.motor.warm = 0.0; b.motor.heiss = false; b.teleport(Vector3(x, y, z), yaw); for i in int(HZ * 0.6): await physics_frame
func launch(v: float) -> void: b.anschieben(v)
func up() -> float: return b._B.y.y
func ks() -> float: return b.st.speed * 3.6
func neig() -> float: return rad_to_deg(b.st.lean)

func t_stand() -> void:
	bau("serie"); await place(0, 0); var a := b.global_position; await sim(3.0, func(_t): return false); var l := []
	for r in b.raeder: l.append(roundi(r.N))
	ok("steht still", a.distance_to(b.global_position) < 0.01 and absf(b.global_position.y) < 0.006 and absf(neig()) < 0.1, "Versatz %.4f m, y %.4f, Neigung %.2f°, Radlast %s, Masse %.0f, Schwerpunkt h %.3f vorn %.1f %%, Einfederung %.0f/%.0f mm" % [a.distance_to(b.global_position), b.global_position.y, neig(), l, b.M, b.com0.y, (0.5 - b.com0.z / 1.728) * 100, b.wf.s * 1000, b.wr.s * 1000])

func t_vmax() -> void:
	var soll := {serie = [45, {30: 5.0, 44: 12.0}], stufe1 = [54, {30: 4.5, 44: 9.4}], stufe2 = [64, {30: 4.0, 44: 8.2, 59: 16.0}], stufe3 = [73, {30: 3.7, 44: 7.3, 59: 13.8}], sport = [100, {30: 2.8, 44: 4.8, 59: 8.0, 74: 13.0}], extrem = [118, {30: 2.5, 44: 3.9, 59: 5.8, 74: 8.7}]}
	for leute in [1, 2]:
		for k: String in (soll if leute == 1 else {serie = [45, {30: 5.7, 44: 13.9}]}):
			var s: Array = soll[k] if leute == 1 else [45, {30: 5.7, 44: 13.9}]
			bau(k, 0.6, leute); await place(0, 3900); b.drive = {gas = 1.0}; var d := {vm = 0.0}; var z := {}
			await sim(70.0, func(t):
				var v := kmh(); d.vm = maxf(d.vm, v)
				for g: int in s[1]: if v >= g and not z.has(g): z[g] = snappedf(t, 0.1)
				return b.global_position.z < -3800)
			var gut: bool = absf(d.vm / s[0] - 1.0) < (0.03 if k == "serie" else 0.08); var tx := ""
			for g: int in s[1]: gut = gut and z.has(g) and absf(z[g] / s[1][g] - 1.0) < 0.15; tx += "  0-%d %s s (soll %.1f)" % [g + (1 if g > 30 else 0), z.get(g, "-"), s[1][g]]
			ok(k + (" zu zweit" if leute == 2 else ""), gut, "Vmax %.1f (soll %d)%s  seitlich %.2f m" % [d.vm, s[0], tx, absf(b.global_position.x)])
	b.insassen = 1

func _brems(k: String, v0: float, nass := false, assist := 0.6) -> Array:
	bau(k, assist); await place(0, 0); if nass: b.wet = 1.0; game.state.weather = "regen"
	launch(v0 / 3.6 + 0.15); b.drive = {gas = 0.3}; await sim(0.3, func(_t): return false); b._dv += -b.global_basis.z * (v0 / 3.6 - b.st.speed); for r in b.raeder: r.w = v0 / 3.6 / r.R
	await physics_frame; var a := b.global_position; b.drive = {bremse = 1.0}; var t := await sim(12.0, func(_t): return b._v.length() < 0.15); return [Vector2(a.x, a.z).distance_to(Vector2(b.global_position.x, b.global_position.z)), t, absf(b.global_position.x)]
func t_bremsen() -> void:
	for x: Array in [["serie", 45.0, false, 11.0], ["stufe3", 70.0, false, 28.0], ["serie", 45.0, true, 16.0], ["stufe3", 70.0, true, 39.0]]:
		var r: Array = await _brems(x[0], x[1], x[2]); ok("Bremsweg %d%s" % [x[1], " nass" if x[2] else ""], absf(r[0] / x[3] - 1.0) < 0.20 and r[2] < 0.3, "%.1f m in %.1f s (soll %.0f), seitlich %.2f" % [r[0], r[1], x[3], r[2]])
	var w := []; bau("stufe3"); await place(0, 2000)
	for i in 5:
		launch(0.0); b._dv += -b.global_basis.z * (70 / 3.6 - b.st.speed); for r in b.raeder: r.w = 70 / 3.6 / r.R
		b.drive = {gas = 0.3}; await sim(0.2, func(_t): return false); var a := b.global_position; b.drive = {bremse = 1.0}; await sim(9.0, func(_t): return b._v.length() < 0.15); w.append(snappedf(a.distance_to(b.global_position), 0.1)); b.drive = {gas = 1.0}; await sim(6.0, func(_t): return false)
	ok("Bremse wird heiss", w[4] > w[0] * 1.12 and w[1] < w[0] * 1.1, "5 x aus 70 kurz hintereinander: %s m" % [w])

func t_wendekreis() -> void:
	for l: float in [1.0, -1.0]:
		bau("serie"); await place(0, 0); b.drive = {gas = 0.22, lenk = l}; await sim(4.0, func(_t): return false); var x := [INF, -INF, INF, -INF]
		await sim(14.0, func(_t):
			b.drive.gas = 0.3 if ks() < 8.0 else 0.0
			for i in [0, 1]: var o: Vector3 = b.raeder[i].cp; x[0] = minf(x[0], o.x); x[1] = maxf(x[1], o.x); x[2] = minf(x[2], o.z); x[3] = maxf(x[3], o.z)
			return false)
		var w: float = (x[1] - x[0] + x[3] - x[2]) * 0.5; ok("Wendekreis " + ("rechts" if l > 0 else "links"), absf(w - 7.2) < 0.5, "%.2f m (soll 7,2) bei %.0f km/h" % [w, ks()])

## Kreis mit Radius r bei Tempo v halten: Lenkung regelt, gemessen wird, wie weit er hinausgetragen wird
func _kreis(k: String, r: float, v: float, sek := 6.0) -> Dictionary:
	bau(k); await place(0, 0); launch(v / 3.6); var m := Vector3(r, 0, 0) + b.global_position; var d := {ab = 0.0, neig = 0.0, zwei = 0.0, kipp = false, ay = 0.0}
	await sim(sek, func(t):
		var o := b.global_position - m; o.y = 0.0; var e := o.length() - r; var f: Vector3 = b._v; f.y = 0.0; var auss := o.normalized().dot(f) if f.length() > 1.0 else 0.0
		b.drive = {gas = clampf((v - ks()) * 0.5 + 0.3, 0.0, 1.0), lenk = clampf(v * v / 12.96 / r / 8.4 * 0.9 + e * 0.25 + auss * 0.25, -1.0, 1.0) if v / 3.6 * v / 3.6 / r < 12.0 else 1.0}
		if t > 1.0: d.ab = maxf(d.ab, absf(e)); d.neig = maxf(d.neig, absf(neig())); d.ay = maxf(d.ay, absf(b._w.y * b._v.length()) / 9.81)
		if b.st.zweirad: d.zwei += 1.0 / HZ
		if b.st.crashed: d.kipp = true
		return d.kipp)
	return d
func t_kurve() -> void:
	for x: Array in [["serie", 20.0, 40.0, true], ["stufe3", 20.0, 55.0, false], ["serie", 40.0, 45.0, true], ["stufe3", 40.0, 55.0, true]]:
		var d: Dictionary = await _kreis(x[0], x[1], x[2]); var haelt: bool = d.ab < 1.6 and not d.kipp
		ok("%s: %d km/h durch R %d %s" % [x[0], x[2], x[1], "haelt" if x[3] else "geht nicht"], haelt == x[3], "Abweichung %.1f m, Neigung %.1f°, %.2f g, zwei Raeder %.1f s, umgekippt %s" % [d.ab, d.neig, d.ay, d.zwei, d.kipp])

## Schnellstes Tempo, das er im Kreis haelt (ohne Rutschen und ohne umzukippen), gegen die Tabelle im Massblatt
func t_tabelle() -> void:
	for x: Array in [["serie", 8.0, 29], ["serie", 12.0, 36], ["serie", 20.0, 46], ["stufe3", 20.0, 46], ["stufe3", 40.0, 66], ["fahrwerk", 40.0, 66]]:
		var g := 0.0; var warum := ""
		for v in range(int(x[2] * 0.75), int(x[2] * 1.2), 2):
			if x[0] == "serie" and v > 45: warum = "schneller faehrt er nicht"; break
			var d: Dictionary = await _kreis(x[0], x[1], v, 5.0); if d.kipp or d.ab > 1.2: warum = "kippt" if d.kipp else "rutscht hinaus"; break
			g = v
		ok("%s, Radius %d m" % [x[0], x[1]], absf(g / x[2] - 1.0) < 0.17, "haelt bis %d km/h, darueber %s (Massblatt %d)" % [g, warum, x[2]])

## Taste voll halten, Gas halten
func _voll(k: String, v: float, sek: float, assist := 0.6, r := 1.0) -> Dictionary:
	bau(k, assist); await place(0, 0); launch(v / 3.6); b.drive = {gas = 1.0}; await sim(0.3, func(_t): return false)
	b.drive = {gas = 1.0, lenk = r}; var d := {zwei_ab = -1.0, zwei = 0.0, neig = 0.0, kipp = -1.0, vk = 0.0, r = 0.0}
	await sim(sek, func(t):
		d.neig = maxf(d.neig, absf(neig()))
		if absf(t - 0.8) < 0.6 / HZ: d.r = b._v.length() / maxf(absf(b._w.y), 0.01); d.vk = ks()
		if b.st.zweirad: d.zwei += 1.0 / HZ; if d.zwei_ab < 0.0: d.zwei_ab = t
		if b.st.crashed and d.kipp < 0.0: d.kipp = t
		return d.kipp >= 0.0)
	return d
func t_kippen() -> void:
	for v: float in [30.0, 45.0]: var d: Dictionary = await _voll("serie", v, 6.0); ok("Serie %d, Taste 6 s voll" % v, d.kipp < 0.0 and d.zwei < 0.05, "Neigung %.1f°, zwei Raeder %.2f s, Radius nach 0,8 s %.1f m" % [d.neig, d.zwei, d.r])
	for x: Array in [["stufe1", 54.0], ["stufe2", 64.0], ["stufe3", 73.0], ["sport", 90.0], ["fahrwerk", 73.0]]:
		var d: Dictionary = await _voll(x[0], x[1], 6.0); var tx := "zwei Raeder ab %.1f s fuer %.1f s, Neigung bis %.0f°, umgekippt %s, Radius %.1f m" % [d.zwei_ab, d.zwei, d.neig, ("nach %.1f s" % d.kipp) if d.kipp >= 0.0 else "nein", d.r]
		match x[0]:
			"stufe1": ok("Stufe 1, 54: hebt hoechstens kurz", d.kipp < 0.0, tx)
			"stufe2": ok("Stufe 2, 64: kommt auf zwei Raeder", d.zwei > 0.2, tx)
			"stufe3": ok("Stufe 3, 73: Uebertreibung kippt", d.kipp > 0.7, tx)
			"sport": ok("Sport 90: kippt", d.kipp > 0.5, tx)
			"fahrwerk": ok("breit, tief, Sportreifen: kippt spaeter oder nicht", d.kipp < 0.0 or d.kipp > 1.2, tx)
	var e: Dictionary = await _voll("stufe3", 73.0, 5.0, 1.0); ok("Fahrhilfe leicht: kippt nicht", e.kipp < 0.0, "Neigung bis %.0f°, zwei Raeder %.1f s" % [e.neig, e.zwei])

func t_fangen() -> void:
	for art: String in ["loslassen", "gegenlenken", "bremsen"]:
		for g: float in [15.0, 25.0]:
			bau("stufe3"); await place(0, 0); launch(73 / 3.6); b.drive = {gas = 1.0}; await sim(0.3, func(_t): return false); b.drive.lenk = 1.0; var d := {an = -1.0, neig = 0.0, zu = -1.0}
			await sim(9.0, func(t):
				d.neig = maxf(d.neig, absf(neig()))
				if d.an < 0.0 and absf(neig()) > g: d.an = t; b.drive = {gas = 0.5, lenk = 0.0} if art == "loslassen" else ({gas = 0.5, lenk = -1.0} if art == "gegenlenken" else {bremse = 1.0, lenk = 0.0})
				if d.an >= 0.0 and art == "gegenlenken" and absf(neig()) < 6.0: b.drive.lenk = 0.0
				if d.an >= 0.0 and d.zu < 0.0 and not b.st.zweirad and absf(neig()) < 6.0 and t > d.an + 0.1: d.zu = t
				return b.st.crashed or d.zu >= 0.0 and t > d.zu + 1.5)
			ok("%s bei %d°" % [art, g], d.an < 0.0 or not b.st.crashed, "ab %.2f s, hoechste Neigung %.0f°, wieder auf vier Raedern nach %.2f s, Stunts %s" % [d.an, d.neig, d.zu - d.an, events.filter(func(x): return x[0] == "stunt").map(func(x): return x[3])]); events.clear()

func t_quer_bordstein() -> void:
	for v: float in [8.0, 12.0, 20.0, 30.0]:
		bau("serie"); await place(94.5, -60); var x0 := b.global_position.x; b._dv += Vector3(v / 3.6 + 0.35, 0, 0) ; b.assist = 0.0
		for r in b.raeder: r.mu = 0.02
		var d := {neig = 0.0, ymax = 0.0}
		await sim(3.5, func(t):
			if b.global_position.x < 96.22: for r in b.raeder: r.boden_t = 1.0; r.mu = 0.02      # Eis bis zur Kante, damit das Tempo stimmt
			else: for r in b.raeder: r.mu = maxf(r.mu, 0.85)
			d.neig = maxf(d.neig, absf(neig())); d.ymax = maxf(d.ymax, b.global_position.y); return b.st.crashed)
		ok("%d km/h quer an den Bordstein" % v, b.st.crashed == (v > 16.0), "Neigung bis %.0f°, umgekippt %s, Beulen %.2f, x %.1f" % [d.neig, b.st.crashed, b.crash.beulen, b.global_position.x])

func t_bordstein() -> void:
	for x: Array in [[10.0, 0.0], [25.0, 0.0], [45.0, 0.0], [70.0, 0.0], [30.0, 45.0], [30.0, 75.0], [40.0, 80.0]]:
		bau("stufe3"); var w := deg_to_rad(x[1]); var s: float = x[0] / 3.6 * 1.0 + 2.0
		if x[1] < 60.0: await place(100.0 - sin(w) * s, -40.0 + cos(w) * s, -w)
		else: await place(97.0 - sin(w) * s, -60.0 + cos(w) * s, -w)
		launch(x[0] / 3.6); b.drive = {gas = 0.4}; var d := {neig = 0.0, y = 0.0, vy = 0.0, luft = 0.0, vmin = 999.0, g = 0.0}
		await sim(3.0, func(_t): d.neig = maxf(d.neig, absf(neig())); d.y = maxf(d.y, b.global_position.y); d.luft = maxf(d.luft, b.st.air_time); d.vmin = minf(d.vmin, ks()); return b.st.crashed)
		ok("%d km/h, %d° schraeg" % [x[0], x[1]], not b.st.crashed and d.vmin > x[0] * 0.5 and d.y < 0.75 and d.y > 0.08 and b.crash.beulen < 0.05, "hoechstens %.2f m, Neigung %.0f°, in der Luft %.2f s, langsamstes %.0f km/h, Beulen %.2f" % [d.y, d.neig, d.luft, d.vmin, b.crash.beulen])
	bau("stufe3"); await place(150, -20); launch(50 / 3.6); b.drive = {gas = 0.5}; var e := {n = 0.0, l = 0.0}; await sim(4.0, func(_t): e.n = maxf(e.n, absf(neig())); e.l = maxf(e.l, absf(b.global_position.x - 150)); return false)
	ok("10 Buckel bei 50", not b.st.crashed and e.l < 1.0 and e.n < 8.0, "Neigung %.1f°, seitlich %.2f m" % [e.n, e.l])

func t_rampe() -> void:
	for v: float in [30.0, 45.0, 70.0]:
		bau("stufe3"); await place(200, -30); launch(v / 3.6); b.drive = {gas = 0.6}; var d := {luft = 0.0, h = 0.0, nick = 0.0, z0 = 0.0, z1 = 0.0}
		await sim(5.0, func(_t): d.luft = maxf(d.luft, b.st.air_time); d.h = maxf(d.h, b.global_position.y); if b.global_position.z < -46.0: d.nick = maxf(d.nick, absf(rad_to_deg(asin(b._B.z.y)))); return b.st.crashed)
		ok("Schanze mit %d" % v, not b.st.crashed and up() > 0.95, "Flug %.2f s, %.1f m hoch, Nase hoechstens %.0f°, Landung %s, Beulen %.2f" % [d.luft, d.h, d.nick, b.crash.last_landing.get("vn", 0.0), b.crash.beulen])
	for h: float in [1.0, 2.5]:
		bau("serie"); await place(0, 0); b.teleport(Vector3(0, h, 0), 0.0); await physics_frame; b._tele = true; b._tele_x.origin.y = h; var e := {hoch = 0.0, auf = false}; await sim(3.0, func(_t): if b.wf.contact: e.auf = true; e.hoch = maxf(e.hoch, b.global_position.y if e.auf else 0.0); return false)
		ok("Fall aus %.1f m" % h, up() > 0.99 and e.hoch < 0.35, "springt %.2f m zurueck, Beulen %.2f, y %.3f" % [e.hoch, b.crash.beulen, b.global_position.y])

func t_hang() -> void:
	bau("serie"); await place(450, -40, 0.0, 0.5); await sim(1.0, func(_t): return false); var a := b.global_position; await sim(3.0, func(_t): return false); ok("steht am Hang 12°", a.distance_to(b.global_position) < 0.03, "rutscht %.3f m in 3 s" % a.distance_to(b.global_position))
	b.drive = {gas = 1.0}; await sim(6.0, func(_t): return absf(b.global_position.z + 40) > 30.0); ok("faehrt den Hang hinauf", ks() > 6.0, "%.0f km/h" % ks())
	bau("serie"); await place(520, -40, 0.0, 0.5); await sim(1.5, func(_t): return false); a = b.global_position; await sim(3.0, func(_t): return false); ok("steht quer am Hang 12°", a.distance_to(b.global_position) < 0.05, "%.3f m, Neigung %.1f°" % [a.distance_to(b.global_position), neig()])
	await place(520, -5, 0.0, 0.5); b.drive = {gas = 0.5}; await sim(5.0, func(_t): return b.global_position.z < -70.0); ok("faehrt quer am Hang geradeaus", absf(b.global_position.x - 520) < 2.5 and not b.st.crashed, "driftet %.2f m talwaerts auf %.0f m" % [absf(b.global_position.x - 520), -5 - b.global_position.z])

func t_gerade() -> void:
	for x: Array in [["serie", 45.0], ["stufe3", 73.0], ["extrem", 115.0]]:
		bau(x[0]); await place(0, 3000); launch(x[1] / 3.6); b.drive = {gas = 1.0}; var d := {w = 0.0, n = 0.0}
		await sim(0.6, func(_t): return false); b._dw += Vector3(0, 0.35, 0.5); await sim(1.5, func(_t): return false); var z := b.global_basis.z; var o := b.global_position
		await sim(8.0, func(_t): d.w = maxf(d.w, absf(b._w.y)); d.n = maxf(d.n, absf(b._w.dot(b._B.z))); return false)
		var q := (b.global_position - o); var ab := absf(q.dot(b.global_basis.x)); ok("%s bei %d nach Stoss" % [x[0], x[1]], d.w < 0.01 and ab < 0.5, "Gieren %.4f rad/s, Rollen %.4f rad/s, Kurs %.2f° gedreht, %.2f m neben der Spur" % [d.w, d.n, rad_to_deg(z.angle_to(b.global_basis.z)), ab])

## Slalom und schnelles Tippen: schwingt danach nichts nach?
func t_zappeln() -> void:
	for x: Array in [["serie", 45.0], ["stufe3", 70.0]]:
		bau(x[0]); await place(0, 3000); launch(x[1] / 3.6); b.drive = {gas = 0.8}; await sim(0.5, func(_t): return false); var d := {n = 0.0, w = 0.0, wechsel = 0, alt = 0.0}
		await sim(6.0, func(t): b.drive.lenk = signf(sin(t * TAU * 0.6)); d.n = maxf(d.n, absf(neig())); return b.st.crashed)
		var k: bool = b.st.crashed; b.drive.lenk = 0.0; await sim(0.8, func(_t): return false); await sim(3.0, func(_t): d.w = maxf(d.w, absf(b._w.y)); if absf(b._w.y) > 0.02 and signf(b._w.y) != signf(d.alt): d.wechsel += 1; d.alt = b._w.y; return false)
		ok("%s Slalom bei %d, dann loslassen" % [x[0], x[1]], (not k or x[1] > 60.0) and d.w < 0.12 and d.wechsel <= 1, "Neigung bis %.0f°, danach Gieren %.3f rad/s, %d Wechsel, umgekippt %s" % [d.n, d.w, d.wechsel, k])
	bau("serie"); await place(0, 3000); launch(40 / 3.6); b.drive = {gas = 0.6}; await sim(0.5, func(_t): return false); b.drive.lenk = 1.0; var y0 := atan2(b.global_basis.z.x, b.global_basis.z.z); await sim(0.12, func(_t): return false); b.drive.lenk = 0.0; await sim(1.0, func(_t): return false)
	var dy := absf(rad_to_deg(wrapf(atan2(b.global_basis.z.x, b.global_basis.z.z) - y0, -PI, PI))); ok("kurzer Tipper ist fein", dy > 0.8 and dy < 7.0, "%.1f° Richtungsaenderung" % dy)
	bau("serie"); await place(0, 3000); launch(40 / 3.6); b.drive = {gas = 0.6}; await sim(0.5, func(_t): return false); b.drive.lenk = 1.0; var t90 := await sim(1.5, func(_t): return absf(b._w.y) > 0.9 * 7.6 / b._v.length()); ok("spricht sofort an", t90 < 0.45, "90 %% der Kurve nach %.2f s" % t90)

func t_drift() -> void:
	for x: Array in [["serie", 42.0, 0.0], ["serie", 42.0, 1.0], ["stufe3", 60.0, 1.0], ["sport", 60.0, 1.0]]:
		bau(x[0]); await place(0, 0); launch(x[1] / 3.6); b.drive = {gas = x[2]}; await sim(0.2, func(_t): return false); events.clear(); var y0 := atan2(b.global_basis.z.x, b.global_basis.z.z); b.drive = {gas = x[2], lenk = 1.0, hand = 1.0}; var d := {w = 0.0, dreh = 0.0, n = 0.0}
		await sim(1.3, func(_t): var f: Vector3 = b._v; d.w = maxf(d.w, absf(rad_to_deg(atan2(f.dot(b._B.x), f.dot(-b._B.z))))); d.n = maxf(d.n, absf(neig())); return b.st.crashed)
		d.dreh = absf(rad_to_deg(wrapf(atan2(b.global_basis.z.x, b.global_basis.z.z) - y0, -PI, PI))); b.drive = {gas = 0.6}; await sim(1.6, func(_t): return false); var f: Vector3 = b._v; var rest := absf(rad_to_deg(atan2(f.dot(b._B.x), f.dot(-b._B.z)))) if f.length() > 1.0 else 0.0
		ok("%s %d %s" % [x[0], x[1], "Handbremse + Gas" if x[2] > 0.0 else "nur Handbremse"], d.w > 14.0 and not b.st.crashed and rest < 6.0, "Driftwinkel %.0f°, %.0f° gedreht, Neigung %.0f°, danach %.1f° Rest bei %.0f km/h, %s" % [d.w, d.dreh, d.n, rest, ks(), events.filter(func(e): return e[0] == "stunt").map(func(e): return e[3])])
	bau("serie"); await place(0, 0); launch(40 / 3.6); b.drive = {hand = 1.0}; await sim(1.5, func(_t): return false); ok("Handbremse geradeaus bleibt gerade", absf(b.global_position.x) < 0.3 and absf(b._w.y) < 0.05, "seitlich %.2f m, %.0f km/h" % [absf(b.global_position.x), ks()])

func t_rueckwaerts() -> void:
	bau("serie"); await place(0, 0); b.drive = {bremse = 1.0}; var t := await sim(6.0, func(_t): return ks() < -10.0); await sim(4.0, func(_t): return false)
	ok("S im Stand = rueckwaerts", ks() < -13.0 and ks() > -16.5 and b.st.rueckwaerts, "%.1f km/h, 10 km/h nach %.1f s, gerade %.2f m" % [ks(), t, absf(b.global_position.x)])
	b.drive = {bremse = 1.0, lenk = 1.0}; var y0 := atan2(b.global_basis.z.x, b.global_basis.z.z); await sim(1.5, func(_t): return false); var dy := rad_to_deg(wrapf(atan2(b.global_basis.z.x, b.global_basis.z.z) - y0, -PI, PI)); ok("rueckwaerts lenken wie ein Auto", dy > 40.0 and dy < 130.0 and absf(b._w.y) < 1.7 and not b.st.crashed, "rechts gehalten: Nase dreht in 1,5 s um %.0f° nach links" % dy)
	b.drive = {gas = 1.0}; t = await sim(4.0, func(_t): return ks() > 5.0); ok("W: bremst und faehrt vor", t < 3.5, "nach %.1f s wieder 5 km/h vorwaerts" % t)
	launch(0.0); await place(0, 0); launch(40 / 3.6); b.drive = {bremse = 1.0}; t = await sim(9.0, func(_t): return ks() < -1.5); ok("bremsen und halten: haelt an, dann zurueck", t > 1.4 and t < 4.0, "nach %.1f s" % t)

func t_wand() -> void:
	for v: float in [8.0, 20.0, 45.0, 70.0]:
		bau("stufe3"); await place(300, -52.0 if v < 10.0 else -45.0); events.clear(); launch(v / 3.6); b.drive = {gas = 0.1}; await sim(4.0, func(_t): return b.crash.beulen > 0.0 and b._v.length() < 0.5); var n := events.filter(func(e): return e[0] == "crash").size()
		ok("Wand mit %d" % v, not b.st.crashed and up() > 0.95 and (b.crash.beulen < 0.05 if v < 10 else b.crash.beulen > 0.05), "Aufprall %.1f m/s, Beulen %.2f, Sturz-Signal %d, vorn bei %.2f" % [b.crash.letzter, b.crash.beulen, n, b.global_position.z - 1.2 + 59.5])
	b.drive = {bremse = 1.0}; await sim(3.0, func(_t): return false); ok("kommt von der Wand weg", b.global_position.z > -55.0, "z %.1f" % b.global_position.z)

func t_regen() -> void:
	bau("serie"); await place(0, 0); game.state.weather = "regen"; b.wet = 1.0; launch(45 / 3.6); b.drive = {gas = 1.0}; await sim(0.3, func(_t): return false); b.drive.lenk = 1.0; await sim(1.2, func(_t): return false); var r: float = b._v.length() / absf(b._w.y); var n := neig()
	await place(0, 0); launch(45 / 3.6); b.drive = {gas = 1.0}; await sim(0.3, func(_t): return false); b.drive.lenk = 1.0; await sim(1.2, func(_t): return false); var r2: float = b._v.length() / absf(b._w.y)
	ok("Regen: Kurve wird weiter", r > r2 * 1.12 and not b.st.crashed, "Radius nass %.1f m, trocken %.1f m bei 45, Neigung %.1f°, Haftung %.2f" % [r, r2, n, 0.65])

func t_wiese() -> void:
	bau("serie"); await place(370, -10, 0.0, 0.2); b.drive = {gas = 1.0}; var d := {n = 0.0}; await sim(14.0, func(_t): d.n = maxf(d.n, absf(neig())); return b.global_position.z < -240); ok("faehrt ueber die Wiese", ks() > 18.0 and not b.st.crashed, "%.0f km/h, Neigung bis %.0f°, Haftung %.2f" % [ks(), d.n, b.raeder[0].mu])

func t_aufstellen() -> void:
	bau("stufe3"); await place(0, 0); launch(20.0); await sim(1.0, func(_t): return false); b.drive = {gas = 1.0, lenk = 1.0}; var t := await sim(6.0, func(_t): return b.st.crashed); b.drive = {}; await sim(3.0, func(_t): return false)
	ok("umgekippt erkannt", b.st.crashed and up() < 0.5, "nach %.1f s, liegt mit %.0f° Neigung" % [t, neig()]); var o := b.global_position
	b.crash.recover(b); await sim(1.0, func(_t): return false); ok("R stellt ihn auf", not b.st.crashed and up() > 0.99 and b.global_position.distance_to(o) < 95.0, "%.0f m neben der Stelle" % b.global_position.distance_to(o))
	await place(0, 0); b._tele_x = Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 1.8, 0)); b._tele = true; await sim(3.0, func(_t): return b.st.crashed); ok("Dach erkannt", b.st.crashed, "Neigung %.0f°" % neig()); await sim(15.5, func(_t): return not b.st.crashed); ok("steht nach 15 s von selbst auf", not b.st.crashed, "")

func t_akku() -> void:
	bau("serie"); b.strom.frei = false; await place(0, 3900); launch(45 / 3.6); b.drive = {gas = 1.0}; await sim(2.0, func(_t): return false); var a: float = b.strom.akku; var o := b.global_position; await sim(80.0, func(_t): return false); var km := o.distance_to(b.global_position) / 1000.0; var wh: float = (a - b.strom.akku) * 5400.0 / km
	ok("Verbrauch bei 45", absf(wh / 72.0 - 1.0) < 0.10, "%.0f Wh/km, Reichweite %.0f km" % [wh, 5400.0 / wh])
	b.strom.akku = 0.15; b.strom._setze(b); await place(0, 3900); b.strom.akku = 0.15; b.strom._setze(b); b.drive = {gas = 1.0}; var t := await sim(30.0, func(_t): return kmh() > 30.0); b.strom.akku = 0.0; b.strom._setze(b); await sim(25.0, func(_t): return false); ok("Schildkroete", t > 5.5 and t < 14.0 and kmh() < 27.0 and kmh() > 20.0, "unter 20 %%: 0-30 in %.1f s, leer: %.0f km/h" % [t, kmh()])

func t_hitze() -> void:
	bau("stufe3"); await place(0, 3900); b.motor.warm = 0.93; launch(60 / 3.6); b.drive = {gas = 1.0}; var d := {t = -1.0}; var v := 0.0
	await sim(60.0, func(t): if b.motor.heiss and d.t < 0.0: d.t = t; return b.global_position.z < -3800); v = kmh(); ok("Motor wird heiss und regelt ab", d.t > 5.0 and v < 71.0, "von 93 %% auf heiss in %.0f s (= %.1f min von kalt), danach %.0f km/h" % [d.t, d.t / 0.07 / 60.0, v])

func t_fern() -> void:
	var n: RigidBody3D = Vier.new(); n.set_meta("no_rider", true); root.add_child(n); n.set_remote(true); n.setup({bike = "rocks", parts = {}, colors = {}}); var S := preload("res://scripts/bike/bike_state.gd"); var P := preload("res://scripts/net/paket.gd")
	bau("serie"); await place(0, 0); launch(8.0); b.drive = {gas = 0.5, lenk = 0.5}; await sim(1.0, func(_t): return false); var d: Dictionary = P.entpacke(P.packe(b.st, {com = b.com}, 5)); var s := S.new(); P.fuelle(s, d, d, 0.0); s.transform = (b.st.transform as Transform3D).translated(Vector3(30, 0, 0)); s.speed = b.st.speed; var soll: float = b.st.lenk_r
	for i in 10: n.apply_remote(s); await process_frame
	ok("Mitspieler", not d.is_empty() and absf(n.st.lenk_r - soll) < 0.03 and n.st.dreh[0] != 0.0 and n.global_position.distance_to(s.transform.origin) < 0.5, "Einschlag %.3f / %.3f, Raeder drehen, Gang %d, Drehzahl %d" % [n.st.lenk_r, soll, n.st.gear, n.st.rpm]); n.queue_free()

func t_kosten() -> void:
	var m: RigidBody3D = Bike.new(); m.set_meta("no_rider", true); root.add_child(m); m.setup(game.stock_config("s51")); m.assist = 0.6; var aus := {}
	for lauf in 3:
		for x: Array in [["Moped", m], ["Vierrad", b]]:
			var w: RigidBody3D = x[1]; var a: RigidBody3D = b if w == m else m; if w == b: bau("stufe3")
			game.player = w; a.freeze = true; a.global_position = Vector3(-900, 1, 0); w.freeze = false; w.drive = {}; w.drive = {gas = 0.6}; w.teleport(Vector3(0, 0, 2000), 0.0); w.set_physics_process(true); for i in 30: await physics_frame
			w.messen = false; var n := int(4.0 * HZ); w.messen = true; w.mess_us = 0; w.mess_n = 0
			for i in n: w.drive.lenk = sin(i / HZ * 2.0) * 0.6; await physics_frame
			w.messen = false; aus[x[0]] = minf(aus.get(x[0], 1e9), float(w.mess_us) / w.mess_n)
	game.player = b; b.freeze = false; m.queue_free(); ok("Rechenzeit je Takt", aus.Vierrad <= aus.Moped * 1.05, "Vierrad %.0f us, Moped %.0f us (bester von 3 Laeufen)" % [aus.Vierrad, aus.Moped])

## Verlauf ausgeben: --only=verlauf --v=30 --lenk=0.5 --aus=stufe3 --hand=0 --gas=0.5 --bis=2 --los=1.0
func t_verlauf() -> void:
	bau(str(args.get("aus", "serie")), float(args.get("hilfe", "0.6"))); await place(0, 0); launch(float(args.get("v", "30")) / 3.6); b.drive = {gas = float(args.get("gas", "0.5")), bremse = float(args.get("bremse", "0"))}; await sim(float(args.get("vor", "0.3")), func(_t): return false); var z := [0]; var los := float(args.get("los", "99"))
	await sim(float(args.get("bis", "2")), func(t):
		b.drive.lenk = float(args.get("lenk", "0.5")) if t < los else float(args.get("dann", "0")); b.drive.hand = float(args.get("hand", "0")) if t < los else 0.0
		z[0] += 1
		if (z[0] - 1) % maxi(1, roundi(HZ / 20.0)) == 0: var f: Vector3 = b._v; print("   %.2f s %5.1f km/h Einschlag %6.2f° Gieren %6.3f Drift %6.1f° Neigung %5.1f° quer %.2f g Radlast %5d %5d %5d %5d  Schlupf quer %5.2f %5.2f %5.2f %5.2f" % [t, b._v.length() * 3.6, rad_to_deg(b._lenk), -b._w.y, rad_to_deg(atan2(f.dot(b._B.x), f.dot(-b._B.z))), neig(), -b._w.y * b.st.speed / 9.81, b.raeder[0].N, b.raeder[1].N, b.raeder[2].N, b.raeder[3].N, b.raeder[0].vs, b.raeder[1].vs, b.raeder[2].vs, b.raeder[3].vs])
		return false)

## Loses Zeug und schwere Tonnen auf der Strasse
func t_kram() -> void:
	for x: Array in [[4.0, 0.35], [25.0, 0.6], [120.0, 0.9]]:
		bau("serie"); await place(0, 0); var k := RigidBody3D.new(); k.mass = x[0]; k.collision_layer = 4; k.collision_mask = 1 | 2 | 4 | 8 | 16; var c := CollisionShape3D.new(); var q := BoxShape3D.new(); q.size = Vector3.ONE * x[1]; c.shape = q; k.add_child(c); root.add_child(k); k.global_position = Vector3(-0.5, x[1] * 0.5, -12)
		launch(40 / 3.6); b.drive = {gas = 0.6}; var d := {y = 0.0, n = 0.0}; await sim(2.0, func(_t): d.y = maxf(d.y, b.global_position.y); d.n = maxf(d.n, absf(neig())); return false)
		ok("Kiste %d kg, %.1f m" % [x[0], x[1]], d.y < 0.12 and d.n < 10.0 and not b.st.crashed and ks() > (28.0 if x[0] < 50 else 12.0) and k.global_position.distance_to(Vector3(-0.5, 0, -12)) > 1.0, "Auto hoechstens %.2f m hoch, Neigung %.0f°, noch %.0f km/h, Kiste flog %.0f m, Beulen %.2f" % [d.y, d.n, ks(), k.global_position.distance_to(Vector3(-0.5, 0, -12)), b.crash.beulen]); k.queue_free()

## Kamera, Tacho, Effekte und Zu-Fuss-Gehen mit dem Vierrad: laeuft ohne Fehlermeldung (die stehen sonst als SCRIPT ERROR in der Ausgabe) und die Kamera bleibt in der Naehe
func t_umfeld() -> void:
	var we := Welt.new(); we.sys.ground = Boden.new(); we.add_child(we.sys.ground); root.add_child(we); game.world = we
	bau("stufe3"); await place(0, 0); var rig: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(b); var ta: Control = load("res://scripts/ui/tacho.gd").new(); root.add_child(ta); var fx: Node = load("res://scripts/fx/bike_fx.gd").new(); b.add_child(fx); fx.setup("rocks", b.cfg)
	for m: String in ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"]:
		await place(0, 0); rig._setze_modus(m); launch(12.0); b.drive = {gas = 0.6, lenk = 0.2}; var d := {max = 0.0, min = 99.0, dreh = 0.0, alt = Vector3.ZERO, ruck = 0.0, n = 0}
		await sim(3.0, func(t):
			ta.aktualisiere(b, 1.0 / HZ); fx.update_state(b.st, 1.0 / HZ); var o: Vector3 = b.st.transform.affine_inverse() * rig.cam.global_position; var l := o.length()
			if t > 1.0: d.max = maxf(d.max, l); d.min = minf(d.min, l); d.ruck = maxf(d.ruck, o.distance_to(d.alt)); d.n += 1
			d.alt = o; return false)
		ok("Kamera " + m, d.max < 14.0 and (d.min > 1.9 or m in ["lenker", "helm"]) and (d.ruck < 0.15 or m == "kino"), "%.2f bis %.2f m vom Auto, hoechstens %.3f m Sprung je Takt, Ort %s" % [d.min, d.max, d.ruck, d.alt])
	ok("Tacho", ta._e and absf(ta.kmh - absf(ks())) < 1.5, "zeigt %.0f km/h, Skala bis %.0f" % [ta.kmh, ta.skala])
	var D := load("res://scripts/bike/dyno.gd"); var M := load("res://scripts/bike/engine.gd")
	for k: String in ["serie", "stufe3", "extrem"]: bau(k); if args.has("dyno"): var q: Dictionary = Vier.werte(b.cfg); print(k, " kw ", q.kw, " nm ", q.nm, " n_max ", q.n_max, " v_grenze ", q.v_grenze, " kupplung ", q.kupplung_nm, " kette ", q.kette_nm, " eta ", q.eta, " end ", q.end, " ", q.gaenge, " cda ", q.cda, " ab ", q.ab_v, " ", q.ab_h); for v in [60, 90, 100, 110]: print("     ", v, " F ", D.force(q, M.full(q, v / 3.6 / q.rad_h * 10 * 9.5493), 10.0), " W ", D.resist(q, v / 3.6, q.masse + 75))
	for k: String in ["serie", "stufe3", "extrem"]: bau(k); print("          Dyno.vmax %s: Katalogwerte %.0f km/h, werte() %.0f km/h" % [k, D.vmax(M.params(b.cfg)) * 3.6, D.vmax(Vier.werte(b.cfg)) * 3.6])
	rig.queue_free(); ta.queue_free(); fx.queue_free(); game.world = null; we.queue_free(); await physics_frame

## Mit den echten Tasten: W, S, A/D, Umschalt, R
func t_tasten() -> void:
	bau("stufe3"); await place(0, 0); b.drive = {}; b.input_enabled = true
	Input.action_press("gas"); await sim(4.0, func(_t): return false); var v := ks(); ok("W faehrt", v > 24.0, "%.0f km/h nach 4 s" % v)
	Input.action_press("rechts"); await sim(1.0, func(_t): return false); ok("D lenkt rechts", b._w.y < -0.3 and b.st.steer > 0.0 and b.global_basis.z.x < 0.0, "Gieren %.2f rad/s" % b._w.y); Input.action_release("rechts")
	Input.action_press("links"); await sim(1.0, func(_t): return false); ok("A lenkt links", b._w.y > 0.3, "Gieren %.2f rad/s" % b._w.y); var w0 := absf(b._w.y)
	Input.action_press("kupplung"); await sim(0.8, func(_t): return false); var f: Vector3 = b._v; var dr := absf(rad_to_deg(atan2(f.dot(b._B.x), f.dot(-b._B.z)))); ok("Umschalt: Heck rutscht", dr > 12.0 and b.st.handbremse > 0.9, "Driftwinkel %.0f°, Gieren %.1f statt %.1f rad/s" % [dr, absf(b._w.y), w0]); Input.action_release("kupplung"); Input.action_release("links"); Input.action_release("gas")
	await sim(1.0, func(_t): return false); Input.action_press("bremse"); await sim(6.0, func(_t): return false); ok("S bremst, dann rueckwaerts", ks() < -8.0 and b.st.rueckwaerts, "%.0f km/h" % ks()); Input.action_release("bremse"); await sim(4.0, func(_t): return false); ok("losgelassen rollt er aus und steht", absf(ks()) < 0.5, "%.1f km/h" % ks())
	b._tele_x = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.9, 0)); b._tele = true; await sim(2.0, func(_t): return b.st.crashed); await sim(0.8, func(_t): return false); Input.action_press("reset"); await physics_frame; await physics_frame; Input.action_release("reset"); await sim(0.6, func(_t): return false); ok("umgekippt, R stellt ihn auf", not b.st.crashed and up() > 0.99, "")
	b.drive = {gas = 0.0}

## Das Bild folgt der Physik: Raeder stehen auf dem Boden, vorn schlagen sie richtig herum ein, drehen vorwaerts
func t_bild() -> void:
	bau("stufe3"); await place(0, 0); await process_frame; var v: Node3D = b.visual; var l := []; var gut := true
	for n: String in ["vl", "vr", "hl", "hr"]: var y: float = (v.kn["wheel_" + n] as Node3D).global_position.y - 0.268; l.append(snappedf(y * 1000.0, 0.1)); gut = gut and absf(y) < 0.012
	ok("Raeder stehen auf dem Boden", gut, "Unterkante %s mm" % [l]); launch(5.0); b.drive = {gas = 0.4, lenk = 1.0}; await sim(0.5, func(_t): return false); await process_frame
	var q: Vector3 = b.global_basis.inverse() * -(v.kn["steer_vr"] as Node3D).global_basis.z; ok("rechts eingeschlagen", q.x > 0.1, "Vorderrad zeigt %.0f° nach rechts" % rad_to_deg(atan2(q.x, -q.z)))
	b.drive = {gas = 0.4}; await sim(1.0, func(_t): return false); await process_frame; var r: Node3D = v.kn["wheel_hl"]; var a: Vector3 = b.global_basis.inverse() * r.global_basis.y; await physics_frame; await process_frame; await physics_frame; await process_frame; var c: Vector3 = b.global_basis.inverse() * r.global_basis.y; var dw := atan2(a.y * c.z - a.z * c.y, a.y * c.y + a.z * c.z); ok("Raeder drehen vorwaerts", signf(dw) == -1.0, "%.0f° in zwei Takten" % rad_to_deg(dw))
