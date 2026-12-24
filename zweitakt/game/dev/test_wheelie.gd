extends "res://dev/test_physik.gd"
const Motor := preload("res://scripts/bike/engine.gd")
## Kupplung, Schalten, Wheelie (ohne Grafik). Tastatur-Ablaeufe: alle Eingaben sind nur 0 oder 1. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_wheelie.gd -- [--only=serie_mit,automatik] [--moped=s51,star] [--lang]
## Ohne --only laeuft liste() (gut 3 Minuten). Nur zum Nachsehen, pruefen nichts: messen, spur1, start, kraft, halb, willig, gerade_spur


func liste() -> Array: return ["serie_ohne", "serie_mit", "tipper", "stoppie_alle", "bedienen", "mittel", "voll", "lage", "stufen", "gangwahl", "automatik", "modus", "echt", "dyno"]

## Ein Tastatur-Ablauf. o: v0 km/h, halten s (0 = ohne Kupplung), gas_vor s (Gas so lange VOR der Kupplung, negativ = danach), hinten "nie|knall|immer|halten", dauer s nach dem Loslassen
## Danach faehrt der Spieler "vernuenftig" weiter: W bleibt gedrueckt, "hinten" wird mit 0,12 s Reaktionszeit an- und abgetippt, S nur kurz vor dem Ueberschlag.
func ablauf(o: Dictionary) -> Dictionary:
	var v0: float = o.get("v0", 0.0); var halten: float = o.get("halten", 0.4); var vor: float = o.get("gas_vor", 0.0); var weg: String = o.get("hinten", "halten"); var dauer: float = o.get("dauer", 4.0); var weiter: bool = o.get("weiter", true)
	b.drive = {gas = 0.0}
	if v0 > 0.0: launch(v0 / 3.6); b.drive = {gas = 0.3}; await sim(0.25, func(_t): return false)
	var start := maxf(vor, 0.0) if halten > 0.0 else 0.0; var los := start + halten if halten > 0.0 else 0.0
	var r := {max = 0.0, oben = 0.0, block = 0.0, bmax = 0.0, sturz = false, tmax = 0.0, rpm = 0.0, v = 0.0, v1 = 0.0, slip = 0.0, gang = 0, kipp = 9.0, art = "", kick = 0.0, spaet = 0.0}; var m := {zug = false, seit = 0.0, soll = false}
	await sim(los + dauer, func(t: float):
		var p: float = b.st.pitch; var d := {gas = 1.0 if t >= start - vor and (halten > 0.0 or t >= 0.0) else 0.0, kupplung = 1.0 if halten > 0.0 and t >= start and t < los else 0.0, hinten = 0.0, bremse = 0.0}
		var nach := t - los
		if weg == "immer": d.hinten = 1.0 if t >= maxf(0.0, los - 0.1) else 0.0
		elif weg == "knall": d.hinten = 1.0 if nach > -0.1 and nach < 0.5 else 0.0
		elif weg == "halten" and nach > -0.1:
			var soll: bool = p + b._w.dot(b._B.x) * 0.15 < (0.60 if m.zug else 0.45) and (nach < 0.5 or b.st.wheelie or r.oben < 0.2)
			if soll != m.soll: m.soll = soll; m.seit = t
			if t - m.seit > 0.12 or nach < 0.0: m.zug = soll
			d.hinten = 1.0 if m.zug else 0.0
		if weiter and weg != "immer" and b.pitch_bal - maxf(b._w.dot(b._B.x), 0.0) * 0.12 < -0.04 and b.st.wheelie: d.bremse = 1.0; d.gas = 0.0
		if t < los: r.rpm = b.st.rpm; r.v = kmh()
		b.drive = d; r.slip = maxf(r.slip, b.st.spin_r); r.gang = b.st.gear
		if nach < 0.6: r.kick = maxf(r.kick, float(b.st.get("clutch_kick") if b.st.get("clutch_kick") != null else 0.0))
		if p > r.max: r.max = p; r.tmax = nach
		if b.st.wheelie: r.oben += 1.0 / HZ; r.block += 1.0 / HZ; r.bmax = maxf(r.bmax, r.block); r.kipp = minf(r.kipp, b.pitch_bal); r.art = str(b.st.get("wheelie_art"))
		else: r.block = 0.0
		if b.st.crashed: r.sturz = true; return true
		return false)
	r.v1 = kmh(); return r

## Zehn verschiedene Tastatur-Ablaeufe: [Tempo, Kupplung halten, Gas so viel frueher]
const ABLAEUFE := [[0, 0.5, 0.3], [0, 0.55, 0.0], [0, 0.7, 0.0], [0, 1.5, 0.1], [8, 0.5, 0.2], [8, 0.6, 0.0], [8, 1.0, -0.2], [15, 0.5, 0.4], [15, 0.5, 0.0], [15, 0.9, 0.2]]
## Alle zehn fahren. Ergebnis {hoch, lang, sturz, min, werte}. ziel = Winkel in Grad
func zehn(aufbau: Callable, ziel: float, weg := "halten", v_plus := 0.0, liste_ := ABLAEUFE) -> Dictionary:
	var o := {hoch = 0, lang = 0, sturz = 0, werte = [], n = 0, zeit = [], kick = 9.0, art = true}
	for a in liste_:
		await aufbau.call(); var r := await ablauf({v0 = a[0] + v_plus, halten = a[1], gas_vor = a[2], hinten = weg, dauer = 3.6})
		o.n += 1; o.werte.append(roundi(deg(r.max))); o.zeit.append(snappedf(r.bmax, 0.1)); o.kick = minf(o.kick, r.kick); o.art = o.art and r.art == "kupplung"
		if deg(r.max) >= ziel: o.hoch += 1
		if r.bmax >= 2.0: o.lang += 1
		if r.sturz: o.sturz += 1
		if args.has("lang"): print("     ", a, " ", weg, "  ", zeile(r))
	return o
func kurz(o: Dictionary) -> String: return "%d/%d hoch, %d/%d ueber 2 s, Stuerze %d, Winkel %s, Sekunden %s" % [o.hoch, o.n, o.lang, o.n, o.sturz, o.werte, o.zeit]

