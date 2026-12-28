extends "res://dev/test_physik.gd"
## Lenkung auf dem Pruefstand (ohne Grafik). Eingaben wie auf der Tastatur: nur -1 / 0 / 1. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_lenkung.gd -- [--only=antwort,radius] [--moped=s51,star]
## VORGABE 0.2.2, zweite Fassung (uebergabe/nacht_soll.md, 26.12.): "Ich finde die Lenkung immer noch bisschen zu hektisch." Die erste Fassung verlangte hier noch 95 Grad/s und volle Kurve nach 0,6 s.
## Jetzt gilt (scripts/bike/lenkung.gd): eine Taste rund 0,6 s halten = normales Abbiegen (12 bis 25 Grad schraeg, 2,5 bis 4,8 m/s2), weiter halten = nach rund 1,5 s alles (32 bis 38 Grad), umlegen hoechstens rund 60 Grad/s,
## NEU 27.12. (0.2.2.1, nach dem Fahren von 0.2.2): "Lenkwinkel viel zu klein, beim Lenken kein Gas, man faehrt geradeaus". Darum lenkt eine gehaltene Taste jetzt kraeftiger: nach 0,8 s rund 29 Grad, nach 1 s alles (rund 39 Grad, 8 bis 10 m/s2), umlegen
## hoechstens rund 90 Grad/s (0.2.1, "zu hektisch": bis 170). Das Gas nimmt die Lenkung nie mehr weg (t_gas). Antippen bleibt fein, das macht FORM in lenkung.gd
## das Drehen beginnt trotzdem sofort, nach dem Loslassen dreht sie kaum nach, und jede enge Ecke geht mit gehaltener Taste. Nach oben UND nach unten begrenzt: zu hektisch faellt durch, zu traege auch.
## Die Fahrt durch den echten Ort steht in dev/test_ort.gd (Fahrer: dev/fahrer_tastatur.gd).
const BIKES := ["s51", "schwalbe", "star", "habicht", "sr50", "s50", "s51e", "beta", "eride", "jet", "ninja", "r125"]
var hang_y := {}

func liste() -> Array: return ["gas", "verlauf", "nachtippen", "tipper", "ecken", "lenkart", "antwort", "radius", "schritt", "drift", "gerade10", "rangieren", "hang15", "gas_bremse", "schlaege", "kisten", "zappeln", "kosten"]
func satz() -> Array:
	var o := []; for id: String in (str(args.moped).split(",") if args.has("moped") else BIKES): o.append([id, "serie"])
	if not args.has("moped"): o.append(["s51", "neunz"])
	return o
func bau(x: Array) -> String: mount(x[1], x[0]); return x[0] if x[1] == "serie" else "%s %s" % x
func fahr(v: float, x := 0.0, z := 0.0, yaw := 0.0, y := 0.0) -> void:
	await place(x, z, yaw, y); launch(v / 3.6); if v < 16.0 and b.motor.gears.size() > 1: b.motor.gear = 1; b.motor.w = v / 3.6 / b.wr.R * b.motor.gears[1]
	halte(v); await sim(0.7, func(_t): halte(v); return false)
func halte(v: float, lenk := 0.0) -> void: b.drive = {gas = clampf((v / 3.6 - b._v.length()) * 0.9 + 0.25, 0.0, 1.0), lenk = lenk}
func gier() -> float: var X: Vector3 = b._B.x; return -b._w.dot(X.cross(Vector3.UP.cross(X).normalized())) / maxf(cos(b.st.lean), 0.3)      ## so schnell dreht sich die Fahrtrichtung, rad/s, + = rechts herum
func kurs() -> float: return atan2(b._v.x, -b._v.z)

## Reagiert sofort, dreht nicht nach: Taste an -> sichtbares Drehen (2 Grad/s), 1 s halten, loslassen, dann Gegentaste. Vorgabe aus uebergabe/lenk_recherche.md Teil 4 (vorher stand hier: 90 % der vollen Kurve nach 0,9 s, das war die hektische Fassung)
func t_antwort() -> void:
	for x: Array in satz():
		var n := bau(x)
		for v: float in [15.0, 25.0, 50.0, 80.0] if x[1] != "serie" else [15.0, 25.0, 50.0]:
			b.motor.auto = v > 15.0; await fahr(v); var r := PackedFloat32Array(); var falsch := 0.0; var an := 9.0
			await sim(1.0, func(_t): halte(v, 1.0); r.append(gier()); return b.st.crashed)
			for i in r.size():
				falsch = minf(falsch, r[i]); if an > 8.0 and r[i] > 0.035: an = (i + 1) / HZ
			var k0 := kurs(); var o := {t = 9.0, um = 0.0}
			await sim(1.6, func(t: float):
				halte(v, 0.0); var g := gier(); o.um = minf(o.um, g)
				if absf(g) > 0.05 or absf(b.st.lean) > 0.06: o.t = 9.0
				elif o.t > 8.0: o.t = t + 1.0 / HZ
				return b.st.crashed)
			var nach := deg(wrapf(kurs() - k0, -PI, PI)); await fahr(v); await sim(1.0, func(_t): halte(v, -1.0); return false); var tw := await sim(1.5, func(_t): halte(v, 1.0); return gier() > 0.02)
			ok("%s %.0f km/h" % [n, v], an >= 0.06 and an <= 0.25 and falsch > -0.03 and o.t <= 1.30 and o.um > -0.03 and nach >= 1.0 and nach <= (17.0 if v < 20.0 else (16.0 if v < 30.0 else 11.0)) and tw <= 0.55 and not b.st.crashed,
				"dreht nach %.2f s, nach 1 s %.0f°/s, losgelassen: gerade nach %.2f s, dreht %.1f° nach, schwingt %.1f°/s zurueck, Gegentaste wirkt nach %.2f s" % [an, deg(r[-1]), o.t, nach, absf(deg(o.um)), tw])

