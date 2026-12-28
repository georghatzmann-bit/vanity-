extends SceneTree
## Prueft startklar.gd und core/regler.gd ohne Bild: Startschaetzung je Karte und Bildschirm, Automatik mit erfundenen Messwerten, alte Einstellungen, Absturzmerker, Rechnerdaten.
##   godot --headless --path . --script res://dev/test_startklar.gd [-- --lang]
const Regler := preload("res://scripts/core/regler.gd")
const D := RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
const I := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
const CPU := RenderingDevice.DEVICE_TYPE_CPU
const STU := Regler.STUFEN
const FHD := Vector2i(1920, 1080); const QHD := Vector2i(2560, 1440); const UHD := Vector2i(3840, 2160)
## Karte, Art, Stufe bei 1920 x 1080 und 60 Hz, bei 2560 x 1440 und 144 Hz
const KARTEN := [
	["NVIDIA GeForce RTX 4090", D, "hoch", "hoch"], ["NVIDIA GeForce RTX 5060 Ti", D, "hoch", "hoch"], ["NVIDIA GeForce RTX 3060 Ti", D, "hoch", "hoch"], ["NVIDIA GeForce RTX 3060", D, "hoch", "mittel"], ["NVIDIA GeForce RTX 3060 Laptop GPU", D, "mittel", "mittel"], ["NVIDIA GeForce RTX 4070 Laptop GPU", D, "hoch", "hoch"], ["NVIDIA GeForce RTX 3050", D, "mittel", ""],
	["NVIDIA GeForce RTX 2060", D, "mittel", "mittel"], ["NVIDIA RTX A2000", D, "niedrig", ""], ["NVIDIA GeForce GTX 1650", D, "mittel", "niedrig"], ["NVIDIA GeForce GTX 1660 Ti", D, "mittel", ""], ["NVIDIA GeForce GTX 1080", D, "mittel", ""], ["NVIDIA GeForce GTX 1050 Ti", D, "niedrig", "niedrig"], ["NVIDIA GeForce GTX 960M", D, "niedrig", "niedrig"],
	["NVIDIA GeForce MX450", D, "niedrig", "niedrig"], ["NVIDIA GeForce GT 1030", D, "niedrig", "niedrig"], ["AMD Radeon RX 570 Series", D, "mittel", ""], ["Radeon RX 580 Series", D, "mittel", ""], ["AMD Radeon RX 550", D, "niedrig", "niedrig"], ["AMD Radeon RX 6400", D, "niedrig", "niedrig"], ["AMD Radeon RX 6600", D, "mittel", "mittel"], ["AMD Radeon RX 6700 XT", D, "hoch", "hoch"], ["AMD Radeon RX 7800 XT", D, "hoch", "hoch"], ["AMD Radeon RX 9070 XT", D, "hoch", "hoch"],
	["AMD Radeon RX 6600M", D, "mittel", ""], ["AMD Radeon(TM) Graphics", I, "niedrig", "niedrig"], ["AMD Radeon 780M Graphics", I, "niedrig", "niedrig"], ["Intel(R) UHD Graphics 630", I, "niedrig", "niedrig"], ["Intel(R) Iris(R) Xe Graphics", I, "niedrig", "niedrig"], ["Intel(R) Arc(TM) A770 Graphics", D, "mittel", "mittel"], ["Intel(R) Arc(TM) A380 Graphics", D, "niedrig", "niedrig"],
	["llvmpipe (LLVM 20.1.2, 256 bits)", CPU, "niedrig", "niedrig"], ["Microsoft Basic Render Driver", CPU, "niedrig", "niedrig"], ["Irgendeine neue Karte", D, "niedrig", ""], ["", RenderingDevice.DEVICE_TYPE_OTHER, "niedrig", ""],
	["NVIDIA GeForce GTX 750 Ti", D, "niedrig", "niedrig"], ["NVIDIA GeForce GTX 950", D, "niedrig", "niedrig"], ["Radeon RX 460 Graphics", D, "niedrig", "niedrig"], ["AMD Radeon HD 7800 Series", D, "niedrig", "niedrig"], ["AMD Radeon(TM) Vega 8 Graphics", I, "niedrig", "niedrig"], ["NVIDIA GeForce GT 710", D, "niedrig", "niedrig"]]
