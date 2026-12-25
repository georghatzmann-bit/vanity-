extends "res://dev/test_physik.gd"
## Werkzeug fuer Wheelies (ohne Bild): Verlaeufe als Zahlenreihe und ein nachgemachter Mensch, der mit W und S balanciert. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/pruef_wheelie.gd -- --only=verlauf [--moped=s51] [--bau=serie|rit|...] [--dann=halten|los|mensch|tippen] [--v=12] [--hilfe=0.6] [--tau=200]
##   --only=tabelle   jedes Moped mit Serie, 1, 2, 3 Teilen und vollem Umbau · --only=mensch   Balancierer 200 ms und 60 ms · --only=tempo   0-50, 0-80, Spitze
const Motor := preload("res://scripts/bike/engine.gd")
const NORMAL := 0.6

## So baut ein Spieler sein Moped Teil fuer Teil um: [Name, Teile]. "voll" = alles, was das Moped hergibt
const LEITER := {
	simson = [["serie", []], ["1: Ritzel 13", ["rit_13"]], ["2: + Auspuff", ["rit_13", "aus_sport"]], ["3: + Vergaser", ["rit_13", "aus_sport", "ver_19"]], ["70er + Reso", ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape"]], ["voll", ["zyl_125", "ver_28", "luf_race", "aus_doppel", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_16", "ket_race", "krm_ti40"]]],
	klein = [["serie", []], ["1: Ritzel 13", ["rit_13"]], ["2: + Auspuff", ["rit_13", "aus_sport"]], ["3: + Vergaser", ["rit_13", "aus_sport", "ver_19"]], ["70er + Reso", ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape"]], ["voll", ["zyl_90", "ver_28", "luf_race", "aus_titan", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_16", "ket_race", "krm_36"]]],
	star = [["serie", []], ["1: Ritzel 13", ["rit_13"]], ["2: + Auspuff", ["rit_13", "aus_sport"]], ["3: + Vergaser", ["rit_13", "aus_sport", "ver_19"]], ["70er + Reso", ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape"]], ["voll", ["zyl_70r", "ver_28", "luf_race", "aus_titan", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_16", "ket_race", "krm_36"]]],
	sr50 = [["serie", []], ["1: Ritzel 15", ["rit_r15"]], ["2: + Auspuff", ["rit_r15", "aus_sport"]], ["3: + Vergaser", ["rit_r15", "aus_sport", "ver_19"]], ["70er + Reso", ["rit_r16", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape"]], ["voll", ["zyl_125", "ver_28", "luf_race", "aus_doppel", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_r19", "ket_race", "krm_ti40"]]],
	beta = [["serie", []], ["1: Drossel raus", ["bt_dro_offen"]], ["2: + Auspuff", ["bt_dro_offen", "bt_aus_renn"]], ["3: + Vergaser", ["bt_dro_offen", "bt_aus_renn", "bt_ver_19"]], ["70er", ["bt_dro_offen", "bt_aus_renn", "bt_ver_21", "bt_zyl_70", "bt_kup_verst"]], ["voll", ["bt_dro_offen", "bt_aus_88", "bt_ver_28", "bt_zyl_88", "bt_kup_verst", "bt_zue_offen", "bt_luf_sport", "bt_mem_carbon"]]],
	eride = [["serie", []], ["1: Akku", ["x_akku"]], ["2: + Controller", ["x_akku", "x_ctrl"]], ["3: + Motor", ["x_akku", "x_ctrl", "x_motor"]], ["voll", ["x_akku", "x_ctrl", "x_motor", "x_kranz"]], ["nur Controller", ["x_ctrl"]], ["nur Motor", ["x_motor"]]],
}
## Teile, die es im Laden noch nicht gibt (Werte aus dem Teileplan), damit man die Stufen der E Ride schon messen kann
const NEU := {x_akku = {slot = "akku", mods = {kw_akku = 42, akku_wh = 3672}}, x_ctrl = {slot = "controller", mods = {kw_ctrl = 50, nm = 95}}, x_motor = {slot = "motor", mods = {kw_motor = 46, nm = 118, kwd_motor = 16, masse_p = 1.5, n_zuend_p = 250}}, x_kranz = {slot = "kettenrad", mods = {kranz = 62}}}
static func leiter(bk: String) -> Array: return LEITER[{sr50 = "sr50", s50 = "klein", star = "star", habicht = "klein", beta = "beta", eride = "eride"}.get(bk, "simson")]