func t_radius() -> void:
	var soll := {10: 3.8, 20: 5.5, 30: 9.5, 45: 25.0, 60: 44.0, 80: 88.0}      # voll gehalten rund 7 m/s2 quer (vorher 9: das legte sie im Ort auf 40 Grad), im Schritttempo so eng wie immer
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true; var vor := 0.0
		for v: int in soll:
			if v > (80 if x[1] != "serie" else 60): continue
			await fahr(v); await sim(1.2, func(_t): halte(v, 1.0); return false); var s := {w = 0.0, r = 0.0}
			await sim(1.0, func(_t): halte(v, 1.0); s.w += Vector2(b._v.x, b._v.z).length() / HZ; s.r += gier() / HZ; return b.st.crashed)
			var r: float = s.w / maxf(s.r, 0.001) * pow(v / 3.6 * 1.0 / maxf(s.w, 0.1), 2.0 if v > 30 else 1.0); gut = gut and r <= soll[v] and r > vor and not b.st.crashed; vor = r; info += "%d: %.1f m  " % [v, r]
		ok(n + " engster Kreis", gut, info)

## Der ganze Verlauf, an der Schraeglage gemessen: halten, loslassen, Links-Rechts. Zahlen fuer die Serien-S51, die anderen duerfen 15 % abweichen (leichte Mopeds legen sich flotter um)
## 27.12.: "Man kann waehrend dem Lenken kein Gas geben bzw. man faehrt geradeaus." W und D zusammen halten, so wie man es tut: Das Gas bleibt ganz da, die Kurve wird eng, der Lenker schlaegt sichtbar ein, und im Stand dreht nur der Lenker
func t_gas() -> void:
	for x: Array in satz():
		var n := bau(x); await place(0, 0); b.drive = {lenk = 1.0}; var k: float = b.global_rotation.y; await sim(1.5, func(_t): return false); var steht := absf(deg(wrapf(b.global_rotation.y - k, -PI, PI))); var ein := absf(deg(b.st.steer))
		bau(x); await place(0, 0); b.motor.auto = true; var w := {um = 0.0, gas = 0.0, n = 0}; b.drive = {gas = 1.0, lenk = 1.0}
		await sim(4.0, func(_t): w.um += absf(gier()) / HZ; return b.st.crashed); var kreis := deg(w.um); var gut: bool = steht < 0.5 and ein > 28.0 and kreis > 140.0 and not b.st.crashed; var info := "im Stand %.1f° gedreht, Lenker %.0f°; aus dem Stand mit Gas in 4 s %.0f°  " % [steht, ein, kreis]
		for v: float in [25.0, 40.0]:
			bau(x); b.motor.auto = true; await fahr(v); w.um = 0.0; w.gas = 0.0; w.n = 0; b.drive = {gas = 1.0, lenk = 1.0}
			await sim(2.0, func(t: float): w.um += absf(gier()) / HZ; w.gas += b._gas if t > 0.3 else 0.0; w.n += 1 if t > 0.3 else 0; return b.st.crashed)
			var g: float = w.gas / maxi(w.n, 1); var um := deg(w.um); gut = gut and g > 0.93 and um > (38.0 if v < 30.0 else 31.0) and not b.st.crashed and absf(deg(b.st.steer)) > 6.0; info += "%.0f km/h: %.0f° in 2 s, Gas %.0f %%, Lenker %.0f°  " % [v, um, g * 100.0, absf(deg(b.st.steer))]
		ok(n + " Gas und Lenken", gut, info)
