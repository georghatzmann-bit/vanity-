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
	ninja = [["serie", []], ["125 scharf", ["ni_ecu_race", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_renn", "ni_kol_renn", "ni_kw_renn", "ni_ver_40", "ni_rit_15", "ni_get_quick"]], ["250 scharf", ["ni_zyl_250", "ni_ecu_race", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_renn", "ni_kol_renn", "ni_kw_renn", "ni_ver_46", "ni_kup_renn", "ni_get_renn", "ni_kra_44", "ni_kue_gross", "ni_ket_renn"]], ["voll", ["ni_zyl_450", "ni_ecu_race", "ni_luf_race", "ni_krm_renn", "ni_aus_titan", "ni_kpf_port", "ni_kol_schmiede", "ni_kw_renn", "ni_ver_46", "ni_kup_renn", "ni_get_renn", "ni_kra_36", "ni_kue_gross", "ni_ket_renn", "ni_schw_alu", "ni_rit_17", "ni_vkl_carbon", "ni_fel_carbon"]]],
	r125 = [["serie", []], ["125 scharf", ["yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_titan", "yr_kpf_port", "yr_kw_verst", "yr_rit_13", "yr_get_quick"]], ["183 scharf", ["yr_zyl_183", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_titan", "yr_kpf_port", "yr_kw_verst", "yr_kup_kera", "yr_rit_13", "yr_get_quick2"]], ["voll", ["yr_zyl_195", "yr_kpf_port", "yr_ecu_race", "yr_luf_renn", "yr_krm_renn", "yr_aus_titan", "yr_kw_verst", "yr_kup_kera", "yr_get_quick2", "yr_ket_verst", "yr_kue_zusatz", "yr_rit_13"]]],
	jet = [["serie", []], ["70 Alu", ["jt_dro_offen", "jt_zyl_alu", "jt_ver_21p", "jt_aus_tt", "jt_gew_34", "jt_kup_delta", "jt_zue_offen"]], ["80 Langhub", ["jt_dro_offen", "jt_zyl_80", "jt_kw_lang", "jt_zue_innen", "jt_ver_24", "jt_mem_v", "jt_luf_offen", "jt_aus_replica", "jt_kup_sport", "jt_gew_34", "jt_rie_breit", "jt_var_gross", "jt_fed_wandler", "jt_pri_renn", "jt_kue_gross"]], ["Start 15 PS", ["jt_dro_offen", "jt_zyl_70", "jt_ver_21", "jt_aus_renn", "jt_kup_sport", "jt_gew_29", "jt_rie_aramid", "jt_spi_ohne"]], ["voll", ["jt_dro_offen", "jt_zyl_95", "jt_kw_renn", "jt_zue_prog", "jt_ver_28", "jt_mem_doppel", "jt_luf_carbon", "jt_aus_95", "jt_kup_renn", "jt_gew_24", "jt_rie_breit", "jt_var_giga", "jt_fed_cnc", "jt_pri_renn2", "jt_kue_gross"]]],
	eride = [["serie", []], ["1: Akku", ["x_akku"]], ["2: + Controller", ["x_akku", "x_ctrl"]], ["3: + Motor", ["x_akku", "x_ctrl", "x_motor"]], ["voll", ["x_akku", "x_ctrl", "x_motor", "x_kranz"]], ["nur Controller", ["x_ctrl"]], ["nur Motor", ["x_motor"]], ["krass", ["x_akku60", "x_ctrl60", "x_motor60"]]],
}
## Das Verrueckteste, was es im Laden gibt oder geben soll (0.2.2): 170er mit 50 PS, E Ride mit 60 kW, Ninja mit 450er, Jetforce mit 95er. --bau=krass
const KRASS := {s51 = ["zyl_125gp", "x_170", "ver_32", "luf_box", "aus_gp", "krm_ti40", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "geh_cnc", "mem_doppel", "kpf_sport", "krz_race", "get_6", "ket_race", "rit_18"], star = ["zyl_75", "ver_24", "luf_box", "aus_titan", "krm_ti34", "zue_race", "kol_schmiede", "kup_renn", "kw_renn", "geh_weit", "mem_doppel", "kpf_sport", "krz_race", "get_5r", "ket_race"]}
## Teile, die es im Laden noch nicht gibt (Werte aus dem Teileplan), damit man die Stufen der E Ride schon messen kann
const NEU := {x_akku = {slot = "akku", mods = {kw_akku = 42, akku_wh = 3672}}, x_ctrl = {slot = "controller", mods = {kw_ctrl = 50, nm = 95}}, x_motor = {slot = "motor", mods = {kw_motor = 46, nm = 118, kwd_motor = 16, masse_p = 1.5, n_zuend_p = 250}}, x_170 = {slot = "zylinder", mods = {ccm = 168, bmep = 9.6, n_port = 9500, carb_x = 1.3, kr_d_x = 1.15, aus_d_x = 1.2, port_lo = 0.74, port_hi = 0.4, masse_p = 6.5, nm_welle_p = 16}}, x_akku60 = {slot = "akku", mods = {akku_wh = 3840, kw_akku = 61, volt = 96, masse_p = 3.5}}, x_ctrl60 = {slot = "controller", mods = {kw_ctrl = 76, nm = 104}}, x_motor60 = {slot = "motor", mods = {kw_motor = 81, nm_x = 1.24, kwd_motor = 26, n_zuend_p = 350, masse_p = 2.6}}, x_kranz = {slot = "kettenrad", mods = {kranz = 62}}}
static func leiter(bk: String) -> Array: return LEITER[{sr50 = "sr50", s50 = "klein", star = "klein", habicht = "klein", beta = "beta", eride = "eride", ninja = "ninja", r125 = "r125", jet = "jet"}.get(bk, "simson")]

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
	b.wh_modus = args.has("modus") and bk in str(args.modus).split(",")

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
	if bk == "jet" and not args.has("bau"): return game.catalog.bikes.jet.start.klein.parts.values()
	if args.get("bau", "") == "krass": return KRASS.get(bk, leiter(bk)[-1][1])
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

## UEBER 90 GRAD (--only=ueber [--moped=] [--bau=] [--hilfe=] [--tau=250] [--n=6] [--ziel=100] [--zeig]): faehrt ueber das Heck hinaus, haelt sich dort bei ziel Grad mit W-Tippern und S, holt sie nach 4 s mit S wieder in den Wheelie und setzt ab.
class Weit extends Mensch:
	var soll := 100.0; var phase := 0; var ph_t := 0.0; var hp := PackedFloat32Array(); var zeit := 0.0
	func fahr(t: float, p: float, x: float, hz: float) -> Dictionary:
		hp.append(p); ph_t += 1.0 / hz; var k := clampi(roundi(tau * hz), 0, hp.size() - 1); var s := hp[hp.size() - 1 - k]; if p > 90.0: zeit += 1.0 / hz
		match phase:
			0:
				if s > soll - 4.0: phase = 1; ph_t = 0.0
				return {gas = 1.0, bremse = 0.0}
			1:
				if ph_t > 4.0: phase = 2; ph_t = 0.0
				return {gas = 1.0 if s < soll else 0.0, bremse = 1.0 if s > soll + 9.0 else 0.0}
			2:
				var xs := hist[hist.size() - 1 - mini(k, hist.size() - 1)] if hist.size() > 0 else x; hist.append(x)
				if xs < 4.0 or ph_t > 3.0: phase = 3; ph_t = 0.0
				return {gas = 0.0, bremse = 1.0}
		# Absetzen: ohne Taste sinkt sie nur VOR dem Kipppunkt nach vorn. Steht sie noch dahinter, zieht sie jeder mit S herunter (vorher liess der Pruefer dort beides los und wartete, bis sie auf dem Heck ausgerollt war: das galt als 'nicht wieder unten')
		return tasten(t, x, hz) if ph_t < 2.0 else {gas = 0.0, bremse = 1.0 if x > -4.0 else 0.0}
func ein_ueber(tau: float, samen: int, zeig := false) -> Dictionary:
	launch((12.0 + samen % 3 * 4.0) / 3.6); b.drive = {gas = 0.25}; await sim(0.35, func(_t): return false)
	var m := Weit.new(tau, samen); m.soll = float(args.get("ziel", "100")) + float(samen % 3 - 1) * 4.0; var r := {ueber90 = 0.0, max = 0.0, sturz = "", wheelie = false, unten = false, t = 0.0, v = 0.0}; var h := 0.12 if b.antippen else 0.6; var i := [0]
	r.t = await sim(18.0, func(t: float):
		var x := -deg(b.pitch_bal) if b._front_t > 0.05 else -30.0; var d := {gas = 0.0 if b.antippen and t < h else 1.0, kupplung = 1.0 if t < h else 0.0}; var p := deg(b.st.pitch)
		if t > h and b._front_t > 0.08: d.merge(m.fahr(t, p, x, HZ), true)
		if m.phase == 3 and m.ph_t > 0.3 and b.st.wheelie and x < 0.0: r.wheelie = true
		b.drive = d; r.max = maxf(r.max, p); if m.phase == 1: r.v = kmh()
		if zeig and i[0] % maxi(1, roundi(HZ * 0.05)) == 0: print("  %5.2f  %6.1f°  %6.1f°/s  x %6.1f  %5.1f km/h %s%s %s Rad hoch %.0f cm" % [t, p, deg(b._w.dot(b._B.x)), x, kmh(), "W" if d.gas > 0.5 else ".", "S" if d.get("bremse", 0.0) > 0.5 else ".", "KRATZT" if b.scrape else "      ", b.wr.heb * 100.0])
		i[0] += 1; if b.st.crashed: r.sturz = b.crash.reason; return true
		if m.phase == 3 and b.wf.contact and not b.st.wheelie: r.unten = true; return true
		return false)
	r.ueber90 = m.zeit; return r
func t_ueber() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "beta", "eride", "ninja", "r125", "jet"]):
		var z := []; var gut := 0; var heil := 0; var n := int(args.get("n", "6")); var mx := 0.0
		for i in n:
			await bau(bk, _umbau(bk), float(args.get("hilfe", "0.6"))); await sim(0.4, func(_t): return false)
			var r := await ein_ueber(float(args.get("tau", "250")) * 0.001, i + 1, args.has("zeig")); mx = maxf(mx, r.max); gut += int(r.ueber90 >= 2.0 and r.unten); heil += int(r.sturz == ""); z.append("%.1f%s%s" % [r.ueber90, "w" if r.wheelie else "", "x" + r.sturz if r.sturz != "" else ("u" if r.unten else "-")])
		print("   %s: ueber 90 Grad >= 2 s und heil wieder unten %d/%d, ohne Sturz %d/%d, max %.0f°  [%s]" % [bk, gut, n, heil, n, mx, " ".join(z)])
