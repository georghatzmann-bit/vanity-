extends SceneTree
## Pruefung der Fahranzeige ohne Grafik: Kunststuecke (Wort, Meter, Sekunden) und der runde Tacho. cd game && godot --headless --path . --script res://dev/test_anzeige.gd
const D := 1.0 / 60.0
const FENSTER := [Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 768), Vector2i(1280, 800), Vector2i(1280, 720)]          ## 16:9, 21:9, 4:3, Steam Deck
var b: RefCounted; var st: RefCounted; var h: Control; var K: Control; var fails := 0; var checks := 0
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1; print("   FEHLER %s  %s" % [n, info])
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	b = load("res://dev/ui_buehne.gd").new(self); b.stelle(-104, 690); await b.bilder(3); b.ui.start_game(); await b.bilder(3); h = b.ui.hud; st = b.p.st; K = h.kunst; h.set_process(false); b.g.settings.gelernt = h.tipps.TEXT.keys()
	await _zaehler(); await _ablauf(); await _sturz(); await _hinweise(); await _platz(); await _tacho(); await _zeit()
	b.zurueck(); print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
## Ein Schritt der Anzeige mit gesetzten Werten
func zeig(k: String, m: float, s: float, rek := false) -> void: st.kunst = k; if k != "": st.kunst_m = m; st.kunst_s = s; st.kunst_rekord = rek
func lauf(sek: float, was := Callable()) -> void:
	for i in maxi(1, roundi(sek / D)):
		if was.is_valid(): was.call(i * D)
		h._kunst_takt(D, st)
func meter() -> int: return K._tm.to_int()

## bike/kunst.gd: Wheelie und Scrape sind ein Kunststueck
class Rad extends RigidBody3D:
	var st: RefCounted = load("res://scripts/bike/bike_state.gd").new(); var _v := Vector3(0, 0, 10); var scrape := false; var huepfer := false; var crash := self
	func _game(_k: String) -> Variant: return {stats = {wheelie_m = 500.0, scrape_m = 12.0}}
	func _stat(_b: Node, _n: String, _w: float) -> void: pass
func _zaehler() -> void:
	print("== Zaehler"); var r := Rad.new(); var z: RefCounted = load("res://scripts/bike/kunst.gd").new(); var s := r.st; var l := []; var t := 0.0; var letzt := 0.0; var sprung := false; var rekord := false
	while t < 9.0:
		t += 1.0 / 120.0; s.wheelie = t > .5 and t < 7.0 and not (t > 5.0 and t < 5.5); r.scrape = t > 2.0 and t < 4.0; s.airborne = t > 5.0 and t < 5.5          # Hopser ueber einen Bordstein mitten im Wheelie
		z.tick(r, 1.0 / 120.0); if s.kunst != "" and (l.is_empty() or l[-1] != s.kunst): l.append(s.kunst)
		if s.kunst != "": sprung = sprung or s.kunst_m < letzt - .01; letzt = s.kunst_m; if t > 4.2: rekord = rekord or s.kunst_rekord
	ok("Wheelie, Scrape, Wheelie", l == ["wheelie", "scrape", "wheelie"], str(l)); ok("Meter springen nie zurueck", not sprung); ok("Meter zusammen", absf(letzt - 60.0) < 2.0, "%.1f" % letzt); ok("Sekunden zusammen", absf(s.kunst_s - 6.0) < .2, "%.2f" % s.kunst_s); ok("Scrape-Rekord bleibt bis zum Ende", rekord); ok("danach leer", s.kunst == "")
	s.wheelie = false; r.scrape = false; s.airborne = true; l.clear(); for i in 120: z.tick(r, 1.0 / 120.0); if s.kunst != "" and not s.kunst in l: l.append(s.kunst)
	ok("Sprung allein zaehlt weiter", l == ["sprung"], str(l)); r.free()
