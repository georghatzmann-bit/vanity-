extends SceneTree
## Fahrphysik-Pruefstand (ohne Grafik). Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_physik.gd -- [--only=wheelie,bordstein] [--minuten=4] [--spur]
## Jede Pruefung druckt Messwerte und OK/FEHLER; Rueckgabewert = Zahl der Fehler.
const Bike := preload("res://scripts/bike/bike.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
## Seit dem Kruemmer-Modell gehoert zu starken Zylindern ein passender Kruemmer (krm_*): Ohne ihn staut das Abgas und die Leistung bricht ein.
## Die Membran steckte frueher im 21er Flachschieber und ist jetzt ein eigenes Teil (mem_gfk).
const SETS := {
	serie = [],
	sport = ["zyl_50s", "ver_19", "luf_sport", "aus_sport", "zue_elek", "kol_sport"],
	siebz = ["zyl_70", "ver_21", "luf_sport", "aus_reso", "zue_vape", "kol_einring", "kup_4", "kw_fein", "rit_16", "bre_scheibe", "rei_sport"],
	neunz = ["zyl_90", "ver_21m", "luf_race", "aus_reso2", "zue_vape", "kol_einring", "kup_5", "kw_verst", "get_5", "rit_17", "bre_scheibe", "rei_sport", "gab_sport", "dae_sport", "krm_36", "mem_gfk"],
	renn = ["aus_reso2", "krm_36", "ver_32", "pri_lang", "get_5w", "zyl_125gp", "zue_race", "kw_renn", "kup_5", "kpf_sport", "mem_doppel", "ket_verst", "rit_18"],      # der staerkste belegte Umbau (130 cm³, rund 35 PS)
	ende = ["zyl_125", "ver_28", "luf_race", "aus_doppel", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_18", "ket_race", "len_stummel", "sit_hoecker", "spi_ohne", "rei_slick", "fel_gold", "bre_race", "gab_usd", "dae_gas", "ext_nitro", "krm_ti40"],
}
var b: RigidBody3D
var world: Node3D
var game: Node
var fails := 0
var HZ := float(Engine.physics_ticks_per_second)      ## Physik-Takte je Sekunde (project.godot). Aufruf immer mit --fixed-fps gleich diesem Wert
var checks := 0
var args := {}
var events := []
var t0 := 0

func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); game.state = game.new_state(); root.get_node("Geo").free()
	for s in ["stunt", "crash", "wheelie_live"]: root.get_node("Events").connect(s, func(a = null, c = null, d = null): if s != "wheelie_live": events.append([s, a, c, d]))
	Eingabe.setup(); _terrain(); await physics_frame
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b
	var only: Array = Array(str(args.only).split(",")) if args.has("only") else liste()
	for n in only: t0 = Time.get_ticks_msec(); print("\n== ", n); events.clear(); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(fails)

## Reihenfolge ohne --only (test_wheelie.gd erbt alles und hat eine eigene Liste)
func liste() -> Array: return ["katalog", "eingaben", "stand", "beschleunigung", "bremsen", "gerade", "kurve", "wheelie_serie", "wheelie_getunt", "wheelie_gaenge", "ueberschlag", "gastippen", "stoppie", "burnout", "burnout_tasten", "kunst", "lenken_stand", "huepf_stelle", "drift", "bordstein", "kante", "buckel", "sprung", "huepfer", "backflip", "whip", "whip_taste", "gelaende", "nass", "wand", "sturz", "verkehr", "hang", "schwalbe", "zufall"]

func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])

# --- Gelaende -------------------------------------------------------------------------------------------------------------
func _box(size: Vector3, pos: Vector3, rot := Vector3.ZERO, surf := "asphalt") -> StaticBody3D:
	var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = size; c.shape = x; s.add_child(c)
	s.position = pos; s.rotation = rot; s.collision_layer = 1; s.set_meta("surface", surf); world.add_child(s); return s

func _mesh(f: Callable, x0: float, x1: float, z0: float, z1: float, step: float, surf: String) -> void:
	var v := PackedVector3Array(); var nx := int((x1 - x0) / step); var nz := int((z1 - z0) / step)
	for j in nz:
		for i in nx:
			var p := func(a: int, c: int) -> Vector3: var x := x0 + a * step; var z := z0 + c * step; return Vector3(x, f.call(x, z), z)
			var a: Vector3 = p.call(i, j); var c: Vector3 = p.call(i + 1, j); var d: Vector3 = p.call(i + 1, j + 1); var e: Vector3 = p.call(i, j + 1)
			v.append_array([a, c, d, a, d, e])
	var s := StaticBody3D.new(); var cs := CollisionShape3D.new(); var sh := ConcavePolygonShape3D.new(); sh.set_faces(v); cs.shape = sh; s.add_child(cs); s.set_meta("surface", surf); s.collision_layer = 1; world.add_child(s)

func _terrain() -> void:
	world = Node3D.new(); root.add_child(world)
	_box(Vector3(4000, 2, 8000), Vector3(0, -1, 0))                                            # Platte
	_box(Vector3(6, 0.12, 40), Vector3(100, 0.06, -60))                                         # Bordstein 12 cm, Kante bei z = -40
	_mesh(func(x, z): return 0.0 if absf(z + 50.0) > 12.0 else 0.09 * (1.0 - cos((z + 38.0) / 2.4 * TAU)) * 0.5, 146, 154, -70, -30, 0.2, "asphalt")   # 10 Buckel, 9 cm
	# Sprungschanze 24 Grad (3 m lang gekruemmt) mit Auslauf
	_mesh(func(_x, z): var u: float = clampf(-z - 40.0, 0.0, 6.0); return 0.036 * u * u if -z < 46.0 else -0.5, 197, 203, -48, -36, 0.25, "asphalt")
	_mesh(func(_x, z): var u: float = clampf(-z - 40.0, 0.0, 7.0); return 0.075 * u * u if -z < 47.0 else -0.5, 247, 253, -49, -36, 0.25, "asphalt")  # steil fuer Flips
	_mesh(func(_x, z): var u: float = -z; return clampf((86.0 - u) * 0.17, 0.0, 4.2) if u > 55.0 else -0.5, 240, 260, -110, -58, 1.0, "dirt")           # Landehuegel
	_box(Vector3(10, 4, 1), Vector3(300, 2, -60))                                               # Wand
	_mesh(func(x, z): return 0.05 + 0.12 * sin(x * 0.7) * sin(z * 0.45) + 0.05 * sin(z * 1.9 + x), 340, 400, -260, 0, 1.0, "grass")
	_box(Vector3(20, 1, 80), Vector3(450, 0, -40), Vector3(deg_to_rad(12), 0, 0))               # Hang 12 Grad

# --- Hilfen ----------------------------------------------------------------------------------------------------------------
func mount(set_name: String, bike := "s51", assist := 0.6, auto := true) -> Dictionary:
	var c: Dictionary = game.stock_config(bike); for id in SETS[set_name]: c.parts[game.part(id).slot] = id
	game.settings.assist = assist; game.settings.auto_shift = auto; game.settings.kupplung_echt = false; b.setup(c); b.assist = assist; b.motor.auto = auto; return c

func place(x: float, z: float, yaw := 0.0, y := 0.0) -> void:
	b.drive = {gas = 0.0}; b.st.crashed = false; b.wet = 0.0; b.nitro_fill = 1.0
	if b.crash.t > 0.0: b.crash.recover(b)
	b.crash.t = 0.0; b.teleport(Vector3(x, y, z), yaw); for i in 40: await physics_frame

func launch(v: float) -> void:                                                                    ## sofort auf Tempo bringen
	var f: Vector3 = -b.global_basis.z; b._dv += f * v; for wh in [b.wf, b.wr]: wh.w = v / wh.R
	var g := 1; while g < b.motor.gears.size() - 1 and v / b.wr.R * b.motor.gears[g] * 9.55 > b.motor.n_peak * 0.85: g += 1
	b.motor.gear = g; b.motor.w = v / b.wr.R * b.motor.gears[g]
	if b.motor.vario: b.motor.rollt(v / b.wr.R)                                                   # Roller: der Riemen steht schon richtig

func sim(sec: float, f: Callable) -> float:                                                       ## f(t) -> true beendet
	var n := int(sec * HZ)
	for i in n:
		await physics_frame
		if f.call(i / HZ) == true: return i / HZ
	return sec
func kmh() -> float: return b._v.length() * 3.6
func deg(x: float) -> float: return rad_to_deg(x)