## NUR W (--only=dauergas): nach wie vielen Sekunden Vollgas faellt man, wie lange war das Heck schon unten (so viel Zeit hatte man, es zu merken)
func t_dauergas() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes):
		var z := []
		for hi: float in [1.0, 0.6, 0.0]:
			await bau(bk, _umbau(bk), hi); b.gas_hebt = true; await sim(0.4, func(_t): return false); launch(12.0 / 3.6); b.drive = {gas = 0.25}; await sim(0.35, func(_t): return false)
			var h := 0.12 if b.antippen else 0.6; var r := [9.0, 0.0, 0.0]; var t := await sim(12.0, func(t: float): b.drive = {gas = 0.0 if b.antippen and t < h else 1.0, kupplung = 1.0 if t < h else 0.0}; r[1] = maxf(r[1], deg(b.st.pitch)); r[2] += float(b.scrape) / HZ; return b.st.crashed)
			z.append("%s %s max %.0f° (am Heck %.1f s)" % ["Leicht" if hi > 0.9 else "Normal" if hi > 0.3 else "Echt", ("faellt nach %.1f s" % (t - h)) if b.st.crashed else "faellt nicht", r[1], r[2]])
		print("   %-9s %s" % [bk, " | ".join(z)])
## AUS VERSEHEN (--only=versehen [--n=20] [--tau=250]): will balancieren, passt aber immer wieder nicht auf und bleibt 0,4 bis 0,9 s zu lange auf W. Wie oft faellt er in 20 s nach hinten?
func t_versehen() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "beta", "eride", "ninja", "r125", "jet"]):
		var n := int(args.get("n", "10")); var s := 0; var oben := 0.0; var g := {}
		for i in n:
			await bau(bk, _umbau(bk), float(args.get("hilfe", "0.6"))); await sim(0.3, func(_t): return false); launch((12.0 + i % 3 * 4.0) / 3.6); b.drive = {gas = 0.25}; await sim(0.35, func(_t): return false)
			var m := Mensch.new(float(args.get("tau", "250")) * 0.001, i + 1); var rg := RandomNumberGenerator.new(); rg.seed = 77 + i; var h := 0.12 if b.antippen else 0.6; var pz := [2.0, 0.0, 0.0]
			await sim(20.0, func(t: float):
				var x := -deg(b.pitch_bal) if b._front_t > 0.05 else -30.0; var d := {gas = 0.0 if b.antippen and t < h else 1.0, kupplung = 1.0 if t < h else 0.0}
				if t > h and b._front_t > 0.08:
					d.merge(m.tasten(t, x, HZ), true)
					if t > pz[0]: pz[1] = t + rg.randf_range(0.4, 0.9); pz[0] = pz[1] + rg.randf_range(1.2, 3.0)
					if t < pz[1]: d.gas = 1.0; d.bremse = 0.0
				elif t > h + 1.5 and b._front_t <= 0.0: d.kupplung = 1.0 if fmod(t, 1.2) < 0.45 else 0.0      # noch mal hoch
				b.drive = d; if b.st.wheelie: pz[2] += 1.0 / HZ
				return b.st.crashed)
			oben += pz[2]; if b.st.crashed: s += 1; g[b.crash.reason] = g.get(b.crash.reason, 0) + 1
		print("   %s: %d/%d Stuerze in je 20 s, davon im Wheelie %.1f s  %s" % [bk, s, n, oben / n, g if s else ""])