func _ablauf() -> void:
	print("== Ablauf"); K.weg(); lauf(.5, func(t: float) -> void: zeig("wheelie", t * 8.0, t)); ok("ganz kurz: noch nichts", not K.da())
	var alt := -1; var gr := 0.0; var ruck := {}; var zurueck := 0; var stufe := 0.0; var schritt := 0
	for i in 60 * 14:
		var t := .5 + i * D; var vor: float = K._ruck; var g0: float = K._gr; zeig("scrape" if t > 4.0 and t < 6.0 else "wheelie", t * 15.0, t); h._kunst_takt(D, st); if not K.da(): continue
		if meter() < alt: zurueck += 1
		if alt >= 0: schritt = maxi(schritt, meter() - alt)
		alt = meter(); if K._ruck > vor + .3: ruck[roundi(st.kunst_m)] = 1
		if g0 > 0.0 and K._seit > .1: stufe = maxf(stufe, absf(K._gr - g0)); if K._gr < gr - .001: zurueck += 1
		gr = K._gr; ok("Unterkante ueber dem Fahrer", K.flaeche().end.y < 300.0, str(K.flaeche()))
	ok("Zahlen laufen nur hoch", zurueck == 0, str(zurueck)); ok("hoechstens 3 m je Bild (weich)", schritt <= 3, str(schritt)); ok("Groesse ohne Stufen", stufe < .02, "%.3f" % stufe); ok("Ruck bei 25, 50, 100, 200", ruck.keys() == [25, 50, 100, 200], str(ruck.keys())); ok("zeigt den echten Wert", absi(meter() - int(st.kunst_m)) <= 1, "%d / %.1f" % [meter(), st.kunst_m])
	ok("wird groesser", K.groesse(200, 14) > K.groesse(10, 1) * 1.4); var ende := int(st.kunst_m); zeig("", 0, 0); lauf(D); ok("Landung: Endwert sofort", meter() == ende and K.da(), "%d / %d" % [meter(), ende]); lauf(1.4); ok("steht 1,4 s", K.da()); lauf(.2); ok("nach 1,6 s weg", not K.da())
	zeig("wheelie", 20, 2, true); lauf(.4); ok("Rekord wird live gemerkt", K._rek); zeig("", 0, 0); lauf(1.8); ok("Rekord steht laenger", K.da()); lauf(.4); ok("dann weg", not K.da())
	for k: String in K.NAME: zeig(k, 0.0 if k == "burnout" else 12.0, 6.0); lauf(.3); ok("%s: Wort" % k, K._wort == K.NAME[k] and K._ts != "" and (K._tm == "") == (k == "burnout"), "%s %s %s" % [K._wort, K._tm, K._ts]); zeig("", 0, 0); lauf(1.7)
	b.ev.stunt.emit("backflip", 300, "Doppelter Backflip – sauber!"); lauf(.2); ok("Salto", K._wort == "Doppelter Backflip" and K._tm == ""); K.weg()
func _sturz() -> void:
	print("== Sturz")
	for ruhig: bool in [false, true]:
		load("res://scripts/ui/stil.gd").ruhig = ruhig; K.weg(); zeig("wheelie", 44, 4); lauf(.6); var t: String = K._tm; st.kunst = ""; st.crashed = true; lauf(D); ok("zerfaellt mit den letzten Zahlen", K._bt >= 0.0 and K._tm == t and K._bruch.size() >= 10, "%s %s %d" % [t, K._tm, K._bruch.size()]); lauf(.7); ok("nach 0,7 s weg", not K.da()); lauf(1.0); ok("kein 0 m nach dem Sturz", not K.da()); st.crashed = false; lauf(.5); ok("auch nach dem Aufstehen nichts", not K.da())
	load("res://scripts/ui/stil.gd").ruhig = false
## Waehrend eines Kunststuecks steht keine Taste im Bild
func _hinweise() -> void:
	print("== Hinweise"); st.speed = 12.0; st.throttle = .6; h.tipps.id = "bremse"; h.tipps._t = 0.0; h.tipps._fertig = false; h.tipps.a = 1.0; b.ev.zone_entered.emit("edeka", {}); K.weg(); await b.bilder(2); ok("Tipp darf sonst da sein", h.tipps.frei(st) or h.ui.zone_text() != ""); st.speed = 0.0; ok("Zone zeigt sonst eine Taste", not h._was_geht(st, true).is_empty())
	zeig("wheelie", 20, 2); lauf(.2); ok("Zone still", h._was_geht(st, false).is_empty() and h._was_geht(st, true).is_empty()); for i in 20: h.tipps.takt(D, b.p)
	ok("Tipp weg", h.tipps.bild.modulate.a < .01, str(h.tipps.bild.modulate.a)); b.ev.zone_left.emit("edeka"); zeig("", 0, 0); lauf(1.7); for i in 20: h.tipps.takt(D, b.p)
	ok("Tipp kommt danach wieder", h.tipps.id != "bremse" or h.tipps.bild.modulate.a > .5, h.tipps.id); h.tipps.id = ""