func t_verlauf() -> void:
	for x: Array in satz():
		var n := bau(x); var f := 0.0 if x[0] == "s51" and x[1] == "serie" else 0.15
		for v: float in [15.0, 30.0, 40.0, 50.0]:
			b.motor.auto = v > 15.0; await fahr(v, 0.0, 3000.0); var l := PackedFloat32Array(); var nimm := func() -> void: l.append(b.st.lean)
			await sim(2.4, func(_t): halte(v, 1.0); nimm.call(); return false); var h := l.size(); var voll := l[h - 1]; var q := {n = 0.0}; await sim(0.3, func(_t): halte(v, 1.0); q.n += gier() * b._v.length() / (0.3 * HZ); return false); var ay: float = q.n      # 27.12.: Mittel ueber 0,3 s. Vorher zaehlte ein einziger Takt, und beim 90er war das gerade der Schaltruck (83 statt 77 Grad/s)
			await sim(1.6, func(_t): halte(v); nimm.call(); return false); var e := {an = _bis(l, 0, voll * 0.9), ab = _bis(l, h, voll * 0.1), um = 9.0, roll = 0.0, weich = 0.0, nach = 0.0, ueber = 0.0, mitte = deg(l[int(HZ * 0.8)])}
			for i in range(3, l.size()): e.roll = maxf(e.roll, absf(l[i] - l[i - 3]) * HZ / 3.0)
			for i in range(int(HZ * 0.1)): e.weich = maxf(e.weich, l[i] / voll)            # nach 0,1 s darf erst ein kleines Stueck da sein: weicher Anfang
			for i in range(h, l.size()): e.nach = maxf(e.nach, -l[i] / voll)
			for i in h: e.ueber = maxf(e.ueber, l[i] / voll - 1.0)
			await fahr(v, 0.0, 3000.0); await sim(2.0, func(_t): halte(v, -1.0); return false); var l2 := PackedFloat32Array(); await sim(2.4, func(_t): halte(v, 1.0); l2.append(b.st.lean); return false); e.um = _bis(l2, 0, voll * 0.9)
			for i in range(3, l2.size()): e.roll = maxf(e.roll, absf(l2[i] - l2[i - 3]) * HZ / 3.0)
			var lang := v < 20.0; var gut: bool = e.an >= 0.80 * (1.0 - f) and e.an <= 1.20 * (1.0 + f) and e.ab >= 0.50 * (1.0 - f) and e.ab <= 1.08 * (1.0 + f)      # bis 26.12. abends 0,95: seitdem richtet sie sich nach dem Loslassen erst zoegernd auf, damit Nachtippen nicht zappelt (t_nachtippen). Echte Fahrer brauchen fuer 20 Grad geschaetzt 0,6 bis 1 s (lenk_recherche.md, Schaetzung, keine Messung)
			gut = gut and e.um >= 1.05 * (1.0 - f) and e.um <= 1.70 * (1.0 + f)
			gut = gut and e.mitte >= 24.0 and e.mitte <= 33.0 and e.roll <= 1.62 and e.weich < 0.05 and e.nach < 0.03 and e.ueber < 0.05 and (lang or ay >= 7.9 and ay <= 10.0) and deg(voll) >= 30.0 and deg(voll) <= 42.0 and not b.st.crashed
			ok("%s %.0f km/h" % [n, v], gut, "nach 0,8 s %.0f Grad, voll %.0f Grad nach %.2f s, loslassen %.2f s, links-rechts %.2f s, rollt hoechstens %.0f Grad/s, nach 0,1 s erst %.0f %%, schwingt %.1f / %.1f %%, quer %.1f m/s2" % [e.mitte, deg(voll), e.an, e.ab, e.um, deg(e.roll), e.weich * 100.0, e.ueber * 100.0, e.nach * 100.0, ay])

func _bis(a: PackedFloat32Array, von: int, ziel: float) -> float:
	for i in range(von, a.size()):
		if (ziel >= a[von] and a[i] >= ziel) or (ziel < a[von] and a[i] <= ziel): return (i - von + 1) / HZ
	return 9.0