## Alle Serien-Mopeds: ohne Kupplung flach und kurz, mit Kupplung satt
func t_serie_ohne() -> void:
	for bk in game.catalog.bikes:
		if game.elektrisch(bk): await _stark_ab_werk(bk); continue
		var m := {a = 0.0, t = 0.0}
		for v in [0, 8, 15, 25]:
			for weg in ["nie", "halten", "immer"]: mount("serie", bk); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.0, hinten = weg, dauer = 3.0}); m.a = maxf(m.a, r.max); m.t = maxf(m.t, r.bmax)
		ok("%s Serie ohne Kupplung" % bk, deg(m.a) <= 20.0 and m.t <= 1.2, "hoechstens %.0f°, %.1f s" % [deg(m.a), m.t])
## Die E Ride ist schon ab Werk stark: Gas allein laesst das Vorderrad unten (Fahrhilfe), wer sich dazu zuruecklehnt (Strg), kommt hoch. Mit Gefuehl bleibt sie oben, dauernd gehalten kippt sie wie jeder starke Aufbau
func _stark_ab_werk(bk: String) -> void:
	var nie := {a = 0.0, t = 0.0}; var lo := 9.0; var sturz := 0
	for v in [0, 8, 15, 25]:
		mount("serie", bk); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.0, hinten = "nie", dauer = 3.0}); nie.a = maxf(nie.a, r.max); nie.t = maxf(nie.t, r.bmax)
		mount("serie", bk); await place(0, 0); r = await ablauf({v0 = v, halten = 0.0, hinten = "halten", dauer = 3.0}); lo = minf(lo, r.max); if r.sturz: sturz += 1
	ok("%s Serie, nur Gas: Vorderrad bleibt unten" % bk, deg(nie.a) <= 20.0 and nie.t <= 1.2, "hoechstens %.0f°, %.1f s" % [deg(nie.a), nie.t])
	ok("%s Serie, Gas + Gewicht mit Gefuehl: hebt ab, kein Sturz" % bk, deg(lo) >= 25.0 and sturz == 0, "mindestens %.0f°, Stuerze %d" % [deg(lo), sturz])
func t_serie_mit() -> void:
	for bk in (str(args.moped).split(",") if args.has("moped") else game.catalog.bikes):
		var auf := func(): mount("serie", bk); await place(0, 0)
		var o := await zehn(auf, 35.0); ok("%s Serie, Kupplung + Gewicht" % bk, o.hoch >= 9 and o.lang >= 9 and o.sturz == 0, kurz(o))
		o = await zehn(auf, 28.0, "nie"); ok("%s Serie, nur Kupplung (28°)" % bk, o.hoch >= 9 and o.sturz == 0, kurz(o))
		o = await zehn(auf, 35.0, "immer")
		if game.elektrisch(bk): ok("%s Serie, Gewicht bleibt gedrueckt: kippt wie jeder starke Motor" % bk, o.sturz >= 8, kurz(o))
		else: ok("%s Serie, Gewicht bleibt gedrueckt: kein Ueberschlag" % bk, o.sturz == 0, kurz(o))

## Nur kurz getippt: Serie hebt nichts, starke Motoren schon
func t_tipper() -> void:
	for bk in game.catalog.bikes:
		var m := 0.0
		for v in [0, 15, 30]:
			for h in [0.08, 0.13, 0.18]: mount("serie", bk); await place(0, 0); var r := await ablauf({v0 = v, halten = h, hinten = "nie", dauer = 1.5}); m = maxf(m, deg(r.max))
		ok("%s Serie, Tipper unter 0,2 s hebt nichts" % bk, m < 14.0, "hoechstens %.0f°" % m)
	for k in ["neunz", "ende"]:
		var lo := 99.0
		for v in [8, 15, 30]: mount(k); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.22, hinten = "nie", dauer = 1.5}); lo = minf(lo, deg(r.max))
		ok("%s: kurzer Tipper reicht" % k, lo > 28.0, "mindestens %.0f°" % lo)

## Stoppie = Kupplung + Bremse. o: v km/h, k = Kupplung mit, lang = so lange bremsen (s)
func stoppie(v: float, k := true, lang := 9.0, gas_danach := false) -> Dictionary:
	launch(v / 3.6); b.drive = {gas = 0.3}; await warte(0.4); var o := {a = 0.0, ab = 9.0, t = 0.0, setzt = 0.0, sturz = "", hoch = 0.0}
	await sim(6.0, func(t):
		var an: bool = t < lang and b._v.length() > 0.3
		b.drive = {bremse = 1.0 if an else 0.0, kupplung = 1.0 if k and t < lang else 0.0, gas = 1.0 if gas_danach and not an else 0.0}
		o.a = minf(o.a, b.st.pitch); if b.st.stoppie: o.ab = minf(o.ab, t); o.t += 1.0 / HZ
		if o.t > 0.1 and b.wr.contact: o.setzt = maxf(o.setzt, b.wr.pen)
		if not an: o.hoch = maxf(o.hoch, b.st.pitch)
		if b.st.crashed: o.sturz = b.crash.reason
		return b.st.crashed or b._v.length() < 0.2 and not gas_danach)
	return o
func t_stoppie_alle() -> void:
	for x in ["serie", "ende"]:
		for bk in (game.catalog.bikes if x == "serie" else ["s51"]):
			var gut := true; var info := ""
			for v in [22, 35, 50]:
				mount(x, bk); await place(0, 0); var o := await stoppie(v); gut = gut and o.sturz == "" and o.ab <= 0.5 and deg(o.a) < -13.0 and deg(o.a) > -48.0
				info += "%d km/h: %.0f°, oben nach %.2f s, %.1f s lang%s  " % [v, deg(o.a), o.ab, o.t, " STURZ " + o.sturz if o.sturz else ""]
			ok("%s %s Stoppie" % [bk, x], gut, info)
	mount("serie"); await place(0, 0); var nur := await stoppie(50, false); ok("Bremse allein: kein Stoppie, kein Sturz", nur.sturz == "" and deg(nur.a) > -8.0 and nur.t < 0.05, "%.0f°" % deg(nur.a))
	for h in [1.0, 0.6]: mount("serie", "s51", h); await place(0, 0); var o := await stoppie(60); ok("Fahrhilfe %.1f: nie ueber den Lenker" % h, o.sturz == "", "%.0f°" % deg(o.a))
	mount("serie", "s51", 0.0); await place(0, 0); var ohne := await stoppie(60); ok("Ohne Fahrhilfe: wer nicht loslaesst, fliegt ueber den Lenker", ohne.sturz != "", "%.0f°, %s" % [deg(ohne.a), ohne.sturz])
	mount("serie", "s51", 0.0); await place(0, 0); ohne = await stoppie(45, true, 0.45); ok("Ohne Fahrhilfe: rechtzeitig losgelassen geht gut", ohne.sturz == "" and deg(ohne.a) < -8.0, "%.0f°" % deg(ohne.a))
	for lang in [0.5, 1.0]: mount("serie"); await place(0, 0); var o := await stoppie(45, true, lang, true); ok("Nach %.1f s Stoppie sofort Vollgas: kein ungewollter Wheelie" % lang, o.sturz == "" and deg(o.hoch) < 14.0, "%.0f° vorn hoch" % deg(o.hoch))