var fails := 0
func ok(n: String, c: bool, i := "") -> void:
	if not c: fails += 1
	print("   %s %s %s" % ["OK    " if c else "FEHLER", n, i])

## Erfundener Rechner. Die Karte braucht kosten() / kraft, der Prozessor cpu ms (weniger mit jedem Schritt der Stadt-Leiter); schwer(t) = wie voll das Bild gerade ist
class Rechner:
	var px := QHD; var hz := 144.0; var kraft := 1.0; var cpu := 6.0; var ohne_uhr := false; var schwer := Callable()
	var t := 0.0; var z := RandomNumberGenerator.new(); var wechsel := 0; var letzte: Array = []; var stufen := 0
	func messung(r: Regler) -> Array:
		var s: String = Regler.STUFEN[r.stufe]; var g := Regler.kosten(s, px, r.bild) / kraft * Regler.sparwert(s, r.spar) * (float(schwer.call(t)) if schwer.is_valid() else 1.0) * z.randf_range(.96, 1.05); var c: float = cpu * [1.0, .88, .78, .66, .55][r.welt] * z.randf_range(.95, 1.06); var ms: float = maxf(maxf(g, c + .4), 1000.0 / (minf(hz, Regler.ruhezahl(hz)) if r.ruhig else hz)); return [ms, 0.0 if ohne_uhr else g, c]
	## laeuft sek Sekunden und gibt [Bilder/s zuletzt, schlechtester Wert der zweiten Haelfte] zurueck
	func lauf(r: Regler, sek: int) -> Array:
		var l := PackedFloat32Array(); wechsel = 0; letzte = []; stufen = 0
		for i in sek:
			t += 1.0; var m := messung(r); l.append(1000.0 / m[0]); var w := r.takt(1.0, m[0], m[1], m[2])
			if w != Regler.NICHTS: wechsel += 1; letzte.append([i, w]); if w & Regler.STUFE: stufen += 1
		var h := l.slice(sek / 2); var a := 0.0; for x in h: a += x
		var f := h.duplicate(); f.sort(); return [a / h.size(), f[int(h.size() * .05)]]
	func ruhig(ab: int) -> int: return letzte.filter(func(x: Array) -> bool: return x[0] >= ab).size()
func bau(karte: String, art: int, px: Vector2i, hz: float, cpu := 5.0, echt := 1.0) -> Array:
	var r := Regler.new(); r.ziel = Regler.zielbild(hz); r.hertz = hz; r.setze(Regler.schaetzen(karte, art, px, hz)); var c := Rechner.new(); c.px = px; c.hz = hz; c.kraft = Regler.kraft(karte, art) * echt; c.cpu = cpu; c.z.seed = 7; return [r, c]