# --- Pruefungen --------------------------------------------------------------------------------------------------------------
func t_katalog() -> void:
	var c: Dictionary = game.catalog; var slots := {}; var ids := {}; var bad := []; var def: Dictionary = b.Motor.DEF
	for s in c.slots: slots[s.id] = 0
	for p in c.parts:
		if not slots.has(p.slot): bad.append(p.id)
		slots[p.slot] += 1; ids[p.id] = p
		for k: String in p.mods: if not def.has(k) and not def.has(k.trim_suffix("_x").trim_suffix("_p")): bad.append(p.id + ":" + k)
	for p in c.parts: for n in p.needs: if not ids.has(n): bad.append(p.id + "->" + n)
	# Bis 27.12. verlangte der Test ein Serienteil auf JEDEM Platz an jedem Moped, mit Ausnahmen fuer E Ride und Beta. Seit es eigene Plaetze gibt (Akku, Controller, Variomatik, Riemen, Kettenrad ...),
	# ist das falsch: eine S51 hat keinen Akku. Jetzt gilt fuer alle, ohne Ausnahme: jedes Serienteil gibt es, es sitzt auf seinem Platz und passt an dieses Moped. Und sobald man auf einem Platz etwas kaufen kann,
	# muss dort auch ein Serienteil sein, sonst kaeme man nicht mehr zurueck.
	var passt := func(p: Dictionary, bk: String) -> bool: return p.fits.is_empty() or bk in p.fits
	for bk: String in c.bikes:
		var serie: Dictionary = c.bikes[bk].stock
		for s: String in serie:
			var p: Variant = ids.get(serie[s]); if p == null or p.slot != s or not passt.call(p, bk): bad.append("%s/%s Serienteil" % [bk, s])
		for p in c.parts: if not serie.has(p.slot) and passt.call(p, bk) and not "%s/%s" % [bk, p.slot] in bad: bad.append("%s/%s" % [bk, p.slot])
	for s in slots: if slots[s] == 0: bad.append("Platz ohne Teile: " + s)
	ok("Katalog", bad.is_empty() and c.parts.size() >= 60, "%d Teile, %d Slots %s" % [c.parts.size(), slots.size(), bad])
	for k in SETS: var s := Dyno.stats(mount(k)); print("   %-7s %5.1f PS @%5d  %4.1f Nm @%5d  Vmax %3d/%3d  0-50 %4.1f s  %.1f kg  Wheelie %.2f" % [k, s.ps, s.n_ps, s.nm, s.n_nm, s.vmax, s.vmax_extra, s.t50, s.gewicht, s.wheelie])

func t_eingaben() -> void:
	var n := 0; for a in Eingabe.DEFAULT: n += InputMap.action_get_events(a).size()
	ok("Aktionen", n >= 45 and InputMap.has_action("trick3"), "%d Belegungen, Gas = %s / %s" % [n, Eingabe.label("gas"), Eingabe.label("gas", true)])

func t_stand() -> void:
	mount("serie"); await place(0, 0); var a := b.global_position; var mm := [0.0]
	await sim(4.0, func(_t): mm[0] = maxf(mm[0], absf(b.st.lean)); return false); var m: float = mm[0]
	ok("steht still", a.distance_to(b.global_position) < 0.05 and m < 0.12 and not b.st.crashed, "Versatz %.3f m, Neigung %.1f°, Einfederung v/h %.0f/%.0f mm, y %.3f, Leerlauf %d" % [a.distance_to(b.global_position), deg(m), b.st.susp_f * 1000, b.st.susp_r * 1000, b.global_position.y, b.st.rpm])
	b.drive = {bremse = 1.0}; await sim(3.0, func(_t): return false)
	ok("rueckwaerts schieben", b.st.speed < -0.8 and b.st.speed > -2.5, "%.2f m/s" % b.st.speed)

func t_beschleunigung() -> void:
	var soll := {serie = [55, 68, 6.0, 14.0], sport = [68, 82, 3.5, 8.0], siebz = [82, 104, 2.5, 6.0], neunz = [100, 122, 2.0, 5.0], ende = [130, 165, 1.3, 4.0]}
	for k in ["serie", "sport", "siebz", "neunz", "ende"]:
		mount(k); await place(0, 3900); var d := {t50 = 0.0, vm = 0.0, drift = 0.0, gears = 0}
		b.drive = {gas = 1.0, hinten = -0.6 if k in ["neunz", "ende"] else 0.0}
		await sim(75.0 if k == "serie" else 60.0, func(t):
			var v := kmh(); if v > 50.0 and d.t50 == 0.0: d.t50 = t
			d.vm = maxf(d.vm, v); d.drift = maxf(d.drift, absf(b.global_position.x)); d.gears = maxi(d.gears, b.st.gear); return b.global_position.z < -3800)
		var s: Array = soll[k]; ok(k, d.vm > s[0] and d.vm < s[1] and d.t50 > s[2] and d.t50 < s[3] and not b.st.crashed, "Vmax %.0f km/h, 0-50 %.1f s, Gang %d, seitlich %.2f m" % [d.vm, d.t50, d.gears, d.drift])
	mount("ende"); await place(0, 3900); b.drive = {gas = 1.0, hinten = -0.6}; var x := {v = 0.0}
	await sim(28.0, func(_t): return false); b.drive.nitro = true; await sim(4.5, func(_t): x.v = maxf(x.v, kmh()); return false)
	ok("Nitro", x.v > 142 and x.v < 200, "%.0f km/h" % x.v)

func t_bremsen() -> void:
	for k in ["serie", "siebz", "ende"]:
		mount(k); await place(0, 0); launch(50 / 3.6); b.drive = {}; b.drive = {gas = 0.2}; await sim(0.5, func(_t): return false)
		var v0: float = b._v.length(); var z := b.global_position; b.drive = {bremse = 1.0, vorn = 0.8 if k != "serie" else 1.0}; var pm := [0.0]
		await sim(6.0, func(_t): pm[0] = minf(pm[0], b.st.pitch); return b._v.length() < 0.3)
		var d := b.global_position.distance_to(z) * pow(13.89 / v0, 2.0); var lim: Array = {serie = [14, 27], siebz = [8.5, 15], ende = [7.0, 14.5]}[k]      # mehr als 0,7 g geht ohne Stoppie nicht
		ok(k, d > lim[0] and d < lim[1] and not b.st.crashed, "Bremsweg aus 50: %.1f m (%.1f m/s²), Nase %.0f°" % [d, 13.89 * 13.89 / 2.0 / d, deg(pm[0])])

	mount("serie"); await place(0, 0); launch(50 / 3.6); b.drive = {gas = 0.2}; await sim(0.5, func(_t): return false); var z2 := b.global_position; var v2: float = b._v.length(); b.drive = {bremse = 1.0}
	await sim(6.0, func(_t): return b._v.length() < 0.3); var d2 := b.global_position.distance_to(z2) * pow(13.89 / v2, 2.0); ok("serie, nur Bremstaste", d2 < 24 and not b.st.crashed, "%.1f m" % d2)

func t_gerade() -> void:
	for k in ["serie", "ende"]:
		for v in ([30, 55] if k == "serie" else [50, 130]):
			mount(k); await place(0, 3000); launch(v / 3.6); b.drive = {gas = 0.3}; await sim(1.5, func(_t): return false)
			var a := [0.0, 0, 0.0, b.global_position.x]; var dr := Vector2(b._v.x, b._v.z).normalized(); var p0 := Vector2(b.global_position.x, b.global_position.z); var side := func() -> float: return (Vector2(b.global_position.x, b.global_position.z) - p0).cross(dr)
			await sim(5.0, func(_t): a[0] += b.st.lean * b.st.lean; a[1] += 1; a[2] += b._w.y * b._w.y; b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.6 + 0.25, 0, 1)}; return false)
			var rms := deg(sqrt(a[0] / a[1])); ok("%s %d km/h" % [k, v], rms < 0.25 and absf(side.call()) < 0.4, "Roll-RMS %.3f°, Gier-RMS %.3f°/s, seitlich %.2f m" % [rms, deg(sqrt(a[2] / a[1])), side.call()])
	mount("serie"); await place(0, 3000); launch(50 / 3.6); b.drive = {gas = 0.6}; await sim(1.0, func(_t): return false); b._dw += Vector3(0, 0, 1.6); var e := [0.0]
	await sim(0.6, func(_t): e[0] = maxf(e[0], absf(b.st.lean)); return false); await sim(1.4, func(_t): return false)
	ok("Stoss von der Seite faengt sich", absf(b.st.lean) < 0.02 and not b.st.crashed, "Auslenkung %.1f°, danach %.2f°" % [deg(e[0]), deg(b.st.lean)])