## Im Wheelie: Gas haelt, Gas weg senkt, S landet sanft, Lenken wirkt sanft
func t_bedienen() -> void:
	for x in [["serie", 0.6], ["serie", 1.0], ["neunz", 0.6], ["ende", 1.0]]:
		for wie in ["gas", "weg", "bremse", "lenk"]:
			mount(x[0], "s51", x[1]); await place(0, 0); var o := {t = 0.0, runter = 9.0, hart = 0.0, sturz = false, gier = 0.0, lean = 0.0, oben = false}
			launch(12 / 3.6); var h: float = 0.6 if x[0] == "serie" else 0.3
			await sim(h + 4.6, func(t):
				var n: float = t - h; var d := {gas = 1.0, kupplung = 1.0 if t < h else 0.0}
				if n > 1.2:
					if wie == "weg" or wie == "bremse": d.gas = 0.0
					if wie == "bremse": d.bremse = 1.0
					if wie == "lenk": d.lenk = 1.0
					if b.st.pitch < 0.06 and o.runter > 8.0: o.runter = n - 1.2
					o.hart = maxf(o.hart, b.wf.pen); o.gier = maxf(o.gier, absf(b._w.y)); o.lean = maxf(o.lean, absf(b.st.lean))
				b.drive = d
				if n > 0.0 and b.st.wheelie: o.t += 1.0 / HZ
				o.sturz = b.st.crashed; return b.st.crashed)
			var gut: bool = not o.sturz
			match wie:
				"gas": gut = gut and o.t > 3.0
				"weg": gut = gut and o.runter > 0.25 and o.runter < 2.0
				"bremse": gut = gut and o.runter < 0.7
				"lenk": gut = gut and o.t > 3.0 and o.gier < 1.1 and o.lean < 0.5
			ok("%s, Fahrhilfe %.1f, %s" % [x[0], x[1], {gas = "Gas haelt", weg = "Gas weg senkt", bremse = "S landet sanft", lenk = "Lenken oben"}[wie]], gut, "%.1f s oben%s, Drehung %.0f°/s, Schraeglage %.0f°%s" % [o.t, ", unten nach %.2f s" % o.runter if o.runter < 9.0 else "", deg(o.gier), deg(o.lean), " STURZ" if o.sturz else ""])

## Mittlere Bauten: Gas + Gewicht reicht im 1. Gang, mit Kupplung auch im 2. (und 3.) Gang
func t_mittel() -> void:
	for k in ["siebz", "neunz"]:
		var m := {a = 9.0, n = 0.0, t = 9.0}
		for v in [0, 8, 15]:
			mount(k); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.0, dauer = 3.6}); m.a = minf(m.a, r.max); m.t = minf(m.t, r.bmax)
			mount(k); await place(0, 0); r = await ablauf({v0 = v, halten = 0.0, hinten = "nie", dauer = 3.6}); m.n = maxf(m.n, r.max)
		ok("%s Gas + Gewicht reicht" % k, deg(m.a) >= 30.0 and m.t >= 2.0, "mindestens %.0f°, %.1f s; nur Gas %.0f°" % [deg(m.a), m.t, deg(m.n)])
		var auf := func(): mount(k); await place(0, 0)
		var o := await zehn(auf, 35.0); ok("%s mit Kupplung" % k, o.hoch >= 9 and o.lang >= 9 and o.sturz == 0, kurz(o))
	for x in [["siebz", 2, 28.0], ["neunz", 2, 30.0], ["neunz", 3, 45.0], ["ende", 3, 60.0]]:                    # Gang fest: Handschaltung
		mount(x[0], "s51", 0.6, false); await place(0, 0); launch(x[2] / 3.6); b.motor.gear = x[1]; b.motor.w = x[2] / 3.6 / b.wr.R * b.motor.gears[x[1]]
		var r := await ablauf({halten = 0.4, dauer = 3.6}); ok("%s im %d. Gang bei %.0f km/h mit Kupplung" % [x[0], x[1], x[2]], deg(r.max) >= 30.0 and r.bmax >= 1.0 and not r.sturz, zeile(r))