## Alle Seitenverhaeltnisse: im Bild, nicht auf Meldung, Geld, Polizei, Karte, Tacho, nicht auf dem Fahrer in der Bildmitte
func _platz() -> void:
	print("== Platz")
	for g: Vector2i in FENSTER:
		root.size = g; await b.bilder(3); h.size = root.get_visible_rect().size; h._ordne(); var bild := Rect2(Vector2.ZERO, h.size); var n := "%dx%d" % [g.x, g.y]; var t: Rect2 = h.tacho.get_rect(); ok(n + " Tacho im Bild", bild.grow(-40).encloses(t), str(t)); ok(n + " Tacho neben dem Moped", t.position.x > h.size.x * .5 + 330.0, "%.0f von %.0f" % [t.position.x, h.size.x]); ok(n + " Tacho und Karte", not t.intersects(h.mini.get_rect()))
		for lage: Array in [["frei", 0, false], ["Meldung", 0, true], ["Polizei", 2, false], ["beides", 2, true]]:
			b.ui.meldungen.leeren(); if lage[2]: b.ev.toast.emit("Kilometerfresser", "Fahr zusammen 50 km. Geschafft, dafür gibt es 50 €.", "ok"); await b.warte(.35)
			h._stufe = lage[1]; h._geld_t = 0.0; K.weg()
			for q: Array in [["wheelie", 6.0, 1.0], ["scrape", 88.0, 9.0], ["wheelie", 1240.0, 95.0], ["burnout", 0.0, 22.0]]:
				zeig(q[0], q[1], q[2], true); lauf(1.0); var r: Rect2 = K.flaeche(); var w := "%s %s %s %d m" % [n, lage[0], q[0], q[1]]; ok(w + ": im Bild", bild.grow(-10).encloses(r), str(r)); ok(w + ": lesbar gross", K._k.scale.x > .42, "%.2f" % K._k.scale.x); if lage[2]: ok(w + ": neben der Meldung", r.position.x >= b.ui.meldungen.rechtskante() - 2.0, "%s %s" % [r, b.ui.meldungen.rechtskante()])
				if lage[1] > 0: ok(w + ": neben der Polizei", r.end.x <= h.size.x - 64.0 - 280.0, "%s" % r)
			zeig("", 0, 0); K.weg()
	h._stufe = 0; b.ui.meldungen.leeren(); root.size = Vector2i(1920, 1080); await b.bilder(3)
## Zeiger, roter Bereich, Tank, E Ride, Roller, mph, dreistellig
func _tacho() -> void:
	print("== Tacho"); var T: Control = h.tacho; var stell := func(d: Dictionary) -> void:
		for k: String in d: st.set(k, d[k])
	var warte := func(s: float) -> void:
		for i in roundi(s / D): T.aktualisiere(b.p, D)
	for mx: float in [6400.0, 7400.0, 8600.0, 10800.0, 13500.0]:
		stell.call({elektro = false, stufenlos = false, rpm_max = mx, rpm = mx * .5, tank = .5, reserve = false, limiter = false, crashed = false, wheelie = false}); warte.call(1.5); var rot: float = T._m.get_shader_parameter("rot_ab") * T.ende; ok("%d: Skala" % mx, T.ende >= mx and T.ende <= mx * 1.03 + 1000.0, str(T.ende)); ok("%d: roter Bereich vor der Hoechstdrehzahl" % mx, rot < mx and rot > mx * .86, "%.0f" % rot); ok("%d: Zeiger steht richtig" % mx, absf(T.nadel * T.ende - mx * .5) < mx * .005, "%.0f" % (T.nadel * T.ende))
	stell.call({rpm_max = 7400.0, rpm = 1300.0}); warte.call(1.5); st.rpm = 6000.0; var hoch := 0.0; var da := -1.0; var soll: float = 6000.0 / T.ende
	for i in 90: T.aktualisiere(b.p, D); hoch = maxf(hoch, T.nadel); if da < 0.0 and T.nadel > soll * .95: da = (i + 1) * D
	print("   Zeiger: 95 %% nach %.2f s, schwingt %.1f %% ueber" % [da, (hoch - soll) / (soll - 1300.0 / T.ende) * 100.0]); ok("schnell hoch", da < .15, str(da)); ok("schwingt leicht nach", hoch > soll * 1.02 and hoch < soll * 1.16, "%.3f / %.3f" % [hoch, soll]); ok("wird ruhig", absf(T.nadel - soll) < .002)
	st.rpm = 7400.0; st.limiter = true; var lo := 9.0; var hi := 0.0; warte.call(1.0); for i in 60: T.aktualisiere(b.p, D); lo = minf(lo, T.nadel + T._zitter); hi = maxf(hi, T.nadel + T._zitter)
	ok("zittert am Begrenzer", hi - lo > .008 and hi - lo < .06, "%.4f" % (hi - lo)); st.limiter = false; load("res://scripts/ui/stil.gd").ruhig = true; warte.call(1.0); st.rpm = 3000.0; hoch = 9.0; for i in 90: T.aktualisiere(b.p, D); hoch = minf(hoch, T.nadel)
	ok("Weniger Bewegung: schwingt nicht", hoch >= 3000.0 / T.ende - .001); load("res://scripts/ui/stil.gd").ruhig = false; T.aktualisiere(b.p, .1); T.aktualisiere(b.p, .1); ok("wenig Bilder: springt nicht weg", absf(T.nadel - 3000.0 / T.ende) < .05, str(T.nadel))
	stell.call({tank = .1, reserve = true}); warte.call(.1); ok("Reserve rot", T._knapp and is_equal_approx(T._m.get_shader_parameter("knapp"), 1.0)); stell.call({tank = -1.0, reserve = false}); warte.call(.1); ok("ohne Tank kein Bogen", T._m.get_shader_parameter("tank") < 0.0)
	stell.call({elektro = true, load = .6, akku = .72, fahrstufe = "sport", tank = -1.0}); warte.call(1.0); ok("E Ride: Zeiger = Kraft", absf(T.nadel - .6) < .01, str(T.nadel)); ok("E Ride: Akku im Bogen", absf(T._m.get_shader_parameter("tank") - .72) < .01); ok("E Ride: nichts Rotes", T._m.get_shader_parameter("rot_ab") > 1.0); st.akku = .08; warte.call(.1); ok("Akku knapp rot", T._knapp)
	stell.call({elektro = false, stufenlos = true, tank = .5}); warte.call(.1); ok("Roller: Skala geht durch", T._m.get_shader_parameter("a1") > 2.0 and T._m.get_shader_parameter("ecke") < .5); st.stufenlos = false
	st.speed = 34.0; warte.call(.5); ok("dreistellig", T.zahl == 122, str(T.zahl)); b.g.settings.metric = false; warte.call(.5); ok("mph", T._mph and T.zahl == 76, str(T.zahl)); st.speed = 12.0; b.g.settings.metric = true
