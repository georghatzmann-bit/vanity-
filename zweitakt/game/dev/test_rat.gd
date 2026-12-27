extends SceneTree
## Rat der Werkstatt ("Als Naechstes sinnvoll" und "Bringt dir jetzt nichts") fuer alle Fahrzeuge bis zum Ende verfolgt, ohne Bild.
## Aufruf: cd game && godot --headless --path . --script res://dev/test_rat.gd -- [--moped=s51,eride] [--geld=99999] [--schritte=40] [--nur=weg|blind|ende] [--kurz]
##   weg    dem Rat blind folgen, bis er "gut so" sagt: Schritte, PS, Spitze, 0-50, Preis. Kein Schritt darf schlechter machen, jeder Satz muss stimmen
##   blind  jedes Teil an Serie, Mitte und Ende: Was man nicht merkt oder was schadet, muss vor dem Kauf dastehen
##   ende   wenn er "gut so" sagt: jedes Teil einzeln und jedes Paar der wichtigen Plaetze nachgerechnet, nichts darf mehr spuerbar viel bringen
## Letzte Zeile: "RAT OK" oder Zahl der Fehler
var U: GDScript; var D: GDScript; var G: Node; var ok := 0; var bad := 0; var arg := {}
func p(n: String, c: bool, z := "") -> void:
	if c: ok += 1
	else: bad += 1; print("FEHLER ", n, "  ", z)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for a: String in OS.get_cmdline_user_args(): var t := a.trim_prefix("--").split("="); arg[t[0]] = t[1] if t.size() > 1 else "1"
	G = root.get_node("Game"); G.state = G.new_state(); U = load("res://scripts/ui/umbau.gd"); D = load("res://scripts/bike/dyno.gd")
	var alle: Array = Array(str(arg.moped).split(",")) if arg.has("moped") else (G.catalog.bikes as Dictionary).keys(); var nur := str(arg.get("nur", ""))
	for m: String in alle:
		var weg := []; if nur in ["", "weg", "ende"]: weg = _weg(m)
		if nur in ["", "blind"]: _blind(m, weg)
		if nur in ["", "ende"]: _ende(m, weg)
	print("geprueft: %d, Fehler: %d" % [ok, bad]); print("RAT OK" if bad == 0 else "RAT FEHLER %d" % bad); quit(1 if bad else 0)
func _da(m: String) -> Dictionary:
	var da := {}; for s: Dictionary in G.catalog.slots: for id: String in U.passende(s.id, m): da[id] = 9
	return da
func _serie(m: String) -> Dictionary: return {bike = m, parts = (G.catalog.bikes[m].stock as Dictionary).duplicate(), setup = {}}
func _k(st: Dictionary) -> String: return "%5.1f PS %3d km/h  0-50 %4.1f s  steht nach %4.1f m" % [st.ps, st.vmax, st.t50, st.bremsweg50]
## Dem Rat folgen: kaufen, einbauen, weiter. Geld so viel wie --geld (nach jedem Kauf wieder aufgefuellt)
func _weg(m: String) -> Array:
	var c := _serie(m); var hab := {}; var da := _da(m); var geld := int(arg.get("geld", 99999)); var o := [c.duplicate(true)]; var summe := 0; var a: Dictionary = D.stats(c); var t0 := 0; var tmax := 0
	print("\n== %s  Serie: %s" % [m, _k(a)]); var i := 0
	while i < int(arg.get("schritte", 60)):
		var t := Time.get_ticks_usec(); var r: Dictionary = U.vorschlag(c, hab, da, geld, 0.0); t = Time.get_ticks_usec() - t; t0 += t; tmax = maxi(tmax, t)
		if r.is_empty(): break
		i += 1; var teile: Array = r.get("teile", [r.teil]); var l: Array = U.kette(c, teile, func(x: String) -> bool: return hab.has(x)); var preis: int = U.kosten(l, func(x: String) -> bool: return hab.has(x))
		for x: String in l: hab[x] = true; hab[U.drin(c, U.teil(x).slot)] = true
		c = U.mit(c, l); summe += preis; var b: Dictionary = D.stats(c); print("%2d. %-46s %5d EUR  %s   \"%s\"" % [i, " + ".join(l.map(func(x: String) -> String: return U.name_von(x))).left(110), preis, _k(b), r.satz])
		p("%s Schritt %d wird nicht schlechter" % [m, i], float(b.vmax) >= float(a.vmax) - 3.0 or float(b.t50) < float(a.t50) - .2 or float(b.bremsweg50) < float(a.bremsweg50) - .4, "%s -> %s" % [_k(a), _k(b)]); a = b; o.append(c.duplicate(true))
		if int(r.get("preis", preis)) != preis: p("%s Schritt %d Preis stimmt" % [m, i], false, "%s statt %d" % [r.get("preis"), preis])
	var z := Time.get_ticks_usec(); U.vorschlag(c, hab, da, geld - 100, 0.0); z = Time.get_ticks_usec() - z
	print("== %s Ende nach %d Schritten: %s, zusammen %d EUR   (Rechnen %.0f ms je Rat, laengster %.0f ms, noch einmal mit anderem Geld %.0f ms)" % [m, i, _k(a), summe, t0 / 1000.0 / (i + 1), tmax / 1000.0, z / 1000.0]); return o