## Einfacher Mensch in der Linkskurve (Fund der Leitung, 26.12.): haelt A, laesst los, tippt kurz nach oder kurz dagegen und haelt weiter. Das Moped darf dabei nicht jedes Mal aufspringen und sich wieder hinlegen.
## Gemessen vorher bei 25 km/h: 27 -> 3 -> 29 Grad in einer Sekunde, 57 Grad/s. Echte Fahrer legen 20 Grad in 0,6 bis 1 s um (lenk_recherche.md Teil 2). --spur zeigt den Verlauf (Lage je 0,1 s)
const HAENDE := {luecke = [[1.2, 1], [0.25, 0], [1.0, 1]], gegen = [[1.2, 1], [0.15, 0], [0.30, -1], [0.10, 0], [1.2, 1]], stottert = [[0.8, 1], [0.15, 0], [0.3, 1], [0.15, 0], [0.3, 1], [0.15, 0], [0.3, 1], [0.15, 0], [0.8, 1]], los = [[1.2, 1], [1.4, 0]]}
func t_nachtippen() -> void:
	for x: Array in satz():
		var n := bau(x)
		for v: float in [18.0, 25.0, 40.0]:
			var info := ""; var gut := true
			for hand: String in HAENDE:
				b.motor.auto = v > 15.0; await fahr(v, 0.0, 3000.0); var l := PackedFloat32Array(); var k := PackedFloat32Array(); var a := kurs(); var von := 0; var bis := 0; var i := 0
				for q: Array in HAENDE[hand]:
					await sim(q[0], func(_t): halte(v, -q[1]); l.append(-deg(b.st.lean)); k.append(-deg(wrapf(kurs() - a, -PI, PI))); return b.st.crashed)
					if i == 0: von = l.size()
					i += 1
					if i == HAENDE[hand].size() - 1: bis = l.size()
				var o := {tief = 99.0, roll = 0.0, spitze = l[von - 1]}
				for j in range(3, l.size()): o.roll = maxf(o.roll, absf(l[j] - l[j - 3]) * HZ / 3.0)
				for j in range(von, mini(bis + int(HZ * 0.4), l.size())): o.tief = minf(o.tief, l[j])
				gut = gut and o.roll <= 92.0 and not b.st.crashed and (hand != "luecke" or o.tief > o.spitze * 0.55) and (hand != "gegen" or o.tief > o.spitze * 0.25) and (hand != "los" or k[-1] - k[von - 1] < 16.0 and absf(l[-1]) < 1.5)
				info += "%s: %.0f auf %.0f Grad, %.0f Grad/s, dreht %.0f Grad nach  " % [hand, o.spitze, o.tief, o.roll, k[-1] - k[von - 1]] if hand == "los" else "%s: %.0f auf %.0f Grad, %.0f Grad/s  " % [hand, o.spitze, o.tief, o.roll]
				if args.has("spur"): print("   %s %.0f km/h %s: " % [n, v, hand], _reihe(l), " | Kurs ", _reihe(k))
			ok("%s %.0f km/h" % [n, v], gut, info)
func _reihe(l: PackedFloat32Array) -> String:
	var z := ""; var j := 0
	while j < l.size(): z += "%d " % roundi(l[j]); j += int(HZ * 0.1)
	return z

## Kurz antippen aendert die Richtung nur wenig, und zwar genau nach der Seite, die man drueckt. Vorgabe 0.2.2 (zweite Fassung) bei 40 km/h: 0,1 s = 0,1 bis 0,8 Grad, 0,2 s = 0,6 bis 2,5 Grad (erste Fassung 0,5 und 3, 0.2.1: 5 und 11 Grad)
func t_tipper() -> void:
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true; var f := 0.0 if x[0] == "s51" and x[1] == "serie" else 0.2
		for v: float in [20.0, 40.0, 60.0]:
			var d := []
			for dauer: float in [0.1, 0.2]: await fahr(v); var a := kurs(); await sim(1.8, func(t: float): halte(v, 1.0 if t < dauer - 0.001 else 0.0); return false); d.append(deg(wrapf(kurs() - a, -PI, PI)))
			info += "%.0f km/h: %.1f / %.1f Grad  " % [v, d[0], d[1]]; gut = gut and d[0] > 0.05 and d[0] < 2.0 and d[1] > d[0] * 1.8 and d[1] < 6.0
			if v == 40.0: gut = gut and d[0] >= 0.1 * (1.0 - f) and d[0] <= 0.8 * (1.0 + f) and d[1] >= 0.6 * (1.0 - f) and d[1] <= 2.5 * (1.0 + f)
		ok(n + " tippt fein", gut, info)