## Alle Mopeds: 60er mit Sportteilen (unter 8 PS) huepft ohne Kupplung nur kurz, 70er geht mit Gas + Gewicht, Endausbau mit Gas allein. Der Pruefstand sagt dasselbe
func t_stufen() -> void:
	const S60 := ["zyl_60", "ver_19", "luf_sport", "aus_sport", "zue_elek"]
	for x in [["s60", "immer", 0], ["siebz", "immer", 1], ["ende", "nie", 2]]:
		for bk in game.catalog.bikes:
			if game.catalog.bikes[bk].has("klein_kmh"): continue                    # Beta und E Ride haben eigene Teile, siehe unten
			var lo := 9.0; var hi := 0.0; var lang := 0.0; var kurz_ := 9.0; var stufe := -1
			for v in [0, 8, 15, 22]:
				var c := mount("serie" if x[0] == "s60" else x[0], bk)
				if x[0] == "s60": for id in S60: c.parts[game.part(id).slot] = id
				if x[0] == "s60": b.setup(c); b.assist = 0.6; b.motor.auto = true
				stufe = Dyno.wheelie_stufe(c); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.0, hinten = x[1], dauer = 3.6}); lo = minf(lo, r.max); hi = maxf(hi, r.max); lang = maxf(lang, r.bmax); kurz_ = minf(kurz_, r.bmax)
			ok("%s %s, %s" % [bk, x[0], ["ohne Kupplung nur ein Huepfer", "Gas + Gewicht reicht", "Gas allein reicht"][x[2]]], stufe == x[2] and ((deg(hi) <= 25.0 and lang <= 1.7) if x[2] == 0 else (deg(lo) >= 30.0 and kurz_ >= 1.5)), "%.0f bis %.0f°, %.1f bis %.1f s, Pruefstand Stufe %d" % [deg(lo), deg(hi), kurz_, lang, stufe])
	var U: GDScript = load("res://scripts/ui/umbau.gd")
	for x in [["schneller", "immer", 0, 0.0], ["wheelie", "nie", 2, 0.0], ["wheelie", "nie", 3, 0.4]]:                    # Beta mit ihren eigenen Paketen aus der Garage
		var lo := 9.0; var hi := 0.0; var stufe := -1
		for v in ([22, 30] if x[2] == 3 else [0, 8, 15]):                             # Gas allein: untere Gaenge. Darueber mit Kupplung
			var c := mount("serie", "beta"); for id: String in U.paket("beta", x[0]): c.parts[game.part(id).slot] = id
			b.setup(c); b.assist = 0.6; b.motor.auto = true; stufe = Dyno.wheelie_stufe(c); await place(0, 0); var r := await ablauf({v0 = v, halten = x[3], hinten = x[1], dauer = 3.6}); lo = minf(lo, r.max); hi = maxf(hi, r.max)
		ok("beta Paket %s, %s" % [x[0], ["ohne Kupplung hoechstens Gas + Gewicht", "", "Gas allein reicht bis 15 km/h", "mit Kupplung bei 22 und 30 km/h"][x[2]]], stufe < 2 if x[2] == 0 else stufe == 2 and deg(lo) >= 30.0, "%.0f bis %.0f°, Pruefstand Stufe %d" % [deg(lo), deg(hi), stufe])
## Automatik legt bei jedem Tempo den richtigen Gang fuer den Kupplungs-Wheelie ein
func t_gangwahl() -> void:
	for bk in game.catalog.bikes:
		var lo := 99.0; var info := ""
		for v in range(15, 31 if game.catalog.bikes[bk].has("klein_kmh") and not game.elektrisch(bk) else 43, 3):      # gedrosselte Beta: ab 33 km/h dreht sie schon fast am Begrenzer
			mount("serie", bk); await place(0, 0); launch(v / 3.6); b.drive = {gas = 1.0}; await warte(0.4); var r := await ablauf({halten = 0.3, dauer = 2.0, gas_vor = 0.1}); lo = minf(lo, deg(r.max)); info += "%d:%.0f°(%d) " % [v, deg(r.max), r.gang]
		ok("%s Serie, Popp bei 15 km/h bis fast Endtempo" % bk, lo >= 30.0, info)

## Voll getunt: Gas allein reicht. Kupplung + Gas + Gewicht stehen lassen = Ueberschlag, rechtzeitig loslassen = keiner
func t_voll() -> void:
	var m := {a = 9.0, x = 0.0, lang = 0.0}
	for v in [0, 8, 15, 25, 35]: mount("ende"); await place(0, 0); var r := await ablauf({v0 = v, halten = 0.0, hinten = "nie", dauer = 6.0}); m.a = minf(m.a, r.max); m.x = maxf(m.x, r.max); m.lang = maxf(m.lang, r.bmax)
	ok("ende: Gas allein reicht", deg(m.a) >= 25.0 and deg(m.x) < 48.0, "%.0f bis %.0f°, laengstens %.1f s" % [deg(m.a), deg(m.x), m.lang])
	mount("ende"); await place(0, 0); b.drive = {gas = 1.0, hinten = -0.6}; var f := {p = 0.0}; await sim(4.0, func(_t): f.p = maxf(f.p, b.st.pitch); return false); ok("ende: nach vorn gelehnt bleibt er unten", deg(f.p) < 14.0, "%.0f°" % deg(f.p))
	mount("ende"); await place(0, 0); f.p = 0.0; b.drive = {gas = 0.5}; await sim(6.0, func(_t): f.p = maxf(f.p, b.st.pitch); return false); ok("ende: halbes Gas ist harmlos", deg(f.p) < 14.0, "%.0f°" % deg(f.p))
	var auf := func(): mount("ende"); await place(0, 0)
	var o := await zehn(auf, 35.0); ok("ende: Kupplung, rechtzeitig losgelassen", o.sturz <= 1 and o.hoch >= 9, kurz(o))
	o = await zehn(auf, 35.0, "immer"); ok("ende: Kupplung + Gas + Gewicht stehen lassen kippt", o.sturz >= 8, kurz(o))
	o = await zehn(auf, 35.0, "nie"); ok("ende: Kupplung ohne Gewicht", o.sturz == 0 and o.hoch >= 9, kurz(o))
const KURZ := [[0, 0.5, 0.0], [0, 0.8, 0.1], [8, 0.5, 0.1], [8, 0.8, 0.0], [15, 0.6, 0.1]]
## Berg, Wiese, Regen
func t_lage() -> void:
	var o := await zehn(func(): mount("serie"); await place(450, -44, 0.0, 1.5), 25.0, "halten", 0.0, [KURZ[0], KURZ[1], KURZ[2]]); ok("Serie bergauf 12° (kommt kurz hoch)", o.hoch == 3 and o.sturz == 0, kurz(o))
	o = await zehn(func(): mount("serie"); await place(450, -76, PI, 8.3), 25.0, "halten", 0.0, [KURZ[0], KURZ[1], KURZ[2]]); ok("Serie bergab 12°", o.sturz == 0, kurz(o))
	o = await zehn(func(): mount("serie"); await place(370, -4, 0.0, 0.3), 20.0, "halten", 0.0, KURZ); ok("Serie Wiese: geht, kein Sturz", o.sturz == 0, kurz(o))
	game.state.weather = "regen"; o = await zehn(func(): mount("serie"); await place(0, 0); b.wet = 1.0, 20.0, "halten", 0.0, KURZ); ok("Serie Regen: kein Sturz", o.sturz == 0, kurz(o))
	o = await zehn(func(): mount("ende"); await place(0, 0); b.wet = 1.0, 20.0, "halten", 0.0, KURZ); ok("ende Regen: hoechstens 1 Sturz", o.sturz <= 1, kurz(o)); game.state.weather = "klar"; b.wet = 0.0
	o = await zehn(func(): mount("serie", "s51", 0.0); await place(0, 0), 20.0, "halten", 0.0, KURZ); ok("Serie ohne Fahrhilfe: kein Sturz bei Gefuehl", o.sturz <= 1, kurz(o))
	o = await zehn(func(): mount("serie", "s51", 1.0); await place(0, 0), 35.0, "halten", 0.0, KURZ); ok("Serie mit voller Fahrhilfe", o.hoch >= 4 and o.sturz == 0, kurz(o))