func t_kurve() -> void:
	for k in ["serie", "ende"]:
		for v in [15, 30, 50, 80]:
			if v == 80 and k == "serie": continue
			mount(k); await place(0, 0); launch(v / 3.6); await sim(0.6, func(_t): b.drive = {gas = 0.3}; return false)
			var s := {counter = 0.0, t45 = 0.0, lean = 0.0, n = 0, yaw = 0.0, max = 0.0, v = 0.0, jit = 0.0, last = 0.0}
			await sim(3.2, func(t):
				b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.9 + 0.35, 0, 1), lenk = 1.0}
				s.counter = minf(s.counter, b.st.steer) if t < 0.6 else s.counter; s.max = maxf(s.max, b.st.lean)
				if s.t45 == 0.0 and b.st.lean > 0.6: s.t45 = t
				if t > 1.8: s.lean += b.st.lean; s.yaw += -b._w.y; s.v += Vector2(b._v.x, b._v.z).length(); s.n += 1; s.jit = maxf(s.jit, absf(b.st.lean - s.last))
				s.last = b.st.lean; return b.st.crashed)
			var lean := deg(s.lean / maxf(s.n, 1)); var r: float = s.v / maxf(absf(s.yaw), 0.01); var theo: float = pow(s.v / maxf(s.n, 1), 2) / 9.81 / tan(deg_to_rad(maxf(lean, 1)) + atan2(b.com.x, b.com.y))
			# 26.12.: voll gehalten sind es bei "Normal" rund 34 Grad statt 40 ("immer noch bisschen zu hektisch")
			ok("%s %d km/h" % [k, v], not b.st.crashed and lean > (24 if v == 15 else 32) and lean < 54 and r / theo > 0.55 and r / theo < 1.05 and deg(s.jit) < 0.7, "Schraeglage %.1f° (max %.1f°), Radius %.1f m (nur aus der Schraeglage waeren es %.1f, die Reifen halten seitlich mehr), Gegenlenken %.1f°, nach %.2f s bei 34°" % [lean, deg(s.max), r, theo, deg(s.counter), s.t45])
			b.drive = {gas = 0.4}; var tt := await sim(2.0, func(_t): return absf(b.st.lean) < 0.05)
			ok("   richtet sich auf", tt < 1.3 and not b.st.crashed, "%.2f s" % tt)

func _wheelie(k: String, secs: float, v0 := 0.0, assist := 0.6, reg := true) -> Dictionary:
	mount(k, "s51", assist); await place(0, 3800); var o := {ang = 0.0, best = 0.0, dist = 0.0, t = 0.0, sum = 0.0, n = 0}; var cur := [0.0, 0.0]
	if v0 > 0.0: launch(v0 / 3.6); b.drive = {gas = 0.5}; await sim(0.4, func(_t): return false)
	else: b.drive = {gas = 1.0, kupplung = 1.0}; await sim(0.7, func(_t): return false)
	await sim(secs, func(t):
		var p: float = b.st.pitch; var hold: bool = t < 0.6 if reg else true
		if reg and t > 0.6: b.drive = {gas = 1.0 if b.pitch_bal > -0.05 else 0.0, hinten = 1.0 if p < 0.5 else 0.0, bremse = 0.4 if b.pitch_bal < -0.12 else 0.0}
		else: b.drive = {gas = 1.0, hinten = 1.0 if hold else 0.0}
		if b.st.wheelie: cur[0] += 1.0 / HZ; cur[1] += b._v.length() / HZ; o.ang = maxf(o.ang, p); o.sum += p; o.n += 1
		else: cur[0] = 0.0; cur[1] = 0.0
		if cur[0] > o.t: o.t = cur[0]; o.dist = cur[1]
		return b.st.crashed)
	return o

func t_wheelie_serie() -> void:
	var o := await _wheelie("serie", 5.0); ok("Serie huepft nur kurz", o.t > 0.2 and o.t < 2.2 and deg(o.ang) > 7 and deg(o.ang) < 38 and not b.st.crashed, "max %.0f°, %.2f s, %.1f m" % [deg(o.ang), o.t, o.dist])
	o = await _wheelie("serie", 4.0, 30); ok("Serie bei 30 km/h: keiner", deg(o.ang) < 15, "max %.0f°, %.2f s" % [deg(o.ang), o.t])

func t_wheelie_getunt() -> void:
	for k in ["siebz", "neunz", "ende"]:
		var o := await _wheelie(k, 14.0); var avg := deg(o.sum / maxf(o.n, 1))
		ok(k, not b.st.crashed and o.t > (10.0 if k != "siebz" else 3.0) and avg > 25, "haelt %.1f s, %.0f m, Winkel im Mittel %.0f°, max %.0f°, Tempo am Ende %.0f km/h" % [o.t, o.dist, avg, deg(o.ang), kmh()])

func t_wheelie_gaenge() -> void:
	for v in [12, 30]: var o := await _wheelie("renn", 4.0, v); ok("Rennmotor aus %d km/h, 1. Gang: hebt mit Gas" % v, o.t > 1.5 and deg(o.ang) > 18.0, "Gang %d, %.1f s, max %.0f°%s" % [b.st.gear, o.t, deg(o.ang), ", kippt" if b.st.crashed else ""])
	for v in [75, 100]: var o := await _wheelie("renn", 4.0, v); ok("Rennmotor aus %d km/h, lange Gänge: bleibt unten" % v, deg(o.ang) < 12.0 and not b.st.crashed, "Gang %d, max %.0f°" % [b.st.gear, deg(o.ang)])

## Tastatur: Tempo halten heisst W tippen (0 oder 100 % Gas). Die Automatik darf dabei nicht hin und her schalten
func t_gastippen() -> void:
	for bk in ["s51", "schwalbe", "star", "sr50"]:
		for k in ["serie", "siebz", "ende"]:
			var schlimm := 0; var um_alle := 0; var viel := 0; var info := ""
			for x in [[30, 0.4, 0.4], [30, 1.0, 1.0], [30, 2.0, 1.0], [38, 0.3, 0.3], [20, 0.6, 0.3], [45, 0.5, 0.5]]:
				mount(k, bk); await place(0, 3900); launch(x[0] / 3.6); var o := {g = b.motor.gear, l = 0, n = 0, um = 0}
				await sim(12.0, func(t):
					b.drive = {gas = 1.0 if fmod(t, x[1] + x[2]) < x[1] else 0.0, hinten = -0.5}; var g: int = b.motor.gear
					if g != o.g: var d := signi(g - o.g); o.um += int(o.l != 0 and d != o.l); o.l = d; o.n += 1; o.g = g
					return false)
				schlimm = maxi(schlimm, o.um); um_alle += o.um; viel = maxi(viel, o.n); info += "%d " % o.n
			ok("%s %s: Gastaste tippen, kein Pendeln" % [bk, k], schlimm <= 1 and um_alle <= 2 and viel <= 5, "Wechsel in 12 s: %s, Umkehrungen zusammen %d" % [info, um_alle])
	mount("siebz"); await place(0, 0); launch(45 / 3.6); b.motor.gear = 4; b.motor.w = b.wr.w * b.motor.gears[4]; b.drive = {gas = 0.3}; await sim(1.0, func(_t): return false); var g1: int = b.motor.gear
	b.drive = {gas = 1.0}; var t := await sim(2.5, func(_t): return b.motor.gear < g1); ok("Vollgas im zu hohen Gang schaltet runter", g1 == 4 and b.motor.gear < g1 and t < 1.6, "Gang %d -> %d nach %.1f s" % [g1, b.motor.gear, t])

func t_ueberschlag() -> void:
	var o := await _wheelie("ende", 6.0, 0.0, 0.6, false); ok("Ueberziehen kippt nach hinten", b.st.crashed and b.crash.reason in ["ueberschlag", "kopf"], "max %.0f°, Grund %s" % [deg(o.ang), b.crash.reason])
	await sim(3.2, func(_t): return not b.st.crashed); ok("steht wieder auf", not b.st.crashed and b.global_basis.y.y > 0.9, "")

## 0.2.2: Der Stoppie wird selbst gehalten, wer S nur festhaelt, geht ueber den Lenker (Vorgabe Teil C). Darum hier 0,7 s ziehen und loslassen. Halten und Ueberziehen prueft test_wheelie (stoppie_halten)
func t_stoppie() -> void:
	for k in ["serie", "siebz", "ende"]:
		mount(k); await place(0, 0); launch(50 / 3.6); b.drive = {gas = 0.3}; await sim(0.4, func(_t): return false); var o := {a = 0.0, t = 0.0}
		await sim(4.0, func(t): b.drive = {bremse = 1.0 if t < 0.7 else 0.0, kupplung = 1.0}; o.a = minf(o.a, b.st.pitch); o.t += 1.0 / HZ if b.st.stoppie else 0.0; return b.st.crashed or b._v.length() < 0.4)
		ok("%s: Stoppie" % k, deg(o.a) < -10 and deg(o.a) > -80 and not b.st.crashed and o.t > 0.35, "%.0f°, %.2f s" % [deg(o.a), o.t])