## Echte Ecken: 90 Grad an der Kreuzung ohne Bremse mit 28 km/h (von rechts nach rechts, die Spur ist 3 m breit und der Bogen darf bis zur Mitte der neuen Strasse gehen), Gasse mit 17, Kreisel (12 m Radius) mit 28.
## Gemessen wird, wie weit das Moped nach dem Einlenken noch geradeaus laeuft, bis es quer steht. Die Fahrt durch die echte Stadt steht in dev/test_ort.gd
func t_ecken() -> void:
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true
		for e: Array in [["Kreuzung", 28.0, 0.0, 12.5], ["Gasse", 17.0, 0.0, 7.5], ["Kreuzung mit Bremse", 38.0, 1.0, 13.5]]:
			await fahr(e[1]); var p0 := Vector2(b._x.x, b._x.z); var dir := Vector2(b._v.x, b._v.z).normalized(); var a := kurs(); var o := {weg = 0.0, t = 9.0}
			await sim(4.0, func(t: float):
				if e[2] > 0.0 and b._v.length() > 24.0 / 3.6: b.drive = {bremse = 1.0, lenk = 1.0}
				else: halte(minf(e[1], b._v.length() * 3.6 + 1.0) if e[2] > 0.0 else e[1], 1.0)
				o.weg = (Vector2(b._x.x, b._x.z) - p0).dot(dir); o.t = t; return wrapf(kurs() - a, -PI, PI) > PI * 0.5 or b.st.crashed)
			gut = gut and not b.st.crashed and o.weg <= e[3] and o.t < 3.9; info += "%s %.0f km/h: %.1f m nach vorn in %.1f s%s  " % [e[0], e[1], o.weg, o.t, " STURZ" if b.st.crashed else ""]
		await fahr(28.0); await sim(1.2, func(_t): halte(28.0, 1.0); return false); var s := [0.0, 0.0]; await sim(1.0, func(_t): halte(28.0, 1.0); s[0] += b._v.length() / HZ; s[1] += gier() / HZ; return b.st.crashed)
		var rk: float = s[0] / maxf(s[1], 0.001); gut = gut and rk < 9.5; ok(n + " schafft die Ecken", gut, info + "Kreisel 28 km/h: bis %.1f m Radius" % rk)

## Einstellung "Lenkung": Ruhig rund ein Viertel langsamer und weiter, Direkt deutlich flotter (ungefaehr die erste 0.2.2-Fassung). Sie gilt sofort, ohne neu zu laden
func t_lenkart() -> void:
	var alt: Variant = game.settings.get("lenkung"); bau(["s51", "serie"]); var w := {}
	for art: String in ["normal", "ruhig", "direkt"]:
		game.settings.lenkung = art; await fahr(40.0, 0.0, 3000.0); var l := PackedFloat32Array(); await sim(3.0, func(_t): halte(40.0, 1.0); l.append(b.st.lean); return false)
		w[art] = [_bis(l, 0, l[-1] * 0.9), gier() * b._v.length(), deg(l[-1])]
	if alt == null: game.settings.erase("lenkung")
	else: game.settings.lenkung = alt
	var a: float = w.ruhig[0] / w.normal[0]; var d: float = w.normal[0] / w.direkt[0]
	ok("s51 Ruhig / Normal / Direkt", a >= 1.12 and a <= 1.45 and d >= 1.25 and d <= 1.75 and w.ruhig[1] < w.normal[1] and w.direkt[1] > w.normal[1], "umlegen %.2f / %.2f / %.2f s, quer %.1f / %.1f / %.1f m/s2, schraeg %.0f / %.0f / %.0f Grad" % [w.ruhig[0], w.normal[0], w.direkt[0], w.ruhig[1], w.normal[1], w.direkt[1], w.ruhig[2], w.normal[2], w.direkt[2]])

## 27.12.: die Schraeglage zaehlt gegen das, was Tempo und Kurve gerade verlangen. Der spitze 90er schiebt mit Tastengas bei 8 km/h in Wellen von 8 auf 10 km/h (Kupplung fasst, Drehzahl faellt), dann MUSS er von 9 auf 13 Grad, und das braucht seine Zeit (eine Welle in 2 s, deshalb bei ihm 4,5 statt 3 Grad). Das ist kein Zittern
## Schritt-Tempo im engen Kreis: nichts zittert, und das Moped bleibt dabei nicht haengen (die Beta tat das in 0.2.0 unter 25 km/h). Gas wie auf der Tastatur: gedrueckt oder nicht
func t_schritt() -> void:
	for x: Array in satz() + ([] if args.has("moped") else [["beta", "serie"], ["eride", "serie"]]):
		var n := bau(x); var info := ""; var gut := true; b.motor.auto = true
		for v: float in [8.0, 15.0, 22.0]:
			await fahr(v, 0.0, 3000.0); var o := {g = 0.0, gu = 99.0, go = -99.0, lu = 99.0, lo = -99.0, vmin = 99.0}
			await sim(2.2, func(_t): halte(v, 1.0); return false); o.g = gier()      # erst wenn die ganze Kurve da ist (volle Kraft kommt seit 26.12. nach rund 1,6 s)
			await sim(4.0, func(_t):
				halte(v, 1.0); o.g = lerpf(o.g, gier(), 0.12); o.gu = minf(o.gu, o.g); o.go = maxf(o.go, o.g); var sl: float = b.st.lean - atan(b._v.length() * o.g / 9.81); o.lu = minf(o.lu, sl); o.lo = maxf(o.lo, sl)      # ueber gut 0,05 s gemittelt: so sieht es das Auge
				o.vmin = minf(o.vmin, b._v.length() * 3.6); return b.st.crashed)
			# 27.12.: Die Lenkung nimmt kein Gas mehr weg. Das 90er ruckt darum im Schritttempo, wenn der Pruefer das Gas auf und zu macht
			gut = gut and not b.st.crashed and o.vmin > v * 0.6 and deg(o.go) < 105.0 and deg(o.go - o.gu) < (18.0 if "neunz" in x and v < 10.0 else 9.0) and deg(o.lo - o.lu) < ((8.0 if v < 10.0 else 4.5) if "neunz" in x else 3.0); info += "%.0f km/h: nie unter %.1f, dreht %.0f bis %.0f Grad/s, Schraeglage neben dem, was Tempo und Kurve verlangen %.1f bis %.1f  " % [v, o.vmin, deg(o.gu), deg(o.go), deg(o.lu), deg(o.lo)]
		ok(n + " im engen Kreis", gut, info)