## Rechenzeit je Bild: Tacho und Kunststueck, der ruhigste von acht Bloecken
func _zeit() -> void:
	print("== Rechenzeit"); st.rpm_max = 7400.0; K.weg(); var best := {tacho = INF, kunst = INF, ruhe = INF}
	for r in 8:
		var a := Time.get_ticks_usec(); for i in 200: st.rpm = 3000.0 + i * 20.0; st.speed = 10.0 + i * .03; h.tacho.aktualisiere(b.p, D)
		best.tacho = minf(best.tacho, (Time.get_ticks_usec() - a) / 200.0); a = Time.get_ticks_usec(); for i in 200: zeig("wheelie", 5.0 + i * .25, 1.0 + i * D); K.takt(D, st)
		best.kunst = minf(best.kunst, (Time.get_ticks_usec() - a) / 200.0); zeig("", 0, 0); K.weg(); a = Time.get_ticks_usec(); for i in 200: K.takt(D, st)
		best.ruhe = minf(best.ruhe, (Time.get_ticks_usec() - a) / 200.0); await process_frame
	var mal := {}
	for q: Array in [["Zahl", h.tacho, "_text"], ["Gang", h.tacho, "_gang_malen"], ["Kunststueck", K, "_male"]]:
		zeig("wheelie", 88.0, 7.0); K.takt(D, st); var ci: Control = {"Zahl": h.tacho._t, "Gang": h.tacho._links, "Kunststueck": K._k}[q[0]]; mal[q[0]] = INF; var hilf := [q[1], q[2]]
		for r in 20:
			var dauer := [0.0]; var f := func() -> void:
				var a := Time.get_ticks_usec(); hilf[0].call(hilf[1]); dauer[0] = float(Time.get_ticks_usec() - a)
			ci.draw.connect(f, CONNECT_ONE_SHOT); ci.queue_redraw(); await process_frame; await process_frame; if dauer[0] > 0.0: mal[q[0]] = minf(mal[q[0]], dauer[0])
	print("   Tacho %.0f us, Kunststueck %.0f us, nichts los %.1f us je Bild; Malen: %s us" % [best.tacho, best.kunst, best.ruhe, mal]); ok("Tacho unter 0,15 ms je Bild", best.tacho < 150.0, "%.0f us" % best.tacho); ok("Kunststueck unter 0,15 ms je Bild", best.kunst < 150.0, "%.0f us" % best.kunst)