func t_burnout() -> void:
	mount("neunz"); await place(0, 0); var o := {s = 0.0, y = 0.0, d = 0.0}; b.drive = {gas = 1.0, hand = 1.0}
	await sim(3.5, func(_t): o.s = maxf(o.s, b.st.spin_r); return false); o.d = b.global_position.length()
	ok("Burnout", o.s > 6 and o.d < 6 and not b.st.crashed, "Schlupf %.1f m/s, gewandert %.1f m" % [o.s, o.d])
	b.drive = {gas = 1.0, hand = 1.0, lenk = 1.0}; await sim(5.0, func(_t): o.y += -b._w.y / HZ; return b.st.crashed)
	ok("Donut", o.y > 6.3 and not b.st.crashed, "%.1f Umdrehungen, Meldungen %s" % [o.y / TAU, events.map(func(e): return e[3])])

## W und S im Stand (Nacht-Vorgabe 2d): Reihenfolge egal, kein Zucken, A/D schwenkt, S los = losfahren. Die Serien-S51 schafft es nur mit der Kupplung, in Fahrt bremst S wie immer
func t_burnout_tasten() -> void:
	for x: Array in [["neunz", "s51"], ["serie", "eride"], ["serie", "ninja"], ["serie", "r125"]]:
		for erst: String in ["gas", "bremse"]:
			mount(x[0], x[1]); b.motor.auto = true; await place(0, 0); var o := {t = 0.0, d = 0.0, y = 0.0, los = 0.0}
			b.drive = {erst: 1.0}; await sim(0.1, func(_t): return false); b.drive = {gas = 1.0, bremse = 1.0}; await sim(3.0, func(_t): o.t += 1.0 / HZ if b.st.spin_r > 3.0 else 0.0; o.d = maxf(o.d, b.global_position.length()); return false)
			b.drive = {gas = 1.0, bremse = 1.0, lenk = 1.0}; await sim(3.0, func(_t): o.y += -b._w.y / HZ; return b.st.crashed)
			b.drive = {gas = 1.0}; await sim(1.5, func(_t): o.los += 1.0 / HZ if b.st.spin_r > 1.0 else 0.0; return b.st.crashed)
			ok("%s %s, erst %s" % [x[1], x[0], erst], o.t > 1.5 and o.d < 1.2 and o.y > 1.2 and o.y < 3.4 and kmh() > 8.0 and not b.st.crashed, "dreht %.1f s durch, wandert %.2f m, schwenkt %.0f°, faehrt los mit %.0f km/h (%.1f s durchgedreht)" % [o.t, o.d, deg(o.y), kmh(), o.los])
	for kup: bool in [false, true]:
		mount("serie"); b.motor.auto = true; await place(0, 0); var o := {t = 0.0, d = 0.0}
		await sim(3.0, func(t: float): b.drive = {gas = 1.0, bremse = 1.0, kupplung = 1.0 if kup and t < 0.7 else 0.0}; o.t += 1.0 / HZ if b.st.spin_r > 3.0 else 0.0; return false); o.d = b.global_position.length()
		ok("s51 Serie%s" % (" mit Kupplung" if kup else ": quietscht nur kurz"), (o.t > 1.2 if kup else o.t < 0.9) and o.d < 1.0 and not b.st.crashed, "%.1f s, wandert %.2f m" % [o.t, o.d])
	mount("neunz"); await place(0, 0); launch(12.0); b.drive = {gas = 1.0, bremse = 1.0}; var w := await sim(4.0, func(_t): return b.st.speed < 1.0); ok("in Fahrt bremst W und S", w < 3.0 and not b.st.crashed, "aus 43 km/h in %.1f s" % w)

## Im Stand dreht A/D nur den Lenker (Nacht-Vorgabe Teil 1, Stand und Luft)
func t_lenken_stand() -> void:
	for bk: String in ["s51", "eride", "ninja", "r125", "jet"]:
		mount("serie", bk); await place(0, 0); await sim(0.8, func(_t): return false); var p0 := b.global_position; var y0 := b.global_rotation.y; var o := {w = 0.0, d = 0.0, l = 0.0}
		await sim(3.0, func(t: float): b.drive = {lenk = 1.0 if t < 1.5 else -1.0}; o.w = maxf(o.w, absf(wrapf(b.global_rotation.y - y0, -PI, PI))); o.d = maxf(o.d, (b.global_position - p0).length()); o.l = maxf(o.l, absf(b.st.steer)); return false)
		ok(bk, deg(o.w) < 0.5 and o.d < 0.04 and deg(o.l) > 20.0, "dreht sich %.2f°, wandert %.1f cm, Lenker bis %.0f°" % [deg(o.w), o.d * 100.0, deg(o.l)])

## Huepfen auf der Stelle bringt weder vorwaerts noch herum, auch nicht mit Gas in der Luft
func t_huepf_stelle() -> void:
	for bk: String in ["s51", "eride", "ninja", "r125"]:
		for f: Array in [["nur Leertaste", false, 0.0], ["mit D", false, 1.0], ["mit W in der Luft", true, 0.0]]:
			mount("serie", bk); await place(0, 0); await sim(0.4, func(_t): return false); var p0 := b.global_position; var y0 := b.global_rotation.y
			await sim(4.0, func(t: float): b.drive = {sprung = fmod(t, 0.8) < 0.3, lenk = f[2], gas = 1.0 if f[1] and b._air_t > 0.0 else 0.0}; return false)
			var y := absf(wrapf(b.global_rotation.y - y0, -PI, PI)); ok("%s %s" % [bk, f[0]], (b.global_position - p0).length() < 1.2 and deg(y) < 4.0, "%.2f m weit, %.1f° gedreht in 4 s" % [(b.global_position - p0).length(), deg(y)])

func t_drift() -> void:
	mount("neunz"); await place(0, 0); launch(45 / 3.6); b.drive = {gas = 0.3}; await sim(0.3, func(_t): return false); var o := {s = 0.0, t = 0.0}
	await sim(2.2, func(t): b.drive = {gas = 0.0 if t < 0.35 else 0.9, hand = 1.0, lenk = 0.8}; o.s = maxf(o.s, absf(b.st.slip_side)); o.t += 1.0 / HZ if absf(b.st.slip_side) > 1.6 else 0.0; return b.st.crashed)
	ok("Drift", o.s > 2.0 and o.t > 0.6 and not b.st.crashed, "quer %.1f m/s, %.2f s" % [o.s, o.t])
	b.drive = {gas = 0.3}; await sim(1.8, func(_t): return b.st.crashed); ok("   faengt sich", not b.st.crashed and absf(b.st.lean) < 0.1, "%s" % [events.map(func(e): return e[3])])

func t_bordstein() -> void:
	for v in [10, 20, 30, 45]:
		mount("serie"); await place(100, -28 if v < 30 else -20); launch(v / 3.6); var o := {f = 0.0, y = 0.0, v = 0.0, l = 0.0}
		await sim(12.0, func(_t):
			b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.8, 0, 1)}; o.f = maxf(o.f, b.wf.s); o.y = maxf(o.y, b.global_position.y); o.l = maxf(o.l, absf(b.st.lean)); if b.global_position.z < -42 and o.v == 0.0: o.v = kmh()
			return b.st.crashed or b.global_position.z < -55)
		ok("12 cm mit %d km/h" % v, not b.st.crashed and b.global_position.z < -42 and deg(o.l) < 9, "danach %.0f km/h, Federweg vorn %.0f mm, Rahmen %.2f m hoch, Neigung %.1f°" % [o.v, o.f * 1000, o.y, deg(o.l)])
	mount("serie"); await place(94.0, -20, -0.35); launch(25 / 3.6); await sim(3.0, func(_t): b.drive = {gas = 0.3}; return b.st.crashed); ok("schraeg ueber die Kante", not b.st.crashed, "Neigung %.1f°" % deg(b.st.lean))

## Jedes Moped rollt bei jedem Tempo gleichmaessig ueber den Bordstein: kein harter Schlag, kein Stehenbleiben, kein Sturz (gerade und schraeg)
func t_kante() -> void:
	for m: String in game.catalog.bikes:
		var gut := true; var o := {g = 0.0, rest = 9.0, wo = ""}
		for win: float in [0.0, 0.6]:
			for v: float in [12.0, 20.0, 30.0, 50.0]:
				mount("serie", m); await place(100.0 - tan(win) * 8.0, -30, -win); launch(v / 3.6); var a := {v = [], vm = 99.0}
				await sim(6.0, func(_t):
					b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.8, 0, 1)}; a.v.append(b.st.speed); if a.v.size() > 3: a.v.pop_front()
					var g: float = (a.v[0] - a.v[-1]) * HZ / 2.0 / 9.81; if g > o.g: o.g = g; o.wo = "%.0f km/h" % v
					if b.global_position.z < -36: a.vm = minf(a.vm, kmh())
					return b.st.crashed or b.global_position.z < -43)
				o.rest = minf(o.rest, a.vm / v); if b.st.crashed or b.global_position.z > -41: gut = false
		ok(m, gut and o.g < 3.2 and o.rest > 0.3, "haertester Schlag %.1f g bei %s, langsamstes Stueck %.0f %% vom Tempo" % [o.g, o.wo, o.rest * 100])