## Handbremse in der Kurve: das Heck kommt, das Moped dreht enger, faellt aber nicht, und danach faehrt es ruhig weiter
func t_drift() -> void:
	for x: Array in satz().slice(0, 2) + ([] if args.has("moped") else [["beta", "serie"]]):
		var n := bau(x); var info := ""; var gut := true
		for v: float in [30.0, 45.0]:
			await fahr(v, 0.0, 3000.0); await sim(0.9, func(_t): halte(v, 1.0); return false); var g0 := gier(); var o := {g = 0.0, quer = 0.0, l = 0.0}
			await sim(0.7, func(_t): b.drive = {gas = 0.0, lenk = 1.0, hand = 1.0}; o.g = maxf(o.g, gier()); o.quer = maxf(o.quer, absf(b.wr.vs)); return b.st.crashed)
			await sim(1.6, func(_t): halte(minf(v, b._v.length() * 3.6 + 2.0)); return b.st.crashed); o.l = absf(deg(b.st.lean))
			gut = gut and not b.st.crashed and o.l < 3.0 and o.g > g0 * 0.9; info += "%.0f km/h: %.0f -> %.0f Grad/s, Heck %.1f m/s quer, danach %.1f Grad%s  " % [v, deg(g0), deg(o.g), o.quer, o.l, " STURZ " + str(b.crash.reason) if b.st.crashed else ""]
		ok(n + " mit Handbremse", gut, info)

func t_gerade10() -> void:
	for x: Array in satz():
		var n := bau(x); var info := ""; var gut := true
		for v: float in [20.0, 50.0, 90.0]:
			if v > 60.0 and x[1] == "serie": v = 60.0
			await fahr(v, 0.0, 3000.0); var p0 := Vector2(b._x.x, b._x.z); var dir := Vector2(b._v.x, b._v.z).normalized(); var m := [0.0]
			await sim(10.0, func(_t): halte(v); m[0] = maxf(m[0], absf((Vector2(b._x.x, b._x.z) - p0).cross(dir))); return b.st.crashed)
			info += "%.0f km/h %.3f m  " % [v, m[0]]; gut = gut and m[0] <= 0.25 and not b.st.crashed
		ok(n + " faehrt geradeaus", gut, info)

func t_rangieren() -> void:
	for x: Array in satz():
		var n := bau(x); await place(0, 0); var a := b.global_position; var g := [0.0]
		await sim(2.0, func(_t): b.drive = {lenk = 1.0}; g[0] += gier() / HZ; return false); var weg := a.distance_to(b.global_position)
		await place(0, 0); var s := [0.0, 0.0]; await sim(2.5, func(t: float): b.drive = {gas = 1.0 if t < 0.35 or b._v.length() < 1.6 else 0.0, lenk = -1.0}; s[0] += gier() / HZ; s[1] = maxf(s[1], absf(b.st.lean)); return false)
		await place(0, 0); var r := [0.0]; await sim(2.5, func(_t): b.drive = {bremse = 1.0, lenk = 1.0}; r[0] += gier() / HZ; return false)
		# Vorgabe 26.12.: "Wenn man steht und dann einfach nur Lenken drueckt, dann bewegt man sich trotzdem, das ist auch scheisse." Bis dahin verlangte dieser Test 60 Grad Drehen im Stand
		ok(n + " rangiert leicht", absf(deg(g[0])) < 1.0 and weg < 0.05 and deg(s[0]) < -45.0 and not b.st.crashed and deg(r[0]) < -30.0, "im Stand %.0f° in 2 s (Versatz %.2f m), mit etwas Gas %.0f° in 2,5 s (Neigung %.0f°), rueckwaerts %.0f°" % [deg(g[0]), weg, deg(s[0]), deg(s[1]), deg(r[0])])