func liste() -> Array: return ["verlauf"]
func bau(bk: String, teile: Array, hilfe := NORMAL, stufe := "race") -> void:
	game.state.current = bk; mount("serie", bk, hilfe); var c: Dictionary = game.stock_config(bk); c.akku = 1.0; c.fahrstufe = stufe
	Motor.part(""); for id: String in NEU: Motor._index[id] = {id = id, name = id, price = 0, slot = NEU[id].slot, mods = NEU[id].mods}
	if bk == "eride": for id: String in NEU: if game.part(id).is_empty(): game.catalog.parts.append({id = id, name = id, price = 0, slot = NEU[id].slot, mods = NEU[id].mods}); if not NEU[id].slot in game.catalog.slots: game.catalog.slots.append(NEU[id].slot)
	for id: String in teile:
		if NEU.has(id): c.parts[NEU[id].slot] = id; continue
		var t: Dictionary = game.part(id); if t.is_empty() or not c.parts.has(t.slot) or t.has("fits") and not bk in t.fits: continue
		c.parts[t.slot] = id
	game.state.bikes[bk] = c; b.setup(c); b.assist = hilfe; b.motor.hilfe = hilfe > 0.15; b.motor.auto = true; await place(0, 3000)

## Nachgemachter Mensch: sieht den Winkel mit Verzug tau (s) und ein bisschen ungenau. Zu tief: W, zu hoch: loslassen, viel zu hoch: S antippen
class Mensch:
	var tau := 0.2; var ziel := -3.0; var r := RandomNumberGenerator.new(); var hist := PackedFloat32Array(); var w := true; var tn := 0.0; var fehl := 0.0; var s_bis := -9.0; var s_ab := -9.0; var s_dauer := 0.12
	func _init(tau_ := 0.2, samen := 1) -> void: tau = tau_; r.seed = samen; ziel += r.randf_range(-1.0, 1.0)
	## x = Grad ueber dem Kipppunkt (minus = darunter)
	func tasten(t: float, x: float, hz: float) -> Dictionary:
		hist.append(x)
		if t >= tn:
			tn = t + 0.05; var k := clampi(roundi((tau + r.randfn(0.0, tau * 0.15)) * hz), 0, hist.size() - 1); fehl = 0.8 * fehl + 0.6 * r.randfn(0.0, 10.0 * tau); var p := hist[hist.size() - 1 - k] + fehl
			if p < ziel - 1.0: w = true
			elif p > ziel + 1.0: w = false
			if p > ziel + 6.0 and t > s_ab: s_bis = t + s_dauer; s_ab = t + s_dauer + 0.15
		var s := t < s_bis; return {gas = 1.0 if w and not s else 0.0, bremse = 1.0 if s else 0.0}