func warte(sec: float) -> void: await sim(sec, func(_t): return false)
func rufe() -> Array: return events.filter(func(e): return e[0] == "toast")
func horche() -> void: events.clear(); if not has_meta("horcht"): set_meta("horcht", true); root.get_node("Events").toast.connect(func(a, c = "", d = ""): events.append(["toast", str(a), str(c), str(d)]))
func taste(a: String, an: bool) -> void:
	if an: Input.action_press(a)
	else: Input.action_release(a)
## Automatik: schaltet beim Wheelie und bei gezogener Kupplung nie, pendelt nicht, schaltet bei Bedarf runter
func t_automatik() -> void:
	for k in ["serie", "neunz", "ende"]:
		mount(k); await place(0, 0); var m := {n = 0, ab = 0, g = 0, war = false}
		var f := func():
			if b.st.wheelie and m.war and b.motor.gear != m.g: m.n += 1; m.ab += int(b.motor.gear < m.g)
			m.war = b.st.wheelie; m.g = b.motor.gear
		physics_frame.connect(f); var r := await ablauf({v0 = 15.0, halten = 0.5, dauer = 4.0}); physics_frame.disconnect(f); ok("%s: im Wheelie schaltet er hoechstens hoch, wenn der Motor ausgedreht ist" % k, m.n <= 1 and m.ab == 0 and r.bmax > 2.0, "%d-mal, %s" % [m.n, zeile(r)])
		mount(k); await place(0, 0); launch(30 / 3.6); b.drive = {gas = 0.4}; await warte(1.0); b.drive = {gas = 0.6, kupplung = 1.0}; await warte(0.3); var g0: int = b.motor.gear; var n := [0]
		await sim(1.2, func(_t): n[0] += int(b.motor.gear != g0); return false); ok("%s: gezogene Kupplung, Gang bleibt" % k, n[0] == 0, "Gang %d" % g0)
		for gas in [0.35, 0.6, 1.0]:
			mount(k); await place(0, 3900); b.drive = {gas = gas, hinten = -0.5}; var o := {auf = 0, ab = 0, g = 1}
			await sim(28.0, func(_t):
				var g: int = b.motor.gear; o.auf += int(g > o.g); o.ab += int(g < o.g); o.g = g
				return false)
			ok("%s: Gas %.0f %%, kein Pendeln" % [k, gas * 100], o.ab == 0 and o.auf <= 4, "%d hoch, %d runter, Gang %d, %.0f km/h" % [o.auf, o.ab, o.g, kmh()])
	mount("siebz"); await place(0, 0); launch(45 / 3.6); b.drive = {gas = 0.3}; await warte(3.0); var g1: int = b.motor.gear; b.drive = {gas = 1.0}; await warte(0.8); var g2: int = b.motor.gear; b.drive = {gas = 1.0, hinten = 1.0}; await warte(0.6)
	ok("Kickdown", g2 <= g1 and b.motor.gear <= g2 and (g2 < g1 or b.motor.gear < g1), "Gang %d -> %d (Vollgas) -> %d (Gewicht hinten)" % [g1, g2, b.motor.gear])
	mount("serie"); await place(450, -44, 0.0, 1.5); b.drive = {gas = 1.0}; var h := {n = 0, g = 1}; var z: float = b.global_position.z
	await sim(5.0, func(_t): h.n += int(b.motor.gear != h.g); h.g = b.motor.gear; return b.global_position.z < -76.0); ok("Anfahren am Berg ohne Pendeln", h.n <= 1 and z - b.global_position.z > 6.0, "%.0f m, %d Schaltvorgaenge" % [z - b.global_position.z, h.n])
	mount("serie"); await place(0, 0); b.motor.seit_knall = 99.0; await sim(1.2, func(t): b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.6 else 0.0}; return b.motor.seit_knall < 0.02); var k0: float = b.st.clutch_kick; await warte(0.45); ok("clutch_kick klingt ab", k0 > 0.4 and b.st.clutch_kick <= 0.01, "%.2f -> %.2f" % [k0, b.st.clutch_kick])