## BURNOUT mit W und S (--only=burnout [--moped=] [--bau=] [--zeig]): erst W dann S, erst S dann W, mit Kupplung, Schwenk mit D, S loslassen
func t_burnout() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes):
		for l: Array in ([leiter(bk)[0], leiter(bk)[1], leiter(bk)[-1]] if bk == "jet" else [leiter(bk)[0], leiter(bk)[-1]] if bk in ["ninja", "r125"] else [leiter(bk)[0], leiter(bk)[-3], leiter(bk)[-2]] if not args.has("bau") else leiter(bk).filter(func(x): return str(x[0]).begins_with(args.bau))):
			var z := []
			for art: String in ["ws", "sw", "kup"]:
				if art == "kup" and (b.strom or b.motor.vario) and bk == game.state.current: continue
				await bau(bk, l[1]); await sim(0.4, func(_t): return false); b.st.crashed = false; var p0 := b.global_position; var o := {s = 0.0, t = 0.0, d = 0.0, v = 0.0, y = 0.0, vx = 0.0, e = 0.0, r = 0.0, n = 0.0}; var i := [0]
				await sim(3.0, func(t: float):
					var d := {gas = 1.0, bremse = 1.0}
					if art == "ws" and t < 0.15: d.bremse = 0.0
					if art == "sw" and t < 0.15: d.gas = 0.0
					if art == "kup": d.kupplung = 1.0 if t < 0.7 else 0.0
					b.drive = d; o.s = maxf(o.s, b.st.spin_r); o.t += 1.0 / HZ if b.st.spin_r > 3.0 else 0.0; o.v = maxf(o.v, absf(b._v.length())); o.r = minf(o.r, b.st.speed)
					if args.has("zeig") and i[0] % 12 == 0: print("  %5.2f %s%s v %5.2f  Schlupf %5.2f  Gang %d %5d/min  bo %s %.2f  Nr %4d Nv %4d  Nick %.1f" % [t, "W" if d.gas > 0 else ".", "S" if d.bremse > 0 else ".", b.st.speed, b.st.spin_r, b.st.gear, int(b.st.rpm), b._bo_an, b._burn, int(b.wr.Nf), int(b.wf.Nf), deg(b.st.pitch)])
					i[0] += 1; return b.st.crashed)
				o.d = (b.global_position - p0).length(); var ps := b.global_position; var ds := 0.0; var g0: float = b.global_rotation.y
				if o.t > 1.0:
					await sim(4.0, func(_t): b.drive = {gas = 1.0, bremse = 1.0, lenk = 1.0}; o.y += -b._w.y / HZ; return b.st.crashed); ds = (b.global_position - ps).length()
					var r := [0.0, 0.0]; await sim(1.5, func(t: float):
						b.drive = {gas = 1.0}; r[0] = t if b.st.spin_r > 1.5 else r[0]; r[1] = maxf(r[1], deg(b.st.pitch)); return b.st.crashed)
					o.e = r[0]; o.vx = kmh(); o.n = r[1]
				z.append("%s: Schlupf %.1f, %.1f s, gewandert %.2f m%s%s" % [art, o.s, o.t, o.d, ", rueckwaerts %.1f" % o.r if o.r < -0.1 else "", ", Schwenk %.0f° in 4 s (%.1f m), danach noch %.1f s durchgedreht, %.0f km/h, Nase bis %.0f°%s" % [deg(o.y), ds, o.e, o.vx, o.n, " STURZ " + b.crash.reason if b.st.crashed else ""] if o.t > 1.0 else (" STURZ" if b.st.crashed else "")])
			print("   %-9s %-12s hebt %.2f" % [bk, l[0], b.kraft]); for x: String in z: print("        ", x)
