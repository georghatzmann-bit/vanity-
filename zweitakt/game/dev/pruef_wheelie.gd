extends "res://dev/test_physik.gd"
## Werkzeug fuer Wheelies (ohne Bild): Verlaeufe als Zahlenreihe und ein nachgemachter Mensch, der mit W und S balanciert. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/pruef_wheelie.gd -- --only=verlauf [--moped=s51] [--bau=serie|rit|...] [--dann=halten|los|mensch|tippen] [--v=12] [--hilfe=0.6] [--tau=200]
##   --only=tabelle   jedes Moped mit Serie, 1, 2, 3 Teilen und vollem Umbau · --only=mensch   Balancierer 200 ms und 60 ms · --only=tempo   0-50, 0-80, Spitze
const Motor := preload("res://scripts/bike/engine.gd")
const NORMAL := 0.6

## So baut ein Spieler sein Moped Teil fuer Teil um: [Name, Teile]. "voll" = alles, was das Moped hergibt
const LEITER := {
	simson = [["serie", []], ["1: Ritzel 13", ["rit_13"]], ["2: + 60er", ["rit_13", "zyl_60", "zue_vape"]], ["3: + Auspuff", ["rit_13", "zyl_60p", "zue_vape", "aus_sport", "krm_32", "ver_19"]], ["70er + Reso", ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"]], ["voll", ["aus_reso2", "krm_36", "ver_32", "pri_lang", "get_5w", "zyl_125gp", "zue_race", "kw_renn", "kup_5", "kpf_sport", "mem_doppel", "ket_verst", "rit_18"]]],
	klein = [["serie", []], ["1: Ritzel 13", ["rit_13"]], ["2: + 63er", ["rit_13", "zyl_63", "zue_vape"]], ["3: + Auspuff", ["rit_13", "zyl_63", "zue_vape", "aus_sport", "krm_32", "ver_19"]], ["70er + Reso", ["rit_a14", "rit_14", "aus_reso", "ver_21", "zyl_75", "kup_4", "krm_32", "zue_vape", "kw_verst"]], ["voll", ["zyl_75", "ver_24", "luf_race", "aus_titan", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "get_5r", "rit_14", "ket_race", "krm_36"]]],
	sr50 = [["serie", []], ["1: Ritzel 15", ["rit_r15"]], ["2: + 60er", ["rit_r15", "zyl_60", "zue_vape"]], ["3: + Auspuff", ["rit_r15", "zyl_60p", "zue_vape", "aus_sport", "krm_32", "ver_19"]], ["70er + Reso", ["rit_r16", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"]], ["voll", ["aus_reso2", "krm_36", "ver_32", "pri_lang", "get_5w", "zyl_125gp", "zue_race", "kw_renn", "kup_5", "kpf_sport", "mem_doppel", "ket_verst", "rit_r20"]]],
	beta = [["serie", []], ["1: Drossel raus", ["bt_dro_offen"]], ["2: + Auspuff", ["bt_dro_offen", "bt_aus_renn"]], ["3: + Vergaser", ["bt_dro_offen", "bt_aus_renn", "bt_ver_19"]], ["70er", ["bt_dro_offen", "bt_aus_renn", "bt_ver_21", "bt_zyl_70", "bt_kup_verst"]], ["voll", ["bt_dro_offen", "bt_aus_88", "bt_ver_28", "bt_zyl_88", "bt_kup_verst", "bt_zue_offen", "bt_luf_sport", "bt_mem_carbon"]]],
	eride = [["serie", []], ["1: Akku", ["x_akku"]], ["2: + Controller", ["x_akku", "x_ctrl"]], ["3: + Motor", ["x_akku", "x_ctrl", "x_motor"]], ["voll", ["x_akku", "x_ctrl", "x_motor", "x_kranz"]], ["nur Controller", ["x_ctrl"]], ["nur Motor", ["x_motor"]]],
}
## Teile, die es im Laden noch nicht gibt (Werte aus dem Teileplan), damit man die Stufen der E Ride schon messen kann
const NEU := {x_akku = {slot = "akku", mods = {kw_akku = 42, akku_wh = 3672}}, x_ctrl = {slot = "controller", mods = {kw_ctrl = 50, nm = 95}}, x_motor = {slot = "motor", mods = {kw_motor = 46, nm = 118, kwd_motor = 16, masse_p = 1.5, n_zuend_p = 250}}, x_kranz = {slot = "kettenrad", mods = {kranz = 62}}}
static func leiter(bk: String) -> Array: return LEITER[{sr50 = "sr50", s50 = "klein", star = "klein", habicht = "klein", beta = "beta", eride = "eride"}.get(bk, "simson")]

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

## SCRAPE und STOPPIE mit nachgemachtem Tastatur-Fahrer (reagiert nach tau s auf den Winkel, den er sieht). --only=scrape [--moped=eride] [--bau=serie] [--zeig] [--n=10] [--tau=250] [--stoss] · --only=stoppie [--v=50] [--halten]
class Kratzer extends Mensch:                      # hoch, W antippen bis das Heck kratzt, dort mit kurzen Tippern Tempo halten, nach dauer S antippen und als Wheelie weiter
	var soll := 3.0; var sc := 0.0; var phase := 0; var ph_t := 0.0; var hs := []
	func fahr(t: float, x: float, kratzt: bool, hz: float) -> Dictionary:
		hs.append(kratzt); var k := kratzt if hs.size() < int(tau * hz) + 1 else bool(hs[hs.size() - 1 - int(tau * hz)]); if kratzt: sc += 1.0 / hz
		ph_t += 1.0 / hz
		match phase:
			0:
				if k: phase = 1; ph_t = 0.0
				if x < -4.0: return tasten(t, x, hz)
				return {gas = 1.0 if fmod(t, 0.35) < 0.14 else 0.0, bremse = 0.0}
			1:
				if sc >= soll: phase = 2; ph_t = 0.0
				return {gas = 1.0 if fmod(t, 0.42) < 0.20 else 0.0, bremse = 0.0}
			2:
				if ph_t < 0.18: return {gas = 0.0, bremse = 1.0}
				if ph_t > 0.35 + tau: phase = 3
				return {gas = 0.0, bremse = 0.0}
		return tasten(t, x, hz)
func _umbau(bk: String) -> Array:
	for l: Array in leiter(bk): if str(l[0]).begins_with(args.get("bau", "serie" if bk == "eride" else "voll")): return l[1]
	return []
func ein_scrape(tau: float, samen: int, zeig := false, voll := false) -> Dictionary:
	launch((12.0 + samen % 3 * 4.0) / 3.6); b.drive = {gas = 0.25}; await sim(0.35, func(_t): return false)
	var m := Kratzer.new(tau, samen); var r := {sc = 0.0, block = 0.0, sturz = "", wieder = false, runter = false, max = 0.0, v = 0.0, t = 0.0}; var h := 0.12 if b.antippen else 0.6; var i := [0, 0.0]
	r.t = await sim(14.0, func(t: float):
		var x := -deg(b.pitch_bal) if b._front_t > 0.05 else -30.0; var d := {gas = 0.0 if b.antippen and t < h else 1.0, kupplung = 1.0 if t < h else 0.0}
		if t > h and not voll and b._front_t > 0.08: d.merge(m.fahr(t, x, b.scrape, HZ), true)
		if m.phase == 3 and t > 0.0 and b.st.wheelie and m.ph_t > 1.0: r.wieder = true
		b.drive = d; r.max = maxf(r.max, deg(b.st.pitch)); if b.scrape: r.sc += 1.0 / HZ; r.block += 1.0 / HZ; r.v = kmh()
		if zeig and i[0] % maxi(1, roundi(HZ * 0.05)) == 0: print("  %5.2f  %6.1f°  %6.1f°/s  x %6.1f  %5.1f km/h %s%s %s voll %.2f" % [t, deg(b.st.pitch), deg(b._w.dot(b._B.x)), x, kmh(), "W" if d.gas > 0.5 else ".", "S" if d.get("bremse", 0.0) > 0.5 else ".", "KRATZT" if b.scrape else "      ", b._sc_voll])
		i[0] += 1; if b.st.crashed: r.sturz = b.crash.reason; return true
		if m.phase == 3 and m.ph_t > 2.5: i[1] = 1.0
		if i[1] > 0.0: b.drive = {gas = 0.0}; if not b.st.wheelie and b.wf.contact: r.runter = true; return true
		return false)
	return r
func t_scrape() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "beta", "eride"]):
		var tau := float(args.get("tau", "250")) * 0.001; var z := []; var gut := 0; var heil := 0; var n := int(args.get("n", "10"))
		for i in n:
			await bau(bk, _umbau(bk), float(args.get("hilfe", "0.6"))); await sim(0.4, func(_t): return false); if i == 0: print("   %s: Kipppunkt %.1f°, Heck setzt auf bei %.1f° (%s, %s)" % [bk, deg(b.heck._kipp), deg(b.heck.th), b.heck.teil, b.heck.p.snappedf(0.01)])
			var r := await ein_scrape(tau, i + 1, args.has("zeig"), args.has("stoss")); gut += int(r.sc >= 2.0 and r.sturz == ""); heil += int(r.sturz == ""); z.append("%.1f%s%s" % [r.sc, "w" if r.wieder else "", ("x" + r.sturz.left(3)) if r.sturz != "" else ("r" if r.runter else "")]); if n < 3: print("   max %.0f°, %s" % [r.max, r])
		print("   %s: >= 2 s gekratzt ohne Sturz %d/%d, heil %d/%d  [%s]" % [bk, gut, n, heil, n, " ".join(z)])
## Der Fahrer sieht, wie hoch das Heck ist: S, bis es kurz vor dem Kipppunkt ist, loslassen, nachtippen, wenn es sinkt
func ein_stoppie(v: float, tau: float, samen: int, zeig := false, halten := false) -> Dictionary:
	b.motor.auto = true; launch(v / 3.6); b.drive = {gas = 0.3}; await sim(0.5, func(_t): return false)
	var rg := RandomNumberGenerator.new(); rg.seed = samen; var h := []; var r := {t = 0.0, lang = 0.0, sturz = "", v0 = kmh(), v1 = 0.0, tief = 0.0, warn = 0.0, weg = 0.0}; var i := [0, true, rg.randf_range(-0.22, -0.08), 0.0]
	await sim(9.0, func(t: float):
		h.append(-b.sto_bal if b._sto else -1.0); var k := maxi(0, h.size() - 1 - roundi((tau + rg.randfn(0.0, tau * 0.15)) * HZ)); var x: float = h[k]
		if x > i[2] + 0.08: i[1] = false
		elif x < i[2] - 0.12: i[1] = true
		var s: bool = halten or i[1]; if t > 5.0 and not halten: s = false
		b.drive = {gas = 0.0, bremse = 1.0 if s else 0.0, kupplung = 1.0 if s else 0.0}; r.tief = minf(r.tief, deg(b.st.pitch)); if b.st.stoppie: r.t += 1.0 / HZ; r.weg += kmh() / 3.6 / HZ; r.v1 = kmh()
		if b._sto and -b.sto_bal > 0.12: r.warn += 1.0 / HZ
		if zeig and i[0] % maxi(1, roundi(HZ * 0.05)) == 0: print("  %5.2f  %6.1f°  %6.1f°/s  bis Kipp %6.1f°  %5.1f km/h %s" % [t, deg(b.st.pitch), deg(b._w.dot(b._B.x)), deg(b.sto_bal), kmh(), "S" if s else "."])
		i[0] += 1; if b.st.crashed: r.sturz = b.crash.reason; return true
		return t > 0.8 and not b._sto and b.wr.contact)
	return r
func t_stoppie() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "beta", "eride"]):
		for v: float in (Array(str(args.v).split(",")).map(func(x): return float(x)) if args.has("v") else [45.0, 52.0, 60.0]):
			var z := []; var gut := 0; var n := int(args.get("n", "4")); var letzt := {}
			for i in n:
				await bau(bk, [], float(args.get("hilfe", "0.6"))); letzt = await ein_stoppie(v, float(args.get("tau", "250")) * 0.001, i + 1, args.has("zeig"), args.has("halten")); gut += int(letzt.t >= 2.0 and letzt.sturz == ""); z.append("%.1f%s" % [letzt.t, "x" if letzt.sturz != "" else ""])
			print("   %s %d km/h: >= 2 s %d/%d [%s]  zuletzt %.0f°, %.0f -> %.0f km/h, %.0f m, Vorwarnung %.2f s %s" % [bk, v, gut, n, " ".join(z), letzt.tief, letzt.v0, letzt.v1, letzt.weg, letzt.warn, letzt.sturz])
## Wo setzt das Heck welches Mopeds auf? --only=heck
func t_heck() -> void:
	for bk: String in game.catalog.bikes:
		await bau(bk, []); await sim(0.6, func(_t): return false); print("   %-9s Kipppunkt %.1f°, setzt auf bei %.1f° mit %s %s   streift vorher: %s" % [bk, deg(b.heck._kipp), deg(b.heck.th), b.heck.teil, b.heck.p.snappedf(0.01), " ".join(b.heck._hat.filter(func(h): return h[0] < b.heck.th - 0.02).map(func(h): return "%s %.0f°" % [h[2], deg(h[0])]))])