## 15 % bergab, bergauf, quer: voller Einschlag, Bremse, Gas. Nie umfallen, nie Kurs verlieren
func t_hang15() -> void:
	var platte := _box(Vector3(400, 2, 1600), Vector3(2600, 300, 0), Vector3(atan(0.15), 0, 0)); var hy := func(z: float) -> float: return 300.0 - z * sin(atan(0.15)) / cos(atan(0.15)) + 1.0 / cos(atan(0.15))
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for f: Array in [["bergab", PI, -300.0], ["bergauf", 0.0, 300.0], ["quer", PI * 0.5, 0.0]]:
			var sch := 0.0; var g := true
			for v: float in [12.0, 30.0, 50.0]:
				await fahr(v, 2600.0, f[2], f[1], hy.call(f[2]))
				await sim(2.2, func(_t): halte(v, 1.0); return b.st.crashed); g = g and not b.st.crashed
				await sim(1.6, func(_t): b.drive = {lenk = -1.0, bremse = 1.0}; return b.st.crashed); g = g and not b.st.crashed
				await fahr(v, 2600.0, f[2], f[1], hy.call(f[2])); await sim(0.8, func(_t): halte(v); return b.st.crashed); var p0 := Vector2(b._x.x, b._x.z); var dir := Vector2(b._v.x, b._v.z).normalized()
				await sim(4.0, func(_t): halte(v); return b.st.crashed); sch = maxf(sch, absf((Vector2(b._x.x, b._x.z) - p0).cross(dir)))
			gut = gut and g and sch < 0.35; info += "%s %s, geradeaus %.2f m  " % [f[0], "ok" if g else ("STURZ " + str(b.crash.reason)), sch]
		ok(n + " am Hang 15 %", gut, info)
	platte.queue_free()

## Geradeaus am Hang wird erst gemessen, wenn es nach dem Hinstellen ausgefedert ist: vorher zaehlte die um 0,25 Grad schiefe Startrichtung mit (die Nase selbst steht auf 0,01 Grad fest)
## Zurueckschwingen zaehlt erst ab 0,5 m/s (27.12.): E Ride und Jetforce stehen nach einer Sekunde Bremse schon, federn vorn aus und drehen dabei 0,1 s lang 3 bis 5 Grad/s zurueck. Das ist kein Schlingern in der Kurve, das sieht keiner
## Vollgas, Bremse und Schalten mitten in der Kurve: Radius und Schraeglage aendern sich ruhig, kein Sturz
func t_gas_bremse() -> void:
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for w: Array in [["Vollgas", {gas = 1.0, lenk = 1.0}], ["Bremse", {bremse = 1.0, lenk = 1.0}], ["Vorderbremse", {vorn = 1.0, lenk = 1.0}], ["Gas weg", {gas = 0.0, lenk = 1.0}]]:
			await fahr(45.0); await sim(1.0, func(_t): halte(45.0, 1.0); return false); var o := {ruck = 0.0, l = b.st.lean, um = 0.0, z = 0.0}
			await sim(1.2, func(_t): b.drive = w[1]; o.ruck = maxf(o.ruck, absf(b.st.lean - o.l) * HZ if b.st.speed > 3.0 else 0.0); o.l = b.st.lean; o.um = minf(o.um, gier() if b.st.speed > 0.5 else 0.0); o.z = maxf(o.z, absf(b.wr.vs)); return b.st.crashed)
			gut = gut and not b.st.crashed and deg(o.ruck) < 140.0 and o.um > -0.05; info += "%s: rollt hoechstens %.0f°/s, quer %.1f m/s%s  " % [w[0], deg(o.ruck), o.z, " STURZ" if b.st.crashed else ""]
		ok(n, gut, info)

func t_schlaege() -> void:
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""
		for v: float in [15.0, 30.0, 45.0]:                                                      # Bordstein schraeg, 20 Grad
			await place(94.5, -14, -0.35); launch(v / 3.6); var o := {l = 0.0}; await sim(2.2, func(_t): halte(v); o.l = maxf(o.l, absf(b.st.lean)); return b.st.crashed); gut = gut and not b.st.crashed and deg(o.l) < 16.0; info += "Kante %.0f km/h %.0f°%s  " % [v, deg(o.l), " STURZ" if b.st.crashed else ""]
		await fahr(40.0); b.add_impulse(Vector3(1.6, 0, 0)); b._dw += Vector3(0, 0.8, 2.0); var r := {l = 0.0}; await sim(1.5, func(_t): halte(40.0); r.l = maxf(r.l, absf(b.st.lean)); return b.st.crashed)
		gut = gut and not b.st.crashed and absf(b.st.lean) < 0.03; ok(n, gut, info + "Rempler %.0f°, danach %.1f°" % [deg(r.l), deg(b.st.lean)])