## STAND (--only=stand): Lenken im Stand bewegt nur den Lenker. HUEPFEN (--only=huepf): auf der Stelle bleibt auf der Stelle, auch mit W, A/D
func t_stand() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes):
		await bau(bk, []); await sim(0.8, func(_t): b.drive = {}; return false); var p0 := b.global_position; var g0 := b.global_rotation; var o := {w = 0.0, d = 0.0, l = 0.0, k = 0.0}
		await sim(4.0, func(t: float): b.drive = {lenk = 1.0 if fmod(t, 2.0) < 1.0 else -1.0}; o.w = maxf(o.w, absf(wrapf(b.global_rotation.y - g0.y, -PI, PI))); o.k = maxf(o.k, absf(b.global_rotation.z - g0.z)); o.d = maxf(o.d, (b.global_position - p0).length()); o.l = maxf(o.l, absf(b.st.steer)); return false)
		print("   %-9s dreht sich %.2f°, kippt %.2f°, wandert %.1f cm, Lenker bis %.0f°" % [bk, deg(o.w), deg(o.k), o.d * 100.0, deg(o.l)])
func t_huepf() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "eride", "ninja", "r125", "jet"]):
		for f: Array in [["nur huepfen", {}], ["mit D", {lenk = 1.0}], ["mit W", {gas = 1.0}], ["mit W und D", {gas = 1.0, lenk = 1.0}], ["W nur in der Luft", {gas = -1.0}], ["ohne Huepfen, W und D", {gas = 1.0, lenk = 1.0, ohne = true}]]:
			await bau(bk, []); await sim(0.5, func(_t): b.drive = {}; return false); var p0 := b.global_position; var o := {y = 0.0, v = 0.0, n = 0, l = 0.0}; var war := [false]
			await sim(4.0, func(t: float):
				var d: Dictionary = f[1].duplicate(); if d.get("gas", 0.0) < 0.0: d.gas = 1.0 if b._air_t > 0.0 else 0.0
				d.sprung = fmod(t, 0.8) < 0.3 and not f[1].has("ohne"); b.drive = d; o.y += -b._w.y / HZ; o.v = maxf(o.v, kmh()); o.l = maxf(o.l, absf(b._w.y)); if b.st.airborne and not war[0]: o.n += 1
				war[0] = b.st.airborne; return b.st.crashed)
			print("   %-6s %-22s %d Huepfer in 4 s: %.1f m weit, %.0f km/h, gedreht %.0f°, schnellste Drehung %.0f°/s%s" % [bk, f[0], o.n, (b.global_position - p0).length(), o.v, deg(o.y), deg(o.l), " STURZ " + b.crash.reason if b.st.crashed else ""])