func _voll_leer(t: float) -> float: return 1.35 if fmod(t, 120.0) < 60.0 else .8
func zeile(r: Regler, e: Array, c: Rechner) -> String: return "%.0f Bilder/s (5 %%: %.0f), %s, Auflösung %d %%, gespart %d, Stadt %d%s, %d Schritte, davon %d Stufen" % [e[0], e[1], Regler.STUFEN[r.stufe], roundi(r.bild * 100.0), r.spar, r.welt, ", RUHIG" if r.ruhig else "", c.wechsel, c.stufen]

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	print("Startschätzung"); for k: Array in KARTEN:
		var a := Regler.schaetzen(k[0], k[1], FHD, 60.0); var b := Regler.schaetzen(k[0], k[1], QHD, 144.0); ok(k[0] if k[0] != "" else "(ohne Namen)", a.stufe == k[2] and (k[3] == "" or b.stufe == k[3]), "1080p60 %s %d %%, 1440p144 %s %d %%" % [a.stufe, roundi(a.bild * 100.0), b.stufe, roundi(b.bild * 100.0)])
	var u := Regler.schaetzen("NVIDIA GeForce RTX 3060 Ti", D, UHD, 60.0); ok("3060 Ti an 4K", u.stufe in ["hoch", "mittel"] and u.bild < .8, "%s %d %%" % [u.stufe, roundi(u.bild * 100.0)])
	ok("2 GB: nie über niedrig", Regler.schaetzen("NVIDIA GeForce GTX 960", D, FHD, 60.0).hoechste == "niedrig"); ok("4 GB: nie über mittel", Regler.schaetzen("NVIDIA GeForce GTX 1650", D, FHD, 60.0).hoechste == "mittel")

	print("Automatik"); var q := bau("NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); var e: Array = q[1].lauf(q[0], 300); ok("3060 Ti, 1440p, 144 Hz", e[1] >= 90.0 and q[0].stufe == 2 and q[1].stufen == 0, zeile(q[0], e, q[1])); ok("   steht danach still", q[1].ruhig(150) <= 3, "%d Schritte in der zweiten Hälfte" % q[1].ruhig(150))
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0, 5.0, .55); e = q[1].lauf(q[0], 300); ok("dieselbe, aber nur halb so schnell wie gedacht", e[1] >= 60.0 and q[0].bild < .77, zeile(q[0], e, q[1])); ok("   kein Hin und Her", q[1].ruhig(150) <= 6, "%d Schritte" % q[1].ruhig(150))
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, UHD, 60.0); e = q[1].lauf(q[0], 300); ok("3060 Ti, 4K, 60 Hz", e[1] >= 55.0, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce GTX 1660", D, FHD, 60.0); e = q[1].lauf(q[0], 300); ok("GTX 1660, 1080p, 60 Hz", e[1] >= 57.0 and q[0].stufe >= 1, zeile(q[0], e, q[1]))
	q = bau("Irgendeine neue Karte", D, FHD, 60.0, 5.0, .16); e = q[1].lauf(q[0], 400); ok("unbekannte, sehr langsame Karte: landet unten", q[0].stufe == 0 and q[0].bild <= .77, zeile(q[0], e, q[1]))
	q = bau("Irgendeine neue Karte", D, FHD, 60.0, 5.0, 5.0); e = q[1].lauf(q[0], 600); ok("unbekannte, sehr schnelle Karte: geht hoch", q[0].stufe == 2 and q[0].bild >= .95 and e[1] >= 59.0, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce RTX 4090", D, FHD, 60.0, 24.0); var vorher: float = q[0].bild; e = q[1].lauf(q[0], 300); ok("langsamer Prozessor: Auflösung bleibt, Stadt wird leerer", q[0].bild >= vorher and q[0].stufe == 2 and q[0].spar == 0 and q[0].welt >= 3, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, FHD, 144.0, 10.5); e = q[1].lauf(q[0], 300); ok("90 statt 120 wegen Prozessor: Stadt nicht leer räumen", q[0].welt <= 2 and q[0].stufe == 2, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); q[1].schwer = _voll_leer; e = q[1].lauf(q[0], 1200); ok("mal voller Ort, mal freies Feld (20 min): nur Auflösung", q[1].stufen == 0 and e[1] >= 60.0, zeile(q[0], e, q[1])); ok("   höchstens alle 40 s ein Schritt", q[1].wechsel <= 30,          # seit 0.2.2 strenger (vorher 12 s): jeder Schritt baut die Bildpuffer neu und ist als kurzes Flimmern zu sehen
		 "%d Schritte in 20 min" % q[1].wechsel)
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, QHD, 60.0, 5.0, .5); q[1].ohne_uhr = true; e = q[1].lauf(q[0], 300); ok("Karte misst ihre Zeit nicht", e[1] >= 55.0, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); var r0: Regler = q[0]; var st := r0.stand(); for i in 60: r0.takt(1.0, 30.0, 4.0, 4.0)
	ok("Hänger ohne Ursache in Grafik oder Prozessor: nichts tun", r0.bild >= float(st.bild) and r0.welt == 0 and r0.stufe == 2 and r0.spar == 0)
	r0 = Regler.new(); r0.ziel = 60.0; r0.setze({stufe = "hoch", bild = .9}); var unten := 0; while (r0.stufe > 0 or r0.bild > .6) and unten < 200: r0.takt(1.0, 250.0, 250.0, 5.0); unten += 1
	ok("viel zu langsam: schnell ganz nach unten", unten <= 40, "%d s" % unten)
	r0 = Regler.new(); r0.ziel = 60.0; r0.setze({stufe = "hoch", bild = 1.0}); var zeiten: Array = []; for i in 40: if r0.takt(1.0, 40.0, 40.0, 5.0) != Regler.NICHTS: zeiten.append(i)
	var eng := 99; for i in range(1, zeiten.size()): eng = mini(eng, zeiten[i] - zeiten[i - 1])
	ok("mindestens 2 s zwischen zwei Schritten", eng >= 2, str(zeiten)); r0 = Regler.new(); r0.ziel = 60.0; r0.nur_bild = true; r0.setze({stufe = "hoch", bild = .8}); for i in 60: r0.takt(1.0, 60.0, 60.0, 30.0)
	ok("im Menü nur die Auflösung", is_equal_approx(r0.bild, Regler.BILD_MIN) and r0.stufe == 2 and r0.spar == 0 and r0.welt == 0)

	print("Schwache Karten"); for x: Array in [[60.0, 30], [59.94, 30], [75.0, 38], [100.0, 33], [120.0, 40], [144.0, 36], [165.0, 41], [240.0, 40], [360.0, 40], [50.0, 30]]: ok("ruhig bei %.0f Hz" % x[0], Regler.ruhezahl(x[0]) == x[1], str(Regler.ruhezahl(x[0])))
	for x: Array in [["NVIDIA GeForce GTX 750 Ti", D, FHD, 60.0, 1.0, false], ["NVIDIA GeForce GTX 750 Ti", D, FHD, 60.0, .3, true], ["NVIDIA GeForce GTX 1050", D, FHD, 60.0, .45, false], ["Intel(R) UHD Graphics 630", I, FHD, 60.0, 1.0, true], ["Intel(R) UHD Graphics 630", I, Vector2i(1366, 768), 60.0, .7, true], ["AMD Radeon(TM) Vega 8 Graphics", I, FHD, 60.0, .6, true], ["Irgendeine neue Karte", D, FHD, 60.0, .07, true], ["NVIDIA GeForce GT 1030", D, QHD, 144.0, .7, true]]:
		q = bau(x[0], x[1], x[2], x[3], 8.0, x[4]); var an_: Dictionary = q[0].stand(); e = q[1].lauf(q[0], 600); var so: int = Regler.ruhezahl(x[3])
		ok("%s, %d Zeilen, %d Hz, Kraft x%.2f" % [x[0], x[2].y, x[3], x[4]], q[0].ruhig == x[5] and e[1] >= (so - 1.5 if x[5] else 57.0) and q[1].ruhig(300) <= 4, "fängt an mit %d %%, gespart %d%s -> %s" % [roundi(an_.bild * 100.0), an_.spar, ", ruhig" if an_.ruhig else "", zeile(q[0], e, q[1])])
	q = bau("NVIDIA GeForce GTX 750 Ti", D, FHD, 60.0, 8.0, .3); q[1].lauf(q[0], 300); var war: bool = q[0].ruhig; q[1].kraft *= 4.0; e = q[1].lauf(q[0], 900); ok("Karte wieder frei: zurück auf 60", war and not q[0].ruhig and e[1] >= 57.0, zeile(q[0], e, q[1]))
	q = bau("NVIDIA GeForce GTX 750 Ti", D, FHD, 60.0, 8.0, .62); q[1].schwer = _voll_leer; e = q[1].lauf(q[0], 3600); var rw := 0; for x: Array in q[1].letzte: if x[1] & Regler.RUHE: rw += 1
	ok("an der Grenze, mal voll, mal leer, 1 h: pendelt nicht zwischen 30 und 60", rw <= 6 and e[1] >= 28.0, "%d Wechsel, %s" % [rw, zeile(q[0], e, q[1])])
	q = bau("NVIDIA GeForce GT 1030", D, FHD, 60.0, 45.0); e = q[1].lauf(q[0], 600); ok("schwacher Prozessor und schwache Karte: Stadt leerer, ruhig", q[0].ruhig and q[0].welt >= 1 and e[1] >= 27.0, zeile(q[0], e, q[1]))
	for x: Array in [["Irgendeine neue Karte", D, 2048, "niedrig"], ["Irgendeine neue Karte", D, 4096, "mittel"], ["Irgendeine neue Karte", D, 0, "hoch"], ["NVIDIA GeForce GTX 1050", D, 2048, "niedrig"], ["NVIDIA GeForce RTX 3060 Ti", D, 8192, "hoch"], ["AMD Radeon RX 580 Series", D, 4096, "mittel"], ["Intel(R) UHD Graphics 630", I, 8192, "niedrig"]]:
		var gs := Regler.schaetzen(x[0], x[1], FHD, 60.0, x[2]); ok("%s mit %d MB: höchstens %s" % [x[0], x[2], x[3]], gs.hoechste == x[3], "fängt an mit %s %d %%, gespart %d" % [gs.stufe, roundi(gs.bild * 100.0), gs.spar])

	print("Nach einer Störung"); for x: Array in [["1080p60", FHD, 60.0], ["1440p60", QHD, 60.0], ["1440p144", QHD, 144.0], ["4K60", UHD, 60.0]]: for f: float in [2.0, 3.0, 5.0]:
		q = bau("NVIDIA GeForce RTX 3060 Ti", D, x[1], x[2]); q[1].lauf(q[0], 120); var da: Dictionary = q[0].stand(); q[1].schwer = func(_t: float) -> float: return f
		q[1].lauf(q[0], 60); q[1].schwer = Callable(); e = q[1].lauf(q[0], 900); ok("%s, 60 s lang x%d" % [x[0], f], STU.find(q[0].stand().stufe) >= STU.find(da.stufe) and not q[0].ruhig and q[0].bild >= float(da.bild) - .06 and q[1].ruhig(450) == 0, "%s %d %% -> %s" % [da.stufe, roundi(da.bild * 100), zeile(q[0], e, q[1])])
	q = bau("NVIDIA GeForce RTX 3060 Ti", D, UHD, 60.0); q[1].schwer = func(t: float) -> float: return 2.6 if fmod(t, 240.0) < 60.0 else 1.0
	e = q[1].lauf(q[0], 7200); ok("Störung alle 4 min, 2 h lang: Stufe pendelt nicht", q[1].stufen <= 24 and e[1] >= 55.0, zeile(q[0], e, q[1]))
	r0 = Regler.new(); r0.ziel = 60.0; r0.nur_bild = true; r0.setze({stufe = "hoch", bild = .9}); for i in 5: r0.takt(1.0, 40.0, 40.0, 4.0)
	var tief := r0.bild; for i in 120: r0.takt(1.0, 16.7, 6.0, 4.0)
	ok("im Menü nach Überlast wieder schärfer", tief < .8 and r0.bild >= .99, "%d %% -> %d %%" % [roundi(tief * 100), roundi(r0.bild * 100)])

	print("Startklar"); var S: Script = load("res://scripts/core/startklar.gd"); var g := root.get_node("Game")
	var a1: Dictionary = g.default_settings(); a1.merge({preset = "ultra", stufe_auto = false, render_scale = .8, karte = "NVIDIA GeForce RTX 3060 Ti"}, true); a1.erase("auto_02"); S._einrichten(a1, "NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); ok("alte Einstellungen aus 0.1: einmal auf Automatik", a1.stufe_auto and a1.auto_02 and a1.preset == "hoch", "%s %d %%" % [a1.preset, roundi(S.bild * 100.0)])
	a1.stufe_auto = false; a1.preset = "ultra"; S._einrichten(a1, "NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); ok("danach zählt die Wahl des Spielers", not a1.stufe_auto and a1.preset == "ultra")
	a1.stufe_auto = true; a1.auto_stand = {stufe = "mittel", hoechste = "hoch", bild = .7, spar = 1, welt = 2, karte = "NVIDIA GeForce RTX 3060 Ti", schirm = "2560x1440"}; S._einrichten(a1, "NVIDIA GeForce RTX 3060 Ti", D, QHD, 144.0); ok("Gelerntes bleibt", a1.preset == "mittel" and S.spar == 1 and is_equal_approx(S.bild, .7) and S.verkehr < .7); S._einrichten(a1, "NVIDIA GeForce RTX 4090", D, QHD, 144.0); ok("neue Karte: neu schätzen", a1.preset == "hoch" and S.spar == 0 and S.verkehr == 1.0)
	a1.auto_stand = {stufe = "niedrig", hoechste = "mittel", bild = .55, spar = 1, welt = 0, karte = "NVIDIA GeForce RTX 4090", schirm = "2560x1440"}; S._einrichten(a1, "NVIDIA GeForce RTX 4090", D, QHD, 144.0); ok("Störung vom letzten Mal: Ziel und Deckel wieder oben", a1.auto_stand.heim == "hoch" and a1.auto_stand.hoechste == "hoch" and a1.preset == "niedrig")
	for x: Array in [[0, -1], [60, 60], [144, 144], [-1, -1]]: var a2 := {fps_grenze = x[0], stufe_auto = false}; S._einrichten(a2, "X", D, QHD, 144.0); ok("alte Bildgrenze %d" % x[0], a2.fps_grenze == x[1]); a2.fps_grenze = 0; S._einrichten(a2, "X", D, QHD, 144.0); ok("   danach zählt die Wahl", a2.fps_grenze == 0)
	a1.auto_stand = S.neuer_stand("NVIDIA GeForce RTX 4090", D, QHD, 144.0); a1 = JSON.parse_string(JSON.stringify(a1)); S._einrichten(a1, "NVIDIA GeForce RTX 4090", D, QHD, 144.0); ok("übersteht Speichern und Laden", a1.preset == "hoch" and S.spar == 0)
	for x: Array in [[-1, 60.0, 63], [-1, 59.94, 63], [-1, 75.0, 78], [-1, 144.0, 139], [60, 144.0, 60], [0, 60.0, 0]]: ok("Bildgrenze %d bei %.0f Hz mit VSync" % [x[0], x[1]], S.grenze(x[0], x[1], true) == x[2], str(S.grenze(x[0], x[1], true)))
	for x: Array in [[-1, 60.0, 58], [-1, 144.0, 139], [-1, 120.0, 117], [-1, 240.0, 226], [0, 144.0, 0], [90, 144.0, 90]]: ok("Bildgrenze %d bei %.0f Hz" % [x[0], x[1]], S.grenze(x[0], x[1]) == x[2], str(S.grenze(x[0], x[1])))
	var fa := PackedInt32Array(); fa.resize(400); fa[20] = 990; fa[80] = 10; ok("schlechtestes 1 %", is_equal_approx(S.schlechtestes(fa, 1000), 40.25), "%.2f ms" % S.schlechtestes(fa, 1000)); fa[399] = 10; ok("   auch bei sehr langen Bildern", is_equal_approx(S.schlechtestes(fa, 1000, 4000.0), 400.0))

	var alt := {}; for f: String in [g.SETTINGS, S.MERKER]: alt[f] = FileAccess.get_file_as_bytes(f) if FileAccess.file_exists(f) else null
	S.ort("laden"); ok("ohne Bild kein Merker", not FileAccess.file_exists(S.MERKER) or alt[S.MERKER] != null); S.merker_immer = true
	S.ort("laden"); S.letztes_ende = ""; S.anfang(); ok("Absturz beim Laden erkannt", S.letztes_ende == "laden"); ok("abgesicherter Start", g.settings.preset == "niedrig" and not g.settings.fullscreen)
	var dk := {sicher_starts = 2}; for n in 2: S._bewaehrt(dk, false)
	S._bewaehrt(dk, true); for n in 2: S._bewaehrt(dk, false)
	ok("Deckel bleibt, bis drei gute Starts am Stueck da sind", dk.sicher_starts == 2); S._bewaehrt(dk, false); ok("dann geht er einmal auf", dk.sicher_starts == 1 and dk.deckel_fest); dk.sicher_starts = 2; for n in 9: S._bewaehrt(dk, false)
	ok("beim zweiten Mal bleibt er", dk.sicher_starts == 2)
	S.ort("fahrt"); S.letztes_ende = ""; g.settings = g.default_settings(); var pr: String = g.settings.preset; S.anfang(); ok("Absturz beim Fahren: Grafik bleibt", S.letztes_ende == "fahrt" and (g.settings.preset == pr or S.arg("--frisch")))
	S.ort(""); S.letztes_ende = ""; S.anfang(); ok("sauber beendet", S.letztes_ende == ""); S.ort(""); ok("Merker weg", not FileAccess.file_exists(S.MERKER))
	# Der Startbericht fuer den Launcher (installer/setup/Startweg.cs): bleibt liegen, sagt wie weit es kam und warum es nicht ging
	var lies := func() -> Dictionary: var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(S.BERICHT)); return v if v is Dictionary else {}
	S._im_menue = false; S.ort("laden"); var sb: Dictionary = lies.call(); ok("Startbericht: beim Laden", sb.get("ort") == "laden" and not sb.get("menue") and str(sb.get("version")) == S.version())
	S.hindernis_grund = "kein_vulkan"; S.ort("start"); sb = lies.call(); ok("Startbericht: Grund steht drin", sb.get("grund") == "kein_vulkan"); S.ort("laden"); S.ort("menue"); S.ort("fahrt"); S.ort(""); sb = lies.call(); ok("Startbericht: ordentlich zu Ende, war im Menü", sb.get("ort") == "ende" and sb.get("menue") and sb.get("grund") == "")
	# Aufruf mit -- --weg=sicher --frisch --grafikspeicher=2048 prueft auch die Schalter des Launchers
	if S.arg("--frisch"):
		g.settings = g.default_settings(); S.letztes_ende = ""; S.anfang(); ok("--frisch: niedrig im Fenster", g.settings.preset == "niedrig" and not g.settings.fullscreen); ok("Weg kommt an", S.weg() == S.wert("--weg") and lies.call().get("weg") == S.weg()); ok("Grafikspeicher kommt an", S.grafikspeicher() == int(S.wert("--grafikspeicher", "0"))); S.ort("")
	else: ok("ohne Schalter: kein Weg, kein Speicher", S.weg() == "" and S.grafikspeicher() == 0)
	var rd := "\n".join(S.rechner()); ok("Rechnerdaten ohne Namen und Pfade", not rd.contains("/home") and not rd.contains("\\Users") and not rd.contains(OS.get_environment("USER") if OS.get_environment("USER") != "" else "#"))
	push_error("Absichtlicher Fehler fuer die Zaehlung"); ok("Fehler werden gezaehlt", S.zaehler.fehler >= 1, str(S.zaehler.liste.size()))

	var n: Node = S.new(); root.add_child(n); g.settings = g.default_settings(); g.settings.stufe_auto = true; g.settings.preset = "hoch"; g.settings.auto_stand = {stufe = "hoch", hoechste = "hoch", bild = .8, spar = 0, welt = 0, karte = "X", schirm = "2560x1440"}; g.fluechtig = true; S._uebernehme(g.settings); g.in_menu = false; n._wechsel()
	var toene: Array = []; root.get_node("Events").toast.connect(func(a: String, _b: String, _c: String) -> void: toene.append(a)); var stadt: Array = []; root.get_node("Events").graphics_changed.connect(func(p: String) -> void: stadt.append([p, S.nur_welt]))
	for i in 90: n.messen(1.0, 45.0, 45.0, 5.0, 60.0); n._process(.016)
	ok("22 Bilder/s, Karte zu langsam: Stufe runter", g.settings.preset == "niedrig" and g.settings.auto_stand.stufe == "niedrig" and g.settings.stufe_auto, "%s %d %%" % [g.settings.preset, roundi(S.bild * 100.0)]); ok("höchstens eine Meldung", toene.size() == 1, str(toene)); ok("Stadt zieht nach, Himmel behält seine Stufe", stadt.size() >= 1 and stadt.all(func(x: Array) -> bool: return x[1]) and stadt[-1][0] == "niedrig", str(stadt))
	g.settings.auto_stand = {stufe = "hoch", hoechste = "hoch", bild = .8, spar = 0, welt = 0}; g.settings.preset = "hoch"; n.regler = Regler.new(); n.regler.setze(g.settings.auto_stand); n._stadt = "hoch"; for i in 90: n.messen(1.0, 40.0, 6.0, 40.0, 60.0); n._process(.016)
	ok("Prozessor zu langsam: weniger Verkehr, Bild gleich scharf", S.verkehr < .5 and S.bild >= .8 and g.settings.preset == "hoch" and stadt[-1][0] == "niedrig", "Verkehr %.2f, Schatten %.2f, Stadt %s" % [S.verkehr, S.schatten, stadt[-1][0]])
	n.automatik(false); ok("Automatik aus: alles wieder normal", S.verkehr == 1.0 and S.schatten == 1.0 and S.spar == 0 and not g.settings.stufe_auto); g.fluechtig = false; g.in_menu = true
	for f: String in alt:
		if alt[f] == null: DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		else: var d := FileAccess.open(f, FileAccess.WRITE); d.store_buffer(alt[f]); d.close()
	print("%d Fehler" % fails); quit(fails)