## Handschaltung, echte Kupplung, Abwuergen, Umschalten per Taste, Lernhinweis
func t_modus() -> void:
	horche(); var datei: String = game.SETTINGS; var alt := FileAccess.get_file_as_string(datei) if FileAccess.file_exists(datei) else ""; crash_frei()
	mount("serie", "s51", 0.6, false); b.motor.echt = false; await place(0, 0); b.drive = {gas = 1.0}; var hint := {frueh = 0.0, max = 0.0}
	await sim(7.0, func(_t):
		hint.max = maxf(hint.max, b.st.shift_hint)
		if b.st.rpm < b.motor.n_peak * 0.85: hint.frueh = maxf(hint.frueh, b.st.shift_hint)
		return false)
	ok("Hand: Gang bleibt, Blitz kommt", b.motor.gear == 1 and hint.max > 0.9 and hint.frueh < 0.01, "Gang %d, Blitz %.2f, vorher %.2f, %.0f km/h" % [b.motor.gear, hint.max, hint.frueh, kmh()])
	b.motor.shift(1); await warte(0.6); ok("Hand: schalten ohne Kupplung geht (Halbautomatik)", b.motor.gear == 2 and b.st.shift_hint < 0.5)
	var o := await zehn(func(): mount("serie", "s51", 0.6, false); await place(0, 0), 35.0, "halten", 0.0, KURZ); ok("Hand: Kupplungs-Wheelie gleich gut", o.hoch >= 4 and o.sturz == 0, kurz(o))
	# echte Kupplung
	mount("serie", "s51", 0.6, false); b.motor.echt = true; await place(0, 0); b.motor.gear = 1; launch(25 / 3.6); b.drive = {gas = 0.5}; await warte(0.6); var g: int = b.motor.gear; b.motor.shift(1); await warte(0.4)
	var ohne: bool = b.motor.gear == g; b.drive = {gas = 0.2, kupplung = 1.0}; await warte(0.2); b.motor.shift(1); await warte(0.4); ok("Echt: nur mit Kupplung", ohne and b.motor.gear == g + 1, "Gang %d -> %d" % [g, b.motor.gear])
	await place(0, 0); b.motor.echt = true; b.drive = {kupplung = 1.0}; await warte(0.4); b.motor.gear = 1; events.clear(); b.drive = {gas = 0.0}; await warte(0.8)
	ok("Echt: ohne Gas einkuppeln wuergt ab", b.motor.aus and not b.st.engine_on and rufe().size() == 1, str(rufe())); b.drive = {gas = 0.6}; await warte(1.5); ok("bleibt aus ohne Kupplung", b.motor.aus and kmh() < 5.0)
	b.drive = {kupplung = 1.0, gas = 0.6}; var t := await sim(3.0, func(_t): return not b.motor.aus); await warte(0.3); ok("Antreten mit Kupplung + Gas", t < 1.2 and b.st.engine_on and b.st.rpm > 1200, "%.2f s, %d U/min" % [t, b.st.rpm])
	b.drive = {gas = 0.8}; await warte(3.0); ok("Echt: faehrt danach los", kmh() > 8.0 and not b.motor.aus and not b.st.crashed, "%.0f km/h" % kmh())
	await place(0, 0); b.motor.echt = true; b.motor.gear = 1; b.drive = {kupplung = 1.0}; await warte(0.3); b.drive = {gas = 0.0}; await warte(0.6); var aus: bool = b.motor.aus; b.motor.auto = true; b.drive = {gas = 0.6}; await warte(1.6); ok("Automatik an: springt von selbst wieder an", aus and not b.motor.aus and kmh() > 2.0)
	# Tasten
	mount("serie"); await place(0, 0); b.drive = {}; b.input_enabled = true; game.settings.kupplung_echt = false; game.settings.auto_shift = true; await warte(0.6); events.clear(); var auto0: bool = b.motor.auto
	taste("schaltmodus", true); await warte(0.05); taste("schaltmodus", false); await warte(0.3); ok("Taste schaltmodus", auto0 and not b.motor.auto and not game.settings.auto_shift and rufe().size() == 1, str(rufe()))
	b.motor.gear = 2; await warte(0.3); events.clear(); taste("hoch", true); await warte(0.05); taste("hoch", false); taste("runter", true); await warte(0.05); taste("runter", false); await warte(0.6); ok("Tastatur: schnell hoch und runter schaltet nur", not b.motor.auto and rufe().is_empty() and b.motor.gear == 2, "Gang %d" % b.motor.gear)
	pad(13, true); await warte(0.05); pad(14, true); await warte(0.05); pad(13, false); pad(14, false); await warte(0.6); ok("Pad: runter + hoch zusammen = umschalten, Gang bleibt", b.motor.auto and rufe().size() == 1, "%s, Gang %d" % [rufe(), b.motor.gear])
	# Lernhinweis: hoechstens dreimal, nur schwaches Moped, nicht im Alltag
	game.state.erase("lern"); mount("ende"); await place(0, 0); events.clear(); b.drive = {gas = 1.0, hinten = 1.0}; await sim(2.0, func(_t): return b.st.crashed); var stark := rufe().size()
	mount("serie"); await place(0, 0); events.clear(); b.drive = {gas = 1.0}; await warte(3.0); var normal := rufe().size()
	for i in 5: await place(0, 0); b._lern_pause = 0.0; b.drive = {gas = 1.0, hinten = 1.0}; await warte(2.5); if args.has("lang"): print("     ", game.state.get("lern"), " ", rufe().size(), " t ", b._lern_t, " pause ", b._lern_pause, " seit ", b.motor.seit_knall, " kraft ", b.kraft, " held ", b._held, " v ", b.st.speed, " art ", b.st.wheelie_art)
	ok("Lernhinweis dreimal", stark == 0 and normal == 0 and rufe().size() == 3, "%d stark, %d normal, %d-mal, %s" % [stark, normal, rufe().size(), rufe().slice(0, 1)])
	game.state.erase("lern"); b._kann = ""; await place(0, 0); events.clear(); await ablauf({halten = 0.4, dauer = 3.0}); b._lern_pause = 0.0; await place(0, 0); b.drive = {gas = 1.0, hinten = 1.0}; await warte(2.5); ok("Wer es kann, bekommt keinen Hinweis", rufe().is_empty(), str(rufe()))
	if alt != "": var fa := FileAccess.open(datei, FileAccess.WRITE); fa.store_string(alt); fa.close()
	elif FileAccess.file_exists(datei): DirAccess.remove_absolute(datei)