## Wie die Tafel rechnet: jedes Teil an diesem Umbau. Merkt man nichts oder schadet es, muss ein Satz dastehen; verspricht der Satz etwas, muss es stimmen
func _tafel(c: Dictionary, id: String, hab: Callable) -> Array:
	var a: Dictionary = U.werte(c); var l: Array = U.kette(c, [id], hab); var b: Dictionary = U.werte(U.mit(c, l)); var rat: Array = U.passt_dazu(c, id, hab) if U.ist_leistung(U.teil(id).slot) else []
	return [a, b, rat, U.lohnt_nicht(c, id, a, b, rat, hab), l]
func _blind(m: String, weg: Array) -> void:
	var nichts := func(_i: String) -> bool: return false
	var bilder := [_serie(m)]; if weg.size() > 2: bilder.append(weg[weg.size() / 2]); bilder.append(weg[-1])
	var saetze := {}; var n := 0
	for q in bilder.size():
		var c: Dictionary = bilder[q]
		for s: Dictionary in G.catalog.slots:
			if not U.ist_leistung(s.id): continue
			for id: String in U.karten(s.id, m):
				if U.drin(c, s.id) == id: continue
				n += 1; var x := _tafel(c, id, nichts); var a: Dictionary = x[0]; var b: Dictionary = x[1]; var satz: String = str((x[3] as Dictionary).get("satz", "")); var lohnt: bool = U.gewinn_satz(a, b) != "" and U.nutzen(a, b) > .1; var arm: bool = not U._worte(a, b)[1].is_empty()
				var neben: bool = s.id in ["drossel", "ladegeraet", "extra", "felgen", "gabel", "daempfer", "schwinge", "seitendeckel"] or s.id in ["kupplung", "kurbelwelle", "kette"] and id in U._haelt(c, func(i: String) -> bool: return i == id)
				if not lohnt and not neben or arm and not lohnt: p("%s Bild %d %s: Warnung fehlt" % [m, q, id], satz != "", "%s -> %s" % [_k(a), _k(b)])
				if satz.contains("Zusammen mit"):
					var z: Dictionary = U.werte(U.mit(c, U.kette(c, [id] + x[2], nichts))); p("%s Bild %d %s: zusammen lohnt es sich" % [m, q, id], U.nutzen(a, z) > U.MERKBAR, "%s | %s" % [satz, _k(z)])
				if satz != "": var kurz := "%s|%s" % [s.id, satz.left(60)]; if not saetze.has(kurz): saetze[kurz] = [id, satz, _k(a), _k(b)]
	print("   %s: %d Teile an %d Umbauten angesehen, %d verschiedene Saetze" % [m, n, bilder.size(), saetze.size()])
	if arg.has("saetze"): for k: String in saetze: print("      %-18s %s" % [saetze[k][0], saetze[k][1]])
## Sagt er "gut so", darf nichts mehr spuerbar viel bringen: jedes Teil einzeln, dazu jedes Paar aus den Plaetzen mit Kraft (grob vorgesiebt ueber die PS)
func _ende(m: String, weg: Array) -> void:
	var c: Dictionary = weg[-1]; var a: Dictionary = U.werte(c); var best := 0.0; var wer := ""; var t := Time.get_ticks_msec(); var n := 0; var l := []
	for s: Dictionary in G.catalog.slots: if U.ist_leistung(s.id): for id: String in U.karten(s.id, m): if U.drin(c, s.id) != id and (s.id != "ritzel" or id in U.uebersetzungen(m, c).map(func(x: Array) -> String: return x[0])): l.append(id)
	var nichts := func(_i: String) -> bool: return false
	var ps0: float = U._ps(c); var gut := []
	for id: String in l:
		var d: Dictionary = U.mit(c, U.kette(c, [id], nichts)); var g: float = U.nutzen(a, U.werte(d)); n += 1; if g > best: best = g; wer = id
		if U.teil(id).slot in U.LEISTUNG and (U._ps(d) > ps0 * .8 or U.teil(id).slot in U.RAT_LANG): gut.append(id)
	print("   %s Ende: bestes Einzelteil %s bringt %.2f (Schwelle %.2f)" % [m, wer, best, U.MERKBAR]); p("%s Ende: kein Einzelteil bringt noch viel" % m, best <= .3, "%s %.2f" % [wer, best]); best = 0.0
	if arg.has("kurz"): return
	for i in gut.size(): for j in range(i + 1, gut.size()):
		if Time.get_ticks_msec() - t > int(arg.get("sekunden", 25)) * 1000: break
		if U.teil(gut[i]).slot == U.teil(gut[j]).slot: continue
		var d: Dictionary = U.mit(c, U.kette(c, [gut[i], gut[j]], nichts)); n += 1; if U._ps(d) < ps0 * 1.015 and not U.teil(gut[i]).slot in U.RAT_LANG and not U.teil(gut[j]).slot in U.RAT_LANG: continue
		var g: float = U.nutzen(a, U.werte(d)); if g > best: best = g; wer = gut[i] + " + " + gut[j]
	print("   %s Ende: bestes Paar %s bringt %.2f (%d Umbauten in %d s, %d Teile)" % [m, wer, best, n, (Time.get_ticks_msec() - t) / 1000, gut.size()]); p("%s Ende: kein Paar bringt noch viel" % m, best <= .35, "%s %.2f" % [wer, best])