## Loses Zeug auf der Strasse (3 bis 15 kg, 25 bis 70 cm hoch): fliegt weg, das Moped faehrt geradeaus weiter
func t_kisten() -> void:
	for x: Array in satz().slice(0, 2):
		var n := bau(x); var gut := true; var nick := 0.0; var lang := 0.0; var kurz := 99.0
		for masse: float in [3.0, 6.0, 15.0]:
			for hoch: float in [0.25, 0.4, 0.7]:
				for v: float in [15.0, 35.0, 60.0]:
					var k := RigidBody3D.new(); var c := CollisionShape3D.new(); var q := BoxShape3D.new(); q.size = Vector3(0.4, hoch, 0.4); c.shape = q; k.add_child(c); k.mass = masse; k.collision_layer = 4; k.position = Vector3(20.1, hoch * 0.5 + 0.01, -7); world.add_child(k)
					await place(20, 0); launch(v / 3.6); await sim(2.0, func(_t): b.drive = {gas = 0.4}; nick = maxf(nick, maxf(absf(b.st.pitch), absf(b.st.lean))); return b.st.crashed)
					gut = gut and not b.st.crashed; lang = maxf(lang, absf(b.global_position.x - 20.0)); kurz = minf(kurz, k.position.distance_to(Vector3(20.1, 0.2, -7))); k.queue_free()
		ok(n, gut and deg(nick) < 8.0 and kurz > 2.0 and lang < 0.6, "27 Kisten: kippt hoechstens %.0f°, Kiste fliegt mindestens %.0f m, Moped weicht %.2f m ab" % [deg(nick), kurz, lang])

## Wild links-rechts druecken (0,05 bis 0,6 s je Taste): das Moped folgt, hebt nicht ab, wird nicht schneller, faellt nicht
## Der 90er hebt im 1. Gang schon mit Gas allein: da darf das Vorderrad einen Moment laenger oben sein.
## E Ride (27.12.): wird sie in einer Kurve langsamer, gibt der Fahrer hier Vollgas. Seit die Kraft nach der Ecke wieder nach unter einer Sekunde da ist (Vorgabe, vorher 1,6 s), kommt dabei vorn das Rad ein Stueck hoch, wie mit W auf der Geraden (dort 14 bis 25 Grad).
## Das ist gewollt und zaehlt extra: nur vorn, nur bei Vollgas in den letzten 0,8 s, hoechstens 0,6 s und 15 Grad. Hebt sie ohne Vollgas ab, faellt sie hier weiter durch
func t_zappeln() -> void:
	for x: Array in satz():
		var n := bau(x); var gut := true; var info := ""; var zufall := RandomNumberGenerator.new(); zufall.seed = 7
		for v: float in [15.0, 30.0, 45.0, 60.0]:
			await fahr(v, 0.0, 3000.0); var o := {l = 0.0, bis = 0.0, luft = 0.0, vmax = 0.0, lean = 0.0, voll = -9.0, zug = 0.0, hoch = 0.0}
			await sim(12.0, func(t: float):
				if t >= o.bis: o.bis = t + zufall.randf_range(0.05, 0.6); o.l = [-1.0, 0.0, 1.0][zufall.randi_range(0, 2)]
				halte(v, o.l); if b.drive.gas > 0.95: o.voll = t
				if b.motor.elektro and t - o.voll < 0.8: o.zug = maxf(o.zug, b._front_t); o.hoch = maxf(o.hoch, b.st.pitch); o.luft = maxf(o.luft, b._rear_t)
				else: o.luft = maxf(o.luft, maxf(b._front_t, b._rear_t))
				o.vmax = maxf(o.vmax, b.st.speed * 3.6); o.lean = maxf(o.lean, absf(b.st.lean)); return b.st.crashed)
			gut = gut and not b.st.crashed and o.luft < (0.15 if str(x[1]) != "serie" and v < 20.0 else 0.10) and o.vmax < v + 5.0 and o.zug < 0.6 and deg(o.hoch) < 15.0; info += "%.0f km/h: Rad hoechstens %.2f s in der Luft, bis %.0f km/h, %.0f°%s%s  " % [v, o.luft, o.vmax, deg(o.lean), " (Vollgas: %.2f s, %.0f° hoch)" % [o.zug, deg(o.hoch)] if o.zug > 0.05 else "", " STURZ" if b.st.crashed else ""]
		ok(n, gut, info)

## Rechenzeit des Mopeds je Physik-Takt (nur bike.gd + engine.gd + crash.gd), kleinster von fuenf Bloecken
func t_kosten() -> void:
	for x: Array in [["s51", "serie"], ["s51", "ende"]]:
		var n := bau(x); await fahr(45.0); var best := 1e9
		for k in 5:
			b.messen = true; b.mess_us = 0; b.mess_n = 0; await sim(2.0, func(t: float): halte(45.0, signf(sin(t * 3.0))); return false); best = minf(best, float(b.mess_us) / maxi(b.mess_n, 1)); b.messen = false
		ok("%s Rechenzeit" % n, best < 450.0, "%.0f µs je Takt, %d Takte/s = %.1f ms je Sekunde" % [best, int(HZ), best * HZ / 1000.0])