func pad(i: int, an: bool) -> void: var e := InputEventJoypadButton.new(); e.button_index = i as JoyButton; e.device = 0; e.pressed = an; Input.parse_input_event(e)
## Echte Kupplung: Anfahren mit gehaltenem Gewicht, im Stand einschalten, Gas im Leerlauf. Dazu: Der Wheelie aus dem Stand zaehlt ohne Luecke
func t_echt() -> void:
	horche(); crash_frei(); game.player = b
	for bk in ["s51", "star", "schwalbe", "sr50"]:
		for halt in [0.5, 4.0]:
			mount("serie", bk, 0.6, false); b.motor.echt = true; await place(0, 0); b.motor.echt = true; b.motor.gear = 1; b.drive = {kupplung = 1.0}; await warte(0.3); var m := {p = 0.0, sturz = false, luecken = 0, an = false, boden = 0.0}
			await sim(4.5, func(t):
				b.drive = {gas = 1.0, kupplung = 1.0 if t < 0.5 else 0.0, hinten = 1.0 if t >= 0.5 and t < 0.5 + halt else 0.0}; m.p = maxf(m.p, b.st.pitch); m.sturz = m.sturz or b.st.crashed
				if b.wf.contact: m.boden = t
				if m.an and not b.st.wheelie and t - m.boden > 0.12 and b.st.pitch > 0.15: m.luecken += 1
				m.an = b.st.wheelie; return b.st.crashed)
			ok("%s echte Kupplung, Gewicht %.1f s gehalten" % [bk, halt], not m.sturz and deg(m.p) > 30.0 and deg(m.p) < 62.0 and m.luecken == 0, "%.0f°, Anzeige setzt %d-mal aus" % [deg(m.p), m.luecken])
	# im Stand einschalten: Leerlauf statt abwuergen. Gas im Leerlauf: Hinweis
	mount("serie", "s51", 0.6, false); await place(0, 0); b.drive = {}; b.input_enabled = true; await warte(0.4); events.clear(); game.settings.kupplung_echt = true; await warte(1.2)
	ok("Echt im Stand eingeschaltet: laeuft weiter im Leerlauf", b.motor.gear == 0 and not b.motor.aus and rufe().is_empty(), "Gang %d %s" % [b.motor.gear, rufe()])
	taste("gas", true); await warte(1.6); taste("gas", false); ok("Gas im Leerlauf: Hinweis, Moped steht", rufe().size() == 1 and str(rufe()[0][1]) == "Leerlauf" and kmh() < 1.5, "%s %.1f km/h" % [rufe(), kmh()]); game.settings.kupplung_echt = false
	# Kupplung nur am Pad belegt: im Hinweis steht der Pad-Knopf, nie ein Strich
	var Eingabe: GDScript = load("res://scripts/core/input_setup.gd"); game.settings.keys = {kupplung = ["joy:9"]}; Eingabe.setup(); var n: String = Eingabe.label("kupplung"); var leer: String = Eingabe.belegt("kupplung"); game.settings.keys = {}; Eingabe.setup()
	ok("Hinweis nennt immer eine Taste", n == "LB" and leer == "–" and Eingabe.label("kupplung") == "Umschalt" and Eingabe.label("gewicht_hinten") == "Strg" and Eingabe.label("gewicht_vorn") == "C", "%s / %s" % [n, leer])
func crash_frei() -> void: b.drive = {gas = 0.0}; game.player = b

## Dyno sagt dasselbe wie die Fahrphysik
func t_dyno() -> void:
	var texte := {}
	for k in SETS:
		var c := mount(k); var st: int = Dyno.wheelie_stufe(c); var a := []
		for weg in ["nie", "halten"]: mount(k); await place(0, 0); var r := await ablauf({v0 = 8, halten = 0.0, hinten = weg, dauer = 3.0}); a.append(r.max)
		var ist := 2 if deg(a[0]) > 20.0 else (1 if deg(a[1]) > 25.0 else 0); texte[Dyno.wheelie_art(c)] = true
		ok("%s: %s" % [k, Dyno.wheelie_art(c)], ist == st, "Kennzahl %.2f (Physik %.2f), nur Gas %.0f°, mit Gewicht %.0f°" % [Dyno.hebt(c), Motor.hebt(b.p, b.motor.nm_peak, b.motor.gears[1], b.M, b.com0.y, b.com0.z), deg(a[0]), deg(a[1])])
	for x in [["siebz", "schwalbe"], ["siebz", "habicht"], ["neunz", "schwalbe"], ["neunz", "sr50"]]:
		var c := mount(x[0], x[1]); var st: int = Dyno.wheelie_stufe(c); await place(0, 0); var r := await ablauf({v0 = 8, halten = 0.0, hinten = "halten", dauer = 3.0})
		ok("%s %s: %s" % [x[1], x[0], Dyno.wheelie_art(c)], (deg(r.max) > 25.0) == (st >= 1), "Kennzahl %.2f, mit Gewicht %.0f°" % [Dyno.hebt(c), deg(r.max)])
	for bk in game.catalog.bikes: ok("%s Serie" % bk, Dyno.wheelie_stufe(game.stock_config(bk)) == (1 if game.elektrisch(bk) else 0), "%.2f" % Dyno.hebt(game.stock_config(bk)))
	ok("drei Texte", texte.size() == 3)

func zeile(r: Dictionary) -> String: return "max %3.0f° nach %.2f s, am Stueck %.1f s, Drehzahl %5d, %2.0f -> %2.0f km/h, Gang %d, Schlupf %.1f%s" % [deg(r.max), r.tmax, r.bmax, r.rpm, r.v, r.v1, r.gang, r.slip, "  STURZ " + b.crash.reason if r.sturz else ""]

## Heutige Physik ausmessen: je Ausbau und Tempo ohne / mit Kupplung, ohne / mit Gewicht hinten
func t_messen() -> void:
	for k in str(args.get("set", "serie,sport,siebz,ende")).split(","):
		print("  --- ", k)
		for v in [0, 8, 15, 25]:
			for h in str(args.get("hinten", "nie,halten")).split(","):
				for halt in ([0.0, 0.2, 0.6] if not args.has("halten") else [float(args.halten)]):
					mount(k); await place(0, 0); var r := await ablauf({v0 = v, halten = halt, hinten = h, dauer = 3.0})
					print("  %-6s %2d km/h  Kupplung %.1f s  Gewicht %-6s  %s" % [k, v, halt, h, zeile(r)])

## Zeitverlauf: --only=spur1 --set=serie --v=8 --halten=0.5 --hinten=halten
func t_spur1() -> void:
	mount(str(args.get("set", "serie")), str(args.get("moped", "s51"))); await place(0, 0); var i := [0]; var f := func():
		i[0] += 1
		if i[0] % int(args.get("n", "6")) == 1: print("%5.2f v%5.1f pitch%6.1f q%6.2f bal%5.1f rpm%6d g%d cl%.2f cap%5.1f Nh%5d Nv%4d Fx%5d slip%5.2f gas%.2f zug%.2f lehn%5.2f" % [i[0] / HZ, kmh(), deg(b.st.pitch), b._w.dot(b._B.x), deg(b.pitch_bal), b.st.rpm, b.st.gear, b.st.clutch, b.motor.clutch_cap, b.wr.N, b.wf.N, b.wr.Fx, b.wr.slip, b.motor.throttle, b._pull, b._lean_z])
	physics_frame.connect(f)
	var r := await ablauf({v0 = float(args.get("v", "0")), halten = float(args.get("halten", "0.5")), gas_vor = float(args.get("vor", "0")), hinten = str(args.get("hinten", "halten")), dauer = float(args.get("dauer", "3"))})
	physics_frame.disconnect(f); print("  ", zeile(r))