## KURVE IM WHEELIE (--only=wkurve [--moped=] [--hilfe=] [--zeig]): erst gerade, dann D halten, loslassen, A halten, loslassen, dann schnell links/rechts. Ruhig heisst: Neigung laeuft in einem Zug hin und zurueck
func t_wkurve() -> void:
	for bk: String in (str(args.moped).split(",") if args.has("moped") else ["s51", "schwalbe", "beta", "eride"]):
		for v0: float in ([18.0, 32.0] if not args.has("v0") else [float(args.v0)]):
			var n := int(args.get("n", "4")); var o := {lean = 0.0, rate = 0.0, gier = 0.0, ruck = 0.0, um = 0, s = 0, zeit = 0.0, r = 0.0, w = 0.0, ze = 0.0, dreh = 0.0}; var gr := {}
			for i in n:
				await bau(bk, _umbau(bk), float(args.get("hilfe", "0.6"))); await sim(0.3, func(_t): return false); launch(v0 / 3.6); b.drive = {gas = 0.25}; await sim(0.35, func(_t): return false)
				var m := Mensch.new(0.2, i + 1); var h := 0.12 if b.antippen else 0.6; var al := [0.0, 0.0, 0.0, 0, 0.0]
				await sim(h + 14.0, func(t: float):
					var x: float = -deg(b.pitch_bal) if b._front_t > 0.05 else -30.0; var d := {gas = 0.0 if b.antippen and t < h else 1.0, kupplung = 1.0 if t < h else 0.0}; var z: float = t - h - 2.0
					if t > h and b._front_t > 0.08: d.merge(m.tasten(t, x, HZ), true)
					d.lenk = 0.0 if z < 0.0 else 1.0 if z < 2.5 else 0.0 if z < 4.0 else -1.0 if z < 6.5 else 0.0 if z < 8.0 else (1.0 if fmod(z, 1.0) < 0.5 else -1.0) if z < 11.0 else 0.0
					b.drive = d
					if z > 0.0 and b.st.wheelie:
						var l: float = deg(b.st.lean); var lr: float = (l - float(al[0])) * HZ if al[2] > 0.0 else 0.0; var gy := _gierx()
						if al[2] > 0.0: o.rate = maxf(o.rate, absf(lr)); o.ruck = maxf(o.ruck, absf(lr - al[1]) * HZ)
						if z < 8.0 and al[2] > 0.0:
							if lr * al[4] < 0.0 and absf(lr) > 3.0: o.um += 1; al[4] = lr
							elif absf(lr) > 3.0: al[4] = lr
						o.lean = maxf(o.lean, absf(l)); o.gier = maxf(o.gier, absf(gy)); o.zeit += 1.0 / HZ; al[0] = l; al[1] = lr; al[2] = 1.0
						if z > 1.5 and z < 2.5: o.w += absf(gy); o.r += b.st.speed / maxf(absf(b._w.y), 0.05); o.ze += 1.0; o.dreh = maxf(o.dreh, l)
					else: al[2] = 0.0
					if args.has("zeig") and (args.get("nr", "") == "alle" or i == int(args.get("nr", "0"))) and al[3] % int(args.get("je", "8")) == 0: print("  %5.2f %s v %4.1f km/h Winkel %5.1f  Lage %6.1f  gier %6.1f  lenk %5.2f einr %.2f wh %d scr %s Nf %4d Nv %4d heb %.2f" % [z, "D" if d.lenk > 0 else "A" if d.lenk < 0 else ".", kmh(), deg(b.st.pitch), deg(b.st.lean), _gierx(), b._in_steer, b._einr, b._wh, b.scrape, int(b.wr.Nf), int(b.wf.Nf), b.wr.heb])
					al[3] += 1; return b.st.crashed)
				if b.st.crashed: o.s += 1; gr[b.crash.reason] = gr.get(b.crash.reason, 0) + 1
			print("   %-9s %2.0f km/h: Lage hoechstens %.0f°, Rollen bis %.0f°/s, Ruck %.0f°/s², Bogen %.0f°/s (Halbmesser %.0f m), Hin-und-her %.1f je Fahrt (gewollt 3), %.1f s oben, Stuerze %d/%d %s" % [bk, v0, o.lean, o.rate, o.ruck, o.w / maxf(o.ze, 1.0), o.r / maxf(o.ze, 1.0), float(o.um) / n, o.zeit / n, o.s, n, gr if o.s else ""])
## So schnell dreht sich die Fahrtrichtung (Grad/s, + = rechts herum), das Hoch und Runter der Nase zaehlt nicht mit
func _gierx() -> float: var X: Vector3 = b._B.x; return deg(-b._w.dot(X.cross(Vector3.UP.cross(X).normalized())) / maxf(cos(b.st.lean), 0.3))