func t_buckel() -> void:
	for v in [20, 40]:
		mount("serie"); await place(150, -20); launch(v / 3.6); var o := {f = 0.0, n = 0, c = 0}
		await sim(12.0, func(_t): b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.8 + 0.1, 0, 1)}; o.n += 1; o.c += 1 if b.st.contact_f else 0; o.f = maxf(o.f, b.wf.s); return b.st.crashed or b.global_position.z < -66)
		ok("10 Buckel mit %d km/h" % v, not b.st.crashed and b.global_position.z < -60, "Vorderrad %.0f %% am Boden, Federweg %.0f mm" % [100.0 * o.c / o.n, o.f * 1000])

func t_sprung() -> void:
	for v in [30, 45, 60]:
		mount("neunz"); await place(200, -18); launch(v / 3.6); var o := {air = 0.0, h = 0.0, l = {}}
		b.crash.last_landing = {}
		await sim(5.0, func(_t):
			b.drive = {gas = 0.5 if b.st.contact_r else 0.0}
			if float(b.crash.last_landing.get("air", 0.0)) > float(o.l.get("air", 0.2)): o.l = b.crash.last_landing
			o.air = maxf(o.air, b.st.air_time); o.h = maxf(o.h, b.global_position.y); return b.st.crashed or b.global_position.z < -90)
		var l: Dictionary = o.l; ok("Schanze %d km/h" % v, not b.st.crashed and o.air > 0.3, "Luft %.2f s, Hoehe %.1f m, weit %.1f m, Aufprall %.1f m/s, Note %.2f" % [o.air, o.h, l.get("dist", 0), l.get("vn", 0), l.get("quality", 0)])

## Springen mit der Taste (bike.gd _springen). frei = so hoch (cm) sind beide Raeder ueber dem Boden
func _huepf(halten: float, vorher := 0.6, lenk := 0.0, dauer := 2.2, gas := -1.0) -> Dictionary:
	await physics_frame; await physics_frame; var v: float = b._v.length(); var o := {hoch = 0.0, v = 0.0, h = 0.0, nick = 0.0, neig = 0.0, luft = 0.0, nach = 0.0, lande = -1.0, n = b.spruenge, eng = 0.0, x = [], mu = 0.0, ab = -1.0, fv = 0.0, fh = 0.0, dv = 0.0, gier = b.global_rotation.y}
	await sim(dauer, func(t):
		b.drive = {gas = clampf((v - b._v.length()) * 0.8, 0.0, 1.0) if gas < 0.0 else gas, lenk = lenk, sprung = t > vorher and t < vorher + halten}
		var lf: float = _frei(b.wf); var lh: float = _frei(b.wr); o.v = maxf(o.v, lf); o.h = maxf(o.h, lh); o.hoch = maxf(o.hoch, minf(lf, lh)); o.neig = maxf(o.neig, absf(b.st.lean))
		if b.st.airborne: o.nick = maxf(o.nick, absf(b.st.pitch)); o.luft = maxf(o.luft, b.st.air_time); if o.ab < 0.0: o.ab = t - vorher
		if o.lande < 0.0 and o.luft > 0.15 and b.st.contact_f and b.st.contact_r: o.lande = t
		if o.lande >= 0.0: o.fv = maxf(o.fv, b.wf.s / b.wf.trav); o.fh = maxf(o.fh, b.wr.s / b.wr.trav); if t > o.lande + 0.06: o.nach = maxf(o.nach, minf(lf, lh))
		if args.has("verlauf"): o.x.append("%.2f:%.0f/%.0f n%.1f r%.1f g%.1f vy%.1f f%.0f/%.0f" % [t - vorher, lf * 100, lh * 100, deg(b.st.pitch), deg(b.st.lean), deg(b.global_rotation.y), b._v.y, b.wf.s / b.wf.trav * 100, b.wr.s / b.wr.trav * 100])
		return b.st.crashed)
	o.dv = b._v.length() - v; o.n = b.spruenge - o.n; o.gier = wrapf(b.global_rotation.y - o.gier, -PI, PI)
	if args.has("verlauf"): print("      ", " | ".join(o.x))
	return o
func _frei(wh: Object) -> float:
	var q := PhysicsRayQueryParameters3D.create(b._x + b._B * (wh.hub + wh.ax * wh.s - b.com), b._x + b._B * (wh.hub + wh.ax * wh.s - b.com) + Vector3.DOWN * 3.0, 1); var r := b.get_world_3d().direct_space_state.intersect_ray(q)
	return maxf(0.0, (q.from.y - r.position.y) - wh.R) if not r.is_empty() else 0.0