## Kennzahl "hebt" je Gang fuer alle Ausbauten und Serien-Mopeds
func t_kraft() -> void:
	for k in SETS:
		mount(k); var a := []
		for g in range(1, b.motor.gears.size()): b.motor.gear = g; a.append(snappedf(Motor.hebt(b.p, b.motor.nm_peak, b.motor.gears[g], b.M, b.com0.y, b.com0.z), 0.01))
		print("  %-7s hebt %s  %.1f PS" % [k, a, b.motor.ps_peak])
	for bk in game.catalog.bikes: mount("serie", bk); b.motor.gear = 1; print("  Serie %-9s hebt %.2f  %.1f PS  h/b %.3f" % [bk, Dyno.hebt(b.cfg), b.motor.ps_peak, b.com0.y / (float(b.p.radstand) * 0.5 - b.com0.z)])

## Zeitverlauf der Laengsfahrt: laeuft der Endausbau geradeaus? (--set, --hinten=Zahl)
func t_gerade_spur() -> void:
	mount(str(args.get("set", "ende"))); await place(0, 3900); b.drive = {gas = 1.0, hinten = float(args.get("lehn", "-0.6"))}; var i := [0]
	await sim(30.0, func(t):
		i[0] += 1
		if i[0] % 180 == 1: print("  %5.1f v %5.1f pitch %5.1f x %7.2f g%d roll %5.1f gier %6.2f Nv %4.0f gas_hoch %.1f" % [t, kmh(), deg(b.st.pitch), b.global_position.x, b.st.gear, deg(b.st.lean), deg(b.global_rotation.y), b.wf.N, b._gas_hoch])
		return false)

## Gleicher Halb-Ausbau auf S51 und Schwalbe: wer steigt williger?
func t_willig() -> void:
	for bk in ["s51", "schwalbe"]:
		for v in [15, 20, 25]:
			mount("siebz", bk); await place(0, 0); launch(v / 3.6); var o := {s = 0.0, t30 = 9.0}
			await sim(2.5, func(t): b.drive = {gas = 1.0, hinten = 1.0 if t > 0.25 else 0.0}; o.s = maxf(o.s, b.st.pitch) if t < 1.6 else o.s; o.t30 = minf(o.t30, t) if deg(b.st.pitch) > 25.0 else o.t30; return b.st.crashed)
			print("  %-9s %d km/h  nach 1,6 s %.0f°, 25° nach %.2f s, hebt %.2f, Gang %d" % [bk, v, deg(o.s), o.t30, b.kraft, b.motor.gear])

## Zeitverlauf Gas + Gewicht bei 20 km/h mit dem Halb-Ausbau aus test_katalog
func t_halb() -> void:
	const H := ["zyl_70", "ver_21", "luf_sport", "aus_reso", "krm_32", "zue_vape", "kol_einring", "kup_5", "kw_verst", "mem_gfk", "geh_ueber", "ket_verst", "bre_scheibe", "rei_sport"]
	for bk in ["s51", "schwalbe"]:
		var c: Dictionary = game.stock_config(bk); for id in H: if not game.part(id).is_empty(): c.parts[game.part(id).slot] = id
		b.setup(c); b.assist = 0.6; b.motor.auto = true; await place(0, 0); launch(20 / 3.6); var i := [0]
		await sim(1.6, func(t):
			b.drive = {gas = 1.0, hinten = 1.0 if t > 0.25 else 0.0}; i[0] += 1
			if i[0] % 16 == 1: print("  %-9s %.2f v %.1f pitch %5.1f q %5.2f rpm %5d g%d cl %.2f Fx %5d gas %.2f lehn %.2f knall %.2f seit %.1f kraft %.2f" % [bk, t, kmh(), deg(b.st.pitch), b._w.dot(b._B.x), b.st.rpm, b.st.gear, b.st.clutch, b.wr.Fx, b.motor.throttle, b._lean_z, b.motor.get("knall") if b.motor.get("knall") != null else 0.0, b.motor.get("seit_knall") if b.motor.get("seit_knall") != null else 0.0, b.get("kraft") if b.get("kraft") != null else 0.0])
			return b.st.crashed)

## Beliebiger Aufbau aus dem Stand, sofort Gas: --set --teile=id,id --hinten --kupplung=s --ort=x,z,y --warten=40
func t_start() -> void:
	var c := mount(str(args.get("set", "ende")), str(args.get("moped", "s51")))
	if args.has("teile"): for id in str(args.teile).split(","): c.parts[game.part(id).slot] = id
	b.setup(c); b.assist = float(args.get("assist", "0.6")); b.motor.auto = true; var o: Array = str(args.get("ort", "0,0,0")).split(","); b.teleport(Vector3(float(o[0]), float(o[2]), float(o[1])), 0.0)
	b.drive = {gas = 0.0}; for i in int(args.get("warten", "40")): await physics_frame
	var k := float(args.get("kupplung", "0")); var i := [0]
	await sim(float(args.get("dauer", "4")), func(t):
		b.drive = {gas = 1.0, kupplung = 1.0 if t < k else 0.0, hinten = float(args.get("hinten", "0")) if t >= k else 0.0}; i[0] += 1
		if i[0] % 30 == 0: print("  %.2f v %.1f km/h pitch %5.1f bal %5.1f q %5.2f rpm %5d g%d cl %.2f Fx %5d slip %.2f gas %.2f lehn %.2f kraft %.2f hoch %.2f" % [t, kmh(), deg(b.st.pitch), deg(b.pitch_bal), b._w.dot(b._B.x), b.st.rpm, b.st.gear, b.st.clutch, b.wr.Fx, b.wr.slip, b.motor.throttle, b._lean_z, b.kraft, b._gas_hoch])
		return b.st.crashed)