## Ein Wheelie. o: v0 km/h · art "kupplung|modus|gas" · halten s Kupplung · dann "halten|los|tippen|s|mensch" · tau · samen · dauer · zeig = Verlauf drucken · lenk
func lauf(o: Dictionary) -> Dictionary:
	var v0: float = o.get("v0", 12.0); var art: String = o.get("art", "modus" if b.strom else "kupplung"); var h: float = o.get("halten", 0.6) if art == "kupplung" else 0.12 if art == "modus" else 0.0; var dann: String = o.get("dann", "halten"); var dauer: float = o.get("dauer", 6.0); var zeig: bool = o.get("zeig", false)
	b.drive = {gas = 0.0}
	if v0 > 0.0: launch(v0 / 3.6); b.drive = {gas = 0.25}; await sim(0.2, func(_t): return false)
	var m := Mensch.new(float(o.get("tau", 0.2)), int(o.get("samen", 1))); var r := {max = 0.0, oben = 0.0, block = 0.0, lang = 0.0, weit = 0.0, w = 0.0, sturz = false, t = 0.0, v = 0.0, gang = 1, hoch_t = 9.0, grund = "", kipp = 9.0, nach = -1.0}; var i := [0, false]
	if zeig: print("     t     Winkel  Rate  bis Kipp  km/h  Taste      Gang  U/min  Zug N  Gier")
	r.t = await sim(h + dauer, func(t: float):
		var n := t - h; var p := deg(b.st.pitch); var x := -deg(b.pitch_bal) if b._front_t > 0.05 else -30.0; var d := {gas = 1.0, kupplung = 1.0 if n < 0.0 else 0.0}
		if n < 0.0 and art == "modus": d.gas = 0.0
		if n > 0.0:
			var oben: bool = b._front_t > 0.08
			match dann:
				"los": if n > 0.5: d.gas = 0.0
				"s": if n > float(o.get("ab", 1.0)): d.gas = 0.0; d.bremse = 1.0
				"tippen": d.gas = 1.0 if fmod(n, 0.5) < 0.25 else 0.0
				"mensch":
					if oben: i[1] = true
					if i[1]: var k: Dictionary = m.tasten(n, x, HZ); d.gas = k.gas; d.bremse = k.bremse
		d.lenk = o.get("lenk", 0.0) if n > float(o.get("lenk_ab", -9.0)) else 0.0; if n > 0.8 and o.has("schlange"): d.lenk = signf(sin(n * float(o.schlange)))
		b.drive = d; r.max = maxf(r.max, p); r.gang = maxi(r.gang, b.st.gear); r.kipp = minf(r.kipp, deg(b.pitch_bal))
		if b.st.wheelie: r.oben += 1.0 / HZ; r.block += 1.0 / HZ; r.w += b._v.length() / HZ; r.lang = maxf(r.lang, r.block); r.weit = maxf(r.weit, r.w)
		else: r.block = 0.0; r.w = 0.0
		if r.block > 0.0: r.hoch_t = minf(r.hoch_t, n)
		if zeig and i[0] % maxi(1, roundi(HZ * 0.05)) == 0: print("  %5.2f  %6.1f  %6.1f  %6.1f  %6.1f   %s%s%s%s  %d  %6d  %5d  %5.1f" % [n, p, deg(b._w.dot(b._B.x)), deg(b.pitch_bal), kmh(), "W" if d.gas > 0.5 else ".", "S" if d.get("bremse", 0.0) > 0.5 else ".", "K" if d.kupplung > 0.5 else ".", "<" if d.lenk < 0 else (">" if d.lenk > 0 else " "), b.st.gear, b.st.rpm, b.wr.Fx, deg(-b._w.y)])
		i[0] += 1; if b.st.crashed: r.sturz = true; r.nach = n; r.grund = b.crash.reason; return true
		return dann == "mensch" and i[1] and not b.st.wheelie and b._front_t <= 0.0 and n > 0.8)
	r.v = kmh(); return r
func kurz_(r: Dictionary) -> String: return "max %.0f°, laengstens %.1f s, %.0f m, Gang %d, %.0f km/h%s" % [r.max, r.lang, r.weit, r.gang, r.v, ", STURZ (%s) nach %.1f s" % [r.grund, r.nach] if r.sturz else ""]

func t_verlauf() -> void:
	var bk: String = args.get("moped", "s51"); var teile := []; var n: String = args.get("bau", "serie")
	for l: Array in leiter(bk): if str(l[0]).begins_with(n): teile = l[1]
	if args.has("teile"): teile = Array(str(args.teile).split(","))
	await bau(bk, teile, float(args.get("hilfe", "0.6")), args.get("stufe", "race")); print("   ", bk, " ", n, " ", args.get("dann", "halten"), "  hebt %.2f" % b.kraft, " Gaenge ", Array(b.motor.gears).slice(1).map(func(g): return snappedf(Motor.hebt(b.p, b.motor.nm_peak, g, b.M, b.com0.y, b.com0.z), .01)))
	var o := {zeig = true, dann = args.get("dann", "halten"), v0 = float(args.get("v", "12")), halten = float(args.get("halten", "0.6")), dauer = float(args.get("dauer", "5")), tau = float(args.get("tau", "200")) * 0.001, samen = int(args.get("samen", "1"))}
	if args.has("art"): o.art = args.art
	if args.has("schlange"): o.schlange = float(args.schlange)
	if args.has("ab"): o.ab = float(args.ab)
	print("   ", kurz_(await lauf(o)))