func t_huepfer() -> void:
	if args.has("verlauf"): mount(args.get("satz", "serie"), args.get("moped", "s51"), float(args.get("hilfe", "0.6"))); await place(0, 0); launch(float(args.get("v", "30")) / 3.6); var z := await _huepf(float(args.get("halten", "0.5")), 0.4, float(args.get("lenk", "0")), float(args.get("dauer", "1.9"))); z.erase("x"); print("       ", z); return
	# 0. Alte gespeicherte Belegungen: Wer die Leertaste nie selbst belegt hat, bekommt Springen. Eigenes bleibt, und das Ganze laeuft genau einmal
	for u: Array in [["nichts belegt", {}, ["key:Space", "joy:1"], []], ["alte Vorgabe gespeichert", {vorderbremse = ["key:Space", "joy:1"]}, ["key:Space", "joy:1"], []], ["Vorderbremse auf V dazu", {vorderbremse = ["key:Space", "key:V"]}, ["key:Space", "joy:1"], ["key:V"]], ["Leertaste ist Hupe", {hupe = ["key:Space"]}, ["key:J", "joy:1"], []]]:
		var e := {keys = (u[1] as Dictionary).duplicate(true)}; var hupe: Variant = e.keys.get("hupe"); Eingabe.umzug(e); var sp: Array = e.keys.get("springen", Eingabe.DEFAULT.springen); var vb: Array = e.keys.get("vorderbremse", Eingabe.DEFAULT.vorderbremse)
		var s1 := str(e); Eingabe.umzug(e); ok("Umzug: " + u[0], sp == u[2] and vb == u[3] and e.keys.get("hupe") == hupe and str(e) == s1, "Springen %s, Vorderbremse %s" % [sp, vb])
	# 1. Hoehe je Moped: kurz angetippt und voll gedrueckt, 30 km/h
	for m: String in game.catalog.bikes:
		mount("serie", m); var kg: float = b.p.masse; await place(0, 0); launch(30 / 3.6); var k := await _huepf(0.05); await place(0, 0); launch(30 / 3.6); var l := await _huepf(0.5)
		var soll := lerpf(0.52, 0.25, clampf((kg - 85.0) / 63.0, 0.0, 1.0))
		ok("%-8s %3.0f kg" % [m, kg], not b.st.crashed and k.n == 1 and l.n == 1 and k.hoch > 0.13 and k.hoch < 0.30 and k.hoch < l.hoch and absf(l.hoch - soll) < 0.07 and deg(l.nick) < 9.0 and absf(l.v - l.h) < 0.10 and l.nach < 0.04, "Tipp %.0f cm, voll %.0f cm (Soll %.0f; vorn %.0f, hinten %.0f), Luft %.2f s, Nicken %.0f°, Federn beim Landen %.0f/%.0f %%, Nachhuepfen %.0f cm, Tempo %+.1f m/s" % [k.hoch * 100, l.hoch * 100, soll * 100, l.v * 100, l.h * 100, l.luft, deg(l.nick), l.fv * 100, l.fh * 100, l.nach * 100, l.dv])
	# 2. Landung bei jedem Tempo, jede Fahrhilfe
	for a: float in [1.0, 0.6, 0.1]:
		for v: int in [0, 20, 45, 65]:
			mount("neunz", "s51", a); await place(0, 0); launch(v / 3.6); events.clear(); var o := await _huepf(0.5); ok("%2d km/h, Hilfe %.1f" % [v, a], not b.st.crashed and o.hoch > 0.40 and o.nach < 0.05 and deg(o.neig) < 6 and absf(o.gier) < 0.05 and events.all(func(e: Array) -> bool: return e[1] == "speed"), "%.0f cm, Neigung %.1f°, Tempo %+.1f m/s, %s %s" % [o.hoch * 100, deg(o.neig), o.dv, b.crash.reason if b.st.crashed else "", events])
	# 3. In der Kurve
	for l: float in [0.35, 1.0]:
		for v: int in [20, 35, 50]:
			for h: float in [0.05, 0.5]: mount("serie"); await place(0, 0); launch(v / 3.6); var o := await _huepf(h, 0.9, l, 2.8); ok("Kurve %.2f, %d km/h, %s" % [l, v, "Tipp" if h < 0.1 else "voll"], not b.st.crashed and o.hoch > 0.08 and o.n == 1, "%.0f cm, Neigung bis %.0f°, danach %.0f°, gedreht %.0f°" % [o.hoch * 100, deg(o.neig), deg(b.st.lean), deg(o.gier)])
	# 4. Tipp vor dem Bordstein (12 cm): beide Raeder kommen drueber, ohne ihn zu beruehren
	for v: int in [15, 25, 40]:
		for m: String in ["s51", "eride"]:
			mount("serie", m); await place(100, -40.0 + b.p.radstand * 0.5 + v / 3.6 * 1.3); launch(v / 3.6); var o := {tipp = false, y = 0.0, stoss = 0.0, l = 0.0}; var v0 := v / 3.6
			await sim(3.0, func(_t):
				var weg: float = (b.global_position.z - b.p.radstand * 0.5 - b.wf.R) + 40.0; var los: bool = weg < v0 * 0.22 + 0.05 and not o.tipp; if weg < 0.0: o.tipp = true
				b.drive = {gas = clampf((v0 - b._v.length()) * 0.8, 0, 1), sprung = los}; if b.wf.stufe or b.wr.stufe: o.stoss += 1.0
				o.l = maxf(o.l, absf(b.st.lean)); return b.st.crashed or b.global_position.z < -46)
			ok("%s springt mit %d km/h auf den Bordstein" % [m, v], not b.st.crashed and b.global_position.z < -42 and b.global_position.y > 0.05 and deg(o.l) < 8, "Kante beruehrt %d Takte, Neigung %.1f°" % [o.stoss, deg(o.l)])
	# 5. Am Hang (12 Grad) hinauf und hinunter
	for r: int in [0, 1]:
		mount("neunz"); await place(450, -47 if r == 0 else -73, 0.0 if r == 0 else PI, 2.0 if r == 0 else 7.5); launch(25 / 3.6); var o := await _huepf(0.5, 0.5, 0.0, 1.9)
		ok("Hang 12 Grad %s" % ("hinauf" if r == 0 else "hinunter"), not b.st.crashed and o.hoch > 0.15 and o.n == 1 and deg(o.neig) < 8, "%.0f cm, Nicken %.0f°, Neigung %.0f°" % [o.hoch * 100, deg(o.nick), deg(o.neig)])
	# 6. Dauerdruecken gibt genau einen Sprung, Dauertippen hoechstens gut einen je Sekunde
	mount("serie"); await place(0, 0); launch(25 / 3.6); var d := await _huepf(9.0, 0.5, 0.0, 5.0); ok("Dauerdruecken: ein Sprung", d.n == 1 and not b.st.crashed, "%d Spruenge in 4,5 s" % d.n)
	var n0: int = b.spruenge; var hy := [0.0]; await sim(6.0, func(t): b.drive = {gas = 0.4, sprung = fmod(t, 0.2) < 0.1}; hy[0] = maxf(hy[0], minf(_frei(b.wf), _frei(b.wr))); return b.st.crashed); ok("Dauertippen: wird nicht hoeher", not b.st.crashed and b.spruenge - n0 <= 8 and hy[0] < 0.36, "%d Spruenge in 6 s, hoechstens %.0f cm" % [b.spruenge - n0, hy[0] * 100])
	# 8. Im Wheelie huepft das Hinterrad ein Stueck, und der Wheelie geht danach weiter
	mount("serie", "eride"); await place(0, 0); launch(20 / 3.6); var w := {h = 0.0, oben = 0.0, n = b.spruenge, luft = 0.0}
	b.drive = {kupplung = 1.0}; await sim(0.1, func(_t): return false); b.drive = {}; await sim(0.1, func(_t): return false)
	await sim(3.2, func(t):
		b.drive = {gas = 1.0 if b.pitch_bal > 0.10 + b._w.dot(b._B.x) * 0.25 else 0.0, sprung = t > 1.6 and t < 1.7}; if t > 1.6: w.h = maxf(w.h, _frei(b.wr)); w.luft = maxf(w.luft, b.st.air_time)
		if t > 2.4 and b.st.pitch > 0.35: w.oben += 1.0 / HZ
		if args.has("verlauf8") and t > 1.5: print("     %.2f nick %.0f° hinten %.0f cm wh %d" % [t, deg(b.st.pitch), _frei(b.wr) * 100, b._wh])
		return b.st.crashed)
	ok("Huepfer im Wheelie", not b.st.crashed and b.spruenge - w.n == 1 and w.h > 0.05 and w.h < 0.22 and w.oben > 0.6, "Hinterrad %.0f cm, %.2f s Luft, danach %.1f s weiter oben" % [w.h * 100, w.luft, w.oben])
	# 9. Mauern: ueber 35 cm kommt sie mit Schwung hinueber, 70 cm bleiben ein Hindernis. Nie haengen bleiben: danach faehrt sie wieder an
	for m: Array in [[0.35, true], [0.70, false]]:
		for v: int in [25, 45]:
			var wand := _box(Vector3(6, m[0], 0.25), Vector3(-100, m[0] * 0.5, -40)); mount("serie"); await place(-100, -20); launch(v / 3.6); var o := {tipp = false}; var v0 := v / 3.6
			await sim(4.0, func(_t): var weg: float = b.global_position.z - b.p.radstand * 0.5 + 40.0; b.drive = {gas = clampf((v0 - b._v.length()) * 0.8, 0, 1), sprung = weg < v0 * 0.62 + 0.3 and weg > v0 * 0.20 + 0.1}; return b.st.crashed or b.global_position.z < -46)
			var druber: bool = b.global_position.z < -40.8; ok("Mauer %.0f cm mit %d km/h" % [m[0] * 100, v], druber == m[1] and (not m[1] or not b.st.crashed), "bei z %.1f, %s" % [b.global_position.z, "Sturz: " + str(b.crash.reason) if b.st.crashed else "faehrt"]); wand.queue_free(); await physics_frame
	# 7. Rampe: etwas mehr Hoehe, kein Flug ins All
	var hh := []
	for s: int in [0, 1]:
		mount("neunz"); await place(200, -18); launch(45 / 3.6); var o := {h = 0.0, los = 0}
		await sim(5.0, func(_t): b.drive = {gas = 0.5 if b.st.contact_r else 0.0, sprung = s == 1 and b.global_position.z < -39.0 and b.global_position.z > -44.6}; o.h = maxf(o.h, b.global_position.y); return b.st.crashed or b.global_position.z < -90); hh.append(o.h)
		ok("Schanze 45 km/h %s" % ("mit Sprung" if s else "ohne"), not b.st.crashed, "%.2f m hoch" % o.h)
	ok("Mit Sprung etwas hoeher", hh[1] > hh[0] + 0.10 and hh[1] < hh[0] + 0.95, "%.2f statt %.2f m" % [hh[1], hh[0]])

func t_backflip() -> void:
	for w in [1.0, -1.0]:
		mount("neunz"); await place(250, -12); events.clear(); launch(58 / 3.6); var o := {air = 0.0, rot = 0.0, lt = 9.0}
		await sim(5.0, func(_t):
			var up: bool = b.st.airborne; if up: o.rot += b._w.dot(b._B.x) / HZ; o.lt = b._land_t; o.air = maxf(o.air, b.st.air_time)
			b.drive = {gas = 0.6 if not up else 0.0, hinten = w if up and absf(o.rot) < 4.4 else 0.0}; return b.st.crashed or (o.air > 0.4 and b.st.contact_r and b.st.contact_f and b.st.air_time == 0.0))
		await sim(1.0, func(_t): return b.st.crashed)
		ok("Backflip" if w > 0 else "Frontflip", not b.st.crashed and absf(o.rot) > 5.0, "gedreht %.0f°, Luft %.2f s, Grund %s, Landung %s, %s" % [deg(o.rot), o.air, b.crash.reason, b.crash.last_landing, events.map(func(e): return [e[3], e[2]])])