## Was bringt welcher Umbau? Je Zeile: nur Gas · Kupplung (E Ride: Modus) und W halten · der nachgemachte Mensch
func t_tabelle() -> void:
	print("   Moped     Umbau            PS    hebt 1./2./3. Gang  | nur Gas        | Kupplung, W halten           | Mensch 200 ms")
	for bk: String in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes):
		for l: Array in leiter(bk):
			if args.has("bau") and not str(l[0]).begins_with(args.bau): continue
			await bau(bk, l[1]); var g: Array = Array(b.motor.gears).slice(1).map(func(x): return Motor.hebt(b.p, b.motor.nm_peak, x, b.M, b.com0.y, b.com0.z)); var ps: float = b.motor.ps_peak
			var gas := {a = 0.0, t = 0.0, s = 0}; for v in [0.0, 12.0]: await bau(bk, l[1]); var r := await lauf({art = "gas", v0 = v, dauer = 5.0}); gas.a = maxf(gas.a, r.max); gas.t = maxf(gas.t, r.lang); gas.s += int(r.sturz)
			var k := {a = 0.0, t = 0.0, s = 0, n = 0.0, z = []}; for v in [6.0, 12.0, 18.0]:
				await bau(bk, l[1]); var r := await lauf({v0 = v, dauer = 6.0}); k.a = maxf(k.a, r.max); k.t = maxf(k.t, r.lang); k.s += int(r.sturz); k.z.append(("%.1f" % r.lang) + ("x" if r.sturz else ""))
			var me := {z = [], g = 1, w = 0.0}; for v in [8.0, 12.0, 16.0]: await bau(bk, l[1]); var r := await lauf({v0 = v, dann = "mensch", dauer = 25.0, samen = int(v)}); me.z.append(("%.1f" % r.lang) + ("x" if r.sturz else "")); me.g = maxi(me.g, r.gang); me.w = maxf(me.w, r.weit)
			print("   %-9s %-15s %5.1f  %.2f %.2f %.2f | %2.0f° %.1f s %s | %2.0f°  %s | %s s, %d m, Gang %d" % [bk, l[0], ps, g[0], g[1] if g.size() > 1 else 0.0, g[2] if g.size() > 2 else 0.0, gas.a, gas.t, "x%d" % gas.s if gas.s else "  ", k.a, " ".join(k.z), " ".join(me.z), me.w, me.g])

func t_mensch() -> void:
	for x: Array in [["s51", "70er"], ["s51", "voll"], ["beta", "voll"], ["eride", "serie"]]:
		if args.has("moped") and x[0] != args.moped: continue
		if args.has("bau") and x[1] != args.bau: continue
		var teile := []; for l: Array in leiter(x[0]): if str(l[0]).begins_with(x[1]): teile = l[1]
		for tau: float in [0.2, 0.06]:
			var z := []; var s := 0; var sum := 0.0; var n := int(args.get("n", "8")) if tau > 0.1 else 3
			for i in n: await bau(x[0], teile, float(args.get("hilfe", "0.6"))); var r := await lauf({v0 = 12.0 + i % 3 * 4.0, dann = "mensch", tau = tau, samen = i + 1, dauer = 45.0}); z.append(("%.1f" % r.lang) + ("x" if r.sturz else "")); s += int(r.sturz); sum += r.lang
			print("   %s %s, %d ms: im Mittel %.1f s, nach hinten %d/%d   [%s]" % [x[0], x[1], roundi(tau * 1000.0), sum / n, s, n, " ".join(z)])

func t_tempo() -> void:
	for x: Array in [["s51", []], ["schwalbe", []], ["beta", []], ["eride", []]]:
		if args.has("moped") and x[0] != args.moped: continue
		for st: String in (["race", "sport", "eco"] if x[0] == "eride" else ["-"]):
			await bau(x[0], x[1], NORMAL, st); var z := {a = 0.0, b = 0.0, v = 0.0, p = 0.0, bis = 0.0}; b.drive = {gas = 1.0}
			await sim(40.0, func(t: float):
				var v := kmh(); if v > 50.0 and z.a == 0.0: z.a = t
				if v > 80.0 and z.b == 0.0: z.b = t
				if b.st.wheelie: z.bis = v; z.p = maxf(z.p, deg(b.st.pitch))
				z.v = maxf(z.v, v); return b.st.crashed)
			print("   %s %s %s: 0-50 %.2f s, 0-80 %.2f s, Spitze %.1f km/h, Vorderrad bis %.0f°, oben bis %.0f km/h%s" % [x[0], x[1], st, z.a, z.b, z.v, z.p, z.bis, " STURZ" if b.st.crashed else ""])