## Lenktaste in der Luft gehalten oder nur dort gedrueckt: sie dreht ruhig, faengt sich vor dem Boden und faehrt weiter (Fund vom 27.12.: jedes Mal Sturz mit 53 Grad)
func t_whip_taste() -> void:
	for id: String in ["s51", "schwalbe", "eride", "beta", "jet", "ninja", "r125"]:
		var aus := []; var gut := true; var schnell := 0.0
		for v: int in [25, 35, 50]:
			for weiter: bool in [false, true]:
				mount("serie", id); await place(200, -32); launch(v / 3.6); var o := {war = false, ende = 0.0, dreh = 0.0, lan = 0.0}
				await sim(5.0, func(t: float):
					var luft: bool = not b.st.contact_f and not b.st.contact_r
					if luft and t > 0.05: o.war = true
					if luft and o.ende == 0.0: o.dreh = maxf(o.dreh, absf(b._w.y))
					if o.war and not luft and o.ende == 0.0: o.ende = t; o.lan = b.st.lean
					b.drive = {gas = 0.5 if not o.war else 0.0, lenk = 1.0 if o.war and (o.ende == 0.0 or weiter and t < o.ende + 0.5) else 0.0}; return b.st.crashed or o.ende > 0.0 and t > o.ende + 2.0)
				gut = gut and not b.st.crashed and absf(o.lan) < deg_to_rad(20); schnell = maxf(schnell, o.dreh); aus.append("%d:%.0f" % [v, deg(o.lan)])
		ok("%s Rampe mit Lenktaste: ruhig und landbar" % id, gut and deg(schnell) < 60, "Lage beim Aufsetzen %s Grad, dreht hoechstens %.0f Grad/s" % [" ".join(aus), deg(schnell)])

func t_whip() -> void:
	mount("neunz"); await place(250, -12); events.clear(); launch(58 / 3.6); var o := {l = 0.0, y = 0.0}
	await sim(5.0, func(_t):
		b.drive = {gas = 0.5 if b.st.contact_r else 0.0, lenk = 1.0 if b.st.airborne and b.st.air_time < 0.5 else 0.0}; if b.st.airborne: o.l = maxf(o.l, b.st.lean); o.y = maxf(o.y, absf(b.global_rotation.y))
		return b.st.crashed or b.global_position.z < -110)
	# Bis 0.2.2 verlangt: ueber 25 Grad schraeg. Der Auftraggeber will in der Luft keine schnelle Drehung: der Whip ist jetzt ruhiger, dafuer immer landbar (unten)
	ok("Whip", not b.st.crashed and deg(o.l) > 15, "Neigung %.0f°, quer %.0f°, %s %s %s" % [deg(o.l), deg(o.y), b.crash.reason, b.crash.last_landing, events.map(func(e): return e[3])])

func t_gelaende() -> void:
	for k in [["serie", []], ["neunz", ["rei_cross", "gab_usd", "dae_offroad"]]]:
		mount(k[0]); var c: Dictionary = b.cfg; for id in k[1]: c.parts[game.part(id).slot] = id
		b.setup(c); await place(370, -4, 0.0, 0.3); var o := {v = 0.0, l = 0.0}
		await sim(14.0, func(t): b.drive = {gas = 0.8, lenk = sin(t * 0.9) * 0.3}; o.v = maxf(o.v, kmh()); return b.st.crashed or b.global_position.z < -235)
		ok("Wiese %s" % k[0], not b.st.crashed and o.v > 25, "max %.0f km/h, Untergrund %s" % [o.v, b.st.surface_r])

func t_nass() -> void:
	mount("serie"); await place(0, 0); game.state.weather = "regen"; await sim(12.0, func(_t): return false); launch(50 / 3.6); var o := {l = 0.0}
	await sim(3.0, func(_t): b.drive = {gas = 0.4, lenk = 1.0}; o.l = maxf(o.l, b.st.lean); return b.st.crashed); ok("Regen: weniger Schraeglage, kein Sturz", not b.st.crashed and deg(o.l) < 46, "%.0f°, Naesse %.2f, Haftung %.2f" % [deg(o.l), b.wet, b.wr.mu])
	b.drive = {}; b.drive = {gas = 0.3}; await sim(1.0, func(_t): return false); launch(4); var z := b.global_position; var v0: float = b._v.length(); b.drive = {bremse = 1.0}; await sim(6.0, func(_t): return b._v.length() < 0.4)
	print("   Bremsweg nass aus %.0f km/h: %.1f m" % [v0 * 3.6, z.distance_to(b.global_position)]); game.state.weather = "klar"; b.wet = 0.0
	mount("ende"); await place(0, 0); b.wet = 1.0; var mu: float = 0.0; await sim(0.3, func(_t): return false); mu = b.wr.mu; ok("Slick im Regen schlecht", mu < 0.75, "Haftung %.2f" % mu); b.wet = 0.0

func t_wand() -> void:
	for v in [10, 40]:
		mount("serie"); await place(300, -35); launch(v / 3.6); b.drive = {gas = 0.2}; events.clear(); b.crash.last_impact = 0.0
		await sim(5.0, func(_t): return b.st.crashed); var z := b.global_position.z
		if v == 10: ok("Wand mit 10 km/h: kein Sturz", not b.st.crashed and z > -59.5, "Schlag %.1f m/s" % b.crash.last_impact)
		else: ok("Wand mit 40 km/h: Sturz", b.st.crashed and z > -59.6, "Schlag %.1f m/s, %s" % [b.crash.last_impact, events]); await sim(3.5, func(_t): return not b.st.crashed)
	mount("serie"); await place(300, -52); launch(22 / 3.6); var tief := [0.0]; await sim(2.0, func(_t): b.drive = {gas = 0.2}; tief[0] = minf(tief[0], b.st.pitch); return b.st.crashed)
	ok("Wand mit 22 km/h: Heck kommt nur kurz hoch, kein Sturz", not b.st.crashed and deg(tief[0]) > -40, "%.0f°" % deg(tief[0]))
	_box(Vector3(120, 6, 1), Vector3(560, 3, -20.5)); var frei := 0; var faelle := []                 # an einer langen Hauswand entlangstreifen, dann weglenken
	for v in [20, 35, 50]:
		for win in [6, 15, 30]:
			mount("serie"); await place(520, -19.4 + v / 3.6 * 1.2 * sin(deg_to_rad(win)), -(PI * 0.5 - deg_to_rad(win))); launch(v / 3.6); var w := {t = -1.0, z = -99.0}
			await sim(4.0, func(t):
				if w.t < 0.0 and b.crash._touch > 0.0 or w.t < 0.0 and b._wand_t < 0.1: w.t = t
				b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.8, 0, 1), lenk = 1.0 if w.t >= 0.0 and t - w.t > 0.3 and t - w.t < 1.1 else 0.0}; w.z = maxf(w.z, b.global_position.z) if w.t >= 0.0 and t - w.t > 0.3 else w.z
				return b.st.crashed)
			if (b.st.crashed or w.z < -18.9) and v * sin(deg_to_rad(win)) < 23.0: faelle.append("%d km/h %d°" % [v, win])
			else: frei += 1
			if b.st.crashed: b.crash.recover(b)
	ok("an der Hauswand entlang und wieder weg", faelle.is_empty(), "%d von 9 %s" % [frei, faelle])
	mount("serie"); await place(293.5, -40, -1.05); launch(35 / 3.6); await sim(3.0, func(_t): b.drive = {gas = 0.3}; return b.st.crashed); print("   Streifschuss 30°: gestuerzt=%s %s" % [b.st.crashed, b.crash.reason])

func t_sturz() -> void:
	mount("serie", "s51", 0.0); await place(0, 0); launch(45 / 3.6); b.drive = {gas = 0.3}; await sim(0.4, func(_t): return false); events.clear()
	await sim(3.0, func(_t): b.drive = {vorn = 1.0, bremse = 1.0, lenk = 1.0}; return b.st.crashed)
	print("   ohne Fahrhilfe, voll in Schraeglage gebremst: gestuerzt=%s Grund=%s" % [b.st.crashed, b.crash.reason])
	mount("serie"); await place(0, 0); launch(45 / 3.6); await sim(0.3, func(_t): return false); b.crash.fall(b, 6.0, "test"); var y := [9.0, 0.0]
	await sim(2.4, func(_t): y[0] = minf(y[0], b.global_position.y); y[1] = maxf(y[1], b.global_position.y); return false)
	ok("Moped rutscht aus, faellt nicht durch", y[0] > -0.35 and y[1] < 3.0 and absf(b.st.lean) > 0.0, "y %.2f..%.2f, liegt %.0f°" % [y[0], y[1], rad_to_deg(b.global_basis.y.angle_to(Vector3.UP))])
	await sim(1.5, func(_t): return not b.st.crashed); ok("wieder aufgestellt", not b.st.crashed and b.global_basis.y.y > 0.95, "")

func t_verkehr() -> void:
	var car := AnimatableBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(1.8, 1.4, 4.2); c.shape = x; car.add_child(c); car.collision_layer = 8; car.sync_to_physics = false; world.add_child(car)
	mount("siebz"); await place(20, 0); car.position = Vector3(18.0, 0.75, -60); events.clear(); launch(50 / 3.6)
	await sim(4.0, func(_t): car.position.z += 10.0 / HZ; car.set_meta("velocity", Vector3(0, 0, 10)); b.drive = {gas = 0.4}; return b.st.crashed)
	ok("Beinahe-Unfall erkannt", events.any(func(e): return e[1] == "nearmiss"), "%s" % [events.map(func(e): return e[3])])
	await place(20, 0); car.position = Vector3(20.0, 0.75, -40); events.clear(); launch(40 / 3.6); await sim(4.0, func(_t): b.drive = {gas = 0.4}; return b.st.crashed)
	ok("Frontal ins Auto: Sturz", b.st.crashed, "%s bei %.1f m/s" % [b.crash.reason, b.crash.last_impact]); await sim(3.5, func(_t): return not b.st.crashed); car.queue_free()
	var kiste := RigidBody3D.new(); c = CollisionShape3D.new(); x = BoxShape3D.new(); x.size = Vector3(0.4, 0.4, 0.4); c.shape = x; kiste.add_child(c); kiste.mass = 6.0; kiste.collision_layer = 4; kiste.position = Vector3(20, 0.21, -7); world.add_child(kiste)
	await place(20, 0); launch(35 / 3.6); await sim(4.0, func(_t): b.drive = {gas = 0.4}; return b.st.crashed or b.global_position.z < -45); ok("Kiste fliegt weg", kiste.position.distance_to(Vector3(20, 0.21, -7)) > 0.8 and not b.st.crashed, "%.1f m, Moped bei z %.0f, %s" % [kiste.position.distance_to(Vector3(20, 0.21, -7)), b.global_position.z, [b.st.crashed, b.crash.reason, b.crash.last_impact, b._v, b.crash._vr]]); kiste.queue_free()

func t_hang() -> void:
	mount("serie"); await place(450, -52, 0.0, 3.2); await sim(1.0, func(_t): return false); var a := b.global_position; await sim(3.0, func(_t): return false)
	ok("haelt am Hang", a.distance_to(b.global_position) < 0.08 and not b.st.crashed, "%.3f m, Steigung %.0f°" % [a.distance_to(b.global_position), deg(asin((-b.global_basis.z).y))])
	b.drive = {gas = 1.0}; await sim(4.0, func(_t): return b.global_position.z < -76); ok("faehrt am Berg an (21 %)", (b.global_position - a).length() > 3.0 and not b.st.crashed, "%.1f m in 4 s, %.0f km/h" % [(b.global_position - a).length(), kmh()])

func t_schwalbe() -> void:
	mount("serie", "schwalbe"); await place(0, 3900); var o := {v = 0.0, l = 0.0}; b.drive = {gas = 1.0}; await sim(60.0, func(_t): o.v = maxf(o.v, kmh()); return false)
	ok("Schwalbe Vmax", o.v > 54 and o.v < 66, "%.0f km/h" % o.v); launch(0); await sim(3.0, func(_t): b.drive = {gas = 0.5, lenk = -1.0}; o.l = minf(o.l, b.st.lean); return b.st.crashed); ok("Schwalbe Kurve", not b.st.crashed and deg(o.l) < -34, "%.0f°" % deg(o.l))

func t_zufall() -> void:
	var mins := float(args.get("minuten", "4")); var rng := RandomNumberGenerator.new(); rng.seed = 7; var o := {bad = 0, crash = 0, was = false, low = 0.0, high = 0.0, vm = 0.0, us = 0}
	var keys := SETS.keys(); var spots := [[0, 0], [100, -20], [150, -20], [200, -15], [250, -10], [300, -35], [370, -10], [450, -30]]
	for seg in int(mins * 6.0):
		mount(keys[seg % keys.size()], "schwalbe" if seg % 4 == 3 else "s51", rng.randf())
		var s: Array = spots[seg % spots.size()]; await place(s[0], s[1], rng.randf_range(-0.3, 0.3), 7.0 if s[0] == 450 else 0.3); var d := {next = 0.0}; var tick := Time.get_ticks_usec()
		await sim(10.0, func(t):
			if t >= d.next: d.next = t + rng.randf_range(0.1, 1.2); b.drive = {gas = rng.randf() if rng.randf() > 0.4 else 1.0, bremse = rng.randf() if rng.randf() > 0.75 else 0.0, vorn = 1.0 if rng.randf() > 0.85 else 0.0, lenk = rng.randf_range(-1, 1) if rng.randf() > 0.3 else 0.0, hinten = float(rng.randi_range(-1, 1)), kupplung = 1.0 if rng.randf() > 0.9 else 0.0, hand = 1.0 if rng.randf() > 0.85 else 0.0, nitro = rng.randf() > 0.7}
			var p := b.global_position; if not p.is_finite() or p.y < -1.0 or b._v.length() > 140.0 or p.y > 60.0: o.bad += 1
			if b.st.crashed and not o.was: o.crash += 1
			o.was = b.st.crashed; o.low = minf(o.low, p.y); o.high = maxf(o.high, p.y); o.vm = maxf(o.vm, kmh()); return false)
		o.us += Time.get_ticks_usec() - tick
	ok("%.0f min Zufall ohne Explosion" % mins, o.bad == 0, "Stuerze %d, y %.2f..%.1f, max %.0f km/h, %.0f µs je Takt gesamt" % [o.crash, o.low, o.high, o.vm, o.us / (int(mins * 6.0) * 10.0 * HZ)])

func t_spur() -> void:                                                                             ## Zeitverlauf zum Nachsehen: --only=spur --was=stand
	mount(str(args.get("teile", "serie"))); await place(0, 0); var w := str(args.get("was", "stand")); var i := [0]
	if args.has("v"): launch(float(args.v) / 3.6)
	await sim(float(args.get("dauer", "3")), func(t):
		match w:
			"gas": b.drive = {gas = 1.0}
			"lenk": b.drive = {gas = 0.4, lenk = 1.0 if t > 0.5 else 0.0}
			"kurve": b.drive = {gas = clampf((float(args.v) / 3.6 - b._v.length()) * 0.9 + 0.35, 0, 1), lenk = 1.0}
			"wheelie": b.drive = {gas = 1.0, kupplung = 1.0, hinten = -1.0} if t < 0.7 else {gas = 1.0, hinten = 1.0}
		i[0] += 1
		if i[0] % int(args.get("n", "12")) == 1: print("%5.2f v%6.2f lean%6.1f pitch%6.1f steer%6.1f rpm%6d g%d cl%.2f Nv%5d Nh%5d Fx%6d Fy%5d/%5d slip%5.2f quer%5.2f sf%3d sr%3d y%6.3f yaw%5.2f bal%5.1f gas%.2f p(%.2f %.2f)" % [t, b.st.speed, deg(b.st.lean), deg(b.st.pitch), deg(b.st.steer), b.st.rpm, b.st.gear, b.st.clutch, b.wf.N, b.wr.N, b.wr.Fx, b.wf.Fy, b.wr.Fy, b.wr.slip, b.wr.vs, b.wf.s * 1000, b.wr.s * 1000, b.global_position.y, -b._w.y, deg(b.pitch_bal), b.motor.throttle, b.global_position.x, b.global_position.z])
		return b.st.crashed)

## Laufende Anzeige (kunst.gd): Art, Meter, Sekunden, Rekord
func t_kunst() -> void:
	var o := {}; var s: Dictionary = game.state.stats; s.erase("burnout_s"); s.erase("sprung_m"); s.wheelie_m = 0.0
	var merk := func() -> void:
		if b.st.kunst != "": o[b.st.kunst] = [b.st.kunst_m, b.st.kunst_s, b.st.kunst_rekord]
	mount("neunz"); await place(0, 0); await sim(7.0, func(_t): b.drive = {gas = 1.0, bremse = 1.0}; merk.call(); return false); b.drive = {}; await sim(1.0, func(_t): return false)
	ok("Burnout", o.has("burnout") and o.burnout[1] > 5.0 and o.burnout[1] < 7.2 and o.burnout[2] and float(s.get("burnout_s", 0.0)) > 5.0 and b.st.kunst == "", "%s, gemerkt %.1f s" % [o.get("burnout"), float(s.get("burnout_s", 0.0))])
	mount("neunz"); await place(0, 3000); launch(6.0); await sim(4.0, func(t: float): b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.5 else 0.0}; merk.call(); return b.st.crashed or b.st.kunst == "wheelie" and b.st.kunst_m > 8.0)
	ok("Wheelie", o.has("wheelie") and o.wheelie[0] > 7.0 and o.wheelie[0] < 10.0 and not o.wheelie[2], "%s" % [o.get("wheelie")])
	mount("serie"); await place(0, 0); await sim(3.0, func(t: float): b.drive = {sprung = fmod(t, 1.0) < 0.3}; merk.call(); return false); ok("eigener Huepfer ist kein Sprung", not o.has("sprung"), "%s" % [o.get("sprung")])
	mount("serie"); await place(0, 0); b.drive = {}; var still := [true]; await sim(2.0, func(_t): still[0] = still[0] and b.st.kunst == ""; return false); ok("im Stand nichts", still[0])
